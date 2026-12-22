"""Does a baked glb belong to its texture set? Every body face must sit, in the atlas, on the texels the bake painted for it.

    blender -b --factory-startup -P assets/source/tanks/check_bake_uv.py -- <id> --bake <work>/<id>/bake_2048
        [--glb PATH] [--variants PATH] [--tolerance M] [--json OUT]
    blender -b --factory-startup -P assets/source/tanks/check_bake_uv.py -- --self-test

SCRATCH INPUT: needs pos.npy, cov.npy and info.json of the bake cache (texture_bake.py --work). They are not in git and
live only as long as that folder does, so this runs right after a bake, on the machine that has the cache. There is no
way to check a committed glb later without it.

Why: the unwrap differs between machines. A glb exported on one and maps baked on another have valid UVs (0..1) on the
wrong faces, which the bake log, the health check and check_textures do not see. Bake and export on the same machine.

How: the `pos` pass holds, per atlas texel, the world position of the surface the bake painted there. For every triangle
of every body mesh of <id>.glb and <id>_variants.glb (when it exists) the texel under the UV centroid must lie within
--tolerance of the triangle's own centroid; an uncovered texel is a miss. Parts are posed as texture_bake.py poses them
(a variant part hangs under its `attach` node, a turret variant's gun under that turret). A mesh that is a copy of a
baked one (info.json oid_names lists only the baked ones) shares its islands, so it is compared at the original's place.
V convention: fixed, row = v * size (Blender's image and UV origins agree, and the glTF round trip restores v); never
"whichever fits better", which would pass a flipped atlas.
Two classes of triangle: "solid" ones (smallest altitude >= MIN_HEIGHT_PX in the atlas, so the centroid texel is their
own): any one off fails. "Thin" ones (often half of a model's triangles): the best covered texel of the 3x3 around the
centroid; some of them miss even in a correct bake (a neighbour island's texel), so a mesh fails on them only when more
than THIN_SHARE_MAX of them are off.
A body mesh without the material <id>_body is reported as not baked (a builder's fresh export). Meshes with the material
tank_track (own tiling texture) are skipped and listed.

Limits: it compares the glb with the cache, not with the PNGs, so it assumes the maps were composited from that cache.
It cannot tell two faces apart that are closer than the tolerance, and a wrong island made of fewer than THIN_SHARE_MAX
of a mesh's thin triangles and no solid one passes.

Exit code: 0 all fit; 1 a face is off, a body mesh cannot be compared, or a baked part is in neither glb; 2 missing or
unusable inputs.
"""
import argparse
import json
import math
import os
import sys
import tempfile
import traceback

import numpy as np

import bpy
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
TRACK_MATERIAL = "tank_track"
# Correct fits (the T5 models, 2026-12-22): solid triangles p99 <= 2.2 cm, max <= 3.8 cm (up to 7.6 cm seen elsewhere:
# texel quantisation at ~100-150 px/m); a wrong island reads decimetres to metres.
TOLERANCE_M = 0.10
MIN_HEIGHT_PX = 2.25  # smallest altitude of an atlas triangle that always holds its centroid's texel
THIN_SHARE_MAX = 0.10  # thin triangles off in correct bakes: at most 4.8 % of a mesh's; in wrong ones nearly all


class InputError(Exception):
	"""A missing or unusable input (exit 2)."""


def args_(argv):
	p = argparse.ArgumentParser(prog="check_bake_uv.py", description="does a baked glb fit its bake cache",
		epilog="The bake cache (pos.npy, cov.npy, info.json) is scratch: run right after the bake, where it was baked.")
	p.add_argument("id", nargs="?")
	p.add_argument("--bake", help="<work>/<id>/bake_<size> of the bake that made the textures")
	p.add_argument("--glb", help="default assets/models/tanks/<id>.glb")
	p.add_argument("--variants", help="default <id>_variants.glb next to --glb, when it exists")
	p.add_argument("--tolerance", type=float, default=TOLERANCE_M, help="metres (default %(default)s)")
	p.add_argument("--json", help="write the report here")
	p.add_argument("--self-test", action="store_true")
	a = p.parse_args(argv)
	if not a.self_test and (not a.id or not a.bake):
		p.error("<id> and --bake are required; the bake cache is scratch, it exists only where and while the bake's --work folder does")
	return a


