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
            if let directory { try png.write(to: directory.appendingPathComponent(name + ".png")) }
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
        model.record("How do I share a link to this document?",
            reply: Reply(text: "Click **Share** in the upper-right corner. Choose **Copy Link** to put the link on your clipboard.",
                         marks: [Mark(type: .point, screen: 1, x: 900, y: 65, label: "Share")]), areas: [])
        model.suggestions = ["Who can open the link?", "How do I make it read-only?"]
        try render(Panel(model: model), "response")
        try render(Panel(model: model), "response-dark", .dark)
        model.route = .history
        try render(Panel(model: model), "history")
        model.route = .settings
        for tab in [SettingsTab.general, .model, .voice] {
            model.tab = tab
            try render(Panel(model: model), "settings-" + tab.rawValue)
        }
    }
}
