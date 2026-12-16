import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@MainActor
protocol SpeechSocket: AnyObject {
    func start()
    func receive() async throws -> Data
    func send(_ frame: URLSessionWebSocketTask.Message) async throws
    func close()
}

private final class NoSocketRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
final class AssemblySocket: SpeechSocket {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 90
        return URLSession(configuration: config, delegate: NoSocketRedirect(), delegateQueue: nil)
    }()
    private let socket: URLSessionWebSocketTask

    init(request: URLRequest) {
        socket = Self.session.webSocketTask(with: request)
        socket.maximumMessageSize = 256_000
    }

    func start() { socket.resume() }

    func receive() async throws -> Data {
        switch try await socket.receive() {
        case .data(let bytes): return bytes
        case .string(let text): return Data(text.utf8)
        @unknown default: throw CuefinError.invalidResponse
        }
    }

    func send(_ frame: URLSessionWebSocketTask.Message) async throws { try await socket.send(frame) }
    func close() { socket.cancel(with: .normalClosure, reason: nil) }
}

/// One socket per utterance, with a bounded queue from the real-time audio callback. The receiver
/// outlives the microphone tap to collect the server's final transcript after Terminate.
@MainActor
public final class LiveSpeech {
    typealias Packets = AsyncThrowingStream<Data, Error>
    private let socket: any SpeechSocket
    private let packets: Packets
    private let sink: Packets.Continuation
    private let configuration: String?
    private var sender: Task<Void, Never>?
    private var receiver: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var result: Result<String, Error>?
    private var stopping = false
    private var began = false
    private var terminationSent = false
    private var onError: ((Error) -> Void)?
    public let accept: @Sendable (Data) -> Void

    public convenience init(configuration: LiveTranscription, key: String, rate: Int, vocabulary: String) throws {
        let request = try configuration.request(key: key, rate: rate)
        try self.init(socket: AssemblySocket(request: request), vocabulary: vocabulary)
    }

    init(socket: any SpeechSocket, vocabulary: String) throws {
        self.socket = socket
        self.configuration = try LiveTranscription.configure(vocabulary: vocabulary)
        let (stream, continuation) = Packets.makeStream(bufferingPolicy: .bufferingOldest(64))
        packets = stream
        sink = continuation
        accept = { bytes in
            if case .dropped = continuation.yield(bytes) {
                continuation.finish(throwing: CuefinError.timedOut)
            }
        }
    }

    public func start(transcript: @escaping (String) -> Void, failure: @escaping (Error) -> Void) {
        onError = failure
        socket.start()
        watchdog = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            if let self, !self.began { self.fail(CuefinError.timedOut) }
        }
        receiver = Task { [weak self, socket] in
            do {
                var decoder = TranscriptionEvents()
                while !Task.isCancelled {
                    let message = try await socket.receive()
                    guard let self, self.result == nil, !Task.isCancelled else { return }
                    switch try decoder.receive(message) {
                    case .began:
                        self.began = true
                        self.watchdog?.cancel()
                        self.upload()
                    case .transcript(let text): transcript(text)
                    case .ended(let text):
                        guard self.stopping && self.terminationSent else { throw CuefinError.truncated }
                        self.complete(.success(text))
                        return
                    case .ignored: break
                    }
                }
            } catch {
                if !Task.isCancelled { self?.fail(error) }
            }
        }
    }

    private func upload() {
        sender = Task { [weak self, socket, packets, configuration] in
            do {
                if let configuration { try await socket.send(.string(configuration)) }
                for try await packet in packets {
                    try Task.checkCancellation()
                    try await socket.send(.data(packet))
                }
                try Task.checkCancellation()
                self?.terminationSent = true
                try await socket.send(.string(LiveTranscription.terminate))
            } catch {
                if !Task.isCancelled { self?.fail(error) }
            }
        }
    }

    public func finish() async throws -> String {
        stopping = true
        sink.finish()
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while result == nil {
            try Task.checkCancellation()
            if ContinuousClock.now >= deadline { fail(CuefinError.timedOut); break }
            try await Task.sleep(for: .milliseconds(25))
        }
        guard let result else { throw CuefinError.connection }
        return try result.get()
    }

    public func cancel() { complete(.failure(CancellationError())) }

    private func fail(_ error: Error) {
        guard result == nil else { return }
        let safe = error as? CuefinError ?? CuefinError.connection
        let notify = stopping ? nil : onError
        complete(.failure(safe))
        notify?(safe)
    }

    private func complete(_ outcome: Result<String, Error>) {
        guard result == nil else { return }
        result = outcome
        sink.finish()
        sender?.cancel()
        receiver?.cancel()
        watchdog?.cancel()
        onError = nil
        if began && !terminationSent {
            terminationSent = true
            // Send no more audio on cancellation. Best effort termination plus a server inactivity limit.
            let closer = Task { [socket] in
                try? await socket.send(.string(LiveTranscription.terminate))
                socket.close()
            }
            Task { [socket] in
                try? await Task.sleep(for: .seconds(2))
                closer.cancel()
                socket.close()
            }
        } else { socket.close() }
    }
}
