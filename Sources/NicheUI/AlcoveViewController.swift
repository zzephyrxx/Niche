import AppKit
import NicheCore
import NicheMenuBarEngine
import QuartzCore

private class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// Sleek overlay scroller (~40% slimmer than macOS default) tailored for Niche's compact floating panel.
@MainActor
private final class SlimOverlayScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }

    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat {
        scrollerStyle == .overlay ? 9.0 : 10.0
    }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {
        // Keep track transparent in overlay mode so the panel surface remains pure.
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func drawKnob() {
        let rect = self.rect(for: .knob)
        guard rect.width > 1, rect.height > 1 else { return }
        let isVertical = bounds.height >= bounds.width
        let targetThickness: CGFloat = 4.5
        let knobRect: NSRect
        if isVertical {
            let w = min(targetThickness, max(3.5, rect.width - 2))
            let x = bounds.maxX - w - 2.5
            let knobH = min(max(12, rect.height - 2), max(2, bounds.height - 2))
            let y = min(max(1, rect.minY + 1), max(1, bounds.maxY - knobH - 1))
            knobRect = NSRect(x: x, y: y, width: w, height: knobH)
        } else {
            let h = min(targetThickness, max(3.5, rect.height - 2))
            let y = bounds.maxY - h - 2.5
            let knobW = min(max(12, rect.width - 2), max(2, bounds.width - 2))
            let x = min(max(1, rect.minX + 1), max(1, bounds.maxX - knobW - 1))
            knobRect = NSRect(x: x, y: y, width: knobW, height: h)
        }
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tint = isDark
            ? NSColor.white.withAlphaComponent(0.36)
            : NSColor.black.withAlphaComponent(0.30)
        tint.setFill()
        let radius = min(knobRect.width, knobRect.height) / 2
        NSBezierPath(roundedRect: knobRect, xRadius: radius, yRadius: radius).fill()
    }
}

/// Borderless translucent header icon button that only reveals a soft pill on hover.
@MainActor
private final class MinimalHoverIconButton: NSButton {
    private var trackingRef: NSTrackingArea?
    private var hovered = false
    var palette: AlcoveLegibilityPalette? {
        didSet { updateHighlight() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        bezelStyle = .regularSquare
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.backgroundColor = NSColor.clear.cgColor
        contentTintColor = NSColor.secondaryLabelColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingRef { removeTrackingArea(trackingRef) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        updateHighlight()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        updateHighlight()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateHighlight()
    }

    private func updateHighlight() {
        let hoverBG = palette?.hoverPillColor ?? NSColor.labelColor.withAlphaComponent(0.085)
        let activeInk = palette?.primaryInk ?? NSColor.labelColor
        let restInk = palette?.secondaryInk ?? NSColor.secondaryLabelColor
        layer?.backgroundColor = hovered ? hoverBG.cgColor : NSColor.clear.cgColor
        contentTintColor = hovered ? activeInk : restInk
        if let palette, palette.usesTextHalo {
            let s = NSShadow()
            s.shadowColor = palette.haloShadowColor
            s.shadowBlurRadius = palette.haloBlurRadius
            s.shadowOffset = NSSize(width: 0, height: -0.5)
            shadow = s
        } else {
            shadow = nil
        }
    }
}

/// Responsive P3-A header update indicator inside Niche's alcove header.
/// - Wide panels: restrained macOS System Blue translucent pill (`↑ vX.Y.Z`, emerald `↻ vX.Y.Z` when ready).
/// - Narrow panels (`156/168/190pt`): frameless 15pt System Blue icon with zero outer border at rest,
///   subtle hover plate on pointer hover, and full version tooltip.
@MainActor
final class HeaderUpdatePillView: NSView {
    enum DisplayMode: Equatable {
        case fullPill
        case framelessIcon
    }

    static let labelFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)

    static func fullPillWidth(for tagName: String) -> CGFloat {
        let textW = ceil((tagName as NSString).size(withAttributes: [.font: labelFont]).width)
        return 19 + textW + 8
    }

    static func displayMode(for tagName: String, availableWidth: CGFloat) -> DisplayMode {
        fullPillWidth(for: tagName) <= availableWidth ? .fullPill : .framelessIcon
    }

    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var trackingRef: NSTrackingArea?
    private var hovered = false
    private(set) var currentDisplayMode: DisplayMode = .fullPill

    var banner: GitHubReleaseUpdater.PanelUpdateBanner? {
        didSet {
            if banner != oldValue {
                refreshContent()
            }
        }
    }
    var palette: AlcoveLegibilityPalette = AlcoveLegibilityPalette.resolve(theme: .auto, systemAppearance: NSApp.effectiveAppearance) {
        didSet {
            if palette != oldValue { applyVisualStyle() }
        }
    }
    var onClick: ((GitHubReleaseUpdater.PanelUpdateBanner) -> Void)?
    var onRightClickMenu: ((GitHubReleaseUpdater.PanelUpdateBanner, NSEvent, NSView) -> Void)?
    var onHoverChanged: ((Bool) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        setAccessibilityElement(true)
        setAccessibilityRole(.button)

        iconView.imageScaling = .scaleProportionallyDown
        addSubview(iconView)

        label.font = Self.labelFont
        label.lineBreakMode = .byTruncatingTail
        label.isEditable = false
        label.isBezeled = false
        label.drawsBackground = false
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(convert(point, from: superview)) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingRef { removeTrackingArea(trackingRef) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        applyVisualStyle()
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        applyVisualStyle()
        onHoverChanged?(false)
    }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        hovered = false
        applyVisualStyle()
        guard let banner, inside else { return }
        onClick?(banner)
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let banner else { return }
        onRightClickMenu?(banner, event, self)
    }

    override func accessibilityPerformPress() -> Bool {
        guard let banner else { return false }
        onClick?(banner)
        return true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyVisualStyle()
    }

    /// Sizes & lays out the update indicator responsively within `maxWidth`:
    /// wide panels display the full translucent pill (`↑ vX.Y.Z`); narrow panels switch cleanly to
    /// a frameless 15pt icon immediately beside the Niche title with zero pill border clutter.
    func layoutWithin(origin: NSPoint, maxWidth: CGFloat) {
        guard let banner else { return }
        let mode = Self.displayMode(for: banner.tagName, availableWidth: maxWidth)
        let modeChanged = (mode != currentDisplayMode)
        currentDisplayMode = mode

        switch mode {
        case .fullPill:
            let pillH: CGFloat = 18
            let textW = ceil((banner.tagName as NSString).size(withAttributes: [.font: Self.labelFont]).width)
            let fullW = Self.fullPillWidth(for: banner.tagName)
            label.stringValue = banner.tagName
            label.isHidden = false
            layer?.cornerRadius = 9
            frame = NSRect(x: origin.x, y: origin.y, width: fullW, height: pillH)
            iconView.frame = NSRect(x: 4, y: 3, width: 12, height: 12)
            // Account for NSTextFieldCell's 2pt horizontal inset on each side so visual text starts at x=18 without clipping
            label.frame = NSRect(x: 16, y: 2, width: textW + 6, height: 14)
        case .framelessIcon:
            let hitW = max(16, min(20, maxWidth))
            let hitH: CGFloat = 20
            label.isHidden = true
            layer?.cornerRadius = 6
            frame = NSRect(x: origin.x, y: origin.y - 1, width: hitW, height: hitH)
            let iconSide: CGFloat = 16
            iconView.frame = NSRect(
                x: (hitW - iconSide) / 2,
                y: (hitH - iconSide) / 2,
                width: iconSide,
                height: iconSide
            )
        }
        if modeChanged {
            refreshSymbolForCurrentMode()
        }
        applyVisualStyle()
    }

    func refreshLocalization() {
        refreshContent()
    }

    private func refreshContent() {
        guard let banner else { return }
        refreshSymbolForCurrentMode()
        let desc = banner.isReadyToInstall
            ? L10n.t("新版本 \(banner.tagName) 已就绪 · 点击重启更新（右键暂不提示）", "\(banner.tagName) ready · Click to restart & update (Right-click to snooze)")
            : L10n.t("发现新版本 \(banner.tagName) · 点击查看并确认更新（右键暂不提示）", "Update \(banner.tagName) available · Click to review & update (Right-click to snooze)")
        toolTip = desc
        setAccessibilityLabel(desc)
        applyVisualStyle()
    }

    private func refreshSymbolForCurrentMode() {
        guard let banner else { return }
        let symbolName = banner.isReadyToInstall ? "arrow.clockwise.circle.fill" : "arrow.up.circle.fill"
        let ptSize: CGFloat = (currentDisplayMode == .framelessIcon) ? 15.0 : 10.5
        let weight: NSFont.Weight = (currentDisplayMode == .framelessIcon) ? .medium : .semibold
        let cfg = NSImage.SymbolConfiguration(pointSize: ptSize, weight: weight)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: banner.tagName)?
            .withSymbolConfiguration(cfg)
    }

    private func applyVisualStyle() {
        let isDarkInkBackdrop: Bool = {
            var bright = false
            effectiveAppearance.performAsCurrentDrawingAppearance {
                if let rgb = self.palette.primaryInk.usingColorSpace(.sRGB) {
                    bright = (0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent) > 0.55
                } else {
                    bright = self.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                }
            }
            return bright
        }()
        let isReady = banner?.isReadyToInstall == true

        let accentInk: NSColor = {
            if isDarkInkBackdrop {
                return isReady
                    ? NSColor(srgbRed: 0.44, green: 0.92, blue: 0.72, alpha: 0.98)
                    : NSColor(srgbRed: 0.45, green: 0.74, blue: 1.0, alpha: 0.98)
            }
            return isReady
                ? NSColor(srgbRed: 0.06, green: 0.54, blue: 0.36, alpha: 1.0)
                : NSColor(srgbRed: 0.0, green: 0.478, blue: 1.0, alpha: 1.0)
        }()

        effectiveAppearance.performAsCurrentDrawingAppearance {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            switch self.currentDisplayMode {
            case .fullPill:
                let fillAlpha: CGFloat = isDarkInkBackdrop ? (self.hovered ? 0.32 : 0.22) : (self.hovered ? 0.20 : 0.13)
                let borderAlpha: CGFloat = isDarkInkBackdrop ? (self.hovered ? 0.55 : 0.38) : (self.hovered ? 0.42 : 0.28)
                let fillColor: NSColor = isReady
                    ? NSColor(srgbRed: 0.12, green: 0.70, blue: 0.48, alpha: fillAlpha)
                    : NSColor(srgbRed: 0.0, green: 0.478, blue: 1.0, alpha: fillAlpha)
                let borderColor: NSColor = isReady
                    ? NSColor(srgbRed: 0.12, green: 0.70, blue: 0.48, alpha: borderAlpha)
                    : NSColor(srgbRed: 0.0, green: 0.478, blue: 1.0, alpha: borderAlpha)
                self.layer?.backgroundColor = fillColor.cgColor
                self.layer?.borderWidth = 0.75
                self.layer?.borderColor = borderColor.cgColor
            case .framelessIcon:
                self.layer?.backgroundColor = self.hovered
                    ? self.palette.hoverPillColor.cgColor
                    : NSColor.clear.cgColor
                self.layer?.borderWidth = 0
                self.layer?.borderColor = NSColor.clear.cgColor
            }
            CATransaction.commit()
        }
        iconView.contentTintColor = accentInk
        label.textColor = accentInk
    }
}

/// Pure, deterministic layout & prefix-fitting engine for the Alcove "System · Input Method" pill bar.
/// Handles multi-column adaptive wrapping (never crushing pills into unreadable slivers) and smart
/// leading-character truncation across 3-col, 4-col, 5-col, 1-Row, and List widths.
enum InputSourcePillLayout {
    static let pillHeight: CGFloat = 28
    static let horizontalGap: CGFloat = 6
    static let verticalGap: CGFloat = 5
    static let minGridPillWidth: CGFloat = 52
    static let minIconOnlyPillWidth: CGFloat = 30

    /// Computes pill frames relative to `(originX: padX, originY: startY)` and returns `(frames, endY)`.
    static func layoutFrames(
        count: Int,
        startY: CGFloat,
        padX: CGFloat,
        availableWidth: CGFloat,
        fullWidth: Bool,
        iconOnly: Bool = false
    ) -> (frames: [NSRect], endY: CGFloat) {
        guard count > 0 else { return ([], startY) }
        if fullWidth && !iconOnly {
            var frames: [NSRect] = []
            frames.reserveCapacity(count)
            var y = startY
            for _ in 0..<count {
                frames.append(NSRect(x: padX, y: y, width: availableWidth, height: pillHeight))
                y += pillHeight + verticalGap
            }
            return (frames, y)
        }

        let gap: CGFloat = iconOnly ? 5 : horizontalGap
        let minPillW: CGFloat = iconOnly ? minIconOnlyPillWidth : minGridPillWidth
        let maxPerRow = max(1, Int(floor((availableWidth + gap) / (minPillW + gap))))
        let rowCount = Int(ceil(Double(count) / Double(maxPerRow)))
        // Distribute evenly across rows (e.g. 4 pills across 2 rows -> 2 + 2 instead of 3 + 1!)
        let basePerRow = count / rowCount
        let extraRows = count % rowCount

        var frames: [NSRect] = []
        frames.reserveCapacity(count)
        var y = startY
        for r in 0..<rowCount {
            let itemsInRow = basePerRow + (r < extraRows ? 1 : 0)
            let pillW = floor((availableWidth - CGFloat(itemsInRow - 1) * gap) / CGFloat(itemsInRow))
            for c in 0..<itemsInRow {
                let x = padX + CGFloat(c) * (pillW + gap)
                frames.append(NSRect(x: x, y: y, width: pillW, height: pillHeight))
            }
            y += pillHeight + verticalGap
        }
        return (frames, y)
    }

    /// Adaptively fits an input source's localized name inside `maxWidth`:
    /// - Shows the full name when it fits cleanly.
    /// - Otherwise shows as many leading characters as fit + `…` (when >= 2 chars fit before `…`).
    /// - On ultra-narrow pills (e.g. 3 cols × 3 IMEs) where `…` would cut a 2-char distinguishing prefix
    ///   down to 1 char, shows the clean leading prefix without wasting space on `…` (full name is always
    ///   shown in tooltip & footer hover).
    /// - Returns `nil` when `maxWidth` cannot fit even a single character (icon-only fallback).
    static func fittedLabel(for fullName: String, font: NSFont, maxWidth: CGFloat) -> String? {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, maxWidth >= 10 else { return nil }

        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        func measuredWidth(_ s: String) -> CGFloat {
            ceil((s as NSString).size(withAttributes: attrs).width)
        }

        if measuredWidth(trimmed) <= maxWidth {
            return trimmed
        }

        let chars = Array(trimmed)
        let ellipsis = "…"

        // Try longest prefix + `…`
        var bestEllipsisPrefixCount = 0
        for len in stride(from: chars.count - 1, through: 1, by: -1) {
            let cand = String(chars[0..<len]).trimmingCharacters(in: .whitespaces) + ellipsis
            if measuredWidth(cand) <= maxWidth {
                bestEllipsisPrefixCount = len
                break
            }
        }
        if bestEllipsisPrefixCount >= 2 {
            return String(chars[0..<bestEllipsisPrefixCount]).trimmingCharacters(in: .whitespaces) + ellipsis
        }

        // Tight pill (e.g. 3-col × 3 IMEs): prefer 2+ crisp leading chars ("简体" / "微信" / "ABC")
        // over a cramped 1-char "简…"
        for len in stride(from: chars.count - 1, through: 1, by: -1) {
            let cand = String(chars[0..<len]).trimmingCharacters(in: .whitespaces)
            if !cand.isEmpty && measuredWidth(cand) <= maxWidth {
                return cand
            }
        }
        return nil
    }
}

/// Interactive native-icon + adaptive-label input source pill for the Alcove "System · Input Method" bar.
@MainActor
private final class InputSourcePillView: NSView {
    override var isFlipped: Bool { true }

    private let source: InputSourceInfo
    private let palette: AlcoveLegibilityPalette
    private let fullWidth: Bool
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let checkView = NSImageView()
    private var trackingRef: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false

