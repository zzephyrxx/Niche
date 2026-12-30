import AppKit
import NicheCore
import NicheMenuBarEngine
import QuartzCore

private enum SettingsPaneID: String, CaseIterable {
    case general
    case appearance
    case organize
    case permissions
    case about

    var toolbarID: NSToolbarItem.Identifier {
        NSToolbarItem.Identifier("dev.niche.settings.\(rawValue)")
    }

    var title: String {
        switch self {
        case .general: return "常规"
        case .appearance: return "外观"
        case .organize: return "整理"
        case .permissions: return "权限"
        case .about: return "关于"
        }
    }

    var symbolName: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintbrush"
        case .organize: return "square.stack"
        case .permissions: return "checkmark.shield"
        case .about: return "info.circle"
        }
    }
}

/// Shared design tokens modeled after macOS System Settings & FanBar's `SettingsChrome`.
@MainActor
private enum NicheSettingsChrome {
    static let contentWidth: CGFloat = 560
    static let maxVisibleHeight: CGFloat = 670
    static let horizontalPadding: CGFloat = 24
    static let topPadding: CGFloat = 20
    static let bottomPadding: CGFloat = 24
    static let sectionSpacing: CGFloat = 22
    static let headerToCardSpacing: CGFloat = 8
    static let cardCornerRadius: CGFloat = 12
    static let rowHorizontalPadding: CGFloat = 14
    static let rowVerticalPadding: CGFloat = 10
    static let rowMinHeight: CGFloat = 44
    static let childIndent: CGFloat = 16

    static var cardWidth: CGFloat { contentWidth - horizontalPadding * 2 }

    static let repoURL = "https://github.com/zzephyrxx/Niche"
    static let licenseURL = "https://github.com/zzephyrxx/Niche/blob/main/LICENSE"
    static let issuesURL = "https://github.com/zzephyrxx/Niche/issues"

    static let solidPresets: [(name: String, hex: String)] = [
        ("海蓝", "#3B82F6"),
        ("靛紫", "#6366F1"),
        ("翡翠", "#10B981"),
        ("琥珀", "#F59E0B"),
        ("珊瑚", "#F43F5E"),
        ("青碧", "#06B6D4"),
        ("石墨", "#334155")
    ]

    static let gradientPresets: [(name: String, startHex: String, endHex: String)] = [
        ("极光", "#3B82F6", "#8B5CF6"),
        ("落日", "#F97316", "#EC4899"),
        ("翡翠", "#06B6D4", "#10B981"),
        ("紫霞", "#6366F1", "#EC4899"),
        ("晨金", "#F59E0B", "#EF4444")
    ]

    static var cardBackground: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor(srgbRed: 0.165, green: 0.165, blue: 0.175, alpha: 1.0)
                : NSColor.controlBackgroundColor
        }
    }

    static var cardBorder: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor.white.withAlphaComponent(0.11)
                : NSColor.black.withAlphaComponent(0.08)
        }
    }

    static var rowDivider: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor.white.withAlphaComponent(0.085)
                : NSColor.black.withAlphaComponent(0.075)
        }
    }

    static var childRowTint: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor.white.withAlphaComponent(0.03)
                : NSColor.black.withAlphaComponent(0.024)
        }
    }

    static var childGuideBar: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor.white.withAlphaComponent(0.18)
                : NSColor.black.withAlphaComponent(0.14)
        }
    }

    static let healthyGreen = NSColor(srgbRed: 0.13, green: 0.66, blue: 0.35, alpha: 1.0)
    static let warningAmber = NSColor(srgbRed: 0.86, green: 0.50, blue: 0.08, alpha: 1.0)
}

// MARK: - Core Inset Card & Chrome Views

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

private final class SettingsWindowCanvas: NSView {
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        applyColor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColor()
    }

    private func applyColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
    }
}

private final class InsetDividerView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        applyColor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColor()
    }

    private func applyColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NicheSettingsChrome.rowDivider.cgColor
        }
    }
}

/// FanBar-style continuous 12pt inset card (`controlBackgroundColor` + `0.5pt` hairline border,
/// zero heavy drop shadows, full-bleed top preview clipping).
@MainActor
private final class InsetSettingsCard: NSView {
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = NicheSettingsChrome.cardCornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NicheSettingsChrome.cardBackground.cgColor
            self.layer?.borderColor = NicheSettingsChrome.cardBorder.cgColor
        }
    }
}

/// FanBar-style dependent child row (`2.5%` wash + `2pt` vertical left guide bar).
@MainActor
private final class ChildRowBackgroundView: NSView {
    override var isFlipped: Bool { true }
    private let guideBar = NSView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        guideBar.wantsLayer = true
        guideBar.layer?.cornerRadius = 1
        addSubview(guideBar)
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func layout() {
        super.layout()
        guideBar.frame = NSRect(
            x: NicheSettingsChrome.rowHorizontalPadding,
            y: 6,
            width: 2,
            height: max(0, bounds.height - 12)
        )
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NicheSettingsChrome.childRowTint.cgColor
            self.guideBar.layer?.backgroundColor = NicheSettingsChrome.childGuideBar.cgColor
        }
    }
}

/// Quiet clickable text link for the FanBar-inspired About footer bar.
@MainActor
private final class QuietFooterLinkButton: NSButton {
    private var trackingRef: NSTrackingArea?
    private var hovered = false

    init(title: String, symbol: String? = nil, target: AnyObject?, action: Selector) {
        super.init(frame: .zero)
        isBordered = false
        self.target = target
        self.action = action
        self.title = title
        if let symbol,
           let img = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)) {
            image = img
            imagePosition = .imageLeading
        }
        font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        applyStyle()
        sizeToFit()
        frame.size.width += 6
        frame.size.height = 20
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingRef { removeTrackingArea(trackingRef) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingRef = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; applyStyle() }
    override func mouseExited(with event: NSEvent) { hovered = false; applyStyle() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyStyle() }

    private func applyStyle() {
        contentTintColor = hovered ? .controlAccentColor : .secondaryLabelColor
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .regular),
                .foregroundColor: hovered ? NSColor.controlAccentColor : NSColor.secondaryLabelColor
            ]
        )
    }
}

// MARK: - Live Preview 1: FanBar-Style Integrated Menu Bar Banner (Top of General Card)

@MainActor
private final class MenuBarBannerPreviewView: NSView {
    var logoConfig: LogoAppearanceConfig {
        didSet { needsDisplay = true }
    }

    init(logoConfig: LogoAppearanceConfig, frame: NSRect) {
        self.logoConfig = logoConfig
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        // Calm, restrained FanBar-style wallpaper header band (soft slate-lavender in Light, calm charcoal-indigo in Dark)
        let gradColors: [NSColor] = isDark
            ? [
                NSColor(srgbRed: 0.16, green: 0.18, blue: 0.25, alpha: 1.0),
                NSColor(srgbRed: 0.21, green: 0.19, blue: 0.27, alpha: 1.0)
            ]
            : [
                NSColor(srgbRed: 0.69, green: 0.74, blue: 0.85, alpha: 1.0),
                NSColor(srgbRed: 0.77, green: 0.73, blue: 0.84, alpha: 1.0)
            ]
        if let grad = NSGradient(colors: gradColors) {
            grad.draw(in: b, angle: -12)
        }

        // Realistic floating rounded macOS menu bar strip inside the wallpaper band (like FanBar's Appearance tab)
        let barRect = NSRect(x: 14, y: (b.height - 30) / 2, width: b.width - 28, height: 30)
        let barPath = NSBezierPath(roundedRect: barRect, xRadius: 8, yRadius: 8)
        let barFill = isDark
            ? NSColor(srgbRed: 0.10, green: 0.10, blue: 0.12, alpha: 0.76)
            : NSColor.white.withAlphaComponent(0.72)
        barFill.setFill()
        barPath.fill()

        let barInk = isDark
            ? NSColor.white.withAlphaComponent(0.90)
            : NSColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 0.88)

        let leftAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: barInk
        ]
        ("   Finder" as NSString).draw(at: NSPoint(x: barRect.minX + 12, y: barRect.midY - 7.5), withAttributes: leftAttrs)

        let clockAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: barInk
        ]
        ("18:20" as NSString).draw(at: NSPoint(x: barRect.maxX - 46, y: barRect.midY - 7), withAttributes: clockAttrs)

        let sysCfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
        var rx = barRect.maxX - 72
        for symName in ["battery.100", "wifi"] {
            if let img = NSImage(systemSymbolName: symName, accessibilityDescription: nil)?.withSymbolConfiguration(sysCfg) {
                drawTinted(img, tint: barInk.withAlphaComponent(0.82), in: NSRect(x: rx, y: barRect.midY - 6.5, width: 17, height: 13))
            }
            rx -= 24
        }

        // Highlighted Niche pill on the menu bar
        let pill = NSRect(x: rx - 14, y: barRect.midY - 11, width: 32, height: 22)
        let pillPath = NSBezierPath(roundedRect: pill, xRadius: 6, yRadius: 6)
        (isDark ? NSColor.white.withAlphaComponent(0.14) : NSColor.black.withAlphaComponent(0.08)).setFill()
        pillPath.fill()
        (isDark ? NSColor.white.withAlphaComponent(0.26) : NSColor.black.withAlphaComponent(0.16)).setStroke()
        pillPath.lineWidth = 0.6
        pillPath.stroke()

        let logoImg = NicheLogoRenderer.shared.image(
            config: logoConfig,
            pointSize: NSSize(width: 17, height: 17),
            forMenuBar: true,
            forceTintColor: logoConfig.colorMode == .monochrome ? barInk : nil
        )
        logoImg.draw(in: NSRect(x: pill.midX - 8.5, y: pill.midY - 8.5, width: 17, height: 17))
    }

    private func drawTinted(_ img: NSImage, tint: NSColor, in rect: NSRect) {
        let tinted = NSImage(size: rect.size, flipped: false) { r in
            img.draw(in: r)
            tint.set()
            r.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: rect)
    }
}

// MARK: - Live Preview 2: Integrated Alcove Stage Showing Protruding Popover Triangle

@MainActor
private final class AlcoveStagePreviewView: NSView {
    private var settings: NicheSettings
    private let sampleItems: [(name: String, colorIcon: NSImage)]

