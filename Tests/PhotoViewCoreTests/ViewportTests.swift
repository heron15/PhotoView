// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Testing
@testable import PhotoViewCore

@Suite struct ViewportTests {
    private func viewport(_ width: CGFloat, _ height: CGFloat) -> Viewport {
        var viewport = Viewport()
        viewport.setView(size: CGSize(width: 1000, height: 500), density: 2)
        viewport.setImage(size: CGSize(width: width, height: height), resetsZoom: true)
        return viewport
    }

    @Test func fitsLargePhotosAndCentresSmallOnes() {
        #expect(viewport(4000, 1000).frame == CGRect(x: 0, y: 125, width: 1000, height: 250))
        #expect(viewport(100, 100).frame == CGRect(x: 450, y: 200, width: 100, height: 100))
    }

    @Test func zoomKeepsThePointUnderTheCursor() {
        var view = viewport(4000, 2000)
        let anchor = CGPoint(x: 300, y: 200)
        let before = view.frame
        view.zoom(by: 3, at: anchor)
        let after = view.frame
        #expect(abs((anchor.x - before.minX) / before.width - (anchor.x - after.minX) / after.width) < 1e-9)
        #expect(abs((anchor.y - before.minY) / before.height - (anchor.y - after.minY) / after.height) < 1e-9)
    }

    @Test func panningNeverShowsAGap() {
        var view = viewport(4000, 2000)
        #expect(!view.canPan)
        view.zoom(by: 2)
        view.pan(by: CGSize(width: 9999, height: -9999))
        #expect(view.frame.minX == 0)
        #expect(view.frame.maxY == 500)
    }

    @Test func fullResolutionReplacesTheSmallVersionInPlace() {
        var view = viewport(2000, 1000)
        view.zoom(by: 4, at: CGPoint(x: 100, y: 100))
        let before = view.frame
        view.setImage(size: CGSize(width: 8000, height: 4000), resetsZoom: false)
        #expect(abs(view.frame.minX - before.minX) < 1e-6 && abs(view.frame.width - before.width) < 1e-6)
    }

    @Test func percentAndLimits() {
        var view = viewport(4000, 2000)
        view.zoom(toPercent: 1)
        #expect(view.percent == 1 && view.scale == 0.5)
        view.zoom(by: 100_000)
        #expect(view.percent == Viewport.maximumPercent)
        view.zoom(by: 0.000001)
        #expect(view.scale > 0)
        view.setMode(.fill)
        #expect(view.frame.width >= 1000 && view.frame.height >= 500)
    }

    @Test func resizingKeepsAFittedPhotoFitted() {
        var view = viewport(4000, 1000)
        view.setView(size: CGSize(width: 400, height: 400), density: 2)
        #expect(view.frame == CGRect(x: 0, y: 150, width: 400, height: 100))
    }
}