    var onSelect: ((String) -> Void)?
    var onHoverChanged: ((InputSourceInfo?) -> Void)?

    init(
        source: InputSourceInfo,
        icon: NSImage?,
        fullWidth: Bool,
        iconOnly: Bool = false,
        palette: AlcoveLegibilityPalette,
        frame: NSRect
    ) {
        self.source = source
        self.fullWidth = fullWidth
        self.palette = palette
        super.init(frame: frame)

        wantsLayer = true
        layer?.cornerRadius = 8.5
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        toolTip = source.localizedName
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(source.localizedName)
        setAccessibilitySelected(source.isSelected)

        let hasIcon = (icon != nil)
        let font = NSFont.systemFont(
            ofSize: fullWidth ? 11.5 : (frame.width >= 88 ? 11.5 : (frame.width >= 70 ? 11.0 : 10.5)),
            weight: source.isSelected ? .semibold : .medium
        )
        let textColor: NSColor = source.isSelected ? .white : palette.primaryInk

        titleLabel.font = font
        titleLabel.textColor = textColor
        titleLabel.isEditable = false
        titleLabel.isBezeled = false
        titleLabel.drawsBackground = false
        titleLabel.lineBreakMode = .byClipping
        if !source.isSelected && palette.usesTextHalo {
            titleLabel.wantsLayer = true
            let s = NSShadow()
            s.shadowColor = palette.haloShadowColor
            s.shadowBlurRadius = palette.haloBlurRadius
            s.shadowOffset = NSSize(width: 0, height: -0.5)
            titleLabel.shadow = s
        }

        if let icon {
            let copy = (icon.copy() as? NSImage) ?? icon
            iconView.image = copy
            iconView.imageScaling = .scaleProportionallyDown
            if copy.isTemplate {
                iconView.contentTintColor = textColor
            }
            addSubview(iconView)
        }

        // NSTextFieldCell reserves ~2pt horizontal inset on each side and draws ascender-top
        // inside its cell box (leaving ~3pt descender/leading space below the baseline).
        // Compensate both X padding and +1.5pt optical Y offset so text aligns dead-center with the icon.
        let cellInsetX: CGFloat = 2
        let opticalTextOffsetY: CGFloat = 1.5
        let isWideNativeBadge: Bool = {
            guard let icon, icon.size.height > 0 else { return false }
            return (icon.size.width / icon.size.height) > 1.15
        }()

        if iconOnly {
            if hasIcon {
                let iconSide: CGFloat = frame.width >= 34 ? 20 : 18
                let iconW: CGFloat = isWideNativeBadge ? (frame.width >= 34 ? 21 : 19) : iconSide
                let iconH: CGFloat = isWideNativeBadge ? (frame.width >= 34 ? 15.5 : 14) : iconSide
                iconView.frame = NSRect(
                    x: round((frame.width - iconW) / 2),
                    y: round((frame.height - iconH) / 2),
                    width: iconW,
                    height: iconH
                )
            } else {
                // Fallback when an unrecognized input source provides no icon in Icons Only mode
                titleLabel.stringValue = source.shortBadge
                titleLabel.alignment = .center
                let labelH = max(15, ceil(titleLabel.fittingSize.height))
                titleLabel.frame = NSRect(
                    x: 2,
                    y: (frame.height - labelH) / 2 + opticalTextOffsetY,
                    width: max(10, frame.width - 4),
                    height: labelH
                )
                addSubview(titleLabel)
            }
        } else if fullWidth {
            let padLeft: CGFloat = 8
            let iconSide: CGFloat = 21
            let iconW: CGFloat = isWideNativeBadge ? 22 : iconSide
            let iconH: CGFloat = isWideNativeBadge ? 16 : iconSide
            let gap: CGFloat = isWideNativeBadge ? 7 : 5.5
            let rightReserve: CGFloat = source.isSelected ? 24 : 10
            let textX = hasIcon ? (padLeft + iconW + gap) : padLeft
            let textAvailW = max(0, frame.width - textX - rightReserve)

            if hasIcon {
                iconView.frame = NSRect(x: padLeft, y: (frame.height - iconH) / 2, width: iconW, height: iconH)
            }
            if let fitted = InputSourcePillLayout.fittedLabel(for: source.localizedName, font: font, maxWidth: textAvailW) {
                titleLabel.stringValue = fitted
                titleLabel.alignment = .left
                let labelH = max(15, ceil(titleLabel.fittingSize.height))
                titleLabel.frame = NSRect(
                    x: textX - cellInsetX,
                    y: (frame.height - labelH) / 2 + opticalTextOffsetY,
                    width: textAvailW + cellInsetX * 2,
                    height: labelH
                )
                addSubview(titleLabel)
            }
            if source.isSelected {
                let cfg = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .bold)
                checkView.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
                checkView.contentTintColor = .white
                checkView.frame = NSRect(x: frame.width - 20, y: (frame.height - 12) / 2, width: 12, height: 12)
                addSubview(checkView)
            }
        } else {
            let padX: CGFloat = frame.width >= 90 ? 8 : (frame.width >= 64 ? 5 : 4)
            let iconSide: CGFloat = frame.width >= 66 ? 20 : 18
            let iconW: CGFloat = isWideNativeBadge ? (frame.width >= 66 ? 21 : 19) : iconSide
            let iconH: CGFloat = isWideNativeBadge ? (frame.width >= 66 ? 15.5 : 14) : iconSide
            let gap: CGFloat = isWideNativeBadge
                ? (frame.width >= 76 ? 5 : 4)
                : (frame.width >= 76 ? 3.5 : 3)
            let availTextW = frame.width - padX * 2 - (hasIcon ? (iconW + gap) : 0)
            let fitted = InputSourcePillLayout.fittedLabel(for: source.localizedName, font: font, maxWidth: availTextW)
                ?? (hasIcon ? nil : source.shortBadge)

            if let fitted {
                let glyphW = min(availTextW, ceil((fitted as NSString).size(withAttributes: [.font: font]).width))
                let groupW = (hasIcon ? (iconW + gap) : 0) + glyphW
                let startX = max(padX, floor((frame.width - groupW) / 2))
                if hasIcon {
                    iconView.frame = NSRect(x: startX, y: (frame.height - iconH) / 2, width: iconW, height: iconH)
                }
                let textX = hasIcon ? (startX + iconW + gap) : startX
                titleLabel.stringValue = fitted
                titleLabel.alignment = .left
                let labelH = max(15, ceil(titleLabel.fittingSize.height))
                titleLabel.frame = NSRect(
                    x: textX - cellInsetX,
                    y: (frame.height - labelH) / 2 + opticalTextOffsetY,
                    width: max(10, glyphW) + cellInsetX * 2,
                    height: labelH
                )
                addSubview(titleLabel)
            } else if hasIcon {
                iconView.frame = NSRect(
                    x: (frame.width - iconW) / 2,
                    y: (frame.height - iconH) / 2,
                    width: iconW,
                    height: iconH
                )
            }
        }

        updateBackground()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(convert(point, from: superview)) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingRef { removeTrackingArea(trackingRef) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateBackground()
        onHoverChanged?(source)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateBackground()
        onHoverChanged?(nil)
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        updateBackground()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isPressed else { return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        if isHovered != inside {
            isHovered = inside
            updateBackground()
        }
    }

    override func mouseUp(with event: NSEvent) {
        let wasPressed = isPressed
        isPressed = false
        updateBackground()
        guard wasPressed, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onSelect?(source.id)
    }

    override func accessibilityPerformPress() -> Bool {
        onSelect?(source.id)
        return true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackground()
    }

    private func updateBackground() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if self.source.isSelected {
                let base = NSColor.controlAccentColor
                let fill: NSColor
                if self.isPressed {
                    fill = base.blended(withFraction: 0.14, of: .black) ?? base
                } else if self.isHovered {
                    fill = base.blended(withFraction: 0.10, of: .white) ?? base
                } else {
                    fill = base
                }
                self.layer?.backgroundColor = fill.cgColor
            } else {
                let fill: NSColor
                if self.isPressed {
                    fill = self.palette.hoverPillColor.withAlphaComponent(min(1.0, self.palette.hoverPillColor.alphaComponent * 1.4))
                } else if self.isHovered {
                    fill = self.palette.hoverPillColor
                } else {
                    fill = self.palette.subtleWellColor
                }
                self.layer?.backgroundColor = fill.cgColor
            }
        }
    }
}

/// Clean floating ghost icon tracking the cursor smoothly during drag-and-drop
/// (no heavy opaque box — just the crisp icon with a subtle shadow).
@MainActor
private final class DragGhostWindow: NSPanel {
    private let imageView = NSImageView()

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 38, height: 38),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        ignoresMouseEvents = true
        hasShadow = true

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 38, height: 38))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor

        imageView.frame = NSRect(x: 4, y: 4, width: 30, height: 30)
        imageView.imageScaling = .scaleProportionallyDown
        container.addSubview(imageView)
        contentView = container
    }

    func show(icon: NSImage, at screenPoint: CGPoint, reduceMotion: Bool = false) {
        imageView.image = icon
        imageView.contentTintColor = icon.isTemplate ? NSColor.labelColor.withAlphaComponent(0.95) : nil
        move(to: screenPoint)
        if reduceMotion {
            alphaValue = 0.94
            orderFrontRegardless()
            return
        }
        alphaValue = 0.0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.09
            self.animator().alphaValue = 0.94
        }
    }

    func move(to screenPoint: CGPoint) {
        setFrameOrigin(CGPoint(x: screenPoint.x - 19, y: screenPoint.y - 19))
    }

    func dismiss(reduceMotion: Bool = false) {
        if reduceMotion {
            alphaValue = 0.0
            orderOut(nil)
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.10
            self.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.orderOut(nil)
            }
        })
    }
}

/// Cardless, airy interactive icon tile (grid) or clean row (list) floating directly on Liquid Glass.
/// Zero borders or boxes at rest; a translucent highlight on hover.
@MainActor
final class NicheItemTileView: NSView {
    let item: MenuBarItem
    let sourceGroupID: UUID?
    let isFromHiddenZone: Bool
    let isListMode: Bool
    private let palette: AlcoveLegibilityPalette

    var onLeftClick: ((MenuBarItem, NicheItemTileView) -> Void)?
    var onRightClickAction: ((MenuBarItem, NicheItemTileView) -> Void)?
    var onManagementMenu: ((MenuBarItem, UUID?, NSEvent, NSView) -> Void)?
    var onHoverChanged: ((MenuBarItem?, NicheItemTileView) -> Void)?
    var onDragBegan: ((NicheItemTileView, CGPoint) -> Void)?
    var onDragMoved: ((NicheItemTileView, CGPoint) -> Void)?
    var onDragEnded: ((NicheItemTileView, CGPoint) -> Void)?

    private var trackingAreaRef: NSTrackingArea?
    private(set) var isHovered = false
    private var isDropHighlighted = false
    private var mouseDownScreenPoint: CGPoint?
    private var didStartDrag = false

    private let iconView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let warnDot = NSView()
    private var badgePillView: NSView?
    private(set) var lastClickModifiers: NSEvent.ModifierFlags = []

    init(
        item: MenuBarItem,
        icon: NSImage,
        sourceGroupID: UUID?,
        isFromHiddenZone: Bool,
        isListMode: Bool,
        palette: AlcoveLegibilityPalette,
        iconSpacing: IconSpacingStyle = .standard,
        badgeText: String? = nil,
        frame: NSRect
    ) {
        self.item = item
        self.sourceGroupID = sourceGroupID
        self.isFromHiddenZone = isFromHiddenZone
        self.isListMode = isListMode
        self.palette = palette
        super.init(frame: frame)

        wantsLayer = true
        layer?.cornerRadius = isListMode ? 8 : iconSpacing.tileCornerRadius
        layer?.borderWidth = 0
        toolTip = item.displayLabel
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(item.displayLabel)

        iconView.image = icon
        iconView.imageScaling = .scaleProportionallyDown
        let isTemplateGlyph = icon.isTemplate
        iconView.contentTintColor = isTemplateGlyph ? palette.primaryInk : nil
        if isTemplateGlyph && palette.usesTextHalo {
            iconView.wantsLayer = true
            let s = NSShadow()
            s.shadowColor = palette.haloShadowColor
            s.shadowBlurRadius = palette.haloBlurRadius
            s.shadowOffset = NSSize(width: 0, height: -0.5)
            iconView.shadow = s
        }
        addSubview(iconView)

        if isListMode {
            let sideW: CGFloat = 22
            let sideH: CGFloat = isTemplateGlyph ? 18 : 22
            iconView.frame = NSRect(x: 9, y: (frame.height - sideH) / 2, width: sideW, height: sideH)

            nameLabel.stringValue = item.displayLabel
            nameLabel.font = NSFont.systemFont(ofSize: 12.5, weight: palette.usesTextHalo ? .medium : .regular)
            nameLabel.textColor = palette.primaryInk
            nameLabel.lineBreakMode = .byTruncatingTail
            nameLabel.frame = NSRect(x: 38, y: (frame.height - 16) / 2, width: frame.width - 54, height: 16)
            if palette.usesTextHalo {
                nameLabel.wantsLayer = true
                let s = NSShadow()
                s.shadowColor = palette.haloShadowColor
                s.shadowBlurRadius = palette.haloBlurRadius
                s.shadowOffset = NSSize(width: 0, height: -0.5)
                nameLabel.shadow = s
            }
            addSubview(nameLabel)

            if item.isOutsideApplications {
                warnDot.wantsLayer = true
                warnDot.layer?.backgroundColor = NSColor.systemOrange.cgColor
                warnDot.layer?.cornerRadius = 3
                warnDot.frame = NSRect(x: frame.width - 14, y: (frame.height - 6) / 2, width: 6, height: 6)
                warnDot.toolTip = L10n.t("位于 /Applications 之外，macOS 27 可能限制隐藏", "Located outside /Applications — macOS 27 may restrict hiding")
                addSubview(warnDot)
            }
        } else {
            let iconSide: CGFloat = {
                switch iconSpacing {
                case .tight: return 28
                case .compact: return 29
                case .standard: return 30
                }
            }()
            let boxW: CGFloat = isTemplateGlyph ? min(26, iconSide - 2) : iconSide
            let boxH: CGFloat = isTemplateGlyph ? 20 : iconSide
            iconView.frame = NSRect(x: (frame.width - boxW) / 2, y: (frame.height - boxH) / 2, width: boxW, height: boxH)
        }

        if let badgeText, !badgeText.isEmpty {
            let pill = makeBadgePill(text: badgeText)
            if isListMode {
                let rightReserve: CGFloat = item.isOutsideApplications ? 20 : 8
                pill.frame.origin = NSPoint(
                    x: frame.width - pill.frame.width - rightReserve,
                    y: (frame.height - pill.frame.height) / 2
                )
                // Narrow app name so long names never collide with the red badge pill
                nameLabel.frame.size.width = max(20, pill.frame.minX - nameLabel.frame.minX - 6)
            } else {
                // Crisp macOS red badge tucked at top-right corner of the icon (non-flipped AppKit Y: top is maxY)
                let px = min(frame.width - pill.frame.width - 1, iconView.frame.maxX - pill.frame.width * 0.55)
                let py = max(1, min(frame.height - pill.frame.height - 1, iconView.frame.maxY - pill.frame.height + 2))
                pill.frame.origin = NSPoint(x: max(1, px), y: py)
            }
            addSubview(pill)
            badgePillView = pill
        }

        updateVisualAppearance()
    }

    private func makeBadgePill(text: String) -> NSView {
        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .bold)
        lbl.textColor = .white
        lbl.alignment = .center
        lbl.sizeToFit()
        let h: CGFloat = 13
        let w: CGFloat = max(h, ceil(lbl.frame.width) + 7)
        let pill = NSView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        pill.wantsLayer = true
        pill.layer?.backgroundColor = NSColor.systemRed.cgColor
        pill.layer?.cornerRadius = h / 2
        pill.layer?.borderWidth = 0.75
        pill.layer?.borderColor = NSColor.white.withAlphaComponent(0.38).cgColor
        lbl.frame = NSRect(x: 0, y: 1.0, width: w, height: h - 2)
        pill.addSubview(lbl)
        return pill
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func setDropHighlighted(_ highlighted: Bool) {
        guard isDropHighlighted != highlighted else { return }
        isDropHighlighted = highlighted
        updateVisualAppearance()
    }

