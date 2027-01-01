import CoreGraphics
import CoreImage
import Foundation
import GrainyCore
import Metal

// MARK: - Byte-Exact Metal Uniform Structs (strictly 4-byte Float / Int32 fields matching GrainyShaders.metal)

struct TechnicalSDRGuardUniforms {
    var inputOriginX: Float
    var inputMaxY: Float
    var outputOriginX: Float
    var outputMaxY: Float
    var hdrHeadroom: Float
}

struct ColorToneUniforms {
    var inputOriginX: Float
    var inputMaxY: Float
    var outputOriginX: Float
    var outputMaxY: Float

    var exposureMultiplier: Float
    var wbGainR: Float
    var wbGainG: Float
    var wbGainB: Float

    var m00: Float; var m01: Float; var m02: Float
    var m10: Float; var m11: Float; var m12: Float
    var m20: Float; var m21: Float; var m22: Float

    var contrast: Float
    var highlightRolloff: Float
    var highlightKnee: Float
    var shadowLift: Float
    var fadeBlackPoint: Float

    var curve0: Float
    var curve1: Float
    var curve2: Float
    var curve3: Float
    var curve4: Float

    var saturation: Float
    var vibrance: Float
    var skinToneProtection: Float
    var shadowTintR: Float
    var shadowTintG: Float
    var shadowTintB: Float
    var highlightTintR: Float
    var highlightTintG: Float
    var highlightTintB: Float

    var highlightTone: Float
    var shadowTone: Float
    var colorChromeStrength: Float
    var colorChromeBlueStrength: Float
    var clarity: Float
    var monochromeWeight: Float
    var sepiaAmount: Float
}

struct HighlightExtractUniforms {
    var inputOriginX: Float
    var inputMaxY: Float
    var outputOriginX: Float
    var outputMaxY: Float
    var threshold: Float
    var kneeSoftness: Float
    var tintR: Float
    var tintG: Float
    var tintB: Float
    var intensity: Float
}

struct GlowCompositeUniforms {
    var baseOriginX: Float
    var baseMaxY: Float
    var glowOriginX: Float
    var glowMaxY: Float
    var outputOriginX: Float
    var outputMaxY: Float
}

struct LUT3DUniforms {
    var inputOriginX: Float
    var inputMaxY: Float
    var outputOriginX: Float
    var outputMaxY: Float
    var lutSize: Float
    var strength: Float
    var domainMinR: Float
    var domainMinG: Float
    var domainMinB: Float
    var domainMaxR: Float
    var domainMaxG: Float
    var domainMaxB: Float
}

struct LensOpticsUniforms {
    var fullOriginX: Float
    var fullOriginY: Float
    var fullWidth: Float
    var fullHeight: Float
    var inputOriginX: Float
    var inputMaxY: Float
    var outputOriginX: Float
    var outputMaxY: Float
    var caMaxShiftPixels: Float
    var edgeSoftness: Float
    var vignetteIntensity: Float
    var vignetteFalloff: Float
    var flashFalloffStrength: Float
    var flashSpecularBoost: Float
    var lightLeakIntensity: Float
    var lightLeakR: Float
    var lightLeakG: Float
    var lightLeakB: Float
    var lightLeakSeed: Float
    var fisheyeMode: Int32
    var barrelDistortion: Float
    var starlightIntensity: Float
}

struct GrainNoiseUniforms {
    var fullOriginX: Float
    var fullOriginY: Float
    var fullWidth: Float
    var fullHeight: Float
    var inputOriginX: Float
    var inputMaxY: Float
    var outputOriginX: Float
    var outputMaxY: Float
    var grainModel: Int32
    var grainIntensity: Float
    var grainCellPixels: Float
    var grainRoughness: Float
    var digitalNoiseIntensity: Float
    var digitalChromaRatio: Float
    var seed: Float
    var dustAmount: Float
    var scratchAmount: Float
    var paperTextureAmount: Float
    var chemicalIrregularity: Float
}

// MARK: - Shared Threadgroup Dispatch Helper

private func dispatchComputeKernel(
    pipeline: any MTLComputePipelineState,
    commandBuffer: any MTLCommandBuffer,
    inputTexture: any MTLTexture,
    outputTexture: any MTLTexture,
    bindUniforms: (any MTLComputeCommandEncoder) -> Void
) {
    guard let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
    encoder.setComputePipelineState(pipeline)
    encoder.setTexture(inputTexture, index: 0)
    encoder.setTexture(outputTexture, index: 1)
    bindUniforms(encoder)

    let w = max(1, pipeline.threadExecutionWidth)
    let h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
    let threadsPerThreadgroup = MTLSize(width: w, height: h, depth: 1)
    let threadgroups = MTLSize(
        width: (outputTexture.width + w - 1) / w,
        height: (outputTexture.height + h - 1) / h,
        depth: 1
    )
    encoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerThreadgroup)
    encoder.endEncoding()
}

