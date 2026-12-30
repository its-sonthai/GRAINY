import CoreGraphics
import CoreImage
import Foundation
import GrainyCore
import ImageIO
import UniformTypeIdentifiers
import os

/// Objective sensitometric measurements extracted from a rendered Display P3 image.
public struct ImageCalibrationMetrics: Sendable, Equatable {
    public let meanR: Double
    public let meanG: Double
    public let meanB: Double
    public let centerLuminance: Double
    public let cornerLuminance: Double
    public let shadowP05Luminance: Double
    public let highlightP95Luminance: Double
    public let midtoneNoiseStdDev: Double
    public let edgeSharpnessEnergy: Double

    /// Ratio of corner brightness to center brightness (lower = stronger optical vignette / flash falloff).
    public var cornerToCenterRatio: Double {
        guard centerLuminance > 0.001 else { return 1.0 }
        return cornerLuminance / centerLuminance
    }

    /// Global tonal contrast spread between 95th percentile highlights and 5th percentile shadows.
    public var tonalContrastSpread: Double {
        highlightP95Luminance - shadowP05Luminance
    }

    /// Warmth balance index (positive = warmer red/amber bias, negative = cooler blue/cyan bias).
    public var warmthIndex: Double {
        meanR - meanB
    }
}

/// GPU-backed preview renderer generating cached JPEG lookbook swatches for camera cards
/// and full side-by-side calibration comparisons using the real CameraSimulationEngine.
public final class CameraPreviewRenderer: Sendable {
    private let engine: CameraSimulationEngine
    private let cacheLock = OSAllocatedUnfairLock<[String: Data]>(initialState: [:])
    private let customScenePhotosLock = OSAllocatedUnfairLock<[CalibrationScenePreset: Data]>(initialState: [:])

    public init(engine: CameraSimulationEngine) {
        self.engine = engine
    }

    /// Registers a real-world photograph (e.g., cached online sample photo) for a lighting scene
    /// so all film stock, camera, simulation, and recipe previews grade real photography on Metal GPU.
    public func setCustomScenePhotoData(_ data: Data, for preset: CalibrationScenePreset) {
        let alreadySame = customScenePhotosLock.withLock { map -> Bool in
            if map[preset]?.count == data.count { return true }
            map[preset] = data
            return false
        }
        if !alreadySame {
            clearCache()
        }
    }

    private func makeSceneCIImage(
        preset: CalibrationScenePreset,
        width: Int,
        height: Int
    ) -> CIImage? {
        if let customData = customScenePhotosLock.withLock({ $0[preset] }),
           let photoCI = Self.decodeAspectFilledCIImage(from: customData, width: width, height: height) {
            return photoCI
        }
        return CalibrationSceneGenerator.makeCIImage(preset: preset, width: width, height: height)
    }

    private static func decodeAspectFilledCIImage(from data: Data, width: Int, height: Int) -> CIImage? {
        guard width > 16, height > 16,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height) * 2
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let ci = CIImage(cgImage: cg)
        let ext = ci.extent
        guard ext.width > 1, ext.height > 1 else { return nil }

        let targetW = CGFloat(width)
        let targetH = CGFloat(height)
        let scale = max(targetW / ext.width, targetH / ext.height)
        let scaledW = ext.width * scale
        let scaledH = ext.height * scale
        let dx = (targetW - scaledW) * 0.5 - ext.origin.x * scale
        let dy = (targetH - scaledH) * 0.5 - ext.origin.y * scale

