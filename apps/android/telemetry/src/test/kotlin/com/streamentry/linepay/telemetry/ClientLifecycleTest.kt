package com.streamentry.linepay.telemetry

import com.google.gson.JsonParser
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ClientLifecycleTest {
    private val day = 86_400_000L

    @Test fun aDisabledClientStoresAndSendsNothing() {
        val h = Harness()
        h.client.foreground()
        h.client.heartbeat()
        h.client.background()
        h.client.flush()
        assertEquals(0, h.storage.saves)
        assertTrue(h.transport.sent.isEmpty())
        assertTrue(h.scheduler.timers.isEmpty() && h.scheduler.immediate.isEmpty())
        assertTrue(h.client.queuedEvents().isEmpty())
        assertFalse(h.client.isEnabled)
    }

    @Test fun enablingCreatesOneInstallAndOneFirstOpen() {
        val h = Harness()
        h.client.setEnabled(true)
        h.client.setEnabled(true)
        assertEquals(listOf("first_open"), h.names())
        val install = h.client.installId()!!
        assertTrue(Regex("[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}").matches(install))
        assertEquals(install, h.storage.state.installId)
        assertEquals(3.0, h.client.scheduledDelay!!, 0.0)
        // A relaunch keeps the same install and does not repeat first_open.
        val relaunch = Harness(storage = h.storage)
        relaunch.client.setEnabled(true)
        assertEquals(listOf("first_open"), relaunch.names())
        assertEquals(install, relaunch.client.installId())
    }

    @Test fun sessionEmitsOnlyTheFiveLifecycleEventsWithDuration() {
        val h = Harness()
        h.client.setEnabled(true)
        h.client.foreground()
        h.client.foreground()
        h.now += 95_400
        h.client.background()
        h.client.background()
        assertEquals(listOf("first_open", "session_start", "session_end"), h.names())
        val end = h.client.queuedEvents().last()
        assertEquals(mapOf("duration_seconds" to 95L), end.props)
        assertEquals(h.client.queuedEvents()[1].sessionId, end.sessionId)
        assertTrue(h.client.queuedEvents().all { it.name in TelemetryEvents.all })
        assertEquals(1, h.scheduler.immediate.size)
    }

    @Test fun theBatchCarriesOnlyCoarseContextAndLanguageOnlyLocale() {
        val h = Harness()
        h.client.setEnabled(true)
        h.client.foreground()
        h.client.background()
        h.scheduler.runImmediate()
        assertEquals(listOf("https://telemetry.example.com/v1/ingest"), h.transport.endpoints)
        val json = JsonParser.parseString(h.transport.plaintext(0)).asJsonObject
        assertEquals(setOf("app", "environment", "platform", "version", "os", "device", "locale", "sdk_version", "events"), json.keySet())
        assertEquals("com.streamentry.linepay.android", json.get("app").asString)
        assertEquals("development", json.get("environment").asString)
        assertEquals("android", json.get("platform").asString)
        assertEquals("pt", json.get("locale").asString)
        assertEquals("phone", json.get("device").asString)
        val events = json.getAsJsonArray("events")
        assertEquals(3, events.size())
        for (event in events) {
            val keys = event.asJsonObject.keySet()
            assertTrue(keys.all { it in setOf("id", "install_id", "session_id", "name", "occurred_at", "props") })
        }
        assertTrue(h.queuedEmpty())
    }

    @Test fun activeDayIsEmittedOnceWhenUtcRollsOverUnderARunningSession() {
        val midnight = 20_450 * day
        val h = Harness(start = midnight - 10_000)
        h.client.setEnabled(true)
        h.client.foreground()
        h.now = midnight + 20_000
        h.client.heartbeat()
        h.now += 60_000
        h.client.heartbeat()
        assertEquals(listOf("first_open", "session_start", "active_day"), h.names())
        assertEquals(midnight + 20_000, h.client.queuedEvents().last().occurredAt)
    }

    @Test fun heartbeatTimerRunsEveryMinuteWhileInForegroundAndStopsInBackground() {
        val h = Harness()
        h.client.setEnabled(true)
        h.client.foreground()
        assertTrue(h.scheduler.activeTimers.any { it.delay == 60.0 })
        h.now += 60_000
        h.scheduler.activeTimers.first { it.delay == 60.0 }.also { h.scheduler.timers.remove(it) }.task.run()
        assertEquals(h.now, h.storage.state.openSession!!.lastActiveAt)
        assertEquals(1, h.scheduler.activeTimers.count { it.delay == 60.0 })
        h.client.background()
        assertEquals(0, h.scheduler.activeTimers.count { it.delay == 60.0 })
    }

    @Test fun anOpenSessionLeftByADeadProcessEndsAtItsLastHeartbeat() {
        val h = Harness()
        h.client.setEnabled(true)
        h.client.foreground()
        h.now += 30_000
        h.client.heartbeat()
        val lastHeartbeat = h.now
        // The process dies here: the open session is persisted, session_end never ran.
        val relaunch = Harness(storage = h.storage, start = h.now + 3_600_000)
        relaunch.client.setEnabled(true)
        assertEquals(listOf("first_open", "session_start", "session_end"), relaunch.names())
        val end = relaunch.client.queuedEvents().last()
        assertEquals(30L, end.props["duration_seconds"])
        assertEquals(lastHeartbeat, end.occurredAt)
        assertNull(relaunch.storage.state.openSession)
    }

    @Test fun aStorageFailureIsReportedAndNeverThrown() {
        val h = Harness()
        h.storage.failSaves = true
        h.client.setEnabled(true)
        h.client.foreground()
        assertTrue(h.issues.contains(TelemetryIssue.StorageWriteFailed))
        assertEquals(listOf("first_open", "session_start"), h.names())
    }

    @Test fun optingOutWipesQueueIdentityStorageAndTimersAndCancelsTheRequest() {
        val h = Harness()
        h.client.setEnabled(true)
        h.client.foreground()
        assertTrue(h.scheduler.activeTimers.isNotEmpty())
        h.client.setEnabled(false)
        assertTrue(h.client.queuedEvents().isEmpty())
        assertNull(h.client.installId())
        assertEquals(TelemetryState(), h.storage.state)
        assertTrue(h.storage.clears >= 1)
        assertEquals(1, h.transport.cancels)
        assertTrue(h.scheduler.activeTimers.isEmpty())
        assertNull(h.client.scheduledDelay)
        h.client.foreground()
        h.client.flush()
        assertTrue(h.transport.sent.isEmpty())
    }

    @Test fun callingDisabledOnAFreshClientStillWipesStaleStorage() {
        val stale = MemoryStorage(TelemetryState(installId = "x", queue = listOf(TelemetryEvent("a", "x", null, "first_open", 1))))
        val h = Harness(storage = stale)
        h.client.setEnabled(false)
        assertEquals(1, stale.clears)
        assertEquals(TelemetryState(), stale.state)
    }

    @Test fun anOptOutDuringARequestDropsTheResponseAndNeverRewritesStorage() {
        val h = Harness()
        h.client.setEnabled(true)
        h.client.foreground()
        h.transport.duringSend = { h.client.setEnabled(false) }
        val savesBefore = h.storage.saves
        h.client.flush()
        assertEquals(1, h.transport.sent.size)
        assertEquals(TelemetryState(), h.storage.state)
        assertEquals(savesBefore, h.storage.saves)
        assertTrue(h.client.queuedEvents().isEmpty())
        assertTrue(h.scheduler.activeTimers.isEmpty())
    }

    @Test fun enablingAgainAfterOptOutStartsANewInstall() {
        val h = Harness()
        h.client.setEnabled(true)
        val first = h.client.installId()
        h.client.setEnabled(false)
        h.client.setEnabled(true)
        assertNotNull(h.client.installId())
        assertTrue(first != h.client.installId())
        assertEquals(listOf("first_open"), h.names())
    }

    @Test fun aTimerFromBeforeAnOptOutCannotSendAfterwards() {
        val h = Harness()
        h.client.setEnabled(true)
        val stale = h.scheduler.activeTimers.last()
        h.client.setEnabled(false)
        h.client.setEnabled(true)
        stale.task.run()
        assertTrue(h.transport.sent.isEmpty())
    }

    private fun Harness.queuedEmpty() = client.queuedEvents().isEmpty()
}
