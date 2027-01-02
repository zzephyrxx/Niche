import AppKit
import CoreFoundation
import NicheCore
import NicheMenuBarEngine
import QuartzCore

public extension AppAppearanceMode {
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// Reads macOS 26/27 live Liquid Glass system preference (`NSGlassTintAmount` plus Accessibility
/// Reduce Transparency / Increase Contrast) so Niche's adaptive Liquid Glass follows the user's
/// system environment cleanly.
@MainActor
public enum SystemGlassEnvironment {
    public static func currentSystemTintAmount() -> Double? {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        guard let raw = CFPreferencesCopyAppValue("NSGlassTintAmount" as CFString, kCFPreferencesAnyApplication) else {
            return nil
        }
        if let num = raw as? NSNumber {
            return min(max(num.doubleValue, 0.0), 1.0)
        }
        return nil
    }

    public static var reduceTransparency: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    public static var increaseContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    /// Maps macOS system glass tint (`0.0 = max Clear` ... `1.0 = max Tinted`) into a safe veil
    /// opacity with a strict readability floor (`0.28`), ensuring Niche never becomes unreadable
    /// even when the user dials macOS Liquid Glass transparency to maximum.
    public static func clampedAutoVeilAlpha(systemTint: Double?, isDark: Bool) -> CGFloat {
        let clamped = min(max(systemTint ?? 0.5, 0.0), 1.0)
        let floorAlpha: CGFloat = 0.28
        let ceilingAlpha: CGFloat = isDark ? 0.78 : 0.74
        return floorAlpha + CGFloat(clamped) * (ceilingAlpha - floorAlpha)
    }

    public static func localizedSummary() -> String {
        if reduceTransparency {
            return L10n.t("已开启「降低透明度」· 自动切换高可读纯色", "Reduce Transparency On · High-Contrast Opaque Surface")
        }
        guard #available(macOS 26.0, *), let tint = currentSystemTintAmount() else {
            return L10n.t("随系统透明度平滑适配（保留清晰下限）", "Adapts to macOS transparency with readability floor")
        }
        let pct = Int((tint * 100.0).rounded())
        let level: String
        if tint < 0.25 {
            level = L10n.t("清透（已保护清晰下限）", "Clear (readability floor active)")
        } else if tint < 0.65 {
            level = L10n.t("均衡", "Balanced")
        } else {
            level = L10n.t("柔雾", "Frosted")
        }
        return L10n.t("跟随系统：\(level) · 系统强度 \(pct)%", "Follow System: \(level) · System \(pct)%")
    }
}

/// Adaptive high-legibility foreground typography & chrome tokens tuned per surface material
/// so text, counts, and monochrome glyphs remain crisp even on ultra-clear Liquid Glass.
@MainActor
public struct AlcoveLegibilityPalette: Equatable {
    public let primaryInk: NSColor
    public let secondaryInk: NSColor
    public let tertiaryInk: NSColor
    public let dividerColor: NSColor
    public let hoverPillColor: NSColor
    public let subtleWellColor: NSColor
    public let usesTextHalo: Bool
    public let haloShadowColor: NSColor
    public let haloBlurRadius: CGFloat

    public static func resolve(
        theme: GlassThemeStyle,
        systemAppearance: NSAppearance,
        darkBackdropOverride: Bool? = nil
    ) -> AlcoveLegibilityPalette {
        let darkSurface = systemAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let isWarmPaper = (theme == .clear)

        if darkSurface {
            if isWarmPaper {
                return AlcoveLegibilityPalette(
                    primaryInk: NSColor(srgbRed: 0.96, green: 0.94, blue: 0.90, alpha: 0.95),
                    secondaryInk: NSColor(srgbRed: 0.84, green: 0.80, blue: 0.74, alpha: 0.74),
                    tertiaryInk: NSColor(srgbRed: 0.74, green: 0.69, blue: 0.62, alpha: 0.54),
                    dividerColor: NSColor(srgbRed: 0.90, green: 0.84, blue: 0.74, alpha: 0.13),
                    hoverPillColor: NSColor(srgbRed: 0.92, green: 0.86, blue: 0.76, alpha: 0.12),
                    subtleWellColor: NSColor(srgbRed: 0.92, green: 0.86, blue: 0.76, alpha: 0.08),
                    usesTextHalo: false,
                    haloShadowColor: .clear,
                    haloBlurRadius: 0
                )
            }
            return AlcoveLegibilityPalette(
                primaryInk: NSColor.white.withAlphaComponent(0.95),
                secondaryInk: NSColor.white.withAlphaComponent(0.70),
                tertiaryInk: NSColor.white.withAlphaComponent(0.50),
                dividerColor: NSColor.white.withAlphaComponent(0.11),
                hoverPillColor: NSColor.white.withAlphaComponent(0.11),
                subtleWellColor: NSColor.white.withAlphaComponent(0.07),
                usesTextHalo: false,
                haloShadowColor: .clear,
                haloBlurRadius: 0
            )
        } else {
            if isWarmPaper {
                return AlcoveLegibilityPalette(
                    primaryInk: NSColor(srgbRed: 0.14, green: 0.12, blue: 0.10, alpha: 0.95),
                    secondaryInk: NSColor(srgbRed: 0.34, green: 0.30, blue: 0.25, alpha: 0.82),
                    tertiaryInk: NSColor(srgbRed: 0.44, green: 0.39, blue: 0.33, alpha: 0.66),
                    dividerColor: NSColor(srgbRed: 0.36, green: 0.30, blue: 0.22, alpha: 0.12),
                    hoverPillColor: NSColor(srgbRed: 0.36, green: 0.30, blue: 0.22, alpha: 0.075),
                    subtleWellColor: NSColor(srgbRed: 0.36, green: 0.30, blue: 0.22, alpha: 0.055),
                    usesTextHalo: false,
                    haloShadowColor: .clear,
                    haloBlurRadius: 0
                )
            }
            return AlcoveLegibilityPalette(
                primaryInk: NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.95),
                secondaryInk: NSColor(srgbRed: 0.23, green: 0.25, blue: 0.30, alpha: 0.78),
                tertiaryInk: NSColor(srgbRed: 0.33, green: 0.35, blue: 0.40, alpha: 0.62),
                dividerColor: NSColor.black.withAlphaComponent(0.09),
                hoverPillColor: NSColor.black.withAlphaComponent(0.065),
                subtleWellColor: NSColor.black.withAlphaComponent(0.05),
                usesTextHalo: false,
                haloShadowColor: .clear,
                haloBlurRadius: 0
            )
        }
    }
}

/// Shared continuous popover silhouette geometry (rounded body + smooth macOS-native protruding
/// upward triangular arrow) so glass masking, hairline border, and drop shadow share one exact contour.
public enum PopoverSilhouette {
    public static let cornerRadius: CGFloat = 18
    public static let arrowWidth: CGFloat = 24
    public static let arrowHeight: CGFloat = 10

