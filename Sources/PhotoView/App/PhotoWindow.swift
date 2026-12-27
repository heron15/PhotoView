// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

/// Offers keys that no text field or control wanted to the viewer.
final class PhotoWindow: NSWindow {
    var onKey: ((KeyCommand) -> Bool)?

    override func keyDown(with event: NSEvent) {
        if let command = KeyCommand(event), onKey?(command) == true { return }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        _ = onKey?(.escape)
    }
}
