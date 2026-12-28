import AppKit
import CoreGraphics
import Foundation
import NicheCore

/// Executes compact, off-main-thread macOS 27-compatible `Cmd+Drag` (virtual key `0x37` +
/// minimal 5-step drag + instant `CGWarpMouseCursorPosition` restore) so UI animations never freeze
/// and cursor transfer feels as unobtrusive as macOS permits.
@MainActor
public final class CmdDragMover {
    private var isPerformingSyntheticDrag = false
    private let workerQueue = DispatchQueue(label: "dev.niche.cmd-drag-worker", qos: .userInteractive)

    public init() {}

    public var isSyntheticDragActive: Bool { isPerformingSyntheticDrag }

    /// Asynchronous non-blocking move of a top-bar status item. Never freezes the main UI thread.
    public func moveStatusItemAsync(
        from sourceFrameAX: CGRect,
        to targetPointAX: CGPoint,
        completion: (@MainActor (Bool) -> Void)? = nil
    ) {
        guard sourceFrameAX.width > 0 else {
            completion?(false)
            return
        }
        let start = CGPoint(x: sourceFrameAX.midX, y: sourceFrameAX.midY)
        let end = CGPoint(x: targetPointAX.x, y: sourceFrameAX.midY)
        let originalCursor = CGEvent(source: nil)?.location

        isPerformingSyntheticDrag = true
        workerQueue.async { [weak self] in
            let ok = Self.executeOnBackgroundQueue(start: start, end: end, originalCursor: originalCursor)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                self?.isPerformingSyntheticDrag = false
                completion?(ok)
            }
        }
    }

    nonisolated private static func executeOnBackgroundQueue(
        start: CGPoint,
        end: CGPoint,
        originalCursor: CGPoint?
    ) -> Bool {
        guard let src = CGEventSource(stateID: .hidSystemState) else { return false }

        let cmdKeyDown = CGEvent(keyboardEventSource: src, virtualKey: 0x37, keyDown: true)
        let cmdKeyUp = CGEvent(keyboardEventSource: src, virtualKey: 0x37, keyDown: false)
        let moveStart = CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: start, mouseButton: .left)
        let mouseDown = CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: start, mouseButton: .left)
        mouseDown?.flags = .maskCommand

        cmdKeyDown?.post(tap: .cghidEventTap)
        moveStart?.post(tap: .cghidEventTap)
        usleep(22_000)
        mouseDown?.post(tap: .cghidEventTap)
        usleep(50_000)

        // Compact 5-step ease-out path (~75ms total drag) — fastest reliable timing verified on macOS 27.3.1
        let fractions: [CGFloat] = [0.12, 0.35, 0.65, 0.88, 1.0]
        for t in fractions {
            let pt = CGPoint(x: start.x + (end.x - start.x) * t, y: start.y)
            let drag = CGEvent(mouseEventSource: src, mouseType: .leftMouseDragged, mouseCursorPosition: pt, mouseButton: .left)
            drag?.flags = .maskCommand
            drag?.post(tap: .cghidEventTap)
            usleep(14_000)
        }

        let mouseUp = CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: end, mouseButton: .left)
        mouseUp?.flags = .maskCommand
        mouseUp?.post(tap: .cghidEventTap)
        usleep(28_000)
        cmdKeyUp?.post(tap: .cghidEventTap)

        // Snap cursor instantaneously back to where the user left it (no extra sleep)
        if let orig = originalCursor {
            CGWarpMouseCursorPosition(orig)
        }
        return true
    }
}

/// Watches user's native `⌘ + Drag` gestures starting in the macOS top menu bar so dragging
/// any menu bar icon onto Niche's icon, into the automatically opened alcove, or left of Niche seamlessly tucks it away.
@MainActor
public final class MenuBarDragCoordinator {
    private let isSyntheticDragActive: () -> Bool
    private let itemAtAXPoint: (CGPoint) -> MenuBarItem?
    private let triggerFrameAppKit: () -> CGRect?
    private let panelFrameAppKit: () -> CGRect?
    private let dividerXProvider: () -> CGFloat?

    public var onTopBarDragBegan: ((MenuBarItem) -> Void)?
    public var onTopBarDragMoved: ((MenuBarItem, CGPoint) -> Void)?
    public var onTopBarDroppedIntoAlcove: ((MenuBarItem, CGPoint) -> Void)?
    public var onTopBarDroppedLeftOfNiche: ((MenuBarItem) -> Void)?
    public var onTopBarDragCancelled: (() -> Void)?

    private var activeDraggedItem: MenuBarItem?
    private var monitor: Any?

    public init(
        isSyntheticDragActive: @escaping () -> Bool,
        itemAtAXPoint: @escaping (CGPoint) -> MenuBarItem?,
        triggerFrameAppKit: @escaping () -> CGRect?,
        panelFrameAppKit: @escaping () -> CGRect?,
        dividerXProvider: @escaping () -> CGFloat?
    ) {
        self.isSyntheticDragActive = isSyntheticDragActive
        self.itemAtAXPoint = itemAtAXPoint
        self.triggerFrameAppKit = triggerFrameAppKit
        self.panelFrameAppKit = panelFrameAppKit
        self.dividerXProvider = dividerXProvider
    }

    public func start() {
        stop()
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            let type = event.type
            let hasCmd = event.modifierFlags.contains(.command)
            let appKitLoc = NSEvent.mouseLocation
            Task { @MainActor in
                self?.handleEvent(type: type, hasCmd: hasCmd, appKitLocation: appKitLoc)
            }
        }
    }

    public func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        activeDraggedItem = nil
    }

    private func handleEvent(type: NSEvent.EventType, hasCmd: Bool, appKitLocation: CGPoint) {
        guard !isSyntheticDragActive() else { return }

        switch type {
        case .leftMouseDown:
            guard hasCmd else { return }
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(appKitLocation) }) ?? NSScreen.main else {
                return
            }
            guard appKitLocation.y >= screen.visibleFrame.maxY else { return }

            let axPoint = CGPoint(x: appKitLocation.x, y: screen.frame.maxY - appKitLocation.y)
            if let grabbed = itemAtAXPoint(axPoint) {
                activeDraggedItem = grabbed
                onTopBarDragBegan?(grabbed)
            }

        case .leftMouseDragged:
            guard let grabbed = activeDraggedItem else { return }
            onTopBarDragMoved?(grabbed, appKitLocation)

        case .leftMouseUp:
            guard let grabbed = activeDraggedItem else { return }
            activeDraggedItem = nil

            let onTrigger = triggerFrameAppKit()?.insetBy(dx: -12, dy: -8).contains(appKitLocation) ?? false
            let inPanel = panelFrameAppKit()?.insetBy(dx: -8, dy: -8).contains(appKitLocation) ?? false

            if onTrigger || inPanel {
                onTopBarDroppedIntoAlcove?(grabbed, appKitLocation)
            } else if let dividerX = dividerXProvider(),
                      let screen = NSScreen.screens.first(where: { $0.frame.contains(appKitLocation) }) ?? NSScreen.main,
                      appKitLocation.y >= screen.visibleFrame.maxY - 24,
                      appKitLocation.x < dividerX {
                onTopBarDroppedLeftOfNiche?(grabbed)
            } else {
                onTopBarDragCancelled?()
            }

        default:
            break
        }
    }
}
