import AppKit
import CuefinCore
import XCTest
@testable import CuefinKit

/// Replay recorded provider output, never an account, desktop or system audio capture.
private struct FlightRecording: Decodable, Sendable {
    struct Example: Decodable, Sendable {
        struct Response: Decodable, Sendable { let answer: String }
        let question: String
        let response: Response
    }
    let context: [Example]
}

@MainActor
private struct FlightFrame: ScreenReading {
    let jpeg: Data

    func capture(_ areas: [CaptureArea], excluding: Set<String>, sample: Bool) async throws -> [FrameCapture] {
        XCTAssertFalse(sample)
        let area = try XCTUnwrap(areas.first)
        return [FrameCapture(area: area, image: ScreenImage(index: 1, jpeg: jpeg), sample: nil)]
    }
}

private struct RecordedFlightModel: ModelClient {
    let example: FlightRecording.Example
    let jpeg: Data
    let canAnswer: AsyncStream<Void>

    func answer(_ input: ModelInput, update: @escaping @Sendable (String) async -> Void) async throws -> Reply {
        XCTAssertEqual(input.question, example.question)
        XCTAssertEqual(input.images.count, 1)
        XCTAssertEqual(input.images.first?.jpeg, jpeg)
        XCTAssertEqual(input.mode, .guide)
        for await _ in canAnswer { break }
        try Task.checkCancellation()
        await update(example.response.answer)
        return Reply(text: example.response.answer)
    }
}

final class FlightReplayTests: XCTestCase {
    @MainActor func testQuestionAndResizeWhileWaitingForRecordedFlightReply() async throws {
        _ = NSApplication.shared
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let image = try Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/endeavour-context.jpg"))
        let evidence = try Data(contentsOf: root.appendingPathComponent("docs/evidence/flight.json"))
        let recording = try JSONDecoder().decode(FlightRecording.self, from: evidence)
        let example = try XCTUnwrap(recording.context.first)
        let (stream, release) = AsyncStream<Void>.makeStream()
        defer { release.finish() }
        let client = RecordedFlightModel(example: example, jpeg: image, canAnswer: stream)
        var prefs = Preferences()
        prefs.onboarded = true
        prefs.snapText = false
        prefs.capture = .display
        prefs.model = ModelConfiguration(provider: .compatible, baseURL: "http://127.0.0.1:18299/v1",
                                         model: "qwen3-vl")
        let app = Companion(preferences: prefs, secrets: MemoryStore(), defaults: nil,
                            reader: FlightFrame(jpeg: image), makeClient: { _, _ in client })
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let area = try CaptureArea(screen, index: 1)
        app.selectAreas = { _, _ in [area] }
        let panel = CompanionPanel(model: app)
        defer { panel.close() }
        panel.appearance = NSAppearance(named: .aqua)
        let usable = CompanionPanel.usable(screen)
        panel.present(on: screen, anchorX: usable.midX)
        let folder = ProcessInfo.processInfo.environment["CUEFIN_RENDER_DIR"].map {
            URL(fileURLWithPath: $0).appendingPathComponent("flight", isDirectory: true)
        }
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

        // Capture the actual hosted hierarchy at each new size, with no desktop pixels.
        @MainActor func capture(_ name: String) async throws {
            guard let folder else { return }
            try await Task.sleep(for: .milliseconds(65))
            panel.displayIfNeeded()
            let host = try XCTUnwrap(panel.contentView)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(png.count, 5000)
            try png.write(to: folder.appendingPathComponent(name + ".png"))
        }

        app.tryVideoExample { _ in true }
        XCTAssertEqual(app.compose, example.question)
        try await capture("intro")
        app.notice = nil
        panel.setFrameOrigin(CGPoint(x: usable.maxX - panel.frame.width - 16, y: panel.frame.minY))
        try await capture("draft")
        app.send(app.compose)
        for _ in 0..<80 where app.phase == .ready {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(app.phase, .thinking)
        try await capture("reading")
        let start = panel.frame
        panel.beginGripResize()
        for i in 1...16 {
            let f = CGFloat(i) / 16
            panel.resizeFromGrip(start: start, delta: CGPoint(x: -44 * f, y: 124 * f))
            try await capture(String(format: "resize-%02d", i))
        }
        panel.endGripResize()
        let resized = panel.frame
        XCTAssertLessThan(resized.width, start.width)
        XCTAssertLessThan(resized.height, start.height)
        XCTAssertEqual(resized.maxY, start.maxY, accuracy: 1)
        release.yield(())
        await app.operation?.value
        XCTAssertNil(app.errorMessage)
        XCTAssertEqual(app.conversation.turns.last?.answer, example.response.answer)
        XCTAssertEqual(app.phase, .ready)
        XCTAssertEqual(panel.frame, resized)
        try await capture("answer")
        panel.orderOut(nil)
        panel.present(on: screen, anchorX: usable.midX)
        XCTAssertEqual(panel.frame, resized)
    }
}
