#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
cleanup() {
  if [[ -n "${server:-}" ]]; then kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT
src=ios/App/SaizenCore/Downloads/DownloadValidation.swift
movie=apps/mobile/ios/App/App/Resources/sample-test.mp4
swiftc "$src" scripts/reliability/DownloadChecks.swift -o "$work/check"
"$work/check" "$movie"
swiftc "$src" scripts/reliability/Transfers.swift -o "$work/transfers"
python3 scripts/reliability/fixtures.py "$movie" "$work/port" 2>"$work/server.log" &
server=$!
for i in {1..50}; do [[ -s "$work/port" ]] && break; sleep .1; done
"$work/transfers" "$movie" "$(cat "$work/port")"
