// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import Testing
@testable import PhotoViewCore

@Suite struct EditingTests {
    private let photo = Fixture.quarters()
    private let red = MarkupColor(red: 1, green: 0, blue: 0)

    private func render(_ change: (inout EditState) -> Void) throws -> CGImage {
        var state = EditState()
        change(&state)
        return try EditRenderer.final(photo, state: state, mask: nil)
    }

    @Test func untouchedPhotoStaysTheSame() throws {
        let result = try render { _ in }
        #expect(corners(result) == "RGBW")
        #expect(pixel(result, 10, 10) == pixel(photo, 10, 10))
    }

    @Test func turnsAndFlips() throws {
        let clockwise = try render { $0.rotate(clockwise: true) }
        #expect(corners(clockwise) == "BRWG")
        #expect(clockwise.width == 60 && clockwise.height == 80)
        #expect(corners(try render { $0.rotate(clockwise: false) }) == "GWRB")
        #expect(corners(try render { $0.flipHorizontally() }) == "GRWB")
        #expect(corners(try render { $0.flipVertically() }) == "BWRG")
        #expect(corners(try render { $0.rotate(clockwise: true); $0.flipHorizontally() }) == "RBGW")
        #expect(corners(try render { $0.flipHorizontally(); $0.rotate(clockwise: true) }) == "WGBR")
    }

    @Test func cropStaysOnTheSamePartWhenTurned() throws {
        let topLeft = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        let cropped = try render { $0.crop = topLeft }
        #expect(cropped.width == 40 && cropped.height == 30 && corners(cropped) == "RRRR")
        for turn in [{ $0.rotate(clockwise: true) }, { $0.rotate(clockwise: false) }, { $0.flipHorizontally() }, { $0.flipVertically() }] as [(inout EditState) -> Void] {
            #expect(corners(try render { $0.crop = topLeft; turn(&$0) }) == "RRRR")
        }
    }

