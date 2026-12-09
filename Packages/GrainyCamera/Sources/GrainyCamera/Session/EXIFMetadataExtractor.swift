import Foundation
import GrainyCore
import ImageIO

/// Extracts pixel dimensions and authentic camera EXIF metadata directly from encoded photo bytes via ImageIO.
public enum EXIFMetadataExtractor {
    public struct Result: Sendable {
        public let pixelWidth: Int
        public let pixelHeight: Int
        public let exif: PhotoEXIFSummary

        public init(pixelWidth: Int, pixelHeight: Int, exif: PhotoEXIFSummary) {
            self.pixelWidth = pixelWidth
            self.pixelHeight = pixelHeight
            self.exif = exif
        }
    }

    public static func extract(from imageData: Data, fallbackFlashFired: Bool = false) -> Result {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return Result(
                pixelWidth: 0,
                pixelHeight: 0,
                exif: PhotoEXIFSummary(flashFired: fallbackFlashFired)
            )
        }

        var width = (properties[kCGImagePropertyPixelWidth as String] as? NSNumber)?.intValue ?? 0
        var height = (properties[kCGImagePropertyPixelHeight as String] as? NSNumber)?.intValue ?? 0

        // Swap logical width/height if EXIF orientation indicates 90° or 270° rotation (orientations 5, 6, 7, 8).
        if let orientation = (properties[kCGImagePropertyOrientation as String] as? NSNumber)?.intValue,
           (5...8).contains(orientation) {
            swap(&width, &height)
        }

        let exifDict = properties[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]

        let focal35 = (exifDict[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? NSNumber)?.doubleValue
        let focalRaw = (exifDict[kCGImagePropertyExifFocalLength as String] as? NSNumber)?.doubleValue
        let focalLength = focal35 ?? focalRaw

        let fNumber = (exifDict[kCGImagePropertyExifFNumber as String] as? NSNumber)?.doubleValue

        let isoArray = exifDict[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber]
        let iso = isoArray?.first?.intValue

        let exposureTime = (exifDict[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue
        let shutterDescription = exposureTime.map(formatShutterSpeed)

        let flashBitmask = (exifDict[kCGImagePropertyExifFlash as String] as? NSNumber)?.intValue
        let flashFired: Bool = if let mask = flashBitmask {
            (mask & 0x1) != 0
        } else {
            fallbackFlashFired
        }

        return Result(
            pixelWidth: width,
            pixelHeight: height,
            exif: PhotoEXIFSummary(
                focalLengthMM: focalLength,
                apertureFNumber: fNumber,
                iso: iso,
                shutterSpeedDescription: shutterDescription,
                flashFired: flashFired
            )
        )
    }

    public static func formatShutterSpeed(_ seconds: Double) -> String {
        guard seconds > 0 else { return "—" }
        if seconds >= 0.75 {
            return String(format: "%.1fs", seconds)
        }
        let reciprocal = max(1, Int((1.0 / seconds).rounded()))
        return "1/\(reciprocal)"
    }
}