// MARK: - Technical Stage A Kernel: Neutral SDR / HDR Headroom Guard

final class TechnicalSDRGuardProcessorKernel: CIImageProcessorKernel {
    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }
    override class var outputFormat: CIFormat { .RGBAh }
    override class var outputIsOpaque: Bool { false }

    override class func roi(forInput input: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        outputRect
    }

    override class func process(
        with inputs: [any CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: any CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inputTexture = input.metalTexture,
              let outputTexture = output.metalTexture,
              let commandBuffer = output.metalCommandBuffer else {
            throw GrainyError.photoCaptureFailed(reason: "Metal GPU texture unavailable for TechnicalSDRGuardProcessorKernel.")
        }

        let headroom = (arguments?["hdrHeadroom"] as? Float) ?? 1.0
        let pipeline = try MetalShaderLibrary.shared.pipeline(for: .technicalSDRGuard, device: commandBuffer.device)
        var uniforms = TechnicalSDRGuardUniforms(
            inputOriginX: Float(input.region.origin.x),
            inputMaxY: Float(input.region.maxY),
            outputOriginX: Float(output.region.origin.x),
            outputMaxY: Float(output.region.maxY),
            hdrHeadroom: headroom
        )

        dispatchComputeKernel(
            pipeline: pipeline,
            commandBuffer: commandBuffer,
            inputTexture: inputTexture,
            outputTexture: outputTexture
        ) { encoder in
            encoder.setBytes(&uniforms, length: MemoryLayout<TechnicalSDRGuardUniforms>.stride, index: 0)
        }
    }
}

// MARK: - CIImageProcessorKernel 1: Color Science, 3x3 Matrix, Shoulder Roll-Off & Tone Curve

final class ColorToneProcessorKernel: CIImageProcessorKernel {
    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }
    override class var outputFormat: CIFormat { .RGBAh }
    override class var outputIsOpaque: Bool { false }

    override class func roi(forInput input: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        outputRect
    }

    override class func process(
        with inputs: [any CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: any CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inputTexture = input.metalTexture,
              let outputTexture = output.metalTexture,
              let commandBuffer = output.metalCommandBuffer,
              let params = arguments?["params"] as? ResolvedSimulationParameters else {
            throw GrainyError.photoCaptureFailed(reason: "Metal GPU texture unavailable for ColorToneProcessorKernel.")
        }

        let pipeline = try MetalShaderLibrary.shared.pipeline(for: .colorTone, device: commandBuffer.device)
        let m = params.colorMatrix
        let c = params.toneCurvePoints

        var uniforms = ColorToneUniforms(
            inputOriginX: Float(input.region.origin.x),
            inputMaxY: Float(input.region.maxY),
            outputOriginX: Float(output.region.origin.x),
            outputMaxY: Float(output.region.maxY),
            exposureMultiplier: pow(2.0, params.exposureEV),
            wbGainR: params.wbGainR,
            wbGainG: params.wbGainG,
            wbGainB: params.wbGainB,
            m00: m[0], m01: m[1], m02: m[2],
            m10: m[3], m11: m[4], m12: m[5],
            m20: m[6], m21: m[7], m22: m[8],
            contrast: params.contrast,
            highlightRolloff: params.highlightRolloff,
            highlightKnee: params.highlightCompressionKnee,
            shadowLift: params.shadowLift,
            fadeBlackPoint: params.fadeBlackPoint,
            curve0: c[0], curve1: c[1], curve2: c[2], curve3: c[3], curve4: c[4],
            saturation: params.saturation,
            vibrance: params.vibrance,
            skinToneProtection: params.skinToneProtection,
            shadowTintR: params.shadowTint.r,
            shadowTintG: params.shadowTint.g,
            shadowTintB: params.shadowTint.b,
            highlightTintR: params.highlightTint.r,
            highlightTintG: params.highlightTint.g,
            highlightTintB: params.highlightTint.b,
            highlightTone: params.highlightTone,
            shadowTone: params.shadowTone,
            colorChromeStrength: params.colorChromeStrength,
            colorChromeBlueStrength: params.colorChromeBlueStrength,
            clarity: params.clarity,
            monochromeWeight: params.monochromeWeight,
            sepiaAmount: params.sepiaAmount
        )

        dispatchComputeKernel(
            pipeline: pipeline,
            commandBuffer: commandBuffer,
            inputTexture: inputTexture,
            outputTexture: outputTexture
        ) { encoder in
            encoder.setBytes(&uniforms, length: MemoryLayout<ColorToneUniforms>.stride, index: 0)
        }
    }
}

