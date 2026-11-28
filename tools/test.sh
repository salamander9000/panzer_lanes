#!/usr/bin/env bash
# Run the GUT test suite headless. Extra args go to GUT, e.g. tools/test.sh -gselect=test_data_db
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
# Make sure the import cache and global class list exist (fresh clone).
[[ -d .godot ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
exec "$GODOT" --headless --path . -s res://addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json "$@"
