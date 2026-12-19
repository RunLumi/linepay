# Android Play release

[Release index](README.md) · [Android client](../../apps/android/README.md) · [v3 positioning](../plan/v3.md)

The Android package remains `com.streamentry.linepay.android`. The first candidate uses
version `1.0`, code `1`, and the v3 display name **Paycheck Audit: LinePay**. Its supported
scope is manual configured-rule wages, work records, a period-confirmed gross comparison,
immutable history, encrypted manual backup and local diagnostics. Do not advertise Android
OCR, weekly-rate review, line-level paystub intake, subscriptions or full iOS parity.

The subsequent verified candidate is 1.0.1/code 2 from source `301b916`, with the in-app
privacy-policy action and corrected Pay-screen error rendering. The same bundle is available
internally and in U.S. production review. See the [dated release evidence](evidence/android-1.0.1-2026-10-19.md)
for source hashes, actual test layers, approval history and current publication boundaries.

## Signing and recovery

Supply `LINEPAY_ANDROID_KEYSTORE`, `LINEPAY_ANDROID_STORE_PASSWORD`,
`LINEPAY_ANDROID_KEY_ALIAS` and `LINEPAY_ANDROID_KEY_PASSWORD` through the environment.
Partial configuration refuses. Ordinary CI can still build unsigned release artifacts without
the four variables; those artifacts are not Play upload candidates.

Release builds are local, through `scripts/build-android-release.sh`, never GitHub Actions. They also
need `TELEMETRY_ENDPOINT` (base URL, `https://telemetry.runlumi.app`), `TELEMETRY_KEY` (32-byte ingestion key
as base64url, 43 characters) and `TELEMETRY_KID` (1 to 32 of `A-Za-z0-9_-`, for example `v1`) from the
owner's private key backup. The script refuses, without printing the values, when one is missing or
malformed, unless `LINEPAY_ALLOW_UNCONFIGURED_TELEMETRY=1` deliberately builds a telemetry-free binary.
Never commit these values or paste them into logs.

The owner requested a recovery bundle under repository-local `backups/`. That directory is
Git-ignored, mode 0700, with mode 0600 files. The dated bundle contains the upload keystore,
public certificate, `signing.env`, `signing.json`, recovery instructions and `SHA256SUMS`.
Passwords are stored in plaintext beside the password-encrypted key as explicitly requested;
filesystem permissions do not encrypt the recovery bundle. Never include its contents in
Git, CI, screenshots, public artifacts or support requests. Retain a separate private copy
for protection against loss of this disk.

