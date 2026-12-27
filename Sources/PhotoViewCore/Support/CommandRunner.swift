// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Runs a tool that comes with macOS and waits for it. Blocking.
enum CommandRunner {
    struct Failure: Error { let status: Int32 }

    static func run(_ tool: String, _ arguments: [String], timeout: TimeInterval) throws {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        try process.run()
        if ended.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            ended.wait()
        }
        guard process.terminationReason == .exit, process.terminationStatus == 0 else { throw Failure(status: process.terminationStatus) }
    }
}
