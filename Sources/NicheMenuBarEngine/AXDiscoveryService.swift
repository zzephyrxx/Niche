import AppKit
import ApplicationServices
import Foundation
import NicheCore

@MainActor
public final class AXDiscoveryService {
    private static let ignoredSubstrings = [
        "QuickLookUIService",
        "ThemeWidgetControlViewService",
        "AutoFill",
        "自动填充",
        "OpenAndSavePanelService",
        "Open and Save Panel",
        "WebContent",
        "Web Content",
        "网页内容",
        "Helper (Renderer)",
        "Helper (GPU)",
        "Helper (Plugin)",
        "Helper (Aperitif)",
        "FinderSync",
        "CursorUIViewService",
        "Dock Extra",
        "程序坞附加项",
        "ViewService",
        "com.apple.WebKit"
    ]

    private struct RawAppDescriptor: Sendable {
        let pid: pid_t
        let bundleID: String
        let appName: String
        let appPath: String?
        let isSystem: Bool
        let isOutsideApps: Bool
        let launchTimestamp: TimeInterval
    }

    private struct ButtonHandleKey: Hashable, Sendable {
        let pid: pid_t
        let axChildIndex: Int
    }

    private struct Entry: Sendable {
        var item: MenuBarItem
        let button: SendableAXElement
        var menu: SendableAXElement?
        let launchTimestamp: TimeInterval
    }

    private final class ThreadSafeCollector: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [Entry] = []

        func append(_ batch: [Entry]) {
            guard !batch.isEmpty else { return }
            lock.lock()
            entries.append(contentsOf: batch)
            lock.unlock()
        }

