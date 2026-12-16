@preconcurrency import AVFoundation
@preconcurrency import Speech
import CuefinCore
import Foundation

@MainActor
protocol Listening: AnyObject {
    func start(preferences: Preferences, level: @escaping (Double) -> Void,
               transcript: @escaping (String) -> Void, failure: @escaping (Error) -> Void) throws
    func finish() async throws -> String
    func cancel()
}

/// The tap executes on the audio engine's thread, outside MainActor. Only a remote recognizer
/// needs a PCM copy. A lock serializes the final buffer with an explicit stop or cancellation.
private final class AudioTap: @unchecked Sendable {
    private let lock = NSLock()
    private let recognition: SFSpeechAudioBufferRecognitionRequest?
    private var samples: [Int16] = []
    private var packets: AudioPackets?
    private let upload: (@Sendable (Data) -> Void)?
    private var accepting = true
    private var lastMeter: TimeInterval = 0
    let level: @Sendable (Double) -> Void

    init(request: SFSpeechAudioBufferRecognitionRequest?, rate: Int, upload: (@Sendable (Data) -> Void)?,
         level: @escaping @Sendable (Double) -> Void) throws {
        self.upload = upload
        if upload != nil { self.packets = try AudioPackets(rate: rate) }
        self.recognition = request
        self.level = level
    }

    func install(on node: AVAudioInputNode, format: AVAudioFormat) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.process(buffer)
        }
    }

    private func process(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard accepting, let input = buffer.floatChannelData?[0] else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        recognition?.append(buffer)
        var power: Float = 0
        for index in 0..<count {
            let value = input[index * buffer.stride]
            let sample = value.isFinite ? min(1, max(-1, value)) : 0
            power += sample * sample
            if let upload {
                if let packet = packets?.add(Int16(sample * 32767)) { upload(packet) }
            } else if recognition == nil && samples.count < 11_900_000 {
                samples.append(Int16(sample * 32767))
            }
        }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastMeter > 0.04 {
            lastMeter = now
            level(min(1, sqrt(Double(power) / Double(count)) * 10))
        }
    }

    func close(flush: Bool) -> [Int16] {
        lock.lock()
        defer { lock.unlock() }
        guard accepting else { return [] }
        accepting = false
        if flush, let packet = packets?.flush() { upload?(packet) }
        recognition?.endAudio()
        let result = samples
        samples.removeAll()
        return result
    }
}

@MainActor
final class Microphone: Listening {
    private let secrets: any SecretStore
    private var engine: AVAudioEngine?
    private var tap: AudioTap?
    private var recognizer: SFSpeechRecognizer?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var recordingRate = 0
    private var transcript = ""
    private var finalized = false
    private var stopping = false
    private var generation = UUID()
    private var service: VoiceClient?
    private var live: LiveSpeech?
    private var language: String?
    private var hints = ""

    init(secrets: any SecretStore) { self.secrets = secrets }

    func start(preferences: Preferences, level: @escaping (Double) -> Void,
               transcript onTranscript: @escaping (String) -> Void, failure: @escaping (Error) -> Void) throws {
        cancel()
        guard Capability.microphone.granted else { throw AppIssue("Allow microphone access in Privacy to talk.") }
        let id = generation
        let locale = Locale(identifier: preferences.language)
        let engine = AVAudioEngine()
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.channelCount > 0, (8000...192000).contains(format.sampleRate),
              format.commonFormat == .pcmFormatFloat32 else {
            throw AppIssue("No usable microphone. Choose an input device in System Settings → Sound.")
        }
        recordingRate = Int(format.sampleRate.rounded())
        var request: SFSpeechAudioBufferRecognitionRequest?
        if preferences.recognition == .assembly {
            let config = preferences.liveSpeech
            let key = try secrets.credential(config.credentialAccount)
            let stream = try LiveSpeech(configuration: config, key: key, rate: recordingRate,
                                        vocabulary: preferences.vocabulary)
            self.live = stream
            stream.start(transcript: onTranscript, failure: failure)
        } else if preferences.recognition == .remote {
            let config = try preferences.transcription.validated()
            let key = try secrets.credential(config.credentialAccount)
            _ = try Endpoint(config.baseURL).authorizedKey(key)
            service = VoiceClient(configuration: config, key: key)
            hints = preferences.vocabulary
            language = locale.language.languageCode?.identifier
        } else {
            guard Capability.recognition.granted else { throw AppIssue("Allow Speech Recognition in Privacy to talk.") }
            guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
                throw AppIssue("Apple Speech isn’t available for that language. Try a different language or transcription API.")
            }
            if preferences.recognition == .local && !recognizer.supportsOnDeviceRecognition {
                throw AppIssue("On-device speech isn’t available for this language. Choose another language or transcription service in Voice.")
            }
            self.recognizer = recognizer
            let apple = SFSpeechAudioBufferRecognitionRequest()
            apple.requiresOnDeviceRecognition = preferences.recognition == .local
            apple.shouldReportPartialResults = true
            apple.addsPunctuation = true
            apple.contextualStrings = Array(preferences.vocabulary.components(separatedBy: ",")
                .map(\.trimmed).filter { !$0.isEmpty }.prefix(100))
            request = apple
            recognitionTask = recognizer.recognitionTask(with: apple) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let final = result?.isFinal == true
                let failed = error != nil
                Task { @MainActor in
                    guard let self, self.generation == id else { return }
                    if let text, !text.trimmed.isEmpty {
                        self.transcript = text
                        onTranscript(text)
                    }
                    if failed || final { self.finalized = true }
                    if failed && !self.stopping && self.transcript.isEmpty {
                        failure(AppIssue("Speech recognition stopped. Check the microphone and language in Voice."))
                    }
                }
            }
        }

        let tap = try AudioTap(request: request, rate: recordingRate, upload: live?.accept) { [weak self] number in
            Task { @MainActor in
                if self?.generation == id && self?.stopping == false { level(number) }
            }
        }
        self.engine = engine
        self.tap = tap
        tap.install(on: node, format: format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            cancel()
            throw AppIssue("Couldn’t start the microphone. Check your input device and try again.")
        }
    }

    func finish() async throws -> String {
        guard engine != nil, !stopping else { throw CancellationError() }
        let id = generation
        stopping = true
        let samples = stopAudio(flush: true)
        defer { if generation == id { cancel() } }
        try Task.checkCancellation()
        if let live { return try await live.finish() }
        if let service {
            guard samples.count >= recordingRate / 6 else { throw CuefinError.emptySpeech }
            let rate = recordingRate
            let wav = try await Task.detached(priority: .userInitiated) {
                try WaveFile.encode(samples: samples, rate: rate)
            }.value
            try Task.checkCancellation()
            guard generation == id else { throw CancellationError() }
            return try await service.transcribe(wav: wav, language: language, hints: hints)
        }
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while generation == id && !finalized && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(40))
        }
        guard generation == id else { throw CancellationError() }
        guard !transcript.trimmed.isEmpty else { throw CuefinError.emptySpeech }
        return transcript.trimmed
    }

    private func stopAudio(flush: Bool = false) -> [Int16] {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        let samples = tap?.close(flush: flush)
        tap = nil
        return samples ?? []
    }

    func cancel() {
        generation = UUID()
        _ = stopAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognizer = nil
        service = nil
        live?.cancel()
        live = nil
        transcript = ""
        hints = ""
        language = nil
        finalized = false
        stopping = false
    }
}
