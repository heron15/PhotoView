// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum FolderReader {
    /// Photos directly inside a folder, in no particular order.
    public static func photos(in folder: URL) throws -> [PhotoItem] {
        try FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(PhotoItem.resourceKeys), options: .skipsHiddenFiles)
            .filter(PhotoFormats.isPhoto)
            .compactMap(PhotoItem.init(reading:))
    }

    public static func isFolder(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }
}
