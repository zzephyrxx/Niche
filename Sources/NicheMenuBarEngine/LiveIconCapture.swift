import AppKit
import CoreGraphics
import Foundation
import NicheCore
import ScreenCaptureKit

/// Dual-mode crisp Retina icon provider — ZERO grayscale app-logo desaturation!
/// - **App Color Mode (Default)**: 2× Retina full-color `.app` icons (and native TIS icons for Input Method).
/// - **Native Monochrome Mode**: Uses ONLY authentic native monochrome menu bar icons:
///   1. Native TIS menu bar glyph for `com.apple.TextInputMenuAgent` (`menubarpinyin.pdf` / `pinyin.tiff` / `ABC`).
///   2. Authentic transparent-background template glyphs (`isTemplate = true`) extracted from the real
///      composited macOS menu bar strip via `ScreenCaptureKit` (`SCContentFilter(display:excludingWindows:)`),
///      persisted to `~/Library/Caches/Niche/glyphs/`.
///   3. Direct bundle template icon scan (`Contents/Resources/*status*`/`*menubar*`/`*template*`) as fallback.
///   4. Never applies an ugly grayscale filter to colorful Dock app logos!
@MainActor
public final class LiveIconCapture {
    private var colorCache: [String: NSImage] = [:]
    private var bundleTemplateCache: [String: NSImage?] = [:]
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

    private static var liveVerifiedGranted: Bool?

    /// Accurate Screen Recording permission check combining CoreGraphics preflight,
    /// zero-prompt `CGWindowListCopyWindowInfo` cross-process window-name visibility
    /// (which immediately reflects grants made while Niche is running, unlike cached
    /// `CGPreflightScreenCaptureAccess()`), and verified `ScreenCaptureKit` results.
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

    /// Zero-prompt live TCC check: macOS only exposes `kCGWindowName` for windows belonging
    /// to other applications when Screen Recording permission is currently active for this binary.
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

    /// Re-verifies Screen Recording status live against `ScreenCaptureKit` (called when the user
    /// opens Permissions settings, returns from System Settings, or explicitly clicks re-check).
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

    /// Resets ONLY Niche's own stale ad-hoc `ScreenCapture` TCC entry via Apple's documented
    /// `/usr/bin/tccutil reset ScreenCapture dev.niche.app` — strictly invoked only after explicit
    /// user confirmation when System Settings displays the old switch ON for an earlier build.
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

