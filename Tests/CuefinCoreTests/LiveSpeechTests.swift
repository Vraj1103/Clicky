import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import CuefinCore

@MainActor
private final class TestSocket: SpeechSocket {
    private let (messages, push) = AsyncStream<Data>.makeStream()
    private var iterator: AsyncStream<Data>.Iterator?
    var frames: [Data] = []
    var controls: [String] = []
    var closed = false
    var connected = false
    var signalsError = false

    func start() {
        connected = true
        iterator = messages.makeAsyncIterator()
        push.yield(Data(#"{"type":"Begin"}"#.utf8))
    }

    func receive() async throws -> Data {
        var reader = try XCTUnwrap(iterator)
        let value = await reader.next()
        iterator = reader
        guard let value else { throw CancellationError() }
        return value
    }

    func send(_ frame: URLSessionWebSocketTask.Message) async throws {
        switch frame {
        case .string(let text):
            controls.append(text)
            if text == LiveTranscription.terminate {
                push.yield(Data(#"{"type":"Turn","turn_order":0,"transcript":"Final words."}"#.utf8))
                push.yield(Data(#"{"type":"Termination"}"#.utf8))
            }
        case .data(let packet):
            frames.append(packet)
            if signalsError { push.yield(Data(#"{"type":"Error","message":"never echoed"}"#.utf8)) }
            else { push.yield(Data(#"{"type":"Turn","turn_order":0,"transcript":"Final"}"#.utf8)) }
        @unknown default: XCTFail("Unexpected frame")
        }
    }

    func close() { closed = true; push.finish() }
}

final class LiveSpeechTests: XCTestCase {
    @MainActor func testFinishDrainsTheFinalTurn() async throws {
        let socket = TestSocket()
        let stream = try LiveSpeech(socket: socket, vocabulary: "Swift")
        var partials: [String] = []
        stream.start(transcript: { partials.append($0) }, failure: { _ in XCTFail("Unexpected failure") })
        let packet = Data(repeating: 42, count: 2560)
        stream.accept(packet)
        let words = try await stream.finish()
        XCTAssertTrue(socket.connected)
        XCTAssertTrue(socket.closed)
        XCTAssertEqual(words, "Final words.")
        XCTAssertEqual(partials, ["Final", "Final words."])
        XCTAssertEqual(socket.frames, [packet])
        XCTAssertEqual(socket.controls.last, LiveTranscription.terminate)
        XCTAssertEqual(socket.controls.count, 2)
        stream.accept(packet)
        stream.cancel()
        XCTAssertEqual(socket.frames.count, 1)
        XCTAssertEqual(socket.controls.count, 2)
    }

    @MainActor func testCancelTerminatesWithoutMoreAudio() async throws {
        let socket = TestSocket()
        let stream = try LiveSpeech(socket: socket, vocabulary: "")
        var partials: [String] = []
        stream.start(transcript: { partials.append($0) }, failure: { _ in XCTFail("Unexpected failure") })
        stream.accept(Data([0, 1]))
        for _ in 0..<100 where partials.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(partials, ["Final"])
        stream.cancel()
        stream.accept(Data([2, 3]))
        for _ in 0..<100 where !socket.closed { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(socket.closed)
        XCTAssertEqual(socket.controls, [LiveTranscription.terminate])
        XCTAssertEqual(socket.frames, [Data([0, 1])])
        XCTAssertEqual(partials, ["Final"])
    }

    @MainActor func testProviderErrorStopsRecording() async throws {
        let socket = TestSocket()
        socket.signalsError = true
        let stream = try LiveSpeech(socket: socket, vocabulary: "")
        var reason: CuefinError?
        stream.start(transcript: { _ in XCTFail("Unexpected transcript") }, failure: { reason = $0 as? CuefinError })
        stream.accept(Data([0, 1]))
        for _ in 0..<100 where reason == nil { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(reason, .providerFailure)
        do {
            _ = try await stream.finish()
            XCTFail("Should not succeed")
        } catch { XCTAssertEqual(error as? CuefinError, .providerFailure) }
    }
}
