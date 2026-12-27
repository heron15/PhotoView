// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import CoreImage
import Vision

/// Finds the main people, animals or objects in a photo, on this Mac.
public enum SubjectMask {
    /// White where the subject is. Same size as `image`. Blocking and slow; call once per photo.
    public static func make(for image: CGImage) throws -> CGImage {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        try handler.perform([request])
        guard let result = request.results?.first, !result.allInstances.isEmpty else { throw PhotoError.noSubject }
        let buffer = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
        let mask = CIImage(cvPixelBuffer: buffer)
        guard let output = EditRenderer.context.createCGImage(mask, from: mask.extent, format: .L8, colorSpace: CGColorSpace(name: CGColorSpace.linearGray)!) else {
            throw PhotoError.noSubject
        }
        return output
    }
}
