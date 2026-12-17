import CuefinCore
import Foundation

/// Tests a provider without loading Keychain, audio, or screen capture. Secrets are never read
/// from command line arguments. Images are sent only with an explicit image argument.
@main
struct Probe {
    private struct GuideResult: Encodable {
        var answer: String
        var marks: [Mark]
        var explanation: Explanation?
    }

    static func main() async {
        let env = ProcessInfo.processInfo.environment
        guard let name = CommandLine.arguments.dropFirst().first, let provider = Provider(rawValue: name) else {
            let choices = Provider.allCases.map(\.rawValue).joined(separator: " | ")
            print("Usage: swift run cuefin-probe [\(choices)] [--image test.jpg | --guide travel.jpg | --ask frame.jpg | --explain [frame.jpg]]")
            print("With --ask or --explain, provide one line of question text on standard input.")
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
            let explain = flags.first == "--explain"
            let ask = flags.first == "--ask" || explain
            let guide = flags.first == "--guide" || ask
            if !flags.isEmpty {
                var images: [ScreenImage] = []
                if !explain || flags.count != 1 {
                    guard flags.count == 2, guide || flags[0] == "--image",
                          let jpeg = try? Data(contentsOf: URL(fileURLWithPath: flags[1]), options: .mappedIfSafe),
                          jpeg.starts(with: [0xff, 0xd8, 0xff]) else { throw CuefinError.invalidImage }
                    images = [ScreenImage(index: 1, jpeg: jpeg)]
                }
                let question: String
                if ask {
                    guard let line = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !line.isEmpty, line.count <= 12000 else { throw CuefinError.invalidInput }
                    question = line
                } else if guide {
                    question = "Where do I click to share this document? Point to the center of the Share control with a labeled point in the cue."
                } else {
                    question = "Describe the main subject of this image in one short sentence."
                }
                input = ModelInput(question: question, images: images, mode: explain ? .explain : .guide)
            }
            let reply = try await model.answer(input)
            if guide {
                let result = GuideResult(answer: reply.text, marks: reply.marks, explanation: reply.explanation)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                print(String(decoding: try encoder.encode(result), as: UTF8.self))
            } else { print(reply.text) }
        } catch {
            let message = (error as? CuefinError)?.localizedDescription ?? "Connection test failed."
            FileHandle.standardError.write(Data((message + "\n").utf8))
            exit(1)
        }
    }
}
