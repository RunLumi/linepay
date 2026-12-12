# Play listing localization brief — Paycheck Audit Android 1.1.1

Master: `en-US.json` in this folder (fields `title`, `shortDescription`, `fullDescription`).
For each assigned Play language code (keys of `locales.json`), write `<CODE>.json` here with
exactly those three fields, then run `python3 validate_listing.py <CODE>.json` until it prints OK.
Write nothing else and touch no other file.

Goal: a natural, native Google Play listing that converts well and stays strictly truthful.

Field rules
- `title` (≤30 characters): if `locales.json` maps the code to an iOS file, copy that file's `name`
  from `../../ios/1.2.0/<file>.json` unchanged. Otherwise keep the brand "Paycheck Audit" in Latin
  letters, then ": " + a short native equivalent of "Hours & Pay" if the whole title fits in 30
  characters; if not, use only "Paycheck Audit".
- `shortDescription` (≤80 characters): native equivalent of the master, using the word people search
  for in that market (payslip / pay stub / salary slip, overtime, hours).
- `fullDescription` (≤4000 characters): natural native copy, not word-for-word, with the same five
  paragraphs and every limitation kept, then add a sixth paragraph saying, in that language:
  "The app's screens are currently in English." Plain text only, no URLs, no emoji, no ratings or
  rankings.
- The Android app has no paystub scanning, no purchases or Pro plan, and no account. Never imply any
  of them. Never mention iPhone or the App Store.
- Hedged tone is mandatory: "estimate", "possible difference", "review". Never say the app finds wage
  theft, proves underpayment, guarantees money, gives legal advice or knows local labour law.
- Keep "Paycheck Audit" and "LinePay" untranslated. Use the formal or neutral register customary for
  app stores in that market.
