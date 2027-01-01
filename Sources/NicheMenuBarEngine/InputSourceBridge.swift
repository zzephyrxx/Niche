import AppKit
import Carbon
import Foundation
import NicheCore
import ObjectiveC

/// Safely loads macOS's exact native menu bar input-source icons (`[A]`, `[拼]`, etc.) directly
/// from Apple's `TextInputMenuUI.framework` (`InputSource`), matching the system menu bar and
/// input menu pixel-for-pixel. Falls back cleanly to `nil` if unavailable on any OS version.
@MainActor
private enum NativeTextInputMenuIconLoader {
    private static let loaded: Bool = {
        dlopen("/System/Library/PrivateFrameworks/TextInputMenuUI.framework/TextInputMenuUI", RTLD_NOW) != nil
    }()

    private static let selFactory = NSSelectorFromString("inputSourceWithInputSourceID:andOwner:")
    private static let selNewIcon = NSSelectorFromString("newIcon")
    private static let selPrimaryLabel = NSSelectorFromString("primaryIconLabel")
    private static let selSecondaryLabel = NSSelectorFromString("secondaryIconLabel")
    private static let selRenderBadge = NSSelectorFromString(
        "iconWithPrimaryLabel:secondaryLabel:size:cornerRadius:padding:scale:backgroundColor:compositingOperation:"
    )

    private typealias RenderBadgeIMP = @convention(c) (
        AnyObject, Selector, AnyObject?, AnyObject?,
        CGSize, CGSize, CGSize, CGFloat, NSColor?, UInt
    ) -> Unmanaged<NSImage>?

