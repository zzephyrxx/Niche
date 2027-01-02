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
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) {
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
        guard let src = InvisibleClickPointer.makeZeroSuppressionSource() ?? CGEventSource(stateID: .hidSystemState) else {
            return false
        }

        // Temporarily hide cursor & decouple physical trackpad micro-motion during the ~220ms
        // synthetic Cmd+Drag so accidental user movement cannot cancel macOS's menu-bar swap!
        InvisibleClickPointer.hideCursorWithWatchdog()
        CGAssociateMouseAndMouseCursorPosition(0)
        defer {
            CGAssociateMouseAndMouseCursorPosition(1)
            InvisibleClickPointer.showCursorAfterOperation(restoring: originalCursor)
        }

        func tag(_ event: CGEvent?) {
            event?.setIntegerValueField(.eventSourceUserData, value: InvisibleClickPointer.clickTag)
        }

        // Emit explicit HID `flagsChanged` for Command (0x37) WITH `.maskCommand` so WindowServer
        // and MenuBarAgent reliably enter menu-bar rearrange mode across macOS 15–27.
        let cmdFlagsDown = CGEvent(keyboardEventSource: src, virtualKey: 0x37, keyDown: true)
        cmdFlagsDown?.type = .flagsChanged
        cmdFlagsDown?.flags = .maskCommand
        let cmdFlagsUp = CGEvent(keyboardEventSource: src, virtualKey: 0x37, keyDown: false)
        cmdFlagsUp?.type = .flagsChanged
        cmdFlagsUp?.flags = []

        let moveStart = CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: start, mouseButton: .left)
        moveStart?.flags = .maskCommand
        let mouseDown = CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: start, mouseButton: .left)
        mouseDown?.flags = .maskCommand
        mouseDown?.setIntegerValueField(.mouseEventButtonNumber, value: 0)
        mouseDown?.setIntegerValueField(.mouseEventClickState, value: 1)
        tag(cmdFlagsDown); tag(cmdFlagsUp); tag(moveStart); tag(mouseDown)

        // 1. Warp to icon center, announce Command held, and let MenuBarAgent register hover + grab.
        CGWarpMouseCursorPosition(start)
        cmdFlagsDown?.post(tap: .cghidEventTap)
        usleep(12_000)
        moveStart?.post(tap: .cghidEventTap)
        usleep(20_000)
        mouseDown?.post(tap: .cghidEventTap)
        usleep(55_000)

        // 2. Smooth 10-step ease-in-out glide (~110ms) with CGWarp + leftMouseDragged so MenuBarAgent
        // tracks every intermediate position across neighbor swap thresholds reliably.
        let steps = 10
        for step in 1...steps {
            let linear = CGFloat(step) / CGFloat(steps)
            let eased = linear * linear * (3.0 - 2.0 * linear)
            let pt = CGPoint(x: start.x + (end.x - start.x) * eased, y: start.y)
            CGWarpMouseCursorPosition(pt)
            let drag = CGEvent(mouseEventSource: src, mouseType: .leftMouseDragged, mouseCursorPosition: pt, mouseButton: .left)
            drag?.flags = .maskCommand
            drag?.setIntegerValueField(.mouseEventButtonNumber, value: 0)
            tag(drag)
            drag?.post(tap: .cghidEventTap)
            usleep(11_000)
        }

        // 3. Brief settle at destination so macOS commits the new slot before mouseUp.
        usleep(28_000)
        let mouseUp = CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: end, mouseButton: .left)
        mouseUp?.flags = .maskCommand
        mouseUp?.setIntegerValueField(.mouseEventButtonNumber, value: 0)
        mouseUp?.setIntegerValueField(.mouseEventClickState, value: 1)
        tag(mouseUp)
        mouseUp?.post(tap: .cghidEventTap)
        usleep(24_000)
        cmdFlagsUp?.post(tap: .cghidEventTap)
        usleep(12_000)
        return true
    }
}

/// Watches user's native `⌘ + Drag` gestures starting in the macOS top menu bar using a passive,
/// strictly non-blocking `.listenOnly` `CGEventTap` (falling back to `NSEvent.addGlobalMonitorForEvents`).
///
/// Design invariants:
/// - **Zero blocking in `CGEventTapCallBack`**: never performs AX IPC or full scans synchronously in
///   the tap callback, preventing `tapDisabledByTimeout` and keeping native macOS horizontal icon
///   reordering 100% unobstructed.
/// - **Intentional downward / proximity auto-open**: only pops open Niche when the user drags downward
///   out of the menu bar or directly onto Niche's trigger icon — pure horizontal reordering on the top
///   bar never opens Niche or steals drops.
/// - **Strict non-overlapping drop bounds**: panel drop zone never bleeds upward into the menu bar,
///   eliminating accidental icon tucking ("disappearing icon") during normal bar reordering.
@MainActor
public final class MenuBarDragCoordinator {
    public var isEnabled: Bool = true

