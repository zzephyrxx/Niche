import AppKit
import ApplicationServices
import Foundation
import NicheCore

/// Wraps `AXUIElement` for safe cross-queue transport under Swift 6 strict concurrency.
public struct SendableAXElement: @unchecked Sendable {
    public let element: AXUIElement
    public init(_ element: AXUIElement) {
        self.element = element
    }
}

/// Snapshot node of a live `AXMenuItem` used to mirror a remote status item's `NSMenu`
/// directly at the user's clicked Niche tile / mouse cursor.
public struct MirroredMenuNode: Sendable {
    public let index: Int
    public let title: String
    public let isEnabled: Bool
    public let isSeparator: Bool
    public let markChar: String
    public let cmdChar: String
    public let cmdModifiers: Int?
    public let submenu: [MirroredMenuNode]
    var deferredSubmenu = false
}

enum MenuMirrorProbeResult: Sendable {
    case mirrored([MirroredMenuNode], SendableAXElement, ownerPID: pid_t, usedMouseClick: Bool)
    case native(CGWindowID, ownerPID: pid_t, layer: Int, positioned: Bool, usedMouseClick: Bool)
    case needsReveal
    case unconfirmed(usedMouseClick: Bool)
    case failed(String)
}

/// Presents AppKit `NSMenu`s with full-rate foreground WindowServer mouse tracking even when Niche
/// is an inactive `.accessory` app showing only its `.nonactivatingPanel`. Uses macOS cooperative
/// activation (`NSApp.yieldActivation(to:)`) to restore focus cleanly when requested without ever
/// yanking a background Settings window forward.
@MainActor
public enum MenuPopupPresenter {
    public struct Result {
        public let didSelect: Bool
        public let restoreFocus: @MainActor () -> Void
    }

    @discardableResult
    public static func popUp(
        _ menu: NSMenu,
        atScreenPoint screenPoint: CGPoint,
        in anchorView: NSView? = nil,
        restoreAutomatically: Bool = true,
        shouldRestorePreviousApp: () -> Bool = { true }
    ) -> Result {
        let wasActive = NSApp.isActive
        // Exclude Niche's own NSStatusBarWindow (visible NSWindow with level .statusBar and no .titled mask)
        // so background accessory menu popups actually gain foreground WindowServer tracking.
        let hasVisibleRegularWindow = NSApp.windows.contains {
            $0.isVisible && !($0 is NSPanel) && $0.level == .normal && $0.styleMask.contains(.titled)
        }
        let shouldActivate = !wasActive && !hasVisibleRegularWindow
        let previousFrontApp = shouldActivate ? NSWorkspace.shared.frontmostApplication : nil
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInteractive, .latencyCritical],
            reason: "Niche Menu Tracking"
        )
        defer {
            ProcessInfo.processInfo.endActivity(activity)
        }

        if shouldActivate {
            NSApp.activate(ignoringOtherApps: true)
        }

        let didSelect: Bool
        if let view = anchorView, let win = view.window {
            let winPt = win.convertPoint(fromScreen: screenPoint)
            let localPt = view.convert(winPt, from: nil)
            didSelect = menu.popUp(positioning: nil, at: localPt, in: view)
        } else {
            didSelect = menu.popUp(positioning: nil, at: screenPoint, in: nil)
        }

        let restore: @MainActor () -> Void = {
            guard shouldActivate,
                  let prev = previousFrontApp,
                  prev.processIdentifier != ProcessInfo.processInfo.processIdentifier,
                  !prev.isTerminated,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier else {
                return
            }
            NSApp.yieldActivation(to: prev)
            prev.activate()
        }

        if restoreAutomatically && shouldRestorePreviousApp() {
            restore()
        }
        return Result(didSelect: didSelect, restoreFocus: restore)
    }
}

typealias MenuPath = (indices: [Int], titles: [String])

enum MenuChoice {
    case command(MenuPath)
    case original(MenuPath)
}

@MainActor
final class MenuSelectionTarget: NSObject, NSMenuDelegate {
    var choice: MenuChoice?
    var loadChildren: (@Sendable (MenuPath) -> [MirroredMenuNode])?

    @objc func itemClicked(_ sender: NSMenuItem) {
        if let path = sender.representedObject as? MenuPath { choice = .command(path) }
    }

    @objc func openOriginal(_ sender: NSMenuItem) {
        if let path = sender.representedObject as? MenuPath { choice = .original(path) }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let loadChildren,
              let parent = menu.supermenu?.items.first(where: { $0.submenu === menu }),
              let path = parent.representedObject as? MenuPath else { return }
        menu.delegate = nil
        // AppKit tracks menus in a nested event loop. Post the result to that mode
        // so slow cross-process reads cannot block navigation or cancellation.
        let update: @MainActor @Sendable ([MirroredMenuNode]) -> Void = { [weak self, weak menu] nodes in
            guard let self, let menu else { return }
            menu.removeAllItems()
            if nodes.isEmpty {
                let item = NSMenuItem(title: L10n.t("在原应用中展开…", "Open in Original App…"), action: #selector(self.openOriginal(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = path
                menu.addItem(item)
            } else {
                MenuMirrorService.populate(menu, from: nodes, prefixIndices: path.indices,
                                           prefixTitles: path.titles, target: self)
            }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let nodes = loadChildren(path)
            RunLoop.main.perform(inModes: [.eventTracking, .default]) {
                MainActor.assumeIsolated { update(nodes) }
            }
        }
    }
}

/// Keep menu polling on a worker. System-wide hit tests must enter AppKit on the main thread.
enum MenuMirrorService {
    // AX can keep closed menus and popovers in the tree. Compare their geometry
    // against actual on-screen windows, without reading window names or contents.
    static func matchesWindow(_ frame: CGRect, bounds: CGRect, layer: Int = 0) -> Bool {
        guard frame.width > 10, frame.height > 8, !bounds.isEmpty else { return false }
        let dx = abs(bounds.midX - frame.midX)
        let dy = abs(bounds.midY - frame.midY)
        let dw = bounds.width - frame.width
        let dh = bounds.height - frame.height
        if dx <= 12, dy <= 16, abs(dw) <= 32, abs(dh) <= 40 { return true }
        // AppKit on macOS 27 reports a 75 pt transparent margin on every side of
        // NSMenu windows. Accept a uniform outset only at the popup menu level.
        return layer == CGWindowLevelForKey(.popUpMenuWindow) && dx <= 3 && dy <= 3
            && (0...192).contains(dw) && (0...192).contains(dh) && abs(dw - dh) <= 6
    }

