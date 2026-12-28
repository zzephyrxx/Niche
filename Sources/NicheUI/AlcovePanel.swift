import AppKit
import CoreFoundation
import NicheCore
import NicheMenuBarEngine
import QuartzCore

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

    public static func localizedSummary() -> String {
        if reduceTransparency {
            return "已开启「降低透明度」· 自动切换高可读不透明材质"
        }
        guard #available(macOS 26.0, *) else {
            return "macOS 15 兼容模式 · 原生毛玻璃材质"
        }
        guard let tint = currentSystemTintAmount() else {
            return "系统原生交互液态玻璃"
        }
        let pct = Int((tint * 100.0).rounded())
        let level: String
        if tint < 0.25 {
            level = "清透"
        } else if tint < 0.65 {
            level = "均衡"
        } else {
            level = "柔雾"
        }
        return "系统液态玻璃：\(level)（强度 \(pct)%）"
    }
}

/// Adaptive high-legibility foreground typography & chrome tokens derived from BOTH the active
/// glass material AND the real sampled luminance behind the panel.
/// Solves washed-out / unreadable labels on ultra-clear and refractive Liquid Glass surfaces.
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
        backdrop: BackdropLuminanceMetrics?
    ) -> AlcoveLegibilityPalette {
        let systemDark = systemAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let sysTint = SystemGlassEnvironment.currentSystemTintAmount() ?? 0.5
        let isUltraClear = (theme == .clear) || (theme == .auto && sysTint < 0.25 && !SystemGlassEnvironment.reduceTransparency)
        let isRefractive = (theme == .regular)

        // For ultra-clear and refractive glass, trust the real sampled behind-panel luminance first!
        let darkSurface: Bool
        if (isUltraClear || isRefractive), let backdrop {
            darkSurface = backdrop.isDarkBackdrop
        } else {
            darkSurface = systemDark
        }

        if isUltraClear {
            // Maximum contrast + soft optical halo so text stays razor-sharp over busy/clear wallpapers
            if darkSurface {
                return AlcoveLegibilityPalette(
                    primaryInk: NSColor.white.withAlphaComponent(0.97),
                    secondaryInk: NSColor.white.withAlphaComponent(0.84),
                    tertiaryInk: NSColor.white.withAlphaComponent(0.72),
                    dividerColor: NSColor.white.withAlphaComponent(0.22),
                    hoverPillColor: NSColor.white.withAlphaComponent(0.16),
                    subtleWellColor: NSColor.black.withAlphaComponent(0.22),
                    usesTextHalo: true,
                    haloShadowColor: NSColor.black.withAlphaComponent(0.58),
                    haloBlurRadius: 3.5
                )
            } else {
                return AlcoveLegibilityPalette(
                    primaryInk: NSColor(srgbRed: 0.06, green: 0.07, blue: 0.09, alpha: 0.96),
                    secondaryInk: NSColor(srgbRed: 0.12, green: 0.14, blue: 0.18, alpha: 0.84),
                    tertiaryInk: NSColor(srgbRed: 0.18, green: 0.20, blue: 0.25, alpha: 0.72),
                    dividerColor: NSColor.black.withAlphaComponent(0.18),
                    hoverPillColor: NSColor.black.withAlphaComponent(0.10),
                    subtleWellColor: NSColor.white.withAlphaComponent(0.28),
                    usesTextHalo: true,
                    haloShadowColor: NSColor.white.withAlphaComponent(0.72),
                    haloBlurRadius: 3.2
                )
            }
        }

        if isRefractive {
            // Prismatic refractive glass with frosted center — crisp balanced ink + gentle optical halo
            if darkSurface {
                return AlcoveLegibilityPalette(
                    primaryInk: NSColor.white.withAlphaComponent(0.96),
                    secondaryInk: NSColor.white.withAlphaComponent(0.80),
                    tertiaryInk: NSColor.white.withAlphaComponent(0.66),
                    dividerColor: NSColor.white.withAlphaComponent(0.18),
                    hoverPillColor: NSColor.white.withAlphaComponent(0.14),
                    subtleWellColor: NSColor.white.withAlphaComponent(0.08),
                    usesTextHalo: true,
                    haloShadowColor: NSColor.black.withAlphaComponent(0.42),
                    haloBlurRadius: 2.5
                )
            } else {
                return AlcoveLegibilityPalette(
                    primaryInk: NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.95),
                    secondaryInk: NSColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: 0.80),
                    tertiaryInk: NSColor(srgbRed: 0.24, green: 0.27, blue: 0.32, alpha: 0.66),
                    dividerColor: NSColor.black.withAlphaComponent(0.14),
                    hoverPillColor: NSColor.black.withAlphaComponent(0.09),
                    subtleWellColor: NSColor.black.withAlphaComponent(0.055),
                    usesTextHalo: true,
                    haloShadowColor: NSColor.white.withAlphaComponent(0.60),
                    haloBlurRadius: 2.2
                )
            }
        }

        // Standard Adaptive Liquid Glass (.auto >= 25%) and Soft Matte Frost (.tinted)
        if darkSurface {
            return AlcoveLegibilityPalette(
                primaryInk: NSColor.white.withAlphaComponent(0.94),
                secondaryInk: NSColor.white.withAlphaComponent(0.72),
                tertiaryInk: NSColor.white.withAlphaComponent(0.56),
                dividerColor: NSColor.white.withAlphaComponent(0.12),
                hoverPillColor: NSColor.white.withAlphaComponent(0.11),
                subtleWellColor: NSColor.white.withAlphaComponent(0.06),
                usesTextHalo: false,
                haloShadowColor: .clear,
                haloBlurRadius: 0
            )
        } else {
            return AlcoveLegibilityPalette(
                primaryInk: NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 0.94),
                secondaryInk: NSColor(srgbRed: 0.22, green: 0.24, blue: 0.29, alpha: 0.76),
                tertiaryInk: NSColor(srgbRed: 0.32, green: 0.35, blue: 0.40, alpha: 0.60),
                dividerColor: NSColor.black.withAlphaComponent(0.095),
                hoverPillColor: NSColor.black.withAlphaComponent(0.075),
                subtleWellColor: NSColor.black.withAlphaComponent(0.045),
                usesTextHalo: false,
                haloShadowColor: .clear,
                haloBlurRadius: 0
            )
        }
    }
}

