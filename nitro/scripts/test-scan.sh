#!/usr/bin/env bash
# Prove the secret scan fails closed when a secret is planted in a binary-looking file.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

PLANTED="$WORKDIR/main.hbc"
# Binary payload with a planted identifier the scanner must catch.
printf 'HERMES\x00BYTECODE\x00MAL_CLIENT_SECRET=planted-fixture-value\x00' > "$PLANTED"

echo "==> Expect secret scan to fail on planted fixture"
set +e
bash "$ROOT/scripts/secret-scan.sh" "$WORKDIR"
STATUS=$?
set -e

if [[ "$STATUS" -eq 0 ]]; then
  echo "FAIL: planted secret was not detected"
  exit 1
fi

echo "ok: planted secret caused the scan to fail (status $STATUS)"

CLEAN="$WORKDIR/clean"
mkdir -p "$CLEAN"
printf 'HERMES\x00BYTECODE\x00no-secrets-here\x00' > "$CLEAN/main.hbc"
bash "$ROOT/scripts/secret-scan.sh" "$CLEAN"
echo "ok: clean fixture passed"
