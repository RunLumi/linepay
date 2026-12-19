import Foundation

/// Persistence for the install id, the unsent queue and the open-session record.
protocol TelemetryStorage: Sendable {
    func load() -> TelemetryState
    func save(_ state: TelemetryState) throws
    func clear()
}

/// One JSON file in the app's own Application Support folder (its container, when sandboxed).
/// The directory is private to the user and excluded from backups.
struct FileTelemetryStorage: TelemetryStorage {
    private let directory: URL
    private var file: URL { directory.appendingPathComponent("state.json") }

    init(directory: URL) { self.directory = directory }

    /// Application Support/LinePayTelemetry/<environment>, apart from pay data and its backups.
    static func defaultDirectory(environment: TelemetryEnvironment) -> URL {
        let base =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return
            base
            .appendingPathComponent("LinePayTelemetry", isDirectory: true)
            .appendingPathComponent(environment.rawValue, isDirectory: true)
    }

    func load() -> TelemetryState {
        guard let data = try? Data(contentsOf: file) else { return TelemetryState() }
        guard let state = try? JSONDecoder().decode(TelemetryState.self, from: data),
            state.version == TelemetryState.currentVersion
        else {
            clear()
            return TelemetryState()
        }
        return state
    }

    func save(_ state: TelemetryState) throws {
        var directory = self.directory
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        try JSONEncoder().encode(state).write(to: file, options: .atomic)
    }

    func clear() {
        try? FileManager.default.removeItem(at: file)
    }
}

/// The worker's choice. `.notAsked` means the default, which is on: only an explicit `.denied`
/// stops collection. Nothing here is a prompt: the Settings switch is the only place it changes.
enum ConsentDecision: String, Sendable {
    case notAsked, granted, denied

    var allowsCollection: Bool { self != .denied }
}

protocol TelemetryConsentStore: Sendable {
    var decision: ConsentDecision { get }
    func set(_ decision: ConsentDecision)
}

struct UserDefaultsConsentStore: TelemetryConsentStore {
    /// UserDefaults is documented as thread-safe, but is not marked Sendable in this SDK.
    private nonisolated(unsafe) let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = UserDefaultsConsentStore.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    static let defaultKey = "com.streamentry.linepay.telemetry.consent.v1"

    var decision: ConsentDecision {
        defaults.string(forKey: key).flatMap(ConsentDecision.init(rawValue:)) ?? .notAsked
    }

    func set(_ decision: ConsentDecision) {
        if decision == .notAsked {
            defaults.removeObject(forKey: key)
        } else {
            defaults.set(decision.rawValue, forKey: key)
        }
    }
}
