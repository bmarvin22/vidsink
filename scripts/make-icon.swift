#!/usr/bin/env swift
// Draws the VidSink app icon: a warm paper plate with an ink down feather that points down,
// so it also reads as the download arrow. Same numbers as VidSink/Design/VidSinkMark.swift.
// No gradients, no gloss.

import AppKit

let outputDirectory = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "VidSink/Resources/Assets.xcassets/AppIcon.appiconset"
// The ports also want 24 and 48 px, which the Mac icon set does not name.
let includePortSizes = CommandLine.arguments.count > 2 && CommandLine.arguments[2] == "ports"

let paper = NSColor(srgbRed: 0xF3 / 255, green: 0xEF / 255, blue: 0xE6 / 255, alpha: 1)
let ink = NSColor(srgbRed: 0x17 / 255, green: 0x18 / 255, blue: 0x1B / 255, alpha: 1)

/// The feather, in unit coordinates with y pointing down.
func feather(in rect: NSRect, detail: Bool) -> NSBezierPath {
    let w = rect.width
    let h = rect.height
    let cx = rect.midX
    func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        NSPoint(x: rect.minX + x * w, y: rect.minY + (1 - y) * h)
    }

    let path = NSBezierPath()

    // Body: a leaf with a round head and a point at the bottom. Wide on purpose, so the mark
    // fills the plate the way the VLC cone and the Brave lion do.
    path.move(to: point(0.5, 0.98))
    path.curve(to: point(0.83, 0.47), controlPoint1: point(0.60, 0.89), controlPoint2: point(0.83, 0.71))
    path.curve(to: point(0.50, 0.02), controlPoint1: point(0.83, 0.22), controlPoint2: point(0.67, 0.02))
    path.curve(to: point(0.17, 0.47), controlPoint1: point(0.33, 0.02), controlPoint2: point(0.17, 0.22))
    path.curve(to: point(0.50, 0.98), controlPoint1: point(0.17, 0.71), controlPoint2: point(0.40, 0.89))
    path.close()

    // The spine: one slit, clear of both ends, so the body keeps its outline.
    let halfSpine = (detail ? 0.030 : 0.048) * w
    let spine = NSRect(x: cx - halfSpine, y: rect.minY + (1 - 0.92) * h,
                       width: halfSpine * 2, height: 0.74 * h)
    path.appendRoundedRect(spine, xRadius: halfSpine, yRadius: halfSpine)

    // Barbs: short slits that leave the silhouette alone.
    if detail {
        for step in 0..<3 {
            let y = 0.34 + 0.15 * CGFloat(step)
            for side in [CGFloat(1), CGFloat(-1)] {
                let barb = NSBezierPath()
                barb.move(to: point(0.5 + side * 0.09, y))
                barb.line(to: point(0.5 + side * 0.21, y - 0.075))
                let stroked = barb.cgPath.copy(strokingWithWidth: 0.026 * w,
                                               lineCap: .round, lineJoin: .round, miterLimit: 10)
                path.append(NSBezierPath(cgPath: stroked))
            }
        }
    }
    return path
}

func icon(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high

    let side = CGFloat(size)
    // A thin margin only: the plate fills the tile, so the icon reads as large as VLC's.
    let inset = side * 0.05
    let body = NSRect(x: inset, y: inset, width: side - inset * 2, height: side - inset * 2)
    let radius = body.width * 0.235

    // A soft drop shadow keeps the plate off the wallpaper without a glow. Below 128 px there
    // is no room for it, and a shadow cut by the canvas edge looks like a dirty edge.
    if side >= 128, let context = NSGraphicsContext.current {
        context.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.20)
        shadow.shadowBlurRadius = side * 0.022
        shadow.shadowOffset = NSSize(width: 0, height: -side * 0.010)
        shadow.set()
        paper.setFill()
        NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius).fill()
        context.restoreGraphicsState()
    }

    // A hairline of ink gives the plate an edge on white.
    ink.withAlphaComponent(0.10).setStroke()
    let edge = NSBezierPath(roundedRect: body.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
    edge.lineWidth = max(1, side * 0.004)
    edge.stroke()

    // The glyph fills the plate. Small sizes get a touch more room, so the point stays sharp.
    let glyphInset = body.width * (side <= 32 ? 0.06 : 0.075)
    let glyphRect = body.insetBy(dx: glyphInset, dy: glyphInset)
    let glyph = feather(in: glyphRect, detail: side >= 44)
    glyph.windingRule = .evenOdd
    ink.setFill()
    glyph.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

try? FileManager.default.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)

var variants: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]
if includePortSizes {
    variants += [(24, "icon_24x24.png"), (48, "icon_48x48.png")]
}

for (size, name) in variants {
    let rep = icon(size: size)
    guard let data = rep.representation(using: .png, properties: [:]) else { continue }
    try data.write(to: URL(fileURLWithPath: outputDirectory).appendingPathComponent(name))
    print("wrote \(name)")
}
