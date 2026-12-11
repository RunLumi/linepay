# Store listing localization brief — Paycheck Audit 1.2.0

Master: en-US.json in this folder (fields: name, subtitle, promotionalText, keywords, description, whatsNew).
For each assigned App Store locale code write <LOCALE>.json here with the same six fields, then run
`python3 validate_metadata.py <LOCALE>.json` until it prints OK. Write nothing else, touch no other file.

Goal: maximise App Store conversion and search visibility in that market while staying truthful.

Field rules
- name (≤30 chars): keep the brand "Paycheck Audit" in Latin letters, then ": " + a short native descriptor equivalent to "Hours & Pay" if it fits within 30 characters; otherwise use only "Paycheck Audit".
- subtitle (≤30 chars): native, benefit-led equivalent of "Paystub Checker & Hours Log" using the term people actually search for (e.g. payslip / Lohnabrechnung / nómina / 給与明細).
- keywords (≤100 BYTES UTF-8 — non-Latin scripts use 2–3 bytes per character, so fewer words fit): comma-separated, no spaces after commas, no word already in name or subtitle, no plurals duplicates, no competitor or brand names, no "app". Pick the highest-intent local search terms: overtime, timesheet, shift, wage, salary, payslip, hours tracker, work time, pay calculator, earnings.
- promotionalText (≤170 chars) and description (≤4000 chars): natural native marketing copy, not literal translation. Keep the structure (headings in CAPS where the script has case, bullets •, numbered steps). Keep the meaning of every disclaimer and the subscription paragraph. Keep both URLs exactly. Keep "LinePaycheck Pro" and "Apple ID" untranslated.
- whatsNew: translate; say the app speaks "33 languages".
- Hedged tone is mandatory: "possible difference", "estimate", "may differ". Never say the app finds wage theft, proves underpayment, guarantees money back, or gives legal advice.
- Do not mention US-only laws or currency; say "pay rules you confirm".
