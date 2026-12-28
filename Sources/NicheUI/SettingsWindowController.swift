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
        case .general: return "slider.horizontal.3"
        case .appearance: return "sparkles"
        case .organize: return "square.stack"
        case .permissions: return "checkmark.shield"
        case .about: return "info.circle"
        }
    }
}

/// Semantic luminance palette per `cuvii-color` & `cuvii-tokens`.
@MainActor
private enum NicheSettingsTheme {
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

    static var canvasBackground: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor(srgbRed: 0.115, green: 0.12, blue: 0.135, alpha: 1.0)
                : NSColor(srgbRed: 0.965, green: 0.968, blue: 0.978, alpha: 1.0)
        }
    }

    static var elevatedSurface: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor(srgbRed: 0.165, green: 0.17, blue: 0.19, alpha: 1.0)
                : NSColor.white
        }
    }

    static var subtleBorder: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor.white.withAlphaComponent(0.09)
                : NSColor.black.withAlphaComponent(0.075)
        }
    }

    static var divider: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor.white.withAlphaComponent(0.08)
                : NSColor.black.withAlphaComponent(0.07)
        }
    }

    static let healthyGreen = NSColor(srgbRed: 0.11, green: 0.65, blue: 0.34, alpha: 1.0)
    static let warningAmber = NSColor(srgbRed: 0.86, green: 0.52, blue: 0.08, alpha: 1.0)
}

private final class SettingsCanvasView: NSView {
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
            self.layer?.backgroundColor = NicheSettingsTheme.canvasBackground.cgColor
        }
    }
}

private final class FlippedGroupView: NSView {
    override var isFlipped: Bool { true }
}

private final class SettingsHairline: NSView {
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
            self.layer?.backgroundColor = NicheSettingsTheme.divider.cgColor
        }
    }
}

@MainActor
private final class ElevatedPanelBox: NSView {
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.borderWidth = 0.5
        layer?.shadowOpacity = 0.04
        layer?.shadowRadius = 6
        layer?.shadowOffset = CGSize(width: 0, height: -1)
        layer?.shadowColor = NSColor.black.cgColor
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NicheSettingsTheme.elevatedSurface.cgColor
            self.layer?.borderColor = NicheSettingsTheme.subtleBorder.cgColor
        }
    }
}

// MARK: - Live Preview 1: Menu Bar Strip Rendering Chosen SVG Logo

@MainActor
private final class MenuBarLivePreviewView: NSView {
    var logoConfig: LogoAppearanceConfig {
        didSet { needsDisplay = true }
    }

    init(logoConfig: LogoAppearanceConfig, frame: NSRect) {
        self.logoConfig = logoConfig
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds

        let c1 = NSColor(srgbRed: 0.13, green: 0.22, blue: 0.52, alpha: 1.0)
        let c2 = NSColor(srgbRed: 0.30, green: 0.42, blue: 0.82, alpha: 1.0)
        let c3 = NSColor(srgbRed: 0.68, green: 0.53, blue: 0.80, alpha: 1.0)
        if let grad = NSGradient(colors: [c1, c2, c3]) {
            grad.draw(in: b, angle: -18)
        }

        let barH: CGFloat = 30
        NSColor.black.withAlphaComponent(0.32).setFill()
        NSRect(x: 0, y: b.height - barH, width: b.width, height: barH).fill()
        NSColor.white.withAlphaComponent(0.16).setFill()
        NSRect(x: 0, y: b.height - barH, width: b.width, height: 0.5).fill()

        let leftAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.90)
        ]
        ("   Finder" as NSString).draw(at: NSPoint(x: 14, y: b.height - 22.5), withAttributes: leftAttrs)

        let clockAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92)
        ]
        ("18:20" as NSString).draw(at: NSPoint(x: b.width - 46, y: b.height - 22), withAttributes: clockAttrs)

        let sysCfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
        var rx = b.width - 72
        for symName in ["wifi", "battery.100"] {
            if let img = NSImage(systemSymbolName: symName, accessibilityDescription: nil)?.withSymbolConfiguration(sysCfg) {
                drawTintedSymbol(img, tint: NSColor.white.withAlphaComponent(0.84), in: NSRect(x: rx, y: b.height - 21.5, width: 17, height: 13))
            }
            rx -= 24
        }

        let pill = NSRect(x: rx - 14, y: b.height - 26, width: 30, height: 22)
        let pillPath = NSBezierPath(roundedRect: pill, xRadius: 6, yRadius: 6)
        NSColor.white.withAlphaComponent(0.18).setFill()
        pillPath.fill()
        NSColor.white.withAlphaComponent(0.50).setStroke()
        pillPath.lineWidth = 0.75
        pillPath.stroke()

        let logoImg = NicheLogoRenderer.shared.image(
            config: logoConfig,
            pointSize: NSSize(width: 18, height: 18),
            forMenuBar: true,
            forceTintColor: logoConfig.colorMode == .monochrome ? .white : nil
        )
        logoImg.draw(in: NSRect(x: pill.midX - 9, y: pill.midY - 9, width: 18, height: 18))
    }

    private func drawTintedSymbol(_ img: NSImage, tint: NSColor, in rect: NSRect) {
        let tinted = NSImage(size: rect.size, flipped: false) { r in
            img.draw(in: r)
            tint.set()
            r.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: rect)
    }
}

// MARK: - Live Preview 2: Full Alcove Effect Stage

@MainActor
private final class AlcoveLivePreviewStage: NSView {
    private var settings: NicheSettings
    private let sampleItems: [(name: String, colorIcon: NSImage, monoIcon: NSImage)]

