import Foundation

/// Per-`(bundleID, appVersion, rightClick)` persistent learning table modeled after Thaw 3's
/// `LearnedOpenMethods.swift`.
///
/// Remembers which invocation tier works reliably for each app version so Niche:
/// 1. Keeps 80%+ of left-clicks on zero-cursor AX tiers (`axMirror` / `axInPlace` / `revealAndPress`).
/// 2. Only escalates an app to `revealAndClick` after **2 consecutive confirmations** (preventing a
///    single transient stall from permanently downgrading an app to synthetic mouse clicks).
/// 3. Immediately blacklists `AXPress` if an app exits/crashes right after receiving an AX press.
/// 4. Automatically invalidates learned records when the target app's bundle version changes.
@MainActor
public final class LearnedOpenMethods {
    public enum Method: String, Codable, Equatable, Sendable {
        case axMirror
        case axInPlace
        case revealAndPress
        case revealAndClick
    }

    public struct Record: Codable, Equatable, Sendable {
        public var appVersion: String
        public var preferredMethod: Method
        public var consecutiveClickEscalations: Int
        public var axPressBlacklisted: Bool
        public var keepRevealedUntilDismissal: Bool
        public var updatedAt: Date

        public init(
            appVersion: String,
            preferredMethod: Method,
            consecutiveClickEscalations: Int = 0,
            axPressBlacklisted: Bool = false,
            keepRevealedUntilDismissal: Bool = false,
            updatedAt: Date = Date()
        ) {
            self.appVersion = appVersion
            self.preferredMethod = preferredMethod
            self.consecutiveClickEscalations = consecutiveClickEscalations
            self.axPressBlacklisted = axPressBlacklisted
            self.keepRevealedUntilDismissal = keepRevealedUntilDismissal
            self.updatedAt = updatedAt
        }
    }

    private struct Document: Codable {
        static let currentSchemaVersion = 2
        var schemaVersion: Int = Document.currentSchemaVersion
        var records: [String: Record] = [:]
    }

    public let storageURL: URL
    private var doc: Document

    public init(storageURL: URL? = nil) {
        let url = storageURL ?? Self.defaultStorageURL()
        self.storageURL = url
        self.doc = Self.load(from: url) ?? Document()
    }

