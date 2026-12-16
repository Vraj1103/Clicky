import AppKit
import ApplicationServices
import CuefinCore
import XCTest
@testable import CuefinKit

private struct ReviewModel: ModelClient {
    var typeText = false

    func answer(_ input: ModelInput, update: @escaping @Sendable (String) async -> Void) async throws -> Reply {
        guard input.history.isEmpty else { return Reply(text: "The step is complete.") }
        let proposal = typeText ? #"{"type":"type","screen":1,"text":"hello"}"#
                                : #"{"type":"click","screen":1,"x":400,"y":200}"#
        let answer = "Please check the target.<cue>{\"action\":" + proposal +
          ",\"marks\":[{\"type\":\"point\",\"screen\":1,\"x\":700,\"y\":800,\"label\":\"Other\"}]}</cue>"
        return try Guidance.parse(answer, screens: Set(input.images.map(\.index)), mode: input.mode)
    }
}

@MainActor
private final class TestFrames: ScreenReading {
    var calls: [[CaptureArea]] = []
    var brightness: UInt8 = 130
    func capture(_ areas: [CaptureArea], excluding: Set<String>, sample: Bool) async throws -> [FrameCapture] {
        calls.append(areas)
        let pixels = [UInt8](repeating: brightness, count: SceneSample.rows * SceneSample.columns)
        return areas.map { area in
            FrameCapture(area: area, image: ScreenImage(index: area.index, jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9])),
                         sample: sample ? SceneSample(pixels) : nil)
        }
    }
}

@MainActor
private final class TestActions: DesktopActing {
    var calls: [ReviewTicket] = []
    var field: FieldFocus?
    func focus(in app: TargetApp, excluded: Set<String>) -> FieldFocus? { field }
    func perform(_ ticket: ReviewTicket, excluded: Set<String>) throws { calls.append(ticket) }
    func insert(_ text: String, into app: TargetApp, focus: FieldFocus, excluded: Set<String>) throws {
        XCTFail("Unexpected text insertion")
    }
}

final class ReviewTests: XCTestCase {
    @MainActor private func request(typeText: Bool = false, protected: Bool = false,
                                    selection: NSRange? = nil) async throws -> (Companion, TestFrames, TestActions) {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let region = screen.frame.insetBy(dx: 25, dy: 25)
        let area = try CaptureArea(screen, index: 1, region: region)
        let frames = TestFrames()
        let actions = TestActions()
        let app = TargetApp(pid: 124, bundle: protected ? "com.apple.terminal" : "com.example.test", name: "Test app")
        if let selection {
            actions.field = FieldFocus(element: AXUIElementCreateApplication(app.pid),
                                       frame: region.insetBy(dx: 15, dy: 15), selection: selection)
        }
        var settings = Preferences()
        settings.onboarded = true
        settings.model = Provider.ollama.defaults
        settings.capture = .display
        let model = Companion(preferences: settings, secrets: MemoryStore(), defaults: nil,
                              reader: frames, actions: actions, makeClient: { _, _ in ReviewModel(typeText: typeText) })
        model.selectAreas = { _, _ in [area] }
        model.targetApp = { app }
        model.mode = .agent
        model.send("Test the control.")
        await model.operation?.value
        return (model, frames, actions)
    }

    @MainActor func testOnlyTheApprovedActionAndRegionAreUsedOnce() async throws {
        let (model, frames, actions) = try await request()
        let ticket = try XCTUnwrap(model.review)
        XCTAssertEqual(frames.calls.count, 1)
        XCTAssertTrue(actions.calls.isEmpty)
        XCTAssertEqual(model.drawing?.marks.first?.label, "Click here")
        XCTAssertEqual(model.drawing?.marks.first?.x, 400)
        XCTAssertEqual(model.drawing?.marks.count, 1)
        model.approve(ticket)
        model.approve(ticket)
        XCTAssertNil(model.review)
        await model.operation?.value
        XCTAssertEqual(actions.calls.map(\.id), [ticket.id])
        XCTAssertEqual(frames.calls, Array(repeating: [ticket.area], count: 3))
        XCTAssertEqual(model.conversation.turns.last?.answer, "The step is complete.")
        XCTAssertNil(model.errorMessage)
    }

    @MainActor func testChangedPixelsBlockDispatchAndPostActionCapture() async throws {
        let (model, frames, actions) = try await request()
        let ticket = try XCTUnwrap(model.review)
        frames.brightness = 0
        model.approve(ticket)
        await model.operation?.value
        XCTAssertTrue(actions.calls.isEmpty)
        XCTAssertEqual(frames.calls.count, 2)
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor func testChangedApplicationBlocksCapture() async throws {
        let (model, frames, actions) = try await request()
        let ticket = try XCTUnwrap(model.review)
        model.targetApp = { nil }
        model.approve(ticket)
        await model.operation?.value
        XCTAssertTrue(actions.calls.isEmpty)
        XCTAssertEqual(frames.calls.count, 1)
        XCTAssertNotNil(model.errorMessage)
    }

    @MainActor func testDeclineOrCancelRevokesTheTicket() async throws {
        let (model, frames, actions) = try await request()
        let ticket = try XCTUnwrap(model.review)
        model.decline()
        model.approve(ticket)
        XCTAssertNil(model.review)
        XCTAssertNil(model.operation)
        XCTAssertTrue(actions.calls.isEmpty)
        XCTAssertEqual(frames.calls.count, 1)
    }

    @MainActor func testProtectedApplicationIsRejectedBeforeCapture() async throws {
        let (model, frames, _) = try await request(protected: true)
        XCTAssertNil(model.review)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertTrue(frames.calls.isEmpty)
    }

    @MainActor func testTypeRequiresAnUnchangedFieldAndEmptySelection() async throws {
        let (noField, _, _) = try await request(typeText: true)
        XCTAssertNil(noField.review)
        let (selected, _, _) = try await request(typeText: true, selection: NSRange(location: 1, length: 3))
        XCTAssertNil(selected.review)
        let (insertion, _, fake) = try await request(typeText: true, selection: NSRange(location: 1, length: 0))
        let original = try XCTUnwrap(insertion.review?.focus)
        let other = FieldFocus(element: original.element, frame: original.frame, selection: NSRange(location: 2, length: 0))
        XCTAssertFalse(original.matches(other))
        XCTAssertTrue(fake.calls.isEmpty)
        insertion.cancel()
    }
}
