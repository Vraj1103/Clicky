import Foundation

public protocol ModelClient: Sendable {
    func answer(_ input: ModelInput, update: @escaping @Sendable (String) async -> Void) async throws -> Reply
}

public struct DirectModel: ModelClient {
    private let configuration: ModelConfiguration
    private let key: String
    private let http: any HTTPTransport

    public init(configuration: ModelConfiguration, key: String, http: any HTTPTransport = PrivateHTTP()) {
        self.configuration = configuration
        self.key = key
        self.http = http
    }

    public func answer(_ input: ModelInput, update: @escaping @Sendable (String) async -> Void = { _ in }) async throws -> Reply {
        try Task.checkCancellation()
        let request = try ProviderRequest.make(configuration: configuration, key: key, input: input)
        var decoder = ResponseDecoder(configuration.provider.dialect, streaming: configuration.streaming)
        var raw = ""
        var last = ""
        var nextRefresh = ContinuousClock.now
        for try await chunk in http.chunks(for: request, limit: 4_000_000) {
            try Task.checkCancellation()
            let delta = try decoder.feed(chunk)
            raw += delta
            guard raw.utf8.count <= 100_000 else { throw CuefinError.responseTooLarge }
            if !delta.isEmpty, ContinuousClock.now >= nextRefresh {
                let text = Guidance.visibleText(raw)
                if text != last {
                    await update(text)
                    last = text
                    nextRefresh = .now.advanced(by: .milliseconds(32))
                }
            }
            if decoder.done { break }
        }
        try Task.checkCancellation()
        raw += try decoder.finish()
        guard raw.utf8.count <= 100_000 else { throw CuefinError.responseTooLarge }
        let reply = try Guidance.parse(raw, screens: Set(input.images.map(\.index)), mode: input.mode)
        if reply.text != last { await update(reply.text) }
        try Task.checkCancellation()
        return reply
    }
}
