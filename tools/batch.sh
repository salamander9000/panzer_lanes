#!/usr/bin/env bash
# Headless AI-vs-AI batches (design/specs/ai_and_balance.md#batch-tool). Skeleton until roadmap 1.7.
#   tools/batch.sh duel --a pz4h --b m4_75 [--runs 200] [--seed 1] [--start headon|flank|random] [--level normal]
#   tools/batch.sh match [--runs 20] [--seed 1] [--roster mirror|sides] [--bots 3v3]
# Exit codes: 0 done, 1 bad usage, 2 valid request but not implemented yet.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
[[ -d .godot ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
mkdir -p out/batch
exec "$GODOT" --headless --path . --script res://tools/batch.gd -- "$@"
