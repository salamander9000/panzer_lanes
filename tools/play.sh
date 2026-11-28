#!/usr/bin/env bash
# Start Panzer Lanes for David on blackbird's real desktop / real GPU (X11 via Xwayland, so Steam's game capture
# and input work). Without arguments it runs the main scene; a scene path starts that scene instead:
#   tools/play.sh res://game/duel/duel.tscn
# Extra arguments go to Godot. Refreshes the import cache first (~3 s when nothing changed), because tasks finish
# in their own worktrees and new assets pulled into this checkout have no imported copy yet.
# PL_SKIP_IMPORT=1 skips the import.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT_BIN="${GODOT_BIN:-/data/godot/Godot_v4.7.2-stable_linux.x86_64}"
if [[ "${PL_SKIP_IMPORT:-0}" != "1" ]]; then
	"$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true
fi
PL_DISPLAY=desktop exec tools/godot.sh --path . "$@"
