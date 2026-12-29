import AVFAudio
import Foundation
import Testing
@testable import Masebha

@MainActor
struct SoundTests {
    /// Opening the app must not stop a Quran recitation or a video playing in another app: its
    /// audio session has to be the mixing one before the sounds are prepared (at launch).
    @Test func openingTheAppLetsOtherAudioGoOn() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.soloAmbient)   // iOS's default: stops the audio of other apps
        _ = SoundPlayer()
        #expect(session.category == .ambient)
    }
}

/// The Simulator cannot vibrate, so these use a fake engine that iOS "stops" as on an iPhone.
@MainActor
struct HapticsTests {
    @MainActor
    private final class FakeEngine: VibrationEngine {
        var isStopped = false
        var played: [Int] = []

        func play(milliseconds: Int) throws {
            if isStopped { throw CocoaError(.featureUnsupported) }
            played.append(milliseconds)
        }
    }

    @MainActor
    private final class Phone {
        var engines: [FakeEngine] = []
        /// What each engine played.
        var played: [[Int]] { engines.map { $0.played } }
        /// How many of the next engines cannot start.
        var failures = 0
        private(set) var attempts = 0

        func makeEngine() throws -> any VibrationEngine {
            attempts += 1
            if failures > 0 {
                failures -= 1
                throw CocoaError(.featureUnsupported)
            }
            engines.append(FakeEngine())
            return engines[engines.count - 1]
        }
    }

    private let phone = Phone()

    private func haptics(isSupported: Bool = true) -> Haptics {
        Haptics(isSupported: isSupported, makeEngine: { [phone] in try phone.makeEngine() })
    }

    @Test func vibrationsInARowUseOneEngine() {
        let haptics = haptics()
        for _ in 0..<3 { haptics.vibrate(milliseconds: 100) }
        #expect(phone.played == [[100, 100, 100]])
    }

    /// iOS stopped the engine (a phone call, the app was away): the next vibration still plays, once.
    @Test func aVibrationIsNotLostWhenIOSStoppedTheEngine() {
        let haptics = haptics()
        haptics.vibrate(milliseconds: 100)
        phone.engines[0].isStopped = true
        haptics.vibrate(milliseconds: 500)
        haptics.vibrate(milliseconds: 60)
        #expect(phone.played == [[100], [500, 60]])
    }

    /// The app left the screen and came back.
    @Test func leavingTheAppStartsAFreshEngine() {
        let haptics = haptics()
        haptics.vibrate(milliseconds: 100)
        haptics.stop()
        haptics.vibrate(milliseconds: 500)
        #expect(phone.played == [[100], [500]])
    }

    /// Nothing can vibrate right now: two tries, no crash, and it works again later.
    @Test func anEngineThatCannotStartIsTriedAgainLater() {
        let haptics = haptics()
        phone.failures = 2
        haptics.vibrate(milliseconds: 100)
        #expect(phone.engines.isEmpty && phone.attempts == 2)
        haptics.vibrate(milliseconds: 200)
        #expect(phone.played == [[200]])
    }

    @Test func nothingToPlay() {
        haptics(isSupported: false).vibrate(milliseconds: 100)
        haptics().vibrate(milliseconds: 0)
        #expect(phone.attempts == 0)
    }
}
