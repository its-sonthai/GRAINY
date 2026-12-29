import CoreGraphics
import CoreImage
import Foundation
import GrainyCore
import ImageIO
import OSLog

/// Technical metadata extracted directly from encoded still capture bytes (HEIC/JPEG/PNG)
/// prior to any Core Image or Metal processing.
public struct ImageSourceInspection: Sendable, Equatable {
    public let colorSpaceName: String
    public let pixelFormat: String
    public let bitDepth: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let hasHDRGainMap: Bool
    public let isHDRColorSpace: Bool
    public let exifExposureBiasEV: Double?

    public init(
        colorSpaceName: String,
        pixelFormat: String,
        bitDepth: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        hasHDRGainMap: Bool,
        isHDRColorSpace: Bool,
        exifExposureBiasEV: Double? = nil
    ) {
        self.colorSpaceName = colorSpaceName
        self.pixelFormat = pixelFormat
        self.bitDepth = bitDepth
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.hasHDRGainMap = hasHDRGainMap
        self.isHDRColorSpace = isHDRColorSpace
        self.exifExposureBiasEV = exifExposureBiasEV
    }

    public var isHDRSource: Bool {
        hasHDRGainMap || isHDRColorSpace
    }
}

/// Complete color-management, exposure, and luminance-histogram diagnostic snapshot for an image stage.
public struct ImageDiagnosticReport: Sendable, Equatable {
    public let stageName: String
    public let inputColorSpace: String
    public let pixelFormat: String
    public let bitDepth: Int
    public let isHDRSource: Bool
    public let hasHDRGainMap: Bool

    public let exposureBiasEV: Double?
    public let iso: Int?
    public let shutterSpeed: String?
    public let whiteBalanceKelvin: Float

    public let workingColorSpace: String
    public let outputColorSpace: String
    public let appliedExposureEV: Float
    public let appliedToneMapping: String
    public let isNormalModeBypass: Bool

    public let minLuminance: Double
    public let maxLuminance: Double
    public let averageLuminance: Double
    public let medianLuminance: Double
    public let shadowP05Luminance: Double
    public let highlightP95Luminance: Double
    public let highlightClippedPercent: Double
    public let shadowClippedPercent: Double
    public let meanR: Double
    public let meanG: Double
    public let meanB: Double
    public let maxLinearChannel: Double
    public let extendedRangePixelPercent: Double

    public init(
        stageName: String,
        inputColorSpace: String,
        pixelFormat: String,
        bitDepth: Int,
        isHDRSource: Bool,
        hasHDRGainMap: Bool,
        exposureBiasEV: Double?,
        iso: Int?,
        shutterSpeed: String?,
        whiteBalanceKelvin: Float,
        workingColorSpace: String,
        outputColorSpace: String,
        appliedExposureEV: Float,
        appliedToneMapping: String,
        isNormalModeBypass: Bool,
        minLuminance: Double,
        maxLuminance: Double,
        averageLuminance: Double,
        medianLuminance: Double,
        shadowP05Luminance: Double,
        highlightP95Luminance: Double,
        highlightClippedPercent: Double,
        shadowClippedPercent: Double,
        meanR: Double,
        meanG: Double,
        meanB: Double,
        maxLinearChannel: Double,
        extendedRangePixelPercent: Double
    ) {
        self.stageName = stageName
        self.inputColorSpace = inputColorSpace
        self.pixelFormat = pixelFormat
        self.bitDepth = bitDepth
        self.isHDRSource = isHDRSource
        self.hasHDRGainMap = hasHDRGainMap
        self.exposureBiasEV = exposureBiasEV
        self.iso = iso
        self.shutterSpeed = shutterSpeed
        self.whiteBalanceKelvin = whiteBalanceKelvin
        self.workingColorSpace = workingColorSpace
        self.outputColorSpace = outputColorSpace
        self.appliedExposureEV = appliedExposureEV
        self.appliedToneMapping = appliedToneMapping
        self.isNormalModeBypass = isNormalModeBypass
        self.minLuminance = minLuminance
        self.maxLuminance = maxLuminance
        self.averageLuminance = averageLuminance
        self.medianLuminance = medianLuminance
        self.shadowP05Luminance = shadowP05Luminance
        self.highlightP95Luminance = highlightP95Luminance
        self.highlightClippedPercent = highlightClippedPercent
        self.shadowClippedPercent = shadowClippedPercent
        self.meanR = meanR
        self.meanG = meanG
        self.meanB = meanB
        self.maxLinearChannel = maxLinearChannel
        self.extendedRangePixelPercent = extendedRangePixelPercent
    }

