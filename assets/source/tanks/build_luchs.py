"""panzer_lanes Luchs (Pz.Kpfw. II Ausf. L, Sd.Kfz. 123) builder: explicit-coordinate spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_luchs.py -- \
        --spec assets/source/tanks/specs/luchs.json --out assets/models/tanks/luchs.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_luchs.py -- \
        --spec assets/source/tanks/specs/luchs.json --variants assets/source/tanks/specs/luchs_variants.json \
        --out assets/models/tanks/luchs_variants.glb

Same method as build_pz2.py (David's blueprint-plane method, design/models/luchs/README.md): every hull / turret part is
a list of coordinates read off the aligned views of the drawing and the photos. Part types, track loop, data checks and
the determinism fixes come from build_pz4g.py; the data proposal, turret / finalize / report helpers from build_pz2.py
(both imported, unchanged). This module adds what the VK 13.03 needs:

- Running gear (`build_wheels_luchs`): five large road wheels per side interleaved in two rows (`road_wheels.rows`
  in / out, `x` per row; the inner row's long hub caps reach out between the outer wheels), torsion-bar trailing arms,
  a front sprocket with one toothed ring on spokes, a spoked rear idler, no return rollers (the track loop runs straight
  from the sprocket to the idler with `sag`; `return_rollers.yz` is empty).
- Part key `edge_wear: false`: no worn-edge highlight on that part's bevels (thin plates and fittings).
- Variants (ADR 0025): `Turret_<variant>` (`"base"`; or `parts`: a full part list for a designed turret, or `drop` /
  `add` over the base list; `numbers`: its turret numbers), `Gun_<gun id>` + `Muzzle_<gun id>` (a gun block may set its
  own `trunnion_y`, `gun_dx`, `axis_z`; posed in the turret named by `gun_turret`), `Kit_<name>` (`attach` Hull / Turret,
  `for` the hull / turret variant, `variant` the data model part; parts in hull coordinates, a Turret kit's node origin
  is the ring). Gun barrel = the sim's precedence on the effective data (configuration `shape.muzzle.barrel_length_m` >
  data/guns/<id>.json > tank `shape.muzzle`); the gun axis of a non-base gun is checked against its configuration's
  `shape.muzzle.height_m`.
- Hit-box numbers: `TURRETBOX` (turret frame: length, width, height above the ring, box centre relative to the pivot)
  per turret node and `EXTENT` / `HULLBOX` lines for the data proposal (B108).

Deterministic for both builds (B047). Axes and node contract as build_tank.py: Blender +Y forward, +X right, +Z up,
origin on the ground under the hull centre; Hull (root) > Turret (origin on the ring) > Gun (origin on the trunnion) >
Muzzle (empty); TrackL/TrackR, WheelsL/WheelsR under Hull.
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
import build_pz4g as pz  # noqa: E402  (part types, track loop, data checks, determinism fixes)
import build_pz2 as p2  # noqa: E402  (data proposal, turret / finalize / report helpers)


# ----------------------------------------------------------------------------------------------- parts

def build_part(node, p):
	"""pz.build_part plus `edge_wear: false` (the part's bevel faces lose their worn-edge tag)."""
	before = set(node.bm.faces)
	pz.build_part(node, p)
	if p.get("edge_wear", True) is False:
		lay = node.edge_layer()
		for f in node.bm.faces:
			if f not in before:
				f[lay] = 0


# ----------------------------------------------------------------------------------------------- running gear

def _spoked_ring(wn, w, side, wc):
	"""Ring in the YZ plane (toothed when `teeth`) on straight spokes, hub lathe, hub bolts, axle to the hull side."""
	segs = w["segs"]
	outer, inner = [], []
	nt = w.get("teeth")
	n = nt * 2 if nt else segs
	for i in range(n):
		ang = 2 * math.pi * i / n
		r = (w["r"] if i % 2 == 1 else w["root_r"]) if nt else w["r"]
		outer.append((w["y"] + r * math.cos(ang), w["z"] + r * math.sin(ang)))
		inner.append((w["y"] + w["inner_r"] * math.cos(ang), w["z"] + w["inner_r"] * math.sin(ang)))
	x = side * (wc + w["ring_dx"])
	pz.annulus_x(wn, outer, inner, x, w["ring_w"], "base", inner_wall=True)
	for i in range(w["spokes"]):
		ang = 2 * math.pi * (i + 0.5) / w["spokes"]
		p0 = (x, w["y"] + w["hub_r"] * math.cos(ang), w["z"] + w["hub_r"] * math.sin(ang))
		p1 = (x, w["y"] + (w["inner_r"] + 0.01) * math.cos(ang), w["z"] + (w["inner_r"] + 0.01) * math.sin(ang))
		pz.cyl(wn, p0, p1, w["spoke_r"], 4, "base", caps=False)
	pz.lathe_x(wn, [tuple(p) for p in w["hub_profile"]], side * (wc + w["hub_out"]), side, w["y"], w["z"], 10,
			   "base", "steel_dark", "base")
	b = w.get("bolts")
	if b:
		xf = side * (wc + w["hub_out"] - b["a"])
		pts = [(xf, w["y"] + b["rc"] * math.cos(2 * math.pi * k / b["n"]), w["z"] + b["rc"] * math.sin(2 * math.pi * k / b["n"])) for k in range(b["n"])]
		pz.build_one(wn, {"type": "studs", "points": pts, "normal": [side, 0, 0], "size": b["size"], "height": b["height"], "paint": "steel_dark"})
	pz.cyl(wn, (side * (wc - 0.05), w["y"], w["z"]), (side * 0.74, w["y"], w["z"]), w.get("axle_r", 0.06), 8, "base")


def build_wheels_luchs(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw = rg["road_wheels"]
	sus = rg["suspension"]
	ih = rw["inner_hub"]
	b = rw.get("bolts")
	for y, row in zip(rw["y"], rw["rows"]):
		xc = rw["x"][row]
		xo = side * (xc + rw["width"] / 2)
		pz.lathe_x(wn, [tuple(p) for p in rw["profile"]], xo, side, y, rw["z"], rw["segs"], rw["paints"], "steel_dark", "base")
		if row == "in":  # long hub cap reaching out between the outer-row wheels
			x0 = side * (xc + rw["width"] / 2 + 0.03)
			x1 = side * ih["x_out"]
			pz.lathe_x(wn, [(ih["r"] * 0.7, 0.0), (ih["r"], 0.02), (ih["r"], abs(x1 - x0))], x1, side, y, rw["z"], ih["segs"], ih["paint"], ih["paint"], None)
			xf = x1
		else:
			xf = side * (xc + rw["width"] / 2 - rw["profile"][2][1])
		if b:
			pts = [(xf, y + b["rc"] * math.cos(2 * math.pi * (k + 0.5) / b["n"]), rw["z"] + b["rc"] * math.sin(2 * math.pi * (k + 0.5) / b["n"]))
				   for k in range(b["n"])] if row == "out" else []
			if pts:
				pz.build_one(wn, {"type": "studs", "points": pts, "normal": [side, 0, 0], "size": b["size"], "height": b["height"], "paint": "steel_dark"})
		a = Vector((side * sus["arm_x"], y, rw["z"]))
		p = Vector((side * sus["arm_x"], y + sus["pivot"][0], rw["z"] + sus["pivot"][1]))
		pz.cyl(wn, a, p, sus["arm_r"], 6, "steel_dark")
		pz.cyl(wn, (side * sus["arm_x"], y, rw["z"]), (side * (xc - rw["width"] / 2 + 0.02), y, rw["z"]), 0.05, 8, "steel_dark")
	_spoked_ring(wn, rg["sprocket"], side, rg["wheel_x"])
	_spoked_ring(wn, rg["idler"], side, rg["wheel_x"])
	return wn


# ----------------------------------------------------------------------------------------------- base nodes

def build_turret(name, parts, ring, problems=None, dv=None):
	tur = bt.Node(name, origin=ring, camo_shift=0.0)
	for p in parts:
		build_part(tur, p)
	if problems is not None:
		shell = next(p for p in parts if p["name"] == "shell")
		pz.check("turret_height", max(v[2] for v in shell["points"]) - ring.z, dv["turret_height"], problems)
	return tur


def build_gun(name, g, trun, muzzle_y, problems):
	gun = bt.Node(name, origin=trun)
	m = bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0))
	gun.lathe([(r, y) for y, r in g["profile"]], m, g["segs"], g.get("paints", "base"), "grille", "grille")
	for p in g.get("parts", []):
		build_part(gun, p)
	if abs(g["profile"][-1][0] - muzzle_y) > pz.TOL:
		pz.check("gun_tip_y", g["profile"][-1][0], muzzle_y, problems)
	return gun


