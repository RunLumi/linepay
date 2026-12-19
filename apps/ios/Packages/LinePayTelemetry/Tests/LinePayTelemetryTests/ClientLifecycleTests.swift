import Foundation
import Testing

@testable import LinePayTelemetry

@Suite("Client lifecycle")
struct ClientLifecycleTests {
    @Test("a client that was never enabled collects, stores and sends nothing")
    func disabledByDefault() async throws {
        let h = ClientHarness()
        await h.client.foreground()
        await h.client.heartbeat()
        await h.client.appendForTesting(.activeDay)
        await h.client.background()
        await h.client.flush()
        #expect(await h.client.isEnabled == false)
        #expect(await h.client.queuedEvents().isEmpty)
        #expect(await h.client.installationIDForPrivacy() == nil)
        #expect(await h.transport.bodies.isEmpty)
        #expect(h.storage.saveCount == 0)
    }

    @Test("setEnabled(false) on a fresh client wipes anything a previous run left behind")
    func disabledWipesLeftovers() async throws {
        let storage = MemoryStorage()
        try storage.save(TelemetryState(installID: "x", queue: [], openSession: nil))
        let h = ClientHarness(storage: storage)
        await h.client.setEnabled(false)
        #expect(storage.stored == TelemetryState())
        #expect(storage.clearCount == 1)
    }

    @Test("opting in creates a random install id and queues first_open once")
    func firstOpen() async throws {
        let h = ClientHarness()
        await h.client.setEnabled(true)
        let events = await h.client.queuedEvents()
        #expect(events.map(\.name) == ["first_open"])
        let install = try #require(await h.client.installationIDForPrivacy())
        #expect(isV4UUID(install))
        #expect(events[0].installID == install)
        #expect(isV4UUID(events[0].id))
        #expect(events[0].sessionID == nil)
        #expect(h.storage.stored.installID == install)

        await h.client.setEnabled(true)  // idempotent
        #expect(await h.client.queuedEvents().count == 1)
    }

    @Test("a relaunch keeps the install id and does not repeat first_open")
    func relaunch() async throws {
        let storage = MemoryStorage()
        let clock = TestClock()
        let ids = IDSource()
        let first = ClientHarness(storage: storage, clock: clock, ids: ids)
        await first.client.setEnabled(true)
        let install = await first.client.installationIDForPrivacy()

        let second = ClientHarness(storage: storage, clock: clock, ids: ids)
        await second.client.setEnabled(true)
        #expect(await second.client.installationIDForPrivacy() == install)
        #expect(await second.client.queuedEvents().map(\.name) == ["first_open"])
    }

    @Test("foreground starts one session, background ends it with its duration")
    func sessions() async throws {
        // Offline, so background()'s flush keeps the events queued where the test can see them.
        let h = ClientHarness(transport: FakeTransport(Array(repeating: .fail, count: 10)))
        await h.client.setEnabled(true)
        await h.client.foreground()
        await h.client.foreground()  // already active
        h.clock.advance(125)
        await h.client.background()
        await h.client.background()  // already inactive
        let events = await h.client.queuedEvents()
        #expect(events.map(\.name) == ["first_open", "session_start", "session_end"])
        let sessionID = try #require(events[1].sessionID)
        #expect(isV4UUID(sessionID))
        #expect(events[2].sessionID == sessionID)
        #expect(events[2].props == ["duration_seconds": 125])
        #expect(sessionID != events[0].installID)

        await h.client.foreground()
        let second = try #require(await h.client.queuedEvents().last?.sessionID)
        #expect(second != sessionID)
    }

    @Test("active_day is emitted once per UTC rollover while the app stays active")
    func activeDay() async throws {
        let h = ClientHarness()
        // The harness clock starts at 12:00 UTC on 2026-12-13; move to 23:00.
        let clock = h.clock
        clock.advance(11 * 3600)
        await h.client.setEnabled(true)
        await h.client.foreground()
        await h.client.heartbeat()
        #expect(await h.client.queuedEvents().map(\.name) == ["first_open", "session_start"])

        clock.advance(3600 + 60)  // 00:01 next day
        await h.client.heartbeat()
        await h.client.heartbeat()
        #expect(
            await h.client.queuedEvents().map(\.name) == [
                "first_open", "session_start", "active_day",
            ])

        clock.advance(86_400)
        await h.client.heartbeat()
        #expect(await h.client.queuedEvents().map(\.name).filter { $0 == "active_day" }.count == 2)
    }

    @Test("heartbeat does nothing while the app is inactive")
    func heartbeatNeedsActiveSession() async throws {
        let h = ClientHarness()
        await h.client.setEnabled(true)
        h.clock.advance(3 * 86_400)
        await h.client.heartbeat()
        #expect(await h.client.queuedEvents().map(\.name) == ["first_open"])
    }

    @Test("a session that was never closed is ended on the next launch, using its last heartbeat")
    func recoversUnclosedSession() async throws {
        let storage = MemoryStorage()
        let clock = TestClock()
        let ids = IDSource()
        let first = ClientHarness(storage: storage, clock: clock, ids: ids)
        await first.client.setEnabled(true)
        await first.client.foreground()
        clock.advance(90)
        await first.client.heartbeat()  // last proof of life, then the process dies
        let sessionID = try #require(await first.client.queuedEvents().last?.sessionID)
        clock.advance(3600)

        let second = ClientHarness(storage: storage, clock: clock, ids: ids)
        await second.client.setEnabled(true)
        let events = await second.client.queuedEvents()
        let end = try #require(events.last)
        #expect(end.name == "session_end")
        #expect(end.sessionID == sessionID)
        #expect(end.props == ["duration_seconds": 90])
        #expect(end.occurredAt == Int64((clock.now.timeIntervalSince1970 - 3600) * 1000))
        #expect(storage.stored.openSession == nil)

        let third = ClientHarness(storage: storage, clock: clock, ids: ids)
        await third.client.setEnabled(true)
        #expect(await third.client.queuedEvents().filter { $0.name == "session_end" }.count == 1)
    }

    @Test("a clean background clears the open session record")
    func cleanBackgroundClearsOpenSession() async throws {
        let h = ClientHarness()
        await h.client.setEnabled(true)
        await h.client.foreground()
        #expect(h.storage.stored.openSession != nil)
        await h.client.background()
        #expect(h.storage.stored.openSession == nil)
    }

    @Test("opting out clears the queue and identity, and the next opt-in is a new install")
    func optOutAndBackIn() async throws {
        let h = ClientHarness()
        await h.client.setEnabled(true)
        await h.client.foreground()
        let before = try #require(await h.client.installationIDForPrivacy())
        await h.client.setEnabled(false)
        #expect(await h.client.isEnabled == false)
        #expect(await h.client.queuedEvents().isEmpty)
        #expect(await h.client.installationIDForPrivacy() == nil)
        #expect(h.storage.stored == TelemetryState())

        await h.client.appendForTesting(.activeDay)
        await h.client.heartbeat()
        await h.client.background()
        #expect(await h.client.queuedEvents().isEmpty)

        await h.client.setEnabled(true)
        let after = try #require(await h.client.installationIDForPrivacy())
        #expect(after != before)
        #expect(await h.client.queuedEvents().map(\.name) == ["first_open"])
        // The app is still in front after the toggle, but no session exists until foreground() is called again.
        await h.client.foreground()
        #expect(await h.client.queuedEvents().map(\.name) == ["first_open", "session_start"])
    }
}
