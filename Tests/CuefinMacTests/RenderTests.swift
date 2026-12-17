import AppKit
import CuefinCore
import SwiftUI
import XCTest
@testable import CuefinKit

/// Render only our own view hierarchy with invented data. No screen, microphone or keys are read.
final class RenderTests: XCTestCase {
    @MainActor func testPanelRendering() throws {
        _ = NSApplication.shared
        let prefs = Preferences()
        let model = Companion(preferences: prefs, secrets: MemoryStore(), defaults: nil)
        let directory = ProcessInfo.processInfo.environment["CUEFIN_RENDER_DIR"].map { URL(fileURLWithPath: $0) }
        if let directory { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }

        func render<V: View>(_ content: V, _ name: String, _ scheme: ColorScheme = .light,
                             width: CGFloat = 434, height: CGFloat = 658) throws {
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            let view = content.frame(width: width, height: height)
                .background(Color.panelPaper).environment(\.colorScheme, scheme)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            window.contentView = host
            host.frame = rect
            host.layoutSubtreeIfNeeded()
            window.display()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(png.count, 5000, name)
            XCTAssertEqual(host.bounds.width, width, accuracy: 1)
            if let directory {
                if name == "travel" {
                    let jpeg = try XCTUnwrap(bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.9]))
                    try jpeg.write(to: directory.appendingPathComponent("travel.jpg"))
                } else {
                    try png.write(to: directory.appendingPathComponent(name + ".png"))
                }
            }
            window.close()
        }

        try render(Welcome(model: model), "welcome")
        try render(Welcome(model: model), "welcome-dark", .dark)
        try render(SetupStep(step: 2, title: "Choose your model", detail: "Use a provider key or a local server.", back: {}) {
            ModelForm(model: model, setup: true)
        }, "connect")
        model.preferences.onboarded = true
        model.preferences.capture = .display
        model.route = .chat
        try render(Panel(model: model), "chat")
        try render(Panel(model: model), "chat-dark", .dark)
        try render(Panel(model: model), "chat-compact", width: 380, height: 420)
        model.mode = .agent
        model.preferences.capture = .off
        try render(Panel(model: model), "agent-no-screen", .dark, width: 380, height: 520)
        model.mode = .explain
        try render(Panel(model: model), "explain")
        let example = """
        Light enters the lens.
        The sensor records it.
        The camera saves a picture.
        <cue>{"steps":[{"title":"Let in light","flow":["Lens","Sensor","Photo"],"focus":1},{"title":"Capture the light","flow":["Lens","Sensor","Photo"],"focus":2},{"title":"Save the image","flow":["Lens","Sensor","Photo"],"focus":3}]}</cue>
        """
        let explanation = try Guidance.parse(example, screens: [], mode: .explain)
        model.record("How does a camera work?", reply: explanation, areas: [], explanation: explanation.explanation)
        let turn = try XCTUnwrap(model.conversation.turns.last)
        model.replay(turn)
        model.seek(1, for: turn.id)
        let frame = try XCTUnwrap(model.drawing?.lesson)
        let board = ExplanationOverlay(frame: frame, displaySize: CGSize(width: 520, height: 305),
                                       card: CGRect(x: 41, y: 35, width: 438, height: 235), anchor: nil,
                                       color: .ocean, subtitles: true, animate: false)
        try render(board, "diagram", width: 520, height: 305)
        try render(board, "diagram-dark", .dark, width: 520, height: 305)
        try render(Panel(model: model), "lesson")
        model.newChat()
        model.mode = .guide
        model.preferences.capture = .display
        let display = CGRect(x: 0, y: 0, width: 1210, height: 730)
        let area = CaptureArea(index: 1, id: 0, display: display, frame: display, scale: 1)
        let mark = Mark(type: .point, screen: 1, x: 1131.0 / 1.21, y: 108.0 / 0.73, label: "Share")
        model.record("How do I share a link to this document?",
            reply: Reply(text: "Click **Share** in the upper-right corner. Choose **Copy Link** to put the link on your clipboard.",
                         marks: [mark]), areas: [area])
        model.suggestions = ["Who can open the link?", "How do I make it read-only?"]
        try render(Panel(model: model), "response")
        try render(Panel(model: model), "response-dark", .dark)
        let drawing = Drawing(marks: [mark], areas: [area])
        model.drawing = drawing
        try render(ExampleDesktop(model: model, drawing: drawing), "guide", width: 1210, height: 730)
        try render(ExampleDesktop(model: model, drawing: drawing).visionFixture, "travel", width: 960, height: 704)
        model.drawing = nil
        let parsed = try Guidance.parse(#"Check it.<cue>{"action":{"type":"click","screen":1,"x":935,"y":148}}</cue>"#,
                                        screens: [1], mode: .agent)
        let pixels = [UInt8](repeating: 120, count: SceneSample.columns * SceneSample.rows)
        let sample = try XCTUnwrap(SceneSample(pixels))
        let app = TargetApp(pid: 1234, bundle: "com.example.trips", name: "Trip Notes")
        model.mode = .agent
        model.review = ReviewTicket(action: try XCTUnwrap(parsed.proposal), app: app, area: area,
                                    scene: sample, capturedAt: .now, step: 1, goal: "Share a link")
        try render(Panel(model: model), "review")
        model.review = nil
        model.mode = .guide
        model.route = .history
        try render(Panel(model: model), "history")
        model.route = .settings
        for tab in [SettingsTab.general, .model, .voice] {
            model.tab = tab
            try render(Panel(model: model), "settings-" + tab.rawValue)
        }
        if let directory { try IconArtwork.write(to: directory.appendingPathComponent("icon.png")) }
    }
}
