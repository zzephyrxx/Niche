import AppKit
import ApplicationServices
import Foundation
import NicheCore

/// Zero-ScreenRecording unread badge reader modeled after Thaw 3's `HiddenAppBadges`.
///
/// Reuses Niche's existing Accessibility permission to inspect `com.apple.dock`'s `AXList`
/// (`AXApplicationDockItem` -> `AXStatusLabel`), mapping badges to bundle IDs via cached
/// `AXURL` bundle metadata and localized app name fallback.
///
/// Resource discipline:
/// - ZERO Screen Recording permission required.
/// - Runs AX queries off the main thread on a low-priority utility queue.
/// - Only runs a gentle 6-second coalesced timer when `triggerDotMonitoringEnabled == true`;
///   otherwise refreshes purely on-demand when the Alcove opens.
@MainActor
public final class DockBadgeMonitor {
    public private(set) var badgesByBundleID: [String: String] = [:]
    public var onBadgesChanged: (([String: String]) -> Void)?

    private var timer: Timer?
    private var isProbing = false
    private var isTimerEnabled = false

    private nonisolated static let urlBundleCacheLock = NSLock()
    private nonisolated(unsafe) static var urlBundleCache: [URL: String] = [:]

    public init() {}

    /// Pure badge-text normalizer (trims whitespace, caps 3+ digit counts to "99+", keeps "•").
    public nonisolated static func normalizeBadgeText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let num = Int(trimmed) {
            if num <= 0 { return nil }
            return num > 99 ? "99+" : "\(num)"
        }
        if trimmed.count > 4 {
            return String(trimmed.prefix(3)) + "…"
        }
        return trimmed
    }

    /// Starts or stops lightweight 6-second periodic polling (only needed when showing the red
    /// unread dot on Niche's menu bar icon while the Alcove is closed).
    public func setPeriodicMonitoringEnabled(_ enabled: Bool) {
        isTimerEnabled = enabled
        if enabled {
            if timer == nil {
                timer = Timer.scheduledTimer(withTimeInterval: 6.0, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.refreshAsync()
                    }
                }
                timer?.tolerance = 1.5
            }
            refreshAsync()
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        isTimerEnabled = false
    }

    /// Returns the normalized badge label for `bundleID` (checking any parent↔helper alias too).
    public func badge(forBundleID bundleID: String, aliases: [String] = []) -> String? {
        if let direct = badgesByBundleID[bundleID] { return direct }
        for alias in aliases {
            if let hit = badgesByBundleID[alias] { return hit }
        }
        return nil
    }

    /// Returns true if any bundle in `bundleIDs` currently carries a non-empty Dock badge.
    public func hasAnyBadge(forBundleIDs bundleIDs: Set<String>) -> Bool {
        for bid in bundleIDs where badgesByBundleID[bid] != nil {
            return true
        }
        return false
    }

    /// Performs an asynchronous, non-blocking read of Dock badges on a utility queue.
    public func refreshAsync() {
        guard AXDiscoveryService.isAccessibilityTrusted, !isProbing else { return }
        isProbing = true
        let runningNameMap: [String: String] = Dictionary(
            NSWorkspace.shared.runningApplications.compactMap { app -> (String, String)? in
                guard let name = app.localizedName, !name.isEmpty,
                      let bid = app.bundleIdentifier, !bid.isEmpty else { return nil }
                return (name, bid)
            },
            uniquingKeysWith: { first, _ in first }
        )

        Task.detached(priority: .utility) {
            let scanned = Self.scanDockBadges(runningNameToBundleID: runningNameMap)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isProbing = false
                if self.badgesByBundleID != scanned {
                    self.badgesByBundleID = scanned
                    self.onBadgesChanged?(scanned)
                }
            }
        }
    }

    /// Synchronous helper for unit testing or direct injection.
    func setBadgesForTesting(_ map: [String: String]) {
        badgesByBundleID = map
        onBadgesChanged?(map)
    }

    private nonisolated static func scanDockBadges(runningNameToBundleID: [String: String]) -> [String: String] {
        guard let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return [:]
        }
        let dockElem = AXUIElementCreateApplication(dockApp.processIdentifier)
        AXUIElementSetMessagingTimeout(dockElem, 0.15)
        guard let topChildren = AXDiscoveryService.copyAXValueStatic(dockElem, kAXChildrenAttribute) as? [AXUIElement] else {
            return [:]
        }
        var result: [String: String] = [:]
        for container in topChildren {
            AXUIElementSetMessagingTimeout(container, 0.12)
            let role = (AXDiscoveryService.copyAXValueStatic(container, kAXRoleAttribute) as? String) ?? ""
            guard role == (kAXListRole as String) else { continue }
            guard let dockItems = AXDiscoveryService.copyAXValueStatic(container, kAXChildrenAttribute) as? [AXUIElement] else {
                continue
            }
            for dockItem in dockItems {
                AXUIElementSetMessagingTimeout(dockItem, 0.08)
                guard let rawStatus = AXDiscoveryService.copyAXValueStatic(dockItem, "AXStatusLabel") as? String,
                      let badge = normalizeBadgeText(rawStatus) else {
                    continue
                }
                if let bid = resolveBundleID(forDockItem: dockItem, runningNameToBundleID: runningNameToBundleID) {
                    result[bid] = badge
                }
            }
        }
        return result
    }

    private nonisolated static func resolveBundleID(
        forDockItem item: AXUIElement,
        runningNameToBundleID: [String: String]
    ) -> String? {
        if let urlObj = AXDiscoveryService.copyAXValueStatic(item, kAXURLAttribute) {
            let url: URL? = {
                if let u = urlObj as? URL { return u }
                if let s = urlObj as? String { return URL(string: s) }
                return nil
            }()
            if let url {
                urlBundleCacheLock.lock()
                let cached = urlBundleCache[url]
                urlBundleCacheLock.unlock()
                if let cached {
                    if !cached.isEmpty { return cached }
                } else {
                    let bid = Bundle(url: url)?.bundleIdentifier ?? ""
                    urlBundleCacheLock.lock()
                    urlBundleCache[url] = bid
                    urlBundleCacheLock.unlock()
                    if !bid.isEmpty { return bid }
                }
            }
        }
        if let title = AXDiscoveryService.copyAXValueStatic(item, kAXTitleAttribute) as? String,
           let bid = runningNameToBundleID[title] {
            return bid
        }
        return nil
    }
}
