#!/usr/bin/env bash
# Pre-release security & consistency gate for Saizen (iOS NitroUI + macOS).
# Exit 0 = clean. Exit non-zero = do not ship.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0

echo "==> Saizen preflight-release (iOS + macOS)"

# 1. Never track env secrets, IPAs, or DMGs
if git -C "$ROOT" ls-files | grep -Ei '\.env($|\.)|\.ipa$|\.dmg$' | grep -v '\.env\.example' >/dev/null; then
  echo "FAIL: env/ipa/dmg files are tracked by git"
  git -C "$ROOT" ls-files | grep -Ei '\.env($|\.)|\.ipa$|\.dmg$' | grep -v '\.env\.example'
  FAIL=1
else
  echo "ok: no env/ipa/dmg tracked"
fi

# 2. apps/macos/.env.local must not define *SECRET
MAC_ENV="${ROOT}/apps/macos/.env.local"
if [[ -f "$MAC_ENV" ]] && grep -E '^[A-Z0-9_]*SECRET=' "$MAC_ENV" >/dev/null; then
  echo "FAIL: $MAC_ENV defines a SECRET key — remove it (use public client IDs only)"
  FAIL=1
else
  echo "ok: no SECRET keys in apps/macos/.env.local"
fi

# 3. Shared source must not reference public SECRET identifiers
if grep -RIn --include='*.ts' --include='*.tsx' --include='*.js' --include='*.mjs' --include='*.swift' \
  -E 'NEXT_PUBLIC_[A-Z0-9_]*SECRET|NITRO_PUBLIC_[A-Z0-9_]*SECRET|process\.env\.NEXT_PUBLIC_MAL_CLIENT_SECRET' \
  "$ROOT/packages" "$ROOT/apps/macos/Sources" 2>/dev/null | grep -v 'SECURITY' | head -20 | grep -q .; then
  echo "FAIL: source references a public SECRET identifier"
  FAIL=1
else
  echo "ok: no public SECRET identifiers in packages/ or apps/macos/Sources/"
fi

# 4. Shared changelog parity
if node "$ROOT/scripts/sync-changelog.mjs" --check; then
  echo "ok: changelog targets in sync"
else
  echo "FAIL: changelog targets out of sync (run: node scripts/sync-changelog.mjs)"
  FAIL=1
fi

# 5. NitroUI iOS preflight
if bash "$ROOT/nitro/scripts/preflight-release.sh"; then
  echo "ok: NitroUI preflight passed"
else
  echo "FAIL: NitroUI preflight failed"
  FAIL=1
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo ""
  echo "Preflight FAILED — do not package or publish."
  exit 1
fi

echo ""
echo "Preflight PASSED."
echo "Next: pnpm package:ipa  and/or  pnpm package:mac"
