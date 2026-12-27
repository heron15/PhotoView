// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// The photos being browsed, in order, and which one is shown.
public struct PhotoSequence: Equatable, Sendable {
    /// What the user narrowed the list down to.
    public struct Filter: Equatable, Sendable {
        public var text = ""
        public var favoritesOnly = false

        public init(text: String = "", favoritesOnly: Bool = false) {
            self.text = text
            self.favoritesOnly = favoritesOnly
        }

        public var isActive: Bool { favoritesOnly || !text.isEmpty }

        func matches(_ item: PhotoItem) -> Bool {
            (!favoritesOnly || item.isFavorite) && (text.isEmpty || item.name.localizedStandardContains(text))
        }
    }

    private var all: [PhotoItem] = []
    public private(set) var items: [PhotoItem] = []
    public private(set) var index: Int?
    public private(set) var sort: PhotoSort
    public private(set) var filter = Filter()

    public init(sort: PhotoSort = PhotoSort()) { self.sort = sort }

    public var current: PhotoItem? { index.map { items[$0] } }
    public var totalCount: Int { all.count }

    /// Replaces the list. Stays on `url`, or on the photo shown now; when that one is gone, on its neighbour.
    public mutating func replace(with photos: [PhotoItem], selecting url: URL? = nil) {
        all = sort.sorted(photos)
        refresh(selecting: url ?? current?.url)
    }

    public mutating func setSort(_ sort: PhotoSort) {
        self.sort = sort
        all = sort.sorted(all)
        refresh(selecting: current?.url)
    }

    public mutating func setFilter(_ filter: Filter) {
        self.filter = filter
        refresh(selecting: current?.url)
    }

    public mutating func select(_ url: URL) {
        if let position = items.firstIndex(where: { $0.url == url }) { index = position }
    }

    public mutating func remove(_ urls: Set<URL>) {
        // Move on to the next photo that stays, or back to the last one before it.
        let next = index.flatMap { start in
            items[start...].first { !urls.contains($0.url) } ?? items[..<start].last { !urls.contains($0.url) }
        }
        all.removeAll { urls.contains($0.url) }
        refresh(selecting: next?.url)
    }

    /// Swaps in new details of a file, such as after a rename or an edit.
    public mutating func update(_ url: URL, to item: PhotoItem) {
        guard all.contains(where: { $0.url == url }) else { return }
        let wasCurrent = current?.url == url
        all.removeAll { $0.url == url || $0.url == item.url }
        all.append(item)
        all = sort.sorted(all)
        refresh(selecting: wasCurrent ? item.url : current?.url)
    }

    /// Position `step` photos away, or nil at an end when not wrapping around.
    public func position(movingBy step: Int, wraps: Bool) -> Int? {
        guard let index, !items.isEmpty else { return nil }
        let target = index + step
        if items.indices.contains(target) { return target }
        guard wraps, items.count > 1 else { return nil }
        return (target % items.count + items.count) % items.count
    }

    @discardableResult
    public mutating func move(by step: Int, wraps: Bool) -> Bool {
        guard let target = position(movingBy: step, wraps: wraps) else { return false }
        index = target
        return true
    }

    public mutating func move(to position: Int) {
        guard !items.isEmpty else { return }
        index = min(max(position, 0), items.count - 1)
    }

    private mutating func refresh(selecting url: URL?) {
        let previous = index
        items = filter.isActive ? all.filter(filter.matches) : all
        if items.isEmpty {
            index = nil
        } else if let url, let position = items.firstIndex(where: { $0.url == url }) {
            index = position
        } else {
            index = min(previous ?? 0, items.count - 1)
        }
    }
}
