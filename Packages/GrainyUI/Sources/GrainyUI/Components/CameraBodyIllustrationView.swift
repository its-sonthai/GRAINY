import Foundation
import GrainyCore
import SwiftUI

/// Hardware-inspired vector camera body illustration tailored to each CameraBodyStyle.
/// Evokes anodized aluminum top plates, leatherette grips, rangefinder/SLR viewfinders,
/// twin-lens 6x6 optics, compact digicams, and instant cameras without relying on generic icons.
public struct CameraBodyIllustrationView: View {
    private let style: CameraBodyStyle
    private let accentHex: String
    private let focalLengthMM: Int
    private let badgeCode: String
    private let compact: Bool

    public init(
        style: CameraBodyStyle,
        accentHex: String,
        focalLengthMM: Int,
        badgeCode: String,
        compact: Bool = false
    ) {
        self.style = style
        self.accentHex = accentHex
        self.focalLengthMM = focalLengthMM
        self.badgeCode = badgeCode
        self.compact = compact
    }

    private var accentColor: Color {
        GrainyColors.fromHex(accentHex)
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                switch style {
                case .mediumFormat:
                    mediumFormatTLRBody(w: w, h: h)
                case .instantSquare:
                    instantCameraBody(w: w, h: h)
                case .cinema16mm:
                    cinemaBody(w: w, h: h)
                case .digitalXT, .classicSLR, .nightFilm:
                    slrPentaprismBody(w: w, h: h, isDigital: style == .digitalXT)
                case .digitalGFX:
                    gfxMediumDigitalBody(w: w, h: h)
                case .disposablePlastic, .retroFlash:
                    disposableBody(w: w, h: h)
                case .ccdCompact, .earlyDigicam:
                    ccdDigicamBody(w: w, h: h)
                default:
                    rangefinderBody(w: w, h: h)
                }
            }
            .frame(width: w, height: h)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Rangefinder / X100 / X-Pro / Compact 35 / Half-Frame / Soft Focus

