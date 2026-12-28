import CoreGraphics
import Foundation

/// Stable composite identifier so layout persists reliably across restarts & app upgrades.
public struct ItemKey: Codable, Hashable, Sendable, CustomStringConvertible {
    public let bundleID: String
    public let instanceIndex: Int

    public init(bundleID: String, instanceIndex: Int = 0) {
        self.bundleID = bundleID
        self.instanceIndex = instanceIndex
    }

    public var rawKey: String { "\(bundleID)#\(instanceIndex)" }
    public var description: String { rawKey }
}

/// A discovered menu bar status item snapshot.
public struct MenuBarItem: Identifiable, Equatable, Sendable {
    public let key: ItemKey
    public let pid: Int32
    public let appName: String
    public let axTitle: String
    public let axDescription: String
    public let frame: CGRect
    public let actions: [String]
    public let isSystemItem: Bool
    public let isOutsideApplications: Bool
    public let appPath: String?
    public var isInHiddenZone: Bool

    public static let inputMethodBundleID = "com.apple.TextInputMenuAgent"

    public var id: String { key.rawKey }

    public var isInputMethodItem: Bool {
        key.bundleID == Self.inputMethodBundleID
    }

    /// True for third-party menu bar apps plus first-class manageable system items (Input Method).
    public var isManageableItem: Bool {
        !isSystemItem || isInputMethodItem
    }

    public var displayLabel: String {
        if isInputMethodItem { return "输入法" }
        if !appName.isEmpty { return appName }
        if !axDescription.isEmpty { return axDescription }
        if !axTitle.isEmpty { return axTitle }
        return key.bundleID
    }

    public init(
        key: ItemKey,
        pid: Int32,
        appName: String,
        axTitle: String,
        axDescription: String,
        frame: CGRect,
        actions: [String],
        isSystemItem: Bool,
        isOutsideApplications: Bool,
        appPath: String?,
        isInHiddenZone: Bool
    ) {
        self.key = key
        self.pid = pid
        self.appName = appName
        self.axTitle = axTitle
        self.axDescription = axDescription
        self.frame = frame
        self.actions = actions
        self.isSystemItem = isSystemItem
        self.isOutsideApplications = isOutsideApplications
        self.appPath = appPath
        self.isInHiddenZone = isInHiddenZone
    }
}

/// Lightweight alcove group (flat list of item keys, separated by subtle dividers).
public struct NicheGroup: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var itemKeys: [String]

    public init(id: UUID = UUID(), name: String, itemKeys: [String] = []) {
        self.id = id
        self.name = name
        self.itemKeys = itemKeys
    }
}

public enum TriggerIconStyle: String, Codable, CaseIterable, Sendable {
    case nicheGrid
    case drawer
    case minimalDots
    case subtleChevron

    public var displayName: String {
        switch self {
        case .nicheGrid: return "壁龛方格"
        case .drawer: return "极简抽屉"
        case .minimalDots: return "几何微点"
        case .subtleChevron: return "下探微箭"
        }
    }

    public var closedSymbolName: String {
        switch self {
        case .nicheGrid: return "square.grid.2x2"
        case .drawer: return "tray"
        case .minimalDots: return "ellipsis"
        case .subtleChevron: return "chevron.down.circle"
        }
    }

    public var openSymbolName: String {
        switch self {
        case .nicheGrid: return "square.grid.2x2.fill"
        case .drawer: return "tray.fill"
        case .minimalDots: return "ellipsis.circle.fill"
        case .subtleChevron: return "chevron.up.circle.fill"
        }
    }
}

public enum IconRenderStyle: String, Codable, CaseIterable, Sendable {
    case appColor
    case monochrome

    public var displayName: String {
        switch self {
        case .appColor: return "原色应用图标"
        case .monochrome: return "单色菜单栏图标"
        }
    }
}

public enum GlassThemeStyle: String, Codable, CaseIterable, Sendable {
    case auto
    case clear
    case regular
    case tinted

    public var displayName: String {
        switch self {
        case .auto: return "跟随系统"
        case .clear: return "清透玻璃"
        case .regular: return "标准玻璃"
        case .tinted: return "柔雾玻璃"
        }
    }

    public var shortCaption: String {
        switch self {
        case .auto: return "同步系统强度"
        case .clear: return "高透折射"
        case .regular: return "原生均衡"
        case .tinted: return "高可读磨砂"
        }
    }

    public var symbolName: String {
        switch self {
        case .auto: return "sparkles"
        case .clear: return "drop"
        case .regular: return "square.on.square"
        case .tinted: return "circle.lefthalf.filled"
        }
    }
}

