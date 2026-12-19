import LinePayTelemetry
import SwiftUI

// This file and LinePayApp.swift are the only app files that may import LinePayTelemetry.
// scripts/tests/test_telemetry_boundary.py enforces that, and that pay logic never does
// (docs/adr/0037-first-party-usage-telemetry.md).

private struct TelemetryControllerKey: EnvironmentKey {
    static let defaultValue: TelemetryController? = nil
}

extension EnvironmentValues {
    var linePayTelemetry: TelemetryController? {
        get { self[TelemetryControllerKey.self] }
        set { self[TelemetryControllerKey.self] = newValue }
    }
}

extension TelemetryController {
    /// UI-test launches and unit tests never send or store anything, even with local configuration.
    static func linePayLive() -> TelemetryController {
        live(suppress: ProcessInfo.processInfo.arguments.contains("--ui-testing"))
    }
}

/// The on-by-default switch. It is shown only in a build that carries telemetry configuration;
/// a build without it sends and stores nothing, so there is nothing to switch off.
struct UsageStatisticsSection: View {
    @Environment(\.linePayTelemetry) private var telemetry

    var body: some View {
        if let telemetry, telemetry.isAvailable {
            UsageStatisticsRows(telemetry: telemetry)
        }
    }
}

struct UsageStatisticsRows: View {
    let telemetry: TelemetryController

    var body: some View {
        Section {
            Toggle(
                isOn: Binding(
                    get: { telemetry.isEnabled }, set: { telemetry.setEnabled($0) })
            ) {
                Text("Share anonymous usage statistics")
                    .font(.body)
                    .foregroundStyle(LinePayColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("settings.share-usage-statistics")
            Text(
                String(
                    localized:
                        "App opens and how long you use the app, sent to our own server. Never your pay, hours, employer or documents. Not linked to you."
                )
            ).font(.footnote).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings.usage-statistics-note")
        } header: {
            Text(String(localized: "Usage statistics"))
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .textCase(nil)
                .foregroundStyle(LinePayColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
        }
    }
}
