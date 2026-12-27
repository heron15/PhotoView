// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Which details of the original photo go into a saved one.
public enum MetadataPolicy: String, CaseIterable, Sendable { case all, withoutLocation, none }

public enum ImageWriter {
    /// Writes to a temporary file first, so a failure never leaves a half-written photo at `url`.
    /// - Parameter original: file whose camera details are copied.
    public static func write(
        _ image: CGImage, to url: URL, type: UTType, quality: Double = 0.92, metadata: MetadataPolicy = .all, original: URL? = nil
    ) throws {
        let manager = FileManager.default
        let folder = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? manager.removeItem(at: folder) }
        let draft = folder.appending(path: url.lastPathComponent)

        let picture = PhotoFormats.supportsTransparency(type) ? image : try flattened(image)
        var properties = original.map { details(of: $0, policy: metadata) } ?? [:]
        properties[kCGImageDestinationLossyCompressionQuality] = quality
        guard let destination = CGImageDestinationCreateWithURL(draft as CFURL, type.identifier as CFString, 1, nil) else {
            throw PhotoError.cannotWrite(url.lastPathComponent)
        }
        CGImageDestinationAddImage(destination, picture, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw PhotoError.cannotWrite(url.lastPathComponent) }

        if manager.fileExists(atPath: url.path) {
            _ = try manager.replaceItemAt(url, withItemAt: draft)
        } else {
            try manager.moveItem(at: draft, to: url)
        }
    }

    /// Camera, date, author and place. Leaves out the stored thumbnail, which would still show cropped or hidden parts,
    /// and the rotation, which is already part of the saved picture.
    static func details(of url: URL, policy: MetadataPolicy) -> [CFString: Any] {
        guard policy != .none, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let all = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil) as? [CFString: Any]
        else { return [:] }
        var result: [CFString: Any] = [kCGImagePropertyOrientation: 1]
        var keys = [kCGImagePropertyExifDictionary, kCGImagePropertyTIFFDictionary, kCGImagePropertyExifAuxDictionary, kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight]
        // IPTC can hold the name of the place.
        if policy == .all { keys += [kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary] }
        for key in keys { result[key] = all[key] }
        if var tiff = result[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            result[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = result[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = nil
            exif[kCGImagePropertyExifPixelYDimension] = nil
            result[kCGImagePropertyExifDictionary] = exif
        }
        return result
    }

    /// JPEG has no transparency; without this, clear areas would turn black.
    private static func flattened(_ image: CGImage) throws -> CGImage {
        guard ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) else { return image }
        let space = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw PhotoError.cannotWrite("Photo") }
        let area = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(area)
        context.draw(image, in: area)
        guard let result = context.makeImage() else { throw PhotoError.cannotWrite("Photo") }
        return result
    }
}
