import AppKit
import Foundation
import NicheCore
import NicheMenuBarEngine

/// Handles Hover (with safe vertical bridge corridor) and Menu Bar scroll gestures.
@MainActor
public final class TriggerController {
    public var hoverEnabled: Bool = true
    public var scrollGestureEnabled: Bool = true
    public var hoverOpenDelay: TimeInterval = 0.12
    public var hoverCloseDelay: TimeInterval = 0.24

    private let triggerFrameProvider: () -> CGRect?
    private let panelFrameProvider: () -> CGRect?
    private let isPanelOpenProvider: () -> Bool
    private let shouldAutoCloseOnExitProvider: () -> Bool
    private let isDragSuspendedProvider: () -> Bool
    private let onOpenRequested: (_ reason: String, _ isHover: Bool) -> Void
    private let onCloseRequested: (String) -> Void

    private var mouseMoveMonitor: Any?
    private var scrollMonitor: Any?
    private var pendingOpenTask: Task<Void, Never>?
    private var pendingCloseTask: Task<Void, Never>?
    private var lastScrollTriggerTime: CFAbsoluteTime = 0

    public init(
        triggerFrameProvider: @escaping () -> CGRect?,
        panelFrameProvider: @escaping () -> CGRect?,
        isPanelOpenProvider: @escaping () -> Bool,
        shouldAutoCloseOnExitProvider: @escaping () -> Bool = { true },
        isDragSuspendedProvider: @escaping () -> Bool,
        onOpenRequested: @escaping (_ reason: String, _ isHover: Bool) -> Void,
        onCloseRequested: @escaping (String) -> Void
    ) {
        self.triggerFrameProvider = triggerFrameProvider
        self.panelFrameProvider = panelFrameProvider
        self.isPanelOpenProvider = isPanelOpenProvider
        self.shouldAutoCloseOnExitProvider = shouldAutoCloseOnExitProvider
        self.isDragSuspendedProvider = isDragSuspendedProvider
        self.onOpenRequested = onOpenRequested
        self.onCloseRequested = onCloseRequested
    }

