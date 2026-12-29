import CoreGraphics
import CoreImage
import CoreText
import Foundation
import GrainyCore

/// Handles non-destructive centered aspect-ratio cropping, resolution-independent Polaroid / Instant
/// paper print framing, and 6-format quartz/CCD date stamp burn-in across 4 corners.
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

    /// Wraps `image` inside an authentic resolution-independent Polaroid / Instant paper frame
    /// with asymmetric bottom chin, recessed aperture shadow, subtle paper tone, and optional archival label.
    public static func applyInstantFrame(
        to image: CIImage,
        style: InstantFrameStyle,
        caption: String? = nil
    ) -> CIImage {
        guard style != .none else { return image }
        let extent = image.extent.integral
        guard extent.width >= 64, extent.height >= 64 else { return image }

        let normalized = image.transformed(
            by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y)
        )
        let photoW = extent.width
        let photoH = extent.height

        let sidePad = (photoW * 0.068).rounded()
        let topPad = (photoW * 0.072).rounded()
        let bottomChin = (photoW * 0.215).rounded()

        let canvasW = photoW + sidePad * 2
        let canvasH = photoH + topPad + bottomChin
        let canvasRect = CGRect(x: 0, y: 0, width: canvasW, height: canvasH)
        let apertureRect = CGRect(x: sidePad, y: bottomChin, width: photoW, height: photoH)

        guard let backgroundFrame = renderInstantPaperCanvas(
            canvasSize: canvasRect.size,
            apertureRect: apertureRect,
            style: style,
            caption: caption
        ) else {
            return normalized
        }

        let positionedPhoto = normalized.transformed(
            by: CGAffineTransform(translationX: apertureRect.minX, y: apertureRect.minY)
        )
        var composited = positionedPhoto.composited(over: backgroundFrame).cropped(to: canvasRect)

        // Subtle recessed inner bevel shadow around the print window
        if let innerShadow = renderApertureInnerShadow(
            canvasSize: canvasRect.size,
            apertureRect: apertureRect,
            isDarkBorder: style.isDarkBorder
        ) {
            composited = innerShadow.composited(over: composited).cropped(to: canvasRect)
        }

        return composited
    }

    /// Burns a resolution-scaled quartz/CCD date stamp into any chosen corner using any of the 6 authentic formats.
    public static func applyDateStamp(
        to image: CIImage,
        style: DateStampStyle,
        date: Date,
        format: DateStampFormat = .apostropheYMD,
        position: DateStampPosition = .bottomRight
    ) -> CIImage {
        guard style != .none else { return image }

        let extent = image.extent
        let shortEdge = min(extent.width, extent.height)
        guard shortEdge >= 120 else { return image }

        let stampText = format.format(date)
        let fontSize = max(14.0, (shortEdge * 0.026).rounded())
        let stampColor: CGColor = switch style {
        case .quartzAmber:
            CGColor(srgbRed: 0.96, green: 0.56, blue: 0.16, alpha: 0.94)
        case .ccdRed:
            CGColor(srgbRed: 0.94, green: 0.26, blue: 0.18, alpha: 0.94)
        case .classicWhite:
            CGColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: 0.92)
        case .ccdIceBlue:
            CGColor(srgbRed: 0.42, green: 0.72, blue: 0.96, alpha: 0.94)
        case .none:
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0)
        }

        let glowColor: CGColor = switch style {
        case .quartzAmber:
            CGColor(srgbRed: 0.98, green: 0.42, blue: 0.08, alpha: 0.55)
        case .ccdRed:
            CGColor(srgbRed: 0.95, green: 0.16, blue: 0.10, alpha: 0.55)
        case .ccdIceBlue:
            CGColor(srgbRed: 0.22, green: 0.56, blue: 0.94, alpha: 0.55)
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

        let posX: CGFloat
        let posY: CGFloat
        switch position {
        case .bottomRight:
            posX = extent.maxX - stampImage.extent.width - marginX
            posY = extent.minY + marginY
        case .bottomLeft:
            posX = extent.minX + marginX
            posY = extent.minY + marginY
        case .topRight:
            posX = extent.maxX - stampImage.extent.width - marginX
            posY = extent.maxY - stampImage.extent.height - marginY
        case .topLeft:
            posX = extent.minX + marginX
            posY = extent.maxY - stampImage.extent.height - marginY
        }

        let positioned = stampImage.transformed(by: CGAffineTransform(translationX: posX, y: posY))
        return positioned.composited(over: image).cropped(to: extent)
    }

    public static func formattedQuartzDate(_ date: Date, format: DateStampFormat = .apostropheYMD) -> String {
        format.format(date)
    }

    // MARK: - CoreGraphics Rendering Helpers

    private static func renderInstantPaperCanvas(
        canvasSize: CGSize,
        apertureRect: CGRect,
        style: InstantFrameStyle,
        caption: String?
    ) -> CIImage? {
        // Render background at a compact memory-safe scale (max 2400px) and scale smoothly for 48MP exports
        let longest = max(canvasSize.width, canvasSize.height)
        let renderScale = min(1.0, 2400.0 / max(longest, 1.0))
        let w = max(16, Int((canvasSize.width * renderScale).rounded()))
        let h = max(16, Int((canvasSize.height * renderScale).rounded()))

        let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let baseRGB = hexToRGB(style.borderHex)
        let topColor = CGColor(
            colorSpace: colorSpace,
            components: [
                min(1.0, baseRGB.r + 0.015),
                min(1.0, baseRGB.g + 0.015),
                min(1.0, baseRGB.b + 0.012),
                1.0
            ]
        ) ?? CGColor(srgbRed: baseRGB.r, green: baseRGB.g, blue: baseRGB.b, alpha: 1.0)
        let bottomColor = CGColor(
            colorSpace: colorSpace,
            components: [
                max(0.0, baseRGB.r - 0.025),
                max(0.0, baseRGB.g - 0.025),
                max(0.0, baseRGB.b - 0.020),
                1.0
            ]
        ) ?? CGColor(srgbRed: baseRGB.r, green: baseRGB.g, blue: baseRGB.b, alpha: 1.0)

        if let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: [topColor, bottomColor] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: CGFloat(h)),
                end: CGPoint(x: CGFloat(w), y: 0),
                options: []
            )
        }

        // Subtle outer card hairline border
        ctx.setStrokeColor(
            style.isDarkBorder
                ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.08)
                : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.06)
        )
        ctx.setLineWidth(max(1.0, CGFloat(w) * 0.002))
        ctx.stroke(CGRect(x: 0.5, y: 0.5, width: CGFloat(w) - 1, height: CGFloat(h) - 1))

        // Optional archival handwritten/mono caption in bottom Polaroid chin
        if let caption, !caption.isEmpty {
            let scaledChin = apertureRect.minY * renderScale
            let fontSize = max(10.0, scaledChin * 0.16)
            let font = CTFontCreateWithName("Menlo-Regular" as CFString, fontSize, nil)
            let textColor = style.isDarkBorder
                ? CGColor(srgbRed: 0.85, green: 0.83, blue: 0.78, alpha: 0.65)
                : CGColor(srgbRed: 0.18, green: 0.17, blue: 0.16, alpha: 0.55)
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTForegroundColorAttributeName: textColor,
                kCTKernAttributeName: fontSize * 0.14
            ]
            if let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, caption.uppercased() as CFString, attrs as CFDictionary) {
                let line = CTLineCreateWithAttributedString(attrStr)
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                var leading: CGFloat = 0
                let textW = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
                let tx = (CGFloat(w) - textW) * 0.5
                let ty = (scaledChin - (ascent + descent)) * 0.5 + descent
                ctx.textPosition = CGPoint(x: tx, y: ty)
                CTLineDraw(line, ctx)
            }
        }

        guard let cgImage = ctx.makeImage() else { return nil }
        let ci = CIImage(cgImage: cgImage)
        if renderScale < 0.999 {
            return ci.transformed(
                by: CGAffineTransform(
                    scaleX: canvasSize.width / CGFloat(w),
                    y: canvasSize.height / CGFloat(h)
                )
            )
        }
        return ci
    }

    private static func renderApertureInnerShadow(
        canvasSize: CGSize,
        apertureRect: CGRect,
        isDarkBorder: Bool
    ) -> CIImage? {
        let longest = max(canvasSize.width, canvasSize.height)
        let renderScale = min(1.0, 2400.0 / max(longest, 1.0))
        let w = max(16, Int((canvasSize.width * renderScale).rounded()))
        let h = max(16, Int((canvasSize.height * renderScale).rounded()))

        let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let scaledAperture = CGRect(
            x: apertureRect.minX * renderScale,
            y: apertureRect.minY * renderScale,
            width: apertureRect.width * renderScale,
            height: apertureRect.height * renderScale
        )

        let borderWidth = max(1.5, CGFloat(w) * 0.003)
        ctx.setStrokeColor(
            isDarkBorder
                ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14)
                : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.20)
        )
        ctx.setLineWidth(borderWidth)
        ctx.stroke(scaledAperture.insetBy(dx: borderWidth * 0.5, dy: borderWidth * 0.5))

        guard let cgImage = ctx.makeImage() else { return nil }
        let ci = CIImage(cgImage: cgImage)
        if renderScale < 0.999 {
            return ci.transformed(
                by: CGAffineTransform(
                    scaleX: canvasSize.width / CGFloat(w),
                    y: canvasSize.height / CGFloat(h)
                )
            )
        }
        return ci
    }

    private static func hexToRGB(_ hex: String) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        return (r, g, b)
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
