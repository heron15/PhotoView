// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import ImageIO
import PhotoViewCore
import UniformTypeIdentifiers
import XCTest
@testable import PhotoView

/// Drives a real window with keys and mouse events.
/// Set PHOTOVIEW_SNAPSHOTS to a folder to also save a picture of the window at each step.
@MainActor
final class WindowTests: XCTestCase {
    private var folder: URL!
    private var controller: ViewerWindowController!
    private var defaultsName = ""
    private var viewer: ViewerStore { controller.viewer }
    private var window: NSWindow { controller.window! }

    override func setUp() async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        folder = FileManager.default.temporaryDirectory.appending(path: "PhotoViewTests-\(UUID().uuidString)").standardizedFileURL
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for number in 1...5 { try makePhoto("photo \(number).jpg", hue: CGFloat(number) / 6) }
        defaultsName = "PhotoViewTests-\(UUID().uuidString)"
        controller = ViewerWindowController(environment: AppEnvironment(settings: SettingsStore(defaults: UserDefaults(suiteName: defaultsName)!)), cascadingFrom: nil)
        window.setFrame(CGRect(x: 100, y: 100, width: 1180, height: 800), display: true)
        controller.open([file(2)])
        try await wait("folder is read") { self.viewer.sequence.items.count == 5 && self.isShowing(2) }
    }

    override func tearDown() async throws {
        controller.viewer.stopEditing()
        window.close()
        controller = nil
        UserDefaults.standard.removePersistentDomain(forName: defaultsName)
        // macOS leaves the empty file behind.
        try? FileManager.default.removeItem(at: URL.libraryDirectory.appending(path: "Preferences/\(defaultsName).plist"))
        try FileManager.default.removeItem(at: folder)
    }

    // MARK: Browsing

    func testKeysBrowseTheFolder() async throws {
        XCTAssertEqual(viewer.sequence.index, 1)
        press(.rightArrow)
        try await wait("photo 3") { self.isShowing(3) }
        press(.leftArrow)
        press(.leftArrow)
        try await wait("photo 1") { self.isShowing(1) }
        press(.leftArrow)
        try await wait("wraps to the last photo") { self.isShowing(5) }
        press(.home)
        try await wait("first photo") { self.isShowing(1) }
        press(.end)
        try await wait("last photo") { self.isShowing(5) }
        try await snapshot("viewer")
    }

    func testHoldingAKeyEndsOnTheRightPhoto() async throws {
        for _ in 0..<52 { press(.rightArrow) }
        try await wait("photo 4") { self.isShowing(4) }
        XCTAssertEqual(viewer.shown?.pixelSize, CGSize(width: 1800, height: 1200))
    }

    func testZoomAndRotationKeys() async throws {
        type("1")
        try await wait("actual size") { self.viewer.canvas.percent == 1 && !self.viewer.canvas.isFitted }
        type("+")
        try await wait("zoomed in") { self.viewer.canvas.percent == 1.25 }
        type("0")
        try await wait("fits") { self.viewer.canvas.isFitted }
        type("r")
        try await wait("turned") { self.viewer.currentTurns == 1 }
        let shape = canvas.viewport.imageSize
        XCTAssertEqual(shape, CGSize(width: 1200, height: 1800))
        XCTAssertTrue(viewer.canSaveRotation)
        try await snapshot("rotated")
        viewer.saveRotation()
        try await wait("saved") { self.viewer.currentTurns == 0 && self.viewer.shown?.pixelSize == shape }
        XCTAssertEqual(try ImageDecoder.header(of: file(2)).pixelSize, shape)
    }

    func testZoomKeepsWorkingAfterDoubleClickAndDrag() async throws {
        let middle = CGPoint(x: canvas.bounds.midX, y: canvas.bounds.midY)
        mouse(.leftMouseDown, at: middle, in: canvas, clicks: 2)
        try await wait("zoomed") { !self.viewer.canvas.isFitted }
        let before = canvas.viewport.frame
        canvas.mouseDragged(with: dragEvent(dx: -40, dy: -30))
        XCTAssertNotEqual(canvas.viewport.frame.origin, before.origin)
        mouse(.leftMouseDown, at: middle, in: canvas, clicks: 2)
        try await wait("fits again") { self.viewer.canvas.isFitted }
    }

    // MARK: Files

    func testTrashAndUndo() async throws {
        press(.delete)
        try await wait("next photo") { self.isShowing(3) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file(2).path))
        XCTAssertEqual(viewer.sequence.items.count, 4)
        try await snapshot("trash")
        controller.undoChange(nil)
        try await wait("photo is back") { self.isShowing(2) && self.viewer.sequence.items.count == 5 }
        XCTAssertTrue(FileManager.default.fileExists(atPath: file(2).path))
    }

    func testRenameFavoriteAndNewFiles() async throws {
        type("s")
        try await wait("favorite") { self.viewer.current?.isFavorite == true }
        viewer.rename(viewer.current!, to: "zebra")
        try await wait("renamed") { self.viewer.current?.name == "zebra.jpg" && self.viewer.sequence.index == 4 }
        XCTAssertEqual(viewer.current?.isFavorite, true)
        try makePhoto("another.jpg", hue: 0.9)
        try await wait("new file appears") { self.viewer.sequence.items.count == 6 }
        XCTAssertEqual(viewer.current?.name, "zebra.jpg")
    }

    func testDamagedPhotoShowsAMessageAndBrowsingGoesOn() async throws {
        try Data("broken".utf8).write(to: folder.appending(path: "photo 3.jpg"))
        try await Task.sleep(for: .milliseconds(100))
        viewer.open([file(2)])
        try await wait("folder is read") { self.viewer.sequence.items.count == 5 }
        press(.rightArrow)
        try await wait("message") { self.viewer.problem != nil && self.viewer.shown == nil }
        press(.rightArrow)
        try await wait("photo 4") { self.isShowing(4) && self.viewer.problem == nil }
    }

    func testAnimationPlaysAndPauses() async throws {
        let url = folder.appending(path: "moving.gif")
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, 3, nil)!
        for level in [0.2, 0.5, 0.8] {
            let context = CGContext(data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.setFillColor(CGColor(gray: level, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 60, height: 40))
            CGImageDestinationAddImage(destination, context.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]] as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        viewer.open([url])
        var frames: Set<ObjectIdentifier> = []
        var kept: [CGImage] = []
        try await wait("frames change") {
            if let image = self.viewer.shown?.image, self.viewer.shown?.isAnimated == true, frames.insert(ObjectIdentifier(image)).inserted { kept.append(image) }
            return kept.count >= 4
        }
        viewer.toggleAnimation()
        let paused = viewer.shown?.image
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(viewer.shown?.image === paused)
    }

    // MARK: Gallery

    func testGallery() async throws {
        type("g")
        try await wait("gallery") { self.viewer.mode == .gallery && self.viewer.galleryColumns > 1 }
        XCTAssertEqual(viewer.selection, [file(2)])
        press(.rightArrow)
        XCTAssertEqual(viewer.selection, [file(3)])
        controller.selectAll(nil)
        XCTAssertEqual(viewer.targets.count, 5)
        try await snapshot("gallery")
        viewer.selection = [file(1), file(4)]
        viewer.toggleFavorite()
        viewer.setFilter(.init(favoritesOnly: true))
        XCTAssertEqual(viewer.sequence.items.map(\.name), ["photo 1.jpg", "photo 4.jpg"])
        viewer.setFilter(.init())
        viewer.selection = [file(4)]
        press(.carriageReturn)
        try await wait("photo 4") { self.viewer.mode == .photo && self.isShowing(4) }
    }

    // MARK: Slide show

    func testSlideshow() async throws {
        viewer.settings.slideSeconds = 0.2
        viewer.settings.slideshowRepeats = false
        viewer.startSlideshow()
        type(" ")
        XCTAssertTrue(viewer.isSlideshowPaused)
        type(" ")
        try await wait("runs to the end and stops") { !self.viewer.isSlideshowActive }
        XCTAssertEqual(viewer.current?.name, "photo 5.jpg")
    }

    // MARK: Editing

    func testEditCropMarkupAndSave() async throws {
        let editor = try await startEditing()
        editor.enhance()
        editor.change(kind: "a") { $0.adjustments.warmth = 0.4 }
        try await snapshot("editor-adjust")
        editor.tab = .filters
        try await wait("filter pictures") { editor.filterPreviews.count == PhotoFilter.allCases.count }
        editor.change { $0.filter = .chrome }
        try await snapshot("editor-filters")

        editor.tab = .crop
        editor.setRatio(.square)
        try await wait("crop frame") { self.canvas.overlay is CropOverlayView && self.canvas.viewport.imageSize == CGSize(width: 1800, height: 1200) }
        let photo = canvas.viewport.frame
        // Drag the bottom right corner of the square inwards.
        let corner = CGPoint(x: photo.minX + photo.width * (0.5 + 1.0 / 3), y: photo.maxY)
        try drag(from: corner, to: CGPoint(x: corner.x - 80, y: corner.y - 80), in: XCTUnwrap(canvas.overlay))
        XCTAssertLessThan(editor.outputSize.width, 1200)
        XCTAssertEqual(editor.outputSize.width, editor.outputSize.height, accuracy: 1)
        try await snapshot("editor-crop")

        editor.tab = .markup
        try await wait("markup layer") { self.canvas.overlay is MarkupOverlayView && self.canvas.viewport.imageSize == editor.outputSize }
        let overlay = try XCTUnwrap(canvas.overlay), area = canvas.viewport.frame
        editor.tool = .draw(.arrow)
        try drag(from: CGPoint(x: area.minX + 60, y: area.minY + 60), to: CGPoint(x: area.midX, y: area.midY), in: overlay)
        editor.tool = .draw(.pixelate)
        try drag(from: CGPoint(x: area.midX, y: area.midY + 40), to: CGPoint(x: area.maxX - 40, y: area.maxY - 40), in: overlay)
        editor.tool = .draw(.text)
        mouse(.leftMouseDown, at: CGPoint(x: area.minX + 80, y: area.maxY - 120), in: overlay)
        XCTAssertEqual(editor.state.annotations.map(\.kind), [.arrow, .pixelate, .text])
        XCTAssertEqual(editor.selected?.kind, .text)
        editor.updateSelected(kind: "text") { $0.text = "Hello" }
        try await snapshot("editor-markup")

        // Moving the text is one undo step.
        let start = editor.state.annotations[2].points[0]
        try drag(from: CGPoint(x: area.minX + 90, y: area.maxY - 105), to: CGPoint(x: area.minX + 150, y: area.maxY - 165), in: overlay)
        XCTAssertNotEqual(editor.state.annotations[2].points[0], start)
        controller.undoChange(nil)
        XCTAssertEqual(editor.state.annotations[2].points[0], start)

        let size = editor.outputSize
        controller.savePhoto(nil)
        try await wait("saved") { !self.viewer.isEditing && self.viewer.shown?.pixelSize == size }
        XCTAssertEqual(try ImageDecoder.header(of: file(2)).pixelSize, size)
        try await snapshot("saved")
        // Without this, every run would leave the edited photo in the user's Trash.
        try FileManager.default.removeItem(at: file(2))
        viewer.undoFileChange()
        try await wait("original is back") { self.viewer.shown?.pixelSize == CGSize(width: 1800, height: 1200) }
    }

    func testLeavingTheEditorWithoutChangesKeepsTheFile() async throws {
        let before = try Data(contentsOf: file(2))
        let editor = try await startEditing()
        editor.change { $0.rotate(clockwise: true) }
        editor.undo()
        XCTAssertFalse(editor.hasUnsavedWork)
        type("\u{1B}")
        XCTAssertFalse(viewer.isEditing)
        XCTAssertEqual(try Data(contentsOf: file(2)), before)
    }

    func testClosedWindowIsFreed() async throws {
        weak var closed: ViewerStore?
        try await {
            let other = ViewerWindowController(environment: AppEnvironment(settings: viewer.settings), cascadingFrom: nil)
            other.open([file(1)])
            closed = other.viewer
            try await wait("shown") { other.viewer.shown != nil }
            other.window?.close()
            other.window?.contentViewController = nil
        }()
        try await wait("freed") { closed == nil }
    }

    // MARK: Helpers

    private func startEditing() async throws -> EditorStore {
        type("e")
        let editor = try XCTUnwrap(viewer.editor)
        try await wait("editor is ready") { editor.preview != nil && self.findCanvas() != nil }
        return editor
    }

    private func file(_ number: Int) -> URL { folder.appending(path: "photo \(number).jpg") }

    private func isShowing(_ number: Int) -> Bool {
        viewer.shown?.url == file(number) && viewer.shown?.isPlaceholder == false && viewer.current?.url == file(number)
    }

    private var canvas: PhotoCanvasView { findCanvas()! }

    private func findCanvas() -> PhotoCanvasView? {
        func search(_ view: NSView) -> PhotoCanvasView? { view as? PhotoCanvasView ?? view.subviews.lazy.compactMap(search).first }
        return window.contentView.flatMap(search)
    }

    private func wait(_ what: String, line: UInt = #line, until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(8)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Waited too long: \(what)", line: line)
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        window.layoutIfNeeded()
    }

    private func press(_ key: NSEvent.SpecialKey) { type(String(key.unicodeScalar)) }

    private func type(_ text: String) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: 0
        )!
        window.sendEvent(event)
    }

    private func event(_ type: NSEvent.EventType, at point: CGPoint, in view: NSView, clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
        )!
    }

    /// Goes to whichever view is under the point, so covered views are found out.
    private func mouse(_ type: NSEvent.EventType, at point: CGPoint, in view: NSView, clicks: Int = 1) {
        let event = event(type, at: point, in: view, clicks: clicks)
        XCTAssertTrue(window.contentView?.hitTest(window.contentView!.superview!.convert(event.locationInWindow, from: nil)) === view, "Another view is in the way")
        view.mouseDown(with: event)
        view.mouseUp(with: event)
    }

    private func drag(from start: CGPoint, to end: CGPoint, in view: NSView) throws {
        let hit = window.contentView?.hitTest(window.contentView!.superview!.convert(view.convert(start, to: nil), from: nil))
        XCTAssertTrue(hit === view, "Another view is in the way")
        view.mouseDown(with: event(.leftMouseDown, at: start, in: view))
        for step in 1...5 {
            let part = CGFloat(step) / 5
            view.mouseDragged(with: event(.leftMouseDragged, at: CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part), in: view))
        }
        view.mouseUp(with: event(.leftMouseUp, at: end, in: view))
    }

    private func dragEvent(dx: Int64, dy: Int64) -> NSEvent {
        let event = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: .zero, mouseButton: .left)!
        event.setIntegerValueField(.mouseEventDeltaX, value: dx)
        event.setIntegerValueField(.mouseEventDeltaY, value: dy)
        return NSEvent(cgEvent: event)!
    }

    private func makePhoto(_ name: String, hue: CGFloat) throws {
        let context = CGContext(data: nil, width: 1800, height: 1200, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let colors = [NSColor(hue: hue, saturation: 0.6, brightness: 0.9, alpha: 1).cgColor, NSColor(hue: hue + 0.15, saturation: 0.7, brightness: 0.35, alpha: 1).cgColor]
        context.drawLinearGradient(CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!, start: CGPoint(x: 0, y: 1200), end: CGPoint(x: 1800, y: 0), options: [])
        context.setFillColor(.white)
        context.fillEllipse(in: CGRect(x: 300, y: 700, width: 300, height: 300))
        let destination = CGImageDestinationCreateWithURL(folder.appending(path: name) as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    private func snapshot(_ name: String) async throws {
        guard let output = ProcessInfo.processInfo.environment["PHOTOVIEW_SNAPSHOTS"] else { return }
        try await Task.sleep(for: .milliseconds(700))
        let capture = Process()
        capture.executableURL = URL(filePath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), "\(output)/\(name).png"]
        try capture.run()
        capture.waitUntilExit()
    }
}
