// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import PhotoViewCore

/// Draws the markup and, in the Markup tab, lets the user add, pick and move it.
final class MarkupOverlayView: NSView {
    private let editor: EditorStore
    private weak var canvas: PhotoCanvasView?
    private var draft: Annotation?
    private var lastPoint: CGPoint?
    private var moveKind = ""

    init(editor: EditorStore, canvas: PhotoCanvasView) {
        self.editor = editor
        self.canvas = canvas
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Outside the Markup tab the mouse goes to the canvas, for zooming and dragging.
    override func hitTest(_ point: NSPoint) -> NSView? { editor.tab == .markup ? super.hitTest(point) : nil }

    /// Where the whole photo would be, including the parts that are cropped away.
    private var photo: CGRect {
        guard let shown = canvas?.viewport.frame else { return .zero }
        let crop = editor.state.crop
        let size = CGSize(width: shown.width / crop.width, height: shown.height / crop.height)
        return CGRect(origin: CGPoint(x: shown.minX - crop.minX * size.width, y: shown.minY - crop.minY * size.height), size: size)
    }

    private func position(_ event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil), photo = photo
        guard photo.width > 0, photo.height > 0 else { return .zero }
        return CGPoint(x: (point.x - photo.minX) / photo.width, y: (point.y - photo.minY) / photo.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard editor.isReady, let canvas, let context = NSGraphicsContext.current?.cgContext else { return }
        let photo = photo
        context.saveGState()
        context.clip(to: canvas.viewport.frame)
        AnnotationRenderer.draw(editor.state.annotations + [draft].compactMap { $0 }, in: context, frame: photo)
        context.restoreGState()
        if let draft, draft.kind == .pixelate { outline(draft.bounds(in: photo), in: context) }
        if editor.tab == .markup, let selected = editor.selected { outline(selected.bounds(in: photo).insetBy(dx: -8, dy: -8), in: context) }
    }

    /// Dashes that can be seen on light and dark photos.
    private func outline(_ area: CGRect, in context: CGContext) {
        context.setLineWidth(1.5)
        context.setStrokeColor(NSColor.white.cgColor)
        context.stroke(area)
        context.setLineDash(phase: 0, lengths: [5, 4])
        context.setStrokeColor(NSColor.controlAccentColor.cgColor)
        context.stroke(area)
        context.setLineDash(phase: 0, lengths: [])
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(canvas)
        let point = position(event)
        lastPoint = point
        switch editor.tool {
        case .select:
            let place = convert(event.locationInWindow, from: nil), photo = photo
            editor.selectedID = editor.state.annotations.last { $0.contains(place, in: photo) }?.id
            moveKind = "move \(event.timestamp)"
        case .draw(.text):
            editor.add(editor.newAnnotation(.text, at: point))
        case .draw(let kind):
            draft = editor.newAnnotation(kind, at: point)
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let point = position(event)
        defer {
            lastPoint = point
            needsDisplay = true
        }
        if var draft {
            switch draft.kind {
            case .pen, .highlighter: draft.points.append(point)
            default: draft.points = [draft.points[0], event.modifierFlags.contains(.shift) ? even(from: draft.points[0], to: point, kind: draft.kind) : point]
            }
            self.draft = draft
        } else if editor.tool == .select, let lastPoint {
            editor.updateSelected(kind: moveKind) { $0.move(by: CGSize(width: point.x - lastPoint.x, height: point.y - lastPoint.y)) }
        }
    }

    override func mouseUp(with event: NSEvent) {
        if let draft { editor.add(draft) }
        draft = nil
        lastPoint = nil
        needsDisplay = true
    }

    /// With Shift: squares and circles, and lines in steps of 45 degrees.
    private func even(from start: CGPoint, to end: CGPoint, kind: Annotation.Kind) -> CGPoint {
        let photo = photo
        let dx = (end.x - start.x) * photo.width, dy = (end.y - start.y) * photo.height
        var offset: CGSize
        if kind == .line || kind == .arrow {
            let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * .pi / 4, length = hypot(dx, dy)
            offset = CGSize(width: cos(angle) * length, height: sin(angle) * length)
        } else {
            let side = max(abs(dx), abs(dy))
            offset = CGSize(width: dx < 0 ? -side : side, height: dy < 0 ? -side : side)
        }
        offset.width /= photo.width
        offset.height /= photo.height
        return CGPoint(x: start.x + offset.width, y: start.y + offset.height)
    }

    override func resetCursorRects() {
        guard editor.tab == .markup else { return }
        addCursorRect(bounds, cursor: editor.tool == .select ? .arrow : editor.tool == .draw(.text) ? .iBeam : .crosshair)
    }
}