    /// Returns Apple's exact native menu bar template glyph (`22×16`, `isTemplate = true`) for
    /// system keyboard layouts (`ABC` → `[A]`) and built-in input methods (`简体拼音` → `[拼]`).
    static func menuBarGlyph(forSourceID sourceID: String) -> NSImage? {
        guard loaded,
              let cls = NSClassFromString("InputSource") as? NSObject.Type,
              (cls as AnyObject).responds(to: selFactory),
              let inst = (cls as AnyObject).perform(selFactory, with: sourceID, with: nil)?.takeUnretainedValue() as? NSObject else {
            return nil
        }

        // 1. Prefer Apple's native template `newIcon` directly when it is already a crisp menu bar
        //    template glyph (e.g. `简体拼音` `[拼]`, third-party menu glyphs).
        if inst.responds(to: selNewIcon),
           let rawIcon = inst.perform(selNewIcon)?.takeUnretainedValue() as? NSImage,
           rawIcon.isTemplate,
           rawIcon.size.width > 0, rawIcon.size.height > 0 {
            let copy = (rawIcon.copy() as? NSImage) ?? rawIcon
            copy.isTemplate = true
            return copy
        }

        // 2. For Apple keyboard layouts whose legacy IconRef is the old gray keyboard (e.g. `ABC`),
        //    invoke Apple's own `TextInputMenuUI` pill-badge renderer using `primaryIconLabel` ("A").
        if inst.responds(to: selPrimaryLabel),
           let primary = inst.perform(selPrimaryLabel)?.takeUnretainedValue(),
           let method = class_getClassMethod(cls, selRenderBadge) {
            let secondary = inst.responds(to: selSecondaryLabel)
                ? inst.perform(selSecondaryLabel)?.takeUnretainedValue()
                : nil
            let imp = unsafeBitCast(method_getImplementation(method), to: RenderBadgeIMP.self)
            let logicalSize = CGSize(width: 22, height: 16)
            if let rendered = imp(
                cls,
                selRenderBadge,
                primary,
                secondary,
                logicalSize,
                CGSize(width: 4.5, height: 4.5),
                CGSize(width: 4.2, height: 3.0),
                2.0,
                NSColor.black,
                NSCompositingOperation.destinationOut.rawValue
            )?.takeUnretainedValue() {
                let copy = (rendered.copy() as? NSImage) ?? rendered
                copy.size = NSSize(width: logicalSize.width, height: logicalSize.height)
                copy.isTemplate = true
                return copy
            }
        }

        return nil
    }
}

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

        // 1. In App Color mode, prefer the real third-party IME .app bundle icon
        //    (checks both LaunchServices bundle lookup AND enclosing `.app` of `kTISPropertyIconImageURL`
        //    so IMEs installed in `/Library/Input Methods` or `~/Library/Input Methods` always resolve).
        if preferAppIcon {
            var thirdPartyAppPath: String?
            if let bidPtr = TISGetInputSourceProperty(tis, kTISPropertyBundleID) {
                let bid = Unmanaged<CFString>.fromOpaque(bidPtr).takeUnretainedValue() as String
                if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid),
                   !appURL.path.hasPrefix("/System/Library/Input Methods/") {
                    thirdPartyAppPath = appURL.path
                }
            }
            if thirdPartyAppPath == nil,
               let urlPtr = TISGetInputSourceProperty(tis, kTISPropertyIconImageURL) {
                let iconPath = (Unmanaged<CFURL>.fromOpaque(urlPtr).takeUnretainedValue() as URL).path
                if !iconPath.hasPrefix("/System/Library/Input Methods/"),
                   let enclosingPath = ControlCenterPlistCodec.enclosingAppInfo(forAppPath: iconPath)?.appPath {
                    thirdPartyAppPath = enclosingPath
                }
            }
            if let appPath = thirdPartyAppPath {
                let rawApp = NSWorkspace.shared.icon(forFile: appPath)
                if pointSize <= 22 {
                    let canvasSide = max(pointSize, 20)
                    let targetOpticalHeight: CGFloat = pointSize >= 21 ? 17.0 : 16.6
                    resolved = Self.rasterizeOpticallyNormalizedPillIcon(
                        rawApp,
                        canvasSide: canvasSide,
                        targetVisibleHeight: targetOpticalHeight
                    )
                } else {
                    resolved = Self.rasterize(rawApp, pointSize: NSSize(width: pointSize, height: pointSize), makeTemplateIfSingleInkMask: false)
                }
            }
        }

        // 2. Built-in macOS system input sources (e.g. `ABC` -> `[A]`, `简体拼音` -> `[拼]`):
        //    load Apple's exact native menu bar template badge from `TextInputMenuUI.framework`
        //    so it matches macOS's menu bar and input menu pixel-for-pixel (no extra white frame!).
        if resolved == nil,
           let nativeMenuGlyph = NativeTextInputMenuIconLoader.menuBarGlyph(forSourceID: sourceID) {
            if preferAppIcon && pointSize > 22 {
                // Larger 30pt icon-grid tile: scale proportionally to fit cleanly alongside app icons
                let targetW = min(pointSize, 26)
                let targetH = round(targetW * (nativeMenuGlyph.size.height / max(1, nativeMenuGlyph.size.width)))
                let scaled = (nativeMenuGlyph.copy() as? NSImage) ?? nativeMenuGlyph
                scaled.size = NSSize(width: targetW, height: targetH)
                scaled.isTemplate = true
                resolved = scaled
            } else {
                resolved = nativeMenuGlyph
            }
        }

        // 3. Fallback: native menu bar icon file (`kTISPropertyIconImageURL`, e.g. menubarpinyin.pdf / pinyin.tiff)
        if resolved == nil,
           let urlPtr = TISGetInputSourceProperty(tis, kTISPropertyIconImageURL) {
            let url = Unmanaged<CFURL>.fromOpaque(urlPtr).takeUnretainedValue() as URL
            if let fileImg = NSImage(contentsOf: url) {
                let glyphSide = min(pointSize, 20)
                resolved = Self.rasterize(
                    fileImg,
                    pointSize: NSSize(width: glyphSide, height: glyphSide),
                    makeTemplateIfSingleInkMask: true
                )
            }
        }

        // 4. Fallback: native HIToolbox `kTISPropertyIconRef`
        if resolved == nil,
           let iconRefPtr = TISGetInputSourceProperty(tis, kTISPropertyIconRef) {
            let iconRef = IconRef(iconRefPtr)
            if preferAppIcon {
                if let rawRef = Self.renderIconRef(iconRef, pointSize: NSSize(width: 32, height: 32), makeTemplateIfSingleInkMask: false) {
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

    /// Formats any input-source icon for `NSMenuItem.image` without distorting aspect ratio.
    /// Native macOS `TextInputMenuUI` glyphs (`22×16`) pass through 1:1; non-standard fallback
    /// icons are proportionally fitted and centered inside a uniform `22×16` canvas so every row
    /// aligns cleanly in the right-click menu.
    public static func menuIconCanvas(
        _ source: NSImage,
        canvasSize: NSSize = NSSize(width: 22, height: 16)
    ) -> NSImage {
        let srcSize = source.size
        guard srcSize.width > 0, srcSize.height > 0 else { return source }
        if abs(srcSize.width - canvasSize.width) <= 0.5 && abs(srcSize.height - canvasSize.height) <= 0.5 {
            let copy = (source.copy() as? NSImage) ?? source
            copy.size = canvasSize
            copy.isTemplate = source.isTemplate
            return copy
        }

        let scale: CGFloat = 2.0
        let pxW = max(Int(round(canvasSize.width * scale)), 16)
        let pxH = max(Int(round(canvasSize.height * scale)), 16)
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
        rep.size = canvasSize

        let fitScale = min(canvasSize.width / srcSize.width, canvasSize.height / srcSize.height)
        let drawW = srcSize.width * fitScale
        let drawH = srcSize.height * fitScale
        let drawRect = NSRect(
            x: (canvasSize.width - drawW) / 2,
            y: (canvasSize.height - drawH) / 2,
            width: drawW,
            height: drawH
        )

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            source.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: canvasSize)
        out.addRepresentation(rep)
        out.isTemplate = source.isTemplate
        return out
    }

    public struct SolidContentBounds: Equatable, Sendable {
        public let widthFraction: CGFloat
        public let heightFraction: CGFloat
    }

    /// Measures the opaque bounding box fractions (`alpha >= 178`) inside `cg` safely within a
    /// scoped buffer lifetime, isolating the true macOS app-icon squircle body from outer shadows.
    public nonisolated static func solidContentBounds(of cg: CGImage) -> SolidContentBounds {
        let w = cg.width
        let h = cg.height
        guard w > 2, h > 2 else { return SolidContentBounds(widthFraction: 1.0, heightFraction: 1.0) }
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        return rgba.withUnsafeMutableBytes { buf in
            guard let base = buf.baseAddress,
                  let ctx = CGContext(
                      data: base,
                      width: w,
                      height: h,
                      bitsPerComponent: 8,
                      bytesPerRow: w * 4,
                      space: cs,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else {
                return SolidContentBounds(widthFraction: 1.0, heightFraction: 1.0)
            }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let bytes = buf.bindMemory(to: UInt8.self)
            var minX = w
            var maxX = -1
            var minY = h
            var maxY = -1
            for y in 0..<h {
                let rowBase = y * w * 4
                for x in 0..<w {
                    if bytes[rowBase + x * 4 + 3] >= 178 {
                        if x < minX { minX = x }
                        if x > maxX { maxX = x }
                        if y < minY { minY = y }
                        if y > maxY { maxY = y }
                    }
                }
            }
            guard maxX >= minX, maxY >= minY else {
                return SolidContentBounds(widthFraction: 1.0, heightFraction: 1.0)
            }
            return SolidContentBounds(
                widthFraction: CGFloat(maxX - minX + 1) / CGFloat(w),
                heightFraction: CGFloat(maxY - minY + 1) / CGFloat(h)
            )
        }
    }

    /// Pure optical scale calculation for rendering third-party `.app` icons inside input-source pills
    /// so their visible squircle height matches Apple's native `16pt` `[A]` / `[拼]` badges uniformly
    /// without ever clipping wide artwork horizontally.
    public nonisolated static func opticalDrawSide(
        solidHeightFraction: CGFloat,
        solidWidthFraction: CGFloat = 0.82,
        canvasSide: CGFloat,
        targetVisibleHeight: CGFloat
    ) -> CGFloat {
        let clampedH = min(max(solidHeightFraction, 0.55), 1.0)
        let clampedW = min(max(solidWidthFraction, 0.55), 1.0)
        let ideal = targetVisibleHeight / clampedH
        // Cap both by gentle headroom (1.18x) AND opaque horizontal width so wide glyphs never clip.
        let maxWidthSafe = canvasSide / clampedW
        return min(canvasSide * 1.18, maxWidthSafe, max(targetVisibleHeight, ideal))
    }

    private static func rasterizeOpticallyNormalizedPillIcon(
        _ source: NSImage,
        canvasSide: CGFloat,
        targetVisibleHeight: CGFloat
    ) -> NSImage {
        let probe = rasterize(source, pointSize: NSSize(width: 32, height: 32), makeTemplateIfSingleInkMask: false)
        let bounds = probe.cgImage(forProposedRect: nil, context: nil, hints: nil)
            .map(Self.solidContentBounds(of:)) ?? SolidContentBounds(widthFraction: 0.82, heightFraction: 0.82)
        let drawSide = Self.opticalDrawSide(
            solidHeightFraction: bounds.heightFraction,
            solidWidthFraction: bounds.widthFraction,
            canvasSide: canvasSide,
            targetVisibleHeight: targetVisibleHeight
        )

        let pointSize = NSSize(width: canvasSide, height: canvasSide)
        let scale: CGFloat = 2.0
        let pxSide = max(Int(round(canvasSide * scale)), 32)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxSide,
            pixelsHigh: pxSide,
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

        let srcSize = source.size
        let aspect: CGFloat = (srcSize.width > 0 && srcSize.height > 0) ? (srcSize.width / srcSize.height) : 1.0
        let drawW = aspect >= 1 ? drawSide : drawSide * aspect
        let drawH = aspect >= 1 ? drawSide / aspect : drawSide
        let drawRect = NSRect(
            x: (canvasSide - drawW) / 2,
            y: (canvasSide - drawH) / 2,
            width: drawW,
            height: drawH
        )
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            source.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: pointSize)
        out.addRepresentation(rep)
        out.isTemplate = false
        return out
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

        let glyphCG = rasterize(glyph, pointSize: NSSize(width: 32, height: 32), makeTemplateIfSingleInkMask: false)
            .cgImage(forProposedRect: nil, context: nil, hints: nil)
        let isSolidSingleInk = glyphCG.map(isSingleInkAlphaMask) ?? false
        let trimmedCG = glyphCG.flatMap(alphaTrimmedCGImage) ?? glyphCG

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high

            // Match macOS 27 full-bleed app icon optical footprint at pill sizes (18pt)
            // while keeping classic alcove tile margins at 28-30pt.
            let inset: CGFloat = pointSize <= 22 ? 0.5 : min(1.5, pointSize * 0.05)
            let rect = NSRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
            let squircle = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.23, yRadius: rect.height * 0.23)

            // Crisp soft porcelain squircle matching native macOS Light/Dark app icons
            if let grad = NSGradient(
                starting: NSColor(srgbRed: 0.99, green: 0.992, blue: 0.998, alpha: 1.0),
                ending: NSColor(srgbRed: 0.92, green: 0.928, blue: 0.946, alpha: 1.0)
            ) {
                grad.draw(in: squircle, angle: -90)
            }
            NSColor.black.withAlphaComponent(0.14).setStroke()
            squircle.lineWidth = 0.75
            squircle.stroke()

            let maxBoxSide = rect.width * (isSolidSingleInk ? 0.80 : 0.84)
            let drawRect: NSRect
            if let srcCG = trimmedCG, srcCG.width > 0, srcCG.height > 0 {
                let aspect = CGFloat(srcCG.width) / CGFloat(srcCG.height)
                let drawW = aspect >= 1 ? maxBoxSide : maxBoxSide * aspect
                let drawH = aspect >= 1 ? maxBoxSide / aspect : maxBoxSide
                drawRect = NSRect(
                    x: rect.midX - drawW / 2,
                    y: rect.midY - drawH / 2,
                    width: drawW,
                    height: drawH
                )
            } else {
                drawRect = NSRect(
                    x: rect.midX - maxBoxSide / 2,
                    y: rect.midY - maxBoxSide / 2,
                    width: maxBoxSide,
                    height: maxBoxSide
                )
            }

            if isSolidSingleInk, let cg = trimmedCG {
                // Draw single-ink Apple alpha mask (e.g. `pinyin.tiff`) in refined slate-charcoal ink
                // instead of harsh solid pure black, keeping the `拼` cutout razor-sharp!
                let cgCtx = ctx.cgContext
                cgCtx.saveGState()
                cgCtx.clip(to: drawRect, mask: cg)
                cgCtx.setFillColor(NSColor(srgbRed: 0.16, green: 0.18, blue: 0.23, alpha: 0.93).cgColor)
                cgCtx.fill(drawRect)
                cgCtx.restoreGState()
            } else if let cg = trimmedCG {
                // Two-tone / grayscale native Apple IconRef (e.g. `ABC`): draw tight-cropped bitmap
                // directly with full native shading intact — NEVER flatten with `isTemplate = true`!
                ctx.cgContext.draw(cg, in: drawRect)
            } else {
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

    /// Crops transparent outer margins around a native glyph while preserving its exact aspect ratio,
    /// so heavily-padded system IconRefs (like Apple's `ABC` keyboard) fill the squircle cleanly.
    private static func alphaTrimmedCGImage(_ cg: CGImage) -> CGImage? {
        let w = cg.width
        let h = cg.height
        guard w > 2, h > 2 else { return cg }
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
            return cg
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        var minX = w
        var minY = h
        var maxX = -1
        var maxY = -1
        for y in 0..<h {
            let rowBase = y * w * 4
            for x in 0..<w {
                if rgba[rowBase + x * 4 + 3] > 14 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }
        guard maxX >= minX, maxY >= minY else { return cg }
        let cropRect = CGRect(
            x: max(0, minX - 1),
            y: max(0, minY - 1),
            width: min(w, maxX + 2) - max(0, minX - 1),
            height: min(h, maxY + 2) - max(0, minY - 1)
        )
        return cg.cropping(to: cropRect) ?? cg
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
        if lid.contains("chatterfly") || lid.contains("wetype") || lname.contains("chatterfly") || lname.contains("微信") {
            return "微"
        }
        if lid.contains("sogou") || lname.contains("搜狗") {
            return "搜"
        }
        if lid.contains("baidu") || lname.contains("百度") {
            return "百"
        }
        if lid.contains("squirrel") || lid.contains("rime") || lname.contains("鼠须管") {
            return "鼠"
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
