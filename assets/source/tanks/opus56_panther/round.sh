#!/bin/bash
# One round: build, ortho renders in the drawing's frames, overlay numbers. usage: round.sh <scratch outdir>
set -e
H=$(cd "$(dirname "$0")" && pwd); O=$1; mkdir -p "$O"
B="blender -b --factory-startup"
$B -P "$H/build.py" -- --out "$O/opus56_panther.glb" 2>&1 | grep -E "TRIS|EXTENT|LINK|CHECK|WROTE|Error|error|Traceback|File|line " || true
$B -P "$H/render_ortho.py" -- "$O/opus56_panther.glb" "$O" >/dev/null 2>"$O/err.txt" || cat "$O/err.txt"
python3 "$H/overlay.py" "$O"
