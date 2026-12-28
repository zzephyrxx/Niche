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
}

public enum MenuMirrorProbeResult: Sendable {
    case mirrored([MirroredMenuNode], usedFallbackClick: Bool)
    case openedWindow(usedFallbackClick: Bool)
    case customViewMenuLeftOpen(usedFallbackClick: Bool)
    case directAction(usedFallbackClick: Bool)
}

private final class MenuSelectionTarget: NSObject {
    var selectedPath: ([Int], [String])?

    @objc func itemClicked(_ sender: NSMenuItem) {
        if let pair = sender.representedObject as? ([Int], [String]) {
            selectedPath = pair
        }
    }
}

/// Inspects an app's newly opened status-bar `AXMenu` asynchronously (~40–80ms), dismisses the
/// distant top-bar dropdown cleanly via `AXCancel`, pops up a crisp native Liquid Glass `NSMenu`
/// RIGHT AT the user's clicked Niche tile / cursor, and replays the chosen item via `AXPress`.
///
/// Safety guarantees:
/// - If the app opens a custom `AXWindow`/`AXPopover` instead of an `AXMenu`, aborts immediately so
///   `AXDiscoveryService.relocateNewlyOpenedPopup` can position the window beside Niche.
/// - If the `AXMenu` embeds custom interactive views (`AXSlider`, `AXGroup`, `AXScrollArea`, etc.)
///   or has no readable text titles, does NOT cancel it — falls back gracefully to the native menu.
public enum MenuMirrorService {
    /// Triggers the status item asynchronously with high-frequency (3ms) probing to drastically
    /// reduce top-bar menu jump-flash, AND automatically escalates to `fallbackClickTrigger` when
    /// `AXPress` returns `.success` as a silent no-op (Electron / SwiftUI / custom status items).
    public static func probeAndCaptureMenu(
        statusElem: SendableAXElement,
        pid: pid_t,
        previousWindowFrames: [CGRect],
        trigger: @escaping @Sendable () -> Void,
        fallbackClickTrigger: (@Sendable () -> Void)? = nil,
        completion: @escaping @MainActor (MenuMirrorProbeResult) -> Void
    ) {
        DispatchQueue.global(qos: .userInteractive).async {
            let axApp = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(axApp, 0.10)
            AXUIElementSetMessagingTimeout(statusElem.element, 0.10)

            func pollForResponse(iterations: Int, stepUs: useconds_t) -> (menu: AXUIElement?, openedWindow: Bool) {
                for _ in 0..<iterations {
                    usleep(stepUs)
                    if hasNewMovableWindow(axApp: axApp, previousFrames: previousWindowFrames) {
                        return (nil, true)
                    }
                    if let menu = findOpenAXMenu(statusElem: statusElem.element, axApp: axApp) {
                        return (menu, false)
                    }
                }
                return (nil, false)
            }

            // Phase 1: Primary trigger (fast 3ms polling up to ~95ms)
            DispatchQueue.global(qos: .userInteractive).async { trigger() }
            var usedFallback = false
            var hit = pollForResponse(iterations: fallbackClickTrigger != nil ? 30 : 48, stepUs: 3_000)

            // Phase 2: If AXPress produced neither a menu nor a window, escalate to real mouse click!
            if !hit.openedWindow && hit.menu == nil, let fallbackClickTrigger {
                usedFallback = true
                DispatchQueue.global(qos: .userInteractive).async { fallbackClickTrigger() }
                hit = pollForResponse(iterations: 55, stepUs: 3_500)
            }

            if hit.openedWindow {
                let fb = usedFallback
                Task { @MainActor in completion(.openedWindow(usedFallbackClick: fb)) }
                return
            }

            guard let menuElem = hit.menu else {
                let fb = usedFallback
                Task { @MainActor in completion(.directAction(usedFallbackClick: fb)) }
                return
            }

            // Wait only as long as needed for menu children to populate (typically 3–6ms)
            var parsed = parseMenu(menuElem, depth: 0)
            if parsed.namedCount == 0 && parsed.customViewCount == 0 {
                for _ in 0..<6 {
                    usleep(3_000)
                    parsed = parseMenu(menuElem, depth: 0)
                    if parsed.namedCount > 0 || parsed.customViewCount > 0 { break }
                }
            }

            // Only mirror standard text menus; leave custom-view widget menus untouched!
            guard parsed.namedCount >= 1 && parsed.customViewCount == 0 else {
                let fb = usedFallback
                Task { @MainActor in completion(.customViewMenuLeftOpen(usedFallbackClick: fb)) }
                return
            }

            // Dismiss distant top-bar menu immediately on the first millisecond we finish reading
            _ = AXUIElementPerformAction(menuElem, kAXCancelAction as CFString)
            for _ in 0..<10 {
                usleep(3_000)
                if findOpenAXMenu(statusElem: statusElem.element, axApp: axApp) == nil {
                    break
                }
            }

            let nodes = parsed.nodes
            let fb = usedFallback
            Task { @MainActor in
                completion(.mirrored(nodes, usedFallbackClick: fb))
            }
        }
    }

