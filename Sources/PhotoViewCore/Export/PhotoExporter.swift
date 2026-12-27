// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import UniformTypeIdentifiers

public struct ExportOptions: Equatable, Sendable {
    public enum Format: String, CaseIterable, Identifiable, Sendable {
        case jpeg, png, heic, tiff

        public var id: String { rawValue }
        public var type: UTType {
            switch self {
            case .jpeg: .jpeg
            case .png: .png
            case .heic: .heic
            case .tiff: .tiff
            }
        }
        public var hasQuality: Bool { self == .jpeg || self == .heic }
    }

    public var format = Format.jpeg
    /// 0.1 to 1.
    public var quality = 0.85
    /// Longest side in pixels, or nil to keep the size.
    public var maxSide: Int?
    public var metadata = MetadataPolicy.withoutLocation

    public init() {}
}

public enum PhotoExporter {
    /// Converts one photo into `folder` under a free name and returns the new file.
    public static func export(_ url: URL, options: ExportOptions, to folder: URL) throws -> URL {
        let image = try options.maxSide.map { try ImageDecoder.image(at: url, maxSide: $0, usesPreview: false) } ?? ImageDecoder.fullImage(at: url)
        let suffix = options.format.type.preferredFilenameExtension ?? options.format.rawValue
        let name = url.deletingPathExtension().lastPathComponent + "." + (suffix == "jpeg" ? "jpg" : suffix)
        let target = FileActions.freeURL(for: name, in: folder)
        try ImageWriter.write(image, to: target, type: options.format.type, quality: options.quality, metadata: options.metadata, original: url)
        return target
    }
}
