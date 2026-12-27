// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import PhotoViewCore

@Suite struct SequenceTests {
    private func item(_ name: String, day: Double = 0, size: Int64 = 0, favorite: Bool = false) -> PhotoItem {
        PhotoItem(url: URL(filePath: "/photos/\(name)"), modified: Date(timeIntervalSince1970: day * 86400), byteCount: size, isFavorite: favorite)
    }

    private func names(_ sequence: PhotoSequence) -> [String] { sequence.items.map(\.name) }

    @Test func sortsNumbersInNamesLikeFinder() {
        var sequence = PhotoSequence()
        sequence.replace(with: [item("img10.jpg"), item("img2.jpg"), item("IMG1.jpg")])
        #expect(names(sequence) == ["IMG1.jpg", "img2.jpg", "img10.jpg"])
    }

    @Test func sortsByDateAndSizeAndKeepsTheShownPhoto() {
        var sequence = PhotoSequence()
        sequence.replace(with: [item("a", day: 1, size: 5), item("b", day: 3, size: 1), item("c", day: 2, size: 9)], selecting: item("b").url)
        sequence.setSort(PhotoSort(key: .modified, isAscending: false))
        #expect(names(sequence) == ["b", "c", "a"])
        #expect(sequence.current?.name == "b")
        sequence.setSort(PhotoSort(key: .size))
        #expect(names(sequence) == ["b", "a", "c"])
    }

    @Test func movesAndWrapsAround() {
        var sequence = PhotoSequence()
        sequence.replace(with: [item("a"), item("b"), item("c")])
        let moved = sequence.move(by: -1, wraps: false)
        #expect(!moved)
        sequence.move(by: -1, wraps: true)
        #expect(sequence.current?.name == "c")
        sequence.move(by: 1, wraps: true)
        #expect(sequence.current?.name == "a")
    }

    @Test func removingTheShownPhotoGoesToTheNextOne() {
        var sequence = PhotoSequence()
        sequence.replace(with: [item("a"), item("b"), item("c")], selecting: item("b").url)
        sequence.remove([item("b").url])
        #expect(sequence.current?.name == "c")
        sequence.remove([item("c").url])
        #expect(sequence.current?.name == "a")
        sequence.remove([item("a").url])
        #expect(sequence.current == nil)
        let moved = sequence.move(by: 1, wraps: true)
        #expect(!moved)
    }

    @Test func removingSeveralSkipsAllOfThem() {
        var sequence = PhotoSequence()
        sequence.replace(with: ["a", "b", "c", "d"].map { item($0) }, selecting: item("b").url)
        sequence.remove([item("b").url, item("c").url])
        #expect(sequence.current?.name == "d")
    }

    @Test func filters() {
        var sequence = PhotoSequence()
        sequence.replace(with: [item("beach.jpg"), item("city.jpg", favorite: true), item("beach2.jpg", favorite: true)])
        sequence.setFilter(.init(text: "BEACH"))
        #expect(names(sequence) == ["beach.jpg", "beach2.jpg"])
        sequence.setFilter(.init(text: "beach", favoritesOnly: true))
        #expect(names(sequence) == ["beach2.jpg"])
        sequence.setFilter(.init())
        #expect(sequence.items.count == 3)
        #expect(sequence.current?.name == "beach2.jpg")
    }

    @Test func followsARename() {
        var sequence = PhotoSequence()
        sequence.replace(with: [item("a"), item("b"), item("c")])
        sequence.update(item("a").url, to: item("z"))
        #expect(names(sequence) == ["b", "c", "z"])
        #expect(sequence.current?.name == "z")
    }

    @Test func shuffledShowVisitsEveryPhotoOnce() {
        let photos = (0..<20).map { URL(filePath: "/\($0)") }
        var order = SlideshowOrder(isShuffled: true, repeats: false)
        order.start(photos, at: photos[4])
        var seen = [photos[4]]
        while let next = order.next(in: photos, after: seen.last) { seen.append(next) }
        #expect(Set(seen).count == 20 && seen.count == 20)
    }

    @Test func repeatingShowSkipsDeletedPhotosAndStartsOver() {
        let photos = ["a", "b", "c"].map { URL(filePath: "/\($0)") }
        var order = SlideshowOrder(isShuffled: false, repeats: true)
        order.start(photos, at: photos[0])
        let left = [photos[0], photos[2]]
        let shown = [order.next(in: left, after: photos[0]), order.next(in: left, after: photos[2]), order.next(in: [photos[0]], after: photos[0])]
        #expect(shown == [photos[2], photos[0], nil])
    }
}

