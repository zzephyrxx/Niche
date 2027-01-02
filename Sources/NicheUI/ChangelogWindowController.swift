import AppKit
import NicheCore
import NicheMenuBarEngine

/// Native Pure-AppKit historical release notes window.
/// Automatically presented once after Niche upgrades to a newer version (highlighting the upgrade),
/// and accessible anytime from Settings → About.
@MainActor
public final class ChangelogWindowController: NSWindowController, NSWindowDelegate {
    private let currentVersion: String
    private let releasesPageURL: URL
    private var updatedFromVersion: String?
    public var onWindowClosed: (() -> Void)?

    private let rootView = ChangelogFlippedView()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let scrollView = NSScrollView()
    private let documentView = ChangelogFlippedView()
    private let footerDivider = ChangelogDividerView()
    private let githubButton = NSButton()
    private let doneButton = NSButton()

    private static let windowWidth: CGFloat = 524
    private static let windowHeight: CGFloat = 500

    public init(
        currentVersion: String,
        releasesPageURL: URL,
        updatedFromVersion: String? = nil
    ) {
        self.currentVersion = currentVersion
        self.releasesPageURL = releasesPageURL
        self.updatedFromVersion = updatedFromVersion

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Self.windowWidth, height: Self.windowHeight),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("更新日志", "Changelog")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        win.center()

        super.init(window: win)
        win.delegate = self

        buildChrome(in: win)
        rebuildContent()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    public func present(updatedFromVersion: String? = nil) {
        if let updatedFromVersion {
            self.updatedFromVersion = updatedFromVersion
        }
        rebuildContent()
        if window?.isVisible != true {
            window?.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    public func refreshLocalization() {
        rebuildContent()
    }

    public func windowWillClose(_ notification: Notification) {
        onWindowClosed?()
    }

    private func buildChrome(in win: NSWindow) {
        let w = Self.windowWidth
        let h = Self.windowHeight
        rootView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        win.contentView = rootView

        iconView.frame = NSRect(x: 24, y: 26, width: 42, height: 42)
        iconView.imageScaling = .scaleProportionallyDown
        if Bundle.main.bundleURL.pathExtension == "app", let appIcon = NSApp.applicationIconImage {
            iconView.image = appIcon
        } else {
            iconView.image = NicheLogoRenderer.shared.image(
                config: LogoAppearanceConfig(logoID: NicheLogoOption.defaultLogoID, colorMode: .monochrome),
                pointSize: NSSize(width: 32, height: 32),
                forMenuBar: false
            )
        }
        rootView.addSubview(iconView)

        titleLabel.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.frame = NSRect(x: 78, y: 27, width: w - 102, height: 22)
        rootView.addSubview(titleLabel)

        subtitleLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.frame = NSRect(x: 78, y: 50, width: w - 102, height: 17)
        rootView.addSubview(subtitleLabel)

        scrollView.frame = NSRect(x: 0, y: 82, width: w, height: h - 82 - 54)
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = documentView
        rootView.addSubview(scrollView)

        footerDivider.frame = NSRect(x: 0, y: h - 54, width: w, height: 0.5)
        rootView.addSubview(footerDivider)

        githubButton.bezelStyle = .rounded
        githubButton.controlSize = .regular
        githubButton.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        githubButton.target = self
        githubButton.action = #selector(openReleasesClicked)
        rootView.addSubview(githubButton)

        doneButton.bezelStyle = .rounded
        doneButton.controlSize = .regular
        doneButton.bezelColor = .controlAccentColor
        doneButton.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        doneButton.keyEquivalent = "\r"
        doneButton.target = self
        doneButton.action = #selector(doneClicked)
        rootView.addSubview(doneButton)
    }

    private func rebuildContent() {
        let w = Self.windowWidth
        let h = Self.windowHeight
        let padX: CGFloat = 24
        let cardW = w - padX * 2

        window?.title = L10n.t("更新日志", "Changelog")
        if let prev = updatedFromVersion {
            titleLabel.stringValue = L10n.t("Niche 已更新至 v\(currentVersion)", "Niche Updated to v\(currentVersion)")
            subtitleLabel.stringValue = L10n.t("从 v\(prev) 升级 · 以下是本次与历史版本更新记录", "Upgraded from v\(prev) · Release notes & history")
        } else {
            titleLabel.stringValue = L10n.t("Niche 历史更新日志", "Niche Release History")
            subtitleLabel.stringValue = L10n.t("当前版本 v\(currentVersion) · 共 \(ReleaseHistoryCatalog.builtInEntries.count) 个版本记录", "Current version v\(currentVersion) · \(ReleaseHistoryCatalog.builtInEntries.count) releases")
        }

        githubButton.title = L10n.t("查看 GitHub Releases ↗", "GitHub Releases ↗")
        githubButton.sizeToFit()
        let ghW = max(136, ceil(githubButton.frame.width) + 12)
        githubButton.frame = NSRect(x: padX, y: h - 41, width: ghW, height: 28)

        doneButton.title = L10n.t("好", "Done")
        doneButton.sizeToFit()
        let doneW = max(84, ceil(doneButton.frame.width) + 16)
        doneButton.frame = NSRect(x: w - padX - doneW, y: h - 41, width: doneW, height: 28)

        documentView.subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 6

        let curSemver = SemanticVersion(parsing: currentVersion)
        let entries = ReleaseHistoryCatalog.builtInEntries
        for (idx, entry) in entries.enumerated() {
            let isCurrent = (curSemver == entry.version) || (idx == 0 && curSemver == nil)
            let card = buildReleaseCard(entry: entry, isCurrent: isCurrent, width: cardW)
            card.frame.origin = NSPoint(x: padX, y: y)
            documentView.addSubview(card)
            y += card.frame.height + 12
        }

        documentView.frame = NSRect(x: 0, y: 0, width: w, height: max(y + 8, scrollView.frame.height))
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func buildReleaseCard(entry: ReleaseHistoryEntry, isCurrent: Bool, width: CGFloat) -> NSView {
        let card = ChangelogCardView(highlighted: isCurrent)
        let innerPad: CGFloat = 14
        let innerW = width - innerPad * 2
        var cy: CGFloat = 12

        // Top header row: version pill + current badge + date
        let verLbl = NSTextField(labelWithString: entry.tagName)
        verLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .bold)
        verLbl.textColor = isCurrent ? .controlAccentColor : .labelColor
        verLbl.sizeToFit()
        verLbl.frame.origin = NSPoint(x: innerPad, y: cy)
        card.addSubview(verLbl)

        var tagRightX = verLbl.frame.maxX + 8
        if isCurrent {
            let pill = NSTextField(labelWithString: L10n.t("当前版本", "Current"))
            pill.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
            pill.textColor = .controlAccentColor
            pill.alignment = .center
            pill.wantsLayer = true
            pill.layer?.cornerRadius = 5
            pill.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.14).cgColor
            pill.sizeToFit()
            let pw = ceil(pill.frame.width) + 10
            pill.frame = NSRect(x: tagRightX, y: cy + 1, width: pw, height: 16)
            card.addSubview(pill)
            tagRightX += pw + 8
        }

        if !entry.date.isEmpty {
            let dateLbl = NSTextField(labelWithString: entry.date)
            dateLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            dateLbl.textColor = .tertiaryLabelColor
            dateLbl.alignment = .right
            dateLbl.frame = NSRect(x: max(tagRightX, width - innerPad - 96), y: cy + 2, width: 96, height: 15)
            card.addSubview(dateLbl)
        }
        cy += 22

        // Summary line
        let sumLbl = NSTextField(wrappingLabelWithString: entry.localizedSummary)
        sumLbl.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        sumLbl.textColor = NSColor.labelColor.withAlphaComponent(0.88)
        let sumH = ceil(sumLbl.sizeThatFits(NSSize(width: innerW, height: 120)).height)
        sumLbl.frame = NSRect(x: innerPad, y: cy, width: innerW, height: sumH)
        card.addSubview(sumLbl)
        cy += sumH + 8

        // Sections & bullet points
        for section in entry.sections {
            let items = section.localizedItems
            guard !items.isEmpty else { continue }

            let secLbl = NSTextField(labelWithString: section.localizedTitle)
            secLbl.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
            secLbl.textColor = .secondaryLabelColor
            secLbl.frame = NSRect(x: innerPad, y: cy, width: innerW, height: 15)
            card.addSubview(secLbl)
            cy += 17

            let para = NSMutableParagraphStyle()
            para.lineSpacing = 3
            para.paragraphSpacing = 4
            para.headIndent = 10
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .regular),
                .foregroundColor: NSColor.labelColor.withAlphaComponent(0.80),
                .paragraphStyle: para
            ]
            let bulletText = items.map { "• \($0)" }.joined(separator: "\n")
            let attrStr = NSAttributedString(string: bulletText, attributes: attrs)
            let bodyLbl = NSTextField(wrappingLabelWithString: "")
            bodyLbl.attributedStringValue = attrStr
            let bodyH = ceil(bodyLbl.sizeThatFits(NSSize(width: innerW, height: 1200)).height)
            bodyLbl.frame = NSRect(x: innerPad, y: cy, width: innerW, height: bodyH)
            card.addSubview(bodyLbl)
            cy += bodyH + 8
        }