The upload key signs the AAB sent to Play. With Google-generated Play App Signing, Google
holds the separate distribution private key; backing up the upload keystore does not back up
that Google-held private key. See [Android app signing](https://developer.android.com/studio/publish/app-signing).

After restoring the bundle to another machine, update its private `signing.env` keystore path.
Source that trusted local file in a shell with command tracing disabled, then run:

```bash
bash scripts/check-android.sh unit
bash scripts/build-android-release.sh
bash scripts/agent-verify.sh android-ui
```

Use the existing synthetic `LinePaycheck_E2E_API_36` emulator for device checks. Never reset
a real worker's device or data. The release builder verifies the AAB signature and APK signing
certificate; retain source SHA, artifact hashes, certificate fingerprint and actual test results.

## Play Console

Check for an existing listing before creating one. Preserve the package ID permanently.
Use the Google Play Developer API through `scripts/play-api.py` for uploads, release notes,
track changes and store-listing text (owner instruction, December 12, 2026). Use the Play Console
UI only for what the API cannot do (app creation, policy declarations, app content, countries)
or to read back what the API reports.
App creation requires publisher attestations for Developer Program policies and U.S. export
laws; technical tests do not supply those attestations. Keep an approval block visible rather
than using another interface to bypass it.

Before production submission, complete the actual app-content, privacy, audience, ads,
content-rating, financial-feature, app-access and store-listing requirements. The app has no
account, but it holds the `INTERNET` permission for first-party anonymous usage statistics
([ADR 0037](../adr/0037-first-party-usage-telemetry.md)), so the publisher must review the actual Play
disclosures. Draft Data safety answers:

- Data collected: **App activity: App interactions** (app opens and session length) and **Device or other
  IDs** (a random install ID that is not a hardware or advertising ID). Nothing else, and no financial info,
  location, contacts, files or documents.
- Collected, **not shared** with third parties. Processed by our own server, purpose **Analytics**.
- Encrypted in transit (HTTPS plus an application-layer AES-256-GCM envelope).
- Not required: users can turn it off in Settings, "Share anonymous usage statistics". It is on by default.
- Deletion: turning it off erases the unsent queue and the install ID on the device, so the install cannot be
  linked to earlier events. Server events are kept about 90 days and daily activity rows about 120 days; the
  random install ID is not tied to a person, so Play's deletion-request question is answered with that
  retention and the opt-out. Recheck these numbers against the live service before each submission.
- Pay, hours, employer, agreement, paystub and file content never leave the device except through an export
  the user starts.
Use real synthetic Android screenshots and the existing brand asset. Never reuse iOS screenshots
to imply Android features. Keep US payroll scope explicit and do not claim legal certification.

Upload the signed AAB, confirm package/version/certificate readback, review the selected track
and countries, then submit the authorized release.

### API workflow

Authenticate with the existing Play service account for developer account
`8959600245071053925`. Point `LINEPAY_PLAY_SERVICE_ACCOUNT_JSON` at its key file in the owner's
private key backup. Never copy that key into this repository, CI, release bundles or logs. The
client needs `google-api-python-client` and `google-auth`. It reads by default; every write needs
`--allow-write` and the owner's authorization for that exact action.

```bash
python3 scripts/play-api.py status
python3 scripts/play-api.py --allow-write upload --aab PATH.aab --version-code N --name "1.1.0 (3) — Paycheck Audit" --notes-file NOTES.txt --mapping apps/android/app/build/outputs/mapping/release/mapping.txt
python3 scripts/play-api.py --allow-write send --version-code N
python3 scripts/play-api.py listing
python3 scripts/play-api.py --allow-write listing --set-file LISTING.json
python3 scripts/play-api.py icon
python3 scripts/play-api.py --allow-write icon --set assets/store/creative/android/1.1.1/play-icon-512.png
python3 scripts/play-api.py --allow-write images --type featureGraphic --set assets/store/creative/android/1.1.1/feature-graphic-1024x500.png
python3 scripts/play-api.py --allow-write images --type phoneScreenshots --set assets/store/exports/android/1.1.1/phone-en-US/*.png
```

- `upload` stages a **draft** release on the track (production by default). It keeps the live
  completed release, drops stale console drafts, and fails if the bundle's versionCode differs.
  Release names are limited to 50 characters.
  Pass `--mapping` for R8 release builds so Play can deobfuscate crash reports.
- `send` turns that draft into the track's single completed release (Play allows only one) and
  commits. With managed publishing off, this sends it for review and it rolls out fully once
  Google approves. Sending is a separate authorization from uploading.
- `listing --set-file` patches title (30), short description (80) and full description (4000)
  per language, then commits the edit. Each edit is deleted unless every step succeeds.
- Store screenshots come from real Android screens with synthetic data. Pass
  `-Pandroid.testInstrumentationRunnerArguments.class=com.streamentry.linepay.android.StoreScreenshotsTest`
  and `-Pandroid.testInstrumentationRunnerArguments.storeScreenshots=true` to `:app:connectedDebugAndroidTest`.
  Then pull `/data/local/tmp/store-*.png` and frame them with
  `swift scripts/compose-store-screenshots-v4.swift CAPTIONS.json RAW_DIR OUT_DIR 1080x1920`.
  Play allows at most a 2:1 ratio, so the iPhone canvas size cannot be reused.
- Listing translations live in `assets/store/metadata/android/1.1.1/`, one `<play-code>.json` per
  language, with `BRIEF.md`, `locales.json` and `validate_listing.py`. Merge them into one
  `{code: fields}` file for `listing --set-file`. It patches existing languages and adds new ones
  with `update`, which needs the title and both descriptions. The Android app's screens are
  English-only, and every translated listing says so.
- Localized screenshots keep the English Android screens and translate only the frame text. The
  caption files are in `assets/store/source/android/1.1.1/locales/` (with `BRIEF.md` and
  `check_captions.py`), and each frame's small print says the app screens are in English. Compose
  each language into `OUT/<play-code>/` and upload with `images --type phoneScreenshots --set-dir OUT`,
  which replaces only those languages. The 350 PNGs stay in the private release bundle; their
  hashes are in `localized-exports-sha256.json`.
- Localized feature graphics: `swift scripts/compose-play-feature-graphic.swift ART ICON METADATA_DIR
  CAPTIONS_DIR OUT` writes `OUT/<play-code>/feature-graphic.png` for every caption file. It reuses
  frame `01-paycheck-check`'s checked headline and caption and the listing title's subtitle, and
  mirrors the art for right-to-left languages. Upload with `images --type featureGraphic --set-dir OUT`.
  The PNGs stay in the private release bundle; their hashes are in
  `localized-feature-graphics-sha256.json`.
- `images --set` replaces the feature graphic (exactly 1024x500) or the phone screenshots (2-8 files,
  in display order) in every listing language, and commits.
- `icon --set` replaces the store-listing icon in every listing language with a 512x512 PNG and
  commits; listing changes go to Google review like a release.
- After any write, read back with `status` and the Publishing overview; record the bundle SHA-256
  Play returns next to the local artifact hash. Record upload, review, testing availability
and production availability separately. A saved draft or successful upload is not publication.
Google may impose testing or account-verification requirements; report the actual console state.

## First-release listing draft

- Name: **Paycheck Audit: LinePay**
- Short description: **Track hours, estimate gross pay, and compare your paycheck privately.**
- Language: English (United States).
- Category candidate: Finance; no ads, employer login, payroll processing or money transfer.

Full description draft:

> Track the work you performed. Estimate gross pay using the rates and rules you confirm.
> Compare that estimate with a gross paycheck figure for the same period, then keep the
> work facts, configured rules and comparison together in your local history.
>
> Record shift times, payroll timezone and unpaid breaks. Choose your pay-cycle dates and
> confirm the comparison period and gross basis. Missing or unsupported information stays
> visible as a review requirement.
>
> Your records stay in app-private storage. There is no LinePay account, employer login,
> advertising SDK or pay-data server. Create a password-protected manual backup using
> Android's file picker, and preview a backup before replacing local records.
>
> This Android release supports manual configured-rule estimates and gross comparisons.
> It does not scan paystubs, calculate take-home taxes, infer applicable overtime law,
> verify agreements, process payroll or decide whether an employer violated the law.
> A possible difference is a prompt to review the facts, not proof of underpayment.

The privacy policy was updated with owner approval and its Android section was verified live
on October 19, 2026. Platform-specific backup, local diagnostics and no-account behavior are described
separately from the existing iPhone app. That policy text predates the anonymous usage statistics; it must
be updated and approved by the owner before a build with telemetry ships. Future releases must recheck
the actual policy against their binaries and disclosures.
