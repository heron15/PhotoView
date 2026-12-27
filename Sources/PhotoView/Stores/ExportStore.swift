// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Observation
import PhotoViewCore

/// Converts and resizes photos into a folder.
@MainActor
@Observable
final class ExportStore {
    var options = ExportOptions()
    private(set) var finished = 0
    private(set) var isRunning = false
    private(set) var failures: [String] = []
    private(set) var results: [URL] = []
    let urls: [URL]

    @ObservationIgnored private let queue = BackgroundQueue(name: "export", width: 1)
    @ObservationIgnored private var task: Task<Void, Never>?

    init(urls: [URL]) { self.urls = urls }

    var isDone: Bool { !isRunning && finished == urls.count && finished > 0 }

    func start(in folder: URL) {
        guard !isRunning else { return }
        isRunning = true
        finished = 0
        failures = []
        results = []
        let options = options, urls = urls, queue = queue
        task = Task {
            // One after another, so two photos with the same name never pick the same free name.
            for url in urls {
                guard !Task.isCancelled else { break }
                do {
                    results.append(try await queue.run { try PhotoExporter.export(url, options: options, to: folder) })
                } catch {
                    failures.append(url.lastPathComponent)
                }
                finished += 1
            }
            isRunning = false
        }
    }

    func cancel() { task?.cancel() }
}
