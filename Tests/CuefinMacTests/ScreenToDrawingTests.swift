import AppKit
import CuefinCore
import ImageIO
import XCTest
@testable import CuefinKit

/// Use a synthetic desktop as the pixel source. Exercise the real JPEG encoder and the full
/// provider, guidance and display path without requesting TCC access or contacting an AI vendor.
@MainActor
private final class DocumentCapture: ScreenReading {
    private(set) var frame: FrameCapture?

    func capture(_ areas: [CaptureArea], excluding: Set<String>, sample: Bool) async throws -> [FrameCapture] {
        XCTAssertTrue(excluding.contains("com.apple.passwords"))
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/travel.jpg")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let area = try XCTUnwrap(areas.first)
        let frame = try await DesktopCapture.encode(image, area: area, cursor: CGPoint(x: 141, y: 340), sample: sample)
        self.frame = frame
        return [frame]
    }
}

private struct DocumentTransport: HTTPTransport {
    func chunks(for request: URLRequest, limit: Int) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            do {
                typealias Object = [String: Any]
                XCTAssertEqual(request.url?.path, "/api/chat")
                let body = try XCTUnwrap(request.httpBody)
                let envelope = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? Object)
                let messages = try XCTUnwrap(envelope["messages"] as? [Object])
                let prompt = try XCTUnwrap(messages.last?["content"] as? String)
                XCTAssertTrue(prompt.contains("Where is Share?"))
                XCTAssertTrue(prompt.contains("(141,340)"))
                let images = try XCTUnwrap(messages.last?["images"] as? [String])
                XCTAssertEqual(images.count, 1)
                let data = try XCTUnwrap(Data(base64Encoded: images[0]))
                let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
                let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
                XCTAssertEqual(image.width, 960)
                XCTAssertEqual(image.height, 704)
                let pieces = ["Choose Share.", "<cu",
                              #"e>{"marks":[{"screen":1,"type":"point","x":707,"y":131,"label":"Share"}]}</cue>"#]
                for (index, piece) in pieces.enumerated() {
                    var bytes = try JSONSerialization.data(withJSONObject: [
                        "message": ["content": piece], "done": index == pieces.count - 1
                    ])
                    bytes.append(10)
                    continuation.yield(bytes)
                }
                continuation.finish()
            } catch { continuation.finish(throwing: error) }
        }
    }
}

final class ScreenToDrawingTests: XCTestCase {
    @MainActor func testSyntheticDocumentThroughNativeTurnAndOverlay() async throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let area = try CaptureArea(screen, index: 1)
        var prefs = Preferences()
        prefs.onboarded = true
        prefs.model = Provider.ollama.defaults
        prefs.capture = .display
        prefs.snapText = false
        let reader = DocumentCapture()
        let model = Companion(preferences: prefs, secrets: MemoryStore(), defaults: nil, reader: reader) {
            DirectModel(configuration: $0, key: $1, http: DocumentTransport())
        }
        model.selectAreas = { _, _ in [area] }
        model.send("Where is Share?")
        await model.operation?.value
        XCTAssertEqual(model.phase, .ready)
        XCTAssertNil(model.errorMessage)
        XCTAssertNil(reader.frame?.sample)
        XCTAssertEqual(model.caption, "Choose Share.")
        let turn = try XCTUnwrap(model.conversation.turns.last)
        XCTAssertEqual(turn.answer, "Choose Share.")
        XCTAssertFalse(model.conversation.markdown.contains("<cue>"))
        XCTAssertFalse(model.conversation.markdown.contains("base64"))
        let drawing = try XCTUnwrap(model.drawing)
        let point = try XCTUnwrap(drawing.marks.first).target
        let spot = area.canvas.desktopPoint(point)
        XCTAssertEqual(spot.x, screen.frame.minX + screen.frame.width * 0.707, accuracy: 0.1)
        XCTAssertEqual(spot.y, screen.frame.maxY - screen.frame.height * 0.131, accuracy: 0.1)
        let overlay = PassthroughPanel(frame: screen.frame, level: .floating,
                                      content: MarkLayer(drawing: drawing, display: screen.frame,
                                                         color: .ocean, animate: false))
        XCTAssertTrue(overlay.ignoresMouseEvents)
        XCTAssertFalse(overlay.canBecomeKey)
        XCTAssertFalse(overlay.canBecomeMain)
        XCTAssertEqual(overlay.sharingType, .none)
        overlay.close()
        model.clearDrawing()
        model.replay(turn)
        XCTAssertEqual(model.drawing?.marks, drawing.marks)
        model.cancel()
        XCTAssertNil(model.drawing)
        XCTAssertTrue(model.caption.isEmpty)
    }
}
