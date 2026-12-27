// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Observation
import PhotoViewCore

/// Looks for a newer version on GitHub once a day, and installs it when the user asks for it.
@MainActor
@Observable
final class UpdateStore {
    enum Phase: Equatable {
        case idle, checking, upToDate
        case available(AppRelease)
        /// From 0 to 1. At 1 the download is checked and the app replaced.
        case installing(AppRelease, progress: Double)
        case failed(String)
    }

    /// Where new versions are published, as `owner/name` on GitHub.
    static let repository = "heron15/PhotoView"
    /// Public half of the key that signs every release. A download with another signature is never installed.
    /// The private half stays with the developer, see `scripts/update-key.swift`.
    static let publicKey = "XmEcqOy5288ntVKKA0b/SWBYk4/xs2HfF/ae/KL4W3g="
    private static let interval: TimeInterval = 24 * 3600

    private(set) var phase = Phase.idle
    private(set) var lastCheck: Date? { didSet { defaults.set(lastCheck, forKey: "lastUpdateCheck") } }
    var checksAutomatically: Bool { didSet { defaults.set(checksAutomatically, forKey: "checksForUpdates") } }

    /// Called when a daily check finds a new version.
    @ObservationIgnored var onFound: ((AppRelease) -> Void)?

    @ObservationIgnored private let defaults: UserDefaults
    /// Nil without the app bundle, as with `swift run`. Then there is nothing to replace.
    @ObservationIgnored private let current = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).flatMap(AppVersion.init)
    @ObservationIgnored private let feed = UpdateFeed(repository: UpdateStore.repository)
    @ObservationIgnored private var loop: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: ["checksForUpdates": true])
        checksAutomatically = defaults.bool(forKey: "checksForUpdates")
        lastCheck = defaults.object(forKey: "lastUpdateCheck") as? Date
    }

    var available: AppRelease? {
        switch phase {
        case let .available(release), let .installing(release, _): release
        default: nil
        }
    }

    var isInstalling: Bool { if case .installing = phase { true } else { false } }

    /// Why this copy cannot replace itself, if so. The user then downloads the version by hand.
    var obstacle: String? { UpdateInstaller.obstacle(for: Bundle.main.bundleURL)?.localizedDescription }

    // MARK: Looking

    /// Called once when the app starts. Photos are often looked at for a moment only, so the first check comes soon,
    /// but not while the photo is loading.
    func start() {
        guard current != nil, loop == nil else { return }
        loop = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            while !Task.isCancelled {
                await self?.checkIfDue()
                try? await Task.sleep(for: .seconds(6 * 3600), tolerance: .seconds(1800))
            }
        }
    }

    private func checkIfDue() async {
        guard checksAutomatically, phase == .idle || phase == .upToDate,
              lastCheck.map({ Date.now.timeIntervalSince($0) >= Self.interval }) ?? true else { return }
        await check(isAutomatic: true)
    }

    /// A check the user did not ask for stays quiet when it fails, for example without a network.
    func check(isAutomatic: Bool = false) async {
        guard let current, phase != .checking, available == nil else { return }
        let before = phase
        phase = .checking
        do {
            let release = try await feed.latest()
            lastCheck = .now
            guard let release, release.version > current else {
                phase = .upToDate
                return
            }
            phase = .available(release)
            if isAutomatic { onFound?(release) }
        } catch {
            phase = isAutomatic ? before : .failed(error is UpdateError ? error.localizedDescription : "GitHub could not be reached. Check your internet connection.")
        }
    }

    // MARK: Installing

    /// Downloads the version, checks its signature, replaces the app and opens it again.
    /// - Parameter photo: shown again by the new version.
    func install(reopening photo: @escaping () -> URL?) async {
        guard case let .available(release) = phase, let bundleID = Bundle.main.bundleIdentifier else { return }
        phase = .installing(release, progress: 0)
        let installer = UpdateInstaller(publicKey: Self.publicKey, bundleID: bundleID)
        do {
            try await installer.install(release, over: Bundle.main.bundleURL, current: current) { [weak self] fraction in
                Task { @MainActor in
                    guard let self, self.isInstalling else { return }
                    self.phase = .installing(release, progress: fraction)
                }
            }
            Self.reopen(with: photo())
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Starts the new version as soon as this one has ended.
    private static func reopen(with photo: URL?) {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = [
            "-c", #"pid="$1"; shift; while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open -a "$@""#, "sh",
            String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath,
        ] + [photo?.path].compactMap { $0 }
        try? process.run()
        NSApp.terminate(nil)
    }
}
