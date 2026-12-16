import SwiftUI
import CuefinCore

struct CredentialField: View {
    @Binding var key: String
    let account: String?
    let secrets: any SecretStore
    let local: Bool
    @State private var confirm = false
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                SectionTitle(local ? "API key · optional on localhost" : "API key")
                Button(confirm ? "Confirm removal" : "Forget key") {
                    guard confirm, let account else { confirm = true; return }
                    do {
                        try secrets.delete(account)
                        key = ""
                        note = "Key removed from Keychain."
                    } catch { note = safeMessage(error) }
                    confirm = false
                }.buttonStyle(.plain).font(.rounded(11, .medium))
                    .foregroundStyle(confirm ? Color.red : Color.secondary)
                    .disabled(account == nil)
            }
            HStack(spacing: 8) {
                Image(systemName: "key").foregroundStyle(.secondary)
                SecureField(local ? "Leave blank for a keyless server" : "Paste key or reuse saved key", text: $key)
                    .accessibilityLabel("API key")
            }.field()
            if let note { Text(note).footnoteStyle() }
        }
        .onChange(of: account) { _, _ in
            key = ""
            note = nil
            confirm = false
        }
    }
}

struct ModelForm: View {
    @ObservedObject var model: Companion
    var setup: Bool
    @State private var config: ModelConfiguration
    @State private var key = ""
    @State private var testing = false
    @State private var testTask: Task<Void, Never>?
    @State private var feedback: String?
    @State private var success = false

    init(model: Companion, setup: Bool = false) {
        self.model = model
        self.setup = setup
        _config = State(initialValue: model.preferences.model)
    }

    private var local: Bool { (try? Endpoint(config.baseURL).isLoopback) == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                SectionTitle("Provider")
                Menu {
                    ForEach(Provider.allCases) { provider in
                        Button {
                            config = model.preferences.savedModels[provider.rawValue] ?? provider.defaults
                            key = ""
                        } label: {
                            if config.provider == provider { Label(provider.title, systemImage: "checkmark") }
                            else { Text(provider.title) }
                        }
                    }
                } label: {
                    HStack {
                        Text(config.provider.title).font(.rounded(14, .semibold))
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").foregroundStyle(.secondary)
                    }.padding(.horizontal, 12).frame(height: 37).tile(10)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).accessibilityLabel("Provider")

            }
            HStack(spacing: 7) {
                Image(systemName: local ? "desktopcomputer" : "globe").foregroundStyle(Color.ocean)
                Text(providerTip).font(.rounded(12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Model ID")
                TextField("Model ID from your server", text: $config.model).field()
            }
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Base URL")
                TextField("https://example.com/v1", text: $config.baseURL).field()
            }
            CredentialField(key: $key, account: config.credentialAccount, secrets: model.secrets, local: local)
            HStack {
                Toggle("Stream replies", isOn: $config.streaming)
                Spacer()
                Toggle("Text only", isOn: $config.textOnly)
                    .help("Prevent screenshots from going to this model.")
            }.toggleStyle(.switch).controlSize(.small)
            Text("Keys stay in Keychain. Requests go directly to this URL. Testing sends a short text prompt and may use credit.")
                .footnoteStyle()
            if let feedback {
                Label(feedback, systemImage: success ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(success ? Color.green : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button(testing ? "Stop test" : "Test connection") { testing ? stopTest() : test() }
                    .buttonStyle(Quiet())
                Button(setup ? "Save & continue" : "Save model") { save() }
                    .buttonStyle(Filled()).disabled(testing)
            }
        }
        .onChange(of: config) { _, _ in resetFeedback() }
        .onChange(of: key) { _, _ in resetFeedback() }
        .onDisappear { stopTest(); key = "" }
    }

    private var providerTip: String {
        switch config.provider {
        case .ollama: return "Start Ollama and pull a vision model. Use the server root, without /api."
        case .lmStudio: return "Start the local server and enter the loaded model identifier."
        case .compatible: return "Use an OpenAI-compatible API root, without /chat/completions."
        case .responses: return "Uses the Responses endpoint. Storage is disabled on the request."
        case .anthropic: return "Uses Anthropic Messages. Enter your Claude model ID."
        case .gemini: return "Uses Gemini’s native API. Omit the models/ prefix."
        case .openRouter: return "Enter the full author/model ID of a vision model on OpenRouter."
        case .openAI: return "Use a vision-capable model for screen questions."
        }
    }

    private func resolved() throws -> (ModelConfiguration, String) {
        let checked = try config.validated()
        let value = key.trimmed.isEmpty ? try model.secrets.credential(checked.credentialAccount) : key.trimmed
        _ = try Endpoint(checked.baseURL).authorizedKey(value)
        return (checked, value)
    }

    private func resetFeedback() {
        stopTest()
        feedback = nil
        success = false
    }

    private func stopTest() {
        testTask?.cancel()
        testTask = nil
        testing = false
    }

    private func test() {
        resetFeedback()
        testing = true
        testTask = Task {
            do {
                let (configuration, value) = try resolved()
                let client = model.makeClient(configuration, value)
                _ = try await client.answer(ModelInput(question: "Reply with the single word Ready.")) { _ in }
                guard !Task.isCancelled else { return }
                success = true
                feedback = "Connected. The model answered a text request."
            } catch {
                guard !Task.isCancelled else { return }
                feedback = safeMessage(error)
            }
            testing = false
        }
    }

    private func save() {
        resetFeedback()
        do {
            let (checked, value) = try resolved()
            if !key.trimmed.isEmpty, let account = checked.credentialAccount {
                try model.secrets.write(value, to: account)
            }
            key = ""
            model.setModel(checked)
            if setup { model.preferences.setupNeedsPermissions = true }
            model.errorMessage = nil
            model.route = setup ? .access : .chat
            if !setup { model.notice = "Using " + checked.model }
        } catch { feedback = safeMessage(error) }
    }
}