    init(
        settings: NicheSettings,
        sampleItems: [(name: String, colorIcon: NSImage)],
        frame: NSRect
    ) {
        self.settings = settings
        self.sampleItems = sampleItems
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func update(from newSettings: NicheSettings) {
        settings = newSettings
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        // Restrained macOS wallpaper backdrop (calm atmospheric dusk in Dark, clean mist-slate in Light)
        let bgColors: [NSColor] = isDark
            ? [
                NSColor(srgbRed: 0.11, green: 0.14, blue: 0.24, alpha: 1.0),
                NSColor(srgbRed: 0.19, green: 0.20, blue: 0.32, alpha: 1.0),
                NSColor(srgbRed: 0.27, green: 0.22, blue: 0.30, alpha: 1.0)
            ]
            : [
                NSColor(srgbRed: 0.56, green: 0.65, blue: 0.82, alpha: 1.0),
                NSColor(srgbRed: 0.72, green: 0.72, blue: 0.85, alpha: 1.0),
                NSColor(srgbRed: 0.85, green: 0.78, blue: 0.83, alpha: 1.0)
            ]
        if let grad = NSGradient(colors: bgColors) {
            grad.draw(in: b, angle: -22)
        }

        // Subtle atmospheric light bloom behind the glass so translucency reads naturally
        let orbRect = NSRect(x: b.midX - 75, y: 12, width: 170, height: 150)
        if let orb = NSGradient(
            starting: NSColor.white.withAlphaComponent(isDark ? 0.14 : 0.34),
            ending: NSColor.white.withAlphaComponent(0.0)
        ) {
            orb.draw(in: NSBezierPath(ovalIn: orbRect), relativeCenterPosition: .zero)
        }

        // Top mini macOS menu bar
        let barH: CGFloat = 24
        (isDark ? NSColor.black.withAlphaComponent(0.38) : NSColor.black.withAlphaComponent(0.22)).setFill()
        NSRect(x: 0, y: b.height - barH, width: b.width, height: barH).fill()

        let trigBadge = NSRect(x: b.midX - 12, y: b.height - 20.5, width: 24, height: 17)
        NSColor.white.withAlphaComponent(0.22).setFill()
        NSBezierPath(roundedRect: trigBadge, xRadius: 4.5, yRadius: 4.5).fill()
        let barLogo = NicheLogoRenderer.shared.image(
            config: settings.logoConfig,
            pointSize: NSSize(width: 13, height: 13),
            forMenuBar: true,
            forceTintColor: settings.logoColorMode == .monochrome ? .white : nil
        )
        barLogo.draw(in: NSRect(x: trigBadge.midX - 6.5, y: trigBadge.midY - 6.5, width: 13, height: 13))

        // Miniature floating panel geometry with protruding upward triangle pointing to `b.midX`
        let previewItemCount = max(sampleItems.count, 6)
        let previewCols: Int
        let previewRows: Int
        switch settings.gridColumnMode {
        case .fixed3: previewCols = 3; previewRows = 2
        case .fixed4: previewCols = 4; previewRows = 2
        case .fixed5: previewCols = 5; previewRows = 2
        case .singleRow: previewCols = min(max(previewItemCount, 5), 7); previewRows = 1
        case .custom:
            previewCols = min(max(settings.gridColumns, 2), 7)
            previewRows = previewCols >= 6 ? 1 : 2
        }

        let cellStep: CGFloat = previewCols >= 6 ? 31 : 35
        let panelW: CGFloat = settings.showAppNames ? 204 : min(b.width - 44, CGFloat(previewCols) * cellStep + 32)
        let panelH: CGFloat = settings.showAppNames ? 106 : (previewRows == 1 ? 66 : 96)
        let miniArrowH: CGFloat = 7.5
        let miniArrowW: CGFloat = 17
        let panelTopY = b.height - barH - 4 - miniArrowH
        let panelRect = NSRect(
            x: (b.width - panelW) / 2,
            y: panelTopY - panelH,
            width: panelW,
            height: panelH
        )

        let cgSilhouette = PopoverSilhouette.path(
            bodyRect: panelRect,
            cornerRadius: 13,
            arrowCenterX: b.midX,
            arrowWidth: miniArrowW,
            arrowHeight: miniArrowH
        )

        let glassAlpha: CGFloat
        let rimAlpha: CGFloat
        switch settings.glassTheme {
        case .clear:
            glassAlpha = isDark ? 0.22 : 0.20
            rimAlpha = 0.62
        case .auto:
            let t = CGFloat(SystemGlassEnvironment.currentSystemTintAmount() ?? 0.5)
            glassAlpha = (isDark ? 0.28 : 0.28) + t * 0.44
            rimAlpha = 0.44
        case .tinted:
            glassAlpha = isDark ? 0.84 : 0.86
            rimAlpha = 0.16
        }

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // 1. Exterior-only unified shadow wrapping BOTH rounded body AND protruding triangle
        if settings.panelShadowEnabled {
            let extClip = CGMutablePath()
            extClip.addRect(b)
            extClip.addPath(cgSilhouette)
            ctx.saveGState()
            ctx.addPath(extClip)
            ctx.clip(using: .evenOdd)
            ctx.setShadow(
                offset: CGSize(width: 0, height: -6),
                blur: 16,
                color: CGColor(red: 0, green: 0, blue: 0, alpha: isDark ? 0.54 : 0.30)
            )
            ctx.addPath(cgSilhouette)
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            ctx.fillPath()
            ctx.restoreGState()
        }

        // 2. Unified panel + protruding arrow body fill
        ctx.saveGState()
        ctx.addPath(cgSilhouette)
        ctx.clip()
        let fillColor = isDark
            ? NSColor(srgbRed: 0.095, green: 0.095, blue: 0.10, alpha: glassAlpha)
            : NSColor(srgbRed: 0.985, green: 0.985, blue: 0.99, alpha: glassAlpha)
        fillColor.setFill()
        b.fill()

        if settings.glassTheme == .clear || settings.glassTheme == .auto {
            if let sheen = NSGradient(
                starting: NSColor.white.withAlphaComponent(settings.glassTheme == .clear ? 0.22 : 0.14),
                ending: NSColor.white.withAlphaComponent(0.0)
            ) {
                sheen.draw(in: NSRect(x: panelRect.minX, y: panelRect.minY, width: panelRect.width, height: panelRect.height + miniArrowH), angle: -90)
            }
        }
        ctx.restoreGState()

        // 3. Continuous hairline stroke tracing body + protruding triangle
        if settings.panelBorderEnabled {
            ctx.saveGState()
            ctx.addPath(cgSilhouette)
            let strokeColor = (isDark || glassAlpha < 0.45)
                ? NSColor.white.withAlphaComponent(rimAlpha)
                : NSColor.black.withAlphaComponent(0.14)
            ctx.setStrokeColor(strokeColor.cgColor)
            ctx.setLineWidth(0.75)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 4. Mini header + icons inside body
        let textInk: NSColor = (isDark || glassAlpha < 0.40)
            ? NSColor.white.withAlphaComponent(0.95)
            : NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.94)

        let headerLogo = NicheLogoRenderer.shared.image(
            config: settings.logoConfig,
            pointSize: NSSize(width: 11, height: 11),
            forMenuBar: false,
            forceTintColor: settings.logoColorMode == .monochrome ? textInk : nil
        )
        headerLogo.draw(in: NSRect(x: panelRect.minX + 11, y: panelRect.maxY - 19, width: 11, height: 11))

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: textInk
        ]
        ("Niche" as NSString).draw(at: NSPoint(x: panelRect.minX + 26, y: panelRect.maxY - 19.5), withAttributes: titleAttrs)

        // Subtle green dot beside title (mirroring our FanBar-inspired live header)
        NicheSettingsChrome.healthyGreen.setFill()
        NSBezierPath(ovalIn: NSRect(x: panelRect.minX + 58, y: panelRect.maxY - 15.5, width: 4, height: 4)).fill()

        if settings.showAppNames {
            let rowCount = min(4, sampleItems.count)
            var ry = panelRect.maxY - 38
            let rowAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9.5, weight: .regular),
                .foregroundColor: textInk.withAlphaComponent(0.92)
            ]
            for i in 0..<rowCount {
                let sample = sampleItems[i]
                drawIcon(sample.colorIcon, in: NSRect(x: panelRect.minX + 11, y: ry, width: 14, height: 14), ink: textInk)
                (sample.name as NSString).draw(at: NSPoint(x: panelRect.minX + 31, y: ry + 1.5), withAttributes: rowAttrs)
                ry -= 19
            }
        } else {
            let maxCount = min(sampleItems.count, previewCols * previewRows)
            let totalGridW = CGFloat(previewCols) * cellStep
            let startX = panelRect.minX + (panelRect.width - totalGridW) / 2
            let topRowY = panelRect.maxY - 52
            let iconSide: CGFloat = previewCols >= 6 ? 20 : 22
            for i in 0..<maxCount {
                let row = i / previewCols
                let col = i % previewCols
                let ix = startX + CGFloat(col) * cellStep + (cellStep - iconSide) / 2
                let iy = topRowY - CGFloat(row) * 30 + (30 - iconSide) / 2
                drawIcon(sampleItems[i].colorIcon, in: NSRect(x: ix, y: iy, width: iconSide, height: iconSide), ink: textInk)
            }
        }
    }

    private func drawIcon(_ img: NSImage, in rect: NSRect, ink: NSColor) {
        if img.isTemplate {
            let fitRect = rect.insetBy(dx: 2, dy: 2)
            let tinted = NSImage(size: fitRect.size, flipped: false) { r in
                img.draw(in: r)
                ink.set()
                r.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: fitRect)
        } else {
            img.draw(in: rect)
        }
    }
}

// MARK: - Minimal Icon-Only SVG Logo Tile

@MainActor
private final class CustomLogoTileView: NSView {
    let option: NicheLogoOption
    var isSelected: Bool { didSet { updateVisual() } }
    var colorConfig: LogoAppearanceConfig { didSet { refreshLogoImage() } }
    var onSelect: ((String) -> Void)?

    private let iconView = NSImageView()
    private var trackingRef: NSTrackingArea?
    private var hovered = false

    init(option: NicheLogoOption, selected: Bool, colorConfig: LogoAppearanceConfig, frame: NSRect) {
        self.option = option
        self.isSelected = selected
        self.colorConfig = colorConfig
        super.init(frame: frame)

        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        toolTip = "\(option.displayName)（\(option.id)）"

        iconView.imageScaling = .scaleProportionallyDown
        let side: CGFloat = 21
        iconView.frame = NSRect(x: (frame.width - side) / 2, y: (frame.height - side) / 2, width: side, height: side)
        addSubview(iconView)

        refreshLogoImage()
        updateVisual()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingRef { removeTrackingArea(trackingRef) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingRef = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; updateVisual() }
    override func mouseExited(with event: NSEvent) { hovered = false; updateVisual() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateVisual()
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onSelect?(option.id)
        }
    }

    func refreshLogoImage() {
        let previewCfg = LogoAppearanceConfig(
            logoID: option.id,
            colorMode: colorConfig.colorMode,
            primaryHex: colorConfig.primaryHex,
            secondaryHex: colorConfig.secondaryHex
        )
        iconView.image = NicheLogoRenderer.shared.image(config: previewCfg, pointSize: NSSize(width: 21, height: 21))
        updateVisual()
    }

    private func updateVisual() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isMono = self.colorConfig.colorMode == .monochrome
            if self.isSelected {
                self.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.13).cgColor
                self.layer?.borderColor = NSColor.controlAccentColor.cgColor
                self.layer?.borderWidth = 1.5
                self.iconView.contentTintColor = isMono ? .controlAccentColor : nil
            } else {
                self.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(self.hovered ? 0.06 : 0.03).cgColor
                self.layer?.borderColor = NicheSettingsChrome.cardBorder.cgColor
                self.layer?.borderWidth = 0.5
                self.iconView.contentTintColor = isMono ? NSColor.labelColor.withAlphaComponent(0.84) : nil
            }
        }
    }
}

@MainActor
private final class LogoExpandToggleTile: NSView {
    private let iconView = NSImageView()
    var onToggle: (() -> Void)?
    private var trackingRef: NSTrackingArea?
    private var hovered = false

    init(expanded: Bool, hiddenCount: Int, frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        toolTip = expanded ? "收起更多图标" : "展开其余 \(hiddenCount) 款图标"

        let cfg = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        iconView.image = NSImage(
            systemSymbolName: expanded ? "chevron.up" : "ellipsis",
            accessibilityDescription: expanded ? "收起" : "展开更多"
        )?.withSymbolConfiguration(cfg)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.contentTintColor = .secondaryLabelColor
        iconView.frame = NSRect(x: (frame.width - 20) / 2, y: (frame.height - 20) / 2, width: 20, height: 20)
        addSubview(iconView)
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingRef { removeTrackingArea(trackingRef) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingRef = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; applyColors() }
    override func mouseExited(with event: NSEvent) { hovered = false; applyColors() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyColors() }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onToggle?()
        }
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(self.hovered ? 0.07 : 0.03).cgColor
            self.layer?.borderColor = NicheSettingsChrome.cardBorder.cgColor
            self.layer?.borderWidth = 0.5
        }
    }
}

// MARK: - Curated Swatch Circle (26×26pt)

@MainActor
private final class ColorSwatchView: NSView {
    let startHex: String
    let endHex: String?
    var isSelected: Bool { didSet { needsDisplay = true } }
    var onSelect: (() -> Void)?

