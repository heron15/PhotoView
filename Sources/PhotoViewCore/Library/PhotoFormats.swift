// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Which files count as photos, and which of them can be written.
public enum PhotoFormats {
    private static let readable = Set((CGImageSourceCopyTypeIdentifiers() as? [String]) ?? [])
    private static let writable = Set((CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? [])

    /// Types the app offers to become the default for. Must match `CFBundleDocumentTypes` in Info.plist.
    public static let defaultAppTypes: [UTType] = [
        "public.jpeg", "public.png", "public.heic", "public.heif", "com.compuserve.gif", "public.tiff",
        "org.webmproject.webp", "com.microsoft.bmp", "public.avif", "public.svg-image",
        "com.adobe.raw-image", "com.canon.cr2-raw-image", "com.canon.cr3-raw-image", "com.nikon.raw-image",
        "com.sony.arw-raw-image", "com.fuji.raw-image", "com.panasonic.rw2-raw-image", "com.olympus.raw-image",
    ].compactMap { UTType($0) }

    public static func type(of url: URL) -> UTType? {
        UTType(filenameExtension: url.pathExtension)
    }

    public static func isPhoto(_ url: URL) -> Bool {
        guard let type = type(of: url) else { return false }
        return isPhoto(type)
    }

    public static func isPhoto(_ type: UTType) -> Bool {
        // ImageIO also reads PDF pages and icons of apps, which nobody expects while browsing photos.
        guard type.conforms(to: .image), !type.conforms(to: .pdf) else { return false }
        return readable.contains(type.identifier) || type.conforms(to: .svg) || type.conforms(to: .rawImage)
    }

    public static func isVector(_ url: URL) -> Bool { type(of: url)?.conforms(to: .svg) ?? false }

    public static func isRaw(_ url: URL) -> Bool { type(of: url)?.conforms(to: .rawImage) ?? false }

    public static func canWrite(_ type: UTType) -> Bool { writable.contains(type.identifier) }

    public static func supportsTransparency(_ type: UTType) -> Bool {
        type != .jpeg && type != .bmp
    }
}