        card.frame = NSRect(x: 0, y: 0, width: width, height: cy + 4)
        return card
    }

    @objc private func openReleasesClicked() {
        NSWorkspace.shared.open(releasesPageURL)
    }

    @objc private func doneClicked() {
        close()
    }
}

private final class ChangelogFlippedView: NSView {
    override var isFlipped: Bool { true }
}

private final class ChangelogDividerView: NSView {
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
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            self.layer?.backgroundColor = (isDark ? NSColor.white.withAlphaComponent(0.10) : NSColor.black.withAlphaComponent(0.08)).cgColor
        }
        CATransaction.commit()
    }
}

private final class ChangelogCardView: NSView {
    override var isFlipped: Bool { true }
    private let highlighted: Bool

    init(highlighted: Bool) {
        self.highlighted = highlighted
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.cornerCurve = .continuous
        layer?.borderWidth = highlighted ? 1.0 : 0.6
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
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if highlighted {
                self.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.11 : 0.055).cgColor
                self.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.40 : 0.30).cgColor
            } else {
                self.layer?.backgroundColor = (isDark ? NSColor.white.withAlphaComponent(0.045) : NSColor.black.withAlphaComponent(0.025)).cgColor
                self.layer?.borderColor = (isDark ? NSColor.white.withAlphaComponent(0.09) : NSColor.black.withAlphaComponent(0.07)).cgColor
            }
        }
        CATransaction.commit()
    }
}
