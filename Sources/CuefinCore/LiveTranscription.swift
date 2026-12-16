import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A separate account per service and region. The key travels only in the TLS handshake header.
public struct LiveTranscription: Codable, Equatable, Sendable {
    public enum Region: String, CaseIterable, Codable, Sendable {
        case global = "Global", us = "United States", eu = "Europe"
        var host: String {
            switch self {
            case .global: return "streaming.assemblyai.com"
            case .us: return "streaming.us.assemblyai.com"
            case .eu: return "streaming.eu.assemblyai.com"
            }
        }
    }

    public var region: Region = .global
    public var model = "assemblyai-stt-3-7-realtime-agent"
    public init() {}
    public var credentialAccount: String { "audio.assemblyai|https://" + region.host + "/v3/ws" }

    public func request(key: String, rate: Int) throws -> URLRequest {
        guard (8000...96000).contains(rate) else { throw CuefinError.invalidAudio }
        guard model.range(of: #"^[a-zA-Z0-9._-]{1,128}$"#, options: .regularExpression) != nil,
              model.rangeOfCharacter(from: .controlCharacters) == nil else { throw CuefinError.invalidModel }
        let endpoint = try Endpoint("https://" + region.host)
        guard let credential = try endpoint.authorizedKey(key) else { throw CuefinError.missingKey }
        var parts = URLComponents()
        parts.scheme = "wss"
        parts.host = region.host
        parts.path = "/v3/ws"
        parts.queryItems = [
            URLQueryItem(name: "speech_model", value: model),
            URLQueryItem(name: "sample_rate", value: String(rate)),
            URLQueryItem(name: "encoding", value: "pcm_s16le"),
            URLQueryItem(name: "inactivity_timeout", value: "15")
        ]
        guard let url = parts.url else { throw CuefinError.invalidEndpoint }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue(credential, forHTTPHeaderField: "Authorization")
        return request
    }

    /// Send custom terms after connection so they are never in the URL.
    public static func configure(vocabulary: String) throws -> String? {
        let words = vocabulary.prefix(800).split(separator: ",").map { String($0).trimmed }
            .filter { !$0.isEmpty }.prefix(100)
        if words.isEmpty { return nil }
        let data = try JSONSerialization.data(withJSONObject: ["type": "UpdateConfiguration", "keyterms_prompt": Array(words)])
        return String(decoding: data, as: UTF8.self)
    }

    public static let terminate = #"{"type":"Terminate"}"#
}

/// A Turn replaces earlier partial results for its index. Wait for Termination to avoid losing the
/// formatted final turn. Never include provider-supplied error strings in the app's diagnostics.
public struct TranscriptionEvents: Sendable {
    public enum Event: Equatable, Sendable { case began, transcript(String), ended(String), ignored }
    private var currentIndex: Int?
    private var complete = ""
    private var current = ""
    private var started = false
    private var ended = false
    public init() {}

    private var transcript: String {
        if complete.isEmpty { return current }
        if current.isEmpty { return complete }
        return complete + " " + current
    }

    public mutating func receive(_ bytes: Data) throws -> Event {
        guard !ended, bytes.count <= 256_000,
              let data = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let type = data["type"] as? String else { throw CuefinError.invalidResponse }
        if type == "Error" { throw CuefinError.providerFailure }
        if type == "Begin" && !started {
            started = true
            return .began
        }
        guard started, type != "Begin" else { throw CuefinError.invalidResponse }
        switch type {
        case "Turn":
            guard let number = data["turn_order"] as? Int, number >= 0,
                  let text = data["transcript"] as? String else { throw CuefinError.invalidResponse }
            if let prior = currentIndex {
                if prior > number { return .ignored }
                if number > prior { complete = transcript }
            }
            currentIndex = number
            current = text.trimmed
            let result = transcript
            guard result.count <= 12_000 else { throw CuefinError.responseTooLarge }
            return .transcript(result)
        case "Termination":
            ended = true
            guard !transcript.isEmpty else { throw CuefinError.emptySpeech }
            return .ended(transcript)
        default:
            return .ignored
        }
    }
}

/// Collect mono PCM into 80 ms packets. A final short packet is padded with silence.
/// The caller passes the hardware rate in the WebSocket handshake.
public struct AudioPackets: Sendable {
    private let size: Int
    private var pending = [Int16]()
    public init(rate: Int) throws {
        guard (8000...96000).contains(rate) else { throw CuefinError.invalidAudio }
        self.size = rate * 80 / 1000
        pending.reserveCapacity(size)
    }

    public mutating func add(_ sample: Int16) -> Data? {
        pending.append(sample.littleEndian)
        return pending.count == size ? flush() : nil
    }

    public mutating func flush() -> Data? {
        if pending.isEmpty { return nil }
        pending.append(contentsOf: repeatElement(0, count: size - pending.count))
        let packet = pending.withUnsafeBytes { Data($0) }
        pending.removeAll(keepingCapacity: true)
        return packet
    }
}
