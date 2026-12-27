// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreImage
import CoreImage.CIFilterBuiltins

/// Turns a photo and its edits into a picture. Every size is relative to the photo, so the small preview in the editor
/// matches the full-size file.
public enum EditRenderer {
    static let context = CIContext(options: [.cacheIntermediates: false, .name: "PhotoView"])

    /// What the editor shows. Markup is left out because the editor draws it live.
    /// - Parameter isCropped: false while the user is choosing the crop.
    public static func preview(_ source: CGImage, state: EditState, mask: CGImage?, isCropped: Bool) throws -> CGImage {
        try draw(image(source, state: state, mask: mask, isCropped: isCropped), like: source)
    }

    /// The finished picture, with markup.
    public static func final(_ source: CGImage, state: EditState, mask: CGImage?) throws -> CGImage {
        let result = try draw(image(source, state: state, mask: mask, isCropped: true), like: source)
        let drawn = state.annotations.filter { $0.kind != .pixelate && !$0.isEmpty }
        return drawn.isEmpty ? result : try draw(drawn, on: result, source: source, state: state)
    }

    // MARK: Steps

    private static func image(_ source: CGImage, state: EditState, mask: CGImage?, isCropped: Bool) -> CIImage {
        let turned = state.turnedSize(of: CGSize(width: source.width, height: source.height))
        let longSide = max(turned.width, turned.height)
        var image = background(CIImage(cgImage: source), style: state.background, mask: mask, longSide: longSide)
        image = turn(image, state: state, size: turned)
        image = tone(image, state.adjustments)
        image = detail(image, state.adjustments, longSide: longSide)
        if let filter = state.filter { image = filter.apply(to: image, intensity: state.filterIntensity) }
        image = pixelate(image, state.annotations, size: turned)
        if isCropped, state.crop != EditState.fullCrop {
            let crop = state.cropRect(in: turned)
            // Core Image starts at the bottom left.
            let area = CGRect(x: crop.minX, y: turned.height - crop.maxY, width: crop.width, height: crop.height)
            image = image.cropped(to: area).transformed(by: CGAffineTransform(translationX: -area.minX, y: -area.minY))
        }
        return vignette(image, amount: state.adjustments.vignette)
    }

    private static func background(_ image: CIImage, style: BackdropStyle, mask: CGImage?, longSide: CGFloat) -> CIImage {
        guard style != .original, let mask else { return image }
        var maskImage = CIImage(cgImage: mask, options: [.colorSpace: CGColorSpace(name: CGColorSpace.linearGray)!])
        maskImage = maskImage.transformed(by: CGAffineTransform(
            scaleX: image.extent.width / maskImage.extent.width, y: image.extent.height / maskImage.extent.height
        ))
        let backdrop: CIImage = switch style {
        case .blurred: image.clampedToExtent().applyingGaussianBlur(sigma: longSide * 0.012)
        case .white: CIImage(color: .white)
        case .original, .removed: CIImage(color: .clear)
        }
        let blend = CIFilter.blendWithMask()
        blend.inputImage = image
        blend.backgroundImage = backdrop.cropped(to: image.extent)
        blend.maskImage = maskImage
        return (blend.outputImage ?? image).cropped(to: image.extent)
    }

