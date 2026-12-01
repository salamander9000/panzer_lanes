#!/usr/bin/env bash
# Frame-rate test of the tank look on the real GPU (see tools/perf_tanks.gd): ~10 model tanks + wave vehicles under the game
# light at the game camera, default and far zoom, V-Sync off. Prints avg fps, 1 % low, frame times, draw calls per zoom.
# Usage: tools/perf_tanks.sh [--tanks=10] [--units=4] [--seconds=10] [--zooms=default,far] [--ids=pz4g,m4_75] [--camo] [--warmup=1]
#   PERF_RES=2560x1440    window size (default 2560x1440)
#   PL_DISPLAY=xvfb       render on the private Xvfb (software Vulkan: the numbers mean nothing, only a smoke run)
# Default is the real desktop / GPU (tools/godot.sh PL_DISPLAY=desktop, allowed without asking; ~25 s; the window closes by itself).
set -euo pipefail
cd "$(dirname "$0")/.."
export PL_DISPLAY="${PL_DISPLAY:-desktop}"
exec tools/godot.sh --path . --resolution "${PERF_RES:-2560x1440}" --windowed res://tools/perf_tanks.tscn -- "$@"
