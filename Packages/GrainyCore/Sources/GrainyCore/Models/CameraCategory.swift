import Foundation

/// High-level photography collection grouping matching Digital, Analog Film, and Special cameras.
public enum CameraCollectionGroup: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case digital
    case analog
    case special

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .digital: "Digital Cameras"
        case .analog: "Analog Film"
        case .special: "Special Cameras"
        }
    }

    public var shortLabel: String {
        switch self {
        case .digital: "DIGITAL"
        case .analog: "ANALOG"
        case .special: "SPECIAL"
        }
    }

    public var editorialDescription: String {
        switch self {
        case .digital:
            "Fujifilm-inspired digital bodies with customizable film simulations, dynamic range, and custom recipes."
        case .analog:
            "35mm rangefinders, SLRs, disposables, half-frame, medium format, and instant cameras with interchangeable film rolls."
        case .special:
            "CCD digicams, early-2000s compacts, direct-flash party cameras, soft-focus optics, night 800T, and cinema stocks."
        }
    }
}

/// Adaptive shooting workflow mode governing viewfinder telemetry and hardware-inspired controls.
public enum CameraShootingMode: String, Codable, CaseIterable, Hashable, Sendable {
    case digitalSimulation
    case analogFilm
    case instant
    case special
}

/// Hardware illustration silhouette style for each virtual camera body.
public enum CameraBodyStyle: String, Codable, CaseIterable, Hashable, Sendable {
    case digitalX100
    case digitalXPro
    case digitalXT
    case digitalGFX
    case pointAndShoot35
    case disposablePlastic
    case vintageCompact
    case classicSLR
    case halfFrame
    case mediumFormat
    case instantSquare
    case ccdCompact
    case earlyDigicam
    case retroFlash
    case softFocus
    case nightFilm
    case cinema16mm
}

/// Focus mode hint for digital simulation controls (distinguishing hardware AF from simulated focus cues).
public enum FocusControlMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case autoContinuous = "AF-C"
    case singleAF = "AF-S"
    case zoneAF = "ZONE"
    case manualHint = "MF"

    public var id: String { rawValue }
    public var displayLabel: String { rawValue }
}

/// The virtual camera families that organize GRAINY's collection.
public enum CameraCategory: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case digitalSimulation
    case film
    case ccdDigital
    case disposable
    case experimental
    case videoCinema

    public var id: String { rawValue }

    public var collectionGroup: CameraCollectionGroup {
        switch self {
        case .digitalSimulation: .digital
        case .film, .disposable: .analog
        case .ccdDigital, .experimental, .videoCinema: .special
        }
    }

    public var displayName: String {
        switch self {
        case .digitalSimulation: "Digital Simulation"
        case .film: "Film Camera"
        case .ccdDigital: "CCD Digital"
        case .disposable: "Disposable"
        case .experimental: "Experimental"
        case .videoCinema: "Video & Cinema"
        }
    }

    public var shortLabel: String {
        switch self {
        case .digitalSimulation: "DIGITAL"
        case .film: "FILM"
        case .ccdDigital: "CCD"
        case .disposable: "DISPOSABLE"
        case .experimental: "SPECIAL"
        case .videoCinema: "CINEMA"
        }
    }

    public var editorialDescription: String {
        switch self {
        case .digitalSimulation:
            "Fujifilm-inspired digital cameras with real-time film simulations and customizable color recipes."
        case .film:
            "Organic silver-halide emulsion curves, warm highlight roll-off, and tactile grain."
        case .ccdDigital:
            "Early-2000s compact digicams with crisp micro-contrast, xenon flash, and CCD color."
        case .disposable:
            "Direct point-and-shoot flash, gritty high-ISO grain, and plastic-lens vignette."
        case .experimental:
            "Half-frame, medium format, instant, soft-focus, and after-hours specialty optics."
        case .videoCinema:
            "Widescreen cinema formats inspired by 16mm motion stocks and tungsten halation."
        }
    }

    public var plannedCameraNames: [String] {
        switch self {
        case .digitalSimulation:
            ["X100 Vintage", "X-Pro Range", "X-T Classic", "GFX Medium"]
        case .film:
            ["Milk & Cream", "Golden Summer", "Compact 35", "Classic SLR", "Medium 6x6", "Soft Portrait"]
        case .ccdDigital:
            ["CCD Flash", "Digicam 2003"]
        case .disposable:
            ["Disposable 400", "Night Snapshot", "Retro Flash"]
        case .experimental:
            ["Vintage Compact", "Half-Frame 72", "Instant 600", "Soft Focus", "Night Film 800T"]
        case .videoCinema:
            ["Cinema 16mm"]
        }
    }
}