    /// Builds a single unified `CGPath` in non-flipped AppKit coordinates (`origin = bottom-left`).
    /// When `arrowCenterX` is non-nil, a smooth concave-base, soft-tipped triangular arrow protrudes
    /// upward by `arrowHeight` above `bodyRect.maxY`.
    public static func path(
        bodyRect: CGRect,
        cornerRadius r: CGFloat = cornerRadius,
        arrowCenterX: CGFloat?,
        arrowWidth: CGFloat = arrowWidth,
        arrowHeight: CGFloat = arrowHeight
    ) -> CGPath {
        guard let rawArrowX = arrowCenterX,
              arrowHeight > 0,
              bodyRect.width >= r * 2 + arrowWidth + 8 else {
            return CGPath(roundedRect: bodyRect, cornerWidth: r, cornerHeight: r, transform: nil)
        }

        let minX = bodyRect.minX
        let maxX = bodyRect.maxX
        let minY = bodyRect.minY
        let maxY = bodyRect.maxY
        let halfW = arrowWidth * 0.5
        let baseFlare: CGFloat = 3.0
        let minArrowX = minX + r + halfW + baseFlare + 2
        let maxArrowX = maxX - r - halfW - baseFlare - 2
        let ax = min(max(rawArrowX, minArrowX), maxArrowX)

        let p = CGMutablePath()
        p.move(to: CGPoint(x: minX + r, y: maxY))
        // Left top edge leading into concave arrow base
        p.addLine(to: CGPoint(x: ax - halfW - baseFlare, y: maxY))
        // Smooth concave transition up the left slope
        p.addQuadCurve(
            to: CGPoint(x: ax - halfW * 0.36, y: maxY + arrowHeight * 0.66),
            control: CGPoint(x: ax - halfW * 0.78, y: maxY)
        )
        // Soft rounded macOS popover apex reaching `maxY + arrowHeight`
        p.addQuadCurve(
            to: CGPoint(x: ax + halfW * 0.36, y: maxY + arrowHeight * 0.66),
            control: CGPoint(x: ax, y: maxY + arrowHeight + 2.2)
        )
        // Smooth concave transition back onto the right top edge
        p.addQuadCurve(
            to: CGPoint(x: ax + halfW + baseFlare, y: maxY),
            control: CGPoint(x: ax + halfW * 0.78, y: maxY)
        )
        p.addLine(to: CGPoint(x: maxX - r, y: maxY))
        p.addArc(tangent1End: CGPoint(x: maxX, y: maxY), tangent2End: CGPoint(x: maxX, y: maxY - r), radius: r)
        p.addLine(to: CGPoint(x: maxX, y: minY + r))
        p.addArc(tangent1End: CGPoint(x: maxX, y: minY), tangent2End: CGPoint(x: maxX - r, y: minY), radius: r)
        p.addLine(to: CGPoint(x: minX + r, y: minY))
        p.addArc(tangent1End: CGPoint(x: minX, y: minY), tangent2End: CGPoint(x: minX, y: minY + r), radius: r)
        p.addLine(to: CGPoint(x: minX, y: maxY - r))
        p.addArc(tangent1End: CGPoint(x: minX, y: maxY), tangent2End: CGPoint(x: minX + r, y: maxY), radius: r)
        p.closeSubpath()
        return p
    }
}

/// Non-interactive optical hairline rim overlay tracing BOTH the rounded panel body and the
/// protruding triangular arrow as one continuous stroke with zero seam at the arrow base.
@MainActor
private final class PanelBorderOverlayView: NSView {
    private let rimLayer = CAShapeLayer()

    var borderEnabled: Bool = true {
        didSet { updateBorderPathAndColor() }
    }

    var warmPaperTint: Bool = false {
        didSet { updateBorderPathAndColor() }
    }

    var arrowCenterXInLocal: CGFloat? {
        didSet { updateBorderPathAndColor() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        rimLayer.fillColor = nil
        rimLayer.lineJoin = .round
        rimLayer.lineCap = .round
        layer?.addSublayer(rimLayer)
        updateBorderPathAndColor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rimLayer.frame = bounds
        CATransaction.commit()
        updateBorderPathAndColor()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorderPathAndColor()
    }

    func updateBorderPathAndColor() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        guard borderEnabled, bounds.width > 40, bounds.height > PopoverSilhouette.arrowHeight + 40 else {
            rimLayer.lineWidth = 0
            rimLayer.strokeColor = NSColor.clear.cgColor
            rimLayer.path = nil
            return
        }

        let inset: CGFloat = 0.35
        let bodyRect = CGRect(
            x: inset,
            y: inset,
            width: bounds.width - inset * 2,
            height: bounds.height - PopoverSilhouette.arrowHeight - inset * 2
        )
        rimLayer.path = PopoverSilhouette.path(
            bodyRect: bodyRect,
            cornerRadius: PopoverSilhouette.cornerRadius - inset,
            arrowCenterX: arrowCenterXInLocal,
            arrowWidth: PopoverSilhouette.arrowWidth,
            arrowHeight: PopoverSilhouette.arrowHeight - inset
        )

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        rimLayer.lineWidth = 0.75
        if warmPaperTint {
            rimLayer.strokeColor = isDark
                ? NSColor(srgbRed: 0.88, green: 0.78, blue: 0.64, alpha: 0.20).cgColor
                : NSColor(srgbRed: 0.45, green: 0.38, blue: 0.28, alpha: 0.18).cgColor
        } else {
            rimLayer.strokeColor = isDark
                ? NSColor.white.withAlphaComponent(0.20).cgColor
                : NSColor.black.withAlphaComponent(0.11).cgColor
        }
    }
}

/// Pure CoreGraphics surface finish rendered above `NSVisualEffectView` and clipped to the exact
/// unified popover silhouette: supports subtle gradient washes, precision 1pt top bevel highlights,
/// and ultra-restrained organic paper micro-grain for `Niche纸感` (`Niche Paper`).
@MainActor
private final class TactileSurfaceOverlayView: NSView {
    struct Style {
        var gradientColors: [NSColor] = [.clear]
        var innerTopHighlight: NSColor? = nil
        var paperGrainAlpha: CGFloat = 0
    }

    var silhouettePath: CGPath? {
        didSet { needsDisplay = true }
    }

