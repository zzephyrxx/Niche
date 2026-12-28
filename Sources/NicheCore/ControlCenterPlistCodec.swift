import Foundation

/// Pure, testable binary-plist codec for macOS 26/27 Control Center's `trackedApplications` blob
/// (`~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter.plist`).
///
/// Apple encodes `trackedApplications` as binary plist `Data` wrapping an alternating array:
/// `[ keyDict_0, valueDict_0, keyDict_1, valueDict_1, ... ]`
/// where `keyDict` contains `{"bundle": {"_0": "<bundleID>"}}` and `valueDict` contains
/// `{"isAllowed": Bool, "location": ..., "menuItemLocations": [...]}`.
public enum ControlCenterPlistCodec {
    public enum CodecError: Error, Sendable {
        case invalidRootPlist
        case unsupportedTrackedApplicationsFormat
    }

    /// Reads the `isAllowed` flag for a given `bundleID` from raw `group.com.apple.controlcenter.plist` data.
    public static func isAllowed(bundleID: String, inPlistData rootData: Data) -> Bool? {
        guard let root = try? PropertyListSerialization.propertyList(from: rootData, options: [], format: nil) as? [String: Any],
              let entries = decodeTrackedArray(from: root["trackedApplications"]) else {
            return nil
        }
        return findIsAllowed(bundleID: bundleID, in: entries)
    }

    /// Returns all bundle IDs currently set to `isAllowed == false` in `trackedApplications`.
    public static func hiddenBundleIDs(inPlistData rootData: Data) -> Set<String> {
        guard let root = try? PropertyListSerialization.propertyList(from: rootData, options: [], format: nil) as? [String: Any] else {
            return []
        }
        return hiddenBundleIDs(inTrackedValue: root["trackedApplications"])
    }

    /// Returns all bundle IDs currently set to `isAllowed == false` from a raw `trackedApplications` value.
    public static func hiddenBundleIDs(inTrackedValue rawValue: Any?) -> Set<String> {
        guard let entries = decodeTrackedArray(from: rawValue) else { return [] }
        var result = Set<String>()
        var idx = 0
        while idx + 1 < entries.count {
            if let keyDict = entries[idx] as? [String: Any],
               let valDict = entries[idx + 1] as? [String: Any],
               let bid = extractBundleID(fromKey: keyDict) ?? extractBundleID(fromValue: valDict),
               let allowed = valDict["isAllowed"] as? Bool,
               !allowed {
                result.insert(bid)
            }
            idx += 2
        }
        return result
    }

    /// Returns all bundle IDs currently set to `isAllowed != false` (visible on the main menu bar)
    /// in `trackedApplications`.
    public static func allowedBundleIDs(inPlistData rootData: Data) -> Set<String> {
        guard let root = try? PropertyListSerialization.propertyList(from: rootData, options: [], format: nil) as? [String: Any] else {
            return []
        }
        return allowedBundleIDs(inTrackedValue: root["trackedApplications"])
    }

    /// Returns all bundle IDs currently allowed on the main menu bar from a raw `trackedApplications` value.
    public static func allowedBundleIDs(inTrackedValue rawValue: Any?) -> Set<String> {
        guard let entries = decodeTrackedArray(from: rawValue) else { return [] }
        var result = Set<String>()
        var idx = 0
        while idx + 1 < entries.count {
            if let keyDict = entries[idx] as? [String: Any],
               let valDict = entries[idx + 1] as? [String: Any],
               let bid = extractBundleID(fromKey: keyDict) ?? extractBundleID(fromValue: valDict),
               (valDict["isAllowed"] as? Bool) != false {
                result.insert(bid)
            }
            idx += 2
        }
        return result
    }

    /// Reads the `isAllowed` flag for a given `bundleID` directly from a raw `trackedApplications` value.
    public static func isAllowed(bundleID: String, inTrackedValue rawValue: Any?) -> Bool? {
        guard let entries = decodeTrackedArray(from: rawValue) else { return nil }
        return findIsAllowed(bundleID: bundleID, in: entries)
    }

    /// Updates `isAllowed` for `bundleID` inside the `trackedApplications` value (accepting either raw
    /// inner `Data` or an already-decoded array) and returns the updated encoded `Data` ready for
    /// `CFPreferencesSetValue("trackedApplications", ...)`.
    public static func updatedTrackedApplicationsData(
        existingValue: Any?,
        bundleID: String,
        isAllowed: Bool
    ) throws -> Data {
        var entries = decodeTrackedArray(from: existingValue) ?? []
        var updated = false

        var idx = 0
        while idx + 1 < entries.count {
            if let keyDict = entries[idx] as? [String: Any],
               var valDict = entries[idx + 1] as? [String: Any] {
                let matchedKey = extractBundleID(fromKey: keyDict) == bundleID
                let matchedVal = extractBundleID(fromValue: valDict) == bundleID
                if matchedKey || matchedVal {
                    valDict["isAllowed"] = isAllowed
                    entries[idx + 1] = valDict
                    updated = true
                }
            }
            idx += 2
        }

        if !updated {
            let bundleObj: [String: Any] = ["bundle": ["_0": bundleID]]
            let valueObj: [String: Any] = [
                "isAllowed": isAllowed,
                "location": bundleObj,
                "menuItemLocations": [bundleObj]
            ]
            entries.append(bundleObj)
            entries.append(valueObj)
        }

        return try PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
    }

    /// Updates `trackedApplications` inside full `group.com.apple.controlcenter.plist` bytes,
    /// preserving all other Control Center keys untouched.
    public static func updatingRootPlistData(
        _ rootData: Data,
        bundleID: String,
        isAllowed: Bool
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
            isAllowed: isAllowed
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
        var idx = 0
        while idx + 1 < entries.count {
            if let keyDict = entries[idx] as? [String: Any],
               let valDict = entries[idx + 1] as? [String: Any] {
                if extractBundleID(fromKey: keyDict) == bundleID || extractBundleID(fromValue: valDict) == bundleID {
                    return valDict["isAllowed"] as? Bool
                }
            }
            idx += 2
        }
        return nil
    }

    private static func extractBundleID(fromKey dict: [String: Any]) -> String? {
        if let bundle = dict["bundle"] as? [String: Any], let id = bundle["_0"] as? String {
            return id
        }
        return nil
    }

    private static func extractBundleID(fromValue dict: [String: Any]) -> String? {
        if let loc = dict["location"] as? [String: Any],
           let bundle = loc["bundle"] as? [String: Any],
           let id = bundle["_0"] as? String {
            return id
        }
        if let locs = dict["menuItemLocations"] as? [[String: Any]] {
            for item in locs {
                if let bundle = item["bundle"] as? [String: Any], let id = bundle["_0"] as? String {
                    return id
                }
            }
        }
        return nil
    }
}
