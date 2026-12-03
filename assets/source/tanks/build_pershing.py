"""panzer_lanes M26 Pershing builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_pershing.py -- \
        --spec assets/source/tanks/specs/pershing.json --out assets/models/tanks/pershing.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_pershing.py -- --spec assets/source/tanks/specs/pershing.json \
        --variants assets/source/tanks/specs/pershing_variants.json --out assets/models/tanks/pershing_variants.glb

Thin wrapper (design/models/pershing/README.md): the M26 is built by `build_m24.py` unchanged (torsion-bar dual road
wheels on trailing arms, dual return rollers, toothed dual sprocket and dual compensating idler, all positioned by
the spec, so the M26's rear sprocket and front idler are only spec values) and the part types of `build_stuart.py`
(cast turret and gun shield as convex hulls of rounded plan / section levels, MODEL_GUIDE rule 5). This module adds
only a measurement printout for the data proposal (MODEL_GUIDE section 3), read off the built meshes after the build:

- `HULLBOX`: hull body length / width / roof (Hull + tracks + wheels, no turret, no gun);
- `MEASURED hull-end insets`: the ADR 0030 front / rear pairs of the side silhouette (Hull + running gear);
- `TURRETBOX`: turret box (shell + gun shield, no cupola / MG / fittings above the roof crown) and its centre from the
  pivot, as `shape.turret` wants it.
"""
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_m24 as m24  # noqa: E402  (imports build_stuart / build_tank; patches Node.convex / Node.bevel for this process)

_exists = os.path.exists


def _exists_with_barrel(path):
	"""The shared gun file m3_90 (M26 and M36) carries no `barrel_length_m` (each tank sets its own, data/README
	barrel precedence: configuration > gun file > tank shape.muzzle). build_m24.main reads the gun file's key
	whenever the file exists; treating a gun file without the key as absent gives the same precedence (falls
	through to the tank's shape.muzzle) without changing build_m24.py. This process only."""
	if not _exists(path):
		return False
	if os.sep + os.path.join("data", "guns") + os.sep in path and path.endswith(".json"):
		import json
		with open(path) as f:
			return "barrel_length_m" in json.load(f)
	return True


os.path.exists = _exists_with_barrel


def _world_verts(names):
	out = []
	for ob in bpy.data.objects:
		if ob.type == "MESH" and ob.name in names:
			out += [ob.matrix_world @ v.co for v in ob.data.vertices]
	return out


def measure():
	bpy.context.view_layer.update()
	body = _world_verts({"Hull", "TrackL", "TrackR", "WheelsL", "WheelsR"})
	if not body:
		return
	lo = [min(v[i] for v in body) for i in range(3)]
	hi = [max(v[i] for v in body) for i in range(3)]
	print("HULLBOX length %.3f (y %+.3f .. %+.3f) width %.3f (x %+.3f .. %+.3f) top %.3f" % (
		hi[1] - lo[1], lo[1], hi[1], hi[0] - lo[0], lo[0], hi[0], hi[2]))
	# ADR 0030 insets: in the side silhouette, the frontmost y per 5 cm height band; the line from the front point at
	# `from` height to the roof must keep every body point behind it
	roof = 1.62
	for end, sgn in (("front", 1), ("rear", -1)):
		tip = max(sgn * v[1] for v in body)
		bands = {}
		for v in body:
			k = round(v[2] / 0.05)
			bands[k] = max(bands.get(k, -9), sgn * v[1])
		prof = sorted((k * 0.05, tip - y) for k, y in bands.items())  # (z, inset from the tip)
		best = None
		for zf, ins_f in prof:
			if ins_f > 0.02 or zf > roof:
				continue
			# smallest top inset t such that inset(z) >= (z - zf) / (roof - zf) * t for every band above zf
			t = min([ins / ((z - zf) / (roof - zf)) for z, ins in prof if zf < z <= roof + 1e-6] or [0.0])
			if best is None or t > best[1]:
				best = (zf, t)
		print("MEASURED hull-end insets %s: from %.2f top %.2f (tip %+.3f)" % (end, best[0], best[1], sgn * tip))
	tur = [ob for ob in bpy.data.objects if ob.name == "Turret"]
	gun = [ob for ob in bpy.data.objects if ob.name == "Gun"]
	if tur and gun:
		vv = [tur[0].matrix_world @ v.co for v in tur[0].data.vertices if (tur[0].matrix_world @ v.co).z <= 2.53]
		gv = [gun[0].matrix_world @ v.co for v in gun[0].data.vertices if (gun[0].matrix_world @ v.co).y <= 2.2]
		pv = tur[0].matrix_world.translation
		allv = vv + gv
		lo = [min(v[i] for v in allv) for i in range(3)]
		hi = [max(v[i] for v in allv) for i in range(3)]
		print("TURRETBOX length %.3f width %.3f height %.3f (above the ring) box_offset %+.3f (y %+.3f .. %+.3f, pivot y %+.3f)" % (
			hi[1] - lo[1], hi[0] - lo[0], hi[2] - pv.z, (hi[1] + lo[1]) / 2 - pv.y, lo[1], hi[1], pv.y))


if __name__ == "__main__":
	m24.main()
	if "--variants" not in sys.argv:
		measure()
