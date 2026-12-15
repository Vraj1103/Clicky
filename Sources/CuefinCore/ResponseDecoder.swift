import Foundation

/// Incremental SSE, Ollama NDJSON and ordinary JSON reader. Never decode a partial UTF-8 scalar.
struct ResponseDecoder {
    private enum Framing { case detect, sse, lines, json }
    private var framing: Framing
    private let dialect: Dialect
    private var buffer = Data()
    private var event: [String] = []
    private var bytesReceived = 0
    private var sawFinish = false
    private var sawText = false
    private(set) var done = false

    init(_ dialect: Dialect, streaming: Bool) {
        self.dialect = dialect
        framing = streaming ? .detect : .json
    }

    mutating func feed(_ data: Data) throws -> String {
        guard !done else { return "" }
        bytesReceived += data.count
        guard bytesReceived <= 4_000_000 else { throw CuefinError.responseTooLarge }
        buffer.append(data)
        if framing == .detect, let first = buffer.first(where: { ![9,10,13,32].contains($0) }) {
            if first == 123 || first == 91 {
                framing = dialect == .ollama ? .lines : .json
            } else {
                framing = .sse
            }
        }
        if framing == .json { return "" }
        var output = ""
        while !done, let end = buffer.firstIndex(of: 10) {
            let line = buffer[..<end]
            buffer.removeSubrange(...end)
            output += try consumeLine(line)
        }
        return output
    }

    mutating func finish() throws -> String {
        if done { return "" }
        var output = ""
        switch framing {
        case .json:
            if !buffer.isEmpty { output = try decode(buffer) }
        case .lines, .sse:
            if !buffer.isEmpty { output += try consumeLine(buffer) }
            if !done { output += try flushEvent() }
            // A disconnected stream must never be interpreted as a completed action proposal.
            if sawText && !done && !sawFinish { throw CuefinError.truncated }
        case .detect: break
        }
        done = true
        return output
    }

    private mutating func consumeLine(_ bytes: Data) throws -> String {
        guard var line = String(data: bytes, encoding: .utf8) else { throw CuefinError.invalidResponse }
        if line.last == "\r" { line.removeLast() }
        if framing == .lines {
            return line.trimmed.isEmpty ? "" : try decode(Data(line.utf8))
        }
        if line.isEmpty { return try flushEvent() }
        if line.hasPrefix("data:") { event.append(String(line.dropFirst(5)).trimmed) }
        return ""
    }

    private mutating func flushEvent() throws -> String {
        guard !event.isEmpty else { return "" }
        let payload = event.joined(separator: "\n")
        event.removeAll(keepingCapacity: true)
        if payload == "[DONE]" { done = true; return "" }
        if payload.isEmpty { return "" }
        return try decode(Data(payload.utf8))
    }

    private typealias Object = [String: Any]

    private mutating func decode(_ data: Data) throws -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? Object else {
            throw CuefinError.invalidResponse
        }
        if json["error"] is Object || json["error"] is String || json["type"] as? String == "error" {
            throw CuefinError.providerFailure
        }

        let text: String
        switch dialect {
        case .chat:
            guard let choices = json["choices"] as? [Object] else {
                if json["usage"] != nil { return "" }
                throw CuefinError.invalidResponse
            }
            guard let first = choices.first else { return "" }
            try handleStop(first["finish_reason"] as? String)
            let message = (first["delta"] ?? first["message"]) as? Object
            if message?["refusal"] is String { throw CuefinError.filtered }
            if let parts = message?["content"] as? [Object] {
                text = parts.compactMap { $0["text"] as? String }.joined()
            } else {
                text = message?["content"] as? String ?? ""
            }
        case .responses:
            switch json["type"] as? String {
            case "response.output_text.delta": text = json["delta"] as? String ?? ""
            case "response.completed": done = true; return ""
            case "response.failed": throw CuefinError.providerFailure
            case "response.incomplete": throw CuefinError.truncated
            case "response.refusal.delta": throw CuefinError.filtered
            default:
                if json["status"] as? String == "incomplete" { throw CuefinError.truncated }
                guard let output = json["output"] as? [Object] else {
                    if json["type"] != nil { return "" }
                    throw CuefinError.invalidResponse
                }
                let content = output.flatMap { $0["content"] as? [Object] ?? [] }
                if content.contains(where: { $0["type"] as? String == "refusal" }) { throw CuefinError.filtered }
                text = content.filter { $0["type"] as? String == "output_text" }.compactMap { $0["text"] as? String }.joined()
            }
        case .messages:
            if json["type"] as? String == "message_stop" { done = true; return "" }
            if let delta = json["delta"] as? Object {
                try handleStop(delta["stop_reason"] as? String)
                text = delta["type"] as? String == "text_delta" ? delta["text"] as? String ?? "" : ""
            } else if let parts = json["content"] as? [Object] {
                try handleStop(json["stop_reason"] as? String)
                text = parts.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
            } else if json["type"] != nil { return "" }
            else { throw CuefinError.invalidResponse }
        case .generate:
            if let feedback = json["promptFeedback"] as? Object, feedback["blockReason"] != nil {
                throw CuefinError.filtered
            }
            guard let candidate = (json["candidates"] as? [Object])?.first else {
                if json["usageMetadata"] != nil { return "" }
                throw CuefinError.invalidResponse
            }
            try handleStop(candidate["finishReason"] as? String)
            let content = candidate["content"] as? Object
            let parts = content?["parts"] as? [Object] ?? []
            text = parts.filter { ($0["thought"] as? Bool) != true }.compactMap { $0["text"] as? String }.joined()
        case .ollama:
            try handleStop(json["done_reason"] as? String)
            done = json["done"] as? Bool == true
            guard let message = json["message"] as? Object else {
                if done { return "" }
                throw CuefinError.invalidResponse
            }
            text = message["content"] as? String ?? ""
        }
        if !text.isEmpty { sawText = true }
        return text
    }

    private mutating func handleStop(_ reason: String?) throws {
        guard let reason, !reason.isEmpty else { return }
        switch reason.lowercased() {
        case "length", "max_tokens", "model_context_window_exceeded": throw CuefinError.truncated
        case "content_filter", "safety", "recitation", "blocklist", "prohibited_content", "refusal", "spii":
            throw CuefinError.filtered
        case "error", "malformed_function_call": throw CuefinError.providerFailure
        default: sawFinish = true
        }
    }
}
