// Build a full macOS iconset from the same vector paths at every scale.
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func drawIcon() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 12, y: 12, width: 104, height: 104),
                            xRadius: 24, yRadius: 24)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    shadow.shadowBlurRadius = 4
    shadow.shadowOffset = NSSize(width: 0, height: -2)
    shadow.set()
    NSColor.black.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()

    let top = NSColor(srgbRed: 0.19, green: 0.24, blue: 0.46, alpha: 1)
    let bottom = NSColor(srgbRed: 0.04, green: 0.05, blue: 0.17, alpha: 1)
    NSGradient(starting: bottom, ending: top)!.draw(in: tile, angle: 80)
    tile.lineWidth = 1
    NSColor.white.withAlphaComponent(0.18).setStroke()
    tile.stroke()

    // A crop frame around a pair of subtitle lines.
    let mint = NSColor(srgbRed: 0.39, green: 1, blue: 0.83, alpha: 1)
    mint.setStroke()
    for x in [CGFloat(-1), 1] {
        for y in [CGFloat(-1), 1] {
            let corner = NSBezierPath()
            corner.lineWidth = 7
            corner.lineCapStyle = .round
            corner.move(to: NSPoint(x: 64 + 21*x, y: 64 + 29*y))
            corner.line(to: NSPoint(x: 64 + 29*x, y: 64 + 29*y))
            corner.curve(to: NSPoint(x: 64 + 36*x, y: 64 + 22*y),
                         controlPoint1: NSPoint(x: 64 + 33*x, y: 64 + 29*y),
                         controlPoint2: NSPoint(x: 64 + 36*x, y: 64 + 26*y))
            corner.line(to: NSPoint(x: 64 + 36*x, y: 64 + 14*y))
            corner.stroke()
        }
    }
    NSColor.white.setFill()
    for rect in [NSRect(x: 40, y: 67, width: 48, height: 8),
                 NSRect(x: 48, y: 53, width: 32, height: 8)] {
        NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
    }
}

for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let pixels = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                   isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let factor = CGFloat(pixels) / 128
        NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
        drawIcon()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
    }
}