    @Test func resetGeometryGoesBackToTheStart() {
        var state = EditState()
        let mark = Annotation(kind: .line, points: [CGPoint(x: 0.1, y: 0.2), CGPoint(x: 0.5, y: 0.9)], color: red, size: 0.01)
        state.annotations = [mark]
        state.rotate(clockwise: true)
        state.flipVertically()
        state.straighten = 4
        state.crop = CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.5)
        state.resetGeometry()
        #expect(state.quarterTurns == 0 && !state.isMirrored && state.crop == EditState.fullCrop && state.straighten == 0)
        #expect(abs(state.annotations[0].points[0].x - 0.1) < 1e-9 && abs(state.annotations[0].points[1].y - 0.9) < 1e-9)
    }

    @Test func straighteningLeavesNoEmptyCorners() throws {
        let result = try render { $0.straighten = 15 }
        #expect(result.width == 80 && result.height == 60)
        for (x, y) in [(0, 0), (79, 0), (0, 59), (79, 59)] { #expect(pixel(result, x, y)[3] == 255) }
        // Clockwise: the top edge between red and green moves to the right.
        #expect(pixel(result, 42, 5)[0] > 200 && pixel(result, 42, 5)[1] < 60)
    }

    @Test func slidersMoveInTheExpectedDirection() throws {
        let gray = Fixture.gray(0.5), dark = Fixture.gray(0.25), light = Fixture.gray(0.75)
        func level(_ image: CGImage, _ change: (inout Adjustments) -> Void) throws -> [Int] {
            var state = EditState()
            change(&state.adjustments)
            return pixel(try EditRenderer.final(image, state: state, mask: nil), 32, 32)
        }
        #expect(try level(gray) { $0.exposure = 0.3 }[0] > 140)
        #expect(try level(gray) { $0.exposure = -0.3 }[0] < 115)
        #expect(try level(gray) { $0.brightness = 0.5 }[0] > 135)
        #expect(try level(dark) { $0.shadows = 1 }[0] > 75)
        #expect(try level(light) { $0.highlights = -1 }[0] < 180)
        #expect(try level(dark) { $0.contrast = 1 }[0] < 64)
        let warm = try level(gray) { $0.warmth = 1 }
        #expect(warm[0] > warm[2] + 20)
        let cold = try level(gray) { $0.warmth = -1 }
        #expect(cold[2] > cold[0] + 20)
        // Contrast leaves the middle alone.
        #expect(abs(try level(gray) { $0.contrast = 1 }[0] - 128) < 14)
    }

    @Test func filtersRender() throws {
        let context = Fixture.context(40, 40)
        context.setFillColor(CGColor(srgbRed: 0.7, green: 0.45, blue: 0.3, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        let brown = context.makeImage()!
        for filter in PhotoFilter.allCases {
            var state = EditState()
            state.filter = filter
            let change = zip(pixel(try EditRenderer.final(brown, state: state, mask: nil), 10, 10), pixel(brown, 10, 10)).map { abs($0 - $1) }.max()!
            #expect(change > 5, "\(filter)")
        }
        let mono = pixel(try render { $0.filter = .mono }, 10, 10)
        #expect(abs(mono[0] - mono[1]) < 3 && abs(mono[1] - mono[2]) < 3)
        let none = pixel(try render { $0.filter = .mono; $0.filterIntensity = 0 }, 10, 10)
        #expect(none == pixel(photo, 10, 10))
    }

    @Test func markupLandsWhereItWasDrawn() throws {
        let black = MarkupColor(red: 0, green: 0, blue: 0)
        let box = Annotation(kind: .rectangle, points: [CGPoint(x: 0.6, y: 0.6), CGPoint(x: 0.9, y: 0.9)], color: black, size: 0.01, isFilled: true)
        let drawn = try render { $0.annotations = [box] }
        #expect(pixel(drawn, 60, 45)[0] == 0 && corners(drawn).hasPrefix("RGB"))
        // Cropping moves the photo and the markup together.
        let cropped = try render { $0.annotations = [box]; $0.crop = CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5) }
        #expect(pixel(cropped, 20, 15)[0] == 0 && pixel(cropped, 2, 2)[0] == 255)
    }

    @Test func textIsUprightAndInPlace() throws {
        let text = Annotation(kind: .text, points: [CGPoint(x: 0.1, y: 0.1)], color: MarkupColor(red: 0, green: 0, blue: 0), size: 0.3, text: "L")
        var state = EditState()
        state.annotations = [text]
        let image = try EditRenderer.final(Fixture.gray(1, width: 200, height: 200), state: state, mask: nil)
        // An upright L has its foot at the bottom: more ink in its lower part than its upper part.
        let area = text.bounds(in: CGRect(x: 0, y: 0, width: 200, height: 200))
        func ink(_ rows: Range<Int>) -> Int {
            rows.reduce(0) { sum, y in sum + (Int(area.minX)..<Int(area.maxX)).count { pixel(image, $0, y)[0] < 100 } }
        }
        let middle = Int(area.midY)
        #expect(ink(middle..<Int(area.maxY)) > ink(Int(area.minY)..<middle))
        #expect(ink(0..<Int(area.minY)) == 0)
    }

    @Test func pixelateRemovesFineDetail() throws {
        let context = Fixture.context(200, 200)
        for x in stride(from: 0, to: 200, by: 4) {
            context.setFillColor(CGColor(gray: x % 8 == 0 ? 0 : 1, alpha: 1))
            context.fill(CGRect(x: x, y: 0, width: 4, height: 200))
        }
        var state = EditState()
        state.annotations = [Annotation(kind: .pixelate, points: [.zero, CGPoint(x: 0.5, y: 1)], color: red, size: 0.01)]
        let result = try EditRenderer.final(context.makeImage()!, state: state, mask: nil)
        let hidden = (20..<80).map { pixel(result, $0, 100)[0] }, visible = (120..<180).map { pixel(result, $0, 100)[0] }
        #expect(hidden.max()! - hidden.min()! < 60)
        #expect(visible.max()! - visible.min()! == 255)
    }

    @Test func smallPreviewMatchesTheFullPhoto() throws {
        var state = EditState()
        state.adjustments.clarity = 0.5
        state.adjustments.vignette = 0.8
        state.adjustments.exposure = 0.2
        state.straighten = 5
        let small = try EditRenderer.final(Fixture.quarters(width: 200, height: 150), state: state, mask: nil)
        let large = try EditRenderer.final(Fixture.quarters(width: 1600, height: 1200), state: state, mask: nil)
        for (x, y) in [(10, 10), (60, 40), (150, 120), (190, 10)] {
            for (first, second) in zip(pixel(small, x, y), pixel(large, x * 8, y * 8)) { #expect(abs(first - second) < 12, "\(x),\(y)") }
        }
    }

    @Test func removingTheBackgroundMakesItClear() throws {
        let mask = Fixture.context(80, 60)
        mask.setFillColor(CGColor(gray: 0, alpha: 1))
        mask.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
        mask.setFillColor(CGColor(gray: 1, alpha: 1))
        mask.fill(CGRect(x: 0, y: 0, width: 40, height: 60))
        var state = EditState()
        state.background = .removed
        let result = try EditRenderer.final(photo, state: state, mask: mask.makeImage())
        #expect(pixel(result, 10, 10) == [255, 0, 0, 255] && pixel(result, 70, 10)[3] == 0)
        state.background = .white
        #expect(pixel(try EditRenderer.final(photo, state: state, mask: mask.makeImage()), 70, 10) == [255, 255, 255, 255])
    }

    @Test func automaticSettingsHelpDarkPhotosOnly() {
        func level(_ value: CGFloat) -> CGColor { CGColor(srgbRed: value, green: value, blue: value, alpha: 1) }
        let dark = Fixture.context(256, 64), full = Fixture.context(256, 64)
        for x in 0..<256 {
            dark.setFillColor(level(CGFloat(x) / 255 * 0.4))
            dark.fill(CGRect(x: x, y: 0, width: 1, height: 64))
            full.setFillColor(level(CGFloat(x) / 255))
            full.fill(CGRect(x: x, y: 0, width: 1, height: 64))
        }
        let result = Adjustments.automatic(for: Histogram(dark.makeImage()!)!)
        #expect(result.exposure > 0.1 && result.contrast > 0.1 && result.vibrance == 0)
        #expect(abs(Adjustments.automatic(for: Histogram(full.makeImage()!)!).exposure) < 0.05)
        #expect(Adjustments.automatic(for: Histogram(Fixture.gray(0.5))!).isNeutral)
    }

    @Test func historyJoinsOneDragIntoOneStep() {
        var history = EditHistory(), state = EditState()
        let start = Date()
        for step in 1...10 {
            history.record(state, kind: "exposure", at: start.addingTimeInterval(Double(step) * 0.1))
            state.adjustments.exposure = Double(step) / 10
        }
        history.record(state, at: start.addingTimeInterval(1.1))
        state.rotate(clockwise: true)
        let turned = state
        state = history.undo(from: state)!
        #expect(state.adjustments.exposure == 1 && state.quarterTurns == 0)
        state = history.undo(from: state)!
        #expect(state == EditState() && !history.canUndo)
        state = history.redo(from: state)!
        state = history.redo(from: state)!
        #expect(state == turned && !history.canRedo)
    }

    @Test func cropRespectsRatioAndEdges() {
        let size = CGSize(width: 2000, height: 1000)
        func ratio(_ crop: CGRect) -> CGFloat { crop.width * size.width / (crop.height * size.height) }
        let square = CropGeometry.fitted(EditState.fullCrop, ratio: 1, imageSize: size)
        #expect(abs(ratio(square) - 1) < 1e-9 && square.midX == 0.5)
        for edges in [CropGeometry.Edges.left, .right, .top, .bottom, [.left, .top], [.right, .bottom], [.left, .bottom], [.right, .top]] as [CropGeometry.Edges] {
            for offset in [CGSize(width: 0.4, height: 0.3), CGSize(width: -0.7, height: -0.9), CGSize(width: 5, height: -5)] {
                let result = CropGeometry.resized(square, edges: edges, by: offset, ratio: 1, imageSize: size)
                #expect(abs(ratio(result) - 1) < 1e-6)
                #expect(result.minX > -1e-9 && result.minY > -1e-9 && result.maxX < 1 + 1e-9 && result.maxY < 1 + 1e-9 && result.width > 0)
                let free = CropGeometry.resized(square, edges: edges, by: offset, ratio: nil, imageSize: size)
                #expect(EditState.fullCrop.insetBy(dx: -1e-9, dy: -1e-9).contains(free) && free.width >= CropGeometry.smallest - 1e-9)
            }
        }
        #expect(CropGeometry.moved(square, by: CGSize(width: 9, height: 9)).maxX == 1)
    }

    @Test func findsMarkupUnderTheCursor() {
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let line = Annotation(kind: .line, points: [.zero, CGPoint(x: 1, y: 1)], color: red, size: 0.005)
        #expect(line.contains(CGPoint(x: 500, y: 503), in: frame))
        #expect(!line.contains(CGPoint(x: 800, y: 200), in: frame))
    }
}
