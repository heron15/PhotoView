// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

/// Single keys that work while looking at photos, without holding Command.
enum KeyCommand {
    case next, previous, first, last, up, down
    case zoomIn, zoomOut, fit, actualSize, fill
    case rotateLeft, rotateRight, fullScreen, slideshow, playPause
    case gallery, edit, info, favorite, trash, rename, open, escape

    @MainActor
    init?(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        guard modifiers.isEmpty else { return nil }
        switch event.specialKey {
        case .rightArrow?, .pageDown?: self = .next
        case .leftArrow?, .pageUp?: self = .previous
        case .upArrow?: self = .up
        case .downArrow?: self = .down
        case .home?: self = .first
        case .end?: self = .last
        case .delete?, .deleteForward?, .backspace?: self = .trash
        case .carriageReturn?, .enter?, .newline?: self = .open
        case .f2?: self = .rename
        case .f5?: self = .slideshow
        case .f11?: self = .fullScreen
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case " ": self = .playPause
            case "+", "=": self = .zoomIn
            case "-", "_": self = .zoomOut
            case "0": self = .fit
            case "1": self = .actualSize
            case "2": self = .fill
            case "l": self = .rotateLeft
            case "r": self = .rotateRight
            case "f": self = .fullScreen
            case "g": self = .gallery
            case "e": self = .edit
            case "i": self = .info
            case "s": self = .favorite
            case "\u{1B}": self = .escape
            default: return nil
            }
        }
    }

    /// Rows of the shortcuts window.
    static let help: [(title: String, keys: [(name: String, action: String)])] = [
        ("Browse", [
            ("← →", "Previous or next photo"), ("Home, End", "First or last photo"), ("Swipe left or right", "Previous or next photo"),
            ("G", "Gallery"), ("Space, F5", "Start or pause the slide show"), ("F, F11", "Full screen"), ("Esc", "Go back"),
        ]),
        ("Zoom", [
            ("+ −", "Zoom in or out"), ("0", "Fit the window"), ("1", "Actual size"), ("2", "Fill the window"),
            ("Mouse wheel, pinch", "Zoom at the pointer"), ("Double-click", "Switch between fit and actual size"),
        ]),
        ("Photo", [
            ("E", "Edit"), ("L, R", "Rotate left or right"), ("S", "Favorite"), ("I", "Info"), ("F2", "Rename"), ("Delete", "Move to Trash"), ("⌘Z", "Undo"),
        ]),
    ]
}