/// Non-interactive optical hairline rim overlay matching continuous rounded corners.
@MainActor
private final class PanelBorderOverlayView: NSView {
    var borderEnabled: Bool = true {
        didSet { updateBorder() }
    }
    var usePrismaticRim: Bool = false {
        didSet { updateBorder() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 20
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.clear.cgColor
        updateBorder()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    func updateBorder() {
        guard let layer else { return }
        guard borderEnabled else {
            layer.borderWidth = 0
            layer.borderColor = NSColor.clear.cgColor
            return
        }
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if usePrismaticRim {
            layer.borderWidth = 0.8
            layer.borderColor = NSColor.white.withAlphaComponent(isDark ? 0.38 : 0.56).cgColor
        } else {
            layer.borderWidth = 0.65
            layer.borderColor = isDark
                ? NSColor.white.withAlphaComponent(0.24).cgColor
                : NSColor.black.withAlphaComponent(0.10).cgColor
        }
    }
}

/// Hosts the live GPU-refracted rounded-rectangle Metal glass image on a dedicated child `CALayer`
/// so AppKit's display pass never clears it, layered seamlessly behind the panel content.
@MainActor
private final class RefractiveBackdropView: NSView {
    private let lensLayer = CALayer()
    private let fallbackSheenLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 20
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor

        fallbackSheenLayer.startPoint = CGPoint(x: 0.0, y: 1.0)
        fallbackSheenLayer.endPoint = CGPoint(x: 1.0, y: 0.0)
        fallbackSheenLayer.colors = [
            NSColor.white.withAlphaComponent(0.26).cgColor,
            NSColor(srgbRed: 0.72, green: 0.88, blue: 1.0, alpha: 0.08).cgColor,
            NSColor(srgbRed: 0.96, green: 0.80, blue: 1.0, alpha: 0.14).cgColor
        ]
        fallbackSheenLayer.opacity = 1.0
        layer?.addSublayer(fallbackSheenLayer)

        lensLayer.contentsGravity = .resize
        lensLayer.backgroundColor = NSColor.clear.cgColor
        lensLayer.opacity = 0.0
        layer?.addSublayer(lensLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fallbackSheenLayer.frame = bounds
        lensLayer.frame = bounds
        CATransaction.commit()
    }

    func setRefractedImage(_ cgImage: CGImage?, scale: CGFloat, animated: Bool) {
        if let cgImage {
            CATransaction.begin()
            CATransaction.setDisableActions(!animated)
            CATransaction.setAnimationDuration(0.10)
            lensLayer.contentsScale = scale
            lensLayer.contents = cgImage
            lensLayer.opacity = 1.0
            fallbackSheenLayer.opacity = 0.0
            CATransaction.commit()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            lensLayer.contents = nil
            lensLayer.opacity = 0.0
            fallbackSheenLayer.opacity = 1.0
            CATransaction.commit()
        }
    }
}

/// Dedicated child-`CALayer` exterior-only rounded drop shadow renderer.
/// Uses a child `CALayer` (so AppKit's backing display pass NEVER overwrites `.contents`) and
/// renders an exact-size 2× Retina even-odd knockout shadow around `glassRect` ONLY while visible:
/// 1. ZERO dark shadow muddying translucent Liquid Glass interiors (even-odd hole punch)
/// 2. ZERO hard rectangular window clipping edge (verified `0` alpha on all 4 outer borders)
/// 3. Clearly visible, sculpted 3-layer macOS popover shadow wrapping all 4 sides + soft bottom depth
/// 4. Cleared on `orderOut` so idle RAM stays minimal!
@MainActor
private final class ExteriorRoundedShadowView: NSView {
    let padX: CGFloat
    let padTop: CGFloat
    let padBottom: CGFloat
    let cornerRadius: CGFloat = 20

    private let shadowLayer = CALayer()
    private var lastRenderedSize: CGSize = .zero
    private var lastRenderedDark: Bool?

    var shadowEnabled: Bool = true {
        didSet {
            if !shadowEnabled {
                clearShadowBitmap()
            } else {
                renderShadowIfNeeded(force: true)
            }
        }
    }

    init(padX: CGFloat, padTop: CGFloat, padBottom: CGFloat) {
        self.padX = padX
        self.padTop = padTop
        self.padBottom = padBottom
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
    }

    func renderShadowIfNeeded(force: Bool) {
        guard shadowEnabled else {
            clearShadowBitmap()
            return
        }
        let w = bounds.width
        let h = bounds.height
        let glassW = w - padX * 2
        let glassH = h - padTop - padBottom
        guard glassW > cornerRadius * 2, glassH > cornerRadius * 2 else { return }

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if !force,
           abs(lastRenderedSize.width - w) < 0.5,
           abs(lastRenderedSize.height - h) < 0.5,
           lastRenderedDark == isDark,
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
        let glassRect = CGRect(x: padX, y: padBottom, width: glassW, height: glassH)
        let glassPath = CGPath(
            roundedRect: glassRect,
            cornerWidth: cornerRadius,
            cornerHeight: cornerRadius,
            transform: nil
        )

        let exteriorClip = CGMutablePath()
        exteriorClip.addRect(fullRect)
        exteriorClip.addPath(glassPath)
        ctx.addPath(exteriorClip)
        ctx.clip(using: .evenOdd)

        let opaqueBlack = CGColor(red: 0, green: 0, blue: 0, alpha: 1)

        // Layer 1: Wide airy macOS popover downward elevation drop
        ctx.setShadow(
            offset: CGSize(width: 0, height: -10),
            blur: 34,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: isDark ? 0.56 : 0.36)
        )
        ctx.addPath(glassPath)
        ctx.setFillColor(opaqueBlack)
        ctx.fillPath()

        // Layer 2: Soft omnidirectional perimeter halo wrapping left/right/top edges
        ctx.setShadow(
            offset: CGSize(width: 0, height: -3),
            blur: 16,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: isDark ? 0.34 : 0.22)
        )
        ctx.addPath(glassPath)
        ctx.fillPath()

        // Layer 3: Delicate contact edge shadow
        ctx.setShadow(
            offset: CGSize(width: 0, height: -1),
            blur: 4,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: isDark ? 0.24 : 0.14)
        )
        ctx.addPath(glassPath)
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
    }
}

