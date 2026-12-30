import AppKit
import CoreGraphics
import Foundation

/// Invisible, zero-stutter synthetic click pointer modeled after Thaw 3's
/// `MouseHelpers.swift` + `ClickPointer.swift`.
///
/// Only invoked as Tier 4 when zero-cursor AX tiers (`AXMenu` mirror, `AXPress`, `AXShowMenu`)
/// are unavailable or bypassed (e.g. custom right-click menus, `⌥`/`⇧`-modified clicks, or apps
/// whose custom view ignores `AXPress`):
/// 1. Ref-counted `CGDisplayHideCursor` with an automatic 1.0 s Watchdog safety net so the
///    cursor can NEVER remain hidden if anything aborts unexpectedly.
/// 2. Dedicated `CGEventSource(stateID: .privateState)` with `localEventsSuppressionInterval = 0`
///    and all local event types permitted — eliminates macOS's default ~250 ms post-synthesis stutter.
/// 3. Pre-click `CGWarpMouseCursorPosition(target)` + 9 ms Window Server settle so the click lands
///    on the exact icon rather than a stale coordinate.
/// 4. Posts `mouseDown` + **double `mouseUp`** (`clickMouseUpCount = 2`) so apps that swallow the
///    first mouse-up never leave a status button stuck pressed.
/// 5. Posts a clean `mouseMoved(original)` + `CGWarpMouseCursorPosition(original)` on exit so
///    top-bar hover tooltips receive `mouseExited` and never linger on screen.
enum InvisibleClickPointer {
    static let clickTag: Int64 = 0x4E49434845

