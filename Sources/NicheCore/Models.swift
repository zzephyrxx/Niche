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
    /// Zero-based child index inside this specific process's `AXExtrasMenuBar`
    /// (distinct from `key.instanceIndex`, which is unique across all processes sharing `bundleID`).
    public let axChildIndex: Int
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
        let base: String
        if !appName.isEmpty { base = appName }
        else if !axDescription.isEmpty { base = axDescription }
        else if !axTitle.isEmpty { base = axTitle }
        else { base = key.bundleID }
        if key.instanceIndex > 0 {
            let trimmedTitle = axTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedTitle.isEmpty && trimmedTitle != base && trimmedTitle.count <= 24 {
                return "\(base) (\(trimmedTitle))"
            }
            return "\(base) (\(key.instanceIndex + 1))"
        }
        return base
    }

    public init(
        key: ItemKey,
        pid: Int32,
        axChildIndex: Int? = nil,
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
        self.axChildIndex = axChildIndex ?? key.instanceIndex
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
        case .nicheGrid: return L10n.t("Niche 方格", "Niche Grid")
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

public enum AppAppearanceMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark

    public var displayName: String {
        switch self {
        case .system: return L10n.t("跟随系统", "System")
        case .light: return L10n.t("浅色", "Light")
        case .dark: return L10n.t("深色", "Dark")
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = AppAppearanceMode(rawValue: raw) ?? .system
    }
}

public enum GlassThemeStyle: String, Codable, CaseIterable, Sendable {
    case auto
    case clear
    case glass
    case tinted

    public var displayName: String {
        switch self {
        case .auto: return L10n.t("跟随系统", "System")
        case .clear: return L10n.t("纸感", "Paper")
        case .glass: return L10n.t("玻璃", "Glass")
        case .tinted: return L10n.t("纯色", "Solid")
        }
    }

    public var shortCaption: String {
        switch self {
        case .auto: return L10n.t("随系统透明度 4 档阶梯自适应", "4-Step System Adaptive Frost")
        case .clear: return L10n.t("温润宣纸 / 暖胡桃炭棕，克制耐看", "Warm Parchment & Walnut Paper")
        case .glass: return L10n.t("轻雾高透玻璃，保留清晰度下限", "Airy Translucent Glass")
        case .tinted: return L10n.t("零透影极简实色，专注清晰", "Minimalist Opaque Solid Card")
        }
    }

    public var symbolName: String {
        switch self {
        case .auto: return "sparkles"
        case .clear: return "doc.plaintext"
        case .glass: return "drop.halffull"
        case .tinted: return "square.fill"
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

/// Horizontal & vertical spacing density for grid icons inside the Niche alcove.
public enum IconSpacingStyle: String, Codable, CaseIterable, Sendable {
    case tight
    case compact
    case standard

    public var displayName: String {
        switch self {
        case .tight: return L10n.t("紧贴", "Tight")
        case .compact: return L10n.t("紧凑", "Compact")
        case .standard: return L10n.t("标准", "Standard")
        }
    }

    public var tileWidth: CGFloat {
        switch self {
        case .tight: return 35
        case .compact: return 40
        case .standard: return 46
        }
    }

    public var tileHeight: CGFloat {
        switch self {
        case .tight: return 32
        case .compact: return 34
        case .standard: return 36
        }
    }

    public var gridGap: CGFloat {
        switch self {
        case .tight: return 2
        case .compact: return 4
        case .standard: return 6
        }
    }

    public var rowGap: CGFloat {
        switch self {
        case .tight: return 2
        case .compact: return 2
        case .standard: return 3
        }
    }

    public var tileCornerRadius: CGFloat {
        switch self {
        case .tight: return 9
        case .compact: return 10
        case .standard: return 11
        }
    }
}

/// Physical scroll direction preference for the top menu bar scroll gesture.
public enum ScrollGestureDirection: String, Codable, CaseIterable, Sendable {
    case downToOpen
    case upToOpen

    public var displayName: String {
        switch self {
        case .downToOpen: return L10n.t("下滑展开", "Scroll Down")
        case .upToOpen: return L10n.t("上滑展开", "Scroll Up")
        }
    }
}

/// Download source strategy for in-app update packages.
public enum UpdateDownloadSource: String, Codable, CaseIterable, Sendable {
    case auto
    case chinaMirror
    case githubDirect

    public var displayName: String {
        switch self {
        case .auto: return L10n.t("自动加速", "Auto")
        case .chinaMirror: return L10n.t("国内镜像", "China Mirror")
        case .githubDirect: return L10n.t("GitHub 官方", "GitHub")
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = UpdateDownloadSource(rawValue: raw) ?? .auto
    }
}

/// Feature-bound permission prompt displayed at the top of the Niche panel ONLY when either:
/// - a core capability lacks its required permission, OR
/// - an optional feature is explicitly turned ON while its bound permission is missing.
public enum PanelPermissionNotice: Equatable, Sendable {
    case accessibility
    case nativeHide
    case liveActivityConfig

    public var bannerText: String {
        switch self {
        case .accessibility:
            return L10n.t("点击图标需辅助功能权限", "Accessibility required for clicks")
        case .nativeHide:
            return L10n.t("隐藏图标需选择配置文件授权", "Select preferences file for Native Hide")
        case .liveActivityConfig:
            return L10n.t("隐藏实时活动胶囊需授权配置文件", "Grant config file to hide Live Activity")
        }
    }

    public static func highestPriority(
        isAccessibilityTrusted: Bool,
        needsNativeHide: Bool,
        isLiveActivitySupported: Bool,
        hideLiveActivityEnabled: Bool,
        hasLiveActivityAccess: Bool
    ) -> PanelPermissionNotice? {
        if !isAccessibilityTrusted {
            return .accessibility
        }
        if needsNativeHide {
            return .nativeHide
        }
        if hideLiveActivityEnabled && isLiveActivitySupported && !hasLiveActivityAccess {
            return .liveActivityConfig
        }
        return nil
    }
}

/// Policy for handling brand-new third-party menu bar apps discovered for the first time.
public enum NewAppPolicy: String, Codable, CaseIterable, Sendable {
    case keepInMenuBar
    case autoTuckToDefaultGroup

    public var displayName: String {
        switch self {
        case .keepInMenuBar: return L10n.t("保留在顶栏", "Keep in Bar")
        case .autoTuckToDefaultGroup: return L10n.t("自动收入默认组", "Auto-Tuck")
        }
    }
}

public struct NicheSettings: Codable, Equatable, Sendable {
    public var showAppNames: Bool
    public var gridColumns: Int
    public var gridColumnMode: GridColumnLayoutMode
    public var iconSpacing: IconSpacingStyle
    public var hoverTriggerEnabled: Bool
    public var hoverOpenDelayMs: Int
    public var scrollGestureEnabled: Bool
    public var scrollGestureDirection: ScrollGestureDirection
    public var cmdDragAutoOpenEnabled: Bool
    public var autoCloseAfterClick: Bool
    public var showInputSourceModule: Bool
    public var inputSourceIconOnly: Bool
    public var showMainBarDrawerInAlcove: Bool
    public var showDockBadges: Bool
    public var showTriggerBadgeDot: Bool
    public var hideProtectionOverrideLiveActivity: Bool
    public var hideProtectionOverrideFallbackIcon: Bool
    public var newAppPolicy: NewAppPolicy
    public var appearanceMode: AppAppearanceMode
    public var glassTheme: GlassThemeStyle
    public var panelBorderEnabled: Bool
    public var panelShadowEnabled: Bool
    public var reduceMotion: Bool
    public var compactSettingsUI: Bool
    public var minimalSettingsIcons: Bool
    public var launchAtLogin: Bool
    public var autoUpdateEnabled: Bool
    public var updateDownloadSource: UpdateDownloadSource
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
        iconSpacing: IconSpacingStyle = .standard,
        hoverTriggerEnabled: Bool = true,
        hoverOpenDelayMs: Int = 400,
        scrollGestureEnabled: Bool = true,
        scrollGestureDirection: ScrollGestureDirection = .downToOpen,
        cmdDragAutoOpenEnabled: Bool = true,
        autoCloseAfterClick: Bool = true,
        showInputSourceModule: Bool = true,
        inputSourceIconOnly: Bool = false,
        showMainBarDrawerInAlcove: Bool = true,
        showDockBadges: Bool = true,
        showTriggerBadgeDot: Bool = true,
        hideProtectionOverrideLiveActivity: Bool = false,
        hideProtectionOverrideFallbackIcon: Bool = false,
        newAppPolicy: NewAppPolicy = .keepInMenuBar,
        appearanceMode: AppAppearanceMode = .system,
        glassTheme: GlassThemeStyle = .auto,
        panelBorderEnabled: Bool = false,
        panelShadowEnabled: Bool = true,
        reduceMotion: Bool = false,
        compactSettingsUI: Bool = false,
        minimalSettingsIcons: Bool = false,
        launchAtLogin: Bool = false,
        autoUpdateEnabled: Bool = true,
        updateDownloadSource: UpdateDownloadSource = .auto,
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
        self.iconSpacing = iconSpacing
        self.hoverTriggerEnabled = hoverTriggerEnabled
        self.hoverOpenDelayMs = min(max(hoverOpenDelayMs, 200), 900)
        self.scrollGestureEnabled = scrollGestureEnabled
        self.scrollGestureDirection = scrollGestureDirection
        self.cmdDragAutoOpenEnabled = cmdDragAutoOpenEnabled
        self.autoCloseAfterClick = autoCloseAfterClick
        self.showInputSourceModule = showInputSourceModule
        self.inputSourceIconOnly = inputSourceIconOnly
        self.showMainBarDrawerInAlcove = showMainBarDrawerInAlcove
        self.showDockBadges = showDockBadges
        self.showTriggerBadgeDot = showTriggerBadgeDot
        self.hideProtectionOverrideLiveActivity = hideProtectionOverrideLiveActivity
        self.hideProtectionOverrideFallbackIcon = hideProtectionOverrideFallbackIcon
        self.newAppPolicy = newAppPolicy
        self.appearanceMode = appearanceMode
        self.glassTheme = glassTheme
        // Hairline border and soft drop shadow are mutually exclusive (shadow obscures the 0.5pt border).
        if panelBorderEnabled && panelShadowEnabled {
            self.panelBorderEnabled = false
            self.panelShadowEnabled = true
        } else {
            self.panelBorderEnabled = panelBorderEnabled
            self.panelShadowEnabled = panelShadowEnabled
        }
        self.reduceMotion = reduceMotion
        self.compactSettingsUI = compactSettingsUI
        self.minimalSettingsIcons = minimalSettingsIcons
        self.launchAtLogin = launchAtLogin
        self.autoUpdateEnabled = autoUpdateEnabled
        self.updateDownloadSource = updateDownloadSource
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
        iconSpacing = (try? c.decodeIfPresent(IconSpacingStyle.self, forKey: .iconSpacing)) ?? .standard
        hoverTriggerEnabled = try c.decodeIfPresent(Bool.self, forKey: .hoverTriggerEnabled) ?? true
        hoverOpenDelayMs = min(max(try c.decodeIfPresent(Int.self, forKey: .hoverOpenDelayMs) ?? 400, 200), 900)
        scrollGestureEnabled = try c.decodeIfPresent(Bool.self, forKey: .scrollGestureEnabled) ?? true
        scrollGestureDirection = (try? c.decodeIfPresent(ScrollGestureDirection.self, forKey: .scrollGestureDirection)) ?? .downToOpen
        cmdDragAutoOpenEnabled = try c.decodeIfPresent(Bool.self, forKey: .cmdDragAutoOpenEnabled) ?? true
        autoCloseAfterClick = try c.decodeIfPresent(Bool.self, forKey: .autoCloseAfterClick) ?? true
        showInputSourceModule = try c.decodeIfPresent(Bool.self, forKey: .showInputSourceModule) ?? true
        inputSourceIconOnly = try c.decodeIfPresent(Bool.self, forKey: .inputSourceIconOnly) ?? false
        showMainBarDrawerInAlcove = try c.decodeIfPresent(Bool.self, forKey: .showMainBarDrawerInAlcove) ?? true
        showDockBadges = try c.decodeIfPresent(Bool.self, forKey: .showDockBadges) ?? true
        showTriggerBadgeDot = try c.decodeIfPresent(Bool.self, forKey: .showTriggerBadgeDot) ?? true
        hideProtectionOverrideLiveActivity = try c.decodeIfPresent(Bool.self, forKey: .hideProtectionOverrideLiveActivity) ?? false
        hideProtectionOverrideFallbackIcon = try c.decodeIfPresent(Bool.self, forKey: .hideProtectionOverrideFallbackIcon) ?? false
        newAppPolicy = (try? c.decodeIfPresent(NewAppPolicy.self, forKey: .newAppPolicy)) ?? .keepInMenuBar
        appearanceMode = (try? c.decodeIfPresent(AppAppearanceMode.self, forKey: .appearanceMode)) ?? .system
        glassTheme = (try? c.decodeIfPresent(GlassThemeStyle.self, forKey: .glassTheme)) ?? .auto
        let decodedBorder = try c.decodeIfPresent(Bool.self, forKey: .panelBorderEnabled) ?? false
        let decodedShadow = try c.decodeIfPresent(Bool.self, forKey: .panelShadowEnabled) ?? true
        if decodedBorder && decodedShadow {
            panelBorderEnabled = false
            panelShadowEnabled = true
        } else {
            panelBorderEnabled = decodedBorder
            panelShadowEnabled = decodedShadow
        }
        reduceMotion = try c.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? false
        compactSettingsUI = try c.decodeIfPresent(Bool.self, forKey: .compactSettingsUI) ?? false
        minimalSettingsIcons = try c.decodeIfPresent(Bool.self, forKey: .minimalSettingsIcons) ?? false
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        autoUpdateEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoUpdateEnabled) ?? true
        updateDownloadSource = (try? c.decodeIfPresent(UpdateDownloadSource.self, forKey: .updateDownloadSource)) ?? .auto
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
    public var knownDiscoveredBundleIDs: [String]
    public var ignoredBundleIDs: [String]
    public var settings: NicheSettings

    public init(
        schemaVersion: Int = NicheLayoutDocument.currentSchemaVersion,
        groups: [NicheGroup] = [
            NicheGroup(name: "Niche收纳"),
            NicheGroup(name: "常驻后台")
        ],
        pinnedMainBarKeys: [String] = [],
        knownDiscoveredBundleIDs: [String] = [],
        ignoredBundleIDs: [String] = [],
        settings: NicheSettings = NicheSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.groups = groups.isEmpty ? [NicheGroup(name: "Niche收纳")] : groups
        self.pinnedMainBarKeys = pinnedMainBarKeys
        self.knownDiscoveredBundleIDs = knownDiscoveredBundleIDs
        self.ignoredBundleIDs = ignoredBundleIDs
        self.settings = settings
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        let decodedGroups = try c.decodeIfPresent([NicheGroup].self, forKey: .groups) ?? []
        groups = decodedGroups.isEmpty ? [NicheGroup(name: "Niche收纳")] : decodedGroups
        pinnedMainBarKeys = try c.decodeIfPresent([String].self, forKey: .pinnedMainBarKeys) ?? []
        knownDiscoveredBundleIDs = try c.decodeIfPresent([String].self, forKey: .knownDiscoveredBundleIDs) ?? []
        ignoredBundleIDs = try c.decodeIfPresent([String].self, forKey: .ignoredBundleIDs) ?? []
        settings = try c.decodeIfPresent(NicheSettings.self, forKey: .settings) ?? NicheSettings()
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
    public let popupWindowID: CGWindowID?
    public let popupLayer: Int?
    public let popupOwnerPID: pid_t?

    public init(
        itemID: String,
        method: String,
        success: Bool,
        latencyMs: Double,
        detail: String,
        popupWindowID: CGWindowID? = nil,
        popupLayer: Int? = nil,
        popupOwnerPID: pid_t? = nil
    ) {
        self.itemID = itemID
        self.method = method
        self.success = success
        self.latencyMs = latencyMs
        self.detail = detail
        self.popupWindowID = popupWindowID
        self.popupLayer = popupLayer
        self.popupOwnerPID = popupOwnerPID
    }
}
