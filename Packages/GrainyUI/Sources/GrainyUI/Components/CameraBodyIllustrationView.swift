import Foundation
import GrainyCore
import SwiftUI

/// Studio-lit, dimensional vector camera body illustration crafted for every CameraBodyStyle.
/// Inspired by collectible miniature physical cameras with brushed anodized aluminum, textured
/// leatherette, multi-coated optical glass reflections, machined dials, and consistent frontal perspective.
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
                case .digitalX100:
                    x100SilverRangefinderBody(w: w, h: h)
                case .digitalXPro:
                    xProStealthRangefinderBody(w: w, h: h)
                case .digitalXT:
                    slrPentaprismBody(w: w, h: h, finish: .matteBlackDigital)
                case .digitalGFX:
                    gfxMediumDigitalBody(w: w, h: h)
                case .classicSLR:
                    slrPentaprismBody(w: w, h: h, finish: .classicChrome)
                case .nightFilm:
                    slrPentaprismBody(w: w, h: h, finish: .tungstenStealth)
                case .mediumFormat:
                    mediumFormatTLRBody(w: w, h: h)
                case .instantSquare:
                    instantCameraBody(w: w, h: h)
                case .cinema16mm:
                    cinemaBody(w: w, h: h)
                case .disposablePlastic:
                    disposableBody(w: w, h: h, isPartyFlash: false)
                case .retroFlash:
                    disposableBody(w: w, h: h, isPartyFlash: true)
                case .ccdCompact:
                    ccdDigicamBody(w: w, h: h, mpBadge: "5.0", isChampagne: false)
                case .earlyDigicam:
                    ccdDigicamBody(w: w, h: h, mpBadge: "3.2", isChampagne: true)
                case .vintageCompact:
                    vintageCompactBody(w: w, h: h)
                case .halfFrame:
                    halfFrameBody(w: w, h: h)
                case .softFocus:
                    softFocusPastelBody(w: w, h: h)
                case .pointAndShoot35:
                    pointAndShoot35Body(w: w, h: h)
                }
            }
            .frame(width: w, height: h)
            .shadow(color: Color.black.opacity(compact ? 0.45 : 0.62), radius: compact ? 6 : 18, x: 0, y: compact ? 4 : 12)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Metallic & Material Gradients

    private var brushedSilverTop: LinearGradient {
        LinearGradient(
            colors: [
                Color(white: 0.90),
                Color(white: 0.78),
                Color(white: 0.65),
                Color(white: 0.74)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var brushedSilverHorizontal: LinearGradient {
        LinearGradient(
            colors: [
                Color(white: 0.64),
                Color(white: 0.88),
                Color(white: 0.74),
                Color(white: 0.86),
                Color(white: 0.60)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var champagneMetal: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.84, green: 0.80, blue: 0.73),
                Color(red: 0.72, green: 0.67, blue: 0.59),
                Color(red: 0.60, green: 0.55, blue: 0.48)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var anodizedBlackMetal: LinearGradient {
        LinearGradient(
            colors: [
                Color(white: 0.25),
                Color(white: 0.16),
                Color(white: 0.11)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var leatheretteDark: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.14, green: 0.135, blue: 0.13),
                Color(red: 0.085, green: 0.082, blue: 0.08),
                Color(red: 0.11, green: 0.105, blue: 0.10)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var warmTanLeather: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.44, green: 0.30, blue: 0.20),
                Color(red: 0.31, green: 0.20, blue: 0.13),
                Color(red: 0.36, green: 0.24, blue: 0.16)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: - 1. X100 Vintage (Brushed Silver Rangefinder + Red Soft Release Pin)

    private func x100SilverRangefinderBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.86, h * 1.48)
        let bodyH = bodyW * 0.60

        return ZStack {
            // Iconic red soft-release shutter pin & machined top dials
            HStack(alignment: .bottom, spacing: 0) {
                // Machined shutter button with signature red ball pin
                VStack(spacing: 0) {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(red: 1.0, green: 0.34, blue: 0.26), Color(red: 0.72, green: 0.10, blue: 0.08)],
                                center: .topLeading,
                                startRadius: 1,
                                endRadius: bodyW * 0.07
                            )
                        )
                        .frame(width: bodyW * 0.095, height: bodyW * 0.095)
                        .shadow(color: Color.black.opacity(0.45), radius: 2, y: 1)
                    Rectangle()
                        .fill(Color(white: 0.76))
                        .frame(width: max(2, bodyW * 0.022), height: bodyH * 0.09)
                }
                .padding(.leading, bodyW * 0.14)

                Spacer()

                // Hot shoe + exposure dial
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(brushedSilverTop)
                    .frame(width: bodyW * 0.16, height: bodyH * 0.08)
                Spacer().frame(width: bodyW * 0.08)
                RoundedRectangle(cornerRadius: 2)
                    .fill(brushedSilverHorizontal)
                    .frame(width: bodyW * 0.13, height: bodyH * 0.11)
                    .padding(.trailing, bodyW * 0.10)
            }
            .frame(width: bodyW)
            .offset(y: -bodyH * 0.56)

            // Main rangefinder chassis: Silver top plate + textured dark leatherette + silver base plate
            VStack(spacing: 0) {
                // Brushed silver top plate
                ZStack {
                    brushedSilverHorizontal
                    HStack(spacing: bodyW * 0.03) {
                        Spacer()
                        // Hybrid optical viewfinder glass window
                        RoundedRectangle(cornerRadius: bodyH * 0.04)
                            .fill(
                                LinearGradient(
                                    colors: [Color(white: 0.06), Color(red: 0.12, green: 0.16, blue: 0.22)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: bodyH * 0.04)
                                    .strokeBorder(Color.white.opacity(0.45), lineWidth: max(0.8, bodyH * 0.014))
                            )
                            .overlay(alignment: .topLeading) {
                                Circle()
                                    .fill(Color.white.opacity(0.45))
                                    .frame(width: bodyH * 0.055, height: bodyH * 0.055)
                                    .padding(bodyH * 0.035)
                            }
                            .frame(width: bodyW * 0.15, height: bodyH * 0.19)

                        // Flash diffuser window
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(white: 0.92))
                            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.black.opacity(0.25), lineWidth: 0.6))
                            .frame(width: bodyW * 0.07, height: bodyH * 0.11)
                            .padding(.trailing, bodyW * 0.07)
                    }
                }
                .frame(height: bodyH * 0.27)

                // Dark pebbled leatherette mid-section
                ZStack {
                    leatheretteDark
                    // Subtle top seam highlight
                    VStack {
                        Rectangle().fill(Color.black.opacity(0.45)).frame(height: 1)
                        Spacer()
                        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.75)
                    }

                    // Engraved silver badge at bottom-right
                    if !compact {
                        HStack {
                            Spacer()
                            Text(badgeCode)
                                .font(.system(size: max(6.5, bodyH * 0.09), weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.55))
                                .padding(.trailing, bodyW * 0.065)
                                .padding(.top, bodyH * 0.36)
                        }
                    }
                }
                .frame(height: bodyH * 0.61)

                // Machined silver baseplate
                brushedSilverHorizontal
                    .frame(height: bodyH * 0.12)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.13))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.13)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.55), Color.white.opacity(0.10), Color.black.opacity(0.4)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
            )

            // Recessed silver-bezel prime lens
            premiumLensAssembly(
                diameter: bodyH * 0.78,
                outerBezel: brushedSilverTop,
                coatingTint: Color(red: 0.25, green: 0.65, blue: 0.58),
                secondaryTint: Color(red: 0.45, green: 0.28, blue: 0.72),
                showLabel: !compact
            )
            .offset(x: -bodyW * 0.03, y: bodyH * 0.05)
        }
    }

    // MARK: - 2. X-Pro Range (Stealth Matte Black Rangefinder + Amber/Crimson Soft Release)

    private func xProStealthRangefinderBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.86, h * 1.48)
        let bodyH = bodyW * 0.59

        return ZStack {
            HStack(alignment: .bottom, spacing: 0) {
                // Machined red-ring shutter button
                ZStack {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(anodizedBlackMetal)
                        .frame(width: bodyW * 0.11, height: bodyH * 0.10)
                    Circle()
                        .fill(GrainyColors.safelightCrimson)
                        .frame(width: bodyW * 0.065, height: bodyW * 0.065)
                        .offset(y: -bodyH * 0.055)
                }
                .padding(.leading, bodyW * 0.12)

                Spacer()

                RoundedRectangle(cornerRadius: 2)
                    .fill(anodizedBlackMetal)
                    .frame(width: bodyW * 0.15, height: bodyH * 0.11)
                    .padding(.trailing, bodyW * 0.12)
            }
            .frame(width: bodyW)
            .offset(y: -bodyH * 0.54)

            VStack(spacing: 0) {
                ZStack {
                    anodizedBlackMetal
                    HStack {
                        Spacer()
                        // Stealth OVF window with warm brass border
                        RoundedRectangle(cornerRadius: bodyH * 0.04)
                            .fill(Color.black)
                            .overlay(
                                RoundedRectangle(cornerRadius: bodyH * 0.04)
                                    .strokeBorder(GrainyColors.meterAmber.opacity(0.55), lineWidth: 0.9)
                            )
                            .frame(width: bodyW * 0.16, height: bodyH * 0.19)
                            .padding(.trailing, bodyW * 0.09)
                    }
                }
                .frame(height: bodyH * 0.28)

                ZStack {
                    leatheretteDark
                    HStack {
                        // Sculpted matte grip edge
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.white.opacity(0.05))
                            .frame(width: bodyW * 0.15, height: bodyH * 0.52)
                            .padding(.leading, bodyW * 0.04)
                        Spacer()
                    }
                }
                .frame(height: bodyH * 0.72)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.12))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.12)
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
            )

            premiumLensAssembly(
                diameter: bodyH * 0.80,
                outerBezel: LinearGradient(colors: [Color(white: 0.34), Color(white: 0.16)], startPoint: .top, endPoint: .bottom),
                coatingTint: Color(red: 0.78, green: 0.48, blue: 0.25),
                secondaryTint: Color(red: 0.22, green: 0.45, blue: 0.75),
                showLabel: !compact
            )
            .offset(x: bodyW * 0.04, y: bodyH * 0.05)
        }
    }

    // MARK: - 3. SLR Pentaprism (X-T Classic / Classic SLR / Night Film 800T)

    private enum SLRFinish {
        case classicChrome
        case matteBlackDigital
        case tungstenStealth
    }

    private func slrPentaprismBody(w: CGFloat, h: CGFloat, finish: SLRFinish) -> some View {
        let bodyW = min(w * 0.86, h * 1.46)
        let bodyH = bodyW * 0.56
        let isSilver = (finish == .classicChrome)
        let plateGradient = isSilver ? brushedSilverHorizontal : anodizedBlackMetal

        return ZStack {
            // Sculpted pentaprism EVF/optical hump
            ZStack {
                UnevenRoundedRectangle(
                    topLeadingRadius: bodyH * 0.16,
                    bottomLeadingRadius: 2,
                    bottomTrailingRadius: 2,
                    topTrailingRadius: bodyH * 0.16
                )
                .fill(plateGradient)
                .overlay(
                    UnevenRoundedRectangle(
                        topLeadingRadius: bodyH * 0.16,
                        bottomLeadingRadius: 2,
                        bottomTrailingRadius: 2,
                        topTrailingRadius: bodyH * 0.16
                    )
                    .strokeBorder(Color.white.opacity(isSilver ? 0.5 : 0.22), lineWidth: 0.85)
                )

                // Hot shoe center bar
                RoundedRectangle(cornerRadius: 1)
                    .fill(isSilver ? Color(white: 0.35) : Color(white: 0.32))
                    .frame(width: bodyW * 0.14, height: bodyH * 0.06)
                    .offset(y: -bodyH * 0.14)
            }
            .frame(width: bodyW * 0.36, height: bodyH * 0.36)
            .offset(y: -bodyH * 0.52)

            // Flanking ISO & Shutter mechanical dials
            HStack {
                RoundedRectangle(cornerRadius: 2)
                    .fill(plateGradient)
                    .frame(width: bodyW * 0.14, height: bodyH * 0.14)
                Spacer()
                RoundedRectangle(cornerRadius: 2)
                    .fill(plateGradient)
                    .frame(width: bodyW * 0.14, height: bodyH * 0.14)
            }
            .frame(width: bodyW * 0.80)
            .offset(y: -bodyH * 0.52)

            // Main SLR body
            VStack(spacing: 0) {
                plateGradient.frame(height: bodyH * 0.24)
                leatheretteDark.frame(height: bodyH * 0.65)
                plateGradient.frame(height: bodyH * 0.11)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.11))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.11)
                    .strokeBorder(Color.white.opacity(isSilver ? 0.45 : 0.20), lineWidth: 1)
            )

            // Red / amber mount dot or self-timer lever
            Circle()
                .fill(finish == .tungstenStealth ? GrainyColors.safelightCrimson : accentColor)
                .frame(width: bodyW * 0.062, height: bodyW * 0.062)
                .offset(x: bodyW * 0.33, y: -bodyH * 0.14)

            // Large 50mm / 35mm SLR prime lens
            premiumLensAssembly(
                diameter: bodyH * 0.86,
                outerBezel: isSilver ? brushedSilverTop : LinearGradient(colors: [Color(white: 0.34), Color(white: 0.18)], startPoint: .top, endPoint: .bottom),
                coatingTint: finish == .tungstenStealth ? Color(red: 0.85, green: 0.25, blue: 0.20) : Color(red: 0.35, green: 0.55, blue: 0.85),
                secondaryTint: accentColor,
                showLabel: !compact
            )
            .offset(y: bodyH * 0.05)
        }
    }

    // MARK: - 4. GFX Medium Format Digital

    private func gfxMediumDigitalBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.86, h * 1.44)
        let bodyH = bodyW * 0.64

        return ZStack {
            // Substantial GFX EVF deck
            RoundedRectangle(cornerRadius: bodyH * 0.09)
                .fill(anodizedBlackMetal)
                .overlay(RoundedRectangle(cornerRadius: bodyH * 0.09).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.9))
                .frame(width: bodyW * 0.42, height: bodyH * 0.28)
                .offset(y: -bodyH * 0.48)

            // Sculpted magnesium-alloy body with deep right-hand grip
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: bodyH * 0.12)
                    .fill(anodizedBlackMetal)
                RoundedRectangle(cornerRadius: bodyH * 0.10)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.24), Color(white: 0.13)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: bodyW * 0.24)
                    .padding(.vertical, 3)
                    .padding(.leading, 3)

                // Subtle brass shutter collar on grip
                Circle()
                    .fill(GrainyColors.meterAmber)
                    .frame(width: bodyW * 0.06, height: bodyW * 0.06)
                    .offset(x: bodyW * 0.09, y: -bodyH * 0.30)
            }
            .frame(width: bodyW, height: bodyH)
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.12)
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
            )

            premiumLensAssembly(
                diameter: bodyH * 0.86,
                outerBezel: LinearGradient(colors: [Color(white: 0.38), Color(white: 0.16)], startPoint: .top, endPoint: .bottom),
                coatingTint: Color(red: 0.30, green: 0.72, blue: 0.56),
                secondaryTint: GrainyColors.meterAmber,
                showLabel: !compact
            )
            .offset(x: bodyW * 0.06, y: bodyH * 0.04)
        }
    }

    // MARK: - 5. Medium Format 6x6 TLR (Twin-Lens Reflex)

    private func mediumFormatTLRBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyH = min(h * 0.88, w * 0.92)
        let bodyW = bodyH * 0.70

        return ZStack {
            // Waist-level folding finder hood
            UnevenRoundedRectangle(
                topLeadingRadius: 4,
                bottomLeadingRadius: 1,
                bottomTrailingRadius: 1,
                topTrailingRadius: 4
            )
            .fill(anodizedBlackMetal)
            .overlay(
                UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 4)
                    .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.85)
            )
            .frame(width: bodyW * 0.82, height: bodyH * 0.17)
            .offset(y: -bodyH * 0.45)

            // Tall chrome-trimmed leatherette chassis
            RoundedRectangle(cornerRadius: bodyW * 0.10)
                .fill(leatheretteDark)
                .frame(width: bodyW, height: bodyH * 0.82)
                .overlay(
                    RoundedRectangle(cornerRadius: bodyW * 0.10)
                        .strokeBorder(brushedSilverTop, lineWidth: max(1.5, bodyW * 0.032))
                )
                .offset(y: bodyH * 0.06)

            // Brushed chrome nameplate strip above lenses
            RoundedRectangle(cornerRadius: 2)
                .fill(brushedSilverHorizontal)
                .frame(width: bodyW * 0.62, height: bodyH * 0.075)
                .offset(y: -bodyH * 0.26)

            // Vertical Twin-Lens optics (Viewing + Taking)
            VStack(spacing: bodyH * 0.04) {
                premiumLensAssembly(
                    diameter: bodyW * 0.44,
                    outerBezel: brushedSilverTop,
                    coatingTint: Color(red: 0.35, green: 0.60, blue: 0.82),
                    secondaryTint: Color.purple,
                    showLabel: false
                )
                premiumLensAssembly(
                    diameter: bodyW * 0.50,
                    outerBezel: brushedSilverTop,
                    coatingTint: GrainyColors.meterAmber,
                    secondaryTint: Color(red: 0.25, green: 0.65, blue: 0.55),
                    showLabel: false
                )
            }
            .offset(y: bodyH * 0.09)
        }
    }

    // MARK: - 6. Instant 600 Square Camera (Cream Classic Retro Instant)

    private func instantCameraBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyH = min(h * 0.86, w * 0.86)
        let bodyW = bodyH * 0.96

        return ZStack {
            // Soft sculpted warm-white / cream molded shell (inspired by classic instant cameras)
            RoundedRectangle(cornerRadius: bodyH * 0.18)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.96, green: 0.95, blue: 0.92),
                            Color(red: 0.88, green: 0.85, blue: 0.80),
                            Color(red: 0.80, green: 0.77, blue: 0.72)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: bodyW, height: bodyH)
                .overlay(
                    RoundedRectangle(cornerRadius: bodyH * 0.18)
                        .strokeBorder(Color.white.opacity(0.65), lineWidth: 1.0)
                )

            // Classic rainbow color stripe
            HStack(spacing: 0) {
                Color(red: 0.86, green: 0.26, blue: 0.22)
                Color(red: 0.90, green: 0.54, blue: 0.20)
                Color(red: 0.92, green: 0.78, blue: 0.28)
                Color(red: 0.34, green: 0.62, blue: 0.44)
                Color(red: 0.26, green: 0.48, blue: 0.72)
            }
            .frame(width: bodyW * 0.13, height: bodyH * 0.34)
            .offset(y: bodyH * 0.28)

            // Recessed optical viewfinder + xenon flash top
            HStack(spacing: bodyW * 0.08) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(white: 0.96))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.black.opacity(0.22), lineWidth: 0.8))
                    .frame(width: bodyW * 0.28, height: bodyH * 0.14)

                Spacer()

                Circle()
                    .fill(Color(white: 0.12))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                    .frame(width: bodyW * 0.13, height: bodyW * 0.13)
            }
            .frame(width: bodyW * 0.76)
            .offset(y: -bodyH * 0.30)

            // Signature glossy red shutter release button
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(red: 0.96, green: 0.34, blue: 0.28), Color(red: 0.74, green: 0.15, blue: 0.12)],
                        center: .topLeading,
                        startRadius: 1,
                        endRadius: bodyW * 0.09
                    )
                )
                .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 0.75))
                .frame(width: bodyW * 0.14, height: bodyW * 0.14)
                .offset(x: -bodyW * 0.31, y: bodyH * 0.02)

            // Central dark-ring instant lens
            premiumLensAssembly(
                diameter: bodyW * 0.48,
                outerBezel: LinearGradient(colors: [Color(white: 0.30), Color(white: 0.10)], startPoint: .top, endPoint: .bottom),
                coatingTint: Color(red: 0.35, green: 0.58, blue: 0.82),
                secondaryTint: Color(red: 0.72, green: 0.35, blue: 0.52),
                showLabel: false
            )
            .offset(x: bodyW * 0.04, y: bodyH * 0.04)

            // Film ejection slot
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.black.opacity(0.82))
                .frame(width: bodyW * 0.78, height: max(3, bodyH * 0.036))
                .offset(y: bodyH * 0.42)
        }
    }

    // MARK: - 7. Disposable 400 / Retro Flash Body

    private func disposableBody(w: CGFloat, h: CGFloat, isPartyFlash: Bool) -> some View {
        let bodyW = min(w * 0.86, h * 1.54)
        let bodyH = bodyW * 0.55
        let wrapColor = isPartyFlash
            ? LinearGradient(colors: [Color(red: 0.85, green: 0.24, blue: 0.20), Color(red: 0.62, green: 0.14, blue: 0.12)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [accentColor, accentColor.opacity(0.72)], startPoint: .top, endPoint: .bottom)

        return ZStack {
            // Winding thumbwheel top-right
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(white: 0.22))
                .frame(width: bodyW * 0.14, height: bodyH * 0.09)
                .offset(x: bodyW * 0.30, y: -bodyH * 0.52)

            // Matte plastic body with bold graphic film wrap band
            ZStack {
                RoundedRectangle(cornerRadius: bodyH * 0.16)
                    .fill(anodizedBlackMetal)

                HStack(spacing: 0) {
                    wrapColor
                        .frame(width: bodyW * 0.32)
                    Spacer()
                    if isPartyFlash {
                        wrapColor.opacity(0.85)
                            .frame(width: bodyW * 0.16)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.16))
            }
            .frame(width: bodyW, height: bodyH)
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.16)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            )

            // Direct xenon flash lens top-left
            RoundedRectangle(cornerRadius: 4)
                .fill(
                    LinearGradient(colors: [Color(white: 0.96), Color(white: 0.78)], startPoint: .top, endPoint: .bottom)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(GrainyColors.meterAmber.opacity(0.7), lineWidth: 1)
                        .padding(2)
                )
                .frame(width: bodyW * 0.20, height: bodyH * 0.24)
                .offset(x: -bodyW * 0.28, y: -bodyH * 0.20)

            // Optical viewfinder peephole
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.black)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8))
                .frame(width: bodyW * 0.13, height: bodyH * 0.20)
                .offset(x: bodyW * 0.27, y: -bodyH * 0.18)

            // Fixed plastic lens
            premiumLensAssembly(
                diameter: bodyH * 0.58,
                outerBezel: LinearGradient(colors: [Color(white: 0.38), Color(white: 0.14)], startPoint: .top, endPoint: .bottom),
                coatingTint: GrainyColors.meterAmber,
                secondaryTint: Color.blue,
                showLabel: false
            )
            .offset(y: bodyH * 0.06)
        }
    }

    // MARK: - 8. CCD Flash / Digicam 2003 (Brushed Silver Compact + Red MP Badge)

    private func ccdDigicamBody(w: CGFloat, h: CGFloat, mpBadge: String, isChampagne: Bool) -> some View {
        let bodyW = min(w * 0.86, h * 1.54)
        let bodyH = bodyW * 0.58

        return ZStack {
            // Sleek metallic shutter button & zoom rocker
            HStack {
                RoundedRectangle(cornerRadius: 2)
                    .fill(isChampagne ? champagneMetal : brushedSilverTop)
                    .frame(width: bodyW * 0.14, height: bodyH * 0.08)
                Spacer()
            }
            .frame(width: bodyW * 0.76)
            .offset(y: -bodyH * 0.52)

            // Metallic brushed aluminum compact body (directly echoing iconic early-2000s CCD cameras)
            RoundedRectangle(cornerRadius: bodyH * 0.18)
                .fill(isChampagne ? champagneMetal : brushedSilverHorizontal)
                .frame(width: bodyW, height: bodyH)
                .overlay(
                    RoundedRectangle(cornerRadius: bodyH * 0.18)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.75), Color.black.opacity(0.28)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.0
                        )
                )

            // Iconic red Megapixel badge ("5.0" / "3.2") on left face
            RoundedRectangle(cornerRadius: 3)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.90, green: 0.22, blue: 0.20), Color(red: 0.70, green: 0.12, blue: 0.12)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    Text(mpBadge)
                        .font(.system(size: max(6.5, bodyH * 0.15), weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                )
                .frame(width: bodyW * 0.21, height: bodyH * 0.24)
                .offset(x: -bodyW * 0.26, y: -bodyH * 0.04)

            // Slim xenon flash bar top-left
            RoundedRectangle(cornerRadius: 2.5)
                .fill(Color(white: 0.96))
                .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(Color.black.opacity(0.24), lineWidth: 0.6))
                .frame(width: bodyW * 0.20, height: bodyH * 0.12)
                .offset(x: -bodyW * 0.25, y: -bodyH * 0.30)

            // Telescoping chrome zoom lens barrel
            premiumLensAssembly(
                diameter: bodyH * 0.74,
                outerBezel: brushedSilverTop,
                coatingTint: Color(red: 0.24, green: 0.56, blue: 0.92),
                secondaryTint: Color(red: 0.34, green: 0.80, blue: 0.68),
                showLabel: false
            )
            .offset(x: bodyW * 0.15, y: bodyH * 0.04)
        }
    }

    // MARK: - 9. Vintage Compact (Champagne Point & Shoot like Contax / CPM35)

    private func vintageCompactBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.86, h * 1.52)
        let bodyH = bodyW * 0.60

        return ZStack {
            RoundedRectangle(cornerRadius: bodyH * 0.20)
                .fill(champagneMetal)
                .frame(width: bodyW, height: bodyH)
                .overlay(
                    RoundedRectangle(cornerRadius: bodyH * 0.20)
                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 1.0)
                )

            // Sculpted grip curve on right
            RoundedRectangle(cornerRadius: bodyH * 0.14)
                .fill(Color.black.opacity(0.14))
                .frame(width: bodyW * 0.16, height: bodyH * 0.74)
                .offset(x: bodyW * 0.35)

            // Central dark viewfinder bezel
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(white: 0.10))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7))
                .frame(width: bodyW * 0.14, height: bodyH * 0.16)
                .offset(x: 0, y: -bodyH * 0.34)

            // Flash window top-right
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(white: 0.95))
                .frame(width: bodyW * 0.15, height: bodyH * 0.13)
                .offset(x: bodyW * 0.26, y: -bodyH * 0.32)

            // Champagne-ring compact prime lens
            premiumLensAssembly(
                diameter: bodyH * 0.70,
                outerBezel: champagneMetal,
                coatingTint: GrainyColors.meterAmber,
                secondaryTint: Color(red: 0.28, green: 0.56, blue: 0.72),
                showLabel: !compact
            )
            .offset(x: -bodyW * 0.02, y: bodyH * 0.08)
        }
    }

    // MARK: - 10. Half-Frame 72 (Compact Chrome & Warm Leather Half-Frame)

    private func halfFrameBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.84, h * 1.46)
        let bodyH = bodyW * 0.62

        return ZStack {
            VStack(spacing: 0) {
                brushedSilverHorizontal.frame(height: bodyH * 0.26)
                warmTanLeather.frame(height: bodyH * 0.62)
                brushedSilverHorizontal.frame(height: bodyH * 0.12)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.16))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.16)
                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 1)
            )

            // Vertical portrait viewfinder window
            RoundedRectangle(cornerRadius: 2.5)
                .fill(Color.black)
                .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(Color.white.opacity(0.4), lineWidth: 0.75))
                .frame(width: bodyW * 0.10, height: bodyH * 0.18)
                .offset(x: -bodyW * 0.30, y: -bodyH * 0.32)

            premiumLensAssembly(
                diameter: bodyH * 0.70,
                outerBezel: brushedSilverTop,
                coatingTint: Color(red: 0.84, green: 0.56, blue: 0.28),
                secondaryTint: Color(red: 0.32, green: 0.60, blue: 0.52),
                showLabel: false
            )
            .offset(x: bodyW * 0.05, y: bodyH * 0.06)
        }
    }

    // MARK: - 11. Soft Focus / Pastel Portrait Body

    private func softFocusPastelBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.86, h * 1.50)
        let bodyH = bodyW * 0.60

        return ZStack {
            VStack(spacing: 0) {
                brushedSilverHorizontal.frame(height: bodyH * 0.28)
                LinearGradient(
                    colors: [accentColor.opacity(0.85), accentColor.opacity(0.55)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(height: bodyH * 0.60)
                brushedSilverHorizontal.frame(height: bodyH * 0.12)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.16))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.16)
                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 1)
            )

            premiumLensAssembly(
                diameter: bodyH * 0.74,
                outerBezel: brushedSilverTop,
                coatingTint: Color(red: 0.88, green: 0.62, blue: 0.74),
                secondaryTint: Color(red: 0.62, green: 0.74, blue: 0.92),
                showLabel: !compact
            )
            .offset(y: bodyH * 0.05)
        }
    }

    // MARK: - 12. 35mm Point-and-Shoot / Founding Film Classics (Milk & Cream, Golden Summer, Compact 35)

    private func pointAndShoot35Body(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.86, h * 1.50)
        let bodyH = bodyW * 0.59

        return ZStack {
            // Top advance dial + shutter release
            HStack {
                RoundedRectangle(cornerRadius: 2)
                    .fill(brushedSilverTop)
                    .frame(width: bodyW * 0.13, height: bodyH * 0.10)
                Spacer()
                Circle()
                    .fill(accentColor)
                    .frame(width: bodyW * 0.075, height: bodyW * 0.075)
                RoundedRectangle(cornerRadius: 2)
                    .fill(brushedSilverTop)
                    .frame(width: bodyW * 0.13, height: bodyH * 0.10)
            }
            .frame(width: bodyW * 0.76)
            .offset(y: -bodyH * 0.53)

            VStack(spacing: 0) {
                ZStack {
                    brushedSilverHorizontal
                    HStack {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.black)
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.4), lineWidth: 0.8))
                            .frame(width: bodyW * 0.15, height: bodyH * 0.17)
                            .padding(.leading, bodyW * 0.09)
                        Spacer()
                        RoundedRectangle(cornerRadius: 2)
                            .fill(accentColor.opacity(0.9))
                            .frame(width: bodyW * 0.09, height: bodyH * 0.10)
                            .padding(.trailing, bodyW * 0.09)
                    }
                }
                .frame(height: bodyH * 0.28)

                leatheretteDark.frame(height: bodyH * 0.60)
                brushedSilverHorizontal.frame(height: bodyH * 0.12)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.14))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.14)
                    .strokeBorder(Color.white.opacity(0.40), lineWidth: 1)
            )

            premiumLensAssembly(
                diameter: bodyH * 0.76,
                outerBezel: brushedSilverTop,
                coatingTint: accentColor,
                secondaryTint: Color(red: 0.30, green: 0.52, blue: 0.78),
                showLabel: !compact
            )
            .offset(y: bodyH * 0.05)
        }
    }

    // MARK: - 13. 16mm Cinema Body (Bold Cine Yellow/Charcoal Profile inspired by Vintage 8mm/16mm)

    private func cinemaBody(w: CGFloat, h: CGFloat) -> some View {
        let bodyW = min(w * 0.84, h * 1.44)
        let bodyH = bodyW * 0.58

        return ZStack {
            // Dual 16mm coaxial magazine reels
            HStack(spacing: bodyW * 0.04) {
                Circle()
                    .fill(anodizedBlackMetal)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                    .frame(width: bodyH * 0.42, height: bodyH * 0.42)
                Circle()
                    .fill(anodizedBlackMetal)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                    .frame(width: bodyH * 0.42, height: bodyH * 0.42)
            }
            .offset(x: -bodyW * 0.10, y: -bodyH * 0.50)

            // Pistol grip stub below
            RoundedRectangle(cornerRadius: 3)
                .fill(anodizedBlackMetal)
                .frame(width: bodyW * 0.16, height: bodyH * 0.22)
                .offset(x: bodyW * 0.04, y: bodyH * 0.56)

            // Two-tone charcoal + cinema amber/yellow chassis
            HStack(spacing: 0) {
                anodizedBlackMetal.frame(width: bodyW * 0.72)
                LinearGradient(
                    colors: [Color(red: 0.96, green: 0.76, blue: 0.18), Color(red: 0.82, green: 0.56, blue: 0.12)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: bodyW * 0.28)
            }
            .frame(width: bodyW, height: bodyH)
            .clipShape(RoundedRectangle(cornerRadius: bodyH * 0.14))
            .overlay(
                RoundedRectangle(cornerRadius: bodyH * 0.14)
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
            )

            // "16" marking on dark side
            Text("16")
                .font(.system(size: max(8, bodyH * 0.28), weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.96, green: 0.76, blue: 0.18))
                .offset(x: -bodyW * 0.22, y: -bodyH * 0.05)

            // Cine prime lens turret
            premiumLensAssembly(
                diameter: bodyH * 0.66,
                outerBezel: LinearGradient(colors: [Color(white: 0.40), Color(white: 0.16)], startPoint: .top, endPoint: .bottom),
                coatingTint: Color(red: 0.95, green: 0.68, blue: 0.20),
                secondaryTint: Color(red: 0.25, green: 0.55, blue: 0.80),
                showLabel: false
            )
            .offset(x: bodyW * 0.18, y: bodyH * 0.02)
        }
    }

    // MARK: - Studio Multi-Coated Optical Lens Barrel

    private func premiumLensAssembly(
        diameter: CGFloat,
        outerBezel: LinearGradient,
        coatingTint: Color,
        secondaryTint: Color,
        showLabel: Bool
    ) -> some View {
        ZStack {
            // Outer machined metallic flange + cast shadow
            Circle()
                .fill(outerBezel)
                .frame(width: diameter, height: diameter)
                .shadow(color: Color.black.opacity(0.55), radius: max(2, diameter * 0.07), y: max(1.5, diameter * 0.04))

            // Recessed knurled focus ring
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.22), Color(white: 0.07), Color(white: 0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: diameter * 0.86, height: diameter * 0.86)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                )

            // Inner aperture baffle step
            Circle()
                .fill(Color(white: 0.05))
                .frame(width: diameter * 0.66, height: diameter * 0.66)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.6)
                )

            // Multi-coated optical glass element with emerald/amber/violet anti-reflective sheen
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            coatingTint.opacity(0.52),
                            secondaryTint.opacity(0.28),
                            Color(white: 0.03)
                        ],
                        center: UnitPoint(x: 0.34, y: 0.32),
                        startRadius: 0.5,
                        endRadius: diameter * 0.32
                    )
                )
                .frame(width: diameter * 0.50, height: diameter * 0.50)

            // Deep central pupil
            Circle()
                .fill(Color.black.opacity(0.86))
                .frame(width: diameter * 0.24, height: diameter * 0.24)

            // Primary curved specular glass highlight
            Circle()
                .fill(Color.white.opacity(0.68))
                .frame(width: diameter * 0.12, height: diameter * 0.12)
                .offset(x: -diameter * 0.11, y: -diameter * 0.11)

            // Secondary subtle internal bounce reflection
            Circle()
                .fill(coatingTint.opacity(0.65))
                .frame(width: diameter * 0.06, height: diameter * 0.06)
                .offset(x: diameter * 0.09, y: diameter * 0.10)

            if showLabel && diameter >= 46 {
                Text("\(focalLengthMM)mm")
                    .font(.system(size: max(6.5, diameter * 0.10), weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .offset(y: diameter * 0.36)
            }
        }
    }
}
