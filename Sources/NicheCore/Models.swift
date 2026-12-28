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

/// Built-in custom SVG logo metadata bundled in `icons/`.
public struct NicheLogoOption: Identifiable, Hashable, Sendable {
    public let id: String        // Filename without `.svg`, e.g. "Niche-Peek"
    public let displayName: String

    public init(id: String, displayName: String) {
        self.id = id
        self.displayName = displayName
    }

    public static let defaultLogoID = "Niche-Peek"

    public static let builtIn: [NicheLogoOption] = [
        NicheLogoOption(id: "Niche-Peek", displayName: "探头"),
        NicheLogoOption(id: "Niche-Grid", displayName: "方格"),
        NicheLogoOption(id: "Niche-Open", displayName: "下探"),
        NicheLogoOption(id: "Niche-Stack", displayName: "叠层"),
        NicheLogoOption(id: "Niche-Fold", displayName: "收折"),
        NicheLogoOption(id: "Niche-Dots", displayName: "双点"),
        NicheLogoOption(id: "Niche-More", displayName: "三点"),
        NicheLogoOption(id: "Niche-Trace", displayName: "极简线"),
        NicheLogoOption(id: "Niche-Blank", displayName: "纯廓")
    ]
}

public enum LogoColorMode: String, Codable, CaseIterable, Sendable {
    case monochrome
    case solid
    case gradient

    public var displayName: String {
        switch self {
        case .monochrome: return "单色"
        case .solid: return "自定义纯色"
        case .gradient: return "自定义渐变色"
        }
    }
}

public struct LogoAppearanceConfig: Equatable, Sendable {
    public let logoID: String
    public let colorMode: LogoColorMode
    public let primaryHex: String
    public let secondaryHex: String

