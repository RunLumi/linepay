package com.streamentry.linepay.telemetry

import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/**
 * The telemetry state machine: consent, identity, sessions, a bounded queue and encrypted sends.
 *
 * Every method is best effort and never throws to the caller. State changes take a short lock; the
 * network request runs outside it on a scheduler thread, so app code never waits on the network.
 * When disabled, every method returns without doing anything. The client can emit only the five
 * lifecycle events in [TelemetryEvents]; there is no way to hand it an event name or a property.
 */
class TelemetryClient(
    private val configuration: TelemetryConfiguration,
    private val app: String,
    private val metadata: TelemetryMetadata,
    private val storage: TelemetryStorage,
    private val transport: TelemetryTransport,
    private val scheduler: TelemetryScheduler,
    private val services: TelemetryServices = TelemetryServices(),
    private val limits: TelemetryLimits = TelemetryLimits(),
    private val heartbeatSeconds: Double = 60.0,
) {
    private class Job(val generation: Int, val batch: List<TelemetryEvent>, val body: ByteArray)

    private val lock = Any()
    private var enabled = false
    private var state = TelemetryState()
    private var sessionId: String? = null
    private var activeDay: Long? = null
    private var generation = 0
    private var losses = 0
    private var failures = 0
    private var retryAtMillis: Long? = null
    private var flushing = false
    private var timer: Cancellable? = null
    private var heartbeatTimer: Cancellable? = null

    /** Serialized size of each queued event by id, so bounding the queue does not re-encode it every time. */
    private var sizeCache: Map<String, Int> = emptyMap()

    /** The delay chosen for the next flush, null when none is scheduled. Exposed for tests. */
    var scheduledDelay: Double? = null
        private set

    val isEnabled: Boolean get() = synchronized(lock) { enabled }
    val pendingLosses: Int get() = synchronized(lock) { losses }
    fun queuedEvents(): List<TelemetryEvent> = synchronized(lock) { state.queue }
    fun installId(): String? = synchronized(lock) { state.installId }

    // Consent

    /**
     * Turning on restores any saved state, creates an install id if there is none and queues `first_open`.
     * Turning off cancels the in-flight request and the timers and erases the queue and identity. Calling it
     * with `false` always wipes storage, so a crash mid opt-out cannot leave data behind.
     */
    fun setEnabled(value: Boolean) {
        synchronized(lock) {
            if (value) {
                if (enabled) return
                enabled = true
                state = storage.load()
                val now = services.now()
                if (state.installId == null) {
                    state = state.copy(installId = services.makeId())
                    enqueue(TelemetryEvents.FIRST_OPEN, emptyMap(), now, null)
                }
                recoverOpenSession()
                persist(now)
                scheduleIfNeeded()
            } else {
                generation += 1
                enabled = false
                flushing = false
                timer?.cancel()
                timer = null
                heartbeatTimer?.cancel()
                heartbeatTimer = null
                scheduledDelay = null
                state = TelemetryState()
                sizeCache = emptyMap()
                sessionId = null
                activeDay = null
                losses = 0
                failures = 0
                retryAtMillis = null
                transport.cancel()
                runCatching { storage.clear() }
            }
        }
    }

    // Lifecycle

    /** The app came to the front: starts a session. */
    fun foreground() {
        synchronized(lock) {
            if (!enabled || sessionId != null) return
            val now = services.now()
            val id = services.makeId()
            sessionId = id
            activeDay = utcDay(now)
            state = state.copy(openSession = OpenSession(id, now, now))
            enqueue(TelemetryEvents.SESSION_START, emptyMap(), now, id)
            persist(now)
            scheduleIfNeeded()
            scheduleHeartbeat(id)
        }
    }

    /** Call about once a minute while active. Emits `active_day` once when the UTC date changes under a running session. */
    fun heartbeat() {
        synchronized(lock) {
            val id = sessionId
            if (!enabled || id == null) return
            val now = services.now()
            state.openSession?.let { state = state.copy(openSession = it.copy(lastActiveAt = now)) }
            val today = utcDay(now)
            if (today != activeDay) {
                activeDay = today
                enqueue(TelemetryEvents.ACTIVE_DAY, emptyMap(), now, id)
            }
            persist(now)
            scheduleIfNeeded()
        }
    }

    /** The app left the front: ends the session and asks the scheduler to send. */
    fun background() {
        synchronized(lock) {
            val id = sessionId
            val open = state.openSession
            if (!enabled || id == null || open == null) return
            val now = services.now()
            val seconds = max(0L, Math.round((now - open.startedAt) / 1000.0))
            sessionId = null
            activeDay = null
            heartbeatTimer?.cancel()
            heartbeatTimer = null
            state = state.copy(openSession = null)
            enqueue(TelemetryEvents.SESSION_END, mapOf(TelemetryEvents.DURATION_SECONDS to seconds), now, id)
            persist(now)
        }
        scheduler.execute { flush() }
    }

    // Sending

    /** Sends at most one batch. Concurrent callers do not start a second request. */
    fun flush() {
        val job = synchronized(lock) { prepareFlush() } ?: return
        val response = try {
            transport.send(job.body, configuration.endpoint)
        } catch (_: Exception) {
            null
        }
        synchronized(lock) { finishFlush(job, response) }
    }

    private fun prepareFlush(): Job? {
        if (!enabled || state.queue.isEmpty() || flushing) return null
        val now = services.now()
        retryAtMillis?.let {
            if (now < it) {
                schedule(0.0, replacing = true)
                return null
            }
        }
        timer?.cancel()
        timer = null
        scheduledDelay = null
        flushing = true
        prune(now)
        emitLossEvent(now)
        val batch = state.queue.take(limits.maxBatchEvents).toMutableList()
        val body = encrypt(batch)
        if (body == null) {
            flushing = false
            persist(now)
            if (state.queue.isNotEmpty()) schedule(NEXT_BATCH_DELAY, replacing = true)
            return null
        }
        return Job(generation, batch.toList(), body)
    }

    private fun finishFlush(job: Job, response: TelemetryResponse?) {
        if (!enabled || job.generation != generation) return
        flushing = false
        if (response == null) {
            services.report(TelemetryIssue.NetworkFailed)
            backoff()
        } else {
            handle(response, job.batch)
        }
        persist(services.now())
        if (state.queue.isNotEmpty()) schedule(NEXT_BATCH_DELAY, replacing = true)
    }

    /** Shortens the batch until the encoded clear text fits, then seals it. A single event that cannot fit is dropped. */
    private fun encrypt(batch: MutableList<TelemetryEvent>): ByteArray? {
        fun clearText(events: List<TelemetryEvent>) = TelemetryCodec.batchBytes(app, configuration.environment.wireName, metadata, events)
        var clear = clearText(batch)
        while (clear.size > limits.maxPlaintextBytes && batch.size > 1) {
            batch.removeAt(batch.size - 1)
            clear = clearText(batch)
        }
        if (clear.size > limits.maxPlaintextBytes) {
            batch.firstOrNull()?.let { first ->
                state = state.copy(queue = state.queue.filterNot { it.id == first.id })
                losses += 1
                services.report(TelemetryIssue.EventTooLarge)
            }
            return null
        }
        return try {
            TelemetryEnvelope.seal(clear, configuration)
        } catch (_: Exception) {
            // The same bytes would fail again, so drop the batch instead of retrying it forever.
            remove(batch)
            losses += batch.size
            services.report(TelemetryIssue.EncryptionFailed)
            null
        }
    }

    private fun handle(response: TelemetryResponse, batch: List<TelemetryEvent>) {
        when (response.status) {
            202 -> {
                remove(batch)
                losses += min(batch.size, max(0, response.rejected ?: 0))
                failures = 0
                retryAtMillis = null
            }
            // A permanent error for this batch: retrying the same bytes cannot succeed.
            400, 413, 415 -> {
                remove(batch)
                losses += batch.size
                failures = 0
                retryAtMillis = null
                services.report(TelemetryIssue.ServerRejected(response.status))
            }
            429 -> {
                val seconds = (response.retryAfterSeconds ?: DEFAULT_RETRY_AFTER).coerceIn(1.0, MAX_RETRY_AFTER)
                retryAtMillis = services.now() + ((seconds + services.jitter(min(30.0, seconds * 0.1))) * 1000).toLong()
            }
            else -> {
                services.report(TelemetryIssue.ServerUnavailable(response.status))
                backoff()
            }
        }
    }

    private fun backoff() {
        failures += 1
        val delay = min(MAX_BACKOFF, 2.0.pow(min(failures, 12)))
        retryAtMillis = services.now() + ((delay + services.jitter(1.0)) * 1000).toLong()
    }

    // Queue

    private fun enqueue(name: String, props: Map<String, Long>, at: Long, session: String?) {
        val install = state.installId ?: return
        val event = TelemetryEvent(services.makeId(), install, session, name, at, props)
        state = state.copy(queue = state.queue + event)
    }

    private fun remove(batch: List<TelemetryEvent>) {
        val ids = batch.mapTo(HashSet()) { it.id }
        state = state.copy(queue = state.queue.filterNot { it.id in ids })
    }

    /** Reports dropped events once, as a single event. Makes room for it first, and counts that eviction too. */
    private fun emitLossEvent(now: Long) {
        if (losses <= 0) return
        if (state.queue.size >= limits.maxQueueEvents && state.queue.isNotEmpty()) {
            state = state.copy(queue = state.queue.drop(1))
            losses += 1
        }
        val count = losses
        losses = 0
        enqueue(TelemetryEvents.QUEUE_LOSS, mapOf(TelemetryEvents.DROPPED_COUNT to count.toLong()), now, sessionId)
    }

    /** Enforces age, count and size bounds, oldest first, and counts what it drops. */
    private fun prune(now: Long) {
        val before = state.queue.size
        val cutoff = now - limits.maxEventAgeMillis
        var queue = state.queue.filter { it.occurredAt >= cutoff }
        if (queue.size > limits.maxQueueEvents) queue = queue.drop(queue.size - limits.maxQueueEvents)
        // The serialized queue is `[e1,e2,...]`: the sum of the events, one comma between each, two brackets.
        val sizes = queue.map { sizeCache[it.id] ?: TelemetryCodec.eventSize(it) }
        var total = sizes.sum() + max(0, sizes.size - 1) + 2
        var drop = 0
        while (total > limits.maxQueueBytes && drop < sizes.size) {
            total -= sizes[drop] + 1
            drop += 1
        }
        if (drop > 0) queue = queue.drop(drop)
        sizeCache = queue.zip(sizes.drop(drop)).associate { (event, size) -> event.id to size }
        state = state.copy(queue = queue)
        losses += before - queue.size
    }

    private fun persist(now: Long) {
        prune(now)
        try {
            storage.save(state)
        } catch (_: Exception) {
            services.report(TelemetryIssue.StorageWriteFailed)
        }
    }

    /** A session left open by a process that never reached `background()` ends at its last heartbeat. */
    private fun recoverOpenSession() {
        val open = state.openSession ?: return
        state = state.copy(openSession = null)
        val seconds = max(0L, Math.round((open.lastActiveAt - open.startedAt) / 1000.0))
        enqueue(TelemetryEvents.SESSION_END, mapOf(TelemetryEvents.DURATION_SECONDS to seconds), open.lastActiveAt, open.id)
    }

    // Scheduling

    private fun scheduleIfNeeded() {
        if (scheduledDelay != null || state.queue.isEmpty()) return
        schedule(FIRST_DELAY, replacing = false)
    }

    private fun schedule(base: Double, replacing: Boolean) {
        if (!enabled || state.queue.isEmpty()) return
        if (!replacing && scheduledDelay != null) return
        val retryWait = retryAtMillis?.let { (it - services.now()) / 1000.0 } ?: 0.0
        val wait = max(base + services.jitter(2.0), retryWait)
        scheduledDelay = wait
        timer?.cancel()
        val current = generation
        timer = scheduler.schedule(wait) { timerFired(current) }
    }

    private fun timerFired(expected: Int) {
        synchronized(lock) {
            if (!enabled || expected != generation) return
            timer = null
            scheduledDelay = null
        }
        flush()
    }

    private fun scheduleHeartbeat(forSession: String) {
        heartbeatTimer?.cancel()
        heartbeatTimer = scheduler.schedule(heartbeatSeconds) {
            val running = synchronized(lock) {
                heartbeatTimer = null
                enabled && sessionId == forSession
            }
            if (running) {
                heartbeat()
                synchronized(lock) { if (enabled && sessionId == forSession) scheduleHeartbeat(forSession) }
            }
        }
    }

    private companion object {
        const val FIRST_DELAY = 3.0
        const val NEXT_BATCH_DELAY = 1.0
        const val MAX_BACKOFF = 3_600.0
        const val DEFAULT_RETRY_AFTER = 60.0
        const val MAX_RETRY_AFTER = 86_400.0

        /** Whole days since the epoch, in UTC. */
        fun utcDay(millis: Long): Long = Math.floorDiv(millis, 86_400_000L)
    }
}