    func setHovered(_ hovered: Bool) {
        guard isHovered != hovered else { return }
        isHovered = hovered
        updateVisualAppearance()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        // `.inVisibleRect` clips tracking strictly to the NSScrollView visible viewport
        // so scrolled-off rows never accumulate phantom hover pills.
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateVisualAppearance()
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true)
        onHoverChanged?(item, self)
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(false)
        onHoverChanged?(nil, self)
    }

    private var pendingRightClick = false
    var isTrackingClick: Bool { mouseDownScreenPoint != nil || pendingRightClick }

    func cancelTracking() {
        mouseDownScreenPoint = nil
        didStartDrag = false
        pendingRightClick = false
        alphaValue = 1.0
    }

    // The image, label and warning dot are decoration. Route both buttons to the tile.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var iconFrame: CGRect { iconView.frame }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            rightMouseDown(with: event)
            return
        }
        mouseDownScreenPoint = window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        let current = window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        guard let start = mouseDownScreenPoint else { return }
        let dist = hypot(current.x - start.x, current.y - start.y)
        if !didStartDrag && dist >= 5.5 {
            didStartDrag = true
            alphaValue = 0.38
            onDragBegan?(self, current)
        } else if didStartDrag {
            onDragMoved?(self, current)
        }
    }

    override func mouseUp(with event: NSEvent) {
        if didStartDrag {
            let current = window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
            alphaValue = 1.0
            didStartDrag = false
            mouseDownScreenPoint = nil
            pendingRightClick = false
            onDragEnded?(self, current)
            return
        }
        if pendingRightClick {
            rightMouseUp(with: event)
            return
        }
        guard mouseDownScreenPoint != nil else { return }
        mouseDownScreenPoint = nil
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            lastClickModifiers = event.modifierFlags.intersection([.option, .shift])
            onLeftClick?(item, self)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard let onLeftClick else { return false }
        lastClickModifiers = []
        onLeftClick(item, self)
        return true
    }

    override func accessibilityPerformShowMenu() -> Bool {
        guard let onRightClickAction else { return false }
        lastClickModifiers = []
        onRightClickAction(item, self)
        return true
    }

    override func rightMouseDown(with event: NSEvent) {
        // Never allow right-click to hijack or deadlock an active left-button press/drag
        guard !didStartDrag, mouseDownScreenPoint == nil else { return }
        pendingRightClick = !event.modifierFlags.contains(.option)
        if !pendingRightClick {
            onManagementMenu?(item, sourceGroupID, event, self)
        }
    }

    override func rightMouseUp(with event: NSEvent) {
        guard pendingRightClick else { return }
        pendingRightClick = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            lastClickModifiers = event.modifierFlags.intersection([.shift])
            onRightClickAction?(item, self)
        }
    }

    private func updateVisualAppearance() {
        guard let layer else { return }
        if isDropHighlighted {
            layer.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor
            layer.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.75).cgColor
            layer.borderWidth = 1.25
        } else if isHovered {
            layer.backgroundColor = palette.hoverPillColor.cgColor
            layer.borderColor = NSColor.clear.cgColor
            layer.borderWidth = 0
        } else {
            // Completely cardless at rest — icons float cleanly on Liquid Glass
            layer.backgroundColor = NSColor.clear.cgColor
            layer.borderColor = NSColor.clear.cgColor
            layer.borderWidth = 0
        }
    }
}

/// Pure geometry helper for real-time drag-reorder slot calculation in both Grid and List modes.
/// Computing slot indices strictly from fixed grid/row coordinates avoids oscillation while sibling tiles animate.
struct DragReorderLayout: Equatable, Sendable {
    let cols: Int
    let contentWidth: CGFloat
    let startY: CGFloat
    let offsetX: CGFloat
    let tileH: CGFloat
    let gap: CGFloat
    let rowGap: CGFloat
    let fixedTileW: CGFloat?
    let isListMode: Bool

    static let listRowHeight: CGFloat = 26
    static let listRowStep: CGFloat = 28

    init(
        cols: Int,
        contentWidth: CGFloat,
        startY: CGFloat,
        offsetX: CGFloat,
        tileH: CGFloat,
        gap: CGFloat,
        rowGap: CGFloat = AlcoveViewController.BodyLayout.rowGap,
        fixedTileW: CGFloat? = nil,
        isListMode: Bool
    ) {
        self.cols = cols
        self.contentWidth = contentWidth
        self.startY = startY
        self.offsetX = offsetX
        self.tileH = tileH
        self.gap = gap
        self.rowGap = rowGap
        self.fixedTileW = fixedTileW
        self.isListMode = isListMode
    }

    var actualTileWidth: CGFloat {
        if isListMode { return contentWidth }
        if let fixedTileW { return fixedTileW }
        return floor((contentWidth - CGFloat(max(cols - 1, 0)) * gap) / CGFloat(max(cols, 1)))
    }

    func slotFrame(at index: Int) -> NSRect {
        let safeIdx = max(0, index)
        if isListMode {
            return NSRect(
                x: offsetX,
                y: startY + CGFloat(safeIdx) * Self.listRowStep,
                width: contentWidth,
                height: Self.listRowHeight
            )
        }
        let safeCols = max(cols, 1)
        let row = safeIdx / safeCols
        let col = safeIdx % safeCols
        let tw = actualTileWidth
        return NSRect(
            x: offsetX + CGFloat(col) * (tw + gap),
            y: startY + CGFloat(row) * (tileH + rowGap),
            width: tw,
            height: tileH
        )
    }

    func contentEndY(forSlotCount count: Int) -> CGFloat {
        guard count > 0 else { return startY }
        if isListMode {
            return startY + CGFloat(count) * Self.listRowStep
        }
        let safeCols = max(cols, 1)
        let rows = Int(ceil(Double(count) / Double(safeCols)))
        return startY + CGFloat(rows) * tileH + CGFloat(max(0, rows - 1)) * rowGap
    }

    /// Maps a local pointer inside the group container to the vacated slot index in `0...itemCountExcludingDragged`.
    func targetSlotIndex(at localPoint: CGPoint, itemCountExcludingDragged otherCount: Int) -> Int {
        guard otherCount > 0 else { return 0 }
        if isListMode {
            let relY = localPoint.y - startY
            let row = Int(floor(relY / Self.listRowStep))
            return min(max(0, row), otherCount)
        }
        let safeCols = max(cols, 1)
        let rowStep = tileH + rowGap
        let colStep = actualTileWidth + gap
        let relY = localPoint.y - startY
        let relX = localPoint.x - offsetX
        let row = max(0, Int(floor((relY + rowGap * 0.5) / max(rowStep, 1))))
        let col = min(safeCols - 1, max(0, Int(floor((relX + gap * 0.5) / max(colStep, 1)))))
        return min(max(0, row * safeCols + col), otherCount)
    }

    /// Returns the live key to insert *before* (or `nil` to append at the end) so dragging from ANY
    /// slot to ANY slot (including forward-by-1: `[A, B, C]` 0→1 => `[B, A, C]`) is exact & bijective.
    static func insertionAnchorKey(forTargetSlot targetSlot: Int, otherLiveKeys: [String]) -> String? {
        guard targetSlot >= 0, targetSlot < otherLiveKeys.count else { return nil }
        return otherLiveKeys[targetSlot]
    }
}

/// Subtle translucent dashed slot indicator showing the exact vacated space during live drag reordering.
@MainActor
private final class DragSlotPlaceholderView: NSView {
    private let dashedBorder = CAShapeLayer()
    private let isListMode: Bool

    init(isListMode: Bool) {
        self.isListMode = isListMode
        super.init(frame: .zero)
        wantsLayer = true
        let radius: CGFloat = isListMode ? 8 : 11
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.11).cgColor

        dashedBorder.fillColor = nil
        dashedBorder.lineWidth = 1.25
        dashedBorder.lineDashPattern = [4, 3]
        dashedBorder.lineCap = .round
        layer?.addSublayer(dashedBorder)
        isHidden = true
        alphaValue = 0.0
        updateStroke()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        updateStroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateStroke()
    }

    private func updateStroke() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let inset = bounds.insetBy(dx: 0.75, dy: 0.75)
        let radius: CGFloat = isListMode ? 8 : 11
        dashedBorder.frame = bounds
        dashedBorder.path = CGPath(
            roundedRect: inset,
            cornerWidth: min(radius, inset.width / 2),
            cornerHeight: min(radius, inset.height / 2),
            transform: nil
        )
        dashedBorder.strokeColor = NSColor.controlAccentColor.withAlphaComponent(0.55).cgColor
        CATransaction.commit()
    }
}

/// Group container box that supports live animated slot-reflow previews and highlights when hovered.
@MainActor
private final class AlcoveGroupContainerView: FlippedView {
    let groupID: UUID
    let layoutSpec: DragReorderLayout
    var tiles: [NicheItemTileView] = []
    var emptyHintView: NSView?
    var baseFrame: NSRect = .zero
    var layoutFrame: NSRect = .zero

    private let placeholderView: DragSlotPlaceholderView
    private var isTargeted = false
    private var hasShownPlaceholder = false

    init(groupID: UUID, layoutSpec: DragReorderLayout, frame: NSRect) {
        self.groupID = groupID
        self.layoutSpec = layoutSpec
        self.placeholderView = DragSlotPlaceholderView(isListMode: layoutSpec.isListMode)
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        addSubview(placeholderView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func setTargeted(_ targeted: Bool) {
        guard isTargeted != targeted else { return }
        isTargeted = targeted
        layer?.backgroundColor = targeted
            ? NSColor.controlAccentColor.withAlphaComponent(0.085).cgColor
            : NSColor.clear.cgColor
        layer?.borderWidth = targeted ? 1.0 : 0.0
        layer?.borderColor = targeted
            ? NSColor.controlAccentColor.withAlphaComponent(0.45).cgColor
            : NSColor.clear.cgColor
    }

    /// Animates sibling tiles to open up an empty slot at `placeholderIndex` (or compacts cleanly when `nil`)
    /// and returns the container height required for this preview state.
    func applyLiveReorderPreview(
        excluding draggedTile: NicheItemTileView?,
        placeholderIndex: Int?,
        animated: Bool
    ) -> CGFloat {
        let otherTiles = tiles.filter { $0 !== draggedTile }
        let slotCount = otherTiles.count + (placeholderIndex != nil ? 1 : 0)

        let applyBlock = {
            if let placeholderIndex {
                let rawFrame = self.layoutSpec.slotFrame(at: placeholderIndex)
                let slotFrame = self.layoutSpec.isListMode
                    ? rawFrame.insetBy(dx: 1, dy: 1)
                    : rawFrame.insetBy(dx: 2, dy: 1)
                self.placeholderView.isHidden = false
                if !self.hasShownPlaceholder || !animated {
                    self.placeholderView.frame = slotFrame
                    self.hasShownPlaceholder = true
                } else {
                    self.placeholderView.animator().frame = slotFrame
                }
                if animated {
                    self.placeholderView.animator().alphaValue = 1.0
                } else {
                    self.placeholderView.alphaValue = 1.0
                }
            } else {
                self.hasShownPlaceholder = false
                if animated {
                    self.placeholderView.animator().alphaValue = 0.0
                } else {
                    self.placeholderView.alphaValue = 0.0
                    self.placeholderView.isHidden = true
                }
            }

            if let emptyHintView = self.emptyHintView {
                let hideEmpty = placeholderIndex != nil
                if animated {
                    emptyHintView.animator().alphaValue = hideEmpty ? 0.0 : 1.0
                } else {
                    emptyHintView.alphaValue = hideEmpty ? 0.0 : 1.0
                }
            }

            for (idx, tile) in otherTiles.enumerated() {
                let visualSlot: Int
                if let pIdx = placeholderIndex, idx >= pIdx {
                    visualSlot = idx + 1
                } else {
                    visualSlot = idx
                }
                let targetFrame = self.layoutSpec.slotFrame(at: visualSlot)
                if animated {
                    tile.animator().frame = targetFrame
                } else {
                    tile.frame = targetFrame
                }
            }
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                ctx.allowsImplicitAnimation = true
                applyBlock()
            }
        } else {
            applyBlock()
        }

        if slotCount == 0 {
            return max(baseFrame.height, layoutSpec.startY + 44)
        }
        // Never shrink a group container below `baseFrame.height` mid-drag; shrinking an upper
        // group would pull lower groups upward out from under the cursor and cause oscillation.
        return max(baseFrame.height, layoutSpec.contentEndY(forSlotCount: slotCount) + 2)
    }

    func hidePlaceholderImmediately() {
        hasShownPlaceholder = false
        placeholderView.alphaValue = 0.0
        placeholderView.isHidden = true
        emptyHintView?.alphaValue = 1.0
    }
}

/// Bottom "Shown in Menu Bar" container: acts as BOTH a live-reordering section synced to the real
/// macOS top menu bar AND a natural drag-to-release target for tucked icons.
@MainActor
private final class MainBarDropContainerView: FlippedView {
    var layoutSpec: DragReorderLayout?
    var tiles: [NicheItemTileView] = []
    var baseFrame: NSRect = .zero
    var layoutFrame: NSRect = .zero

    private var placeholderView: DragSlotPlaceholderView?
    private var hasShownPlaceholder = false
    private var isTargeted = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func configurePlaceholder(isListMode: Bool) {
        placeholderView?.removeFromSuperview()
        let pv = DragSlotPlaceholderView(isListMode: isListMode)
        addSubview(pv, positioned: .below, relativeTo: subviews.first)
        placeholderView = pv
        hasShownPlaceholder = false
    }

    func setTargeted(_ targeted: Bool) {
        guard isTargeted != targeted else { return }
        isTargeted = targeted
        layer?.backgroundColor = targeted
            ? NSColor.controlAccentColor.withAlphaComponent(0.095).cgColor
            : NSColor.clear.cgColor
        layer?.borderWidth = targeted ? 1.0 : 0.0
        layer?.borderColor = targeted
            ? NSColor.controlAccentColor.withAlphaComponent(0.50).cgColor
            : NSColor.clear.cgColor
    }

    @discardableResult
    func applyLiveReorderPreview(
        excluding draggedTile: NicheItemTileView?,
        placeholderIndex: Int?,
        animated: Bool
    ) -> CGFloat {
        guard let layoutSpec else { return baseFrame.height }
        let otherTiles = tiles.filter { $0 !== draggedTile }
        let slotCount = otherTiles.count + (placeholderIndex != nil ? 1 : 0)
        let applyBlock = {
            if let placeholderIndex, let pv = self.placeholderView {
                let rawFrame = layoutSpec.slotFrame(at: placeholderIndex)
                let slotFrame = layoutSpec.isListMode
                    ? rawFrame.insetBy(dx: 1, dy: 1)
                    : rawFrame.insetBy(dx: 2, dy: 1)
                pv.isHidden = false
                if !self.hasShownPlaceholder || !animated {
                    pv.frame = slotFrame
                    self.hasShownPlaceholder = true
                } else {
                    pv.animator().frame = slotFrame
                }
                if animated {
                    pv.animator().alphaValue = 1.0
                } else {
                    pv.alphaValue = 1.0
                }
            } else if let pv = self.placeholderView {
                self.hasShownPlaceholder = false
                if animated {
                    pv.animator().alphaValue = 0.0
                } else {
                    pv.alphaValue = 0.0
                    pv.isHidden = true
                }
            }

            for (idx, tile) in otherTiles.enumerated() {
                let visualSlot: Int
                if let pIdx = placeholderIndex, idx >= pIdx {
                    visualSlot = idx + 1
                } else {
                    visualSlot = idx
                }
                let targetFrame = layoutSpec.slotFrame(at: visualSlot)
                if animated {
                    tile.animator().frame = targetFrame
                } else {
                    tile.frame = targetFrame
                }
            }
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                ctx.allowsImplicitAnimation = true
                applyBlock()
            }
        } else {
            applyBlock()
        }

