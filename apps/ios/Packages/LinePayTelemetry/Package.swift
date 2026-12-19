// swift-tools-version: 6.3

import PackageDescription

// First-party anonymous usage statistics (docs/adr/0037-first-party-usage-telemetry.md).
// This package must never depend on, or be imported by, LinePayDomain or any pay logic.
// scripts/tests/test_telemetry_boundary.py enforces both directions.
let package = Package(
    name: "LinePayTelemetry",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "LinePayTelemetry", targets: ["LinePayTelemetry"])
    ],
    targets: [
        .target(name: "LinePayTelemetry"),
        .testTarget(
            name: "LinePayTelemetryTests",
            dependencies: ["LinePayTelemetry"]
        ),
    ]
)
