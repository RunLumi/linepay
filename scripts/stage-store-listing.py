#!/usr/bin/env python3
"""Stage a reviewed App Store listing in fastlane `deliver` layout (no network, no upload).

    python3 scripts/stage-store-listing.py METADATA_DIR SCREENSHOT_ROOT OUT_DIR

METADATA_DIR holds `<locale>.json` files checked by `validate_metadata.py`. SCREENSHOT_ROOT holds
`<locale>/*.png` composed screenshots. OUT_DIR receives `metadata/<locale>/*.txt` and
`screenshots/<locale>/*.png`. Uploading the staged listing is a separate, owner-authorized step.
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

FIELDS = {
    "name": "name.txt",
    "subtitle": "subtitle.txt",
    "keywords": "keywords.txt",
    "description": "description.txt",
    "promotionalText": "promotional_text.txt",
    "whatsNew": "release_notes.txt",
}
URLS = {
    "privacy_url.txt": "https://linepaycheck.com/privacy",
    "support_url.txt": "https://linepaycheck.com/support",
    "marketing_url.txt": "https://linepaycheck.com",
}


def stage(metadata_dir: Path, screenshot_root: Path, out: Path) -> int:
    locales = sorted(p.stem for p in metadata_dir.glob("*.json"))
    missing_shots = []
    for locale in locales:
        data = json.loads((metadata_dir / f"{locale}.json").read_text(encoding="utf-8"))
        target = out / "metadata" / locale
        target.mkdir(parents=True, exist_ok=True)
        for key, filename in FIELDS.items():
            (target / filename).write_text(data[key].strip() + "\n", encoding="utf-8")
        for filename, url in URLS.items():
            (target / filename).write_text(url + "\n", encoding="utf-8")
        shots = sorted((screenshot_root / locale).glob("*.png"))
        if not shots:
            missing_shots.append(locale)
            continue
        shot_dir = out / "screenshots" / locale
        shot_dir.mkdir(parents=True, exist_ok=True)
        for shot in shots:
            shutil.copyfile(shot, shot_dir / shot.name)
    print(f"Staged {len(locales)} locale(s) in {out}")
    if missing_shots:
        print("No screenshots for: " + ", ".join(missing_shots), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 4:
        print(__doc__, file=sys.stderr)
        raise SystemExit(64)
    raise SystemExit(stage(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])))
