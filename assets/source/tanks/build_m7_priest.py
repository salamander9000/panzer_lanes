"""panzer_lanes M7 Priest (105 mm Howitzer Motor Carriage M7) builder: explicit-coordinate spec -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_m7_priest.py -- \
        --spec assets/source/tanks/specs/m7_priest.json --out assets/models/tanks/m7_priest.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_m7_priest.py -- --spec assets/source/tanks/specs/m7_priest.json \
        --variants assets/source/tanks/specs/m7_priest_variants.json --out assets/models/tanks/m7_priest_variants.glb

Thin module over build_m4_75.py (imported unchanged: part types via build_pz4g.py, VVSS bogies, track end connectors,
stars, worn-edge keys, `inner_paint`, the swappable gun, finalize, variants glb, deterministic export). The M7 is a
**casemate** (ADR 0037): the open fighting compartment, the pulpit and the .50 are `Hull`; `Turret` is the howitzer's
M4 mount with its origin on the real traverse pivot (right of the centre line: spec `ring_x`); `Gun` carries the tube,
the recoil cylinders and the cradle. This module adds only:

- casemate data values: the geometry follows the drawing (spec `blueprint`, as build_stuart.py's `data_fallback`);
  the data file, when it exists, is compared in CHECK lines (muzzle measured from the HULL CENTRE: the sim puts a
  casemate's muzzle barrel_length_m straight ahead of the hull centre);
- `build_nodes` without the M4's cast-hull / turret-shell checks (the casemate roof CHECK reads the part marked
  `roof`), the running gear of build_m4_75 plus a welded **spoked idler** (`idler.spoked`: two spoked rims on the hub,
  the M7's 1942-43 idler) instead of the M4's disc idler, and `inner_cap: null` on road wheels / return rollers (no
  hidden cap on the hull side);
- `MEASURED` / `HULLBOX` / `MOUNTBOX` lines after a base build: the data shape (ADR 0030 insets from the side
  silhouette of Hull + running gear, the hull box, the gun-mount box) for the data proposal.

Axes and node contract as build_tank.py: Blender +Y forward, +X right, +Z up, origin on the ground under the hull
centre; Hull > Turret (gun mount, origin on the traverse pivot) > Gun (origin on the trunnion) > Muzzle.
References, measurements and method: design/models/m7_priest/README.md.
"""
import argparse
import json
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402
import build_m4_75 as m4  # noqa: E402  (its import patches bt.Node.convex / bevel for this process, as for the M4)


# ----------------------------------------------------------------------------------------------- data (casemate)

def load_data(spec):
	"""The tank's data file for the CHECK lines, or None while it does not exist (the spec's `data_fallback` = the
	data proposal is then compared instead)."""
	if os.path.exists(bt.repo_path(spec["data"])):
		return bt.load_json(spec["data"])
	print("WARN data file %s missing: CHECK lines compare the spec's data_fallback (= data proposal)" % spec["data"])
	return None


def casemate_values(spec):
	"""Geometry values from the drawing (spec blueprint): pivot (ring_y / ring_z), gun axis, muzzle (hull centre ->
	muzzle, the casemate convention), casemate roof."""
	bp = spec["blueprint"]
	return {"ring_y": bp["ring_y"], "ring_z": bp["ring_z"], "gun_axis_z": bp["gun_axis_z"], "muzzle_y": bp["muzzle_y"],
			"hull_roof_z": bp["hull_roof_z"], "turret_height": 0.0}


