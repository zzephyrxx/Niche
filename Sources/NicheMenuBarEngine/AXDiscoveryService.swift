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

    private struct RawDiscoveredEntry: @unchecked Sendable {
        let item: MenuBarItem
        let element: AXUIElement
    }

    private final class ThreadSafeCollector: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [RawDiscoveredEntry] = []

        func append(_ batch: [RawDiscoveredEntry]) {
            guard !batch.isEmpty else { return }
            lock.lock()
            entries.append(contentsOf: batch)
            lock.unlock()
        }

        func snapshot() -> [RawDiscoveredEntry] {
            lock.lock()
            defer { lock.unlock() }
            return entries
        }
    }

    private var elementCache: [String: AXUIElement] = [:]
    private var knownMenuBarPIDs: Set<pid_t> = []
    private nonisolated(unsafe) var launchObserver: NSObjectProtocol?
    private nonisolated(unsafe) var terminateObserver: NSObjectProtocol?

    public var onRunningAppsChanged: (() -> Void)?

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
                    self?.knownMenuBarPIDs.remove(pid)
                }
                self?.onRunningAppsChanged?()
            }
        }
    }

    deinit {
        let nc = NSWorkspace.shared.notificationCenter
        if let launchObserver { nc.removeObserver(launchObserver) }
        if let terminateObserver { nc.removeObserver(terminateObserver) }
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
                ? "输入法"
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

                var batch: [RawDiscoveredEntry] = []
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
                    batch.append(RawDiscoveredEntry(item: item, element: child))
                }
                collector.append(batch)
            }
        }
        group.wait()

        var newCache: [String: AXUIElement] = [:]
        var discovered: [MenuBarItem] = []
        var activePIDs = Set<pid_t>()

        for entry in collector.snapshot() {
            discovered.append(entry.item)
            newCache[entry.item.id] = entry.element
            activePIDs.insert(entry.item.pid)
        }

        if !useCache {
            knownMenuBarPIDs = activePIDs
        }
        discovered.sort { $0.frame.minX < $1.frame.minX }
        elementCache = newCache
        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        return (discovered, elapsed)
    }

    /// Fast ~2ms single-process AXExtrasMenuBar lookup used right after temporarily revealing a hidden app.
    public func discoverSinglePID(_ pid: pid_t, bundleID: String, appName: String, appPath: String?) -> MenuBarItem? {
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.15)
        guard let barObj = Self.copyAXValueStatic(axApp, kAXExtrasMenuBarAttribute) else { return nil }
        let barElem = barObj as! AXUIElement
        AXUIElementSetMessagingTimeout(barElem, 0.15)
        guard let children = Self.copyAXValueStatic(barElem, kAXChildrenAttribute) as? [AXUIElement],
              let first = children.first else {
            return nil
        }
        AXUIElementSetMessagingTimeout(first, 0.15)
        let frame = Self.copyAXFrameStatic(first) ?? .zero
        let title = (Self.copyAXValueStatic(first, kAXTitleAttribute) as? String) ?? ""
        let axDesc = (Self.copyAXValueStatic(first, kAXDescriptionAttribute) as? String) ?? ""
        let actions = Self.copyAXActionsStatic(first)
        let key = ItemKey(bundleID: bundleID, instanceIndex: 0)
        let isSystem = bundleID.hasPrefix("com.apple.")
        let isOutside = !isSystem && (appPath.map { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/") } ?? false)
        let item = MenuBarItem(
            key: key,
            pid: pid,
            appName: appName,
            axTitle: title,
            axDescription: axDesc,
            frame: frame,
            actions: actions,
            isSystemItem: isSystem,
            isOutsideApplications: isOutside,
            appPath: appPath,
            isInHiddenZone: false
        )
        elementCache[item.id] = first
        knownMenuBarPIDs.insert(pid)
        return item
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
                        if let matched = existingItems.first(where: { $0.pid == pid && $0.isManageableItem }) {
                            elementCache[matched.id] = elem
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
                            appName: isAllowedSystem ? "输入法" : (app.localizedName ?? bid),
                            axTitle: title,
                            axDescription: axDesc,
                            frame: frame,
                            actions: actions,
                            isSystemItem: !isThirdParty,
                            isOutsideApplications: isOutside,
                            appPath: appPath,
                            isInHiddenZone: false
                        )
                        elementCache[item.id] = elem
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

    public func hasCachedElement(for itemID: String) -> Bool {
        elementCache[itemID] != nil
    }

    public func cachedElement(for itemID: String) -> SendableAXElement? {
        elementCache[itemID].map(SendableAXElement.init)
    }

    public nonisolated static func liveFrame(of element: SendableAXElement) -> CGRect? {
        copyAXFrameStatic(element.element)
    }

    /// Triggers a status item via native AX action (`AXShowMenu`/`AXPress`) or real mouse click.
    public nonisolated static func triggerElement(
        _ wrapped: SendableAXElement,
        actions: [String],
        fallbackFrame: CGRect,
        rightClick: Bool,
        preferRealClick: Bool = false
    ) {
        let elem = wrapped.element
        AXUIElementSetMessagingTimeout(elem, 0.20)
        if rightClick || preferRealClick {
            let targetFrame = copyAXFrameStatic(elem) ?? fallbackFrame
            if targetFrame.width > 0, targetFrame.minX >= 0 {
                _ = postSyntheticClickStatic(at: CGPoint(x: targetFrame.midX, y: targetFrame.midY), rightClick: rightClick)
                return
            }
        }
        let preferredAction = actions.contains(kAXShowMenuAction as String)
            ? (kAXShowMenuAction as String)
            : (kAXPressAction as String)
        let err = AXUIElementPerformAction(elem, preferredAction as CFString)
        if err != .success, let live = copyAXFrameStatic(elem) ?? (fallbackFrame.width > 0 ? fallbackFrame : nil),
           live.width > 0, live.minX >= 0 {
            _ = postSyntheticClickStatic(at: CGPoint(x: live.midX, y: live.midY), rightClick: false)
        }
    }

    /// Fires a real synthetic mouse click directly at the status item's live on-screen AX frame
    /// (used when `AXPress` returned `.success` as a silent no-op on Electron/SwiftUI/custom status items).
    public nonisolated static func triggerRealClickFallback(
        _ wrapped: SendableAXElement,
        fallbackFrame: CGRect,
        rightClick: Bool
    ) {
        let elem = wrapped.element
        AXUIElementSetMessagingTimeout(elem, 0.15)
        let live = copyAXFrameStatic(elem) ?? fallbackFrame
        guard live.width > 0, live.minX >= 0 else { return }
        _ = postSyntheticClickStatic(at: CGPoint(x: live.midX, y: live.midY), rightClick: rightClick)
    }

    /// Queries the frontmost application's left-side menu bar rightmost X coordinate (~1-2ms).
    public func frontmostAppMenuMaxX() -> CGFloat {
        guard let front = NSWorkspace.shared.frontmostApplication else { return 300 }
        let axApp = AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(axApp, 0.06)
        guard let barObj = Self.copyAXValueStatic(axApp, kAXMenuBarAttribute) else { return 300 }
        guard let children = Self.copyAXValueStatic(barObj as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement],
              !children.isEmpty else {
            return 300
        }
        var maxX: CGFloat = 220
        for child in children {
            if let f = Self.copyAXFrameStatic(child) {
                maxX = max(maxX, f.maxX)
            }
        }
        return maxX
    }

    public func invoke(item: MenuBarItem, rightClick: Bool = false) -> InvokeOutcome {
        let start = CFAbsoluteTimeGetCurrent()
        guard let elem = elementCache[item.id] else {
            return InvokeOutcome(
                itemID: item.id,
                method: "cache-miss",
                success: false,
                latencyMs: 0,
                detail: "AX 元素未缓存，请刷新后重试"
            )
        }

        if !rightClick {
            let preferredAction = item.actions.contains(kAXShowMenuAction as String)
                ? (kAXShowMenuAction as String)
                : (kAXPressAction as String)
            let err = AXUIElementPerformAction(elem, preferredAction as CFString)
            let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            if err == .success {
                return InvokeOutcome(
                    itemID: item.id,
                    method: preferredAction,
                    success: true,
                    latencyMs: elapsed,
                    detail: "已触发 \(item.displayLabel)"
                )
            }
            if let liveFrame = Self.copyAXFrameStatic(elem), liveFrame.width > 0, liveFrame.minX >= 0 {
                let ok = postSyntheticClick(at: CGPoint(x: liveFrame.midX, y: liveFrame.midY), rightClick: false)
                let total = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
                return InvokeOutcome(
                    itemID: item.id,
                    method: "CGEventLeftFallback",
                    success: ok,
                    latencyMs: total,
                    detail: ok ? "已通过点击代理触发 \(item.displayLabel)" : "触发失败 (AX \(err.rawValue))"
                )
            }
            return InvokeOutcome(
                itemID: item.id,
                method: preferredAction,
                success: false,
                latencyMs: elapsed,
                detail: "触发失败 (AX \(err.rawValue))"
            )
        } else {
            let targetFrame = Self.copyAXFrameStatic(elem) ?? item.frame
            guard targetFrame.width > 0, targetFrame.minX >= 0 else {
                return InvokeOutcome(
                    itemID: item.id,
                    method: "CGEventRightClick",
                    success: false,
                    latencyMs: 0,
                    detail: "无法定位目标图标坐标"
                )
            }
            let ok = postSyntheticClick(at: CGPoint(x: targetFrame.midX, y: targetFrame.midY), rightClick: true)
            let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            return InvokeOutcome(
                itemID: item.id,
                method: "CGEventRightClick",
                success: ok,
                latencyMs: elapsed,
                detail: ok ? "已右键点击 \(item.displayLabel)" : "右键点击失败"
            )
        }
    }

    /// Captures a lightweight snapshot of a target app's currently open AX windows before invocation
    /// so we can identify and relocate its newly opened popover/window right to the clicked Niche tile.
    public func snapshotWindowFrames(forPID pid: pid_t) -> [CGRect] {
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.08)
        guard let wins = Self.copyAXValueStatic(axApp, kAXWindowsAttribute) as? [AXUIElement] else {
            return []
        }
        return wins.compactMap { Self.copyAXFrameStatic($0) }
    }

    /// High-frequency relocation starting at 4ms so newly opened popover/panel windows move cleanly
    /// to the clicked Niche tile almost before their first composited frame (minimizing top-bar flash),
    /// with a brief follow-up re-assertion in case the app repositions on `viewDidAppear`.
    public func relocateNewlyOpenedPopup(
        forPID pid: pid_t,
        previousWindowFrames: [CGRect],
        anchorTileAX: CGRect,
        panelFrameAX: CGRect?,
        panelStaysOpen: Bool
    ) {
        let delays: [TimeInterval] = [0.004, 0.014, 0.030, 0.055, 0.095, 0.150, 0.240]
        var relocateCount = 0

        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard relocateCount < 2 else { return }
                if Self.attemptRelocatePopupWindow(
                    pid: pid,
                    previousFrames: previousWindowFrames,
                    anchorTileAX: anchorTileAX,
                    panelFrameAX: panelFrameAX,
                    panelStaysOpen: panelStaysOpen
                ) {
                    relocateCount += 1
                }
            }
        }
    }

    /// True if `pid` currently has an open popover/menu/new window relative to `previousWindowFrames`.
    public func hasActivePopupOrMenu(forPID pid: pid_t, previousWindowFrames: [CGRect]) -> Bool {
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.08)
        if let appKids = Self.copyAXValueStatic(axApp, kAXChildrenAttribute) as? [AXUIElement],
           appKids.contains(where: { (Self.copyAXValueStatic($0, kAXRoleAttribute) as? String) == (kAXMenuRole as String) }) {
            return true
        }
        if let wins = Self.copyAXValueStatic(axApp, kAXWindowsAttribute) as? [AXUIElement] {
            for w in wins {
                guard let frame = Self.copyAXFrameStatic(w), frame.width > 40, frame.height > 30 else { continue }
                let existedBefore = previousWindowFrames.contains { prev in
                    abs(prev.minX - frame.minX) < 3 && abs(prev.minY - frame.minY) < 3
                        && abs(prev.width - frame.width) < 3 && abs(prev.height - frame.height) < 3
                }
                if !existedBefore {
                    return true
                }
            }
        }
        return false
    }

    private static func attemptRelocatePopupWindow(
        pid: pid_t,
        previousFrames: [CGRect],
        anchorTileAX: CGRect,
        panelFrameAX: CGRect?,
        panelStaysOpen: Bool
    ) -> Bool {
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.08)
        guard let wins = copyAXValueStatic(axApp, kAXWindowsAttribute) as? [AXUIElement],
              !wins.isEmpty else {
            return false
        }

        // Prefer a newly appeared window, or a menu-bar-anchored popup window (minY <= 60)
        var candidate: (AXUIElement, CGRect)?
        for w in wins {
            guard let frame = copyAXFrameStatic(w), frame.width > 40, frame.height > 30 else { continue }
            var settable: DarwinBoolean = false
            guard AXUIElementIsAttributeSettable(w, kAXPositionAttribute as CFString, &settable) == .success,
                  settable.boolValue else {
                continue
            }
            let existedBefore = previousFrames.contains { prev in
                abs(prev.minX - frame.minX) < 3 && abs(prev.minY - frame.minY) < 3
                    && abs(prev.width - frame.width) < 3 && abs(prev.height - frame.height) < 3
            }
            if !existedBefore || frame.minY <= 64 {
                candidate = (w, frame)
                break
            }
        }

        guard let (targetWin, winFrame) = candidate else { return false }
        guard let screen = NSScreen.screens.first(where: { screen in
            let axScreen = CGRect(x: screen.frame.minX, y: 0, width: screen.frame.width, height: screen.frame.height)
            return axScreen.contains(CGPoint(x: anchorTileAX.midX, y: anchorTileAX.midY))
        }) ?? NSScreen.main else {
            return false
        }

        let screenBounds = screen.frame
        let menuBarTop = max(screen.frame.height - screen.visibleFrame.maxY, 30)
        let maxBottom = screen.frame.height - (screen.visibleFrame.minY - screen.frame.minY) - 10

        var targetX: CGFloat
        var targetY: CGFloat

        if panelStaysOpen, let panelAX = panelFrameAX {
            // Place cleanly beside Niche's open alcove aligned with the clicked tile so neither overlaps
            let leftCandidate = panelAX.minX - winFrame.width - 10
            let rightCandidate = panelAX.maxX + 10
            if leftCandidate >= screenBounds.minX + 10 {
                targetX = leftCandidate
            } else if rightCandidate + winFrame.width <= screenBounds.maxX - 10 {
                targetX = rightCandidate
            } else {
                targetX = anchorTileAX.midX - winFrame.width / 2
            }
            targetY = anchorTileAX.minY - 6
        } else {
            // Place directly centered below the clicked tile
            targetX = anchorTileAX.midX - winFrame.width / 2
            targetY = anchorTileAX.maxY + 8
        }

        // Clamp strictly within visible display bounds
        targetX = min(max(targetX, screenBounds.minX + 10), screenBounds.maxX - winFrame.width - 10)
        targetY = min(max(targetY, menuBarTop + 6), max(menuBarTop + 6, maxBottom - winFrame.height))

        var pt = CGPoint(x: targetX.rounded(), y: targetY.rounded())
        guard let axVal = AXValueCreate(.cgPoint, &pt) else { return false }
        return AXUIElementSetAttributeValue(targetWin, kAXPositionAttribute as CFString, axVal) == .success
    }

    private func postSyntheticClick(at point: CGPoint, rightClick: Bool) -> Bool {
        Self.postSyntheticClickStatic(at: point, rightClick: rightClick)
    }

    public nonisolated static func postSyntheticClickStatic(at point: CGPoint, rightClick: Bool) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }
        let originalLocation = CGEvent(source: nil)?.location

        let downType: CGEventType = rightClick ? .rightMouseDown : .leftMouseDown
        let upType: CGEventType = rightClick ? .rightMouseUp : .leftMouseUp
        let button: CGMouseButton = rightClick ? .right : .left

        guard let move = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left),
              let down = CGEvent(mouseEventSource: source, mouseType: downType, mouseCursorPosition: point, mouseButton: button),
              let up = CGEvent(mouseEventSource: source, mouseType: upType, mouseCursorPosition: point, mouseButton: button) else {
            return false
        }
        move.post(tap: .cghidEventTap)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)

        // Snap pointer back immediately so the user's cursor stays on the Niche tile
        if let orig = originalLocation {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) {
                CGWarpMouseCursorPosition(orig)
            }
        }
        return true
    }

    nonisolated private static func copyAXValueStatic(_ elem: AXUIElement, _ attr: String) -> AnyObject? {
        var val: CFTypeRef?
        guard AXUIElementCopyAttributeValue(elem, attr as CFString, &val) == .success else { return nil }
        return val
    }

    nonisolated private static func copyAXFrameStatic(_ elem: AXUIElement) -> CGRect? {
        guard let posVal = copyAXValueStatic(elem, kAXPositionAttribute),
              let sizeVal = copyAXValueStatic(elem, kAXSizeAttribute) else {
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

    nonisolated private static func copyAXActionsStatic(_ elem: AXUIElement) -> [String] {
        var arr: CFArray?
        guard AXUIElementCopyActionNames(elem, &arr) == .success, let list = arr as? [String] else {
            return []
        }
        return list
    }
}
