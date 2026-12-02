"""panzer_lanes Panzer II Ausf. F builder: explicit-coordinate spec (vertices placed on the blueprint views) -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_pz2.py -- \
        --spec assets/source/tanks/specs/pz2.json --out assets/models/tanks/pz2.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_pz2.py -- \
        --spec assets/source/tanks/specs/pz2.json --variants assets/source/tanks/specs/pz2_variants.json \
        --out assets/models/tanks/pz2_variants.glb

Same method as build_pz4g.py (David's blueprint-plane method, design/models/pz2/README.md): every hull / turret part
is a list of coordinates read off the aligned views of the drawing and the photos. The part types (`prism_x`,
`strip_x`, `convex`, `obox`, `cyl`, `lathe`, `studs`, ...), the track loop and the data checks are imported from
build_pz4g.py; this module adds what the Pz II needs:

- Running gear of the Pz II Ausf. c-F (`build_wheels_pz2`): five large single road wheels per side, each on its own
  swing arm with a quarter-elliptic leaf spring (parts relative to the wheel centre), four return rollers, a dished
  front sprocket with one toothed ring, a dished rear idler (Ausf. F; spoked on the drawn Ausf. C, `kind` spoked). The track (single pin, two guide horns per link either
  side of the wheel path) is build_pz4g's loop with two horn rows.
- Data proposal: the `data_proposal.tank` keys of the variants spec named by `data_proposal` (the model-measured shape,
  the configuration -> turret variant link) are applied over the tank's data file in memory, the stand-in when the file
  is missing; `DATA file` lines list where the data file still differs (data/ belongs to the data task).
- Variants (ADR 0025): `Turret_<variant>` (base one marked `base`, the same mesh as the base glb's Turret) and
  `Gun_<gun id>` with `Muzzle_<gun id>`; a variant turret is the base turret's part list minus `drop` plus `add`.
  Gun barrel lengths: the variants spec's `data_proposal.guns` first, else data/guns/<id>.json.

Deterministic for both builds (B047 fixes on from the start: canonical convex hulls, sorted bevel edges with normals
updated, canonical vertex / face order before finalize). Axes, node contract, palette, edge wear, grime, materials,
track UVs and export are shared with build_tank.py: Blender +Y forward, +X right, +Z up, origin on the ground under
the hull centre; glTF turns +Y into Godot -Z. Hull (root) > Turret (origin on the ring) > Gun (origin on the
trunnion) > Muzzle (empty); TrackL/TrackR, WheelsL/WheelsR under Hull.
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


# ----------------------------------------------------------------------------------------------- data

def load_data(spec):
	"""The tank's data with the variants spec's `data_proposal.tank` keys applied over it (the model-measured shape and
	the configuration -> turret variant link, same rule as check_variants.gd --proposal); `tank` alone while the data file
	is missing. Returns (effective data, raw data file or None)."""
	patch = bt.load_json(spec["data_proposal"])["data_proposal"].get("tank", {}) if spec.get("data_proposal") else {}
	raw = bt.load_json(spec["data"]) if os.path.exists(bt.repo_path(spec["data"])) else None
	if raw is None:
		print("DATA %s missing: using %s data_proposal.tank as a stand-in" % (spec["data"], spec["data_proposal"]))
		return dict(patch), None
	data = dict(raw)
	data.update(patch)
	if patch:
		print("DATA %s with %s data_proposal.tank applied in memory (keys %s)" % (spec["data"], spec["data_proposal"], ", ".join(sorted(patch))))
	return data, raw


def gun_barrel_length(gid, vs):
	"""Ring to muzzle of gun `gid`: the variants spec's data_proposal (model-measured) first, else data/guns/<id>.json."""
	pg = vs.get("data_proposal", {}).get("guns", {}).get(gid, {})
	p = os.path.join("data", "guns", gid + ".json")
	file_v = bt.load_json(p).get("barrel_length_m") if os.path.exists(bt.repo_path(p)) else None
	if "barrel_length_m" in pg:
		if file_v is not None and abs(file_v - pg["barrel_length_m"]) > pz.TOL:
			print("DATA %s barrel_length_m %.3f, model / proposal %.3f (proposal used)" % (p, file_v, pg["barrel_length_m"]))
		return pg["barrel_length_m"], "data_proposal"
	return file_v, p


# ----------------------------------------------------------------------------------------------- running gear

def _side_rot(rot, side):
	rot = list(rot)
	return rot if side > 0 else [rot[0], -rot[1], -rot[2]]


