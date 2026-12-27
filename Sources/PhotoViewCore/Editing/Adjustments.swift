// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

/// Light, color and detail settings. Every value runs from -1 to 1 or 0 to 1, with 0 meaning no change.
public struct Adjustments: Equatable, Sendable {
    public var exposure = 0.0
    public var brightness = 0.0
    public var contrast = 0.0
    public var highlights = 0.0
    public var shadows = 0.0
    public var saturation = 0.0
    public var vibrance = 0.0
    public var warmth = 0.0
    public var tint = 0.0
    public var sharpness = 0.0
    public var clarity = 0.0
    public var noiseReduction = 0.0
    public var vignette = 0.0

    public init() {}

    public var isNeutral: Bool { self == Adjustments() }
}

extension Adjustments {
    /// Settings that spread the tones of a photo and lift dull colors, chosen from its histogram.
    /// They are ordinary slider values, so the user can see and change them.
    public static func automatic(for histogram: Histogram) -> Adjustments {
        var result = Adjustments()
        let dark = histogram.percentile(0.02), middle = histogram.percentile(0.5), bright = histogram.percentile(0.98)
        let range = bright - dark
        // An almost flat picture, such as a plain background, has nothing to improve.
        guard range > 0.05 else { return result }

        result.exposure = clamp((0.46 - middle) * 0.7, -0.25, 0.35)
        result.contrast = clamp((0.9 - range) * 0.6, 0, 0.35)
        if dark < 0.04, middle < 0.5 { result.shadows = clamp((0.5 - middle) * 0.8, 0, 0.35) }
        if bright > 0.97 { result.highlights = -0.2 }
        // Black and white photos stay black and white.
        if histogram.colorfulness > 0.02 { result.vibrance = clamp((0.3 - histogram.colorfulness) * 1.2, 0, 0.3) }
        return result
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double { min(max(value, low), high) }
}
