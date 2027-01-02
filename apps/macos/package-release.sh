#!/usr/bin/env bash
# Build and package a Release macOS DMG for GitHub Releases.
set -euo pipefail

MAC_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$MAC_DIR/../.." && pwd)"
OUT_DIR="$ROOT/dist"

VERSION="$(grep -E 'MARKETING_VERSION:' "$MAC_DIR/project.yml" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
if [[ -z "$VERSION" ]]; then
  echo "FAIL: could not read MARKETING_VERSION from apps/macos/project.yml"
  exit 1
fi

echo "==> Preflight"
bash "$ROOT/scripts/preflight-release.sh"

echo "==> Release build (Saizen macOS v${VERSION})"
SAIZEN_CONFIGURATION=Release "$MAC_DIR/build.sh" build

APP_PATH="$MAC_DIR/build/Build/Products/Release/Saizen.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "FAIL: $APP_PATH not found"
  exit 1
fi

echo "==> Secret scan"
bash "$ROOT/nitro/scripts/secret-scan.sh" "$APP_PATH"

mkdir -p "$OUT_DIR"
OUT_DMG="$OUT_DIR/Saizen-macOS-v${VERSION}.dmg"
rm -f "$OUT_DMG"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP_PATH" "$STAGE/Saizen.app"
ln -s /Applications "$STAGE/Applications"

echo "==> Creating DMG: $OUT_DMG"
hdiutil create \
  -volname "Saizen ${VERSION}" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDZO \
  "$OUT_DMG" >/dev/null

SHA="$(shasum -a 256 "$OUT_DMG" | awk '{print $1}')"
echo ""
echo "Packed macOS DMG:"
echo "  $OUT_DMG"
echo "  SHA-256: $SHA"
