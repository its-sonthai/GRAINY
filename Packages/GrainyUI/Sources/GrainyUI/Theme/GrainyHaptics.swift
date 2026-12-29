import GrainyCore

#if canImport(UIKit)
import UIKit
#endif

#if canImport(AudioToolbox)
import AudioToolbox
#endif

/// Mechanical tactile feedback and subtle camera shutter audio engine
/// synchronized with dials, camera switches, film advance, and shutter releases.
@MainActor
public enum GrainyHaptics {
    public static func dialTick(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
        #endif
    }

    public static func cameraSwitch(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred(intensity: 0.78)
        #endif
    }

    public static func filmAdvance(enabled: Bool = true) {
        guard enabled else { return }
        #if canImport(UIKit)
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.impactOccurred(intensity: 0.65)
        #endif
    }

    public static func shutterRelease(
        style: ShutterFeedbackStyle,
        enabled: Bool = true,
        soundEnabled: Bool = false
    ) {
        if enabled {
            #if canImport(UIKit)
            let impactStyle: UIImpactFeedbackGenerator.FeedbackStyle = switch style {
            case .slrMechanical: .medium
            case .leafShutter: .soft
            case .compactElectronic: .light
            case .disposableSnap: .rigid
            }
            let generator = UIImpactFeedbackGenerator(style: impactStyle)
            generator.impactOccurred()
            #endif
        }

        if soundEnabled {
            GrainySoundPlayer.playShutter(style: style)
        }
    }
}

/// Lightweight system acoustic cues for mechanical shutter clicks and film advance ticks.
@MainActor
public enum GrainySoundPlayer {
    public static func playShutter(style: ShutterFeedbackStyle) {
        #if canImport(AudioToolbox)
        // Standard iOS camera shutter / crisp mechanical tap IDs (respects hardware ringer switch)
        let soundID: SystemSoundID = switch style {
        case .slrMechanical: 1108
        case .leafShutter: 1104
        case .compactElectronic: 1108
        case .disposableSnap: 1105
        }
        AudioServicesPlaySystemSound(soundID)
        #endif
    }

    public static func playDialClick() {
        #if canImport(AudioToolbox)
        AudioServicesPlaySystemSound(1104)
        #endif
    }
}
