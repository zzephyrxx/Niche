import Foundation

/// Pure, testable binary-plist codec for macOS 26/27 Control Center's `trackedApplications` blob
/// (`~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter.plist`).
///
/// Apple encodes `trackedApplications` as binary plist `Data` wrapping an alternating array:
/// `[ keyDict_0, valueDict_0, keyDict_1, valueDict_1, ... ]`
/// where `keyDict` contains `{"bundle": {"_0": "<primaryBundleID>"}}` and `valueDict` contains
/// `{"isAllowed": Bool, "location": ..., "menuItemLocations": [{"bundle": {"_0": "<helperOrSelfID>"}} | {"adhocBinary": ...}]}`.
///
/// Crucially, split parent/helper apps (e.g. `Gemini` -> `GeminiAppLauncher`, `Orca` -> `Orca Menu Bar`,
/// `WPS Office` -> `cn.wps.wpscloudsvr`) are keyed by the **parent** bundle ID while listing the
/// actual status-item-owning **helper** bundle ID inside `menuItemLocations`.
public enum ControlCenterPlistCodec {
    public enum CodecError: Error, Sendable {
        case invalidRootPlist
        case unsupportedTrackedApplicationsFormat
    }

    public struct TrackedAppRecord: Equatable, Sendable {
        public let primaryBundleID: String
        public let menuItemBundleIDs: [String]
        public let adhocBinaryPaths: [String]
        public let isAllowed: Bool

        public init(
            primaryBundleID: String,
            menuItemBundleIDs: [String],
            adhocBinaryPaths: [String] = [],
            isAllowed: Bool
        ) {
            self.primaryBundleID = primaryBundleID
            self.menuItemBundleIDs = menuItemBundleIDs
            self.adhocBinaryPaths = adhocBinaryPaths
            self.isAllowed = isAllowed
        }

        /// All bundle identifiers governed by this Control Center toggle (parent + menu-item helpers).
        public var allBundleIDs: Set<String> {
            var set = Set(menuItemBundleIDs)
            if !primaryBundleID.isEmpty { set.insert(primaryBundleID) }
            return set
        }

        public func matches(bundleID: String) -> Bool {
            primaryBundleID == bundleID || menuItemBundleIDs.contains(bundleID)
        }
    }

    /// Resolves the enclosing parent `.app` path & bundle identifier when `appPath` belongs to an
    /// embedded helper/launcher bundle (e.g. `/Applications/Gemini.app/Contents/Helpers/GeminiAppLauncher.app`).
    public static func enclosingAppInfo(forAppPath appPath: String?) -> (appPath: String, bundleID: String)? {
        guard let appPath, let range = appPath.range(of: ".app/Contents/") else { return nil }
        let parentPath = String(appPath[..<range.lowerBound]) + ".app"
        let infoURL = URL(fileURLWithPath: parentPath).appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let bid = plist["CFBundleIdentifier"] as? String,
              !bid.isEmpty else {
            return nil
        }
        return (parentPath, bid)
    }

    /// Decodes all structured Control Center tracked-application records from raw `group.com.apple.controlcenter.plist` bytes.
    public static func trackedRecords(inPlistData rootData: Data) -> [TrackedAppRecord] {
        guard let root = try? PropertyListSerialization.propertyList(from: rootData, options: [], format: nil) as? [String: Any] else {
            return []
        }
        return trackedRecords(inTrackedValue: root["trackedApplications"])
    }

