// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import PhotoViewCore
import SwiftUI

/// Slider with a name and a number. Double-click the name to go back to zero.
struct EditSlider: View {
    let title: String
    let value: Double
    var range: ClosedRange<Double> = -1...1
    var format: (Double) -> String = { "\(Int(($0 * 100).rounded()))" }
    let onChange: (Double) -> Void

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(title).onTapGesture(count: 2) { onChange(0) }.help("Double-click to reset")
                Spacer()
                Text(format(value)).monospacedDigit().foregroundStyle(value == 0 ? .tertiary : .secondary)
            }
            .font(.callout)
            Slider(value: Binding { value } set: { onChange(snapped($0)) }, in: range).controlSize(.small).accessibilityLabel(title)
        }
    }

    /// Makes "no change" easy to hit in the middle of a slider.
    private func snapped(_ value: Double) -> Double {
        range.lowerBound < 0 && abs(value) < (range.upperBound - range.lowerBound) * 0.012 ? 0 : value
    }
}

struct AdjustPanel: View {
    let editor: EditorStore

    private typealias Setting = (title: String, path: WritableKeyPath<Adjustments, Double>, isOneSided: Bool)

    private var sections: [(title: String, settings: [Setting])] {
        [
            ("Light", [
                ("Exposure", \.exposure, false), ("Brightness", \.brightness, false), ("Contrast", \.contrast, false),
                ("Highlights", \.highlights, false), ("Shadows", \.shadows, false),
            ]),
            ("Color", [("Saturation", \.saturation, false), ("Vibrance", \.vibrance, false), ("Warmth", \.warmth, false), ("Tint", \.tint, false)]),
            ("Detail", [("Sharpness", \.sharpness, true), ("Clarity", \.clarity, false), ("Reduce noise", \.noiseReduction, true), ("Vignette", \.vignette, true)]),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button { editor.enhance() } label: { Label("Auto Enhance", systemImage: "wand.and.stars").frame(maxWidth: .infinity) }.controlSize(.large)
            ForEach(sections, id: \.title) { section in
                VStack(alignment: .leading, spacing: 10) {
                    Text(section.title).font(.headline)
                    ForEach(section.settings, id: \.title) { setting in
                        EditSlider(title: setting.title, value: editor.state.adjustments[keyPath: setting.path], range: setting.isOneSided ? 0...1 : -1...1) { value in
                            editor.change(kind: setting.title) { $0.adjustments[keyPath: setting.path] = value }
                        }
                    }
                }
            }
        }
    }
}

struct FilterPanel: View {
    let editor: EditorStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                cell(nil, title: "Original", image: editor.original)
                ForEach(PhotoFilter.allCases) { cell($0, title: $0.rawValue.capitalized, image: editor.filterPreviews[$0]) }
            }
            if editor.state.filter != nil {
                EditSlider(title: "Strength", value: editor.state.filterIntensity, range: 0...1) { value in
                    editor.change(kind: "strength") { $0.filterIntensity = value }
                }
            }
        }
    }

    private func cell(_ filter: PhotoFilter?, title: String, image: CGImage?) -> some View {
        let isSelected = editor.state.filter == filter
        return Button {
            editor.change {
                $0.filter = filter
                $0.filterIntensity = 1
            }
        } label: {
            VStack(spacing: 4) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let image { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill) } else { Rectangle().fill(.quaternary) }
                    }
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3) }
                Text(title).font(.caption).foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct CropPanel: View {
    let editor: EditorStore

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 8) {
                button("Rotate left", "rotate.left") { editor.turn(clockwise: false) }
                button("Rotate right", "rotate.right") { editor.turn(clockwise: true) }
                button("Flip left to right", "arrow.left.and.right.righttriangle.left.righttriangle.right") { editor.change { $0.flipHorizontally() } }
                button("Flip top to bottom", "arrow.up.and.down.righttriangle.up.righttriangle.down") { editor.change { $0.flipVertically() } }
            }
            EditSlider(title: "Straighten", value: editor.state.straighten, range: -45...45, format: { "\($0.formatted(.number.precision(.fractionLength(1))))°" }) { value in
                editor.change(kind: "straighten") { $0.straighten = value }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Shape").font(.headline)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(CropRatio.allCases) { ratio in
                        Button { editor.setRatio(ratio) } label: {
                            Text(ratio.title)
                                .font(.callout)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(.tint.opacity(editor.ratio == ratio ? 0.2 : 0), in: .rect(cornerRadius: 7))
                                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 7))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(editor.ratio == ratio ? .isSelected : [])
                    }
                }
            }
            Button("Reset Crop") {
                editor.setRatio(.free)
                editor.change { $0.resetGeometry() }
            }
        }
    }

    private func button(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(maxWidth: .infinity, minHeight: 22) }.help(title).accessibilityLabel(title)
    }
}

private extension CropRatio {
    var title: String {
        switch self {
        case .free: "Free"
        case .original: "Original"
        case .square: "Square"
        case .fourThree: "4:3"
        case .threeTwo: "3:2"
        case .sixteenNine: "16:9"
        case .fiveFour: "5:4"
        case .threeFour: "3:4"
        case .twoThree: "2:3"
        case .nineSixteen: "9:16"
        case .fourFive: "4:5"
        }
    }
}