    private let isSyntheticDragActive: () -> Bool
    private let cachedItemAtAXPoint: (CGPoint) -> MenuBarItem?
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
    private var pendingDownAXPoint: CGPoint?
    private var pendingDownHadCmd: Bool = false
    private var pendingProbeGeneration: UInt64 = 0
    private var activeDraggedItem: MenuBarItem?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var fallbackMonitor: Any?
    private var upgradeTimer: Timer?

    public var isUsingEventTap: Bool { eventTap != nil }

    public init(
        isSyntheticDragActive: @escaping () -> Bool,
        cachedItemAtAXPoint: ((CGPoint) -> MenuBarItem?)? = nil,
        itemAtAXPoint: @escaping (CGPoint) -> MenuBarItem?,
        triggerFrameAppKit: @escaping () -> CGRect?,
        panelFrameAppKit: @escaping () -> CGRect?,
        dividerXProvider: @escaping () -> CGFloat?
    ) {
        self.isSyntheticDragActive = isSyntheticDragActive
        self.cachedItemAtAXPoint = cachedItemAtAXPoint ?? itemAtAXPoint
        self.itemAtAXPoint = itemAtAXPoint
        self.triggerFrameAppKit = triggerFrameAppKit
        self.panelFrameAppKit = panelFrameAppKit
        self.dividerXProvider = dividerXProvider
    }

    /// Pure decision helper: determines whether a `⌘ + Drag` starting at `downAppKit` and currently
    /// at `currentAppKit` signals intent to tuck into Niche (dragging downward out of the menu bar
    /// OR dragging directly onto Niche's trigger icon) versus horizontal menu bar reordering.
    public static func shouldAutoOpenForTopBarDrag(
        downAppKit: CGPoint,
        currentAppKit: CGPoint,
        triggerFrame: CGRect?,
        screens: [(frame: CGRect, visibleFrame: CGRect)]
    ) -> Bool {
        let dx = abs(currentAppKit.x - downAppKit.x)
        let dyDown = downAppKit.y - currentAppKit.y
        if hypot(dx, dyDown) < 4.0 {
            return false
        }
        // 1. Directly dragged onto Niche's own menu bar icon (tight bounds)
        if let trigger = triggerFrame, !trigger.isEmpty, trigger.insetBy(dx: -2, dy: -2).contains(currentAppKit) {
            return true
        }
        // 2. Dragged below the top menu bar strip into desktop space
        if !MenuBarGeometry.isInAppKitMenuBarBand(point: currentAppKit, screens: screens, extraBottomMargin: 2) {
            return dyDown >= 6.0
        }
        // 3. Clearly moving downward toward Niche (>= 12pt downward drop with downward dominance)
        return dyDown >= 12.0 && dyDown >= dx * 0.75
    }

    /// Pure drop-zone validator preventing top-bar horizontal reordering from ever being swallowed
    /// by Niche's panel drop tolerance or oversized trigger padding.
    public static func shouldTuckOnDrop(
        at appKitLoc: CGPoint,
        triggerFrame: CGRect?,
        panelFrame: CGRect?,
        screens: [(frame: CGRect, visibleFrame: CGRect)]
    ) -> Bool {
        let inMenuBar = MenuBarGeometry.isInAppKitMenuBarBand(point: appKitLoc, screens: screens, extraBottomMargin: 0)
        // Inside the menu bar band, ONLY an explicit drop squarely on Niche's own icon tucks the item.
        if inMenuBar {
            guard let trigger = triggerFrame, !trigger.isEmpty else { return false }
            return trigger.insetBy(dx: -2, dy: -2).contains(appKitLoc)
        }
        if let trigger = triggerFrame, !trigger.isEmpty, trigger.insetBy(dx: -4, dy: -4).contains(appKitLoc) {
            return true
        }
        guard let panel = panelFrame, !panel.isEmpty else { return false }
        // Expand horizontally and downward generously for forgiving drops, while NEVER bleeding upward into the menu bar.
        let topReach = min(panel.maxY + 14, (triggerFrame?.minY ?? panel.maxY + 14) - 2)
        let safeRect = CGRect(
            x: panel.minX - 18,
            y: panel.minY - 18,
            width: panel.width + 36,
            height: max(0, topReach - (panel.minY - 18))
        )
        return safeRect.contains(appKitLoc)
    }

    /// Automatically upgrades from the NSEvent fallback to a `.listenOnly` CGEventTap once Accessibility
    /// permission is granted at runtime (even before the user clicks Niche's panel).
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
            // Strictly non-blocking dispatch on main runloop so CGEventTap NEVER stalls or times out.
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

