import Foundation

/// Base64url without padding, as the telemetry wire format requires.
enum Base64URL {
    static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Returns nil for empty input, standard-alphabet characters, padding, whitespace or an impossible length.
    static func decode(_ string: String) -> Data? {
        let bytes = string.utf8
        guard !bytes.isEmpty, bytes.count % 4 != 1, bytes.allSatisfy(isURLSafe) else { return nil }
        var standard = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(
            of: "_", with: "/")
        standard += String(repeating: "=", count: (4 - bytes.count % 4) % 4)
        return Data(base64Encoded: standard)
    }

    private static func isURLSafe(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
            UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "-"), UInt8(ascii: "_"):
            return true
        default:
            return false
        }
    }
}
