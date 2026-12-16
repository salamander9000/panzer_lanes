"""panzer_lanes garage-only Allied medium T4 pieces (gx_al_medium4, gx_al_medium4_cm; modular garage, ADR 0065; designed
by the game, ADR 0017): runs the British build path of build_matilda2.py + uk_common.py unchanged, with two additions
for this process only:

- `running_gear.bogie_parts`: spec parts (any build_pz4g / uk_common part type) built into the WheelsL / WheelsR nodes,
  given for the right side (+x) and mirrored for the left, so the paired-wheel bogie units (brackets, arms, spring
  cylinders, hub caps) take the running-gear paint and weathering like the wheels;
- `running_gear.cull_hidden` {z_min, y_abs_max, tracks}: after the running gear of a side is built, faces of WheelsL/R (and of
  TrackL/R when `tracks` is true) whose vertices all lie above z_min and within |y| <= y_abs_max are deleted: the parts the
  full-length skirts and the guards hide from every side (upper wheel halves, return rollers); idler and sprocket outside the
  skirts stay whole;
- the spec key `gun_x` (as build_gx_uk_casemate.py) moves the Gun node (a casemate gun mount) sideways while the Turret
  node keeps its origin on the hull's ring point (`ring_x`).

Without both keys the build equals build_comet.py.

    blender -b --factory-startup -P assets/source/tanks/build_gx_t4_allied_medium.py -- \
        --spec assets/source/tanks/specs/gx_al_medium4.json --out assets/models/tanks/gx_al_medium4.glb

The specs are written by a scratch generator (design/models/gx_t4_allied_medium/README.md); the JSON is the source of
truth. Paint: the specs name palette swatches directly (US olive drab, the garage's unified Allied olive).
"""
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_matilda2 as uk_build  # noqa: E402
import uk_common as uk  # noqa: E402

_frame_values = uk_build.frame_values
_build_wheels = uk_build.build_wheels


def frame_values(spec):
	ring, trun = _frame_values(spec)
	return ring, Vector((spec.get("gun_x", spec["ring_x"]), trun.y, trun.z))


def build_wheels(nodes, rg, side):
	wn = _build_wheels(nodes, rg, side)
	for p in rg.get("bogie_parts", []):
		before = set(wn.bm.faces)
		uk.build_part(wn, p)
		if side < 0:
			new = [f for f in wn.bm.faces if f not in before and f.is_valid]
			for v in {v for f in new for v in f.verts}:
				v.co.x = -v.co.x
			bmesh.ops.reverse_faces(wn.bm, faces=new)
	cull = rg.get("cull_hidden")
	if cull:
		names = [wn.name] + (["Track" + ("L" if side < 0 else "R")] if cull.get("tracks") else [])
		for nm in names:
			bm = nodes[nm].bm
			dead = [f for f in bm.faces if all(v.co.z > cull["z_min"] and abs(v.co.y) <= cull["y_abs_max"] for v in f.verts)]
			if dead:
				bmesh.ops.delete(bm, geom=dead, context="FACES")
	wn.bm.normal_update()
	return wn


uk_build.frame_values = frame_values
uk_build.build_wheels = build_wheels

if __name__ == "__main__":
	uk_build.main()
