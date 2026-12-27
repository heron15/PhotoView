// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// Round button on top of a photo.
struct OverlayButton: View {
    let title: String
    let symbol: String
    var size: CGFloat = 30
    var isOn = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(width: size, height: size)
                .background(.primary.opacity(isHovered ? 0.14 : 0), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

extension View {
    /// See-through panel that stays readable on any photo.
    func floatingPanel(in shape: some InsettableShape = .capsule) -> some View {
        background(.regularMaterial, in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.1)) }
            .shadow(color: .black.opacity(0.2), radius: 10, y: 3)
    }
}

struct NoticeView: View {
    let notice: Notice
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if notice.isProblem { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
            Text(notice.text).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            if let title = notice.actionTitle, let action = notice.action {
                Button(title) {
                    dismiss()
                    action()
                }
                .buttonStyle(.link)
                .fontWeight(.semibold)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .frame(maxWidth: 520)
        .fixedSize(horizontal: true, vertical: true)
        .floatingPanel(in: .rect(cornerRadius: 18))
        .task(id: notice.id) {
            try? await Task.sleep(for: .seconds(notice.isProblem || notice.action != nil ? 6 : 2.5))
            if !Task.isCancelled { dismiss() }
        }
        .accessibilityAddTraits(.isStaticText)
    }
}

/// Picture of a photo in lists. Loads when it appears and stops waiting when it scrolls away.
struct Thumbnail: View {
    let item: PhotoItem
    let store: ThumbnailStore
    var fills = true
    @State private var image: CGImage?
    @State private var hasFailed = false

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.medium).aspectRatio(contentMode: fills ? .fill : .fit)
            } else {
                Rectangle().fill(.quaternary.opacity(0.5))
                if hasFailed { Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary) }
            }
        }
        .task(id: item.cacheKey) {
            image = store.cached(item)
            guard image == nil else { return }
            image = await store.thumbnail(item)
            hasFailed = image == nil && !Task.isCancelled
        }
    }
}