    private func rangefinderBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.88, h * 1.62)
        let bodyH = bodyW * 0.60
        let isSilverTop = (style == .digitalX100 || style == .vintageCompact || style == .halfFrame)
        let topPlateColor = isSilverTop ? Color(white: 0.76) : Color(white: 0.16)
        let leatherColor = (style == .vintageCompact) ? Color(red: 0.16, green: 0.14, blue: 0.13) : Color(white: 0.10)

        return ZStack {
            // Top mechanical dials
            HStack(spacing: bodyW * 0.05) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(topPlateColor.opacity(0.85))
                    .frame(width: bodyW * 0.14, height: bodyH * 0.12)
                Spacer()
                Circle()
                    .fill(accentColor)
                    .frame(width: bodyW * 0.08, height: bodyW * 0.08)
                RoundedRectangle(cornerRadius: 2)
                    .fill(topPlateColor.opacity(0.9))
                    .frame(width: bodyW * 0.15, height: bodyH * 0.13)
            }
            .frame(width: bodyW * 0.82)
            .offset(y: -bodyH * 0.54)

            // Main chassis
            VStack(spacing: 0) {
                // Top plate
                ZStack {
                    topPlateColor
                    HStack {
                        // Optical viewfinder window
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.black.opacity(0.82))
                            .overlay(
                                RoundedRectangle(cornerRadius: 2)
                                    .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.8)
                            )
                            .frame(width: bodyW * 0.16, height: bodyH * 0.20)
                            .padding(.leading, bodyW * 0.09)

                        // Rangefinder secondary window
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(accentColor.opacity(0.55))
                            .frame(width: bodyW * 0.06, height: bodyH * 0.13)

                        Spacer()

                        if !compact {
                            Text(badgeCode)
                                .font(.system(size: max(7, bodyH * 0.11), weight: .semibold, design: .monospaced))
                                .foregroundStyle(isSilverTop ? Color.black.opacity(0.65) : GrainyColors.ivoryPrimary.opacity(0.75))
                                .padding(.trailing, bodyW * 0.08)
                        }
                    }
                }
                .frame(height: bodyH * 0.34)

                // Leatherette grip lower body
                ZStack {
                    leatherColor
                    HStack {
                        Spacer()
                        RoundedRectangle(cornerRadius: 2)
                            .fill(accentColor.opacity(0.85))
                            .frame(width: bodyW * 0.035, height: bodyH * 0.34)
                            .padding(.trailing, bodyW * 0.08)
                    }
                }
                .frame(height: bodyH * 0.66)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.12))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.12)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            )

            // Lens barrel
            lensAssembly(diameter: bodyH * 0.70, ringColor: isSilverTop ? Color(white: 0.72) : Color(white: 0.24))
                .offset(x: style == .digitalX100 || style == .digitalXPro ? -bodyW * 0.04 : 0, y: bodyH * 0.08)
        }
    }

    // MARK: - SLR Pentaprism / X-T Classic / Classic SLR / Night Film 800T

    private func slrPentaprismBody(w: CGFloat, h: CGFloat, isDigital: Bool) -> some View {
        let bodyW = min(w * 0.88, h * 1.58)
        let bodyH = bodyW * 0.56
        let metal = (style == .classicSLR) ? Color(white: 0.74) : Color(white: 0.16)

        return ZStack {
            // Pentaprism EVF hump
            UnevenRoundedRectangle(
                topLeadingRadius: bodyH * 0.14,
                bottomLeadingRadius: 2,
                bottomTrailingRadius: 2,
                topTrailingRadius: bodyH * 0.14
            )
            .fill(metal)
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
            )
            .frame(width: bodyW * 0.34, height: bodyH * 0.36)
            .offset(y: -bodyH * 0.54)

            // Dual mechanical dials flanking prism
            HStack {
                RoundedRectangle(cornerRadius: 2)
                    .fill(metal.opacity(0.9))
                    .frame(width: bodyW * 0.14, height: bodyH * 0.14)
                Spacer()
                RoundedRectangle(cornerRadius: 2)
                    .fill(metal.opacity(0.9))
                    .frame(width: bodyW * 0.14, height: bodyH * 0.14)
            }
            .frame(width: bodyW * 0.78)
            .offset(y: -bodyH * 0.54)

            // Body chassis
            VStack(spacing: 0) {
                metal.frame(height: bodyH * 0.24)
                Color(white: 0.09).frame(height: bodyH * 0.76)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.10))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.10)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            )

            // Accent stripe or red dot cue
            Circle()
                .fill(accentColor)
                .frame(width: bodyW * 0.06, height: bodyW * 0.06)
                .offset(x: bodyW * 0.34, y: -bodyH * 0.18)

            // Large prime lens
            lensAssembly(diameter: bodyH * 0.80, ringColor: isDigital ? Color(white: 0.28) : Color(white: 0.62))
                .offset(y: bodyH * 0.06)
        }
    }

    // MARK: - GFX Digital Medium Format

    private func gfxMediumDigitalBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.88, h * 1.50)
        let bodyH = bodyW * 0.64

        return ZStack {
            // Chunky EVF housing
            RoundedRectangle(cornerRadius: 5)
                .fill(Color(white: 0.17))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                .frame(width: bodyW * 0.38, height: bodyH * 0.28)
                .offset(y: -bodyH * 0.50)

            // Magnesium alloy body + sculpted grip
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: bodyH * 0.11)
                    .fill(Color(white: 0.12))
                RoundedRectangle(cornerRadius: bodyH * 0.09)
                    .fill(Color(white: 0.16))
                    .frame(width: bodyW * 0.22)
                    .padding(.vertical, 3)
                    .padding(.leading, 3)
            }
            .frame(width: bodyW, height: bodyH)
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.11)
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
            )

            // Large 4:3 GFX mount lens
            lensAssembly(diameter: bodyH * 0.82, ringColor: accentColor.opacity(0.75))
                .offset(x: bodyW * 0.05, y: bodyH * 0.04)
        }
    }

    // MARK: - Medium Format 6x6 TLR

    private func mediumFormatTLRBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyH = min(h * 0.86, w * 0.92)
        let bodyW = bodyH * 0.74

        return ZStack {
            // Waist-level finder hood
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(white: 0.22))
                .frame(width: bodyW * 0.78, height: bodyH * 0.18)
                .offset(y: -bodyH * 0.48)

            // Tall 6x6 chassis
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(white: 0.11))
                .frame(width: bodyW, height: bodyH * 0.86)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                )
                .offset(y: bodyH * 0.04)

            // Vertical twin-lens pair (viewing + taking)
            VStack(spacing: bodyH * 0.05) {
                lensAssembly(diameter: bodyW * 0.44, ringColor: Color(white: 0.65), showLabel: false)
                lensAssembly(diameter: bodyW * 0.50, ringColor: accentColor.opacity(0.85), showLabel: false)
            }
            .offset(y: bodyH * 0.06)
        }
    }

    // MARK: - Instant 600 Square Camera

    private func instantCameraBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyH = min(h * 0.84, w * 0.84)
        let bodyW = bodyH * 1.02

        return ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(red: 0.92, green: 0.90, blue: 0.85))
                .frame(width: bodyW, height: bodyH)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.black.opacity(0.18), lineWidth: 1)
                )

            // Classic rainbow/amber stripe
            HStack(spacing: 0) {
                Color(red: 0.84, green: 0.28, blue: 0.22)
                Color(red: 0.88, green: 0.56, blue: 0.22)
                Color(red: 0.86, green: 0.76, blue: 0.30)
                Color(red: 0.34, green: 0.58, blue: 0.44)
                Color(red: 0.28, green: 0.48, blue: 0.68)
            }
            .frame(width: bodyW * 0.14, height: bodyH * 0.34)
            .offset(y: bodyH * 0.28)

            // Flash bar top-left
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(white: 0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.white.opacity(0.75))
                        .padding(3)
                )
                .frame(width: bodyW * 0.34, height: bodyH * 0.16)
                .offset(x: -bodyW * 0.24, y: -bodyH * 0.32)

            // Red shutter button
            Circle()
                .fill(GrainyColors.safelightCrimson)
                .frame(width: bodyW * 0.14, height: bodyW * 0.14)
                .offset(x: bodyW * 0.32, y: bodyH * 0.08)

            // Central lens
            lensAssembly(diameter: bodyW * 0.40, ringColor: Color(white: 0.20), showLabel: false)
                .offset(y: -bodyH * 0.02)

            // Film ejection slot
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color.black.opacity(0.85))
                .frame(width: bodyW * 0.82, height: 3.5)
                .offset(y: bodyH * 0.42)
        }
    }

    // MARK: - Disposable / Retro Flash Body

    private func disposableBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.88, h * 1.66)
        let bodyH = bodyW * 0.54

        return ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(white: 0.11))
                .frame(width: bodyW, height: bodyH)
                .overlay(
                    HStack(spacing: 0) {
                        accentColor.opacity(0.82).frame(width: bodyW * 0.24)
                        Spacer()
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                )

            // Direct flash emitter window
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(white: 0.86))
                .overlay(
                    RoundedRectangle(cornerRadius: 2)
                        .strokeBorder(GrainyColors.meterAmber.opacity(0.8), lineWidth: 1)
                        .padding(2)
                )
                .frame(width: bodyW * 0.22, height: bodyH * 0.24)
                .offset(x: -bodyW * 0.26, y: -bodyH * 0.22)

            // Viewfinder peephole
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.black)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8))
                .frame(width: bodyW * 0.13, height: bodyH * 0.22)
                .offset(x: bodyW * 0.28, y: -bodyH * 0.20)

            // Compact fixed plastic lens
            lensAssembly(diameter: bodyH * 0.54, ringColor: Color(white: 0.30), showLabel: false)
                .offset(y: bodyH * 0.08)
        }
    }

    // MARK: - Early-2000s CCD Compact Digicam

    private func ccdDigicamBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.88, h * 1.62)
        let bodyH = bodyW * 0.58

        return ZStack {
            // Brushed aluminum compact shell
            RoundedRectangle(cornerRadius: bodyH * 0.16)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.78), Color(white: 0.56)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: bodyW, height: bodyH)
                .overlay(
                    RoundedRectangle(cornerRadius: bodyH * 0.16)
                        .strokeBorder(Color.white.opacity(0.45), lineWidth: 1)
                )

            // Xenon flash strip
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(white: 0.94))
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.black.opacity(0.25), lineWidth: 0.6))
                .frame(width: bodyW * 0.22, height: bodyH * 0.14)
                .offset(x: -bodyW * 0.24, y: -bodyH * 0.28)

            // Accent grip stripe
            RoundedRectangle(cornerRadius: 2)
                .fill(accentColor)
                .frame(width: bodyW * 0.06, height: bodyH * 0.62)
                .offset(x: -bodyW * 0.38)

            // Telescoping chrome zoom barrel
            lensAssembly(diameter: bodyH * 0.66, ringColor: Color(white: 0.85))
                .offset(x: bodyW * 0.12, y: bodyH * 0.05)
        }
    }

    // MARK: - 16mm Cinema Body

    private func cinemaBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.88, h * 1.56)
        let bodyH = bodyW * 0.54

        return ZStack {
            // Dual 16mm film magazine spools on top
            HStack(spacing: bodyW * 0.04) {
                Circle()
                    .fill(Color(white: 0.18))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
                    .frame(width: bodyH * 0.44, height: bodyH * 0.44)
                Circle()
                    .fill(Color(white: 0.18))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
                    .frame(width: bodyH * 0.44, height: bodyH * 0.44)
            }
            .offset(x: -bodyW * 0.08, y: -bodyH * 0.50)

            RoundedRectangle(cornerRadius: 5)
                .fill(Color(white: 0.13))
                .frame(width: bodyW, height: bodyH)
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(accentColor.opacity(0.5), lineWidth: 1)
                )

            // Cine turret prime lens
            lensAssembly(diameter: bodyH * 0.68, ringColor: accentColor.opacity(0.75))
                .offset(x: bodyW * 0.16, y: bodyH * 0.02)
        }
    }

    // MARK: - Shared Multi-Ring Optical Lens Barrel

    private func lensAssembly(diameter: CGFloat, ringColor: Color, showLabel: Bool = true) -> some View {
        ZStack {
            Circle()
                .fill(Color(white: 0.14))
                .frame(width: diameter, height: diameter)
                .overlay(
                    Circle()
                        .strokeBorder(ringColor, lineWidth: max(1.5, diameter * 0.06))
                )

            Circle()
                .fill(Color(white: 0.06))
                .frame(width: diameter * 0.72, height: diameter * 0.72)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                )

            // Optical multi-coating reflection
            Circle()
                .fill(
                    RadialGradient(
                        colors: [accentColor.opacity(0.45), Color.blue.opacity(0.16), Color.black.opacity(0.95)],
                        center: .topLeading,
                        startRadius: 1,
                        endRadius: diameter * 0.34
                    )
                )
                .frame(width: diameter * 0.48, height: diameter * 0.48)

            Circle()
                .fill(Color.white.opacity(0.55))
                .frame(width: diameter * 0.11, height: diameter * 0.11)
                .offset(x: -diameter * 0.10, y: -diameter * 0.10)

            if showLabel && !compact && diameter >= 36 {
                Text("\(focalLengthMM)mm")
                    .font(.system(size: max(6, diameter * 0.13), weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.65))
                    .offset(y: diameter * 0.34)
            }
        }
    }
}
