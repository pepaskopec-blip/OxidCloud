import AppKit
import Foundation

// Programmatically renders a high-resolution native macOS OxidCloud iconset
// (obsidian metallic squircle + oxidized copper-amber gradient + precision waveform silhouette).

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: swift generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

func renderIcon(size px: Int) -> Data {
    let s = CGFloat(px)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Base dark obsidian metallic fill
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let bgColors = [
        CGColor(srgbRed: 0.14, green: 0.11, blue: 0.10, alpha: 1.0),
        CGColor(srgbRed: 0.06, green: 0.055, blue: 0.055, alpha: 1.0)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
    }

    // Warm oxidized amber radial glow behind waveform
    let glowColors = [
        CGColor(srgbRed: 1.0, green: 0.42, blue: 0.16, alpha: 0.48),
        CGColor(srgbRed: 1.0, green: 0.58, blue: 0.20, alpha: 0.14),
        CGColor(srgbRed: 1.0, green: 0.42, blue: 0.16, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.5, 1.0]) {
        let center = CGPoint(x: s * 0.5, y: s * 0.52)
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: s * 0.44, options: [])
    }

    // Precision Oxid waveform cloud bars
    let heights: [CGFloat] = [0.18, 0.32, 0.48, 0.36, 0.62, 0.80, 0.68, 0.92, 0.74, 0.56, 0.42, 0.24]
    let barCount = heights.count
    let totalW = rect.width * 0.68
    let strideW = totalW / CGFloat(barCount)
    let barW = strideW * 0.58
    let startX = rect.midX - totalW / 2 + (strideW - barW) / 2
    let baseY = rect.midY - rect.height * 0.06
    let maxH = rect.height * 0.44

    let barColors = [
        CGColor(srgbRed: 1.0, green: 0.72, blue: 0.32, alpha: 1.0),
        CGColor(srgbRed: 1.0, green: 0.40, blue: 0.15, alpha: 1.0)
    ] as CFArray
    let barGrad = CGGradient(colorsSpace: colorSpace, colors: barColors, locations: [0.0, 1.0])!

    for (i, hRatio) in heights.enumerated() {
        let x = startX + CGFloat(i) * strideW
        let topH = maxH * hRatio
        let topRect = CGRect(x: x, y: baseY + s * 0.008, width: barW, height: topH)
        let topPath = CGPath(roundedRect: topRect, cornerWidth: barW * 0.45, cornerHeight: barW * 0.45, transform: nil)

        ctx.saveGState()
        ctx.addPath(topPath)
        ctx.clip()
        ctx.drawLinearGradient(barGrad, start: CGPoint(x: x, y: topRect.maxY), end: CGPoint(x: x, y: topRect.minY), options: [])
        ctx.restoreGState()

        // Mirrored reflection bar
        let botH = topH * 0.34
        let botRect = CGRect(x: x, y: baseY - botH - s * 0.008, width: barW, height: botH)
        let botPath = CGPath(roundedRect: botRect, cornerWidth: barW * 0.45, cornerHeight: barW * 0.45, transform: nil)
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.48, blue: 0.20, alpha: 0.34))
        ctx.addPath(botPath)
        ctx.fillPath()
    }

    ctx.restoreGState()

    // Crisp rim highlight
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 0.78, blue: 0.58, alpha: 0.28))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()

    guard let cgImage = ctx.makeImage() else { fatalError("makeImage failed") }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("PNG failed") }
    return png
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
    let data = renderIcon(size: px)
    try data.write(to: outputDir.appendingPathComponent(name))
}
print("Generated iconset at \(outputDir.path)")
