"""Texture bake: a generic post-process that gives a builder-made model (tanks now, wave units later) one painted,
weathered texture set (albedo, normal, ORM) on a unique UV atlas. Reads the builder's glbs, never the builder.

    blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank pz4g \
        [--size 2048] [--device CUDA|OPTIX|CPU] [--reuse-bake] [--no-export] [--work DIR]
        [--rebuild-input] [--input-only] [--gpu-lock] [--gpu-min-free-mib 4096] [--gpu-mem-wait 60]

Input:  the builder's untouched glbs. Whenever assets/models/tanks/<id>.glb (+ <id>_variants.glb) is not baked yet
        (no <id>_body material: the builder just wrote it), it is copied to <work>/<id>/input/ and baked; if it is
        already baked, the copy from the last builder run is used. So the bake is idempotent: rerunning it on its own
        output gives the same files. A baked model without that copy (fresh checkout) or --rebuild-input: the tank's
        own builder runs headless (build_<id>.py, specs/<id>[_variants].json; override: config key `builder`) and
        writes straight into <work>/<id>/input/, never into assets/models (the builders are deterministic, B047).
        --input-only prepares the inputs and exits (no bake).
Config: bake/defaults.json merged with bake/<id>.json (dicts merge key by key).
Output: assets/textures/tanks/<id>/<id>_albedo.png, <id>_albedo_camo.png (sRGB), <id>_normal.png (tangent space,
        OpenGL / Y+), <id>_orm.png (R AO, G roughness, B metallic); both glbs rewritten in place:
        body meshes (every mesh whose material is not tank_track) get TEXCOORD_0 = atlas UV, TEXCOORD_1 = palette UV,
        material <id>_body (a 512 px preview of the albedo embedded); tracks, nodes, extras, transforms and empties
        unchanged. Bake caches (.npy per pass) in <work>/<id>/bake_<size>/ (outside git); --reuse-bake skips Cycles.
Safety (bake_guard.py): --gpu-lock takes the GPU lock (/tmp/opencode/pl-bake.lock, no outer flock needed) around Cycles only.
        A GPU out-of-memory message stops the bake; a cache left by a stopped bake is never reused.
        Exit codes: 1 error, 2 usage, 64 --gpu-lock under a preview, 73 <work>/<id> in use, 75 not enough free VRAM,
        86 out of GPU memory (nothing published).
Pipeline and look: assets/source/tanks/README.md "Texture bake".
"""
import argparse
import hashlib
import json
import math
import os
import sys
import time

import bmesh
import bpy
import numpy as np
from bpy_extras import bmesh_utils
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake_guard  # noqa: E402
from export_clean import foreign_props_stripped  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
ART = os.environ.get("HOTF_ART", "/data/art")
T0 = time.time()


def log(*a):
	print("[bake %6.1fs]" % (time.time() - T0), *a, flush=True)


def rp(p):
	return p if os.path.isabs(p) else os.path.join(REPO, p)


def merge(a, b):
	out = dict(a)
	for k, v in b.items():
		out[k] = merge(out[k], v) if isinstance(v, dict) and isinstance(out.get(k), dict) else v
	return out


