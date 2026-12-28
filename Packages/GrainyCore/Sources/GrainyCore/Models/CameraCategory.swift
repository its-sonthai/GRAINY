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

    public var id: String { rawValue }

    public var displayLabel: String {
        switch self {
        case .none: "OFF"
        case .quartzAmber: "AMBER"
        case .ccdRed: "RED"
        case .classicWhite: "WHITE"
        }
    }

    public var next: DateStampStyle {
        switch self {
        case .none: .quartzAmber
        case .quartzAmber: .ccdRed
        case .ccdRed: .classicWhite
        case .classicWhite: .none
        }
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