    public var formattedSummary: String {
        let evStr = exposureBiasEV.map { String(format: "%+.2fEV", $0) } ?? "n/a"
        let isoStr = iso.map { "ISO \($0)" } ?? "ISO n/a"
        let shutterStr = shutterSpeed ?? "n/a"
        return """
        [\(stageName)] srcCS=\(inputColorSpace) fmt=\(pixelFormat) depth=\(bitDepth)bit hdr=\(isHDRSource) gainMap=\(hasHDRGainMap) | \
        capture(\(isoStr), \(shutterStr), bias=\(evStr), wb=\(Int(whiteBalanceKelvin))K) | \
        pipe(work=\(workingColorSpace) -> out=\(outputColorSpace), normalBypass=\(isNormalModeBypass), appliedEV=\(String(format: "%+.2f", appliedExposureEV)), toneMap=\(appliedToneMapping)) | \
        luma(avg=\(String(format: "%.3f", averageLuminance)), med=\(String(format: "%.3f", medianLuminance)), p05=\(String(format: "%.3f", shadowP05Luminance)), p95=\(String(format: "%.3f", highlightP95Luminance)), range=\(String(format: "%.3f..%.3f", minLuminance, maxLuminance))) | \
        clip(hi=\(String(format: "%.2f%%", highlightClippedPercent)), sh=\(String(format: "%.2f%%", shadowClippedPercent))) | \
        rgb(\(String(format: "%.3f,%.3f,%.3f", meanR, meanG, meanB))) | \
        linear(max=\(String(format: "%.3f", maxLinearChannel)), >1.0=\(String(format: "%.2f%%", extendedRangePixelPercent)))
        """
    }
}

/// Inspects encoded source images and analyzes live or final CIImages in both Extended Linear Display P3
/// and gamma-encoded Display P3 to diagnose exposure, transfer-function, HDR headroom, and clipping behavior.
public enum ImagePipelineDiagnostics {

    /// Extracts source color space, pixel format, bit depth, EXIF exposure bias, and HDR Gain Map presence from encoded bytes.
    public static func inspectEncodedData(_ data: Data) -> ImageSourceInspection {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return ImageSourceInspection(
                colorSpaceName: "unknown",
                pixelFormat: "unknown",
                bitDepth: 0,
                pixelWidth: 0,
                pixelHeight: 0,
                hasHDRGainMap: false,
                isHDRColorSpace: false
            )
        }