    struct Surface: Sendable {
        let id: CGWindowID
        let bounds: CGRect
        let layer: Int
    }

    struct OwnedSurface: Sendable {
        let surface: Surface
        let ownerPID: pid_t
    }

    static func visibleWindows(for pid: pid_t) -> [Surface] {
        visibleWindows(for: [pid]).map(\.surface)
    }

    static func visibleWindows(for pids: [pid_t]) -> [OwnedSurface] {
        let pidSet = Set(pids.filter { $0 > 0 })
        guard !pidSet.isEmpty else { return [] }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let info = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return info.compactMap { row in
            guard let ownerPID = row[kCGWindowOwnerPID as String] as? pid_t,
                  pidSet.contains(ownerPID),
                  (row[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1 > 0,
                  let number = row[kCGWindowNumber as String] as? CGWindowID,
                  let layer = row[kCGWindowLayer as String] as? Int,
                  let bounds = row[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            return OwnedSurface(surface: Surface(id: number, bounds: rect, layer: layer), ownerPID: ownerPID)
        }
    }

    private static func visibleSurface(_ element: AXUIElement, in windows: [Surface]) -> Surface? {
        guard let frame = AXDiscoveryService.copyAXFrameStatic(element),
              let match = windows.first(where: { matchesWindow(frame, bounds: $0.bounds, layer: $0.layer) }),
              copyAXValue(element, kAXHiddenAttribute) as? Bool != true else { return nil }
        return match
    }

    private static func visibleWindow(_ element: AXUIElement, in windows: [Surface]) -> CGWindowID? {
        visibleSurface(element, in: windows)?.id
    }

    static func newPanel(before: [Surface], current: [Surface], barBottom: CGFloat) -> CGWindowID? {
        let candidates = current.filter { window in
            window.layer > 0 && window.bounds.width >= 60 && window.bounds.height >= 40
                && abs(window.bounds.minY - barBottom) < 80
                && !before.contains(where: { $0.id == window.id })
        }
        return candidates.count == 1 ? candidates[0].id : nil
    }

    /// Detects a newly opened third-party panel across all candidate PIDs (including parent↔helper apps
    /// and layer-0 normal panels or cursor/screen-centered panels that `newPanel` previously missed).
    static func newOwnedPanel(before: [OwnedSurface], current: [OwnedSurface], barBottom: CGFloat) -> OwnedSurface? {
        let beforeIDs = Set(before.map(\.surface.id))
        let added = current.filter { item in
            let b = item.surface.bounds
            return !beforeIDs.contains(item.surface.id) && b.width >= 60 && b.height >= 40
        }
        // 1. Prefer elevated panels anchored near the menu bar
        let barElevated = added.filter { $0.surface.layer > 0 && abs($0.surface.bounds.minY - barBottom) < 80 }
        if barElevated.count == 1 { return barElevated[0] }
        // 2. Next prefer any single elevated panel (e.g. cursor-anchored or centered floating/status panels)
        let anyElevated = added.filter { $0.surface.layer > 0 }
        if anyElevated.count == 1 { return anyElevated[0] }
        // 3. Finally catch a single newly opened normal-level (layer == 0) panel/window
        let normalPanels = added.filter { $0.surface.layer == 0 && $0.surface.bounds.width >= 80 && $0.surface.bounds.height >= 50 }
        if normalPanels.count == 1 { return normalPanels[0] }
        return nil
    }

    typealias OnDismissal = @MainActor @Sendable () -> Void

    static func canReusePreviousMenu(for mode: StatusItemClick.Mode) -> Bool {
        mode != .revealed
    }

    static func dismissGraceMilliseconds(for cancelError: AXError) -> Int {
        cancelError == .success ? 55 : 10
    }

    static func invoke(_ click: StatusItemClick, mode: StatusItemClick.Mode, anchor: PopupAnchor,
                       previousMenu: SendableAXElement? = nil,
                       rehideOnMouseUp: Bool = false,
                       onDismissal: OnDismissal? = nil) -> MenuMirrorProbeResult {
        // Keep only a live AX reference from the same process, item and button. Never
        // reuse a saved list of titles, checkmarks or commands from a prior click.
        // Skip static cached menu when user holds Option/Shift so alternate modifier menus open!
        if !click.hasClickModifiers, Self.canReusePreviousMenu(for: mode), let previousMenu {
            var owner: pid_t = 0
            let menu = previousMenu.element
            if AXUIElementGetPid(menu, &owner) == .success, click.candidatePIDs.contains(owner),
               visibleWindow(menu, in: visibleWindows(for: owner)) == nil {
                let parsed = parseMenu(menu, depth: 0)
                if parsed.namedCount > 0, parsed.customViewCount == 0 {
                    return .mirrored(parsed.nodes, previousMenu, ownerPID: owner, usedMouseClick: false)
                }
            }
        }
        guard let resolved = click.resolve(mode) else {
            if mode == .hidden { return .needsReveal }
            if click.item.appPath?.contains("/AppTranslocation/") == true {
                return .failed(L10n.t(
                    "未找到「\(click.item.displayLabel)」图标，应用正从隔离路径运行",
                    "\(click.item.displayLabel) icon unavailable — app is running from App Translocation"
                ))
            }
            return .failed(L10n.t(
                "未找到「\(click.item.displayLabel)」图标，请检查应用的菜单栏设置",
                "\(click.item.displayLabel) icon not found — check the app's menu bar settings"
            ))
        }
        let status = resolved.element.element
        let pid = resolved.pid
        let expandedChevron = resolved.expandedOverflowChevron
        var keepOverflowExpanded = false
        defer {
            if !keepOverflowExpanded {
                StatusItemClick.collapseOverflowChevronIfNeeded(expandedChevron)
            }
        }

        // Skip window enumeration when the hidden status item cannot perform
        // the requested action and has no usable menu of its own.
        let actions = mode == .hidden ? AXDiscoveryService.copyAXActionsStatic(status) : nil
        let attached = click.hasClickModifiers ? nil : menuChild(of: status)
        let acceptsMenu = attached != nil && StatusItemClick.acceptsAttachedMenu(
            rightClick: click.rightClick,
            actions: click.rightClick ? (actions ?? AXDiscoveryService.copyAXActionsStatic(status)) : []
        )
        let requiresReveal: Bool = {
            if mode == .hidden && click.hasClickModifiers { return true }
            return actions.map {
                StatusItemClick.route(
                    rightClick: click.rightClick,
                    canClick: false,
                    actions: $0,
                    preferMouseClick: click.preferMouseClick,
                    hasClickModifiers: click.hasClickModifiers
                ) == .unavailable
            } ?? false
        }()
        if requiresReveal && !acceptsMenu { return .needsReveal }
        let beforeAll = visibleWindows(for: click.candidatePIDs)
        let before = beforeAll.filter { $0.ownerPID == pid }.map(\.surface)
        // Re-read the live menu when the application recreated its status button.
        if acceptsMenu, let menu = attached, visibleWindow(menu, in: before) == nil {
            let parsed = parseMenu(menu, depth: 0)
            if parsed.namedCount > 0, parsed.customViewCount == 0 {
                return .mirrored(parsed.nodes, SendableAXElement(menu), ownerPID: pid, usedMouseClick: false)
            }
        }

        if requiresReveal { return .needsReveal }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        let previous = windows(app: app, status: status)?.filter { visibleWindow($0, in: before) != nil }
        let bar = AXDiscoveryService.copyAXFrameStatic(status)
        let delivery = click.send(to: status, ownerPID: pid, mode: mode)
        guard delivery != .failed else {
            return mode == .hidden ? .needsReveal : .failed(L10n.t("无法触发图标，请检查可见性和辅助功能权限", "Unable to click icon — check visibility and Accessibility permission"))
        }
        let usedMouse = (delivery == .mousePosted)

        // A secondary mouse-up completes the click. Start restoring the bar
        // before polling the other process, without waiting for menu parsing.
        var afterDismissal = onDismissal
        if rehideOnMouseUp, delivery.canRehideImmediately(mode: mode, rightClick: click.rightClick),
           let onDismissal {
            DispatchQueue.main.async(execute: onDismissal)
            afterDismissal = nil
        }
        let pollStart = ContinuousClock.now
        let deadline = pollStart + .milliseconds(750)
        var lastFallbackWindowCheck = pollStart
        var pendingElevated: (id: CGWindowID, firstSeen: ContinuousClock.Instant)?
        repeat {
            let now = ContinuousClock.now
            let currentSurfaces = visibleWindows(for: pid)
            let newSurfaces = menuSurfaces(before: before, current: currentSurfaces)

            if !newSurfaces.isEmpty,
               let menu = findOpenAXMenu(statusElem: status, axApp: app, pid: pid, surfaces: newSurfaces) {
                let res = handleMenu(menu, pid: pid, mode: mode, anchor: anchor, usedMouseClick: usedMouse, onDismissal: afterDismissal)
                if case .native = res { keepOverflowExpanded = true }
                return res
            }

            let shouldProbeWindows = !newSurfaces.isEmpty || (now >= lastFallbackWindowCheck + .milliseconds(25))
            if shouldProbeWindows {
                lastFallbackWindowCheck = now
                // Fast-path: catch elevated custom panels/popovers (like Tauri `CC Switch` at layer=5, Y=344
                // or `流量喵` at layer=25, Y=308) promptly without waiting for the 750ms deadline,
                // while never stealing `popUpMenuWindow` (layer >= 101) menus from AXMenu mirroring!
                let liveAll = visibleWindows(for: click.candidatePIDs)
                if let elevatedHit = newOwnedPanel(
                    before: beforeAll,
                    current: liveAll,
                    barBottom: bar?.maxY ?? anchor.visibleTopAX
                ), elevatedHit.surface.layer > 0 && elevatedHit.surface.layer < CGWindowLevelForKey(.popUpMenuWindow) {
                    let ownerApp: AXUIElement
                    if elevatedHit.ownerPID == pid {
                        ownerApp = app
                    } else {
                        let siblingApp = AXUIElementCreateApplication(elevatedHit.ownerPID)
                        AXUIElementSetMessagingTimeout(siblingApp, 0.12)
                        ownerApp = siblingApp
                    }
                    // Try to align via AX ONLY for compact menus/popovers/status panels — NEVER move
                    // full regular application windows (e.g. WeChat, QQ, Clash Verge, ChatGPT main window)!
                    if let currentAX = windows(app: ownerApp, status: status) {
                        for win in currentAX {
                            if visibleWindow(win, in: [elevatedHit.surface]) != nil {
                                // Check for AXWindow-wrapped contextual AXMenu before treating as raw panel
                                if let menu = menuChild(of: win), visibleWindow(menu, in: [elevatedHit.surface]) != nil {
                                    let res = handleMenu(OpenMenu(element: menu, surface: elevatedHit.surface), pid: elevatedHit.ownerPID,
                                                         mode: mode, anchor: anchor, usedMouseClick: usedMouse, onDismissal: afterDismissal)
                                    if case .native = res { keepOverflowExpanded = true }
                                    return res
                                }
                                guard shouldRepositionAXElement(win, surface: elevatedHit.surface, anchor: anchor) else {
                                    keepOverflowExpanded = true
                                    return .native(elevatedHit.surface.id, ownerPID: elevatedHit.ownerPID, layer: elevatedHit.surface.layer, positioned: false, usedMouseClick: usedMouse)
                                }
                                let movedFirst = position(win, at: anchor)
                                if !movedFirst {
                                    usleep(18_000)
                                    let positioned = position(win, at: anchor)
                                    keepOverflowExpanded = true
                                    return .native(elevatedHit.surface.id, ownerPID: elevatedHit.ownerPID, layer: elevatedHit.surface.layer, positioned: positioned, usedMouseClick: usedMouse)
                                }
                                keepOverflowExpanded = true
                                return .native(elevatedHit.surface.id, ownerPID: elevatedHit.ownerPID, layer: elevatedHit.surface.layer, positioned: true, usedMouseClick: usedMouse)
                            }
                        }
                    }
                    // Give slow-registering AX trees a brief 100ms grace window after CGWindow publication
                    // before giving up on AX repositioning.
                    if pendingElevated?.id != elevatedHit.surface.id {
                        pendingElevated = (elevatedHit.surface.id, now)
                    } else if let firstSeen = pendingElevated?.firstSeen, now >= firstSeen + .milliseconds(100) {
                        keepOverflowExpanded = true
                        return .native(elevatedHit.surface.id, ownerPID: elevatedHit.ownerPID, layer: elevatedHit.surface.layer, positioned: false, usedMouseClick: usedMouse)
                    }
                }

                if let previous, let current = windows(app: app, status: status) {
                    for window in current where !previous.contains(where: { CFEqual($0, window) }) {
                        guard let frame = AXDiscoveryService.copyAXFrameStatic(window),
                              frame.width > 40, frame.height > 30 else { continue }
                        // Reused hidden windows can have valid AX coordinates but no visible surface.
                        let surfaces = newSurfaces.isEmpty ? visibleWindows(for: pid) : currentSurfaces
                        guard let matchSurface = visibleSurface(window, in: surfaces) else { continue }
                        let id = matchSurface.id
                        // Some hosts wrap a contextual AXMenu in an AXWindow.
                        if let surface = menuSurfaces(before: before, current: surfaces).first(where: { $0.id == id }),
                           let menu = menuChild(of: window), visibleWindow(menu, in: [surface]) != nil {
                            let res = handleMenu(OpenMenu(element: menu, surface: surface), pid: pid,
                                                 mode: mode, anchor: anchor, usedMouseClick: usedMouse, onDismissal: afterDismissal)
                            if case .native = res { keepOverflowExpanded = true }
                            return res
                        }
                        // Never relocate a regular/full-size application window to Niche's right edge!
                        // Still detect and return `.native(..., positioned: false)` cleanly so Niche knows
                        // the click succeeded and yields behind the opened app window if needed.
                        guard shouldRepositionAXElement(window, surface: matchSurface, anchor: anchor) else {
                            keepOverflowExpanded = true
                            return .native(matchSurface.id, ownerPID: pid, layer: matchSurface.layer, positioned: false, usedMouseClick: usedMouse)
                        }
                        let movedFirst = position(window, at: anchor)
                        if !movedFirst {
                            usleep(25_000)
                        }
                        let positioned = movedFirst || position(window, at: anchor)
                        for _ in 0..<6 {
                            if let match = visibleSurface(window, in: visibleWindows(for: pid)) {
                                keepOverflowExpanded = true
                                return .native(match.id, ownerPID: pid, layer: match.layer, positioned: positioned, usedMouseClick: usedMouse)
                            }
                            usleep(10_000)
                        }
                    }
                }
            }
            if now < pollStart + .milliseconds(100) {
                usleep(1_500)
            } else if now < pollStart + .milliseconds(260) {
                usleep(5_000)
            } else {
                usleep(10_000)
            }
        } while .now < deadline
        // A custom panel may have no AX representation, live on layer 0, or belong to a sibling PID.
        // Watch the new window number and report its exact layer so Niche yields cleanly below it.
        if let hit = newOwnedPanel(
            before: beforeAll,
            current: visibleWindows(for: click.candidatePIDs),
            barBottom: bar?.maxY ?? anchor.visibleTopAX
        ) {
            keepOverflowExpanded = true
            return .native(hit.surface.id, ownerPID: hit.ownerPID, layer: hit.surface.layer, positioned: false, usedMouseClick: usedMouse)
        }
        // A click may perform a direct action. Do not repeat it without a new user click.
        return .unconfirmed(usedMouseClick: usedMouse)
    }

    private struct OpenMenu {
        let element: AXUIElement
        let surface: Surface
    }

    private static func handleMenu(_ open: OpenMenu, pid: pid_t, mode: StatusItemClick.Mode, anchor: PopupAnchor,
                                   usedMouseClick: Bool,
                                   onDismissal: OnDismissal?) -> MenuMirrorProbeResult {
        let menu = open.element
        // Prefer a local NSMenu so a temporarily revealed icon can be hidden
        // immediately. Only use native positioning for menus that must stay open.
        // Keep speculative submenu reads extra brief when the original menu is visibly
        // open on the main menu bar so we dismiss it before the eye registers a jump.
        let preloadBudgetMs = mode == .visible ? 3 : 8
        let preloadUntil = ContinuousClock.now + .milliseconds(preloadBudgetMs)
        var parsed = parseMenu(menu, depth: 0, preloadUntil: preloadUntil)
        for _ in 0..<8 {
            if parsed.namedCount > 0 || parsed.customViewCount > 0 { break }
            usleep(3_000)
            parsed = parseMenu(menu, depth: 0, preloadUntil: preloadUntil)
        }
        if parsed.namedCount > 0, parsed.customViewCount == 0, dismiss(open, pid: pid, onDismissal: onDismissal) {
            return .mirrored(parsed.nodes, SendableAXElement(menu), ownerPID: pid, usedMouseClick: usedMouseClick)
        }
        if position(menu, at: anchor) {
            usleep(30_000)
            if let actual = AXDiscoveryService.copyAXFrameStatic(menu),
               let surface = visibleWindows(for: pid).first(where: { $0.id == open.surface.id }),
               matchesWindow(actual, bounds: surface.bounds, layer: surface.layer),
               abs(actual.minX - anchor.popupOrigin(size: actual.size).x) < 4,
               abs(actual.minY - anchor.popupOrigin(size: actual.size).y) < 4 {
                return .native(surface.id, ownerPID: pid, layer: surface.layer, positioned: true, usedMouseClick: usedMouseClick)
            }
        }
        guard visibleWindows(for: pid).contains(where: { $0.id == open.surface.id }) else {
            return .unconfirmed(usedMouseClick: usedMouseClick)
        }
        return .native(open.surface.id, ownerPID: pid, layer: open.surface.layer, positioned: false, usedMouseClick: usedMouseClick)
    }

    private static func dismiss(_ open: OpenMenu, pid: pid_t, onDismissal: OnDismissal? = nil) -> Bool {
        func stillVisible() -> Bool {
            visibleWindows(for: pid).contains { $0.id == open.surface.id }
        }
        guard stillVisible() else { return true }
        // Bound AXCancel so a modal tracking loop cannot stall for >100ms while visible on screen.
        AXUIElementSetMessagingTimeout(open.element, 0.025)
        let cancel = AXUIElementPerformAction(open.element, kAXCancelAction as CFString)
        AXUIElementSetMessagingTimeout(open.element, 0.12)
        // The menu has been read and cancelled. Re-hide the button during the
        // native fade instead of keeping it visible until the last frame.
        if cancel == .success, let onDismissal { DispatchQueue.main.async(execute: onDismissal) }
        // AXCancel closes standard AppKit NSMenus in ~22ms. When AXCancel fails or returns
        // `.cannotComplete`, escalate to Escape promptly (10ms) instead of hanging 160ms on screen.
        let graceMs = Self.dismissGraceMilliseconds(for: cancel)
        let grace = ContinuousClock.now + .milliseconds(graceMs)
        repeat {
            if !stillVisible() { return true }
            usleep(2_000)
        } while .now < grace

        if CGPreflightPostEventAccess(), stillVisible() {
            let matchesSameMenu: Bool = {
                if let live = hitMenu(on: open.surface, pid: pid), CFEqual(live, open.element) { return true }
                if visibleWindow(open.element, in: [open.surface]) != nil { return true }
                return open.surface.layer >= CGWindowLevelForKey(.popUpMenuWindow)
            }()
            if matchesSameMenu,
               let down = CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true),
               let up = CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: false) {
                down.flags = []
                up.flags = []
                down.postToPid(pid)
                up.postToPid(pid)
                if cancel != .success, let onDismissal { DispatchQueue.main.async(execute: onDismissal) }
            }
        }
        let deadline = ContinuousClock.now + .milliseconds(360)
        repeat {
            if !stillVisible() { return true }
            usleep(2_000)
        } while .now < deadline
        return false
    }

    /// Pure decision rule determining whether a newly opened window should be anchored near Niche
    /// (ONLY true menus, popovers, and compact borderless menu-bar panels — NEVER full standard app windows!).
    static func shouldRepositionPopup(
        role: String?,
        subrole: String?,
        frame: CGRect,
        layer: Int,
        hasStandardWindowButtons: Bool,
        screenVisibleSize: CGSize
    ) -> Bool {
        guard frame.width > 10, frame.height > 8 else { return false }
        if role == (kAXPopoverRole as String) || role == (kAXMenuRole as String) {
            return true
        }
        // Standard titled app windows (WeChat, QQ, Clash Verge, SemiDone, ChatGPT main window, etc.)
        // or windows exposing traffic-light chrome must NEVER be moved to the side of the screen.
        if subrole == (kAXStandardWindowSubrole as String) || hasStandardWindowButtons {
            return false
        }
        // Normal-layer (layer == 0) windows are almost always full app windows unless unmistakably small popovers.
        if layer <= 0 {
            return frame.width <= 460 && frame.height <= 560
                && frame.width <= screenVisibleSize.width * 0.35
                && frame.height <= screenVisibleSize.height * 0.55
        }
        // Elevated floating/status-bar panels (layer > 0, borderless, e.g. CC Switch / 流量喵 / FanBar / MonitorControl)
        return frame.width <= min(720, screenVisibleSize.width * 0.45)
            && frame.height <= min(840, screenVisibleSize.height * 0.72)
    }

    private static func shouldRepositionAXElement(_ element: AXUIElement, surface: Surface, anchor: PopupAnchor) -> Bool {
        let role = copyAXValue(element, kAXRoleAttribute) as? String
        let subrole = copyAXValue(element, kAXSubroleAttribute) as? String
        let hasClose = copyAXValue(element, kAXCloseButtonAttribute) != nil
        let hasMin = copyAXValue(element, kAXMinimizeButtonAttribute) != nil
        let hasZoom = copyAXValue(element, kAXZoomButtonAttribute) != nil
        let frame = AXDiscoveryService.copyAXFrameStatic(element) ?? surface.bounds
        return shouldRepositionPopup(
            role: role,
            subrole: subrole,
            frame: frame,
            layer: surface.layer,
            hasStandardWindowButtons: hasClose || hasMin || hasZoom,
            screenVisibleSize: anchor.visibleFrame.size
        )
    }

    private static func position(_ element: AXUIElement, at anchor: PopupAnchor) -> Bool {
        guard let frame = AXDiscoveryService.copyAXFrameStatic(element), !frame.isEmpty else { return false }
        var point = anchor.popupOrigin(size: frame.size)
        if abs(frame.minX - point.x) < 2 && abs(frame.minY - point.y) < 2 { return true }
        var settable: DarwinBoolean = false
        guard AXUIElementIsAttributeSettable(element, kAXPositionAttribute as CFString, &settable) == .success,
              settable.boolValue, let value = AXValueCreate(.cgPoint, &point),
              AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value) == .success,
              let actual = AXDiscoveryService.copyAXFrameStatic(element) else { return false }
        return abs(actual.minX - point.x) < 4 && abs(actual.minY - point.y) < 4
    }