    /// Presents a native AppKit `NSMenu` directly at `screenPoint` (AppKit screen coordinates)
    /// and returns the user's selected `(indexPath, titlePath)` or `nil` if cancelled.
    @MainActor
    public static func presentMirroredMenu(
        nodes: [MirroredMenuNode],
        at screenPoint: CGPoint
    ) -> ([Int], [String])? {
        let target = MenuSelectionTarget()
        let menu = buildNSMenu(
            from: nodes,
            prefixIndices: [],
            prefixTitles: [],
            target: target
        )
        menu.autoenablesItems = false
        menu.popUp(positioning: nil, at: screenPoint, in: nil)
        return target.selectedPath
    }

    /// Re-opens the remote app's menu silently and invokes `AXPress` on the chosen item path.
    public static func replaySelection(
        indexPath: [Int],
        titlePath: [String],
        statusElem: SendableAXElement,
        pid: pid_t,
        trigger: @escaping @Sendable () -> Void,
        completion: @escaping @MainActor (Bool) -> Void
    ) {
        DispatchQueue.global(qos: .userInteractive).async {
            DispatchQueue.global(qos: .userInteractive).async {
                trigger()
            }

            let axApp = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(axApp, 0.15)
            AXUIElementSetMessagingTimeout(statusElem.element, 0.15)

            var rootMenu: AXUIElement?
            for _ in 0..<18 {
                usleep(12_000)
                if let menu = findOpenAXMenu(statusElem: statusElem.element, axApp: axApp) {
                    rootMenu = menu
                    break
                }
            }

            guard let menuElem = rootMenu else {
                Task { @MainActor in completion(false) }
                return
            }

            usleep(12_000)
            guard let targetItem = resolveMenuItem(
                in: menuElem,
                indexPath: indexPath,
                titlePath: titlePath
            ) else {
                _ = AXUIElementPerformAction(menuElem, kAXCancelAction as CFString)
                Task { @MainActor in completion(false) }
                return
            }

            let err = AXUIElementPerformAction(targetItem, kAXPressAction as CFString)
            let ok = (err == .success)
            if !ok {
                _ = AXUIElementPerformAction(menuElem, kAXCancelAction as CFString)
            }
            Task { @MainActor in completion(ok) }
        }
    }

    // MARK: - NSMenu Construction

