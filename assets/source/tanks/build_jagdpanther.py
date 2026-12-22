"""panzer_lanes Jagdpanther builder: explicit-coordinate spec -> .glb, on the chassis of the former Panther (Ausf. G) model,
which since 2026-12-22 is only the Jagdpanther's base (the game's `panther` is built by panther/build.py).

    blender -b --factory-startup -P assets/source/tanks/build_jagdpanther.py -- \
        --spec assets/source/tanks/specs/jagdpanther.json --out assets/models/tanks/jagdpanther.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_jagdpanther.py -- \
        --spec assets/source/tanks/specs/jagdpanther.json --variants assets/source/tanks/specs/jagdpanther_variants.json \
        --out assets/models/tanks/jagdpanther_variants.glb

A thin module over build_luchs.py (Luchs: interleaved running gear, German scheme; its base / variants / data-proposal
flow, part types from build_pz4g.py, determinism fixes, CHECK / TRIS / TURRETBOX / HULLBOX lines), imported unchanged.
This module adds only what the Panther needs (design/models/jagdpanther/chassis_former_panther/README.md):

- Running gear (`build_wheels_panther`, replaces build_luchs.build_wheels_luchs for this process): eight stations of
  double road wheels per side, interleaved in four disc rows (`road_wheels.pairs`: the disc rows of station i are
  pairs[i % 2], station 0 at the front; `road_wheels.discs` {row: x, segs, profile, paints, cap0, bolts}), one
  torsion-bar arm per station, a front sprocket with two toothed rings either side of the guide horns on a dished disc
  with lightening holes, a spoked double-ring rear idler, small return rollers (`return_rollers.x` = their two ring
  faces) and no others: the track's upper run rests on the wheels (`track.sag` 0).
- `MEASURED` lines after a base build: the ADR 0030 hull-end insets from the Hull + track silhouette in the side view
  (as build_churchill.hull_insets, read off the finished objects), for the data proposal.
- Variants (ADR 0025) are build_luchs.build_variants (Turret_ / Gun_ / Kit_ parts). Conversions on the Panther chassis
  (ADR 0038: `hulls` / `turrets` with a `pivot` / `mount_guns` in jagdpanther_variants.json; Jagdpanther since 2026-12-03)
  are built by build_pz4g.build_conversions and finalized in the same step (`build_variants`); a duplicate Muzzle_ name
  is fixed in the exported glb.

Deterministic for both builds (B047). Axes and node contract as build_tank.py: Blender +Y forward, +X right, +Z up,
origin on the ground under the hull centre; Hull (root) > Turret (origin on the ring) > Gun (origin on the trunnion) >
Muzzle (empty); TrackL/TrackR, WheelsL/WheelsR under Hull.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402  (part types, lathe / annulus helpers)
import build_luchs as bl  # noqa: E402  (base / variants flow, data proposal, report lines)
import build_pz2 as p2  # noqa: E402  (finalize step, wrapped for the conversions)


# ----------------------------------------------------------------------------------------------- running gear

def _sprocket(wn, sp, side):
	"""Two toothed rings (x = `rings`) on a dished disc (`disc_profile` [r, a] inwards from `disc_out`) with dark
	lightening holes."""
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * i / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	for xr in sp["rings"]:
		pz.annulus_x(wn, outer, inner, side * (xr + sp["ring_w"] / 2), sp["ring_w"], "base", inner_wall=False)
	pz.lathe_x(wn, [tuple(p) for p in sp["disc_profile"]], side * sp["disc_out"], side, sp["y"], sp["z"], sp["segs"],
			   sp.get("disc_paints", "base"), "steel_dark", None)
	prof = sp["disc_profile"]
	for i in range(sp["holes"]):
		a = 2 * math.pi * (i + 0.5) / sp["holes"]
		cy, cz = sp["y"] + sp["hole_rc"] * math.cos(a), sp["z"] + sp["hole_rc"] * math.sin(a)
		depth = next(p1[1] + (p2[1] - p1[1]) * (sp["hole_rc"] - p1[0]) / (p2[0] - p1[0])
					 for p1, p2 in zip(prof, prof[1:]) if p1[0] <= sp["hole_rc"] <= p2[0])
		xo = side * (sp["disc_out"] - depth + 0.004)
		wn.flat(bt.circle(sp["hole_r"], 6), bt.frame((xo, cy, cz), (0, 1, 0), (0, 0, side), (side, 0, 0)), "grille")
	pz.cyl(wn, (side * (sp["rings"][0] - 0.02), sp["y"], sp["z"]), (side * 0.9, sp["y"], sp["z"]), 0.09, 8, "base")


def _idler(wn, idl, side):
	"""Double ring (x = `rings`; spokes on the rings listed in `spoke_rings`, default all), one hub lathe (`hub_profile` inwards from `hub_out`), axle to the hull."""
	segs = idl["segs"]
	ring_o = [(idl["y"] + idl["r"] * math.cos(2 * math.pi * i / segs), idl["z"] + idl["r"] * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
	ring_i = [(idl["y"] + idl["inner_r"] * math.cos(2 * math.pi * i / segs), idl["z"] + idl["inner_r"] * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
	for k, xr in enumerate(idl["rings"]):
		x = side * (xr + idl["ring_w"] / 2)
		pz.annulus_x(wn, ring_o, ring_i, x, idl["ring_w"], "base", inner_wall=k == len(idl["rings"]) - 1)
		xs = side * xr
		for i in range(idl["spokes"] if k in idl.get("spoke_rings", range(len(idl["rings"]))) else 0):
			a = 2 * math.pi * (i + 0.5 * k) / idl["spokes"]
			p0 = (xs, idl["y"] + idl["hub_r"] * math.cos(a), idl["z"] + idl["hub_r"] * math.sin(a))
			p1 = (xs, idl["y"] + (idl["inner_r"] + 0.01) * math.cos(a), idl["z"] + (idl["inner_r"] + 0.01) * math.sin(a))
			pz.cyl(wn, p0, p1, idl["spoke_r"], 4, "base", caps=False)
	pz.lathe_x(wn, [tuple(p) for p in idl["hub_profile"]], side * idl["hub_out"], side, idl["y"], idl["z"], 10, "base", "steel_dark", None)
	pz.cyl(wn, (side * (idl["rings"][0] - 0.02), idl["y"], idl["z"]), (side * 0.9, idl["y"], idl["z"]), 0.07, 8, "base")


def build_wheels_panther(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw = rg["road_wheels"]
	sus = rg["suspension"]
	w = rw["width"]
	b = rw.get("bolts")
	for k, y in enumerate(rw["y"]):
		rows = rw["pairs"][k % 2]
		for row in rows:
			d = rw["discs"][row]
			xo = side * (d["x"] + w / 2)
			pz.lathe_x(wn, [tuple(p) for p in d["profile"]], xo, side, y, rw["z"], d["segs"], d["paints"], d.get("cap0", "steel_dark"), None)
			if b and d.get("bolts"):  # hub bolt heads on the hub cap slope
				xf = side * (d["x"] + w / 2 + 0.025)
				pts = [(xf, y + b["rc"] * math.cos(2 * math.pi * (j + 0.5) / b["n"]), rw["z"] + b["rc"] * math.sin(2 * math.pi * (j + 0.5) / b["n"])) for j in range(b["n"])]
				pz.build_one(wn, {"type": "studs", "points": pts, "normal": [side, 0, 0], "size": b["size"], "height": b["height"], "paint": "steel_dark"})
		a = Vector((side * sus["arm_x"], y, rw["z"]))
		p = Vector((side * sus["arm_x"], y + sus["pivot"][0], rw["z"] + sus["pivot"][1]))
		pz.cyl(wn, a, p, sus["arm_r"], 6, "steel_dark")
		if sus.get("axle", True):  # axle stub from the arm to the innermost disc (`axle` false: hidden, not built)
			x_in = min(rw["discs"][r]["x"] for r in rows) - w / 2
			pz.cyl(wn, (side * sus["arm_x"], y, rw["z"]), (side * (x_in + 0.02), y, rw["z"]), 0.05, 8, "steel_dark")
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		x0, x1 = rr["x"]
		pz.lathe_x(wn, [(0.03, -0.02), (rr["r"], 0.0), (rr["r"], x1 - x0)], side * x1, side, y, z, 10, ["steel_dark", "rubber"], "steel_dark", None)
		pz.obox(wn, (side * (rg["hull_x"] + x0) / 2, y, z), ((x0 - rg["hull_x"]), 0.06, 0.06), (0, 0, 0), "base")
	_sprocket(wn, rg["sprocket"], side)
	_idler(wn, rg["idler"], side)
	return wn


# ----------------------------------------------------------------------------------------------- measurements

def hull_insets(top):
	"""ADR 0030 hull-end insets from the finished objects (Hull + tracks, world coordinates): at each height the most
	forward / rearward point, relative to the overall front / rear end (as build_churchill.hull_insets)."""
	pts = []
	for nm in ("Hull", "TrackL", "TrackR"):
		ob = bpy.data.objects.get(nm)
		if ob is None:
			return
		pts += [(ob.matrix_world @ v.co) for v in ob.data.vertices]
	yf, yr = max(p.y for p in pts), min(p.y for p in pts)
	rows = []
	for k in range(0, 21):
		z = 0.1 * k
		if z > top + 1e-6:
			break
		ys = [p.y for p in pts if z - 0.05 <= p.z <= z + 0.05]
		if ys:
			rows.append((round(z, 2), round(yf - max(ys), 3), round(min(ys) - yr, 3)))
	print("MEASURED hull + tracks y %.3f..%.3f (length %.3f, centre %+.3f)" % (yr, yf, yf - yr, (yf + yr) / 2))
	print("MEASURED hull-end insets (z, front inset, rear inset; ADR 0030): %s" % json.dumps(rows))


# ----------------------------------------------------------------------------------------------- main

def build_variants(*a, **kw):
	"""The variants build: build_luchs.build_variants (Turret_ / Gun_ / Kit_ parts) plus the conversions of the variants
	spec (ADR 0038: `hulls`, `turrets` with a `pivot`, `mount_guns`; Jagdpanther), built by build_pz4g.build_conversions
	in hull coordinates and handed to the same finalize step: p2.finalize_nodes is wrapped for this call only, the
	conversion nodes get roles (Hull_ -> Hull shades and camo, mount -> the hull camo without shades or with `camo_node` "Gun" the gun's, posed guns -> Gun),
	their transforms, extras and Muzzle_ empties are set here, and they are left out of build_luchs' own loop."""
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	vs = bt.load_json(argv[argv.index("--variants") + 1])
	conv = {"hulls": vs.get("hulls", {}), "turrets": {k: t for k, t in vs.get("turrets", {}).items() if isinstance(t, dict) and "pivot" in t},
			"mount_guns": vs.get("mount_guns", {})}
	if not any(conv.values()):
		return _luchs_build_variants(*a, **kw)
	spec = a[1]
	cnodes, cmeta, problems = {}, {}, a[8]
	pz.build_conversions(conv, spec, cnodes, cmeta, pz.Decals(), problems)
	role = {}
	for nm in cnodes:  # a mount block's `camo_node` "Gun": paint and shade it as the gun (a mantlet ring, no hull camo)
		role[nm] = "Hull" if nm.startswith("Hull_") else ("Gun" if nm.startswith("Gun_") or cmeta[nm].get("camo_node") == "Gun" else "Mount")
	orig = p2.finalize_nodes

	def finalize(nodes, spec_, pal, mats, role_=None):
		allnodes = dict(nodes)
		allnodes.update(cnodes)
		allrole = dict(role_ or {})
		allrole.update(role)
		obs = orig(allnodes, spec_, pal, mats, allrole)
		for nm in cnodes:
			ob = obs.pop(nm)
			for ao in vs.get("vertex_shade", []):
				if ao["node"] == nm:
					pz.vertex_shade(ob, ao)
			ob.location = cmeta[nm]["loc"]
			for k_, v_ in cmeta[nm]["extras"].items():
				ob[k_] = v_
			if "muzzle" in cmeta[nm]:
				mz = bpy.data.objects.new("Muzzle_" + cmeta[nm]["extras"]["variant"], None)
				bpy.context.scene.collection.objects.link(mz)
				mz.parent = ob
				mz.location = cmeta[nm]["muzzle"]
			conv_obs[nm] = ob
		return obs
	conv_obs = {}
	p2.finalize_nodes = finalize
	try:
		res = _luchs_build_variants(*a, **kw)
	finally:
		p2.finalize_nodes = orig
	print("TRIS %s_conversions %s" % (spec["id"], json.dumps({nm: pz.tri_count(ob) for nm, ob in sorted(conv_obs.items())})))
	for nm, ob in sorted(conv_obs.items()):
		vv = [ob.matrix_world @ v.co for v in ob.data.vertices]
		print("EXTENT %s: x %.3f..%.3f, y %.3f..%.3f, z %.3f..%.3f" % (nm, min(v.x for v in vv), max(v.x for v in vv), min(v.y for v in vv),
			max(v.y for v in vv), min(v.z for v in vv), max(v.z for v in vv)))
	out = argv[argv.index("--out") + 1] if "--out" in argv else None
	if out:  # build_luchs exported the glb with the conversion objects already placed; fix a second Muzzle_<gun> name
		pz.glb_strip_dup_suffix(out)
	return res


_luchs_build_variants = bl.build_variants


def main():
	bl.build_wheels_luchs = build_wheels_panther  # this process only: the Panther running gear in build_luchs' flow
	bl.build_variants = build_variants
	bl.main()
	if "--variants" not in sys.argv:
		spec = bt.load_json(sys.argv[sys.argv.index("--spec") + 1])
		hull_insets(spec["blueprint"].get("hull_roof_z", 1.93))


if __name__ == "__main__":
	main()
