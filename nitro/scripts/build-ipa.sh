#!/usr/bin/env bash
# Build a Release device IPA for Saizen NitroUI.
# Default: unsigned, for sideloading. Pass --signed to keep the Xcode signature.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# shellcheck disable=SC1091
source "$ROOT/scripts/env.sh"

SIGNED=0
for arg in "$@"; do
  case "$arg" in
    --signed) SIGNED=1 ;;
    *)
      echo "Unknown argument: $arg"
      echo "Usage: bash scripts/build-ipa.sh [--signed]"
      exit 2
      ;;
  esac
done

VERSION="1.6.0"
OUT_DIR="$ROOT/dist"
OUT_IPA="$OUT_DIR/Saizen-v${VERSION}.ipa"
DERIVED="$ROOT/.nitro/build-ipa"
APP_NAME="Saizen.app"

echo "==> Preflight"
bash "$ROOT/scripts/preflight-release.sh"

echo "==> Prepare"
bash "$ROOT/scripts/write-libtorrent-xcconfig.sh"
bun run nitro-ui prepare

SIGN_FLAGS=()
if [[ "$SIGNED" -eq 0 ]]; then
  SIGN_FLAGS+=(
    CODE_SIGNING_ALLOWED=NO
    CODE_SIGNING_REQUIRED=NO
    CODE_SIGN_IDENTITY=""
    CODE_SIGN_ENTITLEMENTS=""
  )
fi

echo "==> Release build (generic/platform=iOS)"
xcodebuild \
  -project "$ROOT/ios/NitroUI.xcodeproj" \
  -scheme NitroUI \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  "${SIGN_FLAGS[@]}" \
  build

APP_PATH="$(find "$DERIVED/Build/Products/Release-iphoneos" -name "$APP_NAME" -type d | head -1 || true)"
if [[ -z "$APP_PATH" || ! -d "$APP_PATH" ]]; then
  echo "FAIL: Release-iphoneos/$APP_NAME not found"
  exit 1
fi

echo "==> Verify embedded bytecode"
if [[ ! -f "$APP_PATH/main.hbc" ]]; then
  echo "FAIL: main.hbc missing from $APP_PATH"
  ls -la "$APP_PATH" | head
  exit 1
fi
if [[ ! -s "$APP_PATH/main.hbc" ]]; then
  echo "FAIL: main.hbc is empty"
  exit 1
fi
echo "ok: embedded main.hbc ($(wc -c < "$APP_PATH/main.hbc") bytes)"

echo "==> Secret scan"
bash "$ROOT/scripts/secret-scan.sh" "$APP_PATH"
bash "$ROOT/scripts/secret-scan.sh" "$APP_PATH/main.hbc"

mkdir -p "$OUT_DIR"
rm -f "$OUT_IPA"
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload"
cp -R "$APP_PATH" "$STAGE/Payload/Saizen.app"
(
  cd "$STAGE"
  zip -qr "$OUT_IPA" Payload
)
rm -rf "$STAGE"

STAGE2="$(mktemp -d)"
unzip -q "$OUT_IPA" -d "$STAGE2"
bash "$ROOT/scripts/secret-scan.sh" "$STAGE2"
rm -rf "$STAGE2"

echo ""
echo "Packed IPA:"
echo "  $OUT_IPA"
echo "From:"
echo "  $APP_PATH"
if [[ "$SIGNED" -eq 0 ]]; then
  echo "Unsigned — sideload with Sideloadly / AltStore."
fi
