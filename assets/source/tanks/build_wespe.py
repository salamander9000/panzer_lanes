"""panzer_lanes Wespe (Sd.Kfz. 124, 10.5 cm leFH 18/2 (Sf.) auf Fahrgestell Panzerkampfwagen II) builder:
explicit-coordinate spec (vertices placed on the aligned views of the drawing and the museum photos) -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_wespe.py -- \
        --spec assets/source/tanks/specs/wespe.json --out assets/models/tanks/wespe.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_wespe.py -- \
        --spec assets/source/tanks/specs/wespe.json --variants assets/source/tanks/specs/wespe_variants.json \
        --out assets/models/tanks/wespe_variants.glb

Same method as build_pz2.py (references, measurements and method: design/models/wespe/README.md). Imports
build_pz2.py (Pz II running gear: five swing-arm road wheels with quarter-elliptic leaf springs, dished sprocket and
idler, return rollers; finalize / vertex shade helpers) and build_pz4g.py (part types, track loop, gun lathe, markings,
determinism fixes, export), both unchanged. What this module adds:

- Casemate convention (ADR 0037): the open fighting compartment, its walls and the whole chassis are `Hull`; `Turret`
  is the howitzer's mount (top carriage, cheeks and the two curved shields that traverse with the gun), origin on the
  traverse pivot (spec `pivot`); `Gun` (origin on the trunnion, spec `trunnion`) carries the barrel, cradle, recoil
  cylinders and breech. CHECK lines as build_stug3.py: no ring; the muzzle is measured forward from the hull centre.
- Open-top interior: part key `inner_paint` (faces of the part whose plan normal looks toward `inner_center` [x, y],
  default [0, -1.2], take that paint; mirrored copies use the mirrored centre) and `interior: true` (every face of the
  part); both mark the faces as interior, and `interior_shade` (spec, value multiplier) darkens their vertex colour so
  the open compartment reads as a well from the game camera.
- Data: there is no data/tanks file for the Wespe yet (ADR 0051: dedicated SPGs later). The variants spec's
  `data_proposal.tank` stands in for it (as build_pz2.py), the drawing wins (spec `blueprint`), data values are only
  compared (CHECK lines).
- Variants (`--variants`): `Gun_<gun id>` (base gun, extras slot / variant / attach / turret / base) with
  `Muzzle_<gun id>`; one gun and no kits, the file exists because check_variants.gd and the bake read the pair.

Deterministic (B047 fixes via build_pz4g.deterministic and canonical_order): two builds are byte-identical.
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
import build_pz2 as p2  # noqa: E402


# ----------------------------------------------------------------------------------------------- parts

def new_node(name, **kw):
	nd = bt.Node(name, **kw)
	nd.bm.faces.layers.int.new("interior")  # created before any face (a later layer would invalidate face refs)
	return nd


def build_part(node, p):
	"""pz.build_part plus the interior keys (`interior`, `inner_paint` / `inner_center`)."""
	bm = node.bm
	before = set(bm.faces)
	pz.build_part(node, p)
	new = [f for f in bm.faces if f not in before]
	lay = bm.faces.layers.int["interior"]
	if p.get("interior"):
		for f in new:
			if bt.PAINTS[f.material_index] == "base":
				f.material_index = bt.pid("base_plain")
			f[lay] = 1
	elif p.get("inner_paint"):
		bm.normal_update()
		cx, cy = p.get("inner_center", (0.0, -1.2))
		for f in new:
			c = f.calc_center_median()
			n = f.normal
			sx = 1.0 if c.x >= 0 else -1.0
			to = Vector((sx * abs(cx) - c.x if cx else -c.x, cy - c.y))
			if abs(n.z) < 0.8 and Vector((n.x, n.y)).dot(to) > 0.0:
				f.material_index = bt.pid(p["inner_paint"])
				f[lay] = 1


def interior_shade(ob, k):
	"""Darken the faces flagged interior (vertex colour RGB x k), then drop the helper attribute."""
	me = ob.data
	at = me.attributes.get("interior")
	if at is None:
		return
	if k != 1.0:
		col = me.color_attributes["Col"]
		for poly in me.polygons:
			if at.data[poly.index].value:
				for li in poly.loop_indices:
					c = col.data[li].color
					col.data[li].color = (c[0] * k, c[1] * k, c[2] * k, c[3])
	me.attributes.remove(at)


# ----------------------------------------------------------------------------------------------- data checks

def barrel_from_data(data, gid):
	"""Hull centre -> muzzle the sim would use (casemate): stock configuration shape.muzzle > gun file > tank shape."""
	for c in data.get("configurations", []):
		if c.get("stock") and isinstance(c.get("shape", {}).get("muzzle", {}).get("barrel_length_m"), (int, float)):
			return c["shape"]["muzzle"]["barrel_length_m"], "configuration %s" % c["id"]
	p = os.path.join("data", "guns", gid + ".json")
	if os.path.exists(bt.repo_path(p)):
		g = bt.load_json(p)
		if "barrel_length_m" in g:
			return g["barrel_length_m"], p
	return data["shape"]["muzzle"]["barrel_length_m"], "tank shape.muzzle"


def casemate_checks(spec, data, problems):
	bp = spec["blueprint"]
	sh = data["shape"]
	pz.check("gun_axis_z", bp["gun_axis_z"], sh["muzzle"]["height_m"], problems)
	bl, src = barrel_from_data(data, spec["gun_id"])
	pz.check("hull_centre_to_muzzle", bp["muzzle_y"], bl, problems)
	print("CHECK barrel source: %s" % src)
	for k, dk in (("hull_length", "length_m"), ("hull_width", "width_m"), ("hull_roof_z", "height_m")):
		if k in bp:
			pz.check(k, bp[k], sh["hull"][dk], problems)
	print("CHECK pivot (traverse) x %+.3f y %+.3f z %.3f; trunnion y %+.3f (casemate: no ring; muzzle from the hull centre)" % (
		*spec["pivot"], spec["trunnion"][1]))


# ----------------------------------------------------------------------------------------------- nodes

def build_nodes(spec, pivot, trun, muzzle_y, problems):
	nodes = {}
	hull = new_node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		build_part(hull, p)
	tur = new_node("Turret", origin=pivot, camo_shift=spec.get("turret_camo_shift", 0.0))
	nodes["Turret"] = tur
	for p in spec["turret"]:
		build_part(tur, p)
	nodes["Gun"] = build_gun("Gun", spec["gun"], trun, muzzle_y, problems)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = pz.build_track(nodes, rg, side)
		p2.build_wheels_pz2(nodes, rg, side)
	pz.markings(nodes, spec["paint"].get("markings", {}))
	return nodes, pitch


def gun_tip(g):
	"""Muzzle: the gun block's `tip_y` (a brake built from parts ahead of the lathe), else the most forward profile station."""
	return g.get("tip_y", max(y for y, r in g["profile"]))


