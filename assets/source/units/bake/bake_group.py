"""Group bake: wave units and structures through the tank texture bake (assets/source/tanks/texture_bake.py, used as
a library, not edited). One 2048^2 atlas per group: several small builder glbs share one atlas and one material.

    flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/units/bake/bake_group.py -- \
        --group units_us|units_de|structures [--device CUDA|CPU] [--reuse-bake] [--no-export] [--rebuild-input]
        [--input-only]

Config: assets/source/tanks/bake/defaults.json merged with the group file (assets/source/units/bake/<group>.json or
assets/source/structures/bake/<group>.json; key `bake` merges like a tank's bake/<id>.json) and the group keys:
  category   "units" | "structures"  (models in assets/models/<category>/, textures in assets/textures/<category>/<group>/)
  ids        the glbs of the group (one atlas for all of them)
  palette    "tank" (the units: assets/textures/tanks/palette.png) | "embedded" (the structures: their own 512 px
             palette image, swatches = tank palette.json with assets/source/structures/palette_additions.json on top)
  keep       node names left out of the atlas (TeamMarker: the game tints it at runtime)
  keep_material  name of the plain white material the kept nodes get in the export (the .glb.import maps it to
             res://assets/textures/team_marker.tres, a white StandardMaterial3D, so the runtime tint is the true colour);
             without it they keep their builder material
  wreck      post pass on the `Wreck` meshes: soot / char / rust (burnt look; the tank wreck tint does not apply)
  materials  post pass per surface (structures): CC0 tiling texture modulation (triplanar, world metres), rust,
             roughness, a height bump into the normal map; selected by asset id, node and palette swatch
What differs from a tank bake (texture_bake.main): the inputs are N glbs (each its own scene root, node names repeat),
so objects are renamed <node>_<k> while baking and back for the export; every asset's live set and its Wreck are
baked as separate AO configurations (they overlap in space); no markings from specs (the units keep their builder
stencil geometry); the composite's camo option is not shipped.
Input: the builder glbs, cached in /data/art/work/panzer_lanes/map_assets/<group>/input/ (copied while
assets/models holds unbaked ones; else the cache; a fresh checkout runs the category builder into the cache).
Output: assets/textures/<category>/<group>/<group>_{albedo,normal,orm}.png; every glb rewritten in place (body meshes
TEXCOORD_0 atlas, TEXCOORD_1 palette UV, material <group>_body with a 512 px preview; kept nodes on keep_material;
tracks, empties,
extras unchanged).
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
TANKS = os.path.join(REPO, "assets", "source", "tanks")
sys.path.insert(0, TANKS)
import texture_bake as tb  # noqa: E402

ART = os.environ.get("HOTF_ART", "/data/art")
T0 = time.time()


def log(*a):
	print("[group %6.1fs]" % (time.time() - T0), *a, flush=True)


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser(description="panzer_lanes group texture bake (units, structures)")
	p.add_argument("--group", required=True)
	p.add_argument("--size", type=int, default=None)
	p.add_argument("--device", default="CUDA")
	p.add_argument("--reuse-bake", action="store_true")
	p.add_argument("--no-export", action="store_true")
	p.add_argument("--rebuild-input", action="store_true")
	p.add_argument("--input-only", action="store_true")
	p.add_argument("--candidates", default="", help="paint variant only: comma list of candidate names (or 'all') "
		"from the variant's `candidates`, written to <work>/<variant>/ instead of the shipped albedo")
	p.add_argument("--coverage-only", action="store_true", help="paint variant: log the camo coverage and exit")
	p.add_argument("--work", default=os.path.join(ART, "work", "panzer_lanes", "map_assets"))
	return p.parse_args(argv)


def group_config(group):
	for cat in ("units", "structures"):
		p = os.path.join(REPO, "assets", "source", cat, "bake", group + ".json")
		if os.path.exists(p):
			G = json.load(open(p))
			if "variant_of" in G:  # a paint variant: the base group's config with the variant's keys on top
				base = group_config(G["variant_of"])
				V = G
				G = tb.merge(base, {k: v for k, v in V.items() if k not in ("candidates", "camo", "_doc")})
				G["variant"] = V
			return G
	raise SystemExit("no group config %s.json in assets/source/{units,structures}/bake/" % group)


# ------------------------------------------------------------------------------------------------ input

def run_category_builder(cat, out_dir):
	script = os.path.join(REPO, "assets", "source", cat, "build_%s.py" % cat)
	tmp = os.path.join(out_dir, "_build")
	shutil.rmtree(tmp, ignore_errors=True)
	os.makedirs(tmp)
	cmd = [bpy.app.binary_path, "-b", "--factory-startup", "-P", script, "--", "--out", tmp]
	log("input: builder", " ".join(cmd[3:]))
	r = subprocess.run(cmd, cwd=REPO, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
	if r.returncode != 0 or "Traceback (most recent call last)" in r.stdout:
		raise SystemExit("builder failed:\n" + r.stdout[-3000:])
	return tmp


def input_glbs(G, A, work):
	inp = os.path.join(work, "input")
	os.makedirs(inp, exist_ok=True)
	out, built = {}, None
	for uid in G["ids"]:
		model = os.path.join(REPO, "assets", "models", G["category"], uid + ".glb")
		src = os.path.join(inp, uid + ".glb")
		if A.rebuild_input or (tb.is_baked(model) and not os.path.exists(src)):
			built = built or run_category_builder(G["category"], inp)
			shutil.copyfile(os.path.join(built, uid + ".glb"), src)
			log("input: %s built -> %s" % (uid, src))
		elif not tb.is_baked(model):
			shutil.copyfile(model, src)
			log("input: %s: builder output copied" % uid)
		else:
			log("input: %s: cache copy (model is baked)" % uid)
		out[uid] = (src, model)
	if built:
		shutil.rmtree(built, ignore_errors=True)
	return out


# ------------------------------------------------------------------------------------------------ palette

def embedded_palette(images):
	"""Structures: their own 512 px palette (tank palette + palette_additions at cells 26-28; the tank palette has
	put UK cells there since, so the swatch table is rebuilt the way the structure builder had it)."""
	pj = json.load(open(os.path.join(TANKS, "palette.json")))
	add = json.load(open(os.path.join(REPO, "assets", "source", "structures", "palette_additions.json")))["swatches"]
	taken = {s["index"] for s in add.values()}
	sw = {k: v for k, v in pj["swatches"].items() if v["index"] not in taken and not k.startswith("uk_")}
	sw.update(add)
	pj["swatches"] = sw
	img = images[0]
	img.colorspace_settings.name = "Non-Color"
	w, h = img.size
	px = np.empty(w * h * 4, dtype=np.float32)
	img.pixels.foreach_get(px)
	return pj, px.reshape(h, w, 4)[..., :3].copy()


# ------------------------------------------------------------------------------------------------ helpers

def load_tex(path, grey=False, max_px=512):
	img = bpy.data.images.load(path)
	img.colorspace_settings.name = "Non-Color"
	w, h = img.size
	px = np.empty(w * h * 4, dtype=np.float32)
	img.pixels.foreach_get(px)
	bpy.data.images.remove(img)
	px = px.reshape(h, w, 4)[::-1][..., :3]
	f = max(1, w // max_px)
	if f > 1:
		px = px[:h // f * f, :w // f * f].reshape(h // f, f, w // f, f, 3).mean(axis=(1, 3))
	return px.mean(-1) if grey else px


def load_png(path):
	img = bpy.data.images.load(path)
	img.colorspace_settings.name = "Non-Color"
	w, h = img.size
	px = np.empty(w * h * 4, dtype=np.float32)
	img.pixels.foreach_get(px)
	bpy.data.images.remove(img)
	return px.reshape(h, w, 4)[..., :3].copy()


def rename_all(objs_by_uid, tag):
	"""tag=True: <node>_<k> (unique while baking); False: back to the builder names (one asset at a time)."""
	for k, (uid, obs) in enumerate(objs_by_uid.items()):
		for ob in obs:
			base = ob.get("_pl_name")
			if base is None:
				base = ob.name.split(".")[0]
				ob["_pl_name"] = base
			ob.name = "%s_%d" % (base, k) if tag else base
			if ob.type == "MESH":
				ob.data.name = ob.name


def unify_materials():
	"""Repeated imports name the shared palette / track materials tank_palette.001 ...: map all to the first one."""
	first = {}
	for m in sorted(bpy.data.materials, key=lambda m: m.name):
		first.setdefault(m.name.split(".")[0], m)
	for ob in bpy.data.objects:
		if ob.type != "MESH":
			continue
		for i, m in enumerate(ob.data.materials):
			if m is not None:
				ob.data.materials[i] = first[m.name.split(".")[0]]
	for base, m in first.items():
		if m.name != base:
			m.name = base


# ------------------------------------------------------------------------------------------------ post passes

def post(G, CFG, P, res_albedo, orm, nrm_img, oid_names, density, pj, ppx):
	S = tb.SIZE
	cov = P["cov"] > 0.5
	I = np.nonzero(cov.ravel())[0]
	pos = P["pos"].reshape(-1, 3)[I]
	nrm = P["nrm"].reshape(-1, 3)[I]
	nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-6)
	oid = np.round(P["oid"].ravel()[I]).astype(np.int64)
	node = np.array(oid_names, dtype="U40")[np.clip(oid, 0, len(oid_names) - 1)]
	base_node = np.array([n.rsplit("_", 1)[0] for n in oid_names], dtype="U40")[np.clip(oid, 0, len(oid_names) - 1)]
	asset = np.array([G["ids"][int(n.rsplit("_", 1)[1])] for n in oid_names], dtype="U40")[np.clip(oid, 0, len(oid_names) - 1)]
	name, _, _ = tb.classify(P["puv"].reshape(-1, 3)[I], pj, ppx)
	for a_, b_ in CFG["paint"].get("remap", {}).items():
		name[name == a_] = b_
	alb = tb.lin(res_albedo.reshape(-1, 3)[I] * 255.0)
	o = orm.reshape(-1, 3)[I].copy()
	n_ = nrm_img.reshape(-1, 3)[I].copy()
	height = np.zeros(len(I), dtype=np.float32)
	z = pos[:, 2]
	stats = {}
	for rule in G.get("materials", []):
		m = np.ones(len(I), dtype=bool)
		if "ids" in rule:
			m &= np.isin(asset, rule["ids"])
		if "nodes" in rule:
			m &= np.isin(base_node, rule["nodes"])
		if "swatches" in rule:
			m &= np.isin(name, rule["swatches"])
		if not m.any():
			continue
		stats[rule.get("_name", "?")] = int(m.sum())
		p, nn = pos[m], nrm[m]
		a = alb[m]
		if "texture" in rule:
			tex = load_tex(os.path.join(REPO, rule["texture"]))
			t = tb.detail_sample(tex, p + np.asarray(rule.get("offset", [0, 0, 0]), dtype=np.float32), nn, rule["scale_m"])
			tl = tb.lin(np.clip(t, 0, 1) * 255.0)
			lum = tl @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
			mean = float(np.mean(tex.mean(-1) ** 2.2)) + 1e-4
			ratio = np.clip(lum / mean, 0.2, 3.0)
			k = rule.get("modulate", 0.6)
			a = a * (1 - k + k * ratio)[:, None]
			cm = rule.get("colour_mix", 0.0)
			if cm:
				chroma = tl / np.maximum(lum[:, None], 1e-4) * (a @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32))[:, None]
				a = a * (1 - cm) + chroma * cm
			hgt = rule.get("height_m", 0.0)
			if hgt:
				height[m] += (lum / mean - 1.0).clip(-1.5, 1.5) * hgt
		if "patches" in rule:  # big low-frequency stains / per-bag tone (world space noise)
			pr = rule["patches"]
			nz_ = tb.fbm(p, pr["scale_m"], pr.get("seed", 5), 3)
			f = 1.0 + (nz_ - 0.5) * 2.0 * pr["amount"]
			a = a * f[:, None]
		if "rust" in rule:
			rr = rule["rust"]
			rtex = load_tex(os.path.join(REPO, rr["texture"]))
			rc = tb.lin(np.clip(tb.detail_sample(rtex, p, nn, rr["scale_m"]), 0, 1) * 255.0) * rr.get("gain", 1.0)
			nz_ = tb.fbm(p, rr["noise_m"], rr.get("seed", 13), 4)
			low = 1.0 - tb.sstep(rr.get("z", [0.0, 2.0])[0], rr.get("z", [0.0, 2.0])[1], p[:, 2])
			rm = tb.sstep(rr["threshold"][0], rr["threshold"][1], nz_ + 0.15 * low) * rr["amount"]
			a = a * (1 - rm[:, None]) + rc * rm[:, None]
			o[m, 1] = o[m, 1] * (1 - rm) + 0.9 * rm
			o[m, 2] = o[m, 2] * (1 - rm)
		if "streaks" in rule:  # water / lime stains running down vertical faces from the top edges
			sr = rule["streaks"]
			vert = 1.0 - tb.sstep(0.35, 0.75, np.abs(nn[:, 2]))
			st = tb.fbm(p, 1.0, sr.get("seed", 77), 4, aniso=sr.get("aniso", [0.18, 0.18, 1.6]))
			sm = tb.sstep(sr["threshold"][0], sr["threshold"][1], st) * vert * sr["amount"]
			col = tb.lin(sr["colour"])
			a = a * (1 - sm[:, None]) + col * (a.mean(1, keepdims=True) / max(col.mean(), 1e-4)) * sr.get("value", 0.8) * sm[:, None]
		if "base_dirt" in rule:  # damp dark band at the foot of the wall (splash, moss)
			bd = rule["base_dirt"]
			hb = 1.0 - tb.sstep(bd["z"][0], bd["z"][1], p[:, 2] + (tb.fbm(p, 0.4, 91, 3) - 0.5) * bd.get("wobble", 0.2))
			km = hb * bd["amount"]
			a = a * (1 - km[:, None]) + tb.lin(bd["colour"]) * km[:, None]
		if "rough" in rule:
			o[m, 1] = np.clip(o[m, 1] * (1 - rule.get("rough_mix", 0.7)) + rule["rough"] * rule.get("rough_mix", 0.7), 0.05, 1)
		if "metal" in rule:
			o[m, 2] = np.minimum(o[m, 2], rule["metal"])
		if "grade" in rule:
			g = rule["grade"]
			lum = a @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
			a = (lum[:, None] + (a - lum[:, None]) * g.get("saturation", 1.0)) * g.get("value", 1.0)
		alb[m] = a
	# burnt wreck
	wc = G.get("wreck")
	if wc:
		m = base_node == "Wreck"
		if "skip_ids" in wc:
			m &= ~np.isin(asset, wc["skip_ids"])
		if m.any():
			p, nn = pos[m], nrm[m]
			a = alb[m]
			nz_ = tb.fbm(p, wc.get("noise_m", 0.5), 101, 4)
			char = np.clip(wc["char"] * (0.6 + 0.8 * nz_), 0, 1)
			if "char_swatches" in wc:
				char = char * np.where(np.isin(name[m], wc["char_swatches"]), 1.0, wc.get("char_other", 0.4))
			a = a * (1 - char[:, None]) + tb.lin(wc["char_colour"]) * char[:, None]
			if "rust" in wc:
				rr = wc["rust"]
				rtex = load_tex(os.path.join(REPO, rr["texture"]))
				rc = tb.lin(np.clip(tb.detail_sample(rtex, p, nn, rr["scale_m"]), 0, 1) * 255.0)
				rn = tb.fbm(p, rr["noise_m"], 103, 4)
				rm = tb.sstep(rr["threshold"][0], rr["threshold"][1], rn) * rr["amount"]
				if "swatches" in rr:
					rm = rm * np.isin(name[m], rr["swatches"])
				a = a * (1 - rm[:, None]) + rc * rr.get("gain", 0.8) * rm[:, None]
			ash = tb.sstep(0.4, 0.9, nn[:, 2]) * wc.get("ash", 0.0) * tb.sstep(0.45, 0.7, tb.fbm(p, 0.3, 105, 3))
			a = a * (1 - ash[:, None]) + tb.lin(wc.get("ash_colour", [120, 116, 108])) * ash[:, None]
			alb[m] = a
			o[m, 1] = np.clip(o[m, 1] * 0.4 + 0.92 * 0.6, 0, 1)
			o[m, 2] = o[m, 2] * 0.3
			stats["wreck"] = int(m.sum())
	log("post:", stats)
	A_ = res_albedo.reshape(-1, 3).copy()
	A_[I] = tb.to_srgb(alb)
	A_ = tb.push_pull(A_.reshape(S, S, 3), cov)
	O_ = orm.reshape(-1, 3).copy()
	O_[I] = o
	O_ = tb.push_pull(O_.reshape(S, S, 3), cov)
	N_ = nrm_img
	if np.any(height):
		H = np.zeros(S * S, dtype=np.float32)
		H[I] = height
		H = tb.push_pull(H.reshape(S, S), cov)
		du = np.zeros_like(H)
		dv = np.zeros_like(H)
		du[:, 1:-1] = (H[:, 2:] - H[:, :-2]) * 0.5 * density
		dv[1:-1, :] = (H[2:, :] - H[:-2, :]) * 0.5 * density
		cu = np.zeros_like(cov); cu[:, 1:-1] = cov[:, 2:] & cov[:, :-2]
		cv = np.zeros_like(cov); cv[1:-1, :] = cov[2:, :] & cov[:-2, :]
		v = nrm_img * 2.0 - 1.0
		v[..., 0] -= du * cu
		v[..., 1] -= dv * cv
		v /= np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-6)
		N_ = tb.push_pull(v * 0.5 + 0.5, cov)
	return A_, O_, N_


# ------------------------------------------------------------------------------------------------ paint variant

def camo_resolve(CFG, P, oid_names, opt):
	"""A candidate's camo option with `cover` (share of the paintable texels a layer covers, wheels / wreck excluded)
	turned into the composite's `threshold` (the noise quantile, edge width `edge`, default 0.008): the same noise as
	texture_bake camo_paint. Returns the resolved option and the visible share per colour (b is painted over a)."""
	opt = json.loads(json.dumps(opt))
	cov = P["cov"] > 0.5
	I = np.nonzero(cov.ravel())[0]
	pos = P["pos"].reshape(-1, 3)[I]
	oid = np.round(P["oid"].ravel()[I]).astype(np.int64)
	node = np.array(oid_names, dtype="U40")[np.clip(oid, 0, len(oid_names) - 1)]
	p = pos.copy()
	for nd, sh in opt.get("node_shift", {}).items():
		ids = [i for i, n in enumerate(oid_names) if n == nd or n.startswith(nd + "_")]
		p[np.isin(oid, ids)] += np.asarray(sh, dtype=np.float32)
	keep = ~np.isin(node, CFG["paint"]["camo_exclude_nodes"])
	q = p[keep]
	top = P["nrm"].reshape(-1, 3)[I][keep][:, 2] > 0.6  # top-facing texels (what the game camera sees most)
	mask = {}
	for key in ("a", "b"):
		if key not in opt:
			continue
		o = opt[key]
		warp = tb.fbm(q, o["scale"] * 1.7, o["seed"] + 7, 2) - 0.5
		n = tb.fbm(q + warp[:, None] * o["warp"] * o["scale"], o["scale"], o["seed"], 4)
		if opt["kind"] == "spray3":
			n = 1.0 - np.abs(2.0 * n - 1.0)
		if "cover" in o:
			e = o.pop("edge", 0.008)
			t = float(np.quantile(n, 1.0 - o.pop("cover"))) - e * 0.5
			o["threshold"] = [round(t, 4), round(t + e, 4)]
		mask[key] = tb.sstep(o["threshold"][0], o["threshold"][1], n)
	out = {}
	if "a" in mask:
		out["a"] = round(float((mask["a"] * (1 - mask.get("b", 0.0))).mean()), 3)
	if "b" in mask:
		out["b"] = round(float(mask["b"].mean()), 3)
	if mask:
		allm = 1 - (1 - mask.get("a", 0.0)) * (1 - mask.get("b", 0.0))
		out["top_any"] = round(float(allm[top].mean()), 3)
	return opt, out


def write_body_tres(G, name, out_dir):
	"""<name>_body.tres: the base group's material with the variant albedo (normal / orm / shader shared)."""
	base = G["variant_of"]
	src = open(os.path.join(out_dir, base + "_body.tres")).read()
	rel = "res://assets/textures/%s/%s/" % (G["category"], base)
	txt = src.replace(rel + base + "_albedo.png", rel + name + "_albedo.png")
	txt = txt.replace('resource_name = "%s_body"' % base, 'resource_name = "%s_body"' % name)
	assert txt.count(name + "_albedo.png") == 1 and txt != src
	open(os.path.join(out_dir, name + "_body.tres"), "w").write(txt)
	log("material ->", os.path.join(out_dir, name + "_body.tres"))