def casemate_checks(spec, data, problems):
	"""Measured (blueprint) vs the data (file, else the spec's data_fallback): gun axis height, hull centre -> muzzle
	(configuration shape.muzzle > gun file > tank shape.muzzle, the sim's precedence), hull box."""
	src = data if data is not None else spec["data_fallback"]
	bp = spec["blueprint"]
	sh = src["shape"]
	mz = dict(sh.get("muzzle", {}))
	gid = spec.get("gun_id")
	gp = os.path.join("data", "guns", "%s.json" % gid)
	if gid and os.path.exists(bt.repo_path(gp)) and "barrel_length_m" in bt.load_json(gp):
		mz["barrel_length_m"] = bt.load_json(gp)["barrel_length_m"]
	for c in src.get("configurations", []):
		if c.get("stock"):
			mz.update(c.get("shape", {}).get("muzzle", {}))
	pz.check("gun_axis_z", bp["gun_axis_z"], mz["height_m"], problems)
	pz.check("hull_centre_to_muzzle", bp["muzzle_y"], mz["barrel_length_m"], problems)
	for k, dk in (("hull_length", "length_m"), ("hull_width", "width_m"), ("hull_roof_z", "height_m")):
		pz.check(k, bp[k], sh["hull"][dk], problems)
	print("CHECK gun_lateral_offset drawing/model %+.3f (sim: muzzle on the hull centre line; casemate pivot x)" % spec["ring_x"])


# ----------------------------------------------------------------------------------------------- running gear

def spoked_idler(wn, rg, side):
	"""Welded spoked idler (M7 1942-43, the drawing's six-spoke idler): two rims (`rims` [[dx, w(, spokes)], ...] from the
	wheel centre line x) round a hub lathe, spokes as boxes from the hub to the rim."""
	wc = rg["wheel_x"]
	idl = rg["idler"]
	sp = idl["spoked"]
	n = sp["segs"]
	outer = [(idl["y"] + idl["r"] * math.cos(2 * math.pi * (i + 0.5) / n), idl["z"] + idl["r"] * math.sin(2 * math.pi * (i + 0.5) / n)) for i in range(n)]
	inner = [(idl["y"] + sp["rim_in"] * math.cos(2 * math.pi * (i + 0.5) / n), idl["z"] + sp["rim_in"] * math.sin(2 * math.pi * (i + 0.5) / n)) for i in range(n)]
	for rim in sp["rims"]:  # [dx, width(, spokes: false = a plain rim, e.g. the inner one hidden behind the outer)]
		dx, w = rim[0], rim[1]
		pz.annulus_x(wn, outer, inner, side * (wc + dx), w, sp.get("rim_paint", "base"), inner_wall=sp.get("inner_wall", False))
		for k in range(sp["spokes"] if (len(rim) < 3 or rim[2]) else 0):
			a = 2 * math.pi * (k + sp.get("phase", 0.0)) / sp["spokes"]
			r0, r1 = sp["hub_r"], sp["rim_in"] + 0.01
			rm = (r0 + r1) / 2
			c = (side * (wc + dx), idl["y"] + rm * math.cos(a), idl["z"] + rm * math.sin(a))
			pz.obox(wn, c, (sp["spoke_w"], r1 - r0, sp["spoke_t"]), (math.degrees(a), 0, 0), "base")  # radial (round 3: was -90, tangential bars that read as a hexagon ring)
	pz.lathe_x(wn, [tuple(p) for p in sp["hub_profile"]], side * (wc + sp["hub_out"]), side, idl["y"], idl["z"], sp.get("hub_segs", 12),
			   sp.get("hub_paints", "base"), "steel_dark", "base")


