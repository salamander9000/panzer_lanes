#!/usr/bin/env bash
# Render a scene off-screen (Xvfb :99, software Vulkan) and save its last frame as a PNG you can look at.
# Usage: tools/shot.sh [res://scene.tscn] [frames] [out.png] [-- scene args...]
#   defaults: the main scene, 30 frames, /tmp/opencode/pl-shot.png. PL_SHOT_RES (default 1280x720) only sizes the window: Godot's movie
#   writer always saves the project's 1920x1080 whatever it says (checked 2026-12-08: 800x600 and 1280x720 both give 1920x1080; B088).
#   For pictures of an exact size (2560x1440, 3440x1440) use tools/look_shots.sh / tools/look_shot.gd (an off-screen viewport of that size).
#   Everything after "--" goes to the scene as user args, e.g. the duel:
#   tools/shot.sh res://game/duel/duel.tscn 40 /tmp/opencode/duel.png -- --autostart --player=pz4h --target=tiger1 --demo
# Rendering on lavapipe is slow (1-2 s per 3D frame); 10-30 frames are plenty for a still.
set -euo pipefail
cd "$(dirname "$0")/.."
scene="${1:-}"
frames="${2:-30}"
out="${3:-/tmp/opencode/pl-shot.png}"
extra=()
if [[ "${4:-}" == "--" ]]; then extra=("${@:5}"); fi
mkdir -p "$(dirname "$out")" /tmp/opencode
tmp="$(mktemp -d /tmp/opencode/pl-shot.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
args=(--path . --resolution "${PL_SHOT_RES:-1280x720}" --write-movie "$tmp/f.png" --fixed-fps 30 --quit-after "$frames")
[[ -n "$scene" ]] && args+=("$scene")
[[ ${#extra[@]} -gt 0 ]] && args+=(-- "${extra[@]}")
tools/godot.sh "${args[@]}" >"$tmp/log.txt" 2>&1 || { cat "$tmp/log.txt"; exit 1; }
last="$(ls "$tmp"/f*.png 2>/dev/null | sort | tail -1)"
[[ -n "$last" ]] || { cat "$tmp/log.txt"; echo "no frames written" >&2; exit 1; }
cp "$last" "$out"
grep -E "ERROR|SCRIPT ERROR|WARNING" "$tmp/log.txt" || true
echo "$out"
