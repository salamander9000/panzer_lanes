"""panzer_lanes M24 Chaffee builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_m24.py -- \
        --spec assets/source/tanks/specs/m24.json --out assets/models/tanks/m24.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/m24.json \
        --variants assets/source/tanks/specs/m24_variants.json --out assets/models/tanks/m24_variants.glb

Same method and part types as the Stuart (design/models/m24/README.md): this module imports `build_stuart.py`
(primitives, spec part types, track loop and end connectors, star decals, the swappable gun, finalize, export and the
deterministic order, all of which `build_stuart.py` already holds as copies independent of the builders in flux) and
`build_tank.py` through it. It adds only what the M24 needs:

- torsion-bar running gear (`build_wheels_m24`): five dual tyred road wheels per side on trailing arms (arm pivot
  housing on the hull side ahead of each wheel, bump stops, shock absorbers on wheels 1, 2, 4, 5), three dual return
  rollers on hull brackets, a front 13-tooth dual sprocket with its final-drive housing and a dual compensating idler
  at the rear on its arm and link to the last road wheel's arm;
- `data_fallback` / `blueprint`: the geometry follows the drawing (ring, gun axis, muzzle = the measured values,
  the data proposal); the data file only feeds the CHECK lines, as build_stuart.py does.

Axes and node contract as build_tank.py: Blender +Y forward, +X right, +Z up, origin on the ground under the hull
centre; Hull (root) > Turret (origin on the ring) > Gun (origin on the trunnion) > Muzzle; TrackL/R, WheelsL/R.
"""
import argparse
import json
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_stuart as st  # noqa: E402  (imports build_tank; patches Node.convex / Node.bevel for this process)

bt = st.bt


# ----------------------------------------------------------------------------------------------- running gear

def _part_side(node, part, side, off=(0.0, 0.0, 0.0)):
	"""A running-gear part given for the right side (+x), mirrored to `side`, shifted by `off` (y, z of a wheel)."""
	t = part.get("type", "obox")
	pnt = part.get("paint", "base")
	oy, oz = off[1], off[2]
	if t == "cyl":
		p0, p1 = Vector(part["p0"]), Vector(part["p1"])
		return st.cyl(node, (side * p0.x, p0.y + oy, p0.z + oz), (side * p1.x, p1.y + oy, p1.z + oz), part["r"],
					  part.get("segs", 8), pnt, part.get("caps", True), part.get("r1"))
	if t == "lathe_x":  # [r, a] measured inwards from x_out, axis along x
		return st.lathe_x(node, [tuple(p) for p in part["profile"]], side * part["x_out"], side, part["y"] + oy,
						  part["z"] + oz, part.get("segs", 8), part.get("paints", pnt), part.get("cap0"), part.get("cap1"))
	c = Vector(part["c"])
	rot = list(part.get("rot", (0, 0, 0)))
	if side < 0:
		rot = [rot[0], -rot[1], -rot[2]]
	f = st.obox(node, (side * c.x, c.y + oy, c.z + oz), part["size"], rot, pnt)
	if part.get("bevel"):
		node.bevel(f, part["bevel"])
	return f


def _strut(node, a, b, w, h, paint="base"):
	"""Box from point a to point b (both (x, y, z)), cross-section w (x) by h, in a plane x = const."""
	a, b = Vector(a), Vector(b)
	d = b - a
	return st.obox(node, (a + b) / 2, (w, d.length + h, h), (math.degrees(math.atan2(d.z, d.y)), 0, 0), paint)


