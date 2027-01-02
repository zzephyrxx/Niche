import AppKit
import CoreGraphics
import Foundation
import NicheCore
@testable import NicheMenuBarEngine
@testable import NicheUI
import Testing

@Suite("LayoutStore Atomic Persistence & Grouping", .serialized)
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
        s.hoverOpenDelayMs = 250
        s.triggerIconStyle = .drawer
        store1.settings = s

        let store2 = LayoutStore(storageURL: url)
        #expect(store2.groups.count == 3)
        #expect(store2.groups.last?.name == "开发工具")
        #expect(store2.groups.last?.itemKeys == ["org.p0deje.Maccy#0", "com.depthpicture.PixPin#0"])
        #expect(store2.settings.showAppNames == true)
        #expect(store2.settings.gridColumns == 3)
        #expect(store2.settings.hoverOpenDelayMs == 250)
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
        // Border & shadow are mutually exclusive; default keeps soft shadow on and border off.
        #expect(decoded.panelBorderEnabled == false)
        #expect(decoded.panelShadowEnabled == true)
        #expect(decoded.compactSettingsUI == false)

        // Custom colored/gradient logo + singleRow / custom grid + mutually exclusive border/shadow round-trip cleanly
        var custom = NicheSettings()
        custom.logoID = "Niche-Grid"
        custom.logoColorMode = .gradient
        custom.logoPrimaryHex = "#F97316"
        custom.logoSecondaryHex = "#EC4899"
        custom.gridColumnMode = .custom
        custom.gridColumns = 7
        custom.panelBorderEnabled = true
        custom.panelShadowEnabled = false
        custom.compactSettingsUI = true
        let encoded = try JSONEncoder().encode(custom)
        let roundTripped = try JSONDecoder().decode(NicheSettings.self, from: encoded)
        #expect(roundTripped == custom)

        // Legacy JSON having both border and shadow enabled normalizes cleanly to shadow-only
        let bothOn = try JSONDecoder().decode(NicheSettings.self, from: #"{"panelBorderEnabled":true,"panelShadowEnabled":true}"#.data(using: .utf8)!)
        #expect(bothOn.panelShadowEnabled == true)
        #expect(bothOn.panelBorderEnabled == false)
        defer { L10n.setLanguage(.system) }
        L10n.setLanguage(.zhHans)

        #expect(NicheLogoOption.builtIn.count == 9)
        #expect(LogoColorMode.monochrome.displayName == "单色")
        #expect(GlassThemeStyle.allCases.map(\.displayName) == ["跟随系统", "纸感", "玻璃", "纯色"])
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
        #expect(GlassThemeStyle.allCases.map(\.displayName) == ["System", "Paper", "Glass", "Solid"])
        #expect(GridColumnLayoutMode.allCases.map(\.displayName) == ["3 Cols", "4 Cols", "5 Cols", "1 Row", "Custom"])
        #expect(LogoColorMode.monochrome.displayName == "Monochrome")
        #expect(NicheLogoOption.builtIn.first?.displayName == "Peek")
        #expect(L10n.displayGroupName("Niche收纳") == "Niche")
        #expect(L10n.displayGroupName("壁龛收纳") == "Niche")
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
        #expect(GlassThemeStyle.allCases.map(\.displayName) == ["跟随系统", "纸感", "玻璃", "纯色"])
        #expect(L10n.displayGroupName("Niche") == "Niche收纳")
        #expect(L10n.displayGroupName("壁龛收纳") == "Niche收纳")
        #expect(L10n.displayGroupName("Alcove") == "Niche收纳")
        #expect(ime.displayLabel == "输入法")
    }

    @Test("Visible main-bar drawer reuses live cached AXMenu handles and escalates failed AXCancel promptly")
    func visibleDrawerMenuReuseAndFastDismissPolicy() {
        #expect(MenuMirrorService.canReusePreviousMenu(for: .hidden) == true)
        #expect(MenuMirrorService.canReusePreviousMenu(for: .visible) == true)
        #expect(MenuMirrorService.canReusePreviousMenu(for: .revealed) == false)

        #expect(MenuMirrorService.dismissGraceMilliseconds(for: .success) <= 60)
        #expect(MenuMirrorService.dismissGraceMilliseconds(for: .cannotComplete) <= 15)
        #expect(MenuMirrorService.dismissGraceMilliseconds(for: .actionUnsupported) <= 15)
    }

    @Test("Hover auto-close respects pinned click mode and pauses when holding Cmd in menu bar")
    func hoverVsPinnedAndCmdDragAutoCloseRules() {
        // Hover-open mode closes when outside safe zone, not dragging, and not holding Cmd in menu bar
        #expect(TriggerController.shouldScheduleHoverAutoClose(
            isAutoCloseAllowed: true,
            isInsideSafeZone: false,
            isDragSuspended: false,
            isCommandInMenuBar: false
        ) == true)

        // Pinned (click-open) mode NEVER auto-closes on mouse exit
        #expect(TriggerController.shouldScheduleHoverAutoClose(
            isAutoCloseAllowed: false,
            isInsideSafeZone: false,
            isDragSuspended: false,
            isCommandInMenuBar: false
        ) == false)

        // Holding Cmd in the top menu bar suspends hover auto-close so Cmd+Drag into Niche succeeds
        #expect(TriggerController.shouldScheduleHoverAutoClose(
            isAutoCloseAllowed: true,
            isInsideSafeZone: false,
            isDragSuspended: false,
            isCommandInMenuBar: true
        ) == false)

        // Active internal or top-bar drag suspends hover auto-close
        #expect(TriggerController.shouldScheduleHoverAutoClose(
            isAutoCloseAllowed: true,
            isInsideSafeZone: false,
            isDragSuspended: true,
            isCommandInMenuBar: false
        ) == false)
    }

    @Test("Live drag-reorder layout maps every Grid & List forward/backward move bijectively without no-ops")
    func liveDragReorderSlotGeometryAndCommit() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LayoutStore(storageURL: url)
        let g0 = store.groups[0].id
        let g1 = store.groups[1].id

        // Preserve offline apps interleaved with live apps: [offline0, A, B, offline1, C]
        store.tuckItem(key: "offline0#0", intoGroupID: g0)
        store.tuckItem(key: "a#0", intoGroupID: g0)
        store.tuckItem(key: "b#0", intoGroupID: g0)
        store.tuckItem(key: "offline1#0", intoGroupID: g0)
        store.tuckItem(key: "c#0", intoGroupID: g0)

        // Grid 5-col layout
        let grid = DragReorderLayout(cols: 5, contentWidth: 254, startY: 19, offsetX: 4, tileH: 36, gap: 6, isListMode: false)
        // Dragging A (slot 0) right onto slot 1 (B's original slot):
        let slot1Center = CGPoint(x: grid.slotFrame(at: 1).midX, y: grid.slotFrame(at: 1).midY)
        let targetSlot = grid.targetSlotIndex(at: slot1Center, itemCountExcludingDragged: 2)
        #expect(targetSlot == 1)
        let otherLive = ["b#0", "c#0"]
        let anchorForForwardBy1 = DragReorderLayout.insertionAnchorKey(forTargetSlot: targetSlot, otherLiveKeys: otherLive)
        #expect(anchorForForwardBy1 == "c#0")

        store.moveItem(key: "a#0", toGroupID: g0, before: anchorForForwardBy1)
        // Live order is now [B, A, C], and offline0/offline1 are untouched!
        let liveAfterForward1 = store.groups[0].itemKeys.filter { !$0.hasPrefix("offline") }
        #expect(liveAfterForward1 == ["b#0", "a#0", "c#0"])
        #expect(store.groups[0].itemKeys.contains("offline0#0"))
        #expect(store.groups[0].itemKeys.contains("offline1#0"))

        // List layout: dragging slot 0 (B) down onto slot 1 (A) -> [A, B, C]
        let list = DragReorderLayout(cols: 4, contentWidth: 240, startY: 19, offsetX: 4, tileH: 36, gap: 6, isListMode: true)
        let listRow1 = CGPoint(x: 80, y: list.slotFrame(at: 1).midY)
        let listTarget = list.targetSlotIndex(at: listRow1, itemCountExcludingDragged: 2)
        #expect(listTarget == 1)
        let listAnchor = DragReorderLayout.insertionAnchorKey(forTargetSlot: listTarget, otherLiveKeys: ["a#0", "c#0"])
        #expect(listAnchor == "c#0")
        store.moveItem(key: "b#0", toGroupID: g0, before: listAnchor)
        #expect(store.groups[0].itemKeys.filter { !$0.hasPrefix("offline") } == ["a#0", "b#0", "c#0"])

        // Dragging slot 0 (A) to very last slot (slot 2) -> [B, C, A]
        let slot2Center = CGPoint(x: grid.slotFrame(at: 2).midX, y: grid.slotFrame(at: 2).midY)
        let endTarget = grid.targetSlotIndex(at: slot2Center, itemCountExcludingDragged: 2)
        #expect(endTarget == 2)
        let endAnchor = DragReorderLayout.insertionAnchorKey(forTargetSlot: endTarget, otherLiveKeys: ["b#0", "c#0"])
        #expect(endAnchor == nil)
        store.moveItem(key: "a#0", toGroupID: g0, before: endAnchor)
        #expect(store.groups[0].itemKeys.filter { !$0.hasPrefix("offline") } == ["b#0", "c#0", "a#0"])

        // Dragging a newly tucked item from Main Menu Bar directly into slot 0 of group 1 (before existing item)
        store.tuckItem(key: "x#0", intoGroupID: g1)
        store.tuckItem(key: "y#0", intoGroupID: g1, before: "x#0")
        #expect(store.groups[1].itemKeys == ["y#0", "x#0"])

        // Cross-group move clears stale parent/helper alias keys
        store.tuckItem(key: "com.google.GeminiMacOS#0", intoGroupID: g0)
        store.moveItem(
            key: "com.google.GeminiMacOS.launcher#0",
            toGroupID: g1,
            before: "x#0",
            removingAliases: ["com.google.GeminiMacOS#0"]
        )
        #expect(!store.groups[0].itemKeys.contains("com.google.GeminiMacOS#0"))
        #expect(store.groups[1].itemKeys == ["y#0", "com.google.GeminiMacOS.launcher#0", "x#0"])
    }

    @Test("IconSpacingStyle bilingual names, metrics, and backward-compatible persistence")
    func iconSpacingStyleMetricsAndPersistence() throws {
        defer { L10n.setLanguage(.system) }

        // Legacy JSON without iconSpacing defaults to `.standard`
        let legacy = #"{ "gridColumns": 4 }"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(NicheSettings.self, from: legacy)
        #expect(decoded.iconSpacing == .standard)

        // Strictly monotonic density: tight < compact < standard
        #expect(IconSpacingStyle.tight.tileWidth < IconSpacingStyle.compact.tileWidth)
        #expect(IconSpacingStyle.compact.tileWidth < IconSpacingStyle.standard.tileWidth)
        #expect(IconSpacingStyle.tight.gridGap < IconSpacingStyle.compact.gridGap)
        #expect(IconSpacingStyle.compact.gridGap < IconSpacingStyle.standard.gridGap)

        L10n.setLanguage(.zhHans)
        #expect(IconSpacingStyle.allCases.map(\.displayName) == ["紧贴", "紧凑", "标准"])
        L10n.setLanguage(.en)
        #expect(IconSpacingStyle.allCases.map(\.displayName) == ["Tight", "Compact", "Standard"])

        var s = NicheSettings()
        s.iconSpacing = .tight
        let roundTripped = try JSONDecoder().decode(NicheSettings.self, from: try JSONEncoder().encode(s))
        #expect(roundTripped.iconSpacing == .tight)
    }

    @Test("Main bar reorder target X and AlcovePanel resting level below status-level popovers")
    func mainBarReorderMathAndPopoverWindowLevels() throws {
        func makeVisible(_ bid: String, x: CGFloat, w: CGFloat = 36) -> MenuBarItem {
            MenuBarItem(
                key: ItemKey(bundleID: bid, instanceIndex: 0),
                pid: 100,
                appName: bid,
                axTitle: "",
                axDescription: "",
                frame: CGRect(x: x, y: 3, width: w, height: 24),
                actions: ["AXPress"],
                isSystemItem: false,
                isOutsideApplications: false,
                appPath: nil,
                isInHiddenZone: false
            )
        }

        let items = [
            makeVisible("a", x: 1700), // [1700..1736], mid 1718
            makeVisible("b", x: 1740), // [1740..1776], mid 1758
            makeVisible("c", x: 1780), // [1780..1816], mid 1798
            makeVisible("d", x: 1820)  // [1820..1856], mid 1838
        ]

        // Move slot 0 (a) right to slot 2 (between c and d)
        let rightX = try #require(MenuBarEngine.computeMainBarReorderTargetX(sourceSlot: 0, targetSlot: 2, visibleItems: items))
        #expect(rightX > items[2].frame.midX && rightX < items[3].frame.midX)

        // Move slot 3 (d) left to slot 0 (left of a)
        let leftMostX = try #require(MenuBarEngine.computeMainBarReorderTargetX(sourceSlot: 3, targetSlot: 0, visibleItems: items))
        #expect(leftMostX < items[0].frame.minX)

        // Move slot 2 (c) left to slot 1 (between a and b)
        let midLeftX = try #require(MenuBarEngine.computeMainBarReorderTargetX(sourceSlot: 2, targetSlot: 1, visibleItems: items))
        #expect(midLeftX > items[0].frame.midX && midLeftX < items[1].frame.midX)

        // Off-screen item (frame.width == 0) safely returns nil
        let offscreen = makeVisible("off", x: 0, w: 0)
        #expect(MenuBarEngine.computeMainBarReorderTargetX(sourceSlot: 0, targetSlot: 1, visibleItems: [offscreen, items[0]]) == nil)

        // Inserting a newly released tucked icon into specific slots inside "Shown in Menu Bar"
        let insertFirst = try #require(MenuBarEngine.computeMainBarInsertTargetX(targetSlot: 0, existingVisibleItems: items))
        #expect(insertFirst < items[0].frame.minX)
        let insertBetween = try #require(MenuBarEngine.computeMainBarInsertTargetX(targetSlot: 2, existingVisibleItems: items))
        #expect(insertBetween > items[1].frame.maxX && insertBetween < items[2].frame.minX)
        let insertEnd = try #require(MenuBarEngine.computeMainBarInsertTargetX(targetSlot: 4, existingVisibleItems: items))
        #expect(insertEnd > items[3].frame.maxX)

        // AlcovePanel resting level sits strictly above floating/dock windows and strictly below status-bar (25) popovers
        let resting = AlcovePanel.restingWindowLevel.rawValue
        #expect(resting > Int(CGWindowLevelForKey(.floatingWindow)))
        #expect(resting < Int(CGWindowLevelForKey(.statusWindow)))

        // Cross-PID / layer-0 panel detection catches newly appeared normal-level popovers
        let before: [MenuMirrorService.OwnedSurface] = [
            .init(surface: .init(id: 1, bounds: CGRect(x: 100, y: 100, width: 800, height: 600), layer: 0), ownerPID: 500)
        ]
        let after = before + [
            .init(surface: .init(id: 2, bounds: CGRect(x: 1600, y: 120, width: 320, height: 420), layer: 0), ownerPID: 501)
        ]
        let detected = try #require(MenuMirrorService.newOwnedPanel(before: before, current: after, barBottom: 30))
        #expect(detected.surface.id == 2)
        #expect(detected.ownerPID == 501)
        #expect(detected.surface.layer == 0)
    }

    @Test("ControlCenter self-protection shield strips Niche adhocBinary from foreign IDEs and repairs target locations")
    func controlCenterSelfProtectionAndAdhocRepair() throws {
        let nicheExec = "file:///Users/test/Niche/build/Niche.app/Contents/MacOS/Niche"
        let staleSemiDone = "file:///private/tmp/debug/SemiDone"
        let liveSemiDone = "file:///Applications/SemiDone.app/Contents/MacOS/SemiDone"

        // Reproduces exact macOS 27 live bug:
        // 1) Antigravity's menuItemLocations was poisoned with Niche's adhocBinary (missing its own bundle!)
        // 2) ChatGPT (com.openai.codex) only had a debug SemiDone adhocBinary (missing its own bundle!)
        // 3) SemiDone only had stale build path instead of /Applications/SemiDone.app!
        let entries: [Any] = [
            ["bundle": ["_0": "dev.niche.app"]],
            [
                "isAllowed": false, // Even if corrupted to false, shield must force back to true!
                "location": ["bundle": ["_0": "dev.niche.app"]],
                "menuItemLocations": [["bundle": ["_0": "dev.niche.app"]]]
            ],
            ["bundle": ["_0": "com.google.antigravity"]],
            [
                "isAllowed": true,
                "location": ["bundle": ["_0": "com.google.antigravity"]],
                "menuItemLocations": [["adhocBinary": ["_0": ["relative": nicheExec]]]]
            ],
            ["bundle": ["_0": "com.openai.codex"]],
            [
                "isAllowed": true,
                "location": ["bundle": ["_0": "com.openai.codex"]],
                "menuItemLocations": [["adhocBinary": ["_0": ["relative": staleSemiDone]]]]
            ],
            ["bundle": ["_0": "com.semidone.desktop"]],
            [
                "isAllowed": true,
                "location": ["bundle": ["_0": "com.semidone.desktop"]],
                "menuItemLocations": [["adhocBinary": ["_0": ["relative": staleSemiDone]]]]
            ]
        ]
        let inner = try PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
        let root = try PropertyListSerialization.data(fromPropertyList: ["trackedApplications": inner], format: .binary, options: 0)

        // Hiding Antigravity MUST NOT hide Niche; it strips Niche's adhocBinary, adds Antigravity's bundle,
        // and restores dev.niche.app to isAllowed = true with its own adhocBinary!
        let afterAnti = try ControlCenterPlistCodec.updatingRootPlistData(
            root,
            bundleID: "com.google.antigravity",
            isAllowed: false,
            protectSelfBundleID: "dev.niche.app",
            protectSelfExecutableURLs: [nicheExec]
        )
        let recs1 = ControlCenterPlistCodec.trackedRecords(inPlistData: afterAnti)
        let nicheRec = try #require(recs1.first(where: { $0.primaryBundleID == "dev.niche.app" }))
        #expect(nicheRec.isAllowed == true)
        #expect(nicheRec.menuItemBundleIDs.contains("dev.niche.app"))
        #expect(nicheRec.adhocBinaryPaths.contains("/Users/test/Niche/build/Niche.app/Contents/MacOS/Niche"))

        let antiRec = try #require(recs1.first(where: { $0.primaryBundleID == "com.google.antigravity" }))
        #expect(antiRec.isAllowed == false)
        #expect(antiRec.menuItemBundleIDs.contains("com.google.antigravity"))
        #expect(!antiRec.adhocBinaryPaths.contains("/Users/test/Niche/build/Niche.app/Contents/MacOS/Niche"))

        // Hiding ChatGPT adds its own bundle ID so MenuBarAgent hides ChatGPT
        let afterCodex = try ControlCenterPlistCodec.updatingRootPlistData(
            afterAnti,
            bundleID: "com.openai.codex",
            isAllowed: false,
            protectSelfBundleID: "dev.niche.app",
            protectSelfExecutableURLs: [nicheExec]
        )
        let codexRec = try #require(ControlCenterPlistCodec.trackedRecords(inPlistData: afterCodex).first(where: { $0.primaryBundleID == "com.openai.codex" }))
        #expect(codexRec.isAllowed == false)
        #expect(codexRec.menuItemBundleIDs.contains("com.openai.codex"))

        // Hiding ad-hoc SemiDone appends its live /Applications executable URL
        let afterSemi = try ControlCenterPlistCodec.updatingRootPlistData(
            afterCodex,
            bundleID: "com.semidone.desktop",
            isAllowed: false,
            targetExecutableURL: liveSemiDone,
            protectSelfBundleID: "dev.niche.app",
            protectSelfExecutableURLs: [nicheExec]
        )
        let semiRec = try #require(ControlCenterPlistCodec.trackedRecords(inPlistData: afterSemi).first(where: { $0.primaryBundleID == "com.semidone.desktop" }))
        #expect(semiRec.isAllowed == false)
        #expect(semiRec.adhocBinaryPaths.contains("/Applications/SemiDone.app/Contents/MacOS/SemiDone"))

        // Startup self-heal returns nil when already clean, and non-nil when poisoned
        let cleanInner = try #require((try PropertyListSerialization.propertyList(from: afterSemi, options: [], format: nil) as? [String: Any])?["trackedApplications"])
        #expect(try ControlCenterPlistCodec.sanitizedSelfProtectionData(
            existingValue: cleanInner,
            selfBundleID: "dev.niche.app",
            selfExecutableURLs: [nicheExec]
        ) == nil)
        #expect(try ControlCenterPlistCodec.sanitizedSelfProtectionData(
            existingValue: inner,
            selfBundleID: "dev.niche.app",
            selfExecutableURLs: [nicheExec]
        ) != nil)
    }

    @Test("SwitchLedger persists write-ahead entries across reloads and restores selectively")
    func switchLedgerPersistence() throws {
        let (dir, _) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        let ledgerURL = dir.appendingPathComponent("switch_ledger.json")

        let ledger1 = SwitchLedger(storageURL: ledgerURL)
        ledger1.recordWillHide(bundleID: "com.tencent.xinWeChat", appPath: "/Applications/WeChat.app")
        ledger1.recordWillHide(bundleID: "com.openai.codex", appPath: "/Applications/ChatGPT.app")
        #expect(ledger1.managedBundleIDs == ["com.tencent.xinWeChat", "com.openai.codex"])

        let ledger2 = SwitchLedger(storageURL: ledgerURL)
        #expect(ledger2.contains("com.tencent.xinWeChat"))
        #expect(ledger2.contains("com.openai.codex"))

        ledger2.recordDidShow(bundleID: "com.openai.codex")
        let ledger3 = SwitchLedger(storageURL: ledgerURL)
        #expect(ledger3.managedBundleIDs == ["com.tencent.xinWeChat"])

        ledger3.clearAll()
        let ledger4 = SwitchLedger(storageURL: ledgerURL)
        #expect(ledger4.entries.isEmpty)
    }

    @Test("LearnedOpenMethods requires 2 escalations, blacklists AX crashes, and expires on version upgrade")
    func learnedOpenMethodsLifecycle() throws {
        let (dir, _) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        let storeURL = dir.appendingPathComponent("learned_open_methods.json")

        let learned = LearnedOpenMethods(storageURL: storeURL)
        // First transient click escalation must NOT permanently switch app to synthetic clicks
        learned.recordClickEscalation(bundleID: "com.example.App", appVersion: "1.0#10", rightClick: false)
        #expect(!learned.prefersSyntheticMouseClick(bundleID: "com.example.App", appVersion: "1.0#10", rightClick: false))

        // Second consecutive escalation promotes to revealAndClick
        learned.recordClickEscalation(bundleID: "com.example.App", appVersion: "1.0#10", rightClick: false)
        #expect(learned.prefersSyntheticMouseClick(bundleID: "com.example.App", appVersion: "1.0#10", rightClick: false))
        #expect(learned.prefersRevealFirst(bundleID: "com.example.App", appVersion: "1.0#10", rightClick: false))

        // Persists across reloads for same version, auto-invalidates on app upgrade
        let reloaded = LearnedOpenMethods(storageURL: storeURL)
        #expect(reloaded.prefersSyntheticMouseClick(bundleID: "com.example.App", appVersion: "1.0#10", rightClick: false))
        #expect(!reloaded.prefersSyntheticMouseClick(bundleID: "com.example.App", appVersion: "2.0#20", rightClick: false))

        // Crash right after AXPress immediately blacklists AXPress
        reloaded.recordCrashAfterAXPress(bundleID: "com.fragile.App", appVersion: "3.1", rightClick: false)
        #expect(reloaded.prefersSyntheticMouseClick(bundleID: "com.fragile.App", appVersion: "3.1", rightClick: false))

        // Successful AX resets escalation counter cleanly
        reloaded.recordAXSuccess(bundleID: "com.native.App", appVersion: "1.0", rightClick: false, method: .axInPlace)
        reloaded.recordClickEscalation(bundleID: "com.native.App", appVersion: "1.0", rightClick: false)
        reloaded.recordAXSuccess(bundleID: "com.native.App", appVersion: "1.0", rightClick: false, method: .axMirror)
        #expect(reloaded.record(for: "com.native.App", appVersion: "1.0", rightClick: false)?.consecutiveClickEscalations == 0)
    }

    @Test("MenuBarGeometry validates multi-display menu bars and rejects macOS 27 parked coordinates")
    func multiDisplayMenuBarGeometry() {
        // Primary 2560x1440 at (0,0), External 1920x1080 positioned to the LEFT and slightly HIGHER
        let primaryMaxY: CGFloat = 1440
        let bands = MenuBarGeometry.menuBarBands(
            screens: [
                (CGRect(x: 0, y: 0, width: 2560, height: 1440), CGRect(x: 0, y: 78, width: 2560, height: 1331)),
                (CGRect(x: -1920, y: 500, width: 1920, height: 1080), CGRect(x: -1920, y: 500, width: 1920, height: 1048))
            ],
            primaryMaxY: primaryMaxY
        )
        // Primary top bar is AX y=0..38; Left higher display top bar is AX y = 1440 - 1580 = -140..-102
        #expect(MenuBarGeometry.isValidMenuBarFrame(CGRect(x: 2231, y: 3, width: 24, height: 24), in: bands))
        #expect(MenuBarGeometry.isValidMenuBarFrame(CGRect(x: -200, y: -135, width: 24, height: 24), in: bands))

        // Rejects macOS 27 off-screen parked Niche coordinates (7, 1443) and mid-screen dialogs
        #expect(!MenuBarGeometry.isValidMenuBarFrame(CGRect(x: 7, y: 1443, width: 24, height: 24), in: bands))
        #expect(!MenuBarGeometry.isValidMenuBarFrame(CGRect(x: 500, y: 400, width: 24, height: 24), in: bands))

        // Single-display rejects origin.x == -1 sentinel
        let singleBand = MenuBarGeometry.menuBarBands(
            screens: [(CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 0, y: 40, width: 1512, height: 905))],
            primaryMaxY: 982
        )
        #expect(!MenuBarGeometry.isValidMenuBarFrame(CGRect(x: -1, y: 3, width: 24, height: 24), in: singleBand))
        #expect(MenuBarGeometry.appKitToAX(CGRect(x: -200, y: 1550, width: 24, height: 30), primaryMaxY: primaryMaxY)
            == CGRect(x: -200, y: -140, width: 24, height: 30))
    }

    @Test("DockBadgeMonitor normalization, NewAppPolicy settings, and external System Settings restore")
    func dockBadgeNormalizationAndNewAppPolicy() throws {
        #expect(DockBadgeMonitor.normalizeBadgeText(nil) == nil)
        #expect(DockBadgeMonitor.normalizeBadgeText("") == nil)
        #expect(DockBadgeMonitor.normalizeBadgeText("   ") == nil)
        #expect(DockBadgeMonitor.normalizeBadgeText("0") == nil)
        #expect(DockBadgeMonitor.normalizeBadgeText("3") == "3")
        #expect(DockBadgeMonitor.normalizeBadgeText("99") == "99")
        #expect(DockBadgeMonitor.normalizeBadgeText("142") == "99+")
        #expect(DockBadgeMonitor.normalizeBadgeText(" • ") == "•")

        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LayoutStore(storageURL: url)
        #expect(store.settings.showDockBadges == true)
        #expect(store.settings.showTriggerBadgeDot == true)
        #expect(store.settings.newAppPolicy == .keepInMenuBar)

        // Baseline discovery & new-app diffing
        let first = store.recordDiscoveredBundles(["com.a", "com.b"])
        #expect(first == ["com.a", "com.b"])
        let second = store.recordDiscoveredBundles(["com.a", "com.b", "com.c"])
        #expect(second == ["com.c"])

        // Respecting external System Settings override releases tucked family cleanly
        store.tuckItem(key: "com.tencent.xinWeChat#0")
        #expect(store.allTuckedKeys.contains("com.tencent.xinWeChat#0"))
        store.releaseBundlesExternallyRestored(["com.tencent.xinWeChat"])
        #expect(!store.allTuckedKeys.contains("com.tencent.xinWeChat#0"))
        #expect(store.document.pinnedMainBarKeys.contains("com.tencent.xinWeChat#0"))

        var s = store.settings
        s.newAppPolicy = .autoTuckToDefaultGroup
        s.showDockBadges = false
        s.cmdDragAutoOpenEnabled = false
        store.settings = s
        let reloaded = LayoutStore(storageURL: url)
        #expect(reloaded.settings.newAppPolicy == .autoTuckToDefaultGroup)
        #expect(reloaded.settings.showDockBadges == false)
        #expect(reloaded.settings.cmdDragAutoOpenEnabled == false)
        #expect(reloaded.knownDiscoveredBundles == ["com.a", "com.b", "com.c"])

        // Legacy JSON without cmdDragAutoOpenEnabled defaults cleanly to `true`
        let legacyDecoded = try JSONDecoder().decode(NicheSettings.self, from: #"{ "gridColumns": 4 }"#.data(using: .utf8)!)
        #expect(legacyDecoded.cmdDragAutoOpenEnabled == true)
    }

    @Test("AlcovePanel yields strictly below popup window levels and InputSourceBridge protects two-tone ABC icons")
    func strictPopupYieldAndTwoToneInputMaskDetection() throws {
        // CC Switch opens at layer=5 -> Niche must drop strictly to layer=4 (NOT equal 5!)
        #expect(AlcovePanel.yieldedWindowLevel(forPopupLayer: 5) == 4)
        #expect(AlcovePanel.yieldedWindowLevel(forPopupLayer: 3) == 2)
        #expect(AlcovePanel.yieldedWindowLevel(forPopupLayer: 0) == -1)

        // Helper drawing a 16x16 RGBA CGImage
        func makeBitmap(draw: (CGContext) -> Void) throws -> CGImage {
            let cs = CGColorSpaceCreateDeviceRGB()
            let ctx = try #require(CGContext(
                data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 16 * 4,
                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            draw(ctx)
            return try #require(ctx.makeImage())
        }

        // Single-ink dark alpha mask (like Apple's `pinyin.tiff`) -> true
        let singleInk = try makeBitmap { ctx in
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            ctx.fill(CGRect(x: 2, y: 2, width: 12, height: 12))
            ctx.clear(CGRect(x: 5, y: 5, width: 6, height: 6))
        }
        #expect(InputSourceBridge.isSingleInkAlphaMask(singleInk) == true)

        // Two-tone white-on-black grayscale IconRef (like Apple's `ABC`) -> false (must NOT crush into black block!)
        let twoToneABC = try makeBitmap { ctx in
            ctx.setFillColor(CGColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1))
            ctx.fill(CGRect(x: 1, y: 1, width: 14, height: 14))
            ctx.setFillColor(CGColor(red: 0.96, green: 0.96, blue: 0.96, alpha: 1))
            ctx.fill(CGRect(x: 4, y: 4, width: 8, height: 8))
        }
        #expect(InputSourceBridge.isSingleInkAlphaMask(twoToneABC) == false)
    }

    @Test("Popup repositioning targets only compact menus/popovers and never drags full app windows")
    func popupRepositioningIgnoresStandardAppWindows() {
        let screen = CGSize(width: 1728, height: 1080)

        // True popovers, menus, and compact borderless elevated menu-bar panels SHOULD reposition near Niche
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXPopover", subrole: nil,
            frame: CGRect(x: 0, y: 0, width: 360, height: 480),
            layer: 25, hasStandardWindowButtons: false, screenVisibleSize: screen
        ) == true)
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXMenu", subrole: nil,
            frame: CGRect(x: 0, y: 0, width: 220, height: 300),
            layer: 101, hasStandardWindowButtons: false, screenVisibleSize: screen
        ) == true)
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXWindow", subrole: "AXUnknown",
            frame: CGRect(x: 0, y: 0, width: 486, height: 666),
            layer: 25, hasStandardWindowButtons: false, screenVisibleSize: screen
        ) == true)
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXWindow", subrole: "AXFloatingWindow",
            frame: CGRect(x: 0, y: 0, width: 660, height: 740),
            layer: 5, hasStandardWindowButtons: false, screenVisibleSize: screen
        ) == true)
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXWindow", subrole: "AXUnknown",
            frame: CGRect(x: 0, y: 0, width: 320, height: 420),
            layer: 0, hasStandardWindowButtons: false, screenVisibleSize: screen
        ) == true)

        // Regular app windows (AXStandardWindow or traffic-light buttons or large layer=0 windows) must NEVER move!
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXWindow", subrole: "AXStandardWindow",
            frame: CGRect(x: 200, y: 120, width: 960, height: 680),
            layer: 0, hasStandardWindowButtons: true, screenVisibleSize: screen
        ) == false)
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXWindow", subrole: "AXStandardWindow",
            frame: CGRect(x: 200, y: 120, width: 360, height: 420),
            layer: 0, hasStandardWindowButtons: false, screenVisibleSize: screen
        ) == false)
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXWindow", subrole: "AXFloatingWindow",
            frame: CGRect(x: 200, y: 120, width: 480, height: 540),
            layer: 3, hasStandardWindowButtons: true, screenVisibleSize: screen
        ) == false)
        #expect(MenuMirrorService.shouldRepositionPopup(
            role: "AXWindow", subrole: "AXUnknown",
            frame: CGRect(x: 100, y: 80, width: 1200, height: 800),
            layer: 0, hasStandardWindowButtons: false, screenVisibleSize: screen
        ) == false)
    }

    @Test("LayoutStore ignore list persists, cleans tucked aliases, protects Niche self, and decodes legacy JSON")
    func layoutStoreIgnoreListLifecycleAndPersistence() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LayoutStore(storageURL: url)
        store.tuckItem(key: "com.google.GeminiMacOS.launcher#0")
        store.releaseItem(key: "com.example.QuietApp#0")
        #expect(store.allTuckedKeys.contains("com.google.GeminiMacOS.launcher#0"))
        #expect(store.document.pinnedMainBarKeys.contains("com.example.QuietApp#0"))

        // Ignoring parent bundle with helper alias removes tucked helper cleanly and deduplicates alias family
        store.addIgnoredBundle("com.google.GeminiMacOS", aliases: ["com.google.GeminiMacOS.launcher"])
        store.addIgnoredBundle("com.google.GeminiMacOS.launcher", aliases: ["com.google.GeminiMacOS"])
        store.addIgnoredBundle("com.example.QuietApp")
        // Self-protection: Niche itself can never be ignored
        store.addIgnoredBundle("dev.niche.app")

        #expect(store.ignoredBundleIDs == ["com.example.QuietApp", "com.google.GeminiMacOS"])
        #expect(!store.ignoredBundles.contains("dev.niche.app"))
        #expect(!store.allTuckedKeys.contains("com.google.GeminiMacOS.launcher#0"))
        #expect(!store.document.pinnedMainBarKeys.contains("com.example.QuietApp#0"))

        // Reload from disk preserves ignore list
        let reloaded = LayoutStore(storageURL: url)
        #expect(reloaded.ignoredBundleIDs == ["com.example.QuietApp", "com.google.GeminiMacOS"])

        // Unignoring removes both primary and aliases
        reloaded.removeIgnoredBundle("com.google.GeminiMacOS", aliases: ["com.google.GeminiMacOS.launcher"])
        #expect(reloaded.ignoredBundleIDs == ["com.example.QuietApp"])

        // Legacy layout.json without ignoredBundleIDs decodes smoothly as empty list
        let legacyDocJSON = """
        {
          "version": 1,
          "groups": [],
          "pinnedMainBarKeys": [],
          "settings": { "gridColumns": 4 }
        }
        """.data(using: .utf8)!
        let decodedDoc = try JSONDecoder().decode(NicheLayoutDocument.self, from: legacyDocJSON)
        #expect(decodedDoc.ignoredBundleIDs.isEmpty)
    }

    @Test("OCR P1/P2 regressions: ControlCenter self-bundle & adhoc records, SwitchLedger metadata, multi-display geometry, route safety, and scoped yield restore")
    func ocrP1P2Regressions() throws {
        // 1. P1-2: Signed Niche (empty selfExecutableURLs) stripped from foreign IDE's `bundle` location and restored as self
        let foreignWithSelfBundle: [Any] = [
            ["bundle": ["_0": "com.google.antigravity"]],
            [
                "isAllowed": false,
                "location": ["bundle": ["_0": "com.google.antigravity"]],
                "menuItemLocations": [
                    ["bundle": ["_0": "com.google.antigravity"]],
                    ["bundle": ["_0": "dev.niche.app"]]
                ]
            ]
        ]
        let signedSanitized = try #require(try ControlCenterPlistCodec.sanitizedSelfProtectionData(
            existingValue: foreignWithSelfBundle,
            selfBundleID: "dev.niche.app",
            selfExecutableURLs: []
        ))
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "dev.niche.app", inTrackedValue: signedSanitized) == true)
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "com.google.antigravity", inTrackedValue: signedSanitized) == false)

        // 2. P1-2: Ad-hoc Niche keyed directly by `adhocBinary` (primary == nil) is healed as self, NOT stripped as foreign
        let nicheExecURL = "file:///Applications/Niche.app/Contents/MacOS/Niche"
        let adhocSelfEntries: [Any] = [
            ["adhocBinary": ["_0": ["relative": nicheExecURL]]],
            [
                "isAllowed": false,
                "location": ["adhocBinary": ["_0": ["relative": nicheExecURL]]],
                "menuItemLocations": [
                    ["adhocBinary": ["_0": ["relative": nicheExecURL]]]
                ]
            ]
        ]
        let healedAdhocSelf = try #require(try ControlCenterPlistCodec.sanitizedSelfProtectionData(
            existingValue: adhocSelfEntries,
            selfBundleID: "dev.niche.app",
            selfExecutableURLs: [nicheExecURL]
        ))
        let decodedHealed = try #require(try PropertyListSerialization.propertyList(from: healedAdhocSelf, options: [], format: nil) as? [Any])
        let firstVal = try #require(decodedHealed[1] as? [String: Any])
        #expect((firstVal["isAllowed"] as? Bool) == true)

        // 3. P2-9: Third-party standalone `adhocBinary`-keyed record updates in place without creating duplicate conflicting records
        let thirdPartyExec = "file:///Applications/SemiDone.app/Contents/MacOS/SemiDone"
        let thirdPartyAdhoc: [Any] = [
            ["adhocBinary": ["_0": ["relative": thirdPartyExec]]],
            [
                "isAllowed": true,
                "location": ["adhocBinary": ["_0": ["relative": thirdPartyExec]]],
                "menuItemLocations": [
                    ["adhocBinary": ["_0": ["relative": thirdPartyExec]]]
                ]
            ]
        ]
        let updatedThirdParty = try ControlCenterPlistCodec.updatedTrackedApplicationsData(
            existingValue: thirdPartyAdhoc,
            bundleID: "com.example.SemiDone",
            isAllowed: false,
            targetExecutableURL: thirdPartyExec
        )
        let decodedThirdParty = try #require(try PropertyListSerialization.propertyList(from: updatedThirdParty, options: [], format: nil) as? [Any])
        #expect(decodedThirdParty.count == 2)
        #expect(ControlCenterPlistCodec.isAllowed(bundleID: "com.example.SemiDone", inTrackedValue: updatedThirdParty) == false)

        // 4. P2-10: SwitchLedger preserves existing appPath/executableURL when re-called with nil
        let (dir, _) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        let ledger = SwitchLedger(storageURL: dir.appendingPathComponent("ledger.json"))
        #expect(ledger.recordWillHide(bundleID: "com.example.App", appPath: "/Applications/App.app", executableURL: "file:///Applications/App.app/Contents/MacOS/App"))
        let origDate = try #require(ledger.entries.first?.hiddenAt)
        #expect(ledger.recordWillHide(bundleID: "com.example.App"))
        let afterEntry = try #require(ledger.entries.first)
        #expect(afterEntry.appPath == "/Applications/App.app")
        #expect(afterEntry.executableURL == "file:///Applications/App.app/Contents/MacOS/App")
        #expect(afterEntry.hiddenAt == origDate)

        // 5. P1-8 & P2-16 & P2-7: Multi-display `-1` sentinel rejection, auto-hidden menu bar hit test, and left-monitor slot-0 X
        let primaryMaxY: CGFloat = 1440
        let dualScreens: [(frame: CGRect, visibleFrame: CGRect)] = [
            (CGRect(x: 0, y: 0, width: 2560, height: 1440), CGRect(x: 0, y: 0, width: 2560, height: 1440)), // auto-hidden menu bar!
            (CGRect(x: -1920, y: 500, width: 1920, height: 1080), CGRect(x: -1920, y: 500, width: 1920, height: 1042))
        ]
        let dualBands = MenuBarGeometry.menuBarBands(screens: dualScreens, primaryMaxY: primaryMaxY)
        // Parked `-1` sentinel MUST be rejected even when a left monitor exists!
        #expect(!MenuBarGeometry.isValidMenuBarFrame(CGRect(x: -1, y: 3, width: 24, height: 24), in: dualBands))
        // Auto-hidden menu bar (visibleFrame.maxY == frame.maxY) accepts clicks across the full 38pt top strip
        #expect(MenuBarGeometry.isInAppKitMenuBarBand(point: CGPoint(x: 1200, y: 1412), screens: dualScreens, extraBottomMargin: 6))
        // Inclusive top-edge pixel on left secondary monitor matches left monitor (maxY == 1580)
        #expect(MenuBarGeometry.isInAppKitMenuBarBand(point: CGPoint(x: -500, y: 1580), screens: dualScreens, extraBottomMargin: 0))
        // Left-monitor slot-0 target X stays negative on left monitor instead of clamping to +80
        let leftItemA = MenuBarItem(key: ItemKey(bundleID: "a"), pid: 1, appName: "A", axTitle: "", axDescription: "",
                                    frame: CGRect(x: -260, y: -135, width: 24, height: 24), actions: [],
                                    isSystemItem: false, isOutsideApplications: false, appPath: nil, isInHiddenZone: false)
        let leftItemB = MenuBarItem(key: ItemKey(bundleID: "b"), pid: 2, appName: "B", axTitle: "", axDescription: "",
                                    frame: CGRect(x: -220, y: -135, width: 24, height: 24), actions: [],
                                    isSystemItem: false, isOutsideApplications: false, appPath: nil, isInHiddenZone: false)
        let leftInsertX = try #require(MenuBarEngine.computeMainBarInsertTargetX(targetSlot: 0, existingVisibleItems: [leftItemA, leftItemB], bands: dualBands))
        let leftReorderX = try #require(MenuBarEngine.computeMainBarReorderTargetX(sourceSlot: 1, targetSlot: 0, visibleItems: [leftItemA, leftItemB], bands: dualBands))
        #expect(leftInsertX < 0 && leftInsertX < leftItemA.frame.minX)
        #expect(leftReorderX < 0 && leftReorderX < leftItemA.frame.minX)

        // 6. P1-7: Blacklisted / preferMouseClick / modified clicks NEVER fall back to AXPress when canClick == false
        #expect(StatusItemClick.route(rightClick: false, canClick: false, actions: ["AXPress"], preferMouseClick: true) == .unavailable)
        #expect(StatusItemClick.route(rightClick: false, canClick: false, actions: ["AXPress"], hasClickModifiers: true) == .unavailable)
        #expect(StatusItemClick.route(rightClick: true, canClick: false, actions: ["AXShowMenu"], preferMouseClick: true) == .unavailable)
        #expect(StatusItemClick.route(rightClick: false, canClick: true, actions: ["AXPress"], preferMouseClick: true) == .mouse)

        // 7. P2-18 & P2-19: AlcovePanel scoped yield restore ignores stale popup close IDs and tracks effective visibility
        _ = NSApplication.shared
        let vc = NSViewController()
        vc.view = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 140))
        let panel = AlcovePanel(contentViewController: vc)
        panel.showAnchored(below: nil, preferredSize: NSSize(width: 220, height: 160))
        defer { panel.orderOut(nil) }
        #expect(panel.isEffectivelyVisible == true)
        panel.yieldBelowWindow(1001, layer: 5)
        #expect(panel.level.rawValue == 4)
        panel.yieldBelowWindow(1002, layer: 3)
        #expect(panel.level.rawValue == 2)
        // Stale close notification for older popup 1001 must NOT snap panel above active popup 1002!
        panel.restoreRestingLevel(ifYieldedBelow: 1001)
        #expect(panel.level.rawValue == 2)
        // Matching close notification for 1002 restores resting level cleanly
        panel.restoreRestingLevel(ifYieldedBelow: 1002)
        #expect(panel.level == AlcovePanel.restingWindowLevel)
        panel.hideAnimated()
        #expect(panel.isEffectivelyVisible == false)
    }

    @Test("Option A header update micro-pill resolves state, respects version snooze, and notifies multiple observers")
    func updateBannerResolutionAndMultiObserver() throws {
        let rel021 = GitHubReleaseInfo(
            tagName: "v0.2.1",
            version: SemanticVersion(major: 0, minor: 2, patch: 1),
            title: "Niche v0.2.1",
            body: "",
            htmlURL: URL(string: "https://github.com/zzephyrxx/Niche/releases/tag/v0.2.1")!,
            publishedAt: nil,
            isPrerelease: false,
            isDraft: false,
            assets: []
        )
        let rel022 = GitHubReleaseInfo(
            tagName: "v0.2.2",
            version: SemanticVersion(major: 0, minor: 2, patch: 2),
            title: "Niche v0.2.2",
            body: "",
            htmlURL: URL(string: "https://github.com/zzephyrxx/Niche/releases/tag/v0.2.2")!,
            publishedAt: nil,
            isPrerelease: false,
            isDraft: false,
            assets: []
        )
        let dummyURL = URL(fileURLWithPath: "/tmp/Niche.app")

        // Available & readyToInstall produce the expected banner snapshots
        let availBanner = GitHubReleaseUpdater.resolvePanelBanner(for: .available(release: rel021, package: nil), dismissedTag: nil)
        #expect(availBanner == .init(tagName: "v0.2.1", version: rel021.version, isReadyToInstall: false))

        let readyBanner = GitHubReleaseUpdater.resolvePanelBanner(for: .readyToInstall(release: rel021, stagedAppURL: dummyURL, packageURL: dummyURL), dismissedTag: nil)
        #expect(readyBanner == .init(tagName: "v0.2.1", version: rel021.version, isReadyToInstall: true))

        // Snoozing v0.2.1 hides v0.2.1, while a newer v0.2.2 appears cleanly
        #expect(GitHubReleaseUpdater.resolvePanelBanner(for: .available(release: rel021, package: nil), dismissedTag: "v0.2.1") == nil)
        #expect(GitHubReleaseUpdater.resolvePanelBanner(for: .available(release: rel022, package: nil), dismissedTag: "v0.2.1")?.tagName == "v0.2.2")
        #expect(GitHubReleaseUpdater.resolvePanelBanner(for: .upToDate(checkedAt: Date(), note: nil), dismissedTag: nil) == nil)

        // Multi-observer registration & snooze notification on isolated UserDefaults suite
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        let suiteName = "dev.niche.tests.updater.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let store = LayoutStore(storageURL: url)
        let updater = GitHubReleaseUpdater(store: store, defaults: isolatedDefaults)
        var observerACount = 0
        var observerBCount = 0
        let tokenA = updater.addStateObserver { _ in observerACount += 1 }
        let tokenB = updater.addStateObserver { _ in observerBCount += 1 }

        updater.dismissUpdateBanner(for: "v0.2.1")
        #expect(updater.dismissedBannerTag == "v0.2.1")
        #expect(observerACount == 1 && observerBCount == 1)

        updater.removeStateObserver(tokenA)
        updater.clearDismissedUpdateBanner()
        #expect(updater.dismissedBannerTag == nil)
        #expect(observerACount == 1 && observerBCount == 2)
        updater.removeStateObserver(tokenB)
    }

    @Test("InputSourcePillLayout adapts rows and leading-character labels across 3/4/5-col and List widths")
    func inputSourcePillLayoutAndAdaptivePrefix() throws {
        // 5-col width (280pt) with 2 IMEs -> 1 row of two generous ~137pt pills
        let twoWide = InputSourcePillLayout.layoutFrames(count: 2, startY: 10, padX: 16, availableWidth: 280, fullWidth: false)
        #expect(twoWide.frames.count == 2)
        #expect(twoWide.frames[0].minY == twoWide.frames[1].minY)
        #expect(twoWide.frames[0].width == 137)

        // 3-col width (172pt) with 3 IMEs -> still 1 clean row (~53pt each), while 4 IMEs wrap evenly to 2×2 (~83pt each)
        let threeNarrow = InputSourcePillLayout.layoutFrames(count: 3, startY: 10, padX: 16, availableWidth: 172, fullWidth: false)
        #expect(threeNarrow.frames.count == 3)
        #expect(Set(threeNarrow.frames.map(\.minY)).count == 1)
        #expect(threeNarrow.frames[0].width >= InputSourcePillLayout.minGridPillWidth)

        let fourNarrow = InputSourcePillLayout.layoutFrames(count: 4, startY: 10, padX: 16, availableWidth: 172, fullWidth: false)
        #expect(fourNarrow.frames.count == 4)
        #expect(Set(fourNarrow.frames.map(\.minY)).count == 2)
        #expect(fourNarrow.frames[0].width == 83)
        #expect(fourNarrow.frames[2].width == 83)

        // List mode -> 1 full-width pill per row
        let listLayout = InputSourcePillLayout.layoutFrames(count: 3, startY: 0, padX: 16, availableWidth: 240, fullWidth: true)
        #expect(listLayout.frames.count == 3)
        #expect(listLayout.frames.allSatisfy { $0.width == 240 })
        #expect(Set(listLayout.frames.map(\.minY)).count == 3)

        // Adaptive prefix fitting across wide, medium, narrow, and ultra-tight widths
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        // Wide pill fits full localized name cleanly
        #expect(InputSourcePillLayout.fittedLabel(for: "简体拼音", font: font, maxWidth: 100) == "简体拼音")
        #expect(InputSourcePillLayout.fittedLabel(for: "微信输入法", font: font, maxWidth: 100) == "微信输入法")
        #expect(InputSourcePillLayout.fittedLabel(for: "ABC", font: font, maxWidth: 40) == "ABC")

        // Medium width (40pt) fits >= 2 chars + ellipsis (e.g. "微信输…" or "微信…")
        let med = try #require(InputSourcePillLayout.fittedLabel(for: "微信输入法", font: font, maxWidth: 40))
        #expect(med.hasPrefix("微信") && med.hasSuffix("…"))

        // Tight 3-col pill (~24pt text area) keeps 2 clear distinguishing Chinese chars without wasting space on "…"
        let tightA = try #require(InputSourcePillLayout.fittedLabel(for: "简体拼音", font: font, maxWidth: 24))
        let tightB = try #require(InputSourcePillLayout.fittedLabel(for: "微信输入法", font: font, maxWidth: 24))
        #expect(tightA == "简体")
        #expect(tightB == "微信")
        #expect(tightA != tightB)

        // Ultra-tiny width (<10pt) returns nil so pill renders icon-only cleanly
        #expect(InputSourcePillLayout.fittedLabel(for: "简体拼音", font: font, maxWidth: 6) == nil)
    }

    @Test("ProtectionOverrideLogic parses DisplayInUseState, merges hidden clients safely, filters taps, and settings decode defaults")
    func protectionOverrideLogicAndSettingsDefaults() throws {
        // 1. Identity key normalization
        #expect(ProtectionOverrideLogic.normalizeIdentityKey("bundle:dev.niche.app") == "dev.niche.app")
        #expect(ProtectionOverrideLogic.normalizeIdentityKey("path:/usr/local/bin/tool") == "/usr/local/bin/tool")
        #expect(ProtectionOverrideLogic.normalizeIdentityKey("com.example.raw") == "com.example.raw")

        // 2. Binary plist DisplayInUseState parsing & deduplication
        let plistObj: [String: Any] = [
            "version": 1,
            "clients": [
                ["client": ["identityKey": "bundle:dev.niche.app", "displayName": "Niche"]],
                ["client": ["identityKey": "bundle:com.depthpicture.PixPin", "displayName": "PixPin"]],
                ["client": ["identityKey": "bundle:dev.niche.app", "displayName": "Niche Duplicate"]],
                ["client": ["identityKey": "path:/opt/helper"]]
            ]
        ]
        let rawData = try PropertyListSerialization.data(fromPropertyList: plistObj, format: .binary, options: 0)
        let parsed = ProtectionOverrideLogic.parseDisplayInUseState(rawData)
        #expect(parsed.map(\.id) == ["dev.niche.app", "com.depthpicture.PixPin", "/opt/helper"])
        #expect(parsed[0].displayName == "Niche")
        #expect(parsed[2].displayName == "/opt/helper")
        #expect(ProtectionOverrideLogic.parseDisplayInUseState(nil).isEmpty)

        // 3. Preserving user-hidden order & selective restore
        let initial = ["com.user.alreadyHidden", "com.user.alreadyHidden", ""]
        let afterHide = ProtectionOverrideLogic.updatedHiddenClients(
            initial,
            ids: ["dev.niche.app", "com.user.alreadyHidden", "com.depthpicture.PixPin"],
            hidden: true
        )
        #expect(afterHide == ["com.user.alreadyHidden", "dev.niche.app", "com.depthpicture.PixPin"])
        let afterRestore = ProtectionOverrideLogic.updatedHiddenClients(
            afterHide,
            ids: ["dev.niche.app", "com.depthpicture.PixPin"],
            hidden: false
        )
        #expect(afterRestore == ["com.user.alreadyHidden"])

        // 4. Modifying CGEventTap owner filter (enabled defaultTap third-party only)
        let owners = ProtectionOverrideLogic.filterModifyingTapOwners(
            [
                (enabled: true, isDefaultTap: true, pid: 10),
                (enabled: false, isDefaultTap: true, pid: 11),
                (enabled: true, isDefaultTap: false, pid: 12),
                (enabled: true, isDefaultTap: true, pid: 13),
                (enabled: true, isDefaultTap: true, pid: 14),
                (enabled: true, isDefaultTap: true, pid: 10)
            ],
            excludingBundleID: "dev.niche.app"
        ) { pid in
            switch pid {
            case 10: return "com.depthpicture.PixPin"
            case 11: return "com.disabled.app"
            case 12: return "com.listenOnly.app"
            case 13: return "com.apple.SystemUIServer"
            case 14: return "dev.niche.app"
            default: return nil
            }
        }
        #expect(owners == ["com.depthpicture.PixPin"])

        // 5. Backward-compatible NicheSettings decoding & persistence
        let legacyJSON = Data(#"{"gridColumns":4,"hoverTriggerEnabled":true}"#.utf8)
        let decoded = try JSONDecoder().decode(NicheSettings.self, from: legacyJSON)
        #expect(decoded.hideProtectionOverrideLiveActivity == false)
        #expect(decoded.hideProtectionOverrideFallbackIcon == false)
        #expect(decoded.minimalSettingsIcons == false)
        #expect(decoded.appearanceMode == .system)
        #expect(decoded.hoverOpenDelayMs == 400)
        #expect(NicheSettings(hoverOpenDelayMs: 50).hoverOpenDelayMs == 200)
        #expect(NicheSettings(hoverOpenDelayMs: 850).hoverOpenDelayMs == 850)
        #expect(NicheSettings(hoverOpenDelayMs: 1200).hoverOpenDelayMs == 900)

        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = LayoutStore(storageURL: url)
        var s = store.settings
        s.hideProtectionOverrideLiveActivity = true
        s.hideProtectionOverrideFallbackIcon = true
        s.minimalSettingsIcons = true
        s.appearanceMode = .dark
        store.settings = s

        let reloaded = LayoutStore(storageURL: url)
        #expect(reloaded.settings.hideProtectionOverrideLiveActivity == true)
        #expect(reloaded.settings.hideProtectionOverrideFallbackIcon == true)
        #expect(reloaded.settings.minimalSettingsIcons == true)
        #expect(reloaded.settings.appearanceMode == .dark)
        // 6. Trigger icon exclusion prevents 2nd-click close-then-reopen race, and Auto frost enforces a readability floor
        let panelHit = NSRect(x: 1200, y: 600, width: 320, height: 340)
        let triggerRect = CGRect(x: 1350, y: 954, width: 28, height: 24)
        #expect(!AlcovePanel.shouldDismissForOutsideClick(at: NSPoint(x: 1364, y: 966), activeHitRect: panelHit, triggerExclusionRect: triggerRect))
        #expect(!AlcovePanel.shouldDismissForOutsideClick(at: NSPoint(x: 1250, y: 700), activeHitRect: panelHit, triggerExclusionRect: triggerRect))
        #expect(AlcovePanel.shouldDismissForOutsideClick(at: NSPoint(x: 800, y: 500), activeHitRect: panelHit, triggerExclusionRect: triggerRect))

        let lightFloor = SystemGlassEnvironment.clampedAutoVeilAlpha(systemTint: 0.0, isDark: false)
        let lightMax = SystemGlassEnvironment.clampedAutoVeilAlpha(systemTint: 1.0, isDark: false)
        let darkFloor = SystemGlassEnvironment.clampedAutoVeilAlpha(systemTint: 0.0, isDark: true)
        #expect(lightFloor >= 0.25 && lightFloor < lightMax)
        #expect(darkFloor >= 0.25)

        // 7. Right-click suppresses hover-open until cursor exits trigger; new `.glass` material round-trips cleanly
        #expect(TriggerController.shouldAllowHoverOpen(
            hoverEnabled: true, isPanelOpen: false, isDragSuspended: false,
            isRightClickMenuActive: false, isHoverSuppressedUntilExit: false, isRightMouseButtonPressed: false
        ))
        #expect(!TriggerController.shouldAllowHoverOpen(
            hoverEnabled: true, isPanelOpen: false, isDragSuspended: false,
            isRightClickMenuActive: true, isHoverSuppressedUntilExit: false, isRightMouseButtonPressed: false
        ))
        #expect(!TriggerController.shouldAllowHoverOpen(
            hoverEnabled: true, isPanelOpen: false, isDragSuspended: false,
            isRightClickMenuActive: false, isHoverSuppressedUntilExit: true, isRightMouseButtonPressed: false
        ))
        #expect(!TriggerController.shouldAllowHoverOpen(
            hoverEnabled: true, isPanelOpen: false, isDragSuspended: false,
            isRightClickMenuActive: false, isHoverSuppressedUntilExit: false, isRightMouseButtonPressed: true
        ))

        let glassJSON = Data(#"{"glassTheme":"glass"}"#.utf8)
        let glassDecoded = try JSONDecoder().decode(NicheSettings.self, from: glassJSON)
        #expect(glassDecoded.glassTheme == .glass)

        // 8. Fallback icon hide planner never pulses `true -> false` when already hidden (prevents 20s white-icon flashes)
        #expect(ProtectionOverrideLogic.plannedFallbackHideAction(
            isBundleAllowedInPlist: false,
            isVisiblyPresentOnMenuBar: false
        ) == .none)
        #expect(ProtectionOverrideLogic.plannedFallbackHideAction(
            isBundleAllowedInPlist: false,
            isVisiblyPresentOnMenuBar: true
        ) == .pulseTrueThenFalse)
        #expect(ProtectionOverrideLogic.plannedFallbackHideAction(
            isBundleAllowedInPlist: false,
            isVisiblyPresentOnMenuBar: false,
            forceInitialPulseWhenUntrusted: true
        ) == .pulseTrueThenFalse)
        #expect(ProtectionOverrideLogic.plannedFallbackHideAction(
            isBundleAllowedInPlist: true,
            isVisiblyPresentOnMenuBar: true
        ) == .setDisallowedOnce)
        #expect(ProtectionOverrideLogic.plannedFallbackHideAction(
            isBundleAllowedInPlist: nil,
            isVisiblyPresentOnMenuBar: false
        ) == .setDisallowedOnce)

        // 9. Scroll gesture direction normalizes macOS Natural Scrolling & Traditional Scrolling cleanly
        //    (both precise trackpads and discrete ±1 line mouse wheels) and persists backward-compatibly
        #expect(decoded.scrollGestureDirection == .downToOpen)
        let upDirJSON = Data(#"{"scrollGestureDirection":"upToOpen"}"#.utf8)
        let upDirDecoded = try JSONDecoder().decode(NicheSettings.self, from: upDirJSON)
        #expect(upDirDecoded.scrollGestureDirection == .upToOpen)
        let invalidDirJSON = Data(#"{"scrollGestureDirection":"sideways"}"#.utf8)
        let invalidDirDecoded = try JSONDecoder().decode(NicheSettings.self, from: invalidDirJSON)
        #expect(invalidDirDecoded.scrollGestureDirection == .downToOpen)

        var dirSettings = store.settings
        dirSettings.scrollGestureDirection = .upToOpen
        store.settings = dirSettings
        #expect(LayoutStore(storageURL: url).settings.scrollGestureDirection == .upToOpen)

        // Precise trackpad: Natural Scrolling ON (isDirectionInvertedFromDevice == true)
        #expect(TriggerController.resolveScrollAction(deltaY: 6, isDirectionInvertedFromDevice: true, direction: .downToOpen, isPanelOpen: false) == .open)
        #expect(TriggerController.resolveScrollAction(deltaY: -6, isDirectionInvertedFromDevice: true, direction: .downToOpen, isPanelOpen: true) == .close)
        #expect(TriggerController.resolveScrollAction(deltaY: -6, isDirectionInvertedFromDevice: true, direction: .upToOpen, isPanelOpen: false) == .open)
        #expect(TriggerController.resolveScrollAction(deltaY: 6, isDirectionInvertedFromDevice: true, direction: .upToOpen, isPanelOpen: true) == .close)
        // Deadzone, already-in-target-state, and horizontal-dominant swipe rejection
        #expect(TriggerController.resolveScrollAction(deltaY: 2.0, isDirectionInvertedFromDevice: true, direction: .downToOpen, isPanelOpen: false) == nil)
        #expect(TriggerController.resolveScrollAction(deltaY: 6, isDirectionInvertedFromDevice: true, direction: .downToOpen, isPanelOpen: true) == nil)
        #expect(TriggerController.resolveScrollAction(deltaY: 4, deltaX: 10, isDirectionInvertedFromDevice: true, direction: .downToOpen, isPanelOpen: false) == nil)

        // Precise trackpad: Natural Scrolling OFF (isDirectionInvertedFromDevice == false)
        #expect(TriggerController.resolveScrollAction(deltaY: -6, isDirectionInvertedFromDevice: false, direction: .downToOpen, isPanelOpen: false) == .open)
        #expect(TriggerController.resolveScrollAction(deltaY: 6, isDirectionInvertedFromDevice: false, direction: .downToOpen, isPanelOpen: true) == .close)
        #expect(TriggerController.resolveScrollAction(deltaY: 6, isDirectionInvertedFromDevice: false, direction: .upToOpen, isPanelOpen: false) == .open)
        #expect(TriggerController.resolveScrollAction(deltaY: -6, isDirectionInvertedFromDevice: false, direction: .upToOpen, isPanelOpen: true) == .close)

        // Discrete mouse wheel (`hasPreciseScrollingDeltas == false`, ±1.0 line per notch)
        #expect(TriggerController.resolveScrollAction(deltaY: -1.0, isDirectionInvertedFromDevice: false, hasPreciseScrollingDeltas: false, direction: .downToOpen, isPanelOpen: false) == .open)
        #expect(TriggerController.resolveScrollAction(deltaY: 1.0, isDirectionInvertedFromDevice: false, hasPreciseScrollingDeltas: false, direction: .downToOpen, isPanelOpen: true) == .close)
        #expect(TriggerController.resolveScrollAction(deltaY: 1.0, isDirectionInvertedFromDevice: true, hasPreciseScrollingDeltas: false, direction: .downToOpen, isPanelOpen: false) == .open)

        // 10. Input source menu icon preserves 22x16 aspect ratio (no 16x16 horizontal squish) &
        //     third-party pill icon optical normalization aligns visible squircle height without clipping wide artwork
        let wideMenuGlyph = NSImage(size: NSSize(width: 22, height: 16))
        wideMenuGlyph.isTemplate = true
        let menuResult = InputSourceBridge.menuIconCanvas(wideMenuGlyph)
        #expect(menuResult.size == NSSize(width: 22, height: 16))
        #expect(menuResult.isTemplate == true)

        let squareFallback = NSImage(size: NSSize(width: 16, height: 16))
        squareFallback.isTemplate = true
        let fittedFallback = InputSourceBridge.menuIconCanvas(squareFallback)
        #expect(fittedFallback.size == NSSize(width: 22, height: 16))
        #expect(fittedFallback.isTemplate == true)
        #expect(squareFallback.size == NSSize(width: 16, height: 16))

        let macOSAppDrawSide = InputSourceBridge.opticalDrawSide(solidHeightFraction: 0.812, solidWidthFraction: 0.812, canvasSide: 20, targetVisibleHeight: 16.6)
        let fullBleedDrawSide = InputSourceBridge.opticalDrawSide(solidHeightFraction: 0.98, solidWidthFraction: 0.98, canvasSide: 20, targetVisibleHeight: 16.6)
        let wideIconDrawSide = InputSourceBridge.opticalDrawSide(solidHeightFraction: 0.65, solidWidthFraction: 0.95, canvasSide: 20, targetVisibleHeight: 16.6)
        let tinyIconDrawSide = InputSourceBridge.opticalDrawSide(solidHeightFraction: 0.30, solidWidthFraction: 0.30, canvasSide: 20, targetVisibleHeight: 16.6)
        #expect(abs(macOSAppDrawSide * 0.812 - 16.6) < 0.1)
        #expect(abs(fullBleedDrawSide * 0.98 - 16.6) < 0.1)
        #expect(macOSAppDrawSide > fullBleedDrawSide)
        // Wide artwork must not exceed canvas horizontal width (`drawSide * 0.95 <= 20`)
        #expect(wideIconDrawSide * 0.95 <= 20.01)
        // Tiny/padded icons are safely clamped at 1.18x canvasSide
        #expect(abs(tinyIconDrawSide - 23.6) < 0.01)

        // Solid opaque bounds isolate solid squircle (alpha >= 178) from soft outer drop shadow (alpha < 178)
        let testRep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: testRep)
        NSColor.black.withAlphaComponent(0.25).setFill()
        NSRect(x: 1, y: 1, width: 30, height: 30).fill() // soft shadow
        NSColor.black.withAlphaComponent(1.0).setFill()
        NSRect(x: 4, y: 4, width: 24, height: 24).fill() // 75% solid body
        NSGraphicsContext.restoreGraphicsState()
        if let testCG = testRep.cgImage {
            let bounds = InputSourceBridge.solidContentBounds(of: testCG)
            #expect(abs(bounds.widthFraction - 0.75) < 0.05)
            #expect(abs(bounds.heightFraction - 0.75) < 0.05)
        }

        // 11. Input source icon-only setting defaults false, round-trips cleanly, and packs 5 pills on one row at 4-col width
        #expect(decoded.inputSourceIconOnly == false)
        let iconOnlyJSON = Data(#"{"inputSourceIconOnly":true}"#.utf8)
        let iconOnlyDecoded = try JSONDecoder().decode(NicheSettings.self, from: iconOnlyJSON)
        #expect(iconOnlyDecoded.inputSourceIconOnly == true)

        var iconOnlySettings = store.settings
        iconOnlySettings.inputSourceIconOnly = true
        store.settings = iconOnlySettings
        #expect(LayoutStore(storageURL: url).settings.inputSourceIconOnly == true)

        let fiveIconOnly = InputSourcePillLayout.layoutFrames(
            count: 5, startY: 0, padX: 16, availableWidth: 210, fullWidth: false, iconOnly: true
        )
        #expect(fiveIconOnly.frames.count == 5)
        #expect(Set(fiveIconOnly.frames.map(\.minY)).count == 1)
        let fiveIconOnlyInListMode = InputSourcePillLayout.layoutFrames(
            count: 5, startY: 0, padX: 16, availableWidth: 240, fullWidth: true, iconOnly: true
        )
        #expect(Set(fiveIconOnlyInListMode.frames.map(\.minY)).count == 1)

        // Icon-only pills at minimum 156pt panel width (`availableWidth == 124`) stay >= 30pt wide for 1...6 IMEs
        for count in 1...6 {
            let narrow = InputSourcePillLayout.layoutFrames(
                count: count, startY: 0, padX: 16, availableWidth: 124, fullWidth: false, iconOnly: true
            )
            #expect(narrow.frames.count == count)
            #expect(narrow.frames.allSatisfy { $0.width >= InputSourcePillLayout.minIconOnlyPillWidth })
        }

        // Centered narrow grid (`offsetX == 30`, 2-col Tight `fixedTileW == 35`) aligns slots & hit-testing symmetrically
        let centeredSpec = DragReorderLayout(
            cols: 2, contentWidth: 124, startY: 19, offsetX: 30, tileH: 32, gap: 2, rowGap: 2,
            fixedTileW: 35, isListMode: false
        )
        let s0 = centeredSpec.slotFrame(at: 0)
        let s1 = centeredSpec.slotFrame(at: 1)
        #expect(s0.minX == 30 && s0.width == 35)
        #expect(s1.minX == 67 && s1.width == 35)
        #expect(centeredSpec.targetSlotIndex(at: CGPoint(x: s0.midX, y: s0.midY), itemCountExcludingDragged: 3) == 0)
        #expect(centeredSpec.targetSlotIndex(at: CGPoint(x: s1.midX, y: s1.midY), itemCountExcludingDragged: 3) == 1)

        // 12. Update buffer state resolution: never auto-downloads; pauses in `.available` unless already staged
        let v031 = SemanticVersion(major: 0, minor: 3, patch: 1)
        let v032 = SemanticVersion(major: 0, minor: 3, patch: 2)
        let dummyURL = URL(string: "https://github.com/zzephyrxx/Niche/releases/tag/v0.3.2")!
        let dummyAsset = GitHubReleaseAsset(name: "Niche-0.3.2-macOS-arm64.dmg", browserDownloadURL: dummyURL, size: 2_800_000)
        let dummyPkg = SelectedReleasePackage(packageAsset: dummyAsset, checksumAsset: nil)
        let newerRelease = GitHubReleaseInfo(
            tagName: "v0.3.2",
            version: v032,
            title: "Niche v0.3.2",
            body: """
            ## 简体中文
            - **更新确认缓冲**：检查到新版本后等待确认再下载
            - 优化窄面板 `156pt` 升级图标排版

            ## English
            - **Update buffer**: always confirm before downloading
            - Refined `156pt` narrow panel update badge
            """,
            htmlURL: dummyURL,
            publishedAt: nil,
            isPrerelease: false,
            isDraft: false,
            assets: [dummyAsset]
        )
        let resolvedNew = GitHubReleaseUpdater.resolvedStateForDiscoveredRelease(
            newerRelease,
            currentVersion: v031,
            package: dummyPkg,
            alreadyStaged: nil
        )
        #expect(resolvedNew == .available(release: newerRelease, package: dummyPkg))

        let stagedApp = URL(fileURLWithPath: "/tmp/Niche.app")
        let stagedPkg = URL(fileURLWithPath: "/tmp/Niche.dmg")
        let resolvedStaged = GitHubReleaseUpdater.resolvedStateForDiscoveredRelease(
            newerRelease,
            currentVersion: v031,
            package: dummyPkg,
            alreadyStaged: (stagedApp, stagedPkg)
        )
        #expect(resolvedStaged == .readyToInstall(release: newerRelease, stagedAppURL: stagedApp, packageURL: stagedPkg))

        let sameOrOlder = GitHubReleaseUpdater.resolvedStateForDiscoveredRelease(
            newerRelease,
            currentVersion: v032,
            package: dummyPkg,
            alreadyStaged: nil
        )
        if case .upToDate = sameOrOlder {
            // expected
        } else {
            Issue.record("Expected .upToDate when remote version <= currentVersion")
        }

        let zhHighlights = newerRelease.releaseHighlights(preferChinese: true)
        let enHighlights = newerRelease.releaseHighlights(preferChinese: false)
        #expect(zhHighlights.count == 2)
        #expect(zhHighlights[0].contains("更新确认缓冲"))
        #expect(!zhHighlights[0].contains("**"))
        #expect(enHighlights.count == 2)
        #expect(enHighlights[0].contains("Update buffer"))
        #expect(!enHighlights[1].contains("`"))

        // Fenced code blocks inside release notes must never leak into extracted highlights
        let codeBlockRelease = GitHubReleaseInfo(
            tagName: "v0.3.3",
            version: SemanticVersion(major: 0, minor: 3, patch: 3),
            title: "Niche v0.3.3",
            body: """
            ```bash
            - should-not-appear
            ```
            - Actual visible highlight
            """,
            htmlURL: dummyURL,
            publishedAt: nil,
            isPrerelease: false,
            isDraft: false,
            assets: []
        )
        #expect(codeBlockRelease.releaseHighlights(preferChinese: false) == ["Actual visible highlight"])
        #expect(codeBlockRelease.releaseHighlights(preferChinese: false, maxItems: 0).isEmpty)

        // Preview mode stays strictly in-memory without mutating persistent UserDefaults
        let previewSuite = "dev.niche.test.preview.\(UUID().uuidString)"
        let previewDefaults = UserDefaults(suiteName: previewSuite)!
        defer { previewDefaults.removePersistentDomain(forName: previewSuite) }
        let previewUpdater = GitHubReleaseUpdater(store: store, defaults: previewDefaults)
        previewUpdater.simulatePreviewUpdate(tagName: "v0.3.2")
        #expect(previewUpdater.activePanelBanner?.tagName == "v0.3.2")
        previewUpdater.skipVersion("v0.3.2")
        #expect(previewUpdater.activePanelBanner == nil)
        #expect(previewUpdater.isVersionSkipped(v032))
        #expect(!previewUpdater.isVersionSkipped(SemanticVersion(major: 0, minor: 3, patch: 4)))
        #expect(previewDefaults.string(forKey: "dev.niche.updater.dismissedBannerTag") == nil)
        // Un-skip in preview mode restores State 1 cleanly in-place
        previewUpdater.unskipAndRefreshLatest()
        #expect(previewUpdater.activePanelBanner?.tagName == "v0.3.2")
        #expect(!previewUpdater.isVersionSkipped(v032))

        // Monotonic multi-version skip waterline: skipping v0.3.2 -> v0.3.3 mutes <= 0.3.3, never rolls back,
        // and strictly newer v0.3.4 automatically breaks the mute.
        let waterlineSuite = "dev.niche.test.waterline.\(UUID().uuidString)"
        let waterlineDefaults = UserDefaults(suiteName: waterlineSuite)!
        defer { waterlineDefaults.removePersistentDomain(forName: waterlineSuite) }
        let waterlineUpdater = GitHubReleaseUpdater(store: store, defaults: waterlineDefaults)
        waterlineUpdater.skipVersion("v0.3.2")
        waterlineUpdater.skipVersion("v0.3.3")
        waterlineUpdater.skipVersion("v0.3.1") // must never roll waterline backward
        waterlineUpdater.skipVersion("")       // empty string ignored
        waterlineUpdater.skipVersion("not-a-semver") // non-semver must not overwrite valid waterline
        #expect(waterlineUpdater.skippedUpToVersion == SemanticVersion(major: 0, minor: 3, patch: 3))

        // Security: reject path-traversal SemVer tags & non-HTTPS release URLs
        #expect(SemanticVersion(parsing: "v1.0.0-../../evil") == nil)
        #expect(SemanticVersion(parsing: "v1.0.0-foo/bar") == nil)
        #expect(SemanticVersion(parsing: "v1.0.0-beta.1") != nil)
        let badSchemeJSON = Data("""
        {
          "tag_name": "v0.4.1",
          "html_url": "file:///Applications/Calculator.app",
          "assets": []
        }
        """.utf8)
        #expect(try GitHubReleaseParser.parseRelease(from: badSchemeJSON) == nil)
        let mixedAssetJSON = Data("""
        {
          "tag_name": "v0.4.1",
          "html_url": "https://github.com/zzephyrxx/Niche/releases/tag/v0.4.1",
          "assets": [
            {"name": "bad.dmg", "browser_download_url": "http://example.com/bad.dmg", "size": 100},
            {"name": "good.dmg", "browser_download_url": "https://github.com/zzephyrxx/Niche/releases/download/v0.4.1/good.dmg", "size": 200}
          ]
        }
        """.utf8)
        let parsedMixed = try #require(try GitHubReleaseParser.parseRelease(from: mixedAssetJSON))
        #expect(parsedMixed.assets.map(\.name) == ["good.dmg"])
        #expect(waterlineUpdater.isVersionSkipped(v031))
        #expect(waterlineUpdater.isVersionSkipped(v032))
        #expect(waterlineUpdater.isVersionSkipped(SemanticVersion(major: 0, minor: 3, patch: 3)))
        #expect(!waterlineUpdater.isVersionSkipped(SemanticVersion(major: 0, minor: 3, patch: 4)))
        #expect(GitHubReleaseUpdater.resolvePanelBanner(for: .available(release: newerRelease, package: dummyPkg), dismissedTag: "v0.3.3") == nil)
        let rel034 = GitHubReleaseInfo(
            tagName: "v0.3.4",
            version: SemanticVersion(major: 0, minor: 3, patch: 4),
            title: "Niche v0.3.4",
            body: "- Latest",
            htmlURL: dummyURL,
            publishedAt: nil,
            isPrerelease: false,
            isDraft: false,
            assets: []
        )
        #expect(GitHubReleaseUpdater.resolvePanelBanner(for: .available(release: rel034, package: nil), dismissedTag: "v0.3.3")?.tagName == "v0.3.4")

        // Old update cache pruning deletes < minVersion folders while preserving >= minVersion and non-version items
        let cacheRoot = FileManager.default.temporaryDirectory.appendingPathComponent("niche-cache-prune-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: cacheRoot) }
        for folder in ["0.3.1", "0.3.2", "0.3.3", "0.3.4", "notes"] {
            try FileManager.default.createDirectory(at: cacheRoot.appendingPathComponent(folder, isDirectory: true), withIntermediateDirectories: true)
        }
        GitHubReleaseUpdater.pruneOldUpdateCaches(keepingAtLeast: SemanticVersion(major: 0, minor: 3, patch: 4), in: cacheRoot)
        let remaining = Set((try FileManager.default.contentsOfDirectory(atPath: cacheRoot.path)))
        #expect(remaining == Set(["0.3.4", "notes"]))

        // 13. Responsive P3-A header indicator: narrow panels use `.framelessIcon`, wide panels use `.fullPill`
        #expect(HeaderUpdatePillView.displayMode(for: "v0.3.2", availableWidth: 22) == .framelessIcon) // 156pt 3-col Tight
        #expect(HeaderUpdatePillView.displayMode(for: "v0.3.2", availableWidth: 34) == .framelessIcon) // 168pt / 190pt narrow
        #expect(HeaderUpdatePillView.displayMode(for: "v0.3.2", availableWidth: 85) == .fullPill)      // 242pt 4-col Standard
        #expect(HeaderUpdatePillView.displayMode(for: "v0.3.2", availableWidth: 115) == .fullPill)     // 272pt List
    }

    @Test("v0.5.0: QQ multi-account unique keys, crash-safe grouping, and LiteBar spacer filtering")
    func v050MultiInstanceAndSpacerFilter() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        // 1. Two independent QQ processes sharing bundleID `com.tencent.qq` get unique instanceIndex 0 & 1
        // while preserving per-process `axChildIndex == 0` for accurate AX click routing.
        let qq1 = MenuBarItem(
            key: ItemKey(bundleID: "com.tencent.qq", instanceIndex: 0),
            pid: 1001,
            axChildIndex: 0,
            appName: "QQ",
            axTitle: "",
            axDescription: "",
            frame: CGRect(x: 1100, y: 3, width: 28, height: 24),
            actions: ["AXPress"],
            isSystemItem: false,
            isOutsideApplications: false,
            appPath: "/Applications/QQ.app",
            isInHiddenZone: true
        )
        let qq2 = MenuBarItem(
            key: ItemKey(bundleID: "com.tencent.qq", instanceIndex: 0),
            pid: 2002,
            axChildIndex: 0,
            appName: "QQ",
            axTitle: "",
            axDescription: "",
            frame: CGRect(x: 1140, y: 3, width: 28, height: 24),
            actions: ["AXPress"],
            isSystemItem: false,
            isOutsideApplications: false,
            appPath: "/Applications/QQ.app",
            isInHiddenZone: true
        )
        let unique = AXDiscoveryService.assignUniqueInstanceKeys([
            (item: qq2, launchTimestamp: 200),
            (item: qq1, launchTimestamp: 100)
        ])
        #expect(unique.count == 2)
        #expect(unique[0].id == "com.tencent.qq#0")
        #expect(unique[0].pid == 1001)
        #expect(unique[0].axChildIndex == 0)
        #expect(unique[0].displayLabel == "QQ")
        #expect(unique[1].id == "com.tencent.qq#1")
        #expect(unique[1].pid == 2002)
        #expect(unique[1].axChildIndex == 0)
        #expect(unique[1].displayLabel == "QQ (2)")

        // 2. LayoutStore.groupedLiveItems never crashes even if duplicate IDs are passed,
        // and places multi-account sibling QQ#1 into the same group as tucked QQ#0!
        let store = LayoutStore(storageURL: url)
        let g1 = store.groups[1].id
        store.tuckItem(key: "com.tencent.qq#0", intoGroupID: g1)

        let groupedDupSafe = store.groupedLiveItems(from: [qq1, qq2])
        #expect(groupedDupSafe[1].items.count == 1)

        let groupedUnique = store.groupedLiveItems(from: unique)
        #expect(groupedUnique[0].items.isEmpty)
        #expect(groupedUnique[1].items.map(\.id) == ["com.tencent.qq#0", "com.tencent.qq#1"])

        // 3. Unassigned hidden items reorder cleanly without snapping back when liveOrderInTargetGroup is passed
        store.moveItem(
            key: "com.tencent.qq#1",
            toGroupID: g1,
            before: "com.tencent.qq#0",
            liveOrderInTargetGroup: ["com.tencent.qq#0"]
        )
        #expect(store.groups[1].itemKeys == ["com.tencent.qq#1", "com.tencent.qq#0"])

        // 4. LiteBar / menu bar organizer degenerate spacers are filtered out while real icons stay
        #expect(AXDiscoveryService.isDegenerateSpacerStatusItem(
            frame: CGRect(x: -9500, y: 0, width: 10000, height: 24),
            title: "", description: "", actions: [], isEnabled: false
        ) == true)
        #expect(AXDiscoveryService.isDegenerateSpacerStatusItem(
            frame: CGRect(x: 900, y: 0, width: 0, height: 24),
            title: "", description: "", actions: ["AXPress"], isEnabled: true
        ) == true)
        #expect(AXDiscoveryService.isDegenerateSpacerStatusItem(
            frame: CGRect(x: 900, y: 0, width: 24, height: 24),
            title: "", description: "", actions: [], isEnabled: false
        ) == true)
        #expect(AXDiscoveryService.isDegenerateSpacerStatusItem(
            frame: CGRect(x: 900, y: 0, width: 26, height: 24),
            title: "", description: "LiteBar", actions: ["AXPress"], isEnabled: true
        ) == false)
        #expect(AXDiscoveryService.isDegenerateSpacerStatusItem(
            frame: .zero,
            title: "", description: "", actions: ["AXPress"], isEnabled: true
        ) == false)
    }

    @Test("v0.5.0: Sequoia stationary panel behavior, directional Cmd-drag auto-open, and strict drop bounds")
    func v050SequoiaPanelAndCmdDragBounds() {
        _ = NSApplication.shared
        // 1. AlcovePanel uses `.stationary` (NOT `.transient`) so Click Wallpaper to Reveal Desktop never hides it
        let panel = AlcovePanel(contentViewController: NSViewController())
        #expect(panel.collectionBehavior.contains(.stationary))
        #expect(!panel.collectionBehavior.contains(.transient))
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))

        let screens: [(frame: CGRect, visibleFrame: CGRect)] = [
            (frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
             visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 945))
        ]
        // Menu bar band: y in [945...982], Niche trigger sits at x=1220..1244, y=945..982
        let trigger = CGRect(x: 1220, y: 945, width: 24, height: 37)
        // Open panel sits 14pt below menu bar: top at y = 931
        let openPanel = CGRect(x: 1080, y: 680, width: 280, height: 251)

        // 2. Pure horizontal drag inside the menu bar (reordering bar icons) MUST NOT auto-open Niche!
        #expect(MenuBarDragCoordinator.shouldAutoOpenForTopBarDrag(
            downAppKit: CGPoint(x: 1120, y: 963),
            currentAppKit: CGPoint(x: 1180, y: 961),
            triggerFrame: trigger,
            screens: screens
        ) == false)

        // Dragging downward out of the menu bar MUST auto-open Niche!
        #expect(MenuBarDragCoordinator.shouldAutoOpenForTopBarDrag(
            downAppKit: CGPoint(x: 1120, y: 963),
            currentAppKit: CGPoint(x: 1124, y: 938),
            triggerFrame: trigger,
            screens: screens
        ) == true)

        // Dragging directly onto Niche's trigger icon MUST auto-open Niche!
        #expect(MenuBarDragCoordinator.shouldAutoOpenForTopBarDrag(
            downAppKit: CGPoint(x: 1120, y: 963),
            currentAppKit: CGPoint(x: 1232, y: 962),
            triggerFrame: trigger,
            screens: screens
        ) == true)

        // 3. Strict drop bounds prevent disappearing icons during horizontal menu bar reordering!
        // Releasing in lower menu bar directly above the open panel MUST NOT tuck the icon!
        #expect(MenuBarDragCoordinator.shouldTuckOnDrop(
            at: CGPoint(x: 1150, y: 948),
            triggerFrame: trigger,
            panelFrame: openPanel,
            screens: screens
        ) == false)
        // Releasing 10pt beside Niche trigger inside menu bar MUST NOT tuck the icon!
        #expect(MenuBarDragCoordinator.shouldTuckOnDrop(
            at: CGPoint(x: 1210, y: 960),
            triggerFrame: trigger,
            panelFrame: openPanel,
            screens: screens
        ) == false)
        // Releasing squarely on Niche trigger or inside the panel body below menu bar DOES tuck!
        #expect(MenuBarDragCoordinator.shouldTuckOnDrop(
            at: CGPoint(x: 1232, y: 960),
            triggerFrame: trigger,
            panelFrame: openPanel,
            screens: screens
        ) == true)
        #expect(MenuBarDragCoordinator.shouldTuckOnDrop(
            at: CGPoint(x: 1180, y: 820),
            triggerFrame: trigger,
            panelFrame: openPanel,
            screens: screens
        ) == true)
    }

    @Test("v0.5.0: China mirror failover, changelog upgrade detection, feature-bound permissions, settings & crash guardian")
    func v050MirrorChangelogPermissionsAndGuardian() throws {
        let (dir, url) = try makeTempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }

        // 1. Third-party China mirror failover ordering
        let dmgURL = URL(string: "https://github.com/zzephyrxx/Niche/releases/download/v0.5.0/Niche-0.5.0-macOS-arm64.dmg")!
        let cnChain = ReleaseDownloadMirrorResolver.candidateURLs(for: dmgURL, source: .chinaMirror)
        #expect(cnChain.count == ReleaseDownloadMirrorResolver.defaultChinaMirrorPrefixes.count + 1)
        #expect(cnChain.first?.isMirror == true)
        #expect(cnChain.first?.url.absoluteString.hasSuffix(dmgURL.absoluteString) == true)
        #expect(cnChain.last?.isMirror == false)
        #expect(cnChain.last?.url == dmgURL)

        let directOnly = ReleaseDownloadMirrorResolver.candidateURLs(for: dmgURL, source: .githubDirect)
        #expect(directOnly.count == 1)
        #expect(directOnly[0].isMirror == false)
        #expect(directOnly[0].url == dmgURL)

        let autoEN = ReleaseDownloadMirrorResolver.candidateURLs(for: dmgURL, source: .auto, preferChinaInAuto: false)
        #expect(autoEN.first?.isMirror == false)
        #expect(autoEN.last?.isMirror == true)

        let autoZH = ReleaseDownloadMirrorResolver.candidateURLs(for: dmgURL, source: .auto, preferChinaInAuto: true)
        #expect(autoZH.first?.isMirror == true)
        #expect(autoZH.last?.isMirror == false)

        // 2. Post-update changelog upgrade detection & bundled history
        #expect(ReleaseHistoryCatalog.shouldPresentPostUpdateChangelog(previousVersion: nil, currentVersion: "0.5.0") == false)
        #expect(ReleaseHistoryCatalog.shouldPresentPostUpdateChangelog(previousVersion: "0.5.0", currentVersion: "0.5.0") == false)
        #expect(ReleaseHistoryCatalog.shouldPresentPostUpdateChangelog(previousVersion: "0.6.0", currentVersion: "0.5.0") == false)
        #expect(ReleaseHistoryCatalog.shouldPresentPostUpdateChangelog(previousVersion: "0.4.0", currentVersion: "0.5.0") == true)
        #expect(ReleaseHistoryCatalog.builtInEntries.first?.tagName == "v0.5.0")
        #expect(ReleaseHistoryCatalog.builtInEntries.count >= 6)

        let store = LayoutStore(storageURL: url)
        let suite = "dev.niche.test.upgrade.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let updater = GitHubReleaseUpdater(store: store, defaults: defaults)
        // Fresh install records current version without popping changelog
        #expect(updater.detectAndRecordVersionUpgrade() == nil)
        // Simulating prior v0.4.0 triggers upgrade changelog once, then clears
        defaults.set("0.4.0", forKey: "dev.niche.updater.lastLaunchedVersion")
        #expect(updater.detectAndRecordVersionUpgrade() == "0.4.0")
        #expect(updater.detectAndRecordVersionUpgrade() == nil)

        // 3. Feature-bound panel permission notices
        #expect(PanelPermissionNotice.highestPriority(
            isAccessibilityTrusted: true,
            needsNativeHide: false,
            isLiveActivitySupported: true,
            hideLiveActivityEnabled: false,
            hasLiveActivityAccess: false
        ) == nil)
        #expect(PanelPermissionNotice.highestPriority(
            isAccessibilityTrusted: true,
            needsNativeHide: false,
            isLiveActivitySupported: true,
            hideLiveActivityEnabled: true,
            hasLiveActivityAccess: false
        ) == .liveActivityConfig)
        #expect(PanelPermissionNotice.highestPriority(
            isAccessibilityTrusted: false,
            needsNativeHide: true,
            isLiveActivitySupported: true,
            hideLiveActivityEnabled: true,
            hasLiveActivityAccess: false
        ) == .accessibility)
        #expect(PanelPermissionNotice.highestPriority(
            isAccessibilityTrusted: true,
            needsNativeHide: true,
            isLiveActivitySupported: true,
            hideLiveActivityEnabled: true,
            hasLiveActivityAccess: false
        ) == .nativeHide)

        // 4. New NicheSettings fields decode backward-compatibly & round-trip cleanly
        let legacyDecoded = try JSONDecoder().decode(NicheSettings.self, from: #"{}"#.data(using: .utf8)!)
        #expect(legacyDecoded.reduceMotion == false)
        #expect(legacyDecoded.updateDownloadSource == .auto)

        var custom = legacyDecoded
        custom.reduceMotion = true
        custom.updateDownloadSource = .chinaMirror
        let rt = try JSONDecoder().decode(NicheSettings.self, from: try JSONEncoder().encode(custom))
        #expect(rt.reduceMotion == true)
        #expect(rt.updateDownloadSource == .chinaMirror)

        // 5. CrashRecoveryGuardian sentinel arm & clean disarm
        let sentinel = dir.appendingPathComponent(".crash_sentinel_test")
        let guardian = CrashRecoveryGuardian(sentinelURL: sentinel, executablePath: "/usr/bin/true")
        guardian.syncArmedState(hasManagedHiddenState: true)
        #expect(guardian.isCurrentlyArmed == true)
        #expect(FileManager.default.fileExists(atPath: sentinel.path) == true)
        guardian.disarmCleanly()
        #expect(guardian.isCurrentlyArmed == false)
        #expect(FileManager.default.fileExists(atPath: sentinel.path) == false)
    }
}
