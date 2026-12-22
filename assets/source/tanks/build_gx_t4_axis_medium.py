"""panzer_lanes garage-only Axis medium tier-4 pieces (designed by the game, ADR 0065 / 0067 / 0017): explicit-coordinate
spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_gx_t4_axis_medium.py -- \
        --spec assets/source/tanks/specs/gx_ax_medium4.json --out assets/models/tanks/gx_ax_medium4.glb [--blend x.blend] [--strict]

Ids built with it (design/models/gx_t4_axis_medium/README.md): gx_ax_medium4 (late medium hull + turret + its gun, garage
medium hull / turret / gun T4) and gx_ax_medium4_cm (the medium casemate T4 on the same hull: `Hull` = the hull, `Turret` =
the fixed superstructure with its ball gun mount, origin on the hull's ring point, `Gun` = the casemate's own gun at the
mount). Garage-only: no data/tanks file; the spec's own `data_proposal.tank` is the stand-in data (the shape the CHECK lines
compare against).

A thin module over build_jagdpanther.py / build_luchs.py (which import build_pz4g.py / build_pz2.py), all imported unchanged:
same spec format, part types, checks, determinism (B047 / B053) and node contract (Hull > Turret > Gun > Muzzle,
TrackL/R, WheelsL/R; origin on the ground under the hull centre). It adds only the running gear of this design
(`build_wheels_gx_m4`, replaces build_luchs.build_wheels_luchs for this process): large steel-rimmed double road wheels
side by side (not interleaved: every station carries the same disc rows, `road_wheels.pairs`), carried in pairs on
external bogie units (`suspension.bogies`: a beam between the two hubs, a spring housing along it and a bracket to the
hull side), a rear drive sprocket and a front idler (build_jagdpanther's two-ring sprocket and spoked double idler, which
take any y), no return rollers. After a base build it prints build_jagdpanther's `MEASURED` hull-end inset lines.

Camo (round 3, recipe of /data/art/work/panzer_lanes/garage_t4/axis_camo_fix.md, as build_gx_t4_axis_heavy.py): the box-projection
coordinates of the palette camo FOLD back into the camo slot (6.4 x 4.8 m) instead of clamping to its edge pixel (the long hull's
nose / tail, the turret front and the long gun leave the slot and showed straight streaks); spec key `camo_scale` (default 1.0;
these ids 1.3) multiplies the coordinates before the fold, so the patches on the large, unbroken T4 plates read like the T3
panther / tiger1 fragments. Inside +-3.15 / +-2.35 m at scale 1.0 nothing changes.

Round 4 (final gate F1): the fold runs per vertex, so a long plate whose two triangles span a fold line got its palette UVs
interpolated straight across it (camo stretched ~2x along the hull). Now (1) every `base` face of a camo node is cut at the fold
planes before the projection (`cut_at_folds`, bmesh bisect on those faces only), so no face straddles a fold; (2) spec key
`camo_offset` (metres added to the projection's first coordinate before the scale) places the hull's two fold lines on existing
breaks (the glacis top / first skirt gap at y 1.96 and the fifth skirt gap at y -2.44 with `camo_scale` 1.43), and the turret /
superstructure `turret_camo_shift` keeps them off the turret and the casemate, so the mirror lines never fall mid-plate.
"""
import bmesh
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402  (cyl / obox helpers)
import build_luchs as bl  # noqa: E402  (base flow, data proposal, report lines)
import build_jagdpanther as bp  # noqa: E402  (wheel discs, sprocket, idler, hull_insets)


def build_wheels_gx_m4(nodes, rg, side):
	"""build_jagdpanther.build_wheels_panther (discs, arms, sprocket, idler) plus external bogie units per wheel pair."""
	wn = bp.build_wheels_panther(nodes, rg, side)
	bo = rg.get("suspension", {}).get("bogies")
	if not bo:
		return wn
	rw = rg["road_wheels"]
	z = rw["z"]
	for i0, i1 in bo["pairs"]:
		ya, yb = rw["y"][i0], rw["y"][i1]
		yc, span = (ya + yb) / 2, abs(ya - yb)
		x = side * bo["x"]
		# bogie beam hub to hub (between the inner and outer discs, mostly hidden), spring housing below it
		pz.obox(wn, (x, yc, z + bo["beam_dz"]), (bo["beam_w"], span, bo["beam_h"]), (0, 0, 0), "steel_dark")
		pz.cyl(wn, (x, yc - bo["housing_len"] / 2, z + bo["housing_dz"]), (x, yc + bo["housing_len"] / 2, z + bo["housing_dz"]),
			   bo["housing_r"], 8, "base")
		pz.cyl(wn, (x, yc - bo["housing_len"] / 2 - 0.03, z + bo["housing_dz"]), (x, yc + bo["housing_len"] / 2 + 0.03, z + bo["housing_dz"]),
			   bo["housing_r"] * 0.72, 8, "steel_dark")
		# bracket up to the hull side (pivot of the bogie)
		pz.obox(wn, (side * (rg["hull_x"] + bo["x"]) / 2, yc, z + bo["bracket_dz"]), (abs(bo["x"] - rg["hull_x"]) + 0.04, 0.22, 0.20),
				(0, 0, 0), "base")
		pz.cyl(wn, (side * rg["hull_x"], yc, z + bo["bracket_dz"]), (side * (bo["x"] + 0.06), yc, z + bo["bracket_dz"]), 0.075, 8,
			   "steel_dark")
	return wn


