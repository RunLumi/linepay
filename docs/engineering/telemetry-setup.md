# Telemetry setup

How to set up first-party usage statistics the right way. Root rule 7 and [ADR 0037](../adr/0037-first-party-usage-telemetry.md) are the contract; this page is the checklist. Canonical guide for every product: <https://github.com/RunLumi/telemetry/blob/main/docs/ADOPTING.md>.

## Policy and privacy boundary

1. On by default in a configured build, no prompt. Settings has "Share anonymous usage statistics". Off wipes the queue and install id and stays off; on again makes a new id. A build without config stores and sends nothing. Tests and UI-test launches never send.
2. Never send pay, hours, rates, employer, union, agreement, paystub, file or free-text data, or hardware, advertising or account ids.
3. Telemetry code lives only in `apps/ios/Packages/LinePayTelemetry` and Android `:telemetry`. `LinePayDomain`, `:domain` and `:backup` never import or depend on it, and Android holds only `INTERNET`. Tests enforce it: `scripts/tests/test_telemetry_boundary.py` (`test_domain_sources_have_no_network_or_telemetry`, plus an allowlist of app files: `LinePayApp.swift`, `TelemetrySettings.swift`) and `test_telemetry_boundary_android.py` (only `:app` depends on `:telemetry`; app files `AppTelemetry.kt`, `LinePaycheckApplication.kt`). Do not widen an allowlist to pass a test; ask the owner.

## Events

4. Allowlist only: `first_open`, `session_start`, `session_end` (`duration_seconds`), `active_day`, `telemetry_queue_loss` (`dropped_count`). No general `track` call and no string properties.
5. A new event or property needs owner approval first. Then change together: an ADR 0037 amendment with coarse, enumerated names; `TelemetryModels.swift` and `TelemetryModels.kt`; the closed-vocabulary tests (`test_event_vocabulary_is_exactly_the_documented_one`, `test_telemetry_event_vocabulary_is_closed`); the privacy manifest; store labels in the release docs; the user guide privacy page; the claim register. Update the website privacy page by hand (item 11). A wire-format change also needs `shared/contracts/telemetry/wire-vector-v1.json` and its Android copy kept identical.

## Configuration reaches builds

6. Three variables, same on both platforms:

| Variable | Format |
|---|---|
| `TELEMETRY_ENDPOINT` | Base URL, `https://telemetry.runlumi.app` |
| `TELEMETRY_KEY` | Shared ingestion key, base64url, 43 characters. Never the admin token |
| `TELEMETRY_KID` | Key id, 1 to 32 of `A-Za-z0-9_-` |

7. iOS: export them in the release shell, run `python3 scripts/telemetry_config.py write` (writes the gitignored `apps/ios/Config/Telemetry.local.xcconfig`; `check` reports whether it is configured), run `xcodebuild archive`, then `python3 scripts/telemetry_config.py verify <archive>/Products/Applications/LinePay.app`. Release reports `production`, Debug `development`.
8. Android: export them, then `bash scripts/build-android-release.sh`. It refuses a missing or malformed value without printing it. `LINEPAY_ALLOW_UNCONFIGURED_TELEMETRY=1` builds a telemetry-free binary on purpose; set it only when the owner says so. Gradle also takes `linepay.telemetry.endpoint|key|kid` properties; invalid values leave the fields empty and the app sends nothing.
9. Release archives and bundles are built locally, not in GitHub Actions. Workflows carry no telemetry config and must not. Never export the variables in simulator, emulator, Maestro, smoke or test shells. Tests use the published vector in `shared/contracts/telemetry/wire-vector-v1.json`. Never print, log, commit or hardcode a value, and never read the owner's key backups. If a real value is missing, stop and ask.

## Tests

```bash
python3 -m unittest discover -s scripts/tests -p 'test_telemetry*.py'   # boundary, claims, config script
(cd apps/ios/Packages/LinePayTelemetry && swift test --parallel)        # Swift package
bash scripts/agent-verify.sh quick   # all script tests plus the package tests above
bash scripts/check-ios.sh            # also runs the package tests
apps/android/gradlew -p apps/android --no-daemon --dependency-verification strict :telemetry:test
bash scripts/check-android.sh unit   # includes AppTelemetryTest, NOT :telemetry:test
```

Run the Gradle line with the JDK 21 and Android SDK environment that `scripts/check-android.sh` sets.

## Identity, web, store and privacy text

10. App ids: iOS `com.streamentry.linepay` (never change it), Android `com.streamentry.linepay.android`. They differ on purpose. The service accepts 100 new app and environment pairs a day and 1000 in total, so do not add products casually.
11. Store labels: App Store privacy in [app-store.md](../release/app-store.md) (Data Not Linked to You: Usage Data, Device ID; no tracking), Play Data safety in [android-play.md](../release/android-play.md). The owner enters store forms by hand. The privacy page `https://linepaycheck.com/privacy` is hosted outside this repo; update it by hand and get owner approval before a build with telemetry ships. Never write "no network", "Data Not Collected" or "no tracking" in any copy.
12. `apps/web` is out of scope: a `noindex` development preview with its own local ledger, no build step, not a store product. Its "no analytics collector" claims stay true. If it goes public, amend the ADR first (Global Privacy Control and Do Not Track must disable it).

## Do not

- Add a third-party analytics, crash, attribution or ad SDK.
- Add a `track(anything)` API, event, property or screen name without owner approval and the ADR amendment.
- Import telemetry from pay logic, or read pay data or the local activity ledger ([ADR 0013](../adr/0013-local-activity-and-diagnostic-export.md)) from telemetry. The ledger is never sent.
- Use a real key in tests, previews or screenshots, or set the opt-out variable without being told.
- Call telemetry done without stating what was not checked: real devices, signed builds, a live send, store form entry, native review of translations.
