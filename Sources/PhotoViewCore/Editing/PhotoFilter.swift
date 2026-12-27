// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreImage
import CoreImage.CIFilterBuiltins

/// One-click looks.
public enum PhotoFilter: String, CaseIterable, Identifiable, Sendable {
    case vivid, warm, cool, chrome, fade, instant, process, transfer, sepia, mono, noir, silver

    public var id: String { rawValue }

    func apply(to image: CIImage, intensity: Double) -> CIImage {
        guard intensity > 0 else { return image }
        let filtered = look(image)
        guard intensity < 1 else { return filtered }
        let mix = CIFilter.mix()
        mix.inputImage = filtered
        mix.backgroundImage = image
        mix.amount = Float(intensity)
        return mix.outputImage ?? filtered
    }

    private func look(_ image: CIImage) -> CIImage {
        switch self {
        case .vivid:
            image.applyingFilter("CIVibrance", parameters: ["inputAmount": 0.7])
                .applyingContrast(1.08, saturation: 1.1)
        case .warm: image.applyingTemperature(1800, tint: 0)
        case .cool: image.applyingTemperature(-1500, tint: 0)
        case .chrome: image.applyingFilter("CIPhotoEffectChrome")
        case .fade: image.applyingFilter("CIPhotoEffectFade")
        case .instant: image.applyingFilter("CIPhotoEffectInstant")
        case .process: image.applyingFilter("CIPhotoEffectProcess")
        case .transfer: image.applyingFilter("CIPhotoEffectTransfer")
        case .sepia: image.applyingFilter("CISepiaTone", parameters: ["inputIntensity": 0.85])
        case .mono: image.applyingFilter("CIPhotoEffectMono")
        case .noir: image.applyingFilter("CIPhotoEffectNoir")
        case .silver: image.applyingFilter("CIPhotoEffectTonal")
        }
    }
}

extension CIImage {
    /// Contrast around the middle gray people see. Core Image works with linear light, where the same step would darken the photo.
    func applyingContrast(_ contrast: Double, saturation: Double) -> CIImage {
        applyingFilter("CILinearToSRGBToneCurve")
            .applyingFilter("CIColorControls", parameters: ["inputContrast": contrast, "inputSaturation": saturation])
            .applyingFilter("CISRGBToneCurveToLinear")
    }

    /// Shifts the white point. Positive values are warmer.
    func applyingTemperature(_ kelvin: Double, tint: Double) -> CIImage {
        applyingFilter("CITemperatureAndTint", parameters: [
            "inputNeutral": CIVector(x: 6500 + kelvin, y: tint),
            "inputTargetNeutral": CIVector(x: 6500, y: 0),
        ])
    }
}