// MARK: - CIImageProcessorKernel 1B: 3D .cube LUT Grading

struct LUT3DArgs: Sendable {
    let lutURL: URL
    let strength: Float
}

final class LUT3DProcessorKernel: CIImageProcessorKernel {
    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }
    override class var outputFormat: CIFormat { .RGBAh }
    override class var outputIsOpaque: Bool { false }

    override class func roi(forInput input: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        outputRect
    }

    override class func process(
        with inputs: [any CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: any CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inputTexture = input.metalTexture,
              let outputTexture = output.metalTexture,
              let commandBuffer = output.metalCommandBuffer,
              let args = arguments?["args"] as? LUT3DArgs else {
            throw GrainyError.photoCaptureFailed(reason: "Metal GPU texture unavailable for LUT3DProcessorKernel.")
        }

        let lutEntry = try CubeLUTTextureCache.shared.entry(for: args.lutURL, device: commandBuffer.device)
        let pipeline = try MetalShaderLibrary.shared.pipeline(for: .lut3D, device: commandBuffer.device)

        var uniforms = LUT3DUniforms(
            inputOriginX: Float(input.region.origin.x),
            inputMaxY: Float(input.region.maxY),
            outputOriginX: Float(output.region.origin.x),
            outputMaxY: Float(output.region.maxY),
            lutSize: Float(lutEntry.gridSize),
            strength: args.strength,
            domainMinR: lutEntry.domainMin.x,
            domainMinG: lutEntry.domainMin.y,
            domainMinB: lutEntry.domainMin.z,
            domainMaxR: lutEntry.domainMax.x,
            domainMaxG: lutEntry.domainMax.y,
            domainMaxB: lutEntry.domainMax.z
        )

        guard let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(inputTexture, index: 0)
        encoder.setTexture(lutEntry.texture, index: 1)
        encoder.setTexture(outputTexture, index: 2)
        encoder.setBytes(&uniforms, length: MemoryLayout<LUT3DUniforms>.stride, index: 0)

        let w = max(1, pipeline.threadExecutionWidth)
        let h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
        let threadsPerThreadgroup = MTLSize(width: w, height: h, depth: 1)
        let threadgroups = MTLSize(
            width: (outputTexture.width + w - 1) / w,
            height: (outputTexture.height + h - 1) / h,
            depth: 1
        )
        encoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerThreadgroup)
        encoder.endEncoding()
    }
}

// MARK: - CIImageProcessorKernel 2: Linear Specular Highlight Extraction (Bloom / Halation)

struct HighlightExtractArgs: Sendable {
    let threshold: Float
    let kneeSoftness: Float
    let tintR: Float
    let tintG: Float
    let tintB: Float
    let intensity: Float
}

final class HighlightExtractProcessorKernel: CIImageProcessorKernel {
    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }
    override class var outputFormat: CIFormat { .RGBAh }
    override class var outputIsOpaque: Bool { false }

    override class func roi(forInput input: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        outputRect
    }

    override class func process(
        with inputs: [any CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: any CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inputTexture = input.metalTexture,
              let outputTexture = output.metalTexture,
              let commandBuffer = output.metalCommandBuffer,
              let args = arguments?["args"] as? HighlightExtractArgs else {
            throw GrainyError.photoCaptureFailed(reason: "Metal GPU texture unavailable for HighlightExtractProcessorKernel.")
        }

        let pipeline = try MetalShaderLibrary.shared.pipeline(for: .highlightExtract, device: commandBuffer.device)
        var uniforms = HighlightExtractUniforms(
            inputOriginX: Float(input.region.origin.x),
            inputMaxY: Float(input.region.maxY),
            outputOriginX: Float(output.region.origin.x),
            outputMaxY: Float(output.region.maxY),
            threshold: args.threshold,
            kneeSoftness: args.kneeSoftness,
            tintR: args.tintR,
            tintG: args.tintG,
            tintB: args.tintB,
            intensity: args.intensity
        )

        dispatchComputeKernel(
            pipeline: pipeline,
            commandBuffer: commandBuffer,
            inputTexture: inputTexture,
            outputTexture: outputTexture
        ) { encoder in
            encoder.setBytes(&uniforms, length: MemoryLayout<HighlightExtractUniforms>.stride, index: 0)
        }
    }
}

