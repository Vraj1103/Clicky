import AppKit
import CuefinCore
import XCTest
@testable import CuefinKit

private struct LessonModel: ModelClient {
    func answer(_ input: ModelInput, update: @escaping @Sendable (String) async -> Void) async throws -> Reply {
        XCTAssertEqual(input.mode, .explain)
        XCTAssertTrue(input.images.isEmpty)
        let response = """
        Ask the cache.
        Read the value.
        <cue>{"steps":[{"title":"Lookup","flow":["App","Cache"],"focus":1},{"title":"Hit","flow":["App","Cache"],"focus":2}]}</cue>
        """
        await update("Ask the cache.")
        return try Guidance.parse(response, screens: [], mode: input.mode)
    }
}

@MainActor
private final class LessonVoice: Narrating {
    var spoken: [String] = []
    var onSpeak: (() -> Void)?
    func stream(_ text: String, preferences: Preferences) { XCTFail("Wait for the visual cue") }
    func finish(_ text: String, preferences: Preferences) async throws {
        spoken.append(text)
        onSpeak?()
    }
    func stop() {}
}

final class LessonPlaybackTests: XCTestCase {
    @MainActor private func session(_ voice: LessonVoice, speak: NarrationPolicy) -> Companion {
        _ = NSApplication.shared
        var prefs = Preferences()
        prefs.onboarded = true
        prefs.model = Provider.ollama.defaults
        prefs.speak = speak
        let model = Companion(preferences: prefs, secrets: MemoryStore(), defaults: nil,
                              narrator: voice, makeClient: { _, _ in LessonModel() })
        model.mode = .explain
        return model
    }

    @MainActor func testSystemSpeechAndSilentReplay() async throws {
        let voice = LessonVoice()
        let model = session(voice, speak: .always)
        var frames: [Int] = []
        voice.onSpeak = { [weak model] in frames.append(model?.drawing?.lesson?.index ?? -1) }
        model.send("How?")
        await model.operation?.value
        XCTAssertEqual(voice.spoken, ["Ask the cache.", "Read the value."])
        XCTAssertEqual(frames, [0, 1])
        XCTAssertEqual(model.caption, "Read the value.")
        let turn = try XCTUnwrap(model.conversation.turns.first)
        XCTAssertTrue(turn.marks.isEmpty)
        XCTAssertNil(model.review)
        model.replay(turn)
        let initial = try XCTUnwrap(model.drawing?.lesson)
        XCTAssertEqual(initial.index, 0)
        XCTAssertEqual(model.caption, "Ask the cache.")
        let prior = model.fade
        model.seek(1, for: turn.id)
        await prior?.value
        XCTAssertEqual(model.drawing?.lesson?.index, 1)
        model.seek(-1, for: turn.id)
        model.seek(0, for: UUID())
        XCTAssertEqual(model.drawing?.lesson?.index, 1)
        XCTAssertEqual(voice.spoken.count, 2)
        model.replay(turn)
        let pending = model.fade
        model.clearDrawing()
        await pending?.value
        XCTAssertNil(model.drawing)
        XCTAssertTrue(model.caption.isEmpty)
        model.cancel()
    }

    @MainActor func testRemoteVoiceSynthesizesOnlyTheVisibleAnswerOnce() async {
        let voice = LessonVoice()
        let model = session(voice, speak: .always)
        model.preferences.narration = .remote
        model.send("How?")
        await model.operation?.value
        XCTAssertEqual(voice.spoken, ["Ask the cache.\nRead the value."])
        XCTAssertEqual(model.drawing?.lesson?.index, 1)
        model.cancel()
    }

    @MainActor func testNoScreenBoardIsPassiveAndDismissible() async throws {
        let voice = LessonVoice()
        let model = session(voice, speak: .never)
        model.send("How?")
        await model.operation?.value
        let frame = try XCTUnwrap(model.drawing?.lesson)
        XCTAssertFalse(frame.anchored)
        let rect = CGRect(x: 0, y: 0, width: 800, height: 600)
        let view = ExplanationOverlay(frame: frame, displaySize: rect.size,
                                      card: CGRect(x: 330, y: 180, width: 438, height: 235),
                                      anchor: nil, color: .ocean, subtitles: true, animate: false)
        let overlay = PassthroughPanel(frame: rect, level: .floating, content: view)
        XCTAssertTrue(overlay.ignoresMouseEvents)
        XCTAssertFalse(overlay.canBecomeKey)
        XCTAssertEqual(overlay.sharingType, .none)
        overlay.close()
        XCTAssertTrue(voice.spoken.isEmpty)
        model.cancel()
        XCTAssertNil(model.drawing)
        XCTAssertFalse(model.canCancel)
    }

    @MainActor func testChangedContextRefusesAnchoredReplay() throws {
        let model = session(LessonVoice(), speak: .never)
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let area = try CaptureArea(screen, index: 1)
        let response = """
        Look here.
        Read the value.
        <cue>{"steps":[{"title":"Lookup","marks":[{"type":"point","screen":1,"x":100,"y":90}]},{"title":"Hit","flow":["App","Cache"]}]}</cue>
        """
        let reply = try Guidance.parse(response, screens: [1], mode: .explain)
        model.record("How?", reply: reply, areas: [area], explanation: reply.explanation)
        let turn = try XCTUnwrap(model.conversation.turns.first)
        model.replay(turn)
        XCTAssertEqual(model.drawing?.marks.first?.screen, 1)
        model.screenChanged()
        model.replay(turn)
        XCTAssertNil(model.drawing)
        XCTAssertNotNil(model.notice)
        model.cancel()
    }
}
