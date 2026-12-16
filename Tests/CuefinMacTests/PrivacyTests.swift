import AppKit
import CuefinCore
import XCTest
@testable import CuefinKit

final class MemoryStore: SecretStore {
    var values: [String: String] = [:]
    func read(_ account: String) throws -> String? { values[account] }
    func write(_ value: String, to account: String) throws { values[account] = value }
    func delete(_ account: String) throws { values.removeValue(forKey: account) }
    func clear() throws { values.removeAll() }
}

final class PrivacyTests: XCTestCase {
    func testArchiveEncryptionDataLossGuardAndWipe() throws {
        let store = MemoryStore()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let archive = ChatArchive(store: store, folder: folder)
        var chat = Conversation(destination: "my-server")
        chat.append("Private question", reply: Reply(text: "Private answer"))
        try archive.write([chat])
        let bytes = try Data(contentsOf: archive.location)
        XCTAssertNil(bytes.range(of: Data("Private".utf8)))
        XCTAssertEqual(try archive.read(), [chat])
        try store.clear()
        XCTAssertThrowsError(try archive.read())
        XCTAssertThrowsError(try archive.write([chat]))
        XCTAssertEqual(try Data(contentsOf: archive.location), bytes)
        try archive.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: archive.location.path))
    }

    func testFreshInstallAndModelSwitch() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var prefs = Preferences.load(from: defaults)
        XCTAssertEqual(prefs.sharing, .off)
        XCTAssertEqual(prefs.recognition, .local)
        XCTAssertFalse(prefs.keepChats)
        XCTAssertFalse(prefs.onboarded)
        prefs.capture = .display
        var config = Provider.ollama.defaults
        config.textOnly = true
        prefs.select(config)
        XCTAssertEqual(prefs.sharing, .off)
        XCTAssertTrue(prefs.excludedBundleIDs.contains("com.apple.passwords"))
        prefs.save(to: defaults)
        XCTAssertEqual(Preferences.load(from: defaults), prefs)
    }

    @MainActor func testPermissionsCanResumeAndEndpointChangesRequireNewConsent() async throws {
        var prefs = Preferences()
        prefs.setupNeedsPermissions = true
        prefs.capture = .display
        let model = Companion(preferences: prefs, secrets: MemoryStore(), defaults: nil)
        XCTAssertEqual(model.route, .access)
        model.completeSetup()
        XCTAssertEqual(model.route, .chat)
        XCTAssertNil(model.preferences.setupNeedsPermissions)
        let loopback = Provider.ollama.defaults
        model.setModel(loopback)
        XCTAssertEqual(model.preferences.sharing, .off)
        model.preferences.capture = .region
        var alternate = loopback
        alternate.model = "another-model"
        model.setModel(alternate)
        XCTAssertEqual(model.preferences.sharing, .region)
        alternate.baseURL = "https://example.org"
        model.setModel(alternate)
        XCTAssertEqual(model.preferences.sharing, .off)
    }

    @MainActor func testEmptySelectionRequestsNoScreenPermission() async throws {
        let result = try await DesktopCapture().capture([], excluding: [], sample: false)
        XCTAssertTrue(result.isEmpty)
    }
}
