// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Observation
import PhotoViewCore

/// Choices that stay after the app is closed.
@MainActor
@Observable
final class SettingsStore {
    enum Backdrop: String, CaseIterable { case system, dark, black }
    enum WheelAction: String, CaseIterable { case zoom, browse }

    @ObservationIgnored private let defaults: UserDefaults

    var sort: PhotoSort {
        didSet {
            defaults.set(sort.key.rawValue, forKey: "sortKey")
            defaults.set(sort.isAscending, forKey: "sortAscending")
        }
    }
    var wrapsAround: Bool { didSet { defaults.set(wrapsAround, forKey: "wrapsAround") } }
    var wheelAction: WheelAction { didSet { defaults.set(wheelAction.rawValue, forKey: "wheelAction") } }
    var backdrop: Backdrop { didSet { defaults.set(backdrop.rawValue, forKey: "backdrop") } }
    var showsFilmstrip: Bool { didSet { defaults.set(showsFilmstrip, forKey: "showsFilmstrip") } }
    var showsInfo: Bool { didSet { defaults.set(showsInfo, forKey: "showsInfo") } }
    var slideSeconds: Double { didSet { defaults.set(slideSeconds, forKey: "slideSeconds") } }
    var slideshowShuffles: Bool { didSet { defaults.set(slideshowShuffles, forKey: "slideshowShuffles") } }
    var slideshowRepeats: Bool { didSet { defaults.set(slideshowRepeats, forKey: "slideshowRepeats") } }
    var gallerySize: Double { didSet { defaults.set(gallerySize, forKey: "gallerySize") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            "sortAscending": true, "wrapsAround": true, "showsFilmstrip": true, "slideSeconds": 4.0, "slideshowRepeats": true, "gallerySize": 170.0,
        ])
        sort = PhotoSort(key: defaults.string(forKey: "sortKey").flatMap(PhotoSort.Key.init) ?? .name, isAscending: defaults.bool(forKey: "sortAscending"))
        wrapsAround = defaults.bool(forKey: "wrapsAround")
        wheelAction = defaults.string(forKey: "wheelAction").flatMap(WheelAction.init) ?? .zoom
        backdrop = defaults.string(forKey: "backdrop").flatMap(Backdrop.init) ?? .system
        showsFilmstrip = defaults.bool(forKey: "showsFilmstrip")
        showsInfo = defaults.bool(forKey: "showsInfo")
        slideSeconds = min(max(defaults.double(forKey: "slideSeconds"), 1), 60)
        slideshowShuffles = defaults.bool(forKey: "slideshowShuffles")
        slideshowRepeats = defaults.bool(forKey: "slideshowRepeats")
        gallerySize = min(max(defaults.double(forKey: "gallerySize"), 100), 320)
    }
}
