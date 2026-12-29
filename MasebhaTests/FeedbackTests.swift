import AVFAudio
import Testing
@testable import Masebha

@MainActor
struct FeedbackTests {
    /// Opening the app must not stop a Quran recitation or a video playing in another app: its
    /// audio session has to be the mixing one before the sounds are prepared (at launch).
    @Test func openingTheAppLetsOtherAudioGoOn() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.soloAmbient)   // iOS's default: stops the audio of other apps
        _ = SoundPlayer()
        #expect(session.category == .ambient)
    }

    /// Dropping the engine when the app leaves the screen, and vibrating after it, never fail.
    @Test func vibratingAfterTheAppWasLeftIsSafe() {
        let haptics = Haptics()
        haptics.vibrate(milliseconds: 60)
        haptics.stop()
        haptics.vibrate(milliseconds: 60)
    }
}