// MARK: - CIImageProcessorKernel 2B: Highlight-Preserving Glow Composite (Halation / Bloom)

final class GlowCompositeProcessorKernel: CIImageProcessorKernel {
    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }
    override class var outputFormat: CIFormat { .RGBAh }
    override class var outputIsOpaque: Bool { false }

    override class func roi(forInput input: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        outputRect
    }

    override class func process(
        with inputs: [any CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: any CIImageProcessorOutput
    ) throws {
        guard let inputs, inputs.count >= 2,
              let baseTexture = inputs[0].metalTexture,
              let glowTexture = inputs[1].metalTexture,
              let outputTexture = output.metalTexture,
              let commandBuffer = output.metalCommandBuffer else {
            throw GrainyError.photoCaptureFailed(reason: "Metal GPU textures unavailable for GlowCompositeProcessorKernel.")
        }

        let pipeline = try MetalShaderLibrary.shared.pipeline(for: .glowComposite, device: commandBuffer.device)
        var uniforms = GlowCompositeUniforms(
            baseOriginX: Float(inputs[0].region.origin.x),
            baseMaxY: Float(inputs[0].region.maxY),
            glowOriginX: Float(inputs[1].region.origin.x),
            glowMaxY: Float(inputs[1].region.maxY),
            outputOriginX: Float(output.region.origin.x),
            outputMaxY: Float(output.region.maxY)
        )

        guard let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(baseTexture, index: 0)
        encoder.setTexture(glowTexture, index: 1)
        encoder.setTexture(outputTexture, index: 2)
        encoder.setBytes(&uniforms, length: MemoryLayout<GlowCompositeUniforms>.stride, index: 0)

        let w = max(1, pipeline.threadExecutionWidth)
        let h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
        let threadsPerThreadgroup = MTLSize(width: w, height: h, depth: 1)
        let threadgroups = MTLSize(
            width: (outputTexture.width + w - 1) / w,
            height: (outputTexture.height + h - 1) / h,
            depth: 1
        )
        encoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerThreadgroup)
        encoder.endEncoding()
    }
}

// MARK: - CIImageProcessorKernel 3: Lens Optics, Fisheye, Barrel Distortion, CA, Flash Falloff & Vignette

struct LensOpticsArgs: Sendable {
    let fullExtent: CGRect
    let caMaxShiftPixels: Float
    let edgeSoftness: Float
    let vignetteIntensity: Float
    let vignetteFalloff: Float
    let flashFalloffStrength: Float
    let flashSpecularBoost: Float
    let lightLeakIntensity: Float
    let lightLeakTint: RGBVector
    let lightLeakSeed: Float
    let fisheyeMode: Int32
    let barrelDistortion: Float
    let starlightIntensity: Float
}

final class LensOpticsProcessorKernel: CIImageProcessorKernel {
    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }
    override class var outputFormat: CIFormat { .RGBAh }
    override class var outputIsOpaque: Bool { false }

    override class func roi(forInput input: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        guard let args = arguments?["args"] as? LensOpticsArgs else { return outputRect }
        // Fisheye & Brown-Conrady distortion warp UVs globally across the frame, so request fullExtent.
        if args.fisheyeMode > 0 || abs(args.barrelDistortion) > 0.005 {
            return args.fullExtent
        }
        let caMargin = CGFloat(ceil(args.caMaxShiftPixels * 1.5))
        let blurMargin: CGFloat = args.edgeSoftness > 0.01 ? 6.0 : 0.0
        let shortEdge = min(args.fullExtent.width, args.fullExtent.height)
        let starMargin: CGFloat = args.starlightIntensity > 0.01 ? min(max(ceil(shortEdge * 0.04), 6.0), 40.0) : 0.0
        let totalMargin = max(max(caMargin, blurMargin), starMargin)
        return outputRect.insetBy(dx: -totalMargin, dy: -totalMargin).intersection(args.fullExtent)
    }

    override class func process(
        with inputs: [any CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: any CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inputTexture = input.metalTexture,
              let outputTexture = output.metalTexture,
              let commandBuffer = output.metalCommandBuffer,
              let args = arguments?["args"] as? LensOpticsArgs else {
            throw GrainyError.photoCaptureFailed(reason: "Metal GPU texture unavailable for LensOpticsProcessorKernel.")
        }

        let pipeline = try MetalShaderLibrary.shared.pipeline(for: .lensOptics, device: commandBuffer.device)
        var uniforms = LensOpticsUniforms(
            fullOriginX: Float(args.fullExtent.origin.x),
            fullOriginY: Float(args.fullExtent.origin.y),
            fullWidth: Float(args.fullExtent.width),
            fullHeight: Float(args.fullExtent.height),
            inputOriginX: Float(input.region.origin.x),
            inputMaxY: Float(input.region.maxY),
            outputOriginX: Float(output.region.origin.x),
            outputMaxY: Float(output.region.maxY),
            caMaxShiftPixels: args.caMaxShiftPixels,
            edgeSoftness: args.edgeSoftness,
            vignetteIntensity: args.vignetteIntensity,
            vignetteFalloff: args.vignetteFalloff,
            flashFalloffStrength: args.flashFalloffStrength,
            flashSpecularBoost: args.flashSpecularBoost,
            lightLeakIntensity: args.lightLeakIntensity,
            lightLeakR: args.lightLeakTint.r,
            lightLeakG: args.lightLeakTint.g,
            lightLeakB: args.lightLeakTint.b,
            lightLeakSeed: args.lightLeakSeed,
            fisheyeMode: args.fisheyeMode,
            barrelDistortion: args.barrelDistortion,
            starlightIntensity: args.starlightIntensity
        )

        dispatchComputeKernel(
            pipeline: pipeline,
            commandBuffer: commandBuffer,
            inputTexture: inputTexture,
            outputTexture: outputTexture
        ) { encoder in
            encoder.setBytes(&uniforms, length: MemoryLayout<LensOpticsUniforms>.stride, index: 0)
        }
    }
}