        // Graceful fallback when event tap is unavailable + gentle 3s upgrade watcher until Accessibility is granted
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
        let timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.eventTap != nil {
                    self.upgradeTimer?.invalidate()
                    self.upgradeTimer = nil
                    return
                }
                self.ensureEventTapUpgraded()
            }
        }
        timer.tolerance = 1.0
        upgradeTimer = timer
    }

    public func stop() {
        upgradeTimer?.invalidate()
        upgradeTimer = nil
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
        pendingProbeGeneration &+= 1
        pendingItem = nil
        pendingDownPoint = nil
        pendingDownAXPoint = nil
        pendingDownHadCmd = false
        activeDraggedItem = nil
    }

    private func appKitPoint(fromAX axPoint: CGPoint) -> CGPoint {
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? NSScreen.main?.frame.maxY ?? 900
        return CGPoint(x: axPoint.x, y: primaryMaxY - axPoint.y)
    }

    private func handleCGEvent(type: CGEventType, hasCmd: Bool, axLocation: CGPoint) {
        guard isEnabled, !isSyntheticDragActive() else {
            if !isEnabled && (activeDraggedItem != nil || pendingItem != nil) {
                let wasDragging = activeDraggedItem != nil
                resetDragState()
                if wasDragging {
                    onTopBarDragCancelled?()
                }
            }
            return
        }
        let appKitLoc = appKitPoint(fromAX: axLocation)
        let screenFrames = NSScreen.screens.map { ($0.frame, $0.visibleFrame) }

        switch type {
        case .leftMouseDown:
            resetDragState()
            guard MenuBarGeometry.isInAppKitMenuBarBand(point: appKitLoc, screens: screenFrames, extraBottomMargin: 6) else {
                return
            }

            // Ignore presses directly on Niche's own icon
            if let trig = triggerFrameAppKit(), trig.insetBy(dx: -3, dy: -3).contains(appKitLoc) {
                return
            }

            pendingDownPoint = appKitLoc
            pendingDownAXPoint = axLocation
            pendingDownHadCmd = hasCmd
            // Strictly 0ms cache lookup inside mouseDown — NEVER block CGEventTap!
            if hasCmd {
                pendingItem = cachedItemAtAXPoint(axLocation)
                if pendingItem == nil {
                    let gen = pendingProbeGeneration
                    // Resolve live AX hit-test asynchronously on the next main-queue turn (off the event tap stack)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.pendingProbeGeneration == gen, self.pendingItem == nil, self.activeDraggedItem == nil else {
                            return
                        }
                        self.pendingItem = self.itemAtAXPoint(axLocation)
                    }
                }
            }

        case .leftMouseDragged:
            if let active = activeDraggedItem {
                onTopBarDragMoved?(active, appKitLoc)
                return
            }
            guard let downPt = pendingDownPoint, let downAX = pendingDownAXPoint else { return }
            let cmdActive = pendingDownHadCmd || hasCmd
            guard cmdActive else { return }

            // Only open Niche when dragging downward out of the bar or directly onto Niche's trigger icon —
            // pure horizontal dragging inside the menu bar never pops open Niche or stalls macOS reordering!
            guard Self.shouldAutoOpenForTopBarDrag(
                downAppKit: downPt,
                currentAppKit: appKitLoc,
                triggerFrame: triggerFrameAppKit(),
                screens: screenFrames
            ) else {
                return
            }

            if let grabbed = pendingItem {
                activeDraggedItem = grabbed
                pendingItem = nil
                let capturedLoc = appKitLoc
                // Dispatch panel open onto next turn so CGEventTap returns immediately!
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.activeDraggedItem?.id == grabbed.id else { return }
                    self.onTopBarDragBegan?(grabbed)
                    self.onTopBarDragMoved?(grabbed, capturedLoc)
                }
            } else {
                // Async live probe on miss (still off the synchronous CGEventTap stack)
                let gen = pendingProbeGeneration
                let capturedLoc = appKitLoc
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.pendingProbeGeneration == gen, self.activeDraggedItem == nil else { return }
                    guard let grabbed = self.pendingItem ?? self.itemAtAXPoint(downAX) ?? self.itemAtAXPoint(axLocation) else {
                        return
                    }
                    self.activeDraggedItem = grabbed
                    self.pendingItem = nil
                    self.onTopBarDragBegan?(grabbed)
                    self.onTopBarDragMoved?(grabbed, capturedLoc)
                }
            }

        case .leftMouseUp:
            guard let grabbed = activeDraggedItem else {
                resetDragState()
                return
            }
            resetDragState()

            let shouldTuck = Self.shouldTuckOnDrop(
                at: appKitLoc,
                triggerFrame: triggerFrameAppKit(),
                panelFrame: panelFrameAppKit(),
                screens: screenFrames
            )
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if shouldTuck {
                    self.onTopBarDroppedIntoAlcove?(grabbed, appKitLoc)
                } else {
                    self.onTopBarDragCancelled?()
                }
            }

        default:
            break
        }
    }
}
