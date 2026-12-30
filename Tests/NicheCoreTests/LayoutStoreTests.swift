import Foundation
import NicheCore
@testable import NicheMenuBarEngine
import Testing

@Suite("LayoutStore Atomic Persistence & Grouping")
@MainActor
struct LayoutStoreTests {
    private func makeTempStorage() throws -> (dir: URL, file: URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("NicheTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (dir, dir.appendingPathComponent("layout.json"))
    }

    @Test("Atomic persistence survives reloads")
    func atomicPersistenceAcrossReloads() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store1 = LayoutStore(storageURL: url)
        let devGroup = store1.addGroup(name: "开发工具")
        store1.tuckItem(key: "org.p0deje.Maccy#0", intoGroupID: devGroup.id)
        store1.tuckItem(key: "com.depthpicture.PixPin#0", intoGroupID: devGroup.id)

        var s = store1.settings
        s.showAppNames = true
        s.gridColumns = 3
        s.hoverOpenDelayMs = 180
        s.triggerIconStyle = .drawer
        store1.settings = s

        let store2 = LayoutStore(storageURL: url)
        #expect(store2.groups.count == 3)
        #expect(store2.groups.last?.name == "开发工具")
        #expect(store2.groups.last?.itemKeys == ["org.p0deje.Maccy#0", "com.depthpicture.PixPin#0"])
        #expect(store2.settings.showAppNames == true)
        #expect(store2.settings.gridColumns == 3)
        #expect(store2.settings.hoverOpenDelayMs == 180)
        #expect(store2.settings.triggerIconStyle == .drawer)
    }

    @Test("Reordering, cross-group move, and release to main bar")
    func reorderCrossGroupMoveAndRelease() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LayoutStore(storageURL: url)
        let g0 = store.groups[0].id
        let g1 = store.groups[1].id

        store.tuckItem(key: "a#0", intoGroupID: g0)
        store.tuckItem(key: "b#0", intoGroupID: g0)
        store.tuckItem(key: "c#0", intoGroupID: g0)

        store.moveItem(key: "c#0", toGroupID: g0, before: "a#0")
        #expect(store.groups[0].itemKeys == ["c#0", "a#0", "b#0"])

        store.moveItem(key: "b#0", toGroupID: g1, before: nil)
        #expect(store.groups[0].itemKeys == ["c#0", "a#0"])
        #expect(store.groups[1].itemKeys == ["b#0"])

