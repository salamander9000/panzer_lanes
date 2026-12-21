#!/bin/bash
# Final build + every check and sheet of the critic pack. usage: pack.sh <scratch dir> (needs unbaked ref glbs in $REF, see README)
set -e
H=$(cd "$(dirname "$0")" && pwd); W=$(cd "$H/../../../.." && pwd); O=$1; mkdir -p "$O/c" "$O/g"
REF=${REF:-/data/art/work/panzer_lanes/opus56_panther/ref}
B="blender -b --factory-startup"
cd "$W"
"$H/round.sh" "$O" | tee "$O/round.log"
$B -P "$H/build.py" -- --out assets/models/tanks/opus56_panther.glb > "$O/build.log" 2>&1
sha256sum "$O/opus56_panther.glb" assets/models/tanks/opus56_panther.glb | tee "$O/sha.log"
$B -P "$H/clearance.py" -- "$O/opus56_panther.glb" 2>/dev/null | grep -E "CLEAR|WORST|MANTLET" | tee "$O/clearance.log"
godot --headless --path . --script "res://${H#$W/}/check_contract.gd" -- "$O/opus56_panther.glb" 2>&1 | grep -vE "^$|Godot" | tee "$O/contract.log"
$B -P "$H/closeups.py" -- "$O/opus56_panther.glb" "$O/c" all 40 > "$O/closeups.log" 2>&1
$B -P "$H/lineup.py" -- "$O/c" "$REF/pz4g.glb" "$O/opus56_panther.glb" "$REF/tiger1.glb" > "$O/lineup.log" 2>&1
$B -P "$H/game_sheet.py" -- "$O/g" panther="$O/opus56_panther.glb" tiger1="$REF/tiger1.glb" pz4g="$REF/pz4g.glb" > "$O/game.log" 2>&1
python3 "$H/compose_game.py" "$O/g" "$O"
python3 "$H/compose_sheets.py" "$O"
echo PACK DONE
