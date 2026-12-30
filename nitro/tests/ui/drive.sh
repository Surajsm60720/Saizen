#!/usr/bin/env bash
# Drive an installed iOS app on a simulator with XCUITest.
# Usage: tests/ui/drive.sh <udid> <bundle-id> <script-file> <outdir>
set -euo pipefail

if [[ $# -lt 4 ]]; then
  echo "usage: $0 <udid> <bundle-id> <script-file> <outdir> [--rebuild]" >&2
  exit 2
fi

UDID="$1"
BUNDLE_ID="$2"
SCRIPT_FILE="$3"
OUTDIR="$4"
REBUILD=0
if [[ "${5:-}" == "--rebuild" ]]; then
  REBUILD=1
fi

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="$ROOT/tests/ui"
WORKDIR="$ROOT/.work/uidriver"
DERIVED="$WORKDIR/DerivedData"
PROJECT="$SRC/UIDriver.xcodeproj"
STAMP="$WORKDIR/build.stamp"
DEST="platform=iOS Simulator,id=$UDID"

if [[ ! -f "$SCRIPT_FILE" ]]; then
  echo "script not found: $SCRIPT_FILE" >&2
  exit 2
fi

SCRIPT_FILE="$(cd "$(dirname "$SCRIPT_FILE")" && pwd)/$(basename "$SCRIPT_FILE")"
mkdir -p "$OUTDIR" "$WORKDIR"
OUTDIR="$(cd "$OUTDIR" && pwd)"

need_build() {
  if [[ "$REBUILD" -eq 1 ]]; then
    return 0
  fi
  if [[ ! -d "$PROJECT" || ! -f "$STAMP" ]]; then
    return 0
  fi
  if [[ -z "$(find "$DERIVED/Build/Products" -name '*.xctestrun' 2>/dev/null | head -n 1)" ]]; then
    return 0
  fi
  if find "$SRC/Host" "$SRC/UIDriverTests" "$SRC/project.yml" "$SRC/drive.sh" -newer "$STAMP" | grep -q .; then
    return 0
  fi
  return 1
}

build_runner() {
  echo "building UIDriver runner..."
  mkdir -p "$WORKDIR"
  xcodegen generate --spec "$SRC/project.yml" --project "$SRC"
  xcodebuild \
    -project "$PROJECT" \
    -scheme UIDriverTests \
    -destination "generic/platform=iOS Simulator" \
    -derivedDataPath "$DERIVED" \
    -configuration Debug \
    CODE_SIGN_IDENTITY="-" \
    CODE_SIGNING_ALLOWED=YES \
    CODE_SIGNING_REQUIRED=NO \
    build-for-testing
  date > "$STAMP"
}

if need_build; then
  build_runner
else
  echo "reusing existing UIDriver build"
fi

XCTESTRUN="$(find "$DERIVED/Build/Products" -name '*.xctestrun' | head -n 1)"
if [[ -z "$XCTESTRUN" ]]; then
  echo "no .xctestrun found under $DERIVED/Build/Products" >&2
  exit 1
fi

CONFIG_PATH="/tmp/saizen-uidriver.json"
python3 - "$BUNDLE_ID" "$SCRIPT_FILE" "$OUTDIR" "$CONFIG_PATH" <<'PY'
import json, sys
bundle_id, script, outdir, path = sys.argv[1:]
with open(path, "w", encoding="utf-8") as fh:
    json.dump({"bundleId": bundle_id, "scriptPath": script, "outDir": outdir, "timeout": 8}, fh)
PY

# Simulator test process can read these host paths.
export TEST_RUNNER_UIDRIVER_BUNDLE_ID="$BUNDLE_ID"
export TEST_RUNNER_UIDRIVER_SCRIPT="$SCRIPT_FILE"
export TEST_RUNNER_UIDRIVER_OUT="$OUTDIR"
export UIDRIVER_BUNDLE_ID="$BUNDLE_ID"
export UIDRIVER_SCRIPT="$SCRIPT_FILE"
export UIDRIVER_OUT="$OUTDIR"

LOG="$OUTDIR/xcodebuild.log"
set +e
xcodebuild \
  -xctestrun "$XCTESTRUN" \
  -destination "$DEST" \
  -derivedDataPath "$DERIVED" \
  -parallel-testing-enabled NO \
  -only-testing:UIDriverTests/UIDriverTests/testDrive \
  test-without-building \
  >"$LOG" 2>&1
STATUS=$?
set -e

if [[ "$STATUS" -ne 0 ]]; then
  echo "drive failed (exit $STATUS). log: $LOG" >&2
  if [[ ! -f "$OUTDIR/failure.png" ]]; then
    xcrun simctl io "$UDID" screenshot "$OUTDIR/failure.png" >/dev/null 2>&1 || true
  fi
  if [[ ! -f "$OUTDIR/failure.txt" ]]; then
    echo "xcodebuild test-without-building failed with exit $STATUS" > "$OUTDIR/failure.txt"
  fi
  tail -n 80 "$LOG" >&2 || true
  exit "$STATUS"
fi

echo "drive ok: $OUTDIR"
exit 0
