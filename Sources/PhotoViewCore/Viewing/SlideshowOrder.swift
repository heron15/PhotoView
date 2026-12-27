// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Which photo a slide show goes to next. Shuffled shows visit every photo once before any repeats.
public struct SlideshowOrder: Sendable {
    private var remaining: [URL] = []
    private let isShuffled: Bool
    private let repeats: Bool

    public init(isShuffled: Bool, repeats: Bool) {
        self.isShuffled = isShuffled
        self.repeats = repeats
    }

    public mutating func start(_ photos: [URL], at current: URL?) {
        if isShuffled {
            remaining = photos.filter { $0 != current }.shuffled()
        } else {
            let position = current.flatMap(photos.firstIndex(of:)) ?? -1
            remaining = Array(photos.dropFirst(position + 1))
        }
    }

    /// Next photo, or nil when the show is over. `photos` is the list as it is now, so deleted photos are skipped.
    public mutating func next(in photos: [URL], after current: URL?) -> URL? {
        let available = Set(photos)
        while !remaining.isEmpty {
            let url = remaining.removeFirst()
            if available.contains(url) { return url }
        }
        guard repeats, photos.count > 1 else { return nil }
        remaining = isShuffled ? photos.shuffled() : photos
        if remaining.first == current { remaining.append(remaining.removeFirst()) }
        return remaining.removeFirst()
    }
}