    init(
        settings: NicheSettings,
        sampleItems: [(name: String, colorIcon: NSImage, monoIcon: NSImage)],
        frame: NSRect
    ) {
        self.settings = settings
        self.sampleItems = sampleItems
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func update(from newSettings: NicheSettings) {
        settings = newSettings
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds

        let sky1 = NSColor(srgbRed: 0.11, green: 0.18, blue: 0.40, alpha: 1.0)
        let sky2 = NSColor(srgbRed: 0.28, green: 0.37, blue: 0.76, alpha: 1.0)
        let sky3 = NSColor(srgbRed: 0.66, green: 0.46, blue: 0.78, alpha: 1.0)
        let sky4 = NSColor(srgbRed: 0.94, green: 0.65, blue: 0.56, alpha: 1.0)
        if let grad = NSGradient(colors: [sky1, sky2, sky3, sky4]) {
            grad.draw(in: b, angle: -24)
        }

        let orbRect = NSRect(x: b.midX - 58, y: 20, width: 165, height: 165)
        if let orbGrad = NSGradient(
            starting: NSColor(srgbRed: 0.46, green: 0.86, blue: 0.99, alpha: 0.50),
            ending: NSColor(srgbRed: 0.46, green: 0.86, blue: 0.99, alpha: 0.0)
        ) {
            orbGrad.draw(in: NSBezierPath(ovalIn: orbRect), relativeCenterPosition: .zero)
        }

        let barH: CGFloat = 24
        NSColor.black.withAlphaComponent(0.30).setFill()
        NSRect(x: 0, y: b.height - barH, width: b.width, height: barH).fill()

        let trigBadge = NSRect(x: b.midX - 12, y: b.height - 20.5, width: 24, height: 17)
        NSColor.white.withAlphaComponent(0.20).setFill()
        NSBezierPath(roundedRect: trigBadge, xRadius: 4.5, yRadius: 4.5).fill()
        let barLogo = NicheLogoRenderer.shared.image(
            config: settings.logoConfig,
            pointSize: NSSize(width: 14, height: 14),
            forMenuBar: true,
            forceTintColor: settings.logoColorMode == .monochrome ? .white : nil
        )
        barLogo.draw(in: NSRect(x: trigBadge.midX - 7, y: trigBadge.midY - 7, width: 14, height: 14))

        let previewItemCount = max(sampleItems.count, 6)
        let previewCols: Int
        let previewRows: Int
        switch settings.gridColumnMode {
        case .fixed3:
            previewCols = 3; previewRows = 2
        case .fixed4:
            previewCols = 4; previewRows = 2
        case .fixed5:
            previewCols = 5; previewRows = 2
        case .singleRow:
            previewCols = min(max(previewItemCount, 5), 7); previewRows = 1
        case .custom:
            previewCols = min(max(settings.gridColumns, 2), 7)
            previewRows = previewCols >= 6 ? 1 : 2
        }
        let cellStep: CGFloat = previewCols >= 6 ? 31 : 35
        let panelW: CGFloat = settings.showAppNames ? 196 : min(b.width - 36, CGFloat(previewCols) * cellStep + 30)
        let panelH: CGFloat = settings.showAppNames ? 124 : (previewRows == 1 ? 78 : 114)
        let availH = b.height - barH
        let panelRect = NSRect(
            x: (b.width - panelW) / 2,
            y: max(12, (availH - panelH) / 2),
            width: panelW,
            height: panelH
        )

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let glassAlpha: CGFloat
        let specularRimAlpha: CGFloat
        switch settings.glassTheme {
        case .clear:
            glassAlpha = isDark ? 0.16 : 0.14
            specularRimAlpha = 0.65
        case .auto:
            let t = CGFloat(SystemGlassEnvironment.currentSystemTintAmount() ?? 0.5)
            glassAlpha = (isDark ? 0.24 : 0.22) + t * 0.44
            specularRimAlpha = 0.52
        case .tinted:
            glassAlpha = isDark ? 0.80 : 0.86
            specularRimAlpha = 0.18
        }

        let panelPath = NSBezierPath(roundedRect: panelRect, xRadius: 15, yRadius: 15)

        // Exterior-only shadow inside preview stage too (matching real AlcovePanel)
        if settings.panelShadowEnabled, let ctx = NSGraphicsContext.current?.cgContext {
            let cgPanel = CGPath(roundedRect: panelRect, cornerWidth: 15, cornerHeight: 15, transform: nil)
            let extClip = CGMutablePath()
            extClip.addRect(b)
            extClip.addPath(cgPanel)
            ctx.saveGState()
            ctx.addPath(extClip)
            ctx.clip(using: .evenOdd)
            ctx.setShadow(
                offset: CGSize(width: 0, height: -6),
                blur: 16,
                color: CGColor(red: 0, green: 0, blue: 0, alpha: isDark ? 0.52 : 0.34)
            )
            ctx.addPath(cgPanel)
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            ctx.fillPath()
            ctx.restoreGState()
        }

        let fillBase = isDark
            ? NSColor(srgbRed: 0.11, green: 0.12, blue: 0.15, alpha: glassAlpha)
            : NSColor.white.withAlphaComponent(glassAlpha)
        fillBase.setFill()
        panelPath.fill()

        if settings.glassTheme == .clear || settings.glassTheme == .auto {
            if let sheen = NSGradient(
                starting: NSColor.white.withAlphaComponent(settings.glassTheme == .clear ? 0.24 : 0.16),
                ending: NSColor.white.withAlphaComponent(0.0)
            ) {
                sheen.draw(in: panelPath, angle: -90)
            }
        }

        if settings.panelBorderEnabled {
            let rimColor = (isDark || glassAlpha < 0.45)
                ? NSColor.white.withAlphaComponent(specularRimAlpha)
                : NSColor.black.withAlphaComponent(0.16)
            rimColor.setStroke()
            panelPath.lineWidth = 0.75
            panelPath.stroke()
        }

        let textInk: NSColor = (isDark || glassAlpha < 0.40)
            ? NSColor.white.withAlphaComponent(0.95)
            : NSColor(srgbRed: 0.10, green: 0.12, blue: 0.16, alpha: 0.94)
        let titleShadow: NSShadow? = (settings.glassTheme == .clear) ? {
            let s = NSShadow()
            s.shadowColor = NSColor.black.withAlphaComponent(0.45)
            s.shadowBlurRadius = 2.5
            s.shadowOffset = NSSize(width: 0, height: -0.5)
            return s
        }() : nil

        let headerLogo = NicheLogoRenderer.shared.image(
            config: settings.logoConfig,
            pointSize: NSSize(width: 12, height: 12),
            forMenuBar: false,
            forceTintColor: settings.logoColorMode == .monochrome ? textInk : nil
        )
        headerLogo.draw(in: NSRect(x: panelRect.minX + 11, y: panelRect.maxY - 20, width: 12, height: 12))

        var titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: textInk
        ]
        if let titleShadow { titleAttrs[.shadow] = titleShadow }
        ("Niche" as NSString).draw(at: NSPoint(x: panelRect.minX + 27, y: panelRect.maxY - 20.5), withAttributes: titleAttrs)

        let useMono = settings.iconRenderStyle == .monochrome
        if settings.showAppNames {
            let rowCount = min(4, sampleItems.count)
            var ry = panelRect.maxY - 42
            var rowAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: titleShadow != nil ? .medium : .regular),
                .foregroundColor: textInk.withAlphaComponent(0.94)
            ]
            if let titleShadow { rowAttrs[.shadow] = titleShadow }
            for i in 0..<rowCount {
                let sample = sampleItems[i]
                let img = useMono ? sample.monoIcon : sample.colorIcon
                drawIcon(img, in: NSRect(x: panelRect.minX + 11, y: ry, width: 15, height: 15), ink: textInk)
                (sample.name as NSString).draw(at: NSPoint(x: panelRect.minX + 33, y: ry + 1.5), withAttributes: rowAttrs)
                ry -= 22
            }
        } else {
            let maxCount = min(sampleItems.count, previewCols * previewRows)
            let totalGridW = CGFloat(previewCols) * cellStep
            let startX = panelRect.minX + (panelRect.width - totalGridW) / 2
            let topRowY = panelRect.maxY - 54
            let iconSide: CGFloat = previewCols >= 6 ? 21 : 23
            for i in 0..<maxCount {
                let row = i / previewCols
                let col = i % previewCols
                let ix = startX + CGFloat(col) * cellStep + (cellStep - iconSide) / 2
                let iy = topRowY - CGFloat(row) * 35 + (35 - iconSide) / 2
                let sample = sampleItems[i]
                let img = useMono ? sample.monoIcon : sample.colorIcon
                drawIcon(img, in: NSRect(x: ix, y: iy, width: iconSide, height: iconSide), ink: textInk)
            }
        }
    }

    private func drawIcon(_ img: NSImage, in rect: NSRect, ink: NSColor) {
        if img.isTemplate {
            let fitRect = rect.insetBy(dx: 2.5, dy: 2.5)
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

// MARK: - Selectable Custom SVG Logo Tile (Icon-Only, Clean & Minimal)

@MainActor
private final class CustomLogoTileView: NSView {
    let option: NicheLogoOption
    var isSelected: Bool { didSet { updateVisual() } }
    var colorConfig: LogoAppearanceConfig { didSet { refreshLogoImage() } }
    var onSelect: ((String) -> Void)?

    private let iconView = NSImageView()

    init(option: NicheLogoOption, selected: Bool, colorConfig: LogoAppearanceConfig, frame: NSRect) {
        self.option = option
        self.isSelected = selected
        self.colorConfig = colorConfig
        super.init(frame: frame)

        wantsLayer = true
        layer?.cornerRadius = 10
        toolTip = "\(option.displayName)（\(option.id)）"

        iconView.imageScaling = .scaleProportionallyDown
        let iconSide: CGFloat = 24
        iconView.frame = NSRect(
            x: (frame.width - iconSide) / 2,
            y: (frame.height - iconSide) / 2,
            width: iconSide,
            height: iconSide
        )
        addSubview(iconView)

        refreshLogoImage()
        updateVisual()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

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
        let img = NicheLogoRenderer.shared.image(config: previewCfg, pointSize: NSSize(width: 24, height: 24))
        iconView.image = img
        updateVisual()
    }

    private func updateVisual() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isMono = self.colorConfig.colorMode == .monochrome
            if self.isSelected {
                self.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
                self.layer?.borderColor = NSColor.controlAccentColor.cgColor
                self.layer?.borderWidth = 1.5
                self.iconView.contentTintColor = isMono ? .controlAccentColor : nil
            } else {
                self.layer?.backgroundColor = NicheSettingsTheme.elevatedSurface.cgColor
                self.layer?.borderColor = NicheSettingsTheme.subtleBorder.cgColor
                self.layer?.borderWidth = 0.5
                self.iconView.contentTintColor = isMono ? NSColor.labelColor.withAlphaComponent(0.84) : nil
            }
        }
    }
}

