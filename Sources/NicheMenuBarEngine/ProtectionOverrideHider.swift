import AppKit
import ApplicationServices
import CoreFoundation
import CoreGraphics
import Darwin
import Foundation
import NicheCore
import notify

/// Pure, unit-testable parsing & list-merge helpers for macOS 27.3+ Protection Override
/// (`com.apple.universalaccess` -> `DisplayInUseState` & `APIUsageLiveActivityHiddenClients`).
public enum ProtectionOverrideLogic {
    public struct DetectedClient: Equatable, Sendable {
        public let id: String
        public let displayName: String

        public init(id: String, displayName: String) {
            self.id = id
            self.displayName = displayName
        }
    }

    public static func normalizeIdentityKey(_ raw: String) -> String {
        if raw.hasPrefix("bundle:") {
            return String(raw.dropFirst("bundle:".count))
        }
        if raw.hasPrefix("path:") {
            return String(raw.dropFirst("path:".count))
        }
        return raw
    }

    /// Parses binary plist `DisplayInUseState` data into active Protection Override client IDs.
    public static func parseDisplayInUseState(_ rawValue: Any?) -> [DetectedClient] {
        guard let data = rawValue as? Data,
              let root = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any],
              let entries = root["clients"] as? [[String: Any]] else {
            return []
        }
        var seen = Set<String>()
        var result: [DetectedClient] = []
        for entry in entries {
            guard let client = entry["client"] as? [String: Any],
                  let rawKey = client["identityKey"] as? String else {
                continue
            }
            let id = normalizeIdentityKey(rawKey)
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            let name = (client["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id
            result.append(DetectedClient(id: id, displayName: name))
        }
        return result
    }

    /// Computes an updated `APIUsageLiveActivityHiddenClients` array preserving existing order
    /// and deduplicating entries.
    public static func updatedHiddenClients(_ current: [String], ids: [String], hidden: Bool) -> [String] {
        var seen = Set<String>()
        let deduped = current.filter { !$0.isEmpty && seen.insert($0).inserted }
        if hidden {
            let additions = ids.filter { !$0.isEmpty && seen.insert($0).inserted }
            return deduped + additions
        }
        let removing = Set(ids)
        return deduped.filter { !removing.contains($0) }
    }

    /// Filters active modifying CGEventTap owners to third-party bundle IDs (metadata-only).
    public static func filterModifyingTapOwners(
        _ taps: [(enabled: Bool, isDefaultTap: Bool, pid: pid_t)],
        excludingBundleID: String? = nil,
        resolveBundleID: (pid_t) -> String?
    ) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tap in taps {
            guard tap.enabled, tap.isDefaultTap, tap.pid > 0 else { continue }
            guard let bid = resolveBundleID(tap.pid),
                  !bid.isEmpty,
                  !bid.hasPrefix("com.apple."),
                  bid != excludingBundleID else {
                continue
            }
            if seen.insert(bid).inserted {
                result.append(bid)
            }
        }
        return result
    }

    public enum FallbackHideAction: Equatable, Sendable {
        case none
        case setDisallowedOnce
        case pulseTrueThenFalse
    }

    /// Pure decision helper determining whether Niche needs to write `group.com.apple.controlcenter.plist`
    /// to hide `AXVisualSupportAgent`. Never pulses `true -> false` when the icon is already hidden.
    public static func plannedFallbackHideAction(
        isBundleAllowedInPlist: Bool?,
        isVisiblyPresentOnMenuBar: Bool,
        forceInitialPulseWhenUntrusted: Bool = false
    ) -> FallbackHideAction {
        if isBundleAllowedInPlist != false {
            return .setDisallowedOnce
        }
        if isVisiblyPresentOnMenuBar || forceInitialPulseWhenUntrusted {
            return .pulseTrueThenFalse
        }
        return .none
    }
}

@MainActor
private final class SingleTargetFilePanelDelegate: NSObject, NSOpenSavePanelDelegate {
    private let targetStandardPath: String

    init(targetURL: URL) {
        self.targetStandardPath = targetURL.resolvingSymlinksInPath().standardizedFileURL.path
    }

    func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
        let std = url.resolvingSymlinksInPath().standardizedFileURL.path
        if std == targetStandardPath { return true }
        // Allow parent directory traversal so the open panel remains navigable to the file.
        return targetStandardPath.hasPrefix(std.hasSuffix("/") ? std : (std + "/"))
    }
}

