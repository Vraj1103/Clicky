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
    /// Opt in on a disposable macOS runner. Use synthetic keys and a unique service to isolate
    /// the test from the user's actual credentials and exercise the macOS Security framework.
    func testKeychainRoundTripAndFullReset() throws {
        guard ProcessInfo.processInfo.environment["CUEFIN_TEST_KEYCHAIN"] == "1" else {
            throw XCTSkip("Keychain integration is opt-in on a personal Mac.")
        }
        let store = KeychainStore(service: "io.github.vraj1103.Cuefin.test." + UUID().uuidString)
        let unrelated = KeychainStore(service: store.service + ".other")
        defer { try? store.clear(); try? unrelated.clear() }
        let model = try XCTUnwrap(Provider.openAI.defaults.credentialAccount)
        let voice = try XCTUnwrap(AudioService.speech.defaults.credentialAccount)
        let live = LiveTranscription().credentialAccount
        XCTAssertNil(try store.read(model))
        try store.write("model-test", to: model)
        try store.write("voice-test", to: voice)
        try store.write("live-test", to: live)
        try unrelated.write("unrelated-test", to: live)
        XCTAssertEqual(try store.read(model), "model-test")
        try store.write("changed", to: model)
        XCTAssertEqual(try store.read(model), "changed")
        XCTAssertEqual(try store.read(voice), "voice-test")
        try store.delete(model)
        XCTAssertNil(try store.read(model))
        XCTAssertEqual(try store.read(live), "live-test")
        try store.clear()
        XCTAssertNil(try store.read(voice))
        XCTAssertNil(try store.read(live))
        XCTAssertEqual(try unrelated.read(live), "unrelated-test")
        try store.clear()
    }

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