def plate_weight(P, oid_names, margin):
	"""0..1 per atlas texel: 1 within `margin` plate widths of the asset's TeamMarker plate (its world AABB, bake
	placement; the assets overlap in space, so only the texels of that asset), a soft 20 % edge."""
	from mathutils import Vector
	S = tb.SIZE
	cov = P["cov"] > 0.5
	pos = P["pos"].reshape(-1, 3)
	oid = np.round(P["oid"].ravel()).astype(np.int64)
	W = np.zeros(S * S, dtype=np.float32)
	for ob in bpy.data.objects:
		if ob.type != "MESH" or ob.get("_pl_name") != "TeamMarker":
			continue
		k = ob.name.rsplit("_", 1)[1]
		bb = np.array([list(ob.matrix_world @ Vector(c)) for c in ob.bound_box], dtype=np.float32)
		lo, hi = bb.min(0), bb.max(0)
		width = float(max(hi[0] - lo[0], hi[1] - lo[1]))
		m = margin * width
		ids = [i for i, n in enumerate(oid_names) if n.rsplit("_", 1)[1] == k]
		sel = np.nonzero(cov.ravel() & np.isin(oid, ids))[0]
		d = np.linalg.norm(np.maximum(np.maximum(lo - pos[sel], pos[sel] - hi), 0.0), axis=1)
		W[sel] = np.maximum(W[sel], 1.0 - tb.sstep(m * 0.8, m, d))
		log("plate %s: width %.2f m, margin %.2f m, %d texels" % (ob.name, width, m, int((W[sel] > 0.5).sum())))
	return tb.push_pull(W.reshape(S, S), cov)


