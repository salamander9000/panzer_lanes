#!/usr/bin/env bash
# Bake the terrain splat of maps (headless): tools/bake_splat.sh [map_id ...]   (default: every data/maps/*.json)
# Writes assets/maps/splat/<map_id>.res (Git LFS) with the default look; the game loads it at map load instead of rasterising (seconds on lanes_03).
# Run after changing a map, `map.terrain.splat` in data/view/world.json or the rasteriser (then bump TerrainSplat.BAKE_VERSION too).
# tools/maps/gen_maps.py runs it for the maps it wrote.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot || echo /data/godot/Godot_v4.7.2-stable_linux.x86_64)}"
# Fresh clone: the global class list (TerrainSplat ...) needs one import run first.
[[ -d .godot ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
if [[ $# -gt 0 ]]; then
	exec "$GODOT" --headless --path . --script res://tools/bake_splat.gd -- "$@"
fi
exec "$GODOT" --headless --path . --script res://tools/bake_splat.gd
