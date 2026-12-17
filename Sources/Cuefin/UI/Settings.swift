import AppKit
import AVFoundation
import CuefinCore
import ServiceManagement
import Speech
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: Companion

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                IconButton("chevron.left", "Back to chat") { model.route = .chat }
                Text("Settings").font(.rounded(19, .bold)).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(PanelDragArea().help("Drag to move"))
                IconButton("xmark", "Close") { model.hidePanel?() }
            }.padding(.horizontal, 16).padding(.vertical, 12)
            Picker("Settings", selection: $model.tab) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in Text(tab.rawValue).tag(tab) }
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
                .frame(maxWidth: 530).padding(.horizontal, 20).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    switch model.tab {
                    case .general: GeneralSettings(model: model)
                    case .model: ModelForm(model: model)
                    case .voice: VoiceSettings(model: model)
                    case .privacy: PrivacySettings(model: model)
                    }
                }.frame(maxWidth: 530).padding(.horizontal, 21).padding(.top, 6).padding(.bottom, 25)
            }.id(model.tab)
        }
    }
}

struct GeneralSettings: View {
    @ObservedObject var model: Companion
    @State private var launchAtLogin = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Cursor")
            HStack(spacing: 15) {
                Fin(color: model.preferences.cursorColor.tint).frame(width: 46, height: 46)
                    .shadow(color: .black.opacity(0.1), radius: 3, y: 1)
                Spacer()
                ForEach(FinColor.allCases, id: \.self) { option in
                    Button { model.preferences.cursorColor = option } label: {
                        Circle().fill(option.tint).frame(width: 24, height: 24)
                            .overlay(Circle().stroke(option.tint, lineWidth: model.preferences.cursorColor == option ? 2 : 0)
                                .padding(-4))
                    }.buttonStyle(.plain).help(option.rawValue.capitalized)
                        .accessibilityLabel(option.rawValue.capitalized + " cursor")
                        .accessibilityAddTraits(model.preferences.cursorColor == option ? .isSelected : [])
                }
            }.padding(.horizontal, 16).padding(.vertical, 10).tile()
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Follow the pointer while idle", isOn: $model.preferences.cursorAlways)
                Toggle("Show spoken answers as captions", isOn: $model.preferences.showSubtitles)
                Toggle("Suggest follow-up questions", isOn: $model.preferences.showSuggestions)
                Toggle("Refine points with on-device text recognition", isOn: $model.preferences.snapText)
                Toggle("Open by hovering at the top center", isOn: $model.preferences.hoverNotch)
                Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: { value in
                    do {
                        if value { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                        launchAtLogin = value
                        if SMAppService.mainApp.status == .requiresApproval {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                    } catch { model.errorMessage = "Put Cuefin in Applications and check Login Items in System Settings." }
                }))
            }.toggleStyle(.switch).controlSize(.small).padding(14).tile()
                .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
        }
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Shortcuts")
            VStack(spacing: 12) {
                HStack {
                    Text("Hold to talk")
                    Spacer()
                    Picker("Hold to talk", selection: $model.preferences.shortcut) {
                        ForEach(HoldShortcut.allCases, id: \.self) { entry in Text(entry.rawValue).tag(entry) }
                    }.labelsHidden().frame(width: 102)
                }
                HStack { Text("Open or close chat"); Spacer(); Keycap("⌥ ⇧ Space") }
                HStack { Text("Hold to dictate into a field"); Spacer(); Keycap("⌥ ⇧ D") }
                HStack { Text("Stop or clear"); Spacer(); Keycap("Esc") }
            }.font(.rounded(13)).padding(14).tile()
            Text("Choose another shortcut if Control and Option are used by VoiceOver.").footnoteStyle()
        }
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("How should Cuefin answer?")
            TextField("For example, give me one short step at a time.", text: $model.preferences.instructions, axis: .vertical)
                .lineLimit(2...5).padding(.vertical, 8).field()
            Text("These preferences accompany each model question. Leave out secrets.").footnoteStyle()
        }
        HStack {
            Button(model.paused ? "Resume" : "Pause Cuefin") { model.togglePause() }.buttonStyle(Quiet())
            Spacer()
            Button("Replay tour") { model.route = .welcome }.buttonStyle(.plain)
            Button("Quit") { NSApp.terminate(nil) }.buttonStyle(Quiet())
        }
    }
}