/// Pure AppKit borderless floating panel supporting 4 genuinely distinct optical materials:
/// - **跟随系统 (`.auto`)**: Native macOS 26/27 Interactive Liquid Glass (`NSGlassEffectView`, OverflowBar-style).
/// - **清透玻璃 (`.clear`)**: Pure crystal Liquid Glass (`NSGlassEffectView.Style.clear`) + real-backdrop adaptive text legibility.
/// - **折射玻璃 (`.regular`)**: Custom Metal rounded-rectangle optical refraction + RGB chromatic dispersion + center frost (inspired by `KKarsyline/liquid-glass`).
/// - **柔雾微透 (`.tinted`)**: High-legibility soft frosted matte veil (`NSVisualEffectView`).
@MainActor
public final class AlcovePanel: NSPanel {
    public private(set) var activeMaterialName: String = "NSVisualEffectView"
    public private(set) var currentGlassTheme: GlassThemeStyle = .auto
    public private(set) var panelBorderEnabled: Bool = true
    public private(set) var panelShadowEnabled: Bool = true
    public private(set) var lastBackdropMetrics: BackdropLuminanceMetrics?

    public var isInternalDragActive: Bool = false
    public var shouldSuppressOutsideDismiss: (() -> Bool)?
    public var onDismissRequested: (() -> Void)?
    public var onLegibilityPaletteChanged: ((AlcoveLegibilityPalette) -> Void)?

