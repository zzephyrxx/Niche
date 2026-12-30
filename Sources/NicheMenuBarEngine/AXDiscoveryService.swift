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
    }

    private struct Entry: Sendable {
        let item: MenuBarItem
        let button: SendableAXElement
        var menu: SendableAXElement?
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
    // Retain the AX handle only for its original process and status-item index.
    private var lastButtons: [ItemKey: Entry] = [:]

    func lastButton(for item: MenuBarItem) -> SendableAXElement? {
        guard let entry = lastButtons[item.key], entry.item.pid == item.pid else { return nil }
        return entry.button
    }

    func attachedMenu(for click: StatusItemClick) -> SendableAXElement? {
        guard let entry = lastButtons[click.item.key], entry.item.pid == click.item.pid,
              StatusItemClick.acceptsAttachedMenu(rightClick: click.rightClick, actions: entry.item.actions)
        else { return nil }
        return entry.menu
    }

    private var knownMenuBarPIDs: Set<pid_t> = []
    private nonisolated(unsafe) var launchObserver: NSObjectProtocol?
    private nonisolated(unsafe) var terminateObserver: NSObjectProtocol?
    private nonisolated(unsafe) var runningAppsObservation: NSKeyValueObservation?

    public var onRunningAppsChanged: (() -> Void)?
    /// Fires immediately (zero debounce) whenever any process — including `LSUIElement` menu bar apps — exits.
    public var onProcessesTerminated: ((Set<pid_t>) -> Void)?

    public func forgetPID(_ pid: pid_t) {
        knownMenuBarPIDs.remove(pid)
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
                if let pid {
                    self?.knownMenuBarPIDs.insert(pid)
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
                if let pid {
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
            let oldPIDs = Set((change.oldValue ?? []).map(\.processIdentifier))
            let newPIDs = Set((change.newValue ?? []).map(\.processIdentifier))
            let removed = oldPIDs.subtracting(newPIDs)
            let added = newPIDs.subtracting(oldPIDs)
            guard !removed.isEmpty || !added.isEmpty else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                for pid in added { self.knownMenuBarPIDs.insert(pid) }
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

    public func discover(
        dividerX: CGFloat?,
        forceFullScan: Bool = false
    ) -> (items: [MenuBarItem], latencyMs: Double) {
        let start = CFAbsoluteTimeGetCurrent()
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
                isOutsideApps: isOutsideApps
            )
        }

        // Bounded 4-way concurrency with 250ms timeout avoids macOS AX IPC starvation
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
                AXUIElementSetMessagingTimeout(axApp, 0.25)
                guard let barObj = Self.copyAXValueStatic(axApp, kAXExtrasMenuBarAttribute) else { return }
                let barElem = barObj as! AXUIElement
                AXUIElementSetMessagingTimeout(barElem, 0.25)
                guard let children = Self.copyAXValueStatic(barElem, kAXChildrenAttribute) as? [AXUIElement],
                      !children.isEmpty else {
                    return
                }

                var batch: [Entry] = []
                for (childIdx, child) in children.enumerated() {
                    AXUIElementSetMessagingTimeout(child, 0.25)
                    let frame = Self.copyAXFrameStatic(child) ?? .zero
                    let title = (Self.copyAXValueStatic(child, kAXTitleAttribute) as? String) ?? ""
                    let axDesc = (Self.copyAXValueStatic(child, kAXDescriptionAttribute) as? String) ?? ""
                    let actions = Self.copyAXActionsStatic(child)
                    let key = ItemKey(bundleID: desc.bundleID, instanceIndex: childIdx)
                    let isLeft = dividerX.map { frame.width > 0 && frame.midX < $0 } ?? false

                    let item = MenuBarItem(
                        key: key,
                        pid: desc.pid,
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
                    batch.append(Entry(item: item, button: SendableAXElement(child), menu: menu))
                }
                collector.append(batch)
            }
        }
        group.wait()

        let snapshot = collector.snapshot()
        for var entry in snapshot {
            let key = entry.item.key
            if entry.menu == nil, let previous = lastButtons[key],
               previous.item.pid == entry.item.pid, CFEqual(previous.button.element, entry.button.element) {
                entry.menu = previous.menu
            }
            lastButtons[key] = entry
        }
        var discovered = snapshot.map(\.item)
        let activePIDs = Set(discovered.map(\.pid))

        if !useCache {
            knownMenuBarPIDs = activePIDs
        }
        discovered.sort { $0.frame.minX < $1.frame.minX }
        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        return (discovered, elapsed)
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

    /// Ultra-fast (< 1ms) live top-bar hit-test combining `AXUIElementCopyElementAtPosition` with
    /// cached status item frames — reliably identifies the exact menu bar app grabbed during `⌘ + Drag`
    /// even if Niche hasn't been opened recently or menu bar icons shifted!
    public func hitTestMenuBarItem(atAXPoint axPoint: CGPoint, existingItems: [MenuBarItem]) -> MenuBarItem? {
        let selfPID = ProcessInfo.processInfo.processIdentifier

        // 1. Live system-wide AX hit-test directly under cursor
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.06)
        var rawElem: AXUIElement?
        if AXUIElementCopyElementAtPosition(sys, Float(axPoint.x), Float(axPoint.y), &rawElem) == .success,
           let elem = rawElem {
            var pid: pid_t = 0
            if AXUIElementGetPid(elem, &pid) == .success, pid != 0, pid != selfPID {
                let role = (Self.copyAXValueStatic(elem, kAXRoleAttribute) as? String) ?? ""
                if let app = NSRunningApplication(processIdentifier: pid),
                   let bid = app.bundleIdentifier,
                   !bid.isEmpty,
                   bid != Bundle.main.bundleIdentifier {
                    let isAllowedSystem = (bid == MenuBarItem.inputMethodBundleID)
                    let isThirdParty = !bid.hasPrefix("com.apple.")
                    if (isThirdParty || isAllowedSystem) && (role == (kAXMenuBarItemRole as String) || role == "AXMenuExtra" || role == (kAXButtonRole as String)) {
                        if let matched = existingItems.first(where: { $0.pid == pid && $0.isManageableItem && $0.frame.contains(axPoint) }) {
                            return matched
                        }
                        let frame = Self.copyAXFrameStatic(elem) ?? CGRect(x: axPoint.x - 12, y: 0, width: 24, height: 24)
                        let title = (Self.copyAXValueStatic(elem, kAXTitleAttribute) as? String) ?? ""
                        let axDesc = (Self.copyAXValueStatic(elem, kAXDescriptionAttribute) as? String) ?? ""
                        let actions = Self.copyAXActionsStatic(elem)
                        let appPath = app.bundleURL?.path
                        let isOutside = isThirdParty && (appPath.map { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") } ?? false)
                        let item = MenuBarItem(
                            key: ItemKey(bundleID: bid, instanceIndex: 0),
                            pid: pid,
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

        // 2. Fallback to exact visible item frames (excluding macOS 27 hidden/stacked slots)
        let visibleCandidates = existingItems.filter {
            $0.isManageableItem && !$0.isInHiddenZone && $0.frame.width > 0
        }
        if let exact = visibleCandidates.first(where: {
            $0.frame.insetBy(dx: -6, dy: -10).contains(axPoint)
        }) {
            return exact
        }
        // 3. Nearest horizontal visible item within ±20pt (covers macOS 27 MenuBarAgent-wrapped edges)
        var best: (item: MenuBarItem, dist: CGFloat)?
        for item in visibleCandidates {
            let d = abs(item.frame.midX - axPoint.x)
            if d <= 20, best == nil || d < best!.dist {
                best = (item, d)
            }
        }
        return best?.item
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
    let menuBarAgentPID: pid_t?
    let lastButton: SendableAXElement?
    /// Ordered candidate PIDs capable of owning this app's status item (item's own PID,
    /// same-bundle sibling PIDs, Control Center `menuItemLocations` helpers, and embedded `.app` helpers).
    let candidatePIDs: [pid_t]

    init(
        item: MenuBarItem,
        rightClick: Bool,
        menuBarAgentPID: pid_t?,
        lastButton: SendableAXElement?,
        candidatePIDs: [pid_t]? = nil
    ) {
        self.item = item
        self.rightClick = rightClick
        self.menuBarAgentPID = menuBarAgentPID
        self.lastButton = lastButton
        let list = candidatePIDs ?? [item.pid]
        self.candidatePIDs = list.isEmpty ? [item.pid] : list
    }

    struct ResolvedTarget: Sendable {
        let element: SendableAXElement
        let pid: pid_t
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

    static func route(rightClick: Bool, canClick: Bool, actions: [String]) -> Route {
        if canClick { return .mouse }
        // AXPress is the primary action. Never turn a secondary click into a primary one.
        let action = rightClick ? kAXShowMenuAction as String : kAXPressAction as String
        return actions.contains(action) ? .accessibility(action) : .unavailable
    }

    // A button with distinct press and show-menu actions may have a different
    // context menu. Only reuse its unqualified menu for the primary click.
    static func acceptsAttachedMenu(rightClick: Bool, actions: [String]) -> Bool {
        !rightClick || (actions.contains(kAXShowMenuAction as String) && !actions.contains(kAXPressAction as String))
    }

    enum Mode {
        case hidden, visible, revealed
    }

    func resolve(_ mode: Mode) -> ResolvedTarget? {
        if mode == .hidden {
            for pid in candidatePIDs {
                if let current = AXDiscoveryService.statusElement(pid: pid, instanceIndex: item.key.instanceIndex) {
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
        let start = ContinuousClock.now
        let deadline = start + .milliseconds(waitForReveal ? 1300 : 220)
        var lastHit: (pid: pid_t, point: CGPoint)?
        repeat {
            var fallback: ResolvedTarget?
            var hit: (pid: pid_t, point: CGPoint)?
            for pid in candidatePIDs {
                let live = AXDiscoveryService.statusElement(pid: pid, instanceIndex: item.key.instanceIndex)
                guard let element = live ?? statusWindowElement(forPID: pid) else { continue }
                let target = ResolvedTarget(element: SendableAXElement(element), pid: pid)
                // A parked parent icon must not mask a clickable helper process.
                guard let point = clickPoint(element, ownerPID: pid) else {
                    if fallback == nil { fallback = target }
                    continue
                }
                if !waitForReveal || (lastHit?.pid == pid && lastHit?.point == point) { return target }
                hit = (pid, point)
                break
            }
            if .now >= deadline { return hit == nil ? fallback : nil }
            lastHit = hit
            // Check the first few frames promptly, still requiring two matching hits.
            usleep(ContinuousClock.now < start + .milliseconds(120) ? 6_000 : 25_000)
        } while true
    }

    // Some status items have an on-screen window before AXExtrasMenuBar is published.
    // Only use a unique window owned by this process and a matching AX hit.
    private func statusWindowElement(forPID pid: pid_t) -> AXUIElement? {
        guard item.key.instanceIndex == 0 else { return nil }
        let candidates = MenuMirrorService.visibleWindows(for: pid).filter {
            $0.layer == CGWindowLevelForKey(.statusWindow) && (8...180).contains($0.bounds.width)
                && (10...50).contains($0.bounds.height)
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

    func send(to element: AXUIElement, ownerPID: pid_t, mode: Mode) -> Delivery {
        // A hidden item's reported coordinates may belong to a different app.
        let point = mode == .hidden ? nil : clickPoint(element, ownerPID: ownerPID)
        let canClick = point != nil && CGPreflightPostEventAccess()
        let route = Self.route(rightClick: rightClick, canClick: canClick,
                               actions: canClick ? [] : AXDiscoveryService.copyAXActionsStatic(element))
        switch route {
        case .mouse:
            guard let point else { return .failed }
            return Self.postClick(at: point, rightClick: rightClick) ? .mousePosted : .failed
        case .accessibility(let action):
            // Return to probing quickly if AXPress enters a modal menu loop.
            AXUIElementSetMessagingTimeout(element, 0.025)
            defer { AXUIElementSetMessagingTimeout(element, 0.12) }
            let error = AXUIElementPerformAction(element, action as CFString)
            // A menu tracking loop can outlive the AX timeout. Observe it without clicking twice.
            if error == .cannotComplete { return .timedOut }
            return error == .success ? .accessibilitySent : .failed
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

    private func clickPoint(_ element: AXUIElement, ownerPID: pid_t) -> CGPoint? {
        guard let frame = AXDiscoveryService.copyAXFrameStatic(element),
              !frame.isEmpty, frame.midX.isFinite, frame.midY.isFinite else { return nil }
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

    static func mouseEvents(at point: CGPoint, rightClick: Bool) -> (CGEvent, CGEvent)? {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return nil }
        let button: CGMouseButton = rightClick ? .right : .left
        guard let down = CGEvent(mouseEventSource: source, mouseType: rightClick ? .rightMouseDown : .leftMouseDown,
                                 mouseCursorPosition: point, mouseButton: button),
              let up = CGEvent(mouseEventSource: source, mouseType: rightClick ? .rightMouseUp : .leftMouseUp,
                               mouseCursorPosition: point, mouseButton: button) else { return nil }
        for event in [down, up] {
            event.flags = []
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button.rawValue))
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.eventSourceUserData, value: clickTag)
        }
        return (down, up)
    }

    static let clickTag: Int64 = 0x4E49434845

    private static func postClick(at point: CGPoint, rightClick: Bool) -> Bool {
        guard let (down, up) = mouseEvents(at: point, rightClick: rightClick) else { return false }
        let original = CGEvent(source: nil)?.location
        down.post(tap: .cghidEventTap)
        usleep(10_000)
        up.timestamp = DispatchTime.now().uptimeNanoseconds
        up.post(tap: .cghidEventTap)
        // Probe the popup as soon as mouse-up is posted.
        if let original {
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.012) {
                if let current = CGEvent(source: nil)?.location, hypot(current.x - point.x, current.y - point.y) < 2 {
                    CGWarpMouseCursorPosition(original)
                }
            }
        }
        return true
    }
}
