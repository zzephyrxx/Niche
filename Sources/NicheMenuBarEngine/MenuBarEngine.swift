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
///   STRICTLY ONE Niche icon, ZERO mouse hijacking, ZERO menu bar flashing, and ZERO `»` double arrow.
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
    public private(set) var lastStatusMessage: String = "拖入图标即隐藏收纳"

    private var temporaryRevealTasks: [String: DispatchWorkItem] = [:]
    private var activePopupWatchTasks: [String: Task<Void, Never>] = [:]
    private var bundlesNeedingRealLeftClick: Set<String> = []
    private var isBatchCapturingTuckedGlyphs = false
    private var lastFullScanTime: CFAbsoluteTime = 0
    public private(set) var isMirroredMenuActive: Bool = false

    public var onItemsUpdated: (([MenuBarItem]) -> Void)?
    public var onStatusMessage: ((String) -> Void)?
    public var onNativePermissionRequired: (() -> Void)?
    public var onMirroredMenuStateChanged: ((Bool) -> Void)?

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
    }

    public func syncNativeInputSourceIcons() {
        let colorImg = inputSources.activeNativeIcon(preferAppIcon: true, pointSize: 30)
        let monoImg = inputSources.activeNativeIcon(preferAppIcon: false, pointSize: 22)
        iconCapture.updateNativeInputMethodIcons(colorIcon: colorImg, monochromeIcon: monoImg)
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

        // Build complete Single-Source-of-Truth item list merging AX-discovered items + running tucked
        // apps + macOS 27 ControlCenter allowed menu bar apps (so Main Menu Bar drawer NEVER shows 0!)
        let tuckedKeys = store.allTuckedKeys
        let tuckedBundleIDs = Set(tuckedKeys.map { $0.split(separator: "#").first.map(String.init) ?? $0 })
        let nativelyHiddenBundles = backend.usesNativePerAppHiding ? nativeHider.hiddenBundleIDs() : []
        let allHiddenBundles = tuckedBundleIDs.union(nativelyHiddenBundles)

        var merged: [MenuBarItem] = []
        var seenBundles = Set<String>()

        for var item in axFound {
            if allHiddenBundles.contains(item.key.bundleID) && item.isManageableItem {
                item.isInHiddenZone = true
            }
            merged.append(item)
            seenBundles.insert(item.key.bundleID)
        }

        let runningByBundle = Dictionary(
            NSWorkspace.shared.runningApplications.compactMap { app -> (String, NSRunningApplication)? in
                guard let bid = app.bundleIdentifier, !bid.isEmpty else { return nil }
                return (bid, app)
            },
            uniquingKeysWith: { first, _ in first }
        )

        // 1. Synthesize live entries for any tucked app currently running whose AXExtrasMenuBar is
        // hidden by macOS 27 (`isAllowed = false` or system overflow) so Niche NEVER loses icons!
        for key in tuckedKeys {
            let bid = key.split(separator: "#").first.map(String.init) ?? key
            guard !seenBundles.contains(bid), let running = runningByBundle[bid] else { continue }
            let path = running.bundleURL?.path
            let isOutside = path.map { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") } ?? false
            let synthesized = MenuBarItem(
                key: ItemKey(bundleID: bid, instanceIndex: 0),
                pid: running.processIdentifier,
                appName: bid == MenuBarItem.inputMethodBundleID ? "输入法" : (running.localizedName ?? bid),
                axTitle: "",
                axDescription: "",
                frame: .zero,
                actions: [],
                isSystemItem: bid.hasPrefix("com.apple."),
                isOutsideApplications: isOutside,
                appPath: path,
                isInHiddenZone: true
            )
            merged.append(synthesized)
            seenBundles.insert(bid)
        }

        // 2. Supplement visible Main Menu Bar apps from macOS 27 Control Center's trackedApplications
        // so the "主菜单栏" drawer ALWAYS shows live menu bar apps even if AX missed a process or
        // hasn't finished re-granting after an update!
        if backend.usesNativePerAppHiding && nativeHider.hasAccess {
            let selfBundle = Bundle.main.bundleIdentifier ?? "dev.niche.app"
            let allowedBundles = nativeHider.allowedBundleIDs()
            var supplemented: [MenuBarItem] = []

            for bid in allowedBundles {
                guard bid != selfBundle,
                      !seenBundles.contains(bid),
                      !allHiddenBundles.contains(bid),
                      (!bid.hasPrefix("com.apple.") || bid == MenuBarItem.inputMethodBundleID),
                      let running = runningByBundle[bid] else {
                    continue
                }
                let path = running.bundleURL?.path
                let isOutside = !bid.hasPrefix("com.apple.")
                    && (path.map { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") } ?? false)
                let visibleItem = MenuBarItem(
                    key: ItemKey(bundleID: bid, instanceIndex: 0),
                    pid: running.processIdentifier,
                    appName: bid == MenuBarItem.inputMethodBundleID ? "输入法" : (running.localizedName ?? bid),
                    axTitle: "",
                    axDescription: "",
                    frame: .zero,
                    actions: [],
                    isSystemItem: bid.hasPrefix("com.apple."),
                    isOutsideApplications: isOutside,
                    appPath: path,
                    isInHiddenZone: false
                )
                supplemented.append(visibleItem)
                seenBundles.insert(bid)
            }
            supplemented.sort { $0.displayLabel.localizedCaseInsensitiveCompare($1.displayLabel) == .orderedAscending }
            merged.append(contentsOf: supplemented)
        }

        items = merged

        // Sync any newly discovered hidden items (e.g. legacy spacer mode) into LayoutStore
        if !backend.usesNativePerAppHiding {
            let hiddenKeys = merged.filter { $0.isInHiddenZone && $0.isManageableItem }.map(\.id)
            store.syncHiddenItems(hiddenKeys)
            hider.setLegacySpacerCollapsed(true, hasHiddenItems: !hiddenKeys.isEmpty)
        }

        onItemsUpdated?(merged)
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

    public func recaptureAllMonochromeGlyphs(onCompleted: (@MainActor (Int) -> Void)? = nil) {
        iconCapture.clearExtractedGlyphs()
        captureMissingVisibleGlyphsAsync(forceEvenInColorMode: true)
        captureMissingTuckedGlyphsAsync(onCompleted: onCompleted)
    }

    /// Silently warm-captures authentic monochrome menu bar glyphs for currently visible top-bar apps
    /// (zero flashing, zero mouse movement) so toggling monochrome mode later is instantaneous.
    public func captureMissingVisibleGlyphsAsync(forceEvenInColorMode: Bool = false) {
        guard LiveIconCapture.hasScreenRecordingPermission else { return }
        if !forceEvenInColorMode && store.settings.iconRenderStyle != .monochrome {
            // Still quietly warm-cache missing visible glyphs in the background (1 single display crop)
            let anyMissingVisible = items.contains { !$0.isInHiddenZone && $0.isManageableItem && !iconCapture.hasExtractedGlyph(for: $0) }
            guard anyMissingVisible else { return }
        }
        let currentItems = items
        let avoidX = discovery.frontmostAppMenuMaxX()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let count = await self.iconCapture.captureMonochromeGlyphs(
                for: currentItems,
                allKnownFrames: currentItems,
                avoidMinX: avoidX,
                onlyMissing: true,
                includeHiddenFlaggedItems: false
            )
            if count > 0 {
                self.onItemsUpdated?(self.items)
            }
        }
    }

    /// Clean 1-by-1 authentic native menu bar icon capture for tucked apps so macOS 27 NEVER stacks
    /// or clips multiple unhidden icons on top of each other behind the notch!
    public func captureMissingTuckedGlyphsAsync(onCompleted: (@MainActor (Int) -> Void)? = nil) {
        guard LiveIconCapture.hasScreenRecordingPermission, !isBatchCapturingTuckedGlyphs else {
            onCompleted?(0)
            return
        }
        let missingTucked = items.filter {
            $0.isInHiddenZone && $0.isManageableItem && !$0.isInputMethodItem && !iconCapture.hasExtractedGlyph(for: $0)
        }
        guard !missingTucked.isEmpty else {
            onCompleted?(0)
            return
        }
        guard backend.usesNativePerAppHiding, nativeHider.hasAccess else {
            onCompleted?(0)
            return
        }

        isBatchCapturingTuckedGlyphs = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            var totalCaptured = 0

            for item in missingTucked {
                let bid = item.key.bundleID
                _ = self.nativeHider.setAllowed(true, forBundleID: bid)

                // Wait briefly until the icon moves to a clean non-parked slot on the visible bar
                let avoidX = self.discovery.frontmostAppMenuMaxX()
                var liveTarget: MenuBarItem?
                for _ in 0..<8 {
                    try? await Task.sleep(for: .milliseconds(55))
                    if let live = self.discovery.discoverSinglePID(
                        item.pid,
                        bundleID: bid,
                        appName: item.appName,
                        appPath: item.appPath
                    ), live.frame.width >= 14, live.frame.minX >= avoidX + 4 {
                        liveTarget = live
                        break
                    }
                }

                if let target = liveTarget {
                    let count = await self.iconCapture.captureMonochromeGlyphs(
                        for: [target],
                        allKnownFrames: self.items,
                        avoidMinX: avoidX,
                        onlyMissing: false,
                        includeHiddenFlaggedItems: true
                    )
                    totalCaptured += count
                }

                // Immediately re-hide before moving to the next app
                let stillTuckedBundles = Set(self.store.allTuckedKeys.map { $0.split(separator: "#").first.map(String.init) ?? $0 })
                if stillTuckedBundles.contains(bid) {
                    _ = self.nativeHider.setAllowed(false, forBundleID: bid)
                }
                try? await Task.sleep(for: .milliseconds(40))
            }

            self.isBatchCapturingTuckedGlyphs = false
            if totalCaptured > 0 {
                self.setStatus("已采集 \(totalCaptured) 个原生菜单栏单色图标")
                self.onItemsUpdated?(self.items)
            }
            onCompleted?(totalCaptured)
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
        temporaryRevealTasks[bundleID]?.cancel()
        temporaryRevealTasks[bundleID] = nil

        if backend.usesNativePerAppHiding {
            guard nativeHider.hasAccess else {
                setStatus("请先授权「完全磁盘访问」以无感隐藏顶栏图标")
                onNativePermissionRequired?()
                return
            }

            // If this visible item doesn't have its native monochrome glyph cached yet, capture it
            // from the live menu bar strip right before hiding (~15ms, completely invisible!)
            if LiveIconCapture.hasScreenRecordingPermission && !item.isInputMethodItem && !iconCapture.hasExtractedGlyph(for: item) && item.frame.width >= 14 {
                let targetItem = item
                let avoidX = discovery.frontmostAppMenuMaxX()
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    _ = await self.iconCapture.captureMonochromeGlyphs(
                        for: [targetItem],
                        allKnownFrames: self.items,
                        avoidMinX: avoidX,
                        onlyMissing: true,
                        includeHiddenFlaggedItems: false
                    )
                    self.performNativeTuckNow(targetItem, intoGroupID: groupID)
                }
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
        setStatus("已收纳「\(item.displayLabel)」")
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
        let ok = nativeHider.setAllowed(false, forBundleID: item.key.bundleID)
        if ok {
            store.tuckItem(key: item.id, intoGroupID: groupID)
            if let idx = items.firstIndex(where: { $0.id == item.id }) {
                items[idx].isInHiddenZone = true
            }
            setStatus("已收纳并隐藏「\(item.displayLabel)」")
            onItemsUpdated?(items)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.refresh(forceFullScan: false)
            }
        } else {
            setStatus("隐藏失败，请检查「完全磁盘访问」权限")
            onNativePermissionRequired?()
        }
    }

    /// Releases an app back to the main menu bar — on macOS 27+, toggles native `isAllowed = true`
    /// silently with ZERO mouse dragging!
    public func releaseItem(_ item: MenuBarItem) {
        let bundleID = item.key.bundleID
        temporaryRevealTasks[bundleID]?.cancel()
        temporaryRevealTasks[bundleID] = nil

        if backend.usesNativePerAppHiding {
            _ = nativeHider.setAllowed(true, forBundleID: bundleID)
            store.releaseItem(key: item.id)
            if let idx = items.firstIndex(where: { $0.id == item.id }) {
                items[idx].isInHiddenZone = false
            }
            setStatus("已放回主菜单栏：「\(item.displayLabel)」")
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
        setStatus("已放回主菜单栏：「\(item.displayLabel)」")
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

    /// Invokes a tucked or visible item's native Left or Right click reliably:
    /// - If the app opens a standard `NSMenu` (`AXMenu`) at the top bar, mirrors it cleanly RIGHT AT
    ///   `clickScreenPoint` (AppKit coordinates beside/under the clicked Niche tile) and replays the
    ///   selected action back to the app!
    /// - If the app opens a movable `AXWindow`/`AXPopover`, relocates it right beside the Niche tile.
    public func invokeItem(
        _ item: MenuBarItem,
        rightClick: Bool = false,
        anchorTileAX: CGRect? = nil,
        panelFrameAX: CGRect? = nil,
        panelStaysOpen: Bool = false,
        clickScreenPoint: CGPoint? = nil,
        completion: (@MainActor (InvokeOutcome) -> Void)? = nil
    ) {
        let start = CFAbsoluteTimeGetCurrent()
        let prevWindows = discovery.snapshotWindowFrames(forPID: item.pid)
        let bundleID = item.key.bundleID

        let runTarget: @MainActor (MenuBarItem, Bool) -> Void = { [weak self] target, wasRevealed in
            self?.performInvocationWithMirroring(
                target: target,
                originalItemID: item.id,
                wasTemporarilyRevealed: wasRevealed,
                rightClick: rightClick,
                startTime: start,
                prevWindows: prevWindows,
                anchorTileAX: anchorTileAX,
                panelFrameAX: panelFrameAX,
                panelStaysOpen: panelStaysOpen,
                clickScreenPoint: clickScreenPoint,
                completion: completion
            )
        }

        if backend.usesNativePerAppHiding {
            let needsNativeReveal = item.isInHiddenZone && nativeHider.hasAccess && (nativeHider.isBundleAllowed(bundleID) == false || !discovery.hasCachedElement(for: item.id))

            if needsNativeReveal {
                temporaryRevealTasks[bundleID]?.cancel()
                activePopupWatchTasks[bundleID]?.cancel()
                let avoidX = discovery.frontmostAppMenuMaxX()
                _ = nativeHider.setAllowed(true, forBundleID: bundleID)
                pollAndInvokeSinglePID(
                    item: item,
                    minVisibleX: avoidX,
                    attemptsRemaining: 12,
                    invokeAction: { target in
                        runTarget(target, true)
                    },
                    afterInvoked: {}
                )
                return
            }

            if let live = discovery.discoverSinglePID(item.pid, bundleID: bundleID, appName: item.appName, appPath: item.appPath) {
                runTarget(live, false)
            } else {
                runTarget(item, false)
            }
            return
        }

        // Legacy macOS 15–26 path
        if item.isInHiddenZone && hider.isHiddenZoneCollapsed {
            hider.setLegacySpacerCollapsed(false, hasHiddenItems: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in
                guard let self else { return }
                let target = self.discovery.discoverSinglePID(item.pid, bundleID: item.key.bundleID, appName: item.appName, appPath: item.appPath) ?? item
                runTarget(target, false)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                    guard let self else { return }
                    if !self.isMirroredMenuActive {
                        self.hider.setLegacySpacerCollapsed(true, hasHiddenItems: self.hasHiddenItems)
                    }
                }
            }
        } else {
            runTarget(item, false)
        }
    }

    private func scheduleRehide(itemID: String, bundleID: String, delay: TimeInterval) {
        guard backend.usesNativePerAppHiding else { return }
        activePopupWatchTasks[bundleID]?.cancel()
        activePopupWatchTasks[bundleID] = nil
        temporaryRevealTasks[bundleID]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.store.allTuckedKeys.contains(itemID) {
                    _ = self.nativeHider.setAllowed(false, forBundleID: bundleID)
                }
                self.temporaryRevealTasks[bundleID] = nil
            }
        }
        temporaryRevealTasks[bundleID] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func scheduleRehideAfterPopupCloses(
        itemID: String,
        bundleID: String,
        targetPID: pid_t,
        prevWindows: [CGRect]
    ) {
        guard backend.usesNativePerAppHiding else { return }
        temporaryRevealTasks[bundleID]?.cancel()
        temporaryRevealTasks[bundleID] = nil
        activePopupWatchTasks[bundleID]?.cancel()
        activePopupWatchTasks[bundleID] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            for _ in 0..<70 {
                guard !Task.isCancelled, let self else { return }
                if !self.discovery.hasActivePopupOrMenu(forPID: targetPID, previousWindowFrames: prevWindows) {
                    break
                }
                try? await Task.sleep(for: .milliseconds(400))
            }
            guard !Task.isCancelled, let self else { return }
            if self.store.allTuckedKeys.contains(itemID) {
                _ = self.nativeHider.setAllowed(false, forBundleID: bundleID)
            }
            self.activePopupWatchTasks[bundleID] = nil
        }
    }

    private func performInvocationWithMirroring(
        target: MenuBarItem,
        originalItemID: String,
        wasTemporarilyRevealed: Bool,
        rightClick: Bool,
        startTime: CFAbsoluteTime,
        prevWindows: [CGRect],
        anchorTileAX: CGRect?,
        panelFrameAX: CGRect?,
        panelStaysOpen: Bool,
        clickScreenPoint: CGPoint?,
        completion: (@MainActor (InvokeOutcome) -> Void)?
    ) {
        let bundleID = target.key.bundleID

        if let anchorScreen = clickScreenPoint,
           let wrappedElem = discovery.cachedElement(for: target.id) {
            let actions = target.actions
            let fallbackFrame = target.frame
            let preferReal = rightClick || bundlesNeedingRealLeftClick.contains(bundleID)
            let triggerAction: @Sendable () -> Void = {
                AXDiscoveryService.triggerElement(
                    wrappedElem,
                    actions: actions,
                    fallbackFrame: fallbackFrame,
                    rightClick: rightClick,
                    preferRealClick: preferReal
                )
            }
            let fallbackClick: (@Sendable () -> Void)?
            if !preferReal && !rightClick {
                fallbackClick = { @Sendable in
                    AXDiscoveryService.triggerRealClickFallback(
                        wrappedElem,
                        fallbackFrame: fallbackFrame,
                        rightClick: false
                    )
                }
            } else {
                fallbackClick = nil
            }

            MenuMirrorService.probeAndCaptureMenu(
                statusElem: wrappedElem,
                pid: target.pid,
                previousWindowFrames: prevWindows,
                trigger: triggerAction,
                fallbackClickTrigger: fallbackClick
            ) { [weak self] result in
                guard let self else { return }
                let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0
                switch result {
                case .mirrored(let nodes, let usedFallback):
                    if usedFallback && !rightClick {
                        self.bundlesNeedingRealLeftClick.insert(bundleID)
                    }
                    self.setStatus("已在当前位置展开「\(target.displayLabel)」菜单")
                    self.isMirroredMenuActive = true
                    self.onMirroredMenuStateChanged?(true)
                    let chosen = MenuMirrorService.presentMirroredMenu(nodes: nodes, at: anchorScreen)
                    self.isMirroredMenuActive = false
                    self.onMirroredMenuStateChanged?(false)

                    if let (idxPath, titlePath) = chosen {
                        let replayTrigger: @Sendable () -> Void
                        if usedFallback {
                            replayTrigger = { @Sendable in
                                AXDiscoveryService.triggerRealClickFallback(
                                    wrappedElem,
                                    fallbackFrame: fallbackFrame,
                                    rightClick: rightClick
                                )
                            }
                        } else {
                            replayTrigger = triggerAction
                        }
                        MenuMirrorService.replaySelection(
                            indexPath: idxPath,
                            titlePath: titlePath,
                            statusElem: wrappedElem,
                            pid: target.pid,
                            trigger: replayTrigger
                        ) { [weak self] ok in
                            guard let self else { return }
                            if wasTemporarilyRevealed {
                                self.scheduleRehide(itemID: originalItemID, bundleID: bundleID, delay: 0.5)
                            }
                            let actionName = titlePath.last ?? target.displayLabel
                            let outcome = InvokeOutcome(
                                itemID: target.id,
                                method: "AXMenuMirror",
                                success: ok,
                                latencyMs: (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0,
                                detail: ok ? "已执行「\(actionName)」" : "执行失败"
                            )
                            self.setStatus(outcome.detail)
                            completion?(outcome)
                        }
                    } else {
                        if wasTemporarilyRevealed {
                            self.scheduleRehide(itemID: originalItemID, bundleID: bundleID, delay: 0.12)
                        }
                        let outcome = InvokeOutcome(
                            itemID: target.id,
                            method: "AXMenuMirrorCancelled",
                            success: true,
                            latencyMs: elapsed,
                            detail: "已收起「\(target.displayLabel)」菜单"
                        )
                        self.setStatus(outcome.detail)
                        completion?(outcome)
                    }

                case .openedWindow(let usedFallback):
                    if usedFallback && !rightClick {
                        self.bundlesNeedingRealLeftClick.insert(bundleID)
                    }
                    if let anchorTileAX {
                        self.discovery.relocateNewlyOpenedPopup(
                            forPID: target.pid,
                            previousWindowFrames: prevWindows,
                            anchorTileAX: anchorTileAX,
                            panelFrameAX: panelFrameAX,
                            panelStaysOpen: panelStaysOpen
                        )
                    }
                    if wasTemporarilyRevealed {
                        self.scheduleRehideAfterPopupCloses(
                            itemID: originalItemID,
                            bundleID: bundleID,
                            targetPID: target.pid,
                            prevWindows: prevWindows
                        )
                    }
                    let outcome = InvokeOutcome(
                        itemID: target.id,
                        method: rightClick ? "RightClickPopup" : "LeftClickPopup",
                        success: true,
                        latencyMs: elapsed,
                        detail: "已展开 \(target.displayLabel)"
                    )
                    self.setStatus("\(outcome.detail) · \(String(format: "%.0f", elapsed))ms")
                    completion?(outcome)

                case .customViewMenuLeftOpen(let usedFallback):
                    if usedFallback && !rightClick {
                        self.bundlesNeedingRealLeftClick.insert(bundleID)
                    }
                    if wasTemporarilyRevealed {
                        self.scheduleRehideAfterPopupCloses(
                            itemID: originalItemID,
                            bundleID: bundleID,
                            targetPID: target.pid,
                            prevWindows: prevWindows
                        )
                    }
                    let outcome = InvokeOutcome(
                        itemID: target.id,
                        method: "NativeCustomMenu",
                        success: true,
                        latencyMs: elapsed,
                        detail: "已展开 \(target.displayLabel) 原生面板"
                    )
                    self.setStatus(outcome.detail)
                    completion?(outcome)

                case .directAction(let usedFallback):
                    if usedFallback && !rightClick {
                        self.bundlesNeedingRealLeftClick.insert(bundleID)
                    }
                    if let anchorTileAX {
                        self.discovery.relocateNewlyOpenedPopup(
                            forPID: target.pid,
                            previousWindowFrames: prevWindows,
                            anchorTileAX: anchorTileAX,
                            panelFrameAX: panelFrameAX,
                            panelStaysOpen: panelStaysOpen
                        )
                    }
                    if wasTemporarilyRevealed {
                        self.scheduleRehide(itemID: originalItemID, bundleID: bundleID, delay: 1.5)
                    }
                    let outcome = InvokeOutcome(
                        itemID: target.id,
                        method: rightClick ? "RightClickDirect" : "LeftClickDirect",
                        success: true,
                        latencyMs: elapsed,
                        detail: "已触发 \(target.displayLabel)"
                    )
                    self.setStatus("\(outcome.detail) · \(String(format: "%.0f", elapsed))ms")
                    completion?(outcome)
                }
            }
            return
        }

        let outcome = discovery.invoke(item: target, rightClick: rightClick)
        setStatus("\(outcome.detail) · \(String(format: "%.1f", outcome.latencyMs))ms")
        if let anchorTileAX {
            discovery.relocateNewlyOpenedPopup(
                forPID: target.pid,
                previousWindowFrames: prevWindows,
                anchorTileAX: anchorTileAX,
                panelFrameAX: panelFrameAX,
                panelStaysOpen: panelStaysOpen
            )
        }
        if wasTemporarilyRevealed {
            scheduleRehide(itemID: originalItemID, bundleID: bundleID, delay: 2.5)
        }
        completion?(outcome)
    }

    private func pollAndInvokeSinglePID(
        item: MenuBarItem,
        minVisibleX: CGFloat,
        attemptsRemaining: Int,
        invokeAction: @escaping @MainActor (MenuBarItem) -> Void,
        afterInvoked: @escaping @MainActor () -> Void
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
            guard let self else { return }
            if let live = self.discovery.discoverSinglePID(
                item.pid,
                bundleID: item.key.bundleID,
                appName: item.appName,
                appPath: item.appPath
            ), live.frame.width > 0 {
                // Ensure macOS 27 moved the icon OUT of its hidden parked coordinate before clicking!
                let isOnVisibleBar = live.frame.minX >= minVisibleX - 4
                if isOnVisibleBar || attemptsRemaining <= 3 {
                    invokeAction(live)
                    afterInvoked()
                    return
                }
            }
            if attemptsRemaining > 1 {
                self.pollAndInvokeSinglePID(
                    item: item,
                    minVisibleX: minVisibleX,
                    attemptsRemaining: attemptsRemaining - 1,
                    invokeAction: invokeAction,
                    afterInvoked: afterInvoked
                )
            } else {
                invokeAction(item)
                afterInvoked()
            }
        }
    }

    public func restoreAllOnTerminate() {
        for (_, work) in temporaryRevealTasks { work.cancel() }
        temporaryRevealTasks.removeAll()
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
        lastStatusMessage = text
        onStatusMessage?(text)
    }
}
