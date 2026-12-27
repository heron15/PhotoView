// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Observation
import PhotoViewCore
import UniformTypeIdentifiers

/// One editing session. Works on a smaller copy of the photo; saving applies the same steps to the full one.
@MainActor
@Observable
final class EditorStore {
    enum Tab: String, CaseIterable { case adjust, filters, crop, markup, background }

    enum Tool: Hashable {
        case select
        case draw(Annotation.Kind)
    }

    private nonisolated static let previewSide = 2400

    let item: PhotoItem
    let pixelSize: CGSize
    private(set) var state = EditState()
    private(set) var preview: CGImage?
    private(set) var original: CGImage?
    private(set) var filterPreviews: [PhotoFilter: CGImage] = [:]
    private(set) var isSaving = false
    private(set) var isFindingSubject = false
    private(set) var problem: String?
    var tab = Tab.adjust {
        didSet {
            guard tab != oldValue else { return }
            selectedID = nil
            render()
        }
    }
    var isComparing = false

    // Crop
    private(set) var ratio = CropRatio.free

    // Markup
    var tool = Tool.draw(.pen) { didSet { if tool != .select { selectedID = nil } } }
    var selectedID: Annotation.ID?
    private(set) var color = MarkupColor(red: 0.95, green: 0.2, blue: 0.2)
    private(set) var markupSize: CGFloat = 0.3
    private(set) var isFilled = false

    @ObservationIgnored private let queue = BackgroundQueue(name: "editing", width: 1)
    @ObservationIgnored private var mask: CGImage?
    private var history = EditHistory()
    @ObservationIgnored private var isRendering = false
    @ObservationIgnored private var needsRender = false
    @ObservationIgnored private let startingState: EditState

    init(item: PhotoItem, pixelSize: CGSize, startingTurns: Int) {
        self.item = item
        self.pixelSize = pixelSize
        var turned = EditState()
        for _ in 0..<startingTurns { turned.rotate(clockwise: true) }
        startingState = turned
        state = turned
        load()
    }

