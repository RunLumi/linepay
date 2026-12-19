import Foundation
import Testing

@testable import LinePayTelemetry

final class MemoryConsent: TelemetryConsentStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: ConsentDecision
    private var writes = 0
    init(_ initial: ConsentDecision = .notAsked) { value = initial }
    var decision: ConsentDecision {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
    var writeCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return writes
    }
    func set(_ decision: ConsentDecision) {
        lock.lock()
        value = decision
        writes += 1
        lock.unlock()
    }
}

/// Stands in for the UIKit observer so the controller can be tested on any host.
@MainActor
final class FakeLifecycle: TelemetryLifecycleControlling {
    private(set) var starts: [Bool] = []
    private(set) var stops = 0
    private(set) var running = false
    func start(isApplicationActive: Bool) {
        starts.append(isApplicationActive)
        running = true
    }
    func stop() {
        stops += 1
        running = false
    }
}

@MainActor
private struct Rig {
    let harness: ClientHarness
    let consent: MemoryConsent
    let lifecycle = FakeLifecycle()
    let controller: TelemetryController

    init(consent initial: ConsentDecision = .notAsked, appIsActive: Bool = false) {
        harness = ClientHarness(transport: FakeTransport(Array(repeating: .fail, count: 50)))
        consent = MemoryConsent(initial)
        controller = TelemetryController(
            client: harness.client, consent: consent, lifecycle: lifecycle,
            isApplicationActive: { appIsActive }
        )
    }

    func names() async -> [String] { await harness.client.queuedEvents().map(\.name) }
}

@MainActor
@Suite("Controller")
struct ControllerTests {
    @Test("a build without configuration is inert and records no consent")
    func unavailable() async throws {
        let consent = MemoryConsent()
        let controller = TelemetryController.unavailable(consent: consent)
        #expect(controller.isAvailable == false)
        #expect(controller.isEnabled == false)
        controller.start()
        controller.setEnabled(true)
        await controller.settle()
        #expect(controller.isEnabled == false)
        #expect(consent.writeCount == 0)
    }

    @Test("a configured build collects from first launch with no prompt (owner decision, ADR 0037)")
    func onByDefault() async throws {
        let rig = Rig(appIsActive: true)
        #expect(rig.controller.isAvailable)
        #expect(rig.controller.isEnabled)
        rig.controller.start()
        await rig.controller.settle()
        #expect(await rig.names() == ["first_open"])
        #expect(rig.lifecycle.starts == [true])
        #expect(await rig.harness.client.isEnabled)
        // No choice is written on the worker's behalf: the default stays until they flip the switch.
        #expect(rig.consent.decision == .notAsked)
        #expect(rig.consent.writeCount == 0)
    }

    @Test(
        "turning the default off persists, wipes the queue and install id, and survives a relaunch")
    func defaultTurnedOffPersists() async throws {
        let rig = Rig(appIsActive: true)
        rig.controller.start()
        await rig.controller.settle()
        let client = rig.harness.client
        rig.controller.setEnabled(false)
        await rig.controller.settle()
        #expect(rig.consent.decision == .denied)
        #expect(await client.queuedEvents().isEmpty)
        #expect(await client.installationIDForPrivacy() == nil)
        #expect(rig.harness.storage.stored == TelemetryState())
        #expect(rig.lifecycle.running == false)

        let relaunched = TelemetryController(
            client: client, consent: rig.consent, lifecycle: FakeLifecycle(),
            isApplicationActive: { true })
        #expect(relaunched.isEnabled == false)
    }

