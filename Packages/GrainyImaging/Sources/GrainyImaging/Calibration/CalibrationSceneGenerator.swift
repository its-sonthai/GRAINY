import CoreGraphics
import CoreImage
import Foundation

/// Four photographic reference scenes specifically constructed to expose distinct color science,
/// highlight shoulder roll-off, halation, bloom, micro-contrast sharpness, grain/CCD noise,
/// vignette, and flash falloff across GRAINY's five launch cameras.
public enum CalibrationScenePreset: String, CaseIterable, Identifiable, Hashable, Sendable {
    case daylightPortrait
    case goldenHour
    case directFlashIndoor
    case nightNeon

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .daylightPortrait: "Daylight Portrait"
        case .goldenHour: "Golden Hour"
        case .directFlashIndoor: "Direct Flash"
        case .nightNeon: "Night Neon"
        }
    }

    public var shortLabel: String {
        switch self {
        case .daylightPortrait: "PORTRAIT"
        case .goldenHour: "GOLDEN"
        case .directFlashIndoor: "FLASH"
        case .nightNeon: "NIGHT"
        }
    }

    public var calibrationFocus: String {
        switch self {
        case .daylightPortrait:
            "Evaluates skin-tone linearity, creamy highlight shoulder roll-off, and pastel warmth."
        case .goldenHour:
            "Evaluates amber sunlight shift, shadow split toning, and solar specular halation."
        case .directFlashIndoor:
            "Evaluates direct xenon flash falloff, crisp CCD micro-contrast, and specular punch."
        case .nightNeon:
            "Evaluates deep shadow floor, ISO 800 grain texture, corner vignette, and neon halation."
        }
    }

    /// Indicates whether flash-default cameras (CCD Flash, Night Snapshot) simulate direct flash firing on this scene.
    public var simulatesFlashScene: Bool {
        switch self {
        case .daylightPortrait, .goldenHour: false
        case .directFlashIndoor, .nightNeon: true
        }
    }
}

/// Deterministic Display P3 synthetic calibration scene renderer requiring zero external image assets.
public enum CalibrationSceneGenerator {