struct VoiceSettings: View {
    @ObservedObject var model: Companion
    @State private var draft: Preferences
    @State private var inputKey = ""
    @State private var outputKey = ""
    @State private var status: String?
    @State private var failed = false
    @State private var languages: [String] = []
    @State private var voices: [AVSpeechSynthesisVoice] = []

    init(model: Companion) {
        self.model = model
        _draft = State(initialValue: model.preferences)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Voice input")
            Picker("Transcription", selection: $draft.recognition) {
                ForEach(RecognitionMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.menu)
            switch draft.recognition {
            case .local:
                Text("Audio stays on the Mac. This requires a language with on-device recognition.").footnoteStyle()
            case .apple:
                Text("Apple may process audio on its servers when local recognition is unavailable.").footnoteStyle()
            case .assembly:
                Text("Streams audio and custom words to AssemblyAI as you speak. Language is automatic. Session billing applies.").footnoteStyle()
                Picker("Region", selection: $draft.liveSpeech.region) {
                    ForEach(LiveTranscription.Region.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                TextField("Streaming model ID", text: $draft.liveSpeech.model).field()
                CredentialField(key: $inputKey, account: draft.liveSpeech.credentialAccount, secrets: model.secrets, local: false)
            case .remote:
                AudioForm(config: $draft.transcription, key: $inputKey, secrets: model.secrets)
            }
            Picker("Language", selection: $draft.language) {
                ForEach(languages, id: \.self) { code in
                    Text(Locale.current.localizedString(forIdentifier: code) ?? code).tag(code)
                }
            }
            TextField("Custom words, separated by commas", text: $draft.vocabulary).field()
            Text("These words help recognize names and terms during questions and dictation.").footnoteStyle()
        }

        Divider()
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Voice output")
            Picker("Read aloud", selection: $draft.speak) {
                ForEach(NarrationPolicy.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("Speech", selection: $draft.narration) {
                ForEach(NarrationMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented)
            switch draft.narration {
            case .system:
                Picker("Voice", selection: $draft.voiceID) {
                    Text("Automatic by language").tag("")
                    ForEach(voices, id: \.identifier) { voice in
                        Text(voice.name + " · " + voice.language).tag(voice.identifier)
                    }
                }
            case .remote:
                AudioForm(config: $draft.synthesis, key: $outputKey, secrets: model.secrets)
            case .eleven:
                AudioForm(config: $draft.elevenLabs, key: $outputKey, secrets: model.secrets)
            }
            HStack {
                Text("Speed")
                Slider(value: $draft.speed, in: 0.65...1.5, step: 0.05)
                Text(String(format: "%.2f×", draft.speed)).monospacedDigit().frame(width: 52)
            }
        }
        if let status {
            Text(status).font(.rounded(12)).foregroundStyle(failed ? Color.orange : Color.green)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack {
            Button(model.phase == .speaking ? "Stop" : "Play saved voice") {
                if model.phase == .speaking { model.cancel() }
                else { model.readAloud("Hi, I’m Cuefin. Let’s find that together.") }
            }.buttonStyle(Quiet())
            Button("Save voice") { save() }.buttonStyle(Filled()).disabled(model.isBusy)
        }
        .onAppear {
            let codes = SFSpeechRecognizer.supportedLocales().map { $0.identifier.replacingOccurrences(of: "_", with: "-") }
            languages = Set(codes + [draft.language]).sorted {
                (Locale.current.localizedString(forIdentifier: $0) ?? $0) < (Locale.current.localizedString(forIdentifier: $1) ?? $1)
            }
            voices = AVSpeechSynthesisVoice.speechVoices().sorted { $0.language + $0.name < $1.language + $1.name }
        }
        .onChange(of: draft.narration) { _, _ in outputKey = "" }
        .onChange(of: draft.recognition) { _, _ in inputKey = "" }
        .onChange(of: draft) { _, _ in status = nil }
        .onDisappear { inputKey = ""; outputKey = "" }
    }

    private func save() {
        var result = model.preferences
        result.language = draft.language
        result.vocabulary = String(draft.vocabulary.prefix(800))
        result.recognition = draft.recognition
        result.narration = draft.narration
        result.voiceID = draft.voiceID
        result.speed = draft.speed
        result.speak = draft.speak
        do {
            var newKeys: [(String, String)] = []
            func checked(_ config: AudioConfiguration, _ key: String) throws -> AudioConfiguration {
                let valid = try config.validated()
                guard let account = valid.credentialAccount else { throw CuefinError.invalidEndpoint }
                let value = key.trimmed.isEmpty ? try model.secrets.credential(account) : key.trimmed
                _ = try Endpoint(valid.baseURL).authorizedKey(value)
                if !key.trimmed.isEmpty { newKeys.append((account, value)) }
                return valid
            }
            if draft.recognition == .assembly {
                var config = draft.liveSpeech
                config.model = config.model.trimmed
                let account = config.credentialAccount
                let value = inputKey.trimmed.isEmpty ? try model.secrets.credential(account) : inputKey.trimmed
                _ = try config.request(key: value, rate: 16_000)
                if !inputKey.trimmed.isEmpty { newKeys.append((account, value)) }
                result.liveSpeech = config
            }
            if draft.recognition == .remote { result.transcription = try checked(draft.transcription, inputKey) }
            if draft.narration == .remote { result.synthesis = try checked(draft.synthesis, outputKey) }
            if draft.narration == .eleven { result.elevenLabs = try checked(draft.elevenLabs, outputKey) }
            for (account, value) in newKeys { try model.secrets.write(value, to: account) }
            model.preferences = result
            inputKey = ""
            outputKey = ""
            failed = false
            status = "Voice settings saved."
        } catch { failed = true; status = safeMessage(error) }
    }
}

private struct AudioForm: View {
    @Binding var config: AudioConfiguration
    @Binding var key: String
    let secrets: any SecretStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(config.service == .transcription
                 ? "Audio and custom words go to this OpenAI-compatible transcription service."
                 : "Reply text goes to this speech service. Its API charges apply.")
                .footnoteStyle()
            TextField("Base URL", text: $config.baseURL).field()
            TextField("Model ID", text: $config.model).field()
            if config.service != .transcription { TextField("Voice ID", text: $config.voice).field() }
            CredentialField(key: $key, account: config.credentialAccount, secrets: secrets,
                            local: (try? Endpoint(config.baseURL).isLoopback) == true)
        }
    }
}

struct PrivacySettings: View {
    @ObservedObject var model: Companion
    var body: some View {
        SectionTitle("macOS permissions")
        PermissionsList(model: model)
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Screen sharing")
            Picker("When I ask", selection: $model.preferences.capture) {
                ForEach(CaptureMode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
            }.disabled(model.preferences.model.textOnly)
            Text("Exclude apps by bundle ID, separated by commas. Browser tabs and screen-sharing windows can still show sensitive content.")
                .footnoteStyle()
            TextField("com.example.private", text: $model.preferences.excludeApps, axis: .vertical)
                .lineLimit(2...6).padding(.vertical, 7).field()
            Menu("Add a running app") {
                ForEach(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil },
                        id: \.processIdentifier) { app in
                    if let id = app.bundleIdentifier {
                        Button(app.localizedName ?? id) {
                            let prior = model.preferences.excludeApps.trimmed
                            model.preferences.excludeApps = prior.isEmpty ? id : prior + ", " + id
                        }.disabled(model.preferences.excludedBundleIDs.contains(id.lowercased()))
                    }
                }
            }
        }
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Data on this Mac")
            Toggle("Keep encrypted chat history", isOn: Binding(
                get: { model.preferences.keepChats }, set: { model.setPersistence($0) }))
                .toggleStyle(.switch).controlSize(.small)
            Text("Off keeps chat in memory until you quit and removes saved chats. On saves up to 20 chats with a Keychain encryption key. Images and recordings aren’t saved. Your providers have their own retention policies.")
                .footnoteStyle()
            HStack {
                DestructiveButton(title: "Clear chats", action: model.clearHistory)
                Spacer()
                DestructiveButton(title: "Reset app & keys", action: model.forgetEverything)
            }
        }
    }
}

struct DestructiveButton: View {
    var title: String
    var action: () -> Void
    @State private var confirming = false
    var body: some View {
        Button(confirming ? "Confirm " + title.lowercased() : title) {
            if confirming { action(); confirming = false }
            else { confirming = true }
        }.buttonStyle(Quiet()).foregroundStyle(.red)
            .task(id: confirming) {
                if confirming {
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled { confirming = false }
                }
            }
    }
}
