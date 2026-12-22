#!/bin/bash
# Build and every geometry check (unbaked). usage: pack.sh <scratch dir> [renders]
#   renders: also the approval-light close-ups, lineup and game sheet of the unbaked model (needs unbaked ref glbs in $REF, see README)
# GPU renders take the shared lock. CHECK_ATTACHED = path of check_attached.py (skipped when missing).
# Writes nothing under assets/: a baked model stays baked.
set -e
H=$(cd "$(dirname "$0")" && pwd); W=$(cd "$H/../../../.." && pwd); O=$1; mkdir -p "$O/full" "$O/c" "$O/g"
ID=$(python3 -c "import json; print(json.load(open('$H/spec.json'))['id'])")
REF=${REF:-/data/art/work/panzer_lanes/opus56_panther/ref}
CHECK_ATTACHED=${CHECK_ATTACHED:-$W/assets/source/tanks/check_attached.py}
B="blender -b --factory-startup"
GPU="flock /tmp/opencode/pl-bake.lock $B"
S="$W/assets/source/tanks/specs"
cd "$W"
"$H/round.sh" "$O" | tee "$O/round.log"
$B -P "$H/build.py" -- --variants --out "$O/${ID}_variants.glb" 2>&1 | grep -E "TRIS|HITBOX|Error|Traceback"
# hidden faces kept: every part can be found
$B -P "$H/build.py" -- --full --out "$O/full/$ID.glb" --spec-out "$O/spec_full.json" > "$O/build_full.log" 2>&1
$B -P "$H/build.py" -- --full --variants --out "$O/full/${ID}_variants.glb" >> "$O/build_full.log" 2>&1
cmp "$O/spec_full.json" "$S/$ID.json"
if [ -f "$CHECK_ATTACHED" ]; then
	for k in full .; do
		$B -P "$CHECK_ATTACHED" -- "$ID" --model-dir "$O/$k" --spec-dir "$S" > "$O/attached_${k/./shipped}.log" 2>&1 && e=0 || e=$?
		echo "ATTACHED ${k/./shipped} exit $e: $(grep -- "--- $ID" "$O/attached_${k/./shipped}.log")"
	done
fi
$B -P "$H/build.py" -- --full closed --out "$O/full/closed.glb" >> "$O/build_full.log" 2>&1
$B -P "$H/seat_check.py" -- "$O/full/closed.glb" 2>/dev/null | grep SEAT
$B -P "$H/clearance.py" -- "$O/$ID.glb" 2>/dev/null | grep -E "CLEAR|WORST|MANTLET" > "$O/clearance.log"; grep WORST "$O/clearance.log"
$B -P "$H/wreck_pose.py" -- "$O/$ID.glb" 1 2>/dev/null | grep "WRECK SUMMARY"
godot --headless --path . --script "res://${H#$W/}/check_contract.gd" -- "$O/$ID.glb" 2>&1 | grep -vE "^$|Godot" | tee "$O/contract.log"
[ "$2" = renders ] || exit 0
$GPU -P "$H/closeups.py" -- "$O/$ID.glb" "$O/c" all 40 > "$O/closeups.log" 2>&1
$GPU -P "$H/lineup.py" -- "$O/c" "$REF/pz4g.glb" "$O/$ID.glb" "$REF/tiger1.glb" > "$O/lineup.log" 2>&1
$GPU -P "$H/game_sheet.py" -- "$O/g" panther="$O/$ID.glb" tiger1="$REF/tiger1.glb" pz4g="$REF/pz4g.glb" > "$O/game.log" 2>&1
python3 "$H/compose_game.py" "$O/g" "$O"
python3 "$H/compose_sheets.py" "$O"
