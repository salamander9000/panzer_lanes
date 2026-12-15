"""Town kit (vt_, lanes_03 central town): builds the props of specs/<part>.json (parts church, buildings, props), their
broken states, lays out one shared atlas UV per part and writes one glb per asset + manifest_part.json (headless
Blender; geometry and UVs in pure Python: town_*.py, the village houses' houses.py / vk_parts.py and the world kit's
geom.py / parts.py / atlas.py, all imported read-only).

	blender -b --factory-startup -P assets/source/world/town/build_town.py -- \\
		[--part church,buildings,props] [--out assets/models/world/town] [--no-export]

Per breakable building <id>: <id>.glb (intact), <id>_broken_xn.glb (remnant at the -X end) and <id>_broken_xp.glb (the
mirror of xn, or its own ruin for the church). Root node <id> with glTF extras (village kit contract v1 + kit town),
children: Body and, on intact buildings, one node per roof slope / spire / lantern (roof_*) and per attic truss or
lean-to post (beam_*), each with its origin at its hinge and extras {anim, hinge_axis, inward}. One material per part
(world_town_<part>, mapped by the Godot import to assets/textures/world/town/<part>/world_town_<part>.tres).
CHECK lines: every vertex inside the footprint box and <= height_m; broken: <= rh, <= 0.35 m outside the remnant box,
tall parts inside it, free drive width; TRIS per glb against the spec budgets. Exit 1 on a failed check.
Deterministic (prints the sha256 of each glb).
"""
import argparse
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "source", "world", "buildings"))
sys.path.insert(0, os.path.join(REPO, "assets", "source", "world", "village", "houses"))
sys.path.insert(0, HERE)

import atlas  # noqa: E402
import town_buildings as TB  # noqa: E402
import town_lib as TL  # noqa: E402
import town_props as TP  # noqa: E402
import town_ruins as TR  # noqa: E402
import vk_parts as V  # noqa: E402

sys.path.insert(0, os.path.join(REPO, "assets", "source", "tanks"))

PARTS = ["church", "buildings", "props"]
TOL = 0.02
DEBRIS_MAX = 0.35
DRIVE_MIN = 6.2
OUT = os.path.join(REPO, "assets", "models", "world", "town")
DIR_RES = "res://assets/models/world/town/"
PART = "church"  # the part load_spec() reads by default (bake / render scripts set it)


def load_spec(part=None):
	with open(os.path.join(HERE, "specs", (part or PART) + ".json")) as f:
		return json.load(f)


def prop_ids(spec):
	return [k for k in spec["props"] if not k.startswith("_")]


def breakable(p):
	return "rd" in p or "rd_xn" in p


def rdh(p, side):
	return (p.get("rd_" + side, p.get("rd")), p.get("rh_" + side, p.get("rh")))


def remnant(p, side):
	"""Remnant box in local nominal coordinates (Blender x, y): centre, size, height."""
	fx, fy = p["footprint_m"]
	rd, rh = rdh(p, side)
	cx = -fx / 2 + 0.15 + rd / 2
	if side == "xp":
		cx = -cx
	return {"center": [round(cx, 4), 0.0], "size": [rd, round(fy - 0.3, 4)], "height_m": rh}


def build_meshes(spec):
	"""[(asset id, kind, prop id, Mesh)] in a fixed order; kind = intact | xn | xp (mirror of xn, shared UVs) |
	xpc (own +X ruin)."""
	out = []
	for pid in prop_ids(spec):
		p = spec["props"][pid]
		b = p["builder"]
		if b in TB.BUILDERS:
			R = TB.roles(spec, p)
			body = TB.BUILDERS[b](spec, p)
			out.append((pid, "intact", pid, body))
			if b in TR.RUINS:
				fxn, fxp = TR.RUINS[b]
				out.append((pid + "_broken_xn", "xn", pid, fxn(spec, p, R)))
				out.append((pid + "_broken_xp", "xpc", pid, fxp(spec, p, R)))
			else:
				out.append((pid + "_broken_xn", "xn", pid, TR.rect_ruin(spec, p, R)))
		else:
			out.append((pid, "intact", pid, TP.BUILDERS[b](spec, p)))
	for pid in prop_ids(spec):
		src = next((m for a, k, h, m in out if k == "xn" and h == pid), None)
		if src is not None and not any(k == "xpc" and h == pid for a, k, h, m in out):
			out.append((pid + "_broken_xp", "xp", pid, V.mirror_x(src, "Body")))
	for a, k, h, m in out:
		m.name = "Body"
	return out


