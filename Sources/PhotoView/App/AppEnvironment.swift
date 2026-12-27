// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// What every window shares.
@MainActor
final class AppEnvironment {
    let settings: SettingsStore
    let updates = UpdateStore()
    let thumbnails = ThumbnailStore()
    let loader = PhotoLoader()

    init(settings: SettingsStore = SettingsStore()) { self.settings = settings }
}