// MARK: - CIImageProcessorKernel 4: Silver-Halide Film Grain, CCD Noise & Organic Film Artifacts

struct GrainNoiseArgs: Sendable {
    let fullExtent: CGRect
    let grainModel: TextureProfile.GrainModel
    let grainIntensity: Float
    let grainCellPixels: Float
    let grainRoughness: Float
    let digitalNoiseIntensity: Float
    let digitalChromaRatio: Float
    let seed: Float
    let dustAmount: Float
    let scratchAmount: Float
    let paperTextureAmount: Float
    let chemicalIrregularity: Float
}

final class GrainNoiseProcessorKernel: CIImageProcessorKernel {
    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }
    override class var outputFormat: CIFormat { .RGBAh }
    override class var outputIsOpaque: Bool { false }

    override class func roi(forInput input: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        outputRect
    }

    override class func process(
        with inputs: [any CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: any CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inputTexture = input.metalTexture,
              let outputTexture = output.metalTexture,
              let commandBuffer = output.metalCommandBuffer,
              let args = arguments?["args"] as? GrainNoiseArgs else {
            throw GrainyError.photoCaptureFailed(reason: "Metal GPU texture unavailable for GrainNoiseProcessorKernel.")
        }

        let modelCode: Int32 = switch args.grainModel {
        case .none: 0
        case .silverHalideColor: 1
        case .silverHalideMonochrome: 2
        case .ccdDigitalNoise: 3
        }

        let pipeline = try MetalShaderLibrary.shared.pipeline(for: .grainNoise, device: commandBuffer.device)
        var uniforms = GrainNoiseUniforms(
            fullOriginX: Float(args.fullExtent.origin.x),
            fullOriginY: Float(args.fullExtent.origin.y),
            fullWidth: Float(args.fullExtent.width),
            fullHeight: Float(args.fullExtent.height),
            inputOriginX: Float(input.region.origin.x),
            inputMaxY: Float(input.region.maxY),
            outputOriginX: Float(output.region.origin.x),
            outputMaxY: Float(output.region.maxY),
            grainModel: modelCode,
            grainIntensity: args.grainIntensity,
            grainCellPixels: args.grainCellPixels,
            grainRoughness: args.grainRoughness,
            digitalNoiseIntensity: args.digitalNoiseIntensity,
            digitalChromaRatio: args.digitalChromaRatio,
            seed: args.seed,
            dustAmount: args.dustAmount,
            scratchAmount: args.scratchAmount,
            paperTextureAmount: args.paperTextureAmount,
            chemicalIrregularity: args.chemicalIrregularity
        )

        dispatchComputeKernel(
            pipeline: pipeline,
            commandBuffer: commandBuffer,
            inputTexture: inputTexture,
            outputTexture: outputTexture
        ) { encoder in
            encoder.setBytes(&uniforms, length: MemoryLayout<GrainNoiseUniforms>.stride, index: 0)
        }
    }
}
