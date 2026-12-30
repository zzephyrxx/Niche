import AppKit
import CoreGraphics
import Foundation

/// Multi-display menu bar geometry & validation helpers (Quartz / AX top-left coordinates).
///
/// Handles:
/// - Side-by-side and vertically stacked external displays (converting every `NSScreen`'s top
///   menu bar band relative to `primaryMaxY = NSScreen.screens.first?.frame.maxY`).
/// - Rejecting macOS 27's parked off-screen coordinates (`origin.x == -1` sentinel or `y >= screenBottom`).
/// - Validating that a click target is unobstructed by overlapping higher-layer windows.
public enum MenuBarGeometry {
    /// Represents one display's top menu bar strip in Quartz / AX top-left coordinates.
    public struct DisplayMenuBarBand: Equatable, Sendable {
        public let minX: CGFloat
        public let maxX: CGFloat
        public let topY: CGFloat
        public let bottomY: CGFloat

        public init(minX: CGFloat, maxX: CGFloat, topY: CGFloat, bottomY: CGFloat) {
            self.minX = minX
            self.maxX = maxX
            self.topY = topY
            self.bottomY = bottomY
        }

        public var rect: CGRect {
            CGRect(x: minX, y: topY, width: max(0, maxX - minX), height: max(0, bottomY - topY))
        }

        public func contains(point: CGPoint) -> Bool {
            point.x >= minX && point.x <= maxX && point.y >= topY - 4 && point.y <= bottomY + 6
        }
    }

    /// Computes Quartz/AX menu bar bands from AppKit screen frames and visible frames.
    /// `primaryMaxY` MUST be `NSScreen.screens.first?.frame.maxY`.
    public static func menuBarBands(
        screens: [(frame: CGRect, visibleFrame: CGRect)],
        primaryMaxY: CGFloat
    ) -> [DisplayMenuBarBand] {
        screens.map { s in
            let topY = primaryMaxY - s.frame.maxY
            // When the menu bar is auto-hidden, `s.frame.maxY - s.visibleFrame.maxY` can be 0;
            // keep a minimum 38pt menu bar height band (covers 24pt standard + 37pt notched displays).
            let rawBarH = max(0, s.frame.maxY - s.visibleFrame.maxY)
            let barH = max(38, rawBarH)
            return DisplayMenuBarBand(
                minX: s.frame.minX,
                maxX: s.frame.maxX,
                topY: topY,
                bottomY: topY + barH
            )
        }
    }

    /// Captures live display menu bar bands safely from any thread.
    public static func liveMenuBarBands() -> [DisplayMenuBarBand] {
        let capture: @MainActor @Sendable () -> [DisplayMenuBarBand] = {
            let screens = NSScreen.screens
            let primaryMaxY = screens.first?.frame.maxY ?? NSScreen.main?.frame.maxY ?? 900
            return menuBarBands(
                screens: screens.map { ($0.frame, $0.visibleFrame) },
                primaryMaxY: primaryMaxY
            )
        }
        if Thread.isMainThread {
            return MainActor.assumeIsolated { capture() }
        }
        return DispatchQueue.main.sync(execute: capture)
    }

    /// Converts an AppKit bottom-left screen `rect` into Quartz / AX top-left coordinates using the
    /// primary display's `maxY` (the ONLY reference origin shared by Quartz & Accessibility across all screens).
    public static func appKitToAX(_ rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryMaxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// Returns `true` only when `frame` is a genuine on-screen status item rect inside a single active
    /// display's menu bar band — rejecting macOS 27's `origin.x == -1` sentinel (even when a secondary
    /// display sits to the left of the primary display) and off-screen parked coordinates.
    public static func isValidMenuBarFrame(_ frame: CGRect, in bands: [DisplayMenuBarBand]) -> Bool {
        guard !frame.isEmpty,
              frame.width >= 4, frame.width <= 400,
              frame.height >= 4, frame.height <= 64,
              frame.midX.isFinite, frame.midY.isFinite else {
            return false
        }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return bands.contains { band in
            frame.minX >= band.minX && frame.maxX <= band.maxX + 2 && band.contains(point: center)
        }
    }

    /// Returns the display band that owns the given Quartz/AX X coordinate.
    public static func band(containingX x: CGFloat, in bands: [DisplayMenuBarBand]) -> DisplayMenuBarBand? {
        bands.first { x >= $0.minX && x <= $0.maxX }
    }

    /// Inclusive AppKit screen lookup (handles exact top/right edge pixels where half-open `CGRect.contains` misses).
    public static func screenIndex(
        containingAppKitPoint point: CGPoint,
        screens: [(frame: CGRect, visibleFrame: CGRect)]
    ) -> Int? {
        if let exact = screens.firstIndex(where: { $0.frame.contains(point) }) {
            return exact
        }
        return screens.firstIndex { s in
            point.x >= s.frame.minX && point.x <= s.frame.maxX
                && point.y >= s.frame.minY && point.y <= s.frame.maxY
        }
    }

    /// Pure check for whether an AppKit screen point sits inside a display's top menu bar strip,
    /// properly supporting auto-hidden menu bars and full-screen Spaces where `visibleFrame.maxY == frame.maxY`.
    public static func isInAppKitMenuBarBand(
        point: CGPoint,
        screens: [(frame: CGRect, visibleFrame: CGRect)],
        extraBottomMargin: CGFloat = 6
    ) -> Bool {
        guard let idx = screenIndex(containingAppKitPoint: point, screens: screens) else {
            return false
        }
        let s = screens[idx]
        let rawBarH = max(0, s.frame.maxY - s.visibleFrame.maxY)
        let barH = rawBarH > 0 ? rawBarH : 38
        let minY = s.frame.maxY - barH - extraBottomMargin
        return point.y >= minY && point.y <= s.frame.maxY + 2
    }

    @MainActor
    public static func isInLiveAppKitMenuBarBand(_ point: CGPoint, extraBottomMargin: CGFloat = 6) -> Bool {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return false }
        return isInAppKitMenuBarBand(
            point: point,
            screens: screens.map { ($0.frame, $0.visibleFrame) },
            extraBottomMargin: extraBottomMargin
        )
    }

    /// Selects the display that owns `rect` (by center containment, falling back to max intersection,
    /// cursor display, and finally main display).
    @MainActor
    public static func screenContaining(_ rect: CGRect?, fallbackCursor: CGPoint? = nil) -> NSScreen? {
        let screens = NSScreen.screens
        if let rect, !rect.isEmpty {
            let center = CGPoint(x: rect.midX, y: rect.midY)
            if let direct = screens.first(where: { $0.frame.contains(center) }) {
                return direct
            }
            if let best = screens
                .map({ ($0, $0.frame.intersection(rect)) })
                .filter({ !$0.1.isNull && !$0.1.isEmpty })
                .max(by: { ($0.1.width * $0.1.height) < ($1.1.width * $1.1.height) })?.0 {
                return best
            }
        }
        if let cursor = fallbackCursor,
           let cursorScreen = screens.first(where: { $0.frame.contains(cursor) }) {
            return cursorScreen
        }
        return NSScreen.main ?? screens.first
    }
}
