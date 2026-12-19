# Android 1.1.0 (3) production submission — December 12, 2026

[Play release and signing recovery](../android-play.md) · [1.0.1 release](android-1.0.1-2026-10-19.md)

> Dated 2026-12-19: later builds add first-party anonymous usage statistics ([ADR 0037](../../adr/0037-first-party-usage-telemetry.md)), the Android `INTERNET` permission and a changed App Privacy / Data safety answer; this record states what was true then.

Status: **sent for Google review; production, full rollout, United States only**. Approval and
storefront availability are not yet proven.

## Authority

On December 12, 2026 the owner asked to release a new version to the App Store and Google Play.
When asked about Android, they chose to build 1.1.0 (3) from main after the open PRs merged and
submit it to production. They then pointed to the private key backup for the upload key and chose
the display name **Paycheck Audit**, which replaces the interim Lineman Pay label (#133). They
asked for the upload to go through the API and, after reviewing the staged draft, replied
"Yes, send it".

## Source

- Built from this PR's head `8a5a386`, tree `cd658bc9a0273ec2eadd9b608c0ab59fdfb3ae4f`. That is main
  `9968ede` (#133, #153 and #154 merged) plus versionCode 3, versionName 1.1.0 and the
  `Paycheck Audit` label.
- Signed with the recovered upload key from the owner's private key backup (bundle
  `android-play-20261019`). Every file matched its SHA256SUMS. The certificate SHA-256
  `AF:C1:69:5B:0A:BA:24:1A:00:AD:F3:D7:1F:18:74:86:A8:45:A3:DC:4E:C6:D3:B0:3E:34:A3:AF:E9:08:D0:4B`
  matches the 1.0.1 (2) APK that Play accepted.
- No R8 minification: shrinking and obfuscation follow in a later release (#159).

| Artifact | SHA-256 |
|---|---|
| AAB | `a81fd890753d739080752a06a9339fb563ab7323a56e74362b965cf193db3dba` |
| Release APK | `b04c3efbe8ed9e8aff0860fc48849556d970d6fc0f2b6493d78c422d1d11b29d` |

`aapt2` readback: package `com.streamentry.linepay.android`, versionCode 3, versionName 1.1.0,
label `Paycheck Audit`, target SDK 36, no network permission, not debuggable.

## Verification

- A synthetic `LinePaycheck_E2E_API_36` AVD (API 36, arm64) was recreated because the earlier one
  no longer existed. On it, the signed release APK cold-launched in 1.26 s to pay-profile setup
  with no crash.
- Instrumented tests (`connectedDebugAndroidTest`): 12/12 passed on that AVD.
- CI `verify` on #157 failed twice in three file-picker tests:
  - `actualIosProviderImportsThroughFilesKeepsUnknownReferencesAndExportsThroughSaf`
  - `actualWebProviderImportsThroughFilesKeepsWarningsAndExportsThroughSaf`
  - `portableBackupUsesRealSystemFilesAndRetainsEncryptedArtifact`

  The CI logcat shows DocumentsUI's `PickActivity` opening. The tests' 30-second wait on
  `rootInActiveWindow` never saw it on the x86_64 runner. The same tests passed for #153 on
  December 11 and locally for this tree. This is an open CI issue, not a waived check.

## Play

- Upload, through the Google Play Developer API with the existing service account for developer
  account `8959600245071053925`:
  - Play returned versionCode 3 with the same SHA-256 as the AAB above.
  - The release was staged as draft `1.1.0 (3) — Paycheck Audit` with en-US release notes.
  - A first attempt failed on Play's 50-character release-name limit, and that edit was discarded.
- Send: edit `00448280228211888974` made 1.1.0 (3) production's single completed release.
  - API readback: `[1.1.0 (3) — Paycheck Audit, completed, [3]]`.
  - Publishing overview: **Changes in review**, with quick checks running before review.
  - Managed publishing is off, so the release rolls out fully once Google approves it.
- Countries are unchanged: United States only.
- Play also flags these, all carried over from 1.0.1:
  - DEX optimization at 0% obfuscation, fix by February 2027 (addressed in #159).
  - An edge-to-edge recommendation.
  - No deobfuscation mapping uploaded (needed once R8 ships).
