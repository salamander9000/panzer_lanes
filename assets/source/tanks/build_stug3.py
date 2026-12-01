"""panzer_lanes StuG III Ausf. G builder (reference-driven, ADR 0017): spec -> assets/models/tanks/stug3.glb.

    blender -b --factory-startup -P assets/source/tanks/build_stug3.py -- \
        --spec assets/source/tanks/specs/stug3.json --out assets/models/tanks/stug3.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_stug3.py -- \
        --spec assets/source/tanks/specs/stug3.json --variants assets/source/tanks/specs/stug3_variants.json \
        --out assets/models/tanks/stug3_variants.glb

Builds with pz3_common.py (the Pz III family builder; the StuG spec includes specs/pz3_chassis.json for the lower
hull, fenders and the torsion-bar running gear). This module only adds the casemate convention (decided by the
models-t1 orchestrator, design/models/stug3/README.md):

- the whole casemate superstructure is part of `Hull`;
- `Turret` = the gun mount: a small mesh (the dark gun-opening backing plate that traverses with the gun) with its
  origin on the real gun traverse pivot (spec `ring_x` = lateral offset of the gun, `blueprint.ring_y` / `ring_z`);
  the game turns it by the gun yaw relative to the hull (+-10 deg, data turret.gun_arc_deg);
- `Gun` (child) with its origin on the trunnion, the mantlet that elevates with the gun inside the Gun mesh;
- the data compare the muzzle with `barrel_length_m` measured from the HULL CENTRE (casemate: the sim's muzzle is
  barrel_length_m straight ahead of the hull centre), so the CHECK lines here use the muzzle's forward distance from
  the hull centre instead of from the ring (`hull_centre_to_muzzle`, `barrel <gun id>`).

pz3_common is not edited (its pz3 output stays byte-identical): the two data checks are swapped in this process only.
References, measurements and method: design/models/stug3/README.md.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pz3_common as pc  # noqa: E402

_check = pc.check
_ring = {"y": 0.0}


def casemate_data_checks(spec, data, ring, problems):
	"""Measured (spec blueprint) vs the data file `shape` for a casemate: no ring; muzzle from the hull centre."""
	_ring["y"] = ring.y
	if data is None:
		return
	sh = data["shape"]
	bp = spec["blueprint"]
	_check("gun_axis_z", bp["gun_axis_z"], sh["muzzle"]["height_m"], problems)
	g = pc.gun_file(spec["gun_ids"][spec.get("base_gun", "base")])
	bl = g["barrel_length_m"] if g and "barrel_length_m" in g else sh["muzzle"]["barrel_length_m"]
	_check("hull_centre_to_muzzle", bp["muzzle_y"], bl, problems)
	print("CHECK gun_lateral_offset drawing/model %+.3f (sim: muzzle on the hull centreline; casemate pivot x)" % spec.get("ring_x", 0.0))
	for k, dk in (("hull_length", "length_m"), ("hull_width", "width_m"), ("hull_height", "height_m")):
		if k in bp:
			_check(k, bp[k], sh["hull"][dk], problems)


def casemate_check(name, model_v, data_v, problems):
	"""Variants build: pz3_common compares muzzle_y - ring.y with the gun's barrel_length_m; a casemate measures from
	the hull centre, so the ring y is added back."""
	if name.startswith("barrel "):
		model_v += _ring["y"]
	return _check(name, model_v, data_v, problems)


def _setup(args):
	res = _orig_setup(args)
	_ring["y"] = res[4].y
	return res


_orig_setup = pc.setup

if __name__ == "__main__":
	pc.data_checks = casemate_data_checks
	pc.check = casemate_check
	pc.setup = _setup
	pc.main()
