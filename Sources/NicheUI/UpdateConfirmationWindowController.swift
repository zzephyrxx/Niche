import AppKit
import NicheCore
import NicheMenuBarEngine

/// Lightweight, Pure-AppKit U3 update confirmation & progress window.
/// Shows version comparison, package size, and clean release highlights from GitHub Releases so the
/// user always reviews changes and explicitly confirms before any update package is downloaded.
@MainActor
public final class UpdateConfirmationWindowController: NSWindowController, NSWindowDelegate {
    private let updater: GitHubReleaseUpdater
    private var stateObserverID: UUID?
    public var onWindowClosed: (() -> Void)?

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let notesCard = UpdateNotesBoxView()
    private let notesHeader = NSTextField(labelWithString: "")
    private let notesScrollView = NSScrollView()
    private let notesTextView = NSTextView()
    private let githubLinkButton = NSButton()

    private let progressContainer = UpdateFlippedView()
    private let progressBar = NSProgressIndicator()
    private let progressLabel = NSTextField(labelWithString: "")
    private let spinner = NSProgressIndicator()

    private let skipButton = NSButton()
    private let laterButton = NSButton()
    private let primaryButton = NSButton()

    private var activeRelease: GitHubReleaseInfo?
    private var activePackage: SelectedReleasePackage?
    private var renderedHighlightsTag: String?

    public init(updater: GitHubReleaseUpdater) {
        self.updater = updater
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 492, height: 326),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("软件更新", "Software Update")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        win.center()

        super.init(window: win)
        win.delegate = self

        buildUI(in: win)
        stateObserverID = updater.addStateObserver { [weak self] state in
            self?.sync(with: state)
        }
        sync(with: updater.state)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    deinit {
        // Observer cleaned up in windowWillClose; deinit cannot touch MainActor updater directly.
    }

