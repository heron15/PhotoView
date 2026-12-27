// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// Looks for and installs new versions.
struct UpdateSection: View {
    @Bindable var updates: UpdateStore
    let install: () -> Void

    var body: some View {
        Section("Updates") {
            switch updates.phase {
            case .idle, .checking, .upToDate:
                LabeledContent {
                    Button(updates.phase == .checking ? "Checking…" : "Check Now") { Task { await updates.check() } }.disabled(updates.phase == .checking)
                } label: {
                    Text(updates.phase == .upToDate ? "PhotoView is up to date" : "Look for a new version")
                    if let date = updates.lastCheck { Text("Last checked \(date.formatted(date: .abbreviated, time: .shortened))") }
                }
            case let .available(release):
                availableRow(release)
            case let .installing(release, progress):
                LabeledContent(progress < 1 ? "Downloading \(release.version.description)…" : "Installing…") { ProgressView(value: progress).frame(width: 170) }
            case let .failed(message):
                LabeledContent {
                    Button("Try Again") { Task { await updates.check() } }
                } label: {
                    Text("The update did not work")
                    Text(message)
                }
            }
            Toggle("Look for a new version once a day", isOn: $updates.checksAutomatically)
        }
    }

    @ViewBuilder private func availableRow(_ release: AppRelease) -> some View {
        let installsItself = release.canInstallItself && updates.obstacle == nil
        LabeledContent {
            if installsItself {
                Button("Install and Reopen", action: install).buttonStyle(.borderedProminent)
            } else {
                Link("Download", destination: release.page)
            }
        } label: {
            Text("PhotoView \(release.version.description) is available")
            if release.canInstallItself, let obstacle = updates.obstacle { Text(obstacle) }
            Link("What's new", destination: release.page).font(.caption)
        }
    }
}
