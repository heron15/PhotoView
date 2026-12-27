// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics

/// Where a photo sits in its view, and how large. Coordinates start at the top left.
public struct Viewport: Equatable, Sendable {
    public enum Mode: Equatable, Sendable { case fit, fill, free }

    public private(set) var mode = Mode.fit
    /// Photo size in pixels, after any rotation.
    public private(set) var imageSize = CGSize.zero
    public private(set) var viewSize = CGSize.zero
    /// Screen pixels per point.
    public private(set) var density: CGFloat = 2
    /// Empty space kept around a fitted photo.
    public private(set) var margin: CGFloat = 0
    /// Points on screen per photo pixel.
    public private(set) var scale: CGFloat = 1
    private var center = CGPoint.zero

    public static let maximumPercent: CGFloat = 32

    public init() {}

    /// 1 when each photo pixel fills exactly one screen pixel.
    public var percent: CGFloat { scale * density }

    public var frame: CGRect {
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }

    /// True when part of the photo is outside the view, so it can be dragged.
    public var canPan: Bool {
        frame.width > viewSize.width + 0.5 || frame.height > viewSize.height + 0.5
    }

    public var fitScale: CGFloat {
        guard isReady else { return 1 }
        let width = max(1, viewSize.width - margin * 2), height = max(1, viewSize.height - margin * 2)
        // Small pictures keep their size instead of turning blurry.
        return min(width / imageSize.width, height / imageSize.height, 1)
    }

    private var fillScale: CGFloat {
        guard isReady else { return 1 }
        return max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
    }

    private var isReady: Bool { imageSize.width > 0 && imageSize.height > 0 && viewSize.width > 0 && viewSize.height > 0 }

    public mutating func setImage(size: CGSize, resetsZoom: Bool) {
        let previous = imageSize
        imageSize = size
        if resetsZoom || previous == .zero {
            mode = .fit
        } else if mode == .free, size.width > 0 {
            // Same photo at another resolution: keep what is on screen in place.
            scale *= previous.width / size.width
        }
        layout()
    }

    public mutating func setView(size: CGSize, density: CGFloat, margin: CGFloat = 0) {
        let shift = CGPoint(x: (size.width - viewSize.width) / 2, y: (size.height - viewSize.height) / 2)
        viewSize = size
        self.density = density
        self.margin = margin
        center.x += shift.x
        center.y += shift.y
        layout()
    }

    public mutating func setMode(_ mode: Mode) {
        self.mode = mode
        layout()
    }

    /// Zooms so that the point of the photo under `anchor` stays under it.
    public mutating func zoom(to newScale: CGFloat, at anchor: CGPoint? = nil) {
        guard isReady else { return }
        let smallest = min(fitScale, 0.1 / density), largest = max(Self.maximumPercent / density, fitScale)
        let target = min(max(newScale, smallest), largest)
        let anchor = anchor ?? CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
        let ratio = target / scale
        center = CGPoint(x: anchor.x + (center.x - anchor.x) * ratio, y: anchor.y + (center.y - anchor.y) * ratio)
        scale = target
        mode = .free
        layout()
    }

    public mutating func zoom(by factor: CGFloat, at anchor: CGPoint? = nil) {
        zoom(to: scale * factor, at: anchor)
    }

    public mutating func zoom(toPercent percent: CGFloat, at anchor: CGPoint? = nil) {
        zoom(to: percent / density, at: anchor)
    }

    public mutating func pan(by offset: CGSize) {
        guard canPan else { return }
        center.x += offset.width
        center.y += offset.height
        layout()
    }

    private mutating func layout() {
        guard isReady else { return }
        let middle = CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
        switch mode {
        case .fit:
            scale = fitScale
            center = middle
        case .fill:
            scale = fillScale
        case .free:
            break
        }
        // No empty gap beside a photo that is larger than the view; centred when smaller.
        center.x = Self.clamp(center.x, length: imageSize.width * scale, available: viewSize.width)
        center.y = Self.clamp(center.y, length: imageSize.height * scale, available: viewSize.height)
    }

    private static func clamp(_ center: CGFloat, length: CGFloat, available: CGFloat) -> CGFloat {
        guard length > available else { return available / 2 }
        return min(max(center, available - length / 2), length / 2)
    }
}
