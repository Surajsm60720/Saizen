#!/usr/bin/env bash
# Fail-closed secret scan for source trees, app bundles, IPAs, and Hermes bytecode.
# Inspects binary files (grep -a / strings) so a secret inside main.hbc or a Mach-O cannot hide.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0
TARGET="${1:-}"

scan_text_identifiers() {
  local path="$1"
  if [[ ! -e "$path" ]]; then
    return 0
  fi
  if grep -RIan -E 'NEXT_PUBLIC_[A-Z0-9_]*SECRET|MAL_CLIENT_SECRET|malClientSecret|NITRO_PUBLIC_[A-Z0-9_]*SECRET' "$path" 2>/dev/null | head -20 | grep -q .; then
    echo "FAIL: secret-related identifiers found in $path"
    grep -RIan -E 'NEXT_PUBLIC_[A-Z0-9_]*SECRET|MAL_CLIENT_SECRET|malClientSecret|NITRO_PUBLIC_[A-Z0-9_]*SECRET' "$path" 2>/dev/null | head -20
    FAIL=1
  fi
}

scan_secret_values() {
  local path="$1"
  local env_file
  for env_file in "$ROOT/.env.local" "$ROOT/../apps/macos/.env.local"; do
    [[ -f "$env_file" ]] || continue
    while IFS= read -r line || [[ -n "$line" ]]; do
      case "$line" in
        ''|\#*) continue ;;
        *SECRET*=*)
          local val="${line#*=}"
          val="${val%$'\r'}"
          val="${val%\"}"
          val="${val#\"}"
          if [[ -n "$val" ]] && grep -RIan -F -- "$val" "$path" >/dev/null 2>&1; then
            echo "FAIL: a SECRET value from an env file is present in $path"
            FAIL=1
          fi
          ;;
      esac
    done < "$env_file"
  done
}

scan_binaries() {
  local path="$1"
  [[ -e "$path" ]] || return 0
  local file
  while IFS= read -r file; do
    [[ -f "$file" ]] || continue
    if strings "$file" 2>/dev/null | grep -E 'NEXT_PUBLIC_[A-Z0-9_]*SECRET|MAL_CLIENT_SECRET|malClientSecret' >/dev/null; then
      echo "FAIL: secret identifier found in binary $file"
      FAIL=1
    fi
  done < <(find "$path" -type f \( -name '*.hbc' -o -name 'NitroUI' -o -name 'Saizen' -o -perm -111 \) 2>/dev/null)
}

if [[ -z "$TARGET" ]]; then
  echo "Usage: bash scripts/secret-scan.sh <path>"
  exit 2
fi

echo "==> Secret scan $TARGET"
scan_text_identifiers "$TARGET"
scan_secret_values "$TARGET"
scan_binaries "$TARGET"

if [[ "$FAIL" -ne 0 ]]; then
  echo "Secret scan FAILED"
  exit 2
fi
echo "Secret scan clean."
