#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Renders Niche's multi-resolution Retina DMG background cover (660×400 1x + 1320×800 2x -> TIFF):
// Customized Scheme 2 ("顶栏一拖即净"):
// - Top menu bar narrative strip: faded icons -> dashed sweep -> Niche pill + "藏起杂乱，保留从容。"
// - Headline: "欢迎使用 Niche" / "拖动左侧图标到 Applications，让菜单栏重回呼吸感"
// - Center bridge: High-contrast black "DRAG  →" capsule pill aligned directly between icons
// - Bottom footer: "给常驻后台的菜单栏应用，一方安静克制的壁龛"

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: generate-dmg-cover.swift <input-svg> <output-tiff>\n", stderr)
    exit(1)
}

let svgPath = CommandLine.arguments[1]
let outTIFFPath = CommandLine.arguments[2]

struct VectorCmd { let path: CGPath; let evenOdd: Bool }

final class CoverSVGParser: NSObject, XMLParserDelegate {
    var commands: [VectorCmd] = []
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String] = [:]) {
        switch name {
        case "path":
            if let d = attributes["d"], let p = parsePath(d) {
                commands.append(VectorCmd(path: p, evenOdd: attributes["fill-rule"] == "evenodd"))
            }
        case "rect":
            let x = Double(attributes["x"] ?? "0") ?? 0, y = Double(attributes["y"] ?? "0") ?? 0
            let w = Double(attributes["width"] ?? "0") ?? 0, h = Double(attributes["height"] ?? "0") ?? 0
            let rx = min(Double(attributes["rx"] ?? "0") ?? 0, w / 2)
            if w > 0, h > 0 {
                let r = CGRect(x: x, y: y, width: w, height: h)
                commands.append(VectorCmd(path: CGPath(roundedRect: r, cornerWidth: rx, cornerHeight: rx, transform: nil), evenOdd: false))
            }
        default: break
        }
    }

    private func parsePath(_ d: String) -> CGPath? {
        let path = CGMutablePath(); let chars = Array(d.utf8); let n = chars.count
        var i = 0; var cmd: UInt8 = 0; var cur = CGPoint.zero; var sub = CGPoint.zero
        func skip() { while i < n { let c = chars[i]; if c==32||c==9||c==10||c==13||c==44 { i += 1 } else { break } } }
        func isCmd(_ c: UInt8) -> Bool { (c >= 65 && c <= 90) || (c >= 97 && c <= 122) }
        func num() -> CGFloat? {
            skip(); guard i < n else { return nil }; let st = i
            if chars[i] == 43 || chars[i] == 45 { i += 1 }
            var dig = false, dot = false
            while i < n {
                let c = chars[i]
                if c >= 48 && c <= 57 { dig = true; i += 1 }
                else if c == 46 && !dot { dot = true; i += 1 } else { break }
            }
            guard dig else { i = st; return nil }
            return Double(String(decoding: chars[st..<i], as: UTF8.self)).map { CGFloat($0) }
        }
        while i < n {
            skip(); guard i < n else { break }
            if isCmd(chars[i]) { cmd = chars[i]; i += 1 }
            switch cmd {
            case 77: guard let x = num(), let y = num() else { break }; cur = CGPoint(x: x, y: y); sub = cur; path.move(to: cur); cmd = 76
            case 76: guard let x = num(), let y = num() else { break }; cur = CGPoint(x: x, y: y); path.addLine(to: cur)
            case 67:
                guard let x1 = num(), let y1 = num(), let x2 = num(), let y2 = num(), let x = num(), let y = num() else { break }
                cur = CGPoint(x: x, y: y); path.addCurve(to: cur, control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            case 90, 122: path.closeSubpath(); cur = sub
            default: i += 1
            }
        }
        return path
    }
}

let svgData = try Data(contentsOf: URL(fileURLWithPath: svgPath))
let parser = CoverSVGParser()
let xml = XMLParser(data: svgData)
xml.delegate = parser
guard xml.parse(), !parser.commands.isEmpty else {
    fputs("Failed to parse SVG\n", stderr)
    exit(1)
}
var inkBounds = CGRect.null
for c in parser.commands { inkBounds = inkBounds.union(c.path.boundingBoxOfPath) }

