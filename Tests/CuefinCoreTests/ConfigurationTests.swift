import XCTest
@testable import CuefinCore

final class ConfigurationTests: XCTestCase {
    func testRejectsUnsafeOrAmbiguousTargets() throws {
        let invalid = [
            "http://host.com", "http://127.0.0.1.example.net", "http://localhost.example.org",
            "http://127.0.0.1@somewhere.com", "http://127.0.0.1\\@somewhere.com", "https://user:pw@example.com",
            "https://example.com?a=token", "file:///tmp", "http://[::2]", "https://example.com/#hi",
            "https://exa mple.com", "http://127.0.0.1:70000", "https://example.com/../../api",
            "https://example.com/%2e%2e/path", "http://127.1", "http://0.0.0.0", ""
        ]
        for value in invalid { XCTAssertThrowsError(try Endpoint(value), value) }
        for value in ["http://localhost:1234/v1", "http://127.0.0.1:11434", "http://[::1]:9876"] {
            let local = try Endpoint(value)
            XCTAssertTrue(local.isLoopback, value)
            XCTAssertNil(try local.authorizedKey(""))
        }
    }

    func testKeyScopedByServiceOriginAndPath() throws {
        let origin = try Endpoint("  HTTPS://EXAMPLE.COM/v1/// ")
        XCTAssertEqual(origin.url.absoluteString, "https://example.com/v1")
        XCTAssertThrowsError(try origin.authorizedKey("  "))
        XCTAssertThrowsError(try origin.authorizedKey("abc\nx-api-key: stolen"))
        XCTAssertEqual(try origin.authorizedKey("  abc  "), "abc")
        let account = origin.account(for: "chat")
        XCTAssertNotEqual(account, origin.account(for: "voice"))
        XCTAssertNotEqual(account, try Endpoint("https://example.com/v2").account(for: "chat"))
        XCTAssertNotEqual(account, try Endpoint("https://example.net/v1").account(for: "chat"))
        var config = Provider.openAI.defaults
        let old = config.credentialAccount
        config.model = "another"
        XCTAssertEqual(config.credentialAccount, old)
        config.baseURL = "https://another.example/v1"
        XCTAssertNotEqual(config.credentialAccount, old)
        let json = String(decoding: try JSONEncoder().encode(config), as: UTF8.self)
        XCTAssertFalse(json.lowercased().contains("key"))
    }

    func testInvalidModelAndImages() throws {
        var config = Provider.gemini.defaults
        config.model = "../hi?param=123"
        XCTAssertThrowsError(try config.validated())
        config.model = ""
        XCTAssertThrowsError(try config.validated())
        config = Provider.openAI.defaults
        let image = ScreenImage(index: 1, jpeg: Data([1]))
        XCTAssertThrowsError(try ModelInput(question: "   ").validate(for: config))
        XCTAssertThrowsError(try ModelInput(question: "hi", images: [image, image]).validate(for: config))
        config.textOnly = true
        XCTAssertThrowsError(try ModelInput(question: "hi", images: [image]).validate(for: config))
    }

    func testNoHistoryAcrossDestinationsAndBoundedMemory() throws {
        var conversation = Conversation(destination: "one")
        for i in 0...55 {
            conversation.append("Q\(i)", reply: Reply(text: "A\(i)"))
        }
        XCTAssertEqual(conversation.turns.count, 50)
        XCTAssertEqual(conversation.history(for: "one").first?.question, "Q48")
        XCTAssertEqual(conversation.history(for: "one").last?.answer, "A55")
        XCTAssertTrue(conversation.history(for: "two").isEmpty)
        conversation.append("big", reply: Reply(text: String(repeating: "a", count: 16001)))
        XCTAssertTrue(conversation.history(for: "one").isEmpty)
        let saved = try JSONEncoder().encode(conversation)
        XCTAssertEqual(try JSONDecoder().decode(Conversation.self, from: saved), conversation)
    }
}
