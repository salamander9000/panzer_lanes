#!/usr/bin/env bash
# David's launcher: Panzer Lanes on blackbird's real desktop / real GPU, from a terminal or from Steam as a non-Steam
# game (desktop entry ~/.local/share/applications/panzer_lanes.desktop, "Panzer Lanes (dev)") for Steam Remote Play.
#   tools/play.sh                              # main scene, fullscreen, with sound
#   tools/play.sh res://game/duel/duel.tscn    # extra arguments go to Godot
#   tools/play.sh --windowed                   # a window instead (or PL_WINDOWED=1)
#
# - Refreshes the import cache first (~3 s when nothing changed): tasks finish in their own worktrees, and new assets
#   pulled into this checkout have no imported copy yet. PL_SKIP_IMPORT=1 skips it.
# - X11 via Xwayland (Steam's game capture and input need it). Uses DISPLAY / XAUTHORITY from the caller (Steam passes
#   them); only without DISPLAY (SSH shell) tools/godot.sh falls back to :0 and Xwayland's auth cookie.
# - Real audio driver (agent runs through tools/godot.sh stay silent; this is the player's launcher).
# - Borderless fullscreen (Godot --fullscreen): under Xwayland exclusive fullscreen can't switch modes anyway, and
#   borderless avoids a mode change that can stall Steam's capture. No frame cap beyond V-Sync (data/view/duel.json
#   max_fps = 0), so it runs at the stream monitor's 120 Hz.
# - Godot's output goes to out/play.log (previous run: out/play.prev.log); also shown when run from a terminal.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT_BIN="${GODOT_BIN:-/data/godot/Godot_v4.7.2-stable_linux.x86_64}"

windowed="${PL_WINDOWED:-0}"
args=()
for arg in "$@"; do
	if [[ "$arg" == "--windowed" ]]; then
		windowed=1
	else
		args+=("$arg")
	fi
done
mode_args=(--fullscreen)
[[ "$windowed" == "1" ]] && mode_args=()

mkdir -p out
[[ -f out/play.log ]] && mv -f out/play.log out/play.prev.log
log="out/play.log"
if [[ -t 1 ]]; then
	exec > >(tee "$log") 2>&1
else
	exec >"$log" 2>&1
fi
echo "play.sh $(date -Is) DISPLAY=${DISPLAY:-<unset>} windowed=$windowed args: ${args[*]:-}"

if [[ "${PL_SKIP_IMPORT:-0}" != "1" ]]; then
	"$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true
fi

[[ -n "${DISPLAY:-}" ]] && export PL_DESKTOP_X="$DISPLAY"
PL_DISPLAY=desktop PL_AUDIO=1 exec tools/godot.sh --path . "${mode_args[@]}" "${args[@]}"
