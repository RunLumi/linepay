"""Validate one Play listing translation: python3 validate_listing.py <code>.json"""
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
LIMITS = {"title": 30, "shortDescription": 80, "fullDescription": 4000}


def problems(path):
    data = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    out = []
    if sorted(data) != sorted(LIMITS):
        out.append(f"fields must be exactly {sorted(LIMITS)}")
    for field, limit in LIMITS.items():
        value = data.get(field, "")
        if not isinstance(value, str) or not value.strip():
            out.append(f"{field} is empty")
        elif len(value) > limit:
            out.append(f"{field} is {len(value)} characters; limit {limit}")
    title = data.get("title", "")
    if not title.startswith("Paycheck Audit"):
        out.append('title must start with "Paycheck Audit"')
    full = data.get("fullDescription", "")
    for needle in ("http", "LinePaycheck Pro", "iPhone", "App Store", "★", "#1", "Pro "):
        if needle in full:
            out.append(f"fullDescription must not contain {needle!r}")
    if full.count("\n\n") < 4:
        out.append("fullDescription must keep the paragraph structure (5+ paragraphs)")
    code = pathlib.Path(path).stem
    if code not in json.loads((HERE / "locales.json").read_text(encoding="utf-8")):
        out.append(f"{code} is not in locales.json")
    return out


if __name__ == "__main__":
    found = problems(sys.argv[1])
    print("\n".join(found) if found else "OK")
    sys.exit(1 if found else 0)