def load_cache(bake):
	if os.path.exists(os.path.join(bake, "INCOMPLETE")):
		raise InputError("%s: marked INCOMPLETE (a bake is running or was interrupted)" % bake)
	missing = [n for n in ("pos.npy", "cov.npy", "info.json") if not os.path.isfile(os.path.join(bake, n))]
	if missing:
		raise InputError("%s: no %s. The bake cache is scratch (texture_bake.py --work): run right after the bake, on the machine that has it"
			% (bake, ", ".join(missing)))
	pos = np.load(os.path.join(bake, "pos.npy"))
	cov = np.load(os.path.join(bake, "cov.npy"))
	if pos.ndim != 3 or pos.shape[0] != pos.shape[1] or pos.shape[2] != 3 or cov.shape != pos.shape[:2]:
		raise InputError("%s: unexpected pass shapes pos %s cov %s" % (bake, pos.shape, cov.shape))
	names = json.load(open(os.path.join(bake, "info.json"))).get("oid_names")
	if not names:
		raise InputError("%s/info.json: no oid_names" % bake)
	return pos, cov, names


def import_glb(path):
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path, merge_vertices=True)
	return sorted([o for o in bpy.data.objects if o not in before], key=lambda o: o.name)


def pose_parts(base, variants):
	"""The bake placement of texture_bake.py main(): a parentless variant part = attach node's world x own basis."""
	base_obs = {o.name: o for o in base}
	parts = {o.name: o for o in variants}

	def attach_node(ob):
		a = ob.get("attach", "Hull")
		tv = str(ob.get("turret", "base"))
		if a == "Turret" and ob.get("slot") == "gun" and tv != "base" and "Turret_" + tv in parts and not parts["Turret_" + tv].get("base"):
			return parts["Turret_" + tv]
		return base_obs.get(a)
	for _, ob in sorted(parts.items(), key=lambda kv: (kv[1].get("slot") == "gun", kv[0])):
		if ob.parent is not None:
			continue
		att = attach_node(ob)
		if att is not None:
			ob.matrix_world = att.matrix_world @ ob.matrix_basis
		bpy.context.view_layer.update()


def is_track(ob):
	return any(m is not None and m.name.split(".")[0] == TRACK_MATERIAL for m in ob.data.materials)


def triangles(ob):
	"""(local centroids [n,3], atlas uvs [n,3,2])."""
	me = ob.data
	me.calc_loop_triangles()
	n = len(me.loop_triangles)
	vi = np.empty(n * 3, dtype=np.int32)
	li = np.empty(n * 3, dtype=np.int32)
	me.loop_triangles.foreach_get("vertices", vi)
	me.loop_triangles.foreach_get("loops", li)
	co = np.empty(len(me.vertices) * 3, dtype=np.float32)
	me.vertices.foreach_get("co", co)
	uv = np.empty(len(me.loops) * 2, dtype=np.float32)
	me.uv_layers[0].data.foreach_get("uv", uv)
	return co.reshape(-1, 3)[vi].reshape(n, 3, 3).mean(axis=1), uv.reshape(-1, 2)[li].reshape(n, 3, 2)


def same_geometry(a, b):
	"""Two centroid sets are the same mesh in local space (1 mm)."""
	if len(a) != len(b):
		return False
	for x, y in ((a, b), (b, a)):
		tree = KDTree(len(y))
		for i, p in enumerate(y):
			tree.insert(p, i)
		tree.balance()
		if any(tree.find(p)[2] > 0.001 for p in x):
			return False
	return True


def check_mesh(local, uv, matrix, pos, cov, tolerance):
	size = pos.shape[0]
	px = uv.astype(np.float64) * size
	edges = np.linalg.norm(px - np.roll(px, -1, axis=1), axis=2)
	a, b = px[:, 1] - px[:, 0], px[:, 2] - px[:, 0]
	area2 = np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0])
	solid = area2 / np.maximum(edges.max(axis=1), 1e-9) >= MIN_HEIGHT_PX
	m = np.array(matrix, dtype=np.float64)
	world = local @ m[:3, :3].T + m[:3, 3]
	c = uv.mean(axis=1)
	x = np.floor(c[:, 0] * size).astype(np.int64)
	y = np.floor(c[:, 1] * size).astype(np.int64)   # no V flip, see the docstring

	def distance(dx, dy):
		u, v = x + dx, y + dy
		inside = (u >= 0) & (u < size) & (v >= 0) & (v < size)
		u, v = np.clip(u, 0, size - 1), np.clip(v, 0, size - 1)
		return np.where(inside & (cov[v, u] > 0.5), np.linalg.norm(pos[v, u] - world, axis=1), np.inf)
	d = distance(0, 0)
	near = d
	for dy in (-1, 0, 1):
		for dx in (-1, 0, 1):
			near = np.minimum(near, distance(dx, dy))
	s, t = d[solid], near[~solid]
	hit = s[np.isfinite(s)]
	thin_off = int((t > tolerance).sum())
	share = thin_off / len(t) if len(t) else 0.0
	off = int((s > tolerance).sum()) + (thin_off if share > THIN_SHARE_MAX else 0)
	return {"faces": len(s), "uncovered": int(len(s) - len(hit)), "median": float(np.median(hit)) if len(hit) else None,
		"p99": float(np.percentile(hit, 99)) if len(hit) else None, "max": float(hit.max()) if len(hit) else None,
		"thin": len(t), "thin_off": thin_off, "off": off}


