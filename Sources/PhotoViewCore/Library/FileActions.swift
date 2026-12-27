// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Changes to photo files. Nothing here overwrites or permanently deletes a file.
public enum FileActions {
    /// Moves a file to the Trash and returns where it went, for undo.
    public static func trash(_ url: URL) throws -> URL {
        var result: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &result)
        return (result as URL?) ?? url
    }

    /// Puts a file from the Trash back. A newer file in its place goes to the Trash instead.
    /// - Returns: where the newer file is now, if there was one.
    @discardableResult
    public static func restore(_ trashed: URL, to url: URL) throws -> URL? {
        let replaced = FileManager.default.fileExists(atPath: url.path) ? try trash(url) : nil
        try FileManager.default.moveItem(at: trashed, to: url)
        return replaced
    }

    /// Renames a file and keeps its extension.
    public static func rename(_ url: URL, to newName: String) throws -> URL {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains(":") else { throw PhotoError.invalidName }
        let folder = url.deletingLastPathComponent()
        let target = url.pathExtension.isEmpty ? folder.appending(path: name) : folder.appending(path: name).appendingPathExtension(url.pathExtension)
        guard target.path != url.path else { return url }
        // On a disk that ignores case, "a.jpg" and "A.jpg" are the same file, and changing only the case is fine.
        let isCaseChange = target.path.lowercased() == url.path.lowercased()
        guard isCaseChange || !FileManager.default.fileExists(atPath: target.path) else { throw PhotoError.nameTaken(target.lastPathComponent) }
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }

    public static func copy(_ url: URL, to folder: URL) throws -> URL {
        let target = freeURL(for: url.lastPathComponent, in: folder)
        try FileManager.default.copyItem(at: url, to: target)
        return target
    }

    public static func move(_ url: URL, to folder: URL) throws -> URL {
        guard url.deletingLastPathComponent().standardizedFileURL.path != folder.standardizedFileURL.path else { return url }
        let target = freeURL(for: url.lastPathComponent, in: folder)
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }

    /// `name` in `folder`, with a number added when it is taken: "a.jpg", "a 2.jpg", "a 3.jpg".
    public static func freeURL(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let suffix = (name as NSString).pathExtension
        var target = folder.appending(path: name)
        var number = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appending(path: suffix.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(suffix)")
            number += 1
        }
        return target
    }
}
