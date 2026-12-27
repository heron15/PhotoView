// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public struct PhotoSort: Equatable, Sendable {
    public enum Key: String, CaseIterable, Sendable { case name, modified, created, size }

    public var key: Key
    public var isAscending: Bool

    public init(key: Key = .name, isAscending: Bool = true) {
        self.key = key
        self.isAscending = isAscending
    }

    public func sorted(_ items: [PhotoItem]) -> [PhotoItem] {
        // Equal dates and sizes fall back to the name, so the order never changes between two reads.
        items.sorted { first, second in
            let order = compare(first, second)
            guard order != .orderedSame else { return first.name.localizedStandardCompare(second.name) == .orderedAscending }
            return isAscending ? order == .orderedAscending : order == .orderedDescending
        }
    }

    private func compare(_ first: PhotoItem, _ second: PhotoItem) -> ComparisonResult {
        switch key {
        case .name: first.name.localizedStandardCompare(second.name)
        case .modified: first.modified.compare(second.modified)
        case .created: first.created.compare(second.created)
        case .size: first.byteCount < second.byteCount ? .orderedAscending : first.byteCount > second.byteCount ? .orderedDescending : .orderedSame
        }
    }
}