def check(tank, bake, glb, variants, tolerance=TOLERANCE_M):
	"""Returns the report {"code", "nodes": {file: {node: stats}}, "skipped", "errors"}; raises InputError."""
	pos, cov, baked = load_cache(bake)
	for p in (glb, variants):
		if p and not os.path.isfile(p):
			raise InputError("no such glb: %s" % p)
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	base = import_glb(glb)
	extra = import_glb(variants) if variants else []
	bpy.context.view_layer.update()
	pose_parts(base, extra)
	meshes = [(f, o) for f, obs in (("base", base), ("variants", extra)) for o in obs if o.type == "MESH"]
	report = {"tolerance": tolerance, "glb": glb, "variants": variants, "bake": bake, "nodes": {}, "skipped": [], "errors": []}
	body = []
	for f, o in meshes:
		if is_track(o):
			report["skipped"].append("%s/%s (material %s)" % (f, o.name, TRACK_MATERIAL))
		elif not o.data.uv_layers:
			report["errors"].append("%s/%s: no UV layer, cannot be compared" % (f, o.name))
		elif not any(m is not None and m.name.split(".")[0] == tank + "_body" for m in o.data.materials):
			report["errors"].append("%s/%s: not baked (no material %s_body)" % (f, o.name, tank))
		else:
			body.append((f, o))
	tris = {o.name: triangles(o) for _, o in body}
	owners = {o.name: o for _, o in body if o.name in baked}
	for name in baked:
		if name not in owners:
			report["errors"].append("baked part %s is in neither glb (wrong glb, wrong cache, or the variants glb is missing)" % name)
	for f, o in body:
		local, uv = tris[o.name]
		owner = owners.get(o.name)
		if owner is None:
			owner = next((w for n, w in owners.items() if same_geometry(local, tris[n][0])), None)
		if owner is None:
			report["errors"].append("%s/%s: not in this bake and no baked mesh has its geometry, cannot be compared" % (f, o.name))
			continue
		r = check_mesh(local, uv, owner.matrix_world, pos, cov, tolerance)
		if owner is not o:
			r["copy_of"] = owner.name
		report["nodes"].setdefault(f, {})[o.name] = r
	off = sum(r["off"] for nodes in report["nodes"].values() for r in nodes.values())
	report["code"] = 1 if off or report["errors"] else 0
	return report


def show(tank, report):
	def m(v):
		return "  -   " if v is None else "%.4f" % v
	for f, nodes in report["nodes"].items():
		for name, r in nodes.items():
			print("UVFIT %-18s %-8s %-18s solid %6d  median %s  p99 %s  max %s  thin %5d off %5d  faces off %5d%s" % (tank, f, name,
				r["faces"], m(r["median"]), m(r["p99"]), m(r["max"]), r["thin"], r["thin_off"], r["off"],
				"  copy of " + r["copy_of"] if "copy_of" in r else ""))
	for s in report["skipped"]:
		print("UVFIT %-18s skipped %s" % (tank, s))
	for e in report["errors"]:
		print("UVFIT %-18s ERROR %s" % (tank, e))
	print("UVFIT %-18s %s (tolerance %.3f m)" % (tank, "OK" if report["code"] == 0 else "FAIL", report["tolerance"]))


# ------------------------------------------------------------------------------------------------ self-test

FIX_SIZE = 512


def _material(name):
	return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def _grid(name, n, half, material, offset):
	"""A closed box of 6 n x n quad faces, at [offset]."""
	verts, faces = [], []
	for axis in range(3):
		for side in (-1.0, 1.0):
			start = len(verts)
			for j in range(n + 1):
				for i in range(n + 1):
					p = [0.0, 0.0, 0.0]
					p[axis] = side * half[axis]
					p[(axis + 1) % 3] = (2.0 * i / n - 1.0) * half[(axis + 1) % 3]
					p[(axis + 2) % 3] = (2.0 * j / n - 1.0) * half[(axis + 2) % 3]
					verts.append(p)
			for j in range(n):
				for i in range(n):
					k = start + j * (n + 1) + i
					faces.append((k, k + 1, k + n + 2, k + n + 1))
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], faces)
	me.materials.append(_material(material))
	ob = bpy.data.objects.new(name, me)
	ob.location = offset
	bpy.context.scene.collection.objects.link(ob)
	return ob


