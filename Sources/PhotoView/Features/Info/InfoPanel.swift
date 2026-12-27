// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// File and camera details, read when the panel is open.
struct InfoPanel: View {
    let item: PhotoItem
    let image: CGImage?
    @State private var info: PhotoMetadata?
    @State private var histogram: Histogram?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                section("File") {
                    row("Name", item.name)
                    row("Size", item.byteCount.formatted(.byteCount(style: .file)))
                    row("Created", item.created.formatted(date: .abbreviated, time: .shortened))
                    row("Changed", item.modified.formatted(date: .abbreviated, time: .shortened))
                    row("Folder", item.url.deletingLastPathComponent().path(percentEncoded: false))
                }
                if let info {
                    section("Picture") {
                        row("Dimensions", "\(info.pixelWidth) × \(info.pixelHeight)")
                        row("Resolution", "\(info.megapixels.formatted(.number.precision(.fractionLength(1)))) MP")
                        row("Color", info.colorProfile)
                        row("Depth", info.bitDepth.map { "\($0) bits" })
                        row("Density", info.dotsPerInch.map { "\($0) DPI" })
                    }
                    camera(info)
                    if let latitude = info.latitude, let longitude = info.longitude { place(latitude, longitude) }
                }
                if let histogram {
                    section("Histogram") { HistogramView(histogram: histogram).frame(height: 84) }
                }
            }
            .padding(16)
        }
        .frame(width: 270)
        .background(.background)
        .task(id: item) {
            let url = item.url
            info = await Task.detached { PhotoMetadata.read(url) }.value
        }
        .task(id: image.map(ObjectIdentifier.init)) {
            guard let image else { return }
            // Wait until browsing or an animation settles.
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            let result = await Task.detached { Histogram(image) }.value
            if !Task.isCancelled { histogram = result }
        }
    }

    @ViewBuilder private func camera(_ info: PhotoMetadata) -> some View {
        if info.camera != nil || info.taken != nil || info.aperture != nil || info.software != nil {
            section("Camera") {
                row("Taken", info.taken?.formatted(date: .abbreviated, time: .shortened))
                row("Camera", info.camera)
                row("Lens", info.lens)
                row("Aperture", info.aperture.map { "f/\($0.formatted(.number.precision(.fractionLength(0...1))))" })
                row("Shutter", info.shutterText)
                row("ISO", info.iso.map(String.init))
                row("Focal length", info.focalLength.map { "\($0.formatted(.number.precision(.fractionLength(0...1)))) mm" })
                row("Flash", info.usedFlash.map { $0 ? "On" : "Off" })
                row("Software", info.software)
            }
        }
    }

    private func place(_ latitude: Double, _ longitude: Double) -> some View {
        section("Place") {
            let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(5))
            row("Coordinates", "\(latitude.formatted(format)), \(longitude.formatted(format))")
            Button("Show in Maps") {
                var parts = URLComponents(string: "maps://")
                parts?.queryItems = [URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"), URLQueryItem(name: "q", value: item.name)]
                if let url = parts?.url { NSWorkspace.shared.open(url) }
            }
            .controlSize(.small)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func row(_ title: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).foregroundStyle(.secondary).frame(width: 82, alignment: .leading)
                Text(value).textSelection(.enabled).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.callout)
        }
    }
}

private struct HistogramView: View {
    let histogram: Histogram

    var body: some View {
        Canvas { context, size in
            let channels = [(histogram.red, Color.red), (histogram.green, .green), (histogram.blue, .blue)]
            // One huge spike, such as a white background, must not flatten the rest.
            let levels = channels.flatMap { $0.0[1..<255] }.sorted()
            let top = CGFloat(max(1, levels[levels.count * 99 / 100]))
            for (values, color) in channels {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))
                for (level, count) in values.enumerated() {
                    path.addLine(to: CGPoint(x: CGFloat(level) / 255 * size.width, y: size.height * (1 - min(1, CGFloat(count) / top))))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                context.fill(path, with: .color(color.opacity(0.45)))
            }
        }
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
        .clipShape(.rect(cornerRadius: 6))
        .accessibilityLabel("Histogram")
    }
}
