#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import CuefinCore

final class ProviderTests: XCTestCase {
    typealias Object = [String: Any]

    func testLoopbackModelCanLoadOnCPU() throws {
        let input = ModelInput(question: "Ready?")
        let local = try ProviderRequest.make(configuration: Provider.ollama.defaults, key: "", input: input)
        let hosted = try ProviderRequest.make(configuration: Provider.openAI.defaults, key: "test", input: input)
        XCTAssertEqual(local.timeoutInterval, 300)
        XCTAssertEqual(hosted.timeoutInterval, 90)
    }

    func testMultimodalRequestsAndHeaders() throws {
        let image = ScreenImage(index: 2, jpeg: Data([1, 2, 3, 4, 5, 6]), cursor: .init(x: 240, y: 850))
        let input = ModelInput(question: "Where is sharing?", history: [Exchange(question: "First?", answer: "Yes.")],
                               images: [image], mode: .agent)
        for provider in Provider.allCases {
            var config = provider.defaults
            if config.baseURL.isEmpty { config.baseURL = "https://example.test/api/v2/" }
            if config.model.isEmpty { config.model = "vision-custom" }
            let r = try ProviderRequest.make(configuration: config, key: "test-token", input: input)
            let url = try XCTUnwrap(r.url)
            XCTAssertFalse(url.absoluteString.contains("test-token"))
            XCTAssertEqual(r.httpMethod, "POST")
            let bytes = try XCTUnwrap(r.httpBody)
            let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: bytes) as? Object)
            let body = String(decoding: bytes, as: UTF8.self)
            for part in ["Where is sharing?", "First?", "Yes.", "AQIDBAUG", "240,850", "Image 2."] {
                XCTAssertTrue(body.contains(part), provider.title + part)
            }
            XCTAssertFalse(body.contains("test-token"))
            if ![.anthropic, .gemini].contains(provider) {
                XCTAssertEqual(r.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
            }
            switch provider.dialect {
            case .chat:
                XCTAssertTrue(url.path.hasSuffix("/chat/completions"))
                XCTAssertTrue(body.contains("image_url"))
                XCTAssertEqual((json["messages"] as? [Object])?.count, 4)
            case .responses:
                XCTAssertEqual(url.path, "/v1/responses")
                XCTAssertEqual(json["store"] as? Bool, false)
                XCTAssertTrue(body.contains("input_image"))
            case .messages:
                XCTAssertEqual(url.path, "/v1/messages")
                XCTAssertEqual(r.value(forHTTPHeaderField: "x-api-key"), "test-token")
                XCTAssertEqual(r.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
                XCTAssertTrue(body.contains("base64"))
            case .generate:
                XCTAssertEqual(url.path, "/v1beta/models/\(config.model):streamGenerateContent")
                XCTAssertEqual(url.query, "alt=sse")
                XCTAssertEqual(r.value(forHTTPHeaderField: "x-goog-api-key"), "test-token")
                XCTAssertTrue(body.contains("inlineData"))
                XCTAssertEqual((json["contents"] as? [Object])?.count, 3)
            case .ollama:
                XCTAssertEqual(url.path, "/api/chat")
                XCTAssertEqual((json["messages"] as? [Object])?.last?["images"] as? [String], ["AQIDBAUG"])
            }
        }
    }

