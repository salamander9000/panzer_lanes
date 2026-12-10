#!/usr/bin/env bash
# Shadow-filter look study (B121 / B352 / B365): Wespe, M7 Priest, M10 (open turret) and M4 (ground shadow) alone on the ground, game light and
# camera, several headings, default and far zoom; one PNG per combination (tools/shadow_look.gd header).
# Usage: tools/shadow_look.sh <look preset[+preset2]|default> <out_dir> [shadow_look.gd args: --subjects=wespe,priest,m10,m4 --headings=0,35,180,320
#        --zooms=default,far --settle=12 --pcss_quality=3 --light="sun_angular_distance_deg=0;shadow_blur=2.0"]
#   PL_SHOT_RES (default 2560x1440, the exact picture size), PL_DISPLAY=desktop = the real GPU (the look David sees; default is Xvfb software Vulkan, slow).
#   Presets: data/view/look_presets (shadow_today = the look before the B121 fix). Measure: tools/shadow_metrics.py <dir>...
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# -ge 2 ]] || { sed -n 2,8p "$0" >&2; exit 2; }
preset="$1"; out="$2"; shift 2
args=("$@")
[[ "$preset" != "default" ]] && args+=(--look="$preset")
mkdir -p "$out"
tools/godot.sh --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/look_shot.gd -- \
	--size="${PL_SHOT_RES:-2560x1440}" --scene=res://tools/shadow_look.tscn --frames=999999 --out="$out" "${args[@]}" 2>&1 \
	| grep -E "^SHOT|SHADOW_LOOK|PCSS|ERROR: [^0-9]|SCRIPT ERROR|WARNING" | grep -v "RID allocations" || true
