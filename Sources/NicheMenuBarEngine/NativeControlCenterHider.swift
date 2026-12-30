import AppKit
import CoreFoundation
import Foundation
import NicheCore
import Security

/// macOS 27 native per-app menu bar hider modeled after Apple's "Allow in the Menu Bar" pipeline
/// (`group.com.apple.controlcenter.plist` -> `trackedApplications` -> `isAllowed`).
///
/// Highlights:
/// - **First-class Single-File Security-Scoped Bookmark** (`NSOpenPanel` pointed straight at
///   `group.com.apple.controlcenter.plist`) with automatic stale-bookmark refresh — ZERO Full Disk Access needed!
/// - **Self-Protection Shield**: Automatically strips Niche's own `adhocBinary` if macOS responsible-process
///   attribution placed it under a parent IDE/Terminal (`Antigravity`, `Terminal`, `Codex`) and guarantees
///   `dev.niche.app` always stays `isAllowed = true`.
/// - **Target Identity Repair**: Ensures target `menuItemLocations` includes its own `bundle` AND (for ad-hoc
///   signed apps) its live `executableURL` so `ChatGPT`, `Antigravity`, `SemiDone`, `Maccy`, etc. always hide cleanly.
@MainActor
public final class NativeControlCenterHider {
    public enum AccessMethod: Equatable, Sendable {
        case none
        case securityScopedBookmark
        case fullDiskAccess
    }

    private static let bookmarkDefaultsKey = "dev.niche.controlCenterPlistBookmark"