    func testTextOnlyAndLocalModels() throws {
        var config = Provider.lmStudio.defaults
        config.model = "local-model"
        config.streaming = false
        let request = try ProviderRequest.make(configuration: config, key: "", input: ModelInput(question: "Hello"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? Object)
        XCTAssertEqual(json["stream"] as? Bool, false)
        XCTAssertEqual((json["messages"] as? [Object])?.last?["content"] as? String, "Hello")
    }

    func testSplitEveryByteIncludingUTF8AndCRLF() throws {
        let events: [(Dialect, [String])] = [
            (.chat, [#"{"choices":[{"delta":{"role":"assistant"}}]}"#,
                     #"{"choices":[{"delta":{"content":"Hi 🐟"}}]}"#, "[DONE]"]),
            (.responses, [#"{"type":"response.created"}"#,
                          #"{"type":"response.output_text.delta","delta":"Hi 🐟"}"#, #"{"type":"response.completed"}"#]),
            (.messages, [#"{"type":"message_start"}"#,
                         #"{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"secret"}}"#,
                         #"{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi 🐟"}}"#,
                         #"{"type":"message_stop"}"#]),
            (.generate, [#"{"candidates":[{"content":{"parts":[{"text":"hidden","thought":true},{"text":"Hi 🐟"}]},"finishReason":"STOP"}]}"#]),
            (.ollama, [#"{"message":{"content":"Hi 🐟","thinking":"ignore"},"done":false}"#,
                       #"{"message":{"content":""},"done":true}"#])
        ]
        for (dialect, lines) in events {
            let raw = dialect == .ollama ? lines.joined(separator: "\n") :
                lines.map { ": ping\r\nevent: delta\r\ndata: \($0)\r\n\r\n" }.joined()
            for split in [1, 2, 7, 65, 2048] {
                var stream = ResponseDecoder(dialect, streaming: true)
                let bytes = Array(raw.utf8)
                var text = ""
                for i in stride(from: 0, to: bytes.count, by: split) {
                    text += try stream.feed(Data(bytes[i..<min(bytes.count, i + split)]))
                }
                text += try stream.finish()
                XCTAssertEqual(text, "Hi 🐟", "\(dialect) \(split)")
            }
        }
    }

    func testPlainJSONAndStreamFallback() throws {
        for (dialect, raw) in [
            (Dialect.chat, #"{"choices":[{"message":{"content":"Done"}}]}"#),
            (.responses, #"{"output":[{"content":[{"type":"output_text","text":"Done"}]}]}"#),
            (.messages, #"{"content":[{"type":"text","text":"Done"}]}"#),
            (.generate, #"{"candidates":[{"content":{"parts":[{"text":"Done"}]}}]}"#),
            (.ollama, #"{"message":{"content":"Done"},"done":true}"#)
        ] {
            for streaming in [true, false] {
                var decoder = ResponseDecoder(dialect, streaming: streaming)
                let start = try decoder.feed(Data(raw.utf8))
                XCTAssertEqual(try start + decoder.finish(), "Done")
            }
        }
    }

    func testRejectErrorsAndIncompleteStreams() throws {
        var decoder = ResponseDecoder(.chat, streaming: true)
        _ = try decoder.feed(Data("data: {\"choices\":[{\"delta\":{\"content\":\"Hello\"}}]}\n\n".utf8))
        XCTAssertThrowsError(try decoder.finish()) { XCTAssertEqual($0 as? CuefinError, .truncated) }
        for (dialect, string, expected) in [
            (Dialect.messages, #"{"error":{"message":"private"}}"#, CuefinError.providerFailure),
            (.generate, #"{"promptFeedback":{"blockReason":"SAFETY"}}"#, .filtered),
            (.chat, #"{"choices":[{"finish_reason":"length"}]}"#, .truncated),
            (.responses, #"{"type":"response.failed"}"#, .providerFailure),
            (.ollama, "not-json", .invalidResponse)
        ] {
            var stream = ResponseDecoder(dialect, streaming: false)
            _ = try stream.feed(Data(string.utf8))
            XCTAssertThrowsError(try stream.finish()) { XCTAssertEqual($0 as? CuefinError, expected) }
        }
    }

    func testFullStreamingPipeline() async throws {
        let data = """
        data: {"choices":[{"delta":{"content":"Click Share.<cu"}}]}

        data: {"choices":[{"delta":{"content":"e>{\\"marks\\":[{\\"type\\":\\"point\\",\\"screen\\":1,\\"x\\":5,\\"y\\":6}]}</cue>"}}]}

        data: [DONE]

        """
        let model = DirectModel(configuration: Provider.openAI.defaults, key: "test", http: MockTransport(data))
        let input = ModelInput(question: "Show me", images: [ScreenImage(index: 1, jpeg: Data([1]))])
        let response = try await model.answer(input) { visible in
            XCTAssertFalse(visible.contains("<"))
        }
        XCTAssertEqual(response.text, "Click Share.")
        XCTAssertEqual(response.marks.first?.x, 5)
    }

    func testCancellationDoesNotReturnAReply() async throws {
        let task = Task {
            try await DirectModel(configuration: Provider.openAI.defaults, key: "test",
                                  http: MockTransport("", hang: true)).answer(ModelInput(question: "Cancel"))
        }
        await Task.yield()
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Cancelled task returned")
        } catch { XCTAssertTrue(error is CancellationError) }
    }
}

struct MockTransport: HTTPTransport {
    let data: Data
    let hang: Bool

    init(_ payload: String, hang: Bool = false) {
        data = Data(payload.utf8)
        self.hang = hang
    }

    func chunks(for request: URLRequest, limit: Int) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            if hang { return }
            for byte in data { continuation.yield(Data([byte])) }
            continuation.finish()
        }
    }
}
