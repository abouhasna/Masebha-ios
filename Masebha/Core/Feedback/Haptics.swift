import CoreHaptics

/// Vibrations of a chosen length (≈ VibrationHelper on Android), using the iPhone's Taptic Engine.
///
/// The durations are the same as on Android (60–900 ms), so settings and backups stay compatible.
/// The Simulator has no haptics: calls are silently ignored there.
final class Haptics {
    private let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?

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
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.9),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.45),
                ],
                relativeTime: 0,
                duration: Double(milliseconds) / 1000)
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try startedEngine().makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            engine = nil
            return false
        }
    }

    private func startedEngine() throws -> CHHapticEngine {
        if let engine { return engine }
        let newEngine = try CHHapticEngine()
        newEngine.playsHapticsOnly = true
        newEngine.isAutoShutdownEnabled = true
        try newEngine.start()
        engine = newEngine
        return newEngine
    }
}