    private let shadowPadX: CGFloat = 44
    private let shadowPadTop: CGFloat = 12
    private let shadowPadBottom: CGFloat = 52

    private let embeddedChildView: NSView
    private var surfaceContainer: NSView!
    private var glassSurfaceView: AnyObject?
    private var clearReadabilityScrim: NSView?
    private var refractiveBackdropView: RefractiveBackdropView?
    private var visualEffectView: NSVisualEffectView?
    private var frostedVeilView: NSView?
    private var activeSurfaceKind: SurfaceKind?
    private var shadowView: ExteriorRoundedShadowView?
    private var borderOverlayView: PanelBorderOverlayView?
    private var backdropTask: Task<Void, Never>?
    private var backdropGeneration: Int = 0

    private enum SurfaceKind {
        case liquidGlass
        case refractiveLens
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
        childView.layer?.cornerRadius = 20
        childView.layer?.cornerCurve = .continuous
        childView.layer?.masksToBounds = true
        self.embeddedChildView = childView

        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 400),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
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

    public var visibleGlassFrameInScreen: NSRect {
        NSRect(
            x: frame.minX + shadowPadX,
            y: frame.minY + shadowPadBottom,
            width: max(0, frame.width - shadowPadX * 2),
            height: max(0, frame.height - shadowPadTop - shadowPadBottom)
        )
    }

