#!/usr/bin/env bash
# Headless smoke run of match mode on a map: tools/match_smoke.sh [--map lanes_01] [--minutes 3] [--seed 1] [--tanks 0|1|2] [--print-events] [--report N] [--gold-curve] [--park mid] [--bots 5v5 [--level normal] [--sides germany,allies] [--timeline] [--human-idle] [--stuck-list]]
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
[[ -d .godot ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
exec "$GODOT" --headless --path . --script res://tools/match_smoke.gd -- "$@"
