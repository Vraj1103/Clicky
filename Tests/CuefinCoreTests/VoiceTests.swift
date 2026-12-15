import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import CuefinCore

final class VoiceTests: XCTestCase {
    func testMonoWaveHeaderAndSamples() throws {
        let bytes = try WaveFile.encode(samples: [0, 1, -1, -32768, 32767], rate: 48_000)
        XCTAssertEqual(bytes.count, 54)
        XCTAssertEqual(String(decoding: bytes.prefix(4), as: UTF8.self), "RIFF")
        XCTAssertEqual(String(decoding: bytes[8..<16], as: UTF8.self), "WAVEfmt ")
        XCTAssertEqual(Array(bytes[24..<28]), [128, 187, 0, 0])
        XCTAssertEqual(Array(bytes.suffix(10)), [0, 0, 1, 0, 255, 255, 0, 128, 255, 127])
        XCTAssertThrowsError(try WaveFile.encode(samples: [], rate: 48_000))
        XCTAssertThrowsError(try WaveFile.encode(samples: [1], rate: 0))
    }

    func testIndependentAudioDestinations() throws {
        let stt = AudioService.transcription.defaults
        let tts = AudioService.speech.defaults
        XCTAssertNotEqual(stt.credentialAccount, tts.credentialAccount)
        XCTAssertNotEqual(stt.credentialAccount, Provider.openAI.defaults.credentialAccount)
        let client = VoiceClient(configuration: tts, key: "abc")
        let request = try client.speechRequest("Hello")
        XCTAssertEqual(request.url?.path, "/v1/audio/speech")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer abc")
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: String])
        XCTAssertEqual(body["input"], "Hello")
        XCTAssertEqual(Set(body.keys), ["input", "model", "response_format", "voice"])
        var eleven = AudioService.elevenLabs.defaults
        eleven.voice = "../bad"
        XCTAssertThrowsError(try eleven.validated())
        eleven.voice = "voice123"
        let elevenRequest = try VoiceClient(configuration: eleven, key: "xyz").speechRequest("Hello")
        XCTAssertEqual(elevenRequest.url?.path, "/v1/text-to-speech/voice123")
        XCTAssertEqual(elevenRequest.value(forHTTPHeaderField: "xi-api-key"), "xyz")
    }

    func testTranscriptionOnlySendsSoundAndHints() async throws {
        let wav = try WaveFile.encode(samples: [200, -200], rate: 16000)
        let client = VoiceClient(configuration: AudioService.transcription.defaults, key: "abc",
                                 transport: MockTransport(#"{"text":" test question "}"#))
        let request = try client.transcriptionRequest(wav: wav, language: "en", hints: "Cuefin")
        XCTAssertEqual(request.url?.path, "/v1/audio/transcriptions")
        let content = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        for item in ["RIFF", "audio/wav", "question.wav", "Cuefin", "language", "whisper-1"] {
            XCTAssertTrue(content.contains(item))
        }
        XCTAssertFalse(content.contains("image"))
        let text = try await client.transcribe(wav: wav, language: "en")
        XCTAssertEqual(text, "test question")
    }

    func testSentencesSpeakOnceWithoutSplittingDecimals() {
        var queue = SentenceQueue()
        XCTAssertNil(queue.take(from: "Use version 1."))
        XCTAssertEqual(queue.take(from: "Use version 1.5. Now"), "Use version 1.5.")
        XCTAssertNil(queue.take(from: "Use version 1.5. Now click"))
        XCTAssertEqual(queue.take(from: "Use version 1.5. Now click **OK**.", finished: true), "Now click OK.")
        XCTAssertNil(queue.take(from: "Use version 1.5. Now click **OK**.", finished: true))
    }
}