    public init(
        logoID: String = NicheLogoOption.defaultLogoID,
        colorMode: LogoColorMode = .monochrome,
        primaryHex: String = "#3B82F6",
        secondaryHex: String = "#8B5CF6"
    ) {
        self.logoID = logoID
        self.colorMode = colorMode
        self.primaryHex = primaryHex
        self.secondaryHex = secondaryHex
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
    case tinted

    public var displayName: String {
        switch self {
        case .auto: return "跟随系统"
        case .clear: return "清透玻璃"
        case .tinted: return "柔雾微透"
        }
    }

    public var shortCaption: String {
        switch self {
        case .auto: return "原生交互液态玻璃"
        case .clear: return "纯净高透玻璃"
        case .tinted: return "高可读柔雾"
        }
    }

    public var symbolName: String {
        switch self {
        case .auto: return "sparkles"
        case .clear: return "drop"
        case .tinted: return "circle.lefthalf.filled"
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = GlassThemeStyle(rawValue: raw) ?? .auto
    }
}

public enum GridColumnLayoutMode: String, Codable, CaseIterable, Sendable {
    case fixed3
    case fixed4
    case fixed5
    case singleRow
    case custom

    public var displayName: String {
        switch self {
        case .fixed3: return "3 列"
        case .fixed4: return "4 列"
        case .fixed5: return "5 列"
        case .singleRow: return "一行"
        case .custom: return "自定义"
        }
    }

    public static func inferred(fromColumns cols: Int) -> GridColumnLayoutMode {
        switch cols {
        case 3: return .fixed3
        case 4: return .fixed4
        case 5: return .fixed5
        default: return .custom
        }
    }
}

public struct NicheSettings: Codable, Equatable, Sendable {
    public var showAppNames: Bool
    public var gridColumns: Int
    public var gridColumnMode: GridColumnLayoutMode
    public var hoverTriggerEnabled: Bool
    public var hoverOpenDelayMs: Int
    public var scrollGestureEnabled: Bool
    public var autoCloseAfterClick: Bool
    public var showInputSourceModule: Bool
    public var showMainBarDrawerInAlcove: Bool
    public var liveIconCaptureEnabled: Bool
    public var iconRenderStyle: IconRenderStyle
    public var glassTheme: GlassThemeStyle
    public var panelBorderEnabled: Bool
    public var panelShadowEnabled: Bool
    public var launchAtLogin: Bool
    public var triggerIconStyle: TriggerIconStyle
    public var logoID: String
    public var logoColorMode: LogoColorMode
    public var logoPrimaryHex: String
    public var logoSecondaryHex: String

    public var logoConfig: LogoAppearanceConfig {
        LogoAppearanceConfig(
            logoID: logoID,
            colorMode: logoColorMode,
            primaryHex: logoPrimaryHex,
            secondaryHex: logoSecondaryHex
        )
    }

    public init(
        showAppNames: Bool = false,
        gridColumns: Int = 4,
        gridColumnMode: GridColumnLayoutMode? = nil,
        hoverTriggerEnabled: Bool = true,
        hoverOpenDelayMs: Int = 120,
        scrollGestureEnabled: Bool = true,
        autoCloseAfterClick: Bool = true,
        showInputSourceModule: Bool = true,
        showMainBarDrawerInAlcove: Bool = true,
        liveIconCaptureEnabled: Bool = false,
        iconRenderStyle: IconRenderStyle = .appColor,
        glassTheme: GlassThemeStyle = .auto,
        panelBorderEnabled: Bool = true,
        panelShadowEnabled: Bool = true,
        launchAtLogin: Bool = false,
        triggerIconStyle: TriggerIconStyle = .nicheGrid,
        logoID: String = NicheLogoOption.defaultLogoID,
        logoColorMode: LogoColorMode = .monochrome,
        logoPrimaryHex: String = "#3B82F6",
        logoSecondaryHex: String = "#8B5CF6"
    ) {
        self.showAppNames = showAppNames
        let clampedCols = min(max(gridColumns, 2), 12)
        self.gridColumns = clampedCols
        self.gridColumnMode = gridColumnMode ?? GridColumnLayoutMode.inferred(fromColumns: clampedCols)
        self.hoverTriggerEnabled = hoverTriggerEnabled
        self.hoverOpenDelayMs = min(max(hoverOpenDelayMs, 40), 500)
        self.scrollGestureEnabled = scrollGestureEnabled
        self.autoCloseAfterClick = autoCloseAfterClick
        self.showInputSourceModule = showInputSourceModule
        self.showMainBarDrawerInAlcove = showMainBarDrawerInAlcove
        self.liveIconCaptureEnabled = liveIconCaptureEnabled
        self.iconRenderStyle = iconRenderStyle
        self.glassTheme = glassTheme
        self.panelBorderEnabled = panelBorderEnabled
        self.panelShadowEnabled = panelShadowEnabled
        self.launchAtLogin = launchAtLogin
        self.triggerIconStyle = triggerIconStyle
        self.logoID = logoID
        self.logoColorMode = logoColorMode
        self.logoPrimaryHex = logoPrimaryHex
        self.logoSecondaryHex = logoSecondaryHex
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showAppNames = try c.decodeIfPresent(Bool.self, forKey: .showAppNames) ?? false
        let decodedCols = min(max(try c.decodeIfPresent(Int.self, forKey: .gridColumns) ?? 4, 2), 12)
        gridColumns = decodedCols
        gridColumnMode = try c.decodeIfPresent(GridColumnLayoutMode.self, forKey: .gridColumnMode)
            ?? GridColumnLayoutMode.inferred(fromColumns: decodedCols)
        hoverTriggerEnabled = try c.decodeIfPresent(Bool.self, forKey: .hoverTriggerEnabled) ?? true
        hoverOpenDelayMs = min(max(try c.decodeIfPresent(Int.self, forKey: .hoverOpenDelayMs) ?? 120, 40), 500)
        scrollGestureEnabled = try c.decodeIfPresent(Bool.self, forKey: .scrollGestureEnabled) ?? true
        autoCloseAfterClick = try c.decodeIfPresent(Bool.self, forKey: .autoCloseAfterClick) ?? true
        showInputSourceModule = try c.decodeIfPresent(Bool.self, forKey: .showInputSourceModule) ?? true
        showMainBarDrawerInAlcove = try c.decodeIfPresent(Bool.self, forKey: .showMainBarDrawerInAlcove) ?? true
        liveIconCaptureEnabled = try c.decodeIfPresent(Bool.self, forKey: .liveIconCaptureEnabled) ?? false
        iconRenderStyle = try c.decodeIfPresent(IconRenderStyle.self, forKey: .iconRenderStyle) ?? .appColor
        glassTheme = (try? c.decodeIfPresent(GlassThemeStyle.self, forKey: .glassTheme)) ?? .auto
        panelBorderEnabled = try c.decodeIfPresent(Bool.self, forKey: .panelBorderEnabled) ?? true
        panelShadowEnabled = try c.decodeIfPresent(Bool.self, forKey: .panelShadowEnabled) ?? true
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        triggerIconStyle = try c.decodeIfPresent(TriggerIconStyle.self, forKey: .triggerIconStyle) ?? .nicheGrid
        logoID = try c.decodeIfPresent(String.self, forKey: .logoID) ?? NicheLogoOption.defaultLogoID
        logoColorMode = try c.decodeIfPresent(LogoColorMode.self, forKey: .logoColorMode) ?? .monochrome
        logoPrimaryHex = try c.decodeIfPresent(String.self, forKey: .logoPrimaryHex) ?? "#3B82F6"
        logoSecondaryHex = try c.decodeIfPresent(String.self, forKey: .logoSecondaryHex) ?? "#8B5CF6"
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
