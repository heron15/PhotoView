// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import os

/// Runs blocking work, such as decoding, away from the main thread and a few at a time.
/// Work whose task was cancelled before its turn is skipped, so fast browsing does not pile up decodes.
public final class BackgroundQueue: Sendable {
    private let queue: OperationQueue

    public init(name: String, width: Int, quality: QualityOfService = .userInitiated) {
        queue = OperationQueue()
        queue.name = name
        queue.maxConcurrentOperationCount = width
        queue.qualityOfService = quality
    }

    public func run<Value: Sendable>(_ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        let isCancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.addOperation {
                    if isCancelled.withLock({ $0 }) {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        // Decoders leave large autoreleased buffers behind.
                        continuation.resume(with: autoreleasepool { Result(catching: work) })
                    }
                }
            }
        } onCancel: {
            isCancelled.withLock { $0 = true }
        }
    }
}
