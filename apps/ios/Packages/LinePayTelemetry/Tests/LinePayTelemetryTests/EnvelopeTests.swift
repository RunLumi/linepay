import CryptoKit
import Foundation
import Testing

@testable import LinePayTelemetry

/// The service's cross-language vector, `shared/contracts/telemetry/wire-vector-v1.json`, copied
/// verbatim from the telemetry repository's `sdk/protocol/vector.json`. The key is a published test
/// key and the nonce is fixed, so neither is usable outside tests. Android reads the same bytes.
private struct Vector: Decodable {
    let key: String
    let nonce: String
    let kid: String
    let aad: String
    let plaintext: String
    let ciphertext: String

    static let shared: Vector = {
        var root = URL(fileURLWithPath: #filePath)
        while root.path != "/"
            && !FileManager.default.fileExists(
                atPath: root.appendingPathComponent("shared/contracts").path)
        {
            root.deleteLastPathComponent()
        }
        let url = root.appendingPathComponent("shared/contracts/telemetry/wire-vector-v1.json")
        guard let data = try? Data(contentsOf: url),
            let vector = try? JSONDecoder().decode(Vector.self, from: data)
        else { fatalError("shared telemetry wire vector is missing or unreadable") }
        return vector
    }()
}

@Suite("Envelope")
struct EnvelopeTests {
    private func vectorConfiguration() throws -> TelemetryConfiguration {
        try #require(
            TelemetryConfiguration(
                endpoint: testEndpoint, key: Vector.shared.key, keyID: Vector.shared.kid,
                environment: .production))
    }

    @Test("matches the service's published AES-GCM vector byte for byte")
    func matchesVector() throws {
        let nonceBytes = try #require(Base64URL.decode(Vector.shared.nonce))
        let body = try TelemetryEnvelope.seal(
            Data(Vector.shared.plaintext.utf8),
            using: vectorConfiguration(),
            nonce: AES.GCM.Nonce(data: nonceBytes)
        )
        let outer = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(outer["v"] as? Int == 1)
        #expect(outer["kid"] as? String == Vector.shared.kid)
        #expect(outer["nonce"] as? String == Vector.shared.nonce)
        #expect(outer["ciphertext"] as? String == Vector.shared.ciphertext)
        #expect(Set(outer.keys) == ["v", "kid", "nonce", "ciphertext"])
    }

    @Test("the vector ciphertext opens with the documented AAD and not with another")
    func vectorOpensOnlyWithExactAAD() throws {
        let combined = try #require(Base64URL.decode(Vector.shared.ciphertext))
        let nonce = try AES.GCM.Nonce(data: #require(Base64URL.decode(Vector.shared.nonce)))
        let box = try AES.GCM.SealedBox(
            nonce: nonce, ciphertext: combined.dropLast(16), tag: combined.suffix(16))
        let key = try SymmetricKey(data: #require(Base64URL.decode(Vector.shared.key)))
        let clear = try AES.GCM.open(box, using: key, authenticating: Data(Vector.shared.aad.utf8))
        #expect(String(decoding: clear, as: UTF8.self) == Vector.shared.plaintext)
        #expect(
            Data(Vector.shared.aad.utf8)
                == TelemetryEnvelope.associatedData(keyID: Vector.shared.kid))
        #expect(throws: (any Error).self) {
            try AES.GCM.open(
                box, using: key, authenticating: Data("telemetry:v1:other:POST:/v1/ingest".utf8))
        }
    }

    @Test("every seal uses a fresh nonce")
    func freshNonce() throws {
        let configuration = testConfiguration()
        let clear = Data(Vector.shared.plaintext.utf8)
        let first = try TelemetryEnvelope.seal(clear, using: configuration)
        let second = try TelemetryEnvelope.seal(clear, using: configuration)
        #expect(first != second)
    }

    @Test("the envelope round-trips through an independent decryptor")
    func roundTrip() throws {
        let body = try TelemetryEnvelope.seal(
            Data("{\"app\":\"a\"}".utf8), using: testConfiguration())
        let batch = try open(body)
        #expect(batch.keyID == "v1")
        #expect(batch.json["app"] as? String == "a")
    }

    @Test("rejects a plaintext over 16 KiB")
    func rejectsOversizedPlaintext() throws {
        let big = Data(repeating: 0x61, count: TelemetryEnvelope.maxPlaintextBytes + 1)
        #expect(throws: TelemetryError.payloadTooLarge) {
            try TelemetryEnvelope.seal(big, using: testConfiguration())
        }
        let exact = Data(repeating: 0x61, count: TelemetryEnvelope.maxPlaintextBytes)
        #expect(throws: Never.self) {
            try TelemetryEnvelope.seal(exact, using: testConfiguration())
        }
    }
}

@Suite("Base64URL")
struct Base64URLTests {
    @Test("encodes without padding using the URL alphabet")
    func encodes() {
        #expect(Base64URL.encode(Data([0xfb, 0xff, 0xfe])) == "-__-")
        #expect(Base64URL.encode(Data([0x01])) == "AQ")
        #expect(Base64URL.encode(Data()) == "")
    }

    @Test("decodes valid input and rejects anything else")
    func decodes() {
        #expect(Base64URL.decode("-__-") == Data([0xfb, 0xff, 0xfe]))
        #expect(Base64URL.decode("AQ") == Data([0x01]))
        #expect(Base64URL.decode("") == nil)
        #expect(Base64URL.decode("AQ==") == nil)
        #expect(Base64URL.decode("A+/A") == nil)
        #expect(Base64URL.decode("A") == nil)
        #expect(Base64URL.decode("AQ A") == nil)
    }
}
