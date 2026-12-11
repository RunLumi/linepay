#!/usr/bin/env bash
# Compose v4 screenshots for every App Store locale from localized raw captures.
#
#   bash scripts/compose-all-store-screenshots.sh RAW_ROOT OUT_ROOT
#
# RAW_ROOT/<app-language>/store-v3-*.png come from capture-localized-store-screenshots.sh.
# Store locales whose language the app UI does not ship use the English captures with
# localized headlines, so the screenshot never shows a UI language the app lacks.
set -euo pipefail
if [[ $# -ne 2 ]]; then
    echo "usage: $0 RAW_ROOT OUT_ROOT" >&2
    exit 64
fi
RAW="$1"; OUT="$2"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${TMPDIR:-/tmp}/linepay-compose-v4"
swiftc -O -o "$BIN" "$ROOT/scripts/compose-store-screenshots-v4.swift"

app_language() {
    case "$1" in
        en-*) echo en ;;
        ar-SA) echo ar ;;
        de-DE) echo de ;;
        es-ES|es-MX) echo es ;;
        fr-FR|fr-CA) echo fr ;;
        nl-NL) echo nl ;;
        no) echo nb ;;
        pt-BR|pt-PT|zh-Hans|zh-Hant) echo "$1" ;;
        ca|cs|da|el|fi|he|hi|hr|hu|id|it|ja|ko|ms|pl|ro|ru|sk|sv|th|tr|uk|vi) echo "$1" ;;
        *) echo en ;;  # bn, gu, kn, ml, mr, or, pa, ta, te, ur, sl: app UI not localized
    esac
}

for captions in "$ROOT"/assets/store/source/v4/*.json; do
    locale="$(basename "$captions" .json)"
    lang="$(app_language "$locale")"
    if [[ ! -d "$RAW/$lang" ]]; then
        echo "error: no captures for $lang (needed by $locale)" >&2
        exit 1
    fi
    "$BIN" "$captions" "$RAW/$lang" "$OUT/$locale" > /dev/null
    echo "$locale <- $lang"
done
