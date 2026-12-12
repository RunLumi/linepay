# Play screenshot caption brief — Paycheck Audit Android 1.1.1

Each `<play-code>.json` here frames the five English Android screens (`../en-US.json` is the English
master). Replace every `TODO` with natural, native, short marketing text in that language. Keep
every string that is already filled in exactly as it is: those come from the approved iPhone
screenshots.

- `headline`: at most about 28 characters (Latin) or 14 (CJK), a bold claim, no final period.
  Master meanings: frame 3 "Check every paycheck"; frame 5 "Your pay stays on your phone". For
  languages with nothing filled in, also: frame 1 "Is your paycheck right?", frame 2 "Know your pay
  before payday", frame 4 "Every number explained".
- `caption`: at most about 55 characters (Latin) or 28 (CJK). Frame 3 "Enter paystub figures. You
  confirm each one."; frame 5 "No account. No pay-data server."; frame 1 "Compare your paystub with
  the hours you worked."; frame 2 "Log shifts. See your expected gross pay."; frame 4 "Trace each line
  to your work and your paystub."
- `qualifier`: "<Illustrative data> · <App screens in English>". Where the first half is filled in,
  keep it and translate only the `TODO` after " · ". All five frames use the same qualifier.
- Hedged and truthful: no scanning, no purchases or Pro, no legal claims, no "guarantee".
- Use the same register (formal or informal) as any already-filled strings in that file.

Run `python3 check_captions.py <code>.json` in this folder until it prints OK.
