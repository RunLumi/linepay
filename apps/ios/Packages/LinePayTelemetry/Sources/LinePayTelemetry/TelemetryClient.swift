import Foundation
import os

/// Everything the client needs from the outside world, so tests can control time, ids, delays and failures.
struct TelemetryServices: Sendable {
    var now: @Sendable () -> Date = { Date() }
    /// Lowercase random v4 UUID.
    var makeID: @Sendable () -> String = { UUID().uuidString.lowercased() }
    /// A random delay in `0...maximum` seconds.
    var jitter: @Sendable (Double) -> Double = { Double.random(in: 0...$0) }
    var sleep: @Sendable (TimeInterval) async throws -> Void = {
        try await Task.sleep(for: .seconds($0))
    }
    var report: @Sendable (TelemetryIssue) -> Void = { issue in
        Logger(subsystem: "com.streamentry.linepay.telemetry", category: "client").debug(
            "telemetry issue: \(String(describing: issue), privacy: .public)")
    }
}

/// The telemetry state machine: consent, identity, sessions, a bounded queue and encrypted sends.
///
/// Every method is best effort and never throws to the caller. Nothing here is awaited by app logic:
/// callers fire it from a `Task` and move on. When disabled, every method returns without doing anything.
actor TelemetryClient {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    private static let firstDelay: TimeInterval = 3
    private static let nextBatchDelay: TimeInterval = 1
    private static let maxBackoff: TimeInterval = 3_600
    private static let defaultRetryAfter: TimeInterval = 60
    private static let maxRetryAfter: TimeInterval = 86_400

    private let configuration: TelemetryConfiguration
    private let app: String
    private let metadata: TelemetryMetadata
    private let storage: any TelemetryStorage
    private let transport: any TelemetryTransport
    private let services: TelemetryServices
    private let limits: TelemetryLimits
    private let autoFlush: Bool

    private var enabled = false
    private var state = TelemetryState()
    private var sessionID: String?
    private var activeDay: Int?
    private var generation = 0
    private var losses = 0
    private var failures = 0
    private var retryAt: Date?
    private var flushTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?
    /// Serialized size of each queued event by id, so bounding the queue does not re-encode it on every change.
    private var sizeCache: [String: Int] = [:]

    /// The delay chosen for the next flush, nil when none is scheduled. Exposed for tests.
    private(set) var scheduledDelay: TimeInterval?

    init(
        configuration: TelemetryConfiguration,
        app: String,
        metadata: TelemetryMetadata,
        storage: any TelemetryStorage,
        transport: any TelemetryTransport,
        services: TelemetryServices = TelemetryServices(),
        limits: TelemetryLimits = TelemetryLimits(),
        autoFlush: Bool = true
    ) {
        self.configuration = configuration
        self.app = app
        self.metadata = metadata
        self.storage = storage
        self.transport = transport
        self.services = services
        self.limits = limits
        self.autoFlush = autoFlush
    }

    var isEnabled: Bool { enabled }
    var pendingLosses: Int { losses }
    func queuedEvents() -> [TelemetryEvent] { state.queue }

    /// Shown only through an explicit user privacy action. Never log it or send it to support automatically.
    func installationIDForPrivacy() -> String? { state.installID }

    // MARK: Consent

    /// Turning on restores any saved state, creates an install id if there is none and queues `first_open`.
    /// Turning off cancels the in-flight request and the timer and erases the queue and identity.
    /// Calling it with `false` always wipes storage, so a crash mid opt-out cannot leave data behind.
    func setEnabled(_ value: Bool) {
        if value {
            guard !enabled else { return }
            enabled = true
            state = storage.load()
            let now = services.now()
            if state.installID == nil {
                state.installID = services.makeID()
                enqueue(.firstOpen, at: now, session: nil)
            }
            recoverOpenSession(now: now)
            persist(now: now)
            scheduleIfNeeded()
        } else {
            generation += 1
            enabled = false
            flushTask?.cancel()
            flushTask = nil
            timerTask?.cancel()
            timerTask = nil
            scheduledDelay = nil
            state = TelemetryState()
            sizeCache = [:]
            sessionID = nil
            activeDay = nil
            losses = 0
            failures = 0
            retryAt = nil
            storage.clear()
        }
    }

    // MARK: Lifecycle

    /// The app came to the front: starts a session.
    func foreground() {
        guard enabled, sessionID == nil else { return }
        let now = services.now()
        let id = services.makeID()
        sessionID = id
        activeDay = Self.utcDay(now)
        state.openSession = TelemetryState.OpenSession(
            id: id, startedAt: Self.milliseconds(now), lastActiveAt: Self.milliseconds(now))
        enqueue(.sessionStart, at: now, session: id)
        persist(now: now)
        scheduleIfNeeded()
    }

    /// Call periodically while active. Emits `active_day` once when the UTC date changes under a running session.
    func heartbeat() {
        guard enabled, sessionID != nil else { return }
        let now = services.now()
        state.openSession?.lastActiveAt = Self.milliseconds(now)
        let today = Self.utcDay(now)
        if today != activeDay {
            activeDay = today
            enqueue(.activeDay, at: now, session: sessionID)
        }
        persist(now: now)
        scheduleIfNeeded()
    }

    /// The app left the front or is quitting: ends the session and tries to send.
    func background() async {
        guard enabled, let id = sessionID, let open = state.openSession else { return }
        let now = services.now()
        let seconds = max(
            0, Int((now.timeIntervalSince1970 - Double(open.startedAt) / 1000).rounded()))
        sessionID = nil
        activeDay = nil
        state.openSession = nil
        enqueue(.sessionEnd, props: [.durationSeconds: seconds], at: now, session: id)
        persist(now: now)
        await flush()
    }

    /// Queues a fixed lifecycle event without a session, so tests can fill the queue without a
    /// clock walk. Internal on purpose: the app module cannot call it, and it cannot carry text.
    func appendForTesting(_ name: TelemetryEventName, props: [TelemetryProperty: Int] = [:]) {
        guard enabled, state.installID != nil else { return }
        let now = services.now()
        enqueue(name, props: props, at: now, session: sessionID)
        persist(now: now)
        scheduleIfNeeded()
    }

    // MARK: Sending

    /// Sends at most one batch. Concurrent callers share the request already in flight.
    func flush() async {
        guard enabled, !state.queue.isEmpty, flushTask == nil else { return }
        if let retryAt, services.now() < retryAt {
            schedule(base: 0, replacing: true)
            return
        }
        timerTask?.cancel()
        timerTask = nil
        scheduledDelay = nil
        let current = generation
        let task = Task(priority: .utility) { await self.flushOnce(generation: current) }
        flushTask = task
        await task.value
        if generation == current { flushTask = nil }
    }

    private func isCurrent(_ value: Int) -> Bool {
        enabled && value == generation && !Task.isCancelled
    }

    private func flushOnce(generation current: Int) async {
        let now = services.now()
        prune(now: now)
        emitLossEvent(now: now)
        // Never empty: flush() checked the queue, and anything pruned above was counted and is reported as a loss event.
        var batch = Array(state.queue.prefix(limits.maxBatchEvents))
        guard let body = encrypt(&batch) else {
            persist(now: now)
            return
        }
        guard isCurrent(current) else { return }
        do {
            let response = try await transport.send(body, to: configuration.endpoint)
            guard isCurrent(current) else { return }
            handle(response, for: batch)
        } catch {
            guard isCurrent(current) else { return }
            services.report(.networkFailed)
            backoff()
        }
        persist(now: services.now())
        if !state.queue.isEmpty { schedule(base: Self.nextBatchDelay, replacing: true) }
    }

    /// Shortens the batch until the encoded clear text fits, then seals it. A single event that cannot fit is dropped.
    private func encrypt(_ batch: inout [TelemetryEvent]) -> Data? {
        func clearText(_ events: [TelemetryEvent]) -> Data? {
            let body = TelemetryBatch(
                app: app, environment: configuration.environment.rawValue, metadata: metadata,
                events: events)
            return try? Self.encoder.encode(body)
        }
        var clear = clearText(batch)
        while let data = clear, data.count > limits.maxPlaintextBytes, batch.count > 1 {
            batch.removeLast()
            clear = clearText(batch)
        }
        guard let clear, clear.count <= limits.maxPlaintextBytes else {
            if let first = batch.first {
                state.queue.removeAll { $0.id == first.id }
                losses += 1
                services.report(.eventTooLarge)
            }
            return nil
        }
        do {
            return try TelemetryEnvelope.seal(clear, using: configuration)
        } catch {
            // The same bytes would fail again, so drop the batch instead of retrying it forever.
            remove(batch)
            losses += batch.count
            services.report(.encryptionFailed)
            return nil
        }
    }

    private func handle(_ response: TelemetryResponse, for batch: [TelemetryEvent]) {
        switch response.status {
        case 202:
            remove(batch)
            losses += min(batch.count, max(0, response.rejected ?? 0))
            failures = 0
            retryAt = nil
        case 400, 413, 415:
            // A permanent error for this batch: retrying the same bytes cannot succeed.
            remove(batch)
            losses += batch.count
            failures = 0
            retryAt = nil
            services.report(.serverRejected(status: response.status))
        case 429:
            let seconds = min(
                max(response.retryAfter ?? Self.defaultRetryAfter, 1), Self.maxRetryAfter)
            retryAt = services.now().addingTimeInterval(
                seconds + services.jitter(min(30, seconds * 0.1)))
        default:
            services.report(.serverUnavailable(status: response.status))
            backoff()
        }
    }

    private func backoff() {
        failures += 1
        let delay = min(Self.maxBackoff, pow(2, Double(min(failures, 12))))
        retryAt = services.now().addingTimeInterval(delay + services.jitter(1))
    }

    // MARK: Queue

    private func enqueue(
        _ name: TelemetryEventName, props: [TelemetryProperty: Int] = [:], at date: Date,
        session: String?
    ) {
        guard let install = state.installID else { return }
        state.queue.append(
            TelemetryEvent(
                id: services.makeID(), installID: install, sessionID: session, name: name.rawValue,
                occurredAt: Self.milliseconds(date),
                props: Dictionary(uniqueKeysWithValues: props.map { ($0.key.rawValue, $0.value) })
            ))
    }

    private func remove(_ batch: [TelemetryEvent]) {
        let ids = Set(batch.map(\.id))
        state.queue.removeAll { ids.contains($0.id) }
    }

    /// Reports dropped events once, as a single event. Makes room for it first, and counts that eviction too.
    private func emitLossEvent(now: Date) {
        guard losses > 0 else { return }
        if state.queue.count >= limits.maxQueueEvents, !state.queue.isEmpty {
            state.queue.removeFirst()
            losses += 1
        }
        let count = losses
        losses = 0
        enqueue(.queueLoss, props: [.droppedCount: count], at: now, session: sessionID)
    }

    /// Enforces age, count and size bounds, oldest first, and counts what it drops.
    private func prune(now: Date) {
        let before = state.queue.count
        let cutoff = Self.milliseconds(now.addingTimeInterval(-limits.maxEventAge))
        state.queue.removeAll { $0.occurredAt < cutoff }
        if state.queue.count > limits.maxQueueEvents {
            state.queue.removeFirst(state.queue.count - limits.maxQueueEvents)
        }
        // The serialized queue is `[e1,e2,...]`: the sum of the events, one comma between each, two brackets.
        var sizes = state.queue.map {
            sizeCache[$0.id] ?? ((try? Self.encoder.encode($0).count) ?? 0)
        }
        var total = sizes.reduce(0, +) + max(0, sizes.count - 1) + 2
        var drop = 0
        while total > limits.maxQueueBytes, drop < sizes.count {
            total -= sizes[drop] + 1
            drop += 1
        }
        if drop > 0 {
            state.queue.removeFirst(drop)
            sizes.removeFirst(drop)
        }
        sizeCache = Dictionary(
            zip(state.queue.map(\.id), sizes), uniquingKeysWith: { first, _ in first })
        losses += before - state.queue.count
    }

    private func persist(now: Date) {
        prune(now: now)
        do {
            try storage.save(state)
        } catch {
            services.report(.storageWriteFailed)
        }
    }

    /// A session left open by a process that never reached `background()` ends at its last heartbeat.
    private func recoverOpenSession(now: Date) {
        guard let open = state.openSession else { return }
        state.openSession = nil
        let seconds = max(0, Int((Double(open.lastActiveAt - open.startedAt) / 1000).rounded()))
        enqueue(
            .sessionEnd, props: [.durationSeconds: seconds],
            at: Date(timeIntervalSince1970: Double(open.lastActiveAt) / 1000), session: open.id
        )
    }

    // MARK: Scheduling

    private func scheduleIfNeeded() {
        guard scheduledDelay == nil, !state.queue.isEmpty else { return }
        schedule(base: Self.firstDelay, replacing: false)
    }

    private func schedule(base: TimeInterval, replacing: Bool) {
        guard enabled, !state.queue.isEmpty else { return }
        if !replacing, scheduledDelay != nil { return }
        let wait = max(
            base + services.jitter(2), retryAt.map { $0.timeIntervalSince(services.now()) } ?? 0)
        scheduledDelay = wait
        timerTask?.cancel()
        timerTask = nil
        guard autoFlush else { return }
        let sleep = services.sleep
        timerTask = Task(priority: .utility) {
            do { try await sleep(wait) } catch { return }
            await self.timerFired()
        }
    }

    private func timerFired() async {
        timerTask = nil
        scheduledDelay = nil
        await flush()
    }

    // MARK: Time

    private static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    /// Whole days since the epoch, in UTC.
    private static func utcDay(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
    }
}
