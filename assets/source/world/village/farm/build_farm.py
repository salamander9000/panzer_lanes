"""Village kit r2, part village_farm: builds every prop of specs/farm.json (intact + broken states), lays out the one
shared atlas UV and writes one glb per id, plus manifest_part.json (headless Blender; geometry and UVs in pure Python:
farm_geo.py, farm_props.py and the buildings kit's geom.py / parts.py / atlas.py, read-only).

	blender -b --factory-startup -P assets/source/world/village/farm/build_farm.py -- [--out assets/models/world/village]
		[--only vk_barn_stone] [--no-export]

Writes <out>/<id>.glb (root node <id> with glTF extras, child mesh Body, material world_village_farm, no images: the
Godot import maps it to assets/textures/world/village/farm/world_village_farm.tres). Breakable barns also get
<id>_broken_xn.glb (remnant strip at the -X gable end) and <id>_broken_xp.glb (its mirror; it shares the xn UVs).
CHECK lines: every vertex inside the nominal footprint box and <= height_m (2 cm); broken states: everything outside
the remnant box <= 0.35 m and everything inside <= rh (edges sampled). TRIS per glb. Exit 1 on a failed check.
Deterministic: two runs give byte-identical glbs.
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
sys.path.insert(0, HERE)

import farm_geo  # noqa: E402,F401  (puts the buildings kit on sys.path)
import atlas  # noqa: E402
import farm_props  # noqa: E402
import anim_nodes as AN  # noqa: E402,I100  (../anim_nodes.py, put on sys.path by farm_props.py)
from farm_geo import mirror_x  # noqa: E402

TOL = 0.02
DEBRIS_H = 0.35
PART = "farm"
GLB_DIR = "res://assets/models/world/village/"
BUDGET = {"intact": 4000, "broken": 3000}


def load_spec(path=None):
	with open(path or os.path.join(HERE, "specs", "farm.json")) as f:
		return json.load(f)


def prop_ids(spec):
	return [k for k in spec["props"] if not k.startswith("_")]


def remnant(p, side):
	"""Remnant box in Blender local coordinates: (x0, x1, y0, y1, rh) for side -1 (xn) / +1 (xp)."""
	fx, fy = p["footprint_m"]
	rd, rh = p["breakable"]["rd"], p["breakable"]["rh"]
	x0, x1 = (-fx / 2 + 0.15, -fx / 2 + 0.15 + rd) if side < 0 else (fx / 2 - 0.15 - rd, fx / 2 - 0.15)
	return x0, x1, -fy / 2 + 0.15, fy / 2 - 0.15, rh


def build_meshes(spec):
	"""[{gid, pid, state, side, mesh, src}] in a fixed order; src = index of the mesh whose UVs a mirror copy shares."""
	out = []
	for pid in prop_ids(spec):
		p = spec["props"][pid]
		m = AN.strip(farm_props.BUILDERS[p["builder"]](spec, p)["Body"])  # extras ride along, not laid out
		m.name = "Body"
		out.append({"gid": pid, "pid": pid, "state": "intact", "side": 0, "mesh": m, "src": None})
		if p.get("breakable"):
			b = farm_props.BUILDERS[p["builder"] + "_broken"](spec, p)["Body"]
			b.name = "Body"
			i = len(out)
			out.append({"gid": pid + "_broken_xn", "pid": pid, "state": "broken", "side": -1, "mesh": b, "src": None})
			out.append({"gid": pid + "_broken_xp", "pid": pid, "state": "broken", "side": 1, "mesh": mirror_x(b, "Body"),
						"src": i})
	return out


def check(spec, built):
	ok = True
	for e in built:
		p = spec["props"][e["pid"]]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		m = e["mesh"]
		lo, hi = m.bounds()
		inside = (lo[0] >= -fx / 2 - TOL and hi[0] <= fx / 2 + TOL and lo[1] >= -fy / 2 - TOL and hi[1] <= fy / 2 + TOL
				  and lo[2] >= -TOL and hi[2] <= H + TOL)
		fill = ((hi[0] - lo[0]) / fx, (hi[1] - lo[1]) / fy, hi[2] / H)
		extra = ""
		zone_ok = True
		if e["state"] == "broken":
			x0, x1, y0, y1, rh = remnant(p, e["side"])
			worst_out, worst_in = 0.0, 0.0
			for f in m.faces:
				pts = [m.verts[i] for i in f]
				for k in range(len(pts)):
					a, b = pts[k], pts[(k + 1) % len(pts)]
					for t in (0.0, 0.25, 0.5, 0.75):
						q = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)
						if x0 - 1e-6 <= q[0] <= x1 + 1e-6:
							worst_in = max(worst_in, q[2])
						else:
							worst_out = max(worst_out, q[2])
			zone_ok = worst_out <= DEBRIS_H + 1e-3 and worst_in <= rh + TOL
			extra = " | remnant x [%.2f, %.2f] max z %.2f (rh %.2f) | outside max z %.2f (<= %.2f) %s" % (
				x0, x1, worst_in, rh, worst_out, DEBRIS_H, "ok" if zone_ok else "FAIL")
		budget = BUDGET[e["state"]]
		tris = getattr(m, "full", m).tris()
		tris_ok = tris <= budget
		print("CHECK %s footprint %.2f x %.2f h %.2f | mesh x [%.3f, %.3f] y [%.3f, %.3f] z [%.3f, %.3f] | fill %.2f %.2f %.2f %s%s"
			  % (e["gid"], fx, fy, H, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], fill[0], fill[1], fill[2],
				 "ok" if inside else "FAIL", extra))
		print("TRIS %s %d (budget %d) %s" % (e["gid"], tris, budget, "ok" if tris_ok else "OVER"))
		ok = ok and inside and zone_ok and tris_ok
	return ok


def layout(spec, built):
	a = spec["atlas"]
	sw = {k: v.get("density", 1.0) for k, v in spec["surfaces"].items() if not k.startswith("_")}
	srcs = [e for e in built if e["src"] is None]

	def weight(mi, surf):
		return sw.get(surf, 1.0) * (a.get("broken_density", 1.0) if srcs[mi]["state"] == "broken" else 1.0)

	d, uv, tile, n_isl = atlas.layout([e["mesh"] for e in srcs], a["size_px"], a["pad_px"], a["max_angle_deg"],
									  weight=weight)
	print("ATLAS %d islands, density %.2f px/m at %d px (broken x%.2f)" % (n_isl, d, a["size_px"],
																		   a.get("broken_density", 1.0)))
	# map back: every built entry gets its uv / tile lists; mirror copies share (reversed per face)
	idx = {id(e): i for i, e in enumerate(srcs)}
	uv_all, tile_all = [], []
	for e in built:
		if e["src"] is None:
			i = idx[id(e)]
			uv_all.append(uv[i])
			tile_all.append(tile[i])
		else:
			s = built[e["src"]]
			i = idx[id(s)]
			uv_all.append([list(reversed(f)) for f in uv[i]])
			tile_all.append([list(reversed(f)) for f in tile[i]])
	return d, uv_all, tile_all


def remnant_box_godot(p, side):
	x0, x1, y0, y1, rh = remnant(p, side)
	return {"center": [round((x0 + x1) / 2, 4), 0.0], "size": [round(x1 - x0, 4), round(y1 - y0, 4)], "height_m": rh}


def extras(spec, e):
	p = spec["props"][e["pid"]]
	ex = {
		"prop_id": e["gid"],
		"fit": "stretch",
		"footprint_m": [float(p["footprint_m"][0]), float(p["footprint_m"][1])],
		"height_m": float(p["height_m"]),
		"blocks": "high" if e["state"] == "intact" else "remnant",
		"tris": getattr(e["mesh"], "full", e["mesh"]).tris(),
		"kit": "village_r2",
		"part": "village_farm",
		"front_axis": "+Z",
		"origin": "footprint_center_ground",
		"units": "metres",
	}
	if p.get("breakable"):
		if e["state"] == "intact":
			ex["broken"] = {"xn": e["pid"] + "_broken_xn", "xp": e["pid"] + "_broken_xp"}
			ex["remnant_box"] = {"xn": remnant_box_godot(p, -1), "xp": remnant_box_godot(p, 1)}
			if getattr(e["mesh"], "fin", None):
				ex["anim_nodes"] = sorted(AN.anim_manifest(e["mesh"].fin).keys())
		else:
			k = "xn" if e["side"] < 0 else "xp"
			ex["state"] = "broken"
			ex["broken_of"] = e["pid"]
			ex["remnant_side"] = k
			ex["remnant_box"] = remnant_box_godot(p, e["side"])
	return ex


# ---------------------------------------------------------------------------------------------------- Blender side
def to_object(bpy, name, mesh, uv_atlas, uv_tile=None, materials=None, surf_index=None):
	me = bpy.data.meshes.new(name)
	me.from_pydata([tuple(v) for v in mesh.verts], [], [list(f) for f in mesh.faces])
	me.update(calc_edges=True)
	ua = me.uv_layers.new(name="atlas")
	ua.data.foreach_set("uv", [c for f in uv_atlas for uv in f for c in uv])
	if uv_tile is not None:
		ut = me.uv_layers.new(name="tile")
		ut.data.foreach_set("uv", [c for f in uv_tile for uv in f for c in uv])
	me.uv_layers.active_index = 0
	ua.active_render = True
	for poly in me.polygons:
		poly.use_smooth = False
	if materials:
		for mat in materials:
			me.materials.append(mat)
		if surf_index is not None:
			me.polygons.foreach_set("material_index", [surf_index[s] for s in mesh.surfs])
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	return ob


def export_all(spec, built, uv, out_dir, only=None):
	import bpy
	sys.path.insert(0, os.path.join(REPO, "assets", "source", "tanks"))
	from export_clean import foreign_props_stripped
	os.makedirs(out_dir, exist_ok=True)
	for i, e in enumerate(built):
		if only and e["pid"] not in only and e["gid"] not in only:
			continue
		for ob in list(bpy.data.objects):
			bpy.data.objects.remove(ob, do_unlink=True)
		for me in list(bpy.data.meshes):
			bpy.data.meshes.remove(me)
		mat = bpy.data.materials.get(spec["atlas"]["material"]) or bpy.data.materials.new(spec["atlas"]["material"])
		mat.use_nodes = True
		bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
		bsdf.inputs["Base Color"].default_value = (0.55, 0.5, 0.45, 1.0)
		bsdf.inputs["Roughness"].default_value = 0.9
		mat.use_backface_culling = True
		root = bpy.data.objects.new(e["gid"], None)
		bpy.context.scene.collection.objects.link(root)
		for k, v in extras(spec, e).items():
			root[k] = v
		if getattr(e["mesh"], "fin", None):  # Body + roof_* / beam_* nodes
			AN.export_nodes(bpy, root, e["mesh"].fin, mat)
		else:
			ob = to_object(bpy, "Body", e["mesh"], uv[i], materials=[mat])
			ob.parent = root
		path = os.path.join(out_dir, e["gid"] + ".glb")
		props_ = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
		kw = dict(filepath=path, export_format="GLB", use_selection=False, export_apply=False, export_yup=True,
				  export_extras=True, export_cameras=False, export_lights=False, export_animations=False,
				  export_materials="EXPORT", export_texcoords=True, export_normals=True, export_vertex_color="NONE",
				  export_all_vertex_colors=False, export_tangents=False)
		with foreign_props_stripped():
			bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props_})
		print("WROTE", path)


def manifest(spec, built):
	looks = {"barn": "look 'barn' variant (with vk_barn_stone / vk_barn_timber / vk_barn_halftimber)",
			 "vk_lean_to": "solid 'high' obstacle (look barn narrow or prop) or decoration beside a barn",
			 "vk_outbuilding": "solid 'high' obstacle (look barn variant or prop) or decoration beside a barn"}
	tris = {e["gid"]: getattr(e["mesh"], "full", e["mesh"]).tris() for e in built}
	assets = []
	for pid in prop_ids(spec):
		p = spec["props"][pid]
		br = p.get("breakable")
		a = {
			"id": pid,
			"glb": GLB_DIR + pid + ".glb",
			"part": PART,
			"fit": "stretch",
			"footprint_m": p["footprint_m"],
			"height_m": p["height_m"],
			"blocks": "high",
			"front_axis": "+Z",
			"breakable": "house" if br else None,
			"broken": {"xn": pid + "_broken_xn", "xp": pid + "_broken_xp"} if br else None,
		}
		if br:
			a["remnant_box"] = {"xn": remnant_box_godot(p, -1), "xp": remnant_box_godot(p, 1)}
			a["free_drive_width_m"] = round(p["footprint_m"][0] - br["rd"] - 0.3, 3)
			a["tris_broken"] = {"xn": tris[pid + "_broken_xn"], "xp": tris[pid + "_broken_xp"]}
			m0 = next(e["mesh"] for e in built if e["gid"] == pid)
			a["anim_nodes"] = AN.anim_manifest(m0.fin) if getattr(m0, "fin", None) else {}
		a["tris"] = tris[pid]
		a["look_suggested"] = looks.get(pid, looks["barn"])
		a["kit_props_entry"] = {"fair": True, "shadows": True, "range_m": 0}
		a["notes"] = p.get("_doc", "")
		assets.append(a)
	path = os.path.join(HERE, "manifest_part.json")
	with open(path, "w") as f:
		json.dump({"part": PART, "contract_version": 1, "assets": assets}, f, indent=2)
		f.write("\n")
	print("WROTE", path)


def attach_nodes(built, uv):
	"""Intact breakable barns: full mesh (hidden extras with UVs borrowed from the part's atlas), node tags, pivots."""
	src = [i for i, e in enumerate(built) if e["src"] is None]
	rects = AN.donor_rects([built[i]["mesh"] for i in src], [uv[i] for i in src])
	for i, e in enumerate(built):
		if e["state"] == "intact" and getattr(e["mesh"], "full", None) is not None:
			e["mesh"].fin = AN.finalize(e["mesh"], uv[i], rects, {})


def parse_args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--spec", default=os.path.join(HERE, "specs", "farm.json"))
	ap.add_argument("--out", default=os.path.join(REPO, "assets", "models", "world", "village"))
	ap.add_argument("--only", default="")
	ap.add_argument("--no-export", action="store_true")
	return ap.parse_args(argv)


def main():
	args = parse_args()
	spec = load_spec(args.spec)
	built = build_meshes(spec)
	d, uv, tile = layout(spec, built)
	attach_nodes(built, uv)
	ok = check(spec, built)
	if not args.no_export:
		export_all(spec, built, uv, args.out, [s for s in args.only.split(",") if s] or None)
		manifest(spec, built)
	if not ok:
		print("BUILD FAILED: a check failed")
		sys.exit(1)


if __name__ == "__main__":
	main()
