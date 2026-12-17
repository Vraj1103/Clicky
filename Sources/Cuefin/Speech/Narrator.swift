import AVFoundation
import CuefinCore
import NaturalLanguage

@MainActor
protocol Narrating: AnyObject {
    func stream(_ text: String, preferences: Preferences)
    func finish(_ text: String, preferences: Preferences) async throws
    func finish(_ text: String, preferences: Preferences, progress: (Double) -> Void) async throws
    func stop()
}

extension Narrating {
    func finish(_ text: String, preferences: Preferences, progress: (Double) -> Void) async throws {
        try await finish(text, preferences: preferences)
        progress(1)
    }
}

@MainActor
final class Narrator: Narrating {
    private let synthesizer = AVSpeechSynthesizer()
    private let secrets: any SecretStore
    private var player: AVAudioPlayer?
    private var sentences = SentenceQueue()
    private var generation = UUID()

    init(secrets: any SecretStore) { self.secrets = secrets }

    func stream(_ text: String, preferences: Preferences) {
        guard preferences.narration == .system, let part = sentences.take(from: String(text.prefix(4096))) else { return }
        speak(part, preferences: preferences)
    }

    func finish(_ text: String, preferences: Preferences) async throws {
        try await finish(text, preferences: preferences, progress: { _ in })
    }

    func finish(_ text: String, preferences: Preferences, progress: (Double) -> Void) async throws {
        let id = generation
        try Task.checkCancellation()
        if let route = preferences.activeAudio {
            let key = try secrets.credential(route.credentialAccount)
            let audio = try await VoiceClient(configuration: route, key: key).synthesize(text)
            try Task.checkCancellation()
            guard generation == id else { throw CancellationError() }
            guard let player = try? AVAudioPlayer(data: audio) else { throw CuefinError.invalidAudio }
            player.enableRate = true
            player.rate = Float(preferences.speed)
            self.player = player
            guard player.play() else { throw AppIssue("Couldn’t play the reply. Check your sound output.") }
        } else {
            if let part = sentences.take(from: String(text.prefix(4096)), finished: true) {
                speak(part, preferences: preferences)
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        while generation == id && (synthesizer.isSpeaking || player?.isPlaying == true) {
            if let player, player.duration > 0 { progress(player.currentTime / player.duration) }
            try await Task.sleep(for: .milliseconds(80))
        }
        guard generation == id else { throw CancellationError() }
        progress(1)
        player = nil
        sentences = SentenceQueue()
    }

    private func speak(_ text: String, preferences: Preferences) {
        let utterance = AVSpeechUtterance(string: text)
        if !preferences.voiceID.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: preferences.voiceID) {
            utterance.voice = voice
        } else {
            let language = NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue
            utterance.voice = AVSpeechSynthesisVoice(language: language ?? preferences.language)
                ?? AVSpeechSynthesisVoice(language: preferences.language)
        }
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * Float(preferences.speed)
        synthesizer.speak(utterance)
    }

    func stop() {
        generation = UUID()
        synthesizer.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
        sentences = SentenceQueue()
    }
}
