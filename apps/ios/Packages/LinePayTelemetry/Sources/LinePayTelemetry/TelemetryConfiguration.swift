import Foundation

/// Debug builds report as development so they never mix with release numbers.
public enum TelemetryEnvironment: String, Sendable, CaseIterable {
    case production, development
}

/// Endpoint, ingestion key, key id and environment, injected at build time. Never committed.
///
/// The key is the shared ingestion key, not an admin credential. It ships inside every build, so
/// it cannot prove an event is genuine. Anything that cannot be validated yields `nil`, and a
/// build without a valid configuration simply has no telemetry.
public struct TelemetryConfiguration: Sendable, Equatable, CustomStringConvertible,
    CustomDebugStringConvertible
{
    public static let endpointInfoKey = "LinePayTelemetryEndpoint"
    public static let keyInfoKey = "LinePayTelemetryKey"
    public static let keyIDInfoKey = "LinePayTelemetryKeyID"
    public static let environmentInfoKey = "LinePayTelemetryEnvironment"

    /// The full `https://host/v1/ingest` URL.
    let endpoint: URL
    let keyBytes: Data
    let keyID: String
    let environment: TelemetryEnvironment

    /// `endpoint` may be a bare host (`telemetry.example.com`), which avoids the `//` comment trap
    /// in `.xcconfig` files, or an `https://` origin. Anything else is rejected.
    init?(endpoint: String, key: String, keyID: String, environment: TelemetryEnvironment) {
        guard let url = Self.ingestURL(from: endpoint),
            let bytes = Base64URL.decode(key), bytes.count == 32,
            Self.isKeyID(keyID)
        else { return nil }
        self.endpoint = url
        self.keyBytes = bytes
        self.keyID = keyID
        self.environment = environment
    }

    /// Reads the four Info.plist values, which the build fills from the gitignored xcconfig. An
    /// absent, empty, unexpanded (`$(...)`) or invalid value means no telemetry.
    static func load(info: [String: Any]?) -> TelemetryConfiguration? {
        func value(_ key: String) -> String? {
            guard let text = info?[key] as? String, !text.isEmpty else { return nil }
            return text
        }
        guard let endpoint = value(endpointInfoKey), let key = value(keyInfoKey),
            let keyID = value(keyIDInfoKey),
            let environment = value(environmentInfoKey).flatMap(
                TelemetryEnvironment.init(rawValue:))
        else { return nil }
        return TelemetryConfiguration(
            endpoint: endpoint, key: key, keyID: keyID, environment: environment)
    }

    public var description: String {
        "TelemetryConfiguration(host: \(endpoint.host ?? "?"), keyID: \(keyID), key: <redacted>, "
            + "environment: \(environment.rawValue))"
    }

    public var debugDescription: String { description }

    private static func ingestURL(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // A bare host has no scheme. "https:/" and similar half-written schemes must not become a host.
        guard trimmed.contains("://") || !trimmed.contains(":/") else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard var components = URLComponents(string: candidate),
            components.scheme == "https",
            let host = components.host, isHostName(host),
            components.port == nil,
            components.user == nil, components.password == nil,
            components.query == nil, components.fragment == nil,
            components.path.isEmpty || components.path == "/"
        else { return nil }
        components.path = "/v1/ingest"
        return components.url
    }

    private static func isHostName(_ host: String) -> Bool {
        !host.isEmpty
            && host.utf8.allSatisfy {
                isAlphanumeric($0) || $0 == UInt8(ascii: ".") || $0 == UInt8(ascii: "-")
            }
    }

    private static func isKeyID(_ text: String) -> Bool {
        (1...32).contains(text.utf8.count)
            && text.utf8.allSatisfy {
                isAlphanumeric($0) || $0 == UInt8(ascii: "_") || $0 == UInt8(ascii: "-")
            }
    }

    private static func isAlphanumeric(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
            || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
            || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }
}
