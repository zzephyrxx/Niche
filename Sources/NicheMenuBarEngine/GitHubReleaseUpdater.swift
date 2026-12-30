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
        defaults.string(forKey: Self.dismissedBannerTagDefaultsKey)
    }

    /// Snoozes the alcove header update pill for `tagName` (until a newer version ships or user manually checks).
    public func dismissUpdateBanner(for tagName: String) {
        defaults.set(tagName, forKey: Self.dismissedBannerTagDefaultsKey)
        notifyStateObservers()
    }

    public func clearDismissedUpdateBanner() {
        defaults.removeObject(forKey: Self.dismissedBannerTagDefaultsKey)
        notifyStateObservers()
    }

    public var activePanelBanner: PanelUpdateBanner? {
        Self.resolvePanelBanner(for: state, dismissedTag: dismissedBannerTag)
    }

    public static func resolvePanelBanner(for state: UpdateState, dismissedTag: String?) -> PanelUpdateBanner? {
        switch state {
        case .readyToInstall(let release, _, _):
            guard dismissedTag != release.tagName else { return nil }
            return PanelUpdateBanner(tagName: release.tagName, version: release.version, isReadyToInstall: true)
        case .available(let release, _):
            guard dismissedTag != release.tagName else { return nil }
            return PanelUpdateBanner(tagName: release.tagName, version: release.version, isReadyToInstall: false)
        default:
            return nil
        }
    }

    private var periodicTimer: Timer?
    private var initialCheckTask: Task<Void, Never>?
    private var activeCheckTask: Task<Void, Never>?
    private var activeDownloadProxy: DownloadSessionProxy?
    private var activeDownloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?
    private var activeDownloadRelease: GitHubReleaseInfo?
    private var activeDownloadPackage: SelectedReleasePackage?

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
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.2.0"
    }

    public var currentVersion: SemanticVersion {
        SemanticVersion(parsing: currentVersionString) ?? SemanticVersion(major: 0, minor: 2, patch: 0)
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
        cancelDownload()
    }

    /// Queries GitHub Releases API for the latest stable release.
    /// If `autoUpdateEnabled` is on and a newer version with a downloadable package is found,
    /// automatically downloads, verifies, and stages it ready to install.
    public func checkForUpdates(userInitiated: Bool) {
        if case .downloading = state { return }
        if case .verifying = state { return }
        if case .installing = state { return }

        // If an update is already staged and ready, keep it ready unless user explicitly re-checks
        if !userInitiated, case .readyToInstall = state { return }
        if userInitiated {
            defaults.removeObject(forKey: Self.dismissedBannerTagDefaultsKey)
        }

        activeCheckTask?.cancel()
        state = .checking

        let apiURL = latestReleaseAPIURL
        let curVersion = currentVersion
        let userAgent = "Niche/\(currentVersionString) (macOS)"
        let savedETag = defaults.string(forKey: Self.lastETagDefaultsKey)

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
                    self.state = .failed(message: L10n.t("无法解析 GitHub 服务器响应", "Invalid response from GitHub"))
                    return
                }

                self.defaults.set(Date().timeIntervalSince1970, forKey: Self.lastCheckDefaultsKey)

                if http.statusCode == 304 {
                    if let cachedData = self.defaults.data(forKey: Self.lastCachedReleaseDefaultsKey),
                       let cachedRelease = try? GitHubReleaseParser.parseRelease(from: cachedData) {
                        self.handleResolvedReleaseResult(.release(cachedRelease), curVersion: curVersion)
                    } else {
                        self.state = .upToDate(checkedAt: Date(), note: nil)
                    }
                    return
                }
                if http.statusCode == 404 {
                    self.defaults.removeObject(forKey: Self.lastETagDefaultsKey)
                    self.defaults.removeObject(forKey: Self.lastCachedReleaseDefaultsKey)
                    self.state = .upToDate(checkedAt: Date(), note: L10n.t("仓库暂未发布 Release", "No releases published yet"))
                    return
                }
                if http.statusCode == 403 || http.statusCode == 429 {
                    // Shared VPN/proxy IPs frequently hit GitHub's 60 req/hr unauthenticated REST limit.
                    // Seamlessly fall back to `github.com/{owner}/{repo}/releases/latest` (zero REST rate limit).
                    if let fallbackOutcome = await self.fetchLatestViaWebFallback(userAgent: userAgent) {
                        self.handleResolvedReleaseResult(fallbackOutcome, curVersion: curVersion)
                        return
                    }
                    self.state = .failed(message: L10n.t("GitHub API 限流，请稍后再试", "GitHub API rate-limited — try again later"))
                    return
                }
                guard (200...299).contains(http.statusCode) else {
                    self.state = .failed(message: L10n.t("检查更新失败（HTTP \(http.statusCode)）", "Update check failed (HTTP \(http.statusCode))"))
                    return
                }

                guard let release = try GitHubReleaseParser.parseRelease(from: data) else {
                    self.state = .failed(message: L10n.t("无法解析 Release 版本号", "Could not parse release version"))
                    return
                }
                if let etag = http.value(forHTTPHeaderField: "ETag"), !etag.isEmpty {
                    self.defaults.set(etag, forKey: Self.lastETagDefaultsKey)
                    self.defaults.set(data, forKey: Self.lastCachedReleaseDefaultsKey)
                }
                self.handleResolvedReleaseResult(.release(release), curVersion: curVersion)
            } catch is CancellationError {
                return
            } catch {
                if !userInitiated {
                    // Stay quiet on background offline failure so idle UX never flashes red errors
                    self.state = .idle
                } else {
                    self.state = .failed(message: L10n.t("网络连接失败：\(error.localizedDescription)", "Network error: \(error.localizedDescription)"))
                }
            }
        }
    }

    private enum ResolvedReleaseFetch {
        case noReleasesPublished
        case release(GitHubReleaseInfo)
    }

    private func handleResolvedReleaseResult(_ result: ResolvedReleaseFetch, curVersion: SemanticVersion) {
        switch result {
        case .noReleasesPublished:
            state = .upToDate(checkedAt: Date(), note: L10n.t("仓库暂未发布 Release", "No releases published yet"))
        case .release(let release):
            if release.isDraft || release.isPrerelease || release.version <= curVersion {
                state = .upToDate(checkedAt: Date(), note: nil)
                return
            }
            let pkg = ReleaseAssetSelector.selectBestPackage(from: release.assets)
            if let cached = existingStagedApp(for: release.version),
               let pkgURL = existingPackageFile(for: release.version, asset: pkg?.packageAsset) {
                state = .readyToInstall(release: release, stagedAppURL: cached, packageURL: pkgURL)
                return
            }
            if store.settings.autoUpdateEnabled, let pkg {
                downloadUpdate(release: release, package: pkg)
            } else {
                state = .available(release: release, package: pkg)
            }
        }
    }

    private func fetchLatestViaWebFallback(userAgent: String) async -> ResolvedReleaseFetch? {
        guard let webLatestURL = URL(string: "https://github.com/\(owner)/\(repo)/releases/latest") else {
            return nil
        }
        var req = URLRequest(url: webLatestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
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
            var aReq = URLRequest(url: assetsURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            aReq.setValue("text/html", forHTTPHeaderField: "Accept")
            aReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let (aData, aResp) = try? await URLSession.shared.data(for: aReq),
               let aHttp = aResp as? HTTPURLResponse, (200...299).contains(aHttp.statusCode),
               let html = String(data: aData, encoding: .utf8) {
                assets = GitHubReleaseParser.parseExpandedAssetsHTML(html, owner: owner, repo: repo, tag: tag)
            }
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
    public func downloadAvailableUpdate() {
        guard case .available(let release, let pkg) = state else { return }
        if let pkg {
            downloadUpdate(release: release, package: pkg)
        } else {
            NSWorkspace.shared.open(release.htmlURL)
        }
    }

    /// Downloads the release asset with live progress, verifies SHA-256 (if published), and stages `Niche.app`.
    public func downloadUpdate(release: GitHubReleaseInfo, package: SelectedReleasePackage) {
        cancelDownloadInternal()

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
                    guard let self, let rel = self.activeDownloadRelease else { return }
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
                let status = (response as? HTTPURLResponse)?.statusCode ?? 200
                guard (200...299).contains(status) else {
                    Task { @MainActor [weak self] in
                        self?.cleanupDownloadSession()
                        self?.state = .failed(message: L10n.t("下载更新失败（HTTP \(status)）", "Download failed (HTTP \(status))"))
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
                    guard let self else { return }
                    self.cleanupDownloadSession()
                    guard let pkgURL = persistedURL else {
                        self.state = .failed(message: L10n.t("保存下载安装包失败", "Failed to save downloaded package"))
                        return
                    }
                    await self.verifyAndStage(release: release, package: package, localPackageURL: pkgURL)
                }
            },
            onError: { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.cleanupDownloadSession()
                    let nsErr = error as NSError
                    if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
                        self.state = .available(release: release, package: package)
                    } else {
                        self.state = .failed(message: L10n.t("下载失败：\(error.localizedDescription)", "Download failed: \(error.localizedDescription)"))
                    }
                }
            }
        )

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        let session = URLSession(configuration: config, delegate: proxy, delegateQueue: nil)
        var req = URLRequest(url: package.packageAsset.browserDownloadURL)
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

    private func verifyAndStage(
        release: GitHubReleaseInfo,
        package: SelectedReleasePackage,
        localPackageURL: URL
    ) async {
        state = .verifying(release: release)

        // 1. Optional SHA-256 checksum verification (via GitHub asset digest or `.sha256` sidecar file)
        var expectedHex = package.packageAsset.sha256DigestHex
        if expectedHex == nil, let shaAsset = package.checksumAsset {
            var req = URLRequest(url: shaAsset.browserDownloadURL, timeoutInterval: 15)
            req.setValue("Niche/\(currentVersionString) (macOS)", forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let text = String(data: data, encoding: .utf8) {
                expectedHex = ReleaseAssetSelector.parseSHA256Text(text, expectedFilename: package.packageAsset.name)
            }
        }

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

        switch extractResult {
        case .success(let stagedAppURL):
            state = .readyToInstall(release: release, stagedAppURL: stagedAppURL, packageURL: localPackageURL)
        case .failure(let error):
            state = .failed(message: error.localizedDescription)
        }
    }

    private func cancelDownloadInternal() {
        activeDownloadTask?.cancel()
        cleanupDownloadSession()
    }

    private func cleanupDownloadSession() {
        activeDownloadTask = nil
        activeDownloadSession?.invalidateAndCancel()
        activeDownloadSession = nil
        activeDownloadProxy = nil
        activeDownloadRelease = nil
        activeDownloadPackage = nil
    }

    private func existingStagedApp(for version: SemanticVersion) -> URL? {
        let appURL = Self.updatesCacheDir(for: version).appendingPathComponent("Niche.app")
        guard FileManager.default.fileExists(atPath: appURL.path),
              Self.validateBundleIdentifier(of: appURL) else {
            return nil
        }
        return appURL
    }

    private func existingPackageFile(for version: SemanticVersion, asset: GitHubReleaseAsset?) -> URL? {
        guard let asset else { return nil }
        let pkgURL = Self.updatesCacheDir(for: version).appendingPathComponent(asset.name)
        return FileManager.default.fileExists(atPath: pkgURL.path) ? pkgURL : nil
    }

    private nonisolated static func updatesCacheDir(for version: SemanticVersion) -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches
            .appendingPathComponent("dev.niche.app", isDirectory: true)
            .appendingPathComponent("Updates", isDirectory: true)
            .appendingPathComponent(version.description, isDirectory: true)
    }

    private nonisolated static func moveDownloadedTempFile(
        _ tempURL: URL,
        version: SemanticVersion,
        filename: String
    ) throws -> URL {
        let fm = FileManager.default
        let dir = updatesCacheDir(for: version)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeName = URL(fileURLWithPath: filename).lastPathComponent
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
        let dir = updatesCacheDir(for: version)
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
        case checksumMismatch
        case dmgMountFailed
        case appNotFoundInPackage
        case unsupportedPackageFormat
        case invalidBundleIdentifier
        case codeSignatureInvalid
        case extractionFailed

        var errorDescription: String? {
            switch self {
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
