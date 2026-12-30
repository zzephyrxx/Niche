import AppKit
import ApplicationServices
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

/// Watches user's native `⌘ + Drag` gestures starting in the macOS top menu bar using a passive
/// `.listenOnly` `CGEventTap` (falling back to `NSEvent.addGlobalMonitorForEvents`) so even during
/// macOS's modal menu-bar rearrange loop, Niche automatically pops open its alcove drop zone the
/// instant the user drags a menu bar icon — letting them drop straight into Niche to tuck & hide it!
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

    private var pendingItem: MenuBarItem?
    private var pendingDownPoint: CGPoint?
    private var pendingDownHadCmd: Bool = false
    private var activeDraggedItem: MenuBarItem?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var fallbackMonitor: Any?

    public var isUsingEventTap: Bool { eventTap != nil }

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

    /// Automatically upgrades from the NSEvent fallback to a `.listenOnly` CGEventTap once Accessibility
    /// permission is granted at runtime (e.g., right after the user authorizes Niche without restarting).
    public func ensureEventTapUpgraded() {
        guard eventTap == nil, AXIsProcessTrusted() else { return }
        start()
    }

    public func start() {
        stop()

        let mask = (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseDragged.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let coord = Unmanaged<MenuBarDragCoordinator>.fromOpaque(userInfo).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                MainActor.assumeIsolated {
                    if let tap = coord.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                }
                return Unmanaged.passUnretained(event)
            }
            if event.getIntegerValueField(.eventSourceUserData) == StatusItemClick.clickTag {
                return Unmanaged.passUnretained(event)
            }
            let hasCmd = event.flags.contains(.maskCommand)
            let cgLoc = event.location
            // Callback runs on CFRunLoopGetMain() -> synchronous assumeIsolated preserves exact event ordering!
            MainActor.assumeIsolated {
                coord.handleCGEvent(type: type, hasCmd: hasCmd, axLocation: cgLoc)
            }
            return Unmanaged.passUnretained(event)
        }

        if let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: callback,
            userInfo: selfPtr
        ) {
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            self.eventTap = tap
            self.runLoopSource = source
            return
        }

        // Graceful fallback when event tap is unavailable
        fallbackMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            let cgType: CGEventType
            switch event.type {
            case .leftMouseDown: cgType = .leftMouseDown
            case .leftMouseDragged: cgType = .leftMouseDragged
            case .leftMouseUp: cgType = .leftMouseUp
            default: return
            }
            let hasCmd = event.modifierFlags.contains(.command)
            let appKitLoc = NSEvent.mouseLocation
            Task { @MainActor in
                let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? NSScreen.main?.frame.maxY ?? 900
                let axLoc = CGPoint(x: appKitLoc.x, y: primaryMaxY - appKitLoc.y)
                self?.handleCGEvent(type: cgType, hasCmd: hasCmd, axLocation: axLoc)
            }
        }
    }

    public func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        if let fallbackMonitor {
            NSEvent.removeMonitor(fallbackMonitor)
            self.fallbackMonitor = nil
        }
        resetDragState()
    }

    private func resetDragState() {
        pendingItem = nil
        pendingDownPoint = nil
        pendingDownHadCmd = false
        activeDraggedItem = nil
    }

    private func appKitPoint(fromAX axPoint: CGPoint) -> CGPoint {
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? NSScreen.main?.frame.maxY ?? 900
        return CGPoint(x: axPoint.x, y: primaryMaxY - axPoint.y)
    }

    private func handleCGEvent(type: CGEventType, hasCmd: Bool, axLocation: CGPoint) {
        guard !isSyntheticDragActive() else { return }
        let appKitLoc = appKitPoint(fromAX: axLocation)

        switch type {
        case .leftMouseDown:
            resetDragState()
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(appKitLoc) }) ?? NSScreen.main else {
                return
            }
            guard appKitLoc.y >= screen.visibleFrame.maxY - 3 else { return }

            // Ignore presses directly on Niche's own icon
            if let trig = triggerFrameAppKit(), trig.insetBy(dx: -3, dy: -3).contains(appKitLoc) {
                return
            }

            pendingDownPoint = appKitLoc
            pendingDownHadCmd = hasCmd
            if let grabbed = itemAtAXPoint(axLocation) {
                pendingItem = grabbed
            }

        case .leftMouseDragged:
            if let active = activeDraggedItem {
                onTopBarDragMoved?(active, appKitLoc)
                return
            }
            guard let downPt = pendingDownPoint else { return }
            let cmdActive = pendingDownHadCmd || hasCmd
            guard cmdActive else { return }

            let dist = hypot(appKitLoc.x - downPt.x, appKitLoc.y - downPt.y)
            guard dist >= 4.0 else { return }

            // Retry hit-test around original mouseDown point if initial lookup missed by a couple pixels
            var candidate = pendingItem
            if candidate == nil {
                let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? NSScreen.main?.frame.maxY ?? 900
                let downAX = CGPoint(x: downPt.x, y: primaryMaxY - downPt.y)
                candidate = itemAtAXPoint(downAX)
            }
            guard let grabbed = candidate else { return }

            activeDraggedItem = grabbed
            pendingItem = nil
            onTopBarDragBegan?(grabbed)
            onTopBarDragMoved?(grabbed, appKitLoc)

        case .leftMouseUp:
            guard let grabbed = activeDraggedItem else {
                resetDragState()
                return
            }
            resetDragState()

            let onTrigger = triggerFrameAppKit()?.insetBy(dx: -14, dy: -10).contains(appKitLoc) ?? false
            let inPanel = panelFrameAppKit()?.insetBy(dx: -24, dy: -24).contains(appKitLoc) ?? false

            if onTrigger || inPanel {
                onTopBarDroppedIntoAlcove?(grabbed, appKitLoc)
            } else {
                onTopBarDragCancelled?()
            }

        default:
            break
        }
    }
}
