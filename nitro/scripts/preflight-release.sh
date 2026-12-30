#!/usr/bin/env bash
# Pre-release security gate for the NitroUI app. Exit 0 = clean.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0

echo "==> Saizen Nitro preflight-release"
node --input-type=module - "$ROOT" <<'JS'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
const read = path => readFileSync(join(process.argv[2], path), 'utf8')
// Keep the marketing version fixed until the native UI is finalized.
const version = '1.6.0'
const settings = [...read('ios/NitroUI.xcodeproj/project.pbxproj').matchAll(/MARKETING_VERSION = ([^;]+);/g)]
if (JSON.parse(read('package.json')).version !== version ||
    !read('src/lib/version.ts').includes("export const APP_VERSION = '" + version + "'") ||
    !read('scripts/build-ipa.sh').includes('VERSION="' + version + '"') ||
    settings.length !== 2 || settings.some(match => match[1] !== version)) {
  throw new Error('Keep the iOS marketing version at 1.6.0 until the native UI is finalized.')
}
console.log('ok: NitroUI version 1.6.0')
JS
bash "$ROOT/scripts/write-libtorrent-xcconfig.sh"

if git -C "$ROOT/.." ls-files -- nitro | grep -Ei '\.env($|\.)|\.ipa$' | grep -v '\.env\.example' >/dev/null; then
  echo "FAIL: env/ipa files are tracked by git"
  git -C "$ROOT/.." ls-files -- nitro | grep -Ei '\.env($|\.)|\.ipa$' | grep -v '\.env\.example'
  FAIL=1
else
  echo "ok: no env/ipa tracked"
fi

ENV_LOCAL="${ROOT}/.env.local"
if [[ -f "$ENV_LOCAL" ]] && grep -E '^[A-Z0-9_]*SECRET=' "$ENV_LOCAL" >/dev/null; then
  echo "FAIL: $ENV_LOCAL still defines a SECRET key"
  FAIL=1
else
  echo "ok: no SECRET keys in nitro/.env.local"
fi

if grep -RIn --include='*.ts' --include='*.tsx' --include='*.js' --include='*.mjs' \
  -E 'NEXT_PUBLIC_[A-Z0-9_]*SECRET|NITRO_PUBLIC_[A-Z0-9_]*SECRET' \
  "$ROOT/src" "$ROOT/Modules" 2>/dev/null | grep -v 'SECURITY' | head -20 | grep -q .; then
  echo "FAIL: source still references a public SECRET identifier"
  FAIL=1
else
  echo "ok: no public SECRET identifiers in source"
fi

if grep -n 'localStorage.setItem(.*token' "$ROOT/src/lib/auth/tokens.ts" >/dev/null 2>&1; then
  echo "FAIL: tokens.ts still writes tokens to localStorage"
  FAIL=1
else
  echo "ok: tokens not written to localStorage"
fi

if grep -RIn 'saizen.token.' "$ROOT/src" --include='*.ts' --include='*.tsx' 2>/dev/null | grep -E 'localStorage|sessionStorage' | head -5 | grep -q .; then
  echo "FAIL: token keys appear next to web storage APIs"
  FAIL=1
else
  echo "ok: no saizen.token storage mirrors in source"
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo ""
  echo "Preflight FAILED — do not package or publish."
  exit 1
fi

echo ""
echo "Preflight PASSED."
