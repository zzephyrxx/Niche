import AppKit
import ApplicationServices
import NicheCore
@testable import NicheMenuBarEngine
@testable import NicheUI
import Testing

@Suite("Status item interaction")
struct InteractionTests {
    @Test("Mouse events carry a single matching press and release", arguments: [false, true])
    func eventPair(right: Bool) throws {
        let point = CGPoint(x: -180, y: 20)
        let (down, up) = try #require(StatusItemClick.mouseEvents(at: point, rightClick: right))
        #expect(down.type == (right ? .rightMouseDown : .leftMouseDown))
        #expect(up.type == (right ? .rightMouseUp : .leftMouseUp))
        for event in [down, up] {
            #expect(event.location == point)
            #expect(event.getIntegerValueField(.mouseEventButtonNumber) == (right ? 1 : 0))
            #expect(event.getIntegerValueField(.mouseEventClickState) == 1)
            #expect(event.getIntegerValueField(.eventSourceUserData) == StatusItemClick.clickTag)
            #expect(event.flags.isEmpty)
        }
    }

    @Test("Only a posted secondary click on a temporarily revealed item can rehide on mouse-up")
    func rehideTiming() {
        typealias Delivery = StatusItemClick.Delivery
        #expect(Delivery.mousePosted.canRehideImmediately(mode: .revealed, rightClick: true))
        #expect(!Delivery.mousePosted.canRehideImmediately(mode: .revealed, rightClick: false))
        #expect(!Delivery.mousePosted.canRehideImmediately(mode: .visible, rightClick: true))
        #expect(!Delivery.mousePosted.canRehideImmediately(mode: .hidden, rightClick: true))
        for delivery in [Delivery.accessibilitySent, .failed, .timedOut] {
            #expect(!delivery.canRehideImmediately(mode: .revealed, rightClick: true))
        }
    }

    @Test("Four-tier click routing prefers zero-cursor AX first and honors learned mouse / modifiers")
    func fallback() {
        let press = kAXPressAction as String
        let menu = kAXShowMenuAction as String
        let both = [menu, press]

        // Left-click defaults to zero-cursor AXPress even when visible/clickable
        #expect(StatusItemClick.route(rightClick: false, canClick: true, actions: both) == .accessibility(press))
        #expect(StatusItemClick.route(rightClick: false, canClick: true, actions: []) == .mouse)
        #expect(StatusItemClick.route(rightClick: false, canClick: false, actions: both) == .accessibility(press))
        #expect(StatusItemClick.route(rightClick: false, canClick: false, actions: [menu]) == .unavailable)

        // Right-click keeps menu-only items zero-cursor via AXShowMenu, while dual-action items use invisible mouse click
        #expect(StatusItemClick.route(rightClick: true, canClick: true, actions: [menu]) == .accessibility(menu))
        #expect(StatusItemClick.route(rightClick: true, canClick: true, actions: both) == .mouse)
        #expect(StatusItemClick.route(rightClick: true, canClick: false, actions: both) == .accessibility(menu))
        #expect(StatusItemClick.route(rightClick: true, canClick: false, actions: [press]) == .unavailable)

        // Learned mouse preference or Option/Shift modifiers route directly to invisible synthetic mouse click
        #expect(StatusItemClick.route(rightClick: false, canClick: true, actions: both, preferMouseClick: true) == .mouse)
        #expect(StatusItemClick.route(rightClick: false, canClick: true, actions: both, hasClickModifiers: true) == .mouse)
        #expect(StatusItemClick.route(rightClick: true, canClick: true, actions: [menu], hasClickModifiers: true) == .mouse)

        // Sanitized click modifiers preserve Option/Shift while ALWAYS stripping Command (prevents accidental bar drag)
        let sanitized = InvisibleClickPointer.sanitizedCGFlags(from: [.option, .shift, .command])
        #expect(sanitized.contains(.maskAlternate))
        #expect(sanitized.contains(.maskShift))
        #expect(!sanitized.contains(.maskCommand))
    }

    @Test("Standard attached menus serve both clicks while dual-action items keep right-click separate")
    func attachedMenuRouting() {
        let press = kAXPressAction as String
        let menu = kAXShowMenuAction as String
        #expect(StatusItemClick.acceptsAttachedMenu(rightClick: false, actions: [press, menu]))
        // Standard `NSStatusItem.menu = menu` exposes only AXPress (or only AXShowMenu) -> same menu on right-click!
        #expect(StatusItemClick.acceptsAttachedMenu(rightClick: true, actions: [menu]))
        #expect(StatusItemClick.acceptsAttachedMenu(rightClick: true, actions: [press]))
        #expect(StatusItemClick.acceptsAttachedMenu(rightClick: true, actions: []))
        // Dual-action item exposing BOTH AXPress and AXShowMenu may have distinct secondary context menu
        #expect(!StatusItemClick.acceptsAttachedMenu(rightClick: true, actions: [press, menu]))
    }

