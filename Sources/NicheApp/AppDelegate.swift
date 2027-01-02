import AppKit
import Foundation
import NicheCore
import NicheMenuBarEngine
import NicheUI
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let runSelfTest: Bool
    private let previewUpdate: Bool
    private let previewChangelog: Bool

    private var store: LayoutStore!
    private var engine: MenuBarEngine!
    private var updater: GitHubReleaseUpdater!
    private var alcoveVC: AlcoveViewController!
    private var panel: AlcovePanel!
    private var triggerController: TriggerController!
    private var dragCoordinator: MenuBarDragCoordinator!
    private enum AlcoveOpenMode {
        case hover   // Transient hover-open: auto-closes after hoverCloseDelay when cursor exits safe zone
        case pinned  // Persistent click-open / Cmd-drag: stays open until explicit click outside, Esc, or re-click
    }

    private var settingsWC: SettingsWindowController?
    private var updateConfirmWC: UpdateConfirmationWindowController?
    private var changelogWC: ChangelogWindowController?
    private var openMode: AlcoveOpenMode = .pinned
    private var isTopBarDragActive = false
    private var didAutoOpenForTopBarDrag = false
    private var isRestartingNiche = false
    private var lastAppliedProtectionFlags: (liveActivity: Bool, fallback: Bool)?
    private var lastAppliedBadgeFlags: (dock: Bool, dot: Bool)?
    private var lastAppliedAutoUpdateEnabled: Bool?

    init(runSelfTest: Bool, previewUpdate: Bool = false, previewChangelog: Bool = false) {
        self.runSelfTest = runSelfTest
        self.previewUpdate = previewUpdate
        self.previewChangelog = previewChangelog
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        store = LayoutStore()
        NSApp.appearance = store.settings.appearanceMode.nsAppearance
        engine = MenuBarEngine(store: store)
        updater = GitHubReleaseUpdater(store: store)
        alcoveVC = AlcoveViewController(engine: engine, store: store)
        panel = AlcovePanel(contentViewController: alcoveVC)

        wireCallbacks()

        if runSelfTest {
            engine.enableCrashGuardian = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.runAutomatedSelfTestAndExit()
            }
        } else {
            CrashRecoveryGuardian.installUncaughtExceptionRestore {
                // Run synchronously if we are on the main thread (process aborts right after the handler returns);
                // if on a background thread, leave the sentinel intact so the out-of-process pipe guardian restores cleanly on EOF.
                if Thread.isMainThread {
                    MainActor.assumeIsolated {
                        _ = CrashRecoveryGuardian.performEmergencyRestore()
                    }
                }
            }
            if !AXDiscoveryService.isAccessibilityTrusted {
                AXDiscoveryService.promptAccessibilityIfNeeded()
            }
            applyTriggerSettings()
            triggerController.start()
            dragCoordinator.start()
            // Hold Option (⌥) during launch to enter Safe Recovery Mode and restore all hidden icons!
            if NSEvent.modifierFlags.contains(.option) {
                let count = engine.performSafeLaunchRecovery()
                presentSafeRecoveryAlert(restoredCount: count)
            } else {
                engine.reconcileOnLaunch()
            }
            if previewUpdate {
                updater.simulatePreviewUpdate()
            }
            if previewChangelog {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                    self?.presentChangelogWindow(updatedFromVersion: "0.4.0")
                }
            } else if let upgradedFrom = updater.detectAndRecordVersionUpgrade() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                    self?.presentChangelogWindow(updatedFromVersion: upgradedFrom)
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        updater?.stop()
        // Disarm crash guardian cleanly before exiting so neither Quit nor Restart triggers emergency restore.
        engine?.crashGuardian.disarmCleanly()
        // On explicit Restart Niche, keep tucked state intact so icons don't flash onto the bar and re-hide;
        // on normal Quit, restore all Niche-managed icons cleanly via SwitchLedger.
        if !isRestartingNiche {
            engine?.restoreAllOnTerminate()
        }
        triggerController?.stop()
        dragCoordinator?.stop()
    }

    @objc private func triggerMoved() {
        guard panel.isVisible else { return }
        panel.alignPointer(to: engine.hider.triggerFrameAppKit)
    }

    private func wireCallbacks() {
        if let buttonWindow = engine.hider.triggerItem.button?.window {
            NotificationCenter.default.addObserver(self, selector: #selector(triggerMoved),
                                                   name: NSWindow.didMoveNotification, object: buttonWindow)
        }
        engine.hider.onTriggerClicked = { [weak self] in
            self?.handleTriggerClicked()
        }
        engine.hider.onTriggerRightClicked = { [weak self] in
            self?.showTriggerContextMenu()
        }
        engine.onItemsUpdated = { [weak self] _ in
            guard let self, self.panel.isVisible else { return }
            self.alcoveVC.reloadData()
        }
        engine.onBadgesUpdated = { [weak self] _ in
            guard let self, self.panel.isVisible else { return }
            self.alcoveVC.reloadData()
        }
        engine.onPauseStateChanged = { [weak self] _ in
            guard let self, self.panel.isVisible else { return }
            self.alcoveVC.reloadData()
        }
        engine.onStatusMessage = { [weak self] msg in
            self?.alcoveVC.updateFooter(status: msg)
        }
        engine.inputSources.onSourcesChanged = { [weak self] _ in
            guard let self else { return }
            self.engine.syncNativeInputSourceIcons()
            if self.panel.isVisible {
                self.alcoveVC.reloadData()
            }
        }

        panel.onDismissRequested = { [weak self] in
            self?.closeAlcove()
        }
        panel.triggerExclusionFrameProvider = { [weak self] in
            self?.engine.hider.triggerFrameAppKit
        }
        panel.onLegibilityPaletteChanged = { [weak self] palette in
            self?.alcoveVC.applyLegibilityPalette(palette)
        }
        panel.shouldSuppressOutsideDismiss = { [weak self] in
            guard let self else { return false }
            return self.engine.legacyMover.isSyntheticDragActive
                || self.isTopBarDragActive
                || self.engine.isRecentlyInvokingItem
                || self.alcoveVC.isLocalMenuActive
        }
        panel.onEscapeDuringDrag = { [weak self] in
            self?.alcoveVC.cancelInternalDrag()
        }

        alcoveVC.onRequestDismiss = { [weak self] in
            self?.closeAlcove()
        }
        alcoveVC.onRequestResize = { [weak self] in
            guard let self else { return }
            self.panel.updateSizeAnchored(
                below: self.engine.hider.triggerFrameAppKit,
                preferredSize: self.alcoveVC.preferredPanelSize
            )
        }
        alcoveVC.onRequestOpenSettings = { [weak self] in
            self?.openSettingsWindow()
        }
        alcoveVC.onUpdateBannerClicked = { [weak self] banner in
            self?.handleAlcoveUpdateBannerClicked(banner)
        }
        alcoveVC.onDismissUpdateBanner = { [weak self] tag in
            self?.updater.dismissUpdateBanner(for: tag)
        }
        alcoveVC.onInternalDragStateChanged = { [weak self] dragging in
            self?.panel.isInternalDragActive = dragging
        }

        updater.addStateObserver { [weak self] _ in
            guard let self else { return }
            self.alcoveVC.applyUpdateBanner(self.updater.activePanelBanner)
        }
        updater.onUserInitiatedUpdateAvailable = { [weak self] _, _ in
            self?.presentUpdateConfirmationWindow()
        }
        alcoveVC.applyUpdateBanner(updater.activePanelBanner)

        triggerController = TriggerController(
            triggerFrameProvider: { [weak self] in self?.engine.hider.triggerFrameAppKit },
            panelFrameProvider: { [weak self] in self?.panel.visibleGlassFrameInScreen },
            isPanelOpenProvider: { [weak self] in self?.panel.isEffectivelyVisible ?? false },
            shouldAutoCloseOnExitProvider: { [weak self] in self?.openMode == .hover },
            isDragSuspendedProvider: { [weak self] in
                guard let self else { return false }
                return self.panel.isInternalDragActive || self.isTopBarDragActive
                    || self.engine.isRecentlyInvokingItem || self.alcoveVC.isLocalMenuActive
            },
            onOpenRequested: { [weak self] src, isHover in
                self?.openAlcove(reason: src, mode: isHover ? .hover : .pinned)
            },
            onCloseRequested: { [weak self] _ in self?.closeAlcove() }
        )

        engine.onNativePermissionRequired = { [weak self] in
            guard let self else { return }
            self.alcoveVC.reloadData()
        }
        engine.onNativePopupClosed = { [weak self] closedWindowID in
            guard let self else { return }
            self.panel.restoreRestingLevel(ifYieldedBelow: closedWindowID)
        }

        dragCoordinator = MenuBarDragCoordinator(
            isSyntheticDragActive: { [weak self] in self?.engine.legacyMover.isSyntheticDragActive ?? false },
            cachedItemAtAXPoint: { [weak self] axPt in self?.engine.cachedItem(atAXPoint: axPt) },
            itemAtAXPoint: { [weak self] axPt in self?.engine.item(atAXPoint: axPt) },
            triggerFrameAppKit: { [weak self] in self?.engine.hider.triggerFrameAppKit },
            panelFrameAppKit: { [weak self] in self?.panel.visibleGlassFrameInScreen },
            dividerXProvider: { [weak self] in self?.engine.hider.triggerFrameAX?.minX }
        )
        dragCoordinator.onTopBarDragBegan = { [weak self] grabbed in
            guard let self else { return }
            self.isTopBarDragActive = true
            self.triggerController.cancelPendingTasks()
            self.didAutoOpenForTopBarDrag = !self.panel.isEffectivelyVisible
            if !self.panel.isEffectivelyVisible {
                self.openAlcove(reason: L10n.t("顶栏拖入", "Top-bar drag"), mode: .pinned)
            }
            self.alcoveVC.showTopBarDropInBanner(for: grabbed)
        }
        dragCoordinator.onTopBarDragMoved = { [weak self] _, screenPt in
            self?.alcoveVC.updateTopBarDragHover(at: screenPt)
        }
        dragCoordinator.onTopBarDroppedIntoAlcove = { [weak self] grabbed, _ in
            guard let self else { return }
            self.isTopBarDragActive = false
            self.didAutoOpenForTopBarDrag = false
            let target = self.alcoveVC.hideTopBarDropInBannerTarget()
            self.engine.tuckItem(
                grabbed,
                intoGroupID: target.groupID,
                beforeKey: target.beforeKey,
                beforeAliases: target.beforeAliases
            )
        }
        dragCoordinator.onTopBarDroppedLeftOfNiche = { [weak self] grabbed in
            guard let self else { return }
            self.isTopBarDragActive = false
            self.didAutoOpenForTopBarDrag = false
            let target = self.alcoveVC.hideTopBarDropInBannerTarget()
            self.engine.tuckItem(
                grabbed,
                intoGroupID: target.groupID,
                beforeKey: target.beforeKey,
                beforeAliases: target.beforeAliases
            )
        }
        dragCoordinator.onTopBarDragCancelled = { [weak self] in
            guard let self else { return }
            self.isTopBarDragActive = false
            let shouldClose = self.didAutoOpenForTopBarDrag
            self.didAutoOpenForTopBarDrag = false
            _ = self.alcoveVC.hideTopBarDropInBanner()
            if shouldClose {
                self.closeAlcove()
            }
        }
    }

    private func applyTriggerSettings() {
        let s = store.settings
        let targetAppearanceName = s.appearanceMode.nsAppearance?.name
        if NSApp.appearance?.name != targetAppearanceName {
            NSApp.appearance = s.appearanceMode.nsAppearance
        }
        triggerController.hoverEnabled = s.hoverTriggerEnabled
        triggerController.hoverOpenDelay = Double(s.hoverOpenDelayMs) / 1000.0
        triggerController.scrollGestureEnabled = s.scrollGestureEnabled
        triggerController.scrollGestureDirection = s.scrollGestureDirection
        dragCoordinator.isEnabled = s.cmdDragAutoOpenEnabled
        engine.hider.logoConfig = s.logoConfig

        let badgeFlags = (s.showDockBadges, s.showTriggerBadgeDot)
        if lastAppliedBadgeFlags.map({ $0 != badgeFlags }) ?? true {
            lastAppliedBadgeFlags = badgeFlags
            engine.applyBadgeSettings()
        }

        if !runSelfTest {
            let protFlags = (s.hideProtectionOverrideLiveActivity, s.hideProtectionOverrideFallbackIcon)
            if lastAppliedProtectionFlags.map({ $0 != protFlags }) ?? true {
                lastAppliedProtectionFlags = protFlags
                engine.applyProtectionOverrideSettings()
            }
        }

        panel.reduceMotionEnabled = s.reduceMotion
        panel.applyGlassTheme(s.glassTheme)
        panel.applyPanelChrome(borderEnabled: s.panelBorderEnabled, shadowEnabled: s.panelShadowEnabled)
        alcoveVC.applyLegibilityPalette(panel.currentLegibilityPalette())
        if panel.isVisible {
            alcoveVC.reloadData()
        }
        updateConfirmWC?.refreshLocalization()
        changelogWC?.refreshLocalization()
        if !runSelfTest && !previewUpdate {
            if lastAppliedAutoUpdateEnabled != s.autoUpdateEnabled {
                lastAppliedAutoUpdateEnabled = s.autoUpdateEnabled
                updater.applyAutoUpdateSetting(s.autoUpdateEnabled)
            }
        }
    }

    /// Clicking Niche's menu bar icon always yields predictable persistent control:
    /// - Closed → opens in `.pinned` mode (stays open while dragging icons until outside click / Esc / re-click).
    /// - Open via `.hover` → promotes to `.pinned` so a click right after hover keeps it open instead of flickering closed.
    /// - Open via `.pinned` → closes cleanly.
    private func handleTriggerClicked() {
        triggerController.cancelPendingTasks()
        if panel.isEffectivelyVisible && panel.isVisible {
            if openMode == .hover {
                openMode = .pinned
                engine.setStatus(L10n.t("已固定常显 · 点击外部收起", "Pinned open · Click outside to close"))
            } else {
                closeAlcove()
            }
        } else {
            openAlcove(reason: L10n.t("点击", "Click"), mode: .pinned)
        }
    }

    private func toggleAlcove(reason: String) {
        if panel.isEffectivelyVisible && panel.isVisible {
            closeAlcove()
        } else {
            openAlcove(reason: reason, mode: .pinned)
        }
    }

    private func openAlcove(reason: String, mode: AlcoveOpenMode = .pinned) {
        openMode = mode
        triggerController.cancelPendingTasks()
        dragCoordinator.ensureEventTapUpgraded()
        engine.inputSources.refresh()
        engine.syncNativeInputSourceIcons()
        engine.hider.updateTriggerAppearance(isOpen: true)
        engine.setStatus(L10n.t(
            "\(reason)唤出 · \(String(format: "%.1f", engine.lastDiscoveryMs))ms",
            "\(reason) · \(String(format: "%.1f", engine.lastDiscoveryMs))ms"
        ))
        panel.reduceMotionEnabled = store.settings.reduceMotion
        panel.applyGlassTheme(store.settings.glassTheme)
        panel.applyPanelChrome(
            borderEnabled: store.settings.panelBorderEnabled,
            shadowEnabled: store.settings.panelShadowEnabled
        )
        alcoveVC.applyLegibilityPalette(panel.currentLegibilityPalette())
        alcoveVC.applyUpdateBanner(updater.activePanelBanner)
        alcoveVC.reloadData()
        panel.showAnchored(
            below: engine.hider.triggerFrameAppKit,
            preferredSize: alcoveVC.preferredPanelSize
        )
        engine.setPanelVisibleForExitWatch(true)
        // Non-blocking AX refresh so opening the panel (including during ⌘-drag) NEVER stalls MainActor or CGEventTap!
        engine.refreshAsync(forceFullScan: false) { [weak self] in
            guard let self, self.panel.isEffectivelyVisible else { return }
            self.engine.setStatus(L10n.t(
                "\(reason)唤出 · \(String(format: "%.1f", self.engine.lastDiscoveryMs))ms",
                "\(reason) · \(String(format: "%.1f", self.engine.lastDiscoveryMs))ms"
            ))
        }
    }

    private func closeAlcove() {
        triggerController.cancelPendingTasks()
        openMode = .pinned
        alcoveVC.cancelInternalDrag()
        engine.setPanelVisibleForExitWatch(false)
        engine.hider.updateTriggerAppearance(isOpen: false)
        panel.hideAnimated()
    }

    private func showTriggerContextMenu() {
        triggerController.suppressHoverUntilTriggerExit()
        triggerController.isRightClickMenuActive = true
        defer {
            triggerController.isRightClickMenuActive = false
            triggerController.suppressHoverUntilTriggerExit()
        }
        let menu = NSMenu()
        if case .readyToInstall(let release, _, _) = updater.state {
            menu.addItem(withTitle: L10n.t("重启以更新至 \(release.tagName)…", "Restart to Update to \(release.tagName)…"), action: #selector(menuInstallReadyUpdate), keyEquivalent: "")
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: panel.isEffectivelyVisible ? L10n.t("收起 Niche 面板", "Hide Niche Panel") : L10n.t("展开 Niche 面板", "Open Niche Panel"), action: #selector(menuToggleAlcove), keyEquivalent: "")
        let pauseItem = NSMenuItem(
            title: engine.isHidingPaused
                ? L10n.t("恢复隐藏收纳", "Resume Hiding")
                : L10n.t("暂停隐藏（临时全部显示）", "Pause Hiding (Show All)"),
            action: #selector(menuTogglePauseHiding),
            keyEquivalent: ""
        )
        pauseItem.state = engine.isHidingPaused ? .on : .off
        menu.addItem(pauseItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.t("偏好设置…", "Settings…"), action: #selector(menuOpenSettings), keyEquivalent: ",")
        menu.addItem(withTitle: L10n.t("检查更新…", "Check for Updates…"), action: #selector(menuCheckForUpdates), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.t("重启 Niche", "Restart Niche"), action: #selector(menuRestartNiche), keyEquivalent: "")
        menu.addItem(withTitle: L10n.t("退出 Niche", "Quit Niche"), action: #selector(menuQuit), keyEquivalent: "q")
        for item in menu.items {
            item.target = self
        }
        engine.hider.triggerItem.menu = menu
        engine.hider.triggerItem.button?.performClick(nil)
        engine.hider.triggerItem.menu = nil
    }

    @objc private func menuToggleAlcove() { toggleAlcove(reason: L10n.t("菜单", "Menu")) }
    @objc private func menuTogglePauseHiding() {
        engine.setHidingPaused(!engine.isHidingPaused)
    }
    @objc private func menuOpenSettings() { openSettingsWindow() }
    @objc private func menuRestartNiche() {
        let bundlePath = Bundle.main.bundlePath
        let isAppBundle = bundlePath.hasSuffix(".app")
        let launchPath = isAppBundle ? bundlePath : (Bundle.main.executablePath ?? bundlePath)

        // Verify the bundle/binary still exists at its launch path BEFORE skipping restoreAllOnTerminate!
        guard FileManager.default.fileExists(atPath: launchPath) else {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.t("无法自动重启 Niche", "Unable to Restart Niche")
            alert.informativeText = L10n.t(
                "原启动路径已不存在（可能移动了 Niche.app 的位置）。请手动退出后再从新位置重新打开 Niche。",
                "Niche.app is no longer at its original launch path. Please quit and reopen Niche from its new location."
            )
            alert.addButton(withTitle: L10n.t("好", "OK"))
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }

        let pid = ProcessInfo.processInfo.processIdentifier
        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Wait up to 3s for current PID to exit cleanly; abort rather than spawning a duplicate instance if still alive.
        let waitScript = "for _ in $(seq 1 60); do kill -0 \(pid) 2>/dev/null || break; sleep 0.05; done; kill -0 \(pid) 2>/dev/null && exit 1;"
        if isAppBundle {
            launcher.arguments = ["-c", "\(waitScript) open -n \"$1\"", "_", launchPath]
        } else {
            launcher.arguments = ["-c", "\(waitScript) \"$1\" &", "_", launchPath]
        }
        launcher.standardInput = FileHandle.nullDevice
        launcher.standardOutput = FileHandle.nullDevice
        launcher.standardError = FileHandle.nullDevice

        do {
            try launcher.run()
            isRestartingNiche = true
            NSApp.terminate(nil)
        } catch {
            engine.setStatus(L10n.t("重启失败，请手动退出并重新打开 Niche", "Restart failed — please quit and reopen Niche"))
        }
    }

    private func presentSafeRecoveryAlert(restoredCount: Int) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.t("已进入 Niche 安全恢复模式", "Niche Safe Recovery Mode")
        alert.informativeText = L10n.t(
            "检测到启动时按住了 Option (⌥) 键。已恢复 \(restoredCount) 个被 Niche 收纳隐藏的菜单栏应用并暂停隐藏；你随时可以右键顶栏 Niche 图标点击「恢复隐藏收纳」。",
            "Option (⌥) was held at launch. Restored \(restoredCount) hidden menu bar apps and paused hiding. Right-click the Niche menu bar icon anytime to resume hiding."
        )
        alert.addButton(withTitle: L10n.t("知道了", "OK"))
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
    @objc private func menuCheckForUpdates() {
        openSettingsWindow()
        settingsWC?.selectAboutPaneAndCheckUpdates()
    }
    @objc private func menuInstallReadyUpdate() {
        updater.installReadyUpdate()
    }
    private func handleAlcoveUpdateBannerClicked(_ banner: GitHubReleaseUpdater.PanelUpdateBanner) {
        closeAlcove()
        presentUpdateConfirmationWindow()
    }

    private func presentUpdateConfirmationWindow() {
        if updateConfirmWC == nil {
            let wc = UpdateConfirmationWindowController(updater: updater)
            wc.onWindowClosed = { [weak self] in
                self?.updateConfirmWC = nil
            }
            updateConfirmWC = wc
        }
        updateConfirmWC?.present()
    }

    private func presentChangelogWindow(updatedFromVersion: String? = nil) {
        if changelogWC == nil {
            let wc = ChangelogWindowController(
                currentVersion: updater.currentVersionString,
                releasesPageURL: updater.releasesPageURL,
                updatedFromVersion: updatedFromVersion
            )
            wc.onWindowClosed = { [weak self] in
                self?.changelogWC = nil
            }
            changelogWC = wc
        }
        changelogWC?.present(updatedFromVersion: updatedFromVersion)
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    private func openSettingsWindow() {
        closeAlcove()
        if settingsWC == nil {
            let wc = SettingsWindowController(store: store, engine: engine, updater: updater)
            wc.onSettingsChanged = { [weak self] in
                guard let self else { return }
                self.applyTriggerSettings()
                if self.panel.isVisible {
                    self.alcoveVC.reloadData()
                }
            }
            wc.onLaunchAtLoginToggled = { [weak self] enabled in
                self?.applyLaunchAtLogin(enabled)
            }
            wc.onPresentUpdateConfirmation = { [weak self] in
                self?.presentUpdateConfirmationWindow()
            }
            wc.onPresentChangelog = { [weak self] in
                self?.presentChangelogWindow(updatedFromVersion: nil)
            }
            wc.onWindowClosed = { [weak self] in
                // Release Settings window on close so idle RAM stays minimal
                self?.settingsWC = nil
            }
            settingsWC = wc
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWC?.showWindow(nil)
        settingsWC?.window?.makeKeyAndOrderFront(nil)
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Registration requires running from a signed .app bundle; ignore in raw CLI runs
        }
    }

    // MARK: - Automated Self-Test

    private func runAutomatedSelfTestAndExit() {
        panel.applyGlassTheme(store.settings.glassTheme)
        panel.applyPanelChrome(
            borderEnabled: store.settings.panelBorderEnabled,
            shadowEnabled: store.settings.panelShadowEnabled
        )
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.5.0"
        print("========== Niche v\(ver) Native macOS 27 Self-Test ==========")
        print("OS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
        print("Backend: \(engine.backend.backendName)")
        print("Panel Material: \(panel.activeMaterialName) | hasShadow=\(panel.hasShadow) | border=\(panel.panelBorderEnabled) | roundedShadow=\(panel.panelShadowEnabled)")
        let logoList = NicheLogoRenderer.shared.availableLogos()
        let renderedPeek = NicheLogoRenderer.shared.image(config: store.settings.logoConfig, pointSize: NSSize(width: 18, height: 18), forMenuBar: true)
        let renderedGrad = NicheLogoRenderer.shared.image(
            config: LogoAppearanceConfig(logoID: "Niche-Peek", colorMode: .gradient, primaryHex: "#3B82F6", secondaryHex: "#EC4899"),
            pointSize: NSSize(width: 24, height: 24)
        )
        print("Custom SVG Logos: count=\(logoList.count) | active=\(store.settings.logoID) | mode=\(store.settings.logoColorMode.rawValue) | menuBarImg=\(renderedPeek.size) template=\(renderedPeek.isTemplate) | gradImg=\(renderedGrad.size) template=\(renderedGrad.isTemplate)")
        print("System Liquid Glass Summary: \(SystemGlassEnvironment.localizedSummary())")
        print("AX Trusted: \(AXDiscoveryService.isAccessibilityTrusted) | NativeHider Access: \(engine.nativeHider.hasAccess) (\(engine.nativeHider.accessMethod)) | LedgerEntries: \(engine.switchLedger.entries.count)")
        print("Strictly Single NSStatusItem (no spacer -> no » chevron): legacySpacerItem == nil -> \(engine.hider.legacySpacerItem == nil)")
        print(String(format: "[Memory] Idle Launch: %.2f MB", MemoryTelemetry.physicalFootprintMB()))

        engine.refresh(forceFullScan: true)
        let coldMs = engine.lastDiscoveryMs
        let coldCount = engine.items.count
        engine.refresh(forceFullScan: false)
        let warmMs = engine.lastDiscoveryMs
        let warmCount = engine.items.count
        let grouped = store.groupedLiveItems(from: engine.items, bundleAliases: engine.bundleAliasMap())
        let displayedTuckedCount = grouped.reduce(0) { $0 + $1.items.count }
        print("[Discovery] Cold: \(coldCount) items in \(String(format: "%.2f", coldMs)) ms | Warm: \(warmCount) items in \(String(format: "%.2f", warmMs)) ms")
        let visibleMainItems = engine.items.filter { !$0.isInHiddenZone && $0.isManageableItem }
        print("[Completeness] Saved tucked keys=\(store.allTuckedKeys.count) | Displayed in Niche alcove=\(displayedTuckedCount) -> \(grouped.flatMap(\.items).map(\.displayLabel))")
        print("[MainBar Drawer] Visible manageable items=\(visibleMainItems.count) -> \(visibleMainItems.prefix(8).map(\.displayLabel))")

        // Verify all 4 distinct panel materials switch cleanly at runtime
        let originalTheme = store.settings.glassTheme
        var materialSummary: [String] = []
        for theme in GlassThemeStyle.allCases {
            panel.applyGlassTheme(theme)
            materialSummary.append("\(theme.displayName)=\(panel.activeMaterialName)")
        }
        panel.applyGlassTheme(originalTheme)
        print("[Materials] " + materialSummary.joined(separator: " | "))
        dragCoordinator.start()
        print("[DragCoordinator] usingCGEventTap=\(dragCoordinator.isUsingEventTap)")
        dragCoordinator.stop()
        print("[Permissions] AX=\(AXDiscoveryService.isAccessibilityTrusted) | NativeHider=\(engine.nativeHider.hasAccess)")
        print("[ProtectionOverride] Supported=\(ProtectionOverrideHider.isSupportedOnCurrentOS) | WriteAccess=\(engine.protectionOverrideHider.hasWriteAccess) | ActiveClients=\(engine.protectionOverrideHider.liveDetectedClientCount())")

        // Render both Grid and List Pure AppKit Liquid Glass views
        alcoveVC.reloadData()
        panel.showAnchored(below: engine.hider.triggerFrameAppKit, preferredSize: alcoveVC.preferredPanelSize)
        RunLoop.main.run(until: Date().addingTimeInterval(0.30))
        print("[UI] Grid panel frame: \(panel.frame) visible=\(panel.isVisible)")
        print(String(format: "[Memory] Grid Open (Pure AppKit + Liquid Glass): %.2f MB", MemoryTelemetry.physicalFootprintMB()))

        var s = store.settings
        s.showAppNames = true
        store.settings = s
        alcoveVC.reloadData()
        panel.updateSizeAnchored(below: engine.hider.triggerFrameAppKit, preferredSize: alcoveVC.preferredPanelSize, animated: false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        print("[UI] List panel frame: \(panel.frame) visible=\(panel.isVisible)")
        print(String(format: "[Memory] List Open (Pure AppKit + Liquid Glass): %.2f MB", MemoryTelemetry.physicalFootprintMB()))

        // Restore showAppNames back to default false
        s.showAppNames = false
        store.settings = s
        panel.hideAnimated()
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        print(String(format: "[Memory] Dismissed: %.2f MB", MemoryTelemetry.physicalFootprintMB()))

        print("[Input Sources] Count=\(engine.inputSources.sources.count): \(engine.inputSources.sources.map { "\($0.shortBadge):\($0.localizedName)\($0.isSelected ? "*" : "")" })")
        let nativeColorImg = engine.inputSources.activeNativeIcon(preferAppIcon: true, pointSize: 30)
        let nativeMenuImg = engine.inputSources.activeNativeIcon(preferAppIcon: false, pointSize: 22)
        print("[Input Icon] Native color=\(nativeColorImg != nil) (size=\(nativeColorImg?.size ?? .zero), template=\(nativeColorImg?.isTemplate ?? false)) | Native menu=\(nativeMenuImg != nil) (size=\(nativeMenuImg?.size ?? .zero), template=\(nativeMenuImg?.isTemplate ?? false))")
        print("==============================================")
        NSApp.terminate(nil)
    }
}
