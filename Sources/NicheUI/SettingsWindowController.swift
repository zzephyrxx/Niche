import AppKit
import NicheCore
import NicheMenuBarEngine
import QuartzCore
import UniformTypeIdentifiers

private enum SettingsPaneID: String, CaseIterable {
    case general
    case appearance
    case organize
    case ignore
    case permissions
    case about

    var toolbarID: NSToolbarItem.Identifier {
        NSToolbarItem.Identifier("dev.niche.settings.\(rawValue)")
    }

    var title: String {
        switch self {
        case .general: return L10n.t("常规", "General")
        case .appearance: return L10n.t("外观", "Appearance")
        case .organize: return L10n.t("整理", "Organize")
        case .ignore: return L10n.t("忽略", "Ignore")
        case .permissions: return L10n.t("权限", "Permissions")
        case .about: return L10n.t("关于", "About")
        }
    }

    var symbolName: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintbrush"
        case .organize: return "square.stack"
        case .ignore: return "nosign"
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

    static var solidPresets: [(name: String, hex: String)] {
        [
            (L10n.t("海蓝", "Ocean Blue"), "#3B82F6"),
            (L10n.t("靛紫", "Indigo"), "#6366F1"),
            (L10n.t("翡翠", "Emerald"), "#10B981"),
            (L10n.t("琥珀", "Amber"), "#F59E0B"),
            (L10n.t("珊瑚", "Coral"), "#F43F5E"),
            (L10n.t("青碧", "Cyan"), "#06B6D4"),
            (L10n.t("石墨", "Slate"), "#334155")
        ]
    }

    static var gradientPresets: [(name: String, startHex: String, endHex: String)] {
        [
            (L10n.t("极光", "Aurora"), "#3B82F6", "#8B5CF6"),
            (L10n.t("落日", "Sunset"), "#F97316", "#EC4899"),
            (L10n.t("翡翠", "Emerald"), "#06B6D4", "#10B981"),
            (L10n.t("紫霞", "Violet"), "#6366F1", "#EC4899"),
            (L10n.t("晨金", "Solar"), "#F59E0B", "#EF4444")
        ]
    }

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
    static let dangerRed = NSColor(srgbRed: 0.86, green: 0.18, blue: 0.20, alpha: 1.0)
    static let leadingIconSlotWidth: CGFloat = 22
    static let leadingIconGap: CGFloat = 8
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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        CATransaction.commit()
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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NicheSettingsChrome.rowDivider.cgColor
        }
        CATransaction.commit()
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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NicheSettingsChrome.cardBackground.cgColor
            self.layer?.borderColor = NicheSettingsChrome.cardBorder.cgColor
        }
        CATransaction.commit()
    }
}

/// Scheme A ("Tree Branch"): dependent child row with subtle wash and a crisp 1.25pt rounded
/// L-branch connector dropping from the top (below the parent row's icon axis) to the indented child title.
@MainActor
private final class ChildRowBackgroundView: NSView {
    override var isFlipped: Bool { true }
    private let parentHasIcon: Bool
    private let isCustomBlock: Bool

    init(frame frameRect: NSRect, parentHasIcon: Bool, isCustomBlock: Bool = false) {
        self.parentHasIcon = parentHasIcon
        self.isCustomBlock = isCustomBlock
        super.init(frame: frameRect)
        wantsLayer = true
        applyBackgroundColor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let padX = NicheSettingsChrome.rowHorizontalPadding
        let stemX: CGFloat = parentHasIcon
            ? (padX + NicheSettingsChrome.leadingIconSlotWidth / 2)
            : (padX + 5)
        let elbowEndX: CGFloat = parentHasIcon
            ? (padX + NicheSettingsChrome.leadingIconSlotWidth + NicheSettingsChrome.leadingIconGap + 6)
            : (padX + 16)
        let midY: CGFloat = isCustomBlock ? min(bounds.height / 2, 24) : (bounds.height / 2)
        let radius: CGFloat = 5

        let path = NSBezierPath()
        // In flipped NSView coordinates, y = 0 is the TOP edge (directly beneath the parent icon).
        path.move(to: NSPoint(x: stemX, y: 0))
        path.line(to: NSPoint(x: stemX, y: max(0, midY - radius)))
        path.curve(
            to: NSPoint(x: stemX + radius, y: midY),
            controlPoint1: NSPoint(x: stemX, y: midY),
            controlPoint2: NSPoint(x: stemX, y: midY)
        )
        path.line(to: NSPoint(x: elbowEndX, y: midY))
        path.lineWidth = 1.25
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NicheSettingsChrome.childGuideBar.setStroke()
        path.stroke()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyBackgroundColor()
        needsDisplay = true
    }

    private func applyBackgroundColor() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NicheSettingsChrome.childRowTint.cgColor
        }
        CATransaction.commit()
    }
}

/// Restrained destructive red trash icon button (hover highlight + tooltip + accessibility label).
@MainActor
private final class DestructiveTrashButton: NSButton {
    private var trackingRef: NSTrackingArea?
    private var isHovered = false

    init(tooltip: String, target: AnyObject?, action: Selector?, size: CGFloat = 28) {
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        isBordered = false
        title = ""
        self.target = target
        self.action = action
        self.toolTip = tooltip
        setAccessibilityLabel(tooltip)
        wantsLayer = true
        layer?.cornerRadius = 6.5
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.6
        imagePosition = .imageOnly
        imageScaling = .scaleProportionallyDown
        applyStyle()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override var isEnabled: Bool {
        didSet {
            if !isEnabled { isHovered = false }
            applyStyle()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingRef { removeTrackingArea(trackingRef) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard isEnabled else { return }
        isHovered = true
        applyStyle()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        applyStyle()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyStyle()
    }

    private func applyStyle() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let baseRed = isDark
                ? NSColor(srgbRed: 1.0, green: 0.38, blue: 0.38, alpha: 1.0)
                : NicheSettingsChrome.dangerRed
            let tint = isEnabled ? baseRed : NSColor.tertiaryLabelColor
            let cfg = NSImage.SymbolConfiguration(pointSize: 12.5, weight: .medium)
                .applying(.init(paletteColors: [tint]))
            self.image = NSImage(systemSymbolName: "trash", accessibilityDescription: self.toolTip)?
                .withSymbolConfiguration(cfg)

            if !isEnabled {
                self.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.03).cgColor
                self.layer?.borderColor = NicheSettingsChrome.cardBorder.cgColor
            } else {
                let bgAlpha: CGFloat = isHovered ? (isDark ? 0.24 : 0.16) : (isDark ? 0.14 : 0.085)
                let borderAlpha: CGFloat = isHovered ? 0.45 : 0.28
                self.layer?.backgroundColor = baseRed.withAlphaComponent(bgAlpha).cgColor
                self.layer?.borderColor = baseRed.withAlphaComponent(borderAlpha).cgColor
            }
        }
        CATransaction.commit()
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
    var showLiveActivityPreview: Bool {
        didSet { needsDisplay = true }
    }
    var hideLiveActivity: Bool {
        didSet { needsDisplay = true }
    }
    var hideFallbackIcon: Bool {
        didSet { needsDisplay = true }
    }
    var liveActivityCount: Int {
        didSet { needsDisplay = true }
    }
    var showUnreadDot: Bool {
        didSet { needsDisplay = true }
    }

    init(
        logoConfig: LogoAppearanceConfig,
        showLiveActivityPreview: Bool,
        hideLiveActivity: Bool,
        hideFallbackIcon: Bool,
        liveActivityCount: Int,
        showUnreadDot: Bool,
        frame: NSRect
    ) {
        self.logoConfig = logoConfig
        self.showLiveActivityPreview = showLiveActivityPreview
        self.hideLiveActivity = hideLiveActivity
        self.hideFallbackIcon = hideFallbackIcon
        self.liveActivityCount = liveActivityCount
        self.showUnreadDot = showUnreadDot
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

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

        // Clean borderless Niche icon directly on the menu bar (matches real macOS appearance)
        let logoSide: CGFloat = 17
        let logoRect = NSRect(x: rx - 4, y: barRect.midY - logoSide / 2, width: logoSide, height: logoSide)
        let logoImg = NicheLogoRenderer.shared.image(
            config: logoConfig,
            pointSize: NSSize(width: logoSide, height: logoSide),
            forMenuBar: true,
            forceTintColor: logoConfig.colorMode == .monochrome ? barInk : nil
        )
        logoImg.draw(in: logoRect)

        if showUnreadDot {
            let dotSide: CGFloat = 5.0
            let dotRect = NSRect(x: logoRect.maxX - dotSide + 1.0, y: logoRect.minY - 0.5, width: dotSide, height: dotSide)
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
        }

        // Live macOS 27 Protection Override Live Activity indicator preview (sits left of Niche icon)
        if showLiveActivityPreview {
            if !hideLiveActivity {
                let laW: CGFloat = 43.5
                let laH: CGFloat = 21
                let laRect = NSRect(x: logoRect.minX - laW - 12, y: barRect.midY - laH / 2, width: laW, height: laH)
                let laPath = NSBezierPath(roundedRect: laRect, xRadius: laH / 2, yRadius: laH / 2)
                let laFill = isDark
                    ? NSColor(srgbRed: 0.04, green: 0.11, blue: 0.19, alpha: 0.96)
                    : NSColor(srgbRed: 0.06, green: 0.15, blue: 0.24, alpha: 0.90)
                laFill.setFill()
                laPath.fill()
                NSColor.white.withAlphaComponent(isDark ? 0.14 : 0.18).setStroke()
                laPath.lineWidth = 0.5
                laPath.stroke()

                let glyphBoxH: CGFloat = 14
                let glyphBoxW: CGFloat = 15
                let glyphRect = NSRect(x: laRect.minX + 6.5, y: laRect.midY - glyphBoxH / 2, width: glyphBoxW, height: glyphBoxH)
                drawProtectionOverrideGlyph(
                    in: glyphRect,
                    color: NSColor(srgbRed: 0.08, green: 0.52, blue: 1.0, alpha: 1.0)
                )

                let countText = "\(max(1, liveActivityCount))"
                let countAttrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                    .foregroundColor: NSColor.white.withAlphaComponent(0.96)
                ]
                let cSize = (countText as NSString).size(withAttributes: countAttrs)
                let cX = laRect.maxX - 8.5 - cSize.width
                let cY = laRect.midY - cSize.height / 2 + 0.5
                (countText as NSString).draw(at: NSPoint(x: cX, y: cY), withAttributes: countAttrs)
            } else if !hideFallbackIcon {
                // Visual preview of macOS 27's leftover monochrome icon when only Live Activity pill is hidden
                let fallbackSide: CGFloat = 16
                let fallbackRect = NSRect(
                    x: logoRect.minX - fallbackSide - 12,
                    y: barRect.midY - fallbackSide / 2,
                    width: fallbackSide,
                    height: fallbackSide
                )
                drawProtectionOverrideGlyph(
                    in: fallbackRect,
                    color: barInk.withAlphaComponent(0.84)
                )
            }
        }
    }

    /// Loads Apple's exact real `autonomous-control` vector glyph directly from `AXVisualSupportAgent.app`
    /// and trims its asymmetric vertical padding at 4× Retina so it centers cleanly at any preview size.
    private static let nativeProtectionOverrideGlyph: NSImage? = {
        let agentPath = "/System/Library/PrivateFrameworks/UniversalAccess.framework/Versions/A/Resources/AXVisualSupportAgent.app"
        guard let raw = Bundle(path: agentPath)?.image(forResource: "autonomous-control"),
              raw.size.width > 0, raw.size.height > 0 else {
            return NSImage(systemSymbolName: "square.3.layers.3d", accessibilityDescription: nil)
        }
        var proposed = NSRect(origin: .zero, size: NSSize(width: raw.size.width * 4, height: raw.size.height * 4))
        guard let cg = raw.cgImage(forProposedRect: &proposed, context: nil, hints: nil) else {
            raw.isTemplate = true
            return raw
        }
        let w = cg.width
        let h = cg.height
        guard w > 0, h > 0,
              let ctx = CGContext(
                  data: nil,
                  width: w,
                  height: h,
                  bitsPerComponent: 8,
                  bytesPerRow: w * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let ptr = ctx.data else {
            raw.isTemplate = true
            return raw
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pixels = ptr.assumingMemoryBound(to: UInt8.self)
        var minX = w
        var maxX = -1
        var minY = h
        var maxY = -1
        for y in 0..<h {
            let row = y * w * 4
            for x in 0..<w where pixels[row + x * 4 + 3] > 8 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY,
              let cropped = cg.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)) else {
            raw.isTemplate = true
            return raw
        }
        let scale = CGFloat(w) / raw.size.width
        let out = NSImage(
            cgImage: cropped,
            size: NSSize(width: CGFloat(cropped.width) / scale, height: CGFloat(cropped.height) / scale)
        )
        out.isTemplate = true
        return out
    }()

    /// Draws macOS 27's authentic `autonomous-control` glyph aspect-fitted and tinted cleanly inside `rect`.
    private func drawProtectionOverrideGlyph(in rect: NSRect, color: NSColor) {
        guard let glyph = Self.nativeProtectionOverrideGlyph,
              glyph.size.width > 0, glyph.size.height > 0 else {
            return
        }
        let aspect = glyph.size.width / glyph.size.height
        let fitW: CGFloat
        let fitH: CGFloat
        if rect.width / rect.height >= aspect {
            fitH = rect.height
            fitW = fitH * aspect
        } else {
            fitW = rect.width
            fitH = fitW / aspect
        }
        let target = NSRect(
            x: rect.midX - fitW / 2,
            y: rect.midY - fitH / 2,
            width: fitW,
            height: fitH
        )
        drawTinted(glyph, tint: color, in: target)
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

// MARK: - Live Preview 2: Integrated Alcove Stage Showing Real System Assets & All Modules

@MainActor
private struct AlcovePreviewSnapshot {
    struct AppAsset {
        let name: String
        let icon: NSImage
        let badge: String?
    }
    struct InputAsset {
        let name: String
        let shortBadge: String
        let isSelected: Bool
        let icon: NSImage?
    }

    let tuckedItems: [AppAsset]
    let mainBarItems: [AppAsset]
    let inputSources: [InputAsset]
}

@MainActor
private final class AlcoveStagePreviewView: NSView {
    private var settings: NicheSettings
    private var snapshot: AlcovePreviewSnapshot

    init(
        settings: NicheSettings,
        snapshot: AlcovePreviewSnapshot,
        frame: NSRect
    ) {
        self.settings = settings
        self.snapshot = snapshot
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func update(from newSettings: NicheSettings, snapshot newSnapshot: AlcovePreviewSnapshot? = nil) {
        settings = newSettings
        if let newSnapshot {
            snapshot = newSnapshot
        }
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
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
        let orbRect = NSRect(x: b.midX - 85, y: 12, width: 185, height: 165)
        if let orb = NSGradient(
            starting: NSColor.white.withAlphaComponent(isDark ? 0.14 : 0.34),
            ending: NSColor.white.withAlphaComponent(0.0)
        ) {
            orb.draw(in: NSBezierPath(ovalIn: orbRect), relativeCenterPosition: .zero)
        }

        // Top mini macOS menu bar
        let barH: CGFloat = 22
        (isDark ? NSColor.black.withAlphaComponent(0.38) : NSColor.black.withAlphaComponent(0.22)).setFill()
        NSRect(x: 0, y: b.height - barH, width: b.width, height: barH).fill()

        let trigBadge = NSRect(x: b.midX - 12, y: b.height - 19, width: 24, height: 16)
        NSColor.white.withAlphaComponent(0.22).setFill()
        NSBezierPath(roundedRect: trigBadge, xRadius: 4.5, yRadius: 4.5).fill()
        let barLogo = NicheLogoRenderer.shared.image(
            config: settings.logoConfig,
            pointSize: NSSize(width: 12, height: 12),
            forMenuBar: true,
            forceTintColor: settings.logoColorMode == .monochrome ? .white : nil
        )
        barLogo.draw(in: NSRect(x: trigBadge.midX - 6, y: trigBadge.midY - 6, width: 12, height: 12))

        // Miniature floating panel geometry with protruding upward triangle pointing to `b.midX`
        let tuckedSamples = snapshot.tuckedItems
        let mainBarSamples = snapshot.mainBarItems
        let imeSamples = Array(snapshot.inputSources.prefix(4))
        let showIME = settings.showInputSourceModule && !imeSamples.isEmpty
        let showMainBar = settings.showMainBarDrawerInAlcove && !mainBarSamples.isEmpty

        let previewItemCount = max(tuckedSamples.count, 5)
        let previewCols: Int
        let previewRows: Int
        let allowTwoRows = !(showIME && showMainBar)
        switch settings.gridColumnMode {
        case .fixed3: previewCols = 3; previewRows = allowTwoRows ? 2 : 1
        case .fixed4: previewCols = 4; previewRows = allowTwoRows ? 2 : 1
        case .fixed5: previewCols = 5; previewRows = allowTwoRows ? 2 : 1
        case .singleRow: previewCols = min(max(previewItemCount, 5), 7); previewRows = 1
        case .custom:
            previewCols = min(max(settings.gridColumns, 2), 7)
            previewRows = (previewCols >= 6 || !allowTwoRows) ? 1 : 2
        }

        let baseStep: CGFloat = {
            switch settings.iconSpacing {
            case .tight: return 24
            case .compact: return 28
            case .standard: return 33
            }
        }()
        let cellStep: CGFloat = previewCols >= 6 ? min(baseStep, 27) : baseStep
        let rowStep: CGFloat = {
            switch settings.iconSpacing {
            case .tight: return 23
            case .compact: return 25
            case .standard: return 28
            }
        }()

        let headerH: CGFloat = 24
        let tuckedListRows = (showIME && showMainBar) ? 2 : (showIME || showMainBar ? 3 : 4)
        let tuckedContentH: CGFloat = settings.showAppNames
            ? CGFloat(min(tuckedListRows, max(1, tuckedSamples.count))) * 18 + 4
            : (CGFloat(previewRows) * rowStep + 4)
        let imeSectionH: CGFloat = showIME ? 34 : 0
        let mainBarSectionH: CGFloat = showMainBar ? (settings.showAppNames ? 36 : 42) : 0
        let footerPad: CGFloat = 8

        let desiredPanelH = headerH + tuckedContentH + imeSectionH + mainBarSectionH + footerPad
        let miniArrowH: CGFloat = 7.5
        let miniArrowW: CGFloat = 17
        let maxAvailPanelH = b.height - barH - miniArrowH - 12
        let panelH = min(desiredPanelH, maxAvailPanelH)
        let minWidthForModules: CGFloat = (showIME || showMainBar) ? 156 : 124
        let panelW: CGFloat = settings.showAppNames
            ? 216
            : min(b.width - 40, max(minWidthForModules, CGFloat(previewCols) * cellStep + 28))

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

        let fillGradientColors: [NSColor]
        let innerHiColor: NSColor?
        let rimColor: NSColor
        let textInk: NSColor
        switch settings.glassTheme {
        case .auto:
            if SystemGlassEnvironment.reduceTransparency {
                let solid = isDark
                    ? NSColor(srgbRed: 0.105, green: 0.11, blue: 0.125, alpha: 0.985)
                    : NSColor(srgbRed: 0.958, green: 0.962, blue: 0.974, alpha: 0.985)
                fillGradientColors = [solid]
                innerHiColor = nil
                rimColor = isDark ? NSColor.white.withAlphaComponent(0.16) : NSColor.black.withAlphaComponent(0.13)
            } else {
                let sysTint = min(max(SystemGlassEnvironment.currentSystemTintAmount() ?? 0.5, 0.0), 1.0)
                if sysTint < 0.25 {
                    fillGradientColors = isDark
                        ? [NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 0.44), NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.50)]
                        : [NSColor(srgbRed: 0.92, green: 0.935, blue: 0.96, alpha: 0.42), NSColor(srgbRed: 0.93, green: 0.94, blue: 0.965, alpha: 0.48)]
                    innerHiColor = NSColor.white.withAlphaComponent(isDark ? 0.30 : 0.85)
                    rimColor = isDark ? NSColor.white.withAlphaComponent(0.28) : NSColor.white.withAlphaComponent(0.68)
                } else if sysTint < 0.70 {
                    fillGradientColors = isDark
                        ? [NSColor(srgbRed: 0.10, green: 0.105, blue: 0.12, alpha: 0.68), NSColor(srgbRed: 0.095, green: 0.10, blue: 0.115, alpha: 0.72)]
                        : [NSColor(srgbRed: 0.94, green: 0.948, blue: 0.965, alpha: 0.68), NSColor(srgbRed: 0.94, green: 0.948, blue: 0.965, alpha: 0.72)]
                    innerHiColor = NSColor.white.withAlphaComponent(isDark ? 0.20 : 0.65)
                    rimColor = isDark ? NSColor.white.withAlphaComponent(0.20) : NSColor.black.withAlphaComponent(0.13)
                } else {
                    fillGradientColors = isDark
                        ? [NSColor(srgbRed: 0.10, green: 0.102, blue: 0.112, alpha: 0.88), NSColor(srgbRed: 0.095, green: 0.098, blue: 0.108, alpha: 0.90)]
                        : [NSColor(srgbRed: 0.95, green: 0.955, blue: 0.968, alpha: 0.88), NSColor(srgbRed: 0.95, green: 0.955, blue: 0.968, alpha: 0.90)]
                    innerHiColor = NSColor.white.withAlphaComponent(isDark ? 0.15 : 0.45)
                    rimColor = isDark ? NSColor.white.withAlphaComponent(0.17) : NSColor.black.withAlphaComponent(0.12)
                }
            }
            textInk = isDark
                ? NSColor.white.withAlphaComponent(0.95)
                : NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.94)

        case .clear:
            // 纸感 (Warm Parchment Light / Walnut Charcoal Dark)
            fillGradientColors = isDark
                ? [
                    NSColor(srgbRed: 0.135, green: 0.122, blue: 0.108, alpha: 0.90),
                    NSColor(srgbRed: 0.100, green: 0.090, blue: 0.080, alpha: 0.93)
                ]
                : [
                    NSColor(srgbRed: 0.968, green: 0.952, blue: 0.922, alpha: 0.90),
                    NSColor(srgbRed: 0.945, green: 0.928, blue: 0.892, alpha: 0.93)
                ]
            innerHiColor = isDark
                ? NSColor(srgbRed: 0.92, green: 0.84, blue: 0.72, alpha: 0.20)
                : NSColor.white.withAlphaComponent(0.80)
            rimColor = isDark
                ? NSColor(srgbRed: 0.88, green: 0.78, blue: 0.64, alpha: 0.22)
                : NSColor(srgbRed: 0.45, green: 0.38, blue: 0.28, alpha: 0.20)
            textInk = isDark
                ? NSColor(srgbRed: 0.96, green: 0.94, blue: 0.90, alpha: 0.95)
                : NSColor(srgbRed: 0.14, green: 0.12, blue: 0.10, alpha: 0.95)

        case .glass:
            // 玻璃 (System 0% airy translucent glass tier)
            fillGradientColors = isDark
                ? [NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 0.44), NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 0.50)]
                : [NSColor(srgbRed: 0.92, green: 0.935, blue: 0.96, alpha: 0.42), NSColor(srgbRed: 0.93, green: 0.94, blue: 0.965, alpha: 0.48)]
            innerHiColor = NSColor.white.withAlphaComponent(isDark ? 0.30 : 0.85)
            rimColor = isDark ? NSColor.white.withAlphaComponent(0.28) : NSColor.white.withAlphaComponent(0.68)
            textInk = isDark
                ? NSColor.white.withAlphaComponent(0.95)
                : NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.94)