def variant(A, G, V, CFG, P, density, oid_names, pj, ppx, bake_obs):
	"""A second albedo on the base group's atlas (same cached passes, UVs, normal and orm): the composite's camo option
	(texture_bake camo_paint) on the base paint, then the group post pass (wreck burn). The Wreck meshes are left out
	of the camo, so their texels equal the base atlas: the whole body material can be swapped.
	Candidate keys beyond the camo option: `remap` (palette swatch -> swatch before painting, e.g. the dark bed floors
	-> the base, so the patches reach them), `asset_shift` ([x, y, z] m times the asset index added to the noise
	position: each vehicle its own patch layout), `plate_margin` (plate widths around each TeamMarker painted in the
	candidate's plain base colour: a second composite with no patches, blended in)."""
	CFG["paint"]["camo_exclude_nodes"] = CFG["paint"]["camo_exclude_nodes"] + [n for n in oid_names if n.startswith("Wreck_")]
	out_dir = os.path.join(REPO, "assets", "textures", G["category"], G["variant_of"])
	shipped = np.round(load_png(os.path.join(out_dir, G["variant_of"] + "_albedo.png")) * 255.0)
	if A.candidates:
		names = sorted(V["candidates"]) if A.candidates == "all" else A.candidates.split(",")
		jobs = [(n, V["candidates"][n], os.path.join(A.work, A.group, "cand_%s_albedo.png" % n)) for n in names]
	else:
		jobs = [(V["camo"], V["candidates"][V["camo"]], os.path.join(out_dir, A.group + "_albedo.png"))]
	orm = np.zeros((tb.SIZE, tb.SIZE, 3), dtype=np.float32)
	nrm = np.zeros((tb.SIZE, tb.SIZE, 3), dtype=np.float32)
	if not A.coverage_only:  # the base paint through the same path must give the shipped atlas: proves the cache is the shipped one
		CFG["camo_option"] = {"kind": "none"}
		res, _ = tb.composite(P, CFG, density, oid_names, os.path.join(A.work, A.group, "composite_check"))
		plain, _, _ = post(G, CFG, P, res["albedo"], orm, nrm, oid_names, density, pj, ppx)
		d = np.abs(np.round(np.clip(plain, 0, 1) * 255.0) - shipped)
		log("check: base albedo vs shipped: max %d, mean %.4f, >2: %d texels" % (d.max(), d.mean(), int((d.max(-1) > 2).sum())))
		if d.max() > 3:
			raise SystemExit("variant: the cached passes do not reproduce the shipped %s albedo; stop" % G["variant_of"])
	for name, opt, dst in jobs:
		opt = json.loads(json.dumps(opt))
		remap = opt.pop("remap", {})
		margin = opt.pop("plate_margin", 0.0)
		shift = opt.pop("asset_shift", None)
		if shift:  # the assets overlap at the bake placement: without a shift every vehicle gets the same patch layout
			ns = opt.setdefault("node_shift", {})
			for n in oid_names:
				k = int(n.rsplit("_", 1)[1])
				ns[n] = [k * float(c) for c in shift]
		cfg = json.loads(json.dumps(CFG))
		cfg["paint"]["remap"] = dict(cfg["paint"].get("remap", {}), **remap)
		opt, share = camo_resolve(cfg, P, oid_names, opt)
		log("variant %s candidate %s: visible share %s, thresholds a %s b %s, remap %s, plate margin %s" % (A.group, name,
			share, opt.get("a", {}).get("threshold"), opt.get("b", {}).get("threshold"), remap, margin))
		if A.coverage_only:
			continue
		cfg["camo_option"] = opt
		res, _ = tb.composite(P, cfg, density, oid_names, os.path.join(A.work, A.group, "composite_" + name))
		camo = res["albedo_camo"]
		if margin:
			cfg["camo_option"] = {k: v for k, v in opt.items() if k not in ("a", "b")}
			res0, _ = tb.composite(P, cfg, density, oid_names, os.path.join(A.work, A.group, "composite_%s_base" % name))
			W = plate_weight(P, oid_names, margin)[..., None]
			camo = camo * (1 - W) + res0["albedo_camo"] * W
		alb, _, _ = post(G, cfg, P, camo, orm, nrm, oid_names, density, pj, ppx)
		tb.save_png(alb, dst)
		log("albedo ->", dst)
	if not A.candidates and not A.coverage_only:
		write_body_tres(G, A.group, out_dir)


