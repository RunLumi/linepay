package com.streamentry.linepay.android

import com.streamentry.linepay.telemetry.ConsentDecision
import com.streamentry.linepay.telemetry.ExecutorTelemetryScheduler
import com.streamentry.linepay.telemetry.FileConsentStore
import com.streamentry.linepay.telemetry.FileTelemetryStorage
import com.streamentry.linepay.telemetry.HttpUrlConnectionTransport
import com.streamentry.linepay.telemetry.TelemetryClient
import com.streamentry.linepay.telemetry.TelemetryConfiguration
import com.streamentry.linepay.telemetry.TelemetryConsentStore
import com.streamentry.linepay.telemetry.TelemetryController
import com.streamentry.linepay.telemetry.TelemetryEnvironment
import com.streamentry.linepay.telemetry.TelemetryMetadata
import java.io.File
import java.util.concurrent.Executors

/** Build-time values and coarse device facts. Plain data, so the assembly below runs in JVM tests. */
internal class TelemetryInputs(
    val endpoint: String,
    val key: String,
    val keyId: String,
    /** `production` for release builds, `development` for debug builds. */
    val environment: String,
    val applicationId: String,
    val versionName: String,
    val osRelease: String?,
    val sdkInt: Int,
    val smallestScreenWidthDp: Int,
    val languageTag: String?,
    /** True when an instrumentation test runner is in the process. Instrumented journeys never send. */
    val instrumented: Boolean,
)

/** Consent store that remembers nothing and touches no storage, for builds that send nothing. */
private object InertConsentStore : TelemetryConsentStore {
    override val decision: ConsentDecision get() = ConsentDecision.DENIED
    override fun set(decision: ConsentDecision) = Unit
}

/**
 * Owns the process-wide telemetry controller. Pay code never calls into this; only the Application class
 * (lifecycle) and the Settings switch do.
 */
internal object AppTelemetry {
    private val appIdPattern = Regex("[a-z0-9][a-z0-9._-]{0,127}")

    @Volatile private var installed: TelemetryController? = null

    /** An inert controller until [install] runs, so Settings can always render its switch. */
    fun controller(): TelemetryController = installed ?: inert()

    @Synchronized
    fun install(inputs: TelemetryInputs, filesRoot: File): TelemetryController {
        installed?.let { return it }
        val controller = create(inputs, filesRoot, ExecutorTelemetryScheduler(), HttpUrlConnectionTransport())
        installed = controller
        return controller
    }

    fun inert(): TelemetryController = TelemetryController(client = null, consent = InertConsentStore)

    /**
     * Returns an inert controller (nothing stored, nothing sent) when the build has no valid configuration,
     * when the application id is not a valid app id, or when an instrumentation test runner is present.
     */
    fun create(
        inputs: TelemetryInputs,
        filesRoot: File,
        scheduler: com.streamentry.linepay.telemetry.TelemetryScheduler,
        transport: com.streamentry.linepay.telemetry.TelemetryTransport,
    ): TelemetryController {
        if (inputs.instrumented) return inert()
        val environment = TelemetryEnvironment.entries.firstOrNull { it.wireName == inputs.environment } ?: return inert()
        val configuration = TelemetryConfiguration.create(inputs.endpoint, inputs.key, inputs.keyId, environment) ?: return inert()
        val app = inputs.applicationId.lowercase().takeIf { appIdPattern.matches(it) } ?: return inert()
        val directory = File(filesRoot, "telemetry/${environment.wireName}")
        val metadata = TelemetryMetadata.sanitized(
            version = inputs.versionName,
            os = TelemetryMetadata.osLabel(inputs.osRelease, inputs.sdkInt),
            device = TelemetryMetadata.deviceClass(inputs.smallestScreenWidthDp),
            locale = inputs.languageTag,
        )
        val client = TelemetryClient(
            configuration = configuration,
            app = app,
            metadata = metadata,
            storage = FileTelemetryStorage(directory),
            transport = transport,
            scheduler = scheduler,
        )
        // Storage work runs in order on one background thread so the main thread never waits on files.
        val serial = Executors.newSingleThreadExecutor { runnable ->
            Thread(runnable, "linepay-telemetry-state").apply { isDaemon = true; priority = Thread.MIN_PRIORITY }
        }
        return TelemetryController(client, FileConsentStore(directory), dispatch = { serial.execute(it) })
    }
}
