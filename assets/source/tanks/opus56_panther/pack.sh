#!/bin/bash
# Final build + every check and sheet of the critic pack. usage: pack.sh <scratch dir> (needs unbaked ref glbs in $REF, see README)
# GPU renders take the shared lock. CHECK_ATTACHED = path of check_attached.py (skipped when missing).
set -e
H=$(cd "$(dirname "$0")" && pwd); W=$(cd "$H/../../../.." && pwd); O=$1; mkdir -p "$O/c" "$O/g"
REF=${REF:-/data/art/work/panzer_lanes/opus56_panther/ref}
CHECK_ATTACHED=${CHECK_ATTACHED:-$W/assets/source/tanks/check_attached.py}
B="blender -b --factory-startup"
GPU="flock /tmp/opencode/pl-bake.lock $B"
S="$W/assets/source/tanks/specs/opus56_panther.json"
cd "$W"
"$H/round.sh" "$O" | tee "$O/round.log"
cp "$S" "$O/spec_1.json"
$B -P "$H/build.py" -- --out assets/models/tanks/opus56_panther.glb > "$O/build.log" 2>&1
sha256sum "$O/opus56_panther.glb" assets/models/tanks/opus56_panther.glb "$O/spec_1.json" "$S" | tee "$O/sha.log"
$B -P "$H/build.py" -- --full --spec-out "$O/spec_full.json" --out "$O/full.glb" > "$O/build_full.log" 2>&1  # hidden faces kept: every part can be found
cmp "$O/spec_full.json" "$S"
if [ -f "$CHECK_ATTACHED" ]; then
	for k in full opus56_panther; do
		$B -P "$CHECK_ATTACHED" -- opus56_panther --spec "$S" --glb "$O/$k.glb" --json "$O/attached_$k.json" > "$O/attached_$k.log" 2>&1 && e=0 || e=$?
		echo "ATTACHED $k.glb exit $e: $(grep -- '--- opus56' "$O/attached_$k.log")" | tee -a "$O/attached.log"
	done
fi
$B -P "$H/seat_check.py" -- "$O/full.glb" 2>/dev/null | grep SEAT | tee "$O/seat.log"
$B -P "$H/clearance.py" -- "$O/opus56_panther.glb" 2>/dev/null | grep -E "CLEAR|WORST|MANTLET" > "$O/clearance.log"; tail -4 "$O/clearance.log"
$B -P "$H/wreck_pose.py" -- "$O/opus56_panther.glb" 1 2>/dev/null | grep WRECK > "$O/wreck.log"; grep SUMMARY "$O/wreck.log" | cut -c1-200
godot --headless --path . --script "res://${H#$W/}/check_contract.gd" -- "$O/opus56_panther.glb" 2>&1 | grep -vE "^$|Godot" | tee "$O/contract.log"
$GPU -P "$H/closeups.py" -- "$O/opus56_panther.glb" "$O/c" all 40 > "$O/closeups.log" 2>&1
$GPU -P "$H/lineup.py" -- "$O/c" "$REF/pz4g.glb" "$O/opus56_panther.glb" "$REF/tiger1.glb" > "$O/lineup.log" 2>&1
$GPU -P "$H/game_sheet.py" -- "$O/g" panther="$O/opus56_panther.glb" tiger1="$REF/tiger1.glb" pz4g="$REF/pz4g.glb" > "$O/game.log" 2>&1
python3 "$H/compose_game.py" "$O/g" "$O"
python3 "$H/compose_sheets.py" "$O"
echo PACK DONE