def lin(c):
	c = np.asarray(c, dtype=np.float32) / 255.0
	return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def to_srgb(c):
	c = np.clip(c, 0.0, 1.0)
	return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def sstep(a, b, x):
	t = np.clip((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser(description="panzer_lanes texture bake")
	p.add_argument("--tank", required=True)
	p.add_argument("--size", type=int, default=None)
	p.add_argument("--device", default="CUDA", help="Cycles device: CUDA (default, GTX 1080 Ti), OPTIX or CPU (falls back to CPU if no GPU)")
	p.add_argument("--reuse-bake", action="store_true", help="use the cached Cycles passes (same size) instead of baking")
	p.add_argument("--no-export", action="store_true", help="write textures only, leave the glbs alone")
	p.add_argument("--rebuild-input", action="store_true", help="run the tank's builder into <work>/<id>/input/ even if a copy or an unbaked model exists (a missing copy of a baked model is rebuilt anyway)")
	p.add_argument("--input-only", action="store_true", help="prepare <work>/<id>/input/ (copy or builder run) and exit: no bake, no GPU")
	p.add_argument("--gpu-lock", action="store_true", help="hold the exclusive GPU lock around the Cycles passes only (not for CPU, --input-only or a reused bake)")
	p.add_argument("--gpu-min-free-mib", type=int, default=bake_guard.DEFAULT_MIN_FREE_MIB, help="with --gpu-lock: free VRAM needed to start baking (default %(default)s, env PL_GPU_BAKE_MIN_FREE_MIB)")
	p.add_argument("--gpu-mem-wait", type=float, default=bake_guard.DEFAULT_MEM_WAIT_S, help="with --gpu-lock: seconds to wait for that memory before exit 75")
	p.add_argument("--models", default="assets/models/tanks")
	p.add_argument("--textures", default="assets/textures/tanks")
	p.add_argument("--work", default=os.path.join(ART, "work", "panzer_lanes", "tank_texture"))
	return p.parse_args(argv)


# ------------------------------------------------------------------------------------------------ import

def import_glbs(inputs):
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	files = {}
	for kind, (src, model) in inputs.items():
		before = set(bpy.data.objects)
		bpy.ops.import_scene.gltf(filepath=src, merge_vertices=True)  # one connected mesh per part: islands follow the smart-project angle, not the palette seams
		files[kind] = (model, sorted([o for o in bpy.data.objects if o not in before], key=lambda o: o.name))
	return files


def glb_json(path):
	with open(path, "rb") as f:
		head = f.read(20)
		n = int.from_bytes(head[12:16], "little")
		return json.loads(f.read(n))


def is_baked(path):
	return any(m.get("name") == TANK + "_body" for m in glb_json(path).get("materials", []))


def builder_command(kind, out_glb):
	"""Blender command line that runs the tank's own builder and writes the unbaked glb to out_glb. Default pattern
	(README 'Texture bake'): assets/source/tanks/build_<id>.py -- --spec specs/<id>.json [--variants
	specs/<id>_variants.json] --out <out>. The config key `builder` (bake/defaults.json or bake/<id>.json) overrides:
	{"script": "build_x.py", "spec": "specs/x.json", "variants": "specs/x_variants.json", "args": [...]}, paths
	relative to assets/source/tanks, any key optional."""
	b = CFG.get("builder") or {}
	script = b.get("script", "build_%s.py" % TANK)
	spec = b.get("spec", "specs/%s.json" % TANK)
	cmd = [bpy.app.binary_path, "-b", "--factory-startup", "-P", os.path.join(HERE, script), "--", "--spec", os.path.join(HERE, spec)]
	if kind == "variants":
		cmd += ["--variants", os.path.join(HERE, b.get("variants", "specs/%s_variants.json" % TANK))]
	return cmd + list(b.get("args", [])) + ["--out", out_glb]


def run_builder(kind, dst):
	"""Run the builder into a scratch file next to dst (never into assets/models), then move it to dst."""
	import shutil
	import subprocess
	tmp_dir = os.path.join(os.path.dirname(dst), "_build")
	shutil.rmtree(tmp_dir, ignore_errors=True)
	os.makedirs(tmp_dir)
	tmp = os.path.join(tmp_dir, os.path.basename(dst))
	cmd = builder_command(kind, tmp)
	log("input: running the builder: %s" % " ".join(cmd[3:]))
	t = time.time()
	r = subprocess.run(cmd, cwd=REPO, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
	if r.returncode != 0 or not os.path.exists(tmp) or "Traceback (most recent call last)" in r.stdout:  # blender -P exits 0 on a script error
		raise SystemExit("builder failed (exit %d) for %s:\n%s" % (r.returncode, os.path.basename(dst), r.stdout[-3000:]))
	os.replace(tmp, dst)
	shutil.rmtree(tmp_dir, ignore_errors=True)
	log("input: builder %.1fs -> %s" % (time.time() - t, dst))


def input_glbs():
	"""The builder's untouched glbs, in <work>/<id>/input/. Per model (<id>.glb, <id>_variants.glb in assets/models):
	- --rebuild-input: the tank's builder runs into the cache (fresh-checkout / forced path);
	- assets/models holds an unbaked glb (the builder just ran): it is copied there;
	- it is baked and the cache copy exists: the cache copy is used (idempotent re-bake);
	- it is baked and the cache copy is missing (fresh checkout): the builder runs into the cache.
	The builder never writes into assets/models here. Builder output is deterministic (B047), so all paths give the
	same input."""
	import shutil
	inp = os.path.join(A.work, TANK, "input")
	os.makedirs(inp, exist_ok=True)
	out = {}
	for kind, name in (("base", TANK), ("variants", TANK + "_variants")):
		model = rp(os.path.join(A.models, name + ".glb"))
		if not os.path.exists(model):
			continue
		src = os.path.join(inp, name + ".glb")
		if A.rebuild_input:
			log("input: %s: --rebuild-input, builder run" % name)
			run_builder(kind, src)
		elif not is_baked(model):
			shutil.copyfile(model, src)
			log("input: %s: builder output %s -> %s (copied)" % (name, model, src))
		elif not os.path.exists(src):
			log("input: %s: %s is baked and there is no cache copy: builder run" % (name, model))
			run_builder(kind, src)
		else:
			log("input: %s: %s (cache copy of the builder output; %s is baked)" % (name, src, name))
		out[kind] = (src, model)
	return out


def mesh_signature(ob):
	me = ob.data
	co = np.empty(len(me.vertices) * 3, dtype=np.float32)
	me.vertices.foreach_get("co", co)
	lv = np.empty(len(me.loops), dtype=np.int32)
	me.loops.foreach_get("vertex_index", lv)
	h = hashlib.sha1()
	h.update(np.round(co, 4).tobytes())
	h.update(lv.tobytes())
	return h.hexdigest()


def node_key(name, table):
	"""Lookup by exact name, then the prefix before the first '_', then 'default'."""
	if name in table:
		return table[name]
	if name.split("_")[0] in table:
		return table[name.split("_")[0]]
	return table.get("default", 1.0)


# ------------------------------------------------------------------------------------------------ unwrap

DECAL_DZ_WIDE = 0.25  # m: how far behind / in front of a marking's plane a decal face may lie on a curved casting


def open_sheets(faces):
	"""Group `faces` (bmesh faces) into islands joined by vertices at the same position (a glb splits vertices at every UV / normal
	seam, so welding is by position) and say which islands are OPEN sheets (some edge used by one face only: a decal) and which
	are closed solids (a part painted in a marking colour). -> (island id per face, set of open island ids)."""
	key = {}
	parent = []

	def find(a):
		while parent[a] != a:
			parent[a] = parent[parent[a]]
			a = parent[a]
		return a
	vid = []
	for f in faces:
		ids = []
		for v in f.verts:
			k = (round(v.co.x * 1e5), round(v.co.y * 1e5), round(v.co.z * 1e5))
			if k not in key:
				key[k] = len(parent)
				parent.append(len(parent))
			ids.append(key[k])
		vid.append(ids)
		for j in ids[1:]:
			ra, rb = find(ids[0]), find(j)
			if ra != rb:
				parent[rb] = ra
	edges = {}
	for ids in vid:
		for a, b in zip(ids, ids[1:] + ids[:1]):
			e = (min(a, b), max(a, b))
			edges[e] = edges.get(e, 0) + 1
	isl = [find(ids[0]) for ids in vid]
	open_ids = set()
	for ids, i in zip(vid, isl):
		if any(edges[(min(a, b), max(a, b))] == 1 for a, b in zip(ids, ids[1:] + ids[:1])):
			open_ids.add(i)
	return isl, open_ids


def strip_decals(ob, defs, pj, mark_names):
	"""Delete the builder's marking decal faces (palette cells named in paint.markings) and return the indices of the faces left
	in the marking regions (they get more texels). A decal face is one that lies in a marking's plane and extent (within
	dzmax of the plane, facing it), and so is every other face of its decal: the open sheet (welded vertices; a closed solid in
	a marking colour is a part, not a decal) that a face in the marking's extent within DECAL_DZ_WIDE of the plane belongs to.
	The plane test alone leaves the parts of a star that curve more than dzmax away from the plane on a curved casting hovering
	as a plate (pershing turret stars, attached-details); check_attached.py (leftover_plates) is the gate."""
	sp, size = pj["swatch_px"], pj["size"]
	per_row = size // sp
	off = pj["edge_wear"]["swatch_index_offset"]
	idx_names = {}
	for nm, s_ in pj["swatches"].items():
		if nm in mark_names:
			idx_names[s_["index"]] = nm
			idx_names[s_["index"] + off] = nm
	mw = ob.matrix_world
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	uvl = bm.loops.layers.uv[0]
	regs = []
	for m in defs:
		c, u, up = (np.asarray(m[k], dtype=np.float64) for k in ("c", "u", "up"))
		n = np.cross(u, up)
		ext = (m.get("size") or m.get("height", 0.2) * (len(m.get("text", "")) * 0.9 + 0.4)) * 0.75 + 0.06
		regs.append((c, u, up, n, ext, 0.06 if m["kind"] == "star" else 0.03))

	def region(f, wide=False):
		p = np.asarray(mw @ f.calc_center_median(), dtype=np.float64)
		fn = np.asarray((mw.to_3x3() @ f.normal).normalized(), dtype=np.float64)
		for c, u, up, n, ext, dzmax in regs:
			r = p - c
			if abs(r @ u) < ext and abs(r @ up) < ext and abs(r @ n) < (DECAL_DZ_WIDE if wide else dzmax) and fn @ n > 0.6:
				return True
		return False
	marked = []
	for f in bm.faces:
		uv = sum((l[uvl].uv for l in f.loops), start=f.loops[0][uvl].uv * 0) / len(f.loops)
		row = int((1.0 - uv.y) * size)
		if row >= pj["swatch_rows"] * sp:
			continue
		i = (row // sp) * per_row + int(uv.x * size) // sp
		if i in idx_names:
			marked.append(f)
	dead = {f for f in marked if region(f)}
	isl, open_ids = open_sheets(marked)
	seeds = {i for f, i in zip(marked, isl) if i in open_ids and region(f, True)}
	dead |= {f for f, i in zip(marked, isl) if i in seeds}
	dead = list(dead)
	if dead:
		bmesh.ops.delete(bm, geom=dead, context="FACES")
	bm.faces.index_update()
	# check: no open marking-colour sheet may be left whose centre lies in a marking's extent (any distance from its plane)
	rest = []
	for f in bm.faces:
		uv = sum((l[uvl].uv for l in f.loops), start=f.loops[0][uvl].uv * 0) / len(f.loops)
		row = int((1.0 - uv.y) * size)
		if row < pj["swatch_rows"] * sp and ((row // sp) * per_row + int(uv.x * size) // sp) in idx_names:
			rest.append(f)
	if rest:
		risl, ropen = open_sheets(rest)
		bad = 0
		for f, i in zip(rest, risl):
			if i in ropen:
				p = np.asarray(mw @ f.calc_center_median(), dtype=np.float64)
				if any(abs((p - c) @ u) < ext and abs((p - c) @ up) < ext for c, u, up, n, ext, _ in regs):
					bad += 1
		if bad:
			log("WARNING: decals: %s still has %d leftover marking-colour sheet faces inside a marking's extent (check_attached.py will FAIL them)" % (ob.name, bad))
	keep = {f.index for f in bm.faces if region(f)}
	bm.to_mesh(ob.data)
	bm.free()
	log("decals: %s -%d faces, %d faces in marking regions" % (ob.name, len(dead), len(keep)))
	return keep


def unwrap(uniq, cfg, mark_faces=None):
	uc = cfg["unwrap"]
	bpy.ops.object.select_all(action="DESELECT")
	for ob in uniq:
		me = ob.data
		pal = [tuple(l.uv) for l in me.uv_layers[0].data]
		while len(me.uv_layers):
			me.uv_layers.remove(me.uv_layers[0])
		at = me.uv_layers.new(name="atlas")
		pl = me.uv_layers.new(name="palette")
		pl.data.foreach_set("uv", np.array(pal, dtype=np.float32).ravel())
		me.uv_layers.active = at
		ob.select_set(True)
	bpy.context.view_layer.objects.active = uniq[0]
	bpy.context.scene.tool_settings.use_uv_select_sync = True
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(uc["angle_limit_deg"]), island_margin=0.0, area_weight=0.0,
							 correct_aspect=True, scale_to_bounds=False)
	bpy.ops.uv.average_islands_scale()
	bpy.ops.object.mode_set(mode="OBJECT")
	# texel density weights per island
	islands = 0
	for ob in uniq:
		f_node = node_key(ob.name, uc["density"])
		bm = bmesh.new()
		bm.from_mesh(ob.data)
		uvl = bm.loops.layers.uv["atlas"]
		for isl in bmesh_utils.bmesh_linked_uv_islands(bm, uvl):
			islands += 1
			area = sum(f.calc_area() for f in isl)
			nz = sum(f.normal.z * f.calc_area() for f in isl) / max(area, 1e-9)
			s = f_node * (uc["down_facing"] if nz < -0.35 else 1.0)
			mf = (mark_faces or {}).get(ob.name)
			if mf and area < uc["marking_island_max_m2"] and any(f.index in mf for f in isl):
				s *= uc["marking_density"]  # small marked faces (turret bin, plates) get finer texels
			if area < 1e-5:  # degenerate (zero-area) faces: average_islands_scale can blow them up to the whole tile
				s = 0.0
			if s == 1.0:
				continue
			loops = [l for f in isl for l in f.loops]
			c = sum((l[uvl].uv for l in loops), start=loops[0][uvl].uv * 0) / len(loops)
			for l in loops:
				l[uvl].uv = c + (l[uvl].uv - c) * s
		bm.to_mesh(ob.data)
		bm.free()
	# fit everything into the unit tile first (pack_islands packs per closest UDIM tile)
	lo, hi = np.array([1e9, 1e9]), np.array([-1e9, -1e9])
	for ob in uniq:
		buf = np.empty(len(ob.data.loops) * 2, dtype=np.float32)
		ob.data.uv_layers["atlas"].data.foreach_get("uv", buf)
		buf = buf.reshape(-1, 2)
		lo, hi = np.minimum(lo, buf.min(0)), np.maximum(hi, buf.max(0))
	k = 0.98 / float((hi - lo).max())
	for ob in uniq:
		buf = np.empty(len(ob.data.loops) * 2, dtype=np.float32)
		ob.data.uv_layers["atlas"].data.foreach_get("uv", buf)
		buf = ((buf.reshape(-1, 2) - lo) * k + 0.01).astype(np.float32)
		ob.data.uv_layers["atlas"].data.foreach_set("uv", buf.ravel())
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.object.mode_set(mode="OBJECT")
	margin = cfg["padding_px"] / float(SIZE)
	kw = dict(udim_source="CLOSEST_UDIM", rotate=True, margin_method="ADD", margin=margin, shape_method="CONCAVE", scale=True)  # FRACTION collapses islands in 5.3
	props = bpy.ops.uv.pack_islands.get_rna_type().properties.keys()
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.uv.pack_islands(**{k: v for k, v in kw.items() if k in props})
	bpy.ops.object.mode_set(mode="OBJECT")
	# Blender 5.3 packs the islands into a square larger than the unit tile here (seen: 1.73-1.75): scale the result
	# back into [0, 1] and repack once with the margin grown by that factor, so the gap is padding_px at the end
	ext = uv_extent(uniq)
	if ext > 1.0005:
		bpy.ops.object.mode_set(mode="EDIT")
		kw["margin"] = margin * ext
		bpy.ops.uv.pack_islands(**{k: v for k, v in kw.items() if k in props})
		bpy.ops.object.mode_set(mode="OBJECT")
		ext = uv_extent(uniq)
		for ob in uniq:
			buf = np.empty(len(ob.data.loops) * 2, dtype=np.float32)
			ob.data.uv_layers["atlas"].data.foreach_get("uv", buf)
			ob.data.uv_layers["atlas"].data.foreach_set("uv", (buf / ext).astype(np.float32))
	log("pack extent %.3f, gap ~%.1f px" % (ext, margin * (ext if ext > 1.0005 else 1.0) / ext * SIZE))
	# texel density of full-weight faces (px per m)
	dens, used = [], []
	for ob in uniq:
		if node_key(ob.name, uc["density"]) != 1.0:
			continue
		me = ob.data
		nf = len(me.polygons)
		area = np.empty(nf, dtype=np.float32); me.polygons.foreach_get("area", area)
		ls = np.empty(nf, dtype=np.int32); me.polygons.foreach_get("loop_start", ls)
		lt = np.empty(nf, dtype=np.int32); me.polygons.foreach_get("loop_total", lt)
		nrm = np.empty(nf * 3, dtype=np.float32); me.polygons.foreach_get("normal", nrm)
		uv = np.empty(len(me.loops) * 2, dtype=np.float32); me.uv_layers["atlas"].data.foreach_get("uv", uv)
		uv = uv.reshape(-1, 2)
		nxt = np.arange(len(me.loops))
		for s0, t in zip(ls, lt):
			nxt[s0:s0 + t] = np.roll(np.arange(s0, s0 + t), -1)
		cross = uv[:, 0] * uv[nxt, 1] - uv[nxt, 0] * uv[:, 1]
		a2 = 0.5 * np.abs(np.add.reduceat(cross, ls))
		ok = (area > 1e-4) & (nrm.reshape(-1, 3)[:, 2] > -0.35)
		dens.extend(list(np.sqrt(a2[ok] / area[ok]) * SIZE))
		used.append(float(a2.sum()))
	d = float(np.median(dens))
	log("unwrap: %d islands, density %.0f px/m (%.1f mm/px), full-weight meshes use %.0f %% of the atlas" % (islands, d, 1000.0 / d, 100 * sum(used)))
	if os.environ.get("UNWRAP_DEBUG"):
		for ob in uniq:
			me = ob.data
			uv = np.empty(len(me.loops) * 2, dtype=np.float32); me.uv_layers["atlas"].data.foreach_get("uv", uv)
			uv = uv.reshape(-1, 2)
			ls = np.empty(len(me.polygons), dtype=np.int32); me.polygons.foreach_get("loop_start", ls)
			lt = np.empty(len(me.polygons), dtype=np.int32); me.polygons.foreach_get("loop_total", lt)
			ar = np.empty(len(me.polygons), dtype=np.float32); me.polygons.foreach_get("area", ar)
			nxt = np.arange(len(me.loops))
			for s0, t in zip(ls, lt):
				nxt[s0:s0 + t] = np.roll(np.arange(s0, s0 + t), -1)
			a2 = 0.5 * np.abs(np.add.reduceat(uv[:, 0] * uv[nxt, 1] - uv[nxt, 0] * uv[:, 1], ls))
			log("UVDBG %-28s faces %5d area3d %7.2f uvarea %.4f maxface_uv %.5f bbox %s" % (ob.name, len(ar), ar.sum(), a2.sum(), a2.max(), np.round(np.ptp(uv, 0), 3)))
	if os.environ.get("UNWRAP_DEBUG"):
		big = []
		for ob in uniq:
			bm = bmesh.new(); bm.from_mesh(ob.data); uvl = bm.loops.layers.uv["atlas"]
			for isl in bmesh_utils.bmesh_linked_uv_islands(bm, uvl):
				uvs = np.array([tuple(l[uvl].uv) for f in isl for l in f.loops])
				ext_ = np.ptp(uvs, 0)
				big.append((float(ext_.max()), ob.name, len(isl), float(sum(f.calc_area() for f in isl))))
			bm.free()
		big.sort(reverse=True)
		for b_ in big[:8]:
			log("ISLAND bbox %.4f %s faces %d area3d %.3f" % b_)
	if os.environ.get("UNWRAP_ONLY"):
		raise SystemExit(0)
	return islands, d


def uv_extent(obs):
	ext = 0.0
	for ob in obs:
		buf = np.empty(len(ob.data.loops) * 2, dtype=np.float32)
		ob.data.uv_layers["atlas"].data.foreach_get("uv", buf)
		ext = max(ext, float(buf.max()))
	return ext


def copy_atlas(src, dst):
	me = dst.data
	pal = [tuple(l.uv) for l in me.uv_layers[0].data]
	while len(me.uv_layers):
		me.uv_layers.remove(me.uv_layers[0])
	at = me.uv_layers.new(name="atlas")
	pl = me.uv_layers.new(name="palette")
	pl.data.foreach_set("uv", np.array(pal, dtype=np.float32).ravel())
	buf = np.empty(len(src.data.loops) * 2, dtype=np.float32)
	src.data.uv_layers["atlas"].data.foreach_get("uv", buf)
	at.data.foreach_set("uv", buf)


# ------------------------------------------------------------------------------------------------ bake

def setup_cycles(cfg):
	S = bpy.context.scene
	try:
		S.render.engine = "CYCLES"
	except TypeError as e:
		log("engine", e)
	S.cycles.device = "CPU"
	if A.device != "CPU":
		try:
			prefs = bpy.context.preferences.addons["cycles"].preferences
			prefs.compute_device_type = A.device
			prefs.get_devices()
			for d in prefs.devices:
				d.use = d.type == A.device
			S.cycles.device = "GPU"
		except Exception as e:
			log("GPU unavailable:", e)
	S.cycles.seed = cfg["bake"]["seed"]
	S.cycles.use_animated_seed = False
	S.cycles.use_denoising = False
	S.render.bake.margin = 0
	S.render.bake.use_clear = False
	S.world = bpy.data.worlds.new("bake_world")
	S.world.use_nodes = True


def bake_material():
	mat = bpy.data.materials.new("bake_mat")
	mat.use_nodes = True
	nt = mat.node_tree
	for n in list(nt.nodes):
		nt.nodes.remove(n)
	out = nt.nodes.new("ShaderNodeOutputMaterial")
	em = nt.nodes.new("ShaderNodeEmission")
	em.inputs["Strength"].default_value = 1.0
	nt.links.new(em.outputs[0], out.inputs["Surface"])
	tex = nt.nodes.new("ShaderNodeTexImage")
	nt.nodes.active = tex
	return mat, em, tex


def set_pass(mat, em, kind, cfg):
	nt = mat.node_tree
	for n in list(nt.nodes):
		if n.type not in ("OUTPUT_MATERIAL", "EMISSION", "TEX_IMAGE"):
			nt.nodes.remove(n)
	inp = em.inputs["Color"]
	bc = cfg["bake"]
	if kind == "cov":
		inp.default_value = (1, 1, 1, 1)
	elif kind == "puv":
		uv = nt.nodes.new("ShaderNodeUVMap")
		uv.uv_map = "palette"
		nt.links.new(uv.outputs[0], inp)
	elif kind in ("vcol", "valpha"):
		at = nt.nodes.new("ShaderNodeVertexColor")
		at.layer_name = VCOL_NAME
		nt.links.new(at.outputs["Color" if kind == "vcol" else "Alpha"], inp)
	elif kind in ("pos", "nrm"):
		g = nt.nodes.new("ShaderNodeNewGeometry")
		nt.links.new(g.outputs["Position" if kind == "pos" else "Normal"], inp)
	elif kind == "oid":
		oi = nt.nodes.new("ShaderNodeObjectInfo")
		nt.links.new(oi.outputs["Object Index"], inp)
	elif kind in ("ao", "cav"):
		ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
		ao.samples = 16
		ao.only_local = kind == "cav"
		ao.inputs["Distance"].default_value = bc["ao_distance"] if kind == "ao" else bc["cavity_distance"]
		nt.links.new(ao.outputs["AO"], inp)


PASSES = [("cov", 1), ("puv", 1), ("vcol", 1), ("valpha", 1), ("pos", 1), ("nrm", 1), ("oid", 1),
		  ("ao", "samples_ao"), ("cav", "samples_ao")]
CONFIG_PASSES = ("ao",)  # passes that see the other parts: baked per configuration (variants swapped in)


def free_cycles_device():
	"""Lets go of the GPU after the passes (composite and export don't render)."""
	bpy.context.scene.cycles.device = "CPU"
	bpy.context.preferences.addons["cycles"].preferences.compute_device_type = "NONE"


def bake_all(bake_obs, configs, all_obs, cfg, cache):
	"""Cycles passes as {name: array}, each saved to the cache. `cache` is a bake_guard.PassCache that the caller commits, or a
	directory (bake_group.py), which is committed here once every pass is done."""
	own = None
	if isinstance(cache, str):
		own = cache = bake_guard.PassCache(cache)
		own.begin()
	S = bpy.context.scene
	mat, em, tex = bake_material()
	saved = {}
	for ob in bake_obs:
		saved[ob.name] = list(ob.data.materials)
		ob.data.materials.clear()
		ob.data.materials.append(mat)
		ob.data.uv_layers.active = ob.data.uv_layers["atlas"]
		ob.data.uv_layers["atlas"].active_render = True
	out = {}
	for kind, smp in PASSES:
		t = time.time()
		img = bpy.data.images.new("bake_" + kind, SIZE, SIZE, alpha=True, float_buffer=True)
		img.colorspace_settings.name = "Non-Color"
		img.pixels.foreach_set(np.zeros(SIZE * SIZE * 4, dtype=np.float32))
		tex.image = img
		set_pass(mat, em, kind, cfg)
		S.cycles.samples = smp if isinstance(smp, int) else cfg["bake"][smp]
		groups = configs if kind in CONFIG_PASSES else [(bake_obs, all_obs)]
		for targets, visible in groups:
			for ob in all_obs:
				ob.hide_render = ob not in visible
			bpy.ops.object.select_all(action="DESELECT")
			for ob in targets:
				ob.select_set(True)
			bpy.context.view_layer.objects.active = targets[0]
			with bake_guard.scanned(cache.dir):  # out of GPU memory only shows in Cycles' output: stops at once
				bpy.ops.object.bake(type="EMIT", margin=0, use_clear=False, target="IMAGE_TEXTURES")
		px = np.empty(SIZE * SIZE * 4, dtype=np.float32)
		img.pixels.foreach_get(px)
		px = px.reshape(SIZE, SIZE, 4)
		arr = px[..., :3] if kind in ("puv", "vcol", "pos", "nrm") else px[..., 0]
		out[kind] = arr
		np.save(cache.tmp_path(kind), arr)
		bpy.data.images.remove(img)
		log("pass %-6s %5.1fs (%d groups)" % (kind, time.time() - t, len(groups)))
	for ob in all_obs:
		ob.hide_render = False
	for ob in bake_obs:
		ob.data.materials.clear()
		for m in saved[ob.name]:
			ob.data.materials.append(m)
	bpy.data.materials.remove(mat)
	if own:
		own.commit([k for k, _ in PASSES], None)
	return out


def edge_points(obs, cfg):
	"""Points every `step` m along the sharp edges of each mesh (dihedral > angle), world space at bake placement, with
	+1 convex / -1 concave. Per object, so a part's edges never wear the part next to it."""
	ec = cfg["edge_wear"]
	step, ang = ec["edge_step"], math.radians(ec["edge_angle_deg"])
	out = {}
	for i, ob in enumerate(obs):
		bm = bmesh.new()
		bm.from_mesh(ob.data)
		bm.transform(ob.matrix_world)
		bm.normal_update()
		pts, sgn = [], []
		for e in bm.edges:
			if len(e.link_faces) != 2:
				continue
			f1, f2 = e.link_faces
			a_ = f1.normal.angle(f2.normal, 0.0)
			if a_ < ang:
				continue
			convex = (f2.calc_center_median() - f1.calc_center_median()).dot(f1.normal) < 0
			v0, v1 = e.verts[0].co, e.verts[1].co
			n = max(1, int(math.ceil((v1 - v0).length / step)))
			for k in range(n + 1):
				pts.append(tuple(v0.lerp(v1, k / n)))
				sgn.append(1.0 if convex else -1.0)
		bm.free()
		out[i] = (np.array(pts, dtype=np.float32).reshape(-1, 3), np.array(sgn, dtype=np.float32))
	return out


def edge_distance(pos, oid, pts):
	"""Per texel: distance to the nearest sharp edge of its own object and that edge's sign."""
	from mathutils import kdtree
	dist = np.full(len(pos), 1e3, dtype=np.float32)
	sign = np.zeros(len(pos), dtype=np.float32)
	for i, (p, sg) in pts.items():
		m = np.nonzero(oid == i)[0]
		if len(p) == 0 or len(m) == 0:
			continue
		kd = kdtree.KDTree(len(p))
		for j, q in enumerate(p):
			kd.insert(q, j)
		kd.balance()
		pm = pos[m]
		for t, q in zip(m, pm):
			co, j, d = kd.find(q)
			dist[t] = d
			sign[t] = sg[j]
	return dist, sign


# ------------------------------------------------------------------------------------------------ noise (numpy)

def _hash(ix, iy, iz, seed):
	h = (ix.astype(np.uint32) * np.uint32(73856093)) ^ (iy.astype(np.uint32) * np.uint32(19349663)) \
		^ (iz.astype(np.uint32) * np.uint32(83492791)) ^ np.uint32(seed * 2654435761 % 4294967296)
	h ^= h >> np.uint32(13)
	h *= np.uint32(1274126177)
	h ^= h >> np.uint32(16)
	return (h & np.uint32(0xFFFFFF)).astype(np.float32) / float(0xFFFFFF)


def vnoise(p, seed):
	"""Value noise in [0,1] at points p (N,3), lattice 1."""
	f = np.floor(p)
	t = p - f
	t = t * t * (3 - 2 * t)
	i = f.astype(np.int64)
	out = np.zeros(len(p), dtype=np.float32)
	for dx in (0, 1):
		wx = t[:, 0] if dx else 1 - t[:, 0]
		for dy in (0, 1):
			wy = t[:, 1] if dy else 1 - t[:, 1]
			for dz in (0, 1):
				wz = t[:, 2] if dz else 1 - t[:, 2]
				out += wx * wy * wz * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
	return out


def fbm(p, scale, seed, octaves=4, aniso=(1.0, 1.0, 1.0)):
	q = p / (np.asarray(aniso, dtype=np.float32) * scale)
	tot, amp, norm = 0.0, 1.0, 0.0
	for o in range(octaves):
		tot = tot + amp * vnoise(q * (2.0 ** o) + 17.3 * o, seed + 101 * o)
		norm += amp
		amp *= 0.5
	return tot / norm


def contrast(n, k=1.6):
	return np.clip((n - 0.5) * k + 0.5, 0.0, 1.0)


# ------------------------------------------------------------------------------------------------ markings

SEG = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc",
	   "8": "abcdefg", "9": "abcdfg"}
# stroke centre lines of a 8 x 14 cell digit (stroke 2 cells, same layout as build_tank.TankBuilder.number), x right, y up
SEG_LINES = {"a": ((1, 13), (7, 13)), "d": ((1, 1), (7, 1)), "g": ((1, 7), (7, 7)), "f": ((1, 7), (1, 13)),
			 "e": ((1, 1), (1, 7)), "b": ((7, 7), (7, 13)), "c": ((7, 1), (7, 7))}


def marking_defs(base_obs, parts):
	"""Markings of the spec (paint.markings) and the variants spec (hulls / turrets / kits .markings), in bake world
	space, each with the object it is painted on."""
	from mathutils import Vector
	out = []

	def add(lst, kind, obj, mat):
		for m in lst:
			d = dict(m)
			d["kind"] = kind
			d["obj"] = obj
			d["c"] = tuple(mat @ Vector(m["c"]))
			d["u"] = tuple((mat.to_3x3() @ Vector(m["u"])).normalized())
			d["up"] = tuple((mat.to_3x3() @ Vector(m["up"])).normalized())
			out.append(d)

	def add_all(mk, default_obj, mat, node_map=None):
		for kind, key, dflt in (("cross", "crosses", "Hull"), ("number", "numbers", "Turret"), ("star", "stars", "Hull")):
			for m in mk.get(key, []):
				obj = default_obj or (node_map or {}).get(m.get("node", dflt), m.get("node", dflt))
				add([m], kind, obj, mat)
	I4 = Matrix.Identity(4)
	sp = rp("assets/source/tanks/specs/%s.json" % TANK)
	if os.path.exists(sp):
		add_all(json.load(open(sp))["paint"].get("markings", {}), None, I4)
	vp = rp("assets/source/tanks/specs/%s_variants.json" % TANK)
	if os.path.exists(vp):
		vs = json.load(open(vp))
		for v, h in vs.get("hulls", {}).items():
			if isinstance(h, dict):
				add_all(h.get("markings", {}), "Hull_" + v, I4)
		for v, t in vs.get("turrets", {}).items():
			if isinstance(t, dict):
				add_all(t.get("markings", {}), "Turret_" + v, I4)
		for k, kit in vs.get("kits", {}).items():
			att = base_obs.get(kit.get("attach", "Hull"))
			mat = att.matrix_world.copy() if att is not None else I4
			add_all(kit.get("markings", {}), "Kit_" + k, mat)
	return out


def _seg_dist(x, y, a, b):
	ax, ay = a
	bx, by = b
	dx, dy = bx - ax, by - ay
	t = np.clip(((x - ax) * dx + (y - ay) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
	return np.hypot(x - ax - t * dx, y - ay - t * dy)


def marking_sdf(m, x, y):
	"""Signed distances (m) in the marking frame: (fill, outline) shapes; < 0 inside. x along u, y along up."""
	if m["kind"] == "cross":  # Balkenkreuz as built: 13-cell cross, 5-cell arms, 1-cell outline, size = 15 cells
		cell = m["size"] / 15.0
		def box(hx, hy):
			qx, qy = np.abs(x) - hx, np.abs(y) - hy
			return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0)
		d = np.minimum(box(6.5 * cell, 2.5 * cell), box(2.5 * cell, 6.5 * cell))
		return d, d - cell
	if m["kind"] == "star":  # five-point star, circumradius size / 2
		R = m["size"] / 2.0
		ri = R * 0.382
		pts = [((R if k % 2 == 0 else ri) * math.cos(math.pi / 2 + k * math.pi / 5),
				(R if k % 2 == 0 else ri) * math.sin(math.pi / 2 + k * math.pi / 5)) for k in range(10)]
		d = np.full(len(x), 1e3, dtype=np.float32)
		inside = np.zeros(len(x), dtype=bool)
		for i in range(10):
			a, b = pts[i], pts[(i + 1) % 10]
			d = np.minimum(d, _seg_dist(x, y, a, b))
			cr = ((a[1] > y) != (b[1] > y)) & (x < a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1] + 1e-12))
			inside ^= cr
		d = np.where(inside, -d, d)
		return d, d + 1e3  # no outline
	# number: plain stencil-like sans digits as rounded strokes (centre lines in a 0.55 x 1 box), outline follows the glyph
	h = m["height"]
	sw = DIGIT_STROKE * h
	d = np.full(len(x), 1e3, dtype=np.float32)
	n = len(m["text"])
	pitch = DIGIT_PITCH * h
	x0 = -((n - 1) * pitch + 0.55 * h) / 2.0
	for i, ch in enumerate(m["text"]):
		for line in DIGITS[ch]:
			for a, b in zip(line[:-1], line[1:]):
				pa = (x0 + i * pitch + a[0] * h, (a[1] - 0.5) * h)
				pb = (x0 + i * pitch + b[0] * h, (b[1] - 0.5) * h)
				d = np.minimum(d, _seg_dist(x, y, pa, pb) - sw)
	return d, d - DIGIT_OUTLINE * h


DIGIT_STROKE, DIGIT_OUTLINE, DIGIT_PITCH = 0.08, 0.045, 0.78
DIGITS = {
	"0": [[(0, .15), (0, .85), (.1, 1), (.45, 1), (.55, .85), (.55, .15), (.45, 0), (.1, 0), (0, .15)]],
	"1": [[(.12, .78), (.36, 1), (.36, 0)]],
	"2": [[(0, .82), (.1, 1), (.45, 1), (.55, .85), (.55, .62), (0, 0), (.55, 0)]],
	"3": [[(0, 1), (.55, 1), (.22, .6), (.42, .58), (.55, .42), (.55, .15), (.45, 0), (.1, 0), (0, .12)]],
	"4": [[(.42, 0), (.42, 1), (0, .32), (.55, .32)]],
	"5": [[(.53, 1), (.05, 1), (0, .56), (.4, .6), (.55, .45), (.55, .15), (.45, 0), (.1, 0), (0, .12)]],
	"6": [[(.48, 1), (.14, .74), (0, .42), (0, .15), (.1, 0), (.45, 0), (.55, .15), (.55, .4), (.45, .55), (.1, .55), (0, .42)]],
	"7": [[(0, 1), (.55, 1), (.16, 0)]],
	"8": [[(.12, .55), (0, .42), (0, .13), (.1, 0), (.45, 0), (.55, .13), (.55, .42), (.43, .55), (.12, .55),
		   (.03, .66), (.03, .9), (.12, 1), (.43, 1), (.52, .9), (.52, .66), (.43, .55)]],
	"9": [[(.07, 0), (.41, .26), (.55, .58), (.55, .85), (.45, 1), (.1, 1), (0, .85), (0, .6), (.1, .45), (.45, .45), (.55, .58)]],
}


def detail_sample(img, pos, nrm, scale_m, vertical=False):
	"""Triplanar bilinear sample of a tiling grey detail image (H, W) at world positions; vertical=True keeps the image's
	vertical axis along world z on side faces (streaks run down)."""
	h, w = img.shape[:2]

	def samp(u, v):
		x = (u / scale_m) * w
		y = (v / scale_m) * h
		x0 = np.floor(x).astype(np.int64)
		y0 = np.floor(y).astype(np.int64)
		fx = (x - x0)[:, None] if img.ndim == 3 else (x - x0)
		fy = (y - y0)[:, None] if img.ndim == 3 else (y - y0)
		x0 %= w; y0 %= h
		x1 = (x0 + 1) % w; y1 = (y0 + 1) % h
		return (img[y0, x0] * (1 - fx) * (1 - fy) + img[y0, x1] * fx * (1 - fy) + img[y1, x0] * (1 - fx) * fy + img[y1, x1] * fx * fy)
	an = np.abs(nrm) ** 4
	an /= an.sum(1, keepdims=True)
	sx = samp(pos[:, 1], -pos[:, 2])
	sy = samp(pos[:, 0] + 0.37, -pos[:, 2])
	sz = samp(pos[:, 0], pos[:, 1])
	if img.ndim == 3:
		return sx * an[:, 0:1] + sy * an[:, 1:2] + sz * an[:, 2:3]
	return sx * an[:, 0] + sy * an[:, 1] + sz * an[:, 2]


def load_detail(name):
	path = rp(os.path.join("assets/textures/tanks/detail", name))
	img = bpy.data.images.load(path)
	img.colorspace_settings.name = "Non-Color"
	w, h = img.size
	px = np.empty(w * h * 4, dtype=np.float32)
	img.pixels.foreach_get(px)
	bpy.data.images.remove(img)
	px = px.reshape(h, w, 4)[::-1]  # row 0 = top, like the file
	return px[..., :3] if px[..., :3].std(axis=2).mean() > 0.01 else px[..., 0]


# ------------------------------------------------------------------------------------------------ fill / save

def push_pull(img, mask):
	"""Fill pixels outside mask from the nearest covered ones (coverage-weighted pyramid), keeps covered ones."""
	if img.ndim == 2:
		return push_pull(img[..., None], mask)[..., 0]
	levels = []
	w = mask.astype(np.float32)
	c = img * w[..., None]
	while c.shape[0] > 1:
		levels.append((c, w))
		h = c.shape[0] // 2
		c = c.reshape(h, 2, h, 2, -1).sum(axis=(1, 3))
		w = w.reshape(h, 2, h, 2).sum(axis=(1, 3))
		nz = w > 0
		c[nz] /= w[nz][:, None]
		w = np.minimum(w, 1.0)
		c = c * w[..., None]
	fill = c / np.maximum(w, 1e-6)[..., None]
	for c, w in reversed(levels):
		up = np.repeat(np.repeat(fill, 2, axis=0), 2, axis=1)
		val = np.where(w[..., None] > 0, c / np.maximum(w, 1e-6)[..., None], 0)
		fill = val * w[..., None] + up * (1 - w[..., None])
	out = img.copy()
	out[~mask] = fill[~mask]
	return out


def soften_boundaries(img, cov, pid, radius):
	"""Antialias hard paint boundaries (tyre / disc, hub, swatch edges): texels within `radius` px of a texel with
	another paint id (same island: both covered) take a box blur of the covered neighbourhood. Markings (-2) untouched."""
	edge = np.zeros(pid.shape, dtype=bool)
	for dy, dx in ((0, 1), (1, 0)):
		a, b = pid, np.roll(pid, (-dy, -dx), (0, 1))
		ca, cb = cov, np.roll(cov, (-dy, -dx), (0, 1))
		e = (a != b) & ca & cb & (a >= 0) & (b >= 0)
		edge |= e | np.roll(e, (dy, dx), (0, 1))
	for _ in range(max(0, radius - 1)):
		edge = edge | np.roll(edge, 1, 0) | np.roll(edge, -1, 0) | np.roll(edge, 1, 1) | np.roll(edge, -1, 1)
	edge &= cov & (pid >= 0)
	w = cov.astype(np.float32)
	acc = np.zeros_like(img)
	wacc = np.zeros_like(w)
	r = radius
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			acc += np.roll(img * w[..., None], (dy, dx), (0, 1))
			wacc += np.roll(w, (dy, dx), (0, 1))
	blur = acc / np.maximum(wacc, 1e-6)[..., None]
	out = img.copy()
	out[edge] = blur[edge]
	return out


def save_png(arr, path):
	"""arr: (H,W,3) values 0..1 as they go into the file (no colour conversion), Blender row order."""
	h, w = arr.shape[:2]
	q = np.round(np.clip(arr, 0, 1) * 255.0) / 255.0  # quantise once here, so the file does not depend on Blender's rounding
	rgba = np.ones((h, w, 4), dtype=np.float32)
	rgba[..., :3] = q
	img = bpy.data.images.new(os.path.basename(path), w, h, alpha=False)
	img.colorspace_settings.name = "Non-Color"
	img.pixels.foreach_set(rgba.ravel())
	os.makedirs(os.path.dirname(path), exist_ok=True)
	img.filepath_raw = path
	img.file_format = "PNG"
	img.save()
	return img


def downsample(arr, n):
	f = arr.shape[0] // n
	return arr.reshape(n, f, n, f, -1).mean(axis=(1, 3))


# ------------------------------------------------------------------------------------------------ composite

def load_palette():
	pj = json.load(open(rp("assets/source/tanks/palette.json")))
	img = bpy.data.images.load(rp("assets/textures/tanks/palette.png"))
	img.colorspace_settings.name = "Non-Color"
	w, h = img.size
	px = np.empty(w * h * 4, dtype=np.float32)
	img.pixels.foreach_get(px)
	px = px.reshape(h, w, 4)[..., :3]  # sRGB values, row 0 = bottom
	bpy.data.images.remove(img)
	return pj, px


def classify(puv, pj, ppx):
	"""Per texel: swatch name ('' = camo region), palette colour (linear), worn-twin flag."""
	size = pj["size"]
	sp = pj["swatch_px"]
	per_row = size // sp
	u = np.clip((puv[:, 0] * size).astype(np.int64), 0, size - 1)
	vb = np.clip((puv[:, 1] * size).astype(np.int64), 0, size - 1)  # from the bottom
	row_top = size - 1 - vb
	off = pj["edge_wear"]["swatch_index_offset"]
	names = [""] * 4097
	worn = np.zeros(4097, dtype=bool)
	for nm, s in pj["swatches"].items():
		names[s["index"]] = nm
	for nm, s in pj["swatches"].items():
		if not names[s["index"] + off]:
			names[s["index"] + off] = nm
			worn[s["index"] + off] = True
	in_sw = row_top < pj["swatch_rows"] * sp
	idx = np.where(in_sw, (row_top // sp) * per_row + u // sp, 4096)
	lut = np.array(names, dtype="U40")
	col = lin(ppx[vb, u] * 255.0)
	# camo region: bilinear (the palette's camo slots are ~4 cm per pixel; nearest gives stair-stepped patch edges)
	# edge-wear twins (round 2): the builder's pale bevel strips are dropped, the bake does its own edge wear.
	# swatch twins -> the base swatch colour; camo twins (half-size copies in the slot-3 area) -> the same spot of the
	# full-size slot
	for nm, s_ in pj["swatches"].items():
		t = idx == s_["index"] + off
		if t.any() and worn[s_["index"] + off]:
			col[t] = lin(s_["srgb"])
	cr = idx == 4096
	if cr.any():
		ew = pj["edge_wear"]
		uu = puv[cr, 0] * size
		vt = (1.0 - puv[cr, 1]) * size  # rows from the top
		tx0, ty0 = ew["camo_origin_px"]
		tw, th = ew["camo_slot_px"]
		k = ew["camo_slots_per_row"]
		sw_, sh_ = pj["camo_slot_px"]
		ox, oy = pj["camo_slots_origin_px"]
		twin = (uu >= tx0) & (uu < tx0 + k * tw) & (vt >= ty0) & (vt < ty0 + 2 * th)
		slot = ((uu - tx0) // tw).astype(np.int64) + k * ((vt - ty0) // th).astype(np.int64)
		per_row = size // sw_
		lx, ly = (uu - tx0) % tw * (sw_ / tw), (vt - ty0) % th * (sh_ / th)
		nu = np.where(twin, ox + (slot % per_row) * sw_ + lx, uu)
		nv = np.where(twin, oy + (slot // per_row) * sh_ + ly, vt)
		x = nu - 0.5
		y = (size - nv) - 0.5
		x0 = np.clip(np.floor(x).astype(np.int64), 0, size - 2)
		y0 = np.clip(np.floor(y).astype(np.int64), 0, size - 2)
		fx = np.clip(x - x0, 0, 1)[:, None]
		fy = np.clip(y - y0, 0, 1)[:, None]
		c = (ppx[y0, x0] * (1 - fx) * (1 - fy) + ppx[y0, x0 + 1] * fx * (1 - fy)
			 + ppx[y0 + 1, x0] * (1 - fx) * fy + ppx[y0 + 1, x0 + 1] * fx * fy)
		col[cr] = lin(c * 255.0)
	return lut[idx], col, worn[idx]


def composite(P, cfg, density, oid_names, out_dir):
	t0 = time.time()
	pj, ppx = load_palette()
	cov = P["cov"] > 0.5
	n_cov = int(cov.sum())
	I = np.nonzero(cov.ravel())
	g = lambda k: P[k].reshape(SIZE * SIZE, -1)[I] if P[k].ndim == 3 else P[k].ravel()[I]
	puv, vcol, valpha, pos, nrm = g("puv"), g("vcol"), g("valpha"), g("pos"), g("nrm")
	ao, cav = g("ao"), g("cav")
	# round 3: floor the baked occlusion. Deep pockets (lower hull behind the running gear, under fenders) bake to ~0,
	# and the game adds SSAO + the ORM AO on top: without a floor they went black on screen (pz4g, critic round 2).
	# Tight contact AO stays (it is the low end that is lifted, not the gradient near fittings).
	af = cfg["ao"]
	ao_f = af["floor"] + (1.0 - af["floor"]) * ao
	cav_f = af["cavity_floor"] + (1.0 - af["cavity_floor"]) * cav
	oid = np.round(g("oid")).astype(np.int64)
	nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-6)
	z = pos[:, 2]
	nz = nrm[:, 2]
	N = len(z)
	name, pal_col, worn_twin = classify(puv, pj, ppx)
	node = np.array(oid_names, dtype="U40")[np.clip(oid, 0, len(oid_names) - 1)]
	pc, wc, ec, sc = cfg["paint"], cfg["weather"], cfg["edge_wear"], cfg["surface"]
	log("composite: %d texels (%.0f %% of the atlas)" % (N, 100.0 * N / SIZE / SIZE))

	# ---- paint colour
	base_name = cfg.get("base_swatch")
	camo_region = name == ""
	for a_, b_ in pc.get("remap", {}).items():  # e.g. olive_drab_worn (the builder's worn bands) -> olive_drab
		name[name == a_] = b_
	paint = pal_col.copy()
	for nm, srgb in pc["tones"].items():
		if nm not in pj["swatches"]:
			continue
		m = name == nm
		paint[m] = lin(srgb)
	# camo region from the palette: re-tone by the ratio of the new to the old base tone
	if camo_region.any() and base_name in pc["tones"]:
		ratio = lin(pc["tones"][base_name]) / np.maximum(lin(pj["swatches"][base_name]["srgb"]), 1e-4)
		# map each of the three German tones by its own ratio (nearest palette tone)
		tones = [t for t in ("dunkelgelb", "olivgruen", "rotbraun", base_name) if t in pj["swatches"] and t in pc["tones"]]
		src = np.stack([lin(pj["swatches"][t]["srgb"]) for t in tones])
		dst = np.stack([lin(pc["tones"][t]) for t in tones])
		pcol = pal_col[camo_region]
		d = ((pcol[:, None, :] - src[None]) ** 2).sum(-1)
		w = np.exp(-d / 0.002)
		w /= w.sum(1, keepdims=True)
		# sharpen the palette's soft, low-res patch edges (feather ~5 cm instead of 15-20) and paint the pure tones
		cs = pc.get("camo_sharpen", [0.35, 0.65])
		w = sstep(cs[0], cs[1], w) + 1e-4
		w /= w.sum(1, keepdims=True)
		paint[camo_region] = (w[..., None] * dst[None]).sum(1)
	is_base = camo_region | (name == base_name)
	camo_ok = is_base & ~np.isin(node, pc["camo_exclude_nodes"])

	def grade(c):
		gr = pc["grade"]
		lum = c @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
		return (lum[:, None] + (c - lum[:, None]) * gr["saturation"]) * gr["value"]
	markings = np.isin(name, pc["markings"])
	# painted markings (crisp, from the spec) replace the builder's bitmap-geometry decals: decal texels in a marking's
	# region take the paint of the surface under them, then the marking is drawn over both by its signed distance
	mark_a = np.zeros(N, dtype=np.float32)
	mark_c = np.zeros((N, 3), dtype=np.float32)
	px_m = 1.0 / density
	tones = pc["tones"]
	mcol = lambda nm: lin(tones.get(nm, pj["swatches"][nm]["srgb"]))
	for m in P.get("markings", []):
		if m["obj"] not in oid_names:
			continue
		oi = oid_names.index(m["obj"])
		c, u, up = (np.asarray(m[k], dtype=np.float32) for k in ("c", "u", "up"))
		n = np.cross(u, up)
		ext = (m.get("size") or m.get("height", 0.2) * (len(m.get("text", "")) * 0.9 + 0.4)) * 0.75 + 0.06
		sel = np.nonzero((oid == oi) & (np.abs(pos - c).max(1) < ext + 0.1))[0]
		rel = pos[sel] - c
		x, y, dz = rel @ u, rel @ up, rel @ n
		sel2 = (np.abs(x) < ext) & (np.abs(y) < ext) & (np.abs(dz) < 0.045) & ((nrm[sel] @ n) > (0.6 if m["kind"] == "star" else 0.93))
		sel, x, y = sel[sel2], x[sel2], y[sel2]
		if len(sel) == 0:
			continue
		dec = markings[sel]
		if dec.any() and (~dec).any():
			from mathutils import kdtree
			base_i = sel[~dec]
			kd = kdtree.KDTree(len(base_i))
			for j, q in enumerate(pos[base_i] - n * 0.0):
				kd.insert(q, j)
			kd.balance()
			for t in sel[dec]:
				_, j, _ = kd.find(pos[t] - n * 0.006)
				paint[t] = paint[base_i[j]]
				camo_region[t] = camo_region[base_i[j]]
				name[t] = name[base_i[j]]
		d_fill, d_line = marking_sdf(m, x, y)
		a_fill = np.clip(0.5 - d_fill / px_m, 0, 1)
		a_line = np.clip(0.5 - d_line / px_m, 0, 1)
		if m["kind"] == "star":
			col_f, col_l = mcol(m.get("paint", "white")), None
		elif m["kind"] == "cross":
			col_f, col_l = mcol("black"), mcol("white")
		else:
			col_f, col_l = mcol(m.get("fill", "black")), mcol(m.get("outline", "white"))
		if col_l is not None:
			a_l = np.clip(a_line - a_fill, 0, 1)
			mark_c[sel] = mark_c[sel] * (1 - a_line[:, None]) + col_l * a_l[:, None] + col_f * a_fill[:, None]
			mark_a[sel] = np.maximum(mark_a[sel], a_line)
		else:
			mark_c[sel] = mark_c[sel] * (1 - a_fill[:, None]) + col_f * a_fill[:, None]
			mark_a[sel] = np.maximum(mark_a[sel], a_fill)
	markings = np.isin(name, pc["markings"]) | (mark_a > 0.5)
	is_base = camo_region | (name == base_name)
	camo_ok = is_base & ~np.isin(node, pc["camo_exclude_nodes"])

	# per-node world shift for the camo / noise (turret pattern not continuous with the hull)
	def shifted(shift_cfg):
		p = pos.copy()
		for nd, sh in shift_cfg.items():
			ids = [i for i, n in enumerate(oid_names) if n == nd or n.startswith(nd + "_")]
			p[np.isin(oid, ids)] += np.asarray(sh, dtype=np.float32)
		return p

	def camo_paint(paint_in, opt):
		if opt.get("kind", "none") == "none":
			return paint_in
		p = shifted(opt.get("node_shift", {}))
		out = paint_in.copy()
		cols = opt["colours"]
		colour = lambda c: lin(pc["tones"].get(c, pj["swatches"].get(c, {}).get("srgb", [0, 0, 0]))) if isinstance(c, str) else lin(c)
		if "base" in cols:
			bc = colour(cols["base"])
			out[camo_ok] = bc
		for key in ("a", "b"):
			if key not in opt:
				continue
			o = opt[key]
			warp = fbm(p, o["scale"] * 1.7, o["seed"] + 7, 2) - 0.5
			q = p + warp[:, None] * o["warp"] * o["scale"]
			n = fbm(q, o["scale"], o["seed"], 4)
			if opt["kind"] == "spray3":
				n = 1.0 - np.abs(2.0 * n - 1.0)  # ridged: winding bands
			m = sstep(o["threshold"][0], o["threshold"][1], n) * camo_ok
			c = colour(cols[key])
			out = out * (1 - m[:, None]) + c[None] * m[:, None]
		return out

	def with_marks(c):
		return c * (1 - mark_a[:, None]) + mark_c * mark_a[:, None]
	albedos = {"albedo": grade(with_marks(paint)), "albedo_camo": grade(with_marks(camo_paint(paint, cfg["camo_option"])))}

	# ---- masks shared by both albedos
	nw = fbm(pos, wc["dust_scale"], 3, 4)  # weather breakup
	panel = _hash(oid, np.round(nrm[:, 0] * 3).astype(np.int64) + 5, np.round(nrm[:, 1] * 3).astype(np.int64) + np.round(nrm[:, 2] * 3).astype(np.int64) * 7 + 50, 9)
	mott = fbm(pos, pc["mottle"]["scale"], 4, 3)
	shade = (1.0 + (panel - 0.5) * 2 * pc["panel_variation"]) * (1.0 + (mott - 0.5) * 2 * pc["mottle"]["amount"])
	up = sstep(0.45, 0.95, nz)
	vertical = 1.0 - sstep(0.35, 0.75, np.abs(nz))
	# edges: 1 - dot(bevel normal, normal); convex where the cavity AO is open
	te = time.time()
	edist, esign = edge_distance(pos, oid, P["edge_pts"])
	log("edge distance %.1fs" % (time.time() - te))
	edge = 1.0 - sstep(ec["edge_width"][0], ec["edge_width"][1], edist)
	convex = edge * (esign > 0)
	# concave: mesh edges that fold inward, plus inside corners between separate parts (cavity AO, open hidden faces excluded)
	concave = np.maximum((1.0 - sstep(0.0, ec["weld_width"], edist)) * (esign < 0),
						 sstep(0.35, 0.75, 1.0 - cav) * sstep(0.02, 0.1, cav) * sstep(0.3, 0.6, ao))
	en = fbm(pos, ec["noise_scale"], 21, 4)
	en2 = fbm(pos, ec["noise_scale"] * 0.5, 22, 3)
	big = fbm(pos, ec["break_scale"], 24, 3)  # long stretches of edge stay intact, others are worn through
	wear = sstep(ec["wear_threshold"][0], ec["wear_threshold"][1], convex * (0.3 + 1.0 * en)) * sstep(0.3, 0.5, big)
	chip = sstep(ec["chip_threshold"][0], ec["chip_threshold"][1], (1.0 - sstep(0.0, ec["edge_width"][1] * 0.8, edist)) * (esign > 0) * (0.2 + 1.0 * en2)) * sstep(0.5, 0.65, big)
	fl = sstep(ec["flat_chip_threshold"][0], ec["flat_chip_threshold"][1], fbm(pos, ec["flat_chip_scale"], 23, 3))
	exposed = sstep(0.6, 0.95, ao) * (0.4 + 0.6 * sstep(-0.2, 0.6, nz))
	chip = np.maximum(chip, fl * exposed * ec["flat_chips"] * 4.0 * (nw > 0.45))
	chip = np.clip(chip, 0, 1) * ~np.isin(name, sc["rubber_names"] + sc["glass_names"])
	wear = np.clip(wear, 0, 1) * ~np.isin(name, sc["rubber_names"] + sc["glass_names"])
	# streaks (vertical faces): grime and rust running down
	gc = cfg["grime"]
	st = fbm(pos, 1.0, 31, 4, aniso=gc["streak_scale"])
	streak = sstep(gc["streak_threshold"][0], gc["streak_threshold"][1], st) * vertical * (0.6 + 0.4 * (1 - sstep(0.6, 2.2, z)))
	rc = cfg["rust"]
	rs = fbm(pos, 1.0, 37, 4, aniso=gc["streak_scale"])
	rstreak = sstep(rc["streak_threshold"][0], rc["streak_threshold"][1], rs) * vertical
	# exhaust soot
	soot = np.zeros(N, dtype=np.float32)
	ex = np.isin(name, rc["exhaust_names"])
	if ex.any():
		pts = pos[ex][:: max(1, int(ex.sum()) // 300)]
		lo, hi = pts.min(0) - rc["soot_radius"], pts.max(0) + rc["soot_radius"]
		near = np.all((pos > lo) & (pos < hi), axis=1)
		pn = pos[near]
		dmin = np.full(len(pn), 1e9, dtype=np.float32)
		for k in range(0, len(pts), 32):
			d = np.sqrt(((pn[:, None, :] - pts[None, k:k + 32]) ** 2).sum(-1)).min(1)
			dmin = np.minimum(dmin, d)
		s = (1 - sstep(0.0, rc["soot_radius"], dmin)) * (0.5 + 0.5 * fbm(pn, 0.12, 41, 3))
		soot[near] = s * rc["soot_amount"]
		soot[ex] *= rc.get("soot_on_exhaust", 0.25)  # the muffler itself stays mostly rust
		rstreak = np.maximum(rstreak, soot * 0.8 * vertical)
	# dust / mud
	mask = (1.0 - valpha) * wc["mask_weight"]
	mud_h = 1.0 - sstep(wc["mud_z"][0], wc["mud_z"][1], z)
	mud = np.clip(mud_h * wc["mud_amount"] * (0.45 + 1.1 * contrast(fbm(pos, wc["mud_scale"], 51, 4), 2.0)), 0, 1)
	sp = sstep(wc["splash_threshold"][0], wc["splash_threshold"][1], fbm(pos, wc["splash_scale"], 53, 3) * (0.7 + 0.6 * nw))
	splash = sp * (1 - sstep(0.6, wc["splash_z"], z)) * wc["splash_amount"] * (0.5 + 0.5 * vertical)
	mud = np.maximum(mud, splash)
	mud = np.maximum(mud, mask * mud_h)
	for nd_, f_ in wc.get("node_mud", {}).items():
		mud[np.char.startswith(node, nd_)] *= f_
	cornerdust = (1.0 - ao) * up
	tz = wc["top_cut_z"]
	topcut = 1.0 - tz[2] * sstep(tz[0], tz[1], z)
	brk = 0.35 + 1.3 * contrast(nw, 1.8)
	# open panels: a thin, capped dust (round 2: <= ~15 % on screen); recesses and corners keep theirs
	dust_open = np.minimum((wc["dust_all"] + wc["dust_up"] * up) * brk * topcut + mask * (1 - mud_h) * wc["mask_dust"], wc["open_cap"])
	dust = np.clip(dust_open + wc["dust_corner"] * cornerdust * 2.0 * brk + (1 - cav) * up * wc["dust_cavity"], 0, 1)
	dust = dust * (1 - mud)
	rub = np.isin(name, sc["rubber_names"])
	mud[rub] = np.minimum(mud[rub], wc["rubber_max"])
	dust[rub] = np.minimum(dust[rub], wc["rubber_max"])
	mk = np.where(markings, cfg["marking_weather"], 1.0)
	# CC0 detail layers (assets/textures/tanks/detail/): fine grime specks everywhere, streaky grunge on side faces
	dc = cfg["detail"]
	specks = detail_sample(load_detail(dc["specks"]["file"]), pos, nrm, dc["specks"]["scale_m"])
	streaks2 = detail_sample(load_detail(dc["streaks"]["file"]), pos, nrm, dc["streaks"]["scale_m"])
	rust_tex = lin(detail_sample(load_detail(dc["rust"]["file"]), pos, nrm, dc["rust"]["scale_m"]) * 255.0)
	filmn = fbm(pos, 1.0, 71, 4, aniso=(0.25, 0.25, 0.9))
	cast = np.zeros(N, dtype=np.float32)
	for c in cfg["cast"]:
		m = np.isin(node, c["nodes"])
		if "z_min" in c:
			m &= z > c["z_min"]
		if "front_m" in c and m.any():
			ymax = pos[m, 1].max()
			m &= pos[:, 1] > ymax - c["front_m"]
		cast[m] = 1.0

	if os.environ.get("BAKE_DEBUG_MASKS"):
		dd = os.path.join(A.work, TANK, "masks")
		for nm_, m_ in (("edge", edge), ("convex", convex), ("concave", concave), ("wear", wear), ("chip", chip), ("streak", streak),
					   ("rstreak", rstreak), ("dust", dust), ("mud", mud), ("soot", soot), ("cast", cast), ("en", en), ("nw", nw)):
			M = np.zeros(SIZE * SIZE, dtype=np.float32)
			M[I] = m_
			save_png(np.repeat(M.reshape(SIZE, SIZE, 1), 3, -1), os.path.join(dd, nm_ + ".png"))
		log("debug masks ->", dd)
	# ---- roughness / metallic / AO (shared)
	rough = np.full(N, sc["paint_rough"], dtype=np.float32)
	metal = np.zeros(N, dtype=np.float32)
	for nm, (r, m_) in sc["metal_names"].items():
		rough[name == nm] = r
		metal[name == nm] = m_
	rough[np.isin(name, sc["rubber_names"])] = sc["rubber_rough"]
	rough[np.isin(name, sc["glass_names"])] = sc["glass_rough"]
	rough = rough * (1 + (mott - 0.5) * 0.15)
	rough = rough * (1 - wear) + sc["worn_rough"] * wear
	rough = rough * (1 - chip) + sc["chip_rough"] * chip
	metal = np.maximum(metal, chip * sc["chip_metal"] * (1 - np.isin(name, pc["markings"])))
	rough = rough * (1 - dust * wc["dust_opacity"]) + sc["dust_rough"] * dust * wc["dust_opacity"]
	wet = mud * (1 - sstep(0.1, 0.45, z))
	mr = sc["mud_rough"] * (1 - wet) + sc["mud_wet_rough"] * wet
	rough = rough * (1 - mud * wc["mud_opacity"]) + mr * mud * wc["mud_opacity"]
	rough = rough * (1 - rstreak * 0.5) + sc["rust_rough"] * rstreak * 0.5
	metal *= (1 - mud) * (1 - dust * 0.8)
	ao_c = af["orm_floor"] + (1.0 - af["orm_floor"]) * ao * (1 - cfg["ao"]["orm_cavity"] * (1 - cav))
	orm = np.stack([np.clip(ao_c, 0, 1), np.clip(rough, 0.05, 1), np.clip(metal, 0, 1)], 1)

	# ---- height -> tangent-space normal
	h = np.zeros(N, dtype=np.float32)
	h += cast * (fbm(pos, sc["cast_scale"], 61, 3) - 0.5) * 2 * sc["cast_height"]
	h += (1 - cast) * (fbm(pos, 0.02, 62, 2) - 0.5) * 2 * sc["plate_height"]
	weld = concave * ~np.isin(node, sc["weld_exclude_nodes"]) * ~markings
	h += weld * sc["weld_height"] * (0.75 + 0.5 * vnoise(pos / 0.006, 63))
	h -= chip * sc["chip_depth"]
	h += mud * sc["mud_height"] * fbm(pos, 0.03, 64, 3)
	H = np.zeros(SIZE * SIZE, dtype=np.float32)
	H[I] = h
	H = push_pull(H.reshape(SIZE, SIZE), cov)
	dhdu = np.zeros_like(H)
	dhdv = np.zeros_like(H)
	dhdu[:, 1:-1] = (H[:, 2:] - H[:, :-2]) * 0.5 * density  # per metre (rows bottom-up: v grows with the row)
	dhdv[1:-1, :] = (H[2:, :] - H[:-2, :]) * 0.5 * density
	# gradients across island borders are invalid: only keep where both neighbours are covered
	cu = np.zeros_like(cov); cu[:, 1:-1] = cov[:, 2:] & cov[:, :-2]
	cv = np.zeros_like(cov); cv[1:-1, :] = cov[2:, :] & cov[:-2, :]
	dhdu *= cu * sc["normal_strength"]
	dhdv *= cv * sc["normal_strength"]
	nm_ = np.stack([-dhdu, -dhdv, np.ones_like(H)], -1)
	nm_ /= np.linalg.norm(nm_, axis=-1, keepdims=True)
	NRM = push_pull(nm_ * 0.5 + 0.5, cov)

	# paint id image for the boundary antialiasing (swatch names + camo region; markings excluded, they have their own AA)
	uniq_names, pid = np.unique(name, return_inverse=True)
	PID = np.full(SIZE * SIZE, -1, dtype=np.int32)
	PID[I] = np.where(mark_a > 0.01, -2, pid)
	PID = PID.reshape(SIZE, SIZE)
	# ---- albedo layers
	res = {}
	for key, base in albedos.items():
		a = base * vcol[:, :3] * shade[:, None]
		fade = up * pc["sun_fade"]["amount"]
		a = a * (1 - fade[:, None]) + lin(pc["sun_fade"]["toward"]) * a.mean(1, keepdims=True) / 0.35 * 0.35 * fade[:, None]
		# edge wear: lighter worn paint, then chips (primer / steel)
		wp = a * ec["worn_lift"]
		wp = wp * (1 - ec["worn_mix"]) + lin(ec["worn_toward"]) * ec["worn_mix"] * (0.4 + a.mean(1, keepdims=True) * 2.0).clip(0, 1)
		a = a * (1 - wear[:, None]) + wp * wear[:, None]
		a = a * (1 - chip[:, None]) + lin(ec["chip_colour"]) * chip[:, None]
		# cavity grime, streaks, rust, soot
		gcol = lin(gc["colour"])
		gm = np.clip((1 - cav) * gc["cavity"] * (0.6 + 0.8 * nw), 0, 1) * mk
		a = a * (1 - gm[:, None]) + gcol * gm[:, None]
		sm = streak * gc["streak_amount"] * mk
		a = a * (1 - sm[:, None]) + gcol * sm[:, None]
		# CC0 grunge: dark streaky dirt on side faces, fine specks everywhere (multiply)
		g2 = np.clip(sstep(dc["streaks"]["lo"], dc["streaks"]["hi"], streaks2) * dc["streaks"]["amount"] * (dc["streaks"].get("top", 0.35) + (1 - dc["streaks"].get("top", 0.35)) * vertical), 0, 1) * mk
		a = a * (1 - g2[:, None]) + a * lin(gc["colour"]) / 0.12 * 0.5 * g2[:, None]
		sp_ = np.clip(sstep(dc["specks"]["lo"], dc["specks"]["hi"], specks) * dc["specks"]["amount"], 0, 1) * mk
		a = a * (1 - sp_[:, None]) + lin(gc["colour"]) * sp_[:, None]
		exm = np.isin(name, rc["exhaust_names"])
		a[exm] = a[exm] * 0.25 + rust_tex[exm] * rc["exhaust_rust_k"] * vcol[exm, :3] * 0.75
		rm = np.clip(rstreak * rc["streak_amount"], 0, 1) * mk
		rcol = lin(rc["colour"]) * 0.5 + rust_tex * 0.5
		a = a * (1 - rm[:, None]) + rcol * rm[:, None]
		a = a * (1 - soot[:, None]) + lin(rc["soot_colour"]) * soot[:, None]
		# dirt film: brownish haze growing toward the ground, broken by streaky noise; overall value drop low down
		fc = cfg["film"]
		film = np.clip((fc["base"] + fc["low"] * (1 - sstep(fc["z"][0], fc["z"][1], z))) * (0.4 + 1.2 * filmn), 0, 1) * mk
		a = a * (1 - film[:, None]) + a * lin(fc["colour"]) / 0.5 * film[:, None]  # multiply-like: tints and darkens, never lifts
		a = a * (1 - fc["darken_low"] * (1 - sstep(fc["z"][0], fc["z"][1], z)))[:, None]
		# dust and mud
		dm = dust * wc["dust_opacity"] * mk
		a = a * (1 - dm[:, None]) + lin(wc["dust_colour"]) * (0.85 + 0.3 * nw[:, None]) * dm[:, None]
		mcol = lin(wc["mud_colour"]) * (1 - wet[:, None]) + lin(wc["mud_wet_colour"]) * wet[:, None]
		mm = mud * wc["mud_opacity"] * mk
		a = a * (1 - mm[:, None]) + mcol * (0.8 + 0.4 * nw[:, None]) * mm[:, None]
		# baked AO into the albedo (Steel-Division-like contact shadows; the ORM AO only darkens ambient light)
		aof = (1 - cfg["ao"]["albedo"] * (1 - ao_f)) * (1 - cfg["ao"]["cavity_albedo"] * (1 - cav_f))
		a = a * aof[:, None]
		A_ = np.zeros((SIZE * SIZE, 3), dtype=np.float32)
		A_[I] = to_srgb(a)
		A_ = A_.reshape(SIZE, SIZE, 3)
		A_ = soften_boundaries(A_, cov, PID, cfg["aa_px"])
		res[key] = push_pull(A_, cov)
	ORM = np.zeros((SIZE * SIZE, 3), dtype=np.float32)
	ORM[I] = orm
	ORM = push_pull(ORM.reshape(SIZE, SIZE, 3), cov)
	os.makedirs(out_dir, exist_ok=True)
	paths = {}
	for key, arr in (("albedo", res["albedo"]), ("albedo_camo", res["albedo_camo"]), ("normal", NRM), ("orm", ORM)):
		p = os.path.join(out_dir, "%s_%s.png" % (TANK, key))
		save_png(arr, p)
		paths[key] = p
	log("composite %.1fs -> %s" % (time.time() - t0, out_dir))
	return res, paths


# ------------------------------------------------------------------------------------------------ export

def export_material(albedo):
	mat = bpy.data.materials.new(TANK + "_body")
	mat.use_nodes = True
	nt = mat.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	n = CFG["preview_px"]
	small = downsample(albedo, n)
	q = np.round(np.clip(small, 0, 1) * 255.0) / 255.0
	img = bpy.data.images.new(TANK + "_albedo_preview", n, n, alpha=False)
	img.colorspace_settings.name = "sRGB"
	rgba = np.ones((n, n, 4), dtype=np.float32)
	rgba[..., :3] = q
	img.pixels.foreach_set(rgba.ravel())
	img.file_format = "PNG"
	img.pack()
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = img
	uv = nt.nodes.new("ShaderNodeUVMap")
	uv.uv_map = "atlas"
	nt.links.new(uv.outputs[0], tex.inputs["Vector"])
	nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
	# keep TEXCOORD_1 (palette UV) referenced so the exporter writes it
	tex2 = nt.nodes.new("ShaderNodeTexImage")
	tex2.image = img
	uv2 = nt.nodes.new("ShaderNodeUVMap")
	uv2.uv_map = "palette"
	nt.links.new(uv2.outputs[0], tex2.inputs["Vector"])
	nt.links.new(tex2.outputs["Alpha"], bsdf.inputs["Specular IOR Level"]) if "Specular IOR Level" in bsdf.inputs else None
	bsdf.inputs["Roughness"].default_value = 0.8
	mat.use_backface_culling = True
	return mat


def export(files, body, mat, restore):
	for ob, (parent, mpi, mb) in restore.items():
		ob.parent = parent
		ob.matrix_parent_inverse = mpi
		ob.matrix_basis = mb
	for ob in body:
		ob.data.materials.clear()
		ob.data.materials.append(mat)
		ob.data.uv_layers.active = ob.data.uv_layers["atlas"]
		ob.data.uv_layers["atlas"].active_render = True
		ca = ob.data.color_attributes
		if len(ca):
			ca[0].name = "Col"
	for ob in bpy.data.objects:
		if ob.type == "MESH" and ob not in body:
			ca = ob.data.color_attributes
			if len(ca):
				ca[0].name = "Col"
	props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
	for kind, (path, obs) in files.items():
		bpy.ops.object.select_all(action="DESELECT")
		for ob in obs:
			ob.select_set(True)
		kw = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
				  export_extras=True, export_vertex_color="NAME", export_vertex_color_name="Col", export_all_vertex_colors=False,
				  export_cameras=False, export_lights=False, export_animations=False, export_image_format="AUTO",
				  export_materials="EXPORT", export_texcoords=True, export_normals=True)
		with foreign_props_stripped():  # B327: no mcp-for-blender props in the glb
			bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props})
		log("WROTE", path)


# ------------------------------------------------------------------------------------------------ main

def main():
	global A, TANK, CFG, SIZE, VCOL_NAME
	A = args_()
	TANK = A.tank
	CFG = json.load(open(os.path.join(HERE, "bake", "defaults.json")))
	own = os.path.join(HERE, "bake", TANK + ".json")
	if os.path.exists(own):
		CFG = merge(CFG, json.load(open(own)))
	SIZE = A.size or CFG["size"]
	bake_guard.lock_work(os.path.join(A.work, TANK))
	inputs = input_glbs()
	if A.input_only:
		log("input only: %s" % ", ".join(s for s, _ in inputs.values()))
		return
	cache = os.path.join(A.work, TANK, "bake_%d" % SIZE)
	os.makedirs(cache, exist_ok=True)

	files = import_glbs(inputs)
	all_obs = [o for kind in files for o in files[kind][1]]
	meshes = [o for o in all_obs if o.type == "MESH"]
	body = [o for o in meshes if not (o.data.materials and o.data.materials[0].name.split(".")[0] == "tank_track")]
	VCOL_NAME = body[0].data.color_attributes[0].name
	# spec base swatch from the Hull extras / spec file
	spec_path = rp("assets/source/tanks/specs/%s.json" % TANK)
	CFG.setdefault("base_swatch", json.load(open(spec_path))["paint"]["base"] if os.path.exists(spec_path) else "")

	# bake placement: variant parts sit under their attach node; configurations swap them in for the AO
	base_obs = {o.name: o for o in files["base"][1]}
	restore = {}
	parts = {o.name: o for o in files.get("variants", (None, []))[1]}
	def attach_node(ob):
		"""The node a part hangs under: guns posed for a turret variant (extras turret, ADR 0038 `Gun_<gun>_<turret>`)
		under that variant's turret part, everything else under the base node named by `attach`."""
		a = ob.get("attach", "Hull")
		tv = str(ob.get("turret", "base"))
		if a == "Turret" and ob.get("slot") == "gun" and tv != "base" and "Turret_" + tv in parts \
				and not parts["Turret_" + tv].get("base"):
			return parts["Turret_" + tv]
		return base_obs.get(a)
	# hulls / turrets / kits first, guns after (they may hang under a placed turret part)
	for nm, ob in sorted(parts.items(), key=lambda kv: (kv[1].get("slot") == "gun", kv[0])):
		if ob.parent is not None:
			continue
		restore[ob] = (ob.parent, ob.matrix_parent_inverse.copy(), ob.matrix_basis.copy())
		att = attach_node(ob)
		if att is not None:
			ob.matrix_world = att.matrix_world @ ob.matrix_basis
		bpy.context.view_layer.update()
	if "Gun" in base_obs and "Gun_kwk40_l48" in parts:
		log("placement check Gun vs Gun_kwk40_l48: %.5f" % (base_obs["Gun"].matrix_world.translation - parts["Gun_kwk40_l48"].matrix_world.translation).length)
	# the builder's bitmap / mesh decals (markings) are deleted: the bake paints the markings into the albedo
	pj_ = json.load(open(rp("assets/source/tanks/palette.json")))
	mdefs = marking_defs(base_obs, parts)
	groups = {}
	for ob in body:
		groups.setdefault(mesh_signature(ob), []).append(ob)
	by_obj = {}
	for m in mdefs:
		by_obj.setdefault(m["obj"], []).append(m)
	mark_faces = {}
	for g in groups.values():
		defs = [m for ob in g for m in by_obj.get(ob.name, [])]
		if not defs:
			continue
		for ob in g:
			mark_faces[ob.name] = strip_decals(ob, defs, pj_, CFG["paint"]["markings"])
	# duplicates (variants' copies of base parts) share the islands of the first one
	sig = {}
	uniq, dup = [], {}
	for ob in sorted(body, key=lambda o: (o not in files["base"][1], o.name)):
		s = mesh_signature(ob)
		if s in sig:
			dup[ob] = sig[s]
		else:
			sig[s] = ob
			uniq.append(ob)
	log("body meshes %d, unique %d, duplicates %s" % (len(body), len(uniq), {d.name: s.name for d, s in dup.items()}))

	islands, density = unwrap(uniq, CFG, mark_faces)
	for d, s in dup.items():
		copy_atlas(s, d)

	bake_obs = [o for o in uniq]
	tracks = [o for o in meshes if o not in body]
	base_set = [o for o in files["base"][1] if o.type == "MESH"]
	configs = [([o for o in base_set if o in bake_obs], base_set)]
	for nm, ob in parts.items():
		if ob not in bake_obs:
			continue
		slot = ob.get("slot")
		vis = list(base_set)

		def swap(base_name, new):
			if base_name in base_obs and base_obs[base_name] in vis:
				vis.remove(base_obs[base_name])
			if new is not None and new not in vis:
				vis.append(new)
		var = str(ob.get("variant", ""))
		if slot == "hull":
			swap("Hull", ob)
			if "Turret_" + var in parts and not parts["Turret_" + var].get("base"):  # conversion: its own superstructure
				swap("Turret", parts["Turret_" + var])
				swap("Gun", next((p for p in parts.values() if p.get("slot") == "gun" and str(p.get("turret")) == var), None))
		elif slot == "turret":
			swap("Turret", ob)
			g_ = parts.get("Gun_" + str(ob.get("gun", ""))) or next((p for p in parts.values() if p.get("slot") == "gun" and str(p.get("turret")) == var), None)
			swap("Gun", g_)
			if "Hull_" + var in parts and not parts["Hull_" + var].get("base"):
				swap("Hull", parts["Hull_" + var])
		elif slot == "gun":
			swap("Gun", ob)
			tv = str(ob.get("turret", "base"))
			if tv != "base" and "Turret_" + tv in parts and not parts["Turret_" + tv].get("base"):
				swap("Turret", parts["Turret_" + tv])
				if "Hull_" + tv in parts:
					swap("Hull", parts["Hull_" + tv])
		else:
			vis.append(ob)
			fv = str(ob.get("for", "base"))
			if fv != "base" and "Hull_" + fv in parts and not parts["Hull_" + fv].get("base"):
				swap("Hull", parts["Hull_" + fv])
				if "Turret_" + fv in parts:
					swap("Turret", parts["Turret_" + fv])
					swap("Gun", next((p for p in parts.values() if p.get("slot") == "gun" and str(p.get("turret")) == fv), None))
		configs.append(([ob], vis + [o for o in tracks if o not in vis]))
	for i, ob in enumerate(bake_obs):
		ob.pass_index = i
	oid_names = [o.name for o in bake_obs]

	def cycles(pass_cache):
		with bake_guard.scanned(pass_cache.dir):
			setup_cycles(CFG)
		tb = time.time()
		baked = bake_all(bake_obs, configs, all_obs, CFG, pass_cache)
		log("Cycles bake total %.1fs" % (time.time() - tb))
		return baked

	info = {"islands": islands, "density_px_per_m": density, "oid_names": oid_names}
	P = bake_guard.passes(cache, [k for k, _ in PASSES], info, A.reuse_bake, np.load, cycles,
						  A.gpu_lock and A.device != "CPU", free_cycles_device, A.gpu_min_free_mib, A.gpu_mem_wait)

	te = time.time()
	P["edge_pts"] = edge_points(bake_obs, CFG)
	P["markings"] = marking_defs(base_obs, parts)
	log("markings: %d (%s)" % (len(P["markings"]), ", ".join(sorted({m["obj"] for m in P["markings"]}))))
	log("edge points %d (%.1fs)" % (sum(len(v[0]) for v in P["edge_pts"].values()), time.time() - te))
	out_dir = rp(os.path.join(A.textures, TANK))
	res, paths = composite(P, CFG, density, oid_names, out_dir)
	if not A.no_export:
		mat = export_material(res["albedo"])
		export(files, body, mat, restore)
	log("DONE %s size %d islands %d density %.0f px/m" % (TANK, SIZE, islands, density))


A = TANK = CFG = SIZE = VCOL_NAME = None

if __name__ == "__main__":
	bake_guard.run_main(main)
