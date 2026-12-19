import Foundation
import LinePayTelemetry
import SwiftUI
import Testing
import UIKit
import ViewInspector

@testable import LinePay
@testable import LinePayTelemetry

/// The app side of docs/adr/0037-first-party-usage-telemetry.md: default-on configuration, the Settings
/// switch, UIKit lifecycle, privacy text and the guarantee that tests never send.
private final class AppMemoryStorage: TelemetryStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var state = TelemetryState()
    var stored: TelemetryState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }
    func load() -> TelemetryState { stored }
    func save(_ newState: TelemetryState) throws {
        lock.lock()
        state = newState
        lock.unlock()
    }
    func clear() {
        lock.lock()
        state = TelemetryState()
        lock.unlock()
    }
}

/// Always offline, so batches stay queued where the test can see them. It never touches the network.
private struct OfflineTransport: TelemetryTransport {
    func send(_ body: Data, to url: URL) async throws -> TelemetryResponse {
        throw URLError(.notConnectedToInternet)
    }
}

private final class AppConsent: TelemetryConsentStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: ConsentDecision = .notAsked
    var decision: ConsentDecision {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
    func set(_ decision: ConsentDecision) {
        lock.lock()
        value = decision
        lock.unlock()
    }
}

@Suite("Usage statistics (first-party telemetry)")
@MainActor
struct TelemetryAppTests {
    /// The published wire-vector key. Not a real ingestion key.
    private static let configuration: [String: Any] = [
        "LinePayTelemetryEndpoint": "telemetry.example.test",
        "LinePayTelemetryKey": "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8",
        "LinePayTelemetryKeyID": "v1",
        "LinePayTelemetryEnvironment": "development",
    ]

    private func text<V: View>(_ view: V) throws -> String {
        try view.inspect().findAll(ViewType.Text.self).map { try $0.string() }.joined(
            separator: "\n")
    }

    private func configured(
        storage: AppMemoryStorage = AppMemoryStorage(), consent: AppConsent = AppConsent(),
        center: NotificationCenter = NotificationCenter()
    ) -> TelemetryController {
        TelemetryController.make(
            info: Self.configuration, bundleIdentifier: "com.streamentry.linepay",
            consent: consent, storage: storage, transport: OfflineTransport(), center: center,
            isApplicationActive: { false })
    }

    private func waitUntil(_ condition: @escaping @Sendable () -> Bool) async -> Bool {
        for _ in 0..<2000 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    @Test func testsAndUITestLaunchesNeverSendOrStoreAnything() async {
        // This process hosts XCTest, so even a fully configured build is inert here.
        let live = TelemetryController.live()
        #expect(live.isAvailable == false)
        #expect(live.isEnabled == false)
        let suppressed = TelemetryController.live(environment: [:], suppress: true)
        #expect(suppressed.isAvailable == false)
        live.start()
        await live.settle()
        #expect(live.isEnabled == false)
    }

    @Test func infoPlistCarriesTheFourBuildKeysAndNeverUnexpandedPlaceholders() throws {
        for key in [
            "LinePayTelemetryEndpoint", "LinePayTelemetryKey", "LinePayTelemetryKeyID",
            "LinePayTelemetryEnvironment",
        ] {
            let value = try #require(
                Bundle.main.object(forInfoDictionaryKey: key) as? String, "\(key)")
            #expect(!value.hasPrefix("$("), "\(key) was not expanded by the build")
        }
        let environment =
            Bundle.main.object(forInfoDictionaryKey: "LinePayTelemetryEnvironment") as? String
        #expect(environment == "development", "the test host is a Debug build")
    }

    @Test func settingsSwitchIsOnByDefaultAndTurnsOffAndPersists() throws {
        let consent = AppConsent()
        let controller = configured(consent: consent)
        #expect(controller.isAvailable)
        #expect(controller.isEnabled, "on by default")
        let view = UsageStatisticsRows(telemetry: controller)
        let content = try text(view)
        #expect(content.contains("Usage statistics"))
        #expect(content.contains("Share anonymous usage statistics"))
        #expect(content.contains("Never your pay, hours, employer or documents"))
        let toggle = try view.inspect().find(ViewType.Toggle.self)
        #expect(try toggle.isOn())
        try toggle.tap()
        #expect(controller.isEnabled == false)
        #expect(consent.decision == .denied)
    }

    @Test func buildWithoutConfigurationOffersNoSwitchBecauseNothingIsSent() {
        #expect(TelemetryController.unavailable.isAvailable == false)
        #expect(TelemetryController.unavailable.isEnabled == false)
    }

    @Test func uikitNotificationsDriveSessionsAndOptOutErasesThem() async throws {
        let storage = AppMemoryStorage()
        let center = NotificationCenter()
        let controller = configured(storage: storage, center: center)
        controller.start()
        await controller.settle()
        #expect(storage.stored.queue.map(\.name) == ["first_open"])

        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(await waitUntil { storage.stored.queue.map(\.name).contains("session_start") })
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        #expect(await waitUntil { storage.stored.queue.map(\.name).contains("session_end") })
        #expect(storage.stored.installID != nil)

        controller.setEnabled(false)
        await controller.settle()
        #expect(storage.stored == TelemetryState())
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(50))
        #expect(storage.stored == TelemetryState(), "an opted-out app records nothing")
    }

    @Test func privacyTextStatesWhatIsSentAndWhatIsNot() throws {
        let policy = try text(LegalTextView(kind: .privacy))
        for phrase in [
            "Anonymous usage statistics", "unless you turn it off in Settings", "app opens",
            "how long you use the app", "random install ID", "not linked to you",
            "not used for tracking",
            "never include your pay, hours, employer, agreement or paystub",
            "No advertising, tracking or third-party analytics SDK is included",
            "erases anything not yet sent",
        ] {
            #expect(policy.contains(phrase), "\(phrase)")
        }
        #expect(!policy.contains("No advertising or behavioral analytics SDK is included"))
        let local = try text(PrivacyDataView(model: AppModel()))
        #expect(local.contains("Share anonymous usage statistics"))
        #expect(local.contains("not linked to you, not used for tracking"))
        #expect(local.contains("this ledger is never sent anywhere"))
        #expect(!local.contains("nothing is sent to a collector"))
    }
}
