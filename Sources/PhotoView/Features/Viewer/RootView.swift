// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// Everything inside one window.
struct RootView: View {
    @Bindable var viewer: ViewerStore
    @State private var isDropTarget = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if let notice = viewer.notice {
                    NoticeView(notice: notice) { if viewer.notice?.id == notice.id { viewer.notice = nil } }
                        .padding(.bottom, viewer.mode == .photo && !viewer.isEditing ? 130 : 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: viewer.notice?.id)
            .overlay {
                if isDropTarget { RoundedRectangle(cornerRadius: 12).strokeBorder(.tint, lineWidth: 4).padding(6).allowsHitTesting(false) }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard !viewer.isEditing, !urls.isEmpty else { return false }
                (NSApp.delegate as? AppDelegate)?.open(urls)
                return true
            } isTargeted: { isDropTarget = $0 && !viewer.isEditing }
            .navigationTitle(title)
            .navigationSubtitle(subtitle)
            .toolbar { ViewerToolbar(viewer: viewer) }
            .modifier(ViewerSheets(viewer: viewer))
    }

    @ViewBuilder private var content: some View {
        if let editor = viewer.editor {
            EditorScreen(viewer: viewer, editor: editor)
        } else if viewer.isEmpty {
            WelcomeScreen(problem: viewer.problem)
        } else if viewer.mode == .gallery {
            GalleryScreen(viewer: viewer)
        } else {
            ViewerScreen(viewer: viewer)
        }
    }

    private var title: String {
        if viewer.mode == .gallery, !viewer.isEditing { return viewer.folder?.lastPathComponent ?? "Photos" }
        return viewer.current?.name ?? "PhotoView"
    }

    private var subtitle: String {
        guard !viewer.isEditing else { return "Editing" }
        let count = viewer.sequence.items.count
        if viewer.mode == .gallery { return viewer.selection.count > 1 ? "\(viewer.selection.count) of \(count) selected" : "\(count) photos" }
        return viewer.sequence.index.map { "\($0 + 1) of \(count)" } ?? ""
    }
}

private struct ViewerSheets: ViewModifier {
    @Bindable var viewer: ViewerStore
    @State private var newName = ""

    func body(content: Content) -> some View {
        content
            .alert("Rename Photo", isPresented: Binding { viewer.renaming != nil } set: { if !$0 { viewer.renaming = nil } }, presenting: viewer.renaming) { item in
                TextField("Name", text: $newName)
                Button("Rename") { viewer.rename(item, to: newName) }
                Button("Cancel", role: .cancel) {}
            }
            .onChange(of: viewer.renaming) { _, item in
                if let item { newName = item.url.deletingPathExtension().lastPathComponent }
            }
            .sheet(isPresented: Binding { viewer.exporting != nil } set: { if !$0 { viewer.exporting = nil } }) {
                if let urls = viewer.exporting { ExportSheet(urls: urls) }
            }
            .sheet(isPresented: $viewer.showsShortcuts) { ShortcutsSheet() }
    }
}

private struct ViewerToolbar: ToolbarContent {
    let viewer: ViewerStore

    var body: some ToolbarContent {
        if !viewer.isEditing, !viewer.isEmpty {
            ToolbarItem(placement: .navigation) {
                Button(viewer.mode == .gallery ? "Photo" : "Gallery", systemImage: viewer.mode == .gallery ? "photo" : "square.grid.2x2") {
                    viewer.setMode(viewer.mode == .gallery ? .photo : .gallery)
                }
                .help(viewer.mode == .gallery ? "Back to the photo (G)" : "See all photos (G)")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                let isFavorite = viewer.current?.isFavorite == true
                Button("Edit", systemImage: "slider.horizontal.3") { viewer.startEditing() }
                    .help("Edit (E)")
                    .disabled(viewer.mode == .gallery || viewer.shown == nil)
                Button("Favorite", systemImage: isFavorite ? "star.fill" : "star") { viewer.toggleFavorite() }
                    .help(isFavorite ? "Remove from favorites (S)" : "Add to favorites (S)")
                ShareLink(items: viewer.targets).help("Share")
                Button("Move to Trash", systemImage: "trash") { viewer.moveToTrash() }
                    .help("Move to Trash (Delete)")
                Button("Info", systemImage: "info.circle") { viewer.settings.showsInfo.toggle() }
                    .help("Info (I)")
                    .disabled(viewer.mode == .gallery)
            }
        }
        // Also without a photo, so that settings and updates can always be found.
        if !viewer.isEditing {
            ToolbarItem(placement: .primaryAction) { MoreMenu(viewer: viewer) }
        }
    }
}

