// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

struct SettingsScreen: View {
    @Bindable var settings: SettingsStore
    let updates: UpdateStore
    let installUpdate: () -> Void
    @State private var ownedCount = 0
    @State private var isClaiming = false
    @State private var message: String?

    var body: some View {
        Form {
            Section("Default photo app") {
                LabeledContent {
                    Button(isClaiming ? "Setting…" : "Make Default") { claim() }.disabled(isClaiming || ownedCount == PhotoFormats.defaultAppTypes.count)
                } label: {
                    Text(ownedCount == PhotoFormats.defaultAppTypes.count ? "Photos open with PhotoView" : "Open photos with PhotoView")
                    Text(message ?? "Double-clicking a photo in Finder opens it here. macOS may ask you to confirm.")
                }
            }
            UpdateSection(updates: updates, install: installUpdate)
            Section("Viewing") {
                Picker("Background", selection: $settings.backdrop) {
                    Text("Like the system").tag(SettingsStore.Backdrop.system)
                    Text("Dark").tag(SettingsStore.Backdrop.dark)
                    Text("Black").tag(SettingsStore.Backdrop.black)
                }
                Picker("Mouse wheel", selection: $settings.wheelAction) {
                    Text("Zooms").tag(SettingsStore.WheelAction.zoom)
                    Text("Changes the photo").tag(SettingsStore.WheelAction.browse)
                }
                Toggle("Start again after the last photo", isOn: $settings.wrapsAround)
                Toggle("Show the filmstrip", isOn: $settings.showsFilmstrip)
            }
            Section("Slide show") {
                LabeledContent("Time per photo") {
                    HStack {
                        Slider(value: $settings.slideSeconds, in: 1...30, step: 1).frame(width: 170)
                        Text("\(Int(settings.slideSeconds)) s").monospacedDigit().frame(width: 36, alignment: .trailing)
                    }
                }
                Toggle("Shuffle", isOn: $settings.slideshowShuffles)
                Toggle("Repeat", isOn: $settings.slideshowRepeats)
            }
        }
        .formStyle(.grouped)
        .frame(width: 470)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { ownedCount = DefaultApp.ownedCount }
    }

    private func claim() {
        guard DefaultApp.isInstalled else {
            message = "First move PhotoView to the Applications folder and open it from there."
            return
        }
        isClaiming = true
        Task {
            let failed = await DefaultApp.claim()
            ownedCount = DefaultApp.ownedCount
            message = failed == 0 ? nil : "\(failed) photo types were not changed."
            isClaiming = false
        }
    }
}
