import CuefinCore
import Foundation

/// Tests a provider without loading Keychain, audio, or screen capture. Secrets are never read
/// from command line arguments. An image is sent only with an explicit --image argument.
@main
struct Probe {
    static func main() async {
        let env = ProcessInfo.processInfo.environment
        guard let name = CommandLine.arguments.dropFirst().first, let provider = Provider(rawValue: name) else {
            let choices = Provider.allCases.map(\.rawValue).joined(separator: " | ")
            print("Usage: swift run cuefin-probe [\(choices)] [--image test.jpg]")
            print("Environment: CUEFIN_KEY, CUEFIN_BASE_URL, CUEFIN_MODEL, CUEFIN_STREAM=0")
            exit(64)
        }

        var config = provider.defaults
        config.baseURL = env["CUEFIN_BASE_URL"] ?? config.baseURL
        config.model = env["CUEFIN_MODEL"] ?? config.model
        config.streaming = env["CUEFIN_STREAM"] != "0"
        let model = DirectModel(configuration: config, key: env["CUEFIN_KEY"] ?? "")
        do {
            var input = ModelInput(question: "Reply with the single word Ready.")
            let flags = Array(CommandLine.arguments.dropFirst(2))
            if !flags.isEmpty {
                guard flags.count == 2, flags[0] == "--image",
                      let jpeg = try? Data(contentsOf: URL(fileURLWithPath: flags[1]), options: .mappedIfSafe),
                      jpeg.starts(with: [0xff, 0xd8, 0xff]) else { throw CuefinError.invalidImage }
                input = ModelInput(question: "Describe the main subject of this image in one short sentence.",
                                   images: [ScreenImage(index: 1, jpeg: jpeg)])
            }
            let reply = try await model.answer(input)
            print(reply.text)
        } catch {
            let message = (error as? CuefinError)?.localizedDescription ?? "Connection test failed."
            FileHandle.standardError.write(Data((message + "\n").utf8))
            exit(1)
        }
    }
}
