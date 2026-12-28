import AppKit
import CoreGraphics
import Foundation
import NicheCore
import ScreenCaptureKit

/// Monochrome-first menu bar icon provider:
/// - **Monochrome Mode (Default)**: Extracts razor-sharp transparent-background template glyphs
///   (`isTemplate = true`, auto Light/Dark adaptive) directly from visible menu bar items via
///   ScreenCaptureKit (`layer == 24` Menubar window) and persists them to
///   `~/Library/Caches/Niche/glyphs/` so hidden icons ALWAYS retain their true monochrome menu bar
///   icon without colorful Dock-icon clutter or collapsed-frame corruption.
/// - For any item not yet captured (or when Screen Recording is off), converts the parent `.app`
///   icon into a clean desaturated monochrome fallback.
/// - **App Color Mode (Optional)**: Renders crisp 2× Retina full-color parent `.app` icons.
@MainActor
public final class LiveIconCapture {
    private var colorCache: [String: NSImage] = [:]
    private var monochromeFallbackCache: [String: NSImage] = [:]
    private var templateGlyphCache: [String: NSImage] = [:]
    private var nativeInputColorIcon: NSImage?
    private var nativeInputMonochromeIcon: NSImage?
    private let diskCacheDir: URL

    public init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches")
        self.diskCacheDir = caches
            .appendingPathComponent("Niche", isDirectory: true)
            .appendingPathComponent("glyphs", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskCacheDir, withIntermediateDirectories: true)
        preloadDiskGlyphs()
    }

    public static var hasScreenRecordingPermission: Bool {
        CGPreflightScreenCaptureAccess()
    }

    public static func requestScreenRecordingPermission() {
        _ = CGRequestScreenCaptureAccess()
    }

    public static func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Stores the REAL native macOS input source icons fetched via `InputSourceBridge`
    /// (`kTISPropertyBundleID` `.app` icon / `kTISPropertyIconImageURL` / `kTISPropertyIconRef`).
    public func updateNativeInputMethodIcons(colorIcon: NSImage?, monochromeIcon: NSImage?) {
        nativeInputColorIcon = colorIcon
        nativeInputMonochromeIcon = monochromeIcon
    }

    public func icon(for item: MenuBarItem, style: IconRenderStyle) -> NSImage {
        if item.isInputMethodItem {
            switch style {
            case .appColor:
                if let native = nativeInputColorIcon ?? nativeInputMonochromeIcon {
                    return native
                }
            case .monochrome:
                if let native = nativeInputMonochromeIcon ?? nativeInputColorIcon {
                    return native
                }
            }
            let cfg = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
            let sym = NSImage(systemSymbolName: "globe", accessibilityDescription: "输入法")?
                .withSymbolConfiguration(cfg) ?? NSImage()
            sym.isTemplate = true
            return sym
        }
        switch style {
        case .monochrome:
            if let glyph = templateGlyphCache[item.id] ?? templateGlyphCache[item.key.bundleID] {
                return glyph
            }
            return monochromeFallbackIcon(for: item)
        case .appColor:
            return colorAppIcon(for: item)
        }
    }

    public func hasExtractedGlyph(for item: MenuBarItem) -> Bool {
        templateGlyphCache[item.id] != nil || templateGlyphCache[item.key.bundleID] != nil
    }

    public func clearExtractedGlyphs() {
        templateGlyphCache.removeAll()
        if let files = try? FileManager.default.contentsOfDirectory(at: diskCacheDir, includingPropertiesForKeys: nil) {
            for url in files { try? FileManager.default.removeItem(at: url) }
        }
    }

    /// Captures crisp background-stripped monochrome template glyphs (`isTemplate = true`) for all
    /// currently visible top-bar items, avoiding LiveActivity/overflow overlaps, and caches to disk.
    @discardableResult
    public func captureMonochromeGlyphs(
        for items: [MenuBarItem],
        avoidMinX: CGFloat = 0,
        onlyMissing: Bool = false
    ) async -> Int {
        guard Self.hasScreenRecordingPermission else { return 0 }
        guard let mainScreen = NSScreen.main else { return 0 }

        let eligible = items.filter { item in
            guard !item.isInHiddenZone else { return false }
            if onlyMissing && hasExtractedGlyph(for: item) { return false }
            guard item.frame.width >= 14 && item.frame.height >= 12 else { return false }
            guard item.frame.minX >= max(avoidMinX, 0) else { return false }
            // Skip super-wide live telemetry bars (e.g. 160pt network/CPU strings)
            return item.frame.width <= 72
        }
        guard !eligible.isEmpty else { return 0 }

        let scale = mainScreen.backingScaleFactor
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let cgBar: CGImage
            if let barWin = content.windows.first(where: {
                $0.windowLayer == 24 && $0.frame.width > 800 && $0.frame.height <= 44
            }) {
                let filter = SCContentFilter(desktopIndependentWindow: barWin)
                let cfg = SCStreamConfiguration()
                cfg.width = Int(barWin.frame.width * scale)
                cfg.height = Int(barWin.frame.height * scale)
                cfg.showsCursor = false
                cgBar = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            } else if let display = content.displays.first(where: { $0.frame.intersects(mainScreen.frame) }) ?? content.displays.first {
                let mbH = max(mainScreen.frame.height - mainScreen.visibleFrame.maxY, 28)
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let cfg = SCStreamConfiguration()
                cfg.sourceRect = CGRect(x: 0, y: 0, width: display.frame.width, height: mbH)
                cfg.width = Int(display.frame.width * scale)
                cfg.height = Int(mbH * scale)
                cfg.showsCursor = false
                cgBar = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            } else {
                return 0
            }

            var capturedCount = 0
            for item in eligible {
                if let cgGlyph = Self.extractMonochromeTemplateCGImage(from: cgBar, itemFrame: item.frame, scale: scale) {
                    let ptSize = Self.fittedGlyphPointSize(
                        pixelWidth: cgGlyph.width,
                        pixelHeight: cgGlyph.height,
                        maxPointWidth: 24,
                        maxPointHeight: 19
                    )
                    let templateImg = Self.makeTemplateNSImage(from: cgGlyph, pointSize: ptSize)
                    templateGlyphCache[item.id] = templateImg
                    templateGlyphCache[item.key.bundleID] = templateImg
                    saveGlyphToDisk(cgGlyph, key: item.id)
                    capturedCount += 1
                }
            }
            return capturedCount
        } catch {
            return 0
        }
    }

    // MARK: - Fallback Icons

    private func colorAppIcon(for item: MenuBarItem) -> NSImage {
        if let cached = colorCache[item.key.bundleID] {
            return cached
        }
        let raw = rawAppIcon(for: item)
        let crisp = Self.rasterizeRetina(raw, pointSize: NSSize(width: 30, height: 30), scale: 2.0)
        colorCache[item.key.bundleID] = crisp
        return crisp
    }

    private func monochromeFallbackIcon(for item: MenuBarItem) -> NSImage {
        if let cached = monochromeFallbackCache[item.key.bundleID] {
            return cached
        }
        if item.key.bundleID == "com.apple.TextInputMenuAgent" {
            let cfg = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
            let sym = NSImage(systemSymbolName: "globe", accessibilityDescription: "输入法")?
                .withSymbolConfiguration(cfg) ?? NSImage()
            sym.isTemplate = true
            monochromeFallbackCache[item.key.bundleID] = sym
            return sym
        }
        let color = colorAppIcon(for: item)
        let mono = desaturateIcon(color) ?? color
        monochromeFallbackCache[item.key.bundleID] = mono
        return mono
    }

    private func rawAppIcon(for item: MenuBarItem) -> NSImage {
        if item.key.bundleID == "com.apple.TextInputMenuAgent" {
            let cfg = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
            return NSImage(systemSymbolName: "globe", accessibilityDescription: "输入法")?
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

    /// Zero-overhead CoreGraphics desaturation (~0 MB RAM vs ~22 MB for GPU CIContext).
    private func desaturateIcon(_ source: NSImage) -> NSImage? {
        guard let cgSource = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let w = cgSource.width
        let h = cgSource.height
        guard w > 0, h > 0 else { return nil }

        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Rec.709 luminance desaturation in place (premultiplied-safe)
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let a = rgba[i + 3]
            guard a > 0 else { continue }
            let lum = UInt8(min(255.0, (0.2126 * Double(rgba[i]) + 0.7152 * Double(rgba[i + 1]) + 0.0722 * Double(rgba[i + 2])).rounded()))
            rgba[i] = lum
            rgba[i + 1] = lum
            rgba[i + 2] = lum
        }
        guard let outCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: outCG, size: NSSize(width: 22, height: 22))
    }

    // MARK: - Background-Subtracted Template Glyph Extraction

    /// Extracts a pure monochrome alpha mask (`rgba = (0,0,0,alpha)`) from a menu bar icon crop by
    /// estimating per-row local wallpaper background along left/right edges, then tightly cropping.
    nonisolated private static func extractMonochromeTemplateCGImage(
        from cgBar: CGImage,
        itemFrame: CGRect,
        scale: CGFloat
    ) -> CGImage? {
        let rx = max(0, Int(floor(itemFrame.minX * scale)))
        let ry = max(0, Int(floor(itemFrame.minY * scale)))
        let rw = min(cgBar.width - rx, Int(ceil(itemFrame.width * scale)))
        let rh = min(cgBar.height - ry, Int(ceil(itemFrame.height * scale)))
        guard rw > 8, rh > 8,
              let crop = cgBar.cropping(to: CGRect(x: rx, y: ry, width: rw, height: rh)) else {
            return nil
        }

        let w = crop.width
        let h = crop.height
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Per-row local background estimate (handles vertical translucent menu bar gradients cleanly)
        var bgR = [Double](repeating: 0, count: h)
        var bgG = [Double](repeating: 0, count: h)
        var bgB = [Double](repeating: 0, count: h)
        for y in 0..<h {
            let sampleXs = [0, 1, max(0, w - 2), max(0, w - 1)]
            var sr = 0.0, sg = 0.0, sb = 0.0
            for x in sampleXs {
                let idx = (y * w + x) * 4
                sr += Double(rgba[idx])
                sg += Double(rgba[idx + 1])
                sb += Double(rgba[idx + 2])
            }
            let c = Double(sampleXs.count)
            bgR[y] = sr / c
            bgG[y] = sg / c
            bgB[y] = sb / c
        }

        var maxDist = 0.0
        var dists = [Double](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let idx = (y * w + x) * 4
                let dr = Double(rgba[idx]) - bgR[y]
                let dg = Double(rgba[idx + 1]) - bgG[y]
                let db = Double(rgba[idx + 2]) - bgB[y]
                let d = sqrt(dr * dr + dg * dg + db * db)
                dists[y * w + x] = d
                if x >= 2 && x < w - 2 && y >= 2 && y < h - 2 && d > maxDist {
                    maxDist = d
                }
            }
        }
        guard maxDist > 36 else { return nil }

        let noiseFloor = max(16.0, maxDist * 0.14)
        let span = max(maxDist * 0.78 - noiseFloor, 28.0)

        var out = [UInt8](repeating: 0, count: w * h * 4)
        var minX = w, maxX = 0, minY = h, maxY = 0
        for y in 0..<h {
            for x in 0..<w {
                let norm = min(max((dists[y * w + x] - noiseFloor) / span, 0.0), 1.0)
                let a = UInt8((norm * 255.0).rounded())
                if a > 22 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
                let idx = (y * w + x) * 4
                // Pure black mask with exact alpha — AppKit tints automatically when `isTemplate = true`
                out[idx] = 0
                out[idx + 1] = 0
                out[idx + 2] = 0
                out[idx + 3] = a
            }
        }
        guard maxX > minX + 4, maxY > minY + 4 else { return nil }

        guard let outCtx = CGContext(
            data: &out,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let fullOut = outCtx.makeImage() else {
            return nil
        }

        let pad = 2
        let cx = max(0, minX - pad)
        let cy = max(0, minY - pad)
        let cw = min(w - cx, maxX - minX + 1 + pad * 2)
        let ch = min(h - cy, maxY - minY + 1 + pad * 2)
        return fullOut.cropping(to: CGRect(x: cx, y: cy, width: cw, height: ch))
    }

    private static func fittedGlyphPointSize(
        pixelWidth: Int,
        pixelHeight: Int,
        maxPointWidth: CGFloat,
        maxPointHeight: CGFloat
    ) -> NSSize {
        let w = max(CGFloat(pixelWidth), 1)
        let h = max(CGFloat(pixelHeight), 1)
        let scale = min(maxPointWidth / w, maxPointHeight / h)
        return NSSize(width: (w * scale).rounded(.toNearestOrAwayFromZero),
                      height: (h * scale).rounded(.toNearestOrAwayFromZero))
    }

    private static func makeTemplateNSImage(from cgGlyph: CGImage, pointSize: NSSize) -> NSImage {
        let img = NSImage(cgImage: cgGlyph, size: pointSize)
        img.isTemplate = true
        return img
    }

    // MARK: - Persistent Disk Cache

    private func diskFileURL(for key: String) -> URL {
        let safe = key.replacingOccurrences(of: "/", with: "_")
        return diskCacheDir.appendingPathComponent("\(safe).png")
    }

    private func saveGlyphToDisk(_ cgGlyph: CGImage, key: String) {
        let rep = NSBitmapImageRep(cgImage: cgGlyph)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: diskFileURL(for: key), options: .atomic)
    }

    private func preloadDiskGlyphs() {
        guard let files = try? FileManager.default.contentsOfDirectory(at: diskCacheDir, includingPropertiesForKeys: nil) else {
            return
        }
        for url in files where url.pathExtension == "png" {
            let key = url.deletingPathExtension().lastPathComponent
            guard let data = try? Data(contentsOf: url),
                  let rep = NSBitmapImageRep(data: data),
                  let cg = rep.cgImage else {
                continue
            }
            let ptSize = Self.fittedGlyphPointSize(
                pixelWidth: cg.width,
                pixelHeight: cg.height,
                maxPointWidth: 24,
                maxPointHeight: 19
            )
            let img = Self.makeTemplateNSImage(from: cg, pointSize: ptSize)
            templateGlyphCache[key] = img
            if let hashIdx = key.firstIndex(of: "#") {
                templateGlyphCache[String(key[..<hashIdx])] = img
            }
        }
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
