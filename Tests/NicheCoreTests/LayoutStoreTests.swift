import Foundation
import NicheCore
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
          "iconRenderStyle": "appColor",
          "launchAtLogin": false,
          "triggerIconStyle": "drawer"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(NicheSettings.self, from: legacyJSON)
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
}
