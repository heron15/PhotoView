// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// One photo with its controls, the filmstrip and the Info panel.
struct ViewerScreen: View {
    let viewer: ViewerStore
    @State private var showsControls = true
    @State private var lastMove = 0

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                stage
                if viewer.settings.showsFilmstrip, !viewer.isFullScreen, viewer.sequence.items.count > 1 {
                    Divider()
                    Filmstrip(viewer: viewer)
                }
            }
            if viewer.settings.showsInfo, !viewer.isFullScreen, let item = viewer.current {
                Divider()
                InfoPanel(item: item, image: viewer.shown?.url == item.url ? viewer.shown?.image : nil)
            }
        }
    }

    /// Controls step aside in full screen when the mouse rests.
    private var hidesControls: Bool { viewer.isFullScreen && !showsControls }

    private var stage: some View {
        ZStack {
            backdrop.ignoresSafeArea()
            PhotoCanvas(viewer: viewer)
            if let problem = viewer.problem {
                ContentUnavailableView("Cannot show this photo", systemImage: "photo.badge.exclamationmark", description: Text(problem))
            } else if viewer.shown == nil {
                ProgressView().controlSize(.small)
            }
            controls
                .opacity(hidesControls ? 0 : 1)
                .animation(.easeOut(duration: 0.25), value: hidesControls)
                .allowsHitTesting(!hidesControls)
        }
        .onContinuousHover { phase in
            if case .active = phase { mouseMoved() }
        }
        .task(id: [lastMove, viewer.isFullScreen ? 1 : 0]) {
            guard viewer.isFullScreen else { return }
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            showsControls = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        .environment(\.colorScheme, viewer.isFullScreen || viewer.settings.backdrop != .system ? .dark : colorScheme)
    }

    @Environment(\.colorScheme) private var colorScheme

    private func mouseMoved() {
        showsControls = true
        if viewer.isFullScreen { lastMove += 1 }
    }

    private var backdrop: Color {
        if viewer.isFullScreen { return .black }
        return switch viewer.settings.backdrop {
        case .system: Color(nsColor: .windowBackgroundColor)
        case .dark: Color(white: 0.13)
        case .black: .black
        }
    }

    private var controls: some View {
        ZStack {
            HStack {
                arrow("Previous photo", "chevron.left", step: -1)
                Spacer()
                arrow("Next photo", "chevron.right", step: 1)
            }
            .padding(.horizontal, 14)
            VStack(spacing: 10) {
                Spacer()
                if viewer.canSaveRotation {
                    HStack(spacing: 12) {
                        Text("Photo rotated")
                        Button("Save") { viewer.saveRotation() }.buttonStyle(.borderedProminent).controlSize(.small)
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 8)
                    .padding(.vertical, 6)
                    .floatingPanel()
                }
                if viewer.shown != nil { ControlBar(viewer: viewer) }
            }
            .padding(.bottom, 14)
        }
    }

    @ViewBuilder private func arrow(_ title: String, _ symbol: String, step: Int) -> some View {
        if viewer.sequence.items.count > 1 {
            OverlayButton(title: title, symbol: symbol, size: 42) { viewer.step(by: step) }
                .floatingPanel(in: .circle)
                .disabled(!viewer.canStep(by: step))
                .opacity(viewer.canStep(by: step) ? 1 : 0.35)
        }
    }
}

private struct ControlBar: View {
    let viewer: ViewerStore

