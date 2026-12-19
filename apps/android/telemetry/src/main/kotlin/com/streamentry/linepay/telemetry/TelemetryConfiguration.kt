package com.streamentry.linepay.telemetry

import java.util.Base64

/** Base64url without padding, as the telemetry wire format requires. */
internal object Base64Url {
    fun encode(bytes: ByteArray): String = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)

    /** Returns null for empty input, standard-alphabet characters, whitespace or an impossible length. */
    fun decode(text: String): ByteArray? {
        val stripped = text.removeSuffix("=").removeSuffix("=")
        if (stripped.isEmpty() || stripped.length % 4 == 1) return null
        if (!stripped.all { it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' || it == '-' || it == '_' }) return null
        return try {
            Base64.getUrlDecoder().decode(stripped)
        } catch (_: IllegalArgumentException) {
            null
        }
    }
}

enum class TelemetryEnvironment(val wireName: String) {
    PRODUCTION("production"),
    DEVELOPMENT("development"),
}

/**
 * Endpoint, ingestion key and key id, injected at build time and never committed.
 *
 * The key is the shared ingestion key, not an admin credential. It ships in every build, so it cannot
 * prove an event is genuine. Anything that cannot be validated yields null, and a build without a valid
 * configuration has no telemetry at all.
 */
class TelemetryConfiguration private constructor(
    /** The full `https://host/v1/ingest` URL. */
    val endpoint: String,
    internal val keyBytes: ByteArray,
    val keyId: String,
    val environment: TelemetryEnvironment,
) {
    val host: String get() = endpoint.removePrefix("https://").substringBefore('/')

    override fun toString(): String = "TelemetryConfiguration(host=$host, keyId=$keyId, key=<redacted>, environment=${environment.wireName})"

    companion object {
        private val HOST = Regex("[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+")
        private val KEY_ID = Regex("[A-Za-z0-9_-]{1,32}")
        private const val KEY_BYTES = 32

        /**
         * [endpoint] may be a bare host, an `https://` origin or the full ingest URL. Plain http, ports,
         * credentials, queries and other paths are rejected.
         */
        fun create(endpoint: String, key: String, keyId: String, environment: TelemetryEnvironment): TelemetryConfiguration? {
            val url = ingestUrl(endpoint) ?: return null
            val bytes = Base64Url.decode(key.trim())?.takeIf { it.size == KEY_BYTES } ?: return null
            val id = keyId.trim().takeIf { KEY_ID.matches(it) } ?: return null
            return TelemetryConfiguration(url, bytes, id, environment)
        }

        private fun ingestUrl(text: String): String? {
            val trimmed = text.trim()
            if (trimmed.isEmpty()) return null
            val rest = if (trimmed.contains("://")) {
                if (!trimmed.startsWith("https://", ignoreCase = true)) return null
                trimmed.substring("https://".length)
            } else {
                if (trimmed.contains(":/")) return null
                trimmed
            }
            val host = rest.substringBefore('/')
            val path = rest.substring(host.length).trimEnd('/')
            if (path != "" && path != "/v1/ingest") return null
            if (!HOST.matches(host)) return null
            return "https://${host.lowercase()}/v1/ingest"
        }
    }
}
