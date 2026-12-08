import CoreGraphics
import CoreText
import Foundation
import GrainyCore
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// Memory-safe archival 35mm darkroom contact sheet renderer.
/// Subsamples each frame directly via ImageIO inside autoreleasepool so 36-exposure sheets
/// render crisply in Display P3 without high-resolution RAM spikes.
public final class ContactSheetRenderer: ContactSheetRendering {
    private static let columnsPerStrip = 6
    private static let canvasWidth: CGFloat = 2400
    private static let outerPadding: CGFloat = 96
    private static let headerHeight: CGFloat = 170
    private static let footerHeight: CGFloat = 68
    private static let stripSpacing: CGFloat = 34
    private static let sprocketBandHeight: CGFloat = 42
    private static let frameGapX: CGFloat = 22
    private static let stripHorizontalInset: CGFloat = 28

    public init() {}

    public func renderContactSheet(
        roll: FilmRoll,
        frames: [ContactSheetFrameInput],
        stockCode: String
    ) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try Self.renderSynchronously(roll: roll, frames: frames, stockCode: stockCode)
        }.value
    }

    private static func renderSynchronously(
        roll: FilmRoll,
        frames: [ContactSheetFrameInput],
        stockCode: String
    ) throws -> Data {
        try autoreleasepool {
            let totalSlots = max(roll.capacity.rawValue, frames.count)
            let stripCount = max(1, Int(ceil(Double(totalSlots) / Double(columnsPerStrip))))

            let stripWidth = canvasWidth - (outerPadding * 2)
            let usableFrameRowWidth = stripWidth - (stripHorizontalInset * 2) - (frameGapX * CGFloat(columnsPerStrip - 1))
            let frameWidth = (usableFrameRowWidth / CGFloat(columnsPerStrip)).rounded(.down)
            let frameHeight = (frameWidth * 0.72).rounded(.down)
            let stripHeight = frameHeight + (sprocketBandHeight * 2) + 28

            let canvasHeight = outerPadding * 2
                + headerHeight
                + CGFloat(stripCount) * stripHeight
                + CGFloat(max(0, stripCount - 1)) * stripSpacing
                + footerHeight

            let widthInt = Int(canvasWidth)
            let heightInt = Int(canvasHeight.rounded(.up))
            let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

            guard let ctx = CGContext(
                data: nil,
                width: widthInt,
                height: heightInt,
                bitsPerComponent: 8,
                bytesPerRow: widthInt * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                throw GrainyError.photoExportFailed(reason: "Unable to allocate contact sheet graphics context.")
            }

            // Use top-left coordinate space for crisp editorial layout math
            ctx.translateBy(x: 0, y: CGFloat(heightInt))
            ctx.scaleBy(x: 1, y: -1)

            // 1. Matte darkroom archival proof paper background
            ctx.setFillColor(CGColor(srgbRed: 0.055, green: 0.052, blue: 0.049, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: widthInt, height: heightInt))

            // 2. Editorial Header
            drawHeader(in: ctx, roll: roll, stockCode: stockCode, canvasWidth: canvasWidth)

            // Map frames by 1-based slot index
            var frameBySlot: [Int: URL] = [:]
            for (idx, frame) in frames.enumerated() {
                let slot = frame.frameNumber > 0 ? frame.frameNumber : (idx + 1)
                frameBySlot[slot] = frame.fileURL
            }

            // 3. Draw 35mm Film Strips (6 frames per strip)
            let stripsStartY = outerPadding + headerHeight
            for stripIdx in 0..<stripCount {
                let stripY = stripsStartY + CGFloat(stripIdx) * (stripHeight + stripSpacing)
                let stripRect = CGRect(x: outerPadding, y: stripY, width: stripWidth, height: stripHeight)

                drawFilmStripChrome(
                    in: ctx,
                    stripRect: stripRect,
                    stripIndex: stripIdx,
                    stockCode: stockCode
                )

                for col in 0..<columnsPerStrip {
                    let slotNumber = stripIdx * columnsPerStrip + col + 1
                    guard slotNumber <= totalSlots else { break }

                    let frameX = stripRect.minX + stripHorizontalInset + CGFloat(col) * (frameWidth + frameGapX)
                    let frameY = stripRect.minY + sprocketBandHeight + 14
                    let gateRect = CGRect(x: frameX, y: frameY, width: frameWidth, height: frameHeight)

                    // Frame gate well
                    ctx.setFillColor(CGColor(srgbRed: 0.04, green: 0.04, blue: 0.04, alpha: 1.0))
                    ctx.fill(gateRect)

                    if let fileURL = frameBySlot[slotNumber] {
                        drawSubsampledFrame(from: fileURL, into: gateRect, context: ctx)
                    } else {
                        // Subtle unexposed film frame placeholder line
                        ctx.setStrokeColor(CGColor(srgbRed: 0.25, green: 0.23, blue: 0.21, alpha: 0.6))
                        ctx.setLineWidth(1.5)
                        ctx.stroke(gateRect.insetBy(dx: 1, dy: 1))
                    }

                    // Bottom rebate frame numeral (e.g., "01A", "02A")
                    let frameLabel = String(format: "%02dA", slotNumber)
                    drawText(
                        frameLabel,
                        at: CGPoint(x: gateRect.midX - 18, y: gateRect.maxY + 14),
                        fontName: "Menlo-Bold",
                        fontSize: 18,
                        color: CGColor(srgbRed: 0.85, green: 0.56, blue: 0.26, alpha: 0.92),
                        in: ctx
                    )
                }
            }

            // 4. Footer signature
            let footerY = CGFloat(heightInt) - outerPadding - 22
            drawText(
                "GRAINY DARKROOM PROOF  ·  EVERY CAMERA TELLS A DIFFERENT STORY",
                at: CGPoint(x: outerPadding, y: footerY),
                fontName: "Menlo-Regular",
                fontSize: 18,
                color: CGColor(srgbRed: 0.62, green: 0.59, blue: 0.54, alpha: 0.72),
                in: ctx
            )

            guard let cgImage = ctx.makeImage() else {
                throw GrainyError.photoExportFailed(reason: "Failed to finalize contact sheet CGImage.")
            }

            let outData = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                outData as CFMutableData,
                UTType.jpeg.identifier as CFString,
                1,
                nil
            ) else {
                throw GrainyError.photoExportFailed(reason: "Failed to create JPEG destination for contact sheet.")
            }

            let metadata: [CFString: Any] = [
                kCGImageDestinationLossyCompressionQuality: 0.92,
                kCGImagePropertyTIFFDictionary: [
                    kCGImagePropertyTIFFSoftware: "GRAINY — 35mm Contact Sheet (\(roll.cameraDisplayName))"
                ]
            ]
            CGImageDestinationAddImage(destination, cgImage, metadata as CFDictionary)
            guard CGImageDestinationFinalize(destination) else {
                throw GrainyError.photoExportFailed(reason: "Unable to encode contact sheet JPEG.")
            }

            AppLogger.imaging.info("Rendered 35mm contact sheet for roll \(roll.title, privacy: .public) (\(widthInt)x\(heightInt))")
            return outData as Data
        }
    }

    // MARK: - Drawing Primitives

    private static func drawHeader(
        in ctx: CGContext,
        roll: FilmRoll,
        stockCode: String,
        canvasWidth: CGFloat
    ) {
        let topY = outerPadding

        drawText(
            "GRAINY · 35MM CONTACT SHEET",
            at: CGPoint(x: outerPadding, y: topY),
            fontName: "Menlo-Bold",
            fontSize: 22,
            color: CGColor(srgbRed: 0.85, green: 0.56, blue: 0.26, alpha: 0.95),
            in: ctx
        )

        drawText(
            roll.title,
            at: CGPoint(x: outerPadding, y: topY + 34),
            fontName: "Georgia",
            fontSize: 52,
            color: CGColor(srgbRed: 0.96, green: 0.94, blue: 0.91, alpha: 1.0),
            in: ctx
        )

        let dateLabel = (roll.developedAt ?? roll.createdAt).formatted(date: .abbreviated, time: .omitted).uppercased()
        let metaLine = "\(roll.cameraDisplayName)  ·  \(stockCode)  ·  \(roll.capturedCount)/\(roll.capacity.rawValue) EXP  ·  \(dateLabel)"
        drawText(
            metaLine,
            at: CGPoint(x: outerPadding, y: topY + 102),
            fontName: "Menlo-Regular",
            fontSize: 22,
            color: CGColor(srgbRed: 0.65, green: 0.62, blue: 0.57, alpha: 0.92),
            in: ctx
        )

        ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.94, blue: 0.91, alpha: 0.16))
        ctx.fill(CGRect(x: outerPadding, y: topY + 144, width: canvasWidth - outerPadding * 2, height: 1.5))
    }

    private static func drawFilmStripChrome(
        in ctx: CGContext,
        stripRect: CGRect,
        stripIndex: Int,
        stockCode: String
    ) {
        // Cellulose film strip base
        ctx.setFillColor(CGColor(srgbRed: 0.105, green: 0.098, blue: 0.092, alpha: 1.0))
        ctx.fill(stripRect)

        // Authentic 35mm rounded sprocket perforations along top & bottom rebate edges
        let sprocketW: CGFloat = 20
        let sprocketH: CGFloat = 14
        let sprocketPitch: CGFloat = 46
        let count = Int((stripRect.width - 36) / sprocketPitch)

        ctx.setFillColor(CGColor(srgbRed: 0.045, green: 0.042, blue: 0.040, alpha: 1.0))
        for i in 0..<count {
            let x = stripRect.minX + 20 + CGFloat(i) * sprocketPitch
            let topHole = CGRect(x: x, y: stripRect.minY + 10, width: sprocketW, height: sprocketH)
            let botHole = CGRect(x: x, y: stripRect.maxY - 10 - sprocketH, width: sprocketW, height: sprocketH)
            addRoundedRect(topHole, radius: 3, in: ctx)
            addRoundedRect(botHole, radius: 3, in: ctx)
        }
        ctx.fillPath()

        // Top rebate safety film code
        let rebateText = "GRAINY SAFETY FILM  ·  \(stockCode)  ·  STRIP 0\(stripIndex + 1)"
        drawText(
            rebateText,
            at: CGPoint(x: stripRect.minX + stripHorizontalInset, y: stripRect.minY + 29),
            fontName: "Menlo-Bold",
            fontSize: 15,
            color: CGColor(srgbRed: 0.85, green: 0.56, blue: 0.26, alpha: 0.82),
            in: ctx
        )
    }

    private static func drawSubsampledFrame(from url: URL, into rect: CGRect, context: CGContext) {
        autoreleasepool {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: 440
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return }

            let imgW = CGFloat(image.width)
            let imgH = CGFloat(image.height)
            guard imgW > 0, imgH > 0 else { return }

            // Aspect-fill cleanly inside the 35mm frame gate
            let scale = max(rect.width / imgW, rect.height / imgH)
            let drawW = imgW * scale
            let drawH = imgH * scale
            let drawRect = CGRect(
                x: rect.midX - drawW * 0.5,
                y: rect.midY - drawH * 0.5,
                width: drawW,
                height: drawH
            )

            context.saveGState()
            context.clip(to: rect)
            // Flip locally so CGImage renders upright inside top-left flipped sheet coordinate system
            context.translateBy(x: 0, y: drawRect.minY + drawRect.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: drawRect)
            context.restoreGState()
        }
    }

    private static func drawText(
        _ text: String,
        at origin: CGPoint,
        fontName: String,
        fontSize: CGFloat,
        color: CGColor,
        in ctx: CGContext
    ) {
        let font = CTFontCreateWithName(fontName as CFString, fontSize, nil)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color
        ]
        guard let attrString = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attrs as CFDictionary) else {
            return
        }
        let line = CTLineCreateWithAttributedString(attrString)

        ctx.saveGState()
        // CoreText expects standard bottom-left orientation; invert Y around baseline at origin.y + fontSize
        ctx.translateBy(x: origin.x, y: origin.y + fontSize)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = .zero
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private static func addRoundedRect(_ rect: CGRect, radius: CGFloat, in ctx: CGContext) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.addPath(path)
    }
}
