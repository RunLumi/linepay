"""Check one localized Play screenshot caption file: python3 check_captions.py <code>.json"""
import json
import pathlib
import re
import sys

IDS = ["01-paycheck-check", "02-expected-pay", "03-paycheck-review", "04-line-by-line", "05-private"]


def wide(text):
    return sum(2 if ord(ch) > 0x2E80 else 1 for ch in text)


def problems(path):
    data = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    out = []
    if data.get("locale") != pathlib.Path(path).stem:
        out.append("locale must equal the file name")
    frames = data.get("frames", [])
    if [f.get("id") for f in frames] != IDS:
        out.append(f"frame ids must be {IDS}")
    qualifiers = {f.get("qualifier") for f in frames}
    if len(qualifiers) != 1:
        out.append("all frames must share one qualifier")
    for f in frames:
        for key, limit in (("headline", 34), ("caption", 70), ("qualifier", 60)):
            value = f.get(key) or ""
            if not value.strip() or "TODO" in value:
                out.append(f"{f.get('id')}.{key} is not filled in")
            elif wide(value) > limit:
                out.append(f"{f.get('id')}.{key} is too long ({wide(value)} > {limit})")
        if " · " not in (f.get("qualifier") or ""):
            out.append(f"{f.get('id')}.qualifier must be '<illustrative data> · <screens in English>'")
        text = " ".join(f.get(k) or "" for k in ("headline", "caption", "qualifier"))
        for banned in (r"\bPro\b", r"iPhone", r"(?i)\bscan", r"http"):
            if re.search(banned, text):
                out.append(f"{f.get('id')} must not mention {banned!r}")
    return out


if __name__ == "__main__":
    found = problems(sys.argv[1])
    print("\n".join(found) if found else "OK")
    sys.exit(1 if found else 0)
