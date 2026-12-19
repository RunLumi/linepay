import CryptoKit
import Foundation

enum TelemetryError: Error, Equatable {
    case payloadTooLarge
}

/// The factory wire format: AES-256-GCM over the clear-text batch, with the key id and route bound in as AAD.
enum TelemetryEnvelope {
    static let maxPlaintextBytes = 16 * 1024

    private struct Wire: Encodable {
        let v: Int
        let kid: String
        let nonce: String
        let ciphertext: String
    }

    static func associatedData(keyID: String) -> Data {
        Data("telemetry:v1:\(keyID):POST:/v1/ingest".utf8)
    }

    /// The nonce parameter exists so the published test vector can be reproduced.
    /// Production callers use the default, which draws a fresh random nonce for every call.
    static func seal(
        _ plaintext: Data,
        using configuration: TelemetryConfiguration,
        nonce: AES.GCM.Nonce = AES.GCM.Nonce()
    ) throws -> Data {
        guard plaintext.count <= maxPlaintextBytes else { throw TelemetryError.payloadTooLarge }
        let box = try AES.GCM.seal(
            plaintext,
            using: SymmetricKey(data: configuration.keyBytes),
            nonce: nonce,
            authenticating: associatedData(keyID: configuration.keyID)
        )
        let wire = Wire(
            v: 1,
            kid: configuration.keyID,
            nonce: Base64URL.encode(Data(nonce)),
            ciphertext: Base64URL.encode(box.ciphertext + box.tag)
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(wire)
    }
}