private struct MoreMenu: View {
    let viewer: ViewerStore

    var body: some View {
        Menu("More", systemImage: "ellipsis.circle") {
            if !viewer.isEmpty {
                photoItems
                Divider()
            }
            Button("Settings…") { send(#selector(AppDelegate.showSettings(_:))) }
            Button("Check for Updates…") { send(#selector(AppDelegate.checkForUpdates(_:))) }
        }
        .help("More")
    }

    @ViewBuilder private var photoItems: some View {
        Button("Export…") { viewer.exporting = viewer.targets }
        Button("Print…") { send(#selector(ViewerWindowController.printPhoto(_:))) }
        Button("Copy Text in Photo") { viewer.copyText() }
        Divider()
        Button("Rename…") { send(#selector(ViewerWindowController.renamePhoto(_:))) }
        Button("Copy to Folder…") { send(#selector(ViewerWindowController.copyToFolder(_:))) }
        Button("Move to Folder…") { send(#selector(ViewerWindowController.moveToFolder(_:))) }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(viewer.targets) }
        Button("Set as Desktop Picture") { send(#selector(ViewerWindowController.setDesktopPicture(_:))) }
        if let url = viewer.current?.url {
            Menu("Open With") {
                ForEach(PhotoSharing.otherApps(for: url), id: \.self) { app in
                    Button(PhotoSharing.name(of: app)) { PhotoSharing.open(viewer.targets, with: app) }
                }
            }
        }
        Divider()
        SortMenu(viewer: viewer)
    }

    private func send(_ action: Selector) { NSApp.sendAction(action, to: nil, from: nil) }
}

struct SortMenu: View {
    let viewer: ViewerStore

    var body: some View {
        let sort = viewer.sequence.sort
        Menu("Sort By", systemImage: "arrow.up.arrow.down") {
            Picker("Sort By", selection: Binding { sort.key } set: { viewer.setSort(PhotoSort(key: $0, isAscending: sort.isAscending)) }) {
                Text("Name").tag(PhotoSort.Key.name)
                Text("Date Changed").tag(PhotoSort.Key.modified)
                Text("Date Created").tag(PhotoSort.Key.created)
                Text("Size").tag(PhotoSort.Key.size)
            }
            Picker("Order", selection: Binding { sort.isAscending } set: { viewer.setSort(PhotoSort(key: sort.key, isAscending: $0)) }) {
                Text(sort.key == .name ? "A to Z" : sort.key == .size ? "Smallest First" : "Oldest First").tag(true)
                Text(sort.key == .name ? "Z to A" : sort.key == .size ? "Largest First" : "Newest First").tag(false)
            }
        }
        .pickerStyle(.inline)
    }
}

private struct WelcomeScreen: View {
    let problem: String?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 54, weight: .light)).foregroundStyle(.secondary)
            Text("Open a photo or a folder").font(.title2.weight(.semibold))
            Text(problem ?? "Drop it here, or choose one. The arrow keys move through the rest of the folder.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            Button("Open…") { NSApp.sendAction(#selector(AppDelegate.openDocument(_:)), to: nil, from: nil) }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
        }
        .padding(40)
    }
}

private struct ShortcutsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Keyboard Shortcuts").font(.title2.weight(.semibold))
            ForEach(KeyCommand.help, id: \.title) { section in
                VStack(alignment: .leading, spacing: 6) {
                    Text(section.title).font(.headline)
                    Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 4) {
                        ForEach(section.keys, id: \.name) { key in
                            GridRow {
                                Text(key.name).fontWeight(.medium).frame(width: 150, alignment: .leading)
                                Text(key.action).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 440)
    }
}
