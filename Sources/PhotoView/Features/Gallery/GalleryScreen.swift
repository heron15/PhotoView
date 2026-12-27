// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// All photos of the folder, for finding and managing them.
struct GalleryScreen: View {
    let viewer: ViewerStore
    /// Where a Shift-click selection starts.
    @State private var anchor: URL?

    private let spacing: CGFloat = 12

    var body: some View {
        VStack(spacing: 0) {
            FilterBar(viewer: viewer)
            Divider()
            if viewer.sequence.items.isEmpty {
                if viewer.isReading {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView("No matching photos", systemImage: "photo.on.rectangle", description: Text("Change the search or show all photos."))
                }
            } else {
                grid
            }
        }
        .background(.background)
    }

    private var grid: some View {
        let size = viewer.settings.gallerySize
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: size), spacing: spacing)], spacing: spacing) {
                    ForEach(viewer.sequence.items) { item in
                        GalleryCell(item: item, store: viewer.thumbnails, isSelected: viewer.selection.contains(item.url))
                            .onTapGesture(count: 2) { viewer.openFromGallery(item.url) }
                            .simultaneousGesture(TapGesture().onEnded { click(item.url) })
                            .contextMenu { menu(for: item) }
                            .draggable(item.url)
                    }
                }
                .padding(16)
            }
            .onGeometryChange(for: Int.self) { max(1, Int(($0.size.width - 32 + spacing) / (size + spacing))) } action: { viewer.galleryColumns = $0 }
            .onAppear { if let url = viewer.current?.url { proxy.scrollTo(url, anchor: .center) } }
            .onChange(of: viewer.current?.url) { _, url in if let url { proxy.scrollTo(url) } }
        }
        .onTapGesture { viewer.selection = [] }
    }

    private func click(_ url: URL) {
        let modifiers = NSEvent.modifierFlags
        let items = viewer.sequence.items
        if modifiers.contains(.shift), let start = items.firstIndex(where: { $0.url == anchor }), let end = items.firstIndex(where: { $0.url == url }) {
            viewer.selection = Set(items[min(start, end)...max(start, end)].map(\.url))
            return
        }
        anchor = url
        if modifiers.contains(.command) {
            viewer.selection.formSymmetricDifference([url])
        } else {
            viewer.selection = [url]
            viewer.select(url)
        }
    }

    @ViewBuilder private func menu(for item: PhotoItem) -> some View {
        Button("Open") { viewer.openFromGallery(item.url) }
        Divider()
        Button(item.isFavorite ? "Remove from Favorites" : "Add to Favorites") { act(on: item) { viewer.toggleFavorite() } }
        Button("Rename…") { viewer.renaming = item }
        Button("Export…") { act(on: item) { viewer.exporting = viewer.targets } }
        Button("Copy to Folder…") { act(on: item) { NSApp.sendAction(#selector(ViewerWindowController.copyToFolder(_:)), to: nil, from: nil) } }
        Button("Move to Folder…") { act(on: item) { NSApp.sendAction(#selector(ViewerWindowController.moveToFolder(_:)), to: nil, from: nil) } }
        Button("Show in Finder") { act(on: item) { NSWorkspace.shared.activateFileViewerSelecting(viewer.targets) } }
        Divider()
        Button("Move to Trash", role: .destructive) { act(on: item) { viewer.moveToTrash() } }
    }

    /// Like Finder: a right click outside the selection acts on that photo alone.
    private func act(on item: PhotoItem, _ action: () -> Void) {
        if !viewer.selection.contains(item.url) { viewer.selection = [item.url] }
        action()
    }
}

private struct FilterBar: View {
    let viewer: ViewerStore

    var body: some View {
        @Bindable var settings = viewer.settings
        let filter = viewer.sequence.filter
        HStack(spacing: 12) {
            TextField("Search names", text: Binding { filter.text } set: { viewer.setFilter(.init(text: $0, favoritesOnly: filter.favoritesOnly)) })
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 220)
            Toggle("Favorites", systemImage: "star.fill", isOn: Binding { filter.favoritesOnly } set: { viewer.setFilter(.init(text: filter.text, favoritesOnly: $0)) })
                .toggleStyle(.button)
            Spacer()
            SortMenu(viewer: viewer).fixedSize()
            Slider(value: $settings.gallerySize, in: 100...320) { Text("Thumbnail size") } minimumValueLabel: { Image(systemName: "photo").imageScale(.small) } maximumValueLabel: { Image(systemName: "photo").imageScale(.large) }
                .labelsHidden()
                .frame(width: 150)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private struct GalleryCell: View {
    let item: PhotoItem
    let store: ThumbnailStore
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 5) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { Thumbnail(item: item, store: store) }
                .clipShape(.rect(cornerRadius: 8))
                .overlay(alignment: .topTrailing) {
                    if item.isFavorite { Image(systemName: "star.fill").foregroundStyle(.yellow).shadow(radius: 2).padding(7) }
                }
                .padding(4)
                .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3) }
            Text(item.name).font(.caption).lineLimit(1).truncationMode(.middle).foregroundStyle(isSelected ? .primary : .secondary)
        }
        .contentShape(.rect)
        .help(item.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.isFavorite ? "\(item.name), favorite" : item.name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