    public func currentLegibilityPalette() -> AlcoveLegibilityPalette {
        AlcoveLegibilityPalette.resolve(
            theme: currentGlassTheme,
            systemAppearance: effectiveAppearance,
            backdrop: lastBackdropMetrics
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
        let reduceTrans = SystemGlassEnvironment.reduceTransparency
        borderOverlayView?.usePrismaticRim = (theme == .regular)

        if #available(macOS 26.0, *) {
            switch theme {
            case .auto:
                if reduceTrans {
                    mountVisualEffectSurface()
                    configureVisualEffect(
                        material: .windowBackground,
                        veilColor: NSColor.windowBackgroundColor.withAlphaComponent(0.92)
                    )
                    activeMaterialName = "Opaque Fallback (Auto · Reduce Transparency)"
                } else {
                    mountLiquidGlassSurface()
                    if let glass = glassSurfaceView as? NSGlassEffectView {
                        let sysTint = SystemGlassEnvironment.currentSystemTintAmount()
                        if let t = sysTint, t < 0.25 {
                            glass.style = .clear
                            glass.tintColor = nil
                            updateClearScrim(enabled: true)
                            activeMaterialName = "NSGlassEffectView (Auto · Clear Liquid Glass)"
                        } else {
                            glass.style = .regular
                            glass.tintColor = nil
                            updateClearScrim(enabled: false)
                            let pct = Int(((sysTint ?? 0.5) * 100.0).rounded())
                            activeMaterialName = "NSGlassEffectView (Auto · Adaptive Liquid Glass \(pct)%)"
                        }
                    }
                }

            case .clear:
                mountLiquidGlassSurface()
                if let glass = glassSurfaceView as? NSGlassEffectView {
                    glass.style = .clear
                    glass.tintColor = nil
                    updateClearScrim(enabled: true)
                    activeMaterialName = "NSGlassEffectView (Clear Liquid Glass)"
                }

            case .regular:
                mountRefractiveLensSurface()
                let hasMetal = RefractiveGlassRenderer.shared.isMetalAvailable
                activeMaterialName = hasMetal
                    ? "Metal Refractive Liquid Glass (SDF Refraction + RGB Dispersion)"
                    : "NSGlassEffectView (Prismatic Clear Fallback)"

            case .tinted:
                mountVisualEffectSurface()
                let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let veil = isDark
                    ? NSColor(srgbRed: 0.13, green: 0.14, blue: 0.165, alpha: 0.72)
                    : NSColor(srgbRed: 0.975, green: 0.978, blue: 0.986, alpha: 0.72)
                configureVisualEffect(
                    material: .windowBackground,
                    veilColor: veil
                )
                activeMaterialName = "NSVisualEffectView (Soft Matte Frosted Veil)"
            }
        } else {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            switch theme {
            case .regular:
                mountRefractiveLensSurface()
                activeMaterialName = "Metal Refractive Liquid Glass (macOS 15)"
            case .clear:
                mountVisualEffectSurface()
                configureVisualEffect(material: .hudWindow, veilColor: nil)
                activeMaterialName = "NSVisualEffectView (.hudWindow)"
            case .tinted:
                mountVisualEffectSurface()
                let veil = isDark
                    ? NSColor(srgbRed: 0.13, green: 0.14, blue: 0.165, alpha: 0.72)
                    : NSColor(srgbRed: 0.975, green: 0.978, blue: 0.986, alpha: 0.72)
                configureVisualEffect(material: .windowBackground, veilColor: veil)
                activeMaterialName = "NSVisualEffectView (Soft Matte Veil)"
            case .auto:
                mountVisualEffectSurface()
                configureVisualEffect(
                    material: reduceTrans ? .windowBackground : .popover,
                    veilColor: reduceTrans ? NSColor.windowBackgroundColor.withAlphaComponent(0.88) : nil
                )
                activeMaterialName = "NSVisualEffectView (Auto)"
            }
        }

        notifyLegibilityPalette()
        if isVisible {
            scheduleBackdropSampling(for: visibleGlassFrameInScreen)
        }
    }

    private func updateClearScrim(enabled: Bool) {
        guard let scrim = clearReadabilityScrim else { return }
        guard enabled else {
            scrim.layer?.backgroundColor = NSColor.clear.cgColor
            return
        }
        // Feather-light adaptive micro-scrim boosts text contrast on Clear Liquid Glass without killing translucency
        let isDarkSurface = lastBackdropMetrics?.isDarkBackdrop
            ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let extraBusy: CGFloat = (lastBackdropMetrics?.isBusyBackdrop ?? false) ? 0.08 : 0.0
        scrim.layer?.backgroundColor = isDarkSurface
            ? NSColor.black.withAlphaComponent(0.18 + extraBusy).cgColor
            : NSColor.white.withAlphaComponent(0.16 + extraBusy).cgColor
    }

