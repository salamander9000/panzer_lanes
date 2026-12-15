"""panzer_lanes garage-only casemate looks on the British medium hulls (gx_crusader_cm, gx_comet_cm; modular garage,
ADR 0065; designed by the game, ADR 0017): runs the British build path of build_matilda2.py + uk_common.py unchanged,
with one addition for this process only: the spec key `gun_x` moves the Gun node (the casemate gun mount) sideways
while the Turret node (the fixed superstructure) keeps its origin on the hull's ring point (`ring_x`). Without
`gun_x` the build equals build_crusader.py / build_comet.py.

    blender -b --factory-startup -P assets/source/tanks/build_gx_uk_casemate.py -- \
        --spec assets/source/tanks/specs/gx_crusader_cm.json --out assets/models/tanks/gx_crusader_cm.glb

The specs are written by scratch generators (design/models/gx_allied_cm_medium/README.md); the JSON is the source of
truth. Paint: the specs name palette swatches directly (US olive drab, the garage's unified Allied olive), not the
"uk:" scheme roles.
"""
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_matilda2 as uk_build  # noqa: E402

_frame_values = uk_build.frame_values


def frame_values(spec):
	ring, trun = _frame_values(spec)
	return ring, Vector((spec.get("gun_x", spec["ring_x"]), trun.y, trun.z))


uk_build.frame_values = frame_values

if __name__ == "__main__":
	uk_build.main()