/// Native macOS 27.3+ hider for the persistent "System & App Protection Override" blue Live Activity
/// menu bar pill (`com.apple.universalaccess` -> `APIUsageLiveActivityHiddenClients`) and its leftover
/// monochrome `AXVisualSupportAgent` fallback status icon (`group.com.apple.controlcenter.plist` ->
/// `trackedApplications`, reusing Niche's existing `NativeControlCenterHider`).
///
/// - **Zero SIP changes, zero sudo, zero Full Disk Access**: requests single-file access to
///   `~/Library/Preferences/com.apple.universalaccess.plist` via native `NSOpenPanel` bookmark.
/// - **Event-driven & zero lock-screen wakeups**: watches `com.apple.coregraphics.eventTapAdded`,
///   app launches, and system wake (plus a low-power 20s timer only while enabled & unlocked).
/// - **Fully reversible**: tracks original per-client states so turning the toggle off restores ONLY
///   what Niche hid without disturbing items the user manually hid in System Settings.
@MainActor
public final class ProtectionOverrideHider {
    public enum AccessMethod: Equatable, Sendable {
        case none
        case securityScopedBookmark
        case fullDiskAccess
    }

    public nonisolated static let axVisualSupportBundleID = "com.apple.accessibility.AXVisualSupportAgent"
    private nonisolated static let universalAccessDomain = "com.apple.universalaccess"
    private nonisolated static let hiddenClientsKey = "APIUsageLiveActivityHiddenClients"
    private nonisolated static let displayInUseStateKey = "DisplayInUseState"
    private nonisolated static let hiddenClientsChangedNotification = "com.apple.accessibility.api-usage.live-activity-hidden-clients.changed"
    private nonisolated static let eventTapAddedNotification = "com.apple.coregraphics.eventTapAdded"
    private nonisolated static let statusItemVisibleCCKey = "NSStatusItem VisibleCC Item-0"

    private nonisolated static let bookmarkDefaultsKey = "dev.niche.universalAccessPlistBookmark"
    private nonisolated static let originalsDefaultsKey = "dev.niche.protectionOverrideOriginalHiddenStates"
    private nonisolated static let fallbackCurrentHostBackupKey = "dev.niche.axFallbackVisibleCurrentHostBackup"
    private nonisolated static let fallbackAnyHostBackupKey = "dev.niche.axFallbackVisibleAnyHostBackup"
    private nonisolated static let fallbackTrackedHiddenKey = "dev.niche.axFallbackTrackedHiddenByNiche"
    private nonisolated static let accessProbeKey = "dev.niche.universalAccessWriteProbe"

