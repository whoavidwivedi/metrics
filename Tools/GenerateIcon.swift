import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func degrees(_ value: CGFloat) -> CGFloat {
    value * .pi / 180
}

func render(pixels: Int) -> CGImage? {
    guard let context = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let size = CGFloat(pixels)
    let inset = size * 0.0977
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = rect.width * 0.224
    let squircle = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    context.saveGState()
    context.addPath(squircle)
    context.clip()

    // Graphite surface, like the stock utility icons.
    let background = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 0.19, green: 0.19, blue: 0.20, alpha: 1),
            CGColor(red: 0.075, green: 0.075, blue: 0.08, alpha: 1)
        ] as CFArray,
        locations: [0, 1]
    )!
    context.drawLinearGradient(
        background,
        start: CGPoint(x: 0, y: size),
        end: CGPoint(x: 0, y: 0),
        options: []
    )

    let highlight = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.10),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0)
        ] as CFArray,
        locations: [0, 1]
    )!
    context.drawRadialGradient(
        highlight,
        startCenter: CGPoint(x: size * 0.50, y: size * 0.82),
        startRadius: 0,
        endCenter: CGPoint(x: size * 0.50, y: size * 0.82),
        endRadius: size * 0.55,
        options: []
    )

    let center = CGPoint(x: size * 0.50, y: size * 0.455)
    let arcRadius = size * 0.255
    let lineWidth = size * 0.050
    let fraction: CGFloat = 0.68

    context.setStrokeColor(CGColor(red: 0.94, green: 0.94, blue: 0.95, alpha: 0.95))
    context.setLineWidth(lineWidth)
    context.setLineCap(.round)
    context.beginPath()
    context.addArc(
        center: center,
        radius: arcRadius,
        startAngle: degrees(225),
        endAngle: degrees(-45),
        clockwise: true
    )
    context.strokePath()

    // Needle
    let angle = degrees(225 - fraction * 270)
    let needleStart = CGPoint(
        x: center.x + cos(angle) * size * 0.030,
        y: center.y + sin(angle) * size * 0.030
    )
    let needleEnd = CGPoint(
        x: center.x + cos(angle) * size * 0.165,
        y: center.y + sin(angle) * size * 0.165
    )
    context.setLineWidth(size * 0.038)
    context.beginPath()
    context.move(to: needleStart)
    context.addLine(to: needleEnd)
    context.strokePath()

    // Pivot
    context.setFillColor(CGColor(red: 0.94, green: 0.94, blue: 0.95, alpha: 1))
    context.fillEllipse(in: CGRect(
        x: center.x - size * 0.034,
        y: center.y - size * 0.034,
        width: size * 0.068,
        height: size * 0.068
    ))
    context.setFillColor(CGColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 1))
    context.fillEllipse(in: CGRect(
        x: center.x - size * 0.013,
        y: center.y - size * 0.013,
        width: size * 0.026,
        height: size * 0.026
    ))

    context.restoreGState()

    // Hairline edge
    context.addPath(squircle)
    context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.10))
    context.setLineWidth(size * 0.004)
    context.strokePath()

    return context.makeImage()
}

func writing(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else { return }
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
}

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let entries: [(String, Int)] = [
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

for (name, pixels) in entries {
    guard let image = render(pixels: pixels) else {
        fatalError("Could not render \(name)")
    }
    writing(image, to: iconset.appendingPathComponent(name))
}

print("Wrote iconset to \(iconset.path)")