    private func notifyLegibilityPalette() {
        let palette = currentLegibilityPalette()
        onLegibilityPaletteChanged?(palette)
    }

    private func scheduleBackdropSampling(for targetGlassFrame: NSRect) {
        backdropTask?.cancel()
        backdropGeneration += 1
        let gen = backdropGeneration

        let theme = currentGlassTheme
        let sysTint = SystemGlassEnvironment.currentSystemTintAmount() ?? 0.5
        let needsRefraction = (theme == .regular)
        let needsLuminance = needsRefraction || theme == .clear || (theme == .auto && sysTint < 0.25)

        guard needsLuminance, LiveIconCapture.hasScreenRecordingPermission else {
            lastBackdropMetrics = nil
            refractiveBackdropView?.setRefractedImage(nil, scale: 2.0, animated: false)
            notifyLegibilityPalette()
            return
        }

        backdropTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await RefractiveGlassRenderer.shared.captureAndRender(
                glassFrameInScreen: targetGlassFrame,
                cornerRadius: 20,
                renderRefraction: needsRefraction
            )
            guard !Task.isCancelled, self.backdropGeneration == gen else { return }
            guard let result else { return }

            self.lastBackdropMetrics = result.metrics
            if needsRefraction, let img = result.image {
                self.refractiveBackdropView?.setRefractedImage(img, scale: result.scale, animated: true)
            }
            if theme == .clear || (theme == .auto && sysTint < 0.25) {
                self.updateClearScrim(enabled: true)
            }
            self.notifyLegibilityPalette()
        }
    }

    private func makeWrapperView() -> NSView {
        let wrapper = NSView()
        wrapper.wantsLayer = true
        wrapper.layer?.backgroundColor = NSColor.clear.cgColor

        let extShadow = ExteriorRoundedShadowView(
            padX: shadowPadX,
            padTop: shadowPadTop,
            padBottom: shadowPadBottom
        )
        extShadow.translatesAutoresizingMaskIntoConstraints = false
        extShadow.shadowEnabled = panelShadowEnabled
        self.shadowView = extShadow
        wrapper.addSubview(extShadow)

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

        NSLayoutConstraint.activate([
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

        let glass = NSGlassEffectView()
        glass.style = .regular
        glass.cornerRadius = 20
        glass.translatesAutoresizingMaskIntoConstraints = false
        if #available(macOS 27.0, *) {
            glass.effectIsInteractive = true
        }

        let contentHolder = NSView()
        contentHolder.translatesAutoresizingMaskIntoConstraints = false
        contentHolder.wantsLayer = true
        contentHolder.layer?.cornerRadius = 20
        contentHolder.layer?.cornerCurve = .continuous
        contentHolder.layer?.masksToBounds = true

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
            embeddedChildView.topAnchor.constraint(equalTo: contentHolder.topAnchor),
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
    }

    private func mountRefractiveLensSurface() {
        if activeSurfaceKind == .refractiveLens, refractiveBackdropView != nil {
            return
        }
        detachActiveSurface()

        // Base live translucent glass fallback visible immediately while the ~10ms Metal lens renders
        let baseFallback: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .clear
            glass.cornerRadius = 20
            glass.translatesAutoresizingMaskIntoConstraints = false
            if #available(macOS 27.0, *) {
                glass.effectIsInteractive = true
            }
            glassSurfaceView = glass
            baseFallback = glass
        } else {
            let visual = NSVisualEffectView()
            visual.material = .hudWindow
            visual.blendingMode = .behindWindow
            visual.state = .active
            visual.wantsLayer = true
            visual.layer?.cornerRadius = 20
            visual.layer?.cornerCurve = .continuous
            visual.layer?.masksToBounds = true
            visual.translatesAutoresizingMaskIntoConstraints = false
            visualEffectView = visual
            baseFallback = visual
        }

        let lensView = RefractiveBackdropView()
        lensView.translatesAutoresizingMaskIntoConstraints = false

        surfaceContainer.addSubview(baseFallback)
        surfaceContainer.addSubview(lensView)
        surfaceContainer.addSubview(embeddedChildView)

        NSLayoutConstraint.activate([
            baseFallback.leadingAnchor.constraint(equalTo: surfaceContainer.leadingAnchor),
            baseFallback.trailingAnchor.constraint(equalTo: surfaceContainer.trailingAnchor),
            baseFallback.topAnchor.constraint(equalTo: surfaceContainer.topAnchor),
            baseFallback.bottomAnchor.constraint(equalTo: surfaceContainer.bottomAnchor),

            lensView.leadingAnchor.constraint(equalTo: surfaceContainer.leadingAnchor),
            lensView.trailingAnchor.constraint(equalTo: surfaceContainer.trailingAnchor),
            lensView.topAnchor.constraint(equalTo: surfaceContainer.topAnchor),
            lensView.bottomAnchor.constraint(equalTo: surfaceContainer.bottomAnchor),

            embeddedChildView.leadingAnchor.constraint(equalTo: surfaceContainer.leadingAnchor),
            embeddedChildView.trailingAnchor.constraint(equalTo: surfaceContainer.trailingAnchor),
            embeddedChildView.topAnchor.constraint(equalTo: surfaceContainer.topAnchor),
            embeddedChildView.bottomAnchor.constraint(equalTo: surfaceContainer.bottomAnchor)
        ])

        refractiveBackdropView = lensView
        activeSurfaceKind = .refractiveLens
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
        visual.layer?.cornerRadius = 20
        visual.layer?.cornerCurve = .continuous
        visual.layer?.masksToBounds = true
        visual.translatesAutoresizingMaskIntoConstraints = false

        let veil = NSView()
        veil.wantsLayer = true
        veil.layer?.backgroundColor = NSColor.clear.cgColor
        veil.translatesAutoresizingMaskIntoConstraints = false

        visual.addSubview(veil)
        visual.addSubview(embeddedChildView)
        surfaceContainer.addSubview(visual)

        NSLayoutConstraint.activate([
            visual.leadingAnchor.constraint(equalTo: surfaceContainer.leadingAnchor),
            visual.trailingAnchor.constraint(equalTo: surfaceContainer.trailingAnchor),
            visual.topAnchor.constraint(equalTo: surfaceContainer.topAnchor),
            visual.bottomAnchor.constraint(equalTo: surfaceContainer.bottomAnchor),

            veil.leadingAnchor.constraint(equalTo: visual.leadingAnchor),
            veil.trailingAnchor.constraint(equalTo: visual.trailingAnchor),
            veil.topAnchor.constraint(equalTo: visual.topAnchor),
            veil.bottomAnchor.constraint(equalTo: visual.bottomAnchor),

            embeddedChildView.leadingAnchor.constraint(equalTo: visual.leadingAnchor),
            embeddedChildView.trailingAnchor.constraint(equalTo: visual.trailingAnchor),
            embeddedChildView.topAnchor.constraint(equalTo: visual.topAnchor),
            embeddedChildView.bottomAnchor.constraint(equalTo: visual.bottomAnchor)
        ])

        visualEffectView = visual
        frostedVeilView = veil
        activeSurfaceKind = .visualEffect
    }

    private func detachActiveSurface() {
        backdropTask?.cancel()
        backdropTask = nil

        embeddedChildView.removeFromSuperview()

        if #available(macOS 26.0, *), let glass = glassSurfaceView as? NSGlassEffectView {
            glass.contentView = nil
            glass.removeFromSuperview()
            glassSurfaceView = nil
        }
        clearReadabilityScrim?.removeFromSuperview()
        clearReadabilityScrim = nil

        refractiveBackdropView?.setRefractedImage(nil, scale: 2.0, animated: false)
        refractiveBackdropView?.removeFromSuperview()
        refractiveBackdropView = nil

        if let visual = visualEffectView {
            visual.removeFromSuperview()
            visualEffectView = nil
            frostedVeilView = nil
        }
        activeSurfaceKind = nil
    }

    private func configureVisualEffect(material: NSVisualEffectView.Material, veilColor: NSColor?) {
        guard let visual = visualEffectView else { return }
        visual.material = material
        visual.state = .active
        frostedVeilView?.layer?.backgroundColor = (veilColor ?? .clear).cgColor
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
        applyGlassTheme(currentGlassTheme)

        let finalFrame = anchoredFrame(below: triggerFrame, preferredSize: preferredSize)
        let finalGlassFrame = NSRect(
            x: finalFrame.minX + shadowPadX,
            y: finalFrame.minY + shadowPadBottom,
            width: max(0, finalFrame.width - shadowPadX * 2),
            height: max(0, finalFrame.height - shadowPadTop - shadowPadBottom)
        )
        let startFrame = NSRect(
            x: finalFrame.origin.x,
            y: finalFrame.origin.y + 7,
            width: finalFrame.width,
            height: finalFrame.height
        )

        setFrame(startFrame, display: false)
        shadowView?.renderShadowIfNeeded(force: true)
        alphaValue = 0.0
        orderFrontRegardless()

        // Capture & render real behind-panel refraction / adaptive text luminance asynchronously
        scheduleBackdropSampling(for: finalGlassFrame)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            self.animator().setFrame(finalFrame, display: true)
            self.animator().alphaValue = 1.0
        }

        installDismissMonitors()
    }

    public func updateSizeAnchored(below triggerFrame: CGRect?, preferredSize: NSSize, animated: Bool = true) {
        guard isVisible else { return }
        let targetFrame = anchoredFrame(below: triggerFrame, preferredSize: preferredSize)
        let targetGlassFrame = NSRect(
            x: targetFrame.minX + shadowPadX,
            y: targetFrame.minY + shadowPadBottom,
            width: max(0, targetFrame.width - shadowPadX * 2),
            height: max(0, targetFrame.height - shadowPadTop - shadowPadBottom)
        )
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                self.animator().setFrame(targetFrame, display: true)
            }
        } else {
            setFrame(targetFrame, display: true)
            shadowView?.renderShadowIfNeeded(force: false)
        }
        scheduleBackdropSampling(for: targetGlassFrame)
    }

    public func hideAnimated() {
        removeDismissMonitors()
        backdropTask?.cancel()
        backdropTask = nil
        guard isVisible else { return }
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
                self?.orderOut(nil)
                self?.shadowView?.clearShadowBitmap()
                self?.refractiveBackdropView?.setRefractedImage(nil, scale: 2.0, animated: false)
            }
        })
    }

    private func anchoredFrame(below triggerFrame: CGRect?, preferredSize: NSSize) -> NSRect {
        let screen = screenContaining(triggerFrame) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let full = screen?.frame ?? visible

        let glassW = preferredSize.width
        let glassH = min(preferredSize.height, visible.height - 28)

        let anchorCenterX = triggerFrame?.midX ?? (full.maxX - glassW / 2 - 16)
        let clampedGlassX = min(max(anchorCenterX - glassW / 2, visible.minX + 10), visible.maxX - glassW - 10)
        let glassTopY = (triggerFrame?.minY ?? visible.maxY) - shadowPadTop
        let glassBottomY = glassTopY - glassH

        return NSRect(
            x: clampedGlassX - shadowPadX,
            y: glassBottomY - shadowPadBottom,
            width: glassW + shadowPadX * 2,
            height: glassH + shadowPadTop + shadowPadBottom
        )
    }

    private func screenContaining(_ rect: CGRect?) -> NSScreen? {
        guard let rect else { return NSScreen.main }
        return NSScreen.screens.first { $0.frame.intersects(rect) }
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self,
                      self.isVisible,
                      !self.isInternalDragActive,
                      !(self.shouldSuppressOutsideDismiss?() ?? false) else {
                    return
                }
                let loc = NSEvent.mouseLocation
                if !self.visibleGlassFrameInScreen.contains(loc) {
                    self.onDismissRequested?()
                }
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.onDismissRequested?()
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
