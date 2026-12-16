import AppKit
import CuefinCore
import XCTest
@testable import CuefinKit

final class FlightExampleTests: XCTestCase {
    @MainActor private func model() -> Companion {
        var prefs = Preferences()
        prefs.onboarded = true
        return Companion(preferences: prefs, secrets: MemoryStore(), defaults: nil)
    }

    @MainActor func testYouTubeChoiceIsADraftAndNeverStartsSharing() {
        let app = model()
        app.mode = .agent
        var opened: URL?
        app.tryVideoExample { opened = $0; return true }
        XCTAssertEqual(opened?.absoluteString, "https://www.youtube.com/watch?v=RrkH0jfX-4Y&t=258s")
        XCTAssertEqual(app.mode, .guide)
        XCTAssertEqual(app.route, .chat)
        XCTAssertTrue(app.pinned)
        XCTAssertTrue(app.compose.contains("jet"))
        XCTAssertEqual(app.phase, .ready)
        XCTAssertEqual(app.preferences.sharing, .off)
        XCTAssertNil(app.operation)
        XCTAssertTrue(app.conversation.turns.isEmpty)
    }

    @MainActor func testVideoExamplePreservesDraftAndHonorsTextOnlyAndPause() {
        let app = model()
        app.compose = "Keep this message"
        app.tryVideoExample { _ in XCTFail("Existing draft"); return false }
        XCTAssertEqual(app.compose, "Keep this message")
        app.compose = ""
        app.preferences.model.textOnly = true
        app.tryVideoExample { _ in XCTFail("No vision model"); return false }
        app.preferences.model.textOnly = false
        app.paused = true
        app.tryVideoExample { _ in XCTFail("Paused"); return false }
        XCTAssertTrue(app.compose.isEmpty)
        app.paused = false
        app.tryVideoExample { _ in false }
        XCTAssertTrue(app.compose.isEmpty)
        XCTAssertFalse(app.pinned)
    }
}