def build_nodes(spec, dv, ring, trun, muzzle_y, problems):
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		build_part(hull, p)
	sup = next(p for p in spec["hull"] if p["name"] == "superstructure")
	pz.check("hull_roof_z", max(z for y, z in sup["profile_yz"]), dv["hull_roof_z"], problems)
	nodes["Turret"] = build_turret("Turret", spec["turret"], ring, problems, dv)
	nodes["Turret"].camo_shift = spec.get("turret_camo_shift", 0.0)
	nodes["Gun"] = build_gun("Gun", spec["gun"], trun, muzzle_y, problems)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = pz.build_track(nodes, rg, side)
		build_wheels_luchs(nodes, rg, side)
	pz.markings(nodes, spec["paint"].get("markings", {}))
	return nodes, pitch


def turret_box(name, ob, ring):
	"""Hit-box numbers of a turret node (mesh in the turret frame, origin = ring): data terms."""
	vv = [v.co for v in ob.data.vertices]
	xs, ys, zs = [v.x for v in vv], [v.y for v in vv], [v.z for v in vv]
	box = {"length": round(max(ys) - min(ys), 3), "width": round(max(xs) - min(xs), 3), "height": round(max(zs), 3),
		   "offset": round((max(ys) + min(ys)) / 2, 3), "front": round(max(ys), 3), "rear": round(min(ys), 3)}
	print("TURRETBOX %s %s" % (name, json.dumps(box, sort_keys=True)))
	return box