    @Test("a process hosting XCTest or a UI-test launch gets an inert controller")
    func inertUnderTests() {
        #expect(
            TelemetryController.isHostingTests([
                "XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration"
            ]))
        #expect(TelemetryController.isHostingTests(["XCTestBundlePath": "/tmp/x.xctest"]))
        #expect(TelemetryController.isHostingTests([:]) == false)
        let hosted = TelemetryController.live(
            environment: ["XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration"])
        #expect(hosted.isAvailable == false)
        #expect(hosted.isEnabled == false)
        let suppressed = TelemetryController.live(environment: [:], suppress: true)
        #expect(suppressed.isAvailable == false)
        #expect(suppressed.isEnabled == false)
    }

    @Test("an explicit earlier opt-out stays off and wipes leftovers")
    func deniedStaysOff() async throws {
        let rig = Rig(consent: .denied, appIsActive: true)
        rig.controller.start()
        await rig.controller.settle()
        #expect(rig.controller.isEnabled == false)
        #expect(await rig.names().isEmpty)
        #expect(rig.harness.storage.clearCount == 1)
        #expect(rig.lifecycle.starts.isEmpty)
    }

    @Test("start is idempotent")
    func startOnce() async throws {
        let rig = Rig(consent: .granted, appIsActive: true)
        rig.controller.start()
        rig.controller.start()
        await rig.controller.settle()
        #expect(rig.lifecycle.starts.count == 1)
        #expect(await rig.names() == ["first_open"])
    }

    @Test("turning it back on after an opt-out starts collecting and persists the choice")
    func optIn() async throws {
        let rig = Rig(consent: .denied, appIsActive: true)
        rig.controller.start()
        #expect(rig.controller.isEnabled == false)
        rig.controller.setEnabled(true)
        #expect(rig.controller.isEnabled)
        #expect(rig.consent.decision == .granted)
        await rig.controller.settle()
        #expect(await rig.names() == ["first_open"])
        #expect(rig.lifecycle.starts == [true])
    }

    @Test("opting out clears the queue, persists the choice and stops the lifecycle observer")
    func optOut() async throws {
        let rig = Rig(consent: .granted, appIsActive: true)
        rig.controller.start()
        await rig.controller.settle()
        #expect(rig.lifecycle.running)
        rig.controller.setEnabled(false)
        #expect(rig.controller.isEnabled == false)
        #expect(rig.lifecycle.running == false)
        #expect(rig.consent.decision == .denied)
        await rig.controller.settle()
        #expect(await rig.names().isEmpty)
        #expect(rig.harness.storage.stored == TelemetryState())
        #expect(await rig.harness.transport.bodies.isEmpty)
    }

    @Test("repeating the current choice changes nothing")
    func repeatedChoice() async throws {
        let rig = Rig(consent: .granted)
        rig.controller.start()
        await rig.controller.settle()
        let writes = rig.consent.writeCount
        rig.controller.setEnabled(true)
        await rig.controller.settle()
        #expect(rig.consent.writeCount == writes)
        #expect(await rig.names() == ["first_open"])
    }

    @Test("rapid toggling is applied in order")
    func rapidToggling() async throws {
        let rig = Rig(appIsActive: false)
        rig.controller.start()
        rig.controller.setEnabled(true)
        rig.controller.setEnabled(false)
        rig.controller.setEnabled(true)
        await rig.controller.settle()
        #expect(rig.controller.isEnabled)
        #expect(await rig.harness.client.isEnabled)
        #expect(await rig.names() == ["first_open"])
        rig.controller.setEnabled(false)
        await rig.controller.settle()
        #expect(await rig.harness.client.isEnabled == false)
    }
}

@MainActor
@Suite("Controller factory")
struct ControllerFactoryTests {
    private let info: [String: Any] = [
        TelemetryConfiguration.endpointInfoKey: testEndpoint,
        TelemetryConfiguration.keyInfoKey: vectorKey,
        TelemetryConfiguration.keyIDInfoKey: "v1",
        TelemetryConfiguration.environmentInfoKey: "production",
    ]

    @Test("missing configuration or a bad bundle identifier yields an inert controller")
    func inert() {
        let none = TelemetryController.make(
            info: [:], bundleIdentifier: "com.streamentry.linepay",
            consent: MemoryConsent(.granted), isApplicationActive: { false })
        #expect(none.isAvailable == false)
        #expect(none.isEnabled == false)  // consent cannot enable what is not built in

        let noBundle = TelemetryController.make(
            info: info, bundleIdentifier: nil, consent: MemoryConsent(),
            isApplicationActive: { false }
        )
        #expect(noBundle.isAvailable == false)

        let badBundle = TelemetryController.make(
            info: info, bundleIdentifier: "Not A Valid Id!", consent: MemoryConsent(),
            isApplicationActive: { false })
        #expect(badBundle.isAvailable == false)
    }

    #if canImport(UIKit)
        @Test("a configured build is available and on by default")
        func configured() {
            let consent = MemoryConsent()
            let controller = TelemetryController.make(
                info: info, bundleIdentifier: "Com.StreamEntry.LinePay", consent: consent,
                storage: MemoryStorage(), transport: FakeTransport(), center: NotificationCenter(),
                isApplicationActive: { false })
            #expect(controller.isAvailable)
            #expect(controller.isEnabled)
            #expect(consent.writeCount == 0)
        }
    #endif

    @Test("live() in a process without telemetry configuration is inert")
    func liveWithoutConfiguration() {
        let controller = TelemetryController.live(bundle: .main, environment: [:])
        #expect(controller.isAvailable == false)
    }
}
