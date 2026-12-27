// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import ImageIO
import UniformTypeIdentifiers

/// What is known about a photo without decoding it.
public struct PhotoHeader: Equatable, Sendable {
    /// Size as shown, after the camera's rotation is applied.
    public let pixelSize: CGSize
    public let frameCount: Int
    /// Moves, like a GIF. A TIFF with several pages does not.
    public let isAnimated: Bool
}

/// Reads photos from disk, already turned the right way up. Blocking; call from a `BackgroundQueue`.
public enum ImageDecoder {
    /// The longest side the graphics hardware can show as one image.
    public static let longestSide = 16384
    /// Vector files have no pixels of their own, so small ones are treated as this large.
    private static let vectorSide: CGFloat = 2048

    public static func header(of url: URL) throws -> PhotoHeader {
        if PhotoFormats.isVector(url) {
            return PhotoHeader(pixelSize: vectorSize(try vector(url)), frameCount: 1, isAnimated: false)
        }
        let source = try source(url)
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue, width > 0, height > 0
        else { throw PhotoError.unreadable(url.lastPathComponent) }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let frameCount = CGImageSourceGetCount(source)
        let type = CGImageSourceGetType(source).flatMap { UTType($0 as String) }
        let moves = type.map { [UTType.gif, .png, .webP].contains($0) || $0.identifier == "public.heics" || $0.identifier == "public.avis" } ?? false
        return PhotoHeader(
            pixelSize: orientation >= 5 ? CGSize(width: height, height: width) : CGSize(width: width, height: height),
            frameCount: frameCount,
            isAnimated: moves && frameCount > 1
        )
    }

    /// Decodes with the longest side at most `maxSide` pixels. Never enlarges.
    /// - Parameter usesPreview: lets RAW files answer with the preview the camera stored, which is much faster.
    public static func image(at url: URL, maxSide: Int = longestSide, usesPreview: Bool = true) throws -> CGImage {
        if PhotoFormats.isVector(url) { return try drawVector(url, maxSide: maxSide) }
        let source = try source(url)
        let index = CGImageSourceGetPrimaryImageIndex(source)
        if usesPreview, PhotoFormats.isRaw(url),
           let preview = thumbnail(source, index, maxSide, key: kCGImageSourceCreateThumbnailFromImageIfAbsent),
           max(preview.width, preview.height) >= min(maxSide, 1600) {
            return preview
        }
        return try decode(url, side: min(maxSide, longestSide))
    }

    /// Decodes every pixel, however large the photo is. For saving, where nothing may be lost.
    public static func fullImage(at url: URL) throws -> CGImage {
        let size = try header(of: url).pixelSize
        return try decode(url, side: Int(max(size.width, size.height)))
    }

    /// Small picture for lists. Uses the one stored in the file when it is large enough.
    public static func thumbnail(at url: URL, side: Int) throws -> CGImage {
        if PhotoFormats.isVector(url) { return try drawVector(url, maxSide: side) }
        let source = try source(url)
        let index = CGImageSourceGetPrimaryImageIndex(source)
        if let stored = thumbnail(source, index, side, key: kCGImageSourceCreateThumbnailFromImageIfAbsent),
           max(stored.width, stored.height) >= side * 3 / 4 {
            return stored
        }
        return try decode(url, side: side)
    }

    private static func decode(_ url: URL, side: Int) throws -> CGImage {
        if PhotoFormats.isVector(url) { return try drawVector(url, maxSide: side) }
        let source = try source(url)
        guard let image = thumbnail(source, CGImageSourceGetPrimaryImageIndex(source), side, key: kCGImageSourceCreateThumbnailFromImageAlways) else {
            throw PhotoError.unreadable(url.lastPathComponent)
        }
        return image
    }

    private static func source(_ url: URL) throws -> CGImageSource {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options), CGImageSourceGetCount(source) > 0 else {
            throw PhotoError.unreadable(url.lastPathComponent)
        }
        return source
    }

    private static func thumbnail(_ source: CGImageSource, _ index: Int, _ side: Int, key: CFString) -> CGImage? {
        let options: [CFString: Any] = [
            key: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
    }

    private static func vector(_ url: URL) throws -> NSImage {
        guard let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0 else {
            throw PhotoError.unreadable(url.lastPathComponent)
        }
        return image
    }

    private static func vectorSize(_ image: NSImage) -> CGSize {
        let scale = max(1, vectorSide / max(image.size.width, image.size.height))
        return CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
    }

    private static func drawVector(_ url: URL, maxSide: Int) throws -> CGImage {
        let image = try vector(url)
        let full = vectorSize(image)
        let scale = min(1, CGFloat(maxSide) / max(full.width, full.height))
        let size = CGSize(width: max(1, (full.width * scale).rounded()), height: max(1, (full.height * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw PhotoError.unreadable(url.lastPathComponent) }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: CGRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        guard let result = context.makeImage() else { throw PhotoError.unreadable(url.lastPathComponent) }
        return result
    }
}