# ----------------------------------------------------------------------------------------------- variants (ADR 0025)

def config_for_gun(data, gid):
	for c in data.get("configurations", []):
		if any(g.get("gun") == gid for g in c.get("guns", [])):
			return c
	return {}


def barrel_for(data, gid):
	"""Ring to muzzle as the sim composes it: configuration shape.muzzle > gun file > tank shape.muzzle."""
	c = config_for_gun(data, gid)
	cm = ((c.get("shape") or {}).get("muzzle") or {})
	if cm.get("barrel_length_m"):
		return cm["barrel_length_m"], "configuration %s" % c["id"]
	p = os.path.join("data", "guns", gid + ".json")
	if os.path.exists(bt.repo_path(p)):
		v = bt.load_json(p).get("barrel_length_m")
		if v:
			return v, p
	return data["shape"]["muzzle"]["barrel_length_m"], "tank shape.muzzle"


def build_variants(args, spec, data, pal, mats, dv, ring, trun, problems):
	vs = bt.load_json(args.variants)
	gt = vs.get("gun_turret", {})
	nodes, meta, role = {}, {}, {}
	d = pz.Decals()
	base_numbers = [c for c in spec["paint"].get("markings", {}).get("numbers", []) if c.get("node", "Turret") == "Turret"]
	for v, t in vs["turrets"].items():
		if v.startswith("_"):
			continue
		nm = "Turret_" + v
		if t == "base":
			parts, nums = spec["turret"], base_numbers
		elif "parts" in t:
			parts, nums = t["parts"], t.get("numbers", [])
		else:
			drop = set(t.get("drop", []))
			parts = [p for p in spec["turret"] if p.get("name") not in drop] + t.get("add", [])
			nums = t.get("numbers", base_numbers)
		nd = build_turret(nm, parts, ring)
		nd.camo_shift = spec.get("turret_camo_shift", 0.0)
		pz.markings({"Turret": nd}, {"numbers": nums})
		nodes[nm], role[nm] = nd, "Turret"
		ex = {"slot": "turret", "variant": v, "attach": "Hull", "gun": ",".join(sorted(g for g, tv in gt.items() if tv == v))}
		if t == "base":
			ex["base"] = True
		elif t.get("extras"):
			ex.update(t["extras"])
		meta[nm] = {"extras": ex, "loc": ring.copy()}
	for gid, g in vs["guns"].items():
		if gid.startswith("_"):
			continue
		bl, src = barrel_for(data, gid)
		block = spec["gun"] if g == "base" else g
		if g == "base":
			tr = trun.copy()
		else:
			tr = Vector((ring.x + block.get("gun_dx", spec["gun_dx"]), block.get("trunnion_y", spec["trunnion_y"]), block.get("axis_z", dv["gun_axis_z"])))
			cm = ((config_for_gun(data, gid).get("shape") or {}).get("muzzle") or {})
			pz.check("gun_axis_z %s" % gid, tr.z, cm.get("height_m", dv["gun_axis_z"]), problems)
		my = ring.y + bl
		print("GUN %s barrel_length_m %.3f (%s) muzzle_y %.3f tip %.3f trunnion (%.3f, %.3f, %.3f)" % (gid, bl, src, my, block["profile"][-1][0], tr.x, tr.y, tr.z))
		nm = "Gun_" + gid
		nodes[nm] = build_gun(nm, block, tr, my, problems)
		role[nm] = "Gun"
		ex = {"slot": "gun", "variant": gid, "attach": "Turret", "turret": gt.get(gid, "base")}
		if g == "base":
			ex["base"] = True
		meta[nm] = {"extras": ex, "loc": tr - ring, "muzzle": (0.0, my - tr.y, 0.0)}
	for kn, k in vs.get("kits", {}).items():
		if kn.startswith("_"):
			continue
		tur = k["attach"] == "Turret"
		nm = "Kit_" + kn
		nd = bt.Node(nm, origin=ring if tur else (0, 0, 0), camo_shift=spec.get("turret_camo_shift", 0.0) if tur else 0.0)
		nd.weather_as = k["attach"]
		for p in k["parts"]:
			build_part(nd, p)
		nodes[nm], role[nm] = nd, k["attach"]
		meta[nm] = {"extras": {"slot": "kit", "variant": k.get("variant", kn), "attach": k["attach"], "for": k.get("for", "base")},
					"loc": Vector((0, 0, 0))}
	p2.report(problems, args.strict)
	obs = p2.finalize_nodes(nodes, spec, pal, mats, role)
	for ao in vs.get("vertex_shade", []):
		if ao["node"] in obs:
			pz.vertex_shade(obs[ao["node"]], ao)
	for nm, ob in obs.items():
		ob.location = meta[nm]["loc"]
		for k_, v_ in meta[nm]["extras"].items():
			ob[k_] = v_
		if "muzzle" in meta[nm]:
			mz = bpy.data.objects.new("Muzzle_" + meta[nm]["extras"]["variant"], None)
			bpy.context.scene.collection.objects.link(mz)
			mz.parent = ob
			mz.location = meta[nm]["muzzle"]
		if nm.startswith("Turret_"):
			turret_box(nm, ob, ring)
		if nm.startswith("Kit_"):
			vv = [v.co for v in ob.data.vertices]
			xs, ys, zs = [v.x for v in vv], [v.y for v in vv], [v.z for v in vv]
			print("HITBOX %s %s frame: x %.3f..%.3f, y %.3f..%.3f, z %.3f..%.3f" % (nm, meta[nm]["extras"]["attach"], min(xs), max(xs), min(ys), max(ys), min(zs), max(zs)))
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

	dv = pz.data_values(spec, data)
	bp = spec["blueprint"]
	ring = Vector((spec["ring_x"], dv["ring_y"], dv["ring_z"]))
	trun = Vector((spec["ring_x"] + spec["gun_dx"], spec["trunnion_y"], dv["gun_axis_z"]))
	bl, src = barrel_for(data, data["gun"]) if data.get("gun") else (data["shape"]["muzzle"]["barrel_length_m"], "tank")
	muzzle_y = ring.y + bl
	print("DATA stock gun %s barrel_length_m %.3f (%s)" % (data.get("gun"), bl, src))
	problems = []
	for k in ("ring_y", "ring_z", "gun_axis_z"):
		pz.check(k, bp[k], dv[k], problems)
	pz.check("muzzle_y", bp["muzzle_y"], muzzle_y, problems)
	if raw is not None:  # the data file itself (before the proposal): report, no WARN (data/ is the data task's)
		rv_ = pz.data_values(spec, raw)
		for k in sorted(rv_):
			if abs(rv_[k] - dv[k]) > pz.TOL:
				print("DATA file %-14s %.3f, model %.3f (in the data proposal)" % (k, rv_[k], dv[k]))
	if args.variants:
		return build_variants(args, spec, data, pal, mats, dv, ring, trun, problems)

	nodes, pitch = build_nodes(spec, dv, ring, trun, muzzle_y, problems)
	p2.report(problems, args.strict)
	obs = p2.finalize_nodes(nodes, spec, pal, mats)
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
	sample, per = pz.track_loop(spec["running_gear"])
	print("TRACK loop %.3f m = %.1f links of %.3f m (built pitch %.4f)" % (per, per / spec["running_gear"]["track"]["link_pitch"],
																			spec["running_gear"]["track"]["link_pitch"], pitch))
	tris = p2.tri_counts(obs)
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	bpy.context.view_layer.update()
	p2.extents(obs)
	turret_box("Turret", obs["Turret"], ring)
	hv = [obs["Hull"].matrix_world @ v.co for v in obs["Hull"].data.vertices]
	print("HULLBOX hull node: y %.3f..%.3f, |x| %.3f, z max %.3f" % (min(v.y for v in hv), max(v.y for v in hv), max(abs(v.x) for v in hv), max(v.z for v in hv)))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		pz.export_glb(args.out)


if __name__ == "__main__":
	main()