    public static let universalAccessPlistURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.universalaccess.plist")
    }()

    private typealias GetHiddenFn = @convention(c) (CFString) -> Bool
    private typealias SetHiddenFn = @convention(c) (CFString, Bool) -> Bool

    private nonisolated static let libAccessibilitySymbols: (get: GetHiddenFn, set: SetHiddenFn)? = {
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27,
              let handle = dlopen("/usr/lib/libAccessibility.dylib", RTLD_LAZY),
              let getSym = dlsym(handle, "_AXAPIUsageLiveActivityHiddenForClient"),
              let setSym = dlsym(handle, "_AXAPIUsageSetLiveActivityHiddenForClient") else {
            return nil
        }
        return (
            unsafeBitCast(getSym, to: GetHiddenFn.self),
            unsafeBitCast(setSym, to: SetHiddenFn.self)
        )
    }()

    /// True on macOS 27.3+ when Apple's `_AXAPIUsageSetLiveActivityHiddenForClient` SPI is present.
    public nonisolated static var isSupportedOnCurrentOS: Bool {
        libAccessibilitySymbols != nil
    }

    private let nativeHider: NativeControlCenterHider
    private let workQueue = DispatchQueue(label: "dev.niche.protectionOverrideHider", qos: .utility)

    private var scopedURL: URL?
    private var isScopeActive = false
    private var cachedWriteAccess: (writable: Bool, checkedAt: CFAbsoluteTime)?

    private var isLiveActivityHidingEnabled = false
    private var isFallbackIconHidingEnabled = false
    private var sessionToken: UInt64 = 0
    private var isScreenLocked = false

    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var eventTapNotifyToken: Int32 = NOTIFY_TOKEN_INVALID
    private var periodicTimer: Timer?
    private var fallbackFlipTask: Task<Void, Never>?

    public var onStatusChanged: (() -> Void)?

    public init(nativeHider: NativeControlCenterHider) {
        self.nativeHider = nativeHider
        restoreSecurityScopedBookmarkIfPresent()
    }

    deinit {
        if eventTapNotifyToken != NOTIFY_TOKEN_INVALID {
            notify_cancel(eventTapNotifyToken)
        }
    }

    // MARK: - Access & Single-File Security-Scoped Bookmark

    private static func isTargetUniversalAccessPlist(_ url: URL) -> Bool {
        url.resolvingSymlinksInPath().standardizedFileURL
            == Self.universalAccessPlistURL.resolvingSymlinksInPath().standardizedFileURL
    }

    public var accessMethod: AccessMethod {
        guard Self.isSupportedOnCurrentOS else { return .none }
        guard hasWriteAccess else { return .none }
        return (scopedURL != nil && isScopeActive) ? .securityScopedBookmark : .fullDiskAccess
    }

    public var hasWriteAccess: Bool {
        guard Self.isSupportedOnCurrentOS else { return false }
        let now = CFAbsoluteTimeGetCurrent()
        if let cached = cachedWriteAccess, (now - cached.checkedAt) < 25.0 {
            return cached.writable
        }
        let ok = Self.probeUniversalAccessWritable()
        cachedWriteAccess = (ok, now)
        return ok
    }

    public func invalidateAccessCache() {
        cachedWriteAccess = nil
    }

    /// Prompts the user with a minimal single-file `NSOpenPanel` pointed directly at
    /// `~/Library/Preferences/com.apple.universalaccess.plist` — zero Full Disk Access needed.
    @discardableResult
    public func requestUniversalAccessFilePermission() -> Bool {
        let target = Self.universalAccessPlistURL
        let delegate = SingleTargetFilePanelDelegate(targetURL: target)

        let panel = NSOpenPanel()
        panel.delegate = delegate
        panel.title = L10n.t("选择实时活动配置文件（免完全磁盘访问）", "Select Live Activity Preferences File (No Full Disk Access)")
        panel.message = L10n.t(
            "仅授权这单个文件（com.apple.universalaccess.plist），即可在 macOS 27 隐藏蓝色保护覆盖实时活动胶囊，无需完全磁盘访问权限。",
            "Grant access only to this single file (com.apple.universalaccess.plist) to hide macOS 27's blue Protection Override Live Activity pill — no Full Disk Access required."
        )
        panel.prompt = L10n.t("仅授权此文件", "Grant File Access")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.showsHiddenFiles = true
        panel.directoryURL = target.deletingLastPathComponent()
        panel.nameFieldStringValue = target.lastPathComponent

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let chosen = panel.url else {
            return false
        }
        guard Self.isTargetUniversalAccessPlist(chosen) else {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.t("未选中正确的配置文件", "Wrong File Selected")
            alert.informativeText = L10n.t(
                "请选择「com.apple.universalaccess.plist」，以仅授权单文件实时活动隐藏权限。",
                "Please select “com.apple.universalaccess.plist” to authorize single-file Live Activity hiding."
            )
            alert.addButton(withTitle: L10n.t("好", "OK"))
            alert.runModal()
            return false
        }

        if let prev = scopedURL, isScopeActive {
            prev.stopAccessingSecurityScopedResource()
            isScopeActive = false
        }
        persistBookmark(for: chosen)
        scopedURL = chosen
        isScopeActive = chosen.startAccessingSecurityScopedResource()
        invalidateAccessCache()
        let ok = hasWriteAccess
        onStatusChanged?()
        return ok
    }

    private func persistBookmark(for url: URL) {
        if let data = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(data, forKey: Self.bookmarkDefaultsKey)
        }
    }

    private func restoreSecurityScopedBookmarkIfPresent() {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkDefaultsKey) else { return }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ), Self.isTargetUniversalAccessPlist(url) else {
            UserDefaults.standard.removeObject(forKey: Self.bookmarkDefaultsKey)
            return
        }
        scopedURL = url
        isScopeActive = url.startAccessingSecurityScopedResource()
        if stale {
            persistBookmark(for: url)
        }
    }

    /// Reads the current number of active Protection Override clients from `DisplayInUseState`
    /// (used for live badge display in the Settings menu bar preview).
    public func liveDetectedClientCount() -> Int {
        guard Self.isSupportedOnCurrentOS else { return 0 }
        CFPreferencesAppSynchronize(Self.universalAccessDomain as CFString)
        let raw = CFPreferencesCopyValue(
            Self.displayInUseStateKey as CFString,
            Self.universalAccessDomain as CFString,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        )
        return ProtectionOverrideLogic.parseDisplayInUseState(raw).count
    }

    // MARK: - Public Lifecycle Control

    /// Applies the user's Live Activity & fallback icon hiding preferences immediately and manages
    /// background event-driven watchers cleanly.
    public func applySettings(hideLiveActivity: Bool, hideFallbackIcon: Bool) {
        guard Self.isSupportedOnCurrentOS else { return }

        let wantLive = hideLiveActivity
        let wantFallback = hideLiveActivity && hideFallbackIcon
        let wasLive = isLiveActivityHidingEnabled
        let wasFallback = isFallbackIconHidingEnabled

        // Idempotent guard: unrelated settings changes must NOT bump `sessionToken` or cancel
        // an in-flight fallback `true -> false` transition!
        if wantLive == wasLive && wantFallback == wasFallback {
            if wantLive {
                startWatchersIfNeeded()
            }
            return
        }

        isLiveActivityHidingEnabled = wantLive
        isFallbackIconHidingEnabled = wantFallback
        sessionToken &+= 1
        let activeToken = sessionToken

        fallbackFlipTask?.cancel()
        fallbackFlipTask = nil

        if wantLive {
            startWatchersIfNeeded()
            if !wasLive {
                // Turning main switch ON: hide Live Activities first, then run a closed-loop
                // `true -> false` transition AFTER macOS spawns the leftover fallback icon.
                if wantFallback {
                    setAXVisualSupportStatusItemHidden()
                }
                hideAllDetectedLiveActivitiesAsync { [weak self] didHideNew in
                    guard let self, self.sessionToken == activeToken, self.isFallbackIconHidingEnabled else { return }
                    self.scheduleClosedLoopFallbackHide(
                        initialDelayMs: 550,
                        token: activeToken,
                        forceInitialPulseWhenUntrusted: didHideNew && !AXDiscoveryService.isAccessibilityTrusted
                    )
                }
            } else if wantFallback && !wasFallback {
                // Main switch already ON, user just toggled the leftover-icon sub-switch ON.
                scheduleClosedLoopFallbackHide(
                    initialDelayMs: 0,
                    token: activeToken,
                    forceInitialPulseWhenUntrusted: !AXDiscoveryService.isAccessibilityTrusted
                )
            } else if !wantFallback && wasFallback {
                // Main switch stays ON, user turned the leftover-icon sub-switch OFF.
                restoreFallbackIcon()
            }
        } else {
            stopWatchers()
            if wasLive {
                // Turning main switch OFF: restore Live Activities FIRST so macOS switches straight
                // back to the blue capsule, and ONLY THEN restore the fallback icon preference —
                // preventing the white leftover icon from flashing before the blue capsule reappears!
                restoreLiveActivitiesHiddenByNicheAsync { [weak self] in
                    guard let self, self.sessionToken == activeToken, !self.isFallbackIconHidingEnabled else { return }
                    guard wasFallback else { return }
                    self.fallbackFlipTask = Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .milliseconds(260))
                        guard let self, self.sessionToken == activeToken, !self.isFallbackIconHidingEnabled else { return }
                        self.restoreFallbackIcon()
                        self.fallbackFlipTask = nil
                    }
                }
            } else if wasFallback {
                restoreFallbackIcon()
            }
        }
    }

    /// Synchronously restores all Live Activities and fallback icon state modified by Niche
    /// (invoked on clean normal quit or Option-key Safe Launch Recovery).
    public func restoreAllSynchronously() {
        guard Self.isSupportedOnCurrentOS else { return }
        sessionToken &+= 1
        isLiveActivityHidingEnabled = false
        isFallbackIconHidingEnabled = false
        fallbackFlipTask?.cancel()
        fallbackFlipTask = nil
        stopWatchers()

        // Restore AXVisualSupportAgent fallback icon if Niche hid it
        restoreFallbackIcon()

        // Restore Live Activities Niche hid (preserving anything user manually hid beforehand)
        let hasOriginals = (UserDefaults.standard.dictionary(forKey: Self.originalsDefaultsKey) as? [String: Bool])?.isEmpty == false
        if hasOriginals {
            workQueue.sync {
                Self.restoreLiveActivitiesHiddenByNicheSync()
            }
        }
    }

    // MARK: - Event-Driven Watchers (Zero Lock-Screen Wakeups)

    private func startWatchersIfNeeded() {
        if workspaceObservers.isEmpty {
            let wsNC = NSWorkspace.shared.notificationCenter
            workspaceObservers.append(
                wsNC.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
                    let bid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier ?? ""
                    Task { @MainActor [weak self] in
                        guard let self, self.isLiveActivityHidingEnabled else { return }
                        self.hideAllDetectedLiveActivitiesAsync()
                        if self.isFallbackIconHidingEnabled,
                           bid == "com.apple.MenuBarAgent" || bid == Self.axVisualSupportBundleID {
                            let tok = self.sessionToken
                            self.scheduleClosedLoopFallbackHide(initialDelayMs: 900, token: tok)
                        }
                    }
                }
            )
            workspaceObservers.append(
                wsNC.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.isLiveActivityHidingEnabled else { return }
                        self.isScreenLocked = false
                        self.hideAllDetectedLiveActivitiesAsync()
                        if self.isFallbackIconHidingEnabled {
                            let tok = self.sessionToken
                            self.scheduleClosedLoopFallbackHide(initialDelayMs: 1000, token: tok)
                        }
                    }
                }
            )
        }

        if distributedObservers.isEmpty {
            let dnc = DistributedNotificationCenter.default()
            distributedObservers.append(
                dnc.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.isScreenLocked = true
                    }
                }
            )
            distributedObservers.append(
                dnc.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.isScreenLocked = false
                        guard self.isLiveActivityHidingEnabled else { return }
                        self.hideAllDetectedLiveActivitiesAsync()
                        if self.isFallbackIconHidingEnabled {
                            self.scheduleClosedLoopFallbackHide(initialDelayMs: 600, token: self.sessionToken)
                        }
                    }
                }
            )
        }

        if eventTapNotifyToken == NOTIFY_TOKEN_INVALID {
            var token: Int32 = NOTIFY_TOKEN_INVALID
            let status = notify_register_dispatch(
                Self.eventTapAddedNotification,
                &token,
                DispatchQueue.main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isLiveActivityHidingEnabled, !self.isScreenLocked else { return }
                    self.hideActiveEventTapOwnersAndDetectedAsync()
                }
            }
            if status == NOTIFY_STATUS_OK {
                eventTapNotifyToken = token
            }
        }

        if periodicTimer == nil {
            let timer = Timer.scheduledTimer(withTimeInterval: 20.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isLiveActivityHidingEnabled, !self.isScreenLocked else { return }
                    self.hideAllDetectedLiveActivitiesAsync()
                    if self.isFallbackIconHidingEnabled {
                        self.ensureFallbackIconDisallowedQuietly()
                    }
                }
            }
            timer.tolerance = 5.0
            periodicTimer = timer
        }
    }

    private func stopWatchers() {
        let wsNC = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers { wsNC.removeObserver(obs) }
        workspaceObservers.removeAll()

        let dnc = DistributedNotificationCenter.default()
        for obs in distributedObservers { dnc.removeObserver(obs) }
        distributedObservers.removeAll()

        if eventTapNotifyToken != NOTIFY_TOKEN_INVALID {
            notify_cancel(eventTapNotifyToken)
            eventTapNotifyToken = NOTIFY_TOKEN_INVALID
        }
        periodicTimer?.invalidate()
        periodicTimer = nil
    }

    // MARK: - Live Activity Hiding (com.apple.universalaccess)

    private func hideAllDetectedLiveActivitiesAsync(completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        let selfBid = Bundle.main.bundleIdentifier ?? "dev.niche.app"
        let activeToken = sessionToken
        workQueue.async { [weak self] in
            let didHideNew = Self.hideDetectedClientsSync(extraBundleIDs: [selfBid])
            DispatchQueue.main.async {
                if let completion {
                    completion(didHideNew)
                } else if didHideNew, let self,
                          self.sessionToken == activeToken,
                          self.isFallbackIconHidingEnabled,
                          self.fallbackFlipTask == nil {
                    // Hiding a newly-active client can cause AXVisualSupportAgent to dismiss its
                    // Live Activity and recreate a fresh `isAllowed: true` fallback status item.
                    self.scheduleClosedLoopFallbackHide(
                        initialDelayMs: 300,
                        token: activeToken,
                        forceInitialPulseWhenUntrusted: !AXDiscoveryService.isAccessibilityTrusted
                    )
                }
            }
        }
    }

    private func hideActiveEventTapOwnersAndDetectedAsync() {
        let selfBid = Bundle.main.bundleIdentifier ?? "dev.niche.app"
        let tapOwners = Self.activeModifyingTapBundleIDs(excluding: nil)
        let activeToken = sessionToken
        workQueue.async { [weak self] in
            let didHideNew = Self.hideDetectedClientsSync(extraBundleIDs: [selfBid] + tapOwners)
            guard didHideNew else { return }
            DispatchQueue.main.async {
                guard let self,
                      self.sessionToken == activeToken,
                      self.isFallbackIconHidingEnabled,
                      self.fallbackFlipTask == nil else { return }
                self.scheduleClosedLoopFallbackHide(
                    initialDelayMs: 300,
                    token: activeToken,
                    forceInitialPulseWhenUntrusted: !AXDiscoveryService.isAccessibilityTrusted
                )
            }
        }
    }

    private func restoreLiveActivitiesHiddenByNicheAsync(completion: (@MainActor @Sendable () -> Void)? = nil) {
        workQueue.async {
            Self.restoreLiveActivitiesHiddenByNicheSync()
            if let completion {
                DispatchQueue.main.async {
                    completion()
                }
            }
        }
    }

    private nonisolated static func activeModifyingTapBundleIDs(excluding excluded: String?) -> [String] {
        var taps = Array(repeating: CGEventTapInformation(), count: 128)
        var count: UInt32 = 0
        guard CGGetEventTapList(UInt32(taps.count), &taps, &count) == .success else { return [] }
        let entries = taps.prefix(Int(min(count, UInt32(taps.count)))).map {
            (enabled: $0.enabled, isDefaultTap: $0.options == .defaultTap, pid: $0.tappingProcess)
        }
        return ProtectionOverrideLogic.filterModifyingTapOwners(entries, excludingBundleID: excluded) { pid in
            NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        }
    }

    @discardableResult
    private nonisolated static func hideDetectedClientsSync(extraBundleIDs: [String]) -> Bool {
        guard let domain = persistedUniversalAccessDomain(),
              let currentHidden = hiddenClientsArray(from: domain) else {
            return false
        }
        var targetIDs = ProtectionOverrideLogic.parseDisplayInUseState(domain[displayInUseStateKey]).map(\.id)
        for bid in extraBundleIDs where !bid.isEmpty && !targetIDs.contains(bid) {
            targetIDs.append(bid)
        }
        let pending = targetIDs.filter { !currentHidden.contains($0) }
        guard !pending.isEmpty else { return false }

        let defaults = UserDefaults.standard
        var originals = (defaults.dictionary(forKey: originalsDefaultsKey) as? [String: Bool]) ?? [:]
        let candidates = pending.filter { originals[$0] == nil }

        guard let after = writeHiddenState(true, forClients: pending, currentSaved: currentHidden) else { return false }
        let newlyHidden = pending.filter { after.contains($0) }
        if !candidates.isEmpty {
            let actuallyHidden = candidates.filter { after.contains($0) }
            if !actuallyHidden.isEmpty {
                for id in actuallyHidden {
                    originals[id] = false
                }
                defaults.set(originals, forKey: originalsDefaultsKey)
            }
        }
        return !newlyHidden.isEmpty
    }

    private nonisolated static func restoreLiveActivitiesHiddenByNicheSync() {
        let defaults = UserDefaults.standard
        guard var originals = defaults.dictionary(forKey: originalsDefaultsKey) as? [String: Bool],
              !originals.isEmpty else {
            return
        }
        guard let domain = persistedUniversalAccessDomain(),
              let currentHidden = hiddenClientsArray(from: domain) else {
            return
        }
        let toUnhide = originals.filter { $0.value == false }.map(\.key).filter { currentHidden.contains($0) }
        if toUnhide.isEmpty {
            defaults.removeObject(forKey: originalsDefaultsKey)
            return
        }
        guard let after = writeHiddenState(false, forClients: toUnhide, currentSaved: currentHidden) else {
            return
        }
        for id in toUnhide where !after.contains(id) {
            originals.removeValue(forKey: id)
        }
        if originals.isEmpty {
            defaults.removeObject(forKey: originalsDefaultsKey)
        } else {
            defaults.set(originals, forKey: originalsDefaultsKey)
        }
    }

    /// Calls Apple's `_AXAPIUsageSetLiveActivityHiddenForClient` first, verifies persistence in a
    /// fresh `defaults export` read, and falls back to `/usr/bin/defaults write` + `notify_post`
    /// if `cfprefsd` ignored the in-process SPI write.
    @discardableResult
    private nonisolated static func writeHiddenState(
        _ hidden: Bool,
        forClients ids: [String],
        currentSaved: [String]
    ) -> [String]? {
        let pending = ids.filter { currentSaved.contains($0) != hidden }
        guard !pending.isEmpty else { return currentSaved }

        if let symbols = libAccessibilitySymbols {
            for id in pending {
                _ = symbols.set(id as CFString, hidden)
            }
        }

        guard let afterSPI = persistedUniversalAccessDomain().flatMap(hiddenClientsArray(from:)) else {
            return nil
        }
        let unsaved = pending.filter { afterSPI.contains($0) != hidden }
        if unsaved.isEmpty {
            return afterSPI
        }

        let updated = ProtectionOverrideLogic.updatedHiddenClients(afterSPI, ids: unsaved, hidden: hidden)
        let args = ["write", universalAccessDomain, hiddenClientsKey, "-array"] + updated
        if runDefaults(args) != nil {
            notify_post(hiddenClientsChangedNotification)
        }
        return persistedUniversalAccessDomain().flatMap(hiddenClientsArray(from:))
    }

    private nonisolated static func persistedUniversalAccessDomain() -> [String: Any]? {
        guard let data = runDefaults(["export", universalAccessDomain, "-"]) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any]
    }

    private nonisolated static func hiddenClientsArray(from domain: [String: Any]) -> [String]? {
        guard let raw = domain[hiddenClientsKey] else { return [] }
        return raw as? [String]
    }

    private nonisolated static func probeUniversalAccessWritable() -> Bool {
        guard runDefaults(["write", universalAccessDomain, accessProbeKey, "-bool", "true"]) != nil else {
            return false
        }
        _ = runDefaults(["delete", universalAccessDomain, accessProbeKey])
        return true
    }

    private nonisolated static func runDefaults(_ arguments: [String]) -> Data? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        proc.arguments = arguments
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return proc.terminationStatus == 0 ? data : nil
    }

    // MARK: - Persistent AXVisualSupportAgent Fallback Icon Hiding (Reuses NativeControlCenterHider)

    /// Conditionally hides `AXVisualSupportAgent` AFTER `initialDelayMs`, verifying actual on-screen
    /// visibility via Accessibility hit-testing so an already-hidden icon NEVER gets pulsed visible.
    private func scheduleClosedLoopFallbackHide(
        initialDelayMs: Int,
        token: UInt64,
        forceInitialPulseWhenUntrusted: Bool = false
    ) {
        setAXVisualSupportStatusItemHidden()
        guard nativeHider.hasAccess else { return }

        fallbackFlipTask?.cancel()
        fallbackFlipTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if initialDelayMs > 0 {
                try? await Task.sleep(for: .milliseconds(initialDelayMs))
                guard !Task.isCancelled, self.sessionToken == token, self.isFallbackIconHidingEnabled else { return }
            }

            self.setAXVisualSupportStatusItemHidden()

            let initialAction = ProtectionOverrideLogic.plannedFallbackHideAction(
                isBundleAllowedInPlist: self.nativeHider.isBundleAllowed(Self.axVisualSupportBundleID),
                isVisiblyPresentOnMenuBar: self.isFallbackIconVisiblyPresentOnMenuBar(),
                forceInitialPulseWhenUntrusted: forceInitialPulseWhenUntrusted
            )
            var didPerformWrite = false
            switch initialAction {
            case .none:
                break
            case .setDisallowedOnce:
                if self.nativeHider.setAllowed(false, forBundleID: Self.axVisualSupportBundleID) {
                    UserDefaults.standard.set(true, forKey: Self.fallbackTrackedHiddenKey)
                    didPerformWrite = true
                }
            case .pulseTrueThenFalse:
                guard await self.performFallbackPulse(token: token) else { return }
                didPerformWrite = true
            }

            // Closed-loop verification: catch fallback icons that macOS spawns late (0.65s–1.85s),
            // performing zero writes whenever the icon is not visibly present. Only exit early once
            // a hide write has already been verified successful.
            for checkDelay in [650, 1200] {
                try? await Task.sleep(for: .milliseconds(checkDelay))
                guard !Task.isCancelled, self.sessionToken == token, self.isFallbackIconHidingEnabled else { return }
                guard self.isFallbackIconVisiblyPresentOnMenuBar() else {
                    if didPerformWrite {
                        self.fallbackFlipTask = nil
                        return
                    }
                    continue
                }
                self.setAXVisualSupportStatusItemHidden()
                guard await self.performFallbackPulse(token: token) else { return }
                didPerformWrite = true
            }
            self.fallbackFlipTask = nil
        }
    }

    /// Sends a tight 150ms `isAllowed: true -> false` edge for `AXVisualSupportAgent`. If this task
    /// is cancelled mid-sleep by an overlapping watcher while fallback hiding is still enabled, always
    /// completes the `false` write immediately so the icon is never left dangling at `isAllowed = true`.
    private func performFallbackPulse(token: UInt64) async -> Bool {
        let pulsedTrue = nativeHider.setAllowed(true, forBundleID: Self.axVisualSupportBundleID)
        try? await Task.sleep(for: .milliseconds(150))
        if Task.isCancelled || sessionToken != token || !isFallbackIconHidingEnabled {
            if pulsedTrue && isFallbackIconHidingEnabled {
                if nativeHider.setAllowed(false, forBundleID: Self.axVisualSupportBundleID) {
                    UserDefaults.standard.set(true, forKey: Self.fallbackTrackedHiddenKey)
                }
            }
            return false
        }
        if nativeHider.setAllowed(false, forBundleID: Self.axVisualSupportBundleID) {
            UserDefaults.standard.set(true, forKey: Self.fallbackTrackedHiddenKey)
        }
        return true
    }

    private func ensureFallbackIconDisallowedQuietly() {
        setAXVisualSupportStatusItemHidden()
        guard nativeHider.hasAccess else { return }
        let action = ProtectionOverrideLogic.plannedFallbackHideAction(
            isBundleAllowedInPlist: nativeHider.isBundleAllowed(Self.axVisualSupportBundleID),
            isVisiblyPresentOnMenuBar: isFallbackIconVisiblyPresentOnMenuBar()
        )
        switch action {
        case .none:
            return
        case .setDisallowedOnce:
            if nativeHider.setAllowed(false, forBundleID: Self.axVisualSupportBundleID) {
                UserDefaults.standard.set(true, forKey: Self.fallbackTrackedHiddenKey)
            }
        case .pulseTrueThenFalse:
            if fallbackFlipTask == nil {
                scheduleClosedLoopFallbackHide(
                    initialDelayMs: 0,
                    token: sessionToken,
                    forceInitialPulseWhenUntrusted: false
                )
            }
        }
    }

    /// Uses Niche's existing Accessibility permission to verify in <1ms whether `AXVisualSupportAgent`
    /// is **actually** on screen in the top menu bar. On macOS 27, hidden status items retain a stale
    /// cached `AXFrame` under `AXExtrasMenuBar`, so we confirm true visibility with a top-level
    /// `AXUIElementCopyElementAtPosition` hit-test at each status item's center.
    private func isFallbackIconVisiblyPresentOnMenuBar() -> Bool {
        guard AXDiscoveryService.isAccessibilityTrusted,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.axVisualSupportBundleID)
                .first(where: { !$0.isTerminated }) else {
            return false
        }
        let pid = app.processIdentifier
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.06)
        var barObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXExtrasMenuBarAttribute as CFString, &barObj) == .success,
              let barElem = barObj,
              CFGetTypeID(barElem) == AXUIElementGetTypeID() else {
            return false
        }
        let bar = barElem as! AXUIElement
        AXUIElementSetMessagingTimeout(bar, 0.06)
        var kidsObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar, kAXChildrenAttribute as CFString, &kidsObj) == .success,
              let rawChildren = kidsObj as? [AnyObject],
              !rawChildren.isEmpty else {
            return false
        }
        let children: [AXUIElement] = rawChildren.compactMap { obj in
            CFGetTypeID(obj) == AXUIElementGetTypeID() ? (obj as! AXUIElement) : nil
        }
        guard !children.isEmpty else { return false }

        let bands = MenuBarGeometry.liveMenuBarBands()
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, 0.06)
        for child in children {
            AXUIElementSetMessagingTimeout(child, 0.06)
            guard let frame = AXDiscoveryService.copyAXFrameStatic(child),
                  MenuBarGeometry.isValidMenuBarFrame(frame, in: bands) else {
                continue
            }
            var hit: AXUIElement?
            let err = AXUIElementCopyElementAtPosition(
                systemWide,
                Float(frame.midX),
                Float(frame.midY),
                &hit
            )
            guard err == .success, let hitElem = hit else { continue }
            var hitPID: pid_t = 0
            if AXUIElementGetPid(hitElem, &hitPID) == .success, hitPID == pid {
                return true
            }
        }
        return false
    }

    private func setAXVisualSupportStatusItemHidden() {
        let domain = Self.axVisualSupportBundleID as CFString
        let key = Self.statusItemVisibleCCKey as CFString
        let scopes: [(CFString, String)] = [
            (kCFPreferencesCurrentHost, Self.fallbackCurrentHostBackupKey),
            (kCFPreferencesAnyHost, Self.fallbackAnyHostBackupKey)
        ]
        let defaults = UserDefaults.standard
        for (host, backupKey) in scopes {
            CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, host)
            let raw = CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser, host)
            if (raw as? Bool) == false { continue }
            if defaults.object(forKey: backupKey) == nil {
                defaults.set(raw == nil ? "missing" : "1", forKey: backupKey)
            }
            CFPreferencesSetValue(key, kCFBooleanFalse, domain, kCFPreferencesCurrentUser, host)
            CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, host)
        }
    }

    private func restoreFallbackIcon() {
        let defaults = UserDefaults.standard
        let domain = Self.axVisualSupportBundleID as CFString
        let key = Self.statusItemVisibleCCKey as CFString
        let scopes: [(CFString, String)] = [
            (kCFPreferencesCurrentHost, Self.fallbackCurrentHostBackupKey),
            (kCFPreferencesAnyHost, Self.fallbackAnyHostBackupKey)
        ]
        for (host, backupKey) in scopes {
            guard let original = defaults.string(forKey: backupKey) else { continue }
            let val: CFPropertyList? = (original == "missing") ? nil : kCFBooleanTrue
            CFPreferencesSetValue(key, val, domain, kCFPreferencesCurrentUser, host)
            CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, host)
            defaults.removeObject(forKey: backupKey)
        }

        if defaults.bool(forKey: Self.fallbackTrackedHiddenKey) {
            if nativeHider.hasAccess {
                _ = nativeHider.setAllowed(true, forBundleID: Self.axVisualSupportBundleID)
            }
            defaults.removeObject(forKey: Self.fallbackTrackedHiddenKey)
        }
    }
}
