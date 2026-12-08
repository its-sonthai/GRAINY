import GrainyCore

#if canImport(UIKit)
import UIKit
#endif

/// Mechanical tactile feedback engine synchronized with camera dials, camera switches, and shutter releases.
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
        generator.impactOccurred(intensity: 0.75)
        #endif
    }

    public static func shutterRelease(style: ShutterFeedbackStyle, enabled: Bool = true) {
        guard enabled else { return }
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
}
