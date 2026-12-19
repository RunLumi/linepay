import Foundation
import Testing

@testable import LinePayTelemetry

@Suite("Configuration")
struct ConfigurationTests {
    private func make(
        endpoint: String = testEndpoint, key: String = vectorKey, keyID: String = "v1"
    ) -> TelemetryConfiguration? {
        TelemetryConfiguration(
            endpoint: endpoint, key: key, keyID: keyID, environment: .production)
    }

    @Test("accepts an https endpoint, a bare host and a trailing slash")
    func acceptedEndpoints() throws {
        for endpoint in [
            "https://telemetry.example.test", "telemetry.example.test",
            " https://telemetry.example.test/ ",
        ] {
            let configuration = try #require(make(endpoint: endpoint))
            #expect(
                configuration.endpoint.absoluteString == "https://telemetry.example.test/v1/ingest")
        }
    }

    @Test("rejects http, ports, credentials, paths, queries and unexpanded build settings")
    func rejectedEndpoints() {
        let bad = [
            "", "   ", "http://telemetry.example.test", "ftp://telemetry.example.test",
            "https://user:pw@telemetry.example.test", "https://telemetry.example.test/other",
            "https://telemetry.example.test:8443", "https://telemetry.example.test?x=1",
            "https://telemetry.example.test#frag", "$(LINEPAY_TELEMETRY_ENDPOINT)", "https://",
            "https://bad host.test", "https:/",
        ]
        for endpoint in bad {
            #expect(make(endpoint: endpoint) == nil, "\(endpoint)")
        }
    }

    @Test("rejects keys that are not 32 base64url bytes")
    func rejectedKeys() {
        let bad = [
            "", "AAEC", "$(LINEPAY_TELEMETRY_KEY)", vectorKey + "A",
            "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=",
            "+AECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8",
        ]
        for key in bad {
            #expect(make(key: key) == nil, "\(key)")
        }
    }

    @Test("rejects malformed key ids")
    func rejectedKeyIDs() {
        for kid in ["", "has space", String(repeating: "a", count: 33), "bad/slash"] {
            #expect(make(keyID: kid) == nil, "\(kid)")
        }
        #expect(make(keyID: "v1-b_2") != nil)
    }

    @Test("never prints the key")
    func redacts() throws {
        let configuration = try #require(make())
        #expect(!"\(configuration)".contains(vectorKey))
        #expect(!String(reflecting: configuration).contains(vectorKey))
        #expect("\(configuration)".contains("redacted"))
    }

    private var info: [String: Any] {
        [
            TelemetryConfiguration.endpointInfoKey: "telemetry.example.test",
            TelemetryConfiguration.keyInfoKey: vectorKey,
            TelemetryConfiguration.keyIDInfoKey: "v2",
            TelemetryConfiguration.environmentInfoKey: "development",
        ]
    }

    @Test("loads all four Info.plist values")
    func loads() throws {
        let configuration = try #require(TelemetryConfiguration.load(info: info))
        #expect(configuration.keyID == "v2")
        #expect(configuration.environment == .development)
        #expect(configuration.endpoint.host == "telemetry.example.test")
    }

    @Test("any missing, empty, unexpanded, mistyped or unknown value means no configuration")
    func missingConfiguration() {
        #expect(TelemetryConfiguration.load(info: nil) == nil)
        #expect(TelemetryConfiguration.load(info: [:]) == nil)
        for key in [
            TelemetryConfiguration.endpointInfoKey, TelemetryConfiguration.keyInfoKey,
            TelemetryConfiguration.keyIDInfoKey, TelemetryConfiguration.environmentInfoKey,
        ] {
            var missing = info
            missing[key] = nil
            #expect(TelemetryConfiguration.load(info: missing) == nil, "missing \(key)")
            var empty = info
            empty[key] = ""  // an unset xcconfig variable expands to an empty string
            #expect(TelemetryConfiguration.load(info: empty) == nil, "empty \(key)")
            var typed = info
            typed[key] = 5
            #expect(TelemetryConfiguration.load(info: typed) == nil, "typed \(key)")
        }
        var unexpanded = info
        unexpanded[TelemetryConfiguration.environmentInfoKey] = "$(LINEPAY_TELEMETRY_ENVIRONMENT)"
        #expect(TelemetryConfiguration.load(info: unexpanded) == nil)
        var unknown = info
        unknown[TelemetryConfiguration.environmentInfoKey] = "staging"
        #expect(TelemetryConfiguration.load(info: unknown) == nil)
    }
}
