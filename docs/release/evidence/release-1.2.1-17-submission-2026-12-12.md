# iOS 1.2.1 (17) upload and App Review submission — December 12, 2026

[1.2.0 conversion release](../store-1.2.0-conversion.md) · [1.2.0 upload receipt](release-1.2.0-16-upload-2026-12-11.md) · [App Store procedure](../app-store.md)

Status: **submitted for App Review; waiting for review; release type MANUAL**. Not released.

## Authority

On December 12, 2026 the owner asked in session to merge the open PRs, pull the latest main and release a new version to the App Store. Offered a choice, they selected "Withdraw, ship 1.2.1 from main". This follows the standing per-release path in [docs/legal/README.md](../../legal/README.md) #13.

## Source

- Merged first: #135 (portable-state contract), #133 (Android employer contributions), #153 (Android portable transfer) and #154 (iOS portable transfer, localized into all 33 app languages). #132 was closed, not merged, because its commits had already shipped in #147.
- Version bump: #155. Built from main `3317c99`, tree `0e543ad53bcad8bd22a9500631ac5c39d89bbce3`. The archive came from a clean worktree of the PR head, and that head has the identical tree.
- 1.2.1 (17), Release configuration, Xcode 27.1, 34 `.lproj` folders, `codesign --verify --deep --strict` OK.
- IPA SHA-256 `70c07e0e8441e954650ca3171c904f0bc1569bf2735cb0157e8c0bc92a64ade2`, 10418368 bytes. Archive, export, logs and validation/upload output are kept in the private release bundle.

## Verification (iOS 18.5 simulator, merged #154 head)

- App tests 389/389 and Domain tests 166/166 passed. Script tests, legal guardrails, guide freshness, links and `swift format lint --strict` pass.
- UI tests: 35 executed, 4 skipped, 4 failed.
  - `EditorDynamicTypeJourneyTests.testRepeatEditScalesBeyondAX2AndSavesAtAX5` is flaky: it passed on rerun.
  - `EncryptedBackupJourneyTests.testProtectedBackupUsesFilesAndNeedsPasswordBeforeReplacement` already fails the same way on main.
  - `PortableFinancialJourneyTests.testActualAndroidWebProviderFileImportsAdoptsAndReexportsAllHistories` and `testAndroidPendingFileImportsAdoptsAndExportsBothHistories` fail the same way on the pre-merge commit `3ecabdd`. They need a Files-provider setup, including a staged web export, that this simulator lacks.
- The hosted `linepay-ios` runner is offline, so the iOS and native legal-regression CI jobs stayed queued. All other CI checks passed.

## App Store Connect

- altool validate: no errors. Upload delivery and build `ebb55936-5701-479b-b2fe-7509af66761c`, processed to `VALID`, `usesNonExemptEncryption = false`.
- 1.2.0 review submission `3a7ec8b7-fed1-4716-ac4c-46871622d610` was cancelled. Readback: `COMPLETE`, version `DEVELOPER_REJECTED`.
- The same version record (`4e47a227-cb66-4240-b3fb-74c696c791b5`) was retargeted to `1.2.1` with build 17 attached. Readback: 50 localizations, What's New present in all 50, 300 screenshots, 50 App Previews.
- Review submission `4f45f5c5-59ee-49ee-ad4c-11463c4953f3` was submitted 2026-12-11T18:35:07Z. Readback: submission and version `WAITING_FOR_REVIEW`.

## Android (not released)

The owner also asked for a Play release built from main after the merges. It is **blocked**: the Play upload keystore and its recovery bundle (`backups/android-play-20261019/`, created in a checkout that no longer exists) are not on any mounted volume. No Android build was uploaded. The owner must restore that bundle, or request an upload-key reset in Play Console.
