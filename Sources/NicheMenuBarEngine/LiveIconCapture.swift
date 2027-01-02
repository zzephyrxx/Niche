import AppKit
import Foundation
import NicheCore

/// Crisp 2× Retina application icon resolver with automatic dead-app cache pruning.
@MainActor
public final class LiveIconCapture {
    private var colorCache: [String: NSImage] = [:]
    public var nativeInputColorIcon: NSImage?

    public init() {}

    public func icon(for item: MenuBarItem) -> NSImage {
        if item.isInputMethodItem, let nativeInputColorIcon { return nativeInputColorIcon }
        return colorAppIcon(for: item)
    }

    /// Prunes cached icon bitmaps for applications no longer active, keeping idle RAM footprint lean.
    public func pruneCache(keepingBundleIDs activeBundleIDs: Set<String>) {
        guard colorCache.count > activeBundleIDs.count else { return }
        colorCache = colorCache.filter { activeBundleIDs.contains($0.key) }
    }

    public func clearCache() {
        colorCache.removeAll()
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
