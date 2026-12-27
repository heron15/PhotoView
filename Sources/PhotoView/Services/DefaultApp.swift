// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import PhotoViewCore
import UniformTypeIdentifiers

/// Makes PhotoView the app that opens photos in Finder. Only runs when the user asks for it in Settings.
@MainActor
enum DefaultApp {
    /// Photo types that already open with PhotoView.
    static var ownedCount: Int {
        PhotoFormats.defaultAppTypes.count { type in
            NSWorkspace.shared.urlForApplication(toOpen: type).flatMap { Bundle(url: $0)?.bundleIdentifier } == Bundle.main.bundleIdentifier
        }
    }

    static var isInstalled: Bool { Bundle.main.bundlePath.hasPrefix("/Applications/") || Bundle.main.bundlePath.hasPrefix(NSHomeDirectory() + "/Applications/") }

    /// Returns how many types could not be set, such as when the user declines a question from macOS.
    static func claim() async -> Int {
        var failed = 0
        for type in PhotoFormats.defaultAppTypes {
            do { try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type) } catch { failed += 1 }
        }
        return failed
    }
}
