import XCTest
@testable import CuefinCore

final class StreamingVoiceTests: XCTestCase {
    func testSecureConnectionAndTerms() throws {
        var config = LiveTranscription()
        let request = try config.request(key: "sample-key", rate: 44_100)
        XCTAssertEqual(request.url?.scheme, "wss")
        XCTAssertEqual(request.url?.path, "/v3/ws")
        XCTAssertTrue(request.url?.query?.contains("sample_rate=44100") == true)
        XCTAssertFalse(request.url!.absoluteString.contains("sample-key"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "sample-key")
        XCTAssertThrowsError(try config.request(key: "", rate: 44_100))
        XCTAssertThrowsError(try config.request(key: "bad\nkey", rate: 44_100))
        XCTAssertThrowsError(try config.request(key: "abc", rate: 192_000))
        let account = config.credentialAccount
        config.region = .eu
        XCTAssertNotEqual(account, config.credentialAccount)
        XCTAssertEqual(try config.request(key: "abc", rate: 48000).url?.host, "streaming.eu.assemblyai.com")
        config.model = "model&token=x"
        XCTAssertThrowsError(try config.request(key: "abc", rate: 16000))
        XCTAssertNil(try LiveTranscription.configure(vocabulary: "   ,   "))
        let payload = try XCTUnwrap(LiveTranscription.configure(vocabulary: "Swift ,  Cuefin,"))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any])
        XCTAssertEqual(json["keyterms_prompt"] as? [String], ["Swift", "Cuefin"])
    }

    func testLivePartialReplacementAndTrailingWords() throws {
        var session = TranscriptionEvents()
        func receive(_ string: String) throws -> TranscriptionEvents.Event {
            try session.receive(Data(string.utf8))
        }
        XCTAssertEqual(try receive(#"{"type":"Begin"}"#), .began)
        XCTAssertEqual(try receive(#"{"type":"SpeechStarted"}"#), .ignored)
        XCTAssertEqual(try receive(#"{"type":"Turn","turn_order":0,"transcript":"oh"}"#), .transcript("oh"))
        XCTAssertEqual(try receive(#"{"type":"Turn","turn_order":0,"transcript":"Open the file."}"#),
                       .transcript("Open the file."))
        XCTAssertEqual(try receive(#"{"type":"Turn","turn_order":1,"transcript":"then"}"#), .transcript("Open the file. then"))
        XCTAssertEqual(try receive(#"{"type":"Turn","turn_order":0,"transcript":"stale"}"#), .ignored)
        XCTAssertEqual(try receive(#"{"type":"Turn","turn_order":1,"transcript":"Then what?"}"#),
                       .transcript("Open the file. Then what?"))
        XCTAssertEqual(try receive(#"{"type":"Termination"}"#), .ended("Open the file. Then what?"))
        XCTAssertThrowsError(try receive(#"{"type":"Begin"}"#))
    }

    func testSilenceAndProtocolErrors() throws {
        var session = TranscriptionEvents()
        XCTAssertThrowsError(try session.receive(Data(#"{"type":"Turn"}"#.utf8)))
        XCTAssertThrowsError(try session.receive(Data(#"{"type":"Error","message":"secret"}"#.utf8))) {
            XCTAssertEqual($0 as? CuefinError, .providerFailure)
            XCTAssertFalse($0.localizedDescription.contains("secret"))
        }
        _ = try session.receive(Data(#"{"type":"Begin"}"#.utf8))
        XCTAssertThrowsError(try session.receive(Data(#"{"type":"Termination"}"#.utf8))) {
            XCTAssertEqual($0 as? CuefinError, .emptySpeech)
        }
    }

    func testMicrophonePackets() throws {
        var packets = try AudioPackets(rate: 8000)
        XCTAssertNil(packets.flush())
        for _ in 0..<639 { XCTAssertNil(packets.add(0)) }
        let first = try XCTUnwrap(packets.add(1))
        XCTAssertEqual(first.count, 1280)
        XCTAssertEqual(Array(first.suffix(2)), [1, 0])
        XCTAssertNil(packets.add(-1))
        let tail = try XCTUnwrap(packets.flush())
        XCTAssertEqual(tail.count, 1280)
        XCTAssertEqual(Array(tail.prefix(4)), [255, 255, 0, 0])
        XCTAssertNil(packets.flush())
        XCTAssertThrowsError(try AudioPackets(rate: 0))
    }
}
