# Android 1.1.1 (4) production submission — December 12, 2026

[1.1.0 (3) submission](android-1.1.0-3-2026-12-12.md) · [Play release and signing recovery](../android-play.md)

> Dated 2026-12-19: later builds add first-party anonymous usage statistics ([ADR 0037](../../adr/0037-first-party-usage-telemetry.md)), the Android `INTERNET` permission and a changed App Privacy / Data safety answer; this record states what was true then.

Status: **sent for Google review; production, full rollout, United States only**. It replaces
1.1.0 (3), which was still in review. Approval and storefront availability are not yet proven.

## Authority

On December 12, 2026 the owner asked for the new logo in the Android app and for a new version
to be uploaded. After the draft was staged, they replied "Yes, send 1.1.1", which replaced
1.1.0 in review.

## Source

- Built from tree `2e06e561f31d93304c250437c091383fb7fef130`: #157 (1.1.0 and the Files-picker test fix), #159 (R8)
  and this PR's adaptive icon, with versionCode 4 and versionName 1.1.1.
- Signed with the same recovered upload key as 1.1.0. Certificate SHA-256
  `AF:C1:69:5B:…:08:D0:4B`.
- R8 is on. The `mapping.txt` (SHA-256 `627a24bc7c62772d57c1a309765d3b67fdf64c949407d84ff0065912fcf26b41`) was uploaded with the bundle.

| Artifact | SHA-256 |
|---|---|
| AAB | `d5e3cf85e48b4cc3dd4951ff0950fb176ef873fed3c809b573757025d70593f9` |
| Release APK | `607c6ea384b0431835cc5f6df965414014c28f65541b4e12b340ad0e2d0328aa` |

`aapt2` readback: versionCode 4, versionName 1.1.1, label `Paycheck Audit`, no network permission.

## Verification

- On the synthetic `LinePaycheck_E2E_API_36` AVD, the live 1.1.0 (3) was installed and given a
  synthetic profile, then upgraded in place to this build. The profile loaded and nothing
  crashed. The R8 upgrade path was also checked in #159: a profile plus shifts survived, and
  writes reloaded after a force-stop.
- The new adaptive icon was seen on the launcher.
- CI `verify` passes on #157, #159 and #160 once the picker test fix is in.

## Play

- Uploaded through `scripts/play-api.py`. Play returned versionCode 4 with the AAB SHA-256 above.
  The mapping was attached, and the release was staged as draft `1.1.1 (4) — new icon`.
- Send edit `04614158501680947392` made 1.1.1 (4) production's single completed release.
  API readback: `[1.1.1 (4) — new icon, completed, [4]]`.
- Store-listing icon: at the owner's request, `scripts/play-api.py icon --set` replaced the en-US icon
  with `assets/store/creative/android/1.1.1/play-icon-512.png`, the same logo at 512x512. Edit
  `12665987344737560264`; readback image SHA-256 `3db4f98eb39b76a319ee65a1df1e579652839d69403c76ffcd36cc2ff8e0ed60`.
- Feature graphic and phone screenshots, at the owner's request, through `scripts/play-api.py images`:
  - Feature graphic: `assets/store/creative/android/1.1.1/feature-graphic-1024x500.png`, built from the iOS
    1.2.0 header art and the app icon. Edit `13946680019018862467`; readback SHA-256
    `b2973c59761e344392b20584a3ac5dd2e345854288a4de46aef421c907f6ac32`.
  - Five phone screenshots, 1080x1920, replacing the two old ones. Edit `17371948639255127375`.
    They are framed from real 1.1.1 debug-build screens captured by `StoreScreenshotsTest` on the
    synthetic AVD, with synthetic shifts and paystub values and the status bar in demo mode. The
    readback hashes match `assets/store/exports/android/1.1.1/phone-en-US/` in order. Captions are in
    `assets/store/source/android/1.1.1/en-US.json`, and each frame is marked "Illustrative data".
- Listing translations, at the owner's request: edit `13861289656314261181` added 70 languages
  from `assets/store/metadata/android/1.1.1/`, so Play now has 71 listing languages with en-US unchanged.
  Every language's readback matches its file. Translations were drafted by AI agents from the
  en-US master and checked by the validator, a script check and a spot review of es-US and de-DE.
  Native speakers have not reviewed them. Screenshots and the feature graphic were English in
  every language at this point; both were localized later (below).
- Localized phone screenshots, at the owner's request: edit `08006943470584967347` replaced the
  screenshots in all 70 translated languages with five frames each (350 images), leaving en-US
  unchanged. The frames reuse the same five English Android captures; only the headline, caption
  and small print are translated, and the small print says the app screens are in English. Strings
  shared with the iOS 1.2.0 screenshots were reused unchanged. AI agents translated the rest;
  native speakers have not reviewed them. Every language's readback matches
  `assets/store/source/android/1.1.1/localized-exports-sha256.json`; the PNGs are in the private
  release bundle.
- Localized feature graphics, at the owner's request: edit `11863088677112275458` replaced the
  feature graphic in all 70 translated languages, leaving en-US unchanged. Each one is built by
  `scripts/compose-play-feature-graphic.swift` from the same header art and icon, with the checked
  frame-1 screenshot headline and caption and the listing title's subtitle; right-to-left
  languages use mirrored art. Native speakers have not reviewed the text. Every language's
  readback matches `assets/store/source/android/1.1.1/localized-feature-graphics-sha256.json`; the
  PNGs are in the private release bundle.
