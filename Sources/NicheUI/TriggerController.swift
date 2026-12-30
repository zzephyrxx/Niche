import AppKit
import Foundation
import NicheCore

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
    private let isDragSuspendedProvider: () -> Bool
    private let onOpenRequested: (String) -> Void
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
        isDragSuspendedProvider: @escaping () -> Bool,
        onOpenRequested: @escaping (String) -> Void,
        onCloseRequested: @escaping (String) -> Void
    ) {
        self.triggerFrameProvider = triggerFrameProvider
        self.panelFrameProvider = panelFrameProvider
        self.isPanelOpenProvider = isPanelOpenProvider
        self.isDragSuspendedProvider = isDragSuspendedProvider
        self.onOpenRequested = onOpenRequested
        self.onCloseRequested = onCloseRequested
    }

    public func start() {
        stop()
        mouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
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
        pendingOpenTask?.cancel()
        pendingCloseTask?.cancel()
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
                        if !self.isDragSuspendedProvider(),
                           let tf = self.triggerFrameProvider(),
                           tf.insetBy(dx: -5, dy: -4).contains(NSEvent.mouseLocation) {
                            self.onOpenRequested(L10n.t("悬停", "Hover"))
                        }
                        self.pendingOpenTask = nil
                    }
                }
            } else {
                pendingOpenTask?.cancel()
                pendingOpenTask = nil
            }
        } else {
            let isOverPanel = panelFrameProvider()?.insetBy(dx: -12, dy: -12).contains(loc) ?? false
            let bridgeRect: CGRect = {
                guard let pf = panelFrameProvider() else { return expandedTrigger }
                let minX = min(expandedTrigger.minX, pf.minX)
                let maxX = max(expandedTrigger.maxX, pf.maxX)
                return CGRect(x: minX, y: pf.maxY, width: maxX - minX, height: max(0, expandedTrigger.minY - pf.maxY + 6))
            }()
            let isInsideSafeZone = isOverTrigger || isOverPanel || bridgeRect.contains(loc)

            if isInsideSafeZone {
                pendingCloseTask?.cancel()
                pendingCloseTask = nil
            } else if pendingCloseTask == nil {
                pendingCloseTask = Task { @MainActor [weak self] in
                    guard let self else { return }
                    try? await Task.sleep(nanoseconds: UInt64(self.hoverCloseDelay * 1_000_000_000))
                    guard !Task.isCancelled else { return }
                    if !self.isDragSuspendedProvider() {
                        self.onCloseRequested(L10n.t("移出", "Exit"))
                    }
                    self.pendingCloseTask = nil
                }
            }
        }
    }

    private func handleScroll(deltaY: CGFloat, location: CGPoint) {
        guard scrollGestureEnabled, !isDragSuspendedProvider(), abs(deltaY) > 2.5 else { return }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(location) }) ?? NSScreen.main else { return }
        guard location.y >= screen.visibleFrame.maxY else { return }

        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastScrollTriggerTime > 0.35 else { return }

        if deltaY < -2.5 && !isPanelOpenProvider() {
            lastScrollTriggerTime = now
            onOpenRequested(L10n.t("菜单栏手势", "Scroll gesture"))
        } else if deltaY > 2.5 && isPanelOpenProvider() {
            lastScrollTriggerTime = now
            onCloseRequested(L10n.t("菜单栏手势", "Scroll gesture"))
        }
    }
}
