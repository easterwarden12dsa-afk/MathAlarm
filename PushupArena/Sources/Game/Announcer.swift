import AudioToolbox
import AVFoundation

/// Voice coach and sound effects. The phone is on the floor during a set,
/// so everything important is also said out loud.
final class Announcer {
    static let shared = Announcer()

    private let synth = AVSpeechSynthesizer()
    private let voice = AVSpeechSynthesisVoice(language: "en-US")

    private var voiceOn: Bool { UserDefaults.standard.bool(forKey: SettingsKey.voice) }
    private var sfxOn: Bool { UserDefaults.standard.bool(forKey: SettingsKey.sfx) }

    func activate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    func deactivate() {
        synth.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    /// `interrupt` cuts off whatever is being said (used for rep counts, which must be on time).
    func say(_ text: String, interrupt: Bool = false) {
        guard voiceOn else { return }
        if interrupt, synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: text)
        u.rate = 0.54
        u.pitchMultiplier = 1.05
        u.voice = voice
        synth.speak(u)
    }

    func playerTick() { if sfxOn { AudioServicesPlaySystemSound(1103) } }
    func rivalTick() { if sfxOn { AudioServicesPlaySystemSound(1105) } }
    func bigMoment() { if sfxOn { AudioServicesPlaySystemSound(1025) } }
}
