"""Village kit r2, part village_houses: builds the four houses of specs/houses.json and their broken states, lays out
the one shared atlas UV and writes one glb per asset + manifest_part.json (headless Blender; geometry and UVs in pure
Python: houses.py, vk_parts.py and the world kit's geom.py / parts.py / atlas.py, imported read-only).

	blender -b --factory-startup -P assets/source/world/village/houses/build_houses.py -- \
		[--out assets/models/world/village] [--only vk_inn_landmark] [--no-export]

Per house <id>: <id>.glb (intact), <id>_broken_xn.glb (remnant strip at the -X gable end) and <id>_broken_xp.glb (the
mirror: remnant at +X, same UV islands, flipped winding). Root node <id> with glTF extras (kit contract v1), one child
`Body`, material `world_village_houses` (the Godot import maps it to assets/textures/world/village/houses/*.tres; the
atlas is baked by bake_houses.py from the same geometry: rerun the bake after any geometry change).
CHECK lines: every vertex inside the footprint box and <= height_m; broken: <= rh everywhere, <= 0.35 m outside the
remnant box, the standing ruin inside the remnant box; TRIS per glb against the budgets; free drive width >= 6.8 m.
Exit 1 on a failed check. Deterministic (prints the sha256 of each glb).
"""
import argparse
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "source", "world", "buildings"))
sys.path.insert(0, HERE)

import atlas  # noqa: E402
import houses  # noqa: E402
import anim_nodes as AN  # noqa: E402,I100  (../anim_nodes.py, put on sys.path by houses.py)
import vk_parts as V  # noqa: E402

sys.path.insert(0, os.path.join(REPO, "assets", "source", "tanks"))

TOL = 0.02
DEBRIS_MAX = 0.35
BUDGET = {"intact": 4000, "broken": 3000}
OUT = os.path.join(REPO, "assets", "models", "world", "village")
DIR_RES = "res://assets/models/world/village/"


def load_spec(path=None):
	with open(path or os.path.join(HERE, "specs", "houses.json")) as f:
		return json.load(f)


def prop_ids(spec):
	return [k for k in spec["props"] if not k.startswith("_")]


def remnant(p, side):
	"""Remnant box in local nominal coordinates (Blender x, y): centre, size, height."""
	fx, fy = p["footprint_m"]
	rd = p["rd"]
	cx = -fx / 2 + 0.15 + rd / 2
	if side == "xp":
		cx = -cx
	return {"center": [round(cx, 4), 0.0], "size": [rd, round(fy - 0.3, 4)], "height_m": p["rh"]}


def build_meshes(spec):
	"""[(asset id, kind, house id, Mesh)] in a fixed order; kind = intact | xn | xp. xp meshes mirror xn (shared UVs)."""
	out = []
	for pid in prop_ids(spec):
		p = spec["props"][pid]
		R = houses.roles(spec, p)
		body = AN.strip(houses.BUILDERS[p["builder"]](spec, p))  # extras (shell, trusses) ride along, not laid out
		body.name = "Body"
		out.append((pid, "intact", pid, body))
		xn = houses.ruin(spec, p, R)
		xn.name = "Body"
		out.append((pid + "_broken_xn", "xn", pid, xn))
	for pid in prop_ids(spec):
		src = next(m for a, k, h, m in out if k == "xn" and h == pid)
		out.append((pid + "_broken_xp", "xp", pid, V.mirror_x(src, "Body")))
	return out


