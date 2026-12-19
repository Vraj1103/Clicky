import AppKit
import CuefinCore
import WebKit
import XCTest
@testable import CuefinKit

final class IllustrationTests: XCTestCase {
    private let lesson = """
    A modified 747 carries the shuttle.
    Its wings deflect air downward.
    <cue>{"steps":[{"title":"Shuttle carrier","visual":{"scene":"carrier"},"focus":1},{"title":"Lift","visual":{"scene":"lift"},"focus":3}]}</cue>
    """

    @MainActor private func session() -> Companion {
        _ = NSApplication.shared
        var prefs = Preferences()
        prefs.onboarded = true
        prefs.model = Provider.ollama.defaults
        return Companion(preferences: prefs, secrets: MemoryStore(), defaults: nil)
    }

    @MainActor func testOfflineExamplesBeforeSetupDoNotTouchTheDesktopOrHistory() throws {
        let model = session()
        model.preferences.onboarded = false
        model.compose = "Leave this unsent"
        for topic in LessonExample.allCases {
            model.showExample(topic)
            let frame = try XCTUnwrap(model.drawing?.lesson)
            XCTAssertTrue(frame.example)
            XCTAssertFalse(frame.anchored)
            XCTAssertTrue(frame.explanation.steps.allSatisfy { $0.marks.isEmpty })
            XCTAssertTrue(model.conversation.turns.isEmpty)
            XCTAssertNil(model.operation)
            XCTAssertEqual(model.compose, "Leave this unsent")
            XCTAssertFalse(model.preferences.onboarded)
            model.clearDrawing()
        }
    }

    @MainActor func testCardIsMovableResizableAndOnlyDraftsAfterAValidSelection() throws {
        let model = session()
        let reply = try Guidance.parse(lesson, screens: [], mode: .explain)
        model.record("How?", reply: reply, areas: [], explanation: reply.explanation)
        let turn = try XCTUnwrap(model.conversation.turns.first)
        model.replay(turn)
        let rect = CGRect(x: 15, y: 240, width: 540, height: 420)
        let panel = IllustratedPanel(frame: rect, bounds: CGRect(x: 0, y: 0, width: 1024, height: 768),
                                     model: model, turn: turn.id)
        defer { panel.close(); model.cancel() }
        XCTAssertFalse(panel.ignoresMouseEvents)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertEqual(panel.sharingType, .none)
        XCTAssertTrue(panel.styleMask.contains(.resizable))
        panel.resizeFromGrip(start: rect, delta: CGPoint(x: 40, y: -50))
        XCTAssertEqual(panel.frame.width, 580, accuracy: 1)
        XCTAssertEqual(panel.frame.height, 470, accuracy: 1)
        XCTAssertEqual(panel.frame.maxY, rect.maxY, accuracy: 1)
        let firstID = try XCTUnwrap(model.drawing?.id)
        model.choosePart(1, in: UUID())
        model.choosePart(-1, in: firstID)
        model.choosePart(200, in: firstID)
        XCTAssertNil(model.selectedPart)
        model.choosePart(3, in: firstID)
        XCTAssertEqual(model.selectedPart, 3)
        XCTAssertTrue(model.lessonHeld)
        XCTAssertTrue(model.compose.isEmpty)
        model.compose = "An unsent question"
        model.draftPartQuestion(in: firstID)
        XCTAssertEqual(model.compose, "An unsent question")
        model.compose = ""
        model.draftPartQuestion(in: firstID)
        XCTAssertTrue(model.compose.contains("Engines"))
        XCTAssertEqual(model.mode, .explain)
        XCTAssertNil(model.operation)
        XCTAssertEqual(model.conversation.turns.count, 1)
        model.seek(1, for: turn.id)
        XCTAssertNil(model.selectedPart)
        model.choosePart(0, in: firstID)
        XCTAssertNil(model.selectedPart)
        model.toggleLesson(for: turn.id)
        XCTAssertFalse(model.lessonHeld)
        model.cancel()
        XCTAssertNil(model.drawing)
    }