struct MarkupPanel: View {
    let editor: EditorStore
    @FocusState private var isTextFocused: Bool

    private static let colors: [MarkupColor] = [
        MarkupColor(red: 0.95, green: 0.2, blue: 0.2), MarkupColor(red: 1, green: 0.6, blue: 0), MarkupColor(red: 1, green: 0.85, blue: 0.1),
        MarkupColor(red: 0.2, green: 0.75, blue: 0.35), MarkupColor(red: 0.1, green: 0.5, blue: 1), MarkupColor(red: 0.6, green: 0.3, blue: 0.9),
        MarkupColor(red: 0, green: 0, blue: 0), MarkupColor(red: 1, green: 1, blue: 1),
    ]

    private let tools: [(title: String, symbol: String, tool: EditorStore.Tool)] = [
        ("Select and move", "cursorarrow", .select), ("Pen", "pencil.tip", .draw(.pen)), ("Highlighter", "highlighter", .draw(.highlighter)),
        ("Line", "line.diagonal", .draw(.line)), ("Arrow", "arrow.up.right", .draw(.arrow)), ("Rectangle", "rectangle", .draw(.rectangle)),
        ("Ellipse", "circle", .draw(.ellipse)), ("Text", "textformat", .draw(.text)), ("Hide with blocks", "checkerboard.rectangle", .draw(.pixelate)),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(tools, id: \.title) { entry in
                    let isOn = editor.tool == entry.tool
                    Button { editor.tool = entry.tool } label: {
                        Image(systemName: entry.symbol)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                            .background(.tint.opacity(isOn ? 0.18 : 0), in: .rect(cornerRadius: 7))
                            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 7))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help(entry.title)
                    .accessibilityLabel(entry.title)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            if let selected = editor.selected, selected.kind == .text {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Text").font(.headline)
                    TextField("Text", text: Binding { selected.text } set: { text in editor.updateSelected(kind: "text") { $0.text = text } }, axis: .vertical)
                        .lineLimit(1...5)
                        .textFieldStyle(.roundedBorder)
                        .focused($isTextFocused)
                }
                .onAppear { isTextFocused = true }
            }
            if editor.tool != .draw(.pixelate) { style }
            if editor.selected != nil {
                Button("Delete", systemImage: "trash", role: .destructive) { editor.deleteSelected() }
            }
            Text(hint).font(.callout).foregroundStyle(.secondary)
        }
    }

    private var style: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                ForEach(Self.colors, id: \.self) { color in
                    let isOn = editor.color == color
                    Button { editor.setColor(color) } label: {
                        Circle()
                            .fill(Color(red: color.red, green: color.green, blue: color.blue))
                            .overlay { Circle().strokeBorder(.primary.opacity(0.25)) }
                            .padding(3)
                            .overlay { Circle().strokeBorder(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2) }
                            .frame(width: 27, height: 27)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Color")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            EditSlider(title: "Size", value: editor.markupSize, range: 0...1) { editor.setMarkupSize($0) }
            Toggle(editor.selected?.kind == .text || editor.tool == .draw(.text) ? "Background behind text" : "Fill shapes", isOn: Binding { editor.isFilled } set: { editor.setFilled($0) })
        }
    }

    private var hint: String {
        switch editor.tool {
        case .select: "Click something you added to move, change or delete it."
        case .draw(.text): "Click the photo where the text should go."
        case .draw(.pixelate): "Drag over a face, number or address to hide it. It cannot be read back from the saved photo."
        case .draw(.pen), .draw(.highlighter): "Draw on the photo."
        case .draw: "Drag on the photo. Hold Shift for even shapes and straight lines."
        }
    }
}

struct BackgroundPanel: View {
    let editor: EditorStore

    private let styles: [(style: BackdropStyle, title: String, detail: String, symbol: String)] = [
        (.original, "Original", "Keep the background", "photo"),
        (.blurred, "Blur", "Soft background, sharp subject", "camera.aperture"),
        (.white, "White", "For products and documents", "square"),
        (.removed, "Remove", "Transparent, saved as PNG", "checkerboard.rectangle"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(styles, id: \.style) { entry in
                let isOn = editor.state.background == entry.style
                Button { editor.setBackground(entry.style) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: entry.symbol).font(.title3).frame(width: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.title).fontWeight(.medium)
                            Text(entry.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if isOn { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                    .padding(10)
                    .background(.tint.opacity(isOn ? 0.14 : 0), in: .rect(cornerRadius: 9))
                    .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 9))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
            if editor.isFindingSubject {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Finding the subject…").foregroundStyle(.secondary)
                }
                .padding(.top, 6)
            } else if let problem = editor.problem {
                Text(problem).font(.callout).foregroundStyle(.orange).padding(.top, 6)
            }
            Text("People, animals and objects are found on this Mac. The photo is not sent anywhere.").font(.caption).foregroundStyle(.secondary).padding(.top, 6)
        }
        .disabled(editor.isFindingSubject)
    }
}
