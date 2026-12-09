#!/usr/bin/env bash
# Headless AI-vs-AI batches (design/specs/ai_and_balance.md#batch-tool). `duel` (roadmap 1.7) and `match` (roadmap 3.8, tool half) work.
#   tools/batch.sh duel --a pz4h --b m4_75 [--runs 200] [--seed 1] [--start headon|flank|random] [--level normal]
#        [--level-a L] [--level-b L] [--max-s 180] [--swap on|off] [--out file.jsonl] [--print-lines]
#        [--loadout-a configuration=ID,gun=ID,hull=ID,ammo=ID] [--loadout-b ...]   (any subset; none = stock gun, hull step 1, default round; ADR 0019)
#        [--pen-mult-b F]      scale tank b's gun penetration (e.g. 0.98 / 1 / 1.02, the B027 cliff test)
#        [--pen-spread F] [--damage-spread F]   override rules/armour.json pen_spread_frac / damage_spread_frac (0..1)
#        [--abilities on|off]  bots use their Q / E abilities (default off; E needs crew level 3)
#        [--crew-level N]      both crews at level N (1..10) with N-1 skill picks from data/ai/builds.json
#        [--crew-xp on|off]    crews earn XP, level up and pick skills in the fight (default off)
#     Run i uses seed S+i; with --swap on (default) odd runs seat tank b in seat 0 (the map is not symmetric).
#     JSON lines go to out/batch/<timestamp>_duel_<a>_<b>.jsonl (or --out); the summary table goes to stdout.
#   tools/batch.sh skirmish [--runs 10] [--seed 1] [--teams 2v2] [--tier 2] [--map skirmish_01] [--level normal] [--minutes 10] [--swap on|off]
#        [--abilities on|off] [--range short|medium|long] [--out file.jsonl] [--print-lines]     (ADR 0043; --range = the engagement-range preset, default short, data/rules/ranges.json; the duel takes --range too, default short (ADR 0045); the lane match batch runs at short; SkirmishBot on every seat, role-mixed tanks of the tier; one line per run:
#        winner, kill score, length, stuck, errors; the first team to the kill score of data/rules/skirmish.json wins)
#   tools/batch.sh match [--runs 20] [--seed 1] [--map lanes_01] [--bots 5v5] [--level normal] [--level-a L] [--level-b L]
#        [--minutes 30] [--roster sides|mirror] [--mirror-side germany|allies] [--swap on|off] [--abilities on|off]
#        [--waves off|light|normal] [--range short|medium|long]   (ADR 0045: the Waves option of the match, default normal here; the range preset, default short)
#        [--jobs N] [--first-run K] [--out file.jsonl] [--print-lines] [--quiet]
#     Every seat is a MatchBot (tier 0 stock tanks of its side, seats interleave the teams). Run i uses seed S+i; --swap on (default)
#     swaps which team plays which side in odd runs. --minutes is the time-out (a match ends when an HQ falls). One JSON line per run goes to
#     out/batch/<timestamp>_match_<map>_<bots>.jsonl plus <same name>.summary.json; the summary is printed too.
#     PARALLEL: --jobs N starts N headless Godot processes (one run each, the next run takes a free slot) and merges the lines in run
#     order, so the file equals the --jobs 1 file. Or by hand: --first-run K --runs M --out part.jsonl per process, then
#     tools/batch.sh match-summary part1.jsonl part2.jsonl ...  (summary of existing lines, merged in the order given).
#   tools/batch.sh waves [--runs 20] [--seed 1] [--map lanes_03] [--waves light|normal] [--minutes 15] [--range short] [--structures off|front|all]
#        [--roster sides|mirror] [--mirror-side germany|allies] [--swap on|off] [--rules-override file.json] [--defender TANK_ID] [--hq-open on|off] [--no-parity on|off]
#        [--jobs N] [--first-run K] [--out file.jsonl] [--print-lines] [--quiet]     (ROADMAP 3.21, ADR 0063: the waves fight on the lanes with NO tanks, unless --defender)
#     Per run: push distance of each team's front per lane every 30 s, wave-vs-wave pairing winners (team 0 / side share, Wilson CI, mirror check), time to the first
#     front pillbox (--structures front|all), gold on offer per wave by unit kind, kills / losses by kind, HQ fell, units alive. --structures off removes every structure
#     but the HQs. --rules-override: JSON deep-merged over data/rules/match.json (+ optional top-level "units" {id: partial} and "economy"); arrays replace.
#     Run i uses seed S+i; --jobs merges the lines in run order like match. out/batch/<stamp>_waves_<map>_<waves>_<structures>.jsonl + .summary.json.
# Exit codes: 0 done, 1 bad usage or data problems (unknown option, --runs 0, bad --bots, a map without match support).
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
[[ -d .godot ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
mkdir -p out/batch
exec "$GODOT" --headless --path . --script res://tools/batch.gd -- "$@"