/// Interactive tile matching `CustomLogoTileView` to expand/collapse the tucked extra logos.
@MainActor
private final class LogoExpandToggleTile: NSView {
    private let iconView = NSImageView()
    var onToggle: (() -> Void)?

    init(expanded: Bool, hiddenCount: Int, frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 10
        toolTip = expanded ? "收起更多图标" : "展开其余 \(hiddenCount) 个图标"

        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        iconView.image = NSImage(
            systemSymbolName: expanded ? "chevron.up" : "ellipsis",
            accessibilityDescription: expanded ? "收起图标" : "展开全部图标"
        )?.withSymbolConfiguration(cfg)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.contentTintColor = .secondaryLabelColor
        iconView.frame = NSRect(
            x: (frame.width - 22) / 2,
            y: (frame.height - 22) / 2,
            width: 22,
            height: 22
        )
        addSubview(iconView)

        applyColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onToggle?()
        }
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.035).cgColor
            self.layer?.borderColor = NicheSettingsTheme.subtleBorder.cgColor
            self.layer?.borderWidth = 0.5
        }
    }
}

// MARK: - Curated Solid / Gradient Swatch Circle (28×28pt comfortable target)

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

// MARK: - Spacious Pure AppKit Settings Window Controller (700pt, cuvii-aligned comfort)

