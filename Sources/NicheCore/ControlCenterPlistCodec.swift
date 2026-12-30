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
    public static func updatedTrackedApplicationsData(
        existingValue: Any?,
        bundleID: String,
        isAllowed: Bool,
        fallbackPrimaryBundleID: String? = nil
    ) throws -> Data {
        var entries = decodeTrackedArray(from: existingValue) ?? []
        var updated = false

        func updateMatching(_ targetBundleID: String) {
            var idx = 0
            while idx + 1 < entries.count {
                if let keyDict = entries[idx] as? [String: Any],
                   var valDict = entries[idx + 1] as? [String: Any] {
                    let primary = extractPrimaryBundleID(fromKey: keyDict, value: valDict)
                    let (menuBundles, _) = extractMenuItemLocations(fromValue: valDict)
                    if primary == targetBundleID || menuBundles.contains(targetBundleID) {
                        valDict["isAllowed"] = isAllowed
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

        if !updated {
            let primary = (fallbackPrimaryBundleID?.isEmpty == false) ? fallbackPrimaryBundleID! : bundleID
            let primaryObj: [String: Any] = ["bundle": ["_0": primary]]
            let menuLocObj: [String: Any] = ["bundle": ["_0": bundleID]]
            let valueObj: [String: Any] = [
                "isAllowed": isAllowed,
                "location": primaryObj,
                "menuItemLocations": [menuLocObj]
            ]
            entries.append(primaryObj)
            entries.append(valueObj)
        }

        return try PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
    }

    /// Updates `trackedApplications` inside full `group.com.apple.controlcenter.plist` bytes,
    /// preserving all other Control Center keys untouched.
    public static func updatingRootPlistData(
        _ rootData: Data,
        bundleID: String,
        isAllowed: Bool,
        fallbackPrimaryBundleID: String? = nil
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
            fallbackPrimaryBundleID: fallbackPrimaryBundleID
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
