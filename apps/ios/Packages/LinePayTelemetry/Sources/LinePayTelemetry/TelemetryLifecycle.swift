import Foundation

/// What the controller needs from a lifecycle observer, so it can be tested without UIKit.
@MainActor
protocol TelemetryLifecycleControlling: AnyObject {
    func start(isApplicationActive: Bool)
    func stop()
}

#if canImport(UIKit)
    import UIKit

    /// Runs a unit of work that may outlive the app's move to the background.
    @MainActor
    protocol TelemetryBackgroundRunner {
        func run(_ work: @escaping @Sendable () async -> Void)
    }

    /// Asks iOS for a short extension, so a session's last batch has a chance to leave the device.
    @MainActor
    struct UIApplicationBackgroundRunner: TelemetryBackgroundRunner {
        func run(_ work: @escaping @Sendable () async -> Void) {
            let application = UIApplication.shared
            var identifier = UIBackgroundTaskIdentifier.invalid
            identifier = application.beginBackgroundTask(withName: "LinePayTelemetryFlush") {
                application.endBackgroundTask(identifier)
            }
            Task(priority: .utility) {
                await work()
                await MainActor.run { application.endBackgroundTask(identifier) }
            }
        }
    }

    /// Turns UIApplication notifications into session events. It only listens while telemetry is
    /// enabled.
    ///
    /// Becoming active starts a session, entering the background ends it, and a slow timer reports
    /// a UTC date change under a session that stays open. Every call into the client runs in its
    /// own task, so the main thread never waits on telemetry. A hard kill can still lose
    /// `session_end`; the client recovers it on the next launch.
    @MainActor
    final class TelemetryLifecycle: TelemetryLifecycleControlling {
        private let client: TelemetryClient
        private let center: NotificationCenter
        private let heartbeatInterval: TimeInterval
        private let background: any TelemetryBackgroundRunner
        private var observers: [any NSObjectProtocol] = []
        private var heartbeatTask: Task<Void, Never>?

        init(
            client: TelemetryClient, center: NotificationCenter = .default,
            heartbeatInterval: TimeInterval = 60,
            background: any TelemetryBackgroundRunner = UIApplicationBackgroundRunner()
        ) {
            self.client = client
            self.center = center
            self.heartbeatInterval = heartbeatInterval
            self.background = background
        }

        var isRunning: Bool { !observers.isEmpty }

        func start(isApplicationActive: Bool) {
            if observers.isEmpty {
                observe(UIApplication.didBecomeActiveNotification) { $0.didBecomeActive() }
                observe(UIApplication.didEnterBackgroundNotification) { $0.didEnterBackground() }
            }
            if isApplicationActive { didBecomeActive() }
        }

        func stop() {
            for token in observers { center.removeObserver(token) }
            observers = []
            heartbeatTask?.cancel()
            heartbeatTask = nil
        }

        private func observe(
            _ name: Notification.Name, _ handler: @escaping @MainActor (TelemetryLifecycle) -> Void
        ) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated {
                    if let self { handler(self) }
                }
            }
            observers.append(token)
        }

        private func didBecomeActive() {
            let client = client
            Task(priority: .utility) { await client.foreground() }
            guard heartbeatTask == nil else { return }
            let interval = heartbeatInterval
            heartbeatTask = Task(priority: .utility) {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(interval))
                    if Task.isCancelled { break }
                    await client.heartbeat()
                }
            }
        }

        private func didEnterBackground() {
            heartbeatTask?.cancel()
            heartbeatTask = nil
            let client = client
            background.run { await client.background() }
        }
    }
#endif
