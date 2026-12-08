"""World kit, buildings part: builds every prop of specs/buildings.json, lays out the one shared atlas UV and writes
one glb per prop (headless Blender; geometry and UVs in pure Python: geom.py, parts.py, props.py, atlas.py).

	blender -b --factory-startup -P assets/source/world/buildings/build_buildings.py -- \
		[--spec assets/source/world/buildings/specs/buildings.json] [--out assets/models/world] [--only house_a,hq]

Writes <out>/<id>.glb: a root node <id> (glTF extras: prop_id, fit, footprint_m, height_m, blocks, tris, ...) with
the mesh children Body (+ TeamMarker, hidden-on-import Wreck for hq / depot). Materials: world_buildings (team parts:
world_buildings_team), no images: the Godot import maps them to assets/textures/world/buildings/*.tres; the atlas is
baked by bake_buildings.py from the same geometry (rerun the bake after any geometry change: the UVs move).
Prints CHECK lines (every vertex inside the footprint box and <= height_m, 2 cm) and TRIS per node; exit 1 on a failed
check. Deterministic: two runs give byte-identical glbs.
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, HERE)

import atlas  # noqa: E402
import props  # noqa: E402
sys.path.insert(0, os.path.join(REPO, "assets", "source", "tanks"))
from export_clean import foreign_props_stripped  # noqa: E402

TOL = 0.02
NODE_ORDER = ("Body", "TeamMarker", "Wreck")


def load_spec(path=None):
	with open(path or os.path.join(HERE, "specs", "buildings.json")) as f:
		return json.load(f)


def prop_ids(spec):
	return [k for k in spec["props"] if not k.startswith("_")]


def build_meshes(spec, ids=None):
	"""Returns [(prop_id, node_name, Mesh)] in a fixed order, all props of the spec (the atlas needs all)."""
	out = []
	for pid in prop_ids(spec):
		p = spec["props"][pid]
		nodes = props.BUILDERS[p["builder"]](spec, p)
		for n in NODE_ORDER:
			if n in nodes:
				nodes[n].name = n
				out.append((pid, n, nodes[n]))
	return out


def check(spec, built):
	ok = True
	for pid in prop_ids(spec):
		p = spec["props"][pid]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		lo = [1e9] * 3
		hi = [-1e9] * 3
		tris = {}
		for q, n, m in built:
			if q != pid:
				continue
			b = m.bounds()
			tris[n] = m.tris()
			for i in range(3):
				lo[i] = min(lo[i], b[0][i])
				hi[i] = max(hi[i], b[1][i])
		inside = (lo[0] >= -fx / 2 - TOL and hi[0] <= fx / 2 + TOL and lo[1] >= -fy / 2 - TOL and hi[1] <= fy / 2 + TOL
				  and lo[2] >= -TOL and hi[2] <= H + TOL)
		fill = ((hi[0] - lo[0]) / fx, (hi[1] - lo[1]) / fy, hi[2] / H)
		print("CHECK %s footprint %.2f x %.2f h %.2f | mesh x [%.3f, %.3f] y [%.3f, %.3f] z [%.3f, %.3f] | fill %.2f %.2f %.2f %s"
			  % (pid, fx, fy, H, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], fill[0], fill[1], fill[2],
				 "ok" if inside else "FAIL"))
		live = tris.get("Body", 0) + tris.get("TeamMarker", 0)
		print("TRIS %s live=%d %s" % (pid, live, " ".join("%s=%d" % (k, tris[k]) for k in NODE_ORDER if k in tris)))
		ok = ok and inside
	return ok


def layout(spec, built):
	a = spec["atlas"]
	sw = {k: v.get("density", 1.0) for k, v in spec["surfaces"].items() if not k.startswith("_")}
	nw = a.get("node_density", {})

	def weight(mi, surf):
		return sw.get(surf, 1.0) * nw.get(built[mi][1], 1.0)

	d, uv, tile, n_isl = atlas.layout([m for _, _, m in built], a["size_px"], a["pad_px"], a["max_angle_deg"],
									  weight=weight)
	print("ATLAS %d islands, density %.2f px/m at %d px" % (n_isl, d, a["size_px"]))
	return d, uv, tile


def extras(spec, pid, built):
	p = spec["props"][pid]
	tris = {n: m.tris() for q, n, m in built if q == pid}
	e = {
		"prop_id": pid,
		"fit": "stretch",
		"footprint_m": [float(p["footprint_m"][0]), float(p["footprint_m"][1])],
		"height_m": float(p["height_m"]),
		"blocks": "high",
		"tris": tris.get("Body", 0) + tris.get("TeamMarker", 0),
		"kit": "world_buildings",
		"front_axis": "-Z",
		"origin": "footprint_center_ground",
		"units": "metres",
	}
	if "Wreck" in tris:
		e["tris_wreck"] = tris["Wreck"]
		e["wreck_policy"] = "Wreck hidden on import (import_buildings.gd); live = Body + TeamMarker XOR Wreck"
	return e


# ---------------------------------------------------------------------------------------------------- Blender side
def to_object(bpy, name, mesh, uv_atlas, uv_tile=None, materials=None, surf_index=None):
	me = bpy.data.meshes.new(name)
	me.from_pydata([tuple(v) for v in mesh.verts], [], [list(f) for f in mesh.faces])
	me.update(calc_edges=True)
	ua = me.uv_layers.new(name="atlas")
	data = []
	for f in uv_atlas:
		data.extend(f)
	ua.data.foreach_set("uv", [c for uv in data for c in uv])
	if uv_tile is not None:
		ut = me.uv_layers.new(name="tile")
		data = []
		for f in uv_tile:
			data.extend(f)
		ut.data.foreach_set("uv", [c for uv in data for c in uv])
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


def export_mat(bpy, name, rgb):
	mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
	mat.use_nodes = True
	bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
	bsdf.inputs["Roughness"].default_value = 0.9
	mat.use_backface_culling = True
	return mat


def clear(bpy):
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob, do_unlink=True)
	for me in list(bpy.data.meshes):
		bpy.data.meshes.remove(me)


def export_all(spec, built, uv, out_dir, only=None):
	import bpy
	a = spec["atlas"]
	os.makedirs(out_dir, exist_ok=True)
	for pid in prop_ids(spec):
		if only and pid not in only:
			continue
		clear(bpy)
		mat = export_mat(bpy, a["material"], (0.55, 0.5, 0.45))
		tmat = export_mat(bpy, a["team_material"], (0.85, 0.85, 0.82))
		root = bpy.data.objects.new(pid, None)
		bpy.context.scene.collection.objects.link(root)
		for k, v in extras(spec, pid, built).items():
			root[k] = v
		for i, (q, n, m) in enumerate(built):
			if q != pid:
				continue
			ob = to_object(bpy, n, m, uv[i], materials=[tmat if n == "TeamMarker" else mat])
			ob.parent = root
			if n == "Wreck":
				ob["variant"] = "wreck"
				ob["default_visible"] = False
		path = os.path.join(out_dir, pid + ".glb")
		props_ = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
		kw = dict(filepath=path, export_format="GLB", use_selection=False, export_apply=False, export_yup=True,
				  export_extras=True, export_cameras=False, export_lights=False, export_animations=False,
				  export_materials="EXPORT", export_texcoords=True, export_normals=True, export_vertex_color="NONE",
				  export_all_vertex_colors=False, export_tangents=False)
		with foreign_props_stripped():  # B327: no mcp-for-blender props in the glb
			bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props_})
		print("WROTE", path)


def parse_args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--spec", default=os.path.join(HERE, "specs", "buildings.json"))
	ap.add_argument("--out", default=os.path.join(REPO, "assets", "models", "world"))
	ap.add_argument("--only", default="")
	ap.add_argument("--no-export", action="store_true")
	return ap.parse_args(argv)


def main():
	args = parse_args()
	spec = load_spec(args.spec)
	built = build_meshes(spec)
	ok = check(spec, built)
	d, uv, tile = layout(spec, built)
	if not args.no_export:
		export_all(spec, built, uv, args.out, [s for s in args.only.split(",") if s] or None)
	if not ok:
		print("BUILD FAILED: a prop leaves its footprint box")
		sys.exit(1)


if __name__ == "__main__":
	main()