        store.releaseItem(key: "a#0")
        #expect(store.groups[0].itemKeys == ["c#0"])
        #expect(store.document.pinnedMainBarKeys.contains("a#0"))
    }

    @Test("Deleting a group migrates items to primary group")
    func deleteGroupMigratesOrphans() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LayoutStore(storageURL: url)
        let extra = store.addGroup(name: "临时分组")
        store.tuckItem(key: "app.one#0", intoGroupID: extra.id)
        store.tuckItem(key: "app.two#0", intoGroupID: extra.id)

        store.deleteGroup(id: extra.id)
        #expect(!store.groups.contains(where: { $0.id == extra.id }))
        #expect(store.groups[0].itemKeys.contains("app.one#0"))
        #expect(store.groups[0].itemKeys.contains("app.two#0"))
    }

    @Test("Syncing live hidden items preserves offline apps")
    func syncHiddenItemsPreservesOfflineApps() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LayoutStore(storageURL: url)
        store.tuckItem(key: "com.offline.app#0")
        store.syncHiddenItems(["com.online.app#0"])
        #expect(store.groups[0].itemKeys == ["com.offline.app#0", "com.online.app#0"])
    }

    @Test("ControlCenter trackedApplications binary plist codec toggles isAllowed and preserves other keys")
    func controlCenterPlistCodecRoundTrip() throws {
        let initialEntries: [Any] = [
            ["bundle": ["_0": "app.monitorcontrol.MonitorControl"]],
            [
                "isAllowed": true,
                "location": ["bundle": ["_0": "app.monitorcontrol.MonitorControl"]],
                "menuItemLocations": [["bundle": ["_0": "app.monitorcontrol.MonitorControl"]]]
            ]
        ]
        let innerData = try PropertyListSerialization.data(fromPropertyList: initialEntries, format: .binary, options: 0)
        let rootDict: [String: Any] = [
            "trackedApplications": innerData,
            "unrelatedKey": "keep-me"
        ]
        let rootData = try PropertyListSerialization.data(fromPropertyList: rootDict, format: .binary, options: 0)

        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "app.monitorcontrol.MonitorControl", inPlistData: rootData) == true)

        // Hide existing app
        let hiddenData = try ControlCenterPlistCodec.updatingRootPlistData(
            rootData,
            bundleID: "app.monitorcontrol.MonitorControl",
            isAllowed: false
        )
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "app.monitorcontrol.MonitorControl", inPlistData: hiddenData) == false)
        #expect(ControlCenterPlistCodec.hiddenBundleIDs(inPlistData: hiddenData).contains("app.monitorcontrol.MonitorControl"))

        // Add & hide a brand-new app while keeping unrelated root keys intact
        let addedData = try ControlCenterPlistCodec.updatingRootPlistData(
            hiddenData,
            bundleID: "kr.l2mgroup.WinDock",
            isAllowed: false
        )
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "kr.l2mgroup.WinDock", inPlistData: addedData) == false)
        let decodedRoot = try PropertyListSerialization.propertyList(from: addedData, options: [], format: nil) as? [String: Any]
        #expect(decodedRoot?["unrelatedKey"] as? String == "keep-me")

        // Restore app back to visible
        let restoredData = try ControlCenterPlistCodec.updatingRootPlistData(
            addedData,
            bundleID: "app.monitorcontrol.MonitorControl",
            isAllowed: true
        )
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "app.monitorcontrol.MonitorControl", inPlistData: restoredData) == true)
        #expect(!ControlCenterPlistCodec.hiddenBundleIDs(inPlistData: restoredData).contains("app.monitorcontrol.MonitorControl"))
        #expect(ControlCenterPlistCodec.allowedBundleIDs(inPlistData: restoredData).contains("app.monitorcontrol.MonitorControl"))
        #expect(!ControlCenterPlistCodec.allowedBundleIDs(inPlistData: restoredData).contains("kr.l2mgroup.WinDock"))
    }

    @Test("GlassThemeStyle backward-compatible decoding and Input Method manageability")
    func glassThemeAndInputMethodManageability() throws {
        // Legacy JSON without glassTheme key must decode cleanly to `.auto`
        let legacyJSON = """
        {
          "showAppNames": false,
          "gridColumns": 4,
          "glassTheme": "regular",
          "hoverTriggerEnabled": true,
          "hoverOpenDelayMs": 120,
          "scrollGestureEnabled": true,
          "autoCloseAfterClick": true,
          "showInputSourceModule": true,
          "showMainBarDrawerInAlcove": true,
          "liveIconCaptureEnabled": false,
          "iconRenderStyle": "monochrome",
          "launchAtLogin": false,
          "triggerIconStyle": "drawer"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(NicheSettings.self, from: legacyJSON)
        let migratedData = try JSONEncoder().encode(decoded)
        let migrated = try #require(JSONSerialization.jsonObject(with: migratedData) as? [String: Any])
        #expect(migrated["iconRenderStyle"] == nil)
        #expect(migrated["liveIconCaptureEnabled"] == nil)
        #expect(decoded.glassTheme == .auto)
        #expect(decoded.gridColumnMode == .fixed4)
        #expect(decoded.logoID == NicheLogoOption.defaultLogoID)
        #expect(decoded.logoColorMode == .monochrome)
        #expect(decoded.panelBorderEnabled == true)
        #expect(decoded.panelShadowEnabled == true)

        // Custom colored/gradient logo + singleRow / custom grid + chrome toggles round-trip cleanly
        var custom = NicheSettings()
        custom.logoID = "Niche-Grid"
        custom.logoColorMode = .gradient
        custom.logoPrimaryHex = "#F97316"
        custom.logoSecondaryHex = "#EC4899"
        custom.gridColumnMode = .custom
        custom.gridColumns = 7
        custom.panelBorderEnabled = false
        custom.panelShadowEnabled = true
        let encoded = try JSONEncoder().encode(custom)
        let roundTripped = try JSONDecoder().decode(NicheSettings.self, from: encoded)
        #expect(roundTripped == custom)
        #expect(NicheLogoOption.builtIn.count == 9)
        #expect(LogoColorMode.monochrome.displayName == "单色")
        #expect(GlassThemeStyle.allCases.map(\.displayName) == ["跟随系统", "清透玻璃", "柔雾微透"])
        #expect(GridColumnLayoutMode.allCases.map(\.displayName) == ["3 列", "4 列", "5 列", "一行", "自定义"])

        // Input Method (`com.apple.TextInputMenuAgent`) must be a first-class manageable item with friendly label
        let ime = MenuBarItem(
            key: ItemKey(bundleID: MenuBarItem.inputMethodBundleID, instanceIndex: 0),
            pid: 999,
            appName: "TextInputMenuAgent",
            axTitle: "",
            axDescription: "",
            frame: .zero,
            actions: ["AXPress"],
            isSystemItem: true,
            isOutsideApplications: false,
            appPath: "/System/Library/CoreServices/TextInputMenuAgent.app",
            isInHiddenZone: true
        )
        #expect(ime.isInputMethodItem == true)
        #expect(ime.isManageableItem == true)
        #expect(ime.displayLabel == "输入法")

        let otherSystem = MenuBarItem(
            key: ItemKey(bundleID: "com.apple.systemuiserver", instanceIndex: 0),
            pid: 100,
            appName: "SystemUIServer",
            axTitle: "",
            axDescription: "",
            frame: .zero,
            actions: [],
            isSystemItem: true,
            isOutsideApplications: false,
            appPath: nil,
            isInHiddenZone: false
        )
        #expect(otherSystem.isManageableItem == false)
    }

    @Test("Split parent/helper ControlCenter codec matches menuItemLocations without duplicating entries")
    func splitParentHelperControlCenterCodec() throws {
        // Real macOS 27 schema for Gemini & WPS Office
        let entries: [Any] = [
            ["bundle": ["_0": "com.google.GeminiMacOS"]],
            [
                "isAllowed": true,
                "location": ["bundle": ["_0": "com.google.GeminiMacOS"]],
                "menuItemLocations": [["bundle": ["_0": "com.google.GeminiMacOS.launcher"]]]
            ],
            ["bundle": ["_0": "com.kingsoft.wpsoffice.mac"]],
            [
                "isAllowed": false,
                "location": ["bundle": ["_0": "com.kingsoft.wpsoffice.mac"]],
                "menuItemLocations": [
                    ["bundle": ["_0": "cn.wps.wpscloudsvr"]],
                    ["bundle": ["_0": "com.kingsoft.wpsoffice.mac"]]
                ]
            ]
        ]
        let inner = try PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
        let root = try PropertyListSerialization.data(fromPropertyList: ["trackedApplications": inner], format: .binary, options: 0)

        // Querying by EITHER parent or helper matches the exact record
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "com.google.GeminiMacOS", inPlistData: root) == true)
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "com.google.GeminiMacOS.launcher", inPlistData: root) == true)
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "cn.wps.wpscloudsvr", inPlistData: root) == false)

        // hiddenBundleIDs exposes BOTH parent and helper bundle IDs
        let hidden = ControlCenterPlistCodec.hiddenBundleIDs(inPlistData: root)
        #expect(hidden.contains("com.kingsoft.wpsoffice.mac"))
        #expect(hidden.contains("cn.wps.wpscloudsvr"))
        #expect(!hidden.contains("com.google.GeminiMacOS.launcher"))

        // relatedBundleIDs resolves parent <-> helper bidirectionally
        #expect(ControlCenterPlistCodec.relatedBundleIDs(for: "com.google.GeminiMacOS", inTrackedValue: inner) == ["com.google.GeminiMacOS.launcher"])
        #expect(ControlCenterPlistCodec.relatedBundleIDs(for: "com.google.GeminiMacOS.launcher", inTrackedValue: inner) == ["com.google.GeminiMacOS"])

        // Hiding by helper bundle ID flips the parent record IN-PLACE without appending a duplicate!
        let hiddenGemini = try ControlCenterPlistCodec.updatingRootPlistData(
            root,
            bundleID: "com.google.GeminiMacOS.launcher",
            isAllowed: false
        )
        let recordsAfter = ControlCenterPlistCodec.trackedRecords(inPlistData: hiddenGemini)
        #expect(recordsAfter.count == 2)
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "com.google.GeminiMacOS", inPlistData: hiddenGemini) == false)
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "com.google.GeminiMacOS.launcher", inPlistData: hiddenGemini) == false)
        #expect(ControlCenterPlistCodec.hiddenBundleIDs(inPlistData: hiddenGemini).contains("com.google.GeminiMacOS.launcher"))

        // Unrecorded helper uses fallbackPrimaryBundleID as primary key
        let addedHelper = try ControlCenterPlistCodec.updatingRootPlistData(
            hiddenGemini,
            bundleID: "com.example.App.helper",
            isAllowed: false,
            fallbackPrimaryBundleID: "com.example.App"
        )
        let newRec = try #require(ControlCenterPlistCodec.trackedRecords(inPlistData: addedHelper).first(where: { $0.primaryBundleID == "com.example.App" }))
        #expect(newRec.menuItemBundleIDs == ["com.example.App.helper"])
        #expect(newRec.isAllowed == false)
    }

    @Test("LayoutStore groupedLiveItems resolves parent-to-helper aliases cleanly")
    func groupedLiveItemsResolvesParentHelperAlias() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LayoutStore(storageURL: url)
        let g1 = store.groups[1].id
        // User previously tucked the parent bundle ID
        store.tuckItem(key: "com.google.GeminiMacOS#0", intoGroupID: g1)

        // Live AX discovery sees the embedded helper process owning the status item
        let helper = MenuBarItem(
            key: ItemKey(bundleID: "com.google.GeminiMacOS.launcher", instanceIndex: 0),
            pid: 54224,
            appName: "GeminiAppLauncher",
            axTitle: "",
            axDescription: "",
            frame: CGRect(x: 1547, y: 3, width: 34, height: 24),
            actions: ["AXPress"],
            isSystemItem: false,
            isOutsideApplications: false,
            appPath: "/Applications/Gemini.app/Contents/Helpers/GeminiAppLauncher.app",
            isInHiddenZone: true
        )

        let grouped = store.groupedLiveItems(
            from: [helper],
            bundleAliases: ["com.google.GeminiMacOS": ["com.google.GeminiMacOS.launcher"]]
        )
        #expect(grouped[0].items.isEmpty)
        #expect(grouped[1].items.map(\.id) == ["com.google.GeminiMacOS.launcher#0"])

        // Releasing by helper clears the saved parent alias key too
        store.releaseItem(key: "com.google.GeminiMacOS.launcher#0", removingAliases: ["com.google.GeminiMacOS#0"])
        #expect(!store.allTuckedKeys.contains("com.google.GeminiMacOS#0"))
        #expect(!store.allTuckedKeys.contains("com.google.GeminiMacOS.launcher#0"))
    }

    @Test("GitHub Release parser, semantic version comparison, asset selection, and SHA-256 parsing")
    func githubReleaseUpdaterModel() throws {
        // Semver ordering (including v-prefix, 2-part versions, and prerelease < stable)
        let v100 = try #require(SemanticVersion(parsing: "v1.0.0"))
        let v101 = try #require(SemanticVersion(parsing: "1.0.1"))
        let v110Beta = try #require(SemanticVersion(parsing: "v1.1.0-beta.1"))
        let v110 = try #require(SemanticVersion(parsing: "V1.1"))
        #expect(v100 < v101)
        #expect(v101 < v110Beta)
        #expect(v110Beta < v110)
        #expect(SemanticVersion(parsing: "not-a-version") == nil)

        // Parse realistic GitHub Releases API JSON with arm64 DMG + sha256 sidecar + x86_64 zip
        let sampleJSON = """
        {
          "tag_name": "v1.2.0",
          "name": "Niche v1.2.0",
          "body": "## What's New\\n- 修复 Gemini 等父子进程菜单栏图标定位\\n- 支持 GitHub Release 自动检查与下载更新",
          "html_url": "https://github.com/zzephyrxx/Niche/releases/tag/v1.2.0",
          "published_at": "2026-12-29T12:00:00Z",
          "prerelease": false,
          "draft": false,
          "assets": [
            {
              "name": "Niche-1.2.0-macOS-x86_64.zip",
              "browser_download_url": "https://github.com/zzephyrxx/Niche/releases/download/v1.2.0/Niche-1.2.0-macOS-x86_64.zip",
              "size": 1900000
            },
            {
              "name": "Niche-1.2.0-macOS-arm64.dmg",
              "browser_download_url": "https://github.com/zzephyrxx/Niche/releases/download/v1.2.0/Niche-1.2.0-macOS-arm64.dmg",
              "size": 2150000,
              "digest": "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
            },
            {
              "name": "Niche-1.2.0-macOS-arm64.dmg.sha256",
              "browser_download_url": "https://github.com/zzephyrxx/Niche/releases/download/v1.2.0/Niche-1.2.0-macOS-arm64.dmg.sha256",
              "size": 96
            }
          ]
        }
        """.data(using: .utf8)!

        let release = try #require(try GitHubReleaseParser.parseRelease(from: sampleJSON))
        #expect(release.version == SemanticVersion(major: 1, minor: 2, patch: 0))
        #expect(release.version > v100)
        #expect(release.shortReleaseSummary == "What's New")

        let armPkg = try #require(ReleaseAssetSelector.selectBestPackage(from: release.assets, architecture: "arm64"))
        #expect(armPkg.packageAsset.name == "Niche-1.2.0-macOS-arm64.dmg")
        #expect(armPkg.checksumAsset?.name == "Niche-1.2.0-macOS-arm64.dmg.sha256")
        #expect(armPkg.packageAsset.sha256DigestHex == "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef")

        let intelPkg = try #require(ReleaseAssetSelector.selectBestPackage(from: release.assets, architecture: "x86_64"))
        #expect(intelPkg.packageAsset.name == "Niche-1.2.0-macOS-x86_64.zip")

        // SHA-256 sidecar text parser
        let shaText = "e41e1591a73dc8b2968a7ad5281e58316db8be56179b8a1a2bd60706b7a735d4  Niche-1.2.0-macOS-arm64.dmg\n"
        #expect(ReleaseAssetSelector.parseSHA256Text(shaText, expectedFilename: "Niche-1.2.0-macOS-arm64.dmg")
            == "e41e1591a73dc8b2968a7ad5281e58316db8be56179b8a1a2bd60706b7a735d4")

        // Web fallback parser (rate-limit resilient path)
        let webJSON = #"{"id":123,"tag_name":"v1.3.0"}"#.data(using: .utf8)!
        #expect(GitHubReleaseParser.parseWebLatestTag(from: webJSON) == "v1.3.0")
        let expandedHTML = """
        <a href="/zzephyrxx/Niche/releases/download/v1.3.0/Niche-1.3.0-macOS-arm64.dmg">dmg</a>
        <a href="/zzephyrxx/Niche/releases/download/v1.3.0/Niche-1.3.0-macOS-arm64.dmg.sha256">sha</a>
        """
        let webAssets = GitHubReleaseParser.parseExpandedAssetsHTML(expandedHTML, owner: "zzephyrxx", repo: "Niche", tag: "v1.3.0")
        #expect(webAssets.map(\.name) == ["Niche-1.3.0-macOS-arm64.dmg", "Niche-1.3.0-macOS-arm64.dmg.sha256"])
        #expect(ReleaseAssetSelector.selectBestPackage(from: webAssets, architecture: "arm64")?.packageAsset.name == "Niche-1.3.0-macOS-arm64.dmg")

        // autoUpdateEnabled defaults to true for legacy JSON and round-trips false cleanly
        let legacyJSON = """
        { "gridColumns": 4 }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(NicheSettings.self, from: legacyJSON)
        #expect(decoded.autoUpdateEnabled == true)
        var disabled = decoded
        disabled.autoUpdateEnabled = false
        let roundTripped = try JSONDecoder().decode(NicheSettings.self, from: try JSONEncoder().encode(disabled))
        #expect(roundTripped.autoUpdateEnabled == false)
    }

    @Test("Exiting a watched process removes its icon immediately via kernel NOTE_EXIT without closing panel")
    func kernelExitWatchRemovesIconImmediately() async throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LayoutStore(storageURL: url)
        let engine = MenuBarEngine(store: store)
        defer { engine.restoreAllOnTerminate() }

        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["10"]
        try child.run()
        defer { if child.isRunning { child.terminate() } }

        let pid = child.processIdentifier
        let item = MenuBarItem(
            key: ItemKey(bundleID: "com.example.TempQuitApp", instanceIndex: 0),
            pid: pid,
            appName: "TempQuitApp",
            axTitle: "",
            axDescription: "",
            frame: .zero,
            actions: ["AXPress"],
            isSystemItem: false,
            isOutsideApplications: false,
            appPath: nil,
            isInHiddenZone: true
        )
        engine.setItemsForTesting([item])

        var updatedCounts: [Int] = []
        engine.onItemsUpdated = { current in
            updatedCounts.append(current.count)
        }

        engine.setPanelVisibleForExitWatch(true)
        child.terminate()
        child.waitUntilExit()

        for _ in 0..<30 {
            if !engine.items.contains(where: { $0.pid == pid }) { break }
            try? await Task.sleep(for: .milliseconds(25))
        }

        #expect(!engine.items.contains(where: { $0.pid == pid }))
        #expect(updatedCounts.contains(0))
        engine.setPanelVisibleForExitWatch(false)
    }

    @Test("Bilingual localization switches live between Chinese and English and persists AppLanguage")
    func bilingualLocalizationLiveSwitchAndPersistence() throws {
        let (dir, url) = try makeTempStorage()
        defer {
            L10n.setLanguage(.system)
            try? FileManager.default.removeItem(at: dir)
        }

        let store = LayoutStore(storageURL: url)
        #expect(store.settings.appLanguage == .system)

        // Switch live to English
        var s = store.settings
        s.appLanguage = .en
        store.settings = s
        #expect(L10n.currentLanguage == .en)
        #expect(L10n.isChinese == false)
        #expect(GlassThemeStyle.allCases.map(\.displayName) == ["Follow System", "Clear Glass", "Soft Matte"])
        #expect(GridColumnLayoutMode.allCases.map(\.displayName) == ["3 Cols", "4 Cols", "5 Cols", "1 Row", "Custom"])
        #expect(LogoColorMode.monochrome.displayName == "Monochrome")
        #expect(NicheLogoOption.builtIn.first?.displayName == "Peek")
        #expect(L10n.displayGroupName("壁龛收纳") == "Alcove")
        #expect(L10n.displayGroupName("常驻后台") == "Background")
        #expect(L10n.displayGroupName("Custom Group") == "Custom Group")

        let ime = MenuBarItem(
            key: ItemKey(bundleID: MenuBarItem.inputMethodBundleID, instanceIndex: 0),
            pid: 999,
            appName: "TextInputMenuAgent",
            axTitle: "",
            axDescription: "",
            frame: .zero,
            actions: ["AXPress"],
            isSystemItem: true,
            isOutsideApplications: false,
            appPath: nil,
            isInHiddenZone: true
        )
        #expect(ime.displayLabel == "Input Method")

        // Reload from disk preserves `.en`
        let reloaded = LayoutStore(storageURL: url)
        #expect(reloaded.settings.appLanguage == .en)
        #expect(L10n.currentLanguage == .en)

        // Switch live to Simplified Chinese
        var zh = reloaded.settings
        zh.appLanguage = .zhHans
        reloaded.settings = zh
        #expect(L10n.isChinese == true)
        #expect(GlassThemeStyle.allCases.map(\.displayName) == ["跟随系统", "清透玻璃", "柔雾微透"])
        #expect(L10n.displayGroupName("Alcove") == "壁龛收纳")
        #expect(ime.displayLabel == "输入法")
    }
}
