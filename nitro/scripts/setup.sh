#!/usr/bin/env bash
# One-time setup: local Bun 1.5, dependencies, optional vendor binaries.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(dirname "$ROOT")"
cd "$ROOT"

mkdir -p .work/tools vendor
if [ ! -x .work/tools/node_modules/.bin/bun ]; then
  (cd .work/tools && echo '{}' > package.json && bun add bun@1.5.0)
fi
source scripts/env.sh

# Optional. Without these the app builds with no libtorrent or VLC fallback.
if [ ! -d vendor/libtorrent-ios ] && [ -d "$REPO/ios/vendor/libtorrent-ios" ]; then
  cp -cR "$REPO/ios/vendor/libtorrent-ios" vendor/
fi
VLC="$REPO/apps/mobile/ios/App/Pods/MobileVLCKit/MobileVLCKit.xcframework"
if [ ! -d vendor/MobileVLCKit.xcframework ] && [ -d "$VLC" ]; then
  cp -cR "$VLC" vendor/
fi

[ -f .env.local ] || cp .env.example .env.local
bun install
bash scripts/write-libtorrent-xcconfig.sh
echo "Ready. Run: source scripts/env.sh"