        guard slotCount > 0 else { return baseFrame.height }
        return max(baseFrame.height, layoutSpec.contentEndY(forSlotCount: slotCount) + 4)
    }

    func hidePlaceholderImmediately() {
        hasShownPlaceholder = false
        placeholderView?.alphaValue = 0.0
        placeholderView?.isHidden = true
    }
}

/// Pure AppKit Alcove View Controller — delivers the cardless Liquid Glass "Niche / 壁龛" aesthetic,
/// Grid/List adaptive layout, lightweight groups, bottom-anchored drag-to-release, first-class
/// Input Method tile with instant local switcher, and cursor-anchored mirrored right/left menus.
@MainActor
public final class AlcoveViewController: NSViewController {
    private let engine: MenuBarEngine
    private let store: LayoutStore

    public var onRequestResize: (() -> Void)?
    public var onRequestDismiss: (() -> Void)?
    public var onRequestOpenSettings: (() -> Void)?
    public var onUpdateBannerClicked: ((GitHubReleaseUpdater.PanelUpdateBanner) -> Void)?
    public var onDismissUpdateBanner: ((String) -> Void)?
    public var onInternalDragStateChanged: ((Bool) -> Void)?
    public private(set) var isLocalMenuActive: Bool = false
    private var suppressNextMenuAppRestore: Bool = false