    /// Decodes all structured Control Center tracked-application records from a raw `trackedApplications` value.
    public static func trackedRecords(inTrackedValue rawValue: Any?) -> [TrackedAppRecord] {
        guard let entries = decodeTrackedArray(from: rawValue) else { return [] }
        var result: [TrackedAppRecord] = []
        var idx = 0
        while idx + 1 < entries.count {
            if let keyDict = entries[idx] as? [String: Any],
               let valDict = entries[idx + 1] as? [String: Any] {
                let primary = extractPrimaryBundleID(fromKey: keyDict, value: valDict)
                let (menuBundles, adhocPaths) = extractMenuItemLocations(fromValue: valDict)
                let resolvedPrimary = primary ?? menuBundles.first ?? ""
                if !resolvedPrimary.isEmpty {
                    let allowed = (valDict["isAllowed"] as? Bool) ?? true
                    result.append(TrackedAppRecord(
                        primaryBundleID: resolvedPrimary,
                        menuItemBundleIDs: menuBundles,
                        adhocBinaryPaths: adhocPaths,
                        isAllowed: allowed
                    ))
                }
            }
            idx += 2
        }
        return result
    }

    /// Returns related bundle IDs (menu-item helper bundle IDs prioritized first, then primary bundle ID)
    /// for any parent or helper `bundleID` found in `trackedApplications`.
    public static func relatedBundleIDs(for bundleID: String, inTrackedValue rawValue: Any?) -> [String] {
        let records = trackedRecords(inTrackedValue: rawValue)
        var ordered: [String] = []
        var seen = Set<String>()
        func appendUnique(_ bid: String) {
            guard !bid.isEmpty, bid != bundleID, seen.insert(bid).inserted else { return }
            ordered.append(bid)
        }
        for rec in records where rec.matches(bundleID: bundleID) {
            for helper in rec.menuItemBundleIDs { appendUnique(helper) }
            appendUnique(rec.primaryBundleID)
        }
        return ordered
    }

    /// Reads the `isAllowed` flag for a given `bundleID` (matching parent OR helper in `menuItemLocations`)
    /// from raw `group.com.apple.controlcenter.plist` data.
    public static func isAllowed(bundleID: String, inPlistData rootData: Data) -> Bool? {
        guard let root = try? PropertyListSerialization.propertyList(from: rootData, options: [], format: nil) as? [String: Any],
              let entries = decodeTrackedArray(from: root["trackedApplications"]) else {
            return nil
        }
        return findIsAllowed(bundleID: bundleID, in: entries)
    }

    /// Returns all bundle IDs (both primary AND `menuItemLocations` helpers) currently set to `isAllowed == false`.
    public static func hiddenBundleIDs(inPlistData rootData: Data) -> Set<String> {
        guard let root = try? PropertyListSerialization.propertyList(from: rootData, options: [], format: nil) as? [String: Any] else {
            return []
        }
        return hiddenBundleIDs(inTrackedValue: root["trackedApplications"])
    }

    /// Returns all bundle IDs (both primary AND `menuItemLocations` helpers) currently set to `isAllowed == false`.
    public static func hiddenBundleIDs(inTrackedValue rawValue: Any?) -> Set<String> {
        var result = Set<String>()
        for rec in trackedRecords(inTrackedValue: rawValue) where !rec.isAllowed {
            result.formUnion(rec.allBundleIDs)
        }
        return result
    }

    /// Returns primary bundle IDs currently set to `isAllowed != false` (visible on the main menu bar).
    public static func allowedBundleIDs(inPlistData rootData: Data) -> Set<String> {
        guard let root = try? PropertyListSerialization.propertyList(from: rootData, options: [], format: nil) as? [String: Any] else {
            return []
        }
        return allowedBundleIDs(inTrackedValue: root["trackedApplications"])
    }

    /// Returns primary bundle IDs currently allowed on the main menu bar from a raw `trackedApplications` value.
    public static func allowedBundleIDs(inTrackedValue rawValue: Any?) -> Set<String> {
        var result = Set<String>()
        for rec in trackedRecords(inTrackedValue: rawValue) where rec.isAllowed {
            result.insert(rec.primaryBundleID)
        }
        return result
    }