def build_wheels_pz2(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	wc = rg["wheel_x"]
	rw = rg["road_wheels"]
	xo = side * (wc + rw["width"] / 2)
	sus = rg["suspension"]
	for y in rw["y"]:
		pz.lathe_x(wn, [tuple(p) for p in rw["profile"]], xo, side, y, rw["z"], rw["segs"], rw["paints"],
				   rw.get("hub_paint", "base"), "base")
		b = rw.get("bolts")
		if b:  # hub bolt heads on the hub cap face
			xf = side * (wc + rw["width"] / 2 - rw["profile"][0][1])
			pts = [(xf, y + b["rc"] * math.cos(2 * math.pi * (k + 0.5) / b["n"]), rw["z"] + b["rc"] * math.sin(2 * math.pi * (k + 0.5) / b["n"]))
				   for k in range(b["n"])]
			pz.build_one(wn, {"type": "studs", "points": pts, "normal": [side, 0, 0], "size": b["size"], "height": b["height"],
							  "paint": b.get("paint", "base")})
		# swing arm (hub -> pivot), quarter-elliptic leaf spring, hull bracket: parts relative to the wheel centre
		for part in sus["parts"]:
			c = Vector(part["c"])
			c = Vector((side * c.x, y + c.y, rw["z"] + c.z))
			pz.obox(wn, c, part["size"], _side_rot(part.get("rot", (0, 0, 0)), side), part.get("paint", "base"))
		a = Vector((side * sus["arm_x"], y, rw["z"]))
		p = Vector((side * sus["arm_x"], y + sus["pivot"][0], rw["z"] + sus["pivot"][1]))
		pz.cyl(wn, a, p, sus["arm_r"], 6, "base")
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		pz.lathe_x(wn, [tuple(p) for p in rr["profile"]], side * (wc + rr["width"] / 2), side, y, z, rr["segs"], rr["paints"], "base", "base")
		pz.obox(wn, (side * (rg["hull_x"] + rr["bracket"][0] / 2), y, z), rr["bracket"], (0, 0, 0), "base")
	# sprocket: one toothed ring on a dished disc, bolt ring, hub cap
	sp = rg["sprocket"]
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		ang = 2 * math.pi * i / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(ang), sp["z"] + r * math.sin(ang)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(ang), sp["z"] + sp["inner_r"] * math.sin(ang)))
	pz.annulus_x(wn, outer, inner, side * (wc + sp["ring_dx"]), sp["ring_w"], "base", inner_wall=False)
	pz.lathe_x(wn, [tuple(p) for p in sp["disc_profile"]], side * (wc + sp["disc_out"]), side, sp["y"], sp["z"], sp["segs"],
			   sp.get("disc_paints", "base"), sp.get("hub_paint", "base"), "base")
	b = sp["bolts"]
	xf = side * (wc + sp["disc_out"] - b["a"])
	pts = [(xf, sp["y"] + b["rc"] * math.cos(2 * math.pi * k / b["n"]), sp["z"] + b["rc"] * math.sin(2 * math.pi * k / b["n"])) for k in range(b["n"])]
	pz.build_one(wn, {"type": "studs", "points": pts, "normal": [side, 0, 0], "size": b["size"], "height": b["height"], "paint": "base"})
	# idler: dished disc (Ausf. F, Bovington photos) or a spoked ring (`kind` spoked, Ausf. A-C drawing)
	idl = rg["idler"]
	if idl.get("kind", "disc") == "disc":
		pz.lathe_x(wn, [tuple(p) for p in idl["disc_profile"]], side * (wc + idl["disc_out"]), side, idl["y"], idl["z"], idl["segs"],
				   idl.get("disc_paints", "base"), idl.get("hub_paint", "base"), "base")
	else:
		segs = idl["segs"]
		ring_o = [(idl["y"] + idl["r"] * math.cos(2 * math.pi * i / segs), idl["z"] + idl["r"] * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
		ring_i = [(idl["y"] + idl["inner_r"] * math.cos(2 * math.pi * i / segs), idl["z"] + idl["inner_r"] * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
		x = side * (wc + idl["ring_dx"])
		pz.annulus_x(wn, ring_o, ring_i, x, idl["ring_w"], "base", inner_wall=True)
		for i in range(idl["spokes"]):
			ang = 2 * math.pi * (i + 0.5) / idl["spokes"]
			p0 = (x, idl["y"] + idl["hub_r"] * math.cos(ang), idl["z"] + idl["hub_r"] * math.sin(ang))
			p1 = (x, idl["y"] + (idl["inner_r"] + 0.01) * math.cos(ang), idl["z"] + (idl["inner_r"] + 0.01) * math.sin(ang))
			pz.cyl(wn, p0, p1, idl["spoke_r"], idl.get("spoke_segs", 4), "base", caps=False)
		pz.lathe_x(wn, [tuple(p) for p in idl["hub_profile"]], side * (wc + idl["hub_out"]), side, idl["y"], idl["z"], idl.get("hub_segs", 10),
				   "base", idl.get("hub_paint", "base"), "base")
	b = idl.get("bolts")
	if b:
		xf = side * (wc + idl["disc_out"] - b["a"])
		pts = [(xf, idl["y"] + b["rc"] * math.cos(2 * math.pi * k / b["n"]), idl["z"] + b["rc"] * math.sin(2 * math.pi * k / b["n"])) for k in range(b["n"])]
		pz.build_one(wn, {"type": "studs", "points": pts, "normal": [side, 0, 0], "size": b["size"], "height": b["height"], "paint": "base"})
	pz.cyl(wn, (side * (wc - 0.03), idl["y"], idl["z"]), (side * rg["hull_x"], idl["y"], idl["z"]), idl["axle_r"], 8, "base")
	return wn


# ----------------------------------------------------------------------------------------------- base nodes

def build_turret(name, parts, ring, problems=None, dv=None):
	tur = bt.Node(name, origin=ring, camo_shift=0.0)
	for p in parts:
		pz.build_part(tur, p)
	if problems is not None:
		shell = next(p for p in parts if p["name"] == "shell")
		pz.check("turret_height", max(v[2] for v in shell["points"]) - ring.z, dv["turret_height"], problems)
	return tur


def build_nodes(spec, dv, ring, trun, muzzle_y, problems):
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		pz.build_part(hull, p)
	sup = next(p for p in spec["hull"] if p["name"] == "superstructure")
	pz.check("hull_roof_z", max(z for y, z in sup["profile_yz"]), dv["hull_roof_z"], problems)
	nodes["Turret"] = build_turret("Turret", spec["turret"], ring, problems, dv)
	nodes["Turret"].camo_shift = spec.get("turret_camo_shift", 0.0)
	nodes["Gun"] = pz.build_gun("Gun", spec["gun"], trun, muzzle_y, problems)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = pz.build_track(nodes, rg, side)
		build_wheels_pz2(nodes, rg, side)
	pz.markings(nodes, spec["paint"].get("markings", {}))
	return nodes, pitch


def finalize_nodes(nodes, spec, pal, mats, role=None):
	obs = {}
	for nm, nd in nodes.items():
		pz.canonical_order(nd.bm)
		r = (role or {}).get(nm, nm)
		pc = dict(spec["paint"])
		if r in spec.get("node_camo", {}):
			pc["camo"] = spec["node_camo"][r]
		obs[nm] = bt.finalize(nd, pal, pc, spec.get("shading", "soft"), mats)
	for ao in spec.get("vertex_shade", []):
		for nm, ob in obs.items():
			if (role or {}).get(nm, nm) == ao["node"]:
				pz.vertex_shade(ob, ao)
	return obs


def tri_counts(obs):
	return {nm: pz.tri_count(ob) for nm, ob in obs.items()}


def report(problems, strict):
	if problems:
		msg = "spec and data disagree by more than %.0f cm: %s" % (pz.TOL * 100, ", ".join(problems))
		if strict:
			raise SystemExit("ERROR " + msg)
		print("WARN " + msg)


def extents(obs):
	"""Overall size in data terms (Blender axes): length (y), width (x), height (z) of all nodes at rest."""
	dg = bpy.context.evaluated_depsgraph_get()
	lo, hi = [9.0] * 3, [-9.0] * 3
	for ob in obs.values():
		mw = ob.matrix_world
		for v in ob.evaluated_get(dg).data.vertices:
			w = mw @ v.co
			for i in range(3):
				lo[i], hi[i] = min(lo[i], w[i]), max(hi[i], w[i])
	print("EXTENT model: length %.3f (y %+.3f..%+.3f), width %.3f (x %+.3f..%+.3f), height %.3f" % (
		hi[1] - lo[1], lo[1], hi[1], hi[0] - lo[0], lo[0], hi[0], hi[2]))


# ----------------------------------------------------------------------------------------------- variants (ADR 0025)

def build_variants(args, spec, pal, mats, dv, ring, trun, muzzle_y, problems):
	"""<id>_variants.glb: `Turret_<variant>` (origin on the ring, pose in the Hull frame, extras slot / variant / attach /
	gun / base) and `Gun_<gun id>` + `Muzzle_<gun id>` (origin on the trunnion, pose in the Turret frame, extras slot /
	variant / attach / turret / base). Variants spec: `turrets` {variant: "base" | {drop: [part names], add: [parts]}},
	`guns` {gun id: "base" | gun block (+ `trunnion_y`)}, `gun_turret` {gun id: turret variant}, `data_proposal`."""
	vs = bt.load_json(args.variants)
	gt = vs.get("gun_turret", {})
	btu = next(k for k, v in vs["turrets"].items() if v == "base")
	nodes, meta, role = {}, {}, {}
	for v, t in vs["turrets"].items():
		if v.startswith("_"):
			continue
		nm = "Turret_" + v
		if t == "base":
			parts = spec["turret"]
		else:
			drop = set(t.get("drop", []))
			parts = [p for p in spec["turret"] if p.get("name") not in drop] + t.get("add", [])
		nd = build_turret(nm, parts, ring)
		nd.camo_shift = spec.get("turret_camo_shift", 0.0)
		pz.markings({"Turret": nd}, {"numbers": [c for c in spec["paint"].get("markings", {}).get("numbers", []) if c.get("node") == "Turret"]})
		nodes[nm], role[nm] = nd, "Turret"
		ex = {"slot": "turret", "variant": v, "attach": "Hull", "gun": ",".join(sorted(g for g, tv in gt.items() if tv == v))}
		if t == "base":
			ex["base"] = True
		meta[nm] = {"extras": ex, "loc": ring.copy()}
	for gid, g in vs["guns"].items():
		if gid.startswith("_"):
			continue
		bl, src = gun_barrel_length(gid, vs)
		block = spec["gun"] if g == "base" else g
		tr = Vector((trun.x if g == "base" else ring.x + block.get("gun_dx", spec["gun_dx"]),
					 block.get("trunnion_y", spec["trunnion_y"]), dv["gun_axis_z"]))
		my = ring.y + bl
		print("GUN %s barrel_length_m %.3f (%s) muzzle_y %.3f tip %.3f trunnion (%.3f, %.3f)" % (gid, bl, src, my, block["profile"][-1][0], tr.x, tr.y))
		nm = "Gun_" + gid
		nodes[nm] = pz.build_gun(nm, block, tr, my, problems)
		role[nm] = "Gun"
		ex = {"slot": "gun", "variant": gid, "attach": "Turret", "turret": gt.get(gid, btu)}
		if g == "base":
			ex["base"] = True
		meta[nm] = {"extras": ex, "loc": tr - ring, "muzzle": (0.0, my - tr.y, 0.0)}
	report(problems, args.strict)
	obs = finalize_nodes(nodes, spec, pal, mats, role)
	for nm, ob in obs.items():
		ob.location = meta[nm]["loc"]
		for k_, v_ in meta[nm]["extras"].items():
			ob[k_] = v_
		if "muzzle" in meta[nm]:
			mz = bpy.data.objects.new("Muzzle_" + meta[nm]["extras"]["variant"], None)
			bpy.context.scene.collection.objects.link(mz)
			mz.parent = ob
			mz.location = meta[nm]["muzzle"]
	print("TRIS %s_variants %s" % (spec["id"], json.dumps(tri_counts(obs), sort_keys=True)))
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
	data, raw = load_data(spec)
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
	muzzle_y = dv["muzzle_y"]
	problems = []
	for k in ("ring_y", "ring_z", "gun_axis_z", "muzzle_y"):
		pz.check(k, bp[k], dv[k], problems)
	if raw is not None:  # the data file itself (before the proposal): report, no WARN (data/ is the data task's)
		rv_ = pz.data_values(spec, raw)
		for k in sorted(rv_):
			if abs(rv_[k] - dv[k]) > pz.TOL:
				print("DATA file %-14s %.3f, model %.3f (in the data proposal)" % (k, rv_[k], dv[k]))
	if args.variants:
		return build_variants(args, spec, pal, mats, dv, ring, trun, muzzle_y, problems)

	nodes, pitch = build_nodes(spec, dv, ring, trun, muzzle_y, problems)
	report(problems, args.strict)
	obs = finalize_nodes(nodes, spec, pal, mats)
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
	tris = tri_counts(obs)
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	bpy.context.view_layer.update()
	extents(obs)
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		pz.export_glb(args.out)


if __name__ == "__main__":
	main()
