// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// The photo being viewed.
struct PhotoCanvas: NSViewRepresentable {
    let viewer: ViewerStore

    func makeNSView(context: Context) -> PhotoCanvasView {
        let view = PhotoCanvasView()
        view.model = viewer.canvas
        view.makesMenu = MainMenu.photoContext
        return view
    }

    func updateNSView(_ view: PhotoCanvasView, context: Context) {
        viewer.canvas.view = view
        view.wheelBrowses = viewer.settings.wheelAction == .browse
        let shown = viewer.shown
        view.show(
            shown?.image, id: shown.map { [$0.url.path, String($0.isPlaceholder)] }, pixelSize: shown?.pixelSize ?? .zero,
            quarterTurns: shown.flatMap { viewer.turns[$0.url] } ?? 0, fades: viewer.canvas.fadesNext
        )
        viewer.canvas.fadesNext = false
        view.setAccessibilityLabel(viewer.current?.name ?? "No photo")
    }
}