    public func start() {
        stop()
        mouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            // Ignore synthetic cursor-restore mouseMoved emitted by Niche's InvisibleClickPointer
            if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == 0x4E49434845 {
                return
            }
            Task { @MainActor in
                self?.handleMouseMoved(NSEvent.mouseLocation)
            }
        }
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            let deltaY = event.scrollingDeltaY
            Task { @MainActor in
                self?.handleScroll(deltaY: deltaY, location: NSEvent.mouseLocation)
            }
        }
    }

    public func stop() {
        if let mouseMoveMonitor {
            NSEvent.removeMonitor(mouseMoveMonitor)
            self.mouseMoveMonitor = nil
        }
        if let scrollMonitor {
            NSEvent.removeMonitor(scrollMonitor)
            self.scrollMonitor = nil
        }
        cancelPendingTasks()
    }

    public func cancelPendingTasks() {
        pendingOpenTask?.cancel()
        pendingOpenTask = nil
        pendingCloseTask?.cancel()
        pendingCloseTask = nil
    }

    /// True when the user is holding `⌘` while positioned in the top macOS menu bar strip
    /// (including auto-hidden menu bars and full-screen Spaces).
    public static func isCommandInMenuBar(
        at location: CGPoint,
        modifiers: NSEvent.ModifierFlags = NSEvent.modifierFlags
    ) -> Bool {
        guard modifiers.contains(.command) else { return false }
        return MenuBarGeometry.isInLiveAppKitMenuBarBand(location, extraBottomMargin: 6)
    }

    /// Pure decision helper determining whether hover-exit auto-close should fire.
    public static func shouldScheduleHoverAutoClose(
        isAutoCloseAllowed: Bool,
        isInsideSafeZone: Bool,
        isDragSuspended: Bool,
        isCommandInMenuBar: Bool
    ) -> Bool {
        isAutoCloseAllowed && !isInsideSafeZone && !isDragSuspended && !isCommandInMenuBar
    }

    /// Shared safe-zone test covering Niche's trigger icon, the alcove panel, and the bridge corridor between them.
    private func isLocationInSafeZone(_ loc: CGPoint) -> Bool {
        let expandedTrigger = triggerFrameProvider()?.insetBy(dx: -5, dy: -4)
        let isOverTrigger = expandedTrigger?.contains(loc) ?? false
        let panelFrame = panelFrameProvider()
        let isOverPanel = panelFrame?.insetBy(dx: -12, dy: -12).contains(loc) ?? false
        let isOverBridge: Bool = {
            guard let et = expandedTrigger, let pf = panelFrame else { return false }
            let minX = min(et.minX, pf.minX)
            let maxX = max(et.maxX, pf.maxX)
            let bridgeRect = CGRect(x: minX, y: pf.maxY, width: maxX - minX, height: max(0, et.minY - pf.maxY + 6))
            return bridgeRect.contains(loc)
        }()
        return isOverTrigger || isOverPanel || isOverBridge
    }

    private func handleMouseMoved(_ loc: CGPoint) {
        guard hoverEnabled, !isDragSuspendedProvider(), let triggerFrame = triggerFrameProvider() else {
            return
        }
        let expandedTrigger = triggerFrame.insetBy(dx: -5, dy: -4)
        let isOverTrigger = expandedTrigger.contains(loc)

        if !isPanelOpenProvider() {
            if isOverTrigger {
                if pendingOpenTask == nil {
                    pendingOpenTask = Task { @MainActor [weak self] in
                        guard let self else { return }
                        try? await Task.sleep(nanoseconds: UInt64(self.hoverOpenDelay * 1_000_000_000))
                        guard !Task.isCancelled else { return }
                        if !self.isPanelOpenProvider(),
                           !self.isDragSuspendedProvider(),
                           let tf = self.triggerFrameProvider(),
                           tf.insetBy(dx: -5, dy: -4).contains(NSEvent.mouseLocation) {
                            self.onOpenRequested(L10n.t("悬停", "Hover"), true)
                        }
                        self.pendingOpenTask = nil
                    }
                }
            } else {
                pendingOpenTask?.cancel()
                pendingOpenTask = nil
            }
        } else {
            // When opened via explicit click / pinned mode, never auto-close on cursor exit.
            let allowAutoClose = shouldAutoCloseOnExitProvider()
            guard allowAutoClose else {
                pendingCloseTask?.cancel()
                pendingCloseTask = nil
                return
            }

            let isInsideSafeZone = isLocationInSafeZone(loc)
            let cmdInBar = Self.isCommandInMenuBar(at: loc)

            if !Self.shouldScheduleHoverAutoClose(
                isAutoCloseAllowed: allowAutoClose,
                isInsideSafeZone: isInsideSafeZone,
                isDragSuspended: isDragSuspendedProvider(),
                isCommandInMenuBar: cmdInBar
            ) {
                pendingCloseTask?.cancel()
                pendingCloseTask = nil
            } else if pendingCloseTask == nil {
                pendingCloseTask = Task { @MainActor [weak self] in
                    guard let self else { return }
                    try? await Task.sleep(nanoseconds: UInt64(self.hoverCloseDelay * 1_000_000_000))
                    guard !Task.isCancelled else { return }
                    let curLoc = NSEvent.mouseLocation
                    let stillShouldClose = self.isPanelOpenProvider() && Self.shouldScheduleHoverAutoClose(
                        isAutoCloseAllowed: self.shouldAutoCloseOnExitProvider(),
                        isInsideSafeZone: self.isLocationInSafeZone(curLoc),
                        isDragSuspended: self.isDragSuspendedProvider(),
                        isCommandInMenuBar: Self.isCommandInMenuBar(at: curLoc)
                    )
                    if stillShouldClose {
                        self.onCloseRequested(L10n.t("移出", "Exit"))
                    }
                    self.pendingCloseTask = nil
                }
            }
        }
    }

    private func handleScroll(deltaY: CGFloat, location: CGPoint) {
        guard scrollGestureEnabled, !isDragSuspendedProvider(), abs(deltaY) > 2.5 else { return }
        guard MenuBarGeometry.isInLiveAppKitMenuBarBand(location, extraBottomMargin: 0) else { return }

        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastScrollTriggerTime > 0.35 else { return }

        if deltaY < -2.5 && !isPanelOpenProvider() {
            lastScrollTriggerTime = now
            onOpenRequested(L10n.t("菜单栏手势", "Scroll gesture"), false)
        } else if deltaY > 2.5 && isPanelOpenProvider() {
            lastScrollTriggerTime = now
            onCloseRequested(L10n.t("菜单栏手势", "Scroll gesture"))
        }
    }
}
