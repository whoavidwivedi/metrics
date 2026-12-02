import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Metrics app icon.
//
// The icon is a precision instrument dial: a graphite face set into a brushed
// silver tile, with a four-part ring for CPU, memory, disk and temperature.
// Layers are written as transparent 1024 pt artwork for Xcode's Icon Composer
// document in Packaging/AppIcon.icon. A flattened iconset is also written for
// toolchains that cannot compile an .icon document.

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconDirectory = root.appendingPathComponent("Packaging/AppIcon.icon")
let assetsDirectory = iconDirectory.appendingPathComponent("Assets")
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

let canvas: CGFloat = 1024
let center = CGPoint(x: canvas / 2, y: canvas / 2)

func degrees(_ value: CGFloat) -> CGFloat {
    value * .pi / 180
}

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: locations)!
}

func renderLayer(_ draw: (CGContext) -> Void) -> CGImage {
    guard let context = CGContext(
        data: nil,
        width: Int(canvas),
        height: Int(canvas),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Could not create icon layer context")
    }

    context.setShouldAntialias(true)
    context.interpolationQuality = .high
    draw(context)
    guard let image = context.makeImage() else {
        fatalError("Could not render icon layer")
    }
    return image
}

func arcPath(
    center: CGPoint,
    radius: CGFloat,
    start: CGFloat,
    end: CGFloat
) -> CGPath {
    let path = CGMutablePath()
    let steps = 96
    let sweep = end - start
    for step in 0...steps {
        let t = CGFloat(step) / CGFloat(steps)
        let angle = degrees(start + sweep * t)
        let point = CGPoint(
            x: center.x + cos(angle) * radius,
            y: center.y + sin(angle) * radius
        )
        if step == 0 {
            path.move(to: point)
        } else {
            path.addLine(to: point)
        }
    }
    return path
}

func drawSurface(_ context: CGContext) {
    let highlight = gradient(
        [color(0xFFFFFF, 0.20), color(0xFFFFFF, 0)],
        [0, 1]
    )
    context.drawRadialGradient(
        highlight,
        startCenter: CGPoint(x: canvas * 0.32, y: canvas * 0.82),
        startRadius: 0,
        endCenter: CGPoint(x: canvas * 0.32, y: canvas * 0.82),
        endRadius: canvas * 0.68,
        options: []
    )

    let lowerShade = gradient(
        [color(0x48505C, 0), color(0x48505C, 0.10)],
        [0, 1]
    )
    context.drawLinearGradient(
        lowerShade,
        start: CGPoint(x: 0, y: canvas * 0.55),
        end: CGPoint(x: 0, y: 0),
        options: []
    )
}

func drawFace(_ context: CGContext) {
    let faceRadius: CGFloat = 300
    let faceRect = CGRect(
        x: center.x - faceRadius,
        y: center.y - faceRadius,
        width: faceRadius * 2,
        height: faceRadius * 2
    )

    // Soft contact shadow so the dial sits above the silver tile.
    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -24),
        blur: 48,
        color: color(0x0A0D12, 0.42)
    )
    context.setFillColor(color(0x111318))
    context.fillEllipse(in: faceRect)
    context.restoreGState()

    context.saveGState()
    context.addEllipse(in: faceRect)
    context.clip()

    let faceGradient = gradient(
        [color(0x303846), color(0x171D27), color(0x0B0F15)],
        [0, 0.48, 1]
    )
    context.drawLinearGradient(
        faceGradient,
        start: CGPoint(x: center.x, y: center.y + faceRadius),
        end: CGPoint(x: center.x, y: center.y - faceRadius),
        options: []
    )

    let faceLight = gradient(
        [color(0xFFFFFF, 0.10), color(0xFFFFFF, 0)],
        [0, 1]
    )
    context.drawRadialGradient(
        faceLight,
        startCenter: CGPoint(x: canvas * 0.42, y: canvas * 0.70),
        startRadius: 0,
        endCenter: CGPoint(x: canvas * 0.42, y: canvas * 0.70),
        endRadius: canvas * 0.44,
        options: []
    )
    context.restoreGState()

    // Rim.
    context.setStrokeColor(color(0xFFFFFF, 0.15))
    context.setLineWidth(2.5)
    context.strokeEllipse(in: faceRect.insetBy(dx: 1.25, dy: 1.25))

    context.setStrokeColor(color(0x000000, 0.50))
    context.setLineWidth(1.5)
    context.strokeEllipse(in: faceRect.insetBy(dx: 3.5, dy: 3.5))

    // Engraved channel behind the metric ring.
    let channelRadius: CGFloat = 215
    context.setLineCap(.round)
    context.setStrokeColor(color(0x07080A, 0.78))
    context.setLineWidth(82)
    context.strokeEllipse(
        in: CGRect(
            x: center.x - channelRadius,
            y: center.y - channelRadius,
            width: channelRadius * 2,
            height: channelRadius * 2
        )
    )

    context.setStrokeColor(color(0x2D3138, 0.65))
    context.setLineWidth(1.5)
    context.strokeEllipse(
        in: CGRect(
            x: center.x - channelRadius - 41,
            y: center.y - channelRadius - 41,
            width: (channelRadius + 41) * 2,
            height: (channelRadius + 41) * 2
        )
    )
    context.setStrokeColor(color(0xFFFFFF, 0.07))
    context.setLineWidth(1.5)
    context.strokeEllipse(
        in: CGRect(
            x: center.x - channelRadius + 41,
            y: center.y - channelRadius + 41,
            width: (channelRadius - 41) * 2,
            height: (channelRadius - 41) * 2
        )
    )
}

