// Draws the app icon: a voice level meter turning into lines of text, on an ivory card over ink blue.
// Usage: swift scripts/make-icon.swift AppIcon.iconset && iconutil -c icns AppIcon.iconset
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func fill(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, top: CGColor, bottom: CGColor) {
    ctx.saveGState()
    ctx.addPath(rounded(rect, radius))
    ctx.clip()
    let gradient = CGGradient(colorsSpace: nil, colors: [top, bottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])
    ctx.restoreGState()
}

func pill(_ ctx: CGContext, _ rect: CGRect, _ fill: CGColor) {
    ctx.addPath(rounded(rect, min(rect.width, rect.height) / 2))
    ctx.setFillColor(fill)
    ctx.fillPath()
}

/// Draws in a 1024×1024 space (origin bottom-left), following the macOS icon grid.
func draw(_ ctx: CGContext) {
    // Background tile with the system-like drop shadow; same ink blue as ClickSound.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    ctx.addPath(rounded(tile, 185))
    ctx.setFillColor(color(0x1B2350))
    ctx.fillPath()
    ctx.restoreGState()
    fill(ctx, tile, radius: 185, top: color(0x2B3A8C), bottom: color(0x161C45))

    // Ivory card with a soft shadow.
    let card = CGRect(x: 232, y: 262, width: 560, height: 500)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 30, color: color(0x05081C, 0.6))
    ctx.addPath(rounded(card, 90))
    ctx.setFillColor(color(0xEFE6D4))
    ctx.fillPath()
    ctx.restoreGState()
    fill(ctx, card, radius: 90, top: color(0xFFFBF2), bottom: color(0xE9DFCB))

    // Voice: the red level meter from the recording pill.
    for (i, height) in [90.0, 170, 250, 170, 90].enumerated() {
        pill(ctx, CGRect(x: 300 + CGFloat(i) * 46, y: 512 - height / 2, width: 28, height: height), color(0xE5484D))
    }
    // Text: three lines, each shorter than the last.
    for (i, width) in [187.0, 153, 102].enumerated() {
        pill(ctx, CGRect(x: 560, y: 577 - CGFloat(i) * 80, width: width, height: 30), color(0x3B3428))
    }
}

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
        ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        draw(ctx)
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name))
    }
}
