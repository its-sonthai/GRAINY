import CoreGraphics
import CoreImage
import Foundation
import GrainyCore
import ImageIO
import UniformTypeIdentifiers

/// Encodes final full-resolution rendered CIImages into Display P3 HEIF or JPEG bytes
/// while preserving original EXIF/TIFF/GPS metadata and stamping GRAINY camera provenance.
enum FinalPhotoEncoder {
    struct EncodedOutput: Sendable {
        let data: Data
        let fileExtension: String
        let pixelWidth: Int
        let pixelHeight: Int
    }

    static func encode(
        ciImage: CIImage,
        using ciContext: CIContext,
        originalData: Data,
        preferredExtension: String,
        profile: CameraProfile?,
        recipe: CameraRecipe?,
        isNormalMode: Bool = false,
        preserveLocationMetadata: Bool = true
    ) throws -> EncodedOutput {
        try autoreleasepool {
            let extent = ciImage.extent.integral
            guard extent.width > 0, extent.height > 0 else {
                throw GrainyError.photoCaptureFailed(reason: "Rendered image has invalid zero extent.")
            }

            let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
            guard let cgImage = ciContext.createCGImage(
                ciImage,
                from: extent,
                format: .RGBA8,
                colorSpace: displayP3
            ) else {
                throw GrainyError.photoCaptureFailed(reason: "Failed to rasterize simulated CGImage.")
            }

            var metadata = extractOriginalMetadata(from: originalData)
            // Pixel orientation has already been normalized upright by CIImage(.applyOrientationProperty: true).
            // Strip stale pixel geometry and source color-profile keys so ImageIO writes the authoritative
            // Display P3 ICC profile of the rasterized SDR CGImage without conflicting source tags.
            metadata[kCGImagePropertyOrientation as String] = 1
            metadata.removeValue(forKey: kCGImagePropertyPixelWidth as String)
            metadata.removeValue(forKey: kCGImagePropertyPixelHeight as String)
            metadata.removeValue(forKey: kCGImagePropertyColorModel as String)
            metadata.removeValue(forKey: kCGImagePropertyProfileName as String)
            metadata.removeValue(forKey: kCGImagePropertyDepth as String)
            metadata.removeValue(forKey: kCGImagePropertyHasAlpha as String)

            if !preserveLocationMetadata {
                metadata.removeValue(forKey: kCGImagePropertyGPSDictionary as String)
            }

            let softwareLabel: String = if isNormalMode || profile == nil {
                "GRAINY — Normal (Neutral)"
            } else if let profile {
                "GRAINY — \(profile.displayName)"
            } else {
                "GRAINY"
            }

            var tiff = (metadata[kCGImagePropertyTIFFDictionary as String] as? [String: Any]) ?? [:]
            tiff[kCGImagePropertyTIFFSoftware as String] = softwareLabel
            tiff[kCGImagePropertyTIFFOrientation as String] = 1
            metadata[kCGImagePropertyTIFFDictionary as String] = tiff

            var exif = (metadata[kCGImagePropertyExifDictionary as String] as? [String: Any]) ?? [:]
            if isNormalMode || profile == nil {
                exif[kCGImagePropertyExifUserComment as String] = "GRAINY Normal (Neutral Color-Managed Output)"
            } else if let profile {
                let recipeNote = recipe.map { " | Recipe: \($0.name)" } ?? ""
                exif[kCGImagePropertyExifUserComment as String] = "GRAINY \(profile.displayName) (\(profile.experience.filmStockCode))\(recipeNote)"
            }
            metadata[kCGImagePropertyExifDictionary as String] = exif

            let wantsHEIC = preferredExtension.lowercased() == "heic"
            let supportedTypes = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
            let useHEIC = wantsHEIC && supportedTypes.contains(UTType.heic.identifier)

            let targetUTType = useHEIC ? UTType.heic.identifier : UTType.jpeg.identifier
            let fileExtension = useHEIC ? "heic" : "jpg"

            metadata[kCGImageDestinationLossyCompressionQuality as String] = useHEIC ? 0.93 : 0.94

            let outputData = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                outputData as CFMutableData,
                targetUTType as CFString,
                1,
                nil
            ) else {
                throw GrainyError.photoCaptureFailed(reason: "Unable to create ImageIO destination.")
            }

            CGImageDestinationAddImage(destination, cgImage, metadata as CFDictionary)
            guard CGImageDestinationFinalize(destination) else {
                throw GrainyError.photoCaptureFailed(reason: "Unable to finalize encoded Display P3 image.")
            }

            return EncodedOutput(
                data: outputData as Data,
                fileExtension: fileExtension,
                pixelWidth: cgImage.width,
                pixelHeight: cgImage.height
            )
        }
    }

    private static func extractOriginalMetadata(from data: Data) -> [String: Any] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let raw = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return [:]
        }
        return raw
    }
}