    var body: some View {
        HStack(spacing: 2) {
            OverlayButton(title: "Rotate left (L)", symbol: "rotate.left") { viewer.rotate(clockwise: false) }
            OverlayButton(title: "Rotate right (R)", symbol: "rotate.right") { viewer.rotate(clockwise: true) }
            separator
            OverlayButton(title: "Zoom out (−)", symbol: "minus.magnifyingglass") { viewer.canvas.zoomOut() }
            zoomMenu
            OverlayButton(title: "Zoom in (+)", symbol: "plus.magnifyingglass") { viewer.canvas.zoomIn() }
            separator
            if viewer.shown?.isAnimated == true {
                OverlayButton(title: viewer.isAnimationPaused ? "Play animation" : "Pause animation", symbol: viewer.isAnimationPaused ? "play.circle" : "pause.circle") {
                    viewer.toggleAnimation()
                }
            }
            if viewer.isSlideshowActive {
                OverlayButton(title: viewer.isSlideshowPaused ? "Continue slide show (Space)" : "Pause slide show (Space)", symbol: viewer.isSlideshowPaused ? "play.fill" : "pause.fill", isOn: true) {
                    viewer.pauseSlideshow(!viewer.isSlideshowPaused)
                }
                OverlayButton(title: "Stop slide show (Esc)", symbol: "stop.fill") { viewer.stopSlideshow() }
                slideshowOptions
            } else if viewer.sequence.items.count > 1 {
                OverlayButton(title: "Slide show (Space)", symbol: "play.rectangle") {
                    NSApp.sendAction(#selector(ViewerWindowController.toggleSlideshow(_:)), to: nil, from: nil)
                }
            }
            OverlayButton(title: "Full screen (F)", symbol: viewer.isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
                NSApp.sendAction(#selector(NSWindow.toggleFullScreen(_:)), to: nil, from: nil)
            }
        }
        .padding(5)
        .floatingPanel()
    }

    private var separator: some View { Divider().frame(height: 18).padding(.horizontal, 4) }

    private var zoomMenu: some View {
        Menu {
            Button("Fit") { viewer.canvas.zoomToFit() }
            Button("Fill") { viewer.canvas.zoomToFill() }
            Divider()
            ForEach(CanvasModel.steps, id: \.self) { step in
                Button("\(Int(step * 100))%") { viewer.canvas.zoom(toPercent: step) }
            }
        } label: {
            Text(viewer.shown?.isPlaceholder == true ? "—" : "\(Int((viewer.canvas.percent * 100).rounded()))%").monospacedDigit()
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 52)
        .help("Zoom")
    }

    private var slideshowOptions: some View {
        @Bindable var settings = viewer.settings
        return Menu {
            Picker("Time per Photo", selection: $settings.slideSeconds) {
                ForEach([2.0, 3, 4, 5, 8, 15, 30], id: \.self) { Text("\(Int($0)) seconds").tag($0) }
            }
            .pickerStyle(.inline)
            Toggle("Shuffle", isOn: $settings.slideshowShuffles)
            Toggle("Repeat", isOn: $settings.slideshowRepeats)
        } label: {
            Image(systemName: "gearshape")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 30)
        .help("Slide show options")
        .onChange(of: [settings.slideshowShuffles, settings.slideshowRepeats]) { viewer.startSlideshow() }
        .onChange(of: settings.slideSeconds) { viewer.restartSlideTimer() }
    }
}

private struct Filmstrip: View {
    let viewer: ViewerStore

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 6) {
                    ForEach(viewer.sequence.items) { item in
                        let isCurrent = item.url == viewer.current?.url
                        Button { viewer.select(item.url) } label: {
                            Thumbnail(item: item, store: viewer.thumbnails)
                                .frame(width: 64, height: 64)
                                .clipShape(.rect(cornerRadius: 7))
                                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3) }
                                .opacity(isCurrent ? 1 : 0.75)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .help(item.name)
                        .accessibilityLabel(item.name)
                        .accessibilityAddTraits(isCurrent ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.never)
            .frame(height: 80)
            .onAppear { center(proxy, animated: false) }
            .onChange(of: viewer.current?.url) { center(proxy, animated: true) }
            .onChange(of: viewer.sequence.items.count) { center(proxy, animated: false) }
        }
    }

    private func center(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let url = viewer.current?.url else { return }
        withAnimation(animated ? .snappy(duration: 0.2) : nil) { proxy.scrollTo(url, anchor: .center) }
    }
}
