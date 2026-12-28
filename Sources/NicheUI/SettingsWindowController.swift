import AppKit
import NicheCore
import NicheMenuBarEngine
import QuartzCore
import UniformTypeIdentifiers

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

/// Clean adaptive surface palette with crisp contrast in both Light and Dark Mode (never flat grey).
@MainActor
private enum NicheSettingsTheme {
    static let repoURL = "https://github.com/zzephyrxx/Niche"
    static let licenseURL = "https://github.com/zzephyrxx/Niche/blob/main/LICENSE"
    static let issuesURL = "https://github.com/zzephyrxx/Niche/issues"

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

// MARK: - Live Interactive Preview Stage 1: Menu Bar Single-Icon Example (General Tab)

@MainActor
private final class MenuBarLivePreviewView: NSView {
    var triggerStyle: TriggerIconStyle {
        didSet { needsDisplay = true }
    }

    init(triggerStyle: TriggerIconStyle, frame: NSRect) {
        self.triggerStyle = triggerStyle
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds

        // Crisp luminous macOS desktop sky backdrop
        let c1 = NSColor(srgbRed: 0.14, green: 0.25, blue: 0.56, alpha: 1.0)
        let c2 = NSColor(srgbRed: 0.34, green: 0.44, blue: 0.86, alpha: 1.0)
        let c3 = NSColor(srgbRed: 0.72, green: 0.55, blue: 0.82, alpha: 1.0)
        if let grad = NSGradient(colors: [c1, c2, c3]) {
            grad.draw(in: b, angle: -18)
        }

        // Translucent macOS top menu bar strip
        let barH: CGFloat = 28
        let barRect = NSRect(x: 0, y: b.height - barH, width: b.width, height: barH)
        NSColor.black.withAlphaComponent(0.28).setFill()
        barRect.fill()
        NSColor.white.withAlphaComponent(0.14).setFill()
        NSRect(x: 0, y: b.height - barH, width: b.width, height: 0.5).fill()

        // Subtle left-side menu bar brand items
        let leftAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.88)
        ]
        ("   Finder" as NSString).draw(at: NSPoint(x: 12, y: b.height - 21), withAttributes: leftAttrs)

        // Right-side system clock + Wi-Fi + highlighted single Niche icon
        let clockAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.90)
        ]
        ("16:45" as NSString).draw(at: NSPoint(x: b.width - 42, y: b.height - 20.5), withAttributes: clockAttrs)

        let sysCfg = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .medium)
        let rightSymbols = ["wifi", "battery.100"]
        var rx = b.width - 66
        for symName in rightSymbols {
            if let img = NSImage(systemSymbolName: symName, accessibilityDescription: nil)?.withSymbolConfiguration(sysCfg) {
                drawTintedSymbol(img, tint: NSColor.white.withAlphaComponent(0.82), in: NSRect(x: rx, y: b.height - 20, width: 16, height: 12))
            }
            rx -= 22
        }

        // Highlighted single Niche icon pill in the menu bar
        let nichePill = NSRect(x: rx - 10, y: b.height - 23.5, width: 26, height: 19)
        let pillPath = NSBezierPath(roundedRect: nichePill, xRadius: 5, yRadius: 5)
        NSColor.white.withAlphaComponent(0.22).setFill()
        pillPath.fill()
        NSColor.white.withAlphaComponent(0.55).setStroke()
        pillPath.lineWidth = 0.75
        pillPath.stroke()

        let nicheCfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
        if let sym = NSImage(systemSymbolName: triggerStyle.closedSymbolName, accessibilityDescription: nil)?.withSymbolConfiguration(nicheCfg) {
            drawTintedSymbol(sym, tint: .white, in: NSRect(x: nichePill.midX - 7, y: nichePill.midY - 6.5, width: 14, height: 13))
        }

        // Subtle caption below menu bar showing "仅此一个单图标"
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.82)
        ]
        let caption = "顶栏仅保留唯一 Niche 图标「\(triggerStyle.displayName)」· 零双箭头" as NSString
        caption.draw(at: NSPoint(x: 12, y: 12), withAttributes: hintAttrs)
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

// MARK: - Live Interactive Preview Stage 2: Full Alcove Live Example (Appearance Tab)

@MainActor
private final class AlcoveLivePreviewStage: NSView {
    var glassTheme: GlassThemeStyle
    var iconStyle: IconRenderStyle
    var showAppNames: Bool
    var gridColumns: Int
    var triggerStyle: TriggerIconStyle
    private let sampleIcons: [(name: String, color: NSColor, symbol: String, liveIcon: NSImage?)]

