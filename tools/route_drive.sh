#!/usr/bin/env bash
# Route-drive validation: big hulls actually drive the routes of a map (pass / fail table, JSON, optional PNG trace render).
#   tools/route_drive.sh --map ID --routes FILE [--data DIR] [--endpoints-only] [--only a,b] [--cases fwd,rev,back,long,off+,off-,pass] [--out PREFIX] [--png]
# `--png` renders PREFIX.png (top-down map, driven traces green = pass / red = fail, failure points marked) with tools/route_drive_render.py.
# Rules and options: tools/route_drive_lib.gd, tools/route_drive.gd. Exit 1 when a case fails.
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
[[ -d .godot ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
png=0; out=""; args=()
while [[ $# -gt 0 ]]; do
	case "$1" in
		--png) png=1; shift ;;
		--out) out="$2"; args+=("--out" "$2"); shift 2 ;;
		*) args+=("$1"); shift ;;
	esac
done
"$GODOT" --headless --path . --script res://tools/route_drive.gd -- "${args[@]}"
code=$?
if [[ $png == 1 ]]; then
	if [[ -z "$out" ]]; then
		map=""; prev=""
		for a in "${args[@]}"; do [[ "$prev" == "--map" ]] && map="$a"; prev="$a"; done
		out="out/route_drive/$map"
	fi
	python3 tools/route_drive_render.py "$out.json" "$out.png" || code=2
fi
exit $code
