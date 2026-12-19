import Foundation
import Testing

@testable import LinePayTelemetry

/// Serves canned responses to URLSession without touching the network.
final class StubProtocol: URLProtocol, @unchecked Sendable {
    struct Reply: Sendable {
        var status = 202
        var headers: [String: String] = [:]
        var body = Data()
        var error: Bool = false
        var nonHTTP = false
    }

    nonisolated(unsafe) static var reply = Reply()
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var lastBody: Data?
    nonisolated(unsafe) static var requestCount = 0
    static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.lock.lock()
        let reply = Self.reply
        Self.lastRequest = request
        Self.lastBody = request.httpBodyStream.map(Self.drain) ?? request.httpBody
        Self.requestCount += 1
        Self.lock.unlock()
        if reply.error {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let url = request.url!
        if reply.nonHTTP {
            let response = URLResponse(
                url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        } else {
            let response = HTTPURLResponse(
                url: url, statusCode: reply.status, httpVersion: "HTTP/1.1",
                headerFields: reply.headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func drain(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }

    static func use(_ reply: Reply) {
        lock.lock()
        self.reply = reply
        lastRequest = nil
        lastBody = nil
        requestCount = 0
        lock.unlock()
    }
}

@Suite("Transport", .serialized)
struct TransportTests {
    private let url = URL(string: "https://telemetry.example.test/v1/ingest")!

    private func transport() -> URLSessionTelemetryTransport {
        let configuration = URLSessionTelemetryTransport.makeConfiguration()
        configuration.protocolClasses = [StubProtocol.self]
        return URLSessionTelemetryTransport(configuration: configuration)
    }

    @Test(
        "the session is ephemeral: no cookies, no cache, no waiting for connectivity, short timeout"
    )
    func sessionIsPrivate() {
        let configuration = URLSessionTelemetryTransport.makeConfiguration()
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.httpShouldSetCookies == false)
        #expect(configuration.urlCache == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.waitsForConnectivity == false)
        #expect(configuration.timeoutIntervalForRequest == 10)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        #expect(configuration.httpAdditionalHeaders == nil)
    }

    @Test("posts the body as JSON and reads the accepted count")
    func postsJSON() async throws {
        StubProtocol.use(.init(status: 202, body: Data("{\"accepted\":3,\"rejected\":2}".utf8)))
        let response = try await transport().send(Data("{\"v\":1}".utf8), to: url)
        #expect(response == TelemetryResponse(status: 202, retryAfter: nil, rejected: 2))
        let request = try #require(StubProtocol.lastRequest)
        #expect(request.httpMethod == "POST")
        #expect(request.url == url)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(StubProtocol.lastBody == Data("{\"v\":1}".utf8))
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test("an unreadable 202 body is still a success")
    func unreadableBody() async throws {
        StubProtocol.use(.init(status: 202, body: Data("not json".utf8)))
        #expect(try await transport().send(Data(), to: url) == TelemetryResponse(status: 202))
        StubProtocol.use(.init(status: 202, body: Data("{\"rejected\":\"x\"}".utf8)))
        #expect(try await transport().send(Data(), to: url) == TelemetryResponse(status: 202))
    }

    @Test("Retry-After accepts seconds and HTTP dates, and ignores junk")
    func retryAfterParsing() async throws {
        StubProtocol.use(.init(status: 429, headers: ["Retry-After": "45"]))
        #expect(try await transport().send(Data(), to: url).retryAfter == 45)

        let target = Date().addingTimeInterval(300)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        StubProtocol.use(
            .init(status: 429, headers: ["Retry-After": formatter.string(from: target)]))
        let seconds = try #require(try await transport().send(Data(), to: url).retryAfter)
        #expect(seconds > 280 && seconds <= 301)

        StubProtocol.use(.init(status: 429, headers: ["Retry-After": "soon"]))
        #expect(try await transport().send(Data(), to: url).retryAfter == nil)
        StubProtocol.use(.init(status: 429, headers: ["Retry-After": "-5"]))
        #expect(try await transport().send(Data(), to: url).retryAfter == nil)
        StubProtocol.use(.init(status: 429))
        #expect(try await transport().send(Data(), to: url).retryAfter == nil)
    }

    @Test("error statuses are returned, not thrown")
    func statuses() async throws {
        for status in [400, 401, 413, 415, 503] {
            StubProtocol.use(.init(status: status))
            #expect(try await transport().send(Data(), to: url).status == status)
        }
    }

    @Test("connection failures and non-HTTP replies throw")
    func failures() async throws {
        StubProtocol.use(.init(error: true))
        await #expect(throws: (any Error).self) { try await transport().send(Data(), to: url) }
        StubProtocol.use(.init(nonHTTP: true))
        await #expect(throws: (any Error).self) { try await transport().send(Data(), to: url) }
    }

    @Test("the default initializer builds a real session and sends nothing by itself")
    func defaultInit() {
        StubProtocol.use(.init())
        _ = URLSessionTelemetryTransport()
        #expect(StubProtocol.requestCount == 0)
    }
}
