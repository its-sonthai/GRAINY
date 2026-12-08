import Foundation
import SwiftUI

/// Analog editorial and darkroom color tokens for GRAINY.
/// Emphasizes warm archival paper, muted beige, charcoal, soft umber, desaturated olive, and tungsten film amber.
public enum GrainyColors {
    // Editorial Light Surfaces (Gallery, Explore, Profile, Sheets)
    public static let paperPrimary = Color(red: 0.961, green: 0.949, blue: 0.922)       // #F5F2EB
    public static let paperSecondary = Color(red: 0.918, green: 0.894, blue: 0.843)     // #EAE4D7
    public static let mutedBeige = Color(red: 0.867, green: 0.835, blue: 0.780)         // #DDD5C7

    // Darkroom / Viewfinder Surfaces (Camera Tab & Full-Screen Viewer)
    public static let charcoalPrimary = Color(red: 0.078, green: 0.075, blue: 0.071)    // #141312
    public static let charcoalElevated = Color(red: 0.122, green: 0.114, blue: 0.102)   // #1F1D1A
    public static let anodizedMetal = Color(red: 0.169, green: 0.157, blue: 0.141)      // #2B2824

    // Typography Ink
    public static let inkPrimary = Color(red: 0.110, green: 0.102, blue: 0.090)         // #1C1A17
    public static let inkSecondary = Color(red: 0.388, green: 0.357, blue: 0.322)       // #635B52
    public static let ivoryPrimary = Color(red: 0.957, green: 0.941, blue: 0.910)       // #F4F0E8
    public static let etchedSilver = Color(red: 0.639, green: 0.608, blue: 0.561)       // #A39B8F

    // Restrained Film-Inspired Accents
    public static let softBrown = Color(red: 0.478, green: 0.361, blue: 0.275)          // #7A5C46
    public static let warmLeather = Color(red: 0.608, green: 0.482, blue: 0.384)        // #9B7B62
    public static let desaturatedOlive = Color(red: 0.357, green: 0.396, blue: 0.306)   // #5B654E
    public static let sageOlive = Color(red: 0.490, green: 0.541, blue: 0.427)          // #7D8A6D
    public static let tungstenAmber = Color(red: 0.761, green: 0.478, blue: 0.200)      // #C27A33
    public static let meterAmber = Color(red: 0.851, green: 0.557, blue: 0.263)         // #D98E43
    public static let safelightCrimson = Color(red: 0.651, green: 0.227, blue: 0.180)   // #A63A2E

    // Architectural Hairlines
    public static let hairlineLight = inkPrimary.opacity(0.12)
    public static let hairlineDark = ivoryPrimary.opacity(0.14)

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

/// Editorial serif, engraved camera plate, clean UI sans, and monospaced instrument typography.
public enum GrainyTypography {
    public static let editorialHero = Font.system(.largeTitle, design: .serif).weight(.regular)
    public static let editorialTitle = Font.system(.title2, design: .serif).weight(.regular)
    public static let editorialHeadline = Font.system(.title3, design: .serif).weight(.medium)

    public static let cameraPlate = Font.system(size: 12, weight: .semibold, design: .default)
    public static let sectionKicker = Font.system(size: 11, weight: .semibold, design: .monospaced)
    public static let uiTitle = Font.system(.headline, design: .default).weight(.medium)
    public static let uiBody = Font.system(.subheadline, design: .default)
    public static let uiCaption = Font.system(.caption, design: .default)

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

    public static let printRadius: CGFloat = 3
    public static let controlRadius: CGFloat = 8
    public static let sheetRadius: CGFloat = 12
}