def build_gun(name, g, trun, muzzle_y, problems):
	"""pz.build_gun with the interior layer on the node (same geometry)."""
	gun = new_node(name, origin=trun)
	m = bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0))
	gun.lathe([(r, y) for y, r in g["profile"]], m, g["segs"], g.get("paints", "base"), "grille", "grille")
	for p in g.get("parts", []):
		build_part(gun, p)
	tip = gun_tip(g)
	if abs(tip - muzzle_y) > pz.TOL:
		pz.check("gun_tip_y", tip, muzzle_y, problems)
	return gun


def finalize(nodes, spec, pal, mats, role=None):
	obs = p2.finalize_nodes(nodes, spec, pal, mats, role)
	for ob in obs.values():
		interior_shade(ob, spec.get("interior_shade", 1.0))
	return obs


def measure(obs, pivot):
	"""Hull box, compartment and mount numbers for the data proposal (rest pose, Blender axes)."""
	dg = bpy.context.evaluated_depsgraph_get()

	def pts(nm):
		ob = obs[nm]
		return [ob.matrix_world @ v.co for v in ob.evaluated_get(dg).data.vertices]
	h = pts("Hull")
	print("HULLBOX Hull node: x %+.3f..%+.3f y %+.3f..%+.3f z %.3f..%.3f" % (min(v.x for v in h), max(v.x for v in h),
		min(v.y for v in h), max(v.y for v in h), min(v.z for v in h), max(v.z for v in h)))
	t = pts("Turret")
	print("MOUNTBOX Turret (gun mount) rel. pivot: x %+.3f..%+.3f y %+.3f..%+.3f z %+.3f..%+.3f; max radius in plan %.3f" % (
		min(v.x for v in t) - pivot.x, max(v.x for v in t) - pivot.x, min(v.y for v in t) - pivot.y, max(v.y for v in t) - pivot.y,
		min(v.z for v in t) - pivot.z, max(v.z for v in t) - pivot.z,
		max(math.hypot(v.x - pivot.x, v.y - pivot.y) for v in t)))