    var style: Style = Style() {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext,
              let path = silhouettePath else { return }

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        if style.gradientColors.count >= 2, let grad = NSGradient(colors: style.gradientColors) {
            grad.draw(in: bounds, angle: -90)
        } else if let solid = style.gradientColors.first {
            solid.setFill()
            bounds.fill()
        }

        if style.paperGrainAlpha > 0, bounds.width > 40, bounds.height > 40 {
            ctx.setFillColor(NSColor(srgbRed: 0.36, green: 0.30, blue: 0.22, alpha: style.paperGrainAlpha).cgColor)
            var seed: UInt64 = 0x5EED1234
            let dotCount = min(420, max(160, Int((bounds.width * bounds.height) / 360.0)))
            for _ in 0..<dotCount {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let rx = CGFloat(seed & 0xFFFF) / 65535.0 * bounds.width
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let ry = CGFloat(seed & 0xFFFF) / 65535.0 * bounds.height
                ctx.fill(CGRect(x: rx, y: ry, width: 1.0, height: 1.0))
            }
        }

        if let hi = style.innerTopHighlight {
            ctx.saveGState()
            ctx.translateBy(x: 0, y: -0.9)
            ctx.addPath(path)
            ctx.setStrokeColor(hi.cgColor)
            ctx.setLineWidth(1.1)
            ctx.strokePath()
            ctx.restoreGState()
        }

        ctx.restoreGState()
    }
}

/// Non-interactive transparent geometry overlay tracking the exact screen bounds of the
/// protruding triangular popover arrow (drawn seamlessly by the unified glass/border/shadow layers).
@MainActor
final class TriggerPointerView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Dedicated child-`CALayer` exterior-only drop shadow renderer following the exact unified popover
/// silhouette (rounded body + protruding triangular arrow). Keeps interior alpha == 0 (never muddies
/// translucent Liquid Glass), keeps all outer borders clean, and releases its bitmap on `orderOut`.
@MainActor
private final class ExteriorRoundedShadowView: NSView {
    let padX: CGFloat
    let padTop: CGFloat
    let padBottom: CGFloat
    let arrowHeight: CGFloat

    private let shadowLayer = CALayer()
    private var lastRenderedSize: CGSize = .zero
    private var lastRenderedDark: Bool?
    private var lastRenderedArrowX: CGFloat? = .nan

    var shadowEnabled: Bool = true {
        didSet {
            if !shadowEnabled {
                clearShadowBitmap()
            } else {
                renderShadowIfNeeded(force: true)
            }
        }
    }

    var arrowCenterXInBody: CGFloat? {
        didSet {
            let changed: Bool
            switch (oldValue, arrowCenterXInBody) {
            case (nil, nil): changed = false
            case (let a?, let b?): changed = abs(a - b) >= 0.5
            default: changed = true
            }
            if changed {
                renderShadowIfNeeded(force: true)
            }
        }
    }

    init(padX: CGFloat, padTop: CGFloat, padBottom: CGFloat, arrowHeight: CGFloat) {
        self.padX = padX
        self.padTop = padTop
        self.padBottom = padBottom
        self.arrowHeight = arrowHeight
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        shadowLayer.backgroundColor = NSColor.clear.cgColor
        shadowLayer.contentsGravity = .resize
        layer?.addSublayer(shadowLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadowLayer.frame = bounds
        CATransaction.commit()
        renderShadowIfNeeded(force: false)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        renderShadowIfNeeded(force: true)
    }

    func clearShadowBitmap() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadowLayer.contents = nil
        CATransaction.commit()
        lastRenderedSize = .zero
        lastRenderedDark = nil
        lastRenderedArrowX = .nan
    }

    func renderShadowIfNeeded(force: Bool) {
        guard shadowEnabled else {
            clearShadowBitmap()
            return
        }
        let w = bounds.width
        let h = bounds.height
        let bodyW = w - padX * 2
        let bodyH = h - padTop - padBottom - arrowHeight
        guard bodyW > PopoverSilhouette.cornerRadius * 2,
              bodyH > PopoverSilhouette.cornerRadius * 2 else { return }

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let sameArrow: Bool = {
            switch (lastRenderedArrowX, arrowCenterXInBody) {
            case (nil, nil): return true
            case (let a?, let b?): return !a.isNaN && abs(a - b) < 0.5
            default: return false
            }
        }()
        if !force,
           abs(lastRenderedSize.width - w) < 0.5,
           abs(lastRenderedSize.height - h) < 0.5,
           lastRenderedDark == isDark,
           sameArrow,
           shadowLayer.contents != nil {
            return
        }

        let scale: CGFloat = 2.0
        let pxW = Int((w * scale).rounded(.up))
        let pxH = Int((h * scale).rounded(.up))
        guard pxW > 0, pxH > 0 else { return }

        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: pxW * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return
        }

        ctx.scaleBy(x: scale, y: scale)
        let fullRect = CGRect(x: 0, y: 0, width: w, height: h)
        let bodyRect = CGRect(x: padX, y: padBottom, width: bodyW, height: bodyH)
        let silhouette = PopoverSilhouette.path(
            bodyRect: bodyRect,
            cornerRadius: PopoverSilhouette.cornerRadius,
            arrowCenterX: arrowCenterXInBody.map { padX + $0 },
            arrowWidth: PopoverSilhouette.arrowWidth,
            arrowHeight: arrowHeight
        )

        let exteriorClip = CGMutablePath()
        exteriorClip.addRect(fullRect)
        exteriorClip.addPath(silhouette)
        ctx.addPath(exteriorClip)
        ctx.clip(using: .evenOdd)

        let opaqueBlack = CGColor(red: 0, green: 0, blue: 0, alpha: 1)

        // Layer 1: Wide airy macOS popover drop shadow (FanBar-level depth)
        ctx.setShadow(
            offset: CGSize(width: 0, height: -10),
            blur: 32,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: isDark ? 0.56 : 0.30)
        )
        ctx.addPath(silhouette)
        ctx.setFillColor(opaqueBlack)
        ctx.fillPath()

        // Layer 2: Soft omnidirectional perimeter halo (wraps left/right/top & arrow cleanly)
        ctx.setShadow(
            offset: CGSize(width: 0, height: -3),
            blur: 14,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: isDark ? 0.34 : 0.18)
        )
        ctx.addPath(silhouette)
        ctx.fillPath()

        // Layer 3: Subtle tight contact edge shadow
        ctx.setShadow(
            offset: CGSize(width: 0, height: -1),
            blur: 3.5,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: isDark ? 0.24 : 0.12)
        )
        ctx.addPath(silhouette)
        ctx.fillPath()

        guard let cg = ctx.makeImage() else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadowLayer.contentsScale = scale
        shadowLayer.contents = cg
        shadowLayer.frame = bounds
        CATransaction.commit()

        lastRenderedSize = bounds.size
        lastRenderedDark = isDark
        lastRenderedArrowX = arrowCenterXInBody
    }
}

