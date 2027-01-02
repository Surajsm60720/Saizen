#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Only the two public client IDs belong in the app bundle.
ENV_FILE=""
if [[ -f ./.env.local ]]; then
  ENV_FILE="./.env.local"
elif [[ -f ../../nitro/.env.local ]]; then
  ENV_FILE="../../nitro/.env.local"
fi
if [[ -n "$ENV_FILE" ]]; then
  while IFS='=' read -r key value; do
    case "$key" in
      NEXT_PUBLIC_ANILIST_CLIENT_ID|NITRO_PUBLIC_ANILIST_CLIENT_ID|ANILIST_CLIENT_ID) export SAIZEN_ANILIST_ID="${value//\"/}" ;;
      NEXT_PUBLIC_MAL_CLIENT_ID|NITRO_PUBLIC_MAL_CLIENT_ID|MAL_CLIENT_ID) export SAIZEN_MAL_ID="${value//\"/}" ;;
    esac
  done < "$ENV_FILE"
fi
if [[ -f ../../packages/shared/changelog.json ]]; then
  python3 -c 'import json; data = json.load(open("../../packages/shared/changelog.json"))["mac"]; open("Resources/Changelog.json", "w").write(json.dumps(data, indent=2, ensure_ascii=False) + "\n")'
fi
xcodegen generate
# Tests get their own sandbox. macOS ties a sandbox to the certificate that created it, and a test run
# hangs on a permission prompt when the two differ.
if [[ "${1:-}" == test ]]; then export SAIZEN_BUNDLE_SUFFIX="${SAIZEN_BUNDLE_SUFFIX:-.checks}"; fi
# A named certificate keeps the app's identity the same across builds, so Keychain keeps trusting it.
# Ad hoc builds still work, but each one has to sign in to its accounts again.
sign="${SAIZEN_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -nE 's/.*"(Apple Development: [^"]+)".*/\1/p' | head -1)}"
export SAIZEN_SIGN_IDENTITY="${sign:--}"
xcodebuild -project Saizen.xcodeproj -scheme Saizen -destination 'platform=macOS' \
  -derivedDataPath build -configuration "${SAIZEN_CONFIGURATION:-Debug}" "${@:-build}"
if [[ "${SAIZEN_CONFIGURE_ANILIST:-0}" == 1 && "${1:-build}" == build ]]; then
  python3 - "${SAIZEN_CONFIGURATION:-Debug}" <<'PY'
from pathlib import Path
import re, subprocess, sys

source = Path("../../packages/SaizenCore/Auth/AnilistSecret.local.swift")
match = re.search(r'^\s*static let value:\s*String\?\s*=\s*"([^"\n]+)"', source.read_text(), re.M)
if not match:
    raise SystemExit("No local AniList developer credential configured.")
binary = Path("build/Build/Products") / sys.argv[1] / "Saizen.app/Contents/MacOS/Saizen"
subprocess.run([str(binary), "--configure-anilist"], input=match[1].encode(), check=True)
print("AniList developer credential configured in Keychain.")
PY
fi