    private static func windows(app: AXUIElement, status: AXUIElement) -> [AXUIElement]? {
        var rawWindows: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &rawWindows)
        guard error == .success || error == .attributeUnsupported || error == .noValue else { return nil }
        var result = rawWindows as? [AXUIElement] ?? []
        // NSPopover can be a direct accessibility child instead of an AXWindow.
        for parent in [status, app] {
            if let children = copyAXValue(parent, kAXChildrenAttribute) as? [AXUIElement] {
                result += children.filter { copyAXValue($0, kAXRoleAttribute) as? String == kAXPopoverRole as String }
            }
        }
        return result
    }

    static func stillOpen(_ id: CGWindowID, for item: MenuBarItem) -> Bool {
        stillOpen(id, forPID: item.pid)
    }

    /// Targeted single-window WindowServer query (~4× faster / ~75% less IPC than full window list scan).
    /// NOTE: `CGWindowListCreateDescriptionFromArray` takes a `CFArray` of raw pointer-sized `CGWindowID`
    /// values (with `NULL` callbacks), NOT boxed `NSNumber` objects!
    static func stillOpen(_ id: CGWindowID, forPID pid: pid_t) -> Bool {
        guard id != kCGNullWindowID else { return false }
        var rawID = UnsafeRawPointer(bitPattern: Int(id))
        guard let ids = withUnsafeMutablePointer(to: &rawID, {
            CFArrayCreate(kCFAllocatorDefault, $0, 1, nil)
        }),
              let info = CGWindowListCreateDescriptionFromArray(ids) as? [[String: Any]],
              let row = info.first else {
            return false
        }
        guard (row[kCGWindowOwnerPID as String] as? pid_t) == pid else { return false }
        let onScreen = (row[kCGWindowIsOnscreen as String] as? Bool) ?? false
        let alpha = (row[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
        return onScreen && alpha > 0
    }

    /// Presents a native AppKit `NSMenu` directly at `screenPoint` (AppKit screen coordinates)
    /// and returns the user's choice plus a deferred focus-restore closure (so silent background
    /// menu commands return focus cleanly once executed).
    @MainActor
    static func presentMirroredMenu(
        nodes: [MirroredMenuNode],
        source: SendableAXElement,
        at screenPoint: CGPoint
    ) -> (choice: MenuChoice?, restoreFocus: @MainActor () -> Void) {
        let target = MenuSelectionTarget()
        target.loadChildren = { path in
            guard let item = resolveMenuItem(in: source.element, indexPath: path.indices, titlePath: path.titles),
                  let submenu = menuChild(of: item) else { return [] }
            let parsed = parseMenu(submenu, depth: 0)
            return parsed.customViewCount == 0 && parsed.namedCount > 0 ? parsed.nodes : []
        }
        let menu = buildNSMenu(
            from: nodes,
            prefixIndices: [],
            prefixTitles: [],
            target: target
        )
        menu.autoenablesItems = false
        let res = MenuPopupPresenter.popUp(
            menu,
            atScreenPoint: screenPoint,
            in: nil,
            restoreAutomatically: false
        )
        return (target.choice, res.restoreFocus)
    }

    /// When available, a live AX menu item can be pressed without reopening the dropdown.
    /// nil means that no action was sent, so a visible replay is safe.
    static func pressHiddenSelection(_ selection: ([Int], [String]), menu: SendableAXElement) -> Bool? {
        guard let target = resolveMenuItem(in: menu.element, indexPath: selection.0, titlePath: selection.1),
              copyAXValue(target, kAXEnabledAttribute) as? Bool != false, menuChild(of: target) == nil,
              AXDiscoveryService.copyAXActionsStatic(target).contains(kAXPressAction as String) else { return nil }
        let result = AXUIElementPerformAction(target, kAXPressAction as CFString)
        if result == .cannotComplete { return false }
        return result == .success ? true : nil
    }

    /// Only reached by explicitly choosing “在原应用中展开…” for a dynamic branch.
    static func openOriginal(_ path: MenuPath, click: StatusItemClick, mode: StatusItemClick.Mode) -> MenuMirrorProbeResult {
        guard let resolved = click.resolve(mode) else { return .failed(L10n.t("未找到原应用图标", "Original app icon not found")) }
        let status = resolved.element.element
        let pid = resolved.pid
        var keepOverflowExpanded = false
        defer {
            if !keepOverflowExpanded {
                StatusItemClick.collapseOverflowChevronIfNeeded(resolved.expandedOverflowChevron)
            }
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        let beforeAll = visibleWindows(for: click.candidatePIDs)
        let before = beforeAll.filter { $0.ownerPID == pid }.map(\.surface)
        let delivery = click.send(to: status, ownerPID: pid, mode: mode)
        guard delivery != .failed else { return .failed(L10n.t("无法展开原菜单", "Unable to open original menu")) }
        let usedMouse = (delivery == .mousePosted)
        let deadline = ContinuousClock.now + .milliseconds(750)
        repeat {
            if let open = findOpenAXMenu(statusElem: status, axApp: app, pid: pid, before: before) {
                if let item = resolveMenuItem(in: open.element, indexPath: path.indices, titlePath: path.titles),
                   menuChild(of: item) != nil,
                   AXDiscoveryService.copyAXActionsStatic(item).contains(kAXShowMenuAction as String) {
                    _ = AXUIElementPerformAction(item, kAXShowMenuAction as CFString)
                }
                keepOverflowExpanded = true
                return .native(open.surface.id, ownerPID: pid, layer: open.surface.layer, positioned: false, usedMouseClick: usedMouse)
            }
            usleep(12_000)
        } while .now < deadline
        return .unconfirmed(usedMouseClick: usedMouse)
    }

    static func replaySelection(_ selection: ([Int], [String]), click: StatusItemClick, mode: StatusItemClick.Mode) -> Bool {
        guard let resolved = click.resolve(mode) else { return false }
        let status = resolved.element.element
        let pid = resolved.pid
        defer { StatusItemClick.collapseOverflowChevronIfNeeded(resolved.expandedOverflowChevron) }
        let beforeAll = visibleWindows(for: click.candidatePIDs)
        let before = beforeAll.filter { $0.ownerPID == pid }.map(\.surface)
        guard click.send(to: status, ownerPID: pid, mode: mode) != .failed else { return false }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        let start = ContinuousClock.now
        let deadline = start + .milliseconds(500)
        var openedMenu: OpenMenu?
        repeat {
            if let menu = findOpenAXMenu(statusElem: status, axApp: app, pid: pid, before: before) {
                openedMenu = menu
                if let target = resolveMenuItem(in: menu.element, indexPath: selection.0, titlePath: selection.1),
                   copyAXValue(target, kAXEnabledAttribute) as? Bool != false, menuChild(of: target) == nil {
                    if AXUIElementPerformAction(target, kAXPressAction as CFString) == .success { return true }
                    break
                }
            }
            usleep(ContinuousClock.now < start + .milliseconds(100) ? 2_000 : 8_000)
        } while .now < deadline
        if let openedMenu { _ = dismiss(openedMenu, pid: pid) }
        return false
    }

    // MARK: - NSMenu Construction

    @MainActor
    static func buildNSMenu(
        from nodes: [MirroredMenuNode],
        prefixIndices: [Int],
        prefixTitles: [String],
        target: MenuSelectionTarget
    ) -> NSMenu {
        let menu = NSMenu()
        populate(menu, from: nodes, prefixIndices: prefixIndices, prefixTitles: prefixTitles, target: target)
        return menu
    }

    @MainActor
    static func populate(_ menu: NSMenu, from nodes: [MirroredMenuNode],
                         prefixIndices: [Int], prefixTitles: [String], target: MenuSelectionTarget) {
        menu.autoenablesItems = false
        var lastWasSeparator = true
        for node in nodes {
            if node.isSeparator {
                if !lastWasSeparator {
                    menu.addItem(.separator())
                    lastWasSeparator = true
                }
                continue
            }
            lastWasSeparator = false

            let curIndices = prefixIndices + [node.index]
            let curTitles = prefixTitles + [node.title]

            if node.deferredSubmenu || !node.submenu.isEmpty {
                let item = NSMenuItem(title: node.title, action: nil, keyEquivalent: "")
                item.isEnabled = node.isEnabled
                item.representedObject = (curIndices, curTitles)
                let submenu = buildNSMenu(
                    from: node.submenu,
                    prefixIndices: curIndices,
                    prefixTitles: curTitles,
                    target: target
                )
                if node.deferredSubmenu {
                    let placeholder = NSMenuItem(title: L10n.t("正在读取…", "Loading…"), action: nil, keyEquivalent: "")
                    placeholder.isEnabled = false
                    submenu.addItem(placeholder)
                    submenu.delegate = target
                }
                item.submenu = submenu
                menu.addItem(item)
            } else {
                let keyEq = node.cmdChar.count == 1 ? node.cmdChar.lowercased() : ""
                let item = NSMenuItem(
                    title: node.title,
                    action: node.isEnabled ? #selector(MenuSelectionTarget.itemClicked(_:)) : nil,
                    keyEquivalent: keyEq
                )
                if !keyEq.isEmpty, let mods = node.cmdModifiers {
                    item.keyEquivalentModifierMask = modifierMask(fromAXModifiers: mods)
                }
                item.target = target
                item.isEnabled = node.isEnabled
                item.representedObject = (curIndices, curTitles)
                if node.markChar == "✓" || node.markChar == "✔" || node.markChar == "•" {
                    item.state = .on
                } else if node.markChar == "-" || node.markChar == "–" {
                    item.state = .mixed
                }
                menu.addItem(item)
            }
        }

        // Trim trailing separator
        while let last = menu.items.last, last.isSeparatorItem {
            menu.removeItem(last)
        }
    }

    private static func modifierMask(fromAXModifiers raw: Int) -> NSEvent.ModifierFlags {
        // AXMenuItemCmdModifiers bitmask:
        // 0 = Command, bit 0 (1) = Shift, bit 1 (2) = Option, bit 2 (4) = Control, bit 3 (8) = No Command
        var flags: NSEvent.ModifierFlags = []
        if (raw & 8) == 0 { flags.insert(.command) }
        if (raw & 1) != 0 { flags.insert(.shift) }
        if (raw & 2) != 0 { flags.insert(.option) }
        if (raw & 4) != 0 { flags.insert(.control) }
        return flags
    }

    // MARK: - AX Hierarchy Helpers

    private struct ParsedMenuSummary {
        var nodes: [MirroredMenuNode]
        var namedCount: Int
        var customViewCount: Int
    }

    private static func parseMenu(_ menuElem: AXUIElement, depth: Int,
                                  preloadUntil: ContinuousClock.Instant = .now + .milliseconds(35)) -> ParsedMenuSummary {
        // A proxy list can contain hundreds of entries. Always finish the root,
        // but defer entire branches instead of displaying a partial list.
        guard depth <= 3, depth == 0 || .now < preloadUntil,
              let children = copyAXValue(menuElem, kAXChildrenAttribute) as? [AXUIElement] else {
            return ParsedMenuSummary(nodes: [], namedCount: 0, customViewCount: 0)
        }

        var nodes: [MirroredMenuNode] = []
        var namedCount = 0
        var customViewCount = 0

        for (idx, child) in children.enumerated() {
            if depth > 0 && .now >= preloadUntil {
                return ParsedMenuSummary(nodes: [], namedCount: 0, customViewCount: 0)
            }
            AXUIElementSetMessagingTimeout(child, 0.08)
            // One round trip per item shortens the time a remote dropdown has to stay open.
            let attributes = [kAXRoleAttribute, kAXTitleAttribute, kAXEnabledAttribute,
                              kAXMenuItemMarkCharAttribute, kAXMenuItemCmdCharAttribute,
                              kAXMenuItemCmdModifiersAttribute, kAXChildrenAttribute]
            var raw: CFArray?
            let result = AXUIElementCopyMultipleAttributeValues(child, attributes as CFArray, [], &raw)
            let values = raw as? [AnyObject]
            func value(_ index: Int) -> AnyObject? {
                if result == .success, let values, values.indices.contains(index) { return values[index] }
                return copyAXValue(child, attributes[index])
            }
            let role = value(0) as? String
            guard role == kAXMenuItemRole as String || role == "AXSeparator" else {
                customViewCount += 1
                continue
            }
            let title = value(1) as? String ?? ""
            let enabled = value(2) as? Bool ?? true
            let mark = value(3) as? String ?? ""
            let cmdChar = value(4) as? String ?? ""
            let cmdMods = (value(5) as? NSNumber)?.intValue

            var submenuNodes: [MirroredMenuNode] = []
            var deferred = false
            if let subKids = value(6) as? [AXUIElement], !subKids.isEmpty {
                for sk in subKids {
                    let sRole = (copyAXValue(sk, kAXRoleAttribute) as? String) ?? ""
                    if sRole == (kAXMenuRole as String) {
                        let subParsed = parseMenu(sk, depth: depth + 1, preloadUntil: preloadUntil)
                        // Empty, deeply nested and custom submenus are branches.
                        // Never convert one to an AXPress command or discard the root.
                        deferred = subParsed.namedCount == 0 || subParsed.customViewCount > 0
                        submenuNodes = deferred ? [] : subParsed.nodes
                    } else if sRole == (kAXGroupRole as String)
                        || sRole == (kAXScrollAreaRole as String)
                        || sRole == (kAXSliderRole as String)
                        || sRole == (kAXButtonRole as String)
                        || sRole == (kAXTextFieldRole as String)
                        || sRole == "AXWebArea" {
                        customViewCount += 1
                    }
                }
            }

            let isSeparator = role == "AXSeparator" || (title.isEmpty && submenuNodes.isEmpty && !deferred)
            if !isSeparator {
                namedCount += 1
            }

            nodes.append(MirroredMenuNode(
                index: idx,
                title: title,
                isEnabled: enabled,
                isSeparator: isSeparator,
                markChar: mark,
                cmdChar: cmdChar,
                cmdModifiers: cmdMods,
                submenu: submenuNodes,
                deferredSubmenu: deferred
            ))
        }

        return ParsedMenuSummary(nodes: nodes, namedCount: namedCount, customViewCount: customViewCount)
    }

    private static func resolveMenuItem(
        in rootMenu: AXUIElement,
        indexPath: [Int],
        titlePath: [String]
    ) -> AXUIElement? {
        guard !indexPath.isEmpty, indexPath.count == titlePath.count else { return nil }
        var currentMenu = rootMenu

        for level in 0..<indexPath.count {
            guard let children = copyAXValue(currentMenu, kAXChildrenAttribute) as? [AXUIElement] else {
                return nil
            }
            let desiredIndex = indexPath[level]
            let desiredTitle = titlePath[level]

            var matched: AXUIElement?
            if desiredIndex >= 0 && desiredIndex < children.count {
                let candidate = children[desiredIndex]
                let candTitle = (copyAXValue(candidate, kAXTitleAttribute) as? String) ?? ""
                if candTitle == desiredTitle {
                    matched = candidate
                }
            }
            if matched == nil {
                let candidates = children.filter {
                    (copyAXValue($0, kAXTitleAttribute) as? String) == desiredTitle
                }
                guard candidates.count == 1 else { return nil }
                matched = candidates.first
            }

            guard let found = matched, copyAXValue(found, kAXRoleAttribute) as? String == kAXMenuItemRole as String,
                  copyAXValue(found, kAXEnabledAttribute) as? Bool != false else { return nil }
            if level == indexPath.count - 1 {
                return found
            }
            // Descend into submenu
            guard let subKids = copyAXValue(found, kAXChildrenAttribute) as? [AXUIElement],
                  let subMenu = subKids.first(where: { (copyAXValue($0, kAXRoleAttribute) as? String) == (kAXMenuRole as String) }) else {
                return nil
            }
            currentMenu = subMenu
        }
        return nil
    }

    static func menuChild(of parent: AXUIElement) -> AXUIElement? {
        guard let children = copyAXValue(parent, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
        return children.first { copyAXValue($0, kAXRoleAttribute) as? String == kAXMenuRole as String }
    }

    static func menuSurfaces(before: [Surface], current: [Surface]) -> [Surface] {
        current.filter { surface in
            surface.layer > 0 && surface.bounds.width > 10 && surface.bounds.height > 8
                && !before.contains { $0.id == surface.id }
        }
    }

    // A contextual menu may be detached from AXExtrasMenuBar. Walk up from
    // the first row, including when the AXMenu itself reports no usable frame.
    static func hitMenu(on surface: Surface, pid: pid_t) -> AXUIElement? {
        // A dropdown's shadow often overlaps our own panel. A system-wide probe
        // can synchronously re-enter Niche's AppKit hitTest on this worker.
        guard pid > 0, pid != getpid() else { return nil }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.06)
        let frame = surface.bounds
        for y in [frame.midY, min(frame.minY + 15, frame.midY)] {
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(application, Float(frame.midX), Float(y), &hit) == .success else { continue }
            for _ in 0..<6 {
                var owner: pid_t = 0
                guard let element = hit, AXUIElementGetPid(element, &owner) == .success, owner == pid else { break }
                AXUIElementSetMessagingTimeout(element, 0.08)
                let role = copyAXValue(element, kAXRoleAttribute) as? String
                if role == kAXMenuRole as String {
                    if let bounds = AXDiscoveryService.copyAXFrameStatic(element), !bounds.isEmpty,
                       !bounds.intersects(frame) { break }
                    return element
                }
                guard role != kAXWindowRole as String, role != kAXApplicationRole as String,
                      let parent = copyAXValue(element, kAXParentAttribute),
                      CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
                hit = (parent as! AXUIElement)
            }
        }
        return nil
    }

    private static func findOpenAXMenu(statusElem: AXUIElement, axApp: AXUIElement,
                                       pid: pid_t, before: [Surface]) -> OpenMenu? {
        let surfaces = menuSurfaces(before: before, current: visibleWindows(for: pid))
        return findOpenAXMenu(statusElem: statusElem, axApp: axApp, pid: pid, surfaces: surfaces)
    }

    private static func findOpenAXMenu(statusElem: AXUIElement, axApp: AXUIElement,
                                       pid: pid_t, surfaces: [Surface]) -> OpenMenu? {
        guard !surfaces.isEmpty else { return nil }
        for surface in surfaces where surface.layer >= CGWindowLevelForKey(.popUpMenuWindow) {
            if let menu = hitMenu(on: surface, pid: pid) { return OpenMenu(element: menu, surface: surface) }
        }
        for parent in [statusElem, axApp] {
            guard let menu = menuChild(of: parent),
                  let id = visibleWindow(menu, in: surfaces),
                  let surface = surfaces.first(where: { $0.id == id }) else { continue }
            return OpenMenu(element: menu, surface: surface)
        }
        for surface in surfaces where surface.layer < CGWindowLevelForKey(.popUpMenuWindow) {
            if let menu = hitMenu(on: surface, pid: pid) { return OpenMenu(element: menu, surface: surface) }
        }
        return nil
    }

    private static func copyAXValue(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
        AXDiscoveryService.copyAXValueStatic(element, attribute)
    }
}

/// Captured before revealing a status item, which can move the menu bar and Niche itself.
public struct PopupAnchor: Sendable {
    let icon: CGRect
    let visibleFrame: CGRect
    let primaryTop: CGFloat

    @MainActor
    public init(icon: CGRect, screen: NSScreen) {
        self.init(icon: icon, visibleFrame: screen.visibleFrame,
                  primaryTop: NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY)
    }

    init(icon: CGRect, visibleFrame: CGRect, primaryTop: CGFloat) {
        self.icon = icon
        self.visibleFrame = visibleFrame
        self.primaryTop = primaryTop
    }

    /// NSMenu anchors its first row. Leave room for the 5 pt top inset on Liquid Glass.
    public var menuPoint: CGPoint {
        let inset: CGFloat
        if #available(macOS 26.0, *) { inset = 5 } else { inset = 0 }
        return CGPoint(x: icon.minX, y: icon.minY - 4 - inset)
    }

    var visibleTopAX: CGFloat { primaryTop - visibleFrame.maxY }

    /// AX and Quartz share a top-left origin on the primary display, even on other displays.
    func popupOrigin(size: CGSize) -> CGPoint {
        let bounds = visibleFrame.insetBy(dx: 6, dy: 6)
        let x = icon.midX - size.width / 2
        let y = icon.minY - 4
        let fitsAbove = icon.maxY + 4 + size.height <= bounds.maxY
        let top = y - size.height < bounds.minY && fitsAbove ? icon.maxY + 4 + size.height : y
        return CGPoint(
            x: max(bounds.minX, min(x, bounds.maxX - size.width)).rounded(),
            y: (primaryTop - min(bounds.maxY, max(top, bounds.minY + size.height))).rounded()
        )
    }
}
