import AppKit
import CuefinCore
import Foundation
import SwiftUI

enum CaptureMode: String, Codable, CaseIterable {
    case off = "No screen"
    case display = "This display"
    case region = "Select area"
    case all = "All displays"

    var icon: String {
        switch self {
        case .off: return "eye.slash"
        case .display: return "display"
        case .region: return "viewfinder"
        case .all: return "rectangle.on.rectangle"
        }
    }
}

enum HoldShortcut: String, Codable, CaseIterable {
    case controlOption = "⌃ ⌥"
    case controlShift = "⌃ ⇧"
    case commandOption = "⌘ ⌥"
    case off = "Off"

    var flags: CGEventFlags {
        switch self {
        case .controlOption: return [.maskControl, .maskAlternate]
        case .controlShift: return [.maskControl, .maskShift]
        case .commandOption: return [.maskCommand, .maskAlternate]
        case .off: return []
        }
    }

    var spoken: String {
        switch self {
        case .controlOption: return "Control and Option"
        case .controlShift: return "Control and Shift"
        case .commandOption: return "Command and Option"
        case .off: return "Disabled"
        }
    }
}

enum RecognitionMode: String, Codable, CaseIterable {
    case local = "On-device"
    case apple = "Apple Speech"
    case assembly = "AssemblyAI"
    case remote = "Custom API"
}

enum NarrationMode: String, Codable, CaseIterable {
    case system = "Mac voice"
    case remote = "Custom API"
    case eleven = "ElevenLabs"
}

enum NarrationPolicy: String, Codable, CaseIterable {
    case voice = "Voice questions"
    case always = "All replies"
    case never = "Off"
}

enum FinColor: String, Codable, CaseIterable {
    case ocean, iris, rose, tangerine, lagoon
    var tint: Color {
        switch self {
        case .ocean: return Color(red: 0.16, green: 0.42, blue: 0.99)
        case .iris: return Color(red: 0.51, green: 0.32, blue: 0.94)
        case .rose: return Color(red: 0.89, green: 0.25, blue: 0.42)
        case .tangerine: return Color(red: 0.98, green: 0.39, blue: 0.12)
        case .lagoon: return Color(red: 0.0, green: 0.56, blue: 0.53)
        }
    }
}

struct Preferences: Codable, Equatable {
    var model = Provider.openAI.defaults
    var savedModels: [String: ModelConfiguration] = [:]
    var transcription = AudioService.transcription.defaults
    private var streamingService: LiveTranscription?
    var liveSpeech: LiveTranscription {
        get { streamingService ?? LiveTranscription() }
        set { streamingService = newValue }
    }
    var synthesis = AudioService.speech.defaults
    var elevenLabs = AudioService.elevenLabs.defaults
    var recognition = RecognitionMode.local
    var narration = NarrationMode.system
    var speak = NarrationPolicy.voice
    var language = Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
    var voiceID = ""
    var speed = 1.0
    var vocabulary = ""
    var instructions = ""
    var capture = CaptureMode.off
    var excludeApps = "com.apple.Passwords, com.1password.1password, com.agilebits.onepassword7, com.bitwarden.desktop"
    var shortcut = HoldShortcut.controlOption
    var cursorColor = FinColor.ocean
    var cursorAlways = true
    var showSubtitles = true
    var showSuggestions = true
    var snapText = true
    var hoverNotch = false
    var keepChats = false
    var onboarded = false
    var setupNeedsPermissions: Bool?

    var activeAudio: AudioConfiguration? {
        switch narration {
        case .system: return nil
        case .remote: return synthesis
        case .eleven: return elevenLabs
        }
    }

    var excludedBundleIDs: Set<String> {
        Set(excludeApps.components(separatedBy: CharacterSet(charactersIn: ",\n"))
            .map { $0.trimmed.lowercased() }.filter { !$0.isEmpty })
    }

    var sharing: CaptureMode { model.textOnly ? .off : capture }

    mutating func select(_ configuration: ModelConfiguration) {
        savedModels[model.provider.rawValue] = model
        savedModels[configuration.provider.rawValue] = configuration
        if configuration.textOnly || configuration.credentialAccount != model.credentialAccount { capture = .off }
        model = configuration
    }

    private static let storageKey = "cuefin.preferences.1"
    static func load(from defaults: UserDefaults = .standard) -> Self {
        if let data = defaults.data(forKey: storageKey), let value = try? JSONDecoder().decode(Self.self, from: data) {
            return value
        }
        return Self()
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.storageKey) }
    }
}

struct AppIssue: LocalizedError, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

func safeMessage(_ error: Error) -> String {
    if let app = error as? AppIssue { return app.message }
    if let model = error as? CuefinError { return model.localizedDescription }
    if error is CancellationError { return "Stopped." }
    return "That didn’t work. Check your settings and try again."
}