    public static let controlCenterDomainPath: String = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter")
            .path
    }()

    public static let plistURL: URL = {
        URL(fileURLWithPath: controlCenterDomainPath + ".plist")
    }()

    /// Security-scoped URL bookmark granted by the user via native `NSOpenPanel` (zero Full Disk Access!).
    private var scopedURL: URL?

    /// Cached ad-hoc signature probe per executable URL path so repeated toggles never re-verify codesign.
    private var adhocSignCache: [String: Bool] = [:]

    public init() {
        restoreSecurityScopedBookmarkIfPresent()
    }

    private static func isTargetControlCenterPlist(_ url: URL) -> Bool {
        url.resolvingSymlinksInPath().standardizedFileURL
            == Self.plistURL.resolvingSymlinksInPath().standardizedFileURL
    }

    /// Reports the active sanctioned access path (`securityScopedBookmark` preferred over `fullDiskAccess`).
    public var accessMethod: AccessMethod {
        if let scopedURL, Self.isTargetControlCenterPlist(scopedURL) {
            let started = scopedURL.startAccessingSecurityScopedResource()
            defer { if started { scopedURL.stopAccessingSecurityScopedResource() } }
            if (try? Data(contentsOf: scopedURL)) != nil {
                return .securityScopedBookmark
            }
        }
        if (try? Data(contentsOf: Self.plistURL)) != nil {
            return .fullDiskAccess
        }
        return .none
    }

    /// True if Niche currently has sanctioned read/write access to `group.com.apple.controlcenter.plist`
    /// (via single-file security-scoped bookmark or Full Disk Access).
    public var hasAccess: Bool {
        accessMethod != .none
    }

    public static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Prompts the user with Apple's native `NSOpenPanel` pre-navigated directly to
    /// `group.com.apple.controlcenter.plist`, granting minimal single-file access without Full Disk Access!
    @discardableResult
    public func requestScopedFileAccessViaOpenPanel() -> Bool {
        let panel = NSOpenPanel()
        panel.title = L10n.t("选择菜单栏配置文件（免完全磁盘访问）", "Select Menu Bar Preferences File (No Full Disk Access Needed)")
        panel.message = L10n.t(
            "仅授权读取这单个文件（group.com.apple.controlcenter.plist），即可启用 macOS 27 原生零打扰隐藏，无需开放完全磁盘访问权限。",
            "Grant access only to this single file (group.com.apple.controlcenter.plist) to enable native macOS 27 hiding — no Full Disk Access required."
        )
        panel.prompt = L10n.t("仅授权此文件", "Grant File Access")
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
        guard Self.isTargetControlCenterPlist(chosen) else {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.t("未选中正确的配置文件", "Wrong File Selected")
            alert.informativeText = L10n.t(
                "请选择「group.com.apple.controlcenter.plist」，以仅授权单文件原生隐藏权限。",
                "Please select “group.com.apple.controlcenter.plist” to authorize single-file native hiding."
            )
            alert.addButton(withTitle: L10n.t("好", "OK"))
            alert.runModal()
            return false
        }
        persistBookmark(for: chosen)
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

    /// Proactively heals `group.com.apple.controlcenter.plist` on startup so Niche's own icon can
    /// NEVER stay hidden if macOS attributed an ad-hoc build of Niche to a parent IDE or Terminal.
    @discardableResult
    public func ensureSelfVisible() -> Bool {
        guard hasAccess else { return false }
        let targetURL = activeFileURL()
        let started = (targetURL == scopedURL) ? (scopedURL?.startAccessingSecurityScopedResource() ?? false) : false
        defer { if started { scopedURL?.stopAccessingSecurityScopedResource() } }

        let selfBid = Bundle.main.bundleIdentifier ?? "dev.niche.app"
        let selfExecs = selfAdhocExecutableURLs()
        guard let currentTracked = currentTrackedApplicationsValue(fileURL: targetURL) else {
            return false
        }
        do {
            guard let sanitized = try ControlCenterPlistCodec.sanitizedSelfProtectionData(
                existingValue: currentTracked,
                selfBundleID: selfBid,
                selfExecutableURLs: selfExecs
            ) else {
                return true
            }
            return commitTrackedApplicationsData(sanitized, fileURL: targetURL)
        } catch {
            return false
        }
    }

    /// Toggles an app's native macOS 27 menu bar visibility (`isAllowed`) with ZERO mouse dragging
    /// and ZERO overflow chevron. Automatically resolves embedded helper apps, repairs missing
    /// `bundle` / live ad-hoc `adhocBinary` locations, and guards Niche itself against self-hiding.
    @discardableResult
    public func setAllowed(
        _ allowed: Bool,
        forBundleID bundleID: String,
        appPath: String? = nil,
        executableURL: URL? = nil
    ) -> Bool {
        let selfBid = Bundle.main.bundleIdentifier ?? "dev.niche.app"
        guard !bundleID.isEmpty, bundleID != selfBid else { return false }

        let targetURL = activeFileURL()
        let startedScope = (targetURL == scopedURL) ? (scopedURL?.startAccessingSecurityScopedResource() ?? false) : false
        defer {
            if startedScope { scopedURL?.stopAccessingSecurityScopedResource() }
        }

        guard let currentTracked = currentTrackedApplicationsValue(fileURL: targetURL) else {
            return false
        }

        let fallbackPrimary = ControlCenterPlistCodec.enclosingAppInfo(forAppPath: appPath)?.bundleID
        let targetAdhocExec = resolveAdhocExecutableURLString(
            bundleID: bundleID,
            appPath: appPath,
            explicitExecutableURL: executableURL
        )
        let selfExecs = selfAdhocExecutableURLs()

        guard let updatedInnerData = try? ControlCenterPlistCodec.updatedTrackedApplicationsData(
            existingValue: currentTracked,
            bundleID: bundleID,
            isAllowed: allowed,
            fallbackPrimaryBundleID: fallbackPrimary,
            targetExecutableURL: targetAdhocExec,
            protectSelfBundleID: selfBid,
            protectSelfExecutableURLs: selfExecs
        ) else {
            return false
        }

        return commitTrackedApplicationsData(updatedInnerData, fileURL: targetURL)
    }

    /// Fast, zero-subprocess Security.framework check determining whether `executableURL` is ad-hoc signed.
    public func isAdhocSigned(_ executableURL: URL) -> Bool {
        let path = executableURL.standardizedFileURL.path
        if let cached = adhocSignCache[path] { return cached }
        let result = Self.checkIsAdhocSigned(executableURL)
        adhocSignCache[path] = result
        return result
    }

    public nonisolated static func checkIsAdhocSigned(_ url: URL) -> Bool {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode) == errSecSuccess,
              let code = staticCode else {
            return false
        }
        var infoCF: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &infoCF) == errSecSuccess,
              let info = infoCF as? [String: Any] else {
            return false
        }
        if let flags = info[kSecCodeInfoFlags as String] as? UInt32 {
            // kSecCodeSignatureAdhoc == 0x0002
            if (flags & SecCodeSignatureFlags.adhoc.rawValue) != 0 {
                return true
            }
        }
        // Ad-hoc binaries also carry no TeamIdentifier
        let team = info[kSecCodeInfoTeamIdentifier as String] as? String
        let certs = info[kSecCodeInfoCertificates as String] as? [Any]
        return (team == nil || team?.isEmpty == true) && (certs == nil || certs?.isEmpty == true)
    }

    private func selfAdhocExecutableURLs() -> [String] {
        guard let exec = Bundle.main.executableURL else { return [] }
        return isAdhocSigned(exec) ? [exec.standardizedFileURL.absoluteString] : []
    }

    private func resolveAdhocExecutableURLString(
        bundleID: String,
        appPath: String?,
        explicitExecutableURL: URL?
    ) -> String? {
        let candidateExec: URL? = {
            if let explicitExecutableURL { return explicitExecutableURL }
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
               let exec = running.executableURL {
                return exec
            }
            if let appPath, let bundle = Bundle(path: appPath), let exec = bundle.executableURL {
                return exec
            }
            return nil
        }()
        guard let exec = candidateExec, isAdhocSigned(exec) else { return nil }
        return exec.standardizedFileURL.absoluteString
    }

    private func liveTrackedApplicationsValue() -> Any? {
        let domain = Self.controlCenterDomainPath as CFString
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesCopyValue("trackedApplications" as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private func currentTrackedApplicationsValue(fileURL: URL? = nil) -> Any? {
        if let cfVal = liveTrackedApplicationsValue() {
            return cfVal
        }
        let targetURL = fileURL ?? activeFileURL()
        if let diskData = try? Data(contentsOf: targetURL),
           let root = try? PropertyListSerialization.propertyList(from: diskData, options: [], format: nil) as? [String: Any] {
            return root["trackedApplications"]
        }
        return nil
    }

    @discardableResult
    private func commitTrackedApplicationsData(_ updatedInnerData: Data, fileURL: URL? = nil) -> Bool {
        let domain = Self.controlCenterDomainPath as CFString
        let key = "trackedApplications" as CFString
        let targetURL = fileURL ?? activeFileURL()

        CFPreferencesSetValue(key, updatedInnerData as CFData, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let synced = CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)

        if !synced {
            do {
                let diskData = try Data(contentsOf: targetURL)
                guard var root = try PropertyListSerialization.propertyList(
                    from: diskData,
                    options: [],
                    format: nil
                ) as? [String: Any] else {
                    return false
                }
                root["trackedApplications"] = updatedInnerData
                let updatedRoot = try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
                do {
                    try updatedRoot.write(to: targetURL, options: .atomic)
                } catch {
                    // Single-file security-scoped bookmarks authorize writing the target file directly
                    // but may not grant create/rename rights in its parent Group Container directory.
                    try updatedRoot.write(to: targetURL, options: [])
                }
            } catch {
                return false
            }
            _ = CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        }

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

    private func persistBookmark(for url: URL) {
        if let bookmark = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(bookmark, forKey: Self.bookmarkDefaultsKey)
        }
    }

    private func restoreSecurityScopedBookmarkIfPresent() {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkDefaultsKey) else {
            return
        }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else {
            return
        }
        guard Self.isTargetControlCenterPlist(url) else {
            UserDefaults.standard.removeObject(forKey: Self.bookmarkDefaultsKey)
            return
        }
        scopedURL = url
        // Silently refresh stale bookmarks (CapyBar ListFileAccess pattern) so upgrades/reboots never drop access.
        if stale {
            let started = url.startAccessingSecurityScopedResource()
            defer { if started { url.stopAccessingSecurityScopedResource() } }
            persistBookmark(for: url)
        }
    }
}
