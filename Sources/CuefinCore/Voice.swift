import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum AudioService: String, Codable, Sendable {
    case transcription, speech, elevenLabs

    public var defaults: AudioConfiguration {
        switch self {
        case .transcription: return AudioConfiguration(service: self, baseURL: "https://api.openai.com/v1", model: "whisper-1")
        case .speech: return AudioConfiguration(service: self, baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini-tts", voice: "coral")
        case .elevenLabs: return AudioConfiguration(service: self, baseURL: "https://api.elevenlabs.io/v1", model: "eleven_flash_v2_5", voice: "")
        }
    }
}

public struct AudioConfiguration: Codable, Equatable, Sendable {
    public let service: AudioService
    public var baseURL: String
    public var model: String
    public var voice: String = ""

    public var credentialAccount: String? {
        (try? Endpoint(baseURL))?.account(for: "audio." + service.rawValue)
    }

    public func validated() throws -> Self {
        var result = self
        result.model = model.trimmed
        result.voice = voice.trimmed
        result.baseURL = try Endpoint(baseURL).url.absoluteString
        guard !result.model.isEmpty, result.model.count <= 200,
              result.model.rangeOfCharacter(from: .controlCharacters) == nil else { throw CuefinError.invalidModel }
        if service != .transcription {
            guard result.voice.range(of: #"^[a-zA-Z0-9_-]{1,128}$"#, options: .regularExpression) != nil
            else { throw CuefinError.invalidVoice }
        }
        return result
    }
}

public struct VoiceClient: Sendable {
    private let config: AudioConfiguration
    private let key: String
    private let transport: any HTTPTransport

    public init(configuration: AudioConfiguration, key: String, transport: any HTTPTransport = PrivateHTTP()) {
        self.config = configuration
        self.key = key
        self.transport = transport
    }

    private func request(_ path: String) throws -> URLRequest {
        let endpoint = try Endpoint(config.baseURL)
        let key = try endpoint.authorizedKey(key)
        var request = URLRequest(url: endpoint.url.appendingPathComponent(path), timeoutInterval: 60)
        request.httpMethod = "POST"
        if let key {
            if config.service == .elevenLabs {
                request.setValue(key, forHTTPHeaderField: "xi-api-key")
            } else {
                request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            }
        }
        return request
    }

    func transcriptionRequest(wav: Data, language: String?, hints: String) throws -> URLRequest {
        let config = try config.validated()
        guard config.service == .transcription, wav.count > 44, wav.count < 24_000_000 else {
            throw CuefinError.invalidAudio
        }
        var request = try request("audio/transcriptions")
        let boundary = "Cuefin-" + UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8)
        }
        field("model", config.model)
        if let language, language.range(of: "^[a-z]{2}$", options: .regularExpression) != nil {
            field("language", language)
        }
        if !hints.trimmed.isEmpty { field("prompt", String(hints.prefix(800))) }
        body.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"question.wav\"\r\nContent-Type: audio/wav\r\n\r\n".utf8)
        body.append(wav)
        body.append(contentsOf: "\r\n--\(boundary)--\r\n".utf8)
        request.httpBody = body
        return request
    }

    public func transcribe(wav: Data, language: String?, hints: String = "") async throws -> String {
        let request = try transcriptionRequest(wav: wav, language: language, hints: hints)
        let data = try await transport.data(for: request, limit: 100_000)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = json["text"] as? String else { throw CuefinError.invalidResponse }
        guard !text.trimmed.isEmpty else { throw CuefinError.emptySpeech }
        return text.trimmed
    }

    func speechRequest(_ text: String) throws -> URLRequest {
        let config = try config.validated()
        guard config.service != .transcription, !text.trimmed.isEmpty else { throw CuefinError.invalidAudio }
        var request: URLRequest
        let body: [String: String]
        let message = String(text.prefix(4096))
        if config.service == .elevenLabs {
            request = try self.request("text-to-speech/" + config.voice)
            body = ["text": message, "model_id": config.model]
        } else {
            request = try self.request("audio/speech")
            body = ["input": message, "voice": config.voice, "model": config.model, "response_format": "mp3"]
        }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("audio/mpeg", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    public func synthesize(_ text: String) async throws -> Data {
        let data = try await transport.data(for: speechRequest(text), limit: 16_000_000)
        guard !data.isEmpty else { throw CuefinError.invalidAudio }
        return data
    }
}

public enum WaveFile {
    /// Mono signed 16-bit little-endian PCM, kept in memory. Preserve the hardware sample rate.
    public static func encode(samples: [Int16], rate: Int) throws -> Data {
        guard (8000...192000).contains(rate), !samples.isEmpty, samples.count < 12_000_000 else {
            throw CuefinError.invalidAudio
        }
        let size = samples.count * 2
        var data = Data(capacity: 44 + size)
        func write<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        write(UInt32(size + 36))
        data.append(contentsOf: "WAVEfmt ".utf8)
        write(UInt32(16))
        write(UInt16(1))
        write(UInt16(1))
        write(UInt32(rate))
        write(UInt32(rate * 2))
        write(UInt16(2))
        write(UInt16(16))
        data.append(contentsOf: "data".utf8)
        write(UInt32(size))
        #if _endian(little)
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        #else
        samples.forEach { write($0) }
        #endif
        return data
    }
}

/// Find sentence boundaries while the model is still streaming. Speech is strictly append-only.
public struct SentenceQueue: Sendable {
    private var consumed = ""
    public init() {}

    public mutating func take(from text: String, finished: Bool = false) -> String? {
        guard text.hasPrefix(consumed) else { return nil }
        let tail = text.dropFirst(consumed.count)
        var end = tail.startIndex
        if finished {
            end = tail.endIndex
        } else {
            for index in tail.indices {
                let next = tail.index(after: index)
                if tail[index] == "\n" || "。！？".contains(tail[index]) ||
                    (".!?".contains(tail[index]) && next < tail.endIndex && tail[next].isWhitespace) {
                    end = next
                }
            }
        }
        guard end > tail.startIndex else { return nil }
        let section = String(tail[..<end])
        consumed += section
        let cleaned = section.replacingOccurrences(of: #"[*\x60#]"#, with: "", options: .regularExpression).trimmed
        return cleaned.isEmpty ? nil : cleaned
    }
}