    var isChanged: Bool { state.isChanged }
    var hasUnsavedWork: Bool { state != startingState }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }
    var canReplaceOriginal: Bool { PhotoSaver.canReplace(item.url, state: state) }
    var copyType: UTType { PhotoSaver.copyType(for: item.url, state: state) }
    var outputSize: CGSize { state.outputSize(of: pixelSize) }
    /// Size of the picture on the canvas: the whole photo while cropping, otherwise the cropped part.
    var canvasSize: CGSize { tab == .crop ? state.turnedSize(of: pixelSize) : outputSize }
    var isReady: Bool { original != nil }

    // MARK: Changes

    /// - Parameter kind: joins quick changes of the same kind, such as one slider drag, into one undo step.
    func change(kind: String? = nil, _ edit: (inout EditState) -> Void) {
        var next = state
        edit(&next)
        guard next != state else { return }
        history.record(state, kind: kind)
        state = next
        render()
    }

    func undo() { restore(history.undo(from: state)) }
    func redo() { restore(history.redo(from: state)) }

    func reset() {
        change { $0 = EditState() }
        ratio = .free
        selectedID = nil
    }

    private func restore(_ previous: EditState?) {
        guard let previous else { return }
        state = previous
        if !state.annotations.contains(where: { $0.id == selectedID }) { selectedID = nil }
        if state.needsSubject, mask == nil { findSubject() }
        render()
    }

    func enhance() {
        guard let original, let histogram = Histogram(original) else { return }
        let settings = Adjustments.automatic(for: histogram)
        change { $0.adjustments = settings }
    }

    func setRatio(_ ratio: CropRatio) {
        self.ratio = ratio
        let size = state.turnedSize(of: pixelSize)
        guard let value = ratio.value(for: size) else { return }
        change { $0.crop = CropGeometry.fitted(EditState.fullCrop, ratio: value, imageSize: size) }
    }

    var ratioValue: CGFloat? { ratio.value(for: state.turnedSize(of: pixelSize)) }

    func turn(clockwise: Bool) {
        // A fixed shape such as 4:3 no longer matches after a quarter turn.
        if ratio != .square, ratio != .original { ratio = .free }
        change { $0.rotate(clockwise: clockwise) }
    }

    func setBackground(_ style: BackdropStyle) {
        problem = nil
        if style == .original || mask != nil {
            change { $0.background = style }
        } else {
            findSubject { [weak self] in self?.change { $0.background = style } }
        }
    }

    private func findSubject(then finish: (() -> Void)? = nil) {
        guard let original, !isFindingSubject else { return }
        isFindingSubject = true
        Task {
            defer { isFindingSubject = false }
            do {
                mask = try await queue.run { try SubjectMask.make(for: original) }
                finish?()
                render()
            } catch {
                problem = error is PhotoError ? error.localizedDescription : PhotoError.noSubject.localizedDescription
            }
        }
    }

    // MARK: Markup

    var selected: Annotation? { state.annotations.first { $0.id == selectedID } }

    /// Slider position turned into a part of the photo's longest side.
    private func size(for kind: Annotation.Kind) -> CGFloat {
        kind == .text ? 0.012 + markupSize * 0.12 : 0.001 + markupSize * 0.018
    }

    func newAnnotation(_ kind: Annotation.Kind, at point: CGPoint) -> Annotation {
        Annotation(kind: kind, points: [point], color: color, size: size(for: kind), isFilled: isFilled, text: kind == .text ? "Text" : "")
    }

    func add(_ annotation: Annotation) {
        guard !annotation.isEmpty else { return }
        change { $0.annotations.append(annotation) }
        if annotation.kind == .text {
            tool = .select
            selectedID = annotation.id
        }
    }

    func updateSelected(kind: String, _ edit: (inout Annotation) -> Void) {
        guard let index = state.annotations.firstIndex(where: { $0.id == selectedID }) else { return }
        change(kind: "\(kind) \(state.annotations[index].id)") { edit(&$0.annotations[index]) }
    }

    func deleteSelected() {
        guard let selectedID else { return }
        change { $0.annotations.removeAll { $0.id == selectedID } }
        self.selectedID = nil
    }

    func setColor(_ color: MarkupColor) {
        self.color = color
        updateSelected(kind: "color") { $0.color = color }
    }

    func setMarkupSize(_ value: CGFloat) {
        markupSize = value
        updateSelected(kind: "size") { $0.size = size(for: $0.kind) }
    }

    func setFilled(_ isFilled: Bool) {
        self.isFilled = isFilled
        updateSelected(kind: "fill") { $0.isFilled = isFilled }
    }

    // MARK: Rendering

    private func load() {
        let url = item.url
        Task {
            do {
                let image = try await queue.run { try ImageDecoder.image(at: url, maxSide: Self.previewSide, usesPreview: false) }
                original = image
                render()
                filterPreviews = try await queue.run {
                    let small = try ImageDecoder.image(at: url, maxSide: 160, usesPreview: false)
                    return try PhotoFilter.allCases.reduce(into: [:]) { result, filter in
                        var state = EditState()
                        state.filter = filter
                        result[filter] = try EditRenderer.preview(small, state: state, mask: nil, isCropped: true)
                    }
                }
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    /// Draws one version at a time and then the newest one, so a slider never waits for old versions.
    private func render() {
        needsRender = true
        guard !isRendering, let original else { return }
        isRendering = true
        Task {
            defer { isRendering = false }
            while needsRender {
                needsRender = false
                let state = state, mask = mask, isCropped = tab != .crop
                do {
                    preview = try await queue.run { try EditRenderer.preview(original, state: state, mask: mask, isCropped: isCropped) }
                } catch {
                    problem = error.localizedDescription
                }
            }
        }
    }

    // MARK: Saving

    func replaceOriginal() async throws -> URL {
        isSaving = true
        defer { isSaving = false }
        let url = item.url, state = state, mask = mask
        return try await queue.run { try PhotoSaver.replace(url, state: state, mask: mask) }
    }

    func saveCopy(to target: URL) async throws {
        isSaving = true
        defer { isSaving = false }
        let url = item.url, state = state, mask = mask, type = copyType
        try await queue.run { try PhotoSaver.saveCopy(of: url, state: state, mask: mask, to: target, type: type) }
    }
}
