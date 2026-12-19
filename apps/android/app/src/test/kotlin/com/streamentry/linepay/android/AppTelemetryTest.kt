package com.streamentry.linepay.android

import com.streamentry.linepay.telemetry.Cancellable
import com.streamentry.linepay.telemetry.TelemetryResponse
import com.streamentry.linepay.telemetry.TelemetryScheduler
import com.streamentry.linepay.telemetry.TelemetryTransport
import java.io.File
import java.io.IOException
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Public cross-language test vector key (sdk/protocol/vector.json). Never a real key. */
private const val VECTOR_KEY = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"

private class QuietScheduler : TelemetryScheduler {
    override fun schedule(delaySeconds: Double, task: Runnable) = Cancellable { }
    override fun execute(task: Runnable) = Unit
}

private class OfflineTransport : TelemetryTransport {
    var sends = 0
    override fun send(body: ByteArray, endpoint: String): TelemetryResponse {
        sends += 1
        throw IOException("offline in tests")
    }
    override fun cancel() = Unit
}

class AppTelemetryTest {
    private fun root(): File = Files.createTempDirectory("linepay-app-telemetry").toFile().also { it.deleteOnExit() }

    private fun inputs(
        endpoint: String = "https://telemetry.example.com",
        key: String = VECTOR_KEY,
        kid: String = "v1",
        environment: String = "development",
        applicationId: String = "com.streamentry.linepay.android",
        instrumented: Boolean = false,
    ) = TelemetryInputs(
        endpoint = endpoint, key = key, keyId = kid, environment = environment, applicationId = applicationId,
        versionName = "1.1.1", osRelease = "14", sdkInt = 34, smallestScreenWidthDp = 411, languageTag = "en",
        instrumented = instrumented,
    )

    private fun create(root: File, inputs: TelemetryInputs, transport: TelemetryTransport = OfflineTransport()) =
        AppTelemetry.create(inputs, root, QuietScheduler(), transport)

    private fun waitFor(condition: () -> Boolean): Boolean {
        val deadline = System.currentTimeMillis() + 5_000
        while (System.currentTimeMillis() < deadline) {
            if (condition()) return true
            Thread.sleep(10)
        }
        return condition()
    }

    @Test fun aBuildWithoutConfigurationIsInertAndStoresNothing() {
        val root = root()
        val controller = create(root, inputs(endpoint = "", key = "", kid = ""))
        controller.start()
        controller.onForeground()
        controller.onBackground()
        controller.setEnabled(true)
        assertFalse(controller.isAvailable)
        assertFalse(controller.isEnabled)
        Thread.sleep(50)
        assertEquals(emptyList<String>(), root.list()!!.toList())
    }

    @Test fun anyInvalidValueMakesTheBuildInert() {
        val bad = listOf(
            inputs(endpoint = "http://telemetry.example.com"),
            inputs(endpoint = "https://telemetry.example.com:8443"),
            inputs(key = "not-a-key"),
            inputs(key = VECTOR_KEY.replace('A', '+')),
            inputs(kid = "bad kid"),
            inputs(environment = "staging-ish"),
            inputs(applicationId = "Not An App Id"),
        )
        for (candidate in bad) {
            val root = root()
            val controller = create(root, candidate)
            controller.start()
            assertFalse(controller.isAvailable)
            assertEquals(emptyList<String>(), root.list()!!.toList())
        }
    }

    @Test fun instrumentedJourneysNeverSendEvenWithAValidConfiguration() {
        val root = root()
        val transport = OfflineTransport()
        val controller = create(root, inputs(instrumented = true), transport)
        controller.start()
        controller.onForeground()
        assertFalse(controller.isAvailable)
        Thread.sleep(50)
        assertEquals(0, transport.sends)
        assertEquals(emptyList<String>(), root.list()!!.toList())
    }

    @Test fun aConfiguredBuildIsOnByDefaultAndKeepsStatePerEnvironment() {
        val root = root()
        val controller = create(root, inputs(environment = "production"))
        assertTrue(controller.isAvailable)
        assertTrue(controller.isEnabled)
        controller.start()
        controller.onForeground()
        val state = File(root, "telemetry/production/state.json")
        assertTrue("state written", waitFor { state.isFile && state.readText().contains("session_start") })
        assertFalse(File(root, "telemetry/development").exists())
        // The stored state names no content: only ids, event names, times and durations.
        val text = state.readText()
        assertTrue(text.contains("first_open"))
        assertFalse(text.contains("pay") || text.contains("wage"))
    }

    @Test fun optingOutErasesStateAndTheChoiceSurvivesARestart() {
        val root = root()
        val controller = create(root, inputs())
        controller.start()
        val state = File(root, "telemetry/development/state.json")
        assertTrue(waitFor { state.isFile })
        controller.setEnabled(false)
        assertFalse(state.exists())
        assertFalse(controller.isEnabled)
        assertEquals("denied", File(root, "telemetry/development/consent-v1.txt").readText())

        val restarted = create(root, inputs())
        assertTrue(restarted.isAvailable)
        assertFalse(restarted.isEnabled)
        restarted.start()
        restarted.onForeground()
        Thread.sleep(100)
        assertFalse(state.exists())
    }

    @Test fun theBuildTypeFixesTheEnvironment() {
        assertTrue(BuildConfig.TELEMETRY_ENVIRONMENT in setOf("development", "production"))
        assertEquals(BuildConfig.DEBUG, BuildConfig.TELEMETRY_ENVIRONMENT == "development")
    }
}