        case .tinted:
            // 纯色 (Crisp Solid)
            let solid = isDark
                ? NSColor(srgbRed: 0.105, green: 0.11, blue: 0.125, alpha: 0.985)
                : NSColor(srgbRed: 0.958, green: 0.962, blue: 0.974, alpha: 0.985)
            fillGradientColors = [solid]
            innerHiColor = nil
            rimColor = isDark ? NSColor.white.withAlphaComponent(0.16) : NSColor.black.withAlphaComponent(0.12)
            textInk = isDark
                ? NSColor.white.withAlphaComponent(0.95)
                : NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.94)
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

        // 2. Unified panel + protruding arrow body fill + subtle top bevel highlight
        ctx.saveGState()
        ctx.addPath(cgSilhouette)
        ctx.clip()
        let fullSilhouetteRect = NSRect(x: panelRect.minX, y: panelRect.minY, width: panelRect.width, height: panelRect.height + miniArrowH)
        if fillGradientColors.count >= 2, let grad = NSGradient(colors: fillGradientColors) {
            grad.draw(in: fullSilhouetteRect, angle: -90)
        } else if let solid = fillGradientColors.first {
            solid.setFill()
            fullSilhouetteRect.fill()
        }

        if let hi = innerHiColor {
            ctx.saveGState()
            ctx.translateBy(x: 0, y: -0.8)
            ctx.addPath(cgSilhouette)
            ctx.setStrokeColor(hi.cgColor)
            ctx.setLineWidth(1.0)
            ctx.strokePath()
            ctx.restoreGState()
        }
        ctx.restoreGState()

        // 3. Continuous hairline stroke tracing body + protruding triangle
        if settings.panelBorderEnabled {
            ctx.saveGState()
            ctx.addPath(cgSilhouette)
            ctx.setStrokeColor(rimColor.cgColor)
            ctx.setLineWidth(0.75)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 4. Mini header + tucked icons + optional Input Method Strip + optional Bottom Menu Bar Section
        let dividerColor = isDark ? NSColor.white.withAlphaComponent(0.11) : NSColor.black.withAlphaComponent(0.09)
        let subtleWellColor = isDark ? NSColor.white.withAlphaComponent(0.08) : NSColor.black.withAlphaComponent(0.055)
        let secInk = textInk.withAlphaComponent(0.62)
        let padX: CGFloat = 11
        let innerW = panelRect.width - padX * 2

        let headerLogo = NicheLogoRenderer.shared.image(
            config: settings.logoConfig,
            pointSize: NSSize(width: 11, height: 11),
            forMenuBar: false,
            forceTintColor: settings.logoColorMode == .monochrome ? textInk : nil
        )
        headerLogo.draw(in: NSRect(x: panelRect.minX + padX, y: panelRect.maxY - 18, width: 11, height: 11))

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: textInk
        ]
        ("Niche" as NSString).draw(at: NSPoint(x: panelRect.minX + padX + 15, y: panelRect.maxY - 18.5), withAttributes: titleAttrs)

        NicheSettingsChrome.healthyGreen.setFill()
        NSBezierPath(ovalIn: NSRect(x: panelRect.minX + padX + 47, y: panelRect.maxY - 14.5, width: 4, height: 4)).fill()

        var cursorY = panelRect.maxY - headerH

        // 4a. Tucked apps section (real user system icons)
        if settings.showAppNames {
            let rowCount = min(tuckedListRows, tuckedSamples.count)
            let rowAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9.2, weight: .regular),
                .foregroundColor: textInk.withAlphaComponent(0.92)
            ]
            for i in 0..<rowCount {
                cursorY -= 17
                let sample = tuckedSamples[i]
                drawIcon(sample.icon, in: NSRect(x: panelRect.minX + padX, y: cursorY + 1, width: 13.5, height: 13.5), ink: textInk)
                let clipped = truncatedString(sample.name, font: NSFont.systemFont(ofSize: 9.2), maxWidth: innerW - 22)
                (clipped as NSString).draw(at: NSPoint(x: panelRect.minX + padX + 18, y: cursorY + 2.5), withAttributes: rowAttrs)
                if settings.showDockBadges, let badge = sample.badge, !badge.isEmpty {
                    drawMiniBadge(badge, atRightOf: NSRect(x: panelRect.minX + padX, y: cursorY + 2.5, width: innerW, height: 10.5))
                }
                cursorY -= 1
            }
            cursorY -= 3
        } else {
            let maxCount = min(tuckedSamples.count, previewCols * previewRows)
            let totalGridW = CGFloat(previewCols) * cellStep
            let startX = panelRect.minX + (panelRect.width - totalGridW) / 2
            let iconSide: CGFloat = previewCols >= 6 ? 18 : 20
            for i in 0..<maxCount {
                let row = i / previewCols
                let col = i % previewCols
                let rowBottomY = cursorY - CGFloat(row + 1) * rowStep
                let ix = startX + CGFloat(col) * cellStep + (cellStep - iconSide) / 2
                let iy = rowBottomY + (rowStep - iconSide) / 2
                let iconRect = NSRect(x: ix, y: iy, width: iconSide, height: iconSide)
                drawIcon(tuckedSamples[i].icon, in: iconRect, ink: textInk)
                if settings.showDockBadges, let badge = tuckedSamples[i].badge, !badge.isEmpty {
                    drawMiniGridBadge(badge, on: iconRect)
                }
            }
            cursorY -= CGFloat(previewRows) * rowStep + 4
        }

        // 4b. Input Method Strip (follows `showInputSourceModule` & `inputSourceIconOnly`, using REAL native IME icons!)
        if showIME && cursorY - 30 >= panelRect.minY + 4 {
            dividerColor.setFill()
            NSRect(x: panelRect.minX + padX, y: cursorY, width: innerW, height: 0.5).fill()
            cursorY -= 11

            let imeHeaderAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 7.5, weight: .medium),
                .foregroundColor: secInk
            ]
            (L10n.t("系统项 · 输入法", "System · Input Method") as NSString)
                .draw(at: NSPoint(x: panelRect.minX + padX, y: cursorY), withAttributes: imeHeaderAttrs)
            cursorY -= 20

            let pillH: CGFloat = 17
            let pillGap: CGFloat = 4
            let count = imeSamples.count
            let pillW = floor((innerW - CGFloat(max(count - 1, 0)) * pillGap) / CGFloat(max(count, 1)))
            let labelFont = NSFont.systemFont(ofSize: 7.8, weight: .medium)
            for (idx, src) in imeSamples.enumerated() {
                let px = panelRect.minX + padX + CGFloat(idx) * (pillW + pillGap)
                let pRect = NSRect(x: px, y: cursorY, width: pillW, height: pillH)
                let pillPath = NSBezierPath(roundedRect: pRect, xRadius: 5, yRadius: 5)
                (src.isSelected ? NSColor.controlAccentColor : subtleWellColor).setFill()
                pillPath.fill()

                let pillInk: NSColor = src.isSelected ? .white : textInk
                let isWideGlyph: Bool = {
                    guard let icon = src.icon, icon.size.height > 0 else { return false }
                    return (icon.size.width / icon.size.height) > 1.15
                }()
                let iconW: CGFloat = isWideGlyph ? 13 : 12
                let iconH: CGFloat = isWideGlyph ? 9.5 : 12

                if settings.inputSourceIconOnly {
                    if let icon = src.icon {
                        let r = NSRect(x: pRect.midX - iconW / 2, y: pRect.midY - iconH / 2, width: iconW, height: iconH)
                        drawNativePreviewIcon(icon, in: r, tint: pillInk)
                    } else {
                        let attrs: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: pillInk]
                        let sz = (src.shortBadge as NSString).size(withAttributes: attrs)
                        (src.shortBadge as NSString).draw(at: NSPoint(x: pRect.midX - sz.width / 2, y: pRect.midY - sz.height / 2), withAttributes: attrs)
                    }
                } else {
                    let hasIcon = src.icon != nil
                    let textAvail = max(0, pillW - 6 - (hasIcon ? (iconW + 2.5) : 0))
                    let fitted = textAvail >= 11 ? truncatedString(src.name, font: labelFont, maxWidth: textAvail) : nil
                    let attrs: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: pillInk]
                    if let fitted, !fitted.isEmpty {
                        let textW = min(textAvail, ceil((fitted as NSString).size(withAttributes: attrs).width))
                        let textH = ceil((fitted as NSString).size(withAttributes: attrs).height)
                        let groupW = (hasIcon ? (iconW + 2.5) : 0) + textW
                        let gx = pRect.midX - groupW / 2
                        if let icon = src.icon {
                            drawNativePreviewIcon(icon, in: NSRect(x: gx, y: pRect.midY - iconH / 2, width: iconW, height: iconH), tint: pillInk)
                        }
                        let tx = hasIcon ? (gx + iconW + 2.5) : gx
                        (fitted as NSString).draw(at: NSPoint(x: tx, y: pRect.midY - textH / 2 + 0.5), withAttributes: attrs)
                    } else if let icon = src.icon {
                        let r = NSRect(x: pRect.midX - iconW / 2, y: pRect.midY - iconH / 2, width: iconW, height: iconH)
                        drawNativePreviewIcon(icon, in: r, tint: pillInk)
                    }
                }
            }
            cursorY -= 4
        }

        // 4c. Bottom "Shown in Menu Bar" Section (follows `showMainBarDrawerInAlcove`, using REAL user visible app icons!)
        if showMainBar && cursorY - 26 >= panelRect.minY + 2 {
            dividerColor.setFill()
            NSRect(x: panelRect.minX + padX, y: cursorY, width: innerW, height: 0.5).fill()
            cursorY -= 11

            let barHeaderAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 7.5, weight: .medium),
                .foregroundColor: secInk
            ]
            (L10n.t("▾ 顶栏显示", "▾ Shown in Menu Bar") as NSString)
                .draw(at: NSPoint(x: panelRect.minX + padX, y: cursorY), withAttributes: barHeaderAttrs)

            if settings.showAppNames {
                cursorY -= 16
                let sample = mainBarSamples[0]
                drawIcon(sample.icon, in: NSRect(x: panelRect.minX + padX, y: cursorY, width: 13, height: 13), ink: textInk)
                let rowAttrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 8.8, weight: .regular),
                    .foregroundColor: textInk.withAlphaComponent(0.86)
                ]
                let clipped = truncatedString(sample.name, font: NSFont.systemFont(ofSize: 8.8), maxWidth: innerW - 20)
                (clipped as NSString).draw(at: NSPoint(x: panelRect.minX + padX + 17, y: cursorY + 1.5), withAttributes: rowAttrs)
            } else {
                let rowCount = min(mainBarSamples.count, previewCols)
                let iconSide: CGFloat = previewCols >= 6 ? 16.5 : 18
                let totalRowW = CGFloat(previewCols) * cellStep
                let startX = panelRect.minX + (panelRect.width - totalRowW) / 2
                cursorY -= (iconSide + 4)
                for i in 0..<rowCount {
                    let ix = startX + CGFloat(i) * cellStep + (cellStep - iconSide) / 2
                    drawIcon(mainBarSamples[i].icon, in: NSRect(x: ix, y: cursorY, width: iconSide, height: iconSide), ink: textInk)
                }
            }
        }
    }

    private func truncatedString(_ text: String, font: NSFont, maxWidth: CGFloat) -> String {
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        if ceil((text as NSString).size(withAttributes: attrs).width) <= maxWidth {
            return text
        }
        let chars = Array(text)
        for len in stride(from: chars.count - 1, through: 1, by: -1) {
            let cand = String(chars[0..<len]) + "…"
            if ceil((cand as NSString).size(withAttributes: attrs).width) <= maxWidth {
                return cand
            }
        }
        return String(text.prefix(1))
    }

    private func drawNativePreviewIcon(_ img: NSImage, in rect: NSRect, tint: NSColor) {
        if img.isTemplate {
            let tinted = NSImage(size: rect.size, flipped: false) { r in
                img.draw(in: r)
                tint.set()
                r.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: rect)
        } else {
            img.draw(in: rect)
        }
    }

    private func drawMiniGridBadge(_ text: String, on iconRect: NSRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 6.5, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let sz = (text as NSString).size(withAttributes: attrs)
        let h: CGFloat = 9
        let w = max(h, ceil(sz.width) + 4)
        let r = NSRect(x: iconRect.maxX - w * 0.65, y: iconRect.maxY - h * 0.72, width: w, height: h)
        NSColor.systemRed.setFill()
        NSBezierPath(roundedRect: r, xRadius: h / 2, yRadius: h / 2).fill()
        (text as NSString).draw(at: NSPoint(x: r.midX - sz.width / 2, y: r.midY - sz.height / 2 + 0.3), withAttributes: attrs)
    }

    private func drawMiniBadge(_ text: String, atRightOf rowRect: NSRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 6.5, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let sz = (text as NSString).size(withAttributes: attrs)
        let h: CGFloat = 9.5
        let w = max(h, ceil(sz.width) + 4.5)
        let r = NSRect(x: rowRect.maxX - w, y: rowRect.midY - h / 2, width: w, height: h)
        NSColor.systemRed.setFill()
        NSBezierPath(roundedRect: r, xRadius: h / 2, yRadius: h / 2).fill()
        (text as NSString).draw(at: NSPoint(x: r.midX - sz.width / 2, y: r.midY - sz.height / 2 + 0.3), withAttributes: attrs)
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
        toolTip = L10n.isChinese ? "\(option.displayName)（\(option.id)）" : "\(option.displayName) (\(option.id))"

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
        toolTip = expanded
            ? L10n.t("收起更多图标", "Collapse Icons")
            : L10n.t("展开其余 \(hiddenCount) 款图标", "Show \(hiddenCount) More Icons")

        let cfg = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        iconView.image = NSImage(
            systemSymbolName: expanded ? "chevron.up" : "ellipsis",
            accessibilityDescription: expanded ? L10n.t("收起", "Collapse") : L10n.t("展开更多", "Show More")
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
    public var onPresentUpdateConfirmation: (() -> Void)?
    public var onPresentChangelog: (() -> Void)?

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
    private weak var panelBorderSwitch: NSSwitch?
    private weak var panelShadowSwitch: NSSwitch?
    private var customGridValueLabel: NSTextField?
    private var hoverDelayLabel: NSTextField?
    private var groupTable: NSTableView?
    private var groupDataSource: GroupTableBridge?
    private weak var pauseHidingSwitch: NSSwitch?
    private var ignoreBridge: IgnoreTransferBridge?
    private var lastPermissionSnapshot: (ax: Bool, fda: Bool, ua: Bool)?
    private var updateRowDetailLabel: NSTextField?
    private var updateDownloadProgressBar: NSProgressIndicator?
    private var updateDownloadByteLabel: NSTextField?
    private var lastRenderedUpdateKind: Int = -1
    private var updaterObserverToken: UUID?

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
        win.title = L10n.t("Niche 设置", "Niche Settings")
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
        self.updaterObserverToken = self.updater.addStateObserver { [weak self] newState in
            self?.handleUpdaterStateChanged(newState)
        }
        selectPane(.general, animated: false)

        // Start focus on the window itself (like FanBar) so AppKit doesn't draw a focus ring on launch
        DispatchQueue.main.async { [weak win] in
            win?.makeFirstResponder(nil)
        }
    }

    /// Switches directly to the About tab without triggering a duplicate network request.
    public func selectAboutPane() {
        selectPane(.about, animated: false)
    }

    /// Switches directly to the About tab and kicks off a user-initiated GitHub Release check.
    public func selectAboutPaneAndCheckUpdates() {
        selectPane(.about, animated: false)
        updater.checkForUpdates(userInitiated: true)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    public func windowWillClose(_ notification: Notification) {
        if let token = updaterObserverToken {
            updater.removeStateObserver(token)
            updaterObserverToken = nil
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        onWindowClosed?()
    }

    public func windowDidBecomeKey(_ notification: Notification) {
        switch activePane {
        case .appearance:
            alcovePreview?.update(from: store.settings, snapshot: makeAlcovePreviewSnapshot())
        case .organize:
            pauseHidingSwitch?.state = engine.isHidingPaused ? .on : .off
            groupTable?.reloadData()
        case .ignore:
            ignoreBridge?.reload()
        case .permissions:
            engine.protectionOverrideHider.invalidateAccessCache()
            let ua = engine.protectionOverrideHider.hasWriteAccess
            let snap = (AXDiscoveryService.isAccessibilityTrusted, engine.nativeHider.hasAccess, ua)
            let changed = lastPermissionSnapshot.map { $0 != snap } ?? true
            if changed {
                selectPane(.permissions, animated: false)
            }
        default:
            break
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

    private func refreshToolbarLabels() {
        guard let items = window?.toolbar?.items else { return }
        for item in items {
            if let pane = SettingsPaneID.allCases.first(where: { $0.toolbarID == item.itemIdentifier }) {
                item.label = pane.title
                item.paletteLabel = pane.title
                item.toolTip = pane.title
            }
        }
    }

    private func selectPane(_ pane: SettingsPaneID, animated: Bool, anchorBottomOnRebuild: Bool = false) {
        let isSamePaneRebuild = (pane == activePane) && (window?.contentView is NSScrollView)
        var savedScrollState: (originY: CGFloat, maxY: CGFloat)?
        if isSamePaneRebuild, let oldScroll = window?.contentView as? NSScrollView {
            let oldDocH = oldScroll.documentView?.frame.height ?? 0
            let oldVisH = oldScroll.contentView.bounds.height
            savedScrollState = (
                originY: oldScroll.contentView.bounds.origin.y,
                maxY: max(0, oldDocH - oldVisH)
            )
        }

        activePane = pane
        refreshToolbarLabels()
        window?.toolbar?.selectedItemIdentifier = pane.toolbarID
        window?.title = "Niche · \(pane.title)"
        if pane != .ignore {
            ignoreBridge = nil
        }

        let docView: NSView
        switch pane {
        case .general: docView = buildGeneralPane()
        case .appearance: docView = buildAppearancePane()
        case .organize: docView = buildOrganizePane()
        case .ignore: docView = buildIgnorePane()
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

        let targetScrollY: CGFloat? = savedScrollState.map { saved in
            let newMaxY = max(0, docView.frame.height - targetContentSize.height)
            if anchorBottomOnRebuild {
                let distFromBottom = max(0, saved.maxY - saved.originY)
                return min(max(0, newMaxY - distFromBottom), newMaxY)
            }
            return min(max(0, saved.originY), newMaxY)
        }

        let applyRestoredScroll: @MainActor @Sendable () -> Void = {
            guard let y = targetScrollY else { return }
            scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
        }

        win.contentView = scroll
        applyRestoredScroll()

        let frameChanged = abs(currentFrame.height - targetFrame.height) > 0.5
            || abs(currentFrame.width - targetFrame.width) > 0.5
            || abs(currentFrame.origin.y - targetFrame.origin.y) > 0.5
        if frameChanged {
            if animated && !store.settings.reduceMotion {
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.18
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    win.animator().setFrame(targetFrame, display: true)
                }, completionHandler: {
                    Task { @MainActor in
                        applyRestoredScroll()
                    }
                })
            } else {
                win.setFrame(targetFrame, display: true)
                applyRestoredScroll()
            }
        }
        win.makeFirstResponder(nil)
    }

    // MARK: - Tab 1: General (FanBar-Style Inset Cards + Full-Bleed Menu Bar Banner)

    private func buildGeneralPane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 600))
        let s = store.settings
        var y = NicheSettingsChrome.topPadding

        // Section 1: Menu Bar (Unified card with full-bleed top menu bar banner)
        y = addSection(
            title: L10n.t("菜单栏", "Menu Bar"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            // Top full-bleed menu bar live preview banner
            let liveActivitySupported = ProtectionOverrideHider.isSupportedOnCurrentOS
            let detectedLACount = liveActivitySupported ? max(1, engine.protectionOverrideHider.liveDetectedClientCount()) : 0
            let banner = MenuBarBannerPreviewView(
                logoConfig: s.logoConfig,
                showLiveActivityPreview: liveActivitySupported,
                hideLiveActivity: s.hideProtectionOverrideLiveActivity,
                hideFallbackIcon: s.hideProtectionOverrideFallbackIcon,
                liveActivityCount: detectedLACount,
                showUnreadDot: s.showDockBadges && s.showTriggerBadgeDot,
                frame: NSRect(x: 0, y: 0, width: cardW, height: 64)
            )
            menuBarPreview = banner
            card.addSubview(banner)
            cy += 64

            // Full-width subtle hairline under banner
            let bannerSep = InsetDividerView(frame: NSRect(x: 0, y: cy, width: cardW, height: 0.5))
            card.addSubview(bannerSep)
            cy += 0.5

            // Row 1: Icon Style (inline compact 3-logo + expand tile)
            let allLogos = NicheLogoRenderer.shared.availableLogos()
            let compactStrip = buildCompactLogoStrip(allLogos: allLogos, settings: s)
            cy = appendStandardRow(
                symbol: "menubar.rectangle",
                title: L10n.t("图标样式", "Icon Style"),
                detail: L10n.t("顶栏 Niche 图标", "Niche icon in menu bar"),
                control: compactStrip,
                into: card,
                cardW: cardW,
                y: cy
            )

            // Dependent Child Row: Expanded full 9-logo grid
            if isLogoPickerExpanded {
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let gridW = childContentWidth(cardW: cardW)
                let gridView = buildExpandedLogoGrid(allLogos: allLogos, settings: s, width: gridW)
                cy = appendCustomChildRow(content: gridView, into: card, cardW: cardW, y: cy)
            }

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            // Row 2: Icon Color
            let colorSeg = makeSegmented(
                labels: [
                    L10n.t("单色", "Mono"),
                    L10n.t("纯色", "Solid"),
                    L10n.t("渐变", "Gradient")
                ],
                selected: LogoColorMode.allCases.firstIndex(of: s.logoColorMode) ?? 0,
                width: L10n.isChinese ? 192 : 212,
                action: #selector(logoColorModeChanged(_:))
            )
            cy = appendStandardRow(
                symbol: "paintpalette",
                title: L10n.t("图标颜色", "Icon Color"),
                detail: s.logoColorMode == .monochrome
                    ? L10n.t("自动跟随系统浅深色", "Adapts to Light & Dark bar")
                    : L10n.t("顶栏以自定义彩色显示", "Custom color in the menu bar"),
                control: colorSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            // Dependent Child Row: Curated Swatches + Color Wells when solid / gradient is chosen
            if s.logoColorMode != .monochrome {
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let paletteW = childContentWidth(cardW: cardW)
                let paletteHost = FlippedView(frame: NSRect(x: 0, y: 0, width: paletteW, height: 32))
                populateLogoColorControls(into: paletteHost, settings: s)
                cy = appendCustomChildRow(content: paletteHost, into: card, cardW: cardW, y: cy)
            }

            // Row 3 (macOS 27.3+): Hide System Protection Override Live Activity Pill + Optional Fallback Icon
            if liveActivitySupported {
                cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
                let hideLASwitch = makeSwitch(
                    isOn: s.hideProtectionOverrideLiveActivity,
                    action: #selector(toggleHideLiveActivity(_:))
                )
                let laDetail: String = {
                    if s.hideProtectionOverrideLiveActivity && !engine.protectionOverrideHider.hasWriteAccess {
                        return L10n.t("请前往「权限」页单文件授权实时活动配置", "Grant single-file access in Settings → Permissions")
                    }
                    return L10n.t("隐藏 macOS 27 蓝色保护覆盖提示（保留正在播放）", "Hides macOS 27's blue indicator (keeps Now Playing)")
                }()
                cy = appendStandardRow(
                    symbol: "eye.slash",
                    title: L10n.t("隐藏实时活动胶囊", "Hide Live Activity Pill"),
                    detail: laDetail,
                    control: hideLASwitch,
                    into: card,
                    cardW: cardW,
                    y: cy
                )

                if s.hideProtectionOverrideLiveActivity {
                    cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                    let hideFallbackSwitch = makeSwitch(
                        isOn: s.hideProtectionOverrideFallbackIcon,
                        action: #selector(toggleHideLiveActivityFallback(_:))
                    )
                    cy = appendChildKeyValueRow(
                        title: L10n.t("同时隐藏实时活动残留图标", "Also Hide Leftover Live Activity Icon"),
                        detail: L10n.t("一并隐藏关闭胶囊后残留的单色图标", "Hides the leftover monochrome status icon"),
                        control: hideFallbackSwitch,
                        into: card,
                        cardW: cardW,
                        y: cy
                    )
                }
            }

            return cy
        } + NicheSettingsChrome.sectionSpacing

        // Section 2: Interaction (Clean NSSwitch rows + dependent hover-delay child row)
        y = addSection(
            title: L10n.t("唤出与交互", "Interaction"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let hoverSwitch = makeSwitch(isOn: s.hoverTriggerEnabled, action: #selector(toggleHover(_:)))
            cy = appendStandardRow(
                symbol: "cursorarrow.motionlines",
                title: L10n.t("悬停展开", "Open on Hover"),
                detail: L10n.t("悬停预览，点击图标可固定常显", "Hover to peek; click to pin open"),
                control: hoverSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            if s.hoverTriggerEnabled {
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let sliderWrap = FlippedView(frame: NSRect(x: 0, y: 0, width: 224, height: 22))
                let slider = NSSlider(
                    value: Double(s.hoverOpenDelayMs),
                    minValue: 200,
                    maxValue: 900,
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
                    title: L10n.t("悬停延迟", "Hover Delay"),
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
                symbol: "arrow.up.and.down",
                title: L10n.t("顶栏轻滑", "Menu Bar Scroll"),
                detail: L10n.t("在顶栏滚动触控板或滚轮唤出", "Scroll on the bar to toggle"),
                control: scrollSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )
            if s.scrollGestureEnabled {
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let dirs = ScrollGestureDirection.allCases
                let dirSeg = makeSegmented(
                    labels: dirs.map(\.displayName),
                    selected: dirs.firstIndex(of: s.scrollGestureDirection) ?? 0,
                    width: 196,
                    action: #selector(scrollDirectionChanged(_:))
                )
                cy = appendChildKeyValueRow(
                    title: L10n.t("滑动方向", "Scroll Direction"),
                    detail: nil,
                    control: dirSeg,
                    into: card,
                    cardW: cardW,
                    y: cy
                )
            }

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let cmdDragSwitch = makeSwitch(isOn: s.cmdDragAutoOpenEnabled, action: #selector(toggleCmdDragAutoOpen(_:)))
            cy = appendStandardRow(
                symbol: "command",
                title: L10n.t("⌘ 拖动自动展开", "⌘-Drag Auto-Open"),
                detail: L10n.t("按住 ⌘ 拖动顶栏图标时自动弹出", "Opens when ⌘-dragging bar icons"),
                control: cmdDragSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let autoCloseSwitch = makeSwitch(isOn: s.autoCloseAfterClick, action: #selector(toggleAutoClose(_:)))
            cy = appendStandardRow(
                symbol: "rectangle.compress.vertical",
                title: L10n.t("点击后自动收起", "Collapse After Click"),
                detail: L10n.t("关闭后保持常开，便于连续操作", "Keep off for multiple clicks"),
                control: autoCloseSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let badgeSwitch = makeSwitch(isOn: s.showDockBadges, action: #selector(toggleShowDockBadges(_:)))
            cy = appendStandardRow(
                symbol: "app.badge",
                title: L10n.t("显示未读红点", "Unread Badges"),
                detail: L10n.t("透出隐藏应用的程序坞未读角标", "Mirrors Dock badges for hidden apps"),
                control: badgeSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            if s.showDockBadges {
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let dotSwitch = makeSwitch(isOn: s.showTriggerBadgeDot, action: #selector(toggleShowTriggerBadgeDot(_:)))
                cy = appendChildKeyValueRow(
                    title: L10n.t("顶栏图标红点", "Menu Bar Dot"),
                    detail: L10n.t("有未读时在 Niche 图标角落提示", "Subtle dot on Niche's icon"),
                    control: dotSwitch,
                    into: card,
                    cardW: cardW,
                    y: cy
                )
            }

            return cy
        } + NicheSettingsChrome.sectionSpacing

        // Section 3: System (Language + Launch at Login + Clean Mode + Minimal Icons)
        y = addSection(
            title: L10n.t("系统", "System"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let langSeg = makeSegmented(
                labels: [
                    L10n.t("跟随系统", "System"),
                    "简体中文",
                    "English"
                ],
                selected: AppLanguage.allCases.firstIndex(of: s.appLanguage) ?? 0,
                width: L10n.isChinese ? 226 : 218,
                action: #selector(languageChanged(_:))
            )
            cy = appendStandardRow(
                symbol: "globe",
                title: L10n.t("界面语言", "Language"),
                detail: L10n.t("切换后即时生效", "Applies immediately"),
                control: langSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let loginSwitch = makeSwitch(isOn: s.launchAtLogin, action: #selector(toggleLaunchAtLogin(_:)))
            cy = appendStandardRow(
                symbol: "power",
                title: L10n.t("开机自启", "Launch at Login"),
                detail: L10n.t("登录 macOS 后自动常驻顶栏", "Start quietly when you log in"),
                control: loginSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let compactSwitch = makeSwitch(isOn: s.compactSettingsUI, action: #selector(toggleCompactSettingsUI(_:)))
            cy = appendStandardRow(
                symbol: "sparkles",
                title: L10n.t("清爽界面", "Clean Mode"),
                detail: L10n.t("隐藏设置项下方的辅助说明", "Hides helper descriptions"),
                control: compactSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let minimalIconsSwitch = makeSwitch(isOn: s.minimalSettingsIcons, action: #selector(toggleMinimalSettingsIcons(_:)))
            cy = appendStandardRow(
                symbol: "line.3.horizontal",
                title: L10n.t("精简图标", "Minimal Icons"),
                detail: L10n.t("隐藏设置行左侧的引导图标", "Hides leading icons on setting rows"),
                control: minimalIconsSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )
            return cy
        } + NicheSettingsChrome.bottomPadding

        canvas.frame = NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: y)
        return canvas
    }

    /// Builds a real-asset preview snapshot directly from the user's live macOS environment
    /// (actual tucked apps, actual visible menu bar apps, and actual system Input Methods — never redrawn).
    private func makeAlcovePreviewSnapshot() -> AlcovePreviewSnapshot {
        if engine.items.isEmpty {
            engine.refresh(forceFullScan: false)
        }
        engine.inputSources.refresh()

        let grouped = store.groupedLiveItems(from: engine.items, bundleAliases: engine.bundleAliasMap())
        let liveTucked = grouped.flatMap(\.items)
        let liveVisible = engine.items.filter { !$0.isInHiddenZone && $0.isManageableItem }

        func realInstalledSystemFallbackApps() -> [AlcovePreviewSnapshot.AppAsset] {
            let paths = [
                "/System/Library/CoreServices/Finder.app",
                "/System/Applications/System Settings.app",
                "/Applications/Safari.app",
                "/System/Applications/Notes.app",
                "/System/Applications/Calendar.app",
                "/System/Applications/Mail.app",
                "/System/Applications/Music.app",
                "/System/Applications/Photos.app"
            ]
            return paths.compactMap { path in
                guard FileManager.default.fileExists(atPath: path) else { return nil }
                let raw = FileManager.default.displayName(atPath: path)
                let clean = raw.hasSuffix(".app") ? String(raw.dropLast(4)) : raw
                let icon = NSWorkspace.shared.icon(forFile: path)
                return AlcovePreviewSnapshot.AppAsset(name: clean, icon: icon, badge: nil)
            }
        }

        let systemFallbacks = realInstalledSystemFallbackApps()

        var tuckedAssets: [AlcovePreviewSnapshot.AppAsset] = liveTucked.prefix(10).enumerated().map { idx, item in
            let liveBadge = engine.badgeText(for: item)
            let previewBadge = liveBadge ?? (idx == 0 ? "2" : nil)
            return AlcovePreviewSnapshot.AppAsset(
                name: item.displayLabel,
                icon: engine.iconCapture.icon(for: item),
                badge: previewBadge
            )
        }
        if tuckedAssets.isEmpty {
            tuckedAssets = liveVisible.prefix(6).enumerated().map { idx, item in
                AlcovePreviewSnapshot.AppAsset(
                    name: item.displayLabel,
                    icon: engine.iconCapture.icon(for: item),
                    badge: idx == 0 ? "2" : nil
                )
            }
        }
        if tuckedAssets.isEmpty {
            tuckedAssets = Array(systemFallbacks.prefix(6)).enumerated().map { idx, asset in
                AlcovePreviewSnapshot.AppAsset(name: asset.name, icon: asset.icon, badge: idx == 0 ? "2" : nil)
            }
        }

        var mainBarAssets: [AlcovePreviewSnapshot.AppAsset] = liveVisible.prefix(7).map { item in
            AlcovePreviewSnapshot.AppAsset(
                name: item.displayLabel,
                icon: engine.iconCapture.icon(for: item),
                badge: nil
            )
        }
        if mainBarAssets.isEmpty {
            mainBarAssets = Array(systemFallbacks.suffix(4))
        }

        let inputAssets: [AlcovePreviewSnapshot.InputAsset] = engine.inputSources.sources.prefix(4).map { src in
            AlcovePreviewSnapshot.InputAsset(
                name: src.localizedName,
                shortBadge: src.shortBadge,
                isSelected: src.isSelected,
                icon: engine.inputSources.nativeIcon(forSourceID: src.id, preferAppIcon: true, pointSize: 20)
            )
        }

        return AlcovePreviewSnapshot(
            tuckedItems: tuckedAssets,
            mainBarItems: mainBarAssets,
            inputSources: inputAssets
        )
    }

    // MARK: - Tab 2: Appearance (Integrated Live Protruding-Arrow Stage + Clean Inset Cards)

    private func buildAppearancePane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 600))
        let s = store.settings
        var y = NicheSettingsChrome.topPadding

        let snapshot = makeAlcovePreviewSnapshot()

        // Section 1: Floating Alcove (Live protruding-arrow stage + material + rim + shadow + reduce motion)
        y = addSection(
            title: L10n.t("Niche 面板", "Floating Panel"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let stageH: CGFloat = 202
            let stage = AlcoveStagePreviewView(
                settings: s,
                snapshot: snapshot,
                frame: NSRect(x: 0, y: 0, width: cardW, height: stageH)
            )
            alcovePreview = stage
            card.addSubview(stage)
            cy += stageH

            let stageSep = InsetDividerView(frame: NSRect(x: 0, y: cy, width: cardW, height: 0.5))
            card.addSubview(stageSep)
            cy += 0.5

            let appearanceSeg = makeSegmented(
                labels: AppAppearanceMode.allCases.map(\.displayName),
                selected: AppAppearanceMode.allCases.firstIndex(of: s.appearanceMode) ?? 0,
                width: L10n.isChinese ? 268 : 292,
                action: #selector(appearanceModeSegChanged(_:))
            )
            cy = appendStandardRow(
                symbol: "circle.lefthalf.filled",
                title: L10n.t("深色模式", "Appearance"),
                detail: nil,
                control: appearanceSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let glassSeg = makeSegmented(
                labels: GlassThemeStyle.allCases.map(\.displayName),
                selected: GlassThemeStyle.allCases.firstIndex(of: s.glassTheme) ?? 0,
                width: L10n.isChinese ? 268 : 292,
                action: #selector(glassThemeSegChanged(_:))
            )
            cy = appendStandardRow(
                symbol: "drop.halffull",
                title: L10n.t("材质", "Material"),
                detail: nil,
                control: glassSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let borderSwitch = makeSwitch(isOn: s.panelBorderEnabled, action: #selector(togglePanelBorder(_:)))
            panelBorderSwitch = borderSwitch
            cy = appendStandardRow(
                symbol: "square",
                title: L10n.t("细腻边框", "Hairline Border"),
                detail: L10n.t("沿圆角与箭头勾勒 0.5pt 轮廓", "0.5pt edge along panel & arrow"),
                control: borderSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let shadowSwitch = makeSwitch(isOn: s.panelShadowEnabled, action: #selector(togglePanelShadow(_:)))
            panelShadowSwitch = shadowSwitch
            cy = appendStandardRow(
                symbol: "square.filled.on.square",
                title: L10n.t("柔和阴影", "Soft Shadow"),
                detail: L10n.t("贴合外廓的悬浮阴影（与边框互斥）", "Soft shadow (exclusive with border)"),
                control: shadowSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let reduceMotionSwitch = makeSwitch(isOn: s.reduceMotion, action: #selector(toggleReduceMotion(_:)))
            cy = appendStandardRow(
                symbol: "hare",
                title: L10n.t("减少动画", "Reduce Motion"),
                detail: L10n.t("关闭弹出与拖拽补间动画，零延迟响应并减少绘制开销", "Disables panel & drag transitions for instant response"),
                control: reduceMotionSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            return cy
        } + NicheSettingsChrome.sectionSpacing

        // Section 2: Layout & Modules
        y = addSection(
            title: L10n.t("排版与模块", "Layout & Modules"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let colSeg = makeSegmented(
                labels: GridColumnLayoutMode.allCases.map(\.displayName),
                selected: GridColumnLayoutMode.allCases.firstIndex(of: s.gridColumnMode) ?? 1,
                width: L10n.isChinese ? 276 : 292,
                action: #selector(gridColsChanged(_:))
            )
            cy = appendStandardRow(
                symbol: "square.grid.3x2",
                title: L10n.t("网格列数", "Grid Columns"),
                detail: nil,
                control: colSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            if s.gridColumnMode == .custom {
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let stepWrap = FlippedView(frame: NSRect(x: 0, y: 0, width: 88, height: 24))
                let valLbl = NSTextField(labelWithString: L10n.t("\(s.gridColumns) 列", "\(s.gridColumns) cols"))
                valLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
                valLbl.textColor = .labelColor
                valLbl.alignment = .right
                valLbl.frame = NSRect(x: 0, y: 3, width: 58, height: 18)
                stepWrap.addSubview(valLbl)
                customGridValueLabel = valLbl

                let stepper = NSStepper(frame: NSRect(x: 66, y: 0, width: 19, height: 24))
                stepper.minValue = 2
                stepper.maxValue = 12
                stepper.increment = 1
                stepper.integerValue = s.gridColumns
                stepper.valueWraps = false
                stepper.target = self
                stepper.action = #selector(customGridStepperChanged(_:))
                stepWrap.addSubview(stepper)

                cy = appendChildKeyValueRow(
                    title: L10n.t("每行显示图标数", "Icons per Row"),
                    detail: L10n.t("支持 2–12 列", "Supports 2–12 columns"),
                    control: stepWrap,
                    into: card,
                    cardW: cardW,
                    y: cy
                )
            } else {
                customGridValueLabel = nil
            }

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let spacingSeg = makeSegmented(
                labels: IconSpacingStyle.allCases.map(\.displayName),
                selected: IconSpacingStyle.allCases.firstIndex(of: s.iconSpacing) ?? 2,
                width: L10n.isChinese ? 196 : 224,
                action: #selector(iconSpacingChanged(_:))
            )
            cy = appendStandardRow(
                symbol: "arrow.left.and.right",
                title: L10n.t("图标间距", "Icon Spacing"),
                detail: L10n.t("调整相邻图标的排布密度", "Density between grid icons"),
                control: spacingSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let listSwitch = makeSwitch(isOn: s.showAppNames, action: #selector(toggleShowNames(_:)))
            cy = appendStandardRow(
                symbol: "list.bullet",
                title: L10n.t("显示应用名称", "Show App Names"),
                detail: L10n.t("切换为单列列表视图", "Switches to a single-column list"),
                control: listSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let mainDrawerSwitch = makeSwitch(isOn: s.showMainBarDrawerInAlcove, action: #selector(toggleMainBarDrawer(_:)))
            cy = appendStandardRow(
                symbol: "menubar.arrow.down.rectangle",
                title: L10n.t("底部顶栏显示区", "Menu Bar Section"),
                detail: L10n.t("展示可见顶栏应用，支持互拖排序", "Lists visible bar apps for quick tucking"),
                control: mainDrawerSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let imeSwitch = makeSwitch(isOn: s.showInputSourceModule, action: #selector(toggleInputModule(_:)))
            cy = appendStandardRow(
                symbol: "keyboard",
                title: L10n.t("输入法切换条", "Input Method Strip"),
                detail: L10n.t("已收纳系统输入法时可关闭", "Hide if native IME is already tucked"),
                control: imeSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )
            if s.showInputSourceModule {
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let iconOnlySwitch = makeSwitch(isOn: s.inputSourceIconOnly, action: #selector(toggleInputSourceIconOnly(_:)))
                cy = appendChildKeyValueRow(
                    title: L10n.t("仅显示图标", "Icons Only"),
                    detail: L10n.t("隐藏输入法名称，悬停仍显示全称", "Hide names; full name still shown on hover"),
                    control: iconOnlySwitch,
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

    // MARK: - Tab 3: Organize (Inset Group Card + Clean Interaction Guide Card)

    private func buildOrganizePane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 520))
        var y = NicheSettingsChrome.topPadding

        let groupCountText = L10n.t(
            "\(store.groups.count) 个分组",
            store.groups.count == 1 ? "1 group" : "\(store.groups.count) groups"
        )
        y = addSection(
            title: L10n.t("Niche 分组", "Niche Groups"),
            trailing: groupCountText,
            footer: L10n.t(
                "仅有一个分组时，Niche 将自动隐藏分组标题以保持极简。",
                "Group headers are automatically hidden when only one group exists."
            ),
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
            let addBtn = makeIconButton(L10n.t("新建", "New"), symbol: "plus", height: 28, minWidth: 72, action: #selector(addGroupClicked))
            addBtn.frame.origin = NSPoint(x: NicheSettingsChrome.rowHorizontalPadding, y: cy + 9)
            card.addSubview(addBtn)

            let renameBtn = makeIconButton(L10n.t("重命名", "Rename"), symbol: "pencil", height: 28, minWidth: 82, action: #selector(renameGroupClicked))
            renameBtn.frame.origin = NSPoint(x: addBtn.frame.maxX + 8, y: cy + 9)
            card.addSubview(renameBtn)

            let delBtn = DestructiveTrashButton(
                tooltip: L10n.t("删除所选分组", "Delete Selected Group"),
                target: self,
                action: #selector(deleteGroupClicked),
                size: 28
            )
            delBtn.frame.origin = NSPoint(x: cardW - NicheSettingsChrome.rowHorizontalPadding - 28, y: cy + 9)
            card.addSubview(delBtn)

            return cy + barH
        } + NicheSettingsChrome.sectionSpacing

        let s = store.settings
        y = addSection(
            title: L10n.t("收纳策略", "Policy"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let newAppSeg = makeSegmented(
                labels: NewAppPolicy.allCases.map(\.displayName),
                selected: NewAppPolicy.allCases.firstIndex(of: s.newAppPolicy) ?? 0,
                width: L10n.isChinese ? 210 : 200,
                action: #selector(newAppPolicyChanged(_:))
            )
            cy = appendStandardRow(
                symbol: "sparkles.rectangle.stack",
                title: L10n.t("新发现的应用", "New Apps"),
                detail: L10n.t("仅对今后首次出现的应用生效", "Applies to new apps going forward"),
                control: newAppSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let pauseSwitch = makeSwitch(isOn: engine.isHidingPaused, action: #selector(togglePauseHiding(_:)))
            pauseHidingSwitch = pauseSwitch
            cy = appendStandardRow(
                symbol: "pause.circle",
                title: L10n.t("暂停隐藏", "Pause Hiding"),
                detail: L10n.t("临时将全部图标显示回顶栏", "Temporarily shows all bar icons"),
                control: pauseSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let restoreBtn = makeIconButton(L10n.t("恢复", "Restore"), symbol: "arrow.counterclockwise", height: 26, minWidth: 74, action: #selector(restoreAllHiddenNowClicked))
            cy = appendStandardRow(
                symbol: "arrow.uturn.backward.circle",
                title: L10n.t("恢复全部图标", "Restore All Icons"),
                detail: L10n.t("放回所有已隐藏应用并暂停隐藏", "Restores tucked apps and pauses"),
                control: restoreBtn,
                into: card,
                cardW: cardW,
                y: cy
            )
            return cy
        } + NicheSettingsChrome.sectionSpacing

        y = addSection(
            title: L10n.t("快捷操作", "Shortcuts"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0
            let tips: [(String, String, String)] = [
                (
                    "command",
                    L10n.t("⌘ + 拖动顶栏图标", "⌘ + Drag from Menu Bar"),
                    L10n.t("拖入自动弹出的面板即可收纳", "Drop into the opened panel to tuck")
                ),
                (
                    "cursorarrow.click.2",
                    L10n.t("单击展开 · ⌥ 右键管理", "Click to Open · ⌥ Right-Click"),
                    L10n.t("按住 ⌥+左键 或 ⇧ 可透传高级菜单", "Hold ⌥+Left or ⇧ for alternate menus")
                ),
                (
                    "option",
                    L10n.t("按住 ⌥ 启动安全恢复", "Hold ⌥ at Launch"),
                    L10n.t("退出后按住 ⌥ 打开即可恢复全部图标", "Restores all hidden icons on launch")
                )
            ]
            for (idx, tip) in tips.enumerated() {
                if idx > 0 { cy = appendInsetDivider(into: card, cardW: cardW, y: cy) }
                cy = appendStandardRow(
                    symbol: tip.0,
                    title: tip.1,
                    detail: tip.2,
                    control: NSView(frame: .zero),
                    into: card,
                    cardW: cardW,
                    y: cy,
                    keepDetailInCompactMode: true
                )
            }
            return cy
        } + NicheSettingsChrome.bottomPadding

        canvas.frame = NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: y)
        return canvas
    }

    // MARK: - Tab 4: Ignore (Dual-Column Drag & Transfer + Native +/− .app Picker)

    private func buildIgnorePane() -> NSView {
        if engine.allDiscoveredItems.isEmpty {
            engine.refresh(forceFullScan: false)
        }

        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 500))
        var y = NicheSettingsChrome.topPadding

        y = addSection(
            title: L10n.t("忽略的应用", "Ignored Apps"),
            trailing: nil,
            footer: L10n.t(
                "被忽略的应用不会出现在 Niche 与「顶栏显示」中，也不会被 Niche 隐藏。适合已在应用内关闭菜单栏图标、但仍被系统检测到的程序；支持双栏拖拽、双击移入/移出，或点「+」直接选择任意 .app。",
                "Ignored apps will not appear in Niche or “Shown in Menu Bar” and are never hidden by Niche. Drag or double-click between columns, or click + to pick any .app directly."
            ),
            to: canvas,
            y: y
        ) { card, cardW in
            let padX = NicheSettingsChrome.rowHorizontalPadding
            let innerW = cardW - padX * 2
            let centerW: CGFloat = 46
            let colW = floor((innerW - centerW) / 2)
            let rightColX = padX + colW + centerW
            let headerY: CGFloat = 12
            let headerH: CGFloat = 18
            let listY = headerY + headerH + 6
            let listH: CGFloat = 276

            // Left column header + count
            let leftHdr = NSTextField(labelWithString: L10n.t("Niche 已识别", "Detected by Niche"))
            leftHdr.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
            leftHdr.textColor = .secondaryLabelColor
            leftHdr.frame = NSRect(x: padX + 2, y: headerY, width: colW - 44, height: headerH)
            card.addSubview(leftHdr)

            let leftCount = NSTextField(labelWithString: "0")
            leftCount.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            leftCount.textColor = .tertiaryLabelColor
            leftCount.alignment = .right
            leftCount.frame = NSRect(x: padX + colW - 40, y: headerY + 1, width: 38, height: headerH - 2)
            card.addSubview(leftCount)

            // Right column header + count
            let rightHdr = NSTextField(labelWithString: L10n.t("已忽略", "Ignored"))
            rightHdr.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
            rightHdr.textColor = .secondaryLabelColor
            rightHdr.frame = NSRect(x: rightColX + 2, y: headerY, width: colW - 44, height: headerH)
            card.addSubview(rightHdr)

            let rightCount = NSTextField(labelWithString: "0")
            rightCount.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            rightCount.textColor = .tertiaryLabelColor
            rightCount.alignment = .right
            rightCount.frame = NSRect(x: rightColX + colW - 40, y: headerY + 1, width: 38, height: headerH - 2)
            card.addSubview(rightCount)

            // Dual recessed list boxes
            let leftBox = IgnoreListWellView(frame: NSRect(x: padX, y: listY, width: colW, height: listH))
            let rightBox = IgnoreListWellView(frame: NSRect(x: rightColX, y: listY, width: colW, height: listH))
            card.addSubview(leftBox)
            card.addSubview(rightBox)

            @MainActor
            func makeListTable(in box: NSView, id: String, emptyText: String) -> (NSTableView, NSTextField) {
                let scroll = NSScrollView(frame: box.bounds.insetBy(dx: 1, dy: 1))
                scroll.drawsBackground = false
                scroll.hasVerticalScroller = true
                scroll.hasHorizontalScroller = false
                scroll.autohidesScrollers = true
                scroll.scrollerStyle = .overlay
                scroll.borderType = .noBorder

                let table = IgnoreKeyTableView()
                table.backgroundColor = .clear
                table.rowHeight = 32
                table.intercellSpacing = .zero
                table.style = .plain
                table.allowsMultipleSelection = true
                table.allowsEmptySelection = true
                table.headerView = nil
                let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
                col.width = scroll.bounds.width
                table.addTableColumn(col)
                scroll.documentView = table
                box.addSubview(scroll)

                let emptyLbl = NSTextField(wrappingLabelWithString: emptyText)
                emptyLbl.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
                emptyLbl.textColor = .tertiaryLabelColor
                emptyLbl.alignment = .center
                let pad: CGFloat = 16
                let fit = emptyLbl.sizeThatFits(NSSize(width: box.bounds.width - pad * 2, height: 80))
                emptyLbl.frame = NSRect(
                    x: pad,
                    y: (box.bounds.height - ceil(fit.height)) / 2,
                    width: box.bounds.width - pad * 2,
                    height: ceil(fit.height)
                )
                emptyLbl.isHidden = true
                box.addSubview(emptyLbl)
                return (table, emptyLbl)
            }

            let (leftTable, leftEmpty) = makeListTable(
                in: leftBox,
                id: "IgnoreDetected",
                emptyText: L10n.t("暂无可忽略的已识别应用", "No remaining detected apps")
            )
            let (rightTable, rightEmpty) = makeListTable(
                in: rightBox,
                id: "IgnoreExcluded",
                emptyText: L10n.t("拖入左侧应用，或点左下角「+」添加", "Drag apps from the left, or click + below")
            )

            // Center transfer arrows (→ / ←)
            let btnW: CGFloat = 28
            let btnH: CGFloat = 24
            let btnGap: CGFloat = 8
            let centerX = padX + colW + floor((centerW - btnW) / 2)
            let centerTopY = listY + floor((listH - (btnH * 2 + btnGap)) / 2)
            let symCfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)

            let moveRightBtn = NSButton(frame: NSRect(x: centerX, y: centerTopY, width: btnW, height: btnH))
            moveRightBtn.bezelStyle = .rounded
            moveRightBtn.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: L10n.t("移入忽略", "Move to Ignored"))?.withSymbolConfiguration(symCfg)
            moveRightBtn.imagePosition = .imageOnly
            moveRightBtn.toolTip = L10n.t("移入右侧忽略列表", "Add selected to Ignore list")
            card.addSubview(moveRightBtn)

            let moveLeftBtn = NSButton(frame: NSRect(x: centerX, y: centerTopY + btnH + btnGap, width: btnW, height: btnH))
            moveLeftBtn.bezelStyle = .rounded
            moveLeftBtn.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: L10n.t("移出忽略", "Remove from Ignored"))?.withSymbolConfiguration(symCfg)
            moveLeftBtn.imagePosition = .imageOnly
            moveLeftBtn.toolTip = L10n.t("移出忽略列表", "Remove selected from Ignore list")
            card.addSubview(moveLeftBtn)

            var cy = listY + listH + 12
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            // Bottom control bar (+ | − segmented control on left, Refresh on right)
            let barH: CGFloat = 44
            let addAppBtn = makeIconButton(L10n.t("添加应用…", "Add App…"), symbol: "plus", height: 28, minWidth: 96)
            addAppBtn.toolTip = L10n.t("选择应用程序 (.app) 添加到忽略列表…", "Choose an application (.app) to ignore…")
            addAppBtn.frame.origin = NSPoint(x: padX, y: cy + 8)
            card.addSubview(addAppBtn)

            let refreshBtn = makeIconButton(L10n.t("刷新", "Refresh"), symbol: "arrow.clockwise", height: 28, minWidth: 72)
            refreshBtn.frame.origin = NSPoint(x: addAppBtn.frame.maxX + 8, y: cy + 8)
            card.addSubview(refreshBtn)

            let removeBtn = DestructiveTrashButton(
                tooltip: L10n.t("从忽略列表移除选中项", "Remove Selected from Ignore List"),
                target: nil,
                action: nil,
                size: 28
            )
            removeBtn.frame.origin = NSPoint(x: cardW - padX - 28, y: cy + 8)
            card.addSubview(removeBtn)

            let bridge = IgnoreTransferBridge(
                store: store,
                engine: engine,
                detectedTable: leftTable,
                ignoredTable: rightTable,
                detectedCountLabel: leftCount,
                ignoredCountLabel: rightCount,
                detectedEmptyLabel: leftEmpty,
                ignoredEmptyLabel: rightEmpty,
                moveRightButton: moveRightBtn,
                moveLeftButton: moveLeftBtn,
                addAppButton: addAppBtn,
                removeIgnoredButton: removeBtn,
                refreshButton: refreshBtn,
                hostWindowProvider: { [weak self] in self?.window },
                onChanged: { [weak self] in self?.onSettingsChanged?() }
            )
            ignoreBridge = bridge
            bridge.reload()

            return cy + barH
        } + NicheSettingsChrome.bottomPadding

        canvas.frame = NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: y)
        return canvas
    }

    // MARK: - Tab 5: Permissions (FanBar GeneralStatusHeader + Clean Status Dot Rows)

    private func buildPermissionsPane() -> NSView {
        let canvas = SettingsWindowCanvas(frame: NSRect(x: 0, y: 0, width: NicheSettingsChrome.contentWidth, height: 540))
        var y = NicheSettingsChrome.topPadding

        let axOK = AXDiscoveryService.isAccessibilityTrusted
        let fdaOK = engine.nativeHider.hasAccess
        let uaSupported = ProtectionOverrideHider.isSupportedOnCurrentOS
        let uaOK = uaSupported && engine.protectionOverrideHider.hasWriteAccess
        let uaRequired = uaSupported && store.settings.hideProtectionOverrideLiveActivity
        lastPermissionSnapshot = (axOK, fdaOK, uaOK)

        // Top FanBar-style Status Summary Card (feature-bound: optional Live Activity only counts when enabled!)
        let nativeReady = !engine.backend.usesNativePerAppHiding || fdaOK
        let coreReady = axOK && nativeReady && (!uaRequired || uaOK)
        let summaryCard = InsetSettingsCard(frame: NSRect(x: NicheSettingsChrome.horizontalPadding, y: y, width: NicheSettingsChrome.cardWidth, height: 66))
        let iconSym = NSImageView(frame: NSRect(x: 16, y: 19, width: 26, height: 26))
        let badgeTint = coreReady ? NicheSettingsChrome.healthyGreen : NicheSettingsChrome.warningAmber
        let symCfg = NSImage.SymbolConfiguration(pointSize: 21, weight: .regular)
            .applying(.init(paletteColors: [.white, badgeTint]))
        iconSym.image = NSImage(
            systemSymbolName: coreReady ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
            accessibilityDescription: nil
        )?.withSymbolConfiguration(symCfg)
        summaryCard.addSubview(iconSym)

        let sumTitle = NSTextField(labelWithString: coreReady
            ? L10n.t("所需权限均已就绪", "Active Permissions Ready")
            : L10n.t("需要授权以启用完整能力", "Permissions Needed"))
        sumTitle.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        sumTitle.textColor = .labelColor
        sumTitle.frame = NSRect(x: 50, y: 13, width: NicheSettingsChrome.cardWidth - 66, height: 19)
        summaryCard.addSubview(sumTitle)

        let sumDetail = NSTextField(labelWithString: coreReady
            ? L10n.t("当前已开启功能对应的系统权限均已生效。", "All permissions for your enabled features are active.")
            : L10n.t("开启「辅助功能」并完成下方绑定权限授权即可生效。", "Grant Accessibility and any enabled feature permissions below."))
        sumDetail.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        sumDetail.textColor = .secondaryLabelColor
        sumDetail.lineBreakMode = .byTruncatingTail
        sumDetail.frame = NSRect(x: 50, y: 35, width: NicheSettingsChrome.cardWidth - 66, height: 17)
        summaryCard.addSubview(sumDetail)

        canvas.addSubview(summaryCard)
        y += summaryCard.frame.height + NicheSettingsChrome.sectionSpacing

        // Section 1: System Permissions (Screen Recording removed — no longer used)
        let accessMethod = engine.nativeHider.accessMethod
        y = addSection(
            title: L10n.t("系统权限", "System Permissions"),
            trailing: nil,
            footer: !axOK
                ? L10n.t(
                    "本地自签名版本更新后若开关未生效可点「重置」。可选功能的权限仅在对应开关开启后才需授权。",
                    "Click Reset if Accessibility appears on yet inactive after updating. Optional feature permissions are only needed when enabled."
                )
                : L10n.t(
                    "可选功能（如隐藏实时活动胶囊）关闭时不提示授权；按住 Option (⌥) 启动可安全恢复全部图标。",
                    "Optional features stay silent when disabled. Hold Option (⌥) at launch to restore all hidden icons."
                ),
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let axButtons: [(String, String?, Selector)] = axOK
                ? [(L10n.t("设置", "Settings"), "gearshape", #selector(openAXSettings))]
                : [(L10n.t("授权", "Grant"), "lock.open", #selector(openAXSettings)), (L10n.t("重置", "Reset"), "arrow.counterclockwise", #selector(repairStaleAXPermissionClicked))]
            cy = appendStandardRow(
                symbol: "figure.arms.open",
                title: L10n.t("辅助功能", "Accessibility"),
                detail: L10n.t("图标识别、⌘ 拖动收纳、静默点击与未读角标", "Discovery, ⌘-drag tucking, quiet clicks & badges"),
                control: makeStatusControlGroup(
                    statusText: axOK ? L10n.t("已授权", "Granted") : L10n.t("需授权", "Required"),
                    healthy: axOK,
                    buttons: axButtons
                ),
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let nativeDetail: String
            let nativeStatusText: String
            let fdaButtons: [(String, String?, Selector)]
            switch accessMethod {
            case .securityScopedBookmark:
                nativeDetail = L10n.t("单文件授权，免完全磁盘访问", "Single file (no Full Disk Access)")
                nativeStatusText = L10n.t("单文件就绪", "File Ready")
                fdaButtons = [(L10n.t("重选…", "Re-select…"), "doc", #selector(requestScopedPlistAccess))]
            case .fullDiskAccess:
                nativeDetail = L10n.t("已通过磁盘访问就绪，可改用单文件", "Ready via Full Disk Access (or single file)")
                nativeStatusText = L10n.t("已就绪", "Ready")
                fdaButtons = [(L10n.t("单文件…", "Use File…"), "doc", #selector(requestScopedPlistAccess)), (L10n.t("设置", "Settings"), "gearshape", #selector(openFDASettings))]
            case .none:
                nativeDetail = L10n.t("授权单个配置文件即可隐藏（免全盘）", "Authorize 1 config file (no Full Disk Access)")
                nativeStatusText = L10n.t("未授权", "Not Set")
                fdaButtons = [(L10n.t("选择文件…", "Select…"), "doc.badge.plus", #selector(requestScopedPlistAccess)), (L10n.t("磁盘访问", "Full Disk"), "gearshape", #selector(openFDASettings))]
            }
            cy = appendStandardRow(
                symbol: "eye.slash",
                title: L10n.t("原生隐藏", "Native Hide"),
                detail: nativeDetail,
                control: makeStatusControlGroup(
                    statusText: nativeStatusText,
                    healthy: fdaOK || !engine.backend.usesNativePerAppHiding,
                    buttons: fdaButtons
                ),
                into: card,
                cardW: cardW,
                y: cy
            )

            if uaSupported {
                cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
                let uaMethod = engine.protectionOverrideHider.accessMethod
                let uaDetail: String
                let uaStatusText: String
                let uaHealthy: Bool
                let uaButtons: [(String, String?, Selector)]
                switch uaMethod {
                case .securityScopedBookmark:
                    uaDetail = L10n.t("已单文件授权，绑定「隐藏实时活动胶囊」", "Single-file access for Hide Live Activity")
                    uaStatusText = L10n.t("单文件就绪", "File Ready")
                    uaHealthy = true
                    uaButtons = [(L10n.t("重选…", "Re-select…"), "doc", #selector(requestUniversalAccessPlistAccess))]
                case .fullDiskAccess:
                    uaDetail = L10n.t("已通过磁盘访问就绪，可改用单文件", "Ready via Full Disk Access (or single file)")
                    uaStatusText = L10n.t("已就绪", "Ready")
                    uaHealthy = true
                    uaButtons = [(L10n.t("单文件…", "Use File…"), "doc", #selector(requestUniversalAccessPlistAccess))]
                case .none:
                    if uaRequired {
                        uaDetail = L10n.t("已开启隐藏胶囊，请授权配置文件使其生效", "Enabled — grant config file to activate")
                        uaStatusText = L10n.t("需授权", "Required")
                        uaHealthy = false
                    } else {
                        uaDetail = L10n.t("功能未开启，不影响正常使用（按需授权）", "Feature off — grant only if you enable it")
                        uaStatusText = L10n.t("未开启", "Optional")
                        uaHealthy = true
                    }
                    uaButtons = [(L10n.t("授权…", "Select…"), "doc.badge.plus", #selector(requestUniversalAccessPlistAccess))]
                }
                cy = appendStandardRow(
                    symbol: "bell.badge",
                    title: L10n.t("实时活动配置", "Live Activity"),
                    detail: uaDetail,
                    control: makeStatusControlGroup(
                        statusText: uaStatusText,
                        healthy: uaHealthy,
                        buttons: uaButtons
                    ),
                    into: card,
                    cardW: cardW,
                    y: cy
                )
            }

            return cy
        } + NicheSettingsChrome.sectionSpacing

        // Section 2: Environment
        y = addSection(
            title: L10n.t("运行环境", "Environment"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            cy = appendKeyValueRow(symbol: "cpu", title: L10n.t("底层引擎", "Engine"), value: engine.backend.backendName, mono: true, into: card, cardW: cardW, y: cy)
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
            cy = appendKeyValueRow(
                symbol: "memorychip",
                title: L10n.t("内存占用", "Memory"),
                value: String(format: "%.1f MB · Pure AppKit", MemoryTelemetry.physicalFootprintMB()),
                mono: true,
                into: card,
                cardW: cardW,
                y: cy
            )
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
            let glassSummary = SystemGlassEnvironment.localizedSummary()
                .replacingOccurrences(of: "系统液态玻璃：", with: "")
                .replacingOccurrences(of: "Liquid Glass: ", with: "")
            cy = appendKeyValueRow(symbol: "drop.halffull", title: L10n.t("系统液态玻璃", "Liquid Glass"), value: glassSummary, mono: false, into: card, cardW: cardW, y: cy)
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let revealBtn = makeIconButton(L10n.t("访达显示", "Reveal"), symbol: "folder", height: 26, minWidth: 82, action: #selector(revealConfigInFinder))
            cy = appendStandardRow(
                symbol: "doc.text",
                title: L10n.t("配置文件", "Config File"),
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

        let tagline = NSTextField(labelWithString: L10n.t(
            "给常驻后台的菜单栏应用，一方安静克制的壁龛",
            "A quiet, restrained niche for your always-on menu bar apps"
        ))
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

        // Section 1: Updates (GitHub Release Auto-Update + Check Now)
        let s = store.settings
        y = addSection(
            title: L10n.t("软件更新", "Updates"),
            trailing: "GitHub Releases",
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0

            let autoSwitch = makeSwitch(isOn: s.autoUpdateEnabled, action: #selector(toggleAutoUpdate(_:)))
            cy = appendStandardRow(
                symbol: "arrow.triangle.2.circlepath",
                title: L10n.t("自动检查更新", "Automatic Update Checks"),
                detail: L10n.t("定期检查 GitHub 新版本并提示，下载前等待确认", "Checks GitHub Releases and notifies before downloading"),
                control: autoSwitch,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let sources = UpdateDownloadSource.allCases
            let sourceSeg = makeSegmented(
                labels: sources.map(\.displayName),
                selected: sources.firstIndex(of: s.updateDownloadSource) ?? 0,
                width: L10n.isChinese ? 236 : 244,
                action: #selector(updateDownloadSourceChanged(_:))
            )
            cy = appendStandardRow(
                symbol: "bolt.horizontal.circle",
                title: L10n.t("下载加速通道", "Download Channel"),
                detail: L10n.t("国内镜像失败自动回退 GitHub，全程 SHA-256 校验", "Auto-fails over to GitHub with strict SHA-256 checks"),
                control: sourceSeg,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let changelogBtn = makeIconButton(L10n.t("查看日志", "View Log"), symbol: "clock.arrow.circlepath", height: 28, minWidth: 86, action: #selector(openChangelogClicked))
            cy = appendStandardRow(
                symbol: "text.book.closed",
                title: L10n.t("历史更新日志", "Release History"),
                detail: L10n.t("查看 v\(ver) 及历代版本的完整变更记录", "Browse what changed in v\(ver) and earlier releases"),
                control: changelogBtn,
                into: card,
                cardW: cardW,
                y: cy
            )

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let (rowTitle, rowDetail, rightControl) = buildUpdateStatusRowSpec(state: updater.state, currentVersion: ver)
            let isDynamicUpdateState: Bool = {
                if case .idle = updater.state { return false }
                return true
            }()
            let (statusSymbol, statusTint): (String, NSColor?) = {
                switch updater.state {
                case .available(let release, _):
                    if updater.isVersionSkipped(release.version) {
                        return ("checkmark.seal", nil)
                    }
                    return ("arrow.up.circle.fill", .systemBlue)
                case .readyToInstall:
                    return ("arrow.clockwise.circle.fill", .systemGreen)
                case .downloading, .verifying, .installing:
                    return ("arrow.down.circle", .systemBlue)
                default:
                    return ("checkmark.seal", nil)
                }
            }()
            let (nextY, detailLbl) = appendStandardRowReturningDetail(
                symbol: statusSymbol,
                symbolTint: statusTint,
                title: rowTitle,
                detail: rowDetail,
                control: rightControl,
                into: card,
                cardW: cardW,
                y: cy,
                keepDetailInCompactMode: isDynamicUpdateState
            )
            updateRowDetailLabel = detailLbl
            cy = nextY

            // Dependent child row for active download progress OR update confirmation actions
            switch updater.state {
            case .downloading(_, let progress, let received, let total):
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let innerW = childContentWidth(cardW: cardW)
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

            case .available(let release, let pkg):
                // Scheme B (State 1): clean "Ignore This Version" child row; auto-hidden once skipped (Scheme C State 2).
                if !updater.isVersionSkipped(release.version) {
                    cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                    let sizeDetail: String = {
                        guard let pkg, pkg.packageAsset.size > 0 else {
                            return L10n.t("跳过后隐藏本版本提示，新版本发布时自动恢复", "Hides alerts for this release until a newer version ships")
                        }
                        let mb = Double(pkg.packageAsset.size) / (1024.0 * 1024.0)
                        let hasChecksum = pkg.checksumAsset != nil || pkg.packageAsset.sha256DigestHex != nil
                        if hasChecksum {
                            return L10n.t(
                                String(format: "约 %.1f MB · SHA-256 校验 · 跳过后隐藏提示", mb),
                                String(format: "~%.1f MB · SHA-256 verified · Hides alert", mb)
                            )
                        }
                        return L10n.t(
                            String(format: "约 %.1f MB · 跳过后隐藏提示", mb),
                            String(format: "~%.1f MB · Hides alert until next release", mb)
                        )
                    }()
                    let skipBtn = makeButton(L10n.t("跳过此版", "Skip"), action: #selector(skipAvailableUpdateClicked))
                    skipBtn.sizeToFit()
                    skipBtn.frame.size = NSSize(width: max(skipBtn.frame.width + 6, 68), height: 24)
                    cy = appendChildKeyValueRow(
                        title: L10n.t("忽略此版本", "Ignore This Version"),
                        detail: sizeDetail,
                        control: skipBtn,
                        into: card,
                        cardW: cardW,
                        y: cy
                    )
                }

            case .readyToInstall(let release, _, _):
                cy = appendChildDivider(into: card, cardW: cardW, y: cy)
                let noteText = release.releaseHighlights(preferChinese: L10n.isChinese, maxItems: 1).first ?? release.shortReleaseSummary
                let detailBtn = makeButton(L10n.t("查看详情", "Details"), action: #selector(showUpdateConfirmationClicked))
                detailBtn.sizeToFit()
                detailBtn.frame.size = NSSize(width: max(detailBtn.frame.width + 6, 72), height: 24)
                cy = appendChildKeyValueRow(
                    title: noteText.isEmpty ? "GitHub Release \(release.tagName)" : noteText,
                    detail: nil,
                    control: detailBtn,
                    into: card,
                    cardW: cardW,
                    y: cy
                )

            default:
                break
            }

            return cy
        } + 18

        // Section 2: Project
        y = addSection(
            title: L10n.t("项目信息", "Project"),
            trailing: nil,
            footer: nil,
            to: canvas,
            y: y
        ) { card, cardW in
            var cy: CGFloat = 0
            cy = appendKeyValueRow(
                symbol: "sparkles",
                title: L10n.t("设计理念", "Philosophy"),
                value: L10n.t("单图标 · 原生液态玻璃 · 轻量常驻", "Single Icon · Liquid Glass · Lightweight"),
                mono: false,
                into: card,
                cardW: cardW,
                y: cy
            )
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)
            cy = appendKeyValueRow(symbol: "laptopcomputer", title: L10n.t("运行系统", "macOS"), value: ProcessInfo.processInfo.operatingSystemVersionString, mono: false, into: card, cardW: cardW, y: cy)
            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let openBtn = makeIconButton(L10n.t("打开目录", "Open Folder"), symbol: "folder", height: 28, minWidth: 92, action: #selector(openDataFolder))
            cy = appendStandardRow(symbol: "folder", title: L10n.t("数据目录", "Data Folder"), detail: nil, control: openBtn, into: card, cardW: cardW, y: cy)

            cy = appendInsetDivider(into: card, cardW: cardW, y: cy)

            let goldStarColor = NSColor(srgbRed: 0.96, green: 0.69, blue: 0.12, alpha: 1.0)
            let starBtn = makeIconButton(L10n.t("去支持", "Star"), symbol: "star.fill", tint: goldStarColor, height: 28, minWidth: 82, action: #selector(openGitHubRepo))
            cy = appendStandardRow(
                symbol: "star",
                title: L10n.t("GitHub 加星支持", "Star on GitHub"),
                detail: L10n.t("加星有助于更多人发现 Niche", "Helps others discover Niche"),
                control: starBtn,
                into: card,
                cardW: cardW,
                y: cy
            )
            return cy
        } + 16

        // FanBar-style quiet centered open-source link footer
        let freeTxt = NSTextField(labelWithString: L10n.t("Niche 免费开源", "Niche is free & open source"))
        freeTxt.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        freeTxt.textColor = .tertiaryLabelColor
        freeTxt.sizeToFit()

        let ghLink = QuietFooterLinkButton(title: L10n.t("GitHub 仓库", "GitHub"), symbol: "star", target: self, action: #selector(openGitHubRepo))
        let licLink = QuietFooterLinkButton(title: L10n.t("GPL-3.0 许可", "GPL-3.0 License"), target: self, action: #selector(openLicensePage))
        let issLink = QuietFooterLinkButton(title: L10n.t("反馈建议", "Feedback"), target: self, action: #selector(openIssuesPage))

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

    private func makeSpinnerStatusView(_ text: String) -> NSView {
        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: 12)
        lbl.textColor = .secondaryLabelColor
        lbl.sizeToFit()
        let wrapW = 26 + lbl.frame.width + 4
        let wrap = FlippedView(frame: NSRect(x: 0, y: 0, width: wrapW, height: 28))
        let spin = NSProgressIndicator(frame: NSRect(x: 4, y: 6, width: 16, height: 16))
        spin.style = .spinning
        spin.controlSize = .small
        spin.startAnimation(nil)
        wrap.addSubview(spin)
        lbl.frame = NSRect(x: 26, y: 6, width: lbl.frame.width + 4, height: 16)
        wrap.addSubview(lbl)
        return wrap
    }

    private func buildUpdateStatusRowSpec(
        state: GitHubReleaseUpdater.UpdateState,
        currentVersion: String
    ) -> (title: String, detail: String, control: NSView) {
        switch state {
        case .idle:
            let btn = makeIconButton(L10n.t("检查更新", "Check"), symbol: "arrow.clockwise", height: 28, minWidth: 86, action: #selector(checkForUpdatesClicked))
            return (
                L10n.t("检查更新", "Update Check"),
                L10n.t("当前 v\(currentVersion) · 检查 GitHub 最新版本", "Current v\(currentVersion) · Check GitHub Releases"),
                btn
            )

        case .checking:
            return (
                L10n.t("正在检查更新", "Checking for Updates"),
                L10n.t("正在连接 GitHub Release (zzephyrxx/Niche)", "Connecting to GitHub Releases (zzephyrxx/Niche)"),
                makeSpinnerStatusView(L10n.t("检查中…", "Checking…"))
            )

        case .upToDate(_, let note):
            let detail = note.map { L10n.t("当前 v\(currentVersion) · \($0)", "Current v\(currentVersion) · \($0)") }
                ?? L10n.t("当前 v\(currentVersion) · 刚刚检查", "Current v\(currentVersion) · Checked just now")
            let ctrl = makeStatusControlGroup(
                statusText: L10n.t("已是最新", "Up to Date"),
                healthy: true,
                buttons: [(L10n.t("检查", "Check"), "arrow.clockwise", #selector(checkForUpdatesClicked))],
                regularButtons: true
            )
            return (L10n.t("检查更新", "Update Check"), detail, ctrl)

        case .available(let release, let pkg):
            let isSkipped = updater.isVersionSkipped(release.version)
            let detailsBtn = makeIconButton(L10n.t("查看详情", "Details"), symbol: "doc.text", height: 28, minWidth: 80, action: #selector(showUpdateConfirmationClicked))
            let rightBtn: NSButton
            if isSkipped {
                // Scheme C (State 2): undoable muted "⊘ Skipped" button — clicking checks latest & restores in place (Option 1)
                let skippedBtn = makeIconButton(L10n.t("已跳过", "Skipped"), symbol: "nosign", tint: .secondaryLabelColor, height: 28, minWidth: 82, action: #selector(unskipUpdateClicked))
                skippedBtn.toolTip = L10n.t("点击检查最新版本并取消跳过", "Click to check latest release and un-skip")
                rightBtn = skippedBtn
            } else {
                let actionTitle = pkg != nil
                    ? L10n.t("下载更新", "Download")
                    : L10n.t("前往下载", "View Release")
                let dlBtn = makeIconButton(actionTitle, symbol: pkg != nil ? "arrow.down.circle" : "safari", height: 28, minWidth: 88, action: #selector(downloadUpdateClicked))
                dlBtn.bezelColor = .controlAccentColor
                rightBtn = dlBtn
            }
            let btnGap: CGFloat = 6
            let groupW = detailsBtn.frame.width + btnGap + rightBtn.frame.width
            let ctrlWrap = FlippedView(frame: NSRect(x: 0, y: 0, width: groupW, height: 28))
            detailsBtn.frame.origin = NSPoint(x: 0, y: 0)
            rightBtn.frame.origin = NSPoint(x: detailsBtn.frame.width + btnGap, y: 0)
            ctrlWrap.addSubview(detailsBtn)
            ctrlWrap.addSubview(rightBtn)
            let detail: String
            if isSkipped {
                detail = L10n.t("当前 v\(currentVersion) · 再次点击「已跳过」可检查最新并恢复", "Current v\(currentVersion) · Click Skipped to check latest & restore")
            } else if pkg != nil {
                detail = L10n.t("当前 v\(currentVersion) · 等待确认后开始下载", "Current v\(currentVersion) · Confirm before download")
            } else {
                detail = L10n.t("检测到 \(release.tagName)，请前往 GitHub 下载", "\(release.tagName) available on GitHub")
            }
            return (L10n.t("发现新版本 \(release.tagName)", "Update \(release.tagName) Available"), detail, ctrlWrap)

        case .downloading(let release, let progress, _, _):
            let pct = Int((progress * 100.0).rounded())
            let channel = updater.activeDownloadChannelDescription
            let btn = makeIconButton(L10n.t("取消", "Cancel"), symbol: "xmark", height: 28, minWidth: 68, action: #selector(cancelUpdateDownloadClicked))
            return (
                L10n.t("正在下载 \(release.tagName)", "Downloading \(release.tagName)"),
                L10n.t("正通过\(channel)下载… \(pct)%", "Downloading via \(channel)… \(pct)%"),
                btn
            )

        case .verifying(let release):
            return (
                L10n.t("正在准备更新", "Preparing Update"),
                L10n.t("正在校验 \(release.tagName) 完整性与签名", "Verifying checksum and signature for \(release.tagName)"),
                makeSpinnerStatusView(L10n.t("校验中…", "Verifying…"))
            )

        case .readyToInstall(let release, _, _):
            let btn = makeIconButton(L10n.t("重启并更新", "Relaunch & Update"), symbol: "arrow.triangle.2.circlepath", height: 28, minWidth: 104, action: #selector(installReadyUpdateClicked))
            btn.bezelColor = .controlAccentColor
            return (
                L10n.t("新版本 \(release.tagName) 已就绪", "\(release.tagName) Ready to Install"),
                L10n.t("已完成下载与校验，点击即可替换重启", "Downloaded & verified — click to install and relaunch"),
                btn
            )

        case .installing(let release):
            return (
                L10n.t("正在应用 \(release.tagName)", "Installing \(release.tagName)"),
                L10n.t("即将重启 Niche 完成更新", "Relaunching Niche to finish the update"),
                makeSpinnerStatusView(L10n.t("安装中…", "Installing…"))
            )

        case .failed(let message):
            let ctrl = makeStatusControlGroup(
                statusText: L10n.t("未完成", "Failed"),
                healthy: false,
                buttons: [(L10n.t("重试", "Retry"), "arrow.clockwise", #selector(checkForUpdatesClicked))],
                regularButtons: true
            )
            return (L10n.t("检查更新", "Update Check"), message, ctrl)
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
            let channel = updater.activeDownloadChannelDescription
            bar.doubleValue = progress
            updateRowDetailLabel?.stringValue = L10n.t("正通过\(channel)下载… \(pct)%", "Downloading via \(channel)… \(pct)%")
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

            let lbl = NSTextField(labelWithString: L10n.t("自选色", "Custom"))
            lbl.font = NSFont.systemFont(ofSize: 12)
            lbl.textColor = .secondaryLabelColor
            lbl.sizeToFit()
            lbl.frame = NSRect(x: x + 16, y: 8, width: ceil(lbl.frame.width) + 2, height: 16)
            host.addSubview(lbl)

            let well = NSColorWell(frame: NSRect(x: lbl.frame.maxX + 6, y: 3, width: 42, height: 26))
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
                    tooltip: L10n.t("\(preset.name)渐变", "\(preset.name) Gradient"),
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

            let l1 = NSTextField(labelWithString: L10n.t("起", "From"))
            l1.font = NSFont.systemFont(ofSize: 12)
            l1.textColor = .secondaryLabelColor
            l1.sizeToFit()
            l1.frame = NSRect(x: x + 16, y: 8, width: ceil(l1.frame.width) + 2, height: 16)
            host.addSubview(l1)

            let w1 = NSColorWell(frame: NSRect(x: l1.frame.maxX + 4, y: 3, width: 38, height: 26))
            w1.color = NSColor.fromHex(settings.logoPrimaryHex) ?? .systemBlue
            w1.target = self
            w1.action = #selector(primaryColorWellChanged(_:))
            host.addSubview(w1)
            primaryColorWell = w1

            let arrow = NSTextField(labelWithString: "→")
            arrow.font = NSFont.systemFont(ofSize: 12)
            arrow.textColor = .tertiaryLabelColor
            arrow.alignment = .center
            arrow.frame = NSRect(x: w1.frame.maxX + 2, y: 8, width: 18, height: 16)
            host.addSubview(arrow)

            let w2 = NSColorWell(frame: NSRect(x: arrow.frame.maxX + 2, y: 3, width: 38, height: 26))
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

        if let footer, !footer.isEmpty, !store.settings.compactSettingsUI {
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
        symbol: String? = nil,
        title: String,
        detail: String?,
        control: NSView,
        into card: NSView,
        cardW: CGFloat,
        y: CGFloat,
        keepDetailInCompactMode: Bool = false
    ) -> CGFloat {
        appendStandardRowReturningDetail(
            symbol: symbol,
            title: title,
            detail: detail,
            control: control,
            into: card,
            cardW: cardW,
            y: y,
            keepDetailInCompactMode: keepDetailInCompactMode
        ).nextY
    }

    private func appendStandardRowReturningDetail(
        symbol: String? = nil,
        symbolTint: NSColor? = nil,
        title: String,
        detail: String?,
        control: NSView,
        into card: NSView,
        cardW: CGFloat,
        y: CGFloat,
        keepDetailInCompactMode: Bool = false
    ) -> (nextY: CGFloat, detailLabel: NSTextField?) {
        let padX = NicheSettingsChrome.rowHorizontalPadding
        let padY = NicheSettingsChrome.rowVerticalPadding
        let showIcon = (symbol != nil) && !store.settings.minimalSettingsIcons
        let textX = padX + (showIcon ? (NicheSettingsChrome.leadingIconSlotWidth + NicheSettingsChrome.leadingIconGap) : 0)
        let ctrlW = control.frame.width
        let ctrlH = control.frame.height
        let textW = max(110, cardW - textX - padX - (ctrlW > 0 ? ctrlW + 14 : 0))

        let titleLbl = NSTextField(labelWithString: title)
        titleLbl.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        titleLbl.textColor = .labelColor
        titleLbl.lineBreakMode = .byTruncatingTail

        let effectiveDetail: String? = (store.settings.compactSettingsUI && !keepDetailInCompactMode) ? nil : detail
        var detailLbl: NSTextField?
        var textBlockH: CGFloat = 18
        if let effectiveDetail, !effectiveDetail.isEmpty {
            let d = NSTextField(wrappingLabelWithString: effectiveDetail)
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

        if showIcon, let symbol {
            let iconView = NSImageView(frame: NSRect(
                x: padX + (NicheSettingsChrome.leadingIconSlotWidth - 16) / 2,
                y: textStartY + 1,
                width: 16,
                height: 16
            ))
            iconView.imageScaling = .scaleProportionallyDown
            let cfg = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .regular)
            iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(cfg)
            iconView.contentTintColor = symbolTint ?? .secondaryLabelColor
            card.addSubview(iconView)
        }

        titleLbl.frame = NSRect(x: textX, y: textStartY, width: textW, height: 18)
        card.addSubview(titleLbl)

        if let d = detailLbl {
            d.frame = NSRect(x: textX, y: textStartY + 20, width: textW, height: d.frame.height)
            card.addSubview(d)
        }

        if ctrlW > 0 {
            control.frame.origin = NSPoint(x: cardW - padX - ctrlW, y: y + (rowH - ctrlH) / 2)
            card.addSubview(control)
        }

        return (y + rowH, detailLbl)
    }

    private func appendKeyValueRow(
        symbol: String? = nil,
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
        let maxW = cardW - NicheSettingsChrome.rowHorizontalPadding * 2 - 140
        valLbl.frame.size = NSSize(width: min(valLbl.frame.width + 4, maxW), height: 17)
        return appendStandardRow(symbol: symbol, title: title, detail: nil, control: valLbl, into: card, cardW: cardW, y: y)
    }

    private func childContentLeftX(parentHasIcon: Bool? = nil) -> CGFloat {
        let hasIcon = parentHasIcon ?? !store.settings.minimalSettingsIcons
        let padX = NicheSettingsChrome.rowHorizontalPadding
        return hasIcon
            ? (padX + NicheSettingsChrome.leadingIconSlotWidth + NicheSettingsChrome.leadingIconGap + 14)
            : (padX + 24)
    }

    private func childContentWidth(cardW: CGFloat, parentHasIcon: Bool? = nil) -> CGFloat {
        max(120, cardW - childContentLeftX(parentHasIcon: parentHasIcon) - NicheSettingsChrome.rowHorizontalPadding)
    }

    private func appendChildDivider(into card: NSView, cardW: CGFloat, y: CGFloat, parentHasIcon: Bool? = nil) -> CGFloat {
        let hasIcon = parentHasIcon ?? !store.settings.minimalSettingsIcons
        let padX = NicheSettingsChrome.rowHorizontalPadding
        let leftInset: CGFloat = hasIcon
            ? (padX + NicheSettingsChrome.leadingIconSlotWidth + NicheSettingsChrome.leadingIconGap)
            : (padX + 14)
        let div = InsetDividerView(frame: NSRect(x: leftInset, y: y, width: cardW - leftInset - padX, height: 0.5))
        card.addSubview(div)
        return y + 0.5
    }

    private func appendChildKeyValueRow(
        title: String,
        detail: String?,
        control: NSView,
        into card: NSView,
        cardW: CGFloat,
        y: CGFloat,
        parentHasIcon: Bool? = nil
    ) -> CGFloat {
        let hasIcon = parentHasIcon ?? !store.settings.minimalSettingsIcons
        let padX = NicheSettingsChrome.rowHorizontalPadding
        let leftX = childContentLeftX(parentHasIcon: hasIcon)
        let ctrlW = control.frame.width
        let ctrlH = control.frame.height
        let textW = max(100, cardW - leftX - padX - ctrlW - 12)

        let titleLbl = NSTextField(labelWithString: title)
        titleLbl.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        titleLbl.textColor = NSColor.labelColor.withAlphaComponent(0.86)
        titleLbl.lineBreakMode = .byTruncatingTail

        let effectiveDetail: String? = store.settings.compactSettingsUI ? nil : detail
        var detailLbl: NSTextField?
        var textBlockH: CGFloat = 17
        if let effectiveDetail, !effectiveDetail.isEmpty {
            let d = NSTextField(labelWithString: effectiveDetail)
            d.font = NSFont.systemFont(ofSize: 11, weight: .regular)
            d.textColor = .secondaryLabelColor
            d.lineBreakMode = .byTruncatingTail
            detailLbl = d
            textBlockH = 33
        }

        let rowH = max(40, max(textBlockH, ctrlH) + 16)
        let bg = ChildRowBackgroundView(
            frame: NSRect(x: 0, y: y, width: cardW, height: rowH),
            parentHasIcon: hasIcon,
            isCustomBlock: false
        )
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

    private func appendCustomChildRow(
        content: NSView,
        into card: NSView,
        cardW: CGFloat,
        y: CGFloat,
        parentHasIcon: Bool? = nil
    ) -> CGFloat {
        let hasIcon = parentHasIcon ?? !store.settings.minimalSettingsIcons
        let leftX = childContentLeftX(parentHasIcon: hasIcon)
        let rowH = content.frame.height + 16
        let bg = ChildRowBackgroundView(
            frame: NSRect(x: 0, y: y, width: cardW, height: rowH),
            parentHasIcon: hasIcon,
            isCustomBlock: true
        )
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

    private func makeButton(_ title: String, action: Selector? = nil) -> NSButton {
        let btn = NSButton(title: title, target: action != nil ? self : nil, action: action)
        btn.bezelStyle = .rounded
        btn.controlSize = .regular
        btn.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        return btn
    }

    private func makeIconButton(
        _ title: String,
        symbol: String,
        tint: NSColor? = nil,
        height: CGFloat = 27,
        minWidth: CGFloat = 66,
        action: Selector? = nil
    ) -> NSButton {
        let btn = NSButton(title: title, target: action != nil ? self : nil, action: action)
        btn.bezelStyle = .rounded
        btn.controlSize = height >= 27 ? .regular : .small
        btn.font = NSFont.systemFont(ofSize: height >= 27 ? 12.5 : 11.5, weight: .regular)
        var cfg = NSImage.SymbolConfiguration(pointSize: height >= 27 ? 12 : 11, weight: .medium)
        if let tint {
            cfg = cfg.applying(.init(paletteColors: [tint]))
        }
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            btn.image = img
            btn.imagePosition = .imageLeading
            btn.imageHugsTitle = true
        }
        btn.sizeToFit()
        btn.frame.size = NSSize(width: max(ceil(btn.frame.width) + 10, minWidth), height: height)
        return btn
    }

    /// FanBar-style subtle status dot + concise text + native icon-paired button(s).
    private func makeStatusControlGroup(
        statusText: String,
        healthy: Bool,
        buttons: [(String, String?, Selector)],
        regularButtons: Bool = false
    ) -> NSView {
        let color = healthy ? NicheSettingsChrome.healthyGreen : NicheSettingsChrome.warningAmber
        let statusLbl = NSTextField(labelWithString: statusText)
        statusLbl.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        statusLbl.textColor = healthy ? .secondaryLabelColor : color
        statusLbl.sizeToFit()

        let btnHeight: CGFloat = regularButtons ? 28 : 24
        var builtButtons: [NSButton] = []
        for (title, symbol, act) in buttons {
            let b = NSButton(title: title, target: self, action: act)
            b.bezelStyle = .rounded
            b.controlSize = regularButtons ? .regular : .small
            b.font = NSFont.systemFont(ofSize: regularButtons ? 12.5 : 11.5, weight: .regular)
            if let symbol {
                let symCfg = NSImage.SymbolConfiguration(pointSize: regularButtons ? 12 : 11, weight: .medium)
                if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(symCfg) {
                    b.image = img
                    b.imagePosition = .imageLeading
                    b.imageHugsTitle = true
                }
            }
            b.sizeToFit()
            let extraW: CGFloat = regularButtons ? 12 : 8
            let minW: CGFloat = regularButtons ? 78 : 54
            b.frame.size = NSSize(width: max(ceil(b.frame.width) + extraW, minW), height: btnHeight)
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

    @objc private func appearanceModeSegChanged(_ sender: NSSegmentedControl) {
        let cases = AppAppearanceMode.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < cases.count else { return }
        let chosen = cases[sender.selectedSegment]
        var s = store.settings
        guard s.appearanceMode != chosen else { return }
        s.appearanceMode = chosen
        store.settings = s

        // Defer `NSApp.appearance` switch by 1 runloop tick so macOS 26/27 `NSSegmentedControl`
        // finishes its mouseUp Liquid Glass capsule animation first (preventing half-Light/half-Dark
        // or double-selected segments), then rebuild the Appearance pane preserving scroll offset.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            NSApp.appearance = chosen.nsAppearance
            CATransaction.commit()
            if self.activePane == .appearance {
                self.selectPane(.appearance, animated: false)
            }
            self.onSettingsChanged?()
        }
    }

    @objc private func glassThemeSegChanged(_ sender: NSSegmentedControl) {
        let cases = GlassThemeStyle.allCases
        let idx = sender.selectedSegment
        guard idx >= 0, idx < cases.count else { return }
        let chosen = cases[idx]
        var s = store.settings
        guard s.glassTheme != chosen else { return }
        s.glassTheme = chosen
        store.settings = s

        // Defer sibling `NSGlassEffectView` mutation by 1 runloop tick so `NSSegmentedControl`'s own
        // macOS 27 Liquid Glass pill transition never freezes in a double-selected state.
        DispatchQueue.main.async { [weak self, weak sender] in
            guard let self else { return }
            self.alcovePreview?.update(from: self.store.settings)
            if let sender {
                sender.selectedSegment = idx
                sender.needsLayout = true
                sender.needsDisplay = true
            }
            self.onSettingsChanged?()
        }
    }

    @objc private func togglePanelBorder(_ sender: NSSwitch) {
        let on = sender.state == .on
        var s = store.settings
        s.panelBorderEnabled = on
        if on && s.panelShadowEnabled {
            s.panelShadowEnabled = false
            panelShadowSwitch?.state = .off
        }
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func togglePanelShadow(_ sender: NSSwitch) {
        let on = sender.state == .on
        var s = store.settings
        s.panelShadowEnabled = on
        if on && s.panelBorderEnabled {
            s.panelBorderEnabled = false
            panelBorderSwitch?.state = .off
        }
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func toggleReduceMotion(_ sender: NSSwitch) {
        var s = store.settings
        s.reduceMotion = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleCompactSettingsUI(_ sender: NSSwitch) {
        var s = store.settings
        s.compactSettingsUI = sender.state == .on
        store.settings = s
        selectPane(activePane, animated: false, anchorBottomOnRebuild: true)
    }

    @objc private func toggleMinimalSettingsIcons(_ sender: NSSwitch) {
        var s = store.settings
        s.minimalSettingsIcons = sender.state == .on
        store.settings = s
        selectPane(activePane, animated: false, anchorBottomOnRebuild: true)
    }

    @objc private func languageChanged(_ sender: NSSegmentedControl) {
        let langs = AppLanguage.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < langs.count else { return }
        var s = store.settings
        s.appLanguage = langs[sender.selectedSegment]
        store.settings = s
        engine.setStatus("")
        selectPane(activePane, animated: false)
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
        let snapped = Int((sender.doubleValue / 50.0).rounded()) * 50
        let ms = min(max(snapped, 200), 900)
        sender.doubleValue = Double(ms)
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
        selectPane(.general, animated: true)
        onSettingsChanged?()
    }

    @objc private func scrollDirectionChanged(_ sender: NSSegmentedControl) {
        let dirs = ScrollGestureDirection.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < dirs.count else { return }
        var s = store.settings
        s.scrollGestureDirection = dirs[sender.selectedSegment]
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleCmdDragAutoOpen(_ sender: NSSwitch) {
        var s = store.settings
        s.cmdDragAutoOpenEnabled = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleAutoClose(_ sender: NSSwitch) {
        var s = store.settings
        s.autoCloseAfterClick = sender.state == .on
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func toggleShowDockBadges(_ sender: NSSwitch) {
        var s = store.settings
        s.showDockBadges = sender.state == .on
        store.settings = s
        engine.applyBadgeSettings()
        menuBarPreview?.showUnreadDot = s.showDockBadges && s.showTriggerBadgeDot
        selectPane(.general, animated: true)
        onSettingsChanged?()
    }

    @objc private func toggleShowTriggerBadgeDot(_ sender: NSSwitch) {
        var s = store.settings
        s.showTriggerBadgeDot = sender.state == .on
        store.settings = s
        engine.applyBadgeSettings()
        menuBarPreview?.showUnreadDot = s.showDockBadges && s.showTriggerBadgeDot
        onSettingsChanged?()
    }

    @objc private func newAppPolicyChanged(_ sender: NSSegmentedControl) {
        let policies = NewAppPolicy.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < policies.count else { return }
        let chosen = policies[sender.selectedSegment]
        var s = store.settings
        s.newAppPolicy = chosen
        store.settings = s
        if chosen == .autoTuckToDefaultGroup {
            engine.seedKnownDiscoveredBundles()
        }
        onSettingsChanged?()
    }

    @objc private func togglePauseHiding(_ sender: NSSwitch) {
        engine.setHidingPaused(sender.state == .on)
        onSettingsChanged?()
    }

    @objc private func restoreAllHiddenNowClicked() {
        let restored = engine.performSafeLaunchRecovery()
        selectPane(.organize, animated: false)
        onSettingsChanged?()
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.t("已恢复全部隐藏图标", "All Hidden Icons Restored")
        alert.informativeText = L10n.t(
            "已将 \(restored) 个被 Niche 收纳的应用恢复显示到顶部菜单栏，并暂时暂停隐藏。需要时可随时关闭「暂停隐藏」。",
            "Restored \(restored) tucked apps to the top menu bar and paused hiding. Turn off Pause Hiding anytime to resume."
        )
        alert.addButton(withTitle: L10n.t("知道了", "OK"))
        alert.runModal()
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
        customGridValueLabel?.stringValue = L10n.t("\(val) 列", "\(val) cols")
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func iconSpacingChanged(_ sender: NSSegmentedControl) {
        let styles = IconSpacingStyle.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < styles.count else { return }
        var s = store.settings
        s.iconSpacing = styles[sender.selectedSegment]
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func toggleInputModule(_ sender: NSSwitch) {
        var s = store.settings
        s.showInputSourceModule = sender.state == .on
        store.settings = s
        selectPane(.appearance, animated: true)
        onSettingsChanged?()
    }

    @objc private func toggleInputSourceIconOnly(_ sender: NSSwitch) {
        var s = store.settings
        s.inputSourceIconOnly = sender.state == .on
        store.settings = s
        alcovePreview?.update(from: s)
        onSettingsChanged?()
    }

    @objc private func toggleMainBarDrawer(_ sender: NSSwitch) {
        var s = store.settings
        s.showMainBarDrawerInAlcove = sender.state == .on
        store.settings = s
        if s.showMainBarDrawerInAlcove {
            engine.refresh(forceFullScan: true)
        }
        alcovePreview?.update(from: s, snapshot: makeAlcovePreviewSnapshot())
        onSettingsChanged?()
    }

    @objc private func addGroupClicked() {
        let alert = NSAlert()
        alert.messageText = L10n.t("新建 Niche 分组", "New Niche Group")
        alert.informativeText = L10n.t("分组将在 Niche 中以极简细线区隔，支持跨分组拖拽排序。", "Groups appear separated by subtle hairlines and support cross-group drag reordering.")
        alert.addButton(withTitle: L10n.t("创建", "Create"))
        alert.addButton(withTitle: L10n.t("取消", "Cancel"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        field.placeholderString = L10n.t("例如：开发工具", "e.g. Developer Tools")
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
        alert.messageText = L10n.t("重命名分组", "Rename Group")
        alert.addButton(withTitle: L10n.t("保存", "Save"))
        alert.addButton(withTitle: L10n.t("取消", "Cancel"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
        field.stringValue = L10n.displayGroupName(target.name)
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
        alert.messageText = L10n.t("重置 Niche 的「辅助功能」旧授权记录？", "Reset Niche's Stale Accessibility Entry?")
        alert.informativeText = L10n.t(
            "本地签名版本更新后，系统设置里旧开关可能仍显示开启却未放行新版本。重置后仅清除 Niche 自己的旧记录，再由系统重新确认当前版本。",
            "After updating an ad-hoc signed build, macOS may show the toggle enabled without authorizing the new binary. Resetting clears only Niche's old entry so macOS can re-confirm."
        )
        alert.alertStyle = .informational
        alert.addButton(withTitle: L10n.t("重置并重新授权", "Reset & Re-authorize"))
        alert.addButton(withTitle: L10n.t("取消", "Cancel"))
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

    @objc private func requestUniversalAccessPlistAccess() {
        if engine.protectionOverrideHider.requestUniversalAccessFilePermission() {
            engine.applyProtectionOverrideSettings()
            selectPane(.permissions, animated: false)
            onSettingsChanged?()
        }
    }

    @objc private func toggleHideLiveActivity(_ sender: NSSwitch) {
        let wantOn = sender.state == .on
        if wantOn && !engine.protectionOverrideHider.hasWriteAccess {
            let granted = engine.protectionOverrideHider.requestUniversalAccessFilePermission()
            guard granted else {
                sender.state = .off
                return
            }
        }
        var s = store.settings
        s.hideProtectionOverrideLiveActivity = wantOn
        // Never auto-enable the leftover icon switch when toggling the main switch;
        // each fresh enable starts with the child switch off until explicitly toggled on.
        s.hideProtectionOverrideFallbackIcon = false
        store.settings = s
        engine.applyProtectionOverrideSettings()
        menuBarPreview?.hideLiveActivity = s.hideProtectionOverrideLiveActivity
        menuBarPreview?.hideFallbackIcon = s.hideProtectionOverrideFallbackIcon
        selectPane(.general, animated: true)
        onSettingsChanged?()
    }

    @objc private func toggleHideLiveActivityFallback(_ sender: NSSwitch) {
        let wantOn = sender.state == .on
        if wantOn && !engine.nativeHider.hasAccess {
            let granted = engine.nativeHider.requestScopedFileAccessViaOpenPanel()
            guard granted else {
                sender.state = .off
                return
            }
        }
        var s = store.settings
        s.hideProtectionOverrideFallbackIcon = wantOn
        store.settings = s
        engine.applyProtectionOverrideSettings()
        menuBarPreview?.hideFallbackIcon = wantOn
        onSettingsChanged?()
    }

    @objc private func openFDASettings() {
        NativeControlCenterHider.openFullDiskAccessSettings()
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

    @objc private func updateDownloadSourceChanged(_ sender: NSSegmentedControl) {
        let sources = UpdateDownloadSource.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < sources.count else { return }
        var s = store.settings
        s.updateDownloadSource = sources[sender.selectedSegment]
        store.settings = s
        onSettingsChanged?()
    }

    @objc private func openChangelogClicked() {
        onPresentChangelog?()
    }

    @objc private func checkForUpdatesClicked() {
        updater.checkForUpdates(userInitiated: true)
    }

    @objc private func showUpdateConfirmationClicked() {
        onPresentUpdateConfirmation?()
    }

    @objc private func skipAvailableUpdateClicked() {
        switch updater.state {
        case .available(let release, _), .readyToInstall(let release, _, _):
            updater.skipVersion(release.tagName)
        default:
            break
        }
    }

    @objc private func unskipUpdateClicked() {
        updater.unskipAndRefreshLatest()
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
        let iconView = NSImageView(frame: NSRect(x: padX, y: 10, width: 16, height: 16))
        iconView.imageScaling = .scaleProportionallyDown
        let symCfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        iconView.image = NSImage(systemSymbolName: "tray", accessibilityDescription: nil)?
            .withSymbolConfiguration(symCfg)
        iconView.contentTintColor = .secondaryLabelColor
        cell.addSubview(iconView)

        let title = NSTextField(labelWithString: L10n.displayGroupName(g.name))
        title.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        title.textColor = .labelColor
        title.frame = NSRect(x: padX + 24, y: 10, width: rowWidth - padX * 2 - 98, height: 18)
        cell.addSubview(title)

        let countText = L10n.t("\(g.itemKeys.count) 项", g.itemKeys.count == 1 ? "1 item" : "\(g.itemKeys.count) items")
        let badge = NSTextField(labelWithString: countText)
        badge.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        badge.textColor = .secondaryLabelColor
        badge.alignment = .right
        badge.frame = NSRect(x: rowWidth - padX - 70, y: 10, width: 70, height: 18)
        cell.addSubview(badge)
        return cell
    }
}

// MARK: - Ignore Pane Views & Dual-Column Drag/Transfer Bridge

@MainActor
private final class IgnoreListWellView: NSView {
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 8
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
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            self.layer?.backgroundColor = (isDark
                ? NSColor.black.withAlphaComponent(0.18)
                : NSColor.black.withAlphaComponent(0.025)
            ).cgColor
            self.layer?.borderColor = NicheSettingsChrome.cardBorder.cgColor
        }
    }
}

@MainActor
private final class IgnoreKeyTableView: NSTableView {
    var onDeleteKey: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if (event.keyCode == 51 || event.keyCode == 117), !selectedRowIndexes.isEmpty, let onDeleteKey {
            onDeleteKey()
            return
        }
        super.keyDown(with: event)
    }
}

@MainActor
private final class IgnoreTransferBridge: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private struct AppRowEntry {
        let bundleID: String
        let displayName: String
        let appPath: String?
        let icon: NSImage
    }

    private static let dragType = NSPasteboard.PasteboardType("dev.niche.ignore-bundle")

    private let store: LayoutStore
    private let engine: MenuBarEngine
    private let detectedTable: IgnoreKeyTableView
    private let ignoredTable: IgnoreKeyTableView
    private let detectedCountLabel: NSTextField
    private let ignoredCountLabel: NSTextField
    private let detectedEmptyLabel: NSTextField
    private let ignoredEmptyLabel: NSTextField
    private let moveRightButton: NSButton
    private let moveLeftButton: NSButton
    private let addAppButton: NSButton
    private let removeIgnoredButton: NSButton
    private let refreshButton: NSButton
    private let hostWindowProvider: () -> NSWindow?
    private let onChanged: () -> Void

    private var detectedEntries: [AppRowEntry] = []
    private var ignoredEntries: [AppRowEntry] = []

    init(
        store: LayoutStore,
        engine: MenuBarEngine,
        detectedTable: NSTableView,
        ignoredTable: NSTableView,
        detectedCountLabel: NSTextField,
        ignoredCountLabel: NSTextField,
        detectedEmptyLabel: NSTextField,
        ignoredEmptyLabel: NSTextField,
        moveRightButton: NSButton,
        moveLeftButton: NSButton,
        addAppButton: NSButton,
        removeIgnoredButton: NSButton,
        refreshButton: NSButton,
        hostWindowProvider: @escaping () -> NSWindow?,
        onChanged: @escaping () -> Void
    ) {
        self.store = store
        self.engine = engine
        self.detectedTable = (detectedTable as? IgnoreKeyTableView) ?? IgnoreKeyTableView()
        self.ignoredTable = (ignoredTable as? IgnoreKeyTableView) ?? IgnoreKeyTableView()
        self.detectedCountLabel = detectedCountLabel
        self.ignoredCountLabel = ignoredCountLabel
        self.detectedEmptyLabel = detectedEmptyLabel
        self.ignoredEmptyLabel = ignoredEmptyLabel
        self.moveRightButton = moveRightButton
        self.moveLeftButton = moveLeftButton
        self.addAppButton = addAppButton
        self.removeIgnoredButton = removeIgnoredButton
        self.refreshButton = refreshButton
        self.hostWindowProvider = hostWindowProvider
        self.onChanged = onChanged
        super.init()

        detectedTable.dataSource = self
        detectedTable.delegate = self
        detectedTable.target = self
        detectedTable.doubleAction = #selector(handleDoubleClick(_:))
        detectedTable.registerForDraggedTypes([Self.dragType])
        detectedTable.setDraggingSourceOperationMask(.move, forLocal: true)

        ignoredTable.dataSource = self
        ignoredTable.delegate = self
        ignoredTable.target = self
        ignoredTable.doubleAction = #selector(handleDoubleClick(_:))
        ignoredTable.registerForDraggedTypes([Self.dragType, .fileURL])
        ignoredTable.setDraggingSourceOperationMask(.move, forLocal: true)
        self.ignoredTable.onDeleteKey = { [weak self] in self?.removeSelectedIgnored() }

        moveRightButton.target = self
        moveRightButton.action = #selector(moveRightClicked)

        moveLeftButton.target = self
        moveLeftButton.action = #selector(moveLeftClicked)

        addAppButton.target = self
        addAppButton.action = #selector(addAppClicked)

        removeIgnoredButton.target = self
        removeIgnoredButton.action = #selector(removeIgnoredClicked)

        refreshButton.target = self
        refreshButton.action = #selector(refreshClicked)
    }

    func reload() {
        let selfBid = Bundle.main.bundleIdentifier ?? "dev.niche.app"
        let aliases = engine.bundleAliasMap()

        var expandedIgnored = store.ignoredBundles
        for bid in Array(expandedIgnored) {
            expandedIgnored.formUnion(aliases[bid] ?? [])
        }

        // Left column: deduplicated manageable apps discovered by Niche that are NOT ignored
        var seenDetected = Set<String>()
        var left: [AppRowEntry] = []
        for item in engine.allDiscoveredItems {
            let bid = item.key.bundleID
            guard bid != selfBid, !expandedIgnored.contains(bid), !seenDetected.contains(bid) else { continue }
            seenDetected.insert(bid)
            left.append(AppRowEntry(
                bundleID: bid,
                displayName: item.displayLabel,
                appPath: item.appPath,
                icon: resolveIcon(for: item)
            ))
        }
        left.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        detectedEntries = left

        // Right column: user's ignored list (deduplicated across parent↔helper aliases, including offline .app bundles)
        let discoveredByBid: [String: MenuBarItem] = Dictionary(
            engine.allDiscoveredItems.map { ($0.key.bundleID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var seenIgnoredFamilies = Set<String>()
        var right: [AppRowEntry] = []
        for bid in store.ignoredBundleIDs {
            let family = Set([bid] + (aliases[bid] ?? []))
            guard family.isDisjoint(with: seenIgnoredFamilies) else { continue }
            seenIgnoredFamilies.formUnion(family)
            right.append(resolveIgnoredEntry(bundleID: bid, discoveredByBid: discoveredByBid, aliases: aliases))
        }
        ignoredEntries = right

        detectedTable.reloadData()
        ignoredTable.reloadData()
        detectedCountLabel.stringValue = "\(detectedEntries.count)"
        ignoredCountLabel.stringValue = "\(ignoredEntries.count)"
        detectedEmptyLabel.isHidden = !detectedEntries.isEmpty
        ignoredEmptyLabel.isHidden = !ignoredEntries.isEmpty
        syncButtonStates()
    }

    private func resolveIcon(for item: MenuBarItem) -> NSImage {
        if item.isInputMethodItem {
            return engine.iconCapture.icon(for: item)
        }
        if let path = item.appPath, FileManager.default.fileExists(atPath: path) {
            return NSWorkspace.shared.icon(forFile: path)
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.key.bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return engine.iconCapture.icon(for: item)
    }

    private func resolveIgnoredEntry(
        bundleID: String,
        discoveredByBid: [String: MenuBarItem],
        aliases: [String: [String]]
    ) -> AppRowEntry {
        if let live = discoveredByBid[bundleID] {
            return AppRowEntry(
                bundleID: bundleID,
                displayName: live.displayLabel,
                appPath: live.appPath,
                icon: resolveIcon(for: live)
            )
        }
        for alias in aliases[bundleID] ?? [] {
            if let live = discoveredByBid[alias] {
                return AppRowEntry(
                    bundleID: bundleID,
                    displayName: live.displayLabel,
                    appPath: live.appPath,
                    icon: resolveIcon(for: live)
                )
            }
        }
        if bundleID == MenuBarItem.inputMethodBundleID {
            let fallbackIcon = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
                ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
            return AppRowEntry(
                bundleID: bundleID,
                displayName: L10n.t("输入法", "Input Method"),
                appPath: nil,
                icon: fallbackIcon
            )
        }
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            let path = running.bundleURL?.path
            let icon = path.map { NSWorkspace.shared.icon(forFile: $0) }
                ?? running.icon
                ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
            return AppRowEntry(
                bundleID: bundleID,
                displayName: running.localizedName ?? bundleID,
                appPath: path,
                icon: icon
            )
        }
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let bundle = Bundle(url: appURL)
            let rawName = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? FileManager.default.displayName(atPath: appURL.path)
            let cleaned = rawName.hasSuffix(".app") ? String(rawName.dropLast(4)) : rawName
            return AppRowEntry(
                bundleID: bundleID,
                displayName: cleaned.isEmpty ? bundleID : cleaned,
                appPath: appURL.path,
                icon: NSWorkspace.shared.icon(forFile: appURL.path)
            )
        }
        let fallback = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
            ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
        return AppRowEntry(bundleID: bundleID, displayName: bundleID, appPath: nil, icon: fallback)
    }

    private func syncButtonStates() {
        let hasLeftSel = !detectedTable.selectedRowIndexes.isEmpty
        let hasRightSel = !ignoredTable.selectedRowIndexes.isEmpty
        moveRightButton.isEnabled = hasLeftSel
        moveLeftButton.isEnabled = hasRightSel
        removeIgnoredButton.isEnabled = hasRightSel
    }

    // MARK: - Actions

    @objc private func moveRightClicked() {
        let targets = detectedTable.selectedRowIndexes.compactMap { row -> AppRowEntry? in
            row < detectedEntries.count ? detectedEntries[row] : nil
        }
        guard !targets.isEmpty else { return }
        ignoreEntries(targets)
    }

    @objc private func moveLeftClicked() {
        removeSelectedIgnored()
    }

    private func removeSelectedIgnored() {
        let targets = ignoredTable.selectedRowIndexes.compactMap { row -> String? in
            row < ignoredEntries.count ? ignoredEntries[row].bundleID : nil
        }
        guard !targets.isEmpty else { return }
        unignoreBundles(targets)
    }

    @objc private func handleDoubleClick(_ sender: NSTableView) {
        let row = sender.clickedRow
        guard row >= 0 else { return }
        if sender === detectedTable, row < detectedEntries.count {
            ignoreEntries([detectedEntries[row]])
        } else if sender === ignoredTable, row < ignoredEntries.count {
            unignoreBundles([ignoredEntries[row].bundleID])
        }
    }

    @objc private func addAppClicked() {
        presentAppPickerPanel()
    }

    @objc private func removeIgnoredClicked() {
        removeSelectedIgnored()
    }

    @objc private func refreshClicked() {
        engine.refresh(forceFullScan: true)
        reload()
        onChanged()
    }

    private func isAlreadyIgnored(bundleID: String, appPath: String?) -> Bool {
        let aliases = engine.bundleAliasMap()[bundleID] ?? engine.nativeHider.relatedBundleIDs(for: bundleID, appPath: appPath)
        let family = Set([bundleID] + aliases)
        return !store.ignoredBundles.isDisjoint(with: family)
    }

    private func ignoreEntries(_ entries: [AppRowEntry]) {
        var addedAny = false
        for e in entries where !isAlreadyIgnored(bundleID: e.bundleID, appPath: e.appPath) {
            engine.ignoreBundle(e.bundleID, appPath: e.appPath, refreshImmediately: false)
            addedAny = true
        }
        if addedAny {
            engine.refresh(forceFullScan: false)
        }
        detectedTable.deselectAll(nil)
        reload()
        onChanged()
    }

    private func unignoreBundles(_ bundleIDs: [String]) {
        for bid in bundleIDs {
            engine.unignoreBundle(bid, refreshImmediately: false)
        }
        engine.refresh(forceFullScan: true)
        ignoredTable.deselectAll(nil)
        reload()
        onChanged()
    }

    private func presentAppPickerPanel() {
        let panel = NSOpenPanel()
        panel.title = L10n.t("选择要忽略的应用程序", "Choose Applications to Ignore")
        panel.prompt = L10n.t("添加", "Add")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        let handleURLs: ([URL]) -> Void = { [weak self] urls in
            guard let self else { return }
            let selfBid = Bundle.main.bundleIdentifier ?? "dev.niche.app"
            var addedAny = false
            for url in urls {
                guard let bid = Bundle(url: url)?.bundleIdentifier,
                      !bid.isEmpty,
                      bid != selfBid,
                      !self.isAlreadyIgnored(bundleID: bid, appPath: url.path) else { continue }
                self.engine.ignoreBundle(bid, appPath: url.path, refreshImmediately: false)
                addedAny = true
            }
            if addedAny {
                self.engine.refresh(forceFullScan: false)
                self.reload()
                self.onChanged()
            }
        }

        if let host = hostWindowProvider() {
            panel.beginSheetModal(for: host) { response in
                guard response == .OK else { return }
                handleURLs(panel.urls)
            }
        } else if panel.runModal() == .OK {
            handleURLs(panel.urls)
        }
    }

    // MARK: - NSTableViewDataSource & Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        tableView === detectedTable ? detectedEntries.count : ignoredEntries.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let list = (tableView === detectedTable) ? detectedEntries : ignoredEntries
        guard row < list.count else { return nil }
        let entry = list[row]
        let rowW = tableColumn?.width ?? tableView.bounds.width
        let cell = NSTableCellView(frame: NSRect(x: 0, y: 0, width: rowW, height: 32))
        cell.toolTip = "\(entry.displayName) (\(entry.bundleID))"

        let iconView = NSImageView(frame: NSRect(x: 8, y: 6, width: 20, height: 20))
        iconView.image = entry.icon
        iconView.imageScaling = .scaleProportionallyUpOrDown
        cell.addSubview(iconView)
        cell.imageView = iconView

        let title = NSTextField(labelWithString: entry.displayName)
        title.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        title.textColor = .labelColor
        title.lineBreakMode = .byTruncatingTail
        title.frame = NSRect(x: 34, y: 7, width: max(40, rowW - 42), height: 17)
        cell.addSubview(title)
        cell.textField = title
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        syncButtonStates()
    }

    // MARK: - Drag & Drop Between Columns (plus Finder .app drop into Ignored)

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> (any NSPasteboardWriting)? {
        let isLeft = (tableView === detectedTable)
        let list = isLeft ? detectedEntries : ignoredEntries
        guard row < list.count else { return nil }
        let pbItem = NSPasteboardItem()
        let prefix = isLeft ? "detected" : "ignored"
        pbItem.setString("\(prefix)|\(list[row].bundleID)", forType: Self.dragType)
        return pbItem
    }

    func tableView(
        _ tableView: NSTableView,
        validateDrop info: any NSDraggingInfo,
        proposedRow row: Int,
        proposedDropOperation dropOperation: NSTableView.DropOperation
    ) -> NSDragOperation {
        tableView.setDropRow(-1, dropOperation: .on)
        let payloads = info.draggingPasteboard.pasteboardItems?.compactMap { $0.string(forType: Self.dragType) } ?? []

        if tableView === ignoredTable {
            if payloads.contains(where: { $0.hasPrefix("detected|") }) {
                return .move
            }
            if let urls = info.draggingPasteboard.readObjects(
                forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            ) as? [URL], urls.contains(where: { $0.pathExtension.lowercased() == "app" }) {
                return .copy
            }
            return []
        } else if tableView === detectedTable {
            if payloads.contains(where: { $0.hasPrefix("ignored|") }) {
                return .move
            }
            return []
        }
        return []
    }

    func tableView(
        _ tableView: NSTableView,
        acceptDrop info: any NSDraggingInfo,
        row: Int,
        dropOperation: NSTableView.DropOperation
    ) -> Bool {
        let payloads = info.draggingPasteboard.pasteboardItems?.compactMap { $0.string(forType: Self.dragType) } ?? []

        if tableView === ignoredTable {
            let fromDetected = payloads.compactMap { str -> String? in
                guard str.hasPrefix("detected|") else { return nil }
                return String(str.dropFirst("detected|".count))
            }
            if !fromDetected.isEmpty {
                let byBid = Dictionary(detectedEntries.map { ($0.bundleID, $0) }, uniquingKeysWith: { a, _ in a })
                let entries = fromDetected.map { bid in
                    byBid[bid] ?? AppRowEntry(bundleID: bid, displayName: bid, appPath: nil, icon: NSImage())
                }
                ignoreEntries(entries)
                return true
            }
            if let urls = info.draggingPasteboard.readObjects(
                forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            ) as? [URL] {
                let selfBid = Bundle.main.bundleIdentifier ?? "dev.niche.app"
                var added = false
                for url in urls where url.pathExtension.lowercased() == "app" {
                    guard let bid = Bundle(url: url)?.bundleIdentifier,
                          !bid.isEmpty,
                          bid != selfBid,
                          !isAlreadyIgnored(bundleID: bid, appPath: url.path) else { continue }
                    engine.ignoreBundle(bid, appPath: url.path, refreshImmediately: false)
                    added = true
                }
                if added {
                    engine.refresh(forceFullScan: false)
                    reload()
                    onChanged()
                    return true
                }
            }
            return false
        } else if tableView === detectedTable {
            let fromIgnored = payloads.compactMap { str -> String? in
                guard str.hasPrefix("ignored|") else { return nil }
                return String(str.dropFirst("ignored|".count))
            }
            if !fromIgnored.isEmpty {
                unignoreBundles(fromIgnored)
                return true
            }
        }
        return false
    }
}
