// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Observation
import PhotoViewCore

/// Lets buttons and menus zoom the photo on screen, and tells them how large it is.
@MainActor
@Observable
final class CanvasModel {
    private(set) var percent: CGFloat = 1
    private(set) var isFitted = true
    /// Screen pixels along the longest side of the photo.
    @ObservationIgnored private(set) var shownPixels: CGFloat = 0
    @ObservationIgnored private var latest: Viewport?
    @ObservationIgnored var fadesNext = false
    @ObservationIgnored var onViewportChange: (() -> Void)?
    @ObservationIgnored var onBrowse: ((Int) -> Void)?
    @ObservationIgnored weak var view: PhotoCanvasView?

    static let steps: [CGFloat] = [0.25, 0.5, 1, 2, 4, 8]

    func zoomIn() { view?.zoom(by: 1.25) }
    func zoomOut() { view?.zoom(by: 0.8) }
    func zoomToFit() { view?.setMode(.fit) }
    func zoomToFill() { view?.setMode(.fill) }
    func zoom(toPercent percent: CGFloat) { view?.zoom(toPercent: percent) }

    /// Called while the window is being laid out. Changing what SwiftUI shows at that moment would ask for yet another
    /// layout, and AppKit ends the app when that repeats, so the values are published right after.
    func update(_ viewport: Viewport) {
        shownPixels = max(viewport.frame.width, viewport.frame.height) * viewport.density
        let isScheduled = latest != nil
        latest = viewport
        guard !isScheduled else { return }
        Task { publish() }
    }

    private func publish() {
        guard let viewport = latest else { return }
        latest = nil
        // Only write what changed, so that views do not redraw on every pan.
        if percent != viewport.percent { percent = viewport.percent }
        if isFitted != (viewport.mode == .fit) { isFitted = viewport.mode == .fit }
        onViewportChange?()
    }
}
