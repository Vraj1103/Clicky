import AppKit
import CuefinCore
import XCTest
@testable import CuefinKit

private struct DeterministicModel: ModelClient {
    let delay: Bool
    func answer(_ input: ModelInput, update: @escaping @Sendable (String) async -> Void) async throws -> Reply {
        if delay { try? await Task.sleep(for: .seconds(1)) }
        await update("Hello from " + input.question)
        return Reply(text: "Hello from " + input.question, suggestions: ["Keep going"])
    }
}

@MainActor
private final class TestMicrophone: Listening {
    var lateTranscript: ((String) -> Void)?
    func start(preferences: Preferences, level: @escaping (Double) -> Void,
               transcript: @escaping (String) -> Void, failure: @escaping (Error) -> Void) throws {
        lateTranscript = transcript
        transcript("Testing")
        level(0.5)
    }
    func finish() async throws -> String { "Testing one" }
    func cancel() {}
}

@MainActor
private final class TestNarrator: Narrating {
    var spoken: [String] = []
    func stream(_ text: String, preferences: Preferences) {}
    func finish(_ text: String, preferences: Preferences) async throws { spoken.append(text) }
    func stop() {}
}

@MainActor
private final class TestScreen: ScreenReading {
    var screensRequested = 0
    func capture(_ areas: [CaptureArea], excluding: Set<String>, sample: Bool) async throws -> [FrameCapture] {
        screensRequested += areas.count
        return []
    }
}

final class CompanionTests: XCTestCase {
    @MainActor private func session(slow: Bool = false) -> Companion {
        var prefs = Preferences()
        prefs.onboarded = true
        prefs.model = Provider.ollama.defaults
        let model = Companion(preferences: prefs, secrets: MemoryStore(), defaults: nil, reader: TestScreen(),
                              microphone: TestMicrophone(), narrator: TestNarrator(),
                              makeClient: { _, _ in DeterministicModel(delay: slow) })
        model.targetApp = { nil }
        return model
    }

    @MainActor func testPromptDraftDoesNotCaptureOrReplaceText() {
        let model = session()
        model.preferences.capture = .display
        let focus = model.focusRequest
        model.prepareDraft("Where is Share?")
        XCTAssertEqual(model.compose, "Where is Share?")
        XCTAssertNotEqual(focus, model.focusRequest)
        model.prepareDraft("Replace this")
        XCTAssertEqual(model.compose, "Where is Share?")
        model.compose = ""
        model.phase = .listening
        model.prepareDraft("Interrupt")
        XCTAssertTrue(model.compose.isEmpty)
        XCTAssertNil(model.operation)
        XCTAssertEqual((model.reader as? TestScreen)?.screensRequested, 0)
        XCTAssertEqual(model.preferences.sharing, .display)
    }

    @MainActor func testVoiceThroughHistoryAndSpeech() async throws {
        let model = session()
        var suppressed = 0
        model.suppressHold = { suppressed += 1 }
        model.startListening()
        XCTAssertEqual(suppressed, 0)
        XCTAssertEqual(model.currentQuestion, "Testing")
        XCTAssertEqual(model.phase, .listening)
        XCTAssertEqual(model.level, 0.5)
        model.finishListening()
        await model.operation?.value
        XCTAssertEqual(model.phase, .ready)
        XCTAssertEqual(model.conversation.turns.first?.question, "Testing one")
        XCTAssertEqual(model.conversation.turns.first?.answer, "Hello from Testing one")
        XCTAssertEqual((model.narrator as? TestNarrator)?.spoken, ["Hello from Testing one"])
        XCTAssertEqual(model.suggestions, ["Keep going"])
        XCTAssertEqual((model.reader as? TestScreen)?.screensRequested, 0)
        model.cancel()
        (model.microphone as? TestMicrophone)?.lateTranscript?("late")
        XCTAssertTrue(model.currentQuestion.isEmpty)
        XCTAssertTrue(model.caption.isEmpty)
    }

    @MainActor func testVoiceFollowUpsOnlyDraftTheMatchingPrompt() async throws {
        let model = session()
        model.panelVisible = { false }
        model.startListening()
        model.finishListening()
        await model.operation?.value
        let turn = try XCTUnwrap(model.floatingSuggestions)
        model.draftFollowUp("Keep going", for: UUID())
        model.draftFollowUp("Unexpected", for: turn)
        XCTAssertTrue(model.compose.isEmpty)
        model.draftFollowUp("Keep going", for: turn)
        XCTAssertNil(model.floatingSuggestions)
        XCTAssertEqual(model.compose, "Keep going")
        XCTAssertEqual(model.conversation.turns.count, 1)
        XCTAssertNil(model.operation)
        model.draftFollowUp("Unexpected", for: turn)
        XCTAssertEqual(model.compose, "Keep going")
    }

    @MainActor func testCancellationRejectsLateAnswers() async {
        let model = session(slow: true)
        model.send("Old")
        let previous = model.operation
        await Task.yield()
        model.cancel()
        await previous?.value
        XCTAssertTrue(model.conversation.turns.isEmpty)
        XCTAssertTrue(model.streaming.isEmpty)
        XCTAssertTrue(model.suggestions.isEmpty)
        XCTAssertEqual(model.phase, .ready)
    }

    @MainActor func testTypedFollowUpAndNewConversation() async {
        let model = session()
        model.send("One")
        await model.operation?.value
        model.send("Two")
        await model.operation?.value
        XCTAssertEqual(model.chats.count, 1)
        XCTAssertEqual(model.conversation.turns.map(\.question), ["One", "Two"])
        XCTAssertEqual((model.narrator as? TestNarrator)?.spoken.count, 0)
        model.newChat()
        XCTAssertEqual(model.availableChats.count, 1)
        model.setModel(Provider.openAI.defaults)
        XCTAssertTrue(model.availableChats.isEmpty)
        XCTAssertTrue(model.conversation.turns.isEmpty)
        model.clearHistory()
        XCTAssertTrue(model.chats.isEmpty)
    }

    @MainActor func testAgentDoesNotSendWithoutScreen() async {
        let model = session()
        model.mode = .agent
        model.send("Click it")
        await model.operation?.value
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNil(model.review)
        XCTAssertTrue(model.conversation.turns.isEmpty)
        XCTAssertEqual(model.compose, "Click it")
    }

    @MainActor func testDictationDoesNotUseModelOrScreenWhenFieldIsUnavailable() async {
        let model = session()
        model.preferences.capture = .all
        model.startListening(dictation: true)
        model.finishListening()
        await model.operation?.value
        XCTAssertEqual(model.recoveryText, "Testing one")
        XCTAssertTrue(model.conversation.turns.isEmpty)
        XCTAssertEqual((model.reader as? TestScreen)?.screensRequested, 0)
        XCTAssertEqual((model.narrator as? TestNarrator)?.spoken.count, 0)
    }
}
