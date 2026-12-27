// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import ImageIO

/// Plays GIF, APNG, animated WebP and HEIC files. Decodes one frame at a time, so long animations stay small in memory.
@MainActor
public final class AnimationPlayer {
    @MainActor private final class Run { var isStopped = false }

    private var run: Run?
    private var frame = 0
    private var url: URL?
    private var onFrame: ((CGImage) -> Void)?

    public init() {}

    public var isPlaying: Bool { run != nil }

    public func play(_ url: URL, onFrame: @escaping (CGImage) -> Void) {
        stop()
        self.url = url
        self.onFrame = onFrame
        frame = 0
        start()
    }

    public func pause() {
        run?.isStopped = true
        run = nil
    }

    public func resume() {
        if run == nil, url != nil { start() }
    }

    public func stop() {
        pause()
        url = nil
        onFrame = nil
    }

    private func start() {
        guard let url else { return }
        let run = Run()
        self.run = run
        let options = [kCGImageAnimationStartIndex: frame] as CFDictionary
        // ImageIO calls back on the main queue.
        CGAnimateImageAtURLWithBlock(url as CFURL, options) { [weak self] index, image, stop in
            MainActor.assumeIsolated {
                guard let self, !run.isStopped else {
                    stop.pointee = true
                    return
                }
                self.frame = index
                self.onFrame?(image)
            }
        }
    }
}
