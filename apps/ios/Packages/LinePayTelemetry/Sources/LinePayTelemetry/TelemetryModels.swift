import Foundation

/// The only events this package can emit. There is no general `track` call: any other event, or
/// any property, needs an amendment to docs/adr/0037-first-party-usage-telemetry.md.
enum TelemetryEventName: String, Sendable {
    case firstOpen = "first_open"
    case sessionStart = "session_start"
    case sessionEnd = "session_end"
    case activeDay = "active_day"
    case queueLoss = "telemetry_queue_loss"
}

/// The only properties, always whole numbers. A string can never ride along.
enum TelemetryProperty: String, Sendable {
    case durationSeconds = "duration_seconds"
    case droppedCount = "dropped_count"
}

/// One queued event. Only these fields ever leave the app per event.
struct TelemetryEvent: Codable, Equatable, Sendable {
    let id: String
    let installID: String
    let sessionID: String?
    let name: String
    /// UTC epoch milliseconds.
    let occurredAt: Int64
    let props: [String: Int]

    enum CodingKeys: String, CodingKey {
        case id, name, props
        case installID = "install_id"
        case sessionID = "session_id"
        case occurredAt = "occurred_at"
    }
}

/// Everything persisted between launches for one environment.
struct TelemetryState: Codable, Equatable, Sendable {
    static let currentVersion = 1

    /// A session that has started and not yet been closed by `background()`.
    struct OpenSession: Codable, Equatable, Sendable {
        let id: String
        let startedAt: Int64
        var lastActiveAt: Int64
    }

    var version = TelemetryState.currentVersion
    var installID: String?
    var queue: [TelemetryEvent] = []
    var openSession: OpenSession?

    init(installID: String? = nil, queue: [TelemetryEvent] = [], openSession: OpenSession? = nil) {
        self.installID = installID
        self.queue = queue
        self.openSession = openSession
    }
}

/// Coarse facts about the app and system. No hardware, advertising, account or region data.
struct TelemetryMetadata: Sendable, Equatable {
    static let sdkVersion = "swift-linepay-1.0.0"

    var version: String?
    var os: String?
    var device: String?
    var locale: String?
    var sdkVersion: String?

    static func current(
        info: [String: Any]?,
        locale: Locale = .current,
        operatingSystem: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> TelemetryMetadata {
        let version = (info?["CFBundleShortVersionString"] as? String).flatMap {
            isCode($0) ? $0 : nil
        }
        return TelemetryMetadata(
            version: version,
            os: "\(operatingSystem.majorVersion).\(operatingSystem.minorVersion)",
            // LinePaycheck ships for iPhone only (TARGETED_DEVICE_FAMILY 1).
            device: "phone",
            locale: languageIdentifier(locale.language.languageCode?.identifier),
            sdkVersion: Self.sdkVersion
        )
    }

    /// The interface language only, such as `en` or `pt`. Never a region, script, calendar or
    /// variant: those would reveal more than the service already derives from the request.
    static func languageIdentifier(_ language: String?) -> String? {
        guard let language, (2...3).contains(language.utf8.count),
            language.utf8.allSatisfy({ (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0) })
        else { return nil }
        return language
    }

    /// The service's identifier shape: `[A-Za-z0-9][A-Za-z0-9_.-]{0,63}`, ASCII only.
    static func isCode(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard (1...64).contains(bytes.count), isAlphanumeric(bytes[0]) else { return false }
        return bytes.dropFirst().allSatisfy {
            isAlphanumeric($0) || $0 == UInt8(ascii: "_") || $0 == UInt8(ascii: ".")
                || $0 == UInt8(ascii: "-")
        }
    }

    private static func isAlphanumeric(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
            || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
            || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }
}

/// The clear-text body that gets encrypted.
struct TelemetryBatch: Encodable {
    let app: String
    let environment: String
    let metadata: TelemetryMetadata
    let events: [TelemetryEvent]

    enum CodingKeys: String, CodingKey {
        case app, environment, platform, version, os, device, locale, events
        case sdkVersion = "sdk_version"
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(app, forKey: .app)
        try container.encode(environment, forKey: .environment)
        try container.encode("ios", forKey: .platform)
        try container.encodeIfPresent(metadata.version, forKey: .version)
        try container.encodeIfPresent(metadata.os, forKey: .os)
        try container.encodeIfPresent(metadata.device, forKey: .device)
        try container.encodeIfPresent(metadata.locale, forKey: .locale)
        try container.encodeIfPresent(metadata.sdkVersion, forKey: .sdkVersion)
        try container.encode(events, forKey: .events)
    }
}

/// Reasons telemetry gave up on something. Never carries content, only the kind of failure.
enum TelemetryIssue: Equatable, Sendable {
    case storageWriteFailed
    case encryptionFailed
    case networkFailed
    case serverRejected(status: Int)
    case serverUnavailable(status: Int)
    case eventTooLarge
}

struct TelemetryLimits: Sendable {
    var maxQueueEvents = 500
    var maxQueueBytes = 256 * 1024
    var maxBatchEvents = 25
    var maxPlaintextBytes = TelemetryEnvelope.maxPlaintextBytes
    /// The service rejects events older than seven days, so prune an hour early to absorb clock
    /// skew and delay.
    var maxEventAge: TimeInterval = 7 * 86_400 - 3_600
}
