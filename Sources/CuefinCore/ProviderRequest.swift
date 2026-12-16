import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum ProviderRequest {
    public static func make(configuration: ModelConfiguration, key: String, input: ModelInput) throws -> URLRequest {
        let config = try configuration.validated()
        try input.validate(for: config)
        let endpoint = try Endpoint(config.baseURL)
        let key = try endpoint.authorizedKey(key)
        let dialect = config.provider.dialect
        let stream = config.streaming
        let model = config.model
        var url = endpoint.url
        let body: [String: Any]

        switch dialect {
        case .chat:
            url.appendPathComponent("chat/completions")
            var messages: [[String: Any]] = [["role": "system", "content": input.systemPrompt]]
            messages += history(input)
            let parts: [[String: Any]] = multimodal(input, text: { ["type": "text", "text": $0] }) {
                ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + $0]]
            }
            messages.append(["role": "user", "content": input.images.isEmpty ? input.question as Any : parts as Any])
            var payload: [String: Any] = ["messages": messages, "stream": stream, "model": model]
            // Some local Chat Completions servers reject vendor-specific optional arguments.
            if config.provider == .openAI { payload["max_completion_tokens"] = 4096 }
            body = payload
        case .responses:
            url.appendPathComponent("responses")
            let parts: [[String: Any]] = multimodal(input, text: { ["type": "input_text", "text": $0] }) {
                ["type": "input_image", "image_url": "data:image/jpeg;base64," + $0]
            }
            body = ["model": model, "store": false, "stream": stream, "max_output_tokens": 4096,
                    "instructions": input.systemPrompt, "input": history(input) + [["role": "user", "content": parts]]]
        case .messages:
            url.appendPathComponent("messages")
            let parts: [[String: Any]] = multimodal(input, text: { ["type": "text", "text": $0] }) {
                ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": $0]]
            }
            body = ["model": model, "max_tokens": 4096, "stream": stream, "system": input.systemPrompt,
                    "messages": history(input) + [["role": "user", "content": parts]]]
        case .generate:
            url.appendPathComponent("models/\(model):" + (stream ? "streamGenerateContent" : "generateContent"))
            if stream { url.append(queryItems: [URLQueryItem(name: "alt", value: "sse")]) }
            var contents: [[String: Any]] = []
            for exchange in input.history {
                contents.append(["role": "user", "parts": [["text": exchange.question]]])
                contents.append(["role": "model", "parts": [["text": exchange.answer]]])
            }
            let parts = multimodal(input, text: { ["text": $0] }) {
                ["inlineData": ["mimeType": "image/jpeg", "data": $0]]
            }
            contents.append(["role": "user", "parts": parts])
            body = ["systemInstruction": ["parts": [["text": input.systemPrompt]]],
                    "contents": contents, "generationConfig": ["maxOutputTokens": 8192]]
        case .ollama:
            url.appendPathComponent("api/chat")
            var messages: [[String: Any]] = [["role": "system", "content": input.systemPrompt]] + history(input)
            let descriptions = input.images.map(\.description)
            var user: [String: Any] = ["role": "user", "content": (descriptions + [input.question]).joined(separator: "\n")]
            if !input.images.isEmpty { user["images"] = input.images.map { $0.jpeg.base64EncodedString() } }
            messages.append(user)
            body = ["model": model, "messages": messages, "stream": stream, "options": ["num_predict": 4096]]
        }
        // Cold-starting a local vision model or encoding a large image on CPU can take minutes.
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: endpoint.isLoopback ? 300 : 90)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(stream ? (dialect == .ollama ? "application/x-ndjson" : "text/event-stream") : "application/json",
                         forHTTPHeaderField: "Accept")
        if dialect == .messages { request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version") }
        if let key {
            switch dialect {
            case .messages: request.setValue(key, forHTTPHeaderField: "x-api-key")
            case .generate: request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            default: request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            }
        }
        return request
    }

    private static func history(_ input: ModelInput) -> [[String: Any]] {
        input.history.flatMap {
            [["role": "user", "content": $0.question], ["role": "assistant", "content": $0.answer]]
        }
    }

    private static func multimodal(_ input: ModelInput, text: (String) -> [String: Any],
                                   image: (String) -> [String: Any]) -> [[String: Any]] {
        var parts: [[String: Any]] = []
        for screen in input.images {
            parts.append(text(screen.description))
            parts.append(image(screen.jpeg.base64EncodedString()))
        }
        parts.append(text(input.question))
        return parts
    }
}