/// Defines how a virtual camera profile is unlocked. Never hardcoded in UI; evaluated by EntitlementServicing.
public enum AccessTier: Codable, Hashable, Sendable {
    case free
    case subscriptionOnly
    case cameraPack(packID: String)

    public var isFree: Bool {
        if case .free = self { return true }
        return false
    }
}

/// Supported optical aspect ratios across still and cinema camera profiles.
public enum AspectRatioPreset: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case fourByThree = "4:3"
    case threeByTwo = "3:2"
    case oneByOne = "1:1"
    case fourByFive = "4:5"
    case sixteenByNine = "16:9"
    case panoramicXPan = "65:24"

    public var id: String { rawValue }
    public var displayLabel: String { rawValue }

    /// Width / Height ratio in portrait viewfinder orientation (or landscape ratio for horizontal framing).
    public var portraitRatio: Double {
        switch self {
        case .fourByThree: 3.0 / 4.0
        case .threeByTwo: 2.0 / 3.0
        case .oneByOne: 1.0
        case .fourByFive: 4.0 / 5.0
        case .sixteenByNine: 9.0 / 16.0
        case .panoramicXPan: 65.0 / 24.0
        }
    }
}

public enum DateStampStyle: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case none
    case quartzAmber
    case ccdRed
    case classicWhite
    case ccdIceBlue

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .none: "OFF"
        case .quartzAmber: "AMBER"
        case .ccdRed: "RED"
        case .classicWhite: "WHITE"
        case .ccdIceBlue: "ICE BLUE"
        }
    }

    public var next: DateStampStyle {
        switch self {
        case .none: .quartzAmber
        case .quartzAmber: .ccdRed
        case .ccdRed: .classicWhite
        case .classicWhite: .none
        case .ccdIceBlue: .none
        }
    }
}

/// Six authentic LED/quartz date stamp typography formats inspired by 1990s–2000s film & CCD cameras.
public enum DateStampFormat: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case apostropheYMD   // '26 12 29
    case spaceMDY        // 12 29 26
    case apostropheMDY   // 12 29 '26
    case dotMDY          // 12.29.26
    case slashDMY        // 29/12/26
    case fullYearDot     // 2026.12.29

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .apostropheYMD: "'26 12 29"
        case .spaceMDY: "12 29 26"
        case .apostropheMDY: "12 29 '26"
        case .dotMDY: "12.29.26"
        case .slashDMY: "29/12/26"
        case .fullYearDot: "2026.12.29"
        }
    }

    public var next: DateStampFormat {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }

    public func format(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let fullY = c.year ?? 2026
        let y2 = fullY % 100
        let m = c.month ?? 1
        let d = c.day ?? 1
        switch self {
        case .apostropheYMD: return String(format: "'%02d %02d %02d", y2, m, d)
        case .spaceMDY: return String(format: "%d %2d %02d", m, d, y2)
        case .apostropheMDY: return String(format: "%d %2d '%02d", m, d, y2)
        case .dotMDY: return String(format: "%02d.%02d.%02d", m, d, y2)
        case .slashDMY: return String(format: "%02d/%02d/%02d", d, m, y2)
        case .fullYearDot: return String(format: "%04d.%02d.%02d", fullY, m, d)
        }
    }
}

/// Corner placement for burned-in quartz/CCD date stamps.
public enum DateStampPosition: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case bottomRight
    case bottomLeft
    case topRight
    case topLeft

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .bottomRight: "Bottom Right"
        case .bottomLeft: "Bottom Left"
        case .topRight: "Top Right"
        case .topLeft: "Top Left"
        }
    }

    public var shortCode: String {
        switch self {
        case .bottomRight: "BR"
        case .bottomLeft: "BL"
        case .topRight: "TR"
        case .topLeft: "TL"
        }
    }

    public var next: DateStampPosition {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}