def check(spec, built):
	ok = True
	for aid, kind, pid, m in built:
		p = spec["props"][pid]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		lo, hi = m.bounds()
		inside = (lo[0] >= -fx / 2 - TOL and hi[0] <= fx / 2 + TOL and lo[1] >= -fy / 2 - TOL and hi[1] <= fy / 2 + TOL
				  and lo[2] >= -TOL and hi[2] <= H + TOL)
		fill = ((hi[0] - lo[0]) / fx, (hi[1] - lo[1]) / fy, hi[2] / H)
		line = ("CHECK %s footprint %.2f x %.2f h %.2f | mesh x [%.3f, %.3f] y [%.3f, %.3f] z [%.3f, %.3f] | fill %.2f %.2f %.2f"
				% (aid, fx, fy, H, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], fill[0], fill[1], fill[2]))
		good = inside
		tris = getattr(m, "full", m).tris()
		budget = BUDGET["intact" if kind == "intact" else "broken"]
		if kind != "intact":
			rb = remnant(p, kind)
			rx0 = rb["center"][0] - rb["size"][0] / 2
			rx1 = rb["center"][0] + rb["size"][0] / 2
			ry = rb["size"][1] / 2
			rh = rb["height_m"]
			z_out = max((v[2] for v in m.verts if v[0] < rx0 - TOL or v[0] > rx1 + TOL), default=0.0)
			z_rem = max((v[2] for v in m.verts if rx0 - TOL <= v[0] <= rx1 + TOL), default=0.0)
			y_rem = max((abs(v[1]) for v in m.verts if v[2] > DEBRIS_MAX + TOL), default=0.0)
			drive = fx - rb["size"][0] - 0.3
			good = good and hi[2] <= rh + TOL and z_out <= DEBRIS_MAX + TOL and y_rem <= ry + TOL and drive >= 6.8 - 1e-6
			line += (" | remnant x [%.2f, %.2f] |y| <= %.2f h %.2f: standing max z %.2f (fill %.2f), tall parts |y| max %.2f,"
					 " outside max z %.2f (<= %.2f), drive %.2f m" % (rx0, rx1, ry, rh, z_rem, z_rem / rh, y_rem, z_out,
																	 DEBRIS_MAX, drive))
		print(line + (" ok" if good else " FAIL"))
		print("TRIS %s %d (budget %d) %s" % (aid, tris, budget, "ok" if tris <= budget else "OVER"))
		ok = ok and good and tris <= budget
	return ok


def layout(spec, built):
	"""Atlas over the intact and xn meshes; xp reuses its xn islands (faces in the same order, corners reversed)."""
	a = spec["atlas"]
	sw = {k: v.get("density", 1.0) for k, v in spec["surfaces"].items() if not k.startswith("_")}
	nb = a.get("node_density", {}).get("broken", 1.0)
	src = [(i, b) for i, b in enumerate(built) if b[1] != "xp"]

	def weight(mi, surf):
		return sw.get(surf, 1.0) * (nb if src[mi][1][1] == "xn" else 1.0)

	d, uv_s, tile_s, n_isl = atlas.layout([b[3] for _, b in src], a["size_px"], a["pad_px"], a["max_angle_deg"],
										  weight=weight)
	print("ATLAS %d islands, density %.2f px/m at %d px" % (n_isl, d, a["size_px"]))
	uv = [None] * len(built)
	tile = [None] * len(built)
	for j, (i, b) in enumerate(src):
		uv[i], tile[i] = uv_s[j], tile_s[j]
	for i, (aid, kind, pid, m) in enumerate(built):
		if kind == "xp":
			k = next(j for j, b in enumerate(built) if b[1] == "xn" and b[2] == pid)
			uv[i] = [list(reversed(f)) for f in uv[k]]
			tile[i] = [list(reversed(f)) for f in tile[k]]
	return d, uv, tile


