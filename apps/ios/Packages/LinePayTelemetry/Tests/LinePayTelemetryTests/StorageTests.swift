import Foundation
import Testing

@testable import LinePayTelemetry

@Suite("Storage and consent")
struct StorageTests {
    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "linepaytelemetry-\(UUID().uuidString)")
    }

    private func sampleState() -> TelemetryState {
        let event = TelemetryEvent(
            id: "00000000-0000-4000-8000-000000000001",
            installID: "00000000-0000-4000-8000-000000000002",
            sessionID: nil, name: "first_open", occurredAt: 1_797_163_200_000,
            props: ["duration_seconds": 3]
        )
        return TelemetryState(
            installID: "00000000-0000-4000-8000-000000000002", queue: [event],
            openSession: TelemetryState.OpenSession(
                id: "00000000-0000-4000-8000-000000000003", startedAt: 1, lastActiveAt: 2)
        )
    }

    @Test("state round-trips through the file store")
    func roundTrip() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileTelemetryStorage(directory: directory)
        #expect(store.load() == TelemetryState())
        try store.save(sampleState())
        #expect(store.load() == sampleState())
        #expect(FileTelemetryStorage(directory: directory).load() == sampleState())
    }

    @Test("the directory is private and excluded from backups")
    func directoryIsPrivate() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileTelemetryStorage(directory: directory)
        try store.save(sampleState())
        let attributes = try FileManager.default.attributesOfItem(atPath: directory.path)
        #expect((attributes[.posixPermissions] as? Int ?? 0) & 0o077 == 0)
        let values = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test("clear removes the file and a missing file is fine")
    func clearRemoves() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileTelemetryStorage(directory: directory)
        store.clear()  // nothing there yet
        try store.save(sampleState())
        store.clear()
        #expect(store.load() == TelemetryState())
        #expect(
            !FileManager.default.fileExists(
                atPath: directory.appendingPathComponent("state.json").path))
    }

    @Test("a corrupt or future-version file is discarded instead of crashing")
    func corruptFile() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileTelemetryStorage(directory: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("state.json")
        try Data("{ nope".utf8).write(to: file)
        #expect(store.load() == TelemetryState())
        #expect(!FileManager.default.fileExists(atPath: file.path))

        try Data("{\"version\":99,\"queue\":[]}".utf8).write(to: file)
        #expect(store.load() == TelemetryState())
    }

    @Test("saving into an unwritable location throws")
    func unwritable() {
        let blocker = FileManager.default.temporaryDirectory.appendingPathComponent(
            "linepaytelemetry-file-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: blocker.path, contents: Data())
        defer { try? FileManager.default.removeItem(at: blocker) }
        let store = FileTelemetryStorage(directory: blocker.appendingPathComponent("inside"))
        #expect(throws: (any Error).self) { try store.save(sampleState()) }
    }

    @Test("the default location is per environment under Application Support")
    func defaultLocation() {
        let production = FileTelemetryStorage.defaultDirectory(environment: .production)
        let development = FileTelemetryStorage.defaultDirectory(environment: .development)
        #expect(production != development)
        #expect(production.path.contains("Application Support"))
        #expect(production.path.hasSuffix("LinePayTelemetry/production"))
    }

    @Test("consent defaults to not asked and persists an explicit choice")
    func consentPersistence() throws {
        let suite = "linepaytelemetry.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsConsentStore(defaults: defaults, key: "consent")
        #expect(store.decision == .notAsked)
        store.set(.granted)
        #expect(UserDefaultsConsentStore(defaults: defaults, key: "consent").decision == .granted)
        store.set(.denied)
        #expect(store.decision == .denied)
        store.set(.notAsked)
        #expect(store.decision == .notAsked)
        defaults.set("garbage", forKey: "consent")
        #expect(store.decision == .notAsked)
    }

    @Test("the default consent key is namespaced by the app")
    func consentKey() {
        #expect(
            UserDefaultsConsentStore.defaultKey == "com.streamentry.linepay.telemetry.consent.v1")
    }
}
