#!/usr/bin/env bash
# Adds the stand-in adult source to the app in one simulator, or takes it out: install-adult.sh <udid> [remove]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
data="$(xcrun simctl get_app_container "$1" app.saizen.nitro data)"
store="$data/Library/Application Support/Saizen"
mkdir -p "$store/Modules"
python3 -I - "$store/modules.json" "$here/adult.js" "$store/Modules/saizen-fixture-adult.js" "${2:-add}" <<'PY'
import json, pathlib, shutil, sys
library, source, target, action = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3]), sys.argv[4]
rows = [r for r in (json.loads(library.read_text()) if library.exists() else []) if r["id"] != "saizen-fixture-adult"]
if action == "remove":
    target.unlink(missing_ok=True)
else:
    shutil.copy(source, target)
    rows.append({"id": "saizen-fixture-adult", "name": "Fixture source", "scriptPath": target.name, "enabled": True, "nsfw": True,
                 "order": len(rows), "scriptUrl": "https://example.org/saizen-fixture-adult.js"})
library.write_text(json.dumps(rows, indent=2))
PY
