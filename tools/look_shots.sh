#!/usr/bin/env bash
# Look-study shots: the same camera spots (tools/look_spots.json, map lanes_03 unless a spot has its own `map`) rendered with a look preset.
# Usage: tools/look_shots.sh <preset[+preset2]> <out_dir> [spot...]
#   A spot may carry `"map": "<id>"` instead of the file's default map and `"mode": "duel|skirmish"` instead of `match` (the `ship_*` spots: one shot
#   per shipping map at the game camera; a map without lanes / HQs / depots cannot start a match).
#   preset = `default` (no preset: the look as shipped, the baked splats; engine warnings such as a stale bake are printed), or a file of data/view/look_presets/ (`today` = the current look); `a+b` merges both in order (a cliff preset + a ground preset).
#   Writes <out_dir>/<spot>.png for every spot (default: all spots of tools/look_spots.json).
#   PL_SHOT_RES (default 2560x1440; the exact picture size), PL_SHOT_FRAMES (default 60 frames at a fixed 30 fps: textures, mips and the kit props have settled),
#   PL_DISPLAY=desktop = the real GPU (fast, faithful; see tools/godot.sh), default = Xvfb with software Vulkan (slow: ~1-2 s per frame).
#   One Godot run at a time. Details and the duel args: game/duel/duel.gd header.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# -ge 2 ]] || { sed -n 2,9p "$0" >&2; exit 2; }
preset="$1"
out="$2"
shift 2
export PL_SHOT_RES="${PL_SHOT_RES:-2560x1440}"
frames="${PL_SHOT_FRAMES:-60}"
spots_file="tools/look_spots.json"
mkdir -p "$out"
log="$(mktemp /tmp/opencode/pl-look.XXXXXX)"
trap 'rm -f "$log"' EXIT
# One line per spot: name map mode focus_x,z zoom cam_dist (0 = none)
mapfile -t lines < <(python3 - "$spots_file" "$@" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
want = sys.argv[2:] or list(d["spots"])
for n in want:
	if n not in d["spots"]:
		sys.exit("unknown spot '%s' (have: %s)" % (n, ", ".join(d["spots"])))
	s = d["spots"][n]
	print(n, s.get("map", d["map"]), s.get("mode", "match"), "%g,%g" % tuple(s["focus"]), "%g" % s["zoom"], "%g" % s.get("cam_dist", 0))
PY
)
for line in "${lines[@]}"; do
	read -r name map mode focus zoom dist <<<"$line"
	opp=none
	[[ "$mode" == "skirmish" ]] && opp=still   # a skirmish needs bots
	args=(--autostart --mode="$mode" --map="$map" --opponent="$opp" --waves=off --cam-focus="$focus" --zoom="$zoom" --no-hud --fog=off --seed=1)
	[[ "$preset" != "default" ]] && args+=(--look="$preset")   # `default` = no preset: the shipped look (and the splat bakes are used, a stale one warns)
	[[ "$dist" != "0" ]] && args+=(--cam-dist="$dist")
	t0=$(date +%s.%N)
	# tools/shot.sh (movie writer) always writes 1920x1080; tools/look_shot.gd renders a SubViewport of the asked size.
	tools/godot.sh --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/look_shot.gd -- \
		--size="$PL_SHOT_RES" --scene=res://game/duel/duel.tscn --frames="$frames" --out="$out/$name.png" "${args[@]}" >"$log" 2>&1 || { cat "$log"; exit 1; }
	grep -E "ERROR|WARNING|SCRIPT ERROR|look_shot:" "$log" | grep -v "leaked\|still in use" || true
	printf '%s: %.1f s\n' "$name" "$(echo "$(date +%s.%N) - $t0" | bc)"
done