        let transform = CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
        return ci
            .transformed(by: transform)
            .cropped(to: CGRect(x: 0, y: 0, width: targetW, height: targetH))
    }

    /// Renders an untouched Display P3 JPEG preview of a calibration scene for Before/Original comparison.
    public func renderOriginalSceneData(
        preset: CalibrationScenePreset,
        width: Int = 360,
        height: Int = 270
    ) async -> Data? {
        let key = "original-\(preset.rawValue)-\(width)x\(height)"
        if let cached = cacheLock.withLock({ $0[key] }) {
            return cached
        }

        let engineRef = engine
        let rendered: Data? = await Task.detached(priority: .userInitiated) { [self] in
            autoreleasepool {
                guard let source = self.makeSceneCIImage(
                    preset: preset,
                    width: width,
                    height: height
                ) else {
                    return nil
                }
                return Self.encodePreviewJPEG(source, using: engineRef.ciContext)
            }
        }.value

        if let rendered {
            cacheLock.withLock { $0[key] = rendered }
        }
        return rendered
    }

    /// Renders a live GPU-simulated preview of `profile` on `preset` through CameraSimulationEngine.
    public func renderCameraPreviewData(
        profile: CameraProfile,
        preset: CalibrationScenePreset = .goldenHour,
        width: Int = 360,
        height: Int = 270,
        includeDateStamp: Bool = true
    ) async -> Data? {
        let key = "\(profile.id)-\(preset.rawValue)-\(width)x\(height)-\(includeDateStamp)"
        if let cached = cacheLock.withLock({ $0[key] }) {
            return cached
        }

        let engineRef = engine
        let rendered: Data? = await Task.detached(priority: .userInitiated) { [self] in
            autoreleasepool {
                guard let source = self.makeSceneCIImage(
                    preset: preset,
                    width: width,
                    height: height
                ) else {
                    return nil
                }
                let flashFired = preset.simulatesFlashScene && (profile.flash.defaultMode == .on)
                var simulated = engineRef.renderImage(
                    source,
                    profile: profile,
                    recipe: nil,
                    flashFired: flashFired,
                    mode: .fullResolution,
                    seed: 42.0
                )
                if includeDateStamp, profile.framing.defaultDateStamp != .none {
                    simulated = FramingAndDateStampStage.applyDateStamp(
                        to: simulated,
                        style: profile.framing.defaultDateStamp,
                        date: Date()
                    )
                }
                return Self.encodePreviewJPEG(simulated, using: engineRef.ciContext)
            }
        }.value

        if let rendered {
            cacheLock.withLock { $0[key] = rendered }
        }
        return rendered
    }

    public func clearCache() {
        cacheLock.withLock { $0.removeAll() }
    }

    /// Renders a cached GPU-simulated sample photograph for an independent Film Stock.
    public func renderFilmStockPreviewData(
        stock: FilmStock,
        baseProfile: CameraProfile,
        preset: CalibrationScenePreset = .goldenHour,
        width: Int = 360,
        height: Int = 270
    ) async -> Data? {
        let key = "stock-\(stock.id)-\(preset.rawValue)-\(width)x\(height)"
        if let cached = cacheLock.withLock({ $0[key] }) {
            return cached
        }

        let engineRef = engine
        let rendered: Data? = await Task.detached(priority: .userInitiated) { [self] in
            autoreleasepool {
                guard let source = self.makeSceneCIImage(
                    preset: preset,
                    width: width,
                    height: height
                ) else {
                    return nil
                }
                let simulated = engineRef.renderImage(
                    source,
                    profile: baseProfile,
                    filmStock: stock,
                    recipe: nil,
                    flashFired: false,
                    mode: .fullResolution,
                    seed: 42.0
                )
                return Self.encodePreviewJPEG(simulated, using: engineRef.ciContext)
            }
        }.value

        if let rendered {
            cacheLock.withLock { $0[key] = rendered }
        }
        return rendered
    }

    /// Renders a cached GPU-simulated sample photograph for any Fujifilm-inspired Film Simulation.
    public func renderSimulationPreviewData(
        simulation: FilmSimulationType,
        baseProfile: CameraProfile,
        preset: CalibrationScenePreset = .goldenHour,
        width: Int = 360,
        height: Int = 270
    ) async -> Data? {
        let key = "sim-\(simulation.rawValue)-\(preset.rawValue)-\(width)x\(height)"
        if let cached = cacheLock.withLock({ $0[key] }) {
            return cached
        }

        var recipe = CameraRecipe.baseline(from: baseProfile, name: simulation.displayName)
        recipe.fujifilmSettings = FujifilmRecipeSettings(
            filmSimulation: simulation,
            dynamicRange: .dr200,
            grainStrength: .weak,
            grainSize: .small
        )

        let engineRef = engine
        let recipeCopy = recipe
        let rendered: Data? = await Task.detached(priority: .userInitiated) { [self] in
            autoreleasepool {
                guard let source = self.makeSceneCIImage(
                    preset: preset,
                    width: width,
                    height: height
                ) else {
                    return nil
                }
                let simulated = engineRef.renderImage(
                    source,
                    profile: baseProfile,
                    filmStock: nil,
                    recipe: recipeCopy,
                    flashFired: false,
                    mode: .fullResolution,
                    seed: 42.0
                )
                return Self.encodePreviewJPEG(simulated, using: engineRef.ciContext)
            }
        }.value

        if let rendered {
            cacheLock.withLock { $0[key] = rendered }
        }
        return rendered
    }

    /// Renders a cached GPU-simulated sample photograph for a Built-In or Custom Recipe Card.
    public func renderRecipeCardPreviewData(
        recipe: CameraRecipe,
        baseProfile: CameraProfile,
        preset: CalibrationScenePreset = .goldenHour,
        width: Int = 360,
        height: Int = 270
    ) async -> Data? {
        let key = "recipe-\(recipe.id.uuidString)-\(recipe.updatedAt.timeIntervalSince1970)-\(preset.rawValue)-\(width)x\(height)"
        if let cached = cacheLock.withLock({ $0[key] }) {
            return cached
        }

        let engineRef = engine
        let rendered: Data? = await Task.detached(priority: .userInitiated) { [self] in
            autoreleasepool {
                guard let source = self.makeSceneCIImage(
                    preset: preset,
                    width: width,
                    height: height
                ) else {
                    return nil
                }
                let simulated = engineRef.renderImage(
                    source,
                    profile: baseProfile,
                    filmStock: nil,
                    recipe: recipe,
                    flashFired: false,
                    mode: .fullResolution,
                    seed: 42.0
                )
                return Self.encodePreviewJPEG(simulated, using: engineRef.ciContext)
            }
        }.value

        if let rendered {
            cacheLock.withLock { $0[key] = rendered }
        }
        return rendered
    }

    /// Renders an orientation-normalized 720px proxy JPEG of an imported/Gallery original (or calibration scene)
    /// for instant Before/After comparison inside Camera Lab.
    public func renderLabOriginalData(
        sourceImageData: Data?,
        fallbackPreset: CalibrationScenePreset,
        maxPixels: Int = 720
    ) async -> Data? {
        let engineRef = engine
        let customSceneData = customScenePhotosLock.withLock { $0[fallbackPreset] }
        return await Task.detached(priority: .userInitiated) {
            autoreleasepool {
                guard let proxy = Self.loadLabProxyCIImage(
                    sourceImageData: sourceImageData ?? customSceneData,
                    fallbackPreset: fallbackPreset,
                    maxPixels: maxPixels
                ) else {
                    return nil
                }
                return Self.encodePreviewJPEG(proxy, using: engineRef.ciContext)
            }
        }.value
    }

    /// Renders a fast real-time GPU simulation preview for Camera Lab slider scrubbing
    /// using an ImageIO-subsampled proxy (never decoding 48MP bitmaps on every drag tick).
    public func renderLabPreviewData(
        sourceImageData: Data?,
        fallbackPreset: CalibrationScenePreset,
        profile: CameraProfile,
        recipe: CameraRecipe,
        maxPixels: Int = 720
    ) async -> Data? {
        let engineRef = engine
        let customSceneData = customScenePhotosLock.withLock { $0[fallbackPreset] }
        return await Task.detached(priority: .userInitiated) {
            autoreleasepool {
                guard let proxy = Self.loadLabProxyCIImage(
                    sourceImageData: sourceImageData ?? customSceneData,
                    fallbackPreset: fallbackPreset,
                    maxPixels: maxPixels
                ) else {
                    return nil
                }
                let simulated = engineRef.renderImage(
                    proxy,
                    profile: profile,
                    recipe: recipe,
                    flashFired: false,
                    mode: .livePreview,
                    seed: 42.0
                )
                return Self.encodePreviewJPEG(simulated, using: engineRef.ciContext)
            }
        }.value
    }

    private static func loadLabProxyCIImage(
        sourceImageData: Data?,
        fallbackPreset: CalibrationScenePreset,
        maxPixels: Int
    ) -> CIImage? {
        if let sourceImageData,
           let source = CGImageSourceCreateWithData(sourceImageData as CFData, nil) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels
            ]
            if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                return CIImage(cgImage: cgImage)
            }
        }
        return CalibrationSceneGenerator.makeCIImage(
            preset: fallbackPreset,
            width: maxPixels,
            height: Int(Double(maxPixels) * 0.75)
        )
    }

    /// Computes quantitative tonal, warmth, vignette, grain, and sharpness metrics directly from a CIImage.
    public static func analyzeMetrics(of image: CIImage, using context: CIContext) -> ImageCalibrationMetrics {
        let extent = image.extent.integral
        let width = max(1, Int(extent.width))
        let height = max(1, Int(extent.height))
        var bitmap = [UInt8](repeating: 0, count: width * height * 4)
        let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

        context.render(
            image,
            toBitmap: &bitmap,
            rowBytes: width * 4,
            bounds: extent,
            format: .RGBA8,
            colorSpace: displayP3
        )

        var sumR = 0.0
        var sumG = 0.0
        var sumB = 0.0
        var centerSum = 0.0
        var centerCount = 0
        var cornerSum = 0.0
        var cornerCount = 0
        var lumaGrid = [Double](repeating: 0.0, count: width * height)
        var histogram = [Int](repeating: 0, count: 256)

        for y in 0..<height {
            for x in 0..<width {
                let idx = (y * width + x) * 4
                let r = Double(bitmap[idx]) / 255.0
                let g = Double(bitmap[idx + 1]) / 255.0
                let b = Double(bitmap[idx + 2]) / 255.0
                let luma = 0.22897456 * r + 0.69173852 * g + 0.07928691 * b

                sumR += r
                sumG += g
                sumB += b
                lumaGrid[y * width + x] = luma

                let bin = min(max(Int((luma * 255.0).rounded()), 0), 255)
                histogram[bin] += 1

                let nx = Double(x) / Double(max(1, width - 1))
                let ny = Double(y) / Double(max(1, height - 1))
                if nx >= 0.35 && nx <= 0.65 && ny >= 0.35 && ny <= 0.65 {
                    centerSum += luma
                    centerCount += 1
                } else if (nx <= 0.12 || nx >= 0.88) && (ny <= 0.12 || ny >= 0.88) {
                    cornerSum += luma
                    cornerCount += 1
                }
            }
        }

        let totalPixels = Double(width * height)
        let p05 = percentile(from: histogram, total: width * height, fraction: 0.05)
        let p95 = percentile(from: histogram, total: width * height, fraction: 0.95)

        // Local high-frequency texture energy (grain + edge acuity)
        var midDiffSqSum = 0.0
        var midCount = 0
        var laplacianSum = 0.0
        var lapCount = 0

        if width >= 4 && height >= 4 {
            for y in 1..<(height - 1) {
                for x in 1..<(width - 1) {
                    let c = lumaGrid[y * width + x]
                    let n = lumaGrid[(y - 1) * width + x]
                    let s = lumaGrid[(y + 1) * width + x]
                    let w = lumaGrid[y * width + (x - 1)]
                    let e = lumaGrid[y * width + (x + 1)]
                    let avgNeighbors = (n + s + w + e) * 0.25
                    let lap = abs(c - avgNeighbors)
                    laplacianSum += lap
                    lapCount += 1

                    if c >= 0.25 && c <= 0.75 && lap < 0.08 {
                        midDiffSqSum += lap * lap
                        midCount += 1
                    }
                }
            }
        }

        return ImageCalibrationMetrics(
            meanR: sumR / totalPixels,
            meanG: sumG / totalPixels,
            meanB: sumB / totalPixels,
            centerLuminance: centerCount > 0 ? centerSum / Double(centerCount) : 0,
            cornerLuminance: cornerCount > 0 ? cornerSum / Double(cornerCount) : 0,
            shadowP05Luminance: p05,
            highlightP95Luminance: p95,
            midtoneNoiseStdDev: midCount > 0 ? sqrt(midDiffSqSum / Double(midCount)) : 0,
            edgeSharpnessEnergy: lapCount > 0 ? laplacianSum / Double(lapCount) : 0
        )
    }

    private static func percentile(from histogram: [Int], total: Int, fraction: Double) -> Double {
        let target = Int(Double(total) * fraction)
        var running = 0
        for (bin, count) in histogram.enumerated() {
            running += count
            if running >= target {
                return Double(bin) / 255.0
            }
        }
        return 1.0
    }

    private static func encodePreviewJPEG(_ image: CIImage, using context: CIContext) -> Data? {
        let extent = image.extent.integral
        guard extent.width > 0, extent.height > 0 else { return nil }
        let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let cgImage = context.createCGImage(image, from: extent, format: .RGBA8, colorSpace: displayP3) else {
            return nil
        }
        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutable as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(dest, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutable as Data
    }
}
