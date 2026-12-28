#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Renders Niche's macOS App Icon (.iconset -> AppIcon.icns) in Variant A ("瓷白墨影"):
// Crisp porcelain white squircle (#FFFFFF -> #EFF1F5) + deep charcoal Niche-Peek vector mark (#1C1D21 -> #121316).

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: generate-app-icon.swift <input-svg> <output-icns>\n", stderr)
    exit(1)
}

let svgPath = CommandLine.arguments[1]
let outputICNSPath = CommandLine.arguments[2]

struct VectorCmd {
    let path: CGPath
    let evenOdd: Bool
}

final class IconSVGParser: NSObject, XMLParserDelegate {
    var commands: [VectorCmd] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes: [String: String] = [:]
    ) {
        switch elementName {
        case "path":
            if let d = attributes["d"], let p = parsePath(d) {
                commands.append(VectorCmd(path: p, evenOdd: attributes["fill-rule"] == "evenodd"))
            }
        case "rect":
            let x = Double(attributes["x"] ?? "0") ?? 0
            let y = Double(attributes["y"] ?? "0") ?? 0
            let w = Double(attributes["width"] ?? "0") ?? 0
            let h = Double(attributes["height"] ?? "0") ?? 0
            let rx = min(Double(attributes["rx"] ?? "0") ?? 0, w / 2)
            let ry = min(Double(attributes["ry"] ?? attributes["rx"] ?? "0") ?? rx, h / 2)
            if w > 0, h > 0 {
                let r = CGRect(x: x, y: y, width: w, height: h)
                let p = (rx > 0 || ry > 0)
                    ? CGPath(roundedRect: r, cornerWidth: rx, cornerHeight: ry, transform: nil)
                    : CGPath(rect: r, transform: nil)
                commands.append(VectorCmd(path: p, evenOdd: false))
            }
        case "circle":
            let cx = Double(attributes["cx"] ?? "0") ?? 0
            let cy = Double(attributes["cy"] ?? "0") ?? 0
            let r = Double(attributes["r"] ?? "0") ?? 0
            if r > 0 {
                commands.append(VectorCmd(path: CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil), evenOdd: false))
            }
        default:
            break
        }
    }

    private func parsePath(_ d: String) -> CGPath? {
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
        func isCmd(_ c: UInt8) -> Bool { (c >= 65 && c <= 90) || (c >= 97 && c <= 122) }
        func readNum() -> CGFloat? {
            skipSep()
            guard i < n else { return nil }
            let start = i
            if chars[i] == 43 || chars[i] == 45 { i += 1 }
            var hasDigit = false, hasDot = false
            while i < n {
                let c = chars[i]
                if c >= 48 && c <= 57 { hasDigit = true; i += 1 }
                else if c == 46 && !hasDot { hasDot = true; i += 1 }
                else { break }
            }
            guard hasDigit else { i = start; return nil }
            return Double(String(decoding: chars[start..<i], as: UTF8.self)).map { CGFloat($0) }
        }

        while i < n {
            skipSep()
            guard i < n else { break }
            if isCmd(chars[i]) { cmd = chars[i]; i += 1 }
            switch cmd {
            case 77:
                guard let x = readNum(), let y = readNum() else { break }
                cur = CGPoint(x: x, y: y); subStart = cur; path.move(to: cur); cmd = 76
            case 76:
                guard let x = readNum(), let y = readNum() else { break }
                cur = CGPoint(x: x, y: y); path.addLine(to: cur)
            case 67:
                guard let x1 = readNum(), let y1 = readNum(),
                      let x2 = readNum(), let y2 = readNum(),
                      let x = readNum(), let y = readNum() else { break }
                cur = CGPoint(x: x, y: y)
                path.addCurve(to: cur, control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            case 90, 122:
                path.closeSubpath(); cur = subStart
            default:
                i += 1
            }
        }
        return path
    }
}