func drawMeter(_ context: CGContext) {
    let radius: CGFloat = 215
    let lineWidth: CGFloat = 58
    // One anodized blue, graded around the ring from ice to cobalt. Keeping
    // the palette analogous gives the icon a calmer, more instrument-like
    // feel than four unrelated data colors.
    let segments: [(CGFloat, CGFloat, CGColor, CGColor)] = [
        (135, 76.5, color(0xBFD9FF), color(0x8FB8FF)),
        (64.5, 6.0, color(0x8FB8FF), color(0x6699F5)),
        (-6.0, -64.5, color(0x6699F5), color(0x467BDF)),
        (-76.5, -135, color(0x467BDF), color(0x345FB8))
    ]

    context.setLineCap(.round)
    context.setLineJoin(.round)

    // A restrained outer bloom lifts the colored ring off the graphite face.
    // Each segment is then filled with a top-lit gradient inside its stroke.
    for (start, end, topColor, bottomColor) in segments {
        let path = arcPath(center: center, radius: radius, start: start, end: end)

        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -5),
            blur: 22,
            color: bottomColor.copy(alpha: 0.38)!
        )
        context.addPath(path)
        context.setStrokeColor(bottomColor)
        context.setLineWidth(lineWidth)
        context.strokePath()
        context.restoreGState()

        let outline = path.copy(
            strokingWithWidth: lineWidth,
            lineCap: .round,
            lineJoin: .round,
            miterLimit: 10
        )
        context.saveGState()
        context.addPath(outline)
        context.clip()
        let segmentGradient = gradient(
            [topColor, bottomColor],
            [0, 1]
        )
        let bounds = outline.boundingBox
        context.drawLinearGradient(
            segmentGradient,
            start: CGPoint(x: 0, y: bounds.maxY),
            end: CGPoint(x: 0, y: bounds.minY),
            options: []
        )
        context.restoreGState()
    }

    // Inset highlight along the upper edge of each segment.
    for (start, end, _, _) in segments {
        let path = arcPath(center: center, radius: radius + 17, start: start, end: end)
        context.addPath(path)
        context.setStrokeColor(color(0xFFFFFF, 0.12))
        context.setLineWidth(5)
        context.strokePath()
    }

    // Darker lower edge gives the ring thickness.
    for (start, end, _, _) in segments {
        let path = arcPath(center: center, radius: radius - 20, start: start, end: end)
        context.addPath(path)
        context.setStrokeColor(color(0x000000, 0.18))
        context.setLineWidth(8)
        context.strokePath()
    }
}

