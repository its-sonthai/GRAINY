import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

/// Applies resolution-normalized sharpening (crisp CCD acuity), delicate vintage optical softening,
/// Fujifilm-inspired local Clarity micro-contrast, and High ISO Noise Reduction smoothing.
enum SharpnessStage {

    static func apply(
        to image: CIImage,
        sharpness: Float,
        clarity: Float = 0.0,
        highISONoiseReduction: Float = 0.0,
        mode: RenderQualityMode
    ) -> CIImage {
        let extent = image.extent
        let shortEdge = Float(min(extent.width, extent.height))
        guard shortEdge > 1 else { return image }

        var current = image

        // 1. High ISO Noise Reduction (positive values smoothly suppress electronic chroma/luma noise)
        if highISONoiseReduction > 0.08 {
            let nr = CIFilter.noiseReduction()
            nr.inputImage = current.clampedToExtent()
            nr.noiseLevel = min(0.06, highISONoiseReduction * 0.045)
            nr.sharpness = max(0.15, 0.55 - highISONoiseReduction * 0.25)
            current = (nr.outputImage ?? current).cropped(to: extent)
        }

        // 2. Local Midtone Clarity (broad-radius unsharp mask for +clarity, gentle haze dissolve for -clarity)
        if abs(clarity) > 0.05 {
            if clarity > 0 {
                let clarityFilter = CIFilter.unsharpMask()
                clarityFilter.inputImage = current.clampedToExtent()
                clarityFilter.radius = max(3.0, 0.012 * shortEdge * mode.thermalBlurMultiplier)
                clarityFilter.intensity = min(clarity * 0.55, 0.75)
                current = (clarityFilter.outputImage ?? current).cropped(to: extent)
            } else {
                let blur = CIFilter.gaussianBlur()
                blur.inputImage = current.clampedToExtent()
                blur.radius = max(1.5, 0.006 * shortEdge * mode.thermalBlurMultiplier)
                let hazy = (blur.outputImage ?? current).cropped(to: extent)

                let dissolve = CIFilter.dissolveTransition()
                dissolve.inputImage = current
                dissolve.targetImage = hazy
                dissolve.time = min(abs(clarity) * 0.28, 0.30)
                current = (dissolve.outputImage ?? current).cropped(to: extent)
            }
        }

        // 3. Fine Edge Sharpness / Micro-Acuity
        guard abs(sharpness) > 0.01 else { return current }

        if sharpness > 0 {
            let unsharp = CIFilter.unsharpMask()
            unsharp.inputImage = current.clampedToExtent()
            unsharp.radius = max(0.8, 0.0018 * shortEdge)
            unsharp.intensity = min(sharpness * 0.85, 1.4)
            return (unsharp.outputImage ?? current).cropped(to: extent)
        } else {
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = current.clampedToExtent()
            blur.radius = max(0.5, 0.0014 * shortEdge * mode.thermalBlurMultiplier)
            let softened = (blur.outputImage ?? current).cropped(to: extent)

            let blend = CIFilter.dissolveTransition()
            blend.inputImage = current
            blend.targetImage = softened
            blend.time = min(abs(sharpness) * 0.45, 0.35)
            return (blend.outputImage ?? current).cropped(to: extent)
        }
    }
}
