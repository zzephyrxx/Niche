import AppKit
import CryptoKit
import Foundation
import NicheCore

/// Lightweight, Pure-Foundation GitHub Release auto-updater for `zzephyrxx/Niche`.
/// Zero third-party frameworks, zero idle RAM overhead, SHA-256 verification when published,
/// `.dmg` & `.zip` staging, and atomic self-replace + relaunch with automatic rollback.
@MainActor
public final class GitHubReleaseUpdater {
    public static let defaultOwner = "zzephyrxx"
    public static let defaultRepo = "Niche"
    private static let lastCheckDefaultsKey = "dev.niche.updater.lastCheckTimestamp"
    private static let lastETagDefaultsKey = "dev.niche.updater.lastETag"
    private static let lastCachedReleaseDefaultsKey = "dev.niche.updater.lastCachedReleaseJSON"
    private static let dismissedBannerTagDefaultsKey = "dev.niche.updater.dismissedBannerTag"
    private static let lastLaunchedVersionDefaultsKey = "dev.niche.updater.lastLaunchedVersion"
    private static let checkIntervalSeconds: TimeInterval = 12 * 60 * 60

    /// Compact state snapshot rendered by Option A ("Stardust Micro-Pill") inside Niche's alcove header.
    public struct PanelUpdateBanner: Equatable, Sendable {
        public let tagName: String
        public let version: SemanticVersion
        public let isReadyToInstall: Bool

        public init(tagName: String, version: SemanticVersion, isReadyToInstall: Bool) {
            self.tagName = tagName
            self.version = version
            self.isReadyToInstall = isReadyToInstall
        }
    }

    public enum UpdateState: Equatable, Sendable {
        case idle
        case checking
        case upToDate(checkedAt: Date, note: String?)
        case available(release: GitHubReleaseInfo, package: SelectedReleasePackage?)
        case downloading(release: GitHubReleaseInfo, progress: Double, receivedBytes: Int64, totalBytes: Int64)
        case verifying(release: GitHubReleaseInfo)
        case readyToInstall(release: GitHubReleaseInfo, stagedAppURL: URL, packageURL: URL)
        case installing(release: GitHubReleaseInfo)
        case failed(message: String)

        public var isBusy: Bool {
            switch self {
            case .checking, .downloading, .verifying, .installing:
                return true
            default:
                return false
            }
        }
    }

    public let owner: String
    public let repo: String
    public let store: LayoutStore
    private let defaults: UserDefaults

    public private(set) var state: UpdateState = .idle {
        didSet {
            guard state != oldValue else { return }
            notifyStateObservers()
        }
    }

    public var onStateChanged: ((UpdateState) -> Void)?
    /// Fired strictly when a user-initiated update check discovers a newer version (`.available`),
    /// allowing the UI to present the U3 confirmation sheet while background checks stay silent.
    public var onUserInitiatedUpdateAvailable: ((GitHubReleaseInfo, SelectedReleasePackage?) -> Void)?
    private var stateObservers: [UUID: (UpdateState) -> Void] = [:]

    @discardableResult
    public func addStateObserver(_ handler: @escaping (UpdateState) -> Void) -> UUID {
        let id = UUID()
        stateObservers[id] = handler
        return id
    }

    public func removeStateObserver(_ id: UUID) {
        stateObservers.removeValue(forKey: id)
    }

    private func notifyStateObservers() {
        onStateChanged?(state)
        for handler in stateObservers.values {
            handler(state)
        }
    }

    public var dismissedBannerTag: String? {
        if isPreviewRelease { return previewDismissedTag }
        return defaults.string(forKey: Self.dismissedBannerTagDefaultsKey)
    }

    /// Monotonic semantic version waterline representing the highest skipped release.
    /// Any release with `version <= skippedUpToVersion` stays silent; strictly newer releases
    /// (`version > skippedUpToVersion`) automatically break the skip and present the latest version.
    public var skippedUpToVersion: SemanticVersion? {
        guard let tag = dismissedBannerTag else { return nil }
        return SemanticVersion(parsing: tag)
    }

    public func isVersionSkipped(_ version: SemanticVersion) -> Bool {
        guard let skipped = skippedUpToVersion else { return false }
        return version <= skipped
    }

    public static func isReleaseSkipped(_ release: GitHubReleaseInfo, dismissedTag: String?) -> Bool {
        guard let dismissedTag, !dismissedTag.isEmpty else { return false }
        if let skippedVer = SemanticVersion(parsing: dismissedTag) {
            return release.version <= skippedVer
        }
        return dismissedTag == release.tagName
    }

    /// Snoozes/skips a release version monotonically so background checks stay silent and the top-bar
    /// badge hides until a strictly newer release ships or the user un-skips / manually checks again.
    public func dismissUpdateBanner(for tagName: String) {
        let trimmed = tagName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let effectiveTag: String = {
            if let existing = skippedUpToVersion, let existingTag = dismissedBannerTag {
                guard let incoming = SemanticVersion(parsing: trimmed) else { return existingTag }
                if incoming < existing { return existingTag }
            }
            return trimmed
        }()
        if isPreviewRelease {
            previewDismissedTag = effectiveTag
        } else {
            defaults.set(effectiveTag, forKey: Self.dismissedBannerTagDefaultsKey)
        }
        notifyStateObservers()
    }

    /// Semantic alias for skipping a specific release version from the U1 card or U3 confirmation sheet.
    public func skipVersion(_ tagName: String) {
        dismissUpdateBanner(for: tagName)
    }

    /// Clears the skip waterline and performs an in-place ETag re-check (Option 1 — no modal popup)
    /// so if a newer release shipped while skipped, the user immediately sees & downloads the latest version.
    public func unskipAndRefreshLatest() {
        if isPreviewRelease {
            clearDismissedUpdateBanner()
            return
        }
        defaults.removeObject(forKey: Self.dismissedBannerTagDefaultsKey)
        checkForUpdates(userInitiated: true, presentModalOnAvailable: false)
    }

