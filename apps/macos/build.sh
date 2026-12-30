#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Only the two public client IDs belong in the app bundle.
if [[ -f ../web/.env.local ]]; then
  while IFS='=' read -r key value; do
    case "$key" in
      NEXT_PUBLIC_ANILIST_CLIENT_ID) export SAIZEN_ANILIST_ID="${value//\"/}" ;;
      NEXT_PUBLIC_MAL_CLIENT_ID) export SAIZEN_MAL_ID="${value//\"/}" ;;
    esac
  done < ../web/.env.local
fi
xcodegen generate
if [[ "${1:-}" == test ]]; then export SAIZEN_BUNDLE_SUFFIX=.tests; fi
xcodebuild -project Saizen.xcodeproj -scheme Saizen -destination 'platform=macOS' \
  -derivedDataPath build -configuration "${SAIZEN_CONFIGURATION:-Debug}" "${@:-build}"
if [[ "${SAIZEN_CONFIGURE_ANILIST:-0}" == 1 && "${1:-build}" == build ]]; then
  python3 - "${SAIZEN_CONFIGURATION:-Debug}" <<'PY'
from pathlib import Path
import re, subprocess, sys

source = Path("../../ios/App/SaizenCore/Auth/AnilistSecret.local.swift")
match = re.search(r'^\s*static let value:\s*String\?\s*=\s*"([^"\n]+)"', source.read_text(), re.M)
if not match:
    raise SystemExit("No local AniList developer credential configured.")
binary = Path("build/Build/Products") / sys.argv[1] / "Saizen.app/Contents/MacOS/Saizen"
subprocess.run([str(binary), "--configure-anilist"], input=match[1].encode(), check=True)
print("AniList developer credential configured in Keychain.")
PY
fi