func hex(_ s: String, _ alpha: CGFloat = 1.0) -> NSColor {
    let v = UInt32(s.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0
    return NSColor(srgbRed: CGFloat((v >> 16) & 255)/255, green: CGFloat((v >> 8) & 255)/255, blue: CGFloat(v & 255)/255, alpha: alpha)
}

func drawCenteredText(_ text: String, xCenter: CGFloat, y: CGFloat, font: NSFont, color: NSColor) {
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let s = (text as NSString).size(withAttributes: attrs)
    (text as NSString).draw(at: NSPoint(x: xCenter - s.width / 2, y: y), withAttributes: attrs)
}

func renderCoverPNG(scale: CGFloat) -> Data? {
    let W: CGFloat = 660
    let H: CGFloat = 400
    let pxW = Int(W * scale)
    let pxH = Int(H * scale)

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
    rep.size = NSSize(width: W, height: H)

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let cs = CGColorSpaceCreateDeviceRGB()

    // Clean luminous studio porcelain canvas
    if let g = CGGradient(colorsSpace: cs, colors: [hex("#F1F3F7").cgColor, hex("#FFFFFF").cgColor] as CFArray, locations: [0, 1]) {
        ctx.drawLinearGradient(g, start: CGPoint(x: W / 2, y: 0), end: CGPoint(x: W / 2, y: H), options: [])
    }

    // 1. Stylized macOS Menu Bar narrative ribbon at top
    let barRect = CGRect(x: 36, y: H - 52, width: W - 72, height: 30)
    let barPath = CGPath(roundedRect: barRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
    ctx.saveGState()
    ctx.addPath(barPath); ctx.setFillColor(hex("#181A20", 0.055).cgColor); ctx.fillPath()
    ctx.addPath(barPath); ctx.setStrokeColor(hex("#181A20", 0.08).cgColor); ctx.setLineWidth(0.75); ctx.strokePath()
    ctx.restoreGState()

    // Fading menu bar clutter icons sweeping into a single black Niche pill
    for i in 0..<5 {
        let alpha = CGFloat(0.11 + Double(i) * 0.045)
        let dot = CGRect(x: barRect.minX + 18 + CGFloat(i) * 24, y: barRect.midY - 6, width: 12, height: 12)
        ctx.setFillColor(hex("#181A20", alpha).cgColor)
        ctx.addPath(CGPath(roundedRect: dot, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
        ctx.fillPath()
    }

    // Dashed sweep arrow inside menu bar ribbon
    ctx.saveGState()
    ctx.setStrokeColor(hex("#181A20", 0.36).cgColor)
    ctx.setLineWidth(1.6); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.setLineDash(phase: 0, lengths: [4, 4])
    ctx.move(to: CGPoint(x: barRect.minX + 150, y: barRect.midY))
    ctx.addLine(to: CGPoint(x: barRect.minX + 204, y: barRect.midY))
    ctx.strokePath()
    ctx.setLineDash(phase: 0, lengths: [])
    ctx.move(to: CGPoint(x: barRect.minX + 198, y: barRect.midY + 4.5))
    ctx.addLine(to: CGPoint(x: barRect.minX + 204, y: barRect.midY))
    ctx.addLine(to: CGPoint(x: barRect.minX + 198, y: barRect.midY - 4.5))
    ctx.strokePath()
    ctx.restoreGState()

    // Highlighted single black Niche pill with crisp white Niche-Peek vector glyph
    let nichePill = CGRect(x: barRect.minX + 216, y: barRect.midY - 10, width: 26, height: 20)
    ctx.setFillColor(hex("#181A20").cgColor)
    ctx.addPath(CGPath(roundedRect: nichePill, cornerWidth: 6, cornerHeight: 6, transform: nil))
    ctx.fillPath()

    let gRect = nichePill.insetBy(dx: 5.5, dy: 3.5)
    let fit = min(gRect.width / max(inkBounds.width, 1), gRect.height / max(inkBounds.height, 1))
    let dw = inkBounds.width * fit, dh = inkBounds.height * fit
    ctx.saveGState()
    ctx.translateBy(x: gRect.midX - dw / 2, y: gRect.midY - dh / 2 + dh)
    ctx.scaleBy(x: fit, y: -fit)
    ctx.translateBy(x: -inkBounds.minX, y: -inkBounds.minY)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    for c in parser.commands {
        ctx.addPath(c.path)
        ctx.fillPath(using: c.evenOdd ? .evenOdd : .winding)
    }
    ctx.restoreGState()

    // Right-aligned slogan inside the mini menu bar strip
    let slogan = "藏起杂乱，保留从容。" as NSString
    let sloganAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
        .foregroundColor: hex("#4C5361")
    ]
    let sw = slogan.size(withAttributes: sloganAttrs)
    slogan.draw(at: NSPoint(x: barRect.maxX - sw.width - 16, y: barRect.midY - sw.height / 2 - 0.5), withAttributes: sloganAttrs)

    // 2. Main headline & instruction
    drawCenteredText("欢迎使用 Niche", xCenter: W / 2, y: H - 96, font: NSFont.systemFont(ofSize: 22, weight: .bold), color: hex("#14161B"))
    drawCenteredText("拖动左侧图标到 Applications，让菜单栏重回呼吸感", xCenter: W / 2, y: H - 120, font: NSFont.systemFont(ofSize: 12.5, weight: .regular), color: hex("#636B78"))

    // 3. Center high-contrast black "DRAG  →" capsule pill (Scheme 3 signature pill!)
    // Exact center alignment with Finder icon centers: Iloc y_top = 210 => y_cg = 400 - 210 = 190
    let midY: CGFloat = 190
    let pillW: CGFloat = 94
    let pillH: CGFloat = 28
    let pillRect = CGRect(x: W / 2 - pillW / 2, y: midY - pillH / 2, width: pillW, height: pillH)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 8, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.14))
    ctx.addPath(pillPath)
    ctx.setFillColor(hex("#181715").cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Crisp white "DRAG" label + clean vector arrow inside the black pill
    let dragText = "DRAG" as NSString
    let dragAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 11, weight: .bold),
        .foregroundColor: NSColor.white,
        .kern: 0.8
    ]
    let dsz = dragText.size(withAttributes: dragAttrs)
    dragText.draw(at: NSPoint(x: pillRect.minX + 18, y: pillRect.midY - dsz.height / 2 - 0.5), withAttributes: dragAttrs)

    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
    ctx.setLineWidth(1.65)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let ax1 = pillRect.maxX - 28
    let ax2 = pillRect.maxX - 18
    ctx.move(to: CGPoint(x: ax1, y: pillRect.midY))
    ctx.addLine(to: CGPoint(x: ax2, y: pillRect.midY))
    ctx.move(to: CGPoint(x: ax2 - 4, y: pillRect.midY + 3.8))
    ctx.addLine(to: CGPoint(x: ax2, y: pillRect.midY))
    ctx.addLine(to: CGPoint(x: ax2 - 4, y: pillRect.midY - 3.8))
    ctx.strokePath()
    ctx.restoreGState()

    // 4. Footer poetic positioning tagline
    drawCenteredText(
        "给常驻后台的菜单栏应用，一方安静克制的壁龛",
        xCenter: W / 2,
        y: 26,
        font: NSFont.systemFont(ofSize: 12, weight: .regular),
        color: hex("#7A8291")
    )

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("NicheDMGCover-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tmpDir) }

let png1x = tmpDir.appendingPathComponent("cover_1x.png")
let png2x = tmpDir.appendingPathComponent("cover_2x.png")

guard let d1 = renderCoverPNG(scale: 1.0), let d2 = renderCoverPNG(scale: 2.0) else {
    fputs("Failed to render cover PNGs\n", stderr)
    exit(1)
}
try d1.write(to: png1x)
try d2.write(to: png2x)

let outURL = URL(fileURLWithPath: outTIFFPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
proc.arguments = ["-cathidpicheck", png1x.path, png2x.path, "-out", outURL.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("tiffutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
print("Generated Retina DMG background TIFF -> \(outURL.path)")