    /// Populates a realistic local preview release (used only via `--preview-update` / `NICHE_PREVIEW_UPDATE=1`)
    /// completely in-memory without touching persistent UserDefaults or performing real network downloads.
    public func simulatePreviewUpdate(tagName: String = "v0.3.2") {
        cancelDownloadInternal()
        isPreviewRelease = true
        previewDismissedTag = nil
        let ver = SemanticVersion(parsing: tagName) ?? SemanticVersion(major: 0, minor: 3, patch: 2)
        let dmgURL = URL(string: "https://github.com/\(owner)/\(repo)/releases/tag/\(tagName)")!
        let fakeAsset = GitHubReleaseAsset(
            name: "Niche-\(ver.description)-macOS-arm64.dmg",
            browserDownloadURL: dmgURL,
            size: 2_831_155,
            digest: "sha256:0000000000000000000000000000000000000000000000000000000000000000"
        )
        let fakeRelease = GitHubReleaseInfo(
            tagName: tagName,
            version: ver,
            title: "Niche \(tagName)",
            body: """
            ## 简体中文
            - 新增更新检测缓冲确认机制：自动检测与手动检查均先等待确认再下载
            - 新增面板顶栏全宽度自适应升级提示：宽面板显示系统蓝微胶囊，窄面板显示无框 15pt 图标
            - 优化窄列面板布局、树形子项引导与细滚动条细节

            ## English
            - Added update check buffer confirmation before downloading any release
            - Added responsive panel header update indicator (System Blue pill on wide panels, frameless 15pt icon on narrow panels)
            - Refined narrow grid alignment, Tree-Branch Settings sub-rows, and slimmer scrollbar
            """,
            htmlURL: dmgURL,
            publishedAt: Date(),
            isPrerelease: false,
            isDraft: false,
            assets: [fakeAsset]
        )
        state = .available(release: fakeRelease, package: SelectedReleasePackage(packageAsset: fakeAsset, checksumAsset: nil))
    }

    public func clearDismissedUpdateBanner() {
        if isPreviewRelease {
            previewDismissedTag = nil
        } else {
            defaults.removeObject(forKey: Self.dismissedBannerTagDefaultsKey)
        }
        notifyStateObservers()
    }

    public var activePanelBanner: PanelUpdateBanner? {
        Self.resolvePanelBanner(for: state, dismissedTag: dismissedBannerTag)
    }

    public static func resolvePanelBanner(for state: UpdateState, dismissedTag: String?) -> PanelUpdateBanner? {
        switch state {
        case .readyToInstall(let release, _, _):
            guard !isReleaseSkipped(release, dismissedTag: dismissedTag) else { return nil }
            return PanelUpdateBanner(tagName: release.tagName, version: release.version, isReadyToInstall: true)
        case .available(let release, _):
            guard !isReleaseSkipped(release, dismissedTag: dismissedTag) else { return nil }
            return PanelUpdateBanner(tagName: release.tagName, version: release.version, isReadyToInstall: false)
        default:
            return nil
        }
    }

    private static let downloadFreshnessWindow: TimeInterval = 10 * 60

    private var periodicTimer: Timer?
    private var initialCheckTask: Task<Void, Never>?
    private var activeCheckTask: Task<Void, Never>?
    private var freshnessCheckTask: Task<Void, Never>?
    private var activeVerifyTask: Task<Void, Never>?
    private var lastDiscoveredAt: Date?
    private var activeDownloadID: UUID?
    private var activeDownloadProxy: DownloadSessionProxy?
    private var activeDownloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?
    private var activeDownloadRelease: GitHubReleaseInfo?
    private var activeDownloadPackage: SelectedReleasePackage?
    private var pendingDownloadCandidates: [ReleaseDownloadMirrorResolver.DownloadCandidate] = []
    public private(set) var activeDownloadCandidate: ReleaseDownloadMirrorResolver.DownloadCandidate?
    private var isPreviewRelease = false
    private var previewDismissedTag: String?
    private var previewDownloadTask: Task<Void, Never>?

    public var activeDownloadChannelDescription: String {
        if let cand = activeDownloadCandidate, cand.isMirror {
            if let host = cand.mirrorHost {
                return L10n.t("国内镜像加速（\(host)）", "China Mirror (\(host))")
            }
            return L10n.t("国内镜像加速", "China Mirror")
        }
        return L10n.t("GitHub 官方", "GitHub Official")
    }

    public init(
        store: LayoutStore,
        owner: String = GitHubReleaseUpdater.defaultOwner,
        repo: String = GitHubReleaseUpdater.defaultRepo,
        defaults: UserDefaults = .standard
    ) {
        self.store = store
        self.owner = owner
        self.repo = repo
        self.defaults = defaults
    }