    public static func makeCIImage(
        preset: CalibrationScenePreset,
        width: Int = 480,
        height: Int = 360
    ) -> CIImage? {
        guard width > 16, height > 16 else { return nil }
        let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        switch preset {
        case .daylightPortrait:
            drawDaylightPortrait(in: ctx, rect: rect, colorSpace: colorSpace)
        case .goldenHour:
            drawGoldenHour(in: ctx, rect: rect, colorSpace: colorSpace)
        case .directFlashIndoor:
            drawDirectFlashIndoor(in: ctx, rect: rect, colorSpace: colorSpace)
        case .nightNeon:
            drawNightNeon(in: ctx, rect: rect, colorSpace: colorSpace)
        }

        guard let cgImage = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cgImage)
    }

    // MARK: - Scene 1: Daylight Portrait (Skin Tones, Linen Neutral & Bright Window Shoulder)

    private static func drawDaylightPortrait(in ctx: CGContext, rect: CGRect, colorSpace: CGColorSpace) {
        let w = rect.width
        let h = rect.height

        // Soft sunlit studio wall gradient (warm cream top-right to gentle linen shadow bottom-left)
        drawLinearGradient(
            in: ctx,
            colorSpace: colorSpace,
            colors: [
                CGColor(srgbRed: 0.96, green: 0.94, blue: 0.89, alpha: 1.0),
                CGColor(srgbRed: 0.78, green: 0.75, blue: 0.70, alpha: 1.0),
                CGColor(srgbRed: 0.42, green: 0.40, blue: 0.37, alpha: 1.0)
            ],
            start: CGPoint(x: w, y: h),
            end: CGPoint(x: 0, y: 0)
        )

        // Bright sunlit window highlight strip (tests creamy highlight shoulder compression)
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.99, blue: 0.96, alpha: 1.0))
        ctx.fill(CGRect(x: w * 0.72, y: h * 0.56, width: w * 0.22, height: h * 0.38))

        // Natural skin-tone portrait sphere gradient
        let portraitCenter = CGPoint(x: w * 0.46, y: h * 0.52)
        drawRadialGradient(
            in: ctx,
            colorSpace: colorSpace,
            colors: [
                CGColor(srgbRed: 0.91, green: 0.74, blue: 0.63, alpha: 1.0),
                CGColor(srgbRed: 0.79, green: 0.58, blue: 0.46, alpha: 1.0),
                CGColor(srgbRed: 0.52, green: 0.35, blue: 0.27, alpha: 1.0)
            ],
            startCenter: CGPoint(x: portraitCenter.x + w * 0.05, y: portraitCenter.y + h * 0.06),
            startRadius: w * 0.02,
            endCenter: portraitCenter,
            endRadius: min(w, h) * 0.30
        )

        // Olive botanical accent & neutral tonal swatch strip along bottom edge
        let swatches: [CGColor] = [
            CGColor(srgbRed: 0.10, green: 0.10, blue: 0.10, alpha: 1.0),
            CGColor(srgbRed: 0.34, green: 0.41, blue: 0.31, alpha: 1.0),
            CGColor(srgbRed: 0.74, green: 0.54, blue: 0.43, alpha: 1.0),
            CGColor(srgbRed: 0.87, green: 0.71, blue: 0.59, alpha: 1.0),
            CGColor(srgbRed: 0.95, green: 0.93, blue: 0.90, alpha: 1.0)
        ]
        drawBottomSwatches(in: ctx, rect: rect, colors: swatches)
    }

    // MARK: - Scene 2: Golden Hour Landscape (Low Sun Specular, Warm Horizon & Cool Shadows)

    private static func drawGoldenHour(in ctx: CGContext, rect: CGRect, colorSpace: CGColorSpace) {
        let w = rect.width
        let h = rect.height

        // Sky gradient: cerulean upper sky -> peach-gold horizon
        drawLinearGradient(
            in: ctx,
            colorSpace: colorSpace,
            colors: [
                CGColor(srgbRed: 0.24, green: 0.42, blue: 0.64, alpha: 1.0),
                CGColor(srgbRed: 0.66, green: 0.62, blue: 0.58, alpha: 1.0),
                CGColor(srgbRed: 0.96, green: 0.76, blue: 0.48, alpha: 1.0)
            ],
            start: CGPoint(x: w * 0.5, y: h),
            end: CGPoint(x: w * 0.5, y: h * 0.38)
        )

        // Intense specular sun disc (tests red-orange halation halo & bloom)
        let sunCenter = CGPoint(x: w * 0.66, y: h * 0.56)
        drawRadialGradient(
            in: ctx,
            colorSpace: colorSpace,
            colors: [
                CGColor(srgbRed: 1.0, green: 1.0, blue: 0.98, alpha: 1.0),
                CGColor(srgbRed: 1.0, green: 0.90, blue: 0.64, alpha: 0.95),
                CGColor(srgbRed: 0.98, green: 0.72, blue: 0.40, alpha: 0.0)
            ],
            startCenter: sunCenter,
            startRadius: min(w, h) * 0.03,
            endCenter: sunCenter,
            endRadius: min(w, h) * 0.24
        )

        // Warm backlit hillside & deep cool-olive foreground shadow
        ctx.setFillColor(CGColor(srgbRed: 0.32, green: 0.35, blue: 0.22, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h * 0.40))

        ctx.setFillColor(CGColor(srgbRed: 0.11, green: 0.14, blue: 0.12, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: w * 0.42, height: h * 0.28))

        // Crisp high-contrast silhouette roofline against bright sun
        ctx.setFillColor(CGColor(srgbRed: 0.09, green: 0.08, blue: 0.08, alpha: 1.0))
        ctx.fill(CGRect(x: w * 0.52, y: h * 0.32, width: w * 0.08, height: h * 0.28))
    }

    // MARK: - Scene 3: Direct Flash Indoor (Micro-Contrast Acuity, Specular Pop & Background Dropoff)

    private static func drawDirectFlashIndoor(in ctx: CGContext, rect: CGRect, colorSpace: CGColorSpace) {
        let w = rect.width
        let h = rect.height

        // Dim indoor evening backdrop
        drawRadialGradient(
            in: ctx,
            colorSpace: colorSpace,
            colors: [
                CGColor(srgbRed: 0.48, green: 0.49, blue: 0.52, alpha: 1.0),
                CGColor(srgbRed: 0.20, green: 0.21, blue: 0.24, alpha: 1.0),
                CGColor(srgbRed: 0.06, green: 0.07, blue: 0.09, alpha: 1.0)
            ],
            startCenter: CGPoint(x: w * 0.5, y: h * 0.52),
            startRadius: min(w, h) * 0.08,
            endCenter: CGPoint(x: w * 0.5, y: h * 0.52),
            endRadius: max(w, h) * 0.65
        )

        // Crisp architectural micro-contrast resolution target bars (tests CCD sharpness vs Soft Portrait)
        let barCount = 10
        let barArea = CGRect(x: w * 0.18, y: h * 0.22, width: w * 0.64, height: h * 0.56)
        let stripeWidth = barArea.width / CGFloat(barCount * 2)
        for i in 0..<(barCount * 2) {
            ctx.setFillColor(
                i.isMultiple(of: 2)
                    ? CGColor(srgbRed: 0.88, green: 0.90, blue: 0.94, alpha: 1.0)
                    : CGColor(srgbRed: 0.14, green: 0.18, blue: 0.24, alpha: 1.0)
            )
            ctx.fill(CGRect(
                x: barArea.minX + CGFloat(i) * stripeWidth,
                y: barArea.minY,
                width: stripeWidth,
                height: barArea.height * 0.42
            ))
        }

        // Foreground flash-lit cyan/magenta/skin color blocks + bright specular glint
        let fgColors: [CGColor] = [
            CGColor(srgbRed: 0.86, green: 0.67, blue: 0.56, alpha: 1.0),
            CGColor(srgbRed: 0.18, green: 0.62, blue: 0.78, alpha: 1.0),
            CGColor(srgbRed: 0.82, green: 0.26, blue: 0.48, alpha: 1.0),
            CGColor(srgbRed: 0.97, green: 0.97, blue: 0.98, alpha: 1.0)
        ]
        let blockW = barArea.width / CGFloat(fgColors.count)
        for (idx, color) in fgColors.enumerated() {
            ctx.setFillColor(color)
            ctx.fill(CGRect(
                x: barArea.minX + CGFloat(idx) * blockW,
                y: barArea.minY + barArea.height * 0.48,
                width: blockW - 2,
                height: barArea.height * 0.48
            ))
        }
    }

    // MARK: - Scene 4: Night Neon (Deep Shadow Floor, Intense Streetlamp Halation & Corner CA)

    private static func drawNightNeon(in ctx: CGContext, rect: CGRect, colorSpace: CGColorSpace) {
        let w = rect.width
        let h = rect.height

        // Deep after-hours asphalt & night sky gradient
        drawLinearGradient(
            in: ctx,
            colorSpace: colorSpace,
            colors: [
                CGColor(srgbRed: 0.03, green: 0.04, blue: 0.06, alpha: 1.0),
                CGColor(srgbRed: 0.06, green: 0.08, blue: 0.08, alpha: 1.0),
                CGColor(srgbRed: 0.14, green: 0.15, blue: 0.13, alpha: 1.0)
            ],
            start: CGPoint(x: w * 0.5, y: h),
            end: CGPoint(x: w * 0.5, y: 0)
        )

        // Bright sodium streetlamp & neon specular hotspots (triggers red-orange film halation)
        let lights: [(CGPoint, CGColor)] = [
            (CGPoint(x: w * 0.26, y: h * 0.72), CGColor(srgbRed: 1.0, green: 0.94, blue: 0.80, alpha: 1.0)),
            (CGPoint(x: w * 0.74, y: h * 0.68), CGColor(srgbRed: 1.0, green: 0.42, blue: 0.34, alpha: 1.0)),
            (CGPoint(x: w * 0.50, y: h * 0.48), CGColor(srgbRed: 0.98, green: 0.98, blue: 1.0, alpha: 1.0))
        ]
        for (center, color) in lights {
            drawRadialGradient(
                in: ctx,
                colorSpace: colorSpace,
                colors: [
                    CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),
                    color,
                    CGColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 0.0)
                ],
                startCenter: center,
                startRadius: min(w, h) * 0.02,
                endCenter: center,
                endRadius: min(w, h) * 0.14
            )
        }

        // High-contrast vertical edge markers near corners (tests lateral CA & corner vignette)
        ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.92, blue: 0.90, alpha: 1.0))
        ctx.fill(CGRect(x: w * 0.05, y: h * 0.12, width: w * 0.04, height: h * 0.76))
        ctx.fill(CGRect(x: w * 0.91, y: h * 0.12, width: w * 0.04, height: h * 0.76))
    }

    // MARK: - CoreGraphics Drawing Primitives

    private static func drawLinearGradient(
        in ctx: CGContext,
        colorSpace: CGColorSpace,
        colors: [CGColor],
        start: CGPoint,
        end: CGPoint
    ) {
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil) else {
            return
        }
        ctx.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func drawRadialGradient(
        in ctx: CGContext,
        colorSpace: CGColorSpace,
        colors: [CGColor],
        startCenter: CGPoint,
        startRadius: CGFloat,
        endCenter: CGPoint,
        endRadius: CGFloat
    ) {
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil) else {
            return
        }
        ctx.drawRadialGradient(
            gradient,
            startCenter: startCenter,
            startRadius: startRadius,
            endCenter: endCenter,
            endRadius: endRadius,
            options: [.drawsBeforeStartLocation]
        )
    }

    private static func drawBottomSwatches(in ctx: CGContext, rect: CGRect, colors: [CGColor]) {
        guard !colors.isEmpty else { return }
        let barHeight = rect.height * 0.11
        let swatchWidth = rect.width / CGFloat(colors.count)
        for (index, color) in colors.enumerated() {
            ctx.setFillColor(color)
            ctx.fill(CGRect(
                x: CGFloat(index) * swatchWidth,
                y: 0,
                width: swatchWidth + 0.5,
                height: barHeight
            ))
        }
    }
}