        let props = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]) ?? [:]
        let colorModel = (props[kCGImagePropertyColorModel as String] as? String) ?? "RGB"
        let profileName = (props[kCGImagePropertyProfileName as String] as? String) ?? "Untagged"
        let bitDepth = (props[kCGImagePropertyDepth as String] as? NSNumber)?.intValue ?? 8
        let pixelWidth = (props[kCGImagePropertyPixelWidth as String] as? NSNumber)?.intValue ?? 0
        let pixelHeight = (props[kCGImagePropertyPixelHeight as String] as? NSNumber)?.intValue ?? 0
        let hasAlpha = (props[kCGImagePropertyHasAlpha as String] as? NSNumber)?.boolValue ?? false

        let exifDict = (props[kCGImagePropertyExifDictionary as String] as? [String: Any]) ?? [:]
        let exifBias = (exifDict[kCGImagePropertyExifExposureBiasValue as String] as? NSNumber)?.doubleValue

        let gainMapInfo = CGImageSourceCopyAuxiliaryDataInfoAtIndex(
            source,
            0,
            kCGImageAuxiliaryDataTypeHDRGainMap
        )
        let hasHDRGainMap = (gainMapInfo != nil)

        var resolvedCSName = profileName
        var isHDRCS = profileName.localizedCaseInsensitiveContains("HLG")
            || profileName.localizedCaseInsensitiveContains("PQ")
            || profileName.localizedCaseInsensitiveContains("2100")

        if let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil),
           let cs = cgImage.colorSpace {
            if let csName = cs.name as String? {
                resolvedCSName = csName
            }
            if CGColorSpaceUsesITUR_2100TF(cs) || CGColorSpaceUsesExtendedRange(cs) {
                isHDRCS = true
            }
        }

        let pixelFormat = "\(colorModel)\(hasAlpha ? "A" : "")-\(bitDepth)bpc"
        return ImageSourceInspection(
            colorSpaceName: resolvedCSName,
            pixelFormat: pixelFormat,
            bitDepth: bitDepth,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            hasHDRGainMap: hasHDRGainMap,
            isHDRColorSpace: isHDRCS,
            exifExposureBiasEV: exifBias
        )
    }

    /// Computes both Extended Linear float headroom metrics and 256-bin Display P3 luminance/clipping histograms
    /// on a fast downsampled analysis proxy (max edge 256px) to avoid memory pressure on 48MP captures.
    public static func analyze(
        ciImage: CIImage,
        using context: CIContext,
        stageName: String,
        sourceInspection: ImageSourceInspection? = nil,
        exif: PhotoEXIFSummary? = nil,
        whiteBalanceKelvin: Float = 5500,
        appliedExposureEV: Float = 0.0,
        appliedToneMapping: String = "none",
        isNormalModeBypass: Bool = false,
        maxAnalysisEdge: Int = 256
    ) -> ImageDiagnosticReport {
        let extent = ciImage.extent.integral
        let srcW = max(1.0, extent.width)
        let srcH = max(1.0, extent.height)
        let longest = max(srcW, srcH)
        let scale = min(1.0, CGFloat(max(16, maxAnalysisEdge)) / longest)

        let sampleW = max(1, Int((srcW * scale).rounded()))
        let sampleH = max(1, Int((srcH * scale).rounded()))
        let sampleBounds = CGRect(x: 0, y: 0, width: sampleW, height: sampleH)
        let normalized = ciImage
            .transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .cropped(to: sampleBounds)

        let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        let extendedLinearP3 = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3) ?? displayP3

        // 1. Sample 32-bit float linear values to inspect true extended linear HDR range (> 1.0)
        var linearRGBA = [Float](repeating: 0, count: sampleW * sampleH * 4)
        context.render(
            normalized,
            toBitmap: &linearRGBA,
            rowBytes: sampleW * 16,
            bounds: sampleBounds,
            format: .RGBAf,
            colorSpace: extendedLinearP3
        )

        var maxLinear: Double = 0.0
        var extendedCount = 0
        let totalPixels = sampleW * sampleH

        for i in stride(from: 0, to: linearRGBA.count, by: 4) {
            let r = Double(linearRGBA[i])
            let g = Double(linearRGBA[i + 1])
            let b = Double(linearRGBA[i + 2])
            let peak = max(r, max(g, b))
            if peak.isFinite {
                if peak > maxLinear { maxLinear = peak }
                if peak > 1.005 { extendedCount += 1 }
            }
        }

        // 2. Sample 8-bit Display P3 output for perceptual luminance histogram & highlight/shadow clipping
        var p3Bytes = [UInt8](repeating: 0, count: sampleW * sampleH * 4)
        context.render(
            normalized,
            toBitmap: &p3Bytes,
            rowBytes: sampleW * 4,
            bounds: sampleBounds,
            format: .RGBA8,
            colorSpace: displayP3
        )

        var histogram = [Int](repeating: 0, count: 256)
        var sumR = 0.0
        var sumG = 0.0
        var sumB = 0.0
        var sumLuma = 0.0
        var minLuma = 1.0
        var maxLuma = 0.0
        var hiClipCount = 0
        var shClipCount = 0

        for i in stride(from: 0, to: p3Bytes.count, by: 4) {
            let rByte = p3Bytes[i]
            let gByte = p3Bytes[i + 1]
            let bByte = p3Bytes[i + 2]

            let r = Double(rByte) / 255.0
            let g = Double(gByte) / 255.0
            let b = Double(bByte) / 255.0
            let luma = 0.22897456 * r + 0.69173852 * g + 0.07928691 * b

            sumR += r
            sumG += g
            sumB += b
            sumLuma += luma
            if luma < minLuma { minLuma = luma }
            if luma > maxLuma { maxLuma = luma }

            let bin = min(max(Int((luma * 255.0).rounded()), 0), 255)
            histogram[bin] += 1

            if rByte >= 254 && gByte >= 254 && bByte >= 254 {
                hiClipCount += 1
            }
            if rByte <= 1 && gByte <= 1 && bByte <= 1 {
                shClipCount += 1
            }
        }

        let denom = Double(max(1, totalPixels))
        let inputCSName: String = sourceInspection?.colorSpaceName
            ?? (ciImage.colorSpace?.name as String?)
            ?? "WorkingLinear"

        return ImageDiagnosticReport(
            stageName: stageName,
            inputColorSpace: inputCSName,
            pixelFormat: sourceInspection?.pixelFormat ?? "CIImage-RGBAh",
            bitDepth: sourceInspection?.bitDepth ?? 16,
            isHDRSource: (sourceInspection?.isHDRSource ?? false) || (maxLinear > 1.01),
            hasHDRGainMap: sourceInspection?.hasHDRGainMap ?? false,
            exposureBiasEV: sourceInspection?.exifExposureBiasEV,
            iso: exif?.iso,
            shutterSpeed: exif?.shutterSpeedDescription,
            whiteBalanceKelvin: whiteBalanceKelvin,
            workingColorSpace: (extendedLinearP3.name as String?) ?? "extendedLinearDisplayP3",
            outputColorSpace: (displayP3.name as String?) ?? "displayP3",
            appliedExposureEV: appliedExposureEV,
            appliedToneMapping: appliedToneMapping,
            isNormalModeBypass: isNormalModeBypass,
            minLuminance: minLuma,
            maxLuminance: maxLuma,
            averageLuminance: sumLuma / denom,
            medianLuminance: percentile(from: histogram, total: totalPixels, fraction: 0.50),
            shadowP05Luminance: percentile(from: histogram, total: totalPixels, fraction: 0.05),
            highlightP95Luminance: percentile(from: histogram, total: totalPixels, fraction: 0.95),
            highlightClippedPercent: (Double(hiClipCount) / denom) * 100.0,
            shadowClippedPercent: (Double(shClipCount) / denom) * 100.0,
            meanR: sumR / denom,
            meanG: sumG / denom,
            meanB: sumB / denom,
            maxLinearChannel: maxLinear,
            extendedRangePixelPercent: (Double(extendedCount) / denom) * 100.0
        )
    }

    /// Emits a structured diagnostic line to `AppLogger.imaging`.
    public static func log(_ report: ImageDiagnosticReport) {
        AppLogger.imaging.debug("\(report.formattedSummary, privacy: .public)")
    }

    private static func percentile(from histogram: [Int], total: Int, fraction: Double) -> Double {
        let target = max(1, Int((Double(total) * fraction).rounded()))
        var running = 0
        for (bin, count) in histogram.enumerated() {
            running += count
            if running >= target {
                return Double(bin) / 255.0
            }
        }
        return 1.0
    }
}
