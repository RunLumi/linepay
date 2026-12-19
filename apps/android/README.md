# LinePaycheck Android

Android 1.1.0 (3) and later use the display name **Paycheck Audit**, matching the iPhone app and the owner's
December 12, 2026 choice (ADR 0033's brand; it supersedes the interim Lineman Pay label), while preserving
`com.streamentry.linepay.android`. See [Play release and signing recovery](../../docs/release/android-play.md).

From 1.1.1 (4) the launcher icon is an adaptive icon built from the Paycheck Audit logo
(`apps/ios/App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`): the artwork sits in the
central 72dp safe zone of a 108dp layer, with its teal edge extended to fill the rest.

The owner authorized native Android for the v2 work on October 16, 2026. The client uses Kotlin
and Jetpack Compose. Payroll data remains in app-private local storage; the app has no LinePaycheck
account, pay-data backend, ad or third-party analytics SDK, or Android automatic backup. The only network
use is first-party anonymous usage statistics (see below), which is why the app holds the `INTERNET` permission.

## Usage statistics

The separate pure-JVM `:telemetry` module sends five lifecycle events (`first_open`, `session_start`,
`session_end`, `active_day`, `telemetry_queue_loss`) to our own server at `https://telemetry.runlumi.app`
([ADR 0037](../../docs/adr/0037-first-party-usage-telemetry.md)). It is on by default and Settings has a
"Share anonymous usage statistics" switch; turning it off stops sending and erases the unsent queue and the
random install ID. Events carry only the app id, environment, platform, app version, OS version, phone or
tablet, language, a random install ID and a duration. They never carry pay, hours, employer, agreement,
document or file content, free text, or hardware or advertising IDs. Only `:app` may depend on `:telemetry`;
`scripts/tests/test_telemetry_boundary_android.py` enforces that.

Build configuration comes from the Gradle properties `linepay.telemetry.endpoint`, `linepay.telemetry.key` and
`linepay.telemetry.kid`, or the environment variables `TELEMETRY_ENDPOINT` (a base URL such as
`https://telemetry.runlumi.app`), `TELEMETRY_KEY` (the 32-byte AES-256 ingestion key as base64url, 43
characters) and `TELEMETRY_KID` (1 to 32 of `A-Za-z0-9_-`, for example `v1`). Debug builds report as
`development` and release builds as `production`. A build without valid values is inert: the switch is shown
off and disabled, nothing is stored and nothing is sent. Instrumented UI tests are always inert.

## Current product slice

- `domain` contains the independent exact-money configured-pay, benefit, calendar-period, gross
  comparison, and earnings/hour comparison engines, plus a restricted weekly reference engine.
  Configured-pay provenance remains
  `linepay.android.configured-pay/1`; this does not claim parity with the Swift engine or complete
  legal coverage.
- `app` provides pay-rule setup, exact-time work entry with explicit unpaid breaks and payroll
  timezone, expected pay, source-period-confirmed gross checks, a saved-check history, and local
  settings. Saved checks keep the work/rule/source facts and result that were used at the time.
- A versioned `AtomicFile` stores worker data in the app sandbox. Android cloud backup is disabled.
  The separate device-local activity ledger is opt-in and excluded from pay-data backups.
- Complete-workweek reviews can be prepared from explicitly selected saved paycheck periods. Their
  versioned receipts freeze the selected period, work, rule, remuneration, input and result evidence;
  they stay separate from paycheck gross and never clear a saved `Needs review` verdict.
- Employer-contribution reviews accept an explicit fund identifier, period, source rules and
  eligible hour/day/earnings/fixed-period segments. Optional confirmed statement values compare
  only within the same scope. Schema 4 retains separate, replay-validated receipts and appended
  revisions through local storage and encrypted backups; wages and paycheck checks are unchanged.
  Caps, eligibility exceptions and remittance timing are not verified. See
  [the receipt decision](../../docs/adr/0035-android-confirmed-benefit-receipts.md).
- The Files picker supports password-protected manual pay-data backup and an explicit review before
  replacing local data. Diagnostic export contains only opt-in coarse usage counts, not wages or
  pay dates.
- User confirmation can remove review reasons only for the stated configured-rule scope. Weekly
  receipts are a separate restricted reference; agreement applicability, eligibility and unconfigured
  rules are not inferred or verified.

This is a first Android vertical slice, not full feature parity. Android OCR/voice/StoreKit, line-level
paystub entry, broader weekly legal coverage, multiple employer profiles, Spanish localization, and
Play distribution remain outside this tested slice. App Store release evidence remains an iOS gate.

## Restricted weekly reference milestone

`WeeklyRegularRateCalculator` is a pure domain implementation of the existing
[weekly reference v2](../../shared/contracts/weekly/README.md) behavior. Its provenance is
`linepay.android.weekly-regular-rate/3`. The caller must provide the employer's explicit start
instant and timezone for a fixed 168-hour workweek, separately confirm one employer, complete work,
all payment classifications, and the restricted covered/nonexempt hourly applicability. A calendar
paycycle supplies none of those confirmations. Unknown premium treatment refuses calculation.

The engine retains exact worked seconds or explicit decimal hours, immutable input facts, separately
classified remuneration, a regular-rate display, additional premium and deterministic allocation
amounts with exact basis numerators. Monetary fractions round only at the declared output boundary;
the displayed regular rate does not feed another calculation. Confirmed noncreditable work premiums
are includable without credit. Explicit exclusions stay cash without becoming regular-rate pay.
No payment classification, exclusion or legal applicability is inferred from a name or clock record.

The original v2 corpus supplies seven independently stated amounts/allocations and ten refusal cases;
the [v3 allocation cases](../../shared/contracts/weekly/reference-v3.json) add three zero-basis positions
without changing those earlier vectors. Android begins with the corrected v3 semantics and has no
historical Android weekly receipts to migrate.
Focused Android regressions also cover threshold seconds, half-cent ties, credit before rounding,
rounding modes, residual conservation with zero-basis periods, immutable inputs and fixed-duration
DST boundaries.
The Compose review flow requires explicit selection of intersecting saved periods, separate worker
confirmations, and reviewed remuneration classifications. Schema 2 stores append-only weekly
receipts; schema 1 states migrate with an empty collection. Load validation checks each period link,
rebuilds weekly work facts from the frozen source period/work/rule snapshots, and replays the recorded
engine/result. Recalculating creates a new receipt. Deleting a source paycheck period also deletes
weekly receipts linked to it. Results and allocations remain separate from saved gross checks and do
not clear their warnings. These receipts do not establish legal, agreement, applicability or source
approval.

## Toolchain

JDK 21 runs Gradle; bytecode targets JVM 17. The repository pins Gradle 9.4.1, Kotlin/KGP 2.4.0,
Android Gradle Plugin 9.2.0, Compose BOM 2026.06.00, compile/target SDK 36, and min SDK 26. AGP 9.2
still requires the temporary `android.builtInKotlin=false` and `android.newDsl=false` compatibility
settings for the pinned Kotlin Android plugin; revisit that opt-out with a deliberate compiler
migration rather than changing plugin versions independently.

For a local SDK, keep command-line tools, SDK packages, emulator images, and Gradle caches in the
ignored repository `.build` directory. No global shell profile is required.

## Verification

With the repository SDK provisioned at `.build/android-sdk`:

```bash
bash scripts/check-android.sh unit
```

This runs the Swift-independent Android domain and backup JVM suites, app unit tests, debug and
release APK builds, and Android lint with strict dependency verification. When the task's
`LinePaycheck_E2E_API_36` emulator is online, run the black-box instrumentation journey and encrypted backup
round-trip with:

```bash
bash scripts/check-android.sh device
```

The repository's Maestro flow drives the same first-check journey through Android's
accessibility/resource-id tree. To install the pinned CLI locally under `.build` and run that flow
with Maestro analytics disabled:

```bash
bash scripts/install-maestro-cli.sh
bash scripts/test-android-maestro.sh
```

`bash scripts/agent-verify.sh android-ui` runs both the instrumentation and Maestro journeys. The
Compose semantics tags are part of the automation surface; keep them stable when visible copy changes.
The checked-in Maestro first-check flow lives at `.maestro/android/first-paycheck.yaml`; its pinned
CLI installer verifies the official 2.11.0 archive digest and runs with analytics disabled.

The scripts require exactly one online emulator, verify its AVD name, and refuse to reset a physical
device. The locally created Pixel 8/API 36 ARM64 AVD is stored under
`ANDROID_AVD_HOME="$PWD/.build/android-avd"`; boot it with `-no-metrics` to keep emulator usage
reporting disabled. Maestro clears only this synthetic app state and removes only the backup file it
created in the AVD's Downloads folder. Test XML and APKs stay under ignored module `build/` directories.

The app UI, persistence, history, and manual backup were tested on one synthetic Pixel 8/API 36
emulator, including a 200% system font-size instrumentation run. This is device-runtime evidence
for that image only, not a physical-device or Play Store release result.