def extras(spec, aid, kind, pid, m):
	p = spec["props"][pid]
	e = {
		"prop_id": aid,
		"fit": "stretch",
		"footprint_m": [float(p["footprint_m"][0]), float(p["footprint_m"][1])],
		"height_m": float(p["height_m"]),
		"blocks": "high",
		"tris": getattr(m, "full", m).tris(),
		"kit": "village_r2",
		"part": "village_houses",
		"front_axis": "+Z",
		"origin": "footprint_center_ground",
		"units": "metres",
	}
	if kind == "intact":
		e["broken"] = {"xn": pid + "_broken_xn", "xp": pid + "_broken_xp"}
		e["remnant_box"] = {s: remnant(p, s) for s in ("xn", "xp")}
		if getattr(m, "fin", None):
			e["anim_nodes"] = sorted(AN.anim_manifest(m.fin).keys())
	else:
		e["variant"] = "broken"
		e["broken_of"] = pid
		e["remnant_side"] = kind
		e["remnant_box"] = remnant(p, kind)
		e["blocks"] = "remnant"
	return e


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
	from export_clean import foreign_props_stripped
	os.makedirs(out_dir, exist_ok=True)
	shas = {}
	for i, (aid, kind, pid, m) in enumerate(built):
		if only and pid not in only and aid not in only:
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
		root = bpy.data.objects.new(aid, None)
		bpy.context.scene.collection.objects.link(root)
		for k, v in extras(spec, aid, kind, pid, m).items():
			root[k] = v
		if getattr(m, "fin", None):  # Body + roof_* / beam_* nodes
			AN.export_nodes(bpy, root, m.fin, mat)
		else:
			ob = to_object(bpy, "Body", m, uv[i], materials=[mat])
			ob.parent = root
		path = os.path.join(out_dir, aid + ".glb")
		props_ = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
		kw = dict(filepath=path, export_format="GLB", use_selection=False, export_apply=False, export_yup=True,
				  export_extras=True, export_cameras=False, export_lights=False, export_animations=False,
				  export_materials="EXPORT", export_texcoords=True, export_normals=True, export_vertex_color="NONE",
				  export_all_vertex_colors=False, export_tangents=False)
		with foreign_props_stripped():
			bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props_})
		shas[aid] = hashlib.sha256(open(path, "rb").read()).hexdigest()
		print("WROTE %s sha256 %s" % (path, shas[aid][:16]))
	return shas


def manifest(spec, built):
	items = []
	for pid in prop_ids(spec):
		p = spec["props"][pid]
		m = next(b[3] for b in built if b[0] == pid)
		mb = {k: next(b[3] for b in built if b[0] == pid + "_broken_" + k) for k in ("xn", "xp")}
		rem = {}
		for s in ("xn", "xp"):
			r = remnant(p, s)
			rem[s] = {"center": r["center"], "size": r["size"], "height_m": r["height_m"]}
		look = "inn" if p["builder"] == "inn" else "house"
		items.append({
			"id": pid, "glb": DIR_RES + pid + ".glb", "part": "houses", "fit": "stretch",
			"footprint_m": p["footprint_m"], "height_m": p["height_m"], "blocks": "high", "segment_m": None,
			"front_axis": "+Z", "breakable": "house",
			"broken": {"xn": pid + "_broken_xn", "xp": pid + "_broken_xp"},
			"remnant_box": rem, "tris": getattr(m, "full", m).tris(), "tris_broken": mb["xn"].tris(),
			"anim_nodes": AN.anim_manifest(m.fin) if getattr(m, "fin", None) else {},
			"free_drive_m": round(p["footprint_m"][0] - p["rd"] - 0.3, 3),
			"look_suggested": ("prop forced on one obstacle per village (the landmark: 'prop': '%s')" % pid) if look == "inn"
			else "house (variant of the look 'house' with the other vk_house_*)",
			"kit_props_entry": {"fair": True, "shadows": True, "range_m": 0},
			"notes": p["_doc"],
		})
	return {"part": "houses", "contract_version": 1, "assets": items}


def attach_nodes(built, uv):
	"""Intact houses: full mesh (with the hidden extras, UVs borrowed from the part's atlas), node tags, pivots."""
	src = [i for i, b in enumerate(built) if b[1] != "xp"]
	rects = AN.donor_rects([built[i][3] for i in src], [uv[i] for i in src])
	for i, (aid, kind, pid, m) in enumerate(built):
		if kind == "intact":
			m.fin = AN.finalize(m, uv[i], rects, {})


def parse_args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--spec", default=os.path.join(HERE, "specs", "houses.json"))
	ap.add_argument("--out", default=OUT)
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
	with open(os.path.join(HERE, "manifest_part.json"), "w") as f:
		json.dump(manifest(spec, built), f, indent=1, ensure_ascii=False)
		f.write("\n")
	if not ok:
		print("BUILD FAILED: a check failed (see CHECK / TRIS lines)")
		sys.exit(1)


if __name__ == "__main__":
	main()