guard let svgData = try? Data(contentsOf: URL(fileURLWithPath: svgPath)) else {
    fputs("Failed to read SVG at \(svgPath)\n", stderr)
    exit(1)
}
let parserDelegate = IconSVGParser()
let xml = XMLParser(data: svgData)
xml.delegate = parserDelegate
guard xml.parse(), !parserDelegate.commands.isEmpty else {
    fputs("Failed to parse SVG commands\n", stderr)
    exit(1)
}

var inkBounds = CGRect.null
for c in parserDelegate.commands {
    inkBounds = inkBounds.union(c.path.boundingBoxOfPath)
}

func renderIconPNG(pixels: Int) -> Data? {
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: pixels * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        return nil
    }
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let s = CGFloat(pixels)
    let inset = s * 0.095
    let squircleRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerR = squircleRect.width * 0.225
    let squircle = CGPath(roundedRect: squircleRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)

    // Soft macOS Dock elevation shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.042,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.20)
    )
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.937, green: 0.945, blue: 0.961, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Variant A ("瓷白墨影"): Crisp porcelain white vertical light gradient (#FFFFFF -> #EFF1F5)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let bgTop = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    let bgBot = CGColor(red: 0.937, green: 0.945, blue: 0.961, alpha: 1.0)
    if let grad = CGGradient(colorsSpace: cs, colors: [bgBot, bgTop] as CFArray, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: squircleRect.midX, y: squircleRect.minY),
            end: CGPoint(x: squircleRect.midX, y: squircleRect.maxY),
            options: []
        )
    }

    // Crisp inner specular rim highlight
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.88))
    ctx.setLineWidth(max(1.0, s * 0.014))
    ctx.strokePath()
    ctx.restoreGState()

    // Subtle hairline outer contour for crisp legibility on light backgrounds
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.09))
    ctx.setLineWidth(max(0.75, s * 0.005))
    ctx.strokePath()
    ctx.restoreGState()

    // Render Niche-Peek SVG mark in deep charcoal ink (#1C1D21 -> #121316)
    let glyphBox = squircleRect.insetBy(dx: squircleRect.width * 0.18, dy: squircleRect.height * 0.18)
    let fitScale = min(glyphBox.width / max(inkBounds.width, 1), glyphBox.height / max(inkBounds.height, 1))
    let drawW = inkBounds.width * fitScale
    let drawH = inkBounds.height * fitScale
    let ox = glyphBox.midX - drawW / 2
    let oy = glyphBox.midY - drawH / 2

    ctx.saveGState()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.saveGState()
    ctx.translateBy(x: ox, y: oy + drawH)
    ctx.scaleBy(x: fitScale, y: -fitScale)
    ctx.translateBy(x: -inkBounds.minX, y: -inkBounds.minY)
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    for cmd in parserDelegate.commands {
        ctx.addPath(cmd.path)
        ctx.fillPath(using: cmd.evenOdd ? .evenOdd : .winding)
    }
    ctx.restoreGState()

    ctx.setBlendMode(.sourceIn)
    let inkTop = CGColor(red: 0.110, green: 0.114, blue: 0.129, alpha: 1.0)
    let inkBot = CGColor(red: 0.071, green: 0.075, blue: 0.086, alpha: 1.0)
    if let inkGrad = CGGradient(colorsSpace: cs, colors: [inkBot, inkTop] as CFArray, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            inkGrad,
            start: CGPoint(x: glyphBox.midX, y: glyphBox.minY),
            end: CGPoint(x: glyphBox.midX, y: glyphBox.maxY),
            options: []
        )
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    guard let cg = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cg)
    return rep.representation(using: .png, properties: [:])
}

let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("NicheIconSet-\(UUID().uuidString)")
let iconsetDir = tmpDir.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tmpDir) }

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in sizes {
    guard let data = renderIconPNG(pixels: px) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    try data.write(to: iconsetDir.appendingPathComponent(filename))
}

let outURL = URL(fileURLWithPath: outputICNSPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", outURL.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
print("Generated AppIcon.icns (Variant A · Porcelain White) -> \(outURL.path)")