    init(startHex: String, endHex: String? = nil, tooltip: String, selected: Bool, frame: NSRect) {
        self.startHex = startHex
        self.endHex = endHex
        self.isSelected = selected
        super.init(frame: frame)
        self.toolTip = tooltip
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onSelect?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let inner = bounds.insetBy(dx: 3.5, dy: 3.5)
        let path = NSBezierPath(ovalIn: inner)

        let c1 = NSColor.fromHex(startHex) ?? .systemBlue
        if let endHex, let c2 = NSColor.fromHex(endHex), let grad = NSGradient(starting: c1, ending: c2) {
            grad.draw(in: path, angle: -45)
        } else {
            c1.setFill()
            path.fill()
        }

        if isSelected {
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 1.75
            NSColor.controlAccentColor.setStroke()
            ring.stroke()
        } else {
            let subtle = NSBezierPath(ovalIn: inner)
            subtle.lineWidth = 0.5
            NSColor.black.withAlphaComponent(0.14).setStroke()
            subtle.stroke()
        }
    }
}

// MARK: - FanBar-Inspired Pure AppKit Settings Window Controller (560pt Inset Cards)

@MainActor
public final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    private let store: LayoutStore
    private let engine: MenuBarEngine
    private let updater: GitHubReleaseUpdater

    public var onSettingsChanged: (() -> Void)?
    public var onWindowClosed: (() -> Void)?
    public var onLaunchAtLoginToggled: ((Bool) -> Void)?

    private var activePane: SettingsPaneID = .general
    private var isLogoPickerExpanded: Bool = false
    private var keyMonitor: Any?

    private var menuBarPreview: MenuBarBannerPreviewView?
    private var alcovePreview: AlcoveStagePreviewView?
    private var logoTiles: [CustomLogoTileView] = []
    private var solidSwatches: [ColorSwatchView] = []
    private var gradientSwatches: [ColorSwatchView] = []
    private var primaryColorWell: NSColorWell?
    private var secondaryColorWell: NSColorWell?
    private var glassDetailLabel: NSTextField?
    private var customGridValueLabel: NSTextField?
    private var hoverDelayLabel: NSTextField?
    private var groupTable: NSTableView?
    private var groupDataSource: GroupTableBridge?
    private var lastPermissionSnapshot: (ax: Bool, fda: Bool, sr: Bool)?
    private var updateRowDetailLabel: NSTextField?
    private var updateDownloadProgressBar: NSProgressIndicator?
    private var updateDownloadByteLabel: NSTextField?
    private var lastRenderedUpdateKind: Int = -1

    public init(store: LayoutStore, engine: MenuBarEngine, updater: GitHubReleaseUpdater? = nil) {
        self.store = store
        self.engine = engine
        self.updater = updater ?? GitHubReleaseUpdater(store: store)

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 520),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "Niche 设置"
        win.toolbarStyle = .preference
        win.backgroundColor = .windowBackgroundColor
        win.isReleasedWhenClosed = false
        win.isRestorable = false
        win.center()

        super.init(window: win)
        win.delegate = self

        let toolbar = NSToolbar(identifier: "dev.niche.settings.toolbar")
        toolbar.delegate = self
        toolbar.allowsUserCustomization = false
        toolbar.displayMode = .iconAndLabel
        toolbar.selectedItemIdentifier = SettingsPaneID.general.toolbarID
        win.toolbar = toolbar

        installTabShortcutMonitor()
        self.updater.onStateChanged = { [weak self] newState in
            self?.handleUpdaterStateChanged(newState)
        }
        selectPane(.general, animated: false)

        // Start focus on the window itself (like FanBar) so AppKit doesn't draw a focus ring on launch
        DispatchQueue.main.async { [weak win] in
            win?.makeFirstResponder(nil)
        }
    }

    /// Switches directly to the About tab and kicks off a user-initiated GitHub Release check.
    public func selectAboutPaneAndCheckUpdates() {
        selectPane(.about, animated: false)
        updater.checkForUpdates(userInitiated: true)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    public func windowWillClose(_ notification: Notification) {
        updater.onStateChanged = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        onWindowClosed?()
    }

    public func windowDidBecomeKey(_ notification: Notification) {
        guard activePane == .permissions else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let sr = await LiveIconCapture.verifyScreenRecordingLive(allowScreenCaptureKitProbe: false)
            let snap = (AXDiscoveryService.isAccessibilityTrusted, self.engine.nativeHider.hasAccess, sr)
            if self.activePane == .permissions {
                let changed = self.lastPermissionSnapshot.map { $0 != snap } ?? true
                if changed {
                    self.selectPane(.permissions, animated: false)
                }
            }
        }
    }

    private func installTabShortcutMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window else { return event }
            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard mods == .command, let ch = event.charactersIgnoringModifiers else { return event }
            let panes = SettingsPaneID.allCases
            if let num = Int(ch), num >= 1, num <= panes.count {
                self.selectPane(panes[num - 1], animated: true)
                return nil
            }
            return event
        }
    }

    // MARK: - NSToolbarDelegate

    public func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPaneID.allCases.map(\.toolbarID)
    }

    public func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPaneID.allCases.map(\.toolbarID)
    }

    public func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPaneID.allCases.map(\.toolbarID)
    }

    public func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let pane = SettingsPaneID.allCases.first(where: { $0.toolbarID == itemIdentifier }) else {
            return nil
        }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = pane.title
        item.paletteLabel = pane.title
        item.toolTip = pane.title
        item.image = NSImage(systemSymbolName: pane.symbolName, accessibilityDescription: pane.title)
        item.target = self
        item.action = #selector(handleToolbarSelect(_:))
        return item
    }

    @objc private func handleToolbarSelect(_ sender: NSToolbarItem) {
        guard let pane = SettingsPaneID.allCases.first(where: { $0.toolbarID == sender.itemIdentifier }) else {
            return
        }
        selectPane(pane, animated: true)
    }

    private func selectPane(_ pane: SettingsPaneID, animated: Bool) {
        activePane = pane
        window?.toolbar?.selectedItemIdentifier = pane.toolbarID
        window?.title = "Niche · \(pane.title)"

        let docView: NSView
        switch pane {
        case .general: docView = buildGeneralPane()
        case .appearance: docView = buildAppearancePane()
        case .organize: docView = buildOrganizePane()
        case .permissions: docView = buildPermissionsPane()
        case .about: docView = buildAboutPane()
        }

        guard let win = window else { return }
        let visibleHeight = (win.screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        let maxContentH = min(NicheSettingsChrome.maxVisibleHeight, max(320, visibleHeight - 100))
        let fittedH = min(max(260, docView.frame.height), maxContentH)
        let targetContentSize = NSSize(width: NicheSettingsChrome.contentWidth, height: fittedH)

        // Wrap in a crisp overlay-scrollbar NSScrollView (identical to FanBar's 560×≤600 scrolling pane)
        let scroll = NSScrollView(frame: NSRect(origin: .zero, size: targetContentSize))
        scroll.drawsBackground = true
        scroll.backgroundColor = .windowBackgroundColor
        scroll.hasVerticalScroller = docView.frame.height > fittedH + 1
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.documentView = docView

        let currentFrame = win.frame
        let newFrameRect = win.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize))
        var targetFrame = NSRect(
            x: currentFrame.origin.x,
            y: currentFrame.maxY - newFrameRect.height,
            width: newFrameRect.width,
            height: newFrameRect.height
        )
        if let visible = (win.screen ?? NSScreen.main)?.visibleFrame {
            if targetFrame.minY < visible.minY { targetFrame.origin.y = visible.minY }
            if targetFrame.maxY > visible.maxY { targetFrame.origin.y = visible.maxY - targetFrame.height }
        }

        win.contentView = scroll
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                win.animator().setFrame(targetFrame, display: true)
            }
        } else {
            win.setFrame(targetFrame, display: true)
        }
        win.makeFirstResponder(nil)
    }

    // MARK: - Tab 1: General (FanBar-Style Inset Cards + Full-Bleed Menu Bar Banner)

    private func buildGeneralPane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 600))
        let s = store.settings
        var y = NicheSettingsChrome.topPadding

        // Section 1: 菜单栏 (Unified card with full-bleed top menu bar banner!)
        y = addSection(
            title: "菜单栏",
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            // Top full-bleed menu bar live preview banner
            let banner = MenuBarBannerPreviewView(
                logoConfig: s.logoConfig,
                frame: NSRect(x: 0, y: 0, width: cardW, height: 64)
            )
            menuBarPreview = banner
            card.addSubview(banner)
            cy += 64

            // Full-width subtle hairline under banner
            let bannerSep = InsetDividerView(frame: NSRect(x: 0, y: cy, width: cardW, height: 0.5))
            card.addSubview(bannerSep)
            cy += 0.5

            // Row 1: 图标样式 (inline compact 3-logo + expand tile)
            let allLogos = NicheLogoRenderer.shared.availableLogos()
            let compactStrip = buildCompactLogoStrip(allLogos: allLogos, settings: s)
            cy = appendStandardRow(
                title: "图标样式",
                detail: "选择显示在顶部菜单栏的 Niche 图标",
                control: compactStrip,
                into: card,
                cardW: cardW,
                y: cy
            )

            // Dependent Child Row: Expanded full 9-logo grid
            if isLogoPickerExpanded {
                cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
                let gridW = cardW - NicheSettingsChrome.rowHorizontalPadding * 2 - NicheSettingsChrome.childIndent
                let gridView = buildExpandedLogoGrid(allLogos: allLogos, settings: s, width: gridW)
                cy = appendCustomChildRow(content: gridView, into: card, cardW: cardW, y: cy)
            }

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            // Row 2: 图标颜色
            let colorSeg = makeSegmented(
                labels: ["单色", "纯色", "渐变"],
                selected: LogoColorMode.allCases.firstIndex(of: s.logoColorMode) ?? 0,
                width: 192,
                action: #selector(logoColorModeChanged(_:))
            )
            cy = appendStandardRow(
                title: "图标颜色",
                detail: s.logoColorMode == .monochrome ? "自动跟随系统菜单栏浅 / 深色" : "菜单栏将以自定义彩色显示",
                control: colorSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            // Dependent Child Row: Curated Swatches + Color Wells when solid / gradient is chosen
            if s.logoColorMode != .monochrome {
                cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
                let paletteW = cardW - NicheSettingsChrome.rowHorizontalPadding * 2 - NicheSettingsChrome.childIndent
                let paletteHost = FlippedView(frame: NSRect(x: 0, y: 0, width: paletteW, height: 32))
                populateLogoColorControls(into: paletteHost, settings: s)
                cy = appendCustomChildRow(content: paletteHost, into: card, cardW: cardW, y: cy)
            }

            return cy
        } + NicheSettingsChrome.sectionSpacing

        // Section 2: 唤出与交互 (Clean NSSwitch rows + dependent hover-delay child row)
        y = addSection(
            title: "唤出与交互",
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let hoverSwitch = makeSwitch(isOn: s.hoverTriggerEnabled, action: #selector(toggleHover(_:)))
            cy = appendStandardRow(
                title: "悬停自动展开壁龛",
                detail: "鼠标停留在 Niche 图标上静默展开，移开自动收起",
                control: hoverSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            if s.hoverTriggerEnabled {
                cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
                let sliderWrap = FlippedView(frame: NSRect(x: 0, y: 0, width: 224, height: 22))
                let slider = NSSlider(
                    value: Double(s.hoverOpenDelayMs),
                    minValue: 40,
                    maxValue: 400,
                    target: self,
                    action: #selector(hoverDelayChanged(_:))
                )
                slider.controlSize = .small
                slider.frame = NSRect(x: 0, y: 2, width: 158, height: 18)
                sliderWrap.addSubview(slider)

                let delayLbl = NSTextField(labelWithString: "\(s.hoverOpenDelayMs) ms")
                delayLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
                delayLbl.textColor = .secondaryLabelColor
                delayLbl.alignment = .right
                delayLbl.frame = NSRect(x: 164, y: 2, width: 60, height: 17)
                sliderWrap.addSubview(delayLbl)
                hoverDelayLabel = delayLbl

                cy = appendChildKeyValueRow(
                    title: "悬停防误触延迟",
                    detail: nil,
                    control: sliderWrap,
                    into: card,
                    cardW: cardW,
                    y: cy
                )
            } else {
                hoverDelayLabel = nil
            }

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let scrollSwitch = makeSwitch(isOn: s.scrollGestureEnabled, action: #selector(toggleScroll(_:)))
            cy = appendStandardRow(
                title: "菜单栏轻滑手势",
                detail: "在顶部菜单栏轻滑触控板或滚轮唤出与收起",
                control: scrollSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let autoCloseSwitch = makeSwitch(isOn: s.autoCloseAfterClick, action: #selector(toggleAutoClose(_:)))
            cy = appendStandardRow(
                title: "点击图标后自动收起",
                detail: "关闭后壁龛保持常开，适合连续操作多个后台应用",
                control: autoCloseSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            return cy
        } + NicheSettingsChrome.sectionSpacing

        // Section 3: 启动
        y = addSection(
            title: "启动",
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            let loginSwitch = makeSwitch(isOn: s.launchAtLogin, action: #selector(toggleLaunchAtLogin(_:)))
            return appendStandardRow(
                title: "登录 macOS 时自动启动",
                detail: "登录后自动常驻菜单栏",
                control: loginSwitch,
                into: card,
                cardW: cardW,
                y: 0
            )
        } + NicheSettingsChrome.bottomPadding

        canvas.frame = NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: y)
        return canvas
    }

    // MARK: - Tab 2: Appearance (Integrated Live Protruding-Arrow Stage + Clean Inset Cards)

    private func buildAppearancePane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 600))
        let s = store.settings
        var y = NicheSettingsChrome.topPadding

        let liveSamples = engine.items
            .filter { $0.isManageableItem }
            .prefix(8)
            .map { ($0.displayLabel, engine.iconCapture.icon(for: $0)) }

        // Section 1: 悬浮壁龛 (Live protruding-arrow stage + material + rim + shadow)
        y = addSection(
            title: "悬浮壁龛",
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let stage = AlcoveStagePreviewView(
                settings: s,
                sampleItems: liveSamples,
                frame: NSRect(x: 0, y: 0, width: cardW, height: 156)
            )
            alcovePreview = stage
            card.addSubview(stage)
            cy += 156

            let stageSep = InsetDividerView(frame: NSRect(x: 0, y: cy, width: cardW, height: 0.5))
            card.addSubview(stageSep)
            cy += 0.5

            let glassSeg = makeSegmented(
                labels: GlassThemeStyle.allCases.map(\.displayName),
                selected: GlassThemeStyle.allCases.firstIndex(of: s.glassTheme) ?? 0,
                width: 246,
                action: #selector(glassThemeSegChanged(_:))
            )
            let (nextY, detailLbl) = appendStandardRowReturningDetail(
                title: "材质",
                detail: glassNoteText(for: s.glassTheme),
                control: glassSeg,
                into: card,
                cardW: cardW,
                y: cy
            )
            glassDetailLabel = detailLbl
            cy = nextY

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let borderSwitch = makeSwitch(isOn: s.panelBorderEnabled, action: #selector(togglePanelBorder(_:)))
            cy = appendStandardRow(
                title: "细腻描边边框",
                detail: "沿圆角与顶部三角箭头连续勾勒 0.5pt 光学轮廓",
                control: borderSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let shadowSwitch = makeSwitch(isOn: s.panelShadowEnabled, action: #selector(togglePanelShadow(_:)))
            cy = appendStandardRow(
                title: "柔和圆角阴影",
                detail: "贴合面板与箭头轮廓的外廓悬浮阴影",
                control: shadowSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            return cy
        } + NicheSettingsChrome.sectionSpacing

        // Section 2: 排版与模块
        y = addSection(
            title: "排版与模块",
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let colSeg = makeSegmented(
                labels: GridColumnLayoutMode.allCases.map(\.displayName),
                selected: GridColumnLayoutMode.allCases.firstIndex(of: s.gridColumnMode) ?? 1,
                width: 288,
                action: #selector(gridColsChanged(_:))
            )
            cy = appendStandardRow(
                title: "网格列数",
                detail: nil,
                control: colSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            if s.gridColumnMode == .custom {
                cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
                let stepWrap = FlippedView(frame: NSRect(x: 0, y: 0, width: 78, height: 24))
                let valLbl = NSTextField(labelWithString: "\(s.gridColumns) 列")
                valLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
                valLbl.textColor = .labelColor
                valLbl.alignment = .right
                valLbl.frame = NSRect(x: 0, y: 3, width: 48, height: 18)
                stepWrap.addSubview(valLbl)
                customGridValueLabel = valLbl

                let stepper = NSStepper(frame: NSRect(x: 56, y: 0, width: 19, height: 24))
                stepper.minValue = 2
                stepper.maxValue = 12
                stepper.increment = 1
                stepper.integerValue = s.gridColumns
                stepper.valueWraps = false
                stepper.target = self
                stepper.action = #selector(customGridStepperChanged(_:))
                stepWrap.addSubview(stepper)

                cy = appendChildKeyValueRow(
                    title: "每行显示图标数",
                    detail: "支持 2–12 列",
                    control: stepWrap,
                    into: card,
                    cardW: cardW,
                    y: cy
                )
            } else {
                customGridValueLabel = nil
            }

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let listSwitch = makeSwitch(isOn: s.showAppNames, action: #selector(toggleShowNames(_:)))
            cy = appendStandardRow(
                title: "显示应用名称",
                detail: "切换为单列列表视图",
                control: listSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let mainDrawerSwitch = makeSwitch(isOn: s.showMainBarDrawerInAlcove, action: #selector(toggleMainBarDrawer(_:)))
            cy = appendStandardRow(
                title: "底部「主菜单栏」快拖区",
                detail: "在壁龛内展示可见主栏图标，支持上下互拖收纳与放回",
                control: mainDrawerSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let imeSwitch = makeSwitch(isOn: s.showInputSourceModule, action: #selector(toggleInputModule(_:)))
            cy = appendStandardRow(
                title: "独立输入法快捷切换条",
                detail: "已将原生输入法图标拖入壁龛时可关闭保持极简",
                control: imeSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            return cy
        } + NicheSettingsChrome.bottomPadding

        canvas.frame = NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: y)
        return canvas
    }

    // MARK: - Tab 3: Organize (Inset Group Card + Clean Interaction Guide Card)

    private func buildOrganizePane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 520))
        var y = NicheSettingsChrome.topPadding

        y = addSection(
            title: "壁龛分组",
            trailing: "\(store.groups.count) 个分组",
            footer: "仅有一个分组时，悬浮壁龛将自动隐藏分组标题以保持极简。",
            to: canvas,
            y: y
        ) { card, cardW in
            let listH: CGFloat = min(max(CGFloat(store.groups.count) * 40 + 8, 92), 188)
            let scroll = NSScrollView(frame: NSRect(x: 0, y: 4, width: cardW, height: listH))
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            scroll.scrollerStyle = .overlay
            scroll.borderType = .noBorder

            let table = NSTableView()
            table.backgroundColor = .clear
            table.rowHeight = 38
            table.intercellSpacing = .zero
            table.style = .plain
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("GroupName"))
            col.width = cardW
            table.addTableColumn(col)
            table.headerView = nil
            let bridge = GroupTableBridge(store: store, rowWidth: cardW)
            table.dataSource = bridge
            table.delegate = bridge
            scroll.documentView = table
            card.addSubview(scroll)
            groupTable = table
            groupDataSource = bridge

            var cy = listH + 6
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let barH: CGFloat = 46
            let addBtn = makeButton("新建分组", action: #selector(addGroupClicked))
            addBtn.frame = NSRect(x: NicheSettingsChrome.rowHorizontalPadding, y: cy + 9, width: 88, height: 28)
            card.addSubview(addBtn)

            let renameBtn = makeButton("重命名", action: #selector(renameGroupClicked))
            renameBtn.frame = NSRect(x: addBtn.frame.maxX + 8, y: cy + 9, width: 74, height: 28)
            card.addSubview(renameBtn)

            let delBtn = makeButton("删除", action: #selector(deleteGroupClicked))
            delBtn.frame = NSRect(x: cardW - NicheSettingsChrome.rowHorizontalPadding - 64, y: cy + 9, width: 64, height: 28)
            card.addSubview(delBtn)

            return cy + barH
        } + NicheSettingsChrome.sectionSpacing

        y = addSection(
            title: "快捷操作",
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0
            let tips: [(String, String)] = [
                ("⌘ + 拖动顶栏图标", "Niche 自动弹出壁龛，拖入面板松手即收纳隐藏"),
                ("左键 / 右键单击图标", "在点击位置就地镜像展开菜单或重定位应用弹窗"),
                ("向下拖出或 ⌥ + 右键", "放回主菜单栏，或跨分组自由排序")
            ]
            for (idx, tip) in tips.enumerated() {
                if idx > 0 { cy = appendInsetDivider(into: card, cardW: cardW, y: cy) }
                cy = appendStandardRow(
                    title: tip.0,
                    detail: tip.1,
                    control: NSView(frame: .zero),
                    into: card,
                    cardW: cardW,
                    y: cy
                )
            }
            return cy
        } + NicheSettingsChrome.bottomPadding

        canvas.frame = NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: y)
        return canvas
    }

    // MARK: - Tab 4: Permissions (FanBar GeneralStatusHeader + Clean Status Dot Rows)

    private func buildPermissionsPane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 540))
        var y = NicheSettingsChrome.topPadding

        let axOK = AXDiscoveryService.isAccessibilityTrusted
        let fdaOK = engine.nativeHider.hasAccess
        let srOK = LiveIconCapture.hasScreenRecordingPermission
        lastPermissionSnapshot = (axOK, fdaOK, srOK)

        // Top FanBar-style Status Summary Card
        let coreReady = axOK && fdaOK
        let summaryCard = InsetSettingsCard(frame: NSRect(x: NicheSettingsChrome.horizontalPadding, y: y, width: NicheSettingsChrome.cardWidth, height: 70))
        let iconSym = NSImageView(frame: NSRect(x: 16, y: 17, width: 24, height: 24))
        let symCfg = NSImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        iconSym.image = NSImage(
            systemSymbolName: coreReady ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
            accessibilityDescription: nil
        )?.withSymbolConfiguration(symCfg)
        iconSym.contentTintColor = coreReady ? NicheSettingsChrome.healthyGreen : NicheSettingsChrome.warningAmber
        summaryCard.addSubview(iconSym)

        let sumTitle = NSTextField(labelWithString: coreReady ? "核心权限已就绪" : "需要授权以启用完整能力")
        sumTitle.font = NSFont.systemFont(ofSize: 14.5, weight: .semibold)
        sumTitle.textColor = .labelColor
        sumTitle.frame = NSRect(x: 50, y: 14, width: NicheSettingsChrome.cardWidth - 66, height: 19)
        summaryCard.addSubview(sumTitle)

        let sumDetail = NSTextField(labelWithString: coreReady
            ? "零鼠标模拟隐藏、⌘ 拖入自动弹框与就地菜单展开均已激活。"
            : "请在下方开启「辅助功能」与「原生隐藏权限」，Niche 将自动刷新状态。")
        sumDetail.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        sumDetail.textColor = .secondaryLabelColor
        sumDetail.lineBreakMode = .byTruncatingTail
        sumDetail.frame = NSRect(x: 50, y: 37, width: NicheSettingsChrome.cardWidth - 66, height: 17)
        summaryCard.addSubview(sumDetail)

        canvas.addSubview(summaryCard)
        y += summaryCard.frame.height + NicheSettingsChrome.sectionSpacing

        // Section 1: 系统权限
        y = addSection(
            title: "系统权限",
            trailing: nil,
            footer: (!axOK || !srOK)
                ? "本地自签名版本覆盖更新后，若系统开关已开但未生效，可点击「重置」清除旧记录重新确认。"
                : "点击右侧「设置」可随时前往系统隐私设置查看授权状态。",
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let axButtons: [(String, Selector)] = axOK
                ? [("设置", #selector(openAXSettings))]
                : [("授权", #selector(openAXSettings)), ("重置", #selector(repairStaleAXPermissionClicked))]
            cy = appendStandardRow(
                title: "辅助功能",
                detail: "发现顶栏图标、⌘ 拖入自动弹框与就地展开菜单",
                control: makeStatusControlGroup(
                    statusText: axOK ? "已授权" : "需授权",
                    healthy: axOK,
                    buttons: axButtons
                ),
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let fdaButtons: [(String, Selector)] = fdaOK
                ? [("设置", #selector(openFDASettings))]
                : [("选文件…", #selector(requestScopedPlistAccess)), ("磁盘访问", #selector(openFDASettings))]
            cy = appendStandardRow(
                title: "原生隐藏权限",
                detail: "macOS 27 原生按应用隐藏，零鼠标打扰",
                control: makeStatusControlGroup(
                    statusText: fdaOK ? "已就绪" : "未授权",
                    healthy: fdaOK,
                    buttons: fdaButtons
                ),
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let srButtons: [(String, Selector)] = srOK
                ? [("设置", #selector(openSRSettings))]
                : [("检测", #selector(verifyOrOpenSRSettings)), ("重置", #selector(repairStaleSRPermissionClicked))]
            cy = appendStandardRow(
                title: "屏幕录制",
                detail: "仅清透玻璃自适应文字配色需要，可选",
                control: makeStatusControlGroup(
                    statusText: srOK ? "已授权" : "未生效",
                    healthy: srOK,
                    buttons: srButtons
                ),
                into: card,
                cardW: cardW,
                y: cy
            )

            return cy
        } + NicheSettingsChrome.sectionSpacing

        // Section 2: 运行环境
        y = addSection(
            title: "运行环境",
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            cy = appendKeyValueRow(title: "底层引擎", value: engine.backend.backendName, mono: true, into: card, cardW: cardW, y: cy)
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
            cy = appendKeyValueRow(
                title: "物理内存占用",
                value: String(format: "%.1f MB · Pure AppKit", MemoryTelemetry.physicalFootprintMB()),
                mono: true,
                into: card,
                cardW: cardW,
                y: cy
            )
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
            let glassSummary = SystemGlassEnvironment.localizedSummary()
                .replacingOccurrences(of: "系统液态玻璃：", with: "")
            cy = appendKeyValueRow(title: "系统液态玻璃", value: glassSummary, mono: false, into: card, cardW: cardW, y: cy)
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let revealBtn = makeButton("在访达中显示…", action: #selector(revealConfigInFinder))
            revealBtn.sizeToFit()
            revealBtn.frame.size = NSSize(width: revealBtn.frame.width + 8, height: 26)
            cy = appendStandardRow(
                title: "本地配置文件",
                detail: "~/Library/Application Support/Niche/layout.json",
                control: revealBtn,
                into: card,
                cardW: cardW,
                y: cy
            )

            return cy
        } + NicheSettingsChrome.bottomPadding

        canvas.frame = NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: y)
        return canvas
    }

    // MARK: - Tab 5: About (Clean Centered Identity + GitHub Release Updates + Inset Card + Quiet Footer)

    private func buildAboutPane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 580))
        let w = NicheSettingsChrome.contentWidth
        var y: CGFloat = 20

        updateRowDetailLabel = nil
        updateDownloadProgressBar = nil
        updateDownloadByteLabel = nil
        lastRenderedUpdateKind = updateStateKind(updater.state)

        // Crisp actual macOS AppIcon (Variant A Porcelain White when bundled, rendered Variant A squircle in dev runs)
        let iconSide: CGFloat = 64
        let iconView = NSImageView(frame: NSRect(x: (w - iconSide) / 2, y: y, width: iconSide, height: iconSide))
        iconView.imageScaling = .scaleProportionallyDown
        if Bundle.main.bundleURL.pathExtension == "app", let appIcon = NSApp.applicationIconImage {
            iconView.image = appIcon
        } else {
            iconView.image = makeFallbackAppIcon(side: iconSide)
        }
        canvas.addSubview(iconView)
        y += iconSide + 10

        let appName = NSTextField(labelWithString: "Niche")
        appName.font = NSFont.systemFont(ofSize: 20, weight: .bold)
        appName.textColor = .labelColor
        appName.alignment = .center
        appName.frame = NSRect(x: 32, y: y, width: w - 64, height: 24)
        canvas.addSubview(appName)
        y += 26

        let tagline = NSTextField(labelWithString: "给常驻后台的菜单栏应用，一方安静克制的壁龛")
        tagline.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        tagline.textColor = .secondaryLabelColor
        tagline.alignment = .center
        tagline.frame = NSRect(x: 32, y: y, width: w - 64, height: 18)
        canvas.addSubview(tagline)
        y += 20

        let ver = updater.currentVersionString
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
        let verLabel = NSTextField(labelWithString: "Version \(ver) (\(build)) · Pure AppKit · macOS 15–27")
        verLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        verLabel.textColor = .tertiaryLabelColor
        verLabel.alignment = .center
        verLabel.frame = NSRect(x: 32, y: y, width: w - 64, height: 16)
        canvas.addSubview(verLabel)
        y += 22

        // Section 1: 软件更新 (GitHub Release Auto-Update + Check Now)
        let s = store.settings
        y = addSection(
            title: "软件更新",
            trailing: "GitHub Releases",
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let autoSwitch = makeSwitch(isOn: s.autoUpdateEnabled, action: #selector(toggleAutoUpdate(_:)))
            cy = appendStandardRow(
                title: "自动更新",
                detail: "定期检查 GitHub Release，发现新版本后自动下载准备更新",
                control: autoSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let (rowTitle, rowDetail, rightControl) = buildUpdateStatusRowSpec(state: updater.state, currentVersion: ver)
            let (nextY, detailLbl) = appendStandardRowReturningDetail(
                title: rowTitle,
                detail: rowDetail,
                control: rightControl,
                into: card,
                cardW: cardW,
                y: cy
            )
            updateRowDetailLabel = detailLbl
            cy = nextY

            // Dependent child row for active download progress OR release summary link
            switch updater.state {
            case .downloading(_, let progress, let received, let total):
                cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
                let innerW = cardW - NicheSettingsChrome.rowHorizontalPadding * 2 - NicheSettingsChrome.childIndent
                let progWrap = FlippedView(frame: NSRect(x: 0, y: 0, width: innerW, height: 26))

                let bar = NSProgressIndicator(frame: NSRect(x: 0, y: 4, width: innerW - 122, height: 16))
                bar.isIndeterminate = false
                bar.minValue = 0
                bar.maxValue = 1
                bar.doubleValue = progress
                bar.style = .bar
                progWrap.addSubview(bar)
                updateDownloadProgressBar = bar

                let bytesLbl = NSTextField(labelWithString: formatDownloadBytes(received: received, total: total))
                bytesLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
                bytesLbl.textColor = .secondaryLabelColor
                bytesLbl.alignment = .right
                bytesLbl.frame = NSRect(x: innerW - 116, y: 5, width: 116, height: 15)
                progWrap.addSubview(bytesLbl)
                updateDownloadByteLabel = bytesLbl

                cy = appendCustomChildRow(content: progWrap, into: card, cardW: cardW, y: cy)

            case .available(let release, _), .readyToInstall(let release, _, _):
                cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
                let noteText = release.shortReleaseSummary
                let viewBtn = makeButton("查看日志", action: #selector(openLatestReleasePage))
                viewBtn.sizeToFit()
                viewBtn.frame.size = NSSize(width: max(viewBtn.frame.width + 6, 72), height: 24)
                cy = appendChildKeyValueRow(
                    title: noteText.isEmpty ? "GitHub Release \(release.tagName)" : noteText,
                    detail: nil,
                    control: viewBtn,
                    into: card,
                    cardW: cardW,
                    y: cy
                )

            default:
                break
            }

            return cy
        } + 18

        // Section 2: 项目信息
        y = addSection(
            title: "项目信息",
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0
            cy = appendKeyValueRow(title: "设计理念", value: "单图标零打扰 · 原生液态玻璃 · 轻量常驻", mono: false, into: card, cardW: cardW, y: cy)
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
            cy = appendKeyValueRow(title: "运行系统", value: ProcessInfo.processInfo.operatingSystemVersionString, mono: false, into: card, cardW: cardW, y: cy)
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
            cy = appendKeyValueRow(title: "开源协议", value: "MIT License", mono: false, into: card, cardW: cardW, y: cy)
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let openBtn = makeButton("打开配置目录…", action: #selector(openDataFolder))
            openBtn.sizeToFit()
            openBtn.frame.size = NSSize(width: openBtn.frame.width + 8, height: 28)
            cy = appendStandardRow(title: "数据目录", detail: nil, control: openBtn, into: card, cardW: cardW, y: cy)
            return cy
        } + 16

        // FanBar-style quiet centered open-source link footer
        let freeTxt = NSTextField(labelWithString: "Niche 免费开源")
        freeTxt.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        freeTxt.textColor = .tertiaryLabelColor
        freeTxt.sizeToFit()

        let ghLink = QuietFooterLinkButton(title: "GitHub 仓库", symbol: "star", target: self, action: #selector(openGitHubRepo))
        let licLink = QuietFooterLinkButton(title: "MIT 许可", target: self, action: #selector(openLicensePage))
        let issLink = QuietFooterLinkButton(title: "反馈建议", target: self, action: #selector(openIssuesPage))

        func makeDot() -> NSTextField {
            let d = NSTextField(labelWithString: "·")
            d.font = NSFont.systemFont(ofSize: 11.5)
            d.textColor = .tertiaryLabelColor
            d.sizeToFit()
            return d
        }

        let footerViews: [NSView] = [freeTxt, makeDot(), ghLink, makeDot(), licLink, makeDot(), issLink]
        let gap: CGFloat = 6
        let totalW = footerViews.reduce(0) { $0 + $1.frame.width } + gap * CGFloat(footerViews.count - 1)
        var fx = (w - totalW) / 2
        for v in footerViews {
            v.frame.origin = NSPoint(x: fx, y: y + (20 - v.frame.height) / 2)
            canvas.addSubview(v)
            fx += v.frame.width + gap
        }
        y += 38

        canvas.frame = NSRect(x: 0, y: 0, width: w, height: y)
        return canvas
    }

    private func buildUpdateStatusRowSpec(
        state: GitHubReleaseUpdater.UpdateState,
        currentVersion: String
    ) -> (title: String, detail: String, control: NSView) {
        switch state {
        case .idle:
            let btn = makeButton("检查更新", action: #selector(checkForUpdatesClicked))
            btn.sizeToFit()
            btn.frame.size = NSSize(width: max(btn.frame.width + 12, 86), height: 28)
            return ("检测更新", "当前版本 v\(currentVersion) · 检查 GitHub 最新版本", btn)

        case .checking:
            let wrap = FlippedView(frame: NSRect(x: 0, y: 0, width: 78, height: 28))
            let spin = NSProgressIndicator(frame: NSRect(x: 6, y: 6, width: 16, height: 16))
            spin.style = .spinning
            spin.controlSize = .small
            spin.startAnimation(nil)
            wrap.addSubview(spin)
            let lbl = NSTextField(labelWithString: "检查中…")
            lbl.font = NSFont.systemFont(ofSize: 12)
            lbl.textColor = .secondaryLabelColor
            lbl.frame = NSRect(x: 26, y: 6, width: 52, height: 16)
            wrap.addSubview(lbl)
            return ("正在检查更新", "正在连接 GitHub Release (zzephyrxx/Niche)", wrap)

        case .upToDate(_, let note):
            let detail = note.map { "当前版本 v\(currentVersion) · \($0)" } ?? "当前版本 v\(currentVersion) · 刚刚检查"
            let ctrl = makeStatusControlGroup(
                statusText: "已是最新",
                healthy: true,
                buttons: [("检查更新", #selector(checkForUpdatesClicked))],
                regularButtons: true
            )
            return ("检测更新", detail, ctrl)

        case .available(let release, let pkg):
            let actionTitle = pkg != nil ? "下载更新" : "前往下载"
            let btn = makeButton(actionTitle, action: #selector(downloadUpdateClicked))
            btn.bezelColor = .controlAccentColor
            btn.sizeToFit()
            btn.frame.size = NSSize(width: max(btn.frame.width + 12, 88), height: 28)
            let detail = pkg != nil
                ? "检测到 \(release.tagName)（当前 v\(currentVersion)）"
                : "检测到 \(release.tagName)，请前往 GitHub 下载"
            return ("发现新版本", detail, btn)

        case .downloading(let release, let progress, _, _):
            let pct = Int((progress * 100.0).rounded())
            let btn = makeButton("取消", action: #selector(cancelUpdateDownloadClicked))
            btn.sizeToFit()
            btn.frame.size = NSSize(width: max(btn.frame.width + 12, 64), height: 28)
            return ("正在下载 \(release.tagName)", "自动下载安装包中… \(pct)%", btn)

        case .verifying(let release):
            let wrap = FlippedView(frame: NSRect(x: 0, y: 0, width: 78, height: 28))
            let spin = NSProgressIndicator(frame: NSRect(x: 6, y: 6, width: 16, height: 16))
            spin.style = .spinning
            spin.controlSize = .small
            spin.startAnimation(nil)
            wrap.addSubview(spin)
            let lbl = NSTextField(labelWithString: "校验中…")
            lbl.font = NSFont.systemFont(ofSize: 12)
            lbl.textColor = .secondaryLabelColor
            lbl.frame = NSRect(x: 26, y: 6, width: 52, height: 16)
            wrap.addSubview(lbl)
            return ("正在准备更新", "正在校验 \(release.tagName) 完整性与签名", wrap)

        case .readyToInstall(let release, _, _):
            let btn = makeButton("重启并更新", action: #selector(installReadyUpdateClicked))
            btn.bezelColor = .controlAccentColor
            btn.sizeToFit()
            btn.frame.size = NSSize(width: max(btn.frame.width + 12, 98), height: 28)
            return ("新版本 \(release.tagName) 已就绪", "已完成自动下载与校验，点击即可替换重启", btn)

        case .installing(let release):
            let wrap = FlippedView(frame: NSRect(x: 0, y: 0, width: 78, height: 28))
            let spin = NSProgressIndicator(frame: NSRect(x: 6, y: 6, width: 16, height: 16))
            spin.style = .spinning
            spin.controlSize = .small
            spin.startAnimation(nil)
            wrap.addSubview(spin)
            let lbl = NSTextField(labelWithString: "安装中…")
            lbl.font = NSFont.systemFont(ofSize: 12)
            lbl.textColor = .secondaryLabelColor
            lbl.frame = NSRect(x: 26, y: 6, width: 52, height: 16)
            wrap.addSubview(lbl)
            return ("正在应用 \(release.tagName)", "即将重启 Niche 完成更新", wrap)

        case .failed(let message):
            let ctrl = makeStatusControlGroup(
                statusText: "未完成",
                healthy: false,
                buttons: [("重试", #selector(checkForUpdatesClicked))],
                regularButtons: true
            )
            return ("检测更新", message, ctrl)
        }
    }

    private func updateStateKind(_ state: GitHubReleaseUpdater.UpdateState) -> Int {
        switch state {
        case .idle: return 0
        case .checking: return 1
        case .upToDate: return 2
        case .available: return 3
        case .downloading: return 4
        case .verifying: return 5
        case .readyToInstall: return 6
        case .installing: return 7
        case .failed: return 8
        }
    }

    private func handleUpdaterStateChanged(_ newState: GitHubReleaseUpdater.UpdateState) {
        guard activePane == .about else { return }
        let newKind = updateStateKind(newState)
        if case .downloading(_, let progress, let received, let total) = newState,
           newKind == lastRenderedUpdateKind,
           let bar = updateDownloadProgressBar {
            let pct = Int((progress * 100.0).rounded())
            bar.doubleValue = progress
            updateRowDetailLabel?.stringValue = "自动下载安装包中… \(pct)%"
            updateDownloadByteLabel?.stringValue = formatDownloadBytes(received: received, total: total)
            return
        }
        selectPane(.about, animated: false)
    }

    private func formatDownloadBytes(received: Int64, total: Int64) -> String {
        let mb = 1024.0 * 1024.0
        let rMB = Double(received) / mb
        if total > 0 {
            let tMB = Double(total) / mb
            return String(format: "%.1f / %.1f MB", rMB, tMB)
        }
        return String(format: "%.1f MB", rMB)
    }

    private func makeFallbackAppIcon(side: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let inset = rect.insetBy(dx: 3, dy: 3)
            let squircle = NSBezierPath(roundedRect: inset, xRadius: inset.width * 0.225, yRadius: inset.height * 0.225)
            NSGraphicsContext.saveGraphicsState()
            let sh = NSShadow()
            sh.shadowColor = NSColor.black.withAlphaComponent(0.18)
            sh.shadowOffset = NSSize(width: 0, height: -2)
            sh.shadowBlurRadius = 5
            sh.set()
            NSColor(srgbRed: 0.975, green: 0.968, blue: 0.952, alpha: 1.0).setFill()
            squircle.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSColor.black.withAlphaComponent(0.08).setStroke()
            squircle.lineWidth = 0.75
            squircle.stroke()

            let glyph = NicheLogoRenderer.shared.image(
                config: LogoAppearanceConfig(logoID: "Niche-Peek", colorMode: .solid, primaryHex: "#171717", secondaryHex: "#171717"),
                pointSize: NSSize(width: inset.width * 0.56, height: inset.height * 0.56)
            )
            let gSide = inset.width * 0.56
            glyph.draw(in: NSRect(x: rect.midX - gSide / 2, y: rect.midY - gSide / 2, width: gSide, height: gSide))
            return true
        }
    }

    // MARK: - Logo Picker Subviews

    private func buildCompactLogoStrip(allLogos: [NicheLogoOption], settings: NicheSettings) -> NSView {
        logoTiles.removeAll()
        var shown = Array(allLogos.prefix(3))
        if !shown.contains(where: { $0.id == settings.logoID }),
           let activeOpt = allLogos.first(where: { $0.id == settings.logoID }) {
            if shown.count >= 3 { shown[2] = activeOpt } else { shown.append(activeOpt) }
        }
        let hiddenCount = max(0, allLogos.count - shown.count)
        let tileW: CGFloat = 44
        let tileH: CGFloat = 34
        let gap: CGFloat = 6
        let count = shown.count + (hiddenCount > 0 ? 1 : 0)
        let totalW = CGFloat(count) * tileW + CGFloat(max(count - 1, 0)) * gap
        let strip = FlippedView(frame: NSRect(x: 0, y: 0, width: totalW, height: tileH))

        for (i, opt) in shown.enumerated() {
            let f = NSRect(x: CGFloat(i) * (tileW + gap), y: 0, width: tileW, height: tileH)
            let tile = CustomLogoTileView(option: opt, selected: opt.id == settings.logoID, colorConfig: settings.logoConfig, frame: f)
            tile.onSelect = { [weak self] id in self?.selectLogo(id: id) }
            strip.addSubview(tile)
            logoTiles.append(tile)
        }

        if hiddenCount > 0 {
            let tf = NSRect(x: CGFloat(shown.count) * (tileW + gap), y: 0, width: tileW, height: tileH)
            let toggle = LogoExpandToggleTile(expanded: isLogoPickerExpanded, hiddenCount: hiddenCount, frame: tf)
            toggle.onToggle = { [weak self] in
                self?.isLogoPickerExpanded.toggle()
                self?.selectPane(.general, animated: true)
            }
            strip.addSubview(toggle)
        }
        return strip
    }

    private func buildExpandedLogoGrid(allLogos: [NicheLogoOption], settings: NicheSettings, width: CGFloat) -> NSView {
        let cols = 5
        let gap: CGFloat = 8
        let tileH: CGFloat = 38
        let tileW = floor((width - gap * CGFloat(cols - 1)) / CGFloat(cols))
        let rows = Int(ceil(Double(allLogos.count) / Double(cols)))
        let totalH = CGFloat(rows) * tileH + CGFloat(max(rows - 1, 0)) * gap
        let grid = FlippedView(frame: NSRect(x: 0, y: 0, width: width, height: totalH))

        for (idx, opt) in allLogos.enumerated() {
            let r = idx / cols
            let c = idx % cols
            let f = NSRect(x: CGFloat(c) * (tileW + gap), y: CGFloat(r) * (tileH + gap), width: tileW, height: tileH)
            let tile = CustomLogoTileView(option: opt, selected: opt.id == settings.logoID, colorConfig: settings.logoConfig, frame: f)
            tile.onSelect = { [weak self] id in self?.selectLogo(id: id) }
            grid.addSubview(tile)
            logoTiles.append(tile)
        }
        return grid
    }

    private func populateLogoColorControls(into host: NSView, settings: NicheSettings) {
        host.subviews.forEach { $0.removeFromSuperview() }
        solidSwatches.removeAll()
        gradientSwatches.removeAll()
        primaryColorWell = nil
        secondaryColorWell = nil

        let swSize: CGFloat = 26
        let step: CGFloat = 30
        var x: CGFloat = 0

        if settings.logoColorMode == .solid {
            for preset in NicheSettingsChrome.solidPresets {
                let sw = ColorSwatchView(
                    startHex: preset.hex,
                    tooltip: preset.name,
                    selected: settings.logoPrimaryHex.caseInsensitiveCompare(preset.hex) == .orderedSame,
                    frame: NSRect(x: x, y: 3, width: swSize, height: swSize)
                )
                sw.onSelect = { [weak self] in self?.applyLogoColors(primaryHex: preset.hex, secondaryHex: nil) }
                host.addSubview(sw)
                solidSwatches.append(sw)
                x += step
            }
            let sep = InsetDividerView(frame: NSRect(x: x + 6, y: 7, width: 1, height: 18))
            host.addSubview(sep)

            let lbl = NSTextField(labelWithString: "自选色")
            lbl.font = NSFont.systemFont(ofSize: 12)
            lbl.textColor = .secondaryLabelColor
            lbl.frame = NSRect(x: x + 16, y: 8, width: 42, height: 16)
            host.addSubview(lbl)

            let well = NSColorWell(frame: NSRect(x: x + 62, y: 3, width: 42, height: 26))
            well.color = NSColor.fromHex(settings.logoPrimaryHex) ?? .systemBlue
            well.target = self
            well.action = #selector(primaryColorWellChanged(_:))
            host.addSubview(well)
            primaryColorWell = well
        } else if settings.logoColorMode == .gradient {
            for preset in NicheSettingsChrome.gradientPresets {
                let isMatch = settings.logoPrimaryHex.caseInsensitiveCompare(preset.startHex) == .orderedSame
                    && settings.logoSecondaryHex.caseInsensitiveCompare(preset.endHex) == .orderedSame
                let sw = ColorSwatchView(
                    startHex: preset.startHex,
                    endHex: preset.endHex,
                    tooltip: "\(preset.name)渐变",
                    selected: isMatch,
                    frame: NSRect(x: x, y: 3, width: swSize, height: swSize)
                )
                sw.onSelect = { [weak self] in self?.applyLogoColors(primaryHex: preset.startHex, secondaryHex: preset.endHex) }
                host.addSubview(sw)
                gradientSwatches.append(sw)
                x += step
            }
            let sep = InsetDividerView(frame: NSRect(x: x + 6, y: 7, width: 1, height: 18))
            host.addSubview(sep)

            let l1 = NSTextField(labelWithString: "起")
            l1.font = NSFont.systemFont(ofSize: 12)
            l1.textColor = .secondaryLabelColor
            l1.frame = NSRect(x: x + 16, y: 8, width: 16, height: 16)
            host.addSubview(l1)

            let w1 = NSColorWell(frame: NSRect(x: x + 34, y: 3, width: 38, height: 26))
            w1.color = NSColor.fromHex(settings.logoPrimaryHex) ?? .systemBlue
            w1.target = self
            w1.action = #selector(primaryColorWellChanged(_:))
            host.addSubview(w1)
            primaryColorWell = w1

            let arrow = NSTextField(labelWithString: "→")
            arrow.font = NSFont.systemFont(ofSize: 12)
            arrow.textColor = .tertiaryLabelColor
            arrow.alignment = .center
            arrow.frame = NSRect(x: x + 74, y: 8, width: 18, height: 16)
            host.addSubview(arrow)

            let w2 = NSColorWell(frame: NSRect(x: x + 94, y: 3, width: 38, height: 26))
            w2.color = NSColor.fromHex(settings.logoSecondaryHex) ?? .systemPurple
            w2.target = self
            w2.action = #selector(secondaryColorWellChanged(_:))
            host.addSubview(w2)
            secondaryColorWell = w2
        }
    }

    // MARK: - FanBar-Style Section & Row Builders

    private func addSection(
        title: String,
        trailing: String?,
        footer: String?,
        to canvas: NSView,
        y startY: CGFloat,
        buildCard: (InsetSettingsCard, CGFloat) -> CGFloat
    ) -> CGFloat {
        var y = startY
        let padX = NicheSettingsChrome.horizontalPadding
        let cardW = NicheSettingsChrome.cardWidth
        let textInset = NicheSettingsChrome.rowHorizontalPadding

        // Section Header (12pt semibold secondary, aligned to row text inside card)
        let hdr = NSTextField(labelWithString: title)
        hdr.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        hdr.textColor = .secondaryLabelColor
        hdr.frame = NSRect(x: padX + textInset, y: y, width: cardW - textInset * 2 - 150, height: 16)
        canvas.addSubview(hdr)

        if let trailing {
            let tr = NSTextField(labelWithString: trailing)
            tr.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            tr.textColor = .secondaryLabelColor
            tr.alignment = .right
            tr.sizeToFit()
            let trW = min(max(tr.frame.width + 4, 90), 180)
            tr.frame = NSRect(x: padX + cardW - textInset - trW, y: y + 1, width: trW, height: 15)
            canvas.addSubview(tr)
        }
        y += 16 + NicheSettingsChrome.headerToCardSpacing

        let card = InsetSettingsCard(frame: NSRect(x: padX, y: y, width: cardW, height: 44))
        let cardH = buildCard(card, cardW)
        card.frame = NSRect(x: padX, y: y, width: cardW, height: cardH)
        canvas.addSubview(card)
        y += cardH

        if let footer, !footer.isEmpty {
            let ftr = NSTextField(wrappingLabelWithString: footer)
            ftr.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
            ftr.textColor = .secondaryLabelColor
            let ftrW = cardW - textInset * 2
            let fitted = ftr.sizeThatFits(NSSize(width: ftrW, height: 120))
            ftr.frame = NSRect(x: padX + textInset, y: y + 6, width: ftrW, height: ceil(fitted.height))
            canvas.addSubview(ftr)
            y += 6 + ceil(fitted.height)
        }

        return y
    }

    private func appendStandardRow(
        title: String,
        detail: String?,
        control: NSView,
        into card: NSView,
        cardW: CGFloat,
        y: CGFloat
    ) -> CGFloat {
        appendStandardRowReturningDetail(title: title, detail: detail, control: control, into: card, cardW: cardW, y: y).nextY
    }

    private func appendStandardRowReturningDetail(
        title: String,
        detail: String?,
        control: NSView,
        into card: NSView,
        cardW: CGFloat,
        y: CGFloat
    ) -> (nextY: CGFloat, detailLabel: NSTextField?) {
        let padX = NicheSettingsChrome.rowHorizontalPadding
        let padY = NicheSettingsChrome.rowVerticalPadding
        let ctrlW = control.frame.width
        let ctrlH = control.frame.height
        let textW = max(120, cardW - padX * 2 - (ctrlW > 0 ? ctrlW + 14 : 0))

        let titleLbl = NSTextField(labelWithString: title)
        titleLbl.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        titleLbl.textColor = .labelColor
        titleLbl.lineBreakMode = .byTruncatingTail

        var detailLbl: NSTextField?
        var textBlockH: CGFloat = 18
        if let detail, !detail.isEmpty {
            let d = NSTextField(wrappingLabelWithString: detail)
            d.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
            d.textColor = .secondaryLabelColor
            let dFit = d.sizeThatFits(NSSize(width: textW, height: 80))
            let dH = ceil(dFit.height)
            d.frame = NSRect(x: 0, y: 20, width: textW, height: dH)
            detailLbl = d
            textBlockH = 20 + dH
        }

        let rowH = max(NicheSettingsChrome.rowMinHeight, max(textBlockH, ctrlH) + padY * 2)
        let textStartY = y + (rowH - textBlockH) / 2
        titleLbl.frame = NSRect(x: padX, y: textStartY, width: textW, height: 18)
        card.addSubview(titleLbl)

        if let d = detailLbl {
            d.frame = NSRect(x: padX, y: textStartY + 20, width: textW, height: d.frame.height)
            card.addSubview(d)
        }

        if ctrlW > 0 {
            control.frame.origin = NSPoint(x: cardW - padX - ctrlW, y: y + (rowH - ctrlH) / 2)
            card.addSubview(control)
        }

        return (y + rowH, detailLbl)
    }

    private func appendKeyValueRow(
        title: String,
        value: String,
        mono: Bool,
        into card: NSView,
        cardW: CGFloat,
        y: CGFloat
    ) -> CGFloat {
        let valLbl = NSTextField(labelWithString: value)
        valLbl.font = mono
            ? NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            : NSFont.systemFont(ofSize: 12.5, weight: .regular)
        valLbl.textColor = .secondaryLabelColor
        valLbl.alignment = .right
        valLbl.lineBreakMode = .byTruncatingMiddle
        valLbl.sizeToFit()
        let maxW = cardW - NicheSettingsChrome.rowHorizontalPadding * 2 - 120
        valLbl.frame.size = NSSize(width: min(valLbl.frame.width + 4, maxW), height: 17)
        return appendStandardRow(title: title, detail: nil, control: valLbl, into: card, cardW: cardW, y: y)
    }

    private func appendChildKeyValueRow(
        title: String,
        detail: String?,
        control: NSView,
        into card: NSView,
        cardW: CGFloat,
        y: CGFloat
    ) -> CGFloat {
        let padX = NicheSettingsChrome.rowHorizontalPadding
        let leftX = padX + NicheSettingsChrome.childIndent
        let ctrlW = control.frame.width
        let ctrlH = control.frame.height
        let textW = max(100, cardW - leftX - padX - ctrlW - 12)

        let titleLbl = NSTextField(labelWithString: title)
        titleLbl.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        titleLbl.textColor = .labelColor

        var detailLbl: NSTextField?
        var textBlockH: CGFloat = 17
        if let detail, !detail.isEmpty {
            let d = NSTextField(labelWithString: detail)
            d.font = NSFont.systemFont(ofSize: 11, weight: .regular)
            d.textColor = .secondaryLabelColor
            detailLbl = d
            textBlockH = 33
        }

        let rowH = max(40, max(textBlockH, ctrlH) + 16)
        let bg = ChildRowBackgroundView(frame: NSRect(x: 0, y: y, width: cardW, height: rowH))
        card.addSubview(bg)

        let textStartY = (rowH - textBlockH) / 2
        titleLbl.frame = NSRect(x: leftX, y: textStartY, width: textW, height: 17)
        bg.addSubview(titleLbl)
        if let d = detailLbl {
            d.frame = NSRect(x: leftX, y: textStartY + 18, width: textW, height: 15)
            bg.addSubview(d)
        }
        control.frame.origin = NSPoint(x: cardW - padX - ctrlW, y: (rowH - ctrlH) / 2)
        bg.addSubview(control)
        return y + rowH
    }

    private func appendCustomChildRow(content: NSView, into card: NSView, cardW: CGFloat, y: CGFloat) -> CGFloat {
        let padX = NicheSettingsChrome.rowHorizontalPadding
        let leftX = padX + NicheSettingsChrome.childIndent
        let rowH = content.frame.height + 16
        let bg = ChildRowBackgroundView(frame: NSRect(x: 0, y: y, width: cardW, height: rowH))
        content.frame.origin = NSPoint(x: leftX, y: 8)
        bg.addSubview(content)
        card.addSubview(bg)
        return y + rowH
    }

    private func appendInsetDivider(into card: NSView, cardW: CGFloat, y: CGFloat) -> CGFloat {
        let padX = NicheSettingsChrome.rowHorizontalPadding
        let div = InsetDividerView(frame: NSRect(x: padX, y: y, width: cardW - padX * 2, height: 0.5))
        card.addSubview(div)
        return y + 0.5
    }

    // MARK: - Native Control Factories

    private func makeSwitch(isOn: Bool, action: Selector) -> NSSwitch {
        let sw = NSSwitch()
        sw.controlSize = .small
        sw.state = isOn ? .on : .off
        sw.target = self
        sw.action = action
        sw.sizeToFit()
        return sw
    }

    private func makeSegmented(labels: [String], selected: Int, width: CGFloat, action: Selector) -> NSSegmentedControl {
        let seg = NSSegmentedControl(labels: labels, trackingMode: .selectOne, target: self, action: action)
        seg.controlSize = .regular
        seg.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        seg.selectedSegment = max(0, min(selected, labels.count - 1))
        seg.frame = NSRect(x: 0, y: 0, width: width, height: 24)
        return seg
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.bezelStyle = .rounded
        btn.controlSize = .regular
        btn.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        return btn
    }

    /// FanBar-style subtle status dot + concise text + native button(s).
    private func makeStatusControlGroup(
        statusText: String,
        healthy: Bool,
        buttons: [(String, Selector)],
        regularButtons: Bool = false
    ) -> NSView {
        let color = healthy ? NicheSettingsChrome.healthyGreen : NicheSettingsChrome.warningAmber
        let statusLbl = NSTextField(labelWithString: statusText)
        statusLbl.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        statusLbl.textColor = healthy ? .secondaryLabelColor : color
        statusLbl.sizeToFit()

        let btnHeight: CGFloat = regularButtons ? 28 : 24
        var builtButtons: [NSButton] = []
        for (title, act) in buttons {
            let b = NSButton(title: title, target: self, action: act)
            b.bezelStyle = .rounded
            b.controlSize = regularButtons ? .regular : .small
            b.font = NSFont.systemFont(ofSize: regularButtons ? 12.5 : 12, weight: .regular)
            b.sizeToFit()
            let extraW: CGFloat = regularButtons ? 12 : 8
            let minW: CGFloat = regularButtons ? 82 : 52
            b.frame.size = NSSize(width: max(b.frame.width + extraW, minW), height: btnHeight)
            builtButtons.append(b)
        }

        let dotSide: CGFloat = 6.5
        let statusGroupW = dotSide + 6 + statusLbl.frame.width
        let btnsW = builtButtons.reduce(0) { $0 + $1.frame.width } + CGFloat(max(builtButtons.count - 1, 0)) * 6
        let totalW = statusGroupW + 12 + btnsW
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: totalW, height: btnHeight))

        let dot = NSView(frame: NSRect(x: 0, y: (btnHeight - dotSide) / 2, width: dotSide, height: dotSide))
        dot.wantsLayer = true
        dot.layer?.cornerRadius = dotSide / 2
        dot.layer?.backgroundColor = color.cgColor
        container.addSubview(dot)

        statusLbl.frame.origin = NSPoint(x: dotSide + 6, y: (btnHeight - statusLbl.frame.height) / 2)
        container.addSubview(statusLbl)

        var bx = statusGroupW + 12
        for b in builtButtons {
            b.frame.origin = NSPoint(x: bx, y: 0)
            container.addSubview(b)
            bx += b.frame.width + 6
        }
        return container
    }

    private func glassNoteText(for theme: GlassThemeStyle) -> String {
        switch theme {
        case .auto:
            return SystemGlassEnvironment.localizedSummary()
        case .clear:
            return "纯净高透液态玻璃，自动适配背景文字清晰度"
        case .tinted:
            return "深色近黑、浅色瓷白的柔和微透质感"
        }
    }

    // MARK: - Actions

    private func selectLogo(id: String) {
        var s = store.settings
        s.logoID = id
        store.settings = s
        engine.hider.logoConfig = s.logoConfig
        menuBarPreview?.logoConfig = s.logoConfig
        for tile in logoTiles {
            tile.isSelected = (tile.option.id == id)
        }
        onSettingsChanged?()
    }

    @objc private func logoColorModeChanged(_ sender: NSSegmentedControl) {
        let modes = LogoColorMode.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < modes.count else { return }
        var s = store.settings
        s.logoColorMode = modes[sender.selectedSegment]
        store.settings = s
        engine.hider.logoConfig = s.logoConfig
        selectPane(.general, animated: true)
        onSettingsChanged?()
    }

    private func applyLogoColors(primaryHex: String, secondaryHex: String?) {
        var s = store.settings
        s.logoPrimaryHex = primaryHex
        if let secondaryHex { s.logoSecondaryHex = secondaryHex }
        store.settings = s
        syncLiveLogoAppearance(s)
    }

    @objc private func primaryColorWellChanged(_ sender: NSColorWell) {
        var s = store.settings
        s.logoPrimaryHex = sender.color.hexString
        store.settings = s
        syncLiveLogoAppearance(s)
    }

    @objc private func secondaryColorWellChanged(_ sender: NSColorWell) {
        var s = store.settings
        s.logoSecondaryHex = sender.color.hexString
        store.settings = s
        syncLiveLogoAppearance(s)
    }

    private func syncLiveLogoAppearance(_ s: NicheSettings) {
        engine.hider.logoConfig = s.logoConfig
        menuBarPreview?.logoConfig = s.logoConfig
        for tile in logoTiles { tile.colorConfig = s.logoConfig }
        primaryColorWell?.color = NSColor.fromHex(s.logoPrimaryHex) ?? .systemBlue
        secondaryColorWell?.color = NSColor.fromHex(s.logoSecondaryHex) ?? .systemPurple
        for sw in solidSwatches {
            sw.isSelected = sw.startHex.caseInsensitiveCompare(s.logoPrimaryHex) == .orderedSame
        }
        for sw in gradientSwatches {
            sw.isSelected = sw.startHex.caseInsensitiveCompare(s.logoPrimaryHex) == .orderedSame
                && (sw.endHex?.caseInsensitiveCompare(s.logoSecondaryHex) == .orderedSame)
        }
        onSettingsChanged?()
    }

    @objc private func glassThemeSegChanged(_ sender: NSSegmentedControl) {
        let cases = GlassThemeStyle.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < cases.count else { return }
        let chosen = cases[sender.selectedSegment]
        var s = store.settings
        s.glassTheme = chosen
        store.settings = s
        glassDetailLabel?.stringValue = glassNoteText(for: chosen)
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func togglePanelBorder(_ sender: NSSwitch) {
        var s = store.settings
        s.panelBorderEnabled = sender.state == .on
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func togglePanelShadow(_ sender: NSSwitch) {
        var s = store.settings
        s.panelShadowEnabled = sender.state == .on
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        var s = store.settings
        s.launchAtLogin = enabled
        store.settings = s
        onLaunchAtLoginToggled?(enabled)
    }

    @objc private func toggleHover(_ sender: NSSwitch) {
        var s = store.settings
        s.hoverTriggerEnabled = sender.state == .on
        store.settings = s
        selectPane(.general, animated: true)
        onSettingsChanged?()
    }

    @objc private func hoverDelayChanged(_ sender: NSSlider) {
        let ms = Int(sender.doubleValue.rounded())
        hoverDelayLabel?.stringValue = "\(ms) ms"
        var s = store.settings
        s.hoverOpenDelayMs = ms
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleScroll(_ sender: NSSwitch) {
        var s = store.settings
        s.scrollGestureEnabled = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleAutoClose(_ sender: NSSwitch) {
        var s = store.settings
        s.autoCloseAfterClick = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleShowNames(_ sender: NSSwitch) {
        var s = store.settings
        s.showAppNames = sender.state == .on
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func gridColsChanged(_ sender: NSSegmentedControl) {
        let modes = GridColumnLayoutMode.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < modes.count else { return }
        let chosen = modes[sender.selectedSegment]
        var s = store.settings
        let prevWasCustom = (s.gridColumnMode == .custom)
        s.gridColumnMode = chosen
        switch chosen {
        case .fixed3: s.gridColumns = 3
        case .fixed4: s.gridColumns = 4
        case .fixed5: s.gridColumns = 5
        case .singleRow: break
        case .custom:
            if s.gridColumns < 2 || s.gridColumns > 12 { s.gridColumns = 6 }
        }
        store.settings = s
        if prevWasCustom != (chosen == .custom) {
            selectPane(.appearance, animated: true)
        } else {
            alcovePreview?.update(from: s)
        }
        onSettingsChanged?()
    }

    @objc private func customGridStepperChanged(_ sender: NSStepper) {
        let val = min(max(sender.integerValue, 2), 12)
        var s = store.settings
        s.gridColumnMode = .custom
        s.gridColumns = val
        store.settings = s
        customGridValueLabel?.stringValue = "\(val) 列"
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func toggleInputModule(_ sender: NSSwitch) {
        var s = store.settings
        s.showInputSourceModule = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleMainBarDrawer(_ sender: NSSwitch) {
        var s = store.settings
        s.showMainBarDrawerInAlcove = sender.state == .on
        store.settings = s
        if s.showMainBarDrawerInAlcove {
            engine.refresh(forceFullScan: true)
        }
        onSettingsChanged?()
    }

    @objc private func addGroupClicked() {
        let alert = NSAlert()
        alert.messageText = "新建壁龛分组"
        alert.informativeText = "分组将在壁龛中以极简细线区隔，支持跨分组拖拽排序。"
        alert.addButton(withTitle: "创建")
        alert.addButton(withTitle: "取消")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        field.placeholderString = "例如：开发工具"
        alert.accessoryView = field
        if alert.runModal() == .alertFirstButtonReturn {
            store.addGroup(name: field.stringValue)
            selectPane(.organize, animated: true)
            onSettingsChanged?()
        }
    }

    @objc private func renameGroupClicked() {
        guard let row = groupTable?.selectedRow, row >= 0, row < store.groups.count else { return }
        let target = store.groups[row]
        let alert = NSAlert()
        alert.messageText = "重命名分组"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        field.stringValue = target.name
        alert.accessoryView = field
        if alert.runModal() == .alertFirstButtonReturn {
            store.renameGroup(id: target.id, to: field.stringValue)
            groupTable?.reloadData()
            onSettingsChanged?()
        }
    }

    @objc private func deleteGroupClicked() {
        guard let row = groupTable?.selectedRow, row >= 0, row < store.groups.count, store.groups.count > 1 else { return }
        store.deleteGroup(id: store.groups[row].id)
        selectPane(.organize, animated: true)
        onSettingsChanged?()
    }

    @objc private func openAXSettings() {
        AXDiscoveryService.openAccessibilitySettings()
    }

    @objc private func repairStaleAXPermissionClicked() {
        let alert = NSAlert()
        alert.messageText = "重置 Niche 的「辅助功能」旧授权记录？"
        alert.informativeText = "本地签名版本更新后，系统设置里旧开关可能仍显示开启却未放行新版本。重置后仅清除 Niche 自己的旧记录，再由系统重新确认当前版本。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "重置并重新授权")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await AXDiscoveryService.resetStaleAccessibilityEntry()
            AXDiscoveryService.promptAccessibilityIfNeeded()
            AXDiscoveryService.openAccessibilitySettings()
            if self.activePane == .permissions {
                self.selectPane(.permissions, animated: false)
            }
        }
    }

    @objc private func requestScopedPlistAccess() {
        if engine.nativeHider.requestScopedFileAccessViaOpenPanel() {
            engine.reconcileOnLaunch()
            selectPane(.permissions, animated: false)
            onSettingsChanged?()
        }
    }

    @objc private func openFDASettings() {
        NativeControlCenterHider.openFullDiskAccessSettings()
    }

    @objc private func openSRSettings() {
        LiveIconCapture.openScreenRecordingSettings()
    }

    @objc private func verifyOrOpenSRSettings() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let granted = await LiveIconCapture.verifyScreenRecordingLive(allowScreenCaptureKitProbe: true)
            if granted {
                if self.activePane == .permissions {
                    self.selectPane(.permissions, animated: false)
                }
            } else {
                LiveIconCapture.requestScreenRecordingPermission()
                LiveIconCapture.openScreenRecordingSettings()
            }
        }
    }

    @objc private func repairStaleSRPermissionClicked() {
        let alert = NSAlert()
        alert.messageText = "重置 Niche 的「屏幕录制」旧授权记录？"
        alert.informativeText = "本地签名版本更新后，macOS 可能仍显示旧开关为开启状态，却未对新版本放行。点击重置后仅会清除 Niche 自己的旧记录，随后由系统重新向你确认授权。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "重置并重新授权")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await LiveIconCapture.resetStaleScreenRecordingEntry()
            LiveIconCapture.requestScreenRecordingPermission()
            LiveIconCapture.openScreenRecordingSettings()
            if self.activePane == .permissions {
                self.selectPane(.permissions, animated: false)
            }
        }
    }

    @objc private func revealConfigInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([store.storageURL])
    }

    @objc private func toggleAutoUpdate(_ sender: NSSwitch) {
        var s = store.settings
        s.autoUpdateEnabled = sender.state == .on
        store.settings = s
        updater.applyAutoUpdateSetting(s.autoUpdateEnabled)
        onSettingsChanged?()
    }

    @objc private func checkForUpdatesClicked() {
        updater.checkForUpdates(userInitiated: true)
    }

    @objc private func downloadUpdateClicked() {
        updater.downloadAvailableUpdate()
    }

    @objc private func cancelUpdateDownloadClicked() {
        updater.cancelDownload()
    }

    @objc private func installReadyUpdateClicked() {
        updater.installReadyUpdate()
    }

    @objc private func openLatestReleasePage() {
        switch updater.state {
        case .available(let release, _), .readyToInstall(let release, _, _):
            NSWorkspace.shared.open(release.htmlURL)
        default:
            NSWorkspace.shared.open(updater.releasesPageURL)
        }
    }

    @objc private func openGitHubRepo() {
        if let url = URL(string: NicheSettingsChrome.repoURL) { NSWorkspace.shared.open(url) }
    }

    @objc private func openDataFolder() {
        let dir = store.storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    @objc private func openLicensePage() {
        if let url = URL(string: NicheSettingsChrome.licenseURL) { NSWorkspace.shared.open(url) }
    }

    @objc private func openIssuesPage() {
        if let url = URL(string: NicheSettingsChrome.issuesURL) { NSWorkspace.shared.open(url) }
    }
}

@MainActor
private final class GroupTableBridge: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private let store: LayoutStore
    private let rowWidth: CGFloat

    init(store: LayoutStore, rowWidth: CGFloat) {
        self.store = store
        self.rowWidth = rowWidth
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        store.groups.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < store.groups.count else { return nil }
        let g = store.groups[row]
        let cell = NSView(frame: NSRect(x: 0, y: 0, width: rowWidth, height: 36))

        let padX = NicheSettingsChrome.rowHorizontalPadding
        let title = NSTextField(labelWithString: g.name)
        title.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        title.textColor = .labelColor
        title.frame = NSRect(x: padX, y: 10, width: rowWidth - padX * 2 - 68, height: 18)
        cell.addSubview(title)

        let badge = NSTextField(labelWithString: "\(g.itemKeys.count) 项")
        badge.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        badge.textColor = .secondaryLabelColor
        badge.alignment = .right
        badge.frame = NSRect(x: rowWidth - padX - 64, y: 10, width: 64, height: 18)
        cell.addSubview(badge)
        return cell
    }
}