    /// Sanitizes user click modifiers: preserves `.option` (`⌥`) and `.shift` (`⇧`) for apps
    /// with hidden alternate menus, while explicitly stripping `.command` (`⌘`) to prevent
    /// accidental macOS menu bar icon dragging.
    static func sanitizedCGFlags(from modifiers: NSEvent.ModifierFlags) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        return flags
    }

    /// Creates a configured `.privateState` event source with zero local-event suppression.
    static func makeZeroSuppressionSource() -> CGEventSource? {
        guard let source = CGEventSource(stateID: .privateState) else { return nil }
        source.localEventsSuppressionInterval = 0
        source.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitLocalKeyboardEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateSuppressionInterval
        )
        source.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitLocalKeyboardEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateRemoteMouseDrag
        )
        return source
    }

    static func hideCursorWithWatchdog() {
        CursorVisibilityGuard.shared.hide()
    }

    static func showCursorAfterOperation(restoring original: CGPoint?) {
        let source = makeZeroSuppressionSource()
        if let original {
            CGWarpMouseCursorPosition(original)
            if let moved = CGEvent(
                mouseEventSource: source,
                mouseType: .mouseMoved,
                mouseCursorPosition: original,
                mouseButton: .left
            ) {
                moved.flags = []
                moved.setIntegerValueField(.eventSourceUserData, value: clickTag)
                moved.post(tap: .cghidEventTap)
            }
        }
        CursorVisibilityGuard.shared.show()
    }

    /// Builds tagged mouse-down and mouse-up events at `point` with sanitized modifier flags.
    static func mouseEvents(
        at point: CGPoint,
        rightClick: Bool,
        modifiers: NSEvent.ModifierFlags = []
    ) -> (down: CGEvent, up: CGEvent, upFollowup: CGEvent)? {
        guard let source = makeZeroSuppressionSource() else { return nil }
        let button: CGMouseButton = rightClick ? .right : .left
        let downType: CGEventType = rightClick ? .rightMouseDown : .leftMouseDown
        let upType: CGEventType = rightClick ? .rightMouseUp : .leftMouseUp
        guard let down = CGEvent(mouseEventSource: source, mouseType: downType, mouseCursorPosition: point, mouseButton: button),
              let up = CGEvent(mouseEventSource: source, mouseType: upType, mouseCursorPosition: point, mouseButton: button),
              let up2 = CGEvent(mouseEventSource: source, mouseType: upType, mouseCursorPosition: point, mouseButton: button) else {
            return nil
        }
        let flags = sanitizedCGFlags(from: modifiers)
        for event in [down, up, up2] {
            event.flags = flags
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button.rawValue))
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.eventSourceUserData, value: clickTag)
        }
        return (down, up, up2)
    }

    // MARK: - Ref-Counted Cursor Visibility Guard + Background Cursor Permission + 1s Watchdog

    private final class CursorVisibilityGuard: @unchecked Sendable {
        static let shared = CursorVisibilityGuard()

        private let lock = NSLock()
        private var hideDepth = 0
        private var watchdogGeneration: UInt64 = 0
        private var watchdog: DispatchWorkItem?
        private var configuredBackgroundCursor = false

        /// Enables `CGDisplayHideCursor` for background `LSUIElement` / `.nonactivatingPanel` apps
        /// (without this CoreGraphics connection property, WindowServer silently ignores `CGDisplayHideCursor`
        /// whenever Niche is not the frontmost active application!).
        private func enableBackgroundCursorControlIfNeeded() {
            guard !configuredBackgroundCursor else { return }
            configuredBackgroundCursor = true
            typealias MainConnFn = @convention(c) () -> UInt32
            typealias SetPropFn = @convention(c) (UInt32, UInt32, CFString, CFTypeRef) -> Int32
            guard let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY),
                  let mainSym = dlsym(handle, "CGSMainConnectionID"),
                  let setSym = dlsym(handle, "CGSSetConnectionProperty") else {
                return
            }
            let mainConn = unsafeBitCast(mainSym, to: MainConnFn.self)()
            let setProp = unsafeBitCast(setSym, to: SetPropFn.self)
            _ = setProp(mainConn, mainConn, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        }

        func hide() {
            lock.lock()
            defer { lock.unlock() }
            enableBackgroundCursorControlIfNeeded()
            hideDepth += 1
            watchdogGeneration &+= 1
            let gen = watchdogGeneration
            if hideDepth == 1 {
                CGDisplayHideCursor(CGMainDisplayID())
            }
            watchdog?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.forceRestoreAll(generation: gen)
            }
            watchdog = item
            DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + 1.0, execute: item)
        }

        func show() {
            lock.lock()
            defer { lock.unlock() }
            guard hideDepth > 0 else { return }
            hideDepth -= 1
            if hideDepth == 0 {
                watchdogGeneration &+= 1
                watchdog?.cancel()
                watchdog = nil
                CGDisplayShowCursor(CGMainDisplayID())
            }
        }

        private func forceRestoreAll(generation: UInt64) {
            lock.lock()
            defer { lock.unlock() }
            guard generation == watchdogGeneration, hideDepth > 0 else { return }
            hideDepth = 0
            watchdog = nil
            CGDisplayShowCursor(CGMainDisplayID())
        }
    }

    /// Performs a fully invisible, stutter-free synthetic click at `point` (Quartz/AX coordinates)
    /// and restores the cursor + dismisses any lingering top-bar hover tooltip immediately.
    @discardableResult
    static func postClick(
        at point: CGPoint,
        rightClick: Bool,
        modifiers: NSEvent.ModifierFlags = []
    ) -> Bool {
        guard let (down, up, up2) = mouseEvents(at: point, rightClick: rightClick, modifiers: modifiers) else {
            return false
        }
        let original = CGEvent(source: nil)?.location
        let source = makeZeroSuppressionSource()

        CursorVisibilityGuard.shared.hide()
        defer {
            if let original {
                // Warp back and emit a clean mouseMoved at the original location so the top-bar
                // status button receives `mouseExited` and never leaves a stale hover tooltip behind.
                CGWarpMouseCursorPosition(original)
                if let moved = CGEvent(
                    mouseEventSource: source,
                    mouseType: .mouseMoved,
                    mouseCursorPosition: original,
                    mouseButton: .left
                ) {
                    moved.flags = []
                    moved.setIntegerValueField(.eventSourceUserData, value: clickTag)
                    moved.post(tap: .cghidEventTap)
                }
            }
            CursorVisibilityGuard.shared.show()
        }

        // 1. Warp cursor invisibly to target & settle briefly so WindowServer routes hit-testing accurately.
        CGWarpMouseCursorPosition(point)
        usleep(9_000)

        // 2. Post mouseDown + double mouseUp (Thaw 3 pattern prevents stuck pressed states).
        down.timestamp = DispatchTime.now().uptimeNanoseconds
        down.post(tap: .cghidEventTap)
        usleep(5_000)

        up.timestamp = DispatchTime.now().uptimeNanoseconds
        up.post(tap: .cghidEventTap)
        usleep(2_000)

        up2.timestamp = DispatchTime.now().uptimeNanoseconds
        up2.post(tap: .cghidEventTap)
        usleep(4_000)
        return true
    }
}