def build_wheels(nodes, rg, side):
	"""build_m4_75's VVSS (bogies, wheels, rollers, sprocket, final drive, idler bracket) with two spec keys of this
	module: `idler.spoked` replaces the M4 disc idler by the welded spoked idler (the M4 step still draws the bracket;
	its idler lathe is skipped by handing it an empty profile), and `road_wheels.inner_cap` / `return_rollers.inner_cap`
	null drops the hidden cap on the hull side of those lathes (the M4 step always writes "base")."""
	rg2 = dict(rg)
	if rg["idler"].get("spoked"):
		rg2["idler"] = dict(rg["idler"], profile=[], paints="base")
	no_cap = [[tuple(p) for p in rg[k]["profile"]] for k in ("road_wheels", "return_rollers")
			  if "inner_cap" in rg[k] and rg[k]["inner_cap"] is None]
	_lathe = pz.lathe_x

	def lathe_patched(node, profile, *a, **k):  # this call only
		if not profile:
			return []  # the M4 step's idler lathe with the empty profile
		if profile in no_cap and len(a) >= 8:
			a = list(a)
			a[7] = None  # cap1: the inner (hull-side) face
		return _lathe(node, profile, *a, **k)
	pz.lathe_x = lathe_patched
	try:
		wn = m4.build_wheels_vvss(nodes, rg2, side)
	finally:
		pz.lathe_x = _lathe
	if rg["idler"].get("spoked"):
		spoked_idler(wn, rg, side)
	return wn


# ----------------------------------------------------------------------------------------------- base build steps

def build_nodes(spec, dv, ring, trun, muzzle_y, problems):
	"""Every node of the base model (bmesh, not finalized) in build order; returns (nodes, link pitch). Replaces
	build_m4_75.build_nodes for this process (its variants build calls it by name)."""
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		m4.build_part(hull, p)
	roof = [p for p in spec["hull"] if p.get("roof")]
	if roof:
		zs = [v[2] for v in roof[0]["points"]] if "points" in roof[0] else [z for _, z in roof[0]["profile_yz"]]
		pz.check("casemate_roof_z", max(zs), dv["hull_roof_z"], problems)
	tur = bt.Node("Turret", origin=ring)
	nodes["Turret"] = tur
	for p in spec["turret"]:
		m4.build_part(tur, p)
	nodes["Gun"] = m4.build_gun(m4.load_gun(spec), trun, muzzle_y, problems)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = pz.build_track(nodes, rg, side)
		m4.track_connectors(nodes, rg, side)
		build_wheels(nodes, rg, side)
	m4.markings(nodes, spec["paint"].get("markings", {}))
	return nodes, pitch


m4.build_nodes = build_nodes  # build_m4_75.build_variants builds the base parts through this name


# ----------------------------------------------------------------------------------------------- measurements

def _verts(obs, names, step=0.0):
	"""World vertices of the named meshes; with `step`, points every `step` m along every edge as well (a dense
	silhouette for the inset profile: plates have few vertices)."""
	out = []
	for nm in names:
		ob = obs.get(nm)
		if ob is None:
			continue
		vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
		out += vs
		if step:
			for e in ob.data.edges:
				a, b = vs[e.vertices[0]], vs[e.vertices[1]]
				n = int((b - a).length / step)
				out += [a.lerp(b, (k + 1) / (n + 1)) for k in range(n)]
	return out