    public static func defaultStorageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Niche", isDirectory: true).appendingPathComponent("learned_open_methods.json")
    }

    /// Reads the target app's version string (`CFBundleShortVersionString` + `CFBundleVersion`) from disk
    /// so upgrading an app automatically expires stale learned behaviors.
    public static func appVersion(forAppPath appPath: String?) -> String {
        guard let appPath, !appPath.isEmpty else { return "unknown" }
        let infoURL = URL(fileURLWithPath: appPath).appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return "unknown"
        }
        let short = (plist["CFBundleShortVersionString"] as? String) ?? ""
        let build = (plist["CFBundleVersion"] as? String) ?? ""
        let combined = [short, build].filter { !$0.isEmpty }.joined(separator: "#")
        return combined.isEmpty ? "unknown" : combined
    }

    private static func storageKey(bundleID: String, rightClick: Bool) -> String {
        "\(bundleID)|\(rightClick ? "R" : "L")"
    }

    /// Returns the valid learned record for `(bundleID, appVersion, rightClick)`, or `nil` if absent or
    /// invalidated by an app version upgrade.
    public func record(for bundleID: String, appVersion: String, rightClick: Bool) -> Record? {
        let key = Self.storageKey(bundleID: bundleID, rightClick: rightClick)
        guard let existing = doc.records[key] else { return nil }
        if existing.appVersion != appVersion {
            doc.records.removeValue(forKey: key)
            saveAtomically()
            return nil
        }
        return existing
    }

    /// True if Niche has confirmed (≥ 2 times, or after an AX crash) that this app version requires
    /// a visible synthetic mouse click instead of zero-cursor `AXPress`.
    public func prefersSyntheticMouseClick(bundleID: String, appVersion: String, rightClick: Bool) -> Bool {
        guard let rec = record(for: bundleID, appVersion: appVersion, rightClick: rightClick) else {
            return false
        }
        return rec.axPressBlacklisted || (rec.preferredMethod == .revealAndClick && rec.consecutiveClickEscalations >= 2)
    }

    /// True if this app requires staying revealed on the menu bar before opening (skipping blind hidden AX attempts).
    public func prefersRevealFirst(bundleID: String, appVersion: String, rightClick: Bool) -> Bool {
        guard let rec = record(for: bundleID, appVersion: appVersion, rightClick: rightClick) else {
            return false
        }
        return rec.axPressBlacklisted || rec.preferredMethod == .revealAndPress || rec.preferredMethod == .revealAndClick
    }

    /// True if this app's custom popover closes prematurely when its status anchor is re-hidden on mouse-up.
    public func shouldWaitForMenuDismissal(bundleID: String, appVersion: String, rightClick: Bool) -> Bool {
        record(for: bundleID, appVersion: appVersion, rightClick: rightClick)?.keepRevealedUntilDismissal ?? false
    }

    /// Records a successful zero-cursor AX open (`axMirror`, `axInPlace`, or `revealAndPress`).
    public func recordAXSuccess(bundleID: String, appVersion: String, rightClick: Bool, method: Method) {
        guard method != .revealAndClick else { return }
        let key = Self.storageKey(bundleID: bundleID, rightClick: rightClick)
        var rec = record(for: bundleID, appVersion: appVersion, rightClick: rightClick)
            ?? Record(appVersion: appVersion, preferredMethod: method)
        rec.appVersion = appVersion
        rec.preferredMethod = method
        rec.consecutiveClickEscalations = 0
        rec.updatedAt = Date()
        doc.records[key] = rec
        saveAtomically()
    }

    /// Records an escalation to synthetic mouse click. Promotes `preferredMethod` to `.revealAndClick`
    /// only after **2 consecutive escalations** (preventing a one-off timeout from downgrading an app).
    public func recordClickEscalation(bundleID: String, appVersion: String, rightClick: Bool) {
        let key = Self.storageKey(bundleID: bundleID, rightClick: rightClick)
        var rec = record(for: bundleID, appVersion: appVersion, rightClick: rightClick)
            ?? Record(appVersion: appVersion, preferredMethod: .revealAndPress)
        rec.appVersion = appVersion
        rec.consecutiveClickEscalations += 1
        if rec.consecutiveClickEscalations >= 2 {
            rec.preferredMethod = .revealAndClick
        }
        rec.updatedAt = Date()
        doc.records[key] = rec
        saveAtomically()
    }

    /// Immediately blacklists `AXPress` for this app version if the target process terminated unexpectedly
    /// right after receiving an AX press.
    public func recordCrashAfterAXPress(bundleID: String, appVersion: String, rightClick: Bool) {
        let key = Self.storageKey(bundleID: bundleID, rightClick: rightClick)
        var rec = record(for: bundleID, appVersion: appVersion, rightClick: rightClick)
            ?? Record(appVersion: appVersion, preferredMethod: .revealAndClick)
        rec.appVersion = appVersion
        rec.axPressBlacklisted = true
        rec.preferredMethod = .revealAndClick
        rec.consecutiveClickEscalations = max(rec.consecutiveClickEscalations, 2)
        rec.updatedAt = Date()
        doc.records[key] = rec
        saveAtomically()
    }

    /// Persists that a custom popover closes with its anchor and must wait until dismissal before re-hiding.
    public func recordNeedsWaitForDismissal(bundleID: String, appVersion: String, rightClick: Bool) {
        let key = Self.storageKey(bundleID: bundleID, rightClick: rightClick)
        var rec = record(for: bundleID, appVersion: appVersion, rightClick: rightClick)
            ?? Record(appVersion: appVersion, preferredMethod: .revealAndClick)
        rec.appVersion = appVersion
        rec.keepRevealedUntilDismissal = true
        rec.updatedAt = Date()
        doc.records[key] = rec
        saveAtomically()
    }

    private func saveAtomically() {
        let fm = FileManager.default
        let dir = storageURL.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(doc)
            let tmp = dir.appendingPathComponent(".learned_open.\(UUID().uuidString).tmp")
            try data.write(to: tmp, options: .atomic)
            if fm.fileExists(atPath: storageURL.path) {
                _ = try fm.replaceItemAt(storageURL, withItemAt: tmp)
            } else {
                try fm.moveItem(at: tmp, to: storageURL)
            }
        } catch {
            // Non-fatal
        }
    }

    private static func load(from url: URL) -> Document? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode(Document.self, from: data),
              decoded.schemaVersion == Document.currentSchemaVersion else {
            return nil
        }
        return decoded
    }
}
