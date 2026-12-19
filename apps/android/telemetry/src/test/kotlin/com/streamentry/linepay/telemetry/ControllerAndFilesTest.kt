package com.streamentry.linepay.telemetry

import com.sun.net.httpserver.HttpServer
import java.io.File
import java.net.InetSocketAddress
import java.nio.file.Files
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private class MemoryConsent(override var decision: ConsentDecision = ConsentDecision.NOT_ASKED) : TelemetryConsentStore {
    override fun set(decision: ConsentDecision) {
        this.decision = decision
    }
}

class ControllerTest {
    private val queue = mutableListOf<Runnable>()
    private fun drain() {
        while (queue.isNotEmpty()) queue.removeAt(0).run()
    }

    @Test fun aBuildWithoutAClientIsInertAndTouchesNothing() {
        val consent = MemoryConsent()
        val controller = TelemetryController(null, consent) { queue += it }
        controller.start()
        controller.onForeground()
        controller.onBackground()
        controller.setEnabled(true)
        assertFalse(controller.isAvailable)
        assertFalse(controller.isEnabled)
        assertTrue(queue.isEmpty())
        assertEquals(ConsentDecision.NOT_ASKED, consent.decision)
    }

    @Test fun noSavedChoiceMeansOnAndNoPromptIsNeeded() {
        val h = Harness()
        val controller = TelemetryController(h.client, MemoryConsent()) { queue += it }
        assertTrue(controller.isEnabled)
        controller.start()
        controller.start()
        controller.onForeground()
        drain()
        assertEquals(listOf("first_open", "session_start"), h.names())
    }

    @Test fun anEarlierOptOutKeepsTheClientOffAndWipesLeftoverStorage() {
        val stale = MemoryStorage(TelemetryState(installId = "x", queue = listOf(TelemetryEvent("a", "x", null, "first_open", 1))))
        val h = Harness(storage = stale)
        val controller = TelemetryController(h.client, MemoryConsent(ConsentDecision.DENIED)) { queue += it }
        assertFalse(controller.isEnabled)
        controller.start()
        controller.onForeground()
        drain()
        assertEquals(TelemetryState(), stale.state)
        assertTrue(h.client.queuedEvents().isEmpty())
        assertFalse(h.client.isEnabled)
    }

    @Test fun optingOutIsImmediateAndPersistsEvenIfWorkIsStillQueued() {
        val h = Harness()
        val consent = MemoryConsent()
        val controller = TelemetryController(h.client, consent) { queue += it }
        controller.start()
        controller.onForeground()
        drain()
        controller.setEnabled(false)
        assertFalse(controller.isEnabled)
        assertEquals(ConsentDecision.DENIED, consent.decision)
        assertNull(h.client.installId())
        assertEquals(TelemetryState(), h.storage.state)
        // Work queued before the opt-out cannot revive collection.
        controller.onForeground()
        drain()
        assertTrue(h.client.queuedEvents().isEmpty())
    }

    @Test fun anEnableQueuedBehindAnOptOutDoesNotTurnTheClientBackOn() {
        val h = Harness()
        val controller = TelemetryController(h.client, MemoryConsent()) { queue += it }
        controller.start()
        drain()
        controller.setEnabled(false)
        controller.setEnabled(true)
        controller.setEnabled(false)
        drain()
        assertFalse(h.client.isEnabled)
        assertTrue(h.storage.state == TelemetryState())
    }

    @Test fun turningItBackOnStartsANewInstallAndASessionIfTheAppIsInTheFront() {
        val h = Harness()
        val controller = TelemetryController(h.client, MemoryConsent()) { queue += it }
        controller.start()
        controller.onForeground()
        drain()
        val before = h.client.installId()
        controller.setEnabled(false)
        controller.setEnabled(true)
        drain()
        assertEquals(listOf("first_open", "session_start"), h.names())
        assertTrue(before != h.client.installId())
    }
}

class StorageAndRuntimeTest {
    private fun temp(): File = Files.createTempDirectory("linepay-telemetry-test").toFile().also { it.deleteOnExit() }

    @Test fun stateRoundTripsThroughAFileAndClearRemovesIt() {
        val dir = temp()
        val storage = FileTelemetryStorage(File(dir, "nested"))
        assertEquals(TelemetryState(), storage.load())
        val state = TelemetryState(
            installId = "22222222-2222-4222-8222-222222222222",
            queue = listOf(TelemetryEvent("11111111-1111-4111-8111-111111111111", "22222222-2222-4222-8222-222222222222", "33333333-3333-4333-8333-333333333333", "session_end", 1_797_163_200_000, mapOf("duration_seconds" to 9L))),
            openSession = OpenSession("33333333-3333-4333-8333-333333333333", 5, 7),
        )
        storage.save(state)
        assertEquals(state, FileTelemetryStorage(File(dir, "nested")).load())
        storage.clear()
        assertEquals(TelemetryState(), storage.load())
        assertFalse(File(dir, "nested/state.json").exists())
    }