def check(spec, built):
	ok = True
	for aid, kind, pid, m in built:
		p = spec["props"][pid]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		bx = p.get("check_box", [-fx / 2, fx / 2, -fy / 2, fy / 2])
		lo, hi = m.bounds()
		inside = (lo[0] >= bx[0] - TOL and hi[0] <= bx[1] + TOL and lo[1] >= bx[2] - TOL and hi[1] <= bx[3] + TOL
				  and lo[2] >= -TOL and hi[2] <= H + TOL)
		fill = ((hi[0] - lo[0]) / fx, (hi[1] - lo[1]) / fy, hi[2] / H)
		line = ("CHECK %s footprint %.2f x %.2f h %.2f | mesh x [%.3f, %.3f] y [%.3f, %.3f] z [%.3f, %.3f] | fill %.2f %.2f %.2f"
				% (aid, fx, fy, H, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], fill[0], fill[1], fill[2]))
		good = inside
		tris = m.tris()
		bud = p.get("budget", [4000, 3000])
		budget = bud[0] if kind == "intact" else bud[1]
		if kind != "intact":
			side = "xn" if kind == "xn" else "xp"
			rb = remnant(p, side)
			rx0 = rb["center"][0] - rb["size"][0] / 2
			rx1 = rb["center"][0] + rb["size"][0] / 2
			ry = rb["size"][1] / 2
			rh = rb["height_m"]
			z_out = max((v[2] for v in m.verts if v[0] < rx0 - TOL or v[0] > rx1 + TOL), default=0.0)
			z_rem = max((v[2] for v in m.verts if rx0 - TOL <= v[0] <= rx1 + TOL), default=0.0)
			y_rem = max((abs(v[1]) for v in m.verts if v[2] > DEBRIS_MAX + TOL), default=0.0)
			drive = fx - rb["size"][0] - 0.3
			good = good and hi[2] <= rh + TOL and z_out <= DEBRIS_MAX + TOL and y_rem <= ry + TOL and drive >= DRIVE_MIN - 1e-6
			line += (" | remnant x [%.2f, %.2f] |y| <= %.2f h %.2f: standing max z %.2f (fill %.2f), tall parts |y| max %.2f,"
					 " outside max z %.2f (<= %.2f), drive %.2f m" % (rx0, rx1, ry, rh, z_rem, z_rem / rh, y_rem, z_out,
																	  DEBRIS_MAX, drive))
		print(line + (" ok" if good else " FAIL"))
		nodes = m.nodes() if isinstance(m, TL.TMesh) else ["Body"]
		print("TRIS %s %d (budget %d) %s  nodes %s" % (aid, tris, budget, "ok" if tris <= budget else "OVER",
													   " ".join(nodes)))
		ok = ok and good and tris <= budget
	return ok


def layout(spec, built):
	"""Atlas over the intact, xn and xpc meshes; xp reuses its xn islands (faces in the same order, corners reversed)."""
	a = spec["atlas"]
	sw = {k: v.get("density", 1.0) for k, v in spec["surfaces"].items() if not k.startswith("_")}
	nb = a.get("node_density", {}).get("broken", 1.0)
	src = [(i, b) for i, b in enumerate(built) if b[1] != "xp"]

	def weight(mi, surf):
		return sw.get(surf, 1.0) * (nb if src[mi][1][1] in ("xn", "xpc") else 1.0)

	d, uv_s, tile_s, n_isl = atlas.layout([b[3] for _, b in src], a["size_px"], a["pad_px"], a["max_angle_deg"],
										  weight=weight)
	print("ATLAS %s %d islands, density %.2f px/m at %d px" % (a["material"], n_isl, d, a["size_px"]))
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


