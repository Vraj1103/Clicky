import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol HTTPTransport: Sendable {
    func chunks(for request: URLRequest, limit: Int) -> AsyncThrowingStream<Data, Error>
}

public extension HTTPTransport {
    func data(for request: URLRequest, limit: Int) async throws -> Data {
        var result = Data()
        for try await chunk in chunks(for: request, limit: limit) {
            try Task.checkCancellation()
            result.append(chunk)
            guard result.count <= limit else { throw CuefinError.responseTooLarge }
        }
        try Task.checkCancellation()
        return result
    }
}

public struct PrivateHTTP: HTTPTransport {
    public init() {}

    public func chunks(for request: URLRequest, limit: Int) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let delegate = RequestDelegate(continuation: continuation, limit: limit)
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false
            config.httpCookieStorage = nil
            config.urlCredentialStorage = nil
            config.urlCache = nil
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.timeoutIntervalForResource = max(180, request.timeoutInterval * 2)
            let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
            let task = session.dataTask(with: request)
            continuation.onTermination = { @Sendable _ in
                task.cancel()
                session.invalidateAndCancel()
            }
            task.resume()
        }
    }
}

/// All mutable state is accessed on URLSession's private serial delegate queue.
private final class RequestDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let continuation: AsyncThrowingStream<Data, Error>.Continuation
    private let limit: Int
    private var received = 0

    init(continuation: AsyncThrowingStream<Data, Error>.Continuation, limit: Int) {
        self.continuation = continuation
        self.limit = limit
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
        continuation.finish(throwing: CuefinError.redirected)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let response = response as? HTTPURLResponse else {
            completionHandler(.cancel)
            continuation.finish(throwing: CuefinError.invalidResponse)
            return
        }
        guard (200..<300).contains(response.statusCode) else {
            completionHandler(.cancel)
            continuation.finish(throwing: (300..<400).contains(response.statusCode)
                                ? CuefinError.redirected : CuefinError.http(response.statusCode))
            return
        }
        guard response.expectedContentLength <= Int64(limit) else {
            completionHandler(.cancel)
            continuation.finish(throwing: CuefinError.responseTooLarge)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        received += data.count
        if received > limit {
            continuation.finish(throwing: CuefinError.responseTooLarge)
        } else {
            continuation.yield(data)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { continuation.finish(); return }
        switch (error as? URLError)?.code {
        case .cancelled: continuation.finish(throwing: CancellationError())
        case .notConnectedToInternet: continuation.finish(throwing: CuefinError.offline)
        case .timedOut: continuation.finish(throwing: CuefinError.timedOut)
        default: continuation.finish(throwing: CuefinError.connection)
        }
    }
}