/// Real GPU-rendered auxiliary lens attachments (Circular Fisheye, Wide Fisheye, Starlight 4-Point Cross,
/// Pro-Mist Dream Glow, ND Filter, Vintage Glass, Warm Prism).
public enum OpticalLensAttachment: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case standard
    case fisheyeCircular
    case fisheyeWide
    case starlight
    case dreamGlow
    case ndFilter
    case vintageGlass
    case warmPrism

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .standard: "Standard"
        case .fisheyeCircular: "Fisheye"
        case .fisheyeWide: "Wide Fish"
        case .starlight: "Starlight"
        case .dreamGlow: "Dream Glow"
        case .ndFilter: "ND Filter"
        case .vintageGlass: "Vintage"
        case .warmPrism: "Prism"
        }
    }

    public var shortCode: String {
        switch self {
        case .standard: "STD"
        case .fisheyeCircular: "FISH"
        case .fisheyeWide: "WFISH"
        case .starlight: "STAR"
        case .dreamGlow: "GLOW"
        case .ndFilter: "ND"
        case .vintageGlass: "VINT"
        case .warmPrism: "PRISM"
        }
    }

    public var accentHex: String {
        switch self {
        case .standard: "#96928B"
        case .fisheyeCircular: "#1E1E1E"
        case .fisheyeWide: "#4E6E8A"
        case .starlight: "#A66CE8"
        case .dreamGlow: "#F0C896"
        case .ndFilter: "#3D444C"
        case .vintageGlass: "#B57B4C"
        case .warmPrism: "#C6643C"
        }
    }

    /// 0 = off, 1 = circular equidistant fisheye with optical circle mask, 2 = full-frame wide fisheye
    public var fisheyeModeCode: Int32 {
        switch self {
        case .fisheyeCircular: 1
        case .fisheyeWide: 2
        default: 0
        }
    }

    /// Brown-Conrady radial distortion coefficient (positive = barrel distortion)
    public var barrelDistortion: Float {
        switch self {
        case .standard, .ndFilter, .starlight, .dreamGlow: 0.0
        case .fisheyeCircular: 0.35
        case .fisheyeWide: 0.42
        case .vintageGlass: 0.14
        case .warmPrism: 0.08
        }
    }

    public var exposureDeltaEV: Float {
        switch self {
        case .ndFilter: -0.60
        case .vintageGlass: -0.05
        default: 0.0
        }
    }

    public var highlightRolloffBoost: Float {
        switch self {
        case .ndFilter: 0.28
        case .dreamGlow: 0.16
        default: 0.0
        }
    }

    public var extraVignette: Float {
        switch self {
        case .standard: 0.0
        case .fisheyeCircular: 0.0
        case .fisheyeWide: 0.18
        case .starlight: 0.04
        case .dreamGlow: 0.06
        case .ndFilter: 0.06
        case .vintageGlass: 0.20
        case .warmPrism: 0.10
        }
    }

    public var extraChromaticAberration: Float {
        switch self {
        case .standard, .ndFilter, .dreamGlow: 0.0
        case .fisheyeCircular: 0.0014
        case .fisheyeWide: 0.0012
        case .starlight: 0.0006
        case .vintageGlass: 0.0009
        case .warmPrism: 0.0018
        }
    }

    public var extraEdgeSoftness: Float {
        switch self {
        case .standard, .ndFilter, .starlight: 0.0
        case .fisheyeCircular, .fisheyeWide: 0.14
        case .dreamGlow: 0.08
        case .vintageGlass: 0.18
        case .warmPrism: 0.12
        }
    }

    public var extraBloom: Float {
        switch self {
        case .dreamGlow: 0.42
        case .starlight: 0.16
        case .warmPrism: 0.16
        case .vintageGlass: 0.06
        default: 0.0
        }
    }

    public var extraHalation: Float {
        switch self {
        case .dreamGlow: 0.22
        case .starlight: 0.08
        default: 0.0
        }
    }

    /// 4-point cross-screen optical diffraction flare intensity on bright specular highlights (0.0 ... 1.0).
    public var starlightIntensity: Float {
        switch self {
        case .starlight: 0.78
        default: 0.0
        }
    }
}

/// Primary capture media mode directly toggleable on the Camera viewfinder (Still Photo vs. Live-Graded Retro Video).
public enum CaptureMediaMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case photo
    case video

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .photo: "PHOTO"
        case .video: "VIDEO"
        }
    }
}

/// Optical film-strip compositing modes for true 2-frame Double Exposure captures.
public enum DoubleExposureBlendMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case screen
    case lighten
    case softBlend

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .screen: "SCREEN"
        case .lighten: "LIGHTEN"
        case .softBlend: "SOFT"
        }
    }

    public var next: DoubleExposureBlendMode {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}

