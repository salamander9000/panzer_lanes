"""panzer_lanes garage-only Axis light T4 pieces (designed by the game, ADR 0065 / 0017): explicit-coordinate spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_gx_t4_axis_light.py -- \
        --spec assets/source/tanks/specs/gx_ax_light4.json --out assets/models/tanks/gx_ax_light4.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_gx_t4_axis_light.py -- \
        --spec assets/source/tanks/specs/gx_ax_light4.json --variants assets/source/tanks/specs/gx_ax_light4_variants.json \
        --out assets/models/tanks/gx_ax_light4_variants.glb

Id built with it (design/models/gx_t4_axis_light/README.md): gx_ax_light4, the compact "Luchs II" light tank of the
modular garage (hull light T4, turret light T4, its base gun = gun light T4; the variants glb adds the autocannon T4
`Gun_gx_ac_ax4`). Garage-only: no data/tanks file; the variants spec's `data_proposal.tank` is the stand-in data.

A thin module over build_luchs.py (which imports build_pz4g.py / build_pz2.py), all imported unchanged: same spec format,
part types, checks, variants build, determinism (B047 / B053) and node contract (Hull > Turret > Gun > Muzzle, TrackL/R,
WheelsL/R; origin on the ground under the hull centre). It only swaps in its own running gear (`build_wheels_t4`):

- dual road wheels per station, not interleaved (`road_wheels.y`; an outer dished, rubber-tyred disc with the lathe
  `profile` and hub bolts, and a plain inner disc `inner_profile` at `x.in` (`inner_segs`), the track guide horns running between them);
- torsion-bar trailing arms and an axle per station (`suspension` as in build_luchs);
- return rollers on brackets from the hull side (`return_rollers.r`, `yz`, `x`, `width`, `profile`);
- shock absorbers on the stations listed in `suspension.shock_on` (`shock`: hull end y / z offset, radius);
- sprocket and idler: build_luchs._spoked_ring, unchanged;
- the camo projection FOLDS instead of CLAMPING outside the palette's camo slot (spec keys `camo_scale`: coordinates
  multiplied before the fold, > 1 = smaller patches; `camo_offset_m`: where the folds fall), and every `base` face is cut
  at the fold planes first so no face interpolates across a fold: the garage-t4 Axis camo fix, copied from
  build_gx_t4_axis_heavy.py (recipe and measurements: design/models/gx_t4_axis_light/README.md "Camo scale").
"""
import json
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402
import build_luchs as bl  # noqa: E402


