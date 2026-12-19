package com.streamentry.linepay.telemetry

import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URI
import java.time.Instant
import java.time.format.DateTimeFormatter
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.ScheduledThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/** Two daemon threads: one can wait on the network while the other runs a timer. Nothing here uses the main thread. */
class ExecutorTelemetryScheduler : TelemetryScheduler {
    private val executor = ScheduledThreadPoolExecutor(2) { runnable ->
        Thread(runnable, "linepay-telemetry").apply { isDaemon = true; priority = Thread.MIN_PRIORITY }
    }.apply { removeOnCancelPolicy = true }

    override fun schedule(delaySeconds: Double, task: Runnable): Cancellable {
        val future: ScheduledFuture<*> = executor.schedule(task, (delaySeconds * 1000).toLong(), TimeUnit.MILLISECONDS)
        return Cancellable { future.cancel(false) }
    }

    override fun execute(task: Runnable) {
        executor.execute(task)
    }
}

/**
 * A plain `HttpURLConnection` POST: no cookies, no cache, no redirects, short timeouts. HTTPS only, because
 * [TelemetryConfiguration] never produces another scheme. Cancelling disconnects the request in flight.
 */
class HttpUrlConnectionTransport(
    private val connectTimeoutMillis: Int = 10_000,
    private val readTimeoutMillis: Int = 10_000,
    private val now: () -> Long = System::currentTimeMillis,
) : TelemetryTransport {
    private val current = AtomicReference<HttpURLConnection?>(null)

    override fun send(body: ByteArray, endpoint: String): TelemetryResponse {
        val connection = URI(endpoint).toURL().openConnection() as HttpURLConnection
        current.set(connection)
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = connectTimeoutMillis
            connection.readTimeout = readTimeoutMillis
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.setFixedLengthStreamingMode(body.size)
            connection.outputStream.use { it.write(body) }
            val status = connection.responseCode
            val retryAfter = retryAfterSeconds(connection.getHeaderField("Retry-After"), now())
            val rejected = if (status == 202) rejectedCount(connection.inputStream.use { readLimited(it) }) else null
            return TelemetryResponse(status, retryAfter, rejected)
        } finally {
            current.compareAndSet(connection, null)
            connection.disconnect()
        }
    }

    override fun cancel() {
        current.getAndSet(null)?.disconnect()
    }

    internal companion object {
        private const val MAX_RESPONSE_BYTES = 4096
        private val REJECTED = Regex("\"rejected\"\\s*:\\s*(\\d{1,9})")

        /** Delta-seconds or an HTTP date. Anything else, or a past date, is ignored. */
        fun retryAfterSeconds(header: String?, nowMillis: Long): Double? {
            val text = header?.trim()?.takeIf { it.isNotEmpty() } ?: return null
            text.toDoubleOrNull()?.let { return if (it > 0) it else null }
            val date = try {
                Instant.from(DateTimeFormatter.RFC_1123_DATE_TIME.parse(text))
            } catch (_: RuntimeException) {
                return null
            }
            val seconds = (date.toEpochMilli() - nowMillis) / 1000.0
            return if (seconds > 0) seconds else null
        }

        fun rejectedCount(body: ByteArray): Int? = REJECTED.find(String(body, Charsets.UTF_8))?.groupValues?.get(1)?.toIntOrNull()

        private fun readLimited(stream: java.io.InputStream): ByteArray {
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(512)
            while (out.size() < MAX_RESPONSE_BYTES) {
                val read = stream.read(buffer)
                if (read < 0) break
                out.write(buffer, 0, read)
            }
            return out.toByteArray()
        }
    }
}

/**
 * Turns "started" and "stopped" counts from activities into app-level foreground and background.
 * A stop caused by a configuration change (rotation) is not a background, because the activity starts again at once.
 */
class ForegroundTracker(private val onForeground: () -> Unit, private val onBackground: () -> Unit) {
    private var started = 0

    @get:Synchronized
    val isForeground: Boolean get() = started > 0

    fun activityStarted() {
        val first = synchronized(this) { started += 1; started == 1 }
        if (first) onForeground()
    }

    fun activityStopped(changingConfigurations: Boolean) {
        val last = synchronized(this) {
            if (started == 0) {
                false
            } else {
                started -= 1
                started == 0
            }
        }
        if (last && !changingConfigurations) onBackground()
    }
}
