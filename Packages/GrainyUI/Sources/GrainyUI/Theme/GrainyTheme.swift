import Foundation
import SwiftUI

/// Analog photography & darkroom color tokens for GRAINY.
/// Grounded in warm black, charcoal, dark graphite, warm white, cream, muted silver, and subtle amber.
public enum GrainyColors {
    // Primary Warm-Black & Graphite Darkroom Surfaces
    public static let warmBlack = Color(red: 0.039, green: 0.037, blue: 0.035)         // #0A0909
    public static let charcoalPrimary = Color(red: 0.055, green: 0.053, blue: 0.050)   // #0E0D0D
    public static let darkGraphite = Color(red: 0.098, green: 0.094, blue: 0.088)      // #191816
    public static let charcoalElevated = Color(red: 0.114, green: 0.109, blue: 0.102)  // #1D1C1A
    public static let anodizedMetal = Color(red: 0.157, green: 0.149, blue: 0.137)     // #282623

    // Editorial Light Surfaces (preserved for contact sheet prints & light accents)
    public static let paperPrimary = Color(red: 0.961, green: 0.949, blue: 0.922)      // #F5F2EB
    public static let paperSecondary = Color(red: 0.918, green: 0.894, blue: 0.843)    // #EAE4D7
    public static let mutedBeige = Color(red: 0.867, green: 0.835, blue: 0.780)        // #DDD5C7

    // Typography Ink — Warm White, Cream & Muted Silver
    public static let inkPrimary = Color(red: 0.098, green: 0.092, blue: 0.086)        // #191716
    public static let inkSecondary = Color(red: 0.388, green: 0.357, blue: 0.322)      // #635B52
    public static let warmWhite = Color(red: 0.969, green: 0.957, blue: 0.933)         // #F7F4EE
    public static let ivoryPrimary = Color(red: 0.949, green: 0.933, blue: 0.902)      // #F2EEE6
    public static let cream = Color(red: 0.890, green: 0.859, blue: 0.808)             // #E3DBCE
    public static let etchedSilver = Color(red: 0.608, green: 0.584, blue: 0.549)      // #9B958C
    public static let mutedSilver = Color(red: 0.451, green: 0.431, blue: 0.404)       // #736E67

    // Restrained Film-Inspired Accents
    public static let softBrown = Color(red: 0.478, green: 0.361, blue: 0.275)         // #7A5C46
    public static let warmLeather = Color(red: 0.608, green: 0.482, blue: 0.384)       // #9B7B62
    public static let desaturatedOlive = Color(red: 0.357, green: 0.396, blue: 0.306)  // #5B654E
    public static let sageOlive = Color(red: 0.490, green: 0.541, blue: 0.427)         // #7D8A6D
    public static let tungstenAmber = Color(red: 0.780, green: 0.498, blue: 0.220)     // #C77F38
    public static let meterAmber = Color(red: 0.863, green: 0.573, blue: 0.282)        // #DC9248
    public static let safelightCrimson = Color(red: 0.745, green: 0.235, blue: 0.192)  // #BE3C31

    // Subtle Hairlines
    public static let hairlineLight = inkPrimary.opacity(0.12)
    public static let hairlineDark = Color.white.opacity(0.10)
    public static let hairlineSubtle = Color.white.opacity(0.06)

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

/// Clean modern sans-serif typography paired with restrained small uppercase camera markings
/// and monospaced exposure/instrument readouts.
public enum GrainyTypography {
    public static let cameraDisplay = Font.system(size: 28, weight: .light, design: .default)
    public static let editorialHero = Font.system(size: 30, weight: .light, design: .default)
    public static let editorialTitle = Font.system(size: 22, weight: .regular, design: .default)
    public static let editorialHeadline = Font.system(size: 17, weight: .medium, design: .default)

    public static let cameraPlate = Font.system(size: 12, weight: .semibold, design: .default)
    public static let sectionKicker = Font.system(size: 10.5, weight: .medium, design: .monospaced)
    public static let uiTitle = Font.system(size: 15, weight: .medium, design: .default)
    public static let uiBody = Font.system(size: 14, weight: .regular, design: .default)
    public static let uiCaption = Font.system(size: 12, weight: .regular, design: .default)

    public static let instrumentReadout = Font.system(size: 12, weight: .medium, design: .monospaced)
    public static let instrumentSmall = Font.system(size: 10, weight: .medium, design: .monospaced)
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
