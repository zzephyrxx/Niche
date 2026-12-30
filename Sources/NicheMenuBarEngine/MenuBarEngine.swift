import AppKit
import ApplicationServices
import Foundation
import NicheCore

@MainActor
public protocol MenuBarBackend: AnyObject {
    var backendName: String { get }
    /// True on macOS 27+ (native per-app Control Center hiding — zero mouse drag, zero `»` chevron).
    var usesNativePerAppHiding: Bool { get }
}

@MainActor
public final class UnifiedSceneBackend: MenuBarBackend {
    public let backendName = "NativePerAppBackend (macOS 27+)"
    public let usesNativePerAppHiding = true
    public init() {}
}

@MainActor
public final class SequoiaBackend: MenuBarBackend {
    public let backendName = "SequoiaBackend (macOS 15–26)"
    public let usesNativePerAppHiding = false
    public init() {}
}

@MainActor
public enum MenuBarBackendFactory {
    public static func makeForCurrentOS() -> any MenuBarBackend {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return major >= 27 ? UnifiedSceneBackend() : SequoiaBackend()
    }
}

/// High-level Niche menu bar coordinator:
/// - **macOS 27+**: Uses Apple's native per-app visibility toggle (`NativeControlCenterHider`) with
///   with one Niche icon and no spacer. Some clicks require a temporary reveal.
/// - **Single Source of Truth**: All running tucked apps stored in `LayoutStore` are ALWAYS surfaced
///   in Niche's alcove even when macOS hides their live `AXExtrasMenuBar` entry.
/// - **macOS 15–26**: Falls back cleanly to legacy spacer hiding.
@MainActor
public final class MenuBarEngine {
    public let backend: any MenuBarBackend
    public let store: LayoutStore
    public let discovery: AXDiscoveryService
    public let hider: SingleIconHider
    public let nativeHider: NativeControlCenterHider
    public let legacyMover: CmdDragMover
    public let inputSources: InputSourceBridge
    public let iconCapture: LiveIconCapture

    public private(set) var items: [MenuBarItem] = []
    public private(set) var lastDiscoveryMs: Double = 0
    private var explicitStatusMessage: String?

    public var lastStatusMessage: String {
        explicitStatusMessage ?? L10n.t("拖入图标即隐藏收纳", "Drag icons here to hide")
    }

    private var activePopupWatchTasks: [String: Task<Void, Never>] = [:]
    private var exitWatchSources: [pid_t: DispatchSourceProcess] = [:]
    private var exitWatchExpiryTasks: [pid_t: Task<Void, Never>] = [:]
    private var isPanelOpenForExitWatch = false
    private var menuReferences: [StatusItemClick.Key: SendableAXElement] = [:]
    private var waitForMenuDismissal: Set<StatusItemClick.Key> = []
    private var retryVisibly: Set<StatusItemClick.Key> = []
    private var cachedBundleAliases: [String: [String]] = [:]
    private var lastFullScanTime: CFAbsoluteTime = 0
    private var invokingBundleID: String?
    public var isInvokingItem: Bool { invokingBundleID != nil }

    /// Parent↔helper bundle ID alias map (e.g. `com.google.GeminiMacOS` <-> `com.google.GeminiMacOS.launcher`)
    /// derived from macOS Control Center `menuItemLocations` and embedded `.app/Contents/` helper discovery.
    public func bundleAliasMap() -> [String: [String]] {
        cachedBundleAliases
    }

    public var onItemsUpdated: (([MenuBarItem]) -> Void)?
    public var onStatusMessage: ((String) -> Void)?
    public var onNativePermissionRequired: (() -> Void)?

