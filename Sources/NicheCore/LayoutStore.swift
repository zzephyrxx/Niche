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

    public var knownDiscoveredBundles: Set<String> {
        Set(document.knownDiscoveredBundleIDs)
    }

    public var ignoredBundleIDs: [String] {
        document.ignoredBundleIDs
    }

    public var ignoredBundles: Set<String> {
        Set(document.ignoredBundleIDs)
    }

    /// Adds `bundleID` to Niche's ignore list (deduplicating across parent↔helper aliases)
    /// and removes it (and any alias keys) from tucked groups & pinned list.
    public func addIgnoredBundle(_ bundleID: String, aliases: [String] = []) {
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "dev.niche.app" else { return }
        let family = Set([trimmed] + aliases)
        var changed = false
        let alreadyCoveredByFamily = document.ignoredBundleIDs.contains { family.contains($0) }
        if !alreadyCoveredByFamily {
            document.ignoredBundleIDs.append(trimmed)
            document.ignoredBundleIDs.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            changed = true
        }
        for idx in document.groups.indices {
            let before = document.groups[idx].itemKeys.count
            document.groups[idx].itemKeys.removeAll { key in
                let bid = key.split(separator: "#").first.map(String.init) ?? key
                return family.contains(bid)
            }
            if document.groups[idx].itemKeys.count != before { changed = true }
        }
        let beforePinned = document.pinnedMainBarKeys.count
        document.pinnedMainBarKeys.removeAll { key in
            let bid = key.split(separator: "#").first.map(String.init) ?? key
            return family.contains(bid)
        }
        if document.pinnedMainBarKeys.count != beforePinned { changed = true }
        if changed {
            persistAndNotify()
        }
    }

    /// Removes `bundleID` (and any matching alias bundle IDs) from Niche's ignore list.
    public func removeIgnoredBundle(_ bundleID: String, aliases: [String] = []) {
        let family = Set([bundleID] + aliases)
        let before = document.ignoredBundleIDs.count
        document.ignoredBundleIDs.removeAll { family.contains($0) }
        if document.ignoredBundleIDs.count != before {
            persistAndNotify()
        }
    }

    /// Records bundle IDs seen on the menu bar so `newAppPolicy == .autoTuckToDefaultGroup`
    /// only auto-tucks genuinely brand-new apps discovered after initial baseline seeding.
    /// Returns the subset of bundle IDs that were newly added (not previously known).
    @discardableResult
    public func recordDiscoveredBundles(_ bundleIDs: Set<String>) -> Set<String> {
        var existing = Set(document.knownDiscoveredBundleIDs)
        var newlyAdded = Set<String>()
        for bid in bundleIDs where !bid.isEmpty {
            if existing.insert(bid).inserted {
                newlyAdded.insert(bid)
            }
        }
        guard !newlyAdded.isEmpty else { return [] }
        document.knownDiscoveredBundleIDs = existing.sorted()
        saveAtomically()
        return newlyAdded
    }

    /// Removes all keys matching any bundle ID in `bundleIDs` from tucked groups (used when
    /// respecting a user manually re-enabling an app directly in macOS System Settings).
    public func releaseBundlesExternallyRestored(_ bundleIDs: Set<String>) {
        guard !bundleIDs.isEmpty else { return }
        var removedKeys: [String] = []
        for idx in document.groups.indices {
            document.groups[idx].itemKeys.removeAll { key in
                let bid = key.split(separator: "#").first.map(String.init) ?? key
                if bundleIDs.contains(bid) {
                    removedKeys.append(key)
                    return true
                }
                return false
            }
        }
        guard !removedKeys.isEmpty else { return }
        for key in removedKeys where !document.pinnedMainBarKeys.contains(key) {
            document.pinnedMainBarKeys.append(key)
        }
        persistAndNotify()
    }

    /// Reconciles newly discovered hidden-zone items with saved groups without erasing offline apps.
    public func syncHiddenItems(_ liveHiddenKeys: [String]) {
        let existing = allTuckedKeys
        var changed = false
        for key in liveHiddenKeys where !existing.contains(key) {
            if document.groups.isEmpty {
                document.groups = [NicheGroup(name: "Niche收纳")]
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
    public func tuckItem(
        key: String,
        intoGroupID groupID: UUID? = nil,
        at index: Int? = nil,
        before targetKey: String? = nil,
        removingAliases aliasKeys: [String] = [],
        beforeAliases: [String] = []
    ) {
        removeKeyFromAllGroups(key)
        document.pinnedMainBarKeys.removeAll { $0 == key }
        for alias in aliasKeys where alias != key {
            removeKeyFromAllGroups(alias)
            document.pinnedMainBarKeys.removeAll { $0 == alias }
        }
        if document.groups.isEmpty {
            document.groups = [NicheGroup(name: "Niche收纳")]
        }
        let targetIdx = groupID.flatMap { id in document.groups.firstIndex(where: { $0.id == id }) } ?? 0
        if let targetPos = findInsertionIndex(in: document.groups[targetIdx].itemKeys, before: targetKey, beforeAliases: beforeAliases) {
            document.groups[targetIdx].itemKeys.insert(key, at: targetPos)
        } else if let index {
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

    /// Reorders or moves an item across groups inside Niche, cleaning up any parent/helper aliases
    /// and matching anchor aliases so split helper apps and offline apps preserve exact slot order.
    /// When `liveOrderInTargetGroup` is provided, any previously unrecorded live hidden items
    /// displayed in that group are seeded first so dragging onto them never snaps back.
    public func moveItem(
        key: String,
        toGroupID groupID: UUID,
        before targetKey: String?,
        removingAliases aliasKeys: [String] = [],
        beforeAliases: [String] = [],
        liveOrderInTargetGroup: [String] = []
    ) {
        guard let targetGroupIdx = document.groups.firstIndex(where: { $0.id == groupID }) else { return }
        if !liveOrderInTargetGroup.isEmpty {
            let existing = Set(document.groups[targetGroupIdx].itemKeys)
            for liveKey in liveOrderInTargetGroup where liveKey != key && !aliasKeys.contains(liveKey) && !existing.contains(liveKey) {
                if !allTuckedKeys.contains(liveKey) {
                    document.groups[targetGroupIdx].itemKeys.append(liveKey)
                }
            }
        }
        removeKeyFromAllGroups(key)
        for alias in aliasKeys where alias != key {
            removeKeyFromAllGroups(alias)
        }
        var list = document.groups[targetGroupIdx].itemKeys
        if let targetPos = findInsertionIndex(in: list, before: targetKey, beforeAliases: beforeAliases) {
            list.insert(key, at: targetPos)
        } else {
            list.append(key)
        }
        document.groups[targetGroupIdx].itemKeys = list
        persistAndNotify()
    }

    private func findInsertionIndex(in list: [String], before targetKey: String?, beforeAliases: [String]) -> Int? {
        guard let targetKey else { return nil }
        if let direct = list.firstIndex(of: targetKey) {
            return direct
        }
        for alias in beforeAliases {
            if let pos = list.firstIndex(of: alias) {
                return pos
            }
        }
        return nil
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
        // Safe deduplication: never trap with `Dictionary(uniqueKeysWithValues:)` if duplicate IDs arrive.
        let liveByID = Dictionary(liveItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let liveByBundle = Dictionary(liveItems.map { ($0.key.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
        var assigned = Set<String>()
        var result: [(group: NicheGroup, items: [MenuBarItem])] = []

        for group in document.groups {
            var resolved: [MenuBarItem] = []
            for key in group.itemKeys {
                let parts = key.split(separator: "#")
                let bundleID = parts.first.map(String.init) ?? key
                let instanceIndex = Int(parts.last ?? "") ?? 0
                let exactMatch = liveByID[key]
                let fallbackMatch: MenuBarItem? = {
                    if let exactMatch { return exactMatch }
                    if instanceIndex == 0, let sameBundle = liveByBundle[bundleID], !assigned.contains(sameBundle.id) {
                        return sameBundle
                    }
                    return (bundleAliases[bundleID] ?? [])
                        .compactMap { liveByBundle[$0] }
                        .first { !assigned.contains($0.id) }
                }()
                if let item = fallbackMatch, !assigned.contains(item.id) {
                    resolved.append(item)
                    assigned.insert(item.id)
                }
            }
            result.append((group, resolved))
        }

        // Any live manageable hidden item not explicitly keyed yet (including multi-account siblings like
        // QQ#1 when QQ#0 is tucked, or system-hidden apps) lands beside its sibling group or in group 0.
        let unassignedHidden = liveItems.filter { $0.isInHiddenZone && $0.isManageableItem && !assigned.contains($0.id) }
        if !unassignedHidden.isEmpty, !result.isEmpty {
            for item in unassignedHidden where assigned.insert(item.id).inserted {
                let family = Set([item.key.bundleID] + (bundleAliases[item.key.bundleID] ?? []))
                if let siblingGroupIdx = result.firstIndex(where: { entry in
                    entry.items.contains { family.contains($0.key.bundleID) }
                }) {
                    if let lastSiblingIdx = result[siblingGroupIdx].items.lastIndex(where: { family.contains($0.key.bundleID) }) {
                        result[siblingGroupIdx].items.insert(item, at: lastSiblingIdx + 1)
                    } else {
                        result[siblingGroupIdx].items.append(item)
                    }
                } else {
                    result[0].items.append(item)
                }
            }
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
