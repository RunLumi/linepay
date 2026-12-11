#!/usr/bin/env bash
# Record localized App Store preview videos from the real app (synthetic fixture data).
#
#   bash scripts/capture-app-previews.sh SIMULATOR_UDID DERIVED_DATA OUT_DIR LANG...
#
# Requires a prior `xcodebuild build-for-testing` into DERIVED_DATA. For each language it records the
# Simulator screen while PaydayJourneyTests/testV4LocalizedAppPreviewWalkthrough runs, trims the recording
# to the wall-clock marks the test attaches, and encodes OUT_DIR/<lang>.mp4 to Apple's 6.9" iPhone preview
# spec: 886x1920, 30 fps, H.264 High, yuv420p, with a silent stereo AAC track (Apple requires audio).
set -uo pipefail

if [[ $# -lt 4 ]]; then
    echo "usage: $0 SIMULATOR_UDID DERIVED_DATA OUT_DIR LANG..." >&2
    exit 64
fi
UDID="$1"; DERIVED="$2"; OUT="$3"; shift 3
WORK="$(mktemp -d "${TMPDIR:-/tmp}/linepay-preview.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
XCTESTRUN="$(find "$DERIVED/Build/Products" -maxdepth 1 -name 'LinePay_*.xctestrun' | head -n 1)"
[[ -n "$XCTESTRUN" ]] || { echo "error: no .xctestrun in $DERIVED" >&2; exit 66; }
mkdir -p "$OUT"

failed=()
for lang in "$@"; do
    echo "== $lang"
    raw="$WORK/$lang.mov"; result="$WORK/$lang.xcresult"
    xcrun simctl io "$UDID" recordVideo --codec h264 --force "$raw" 2> "$WORK/$lang.rec.log" &
    rec=$!
    sleep 2
    t0="$(python3 -c 'import time; print(time.time() - 2)')"
    TEST_RUNNER_LINEPAY_STORE_CAPTURE=preview TEST_RUNNER_LINEPAY_STORE_LANG="$lang" \
        TEST_RUNNER_TZ=America/Chicago \
        xcodebuild test-without-building -xctestrun "$XCTESTRUN" -destination "id=$UDID" \
        -resultBundlePath "$result" \
        -only-testing:LinePayUITests/PaydayJourneyTests/testV4LocalizedAppPreviewWalkthrough \
        > "$WORK/$lang.log" 2>&1
    status=$?
    kill -INT "$rec"; wait "$rec" 2> /dev/null
    if [[ $status -ne 0 ]]; then
        echo "   FAILED"; grep -E "error:" "$WORK/$lang.log" | head -3; failed+=("$lang"); continue
    fi
    xcrun xcresulttool export attachments --path "$result" --output-path "$WORK/$lang-att" > /dev/null 2>&1
    marks="$(python3 - "$WORK/$lang-att" <<'PY'
import json, sys
from pathlib import Path
src = Path(sys.argv[1])
for test in json.loads((src / "manifest.json").read_text()):
    for item in test.get("attachments", []):
        if item.get("suggestedHumanReadableName", "").startswith("preview-mark"):
            print((src / item["exportedFileName"]).read_text().strip())
PY
)"
    read -r start end <<< "$marks"
    if [[ -z "${start:-}" ]]; then echo "   no marks"; failed+=("$lang"); continue; fi
    ss="$(python3 -c "print(max(0.0, $start - $t0))")"
    dur="$(python3 -c "print(min(29.5, $end - $start))")"
    ffmpeg -loglevel error -y -ss "$ss" -i "$raw" -f lavfi -i anullsrc=channel_layout=stereo:sample_rate=44100 \
        -t "$dur" -map 0:v:0 -map 1:a:0 \
        -vf "scale=886:1920:flags=lanczos,fps=30,format=yuv420p" \
        -c:v libx264 -profile:v high -preset slow -crf 18 -c:a aac -b:a 128k -movflags +faststart -shortest \
        "$OUT/$lang.mp4" && echo "   $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT/$lang.mp4")s -> $OUT/$lang.mp4"
done

if [[ ${#failed[@]} -gt 0 ]]; then
    echo "failed: ${failed[*]}" >&2
    exit 1
fi
