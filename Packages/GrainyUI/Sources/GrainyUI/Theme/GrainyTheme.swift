import Foundation
import SwiftUI

/// Analog photography & darkroom color tokens for GRAINY.
/// Grounded in deep warm black (#080808), secondary dark charcoal (#191919), elevated graphite (#242424),
/// warm ivory (#F5F2EA), muted silver (#96928B), and restrained warm amber (#D6A064).
public enum GrainyColors {
    // Primary Warm-Black & Charcoal Darkroom Surfaces
    public static let warmBlack = Color(red: 0.031, green: 0.031, blue: 0.031)         // #080808
    public static let charcoalPrimary = Color(red: 0.055, green: 0.055, blue: 0.053)   // #0E0E0D
    public static let darkGraphite = Color(red: 0.098, green: 0.098, blue: 0.098)      // #191919
    public static let charcoalElevated = Color(red: 0.141, green: 0.141, blue: 0.141)  // #242424
    public static let anodizedMetal = Color(red: 0.165, green: 0.161, blue: 0.155)     // #2A2927

    // Editorial Light Surfaces (preserved for contact sheet prints & light accents)
    public static let paperPrimary = Color(red: 0.961, green: 0.949, blue: 0.922)      // #F5F2EB
    public static let paperSecondary = Color(red: 0.918, green: 0.894, blue: 0.843)    // #EAE4D7
    public static let mutedBeige = Color(red: 0.867, green: 0.835, blue: 0.780)        // #DDD5C7

    // Typography Ink — Warm Ivory, Cream & Secondary Silver
    public static let inkPrimary = Color(red: 0.098, green: 0.092, blue: 0.086)        // #191716
    public static let inkSecondary = Color(red: 0.388, green: 0.357, blue: 0.322)      // #635B52
    public static let warmWhite = Color(red: 0.961, green: 0.949, blue: 0.918)         // #F5F2EA
    public static let ivoryPrimary = Color(red: 0.961, green: 0.949, blue: 0.918)      // #F5F2EA
    public static let cream = Color(red: 0.890, green: 0.859, blue: 0.808)             // #E3DBCE
    public static let etchedSilver = Color(red: 0.588, green: 0.573, blue: 0.545)      // #96928B
    public static let mutedSilver = Color(red: 0.451, green: 0.435, blue: 0.412)       // #736F69

    // Restrained Film-Inspired Accents
    public static let softBrown = Color(red: 0.478, green: 0.361, blue: 0.275)         // #7A5C46
    public static let warmLeather = Color(red: 0.608, green: 0.482, blue: 0.384)       // #9B7B62
    public static let desaturatedOlive = Color(red: 0.357, green: 0.396, blue: 0.306)  // #5B654E
    public static let sageOlive = Color(red: 0.490, green: 0.541, blue: 0.427)         // #7D8A6D
    public static let tungstenAmber = Color(red: 0.780, green: 0.541, blue: 0.294)     // #C78A4B
    public static let meterAmber = Color(red: 0.839, green: 0.627, blue: 0.392)        // #D6A064
    public static let safelightCrimson = Color(red: 0.745, green: 0.235, blue: 0.192)  // #BE3C31

    // Subtle Hairlines
    public static let hairlineLight = inkPrimary.opacity(0.12)
    public static let hairlineDark = Color.white.opacity(0.10)
    public static let hairlineSubtle = Color.white.opacity(0.07)

    /// Parses a 6-character RGB hex string such as "#C27A33" or "C27A33".
    public static func fromHex(_ hex: String, fallback: Color = softBrown) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return fallback
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

/// Consistent SF Pro + restrained SF Mono typography hierarchy.
/// - Primary UI font (`design: .default` / SF Pro): titles, section headings, option labels, buttons,
///   and all Vietnamese/localized copy (ensuring full Unicode diacritic coverage with zero fallback).
/// - Secondary technical font (`design: .monospaced` / SF Mono): reserved strictly for numerical values,
///   exposure readouts, white-balance coordinates, and compact ASCII metadata codes.
public enum GrainyTypography {
    public static let cameraDisplay = Font.system(size: 28, weight: .light, design: .default)
    public static let editorialHero = Font.system(size: 30, weight: .light, design: .default)
    public static let editorialTitle = Font.system(size: 22, weight: .medium, design: .default)
    public static let editorialHeadline = Font.system(size: 17, weight: .semibold, design: .default)

    public static let screenTitle = Font.system(size: 17, weight: .semibold, design: .default)
    public static let cameraPlate = Font.system(size: 12.5, weight: .semibold, design: .default)
    public static let sectionKicker = Font.system(size: 11, weight: .semibold, design: .default)
    public static let uiTitle = Font.system(size: 15, weight: .medium, design: .default)
    public static let optionLabel = Font.system(size: 13, weight: .medium, design: .default)
    public static let uiBody = Font.system(size: 14, weight: .regular, design: .default)
    public static let uiCaption = Font.system(size: 12, weight: .regular, design: .default)
    public static let primaryAction = Font.system(size: 14, weight: .semibold, design: .default)

    // SF Pro with tabular fixed-width digits: aligns ISO/Kelvin/EV/WB readouts cleanly
    // while guaranteeing 100% native Vietnamese Unicode diacritic rendering with zero fallback.
    public static let instrumentReadout = Font.system(size: 12, weight: .medium, design: .default).monospacedDigit()
    public static let instrumentSmall = Font.system(size: 10.5, weight: .medium, design: .default).monospacedDigit()
}

public enum GrainySpacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let sm: CGFloat = 12
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 24
    public static let xl: CGFloat = 32

    public static let printRadius: CGFloat = 4
    public static let controlRadius: CGFloat = 10
    public static let sheetRadius: CGFloat = 16
}