    public init(store: LayoutStore) {
        self.store = store
        self.backend = MenuBarBackendFactory.makeForCurrentOS()
        self.discovery = AXDiscoveryService()
        self.nativeHider = NativeControlCenterHider()
        self.legacyMover = CmdDragMover()
        self.inputSources = InputSourceBridge()
        self.iconCapture = LiveIconCapture()
        self.hider = SingleIconHider(enableLegacySpacer: !backend.usesNativePerAppHiding)
        self.hider.logoConfig = store.settings.logoConfig

        syncNativeInputSourceIcons()

        self.discovery.onRunningAppsChanged = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.refresh(forceFullScan: false)
            }
        }
        self.discovery.onProcessesTerminated = { [weak self] deadPIDs in
            self?.handleProcessesTerminated(deadPIDs)
        }
    }

    public func syncNativeInputSourceIcons() {
        iconCapture.nativeInputColorIcon = inputSources.activeNativeIcon(preferAppIcon: true, pointSize: 30)
            ?? inputSources.activeNativeIcon(preferAppIcon: false, pointSize: 22)
    }

    public var needsNativeHidingPermission: Bool {
        backend.usesNativePerAppHiding && !nativeHider.hasAccess
    }

    public var hasHiddenItems: Bool {
        items.contains { $0.isInHiddenZone && $0.isManageableItem }
    }

    public func refresh(forceFullScan: Bool = false) {
        let now = CFAbsoluteTimeGetCurrent()
        let hasVisibleInCurrent = items.contains { !$0.isInHiddenZone && $0.isManageableItem }
        let shouldFullScan = forceFullScan || !hasVisibleInCurrent || (now - lastFullScanTime > 6.0)
        if shouldFullScan {
            lastFullScanTime = now
        }

        let dividerX: CGFloat? = backend.usesNativePerAppHiding ? nil : hider.triggerFrameAX?.minX
        let (axFound, ms) = discovery.discover(dividerX: dividerX, forceFullScan: shouldFullScan)
        lastDiscoveryMs = ms

        let runningApps = NSWorkspace.shared.runningApplications.filter {
            !$0.isTerminated && Self.isProcessAlive($0.processIdentifier)
        }
        var runningByBundle: [String: [NSRunningApplication]] = [:]
        for app in runningApps {
            guard let bid = app.bundleIdentifier, !bid.isEmpty else { continue }
            runningByBundle[bid, default: []].append(app)
        }

        let trackedRecords = (backend.usesNativePerAppHiding && nativeHider.hasAccess)
            ? nativeHider.trackedRecords()
            : []
        let aliases = buildBundleAliasMap(runningApps: runningApps, trackedRecords: trackedRecords)
        cachedBundleAliases = aliases

        // Build complete Single-Source-of-Truth item list merging AX-discovered items + running tucked
        // apps + macOS 27 ControlCenter records (deduplicating split parent↔helper bundles so ghost
        // parent shells like `Gemini.app` never shadow their real helper `GeminiAppLauncher.app`!).
        let tuckedKeys = store.allTuckedKeys
        let rawTuckedBundles = Set(tuckedKeys.map { $0.split(separator: "#").first.map(String.init) ?? $0 })
        var expandedTuckedBundles = rawTuckedBundles
        for bid in rawTuckedBundles {
            expandedTuckedBundles.formUnion(aliases[bid] ?? [])
        }
        let nativelyHiddenBundles = backend.usesNativePerAppHiding ? nativeHider.hiddenBundleIDs() : []
        var allHiddenBundles = expandedTuckedBundles.union(nativelyHiddenBundles)
        for bid in Array(allHiddenBundles) {
            allHiddenBundles.formUnion(aliases[bid] ?? [])
        }

        var merged: [MenuBarItem] = []
        var seenBundles = Set<String>()

        for var item in axFound {
            if allHiddenBundles.contains(item.key.bundleID) && item.isManageableItem {
                item.isInHiddenZone = true
            }
            merged.append(item)
            seenBundles.insert(item.key.bundleID)
        }

        // 1. Synthesize live entries for any tucked app currently running whose AXExtrasMenuBar is
        // hidden by macOS 27 (`isAllowed = false` or system overflow) so Niche NEVER loses icons!
        // Skip synthesizing a parent shell if its real menu-bar helper is ALREADY live in `merged`.
        for key in tuckedKeys {
            let bid = key.split(separator: "#").first.map(String.init) ?? key
            let index = Int(key.split(separator: "#").last ?? "") ?? 0
            let itemKey = ItemKey(bundleID: bid, instanceIndex: index)
            guard !merged.contains(where: { $0.key == itemKey }) else { continue }
            let related = aliases[bid] ?? []
            if related.contains(where: { seenBundles.contains($0) }) {
                continue
            }
            // Prefer a running menu-bar helper (if listed in aliases) over a parent shell with no icon.
            let chosenApp: NSRunningApplication? = {
                for helperBid in related {
                    if let helper = runningByBundle[helperBid]?.first { return helper }
                }
                return runningByBundle[bid]?.first
            }()
            guard let running = chosenApp else { continue }
            let resolvedBid = running.bundleIdentifier ?? bid
            let resolvedKey = ItemKey(bundleID: resolvedBid, instanceIndex: index)
            guard !merged.contains(where: { $0.key == resolvedKey }) else { continue }
            let path = running.bundleURL?.path
            let isOutside = path.map { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") } ?? false
            let synthesized = MenuBarItem(
                key: resolvedKey,
                pid: running.processIdentifier,
                appName: resolvedBid == MenuBarItem.inputMethodBundleID ? L10n.t("输入法", "Input Method") : (running.localizedName ?? resolvedBid),
                axTitle: "",
                axDescription: "",
                frame: .zero,
                actions: [],
                isSystemItem: resolvedBid.hasPrefix("com.apple."),
                isOutsideApplications: isOutside,
                appPath: path,
                isInHiddenZone: true
            )
            merged.append(synthesized)
            seenBundles.insert(resolvedBid)
        }

        // 2. Supplement visible Main Menu Bar apps from macOS 27 Control Center's trackedApplications
        // using structured records so split parent/helper apps (Gemini, Orca, WPS) NEVER generate
        // broken ghost parent items when their helper owns the status bar icon!
        if backend.usesNativePerAppHiding && nativeHider.hasAccess {
            let selfBundle = Bundle.main.bundleIdentifier ?? "dev.niche.app"
            let invokingFamily: Set<String> = {
                guard let inv = invokingBundleID else { return [] }
                return Set([inv] + (aliases[inv] ?? []))
            }()
            let watchedFamilies: Set<String> = {
                var s = Set<String>()
                for bid in activePopupWatchTasks.keys {
                    s.insert(bid)
                    s.formUnion(aliases[bid] ?? [])
                }
                return s
            }()

            // Repair a previously interrupted temporary reveal, never an intentional release.
            for rec in trackedRecords where rec.isAllowed {
                let family = rec.allBundleIDs
                if !family.isDisjoint(with: expandedTuckedBundles),
                   family.isDisjoint(with: invokingFamily),
                   family.isDisjoint(with: watchedFamilies) {
                    _ = nativeHider.setAllowed(false, forBundleID: rec.primaryBundleID)
                }
            }

            // When Accessibility is trusted and we JUST finished a full AX scan of every running
            // process, any visible (`isAllowed == true`) app that still wasn't in `axFound` genuinely
            // has no active menu bar icon right now — skip synthesizing unclickable ghosts!
            let trustedFullScanCompleted = AXDiscoveryService.isAccessibilityTrusted && shouldFullScan
            var supplemented: [MenuBarItem] = []

            if !trustedFullScanCompleted {
                for rec in trackedRecords where rec.isAllowed {
                    var family = rec.allBundleIDs
                    for b in Array(family) { family.formUnion(aliases[b] ?? []) }
                    guard !family.contains(selfBundle),
                          family.isDisjoint(with: seenBundles),
                          family.isDisjoint(with: allHiddenBundles) else {
                        continue
                    }
                    // Prefer the menu-item helper bundle from `menuItemLocations` before the parent shell.
                    let orderedCandidates = rec.menuItemBundleIDs + [rec.primaryBundleID]
                    guard let (chosenBid, running) = orderedCandidates.compactMap({ cand -> (String, NSRunningApplication)? in
                        guard !cand.hasPrefix("com.apple.") || cand == MenuBarItem.inputMethodBundleID,
                              let proc = runningByBundle[cand]?.first else { return nil }
                        return (cand, proc)
                    }).first else {
                        continue
                    }
                    let path = running.bundleURL?.path
                    let isOutside = !chosenBid.hasPrefix("com.apple.")
                        && (path.map { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") } ?? false)
                    let visibleItem = MenuBarItem(
                        key: ItemKey(bundleID: chosenBid, instanceIndex: 0),
                        pid: running.processIdentifier,
                        appName: chosenBid == MenuBarItem.inputMethodBundleID ? L10n.t("输入法", "Input Method") : (running.localizedName ?? chosenBid),
                        axTitle: "",
                        axDescription: "",
                        frame: .zero,
                        actions: [],
                        isSystemItem: chosenBid.hasPrefix("com.apple."),
                        isOutsideApplications: isOutside,
                        appPath: path,
                        isInHiddenZone: false
                    )
                    supplemented.append(visibleItem)
                    seenBundles.insert(chosenBid)
                }
                supplemented.sort { $0.displayLabel.localizedCaseInsensitiveCompare($1.displayLabel) == .orderedAscending }
                merged.append(contentsOf: supplemented)
            }
        }

        let livePIDs = Set(merged.map(\.pid))
        menuReferences = menuReferences.filter { livePIDs.contains($0.key.pid) }
        waitForMenuDismissal = waitForMenuDismissal.filter { livePIDs.contains($0.pid) }
        retryVisibly = retryVisibly.filter { livePIDs.contains($0.pid) }
        items = merged

        // Sync any newly discovered hidden items (e.g. legacy spacer mode) into LayoutStore
        if !backend.usesNativePerAppHiding {
            let hiddenKeys = merged.filter { $0.isInHiddenZone && $0.isManageableItem }.map(\.id)
            store.syncHiddenItems(hiddenKeys)
            if !isInvokingItem && activePopupWatchTasks.isEmpty {
                hider.setLegacySpacerCollapsed(true, hasHiddenItems: !hiddenKeys.isEmpty)
            }
        }

        onItemsUpdated?(merged)
        if isPanelOpenForExitWatch {
            watchProcessesForExit(merged.filter(\.isManageableItem).map(\.pid), timeoutSeconds: nil)
        }
    }

    /// Enables zero-polling kernel `NOTE_EXIT` watches for all displayed menu bar PIDs while the
    /// floating panel is open, and releases them when the panel closes so idle overhead stays zero.
    public func setPanelVisibleForExitWatch(_ visible: Bool) {
        isPanelOpenForExitWatch = visible
        if visible {
            watchProcessesForExit(items.filter(\.isManageableItem).map(\.pid), timeoutSeconds: nil)
        } else {
            // Keep only short-lived watches for recently invoked items; release idle panel watches
            for pid in Array(exitWatchSources.keys) where exitWatchExpiryTasks[pid] == nil {
                cancelExitWatch(for: pid)
            }
        }
    }

    /// Startup reconciliation: applies native per-app hiding silently for all saved tucked bundles
    /// with ZERO mouse movement and ZERO flashing!
    public func reconcileOnLaunch() {
        refresh(forceFullScan: true)
        guard backend.usesNativePerAppHiding else { return }

        if nativeHider.hasAccess {
            let tuckedBundles = Set(store.allTuckedKeys.map { $0.split(separator: "#").first.map(String.init) ?? $0 })
            for bid in tuckedBundles {
                _ = nativeHider.setAllowed(false, forBundleID: bid)
            }
            if !tuckedBundles.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) { [weak self] in
                    self?.refresh(forceFullScan: false)
                }
            }
        }
    }

    public func item(atAXPoint point: CGPoint) -> MenuBarItem? {
        if let live = discovery.hitTestMenuBarItem(atAXPoint: point, existingItems: items) {
            return live
        }
        // Retry once after a fast warm/full refresh in case menu bar icons shifted since last open
        let hasCachedFrames = items.contains { $0.frame.width > 0 && !$0.isInHiddenZone }
        refresh(forceFullScan: !hasCachedFrames)
        return discovery.hitTestMenuBarItem(atAXPoint: point, existingItems: items)
    }

    // MARK: - Zero-Mouse Native Tuck & Release (macOS 27+)

    /// Tucks an app into Niche — on macOS 27+, toggles its native `isAllowed = false` silently
    /// with ZERO mouse dragging, ZERO menu bar flashing, and ZERO `»` double arrow!
    public func tuckItem(_ item: MenuBarItem, intoGroupID groupID: UUID? = nil) {
        let bundleID = item.key.bundleID
        activePopupWatchTasks[bundleID]?.cancel()
        activePopupWatchTasks[bundleID] = nil

        if backend.usesNativePerAppHiding {
            guard nativeHider.hasAccess else {
                setStatus(L10n.t("请先授权「完全磁盘访问」以无感隐藏顶栏图标", "Grant Full Disk Access to hide menu bar icons silently"))
                onNativePermissionRequired?()
                return
            }

            performNativeTuckNow(item, intoGroupID: groupID)
            return
        }

        // Legacy macOS 15–26 fallback
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx].isInHiddenZone = true
        }
        store.tuckItem(key: item.id, intoGroupID: groupID)
        setStatus(L10n.t("已收纳「\(item.displayLabel)」", "Tucked \(item.displayLabel)"))
        onItemsUpdated?(items)

        hider.setLegacySpacerCollapsed(false, hasHiddenItems: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self, let trigAX = self.hider.triggerFrameAX else { return }
            let destX = max(120, trigAX.minX - 46)
            self.legacyMover.moveStatusItemAsync(from: item.frame, to: CGPoint(x: destX, y: item.frame.midY)) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                    self?.refresh(forceFullScan: false)
                }
            }
        }
    }

    private func performNativeTuckNow(_ item: MenuBarItem, intoGroupID groupID: UUID?) {
        let ok = nativeHider.setAllowed(false, forBundleID: item.key.bundleID, appPath: item.appPath)
        if ok {
            let aliasKeys = (cachedBundleAliases[item.key.bundleID] ?? []).map { "\($0)#\(item.key.instanceIndex)" }
            store.tuckItem(key: item.id, intoGroupID: groupID, removingAliases: aliasKeys)
            let hiddenFamily = Set([item.key.bundleID] + (cachedBundleAliases[item.key.bundleID] ?? []))
            for idx in items.indices where hiddenFamily.contains(items[idx].key.bundleID) {
                items[idx].isInHiddenZone = true
            }
            setStatus(L10n.t("已收纳并隐藏「\(item.displayLabel)」", "Tucked & hidden \(item.displayLabel)"))
            onItemsUpdated?(items)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.refresh(forceFullScan: false)
            }
        } else {
            setStatus(L10n.t("隐藏失败，请检查「完全磁盘访问」权限", "Failed to hide — check Full Disk Access permission"))
            onNativePermissionRequired?()
        }
    }

    /// Releases an app back to the main menu bar — on macOS 27+, toggles native `isAllowed = true`
    /// silently with ZERO mouse dragging!
    public func releaseItem(_ item: MenuBarItem) {
        let bundleID = item.key.bundleID
        let family = Set([bundleID] + (cachedBundleAliases[bundleID] ?? []))
        for b in family {
            activePopupWatchTasks[b]?.cancel()
            activePopupWatchTasks[b] = nil
        }

        if backend.usesNativePerAppHiding {
            _ = nativeHider.setAllowed(true, forBundleID: bundleID, appPath: item.appPath)
            let aliasKeys = (cachedBundleAliases[bundleID] ?? []).map { "\($0)#\(item.key.instanceIndex)" }
            store.releaseItem(key: item.id, removingAliases: aliasKeys)
            for idx in items.indices where family.contains(items[idx].key.bundleID) {
                items[idx].isInHiddenZone = false
            }
            setStatus(L10n.t("已放回主菜单栏：「\(item.displayLabel)」", "Restored \(item.displayLabel) to menu bar"))
            onItemsUpdated?(items)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.refresh(forceFullScan: false)
            }
            return
        }

        // Legacy macOS 15–26 fallback
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx].isInHiddenZone = false
        }
        store.releaseItem(key: item.id)
        setStatus(L10n.t("已放回主菜单栏：「\(item.displayLabel)」", "Restored \(item.displayLabel) to menu bar"))
        onItemsUpdated?(items)

        hider.setLegacySpacerCollapsed(false, hasHiddenItems: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self, let trigAX = self.hider.triggerFrameAX else { return }
            let destX = trigAX.maxX + 46
            self.legacyMover.moveStatusItemAsync(from: item.frame, to: CGPoint(x: destX, y: item.frame.midY)) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                    self?.refresh(forceFullScan: false)
                }
            }
        }
    }

    // MARK: - Left & Right Click Invocation + Cursor-Anchored Menu Mirroring & Popup Relocation

    public func invokeItem(
        _ item: MenuBarItem,
        rightClick: Bool,
        anchor: PopupAnchor,
        completion: @escaping @MainActor (InvokeOutcome) -> Void
    ) {
        guard !isInvokingItem else {
            completion(InvokeOutcome(itemID: item.id, method: "Busy", success: false,
                                     latencyMs: 0, detail: L10n.t("正在处理上一次点击", "Still handling previous click")))
            return
        }
        invokingBundleID = item.key.bundleID
        let start = CFAbsoluteTimeGetCurrent()
        func finish(_ method: String, success: Bool, detail: String) {
            invokingBundleID = nil
            setStatus(detail)
            completion(InvokeOutcome(itemID: item.id, method: method, success: success,
                                     latencyMs: (CFAbsoluteTimeGetCurrent() - start) * 1000, detail: detail))
        }

        guard AXDiscoveryService.isAccessibilityTrusted else {
            finish("Accessibility", success: false, detail: L10n.t("请在系统设置中授权 Niche 辅助功能", "Enable Accessibility for Niche in System Settings"))
            return
        }
        let bid = item.key.bundleID
        let candidates = resolveCandidatePIDs(for: item)
        guard !candidates.isEmpty else {
            finish("Unavailable", success: false, detail: L10n.t("应用已退出或重启，请重新打开收纳栏", "App quit or restarted — reopen Niche"))
            return
        }
        let native = backend.usesNativePerAppHiding && item.isInHiddenZone
        let familyKeys = Set([item.id] + (cachedBundleAliases[bid] ?? []).map { "\($0)#\(item.key.instanceIndex)" })
        let originallyTucked = !store.allTuckedKeys.isDisjoint(with: familyKeys)
        let legacy = !backend.usesNativePerAppHiding && item.isInHiddenZone
        let agent = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first
        let click = StatusItemClick(
            item: item,
            rightClick: rightClick,
            menuBarAgentPID: agent?.processIdentifier,
            lastButton: discovery.lastButton(for: item),
            candidatePIDs: candidates
        )
        let button = rightClick ? L10n.t("右键", "Right-clicking") : L10n.t("左键", "Clicking")
        setStatus(L10n.t("正在\(button)点击「\(item.displayLabel)」…", "\(button) \(item.displayLabel)…"))
        for b in Set([bid] + (cachedBundleAliases[bid] ?? [])) {
            activePopupWatchTasks.removeValue(forKey: b)?.cancel()
        }
        let alreadyRevealed = native && nativeHider.isBundleAllowed(bid) == true
        let retry = retryVisibly.remove(click.key) != nil
        let previousMenu = menuReferences.removeValue(forKey: click.key) ?? discovery.attachedMenu(for: click)

        Task { @MainActor in
            // A third-party app can recreate its status item even after a hidden AX click.
            let needsCleanup = legacy || (native && nativeHider.hasAccess)
            var mode: StatusItemClick.Mode = item.isInHiddenZone && !alreadyRevealed ? .hidden : .visible
            @MainActor func stillTucked() -> Bool {
                !originallyTucked || !store.allTuckedKeys.isDisjoint(with: familyKeys)
            }
            @MainActor func reveal() -> Bool {
                guard stillTucked() else { return false }
                if native {
                    guard nativeHider.hasAccess else { return false }
                    guard nativeHider.setAllowed(true, forBundleID: bid, appPath: item.appPath) else { return false }
                } else if legacy {
                    hider.setLegacySpacerCollapsed(false, hasHiddenItems: true)
                }
                mode = .revealed
                return true
            }

            var result: MenuMirrorProbeResult = .needsReveal
            if !retry || mode == .visible {
                result = await Task.detached(priority: .userInitiated) { [mode] in
                    MenuMirrorService.invoke(click, mode: mode, anchor: anchor, previousMenu: previousMenu)
                }.value
            }
            if case .needsReveal = result, reveal() {
                let earlyRehide = native && !waitForMenuDismissal.contains(click.key)
                let onDismissal: MenuMirrorService.OnDismissal = { [self] in
                    guard native, self.invokingBundleID == bid, stillTucked() else { return }
                    _ = self.nativeHider.setAllowed(false, forBundleID: bid, appPath: item.appPath)
                }
                result = await Task.detached(priority: .userInitiated) {
                    MenuMirrorService.invoke(click, mode: .revealed, anchor: anchor,
                                             rehideOnMouseUp: earlyRehide, onDismissal: onDismissal)
                }.value
            }

            var popup: (id: CGWindowID, ownerPID: pid_t)?
            let outcome: (method: String, success: Bool, detail: String)
            switch result {
            case .mirrored(let nodes, let source, _):
                menuReferences[click.key] = source
                // The local menu may remain open indefinitely. Return the original icon
                // to its hidden state before entering AppKit's tracking loop.
                if needsCleanup && stillTucked() {
                    if native {
                        if nativeHider.isBundleAllowed(bid) != false {
                            _ = nativeHider.setAllowed(false, forBundleID: bid, appPath: item.appPath)
                        }
                        mode = .hidden
                    } else if legacy && mode == .revealed && activePopupWatchTasks.isEmpty {
                        hider.setLegacySpacerCollapsed(true, hasHiddenItems: hasHiddenItems)
                        mode = .hidden
                    }
                }
                switch MenuMirrorService.presentMirroredMenu(nodes: nodes, source: source, at: anchor.menuPoint) {
                case .command(let selection):
                    let direct = await Task.detached(priority: .userInitiated) {
                        MenuMirrorService.pressHiddenSelection(selection, menu: source)
                    }.value
                    let ok: Bool
                    if let direct {
                        ok = direct
                    } else if mode != .hidden || reveal() {
                        ok = await Task.detached(priority: .userInitiated) { [mode] in
                            MenuMirrorService.replaySelection(selection, click: click, mode: mode)
                        }.value
                    } else {
                        ok = false
                    }
                    // Keep only the live per-button handle. Re-read every command and
                    // checkmark on the next click, discard invalid references on failure.
                    if !ok { menuReferences[click.key] = nil }
                    outcome = (
                        "AXMenuMirror",
                        ok,
                        ok
                            ? L10n.t("已执行「\(selection.1.last ?? item.displayLabel)」", "Ran \(selection.1.last ?? item.displayLabel)")
                            : L10n.t("菜单已变化或操作失败", "Menu changed or action failed")
                    )
                case .original(let path):
                    menuReferences[click.key] = nil
                    if mode != .hidden || reveal(),
                       case .native(let id, let ownerPID, _) = await Task.detached(priority: .userInitiated, operation: { [mode] in
                           MenuMirrorService.openOriginal(path, click: click, mode: mode)
                       }).value {
                        popup = (id, ownerPID)
                        outcome = ("NativePopup", true, L10n.t("已展开原应用菜单", "Opened native menu"))
                    } else {
                        outcome = ("Unconfirmed", false, L10n.t("无法展开原应用菜单", "Unable to open native menu"))
                    }
                case nil:
                    outcome = ("Cancelled", true, L10n.t("已收起菜单", "Menu dismissed"))
                }
            case .native(let opened, let ownerPID, let positioned):
                popup = (opened, ownerPID)
                outcome = (
                    "NativePopup",
                    true,
                    positioned
                        ? L10n.t("已展开「\(item.displayLabel)」", "Opened \(item.displayLabel)")
                        : L10n.t("应用面板可见，无法移动", "Panel opened at app's native position")
                )
            case .unconfirmed:
                // Never repeat a potentially successful direct action on the same click.
                if mode == .hidden { retryVisibly.insert(click.key) }
                // Some custom popovers close with their anchor. On the next
                // explicit click keep it until dismissal for this button only.
                if native && mode == .revealed && rightClick { waitForMenuDismissal.insert(click.key) }
                let detail = mode == .hidden
                    ? L10n.t("未检测到面板，再点一次将临时显示图标", "No panel detected — click again to briefly reveal icon")
                    : L10n.t("已发送\(button)点击，未检测到可见面板", "Click sent — no visible panel detected")
                outcome = ("Unconfirmed", false, detail)
            case .needsReveal:
                outcome = ("Reveal", false, L10n.t("无法临时显示图标，请检查原生隐藏权限", "Unable to reveal icon — check Native Hide permission"))
            case .failed(let reason):
                outcome = ("Unavailable", false, reason)
            }

            let released = originallyTucked && store.allTuckedKeys.isDisjoint(with: familyKeys)
            if needsCleanup && !released {
                scheduleRehide(item: item, popup: popup)
            }
            // Watch all candidate PIDs via kernel `NOTE_EXIT` so quitting an app from its
            // mirrored or native menu removes its icon from an open alcove instantaneously.
            if outcome.method != "Cancelled" && outcome.method != "Unavailable" {
                watchProcessesForExit(candidates)
            }
            finish(outcome.method, success: outcome.success, detail: outcome.detail)
        }
    }

    /// Immediately prunes terminated PIDs from `items` and notifies the open panel so icons
    /// disappear without needing to close and reopen Niche.
    public func handleProcessesTerminated(_ deadPIDs: Set<pid_t>) {
        guard !deadPIDs.isEmpty else { return }
        for pid in deadPIDs {
            cancelExitWatch(for: pid)
            discovery.forgetPID(pid)
        }
        menuReferences = menuReferences.filter { !deadPIDs.contains($0.key.pid) }
        waitForMenuDismissal = waitForMenuDismissal.filter { !deadPIDs.contains($0.pid) }
        retryVisibly = retryVisibly.filter { !deadPIDs.contains($0.pid) }

        let removedItems = items.filter { deadPIDs.contains($0.pid) }
        guard !removedItems.isEmpty else { return }

        for removed in removedItems {
            let bid = removed.key.bundleID
            activePopupWatchTasks.removeValue(forKey: bid)?.cancel()
        }

        items.removeAll { deadPIDs.contains($0.pid) }
        onItemsUpdated?(items)

        // Follow up with a lightweight refresh in case a sibling helper/parent exited right after
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.refresh(forceFullScan: false)
        }
    }

    /// Attaches a kernel `kqueue` (`NOTE_EXIT`) watch on `pids` so even `LSUIElement`,
    /// background helper, Qt, or Electron processes that bypass `NSWorkspace` notifications trigger
    /// instant icon removal the millisecond they exit.
    public func watchProcessesForExit(_ pids: [pid_t], timeoutSeconds: Double? = 20.0) {
        var alreadyDead = Set<pid_t>()
        for pid in pids where pid > 0 {
            if !Self.isProcessAlive(pid) {
                alreadyDead.insert(pid)
                continue
            }
            if exitWatchSources[pid] == nil {
                let src = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
                src.setEventHandler { [weak self] in
                    Task { @MainActor [weak self] in
                        self?.handleProcessesTerminated([pid])
                    }
                }
                exitWatchSources[pid] = src
                src.resume()
            }

            if let timeoutSeconds {
                exitWatchExpiryTasks[pid]?.cancel()
                exitWatchExpiryTasks[pid] = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(timeoutSeconds))
                    guard !Task.isCancelled, let self, !self.isPanelOpenForExitWatch else { return }
                    self.cancelExitWatch(for: pid)
                }
            }
        }
        if !alreadyDead.isEmpty {
            handleProcessesTerminated(alreadyDead)
        }
    }

    private func cancelExitWatch(for pid: pid_t) {
        exitWatchExpiryTasks.removeValue(forKey: pid)?.cancel()
        if let src = exitWatchSources.removeValue(forKey: pid) {
            src.cancel()
        }
    }

    private nonisolated static func isProcessAlive(_ pid: pid_t) -> Bool {
        guard pid > 0 else { return false }
        if kill(pid, 0) == 0 { return true }
        return errno == EPERM
    }

    func setItemsForTesting(_ newItems: [MenuBarItem]) {
        items = newItems
    }

    /// Brings the target app (or its enclosing parent `.app` for embedded helpers) to the foreground.
    public func activateApplication(for item: MenuBarItem) {
        if let parent = ControlCenterPlistCodec.enclosingAppInfo(forAppPath: item.appPath),
           let runningParent = NSRunningApplication.runningApplications(withBundleIdentifier: parent.bundleID).first {
            runningParent.activate(options: [.activateAllWindows])
            setStatus(L10n.t("已切换到「\(runningParent.localizedName ?? item.displayLabel)」", "Switched to \(runningParent.localizedName ?? item.displayLabel)"))
            return
        }
        if let app = NSRunningApplication(processIdentifier: item.pid)
            ?? NSRunningApplication.runningApplications(withBundleIdentifier: item.key.bundleID).first {
            app.activate(options: [.activateAllWindows])
            setStatus(L10n.t("已切换到「\(item.displayLabel)」", "Switched to \(item.displayLabel)"))
            return
        }
        if let path = item.appPath {
            let launchPath = ControlCenterPlistCodec.enclosingAppInfo(forAppPath: path)?.appPath ?? path
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: launchPath), configuration: .init())
            setStatus(L10n.t("正在打开「\(item.displayLabel)」", "Opening \(item.displayLabel)"))
        }
    }

    private func buildBundleAliasMap(
        runningApps: [NSRunningApplication],
        trackedRecords: [ControlCenterPlistCodec.TrackedAppRecord]
    ) -> [String: [String]] {
        var map: [String: [String]] = [:]
        func link(_ a: String, _ b: String) {
            guard !a.isEmpty, !b.isEmpty, a != b else { return }
            if !(map[a]?.contains(b) ?? false) { map[a, default: []].append(b) }
        }

        // 1. Authoritative Control Center parent <-> menuItemLocations links (menu-item helpers first!)
        for rec in trackedRecords {
            for helper in rec.menuItemBundleIDs where helper != rec.primaryBundleID {
                link(rec.primaryBundleID, helper)
                link(helper, rec.primaryBundleID)
            }
        }

        // 2. Runtime embedded helper bundle discovery (`/Applications/Foo.app/Contents/.../Bar.app`)
        for app in runningApps {
            guard let childBid = app.bundleIdentifier, !childBid.isEmpty,
                  !childBid.hasPrefix("com.apple."),
                  let path = app.bundleURL?.path,
                  path.hasSuffix(".app"),
                  let parent = ControlCenterPlistCodec.enclosingAppInfo(forAppPath: path) else {
                continue
            }
            let ignored = ["FinderSync", "WebContent", "Helper (GPU)", "Helper (Renderer)", "Helper (Plugin)", "ViewService", "Widget", ".helper"]
            if ignored.contains(where: { childBid.contains($0) || (app.localizedName?.contains($0) ?? false) }) {
                continue
            }
            link(parent.bundleID, childBid)
            link(childBid, parent.bundleID)
        }
        return map
    }

    private func resolveCandidatePIDs(for item: MenuBarItem) -> [pid_t] {
        let bid = item.key.bundleID
        let runningApps = NSWorkspace.shared.runningApplications
        let runningByBid = Dictionary(grouping: runningApps) { $0.bundleIdentifier ?? "" }

        var ordered: [pid_t] = []
        var seen = Set<pid_t>()
        func add(_ pid: pid_t) {
            guard pid > 0, pid != getpid(), seen.insert(pid).inserted else { return }
            ordered.append(pid)
        }

        // 1. Original PID if still alive and matching bundleID
        if let orig = NSRunningApplication(processIdentifier: item.pid),
           orig.bundleIdentifier == bid || (orig.bundleIdentifier == nil && bid == "pid.\(item.pid)") {
            add(item.pid)
        }
        // 2. Other live PIDs sharing the same bundleID (handles restarted processes & multi-PID apps)
        for proc in runningByBid[bid] ?? [] {
            add(proc.processIdentifier)
        }
        // 3. Control Center `menuItemLocations` helpers & cached parent↔helper aliases
        var related = cachedBundleAliases[bid] ?? []
        for b in nativeHider.relatedBundleIDs(for: bid, appPath: item.appPath) where !related.contains(b) {
            related.append(b)
        }
        for relBid in related {
            for proc in runningByBid[relBid] ?? [] {
                add(proc.processIdentifier)
            }
        }
        // 4. Embedded helpers running inside the same `.app/Contents/` or matching `bid.` prefix
        let parentPath: String? = {
            if let enc = ControlCenterPlistCodec.enclosingAppInfo(forAppPath: item.appPath)?.appPath { return enc }
            if let p = item.appPath, p.hasSuffix(".app") { return p }
            return runningByBid[bid]?.first?.bundleURL?.path
        }()
        if let parentPath, parentPath.hasSuffix(".app") {
            let prefix = parentPath + "/Contents/"
            for proc in runningApps {
                guard let p = proc.bundleURL?.path, p.hasPrefix(prefix), p.hasSuffix(".app") else { continue }
                add(proc.processIdentifier)
            }
        }
        for proc in runningApps {
            guard let pbid = proc.bundleIdentifier, pbid.hasPrefix(bid + ".") else { continue }
            if pbid.contains("FinderSync") || pbid.contains("WebKit") || pbid.contains("Helper") { continue }
            add(proc.processIdentifier)
        }
        return ordered
    }

    struct PopupWatch {
        let deadline: ContinuousClock.Instant
        private(set) var misses = 0

        mutating func shouldRehide(visible: Bool, now: ContinuousClock.Instant) -> Bool {
            misses = visible ? 0 : misses + 1
            return misses >= 2 || now >= deadline
        }
    }

    private func scheduleRehide(item: MenuBarItem, popup: (id: CGWindowID, ownerPID: pid_t)?) {
        let bid = item.key.bundleID
        activePopupWatchTasks[bid]?.cancel()
        activePopupWatchTasks[bid] = Task { @MainActor [weak self] in
            if let popup {
                // Even an app that keeps an AX object alive forever cannot pin its icon.
                let deadline = ContinuousClock.now + .seconds(20)
                var watch = PopupWatch(deadline: deadline)
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(180))
                    guard !Task.isCancelled else { return }
                    if !Self.isProcessAlive(popup.ownerPID) {
                        self?.handleProcessesTerminated([popup.ownerPID])
                        break
                    }
                    let open = await Task.detached(priority: .utility) {
                        MenuMirrorService.stillOpen(popup.id, forPID: popup.ownerPID)
                    }.value
                    if watch.shouldRehide(visible: open, now: .now) { break }
                }
            }
            guard !Task.isCancelled, let self else { return }
            if self.backend.usesNativePerAppHiding {
                for delay in [0, 180, 500, 1000] {
                    if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
                    guard !Task.isCancelled else { return }
                    if self.nativeHider.isBundleAllowed(bid) != false {
                        _ = self.nativeHider.setAllowed(false, forBundleID: bid, appPath: item.appPath)
                    }
                }
                guard !Task.isCancelled else { return }
                if self.nativeHider.isBundleAllowed(bid) != false {
                    self.setStatus(L10n.t("未能重新隐藏「\(item.displayLabel)」，请检查原生隐藏权限", "Could not re-hide \(item.displayLabel) — check Native Hide permission"))
                }
            } else if self.activePopupWatchTasks.count == 1 {
                self.hider.setLegacySpacerCollapsed(true, hasHiddenItems: self.hasHiddenItems)
            }
            self.activePopupWatchTasks[bid] = nil
        }
    }

    public func restoreAllOnTerminate() {
        for pid in Array(exitWatchSources.keys) { cancelExitWatch(for: pid) }
        for (_, task) in activePopupWatchTasks { task.cancel() }
        activePopupWatchTasks.removeAll()

        if backend.usesNativePerAppHiding {
            if nativeHider.hasAccess {
                let tuckedBundles = Set(store.allTuckedKeys.map { $0.split(separator: "#").first.map(String.init) ?? $0 })
                for bid in tuckedBundles {
                    _ = nativeHider.setAllowed(true, forBundleID: bid)
                }
            }
        } else {
            hider.setLegacySpacerCollapsed(false, hasHiddenItems: false)
        }
    }

    public func setStatus(_ text: String) {
        explicitStatusMessage = text.isEmpty ? nil : text
        onStatusMessage?(lastStatusMessage)
    }
}
