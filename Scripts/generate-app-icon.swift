#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Renders Niche's macOS App Icon (.iconset -> AppIcon.icns) directly from `icons/Niche-Peek.svg`
// onto a macOS-standard continuous squircle with crisp vector fidelity across 16px–1024px.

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
    // macOS standard icon safe canvas (~81% inset squircle)
    let inset = s * 0.095
    let squircleRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerR = squircleRect.width * 0.225
    let squircle = CGPath(roundedRect: squircleRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)

    // Subtle soft drop shadow beneath icon tile
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.018),
        blur: s * 0.038,
        color: CGColor(red: 0.05, green: 0.08, blue: 0.20, alpha: 0.30)
    )
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.14, green: 0.24, blue: 0.56, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Refined obsidian-indigo-sapphire gradient surface
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let cTop = CGColor(red: 0.22, green: 0.45, blue: 0.96, alpha: 1.0)
    let cMid = CGColor(red: 0.28, green: 0.34, blue: 0.88, alpha: 1.0)
    let cBot = CGColor(red: 0.16, green: 0.20, blue: 0.48, alpha: 1.0)
    if let grad = CGGradient(colorsSpace: cs, colors: [cBot, cMid, cTop] as CFArray, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: squircleRect.minX, y: squircleRect.minY),
            end: CGPoint(x: squircleRect.maxX, y: squircleRect.maxY),
            options: []
        )
    }

    // Soft glass highlight sheen along top edge
    let sheenCenter = CGPoint(x: squircleRect.midX, y: squircleRect.maxY + squircleRect.height * 0.12)
    if let sheen = CGGradient(
        colorsSpace: cs,
        colors: [CGColor(red: 1, green: 1, blue: 1, alpha: 0.28), CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawRadialGradient(
            sheen,
            startCenter: sheenCenter,
            startRadius: 0,
            endCenter: sheenCenter,
            endRadius: squircleRect.width * 0.85,
            options: []
        )
    }
    ctx.restoreGState()

    // Delicate inner specular rim stroke
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.24))
    ctx.setLineWidth(max(1.0, s * 0.008))
    ctx.strokePath()
    ctx.restoreGState()

    // Render Niche-Peek SVG mark crisp pure white centered inside the squircle
    let glyphBox = squircleRect.insetBy(dx: squircleRect.width * 0.175, dy: squircleRect.height * 0.175)
    let fitScale = min(glyphBox.width / max(inkBounds.width, 1), glyphBox.height / max(inkBounds.height, 1))
    let drawW = inkBounds.width * fitScale
    let drawH = inkBounds.height * fitScale
    let ox = glyphBox.midX - drawW / 2
    let oy = glyphBox.midY - drawH / 2

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.012),
        blur: s * 0.028,
        color: CGColor(red: 0.04, green: 0.07, blue: 0.24, alpha: 0.32)
    )
    ctx.translateBy(x: ox, y: oy + drawH)
    ctx.scaleBy(x: fitScale, y: -fitScale)
    ctx.translateBy(x: -inkBounds.minX, y: -inkBounds.minY)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.98))
    for cmd in parserDelegate.commands {
        ctx.addPath(cmd.path)
        ctx.fillPath(using: cmd.evenOdd ? .evenOdd : .winding)
    }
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
print("Generated AppIcon.icns -> \(outURL.path)")
