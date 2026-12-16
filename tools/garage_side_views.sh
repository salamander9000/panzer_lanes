#!/usr/bin/env bash
# Seam check for the modular garage: before / after (GarageFit off / on) orthographic side views, a 3/4 view, a numbered before / after sheet and a CSV
# report of every part combination of the data. Renders on Xvfb :99 with software Vulkan (a few minutes); one Godot run at a time.
# Usage: tools/garage_side_views.sh [--out=<dir>] [--csv-only] [--no-csv] [--tier=<n>]
#   --tier=<n>: only the builds with a part of tier n (incl. mixed older / newer rows and casemates): a small sheet and CSV for a new tier
#   default output: /data/panzer_lanes/review/garage_seams (00_before_after_sheet.png, NN_*.png, seams_report.csv)
set -euo pipefail
cd "$(dirname "$0")/.."
args=("$@")
if [[ " ${args[*]} " == *" --csv-only "* ]]; then
  exec godot --headless --path . --script res://tools/garage_side_views.gd -- "${args[@]}"
fi
exec tools/godot.sh --path . --resolution 960x540 --script res://tools/garage_side_views.gd -- "${args[@]}"
