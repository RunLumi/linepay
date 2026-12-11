# Paycheck Audit 1.2.0 (16) — App Store Connect upload, December 11, 2026

[Release home](../README.md) · [1.2.0 candidate](../store-1.2.0-conversion.md) · [Store copy](../app-store.md)

**Status:** uploaded, **not submitted**. The editable 1.2.0 version is **PREPARE_FOR_SUBMISSION** with release type
**MANUAL** and build 16 attached. No review submission, release request, price, offer, territory or tester change was made.

## Authority and source

The owner asked to redesign the store presence for conversion (new icon, header/search creative, screenshots,
copy, worldwide availability, app UI in 30+ languages, store listing in as many languages as possible), then
explicitly said: “go ahead and upload everything to App Store Connect.” This follows the standing per-release
path in [legal release authority](../../legal/README.md) (#13). It is not counsel approval, native-speaker review
or physical-device acceptance.

- Source: `9e76fcc` on branch `feat/store-1.2.0-conversion` (app/source change `d4eb50e`, then the capture manifest).
- Embedded identity: `Paycheck Audit / com.streamentry.linepay / 1.2.0 / 16`; 34 app languages (`.lproj`).
- IPA SHA-256 `4a448175c49668734afc1209704c50886028ee572f9263311a88cc9d99fb8dfd`, 9368373 bytes; archived in a clean
  worktree with Xcode 27.2, automatic signing (team `7MBXZKYSY4`, no `-allowProvisioningUpdates`);
  `codesign --verify --deep --strict` passed; `altool --validate-app` reported no errors.
- Bundle ID, scheme/target, domain package, StoreKit product IDs, prices and territories are unchanged.

## Verification

| Layer | Actual result |
|---|---|
| Domain (`swift test`) | 166 tests passed |
| App unit tests | 357 tests passed |
| UI journeys | 57 executed, 7 skipped, **1 failed**: `EncryptedBackupJourneyTests.testProtectedBackupUsesFilesAndNeedsPasswordBeforeReplacement` (system Files sheet stays open after Move). The same test fails identically on unmodified `main` (`052d70c`) on the same iOS 18.5 simulator, so it is an environment issue, not a 1.2.0 regression; it is not reported as passing. |
| Script tests | 84 passed |
| Lint / copy / inventory | `swift format lint --strict` clean; `legal_guardrails.py check` passed; guide freshness PASS |
| Localized captures | `testV4LocalizedStoreScreenshots` captured all 6 frames in 34 languages from the tested source |

## Apple readbacks

| Resource | Readback |
|---|---|
| Build | `19311aa2-22f4-437a-a13b-50d2c370c373`, 1.2.0 (16), **VALID**, not expired, `usesNonExemptEncryption=false` |
| App Store version | `4e47a227-cb66-4240-b3fb-74c696c791b5`, 1.2.0, **PREPARE_FOR_SUBMISSION**, **MANUAL**, build 16 attached |
| Editable app info | `4f9d9f0b-93f4-43b2-8f3e-66a51b555600` |
| Localizations | 50 version + 50 app-info localizations; name, subtitle, description, keywords, promotional text and What's New independently read back equal to `assets/store/metadata/ios/1.2.0/*.json` |
| URLs | Privacy `https://linepaycheck.com/privacy`, support `https://linepaycheck.com/support`, marketing `https://linepaycheck.com` |
| Screenshots | 300 (6 × 50 locales), `APP_IPHONE_67`, 1320 × 2868 RGB, all **COMPLETE**, explicit order saved and read back |
| App Previews | 50 (one per locale), `IPHONE_67`, 886 × 1920, 30 fps H.264 with silent stereo AAC, 27.8–29.5 s, poster frame 00:00:08:00, all **COMPLETE**. Real Simulator footage of `testV4LocalizedAppPreviewWalkthrough` (Today → Pay → Paycheck result → line differences → double-time evidence) in each of the 34 app languages, recorded and encoded by `scripts/capture-app-previews.sh`; store-only locales use the English recording. Checksums: [`release-1.2.0-16-app-previews.sha256`](release-1.2.0-16-app-previews.sha256) |
| Creative | Asset Library images `27000019-5d76-87cc-8009-22892eaf235d` (product page header, 3840 × 1646) and `11800019-5d76-87cc-801d-db023b601343` (search results, 1920 × 1280), placed on all 50 version localizations (`DEFAULT_PROFILE`) |

Apple caps App Store metadata at 50 languages ([Apple, March 2026](https://developer.apple.com/news/?id=97t4mt64): 11 added for a total of 50; the account's API offered no other locale); all 50 are populated. The first metadata pass created each
app-info localization, which auto-created its version localization, so 49 version-localization POSTs returned
409 and were then applied as PATCHes; no other write failed.

## Retained evidence

The archive, IPA, export/validation/upload logs, all 50 locales' composed exports, all 34 languages' raw
captures, Codex generation logs and the request logs are retained in the private operator release bundle
outside Git. [`release-1.2.0-16-store-assets.sha256`](release-1.2.0-16-store-assets.sha256) lists every
uploaded export and raw capture. The composer is deterministic (recomposition reproduced identical bytes).
The en-US set is in the repository with its [capture manifest](../../../assets/store/source/capture-manifest-ios-1.2.0-en-US.json).
No private key was copied.

## Known limits

- Translations (app UI and store) are machine-produced and not reviewed by native speakers.
- Some text still shows in English inside translated UIs: payroll-domain scope notes (the domain package stays
  locale-independent by rule), PDF report text, and a few pluralized counts.
- 16 store-only locales (Indic languages, Urdu, Slovenian, Bengali and others) show English app captures under localized captions.
- Remaining owner step: submit 1.2.0 for review, then release manually after approval.

## Submission for App Review

- Authority: the owner's in-session go-ahead on 2026-12-11 ("Submit for review"), under the standing per-release path (docs/legal/README.md #13).
- Pre-checks: build 16 `VALID`, `usesNonExemptEncryption = false`; review contact and notes present; `whatsNew` in all 50 locales; no other open review submission.
- Review submission `3a7ec8b7-fed1-4716-ac4c-46871622d610` submitted 2026-12-11T16:30:16Z; readback: submission and version both `WAITING_FOR_REVIEW`.
- Release type stays `MANUAL`: after approval the version waits for an explicit release.
