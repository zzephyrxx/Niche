import AppKit
import CoreFoundation
import Foundation
import NicheCore

/// macOS 27 native per-app menu bar hider modeled after Apple's "Allow in the Menu Bar" pipeline
/// (`group.com.apple.controlcenter.plist` -> `trackedApplications` -> `isAllowed`).
///
/// Benefits over legacy spacer-pushing:
/// - ZERO mouse cursor movement / hijacking
/// - ZERO menu bar expand/collapse flashing
/// - ZERO macOS 27 `»` (`menu-bar-overflow-indicator`) double arrow
/// - Requires user-granted Full Disk Access (standard macOS System Settings toggle).
@MainActor
public final class NativeControlCenterHider {
    public static let controlCenterDomainPath: String = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter")
            .path
    }()

    public static let plistURL: URL = {
        URL(fileURLWithPath: controlCenterDomainPath + ".plist")
    }()

    /// Security-scoped URL bookmark if user explicitly granted file access via NSOpenPanel.
    private var scopedURL: URL?

    public init() {
        restoreSecurityScopedBookmarkIfPresent()
    }

    /// True if Niche currently has sanctioned read/write access to `group.com.apple.controlcenter.plist`
    /// (via Full Disk Access or user-selected security-scoped bookmark).
    public var hasAccess: Bool {
        if let scopedURL {
            let started = scopedURL.startAccessingSecurityScopedResource()
            defer { if started { scopedURL.stopAccessingSecurityScopedResource() } }
            if (try? Data(contentsOf: scopedURL)) != nil {
                return true
            }
        }
        return (try? Data(contentsOf: Self.plistURL)) != nil
    }

    public static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Prompts the user with Apple's native NSOpenPanel pointed straight at `group.com.apple.controlcenter.plist`
    /// so they can grant targeted file-level access even without granting Full Disk Access.
    @discardableResult
    public func requestScopedFileAccessViaOpenPanel() -> Bool {
        let panel = NSOpenPanel()
        panel.title = L10n.t("授权 Niche 访问 macOS 27 原生菜单栏配置", "Grant Niche Access to macOS 27 Menu Bar Preferences")
        panel.message = L10n.t(
            "请选择 group.com.apple.controlcenter.plist 以启用零鼠标模拟、无双箭头的原生隐藏功能。",
            "Select group.com.apple.controlcenter.plist to enable native zero-drag menu bar hiding."
        )
        panel.prompt = L10n.t("授权此文件", "Grant Access")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = Self.plistURL.deletingLastPathComponent()
        panel.nameFieldStringValue = Self.plistURL.lastPathComponent

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let chosen = panel.url else {
            return false
        }
        if let bookmark = try? chosen.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(bookmark, forKey: "dev.niche.controlCenterPlistBookmark")
        }
        scopedURL = chosen
        return hasAccess
    }

    public func isBundleAllowed(_ bundleID: String) -> Bool? {
        if let raw = liveTrackedApplicationsValue() {
            return ControlCenterPlistCodec.isAllowed(bundleID: bundleID, inTrackedValue: raw)
        }
        guard let data = readPlistData() else { return nil }
        return ControlCenterPlistCodec.isAllowed(bundleID: bundleID, inPlistData: data)
    }

    public func hiddenBundleIDs() -> Set<String> {
        if let raw = liveTrackedApplicationsValue() {
            return ControlCenterPlistCodec.hiddenBundleIDs(inTrackedValue: raw)
        }
        guard let data = readPlistData() else { return [] }
        return ControlCenterPlistCodec.hiddenBundleIDs(inPlistData: data)
    }

    /// Returns structured Control Center tracked-application records (including parent↔helper `menuItemLocations`).
    public func trackedRecords() -> [ControlCenterPlistCodec.TrackedAppRecord] {
        if let raw = liveTrackedApplicationsValue() {
            return ControlCenterPlistCodec.trackedRecords(inTrackedValue: raw)
        }
        guard let data = readPlistData() else { return [] }
        return ControlCenterPlistCodec.trackedRecords(inPlistData: data)
    }

    /// Returns related bundle IDs (e.g. `com.google.GeminiMacOS` <-> `com.google.GeminiMacOS.launcher`)
    /// combining Control Center `menuItemLocations` with enclosing `.app` bundle inspection.
    public func relatedBundleIDs(for bundleID: String, appPath: String? = nil) -> [String] {
        var result: [String] = []
        var seen = Set<String>([bundleID])
        func appendUnique(_ bid: String) {
            guard !bid.isEmpty, seen.insert(bid).inserted else { return }
            result.append(bid)
        }
        if let raw = liveTrackedApplicationsValue() {
            for bid in ControlCenterPlistCodec.relatedBundleIDs(for: bundleID, inTrackedValue: raw) {
                appendUnique(bid)
            }
        } else if let data = readPlistData() {
            for rec in ControlCenterPlistCodec.trackedRecords(inPlistData: data) where rec.matches(bundleID: bundleID) {
                for helper in rec.menuItemBundleIDs { appendUnique(helper) }
                appendUnique(rec.primaryBundleID)
            }
        }
        if let parent = ControlCenterPlistCodec.enclosingAppInfo(forAppPath: appPath)?.bundleID {
            appendUnique(parent)
        }
        return result
    }

    /// Returns bundle IDs tracked by macOS 27 Control Center as allowed (visible) on the main menu bar.
    public func allowedBundleIDs() -> Set<String> {
        if let raw = liveTrackedApplicationsValue() {
            return ControlCenterPlistCodec.allowedBundleIDs(inTrackedValue: raw)
        }
        guard let data = readPlistData() else { return [] }
        return ControlCenterPlistCodec.allowedBundleIDs(inPlistData: data)
    }

    private func liveTrackedApplicationsValue() -> Any? {
        let domain = Self.controlCenterDomainPath as CFString
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesCopyValue("trackedApplications" as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    /// Toggles an app's native macOS 27 menu bar visibility (`isAllowed`) with ZERO mouse dragging
    /// and ZERO overflow chevron. Automatically resolves embedded helper apps (e.g. `GeminiAppLauncher`,
    /// `Orca Menu Bar`, `wpscloudsvr`) onto their enclosing Control Center parent entry.
    @discardableResult
    public func setAllowed(_ allowed: Bool, forBundleID bundleID: String, appPath: String? = nil) -> Bool {
        guard !bundleID.isEmpty, bundleID != Bundle.main.bundleIdentifier else { return false }
        let targetURL = activeFileURL()
        let startedScope = (targetURL == scopedURL) ? (scopedURL?.startAccessingSecurityScopedResource() ?? false) : false
        defer {
            if startedScope { scopedURL?.stopAccessingSecurityScopedResource() }
        }

        let domain = Self.controlCenterDomainPath as CFString
        let key = "trackedApplications" as CFString
        let fallbackPrimary = ControlCenterPlistCodec.enclosingAppInfo(forAppPath: appPath)?.bundleID

        // 1. Prefer live cfprefsd value; fall back to on-disk plist bytes
        let currentTracked: Any?
        if let cfVal = liveTrackedApplicationsValue() {
            currentTracked = cfVal
        } else if let diskData = try? Data(contentsOf: targetURL),
                  let root = try? PropertyListSerialization.propertyList(from: diskData, options: [], format: nil) as? [String: Any] {
            currentTracked = root["trackedApplications"]
        } else {
            return false
        }

        guard let updatedInnerData = try? ControlCenterPlistCodec.updatedTrackedApplicationsData(
            existingValue: currentTracked,
            bundleID: bundleID,
            isAllowed: allowed,
            fallbackPrimaryBundleID: fallbackPrimary
        ) else {
            return false
        }

        // 2. Push through CFPreferences so cfprefsd broadcasts live to ControlCenter & MenuBarAgent
        CFPreferencesSetValue(key, updatedInnerData as CFData, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let synced = CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)

        // 3. Also persist atomically if file is writable and cfprefsd didn't sync directly
        if !synced {
            do {
                let diskData = try Data(contentsOf: targetURL)
                let updated = try ControlCenterPlistCodec.updatingRootPlistData(
                    diskData,
                    bundleID: bundleID,
                    isAllowed: allowed,
                    fallbackPrimaryBundleID: fallbackPrimary
                )
                try updated.write(to: targetURL, options: .atomic)
            } catch {
                return false
            }
            _ = CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        }

        // Notify listeners observing ControlCenter/MenuBarAgent preference changes
        let darwin = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(
            darwin,
            CFNotificationName("com.apple.controlcenter.trackedApplicationsChanged" as CFString),
            nil,
            nil,
            true
        )
        return true
    }

    private func activeFileURL() -> URL {
        scopedURL ?? Self.plistURL
    }

    private func readPlistData() -> Data? {
        let url = activeFileURL()
        let started = (url == scopedURL) ? (scopedURL?.startAccessingSecurityScopedResource() ?? false) : false
        defer { if started { scopedURL?.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }

    private func restoreSecurityScopedBookmarkIfPresent() {
        guard let data = UserDefaults.standard.data(forKey: "dev.niche.controlCenterPlistBookmark") else {
            return
        }
        var stale = false
        if let url = try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) {
            scopedURL = url
        }
    }
}
