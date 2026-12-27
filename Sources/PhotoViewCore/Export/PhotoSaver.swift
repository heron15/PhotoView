// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Saves edits and rotations back to photo files.
public enum PhotoSaver {
    /// Whether saving over the file keeps what it is: not a RAW, vector, animation or several pages.
    public static func canReplace(_ url: URL, state: EditState) -> Bool {
        guard let type = PhotoFormats.type(of: url), PhotoFormats.canWrite(type), !PhotoFormats.isRaw(url), !PhotoFormats.isVector(url),
              state.background != .removed || PhotoFormats.supportsTransparency(type)
        else { return false }
        return (try? ImageDecoder.header(of: url).frameCount) == 1
    }

    /// Format for a new copy: the same one when possible, otherwise JPEG, or PNG when parts are transparent.
    public static func copyType(for url: URL, state: EditState) -> UTType {
        let type = PhotoFormats.type(of: url)
        if let type, PhotoFormats.canWrite(type), type != .gif, state.background != .removed || PhotoFormats.supportsTransparency(type) { return type }
        return state.background == .removed || type == .gif || PhotoFormats.isVector(url) ? .png : .jpeg
    }

    /// Decodes the original at full size, applies the edits and writes the result to a new file.
    public static func saveCopy(of url: URL, state: EditState, mask: CGImage?, to target: URL, type: UTType) throws {
        try ImageWriter.write(try render(url, state: state, mask: mask), to: target, type: type, original: url)
    }

    /// Replaces the file with the edited photo. The original goes to the Trash.
    /// - Returns: where the original is now.
    public static func replace(_ url: URL, state: EditState, mask: CGImage?) throws -> URL {
        guard let type = PhotoFormats.type(of: url) else { throw PhotoError.cannotWrite(url.lastPathComponent) }
        let manager = FileManager.default
        let folder = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? manager.removeItem(at: folder) }
        let draft = folder.appending(path: url.lastPathComponent)
        try ImageWriter.write(try render(url, state: state, mask: mask), to: draft, type: type, original: url)

        var kept = try url.resourceValues(forKeys: [.creationDateKey])
        let isFavorite = PhotoItem(reading: url)?.isFavorite ?? false
        let original = try FileActions.trash(url)
        do {
            try manager.moveItem(at: draft, to: url)
        } catch {
            try? manager.moveItem(at: original, to: url)
            throw error
        }
        var saved = url
        kept.contentModificationDate = nil
        try? saved.setResourceValues(kept)
        if isFavorite { try? FavoriteTag.set(true, on: url) }
        return original
    }

    /// Saves a rotation made while viewing. Only the rotation mark in the file changes, so no quality is lost.
    /// - Parameter quarterTurns: clockwise.
    public static func rotate(_ url: URL, quarterTurns: Int) throws {
        guard quarterTurns % 4 != 0 else { return }
        let name = url.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let type = CGImageSourceGetType(source) else { throw PhotoError.unreadable(name) }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let current = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let manager = FileManager.default
        let folder = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? manager.removeItem(at: folder) }
        let draft = folder.appending(path: name)
        guard let destination = CGImageDestinationCreateWithURL(draft as CFURL, type, CGImageSourceGetCount(source), nil) else { throw PhotoError.cannotWrite(name) }
        let options = [kCGImageDestinationOrientation: turned(orientation: current, quarterTurns: quarterTurns)] as CFDictionary
        guard CGImageDestinationCopyImageSource(destination, source, options, nil) else { throw PhotoError.cannotWrite(name) }
        _ = try manager.replaceItemAt(url, withItemAt: draft)
    }

    /// Whether `rotate` works for the file. Other formats have no rotation mark that apps agree on.
    public static func canRotateInPlace(_ url: URL) -> Bool {
        guard let type = PhotoFormats.type(of: url) else { return false }
        return type == .jpeg || type == .heic || type == .tiff
    }

    /// EXIF orientation after more clockwise quarter turns.
    static func turned(orientation: Int, quarterTurns: Int) -> Int {
        let cycles = [[1, 6, 3, 8], [2, 7, 4, 5]]
        guard let cycle = cycles.first(where: { $0.contains(orientation) }), let position = cycle.firstIndex(of: orientation) else { return 1 }
        return cycle[((position + quarterTurns) % 4 + 4) % 4]
    }

    private static func render(_ url: URL, state: EditState, mask: CGImage?) throws -> CGImage {
        try EditRenderer.final(try ImageDecoder.fullImage(at: url), state: state, mask: mask)
    }
}