@Suite struct FileTests {
    @Test func readsOnlyPhotosFromAFolder() throws {
        let folder = try TemporaryFolder()
        try folder.photo("one.png")
        try folder.photo("two.JPG", type: .jpeg)
        try Data("text".utf8).write(to: folder.file("notes.txt"))
        try Data("%PDF".utf8).write(to: folder.file("paper.pdf"))
        try folder.photo(".hidden.png")
        try FileManager.default.createDirectory(at: folder.file("folder.png"), withIntermediateDirectories: true)
        #expect(Set(try FolderReader.photos(in: folder.url).map(\.name)) == ["one.png", "two.JPG"])
    }

    @Test func recognisesCommonFormats() {
        for name in ["a.jpg", "a.jpeg", "a.png", "a.heic", "a.gif", "a.webp", "a.tif", "a.bmp", "a.svg", "a.avif", "a.cr2", "a.nef", "a.arw", "a.dng"] {
            #expect(PhotoFormats.isPhoto(URL(filePath: "/\(name)")), "\(name)")
        }
        for name in ["a.pdf", "a.mp4", "a.txt", "a"] { #expect(!PhotoFormats.isPhoto(URL(filePath: "/\(name)")), "\(name)") }
    }

    @Test func renamesWithoutOverwriting() throws {
        let folder = try TemporaryFolder()
        let first = try folder.photo("one.png")
        try folder.photo("two.png")
        #expect(throws: PhotoError.nameTaken("two.png")) { try FileActions.rename(first, to: "two") }
        #expect(throws: PhotoError.invalidName) { try FileActions.rename(first, to: "a/b") }
        #expect(throws: PhotoError.invalidName) { try FileActions.rename(first, to: "  ") }
        #expect(try FileActions.rename(first, to: "One").lastPathComponent == "One.png")
        let dotted = try FileActions.rename(folder.file("One.png"), to: "trip 1.2")
        #expect(dotted.lastPathComponent == "trip 1.2.png")
        #expect(FileManager.default.fileExists(atPath: dotted.path))
    }

    @Test func copiesUnderAFreeName() throws {
        let folder = try TemporaryFolder()
        let photo = try folder.photo("one.png")
        #expect(try FileActions.copy(photo, to: folder.url).lastPathComponent == "one 2.png")
        #expect(try FileActions.copy(photo, to: folder.url).lastPathComponent == "one 3.png")
        #expect(try FileActions.move(photo, to: folder.url) == photo)
    }

    @Test func restoringPutsTheOriginalBackAndKeepsTheNewerFile() throws {
        let folder = try TemporaryFolder()
        let photo = try folder.photo("PhotoView test \(UUID().uuidString).png")
        let trashed = try FileActions.trash(photo)
        #expect(!FileManager.default.fileExists(atPath: photo.path))
        try folder.photo(photo.lastPathComponent, width: 20, height: 20)
        let newer = try #require(try FileActions.restore(trashed, to: photo))
        defer { try? FileManager.default.removeItem(at: newer) }
        #expect(try ImageDecoder.header(of: photo).pixelSize.width == 80)
        #expect(try ImageDecoder.header(of: newer).pixelSize.width == 20)
    }

    @Test func favoriteKeepsOtherTags() throws {
        let folder = try TemporaryFolder()
        let photo = try folder.photo("one.png")
        try (photo as NSURL).setResourceValue(["Work"], forKey: .tagNamesKey)
        try FavoriteTag.set(true, on: photo)
        #expect(PhotoItem(reading: photo)?.isFavorite == true)
        try FavoriteTag.set(false, on: photo)
        #expect(PhotoItem(reading: photo)?.isFavorite == false)
        var fresh = photo
        fresh.removeAllCachedResourceValues()
        #expect(try fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames == ["Work"])
    }

    @Test(.timeLimit(.minutes(1))) func watcherReportsNewFiles() async throws {
        let folder = try TemporaryFolder()
        let (changes, sender) = AsyncStream.makeStream(of: Void.self)
        let watcher = FolderWatcher(folder: folder.url) { sender.yield() }
        try folder.photo("new.png")
        var iterator = changes.makeAsyncIterator()
        #expect(await iterator.next() != nil)
        _ = watcher
    }
}
