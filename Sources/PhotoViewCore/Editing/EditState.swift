// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation

public enum BackdropStyle: String, CaseIterable, Sendable {
    case original, blurred, white, removed
}

/// Everything done to a photo in the editor. The original file is only read, so any step can be undone.
///
/// The parts are applied in this order: background, turns, straightening, light and color, filter, markup, crop.
/// Crop and markup positions run from 0 to 1 across the turned photo, starting at the top left.
public struct EditState: Equatable, Sendable {
    public static let fullCrop = CGRect(x: 0, y: 0, width: 1, height: 1)

    public var background = BackdropStyle.original
    public private(set) var isMirrored = false
    /// Clockwise quarter turns, 0 to 3, applied after mirroring.
    public private(set) var quarterTurns = 0
    /// Clockwise, in degrees.
    public var straighten = 0.0
    public var adjustments = Adjustments()
    public var filter: PhotoFilter?
    public var filterIntensity = 1.0
    public var annotations: [Annotation] = []
    public var crop = EditState.fullCrop

    public init() {}

    public var isChanged: Bool { self != EditState() }

    public var needsSubject: Bool { background != .original }

    /// Size of the photo after turning, before cropping.
    public func turnedSize(of size: CGSize) -> CGSize {
        quarterTurns % 2 == 0 ? size : CGSize(width: size.height, height: size.width)
    }

    /// Final size in pixels.
    public func outputSize(of size: CGSize) -> CGSize {
        cropRect(in: turnedSize(of: size)).size
    }

    /// Crop in whole pixels, starting at the top left.
    public func cropRect(in size: CGSize) -> CGRect {
        let full = CGRect(origin: .zero, size: size)
        let rect = CGRect(
            x: (crop.minX * size.width).rounded(), y: (crop.minY * size.height).rounded(),
            width: max(1, (crop.width * size.width).rounded()), height: max(1, (crop.height * size.height).rounded())
        )
        return rect.intersection(full)
    }

    public mutating func rotate(clockwise: Bool) {
        quarterTurns = (quarterTurns + (clockwise ? 1 : 3)) % 4
        remap { clockwise ? CGPoint(x: 1 - $0.y, y: $0.x) : CGPoint(x: $0.y, y: 1 - $0.x) }
    }

    public mutating func flipHorizontally() {
        isMirrored.toggle()
        quarterTurns = (4 - quarterTurns) % 4
        straighten = -straighten
        remap { CGPoint(x: 1 - $0.x, y: $0.y) }
    }

    public mutating func flipVertically() {
        flipHorizontally()
        quarterTurns = (quarterTurns + 2) % 4
        remap { CGPoint(x: 1 - $0.x, y: 1 - $0.y) }
    }

    public mutating func resetGeometry() {
        // Undo the turns first so that markup moves back with the photo.
        while quarterTurns != 0 { rotate(clockwise: false) }
        if isMirrored { flipHorizontally() }
        straighten = 0
        crop = Self.fullCrop
    }

    private mutating func remap(_ move: (CGPoint) -> CGPoint) {
        let first = move(crop.origin), second = move(CGPoint(x: crop.maxX, y: crop.maxY))
        crop = CGRect(x: min(first.x, second.x), y: min(first.y, second.y), width: abs(first.x - second.x), height: abs(first.y - second.y))
        for index in annotations.indices { annotations[index].points = annotations[index].points.map(move) }
    }
}
