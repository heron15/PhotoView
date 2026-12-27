// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreLocation
import Foundation
import ImageIO

/// Details for the Info panel.
public struct PhotoMetadata: Equatable, Sendable {
    public var pixelWidth = 0
    public var pixelHeight = 0
    public var bitDepth: Int?
    public var colorProfile: String?
    public var dotsPerInch: Int?
    public var taken: Date?
    public var camera: String?
    public var lens: String?
    public var aperture: Double?
    public var exposureTime: Double?
    public var iso: Int?
    public var focalLength: Double?
    public var usedFlash: Bool?
    public var software: String?
    public var latitude: Double?
    public var longitude: Double?

    public init() {}

    public var megapixels: Double { Double(pixelWidth * pixelHeight) / 1_000_000 }

    /// "1/250 s", or "2 s" for long exposures.
    public var shutterText: String? {
        guard let exposureTime, exposureTime > 0 else { return nil }
        return exposureTime < 0.4 ? "1/\(Int((1 / exposureTime).rounded())) s" : "\(exposureTime.formatted(.number.precision(.fractionLength(0...1)))) s"
    }

    public static func read(_ url: URL) -> PhotoMetadata {
        var result = PhotoMetadata()
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil) as? [CFString: Any]
        else {
            if let size = try? ImageDecoder.header(of: url).pixelSize {
                result.pixelWidth = Int(size.width)
                result.pixelHeight = Int(size.height)
            }
            return result
        }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]

        let width = int(properties[kCGImagePropertyPixelWidth]) ?? 0
        let height = int(properties[kCGImagePropertyPixelHeight]) ?? 0
        let isTurned = (int(properties[kCGImagePropertyOrientation]) ?? 1) >= 5
        result.pixelWidth = isTurned ? height : width
        result.pixelHeight = isTurned ? width : height
        result.bitDepth = int(properties[kCGImagePropertyDepth])
        result.colorProfile = properties[kCGImagePropertyProfileName] as? String
        result.dotsPerInch = int(properties[kCGImagePropertyDPIWidth])
        result.camera = cameraName(maker: tiff[kCGImagePropertyTIFFMake] as? String, model: tiff[kCGImagePropertyTIFFModel] as? String)
        result.software = tiff[kCGImagePropertyTIFFSoftware] as? String
        result.lens = exif[kCGImagePropertyExifLensModel] as? String
        result.aperture = double(exif[kCGImagePropertyExifFNumber])
        result.exposureTime = double(exif[kCGImagePropertyExifExposureTime])
        result.iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.intValue
        result.focalLength = double(exif[kCGImagePropertyExifFocalLength])
        result.usedFlash = int(exif[kCGImagePropertyExifFlash]).map { $0 & 1 == 1 }
        if let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String ?? tiff[kCGImagePropertyTIFFDateTime] as? String {
            result.taken = date(text)
        }
        if let latitude = double(gps[kCGImagePropertyGPSLatitude]), let longitude = double(gps[kCGImagePropertyGPSLongitude]) {
            let coordinate = CLLocationCoordinate2D(
                latitude: gps[kCGImagePropertyGPSLatitudeRef] as? String == "S" ? -latitude : latitude,
                longitude: gps[kCGImagePropertyGPSLongitudeRef] as? String == "W" ? -longitude : longitude
            )
            if CLLocationCoordinate2DIsValid(coordinate) {
                result.latitude = coordinate.latitude
                result.longitude = coordinate.longitude
            }
        }
        return result
    }

    /// Many cameras repeat the maker in the model, as in "Canon" and "Canon EOS R6".
    static func cameraName(maker: String?, model: String?) -> String? {
        let maker = maker?.trimmingCharacters(in: .whitespaces) ?? ""
        let model = model?.trimmingCharacters(in: .whitespaces) ?? ""
        if model.isEmpty { return maker.isEmpty ? nil : maker }
        let brand = maker.split(separator: " ").first.map(String.init) ?? ""
        return brand.isEmpty || model.localizedCaseInsensitiveContains(brand) ? model : "\(maker) \(model)"
    }

    private static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
    }

    private static func int(_ value: Any?) -> Int? { (value as? NSNumber)?.intValue }
    private static func double(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
}