    init(
        settings: NicheSettings,
        liveSampleItems: [(name: String, icon: NSImage)],
        frame: NSRect
    ) {
        self.glassTheme = settings.glassTheme
        self.iconStyle = settings.iconRenderStyle
        self.showAppNames = settings.showAppNames
        self.gridColumns = settings.gridColumns
        self.triggerStyle = settings.triggerIconStyle

        let defaults: [(String, NSColor, String)] = [
            ("PixPin", NSColor(srgbRed: 0.24, green: 0.56, blue: 0.96, alpha: 1), "scissors"),
            ("Monitor", NSColor(srgbRed: 0.58, green: 0.38, blue: 0.95, alpha: 1), "sun.max.fill"),
            ("DockDoor", NSColor(srgbRed: 0.96, green: 0.56, blue: 0.24, alpha: 1), "macwindow"),
            ("RClick", NSColor(srgbRed: 0.16, green: 0.72, blue: 0.42, alpha: 1), "computermouse.fill"),
            ("输入法", NSColor(srgbRed: 0.16, green: 0.64, blue: 0.88, alpha: 1), "globe"),
            ("WPS", NSColor(srgbRed: 0.92, green: 0.30, blue: 0.26, alpha: 1), "doc.text.fill"),
            ("WinDock", NSColor(srgbRed: 0.22, green: 0.44, blue: 0.88, alpha: 1), "rectangle.split.2x1.fill"),
            ("Traffic", NSColor(srgbRed: 0.44, green: 0.48, blue: 0.56, alpha: 1), "gauge.with.dots.needle.67percent")
        ]

        var built: [(String, NSColor, String, NSImage?)] = []
        for i in 0..<8 {
            if i < liveSampleItems.count {
                built.append((liveSampleItems[i].name, defaults[i].1, defaults[i].2, liveSampleItems[i].icon))
            } else {
                built.append((defaults[i].0, defaults[i].1, defaults[i].2, nil))
            }
        }
        self.sampleIcons = built

        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func update(from settings: NicheSettings) {
        glassTheme = settings.glassTheme
        iconStyle = settings.iconRenderStyle
        showAppNames = settings.showAppNames
        gridColumns = settings.gridColumns
        triggerStyle = settings.triggerIconStyle
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds

        // 1. Vibrant, refined macOS horizon gradient wallpaper (shows off Liquid Glass refraction!)
        let sky1 = NSColor(srgbRed: 0.10, green: 0.17, blue: 0.38, alpha: 1.0)
        let sky2 = NSColor(srgbRed: 0.27, green: 0.35, blue: 0.74, alpha: 1.0)
        let sky3 = NSColor(srgbRed: 0.65, green: 0.45, blue: 0.76, alpha: 1.0)
        let sky4 = NSColor(srgbRed: 0.94, green: 0.64, blue: 0.54, alpha: 1.0)
        if let grad = NSGradient(colors: [sky1, sky2, sky3, sky4]) {
            grad.draw(in: b, angle: -24)
        }

        // Soft glowing bokeh orb behind the panel so Clear vs Tinted glass difference is unmistakable
        let orbRect = NSRect(x: b.midX - 50, y: 18, width: 150, height: 150)
        if let orbGrad = NSGradient(
            starting: NSColor(srgbRed: 0.48, green: 0.85, blue: 0.98, alpha: 0.55),
            ending: NSColor(srgbRed: 0.48, green: 0.85, blue: 0.98, alpha: 0.0)
        ) {
            orbGrad.draw(in: NSBezierPath(ovalIn: orbRect), relativeCenterPosition: .zero)
        }

        // 2. Mini top menu bar
        let barH: CGFloat = 22
        NSColor.black.withAlphaComponent(0.28).setFill()
        NSRect(x: 0, y: b.height - barH, width: b.width, height: barH).fill()

        // Single Niche trigger icon centered above the alcove preview
        let trigX = b.midX
        let trigBadge = NSRect(x: trigX - 11, y: b.height - 19, width: 22, height: 16)
        NSColor.white.withAlphaComponent(0.24).setFill()
        NSBezierPath(roundedRect: trigBadge, xRadius: 4, yRadius: 4).fill()
        let symCfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
        if let img = NSImage(systemSymbolName: triggerStyle.openSymbolName, accessibilityDescription: nil)?.withSymbolConfiguration(symCfg) {
            drawTintedSymbol(img, tint: .white, in: NSRect(x: trigBadge.midX - 5.5, y: trigBadge.midY - 5, width: 11, height: 10))
        }

        // 3. Miniature Niche Liquid Glass Alcove Panel (adapts live to ALL appearance settings!)
        let cols = max(3, min(gridColumns, 5))
        let panelW: CGFloat = showAppNames ? 186 : CGFloat(cols) * 34 + 28
        let panelH: CGFloat = showAppNames ? 124 : (cols == 5 ? 92 : 116)
        let panelRect = NSRect(
            x: (b.width - panelW) / 2,
            y: b.height - barH - 6 - panelH,
            width: panelW,
            height: panelH
        )

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let glassAlpha: CGFloat
        switch glassTheme {
        case .clear: glassAlpha = isDark ? 0.24 : 0.22
        case .regular: glassAlpha = isDark ? 0.46 : 0.48
        case .tinted: glassAlpha = isDark ? 0.72 : 0.78
        case .auto:
            let t = CGFloat(SystemGlassEnvironment.currentSystemTintAmount() ?? 0.5)
            glassAlpha = (isDark ? 0.26 : 0.24) + t * 0.48
        }

        let panelPath = NSBezierPath(roundedRect: panelRect, xRadius: 14, yRadius: 14)
        let fillBase = isDark
            ? NSColor(srgbRed: 0.11, green: 0.12, blue: 0.15, alpha: glassAlpha)
            : NSColor.white.withAlphaComponent(glassAlpha)
        fillBase.setFill()
        panelPath.fill()

        // Crisp refractive specular highlight border
        NSColor.white.withAlphaComponent(isDark ? 0.28 : 0.68).setStroke()
        panelPath.lineWidth = 0.9
        panelPath.stroke()

        let textInk: NSColor = {
            if isDark || glassAlpha < 0.36 {
                return NSColor.white.withAlphaComponent(0.92)
            }
            return NSColor(srgbRed: 0.12, green: 0.14, blue: 0.18, alpha: 0.92)
        }()

        // Panel Header ("Niche")
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: textInk
        ]
        ("Niche" as NSString).draw(at: NSPoint(x: panelRect.minX + 11, y: panelRect.maxY - 19), withAttributes: titleAttrs)

        // Subtle mode caption badge inside left-bottom corner of stage
        let stageCaptionAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.84)
        ]
        let layoutSummary = showAppNames ? "列表模式" : "\(cols) 列无框网格"
        let stageNote = "实时预览 · \(glassTheme.displayName) · \(layoutSummary)" as NSString
        stageNote.draw(at: NSPoint(x: 12, y: 10), withAttributes: stageCaptionAttrs)

        // 4. Populate floating cardless icons (Grid OR List) inside the miniature Alcove!
        if showAppNames {
            let rowCount = 4
            var ry = panelRect.maxY - 40
            let rowAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9.5, weight: .regular),
                .foregroundColor: textInk.withAlphaComponent(0.88)
            ]
            for i in 0..<rowCount {
                let sample = sampleIcons[i]
                let iconRect = NSRect(x: panelRect.minX + 11, y: ry, width: 15, height: 15)
                drawSampleIcon(sample, in: iconRect, ink: textInk)
                (sample.name as NSString).draw(at: NSPoint(x: panelRect.minX + 32, y: ry + 1.5), withAttributes: rowAttrs)
                ry -= 21
            }
        } else {
            let maxCount = min(sampleIcons.count, cols * 2)
            let startX = panelRect.minX + 14
            let topRowY = panelRect.maxY - 52
            let cellW: CGFloat = 34
            let cellH: CGFloat = 34
            for i in 0..<maxCount {
                let row = i / cols
                let col = i % cols
                let ix = startX + CGFloat(col) * cellW + 5
                let iy = topRowY - CGFloat(row) * cellH + 5
                drawSampleIcon(sampleIcons[i], in: NSRect(x: ix, y: iy, width: 22, height: 22), ink: textInk)
            }
        }
    }

    private func drawSampleIcon(
        _ sample: (name: String, color: NSColor, symbol: String, liveIcon: NSImage?),
        in rect: NSRect,
        ink: NSColor
    ) {
        if iconStyle == .monochrome {
            let cfg = NSImage.SymbolConfiguration(pointSize: rect.width * 0.68, weight: .medium)
            if let sym = NSImage(systemSymbolName: sample.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
                let inset = rect.insetBy(dx: rect.width * 0.14, dy: rect.height * 0.14)
                drawTintedSymbol(sym, tint: ink.withAlphaComponent(0.88), in: inset)
            }
            return
        }

        if let realImg = sample.liveIcon {
            if realImg.isTemplate {
                drawTintedSymbol(realImg, tint: ink, in: rect.insetBy(dx: 2, dy: 2))
            } else {
                realImg.draw(in: rect)
            }
            return
        }

        // Crisp fallback squircle when fewer than 8 apps are running
        let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.24, yRadius: rect.height * 0.24)
        sample.color.setFill()
        path.fill()
        let cfg = NSImage.SymbolConfiguration(pointSize: rect.width * 0.52, weight: .semibold)
        if let sym = NSImage(systemSymbolName: sample.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            drawTintedSymbol(sym, tint: .white, in: rect.insetBy(dx: rect.width * 0.22, dy: rect.height * 0.22))
        }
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

