// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// The photo being edited, with the crop frame or the markup on top.
struct EditorCanvas: NSViewRepresentable {
    let editor: EditorStore
    let canvas: CanvasModel

    func makeNSView(context: Context) -> PhotoCanvasView {
        let view = PhotoCanvasView()
        view.model = canvas
        return view
    }

    func updateNSView(_ view: PhotoCanvasView, context: Context) {
        canvas.view = view
        let isCropping = editor.tab == .crop && !editor.isComparing
        view.allowsZoom = true
        view.margin = 28
        if isCropping {
            if !(view.overlay is CropOverlayView) { view.overlay = CropOverlayView(editor: editor, canvas: view) }
            view.setMode(.fit)
        } else if editor.isComparing {
            view.overlay = nil
        } else if !(view.overlay is MarkupOverlayView) {
            view.overlay = MarkupOverlayView(editor: editor, canvas: view)
        }
        // The crop frame needs the whole photo in view.
        view.allowsZoom = !isCropping

        if editor.isComparing {
            view.show(editor.original, id: "original", pixelSize: editor.pixelSize)
        } else {
            let size = editor.canvasSize
            view.show(editor.preview, id: [editor.tab == .crop ? 1 : 0, size.width, size.height] as [CGFloat], pixelSize: size)
        }
        // Reading these makes the overlay redraw when they change.
        _ = (editor.state, editor.selectedID, editor.tool, editor.ratio)
        view.overlay?.needsDisplay = true
        view.window?.invalidateCursorRects(for: view)
    }
}
