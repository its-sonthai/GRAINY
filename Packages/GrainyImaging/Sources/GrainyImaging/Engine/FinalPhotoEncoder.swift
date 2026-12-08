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
        profile: CameraProfile,
        recipe: CameraRecipe?,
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
            metadata[kCGImagePropertyOrientation] = 1
            metadata.removeValue(forKey: kCGImagePropertyPixelWidth)
            metadata.removeValue(forKey: kCGImagePropertyPixelHeight)

            if !preserveLocationMetadata {
                metadata.removeValue(forKey: kCGImagePropertyGPSDictionary)
            }

            var tiff = (metadata[kCGImagePropertyTIFFDictionary] as? [CFString: Any]) ?? [:]
            tiff[kCGImagePropertyTIFFSoftware] = "GRAINY — \(profile.displayName)"
            tiff[kCGImagePropertyTIFFOrientation] = 1
            metadata[kCGImagePropertyTIFFDictionary] = tiff

            var exif = (metadata[kCGImagePropertyExifDictionary] as? [CFString: Any]) ?? [:]
            let recipeNote = recipe.map { " | Recipe: \($0.name)" } ?? ""
            exif[kCGImagePropertyExifUserComment] = "GRAINY \(profile.displayName) (\(profile.experience.filmStockCode))\(recipeNote)"
            metadata[kCGImagePropertyExifDictionary] = exif

            let wantsHEIC = preferredExtension.lowercased() == "heic"
            let supportedTypes = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
            let useHEIC = wantsHEIC && supportedTypes.contains(UTType.heic.identifier)

            let targetUTType = useHEIC ? UTType.heic.identifier : UTType.jpeg.identifier
            let fileExtension = useHEIC ? "heic" : "jpg"

            metadata[kCGImageDestinationLossyCompressionQuality] = useHEIC ? 0.93 : 0.94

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

    private static func extractOriginalMetadata(from data: Data) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let raw = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return [:]
        }
        return raw
    }
}