    /// Reads the `isAllowed` flag for a given `bundleID` (parent OR helper) directly from raw `trackedApplications`.
    public static func isAllowed(bundleID: String, inTrackedValue rawValue: Any?) -> Bool? {
        guard let entries = decodeTrackedArray(from: rawValue) else { return nil }
        return findIsAllowed(bundleID: bundleID, in: entries)
    }

    /// Updates `isAllowed` for `bundleID` inside `trackedApplications`, matching BOTH primary bundle keys
    /// AND nested `menuItemLocations` helper bundle IDs (so hiding `com.google.GeminiMacOS.launcher` toggles
    /// `com.google.GeminiMacOS`'s real Control Center entry instead of appending a dead duplicate!).
    ///
    /// Also enforces two critical macOS 27 `MenuBarAgent` invariants:
    /// 1. **Target Identity Repair**: Ensures the target record's `menuItemLocations` includes its own
    ///    `{"bundle": {"_0": bundleID}}` (fixes IDEs like ChatGPT/Antigravity/WorkBuddy whose record only
    ///    contains a child process's `adhocBinary`) AND, when `targetExecutableURL` is provided for an
    ///    ad-hoc signed app (e.g. `/Applications/SemiDone.app`, moved `Maccy`/`RClick`), ensures its live
    ///    `adhocBinary` URL is present so `MenuBarAgent` actually matches the running binary!
    /// 2. **Self-Protection Shield**: When `protectSelfBundleID` / `protectSelfExecutableURLs` are supplied,
    ///    strips Niche's own `adhocBinary` out of any foreign parent IDE/Terminal record (preventing macOS
    ///    responsible-process attribution from ever hiding Niche itself!) and guarantees Niche's own record
    ///    remains `isAllowed = true` with its own `bundle` + `adhocBinary`.
    public static func updatedTrackedApplicationsData(
        existingValue: Any?,
        bundleID: String,
        isAllowed: Bool,
        fallbackPrimaryBundleID: String? = nil,
        targetExecutableURL: String? = nil,
        protectSelfBundleID: String? = nil,
        protectSelfExecutableURLs: [String] = []
    ) throws -> Data {
        var entries = decodeTrackedArray(from: existingValue) ?? []
        var updated = false

        func ensureTargetLocations(in valDict: inout [String: Any], targetBundleID: String) {
            var locs = (valDict["menuItemLocations"] as? [[String: Any]]) ?? []
            let hasBundle = locs.contains { ($0["bundle"] as? [String: Any])?["_0"] as? String == targetBundleID }
            if !hasBundle {
                locs.append(["bundle": ["_0": targetBundleID]])
            }
            if let execURL = targetExecutableURL, !execURL.isEmpty {
                let hasAdhoc = locs.contains {
                    (($0["adhocBinary"] as? [String: Any])?["_0"] as? [String: Any])?["relative"] as? String == execURL
                }
                if !hasAdhoc {
                    locs.append(["adhocBinary": ["_0": ["relative": execURL]]])
                }
            }
            valDict["menuItemLocations"] = locs
        }

        func matchesAdhocLocation(_ dict: [String: Any], targetURL: String) -> Bool {
            guard let adhoc = dict["adhocBinary"] as? [String: Any],
                  let inner = adhoc["_0"] as? [String: Any],
                  let rel = inner["relative"] as? String else {
                return false
            }
            if rel == targetURL { return true }
            if let lhsPath = URL(string: rel)?.standardizedFileURL.path,
               let rhsPath = URL(string: targetURL)?.standardizedFileURL.path,
               lhsPath == rhsPath {
                return true
            }
            return false
        }

        func updateMatching(_ targetBundleID: String) {
            var idx = 0
            while idx + 1 < entries.count {
                if let keyDict = entries[idx] as? [String: Any],
                   var valDict = entries[idx + 1] as? [String: Any] {
                    let primary = extractPrimaryBundleID(fromKey: keyDict, value: valDict)
                    let (menuBundles, _) = extractMenuItemLocations(fromValue: valDict)
                    if primary == targetBundleID || menuBundles.contains(targetBundleID) {
                        valDict["isAllowed"] = isAllowed
                        ensureTargetLocations(in: &valDict, targetBundleID: bundleID)
                        entries[idx + 1] = valDict
                        updated = true
                    }
                }
                idx += 2
            }
        }

        updateMatching(bundleID)
        if !updated, let fallbackPrimary = fallbackPrimaryBundleID, !fallbackPrimary.isEmpty, fallbackPrimary != bundleID {
            updateMatching(fallbackPrimary)
        }
        // Also update standalone third-party `adhocBinary`-keyed records (`primary == nil`) in place
        // instead of creating a conflicting second `bundle`-keyed record. Never match foreign `bundle`-keyed
        // records by `adhocBinary` so an IDE/Terminal record is never toggled accidentally.
        if !updated, let execURL = targetExecutableURL, !execURL.isEmpty {
            var idx = 0
            while idx + 1 < entries.count {
                if let keyDict = entries[idx] as? [String: Any],
                   var valDict = entries[idx + 1] as? [String: Any],
                   extractPrimaryBundleID(fromKey: keyDict, value: valDict) == nil {
                    let locDict = valDict["location"] as? [String: Any]
                    if matchesAdhocLocation(keyDict, targetURL: execURL)
                        || (locDict.map { matchesAdhocLocation($0, targetURL: execURL) } ?? false) {
                        valDict["isAllowed"] = isAllowed
                        ensureTargetLocations(in: &valDict, targetBundleID: bundleID)
                        entries[idx + 1] = valDict
                        updated = true
                    }
                }
                idx += 2
            }
        }

        if !updated {
            let primary = (fallbackPrimaryBundleID?.isEmpty == false) ? fallbackPrimaryBundleID! : bundleID
            let primaryObj: [String: Any] = ["bundle": ["_0": primary]]
            var menuLocs: [[String: Any]] = [["bundle": ["_0": bundleID]]]
            if let execURL = targetExecutableURL, !execURL.isEmpty {
                menuLocs.append(["adhocBinary": ["_0": ["relative": execURL]]])
            }
            let valueObj: [String: Any] = [
                "isAllowed": isAllowed,
                "location": primaryObj,
                "menuItemLocations": menuLocs
            ]
            entries.append(primaryObj)
            entries.append(valueObj)
        }

        if let selfBid = protectSelfBundleID, !selfBid.isEmpty {
            applySelfProtection(
                to: &entries,
                selfBundleID: selfBid,
                selfExecutableURLs: protectSelfExecutableURLs
            )
        }

        return try PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
    }

