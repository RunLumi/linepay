#!/usr/bin/env bash
# Capture localized v4 store screenshots from the real app (synthetic fixture data).
#
#   bash scripts/capture-localized-store-screenshots.sh SIMULATOR_UDID DERIVED_DATA OUT_DIR LANG...
#
# Requires a prior `xcodebuild build-for-testing` into DERIVED_DATA. For each app language it runs
# PaydayJourneyTests/testV4LocalizedStoreScreenshots and copies the named captures to
# OUT_DIR/<lang>/. A failed language is reported and skipped; the script exits non-zero at the end.
set -uo pipefail

if [[ $# -lt 4 ]]; then
    echo "usage: $0 SIMULATOR_UDID DERIVED_DATA OUT_DIR LANG..." >&2
    exit 64
fi
UDID="$1"; DERIVED="$2"; OUT="$3"; shift 3
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/linepay-capture.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
XCTESTRUN="$(find "$DERIVED/Build/Products" -maxdepth 1 -name 'LinePay_*.xctestrun' | head -n 1)"
if [[ -z "$XCTESTRUN" ]]; then
    echo "error: no .xctestrun in $DERIVED; run build-for-testing first" >&2
    exit 66
fi

failed=()
for lang in "$@"; do
    result="$WORK/$lang.xcresult"
    echo "== $lang"
    if ! TEST_RUNNER_LINEPAY_STORE_CAPTURE=v4 TEST_RUNNER_LINEPAY_STORE_LANG="$lang" \
        TEST_RUNNER_TZ=America/Chicago \
        xcodebuild test-without-building -xctestrun "$XCTESTRUN" \
        -destination "id=$UDID" -resultBundlePath "$result" \
        -only-testing:LinePayUITests/PaydayJourneyTests/testV4LocalizedStoreScreenshots \
        > "$WORK/$lang.log" 2>&1; then
        echo "   FAILED (see log excerpt)"; grep -E "error|failed" "$WORK/$lang.log" | head -5
        failed+=("$lang")
    fi
    if [[ -d "$result" ]]; then
        xcrun xcresulttool export attachments --path "$result" --output-path "$WORK/$lang" \
            > /dev/null 2>&1 || true
        mkdir -p "$OUT/$lang"
        python3 - "$WORK/$lang" "$OUT/$lang" <<'PY'
import json, shutil, sys
from pathlib import Path
src, dst = Path(sys.argv[1]), Path(sys.argv[2])
manifest = json.loads((src / "manifest.json").read_text()) if (src / "manifest.json").exists() else []
count = 0
for test in manifest:
    for item in test.get("attachments", []):
        name = item.get("suggestedHumanReadableName", "")
        if name.startswith("store-v3-"):
            stem = name.split("_")[0]  # Xcode appends _<index>_<uuid>
            shutil.copyfile(src / item["exportedFileName"], dst / (stem.removesuffix(".png") + ".png"))
            count += 1
print(f"   {count} capture(s) -> {dst}")
PY
    fi
done

if [[ ${#failed[@]} -gt 0 ]]; then
    echo "Failed languages: ${failed[*]}" >&2
    exit 1
fi
