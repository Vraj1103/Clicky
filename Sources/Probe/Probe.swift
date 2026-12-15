import CuefinCore
import Foundation

/// Tests a provider without loading Keychain, audio, or screen capture. Secrets are never read
/// from command line arguments. It deliberately sends the same fixed question on every run.
@main
struct Probe {
    static func main() async {
        let env = ProcessInfo.processInfo.environment
        guard let name = CommandLine.arguments.dropFirst().first, let provider = Provider(rawValue: name) else {
            let choices = Provider.allCases.map(\.rawValue).joined(separator: " | ")
            print("Usage: swift run cuefin-probe [\(choices)]")
            print("Environment: CUEFIN_KEY, CUEFIN_BASE_URL, CUEFIN_MODEL, CUEFIN_STREAM=0")
            exit(64)
        }

        var config = provider.defaults
        config.baseURL = env["CUEFIN_BASE_URL"] ?? config.baseURL
        config.model = env["CUEFIN_MODEL"] ?? config.model
        config.streaming = env["CUEFIN_STREAM"] != "0"
        let model = DirectModel(configuration: config, key: env["CUEFIN_KEY"] ?? "")
        do {
            let reply = try await model.answer(ModelInput(question: "Reply with the single word Ready."))
            print(reply.text)
        } catch {
            let message = (error as? CuefinError)?.localizedDescription ?? "Connection test failed."
            FileHandle.standardError.write(Data((message + "\n").utf8))
            exit(1)
        }
    }
}