def measure(obs, spec):
	"""Data-shape numbers off the built meshes (MODEL_GUIDE section 3): hull box, ADR 0030 insets, gun-mount box."""
	bpy.context.view_layer.update()
	body = _verts(obs, ("Hull", "TrackL", "TrackR", "WheelsL", "WheelsR"), 0.02)
	lo = [min(v[i] for v in body) for i in range(3)]
	hi = [max(v[i] for v in body) for i in range(3)]
	print("HULLBOX length %.3f (y %+.3f .. %+.3f) width %.3f (x %+.3f .. %+.3f) top %.3f (pulpit / MG incl.)" % (
		hi[1] - lo[1], lo[1], hi[1], hi[0] - lo[0], lo[0], hi[0], hi[2]))
	roof = spec["blueprint"]["hull_roof_z"]
	low = [v for v in body if v.z <= roof + 1e-6]
	print("HULLBOX below the casemate roof %.2f: y %+.3f .. %+.3f, x %+.3f .. %+.3f" % (
		roof, min(v.y for v in low), max(v.y for v in low), min(v.x for v in low), max(v.x for v in low)))
	half = spec["blueprint"]["hull_length"] / 2
	for end, sgn in (("front", 1), ("rear", -1)):
		bands = {}
		for v in low:
			k = round(v.z / 0.05)
			bands[k] = max(bands.get(k, -9.0), sgn * v.y)
		prof = sorted((k * 0.05, half - y) for k, y in bands.items())  # (z, inset from the box end)
		best = None
		for zf, ins_f in prof:
			if ins_f > 0.03 or zf > roof:
				continue
			t = min([ins / ((z - zf) / (roof - zf)) for z, ins in prof if zf < z <= roof + 1e-6] or [0.0])
			if best is None or t > best[1]:
				best = (zf, t)
		print("MEASURED hull-end insets %s (box +-%.2f): from %.2f top %.2f; profile %s" % (
			end, half, best[0], best[1], json.dumps([(round(z, 2), round(i, 3)) for z, i in prof if z >= 0.3])))
	mount = _verts(obs, ("Turret", "Gun"))
	pv = obs["Turret"].matrix_world.translation
	lo = [min(v[i] for v in mount) for i in range(3)]
	hi = [max(v[i] for v in mount) for i in range(3)]
	print("MOUNTBOX x %+.3f .. %+.3f  y %+.3f .. %+.3f  z %.3f .. %.3f (Turret + Gun at rest; pivot %+.3f %+.3f %.3f)" % (
		lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], pv.x, pv.y, pv.z))


# ----------------------------------------------------------------------------------------------- main

def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--spec", required=True)
	ap.add_argument("--out", default=None)
	ap.add_argument("--blend", default=None)
	ap.add_argument("--strict", action="store_true")
	ap.add_argument("--variants", default=None, help="variants spec: build <id>_variants.glb (ADR 0025) instead of the base")
	args = ap.parse_args(argv)
	spec = bt.load_json(args.spec)
	data = load_data(spec)
	pal = bt.Palette(bt.resolve(bt.load_json(spec["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(bt.TEX_DIR, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(bt.TEX_DIR, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False),
			"tank_track": bt.make_material("tank_track", trk_img, True)}

	dv = casemate_values(spec)
	ring = Vector((spec["ring_x"], dv["ring_y"], dv["ring_z"]))
	trun = Vector((spec["ring_x"], spec["trunnion_y"], dv["gun_axis_z"]))
	muzzle_y = dv["muzzle_y"]
	problems = []
	casemate_checks(spec, data, problems)
	m4.EDGE_BREAK[0] = spec["paint"].get("edge_break", 0.0)
	m4.BEVEL_NORMALS[0] = bool(spec.get("bevel_normals"))
	if args.variants:
		return m4.build_variants(args, spec, pal, mats, dv, ring, trun, muzzle_y, problems)
	nodes, pitch = build_nodes(spec, dv, ring, trun, muzzle_y, problems)
	m4.report_problems(problems, args.strict)

	obs = m4.finalize_nodes(nodes, spec, pal, mats)
	for nm, ob in obs.items():
		if nm == "Hull":
			continue
		if nm == "Gun":
			ob.parent = obs["Turret"]
			ob.location = trun - ring
		elif nm == "Turret":
			ob.parent = obs["Hull"]
			ob.location = ring
		else:
			ob.parent = obs["Hull"]
			ob.location = nodes[nm].origin
	muzzle = bpy.data.objects.new("Muzzle", None)
	bpy.context.scene.collection.objects.link(muzzle)
	muzzle.parent = obs["Gun"]
	muzzle.location = (0.0, muzzle_y - trun.y, 0.0)
	h = obs["Hull"]
	h["tank_id"] = spec["id"]
	h["track_link_pitch_m"] = round(pitch, 5)
	h["track_uv_note"] = "TrackL/TrackR: U across the track, V = belt length / link pitch (one link per texture tile); in Godot V grows in the direction the belt moves when driving forward"
	h["casemate"] = True

	tris = m4.tri_counts(obs)
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	measure(obs, spec)
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		m4.export_glb(args.out)


if __name__ == "__main__":
	main()