    @MainActor
    private static func buildNSMenu(
        from nodes: [MirroredMenuNode],
        prefixIndices: [Int],
        prefixTitles: [String],
        target: MenuSelectionTarget
    ) -> NSMenu {
        let menu = NSMenu()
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

            if !node.submenu.isEmpty {
                let item = NSMenuItem(title: node.title, action: nil, keyEquivalent: "")
                item.isEnabled = node.isEnabled
                item.submenu = buildNSMenu(
                    from: node.submenu,
                    prefixIndices: curIndices,
                    prefixTitles: curTitles,
                    target: target
                )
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
        return menu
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

    private static func parseMenu(_ menuElem: AXUIElement, depth: Int) -> ParsedMenuSummary {
        guard depth <= 3,
              let children = copyAXValue(menuElem, kAXChildrenAttribute) as? [AXUIElement] else {
            return ParsedMenuSummary(nodes: [], namedCount: 0, customViewCount: 0)
        }

        var nodes: [MirroredMenuNode] = []
        var namedCount = 0
        var customViewCount = 0

        for (idx, child) in children.enumerated() {
            AXUIElementSetMessagingTimeout(child, 0.08)
            let role = (copyAXValue(child, kAXRoleAttribute) as? String) ?? ""
            if role != (kAXMenuItemRole as String) {
                customViewCount += 1
                continue
            }

            let title = (copyAXValue(child, kAXTitleAttribute) as? String) ?? ""
            let enabled = (copyAXValue(child, kAXEnabledAttribute) as? Bool) ?? true
            let mark = (copyAXValue(child, kAXMenuItemMarkCharAttribute) as? String) ?? ""
            let cmdChar = (copyAXValue(child, kAXMenuItemCmdCharAttribute) as? String) ?? ""
            let cmdMods = (copyAXValue(child, kAXMenuItemCmdModifiersAttribute) as? NSNumber)?.intValue

            var submenuNodes: [MirroredMenuNode] = []
            if let subKids = copyAXValue(child, kAXChildrenAttribute) as? [AXUIElement], !subKids.isEmpty {
                for sk in subKids {
                    let sRole = (copyAXValue(sk, kAXRoleAttribute) as? String) ?? ""
                    if sRole == (kAXMenuRole as String) {
                        let subParsed = parseMenu(sk, depth: depth + 1)
                        submenuNodes = subParsed.nodes
                        customViewCount += subParsed.customViewCount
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

            let isSeparator = title.isEmpty && submenuNodes.isEmpty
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
                submenu: submenuNodes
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
                matched = children.first {
                    ((copyAXValue($0, kAXTitleAttribute) as? String) ?? "") == desiredTitle
                }
            }

            guard let found = matched else { return nil }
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

    private static func findOpenAXMenu(statusElem: AXUIElement, axApp: AXUIElement) -> AXUIElement? {
        if let kids = copyAXValue(statusElem, kAXChildrenAttribute) as? [AXUIElement] {
            for k in kids {
                if (copyAXValue(k, kAXRoleAttribute) as? String) == (kAXMenuRole as String) {
                    return k
                }
            }
        }
        if let appKids = copyAXValue(axApp, kAXChildrenAttribute) as? [AXUIElement] {
            for k in appKids {
                if (copyAXValue(k, kAXRoleAttribute) as? String) == (kAXMenuRole as String) {
                    return k
                }
            }
        }
        return nil
    }

    private static func hasNewMovableWindow(axApp: AXUIElement, previousFrames: [CGRect]) -> Bool {
        guard let wins = copyAXValue(axApp, kAXWindowsAttribute) as? [AXUIElement] else {
            return false
        }
        for w in wins {
            guard let frame = copyAXFrame(w), frame.width > 40, frame.height > 30 else { continue }
            var settable: DarwinBoolean = false
            guard AXUIElementIsAttributeSettable(w, kAXPositionAttribute as CFString, &settable) == .success,
                  settable.boolValue else {
                continue
            }
            let existedBefore = previousFrames.contains { prev in
                abs(prev.minX - frame.minX) < 3 && abs(prev.minY - frame.minY) < 3
                    && abs(prev.width - frame.width) < 3 && abs(prev.height - frame.height) < 3
            }
            if !existedBefore {
                return true
            }
        }
        return false
    }

    private static func copyAXValue(_ elem: AXUIElement, _ attr: String) -> AnyObject? {
        var val: CFTypeRef?
        guard AXUIElementCopyAttributeValue(elem, attr as CFString, &val) == .success else { return nil }
        return val
    }

    private static func copyAXFrame(_ elem: AXUIElement) -> CGRect? {
        guard let posVal = copyAXValue(elem, kAXPositionAttribute),
              let sizeVal = copyAXValue(elem, kAXSizeAttribute) else {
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
}