    public var cachedNativeGlyphCount: Int {
        Set(templateGlyphCache.keys.map { $0.split(separator: "#").first.map(String.init) ?? $0 }).count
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
            // 1. Real captured native monochrome menu bar glyph
            if let glyph = templateGlyphCache[item.id] ?? templateGlyphCache[item.key.bundleID] {
                return glyph
            }
            // 2. Native monochrome status/menu bar asset inside the app bundle (if shipped loose)
            if let bundleGlyph = bundleMenuBarTemplateIcon(for: item) {
                return bundleGlyph
            }
            // 3. Never muddy the app icon with a fake grayscale filter — keep crisp app icon until captured
            return colorAppIcon(for: item)

        case .appColor:
            return colorAppIcon(for: item)
        }
    }

    public func hasExtractedGlyph(for item: MenuBarItem) -> Bool {
        if item.isInputMethodItem { return true }
        return templateGlyphCache[item.id] != nil || templateGlyphCache[item.key.bundleID] != nil
    }

    public func clearExtractedGlyphs() {
        templateGlyphCache.removeAll()
        if let files = try? FileManager.default.contentsOfDirectory(at: diskCacheDir, includingPropertiesForKeys: nil) {
            for url in files { try? FileManager.default.removeItem(at: url) }
        }
    }

    /// Captures crisp background-stripped authentic native monochrome template glyphs (`isTemplate = true`)
    /// directly from the **composited Display menu bar strip** (CRITICAL on macOS 27: `layer == 24` Menubar
    /// window only contains the empty translucent backdrop without status icons — the composited display
    /// filter captures every real status bar icon cleanly!).
    ///
    /// - `includeHiddenFlaggedItems`: set `true` during a one-shot batch capture when hidden apps have been
    ///   temporarily unhidden on the menu bar and carry fresh live `frame`s.
    @discardableResult
    public func captureMonochromeGlyphs(
        for items: [MenuBarItem],
        avoidMinX: CGFloat = 0,
        onlyMissing: Bool = false,
        includeHiddenFlaggedItems: Bool = false
    ) async -> Int {
        guard Self.hasScreenRecordingPermission else { return 0 }
        guard let mainScreen = NSScreen.main else { return 0 }

        let eligible = items.filter { item in
            guard !item.isInputMethodItem else { return false }
            if !includeHiddenFlaggedItems && item.isInHiddenZone { return false }
            if onlyMissing && hasExtractedGlyph(for: item) { return false }
            guard item.frame.width >= 14 && item.frame.height >= 12 else { return false }
            guard item.frame.minX >= max(avoidMinX, 0) else { return false }
            // Skip super-wide live telemetry bars (e.g. 160pt network/CPU text bars)
            return item.frame.width <= 72
        }
        guard !eligible.isEmpty else { return 0 }

        let scale = mainScreen.backingScaleFactor
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            Self.liveVerifiedGranted = !content.displays.isEmpty
            guard let display = content.displays.first(where: { $0.frame.intersects(mainScreen.frame) }) ?? content.displays.first else {
                return 0
            }

            let mbH = max(mainScreen.frame.height - mainScreen.visibleFrame.maxY, 34)
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let cfg = SCStreamConfiguration()
            cfg.sourceRect = CGRect(x: 0, y: 0, width: display.frame.width, height: mbH)
            cfg.width = Int(display.frame.width * scale)
            cfg.height = Int(mbH * scale)
            cfg.showsCursor = false

            let cgBar = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)

            var capturedCount = 0
            for item in eligible {
                if let cgGlyph = Self.extractMonochromeTemplateCGImage(from: cgBar, itemFrame: item.frame, scale: scale) {
                    let ptSize = Self.fittedGlyphPointSize(
                        pixelWidth: cgGlyph.width,
                        pixelHeight: cgGlyph.height,
                        maxPointWidth: 23,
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

    // MARK: - App Bundle Loose Template Scanner (Zero Screen-Recording Fallback)

    private func bundleMenuBarTemplateIcon(for item: MenuBarItem) -> NSImage? {
        let bid = item.key.bundleID
        if let cached = bundleTemplateCache[bid] {
            return cached
        }
        guard let rawPath = item.appPath else {
            bundleTemplateCache[bid] = nil
            return nil
        }
        let appBundlePath = Self.resolveDisplayBundlePath(from: rawPath)
        let resDir = URL(fileURLWithPath: appBundlePath).appendingPathComponent("Contents/Resources", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: resDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            bundleTemplateCache[bid] = nil
            return nil
        }

        let keywords = ["menubar", "statusbar", "statusicon", "status_icon", "tray", "template"]
        let exts: Set<String> = ["pdf", "png", "tiff"]

        let candidate = files.first { url in
            let ext = url.pathExtension.lowercased()
            guard exts.contains(ext) else { return false }
            let lower = url.deletingPathExtension().lastPathComponent.lowercased()
            return keywords.contains(where: { lower.contains($0) })
        }

        if let url = candidate, let loaded = NSImage(contentsOf: url) {
            let size = NSSize(width: 20, height: 20)
            let copy = Self.rasterizeRetina(loaded, pointSize: size, scale: 2.0)
            copy.isTemplate = true
            bundleTemplateCache[bid] = copy
            return copy
        }

        bundleTemplateCache[bid] = nil
        return nil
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

    // MARK: - Background-Subtracted Native Monochrome Template Glyph Extraction

    /// Extracts a pure monochrome alpha mask (`rgba = (0,0,0,alpha)`) from a real menu bar icon crop by
    /// estimating per-row local wallpaper/bar background along left/right edges, then tightly cropping.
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
        // Require a genuine icon foreground contrast over the menu bar background
        guard maxDist > 42 else { return nil }

        let noiseFloor = max(16.0, maxDist * 0.14)
        let span = max(maxDist * 0.78 - noiseFloor, 28.0)

        var out = [UInt8](repeating: 0, count: w * h * 4)
        var minX = w, maxX = 0, minY = h, maxY = 0
        var litPixels = 0
        for y in 0..<h {
            for x in 0..<w {
                let norm = min(max((dists[y * w + x] - noiseFloor) / span, 0.0), 1.0)
                let a = UInt8((norm * 255.0).rounded())
                if a > 24 {
                    litPixels += 1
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
        guard maxX > minX + 4, maxY > minY + 4, litPixels >= 18 else { return nil }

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
        return NSSize(
            width: (w * scale).rounded(.toNearestOrAwayFromZero),
            height: (h * scale).rounded(.toNearestOrAwayFromZero)
        )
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
                maxPointWidth: 23,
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
