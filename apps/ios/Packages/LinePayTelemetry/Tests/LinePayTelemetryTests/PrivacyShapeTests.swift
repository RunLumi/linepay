import Foundation
import Testing

@testable import LinePayTelemetry

/// What may leave the device, pinned so a change to it is a deliberate, reviewed one
/// (docs/adr/0037-first-party-usage-telemetry.md).
@Suite("Privacy shape")
struct PrivacyShapeTests {
    @Test("a full session lifecycle sends only the five allowed event names, with numeric props")
    func onlyLifecycleEvents() async throws {
        let h = ClientHarness()
        await h.client.setEnabled(true)
        await h.client.foreground()
        h.clock.advance(12 * 3600)  // past a UTC midnight
        await h.client.heartbeat()
        h.clock.advance(61)
        await h.client.background()
        let sent = try await batches(of: h.transport)
        let names = Set(sent.flatMap(\.names))
        #expect(
            names.isSubset(of: [
                "first_open", "session_start", "session_end", "active_day", "telemetry_queue_loss",
            ]))
        #expect(names.contains("first_open") && names.contains("session_end"))
        for event in sent.flatMap(\.events) {
            let props = try #require(event["props"] as? [String: Any])
            for (key, value) in props {
                #expect(["duration_seconds", "dropped_count"].contains(key))
                #expect(value is Int)
            }
        }
    }

    @Test("the event vocabulary is exactly the documented one")
    func vocabulary() {
        #expect(TelemetryEventName.firstOpen.rawValue == "first_open")
        #expect(TelemetryEventName.sessionStart.rawValue == "session_start")
        #expect(TelemetryEventName.sessionEnd.rawValue == "session_end")
        #expect(TelemetryEventName.activeDay.rawValue == "active_day")
        #expect(TelemetryEventName.queueLoss.rawValue == "telemetry_queue_loss")
        #expect(TelemetryProperty.durationSeconds.rawValue == "duration_seconds")
        #expect(TelemetryProperty.droppedCount.rawValue == "dropped_count")
    }

    @Test("identifiers are random v4 UUIDs, never derived from the device")
    func randomIdentifiers() async throws {
        let h = ClientHarness()
        await h.client.setEnabled(true)
        await h.client.foreground()
        for event in await h.client.queuedEvents() {
            #expect(isV4UUID(event.id))
            #expect(isV4UUID(event.installID))
            if let session = event.sessionID { #expect(isV4UUID(session)) }
        }
        let live = TelemetryServices()
        #expect(isV4UUID(live.makeID()))
        #expect(live.makeID() != live.makeID())
    }
}