    public func present() {
        if stateObserverID == nil {
            stateObserverID = updater.addStateObserver { [weak self] state in
                self?.sync(with: state)
            }
        }
        sync(with: updater.state)
        if window?.isVisible != true {
            window?.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    public func refreshLocalization() {
        sync(with: updater.state)
    }

    public func windowWillClose(_ notification: Notification) {
        if let id = stateObserverID {
            updater.removeStateObserver(id)
            stateObserverID = nil
        }
        onWindowClosed?()
    }

    private func buildUI(in win: NSWindow) {
        let contentW: CGFloat = 492
        let contentH: CGFloat = 326
        let root = UpdateFlippedView(frame: NSRect(x: 0, y: 0, width: contentW, height: contentH))
        win.contentView = root

        // App icon
        iconView.frame = NSRect(x: 24, y: 28, width: 46, height: 46)
        iconView.imageScaling = .scaleProportionallyDown
        if Bundle.main.bundleURL.pathExtension == "app", let appIcon = NSApp.applicationIconImage {
            iconView.image = appIcon
        } else {
            iconView.image = NicheLogoRenderer.shared.image(
                config: LogoAppearanceConfig(logoID: NicheLogoOption.defaultLogoID, colorMode: .monochrome, primaryHex: "#3B82F6", secondaryHex: "#8B5CF6"),
                pointSize: NSSize(width: 34, height: 34),
                forMenuBar: false
            )
        }
        root.addSubview(iconView)

        titleLabel.font = NSFont.systemFont(ofSize: 15.5, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.frame = NSRect(x: 82, y: 30, width: contentW - 106, height: 21)
        root.addSubview(titleLabel)

        subtitleLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.frame = NSRect(x: 82, y: 53, width: contentW - 106, height: 17)
        root.addSubview(subtitleLabel)

        // Release notes inset card
        let cardFrame = NSRect(x: 24, y: 88, width: contentW - 48, height: 162)
        notesCard.frame = cardFrame
        root.addSubview(notesCard)

        notesHeader.stringValue = L10n.t("更新内容（GitHub Releases）", "What's New (GitHub Releases)")
        notesHeader.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        notesHeader.textColor = .secondaryLabelColor
        notesHeader.frame = NSRect(x: 12, y: 10, width: 240, height: 15)
        notesCard.addSubview(notesHeader)

        githubLinkButton.title = L10n.t("查看完整日志 ↗", "Full Notes ↗")
        githubLinkButton.isBordered = false
        githubLinkButton.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        githubLinkButton.contentTintColor = .controlAccentColor
        githubLinkButton.alignment = .right
        githubLinkButton.target = self
        githubLinkButton.action = #selector(openReleasePageClicked)
        githubLinkButton.sizeToFit()
        githubLinkButton.frame = NSRect(
            x: cardFrame.width - githubLinkButton.frame.width - 12,
            y: 9,
            width: githubLinkButton.frame.width,
            height: 16
        )
        notesCard.addSubview(githubLinkButton)

        notesScrollView.frame = NSRect(x: 8, y: 29, width: cardFrame.width - 16, height: cardFrame.height - 36)
        notesScrollView.drawsBackground = false
        notesScrollView.borderType = .noBorder
        notesScrollView.hasVerticalScroller = true
        notesScrollView.autohidesScrollers = true

        notesTextView.frame = NSRect(x: 0, y: 0, width: notesScrollView.frame.width, height: notesScrollView.frame.height)
        notesTextView.isEditable = false
        notesTextView.isSelectable = true
        notesTextView.drawsBackground = false
        notesTextView.textContainerInset = NSSize(width: 4, height: 4)
        notesTextView.isVerticallyResizable = true
        notesTextView.isHorizontallyResizable = false
        notesTextView.autoresizingMask = [.width]
        notesTextView.textContainer?.widthTracksTextView = true
        notesScrollView.documentView = notesTextView
        notesCard.addSubview(notesScrollView)

        // Progress bar area (shown during downloading / verifying / installing)
        progressContainer.frame = NSRect(x: 24, y: 256, width: contentW - 48, height: 22)
        progressContainer.isHidden = true
        root.addSubview(progressContainer)

        progressBar.frame = NSRect(x: 0, y: 4, width: contentW - 48 - 134, height: 14)
        progressBar.isIndeterminate = false
        progressBar.minValue = 0
        progressBar.maxValue = 1
        progressBar.style = .bar
        progressContainer.addSubview(progressBar)

        spinner.frame = NSRect(x: 0, y: 3, width: 16, height: 16)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isHidden = true
        progressContainer.addSubview(spinner)

        progressLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        progressLabel.textColor = .secondaryLabelColor
        progressLabel.alignment = .right
        progressLabel.lineBreakMode = .byTruncatingTail
        progressLabel.frame = NSRect(x: contentW - 48 - 128, y: 3, width: 128, height: 16)
        progressContainer.addSubview(progressLabel)

        // Action buttons row
        configureButton(skipButton, title: L10n.t("跳过此版本", "Skip Version"), primary: false, action: #selector(skipClicked))
        configureButton(laterButton, title: L10n.t("稍后再说", "Later"), primary: false, action: #selector(laterClicked))
        configureButton(primaryButton, title: L10n.t("立即下载更新", "Download Update"), primary: true, action: #selector(primaryClicked))
        root.addSubview(skipButton)
        root.addSubview(laterButton)
        root.addSubview(primaryButton)
    }

    private func configureButton(_ btn: NSButton, title: String, primary: Bool, action: Selector) {
        btn.title = title
        btn.bezelStyle = .rounded
        btn.controlSize = .regular
        btn.font = NSFont.systemFont(ofSize: 12.5, weight: primary ? .medium : .regular)
        btn.target = self
        btn.action = action
        if primary {
            btn.bezelColor = .controlAccentColor
            btn.keyEquivalent = "\r"
        }
    }

    private func layoutButtons(contentW: CGFloat) {
        let btnY: CGFloat = 284
        let btnH: CGFloat = 28

        skipButton.sizeToFit()
        let skipW = max(84, ceil(skipButton.frame.width) + 12)
        skipButton.frame = NSRect(x: 24, y: btnY, width: skipW, height: btnH)

        primaryButton.sizeToFit()
        let priW = max(108, ceil(primaryButton.frame.width) + 16)
        primaryButton.frame = NSRect(x: contentW - 24 - priW, y: btnY, width: priW, height: btnH)

        laterButton.sizeToFit()
        let latW = max(76, ceil(laterButton.frame.width) + 12)
        let laterRightX = primaryButton.isHidden ? (contentW - 24) : (primaryButton.frame.minX - 10)
        laterButton.frame = NSRect(x: laterRightX - latW, y: btnY, width: latW, height: btnH)
    }

    private func sync(with state: GitHubReleaseUpdater.UpdateState) {
        let curVer = updater.currentVersionString
        let contentW: CGFloat = 492

        window?.title = L10n.t("软件更新", "Software Update")
        notesHeader.stringValue = L10n.t("更新内容（GitHub Releases）", "What's New (GitHub Releases)")
        githubLinkButton.title = L10n.t("查看完整日志 ↗", "Full Notes ↗")
        githubLinkButton.sizeToFit()
        githubLinkButton.frame = NSRect(
            x: notesCard.frame.width - githubLinkButton.frame.width - 12,
            y: 9,
            width: githubLinkButton.frame.width,
            height: 16
        )

        switch state {
        case .idle:
            titleLabel.stringValue = L10n.t("检查软件更新", "Check for Updates")
            subtitleLabel.stringValue = L10n.t("当前版本 v\(curVer) · 可随时检查 GitHub Releases", "Current version v\(curVer) · Check GitHub Releases")
            subtitleLabel.toolTip = nil
            clearHighlights()
            progressContainer.isHidden = true
            spinner.stopAnimation(nil)
            skipButton.isHidden = true
            laterButton.isHidden = false
            laterButton.title = L10n.t("关闭", "Close")
            primaryButton.isHidden = false
            primaryButton.isEnabled = true
            primaryButton.bezelColor = .controlAccentColor
            primaryButton.keyEquivalent = "\r"
            primaryButton.title = L10n.t("检查更新", "Check Now")

        case .checking:
            titleLabel.stringValue = L10n.t("正在检查更新…", "Checking for Updates…")
            subtitleLabel.stringValue = L10n.t("正在连接 GitHub Releases (zzephyrxx/Niche)", "Connecting to GitHub Releases (zzephyrxx/Niche)")
            progressContainer.isHidden = false
            progressBar.isHidden = true
            spinner.isHidden = false
            spinner.startAnimation(nil)
            progressLabel.alignment = .left
            progressLabel.frame = NSRect(x: 24, y: 3, width: contentW - 72, height: 16)
            progressLabel.stringValue = L10n.t("检查最新版本中…", "Checking latest release…")
            skipButton.isHidden = true
            laterButton.isHidden = false
            laterButton.title = L10n.t("关闭", "Close")
            primaryButton.isHidden = true
            primaryButton.keyEquivalent = ""

        case .upToDate(_, let note):
            titleLabel.stringValue = L10n.t("Niche 已是最新版本", "Niche Is Up to Date")
            subtitleLabel.stringValue = note.map { "v\(curVer) · \($0)" }
                ?? L10n.t("当前版本 v\(curVer) 已是最新", "Current version v\(curVer) is the latest release")
            subtitleLabel.toolTip = nil
            clearHighlights()
            progressContainer.isHidden = true
            spinner.stopAnimation(nil)
            skipButton.isHidden = true
            laterButton.isHidden = true
            primaryButton.isHidden = false
            primaryButton.isEnabled = true
            primaryButton.bezelColor = .controlAccentColor
            primaryButton.keyEquivalent = "\r"
            primaryButton.title = L10n.t("好", "OK")

        case .available(let release, let pkg):
            activeRelease = release
            activePackage = pkg
            titleLabel.stringValue = L10n.t("Niche 有新版本可供更新", "Update Available for Niche")
            let sizeText = pkg.flatMap { Self.formatSize($0.packageAsset.size) }
            let metaParts = [
                "v\(curVer) → \(release.tagName)",
                sizeText,
                pkg?.checksumAsset != nil || pkg?.packageAsset.sha256DigestHex != nil
                    ? L10n.t("支持 SHA-256 校验", "SHA-256 verified")
                    : nil
            ].compactMap { $0 }
            subtitleLabel.stringValue = metaParts.joined(separator: " · ")
            renderHighlightsIfNeeded(for: release)

            progressContainer.isHidden = true
            spinner.stopAnimation(nil)
            skipButton.isHidden = updater.isVersionSkipped(release.version)
            skipButton.title = L10n.t("跳过此版本", "Skip Version")
            laterButton.isHidden = false
            laterButton.title = L10n.t("稍后再说", "Later")
            primaryButton.isHidden = false
            primaryButton.isEnabled = true
            primaryButton.bezelColor = .controlAccentColor
            primaryButton.keyEquivalent = "\r"
            primaryButton.title = pkg != nil
                ? L10n.t("立即下载更新", "Download Update")
                : L10n.t("前往 GitHub 下载", "Open GitHub")

        case .downloading(let release, let progress, let received, let total):
            activeRelease = release
            titleLabel.stringValue = L10n.t("正在下载 Niche \(release.tagName)", "Downloading Niche \(release.tagName)")
            let pct = Int((progress * 100.0).rounded())
            let channel = updater.activeDownloadChannelDescription
            subtitleLabel.stringValue = L10n.t("正在通过\(channel)下载… \(pct)%", "Downloading via \(channel)… \(pct)%")
            renderHighlightsIfNeeded(for: release)

            progressContainer.isHidden = false
            progressBar.isHidden = false
            progressBar.doubleValue = progress
            spinner.isHidden = true
            spinner.stopAnimation(nil)
            progressLabel.alignment = .right
            progressLabel.frame = NSRect(x: contentW - 48 - 128, y: 3, width: 128, height: 16)
            progressLabel.stringValue = Self.formatDownloadProgress(received: received, total: total)

            skipButton.isHidden = true
            laterButton.isHidden = false
            laterButton.title = L10n.t("后台下载", "Hide")
            primaryButton.isHidden = false
            primaryButton.isEnabled = true
            primaryButton.bezelColor = nil
            primaryButton.keyEquivalent = ""
            primaryButton.title = L10n.t("取消下载", "Cancel")

        case .verifying(let release):
            activeRelease = release
            titleLabel.stringValue = L10n.t("正在校验 \(release.tagName)", "Verifying \(release.tagName)")
            subtitleLabel.stringValue = L10n.t("正在核验 SHA-256 完整性与代码签名…", "Checking SHA-256 checksum and code signature…")
            renderHighlightsIfNeeded(for: release)

            progressContainer.isHidden = false
            progressBar.isHidden = true
            spinner.isHidden = false
            spinner.startAnimation(nil)
            progressLabel.alignment = .left
            progressLabel.frame = NSRect(x: 24, y: 3, width: contentW - 72, height: 16)
            progressLabel.stringValue = L10n.t("正在解压并校验安装包…", "Extracting and verifying package…")

            skipButton.isHidden = true
            laterButton.isHidden = true
            primaryButton.isHidden = true
            primaryButton.keyEquivalent = ""

        case .readyToInstall(let release, _, _):
            activeRelease = release
            titleLabel.stringValue = L10n.t("Niche \(release.tagName) 已准备就绪", "Niche \(release.tagName) Is Ready")
            subtitleLabel.stringValue = L10n.t("v\(curVer) → \(release.tagName) · 已完成下载与校验", "v\(curVer) → \(release.tagName) · Downloaded & verified")
            renderHighlightsIfNeeded(for: release)

            progressContainer.isHidden = true
            spinner.stopAnimation(nil)
            skipButton.isHidden = true
            laterButton.isHidden = false
            laterButton.title = L10n.t("稍后重启", "Later")
            primaryButton.isHidden = false
            primaryButton.isEnabled = true
            primaryButton.bezelColor = .systemGreen
            primaryButton.keyEquivalent = "\r"
            primaryButton.title = L10n.t("重启并更新", "Restart & Update")

        case .installing(let release):
            activeRelease = release
            titleLabel.stringValue = L10n.t("正在安装 \(release.tagName)…", "Installing \(release.tagName)…")
            subtitleLabel.stringValue = L10n.t("即将自动重启 Niche", "Relaunching Niche shortly")
            progressContainer.isHidden = false
            progressBar.isHidden = true
            spinner.isHidden = false
            spinner.startAnimation(nil)
            progressLabel.alignment = .left
            progressLabel.frame = NSRect(x: 24, y: 3, width: contentW - 72, height: 16)
            progressLabel.stringValue = L10n.t("正在替换应用包…", "Replacing application bundle…")
            skipButton.isHidden = true
            laterButton.isHidden = true
            primaryButton.isHidden = true
            primaryButton.keyEquivalent = ""

        case .failed(let message):
            titleLabel.stringValue = L10n.t("更新未能完成", "Update Failed")
            subtitleLabel.stringValue = message
            subtitleLabel.toolTip = message
            progressContainer.isHidden = true
            spinner.stopAnimation(nil)
            skipButton.isHidden = true
            laterButton.isHidden = false
            laterButton.title = L10n.t("关闭", "Close")
            primaryButton.isHidden = false
            primaryButton.isEnabled = true
            primaryButton.bezelColor = .controlAccentColor
            primaryButton.keyEquivalent = "\r"
            primaryButton.title = L10n.t("重试检查", "Retry")
        }

        laterButton.keyEquivalent = laterButton.isHidden ? "" : "\u{1b}"
        layoutButtons(contentW: contentW)
    }

    private func clearHighlights() {
        renderedHighlightsTag = nil
        notesTextView.textStorage?.setAttributedString(NSAttributedString(string: ""))
    }

    private func renderHighlightsIfNeeded(for release: GitHubReleaseInfo) {
        let cacheKey = "\(release.tagName)|\(L10n.isChinese ? "zh" : "en")"
        guard renderedHighlightsTag != cacheKey else { return }
        renderedHighlightsTag = cacheKey
        let items = release.releaseHighlights(preferChinese: L10n.isChinese, maxItems: 10)
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 4
        para.paragraphSpacing = 5
        para.headIndent = 12
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.labelColor.withAlphaComponent(0.84),
            .paragraphStyle: para
        ]
        let text = items.map { "• \($0)" }.joined(separator: "\n")
        notesTextView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attrs))
    }

    @objc private func openReleasePageClicked() {
        let url = activeRelease?.htmlURL ?? updater.releasesPageURL
        NSWorkspace.shared.open(url)
    }

    @objc private func skipClicked() {
        if let tag = activeRelease?.tagName {
            updater.skipVersion(tag)
        }
        close()
    }

    @objc private func laterClicked() {
        close()
    }

    @objc private func primaryClicked() {
        switch updater.state {
        case .idle, .failed:
            updater.checkForUpdates(userInitiated: true)
        case .available:
            updater.downloadAvailableUpdate()
        case .downloading:
            updater.cancelDownload()
        case .readyToInstall:
            updater.installReadyUpdate()
        default:
            close()
        }
    }

    private static func formatSize(_ bytes: Int64) -> String? {
        guard bytes > 0 else { return nil }
        let mb = Double(bytes) / (1024 * 1024)
        return L10n.t(String(format: "约 %.1f MB", mb), String(format: "~%.1f MB", mb))
    }

    private static func formatDownloadProgress(received: Int64, total: Int64) -> String {
        let recMB = Double(received) / (1024 * 1024)
        if total > 0 {
            let totMB = Double(total) / (1024 * 1024)
            return String(format: "%.1f / %.1f MB", recMB, totMB)
        }
        return String(format: "%.1f MB", recMB)
    }
}

private final class UpdateFlippedView: NSView {
    override var isFlipped: Bool { true }
}

private final class UpdateNotesBoxView: NSView {
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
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
            self.layer?.backgroundColor = (isDark
                ? NSColor.white.withAlphaComponent(0.05)
                : NSColor.black.withAlphaComponent(0.03)).cgColor
            self.layer?.borderColor = (isDark
                ? NSColor.white.withAlphaComponent(0.09)
                : NSColor.black.withAlphaComponent(0.07)).cgColor
        }
        CATransaction.commit()
    }
}
