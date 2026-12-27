// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Favorites are kept as a Finder tag on the file, so they survive moves and need no database.
public enum FavoriteTag {
    public static let name = "Favorite"

    public static func set(_ isFavorite: Bool, on url: URL) throws {
        let file = url as NSURL
        file.removeAllCachedResourceValues()
        var value: AnyObject?
        try file.getResourceValue(&value, forKey: .tagNamesKey)
        var tags = (value as? [String]) ?? []
        tags.removeAll { $0 == name }
        if isFavorite { tags.append(name) }
        try file.setResourceValue(tags, forKey: .tagNamesKey)
    }
}
