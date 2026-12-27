// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PhotoViewCore

@Suite struct DecodingTests {
    @Test func appliesTheCameraRotation() throws {
        let folder = try TemporaryFolder()
        let photo = try folder.photo("turned.jpg", type: .jpeg, properties: [kCGImagePropertyOrientation: 6])
        #expect(try ImageDecoder.header(of: photo).pixelSize == CGSize(width: 60, height: 80))
        #expect(corners(try ImageDecoder.image(at: photo)) == "BRWG")
        #expect(corners(try ImageDecoder.thumbnail(at: photo, side: 40)) == "BRWG")
    }

    @Test func shrinksButNeverEnlarges() throws {
        let folder = try TemporaryFolder()
        let photo = try folder.photo("large.png", width: 800, height: 600)
        #expect(try ImageDecoder.image(at: photo, maxSide: 200).width == 200)
        #expect(try ImageDecoder.image(at: photo, maxSide: 5000).width == 800)
        #expect(try ImageDecoder.fullImage(at: photo).width == 800)
    }

    @Test func reportsDamagedAndMissingFiles() throws {
        let folder = try TemporaryFolder()
        try Data("not a photo".utf8).write(to: folder.file("bad.jpg"))
        #expect(throws: PhotoError.unreadable("bad.jpg")) { try ImageDecoder.image(at: folder.file("bad.jpg")) }
        #expect(throws: PhotoError.unreadable("bad.jpg")) { try ImageDecoder.header(of: folder.file("bad.jpg")) }
        #expect(throws: PhotoError.unreadable("gone.jpg")) { try ImageDecoder.image(at: folder.file("gone.jpg")) }
    }

    @Test func drawsVectors() throws {
        let folder = try TemporaryFolder()
        let svg = "<svg xmlns='http://www.w3.org/2000/svg' width='40' height='20'><rect width='20' height='10' fill='red'/><rect x='20' width='20' height='10' fill='lime'/><rect y='10' width='20' height='10' fill='blue'/><rect x='20' y='10' width='20' height='10' fill='white'/></svg>"
        try Data(svg.utf8).write(to: folder.file("a.svg"))
        let image = try ImageDecoder.image(at: folder.file("a.svg"))
        #expect(image.width == 2048 && image.height == 1024 && corners(image) == "RGBW")
    }

    @Test func recognisesAnimations() throws {
        let folder = try TemporaryFolder()
        for (name, type, moves) in [("a.gif", UTType.gif, true), ("a.tiff", .tiff, false)] {
            let destination = CGImageDestinationCreateWithURL(folder.file(name) as CFURL, type.identifier as CFString, 3, nil)!
            for level in [0.1, 0.5, 0.9] { CGImageDestinationAddImage(destination, Fixture.gray(level), nil) }
            #expect(CGImageDestinationFinalize(destination))
            let header = try ImageDecoder.header(of: folder.file(name))
            #expect(header.frameCount == 3 && header.isAnimated == moves)
            // Saving over it would lose the other frames.
            #expect(!PhotoSaver.canReplace(folder.file(name), state: EditState()))
        }
    }

    @Test func skipsWorkThatWasCancelled() async throws {
        let queue = BackgroundQueue(name: "test", width: 1)
        let gate = DispatchSemaphore(value: 0)
        let first = Task { try await queue.run { gate.wait() } }
        try await Task.sleep(for: .milliseconds(50))
        let second = Task { try await queue.run { Issue.record("Cancelled work ran") } }
        try await Task.sleep(for: .milliseconds(50))
        second.cancel()
        gate.signal()
        try await first.value
        await #expect(throws: CancellationError.self) { try await second.value }
    }
}

@Suite struct MetadataTests {
    static var details: [CFString: Any] { [
        kCGImagePropertyExifDictionary: [
            kCGImagePropertyExifFNumber: 2.8, kCGImagePropertyExifExposureTime: 0.004, kCGImagePropertyExifISOSpeedRatings: [200],
            kCGImagePropertyExifDateTimeOriginal: "2025:03:04 05:06:07",
        ],
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "Canon", kCGImagePropertyTIFFModel: "Canon EOS R6"],
        kCGImagePropertyGPSDictionary: [
            kCGImagePropertyGPSLatitude: 23.8, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 90.4, kCGImagePropertyGPSLongitudeRef: "W",
        ],
    ] }

    @Test func readsCameraDetails() throws {
        let folder = try TemporaryFolder()
        let info = PhotoMetadata.read(try folder.photo("a.jpg", type: .jpeg, properties: Self.details))
        #expect(info.camera == "Canon EOS R6" && info.aperture == 2.8 && info.iso == 200 && info.shutterText == "1/250 s")
        #expect(abs(info.latitude! - 23.8) < 0.001 && abs(info.longitude! + 90.4) < 0.001)
        #expect(info.pixelWidth == 80 && info.taken != nil)
    }

    @Test func namesCameras() {
        #expect(PhotoMetadata.cameraName(maker: "Apple", model: "iPhone 17") == "Apple iPhone 17")
        #expect(PhotoMetadata.cameraName(maker: "NIKON CORPORATION", model: "NIKON Z 6") == "NIKON Z 6")
        #expect(PhotoMetadata.cameraName(maker: nil, model: nil) == nil)
    }
}

@Suite struct RecognitionTests {
    @Test func readsText() throws {
        var state = EditState()
        let black = MarkupColor(red: 0, green: 0, blue: 0)
        state.annotations = [Annotation(kind: .text, points: [CGPoint(x: 0.1, y: 0.3)], color: black, size: 0.08, text: "Invoice 2026")]
        let image = try EditRenderer.final(Fixture.gray(1, width: 1000, height: 400), state: state, mask: nil)
        #expect(try TextReader.text(in: image).contains("Invoice 2026"))
        #expect(throws: PhotoError.noText) { try TextReader.text(in: Fixture.gray(1, width: 200, height: 200)) }
    }
}

