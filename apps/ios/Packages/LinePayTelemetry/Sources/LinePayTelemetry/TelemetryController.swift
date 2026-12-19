import Foundation
import Observation

#if canImport(UIKit)
    import UIKit
#endif

/// The one object the app touches. Build it once at launch, call `start()`, and show the Settings
/// switch from `isEnabled` / `setEnabled(_:)`.
///
/// A build that has no valid endpoint, key, key id and environment gets an inert controller:
/// `isAvailable` is false, nothing is stored and nothing is sent. A configured build is on by
/// default (owner decision 2026-12-19, docs/adr/0037-first-party-usage-telemetry.md) until the
/// worker turns the switch off. The saved choice is read before the client is touched.
@MainActor
@Observable
public final class TelemetryController {
    /// True only when this build carries a valid configuration.
    public let isAvailable: Bool
    /// True in a configured build unless the worker turned it off.
    public private(set) var isEnabled: Bool

    @ObservationIgnored private let client: TelemetryClient?
    @ObservationIgnored private let consent: any TelemetryConsentStore
    @ObservationIgnored private let lifecycle: (any TelemetryLifecycleControlling)?
    @ObservationIgnored private let isApplicationActive: @MainActor () -> Bool
    @ObservationIgnored private var started = false
    @ObservationIgnored private var pending: Task<Void, Never>?

    init(
        client: TelemetryClient?,
        consent: any TelemetryConsentStore,
        lifecycle: (any TelemetryLifecycleControlling)?,
        isApplicationActive: @escaping @MainActor () -> Bool
    ) {
        self.client = client
        self.consent = consent
        self.lifecycle = lifecycle
        self.isApplicationActive = isApplicationActive
        isAvailable = client != nil && lifecycle != nil
        isEnabled = client != nil && lifecycle != nil && consent.decision.allowsCollection
    }

    /// A controller that never sends or stores anything, as in a build without configuration.
    public static var unavailable: TelemetryController {
        unavailable(consent: UserDefaultsConsentStore())
    }

    /// Reads the build configuration from the app's Info.plist. Returns an inert controller when
    /// the build has none, when `suppress` is true (UI-test launches) and when XCTest is injected
    /// into the process (unit tests hosted by the app), so those runs never send or store anything.
    public static func live(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        suppress: Bool = false
    ) -> TelemetryController {
        if suppress || isHostingTests(environment) { return unavailable }
        #if canImport(UIKit)
            return make(
                info: bundle.infoDictionary, bundleIdentifier: bundle.bundleIdentifier,
                isApplicationActive: { UIApplication.shared.applicationState == .active })
        #else
            return unavailable
        #endif
    }

    static func make(
        info: [String: Any]?,
        bundleIdentifier: String?,
        consent: (any TelemetryConsentStore)? = nil,
        storage: (any TelemetryStorage)? = nil,
        transport: (any TelemetryTransport)? = nil,
        center: NotificationCenter = .default,
        isApplicationActive: @escaping @MainActor () -> Bool
    ) -> TelemetryController {
        let store = consent ?? UserDefaultsConsentStore()
        let app = bundleIdentifier?.lowercased()
        guard let configuration = TelemetryConfiguration.load(info: info),
            let app, isAppIdentifier(app)
        else {
            return unavailable(consent: store)
        }
        let client = TelemetryClient(
            configuration: configuration,
            app: app,
            metadata: .current(info: info),
            storage: storage
                ?? FileTelemetryStorage(
                    directory: FileTelemetryStorage.defaultDirectory(
                        environment: configuration.environment)),
            transport: transport ?? URLSessionTelemetryTransport()
        )
        #if canImport(UIKit)
            let lifecycle: (any TelemetryLifecycleControlling)? = TelemetryLifecycle(
                client: client, center: center)
        #else
            let lifecycle: (any TelemetryLifecycleControlling)? = nil
        #endif
        return TelemetryController(
            client: client, consent: store, lifecycle: lifecycle,
            isApplicationActive: isApplicationActive)
    }

    /// XCTest sets these in a host app it injects unit tests into.
    static func isHostingTests(_ environment: [String: String]) -> Bool {
        environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
    }

    static func unavailable(consent: any TelemetryConsentStore) -> TelemetryController {
        TelemetryController(
            client: nil, consent: consent, lifecycle: nil, isApplicationActive: { false })
    }

    /// Applies the saved choice. Idempotent. No choice on file means on; an earlier opt-out means
    /// the client stays off and wipes anything left in storage.
    public func start() {
        guard !started, let client, let lifecycle else { return }
        started = true
        let enable = isEnabled
        enqueue { [self] in
            await client.setEnabled(enable)
            if enable, isEnabled { lifecycle.start(isApplicationActive: isApplicationActive()) }
        }
    }

    /// The worker's choice. Turning it off is applied at once and persists: events stop, the queue
    /// and install id are erased, in-flight sends are cancelled. Turning it back on starts a new
    /// install.
    public func setEnabled(_ value: Bool) {
        guard let client, let lifecycle, value != isEnabled else { return }
        isEnabled = value
        consent.set(value ? .granted : .denied)
        if !value { lifecycle.stop() }
        enqueue { [self] in
            await client.setEnabled(value)
            if value, isEnabled { lifecycle.start(isApplicationActive: isApplicationActive()) }
        }
    }

    /// Waits for queued consent changes to be applied. For tests.
    func settle() async { await pending?.value }

    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = pending
        pending = Task {
            await previous?.value
            await work()
        }
    }

    private static func isAppIdentifier(_ text: String) -> Bool {
        guard (1...128).contains(text.utf8.count) else { return false }
        return text.utf8.enumerated().allSatisfy { index, byte in
            let alphanumeric =
                (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z"))
                || (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
            return alphanumeric
                || (index > 0
                    && (byte == UInt8(ascii: ".") || byte == UInt8(ascii: "_")
                        || byte == UInt8(ascii: "-")))
        }
    }
}
