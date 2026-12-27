// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import PhotoViewCore

struct LoadedPhoto: Sendable {
    let image: CGImage
    let header: PhotoHeader
}

private final class CacheEntry<Value> {
    let value: Value
    init(_ value: Value) { self.value = value }
}

extension PhotoItem {
    /// Changes when the file changes, so an edited photo is never shown from an old cache.
    var cacheKey: NSString { "\(url.path)|\(modified.timeIntervalSinceReferenceDate)|\(byteCount)" as NSString }
}

/// Decodes photos at screen size, and the neighbours ahead of time so that browsing feels instant.
/// Kept in memory only; nothing is written to disk.
@MainActor
final class PhotoLoader {
    private let queue = BackgroundQueue(name: "photos", width: 3)
    private let cache = NSCache<NSString, CacheEntry<LoadedPhoto>>()
    private var tasks: [NSString: Task<LoadedPhoto, any Error>] = [:]

    init() { cache.totalCostLimit = 160 << 20 }

    func cached(_ item: PhotoItem) -> LoadedPhoto? { cache.object(forKey: item.cacheKey)?.value }

    func photo(_ item: PhotoItem) async throws -> LoadedPhoto {
        if let photo = cached(item) { return photo }
        return try await task(for: item).value
    }

    /// Starts loading `items` and gives up on everything else that is still waiting.
    func prepare(_ items: [PhotoItem]) {
        let wanted = Set(items.map(\.cacheKey))
        for (key, task) in tasks where !wanted.contains(key) {
            task.cancel()
            tasks[key] = nil
        }
        for item in items where cached(item) == nil { _ = task(for: item) }
    }

    /// Every pixel, for zooming in. Not cached: one large photo can take hundreds of megabytes.
    func fullPhoto(_ item: PhotoItem) async throws -> CGImage {
        let url = item.url
        return try await queue.run { try ImageDecoder.image(at: url) }
    }

    private func task(for item: PhotoItem) -> Task<LoadedPhoto, any Error> {
        let key = item.cacheKey
        if let task = tasks[key] { return task }
        let url = item.url, screen = Self.screenSize, queue = queue
        let task = Task {
            let photo = try await queue.run {
                let header = try ImageDecoder.header(of: url)
                // As many pixels as the photo has when it fits the screen. Zooming in loads the rest.
                let scale = min(1, screen.width / header.pixelSize.width, screen.height / header.pixelSize.height)
                let side = Int((max(header.pixelSize.width, header.pixelSize.height) * scale).rounded(.up))
                return LoadedPhoto(image: try ImageDecoder.image(at: url, maxSide: side), header: header)
            }
            cache.setObject(CacheEntry(photo), forKey: key, cost: photo.image.bytesPerRow * photo.image.height)
            return photo
        }
        tasks[key] = task
        Task {
            _ = await task.result
            if tasks[key] == task { tasks[key] = nil }
        }
        return task
    }

    /// Pixels of the largest display.
    private static var screenSize: CGSize {
        let sizes = NSScreen.screens.map { CGSize(width: $0.frame.width * $0.backingScaleFactor, height: $0.frame.height * $0.backingScaleFactor) }
        return sizes.max { $0.width * $0.height < $1.width * $1.height } ?? CGSize(width: 2880, height: 1800)
    }
}

/// Small pictures for the filmstrip and the gallery.
@MainActor
final class ThumbnailStore {
    nonisolated static let side = 480
    private let queue = BackgroundQueue(name: "thumbnails", width: max(2, ProcessInfo.processInfo.activeProcessorCount / 2), quality: .utility)
    private let cache = NSCache<NSString, CacheEntry<CGImage>>()

    init() { cache.totalCostLimit = 100 << 20 }

    func cached(_ item: PhotoItem) -> CGImage? { cache.object(forKey: item.cacheKey)?.value }

    func thumbnail(_ item: PhotoItem) async -> CGImage? {
        if let image = cached(item) { return image }
        let url = item.url
        guard let image = try? await queue.run({ try ImageDecoder.thumbnail(at: url, side: Self.side) }) else { return nil }
        cache.setObject(CacheEntry(image), forKey: item.cacheKey, cost: image.bytesPerRow * image.height)
        return image
    }
}
