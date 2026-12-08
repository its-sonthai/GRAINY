import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

/// Applies resolution-normalized sharpening (crisp CCD acuity) or delicate vintage optical softening.
enum SharpnessStage {

    static func apply(
        to image: CIImage,
        sharpness: Float,
        mode: RenderQualityMode
    ) -> CIImage {
        guard abs(sharpness) > 0.01 else { return image }

        let extent = image.extent
        let shortEdge = Float(min(extent.width, extent.height))
        guard shortEdge > 1 else { return image }

        if sharpness > 0 {
            let unsharp = CIFilter.unsharpMask()
            unsharp.inputImage = image.clampedToExtent()
            unsharp.radius = max(0.8, 0.0018 * shortEdge)
            unsharp.intensity = min(sharpness * 0.85, 1.4)
            return (unsharp.outputImage ?? image).cropped(to: extent)
        } else {
            // Subtle negative sharpness for medium-format Soft Portrait / Milk & Cream restraint
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = image.clampedToExtent()
            blur.radius = max(0.5, 0.0014 * shortEdge * mode.thermalBlurMultiplier)
            let softened = (blur.outputImage ?? image).cropped(to: extent)

            let blend = CIFilter.dissolveTransition()
            blend.inputImage = image
            blend.targetImage = softened
            blend.time = min(abs(sharpness) * 0.45, 0.35)
            return (blend.outputImage ?? image).cropped(to: extent)
        }
    }
}