// MARK: - Selectable Trigger Style Tile

@MainActor
private final class TriggerStyleTileView: NSView {
    let style: TriggerIconStyle
    var isSelected: Bool { didSet { updateStyle() } }
    var onSelect: ((TriggerIconStyle) -> Void)?

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    init(style: TriggerIconStyle, selected: Bool, frame: NSRect) {
        self.style = style
        self.isSelected = selected
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 9

        let cfg = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        iconView.image = NSImage(systemSymbolName: style.closedSymbolName, accessibilityDescription: style.displayName)?
            .withSymbolConfiguration(cfg)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.frame = NSRect(x: (frame.width - 20) / 2, y: frame.height - 30, width: 20, height: 20)
        addSubview(iconView)

        titleLabel.stringValue = style.displayName
        titleLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        titleLabel.alignment = .center
        titleLabel.frame = NSRect(x: 4, y: 6, width: frame.width - 8, height: 14)
        addSubview(titleLabel)

        updateStyle()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateStyle()
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onSelect?(style)
        }
    }

    private func updateStyle() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if self.isSelected {
                self.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.11).cgColor
                self.layer?.borderColor = NSColor.controlAccentColor.cgColor
                self.layer?.borderWidth = 1.5
                self.iconView.contentTintColor = .controlAccentColor
                self.titleLabel.textColor = .controlAccentColor
            } else {
                self.layer?.backgroundColor = NicheSettingsTheme.elevatedSurface.cgColor
                self.layer?.borderColor = NicheSettingsTheme.subtleBorder.cgColor
                self.layer?.borderWidth = 0.5
                self.iconView.contentTintColor = NSColor.labelColor.withAlphaComponent(0.75)
                self.titleLabel.textColor = .secondaryLabelColor
            }
        }
    }
}

// MARK: - Main Spacious 640pt Pure AppKit Settings Window Controller