STRIPS = 64


def _strips(name, material, offset):
	"""Slivers: STRIPS separate 0.5 m x 0.012 m quads, spread over a 4 x 4 x 1 m volume."""
	verts, faces = [], []
	for k in range(STRIPS):
		x, y, z = (k % 4) - 2.0, ((k // 4) % 4) - 2.0, (k // 16) * 0.3
		verts += [(x, y, z), (x + 0.5, y, z), (x + 0.5, y + 0.012, z), (x, y + 0.012, z)]
		faces.append((4 * k, 4 * k + 1, 4 * k + 2, 4 * k + 3))
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], faces)
	me.materials.append(_material(material))
	ob = bpy.data.objects.new(name, me)
	ob.location = offset
	bpy.context.scene.collection.objects.link(ob)
	return ob


def _strip_cells():
	"""62.5 x 1.5 px per sliver (the same 125 texels per metre both ways), 8 columns at the top of the atlas."""
	out = []
	for k in range(STRIPS):
		u, v = (k % 8) * 64 + 0.5, 440 + (k // 8) * 8 + 0.25
		out.append([(u, v), (u + 62.5, v), (u + 62.5, v + 1.5), (u, v + 1.5)])
	return np.array(out, dtype=np.float32) / FIX_SIZE


def _cells(obs):
	"""One atlas cell per face, unique across [obs]: {object name: [face][4][2]} uvs."""
	total = sum(len(o.data.polygons) for o in obs)
	per_row = int(math.ceil(math.sqrt(total)))
	cell = 1.0 / per_row
	out, k = {}, 0
	for o in obs:
		uvs = []
		for _ in o.data.polygons:
			u, v = (k % per_row) * cell, (k // per_row) * cell
			uvs.append([(u + a * cell, v + b * cell) for a, b in ((0.08, 0.08), (0.92, 0.08), (0.92, 0.92), (0.08, 0.92))])
			k += 1
		out[o.name] = np.array(uvs, dtype=np.float32)
	return out


def _paint(pos, cov, ob, uvs, matrix):
	"""What the bake's pos pass holds for a mesh of rectangles: per texel of a face's cell the world position there."""
	for poly, q in zip(ob.data.polygons, uvs):
		p = [np.array(matrix @ ob.data.vertices[i].co) for i in poly.vertices]
		x0, y0 = q[0] * FIX_SIZE
		x1, y1 = q[2] * FIX_SIZE
		for y in range(int(y0), int(math.ceil(y1))):
			for x in range(int(x0), int(math.ceil(x1))):
				s, t = (x + 0.5 - x0) / (x1 - x0), (y + 0.5 - y0) / (y1 - y0)
				if 0.0 <= s <= 1.0 and 0.0 <= t <= 1.0:
					pos[y, x] = p[0] + (p[1] - p[0]) * s + (p[3] - p[0]) * t
					cov[y, x] = 1.0


def _set_uv(ob, uvs):
	while ob.data.uv_layers:
		ob.data.uv_layers.remove(ob.data.uv_layers[0])
	ob.data.uv_layers.new(name="atlas").data.foreach_set("uv", np.asarray(uvs, dtype=np.float32).ravel())


def _export(path, obs):
	bpy.ops.object.select_all(action="DESELECT")
	for o in obs:
		o.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_extras=True, export_yup=True)


def fixture(folder, spoil=None, sliver=False):
	"""Writes base.glb, variants.glb and bake/ into [folder]; spoil(uvs) alters the uvs written into the glbs, not the cache."""
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	body = "fix_body"
	hull = _strips("Hull", body, (0.0, 0.0, 0.8)) if sliver else _grid("Hull", 6, (1.5, 2.5, 0.5), body, (0.0, 0.0, 0.8))
	turret = _grid("Turret", 5, (0.8, 1.0, 0.35), body, (0.0, 0.3, 1.65))
	track = _grid("TrackL", 1, (0.2, 2.6, 0.4), TRACK_MATERIAL, (-1.8, 0.0, 0.5))
	gun = _grid("Gun_fix", 3, (0.1, 1.2, 0.1), body, (0.0, 2.0, 0.05))   # basis under the turret
	gun["attach"], gun["slot"] = "Turret", "gun"
	copy = _grid("Turret_copy", 5, (0.8, 1.0, 0.35), body, (0.0, 0.0, 0.0))   # a copy of the base turret, parked elsewhere
	copy["attach"], copy["slot"] = "Hull", "turret"
	bpy.context.view_layer.update()
	uvs = _cells([hull, turret, gun])
	if sliver:   # the hull is slivers in the world and in the atlas: only thin triangles
		uvs = _cells([turret, gun])   # below v = 0.86, clear of the strips
		for k in uvs:
			uvs[k] *= 0.84
		uvs["Hull"] = _strip_cells()
	uvs["Turret_copy"] = uvs["Turret"].copy()
	uvs["TrackL"] = np.zeros((len(track.data.polygons), 4, 2), dtype=np.float32)
	os.makedirs(os.path.join(folder, "bake"))
	pos = np.zeros((FIX_SIZE, FIX_SIZE, 3), dtype=np.float32)
	cov = np.zeros((FIX_SIZE, FIX_SIZE), dtype=np.float32)
	_paint(pos, cov, hull, uvs["Hull"], hull.matrix_world)
	_paint(pos, cov, turret, uvs["Turret"], turret.matrix_world)
	_paint(pos, cov, gun, uvs["Gun_fix"], turret.matrix_world @ gun.matrix_basis)
	np.save(os.path.join(folder, "bake", "pos.npy"), pos)
	np.save(os.path.join(folder, "bake", "cov.npy"), cov)
	json.dump({"oid_names": ["Hull", "Turret", "Gun_fix"]}, open(os.path.join(folder, "bake", "info.json"), "w"))
	if spoil:
		spoil(uvs)
	for ob in (hull, turret, track, gun, copy):
		_set_uv(ob, uvs[ob.name])
	_export(os.path.join(folder, "base.glb"), [hull, turret, track])
	_export(os.path.join(folder, "variants.glb"), [gun, copy])


def self_test():
	def permuted(u):
		u["Hull"] = u["Hull"][np.random.RandomState(1).permutation(len(u["Hull"]))]

	def flipped(u):
		for k in u:
			u[k][:, :, 1] = 1.0 - u[k][:, :, 1]

	def one_island(u):
		u["Hull"][[0, len(u["Hull"]) - 1]] = u["Hull"][[len(u["Hull"]) - 1, 0]]   # two faces among 216 swapped

	def variant(u):
		u["Gun_fix"] = u["Gun_fix"][::-1].copy()

	ok = True
	for name, spoil, want in (("matching", None, 0), ("uvs_permuted", permuted, 1), ("v_flipped", flipped, 1),
			("one_island", one_island, 1), ("variants_part", variant, 1), ("thin_matching", None, 0), ("thin_permuted", permuted, 1),
			("not_baked", None, 1), ("no_cache", None, 2)):
		with tempfile.TemporaryDirectory() as folder:
			fixture(folder, spoil, name.startswith("thin_"))
			bake = os.path.join(folder, "bake" if name != "no_cache" else "gone")
			try:
				r = check("other" if name == "not_baked" else "fix", bake, os.path.join(folder, "base.glb"), os.path.join(folder, "variants.glb"))
				got = r["code"]
				off = {"%s/%s" % (f, n): s["off"] for f, nodes in r["nodes"].items() for n, s in nodes.items() if s["off"]}
				detail = "off %s errors %s" % (off, r["errors"])
				if name == "variants_part":
					got = got if list(off) == ["variants/Gun_fix"] else -1
			except InputError as e:
				got, detail = 2, str(e).split(": ", 1)[1][:60]
			print("SELFTEST %-14s exit %d (want %d) %s  %s" % (name, got, want, "PASS" if got == want else "FAIL", detail))
			ok = ok and got == want
	print("SELFTEST", "OK" if ok else "FAILED")
	return 0 if ok else 1


def main():
	a = args_(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
	if a.self_test:
		return self_test()
	glb = a.glb or os.path.join(REPO, "assets", "models", "tanks", a.id + ".glb")
	variants = a.variants
	if not variants:
		near = os.path.join(os.path.dirname(os.path.abspath(glb)), a.id + "_variants.glb")
		variants = near if os.path.isfile(near) else None
	try:
		report = check(a.id, a.bake, glb, variants, a.tolerance)
	except InputError as e:
		print("check_bake_uv: %s" % e)
		return 2
	show(a.id, report)
	if a.json:
		with open(a.json, "w") as f:
			json.dump(report, f, indent=1)
	return report["code"]


if __name__ == "__main__":
	try:
		code = main()
	except SystemExit as e:
		code = e.code
	except Exception:   # blender -P exits 0 on an uncaught error
		traceback.print_exc()
		code = 1
	sys.stdout.flush()
	sys.exit(code)