@Suite struct SavingTests {
    @Test func everyRotationMarkTurnsClockwise() throws {
        let folder = try TemporaryFolder()
        for orientation in 1...8 {
            let photo = try folder.photo("\(orientation).jpg", type: .jpeg, properties: [kCGImagePropertyOrientation: orientation])
            let before = corners(try ImageDecoder.image(at: photo))
            try PhotoSaver.rotate(photo, quarterTurns: 1)
            let c = Array(before)
            #expect(corners(try ImageDecoder.image(at: photo)) == String([c[2], c[0], c[3], c[1]]), "orientation \(orientation)")
        }
    }

    @Test(arguments: [("a.jpg", UTType.jpeg), ("a.heic", .heic), ("a.tiff", .tiff)]) func rotatesWithoutTouchingDetails(name: String, type: UTType) throws {
        let folder = try TemporaryFolder()
        let photo = try folder.photo(name, type: type, properties: MetadataTests.details)
        #expect(PhotoSaver.canRotateInPlace(photo))
        try PhotoSaver.rotate(photo, quarterTurns: -1)
        #expect(corners(try ImageDecoder.image(at: photo)) == "GWRB")
        #expect(PhotoMetadata.read(photo).camera == "Canon EOS R6")
        try PhotoSaver.rotate(photo, quarterTurns: 1)
        #expect(corners(try ImageDecoder.image(at: photo)) == "RGBW")
    }

    @Test func replacingKeepsDetailsAndTheOriginal() throws {
        let folder = try TemporaryFolder()
        var properties = MetadataTests.details
        properties[kCGImagePropertyOrientation] = 6
        let photo = try folder.photo("PhotoView test \(UUID().uuidString).jpg", type: .jpeg, properties: properties)
        try FavoriteTag.set(true, on: photo)
        let created = try photo.resourceValues(forKeys: [.creationDateKey]).creationDate!
        var state = EditState()
        state.crop = CGRect(x: 0, y: 0, width: 1, height: 0.5)
        #expect(PhotoSaver.canReplace(photo, state: state))
        let original = try PhotoSaver.replace(photo, state: state, mask: nil)
        defer { try? FileManager.default.removeItem(at: original) }

        let saved = try ImageDecoder.image(at: photo)
        #expect(saved.width == 60 && saved.height == 40 && corners(saved) == "BRBR")
        #expect(PhotoMetadata.read(photo).latitude != nil)
        #expect(PhotoItem(reading: photo)?.isFavorite == true)
        #expect(abs(PhotoItem(reading: photo)!.created.timeIntervalSince(created)) < 1)
        #expect(corners(try ImageDecoder.image(at: original)) == "BRWG")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).count == 1)
    }

    @Test func croppedAwayPartsAreNotLeftInTheFile() throws {
        let folder = try TemporaryFolder()
        let photo = try folder.photo("a.jpg", width: 800, height: 600, type: .jpeg, properties: [kCGImageDestinationEmbedThumbnail: true])
        var state = EditState()
        state.crop = CGRect(x: 0, y: 0, width: 0.4, height: 0.4)
        let copy = folder.file("b.jpg")
        try PhotoSaver.saveCopy(of: photo, state: state, mask: nil, to: copy, type: .jpeg)
        // Every JPEG picture, and so every stored thumbnail, starts with these bytes.
        func pictures(_ url: URL) throws -> Int {
            let bytes = [UInt8](try Data(contentsOf: url))
            return bytes.indices.dropLast(2).count { bytes[$0] == 0xFF && bytes[$0 + 1] == 0xD8 && bytes[$0 + 2] == 0xFF }
        }
        #expect(try pictures(photo) == 2)
        #expect(try pictures(copy) == 1)
        #expect(corners(try ImageDecoder.image(at: photo)) == "RGBW")
    }

    @Test func exportRemovesTheLocationButKeepsTheCamera() throws {
        let folder = try TemporaryFolder()
        let photo = try folder.photo("a.jpg", width: 400, height: 300, type: .jpeg, properties: MetadataTests.details)
        var options = ExportOptions()
        options.maxSide = 100
        let first = try PhotoExporter.export(photo, options: options, to: folder.url)
        #expect(first.lastPathComponent == "a 2.jpg")
        let info = PhotoMetadata.read(first)
        #expect(info.latitude == nil && info.camera == "Canon EOS R6" && info.pixelWidth == 100)
        options.metadata = .none
        #expect(PhotoMetadata.read(try PhotoExporter.export(photo, options: options, to: folder.url)).camera == nil)
        for format in ExportOptions.Format.allCases {
            options.format = format
            #expect(corners(try ImageDecoder.image(at: try PhotoExporter.export(photo, options: options, to: folder.url))) == "RGBW")
        }
    }

    @Test func transparentPhotosBecomeWhiteInJPEG() throws {
        let folder = try TemporaryFolder()
        let clear = Fixture.context(40, 40).makeImage()!
        try ImageWriter.write(clear, to: folder.file("a.jpg"), type: .jpeg)
        #expect(pixel(try ImageDecoder.image(at: folder.file("a.jpg")), 20, 20)[0] > 250)
        var state = EditState()
        state.background = .removed
        #expect(PhotoSaver.copyType(for: folder.file("a.jpg"), state: state) == .png)
        #expect(!PhotoSaver.canReplace(folder.file("a.jpg"), state: state))
        #expect(PhotoSaver.copyType(for: URL(filePath: "/a.webp"), state: EditState()) == .jpeg)
        #expect(PhotoSaver.copyType(for: URL(filePath: "/a.nef"), state: EditState()) == .jpeg)
    }
}
