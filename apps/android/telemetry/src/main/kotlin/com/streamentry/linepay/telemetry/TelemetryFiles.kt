package com.streamentry.linepay.telemetry

import java.io.File
import java.io.IOException
import java.nio.file.AtomicMoveNotSupportedException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/**
 * One JSON file in a private directory the caller chooses (the app passes its no-backup directory).
 * Writes go to a temporary file first and are moved into place, so a crash never leaves half a state.
 */
class FileTelemetryStorage(private val directory: File) : TelemetryStorage {
    private val file get() = File(directory, "state.json")
    private val temporary get() = File(directory, "state.json.tmp")

    override fun load(): TelemetryState {
        val bytes = try {
            if (!file.isFile) return TelemetryState()
            file.readBytes()
        } catch (_: IOException) {
            clear()
            return TelemetryState()
        }
        return TelemetryCodec.decodeState(bytes) ?: TelemetryState().also { clear() }
    }

    override fun save(state: TelemetryState) {
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("telemetry directory unavailable")
        temporary.writeBytes(TelemetryCodec.encodeState(state))
        try {
            Files.move(temporary.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        } catch (_: AtomicMoveNotSupportedException) {
            Files.move(temporary.toPath(), file.toPath(), StandardCopyOption.REPLACE_EXISTING)
        }
    }

    override fun clear() {
        file.delete()
        temporary.delete()
    }
}

/** The user's choice. [NOT_ASKED] means the default, which is on: only an explicit [DENIED] stops collection. */
enum class ConsentDecision {
    NOT_ASKED, GRANTED, DENIED;

    val allowsCollection: Boolean get() = this != DENIED
}

interface TelemetryConsentStore {
    val decision: ConsentDecision
    fun set(decision: ConsentDecision)
}

/** The choice in a small file next to the state, so an opt-out survives a restart. It holds no identifier. */
class FileConsentStore(private val directory: File) : TelemetryConsentStore {
    private val file get() = File(directory, "consent-v1.txt")

    override val decision: ConsentDecision
        get() = try {
            when (file.takeIf { it.isFile }?.readText()?.trim()) {
                "granted" -> ConsentDecision.GRANTED
                "denied" -> ConsentDecision.DENIED
                else -> ConsentDecision.NOT_ASKED
            }
        } catch (_: IOException) {
            // An unreadable choice must never turn collection on.
            ConsentDecision.DENIED
        }

    override fun set(decision: ConsentDecision) {
        if (decision == ConsentDecision.NOT_ASKED) {
            file.delete()
            return
        }
        if (!directory.isDirectory) directory.mkdirs()
        file.writeText(if (decision == ConsentDecision.GRANTED) "granted" else "denied")
    }
}
