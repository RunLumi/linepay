import CryptoKit
import Foundation
import Testing

@testable import LinePayTelemetry

/// Test-only key from sdk/protocol/vector.json of the telemetry service. Not a real ingestion key.
let vectorKey = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"
let testEndpoint = "https://telemetry.example.test"

func testConfiguration(
    keyID: String = "v1",
    environment: TelemetryEnvironment = .production
) -> TelemetryConfiguration {
    guard
        let configuration = TelemetryConfiguration(
            endpoint: testEndpoint, key: vectorKey, keyID: keyID, environment: environment)
    else { fatalError("test configuration must be valid") }
    return configuration
}

/// Lowercase v4 UUIDs that pass the service's validation, in a predictable order.
final class IDSource: @unchecked Sendable {
    private let lock = NSLock()
    private var counter = 0
    func next() -> String {
        lock.lock()
        defer { lock.unlock() }
        counter += 1
        return String(format: "00000000-0000-4000-8000-%012d", counter)
    }
}

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    // 2026-12-13 12:00 UTC.
    init(_ start: Date = Date(timeIntervalSince1970: 1_797_163_200)) { value = start }
    var now: Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
    func advance(_ seconds: TimeInterval) {
        lock.lock()
        value = value.addingTimeInterval(seconds)
        lock.unlock()
    }
}

final class IssueLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [TelemetryIssue] = []
    func add(_ issue: TelemetryIssue) {
        lock.lock()
        items.append(issue)
        lock.unlock()
    }
    var all: [TelemetryIssue] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

struct TestError: Error {}

final class MemoryStorage: TelemetryStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var state = TelemetryState()
    private var saves = 0
    private var clears = 0
    private var failing = false
    var saveCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return saves
    }
    var clearCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return clears
    }
    var stored: TelemetryState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }
    func failSaves(_ value: Bool) {
        lock.lock()
        failing = value
        lock.unlock()
    }
    func load() -> TelemetryState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }
    func save(_ newState: TelemetryState) throws {
        lock.lock()
        defer { lock.unlock() }
        if failing { throw TestError() }
        saves += 1
        state = newState
    }
    func clear() {
        lock.lock()
        state = TelemetryState()
        clears += 1
        lock.unlock()
    }
}

actor FakeTransport: TelemetryTransport {
    enum Behavior: Sendable {
        case respond(TelemetryResponse)
        case fail
        /// Stays in flight until the task is cancelled, like a cancelled URLSession request.
        case hold
    }

    private var script: [Behavior]
    private(set) var bodies: [Data] = []
    private(set) var urls: [URL] = []
    init(_ script: [Behavior] = []) { self.script = script }
    func enqueue(_ behavior: Behavior) { script.append(behavior) }

    func send(_ body: Data, to url: URL) async throws -> TelemetryResponse {
        bodies.append(body)
        urls.append(url)
        let behavior =
            script.isEmpty ? .respond(TelemetryResponse(status: 202)) : script.removeFirst()
        switch behavior {
        case .respond(let response): return response
        case .fail: throw TestError()
        case .hold:
            try await Task.sleep(for: .seconds(3600))
            return TelemetryResponse(status: 202)
        }
    }
}

struct SentBatch {
    let keyID: String
    let json: [String: Any]
    var events: [[String: Any]] { json["events"] as? [[String: Any]] ?? [] }
    var names: [String] { events.compactMap { $0["name"] as? String } }
    var ids: [String] { events.compactMap { $0["id"] as? String } }
}

/// Decrypts what was put on the wire with CryptoKit, independent of the code under test.
func open(_ body: Data, configuration: TelemetryConfiguration = testConfiguration()) throws
    -> SentBatch
{
    guard let outer = try JSONSerialization.jsonObject(with: body) as? [String: Any],
        let kid = outer["kid"] as? String,
        let nonceText = outer["nonce"] as? String,
        let cipherText = outer["ciphertext"] as? String,
        let nonceBytes = Base64URL.decode(nonceText),
        let combined = Base64URL.decode(cipherText)
    else { throw TestError() }
    #expect(outer["v"] as? Int == 1)
    let sealed = try AES.GCM.SealedBox(
        nonce: AES.GCM.Nonce(data: nonceBytes),
        ciphertext: combined.dropLast(16),
        tag: combined.suffix(16)
    )
    let aad = Data("telemetry:v1:\(kid):POST:/v1/ingest".utf8)
    let clear = try AES.GCM.open(
        sealed, using: SymmetricKey(data: Base64URL.decode(vectorKey)!), authenticating: aad)
    guard let json = try JSONSerialization.jsonObject(with: clear) as? [String: Any] else {
        throw TestError()
    }
    return SentBatch(keyID: kid, json: json)
}

func batches(of transport: FakeTransport) async throws -> [SentBatch] {
    try await transport.bodies.map { try open($0) }
}

/// Polls an actor-observable condition. The condition is deterministic; the limit only bounds a broken run.
func waitUntil(_ condition: @escaping @Sendable () async -> Bool) async -> Bool {
    for _ in 0..<2000 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

struct ClientHarness {
    let clock = TestClock()
    let ids = IDSource()
    let issues = IssueLog()
    let storage: MemoryStorage
    let transport: FakeTransport
    let client: TelemetryClient

    init(
        limits: TelemetryLimits = TelemetryLimits(),
        storage: MemoryStorage = MemoryStorage(),
        transport: FakeTransport = FakeTransport(),
        clock sharedClock: TestClock? = nil,
        ids sharedIDs: IDSource? = nil,
        jitter: (@Sendable (Double) -> Double)? = nil,
        sleep: (@Sendable (TimeInterval) async throws -> Void)? = nil,
        autoFlush: Bool = false
    ) {
        let clock = sharedClock ?? self.clock
        let ids = sharedIDs ?? self.ids
        let issues = self.issues
        self.storage = storage
        self.transport = transport
        var services = TelemetryServices()
        services.now = { clock.now }
        services.makeID = { ids.next() }
        services.jitter = jitter ?? { _ in 0 }
        services.sleep = sleep ?? { _ in try await Task.sleep(for: .seconds(3600)) }
        services.report = { issues.add($0) }
        client = TelemetryClient(
            configuration: testConfiguration(),
            app: "com.streamentry.linepay",
            metadata: TelemetryMetadata(
                version: "1.2.3", os: "18.1", device: "phone", locale: "en",
                sdkVersion: "swift-test"),
            storage: storage,
            transport: transport,
            services: services,
            limits: limits,
            autoFlush: autoFlush
        )
    }
}

/// The service accepts only lowercase random (version 4) UUIDs.
func isV4UUID(_ text: String) -> Bool {
    text.wholeMatch(of: /[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}/)
        != nil
}
