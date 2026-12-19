# 0037 — First-party anonymous usage telemetry, on by default

Status: Accepted owner decision, December 19, 2026. Implemented on `feat/telemetry-factory`; no store build carries it until the release steps below are done.

## Decision

On 2026-12-19 the owner asked to set up telemetry across their app repos with analytics as the goal, and chose: telemetry **on by default** with an opt-out switch, delivered as pull requests merged when CI is green and the CI secrets are set. Then they said "add linepay". `AGENTS.md` rule 7 forbids a tracking SDK or pay-data backend "without a deliberate architecture decision". This record is that decision, and it is deliberately narrow.

Allowed:

- One **first-party** service, `https://telemetry.runlumi.app`, reached with `POST /v1/ingest` (protocol: `FACTORY.md` and `sdk/NATIVE.md` in the telemetry repository). No third-party analytics, attribution, crash or advertising SDK.
- **On by default** in a build that carries telemetry configuration, with no prompt, and a Settings switch "Share anonymous usage statistics" that the worker can turn off at any time. A build without configuration sends and stores nothing.
- Only these events: `first_open`, `session_start`, `session_end` (with `duration_seconds`), `active_day`, `telemetry_queue_loss` (with `dropped_count`). There is no general `track` call. Adding any other event, property or screen/feature name needs an amendment to this record and an allowlist of coarse names with enumerated values.
- Coarse context per batch: app id, environment, platform, app version, OS major.minor, device class, interface language (language only, no region) and an SDK label. The service derives an approximate country from the request itself and does not keep the IP address or user agent in its usage tables.
- Identity is a random install UUID (plus random session and event UUIDs) created on the device. It is not derived from hardware, advertising or account identifiers, is not linked to the worker, and is erased with the queue when the worker turns the switch off.

Never sent: any money amount, hours, pay rate, employer, union, agreement, paystub, benefit or work content, file name, free text, region beyond what the service derives itself, hardware or advertising identifiers, account identifiers.

## Boundaries that stay

- Wage, shift, agreement and paystub data stay device-local. No LinePaycheck account, no pay-data backend, no ads, no tracking.
- Rule 6 is unchanged: the rule engine (`LinePayDomain`, Android `:domain`) stays pure, with no network or analytics. Telemetry lives in separate modules (`apps/ios/Packages/LinePayTelemetry`, Android `:telemetry`) that pay logic cannot import. `scripts/tests/test_telemetry_boundary.py` enforces this and also limits which app files may touch the telemetry modules.
- Lifecycle recording is separate from the device-local activity ledger of [ADR 0013](0013-local-activity-and-diagnostic-export.md). That ledger still records milestone counts locally and is still never sent anywhere. The new switch does not read it and the ledger switch does not control it.
- The privacy text must match what ships: in-app privacy text, Settings, the user guide, the privacy policy page, store listings, the Apple App Privacy label and the Google Play Data safety form.

## Store disclosures

- Apple: "Data Not Linked to You: Usage Data (Product Interaction), Identifiers (Device ID)". Not used to track. `PrivacyInfo.xcprivacy` declares those two types, not linked, no tracking, purpose Analytics, plus the required-reason API the module uses (`UserDefaults`, reason `CA92.1`). The earlier "Data Not Collected" answer is historical evidence for 1.0.5 and must be changed in App Store Connect before a build with configured telemetry is submitted. This repository does not change a published label.
- Google Play Data safety: "App activity: App interactions" and "Device or other IDs", collected, not shared, encrypted in transit (HTTPS plus an AES-GCM envelope), users can request deletion by turning the switch off (the queue and install ID are erased on the device; server-side pseudonymous rows follow the service retention of about 90 days for events and 120 days for activity days). Android adds the `INTERNET` permission, which an earlier statement said the app does not have.
- Tracking: none. The install ID is per app and environment and is not shared with other apps.

## Identity, environment and counts

- One stable app id per platform app: iOS `com.streamentry.linepay` and Android `com.streamentry.linepay.android`. The two apps already use different ids and the iOS id must never change, so the Android id is not forced to match. Separate ids give per-platform DAU, WAU and MAU. The cost is two service pairs, not one.
- Environment `production` only for Release builds; Debug builds report `development`, and only when a developer has local configuration. Tests and UI-test launches never send.
- Service caps are 100 new app and environment pairs a day and 1000 in total. This change adds **2 production pairs** (`com.streamentry.linepay` and `com.streamentry.linepay.android`), plus at most 2 `development` pairs from developer machines that configure Debug builds.
- The ingestion key ships in every build and can be extracted, so events cannot be proven genuine. Numbers are directional.

## Build configuration

Secrets `TELEMETRY_ENDPOINT` (service base URL, `https://telemetry.runlumi.app`), `TELEMETRY_KEY` (the 32-byte AES-256 ingestion key as base64url, 43 characters, never the admin token) and `TELEMETRY_KID` (key id, 1 to 32 of `A-Za-z0-9_-`, for example `v1`) are read from the environment. `scripts/telemetry_config.py write` turns them into the gitignored `apps/ios/Config/Telemetry.local.xcconfig`; Gradle reads the same variables directly. Values are never printed or committed. Release archives for both apps are built locally (iOS `xcodebuild archive`, Android `scripts/build-android-release.sh`), not in GitHub Actions, so the variables must be exported in the release shell; the GitHub Actions workflows only run tests and unsigned builds and carry no telemetry configuration. The release scripts refuse to build without them unless the operator explicitly opts out.

## Alternatives considered

- **Opt-in:** far fewer events, because few workers open Settings. Rejected by the owner.
- **Third-party analytics SDK:** faster, but sends data to another company and needs tracking disclosures. Rejected.
- **Extending the local ledger with an upload:** mixes a worker-visible local diagnostic with a collector and would make its "never sent" claim false. Rejected; the two stay separate.
- **A web client for `apps/web`:** deferred, see below.

## Web

`apps/web` is a `noindex` development preview that already keeps its own device-local activity ledger, has no build step or bundler for the TypeScript client, and no runtime dependency. It is not a store product. It is left out of this change; its "no analytics collector" statements stay true. If it becomes a public product, add the TypeScript `startWeb` client with Global Privacy Control and Do Not Track always disabling it, a visible opt-out and, if a CSP is added, a `connect-src` entry, by amending this record.

## Consequences

- "No network permission", "Data Not Collected" and "nothing is sent to a collector" claims that spoke about the whole app became false and were rewritten to the narrower true claim: pay data never leaves the device; anonymous usage statistics go to our own server unless turned off. Historical evidence records keep what was true when written, with a dated note.
- App Review sees a network call on a build that previously had none beyond StoreKit.
- Release gate: before submitting, confirm the App Privacy label and the Play Data safety form match this record, and run `scripts/telemetry_config.py verify` against the built app.

## Review

Review after the first month of production data, or sooner if App Review objects, the service nears its caps, or workers ask for it to be off by default.
