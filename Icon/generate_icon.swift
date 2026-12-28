import Foundation
import AppKit

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
let tempIconset = outputICNS.deletingLastPathComponent().appendingPathComponent("TesseraeDesk.iconset")
let fm = FileManager.default
try? fm.removeItem(at: tempIconset)
try fm.createDirectory(at: tempIconset, withIntermediateDirectories: true)

func drawIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let img = NSImage(size: NSSize(width: s, height: s))
    img.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        img.unlockFocus()
        return img
    }

    // Standard macOS rounded-square margin
    let inset = s * 0.08
    let bodyRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = s * 0.205
    let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Deep warm charcoal bezel background with soft shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.04, color: CGColor(gray: 0, alpha: 0.28))
    ctx.addPath(bodyPath)
    ctx.setFillColor(CGColor(red: 0.135, green: 0.130, blue: 0.122, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()

    // Subtle paper-tinted top glow
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgGrad = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 0.19, green: 0.185, blue: 0.172, alpha: 1),
            CGColor(red: 0.115, green: 0.112, blue: 0.105, alpha: 1)
        ] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

    // 2x2 Tesserae mosaic tiles in warm e-ink palette
    let pad = s * 0.21
    let gap = s * 0.045
    let gridW = s - pad * 2
    let tileW = (gridW - gap) * 0.5
    let tileR = s * 0.055

    let topY = s - pad - tileW
    let botY = pad + s * 0.08 // Leave room for crisp timeline pill bar below
    let topH = tileW * 0.88
    let botH = tileW * 0.88
    let upperRowY = topY + (tileW - topH) * 0.5
    let lowerRowY = botY + s * 0.055

    func drawTile(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, c1: CGColor, c2: CGColor) {
        let r = CGRect(x: x, y: y, width: w, height: h)
        let p = CGPath(roundedRect: r, cornerWidth: tileR, cornerHeight: tileR, transform: nil)
        ctx.saveGState()
        ctx.addPath(p)
        ctx.clip()
        let g = CGGradient(colorsSpace: colorSpace, colors: [c1, c2] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: x, y: y + h), end: CGPoint(x: x + w, y: y), options: [])
        ctx.restoreGState()
        ctx.addPath(p)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.18))
        ctx.setLineWidth(max(1, s * 0.008))
        ctx.strokePath()
    }

    // Warm e-ink paper tile (top-left)
    drawTile(
        x: pad, y: upperRowY, w: tileW, h: topH,
        c1: CGColor(red: 0.97, green: 0.96, blue: 0.925, alpha: 1),
        c2: CGColor(red: 0.89, green: 0.87, blue: 0.82, alpha: 1)
    )
    // Subtle mini text lines inside the paper tile
    ctx.setFillColor(CGColor(red: 0.16, green: 0.16, blue: 0.15, alpha: 0.8))
    let lineH = max(1, s * 0.018)
    ctx.fill(CGRect(x: pad + tileW * 0.16, y: upperRowY + topH * 0.65, width: tileW * 0.45, height: lineH * 1.4))
    ctx.setFillColor(CGColor(red: 0.16, green: 0.16, blue: 0.15, alpha: 0.35))
    ctx.fill(CGRect(x: pad + tileW * 0.16, y: upperRowY + topH * 0.43, width: tileW * 0.68, height: lineH))
    ctx.fill(CGRect(x: pad + tileW * 0.16, y: upperRowY + topH * 0.25, width: tileW * 0.52, height: lineH))

    // Cobalt Rotation tile (top-right)
    drawTile(
        x: pad + tileW + gap, y: upperRowY, w: tileW, h: topH,
        c1: CGColor(red: 0.24, green: 0.46, blue: 0.88, alpha: 1),
        c2: CGColor(red: 0.14, green: 0.32, blue: 0.68, alpha: 1)
    )

    // Amber Interval tile (bottom-left)
    drawTile(
        x: pad, y: lowerRowY, w: tileW, h: botH,
        c1: CGColor(red: 0.92, green: 0.60, blue: 0.14, alpha: 1),
        c2: CGColor(red: 0.72, green: 0.41, blue: 0.05, alpha: 1)
    )

    // Forest Live tile (bottom-right)
    drawTile(
        x: pad + tileW + gap, y: lowerRowY, w: tileW, h: botH,
        c1: CGColor(red: 0.18, green: 0.64, blue: 0.42, alpha: 1),
        c2: CGColor(red: 0.10, green: 0.44, blue: 0.28, alpha: 1)
    )

    // Bottom horizontal schedule timeline bar (the "Desk" signature)
    let barY = inset + s * 0.105
    let barH = s * 0.068
    let barRect = CGRect(x: pad, y: barY, width: gridW, height: barH)
    let barPath = CGPath(roundedRect: barRect, cornerWidth: barH * 0.5, cornerHeight: barH * 0.5, transform: nil)
    ctx.addPath(barPath)
    ctx.setFillColor(CGColor(gray: 1, alpha: 0.14))
    ctx.fillPath()

    // Active segment inside timeline bar
    let seg1 = CGRect(x: pad + gridW * 0.04, y: barY + barH * 0.18, width: gridW * 0.42, height: barH * 0.64)
    ctx.addPath(CGPath(roundedRect: seg1, cornerWidth: barH * 0.32, cornerHeight: barH * 0.32, transform: nil))
    ctx.setFillColor(CGColor(red: 0.24, green: 0.48, blue: 0.90, alpha: 1))
    ctx.fillPath()

    let seg2 = CGRect(x: pad + gridW * 0.50, y: barY + barH * 0.18, width: gridW * 0.36, height: barH * 0.64)
    ctx.addPath(CGPath(roundedRect: seg2, cornerWidth: barH * 0.32, cornerHeight: barH * 0.32, transform: nil))
    ctx.setFillColor(CGColor(red: 0.18, green: 0.66, blue: 0.44, alpha: 1))
    ctx.fillPath()

    // Crimson "Now" playhead marker
    let playX = pad + gridW * 0.64
    ctx.setFillColor(CGColor(red: 0.92, green: 0.26, blue: 0.24, alpha: 1))
    ctx.fill(CGRect(x: playX - s * 0.011, y: barY - s * 0.014, width: s * 0.022, height: barH + s * 0.028))

    ctx.restoreGState()

    // Crisp outer rim
    ctx.addPath(bodyPath)
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.14))
    ctx.setLineWidth(max(1, s * 0.008))
    ctx.strokePath()

    img.unlockFocus()
    return img
}

let specs: [(String, Int)] = [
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

for (name, px) in specs {
    let image = drawIcon(size: px)
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to render \(name)\n", stderr)
        exit(1)
    }
    try png.write(to: tempIconset.appendingPathComponent(name))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tempIconset.path, "-o", outputICNS.path]
try proc.run()
proc.waitUntilExit()
try? fm.removeItem(at: tempIconset)
exit(proc.terminationStatus)
