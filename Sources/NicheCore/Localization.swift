import Foundation

/// User-selectable in-app display language (supports instant live switching without relaunch).
public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system
    case zhHans
    case en

    public var displayName: String {
        switch self {
        case .system: return L10n.t("跟随系统", "Follow System")
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

/// Zero-bloat, thread-safe bilingual (`zh-Hans` / `en`) localization helper for Pure AppKit Niche.
/// Works identically across bundled `.app`, `swift run`, and `swift test` without external bundle lookup pitfalls.
public enum L10n {
    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var language: AppLanguage = .system
    }

    private static let state = State()

    public static var currentLanguage: AppLanguage {
        state.lock.lock()
        defer { state.lock.unlock() }
        return state.language
    }

    public static func setLanguage(_ language: AppLanguage) {
        state.lock.lock()
        state.language = language
        state.lock.unlock()
    }

    /// True when the active interface language resolves to Chinese (`zh-*`), false for English.
    public static var isChinese: Bool {
        switch currentLanguage {
        case .zhHans:
            return true
        case .en:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("zh")
        }
    }

    /// Returns the localized string for the active language (`zh` for Chinese, `en` for English).
    @inline(__always)
    public static func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }

    /// Maps the default built-in group names seamlessly when the user switches languages,
    /// while preserving any custom user-renamed group names verbatim.
    public static func displayGroupName(_ storedName: String) -> String {
        if storedName == "Niche收纳" || storedName == "壁龛收纳" || storedName == "Niche" || storedName == "Alcove" {
            return t("Niche收纳", "Niche")
        }
        if storedName == "常驻后台" || storedName == "Background" {
            return t("常驻后台", "Background")
        }
        return storedName
    }
}
