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
    /// - `preferAppIcon == true` (`.appColor`): uses third-party IME `.app` icon (e.g. WeChat Input /
    ///   Chatterfly, Sogou, Squirrel) when present; otherwise falls back to the input source's real
    ///   native `kTISPropertyIconImageURL` (e.g. Apple's `pinyin.tiff`) or native `kTISPropertyIconRef`
    ///   (e.g. Apple's `ABC` icon).
    /// - `preferAppIcon == false` (`.monochrome` / menu dropdown): prefers the exact native menu bar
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
                resolved = Self.rasterize(rawApp, pointSize: NSSize(width: pointSize, height: pointSize), makeTemplateIfMonochrome: false)
            }
        }

        // 2. Native menu bar icon file (`kTISPropertyIconImageURL`, e.g. menubarpinyin.pdf / pinyin.tiff)
        if resolved == nil,
           let urlPtr = TISGetInputSourceProperty(tis, kTISPropertyIconImageURL) {
            let url = Unmanaged<CFURL>.fromOpaque(urlPtr).takeUnretainedValue() as URL
            if let fileImg = NSImage(contentsOf: url) {
                let glyphSide = min(pointSize, 22)
                resolved = Self.rasterize(
                    fileImg,
                    pointSize: NSSize(width: glyphSide, height: glyphSide),
                    makeTemplateIfMonochrome: true
                )
            }
        }

        // 3. Native HIToolbox `kTISPropertyIconRef` (e.g. Apple's real native ABC keyboard icon)
        if resolved == nil,
           let iconRefPtr = TISGetInputSourceProperty(tis, kTISPropertyIconRef) {
            let iconRef = IconRef(iconRefPtr)
            let side = preferAppIcon ? pointSize : min(pointSize, 22)
            resolved = Self.renderIconRef(iconRef, pointSize: NSSize(width: side, height: side), forceTemplate: false)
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

    private static func rasterize(
        _ source: NSImage,
        pointSize: NSSize,
        makeTemplateIfMonochrome: Bool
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
        if makeTemplateIfMonochrome, let cg = rep.cgImage, isMonochrome(cg) {
            out.isTemplate = true
        }
        return out
    }

    private static func renderIconRef(_ iconRef: IconRef, pointSize: NSSize, forceTemplate: Bool) -> NSImage? {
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
        if forceTemplate || (rep.cgImage.map(isMonochrome) ?? false) {
            out.isTemplate = true
        }
        return out
    }

    private static func isMonochrome(_ cg: CGImage) -> Bool {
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
        for i in stride(from: 0, to: rgba.count, by: 4) where rgba[i + 3] > 20 {
            nonEmpty += 1
            let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
            if max(abs(r - g), abs(g - b), abs(r - b)) > 18 {
                colorful += 1
            }
        }
        return nonEmpty > 0 && colorful * 25 < nonEmpty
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
