// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics

/// How many pixels have each brightness from 0 to 255, measured on a small copy of the photo.
public struct Histogram: Equatable, Sendable {
    public private(set) var red = [Int](repeating: 0, count: 256)
    public private(set) var green = [Int](repeating: 0, count: 256)
    public private(set) var blue = [Int](repeating: 0, count: 256)
    public private(set) var luminance = [Int](repeating: 0, count: 256)
    public private(set) var pixelCount = 0
    /// Average difference between the strongest and weakest channel, 0 to 1.
    public private(set) var colorfulness = 0.0

    public init?(_ image: CGImage) {
        let scale = min(1, 256 / CGFloat(max(image.width, image.height)))
        let width = max(1, Int(CGFloat(image.width) * scale))
        let height = max(1, Int(CGFloat(image.height) * scale))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }

        var spread = 0
        for offset in stride(from: 0, to: width * height * 4, by: 4) where bytes[offset + 3] > 127 {
            let (r, g, b) = (Int(bytes[offset]), Int(bytes[offset + 1]), Int(bytes[offset + 2]))
            red[r] += 1
            green[g] += 1
            blue[b] += 1
            luminance[min(255, (r * 2126 + g * 7152 + b * 722) / 10000)] += 1
            spread += max(r, g, b) - min(r, g, b)
            pixelCount += 1
        }
        guard pixelCount > 0 else { return nil }
        colorfulness = Double(spread) / Double(pixelCount) / 255
    }

    /// Brightness, 0 to 1, that `fraction` of the pixels stay below.
    public func percentile(_ fraction: Double) -> Double {
        let target = Int(Double(pixelCount) * fraction)
        var seen = 0
        for (level, count) in luminance.enumerated() {
            seen += count
            if seen > target { return Double(level) / 255 }
        }
        return 1
    }
}
