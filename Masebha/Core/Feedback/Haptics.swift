import CoreHaptics

/// Vibrations of a chosen length (≈ VibrationHelper on Android), using the iPhone's Taptic Engine.
///
/// The durations are the same as on Android (60–900 ms), so settings and backups stay compatible.
/// The Simulator has no haptics: calls are silently ignored there (the unit tests use a fake engine).
final class Haptics {
    private let isSupported: Bool
    private let makeEngine: @MainActor () throws -> any VibrationEngine
    private var engine: (any VibrationEngine)?

    init(isSupported: Bool = CHHapticEngine.capabilitiesForHardware().supportsHaptics,
         makeEngine: @escaping @MainActor () throws -> any VibrationEngine = { try TapticEngine() }) {
        self.isSupported = isSupported
        self.makeEngine = makeEngine
    }

    func vibrate(milliseconds: Int) {
        guard isSupported, milliseconds > 0 else { return }
        // iOS stops the engine by itself (the app was in the background, a phone call): a kept
        // engine then fails, so the vibration is played once more with a fresh one.
        if !play(milliseconds: milliseconds) { _ = play(milliseconds: milliseconds) }
    }

    /// The app leaves the screen: iOS stops the engine, the next vibration starts a new one.
    func stop() {
        engine = nil
    }

    private func play(milliseconds: Int) -> Bool {
        do {
            if engine == nil { engine = try makeEngine() }
            try engine?.play(milliseconds: milliseconds)
            return true
        } catch {
            engine = nil
            return false
        }
    }
}

/// A running vibration engine. It fails when iOS has stopped it.
protocol VibrationEngine {
    func play(milliseconds: Int) throws
}

/// The iPhone's own.
private final class TapticEngine: VibrationEngine {
    private let engine: CHHapticEngine

    init() throws {
        engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        try engine.start()
    }

    func play(milliseconds: Int) throws {
        let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.9),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.45),
            ],
            relativeTime: 0,
            duration: Double(milliseconds) / 1000)
        let pattern = try CHHapticPattern(events: [event], parameters: [])
        let player = try engine.makePlayer(with: pattern)
        try player.start(atTime: CHHapticTimeImmediate)
    }
}
