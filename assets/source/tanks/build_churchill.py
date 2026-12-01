"""panzer_lanes Churchill builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_churchill.py -- \
        --spec assets/source/tanks/specs/churchill.json --out assets/models/tanks/churchill.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_churchill.py -- \
        --spec assets/source/tanks/specs/churchill.json --variants assets/source/tanks/specs/churchill_variants.json \
        --out assets/models/tanks/churchill_variants.glb

Same British build path as the Matilda II / Crusader (build_matilda2.py steps and uk_common.py: part types, British
paint scheme, Allied star, determinism, worn-edge rules, explicit-circle track loop, CHECK lines); both modules are
imported and used unchanged. What is Churchill-specific lives here:

- Running gear (`running_gear.bogies`): 11 bogies a side under the pannier, each with two small road wheels side by
  side (an outer pressed-steel disc lathe, an inner plain disc), the bogie carrier under the pannier, the swing link
  down to the axle and the coil spring behind it; the front idler (`wheels` lathes) and the rear sprocket (one toothed
  ring + hub). The track loop (`loop_circles`) runs round the whole pannier: front horn, top run on the pannier top,
  rear horn.
- Variants: a gun block may name its own `axis_z` (the trunnion height; the 95 mm howitzer sits lower in the recess
  than the 75 mm). Everything else as build_matilda2.build_variants.
- CHECK lines add the hull-end insets of the hit volume (ADR 0030) measured on the built hull silhouette.

The drawing wins (ADR 0017): ring, gun axis, trunnion and muzzle come from the spec's `blueprint`; the data file is only
compared. References, measurements and method: design/models/churchill/README.md.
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
import build_matilda2 as ukb  # noqa: E402


# ----------------------------------------------------------------------------------------------- running gear

def build_wheels(nodes, rg, side):
	"""WheelsL / WheelsR: idler lathe(s), the toothed rear sprocket and the 11 bogies (see module doc)."""
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	for w in rg.get("wheels", []):  # idler: lathe, profile [r, inwards from the outer face]
		for y in w["y"]:
			pz.lathe_x(wn, [tuple(p) for p in w["profile"]], side * w["x_out"], side, y, w["z"], w["segs"], w["paints"],
					   w.get("hub_paint", "steel_dark"), None)
	sp = rg["sprocket"]
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * i / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	for dx in sp["ring_x"]:
		pz.annulus_x(wn, outer, inner, side * dx, sp["ring_w"], sp["ring_paint"], inner_wall=False)
	pz.lathe_x(wn, [tuple(p) for p in sp["hub_profile"]], side * sp["hub_out"], side, sp["y"], sp["z"], sp["segs"],
			   sp["hub_paints"], "steel_dark", None)
	bg = rg["bogies"]
	ow, iw = bg["outer"], bg["inner"]
	pzz = bg["pannier_z"]
	for y, z in zip(bg["y"], bg["z"]):
		pz.lathe_x(wn, [tuple(p) for p in ow["profile"]], side * ow["x_out"], side, y, z, ow["segs"], ow["paints"],
				   ow.get("hub_paint", "steel_dark"), None)
		pz.lathe_x(wn, [tuple(p) for p in iw["profile"]], side * iw["x_out"], side, y, z, iw["segs"], iw["paints"],
				   iw["cap_paint"], None)
		ca = bg["carrier"]
		c = Vector((side * ca["c"][0], y + ca["c"][1], pzz - ca["size"][2] / 2 + ca["c"][2]))
		pz.obox(wn, c, ca["size"], (0, 0, 0), ca["paint"])
		lk = bg["link"]  # swing link from the carrier down to the axle (in front of the wheel centre, as drawn)
		a = Vector((side * lk["x"], y + lk["dy"], pzz - ca["size"][2] * 0.6))
		b = Vector((side * lk["x"], y, z))
		pz.cyl(wn, a, b, lk["r"], 6, lk["paint"], caps=False)
		spg = bg["spring"]  # coil spring behind the link (dark: it sits in the shadow of the pannier)
		z0 = max(spg["z0"], z + 0.16)
		pz.cyl(wn, (side * spg["x"], y + spg["dy"], z0), (side * spg["x"], y + spg["dy"], pzz - ca["size"][2]), spg["r"],
			   spg["segs"], spg["paint"], caps=False)
	return wn


def build_nodes(spec, ring, trun):
	"""ukb.build_nodes with the Churchill wheels (ukb's own module is not changed: its build_wheels is swapped for
	this call only)."""
	orig = ukb.build_wheels
	ukb.build_wheels = build_wheels
	try:
		return ukb.build_nodes(spec, ring, trun)
	finally:
		ukb.build_wheels = orig


# ----------------------------------------------------------------------------------------------- checks

def hull_insets(nodes, spec):
	"""Hit-volume insets (ADR 0030) from the hull + track silhouette in the side view: at each height, the most
	forward / rearward point of Hull and the tracks. Returns {front_y, rear_y, top_z, front(z), rear(z)}."""
	pts = []
	for nm in ("Hull", "TrackL", "TrackR"):
		pts += [(v.co.y, v.co.z) for v in nodes[nm].bm.verts]
	top = spec["blueprint"]["hull_roof_z"]
	half = spec["blueprint"]["hull_length"] / 2

	def extent(z0, z1, sgn):
		ys = [y for y, z in pts if z0 <= z <= z1]
		return (max(ys) if sgn > 0 else min(ys)) if ys else None
	rows = []
	for k in range(0, 18):
		z = 0.1 * k
		if z > top + 1e-6:
			break
		f, r = extent(z - 0.05, z + 0.05, 1), extent(z - 0.05, z + 0.05, -1)
		rows.append((round(z, 2), None if f is None else round(half - f, 3), None if r is None else round(half + r, 3)))
	return rows


def checks(spec, data, nodes, ring, problems):
	ukb.checks(spec, data, nodes, ring, problems)
	rows = hull_insets(nodes, spec)
	print("MEASURED hull-end insets from the +-%.2f box (z, front inset, rear inset; ADR 0030): %s" % (
		spec["blueprint"]["hull_length"] / 2, json.dumps(rows)))


# ----------------------------------------------------------------------------------------------- variants (ADR 0025)

def build_variants(args, spec, pal, mats, ring, trun):
	"""<id>_variants.glb: `Gun_<gun id>` (+ child `Muzzle_<gun id>`) for every gun of the tank, the base gun included
	(built by the same base step, so it equals the base glb's Gun). As build_matilda2.build_variants, plus a gun block's
	own `axis_z` (trunnion height; default the base gun axis)."""
	vs = uk.apply_scheme(bt.load_json(args.variants), uk.load_scheme())
	ids = spec["gun_ids"]
	nodes, meta = {}, {}
	for role, g in vs["guns"].items():
		if role.startswith("_"):
			continue
		gid = ids[role]
		block = spec["gun"] if g == "base" else g
		tr = Vector((ring.x, block.get("trunnion_y", spec["trunnion_y"]), block.get("axis_z", trun.z)))
		nm = "Gun_" + gid
		nodes[nm] = ukb.build_gun(nm, block, tr)
		muzzle_y = block["profile"][-1][0]
		ex = {"slot": "gun", "variant": gid, "attach": "Turret", "turret": "base"}
		if g == "base":
			ex["base"] = True
		meta[nm] = {"extras": ex, "loc": tr - ring, "muzzle": (0.0, muzzle_y - tr.y, 0.0)}
		print("GUN %s (%s) ring-to-muzzle %.3f trunnion_y %.3f axis_z %.3f" % (gid, role, muzzle_y - ring.y, tr.y, tr.z))
	role = {nm: "Gun" for nm in nodes}
	obs = uk.finalize_nodes(nodes, spec, pal, mats, role)
	for nm in sorted(obs):
		ob = obs[nm]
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
	ring, trun = ukb.frame_values(spec)
	if args.variants:
		return build_variants(args, spec, pal, mats, ring, trun)
	data = uk.load_data(spec, args.data)
	nodes, pitch = build_nodes(spec, ring, trun)
	problems = []
	checks(spec, data, nodes, ring, problems)
	ukb.report_problems(problems, args.strict)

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
	ty = ukb.bounds(obs["TrackL"], 1)
	print("MEASURED track y %.3f..%.3f (length over tracks %.3f)" % (ty[0], ty[1], ty[1] - ty[0]))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		uk.export_glb(args.out)


if __name__ == "__main__":
	main()
