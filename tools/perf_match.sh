#!/usr/bin/env bash
# Repeatable perf check of a bot match (task perf-60fps; target: >= 60 fps / 1 % low >= 50 through minute 15 of a 5v5 with waves, headless
# sim >= 300 ticks/s, min 200).
#
#   tools/perf_match.sh [--minutes 15] [--seed 1] [--bots 5v5] [--map lanes_01] [--level normal] [--profile] [--keep-log] [--csv PATH | --no-csv]
#       Headless (default): the fixed-seed bot match steps flat out. Prints ticks/s overall and per sim minute, ms per tick (mean / p99 / max),
#       counts per minute (tanks, vehicles, units, shells, wrecks, events, log size), the slowest ticks and the final state hash (equal to
#       `tools/match_smoke.sh --bots 5v5 --seed S --minutes M`). `--profile`: per-phase table of Match.step, the match bot and the duel bot (the
#       clock lives in tools/perf_profiler.gd; sim/ only calls the optional `profiler.mark()` hook, null = no cost, same hash). Writes a CSV
#       to out/perf/ (git-ignored). Details: tools/perf_match.gd header.
#
#   tools/perf_match.sh --desktop [--minutes 15] [--seed 1] [--bots 5v5] [--map lanes_01] [--res 2560x1440] [--no-vsync] [--fullscreen]
#                       [--no-autoplay] [--ff TICKS] [--warmup S] [--screenshot] [--ab [--ab-s 10]] [--csv res://out/perf/x.csv] [--label TEXT]
#       The real game on the real desktop / GPU (PL_DISPLAY=desktop is set for you; X11 through Xwayland like tools/play.sh): duel scene in
#       match mode, seat 0 driven by a match bot (`--perf-autoplay` of duel.gd) so the match plays itself, runs N sim minutes at 1x speed
#       (15 min = 15 real minutes or more when slow) and quits. Prints per sim minute: fps (avg, 1 % low), sim ticks per frame, ms per frame of
#       sim (bot commands / Match.step / views / sight) and of _render, the other nodes (HUD ...), draw submit and the wait for the display, draw calls, render CPU / GPU ms, objects; writes a CSV
#       to out/perf/. Window 2560x1440 by default (--res WxH; the virtual monitor is 3440x1440: use --res 3440x1440 for it). `--no-vsync`
#       disables V-Sync and the fps cap. `--ab`: alternates HUD / fog on and off every 10 s and compares the frame cost per state. See tools/perf_match_game.gd.
#       `--ff N`: step N sim ticks before the first frame (late-game checks without waiting: `--ff 18000 --minutes 11` measures minute 10 only).
#       The machine is shared: other agents' tests and playtests run at the same time (load average is printed at start and end); when it is busy
#       the numbers are inflated: `sudo renice -n -12` on the godot threads (all of /proc/PID/task/*) helps, or measure when it is quiet.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
[[ -d .godot ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true

if [[ "${1:-}" != "--desktop" ]]; then
	exec "$GODOT" --headless --path . --script res://tools/perf_match.gd -- "$@"
fi
shift
# Desktop options -> the probe's (`--k=v`) and the duel's command line (`--autostart --mode=match ...`, game/duel/duel.gd header).
res="2560x1440"; minutes=15; seed=1; bots="5v5"; map="lanes_01"; level="normal"; mode_arg="--windowed"
probe=(); duel=(--perf-autoplay)
while [[ $# -gt 0 ]]; do
	case "$1" in
		--res) res="$2"; shift 2 ;;
		--minutes) minutes="$2"; shift 2 ;;
		--seed) seed="$2"; shift 2 ;;
		--bots) bots="$2"; shift 2 ;;
		--map) map="$2"; shift 2 ;;
		--level) level="$2"; shift 2 ;;
		--warmup|--max-wall|--csv|--label|--ab-s) probe+=("$1=$2"); shift 2 ;;
		--no-vsync|--screenshot|--ab|--draw-prof) probe+=("$1"); shift ;;
		--fullscreen) mode_arg="--fullscreen"; shift ;;
		--no-autoplay) duel=(); shift ;;
		--ff) duel+=("--ff=$2"); shift 2 ;;
		*) echo "perf_match.sh --desktop: unknown option $1" >&2; exit 2 ;;
	esac
done
mkdir -p out/perf
export PL_DISPLAY=desktop
exec tools/godot.sh --path . --resolution "$res" "$mode_arg" res://tools/perf_match_game.tscn -- \
	--autostart --mode=match "--map=$map" "--teams=$bots" "--seed=$seed" "--opponent=$level" --tank=pz2 --target=stuart "${duel[@]}" \
	"--minutes=$minutes" "${probe[@]}"
