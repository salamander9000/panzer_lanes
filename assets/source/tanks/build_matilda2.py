"""panzer_lanes Matilda II builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_matilda2.py -- \
        --spec assets/source/tanks/specs/matilda2.json --out assets/models/tanks/matilda2.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_matilda2.py -- \
        --spec assets/source/tanks/specs/matilda2.json --variants assets/source/tanks/specs/matilda2_variants.json \
        --out assets/models/tanks/matilda2_variants.glb

Same method as build_pz4g.py / build_m4_75.py (design/models/matilda2/README.md): hull and turret parts are lists of
coordinates read off the aligned views of the-blueprints.com 71892 (part types from build_pz4g.py, worn-edge keys,
determinism, the British paint scheme and the explicit-circle track loop from uk_common.py).

The drawing wins (ADR 0017): ring position and height, gun axis, trunnion and muzzle are the spec's `blueprint`
values, not the data file's. The data file (`data`, or --data) is only compared: one CHECK line per value
(measured vs data, WARN above 2 cm; --strict makes a WARN an error). No data file: "CHECK skipped".

Matilda running gear (`running_gear`): the track loop from `loop_circles` (front idler under the skirt cap, jockey
wheel, ten small road wheels, rear sprocket, skid points of the top run: no return rollers on the Mk III / IV);
WheelsL/R hold the road wheels, jockey, idler and sprocket (lathes; only their lower rims show under the skirts).

Gun ids come from ONE mapping in the spec (`gun_ids`: role -> data gun id); the variants spec keys its guns by role.
Node contract: Hull > Turret (origin on the ring) > Gun (origin on the trunnion) > Muzzle; TrackL/R, WheelsL/R
under Hull. Blender +Y forward, +X right, +Z up, origin on the ground under the hull centre.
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
import uk_common as uk  # noqa: E402


# ----------------------------------------------------------------------------------------------- gun

def build_gun(name, g, trun):
	"""Gun node: lathe `profile` [[y, r]] of the tube along +Y in hull coordinates (tip = muzzle) plus `parts`
	(mantlet block, boss, coax, sight); origin = trunnion. Everything here elevates with the gun."""
	gun = bt.Node(name, origin=trun)
	m = bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0))
	gun.lathe([(r, y) for y, r in g["profile"]], m, g["segs"], g.get("paints", "base"), "grille", g.get("cap1", "grille"))
	for p in g.get("parts", []):
		uk.build_part(gun, p)
	return gun


# ----------------------------------------------------------------------------------------------- running gear

def build_wheels(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	for w in rg["wheels"]:  # road wheels, jockey, idler: lathes, profile [r, inwards from the outer face]
		xo = side * w["x_out"]
		for y in w["y"]:
			pz.lathe_x(wn, [tuple(p) for p in w["profile"]], xo, side, y, w["z"], w["segs"], w["paints"],
					   w.get("hub_paint", "steel_dark"), "base")
	sp = rg["sprocket"]
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * i / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	for dx in sp["ring_x"]:
		pz.annulus_x(wn, outer, inner, side * dx, sp["ring_w"], "base", inner_wall=False)
	pz.lathe_x(wn, [tuple(p) for p in sp["hub_profile"]], side * sp["hub_out"], side, sp["y"], sp["z"], sp["segs"],
			   sp.get("hub_paints", "base"), "steel_dark", "base")
	return wn


# ----------------------------------------------------------------------------------------------- build steps

def frame_values(spec):
	bp = spec["blueprint"]
	ring = Vector((spec["ring_x"], bp["ring_y"], bp["ring_z"]))
	trun = Vector((spec["ring_x"], spec["trunnion_y"], bp["gun_axis_z"]))
	return ring, trun


def build_nodes(spec, ring, trun):
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		uk.build_part(hull, p)
	tur = bt.Node("Turret", origin=ring)
	nodes["Turret"] = tur
	for p in spec["turret"]:
		uk.build_part(tur, p)
	nodes["Gun"] = build_gun("Gun", spec["gun"], trun)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = uk.build_track(nodes, rg, side)
		build_wheels(nodes, rg, side)
	uk.markings(nodes, spec, spec["_scheme"])
	return nodes, pitch


def bounds(node_or_ob, axis):
	if hasattr(node_or_ob, "bm"):
		vs = [v.co for v in node_or_ob.bm.verts]
	else:
		vs = [node_or_ob.matrix_world @ v.co for v in node_or_ob.data.vertices]
	return min(v[axis] for v in vs), max(v[axis] for v in vs)


def checks(spec, data, nodes, ring, problems):
	"""Measured on the drawing / the built meshes vs the data file `shape` (ADR 0017: the drawing wins)."""
	bp = spec["blueprint"]
	shell = next(p for p in spec["turret"] if p["name"] == "shell")
	pts = shell["points"]
	if shell.get("mirror_points"):
		pts = pts + [(-x, y, z) for x, y, z in pts]
	hy = bounds(nodes["Hull"], 1)
	hx = bounds(nodes["Hull"], 0)
	ty = bounds(nodes["Turret"], 1)  # shell, cheeks and fittings (the gun's mantlet block stays inside the cheeks)
	tx = bounds(nodes["Turret"], 0)
	m = {
		"ring_y": (ring.y, "shape.turret.pivot_offset_m"),
		"ring_z": (ring.z, "shape.turret.ring_height_m"),
		"gun_axis_z": (bp["gun_axis_z"], "shape.muzzle.height_m"),
		"barrel": (spec["gun"]["profile"][-1][0] - ring.y, "shape.muzzle.barrel_length_m"),
		"hull_length": (bp["hull_length"], "shape.hull.length_m"),
		"hull_width": (bp["hull_width"], "shape.hull.width_m"),
		"hull_roof_z": (bp["hull_roof_z"], "shape.hull.height_m"),
		"turret_length": (ty[1] - ty[0], "shape.turret.length_m"),
		"turret_width": (tx[1] - tx[0], "shape.turret.width_m"),
		"turret_height": (max(p[2] for p in pts) - ring.z, "shape.turret.height_m"),
		"turret_box_ofs": ((ty[0] + ty[1]) / 2 - ring.y, "shape.turret.box_offset_m"),
	}
	print("MEASURED hull mesh y %.3f..%.3f (lower silencers at the rear; tracks: see TrackL), x %.3f..%.3f (skirt lugs)" % (hy[0], hy[1], hx[0], hx[1]))
	print("MEASURED turret y %.3f..%.3f x %.3f..%.3f (turret frame: %.3f ahead of / %.3f behind the ring)" % (ty[0], ty[1], tx[0], tx[1], ty[1] - ring.y, ring.y - ty[0]))
	problems += uk.measured_vs_data(spec, data, m)


def report_problems(problems, strict):
	if problems:
		msg = "drawing and data disagree by more than %.0f cm (the drawing wins; data follow-up): %s" % (uk.TOL * 100, ", ".join(problems))
		if strict:
			raise SystemExit("ERROR " + msg)
		print("WARN " + msg)


# ----------------------------------------------------------------------------------------------- variants (ADR 0025)

def build_variants(args, spec, pal, mats, ring, trun):
	"""<id>_variants.glb: `Gun_<gun id>` (+ child `Muzzle_<gun id>`) for every gun of the tank, the base gun
	included (built by the same base step, so it equals the base glb's Gun). Variants spec: `guns` {role: "base" |
	gun block (+ optional `trunnion_y`)}; the data gun id of each role comes from the spec's `gun_ids`. Same
	turret for every gun (no Turret_ nodes); each Gun_ carries its own mantlet block (it elevates with the gun)."""
	vs = uk.apply_scheme(bt.load_json(args.variants), uk.load_scheme())
	ids = spec["gun_ids"]
	nodes, meta = {}, {}
	for role, g in vs["guns"].items():
		if role.startswith("_"):
			continue
		gid = ids[role]
		block = spec["gun"] if g == "base" else g
		tr = Vector((ring.x, block.get("trunnion_y", spec["trunnion_y"]), trun.z))
		nm = "Gun_" + gid
		nodes[nm] = build_gun(nm, block, tr)
		muzzle_y = block["profile"][-1][0]
		ex = {"slot": "gun", "variant": gid, "attach": "Turret", "turret": "base"}
		if g == "base":
			ex["base"] = True
		meta[nm] = {"extras": ex, "loc": tr - ring, "muzzle": (0.0, muzzle_y - tr.y, 0.0)}
		print("GUN %s (%s) ring-to-muzzle %.3f trunnion_y %.3f" % (gid, role, muzzle_y - ring.y, tr.y))
	role = {nm: "Gun" for nm in nodes}
	obs = uk.finalize_nodes(nodes, spec, pal, mats, role)
	for nm, ob in obs.items():
		ob.location = meta[nm]["loc"]
		for k, v in meta[nm]["extras"].items():
			ob[k] = v
		mz = bpy.data.objects.new("Muzzle_" + meta[nm]["extras"]["variant"], None)
		bpy.context.scene.collection.objects.link(mz)
		mz.parent = ob
		mz.location = meta[nm]["muzzle"]
	print("TRIS %s_variants %s" % (spec["id"], json.dumps(uk.tri_counts(obs))))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		uk.export_glb(args.out)


# ----------------------------------------------------------------------------------------------- main

def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--spec", required=True)
	ap.add_argument("--out", default=None)
	ap.add_argument("--blend", default=None)
	ap.add_argument("--strict", action="store_true")
	ap.add_argument("--data", default=None, help="compare with this tank data file instead of the spec's `data`")
	ap.add_argument("--variants", default=None, help="variants spec: build <id>_variants.glb (ADR 0025) instead of the base")
	args = ap.parse_args(argv)
	spec, pal, mats = uk.setup(args.spec)
	ring, trun = frame_values(spec)
	if args.variants:
		return build_variants(args, spec, pal, mats, ring, trun)
	data = uk.load_data(spec, args.data)
	nodes, pitch = build_nodes(spec, ring, trun)
	problems = []
	checks(spec, data, nodes, ring, problems)
	report_problems(problems, args.strict)

	obs = uk.finalize_nodes(nodes, spec, pal, mats)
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
	muzzle.location = (0.0, spec["gun"]["profile"][-1][0] - trun.y, 0.0)
	h = obs["Hull"]
	h["tank_id"] = spec["id"]
	h["track_link_pitch_m"] = round(pitch, 5)
	h["track_uv_note"] = "TrackL/TrackR: U across the track, V = belt length / link pitch (one link per texture tile); in Godot V grows in the direction the belt moves when driving forward"
	tris = uk.tri_counts(obs)
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	ty = bounds(obs["TrackL"], 1)
	print("MEASURED track y %.3f..%.3f (length over tracks %.3f)" % (ty[0], ty[1], ty[1] - ty[0]))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		uk.export_glb(args.out)


if __name__ == "__main__":
	main()