def build_wheels_t4(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw = rg["road_wheels"]
	sus = rg["suspension"]
	b = rw.get("bolts")
	w = rw["width"]
	for y in rw["y"]:
		xo = rw["x"]["out"]
		pz.lathe_x(wn, [tuple(p) for p in rw["profile"]], side * (xo + w / 2), side, y, rw["z"], rw["segs"], rw["paints"], "steel_dark", "base")
		xi = rw["x"]["in"]
		pz.lathe_x(wn, [tuple(p) for p in rw["inner_profile"]], side * (xi + w / 2), side, y, rw["z"], rw.get("inner_segs", rw["segs"]), rw["inner_paints"], None, None)
		if b:
			xf = side * (xo + w / 2 - rw["profile"][2][1])
			pts = [(xf, y + b["rc"] * math.cos(2 * math.pi * (k + 0.5) / b["n"]), rw["z"] + b["rc"] * math.sin(2 * math.pi * (k + 0.5) / b["n"]))
				   for k in range(b["n"])]
			pz.build_one(wn, {"type": "studs", "points": pts, "normal": [side, 0, 0], "size": b["size"], "height": b["height"], "paint": "steel_dark"})
		a = (side * sus["arm_x"], y, rw["z"])
		p = (side * sus["arm_x"], y + sus["pivot"][0], rw["z"] + sus["pivot"][1])
		pz.cyl(wn, a, p, sus["arm_r"], 6, "steel_dark")
		pz.cyl(wn, (side * sus["arm_x"], y, rw["z"]), (side * (xi - w / 2 + 0.02), y, rw["z"]), sus.get("axle_r", 0.05), 8, "steel_dark")
	sh = sus.get("shock")
	for i in sus.get("shock_on", []):
		y = rw["y"][i]
		x = side * sh["x"]
		p0 = (x, y + sh["dy"][0], rw["z"] + sh["dz"][0])
		p1 = (x, y + sh["dy"][1], rw["z"] + sh["dz"][1])
		pz.cyl(wn, p0, p1, sh["r"], 8, "steel_dark")
		pz.cyl(wn, p1, (x, y + sh["dy"][1] + (sh["dy"][1] - sh["dy"][0]) * 0.35, rw["z"] + sh["dz"][1] + (sh["dz"][1] - sh["dz"][0]) * 0.35), sh["r"] * 0.6, 6, "steel_dark")
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		pz.lathe_x(wn, [tuple(q) for q in rr["profile"]], side * (rr["x"] + rr["width"] / 2), side, y, z, rr.get("segs", 10), rr["paints"], "steel_dark", None)
		pz.cyl(wn, (side * rg["hull_x"], y, z), (side * (rr["x"] - rr["width"] / 2), y, z), rr.get("axle_r", 0.035), 6, "steel_dark")
		br = rr.get("bracket")
		if br:
			pz.build_one(wn, {"type": "obox", "c": [side * (rg["hull_x"] + br["size"][0] / 2), y, z + br["dz"]], "size": br["size"], "paint": "base"})
	bl._spoked_ring(wn, rg["sprocket"], side, rg["wheel_x"])
	bl._spoked_ring(wn, rg["idler"], side, rg["wheel_x"])
	return wn


bl.build_wheels_luchs = build_wheels_t4  # the Luchs build steps with this running gear


# ----------------------------------------------------------------------------------------------- camo fold + cut (garage-t4 Axis camo fix)
# Copied from build_gx_t4_axis_heavy.py (corrected recipe): fold instead of clamp, `camo_scale` / `camo_offset_m`, and every
# `base` face cut at the fold planes before the projection so no face interpolates across a fold.

def _spec_keys():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	if "--spec" not in argv:
		return 1.0, 0.0
	path = argv[argv.index("--spec") + 1]
	with open(path if os.path.isabs(path) else bt.repo_path(path)) as f:
		s = json.load(f)
	return float(s.get("camo_scale", 1.0)), float(s.get("camo_offset_m", 0.0))


K, OFF = _spec_keys()
MARGIN = 0.05  # metres kept off the slot edge (as the pz4g kits' fold)


def fold(x, half):
	"""x mirrored back into [-half, half] (identity inside)."""
	t = (x + half) % (4 * half)
	return (t if t < 2 * half else 4 * half - t) - half


def halves(pal):
	return [m / 2 - MARGIN for m in pal.cfg["camo_slot_m"]]


_ORIG_UV = bt.Palette.camo_uv
_ORIG_FINALIZE = bt.finalize


def camo_uv_folded(self, pattern, a_m, b_m, edge=False):
	ha, hb = halves(self)
	return _ORIG_UV(self, pattern, fold((a_m + OFF) * K, ha), fold(b_m * K, hb), edge)


def _fold_lines(lo, hi, half, shift, k):
	"""World coordinates c in (lo, hi) where (c + shift) * k = +-half, +-3 half, ... (the fold lines)."""
	out = set()
	lim = max(abs(lo), abs(hi)) + abs(shift) + 1.0
	n = 0
	while (2 * n + 1) * half / k <= lim:
		for sg in (1.0, -1.0):
			c = sg * (2 * n + 1) * half / k - shift
			if lo < c < hi:
				out.add(round(c, 6))
		n += 1
	return sorted(out)


def cut_at_folds(node, pal):
	"""Bisect the node's `base` faces at every fold plane inside their extent (world frame = build frame + node.world)."""
	bm = node.bm
	base_id = bt.PAINTS.index("base") if "base" in bt.PAINTS else None
	if base_id is None:
		return 0
	ha, hb = halves(pal)
	w = node.world
	faces = [f for f in bm.faces if f.material_index == base_id]
	if not faces:
		return 0
	vs = {v for f in faces for v in f.verts}
	lo = [min(v.co[i] + w[i] for v in vs) for i in range(3)]
	hi = [max(v.co[i] + w[i] for v in vs) for i in range(3)]
	planes = []
	planes += [(1, c) for c in _fold_lines(lo[1], hi[1], ha, OFF + node.camo_shift, K)]   # a = y (side / top faces)
	planes += [(0, c) for c in _fold_lines(lo[0], hi[0], ha, OFF + node.camo_shift, K)]   # a = x (front / rear faces)
	planes += [(0, c) for c in _fold_lines(lo[0], hi[0], hb, 0.0, K)]                     # b = x (top faces)
	planes += [(2, c) for c in _fold_lines(lo[2], hi[2], hb, -1.3, K)]                    # b = z - 1.3 (side / front faces)
	n = 0
	for axis, c in sorted(set(planes)):
		faces = [f for f in bm.faces if f.material_index == base_id]
		geom = list({e for f in faces for e in f.edges}) + list({v for f in faces for v in f.verts}) + faces
		no = Vector((0, 0, 0))
		no[axis] = 1.0
		co = Vector((0, 0, 0))
		co[axis] = c - w[axis]
		bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=no)
		n += 1
	pz.canonical_order(bm)
	return n


def finalize_cut(node, pal, paint_cfg, shading, mats):
	if paint_cfg.get("camo") and not node.explicit_uv:
		cut_at_folds(node, pal)
	return _ORIG_FINALIZE(node, pal, paint_cfg, shading, mats)


bt.Palette.camo_uv = camo_uv_folded
bt.finalize = finalize_cut

if __name__ == "__main__":
	bl.main()