# ----------------------------------------------------------------------------------------------- variants

def build_variants(args, spec, pal, mats, pivot, trun, muzzle_y, problems):
	"""<id>_variants.glb: `Gun_<gun id>` (+ `Muzzle_<gun id>`) per gun of the variants spec (`"base"` = the spec's
	gun), origin on the trunnion, pose in the Turret (mount) frame."""
	vs = bt.load_json(args.variants)
	nodes, meta = {}, {}
	for gid, g in vs["guns"].items():
		if gid.startswith("_"):
			continue
		block = spec["gun"] if g == "base" else g
		nm = "Gun_" + gid
		tip = gun_tip(block)
		nodes[nm] = build_gun(nm, block, trun, tip, problems)
		ex = {"slot": "gun", "variant": gid, "attach": "Turret", "turret": "base"}
		if g == "base":
			ex["base"] = True
		meta[nm] = {"extras": ex, "loc": trun - pivot, "muzzle": (0.0, tip - trun.y, 0.0)}
		print("GUN %s hull centre -> muzzle %.3f (tip y), trunnion (%.3f, %.3f, %.3f)" % (gid, tip, trun.x, trun.y, trun.z))
	p2.report(problems, args.strict)
	obs = finalize(nodes, spec, pal, mats, {nm: "Gun" for nm in nodes})
	for nm, ob in obs.items():
		ob.location = meta[nm]["loc"]
		for k_, v_ in meta[nm]["extras"].items():
			ob[k_] = v_
		mz = bpy.data.objects.new("Muzzle_" + meta[nm]["extras"]["variant"], None)
		bpy.context.scene.collection.objects.link(mz)
		mz.parent = ob
		mz.location = meta[nm]["muzzle"]
	print("TRIS %s_variants %s" % (spec["id"], json.dumps(p2.tri_counts(obs), sort_keys=True)))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		pz.export_glb(args.out)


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
	pz.deterministic()
	spec = bt.load_json(args.spec)
	data, raw = p2.load_data(spec)
	pal = bt.Palette(bt.resolve(bt.load_json(spec["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(bt.TEX_DIR, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(bt.TEX_DIR, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False),
			"tank_track": bt.make_material("tank_track", trk_img, True)}
	pivot = Vector(spec["pivot"])
	trun = Vector(spec["trunnion"])
	muzzle_y = spec["blueprint"]["muzzle_y"]  # the drawing wins; the data value is only compared
	problems = []
	casemate_checks(spec, data, problems)
	if args.variants:
		return build_variants(args, spec, pal, mats, pivot, trun, muzzle_y, problems)

	nodes, pitch = build_nodes(spec, pivot, trun, muzzle_y, problems)
	p2.report(problems, args.strict)
	obs = finalize(nodes, spec, pal, mats)
	for nm, ob in obs.items():
		if nm == "Hull":
			continue
		if nm == "Gun":
			ob.parent = obs["Turret"]
			ob.location = trun - pivot
		elif nm == "Turret":
			ob.parent = obs["Hull"]
			ob.location = pivot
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
	sample, per = pz.track_loop(spec["running_gear"])
	lp = spec["running_gear"]["track"]["link_pitch"]
	print("TRACK loop %.3f m = %.1f links of %.3f m (built pitch %.4f)" % (per, per / lp, lp, pitch))
	tris = p2.tri_counts(obs)
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	bpy.context.view_layer.update()
	p2.extents(obs)
	measure(obs, pivot)
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		pz.export_glb(args.out)


if __name__ == "__main__":
	main()
