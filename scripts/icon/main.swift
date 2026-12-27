// Draws the app icon at every size macOS needs. Run through scripts/make-icon.sh.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [
        CGFloat(hex >> 16 & 0xFF) / 255, CGFloat(hex >> 8 & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha,
    ])!
}

func gradient(_ colors: [CGColor]) -> CGGradient { CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil)! }

/// A mountain with rounded peaks that runs past the bottom of the picture.
func mountain(_ points: [CGPoint], radius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.move(to: points[0])
    for index in 1..<(points.count - 1) { path.addArc(tangent1End: points[index], tangent2End: points[index + 1], radius: radius) }
    path.addLine(to: points[points.count - 1])
    path.closeSubpath()
    return path
}

func drawIcon(pixels: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // Draw on a 1024-point canvas with the origin at the top left.
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: -scale)
    context.translateBy(x: 0, y: -1024)

    // Apple's icon grid: an 824-point rounded square, centred.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(0x000000, 0.3))
    context.addPath(shape)
    context.setFillColor(color(0xF27A54))
    context.fillPath()
    context.restoreGState()

    context.addPath(shape)
    context.clip()
    context.drawLinearGradient(
        gradient([color(0x5B3FD6), color(0xE0559B), color(0xFFB45E)]), start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 760), options: .drawsAfterEndLocation
    )
    context.setFillColor(color(0xFFF3D6))
    context.fillEllipse(in: CGRect(x: 588, y: 262, width: 176, height: 176))

    context.addPath(mountain([CGPoint(x: 380, y: 1000), CGPoint(x: 700, y: 510), CGPoint(x: 1080, y: 1000)], radius: 46))
    context.setFillColor(color(0x7A3BB8))
    context.fillPath()
    context.addPath(mountain([CGPoint(x: -60, y: 1000), CGPoint(x: 370, y: 430), CGPoint(x: 800, y: 1000)], radius: 52))
    context.setFillColor(color(0x33207E))
    context.fillPath()
    return context.makeImage()!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let destination = CGImageDestinationCreateWithURL(output.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, drawIcon(pixels: points * scale), nil)
        guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(name)") }
    }
}
