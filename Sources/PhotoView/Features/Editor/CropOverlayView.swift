// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import PhotoViewCore

/// Crop frame with handles. Dragging inside moves it; dragging an edge or corner resizes it.
final class CropOverlayView: NSView {
    private let editor: EditorStore
    private weak var canvas: PhotoCanvasView?
    private var drag: (edges: CropGeometry.Edges, start: CGPoint, crop: CGRect, kind: String)?
    private let reach: CGFloat = 14

    init(editor: EditorStore, canvas: PhotoCanvasView) {
        self.editor = editor
        self.canvas = canvas
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Crop area")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }

    private var photo: CGRect { canvas?.viewport.frame ?? .zero }

    private var cropFrame: CGRect {
        let photo = photo, crop = editor.state.crop
        return CGRect(x: photo.minX + crop.minX * photo.width, y: photo.minY + crop.minY * photo.height, width: crop.width * photo.width, height: crop.height * photo.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard editor.isReady, let context = NSGraphicsContext.current?.cgContext else { return }
        let area = cropFrame
        context.setFillColor(NSColor.black.withAlphaComponent(0.55).cgColor)
        context.addRect(photo.insetBy(dx: -1, dy: -1))
        context.addRect(area)
        context.fillPath(using: .evenOdd)

        context.setStrokeColor(NSColor.white.withAlphaComponent(0.45).cgColor)
        context.setLineWidth(0.5)
        for part in [1.0, 2.0] {
            let x = area.minX + area.width * part / 3, y = area.minY + area.height * part / 3
            context.strokeLineSegments(between: [CGPoint(x: x, y: area.minY), CGPoint(x: x, y: area.maxY), CGPoint(x: area.minX, y: y), CGPoint(x: area.maxX, y: y)])
        }
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(1.5)
        context.stroke(area)

        // Thick corners show where to grab.
        let arm = min(20, area.width / 3, area.height / 3)
        context.setLineWidth(4)
        for (x, dx) in [(area.minX, arm), (area.maxX, -arm)] {
            for (y, dy) in [(area.minY, arm), (area.maxY, -arm)] {
                context.addLines(between: [CGPoint(x: x + dx, y: y), CGPoint(x: x, y: y), CGPoint(x: x, y: y + dy)])
            }
        }
        context.strokePath()
    }

    private func edges(at point: CGPoint) -> CropGeometry.Edges? {
        let area = cropFrame
        guard area.insetBy(dx: -reach, dy: -reach).contains(point) else { return nil }
        var edges: CropGeometry.Edges = []
        if abs(point.x - area.minX) < reach { edges.insert(.left) } else if abs(point.x - area.maxX) < reach { edges.insert(.right) }
        if abs(point.y - area.minY) < reach { edges.insert(.top) } else if abs(point.y - area.maxY) < reach { edges.insert(.bottom) }
        return edges
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let edges = edges(at: point) else { return }
        // A new kind for each drag, so every drag can be undone on its own.
        drag = (edges, point, editor.state.crop, "crop \(event.timestamp)")
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag, photo.width > 0 else { return }
        let point = convert(event.locationInWindow, from: nil)
        let offset = CGSize(width: (point.x - drag.start.x) / photo.width, height: (point.y - drag.start.y) / photo.height)
        let size = editor.state.turnedSize(of: editor.pixelSize)
        let crop = drag.edges.isEmpty
            ? CropGeometry.moved(drag.crop, by: offset)
            : CropGeometry.resized(drag.crop, edges: drag.edges, by: offset, ratio: editor.ratioValue, imageSize: size)
        editor.change(kind: drag.kind) { $0.crop = crop }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) { drag = nil }

    override func resetCursorRects() {
        let area = cropFrame
        addCursorRect(area, cursor: .openHand)
        let vertical = CGSize(width: reach * 2, height: area.height), horizontal = CGSize(width: area.width, height: reach * 2)
        addCursorRect(CGRect(origin: CGPoint(x: area.minX - reach, y: area.minY), size: vertical), cursor: .frameResize(position: .left, directions: .all))
        addCursorRect(CGRect(origin: CGPoint(x: area.maxX - reach, y: area.minY), size: vertical), cursor: .frameResize(position: .right, directions: .all))
        addCursorRect(CGRect(origin: CGPoint(x: area.minX, y: area.minY - reach), size: horizontal), cursor: .frameResize(position: .top, directions: .all))
        addCursorRect(CGRect(origin: CGPoint(x: area.minX, y: area.maxY - reach), size: horizontal), cursor: .frameResize(position: .bottom, directions: .all))
        let corner = CGSize(width: reach * 2, height: reach * 2)
        for (x, y, position) in [(area.minX, area.minY, .topLeft), (area.maxX, area.minY, .topRight), (area.minX, area.maxY, .bottomLeft), (area.maxX, area.maxY, .bottomRight)] as [(CGFloat, CGFloat, NSCursor.FrameResizePosition)] {
            addCursorRect(CGRect(origin: CGPoint(x: x - reach, y: y - reach), size: corner), cursor: .frameResize(position: position, directions: .all))
        }
    }
}
