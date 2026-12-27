// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import CoreText
import Foundation

public struct MarkupColor: Hashable, Sendable {
    public var red: Double, green: Double, blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    func cgColor(alpha: Double = 1) -> CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }

    /// Black or white, whichever is readable on this color.
    var contrasting: CGColor {
        CGColor(gray: red * 0.299 + green * 0.587 + blue * 0.114 > 0.6 ? 0 : 1, alpha: 1)
    }
}

/// One thing drawn on a photo. Positions run from 0 to 1 across the photo; sizes are parts of its longest side.
public struct Annotation: Identifiable, Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case pen, highlighter, line, arrow, rectangle, ellipse, text, pixelate
    }

    public let id: UUID
    public var kind: Kind
    /// Every point of a pen stroke; start and end of a shape; top left corner of a text.
    public var points: [CGPoint]
    public var color: MarkupColor
    /// Line width, or the letter height of a text.
    public var size: CGFloat
    public var isFilled: Bool
    public var text: String

    public init(id: UUID = UUID(), kind: Kind, points: [CGPoint], color: MarkupColor, size: CGFloat, isFilled: Bool = false, text: String = "") {
        self.id = id
        self.kind = kind
        self.points = points
        self.color = color
        self.size = size
        self.isFilled = isFilled
        self.text = text
    }

    /// Too small to be meant, such as a click with a shape tool.
    public var isEmpty: Bool {
        switch kind {
        case .text: return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .pen, .highlighter: return points.isEmpty
        default:
            guard points.count > 1 else { return true }
            return hypot(points[0].x - points[1].x, points[0].y - points[1].y) < 0.004
        }
    }

    public mutating func move(by offset: CGSize) {
        points = points.map { CGPoint(x: $0.x + offset.width, y: $0.y + offset.height) }
    }

    /// Area covered inside a photo drawn in `frame`, without line width.
    public func bounds(in frame: CGRect) -> CGRect {
        let placed = points.map { $0.placed(in: frame) }
        guard let first = placed.first else { return .null }
        if kind == .text {
            let layout = TextLayout(self, longSide: max(frame.width, frame.height))
            return CGRect(origin: first, size: layout.size)
        }
        return placed.dropFirst().reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
    }

    public func contains(_ point: CGPoint, in frame: CGRect) -> Bool {
        let reach = max(8, size * max(frame.width, frame.height) / 2 + 4)
        let area = bounds(in: frame).insetBy(dx: -reach, dy: -reach)
        guard area.contains(point) else { return false }
        switch kind {
        case .text, .pixelate, .rectangle, .ellipse:
            return true
        case .pen, .highlighter, .line, .arrow:
            let placed = points.map { $0.placed(in: frame) }
            guard placed.count > 1 else { return true }
            return zip(placed, placed.dropFirst()).contains { Self.distance(from: point, to: $0, $1) <= reach }
        }
    }

    private static func distance(from point: CGPoint, to start: CGPoint, _ end: CGPoint) -> CGFloat {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = dx * dx + dy * dy
        let position = length == 0 ? 0 : min(max(((point.x - start.x) * dx + (point.y - start.y) * dy) / length, 0), 1)
        return hypot(point.x - start.x - position * dx, point.y - start.y - position * dy)
    }
}

extension CGPoint {
    func placed(in frame: CGRect) -> CGPoint { CGPoint(x: frame.minX + x * frame.width, y: frame.minY + y * frame.height) }
}

/// Lines of a text annotation and the space they need.
struct TextLayout {
    let lines: [CTLine]
    let lineHeight: CGFloat
    let ascent: CGFloat
    let size: CGSize

    init(_ annotation: Annotation, longSide: CGFloat) {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, max(1, annotation.size * longSide), nil)!
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): annotation.color.cgColor(),
        ]
        lines = annotation.text.components(separatedBy: "\n").map { CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: attributes)) }
        ascent = CTFontGetAscent(font)
        lineHeight = ascent + CTFontGetDescent(font) + CTFontGetLeading(font)
        let width = lines.map { CTLineGetTypographicBounds($0, nil, nil, nil) }.max() ?? 0
        size = CGSize(width: max(width, 4), height: lineHeight * CGFloat(lines.count))
    }
}
