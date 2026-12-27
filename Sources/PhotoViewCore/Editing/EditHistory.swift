// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Undo and redo. Changes of the same kind made in quick succession, such as dragging one slider, count as one step.
public struct EditHistory: Sendable {
    private var past: [EditState] = []
    private var future: [EditState] = []
    private var lastKind: String?
    private var lastChange = Date.distantPast
    private static let limit = 200

    public init() {}

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    /// Call before changing the state.
    /// - Parameter kind: what is being changed, or nil when every change is its own step.
    public mutating func record(_ state: EditState, kind: String? = nil, at time: Date = Date()) {
        defer {
            lastKind = kind
            lastChange = time
        }
        future = []
        if let kind, kind == lastKind, time.timeIntervalSince(lastChange) < 1 { return }
        past.append(state)
        if past.count > Self.limit { past.removeFirst() }
    }

    public mutating func undo(from state: EditState) -> EditState? {
        guard let previous = past.popLast() else { return nil }
        future.append(state)
        lastKind = nil
        return previous
    }

    public mutating func redo(from state: EditState) -> EditState? {
        guard let next = future.popLast() else { return nil }
        past.append(state)
        lastKind = nil
        return next
    }
}