        func snapshot() -> [Entry] {
            lock.lock()
            defer { lock.unlock() }
            return entries
        }
    }

    // Hiding an icon can remove it from AXExtrasMenuBar without destroying the button.
    // Key by (pid, axChildIndex) so multi-instance apps (e.g. multi-account QQ) never overwrite each other.
    private var lastButtons: [ButtonHandleKey: Entry] = [:]

    func lastButton(for item: MenuBarItem) -> SendableAXElement? {
        let key = ButtonHandleKey(pid: item.pid, axChildIndex: item.axChildIndex)
        guard let entry = lastButtons[key], entry.item.pid == item.pid else { return nil }
        return entry.button
    }

    func attachedMenu(for click: StatusItemClick) -> SendableAXElement? {
        let key = ButtonHandleKey(pid: click.item.pid, axChildIndex: click.item.axChildIndex)
        guard let entry = lastButtons[key], entry.item.pid == click.item.pid,
              StatusItemClick.acceptsAttachedMenu(rightClick: click.rightClick, actions: entry.item.actions)
        else { return nil }
        return entry.menu
    }

    /// Filters out degenerate spacer/placeholder `NSStatusItem`s created by third-party menu bar
    /// organizers (e.g. LiteBar, Ice, Hidden Bar, Bartender) — such as 10,000pt spacers, 0-width
    /// collapsed separators, or disabled blank items — so they never duplicate the app in Niche.
    public nonisolated static func isDegenerateSpacerStatusItem(
        frame: CGRect,
        title: String,
        description: String,
        actions: [String],
        isEnabled: Bool
    ) -> Bool {
        if frame.width > 400 {
            return true
        }
        let hasText = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if frame.height > 0 && frame.width <= 1.5 && !hasText {
            return true
        }
        if !isEnabled && !hasText && actions.isEmpty {
            return true
        }
        if frame.width > 0 && frame.width < 2 && !hasText && actions.isEmpty {
            return true
        }
        return false
    }

    /// Assigns globally unique sequential `ItemKey.instanceIndex` values across all processes sharing
    /// the same `bundleID` (ordered deterministically by launch timestamp, PID, and `axChildIndex`),
    /// preserving each item's original per-process `axChildIndex` so clicks route accurately.
    public nonisolated static func assignUniqueInstanceKeys(
        _ rawItems: [(item: MenuBarItem, launchTimestamp: TimeInterval)]
    ) -> [MenuBarItem] {
        let sorted = rawItems.sorted { lhs, rhs in
            if lhs.item.key.bundleID != rhs.item.key.bundleID {
                return lhs.item.key.bundleID < rhs.item.key.bundleID
            }
            if lhs.launchTimestamp != rhs.launchTimestamp {
                return lhs.launchTimestamp < rhs.launchTimestamp
            }
            if lhs.item.pid != rhs.item.pid {
                return lhs.item.pid < rhs.item.pid
            }
            return lhs.item.axChildIndex < rhs.item.axChildIndex
        }

        var nextIndexByBundle: [String: Int] = [:]
        var result: [MenuBarItem] = []
        result.reserveCapacity(sorted.count)
        for pair in sorted {
            let orig = pair.item
            let idx = nextIndexByBundle[orig.key.bundleID, default: 0]
            nextIndexByBundle[orig.key.bundleID] = idx + 1
            if idx == orig.key.instanceIndex {
                result.append(orig)
            } else {
                result.append(MenuBarItem(
                    key: ItemKey(bundleID: orig.key.bundleID, instanceIndex: idx),
                    pid: orig.pid,
                    axChildIndex: orig.axChildIndex,
                    appName: orig.appName,
                    axTitle: orig.axTitle,
                    axDescription: orig.axDescription,
                    frame: orig.frame,
                    actions: orig.actions,
                    isSystemItem: orig.isSystemItem,
                    isOutsideApplications: orig.isOutsideApplications,
                    appPath: orig.appPath,
                    isInHiddenZone: orig.isInHiddenZone
                ))
            }
        }
        return result
    }

    private var knownMenuBarPIDs: Set<pid_t> = []
    private var fullScanMissCounts: [pid_t: Int] = [:]
    private nonisolated(unsafe) var launchObserver: NSObjectProtocol?
    private nonisolated(unsafe) var terminateObserver: NSObjectProtocol?
    private nonisolated(unsafe) var runningAppsObservation: NSKeyValueObservation?

    public var onRunningAppsChanged: (() -> Void)?
    /// Fires immediately (zero debounce) whenever any process — including `LSUIElement` menu bar apps — exits.
    public var onProcessesTerminated: ((Set<pid_t>) -> Void)?

    public func forgetPID(_ pid: pid_t) {
        knownMenuBarPIDs.remove(pid)
        fullScanMissCounts.removeValue(forKey: pid)
        lastButtons = lastButtons.filter { $0.value.item.pid != pid }
    }

    public init() {
        let nc = NSWorkspace.shared.notificationCenter
        launchObserver = nc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            Task { @MainActor in
                if let pid, pid > 0 {
                    self?.knownMenuBarPIDs.insert(pid)
                    self?.fullScanMissCounts[pid] = 0
                }
                self?.onRunningAppsChanged?()
            }
        }
        terminateObserver = nc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            Task { @MainActor in
                if let pid, pid > 0 {
                    self?.forgetPID(pid)
                    self?.onProcessesTerminated?([pid])
                } else {
                    self?.onRunningAppsChanged?()
                }
            }
        }
        // `didTerminateApplicationNotification` often does NOT fire for `LSUIElement` menu bar apps.
        // KVO on `NSWorkspace.runningApplications` reliably catches EVERY app launch and termination in real time.
        runningAppsObservation = NSWorkspace.shared.observe(\.runningApplications, options: [.old, .new]) { [weak self] _, change in
            let oldPIDs = Set((change.oldValue ?? []).map(\.processIdentifier).filter { $0 > 0 })
            let newPIDs = Set((change.newValue ?? []).map(\.processIdentifier).filter { $0 > 0 })
            let removed = oldPIDs.subtracting(newPIDs)
            let added = newPIDs.subtracting(oldPIDs)
            guard !removed.isEmpty || !added.isEmpty else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                for pid in added {
                    self.knownMenuBarPIDs.insert(pid)
                    self.fullScanMissCounts[pid] = 0
                }
                if !removed.isEmpty {
                    for pid in removed { self.forgetPID(pid) }
                    self.onProcessesTerminated?(removed)
                }
                if !added.isEmpty {
                    self.onRunningAppsChanged?()
                }
            }
        }
    }

    deinit {
        let nc = NSWorkspace.shared.notificationCenter
        if let launchObserver { nc.removeObserver(launchObserver) }
        if let terminateObserver { nc.removeObserver(terminateObserver) }
        runningAppsObservation?.invalidate()
    }

    public static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    public static func promptAccessibilityIfNeeded() {
        let key = "AXTrustedCheckOptionPrompt"
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    public static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Resets ONLY Niche's own stale ad-hoc Accessibility TCC entry via Apple's documented
    /// `/usr/bin/tccutil reset Accessibility dev.niche.app` — strictly invoked after explicit user confirmation.
    public static func resetStaleAccessibilityEntry() async -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier, bundleID == "dev.niche.app" else {
            return false
        }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
                proc.arguments = ["reset", "Accessibility", bundleID]
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    continuation.resume(returning: proc.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    private func collectCandidates(forceFullScan: Bool) -> (candidates: [RawAppDescriptor], useCache: Bool) {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let useCache = !forceFullScan && !knownMenuBarPIDs.isEmpty

        let candidates: [RawAppDescriptor] = NSWorkspace.shared.runningApplications.compactMap { app in
            let pid = app.processIdentifier
            guard pid != selfPID else { return nil }
            if useCache && !knownMenuBarPIDs.contains(pid) {
                return nil
            }
            let bundleID = app.bundleIdentifier ?? "pid.\(pid)"
            if bundleID == "com.apple.MenuBarAgent" || bundleID == "dev.niche.app" || bundleID == Bundle.main.bundleIdentifier { return nil }
            let appName = (bundleID == MenuBarItem.inputMethodBundleID)
                ? L10n.t("输入法", "Input Method")
                : (app.localizedName ?? bundleID)

            if Self.ignoredSubstrings.contains(where: { appName.contains($0) || bundleID.contains($0) }) {
                return nil
            }
            if bundleID.hasPrefix("com.apple.")
                && bundleID != "com.apple.TextInputMenuAgent"
                && bundleID != "com.apple.systemuiserver" {
                return nil
            }

            let appPath = app.bundleURL?.path
            let isSystem = bundleID.hasPrefix("com.apple.")
            let isOutsideApps: Bool = {
                guard !isSystem, let path = appPath else { return false }
                return !path.hasPrefix("/Applications/") && !path.hasPrefix("/System/")
            }()

            return RawAppDescriptor(
                pid: pid,
                bundleID: bundleID,
                appName: appName,
                appPath: appPath,
                isSystem: isSystem,
                isOutsideApps: isOutsideApps,
                launchTimestamp: app.launchDate?.timeIntervalSince1970 ?? Double(pid)
            )
        }
        return (candidates, useCache)
    }

    private nonisolated static func scanCandidatesOffMain(
        _ candidates: [RawAppDescriptor],
        dividerX: CGFloat?
    ) -> [Entry] {
        // Bounded 4-way concurrency with 200ms timeout avoids macOS AX IPC starvation
        let collector = ThreadSafeCollector()
        let group = DispatchGroup()
        let semaphore = DispatchSemaphore(value: 4)
        let queue = DispatchQueue(label: "dev.niche.ax-discovery", qos: .userInteractive, attributes: .concurrent)

        for desc in candidates {
            semaphore.wait()
            group.enter()
            queue.async {
                defer {
                    semaphore.signal()
                    group.leave()
                }
                let axApp = AXUIElementCreateApplication(desc.pid)
                AXUIElementSetMessagingTimeout(axApp, 0.20)
                guard let barObj = Self.copyAXValueStatic(axApp, kAXExtrasMenuBarAttribute),
                      CFGetTypeID(barObj) == AXUIElementGetTypeID() else { return }
                let barElem = barObj as! AXUIElement
                AXUIElementSetMessagingTimeout(barElem, 0.20)
                guard let children = Self.copyAXValueStatic(barElem, kAXChildrenAttribute) as? [AXUIElement],
                      !children.isEmpty else {
                    return
                }

                var batch: [Entry] = []
                for (childIdx, child) in children.enumerated() {
                    AXUIElementSetMessagingTimeout(child, 0.20)
                    let frame = Self.copyAXFrameStatic(child) ?? .zero
                    let title = (Self.copyAXValueStatic(child, kAXTitleAttribute) as? String) ?? ""
                    let axDesc = (Self.copyAXValueStatic(child, kAXDescriptionAttribute) as? String) ?? ""
                    let actions = Self.copyAXActionsStatic(child)
                    let isEnabled = (Self.copyAXValueStatic(child, kAXEnabledAttribute) as? Bool) ?? true

                    if Self.isDegenerateSpacerStatusItem(
                        frame: frame,
                        title: title,
                        description: axDesc,
                        actions: actions,
                        isEnabled: isEnabled
                    ) {
                        continue
                    }

                    let key = ItemKey(bundleID: desc.bundleID, instanceIndex: childIdx)
                    let isLeft = dividerX.map { frame.width > 0 && frame.midX < $0 } ?? false

                    let item = MenuBarItem(
                        key: key,
                        pid: desc.pid,
                        axChildIndex: childIdx,
                        appName: desc.appName,
                        axTitle: title,
                        axDescription: axDesc,
                        frame: frame,
                        actions: actions,
                        isSystemItem: desc.isSystem,
                        isOutsideApplications: desc.isOutsideApps,
                        appPath: desc.appPath,
                        isInHiddenZone: isLeft
                    )
                    // Resolve the attached menu while the button is still exposed.
                    // Reading the handle does not open it, click it or cache any contents.
                    let menu = item.isManageableItem && !item.isInputMethodItem
                        ? MenuMirrorService.menuChild(of: child).map(SendableAXElement.init) : nil
                    batch.append(Entry(item: item, button: SendableAXElement(child), menu: menu, launchTimestamp: desc.launchTimestamp))
                }
                collector.append(batch)
            }
        }
        group.wait()
        return collector.snapshot()
    }

    private func finalizeSnapshot(_ rawSnapshot: [Entry], useCache: Bool, startTime: CFAbsoluteTime) -> (items: [MenuBarItem], latencyMs: Double) {
        let uniqueItems = Self.assignUniqueInstanceKeys(rawSnapshot.map { ($0.item, $0.launchTimestamp) })
        let byHandle = Dictionary(uniqueItems.map { (ButtonHandleKey(pid: $0.pid, axChildIndex: $0.axChildIndex), $0) }, uniquingKeysWith: { first, _ in first })

        for var entry in rawSnapshot {
            let handleKey = ButtonHandleKey(pid: entry.item.pid, axChildIndex: entry.item.axChildIndex)
            if let assigned = byHandle[handleKey] {
                entry.item = assigned
            }
            if entry.menu == nil, let previous = lastButtons[handleKey],
               previous.item.pid == entry.item.pid, CFEqual(previous.button.element, entry.button.element) {
                entry.menu = previous.menu
            }
            lastButtons[handleKey] = entry
        }
        var discovered = uniqueItems
        let activePIDs = Set(discovered.map(\.pid))

        // Merge active PIDs and evict non-menu-bar apps after 2 consecutive full-scan misses
        // (tolerates a 1-scan transient Control Center timeout without permanently polling Safari/Xcode/Chrome).
        knownMenuBarPIDs.formUnion(activePIDs)
        for pid in activePIDs {
            fullScanMissCounts[pid] = 0
        }
        if !useCache {
            for pid in knownMenuBarPIDs where !activePIDs.contains(pid) {
                fullScanMissCounts[pid, default: 0] += 1
            }
        }
        knownMenuBarPIDs = knownMenuBarPIDs.filter { pid in
            guard pid > 0 else { return false }
            let alive = kill(pid, 0) == 0 || errno != ESRCH
            guard alive else {
                fullScanMissCounts.removeValue(forKey: pid)
                return false
            }
            if !useCache && (fullScanMissCounts[pid] ?? 0) >= 2 {
                fullScanMissCounts.removeValue(forKey: pid)
                return false
            }
            return true
        }
        fullScanMissCounts = fullScanMissCounts.filter { knownMenuBarPIDs.contains($0.key) }
        discovered.sort { $0.frame.minX < $1.frame.minX }
        let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0
        return (discovered, elapsed)
    }

    public func discover(
        dividerX: CGFloat?,
        forceFullScan: Bool = false
    ) -> (items: [MenuBarItem], latencyMs: Double) {
        let start = CFAbsoluteTimeGetCurrent()
        let (candidates, useCache) = collectCandidates(forceFullScan: forceFullScan)
        let snapshot = Self.scanCandidatesOffMain(candidates, dividerX: dividerX)
        return finalizeSnapshot(snapshot, useCache: useCache, startTime: start)
    }

    /// Non-blocking asynchronous AX discovery: performs all cross-process AX IPC off `@MainActor`
    /// so UI animations, drag sessions, and `CGEventTap` never stall!
    public func discoverAsync(
        dividerX: CGFloat?,
        forceFullScan: Bool = false
    ) async -> (items: [MenuBarItem], latencyMs: Double) {
        let start = CFAbsoluteTimeGetCurrent()
        let (candidates, useCache) = collectCandidates(forceFullScan: forceFullScan)
        let snapshot = await Task.detached(priority: .userInitiated) {
            Self.scanCandidatesOffMain(candidates, dividerX: dividerX)
        }.value
        return finalizeSnapshot(snapshot, useCache: useCache, startTime: start)
    }

    nonisolated static func statusElement(pid: pid_t, instanceIndex: Int) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        func statusChild(_ bar: AXUIElement) -> AXUIElement? {
            AXUIElementSetMessagingTimeout(bar, 0.12)
            guard let children = copyAXValueStatic(bar, kAXChildrenAttribute) as? [AXUIElement],
                  children.indices.contains(instanceIndex) else { return nil }
            return children[instanceIndex]
        }
        var resolved: AXUIElement?
        if let bar = copyAXValueStatic(app, kAXExtrasMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() {
            resolved = statusChild(bar as! AXUIElement)
        }
        // Some apps expose an additional menu bar only as a child. Never choose the main app menu.
        if resolved == nil, let main = copyAXValueStatic(app, kAXMenuBarAttribute),
           let children = copyAXValueStatic(app, kAXChildrenAttribute) as? [AXUIElement] {
            let extras = children.filter { child in
                !CFEqual(child, main) && copyAXValueStatic(child, kAXRoleAttribute) as? String == kAXMenuBarRole as String
            }
            if extras.count == 1 { resolved = statusChild(extras[0]) }
        }
        guard let child = resolved else { return nil }
        AXUIElementSetMessagingTimeout(child, 0.12)
        return child
    }

    /// Zero-IPC (<0.01ms) cache-only top-bar hit test safe to call synchronously inside a `CGEventTap` callback.
    public func cachedHitTestMenuBarItem(atAXPoint axPoint: CGPoint, existingItems: [MenuBarItem]) -> MenuBarItem? {
        let visibleCandidates = existingItems.filter {
            $0.isManageableItem && !$0.isInHiddenZone && $0.frame.width > 0
        }
        if let exact = visibleCandidates.first(where: {
            $0.frame.insetBy(dx: -6, dy: -10).contains(axPoint)
        }) {
            return exact
        }
        var best: (item: MenuBarItem, dist: CGFloat)?
        for item in visibleCandidates {
            let d = abs(item.frame.midX - axPoint.x)
            if d <= 20, best == nil || d < best!.dist {
                best = (item, d)
            }
        }
        return best?.item
    }

    /// Ultra-fast (< 1ms) live top-bar hit-test combining `AXUIElementCopyElementAtPosition` with
    /// status-window ownership and cached status item frames — reliably identifies the exact menu bar
    /// app grabbed during `⌘ + Drag`, including custom `NSStatusBarWindow` views and `MenuBarAgent` proxies.
    public func hitTestMenuBarItem(atAXPoint axPoint: CGPoint, existingItems: [MenuBarItem]) -> MenuBarItem? {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let bands = MenuBarGeometry.liveMenuBarBands()

        // 1. Live system-wide AX hit-test directly under cursor (walks up parent chain to handle
        // custom SwiftUI / Electron / Tauri status views whose topmost AX hit is AXImage or AXGroup!)
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.05)
        var rawElem: AXUIElement?
        if AXUIElementCopyElementAtPosition(sys, Float(axPoint.x), Float(axPoint.y), &rawElem) == .success,
           let elem = rawElem {
            var pid: pid_t = 0
            if AXUIElementGetPid(elem, &pid) == .success, pid != 0, pid != selfPID {
                if let app = NSRunningApplication(processIdentifier: pid),
                   let bid = app.bundleIdentifier,
                   !bid.isEmpty,
                   bid != Bundle.main.bundleIdentifier {
                    let isAllowedSystem = (bid == MenuBarItem.inputMethodBundleID)
                    let isThirdParty = !bid.hasPrefix("com.apple.")
                    if isThirdParty || isAllowedSystem {
                        var statusElem = elem
                        var matchedMenuRole = false
                        var belongsToRegularWindowOrMainMenu = false
                        let acceptedRoles: Set<String> = [kAXMenuBarItemRole as String, "AXMenuExtra", kAXButtonRole as String]
                        let axApp = AXUIElementCreateApplication(pid)
                        AXUIElementSetMessagingTimeout(axApp, 0.05)
                        let mainAppMenuBar = Self.copyAXValueStatic(axApp, kAXMenuBarAttribute)
                        var cursorElem: AXUIElement? = elem
                        for _ in 0..<6 {
                            guard let cur = cursorElem else { break }
                            let r = (Self.copyAXValueStatic(cur, kAXRoleAttribute) as? String) ?? ""
                            if r == (kAXMenuBarRole as String), let mainAppMenuBar, CFEqual(cur, mainAppMenuBar) {
                                belongsToRegularWindowOrMainMenu = true
                                break
                            }
                            if !matchedMenuRole && acceptedRoles.contains(r) {
                                statusElem = cur
                                matchedMenuRole = true
                                // Once we found an explicit menu bar item, stop before hitting its hosting NSStatusBarWindow.
                                if r == (kAXMenuBarItemRole as String) || r == "AXMenuExtra" {
                                    break
                                }
                            }
                            if r == (kAXWindowRole as String) {
                                // Only reject tall regular application windows; short NSStatusBarWindows belong to the bar!
                                let winFrame = Self.copyAXFrameStatic(cur)
                                let isStatusBarWindow = winFrame.map { MenuBarGeometry.isValidMenuBarFrame($0, in: bands) } ?? false
                                if !isStatusBarWindow {
                                    belongsToRegularWindowOrMainMenu = true
                                }
                                break
                            }
                            if let parent = Self.copyAXValueStatic(cur, kAXParentAttribute),
                               CFGetTypeID(parent) == AXUIElementGetTypeID() {
                                cursorElem = (parent as! AXUIElement)
                            } else {
                                break
                            }
                        }
                        let hitFrame = Self.copyAXFrameStatic(statusElem)
                        let inBarBand = hitFrame.map { MenuBarGeometry.isValidMenuBarFrame($0, in: bands) }
                            ?? bands.contains { $0.contains(point: axPoint) }

                        if !belongsToRegularWindowOrMainMenu && inBarBand {
                            if let matched = existingItems.first(where: {
                                $0.pid == pid && $0.isManageableItem && $0.frame.width > 0
                                    && $0.frame.insetBy(dx: -8, dy: -10).contains(axPoint)
                            }) {
                                return matched
                            }
                            if let samePIDSingle = existingItems.first(where: { $0.pid == pid && $0.isManageableItem }) {
                                return samePIDSingle
                            }
                            let bandTop = MenuBarGeometry.band(containingX: axPoint.x, in: bands)?.topY ?? 0
                            let fallbackY = max(bandTop, axPoint.y - 12)
                            let frame = hitFrame ?? CGRect(x: axPoint.x - 12, y: fallbackY, width: 24, height: 24)
                            let title = (Self.copyAXValueStatic(statusElem, kAXTitleAttribute) as? String) ?? ""
                            let axDesc = (Self.copyAXValueStatic(statusElem, kAXDescriptionAttribute) as? String) ?? ""
                            let actions = Self.copyAXActionsStatic(statusElem)
                            let appPath = app.bundleURL?.path
                            let isOutside = isThirdParty && (appPath.map { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") } ?? false)
                            let item = MenuBarItem(
                                key: ItemKey(bundleID: bid, instanceIndex: 0),
                                pid: pid,
                                axChildIndex: 0,
                                appName: isAllowedSystem ? L10n.t("输入法", "Input Method") : (app.localizedName ?? bid),
                                axTitle: title,
                                axDescription: axDesc,
                                frame: frame,
                                actions: actions,
                                isSystemItem: !isThirdParty,
                                isOutsideApplications: isOutside,
                                appPath: appPath,
                                isInHiddenZone: false
                            )
                            knownMenuBarPIDs.insert(pid)
                            return item
                        }
                    }
                }
            }
        }

        // 2. Fallback to exact/nearby cached visible item frames
        if let cached = cachedHitTestMenuBarItem(atAXPoint: axPoint, existingItems: existingItems) {
            return cached
        }

        // 3. WindowServer status-layer (`layer == 25`) ownership lookup: catches macOS 27 MenuBarAgent-proxied
        // or freshly launched third-party menu bar icons without blocking on a full AX scan!
        let statusLayer = Int(CGWindowLevelForKey(.statusWindow))
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        if let winList = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] {
            for info in winList {
                guard let layer = info[kCGWindowLayer as String] as? Int, layer == statusLayer,
                      let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                      ownerPID != 0, ownerPID != selfPID,
                      let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                      let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                      MenuBarGeometry.isValidMenuBarFrame(rect, in: bands),
                      rect.insetBy(dx: -6, dy: -8).contains(axPoint) else {
                    continue
                }
                if let matched = existingItems.first(where: { $0.pid == ownerPID && $0.isManageableItem }) {
                    return matched
                }
                guard let app = NSRunningApplication(processIdentifier: ownerPID),
                      let bid = app.bundleIdentifier, !bid.isEmpty,
                      bid != Bundle.main.bundleIdentifier else {
                    continue
                }
                let isAllowedSystem = (bid == MenuBarItem.inputMethodBundleID)
                let isThirdParty = !bid.hasPrefix("com.apple.")
                guard isThirdParty || isAllowedSystem else { continue }
                let appPath = app.bundleURL?.path
                let isOutside = isThirdParty && (appPath.map { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") } ?? false)
                knownMenuBarPIDs.insert(ownerPID)
                return MenuBarItem(
                    key: ItemKey(bundleID: bid, instanceIndex: 0),
                    pid: ownerPID,
                    axChildIndex: 0,
                    appName: isAllowedSystem ? L10n.t("输入法", "Input Method") : (app.localizedName ?? bid),
                    axTitle: "",
                    axDescription: "",
                    frame: rect,
                    actions: [],
                    isSystemItem: !isThirdParty,
                    isOutsideApplications: isOutside,
                    appPath: appPath,
                    isInHiddenZone: false
                )
            }
        }
        return nil
    }

    nonisolated static func copyAXValueStatic(_ elem: AXUIElement, _ attr: String) -> AnyObject? {
        var val: CFTypeRef?
        guard AXUIElementCopyAttributeValue(elem, attr as CFString, &val) == .success else { return nil }
        return val
    }

    nonisolated static func copyAXFrameStatic(_ elem: AXUIElement) -> CGRect? {
        guard let posVal = copyAXValueStatic(elem, kAXPositionAttribute),
              let sizeVal = copyAXValueStatic(elem, kAXSizeAttribute),
              CFGetTypeID(posVal) == AXValueGetTypeID(), CFGetTypeID(sizeVal) == AXValueGetTypeID() else {
            return nil
        }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posVal as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeVal as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: point, size: size)
    }

    nonisolated static func copyAXActionsStatic(_ elem: AXUIElement) -> [String] {
        var arr: CFArray?
        guard AXUIElementCopyActionNames(elem, &arr) == .success, let list = arr as? [String] else {
            return []
        }
        return list
    }
}

/// Resolve on a worker, except for system-wide hit tests. Re-resolve on replay because the status
/// item can be recreated or moved between opening a menu and choosing an action.
struct StatusItemClick: Sendable {
    let item: MenuBarItem
    let rightClick: Bool
    let modifiers: NSEvent.ModifierFlags
    let preferMouseClick: Bool
    let menuBarAgentPID: pid_t?
    let lastButton: SendableAXElement?
    /// Ordered candidate PIDs capable of owning this app's status item (item's own PID,
    /// same-bundle sibling PIDs, Control Center `menuItemLocations` helpers, and embedded `.app` helpers).
    let candidatePIDs: [pid_t]

    init(
        item: MenuBarItem,
        rightClick: Bool,
        modifiers: NSEvent.ModifierFlags = [],
        preferMouseClick: Bool = false,
        menuBarAgentPID: pid_t?,
        lastButton: SendableAXElement?,
        candidatePIDs: [pid_t]? = nil
    ) {
        self.item = item
        self.rightClick = rightClick
        self.modifiers = modifiers.intersection([.option, .shift])
        self.preferMouseClick = preferMouseClick
        self.menuBarAgentPID = menuBarAgentPID
        self.lastButton = lastButton
        let list = candidatePIDs ?? [item.pid]
        self.candidatePIDs = list.isEmpty ? [item.pid] : list
    }

    var hasClickModifiers: Bool {
        !modifiers.intersection([.option, .shift]).isEmpty
    }

    struct ResolvedTarget: Sendable {
        let element: SendableAXElement
        let pid: pid_t
        let expandedOverflowChevron: SendableAXElement?

        init(element: SendableAXElement, pid: pid_t, expandedOverflowChevron: SendableAXElement? = nil) {
            self.element = element
            self.pid = pid
            self.expandedOverflowChevron = expandedOverflowChevron
        }
    }

    struct Key: Hashable, Sendable {
        let id: String
        let pid: pid_t
        let rightClick: Bool
    }
    var key: Key { Key(id: item.id, pid: candidatePIDs.first ?? item.pid, rightClick: rightClick) }

    enum Route: Equatable {
        case mouse
        case accessibility(String)
        case unavailable
    }

    /// Four-tier zero-cursor-first routing:
    /// - When `preferMouseClick` (learned app requirement) or `hasClickModifiers` (`⌥`/`⇧`) is set:
    ///   prefer `.mouse` (invisible cursor) if clickable, falling back to AX when hidden.
    /// - Left-click (normal): ALWAYS prefers zero-cursor `AXPress` before `.mouse` — eliminates cursor
    ///   flight on 80%+ of apps and works reliably with Electron/Chromium status items on macOS 27.
    /// - Right-click (normal): uses zero-cursor `AXShowMenu` for menu-only items (`!contains(AXPress)`);
    ///   for dual-action items where right-click may expose a distinct context menu, uses `InvisibleClickPointer`
    ///   when clickable (and falls back to `AXShowMenu` when hidden).
    static func route(
        rightClick: Bool,
        canClick: Bool,
        actions: [String],
        preferMouseClick: Bool = false,
        hasClickModifiers: Bool = false
    ) -> Route {
        let press = kAXPressAction as String
        let showMenu = kAXShowMenuAction as String

        if preferMouseClick || hasClickModifiers {
            return canClick ? .mouse : .unavailable
        }

        if !rightClick {
            if actions.contains(press) { return .accessibility(press) }
            if canClick { return .mouse }
            return .unavailable
        } else {
            let isMenuOnly = actions.contains(showMenu) && !actions.contains(press)
            if isMenuOnly { return .accessibility(showMenu) }
            if canClick { return .mouse }
            return actions.contains(showMenu) ? .accessibility(showMenu) : .unavailable
        }
    }

    // Standard `NSStatusItem.menu = menu` apps expose only `AXPress` (or only `AXShowMenu`)
    // alongside an attached `AXMenu` and present that exact same menu for BOTH left & right clicks!
    // Only distrust the attached menu on right-click when the button exposes BOTH distinct
    // `AXPress` and `AXShowMenu` actions (indicating separate primary vs secondary menus).
    static func acceptsAttachedMenu(rightClick: Bool, actions: [String]) -> Bool {
        if !rightClick { return true }
        let hasPress = actions.contains(kAXPressAction as String)
        let hasShowMenu = actions.contains(kAXShowMenuAction as String)
        return !(hasPress && hasShowMenu)
    }

    enum Mode {
        case hidden, visible, revealed
    }

    /// Detects macOS 27's `»` (`menu-bar-overflow-indicator`) inside `MenuBarAgent`'s extras menu bar.
    static func findOverflowChevron(menuBarAgentPID: pid_t?) -> AXUIElement? {
        guard let agentPID = menuBarAgentPID, agentPID > 0 else { return nil }
        let app = AXUIElementCreateApplication(agentPID)
        AXUIElementSetMessagingTimeout(app, 0.08)
        guard let barObj = AXDiscoveryService.copyAXValueStatic(app, kAXExtrasMenuBarAttribute),
              CFGetTypeID(barObj) == AXUIElementGetTypeID() else { return nil }
        let bar = barObj as! AXUIElement
        AXUIElementSetMessagingTimeout(bar, 0.08)
        guard let children = AXDiscoveryService.copyAXValueStatic(bar, kAXChildrenAttribute) as? [AXUIElement] else {
            return nil
        }
        return children.first { child in
            let ident = (AXDiscoveryService.copyAXValueStatic(child, kAXIdentifierAttribute) as? String) ?? ""
            if ident.contains("overflow-indicator") || ident == "menu-bar-overflow-indicator" {
                return true
            }
            let desc = (AXDiscoveryService.copyAXValueStatic(child, kAXDescriptionAttribute) as? String) ?? ""
            return desc == "»" || desc.localizedCaseInsensitiveContains("overflow")
        }
    }

    static func isOverflowChevronExpanded(_ chevron: AXUIElement) -> Bool? {
        AXUIElementSetMessagingTimeout(chevron, 0.06)
        if let selected = AXDiscoveryService.copyAXValueStatic(chevron, kAXSelectedAttribute) as? Bool {
            return selected
        }
        if let expanded = AXDiscoveryService.copyAXValueStatic(chevron, kAXExpandedAttribute) as? Bool {
            return expanded
        }
        if let num = AXDiscoveryService.copyAXValueStatic(chevron, kAXValueAttribute) as? NSNumber {
            return num.boolValue
        }
        return nil
    }

    static func collapseOverflowChevronIfNeeded(_ chevron: SendableAXElement?) {
        guard let chevron else { return }
        if isOverflowChevronExpanded(chevron.element) == false {
            return
        }
        AXUIElementSetMessagingTimeout(chevron.element, 0.06)
        _ = AXUIElementPerformAction(chevron.element, kAXPressAction as CFString)
    }

    func resolve(_ mode: Mode) -> ResolvedTarget? {
        if mode == .hidden {
            for pid in candidatePIDs {
                if let current = AXDiscoveryService.statusElement(pid: pid, instanceIndex: item.axChildIndex) {
                    return ResolvedTarget(element: SendableAXElement(current), pid: pid)
                }
            }
            guard let lastButton else { return nil }
            var owner: pid_t = 0
            let element = lastButton.element
            guard AXUIElementGetPid(element, &owner) == .success, candidatePIDs.contains(owner),
                  let role = AXDiscoveryService.copyAXValueStatic(element, kAXRoleAttribute) as? String,
                  [kAXMenuBarItemRole as String, "AXMenuExtra", kAXButtonRole as String].contains(role) else { return nil }
            return ResolvedTarget(element: lastButton, pid: owner)
        }
        let waitForReveal = mode == .revealed
        let bands = MenuBarGeometry.liveMenuBarBands()
        let start = ContinuousClock.now
        let deadline = start + .milliseconds(waitForReveal ? 1300 : 220)
        var lastHit: (pid: pid_t, point: CGPoint)?
        var expandedChevron: SendableAXElement?
        var triedOverflowExpand = false
        repeat {
            var fallback: ResolvedTarget?
            var hit: (pid: pid_t, point: CGPoint)?
            for pid in candidatePIDs {
                let live = AXDiscoveryService.statusElement(pid: pid, instanceIndex: item.axChildIndex)
                guard let element = live ?? statusWindowElement(forPID: pid, bands: bands) else { continue }
                let target = ResolvedTarget(element: SendableAXElement(element), pid: pid, expandedOverflowChevron: expandedChevron)
                // A parked parent icon must not mask a clickable helper process.
                guard let point = clickPoint(element, ownerPID: pid, bands: bands) else {
                    if fallback == nil { fallback = target }
                    continue
                }
                if !waitForReveal || (lastHit?.pid == pid && hypot(lastHit!.point.x - point.x, lastHit!.point.y - point.y) < 1.5) {
                    return target
                }
                hit = (pid, point)
                break
            }
            // If a revealed item still hasn't appeared on screen after 380ms, check whether macOS 27
            // folded it behind MenuBarAgent's `»` overflow indicator and expand `»` automatically.
            if waitForReveal && !triedOverflowExpand && hit == nil && ContinuousClock.now >= start + .milliseconds(380) {
                triedOverflowExpand = true
                if let chevron = Self.findOverflowChevron(menuBarAgentPID: menuBarAgentPID),
                   Self.isOverflowChevronExpanded(chevron) != true {
                    AXUIElementSetMessagingTimeout(chevron, 0.08)
                    if AXUIElementPerformAction(chevron, kAXPressAction as CFString) == .success {
                        expandedChevron = SendableAXElement(chevron)
                        usleep(60_000)
                        continue
                    }
                }
            }
            if .now >= deadline {
                if hit == nil, let fallback { return fallback }
                Self.collapseOverflowChevronIfNeeded(expandedChevron)
                return nil
            }
            lastHit = hit
            // Check the first few frames promptly, still requiring two settled hits.
            usleep(ContinuousClock.now < start + .milliseconds(120) ? 6_000 : 25_000)
        } while true
    }

    // Some status items have an on-screen window before AXExtrasMenuBar is published.
    // Only use a unique window owned by this process and a matching AX hit.
    private func statusWindowElement(forPID pid: pid_t, bands: [MenuBarGeometry.DisplayMenuBarBand]) -> AXUIElement? {
        guard item.axChildIndex == 0 else { return nil }
        let candidates = MenuMirrorService.visibleWindows(for: pid).filter {
            $0.layer == CGWindowLevelForKey(.statusWindow) && MenuBarGeometry.isValidMenuBarFrame($0.bounds, in: bands)
        }
        guard candidates.count == 1, let frame = candidates.first?.bounds else { return nil }
        guard let hit = Self.topmostElement(at: CGPoint(x: frame.midX, y: frame.midY))?.element else { return nil }
        AXUIElementSetMessagingTimeout(hit, 0.10)
        var owner: pid_t = 0
        guard AXUIElementGetPid(hit, &owner) == .success, owner == pid || owner == menuBarAgentPID,
              let actual = AXDiscoveryService.copyAXFrameStatic(hit),
              abs(actual.midX - frame.midX) < 4, abs(actual.midY - frame.midY) < 4,
              let role = AXDiscoveryService.copyAXValueStatic(hit, kAXRoleAttribute) as? String,
              [kAXMenuBarItemRole as String, "AXMenuExtra", kAXButtonRole as String].contains(role) else { return nil }
        return hit
    }

    enum Delivery {
        case mousePosted, accessibilitySent, timedOut, failed

        func canRehideImmediately(mode: Mode, rightClick: Bool) -> Bool {
            self == .mousePosted && mode == .revealed && rightClick
        }
    }

    func send(to element: AXUIElement, ownerPID: pid_t, mode: Mode, forceMouse: Bool = false) -> Delivery {
        let bands = mode == .hidden ? [] : MenuBarGeometry.liveMenuBarBands()
        // A hidden item's reported coordinates may belong to a different app.
        let point = mode == .hidden ? nil : clickPoint(element, ownerPID: ownerPID, bands: bands)
        let canClick = point != nil && CGPreflightPostEventAccess()
        let actions = AXDiscoveryService.copyAXActionsStatic(element)
        let route = Self.route(
            rightClick: rightClick,
            canClick: canClick,
            actions: actions,
            preferMouseClick: preferMouseClick || forceMouse,
            hasClickModifiers: hasClickModifiers
        )
        switch route {
        case .mouse:
            guard let point else { return .failed }
            return Self.postClick(at: point, rightClick: rightClick, modifiers: modifiers) ? .mousePosted : .failed
        case .accessibility(let action):
            // Return to probing quickly if AXPress enters a modal menu loop.
            AXUIElementSetMessagingTimeout(element, 0.025)
            defer { AXUIElementSetMessagingTimeout(element, 0.12) }
            let error = AXUIElementPerformAction(element, action as CFString)
            // A menu tracking loop can outlive the AX timeout. Observe it without clicking twice.
            if error == .cannotComplete { return .timedOut }
            if error == .success { return .accessibilitySent }
            // Immediate Tier-4 invisible fallback if AXPress explicitly failed on a visible/revealed button.
            if canClick, let point {
                return Self.postClick(at: point, rightClick: rightClick, modifiers: modifiers) ? .mousePosted : .failed
            }
            return .failed
        case .unavailable:
            return .failed
        }
    }

    // Status clicks must check the frontmost element, including MenuBarAgent.
    // System-wide AX hit testing may synchronously call our own NSView methods.
    static func topmostElement(at point: CGPoint) -> SendableAXElement? {
        let probe: @MainActor @Sendable () -> SendableAXElement? = {
            let system = AXUIElementCreateSystemWide()
            AXUIElementSetMessagingTimeout(system, 0.08)
            var hit: AXUIElement?
            var owner: pid_t = 0
            guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
                  let hit, AXUIElementGetPid(hit, &owner) == .success, owner != getpid() else { return nil }
            return SendableAXElement(hit)
        }
        if Thread.isMainThread { return MainActor.assumeIsolated { probe() } }
        return DispatchQueue.main.sync(execute: probe)
    }

    private func clickPoint(
        _ element: AXUIElement,
        ownerPID: pid_t,
        bands: [MenuBarGeometry.DisplayMenuBarBand]
    ) -> CGPoint? {
        guard let frame = AXDiscoveryService.copyAXFrameStatic(element),
              MenuBarGeometry.isValidMenuBarFrame(frame, in: bands) else {
            return nil
        }
        let point = CGPoint(x: frame.midX, y: frame.midY)
        guard let hit = Self.topmostElement(at: point)?.element else { return nil }
        if CFEqual(hit, element) { return point }
        var pid: pid_t = 0
        guard AXUIElementGetPid(hit, &pid) == .success else { return nil }
        AXUIElementSetMessagingTimeout(hit, 0.08)
        if pid == ownerPID,
           let parent = AXDiscoveryService.copyAXValueStatic(hit, kAXParentAttribute),
           CFEqual(parent, element) { return point }
        // Some systems expose a proxy in MenuBarAgent. Reject a generic bar, parked
        // coordinates and neighboring icons even when the owning process matches.
        guard pid == ownerPID || pid == menuBarAgentPID,
              let role = AXDiscoveryService.copyAXValueStatic(hit, kAXRoleAttribute) as? String,
              [kAXMenuBarItemRole as String, "AXMenuExtra", kAXButtonRole as String].contains(role),
              let actual = AXDiscoveryService.copyAXFrameStatic(hit),
              actual.contains(point), abs(actual.midX - point.x) <= 3 else { return nil }
        return point
    }

    static func mouseEvents(
        at point: CGPoint,
        rightClick: Bool,
        modifiers: NSEvent.ModifierFlags = []
    ) -> (CGEvent, CGEvent)? {
        guard let pair = InvisibleClickPointer.mouseEvents(at: point, rightClick: rightClick, modifiers: modifiers) else {
            return nil
        }
        return (pair.down, pair.up)
    }

    static let clickTag: Int64 = InvisibleClickPointer.clickTag

    private static func postClick(
        at point: CGPoint,
        rightClick: Bool,
        modifiers: NSEvent.ModifierFlags = []
    ) -> Bool {
        InvisibleClickPointer.postClick(at: point, rightClick: rightClick, modifiers: modifiers)
    }
}
