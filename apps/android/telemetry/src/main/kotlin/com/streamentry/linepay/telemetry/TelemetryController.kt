package com.streamentry.linepay.telemetry

/**
 * The one object the app touches. Build it once at launch, call [start], forward the app's foreground and
 * background events and let the user flip [setEnabled] from Settings.
 *
 * A build that has no valid endpoint and key gets an inert controller: [isAvailable] is false, nothing is
 * stored and nothing is sent. A configured build is on by default (owner decision 2026-12-19, ADR 0037)
 * until the user turns the switch off. The saved choice is read before the client is touched.
 *
 * [dispatch] runs work that touches storage off the caller's thread, in order. Opting out never waits for it.
 */
class TelemetryController(
    private val client: TelemetryClient?,
    private val consent: TelemetryConsentStore,
    private val dispatch: (Runnable) -> Unit = { it.run() },
) {
    @Volatile private var enabled: Boolean = client != null && consent.decision.allowsCollection
    @Volatile private var inForeground = false
    @Volatile private var started = false

    val isAvailable: Boolean get() = client != null

    /** True in a configured build unless the user turned it off. */
    val isEnabled: Boolean get() = enabled

    /** Applies the saved choice. Idempotent. An earlier opt-out keeps the client off and wipes anything left in storage. */
    fun start() {
        val client = client ?: return
        if (started) return
        started = true
        dispatch(Runnable { client.setEnabled(enabled && consent.decision.allowsCollection) })
    }

    /**
     * The user's choice. Turning it off is applied at once and persists: events stop, the queue and install id are
     * erased and the in-flight send is cancelled. Turning it back on starts a new install.
     */
    fun setEnabled(value: Boolean) {
        val client = client ?: return
        if (value == enabled) return
        enabled = value
        runCatching { consent.set(if (value) ConsentDecision.GRANTED else ConsentDecision.DENIED) }
        if (!value) {
            client.setEnabled(false)
            return
        }
        dispatch(Runnable {
            if (!enabled) return@Runnable
            client.setEnabled(true)
            if (inForeground) client.foreground()
        })
    }

    fun onForeground() {
        inForeground = true
        val client = client ?: return
        dispatch(Runnable { if (enabled) client.foreground() })
    }

    fun onBackground() {
        inForeground = false
        val client = client ?: return
        dispatch(Runnable { if (enabled) client.background() })
    }
}
