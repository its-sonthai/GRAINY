import Foundation

/// The five virtual camera families that organize GRAINY's collection.
public enum CameraCategory: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case film
    case ccdDigital
    case disposable
    case experimental
    case videoCinema

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .film: "Film Camera"
        case .ccdDigital: "CCD Digital"
        case .disposable: "Disposable"
        case .experimental: "Experimental"
        case .videoCinema: "Video & Cinema"
        }
    }

    public var shortLabel: String {
        switch self {
        case .film: "FILM"
        case .ccdDigital: "CCD"
        case .disposable: "DISPOSABLE"
        case .experimental: "LAB"
        case .videoCinema: "CINEMA"
        }
    }

    public var editorialDescription: String {
        switch self {
        case .film:
            "Organic silver-halide emulsion curves, warm highlight roll-off, and tactile grain."
        case .ccdDigital:
            "Early-2000s compact digicams with crisp micro-contrast, xenon flash, and CCD color."
        case .disposable:
            "Direct point-and-shoot flash, gritty high-ISO grain, and plastic-lens vignette."
        case .experimental:
            "Half-frame diptychs, double exposures, light leaks, panoramic XPan, and fisheye optics."
        case .videoCinema:
            "Motion formats inspired by VHS camcorders, Super 8, 16mm stocks, and vintage cinema."
        }
    }

    public var plannedCameraNames: [String] {
        switch self {
        case .film:
            ["35mm Color Film", "Soft Portra", "Golden Summer", "Classic Negative", "Black & White", "Expired Film"]
        case .ccdDigital:
            ["2000s Digicam", "CCD Flash", "Y2K Digital", "Vintage Compact", "Early Digital Camera"]
        case .disposable:
            ["Party Camera", "Summer Vacation", "Night Flash", "Random Snapshot"]
        case .experimental:
            ["Half Frame", "Double Exposure", "Light Leak", "Panoramic", "Fisheye"]
        case .videoCinema:
            ["VHS Camcorder", "Super 8", "16mm Film", "Vintage Cinema"]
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
    case ccdLCD
    case portraitGrid
    case disposableMark
    case halfFrameSplit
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