public struct NicheSettings: Codable, Equatable, Sendable {
    public var showAppNames: Bool
    public var gridColumns: Int
    public var hoverTriggerEnabled: Bool
    public var hoverOpenDelayMs: Int
    public var scrollGestureEnabled: Bool
    public var autoCloseAfterClick: Bool
    public var showInputSourceModule: Bool
    public var showMainBarDrawerInAlcove: Bool
    public var liveIconCaptureEnabled: Bool
    public var iconRenderStyle: IconRenderStyle
    public var glassTheme: GlassThemeStyle
    public var launchAtLogin: Bool
    public var triggerIconStyle: TriggerIconStyle

    public init(
        showAppNames: Bool = false,
        gridColumns: Int = 4,
        hoverTriggerEnabled: Bool = true,
        hoverOpenDelayMs: Int = 120,
        scrollGestureEnabled: Bool = true,
        autoCloseAfterClick: Bool = true,
        showInputSourceModule: Bool = true,
        showMainBarDrawerInAlcove: Bool = true,
        liveIconCaptureEnabled: Bool = false,
        iconRenderStyle: IconRenderStyle = .appColor,
        glassTheme: GlassThemeStyle = .auto,
        launchAtLogin: Bool = false,
        triggerIconStyle: TriggerIconStyle = .nicheGrid
    ) {
        self.showAppNames = showAppNames
        self.gridColumns = min(max(gridColumns, 3), 5)
        self.hoverTriggerEnabled = hoverTriggerEnabled
        self.hoverOpenDelayMs = min(max(hoverOpenDelayMs, 40), 500)
        self.scrollGestureEnabled = scrollGestureEnabled
        self.autoCloseAfterClick = autoCloseAfterClick
        self.showInputSourceModule = showInputSourceModule
        self.showMainBarDrawerInAlcove = showMainBarDrawerInAlcove
        self.liveIconCaptureEnabled = liveIconCaptureEnabled
        self.iconRenderStyle = iconRenderStyle
        self.glassTheme = glassTheme
        self.launchAtLogin = launchAtLogin
        self.triggerIconStyle = triggerIconStyle
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showAppNames = try c.decodeIfPresent(Bool.self, forKey: .showAppNames) ?? false
        gridColumns = min(max(try c.decodeIfPresent(Int.self, forKey: .gridColumns) ?? 4, 3), 5)
        hoverTriggerEnabled = try c.decodeIfPresent(Bool.self, forKey: .hoverTriggerEnabled) ?? true
        hoverOpenDelayMs = min(max(try c.decodeIfPresent(Int.self, forKey: .hoverOpenDelayMs) ?? 120, 40), 500)
        scrollGestureEnabled = try c.decodeIfPresent(Bool.self, forKey: .scrollGestureEnabled) ?? true
        autoCloseAfterClick = try c.decodeIfPresent(Bool.self, forKey: .autoCloseAfterClick) ?? true
        showInputSourceModule = try c.decodeIfPresent(Bool.self, forKey: .showInputSourceModule) ?? true
        showMainBarDrawerInAlcove = try c.decodeIfPresent(Bool.self, forKey: .showMainBarDrawerInAlcove) ?? true
        liveIconCaptureEnabled = try c.decodeIfPresent(Bool.self, forKey: .liveIconCaptureEnabled) ?? false
        iconRenderStyle = try c.decodeIfPresent(IconRenderStyle.self, forKey: .iconRenderStyle) ?? .appColor
        glassTheme = try c.decodeIfPresent(GlassThemeStyle.self, forKey: .glassTheme) ?? .auto
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        triggerIconStyle = try c.decodeIfPresent(TriggerIconStyle.self, forKey: .triggerIconStyle) ?? .nicheGrid
    }
}

/// Persisted root document stored atomically in ~/Library/Application Support/Niche/layout.json.
public struct NicheLayoutDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var groups: [NicheGroup]
    public var pinnedMainBarKeys: [String]
    public var settings: NicheSettings

    public init(
        schemaVersion: Int = NicheLayoutDocument.currentSchemaVersion,
        groups: [NicheGroup] = [
            NicheGroup(name: "壁龛收纳"),
            NicheGroup(name: "常驻后台")
        ],
        pinnedMainBarKeys: [String] = [],
        settings: NicheSettings = NicheSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.groups = groups.isEmpty ? [NicheGroup(name: "壁龛收纳")] : groups
        self.pinnedMainBarKeys = pinnedMainBarKeys
        self.settings = settings
    }
}

public struct InputSourceInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let localizedName: String
    public let shortBadge: String
    public let isSelected: Bool

    public init(id: String, localizedName: String, shortBadge: String, isSelected: Bool) {
        self.id = id
        self.localizedName = localizedName
        self.shortBadge = shortBadge
        self.isSelected = isSelected
    }
}

public struct InvokeOutcome: Sendable {
    public let itemID: String
    public let method: String
    public let success: Bool
    public let latencyMs: Double
    public let detail: String

    public init(itemID: String, method: String, success: Bool, latencyMs: Double, detail: String) {
        self.itemID = itemID
        self.method = method
        self.success = success
        self.latencyMs = latencyMs
        self.detail = detail
    }
}
