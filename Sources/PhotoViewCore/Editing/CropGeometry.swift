// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics

/// Shapes offered while cropping.
public enum CropRatio: String, CaseIterable, Identifiable, Sendable {
    case free, original, square, fourThree, threeTwo, sixteenNine, fiveFour, threeFour, twoThree, nineSixteen, fourFive

    public var id: String { rawValue }

    /// Width divided by height, or nil for any shape.
    public func value(for size: CGSize) -> CGFloat? {
        switch self {
        case .free: nil
        case .original: size.width / size.height
        case .square: 1
        case .fourThree: 4 / 3
        case .threeTwo: 3 / 2
        case .sixteenNine: 16 / 9
        case .fiveFour: 5 / 4
        case .threeFour: 3 / 4
        case .twoThree: 2 / 3
        case .nineSixteen: 9 / 16
        case .fourFive: 4 / 5
        }
    }
}

/// Changes a crop rectangle by dragging. All rectangles run from 0 to 1; ratios are in real pixels.
public enum CropGeometry {
    public struct Edges: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let left = Edges(rawValue: 1), right = Edges(rawValue: 2), top = Edges(rawValue: 4), bottom = Edges(rawValue: 8)
    }

    public static let smallest: CGFloat = 0.03

    /// Largest centred rectangle with the ratio that stays inside `crop`.
    public static func fitted(_ crop: CGRect, ratio: CGFloat?, imageSize: CGSize) -> CGRect {
        guard let ratio else { return crop }
        let relative = ratio * imageSize.height / imageSize.width
        var size = crop.size
        if size.width / size.height > relative { size.width = size.height * relative } else { size.height = size.width / relative }
        return CGRect(x: crop.midX - size.width / 2, y: crop.midY - size.height / 2, width: size.width, height: size.height)
    }

    public static func moved(_ crop: CGRect, by offset: CGSize) -> CGRect {
        var result = crop
        result.origin.x = min(max(crop.minX + offset.width, 0), 1 - crop.width)
        result.origin.y = min(max(crop.minY + offset.height, 0), 1 - crop.height)
        return result
    }

    /// Drags edges or a corner. With a ratio, the opposite corner stays where it is.
    public static func resized(_ crop: CGRect, edges: Edges, by offset: CGSize, ratio: CGFloat?, imageSize: CGSize) -> CGRect {
        var left = crop.minX, right = crop.maxX, top = crop.minY, bottom = crop.maxY
        if edges.contains(.left) { left = min(max(left + offset.width, 0), right - smallest) }
        if edges.contains(.right) { right = max(min(right + offset.width, 1), left + smallest) }
        if edges.contains(.top) { top = min(max(top + offset.height, 0), bottom - smallest) }
        if edges.contains(.bottom) { bottom = max(min(bottom + offset.height, 1), top + smallest) }
        guard let ratio else { return CGRect(x: left, y: top, width: right - left, height: bottom - top) }

        let relative = ratio * imageSize.height / imageSize.width
        let movesSide = !edges.isDisjoint(with: [.left, .right]), movesTopOrBottom = !edges.isDisjoint(with: [.top, .bottom])
        var width = right - left, height = bottom - top
        if movesSide, !movesTopOrBottom || width / height > relative { height = width / relative } else { width = height * relative }

        // The side that is not dragged stays in place; for a single edge, the other direction grows from the middle.
        let anchorX: CGFloat = edges.contains(.left) ? 1 : edges.contains(.right) ? 0 : 0.5
        let anchorY: CGFloat = edges.contains(.top) ? 1 : edges.contains(.bottom) ? 0 : 0.5
        let x = crop.minX + crop.width * anchorX, y = crop.minY + crop.height * anchorY
        let roomX = anchorX == 1 ? x : anchorX == 0 ? 1 - x : 2 * min(x, 1 - x)
        let roomY = anchorY == 1 ? y : anchorY == 0 ? 1 - y : 2 * min(y, 1 - y)
        let shrink = min(1, roomX / width, roomY / height)
        width *= shrink
        height *= shrink
        return CGRect(x: x - width * anchorX, y: y - height * anchorY, width: width, height: height)
    }

    /// How much to enlarge a photo turned by `degrees` so that no empty corner shows.
    public static func coverScale(for size: CGSize, degrees: Double) -> CGFloat {
        let angle = abs(degrees) * .pi / 180
        let long = max(size.width, size.height), short = min(size.width, size.height)
        guard short > 0 else { return 1 }
        return cos(angle) + long / short * sin(angle)
    }
}