    // Minimalist FanBar-inspired header (SVG emblem + title + live status dot & count / Option A update micro-pill + tools)
    private let rootContainer = FlippedView()
    private let headerLogoView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "Niche")
    private let statusDotView = NSView()
    private let statusCountLabel = NSTextField(labelWithString: "")
    private let headerUpdatePill = HeaderUpdatePillView()
    private let modeButton = MinimalHoverIconButton()
    private let settingsButton = MinimalHoverIconButton()
    private let footerDivider = NSView()

    private var activeUpdateBanner: GitHubReleaseUpdater.PanelUpdateBanner?

    // Top-bar Cmd+Drag drop-in banner (positioned strictly BELOW header — never overlaps!)
    private let topDropBanner = NSView()
    private let topDropLabel = NSTextField(labelWithString: "")

    // Bottom drag-to-release pill (replaces quiet footer during tucked-item drag — ZERO header overlap!)
    private let bottomReleaseBanner = NSView()
    private let bottomReleaseLabel = NSTextField(labelWithString: "")

    private var activePermissionNotice: PanelPermissionNotice?

    // Compact 1-click permission callout (auto-hides once granted; optional features prompt only when enabled)
    private let permCallout = NSView()
    private let permCalloutLabel = NSTextField(labelWithString: "")
    private let permCalloutButton = NSButton()

    // Compact paused-hiding banner (shown only when user paused hiding via trigger menu / safe recovery)
    private let pausedBanner = NSView()
    private let pausedBannerLabel = NSTextField(labelWithString: "")
    private let pausedResumeButton = NSButton()

    // Scrollable body
    private let scrollView = NSScrollView()
    private let documentContentView = FlippedView()

    // Quiet footer bar
    private let footerStatusLabel = NSTextField(labelWithString: L10n.t("就绪", "Ready"))
    private let footerMemoryLabel = NSTextField(labelWithString: "")

    private enum DragTargetZone: Equatable {
        case group(UUID, Int)
        case mainBarReorder(Int)
        case releaseAtMainBarSlot(Int)
        case release
        case none
    }

    private struct InternalDragSession {
        let tile: NicheItemTileView
        let sourceGroupID: UUID?
        let originalIndexInSource: Int?
        var targetZone: DragTargetZone
        var lastAppliedZone: DragTargetZone
    }

    // Interactive tracking
    private var tileViews: [NicheItemTileView] = []
    private var groupContainers: [AlcoveGroupContainerView] = []
    private var baseFlowSections: [(view: NSView, baseFrame: NSRect)] = []
    private var baseDocumentHeight: CGFloat = 0
    private var mainBarContainer: MainBarDropContainerView?
    private var mainBarCollapsed = false
    private let dragGhost = DragGhostWindow()
    private var activeDragSession: InternalDragSession?
    private var topBarDropTargetItem: MenuBarItem?
    private var topBarPreviewGroupID: UUID?
    private var topBarPreviewIndex: Int?
    private var highlightedGroupID: UUID?
    private var highlightedTileKey: String?
    private weak var activeHoveredTile: NicheItemTileView?
    private var scrollBoundsObserver: NSObjectProtocol?
    private var isReleaseTargeted = false
    private var isInternalReleaseActive = false
    private var needsDeferredRebuild = false
    private var lastCalculatedSize = NSSize(width: 244, height: 340)
    private var legibilityPalette: AlcoveLegibilityPalette

    public init(engine: MenuBarEngine, store: LayoutStore) {
        self.engine = engine
        self.store = store
        self.legibilityPalette = AlcoveLegibilityPalette.resolve(
            theme: store.settings.glassTheme,
            systemAppearance: NSApp.effectiveAppearance,
            darkBackdropOverride: nil
        )
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    public var preferredPanelSize: NSSize { lastCalculatedSize }

    public func applyLegibilityPalette(_ palette: AlcoveLegibilityPalette) {
        guard legibilityPalette != palette else { return }
        legibilityPalette = palette
        applyStaticChromePalette()
        rebuildBody()
    }

    /// Updates Option A's header update micro-pill cleanly whenever GitHubReleaseUpdater state changes.
    public func applyUpdateBanner(_ banner: GitHubReleaseUpdater.PanelUpdateBanner?) {
        guard activeUpdateBanner != banner else { return }
        activeUpdateBanner = banner
        headerUpdatePill.banner = banner
        if isViewLoaded {
            rebuildBody()
        }
    }

    private func applyTextStyle(to label: NSTextField, color: NSColor) {
        label.textColor = color
        if legibilityPalette.usesTextHalo {
            label.wantsLayer = true
            let s = NSShadow()
            s.shadowColor = legibilityPalette.haloShadowColor
            s.shadowBlurRadius = legibilityPalette.haloBlurRadius
            s.shadowOffset = NSSize(width: 0, height: -0.5)
            label.shadow = s
        } else {
            label.shadow = nil
        }
    }

    private func applyStaticChromePalette() {
        applyTextStyle(to: titleLabel, color: legibilityPalette.primaryInk)
        applyTextStyle(to: statusCountLabel, color: legibilityPalette.secondaryInk)
        applyTextStyle(to: footerStatusLabel, color: legibilityPalette.secondaryInk)
        applyTextStyle(to: footerMemoryLabel, color: legibilityPalette.tertiaryInk)
        applyTextStyle(to: permCalloutLabel, color: legibilityPalette.primaryInk)
        applyTextStyle(to: pausedBannerLabel, color: legibilityPalette.primaryInk)
        footerDivider.layer?.backgroundColor = legibilityPalette.dividerColor.cgColor
        modeButton.palette = legibilityPalette
        settingsButton.palette = legibilityPalette
        headerUpdatePill.palette = legibilityPalette
        updateHeaderIcons()
    }

    public override func loadView() {
        rootContainer.frame = NSRect(x: 0, y: 0, width: 244, height: 340)
        self.view = rootContainer
        setupChrome()
        rebuildBody()
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        cancelInternalDrag()
    }

    /// Cleanly aborts any in-flight internal tile drag (e.g. Esc pressed, panel dismissed, or system interruption)
    /// so `activeDragSession`, `dragGhost`, tile opacity, and `isInternalDragActive` can never deadlock.
    public func cancelInternalDrag() {
        guard let session = activeDragSession else { return }
        activeDragSession = nil
        dragGhost.dismiss(reduceMotion: store.settings.reduceMotion)
        session.tile.cancelTracking()
        isInternalReleaseActive = false
        isReleaseTargeted = false
        bottomReleaseBanner.isHidden = true
        footerStatusLabel.isHidden = false
        footerMemoryLabel.isHidden = false
        mainBarContainer?.setTargeted(false)
        mainBarContainer?.hidePlaceholderImmediately()
        for g in groupContainers { g.hidePlaceholderImmediately() }
        highlightGroup(nil)
        highlightTile(nil)
        onInternalDragStateChanged?(false)
        reloadData()
    }

    public func reloadData() {
        updateHeaderIcons()
        rebuildBody()
        updateFooter(status: engine.lastStatusMessage)
        onRequestResize?()
    }

    public func showTopBarDropInBanner(for item: MenuBarItem) {
        topBarDropTargetItem = item
        topBarPreviewGroupID = nil
        topBarPreviewIndex = nil
        isInternalReleaseActive = false
        topDropLabel.stringValue = L10n.t("↓ 拖到此处松手，收纳「\(item.displayLabel)」到 Niche", "↓ Drop here to tuck \(item.displayLabel)")
        topDropBanner.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.90).cgColor
        topDropBanner.layer?.borderColor = NSColor.controlAccentColor.cgColor
        topDropLabel.textColor = .white
        rebuildBody()
        onRequestResize?()
    }

    public func updateTopBarDragHover(at screenPoint: CGPoint) {
        guard let dragged = topBarDropTargetItem else { return }
        if let hit = hitTestGroupSlot(atScreenPoint: screenPoint, excluding: nil) {
            highlightGroup(hit.group.groupID)
            if topBarPreviewGroupID != hit.group.groupID || topBarPreviewIndex != hit.slotIndex {
                topBarPreviewGroupID = hit.group.groupID
                topBarPreviewIndex = hit.slotIndex
                applyLivePreviewAcrossGroups(excluding: nil, targetGroupID: hit.group.groupID, targetIndex: hit.slotIndex, animated: !store.settings.reduceMotion)
            }
        } else {
            highlightGroup(nil)
            if topBarPreviewGroupID != nil || topBarPreviewIndex != nil {
                topBarPreviewGroupID = nil
                topBarPreviewIndex = nil
                applyLivePreviewAcrossGroups(excluding: nil, targetGroupID: nil, targetIndex: nil, animated: !store.settings.reduceMotion)
            }
        }
        let overPanel = (view.window as? AlcovePanel)?.visibleGlassFrameInScreen.insetBy(dx: -16, dy: -16).contains(screenPoint) ?? false
        topDropLabel.stringValue = overPanel
            ? L10n.t("✓ 松手即可收纳「\(dragged.displayLabel)」到 Niche", "✓ Release to tuck \(dragged.displayLabel)")
            : L10n.t("↓ 拖到此处松手，收纳「\(dragged.displayLabel)」到 Niche", "↓ Drop here to tuck \(dragged.displayLabel)")
    }

    public func hideTopBarDropInBanner() -> UUID? {
        hideTopBarDropInBannerTarget().groupID
    }

    public func hideTopBarDropInBannerTarget() -> (groupID: UUID?, beforeKey: String?, beforeAliases: [String]) {
        let targetGroupID = topBarPreviewGroupID ?? highlightedGroupID
        var beforeKey: String?
        var beforeAliases: [String] = []
        if let targetGroupID, let idx = topBarPreviewIndex,
           let groupView = groupContainers.first(where: { $0.groupID == targetGroupID }) {
            let otherKeys = groupView.tiles.map(\.item.id)
            if let anchor = DragReorderLayout.insertionAnchorKey(forTargetSlot: idx, otherLiveKeys: otherKeys) {
                beforeKey = anchor
                beforeAliases = aliasKeys(forItemID: anchor)
            }
        }
        topBarDropTargetItem = nil
        topBarPreviewGroupID = nil
        topBarPreviewIndex = nil
        for g in groupContainers { g.hidePlaceholderImmediately() }
        highlightGroup(nil)
        rebuildBody()
        onRequestResize?()
        return (targetGroupID, beforeKey, beforeAliases)
    }

    private func setupChrome() {
        // Custom SVG Logo mark + Title + FanBar-inspired semantic status indicator
        headerLogoView.imageScaling = .scaleProportionallyDown
        rootContainer.addSubview(headerLogoView)

        titleLabel.font = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
        titleLabel.textColor = NSColor.labelColor.withAlphaComponent(0.92)
        rootContainer.addSubview(titleLabel)

        statusDotView.wantsLayer = true
        statusDotView.layer?.cornerRadius = 2.75
        rootContainer.addSubview(statusDotView)

        statusCountLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        statusCountLabel.textColor = NSColor.secondaryLabelColor
        statusCountLabel.lineBreakMode = .byTruncatingTail
        rootContainer.addSubview(statusCountLabel)

        headerUpdatePill.isHidden = true
        headerUpdatePill.onClick = { [weak self] banner in
            self?.onUpdateBannerClicked?(banner)
        }
        headerUpdatePill.onRightClickMenu = { [weak self] banner, event, view in
            self?.presentUpdatePillContextMenu(for: banner, event: event, in: view)
        }
        headerUpdatePill.onHoverChanged = { [weak self] hovering in
            guard let self else { return }
            if hovering, let banner = self.activeUpdateBanner {
                self.updateFooter(status: banner.isReadyToInstall
                    ? L10n.t("新版 \(banner.tagName) 已就绪 · 点击重启更新", "\(banner.tagName) ready · Click to restart & update")
                    : L10n.t("发现新版本 \(banner.tagName) · 点击更新（右键暂不提示）", "Update \(banner.tagName) · Click to update (Right-click to snooze)"))
            } else {
                self.updateFooter(status: self.engine.lastStatusMessage)
            }
        }
        rootContainer.addSubview(headerUpdatePill)

        configureHeaderButton(modeButton, symbol: "square.grid.2x2", tooltip: L10n.t("切换图标网格 / 应用名列表", "Toggle Grid / List View"), action: #selector(handleModeToggle))
        configureHeaderButton(settingsButton, symbol: "gearshape", tooltip: L10n.t("Niche 偏好设置", "Niche Settings"), action: #selector(handleSettingsClick))

        // Top-bar drop-in banner (strictly below header)
        topDropBanner.wantsLayer = true
        topDropBanner.layer?.cornerRadius = 9
        topDropBanner.layer?.borderWidth = 1.0
        topDropBanner.isHidden = true
        topDropLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        topDropLabel.alignment = .center
        topDropLabel.lineBreakMode = .byTruncatingMiddle
        topDropBanner.addSubview(topDropLabel)
        rootContainer.addSubview(topDropBanner)

        // Native Permission Callout (macOS 27)
        permCallout.wantsLayer = true
        permCallout.layer?.cornerRadius = 9
        permCallout.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.14).cgColor
        permCallout.layer?.borderWidth = 0.75
        permCallout.layer?.borderColor = NSColor.systemOrange.withAlphaComponent(0.42).cgColor
        permCallout.isHidden = true
        permCalloutLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        permCalloutLabel.textColor = NSColor.labelColor.withAlphaComponent(0.88)
        permCalloutLabel.lineBreakMode = .byTruncatingTail
        permCallout.addSubview(permCalloutLabel)

        permCalloutButton.title = L10n.t("授权", "Grant")
        permCalloutButton.bezelStyle = .rounded
        permCalloutButton.controlSize = .small
        permCalloutButton.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        permCalloutButton.target = self
        permCalloutButton.action = #selector(handleNativePermGrantClicked)
        permCallout.addSubview(permCalloutButton)
        rootContainer.addSubview(permCallout)

        // Paused-hiding banner
        pausedBanner.wantsLayer = true
        pausedBanner.layer?.cornerRadius = 9
        pausedBanner.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.13).cgColor
        pausedBanner.layer?.borderWidth = 0.75
        pausedBanner.layer?.borderColor = NSColor.systemBlue.withAlphaComponent(0.38).cgColor
        pausedBanner.isHidden = true
        pausedBannerLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        pausedBannerLabel.textColor = NSColor.labelColor.withAlphaComponent(0.88)
        pausedBannerLabel.lineBreakMode = .byTruncatingTail
        pausedBanner.addSubview(pausedBannerLabel)

        pausedResumeButton.title = L10n.t("恢复", "Resume")
        pausedResumeButton.bezelStyle = .rounded
        pausedResumeButton.controlSize = .small
        pausedResumeButton.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        pausedResumeButton.target = self
        pausedResumeButton.action = #selector(handleResumeHidingClicked)
        pausedBanner.addSubview(pausedResumeButton)
        rootContainer.addSubview(pausedBanner)

        // ScrollView with sleek custom overlay vertical/horizontal scrollbar (~40% slimmer than default)
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.verticalScroller = SlimOverlayScroller()
        scrollView.horizontalScroller = SlimOverlayScroller()
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.documentView = documentContentView
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollBoundsObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scrollView.contentView,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncHoverAfterScroll()
            }
        }
        rootContainer.addSubview(scrollView)

        // Quiet Footer with FanBar-style subtle inset hairline
        footerDivider.wantsLayer = true
        rootContainer.addSubview(footerDivider)

        footerStatusLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        footerStatusLabel.textColor = NSColor.secondaryLabelColor
        footerStatusLabel.lineBreakMode = .byTruncatingTail
        rootContainer.addSubview(footerStatusLabel)

        footerMemoryLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        footerMemoryLabel.textColor = NSColor.tertiaryLabelColor
        footerMemoryLabel.alignment = .right
        rootContainer.addSubview(footerMemoryLabel)

        // Bottom Release Pill (cleanly positioned in the footer slot — never overlaps top header!)
        bottomReleaseBanner.wantsLayer = true
        bottomReleaseBanner.layer?.cornerRadius = 10
        bottomReleaseBanner.layer?.borderWidth = 1.0
        bottomReleaseBanner.isHidden = true
        bottomReleaseLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        bottomReleaseLabel.alignment = .center
        bottomReleaseLabel.lineBreakMode = .byTruncatingMiddle
        bottomReleaseBanner.addSubview(bottomReleaseLabel)
        rootContainer.addSubview(bottomReleaseBanner)

        updateHeaderIcons()
        applyStaticChromePalette()
    }

    private func configureHeaderButton(_ btn: MinimalHoverIconButton, symbol: String, tooltip: String, action: Selector) {
        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)?.withSymbolConfiguration(cfg)
        btn.toolTip = tooltip
        btn.target = self
        btn.action = action
        rootContainer.addSubview(btn)
    }

    private func updateHeaderIcons() {
        let logoImg = NicheLogoRenderer.shared.image(
            config: store.settings.logoConfig,
            pointSize: NSSize(width: 16, height: 16),
            forMenuBar: false
        )
        headerLogoView.image = logoImg
        headerLogoView.contentTintColor = logoImg.isTemplate ? legibilityPalette.primaryInk : nil
        if logoImg.isTemplate && legibilityPalette.usesTextHalo {
            headerLogoView.wantsLayer = true
            let s = NSShadow()
            s.shadowColor = legibilityPalette.haloShadowColor
            s.shadowBlurRadius = legibilityPalette.haloBlurRadius
            s.shadowOffset = NSSize(width: 0, height: -0.5)
            headerLogoView.shadow = s
        } else {
            headerLogoView.shadow = nil
        }

        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        let showNames = store.settings.showAppNames
        modeButton.image = NSImage(
            systemSymbolName: showNames ? "list.bullet" : "square.grid.2x2",
            accessibilityDescription: L10n.t("切换视图", "Toggle View")
        )?.withSymbolConfiguration(cfg)
        modeButton.toolTip = L10n.t("切换图标网格 / 应用名列表", "Toggle Grid / List View")
        settingsButton.toolTip = L10n.t("Niche 偏好设置", "Niche Settings")
        headerUpdatePill.refreshLocalization()
    }

    private func updateBottomReleaseStyle(active: Bool) {
        bottomReleaseBanner.layer?.backgroundColor = active
            ? NSColor.controlAccentColor.withAlphaComponent(0.90).cgColor
            : NSColor.controlAccentColor.withAlphaComponent(0.14).cgColor
        bottomReleaseBanner.layer?.borderColor = active
            ? NSColor.controlAccentColor.cgColor
            : NSColor.controlAccentColor.withAlphaComponent(0.55).cgColor
        bottomReleaseLabel.textColor = active ? NSColor.white : NSColor.controlAccentColor
        bottomReleaseLabel.stringValue = active
            ? L10n.t("松手放回顶栏显示", "Release to Restore to Menu Bar")
            : L10n.t("↓ 拖至此处或「顶栏显示」放回顶栏", "↓ Drop here or on \"Shown in Menu Bar\" to restore")
    }

    struct BodyLayout {
        static let headerHeight: CGFloat = 33
        static let gridHeight: CGFloat = 36
        static let rowGap: CGFloat = 3
        let contentHeight: CGFloat
        let footerHeight: CGFloat = 26
        let scrollHeight: CGFloat
        let panelHeight: CGFloat

        init(top: CGFloat, endOfContent: CGFloat, maxPanelHeight: CGFloat = 438) {
            contentHeight = endOfContent
            scrollHeight = min(contentHeight, max(0, maxPanelHeight - top - footerHeight))
            panelHeight = top + scrollHeight + footerHeight
        }
    }

    private func rebuildBody() {
        // An asynchronous icon/badge/luma refresh must not detach views mid-click, mid-drag, or while a context menu is tracking.
        if activeDragSession != nil || isLocalMenuActive {
            needsDeferredRebuild = true
            return
        }
        if viewIfLoaded?.window?.isVisible == true, tileViews.contains(where: { $0.isTrackingClick }) {
            needsDeferredRebuild = true
            return
        }
        needsDeferredRebuild = false
        let savedScrollOrigin = scrollView.contentView.bounds.origin
        activeHoveredTile = nil
        tileViews.removeAll()
        groupContainers.removeAll()
        baseFlowSections.removeAll()
        mainBarContainer = nil
        documentContentView.subviews.forEach { $0.removeFromSuperview() }

        let settings = store.settings
        let showNames = settings.showAppNames
        let spacing = settings.iconSpacing
        let grouped = store.groupedLiveItems(from: engine.items, bundleAliases: engine.bundleAliasMap())
        let visibleMainItems = engine.items.filter { !$0.isInHiddenZone && $0.isManageableItem }
        let padX: CGFloat = 16
        let tileW: CGFloat = spacing.tileWidth
        let tileH: CGFloat = spacing.tileHeight
        let gridGap: CGFloat = spacing.gridGap
        let rowGap: CGFloat = spacing.rowGap

        let visibleScreen = (view.window?.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let adaptiveMaxPanelH = min(540, max(438, floor(visibleScreen.height * 0.65)))
        let maxPanelW = max(232, visibleScreen.width - 24)
        let maxColsOnScreen = max(4, Int(floor((maxPanelW - padX * 2 - 8 + gridGap) / max(tileW + gridGap, 1))))
        let maxGroupItems = grouped.map(\.items.count).max() ?? 0
        let visibleMainCount = (settings.showMainBarDrawerInAlcove && !mainBarCollapsed) ? visibleMainItems.count : 0
        let longestRowItems = max(maxGroupItems, visibleMainCount, 3)
        let totalTuckedCount = grouped.reduce(0) { $0 + $1.items.count }

        let cols: Int
        switch settings.gridColumnMode {
        case .fixed3: cols = 3
        case .fixed4: cols = 4
        case .fixed5: cols = 5
        // True Single Row: span the longest section (tucked group OR Shown in Menu Bar) without forced wrapping;
        // if an extreme icon count exceeds screen width, enable smooth horizontal overlay scrolling.
        case .singleRow: cols = longestRowItems
        case .custom: cols = min(max(settings.gridColumns, 2), min(12, maxColsOnScreen))
        }

        let permissionNotice = engine.activePermissionNotice
        activePermissionNotice = permissionNotice
        let needsPerm = (permissionNotice != nil)
        let isPaused = engine.isHidingPaused
        let showTopDrop = (topBarDropTargetItem != nil)
        let showPermCallout = needsPerm && !showTopDrop
        let showPausedBanner = isPaused && !showTopDrop && !showPermCallout

        let gridBlockW = CGFloat(cols) * tileW + CGFloat(max(cols - 1, 0)) * gridGap
        let idealGridW = padX * 2 + gridBlockW + 8
        // Allow sleek 156pt compact panels in normal use; widen cleanly to 204pt only while an
        // actionable permission or paused-hiding banner is shown so its copy never truncates.
        let minGridPanelW: CGFloat = (showPermCallout || showPausedBanner) ? 204 : 156
        let panelW: CGFloat = showNames ? 272 : min(max(minGridPanelW, idealGridW), maxPanelW)
        let docW: CGFloat = showNames ? panelW : max(panelW, idealGridW)
        let innerW = docW - padX * 2
        let viewportInnerW = panelW - padX * 2
        // Center narrow grids (e.g. 2-col or 3-col Tight inside 156pt minimum width) symmetrically
        // so the panel never shows awkward empty whitespace on the right side.
        let gridOffsetX: CGFloat = showNames ? 4 : (4 + max(0, floor((innerW - gridBlockW) / 2)))

        // FanBar-style restrained header: glyph aligns to content edge while hover pill overhangs outward.
        // On ultra-narrow panels (<= 172pt) with an active update banner, tighten header edge/button spacing
        // slightly so the frameless 15pt P3-A update icon sits cleanly beside "Niche" with zero collision.
        let compactUpdateHeader = (panelW <= 172 && activeUpdateBanner != nil)
        let headerPadX: CGFloat = compactUpdateHeader ? 12 : padX
        let titleGapX: CGFloat = compactUpdateHeader ? 20 : 22
        headerLogoView.frame = NSRect(x: headerPadX, y: 9.5, width: 16, height: 16)
        titleLabel.sizeToFit()
        let titleW = min(titleLabel.frame.width + 2, 64)
        titleLabel.frame = NSRect(x: headerPadX + titleGapX, y: 8.5, width: titleW, height: 18)

        let dotColor: NSColor
        if needsPerm {
            dotColor = NSColor(srgbRed: 0.90, green: 0.56, blue: 0.12, alpha: 1.0)
        } else if isPaused {
            dotColor = NSColor.systemBlue
        } else {
            dotColor = NSColor(srgbRed: 0.16, green: 0.72, blue: 0.40, alpha: 1.0)
        }
        statusDotView.layer?.backgroundColor = dotColor.cgColor

        let btnW: CGFloat = compactUpdateHeader ? 22 : 26
        let btnH: CGFloat = 24
        let btnGap: CGFloat = compactUpdateHeader ? 1 : 2
        let overhang: CGFloat = compactUpdateHeader ? 4 : 5
        var bx = panelW - headerPadX - btnW + overhang
        for btn in [settingsButton, modeButton] {
            btn.frame = NSRect(x: bx, y: 5.5, width: btnW, height: btnH)
            bx -= (btnW + btnGap)
        }

        let statusX = titleLabel.frame.maxX + (compactUpdateHeader ? 5 : 8)
        let statusRightLimit = modeButton.frame.minX - (compactUpdateHeader ? 4 : 6)
        let statusAvail = statusRightLimit - statusX
        if let updateBanner = activeUpdateBanner, statusAvail >= 16 {
            // Responsive P3-A indicator: full System Blue pill on wide panels, frameless 15pt icon on narrow panels
            statusDotView.isHidden = true
            statusCountLabel.isHidden = true
            headerUpdatePill.banner = updateBanner
            headerUpdatePill.palette = legibilityPalette
            headerUpdatePill.layoutWithin(origin: NSPoint(x: statusX, y: 8.5), maxWidth: statusAvail)
            headerUpdatePill.isHidden = false
        } else if statusAvail >= 36 {
            headerUpdatePill.isHidden = true
            statusDotView.isHidden = false
            statusCountLabel.isHidden = false
            statusDotView.frame = NSRect(x: statusX, y: 15, width: 5.5, height: 5.5)
            if isPaused {
                statusCountLabel.stringValue = L10n.t("已暂停", "Paused")
            } else {
                statusCountLabel.stringValue = totalTuckedCount > 0
                    ? L10n.t("\(totalTuckedCount) 项", totalTuckedCount == 1 ? "1 item" : "\(totalTuckedCount) items")
                    : L10n.t("空置", "Empty")
            }
            statusCountLabel.frame = NSRect(x: statusX + 9.5, y: 10.5, width: max(20, statusAvail - 9.5), height: 15)
        } else {
            headerUpdatePill.isHidden = true
            statusDotView.isHidden = true
            statusCountLabel.isHidden = true
        }

        var topOffset = BodyLayout.headerHeight
        topDropBanner.isHidden = !showTopDrop
        if showTopDrop {
            topDropBanner.frame = NSRect(x: padX, y: topOffset, width: viewportInnerW, height: 28)
            topDropLabel.frame = NSRect(x: 8, y: 6, width: max(0, viewportInnerW - 16), height: 16)
            topOffset += 34
        }

        permCalloutLabel.stringValue = permissionNotice?.bannerText ?? ""
        permCalloutButton.title = L10n.t("授权", "Grant")
        permCallout.isHidden = !showPermCallout
        if showPermCallout {
            let bannerH: CGFloat = 32
            permCallout.frame = NSRect(x: padX, y: topOffset, width: viewportInnerW, height: bannerH)
            permCalloutButton.sizeToFit()
            let btnH = max(22, ceil(permCalloutButton.frame.height))
            let btnW = max(ceil(permCalloutButton.frame.width) + 6, L10n.isChinese ? 48 : 56)
            permCalloutButton.frame = NSRect(
                x: viewportInnerW - btnW - 6,
                y: round((bannerH - btnH) / 2),
                width: btnW,
                height: btnH
            )
            let lblH = max(15, ceil(permCalloutLabel.fittingSize.height))
            permCalloutLabel.frame = NSRect(
                x: 9,
                y: round((bannerH - lblH) / 2),
                width: max(0, viewportInnerW - btnW - 20),
                height: lblH
            )
            topOffset += bannerH + 6
        }

        pausedBannerLabel.stringValue = L10n.t("已暂停隐藏 · 顶栏全部显示", "Hiding paused · All icons shown")
        pausedResumeButton.title = L10n.t("恢复", "Resume")
        pausedBanner.isHidden = !showPausedBanner
        if showPausedBanner {
            let bannerH: CGFloat = 32
            pausedBanner.frame = NSRect(x: padX, y: topOffset, width: viewportInnerW, height: bannerH)
            pausedResumeButton.sizeToFit()
            let btnH = max(22, ceil(pausedResumeButton.frame.height))
            let resumeW = max(ceil(pausedResumeButton.frame.width) + 6, L10n.isChinese ? 48 : 58)
            pausedResumeButton.frame = NSRect(
                x: viewportInnerW - resumeW - 6,
                y: round((bannerH - btnH) / 2),
                width: resumeW,
                height: btnH
            )
            let lblH = max(15, ceil(pausedBannerLabel.fittingSize.height))
            pausedBannerLabel.frame = NSRect(
                x: 9,
                y: round((bannerH - lblH) / 2),
                width: max(0, viewportInnerW - resumeW - 20),
                height: lblH
            )
            topOffset += bannerH + 6
        }

        // Build Scrollable Content
        var y: CGFloat = 1
        let showGroupHeaders = grouped.count > 1

        for (gIdx, entry) in grouped.enumerated() {
            if gIdx > 0 {
                y += 4
                let sep = makeDivider(width: innerW)
                sep.frame.origin = NSPoint(x: padX, y: y)
                documentContentView.addSubview(sep)
                y += 8
            }

            let groupStartY = y
            var gy: CGFloat = 1
            let slotStartY: CGFloat = showGroupHeaders ? 19 : 1
            let layoutSpec = DragReorderLayout(
                cols: cols,
                contentWidth: innerW,
                startY: slotStartY,
                offsetX: gridOffsetX,
                tileH: tileH,
                gap: gridGap,
                rowGap: rowGap,
                fixedTileW: showNames ? nil : tileW,
                isListMode: showNames
            )
            let container = AlcoveGroupContainerView(
                groupID: entry.group.id,
                layoutSpec: layoutSpec,
                frame: NSRect(x: padX - 4, y: groupStartY, width: innerW + 8, height: 40)
            )
            documentContentView.addSubview(container)
            groupContainers.append(container)

            if showGroupHeaders {
                let header = makeSectionHeader(
                    title: L10n.displayGroupName(entry.group.name),
                    count: entry.items.count,
                    width: min(innerW, viewportInnerW)
                )
                header.frame.origin = NSPoint(x: 4, y: gy)
                container.addSubview(header)
                gy += 18
            }

            if entry.items.isEmpty {
                let emptyHint = makeEmptyWell(
                    text: gIdx == 0
                        ? L10n.t("按住 ⌘ 将顶栏图标拖到 Niche 左侧，或从下方拖入", "Hold ⌘ and drag a menu bar icon here to tuck")
                        : L10n.t("拖拽图标至此分组", "Drag icons into this group"),
                    width: min(innerW, viewportInnerW)
                )
                emptyHint.frame.origin = NSPoint(x: 4, y: gy)
                container.addSubview(emptyHint)
                container.emptyHintView = emptyHint
                gy += emptyHint.frame.height + 6
            } else {
                let built = populateItems(
                    entry.items,
                    into: container,
                    layoutSpec: layoutSpec,
                    iconSpacing: spacing,
                    sourceGroupID: entry.group.id,
                    isFromHiddenZone: true
                )
                container.tiles = built.tiles
                gy = built.endY
            }

            let finalContainerFrame = NSRect(x: padX - 4, y: groupStartY, width: innerW + 8, height: gy + 2)
            container.frame = finalContainerFrame
            container.baseFrame = finalContainerFrame
            container.layoutFrame = finalContainerFrame
            y = groupStartY + container.frame.height
        }

        // Optional Built-in System Input Source Bar
        if settings.showInputSourceModule && !engine.inputSources.sources.isEmpty {
            y += 2
            let sep = makeDivider(width: innerW)
            sep.frame.origin = NSPoint(x: padX, y: y)
            documentContentView.addSubview(sep)
            y += 6

            let header = makeSectionHeader(
                title: L10n.t("系统项 · 输入法", "System · Input Method"),
                count: engine.inputSources.sources.count,
                width: min(innerW, viewportInnerW)
            )
            header.frame.origin = NSPoint(x: padX, y: y)
            documentContentView.addSubview(header)
            y += 18

            y = populateInputSources(
                startY: y,
                padX: padX,
                innerW: min(innerW, viewportInnerW),
                showNames: showNames,
                iconOnly: settings.inputSourceIconOnly
            ) + 4
        }

        // Collapsible "Shown in Menu Bar" section (live-reorderable into real macOS menu bar + drop-to-release zone!)
        if settings.showMainBarDrawerInAlcove {
            let visibleItems = visibleMainItems
            y += 2
            let sep = makeDivider(width: innerW)
            sep.frame.origin = NSPoint(x: padX, y: y)
            documentContentView.addSubview(sep)
            y += 8

            let mainStartY = y
            let mainBox = MainBarDropContainerView(frame: NSRect(x: padX - 4, y: mainStartY, width: innerW + 8, height: 30))
            mainBox.configurePlaceholder(isListMode: showNames)
            documentContentView.addSubview(mainBox)
            mainBarContainer = mainBox

            let headerBarW = min(innerW, viewportInnerW)
            var my: CGFloat = 3
            let chevron = mainBarCollapsed ? "▸" : "▾"
            let toggleBtn = NSButton(frame: NSRect(x: 4, y: my, width: headerBarW - 32, height: 18))
            toggleBtn.isBordered = false
            toggleBtn.alignment = .left
            let titleStr = L10n.t("\(chevron) 顶栏显示", "\(chevron) Shown in Menu Bar")
            var toggleAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: legibilityPalette.secondaryInk
            ]
            if legibilityPalette.usesTextHalo {
                let s = NSShadow()
                s.shadowColor = legibilityPalette.haloShadowColor
                s.shadowBlurRadius = legibilityPalette.haloBlurRadius
                s.shadowOffset = NSSize(width: 0, height: -0.5)
                toggleAttrs[.shadow] = s
            }
            toggleBtn.attributedTitle = NSAttributedString(string: titleStr, attributes: toggleAttrs)
            toggleBtn.target = self
            toggleBtn.action = #selector(handleToggleMainBarSection)
            mainBox.addSubview(toggleBtn)

            let mainCount = NSTextField(labelWithString: "\(visibleItems.count)")
            mainCount.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
            applyTextStyle(to: mainCount, color: legibilityPalette.tertiaryInk)
            mainCount.alignment = .right
            mainCount.frame = NSRect(x: headerBarW - 28, y: my + 2, width: 32, height: 14)
            mainBox.addSubview(mainCount)
            my += 20

            if !mainBarCollapsed {
                if !visibleItems.isEmpty {
                    let mainSpec = DragReorderLayout(
                        cols: cols,
                        contentWidth: innerW,
                        startY: my,
                        offsetX: gridOffsetX,
                        tileH: tileH,
                        gap: gridGap,
                        rowGap: rowGap,
                        fixedTileW: showNames ? nil : tileW,
                        isListMode: showNames
                    )
                    mainBox.layoutSpec = mainSpec
                    let builtMain = populateItems(
                        visibleItems,
                        into: mainBox,
                        layoutSpec: mainSpec,
                        iconSpacing: spacing,
                        sourceGroupID: nil,
                        isFromHiddenZone: false
                    )
                    mainBox.tiles = builtMain.tiles
                    my = builtMain.endY
                } else {
                    let hint = makeEmptyWell(
                        text: L10n.t("未检测到可见项，请确认设置 → 权限中的「辅助功能」已生效", "No visible items found — check Accessibility in Settings → Permissions"),
                        width: headerBarW
                    )
                    hint.frame.origin = NSPoint(x: 4, y: my)
                    mainBox.addSubview(hint)
                    my += hint.frame.height + 4
                }
            }

            let finalMainFrame = NSRect(x: padX - 4, y: mainStartY, width: innerW + 8, height: my + 4)
            mainBox.frame = finalMainFrame
            mainBox.baseFrame = finalMainFrame
            mainBox.layoutFrame = finalMainFrame
            y = mainStartY + mainBox.frame.height + 2
        }

        baseFlowSections = documentContentView.subviews.map { ($0, $0.frame) }
        baseDocumentHeight = y

        let layout = BodyLayout(top: topOffset, endOfContent: y, maxPanelHeight: adaptiveMaxPanelH)
        let footerH = layout.footerHeight
        let desiredScrollH = layout.scrollHeight
        documentContentView.frame = NSRect(x: 0, y: 0, width: docW, height: layout.contentHeight)
        lastCalculatedSize = NSSize(width: panelW, height: layout.panelHeight)
        rootContainer.frame = NSRect(x: 0, y: 0, width: lastCalculatedSize.width, height: lastCalculatedSize.height)
        scrollView.frame = NSRect(x: 0, y: topOffset, width: panelW, height: desiredScrollH)
        scrollView.hasVerticalScroller = layout.contentHeight > desiredScrollH + 1
        scrollView.hasHorizontalScroller = (!showNames && docW > panelW + 1)

        // Preserve user scroll offset cleanly across rebuilds (both X and Y, clamped to valid range).
        let maxScrollX = max(0, docW - panelW)
        let maxScrollY = max(0, layout.contentHeight - desiredScrollH)
        let clampedScrollX = min(max(0, savedScrollOrigin.x), maxScrollX)
        let clampedScrollY = min(max(0, savedScrollOrigin.y), maxScrollY)
        scrollView.contentView.scroll(to: NSPoint(x: clampedScrollX, y: clampedScrollY))
        scrollView.reflectScrolledClipView(scrollView.contentView)

        let footerY = lastCalculatedSize.height - footerH
        footerDivider.frame = NSRect(x: padX, y: footerY, width: viewportInnerW, height: 0.5)
        footerDivider.layer?.backgroundColor = legibilityPalette.dividerColor.cgColor
        footerDivider.isHidden = isInternalReleaseActive
        let memW: CGFloat = 54
        footerStatusLabel.frame = NSRect(x: padX, y: footerY + 6, width: max(36, viewportInnerW - memW - 4), height: 14)
        footerMemoryLabel.frame = NSRect(x: panelW - padX - memW, y: footerY + 6, width: memW, height: 14)
        footerMemoryLabel.stringValue = String(format: "%.1f MB", MemoryTelemetry.physicalFootprintMB())

        bottomReleaseBanner.frame = NSRect(x: padX, y: footerY + 1, width: viewportInnerW, height: footerH - 3)
        bottomReleaseLabel.frame = NSRect(x: 8, y: 4, width: viewportInnerW - 16, height: 16)
        bottomReleaseBanner.isHidden = !isInternalReleaseActive
        footerStatusLabel.isHidden = isInternalReleaseActive
        footerMemoryLabel.isHidden = isInternalReleaseActive

        // Reapply live top-bar `⌘+Drag` slot preview if an async probe rebuilt the body mid-drag
        if topBarDropTargetItem != nil, let gid = topBarPreviewGroupID, let idx = topBarPreviewIndex {
            highlightGroup(gid)
            applyLivePreviewAcrossGroups(excluding: nil, targetGroupID: gid, targetIndex: idx, animated: false)
        }
    }

    private func populateItems(
        _ subset: [MenuBarItem],
        into parent: NSView,
        layoutSpec: DragReorderLayout,
        iconSpacing: IconSpacingStyle,
        sourceGroupID: UUID?,
        isFromHiddenZone: Bool
    ) -> (tiles: [NicheItemTileView], endY: CGFloat) {
        var created: [NicheItemTileView] = []
        created.reserveCapacity(subset.count)
        for (idx, item) in subset.enumerated() {
            let frame = layoutSpec.slotFrame(at: idx)
            let tile = makeTile(
                item: item,
                frame: frame,
                iconSpacing: iconSpacing,
                sourceGroupID: sourceGroupID,
                isFromHiddenZone: isFromHiddenZone,
                isListMode: layoutSpec.isListMode
            )
            parent.addSubview(tile)
            tileViews.append(tile)
            created.append(tile)
        }
        return (created, layoutSpec.contentEndY(forSlotCount: subset.count))
    }

    private func makeTile(
        item: MenuBarItem,
        frame: NSRect,
        iconSpacing: IconSpacingStyle,
        sourceGroupID: UUID?,
        isFromHiddenZone: Bool,
        isListMode: Bool
    ) -> NicheItemTileView {
        let icon = engine.iconCapture.icon(for: item)
        let badgeText = isFromHiddenZone ? engine.badgeText(for: item) : nil
        let tile = NicheItemTileView(
            item: item,
            icon: icon,
            sourceGroupID: sourceGroupID,
            isFromHiddenZone: isFromHiddenZone,
            isListMode: isListMode,
            palette: legibilityPalette,
            iconSpacing: iconSpacing,
            badgeText: badgeText,
            frame: frame
        )
        tile.onLeftClick = { [weak self] clicked, tileView in
            self?.handleTileInvoke(clicked, from: tileView, rightClick: false, modifiers: tileView.lastClickModifiers)
        }
        tile.onRightClickAction = { [weak self] clicked, tileView in
            self?.handleTileInvoke(clicked, from: tileView, rightClick: true, modifiers: tileView.lastClickModifiers)
        }
        tile.onManagementMenu = { [weak self] clicked, groupID, event, view in
            self?.presentContextMenu(for: clicked, groupID: groupID, event: event, in: view)
        }
        tile.onHoverChanged = { [weak self] hovered, senderTile in
            guard let self else { return }
            if let hovered {
                // Single-owner hover invariant: strictly AT MOST ONE tile can ever be hovered at once!
                if let prev = self.activeHoveredTile, prev !== senderTile {
                    prev.setHovered(false)
                }
                self.activeHoveredTile = senderTile
                self.updateHoverFooter(for: hovered)
            } else {
                if self.activeHoveredTile === senderTile {
                    self.activeHoveredTile = nil
                    self.updateHoverFooter(for: nil)
                }
            }
        }
        tile.onDragBegan = { [weak self] draggedTile, pt in
            self?.beginInternalDrag(draggedTile, at: pt)
        }
        tile.onDragMoved = { [weak self] draggedTile, pt in
            self?.updateInternalDrag(draggedTile, at: pt)
        }
        tile.onDragEnded = { [weak self] draggedTile, pt in
            self?.endInternalDrag(draggedTile, at: pt)
        }
        return tile
    }

    private func populateInputSources(startY: CGFloat, padX: CGFloat, innerW: CGFloat, showNames: Bool, iconOnly: Bool) -> CGFloat {
        let sources = engine.inputSources.sources
        guard !sources.isEmpty else { return startY }
        let layout = InputSourcePillLayout.layoutFrames(
            count: sources.count,
            startY: startY,
            padX: padX,
            availableWidth: innerW,
            fullWidth: showNames,
            iconOnly: iconOnly
        )
        for (i, src) in sources.enumerated() where i < layout.frames.count {
            let icon = engine.inputSources.nativeIcon(forSourceID: src.id, preferAppIcon: true, pointSize: (showNames && !iconOnly) ? 21 : 20)
            let pill = InputSourcePillView(
                source: src,
                icon: icon,
                fullWidth: showNames,
                iconOnly: iconOnly,
                palette: legibilityPalette,
                frame: layout.frames[i]
            )
            pill.onSelect = { [weak self] sourceID in
                self?.handleInputSourceSelected(id: sourceID)
            }
            pill.onHoverChanged = { [weak self] hoveredSource in
                guard let self else { return }
                if let hoveredSource {
                    self.updateFooter(status: L10n.t("输入法 · \(hoveredSource.localizedName)", "Input · \(hoveredSource.localizedName)"))
                } else if self.activeHoveredTile == nil {
                    self.updateFooter(status: self.engine.lastStatusMessage)
                }
            }
            documentContentView.addSubview(pill)
        }
        return layout.endY
    }

    private func makeSectionHeader(title: String, count: Int, width: CGFloat) -> NSView {
        let row = FlippedView(frame: NSRect(x: 0, y: 0, width: width, height: 16))
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.systemFont(ofSize: 10.5, weight: legibilityPalette.usesTextHalo ? .semibold : .medium)
        applyTextStyle(to: label, color: legibilityPalette.secondaryInk)
        label.frame = NSRect(x: 0, y: 0, width: width - 30, height: 14)
        row.addSubview(label)

        let badge = NSTextField(labelWithString: "\(count)")
        badge.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        applyTextStyle(to: badge, color: legibilityPalette.tertiaryInk)
        badge.alignment = .right
        badge.frame = NSRect(x: width - 28, y: 0, width: 28, height: 14)
        row.addSubview(badge)
        return row
    }

    private func makeEmptyWell(text: String, width: CGFloat) -> NSView {
        let lblW = max(40, width - 18)
        let lbl = NSTextField(wrappingLabelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: 10.5)
        applyTextStyle(to: lbl, color: legibilityPalette.secondaryInk)
        let fittedH = max(26, ceil(lbl.sizeThatFits(NSSize(width: lblW, height: 120)).height))
        lbl.frame = NSRect(x: 9, y: 6, width: lblW, height: fittedH)

        let box = FlippedView(frame: NSRect(x: 0, y: 0, width: width, height: fittedH + 12))
        box.wantsLayer = true
        box.layer?.cornerRadius = 10
        box.layer?.backgroundColor = legibilityPalette.subtleWellColor.cgColor
        box.addSubview(lbl)
        return box
    }

    private func makeDivider(width: CGFloat) -> NSView {
        let line = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 0.5))
        line.wantsLayer = true
        line.layer?.backgroundColor = legibilityPalette.dividerColor.cgColor
        return line
    }

    // MARK: - Actions, Local Input Method Menu, & Cursor-Anchored Menu Mirroring

    private func handleTileInvoke(
        _ item: MenuBarItem,
        from tileView: NSView,
        rightClick: Bool,
        modifiers: NSEvent.ModifierFlags = []
    ) {
        // First-class instant native Input Method switcher right at the clicked tile!
        if item.isInputMethodItem {
            presentInputSourcePopoverMenu(at: tileView)
            return
        }

        guard !engine.isInvokingItem, let anchor = popupAnchor(for: tileView) else { return }
        engine.invokeItem(item, rightClick: rightClick, modifiers: modifiers, anchor: anchor) { [weak self] outcome in
            guard let self else { return }
            let alcovePanel = self.view.window as? AlcovePanel
            if outcome.method == "NativePopup" {
                if !self.store.settings.autoCloseAfterClick {
                    // Niche rests at level 24 (naturally below level-25 status panels & 101 menus).
                    // If the opened app panel is at level <= 24 (e.g. normal 0 or floating 3),
                    // order Niche strictly beneath it so the user can always interact with the app's panel.
                    alcovePanel?.yieldBelowWindow(outcome.popupWindowID, layer: outcome.popupLayer)
                }
            } else {
                alcovePanel?.restoreRestingLevel()
            }
            self.updateFooter(status: outcome.detail)
            if outcome.method == "Cancelled" {
                alcovePanel?.menuDidCancel()
            } else if outcome.success && self.store.settings.autoCloseAfterClick {
                self.onRequestDismiss?()
            }
        }
    }

    private func presentInputSourcePopoverMenu(at tileView: NSView) {
        engine.inputSources.refresh()
        let menu = NSMenu()
        for src in engine.inputSources.sources {
            let mi = NSMenuItem(
                title: src.localizedName,
                action: #selector(ctxSelectInputSource(_:)),
                keyEquivalent: ""
            )
            mi.target = self
            mi.representedObject = src.id
            mi.state = src.isSelected ? .on : .off
            if let nativeImg = engine.inputSources.nativeIcon(forSourceID: src.id, preferAppIcon: false, pointSize: 16) {
                mi.image = InputSourceBridge.menuIconCanvas(nativeImg)
            }
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let prefs = NSMenuItem(title: L10n.t("打开键盘输入法设置…", "Open Keyboard Input Settings…"), action: #selector(ctxOpenKeyboardSettings), keyEquivalent: "")
        prefs.target = self
        menu.addItem(prefs)

        guard let anchor = popupAnchor(for: tileView)?.menuPoint else { return }
        suppressNextMenuAppRestore = false
        isLocalMenuActive = true
        let res = MenuPopupPresenter.popUp(menu, atScreenPoint: anchor, in: tileView) { [weak self] in
            !(self?.suppressNextMenuAppRestore ?? false)
        }
        isLocalMenuActive = false
        if !res.didSelect {
            (view.window as? AlcovePanel)?.menuDidCancel()
        }
        if needsDeferredRebuild {
            needsDeferredRebuild = false
            reloadData()
        }
    }

    @objc private func ctxSelectInputSource(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if engine.inputSources.select(id: id) {
            engine.syncNativeInputSourceIcons()
            if let src = engine.inputSources.sources.first(where: { $0.id == id }) {
                engine.setStatus(L10n.t("已切换输入法：\(src.localizedName)", "Switched input source: \(src.localizedName)"))
            }
            reloadData()
            if store.settings.autoCloseAfterClick {
                onRequestDismiss?()
            }
        }
    }

    @objc private func ctxOpenKeyboardSettings() {
        suppressNextMenuAppRestore = true
        InputSourceBridge.openKeyboardInputSettings()
        if store.settings.autoCloseAfterClick {
            onRequestDismiss?()
        }
    }

    private func popupAnchor(for tile: NSView) -> PopupAnchor? {
        guard let window = tile.window, let screen = window.screen ?? NSScreen.main else { return nil }
        let icon = (tile as? NicheItemTileView)?.iconFrame ?? tile.bounds
        return PopupAnchor(icon: window.convertToScreen(tile.convert(icon, to: nil)), screen: screen)
    }

    // MARK: - Live Animated Drag-Reorder & Release (Real-Time Empty Slot Preview!)

    private func aliasKeys(forItemID itemID: String) -> [String] {
        let parts = itemID.split(separator: "#")
        let bid = parts.first.map(String.init) ?? itemID
        let idx = parts.count > 1 ? String(parts[1]) : "0"
        return (engine.bundleAliasMap()[bid] ?? []).map { "\($0)#\(idx)" }
    }

    private func beginInternalDrag(_ tile: NicheItemTileView, at screenPoint: CGPoint) {
        onInternalDragStateChanged?(true)
        let icon = engine.iconCapture.icon(for: tile.item)
        dragGhost.show(icon: icon, at: screenPoint, reduceMotion: store.settings.reduceMotion)

        // Hide the dragged tile in place while keeping it in the view hierarchy so AppKit
        // continues delivering mouseDragged/mouseUp events — the dashed placeholder now marks the slot!
        tile.alphaValue = 0.0

        let origIndex: Int?
        let initialZone: DragTargetZone
        if tile.isFromHiddenZone, let gid = tile.sourceGroupID {
            let idx = groupContainers.first(where: { $0.groupID == gid })?.tiles.firstIndex(where: { $0 === tile })
            origIndex = idx
            initialZone = idx.map { .group(gid, $0) } ?? .none
        } else {
            let idx = mainBarContainer?.tiles.firstIndex(where: { $0 === tile })
            origIndex = idx
            initialZone = idx.map { .mainBarReorder($0) } ?? .none
        }

        activeDragSession = InternalDragSession(
            tile: tile,
            sourceGroupID: tile.sourceGroupID,
            originalIndexInSource: origIndex,
            targetZone: initialZone,
            lastAppliedZone: initialZone
        )

        if tile.isFromHiddenZone {
            isInternalReleaseActive = true
            isReleaseTargeted = false
            updateBottomReleaseStyle(active: false)
            // Swap quiet footer for sleek bottom release pill without rebuilding active dragged views
            footerStatusLabel.isHidden = true
            footerMemoryLabel.isHidden = true
            bottomReleaseBanner.isHidden = false
            if store.settings.reduceMotion {
                bottomReleaseBanner.alphaValue = 1.0
            } else {
                bottomReleaseBanner.alphaValue = 0.0
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.12
                    self.bottomReleaseBanner.animator().alphaValue = 1.0
                }
            }
            applyLiveZonePreview(initialZone, excluding: tile, animated: false)
        } else {
            updateFooter(status: L10n.t(
                "左右拖动同步顶栏顺序，或拖入上方收纳「\(tile.item.displayLabel)」",
                "Drag to reorder menu bar, or drop above to tuck \(tile.item.displayLabel)"
            ))
            applyLiveZonePreview(initialZone, excluding: tile, animated: false)
        }
    }

    private func updateInternalDrag(_ tile: NicheItemTileView, at screenPoint: CGPoint) {
        dragGhost.move(to: screenPoint)
        guard var session = activeDragSession else { return }

        let nextZone: DragTargetZone
        if tile.isFromHiddenZone {
            let mainBarSlot = hitTestMainBarSlot(atScreenPoint: screenPoint, excluding: nil)
            let overMainBar = (mainBarSlot != nil) || isPointInMainBarContainer(screenPoint)
            let overBottomPillOrTopBar = isPointInReleasePillOrTopBar(screenPoint)
            let overRelease = overMainBar || overBottomPillOrTopBar

            mainBarContainer?.setTargeted(overMainBar)
            if overRelease != isReleaseTargeted {
                isReleaseTargeted = overRelease
                updateBottomReleaseStyle(active: overRelease)
            }
            if let mainBarSlot {
                highlightGroup(nil)
                highlightTile(nil)
                nextZone = .releaseAtMainBarSlot(mainBarSlot)
            } else if overRelease {
                highlightGroup(nil)
                highlightTile(nil)
                nextZone = .release
            } else if let hit = hitTestGroupSlot(atScreenPoint: screenPoint, excluding: tile) {
                highlightGroup(hit.group.groupID)
                highlightTile(nil)
                nextZone = .group(hit.group.groupID, hit.slotIndex)
            } else if case .group(let prevGid, _) = session.targetZone,
                      isPointInsideScrollViewport(screenPoint) {
                // Keep the current group slot steady while crossing a thin inter-group divider so drag never flickers back!
                highlightGroup(prevGid)
                highlightTile(nil)
                nextZone = session.targetZone
            } else {
                highlightGroup(nil)
                highlightTile(nil)
                if let gid = session.sourceGroupID, let idx = session.originalIndexInSource {
                    nextZone = .group(gid, idx)
                } else {
                    nextZone = .none
                }
            }
        } else {
            // Dragging an icon from "Shown in Menu Bar":
            // - Hovering over any tucked group opens a slot there (tuck & hide on drop)
            // - Hovering inside "Shown in Menu Bar" opens a live slot there (sync real macOS top bar on drop!)
            if let hit = hitTestGroupSlot(atScreenPoint: screenPoint, excluding: tile) {
                highlightGroup(hit.group.groupID)
                mainBarContainer?.setTargeted(false)
                nextZone = .group(hit.group.groupID, hit.slotIndex)
            } else if let mainSlot = hitTestMainBarSlot(atScreenPoint: screenPoint, excluding: tile) {
                highlightGroup(nil)
                mainBarContainer?.setTargeted(true)
                nextZone = .mainBarReorder(mainSlot)
            } else {
                highlightGroup(nil)
                mainBarContainer?.setTargeted(false)
                if let orig = session.originalIndexInSource {
                    nextZone = .mainBarReorder(orig)
                } else {
                    nextZone = .none
                }
            }
        }

        session.targetZone = nextZone
        if session.lastAppliedZone != nextZone {
            session.lastAppliedZone = nextZone
            applyLiveZonePreview(nextZone, excluding: tile, animated: !store.settings.reduceMotion)
        }
        activeDragSession = session
    }

    private func isPointInsideScrollViewport(_ screenPoint: CGPoint) -> Bool {
        guard let win = view.window else { return false }
        let winPt = win.convertPoint(fromScreen: screenPoint)
        let scrollLocal = scrollView.convert(winPt, from: nil)
        return scrollView.bounds.insetBy(dx: -12, dy: -6).contains(scrollLocal)
    }

    private func endInternalDrag(_ tile: NicheItemTileView, at screenPoint: CGPoint) {
        dragGhost.dismiss(reduceMotion: store.settings.reduceMotion)
        let session = activeDragSession
        activeDragSession = nil
        tile.alphaValue = 1.0

        let finalZone: DragTargetZone = {
            if tile.isFromHiddenZone {
                if let mainBarSlot = hitTestMainBarSlot(atScreenPoint: screenPoint, excluding: nil) {
                    return .releaseAtMainBarSlot(mainBarSlot)
                }
                if isPointInMainBarContainer(screenPoint) || isPointInReleasePillOrTopBar(screenPoint) {
                    return .release
                }
                if let hit = hitTestGroupSlot(atScreenPoint: screenPoint, excluding: tile) {
                    return .group(hit.group.groupID, hit.slotIndex)
                }
                return session?.targetZone ?? .none
            } else {
                if let hit = hitTestGroupSlot(atScreenPoint: screenPoint, excluding: tile) {
                    return .group(hit.group.groupID, hit.slotIndex)
                }
                if let mainSlot = hitTestMainBarSlot(atScreenPoint: screenPoint, excluding: tile) {
                    return .mainBarReorder(mainSlot)
                }
                return session?.targetZone ?? .none
            }
        }()

        let snapshotMainItems = mainBarContainer?.tiles.map(\.item) ?? []

        isInternalReleaseActive = false
        isReleaseTargeted = false
        bottomReleaseBanner.isHidden = true
        footerStatusLabel.isHidden = false
        footerMemoryLabel.isHidden = false
        mainBarContainer?.setTargeted(false)
        mainBarContainer?.hidePlaceholderImmediately()
        for g in groupContainers { g.hidePlaceholderImmediately() }
        highlightGroup(nil)
        highlightTile(nil)
        onInternalDragStateChanged?(false)

        switch finalZone {
        case .release:
            engine.releaseItem(tile.item)

        case .releaseAtMainBarSlot(let targetSlot):
            engine.releaseItem(tile.item, toMainBarSlot: targetSlot, among: snapshotMainItems)

        case .group(let targetGroupID, let targetSlot):
            guard let targetGroup = groupContainers.first(where: { $0.groupID == targetGroupID }) else {
                reloadData()
                return
            }
            let otherTiles = targetGroup.tiles.filter { $0 !== tile }
            let otherLiveKeys = otherTiles.map(\.item.id)
            let beforeKey = DragReorderLayout.insertionAnchorKey(
                forTargetSlot: targetSlot,
                otherLiveKeys: otherLiveKeys
            )
            let beforeAliases = beforeKey.map { aliasKeys(forItemID: $0) } ?? []
            if !tile.isFromHiddenZone {
                engine.tuckItem(
                    tile.item,
                    intoGroupID: targetGroupID,
                    beforeKey: beforeKey,
                    beforeAliases: beforeAliases
                )
            } else {
                let itemAliases = aliasKeys(forItemID: tile.item.id)
                store.moveItem(
                    key: tile.item.id,
                    toGroupID: targetGroupID,
                    before: beforeKey,
                    removingAliases: itemAliases,
                    beforeAliases: beforeAliases,
                    liveOrderInTargetGroup: otherLiveKeys
                )
                engine.setStatus(L10n.t("已调整 Niche 排序", "Updated Niche order"))
                reloadData()
            }

        case .mainBarReorder(let targetSlot):
            if let orig = session?.originalIndexInSource, orig != targetSlot {
                engine.reorderMainBarItem(tile.item, fromSlot: orig, toSlot: targetSlot, among: snapshotMainItems)
            } else {
                reloadData()
            }

        case .none:
            reloadData()
        }
    }

    private func applyLiveZonePreview(
        _ zone: DragTargetZone,
        excluding draggedTile: NicheItemTileView?,
        animated: Bool
    ) {
        switch zone {
        case .group(let gid, let idx):
            let mainH = mainBarContainer?.applyLiveReorderPreview(excluding: draggedTile, placeholderIndex: nil, animated: animated)
            applyLivePreviewAcrossGroups(excluding: draggedTile, targetGroupID: gid, targetIndex: idx, mainBarHeight: mainH, animated: animated)
        case .mainBarReorder(let idx):
            let mainH = mainBarContainer?.applyLiveReorderPreview(excluding: draggedTile, placeholderIndex: idx, animated: animated)
            applyLivePreviewAcrossGroups(excluding: draggedTile, targetGroupID: nil, targetIndex: nil, mainBarHeight: mainH, animated: animated)
        case .releaseAtMainBarSlot(let idx):
            // Live empty slot preview inside "Shown in Menu Bar" when dragging a tucked icon down to restore!
            let mainH = mainBarContainer?.applyLiveReorderPreview(excluding: nil, placeholderIndex: idx, animated: animated)
            applyLivePreviewAcrossGroups(excluding: draggedTile, targetGroupID: nil, targetIndex: nil, mainBarHeight: mainH, animated: animated)
        case .release, .none:
            let mainH = mainBarContainer?.applyLiveReorderPreview(excluding: draggedTile, placeholderIndex: nil, animated: animated)
            applyLivePreviewAcrossGroups(excluding: draggedTile, targetGroupID: nil, targetIndex: nil, mainBarHeight: mainH, animated: animated)
        }
    }

    /// Updates tile positions, placeholder slot, and vertical container flow smoothly across all groups
    /// AND the bottom "Shown in Menu Bar" section.
    private func applyLivePreviewAcrossGroups(
        excluding draggedTile: NicheItemTileView?,
        targetGroupID: UUID?,
        targetIndex: Int?,
        mainBarHeight: CGFloat? = nil,
        animated: Bool
    ) {
        var desiredGroupHeights: [ObjectIdentifier: CGFloat] = [:]
        for g in groupContainers {
            let pIdx = (g.groupID == targetGroupID) ? targetIndex : nil
            let neededH = g.applyLiveReorderPreview(excluding: draggedTile, placeholderIndex: pIdx, animated: animated)
            desiredGroupHeights[ObjectIdentifier(g)] = neededH
        }

        // Shift subsequent sections (dividers, lower groups, input bar, mainBarContainer) smoothly
        // whenever cross-group / main-bar preview temporarily adds or removes a row.
        var runningDeltaY: CGFloat = 0
        var targetFrames: [(NSView, NSRect)] = []
        for (sectionView, baseRect) in baseFlowSections {
            var newRect = baseRect
            newRect.origin.y += runningDeltaY
            if let groupView = sectionView as? AlcoveGroupContainerView,
               let neededH = desiredGroupHeights[ObjectIdentifier(groupView)] {
                let deltaH = neededH - baseRect.height
                newRect.size.height = neededH
                groupView.layoutFrame = newRect
                runningDeltaY += deltaH
            } else if let mainBox = sectionView as? MainBarDropContainerView {
                if let mainBarHeight {
                    let deltaH = mainBarHeight - baseRect.height
                    newRect.size.height = mainBarHeight
                    runningDeltaY += deltaH
                }
                mainBox.layoutFrame = newRect
            }
            targetFrames.append((sectionView, newRect))
        }

        let newDocH = max(baseDocumentHeight, baseDocumentHeight + runningDeltaY)
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                for (v, f) in targetFrames {
                    v.animator().frame = f
                }
            }
        } else {
            for (v, f) in targetFrames {
                v.frame = f
            }
        }
        documentContentView.frame.size.height = newDocH
    }

    private func isPointInMainBarContainer(_ screenPoint: CGPoint) -> Bool {
        guard let win = view.window, let mainBox = mainBarContainer else { return false }
        let winPt = win.convertPoint(fromScreen: screenPoint)
        let scrollLocal = scrollView.convert(winPt, from: nil)
        guard scrollView.bounds.insetBy(dx: -8, dy: -4).contains(scrollLocal) else { return false }
        let docPt = documentContentView.convert(winPt, from: nil)
        return mainBox.layoutFrame.contains(docPt)
    }

    private func hitTestMainBarSlot(
        atScreenPoint screenPoint: CGPoint,
        excluding draggedTile: NicheItemTileView?
    ) -> Int? {
        guard let win = view.window,
              let mainBox = mainBarContainer,
              !mainBarCollapsed,
              let spec = mainBox.layoutSpec else {
            return nil
        }
        let winPt = win.convertPoint(fromScreen: screenPoint)
        let scrollLocal = scrollView.convert(winPt, from: nil)
        guard scrollView.bounds.insetBy(dx: -12, dy: -6).contains(scrollLocal) else { return nil }
        let docPt = documentContentView.convert(winPt, from: nil)
        guard mainBox.layoutFrame.insetBy(dx: -6, dy: -2).contains(docPt) else { return nil }
        let localPt = CGPoint(
            x: docPt.x - mainBox.layoutFrame.minX,
            y: docPt.y - mainBox.layoutFrame.minY
        )
        let otherCount = mainBox.tiles.filter { $0 !== draggedTile }.count
        return spec.targetSlotIndex(at: localPt, itemCountExcludingDragged: otherCount)
    }

    private func isPointInReleasePillOrTopBar(_ screenPoint: CGPoint) -> Bool {
        // Either inside the bottom release pill OR dragged upward onto the macOS top menu bar
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(screenPoint) }) ?? NSScreen.main {
            if screenPoint.y >= screen.visibleFrame.maxY - 6 {
                return true
            }
        }
        guard let win = view.window, !bottomReleaseBanner.isHidden else { return false }
        let winPt = win.convertPoint(fromScreen: screenPoint)
        let localPt = rootContainer.convert(winPt, from: nil)
        // Strictly no upward bleed (`dy: 0`) so dragging near the bottom group never triggers accidental release.
        return bottomReleaseBanner.frame.insetBy(dx: -4, dy: 0).contains(localPt)
    }

    private func hitTestGroupSlot(
        atScreenPoint screenPoint: CGPoint,
        excluding draggedTile: NicheItemTileView?
    ) -> (group: AlcoveGroupContainerView, slotIndex: Int)? {
        guard let win = view.window else { return nil }
        let winPt = win.convertPoint(fromScreen: screenPoint)
        // Ensure pointer lies within the visible clip rect of scrollView (or header drop region)
        let scrollLocal = scrollView.convert(winPt, from: nil)
        guard scrollView.bounds.insetBy(dx: -12, dy: -6).contains(scrollLocal) else { return nil }
        let docPt = documentContentView.convert(winPt, from: nil)
        for groupView in groupContainers {
            let hitRect = groupView.layoutFrame.insetBy(dx: -6, dy: -2)
            if hitRect.contains(docPt) {
                let localPt = CGPoint(
                    x: docPt.x - groupView.layoutFrame.minX,
                    y: docPt.y - groupView.layoutFrame.minY
                )
                let otherCount = groupView.tiles.filter { $0 !== draggedTile }.count
                let slotIdx = groupView.layoutSpec.targetSlotIndex(
                    at: localPt,
                    itemCountExcludingDragged: otherCount
                )
                return (groupView, slotIdx)
            }
        }
        return nil
    }

    private func hitTestGroupID(atScreenPoint screenPoint: CGPoint) -> UUID? {
        hitTestGroupSlot(atScreenPoint: screenPoint, excluding: nil)?.group.groupID
    }

    private func highlightGroup(_ groupID: UUID?) {
        highlightedGroupID = groupID
        for g in groupContainers {
            g.setTargeted(g.groupID == groupID)
        }
    }

    private func highlightTile(_ tileKey: String?) {
        highlightedTileKey = tileKey
        for t in tileViews {
            t.setDropHighlighted(t.item.id == tileKey)
        }
    }

    // MARK: - Option + Right-Click Niche Management Menu

    private func presentContextMenu(for item: MenuBarItem, groupID: UUID?, event: NSEvent, in view: NSView) {
        let menu = NSMenu()

        if item.isInputMethodItem {
            let openInput = NSMenuItem(title: L10n.t("切换输入法…", "Switch Input Source…"), action: #selector(ctxOpenInputMenu(_:)), keyEquivalent: "")
            openInput.target = self
            openInput.representedObject = view
            menu.addItem(openInput)
        } else {
            let openItem = NSMenuItem(title: L10n.t("触发原生菜单（左键）", "Primary Click (Left)"), action: #selector(ctxInvokeLeft(_:)), keyEquivalent: "")
            openItem.target = self
            openItem.representedObject = (item, view)
            menu.addItem(openItem)

            let rightItem = NSMenuItem(title: L10n.t("展开右键菜单", "Secondary Click (Right)"), action: #selector(ctxInvokeRight(_:)), keyEquivalent: "")
            rightItem.target = self
            rightItem.representedObject = (item, view)
            menu.addItem(rightItem)

            let activateItem = NSMenuItem(title: L10n.t("打开 / 激活应用", "Open / Activate App"), action: #selector(ctxActivateApp(_:)), keyEquivalent: "")
            activateItem.target = self
            activateItem.representedObject = item
            menu.addItem(activateItem)
        }

        menu.addItem(.separator())

        if item.isInHiddenZone {
            if store.groups.count > 1 {
                let moveParent = NSMenuItem(title: L10n.t("移动到分组", "Move to Group"), action: nil, keyEquivalent: "")
                let sub = NSMenu()
                for g in store.groups where g.id != groupID {
                    let mi = NSMenuItem(title: L10n.displayGroupName(g.name), action: #selector(ctxMoveToGroup(_:)), keyEquivalent: "")
                    mi.target = self
                    mi.representedObject = (item.id, g.id)
                    sub.addItem(mi)
                }
                moveParent.submenu = sub
                menu.addItem(moveParent)
            }

            let releaseMI = NSMenuItem(title: L10n.t("放回主菜单栏", "Restore to Menu Bar"), action: #selector(ctxRelease(_:)), keyEquivalent: "")
            releaseMI.target = self
            releaseMI.representedObject = item
            menu.addItem(releaseMI)
        } else {
            for g in store.groups {
                let title = store.groups.count == 1
                    ? L10n.t("收纳到 Niche", "Tuck into Niche")
                    : L10n.t("收纳到「\(L10n.displayGroupName(g.name))」", "Tuck into “\(L10n.displayGroupName(g.name))”")
                let tuckMI = NSMenuItem(title: title, action: #selector(ctxTuck(_:)), keyEquivalent: "")
                tuckMI.target = self
                tuckMI.representedObject = (item, g.id)
                menu.addItem(tuckMI)
            }
        }

        if item.key.bundleID != (Bundle.main.bundleIdentifier ?? "dev.niche.app") {
            menu.addItem(.separator())
            let ignoreMI = NSMenuItem(
                title: L10n.t("在 Niche 中忽略此应用", "Ignore in Niche"),
                action: #selector(ctxIgnore(_:)),
                keyEquivalent: ""
            )
            ignoreMI.target = self
            ignoreMI.representedObject = item
            menu.addItem(ignoreMI)
        }

        let screenPt = event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        suppressNextMenuAppRestore = false
        isLocalMenuActive = true
        let res = MenuPopupPresenter.popUp(menu, atScreenPoint: screenPt, in: view) { [weak self] in
            !(self?.suppressNextMenuAppRestore ?? false)
        }
        isLocalMenuActive = false
        if !res.didSelect {
            (self.view.window as? AlcovePanel)?.menuDidCancel()
        }
        if needsDeferredRebuild {
            needsDeferredRebuild = false
            reloadData()
        }
    }

    @objc private func ctxOpenInputMenu(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? NSView {
            presentInputSourcePopoverMenu(at: v)
        }
    }

    @objc private func ctxInvokeLeft(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? (MenuBarItem, NSView) else { return }
        suppressNextMenuAppRestore = true
        handleTileInvoke(pair.0, from: pair.1, rightClick: false)
    }

    @objc private func ctxActivateApp(_ sender: NSMenuItem) {
        guard let item = sender.representedObject as? MenuBarItem else { return }
        suppressNextMenuAppRestore = true
        engine.activateApplication(for: item)
    }

    @objc private func ctxInvokeRight(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? (MenuBarItem, NSView) else { return }
        suppressNextMenuAppRestore = true
        handleTileInvoke(pair.0, from: pair.1, rightClick: true)
    }

    @objc private func ctxMoveToGroup(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? (String, UUID) else { return }
        store.moveItem(key: pair.0, toGroupID: pair.1, before: nil, removingAliases: aliasKeys(forItemID: pair.0))
        reloadData()
    }

    @objc private func ctxRelease(_ sender: NSMenuItem) {
        guard let item = sender.representedObject as? MenuBarItem else { return }
        engine.releaseItem(item)
        reloadData()
    }

    @objc private func ctxTuck(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? (MenuBarItem, UUID) else { return }
        engine.tuckItem(pair.0, intoGroupID: pair.1)
        reloadData()
    }

    @objc private func ctxIgnore(_ sender: NSMenuItem) {
        guard let item = sender.representedObject as? MenuBarItem else { return }
        engine.ignoreBundle(item.key.bundleID, appPath: item.appPath)
        reloadData()
    }

    private func presentUpdatePillContextMenu(
        for banner: GitHubReleaseUpdater.PanelUpdateBanner,
        event: NSEvent,
        in view: NSView
    ) {
        let menu = NSMenu()
        let openTitle = banner.isReadyToInstall
            ? L10n.t("立即重启更新至 \(banner.tagName)", "Restart & Update to \(banner.tagName)")
            : L10n.t("前往查看并更新 \(banner.tagName)…", "View & Update to \(banner.tagName)…")
        let openMI = NSMenuItem(title: openTitle, action: #selector(ctxOpenUpdateFromPill(_:)), keyEquivalent: "")
        openMI.target = self
        openMI.representedObject = banner
        menu.addItem(openMI)

        menu.addItem(.separator())

        let snoozeMI = NSMenuItem(
            title: L10n.t("本版本暂不提示", "Snooze This Version"),
            action: #selector(ctxDismissUpdateBanner(_:)),
            keyEquivalent: ""
        )
        snoozeMI.target = self
        snoozeMI.representedObject = banner.tagName
        menu.addItem(snoozeMI)

        let screenPt = event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        suppressNextMenuAppRestore = false
        isLocalMenuActive = true
        let res = MenuPopupPresenter.popUp(menu, atScreenPoint: screenPt, in: view) { [weak self] in
            !(self?.suppressNextMenuAppRestore ?? false)
        }
        isLocalMenuActive = false
        if !res.didSelect {
            (self.view.window as? AlcovePanel)?.menuDidCancel()
        }
        if needsDeferredRebuild {
            needsDeferredRebuild = false
            reloadData()
        }
    }

    @objc private func ctxOpenUpdateFromPill(_ sender: NSMenuItem) {
        guard let banner = sender.representedObject as? GitHubReleaseUpdater.PanelUpdateBanner else { return }
        suppressNextMenuAppRestore = true
        onUpdateBannerClicked?(banner)
    }

    @objc private func ctxDismissUpdateBanner(_ sender: NSMenuItem) {
        guard let tag = sender.representedObject as? String else { return }
        onDismissUpdateBanner?(tag)
    }

    @objc private func handleModeToggle() {
        var s = store.settings
        s.showAppNames.toggle()
        store.settings = s
        reloadData()
    }

    @objc private func handleSettingsClick() {
        onRequestOpenSettings?()
    }

    @objc private func handleNativePermGrantClicked() {
        switch activePermissionNotice ?? engine.activePermissionNotice {
        case .accessibility:
            AXDiscoveryService.openAccessibilitySettings()
            onRequestDismiss?()
        case .nativeHide:
            if engine.nativeHider.requestScopedFileAccessViaOpenPanel() {
                engine.reconcileOnLaunch()
                reloadData()
            }
        case .liveActivityConfig:
            if engine.protectionOverrideHider.requestUniversalAccessFilePermission() {
                engine.applyProtectionOverrideSettings()
                reloadData()
            }
        case nil:
            reloadData()
        }
    }

    @objc private func handleResumeHidingClicked() {
        engine.setHidingPaused(false)
        reloadData()
    }

    @objc private func handleToggleMainBarSection() {
        mainBarCollapsed.toggle()
        reloadData()
    }

    private func handleInputSourceSelected(id: String) {
        if engine.inputSources.select(id: id) {
            engine.syncNativeInputSourceIcons()
            if let src = engine.inputSources.sources.first(where: { $0.id == id }) {
                engine.setStatus(L10n.t("已切换输入法：\(src.localizedName)", "Switched input source: \(src.localizedName)"))
            }
            reloadData()
        }
    }

    public func updateFooter(status: String) {
        footerStatusLabel.stringValue = status
        footerStatusLabel.toolTip = status
        footerMemoryLabel.stringValue = String(format: "%.1f MB", MemoryTelemetry.physicalFootprintMB())
    }

    private func updateHoverFooter(for hovered: MenuBarItem?) {
        guard let hovered else {
            updateFooter(status: engine.lastStatusMessage)
            return
        }
        let label: String
        if hovered.isInputMethodItem,
           let active = engine.inputSources.sources.first(where: \.isSelected) {
            label = L10n.t("输入法 · \(active.localizedName)", "Input · \(active.localizedName)")
        } else {
            label = hovered.displayLabel
        }
        updateFooter(status: L10n.t("\(label)  ·  左/右键展开 · ⌥右键管理", "\(label)  ·  Click to open · ⌥Right-click to manage"))
    }

    /// Clears stale AppKit `NSTrackingArea` hover highlights during mouse-wheel / trackpad scrolling
    /// and highlights ONLY the single tile (if any) currently beneath the live pointer inside the scroll viewport.
    private func syncHoverAfterScroll() {
        guard activeDragSession == nil, let win = view.window, win.isVisible else {
            clearAllTileHovers()
            return
        }
        let mouseInWin = win.convertPoint(fromScreen: NSEvent.mouseLocation)
        let mouseInScroll = scrollView.convert(mouseInWin, from: nil)
        guard scrollView.bounds.contains(mouseInScroll) else {
            clearAllTileHovers()
            return
        }
        var hitTile: NicheItemTileView?
        for tile in tileViews {
            let local = tile.convert(mouseInWin, from: nil)
            if tile.bounds.contains(local) {
                hitTile = tile
                break
            }
        }
        let prevHovered = activeHoveredTile
        for tile in tileViews where tile !== hitTile {
            tile.setHovered(false)
        }
        if let hitTile {
            hitTile.setHovered(true)
            activeHoveredTile = hitTile
            if prevHovered !== hitTile {
                updateHoverFooter(for: hitTile.item)
            }
        } else {
            activeHoveredTile = nil
            if prevHovered != nil {
                updateHoverFooter(for: nil)
            }
        }
    }

    private func clearAllTileHovers() {
        let hadHover = activeHoveredTile != nil
        for tile in tileViews {
            tile.setHovered(false)
        }
        activeHoveredTile = nil
        if hadHover {
            updateHoverFooter(for: nil)
        }
    }
}
