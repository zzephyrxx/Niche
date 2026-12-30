import Foundation

/// Manages Niche layout groups, item order, and settings with atomic JSON persistence
/// so crashes or reboots never lose user arrangements.
@MainActor
public final class LayoutStore {
    public private(set) var document: NicheLayoutDocument
    public let storageURL: URL

    public var onChange: ((NicheLayoutDocument) -> Void)?

    public init(storageURL: URL? = nil) {
        let resolvedURL = storageURL ?? Self.defaultStorageURL()
        self.storageURL = resolvedURL
        let loaded = Self.load(from: resolvedURL) ?? NicheLayoutDocument()
        self.document = loaded
        L10n.setLanguage(loaded.settings.appLanguage)
    }

    public static func defaultStorageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Niche", isDirectory: true).appendingPathComponent("layout.json")
    }

    public var settings: NicheSettings {
        get { document.settings }
        set {
            document.settings = newValue
            L10n.setLanguage(newValue.appLanguage)
            persistAndNotify()
        }
    }

    public var groups: [NicheGroup] {
        document.groups
    }

    public var allTuckedKeys: Set<String> {
        Set(document.groups.flatMap(\.itemKeys))
    }

    /// Reconciles newly discovered hidden-zone items with saved groups without erasing offline apps.
    public func syncHiddenItems(_ liveHiddenKeys: [String]) {
        let existing = allTuckedKeys
        var changed = false
        for key in liveHiddenKeys where !existing.contains(key) {
            if document.groups.isEmpty {
                document.groups = [NicheGroup(name: "壁龛收纳")]
            }
            document.groups[0].itemKeys.append(key)
            document.pinnedMainBarKeys.removeAll { $0 == key }
            changed = true
        }
        if changed {
            persistAndNotify()
        }
    }

    /// Records an item as tucked into a specific group (defaults to first group),
    /// clearing any equivalent parent/helper alias keys from `pinnedMainBarKeys` or duplicate slots.
    public func tuckItem(key: String, intoGroupID groupID: UUID? = nil, at index: Int? = nil, removingAliases aliasKeys: [String] = []) {
        removeKeyFromAllGroups(key)
        document.pinnedMainBarKeys.removeAll { $0 == key }
        for alias in aliasKeys where alias != key {
            removeKeyFromAllGroups(alias)
            document.pinnedMainBarKeys.removeAll { $0 == alias }
        }
        if document.groups.isEmpty {
            document.groups = [NicheGroup(name: "壁龛收纳")]
        }
        let targetIdx = groupID.flatMap { id in document.groups.firstIndex(where: { $0.id == id }) } ?? 0
        if let index {
            let clamped = min(max(index, 0), document.groups[targetIdx].itemKeys.count)
            document.groups[targetIdx].itemKeys.insert(key, at: clamped)
        } else {
            document.groups[targetIdx].itemKeys.append(key)
        }
        persistAndNotify()
    }

    /// Releases an item (and any equivalent parent/helper alias keys) back to the main menu bar.
    public func releaseItem(key: String, removingAliases aliasKeys: [String] = []) {
        removeKeyFromAllGroups(key)
        for alias in aliasKeys where alias != key {
            removeKeyFromAllGroups(alias)
            document.pinnedMainBarKeys.removeAll { $0 == alias }
        }
        if !document.pinnedMainBarKeys.contains(key) {
            document.pinnedMainBarKeys.append(key)
        }
        persistAndNotify()
    }

    /// Reorders or moves an item across groups inside Niche.
    public func moveItem(key: String, toGroupID groupID: UUID, before targetKey: String?) {
        guard let targetGroupIdx = document.groups.firstIndex(where: { $0.id == groupID }) else { return }
        removeKeyFromAllGroups(key)
        var list = document.groups[targetGroupIdx].itemKeys
        if let targetKey, let targetPos = list.firstIndex(of: targetKey) {
            list.insert(key, at: targetPos)
        } else {
            list.append(key)
        }
        document.groups[targetGroupIdx].itemKeys = list
        persistAndNotify()
    }

    /// Adds a lightweight group with a subtle divider.
    @discardableResult
    public func addGroup(name: String) -> NicheGroup {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = NicheGroup(name: trimmed.isEmpty ? L10n.t("新分组", "New Group") : trimmed)
        document.groups.append(group)
        persistAndNotify()
        return group
    }

    public func renameGroup(id: UUID, to newName: String) {
        guard let idx = document.groups.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        document.groups[idx].name = trimmed
        persistAndNotify()
    }

    /// Deletes a group (must leave at least one group) and migrates its items to the first remaining group.
    public func deleteGroup(id: UUID) {
        guard document.groups.count > 1,
              let idx = document.groups.firstIndex(where: { $0.id == id }) else {
            return
        }
        let orphans = document.groups[idx].itemKeys
        document.groups.remove(at: idx)
        for key in orphans where !document.groups[0].itemKeys.contains(key) {
            document.groups[0].itemKeys.append(key)
        }
        persistAndNotify()
    }

    /// Resolves live running items belonging to each group, preserving saved order.
    /// Treats `group.itemKeys` as the single source of truth so tucked apps NEVER disappear
    /// from Niche even when macOS 27 hides their `AXExtrasMenuBar` entry.
    /// Also resolves parent↔helper aliases (e.g., `com.google.GeminiMacOS` -> `com.google.GeminiMacOS.launcher`).
    public func groupedLiveItems(
        from liveItems: [MenuBarItem],
        bundleAliases: [String: [String]] = [:]
    ) -> [(group: NicheGroup, items: [MenuBarItem])] {
        let liveByID = Dictionary(uniqueKeysWithValues: liveItems.map { ($0.id, $0) })
        let liveByBundle = Dictionary(liveItems.map { ($0.key.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
        var assigned = Set<String>()
        var result: [(group: NicheGroup, items: [MenuBarItem])] = []

        for group in document.groups {
            var resolved: [MenuBarItem] = []
            for key in group.itemKeys {
                let bundleID = key.split(separator: "#").first.map(String.init) ?? key
                let aliasMatch = (bundleAliases[bundleID] ?? []).compactMap { liveByBundle[$0] }.first
                if let item = liveByID[key] ?? liveByBundle[bundleID] ?? aliasMatch {
                    if !assigned.contains(item.id) {
                        resolved.append(item)
                        assigned.insert(item.id)
                    }
                }
            }
            result.append((group, resolved))
        }

        // Any live manageable item hidden by the system that wasn't assigned yet appears in group 0
        let unassignedHidden = liveItems.filter { $0.isInHiddenZone && $0.isManageableItem && !assigned.contains($0.id) }
        if !unassignedHidden.isEmpty, !result.isEmpty {
            result[0].items.append(contentsOf: unassignedHidden)
        }
        return result
    }

    private func removeKeyFromAllGroups(_ key: String) {
        for idx in document.groups.indices {
            document.groups[idx].itemKeys.removeAll { $0 == key }
        }
    }

    private func persistAndNotify() {
        saveAtomically()
        onChange?(document)
    }

    private func saveAtomically() {
        let fm = FileManager.default
        let dir = storageURL.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(document)

            let tmpURL = dir.appendingPathComponent(".layout.\(UUID().uuidString).tmp")
            try data.write(to: tmpURL, options: .atomic)
            if fm.fileExists(atPath: storageURL.path) {
                _ = try fm.replaceItemAt(storageURL, withItemAt: tmpURL)
            } else {
                try fm.moveItem(at: tmpURL, to: storageURL)
            }
        } catch {
            // Non-fatal in case of transient disk error; keep in-memory state intact
        }
    }

    private static func load(from url: URL) -> NicheLayoutDocument? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(NicheLayoutDocument.self, from: data)
    }
}