    @MainActor func testCropLifespanAndSessionReplay() throws {
        let model = session()
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let jpeg = try Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/endeavour.jpg"))
        let area = try CaptureArea(try XCTUnwrap(NSScreen.screens.first), index: 1)
        let input = """
        The shuttle sits above the jet.
        The carrier supports it.
        <cue>{"steps":[{"title":"Zoom in","visual":{"photo":{"screen":1,"x":250,"y":200,"x2":650,"y2":500}}},{"title":"Assembly","visual":{"scene":"carrier"}}]}</cue>
        """
        let reply = try Guidance.parse(input, screens: [1], mode: .explain)
        let plan = try XCTUnwrap(reply.explanation)
        let capture = FrameCapture(area: area, image: ScreenImage(index: 1, jpeg: jpeg), sample: nil)
        model.record("What is that?", reply: reply, areas: [area], explanation: plan)
        let turn = try XCTUnwrap(model.conversation.turns.first)
        model.replay(turn)
        model.preparePhotos(for: plan, captures: [capture])
        let copy = try XCTUnwrap(model.lessonPhotos[0])
        XCTAssertEqual(copy.width, 384)
        XCTAssertEqual(copy.height, 162)
        let encoded = String(decoding: try JSONEncoder().encode(model.conversation), as: UTF8.self)
        XCTAssertFalse(encoded.contains("photo"))
        XCTAssertFalse(encoded.contains(jpeg.prefix(256).base64EncodedString()))
        model.clearDrawing()
        XCTAssertTrue(model.lessonPhotos.isEmpty)
        model.replay(turn)
        XCTAssertNotNil(model.drawing)
        XCTAssertTrue(model.lessonPhotos.isEmpty)
        model.screenChanged()
        model.replay(turn)
        XCTAssertNil(model.drawing)
        model.cancel()
    }

    /// Render in the *actual* isolated WebKit client world on both Mac runners,
    /// with no screen capture permission, provider, asset server or WebGL.
    @MainActor func testSharedRendererInWebKit() async throws {
        _ = NSApplication.shared
        XCTAssertNotNil(IllustrationAssets.script)
        let reply = try Guidance.parse(lesson, screens: [], mode: .explain)
        let steps = try XCTUnwrap(reply.explanation?.steps)
        let host = IllustrationView.Coordinator()
        let web = host.makeView()
        let rect = CGRect(x: 0, y: 0, width: 840, height: 420)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = web
        window.orderFrontRegardless()
        defer { host.disconnect(web); window.close() }
        let directory = ProcessInfo.processInfo.environment["CUEFIN_RENDER_DIR"].map { URL(fileURLWithPath: $0) }
        if let directory { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        var chosen: Int?
        for (i,step) in steps.enumerated() {
            let loaded = expectation(description: "Render \(step.title)")
            host.didRender = { loaded.fulfill() }
            let input = IllustrationView(id: UUID(), visual: try XCTUnwrap(step.visual),
                                        focus: step.focus, paused: true, reduced: false, pick: { chosen = $0 },
                                        failed: { XCTFail("Renderer failed"); loaded.fulfill() })
            host.update(input, view: web)
            await fulfillment(of: [loaded], timeout: 20)
            XCTAssertEqual(web.url?.absoluteString, "about:blank")
            let count = try await evaluate("window.stage.regions.length", in: web)
            XCTAssertEqual(count, i == 0 ? 5 : 4)
            if i == 0 {
                let visible = try await evaluate("new Set(window.stage.raster.ids).size", in: web)
                XCTAssertEqual(visible, 6)
                try await snapshot(web, name: "carrier", directory: directory)
                let picked = try await evaluate("window.stage.turn(-1.25,0.43); window.stage.select(3,true); window.stage.selected", in: web)
                XCTAssertEqual(picked, 3)
                try await snapshot(web, name: "carrier-turned", directory: directory)
                XCTAssertEqual(chosen, 3)
            } else {
                try await snapshot(web, name: "lift", directory: directory)
            }
        }
    }

    @MainActor private func evaluate(_ source: String, in web: WKWebView) async throws -> Int {
        try await withCheckedThrowingContinuation { continuation in
            web.evaluateJavaScript(source, in: nil, in: .defaultClient) { result in
                do { continuation.resume(returning: try XCTUnwrap(result.get() as? Int)) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }

    @MainActor private func snapshot(_ web: WKWebView, name: String, directory: URL?) async throws {
        let image = try await web.takeSnapshot(configuration: nil)
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: tiff))
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(png.count, 8000)
        if let directory { try png.write(to: directory.appendingPathComponent("illustration-\(name).png")) }
    }
}
