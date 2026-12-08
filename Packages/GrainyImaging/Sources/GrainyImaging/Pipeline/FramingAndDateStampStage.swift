import CoreGraphics
import CoreImage
import CoreText
import Foundation
import GrainyCore

/// Handles non-destructive centered aspect-ratio cropping and optional authentic quartz/CCD date stamp burn-in
/// for final full-resolution renders (never mutating stored original captures).
public enum FramingAndDateStampStage {

    /// Center-crops `image` to match `aspectRatio` cleanly while respecting portrait vs. landscape orientation,
    /// translating the resulting image origin back to `(0, 0)`.
    public static func crop(_ image: CIImage, to aspectRatio: AspectRatioPreset) -> CIImage {
        let extent = image.extent
        guard extent.width > 1, extent.height > 1 else { return image }

        let isLandscape = extent.width > extent.height
        let targetRatio: CGFloat = if aspectRatio == .panoramicXPan {
            CGFloat(aspectRatio.portraitRatio) // 65:24 always horizontal panoramic
        } else if isLandscape {
            CGFloat(1.0 / aspectRatio.portraitRatio)
        } else {
            CGFloat(aspectRatio.portraitRatio)
        }

        let currentRatio = extent.width / extent.height
        let cropRect: CGRect

        if abs(currentRatio - targetRatio) < 0.005 {
            cropRect = extent
        } else if currentRatio > targetRatio {
            let newWidth = (extent.height * targetRatio).rounded(.down)
            let xOffset = extent.origin.x + ((extent.width - newWidth) * 0.5).rounded(.down)
            cropRect = CGRect(x: xOffset, y: extent.origin.y, width: newWidth, height: extent.height)
        } else {
            let newHeight = (extent.width / targetRatio).rounded(.down)
            let yOffset = extent.origin.y + ((extent.height - newHeight) * 0.5).rounded(.down)
            cropRect = CGRect(x: extent.origin.x, y: yOffset, width: extent.width, height: newHeight)
        }

        return image
            .cropped(to: cropRect)
            .transformed(by: CGAffineTransform(translationX: -cropRect.origin.x, y: -cropRect.origin.y))
    }

    /// Burns a resolution-scaled quartz/CCD date stamp into the bottom-right margin of a final render.
    public static func applyDateStamp(
        to image: CIImage,
        style: DateStampStyle,
        date: Date
    ) -> CIImage {
        guard style != .none else { return image }

        let extent = image.extent
        let shortEdge = min(extent.width, extent.height)
        guard shortEdge >= 120 else { return image }

        let stampText = formattedQuartzDate(date)
        let fontSize = max(14.0, (shortEdge * 0.026).rounded())
        let stampColor: CGColor = switch style {
        case .quartzAmber:
            CGColor(srgbRed: 0.96, green: 0.56, blue: 0.16, alpha: 0.94)
        case .ccdRed:
            CGColor(srgbRed: 0.94, green: 0.26, blue: 0.18, alpha: 0.94)
        case .classicWhite:
            CGColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: 0.92)
        case .none:
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0)
        }

        let glowColor: CGColor = switch style {
        case .quartzAmber:
            CGColor(srgbRed: 0.98, green: 0.42, blue: 0.08, alpha: 0.55)
        case .ccdRed:
            CGColor(srgbRed: 0.95, green: 0.16, blue: 0.10, alpha: 0.55)
        case .classicWhite, .none:
            CGColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.45)
        }

        guard let stampImage = renderStampCIImage(
            text: stampText,
            fontSize: fontSize,
            textColor: stampColor,
            glowColor: glowColor
        ) else {
            return image
        }

        let marginX = (shortEdge * 0.045).rounded()
        let marginY = (shortEdge * 0.042).rounded()
        let posX = extent.maxX - stampImage.extent.width - marginX
        let posY = extent.minY + marginY

        let positioned = stampImage.transformed(by: CGAffineTransform(translationX: posX, y: posY))
        return positioned.composited(over: image).cropped(to: extent)
    }

    public static func formattedQuartzDate(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let year = (components.year ?? 2026) % 100
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "'%02d %02d %02d", year, month, day)
    }

    private static func renderStampCIImage(
        text: String,
        fontSize: CGFloat,
        textColor: CGColor,
        glowColor: CGColor
    ) -> CIImage? {
        let font = CTFontCreateWithName("Menlo-Bold" as CFString, fontSize, nil)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: textColor,
            kCTKernAttributeName: fontSize * 0.08
        ]
        guard let attrString = CFAttributedStringCreate(
            kCFAllocatorDefault,
            text as CFString,
            attributes as CFDictionary
        ) else {
            return nil
        }
        let line = CTLineCreateWithAttributedString(attrString)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let textWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let pad = ceil(fontSize * 0.35)
        let bitmapWidth = Int(ceil(textWidth + pad * 2))
        let bitmapHeight = Int(ceil(ascent + descent + pad * 2))
        guard bitmapWidth > 0, bitmapHeight > 0 else { return nil }

        let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: bitmapWidth,
            height: bitmapHeight,
            bitsPerComponent: 8,
            bytesPerRow: bitmapWidth * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.setShadow(offset: .zero, blur: fontSize * 0.22, color: glowColor)
        ctx.textPosition = CGPoint(x: pad, y: pad + descent)
        CTLineDraw(line, ctx)

        guard let cgImage = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cgImage)
    }
}
