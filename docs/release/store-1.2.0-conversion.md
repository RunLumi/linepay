# Paycheck Audit 1.2.0 — store conversion and localization candidate

[Release home](README.md) · [Current listing (1.1.0)](app-store.md) · [Claims](../legal/claim-register.md)

> **Status, December 11, 2026: superseded by 1.2.1 (17) on 2026-12-12: the owner asked to withdraw 1.2.0 from review and ship 1.2.1 from main with the merged portable-transfer work (#133, #135, #153, #154); the listing, screenshots, previews and creative carry over.** On the owner's explicit go-ahead ("go ahead
> and upload everything to App Store Connect"), under the standing per-release path in
> [legal release control](../legal/README.md), build 1.2.0 (16), the 50-locale listing, screenshots and the
> header/search creative were uploaded to an editable 1.2.0 version with **MANUAL** release. Nothing was
> submitted for review or released. See the [upload receipt](evidence/release-1.2.0-16-upload-2026-12-11.md).

## Why

The owner reports many product-page views and very low conversion for the public 1.1.0 listing.
The 1.1.0 page had a low-contrast document icon, pale beige screenshots with small text, English-only
metadata in a 175-territory distribution, and an English-only binary. 1.2.0 targets each of those.

## What changes

| Area | 1.1.0 (live) | 1.2.0 candidate |
|---|---|---|
| App name | Paycheck Audit | **Paycheck Audit: Hours & Pay** (keyword-bearing, 27/30) |
| Subtitle | Compare Pay & Track Hours | **Paystub Checker & Hours Log** (27/30) |
| Keywords | 99-byte specialist set | New high-intent set; per-locale native keywords |
| Description | Long, disclaimer-first | Benefit-first, scannable bullets, same disclaimers and links |
| Icon | Dark document + check | New Codex-generated icon (see creative manifest) |
| Screenshots | Beige v3 editorial | **v4**: Oxide gradient, large localized headline, unedited real captures |
| Header / Search Results creative | Blank ledgers (Oct 22) | New Codex-generated art, text-free so it works in every locale |
| Store localizations | en-US only | **All 50 App Store metadata languages** Apple supports |
| App UI languages | English | **English + 33 languages** via `Localizable.xcstrings` / `InfoPlist.xcstrings` |
| Availability | 175/175 territories (Oct 25) | Unchanged — already worldwide |

Apple's metadata localization ceiling is 50 languages (11 added in March 2026), so a 60-language
store listing is not possible; 1.2.0 uses every one of them.

## Files

- Store metadata: `assets/store/metadata/ios/1.2.0/<locale>.json`, checked by `validate_metadata.py`
  (Apple field limits, keyword bytes, required EULA/privacy links).
- Screenshot captions: `assets/store/source/v4/<locale>.json`; composer
  `scripts/compose-store-screenshots-v4.swift` (CoreText shaping for RTL, Indic, Thai and CJK).
- Localized captures: `PaydayJourneyTests.testV4LocalizedStoreScreenshots`, opt-in with
  `TEST_RUNNER_LINEPAY_STORE_CAPTURE=v4 TEST_RUNNER_LINEPAY_STORE_LANG=<lang>`.
- App translations: `scripts/import-app-translations.py` merges reviewed per-language JSON into the
  string catalog and rejects any placeholder mismatch.
- Creative: `assets/store/creative/ios/1.2.0/` with prompts, Codex originals and exports.

## Limits and review

Translations were machine-produced by AI agents under a terminology brief and validated mechanically
(placeholders, field limits). They have not been reviewed by native speakers or counsel in each market.
Copy remains hedged ("possible difference", "estimate"); the new subtitle and bullets do not claim
wage theft, recovery or legal findings. Fixture captures use USD pay data with localized text.
