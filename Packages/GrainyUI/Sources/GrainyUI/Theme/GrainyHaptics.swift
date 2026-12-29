import Foundation
import GrainyCore

#if canImport(UIKit)
import UIKit
#endif

#if canImport(AudioToolbox)
import AudioToolbox
#endif

#if canImport(AVFoundation)
import AVFoundation
#endif

/// Distinct acoustic shutter signatures synthesized via DSP in pure Swift (zero external audio asset bundles).
public enum ShutterSoundProfile: String, CaseIterable, Sendable {
    case slrMechanical
    case leafShutter
    case compactElectronic
    case disposableSnap
    case instantEject
}

/// Mechanical tactile feedback and camera-specific acoustic shutter engine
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
        isInstantCamera: Bool = false,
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
            if isInstantCamera {
                GrainySoundPlayer.play(profile: .instantEject)
            } else {
                GrainySoundPlayer.playShutter(style: style)
            }
        }
    }
}

/// Preloaded DSP-synthesized camera shutter audio player:
/// generates authentic 16-bit PCM WAV buffers per camera mechanism (SLR mirror slap,
/// leaf shutter snick, 2004 CCD piezo chirp, plastic disposable snap, and Polaroid/Instax eject whir)
/// while respecting the iPhone hardware mute switch and mixing politely with background music.
@MainActor
public enum GrainySoundPlayer {
    #if canImport(AVFoundation)
    private static var players: [ShutterSoundProfile: AVAudioPlayer] = [:]
    private static var sessionConfigured = false
    #endif

    public static func playShutter(style: ShutterFeedbackStyle) {
        let profile: ShutterSoundProfile = switch style {
        case .slrMechanical: .slrMechanical
        case .leafShutter: .leafShutter
        case .compactElectronic: .compactElectronic
        case .disposableSnap: .disposableSnap
        }
        play(profile: profile)
    }

    public static func play(profile: ShutterSoundProfile) {
        #if canImport(AVFoundation)
        configureAmbientAudioSessionIfNeeded()
        if let player = cachedPlayer(for: profile) {
            player.currentTime = 0
            player.play()
            return
        }
        #endif

        #if canImport(AudioToolbox)
        let fallbackID: SystemSoundID = switch profile {
        case .slrMechanical, .compactElectronic, .instantEject: 1108
        case .leafShutter: 1104
        case .disposableSnap: 1105
        }
        AudioServicesPlaySystemSound(fallbackID)
        #endif
    }

    public static func playDialClick() {
        #if canImport(AudioToolbox)
        AudioServicesPlaySystemSound(1104)
        #endif
    }

    /// Exposes WAV synthesis for unit testing & verification across all 5 shutter mechanisms.
    public static func synthesizeWAVData(for profile: ShutterSoundProfile) -> Data {
        let sampleRate = 44_100
        let samples: [Float] = switch profile {
        case .slrMechanical: synthesizeMechanicalSLR(sampleRate: sampleRate)
        case .leafShutter: synthesizeLeafShutter(sampleRate: sampleRate)
        case .compactElectronic: synthesizeCCDBeepClick(sampleRate: sampleRate)
        case .disposableSnap: synthesizeDisposableSnap(sampleRate: sampleRate)
        case .instantEject: synthesizeInstantEject(sampleRate: sampleRate)
        }
        return encodeMono16BitWAV(samples: samples, sampleRate: sampleRate)
    }

