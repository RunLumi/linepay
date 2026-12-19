import Foundation
import Testing

@testable import LinePayTelemetry

@Suite("Client flush")
struct ClientFlushTests {
    private func enabled(
        transport: FakeTransport = FakeTransport(),
        limits: TelemetryLimits = TelemetryLimits()
    ) async -> ClientHarness {
        let h = ClientHarness(limits: limits, transport: transport)
        await h.client.setEnabled(true)
        return h
    }

    @Test("a flush posts one encrypted batch to /v1/ingest and clears what was accepted")
    func successfulFlush() async throws {
        let h = await enabled()
        await h.client.foreground()
        await h.client.appendForTesting(.activeDay)
        await h.client.flush()

        #expect(
            await h.transport.urls == [URL(string: "https://telemetry.example.test/v1/ingest")!])
        let sent = try #require(try await batches(of: h.transport).first)
        #expect(sent.keyID == "v1")
        #expect(sent.names == ["first_open", "session_start", "active_day"])
        #expect(sent.json["app"] as? String == "com.streamentry.linepay")
        #expect(sent.json["environment"] as? String == "production")
        #expect(sent.json["platform"] as? String == "ios")
        #expect(sent.json["version"] as? String == "1.2.3")
        #expect(sent.json["os"] as? String == "18.1")
        #expect(sent.json["device"] as? String == "phone")
        #expect(sent.json["locale"] as? String == "en")
        #expect(sent.json["sdk_version"] as? String == "swift-test")
        #expect(await h.client.queuedEvents().isEmpty)
        #expect(h.storage.stored.queue.isEmpty)
    }

    @Test("the clear text carries only the documented fields")
    func onlyDocumentedFields() async throws {
        let h = await enabled()
        await h.client.foreground()
        await h.client.flush()
        let sent = try #require(try await batches(of: h.transport).first)
        #expect(
            Set(sent.json.keys) == [
                "app", "environment", "platform", "version", "os", "device", "locale",
                "sdk_version", "events",
            ])
        for event in sent.events {
            #expect(
                Set(event.keys).isSubset(of: [
                    "id", "install_id", "session_id", "name", "occurred_at", "props",
                ]))
        }
    }

    @Test("a flush with an empty queue sends nothing")
    func emptyFlush() async throws {
        let h = await enabled()
        await h.client.flush()
        await h.client.flush()
        #expect(await h.transport.bodies.count == 1)
    }

    @Test("batches hold at most 25 events and drain in order")
    func batching() async throws {
        let h = await enabled()
        for _ in 0..<59 { await h.client.appendForTesting(.activeDay) }
        await h.client.flush()
        await h.client.flush()
        await h.client.flush()
        let sent = try await batches(of: h.transport)
        #expect(sent.map { $0.events.count } == [25, 25, 10])
        #expect(await h.client.queuedEvents().isEmpty)
        let all = sent.flatMap(\.ids)
        #expect(Set(all).count == 60)
    }

    @Test(
        "a batch that would exceed the clear text limit is shortened, and an oversized single event is dropped"
    )
    func plaintextLimit() async throws {
        var limits = TelemetryLimits()
        limits.maxPlaintextBytes = 900
        let h = await enabled(limits: limits)
        for _ in 0..<6 { await h.client.appendForTesting(.activeDay) }
        await h.client.flush()
        let sent = try #require(try await batches(of: h.transport).first)
        #expect(sent.events.count < 7)
        #expect(sent.events.count >= 1)

        var tiny = TelemetryLimits()
        tiny.maxPlaintextBytes = 50
        let t = await enabled(limits: tiny)
        await t.client.flush()
        #expect(await t.transport.bodies.isEmpty)
        #expect(await t.client.queuedEvents().isEmpty)
        #expect(await t.client.pendingLosses == 1)
        #expect(t.issues.all.contains(.eventTooLarge))
    }

    @Test("events that expire before the flush are pruned, never sent, and reported as a loss")
    func staleAtSendTime() async throws {
        let h = await enabled()
        // Nothing touched the queue in between, so only the flush notices.
        h.clock.advance(8 * 86_400)
        await h.client.flush()
        let sent = try #require(try await batches(of: h.transport).first)
        #expect(sent.names == ["telemetry_queue_loss"])
        #expect(sent.events.first?["props"] as? [String: Int] == ["dropped_count": 1])
        #expect(await h.client.pendingLosses == 0)
    }

    @Test("a 202 with rejected events counts them as lost, not retried")
    func acceptedWithRejections() async throws {
        let h = await enabled(
            transport: FakeTransport([.respond(TelemetryResponse(status: 202, rejected: 1))]))
        await h.client.appendForTesting(.activeDay)
        await h.client.flush()
        #expect(await h.client.queuedEvents().isEmpty)
        #expect(await h.client.pendingLosses == 1)  // reported with the next batch
    }

    @Test("permanent client errors drop the batch and do not retry it")
    func permanentErrors() async throws {
        for status in [400, 413, 415] {
            let h = await enabled(
                transport: FakeTransport([.respond(TelemetryResponse(status: status))]))
            await h.client.flush()
            #expect(await h.client.queuedEvents().isEmpty)
            #expect(await h.client.pendingLosses == 1)
            #expect(await h.transport.bodies.count == 1)
            #expect(h.issues.all.contains(.serverRejected(status: status)))
        }
    }

    @Test(
        "transient failures keep the batch, back off exponentially with a cap, and reuse event ids")
    func backoffKeepsIDs() async throws {
        let transport = FakeTransport([
            .fail, .respond(TelemetryResponse(status: 503)),
            .respond(TelemetryResponse(status: 401)),
        ])
        let h = await enabled(transport: transport)
        await h.client.flush()
        #expect(await h.client.queuedEvents().count == 1)
        #expect(await h.client.scheduledDelay == 2)  // 2^1

        // Too early: no request.
        await h.client.flush()
        #expect(await transport.bodies.count == 1)

        h.clock.advance(2)
        await h.client.flush()
        #expect(await h.client.scheduledDelay == 4)  // 2^2
        h.clock.advance(4)
        await h.client.flush()
        #expect(await h.client.scheduledDelay == 8)

        h.clock.advance(8)
        await h.client.flush()  // default response 202
        let sent = try await batches(of: transport)
        #expect(sent.count == 4)
        #expect(Set(sent.map(\.ids)).count == 1)  // identical event ids on every attempt
        #expect(await h.client.queuedEvents().isEmpty)
        #expect(h.issues.all.contains(.networkFailed))
    }

    @Test("backoff never exceeds one hour plus jitter")
    func backoffCap() async throws {
        let transport = FakeTransport(Array(repeating: .fail, count: 30))
        let h = await enabled(transport: transport)
        for _ in 0..<20 {
            await h.client.flush()
            h.clock.advance(4000)
        }
        #expect(await h.client.scheduledDelay == 3600)
    }

    @Test("429 honors Retry-After in seconds and defaults to a minute")
    func retryAfter() async throws {
        let transport = FakeTransport([
            .respond(TelemetryResponse(status: 429, retryAfter: 120)),
            .respond(TelemetryResponse(status: 429)),
        ])
        let h = await enabled(transport: transport)
        await h.client.flush()
        #expect(await h.client.scheduledDelay == 120)
        await h.client.flush()  // still inside the window
        #expect(await transport.bodies.count == 1)

        h.clock.advance(121)
        await h.client.flush()
        #expect(await h.client.scheduledDelay == 60)
        #expect(await h.client.queuedEvents().count == 1)
    }

    @Test("Retry-After is capped at one day")
    func retryAfterCap() async throws {
        let h = await enabled(
            transport: FakeTransport([
                .respond(TelemetryResponse(status: 429, retryAfter: 9_999_999))
            ]))
        await h.client.flush()
        #expect(await h.client.scheduledDelay == 86_400)
    }

    @Test("jitter is added to the first delay and to every retry delay")
    func jitterApplied() async throws {
        let h = ClientHarness(
            transport: FakeTransport([.fail]), jitter: { _ in 0.5 }, autoFlush: true)
        await h.client.setEnabled(true)
        #expect(await h.client.scheduledDelay == 3.5)
        await h.client.flush()
        #expect(await h.client.scheduledDelay == 2.5)  // 2^1 plus jitter
    }

    @Test("opting out while a request is in flight cancels it and nothing comes back")
    func optOutDuringFlight() async throws {
        let transport = FakeTransport([.hold])
        let h = await enabled(transport: transport)
        let client = h.client
        let flushing = Task { await client.flush() }
        #expect(await waitUntil { await transport.bodies.count == 1 })

        await client.setEnabled(false)
        await flushing.value
        #expect(await client.queuedEvents().isEmpty)
        #expect(h.storage.stored == TelemetryState())

        await client.flush()
        #expect(await transport.bodies.count == 1)
    }

    @Test("a late response after opt-out and re-enable does not touch the new queue")
    func staleResponseIgnored() async throws {
        let transport = FakeTransport([.hold])
        let h = await enabled(transport: transport)
        let client = h.client
        let flushing = Task { await client.flush() }
        #expect(await waitUntil { await transport.bodies.count == 1 })
        await client.setEnabled(false)
        await client.setEnabled(true)
        await flushing.value
        #expect(await client.queuedEvents().map(\.name) == ["first_open"])
    }

    @Test("concurrent flush calls share one request")
    func singleFlight() async throws {
        let transport = FakeTransport([.hold])
        let h = await enabled(transport: transport)
        let client = h.client
        let first = Task { await client.flush() }
        #expect(await waitUntil { await transport.bodies.count == 1 })
        await client.flush()
        #expect(await transport.bodies.count == 1)
        await client.setEnabled(false)
        await first.value
    }

    @Test(
        "an app that stays in the foreground still persists session_end on background even if the flush fails"
    )
    func backgroundPersistsWhenOffline() async throws {
        let h = await enabled(transport: FakeTransport([.fail]))
        await h.client.foreground()
        h.clock.advance(5)
        await h.client.background()
        #expect(
            await h.client.queuedEvents().map(\.name) == [
                "first_open", "session_start", "session_end",
            ])
        #expect(h.storage.stored.queue.count == 3)
    }

    @Test("queued loss counters become one telemetry_queue_loss event")
    func lossEvent() async throws {
        var limits = TelemetryLimits()
        limits.maxQueueEvents = 3
        let h = await enabled(limits: limits)
        for _ in 0..<5 { await h.client.appendForTesting(.activeDay) }
        await h.client.flush()
        let sent = try #require(try await batches(of: h.transport).first)
        #expect(sent.names.last == "telemetry_queue_loss")
        #expect(await h.client.pendingLosses == 0)
    }
}
