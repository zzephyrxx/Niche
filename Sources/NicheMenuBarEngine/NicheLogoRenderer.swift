import AppKit
import CoreGraphics
import Foundation
import NicheCore

/// Pure CoreGraphics vector SVG loader & renderer for Niche's custom SVG logo collection (`icons/*.svg`).
/// - Zero external dependencies, zero WebKit overhead (~0 MB RAM)
/// - Supports `<path>` (`M/L/Q/C/H/V/Z`, evenodd/nonzero), `<rect>` (`rx`/`ry`), `<circle>`, and `<g>` fill/stroke inheritance
/// - Renders razor-sharp 2× Retina outputs in:
///   1. **Monochrome / Menu Bar White** (`isTemplate = true` — macOS automatically renders pure white on dark menu bars and crisp ink on light surfaces)
///   2. **Custom Solid Color** (`isTemplate = false`)
///   3. **Custom Linear Gradient** (`isTemplate = false`, alpha-clipped vector gradient)
@MainActor
public final class NicheLogoRenderer {
    public static let shared = NicheLogoRenderer()

    private struct VectorCommand {
        let path: CGPath
        let isFilled: Bool
        let useEvenOdd: Bool
        let isStroked: Bool
        let lineWidth: CGFloat
        let lineCap: CGLineCap
        let lineJoin: CGLineJoin
    }

    private struct ParsedSVG {
        let viewBox: CGRect
        let inkBounds: CGRect
        let commands: [VectorCommand]
    }

    private var parsedCache: [String: ParsedSVG] = [:]
    private var renderedCache: [String: NSImage] = [:]
    private let iconsDirectoryURL: URL?

    private init() {
        self.iconsDirectoryURL = Self.locateIconsDirectory()
    }

    /// Discovers all available logos (ordered by `NicheLogoOption.builtIn`, plus any extra `.svg`
    /// the user drops into `icons/`!).
    public func availableLogos() -> [NicheLogoOption] {
        var result: [NicheLogoOption] = []
        var seen = Set<String>()

        for opt in NicheLogoOption.builtIn {
            if svgURL(for: opt.id) != nil {
                result.append(opt)
                seen.insert(opt.id)
            }
        }

        if let dir = iconsDirectoryURL,
           let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            let extras = files
                .filter { $0.pathExtension.lowercased() == "svg" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for url in extras {
                let id = url.deletingPathExtension().lastPathComponent
                guard !seen.contains(id) else { continue }
                let label = id.replacingOccurrences(of: "Niche-", with: "")
                result.append(NicheLogoOption(id: id, displayName: label))
                seen.insert(id)
            }
        }

        return result.isEmpty ? NicheLogoOption.builtIn : result
    }

    /// Renders a logo according to the user's `LogoAppearanceConfig`.
    /// - `forMenuBar == true` with `.monochrome`: returns a native template image (`isTemplate = true`)
    ///   so macOS draws pure white on dark menu bars and crisp dark ink on light menu bars.
    /// - `forceTintColor`: optional override (e.g., pure white preview on a dark gradient backdrop).
    public func image(
        config: LogoAppearanceConfig,
        pointSize: NSSize,
        forMenuBar: Bool = false,
        forceTintColor: NSColor? = nil
    ) -> NSImage {
        let tintTag = forceTintColor?.hexString ?? "auto"
        let cacheKey = "\(config.logoID)|\(config.colorMode.rawValue)|\(config.primaryHex)|\(config.secondaryHex)|\(Int(pointSize.width))x\(Int(pointSize.height))|\(forMenuBar)|\(tintTag)"
        if let cached = renderedCache[cacheKey] {
            return cached
        }

        guard let svg = loadParsedSVG(id: config.logoID) ?? loadParsedSVG(id: NicheLogoOption.defaultLogoID) else {
            let fallback = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "Niche") ?? NSImage()
            fallback.isTemplate = true
            return fallback
        }