    @Test("Menu and popup use the same icon edge on vertically offset and left displays")
    func anchor() {
        let anchor = PopupAnchor(icon: CGRect(x: -800, y: 1230, width: 30, height: 30),
                                 visibleFrame: CGRect(x: -1280, y: 600, width: 1280, height: 720),
                                 primaryTop: 900)
        if #available(macOS 26.0, *) {
            #expect(anchor.menuPoint == CGPoint(x: -800, y: 1221))
        } else {
            #expect(anchor.menuPoint == CGPoint(x: -800, y: 1226))
        }
        #expect(anchor.popupOrigin(size: CGSize(width: 300, height: 200)) == CGPoint(x: -935, y: -326))
    }

    @Test("Popup stays in the work area including bottom and right edges")
    func edges() {
        let anchor = PopupAnchor(icon: CGRect(x: 970, y: 100, width: 20, height: 20),
                                 visibleFrame: CGRect(x: 0, y: 60, width: 1000, height: 810),
                                 primaryTop: 900)
        #expect(anchor.popupOrigin(size: CGSize(width: 300, height: 200)) == CGPoint(x: 694, y: 576))
        #expect(anchor.popupOrigin(size: CGSize(width: 1200, height: 1000)) == CGPoint(x: 6, y: 36))
    }

    @MainActor
    @Test("A mirrored submenu preserves selection paths, disabled items and check marks")
    func mirroredSelection() throws {
        _ = NSApplication.shared
        let target = MenuSelectionTarget()
        func node(_ index: Int, _ title: String, enabled: Bool = true, children: [MirroredMenuNode] = []) -> MirroredMenuNode {
            MirroredMenuNode(index: index, title: title, isEnabled: enabled, isSeparator: title.isEmpty,
                             markChar: "✓", cmdChar: "", cmdModifiers: nil, submenu: children)
        }
        let menu = MenuMirrorService.buildNSMenu(
            from: [node(0, ""), node(1, "Group", children: [
                node(0, "Unavailable", enabled: false), node(1, ""), node(2, "Select")
            ])], prefixIndices: [], prefixTitles: [], target: target
        )
        let sub = try #require(menu.items.first?.submenu)
        #expect(!sub.items[0].isEnabled)
        #expect(sub.items[1].isSeparatorItem)
        #expect(sub.items[2].state == .on)
        #expect(target.choice == nil)
        sub.performActionForItem(at: 2)
        guard case .command(let selection) = target.choice else { Issue.record("Missing selection"); return }
        #expect(selection.0 == [1, 2])
        #expect(selection.1 == ["Group", "Select"])
    }

    @MainActor
    @Test("A deferred submenu does not block the main menu or turn into a command", arguments: [true, false])
    func deferredMenu(available: Bool) throws {
        _ = NSApplication.shared
        let target = MenuSelectionTarget()
        let direct = MirroredMenuNode(index: 0, title: "仪表板", isEnabled: true, isSeparator: false,
                                      markChar: "", cmdChar: "", cmdModifiers: nil, submenu: [])
        let branch = MirroredMenuNode(index: 2, title: "出站模式 (规则)", isEnabled: true, isSeparator: false,
                                      markChar: "", cmdChar: "", cmdModifiers: nil, submenu: [], deferredSubmenu: true)
        let child = MirroredMenuNode(index: 3, title: "规则", isEnabled: true, isSeparator: false,
                                     markChar: "✓", cmdChar: "", cmdModifiers: nil, submenu: [])
        target.loadChildren = { path in
            guard available, path.indices == [2], path.titles == [branch.title] else { return [] }
            return [child]
        }
        let root = MenuMirrorService.buildNSMenu(from: [direct, branch], prefixIndices: [], prefixTitles: [], target: target)
        #expect(root.items[0].isEnabled)
        #expect(root.items[1].action != #selector(MenuSelectionTarget.itemClicked(_:)))
        let sub = try #require(root.items[1].submenu)
        #expect(sub.delegate === target)
        #expect(!sub.items[0].isEnabled)
        target.menuNeedsUpdate(sub)
        let deadline = Date().addingTimeInterval(1)
        while sub.items.first?.isEnabled != true && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        let item = try #require(sub.items.first)
        #expect(item.isEnabled)
        #expect(target.choice == nil)
        sub.performActionForItem(at: 0)
        switch target.choice {
        case .command(let path):
            #expect(available)
            #expect(item.state == .on)
            #expect(path.indices == [2, 3])
            #expect(path.titles == [branch.title, child.title])
        case .original(let path):
            #expect(!available)
            #expect(path.indices == [2])
            #expect(path.titles == [branch.title])
        case nil:
            Issue.record("Missing submenu choice")
        }
    }

    @MainActor
    @Test("AppKit dispatches clicks on the image, label and background to the tile", arguments: [true, false])
    func tileDispatch(list: Bool) throws {
        _ = NSApplication.shared
        let controller = NSViewController()
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 140))
        let window = AlcovePanel(contentViewController: controller)
        window.applyGlassTheme(.clear)
        window.setFrame(NSRect(x: 120, y: 120, width: 480, height: 280), display: false)
        let item = MenuBarItem(key: ItemKey(bundleID: "test.niche"), pid: 42, appName: "Test",
                               axTitle: "", axDescription: "", frame: .zero, actions: [],
                               isSystemItem: false, isOutsideApplications: true, appPath: nil, isInHiddenZone: true)
        let palette = AlcoveLegibilityPalette.resolve(theme: .clear, systemAppearance: NSApp.effectiveAppearance)
        let tile = NicheItemTileView(item: item, icon: NSImage(size: NSSize(width: 20, height: 20)),
                                     sourceGroupID: nil, isFromHiddenZone: true, isListMode: list, palette: palette,
                                     frame: NSRect(x: 10, y: 45, width: list ? 220 : 46, height: list ? 26 : 36))
        let root = try #require(window.contentView)
        controller.view.addSubview(tile)
        window.alphaValue = 0
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        root.layoutSubtreeIfNeeded()
        var received: [String] = []
        tile.onLeftClick = { _, _ in received.append("left") }
        tile.onRightClickAction = { _, _ in received.append("right") }
        tile.onManagementMenu = { _, _, _, _ in received.append("manage") }
        tile.onDragBegan = { _, _ in received.append("drag") }
        tile.onDragEnded = { _, _ in received.append("drop") }

        let icon = tile.convert(NSPoint(x: tile.iconFrame.midX, y: tile.iconFrame.midY), to: nil)
        let label = tile.convert(NSPoint(x: tile.bounds.midX, y: tile.bounds.midY), to: nil)
        let edge = tile.convert(NSPoint(x: 2, y: 2), to: nil)
        for point in [icon, label, edge] {
            #expect(root.hitTest(point) === tile)
        }
        #expect(tile.acceptsFirstMouse(for: nil))

        func send(_ type: NSEvent.EventType, _ point: CGPoint, flags: NSEvent.ModifierFlags = []) throws {
            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags,
                                                       timestamp: ProcessInfo.processInfo.systemUptime,
                                                       windowNumber: window.windowNumber, context: nil,
                                                       eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
        try send(.leftMouseDown, icon)
        try send(.leftMouseUp, icon)
        try send(.rightMouseDown, label)
        #expect(received == ["left"])
        try send(.rightMouseUp, label)
        try send(.rightMouseDown, icon)
        try send(.rightMouseUp, icon)
        try send(.rightMouseDown, icon)
        try send(.rightMouseUp, .zero)
        try send(.leftMouseDown, edge, flags: .control)
        try send(.leftMouseUp, edge, flags: .control)
        try send(.rightMouseDown, icon, flags: .option)
        try send(.rightMouseUp, icon, flags: .option)
        try send(.leftMouseDown, icon)
        try send(.leftMouseDragged, edge)
        try send(.leftMouseUp, edge)
        try send(.leftMouseDown, icon)
        try send(.leftMouseUp, .zero)
        #expect(received == ["left", "right", "right", "right", "manage", "drag", "drop"])
        #expect(!tile.isTrackingClick)
        #expect(tile.accessibilityLabel() == item.displayLabel)
        #expect(tile.accessibilityPerformShowMenu())
        #expect(tile.accessibilityPerformPress())
        #expect(Array(received.suffix(2)) == ["right", "left"])
        #expect(CATransform3DIsIdentity(try #require(tile.layer).transform))
    }

    @MainActor
    @Test("A worker probing an overlapping menu cannot enter the alcove off the main thread")
    func overlappingPopup() async throws {
        _ = NSApplication.shared
        let controller = NSViewController()
        controller.view = NSView()
        let panel = AlcovePanel(contentViewController: controller)
        panel.applyGlassTheme(.clear)
        panel.setFrame(CGRect(x: 120, y: 120, width: 440, height: 190), display: false)
        panel.alphaValue = 0.01
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        let root = try #require(panel.contentView)
        root.layoutSubtreeIfNeeded()
        if #available(macOS 27.0, *) {
            let glassViews = root.subviews.flatMap(\.subviews).compactMap { $0 as? NSGlassEffectView }
            for glass in glassViews {
                #expect(!glass.effectIsInteractive)
            }
            if glassViews.isEmpty {
                let visualEffects = root.subviews.flatMap(\.subviews).compactMap { $0 as? NSVisualEffectView }
                #expect(!visualEffects.isEmpty)
            }
        }
        let frame = panel.visibleGlassFrameInScreen
        let screen = try #require(NSScreen.screens.first)
        let point = CGPoint(x: frame.midX, y: screen.frame.maxY - frame.midY)
        let surface = MenuMirrorService.Surface(id: CGWindowID(panel.windowNumber),
            bounds: CGRect(x: point.x - 80, y: point.y - 50, width: 160, height: 100), layer: 101)
        let ignored = await Task.detached {
            guard MenuMirrorService.hitMenu(on: surface, pid: getpid()) == nil else {
                return false
            }
            if let hit = StatusItemClick.topmostElement(at: point)?.element {
                var owner: pid_t = 0
                if AXUIElementGetPid(hit, &owner) == .success {
                    return owner != getpid()
                }
            }
            return true
        }.value
        #expect(ignored)
    }

    @MainActor
    @Test("The Esc queued by NSMenu does not also dismiss the panel, a new Esc does")
    func menuEscape() {
        _ = NSApplication.shared
        let panel = AlcovePanel(contentViewController: NSViewController())
        #expect(panel.shouldDismissForEscape(at: 9))
        panel.menuDidCancel(at: 10)
        #expect(!panel.shouldDismissForEscape(at: 9.75))
        #expect(!panel.shouldDismissForEscape(at: 10))
        #expect(panel.shouldDismissForEscape(at: 10.001))
    }

    @MainActor
    @Test("Single row uses only actual content and leaves room for the drag target")
    func compactHeight() {
        typealias Layout = AlcoveViewController.BodyLayout
        let compact = Layout(top: Layout.headerHeight, endOfContent: Layout.gridHeight + 4)
        #expect(compact.panelHeight == 99)
        #expect(abs(compact.panelHeight / 124 - 0.80) < 0.01)
        #expect(compact.scrollHeight == 40)
        #expect(compact.footerHeight >= 20)
        let grid = Layout(top: Layout.headerHeight, endOfContent: 2 * Layout.gridHeight + Layout.rowGap + 4)
        #expect(grid.panelHeight == 138)
        let tall = Layout(top: Layout.headerHeight + 36, endOfContent: 700)
        #expect(tall.panelHeight == 438)
        #expect(tall.scrollHeight < tall.contentHeight)
    }

    @MainActor
    @Test("Protruding popover arrow follows a moved trigger even if the panel is clamped to the right edge")
    func triggerPointer() throws {
        _ = NSApplication.shared
        let controller = NSViewController()
        controller.view = NSView()
        let panel = AlcovePanel(contentViewController: controller)
        panel.setFrame(CGRect(x: 120, y: 120, width: 640, height: 198), display: false)
        let root = try #require(panel.contentView)
        let pointer = try #require(root.subviews.compactMap { $0 as? TriggerPointerView }.first)
        #expect(pointer.isHidden)
        for x in [620, 544] {
            let trigger = CGRect(x: CGFloat(x), y: panel.frame.maxY, width: 24, height: 30)
            panel.alignPointer(to: trigger)
            root.layoutSubtreeIfNeeded()
            let frame = panel.convertToScreen(pointer.convert(pointer.bounds, to: nil))
            #expect(!pointer.isHidden)
            #expect(frame.size == CGSize(width: PopoverSilhouette.arrowWidth, height: PopoverSilhouette.arrowHeight))
            #expect(abs(frame.midX - trigger.midX) <= 1)
            // Protruding triangle rises cleanly ABOVE the rounded panel body toward the menu bar trigger
            #expect(abs(frame.minY - panel.visibleGlassFrameInScreen.maxY) <= 0.5)
            #expect(frame.maxY > panel.visibleGlassFrameInScreen.maxY)
            #expect(frame.maxY < trigger.minY)
            #expect(pointer.hitTest(pointer.frame.origin) == nil)
        }
        panel.alignPointer(to: nil)
        #expect(pointer.isHidden)
    }

    @Test("A popup closes after consecutive misses or a hard timeout, even with a retained AX object")
    func popupWatch() {
        let start = ContinuousClock.now
        var watch = MenuBarEngine.PopupWatch(deadline: start + .seconds(20))
        let decisions = [false, true, false, false].enumerated().map { offset, visible in
            watch.shouldRehide(visible: visible, now: start + .seconds(offset))
        }
        #expect(decisions == [false, false, false, true])
        var stuck = MenuBarEngine.PopupWatch(deadline: start + .seconds(20))
        let timedOut = stuck.shouldRehide(visible: true, now: start + .seconds(20))
        #expect(timedOut)
    }

    @Test("AppKit menu shadow outsets match tightly, including above the top of the display")
    func menuWindowOutset() {
        // Measured from NSMenu.accessibilityFrame and CGWindowList on macOS 27.
        let rows = [
            (CGRect(x: 1280, y: 136, width: 92, height: 250), CGRect(x: 1205, y: 61, width: 242, height: 400)),
            (CGRect(x: 1280, y: 26, width: 86, height: 82), CGRect(x: 1205, y: -49, width: 236, height: 232))
        ]
        for (menu, surface) in rows {
            #expect(MenuMirrorService.matchesWindow(menu, bounds: surface, layer: 101))
            #expect(!MenuMirrorService.matchesWindow(menu, bounds: surface, layer: 0))
            #expect(!MenuMirrorService.matchesWindow(menu, bounds: surface.offsetBy(dx: 12, dy: 0), layer: 101))
            #expect(!MenuMirrorService.matchesWindow(menu, bounds: surface.insetBy(dx: 0, dy: 15), layer: 101))
        }
    }

    @Test("Hidden AX objects and unrelated windows cannot keep a temporary icon visible")
    func windowEvidence() {
        typealias Surface = MenuMirrorService.Surface
        let frame = CGRect(x: 600, y: 30, width: 280, height: 410)
        let main = Surface(id: 15, bounds: frame, layer: 0)
        let icon = Surface(id: 17, bounds: CGRect(x: 618, y: 0, width: 30, height: 24), layer: 25)
        let popup = Surface(id: 22, bounds: frame, layer: 101)
        #expect(MenuMirrorService.matchesWindow(frame, bounds: frame.insetBy(dx: -3, dy: -4)))
        #expect(!MenuMirrorService.matchesWindow(frame, bounds: icon.bounds))
        #expect(!MenuMirrorService.matchesWindow(frame, bounds: frame.offsetBy(dx: -300, dy: 0)))
        let fresh = MenuMirrorService.menuSurfaces(before: [icon], current: [main, icon, popup])
        #expect(fresh.map(\.id) == [popup.id])
        #expect(MenuMirrorService.menuSurfaces(before: [popup], current: [popup]).isEmpty)
        #expect(MenuMirrorService.newPanel(before: [], current: [main, icon], barBottom: 30) == nil)
        #expect(MenuMirrorService.newPanel(before: [main], current: [main, icon, popup], barBottom: 30) == 22)
        #expect(MenuMirrorService.newPanel(before: [popup], current: [popup], barBottom: 30) == nil)
        #expect(MenuMirrorService.newPanel(before: [], current: [popup], barBottom: 240) == nil)
    }

    @MainActor
    @Test("WindowServer reports real panel opening and closing without inspecting its contents")
    func liveWindowEvidence() throws {
        _ = NSApplication.shared
        let panel = NSPanel(contentRect: CGRect(x: 100, y: 100, width: 260, height: 125),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.animationBehavior = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        let pid = ProcessInfo.processInfo.processIdentifier
        let id = CGWindowID(panel.windowNumber)
        func waitForVisibility(_ visible: Bool) {
            let deadline = Date().addingTimeInterval(1.0)
            repeat {
                RunLoop.current.run(until: Date().addingTimeInterval(0.025))
                if MenuMirrorService.visibleWindows(for: pid).contains(where: { $0.id == id }) == visible { return }
            } while Date() < deadline
        }
        waitForVisibility(true)
        let surface = try #require(MenuMirrorService.visibleWindows(for: pid).first { $0.id == id })
        #expect(surface.bounds.size == panel.frame.size)
        #expect(MenuMirrorService.stillOpen(id, forPID: pid) == true)
        panel.orderOut(nil)
        waitForVisibility(false)
        #expect(!MenuMirrorService.visibleWindows(for: pid).contains { $0.id == id })
        #expect(MenuMirrorService.stillOpen(id, forPID: pid) == false)
    }
}
