import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import GrainyCore

/// Computes optical diffusion bloom and authentic red-orange film-base halation
/// using a downsampled linear-light Gaussian pyramid for 60fps efficiency and resolution invariance.
enum HalationAndBloomStage {

    static func apply(
        to image: CIImage,
        params: ResolvedSimulationParameters,
        mode: RenderQualityMode
    ) throws -> CIImage {
        let extent = image.extent
        let shortEdge = Float(min(extent.width, extent.height))
        guard shortEdge > 1 else { return image }

        let thermalScale = mode.thermalBlurMultiplier
        var result = image

        // 1. Film-base red-orange Halation (neutral silver on monochrome stocks so B&W stays pure monochrome)
        if params.halationIntensity > 0.005, params.halationRadiusRatio > 0.0001 {
            let halationRadiusPx = params.halationRadiusRatio * shortEdge * thermalScale
            if halationRadiusPx >= 0.5 {
                let halationTint: (r: Float, g: Float, b: Float) = if params.monochromeWeight > 0.5 {
                    params.sepiaAmount > 0.1
                        ? (r: 1.0, g: 0.90, b: 0.74)
                        : (r: 1.0, g: 1.0, b: 1.0)
                } else {
                    (r: 1.0, g: 0.26, b: 0.07)
                }
                let glow = try buildGlowLayer(
                    source: image,
                    extent: extent,
                    threshold: params.halationThreshold,
                    kneeSoftness: 0.14,
                    tint: halationTint,
                    intensity: params.halationIntensity * 0.95,
                    radiusPx: halationRadiusPx,
                    pyramidScale: mode.blurPyramidScale
                )
                result = addLinear(glow, over: result, extent: extent)
            }
        }

        // 2. Optical Diffusion / Pro-Mist Bloom (soft luminous highlight veil)
        if params.bloomIntensity > 0.005, params.bloomRadiusRatio > 0.0001 {
            let bloomRadiusPx = params.bloomRadiusRatio * shortEdge * thermalScale
            if bloomRadiusPx >= 0.5 {
                let glow = try buildGlowLayer(
                    source: image,
                    extent: extent,
                    threshold: params.bloomThreshold,
                    kneeSoftness: 0.22,
                    tint: (r: 1.0, g: 0.98, b: 0.95),
                    intensity: params.bloomIntensity * 0.55,
                    radiusPx: bloomRadiusPx,
                    pyramidScale: mode.blurPyramidScale
                )
                result = addLinear(glow, over: result, extent: extent)
            }
        }

        return result
    }

    private static func buildGlowLayer(
        source: CIImage,
        extent: CGRect,
        threshold: Float,
        kneeSoftness: Float,
        tint: (r: Float, g: Float, b: Float),
        intensity: Float,
        radiusPx: Float,
        pyramidScale: CGFloat
    ) throws -> CIImage {
        let downscale = min(max(pyramidScale, 0.15), 1.0)
        let smallImage = source.transformed(by: CGAffineTransform(scaleX: downscale, y: downscale))
        let smallExtent = smallImage.extent.integral

        let extractArgs = HighlightExtractArgs(
            threshold: threshold,
            kneeSoftness: kneeSoftness,
            tintR: tint.r,
            tintG: tint.g,
            tintB: tint.b,
            intensity: intensity
        )

        let extracted = try HighlightExtractProcessorKernel.apply(
            withExtent: smallExtent,
            inputs: [smallImage],
            arguments: ["args": extractArgs]
        )

        let blurFilter = CIFilter.gaussianBlur()
        blurFilter.inputImage = extracted.clampedToExtent()
        blurFilter.radius = max(0.5, radiusPx * Float(downscale))
        let blurred = (blurFilter.outputImage ?? extracted).cropped(to: smallExtent)

        let invScale = 1.0 / downscale
        return blurred
            .transformed(by: CGAffineTransform(scaleX: invScale, y: invScale))
            .cropped(to: extent)
    }

    private static func addLinear(_ glow: CIImage, over base: CIImage, extent: CGRect) -> CIImage {
        if let composited = try? GlowCompositeProcessorKernel.apply(
            withExtent: extent,
            inputs: [base, glow],
            arguments: nil
        ) {
            return composited.cropped(to: extent)
        }
        let screen = CIFilter.screenBlendMode()
        screen.inputImage = glow
        screen.backgroundImage = base
        return (screen.outputImage ?? base).cropped(to: extent)
    }
}
