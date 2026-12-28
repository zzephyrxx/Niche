import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import NicheCore
import ScreenCaptureKit

/// Dual-mode crisp Retina icon provider — ZERO grayscale app-logo desaturation!
/// - **App Color Mode (Default)**: 2× Retina full-color `.app` icons (and native TIS icons for Input Method).
/// - **Native Monochrome Mode**: Uses ONLY authentic native monochrome menu bar icons:
///   1. Native TIS menu bar glyph for `com.apple.TextInputMenuAgent`.
///   2. Authentic transparent-background template glyphs (`isTemplate = true`) extracted from the real
///      composited macOS menu bar strip via `ScreenCaptureKit` with:
///      - **Strict non-overlap + live `AXUIElementCopyElementAtPosition` ownership verification**
///        (eliminates hidden/stacked parking-zone collisions on macOS 27!).
///      - **Top/bottom pure-padding median vertical background gradient estimation**
///        (eliminates horizontal banding streaks when icons sit near slot edges!).
///      - **Dirty-crop rejection** so noisy/occluded crops are NEVER cached as garbled blobs.
///   3. Direct app bundle loose template asset scan (`*menubar*`/`*statusbar*`/`*template*`) as fallback.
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
        let nicheRoot = caches.appendingPathComponent("Niche", isDirectory: true)
        // Migrate cleanly from legacy v1 cache (which could contain stacked/striped crops) to v2
        let legacyDir = nicheRoot.appendingPathComponent("glyphs", isDirectory: true)
        if FileManager.default.fileExists(atPath: legacyDir.path) {
            try? FileManager.default.removeItem(at: legacyDir)
        }
        self.diskCacheDir = nicheRoot.appendingPathComponent("glyphs_v2", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskCacheDir, withIntermediateDirectories: true)
        preloadDiskGlyphs()
    }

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

    public var cachedNativeGlyphCount: Int {
        Set(templateGlyphCache.keys.map { $0.split(separator: "#").first.map(String.init) ?? $0 }).count
    }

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
            if let bundleGlyph = bundleMenuBarTemplateIcon(for: item) {
                return bundleGlyph
            }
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

    /// Captures clean, uncorrupted native monochrome menu bar glyphs directly from the composited
    /// display menu bar strip, strictly verifying **non-overlap** AND **topmost AX ownership**
    /// at each icon's center so hidden/parked/occluded icons NEVER produce garbled stripes!
    @discardableResult
    public func captureMonochromeGlyphs(
        for items: [MenuBarItem],
        allKnownFrames: [MenuBarItem]? = nil,
        avoidMinX: CGFloat = 0,
        onlyMissing: Bool = false,
        includeHiddenFlaggedItems: Bool = false
    ) async -> Int {
        guard Self.hasScreenRecordingPermission else { return 0 }
        guard let mainScreen = NSScreen.main else { return 0 }

        let referenceItems = allKnownFrames ?? items
        let eligible = items.filter { item in
            guard !item.isInputMethodItem else { return false }
            if !includeHiddenFlaggedItems && item.isInHiddenZone { return false }
            if onlyMissing && hasExtractedGlyph(for: item) { return false }
            guard item.frame.width >= 14 && item.frame.height >= 12 && item.frame.width <= 72 else { return false }
            guard item.frame.minX >= max(avoidMinX + 4, mainScreen.frame.minX + 4),
                  item.frame.maxX <= mainScreen.frame.maxX - 4 else { return false }

            // 1. Strict non-overlap check: reject icons colliding in macOS 27's hidden parking pile!
            let overlapsAnother = referenceItems.contains { other in
                other.id != item.id
                    && other.frame.width >= 12
                    && abs(other.frame.minY - item.frame.minY) < 12
                    && (min(other.frame.maxX, item.frame.maxX) - max(other.frame.minX, item.frame.minX)) > 4
            }
            if overlapsAnother { return false }

            // 2. Topmost visual ownership verification via live AX hit-test at center of icon
            guard Self.isTopmostVisibleAtFrameCenter(item) else { return false }
            return true
        }
        guard !eligible.isEmpty else { return 0 }

        let scale = mainScreen.backingScaleFactor
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            Self.liveVerifiedGranted = !content.displays.isEmpty
            let screenNum = mainScreen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            guard let display = content.displays.first(where: { $0.displayID == screenNum })
                ?? content.displays.first(where: { $0.frame.intersects(mainScreen.frame) })
                ?? content.displays.first else {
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
                // Convert global AX X to display-local X cleanly for multi-monitor setups
                let localFrame = CGRect(
                    x: item.frame.minX - display.frame.minX,
                    y: item.frame.minY,
                    width: item.frame.width,
                    height: item.frame.height
                )
                if let cgGlyph = Self.extractMonochromeTemplateCGImage(
                    from: cgBar,
                    itemFrame: localFrame,
                    barHeightPt: mbH,
                    scale: scale
                ) {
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

    /// Confirms the pixel at `(item.frame.midX, item.frame.midY)` is actually visibly owned by `item.pid`
    /// (or MenuBarAgent container without another app sitting on top of it).
    private static func isTopmostVisibleAtFrameCenter(_ item: MenuBarItem) -> Bool {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.05)
        var rawElem: AXUIElement?
        let cx = Float(item.frame.midX)
        let cy = Float(item.frame.midY)
        guard AXUIElementCopyElementAtPosition(sys, cx, cy, &rawElem) == .success,
              let elem = rawElem else {
            return false
        }
        var hitPID: pid_t = 0
        guard AXUIElementGetPid(elem, &hitPID) == .success, hitPID != 0 else {
            return false
        }
        if hitPID == item.pid {
            return true
        }
        // On macOS 27, MenuBarAgent may report as the container for valid status items,
        // whereas hitting ANY OTHER third-party app or frontmost app menu bar means occluded!
        if let hitApp = NSRunningApplication(processIdentifier: hitPID),
           hitApp.bundleIdentifier == "com.apple.MenuBarAgent" {
            return true
        }
        return false
    }

    // MARK: - App Bundle Loose Template Scanner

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

    // MARK: - Stripe-Free Top/Bottom Median Gradient Template Glyph Extractor

    /// Extracts a razor-sharp monochrome alpha mask (`rgba = (0,0,0,alpha)`) from a real menu bar crop:
    /// - Uses the **top 2px and bottom 2px full-menu-bar padding bands** (which macOS ALWAYS leaves clear
    ///   above/below every 16–18pt status icon) to compute a smooth median vertical background gradient
    ///   `bgTop → bgBot`, completely eliminating the horizontal-stripe artifact caused by icons near
    ///   left/right slot borders!
    /// - Rejects noisy/occluded crops cleanly instead of persisting garbled blobs.
    nonisolated private static func extractMonochromeTemplateCGImage(
        from cgBar: CGImage,
        itemFrame: CGRect,
        barHeightPt: CGFloat,
        scale: CGFloat
    ) -> CGImage? {
        // Crop the full vertical height of the menu bar strip at this item's horizontal span
        // so rows 0..2 and (h-3)..(h-1) are guaranteed clean top/bottom menu bar background!
        let insetX: CGFloat = itemFrame.width >= 28 ? 2.0 : 1.0
        let rx = max(0, Int(floor((itemFrame.minX + insetX) * scale)))
        let rw = min(cgBar.width - rx, Int(ceil((itemFrame.width - insetX * 2) * scale)))
        let fullBarH = min(cgBar.height, Int(ceil(barHeightPt * scale)))
        guard rw > 10, fullBarH > 16,
              let crop = cgBar.cropping(to: CGRect(x: rx, y: 0, width: rw, height: fullBarH)) else {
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

        // Estimate clean top & bottom background RGB via median across top 3 rows and bottom 3 rows
        func medianRGB(rows: Range<Int>) -> (Double, Double, Double) {
            var rs: [UInt8] = []
            var gs: [UInt8] = []
            var bs: [UInt8] = []
            rs.reserveCapacity(w * rows.count)
            gs.reserveCapacity(w * rows.count)
            bs.reserveCapacity(w * rows.count)
            for y in rows {
                for x in 0..<w {
                    let idx = (y * w + x) * 4
                    rs.append(rgba[idx])
                    gs.append(rgba[idx + 1])
                    bs.append(rgba[idx + 2])
                }
            }
            rs.sort(); gs.sort(); bs.sort()
            let mid = rs.count / 2
            return (Double(rs[mid]), Double(gs[mid]), Double(bs[mid]))
        }

        let topBandCount = min(3, max(1, h / 8))
        let topBG = medianRGB(rows: 0..<topBandCount)
        let botBG = medianRGB(rows: (h - topBandCount)..<h)

        // Check how uniform the background itself is (high noise in top/bottom bands = busy wallpaper)
        var bgNoiseSum = 0.0
        var bgNoiseCount = 0
        for y in 0..<topBandCount {
            for x in 0..<w {
                let idx = (y * w + x) * 4
                let dr = Double(rgba[idx]) - topBG.0
                let dg = Double(rgba[idx + 1]) - topBG.1
                let db = Double(rgba[idx + 2]) - topBG.2
                bgNoiseSum += sqrt(dr * dr + dg * dg + db * db)
                bgNoiseCount += 1
            }
        }
        let avgBGNoise = bgNoiseCount > 0 ? (bgNoiseSum / Double(bgNoiseCount)) : 0.0

        // Compute per-pixel distance from the smooth vertical background gradient
        var dists = [Double](repeating: 0, count: w * h)
        var maxDist = 0.0
        let activeTopY = topBandCount
        let activeBotY = h - topBandCount
        for y in 0..<h {
            let t = h > 1 ? Double(y) / Double(h - 1) : 0.0
            let br = topBG.0 + (botBG.0 - topBG.0) * t
            let bg = topBG.1 + (botBG.1 - topBG.1) * t
            let bb = topBG.2 + (botBG.2 - topBG.2) * t
            for x in 0..<w {
                let idx = (y * w + x) * 4
                let dr = Double(rgba[idx]) - br
                let dg = Double(rgba[idx + 1]) - bg
                let db = Double(rgba[idx + 2]) - bb
                let d = sqrt(dr * dr + dg * dg + db * db)
                dists[y * w + x] = d
                if y >= activeTopY && y < activeBotY && x >= 1 && x < w - 1 && d > maxDist {
                    maxDist = d
                }
            }
        }

        // Require clear contrast well above background noise
        guard maxDist > max(48.0, avgBGNoise * 3.2) else { return nil }

        let noiseFloor = max(20.0, avgBGNoise * 2.1, maxDist * 0.18)
        let span = max(maxDist * 0.80 - noiseFloor, 28.0)

        var out = [UInt8](repeating: 0, count: w * h * 4)
        var minX = w, maxX = 0, minY = h, maxY = 0
        var litPixels = 0
        var edgeTouchRows = 0

        for y in activeTopY..<activeBotY {
            var rowTouchedBothEdges = false
            let leftNorm = min(max((dists[y * w] - noiseFloor) / span, 0.0), 1.0)
            let rightNorm = min(max((dists[y * w + (w - 1)] - noiseFloor) / span, 0.0), 1.0)
            if leftNorm > 0.35 && rightNorm > 0.35 {
                rowTouchedBothEdges = true
            }
            if rowTouchedBothEdges { edgeTouchRows += 1 }

            for x in 0..<w {
                let norm = min(max((dists[y * w + x] - noiseFloor) / span, 0.0), 1.0)
                let a = UInt8((norm * 255.0).rounded())
                if a > 30 {
                    litPixels += 1
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
                let idx = (y * w + x) * 4
                out[idx] = 0
                out[idx + 1] = 0
                out[idx + 2] = 0
                out[idx + 3] = a
            }
        }

        // Dirty-crop guard: reject crops filled with horizontal streaks or noisy wallpaper bleed
        let activeArea = max(1, w * (activeBotY - activeTopY))
        let fillRatio = Double(litPixels) / Double(activeArea)
        guard maxX > minX + 4,
              maxY > minY + 4,
              litPixels >= 24,
              fillRatio <= 0.62,
              edgeTouchRows <= 2 else {
            return nil
        }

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
