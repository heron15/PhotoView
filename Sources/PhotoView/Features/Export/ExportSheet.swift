// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

struct ExportSheet: View {
    @State private var store: ExportStore
    @State private var limitsSize = false
    @State private var maxSide = 2048
    @Environment(\.dismiss) private var dismiss

    init(urls: [URL]) { _store = State(initialValue: ExportStore(urls: urls)) }

    var body: some View {
        VStack(spacing: 0) {
            if store.isRunning || store.isDone { progress } else { form }
            Divider()
            HStack {
                Spacer()
                if store.isDone {
                    if !store.results.isEmpty {
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting(store.results)
                            dismiss()
                        }
                    }
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                } else {
                    Button("Cancel") {
                        store.cancel()
                        dismiss()
                    }
                    .keyboardShortcut(.cancelAction)
                    Button("Export…") { chooseFolder() }.keyboardShortcut(.defaultAction).disabled(store.isRunning || store.urls.isEmpty)
                }
            }
            .padding(16)
        }
        .frame(width: 420)
    }

    private var form: some View {
        Form {
            Section(store.urls.count == 1 ? "Export “\(store.urls[0].lastPathComponent)”" : "Export \(store.urls.count) photos") {
                Picker("Format", selection: $store.options.format) {
                    ForEach(ExportOptions.Format.allCases) { Text($0.rawValue.uppercased()).tag($0) }
                }
                if store.options.format.hasQuality {
                    LabeledContent("Quality") {
                        HStack {
                            Slider(value: $store.options.quality, in: 0.3...1)
                            Text("\(Int(store.options.quality * 100))%").monospacedDigit().frame(width: 44, alignment: .trailing)
                        }
                    }
                }
                Toggle("Make smaller", isOn: $limitsSize)
                if limitsSize {
                    LabeledContent("Longest side") {
                        HStack {
                            TextField("Pixels", value: $maxSide, format: .number.grouping(.never)).labelsHidden().frame(width: 80)
                            Text("pixels").foregroundStyle(.secondary)
                        }
                    }
                }
                Picker("Photo details", selection: $store.options.metadata) {
                    Text("Keep all").tag(MetadataPolicy.all)
                    Text("Remove location").tag(MetadataPolicy.withoutLocation)
                    Text("Remove all").tag(MetadataPolicy.none)
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var progress: some View {
        VStack(spacing: 10) {
            ProgressView(value: Double(store.finished), total: Double(max(1, store.urls.count)))
            Text(store.isDone ? "\(store.results.count) of \(store.urls.count) exported" : "Exporting \(min(store.finished + 1, store.urls.count)) of \(store.urls.count)…")
                .foregroundStyle(.secondary)
            if !store.failures.isEmpty {
                Text("Not exported: \(store.failures.prefix(5).joined(separator: ", "))\(store.failures.count > 5 ? " and more" : "")").font(.callout).foregroundStyle(.red)
            }
        }
        .padding(28)
    }

    private func chooseFolder() {
        store.options.maxSide = limitsSize ? max(16, maxSide) : nil
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        panel.directoryURL = store.urls.first?.deletingLastPathComponent()
        if panel.runModal() == .OK, let folder = panel.url { store.start(in: folder) }
    }
}