        let scale: CGFloat = 2.0
        let pxW = max(Int((pointSize.width * scale).rounded()), 16)
        let pxH = max(Int((pointSize.height * scale).rounded()), 16)

        guard let maskCG = renderAlphaMask(svg: svg, pixelWidth: pxW, pixelHeight: pxH) else {
            let fallback = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "Niche") ?? NSImage()
            fallback.isTemplate = true
            return fallback
        }

        let outImage: NSImage
        if let forceTintColor {
            outImage = colorizeMask(maskCG, pointSize: pointSize, solidColor: forceTintColor)
            outImage.isTemplate = false
        } else {
            switch config.colorMode {
            case .monochrome:
                // Pure black alpha mask with `isTemplate = true`: macOS Menu Bar renders pure white automatically!
                let img = NSImage(cgImage: maskCG, size: pointSize)
                img.isTemplate = true
                outImage = img

            case .solid:
                let color = NSColor.fromHex(config.primaryHex) ?? NSColor.controlAccentColor
                outImage = colorizeMask(maskCG, pointSize: pointSize, solidColor: color)
                outImage.isTemplate = false

            case .gradient:
                let startColor = NSColor.fromHex(config.primaryHex) ?? NSColor(srgbRed: 0.23, green: 0.51, blue: 0.96, alpha: 1)
                let endColor = NSColor.fromHex(config.secondaryHex) ?? NSColor(srgbRed: 0.55, green: 0.36, blue: 0.96, alpha: 1)
                outImage = gradientColorizeMask(maskCG, pointSize: pointSize, startColor: startColor, endColor: endColor)
                outImage.isTemplate = false
            }
        }

        if renderedCache.count > 160 {
            renderedCache.removeAll()
        }
        renderedCache[cacheKey] = outImage
        return outImage
    }

    // MARK: - CoreGraphics Vector Rasterization

    private func renderAlphaMask(svg: ParsedSVG, pixelWidth: Int, pixelHeight: Int) -> CGImage? {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: pixelWidth * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high

        // Fit tightly to optical ink bounds with 4% breathing margin so all 13 logos share consistent optical weight
        let ink = svg.inkBounds.isEmpty ? svg.viewBox : svg.inkBounds
        let padRatio: CGFloat = 0.04
        let availW = CGFloat(pixelWidth) * (1.0 - padRatio * 2)
        let availH = CGFloat(pixelHeight) * (1.0 - padRatio * 2)
        let fitScale = min(availW / max(ink.width, 1), availH / max(ink.height, 1))
        let drawW = ink.width * fitScale
        let drawH = ink.height * fitScale
        let offsetX = (CGFloat(pixelWidth) - drawW) / 2.0
        let offsetY = (CGFloat(pixelHeight) - drawH) / 2.0

        // Flip Y from SVG top-left coordinates to CoreGraphics bottom-left coordinates
        ctx.saveGState()
        ctx.translateBy(x: offsetX, y: CGFloat(pixelHeight) - offsetY)
        ctx.scaleBy(x: fitScale, y: -fitScale)
        ctx.translateBy(x: -ink.minX, y: -ink.minY)

        let inkBlack = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
        for cmd in svg.commands {
            if cmd.isFilled {
                ctx.addPath(cmd.path)
                ctx.setFillColor(inkBlack)
                ctx.fillPath(using: cmd.useEvenOdd ? .evenOdd : .winding)
            }
            if cmd.isStroked && cmd.lineWidth > 0 {
                ctx.addPath(cmd.path)
                ctx.setStrokeColor(inkBlack)
                ctx.setLineWidth(cmd.lineWidth)
                ctx.setLineCap(cmd.lineCap)
                ctx.setLineJoin(cmd.lineJoin)
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
        return ctx.makeImage()
    }

    private func colorizeMask(_ mask: CGImage, pointSize: NSSize, solidColor: NSColor) -> NSImage {
        let w = mask.width
        let h = mask.height
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSImage(cgImage: mask, size: pointSize)
        }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.clip(to: rect, mask: mask)
        ctx.setFillColor(solidColor.usingColorSpace(.sRGB)?.cgColor ?? solidColor.cgColor)
        ctx.fill(rect)
        guard let out = ctx.makeImage() else { return NSImage(cgImage: mask, size: pointSize) }
        return NSImage(cgImage: out, size: pointSize)
    }

    private func gradientColorizeMask(
        _ mask: CGImage,
        pointSize: NSSize,
        startColor: NSColor,
        endColor: NSColor
    ) -> NSImage {
        let w = mask.width
        let h = mask.height
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSImage(cgImage: mask, size: pointSize)
        }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.clip(to: rect, mask: mask)
        let c1 = startColor.usingColorSpace(.sRGB)?.cgColor ?? startColor.cgColor
        let c2 = endColor.usingColorSpace(.sRGB)?.cgColor ?? endColor.cgColor
        if let grad = CGGradient(colorsSpace: cs, colors: [c1, c2] as CFArray, locations: [0.0, 1.0]) {
            // Diagonal top-left to bottom-right gradient (in CG coordinates: top-left is (0, h), bottom-right is (w, 0))
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: CGFloat(h)),
                end: CGPoint(x: CGFloat(w), y: 0),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
        guard let out = ctx.makeImage() else { return NSImage(cgImage: mask, size: pointSize) }
        return NSImage(cgImage: out, size: pointSize)
    }

    // MARK: - SVG Parsing

    private func loadParsedSVG(id: String) -> ParsedSVG? {
        if let cached = parsedCache[id] {
            return cached
        }
        guard let url = svgURL(for: id), let data = try? Data(contentsOf: url) else {
            return nil
        }
        let delegate = SimpleSVGParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), !delegate.commands.isEmpty else { return nil }

        var unionBounds = CGRect.null
        for cmd in delegate.commands {
            let b = cmd.path.boundingBoxOfPath
            let expanded = cmd.isStroked ? b.insetBy(dx: -cmd.lineWidth / 2, dy: -cmd.lineWidth / 2) : b
            if !expanded.isEmpty {
                unionBounds = unionBounds.union(expanded)
            }
        }
        let parsed = ParsedSVG(
            viewBox: delegate.viewBox,
            inkBounds: unionBounds.isNull ? delegate.viewBox : unionBounds,
            commands: delegate.commands
        )
        parsedCache[id] = parsed
        return parsed
    }

    private func svgURL(for id: String) -> URL? {
        guard let dir = iconsDirectoryURL else { return nil }
        let file = id.hasSuffix(".svg") ? id : "\(id).svg"
        let url = dir.appendingPathComponent(file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static func locateIconsDirectory() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []

        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("icons", isDirectory: true))
        }
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        candidates.append(cwd.appendingPathComponent("icons", isDirectory: true))

        // Walk up from executable path (handles `.build/release/Niche` or `build/Niche.app/Contents/MacOS/Niche`)
        var cur = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        for _ in 0..<6 {
            candidates.append(cur.appendingPathComponent("icons", isDirectory: true))
            candidates.append(cur.appendingPathComponent("Resources/icons", isDirectory: true))
            cur = cur.deletingLastPathComponent()
        }

        for dir in candidates {
            if fm.fileExists(atPath: dir.appendingPathComponent("Niche-Peek.svg").path) {
                return dir
            }
        }
        return nil
    }

    // MARK: - Minimal XMLParser Delegate for Niche SVG Primitives

    private final class SimpleSVGParserDelegate: NSObject, XMLParserDelegate {
        private struct InheritedStyle {
            var fill: String = "currentColor"
            var stroke: String = "none"
            var strokeWidth: CGFloat = 0
            var lineCap: CGLineCap = .butt
            var lineJoin: CGLineJoin = .miter
        }

        var viewBox = CGRect(x: 0, y: 0, width: 368, height: 342)
        var commands: [VectorCommand] = []
        private var styleStack: [InheritedStyle] = [InheritedStyle()]

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            var style = styleStack.last ?? InheritedStyle()
            if let f = attributeDict["fill"] { style.fill = f }
            if let s = attributeDict["stroke"] { style.stroke = s }
            if let sw = attributeDict["stroke-width"], let val = Double(sw) { style.strokeWidth = CGFloat(val) }
            if let lc = attributeDict["stroke-linecap"] {
                style.lineCap = lc == "round" ? .round : (lc == "square" ? .square : .butt)
            }
            if let lj = attributeDict["stroke-linejoin"] {
                style.lineJoin = lj == "round" ? .round : (lj == "bevel" ? .bevel : .miter)
            }
            styleStack.append(style)

            switch elementName {
            case "svg":
                if let vb = attributeDict["viewBox"] {
                    let nums = vb.split { $0 == " " || $0 == "," }.compactMap { Double($0) }
                    if nums.count == 4 {
                        viewBox = CGRect(x: nums[0], y: nums[1], width: nums[2], height: nums[3])
                    }
                }

            case "path":
                if let d = attributeDict["d"], let path = Self.parseSVGPathData(d) {
                    let evenOdd = (attributeDict["fill-rule"] == "evenodd")
                    appendCommand(path: path, style: style, evenOdd: evenOdd)
                }

            case "rect":
                let x = Double(attributeDict["x"] ?? "0") ?? 0
                let y = Double(attributeDict["y"] ?? "0") ?? 0
                let w = Double(attributeDict["width"] ?? "0") ?? 0
                let h = Double(attributeDict["height"] ?? "0") ?? 0
                let rx = min(Double(attributeDict["rx"] ?? "0") ?? 0, w / 2)
                let ry = min(Double(attributeDict["ry"] ?? attributeDict["rx"] ?? "0") ?? rx, h / 2)
                if w > 0 && h > 0 {
                    let rect = CGRect(x: x, y: y, width: w, height: h)
                    let path = (rx > 0 || ry > 0)
                        ? CGPath(roundedRect: rect, cornerWidth: rx, cornerHeight: ry, transform: nil)
                        : CGPath(rect: rect, transform: nil)
                    appendCommand(path: path, style: style, evenOdd: false)
                }

            case "circle":
                let cx = Double(attributeDict["cx"] ?? "0") ?? 0
                let cy = Double(attributeDict["cy"] ?? "0") ?? 0
                let r = Double(attributeDict["r"] ?? "0") ?? 0
                if r > 0 {
                    let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                    let path = CGPath(ellipseIn: rect, transform: nil)
                    appendCommand(path: path, style: style, evenOdd: false)
                }

            default:
                break
            }
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            if styleStack.count > 1 {
                styleStack.removeLast()
            }
        }

        private func appendCommand(path: CGPath, style: InheritedStyle, evenOdd: Bool) {
            let filled = style.fill.lowercased() != "none" && !style.fill.isEmpty
            let stroked = style.stroke.lowercased() != "none" && !style.stroke.isEmpty && style.strokeWidth > 0
            guard filled || stroked else { return }
            commands.append(VectorCommand(
                path: path,
                isFilled: filled,
                useEvenOdd: evenOdd,
                isStroked: stroked,
                lineWidth: style.strokeWidth,
                lineCap: style.lineCap,
                lineJoin: style.lineJoin
            ))
        }

        /// Fast zero-allocation-heavy SVG path parser supporting M/m, L/l, H/h, V/v, Q/q, C/c, Z/z.
        private static func parseSVGPathData(_ d: String) -> CGPath? {
            let path = CGMutablePath()
            let chars = Array(d.utf8)
            let n = chars.count
            var i = 0
            var cmd: UInt8 = 0
            var cur = CGPoint.zero
            var subStart = CGPoint.zero

            func skipSep() {
                while i < n {
                    let c = chars[i]
                    if c == 32 || c == 9 || c == 10 || c == 13 || c == 44 { i += 1 } else { break }
                }
            }

            func isCommand(_ c: UInt8) -> Bool {
                (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
            }

            func readNumber() -> CGFloat? {
                skipSep()
                guard i < n else { return nil }
                let start = i
                if chars[i] == 43 || chars[i] == 45 { i += 1 }
                var hasDigit = false
                var hasDot = false
                while i < n {
                    let c = chars[i]
                    if c >= 48 && c <= 57 {
                        hasDigit = true
                        i += 1
                    } else if c == 46 && !hasDot {
                        hasDot = true
                        i += 1
                    } else {
                        break
                    }
                }
                if hasDigit && i < n && (chars[i] == 101 || chars[i] == 69) {
                    i += 1
                    if i < n && (chars[i] == 43 || chars[i] == 45) { i += 1 }
                    while i < n && chars[i] >= 48 && chars[i] <= 57 { i += 1 }
                }
                guard hasDigit else { i = start; return nil }
                let slice = String(decoding: chars[start..<i], as: UTF8.self)
                return Double(slice).map { CGFloat($0) }
            }

            while i < n {
                skipSep()
                guard i < n else { break }
                if isCommand(chars[i]) {
                    cmd = chars[i]
                    i += 1
                }
                switch cmd {
                case 77, 109: // M / m
                    guard let x = readNumber(), let y = readNumber() else { break }
                    let pt = (cmd == 109) ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                    path.move(to: pt)
                    cur = pt
                    subStart = pt
                    // Subsequent coordinate pairs after M/m are implicit L/l
                    cmd = (cmd == 109) ? 108 : 76

                case 76, 108: // L / l
                    guard let x = readNumber(), let y = readNumber() else { break }
                    let pt = (cmd == 108) ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                    path.addLine(to: pt)
                    cur = pt

                case 72, 104: // H / h
                    guard let x = readNumber() else { break }
                    let nx = (cmd == 104) ? cur.x + x : x
                    cur = CGPoint(x: nx, y: cur.y)
                    path.addLine(to: cur)

                case 86, 118: // V / v
                    guard let y = readNumber() else { break }
                    let ny = (cmd == 118) ? cur.y + y : y
                    cur = CGPoint(x: cur.x, y: ny)
                    path.addLine(to: cur)

                case 81, 113: // Q / q
                    guard let cx = readNumber(), let cy = readNumber(),
                          let x = readNumber(), let y = readNumber() else { break }
                    let cp = (cmd == 113) ? CGPoint(x: cur.x + cx, y: cur.y + cy) : CGPoint(x: cx, y: cy)
                    let end = (cmd == 113) ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                    path.addQuadCurve(to: end, control: cp)
                    cur = end

                case 67, 99: // C / c
                    guard let x1 = readNumber(), let y1 = readNumber(),
                          let x2 = readNumber(), let y2 = readNumber(),
                          let x = readNumber(), let y = readNumber() else { break }
                    let c1 = (cmd == 99) ? CGPoint(x: cur.x + x1, y: cur.y + y1) : CGPoint(x: x1, y: y1)
                    let c2 = (cmd == 99) ? CGPoint(x: cur.x + x2, y: cur.y + y2) : CGPoint(x: x2, y: y2)
                    let end = (cmd == 99) ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                    path.addCurve(to: end, control1: c1, control2: c2)
                    cur = end

                case 90, 122: // Z / z
                    path.closeSubpath()
                    cur = subStart

                default:
                    i += 1
                }
            }
            return path
        }
    }
}

// MARK: - Hex Color Helpers

public extension NSColor {
    static func fromHex(_ hex: String) -> NSColor? {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let rgb = UInt32(cleaned, radix: 16) else { return nil }
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    var hexString: String {
        guard let srgb = usingColorSpace(.sRGB) else { return "#3B82F6" }
        let r = Int((srgb.redComponent * 255.0).rounded())
        let g = Int((srgb.greenComponent * 255.0).rounded())
        let b = Int((srgb.blueComponent * 255.0).rounded())
        return String(format: "#%02X%02X%02X", max(0, min(r, 255)), max(0, min(g, 255)), max(0, min(b, 255)))
    }
}
