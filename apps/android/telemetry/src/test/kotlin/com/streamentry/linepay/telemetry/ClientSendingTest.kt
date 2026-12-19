package com.streamentry.linepay.telemetry

import com.google.gson.JsonParser
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ClientSendingTest {
    private fun Harness.cycles(count: Int) {
        repeat(count) {
            client.foreground()
            now += 1_000
            client.background()
        }
        scheduler.immediate.clear()
    }

    private fun Harness.sentNames(index: Int): List<String> =
        JsonParser.parseString(transport.plaintext(index)).asJsonObject.getAsJsonArray("events").map { it.asJsonObject.get("name").asString }

    // Queue bounds

    @Test fun theQueueIsBoundedByEventCountAndTheOverflowIsReportedOnce() {
        val h = Harness(limits = TelemetryLimits(maxQueueEvents = 5))
        h.client.setEnabled(true)
        h.cycles(4)
        assertEquals(5, h.client.queuedEvents().size)
        assertEquals(4, h.client.pendingLosses)
        h.client.flush()
        val names = h.sentNames(0)
        assertTrue(names.contains("telemetry_queue_loss"))
        val loss = JsonParser.parseString(h.transport.plaintext(0)).asJsonObject.getAsJsonArray("events")
            .map { it.asJsonObject }.first { it.get("name").asString == "telemetry_queue_loss" }
        // Four dropped by the bound, plus the oldest event evicted to make room for this report.
        assertEquals(5, loss.getAsJsonObject("props").get("dropped_count").asInt)
        assertEquals(0, h.client.pendingLosses)
    }

    @Test fun theQueueIsBoundedByBytesOldestFirst() {
        val h = Harness(limits = TelemetryLimits(maxQueueBytes = 1_000))
        h.client.setEnabled(true)
        h.cycles(10)
        val queue = h.client.queuedEvents()
        val total = queue.sumOf { TelemetryCodec.eventSize(it) } + (queue.size - 1) + 2
        assertTrue("queue is $total bytes", total <= 1_000)
        assertTrue(queue.none { it.name == "first_open" })
        assertEquals("session_end", queue.last().name)
        assertTrue(h.client.pendingLosses > 0)
    }

    @Test fun eventsOlderThanSevenDaysMinusAnHourAreDroppedBeforeSending() {
        val h = Harness()
        h.client.setEnabled(true)
        h.now += 8 * 86_400_000L
        h.client.flush()
        assertEquals(listOf("telemetry_queue_loss"), h.sentNames(0))
        val props = JsonParser.parseString(h.transport.plaintext(0)).asJsonObject.getAsJsonArray("events")[0].asJsonObject.getAsJsonObject("props")
        assertEquals(1, props.get("dropped_count").asInt)
    }

    @Test fun aBatchHoldsAtMostTwentyFiveEventsAndTheRestFollowsPromptly() {
        val h = Harness()
        h.client.setEnabled(true)
        h.cycles(15) // 1 + 30 events
        h.client.flush()
        assertEquals(25, h.sentNames(0).size)
        assertEquals(6, h.client.queuedEvents().size)
        assertEquals(1.0, h.client.scheduledDelay!!, 0.0)
    }

    @Test fun theCleartextIsShortenedToFitAndAnEventThatCannotFitIsDropped() {
        val small = Harness(limits = TelemetryLimits(maxPlaintextBytes = 600))
        small.client.setEnabled(true)
        small.cycles(3)
        small.client.flush()
        val sentCount = small.sentNames(0).size
        assertTrue(sentCount in 1..6)
        assertTrue(small.transport.plaintext(0).toByteArray().size <= 600)

        val tiny = Harness(limits = TelemetryLimits(maxPlaintextBytes = 100))
        tiny.client.setEnabled(true)
        tiny.client.flush()
        assertTrue(tiny.transport.sent.isEmpty())
        assertTrue(tiny.issues.contains(TelemetryIssue.EventTooLarge))
        assertTrue(tiny.client.queuedEvents().isEmpty())
        assertEquals(1, tiny.client.pendingLosses)
    }

    // Responses

    @Test fun anAcceptedBatchIsRemovedAndRejectedEventsAreCountedAsLoss() {
        val h = Harness()
        h.client.setEnabled(true)
        h.cycles(1)
        h.transport.responses += TelemetryResponse(202, rejected = 2)
        h.client.flush()
        assertTrue(h.client.queuedEvents().isEmpty())
        assertEquals(2, h.client.pendingLosses)
        h.client.foreground()
        h.client.flush()
        assertEquals(listOf("session_start", "telemetry_queue_loss"), h.sentNames(1))
    }

    @Test fun permanentErrorsDropTheBatchWithoutRetrying() {
        for (status in listOf(400, 413, 415)) {
            val h = Harness()
            h.client.setEnabled(true)
            h.transport.responses += TelemetryResponse(status)
            h.client.flush()
            assertTrue("status $status", h.client.queuedEvents().isEmpty())
            assertEquals(1, h.client.pendingLosses)
            assertTrue(h.issues.contains(TelemetryIssue.ServerRejected(status)))
            h.client.foreground()
            h.client.flush()
            assertEquals("no backoff after $status", 2, h.transport.sent.size)
        }
    }

    @Test fun networkAndServerFailuresKeepEventsAndBackOffWithJitter() {
        val h = Harness()
        h.jitterValue = 0.5
        h.client.setEnabled(true)
        val ids = h.client.queuedEvents().map { it.id }
        h.transport.failure = IOException("offline")
        h.client.flush()
        assertTrue(h.issues.contains(TelemetryIssue.NetworkFailed))
        assertEquals(ids, h.client.queuedEvents().map { it.id })
        // 2^1 s plus 0.5 s jitter, and the next flush waits for it.
        assertEquals(2.5, h.scheduler.activeTimers.last().delay, 1e-9)
        h.client.flush()
        assertEquals("too early, nothing sent", 1, h.transport.sent.size)

        h.now += 3_000
        h.client.flush()
        assertEquals(2, h.transport.sent.size)
        // 2^2 s plus 0.5 s.
        assertEquals(4.5, h.scheduler.activeTimers.last().delay, 1e-9)
        // The same event ids go out again, so the service can de-duplicate.
        assertEquals(h.transport.plaintext(0), h.transport.plaintext(1))

        h.transport.failure = null
        h.transport.responses += TelemetryResponse(503)
        h.now += 10_000
        h.client.flush()
        assertTrue(h.issues.contains(TelemetryIssue.ServerUnavailable(503)))
        h.transport.responses += TelemetryResponse(401)
        h.now += 100_000
        h.client.flush()
        assertTrue(h.issues.contains(TelemetryIssue.ServerUnavailable(401)))
        assertEquals(ids, h.client.queuedEvents().map { it.id })
        h.now += 1_000_000
        h.client.flush()
        assertTrue(h.client.queuedEvents().isEmpty())
    }

    @Test fun backoffIsCappedAtOneHour() {
        val h = Harness()
        h.client.setEnabled(true)
        h.transport.failure = IOException("offline")
        repeat(20) {
            h.now += 4_000_000
            h.client.flush()
        }
        assertEquals(3_600.0, h.scheduler.activeTimers.last().delay, 1e-9)
    }

    @Test fun tooManyRequestsHonorsRetryAfterWithJitterAndClampsIt() {
        val h = Harness()
        h.jitterValue = 0.5
        h.client.setEnabled(true)
        h.transport.responses += TelemetryResponse(429, retryAfterSeconds = 120.0)
        h.client.flush()
        // 120 s plus jitter of min(30, 12) * 0.5.
        assertEquals(126.0, h.scheduler.activeTimers.last().delay, 1e-9)
        assertEquals(1, h.client.queuedEvents().size)
        h.client.flush()
        assertEquals("waits for Retry-After", 1, h.transport.sent.size)

        val defaulted = Harness()
        defaulted.jitterValue = 0.5
        defaulted.client.setEnabled(true)
        defaulted.transport.responses += TelemetryResponse(429)
        defaulted.client.flush()
        assertEquals(63.0, defaulted.scheduler.activeTimers.last().delay, 1e-9)

        val huge = Harness()
        huge.client.setEnabled(true)
        huge.transport.responses += TelemetryResponse(429, retryAfterSeconds = 1.0e9)
        huge.client.flush()
        assertEquals(86_400.0 + 0.0, huge.scheduler.activeTimers.last().delay, 1e-9)
    }

    @Test fun onlyOneRequestIsInFlightAtATime() {
        val h = Harness()
        h.client.setEnabled(true)
        h.transport.duringSend = { h.client.flush() }
        h.client.flush()
        assertEquals(1, h.transport.sent.size)
    }

    @Test fun theFirstFlushTimerSendsThroughTheScheduler() {
        val h = Harness()
        h.client.setEnabled(true)
        h.scheduler.fireLastTimer()
        assertEquals(1, h.transport.sent.size)
        assertNull(h.client.scheduledDelay)
        assertNotNull(h.transport.sent.first())
    }
}
