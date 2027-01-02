#!/bin/bash
# macOS, live network. Run from anywhere. stdout is JSON Lines.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export SAIZEN_TEST_ROOT="$work/modules"
swiftc -D SAIZEN_BENCHMARK packages/SaizenCore/Modules/{ModuleTypes,ModuleRuntime,ModuleWebAPI,ModuleFetchSession,ModuleSubtitleHarvest,ModuleSubtitlePicker,ModuleLibraryClient,ModuleStore,ModuleReliability,StreamProbe,StreamResolver}.swift scripts/reliability/Latency.swift -o "$work/bench"
# Module logs can contain signed media URLs. Keep them out of reports.
"$work/bench" scripts/reliability/titles.json "${1:-1}" 2>"$work/private.log" || { echo 'Benchmark failed. Check network access to the pinned catalog.' >&2; exit 1; }