    #if canImport(AVFoundation)
    private static func configureAmbientAudioSessionIfNeeded() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        #endif
    }

    private static func cachedPlayer(for profile: ShutterSoundProfile) -> AVAudioPlayer? {
        if let existing = players[profile] {
            return existing
        }
        let wavData = synthesizeWAVData(for: profile)
        guard let player = try? AVAudioPlayer(data: wavData) else {
            return nil
        }
        player.volume = profile == .leafShutter ? 0.55 : 0.82
        player.prepareToPlay()
        players[profile] = player
        return player
    }
    #endif

    // MARK: - Deterministic DSP Shutter Waveform Generators

    private static func deterministicNoise(index: Int, seed: UInt64) -> Float {
        var x = UInt64(bitPattern: Int64(index &+ 1)) ^ (seed &* 0x9E37_79B9_7F4A_7C15)
        x ^= x >> 30
        x = x &* 0xBF58_476D_1CE4_E5B9
        x ^= x >> 27
        x = x &* 0x94D0_49BB_1331_11EB
        x ^= x >> 31
        return Float(Int64(bitPattern: x) & 0xFFFF) / 32768.0 - 1.0
    }

    private static func synthesizeMechanicalSLR(sampleRate: Int) -> [Float] {
        let count = Int(0.16 * Double(sampleRate))
        var out = [Float](repeating: 0, count: count)
        let sr = Float(sampleRate)
        for i in 0..<count {
            let t = Float(i) / sr
            var v: Float = 0
            // Crisp curtain transient click (first 4ms)
            if t < 0.004 {
                v += deterministicNoise(index: i, seed: 11) * exp(-t / 0.0012) * 0.95
            }
            // Mirror slap resonance (~760 Hz)
            if t < 0.014 {
                v += sin(2 * .pi * 760 * t) * exp(-t / 0.0028) * 0.48
            }
            // Brass body damped thump (~175 Hz)
            v += sin(2 * .pi * 175 * t) * exp(-t / 0.026) * 0.52
            // Second curtain return click around 42ms
            let t2 = t - 0.042
            if t2 >= 0 && t2 < 0.010 {
                v += (deterministicNoise(index: i, seed: 29) * 0.55 + sin(2 * .pi * 520 * t2) * 0.35) * exp(-t2 / 0.0022)
            }
            out[i] = v
        }
        return out
    }

    private static func synthesizeLeafShutter(sampleRate: Int) -> [Float] {
        let count = Int(0.065 * Double(sampleRate))
        var out = [Float](repeating: 0, count: count)
        let sr = Float(sampleRate)
        for i in 0..<count {
            let t = Float(i) / sr
            let bladeSnick = deterministicNoise(index: i, seed: 47) * exp(-t / 0.0016) * 0.65
            let metallicPing = sin(2 * .pi * 1450 * t) * exp(-t / 0.0045) * 0.30
            let softBody = sin(2 * .pi * 360 * t) * exp(-t / 0.011) * 0.28
            out[i] = bladeSnick + metallicPing + softBody
        }
        return out
    }

    private static func synthesizeCCDBeepClick(sampleRate: Int) -> [Float] {
        let count = Int(0.11 * Double(sampleRate))
        var out = [Float](repeating: 0, count: count)
        let sr = Float(sampleRate)
        for i in 0..<count {
            let t = Float(i) / sr
            var v: Float = 0
            // Crisp electronic shutter tick
            if t < 0.012 {
                v += deterministicNoise(index: i, seed: 73) * exp(-t / 0.002) * 0.50
            }
            // Classic 2004 digicam dual-step piezo confirmation chirp
            if t >= 0.006 && t < 0.036 {
                let dt = t - 0.006
                let env = sin(.pi * dt / 0.030)
                v += sin(2 * .pi * 1960 * dt) * env * 0.36
            } else if t >= 0.040 && t < 0.078 {
                let dt = t - 0.040
                let env = sin(.pi * dt / 0.038)
                v += sin(2 * .pi * 2620 * dt) * env * 0.30
            }
            out[i] = v
        }
        return out
    }

    private static func synthesizeDisposableSnap(sampleRate: Int) -> [Float] {
        let count = Int(0.095 * Double(sampleRate))
        var out = [Float](repeating: 0, count: count)
        let sr = Float(sampleRate)
        for i in 0..<count {
            let t = Float(i) / sr
            // Dry plastic spring release crack + hollow shell resonance
            let crack = deterministicNoise(index: i, seed: 97) * exp(-t / 0.0032) * 0.88
            let hollowShell = sin(2 * .pi * 540 * t) * exp(-t / 0.009) * 0.45
            let subClick = sin(2 * .pi * 260 * t) * exp(-t / 0.015) * 0.30
            out[i] = crack + hollowShell + subClick
        }
        return out
    }

    private static func synthesizeInstantEject(sampleRate: Int) -> [Float] {
        let count = Int(0.32 * Double(sampleRate))
        var out = [Float](repeating: 0, count: count)
        let sr = Float(sampleRate)
        var phase: Float = 0
        for i in 0..<count {
            let t = Float(i) / sr
            var v: Float = 0
            // Soft damped shutter thunk (0..45ms)
            if t < 0.045 {
                let env = sin(.pi * t / 0.045)
                v += (sin(2 * .pi * 150 * t) * 0.60 + deterministicNoise(index: i, seed: 131) * 0.25) * env
            }
            // Instant print roller motor whir (55ms..280ms)
            if t >= 0.055 && t < 0.285 {
                let u = (t - 0.055) / 0.230
                let env = sin(.pi * u)
                let freq = 260.0 + 340.0 * sin(.pi * u)
                phase += 2 * .pi * freq / sr
                let motorHum = sin(phase) * 0.26 + sin(phase * 2.0) * 0.14
                let rollerTexture = deterministicNoise(index: i, seed: 157) * 0.12
                v += (motorHum + rollerTexture) * env
            }
            out[i] = v
        }
        return out
    }

    private static func encodeMono16BitWAV(samples: [Float], sampleRate: Int) -> Data {
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        let normScale: Float = peak > 0.0001 ? (0.88 / peak) : 1.0

        var pcm = Data(capacity: samples.count * 2)
        for s in samples {
            let clamped = min(max(s * normScale, -1.0), 1.0)
            var int16 = Int16(clamped * 32767.0).littleEndian
            withUnsafeBytes(of: &int16) { pcm.append(contentsOf: $0) }
        }

        let dataSize = UInt32(pcm.count)
        let chunkSize = UInt32(36) + dataSize
        var wav = Data(capacity: 44 + pcm.count)

        func appendUInt32LE(_ val: UInt32) {
            var le = val.littleEndian
            withUnsafeBytes(of: &le) { wav.append(contentsOf: $0) }
        }
        func appendUInt16LE(_ val: UInt16) {
            var le = val.littleEndian
            withUnsafeBytes(of: &le) { wav.append(contentsOf: $0) }
        }

        wav.append(contentsOf: "RIFF".utf8)
        appendUInt32LE(chunkSize)
        wav.append(contentsOf: "WAVE".utf8)
        wav.append(contentsOf: "fmt ".utf8)
        appendUInt32LE(16)                      // Subchunk1Size (PCM)
        appendUInt16LE(1)                       // AudioFormat = 1 (PCM)
        appendUInt16LE(1)                       // NumChannels = 1 (Mono)
        appendUInt32LE(UInt32(sampleRate))      // SampleRate
        appendUInt32LE(UInt32(sampleRate * 2))  // ByteRate
        appendUInt16LE(2)                       // BlockAlign
        appendUInt16LE(16)                      // BitsPerSample
        wav.append(contentsOf: "data".utf8)
        appendUInt32LE(dataSize)
        wav.append(pcm)
        return wav
    }
}
