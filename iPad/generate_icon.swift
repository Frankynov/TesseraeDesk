import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.png>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let size = 1024
let s = CGFloat(size)
let colorSpace = CGColorSpaceCreateDeviceRGB()

guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
) else {
    fputs("Failed to create bitmap context\n", stderr)
    exit(1)
}

// Full-bleed warm charcoal background (iPadOS masks corners automatically)
let bgGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 0.20, green: 0.194, blue: 0.180, alpha: 1),
        CGColor(red: 0.105, green: 0.102, blue: 0.095, alpha: 1)
    ] as CFArray,
    locations: [0, 1]
)!
ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

let pad = s * 0.175
let gap = s * 0.05
let gridW = s - pad * 2
let tileW = (gridW - gap) * 0.5
let tileR = s * 0.062

let topY = s - pad - tileW * 0.90
let botY = pad + s * 0.12
let tileH = tileW * 0.88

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
    ctx.setLineWidth(s * 0.009)
    ctx.strokePath()
}

// Paper tile (top-left)
drawTile(
    x: pad, y: topY, w: tileW, h: tileH,
    c1: CGColor(red: 0.97, green: 0.96, blue: 0.925, alpha: 1),
    c2: CGColor(red: 0.89, green: 0.87, blue: 0.82, alpha: 1)
)
ctx.setFillColor(CGColor(red: 0.16, green: 0.16, blue: 0.15, alpha: 0.82))
ctx.fill(CGRect(x: pad + tileW * 0.16, y: topY + tileH * 0.64, width: tileW * 0.45, height: s * 0.026))
ctx.setFillColor(CGColor(red: 0.16, green: 0.16, blue: 0.15, alpha: 0.36))
ctx.fill(CGRect(x: pad + tileW * 0.16, y: topY + tileH * 0.42, width: tileW * 0.68, height: s * 0.018))
ctx.fill(CGRect(x: pad + tileW * 0.16, y: topY + tileH * 0.24, width: tileW * 0.52, height: s * 0.018))

// Cobalt Rotation tile (top-right)
drawTile(
    x: pad + tileW + gap, y: topY, w: tileW, h: tileH,
    c1: CGColor(red: 0.24, green: 0.46, blue: 0.88, alpha: 1),
    c2: CGColor(red: 0.14, green: 0.32, blue: 0.68, alpha: 1)
)

// Amber Interval tile (bottom-left)
drawTile(
    x: pad, y: botY, w: tileW, h: tileH,
    c1: CGColor(red: 0.92, green: 0.60, blue: 0.14, alpha: 1),
    c2: CGColor(red: 0.72, green: 0.41, blue: 0.05, alpha: 1)
)

// Forest Live tile (bottom-right)
drawTile(
    x: pad + tileW + gap, y: botY, w: tileW, h: tileH,
    c1: CGColor(red: 0.18, green: 0.64, blue: 0.42, alpha: 1),
    c2: CGColor(red: 0.10, green: 0.44, blue: 0.28, alpha: 1)
)

// Bottom schedule timeline bar + crimson Now playhead
let barY = s * 0.135
let barH = s * 0.072
let barRect = CGRect(x: pad, y: barY, width: gridW, height: barH)
ctx.addPath(CGPath(roundedRect: barRect, cornerWidth: barH * 0.5, cornerHeight: barH * 0.5, transform: nil))
ctx.setFillColor(CGColor(gray: 1, alpha: 0.15))
ctx.fillPath()

let seg1 = CGRect(x: pad + gridW * 0.04, y: barY + barH * 0.18, width: gridW * 0.42, height: barH * 0.64)
ctx.addPath(CGPath(roundedRect: seg1, cornerWidth: barH * 0.32, cornerHeight: barH * 0.32, transform: nil))
ctx.setFillColor(CGColor(red: 0.24, green: 0.48, blue: 0.90, alpha: 1))
ctx.fillPath()

let seg2 = CGRect(x: pad + gridW * 0.50, y: barY + barH * 0.18, width: gridW * 0.36, height: barH * 0.64)
ctx.addPath(CGPath(roundedRect: seg2, cornerWidth: barH * 0.32, cornerHeight: barH * 0.32, transform: nil))
ctx.setFillColor(CGColor(red: 0.18, green: 0.66, blue: 0.44, alpha: 1))
ctx.fillPath()

let playX = pad + gridW * 0.64
ctx.setFillColor(CGColor(red: 0.92, green: 0.26, blue: 0.24, alpha: 1))
ctx.fill(CGRect(x: playX - s * 0.012, y: barY - s * 0.016, width: s * 0.024, height: barH + s * 0.032))

guard let cgImage = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fputs("Failed to save icon PNG\n", stderr)
    exit(1)
}
CGImageDestinationAddImage(dest, cgImage, nil)
guard CGImageDestinationFinalize(dest) else {
    fputs("Failed to finalize icon PNG\n", stderr)
    exit(1)
}
