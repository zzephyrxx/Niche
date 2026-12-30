import AppKit
import NicheCore
import NicheMenuBarEngine
import QuartzCore

private class FlippedView: NSView {
    override var isFlipped: Bool { true }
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

    func show(icon: NSImage, at screenPoint: CGPoint) {
        imageView.image = icon
        imageView.contentTintColor = icon.isTemplate ? NSColor.labelColor.withAlphaComponent(0.95) : nil
        move(to: screenPoint)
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

    func dismiss() {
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
    var onHoverChanged: ((MenuBarItem?) -> Void)?
    var onDragBegan: ((NicheItemTileView, CGPoint) -> Void)?
    var onDragMoved: ((NicheItemTileView, CGPoint) -> Void)?
    var onDragEnded: ((NicheItemTileView, CGPoint) -> Void)?

    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isDropHighlighted = false
    private var mouseDownScreenPoint: CGPoint?
    private var didStartDrag = false

    private let iconView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let warnDot = NSView()

    init(
        item: MenuBarItem,
        icon: NSImage,
        sourceGroupID: UUID?,
        isFromHiddenZone: Bool,
        isListMode: Bool,
        palette: AlcoveLegibilityPalette,
        frame: NSRect
    ) {
        self.item = item
        self.sourceGroupID = sourceGroupID
        self.isFromHiddenZone = isFromHiddenZone
        self.isListMode = isListMode
        self.palette = palette
        super.init(frame: frame)

        wantsLayer = true
        layer?.cornerRadius = isListMode ? 8 : 11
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
            let boxW: CGFloat = isTemplateGlyph ? 26 : 30
            let boxH: CGFloat = isTemplateGlyph ? 20 : 30
            iconView.frame = NSRect(x: (frame.width - boxW) / 2, y: (frame.height - boxH) / 2, width: boxW, height: boxH)
        }

        updateVisualAppearance()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func setDropHighlighted(_ highlighted: Bool) {
        guard isDropHighlighted != highlighted else { return }
        isDropHighlighted = highlighted
        updateVisualAppearance()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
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
        isHovered = true
        updateVisualAppearance()
        onHoverChanged?(item)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateVisualAppearance()
        onHoverChanged?(nil)
    }

    private var pendingRightClick = false
    var isTrackingClick: Bool { mouseDownScreenPoint != nil || pendingRightClick }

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
        if pendingRightClick {
            rightMouseUp(with: event)
            return
        }
        guard mouseDownScreenPoint != nil else { return }
        let current = window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        if didStartDrag {
            alphaValue = 1.0
            didStartDrag = false
            mouseDownScreenPoint = nil
            onDragEnded?(self, current)
        } else {
            mouseDownScreenPoint = nil
            if bounds.contains(convert(event.locationInWindow, from: nil)) {
                onLeftClick?(item, self)
            }
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard let onLeftClick else { return false }
        onLeftClick(item, self)
        return true
    }

    override func accessibilityPerformShowMenu() -> Bool {
        guard let onRightClickAction else { return false }
        onRightClickAction(item, self)
        return true
    }

    override func rightMouseDown(with event: NSEvent) {
        pendingRightClick = !event.modifierFlags.contains(.option)
        if !pendingRightClick {
            onManagementMenu?(item, sourceGroupID, event, self)
        }
    }

    override func rightMouseUp(with event: NSEvent) {
        guard pendingRightClick else { return }
        pendingRightClick = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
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

/// Group container box that visually highlights when a dragged icon hovers over it.
@MainActor
private final class AlcoveGroupContainerView: FlippedView {
    let groupID: UUID
    private var isTargeted = false

    init(groupID: UUID, frame: NSRect) {
        self.groupID = groupID
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func setTargeted(_ targeted: Bool) {
        guard isTargeted != targeted else { return }
        isTargeted = targeted
        layer?.backgroundColor = targeted
            ? NSColor.controlAccentColor.withAlphaComponent(0.11).cgColor
            : NSColor.clear.cgColor
        layer?.borderWidth = targeted ? 1.0 : 0.0
        layer?.borderColor = targeted
            ? NSColor.controlAccentColor.withAlphaComponent(0.55).cgColor
            : NSColor.clear.cgColor
    }
}

/// Bottom Main Menu Bar container that highlights as a natural release target when dragging a tucked icon down.
@MainActor
private final class MainBarDropContainerView: FlippedView {
    private var isTargeted = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func setTargeted(_ targeted: Bool) {
        guard isTargeted != targeted else { return }
        isTargeted = targeted
        layer?.backgroundColor = targeted
            ? NSColor.controlAccentColor.withAlphaComponent(0.11).cgColor
            : NSColor.clear.cgColor
        layer?.borderWidth = targeted ? 1.0 : 0.0
        layer?.borderColor = targeted
            ? NSColor.controlAccentColor.withAlphaComponent(0.55).cgColor
            : NSColor.clear.cgColor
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
    public var onInternalDragStateChanged: ((Bool) -> Void)?
    public private(set) var isLocalMenuActive: Bool = false

    // Minimalist FanBar-inspired header (SVG emblem + title + live status dot & count + right-edge aligned tools)
    private let rootContainer = FlippedView()
    private let headerLogoView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "Niche")
    private let statusDotView = NSView()
    private let statusCountLabel = NSTextField(labelWithString: "")
    private let modeButton = MinimalHoverIconButton()
    private let settingsButton = MinimalHoverIconButton()
    private let footerDivider = NSView()

    // Top-bar Cmd+Drag drop-in banner (positioned strictly BELOW header — never overlaps!)
    private let topDropBanner = NSView()
    private let topDropLabel = NSTextField(labelWithString: "")

    // Bottom drag-to-release pill (replaces quiet footer during tucked-item drag — ZERO header overlap!)
    private let bottomReleaseBanner = NSView()
    private let bottomReleaseLabel = NSTextField(labelWithString: "")

    // Compact 1-click macOS 27 native permission callout (auto-hides once granted)
    private let permCallout = NSView()
    private let permCalloutLabel = NSTextField(labelWithString: "")
    private let permCalloutButton = NSButton()

    // Scrollable body
    private let scrollView = NSScrollView()
    private let documentContentView = FlippedView()

    // Quiet footer bar
    private let footerStatusLabel = NSTextField(labelWithString: L10n.t("就绪", "Ready"))
    private let footerMemoryLabel = NSTextField(labelWithString: "")

    // Interactive tracking
    private var tileViews: [NicheItemTileView] = []
    private var groupContainers: [AlcoveGroupContainerView] = []
    private var mainBarContainer: MainBarDropContainerView?
    private var mainBarCollapsed = false
    private let dragGhost = DragGhostWindow()
    private var topBarDropTargetItem: MenuBarItem?
    private var highlightedGroupID: UUID?
    private var highlightedTileKey: String?
    private var isReleaseTargeted = false
    private var isInternalReleaseActive = false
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
        footerDivider.layer?.backgroundColor = legibilityPalette.dividerColor.cgColor
        modeButton.palette = legibilityPalette
        settingsButton.palette = legibilityPalette
        updateHeaderIcons()
    }

    public override func loadView() {
        rootContainer.frame = NSRect(x: 0, y: 0, width: 244, height: 340)
        self.view = rootContainer
        setupChrome()
        rebuildBody()
    }

    public func reloadData() {
        updateHeaderIcons()
        rebuildBody()
        updateFooter(status: engine.lastStatusMessage)
        onRequestResize?()
    }

    public func showTopBarDropInBanner(for item: MenuBarItem) {
        topBarDropTargetItem = item
        isInternalReleaseActive = false
        topDropLabel.stringValue = L10n.t("↓ 拖到此处松手，收纳「\(item.displayLabel)」到壁龛", "↓ Drop here to tuck \(item.displayLabel)")
        topDropBanner.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.90).cgColor
        topDropBanner.layer?.borderColor = NSColor.controlAccentColor.cgColor
        topDropLabel.textColor = .white
        rebuildBody()
        onRequestResize?()
    }

    public func updateTopBarDragHover(at screenPoint: CGPoint) {
        guard let dragged = topBarDropTargetItem else { return }
        let matched = hitTestGroupID(atScreenPoint: screenPoint)
        highlightGroup(matched)
        let overPanel = (view.window as? AlcovePanel)?.visibleGlassFrameInScreen.insetBy(dx: -16, dy: -16).contains(screenPoint) ?? false
        topDropLabel.stringValue = overPanel
            ? L10n.t("✓ 松手即可收纳「\(dragged.displayLabel)」到壁龛", "✓ Release to tuck \(dragged.displayLabel)")
            : L10n.t("↓ 拖到此处松手，收纳「\(dragged.displayLabel)」到壁龛", "↓ Drop here to tuck \(dragged.displayLabel)")
    }

    public func hideTopBarDropInBanner() -> UUID? {
        let targetGroup = highlightedGroupID
        topBarDropTargetItem = nil
        highlightGroup(nil)
        rebuildBody()
        onRequestResize?()
        return targetGroup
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
        permCalloutLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        permCalloutLabel.textColor = NSColor.labelColor.withAlphaComponent(0.88)
        permCalloutLabel.lineBreakMode = .byTruncatingTail
        permCallout.addSubview(permCalloutLabel)

        permCalloutButton.title = L10n.t("授权", "Grant")
        permCalloutButton.bezelStyle = .rounded
        permCalloutButton.controlSize = .mini
        permCalloutButton.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        permCalloutButton.target = self
        permCalloutButton.action = #selector(handleNativePermGrantClicked)
        permCallout.addSubview(permCalloutButton)
        rootContainer.addSubview(permCallout)

        // ScrollView
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.documentView = documentContentView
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
            ? L10n.t("松手放回主菜单栏", "Release to Restore to Menu Bar")
            : L10n.t("↓ 拖至此处或下方主栏放回主菜单栏", "↓ Drop here or on Main Bar to restore")
    }

    struct BodyLayout {
        static let headerHeight: CGFloat = 33
        static let gridHeight: CGFloat = 36
        static let rowGap: CGFloat = 3
        let contentHeight: CGFloat
        let footerHeight: CGFloat = 26
        let scrollHeight: CGFloat
        let panelHeight: CGFloat

        init(top: CGFloat, endOfContent: CGFloat) {
            contentHeight = endOfContent
            scrollHeight = min(contentHeight, max(0, 438 - top - footerHeight))
            panelHeight = top + scrollHeight + footerHeight
        }
    }

    private func rebuildBody() {
        // An asynchronous icon refresh must not detach the view between down and up.
        if viewIfLoaded?.window?.isVisible == true, tileViews.contains(where: { $0.isTrackingClick }) { return }
        tileViews.removeAll()
        groupContainers.removeAll()
        mainBarContainer = nil
        documentContentView.subviews.forEach { $0.removeFromSuperview() }

        let settings = store.settings
        let showNames = settings.showAppNames
        let grouped = store.groupedLiveItems(from: engine.items, bundleAliases: engine.bundleAliasMap())
        let padX: CGFloat = 16
        let tileW: CGFloat = 46
        let tileH = BodyLayout.gridHeight
        let gridGap: CGFloat = 6

        let screenW = (view.window?.screen ?? NSScreen.main)?.visibleFrame.width ?? 1440
        let maxColsOnScreen = max(4, Int(floor((screenW - 80 - padX * 2 - 8) / (tileW + gridGap))))
        let maxGroupItems = grouped.map(\.items.count).max() ?? 0
        let totalTuckedCount = grouped.reduce(0) { $0 + $1.items.count }

        let cols: Int
        switch settings.gridColumnMode {
        case .fixed3: cols = 3
        case .fixed4: cols = 4
        case .fixed5: cols = 5
        case .singleRow: cols = min(max(maxGroupItems, 3), maxColsOnScreen)
        case .custom: cols = min(max(settings.gridColumns, 2), min(12, maxColsOnScreen))
        }

        let panelW: CGFloat = showNames
            ? 272
            : max(232, padX * 2 + CGFloat(cols) * tileW + CGFloat(max(cols - 1, 0)) * gridGap + 8)
        let innerW = panelW - padX * 2

        // FanBar-style restrained header: glyph aligns to content edge while hover pill overhangs outward
        headerLogoView.frame = NSRect(x: padX, y: 9.5, width: 16, height: 16)
        titleLabel.sizeToFit()
        let titleW = min(titleLabel.frame.width + 2, 64)
        titleLabel.frame = NSRect(x: padX + 22, y: 8.5, width: titleW, height: 18)

        let needsAX = !AXDiscoveryService.isAccessibilityTrusted
        let needsPerm = needsAX || engine.needsNativeHidingPermission
        let dotColor = needsPerm
            ? NSColor(srgbRed: 0.90, green: 0.56, blue: 0.12, alpha: 1.0)
            : NSColor(srgbRed: 0.16, green: 0.72, blue: 0.40, alpha: 1.0)
        statusDotView.layer?.backgroundColor = dotColor.cgColor

        let btnW: CGFloat = 26
        let btnH: CGFloat = 24
        let btnGap: CGFloat = 2
        let overhang: CGFloat = 5
        var bx = panelW - padX - btnW + overhang
        for btn in [settingsButton, modeButton] {
            btn.frame = NSRect(x: bx, y: 5.5, width: btnW, height: btnH)
            bx -= (btnW + btnGap)
        }

        let statusX = titleLabel.frame.maxX + 8
        let statusRightLimit = modeButton.frame.minX - 6
        let statusAvail = statusRightLimit - statusX
        if statusAvail >= 36 {
            statusDotView.isHidden = false
            statusCountLabel.isHidden = false
            statusDotView.frame = NSRect(x: statusX, y: 15, width: 5.5, height: 5.5)
            statusCountLabel.stringValue = totalTuckedCount > 0
                ? L10n.t("\(totalTuckedCount) 项", totalTuckedCount == 1 ? "1 item" : "\(totalTuckedCount) items")
                : L10n.t("空置", "Empty")
            statusCountLabel.frame = NSRect(x: statusX + 9.5, y: 10.5, width: max(20, statusAvail - 9.5), height: 15)
        } else {
            statusDotView.isHidden = true
            statusCountLabel.isHidden = true
        }

        var topOffset = BodyLayout.headerHeight
        let showTopDrop = (topBarDropTargetItem != nil)
        topDropBanner.isHidden = !showTopDrop
        if showTopDrop {
            topDropBanner.frame = NSRect(x: padX, y: topOffset, width: innerW, height: 28)
            topDropLabel.frame = NSRect(x: 8, y: 6, width: innerW - 16, height: 16)
            topOffset += 34
        }

        let showPermCallout = (needsAX || engine.needsNativeHidingPermission) && !showTopDrop
        permCalloutLabel.stringValue = needsAX
            ? L10n.t("点击图标需辅助功能权限", "Accessibility required for clicks")
            : L10n.t("隐藏图标需原生隐藏权限", "Native Hide permission required")
        permCalloutButton.title = L10n.t("授权", "Grant")
        permCallout.isHidden = !showPermCallout
        if showPermCallout {
            permCallout.frame = NSRect(x: padX, y: topOffset, width: innerW, height: 30)
            permCalloutButton.frame = NSRect(x: innerW - 48, y: 5, width: 42, height: 20)
            permCalloutLabel.frame = NSRect(x: 8, y: 8, width: innerW - 60, height: 14)
            topOffset += 36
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
            let container = AlcoveGroupContainerView(
                groupID: entry.group.id,
                frame: NSRect(x: padX - 4, y: groupStartY, width: innerW + 8, height: 40)
            )
            documentContentView.addSubview(container)
            groupContainers.append(container)

            var gy: CGFloat = 1
            if showGroupHeaders {
                let header = makeSectionHeader(title: L10n.displayGroupName(entry.group.name), count: entry.items.count, width: innerW)
                header.frame.origin = NSPoint(x: 4, y: gy)
                container.addSubview(header)
                gy += 18
            }

            if entry.items.isEmpty {
                let emptyHint = makeEmptyWell(
                    text: gIdx == 0
                        ? L10n.t("按住 ⌘ 将顶栏图标拖到 Niche 左侧，或从下方拖入", "Hold ⌘ and drag a menu bar icon here to tuck")
                        : L10n.t("拖拽图标至此分组", "Drag icons into this group"),
                    width: innerW
                )
                emptyHint.frame.origin = NSPoint(x: 4, y: gy)
                container.addSubview(emptyHint)
                gy += emptyHint.frame.height + 6
            } else {
                gy = populateItems(
                    entry.items,
                    into: container,
                    startY: gy,
                    offsetX: 4,
                    contentWidth: innerW,
                    cols: cols,
                    tileW: tileW,
                    tileH: tileH,
                    gap: gridGap,
                    showNames: showNames,
                    sourceGroupID: entry.group.id,
                    isFromHiddenZone: true
                )
            }

            container.frame = NSRect(x: padX - 4, y: groupStartY, width: innerW + 8, height: gy + 2)
            y = groupStartY + container.frame.height
        }

        // Optional Built-in System Input Source Bar
        if settings.showInputSourceModule && !engine.inputSources.sources.isEmpty {
            y += 2
            let sep = makeDivider(width: innerW)
            sep.frame.origin = NSPoint(x: padX, y: y)
            documentContentView.addSubview(sep)
            y += 6

            let header = makeSectionHeader(title: L10n.t("系统项 · 输入法", "System · Input Method"), count: engine.inputSources.sources.count, width: innerW)
            header.frame.origin = NSPoint(x: padX, y: y)
            documentContentView.addSubview(header)
            y += 18

            y = populateInputSources(startY: y, padX: padX, innerW: innerW, showNames: showNames) + 4
        }

        // Collapsible Main Menu Bar Items (also acts as a drop-to-release zone for tucked items!)
        if settings.showMainBarDrawerInAlcove {
            let visibleItems = engine.items.filter { !$0.isInHiddenZone && $0.isManageableItem }
            y += 2
            let sep = makeDivider(width: innerW)
            sep.frame.origin = NSPoint(x: padX, y: y)
            documentContentView.addSubview(sep)
            y += 8

            let mainStartY = y
            let mainBox = MainBarDropContainerView(frame: NSRect(x: padX - 4, y: mainStartY, width: innerW + 8, height: 30))
            documentContentView.addSubview(mainBox)
            mainBarContainer = mainBox

            var my: CGFloat = 3
            let chevron = mainBarCollapsed ? "▸" : "▾"
            let toggleBtn = NSButton(frame: NSRect(x: 4, y: my, width: innerW - 32, height: 18))
            toggleBtn.isBordered = false
            toggleBtn.alignment = .left
            let titleStr = innerW >= 240
                ? L10n.t("\(chevron) 主菜单栏 · 拖入收纳", "\(chevron) Menu Bar · Drag to Tuck")
                : L10n.t("\(chevron) 主菜单栏", "\(chevron) Menu Bar")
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
            mainCount.frame = NSRect(x: innerW - 28, y: my + 2, width: 32, height: 14)
            mainBox.addSubview(mainCount)
            my += 20

            if !mainBarCollapsed {
                if !visibleItems.isEmpty {
                    my = populateItems(
                        visibleItems,
                        into: mainBox,
                        startY: my,
                        offsetX: 4,
                        contentWidth: innerW,
                        cols: cols,
                        tileW: tileW,
                        tileH: tileH,
                        gap: gridGap,
                        showNames: showNames,
                        sourceGroupID: nil,
                        isFromHiddenZone: false
                    )
                } else {
                    let hint = makeEmptyWell(
                        text: L10n.t("未检测到可见项，请确认设置 → 权限中的「辅助功能」已生效", "No visible items found — check Accessibility in Settings → Permissions"),
                        width: innerW
                    )
                    hint.frame.origin = NSPoint(x: 4, y: my)
                    mainBox.addSubview(hint)
                    my += hint.frame.height + 4
                }
            }

            mainBox.frame = NSRect(x: padX - 4, y: mainStartY, width: innerW + 8, height: my + 4)
            y = mainStartY + mainBox.frame.height + 2
        }

        let layout = BodyLayout(top: topOffset, endOfContent: y)
        let footerH = layout.footerHeight
        let desiredScrollH = layout.scrollHeight
        documentContentView.frame = NSRect(x: 0, y: 0, width: panelW, height: layout.contentHeight)
        lastCalculatedSize = NSSize(width: panelW, height: layout.panelHeight)
        rootContainer.frame = NSRect(x: 0, y: 0, width: lastCalculatedSize.width, height: lastCalculatedSize.height)
        scrollView.frame = NSRect(x: 0, y: topOffset, width: panelW, height: desiredScrollH)

        let footerY = lastCalculatedSize.height - footerH
        footerDivider.frame = NSRect(x: padX, y: footerY, width: innerW, height: 0.5)
        footerDivider.layer?.backgroundColor = legibilityPalette.dividerColor.cgColor
        footerDivider.isHidden = isInternalReleaseActive
        footerStatusLabel.frame = NSRect(x: padX, y: footerY + 6, width: innerW - 60, height: 14)
        footerMemoryLabel.frame = NSRect(x: panelW - padX - 58, y: footerY + 6, width: 58, height: 14)
        footerMemoryLabel.stringValue = String(format: "%.1f MB", MemoryTelemetry.physicalFootprintMB())

        bottomReleaseBanner.frame = NSRect(x: padX, y: footerY + 1, width: innerW, height: footerH - 3)
        bottomReleaseLabel.frame = NSRect(x: 8, y: 4, width: innerW - 16, height: 16)
        bottomReleaseBanner.isHidden = !isInternalReleaseActive
        footerStatusLabel.isHidden = isInternalReleaseActive
        footerMemoryLabel.isHidden = isInternalReleaseActive
    }

    private func populateItems(
        _ subset: [MenuBarItem],
        into parent: NSView,
        startY: CGFloat,
        offsetX: CGFloat,
        contentWidth: CGFloat,
        cols: Int,
        tileW: CGFloat,
        tileH: CGFloat,
        gap: CGFloat,
        showNames: Bool,
        sourceGroupID: UUID?,
        isFromHiddenZone: Bool
    ) -> CGFloat {
        var y = startY
        if showNames {
            for item in subset {
                let frame = NSRect(x: offsetX, y: y, width: contentWidth, height: 26)
                let tile = makeTile(item: item, frame: frame, sourceGroupID: sourceGroupID, isFromHiddenZone: isFromHiddenZone, isListMode: true)
                parent.addSubview(tile)
                tileViews.append(tile)
                y += 28
            }
        } else {
            let actualTileW = floor((contentWidth - CGFloat(cols - 1) * gap) / CGFloat(cols))
            for (idx, item) in subset.enumerated() {
                let row = idx / cols
                let col = idx % cols
                let tx = offsetX + CGFloat(col) * (actualTileW + gap)
                let ty = startY + CGFloat(row) * (tileH + BodyLayout.rowGap)
                let frame = NSRect(x: tx, y: ty, width: actualTileW, height: tileH)
                let tile = makeTile(item: item, frame: frame, sourceGroupID: sourceGroupID, isFromHiddenZone: isFromHiddenZone, isListMode: false)
                parent.addSubview(tile)
                tileViews.append(tile)
            }
            let rowCount = Int(ceil(Double(subset.count) / Double(cols)))
            y = startY + CGFloat(rowCount) * tileH + CGFloat(max(0, rowCount - 1)) * BodyLayout.rowGap
        }
        return y
    }

    private func makeTile(
        item: MenuBarItem,
        frame: NSRect,
        sourceGroupID: UUID?,
        isFromHiddenZone: Bool,
        isListMode: Bool
    ) -> NicheItemTileView {
        let icon = engine.iconCapture.icon(for: item)
        let tile = NicheItemTileView(
            item: item,
            icon: icon,
            sourceGroupID: sourceGroupID,
            isFromHiddenZone: isFromHiddenZone,
            isListMode: isListMode,
            palette: legibilityPalette,
            frame: frame
        )
        tile.onLeftClick = { [weak self] clicked, tileView in
            self?.handleTileInvoke(clicked, from: tileView, rightClick: false)
        }
        tile.onRightClickAction = { [weak self] clicked, tileView in
            self?.handleTileInvoke(clicked, from: tileView, rightClick: true)
        }
        tile.onManagementMenu = { [weak self] clicked, groupID, event, view in
            self?.presentContextMenu(for: clicked, groupID: groupID, event: event, in: view)
        }
        tile.onHoverChanged = { [weak self] hovered in
            guard let self else { return }
            if let hovered {
                let label: String
                if hovered.isInputMethodItem,
                   let active = self.engine.inputSources.sources.first(where: \.isSelected) {
                    label = L10n.t("输入法 · \(active.localizedName)", "Input · \(active.localizedName)")
                } else {
                    label = hovered.displayLabel
                }
                self.updateFooter(status: L10n.t("\(label)  ·  左/右键展开 · ⌥右键管理", "\(label)  ·  Click to open · ⌥Right-click to manage"))
            } else {
                self.updateFooter(status: self.engine.lastStatusMessage)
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

    private func populateInputSources(startY: CGFloat, padX: CGFloat, innerW: CGFloat, showNames: Bool) -> CGFloat {
        let sources = engine.inputSources.sources
        var y = startY
        if showNames {
            for src in sources {
                let btn = makeInputSourceButton(src, fullWidth: true, frame: NSRect(x: padX, y: y, width: innerW, height: 26))
                documentContentView.addSubview(btn)
                y += 30
            }
        } else {
            let count = max(sources.count, 1)
            let gap: CGFloat = 6
            let pillW = floor((innerW - CGFloat(count - 1) * gap) / CGFloat(count))
            for (i, src) in sources.enumerated() {
                let frame = NSRect(x: padX + CGFloat(i) * (pillW + gap), y: y, width: pillW, height: 26)
                let btn = makeInputSourceButton(src, fullWidth: false, frame: frame)
                documentContentView.addSubview(btn)
            }
            y += 30
        }
        return y
    }

    private func makeInputSourceButton(_ src: InputSourceInfo, fullWidth: Bool, frame: NSRect) -> NSButton {
        let btn = NSButton(frame: frame)
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 8
        btn.layer?.backgroundColor = src.isSelected
            ? NSColor.controlAccentColor.cgColor
            : legibilityPalette.subtleWellColor.cgColor

        let title = fullWidth ? "\(src.shortBadge)  \(src.localizedName)" : src.shortBadge
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fullWidth ? 11.5 : 11, weight: src.isSelected ? .semibold : .medium),
            .foregroundColor: src.isSelected ? NSColor.white : legibilityPalette.primaryInk
        ]
        if !src.isSelected && legibilityPalette.usesTextHalo {
            let s = NSShadow()
            s.shadowColor = legibilityPalette.haloShadowColor
            s.shadowBlurRadius = legibilityPalette.haloBlurRadius
            s.shadowOffset = NSSize(width: 0, height: -0.5)
            attrs[.shadow] = s
        }
        btn.attributedTitle = NSAttributedString(string: title, attributes: attrs)
        btn.toolTip = src.localizedName
        btn.identifier = NSUserInterfaceItemIdentifier(src.id)
        btn.target = self
        btn.action = #selector(handleInputSourceClicked(_:))
        return btn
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
        let box = FlippedView(frame: NSRect(x: 0, y: 0, width: width, height: 38))
        box.wantsLayer = true
        box.layer?.cornerRadius = 10
        box.layer?.backgroundColor = legibilityPalette.subtleWellColor.cgColor

        let lbl = NSTextField(wrappingLabelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: 10.5)
        applyTextStyle(to: lbl, color: legibilityPalette.secondaryInk)
        lbl.frame = NSRect(x: 9, y: 6, width: width - 18, height: 26)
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

    private func handleTileInvoke(_ item: MenuBarItem, from tileView: NSView, rightClick: Bool) {
        // First-class instant native Input Method switcher right at the clicked tile!
        if item.isInputMethodItem {
            presentInputSourcePopoverMenu(at: tileView)
            return
        }

        guard !engine.isInvokingItem, let anchor = popupAnchor(for: tileView) else { return }
        // A normal-level popover needs to receive clicks even when it overlaps a pinned alcove.
        if !store.settings.autoCloseAfterClick { view.window?.level = .normal }
        engine.invokeItem(item, rightClick: rightClick, anchor: anchor) { [weak self] outcome in
            guard let self else { return }
            if outcome.method != "NativePopup" { self.view.window?.level = .popUpMenu }
            self.updateFooter(status: outcome.detail)
            if outcome.method == "Cancelled" {
                (self.view.window as? AlcovePanel)?.menuDidCancel()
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
                let copy = nativeImg.copy() as? NSImage ?? nativeImg
                copy.size = NSSize(width: 16, height: 16)
                mi.image = copy
            }
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let prefs = NSMenuItem(title: L10n.t("打开键盘输入法设置…", "Open Keyboard Input Settings…"), action: #selector(ctxOpenKeyboardSettings), keyEquivalent: "")
        prefs.target = self
        menu.addItem(prefs)

        guard let anchor = popupAnchor(for: tileView)?.menuPoint else { return }
        isLocalMenuActive = true
        menu.popUp(positioning: nil, at: anchor, in: nil)
        isLocalMenuActive = false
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

    // MARK: - Internal Drag-and-Drop (Bottom Release Zone — Zero Top Header Overlap!)

    private func beginInternalDrag(_ tile: NicheItemTileView, at screenPoint: CGPoint) {
        onInternalDragStateChanged?(true)
        let icon = engine.iconCapture.icon(for: tile.item)
        dragGhost.show(icon: icon, at: screenPoint)

        if tile.isFromHiddenZone {
            isInternalReleaseActive = true
            isReleaseTargeted = false
            updateBottomReleaseStyle(active: false)
            // Swap quiet footer for sleek bottom release pill without rebuilding active dragged views
            footerStatusLabel.isHidden = true
            footerMemoryLabel.isHidden = true
            bottomReleaseBanner.isHidden = false
            bottomReleaseBanner.alphaValue = 0.0
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                self.bottomReleaseBanner.animator().alphaValue = 1.0
            }
        } else {
            updateFooter(status: L10n.t("拖入上方壁龛分组松手即可收纳「\(tile.item.displayLabel)」", "Drop into an alcove group above to tuck \(tile.item.displayLabel)"))
        }
    }

    private func updateInternalDrag(_ tile: NicheItemTileView, at screenPoint: CGPoint) {
        dragGhost.move(to: screenPoint)

        if tile.isFromHiddenZone {
            let overMainBar = isPointInMainBarContainer(screenPoint)
            let overBottomPillOrTopBar = isPointInReleasePillOrTopBar(screenPoint)
            let overRelease = overMainBar || overBottomPillOrTopBar

            mainBarContainer?.setTargeted(overMainBar)
            if overRelease != isReleaseTargeted {
                isReleaseTargeted = overRelease
                updateBottomReleaseStyle(active: overRelease)
            }
            if overRelease {
                highlightGroup(nil)
                highlightTile(nil)
                return
            }
        }

        let targetGroup = hitTestGroupID(atScreenPoint: screenPoint)
        highlightGroup(targetGroup)
        let targetTile = hitTestHiddenTileKey(atScreenPoint: screenPoint, excluding: tile.item.id)
        highlightTile(targetTile)
    }

    private func endInternalDrag(_ tile: NicheItemTileView, at screenPoint: CGPoint) {
        dragGhost.dismiss()
        let droppedOnRelease = tile.isFromHiddenZone
            && (isPointInMainBarContainer(screenPoint) || isPointInReleasePillOrTopBar(screenPoint))
        let droppedGroupID = hitTestGroupID(atScreenPoint: screenPoint)
        let droppedTileKey = hitTestHiddenTileKey(atScreenPoint: screenPoint, excluding: tile.item.id)

        isInternalReleaseActive = false
        isReleaseTargeted = false
        bottomReleaseBanner.isHidden = true
        footerStatusLabel.isHidden = false
        footerMemoryLabel.isHidden = false
        mainBarContainer?.setTargeted(false)
        highlightGroup(nil)
        highlightTile(nil)
        onInternalDragStateChanged?(false)

        if droppedOnRelease {
            engine.releaseItem(tile.item)
        } else if !tile.isFromHiddenZone, let groupID = droppedGroupID {
            engine.tuckItem(tile.item, intoGroupID: groupID)
        } else if tile.isFromHiddenZone, let groupID = droppedGroupID {
            store.moveItem(key: tile.item.id, toGroupID: groupID, before: droppedTileKey)
            engine.setStatus(L10n.t("已调整壁龛排序", "Updated alcove order"))
            reloadData()
        }
    }

    private func isPointInMainBarContainer(_ screenPoint: CGPoint) -> Bool {
        guard let win = view.window, let mainBox = mainBarContainer else { return false }
        let winPt = win.convertPoint(fromScreen: screenPoint)
        let local = mainBox.convert(winPt, from: nil)
        return mainBox.bounds.contains(local)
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
        return bottomReleaseBanner.frame.insetBy(dx: -8, dy: -8).contains(localPt)
    }

    private func hitTestGroupID(atScreenPoint screenPoint: CGPoint) -> UUID? {
        guard let win = view.window else { return nil }
        let winPt = win.convertPoint(fromScreen: screenPoint)
        for groupView in groupContainers {
            let local = groupView.convert(winPt, from: nil)
            if groupView.bounds.contains(local) {
                return groupView.groupID
            }
        }
        return nil
    }

    private func hitTestHiddenTileKey(atScreenPoint screenPoint: CGPoint, excluding draggedID: String) -> String? {
        guard let win = view.window else { return nil }
        let winPt = win.convertPoint(fromScreen: screenPoint)
        for tile in tileViews where tile.isFromHiddenZone && tile.item.id != draggedID {
            let local = tile.convert(winPt, from: nil)
            if tile.bounds.contains(local) {
                return tile.item.id
            }
        }
        return nil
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
                    ? L10n.t("收纳到 Niche 壁龛", "Tuck into Niche")
                    : L10n.t("收纳到「\(L10n.displayGroupName(g.name))」", "Tuck into “\(L10n.displayGroupName(g.name))”")
                let tuckMI = NSMenuItem(title: title, action: #selector(ctxTuck(_:)), keyEquivalent: "")
                tuckMI.target = self
                tuckMI.representedObject = (item, g.id)
                menu.addItem(tuckMI)
            }
        }

        isLocalMenuActive = true
        NSMenu.popUpContextMenu(menu, with: event, for: view)
        isLocalMenuActive = false
    }

    @objc private func ctxOpenInputMenu(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? NSView {
            presentInputSourcePopoverMenu(at: v)
        }
    }

    @objc private func ctxInvokeLeft(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? (MenuBarItem, NSView) else { return }
        handleTileInvoke(pair.0, from: pair.1, rightClick: false)
    }

    @objc private func ctxActivateApp(_ sender: NSMenuItem) {
        guard let item = sender.representedObject as? MenuBarItem else { return }
        engine.activateApplication(for: item)
    }

    @objc private func ctxInvokeRight(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? (MenuBarItem, NSView) else { return }
        handleTileInvoke(pair.0, from: pair.1, rightClick: true)
    }

    @objc private func ctxMoveToGroup(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? (String, UUID) else { return }
        store.moveItem(key: pair.0, toGroupID: pair.1, before: nil)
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
        if !AXDiscoveryService.isAccessibilityTrusted {
            AXDiscoveryService.openAccessibilitySettings()
            onRequestDismiss?()
            return
        }
        if engine.nativeHider.requestScopedFileAccessViaOpenPanel() {
            engine.reconcileOnLaunch()
            reloadData()
        } else {
            NativeControlCenterHider.openFullDiskAccessSettings()
        }
    }

    @objc private func handleToggleMainBarSection() {
        mainBarCollapsed.toggle()
        reloadData()
    }

    @objc private func handleInputSourceClicked(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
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
}
