#!/usr/bin/env bash
# Emit linker flags for device libtorrent when the gitignored vendor libs exist.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/ios/Libtorrent.xcconfig"
LIB="$ROOT/vendor/libtorrent-ios/lib/libtorrent.a"
TRY="$ROOT/vendor/libtorrent-ios/lib/libtry_signal.a"

{
  echo '#include "../.nitro/NitroUI.xcconfig"'
  if [[ -f "$LIB" && -f "$TRY" ]]; then
    echo 'LIBRARY_SEARCH_PATHS[sdk=iphoneos*] = $(inherited) $(NITRO_PROJECT_ROOT)/vendor/libtorrent-ios/lib'
    echo 'OTHER_LDFLAGS[sdk=iphoneos*] = $(inherited) -lc++ -ltorrent -ltry_signal'
  else
    echo '// libtorrent vendor libs are absent; device builds use the C++ stubs.'
  fi
} > "$OUT"