    public var currentVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.5.0"
    }

    public var currentVersion: SemanticVersion {
        SemanticVersion(parsing: currentVersionString) ?? SemanticVersion(major: 0, minor: 5, patch: 0)
    }

    /// Detects whether this launch is the first launch after upgrading from an older version,
    /// records `currentVersionString` as the latest launched version, and returns the prior version
    /// string when a post-update changelog should be presented.
    @discardableResult
    public func detectAndRecordVersionUpgrade() -> String? {
        let prev = defaults.string(forKey: Self.lastLaunchedVersionDefaultsKey)
        let cur = currentVersionString
        defaults.set(cur, forKey: Self.lastLaunchedVersionDefaultsKey)
        guard ReleaseHistoryCatalog.shouldPresentPostUpdateChangelog(previousVersion: prev, currentVersion: cur) else {
            return nil
        }
        return prev
    }

    public var latestReleaseAPIURL: URL {
        URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest")!
    }

    public var releasesPageURL: URL {
        URL(string: "https://github.com/\(owner)/\(repo)/releases")!
    }

    /// Starts or stops periodic background GitHub Release checks based on user preference.
    public func applyAutoUpdateSetting(_ enabled: Bool) {
        periodicTimer?.invalidate()
        periodicTimer = nil
        initialCheckTask?.cancel()
        initialCheckTask = nil

        guard enabled else { return }

        // Periodic background check every 12h while running
        periodicTimer = Timer.scheduledTimer(withTimeInterval: Self.checkIntervalSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkForUpdates(userInitiated: false)
            }
        }

        // Gentle post-launch check if > 12h since last check
        let lastTs = defaults.double(forKey: Self.lastCheckDefaultsKey)
        let elapsed = Date().timeIntervalSince1970 - lastTs
        if lastTs <= 0 || elapsed >= Self.checkIntervalSeconds {
            initialCheckTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(12))
                guard !Task.isCancelled, let self, self.store.settings.autoUpdateEnabled else { return }
                self.checkForUpdates(userInitiated: false)
            }
        }
    }

    public func stop() {
        periodicTimer?.invalidate()
        periodicTimer = nil
        initialCheckTask?.cancel()
        initialCheckTask = nil
        activeCheckTask?.cancel()
        activeCheckTask = nil
        freshnessCheckTask?.cancel()
        freshnessCheckTask = nil
        activeVerifyTask?.cancel()
        activeVerifyTask = nil
        cancelDownload()
    }

    /// Queries GitHub Releases API for the latest stable release.
    /// Buffer-first design: NEVER auto-downloads without explicit user confirmation. Discovered releases
    /// always pause in `.available` (unless that exact version was already staged locally).
    public func checkForUpdates(userInitiated: Bool, presentModalOnAvailable: Bool = true) {
        if case .downloading = state { return }
        if case .verifying = state { return }
        if case .installing = state { return }
        // Never allow a background timer to hijack an in-flight user check or download freshness check
        if !userInitiated, case .checking = state { return }

        let priorState = state
        let silentBackgroundReadyCheck: Bool = {
            if !userInitiated, case .readyToInstall = priorState { return true }
            return false
        }()
        isPreviewRelease = false
        previewDismissedTag = nil
        if userInitiated {
            defaults.removeObject(forKey: Self.dismissedBannerTagDefaultsKey)
        }

        freshnessCheckTask?.cancel()
        freshnessCheckTask = nil
        activeCheckTask?.cancel()
        if !silentBackgroundReadyCheck {
            state = .checking
        }

        let apiURL = latestReleaseAPIURL
        let curVersion = currentVersion
        let userAgent = "Niche/\(currentVersionString) (macOS)"
        let savedETag = defaults.string(forKey: Self.lastETagDefaultsKey)

        func handleBackgroundOrUserFailure(_ message: String) {
            if !userInitiated {
                switch priorState {
                case .available, .readyToInstall:
                    self.state = priorState
                default:
                    self.state = .idle
                }
            } else {
                self.state = .failed(message: message)
            }
        }

        activeCheckTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                var req = URLRequest(url: apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
                req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
                req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
                // Conditional ETag request: GitHub's `304 Not Modified` consumes ZERO rate-limit quota!
                if let savedETag, !savedETag.isEmpty {
                    req.setValue(savedETag, forHTTPHeaderField: "If-None-Match")
                }

                let (data, response) = try await URLSession.shared.data(for: req)
                guard !Task.isCancelled else { return }
                guard let http = response as? HTTPURLResponse else {
                    handleBackgroundOrUserFailure(L10n.t("无法解析 GitHub 服务器响应", "Invalid response from GitHub"))
                    return
                }

                self.defaults.set(Date().timeIntervalSince1970, forKey: Self.lastCheckDefaultsKey)

                if http.statusCode == 304 {
                    if silentBackgroundReadyCheck { return }
                    if let cachedData = self.defaults.data(forKey: Self.lastCachedReleaseDefaultsKey),
                       let cachedRelease = try? GitHubReleaseParser.parseRelease(from: cachedData) {
                        self.handleResolvedReleaseResult(
                            .release(cachedRelease),
                            curVersion: curVersion,
                            userInitiated: userInitiated,
                            presentModalOnAvailable: presentModalOnAvailable
                        )
                    } else {
                        self.state = .upToDate(checkedAt: Date(), note: nil)
                    }
                    return
                }
                if http.statusCode == 404 {
                    self.defaults.removeObject(forKey: Self.lastETagDefaultsKey)
                    self.defaults.removeObject(forKey: Self.lastCachedReleaseDefaultsKey)
                    if silentBackgroundReadyCheck { return }
                    self.state = .upToDate(checkedAt: Date(), note: L10n.t("仓库暂未发布 Release", "No releases published yet"))
                    return
                }
                if http.statusCode == 403 || http.statusCode == 429 {
                    // Shared VPN/proxy IPs frequently hit GitHub's 60 req/hr unauthenticated REST limit.
                    // Seamlessly fall back to `github.com/{owner}/{repo}/releases/latest` (zero REST rate limit).
                    let fallbackOutcome = await self.fetchLatestViaWebFallback(userAgent: userAgent)
                    guard !Task.isCancelled else { return }
                    if let fallbackOutcome {
                        // Invalidate stale REST ETag/JSON so a later 304 cannot roll back past this fallback result
                        self.defaults.removeObject(forKey: Self.lastETagDefaultsKey)
                        self.defaults.removeObject(forKey: Self.lastCachedReleaseDefaultsKey)
                        if silentBackgroundReadyCheck, case .readyToInstall(let stagedRel, _, _) = priorState {
                            if case .release(let latest) = fallbackOutcome, latest.version > stagedRel.version {
                                self.handleResolvedReleaseResult(fallbackOutcome, curVersion: curVersion, userInitiated: false, presentModalOnAvailable: false)
                            }
                            return
                        }
                        self.handleResolvedReleaseResult(
                            fallbackOutcome,
                            curVersion: curVersion,
                            userInitiated: userInitiated,
                            presentModalOnAvailable: presentModalOnAvailable
                        )
                        return
                    }
                    handleBackgroundOrUserFailure(L10n.t("GitHub API 限流，请稍后再试", "GitHub API rate-limited — try again later"))
                    return
                }
                guard (200...299).contains(http.statusCode) else {
                    handleBackgroundOrUserFailure(L10n.t("检查更新失败（HTTP \(http.statusCode)）", "Update check failed (HTTP \(http.statusCode))"))
                    return
                }

                guard let release = try GitHubReleaseParser.parseRelease(from: data) else {
                    handleBackgroundOrUserFailure(L10n.t("无法解析 Release 版本号", "Could not parse release version"))
                    return
                }
                if let etag = http.value(forHTTPHeaderField: "ETag"), !etag.isEmpty {
                    self.defaults.set(etag, forKey: Self.lastETagDefaultsKey)
                    self.defaults.set(data, forKey: Self.lastCachedReleaseDefaultsKey)
                }
                if silentBackgroundReadyCheck, case .readyToInstall(let stagedRel, _, _) = priorState {
                    guard release.version > stagedRel.version else { return }
                }
                self.handleResolvedReleaseResult(
                    .release(release),
                    curVersion: curVersion,
                    userInitiated: userInitiated,
                    presentModalOnAvailable: presentModalOnAvailable
                )
            } catch is CancellationError {
                return
            } catch {
                // In China without a proxy, `api.github.com` may time out or reset; fall back through web/mirror probe!
                let fallbackOutcome = await self.fetchLatestViaWebFallback(userAgent: userAgent)
                guard !Task.isCancelled else { return }
                if let fallbackOutcome {
                    self.defaults.set(Date().timeIntervalSince1970, forKey: Self.lastCheckDefaultsKey)
                    self.defaults.removeObject(forKey: Self.lastETagDefaultsKey)
                    self.defaults.removeObject(forKey: Self.lastCachedReleaseDefaultsKey)
                    if silentBackgroundReadyCheck, case .readyToInstall(let stagedRel, _, _) = priorState {
                        if case .release(let latest) = fallbackOutcome, latest.version > stagedRel.version {
                            self.handleResolvedReleaseResult(fallbackOutcome, curVersion: curVersion, userInitiated: false, presentModalOnAvailable: false)
                        }
                        return
                    }
                    self.handleResolvedReleaseResult(
                        fallbackOutcome,
                        curVersion: curVersion,
                        userInitiated: userInitiated,
                        presentModalOnAvailable: presentModalOnAvailable
                    )
                    return
                }
                handleBackgroundOrUserFailure(L10n.t("网络连接失败：\(error.localizedDescription)", "Network error: \(error.localizedDescription)"))
            }
        }
    }

    private enum ResolvedReleaseFetch {
        case noReleasesPublished
        case release(GitHubReleaseInfo)
    }

    /// Pure decision helper: determines the post-check state for a newly discovered release.
    /// Buffer-first invariant: NEVER skips straight to downloading — always pauses in `.available`
    /// unless that exact version was already downloaded and verified locally.
    public static func resolvedStateForDiscoveredRelease(
        _ release: GitHubReleaseInfo,
        currentVersion: SemanticVersion,
        package: SelectedReleasePackage?,
        alreadyStaged: (stagedAppURL: URL, packageURL: URL)?
    ) -> UpdateState {
        if release.isDraft || release.isPrerelease || release.version <= currentVersion {
            return .upToDate(checkedAt: Date(), note: nil)
        }
        if let alreadyStaged {
            return .readyToInstall(
                release: release,
                stagedAppURL: alreadyStaged.stagedAppURL,
                packageURL: alreadyStaged.packageURL
            )
        }
        return .available(release: release, package: package)
    }

    private func handleResolvedReleaseResult(
        _ result: ResolvedReleaseFetch,
        curVersion: SemanticVersion,
        userInitiated: Bool,
        presentModalOnAvailable: Bool = true
    ) {
        switch result {
        case .noReleasesPublished:
            state = .upToDate(checkedAt: Date(), note: L10n.t("仓库暂未发布 Release", "No releases published yet"))
        case .release(let release):
            lastDiscoveredAt = Date()
            if !release.isDraft && !release.isPrerelease && release.version > curVersion {
                // Strictly newer release shipped past the skip waterline -> break skip & prune stale caches off-main
                if let skipped = skippedUpToVersion, release.version > skipped {
                    defaults.removeObject(forKey: Self.dismissedBannerTagDefaultsKey)
                }
                let keepVer = release.version
                Task.detached(priority: .utility) {
                    Self.pruneOldUpdateCaches(keepingAtLeast: keepVer)
                }
            } else {
                // Up to date: prune already-installed and older cached packages off-main
                let installedVer = curVersion
                Task.detached(priority: .utility) {
                    Self.pruneOldUpdateCaches(removingUpToIncluding: installedVer)
                }
            }
            let pkg = ReleaseAssetSelector.selectBestPackage(from: release.assets)
            let staged: (URL, URL)? = {
                guard let cached = existingStagedApp(for: release.version),
                      let pkgURL = existingPackageFile(for: release.version, asset: pkg?.packageAsset) else {
                    return nil
                }
                return (cached, pkgURL)
            }()
            let nextState = Self.resolvedStateForDiscoveredRelease(
                release,
                currentVersion: curVersion,
                package: pkg,
                alreadyStaged: staged
            )
            state = nextState
            if userInitiated && presentModalOnAvailable, case .available(let rel, let selectedPkg) = nextState {
                onUserInitiatedUpdateAvailable?(rel, selectedPkg)
            }
        }
    }

    private func fetchDataWithMirrorFallback(
        originalURL: URL,
        accept: String,
        userAgent: String,
        timeoutPerMirror: TimeInterval = 8,
        timeoutDirect: TimeInterval = 14
    ) async -> (Data, HTTPURLResponse)? {
        let candidates = ReleaseDownloadMirrorResolver.candidateURLs(
            for: originalURL,
            source: store.settings.updateDownloadSource,
            preferChinaInAuto: L10n.isChinese
        )
        for cand in candidates {
            guard !Task.isCancelled else { return nil }
            var req = URLRequest(
                url: cand.url,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: cand.isMirror ? timeoutPerMirror : timeoutDirect
            )
            req.setValue(accept, forHTTPHeaderField: "Accept")
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               !Task.isCancelled,
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode) {
                return (data, http)
            }
        }
        return nil
    }

    private func fetchLatestViaWebFallback(userAgent: String) async -> ResolvedReleaseFetch? {
        guard let webLatestURL = URL(string: "https://github.com/\(owner)/\(repo)/releases/latest") else {
            return nil
        }
        guard let (data, http) = await fetchDataWithMirrorFallback(
            originalURL: webLatestURL,
            accept: "application/json",
            userAgent: userAgent
        ) else {
            return nil
        }

        // When a repository has zero published releases, GitHub redirects `/releases/latest` -> `/releases`
        if let finalPath = http.url?.path, finalPath.hasSuffix("/releases") {
            return .noReleasesPublished
        }

        guard let tag = GitHubReleaseParser.parseWebLatestTag(from: data),
              let version = SemanticVersion(parsing: tag),
              let htmlURL = URL(string: "https://github.com/\(owner)/\(repo)/releases/tag/\(tag)") else {
            return nil
        }

        var assets: [GitHubReleaseAsset] = []
        if let encodedTag = tag.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let assetsURL = URL(string: "https://github.com/\(owner)/\(repo)/releases/expanded_assets/\(encodedTag)") {
            if let (aData, _) = await fetchDataWithMirrorFallback(
                originalURL: assetsURL,
                accept: "text/html",
                userAgent: userAgent
            ),
               let html = String(data: aData, encoding: .utf8) {
                assets = GitHubReleaseParser.parseExpandedAssetsHTML(html, owner: owner, repo: repo, tag: tag)
            }
            guard !Task.isCancelled else { return nil }
        }

        let info = GitHubReleaseInfo(
            tagName: tag,
            version: version,
            title: "Niche \(tag)",
            body: "",
            htmlURL: htmlURL,
            publishedAt: nil,
            isPrerelease: false,
            isDraft: false,
            assets: assets
        )
        return .release(info)
    }

    /// Manually starts downloading an already-discovered release package.
    /// Includes a lightweight ETag freshness guard when the discovered snapshot is older than 10 minutes
    /// (or was previously skipped), ensuring Niche never downloads a superseded version when a newer release exists.
    public func downloadAvailableUpdate() {
        guard case .available(let release, let pkg) = state else { return }
        if isPreviewRelease {
            runSimulatedPreviewDownload(release: release, package: pkg)
            return
        }
        let isStale = lastDiscoveredAt.map { Date().timeIntervalSince($0) >= Self.downloadFreshnessWindow } ?? true
        let wasSkipped = isVersionSkipped(release.version)
        if isStale || wasSkipped {
            verifyLatestBeforeDownload(currentRelease: release, currentPackage: pkg)
            return
        }
        proceedToDownload(release: release, package: pkg)
    }

    private func proceedToDownload(release: GitHubReleaseInfo, package: SelectedReleasePackage?) {
        let hadSkip = isVersionSkipped(release.version)
        if hadSkip {
            defaults.removeObject(forKey: Self.dismissedBannerTagDefaultsKey)
        }
        if let package {
            downloadUpdate(release: release, package: package)
        } else {
            if state != .available(release: release, package: nil) {
                state = .available(release: release, package: nil)
            } else if hadSkip {
                notifyStateObservers()
            }
            NSWorkspace.shared.open(release.htmlURL)
        }
    }

    private func verifyLatestBeforeDownload(
        currentRelease: GitHubReleaseInfo,
        currentPackage: SelectedReleasePackage?
    ) {
        freshnessCheckTask?.cancel()
        state = .checking
        let apiURL = latestReleaseAPIURL
        let curVersion = currentVersion
        let userAgent = "Niche/\(currentVersionString) (macOS)"
        let savedETag = defaults.string(forKey: Self.lastETagDefaultsKey)

        freshnessCheckTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled {
                    self.freshnessCheckTask = nil
                }
            }
            var req = URLRequest(url: apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let savedETag, !savedETag.isEmpty {
                req.setValue(savedETag, forHTTPHeaderField: "If-None-Match")
            }

            var confirmedFresh = false
            var discoveredNewer: GitHubReleaseInfo?

            if let (data, response) = try? await URLSession.shared.data(for: req),
               !Task.isCancelled,
               let http = response as? HTTPURLResponse {
                self.defaults.set(Date().timeIntervalSince1970, forKey: Self.lastCheckDefaultsKey)
                if http.statusCode == 304 {
                    confirmedFresh = true
                } else if (200...299).contains(http.statusCode),
                          let fresh = try? GitHubReleaseParser.parseRelease(from: data) {
                    confirmedFresh = true
                    if !fresh.isDraft, !fresh.isPrerelease, fresh.version > currentRelease.version {
                        if let etag = http.value(forHTTPHeaderField: "ETag"), !etag.isEmpty {
                            self.defaults.set(etag, forKey: Self.lastETagDefaultsKey)
                            self.defaults.set(data, forKey: Self.lastCachedReleaseDefaultsKey)
                        }
                        discoveredNewer = fresh
                    }
                } else if http.statusCode == 403 || http.statusCode == 429 {
                    let fallback = await self.fetchLatestViaWebFallback(userAgent: userAgent)
                    guard !Task.isCancelled else { return }
                    if case .release(let fresh) = fallback {
                        confirmedFresh = true
                        self.defaults.removeObject(forKey: Self.lastETagDefaultsKey)
                        self.defaults.removeObject(forKey: Self.lastCachedReleaseDefaultsKey)
                        if !fresh.isDraft, !fresh.isPrerelease, fresh.version > currentRelease.version {
                            discoveredNewer = fresh
                        }
                    }
                }
            }

            guard !Task.isCancelled else { return }
            if confirmedFresh {
                self.lastDiscoveredAt = Date()
            }
            if let fresh = discoveredNewer {
                self.defaults.removeObject(forKey: Self.dismissedBannerTagDefaultsKey)
                let keepVer = fresh.version
                Task.detached(priority: .utility) {
                    Self.pruneOldUpdateCaches(keepingAtLeast: keepVer)
                }
                let freshPkg = ReleaseAssetSelector.selectBestPackage(from: fresh.assets)
                let staged: (URL, URL)? = {
                    guard let cached = self.existingStagedApp(for: fresh.version),
                          let pkgURL = self.existingPackageFile(for: fresh.version, asset: freshPkg?.packageAsset) else {
                        return nil
                    }
                    return (cached, pkgURL)
                }()
                self.state = Self.resolvedStateForDiscoveredRelease(
                    fresh,
                    currentVersion: curVersion,
                    package: freshPkg,
                    alreadyStaged: staged
                )
                return
            }

            self.proceedToDownload(release: currentRelease, package: currentPackage)
        }
    }

    private func runSimulatedPreviewDownload(release: GitHubReleaseInfo, package: SelectedReleasePackage?) {
        cancelDownloadInternal()
        previewDismissedTag = nil
        let downloadID = UUID()
        activeDownloadID = downloadID
        activeDownloadRelease = release
        activeDownloadPackage = package
        let total = max(package?.packageAsset.size ?? 2_831_155, 1)
        state = .downloading(release: release, progress: 0, receivedBytes: 0, totalBytes: total)

        previewDownloadTask = Task { @MainActor [weak self] in
            let steps = 14
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(90))
                guard !Task.isCancelled, let self, self.activeDownloadID == downloadID else { return }
                let frac = Double(step) / Double(steps)
                let rec = Int64(Double(total) * frac)
                self.state = .downloading(release: release, progress: frac, receivedBytes: rec, totalBytes: total)
            }
            guard !Task.isCancelled, let self, self.activeDownloadID == downloadID else { return }
            self.state = .verifying(release: release)
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, self.activeDownloadID == downloadID else { return }
            self.cleanupDownloadSession()
            self.state = .readyToInstall(
                release: release,
                stagedAppURL: Bundle.main.bundleURL,
                packageURL: release.htmlURL
            )
        }
    }

    /// Downloads the release asset with automatic third-party China mirror failover -> GitHub direct,
    /// live progress, strict SHA-256 verification, and `Niche.app` staging.
    public func downloadUpdate(release: GitHubReleaseInfo, package: SelectedReleasePackage) {
        cancelDownloadInternal()

        let candidates = ReleaseDownloadMirrorResolver.candidateURLs(
            for: package.packageAsset.browserDownloadURL,
            source: store.settings.updateDownloadSource,
            preferChinaInAuto: L10n.isChinese
        )
        activeDownloadRelease = release
        activeDownloadPackage = package
        pendingDownloadCandidates = candidates
        startNextDownloadCandidate(release: release, package: package)
    }

    private func startNextDownloadCandidate(
        release: GitHubReleaseInfo,
        package: SelectedReleasePackage,
        fallbackErrorMessage: String? = nil
    ) {
        guard !pendingDownloadCandidates.isEmpty else {
            cleanupDownloadSession()
            state = .failed(message: fallbackErrorMessage ?? L10n.t("下载更新失败，请稍后重试", "Update download failed — please try again later"))
            return
        }

        // Invalidate previous URLSession before launching the next failover candidate
        activeDownloadTask?.cancel()
        activeDownloadSession?.invalidateAndCancel()
        activeDownloadTask = nil
        activeDownloadSession = nil
        activeDownloadProxy = nil

        let candidate = pendingDownloadCandidates.removeFirst()
        let downloadID = UUID()
        activeDownloadID = downloadID
        activeDownloadCandidate = candidate
        activeDownloadRelease = release
        activeDownloadPackage = package
        state = .downloading(
            release: release,
            progress: 0,
            receivedBytes: 0,
            totalBytes: max(package.packageAsset.size, 0)
        )

        let proxy = DownloadSessionProxy(
            onProgress: { [weak self] received, expected in
                Task { @MainActor [weak self] in
                    guard let self, self.activeDownloadID == downloadID, let rel = self.activeDownloadRelease else { return }
                    let total = expected > 0 ? expected : max(package.packageAsset.size, received)
                    let fraction = total > 0 ? min(max(Double(received) / Double(total), 0), 1) : 0
                    self.state = .downloading(
                        release: rel,
                        progress: fraction,
                        receivedBytes: received,
                        totalBytes: total
                    )
                }
            },
            onFinished: { [weak self] tempLocation, response in
                guard let self else { return }
                let http = response as? HTTPURLResponse
                let status = http?.statusCode ?? 200
                let contentType = http?.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
                let looksLikeHTML = contentType.contains("text/html")
                guard (200...299).contains(status), !looksLikeHTML else {
                    let msg = looksLikeHTML
                        ? L10n.t("镜像节点返回异常页面，正在切换线路…", "Mirror returned an invalid HTML page")
                        : L10n.t("下载更新失败（HTTP \(status)）", "Download failed (HTTP \(status))")
                    Task { @MainActor [weak self] in
                        guard let self, self.activeDownloadID == downloadID else { return }
                        self.startNextDownloadCandidate(release: release, package: package, fallbackErrorMessage: msg)
                    }
                    return
                }
                // Move synchronously out of URLSession's ephemeral temp location before the callback returns!
                let persistedURL: URL?
                do {
                    persistedURL = try Self.moveDownloadedTempFile(tempLocation, version: release.version, filename: package.packageAsset.name)
                } catch {
                    persistedURL = nil
                }
                Task { @MainActor [weak self] in
                    guard let self, self.activeDownloadID == downloadID else { return }
                    let remainingFallbacks = self.pendingDownloadCandidates
                    let usedMirror = candidate.isMirror
                    self.cleanupDownloadSession()
                    guard let pkgURL = persistedURL else {
                        self.state = .failed(message: L10n.t("保存下载安装包失败", "Failed to save downloaded package"))
                        return
                    }
                    self.pendingDownloadCandidates = remainingFallbacks
                    self.activeDownloadCandidate = candidate
                    self.startVerifyAndStage(
                        release: release,
                        package: package,
                        localPackageURL: pkgURL,
                        allowMirrorFailover: usedMirror && !remainingFallbacks.isEmpty
                    )
                }
            },
            onError: { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self, self.activeDownloadID == downloadID else { return }
                    let nsErr = error as NSError
                    if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
                        self.cleanupDownloadSession()
                        self.state = .available(release: release, package: package)
                    } else {
                        let msg = L10n.t("下载失败：\(error.localizedDescription)", "Download failed: \(error.localizedDescription)")
                        self.startNextDownloadCandidate(release: release, package: package, fallbackErrorMessage: msg)
                    }
                }
            }
        )

        let config = URLSessionConfiguration.ephemeral
        // Public China proxies get a brisk 12s connect/read timeout so unresponsive nodes fail over promptly.
        config.timeoutIntervalForRequest = candidate.isMirror ? 12 : 30
        config.timeoutIntervalForResource = candidate.isMirror ? 180 : 300
        let session = URLSession(configuration: config, delegate: proxy, delegateQueue: nil)
        var req = URLRequest(url: candidate.url)
        req.setValue("Niche/\(currentVersionString) (macOS)", forHTTPHeaderField: "User-Agent")
        let task = session.downloadTask(with: req)

        activeDownloadProxy = proxy
        activeDownloadSession = session
        activeDownloadTask = task
        task.resume()
    }

    public func cancelDownload() {
        let rel = activeDownloadRelease
        let pkg = activeDownloadPackage
        cancelDownloadInternal()
        if let rel {
            state = .available(release: rel, package: pkg)
        } else if case .downloading = state {
            state = .idle
        }
    }

    /// Replaces the running `Niche.app` atomically with the verified staged bundle and relaunches Niche.
    /// If running outside a writable `.app` bundle (e.g. dev build or read-only DMG), opens the downloaded installer instead.
    public func installReadyUpdate() {
        guard case .readyToInstall(let release, let stagedAppURL, let packageURL) = state else { return }
        if isPreviewRelease {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.t("预览模式：更新流程已验证完成", "Preview Mode: Update Flow Verified")
            alert.informativeText = L10n.t(
                "当前为本地更新预览（\(release.tagName)），不会替换或重启当前应用。正式发布版本点击此处将自动替换 Niche.app 并重启。",
                "This is a local update preview (\(release.tagName)). No files were modified; real releases will atomically replace and relaunch Niche.app here."
            )
            alert.addButton(withTitle: L10n.t("好", "OK"))
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }

        guard FileManager.default.fileExists(atPath: stagedAppURL.path) else {
            state = .failed(message: L10n.t("已暂存的更新文件不存在，请重新检查更新", "Staged update is missing — please check again"))
            return
        }

        let currentAppURL = Bundle.main.bundleURL
        let parentDir = currentAppURL.deletingLastPathComponent()
        let canReplaceInPlace = currentAppURL.pathExtension.lowercased() == "app"
            && FileManager.default.isWritableFile(atPath: parentDir.path)
            && !currentAppURL.path.hasPrefix("/Volumes/")
            && !currentAppURL.path.contains("/AppTranslocation/")

        guard canReplaceInPlace else {
            // Gracefully open the downloaded DMG / Reveal in Finder if running from read-only volume or dev CLI
            if packageURL.pathExtension.lowercased() == "dmg" {
                NSWorkspace.shared.open(packageURL)
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([stagedAppURL])
            }
            state = .failed(message: L10n.t("当前运行位置不可直接覆盖，已为你打开新版安装包", "Current location is not writable — opened installer instead"))
            return
        }

        state = .installing(release: release)

        do {
            try Self.launchDetachedReplacer(
                oldPID: ProcessInfo.processInfo.processIdentifier,
                stagedAppURL: stagedAppURL,
                targetAppURL: currentAppURL
            )
            // Terminate cleanly so AppDelegate restores tucked menu bar apps before the new version launches
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                NSApp.terminate(nil)
            }
        } catch {
            state = .failed(message: L10n.t("启动更新安装程序失败：\(error.localizedDescription)", "Failed to launch installer: \(error.localizedDescription)"))
        }
    }

    // MARK: - Verification, Extraction & Atomic Swap

    private func startVerifyAndStage(
        release: GitHubReleaseInfo,
        package: SelectedReleasePackage,
        localPackageURL: URL,
        allowMirrorFailover: Bool = false
    ) {
        activeVerifyTask?.cancel()
        activeVerifyTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled {
                    self.activeVerifyTask = nil
                }
            }
            await self.verifyAndStage(
                release: release,
                package: package,
                localPackageURL: localPackageURL,
                allowMirrorFailover: allowMirrorFailover
            )
        }
    }

    private func verifyAndStage(
        release: GitHubReleaseInfo,
        package: SelectedReleasePackage,
        localPackageURL: URL,
        allowMirrorFailover: Bool = false
    ) async {
        state = .verifying(release: release)

        // 1. SHA-256 checksum verification (fail-closed when a `.sha256` sidecar is published)
        var expectedHex = package.packageAsset.sha256DigestHex
        if expectedHex == nil, let shaAsset = package.checksumAsset {
            let userAgent = "Niche/\(currentVersionString) (macOS)"
            if let (data, _) = await fetchDataWithMirrorFallback(
                originalURL: shaAsset.browserDownloadURL,
                accept: "text/plain,*/*",
                userAgent: userAgent
            ),
               let text = String(data: data, encoding: .utf8) {
                expectedHex = ReleaseAssetSelector.parseSHA256Text(text, expectedFilename: package.packageAsset.name)
            }
            guard !Task.isCancelled else { return }
            guard expectedHex != nil else {
                try? FileManager.default.removeItem(at: localPackageURL)
                pendingDownloadCandidates.removeAll()
                state = .failed(message: UpdaterError.checksumFetchFailed.localizedDescription)
                return
            }
        }

        guard !Task.isCancelled else { return }
        let extractResult: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
            do {
                if let expectedHex {
                    let actualHex = try Self.computeFileSHA256(url: localPackageURL)
                    guard actualHex.caseInsensitiveCompare(expectedHex) == .orderedSame else {
                        try? FileManager.default.removeItem(at: localPackageURL)
                        throw UpdaterError.checksumMismatch
                    }
                }
                let stagedApp = try Self.extractAndValidateApp(from: localPackageURL, version: release.version)
                return .success(stagedApp)
            } catch {
                return .failure(error)
            }
        }.value

        guard !Task.isCancelled else { return }
        switch extractResult {
        case .success(let stagedAppURL):
            pendingDownloadCandidates.removeAll()
            state = .readyToInstall(release: release, stagedAppURL: stagedAppURL, packageURL: localPackageURL)
        case .failure(let error):
            if allowMirrorFailover && !pendingDownloadCandidates.isEmpty {
                try? FileManager.default.removeItem(at: localPackageURL)
                startNextDownloadCandidate(
                    release: release,
                    package: package,
                    fallbackErrorMessage: error.localizedDescription
                )
            } else {
                pendingDownloadCandidates.removeAll()
                state = .failed(message: error.localizedDescription)
            }
        }
    }

    private func cancelDownloadInternal() {
        activeDownloadTask?.cancel()
        activeVerifyTask?.cancel()
        activeVerifyTask = nil
        cleanupDownloadSession()
    }

    private func cleanupDownloadSession() {
        activeDownloadID = nil
        freshnessCheckTask?.cancel()
        freshnessCheckTask = nil
        previewDownloadTask?.cancel()
        previewDownloadTask = nil
        activeDownloadTask = nil
        activeDownloadSession?.invalidateAndCancel()
        activeDownloadSession = nil
        activeDownloadProxy = nil
        activeDownloadRelease = nil
        activeDownloadPackage = nil
        pendingDownloadCandidates.removeAll()
        activeDownloadCandidate = nil
    }

    private func existingStagedApp(for version: SemanticVersion) -> URL? {
        guard let dir = Self.updatesCacheDir(for: version) else { return nil }
        let appURL = dir.appendingPathComponent("Niche.app")
        guard FileManager.default.fileExists(atPath: appURL.path),
              Self.validateBundleIdentifier(of: appURL) else {
            return nil
        }
        return appURL
    }

    private func existingPackageFile(for version: SemanticVersion, asset: GitHubReleaseAsset?) -> URL? {
        guard let asset,
              let dir = Self.updatesCacheDir(for: version),
              let safeName = Self.sanitizedPackageFilename(asset.name) else { return nil }
        let pkgURL = dir.appendingPathComponent(safeName)
        return FileManager.default.fileExists(atPath: pkgURL.path) ? pkgURL : nil
    }

    private nonisolated static func sanitizedPackageFilename(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("/"),
              !trimmed.contains("\\"),
              trimmed != ".",
              trimmed != ".." else {
            return nil
        }
        return trimmed
    }

    private nonisolated static func updatesCacheRootDir() -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches
            .appendingPathComponent("dev.niche.app", isDirectory: true)
            .appendingPathComponent("Updates", isDirectory: true)
    }

    private nonisolated static func updatesCacheDir(for version: SemanticVersion) -> URL? {
        let root = updatesCacheRootDir().standardizedFileURL
        let candidate = root.appendingPathComponent(version.description, isDirectory: true).standardizedFileURL
        guard candidate.path.hasPrefix(root.path + "/") else { return nil }
        return candidate
    }

    /// Removes older cached update directories (`version < keepingAtLeast`) so superseded/skipped
    /// packages never linger on disk or get installed accidentally.
    public nonisolated static func pruneOldUpdateCaches(keepingAtLeast minVersion: SemanticVersion, in rootDir: URL? = nil) {
        let fm = FileManager.default
        let root = (rootDir ?? updatesCacheRootDir()).standardizedFileURL
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        for entry in entries {
            guard let entryVer = SemanticVersion(parsing: entry.lastPathComponent),
                  entryVer < minVersion else { continue }
            try? fm.removeItem(at: entry)
        }
    }

    /// Removes cached update directories `<= installedVersion` once up-to-date.
    public nonisolated static func pruneOldUpdateCaches(removingUpToIncluding maxVersion: SemanticVersion, in rootDir: URL? = nil) {
        let fm = FileManager.default
        let root = (rootDir ?? updatesCacheRootDir()).standardizedFileURL
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        for entry in entries {
            guard let entryVer = SemanticVersion(parsing: entry.lastPathComponent),
                  entryVer <= maxVersion else { continue }
            try? fm.removeItem(at: entry)
        }
    }

    private nonisolated static func moveDownloadedTempFile(
        _ tempURL: URL,
        version: SemanticVersion,
        filename: String
    ) throws -> URL {
        let fm = FileManager.default
        guard let dir = updatesCacheDir(for: version),
              let safeName = sanitizedPackageFilename(filename) else {
            throw UpdaterError.extractionFailed
        }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(safeName)
        if fm.fileExists(atPath: dest.path) {
            try fm.removeItem(at: dest)
        }
        try fm.moveItem(at: tempURL, to: dest)
        return dest
    }

    private nonisolated static func computeFileSHA256(url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 256 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func extractAndValidateApp(from packageURL: URL, version: SemanticVersion) throws -> URL {
        let fm = FileManager.default
        guard let dir = updatesCacheDir(for: version) else {
            throw UpdaterError.extractionFailed
        }
        let stagedAppURL = dir.appendingPathComponent("Niche.app")
        if fm.fileExists(atPath: stagedAppURL.path) {
            try fm.removeItem(at: stagedAppURL)
        }

        let ext = packageURL.pathExtension.lowercased()
        if ext == "dmg" {
            let mountPoint = try attachDMGReadOnly(at: packageURL)
            defer { detachDMG(at: mountPoint) }
            guard let sourceApp = findNicheApp(in: mountPoint) else {
                throw UpdaterError.appNotFoundInPackage
            }
            try runTool("/usr/bin/ditto", arguments: [sourceApp.path, stagedAppURL.path])
        } else if ext == "zip" {
            let unpackDir = dir.appendingPathComponent("unpack-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: unpackDir, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: unpackDir) }
            try runTool("/usr/bin/ditto", arguments: ["-xk", packageURL.path, unpackDir.path])
            guard let sourceApp = findNicheApp(in: unpackDir) else {
                throw UpdaterError.appNotFoundInPackage
            }
            try fm.moveItem(at: sourceApp, to: stagedAppURL)
        } else {
            throw UpdaterError.unsupportedPackageFormat
        }

        guard validateBundleIdentifier(of: stagedAppURL) else {
            try? fm.removeItem(at: stagedAppURL)
            throw UpdaterError.invalidBundleIdentifier
        }

        // Verify bundle signature integrity when signed
        let verifyProc = Process()
        verifyProc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        verifyProc.arguments = ["--verify", "--deep", "--strict", stagedAppURL.path]
        verifyProc.standardOutput = FileHandle.nullDevice
        verifyProc.standardError = FileHandle.nullDevice
        try verifyProc.run()
        verifyProc.waitUntilExit()
        guard verifyProc.terminationStatus == 0 else {
            try? fm.removeItem(at: stagedAppURL)
            throw UpdaterError.codeSignatureInvalid
        }

        return stagedAppURL
    }

    private nonisolated static func validateBundleIdentifier(of appURL: URL) -> Bool {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let bid = dict["CFBundleIdentifier"] as? String else {
            return false
        }
        return bid == "dev.niche.app"
    }

    private nonisolated static func findNicheApp(in directory: URL) -> URL? {
        let direct = directory.appendingPathComponent("Niche.app")
        if FileManager.default.fileExists(atPath: direct.path) {
            return direct
        }
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        if let topMatch = items.first(where: { $0.pathExtension.lowercased() == "app" }) {
            return topMatch
        }
        for sub in items {
            let nested = sub.appendingPathComponent("Niche.app")
            if FileManager.default.fileExists(atPath: nested.path) {
                return nested
            }
        }
        return nil
    }

    private nonisolated static func attachDMGReadOnly(at dmgURL: URL) throws -> URL {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        proc.arguments = ["attach", dmgURL.path, "-nobrowse", "-readonly", "-plist"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        let outData = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0,
              let plist = try? PropertyListSerialization.propertyList(from: outData, options: [], format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            throw UpdaterError.dmgMountFailed
        }
        for entity in entities {
            if let mountPath = entity["mount-point"] as? String, !mountPath.isEmpty {
                return URL(fileURLWithPath: mountPath)
            }
        }
        throw UpdaterError.dmgMountFailed
    }

    private nonisolated static func detachDMG(at mountPoint: URL) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        proc.arguments = ["detach", mountPoint.path, "-quiet", "-force"]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try? proc.run()
        proc.waitUntilExit()
    }

    private nonisolated static func runTool(_ path: String, arguments: [String]) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = arguments
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            throw UpdaterError.extractionFailed
        }
    }

    private nonisolated static func launchDetachedReplacer(
        oldPID: pid_t,
        stagedAppURL: URL,
        targetAppURL: URL
    ) throws {
        let backupPath = targetAppURL.path + ".previous-backup"
        let script = """
        OLD_PID="$1"
        STAGED="$2"
        TARGET="$3"
        BACKUP="$4"

        i=0
        while kill -0 "$OLD_PID" 2>/dev/null && [ $i -lt 120 ]; do
            sleep 0.1
            i=$((i + 1))
        done

        rm -rf "$BACKUP"
        if mv "$TARGET" "$BACKUP"; then
            if mv "$STAGED" "$TARGET"; then
                rm -rf "$BACKUP"
                open -n "$TARGET"
            else
                mv "$BACKUP" "$TARGET"
                open -n "$TARGET"
            fi
        else
            open -n "$TARGET"
        fi
        """

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", script, "niche-updater", "\(oldPID)", stagedAppURL.path, targetAppURL.path, backupPath]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
    }

    private enum UpdaterError: LocalizedError {
        case checksumFetchFailed
        case checksumMismatch
        case dmgMountFailed
        case appNotFoundInPackage
        case unsupportedPackageFormat
        case invalidBundleIdentifier
        case codeSignatureInvalid
        case extractionFailed

        var errorDescription: String? {
            switch self {
            case .checksumFetchFailed: return L10n.t("无法获取 SHA-256 校验文件，已中止更新", "Could not fetch SHA-256 checksum file — update aborted")
            case .checksumMismatch: return L10n.t("安装包 SHA-256 校验未通过，已中止更新", "SHA-256 checksum mismatch — update aborted")
            case .dmgMountFailed: return L10n.t("挂载更新 DMG 镜像失败", "Failed to mount update DMG")
            case .appNotFoundInPackage: return L10n.t("更新安装包中未找到 Niche.app", "Niche.app not found in update package")
            case .unsupportedPackageFormat: return L10n.t("不支持的更新包格式", "Unsupported update package format")
            case .invalidBundleIdentifier: return L10n.t("更新包应用标识不匹配（非 dev.niche.app）", "Bundle identifier mismatch (expected dev.niche.app)")
            case .codeSignatureInvalid: return L10n.t("更新包签名校验未通过", "Code signature verification failed")
            case .extractionFailed: return L10n.t("解压更新安装包失败", "Failed to extract update package")
            }
        }
    }
}

private final class DownloadSessionProxy: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private let onFinished: @Sendable (URL, URLResponse?) -> Void
    private let onError: @Sendable (Error) -> Void

    init(
        onProgress: @escaping @Sendable (Int64, Int64) -> Void,
        onFinished: @escaping @Sendable (URL, URLResponse?) -> Void,
        onError: @escaping @Sendable (Error) -> Void
    ) {
        self.onProgress = onProgress
        self.onFinished = onFinished
        self.onError = onError
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        onFinished(location, downloadTask.response)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            onError(error)
        }
    }
}
