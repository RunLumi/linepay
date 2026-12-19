package com.streamentry.linepay.telemetry

/** The only event names this app ever sends. There is deliberately no general `track` call (ADR 0037). */
object TelemetryEvents {
    const val FIRST_OPEN = "first_open"
    const val SESSION_START = "session_start"
    const val SESSION_END = "session_end"
    const val ACTIVE_DAY = "active_day"
    const val QUEUE_LOSS = "telemetry_queue_loss"

    internal const val DURATION_SECONDS = "duration_seconds"
    internal const val DROPPED_COUNT = "dropped_count"

    val all: Set<String> = setOf(FIRST_OPEN, SESSION_START, SESSION_END, ACTIVE_DAY, QUEUE_LOSS)
}

/** One queued event. Only these fields ever leave the app per event. Properties are integers only. */
data class TelemetryEvent(
    val id: String,
    val installId: String,
    val sessionId: String?,
    val name: String,
    /** UTC epoch milliseconds. */
    val occurredAt: Long,
    val props: Map<String, Long> = emptyMap(),
)

/** A session that has started and not yet been closed by `background()`. */
data class OpenSession(val id: String, val startedAt: Long, val lastActiveAt: Long)

/** Everything persisted between launches for one app and environment. */
data class TelemetryState(
    val installId: String? = null,
    val queue: List<TelemetryEvent> = emptyList(),
    val openSession: OpenSession? = null,
) {
    companion object {
        const val VERSION = 1
    }
}

/**
 * Coarse facts about the app and system. No hardware, advertising or account identifiers, and no
 * region: the language is the finest locale detail sent. The service derives a country itself.
 */
data class TelemetryMetadata(
    val version: String?,
    val os: String?,
    val device: String?,
    val locale: String?,
    val sdkVersion: String? = SDK_VERSION,
) {
    companion object {
        const val SDK_VERSION = "kotlin-linepay-1.0.0"
        private val CODE = Regex("[A-Za-z0-9][A-Za-z0-9_.-]{0,63}")
        private val LANGUAGE = Regex("[a-z]{2,3}")

        fun isCode(text: String): Boolean = CODE.matches(text)

        /** `major.minor` of an Android release string such as `14` or `13.0.1`, else an SDK-level label. */
        fun osLabel(release: String?, sdkInt: Int): String {
            val parts = release.orEmpty().split('.').take(2)
            val label = parts.joinToString(".")
            return if (parts.all { it.isNotEmpty() && it.all(Char::isDigit) } && isCode(label)) label else "sdk$sdkInt"
        }

        fun deviceClass(smallestScreenWidthDp: Int): String = if (smallestScreenWidthDp >= 600) "tablet" else "phone"

        /** The language subtag only, for example `pt` from `pt-BR`. Null when it is not 2 or 3 letters. */
        fun languageOnly(tag: String?): String? {
            val language = tag?.substringBefore('-')?.substringBefore('_')?.lowercase() ?: return null
            return language.takeIf { LANGUAGE.matches(it) }
        }

        /** Drops any field that is not in the service's identifier shape. */
        fun sanitized(version: String?, os: String?, device: String?, locale: String?): TelemetryMetadata =
            TelemetryMetadata(
                version = version?.takeIf(::isCode),
                os = os?.takeIf(::isCode),
                device = device?.takeIf(::isCode),
                locale = languageOnly(locale),
            )
    }
}

/** Reasons telemetry gave up on something. Never carries content, only the kind of failure. */
sealed class TelemetryIssue {
    data object StorageWriteFailed : TelemetryIssue()
    data object EncryptionFailed : TelemetryIssue()
    data object NetworkFailed : TelemetryIssue()
    data class ServerRejected(val status: Int) : TelemetryIssue()
    data class ServerUnavailable(val status: Int) : TelemetryIssue()
    data object EventTooLarge : TelemetryIssue()
}

data class TelemetryLimits(
    val maxQueueEvents: Int = 500,
    val maxQueueBytes: Int = 256 * 1024,
    val maxBatchEvents: Int = 25,
    val maxPlaintextBytes: Int = TelemetryEnvelope.MAX_PLAINTEXT_BYTES,
    /** The service rejects events older than seven days, so prune an hour early to absorb skew and delay. */
    val maxEventAgeMillis: Long = 7 * 86_400_000L - 3_600_000L,
)

class TelemetryResponse(
    val status: Int,
    /** Seconds from now, from a `Retry-After` header. */
    val retryAfterSeconds: Double? = null,
    /** How many events of an accepted batch the service refused. */
    val rejected: Int? = null,
)

interface TelemetryStorage {
    fun load(): TelemetryState
    fun save(state: TelemetryState)
    fun clear()
}

interface TelemetryTransport {
    /** Posts an already encrypted body. Throws on any network failure. [cancel] aborts a request in flight. */
    fun send(body: ByteArray, endpoint: String): TelemetryResponse
    fun cancel()
}

fun interface Cancellable {
    fun cancel()
}

interface TelemetryScheduler {
    /** Runs [task] once after [delaySeconds] on a background thread. */
    fun schedule(delaySeconds: Double, task: Runnable): Cancellable

    /** Runs [task] as soon as possible on a background thread. */
    fun execute(task: Runnable)
}

/** Everything the client needs from the outside world, so tests control time, ids, delays and failures. */
class TelemetryServices(
    val now: () -> Long = System::currentTimeMillis,
    /** Lowercase random v4 UUID. */
    val makeId: () -> String = { java.util.UUID.randomUUID().toString().lowercase() },
    /** A random delay in `0..maximum` seconds. */
    val jitter: (Double) -> Double = { maximum -> java.util.concurrent.ThreadLocalRandom.current().nextDouble() * maximum },
    val report: (TelemetryIssue) -> Unit = {},
)