func drawNeedle(_ context: CGContext) {
    let angle = degrees(43)
    let direction = CGVector(dx: cos(angle), dy: sin(angle))
    let normal = CGVector(dx: -direction.dy, dy: direction.dx)
    let tip = CGPoint(
        x: center.x + direction.dx * 184,
        y: center.y + direction.dy * 184
    )
    let tail = CGPoint(
        x: center.x - direction.dx * 42,
        y: center.y - direction.dy * 42
    )

    let needle = CGMutablePath()
    needle.move(to: tip)
    needle.addLine(to: CGPoint(
        x: tail.x + normal.dx * 11,
        y: tail.y + normal.dy * 11
    ))
    needle.addLine(to: CGPoint(
        x: tail.x - normal.dx * 11,
        y: tail.y - normal.dy * 11
    ))
    needle.closeSubpath()

    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -7),
        blur: 20,
        color: color(0x000000, 0.58)
    )
    context.addPath(needle)
    context.setFillColor(color(0xF7F8FA))
    context.fillPath()
    context.restoreGState()

    // A narrow specular edge on the leading half of the needle.
    let highlight = CGMutablePath()
    highlight.move(to: CGPoint(
        x: tip.x - normal.dx * 1.5,
        y: tip.y - normal.dy * 1.5
    ))
    highlight.addLine(to: CGPoint(
        x: tail.x - normal.dx * 3,
        y: tail.y - normal.dy * 3
    ))
    highlight.addLine(to: CGPoint(
        x: tail.x - normal.dx * 9,
        y: tail.y - normal.dy * 9
    ))
    highlight.closeSubpath()
    context.addPath(highlight)
    context.setFillColor(color(0xFFFFFF, 0.42))
    context.fillPath()

    let hubRect = CGRect(
        x: center.x - 32,
        y: center.y - 32,
        width: 64,
        height: 64
    )
    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -5),
        blur: 16,
        color: color(0x000000, 0.55)
    )
    context.setFillColor(color(0xF4F5F7))
    context.fillEllipse(in: hubRect)
    context.restoreGState()

    let hubGradient = gradient(
        [color(0xFFFFFF), color(0xC9CED6)],
        [0, 1]
    )
    context.saveGState()
    context.addEllipse(in: hubRect)
    context.clip()
    context.drawLinearGradient(
        hubGradient,
        start: CGPoint(x: center.x, y: center.y + 32),
        end: CGPoint(x: center.x, y: center.y - 32),
        options: []
    )
    context.restoreGState()

    context.setFillColor(color(0x171A20))
    context.fillEllipse(in: CGRect(
        x: center.x - 16,
        y: center.y - 16,
        width: 32,
        height: 32
    ))
    context.setFillColor(color(0x7EA9FF))
    context.fillEllipse(in: CGRect(
        x: center.x - 5.5,
        y: center.y - 5.5,
        width: 11,
        height: 11
    ))
}

func renderComposite(pixels: Int) -> CGImage? {
    guard let context = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let scale = CGFloat(pixels) / canvas
    context.scaleBy(x: scale, y: scale)

    let inset = canvas * 0.0977
    let tile = CGRect(
        x: inset,
        y: inset,
        width: canvas - inset * 2,
        height: canvas - inset * 2
    )
    let radius = tile.width * 0.224
    let squircle = CGPath(
        roundedRect: tile,
        cornerWidth: radius,
        cornerHeight: radius,
        transform: nil
    )

    context.saveGState()
    context.addPath(squircle)
    context.clip()

    let tileGradient = gradient(
        [color(0xF6F7F9), color(0xE7E9ED), color(0xCDD2D9)],
        [0, 0.58, 1]
    )
    context.drawLinearGradient(
        tileGradient,
        start: CGPoint(x: 0, y: canvas),
        end: CGPoint(x: 0, y: 0),
        options: []
    )

    drawSurface(context)
    drawFace(context)
    drawMeter(context)
    drawNeedle(context)
    context.restoreGState()

    context.addPath(squircle)
    context.setStrokeColor(color(0xFFFFFF, 0.55))
    context.setLineWidth(canvas * 0.0035)
    context.strokePath()

    return context.makeImage()
}

func write(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        fatalError("Could not create PNG destination for \(url.lastPathComponent)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        fatalError("Could not write \(url.lastPathComponent)")
    }
}

try FileManager.default.createDirectory(at: assetsDirectory, withIntermediateDirectories: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let layers: [(String, (CGContext) -> Void)] = [
    ("Surface.png", drawSurface),
    ("Face.png", drawFace),
    ("Meter.png", drawMeter),
    ("Needle.png", drawNeedle)
]

for (name, draw) in layers {
    write(renderLayer(draw), to: assetsDirectory.appendingPathComponent(name))
}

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
    guard let image = renderComposite(pixels: pixels) else {
        fatalError("Could not render \(name)")
    }
    write(image, to: iconset.appendingPathComponent(name))
}

if let preview = renderComposite(pixels: 1024) {
    write(preview, to: root.appendingPathComponent("build/AppIcon-preview.png"))
}

print("Wrote \(layers.count) icon layers to \(assetsDirectory.path)")
print("Wrote iconset to \(iconset.path)")
