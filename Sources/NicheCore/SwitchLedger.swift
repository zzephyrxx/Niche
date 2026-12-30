import Foundation

/// Write-ahead transactional ledger recording ONLY the bundle IDs that Niche itself
/// toggled to `isAllowed = false` in macOS 27 Control Center.
///
/// Design invariants (modeled after CapyBar's `MenuBarSwitches`):
/// - Written atomically to disk BEFORE mutating `group.com.apple.controlcenter.plist`,
///   so even after `SIGKILL` or power loss Niche knows with 100% certainty which apps it hid.
/// - On normal quit or `Option`-launch Safe Recovery Mode, Niche ONLY restores bundle IDs
///   present in this ledger — never unhiding apps the user intentionally disabled in System Settings.
@MainActor
public final class SwitchLedger {
    public struct Entry: Codable, Equatable, Sendable {
        public let bundleID: String
        public let appPath: String?
        public let executableURL: String?
        public let hiddenAt: Date

        public init(
            bundleID: String,
            appPath: String? = nil,
            executableURL: String? = nil,
            hiddenAt: Date = Date()
        ) {
            self.bundleID = bundleID
            self.appPath = appPath
            self.executableURL = executableURL
            self.hiddenAt = hiddenAt
        }
    }

    private struct Document: Codable {
        var schemaVersion: Int = 1
        var entries: [String: Entry] = [:]
    }

    public let storageURL: URL
    private var doc: Document
    private var hasPendingDiskWrite = false

    public init(storageURL: URL? = nil) {
        let url = storageURL ?? Self.defaultStorageURL()
        self.storageURL = url
        self.doc = Self.load(from: url) ?? Document()
    }

    public static func defaultStorageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Niche", isDirectory: true).appendingPathComponent("switch_ledger.json")
    }

    public var entries: [Entry] {
        Array(doc.entries.values).sorted { $0.bundleID < $1.bundleID }
    }

    public var managedBundleIDs: Set<String> {
        Set(doc.entries.keys)
    }

    public func contains(_ bundleID: String) -> Bool {
        doc.entries[bundleID] != nil
    }

    /// Write-ahead commit BEFORE calling Control Center `setAllowed(false, ...)`.
    /// Preserves previously recorded `appPath` / `executableURL` metadata when callers omit them,
    /// and returns `true` only when the ledger entry is durably persisted on disk.
    @discardableResult
    public func recordWillHide(bundleID: String, appPath: String? = nil, executableURL: String? = nil) -> Bool {
        guard !bundleID.isEmpty else { return false }
        let existing = doc.entries[bundleID]
        let mergedAppPath = appPath ?? existing?.appPath
        let mergedExecURL = executableURL ?? existing?.executableURL
        if let existing,
           existing.appPath == mergedAppPath,
           existing.executableURL == mergedExecURL,
           !hasPendingDiskWrite {
            return true
        }
        let entry = Entry(
            bundleID: bundleID,
            appPath: mergedAppPath,
            executableURL: mergedExecURL,
            hiddenAt: existing?.hiddenAt ?? Date()
        )
        doc.entries[bundleID] = entry
        return saveAtomically()
    }

    /// Removes a bundle ID (and optional aliases) once restored to `isAllowed = true`
    /// or when the user manually re-enables the app in System Settings.
    public func recordDidShow(bundleID: String, aliases: [String] = []) {
        var changed = false
        if doc.entries.removeValue(forKey: bundleID) != nil { changed = true }
        for alias in aliases where doc.entries.removeValue(forKey: alias) != nil {
            changed = true
        }
        if changed || hasPendingDiskWrite {
            _ = saveAtomically()
        }
    }

    public func clearAll() {
        guard !doc.entries.isEmpty || hasPendingDiskWrite else { return }
        doc.entries.removeAll()
        _ = saveAtomically()
    }

    @discardableResult
    private func saveAtomically() -> Bool {
        let fm = FileManager.default
        let dir = storageURL.deletingLastPathComponent()
        let tmp = dir.appendingPathComponent(".switch_ledger.\(UUID().uuidString).tmp")
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(doc)
            try data.write(to: tmp, options: .atomic)
            if fm.fileExists(atPath: storageURL.path) {
                _ = try fm.replaceItemAt(storageURL, withItemAt: tmp)
            } else {
                try fm.moveItem(at: tmp, to: storageURL)
            }
            hasPendingDiskWrite = false
            return true
        } catch {
            try? fm.removeItem(at: tmp)
            hasPendingDiskWrite = true
            return false
        }
    }

    private static func load(from url: URL) -> Document? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Document.self, from: data)
    }
}
