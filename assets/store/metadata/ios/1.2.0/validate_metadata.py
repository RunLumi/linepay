#!/usr/bin/env python3
"""Check App Store metadata JSON files against Apple's field limits: python3 validate_metadata.py [FILES...]"""
import json, sys
from pathlib import Path

LIMITS = {"name": 30, "subtitle": 30, "promotionalText": 170, "description": 4000, "whatsNew": 4000}
REQUIRED = ("name", "subtitle", "promotionalText", "keywords", "description", "whatsNew")


def check(path: Path) -> list[str]:
    data = json.loads(path.read_text(encoding="utf-8"))
    errors = [f"missing {k}" for k in REQUIRED if not str(data.get(k, "")).strip()]
    for key, limit in LIMITS.items():
        if len(data.get(key, "")) > limit:
            errors.append(f"{key} {len(data[key])} > {limit} chars")
    kw = data.get("keywords", "")
    if len(kw.encode("utf-8")) > 100:
        errors.append(f"keywords {len(kw.encode())} > 100 bytes")
    if ", " in kw or kw.endswith(","):
        errors.append("keywords: use commas without spaces, no trailing comma")
    for url in ("https://www.apple.com/legal/internet-services/itunes/dev/stdeula/", "https://linepaycheck.com/privacy"):
        if url not in data.get("description", ""):
            errors.append(f"description missing {url}")
    return errors


if __name__ == "__main__":
    files = [Path(a) for a in sys.argv[1:]] or sorted(Path(__file__).parent.glob("*.json"))
    failed = 0
    for f in files:
        errs = check(f)
        failed += bool(errs)
        print(f"{f.stem}: {'OK' if not errs else '; '.join(errs)}")
    sys.exit(1 if failed else 0)