    @Test fun unreadableOrForeignStateIsDiscardedNotTrusted() {
        for (content in listOf("not json", "{\"version\":2,\"queue\":[]}", "{\"version\":1,\"queue\":[{\"id\":\"a\",\"install_id\":\"b\",\"name\":\"purchase_completed\",\"occurred_at\":1,\"props\":{}}]}")) {
            val dir = temp()
            File(dir, "state.json").writeText(content)
            val storage = FileTelemetryStorage(dir)
            assertEquals(TelemetryState(), storage.load())
            assertFalse("discarded", File(dir, "state.json").exists())
        }
    }

    @Test fun theConsentChoiceSurvivesARestartAndNeverFailsOpen() {
        val dir = temp()
        assertEquals(ConsentDecision.NOT_ASKED, FileConsentStore(dir).decision)
        FileConsentStore(dir).set(ConsentDecision.DENIED)
        assertEquals(ConsentDecision.DENIED, FileConsentStore(dir).decision)
        FileConsentStore(dir).set(ConsentDecision.GRANTED)
        assertEquals(ConsentDecision.GRANTED, FileConsentStore(dir).decision)
        FileConsentStore(dir).set(ConsentDecision.NOT_ASKED)
        assertEquals(ConsentDecision.NOT_ASKED, FileConsentStore(dir).decision)
        assertTrue(ConsentDecision.NOT_ASKED.allowsCollection)
        assertFalse(ConsentDecision.DENIED.allowsCollection)
    }

    @Test fun foregroundTrackerIgnoresRotationButNotARealBackground() {
        var foregrounds = 0
        var backgrounds = 0
        val tracker = ForegroundTracker({ foregrounds += 1 }, { backgrounds += 1 })
        tracker.activityStarted()
        assertTrue(tracker.isForeground)
        tracker.activityStopped(changingConfigurations = true)
        tracker.activityStarted()
        assertEquals(0, backgrounds)
        // A second activity opens before the first stops: still foreground.
        tracker.activityStarted()
        tracker.activityStopped(changingConfigurations = false)
        assertEquals(0, backgrounds)
        tracker.activityStopped(changingConfigurations = false)
        assertEquals(1, backgrounds)
        assertFalse(tracker.isForeground)
        tracker.activityStopped(changingConfigurations = false)
        assertEquals(1, backgrounds)
        assertTrue(foregrounds >= 1)
    }

    @Test fun retryAfterParsesSecondsAndHttpDatesAndIgnoresTheRest() {
        val now = ZonedDateTime.of(2026, 12, 19, 12, 0, 0, 0, ZoneOffset.UTC)
        val later = DateTimeFormatter.RFC_1123_DATE_TIME.format(now.plusSeconds(90))
        val earlier = DateTimeFormatter.RFC_1123_DATE_TIME.format(now.minusSeconds(90))
        val nowMillis = now.toInstant().toEpochMilli()
        assertEquals(30.0, HttpUrlConnectionTransport.retryAfterSeconds("30", nowMillis)!!, 0.0)
        assertEquals(90.0, HttpUrlConnectionTransport.retryAfterSeconds(later, nowMillis)!!, 0.0)
        assertNull(HttpUrlConnectionTransport.retryAfterSeconds(earlier, nowMillis))
        assertNull(HttpUrlConnectionTransport.retryAfterSeconds("0", nowMillis))
        assertNull(HttpUrlConnectionTransport.retryAfterSeconds("soon", nowMillis))
        assertNull(HttpUrlConnectionTransport.retryAfterSeconds(null, nowMillis))
        assertEquals(3, HttpUrlConnectionTransport.rejectedCount("{\"accepted\":1,\"rejected\":3}".toByteArray()))
        assertNull(HttpUrlConnectionTransport.rejectedCount("{}".toByteArray()))
    }

    @Test fun theTransportPostsJsonAndReadsStatusRetryAfterAndRejectedCount() {
        val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        var contentType: String? = null
        var received = ByteArray(0)
        var cookies: String? = null
        server.createContext("/v1/ingest") { exchange ->
            contentType = exchange.requestHeaders.getFirst("Content-Type")
            cookies = exchange.requestHeaders.getFirst("Cookie")
            received = exchange.requestBody.readBytes()
            val reply = "{\"accepted\":1,\"duplicates\":0,\"rejected\":4}".toByteArray()
            exchange.responseHeaders.add("Retry-After", "7")
            exchange.sendResponseHeaders(202, reply.size.toLong())
            exchange.responseBody.use { it.write(reply) }
        }
        server.start()
        try {
            val response = HttpUrlConnectionTransport().send("hello".toByteArray(), "http://127.0.0.1:${server.address.port}/v1/ingest")
            assertEquals(202, response.status)
            assertEquals(7.0, response.retryAfterSeconds!!, 0.0)
            assertEquals(4, response.rejected)
            assertEquals("application/json", contentType)
            assertEquals("hello", String(received))
            assertNull(cookies)
        } finally {
            server.stop(0)
        }
    }
}
