// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// One photo file in a folder.
public struct PhotoItem: Identifiable, Hashable, Sendable {
    public let url: URL
    public let modified: Date
    public let created: Date
    public let byteCount: Int64
    public var isFavorite: Bool

    public var id: URL { url }
    public var name: String { url.lastPathComponent }

    public init(url: URL, modified: Date = .distantPast, created: Date = .distantPast, byteCount: Int64 = 0, isFavorite: Bool = false) {
        self.url = url
        self.modified = modified
        self.created = created
        self.byteCount = byteCount
        self.isFavorite = isFavorite
    }

    static let resourceKeys: Set<URLResourceKey> = [
        .isRegularFileKey, .contentModificationDateKey, .creationDateKey, .fileSizeKey, .tagNamesKey,
    ]

    /// Reads the file's details from disk. Nil when it is gone or is not a file.
    public init?(reading url: URL) {
        var url = url.standardizedFileURL
        url.removeAllCachedResourceValues()
        guard let values = try? url.resourceValues(forKeys: Self.resourceKeys), values.isRegularFile == true else { return nil }
        self.init(
            url: url,
            modified: values.contentModificationDate ?? .distantPast,
            created: values.creationDate ?? .distantPast,
            byteCount: Int64(values.fileSize ?? 0),
            isFavorite: values.tagNames?.contains(FavoriteTag.name) ?? false
        )
    }
}
