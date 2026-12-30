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
        if isInputMethodItem { return L10n.t("输入法", "Input Method") }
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

    public static var builtIn: [NicheLogoOption] {
        [
            NicheLogoOption(id: "Niche-Peek", displayName: L10n.t("探头", "Peek")),
            NicheLogoOption(id: "Niche-Grid", displayName: L10n.t("方格", "Grid")),
            NicheLogoOption(id: "Niche-Open", displayName: L10n.t("下探", "Open")),
            NicheLogoOption(id: "Niche-Stack", displayName: L10n.t("叠层", "Stack")),
            NicheLogoOption(id: "Niche-Fold", displayName: L10n.t("收折", "Fold")),
            NicheLogoOption(id: "Niche-Dots", displayName: L10n.t("双点", "Dots")),
            NicheLogoOption(id: "Niche-More", displayName: L10n.t("三点", "More")),
            NicheLogoOption(id: "Niche-Trace", displayName: L10n.t("极简线", "Trace")),
            NicheLogoOption(id: "Niche-Blank", displayName: L10n.t("纯廓", "Blank"))
        ]
    }
}

public enum LogoColorMode: String, Codable, CaseIterable, Sendable {
    case monochrome
    case solid
    case gradient

    public var displayName: String {
        switch self {
        case .monochrome: return L10n.t("单色", "Monochrome")
        case .solid: return L10n.t("自定义纯色", "Solid Color")
        case .gradient: return L10n.t("自定义渐变色", "Gradient")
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
        case .nicheGrid: return L10n.t("壁龛方格", "Niche Grid")
        case .drawer: return L10n.t("极简抽屉", "Drawer")
        case .minimalDots: return L10n.t("几何微点", "Dots")
        case .subtleChevron: return L10n.t("下探微箭", "Chevron")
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

public enum GlassThemeStyle: String, Codable, CaseIterable, Sendable {
    case auto
    case clear
    case tinted

    public var displayName: String {
        switch self {
        case .auto: return L10n.t("跟随系统", "Follow System")
        case .clear: return L10n.t("清透玻璃", "Clear Glass")
        case .tinted: return L10n.t("柔雾微透", "Soft Matte")
        }
    }

    public var shortCaption: String {
        switch self {
        case .auto: return L10n.t("原生交互液态玻璃", "Native Interactive Liquid Glass")
        case .clear: return L10n.t("纯净高透玻璃", "Pure Clear Liquid Glass")
        case .tinted: return L10n.t("高可读柔雾", "High-Legibility Soft Matte")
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
        case .fixed3: return L10n.t("3 列", "3 Cols")
        case .fixed4: return L10n.t("4 列", "4 Cols")
        case .fixed5: return L10n.t("5 列", "5 Cols")
        case .singleRow: return L10n.t("一行", "1 Row")
        case .custom: return L10n.t("自定义", "Custom")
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
    public var glassTheme: GlassThemeStyle
    public var panelBorderEnabled: Bool
    public var panelShadowEnabled: Bool
    public var launchAtLogin: Bool
    public var autoUpdateEnabled: Bool
    public var appLanguage: AppLanguage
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
        glassTheme: GlassThemeStyle = .auto,
        panelBorderEnabled: Bool = true,
        panelShadowEnabled: Bool = true,
        launchAtLogin: Bool = false,
        autoUpdateEnabled: Bool = true,
        appLanguage: AppLanguage = .system,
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
        self.glassTheme = glassTheme
        self.panelBorderEnabled = panelBorderEnabled
        self.panelShadowEnabled = panelShadowEnabled
        self.launchAtLogin = launchAtLogin
        self.autoUpdateEnabled = autoUpdateEnabled
        self.appLanguage = appLanguage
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
        glassTheme = (try? c.decodeIfPresent(GlassThemeStyle.self, forKey: .glassTheme)) ?? .auto
        panelBorderEnabled = try c.decodeIfPresent(Bool.self, forKey: .panelBorderEnabled) ?? true
        panelShadowEnabled = try c.decodeIfPresent(Bool.self, forKey: .panelShadowEnabled) ?? true
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        autoUpdateEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoUpdateEnabled) ?? true
        appLanguage = (try? c.decodeIfPresent(AppLanguage.self, forKey: .appLanguage)) ?? .system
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
