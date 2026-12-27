// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import PhotoViewCore

/// A folder that is removed when the test ends.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "PhotoViewTests-\(UUID().uuidString)").standardizedFileURL
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    func file(_ name: String) -> URL { url.appending(path: name) }

    @discardableResult
    func photo(_ name: String, width: Int = 80, height: Int = 60, type: UTType = .png, properties: [CFString: Any] = [:]) throws -> URL {
        try write(Fixture.quarters(width: width, height: height), name, type: type, properties: properties)
    }

    @discardableResult
    func write(_ image: CGImage, _ name: String, type: UTType, properties: [CFString: Any] = [:]) throws -> URL {
        let target = file(name)
        let destination = CGImageDestinationCreateWithURL(target as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw PhotoError.cannotWrite(name) }
        return target
    }
}

enum Corner { case topLeft, topRight, bottomLeft, bottomRight }

enum Fixture {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    static func context(_ width: Int, _ height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    /// Red top left, green top right, blue bottom left, white bottom right.
    static func quarters(width: Int = 80, height: Int = 60) -> CGImage {
        let context = context(width, height)
        let w = CGFloat(width) / 2, h = CGFloat(height) / 2
        for (x, y, color) in [(0, h, (1, 0, 0)), (w, h, (0, 1, 0)), (0, 0, (0, 0, 1)), (w, 0, (1, 1, 1))] as [(CGFloat, CGFloat, (CGFloat, CGFloat, CGFloat))] {
            context.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1))
            context.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        return context.makeImage()!
    }

    static func gray(_ level: CGFloat, width: Int = 64, height: Int = 64) -> CGImage {
        let context = context(width, height)
        context.setFillColor(CGColor(srgbRed: level, green: level, blue: level, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }
}

/// Red, green, blue and alpha of one pixel, counted from the top left.
func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [Int] {
    let context = Fixture.context(image.width, image.height)
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
    return (0..<4).map { Int(bytes[(y * image.width + x) * 4 + $0]) }
}

/// Letters of the corner colors, reading top left, top right, bottom left, bottom right: "RGBW" for the untouched fixture.
func corners(_ image: CGImage) -> String {
    let (w, h) = (image.width, image.height)
    return [(w / 5, h / 5), (w * 4 / 5, h / 5), (w / 5, h * 4 / 5), (w * 4 / 5, h * 4 / 5)].map { x, y in
        let value = pixel(image, x, y).map { $0 > 128 }
        return value[0] && value[1] && value[2] ? "W" : value[0] ? "R" : value[1] ? "G" : value[2] ? "B" : "?"
    }.joined()
}
