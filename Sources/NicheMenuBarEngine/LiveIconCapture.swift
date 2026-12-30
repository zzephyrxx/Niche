import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import NicheCore
import ScreenCaptureKit

/// Retina application icons and optional glass backdrop luminance sampling.
@MainActor
public final class LiveIconCapture {
    private var colorCache: [String: NSImage] = [:]
    public var nativeInputColorIcon: NSImage?

    public init() {}

    private static var liveVerifiedGranted: Bool?

    /// Accurate Screen Recording permission check combining CoreGraphics preflight,
    /// zero-prompt `CGWindowListCopyWindowInfo` cross-process window-name visibility,
    /// and verified `ScreenCaptureKit` results.
    public static var hasScreenRecordingPermission: Bool {
        if CGPreflightScreenCaptureAccess() {
            liveVerifiedGranted = true
            return true
        }
        if liveVerifiedGranted == true {
            return true
        }
        if hasLiveWindowNameAccess() {
            liveVerifiedGranted = true
            return true
        }
        return false
    }

    private static func hasLiveWindowNameAccess() -> Bool {
        let myPID = ProcessInfo.processInfo.processIdentifier
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        for info in list {
            guard let pid = info[kCGWindowOwnerPID as String] as? Int32, pid != myPID else { continue }
            let owner = info[kCGWindowOwnerName as String] as? String ?? ""
            if owner == "Window Server" || owner == "Dock" || owner == "Control Center" {
                continue
            }
            if let name = info[kCGWindowName as String] as? String, !name.isEmpty {
                return true
            }
        }
        return false
    }

    @discardableResult
    public static func verifyScreenRecordingLive(allowScreenCaptureKitProbe: Bool = false) async -> Bool {
        if CGPreflightScreenCaptureAccess() || hasLiveWindowNameAccess() {
            liveVerifiedGranted = true
            return true
        }
        guard allowScreenCaptureKitProbe else {
            liveVerifiedGranted = false
            return false
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let ok = !content.displays.isEmpty
            liveVerifiedGranted = ok
            return ok
        } catch {
            liveVerifiedGranted = false
            return false
        }
    }

    /// Lightweight zero-Metal behind-panel luminance check for Clear Liquid Glass text contrast.
    public static func probeRegionIsDark(screenRect: NSRect) async -> Bool? {
        guard hasScreenRecordingPermission, screenRect.width >= 40, screenRect.height >= 40 else {
            return nil
        }
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(screenRect) }) ?? NSScreen.main else {
            return nil
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let screenNum = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            guard let display = content.displays.first(where: { $0.displayID == screenNum }) ?? content.displays.first else {
                return nil
            }
            let myPID = ProcessInfo.processInfo.processIdentifier
            let myApps = content.applications.filter { $0.processID == myPID }
            let filter = SCContentFilter(display: display, excludingApplications: myApps, exceptingWindows: [])

            let localX = max(0, screenRect.minX - screen.frame.minX)
            let localY = max(0, screen.frame.maxY - screenRect.maxY)
            let capW = min(display.frame.width - localX, screenRect.width)
            let capH = min(display.frame.height - localY, screenRect.height)
            guard capW >= 24, capH >= 24 else { return nil }

            let cfg = SCStreamConfiguration()
            cfg.sourceRect = CGRect(x: localX, y: localY, width: capW, height: capH)
            cfg.width = 24
            cfg.height = 24
            cfg.showsCursor = false

            let cg = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            return averageLuma(of: cg) < 0.50
        } catch {
            return nil
        }
    }

    private nonisolated static func averageLuma(of image: CGImage) -> Double {
        let side = 16
        var buf = [UInt8](repeating: 0, count: side * side * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buf,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return 0.5
        }
        ctx.interpolationQuality = .low
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        var sum = 0.0
        for i in 0..<(side * side) {
            let idx = i * 4
            sum += 0.2126 * Double(buf[idx]) + 0.7152 * Double(buf[idx + 1]) + 0.0722 * Double(buf[idx + 2])
        }
        return sum / (Double(side * side) * 255.0)
    }

    public static func resetStaleScreenRecordingEntry() async -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier, bundleID == "dev.niche.app" else {
            return false
        }
        liveVerifiedGranted = false
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
                proc.arguments = ["reset", "ScreenCapture", bundleID]
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    continuation.resume(returning: proc.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    public static func requestScreenRecordingPermission() {
        _ = CGRequestScreenCaptureAccess()
    }

    public static func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    public func icon(for item: MenuBarItem) -> NSImage {
        if item.isInputMethodItem, let nativeInputColorIcon { return nativeInputColorIcon }
        return colorAppIcon(for: item)
    }

    // MARK: - Color App Icons

    private func colorAppIcon(for item: MenuBarItem) -> NSImage {
        if let cached = colorCache[item.key.bundleID] {
            return cached
        }
        let raw = rawAppIcon(for: item)
        let crisp = Self.rasterizeRetina(raw, pointSize: NSSize(width: 30, height: 30), scale: 2.0)
        colorCache[item.key.bundleID] = crisp
        return crisp
    }

    private func rawAppIcon(for item: MenuBarItem) -> NSImage {
        if item.isInputMethodItem {
            let cfg = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
            return NSImage(systemSymbolName: "globe", accessibilityDescription: L10n.t("输入法", "Input Method"))?
                .withSymbolConfiguration(cfg) ?? NSImage()
        }
        if let path = item.appPath {
            return NSWorkspace.shared.icon(forFile: Self.resolveDisplayBundlePath(from: path))
        }
        if let running = NSRunningApplication(processIdentifier: item.pid), let icon = running.icon {
            return icon
        }
        let cfg = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        return NSImage(systemSymbolName: "app.dashed", accessibilityDescription: item.appName)?
            .withSymbolConfiguration(cfg) ?? NSImage()
    }

    private static func resolveDisplayBundlePath(from path: String) -> String {
        if let range = path.range(of: ".app/Contents/") {
            let parentApp = String(path[..<range.lowerBound]) + ".app"
            if FileManager.default.fileExists(atPath: parentApp) {
                return parentApp
            }
        }
        return path
    }

    private static func rasterizeRetina(_ source: NSImage, pointSize: NSSize, scale: CGFloat) -> NSImage {
        if source.isTemplate {
            let copy = source.copy() as? NSImage ?? source
            copy.size = pointSize
            return copy
        }
        let pxW = Int(pointSize.width * scale)
        let pxH = Int(pointSize.height * scale)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW,
            pixelsHigh: pxH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return source
        }
        rep.size = pointSize

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            source.draw(
                in: NSRect(origin: .zero, size: pointSize),
                from: .zero,
                operation: .sourceOver,
                fraction: 1.0
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: pointSize)
        out.addRepresentation(rep)
        return out
    }
}
