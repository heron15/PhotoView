// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

struct EditorScreen: View {
    let viewer: ViewerStore
    @Bindable var editor: EditorStore

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            HStack(spacing: 0) {
                ZStack {
                    Color(white: 0.13)
                    EditorCanvas(editor: editor, canvas: viewer.canvas)
                    if !editor.isReady {
                        if let problem = editor.problem {
                            ContentUnavailableView("Cannot edit this photo", systemImage: "photo.badge.exclamationmark", description: Text(problem))
                        } else {
                            ProgressView()
                        }
                    }
                }
                .environment(\.colorScheme, .dark)
                Divider()
                sidebar
            }
        }
        .overlay {
            if editor.isSaving {
                ZStack {
                    Color.black.opacity(0.25)
                    ProgressView("Saving…").padding(24).floatingPanel(in: .rect(cornerRadius: 14))
                }
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button("Cancel") { send(#selector(ViewerWindowController.cancelEditing(_:))) }
            Divider().frame(height: 18)
            Button("Undo", systemImage: "arrow.uturn.backward") { editor.undo() }.disabled(!editor.canUndo).help("Undo (⌘Z)")
            Button("Redo", systemImage: "arrow.uturn.forward") { editor.redo() }.disabled(!editor.canRedo).help("Redo (⇧⌘Z)")
            Button("Reset") { editor.reset() }.disabled(!editor.isChanged).help("Go back to the original photo")
            Spacer()
            Text("\(Int(editor.outputSize.width)) × \(Int(editor.outputSize.height))").monospacedDigit().foregroundStyle(.secondary)
            Spacer()
            compareButton
            Button("Save a Copy…") { send(#selector(ViewerWindowController.savePhotoCopy(_:))) }.disabled(!editor.isReady || editor.isSaving)
            Button("Save") { send(#selector(ViewerWindowController.savePhoto(_:))) }
                .buttonStyle(.borderedProminent)
                .disabled(!editor.isChanged || !editor.isReady || editor.isSaving)
                .help(editor.canReplaceOriginal ? "Replace the photo. The original goes to the Trash. (⌘S)" : "This kind of file is saved as a new copy. (⌘S)")
        }
        .labelStyle(.iconOnly)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private var compareButton: some View {
        Label("Compare", systemImage: "square.split.2x1")
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.primary.opacity(editor.isComparing ? 0.2 : 0.07), in: .capsule)
            .contentShape(.capsule)
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in editor.isComparing = true }.onEnded { _ in editor.isComparing = false })
            .help("Hold to see the original")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { editor.isComparing.toggle() }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(EditorStore.Tab.allCases, id: \.self) { tab in
                    Button { editor.tab = tab } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.symbol).font(.system(size: 15))
                            Text(tab.title).font(.caption2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .foregroundStyle(editor.tab == tab ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .background(.tint.opacity(editor.tab == tab ? 0.13 : 0), in: .rect(cornerRadius: 8))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(editor.tab == tab ? .isSelected : [])
                }
            }
            .padding(8)
            Divider()
            ScrollView {
                Group {
                    switch editor.tab {
                    case .adjust: AdjustPanel(editor: editor)
                    case .filters: FilterPanel(editor: editor)
                    case .crop: CropPanel(editor: editor)
                    case .markup: MarkupPanel(editor: editor)
                    case .background: BackgroundPanel(editor: editor)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .disabled(!editor.isReady)
        }
        .frame(width: 300)
        .background(.background)
    }

    private func send(_ action: Selector) { NSApp.sendAction(action, to: nil, from: nil) }
}

private extension EditorStore.Tab {
    var title: String {
        switch self {
        case .adjust: "Adjust"
        case .filters: "Filters"
        case .crop: "Crop"
        case .markup: "Markup"
        case .background: "Cutout"
        }
    }

    var symbol: String {
        switch self {
        case .adjust: "slider.horizontal.3"
        case .filters: "camera.filters"
        case .crop: "crop.rotate"
        case .markup: "pencil.tip.crop.circle"
        case .background: "person.crop.rectangle"
        }
    }
}