/// Pure AppKit borderless floating popover panel with a seamless **protruding triangular arrow**
/// and 3 rock-solid 100% public AppKit surface materials (`NSVisualEffectView(state: .active)` —
/// zero key-window transparency jump, consistent across macOS 15–27):
/// - **跟随系统 (`.auto`)**: Adapts to macOS transparency/Reduce Transparency with a strict readability floor.
/// - **经典磨砂 (`.clear`)**: Classic macOS `.popover` frosted glass + subtle optical top sheen.
/// - **极简纯色 (`.tinted`)**: Clean minimalist opaque card (porcelain Light / carbon Dark).
@MainActor
public final class AlcovePanel: NSPanel {
    /// Window level placed strictly below `NSStatusWindowLevel` (25) and `NSPopUpMenuWindowLevel` (101),
    /// while staying well above normal desktop windows (0), floating panels (3), and the Dock (20).
    /// This guarantees macOS menu bar items, standard menus, and status-level app popovers
    /// (`FanBar`, `Maccy`, `流量喵`, etc.) always render ABOVE Niche from the very first frame.
    public static let restingWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) - 1)

    public private(set) var activeMaterialName: String = "NSVisualEffectView"
    public private(set) var currentGlassTheme: GlassThemeStyle = .auto
    public private(set) var panelBorderEnabled: Bool = true
    public private(set) var panelShadowEnabled: Bool = true
    public var reduceMotionEnabled: Bool = false
    public private(set) var isEffectivelyVisible: Bool = false

    public var isInternalDragActive: Bool = false
    public var shouldSuppressOutsideDismiss: (() -> Bool)?
    public var triggerExclusionFrameProvider: (() -> CGRect?)?
    public var onDismissRequested: (() -> Void)?
    public var onEscapeDuringDrag: (() -> Void)?
    public var onLegibilityPaletteChanged: ((AlcoveLegibilityPalette) -> Void)?

    private var visibilityGeneration: UInt64 = 0
    private var yieldedPopupWindowID: CGWindowID?

    private let shadowPadX: CGFloat = 44
    private let shadowPadTop: CGFloat = 4
    private let shadowPadBottom: CGFloat = 52
    private let arrowHeight: CGFloat = PopoverSilhouette.arrowHeight
    private let arrowWidth: CGFloat = PopoverSilhouette.arrowWidth

    private let pointer = TriggerPointerView(
        frame: NSRect(x: 0, y: 0, width: PopoverSilhouette.arrowWidth, height: PopoverSilhouette.arrowHeight)
    )
    private var pointerCenter: NSLayoutConstraint!
    private var currentArrowCenterXInBody: CGFloat?

    private let embeddedChildView: NSView
    private var surfaceContainer: NSView!
    private var glassSurfaceView: AnyObject?
    private var glassMaskLayer: CAShapeLayer?
    private var clearReadabilityScrim: NSView?
    private var visualEffectView: NSVisualEffectView?
    private var tactileSurfaceView: TactileSurfaceOverlayView?
    private var activeSurfaceKind: SurfaceKind?
    private var shadowView: ExteriorRoundedShadowView?
    private var borderOverlayView: PanelBorderOverlayView?
    private var backdropLumaOverride: Bool?
    private var lumaProbeTask: Task<Void, Never>?
    private weak var observedAlcoveVC: AlcoveViewController?

    private enum SurfaceKind {
        case liquidGlass
        case visualEffect
    }

    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private nonisolated(unsafe) var accessibilityObserver: NSObjectProtocol?
    private nonisolated(unsafe) var themeObserver: NSObjectProtocol?

    public init(contentViewController: NSViewController) {
        let childView = contentViewController.view
        childView.translatesAutoresizingMaskIntoConstraints = false
        childView.wantsLayer = true
        childView.layer?.cornerRadius = PopoverSilhouette.cornerRadius
        childView.layer?.cornerCurve = .continuous
        childView.layer?.masksToBounds = true
        self.embeddedChildView = childView
        self.observedAlcoveVC = contentViewController as? AlcoveViewController

        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 400),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        level = Self.restingWindowLevel
        // `.stationary` (instead of `.transient`) keeps Niche unaffected by Exposé / "Click wallpaper to
        // reveal desktop" (Show Desktop) on macOS 14–27 so clicking Niche while viewing the desktop always opens!
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none

        self.contentView = makeWrapperView()

        installSystemGlassObservers()
        applyGlassTheme(.auto)
    }

    deinit {
        if let accessibilityObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver)
        }
        if let themeObserver {
            DistributedNotificationCenter.default().removeObserver(themeObserver)
        }
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }

    /// Exact visible rounded panel body frame in AppKit screen coordinates (excluding transparent shadow
    /// bleed and protruding upward arrow tip).
    public var visibleGlassFrameInScreen: NSRect {
        NSRect(
            x: frame.minX + shadowPadX,
            y: frame.minY + shadowPadBottom,
            width: max(0, frame.width - shadowPadX * 2),
            height: max(0, frame.height - shadowPadTop - shadowPadBottom - arrowHeight)
        )
    }

    public func currentLegibilityPalette() -> AlcoveLegibilityPalette {
        AlcoveLegibilityPalette.resolve(
            theme: currentGlassTheme,
            systemAppearance: effectiveAppearance,
            darkBackdropOverride: backdropLumaOverride
        )
    }

    public func applyPanelChrome(borderEnabled: Bool, shadowEnabled: Bool) {
        panelBorderEnabled = borderEnabled
        panelShadowEnabled = shadowEnabled
        borderOverlayView?.borderEnabled = borderEnabled
        shadowView?.shadowEnabled = shadowEnabled
    }

    public func applyGlassTheme(_ theme: GlassThemeStyle) {
        currentGlassTheme = theme
        backdropLumaOverride = nil
        lumaProbeTask?.cancel()
        lumaProbeTask = nil

        let reduceTrans = SystemGlassEnvironment.reduceTransparency
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        // Use 100% public `NSVisualEffectView(state: .active)` + pure CoreGraphics tactile finish across
        // all 3 materials so:
        // 1. Clicking inside the panel NEVER causes a key-window transparency jump.
        // 2. `跟随系统` clearly steps across `.hudWindow` (0%) → `.popover` (50%) → `.menu` (100%) → Solid.
        // 3. `Niche纸感` delivers warm parchment Light / walnut charcoal Dark paper craft.
        // 4. `极简纯色` delivers zero-distraction porcelain Light / carbon Dark solid cards.
        mountVisualEffectSurface()
        borderOverlayView?.warmPaperTint = (theme == .clear)

        switch theme {
        case .auto:
            if reduceTrans {
                let solid = isDark
                    ? NSColor(srgbRed: 0.105, green: 0.11, blue: 0.125, alpha: 0.985)
                    : NSColor(srgbRed: 0.958, green: 0.962, blue: 0.974, alpha: 0.985)
                configureVisualEffect(
                    material: .windowBackground,
                    style: TactileSurfaceOverlayView.Style(gradientColors: [solid])
                )
                activeMaterialName = "NSVisualEffectView (Auto · Reduce Transparency)"
            } else {
                let sysTint = min(max(SystemGlassEnvironment.currentSystemTintAmount() ?? 0.5, 0.0), 1.0)
                let pct = Int((sysTint * 100.0).rounded())
                if sysTint < 0.25 {
                    // System 0% (Clear tier) — airy `.hudWindow` with readability floor & bright top edge
                    let grad = isDark
                        ? [NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 0.36), NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.42)]
                        : [NSColor(srgbRed: 0.92, green: 0.935, blue: 0.96, alpha: 0.34), NSColor(srgbRed: 0.93, green: 0.94, blue: 0.965, alpha: 0.38)]
                    let hi = NSColor.white.withAlphaComponent(isDark ? 0.28 : 0.85)
                    configureVisualEffect(
                        material: .hudWindow,
                        style: TactileSurfaceOverlayView.Style(gradientColors: grad, innerTopHighlight: hi)
                    )
                    activeMaterialName = "NSVisualEffectView (Auto · Clear Tier \(pct)%)"
                } else if sysTint < 0.70 {
                    // System 50% (Balanced tier) — classic `.popover` soft frost
                    let grad = isDark
                        ? [NSColor(srgbRed: 0.10, green: 0.105, blue: 0.12, alpha: 0.58), NSColor(srgbRed: 0.095, green: 0.10, blue: 0.115, alpha: 0.62)]
                        : [NSColor(srgbRed: 0.94, green: 0.948, blue: 0.965, alpha: 0.56), NSColor(srgbRed: 0.94, green: 0.948, blue: 0.965, alpha: 0.60)]
                    let hi = NSColor.white.withAlphaComponent(isDark ? 0.18 : 0.65)
                    configureVisualEffect(
                        material: .popover,
                        style: TactileSurfaceOverlayView.Style(gradientColors: grad, innerTopHighlight: hi)
                    )
                    activeMaterialName = "NSVisualEffectView (Auto · Balanced Tier \(pct)%)"
                } else {
                    // System 100% (Tinted/Frosted tier) — deep `.menu` creamy blur
                    let grad = isDark
                        ? [NSColor(srgbRed: 0.10, green: 0.102, blue: 0.112, alpha: 0.86), NSColor(srgbRed: 0.095, green: 0.098, blue: 0.108, alpha: 0.88)]
                        : [NSColor(srgbRed: 0.95, green: 0.955, blue: 0.968, alpha: 0.84), NSColor(srgbRed: 0.95, green: 0.955, blue: 0.968, alpha: 0.86)]
                    let hi = NSColor.white.withAlphaComponent(isDark ? 0.14 : 0.45)
                    configureVisualEffect(
                        material: .menu,
                        style: TactileSurfaceOverlayView.Style(gradientColors: grad, innerTopHighlight: hi)
                    )
                    activeMaterialName = "NSVisualEffectView (Auto · Frosted Tier \(pct)%)"
                }
            }

        case .clear:
            // 纸感 (Paper · Option A): Warm parchment Light / Walnut charcoal Dark + fine paper grain
            let grad = isDark
                ? [
                    NSColor(srgbRed: 0.135, green: 0.122, blue: 0.108, alpha: 0.88),
                    NSColor(srgbRed: 0.100, green: 0.090, blue: 0.080, alpha: 0.92)
                ]
                : [
                    NSColor(srgbRed: 0.968, green: 0.952, blue: 0.922, alpha: 0.88),
                    NSColor(srgbRed: 0.945, green: 0.928, blue: 0.892, alpha: 0.90)
                ]
            let hi = isDark
                ? NSColor(srgbRed: 0.92, green: 0.84, blue: 0.72, alpha: 0.16)
                : NSColor.white.withAlphaComponent(0.75)
            configureVisualEffect(
                material: .popover,
                style: TactileSurfaceOverlayView.Style(
                    gradientColors: grad,
                    innerTopHighlight: hi,
                    paperGrainAlpha: isDark ? 0.0 : 0.020
                )
            )
            activeMaterialName = "NSVisualEffectView (Paper)"

        case .glass:
            // 玻璃 (Glass): standalone System-0% airy `.hudWindow` translucent tier with readability floor
            let grad = isDark
                ? [NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 0.36), NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.42)]
                : [NSColor(srgbRed: 0.92, green: 0.935, blue: 0.96, alpha: 0.34), NSColor(srgbRed: 0.93, green: 0.94, blue: 0.965, alpha: 0.38)]
            let hi = NSColor.white.withAlphaComponent(isDark ? 0.28 : 0.85)
            configureVisualEffect(
                material: .hudWindow,
                style: TactileSurfaceOverlayView.Style(gradientColors: grad, innerTopHighlight: hi)
            )
            activeMaterialName = "NSVisualEffectView (Glass)"

        case .tinted:
            // 纯色 (Solid · Option 5): porcelain paper-white Light / carbon graphite Dark
            let solid = isDark
                ? NSColor(srgbRed: 0.105, green: 0.11, blue: 0.125, alpha: 0.985)
                : NSColor(srgbRed: 0.958, green: 0.962, blue: 0.974, alpha: 0.985)
            configureVisualEffect(
                material: .windowBackground,
                style: TactileSurfaceOverlayView.Style(gradientColors: [solid])
            )
            activeMaterialName = "NSVisualEffectView (Solid)"
        }

        updateSurfaceSilhouetteMask()
        notifyLegibilityPalette()
    }

    private func notifyLegibilityPalette() {
        let palette = currentLegibilityPalette()
        observedAlcoveVC?.applyLegibilityPalette(palette)
        onLegibilityPaletteChanged?(palette)
    }

    private func scheduleClearGlassLuminanceProbe(for glassFrame: NSRect) {
        lumaProbeTask?.cancel()
        lumaProbeTask = nil
        backdropLumaOverride = nil
        notifyLegibilityPalette()
    }

    private func makeWrapperView() -> NSView {
        let wrapper = SilhouetteObservingWrapperView(
            onLayoutChanged: { [weak self] in
                self?.updateSurfaceSilhouetteMask()
            },
            onAppearanceChanged: { [weak self] in
                guard let self else { return }
                self.applyGlassTheme(self.currentGlassTheme)
            }
        )
        wrapper.wantsLayer = true
        wrapper.layer?.backgroundColor = NSColor.clear.cgColor

        let extShadow = ExteriorRoundedShadowView(
            padX: shadowPadX,
            padTop: shadowPadTop,
            padBottom: shadowPadBottom,
            arrowHeight: arrowHeight
        )
        extShadow.translatesAutoresizingMaskIntoConstraints = false
        extShadow.shadowEnabled = panelShadowEnabled
        self.shadowView = extShadow
        wrapper.addSubview(extShadow)

        // Surface container covers the rounded body PLUS the `arrowHeight` headroom above it
        let host = NSView()
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        host.translatesAutoresizingMaskIntoConstraints = false
        self.surfaceContainer = host
        wrapper.addSubview(host)

        let rim = PanelBorderOverlayView()
        rim.translatesAutoresizingMaskIntoConstraints = false
        rim.borderEnabled = panelBorderEnabled
        self.borderOverlayView = rim
        wrapper.addSubview(rim)

        pointer.isHidden = true
        pointer.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(pointer)
        pointerCenter = pointer.centerXAnchor.constraint(equalTo: wrapper.leadingAnchor)

        NSLayoutConstraint.activate([
            pointerCenter,
            pointer.widthAnchor.constraint(equalToConstant: arrowWidth),
            pointer.heightAnchor.constraint(equalToConstant: arrowHeight),
            pointer.topAnchor.constraint(equalTo: host.topAnchor),

            extShadow.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor),
            extShadow.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor),
            extShadow.topAnchor.constraint(equalTo: wrapper.topAnchor),
            extShadow.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),

            host.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: shadowPadX),
            host.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -shadowPadX),
            host.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: shadowPadTop),
            host.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -shadowPadBottom),

            rim.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            rim.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            rim.topAnchor.constraint(equalTo: host.topAnchor),
            rim.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])

        return wrapper
    }

    @available(macOS 26.0, *)
    private func mountLiquidGlassSurface() {
        if activeSurfaceKind == .liquidGlass, glassSurfaceView != nil {
            return
        }
        detachActiveSurface()

        // Zero cornerRadius on NSGlassEffectView so our unified `CAShapeLayer` mask cleanly sculpts
        // BOTH the 18pt rounded corners AND the protruding triangular popover arrow in real Liquid Glass!
        let glass = NSGlassEffectView()
        glass.style = .regular
        glass.cornerRadius = 0
        glass.wantsLayer = true
        glass.translatesAutoresizingMaskIntoConstraints = false
        if #available(macOS 27.0, *) {
            glass.effectIsInteractive = false
        }

        let maskLayer = CAShapeLayer()
        glass.layer?.mask = maskLayer
        self.glassMaskLayer = maskLayer

        let contentHolder = NSView()
        contentHolder.translatesAutoresizingMaskIntoConstraints = false
        contentHolder.wantsLayer = true
        contentHolder.layer?.backgroundColor = NSColor.clear.cgColor

        let scrim = NSView()
        scrim.wantsLayer = true
        scrim.layer?.backgroundColor = NSColor.clear.cgColor
        scrim.translatesAutoresizingMaskIntoConstraints = false
        contentHolder.addSubview(scrim)
        contentHolder.addSubview(embeddedChildView)

        NSLayoutConstraint.activate([
            scrim.leadingAnchor.constraint(equalTo: contentHolder.leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: contentHolder.trailingAnchor),
            scrim.topAnchor.constraint(equalTo: contentHolder.topAnchor),
            scrim.bottomAnchor.constraint(equalTo: contentHolder.bottomAnchor),

            embeddedChildView.leadingAnchor.constraint(equalTo: contentHolder.leadingAnchor),
            embeddedChildView.trailingAnchor.constraint(equalTo: contentHolder.trailingAnchor),
            embeddedChildView.topAnchor.constraint(equalTo: contentHolder.topAnchor, constant: arrowHeight),
            embeddedChildView.bottomAnchor.constraint(equalTo: contentHolder.bottomAnchor)
        ])

        glass.contentView = contentHolder
        surfaceContainer.addSubview(glass)
        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo: surfaceContainer.leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: surfaceContainer.trailingAnchor),
            glass.topAnchor.constraint(equalTo: surfaceContainer.topAnchor),
            glass.bottomAnchor.constraint(equalTo: surfaceContainer.bottomAnchor)
        ])

        glassSurfaceView = glass
        clearReadabilityScrim = scrim
        activeSurfaceKind = .liquidGlass
        updateSurfaceSilhouetteMask()
    }

    private func mountVisualEffectSurface() {
        if activeSurfaceKind == .visualEffect, visualEffectView != nil {
            return
        }
        detachActiveSurface()

        let visual = NSVisualEffectView()
        visual.material = .popover
        visual.blendingMode = .behindWindow
        visual.state = .active
        visual.wantsLayer = true
        visual.translatesAutoresizingMaskIntoConstraints = false

        let tactile = TactileSurfaceOverlayView()
        tactile.translatesAutoresizingMaskIntoConstraints = false

        visual.addSubview(tactile)
        visual.addSubview(embeddedChildView)
        surfaceContainer.addSubview(visual)

        NSLayoutConstraint.activate([
            visual.leadingAnchor.constraint(equalTo: surfaceContainer.leadingAnchor),
            visual.trailingAnchor.constraint(equalTo: surfaceContainer.trailingAnchor),
            visual.topAnchor.constraint(equalTo: surfaceContainer.topAnchor),
            visual.bottomAnchor.constraint(equalTo: surfaceContainer.bottomAnchor),

            tactile.leadingAnchor.constraint(equalTo: visual.leadingAnchor),
            tactile.trailingAnchor.constraint(equalTo: visual.trailingAnchor),
            tactile.topAnchor.constraint(equalTo: visual.topAnchor),
            tactile.bottomAnchor.constraint(equalTo: visual.bottomAnchor),

            embeddedChildView.leadingAnchor.constraint(equalTo: visual.leadingAnchor),
            embeddedChildView.trailingAnchor.constraint(equalTo: visual.trailingAnchor),
            embeddedChildView.topAnchor.constraint(equalTo: visual.topAnchor, constant: arrowHeight),
            embeddedChildView.bottomAnchor.constraint(equalTo: visual.bottomAnchor)
        ])

        visualEffectView = visual
        tactileSurfaceView = tactile
        activeSurfaceKind = .visualEffect
        updateSurfaceSilhouetteMask()
    }

    private func detachActiveSurface() {
        lumaProbeTask?.cancel()
        lumaProbeTask = nil
        embeddedChildView.removeFromSuperview()

        if #available(macOS 26.0, *), let glass = glassSurfaceView as? NSGlassEffectView {
            glass.layer?.mask = nil
            glass.contentView = nil
            glass.removeFromSuperview()
            glassSurfaceView = nil
            glassMaskLayer = nil
        }
        clearReadabilityScrim?.removeFromSuperview()
        clearReadabilityScrim = nil

        if let visual = visualEffectView {
            visual.maskImage = nil
            tactileSurfaceView?.removeFromSuperview()
            tactileSurfaceView = nil
            visual.removeFromSuperview()
            visualEffectView = nil
        }
        activeSurfaceKind = nil
    }

    private func configureVisualEffect(material: NSVisualEffectView.Material, style: TactileSurfaceOverlayView.Style) {
        guard let visual = visualEffectView else { return }
        visual.material = material
        visual.state = .active
        tactileSurfaceView?.style = style
    }

    /// Synchronizes the exact unified protruding-triangle `CGPath` across the glass mask,
    /// `NSVisualEffectView.maskImage`, hairline border stroke, and exterior drop shadow.
    private func updateSurfaceSilhouetteMask() {
        let hostSize = surfaceContainer.bounds.size
        guard hostSize.width > 40, hostSize.height > arrowHeight + 40 else { return }

        let localBodyRect = CGRect(
            x: 0,
            y: 0,
            width: hostSize.width,
            height: hostSize.height - arrowHeight
        )
        let silhouette = PopoverSilhouette.path(
            bodyRect: localBodyRect,
            cornerRadius: PopoverSilhouette.cornerRadius,
            arrowCenterX: currentArrowCenterXInBody,
            arrowWidth: arrowWidth,
            arrowHeight: arrowHeight
        )

        if let maskLayer = glassMaskLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            maskLayer.frame = CGRect(origin: .zero, size: hostSize)
            maskLayer.path = silhouette
            CATransaction.commit()
        }

        tactileSurfaceView?.silhouettePath = silhouette

        if let visual = visualEffectView {
            let maskImg = NSImage(size: hostSize, flipped: false) { _ in
                if let ctx = NSGraphicsContext.current?.cgContext {
                    ctx.addPath(silhouette)
                    ctx.setFillColor(NSColor.black.cgColor)
                    ctx.fillPath()
                }
                return true
            }
            visual.maskImage = maskImg
        }

        borderOverlayView?.arrowCenterXInLocal = currentArrowCenterXInBody
        shadowView?.arrowCenterXInBody = currentArrowCenterXInBody
    }

    private func installSystemGlassObservers() {
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.applyGlassTheme(self.currentGlassTheme)
            }
        }
        themeObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.applyGlassTheme(self.currentGlassTheme)
            }
        }
    }

    public func showAnchored(below triggerFrame: CGRect?, preferredSize: NSSize) {
        visibilityGeneration &+= 1
        isEffectivelyVisible = true
        yieldedPopupWindowID = nil
        level = Self.restingWindowLevel
        visualEffectView?.state = .active
        applyGlassTheme(currentGlassTheme)

        let finalFrame = anchoredFrame(below: triggerFrame, preferredSize: preferredSize)
        alignPointer(to: triggerFrame, panelFrame: finalFrame)
        let finalGlassFrame = NSRect(
            x: finalFrame.minX + shadowPadX,
            y: finalFrame.minY + shadowPadBottom,
            width: max(0, finalFrame.width - shadowPadX * 2),
            height: max(0, finalFrame.height - shadowPadTop - shadowPadBottom - arrowHeight)
        )

        if reduceMotionEnabled {
            setFrame(finalFrame, display: true)
            contentView?.layoutSubtreeIfNeeded()
            updateSurfaceSilhouetteMask()
            shadowView?.renderShadowIfNeeded(force: true)
            alphaValue = 1.0
            orderFrontRegardless()
            scheduleClearGlassLuminanceProbe(for: finalGlassFrame)
            installDismissMonitors()
            return
        }

        let startFrame = NSRect(
            x: finalFrame.origin.x,
            y: finalFrame.origin.y + 7,
            width: finalFrame.width,
            height: finalFrame.height
        )

        setFrame(startFrame, display: false)
        contentView?.layoutSubtreeIfNeeded()
        updateSurfaceSilhouetteMask()
        shadowView?.renderShadowIfNeeded(force: true)
        alphaValue = 0.0
        orderFrontRegardless()

        scheduleClearGlassLuminanceProbe(for: finalGlassFrame)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            self.animator().setFrame(finalFrame, display: true)
            self.animator().alphaValue = 1.0
        }

        installDismissMonitors()
    }

    public func updateSizeAnchored(below triggerFrame: CGRect?, preferredSize: NSSize, animated: Bool = true) {
        guard isEffectivelyVisible else { return }
        let targetFrame = anchoredFrame(below: triggerFrame, preferredSize: preferredSize)
        alignPointer(to: triggerFrame, panelFrame: targetFrame)
        if animated && !reduceMotionEnabled {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                self.animator().setFrame(targetFrame, display: true)
            }
        } else {
            setFrame(targetFrame, display: true)
            contentView?.layoutSubtreeIfNeeded()
            updateSurfaceSilhouetteMask()
            shadowView?.renderShadowIfNeeded(force: false)
        }
    }

    /// Yields Niche strictly behind an opened third-party app popover/panel whose own window level
    /// is at or below Niche's resting level (e.g. Tauri `CC Switch` at level 5, floating level 3, or normal level 0).
    /// Setting Niche strictly to `layer - 1` guarantees WindowServer keeps the app's popup on TOP of Niche
    /// across different processes (whereas equal `level == layer` allowed NSPanel to stay above it).
    public func yieldBelowWindow(_ windowID: CGWindowID?, layer: Int?) {
        guard isEffectivelyVisible, let layer else { return }
        if layer <= Self.restingWindowLevel.rawValue {
            yieldedPopupWindowID = windowID
            let yieldedLevel = Self.yieldedWindowLevel(forPopupLayer: layer)
            level = NSWindow.Level(rawValue: yieldedLevel)
            if let windowID, windowID != 0 {
                order(.below, relativeTo: Int(windowID))
            }
        }
    }

    public static func yieldedWindowLevel(forPopupLayer layer: Int) -> Int {
        min(Self.restingWindowLevel.rawValue, layer - 1)
    }

    /// Restores Niche's normal floating level (`statusWindow - 1`) once the yielded app popover closes.
    /// When `closedWindowID` is supplied, ignores stale close events belonging to an older popup so
    /// back-to-back clicks never snap Niche on top of a newer open popup.
    public func restoreRestingLevel(ifYieldedBelow closedWindowID: CGWindowID? = nil) {
        if let closedWindowID, let activeYieldID = yieldedPopupWindowID, activeYieldID != closedWindowID {
            return
        }
        yieldedPopupWindowID = nil
        level = Self.restingWindowLevel
    }

    public func hideAnimated() {
        visibilityGeneration &+= 1
        let gen = visibilityGeneration
        isEffectivelyVisible = false
        yieldedPopupWindowID = nil
        removeDismissMonitors()
        lumaProbeTask?.cancel()
        lumaProbeTask = nil
        guard isVisible else {
            releaseIdleSurfaceMemory()
            return
        }
        if reduceMotionEnabled {
            alphaValue = 0.0
            orderOut(nil)
            releaseIdleSurfaceMemory()
            return
        }
        let target = NSRect(
            x: frame.origin.x,
            y: frame.origin.y + 5,
            width: frame.width,
            height: frame.height
        )
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            self.animator().setFrame(target, display: true)
            self.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.visibilityGeneration == gen else { return }
                self.orderOut(nil)
                self.releaseIdleSurfaceMemory()
            }
        })
    }

    /// Releases off-screen shadow bitmap, blur mask image, and WindowServer active blur buffer while idle.
    private func releaseIdleSurfaceMemory() {
        shadowView?.clearShadowBitmap()
        visualEffectView?.maskImage = nil
        visualEffectView?.state = .inactive
    }

    /// Aligns the protruding triangular popover arrow directly beneath `trigger.midX` in screen space,
    /// including when a wide panel is clamped to the left or right display edge.
    public func alignPointer(to trigger: CGRect?, panelFrame: CGRect? = nil) {
        let target = panelFrame ?? frame
        guard let trigger, !trigger.isEmpty, trigger.midX >= target.minX, trigger.midX <= target.maxX else {
            pointer.isHidden = true
            currentArrowCenterXInBody = nil
            updateSurfaceSilhouetteMask()
            return
        }
        let bodyW = max(0, target.width - shadowPadX * 2)
        let edgeInset = PopoverSilhouette.cornerRadius + arrowWidth * 0.5 + 5
        let clampedInBody = min(max(trigger.midX - (target.minX + shadowPadX), edgeInset), max(edgeInset, bodyW - edgeInset))
        pointerCenter.constant = shadowPadX + clampedInBody
        pointer.isHidden = false
        currentArrowCenterXInBody = clampedInBody
        updateSurfaceSilhouetteMask()
    }

    private func anchoredFrame(below triggerFrame: CGRect?, preferredSize: NSSize) -> NSRect {
        let screen = screenContaining(triggerFrame) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let full = screen?.frame ?? visible

        let bodyW = min(preferredSize.width, visible.width - 24)
        let bodyH = min(preferredSize.height, visible.height - 32 - arrowHeight)

        let anchorCenterX = triggerFrame?.midX ?? (full.maxX - bodyW / 2 - 16)
        let clampedBodyX = min(max(anchorCenterX - bodyW / 2, visible.minX + 10), visible.maxX - bodyW - 10)
        // Arrow tip sits 4pt cleanly below the menu bar (panel top edge never enters menu bar!)
        let arrowApexY = (triggerFrame?.minY ?? visible.maxY) - shadowPadTop
        let bodyTopY = arrowApexY - arrowHeight
        let bodyBottomY = bodyTopY - bodyH

        return NSRect(
            x: clampedBodyX - shadowPadX,
            y: bodyBottomY - shadowPadBottom,
            width: bodyW + shadowPadX * 2,
            height: bodyH + arrowHeight + shadowPadTop + shadowPadBottom
        )
    }

    private func screenContaining(_ rect: CGRect?) -> NSScreen? {
        MenuBarGeometry.screenContaining(rect, fallbackCursor: NSEvent.mouseLocation)
    }

    // AppKit can deliver the key that cancelled a tracking NSMenu to the
    // panel after popUp returns. Compare event times so a second Esc still works.
    private var menuCancelledAt: TimeInterval = 0

    func menuDidCancel(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        menuCancelledAt = time
    }

    func shouldDismissForEscape(at timestamp: TimeInterval) -> Bool {
        timestamp > menuCancelledAt
    }

    /// Returns true when an external `mouseDown` at `point` should dismiss the panel.
    /// Excludes clicks inside the panel body/arrow AND clicks on Niche's own menu bar trigger icon
    /// (so clicking Niche's menu bar icon while open cleanly closes it on `mouseUp` instead of
    /// closing on `mouseDown` and immediately re-opening on `mouseUp`).
    public static func shouldDismissForOutsideClick(
        at point: NSPoint,
        activeHitRect: NSRect,
        triggerExclusionRect: CGRect?
    ) -> Bool {
        if activeHitRect.contains(point) {
            return false
        }
        if let trigger = triggerExclusionRect, !trigger.isEmpty, trigger.insetBy(dx: -4, dy: -4).contains(point) {
            return false
        }
        return true
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            // Ignore synthetic mouse events posted by Niche's own InvisibleClickPointer / CmdDragMover!
            if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == 0x4E49434845 {
                return
            }
            let isLeftDown = event.type == .leftMouseDown
            let hasCmd = event.modifierFlags.contains(.command)
            // Capture click location synchronously before hopping to MainActor so fast downward drags aren't misread.
            let clickLoc = NSEvent.mouseLocation
            Task { @MainActor in
                guard let self,
                      self.isEffectivelyVisible,
                      !self.isInternalDragActive,
                      !(self.shouldSuppressOutsideDismiss?() ?? false) else {
                    return
                }
                // Keep the alcove open the instant the user presses `⌘ + leftMouseDown` on
                // another menu bar icon (including auto-hidden menu bar & full-screen Spaces).
                if isLeftDown && hasCmd && MenuBarGeometry.isInLiveAppKitMenuBarBand(clickLoc, extraBottomMargin: 6) {
                    return
                }
                let activeHitRect = self.visibleGlassFrameInScreen.union(
                    NSRect(
                        x: self.visibleGlassFrameInScreen.minX,
                        y: self.visibleGlassFrameInScreen.maxY,
                        width: self.visibleGlassFrameInScreen.width,
                        height: self.arrowHeight
                    )
                )
                let triggerRect = self.triggerExclusionFrameProvider?()
                if Self.shouldDismissForOutsideClick(
                    at: clickLoc,
                    activeHitRect: activeHitRect,
                    triggerExclusionRect: triggerRect
                ) {
                    self.onDismissRequested?()
                }
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, let self {
                if self.isInternalDragActive {
                    self.onEscapeDuringDrag?()
                    return nil
                }
                if self.shouldSuppressOutsideDismiss?() == true { return event }
                if self.shouldDismissForEscape(at: event.timestamp) { self.onDismissRequested?() }
                return nil
            }
            return event
        }
    }

    private func removeDismissMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}

/// Thin wrapper view that re-syncs the unified protruding-arrow mask on resize and
/// refreshes surface tint/legibility immediately on macOS Light/Dark appearance switches.
@MainActor
private final class SilhouetteObservingWrapperView: NSView {
    private let onLayoutChanged: () -> Void
    private let onAppearanceChanged: () -> Void
    private var lastBoundsSize: CGSize = .zero

    init(onLayoutChanged: @escaping () -> Void, onAppearanceChanged: @escaping () -> Void) {
        self.onLayoutChanged = onLayoutChanged
        self.onAppearanceChanged = onAppearanceChanged
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func layout() {
        super.layout()
        if abs(bounds.width - lastBoundsSize.width) >= 0.5 || abs(bounds.height - lastBoundsSize.height) >= 0.5 {
            lastBoundsSize = bounds.size
            onLayoutChanged()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChanged()
    }
}
