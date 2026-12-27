// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import PhotoViewCore

/// Draws one photo and handles zooming, dragging and swiping. The graphics hardware scales the picture, so moving it costs
/// almost nothing.
final class PhotoCanvasView: NSView {
    private let photoLayer = CALayer()
    private(set) var viewport = Viewport()
    private var pixelSize = CGSize.zero
    private var shownID: AnyHashable?
    private var quarterTurns = 0
    private var swipe: CGFloat = 0
    private var hasSwiped = false

    weak var model: CanvasModel?
    var margin: CGFloat = 0 { didSet { if margin != oldValue { needsLayout = true } } }
    var wheelBrowses = false
    /// False while cropping, where the photo must stay still.
    var allowsZoom = true
    var makesMenu: (() -> NSMenu)?

    /// Drawn above the photo by the editor.
    var overlay: NSView? {
        didSet {
            guard overlay !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let overlay {
                overlay.frame = bounds
                overlay.autoresizingMask = [.width, .height]
                addSubview(overlay)
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        photoLayer.contentsGravity = .resize
        photoLayer.minificationFilter = .trilinear
        photoLayer.edgeAntialiasingMask = []
        layer?.addSublayer(photoLayer)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Content

    /// - Parameters:
    ///   - id: a new value means another photo, which starts fitted to the window.
    ///   - pixelSize: size of the file before `quarterTurns`; `image` may be smaller.
    func show(_ image: CGImage?, id: AnyHashable?, pixelSize: CGSize, quarterTurns: Int = 0, fades: Bool = false) {
        let isNew = id != shownID || quarterTurns != self.quarterTurns
        if fades {
            let transition = CATransition()
            transition.duration = 0.6
            photoLayer.add(transition, forKey: "fade")
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if photoLayer.contents.map({ $0 as AnyObject !== image }) ?? (image != nil) {
            photoLayer.contents = image
            photoLayer.backgroundColor = image.map(Self.mayBeTransparent) == true ? Self.checkerboard : nil
        }
        CATransaction.commit()
        guard isNew || pixelSize != self.pixelSize else { return }
        shownID = id
        self.pixelSize = pixelSize
        self.quarterTurns = quarterTurns
        let size = quarterTurns % 2 == 0 ? pixelSize : CGSize(width: pixelSize.height, height: pixelSize.width)
        viewport.setImage(size: size, resetsZoom: isNew)
        place()
    }

    private static func mayBeTransparent(_ image: CGImage) -> Bool {
        ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
    }

    private static let checkerboard: CGColor = {
        let tile = NSImage(size: CGSize(width: 20, height: 20), flipped: false) { area in
            NSColor(white: 0.94, alpha: 1).setFill()
            area.fill()
            NSColor(white: 0.8, alpha: 1).setFill()
            CGRect(x: 0, y: 0, width: 10, height: 10).fill()
            CGRect(x: 10, y: 10, width: 10, height: 10).fill()
            return true
        }
        return NSColor(patternImage: tile).cgColor
    }()

    override func layout() {
        super.layout()
        viewport.setView(size: bounds.size, density: window?.backingScaleFactor ?? 2, margin: margin)
        place()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    private func place() {
        let frame = viewport.frame
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        photoLayer.bounds = CGRect(x: 0, y: 0, width: pixelSize.width * viewport.scale, height: pixelSize.height * viewport.scale)
        photoLayer.position = CGPoint(x: frame.midX, y: frame.midY)
        photoLayer.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(quarterTurns) * .pi / 2))
        // Show real pixels when zoomed in far, like photo editors do.
        photoLayer.magnificationFilter = viewport.percent >= 4 ? .nearest : .linear
        CATransaction.commit()
        overlay?.needsDisplay = true
        window?.invalidateCursorRects(for: self)
        model?.update(viewport)
    }

    // MARK: Zoom

    func zoom(by factor: CGFloat, at point: CGPoint? = nil) { change { $0.zoom(by: factor, at: point) } }
    func zoom(toPercent percent: CGFloat, at point: CGPoint? = nil) { change { $0.zoom(toPercent: percent, at: point) } }
    func setMode(_ mode: Viewport.Mode) { change { $0.setMode(mode) } }

    private func change(_ edit: (inout Viewport) -> Void) {
        guard allowsZoom else { return }
        edit(&viewport)
        place()
    }

    override func magnify(with event: NSEvent) {
        zoom(by: 1 + event.magnification, at: convert(event.locationInWindow, from: nil))
    }

    override func smartMagnify(with event: NSEvent) { toggleZoom(at: convert(event.locationInWindow, from: nil)) }

    private func toggleZoom(at point: CGPoint) {
        if viewport.mode == .fit {
            // A photo that already fits at its real size still gets a visible change.
            zoom(toPercent: viewport.percent < 0.95 ? 1 : viewport.percent * 2, at: point)
        } else {
            setMode(.fit)
        }
    }

    // MARK: Mouse and trackpad

    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            zoom(by: exp(event.scrollingDeltaY * 0.01), at: convert(event.locationInWindow, from: nil))
        } else if !event.hasPreciseScrollingDeltas {
            scrollWithWheel(event)
        } else if viewport.canPan {
            change { $0.pan(by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY)) }
        } else {
            swipe(event)
        }
    }

    private func scrollWithWheel(_ event: NSEvent) {
        guard event.scrollingDeltaY != 0 else { return }
        if wheelBrowses {
            model?.onBrowse?(event.scrollingDeltaY > 0 ? -1 : 1)
        } else {
            let amount = min(max(event.scrollingDeltaY, -4), 4)
            zoom(by: pow(1.12, amount), at: convert(event.locationInWindow, from: nil))
        }
    }

    /// One photo per swipe, however long the swipe is.
    private func swipe(_ event: NSEvent) {
        if event.phase == .began {
            swipe = 0
            hasSwiped = false
        }
        guard event.momentumPhase == [], !hasSwiped, abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return }
        swipe += event.scrollingDeltaX
        if abs(swipe) > 50 {
            hasSwiped = true
            model?.onBrowse?(swipe > 0 ? -1 : 1)
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if event.clickCount == 2 {
            toggleZoom(at: convert(event.locationInWindow, from: nil))
        } else if viewport.canPan {
            NSCursor.closedHand.set()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard viewport.canPan else { return }
        change { $0.pan(by: CGSize(width: event.deltaX, height: event.deltaY)) }
    }

    override func mouseUp(with event: NSEvent) { window?.invalidateCursorRects(for: self) }

    override func resetCursorRects() {
        if viewport.canPan, overlay == nil { addCursorRect(bounds, cursor: .openHand) }
    }

    override func menu(for event: NSEvent) -> NSMenu? { makesMenu?() }
}