def anim_nodes(m):
	if not isinstance(m, TL.TMesh):
		return {}
	out = {}
	for n in m.nodes():
		if n == "Body":
			continue
		idx = [i for i, t in enumerate(m.fnodes) if t == n]
		pv = TL.node_pivot(m, n, idx)
		e = TL.node_extras(n)
		e["pivot"] = [round(pv[0], 4), round(pv[2], 4), round(-pv[1], 4)]  # Godot axes
		e["tris"] = sum(len(m.faces[i]) - 2 for i in idx)
		out[n] = e
	return out


def extras(spec, part, aid, kind, pid, m):
	p = spec["props"][pid]
	e = {
		"prop_id": aid,
		"fit": p.get("fit", "stretch"),
		"footprint_m": [float(p["footprint_m"][0]), float(p["footprint_m"][1])],
		"height_m": float(p["height_m"]),
		"blocks": p.get("blocks", "high"),
		"tris": m.tris(),
		"kit": "town",
		"part": "town_" + part,
		"front_axis": "+Z",
		"origin": p.get("origin", "footprint_center_ground"),
		"units": "metres",
	}
	for k in ("arm_back_m",):
		if k in p:
			e[k] = p[k]
	if not breakable(p):
		return e
	if kind == "intact":
		e["broken"] = {"xn": pid + "_broken_xn", "xp": pid + "_broken_xp"}
		e["remnant_box"] = {s: remnant(p, s) for s in ("xn", "xp")}
		e["anim_nodes"] = sorted(anim_nodes(m).keys())
	else:
		side = "xn" if kind == "xn" else "xp"
		e["variant"] = "broken"
		e["broken_of"] = pid
		e["remnant_side"] = side
		e["remnant_box"] = remnant(p, side)
		e["blocks"] = "remnant"
	return e


# ---------------------------------------------------------------------------------------------------- Blender side
def to_object(bpy, name, mesh, uv_atlas, uv_tile=None, materials=None, surf_index=None, faces=None, pivot=(0, 0, 0)):
	"""Blender object from a Mesh (or the subset `faces` of it, vertices relative to `pivot`)."""
	fi = list(range(len(mesh.faces))) if faces is None else faces
	verts, polys, k = [], [], 0
	for i in fi:
		f = mesh.faces[i]
		polys.append(list(range(k, k + len(f))))
		verts.extend((mesh.verts[j][0] - pivot[0], mesh.verts[j][1] - pivot[1], mesh.verts[j][2] - pivot[2]) for j in f)
		k += len(f)
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], polys)
	me.update(calc_edges=True)
	ua = me.uv_layers.new(name="atlas")
	ua.data.foreach_set("uv", [c for i in fi for uv in uv_atlas[i] for c in uv])
	if uv_tile is not None:
		ut = me.uv_layers.new(name="tile")
		ut.data.foreach_set("uv", [c for i in fi for uv in uv_tile[i] for c in uv])
	me.uv_layers.active_index = 0
	ua.active_render = True
	for poly in me.polygons:
		poly.use_smooth = False
	if materials:
		for mat in materials:
			me.materials.append(mat)
		if surf_index is not None:
			me.polygons.foreach_set("material_index", [surf_index[mesh.surfs[i]] for i in fi])
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	ob.location = pivot
	return ob


