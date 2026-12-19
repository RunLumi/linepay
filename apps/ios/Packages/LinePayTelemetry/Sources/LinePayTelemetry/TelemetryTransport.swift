import Foundation

struct TelemetryResponse: Equatable, Sendable {
    let status: Int
    /// Seconds from now, from a `Retry-After` header.
    let retryAfter: TimeInterval?
    /// How many events of an accepted batch the service refused.
    let rejected: Int?

    init(status: Int, retryAfter: TimeInterval? = nil, rejected: Int? = nil) {
        self.status = status
        self.retryAfter = retryAfter
        self.rejected = rejected
    }
}

protocol TelemetryTransport: Sendable {
    /// Posts an already encrypted body. Cancelling the calling task cancels the request.
    func send(_ body: Data, to url: URL) async throws -> TelemetryResponse
}

/// A private, ephemeral URLSession: no cookies, no cache, no credentials, a short timeout, no waiting for a network.
///
/// This is not a `URLSessionConfiguration.background` session. Requests run on a low-priority task and are
/// cancelled on opt-out. A background session would outlive the process, which makes opt-out harder to honor.
struct URLSessionTelemetryTransport: TelemetryTransport {
    private let session: URLSession

    init(configuration: URLSessionConfiguration = URLSessionTelemetryTransport.makeConfiguration())
    {
        session = URLSession(configuration: configuration)
    }

    static func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 30
        return configuration
    }

    func send(_ body: Data, to url: URL) async throws -> TelemetryResponse {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return TelemetryResponse(
            status: http.statusCode,
            retryAfter: Self.retryAfter(http.value(forHTTPHeaderField: "Retry-After")),
            rejected: http.statusCode == 202 ? Self.rejectedCount(in: data) : nil
        )
    }

    /// Delta-seconds or an HTTP date. Anything else, or a past date, is ignored.
    static func retryAfter(_ header: String?, now: Date = Date()) -> TimeInterval? {
        guard let header else { return nil }
        let text = header.trimmingCharacters(in: .whitespaces)
        if let seconds = TimeInterval(text) { return seconds > 0 ? seconds : nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        guard let date = formatter.date(from: text) else { return nil }
        let seconds = date.timeIntervalSince(now)
        return seconds > 0 ? seconds : nil
    }

    private static func rejectedCount(in data: Data) -> Int? {
        struct Ack: Decodable { let rejected: Int? }
        return (try? JSONDecoder().decode(Ack.self, from: data))?.rejected
    }
}
