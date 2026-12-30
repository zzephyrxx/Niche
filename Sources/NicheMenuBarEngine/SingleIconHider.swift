import AppKit
import Foundation
import NicheCore

/// Manages Niche's single menu bar trigger icon powered by the user's custom SVG logo collection.
///
/// - On **macOS 27+**: Creates STRICTLY ONE `NSStatusItem` (`triggerItem`) with ZERO spacer item,
///   so Niche NEVER forces macOS 27 into horizontal overflow and NEVER triggers the `»` double arrow.
/// - In `.monochrome` mode (default): renders a crisp template SVG (`isTemplate = true`) so macOS
///   automatically displays the pure white version in dark menu bars and dark ink in light menu bars.
/// - In `.solid` / `.gradient` mode: renders the crisp 2× Retina colored or gradient SVG directly!
/// - Optionally overlays a subtle native red indicator dot when tucked apps carry unread Dock badges,
///   and visually indicates when hiding is temporarily paused.
@MainActor
public final class SingleIconHider {
    public let triggerItem: NSStatusItem
    public let legacySpacerItem: NSStatusItem?

    public private(set) var isHiddenZoneCollapsed: Bool = false
    public var logoConfig: LogoAppearanceConfig = LogoAppearanceConfig() {
        didSet { updateTriggerAppearance(isOpen: isPanelOpen) }
    }
    public var hasUnreadBadgeDot: Bool = false {
        didSet {
            guard hasUnreadBadgeDot != oldValue else { return }
            updateTriggerAppearance(isOpen: isPanelOpen)
        }
    }
    public var isHidingPaused: Bool = false {
        didSet {
            guard isHidingPaused != oldValue else { return }
            updateTriggerAppearance(isOpen: isPanelOpen)
        }
    }

    private var isPanelOpen: Bool = false
    public var onTriggerClicked: (() -> Void)?
    public var onTriggerRightClicked: (() -> Void)?

    public init(enableLegacySpacer: Bool) {
        triggerItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        triggerItem.autosaveName = "dev.niche.app.trigger"

        if enableLegacySpacer {
            let sp = NSStatusBar.system.statusItem(withLength: 0)
            sp.autosaveName = "dev.niche.app.legacySpacer"
            sp.button?.title = ""
            sp.button?.image = nil
            sp.button?.isEnabled = false
            sp.button?.alphaValue = 0.0
            legacySpacerItem = sp
        } else {
            legacySpacerItem = nil
        }

        updateTriggerAppearance(isOpen: false)
        triggerItem.button?.target = self
        triggerItem.button?.action = #selector(handleTriggerButton(_:))
        triggerItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func handleTriggerButton(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            onTriggerRightClicked?()
        } else {
            onTriggerClicked?()
        }
    }

    public func updateTriggerAppearance(isOpen: Bool) {
        isPanelOpen = isOpen
        let baseImg = NicheLogoRenderer.shared.image(
            config: logoConfig,
            pointSize: NSSize(width: 18, height: 18),
            forMenuBar: true
        )
        if hasUnreadBadgeDot {
            let isMono = (logoConfig.colorMode == .monochrome)
            let darkInkImg = NicheLogoRenderer.shared.image(
                config: logoConfig,
                pointSize: NSSize(width: 18, height: 18),
                forMenuBar: true,
                forceTintColor: isMono ? NSColor.white : nil
            )
            let lightInkImg = isMono
                ? NicheLogoRenderer.shared.image(
                    config: logoConfig,
                    pointSize: NSSize(width: 18, height: 18),
                    forMenuBar: true,
                    forceTintColor: NSColor.black
                )
                : darkInkImg
            let composite = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
                let isDark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let baseToDraw = isDark ? darkInkImg : lightInkImg
                let dotSize: CGFloat = 5.0
                let dotRect = NSRect(x: rect.maxX - dotSize - 0.5, y: 0.5, width: dotSize, height: dotSize)
                let ringRect = dotRect.insetBy(dx: -1.0, dy: -1.0)
                // Isolate `.clear` inside a transparency layer so only the logo glyph is punched out,
                // never erasing NSStatusBarButton's pressed/active highlight pill underneath.
                if let ctx = NSGraphicsContext.current?.cgContext {
                    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                    baseToDraw.draw(in: rect)
                    ctx.saveGState()
                    ctx.setBlendMode(.clear)
                    ctx.fillEllipse(in: ringRect)
                    ctx.restoreGState()
                    ctx.endTransparencyLayer()
                } else {
                    baseToDraw.draw(in: rect)
                }
                NSColor.systemRed.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
                return true
            }
            composite.isTemplate = false
            triggerItem.button?.image = composite
        } else {
            triggerItem.button?.image = baseImg
        }

        if isHidingPaused {
            triggerItem.button?.alphaValue = isOpen ? 0.65 : 0.55
            triggerItem.button?.toolTip = L10n.t("Niche（已暂停隐藏）", "Niche (Hiding Paused)")
        } else {
            triggerItem.button?.alphaValue = isOpen ? 0.82 : 1.0
            triggerItem.button?.toolTip = hasUnreadBadgeDot
                ? L10n.t("Niche · 收纳应用有未读消息", "Niche · Hidden apps have unread badges")
                : "Niche"
        }
    }

    public var triggerFrameAppKit: CGRect? {
        triggerItem.button?.window?.frame
    }

    /// Multi-display calibrated AX (Quartz top-left) frame of Niche's trigger icon,
    /// always converted relative to the primary display's `maxY` (`NSScreen.screens.first`).
    public var triggerFrameAX: CGRect? {
        guard let win = triggerItem.button?.window else { return nil }
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? win.screen?.frame.maxY ?? NSScreen.main?.frame.maxY
        guard let primaryMaxY else { return nil }
        return MenuBarGeometry.appKitToAX(win.frame, primaryMaxY: primaryMaxY)
    }

    /// Legacy macOS 15–26 spacer collapse (no-op on macOS 27+, where NativeControlCenterHider is used).
    public func setLegacySpacerCollapsed(_ collapsed: Bool, hasHiddenItems: Bool) {
        guard let sp = legacySpacerItem else {
            isHiddenZoneCollapsed = false
            return
        }
        let shouldCollapse = collapsed && hasHiddenItems
        isHiddenZoneCollapsed = shouldCollapse
        sp.length = shouldCollapse ? 10_000 : 0
    }
}