    /// Sanitizes `trackedApplications` on startup without modifying any third-party app's `isAllowed` flag:
    /// strips Niche's own `adhocBinary` and `bundle` locations from any foreign IDE/Terminal record and
    /// guarantees `selfBundleID` (and any `adhocBinary`-keyed Niche record) stays `isAllowed = true`.
    /// Returns `nil` if the plist is already clean (avoiding unnecessary writes).
    public static func sanitizedSelfProtectionData(
        existingValue: Any?,
        selfBundleID: String,
        selfExecutableURLs: [String]
    ) throws -> Data? {
        guard !selfBundleID.isEmpty,
              var entries = decodeTrackedArray(from: existingValue) else {
            return nil
        }
        let changed = applySelfProtection(
            to: &entries,
            selfBundleID: selfBundleID,
            selfExecutableURLs: selfExecutableURLs
        )
        guard changed else { return nil }
        return try PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
    }

    @discardableResult
    private static func applySelfProtection(
        to entries: inout [Any],
        selfBundleID: String,
        selfExecutableURLs: [String]
    ) -> Bool {
        let normalizedSelfURLs = Set(selfExecutableURLs.filter { !$0.isEmpty })
        let normalizedSelfPaths = Set(normalizedSelfURLs.compactMap { URL(string: $0)?.standardizedFileURL.path })

        func isSelfBundleLocation(_ item: [String: Any]) -> Bool {
            ((item["bundle"] as? [String: Any])?["_0"] as? String) == selfBundleID
        }

        func isSelfAdhocLocation(_ item: [String: Any]) -> Bool {
            guard let adhoc = item["adhocBinary"] as? [String: Any],
                  let inner = adhoc["_0"] as? [String: Any],
                  let rel = inner["relative"] as? String else {
                return false
            }
            if normalizedSelfURLs.contains(rel) { return true }
            if let path = URL(string: rel)?.standardizedFileURL.path {
                if normalizedSelfPaths.contains(path) { return true }
                if path.hasSuffix("/Niche.app/Contents/MacOS/Niche") { return true }
            }
            return false
        }

        func isSelfLocation(_ item: [String: Any]) -> Bool {
            isSelfBundleLocation(item) || isSelfAdhocLocation(item)
        }

        var changed = false
        var foundSelfBundleIndex: Int?
        var strippedFromForeign = false
        var idx = 0
        while idx + 1 < entries.count {
            if let keyDict = entries[idx] as? [String: Any],
               var valDict = entries[idx + 1] as? [String: Any] {
                let primary = extractPrimaryBundleID(fromKey: keyDict, value: valDict)
                let locDict = valDict["location"] as? [String: Any]
                let isAdhocSelfRecord = primary == nil
                    && (isSelfAdhocLocation(keyDict) || (locDict.map(isSelfAdhocLocation) ?? false))
                if primary == selfBundleID || isAdhocSelfRecord {
                    if primary == selfBundleID {
                        foundSelfBundleIndex = idx
                    }
                    if (valDict["isAllowed"] as? Bool) != true {
                        valDict["isAllowed"] = true
                        changed = true
                    }
                    var locs = (valDict["menuItemLocations"] as? [[String: Any]]) ?? []
                    if !locs.contains(where: { isSelfBundleLocation($0) }) {
                        locs.append(["bundle": ["_0": selfBundleID]])
                        changed = true
                    }
                    if isAdhocSelfRecord,
                       let keyAdhocRel = ((keyDict["adhocBinary"] as? [String: Any])?["_0"] as? [String: Any])?["relative"] as? String,
                       !locs.contains(where: { (($0["adhocBinary"] as? [String: Any])?["_0"] as? [String: Any])?["relative"] as? String == keyAdhocRel }) {
                        locs.append(["adhocBinary": ["_0": ["relative": keyAdhocRel]]])
                        changed = true
                    }
                    for selfURL in normalizedSelfURLs.sorted() {
                        let exists = locs.contains {
                            (($0["adhocBinary"] as? [String: Any])?["_0"] as? [String: Any])?["relative"] as? String == selfURL
                        }
                        if !exists {
                            locs.append(["adhocBinary": ["_0": ["relative": selfURL]]])
                            changed = true
                        }
                    }
                    valDict["menuItemLocations"] = locs
                    entries[idx + 1] = valDict
                } else if var locs = valDict["menuItemLocations"] as? [[String: Any]] {
                    let beforeCount = locs.count
                    locs.removeAll { isSelfLocation($0) }
                    if locs.count != beforeCount {
                        strippedFromForeign = true
                        // Ensure the foreign record still has its own primary bundle if stripping Niche left it empty.
                        if locs.isEmpty, let primary, !primary.isEmpty {
                            locs.append(["bundle": ["_0": primary]])
                        }
                        valDict["menuItemLocations"] = locs
                        entries[idx + 1] = valDict
                        changed = true
                    }
                }
            }
            idx += 2
        }

        if foundSelfBundleIndex == nil && (!normalizedSelfURLs.isEmpty || strippedFromForeign) {
            let primaryObj: [String: Any] = ["bundle": ["_0": selfBundleID]]
            var locs: [[String: Any]] = [primaryObj]
            for selfURL in normalizedSelfURLs.sorted() {
                locs.append(["adhocBinary": ["_0": ["relative": selfURL]]])
            }
            entries.append(primaryObj)
            entries.append([
                "isAllowed": true,
                "location": primaryObj,
                "menuItemLocations": locs
            ])
            changed = true
        }
        return changed
    }

