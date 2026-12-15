import Foundation

public enum Provider: String, CaseIterable, Codable, Identifiable, Sendable {
    case openAI, anthropic, gemini, openRouter, ollama, lmStudio, compatible, responses

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .openAI: return "OpenAI"
        case .anthropic: return "Anthropic"
        case .gemini: return "Google Gemini"
        case .openRouter: return "OpenRouter"
        case .ollama: return "Ollama"
        case .lmStudio: return "LM Studio"
        case .compatible: return "OpenAI compatible"
        case .responses: return "OpenAI Responses"
        }
    }

    public var defaults: ModelConfiguration {
        let pair: (String, String)
        switch self {
        case .openAI, .responses: pair = ("https://api.openai.com/v1", "gpt-4.1-mini")
        case .anthropic: pair = ("https://api.anthropic.com/v1", "claude-sonnet-4-6")
        case .gemini: pair = ("https://generativelanguage.googleapis.com/v1beta", "gemini-2.5-flash")
        case .openRouter: pair = ("https://openrouter.ai/api/v1", "openai/gpt-4.1-mini")
        case .ollama: pair = ("http://127.0.0.1:11434", "gemma3:4b")
        case .lmStudio: pair = ("http://127.0.0.1:1234/v1", "")
        case .compatible: pair = ("", "")
        }
        return ModelConfiguration(provider: self, baseURL: pair.0, model: pair.1)
    }

    public var dialect: Dialect {
        switch self {
        case .anthropic: return .messages
        case .gemini: return .generate
        case .ollama: return .ollama
        case .responses: return .responses
        default: return .chat
        }
    }
}

public enum Dialect: String, Sendable {
    case chat, responses, messages, generate, ollama
}

/// Never contains credentials. The Keychain account is derived from the destination, not the model.
public struct ModelConfiguration: Codable, Equatable, Sendable {
    public var provider: Provider
    public var baseURL: String
    public var model: String
    public var streaming: Bool
    public var textOnly: Bool

    public init(provider: Provider, baseURL: String, model: String,
                streaming: Bool = true, textOnly: Bool = false) {
        self.provider = provider
        self.baseURL = baseURL
        self.model = model
        self.streaming = streaming
        self.textOnly = textOnly
    }

    public var credentialAccount: String? {
        (try? Endpoint(baseURL))?.account(for: "model." + provider.rawValue)
    }

    public func validated() throws -> Self {
        var result = self
        result.model = model.trimmed
        result.baseURL = try Endpoint(baseURL).url.absoluteString
        guard !result.model.isEmpty, result.model.utf8.count <= 256,
              !result.model.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw CuefinError.invalidModel }
        if provider == .gemini {
            guard result.model.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]*$"#,
                                     options: .regularExpression) != nil else { throw CuefinError.invalidModel }
        }
        return result
    }
}

/// Network policy shared by model, transcription, and speech requests.
public struct Endpoint: Equatable, Sendable {
    public let url: URL
    public let isLoopback: Bool

    public init(_ value: String) throws {
        let source = value.trimmed
        guard source.utf8.count <= 1024, !source.contains("\\"),
              !source.contains("%"), !source.contains("@"),
              !source.unicodeScalars.contains(where: CharacterSet.whitespacesAndNewlines.contains),
              var parts = URLComponents(string: source),
              let host = parts.host?.lowercased(), !host.isEmpty,
              let scheme = parts.scheme?.lowercased(), parts.user == nil, parts.password == nil,
              parts.fragment == nil, parts.query == nil,
              parts.port.map({ (1...65535).contains($0) }) ?? true,
              !parts.path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
        else { throw CuefinError.invalidEndpoint }
        isLoopback = ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host)
        guard scheme == "https" || (scheme == "http" && isLoopback) else { throw CuefinError.invalidEndpoint }
        parts.scheme = scheme
        parts.host = host
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        guard let canonical = parts.url, canonical.host != nil else { throw CuefinError.invalidEndpoint }
        url = canonical
    }

    public func account(for service: String) -> String {
        service + "|" + url.absoluteString
    }

    public func authorizedKey(_ value: String) throws -> String? {
        let key = value.trimmed
        guard !key.isEmpty else {
            if isLoopback { return nil }
            throw CuefinError.missingKey
        }
        guard key.utf8.count < 8192, key.utf8.allSatisfy({ $0 > 32 && $0 < 127 }) else {
            throw CuefinError.invalidKey
        }
        return key
    }
}

extension String {
    public var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
