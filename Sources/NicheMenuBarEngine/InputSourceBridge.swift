import AppKit
import Carbon
import Foundation
import NicheCore

@MainActor
public final class InputSourceBridge {
    public private(set) var sources: [InputSourceInfo] = []
    public var onSourcesChanged: (([InputSourceInfo]) -> Void)?

    private nonisolated(unsafe) var observer: NSObjectProtocol?
    private var iconCache: [String: NSImage] = [:]

    public init() {
        refresh()
        observer = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.refresh()
                self.onSourcesChanged?(self.sources)
            }
        }
    }

    deinit {
        if let observer {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    public func refresh() {
        let filter: [String: Any] = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsSelectCapable as String: true
        ]
        guard let cfList = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue(),
              let rawSources = cfList as? [TISInputSource] else {
            sources = []
            return
        }

        var items: [InputSourceInfo] = []
        for src in rawSources {
            guard let idPtr = TISGetInputSourceProperty(src, kTISPropertyInputSourceID),
                  let namePtr = TISGetInputSourceProperty(src, kTISPropertyLocalizedName) else {
                continue
            }
            let id = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
            let name = Unmanaged<CFString>.fromOpaque(namePtr).takeUnretainedValue() as String
            var isSelected = false
            if let selPtr = TISGetInputSourceProperty(src, kTISPropertyInputSourceIsSelected) {
                isSelected = CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(selPtr).takeUnretainedValue())
            }
            items.append(InputSourceInfo(
                id: id,
                localizedName: name,
                shortBadge: Self.badge(for: id, name: name),
                isSelected: isSelected
            ))
        }
        sources = items
    }

    /// Loads the REAL macOS native icon for the currently selected input source — NEVER synthesized!
    /// - `preferAppIcon == true` (alcove): uses third-party IME `.app` icon (e.g. WeChat Input /
    ///   Chatterfly, Sogou, Squirrel) when present; otherwise falls back to the input source's real
    ///   native `kTISPropertyIconImageURL` (e.g. Apple's `pinyin.tiff`) or native `kTISPropertyIconRef`
    ///   (e.g. Apple's `ABC` icon).
    /// - `preferAppIcon == false` (input source menu): prefers the exact native menu bar
    ///   glyph from `kTISPropertyIconImageURL` (e.g. `menubarpinyin.pdf`, `pinyin.tiff`) with
    ///   automatic template rendering, then native `kTISPropertyIconRef`.
    public func activeNativeIcon(preferAppIcon: Bool, pointSize: CGFloat = 28) -> NSImage? {
        let activeID = sources.first(where: \.isSelected)?.id ?? sources.first?.id
        guard let activeID else { return nil }
        return nativeIcon(forSourceID: activeID, preferAppIcon: preferAppIcon, pointSize: pointSize)
    }

    public func nativeIcon(forSourceID sourceID: String, preferAppIcon: Bool, pointSize: CGFloat = 28) -> NSImage? {
        let cacheKey = "\(sourceID)|\(preferAppIcon ? "app" : "menu")|\(Int(pointSize))"
        if let cached = iconCache[cacheKey] {
            return cached
        }

        let filter: [String: Any] = [kTISPropertyInputSourceID as String: sourceID]
        guard let cfList = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue(),
              let rawSources = cfList as? [TISInputSource],
              let tis = rawSources.first else {
            return nil
        }

        var resolved: NSImage?

        // 1. In App Color mode, prefer the real third-party IME .app bundle icon (e.g. Chatterfly.app)
        if preferAppIcon,
           let bidPtr = TISGetInputSourceProperty(tis, kTISPropertyBundleID) {
            let bid = Unmanaged<CFString>.fromOpaque(bidPtr).takeUnretainedValue() as String
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid),
               !appURL.path.hasPrefix("/System/Library/Input Methods/") {
                let rawApp = NSWorkspace.shared.icon(forFile: appURL.path)
                resolved = Self.rasterize(rawApp, pointSize: NSSize(width: pointSize, height: pointSize), makeTemplateIfSingleInkMask: false)
            }
        }

        // 2. Native menu bar icon file (`kTISPropertyIconImageURL`, e.g. menubarpinyin.pdf / pinyin.tiff)
        if resolved == nil,
           let urlPtr = TISGetInputSourceProperty(tis, kTISPropertyIconImageURL) {
            let url = Unmanaged<CFURL>.fromOpaque(urlPtr).takeUnretainedValue() as URL
            if let fileImg = NSImage(contentsOf: url) {
                if preferAppIcon {
                    resolved = Self.renderAlcoveInputBadge(fromNativeGlyph: fileImg, pointSize: pointSize)
                } else {
                    let glyphSide = min(pointSize, 20)
                    resolved = Self.rasterize(
                        fileImg,
                        pointSize: NSSize(width: glyphSide, height: glyphSide),
                        makeTemplateIfSingleInkMask: true
                    )
                }
            }
        }

        // 3. Native HIToolbox `kTISPropertyIconRef` (e.g. Apple's real native ABC keyboard icon)
        if resolved == nil,
           let iconRefPtr = TISGetInputSourceProperty(tis, kTISPropertyIconRef) {
            let iconRef = IconRef(iconRefPtr)
            if preferAppIcon {
                if let rawRef = Self.renderIconRef(iconRef, pointSize: NSSize(width: 22, height: 22), makeTemplateIfSingleInkMask: false) {
                    resolved = Self.renderAlcoveInputBadge(fromNativeGlyph: rawRef, pointSize: pointSize)
                }
            } else {
                resolved = Self.renderIconRef(iconRef, pointSize: NSSize(width: min(pointSize, 20), height: min(pointSize, 20)), makeTemplateIfSingleInkMask: true)
            }
        }

        if let resolved {
            iconCache[cacheKey] = resolved
        }
        return resolved
    }

    @discardableResult
    public func select(id: String) -> Bool {
        let filter: [String: Any] = [kTISPropertyInputSourceID as String: id]
        guard let cfList = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue(),
              let rawSources = cfList as? [TISInputSource],
              let target = rawSources.first else {
            return false
        }
        let status = TISSelectInputSource(target)
        refresh()
        onSourcesChanged?(sources)
        return status == noErr
    }

    public static func openKeyboardInputSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Native Icon Rasterizers (2× Retina, Zero Deprecation Warnings)

    /// Wraps a native macOS system input-source glyph (Apple `pinyin.tiff`, `ABC` `IconRef`, etc.)
    /// into a crisp, high-legibility macOS-style squircle tile so it NEVER turns into an opaque
    /// black block on Liquid Glass — preserving the exact real Apple glyph inside!
    private static func renderAlcoveInputBadge(fromNativeGlyph glyph: NSImage, pointSize: CGFloat) -> NSImage {
        let size = NSSize(width: pointSize, height: pointSize)
        let scale: CGFloat = 2.0
        let pxW = max(Int(size.width * scale), 32)
        let pxH = max(Int(size.height * scale), 32)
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
            return glyph
        }
        rep.size = size

        let glyphCG = rasterize(glyph, pointSize: NSSize(width: 22, height: 22), makeTemplateIfSingleInkMask: false)
            .cgImage(forProposedRect: nil, context: nil, hints: nil)
        let isSolidSingleInk = glyphCG.map(isSingleInkAlphaMask) ?? false

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high

            let rect = NSRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5)
            let squircle = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.23, yRadius: rect.height * 0.23)

            // Crisp soft porcelain squircle matching native macOS Light/Dark app icons
            if let grad = NSGradient(
                starting: NSColor(srgbRed: 0.985, green: 0.987, blue: 0.994, alpha: 1.0),
                ending: NSColor(srgbRed: 0.915, green: 0.922, blue: 0.942, alpha: 1.0)
            ) {
                grad.draw(in: squircle, angle: -90)
            }
            NSColor.black.withAlphaComponent(0.11).setStroke()
            squircle.lineWidth = 0.75
            squircle.stroke()

            let insetSide = rect.width * 0.74
            let drawRect = NSRect(
                x: rect.midX - insetSide / 2,
                y: rect.midY - insetSide / 2,
                width: insetSide,
                height: insetSide
            )
            if isSolidSingleInk, let cg = glyphCG {
                // Draw single-ink Apple alpha mask (e.g. `pinyin.tiff`) in refined slate-charcoal ink
                // instead of harsh solid pure black, keeping the `拼` cutout razor-sharp!
                let cgCtx = ctx.cgContext
                cgCtx.saveGState()
                cgCtx.clip(to: drawRect, mask: cg)
                cgCtx.setFillColor(NSColor(srgbRed: 0.16, green: 0.18, blue: 0.23, alpha: 0.92).cgColor)
                cgCtx.fill(drawRect)
                cgCtx.restoreGState()
            } else {
                // Two-tone / grayscale native Apple IconRef (e.g. `ABC`): draw directly with full
                // native shading intact — NEVER flatten with `isTemplate = true`!
                glyph.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: size)
        out.addRepresentation(rep)
        out.isTemplate = false
        return out
    }

    private static func rasterize(
        _ source: NSImage,
        pointSize: NSSize,
        makeTemplateIfSingleInkMask: Bool
    ) -> NSImage {
        let scale: CGFloat = 2.0
        let pxW = max(Int(pointSize.width * scale), 16)
        let pxH = max(Int(pointSize.height * scale), 16)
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
        if makeTemplateIfSingleInkMask, let cg = rep.cgImage, isSingleInkAlphaMask(cg) {
            out.isTemplate = true
        }
        return out
    }

    private static func renderIconRef(
        _ iconRef: IconRef,
        pointSize: NSSize,
        makeTemplateIfSingleInkMask: Bool
    ) -> NSImage? {
        let scale: CGFloat = 2.0
        let pxW = max(Int(pointSize.width * scale), 16)
        let pxH = max(Int(pointSize.height * scale), 16)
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
            return nil
        }
        rep.size = pointSize

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            var rect = CGRect(origin: .zero, size: pointSize)
            _ = PlotIconRefInContext(
                ctx.cgContext,
                &rect,
                IconAlignmentType(kAlignNone),
                IconTransformType(kTransformNone),
                nil,
                PlotIconRefFlags(kPlotIconRefNormalFlags),
                iconRef
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: pointSize)
        out.addRepresentation(rep)
        // Only mark true single-ink alpha masks as template! Two-tone grayscale IconRefs (like Apple's `ABC`)
        // carry white-vs-dark internal detail that `isTemplate = true` would otherwise crush into a solid black block.
        if makeTemplateIfSingleInkMask, let cg = rep.cgImage, isSingleInkAlphaMask(cg) {
            out.isTemplate = true
        }
        return out
    }

    /// True ONLY when an image is a single-ink alpha mask (no chromatic color AND no internal
    /// bright-vs-dark contrast). Two-tone grayscale glyphs like Apple's `ABC` (`light=215, dark=76`)
    /// return `false` so AppKit never crushes their letterform into a solid black square!
    public nonisolated static func isSingleInkAlphaMask(_ cg: CGImage) -> Bool {
        let w = cg.width
        let h = cg.height
        guard w > 0, h > 0 else { return false }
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
            return false
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var nonEmpty = 0
        var colorful = 0
        var minLuma = 255
        var maxLuma = 0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let a = Int(rgba[i + 3])
            guard a > 120 else { continue }
            nonEmpty += 1
            // Un-premultiply to inspect real ink luminance
            let r = min(255, Int(rgba[i]) * 255 / a)
            let g = min(255, Int(rgba[i + 1]) * 255 / a)
            let b = min(255, Int(rgba[i + 2]) * 255 / a)
            if max(abs(r - g), abs(g - b), abs(r - b)) > 18 {
                colorful += 1
            }
            let luma = (r * 299 + g * 587 + b * 114) / 1000
            if luma < minLuma { minLuma = luma }
            if luma > maxLuma { maxLuma = luma }
        }
        guard nonEmpty > 0 else { return false }
        let isAchromatic = colorful * 25 < nonEmpty
        let hasInternalContrast = (maxLuma - minLuma) > 90
        return isAchromatic && !hasInternalContrast
    }

    private static func badge(for id: String, name: String) -> String {
        let lid = id.lowercased()
        let lname = name.lowercased()
        if lid.contains("keylayout.abc") || lid.contains("keylayout.us") || lname == "abc" {
            return "EN"
        }
        if lid.contains("chatterfly") || lname.contains("chatterfly") {
            return "微"
        }
        if lid.contains("pinyin") || lname.contains("pinyin") || lname.contains("拼音") {
            return "拼"
        }
        if lid.contains("wubi") || lname.contains("五笔") {
            return "五"
        }
        return String(name.prefix(2)).uppercased()
    }
}