# ------------------------------------------------------------------------------------------------ main

def main():
	A = args_()
	G = group_config(A.group)
	CFG = json.load(open(os.path.join(TANKS, "bake", "defaults.json")))
	CFG = tb.merge(CFG, G.get("bake", {}))
	CFG["builder"] = None
	V = G.get("variant")
	work = os.path.join(A.work, G["variant_of"] if V else A.group)
	if V:
		A.reuse_bake = True  # a variant repaints the base group's cached passes: same UVs, normal / orm shared
		A.no_export = True   # never rewrites a glb or the base textures
	# texture_bake's module globals (its functions read them)
	tb.A = argparse.Namespace(work=A.work, device=A.device)
	tb.TANK = G["variant_of"] if V else A.group  # is_baked() looks for <TANK>_body: a variant's glbs carry the base material
	tb.CFG = CFG
	tb.SIZE = A.size or CFG["size"]
	inputs = input_glbs(G, A, work)
	if A.input_only:
		return
	cache = os.path.join(work, "bake_%d" % tb.SIZE)
	os.makedirs(cache, exist_ok=True)
	files = tb.import_glbs(inputs)  # {uid: (model path, [objects])}
	unify_materials()
	by_uid = {uid: files[uid][1] for uid in G["ids"]}
	rename_all(by_uid, True)
	keep = set(G.get("keep", ["TeamMarker"]))
	all_obs = [o for uid in G["ids"] for o in by_uid[uid]]
	meshes = [o for o in all_obs if o.type == "MESH"]
	is_track = lambda o: o.data.materials and o.data.materials[0].name.split(".")[0] == "tank_track"
	body = [o for o in meshes if not is_track(o) and o["_pl_name"] not in keep]
	tb.VCOL_NAME = body[0].data.color_attributes[0].name
	CFG["paint"]["camo_exclude_nodes"] = [o.name for o in body if o["_pl_name"].startswith("Wheels")]
	CFG["surface"]["weld_exclude_nodes"] = list(CFG["paint"]["camo_exclude_nodes"])
	if G.get("palette") == "embedded":
		imgs = sorted([i for i in bpy.data.images if i.name.startswith("structure_palette")], key=lambda i: i.name)
		pj, ppx = embedded_palette(imgs)
		tb.load_palette = lambda: (pj, ppx)
	pj, ppx = tb.load_palette()
	CFG.setdefault("base_swatch", G.get("base_swatch", ""))
	CFG["base_swatch"] = G.get("base_swatch", CFG.get("base_swatch", ""))
	log("group %s: %d assets, %d body meshes (%s)" % (A.group, len(G["ids"]), len(body), ", ".join(o.name for o in body)))
	islands, density = tb.unwrap(body, CFG, {})
	bake_obs = list(body)
	for i, ob in enumerate(bake_obs):
		ob.pass_index = i
	oid_names = [o.name for o in bake_obs]
	# AO configurations: per asset its live set (body + kept + tracks) and, apart, its Wreck
	configs = []
	for uid in G["ids"]:
		ms = [o for o in by_uid[uid] if o.type == "MESH"]
		live = [o for o in ms if o["_pl_name"] != "Wreck"]
		wreck = [o for o in ms if o["_pl_name"] == "Wreck"]
		configs.append(([o for o in live if o in bake_obs], live))
		if wreck:
			configs.append((wreck, wreck))
	have = all(os.path.exists(os.path.join(cache, k + ".npy")) for k, _ in tb.PASSES)
	if V and not have:
		raise SystemExit("variant %s: no cached passes in %s; bake --group %s first" % (A.group, cache, G["variant_of"]))
	if A.reuse_bake and have:
		P = {k: np.load(os.path.join(cache, k + ".npy")) for k, _ in tb.PASSES}
		log("reused cached passes", cache)
	else:
		tb.setup_cycles(CFG)
		t = time.time()
		P = tb.bake_all(bake_obs, configs, meshes, CFG, cache)
		log("Cycles bake total %.1fs" % (time.time() - t))
	if V:  # the cached passes must belong to the shipped atlas: same unwrap, same objects
		info = json.load(open(os.path.join(cache, "info.json")))
		if info["oid_names"] != oid_names or abs(info["density_px_per_m"] - density) > 1e-6 or info["islands"] != islands:
			raise SystemExit("variant %s: unwrap differs from the cached base bake (%s); stop" % (A.group, info))
	else:
		json.dump({"islands": islands, "density_px_per_m": density, "oid_names": oid_names}, open(os.path.join(cache, "info.json"), "w"), indent=1)
	P["edge_pts"] = tb.edge_points(bake_obs, CFG)
	P["markings"] = []
	if V:
		return variant(A, G, V, CFG, P, density, oid_names, pj, ppx, bake_obs)
	raw_dir = os.path.join(work, "composite")
	res, paths = tb.composite(P, CFG, density, oid_names, raw_dir)
	orm = load_png(paths["orm"])
	nrm = load_png(paths["normal"])
	alb, orm, nrm = post(G, CFG, P, res["albedo"], orm, nrm, oid_names, density, pj, ppx)
	out_dir = os.path.join(REPO, "assets", "textures", G["category"], A.group)
	for key, arr in (("albedo", alb), ("normal", nrm), ("orm", orm)):
		tb.save_png(arr, os.path.join(out_dir, "%s_%s.png" % (A.group, key)))
	log("textures ->", out_dir)
	if not A.no_export:
		mat = tb.export_material(alb)
		km = G.get("keep_material")
		if km:  # the kept nodes (TeamMarker) on one plain white material: the game's runtime tint gives the true team colour
			kmat = bpy.data.materials.new(km)
			kmat.use_nodes = True
			bsdf = next(n for n in kmat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
			bsdf.inputs["Base Color"].default_value = (0.9, 0.9, 0.9, 1.0)
			bsdf.inputs["Roughness"].default_value = 0.7
			for ob in meshes:
				if ob["_pl_name"] in keep:
					ob.data.materials.clear()
					ob.data.materials.append(kmat)
		rename_all(by_uid, True)
		for uid in G["ids"]:
			obs = by_uid[uid]
			for ob in obs:
				ob.name = ob["_pl_name"]
				if ob.type == "MESH":
					ob.data.name = ob.name
			for ob in obs:  # the bake-time property must not end up in the glb extras
				del ob["_pl_name"]
			tb.export({uid: (files[uid][0], obs)}, [o for o in obs if o in body], mat, {})
			for k_, ob in enumerate(obs):
				ob["_pl_name"] = ob.name
				ob.name = ob.name + "_x%d" % G["ids"].index(uid)
	log("DONE %s size %d islands %d density %.0f px/m" % (A.group, tb.SIZE, islands, density))


if __name__ == "__main__":
	main()
