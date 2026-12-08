#!/usr/bin/env bash
# Validate all JSON game data (headless) with DataDB. Exit code 1 on problems.
# Usage: tools/validate_data.sh [data_dir]     (default: res://data)
set -euo pipefail
cd "$(dirname "$0")/.."
# Public repo: local-only reference audio must never be tracked (design/process/ASSETS.md); runs before every commit with the data check.
tools/check_local_only.sh
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
# Fresh clone: the global class list (DataDB) needs one import run first.
[[ -d .godot ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
if [[ $# -gt 0 ]]; then
	exec "$GODOT" --headless --path . --script res://tools/validate_data.gd -- "$@"
fi
exec "$GODOT" --headless --path . --script res://tools/validate_data.gd
