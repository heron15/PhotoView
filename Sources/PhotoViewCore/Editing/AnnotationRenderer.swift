// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import CoreText

/// Draws markup. The editor and the saved file use the same code, so they always look the same.
public enum AnnotationRenderer {
    /// - Parameters:
    ///   - context: must have its origin at the top left.
    ///   - frame: where the whole, uncropped photo is.
    public static func draw(_ annotations: [Annotation], in context: CGContext, frame: CGRect) {
        for annotation in annotations { draw(annotation, in: context, frame: frame) }
    }

    private static func draw(_ annotation: Annotation, in context: CGContext, frame: CGRect) {
        let points = annotation.points.map { $0.placed(in: frame) }
        guard let start = points.first, let end = points.last else { return }
        let width = max(0.5, annotation.size * max(frame.width, frame.height))
        context.saveGState()
        defer { context.restoreGState() }
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor(annotation.color.cgColor())
        context.setFillColor(annotation.color.cgColor())

        switch annotation.kind {
        case .pen:
            strokePath(points, in: context)
        case .highlighter:
            context.setBlendMode(.multiply)
            context.setLineCap(.butt)
            context.setLineWidth(width * 4)
            context.setStrokeColor(annotation.color.cgColor(alpha: 0.5))
            strokePath(points, in: context)
        case .line:
            strokePath([start, end], in: context)
        case .arrow:
            drawArrow(from: start, to: end, width: width, in: context)
        case .rectangle:
            let area = annotation.bounds(in: frame)
            if annotation.isFilled { context.fill(area) } else { context.stroke(area) }
        case .ellipse:
            let area = annotation.bounds(in: frame)
            if annotation.isFilled { context.fillEllipse(in: area) } else { context.strokeEllipse(in: area) }
        case .text:
            drawText(annotation, at: start, longSide: max(frame.width, frame.height), in: context)
        case .pixelate:
            // Changes the photo itself; see EditRenderer.
            break
        }
    }

    private static func strokePath(_ points: [CGPoint], in context: CGContext) {
        guard let first = points.first else { return }
        context.move(to: first)
        if points.count < 3 {
            context.addLine(to: points.last ?? first)
        } else {
            // Curves through the middle of each piece, so fast strokes do not look angular.
            for index in 1..<(points.count - 1) {
                let middle = CGPoint(x: (points[index].x + points[index + 1].x) / 2, y: (points[index].y + points[index + 1].y) / 2)
                context.addQuadCurve(to: middle, control: points[index])
            }
            context.addLine(to: points[points.count - 1])
        }
        context.strokePath()
    }

    private static func drawArrow(from start: CGPoint, to end: CGPoint, width: CGFloat, in context: CGContext) {
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length > 0 else { return }
        let angle = atan2(end.y - start.y, end.x - start.x)
        let head = min(width * 4.5, length)
        func point(_ distance: CGFloat, _ turn: CGFloat) -> CGPoint {
            CGPoint(x: end.x - distance * cos(angle + turn), y: end.y - distance * sin(angle + turn))
        }
        // The line stops inside the head so that its round end does not stick out of the tip.
        if length > head { strokePath([start, point(head * 0.7, 0)], in: context) }
        context.move(to: end)
        context.addLine(to: point(head, 0.45))
        context.addLine(to: point(head, -0.45))
        context.closePath()
        context.fillPath()
    }

    private static func drawText(_ annotation: Annotation, at origin: CGPoint, longSide: CGFloat, in context: CGContext) {
        let layout = TextLayout(annotation, longSide: longSide)
        if annotation.isFilled {
            let padding = layout.lineHeight * 0.2
            let area = CGRect(origin: origin, size: layout.size).insetBy(dx: -padding, dy: -padding / 2)
            context.setFillColor(annotation.color.contrasting)
            context.addPath(CGPath(roundedRect: area, cornerWidth: padding, cornerHeight: padding, transform: nil))
            context.fillPath()
        }
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for (index, line) in layout.lines.enumerated() {
            context.textPosition = CGPoint(x: origin.x, y: origin.y + layout.ascent + layout.lineHeight * CGFloat(index))
            CTLineDraw(line, context)
        }
    }
}
