import AppKit
import AVFoundation
import Speech
import ApplicationServices

enum Capability: String, CaseIterable, Identifiable {
    case screen = "Screen Recording"
    case microphone = "Microphone"
    case recognition = "Speech Recognition"
    case accessibility = "Accessibility"

    var id: Self { self }

    var purpose: String {
        switch self {
        case .screen: return "Share a screenshot when you ask."
        case .microphone: return "Capture a voice question or dictation."
        case .recognition: return "Use Apple’s speech recognizer."
        case .accessibility: return "Insert dictation or approve an agent step."
        }
    }

    var symbol: String {
        switch self {
        case .screen: return "display"
        case .microphone: return "mic"
        case .recognition: return "waveform"
        case .accessibility: return "accessibility"
        }
    }

    private var pane: String {
        switch self {
        case .screen: return "ScreenCapture"
        case .microphone: return "Microphone"
        case .recognition: return "SpeechRecognition"
        case .accessibility: return "Accessibility"
        }
    }

    var granted: Bool {
        switch self {
        case .screen: return CGPreflightScreenCaptureAccess()
        case .microphone: return AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        case .recognition: return SFSpeechRecognizer.authorizationStatus() == .authorized
        case .accessibility: return AXIsProcessTrusted()
        }
    }

    @MainActor func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    @MainActor func request() async {
        if granted { return }
        switch self {
        case .screen:
            if !CGRequestScreenCaptureAccess() { openSettings() }
        case .microphone:
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
            } else { openSettings() }
        case .recognition:
            if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    SFSpeechRecognizer.requestAuthorization { _ in continuation.resume() }
                }
            } else { openSettings() }
        case .accessibility:
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        }
    }
}