def export_all(spec, part, built, uv, out_dir):
	import bpy
	from export_clean import foreign_props_stripped
	os.makedirs(out_dir, exist_ok=True)
	shas = {}
	for i, (aid, kind, pid, m) in enumerate(built):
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
		for k, v in extras(spec, part, aid, kind, pid, m).items():
			root[k] = v
		nodes = m.nodes() if isinstance(m, TL.TMesh) and kind == "intact" else ["Body"]
		an = anim_nodes(m) if kind == "intact" else {}
		for n in nodes:
			idx = [j for j, t in enumerate(m.fnodes) if t == n] if len(nodes) > 1 else None
			pv = TL.node_pivot(m, n, idx) if n != "Body" else (0.0, 0.0, 0.0)
			ob = to_object(bpy, n, m, uv[i], materials=[mat], faces=idx, pivot=pv)
			ob.parent = root
			for k, v in (an.get(n) or {}).items():
				if k != "pivot":
					ob[k] = v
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


def manifest_items(spec, part, built):
	items = []
	for pid in prop_ids(spec):
		p = spec["props"][pid]
		m = next(b[3] for b in built if b[0] == pid)
		it = {"id": pid, "glb": DIR_RES + pid + ".glb", "part": "town_" + part, "fit": p.get("fit", "stretch"),
			  "footprint_m": p["footprint_m"], "height_m": p["height_m"], "blocks": p.get("blocks", "high"),
			  "segment_m": None, "front_axis": "+Z"}
		if breakable(p):
			mb = {k: next(b[3] for b in built if b[0] == pid + "_broken_" + k) for k in ("xn", "xp")}
			it.update({
				"breakable": "house",
				"broken": {"xn": pid + "_broken_xn", "xp": pid + "_broken_xp"},
				"remnant_box": {s: remnant(p, s) for s in ("xn", "xp")},
				"tris": m.tris(), "tris_broken": {s: mb[s].tris() for s in ("xn", "xp")},
				"free_drive_width_m": {s: round(p["footprint_m"][0] - remnant(p, s)["size"][0] - 0.3, 3) for s in ("xn", "xp")},
				"anim_nodes": anim_nodes(m),
			})
			if "hp_mult_suggested" in p:
				it["hp_mult_suggested"] = p["hp_mult_suggested"]
		else:
			it.update({"breakable": None, "broken": None, "tris": m.tris()})
		for k in ("origin", "arm_back_m"):
			if k in p:
				it[k] = p[k]
		it["look_suggested"] = p.get("look_suggested", "")
		it["kit_props_entry"] = p.get("kit_props_entry", {"fair": True, "shadows": True, "range_m": 0})
		it["notes"] = p["_doc"]
		items.append(it)
	return items


def parse_args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--part", default=",".join(PARTS))
	ap.add_argument("--out", default=OUT)
	ap.add_argument("--no-export", action="store_true")
	ap.add_argument("--no-layout", action="store_true")
	return ap.parse_args(argv)


def main():
	args = parse_args()
	todo = [s for s in args.part.split(",") if s]
	ok = True
	items = []
	for part in PARTS:
		spec = load_spec(part)
		built = build_meshes(spec)
		if part in todo:
			ok = check(spec, built) and ok
			if not args.no_layout or not args.no_export:
				d, uv, tile = layout(spec, built)
				if not args.no_export:
					export_all(spec, part, built, uv, args.out)
		items += manifest_items(spec, part, built)
	man = {"part": "town", "contract_version": 1, "kit": "town", "dir": DIR_RES,
		   "note": "Town kit (task island-town-crushing): see assets/source/world/town/README.md. Same contract as the "
				   "village kit r2 (ADR 0069); glbs in res://assets/models/world/town/; intact breakable buildings carry "
				   "roof_* / beam_* nodes for the destruction animation (anim_nodes: Godot-axis pivot = the node origin, "
				   "hinge_axis, inward).",
		   "assets": items}
	with open(os.path.join(HERE, "manifest_part.json"), "w") as f:
		json.dump(man, f, indent=1, ensure_ascii=False)
		f.write("\n")
	if not ok:
		print("BUILD FAILED: a check failed (see CHECK / TRIS lines)")
		sys.exit(1)


if __name__ == "__main__":
	main()