def build_wheels_m24(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw = rg["road_wheels"]
	for i, y in enumerate(rw["y"]):  # dual tyred road wheel: two pressed discs either side of the track guide
		for disc in rw["discs"]:
			st.lathe_x(wn, [tuple(p) for p in disc["profile"]], side * disc["x_out"], side, y, rw["z"], rw["segs"],
					   disc["paints"], disc.get("cap_out", "base"), disc.get("cap_in"))
		hb = rw.get("hub_bolts")
		if hb:  # ring of nut heads round the hub cap (outer disc)
			for k in range(hb["n"]):
				a = 2 * math.pi * (k + 0.5) / hb["n"]
				cy, cz = y + hb["rc"] * math.cos(a), rw["z"] + hb["rc"] * math.sin(a)
				x0 = side * hb["x"]
				st.cyl(wn, (x0, cy, cz), (x0 + side * hb["h"], cy, cz), hb["r"], 6, hb.get("paint", "base"))
		sus = rg["suspension"]  # torsion-bar trailing arm: pivot housing ahead of the wheel, arm back to the hub
		for part in sus["parts"]:
			_part_side(wn, part, side, (0.0, y, rw["z"]))
		pv = sus["pivot"]
		_strut(wn, (side * sus["arm_x"], y + pv[0], rw["z"] + pv[1]), (side * sus["arm_x"], y, rw["z"]), sus["arm_w"], sus["arm_h"])
		if i in sus.get("shock_on", []):  # shock absorber from a hull bracket down to the arm
			sh = sus["shock"]
			p0 = (side * sh["x"], y + sh["top"][0], rw["z"] + sh["top"][1])
			p1 = (side * sh["x"], y + sh["bottom"][0], rw["z"] + sh["bottom"][1])
			st.cyl(wn, p0, p1, sh["r"], 8, "base", True, sh.get("r1"))
			st.obox(wn, p0, sh["bracket"], (0, 0, 0), "base")
	rr = rg["return_rollers"]  # dual rollers on short hull brackets
	for y, z in rr["yz"]:
		for disc in rr["discs"]:
			st.lathe_x(wn, [tuple(p) for p in disc["profile"]], side * disc["x_out"], side, y, z, rr["segs"], disc["paints"],
					   disc.get("cap_out", "steel_dark"), disc.get("cap_in"))
		bx = rr["bracket"]
		st.obox(wn, (side * (bx["x"][0] + bx["x"][1]) / 2, y, z), (bx["x"][1] - bx["x"][0], bx["size"][0], bx["size"][1]), (0, 0, 0), "base")
	sp = rg["sprocket"]  # two toothed rings either side of the track guide + hub, final-drive housing
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * (i + 0.25) / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	for xc in sp["ring_x"]:
		st.annulus_x(wn, outer, inner, side * xc, sp["ring_w"], "base", inner_wall=False)
	st.lathe_x(wn, [tuple(p) for p in sp["hub_profile"]], side * sp["hub_out"], side, sp["y"], sp["z"], sp["segs"],
			   sp.get("hub_paints", "base"), "steel_dark", "base")
	for i in range(sp.get("bolts", 0)):
		a = 2 * math.pi * (i + 0.5) / sp["bolts"]
		cy_, cz_ = sp["y"] + sp["bolt_rc"] * math.cos(a), sp["z"] + sp["bolt_rc"] * math.sin(a)
		x0 = side * (sp["hub_out"] - sp["bolt_a"])
		st.cyl(wn, (x0, cy_, cz_), (x0 + side * sp["bolt_h"], cy_, cz_), sp["bolt_r"], 4, "steel_dark")
	fd = sp["drive"]
	st.lathe_x(wn, [tuple(p) for p in fd["profile"]], side * fd["x_out"], side, sp["y"] + fd.get("dy", 0.0),
			   sp["z"] + fd.get("dz", 0.0), fd.get("segs", 12), "base", "base", None)
	idl = rg["idler"]  # dual compensating idler: two discs, hub, arm to the hull pivot, link to the last wheel arm
	for disc in idl["discs"]:
		st.lathe_x(wn, [tuple(p) for p in disc["profile"]], side * disc["x_out"], side, idl["y"], idl["z"], idl["segs"],
				   disc["paints"], disc.get("cap_out", "base"), disc.get("cap_in"))
	arm = idl["arm"]
	_strut(wn, (side * arm["x"], arm["pivot"][0], arm["pivot"][1]), (side * arm["x"], idl["y"], idl["z"]), arm["w"], arm["h"])
	st.cyl(wn, (side * arm["hub_x"][0], arm["pivot"][0], arm["pivot"][1]), (side * arm["hub_x"][1], arm["pivot"][0], arm["pivot"][1]),
		   arm["hub_r"], 10, "base")
	lk = idl.get("link")
	if lk:
		_strut(wn, (side * lk["x"], lk["a"][0], lk["a"][1]), (side * lk["x"], lk["b"][0], lk["b"][1]), lk["w"], lk["h"])
	return wn


# ----------------------------------------------------------------------------------------------- base build steps

def build_nodes(spec, dv, ring, trun, muzzle_y, problems):
	"""Every node of the base model (bmesh, not finalized); returns (nodes, link pitch)."""
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		st.build_part(hull, p)
	roof = [(p.get("points") or p.get("profile_yz"))[0][-1] for p in spec["hull"] if p.get("roof")]
	st.check("hull_roof_z", max(roof), dv["hull_roof_z"], problems)
	tur = bt.Node("Turret", origin=ring)
	nodes["Turret"] = tur
	for p in spec["turret"]:
		st.build_part(tur, p)
	shell = next(p for p in spec["turret"] if p["name"] == "shell")
	st.check("turret_height", max(v[2] for v in shell["points"]) - ring.z, dv["turret_height"], problems)
	nodes["Gun"] = st.build_gun(st.load_gun(spec), trun, muzzle_y, problems)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = st.build_track(nodes, rg, side)
		st.track_connectors(nodes, rg, side)
		build_wheels_m24(nodes, rg, side)
	st.markings(nodes, spec["paint"].get("markings", {}))
	return nodes, pitch


# ----------------------------------------------------------------------------------------------- variants (ADR 0025)

def build_variants(args, spec, pal, mats, dv, ring, trun, muzzle_y, problems):
	"""m24_variants.glb: `Hull_<base>`, `Turret_<base>`, `Gun_<base gun>` (base copies, extras `base`) and every other
	gun of the variants spec as `Gun_<id>` + `Muzzle_<id>` (pose in the Turret frame). The M24 has one gun today, so
	the file holds the base parts only (the family's slot for later guns / kits)."""
	vs = bt.load_json(args.variants)
	base_nodes, _ = build_nodes(spec, dv, ring, trun, muzzle_y, problems)
	for nm in ("TrackL", "TrackR", "WheelsL", "WheelsR"):
		base_nodes.pop(nm).bm.free()
	bh = next(k for k, v in vs["hulls"].items() if v == "base")
	btu = next(k for k, v in vs["turrets"].items() if v == "base")
	bgun = next(k for k, v in vs["guns"].items() if v == "base")
	gt = vs.get("gun_turret", {})
	rename = {"Hull": "Hull_" + bh, "Turret": "Turret_" + btu, "Gun": "Gun_" + bgun}
	meta = {"Hull_" + bh: {"extras": {"slot": "hull", "variant": bh, "attach": "Hull", "base": True}, "loc": Vector((0, 0, 0))},
			"Turret_" + btu: {"extras": {"slot": "turret", "variant": btu, "attach": "Hull", "base": True}, "loc": ring.copy()},
			"Gun_" + bgun: {"extras": {"slot": "gun", "variant": bgun, "attach": "Turret", "turret": gt.get(bgun, btu), "base": True},
							"loc": trun - ring, "muzzle": (0.0, muzzle_y - trun.y, 0.0)}}
	obs = {rename[k]: v for k, v in st.finalize_nodes(base_nodes, spec, pal, mats).items()}
	for nm, ob in obs.items():
		ob.name = nm
		ob.data.name = nm
	nodes, role = {}, {}
	prop = vs.get("data_proposal", {})
	for gid, g in vs["guns"].items():
		if g == "base" or gid.startswith("_"):
			continue
		bl = st.gun_barrel_length(gid, prop.get("guns", {}).get(gid, {}).get("barrel_length_m"))
		my = ring.y + bl
		tr = Vector((ring.x, g.get("trunnion_y", spec["trunnion_y"]), trun.z))
		nm = "Gun_" + gid
		nodes[nm], role[nm] = st.build_gun(g, tr, my, problems, nm), "Gun"
		meta[nm] = {"extras": {"slot": "gun", "variant": gid, "attach": "Turret", "turret": gt.get(gid, btu)}, "loc": tr - ring,
					"muzzle": (0.0, my - tr.y, 0.0)}
	st.report_problems(problems, args.strict)
	obs.update(st.finalize_nodes(nodes, spec, pal, mats, role))
	for nm, ob in obs.items():
		ob.location = meta[nm]["loc"]
		for k_, v_ in meta[nm]["extras"].items():
			ob[k_] = v_
		if "muzzle" in meta[nm]:
			mz = bpy.data.objects.new("Muzzle_" + meta[nm]["extras"]["variant"], None)
			bpy.context.scene.collection.objects.link(mz)
			mz.parent = ob
			mz.location = meta[nm]["muzzle"]
	tris = st.tri_counts(obs)
	print("TRIS %s_variants %s" % (spec["id"], json.dumps(tris)))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		st.export_glb(args.out)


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
	data = st.load_data(spec)
	pal = bt.Palette(bt.resolve(bt.load_json(spec["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(bt.TEX_DIR, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(bt.TEX_DIR, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False),
			"tank_track": bt.make_material("tank_track", trk_img, True)}
	dv = st.data_values(spec, data)  # the data file: CHECK lines only
	mv = st.data_values(spec, spec["data_fallback"])  # the model's own (measured) values: geometry
	# the sim's barrel (B105): stock configuration shape.muzzle > gun file > tank shape.muzzle; same for the fallback
	for src, vals in ((data, dv), (spec["data_fallback"], mv)):
		cfg = next((c for c in src.get("configurations", []) if c.get("stock")), None)
		b = (cfg or {}).get("shape", {}).get("muzzle", {}).get("barrel_length_m")
		gp = os.path.join("data", "guns", src.get("gun", "") + ".json")
		if b is None and src.get("gun") and os.path.exists(bt.repo_path(gp)):
			b = bt.load_json(gp)["barrel_length_m"]
		if b is not None:
			vals["muzzle_y"] = vals["ring_y"] + b
	bp = spec["blueprint"]
	ring = Vector((spec["ring_x"], mv["ring_y"], mv["ring_z"]))
	trun = Vector((spec["ring_x"], spec["trunnion_y"], mv["gun_axis_z"]))
	muzzle_y = mv["muzzle_y"]
	problems = []
	for k in ("ring_y", "ring_z", "gun_axis_z", "muzzle_y"):
		st.check(k, bp[k], dv[k], problems)
	st.EDGE_BREAK[0] = spec["paint"].get("edge_break", 0.0)
	if args.variants:
		return build_variants(args, spec, pal, mats, dv, ring, trun, muzzle_y, problems)
	nodes, pitch = build_nodes(spec, dv, ring, trun, muzzle_y, problems)
	st.report_problems(problems, args.strict)
	obs = st.finalize_nodes(nodes, spec, pal, mats)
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
	tris = st.tri_counts(obs)
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	bpy.context.view_layer.update()
	for nm, ob in obs.items():
		vv = [ob.matrix_world @ v.co for v in ob.data.vertices]
		lo = [min(v[i] for v in vv) for i in range(3)]
		hi = [max(v[i] for v in vv) for i in range(3)]
		print("EXTENT %-8s x %+.3f..%+.3f  y %+.3f..%+.3f  z %+.3f..%+.3f (world, Blender axes)" % (nm, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2]))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		st.export_glb(args.out)


if __name__ == "__main__":
	main()
