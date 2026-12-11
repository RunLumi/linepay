#!/usr/bin/env python3
"""Merge reviewed per-language translations into the app's String Catalog.

    python3 scripts/import-app-translations.py TRANSLATIONS_DIR [--catalog PATH] [--check]

TRANSLATIONS_DIR holds one flat JSON object per language (``de.json``, ``zh-Hans.json``...) that
maps each catalog key to its translation. A translation is imported only when its format
placeholders (``%@``, ``%lld``, ``%1$@``...) match the English source; anything else is reported
and the whole import fails, so a broken placeholder can never reach a build.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

DEFAULT_CATALOG = Path(__file__).resolve().parents[1] / "apps/ios/App/Resources/Localizable.xcstrings"
SPEC = re.compile(r"%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:ll|l|h|hh|z|j|t|L)?[@dDiuUxXoOfeEgGcCsSaAp]")


def placeholders(text: str) -> list[str]:
    return sorted(re.sub(r"^%\d+\$", "%", match) for match in SPEC.findall(text))


def english(key: str, entry: dict) -> str:
    return entry.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value", key)


def merge(catalog: dict, language: str, translations: dict[str, str]) -> list[str]:
    """Return problems; on success, write translations into ``catalog`` in place of old ones."""
    strings = catalog["strings"]
    obsolete = [key for key in translations if key not in strings]
    if obsolete:
        # The source string was removed from the app since translation; it is safe to drop.
        print(f"{language}: skipped {len(obsolete)} key(s) no longer in the catalog", file=sys.stderr)
    translations = {key: value for key, value in translations.items() if key in strings}
    problems: list[str] = []
    for key, value in translations.items():
        if not isinstance(value, str) or not value.strip():
            problems.append(f"{language}: empty translation for {key!r}")
        elif placeholders(value) != placeholders(english(key, strings[key])):
            problems.append(f"{language}: placeholder mismatch for {key!r}")
    if problems:
        return problems
    for key, value in translations.items():
        entry = strings[key]
        localizations = {**entry.get("localizations", {}),
                         language: {"stringUnit": {"state": "translated", "value": value}}}
        strings[key] = {**entry, "localizations": localizations}
    return []


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("translations", type=Path)
    parser.add_argument("--catalog", type=Path, default=DEFAULT_CATALOG)
    parser.add_argument("--check", action="store_true", help="Validate only; do not write")
    args = parser.parse_args(argv)

    catalog = json.loads(args.catalog.read_text(encoding="utf-8"))
    files = sorted(args.translations.glob("*.json"))
    if not files:
        print(f"No translation files in {args.translations}", file=sys.stderr)
        return 1
    problems: list[str] = []
    for path in files:
        problems += merge(catalog, path.stem, json.loads(path.read_text(encoding="utf-8")))
    if problems:
        print("\n".join(problems[:50]), file=sys.stderr)
        print(f"{len(problems)} problem(s); catalog not written.", file=sys.stderr)
        return 1
    if not args.check:
        args.catalog.write_text(
            json.dumps(catalog, ensure_ascii=False, indent=2, separators=(",", " : ")) + "\n",
            encoding="utf-8")
    print(f"Imported {len(files)} language(s) into {args.catalog.name}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