    /// Updates `trackedApplications` inside full `group.com.apple.controlcenter.plist` bytes,
    /// preserving all other Control Center keys untouched.
    public static func updatingRootPlistData(
        _ rootData: Data,
        bundleID: String,
        isAllowed: Bool,
        fallbackPrimaryBundleID: String? = nil,
        targetExecutableURL: String? = nil,
        protectSelfBundleID: String? = nil,
        protectSelfExecutableURLs: [String] = []
    ) throws -> Data {
        guard var root = try PropertyListSerialization.propertyList(
            from: rootData,
            options: [],
            format: nil
        ) as? [String: Any] else {
            throw CodecError.invalidRootPlist
        }
        let newInner = try updatedTrackedApplicationsData(
            existingValue: root["trackedApplications"],
            bundleID: bundleID,
            isAllowed: isAllowed,
            fallbackPrimaryBundleID: fallbackPrimaryBundleID,
            targetExecutableURL: targetExecutableURL,
            protectSelfBundleID: protectSelfBundleID,
            protectSelfExecutableURLs: protectSelfExecutableURLs
        )
        root["trackedApplications"] = newInner
        return try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }

    private static func decodeTrackedArray(from raw: Any?) -> [Any]? {
        if let data = raw as? Data {
            return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [Any]
        }
        if let arr = raw as? [Any] {
            return arr
        }
        return nil
    }