_K = 1.0
_OFF = 0.0


def _spec_scale():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	if "--spec" not in argv:
		return 1.0
	path = argv[argv.index("--spec") + 1]
	with open(bt.repo_path(path) if not os.path.isabs(path) else path) as f:
		d = json.load(f)
	return float(d.get("camo_scale", 1.0)), float(d.get("camo_offset", 0.0))


def fold(x, half):
	"""x mirrored back into [-half, half] (identity inside)."""
	t = (x + half) % (4 * half)
	return (t if t < 2 * half else 4 * half - t) - half


_ORIG_CAMO_UV = bt.Palette.camo_uv


def camo_uv_folded(self, pattern, a_m, b_m, edge=False):
	ha, hb = (m / 2 - 0.05 for m in self.cfg["camo_slot_m"])
	return _ORIG_CAMO_UV(self, pattern, fold((a_m + _OFF) * _K, ha), fold(b_m * _K, hb), edge)


def _fold_planes(half, k, lo, hi, shift=0.0):
	"""World coordinates c in [lo, hi] where (c + shift) * k crosses a fold line (an odd multiple of half)."""
	out, n = [], -9
	while n <= 9:
		c = (2 * n + 1) * half / k - shift
		if lo < c < hi:
			out.append(round(c, 6))
		n += 1
	return out


def cut_at_folds(node, pal, camo):
	"""Cut the node's `base` faces at every fold plane of the camo projection (y / x / z planes in the build frame)."""
	bm = node.bm
	faces = [f for f in bm.faces if bt.PAINTS[f.material_index] == "base"]
	if not faces:
		return
	ha, hb = (m / 2 - 0.05 for m in pal.cfg["camo_slot_m"])
	w = node.world
	vs = [v.co + w for f in faces for v in f.verts]
	lo = [min(p[i] for p in vs) for i in range(3)]
	hi = [max(p[i] for p in vs) for i in range(3)]
	planes = []
	for c in _fold_planes(ha, _K, lo[1], hi[1], _OFF + node.camo_shift):   # a = y (side and top faces)
		planes.append(((0.0, c - w.y, 0.0), (0.0, 1.0, 0.0)))
	for c in _fold_planes(ha, _K, lo[0], hi[0], _OFF + node.camo_shift):   # a = x (front / rear faces)
		planes.append(((c - w.x, 0.0, 0.0), (1.0, 0.0, 0.0)))
	for c in _fold_planes(hb, _K, lo[0], hi[0]):                           # b = x (top faces)
		planes.append(((c - w.x, 0.0, 0.0), (1.0, 0.0, 0.0)))
	for c in _fold_planes(hb, _K, lo[2], hi[2], -1.3):                     # b = z - 1.3 (side / front faces)
		planes.append(((0.0, 0.0, c - w.z), (0.0, 0.0, 1.0)))
	for co, no in planes:
		faces = [f for f in bm.faces if bt.PAINTS[f.material_index] == "base"]
		geom = list({e for f in faces for e in f.edges}) + faces + list({v for f in faces for v in f.verts})
		geom.sort(key=lambda g: (type(g).__name__, g.index))
		bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-5)
		bm.verts.index_update()
		bm.edges.index_update()
		bm.faces.index_update()


_ORIG_FINALIZE = bt.finalize


def finalize_cut(node, pal, paint_cfg, shading, mats):
	if paint_cfg.get("camo") and not node.explicit_uv:
		cut_at_folds(node, pal, paint_cfg["camo"])
	return _ORIG_FINALIZE(node, pal, paint_cfg, shading, mats)


def main():
	global _K, _OFF
	_K, _OFF = _spec_scale()
	bt.Palette.camo_uv = camo_uv_folded  # this process only: fold, not clamp
	bt.finalize = finalize_cut  # this process only: base faces cut at the fold planes first
	bl.build_wheels_luchs = build_wheels_gx_m4  # this process only: this design's running gear in build_luchs' flow
	bl.main()
	if "--variants" not in sys.argv:
		spec = bt.load_json(sys.argv[sys.argv.index("--spec") + 1])
		bp.hull_insets(spec["blueprint"].get("hull_roof_z", 1.90))


if __name__ == "__main__":
	main()