/// Spacious, luminous Pure AppKit macOS Preferences window (`640pt` wide) featuring:
/// - Apple-native Two-Column Preferences rhythm (right-aligned concise labels + left-aligned controls)
/// - Live interactive Menu Bar & Alcove visual preview stages that respond immediately to every toggle
/// - 5 balanced tabs: `常规` · `外观` · `整理` · `权限` · `关于`
/// - Zero SwiftUI overhead; lazily allocated and released on close so idle memory stays ~20 MB.
@MainActor
public final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    private let store: LayoutStore
    private let engine: MenuBarEngine

    public var onSettingsChanged: (() -> Void)?
    public var onWindowClosed: (() -> Void)?
    public var onLaunchAtLoginToggled: ((Bool) -> Void)?

    private let windowWidth: CGFloat = 640
    private let labelColWidth: CGFloat = 152
    private let colGap: CGFloat = 18
    private let horizontalPad: CGFloat = 30

    private var activePane: SettingsPaneID = .general
    private var menuBarPreview: MenuBarLivePreviewView?
    private var alcovePreview: AlcoveLivePreviewStage?
    private var triggerTiles: [TriggerStyleTileView] = []
    private var glassSyncLabel: NSTextField?
    private var hoverDelayLabel: NSTextField?
    private var groupTable: NSTableView?
    private var groupDataSource: GroupTableBridge?

    public init(store: LayoutStore, engine: MenuBarEngine) {
        self.store = store
        self.engine = engine

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 500),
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

    // MARK: - Tab 1: General (Spacious 2-Column + Live Menu Bar Preview)

    private func buildGeneralPane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 500))
        let s = store.settings
        var y: CGFloat = 24

        // Live Menu Bar Preview Stage
        let preview = MenuBarLivePreviewView(
            triggerStyle: s.triggerIconStyle,
            frame: NSRect(x: 0, y: 0, width: controlColW, height: 64)
        )
        menuBarPreview = preview
        y = addTwoColumnRow(label: "顶栏预览：", control: preview, to: canvas, y: y, topAligned: true) + 14

        // Single-icon selector
        let tileGrid = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 58))
        triggerTiles.removeAll()
        let gap: CGFloat = 10
        let count = CGFloat(TriggerIconStyle.allCases.count)
        let tileW = floor((controlColW - gap * (count - 1)) / count)
        for (i, style) in TriggerIconStyle.allCases.enumerated() {
            let f = NSRect(x: CGFloat(i) * (tileW + gap), y: 0, width: tileW, height: 58)
            let tile = TriggerStyleTileView(style: style, selected: style == s.triggerIconStyle, frame: f)
            tile.onSelect = { [weak self] chosen in
                self?.selectTriggerStyle(chosen)
            }
            tileGrid.addSubview(tile)
            triggerTiles.append(tile)
        }
        y = addTwoColumnRow(label: "菜单栏图标：", control: tileGrid, to: canvas, y: y, topAligned: true) + 18

        y = addSectionDivider(to: canvas, y: y) + 16

        // Startup & Behavior
        y = addCheckboxRow(
            label: "启动：",
            title: "登录 macOS 时自动启动 Niche",
            hint: nil,
            isOn: s.launchAtLogin,
            to: canvas,
            y: y,
            action: #selector(toggleLaunchAtLogin(_:))
        ) + 14

        y = addCheckboxRow(
            label: "唤出方式：",
            title: "悬停在 Niche 图标上自动展开壁龛",
            hint: "指针移出面板后自动静默收起",
            isOn: s.hoverTriggerEnabled,
            to: canvas,
            y: y,
            action: #selector(toggleHover(_:))
        ) + 12

        // Hover delay slider
        let sliderRow = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 24))
        let slider = NSSlider(value: Double(s.hoverOpenDelayMs), minValue: 40, maxValue: 400, target: self, action: #selector(hoverDelayChanged(_:)))
        slider.controlSize = .small
        slider.frame = NSRect(x: 0, y: 4, width: 220, height: 16)
        sliderRow.addSubview(slider)
        let delayLbl = NSTextField(labelWithString: "\(s.hoverOpenDelayMs) ms")
        delayLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        delayLbl.textColor = .secondaryLabelColor
        delayLbl.frame = NSRect(x: 230, y: 3, width: 64, height: 16)
        sliderRow.addSubview(delayLbl)
        hoverDelayLabel = delayLbl
        y = addTwoColumnRow(label: "悬停防误触：", control: sliderRow, to: canvas, y: y) + 12

        y = addCheckboxRow(
            label: "",
            title: "在顶部菜单栏轻滑触控板 / 滚轮唤出",
            hint: "向下轻滑展开壁龛，向上轻滑收起",
            isOn: s.scrollGestureEnabled,
            to: canvas,
            y: y,
            action: #selector(toggleScroll(_:))
        ) + 16

        y = addSectionDivider(to: canvas, y: y) + 16

        y = addCheckboxRow(
            label: "交互行为：",
            title: "点击收纳图标并触发菜单后自动收起壁龛",
            hint: "关闭后壁龛保持常开，适合连续操作多个后台应用",
            isOn: s.autoCloseAfterClick,
            to: canvas,
            y: y,
            action: #selector(toggleAutoClose(_:))
        ) + 26

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Tab 2: Appearance (Live Alcove Stage + Real-Time Visual Controls)

    private func buildAppearancePane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 540))
        let s = store.settings
        var y: CGFloat = 24

        // Build live sample icons from user's own running/tucked apps so the preview feels truly alive!
        let liveSamples: [(String, NSImage)] = engine.items
            .filter { $0.isManageableItem }
            .prefix(8)
            .map { ($0.displayLabel, engine.iconCapture.icon(for: $0, style: .appColor)) }

        let stage = AlcoveLivePreviewStage(
            settings: s,
            liveSampleItems: liveSamples,
            frame: NSRect(x: 0, y: 0, width: controlColW, height: 168)
        )
        alcovePreview = stage
        y = addTwoColumnRow(label: "效果实例：", control: stage, to: canvas, y: y, topAligned: true) + 18

        y = addSectionDivider(to: canvas, y: y) + 16

        // Liquid Glass segmented selector + live system sync summary
        let glassBlock = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 46))
        let glassSeg = NSSegmentedControl(
            labels: GlassThemeStyle.allCases.map(\.displayName),
            trackingMode: .selectOne,
            target: self,
            action: #selector(glassThemeSegChanged(_:))
        )
        glassSeg.selectedSegment = GlassThemeStyle.allCases.firstIndex(of: s.glassTheme) ?? 0
        glassSeg.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
        glassBlock.addSubview(glassSeg)

        let syncNote = NSTextField(labelWithString: glassNoteText(for: s.glassTheme))
        syncNote.font = NSFont.systemFont(ofSize: 11)
        syncNote.textColor = .secondaryLabelColor
        syncNote.frame = NSRect(x: 2, y: 29, width: controlColW - 4, height: 15)
        glassBlock.addSubview(syncNote)
        glassSyncLabel = syncNote

        y = addTwoColumnRow(label: "液态玻璃材质：", control: glassBlock, to: canvas, y: y, topAligned: true) + 14

        // Icon style
        let iconBlock = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 44))
        let iconSeg = NSSegmentedControl(
            labels: ["原色应用图标", "单色菜单栏图标"],
            trackingMode: .selectOne,
            target: self,
            action: #selector(iconRenderStyleChanged(_:))
        )
        iconSeg.selectedSegment = s.iconRenderStyle == .appColor ? 0 : 1
        iconSeg.frame = NSRect(x: 0, y: 0, width: 240, height: 24)
        iconBlock.addSubview(iconSeg)

        let iconHint = NSTextField(labelWithString: "无框悬浮在液态玻璃表面，输入法直接采用系统原生图标")
        iconHint.font = NSFont.systemFont(ofSize: 11)
        iconHint.textColor = .secondaryLabelColor
        iconHint.frame = NSRect(x: 2, y: 28, width: controlColW - 4, height: 15)
        iconBlock.addSubview(iconHint)
        y = addTwoColumnRow(label: "图标风格：", control: iconBlock, to: canvas, y: y, topAligned: true) + 14

        // Grid vs List + Columns
        let colSeg = NSSegmentedControl(
            labels: ["3 列", "4 列", "5 列"],
            trackingMode: .selectOne,
            target: self,
            action: #selector(gridColsChanged(_:))
        )
        colSeg.selectedSegment = max(0, min(s.gridColumns - 3, 2))
        colSeg.frame = NSRect(x: 0, y: 0, width: 180, height: 24)
        y = addTwoColumnRow(label: "网格列数：", control: colSeg, to: canvas, y: y) + 12

        y = addCheckboxRow(
            label: "排版模式：",
            title: "显示应用名称（切换为单列列表）",
            hint: "关闭时以紧凑无框网格呈现，点击上方预览可即时观察差异",
            isOn: s.showAppNames,
            to: canvas,
            y: y,
            action: #selector(toggleShowNames(_:))
        ) + 16

        y = addSectionDivider(to: canvas, y: y) + 16

        y = addCheckboxRow(
            label: "附加模块：",
            title: "底部显示「主菜单栏」快拖区（支持上下互拖收纳与放回）",
            hint: nil,
            isOn: s.showMainBarDrawerInAlcove,
            to: canvas,
            y: y,
            action: #selector(toggleMainBarDrawer(_:))
        ) + 10

        y = addCheckboxRow(
            label: "",
            title: "额外显示独立「输入法」快捷切换条",
            hint: "已将原生输入法图标拖入壁龛时，可关闭此条保持极简",
            isOn: s.showInputSourceModule,
            to: canvas,
            y: y,
            action: #selector(toggleInputModule(_:))
        ) + 26

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Tab 3: Organize (Groups + Visual Gesture Guide + Backup)

    private func buildOrganizePane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 470))
        var y: CGFloat = 24

        // Concise 3-step gesture visual guide ("交互示例")
        let guideBox = ElevatedPanelBox(frame: NSRect(x: 0, y: 0, width: controlColW, height: 64))
        let steps: [(String, String)] = [
            ("收纳进壁龛", "⌘ 拖顶栏图标，或从主栏拖入"),
            ("就地展开菜单", "左 / 右键在图标旁镜像弹出"),
            ("放回主菜单栏", "拖到底部释放区或主栏松手")
        ]
        let stepW = floor((controlColW - 24) / 3)
        for (i, item) in steps.enumerated() {
            let sx = 12 + CGFloat(i) * stepW
            let t = NSTextField(labelWithString: item.0)
            t.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
            t.textColor = .labelColor
            t.frame = NSRect(x: sx, y: 12, width: stepW - 8, height: 15)
            guideBox.addSubview(t)

            let d = NSTextField(wrappingLabelWithString: item.1)
            d.font = NSFont.systemFont(ofSize: 10.5)
            d.textColor = .secondaryLabelColor
            d.frame = NSRect(x: sx, y: 30, width: stepW - 8, height: 26)
            guideBox.addSubview(d)
        }
        y = addTwoColumnRow(label: "操作指引：", control: guideBox, to: canvas, y: y, topAligned: true) + 18

        y = addSectionDivider(to: canvas, y: y) + 16

        // Groups editor card
        let groupCard = ElevatedPanelBox(frame: NSRect(x: 0, y: 0, width: controlColW, height: 176))
        let scroll = NSScrollView(frame: NSRect(x: 2, y: 2, width: controlColW - 4, height: 132))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let table = NSTableView()
        table.backgroundColor = .clear
        table.rowHeight = 32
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

        let div = SettingsHairline(frame: NSRect(x: 12, y: 136, width: controlColW - 24, height: 0.5))
        groupCard.addSubview(div)

        let addBtn = makeButton("新建分组", action: #selector(addGroupClicked))
        addBtn.frame = NSRect(x: 12, y: 144, width: 78, height: 24)
        groupCard.addSubview(addBtn)

        let renameBtn = makeButton("重命名", action: #selector(renameGroupClicked))
        renameBtn.frame = NSRect(x: 98, y: 144, width: 66, height: 24)
        groupCard.addSubview(renameBtn)

        let delBtn = makeButton("删除", action: #selector(deleteGroupClicked))
        delBtn.frame = NSRect(x: 172, y: 144, width: 56, height: 24)
        groupCard.addSubview(delBtn)

        y = addTwoColumnRow(label: "壁龛分组：", control: groupCard, to: canvas, y: y, topAligned: true) + 18

        y = addSectionDivider(to: canvas, y: y) + 16

        // Backup buttons
        let backupRow = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 44))
        let expBtn = makeButton("导出 JSON…", action: #selector(exportJSONClicked))
        expBtn.frame = NSRect(x: 0, y: 0, width: 92, height: 24)
        let impBtn = makeButton("导入 JSON…", action: #selector(importJSONClicked))
        impBtn.frame = NSRect(x: 100, y: 0, width: 92, height: 24)
        let rstBtn = makeButton("恢复默认", action: #selector(resetClicked))
        rstBtn.frame = NSRect(x: 200, y: 0, width: 78, height: 24)
        backupRow.addSubview(expBtn)
        backupRow.addSubview(impBtn)
        backupRow.addSubview(rstBtn)
        let backupHint = NSTextField(labelWithString: "配置文件原子写入 ~/Library/Application Support/Niche/layout.json")
        backupHint.font = NSFont.systemFont(ofSize: 11)
        backupHint.textColor = .secondaryLabelColor
        backupHint.frame = NSRect(x: 2, y: 29, width: controlColW - 4, height: 15)
        backupRow.addSubview(backupHint)
        y = addTwoColumnRow(label: "配置备份：", control: backupRow, to: canvas, y: y, topAligned: true) + 14

        let kbBtn = makeButton("打开系统键盘设置…", action: #selector(openInputSettingsClicked))
        kbBtn.frame = NSRect(x: 0, y: 0, width: 136, height: 24)
        y = addTwoColumnRow(label: "系统输入法：", control: kbBtn, to: canvas, y: y) + 26

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Tab 4: Permissions & Diagnostics

    private func buildPermissionsPane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 430))
        var y: CGFloat = 24

        let axOK = AXDiscoveryService.isAccessibilityTrusted
        y = addPermissionRow(
            label: "辅助功能：",
            statusText: axOK ? "已授权" : "需要授权",
            healthy: axOK,
            hint: "用于发现菜单栏图标、在光标位置镜像展开右键菜单以及重定位弹窗。",
            buttons: [(axOK ? "系统设置" : "前往授权", #selector(openAXSettings))],
            to: canvas,
            y: y
        ) + 16

        let fdaOK = engine.nativeHider.hasAccess
        y = addPermissionRow(
            label: "原生隐藏权限：",
            statusText: fdaOK ? "已就绪" : "未授权",
            healthy: fdaOK,
            hint: "macOS 27 原生按应用隐藏（零鼠标模拟、无双箭头）。可仅授权单个配置文件或开启完全磁盘访问。",
            buttons: [
                ("选择文件授权…", #selector(requestScopedPlistAccess)),
                ("完全磁盘访问", #selector(openFDASettings))
            ],
            to: canvas,
            y: y
        ) + 16

        let srOK = LiveIconCapture.hasScreenRecordingPermission
        y = addPermissionRow(
            label: "屏幕录制：",
            statusText: srOK ? "已授权" : "可选",
            healthy: srOK,
            hint: "默认彩色原色图标模式完全不需要此权限；仅切换至「单色菜单栏图标」模式时按需使用。",
            buttons: [("系统设置", #selector(openSRSettings))],
            to: canvas,
            y: y
        ) + 18

        y = addSectionDivider(to: canvas, y: y) + 16

        y = addStaticInfoRow(label: "底层隐藏引擎：", value: engine.backend.backendName, mono: true, to: canvas, y: y) + 10
        y = addStaticInfoRow(label: "物理内存占用：", value: String(format: "%.1f MB（纯原生 AppKit）", MemoryTelemetry.physicalFootprintMB()), mono: true, to: canvas, y: y) + 10
        y = addStaticInfoRow(label: "当前系统玻璃：", value: SystemGlassEnvironment.localizedSummary(), mono: false, to: canvas, y: y) + 14

        let revealBtn = makeButton("在访达中显示配置文件", action: #selector(revealConfigInFinder))
        revealBtn.frame = NSRect(x: 0, y: 0, width: 152, height: 24)
        y = addTwoColumnRow(label: "数据路径：", control: revealBtn, to: canvas, y: y) + 26

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Tab 5: About (Clean Open-Source Brand Showcase)

    private func buildAboutPane() -> NSView {
        let canvas = SettingsCanvasView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: 440))
        var y: CGFloat = 28

        // Centered brand squircle (reserved for future official Niche logo)
        let markSize: CGFloat = 68
        let mark = NSView(frame: NSRect(x: (windowWidth - markSize) / 2, y: y, width: markSize, height: markSize))
        mark.wantsLayer = true
        let grad = CAGradientLayer()
        grad.frame = mark.bounds
        grad.cornerRadius = 17
        grad.colors = [
            NSColor(srgbRed: 0.24, green: 0.56, blue: 0.98, alpha: 1.0).cgColor,
            NSColor(srgbRed: 0.38, green: 0.40, blue: 0.94, alpha: 1.0).cgColor
        ]
        grad.startPoint = CGPoint(x: 0, y: 0)
        grad.endPoint = CGPoint(x: 1, y: 1)
        mark.layer?.addSublayer(grad)
        mark.layer?.shadowOpacity = 0.18
        mark.layer?.shadowRadius = 12
        mark.layer?.shadowOffset = CGSize(width: 0, height: -4)
        mark.layer?.shadowColor = NSColor(srgbRed: 0.24, green: 0.45, blue: 0.95, alpha: 1.0).cgColor

        let symCfg = NSImage.SymbolConfiguration(pointSize: 28, weight: .semibold)
        let symView = NSImageView(frame: NSRect(x: 16, y: 16, width: 36, height: 36))
        symView.image = NSImage(systemSymbolName: store.settings.triggerIconStyle.closedSymbolName, accessibilityDescription: "Niche")?
            .withSymbolConfiguration(symCfg)
        symView.contentTintColor = .white
        mark.addSubview(symView)
        canvas.addSubview(mark)
        y += markSize + 14

        let appName = NSTextField(labelWithString: "Niche")
        appName.font = NSFont.systemFont(ofSize: 22, weight: .bold)
        appName.textColor = .labelColor
        appName.alignment = .center
        appName.frame = NSRect(x: 40, y: y, width: windowWidth - 80, height: 26)
        canvas.addSubview(appName)
        y += 30

        let tagline = NSTextField(labelWithString: "给常驻后台的菜单栏应用，一方安静克制的「壁龛」")
        tagline.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        tagline.textColor = .secondaryLabelColor
        tagline.alignment = .center
        tagline.frame = NSRect(x: 40, y: y, width: windowWidth - 80, height: 18)
        canvas.addSubview(tagline)
        y += 22

        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
        let verLabel = NSTextField(labelWithString: "Version \(ver) (Build \(build)) · Pure AppKit · macOS 15–27")
        verLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        verLabel.textColor = .tertiaryLabelColor
        verLabel.alignment = .center
        verLabel.frame = NSRect(x: 40, y: y, width: windowWidth - 80, height: 16)
        canvas.addSubview(verLabel)
        y += 28

        y = addSectionDivider(to: canvas, y: y) + 18

        // Clean concise info block
        let osStr = ProcessInfo.processInfo.operatingSystemVersionString
        y = addStaticInfoRow(label: "设计理念：", value: "单图标零打扰 · 原生液态玻璃 · 极低内存常驻（~20 MB）", mono: false, to: canvas, y: y) + 10
        y = addStaticInfoRow(label: "运行系统：", value: osStr, mono: false, to: canvas, y: y) + 10
        y = addStaticInfoRow(label: "开源协议：", value: "MIT License · 欢迎 Star 与 PR", mono: false, to: canvas, y: y) + 10
        y = addStaticInfoRow(label: "作者与仓库：", value: "zzephyrxx / Niche", mono: true, to: canvas, y: y) + 20

        y = addSectionDivider(to: canvas, y: y) + 18

        // Centered Action Buttons Row
        let btnTitles: [(String, Selector, CGFloat)] = [
            ("GitHub 仓库", #selector(openGitHubRepo), 104),
            ("打开配置目录", #selector(openDataFolder), 104),
            ("MIT 许可", #selector(openLicensePage), 86),
            ("反馈建议", #selector(openIssuesPage), 86)
        ]
        let gap: CGFloat = 10
        let totalW = btnTitles.reduce(0) { $0 + $1.2 } + gap * CGFloat(btnTitles.count - 1)
        var bx = (windowWidth - totalW) / 2
        for (title, act, w) in btnTitles {
            let btn = makeButton(title, action: act)
            btn.frame = NSRect(x: bx, y: y, width: w, height: 26)
            canvas.addSubview(btn)
            bx += w + gap
        }
        y += 52

        canvas.frame = NSRect(x: 0, y: 0, width: windowWidth, height: y)
        return canvas
    }

    // MARK: - Classic Apple Two-Column Preferences Layout Helpers

    private func addTwoColumnRow(
        label: String,
        control: NSView,
        to canvas: NSView,
        y: CGFloat,
        topAligned: Bool = false
    ) -> CGFloat {
        let ctrlH = control.frame.height
        let rowH = max(ctrlH, 22)

        if !label.isEmpty {
            let lbl = NSTextField(labelWithString: label)
            lbl.font = NSFont.systemFont(ofSize: 13, weight: .regular)
            lbl.textColor = .labelColor
            lbl.alignment = .right
            let ly = topAligned ? y + 2 : y + (rowH - 17) / 2
            lbl.frame = NSRect(x: horizontalPad, y: ly, width: labelColWidth, height: 17)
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
        let blockH: CGFloat = hasHint ? 38 : 20
        let block = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: blockH))

        let check = NSButton(checkboxWithTitle: title, target: self, action: action)
        check.state = isOn ? .on : .off
        check.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        check.frame = NSRect(x: 0, y: 0, width: controlColW, height: 20)
        block.addSubview(check)

        if let hint, !hint.isEmpty {
            let sub = NSTextField(labelWithString: hint)
            sub.font = NSFont.systemFont(ofSize: 11)
            sub.textColor = .secondaryLabelColor
            sub.frame = NSRect(x: 20, y: 22, width: controlColW - 20, height: 15)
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
        let block = FlippedGroupView(frame: NSRect(x: 0, y: 0, width: controlColW, height: 58))

        let pill = makeStatusPill(text: statusText, healthy: healthy)
        pill.frame.origin = NSPoint(x: 0, y: 2)
        block.addSubview(pill)

        var bx: CGFloat = pill.frame.maxX + 10
        for (title, act) in buttons {
            let btn = makeButton(title, action: act)
            btn.sizeToFit()
            let bw = max(btn.frame.width + 12, 82)
            btn.frame = NSRect(x: bx, y: 0, width: bw, height: 24)
            block.addSubview(btn)
            bx += bw + 8
        }

        let desc = NSTextField(wrappingLabelWithString: hint)
        desc.font = NSFont.systemFont(ofSize: 11)
        desc.textColor = .secondaryLabelColor
        desc.frame = NSRect(x: 0, y: 30, width: controlColW, height: 28)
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
            ? NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            : NSFont.systemFont(ofSize: 12.5, weight: .regular)
        val.textColor = .secondaryLabelColor
        val.lineBreakMode = .byTruncatingTail
        val.frame = NSRect(x: 0, y: 0, width: controlColW, height: 17)
        return addTwoColumnRow(label: label, control: val, to: canvas, y: y)
    }

    private func addSectionDivider(to canvas: NSView, y: CGFloat) -> CGFloat {
        let div = SettingsHairline(frame: NSRect(x: horizontalPad, y: y, width: windowWidth - horizontalPad * 2, height: 0.5))
        canvas.addSubview(div)
        return y + 1
    }

    private func makeStatusPill(text: String, healthy: Bool) -> NSView {
        let width: CGFloat = text.count >= 4 ? 64 : 52
        let pill = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 20))
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 10
        let color = healthy ? NicheSettingsTheme.healthyGreen : NicheSettingsTheme.warningAmber
        pill.layer?.backgroundColor = color.withAlphaComponent(0.14).cgColor

        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        lbl.textColor = color
        lbl.alignment = .center
        lbl.frame = NSRect(x: 0, y: 3, width: width, height: 14)
        pill.addSubview(lbl)
        return pill
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.bezelStyle = .rounded
        btn.controlSize = .small
        btn.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        return btn
    }

    private func glassNoteText(for theme: GlassThemeStyle) -> String {
        theme == .auto
            ? "\(SystemGlassEnvironment.localizedSummary()) · 自动随系统强度联动"
            : "已固定「\(theme.displayName)」· \(SystemGlassEnvironment.localizedSummary())"
    }

    // MARK: - Actions

    private func selectTriggerStyle(_ style: TriggerIconStyle) {
        var s = store.settings
        s.triggerIconStyle = style
        store.settings = s
        engine.hider.currentStyle = style
        menuBarPreview?.triggerStyle = style
        for tile in triggerTiles {
            tile.isSelected = (tile.style == style)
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
            engine.captureMissingVisibleGlyphsAsync()
        }
        onSettingsChanged?()
    }

    @objc private func toggleShowNames(_ sender: NSButton) {
        var s = store.settings
        s.showAppNames = sender.state == .on
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func gridColsChanged(_ sender: NSSegmentedControl) {
        var s = store.settings
        s.gridColumns = sender.selectedSegment + 3
        store.settings = s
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
        onSettingsChanged?()
    }

    @objc private func addGroupClicked() {
        let alert = NSAlert()
        alert.messageText = "新建壁龛分组"
        alert.informativeText = "分组将在壁龛中以极简细线区隔，支持跨分组拖拽排序。"
        alert.addButton(withTitle: "创建")
        alert.addButton(withTitle: "取消")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 230, height: 24))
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
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 230, height: 24))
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

    @objc private func openInputSettingsClicked() {
        InputSourceBridge.openKeyboardInputSettings()
    }

    @objc private func exportJSONClicked() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "niche-layout.json"
        if panel.runModal() == .OK, let url = panel.url, let data = try? store.exportJSONData() {
            try? data.write(to: url, options: .atomic)
        }
    }

    @objc private func importJSONClicked() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            try? store.importJSONData(data)
            groupTable?.reloadData()
            onSettingsChanged?()
        }
    }

    @objc private func resetClicked() {
        store.resetToDefault()
        groupTable?.reloadData()
        onSettingsChanged?()
    }

    @objc private func openAXSettings() {
        AXDiscoveryService.openAccessibilitySettings()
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
        let cell = NSView(frame: NSRect(x: 0, y: 0, width: 380, height: 30))

        let title = NSTextField(labelWithString: g.name)
        title.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        title.textColor = .labelColor
        title.frame = NSRect(x: 10, y: 6, width: 260, height: 18)
        cell.addSubview(title)

        let badge = NSTextField(labelWithString: "\(g.itemKeys.count) 项")
        badge.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        badge.textColor = .secondaryLabelColor
        badge.alignment = .right
        badge.frame = NSRect(x: 300, y: 7, width: 64, height: 16)
        cell.addSubview(badge)
        return cell
    }
}