    private static func turn(_ image: CIImage, state: EditState, size: CGSize) -> CIImage {
        var image = state.isMirrored ? image.oriented(.upMirrored) : image
        switch state.quarterTurns {
        case 1: image = image.oriented(.right)
        case 2: image = image.oriented(.down)
        case 3: image = image.oriented(.left)
        default: break
        }
        guard state.straighten != 0 else { return image }
        let scale = CropGeometry.coverScale(for: size, degrees: state.straighten)
        let transform = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
            .rotated(by: -state.straighten * .pi / 180)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -size.width / 2, y: -size.height / 2)
        return image.clampedToExtent()
            .transformed(by: transform, highQualityDownsample: false)
            .cropped(to: CGRect(origin: .zero, size: size))
    }

    private static func tone(_ image: CIImage, _ settings: Adjustments) -> CIImage {
        var image = image
        if settings.exposure != 0 {
            image = image.applyingFilter("CIExposureAdjust", parameters: ["inputEV": settings.exposure * 2.5])
        }
        if settings.warmth != 0 || settings.tint != 0 {
            image = image.applyingTemperature(settings.warmth * 2500, tint: settings.tint * 80)
        }
        if settings.shadows != 0 || settings.highlights != 0 || settings.brightness != 0 {
            let middle = 0.5 + settings.brightness * 0.18
            image = image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0, y: 0),
                "inputPoint1": CIVector(x: 0.25, y: middle / 2 + settings.shadows * 0.14),
                "inputPoint2": CIVector(x: 0.5, y: middle),
                "inputPoint3": CIVector(x: 0.75, y: (1 + middle) / 2 + settings.highlights * 0.14),
                "inputPoint4": CIVector(x: 1, y: 1),
            ])
        }
        if settings.contrast != 0 || settings.saturation != 0 {
            image = image.applyingContrast(1 + settings.contrast * 0.35, saturation: 1 + settings.saturation)
        }
        if settings.vibrance != 0 {
            image = image.applyingFilter("CIVibrance", parameters: ["inputAmount": settings.vibrance])
        }
        return image
    }

    private static func detail(_ image: CIImage, _ settings: Adjustments, longSide: CGFloat) -> CIImage {
        var result = image
        if settings.noiseReduction > 0 {
            result = result.applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": settings.noiseReduction * 0.08, "inputSharpness": 0.4,
            ])
        }
        if settings.clarity != 0 {
            result = result.clampedToExtent().applyingFilter("CIUnsharpMask", parameters: [
                "inputRadius": longSide * 0.015, "inputIntensity": settings.clarity * 0.7,
            ])
        }
        if settings.sharpness > 0 {
            result = result.clampedToExtent().applyingFilter("CIUnsharpMask", parameters: [
                "inputRadius": max(0.7, longSide * 0.0007), "inputIntensity": settings.sharpness * 1.8,
            ])
        }
        return result.cropped(to: image.extent)
    }

    /// Hides areas under large blocks, sized so that text and faces cannot be made out.
    private static func pixelate(_ image: CIImage, _ annotations: [Annotation], size: CGSize) -> CIImage {
        let areas = annotations.filter { $0.kind == .pixelate && !$0.isEmpty }
        guard !areas.isEmpty else { return image }
        let filter = CIFilter.pixellate()
        // Averaging first means no block shows a single original pixel.
        let block = max(6, max(size.width, size.height) / 55)
        filter.inputImage = image.clampedToExtent().applyingGaussianBlur(sigma: block / 2)
        filter.scale = Float(block)
        filter.center = .zero
        guard let blocks = filter.outputImage else { return image }
        return areas.reduce(image) { result, area in
            let bounds = area.bounds(in: CGRect(origin: .zero, size: size))
            let flipped = CGRect(x: bounds.minX, y: size.height - bounds.maxY, width: bounds.width, height: bounds.height)
            return blocks.cropped(to: flipped.integral.intersection(image.extent)).composited(over: result)
        }
    }

    private static func vignette(_ image: CIImage, amount: Double) -> CIImage {
        guard amount > 0 else { return image }
        let extent = image.extent
        let filter = CIFilter.vignetteEffect()
        filter.inputImage = image
        filter.center = CGPoint(x: extent.midX, y: extent.midY)
        filter.radius = Float(hypot(extent.width, extent.height) / 2 * 0.95)
        filter.intensity = Float(amount)
        filter.falloff = 0.6
        return (filter.outputImage ?? image).cropped(to: extent)
    }

    // MARK: Output

    private static func colorSpace(of image: CGImage) -> CGColorSpace {
        if let space = image.colorSpace, space.model == .rgb, space.supportsOutput { return space }
        return CGColorSpace(name: CGColorSpace.sRGB)!
    }

    private static func draw(_ image: CIImage, like source: CGImage) throws -> CGImage {
        // Keep the finer steps of 16-bit photos.
        let format: CIFormat = source.bitsPerComponent > 8 ? .RGBA16 : .RGBA8
        guard let output = context.createCGImage(image, from: image.extent.integral, format: format, colorSpace: colorSpace(of: source)) else {
            throw PhotoError.cannotWrite("Photo")
        }
        return output
    }

    private static func draw(_ annotations: [Annotation], on image: CGImage, source: CGImage, state: EditState) throws -> CGImage {
        let isDeep = image.bitsPerComponent > 8
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | (isDeep ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: isDeep ? 16 : 8, bytesPerRow: 0,
            space: colorSpace(of: source), bitmapInfo: info
        ) else { throw PhotoError.cannotWrite("Photo") }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.translateBy(x: 0, y: CGFloat(image.height))
        context.scaleBy(x: 1, y: -1)
        let turned = state.turnedSize(of: CGSize(width: source.width, height: source.height))
        let crop = state.cropRect(in: turned)
        AnnotationRenderer.draw(annotations, in: context, frame: CGRect(origin: CGPoint(x: -crop.minX, y: -crop.minY), size: turned))
        guard let output = context.makeImage() else { throw PhotoError.cannotWrite("Photo") }
        return output
    }
}