/// Resolution-independent physical instant/Polaroid paper print borders.
public enum InstantFrameStyle: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case none
    case classicWhite
    case iceBlue
    case matcha
    case tangerine
    case blossom
    case obsidianBlack

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: "No Frame"
        case .classicWhite: "Classic White"
        case .iceBlue: "Ice Blue"
        case .matcha: "Matcha"
        case .tangerine: "Tangerine"
        case .blossom: "Blossom"
        case .obsidianBlack: "Obsidian"
        }
    }

    public var shortCode: String {
        switch self {
        case .none: "OFF"
        case .classicWhite: "WHT"
        case .iceBlue: "ICE"
        case .matcha: "MTC"
        case .tangerine: "TNG"
        case .blossom: "BLS"
        case .obsidianBlack: "BLK"
        }
    }

    public var borderHex: String {
        switch self {
        case .none: "#000000"
        case .classicWhite: "#F4F2EC"
        case .iceBlue: "#E6F1FA"
        case .matcha: "#E7F0E4"
        case .tangerine: "#FBF0E2"
        case .blossom: "#F8E5EC"
        case .obsidianBlack: "#171717"
        }
    }

    public var isDarkBorder: Bool {
        self == .obsidianBlack
    }

    public var next: InstantFrameStyle {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}

/// Hardware ISP white balance locking modes applied directly on AVCaptureDevice.
public enum HardwareWhiteBalanceMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case auto
    case daylight
    case cloudy
    case fluorescent
    case incandescent
    case manualKelvin

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: "Auto WB"
        case .daylight: "Daylight"
        case .cloudy: "Cloudy"
        case .fluorescent: "Fluorescent"
        case .incandescent: "Tungsten"
        case .manualKelvin: "Manual K"
        }
    }

    public var shortCode: String {
        switch self {
        case .auto: "AWB"
        case .daylight: "5500K"
        case .cloudy: "6500K"
        case .fluorescent: "4000K"
        case .incandescent: "2800K"
        case .manualKelvin: "MAN"
        }
    }

    public func targetKelvin(customKelvin: Float) -> Float {
        switch self {
        case .auto: 5500
        case .daylight: 5500
        case .cloudy: 6500
        case .fluorescent: 4000
        case .incandescent: 2800
        case .manualKelvin: min(max(customKelvin, 2500), 8000)
        }
    }

    public var next: HardwareWhiteBalanceMode {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}

public enum ViewfinderOverlayStyle: String, Codable, Hashable, Sendable {
    case minimal
    case rangefinderFramelines
    case digitalEVF
    case slrSplitPrism
    case mediumFormatWaist
    case instantFrame
    case ccdLCD
    case portraitGrid
    case disposableMark
    case halfFrameSplit
    case nightMeter
    case super8Gate
}

public enum ShutterFeedbackStyle: String, Codable, Hashable, Sendable {
    case slrMechanical
    case leafShutter
    case compactElectronic
    case disposableSnap
}

public enum FlashMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case off
    case auto
    case on

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .off: "OFF"
        case .auto: "AUTO"
        case .on: "ON"
        }
    }

    public var symbolName: String {
        switch self {
        case .off: "bolt.slash"
        case .auto: "bolt.badge.automatic"
        case .on: "bolt.fill"
        }
    }

    public var next: FlashMode {
        switch self {
        case .off: .auto
        case .auto: .on
        case .on: .off
        }
    }
}

public enum TimerDuration: Int, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case off = 0
    case threeSeconds = 3
    case tenSeconds = 10

    public var id: Int { rawValue }

    public var displayLabel: String {
        switch self {
        case .off: "OFF"
        case .threeSeconds: "3S"
        case .tenSeconds: "10S"
        }
    }

    public var next: TimerDuration {
        switch self {
        case .off: .threeSeconds
        case .threeSeconds: .tenSeconds
        case .tenSeconds: .off
        }
    }
}

public enum CameraLensChoice: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case ultraWide = "0.5x"
    case wide = "1x"
    case telephoto = "2x"
    case front = "FRONT"

    public var id: String { rawValue }
    public var displayLabel: String { rawValue }

    public var zoomFactor: Double {
        switch self {
        case .ultraWide: 0.5
        case .wide: 1.0
        case .telephoto: 2.0
        case .front: 1.0
        }
    }
}