@MainActor
public final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    private let store: LayoutStore
    private let engine: MenuBarEngine

    public var onSettingsChanged: (() -> Void)?
    public var onWindowClosed: (() -> Void)?
    public var onLaunchAtLoginToggled: ((Bool) -> Void)?

    private let windowWidth: CGFloat = 628
    private let labelColWidth: CGFloat = 104
    private let colGap: CGFloat = 16
    private let horizontalPad: CGFloat = 26

    private var activePane: SettingsPaneID = .general
    private var isLogoPickerExpanded: Bool = false

    private var menuBarPreview: MenuBarLivePreviewView?
    private var alcovePreview: AlcoveLivePreviewStage?
    private var logoTiles: [CustomLogoTileView] = []
    private var solidSwatches: [ColorSwatchView] = []
    private var gradientSwatches: [ColorSwatchView] = []
    private var primaryColorWell: NSColorWell?
    private var secondaryColorWell: NSColorWell?
    private var glassSyncLabel: NSTextField?
    private var monoCaptureHintLabel: NSTextField?
    private var customGridValueLabel: NSTextField?
    private var customGridStepper: NSStepper?
    private var hoverDelayLabel: NSTextField?
    private var groupTable: NSTableView?
    private var groupDataSource: GroupTableBridge?

    public init(store: LayoutStore, engine: MenuBarEngine) {
        self.store = store
        self.engine = engine

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 628, height: 540),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "Niche 偏好设置"
        win.toolbarStyle = .preference
        win.backgroundColor = NicheSettingsTheme.canvasBackground
        win.isReleasedWhenClosed = false
        win.center()

        super.init(window: win)
        win.delegate = self

        let toolbar = NSToolbar(identifier: "dev.niche.settings.toolbar")
        toolbar.delegate = self
        toolbar.allowsUserCustomization = false
        toolbar.displayMode = .iconAndLabel
        toolbar.selectedItemIdentifier = SettingsPaneID.general.toolbarID
        win.toolbar = toolbar

        selectPane(.general, animated: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    public func windowWillClose(_ notification: Notification) {
        onWindowClosed?()
    }

    private var lastPermissionSnapshot: (ax: Bool, fda: Bool, sr: Bool)?

    public func windowDidBecomeKey(_ notification: Notification) {
        // Automatically re-check live permissions when returning from macOS System Settings
        guard activePane == .permissions || activePane == .appearance else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let sr = await LiveIconCapture.verifyScreenRecordingLive(allowScreenCaptureKitProbe: false)
            let snap = (AXDiscoveryService.isAccessibilityTrusted, self.engine.nativeHider.hasAccess, sr)
            if self.activePane == .permissions {
                let changed = self.lastPermissionSnapshot.map { $0 != snap } ?? true
                if changed {
                    self.selectPane(.permissions, animated: false)
                }
            } else if self.activePane == .appearance {
                self.monoCaptureHintLabel?.stringValue = self.monoCaptureStatusText()
            }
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

        let paneCanvas: NSView
        switch pane {
        case .general: paneCanvas = buildGeneralPane()
        case .appearance: paneCanvas = buildAppearancePane()
        case .organize: paneCanvas = buildOrganizePane()
        case .permissions: paneCanvas = buildPermissionsPane()
        case .about: paneCanvas = buildAboutPane()
        }

        guard let win = window else { return }
        let targetContentSize = paneCanvas.frame.size
        let currentFrame = win.frame
        let newFrameRect = win.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize))
        let topY = currentFrame.maxY
        var targetFrame = NSRect(
            x: currentFrame.origin.x,
            y: topY - newFrameRect.height,
            width: newFrameRect.width,
            height: newFrameRect.height
        )
        if let visible = (win.screen ?? NSScreen.main)?.visibleFrame {
            if targetFrame.minY < visible.minY { targetFrame.origin.y = visible.minY }
            if targetFrame.maxY > visible.maxY { targetFrame.origin.y = visible.maxY - targetFrame.height }
        }

        win.contentView = paneCanvas
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.19
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                win.animator().setFrame(targetFrame, display: true)
            }
        } else {
            win.setFrame(targetFrame, display: true)
        }
    }

    private var controlColX: CGFloat { horizontalPad + labelColWidth + colGap }
    private var controlColW: CGFloat { windowWidth - controlColX - horizontalPad }

    // MARK: - Tab 1: General (Airy Layout, 3-Logo Compact Row + Expandable Drawer, Comfortable Controls)

    private func buildGeneralPane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 640))
        let s = store.settings
        var y: CGFloat = 28

        // Live Menu Bar Preview (clean, caption-free)
        let preview = MenuBarLivePreviewView(
            logoConfig: s.logoConfig,
            frame: NSRect(x: 0, y: 0, width: controlColW, height: 52)
        )
        menuBarPreview = preview
        y = addTwoColumnRow(label: "顶栏效果：", control: preview, to: canvas, y: y, topAligned: true) + 20

        // Compact 3-Logo Picker + Expand/Collapse Drawer (icon-only tiles)
        let allLogos = NicheLogoRenderer.shared.availableLogos()
        let pickerView = buildCompactOrExpandedLogoPicker(allLogos: allLogos, settings: s)
        y = addTwoColumnRow(label: "图标样式：", control: pickerView, to: canvas, y: y, topAligned: true) + 20

        // Logo Coloring Mode
        let colorSeg = makeSegmented(
            labels: ["单色", "自定义纯色", "自定义渐变色"],
            selected: LogoColorMode.allCases.firstIndex(of: s.logoColorMode) ?? 0,
            width: 304,
            action: #selector(logoColorModeChanged(_:))
        )
        y = addTwoColumnRow(label: "图标颜色：", control: colorSeg, to: canvas, y: y) + 12

        let paletteH: CGFloat = s.logoColorMode == .monochrome ? 20 : 38
        let paletteHost = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: paletteH))
        populateLogoColorControls(into: paletteHost, settings: s)
        y = addTwoColumnRow(label: "", control: paletteHost, to: canvas, y: y, topAligned: true) + 22

        y = addSectionDivider(to: canvas, y: y) + 22

        // Startup & Trigger Controls (generous spacing, 13.5pt font)
        y = addCheckboxRow(
            label: "启动与唤出：",
            title: "登录 macOS 时自动启动 Niche",
            hint: nil,
            isOn: s.launchAtLogin,
            to: canvas,
            y: y,
            action: #selector(toggleLaunchAtLogin(_:))
        ) + 14

        y = addCheckboxRow(
            label: "",
            title: "悬停在 Niche 图标上自动展开壁龛（移开静默收起）",
            hint: nil,
            isOn: s.hoverTriggerEnabled,
            to: canvas,
            y: y,
            action: #selector(toggleHover(_:))
        ) + 14

        let sliderRow = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 26))
        let slider = NSSlider(value: Double(s.hoverOpenDelayMs), minValue: 40, maxValue: 400, target: self, action: #selector(hoverDelayChanged(_:)))
        slider.controlSize = .regular
        slider.frame = NSRect(x: 0, y: 2, width: 224, height: 22)
        sliderRow.addSubview(slider)
        let delayLbl = NSTextField(labelWithString: "\(s.hoverOpenDelayMs) ms")
        delayLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        delayLbl.textColor = .secondaryLabelColor
        delayLbl.frame = NSRect(x: 236, y: 4, width: 68, height: 18)
        sliderRow.addSubview(delayLbl)
        hoverDelayLabel = delayLbl
        y = addTwoColumnRow(label: "悬停防误触：", control: sliderRow, to: canvas, y: y) + 14

        y = addCheckboxRow(
            label: "",
            title: "在顶部菜单栏轻滑触控板 / 滚轮唤出与收起",
            hint: nil,
            isOn: s.scrollGestureEnabled,
            to: canvas,
            y: y,
            action: #selector(toggleScroll(_:))
        ) + 18

        y = addCheckboxRow(
            label: "交互行为：",
            title: "点击收纳图标触发菜单后自动收起壁龛",
            hint: "关闭后壁龛保持常开，适合连续操作多个后台应用",
            isOn: s.autoCloseAfterClick,
            to: canvas,
            y: y,
            action: #selector(toggleAutoClose(_:))
        ) + 30

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    /// Shows ONLY 3 logo tiles + a compact "更多 +N" toggle tile by default; expands smoothly on click.
    private func buildCompactOrExpandedLogoPicker(allLogos: [NicheLogoOption], settings: NicheSettings) -> NSView {
        logoTiles.removeAll()
        let gap: CGFloat = 10
        let tileH: CGFloat = 48

        if !isLogoPickerExpanded {
            // Pick top 3 (always ensuring the user's currently selected logo is visible among the 3!)
            var shown = Array(allLogos.prefix(3))
            if !shown.contains(where: { $0.id == settings.logoID }),
               let activeOpt = allLogos.first(where: { $0.id == settings.logoID }) {
                if shown.count >= 3 {
                    shown[2] = activeOpt
                } else {
                    shown.append(activeOpt)
                }
            }
            let hiddenCount = max(0, allLogos.count - shown.count)
            let slotCount = shown.count + (hiddenCount > 0 ? 1 : 0)
            let tileW = floor((controlColW - gap * CGFloat(slotCount - 1)) / CGFloat(slotCount))
            let row = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: tileH))

            for (i, opt) in shown.enumerated() {
                let f = NSRect(x: CGFloat(i) * (tileW + gap), y: 0, width: tileW, height: tileH)
                let tile = CustomLogoTileView(
                    option: opt,
                    selected: opt.id == settings.logoID,
                    colorConfig: settings.logoConfig,
                    frame: f
                )
                tile.onSelect = { [weak self] id in self?.selectLogo(id: id) }
                row.addSubview(tile)
                logoTiles.append(tile)
            }

            if hiddenCount > 0 {
                let toggleFrame = NSRect(x: CGFloat(shown.count) * (tileW + gap), y: 0, width: tileW, height: tileH)
                let toggle = LogoExpandToggleTile(expanded: false, hiddenCount: hiddenCount, frame: toggleFrame)
                toggle.onToggle = { [weak self] in
                    self?.isLogoPickerExpanded = true
                    self?.selectPane(.general, animated: true)
                }
                row.addSubview(toggle)
            }
            return row
        } else {
            // Expanded clean 4-column grid + "收起" tile in the final slot
            let cols = 4
            let totalSlots = allLogos.count + 1
            let rows = Int(ceil(Double(totalSlots) / Double(cols)))
            let tileW = floor((controlColW - gap * CGFloat(cols - 1)) / CGFloat(cols))
            let totalH = CGFloat(rows) * tileH + CGFloat(max(rows - 1, 0)) * gap
            let grid = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: totalH))

            for (idx, opt) in allLogos.enumerated() {
                let r = idx / cols
                let c = idx % cols
                let f = NSRect(x: CGFloat(c) * (tileW + gap), y: CGFloat(r) * (tileH + gap), width: tileW, height: tileH)
                let tile = CustomLogoTileView(
                    option: opt,
                    selected: opt.id == settings.logoID,
                    colorConfig: settings.logoConfig,
                    frame: f
                )
                tile.onSelect = { [weak self] id in self?.selectLogo(id: id) }
                grid.addSubview(tile)
                logoTiles.append(tile)
            }

            let collapseIdx = allLogos.count
            let cr = collapseIdx / cols
            let cc = collapseIdx % cols
            let collapseFrame = NSRect(x: CGFloat(cc) * (tileW + gap), y: CGFloat(cr) * (tileH + gap), width: tileW, height: tileH)
            let collapseTile = LogoExpandToggleTile(expanded: true, hiddenCount: 0, frame: collapseFrame)
            collapseTile.onToggle = { [weak self] in
                self?.isLogoPickerExpanded = false
                self?.selectPane(.general, animated: true)
            }
            grid.addSubview(collapseTile)
            return grid
        }
    }

    private func populateLogoColorControls(into host: NSView, settings: NicheSettings) {
        host.subviews.forEach { $0.removeFromSuperview() }
        solidSwatches.removeAll()
        gradientSwatches.removeAll()
        primaryColorWell = nil
        secondaryColorWell = nil

        switch settings.logoColorMode {
        case .monochrome:
            let tip = NSTextField(labelWithString: "菜单栏自动采用原生纯白模板；选择纯色或渐变可开启彩色显示。")
            tip.font = NSFont.systemFont(ofSize: 12)
            tip.textColor = .secondaryLabelColor
            tip.frame = NSRect(x: 2, y: 1, width: controlColW - 4, height: 18)
            host.addSubview(tip)

        case .solid:
            var x: CGFloat = 0
            for preset in NicheSettingsTheme.solidPresets {
                let sw = ColorSwatchView(
                    startHex: preset.hex,
                    tooltip: preset.name,
                    selected: settings.logoPrimaryHex.caseInsensitiveCompare(preset.hex) == .orderedSame,
                    frame: NSRect(x: x, y: 4, width: 28, height: 28)
                )
                sw.onSelect = { [weak self] in
                    self?.applyLogoColors(primaryHex: preset.hex, secondaryHex: nil)
                }
                host.addSubview(sw)
                solidSwatches.append(sw)
                x += 32
            }
            let sep = SettingsHairline(frame: NSRect(x: x + 6, y: 8, width: 1, height: 20))
            host.addSubview(sep)

            let lbl = NSTextField(labelWithString: "自选色")
            lbl.font = NSFont.systemFont(ofSize: 12)
            lbl.textColor = .secondaryLabelColor
            lbl.frame = NSRect(x: x + 16, y: 10, width: 44, height: 17)
            host.addSubview(lbl)

            let well = NSColorWell(frame: NSRect(x: x + 64, y: 4, width: 44, height: 28))
            well.color = NSColor.fromHex(settings.logoPrimaryHex) ?? .systemBlue
            well.target = self
            well.action = #selector(primaryColorWellChanged(_:))
            host.addSubview(well)
            primaryColorWell = well

        case .gradient:
            var x: CGFloat = 0
            for preset in NicheSettingsTheme.gradientPresets {
                let isMatch = settings.logoPrimaryHex.caseInsensitiveCompare(preset.startHex) == .orderedSame
                    && settings.logoSecondaryHex.caseInsensitiveCompare(preset.endHex) == .orderedSame
                let sw = ColorSwatchView(
                    startHex: preset.startHex,
                    endHex: preset.endHex,
                    tooltip: "\(preset.name)渐变",
                    selected: isMatch,
                    frame: NSRect(x: x, y: 4, width: 28, height: 28)
                )
                sw.onSelect = { [weak self] in
                    self?.applyLogoColors(primaryHex: preset.startHex, secondaryHex: preset.endHex)
                }
                host.addSubview(sw)
                gradientSwatches.append(sw)
                x += 32
            }
            let sep = SettingsHairline(frame: NSRect(x: x + 6, y: 8, width: 1, height: 20))
            host.addSubview(sep)

            let l1 = NSTextField(labelWithString: "起")
            l1.font = NSFont.systemFont(ofSize: 12)
            l1.textColor = .secondaryLabelColor
            l1.frame = NSRect(x: x + 16, y: 10, width: 18, height: 17)
            host.addSubview(l1)

            let w1 = NSColorWell(frame: NSRect(x: x + 36, y: 4, width: 40, height: 28))
            w1.color = NSColor.fromHex(settings.logoPrimaryHex) ?? .systemBlue
            w1.target = self
            w1.action = #selector(primaryColorWellChanged(_:))
            host.addSubview(w1)
            primaryColorWell = w1

            let arrow = NSTextField(labelWithString: "→")
            arrow.font = NSFont.systemFont(ofSize: 12)
            arrow.textColor = .tertiaryLabelColor
            arrow.alignment = .center
            arrow.frame = NSRect(x: x + 78, y: 10, width: 20, height: 17)
            host.addSubview(arrow)

            let w2 = NSColorWell(frame: NSRect(x: x + 100, y: 4, width: 40, height: 28))
            w2.color = NSColor.fromHex(settings.logoSecondaryHex) ?? .systemPurple
            w2.target = self
            w2.action = #selector(secondaryColorWellChanged(_:))
            host.addSubview(w2)
            secondaryColorWell = w2
        }
    }

    // MARK: - Tab 2: Appearance (Relaxed Spacing, Taller Controls, 13.5pt / 12pt Typography)

    private func buildAppearancePane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 650))
        let s = store.settings
        var y: CGFloat = 28

        let liveSamples: [(String, NSImage, NSImage)] = engine.items
            .filter { $0.isManageableItem }
            .prefix(8)
            .map {
                (
                    $0.displayLabel,
                    engine.iconCapture.icon(for: $0, style: .appColor),
                    engine.iconCapture.icon(for: $0, style: .monochrome)
                )
            }

        let stage = AlcoveLivePreviewStage(
            settings: s,
            sampleItems: liveSamples,
            frame: NSRect(x: 0, y: 0, width: controlColW, height: 164)
        )
        alcovePreview = stage
        y = addTwoColumnRow(label: "效果实例：", control: stage, to: canvas, y: y, topAligned: true) + 22

        y = addSectionDivider(to: canvas, y: y) + 20

        // Surface Material (3 distinct native options: 跟随系统 / 清透玻璃 / 柔雾微透)
        let glassBlock = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 54))
        let glassSeg = makeSegmented(
            labels: GlassThemeStyle.allCases.map(\.displayName),
            selected: GlassThemeStyle.allCases.firstIndex(of: s.glassTheme) ?? 0,
            width: 282,
            action: #selector(glassThemeSegChanged(_:))
        )
        glassBlock.addSubview(glassSeg)

        let syncNote = NSTextField(labelWithString: glassNoteText(for: s.glassTheme))
        syncNote.font = NSFont.systemFont(ofSize: 12)
        syncNote.textColor = .secondaryLabelColor
        syncNote.frame = NSRect(x: 2, y: 34, width: controlColW - 4, height: 18)
        glassBlock.addSubview(syncNote)
        glassSyncLabel = syncNote
        y = addTwoColumnRow(label: "材质：", control: glassBlock, to: canvas, y: y, topAligned: true) + 18

        // Panel Rim & Clean Rounded Shadow
        let chromeRow = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 24))
        let borderCheck = NSButton(checkboxWithTitle: "显示细腻描边边框", target: self, action: #selector(togglePanelBorder(_:)))
        borderCheck.state = s.panelBorderEnabled ? .on : .off
        borderCheck.font = NSFont.systemFont(ofSize: 13.5)
        borderCheck.frame = NSRect(x: 0, y: 0, width: 172, height: 22)
        chromeRow.addSubview(borderCheck)

        let shadowCheck = NSButton(checkboxWithTitle: "开启柔和圆角阴影", target: self, action: #selector(togglePanelShadow(_:)))
        shadowCheck.state = s.panelShadowEnabled ? .on : .off
        shadowCheck.font = NSFont.systemFont(ofSize: 13.5)
        shadowCheck.frame = NSRect(x: 184, y: 0, width: 178, height: 22)
        chromeRow.addSubview(shadowCheck)
        y = addTwoColumnRow(label: "面板轮廓：", control: chromeRow, to: canvas, y: y) + 20

        y = addSectionDivider(to: canvas, y: y) + 20

        // App Icon Render Style
        let iconBlock = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 56))
        let iconSeg = makeSegmented(
            labels: ["原色应用图标", "原生单色菜单栏图标"],
            selected: s.iconRenderStyle == .appColor ? 0 : 1,
            width: 300,
            action: #selector(iconRenderStyleChanged(_:))
        )
        iconBlock.addSubview(iconSeg)

        let recaptureBtn = makeButton("重新采集", action: #selector(recaptureNativeMonoIconsClicked))
        recaptureBtn.frame = NSRect(x: 312, y: 0, width: 92, height: 28)
        recaptureBtn.toolTip = "从真实 macOS 菜单栏采集每个应用的原生单色图标（绝不对原图做灰度处理）"
        iconBlock.addSubview(recaptureBtn)

        let monoHint = NSTextField(labelWithString: monoCaptureStatusText())
        monoHint.font = NSFont.systemFont(ofSize: 12)
        monoHint.textColor = .secondaryLabelColor
        monoHint.frame = NSRect(x: 2, y: 36, width: controlColW - 4, height: 18)
        iconBlock.addSubview(monoHint)
        monoCaptureHintLabel = monoHint
        y = addTwoColumnRow(label: "图标风格：", control: iconBlock, to: canvas, y: y, topAligned: true) + 18

        // Grid Columns (3 / 4 / 5 / 一行 / 自定义)
        let showCustomStepper = (s.gridColumnMode == .custom)
        let colBlockH: CGFloat = showCustomStepper ? 60 : 28
        let colBlock = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: colBlockH))
        let colSeg = makeSegmented(
            labels: GridColumnLayoutMode.allCases.map(\.displayName),
            selected: GridColumnLayoutMode.allCases.firstIndex(of: s.gridColumnMode) ?? 1,
            width: 344,
            action: #selector(gridColsChanged(_:))
        )
        colBlock.addSubview(colSeg)

        if showCustomStepper {
            let cap = NSTextField(labelWithString: "每行显示图标数：")
            cap.font = NSFont.systemFont(ofSize: 12)
            cap.textColor = .secondaryLabelColor
            cap.frame = NSRect(x: 2, y: 38, width: 102, height: 18)
            colBlock.addSubview(cap)

            let valLbl = NSTextField(labelWithString: "\(s.gridColumns) 列")
            valLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
            valLbl.textColor = .labelColor
            valLbl.alignment = .center
            valLbl.frame = NSRect(x: 104, y: 38, width: 44, height: 18)
            colBlock.addSubview(valLbl)
            customGridValueLabel = valLbl

            let stepper = NSStepper(frame: NSRect(x: 152, y: 34, width: 19, height: 24))
            stepper.minValue = 2
            stepper.maxValue = 12
            stepper.increment = 1
            stepper.integerValue = s.gridColumns
            stepper.valueWraps = false
            stepper.target = self
            stepper.action = #selector(customGridStepperChanged(_:))
            colBlock.addSubview(stepper)
            customGridStepper = stepper

            let rangeHint = NSTextField(labelWithString: "（支持 2–12 列）")
            rangeHint.font = NSFont.systemFont(ofSize: 11.5)
            rangeHint.textColor = .tertiaryLabelColor
            rangeHint.frame = NSRect(x: 178, y: 38, width: 120, height: 17)
            colBlock.addSubview(rangeHint)
        } else {
            customGridValueLabel = nil
            customGridStepper = nil
        }

        y = addTwoColumnRow(label: "网格列数：", control: colBlock, to: canvas, y: y, topAligned: true) + 16

        y = addCheckboxRow(
            label: "排版模式：",
            title: "显示应用名称（切换为清晰单列列表）",
            hint: nil,
            isOn: s.showAppNames,
            to: canvas,
            y: y,
            action: #selector(toggleShowNames(_:))
        ) + 18

        y = addSectionDivider(to: canvas, y: y) + 18

        y = addCheckboxRow(
            label: "附加区域：",
            title: "底部显示「主菜单栏」快拖区（支持上下互拖收纳与放回）",
            hint: nil,
            isOn: s.showMainBarDrawerInAlcove,
            to: canvas,
            y: y,
            action: #selector(toggleMainBarDrawer(_:))
        ) + 14

        y = addCheckboxRow(
            label: "",
            title: "额外显示独立「输入法」快捷切换条",
            hint: "将原生输入法图标直接拖入壁龛后，可关闭此条保持极简",
            isOn: s.showInputSourceModule,
            to: canvas,
            y: y,
            action: #selector(toggleInputModule(_:))
        ) + 30

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Tab 3: Organize

    private func buildOrganizePane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 520))
        var y: CGFloat = 28

        let guideBox = ElevatedPanelBox(frame: NSRect(x: 0, y: 0, width: controlColW, height: 74))
        let steps: [(String, String)] = [
            ("收纳进壁龛", "⌘ 拖顶栏图标，或从主栏拖入"),
            ("就地展开菜单", "左 / 右键在图标旁镜像弹出"),
            ("放回主菜单栏", "拖到底部释放区或主栏松手")
        ]
        let stepW = floor((controlColW - 28) / 3)
        for (i, item) in steps.enumerated() {
            let sx = 14 + CGFloat(i) * stepW
            let t = NSTextField(labelWithString: item.0)
            t.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
            t.textColor = .labelColor
            t.frame = NSRect(x: sx, y: 14, width: stepW - 10, height: 17)
            guideBox.addSubview(t)

            let d = NSTextField(wrappingLabelWithString: item.1)
            d.font = NSFont.systemFont(ofSize: 11.5)
            d.textColor = .secondaryLabelColor
            d.frame = NSRect(x: sx, y: 34, width: stepW - 10, height: 30)
            guideBox.addSubview(d)
        }
        y = addTwoColumnRow(label: "操作指引：", control: guideBox, to: canvas, y: y, topAligned: true) + 22

        y = addSectionDivider(to: canvas, y: y) + 20

        let groupCard = ElevatedPanelBox(frame: NSRect(x: 0, y: 0, width: controlColW, height: 204))
        let scroll = NSScrollView(frame: NSRect(x: 2, y: 2, width: controlColW - 4, height: 150))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let table = NSTableView()
        table.backgroundColor = .clear
        table.rowHeight = 36
        table.style = .inset
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("GroupName"))
        col.width = controlColW - 24
        table.addTableColumn(col)
        table.headerView = nil
        let bridge = GroupTableBridge(store: store)
        table.dataSource = bridge
        table.delegate = bridge
        scroll.documentView = table
        groupCard.addSubview(scroll)
        groupTable = table
        groupDataSource = bridge

        let div = SettingsHairline(frame: NSRect(x: 14, y: 154, width: controlColW - 28, height: 0.5))
        groupCard.addSubview(div)

        let addBtn = makeButton("新建分组", action: #selector(addGroupClicked))
        addBtn.frame = NSRect(x: 14, y: 164, width: 92, height: 28)
        groupCard.addSubview(addBtn)

        let renameBtn = makeButton("重命名", action: #selector(renameGroupClicked))
        renameBtn.frame = NSRect(x: 116, y: 164, width: 78, height: 28)
        groupCard.addSubview(renameBtn)

        let delBtn = makeButton("删除", action: #selector(deleteGroupClicked))
        delBtn.frame = NSRect(x: 204, y: 164, width: 68, height: 28)
        groupCard.addSubview(delBtn)

        y = addTwoColumnRow(label: "壁龛分组：", control: groupCard, to: canvas, y: y, topAligned: true) + 30

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Tab 4: Permissions & Runtime

    private func buildPermissionsPane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 490))
        var y: CGFloat = 28

        let axOK = AXDiscoveryService.isAccessibilityTrusted
        let axButtons: [(String, Selector)] = axOK
            ? [("系统设置", #selector(openAXSettings))]
            : [
                ("前往授权", #selector(openAXSettings)),
                ("已开启未生效？", #selector(repairStaleAXPermissionClicked))
            ]
        y = addPermissionRow(
            label: "辅助功能：",
            statusText: axOK ? "已授权" : "需要授权",
            healthy: axOK,
            hint: "用于发现顶栏图标、顶栏拖入自动弹框与就地展开菜单。",
            buttons: axButtons,
            to: canvas,
            y: y
        ) + 18

        let fdaOK = engine.nativeHider.hasAccess
        y = addPermissionRow(
            label: "原生隐藏权限：",
            statusText: fdaOK ? "已就绪" : "未授权",
            healthy: fdaOK,
            hint: "macOS 27 原生按应用隐藏，零鼠标打扰。",
            buttons: [
                ("选择文件授权…", #selector(requestScopedPlistAccess)),
                ("完全磁盘访问", #selector(openFDASettings))
            ],
            to: canvas,
            y: y
        ) + 18

        let srOK = LiveIconCapture.hasScreenRecordingPermission
        lastPermissionSnapshot = (axOK, fdaOK, srOK)
        let srButtons: [(String, Selector)] = srOK
            ? [("系统设置", #selector(openSRSettings))]
            : [
                ("检测 / 授权", #selector(verifyOrOpenSRSettings)),
                ("已开启未生效？", #selector(repairStaleSRPermissionClicked))
            ]
        y = addPermissionRow(
            label: "屏幕录制：",
            statusText: srOK ? "已授权" : "未生效",
            healthy: srOK,
            hint: "仅原生单色图标与清透玻璃自动配色需要；更新未生效可点右侧重置。",
            buttons: srButtons,
            to: canvas,
            y: y
        ) + 20

        y = addSectionDivider(to: canvas, y: y) + 20

        y = addStaticInfoRow(label: "底层隐藏引擎：", value: engine.backend.backendName, mono: true, to: canvas, y: y) + 12
        y = addStaticInfoRow(label: "物理内存占用：", value: String(format: "%.1f MB（纯原生 AppKit）", MemoryTelemetry.physicalFootprintMB()), mono: true, to: canvas, y: y) + 12
        y = addStaticInfoRow(label: "当前系统玻璃：", value: SystemGlassEnvironment.localizedSummary(), mono: false, to: canvas, y: y) + 18

        let revealBtn = makeButton("在访达中显示配置文件", action: #selector(revealConfigInFinder))
        revealBtn.frame = NSRect(x: 0, y: 0, width: 176, height: 28)
        y = addTwoColumnRow(label: "数据路径：", control: revealBtn, to: canvas, y: y) + 30

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Tab 5: About

    private func buildAboutPane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 480))
        let s = store.settings
        var y: CGFloat = 32

        let markSize: CGFloat = 76
        let mark = ElevatedPanelBox(frame: NSRect(x: (windowWidth - markSize) / 2, y: y, width: markSize, height: markSize))
        mark.layer?.cornerRadius = 19
        let logoImg = NicheLogoRenderer.shared.image(
            config: s.logoConfig,
            pointSize: NSSize(width: 46, height: 46),
            forMenuBar: false
        )
        let logoView = NSImageView(frame: NSRect(x: 15, y: 15, width: 46, height: 46))
        logoView.image = logoImg
        logoView.imageScaling = .scaleProportionallyDown
        logoView.contentTintColor = logoImg.isTemplate ? NSColor.labelColor.withAlphaComponent(0.88) : nil
        mark.addSubview(logoView)
        canvas.addSubview(mark)
        y += markSize + 16

        let appName = NSTextField(labelWithString: "Niche")
        appName.font = NSFont.systemFont(ofSize: 23, weight: .bold)
        appName.textColor = .labelColor
        appName.alignment = .center
        appName.frame = NSRect(x: 40, y: y, width: windowWidth - 80, height: 28)
        canvas.addSubview(appName)
        y += 32

        let tagline = NSTextField(labelWithString: "给常驻后台的菜单栏应用，一方安静克制的「壁龛」")
        tagline.font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
        tagline.textColor = .secondaryLabelColor
        tagline.alignment = .center
        tagline.frame = NSRect(x: 40, y: y, width: windowWidth - 80, height: 20)
        canvas.addSubview(tagline)
        y += 24

        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
        let verLabel = NSTextField(labelWithString: "Version \(ver) (Build \(build)) · Pure AppKit · macOS 15–27")
        verLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        verLabel.textColor = .tertiaryLabelColor
        verLabel.alignment = .center
        verLabel.frame = NSRect(x: 40, y: y, width: windowWidth - 80, height: 18)
        canvas.addSubview(verLabel)
        y += 28

        y = addSectionDivider(to: canvas, y: y) + 22

        let osStr = ProcessInfo.processInfo.operatingSystemVersionString
        y = addStaticInfoRow(label: "设计理念：", value: "单图标零打扰 · 原生液态玻璃 · 极低内存常驻（~20 MB）", mono: false, to: canvas, y: y) + 12
        y = addStaticInfoRow(label: "运行系统：", value: osStr, mono: false, to: canvas, y: y) + 12
        y = addStaticInfoRow(label: "开源协议：", value: "MIT License · 欢迎 Star 与 PR", mono: false, to: canvas, y: y) + 12
        y = addStaticInfoRow(label: "GitHub 仓库：", value: "zzephyrxx / Niche", mono: true, to: canvas, y: y) + 22

        y = addSectionDivider(to: canvas, y: y) + 22

        let btnTitles: [(String, Selector, CGFloat)] = [
            ("GitHub 仓库", #selector(openGitHubRepo), 116),
            ("打开配置目录", #selector(openDataFolder), 116),
            ("MIT 许可", #selector(openLicensePage), 96),
            ("反馈建议", #selector(openIssuesPage), 96)
        ]
        let gap: CGFloat = 12
        let totalW = btnTitles.reduce(0) { $0 + $1.2 } + gap * CGFloat(btnTitles.count - 1)
        var bx = (windowWidth - totalW) / 2
        for (title, act, w) in btnTitles {
            let btn = makeButton(title, action: act)
            btn.frame = NSRect(x: bx, y: y, width: w, height: 30)
            canvas.addSubview(btn)
            bx += w + gap
        }
        y += 58

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Generous Two-Column Layout & Regular-Scale Control Helpers

    private func addTwoColumnRow(
        label: String,
        control: NSView,
        to canvas: NSView,
        y: CGFloat,
        topAligned: Bool = false
    ) -> CGFloat {
        let ctrlH = control.frame.height
        let rowH = max(ctrlH, 26)

        if !label.isEmpty {
            let lbl = NSTextField(labelWithString: label)
            lbl.font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
            lbl.textColor = .labelColor
            lbl.alignment = .right
            let ly = topAligned ? y + 3 : y + (rowH - 18) / 2
            lbl.frame = NSRect(x: horizontalPad, y: ly, width: labelColWidth, height: 18)
            canvas.addSubview(lbl)
        }

        control.frame.origin = NSPoint(
            x: controlColX,
            y: topAligned ? y : y + (rowH - ctrlH) / 2
        )
        canvas.addSubview(control)
        return y + rowH
    }

    private func addCheckboxRow(
        label: String,
        title: String,
        hint: String?,
        isOn: Bool,
        to canvas: NSView,
        y: CGFloat,
        action: Selector
    ) -> CGFloat {
        let hasHint = hint != nil && !(hint?.isEmpty ?? true)
        let blockH: CGFloat = hasHint ? 44 : 22
        let block = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: blockH))

        let check = NSButton(checkboxWithTitle: title, target: self, action: action)
        check.state = isOn ? .on : .off
        check.font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
        check.frame = NSRect(x: 0, y: 0, width: controlColW, height: 22)
        block.addSubview(check)

        if let hint, !hint.isEmpty {
            let sub = NSTextField(labelWithString: hint)
            sub.font = NSFont.systemFont(ofSize: 12)
            sub.textColor = .secondaryLabelColor
            sub.frame = NSRect(x: 20, y: 25, width: controlColW - 20, height: 18)
            block.addSubview(sub)
        }

        return addTwoColumnRow(label: label, control: block, to: canvas, y: y, topAligned: true)
    }

    private func addPermissionRow(
        label: String,
        statusText: String,
        healthy: Bool,
        hint: String,
        buttons: [(String, Selector)],
        to canvas: NSView,
        y: CGFloat
    ) -> CGFloat {
        let block = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 56))

        let pill = makeStatusPill(text: statusText, healthy: healthy)
        pill.frame.origin = NSPoint(x: 0, y: 3)
        block.addSubview(pill)

        var bx: CGFloat = pill.frame.maxX + 12
        for (title, act) in buttons {
            let btn = makeButton(title, action: act)
            btn.sizeToFit()
            let bw = max(btn.frame.width + 16, 94)
            btn.frame = NSRect(x: bx, y: 0, width: bw, height: 28)
            block.addSubview(btn)
            bx += bw + 10
        }

        let desc = NSTextField(labelWithString: hint)
        desc.font = NSFont.systemFont(ofSize: 12)
        desc.textColor = .secondaryLabelColor
        desc.lineBreakMode = .byTruncatingTail
        desc.frame = NSRect(x: 0, y: 35, width: controlColW, height: 18)
        block.addSubview(desc)

        return addTwoColumnRow(label: label, control: block, to: canvas, y: y, topAligned: true)
    }

    private func addStaticInfoRow(
        label: String,
        value: String,
        mono: Bool,
        to canvas: NSView,
        y: CGFloat
    ) -> CGFloat {
        let val = NSTextField(labelWithString: value)
        val.font = mono
            ? NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .regular)
            : NSFont.systemFont(ofSize: 13, weight: .regular)
        val.textColor = .secondaryLabelColor
        val.lineBreakMode = .byTruncatingTail
        val.frame = NSRect(x: 0, y: 0, width: controlColW, height: 18)
        return addTwoColumnRow(label: label, control: val, to: canvas, y: y)
    }

    private func addSectionDivider(to canvas: NSView, y: CGFloat) -> CGFloat {
        let div = SettingsHairline(frame: NSRect(x: horizontalPad, y: y, width: windowWidth - horizontalPad * 2, height: 0.5))
        canvas.addSubview(div)
        return y + 1
    }

    private func makeStatusPill(text: String, healthy: Bool) -> NSView {
        let width: CGFloat = text.count >= 4 ? 70 : 58
        let pill = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 22))
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 11
        let color = healthy ? NicheSettingsTheme.healthyGreen : NicheSettingsTheme.warningAmber
        pill.layer?.backgroundColor = color.withAlphaComponent(0.14).cgColor

        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        lbl.textColor = color
        lbl.alignment = .center
        lbl.frame = NSRect(x: 0, y: 3, width: width, height: 15)
        pill.addSubview(lbl)
        return pill
    }

    private func makeSegmented(labels: [String], selected: Int, width: CGFloat, action: Selector) -> NSSegmentedControl {
        let seg = NSSegmentedControl(labels: labels, trackingMode: .selectOne, target: self, action: action)
        seg.controlSize = .regular
        seg.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        seg.selectedSegment = max(0, min(selected, labels.count - 1))
        seg.frame = NSRect(x: 0, y: 0, width: width, height: 28)
        return seg
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.bezelStyle = .rounded
        btn.controlSize = .regular
        btn.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        return btn
    }

    private func glassNoteText(for theme: GlassThemeStyle) -> String {
        switch theme {
        case .auto:
            return "\(SystemGlassEnvironment.localizedSummary()) · 原生交互液态玻璃"
        case .clear:
            return "纯净高透液态玻璃 · 自动随背景亮度增强文字清晰度"
        case .tinted:
            return "高可读柔雾质感 · 任意壁纸下依然清晰易读"
        }
    }

    private func monoCaptureStatusText() -> String {
        if !LiveIconCapture.hasScreenRecordingPermission {
            return "提示：原生单色图标需开启「屏幕录制」权限采集真实顶栏图标（不做假灰度）"
        }
        let cached = engine.iconCapture.cachedNativeGlyphCount
        return cached > 0
            ? "已采集 \(cached) 个应用原生单色菜单栏图标（直接提取自顶栏，绝非灰度原图）"
            : "切换为原生单色模式时，将自动从真实顶栏采集每个应用的原生单色图标"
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
        if let secondaryHex {
            s.logoSecondaryHex = secondaryHex
        }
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
        for tile in logoTiles {
            tile.colorConfig = s.logoConfig
        }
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
        glassSyncLabel?.stringValue = glassNoteText(for: chosen)
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func togglePanelBorder(_ sender: NSButton) {
        var s = store.settings
        s.panelBorderEnabled = sender.state == .on
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func togglePanelShadow(_ sender: NSButton) {
        var s = store.settings
        s.panelShadowEnabled = sender.state == .on
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSButton) {
        let enabled = sender.state == .on
        var s = store.settings
        s.launchAtLogin = enabled
        store.settings = s
        onLaunchAtLoginToggled?(enabled)
    }

    @objc private func toggleHover(_ sender: NSButton) {
        var s = store.settings
        s.hoverTriggerEnabled = sender.state == .on
        store.settings = s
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

    @objc private func toggleScroll(_ sender: NSButton) {
        var s = store.settings
        s.scrollGestureEnabled = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleAutoClose(_ sender: NSButton) {
        var s = store.settings
        s.autoCloseAfterClick = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func iconRenderStyleChanged(_ sender: NSSegmentedControl) {
        var s = store.settings
        s.iconRenderStyle = sender.selectedSegment == 0 ? .appColor : .monochrome
        store.settings = s
        alcovePreview?.update(from: s)
        if s.iconRenderStyle == .monochrome {
            if !LiveIconCapture.hasScreenRecordingPermission {
                LiveIconCapture.requestScreenRecordingPermission()
            } else {
                engine.captureMissingVisibleGlyphsAsync(forceEvenInColorMode: true)
                engine.captureMissingTuckedGlyphsAsync { [weak self] _ in
                    guard let self, self.activePane == .appearance else { return }
                    self.selectPane(.appearance, animated: false)
                }
            }
        }
        onSettingsChanged?()
    }

    @objc private func recaptureNativeMonoIconsClicked() {
        guard LiveIconCapture.hasScreenRecordingPermission else {
            LiveIconCapture.requestScreenRecordingPermission()
            LiveIconCapture.openScreenRecordingSettings()
            return
        }
        monoCaptureHintLabel?.stringValue = "正在从真实菜单栏采集各应用原生单色图标…"
        engine.recaptureAllMonochromeGlyphs { [weak self] _ in
            guard let self else { return }
            if self.activePane == .appearance {
                self.selectPane(.appearance, animated: false)
            }
            self.onSettingsChanged?()
        }
    }

    @objc private func toggleShowNames(_ sender: NSButton) {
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

    @objc private func toggleInputModule(_ sender: NSButton) {
        var s = store.settings
        s.showInputSourceModule = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleMainBarDrawer(_ sender: NSButton) {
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
            groupTable?.reloadData()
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
        groupTable?.reloadData()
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
                self.engine.captureMissingVisibleGlyphsAsync(forceEvenInColorMode: true)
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

    @objc private func openGitHubRepo() {
        if let url = URL(string: NicheSettingsTheme.repoURL) {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openDataFolder() {
        let dir = store.storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    @objc private func openLicensePage() {
        if let url = URL(string: NicheSettingsTheme.licenseURL) {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openIssuesPage() {
        if let url = URL(string: NicheSettingsTheme.issuesURL) {
            NSWorkspace.shared.open(url)
        }
    }
}

@MainActor
private final class GroupTableBridge: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private let store: LayoutStore

    init(store: LayoutStore) {
        self.store = store
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        store.groups.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < store.groups.count else { return nil }
        let g = store.groups[row]
        let cell = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 34))

        let title = NSTextField(labelWithString: g.name)
        title.font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
        title.textColor = .labelColor
        title.frame = NSRect(x: 12, y: 8, width: 280, height: 18)
        cell.addSubview(title)

        let badge = NSTextField(labelWithString: "\(g.itemKeys.count) 项")
        badge.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        badge.textColor = .secondaryLabelColor
        badge.alignment = .right
        badge.frame = NSRect(x: 334, y: 8, width: 68, height: 18)
        cell.addSubview(badge)
        return cell
    }
}
