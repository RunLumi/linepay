package com.streamentry.linepay.telemetry

import com.google.gson.JsonArray
import com.google.gson.JsonObject
import com.google.gson.JsonParser

/** JSON for persisted state and for the clear-text batch. Built by hand so no field name depends on shrinking. */
internal object TelemetryCodec {
    fun eventJson(event: TelemetryEvent): JsonObject = JsonObject().apply {
        addProperty("id", event.id)
        addProperty("install_id", event.installId)
        event.sessionId?.let { addProperty("session_id", it) }
        addProperty("name", event.name)
        addProperty("occurred_at", event.occurredAt)
        add("props", JsonObject().also { props -> event.props.toSortedMap().forEach { (key, value) -> props.addProperty(key, value) } })
    }

    fun eventSize(event: TelemetryEvent): Int = eventJson(event).toString().toByteArray(Charsets.UTF_8).size

    /** The clear text that gets encrypted. */
    fun batchBytes(app: String, environment: String, metadata: TelemetryMetadata, events: List<TelemetryEvent>): ByteArray {
        val root = JsonObject()
        root.addProperty("app", app)
        root.addProperty("environment", environment)
        root.addProperty("platform", "android")
        metadata.version?.let { root.addProperty("version", it) }
        metadata.os?.let { root.addProperty("os", it) }
        metadata.device?.let { root.addProperty("device", it) }
        metadata.locale?.let { root.addProperty("locale", it) }
        metadata.sdkVersion?.let { root.addProperty("sdk_version", it) }
        root.add("events", JsonArray().also { array -> events.forEach { array.add(eventJson(it)) } })
        return root.toString().toByteArray(Charsets.UTF_8)
    }

    fun encodeState(state: TelemetryState): ByteArray {
        val root = JsonObject()
        root.addProperty("version", TelemetryState.VERSION)
        state.installId?.let { root.addProperty("install_id", it) }
        root.add("queue", JsonArray().also { array -> state.queue.forEach { array.add(eventJson(it)) } })
        state.openSession?.let { open ->
            root.add("open_session", JsonObject().apply {
                addProperty("id", open.id)
                addProperty("started_at", open.startedAt)
                addProperty("last_active_at", open.lastActiveAt)
            })
        }
        return root.toString().toByteArray(Charsets.UTF_8)
    }

    /** Returns null for anything unreadable or from another schema version. */
    fun decodeState(bytes: ByteArray): TelemetryState? = try {
        val root = JsonParser.parseString(String(bytes, Charsets.UTF_8)).asJsonObject
        if (root.get("version")?.asInt != TelemetryState.VERSION) {
            null
        } else {
            TelemetryState(
                installId = root.get("install_id")?.takeUnless { it.isJsonNull }?.asString,
                queue = root.getAsJsonArray("queue").map { decodeEvent(it.asJsonObject) },
                openSession = root.get("open_session")?.takeUnless { it.isJsonNull }?.asJsonObject?.let {
                    OpenSession(it.get("id").asString, it.get("started_at").asLong, it.get("last_active_at").asLong)
                },
            )
        }
    } catch (_: RuntimeException) {
        null
    }

    private fun decodeEvent(json: JsonObject): TelemetryEvent {
        val props = json.getAsJsonObject("props").entrySet().associate { it.key to it.value.asLong }
        val name = json.get("name").asString
        require(name in TelemetryEvents.all) { "unknown event" }
        return TelemetryEvent(
            id = json.get("id").asString,
            installId = json.get("install_id").asString,
            sessionId = json.get("session_id")?.takeUnless { it.isJsonNull }?.asString,
            name = name,
            occurredAt = json.get("occurred_at").asLong,
            props = props,
        )
    }
}