    private static func findIsAllowed(bundleID: String, in entries: [Any]) -> Bool? {
        var matchedPrimary: Bool?
        var matchedHelper: Bool?
        var idx = 0
        while idx + 1 < entries.count {
            if let keyDict = entries[idx] as? [String: Any],
               let valDict = entries[idx + 1] as? [String: Any] {
                let primary = extractPrimaryBundleID(fromKey: keyDict, value: valDict)
                let (menuBundles, _) = extractMenuItemLocations(fromValue: valDict)
                if primary == bundleID {
                    matchedPrimary = valDict["isAllowed"] as? Bool
                } else if menuBundles.contains(bundleID) {
                    matchedHelper = valDict["isAllowed"] as? Bool
                }
            }
            idx += 2
        }
        return matchedPrimary ?? matchedHelper
    }

    private static func extractPrimaryBundleID(fromKey keyDict: [String: Any], value valDict: [String: Any]) -> String? {
        if let bundle = keyDict["bundle"] as? [String: Any], let id = bundle["_0"] as? String, !id.isEmpty {
            return id
        }
        if let loc = valDict["location"] as? [String: Any],
           let bundle = loc["bundle"] as? [String: Any],
           let id = bundle["_0"] as? String, !id.isEmpty {
            return id
        }
        return nil
    }

    private static func extractMenuItemLocations(fromValue dict: [String: Any]) -> (bundles: [String], adhocPaths: [String]) {
        guard let locs = dict["menuItemLocations"] as? [[String: Any]] else {
            return ([], [])
        }
        var bundles: [String] = []
        var adhocPaths: [String] = []
        for item in locs {
            if let bundle = item["bundle"] as? [String: Any], let id = bundle["_0"] as? String, !id.isEmpty {
                if !bundles.contains(id) { bundles.append(id) }
            }
            if let adhoc = item["adhocBinary"] as? [String: Any],
               let inner = adhoc["_0"] as? [String: Any],
               let rel = inner["relative"] as? String,
               let url = URL(string: rel) {
                let p = url.path
                if !p.isEmpty && !adhocPaths.contains(p) { adhocPaths.append(p) }
            }
        }
        return (bundles, adhocPaths)
    }
}
