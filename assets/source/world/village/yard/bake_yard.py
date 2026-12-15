"""Bake the shared village-yard atlas (albedo, normal, ORM) for every prop of build_yard.py (headless Blender, Cycles).

    flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/village/yard/bake_yard.py -- \
        [--out assets/textures/world/village/yard] [--size 2048] [--device CUDA|CPU] [--samples 32] [--reuse] \
        [--work /data/art/work/panzer_lanes/village_r2/yard/bake]

Rebuilds the props in memory with build_yard.py (same geometry and atlas UVs as the exported glbs) and paints every
surface of specs/yard.json (the shared village palette entries, copied unchanged, plus a few yard-only entries) with
the colour model of the buildings bake (assets/source/world/buildings/bake_buildings.py): the CC0 texture re-toned to the
palette tint (sat, contrast), large mottling, weathering by `weather` kind (wall: ground dirt band, streaks, green at the
foot; roof: moss, lichen, streaks; wood: greying, streaks; burnt: soot), optional `moss` on up-facing faces, the
`log_ends` pattern. Differences for tile props (as the nature kit bake): the texture is sampled by an own box projection
in object space whose tile size divides segment_m, procedural noise runs on a circle of circumference segment_m, and
the AO sees copies of the segment at +-1 and +-2 segments, so runs join without a seam. Wood grain: a surface name
suffix |x / |y / |z puts the plank direction of the source image along that object axis.

Passes (2x the atlas size, averaged down): albedo, rough, edge (bevel mask), ao (1.2 m), ao_small (0.2 m), normal
(bump from the texture luminance). Composite as the buildings kit: floored AO and cavity into the albedo, worn convex
edges, dust in concave corners, muted grade; ORM = AO 0.6..1, roughness, 0. Passes are cached in --work; --reuse
composites from the cache without the GPU (valid only while the geometry is unchanged).
"""
import argparse
import math
import os
import sys
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_yard as by  # noqa: E402

REPO = str(by.REPO)
SPEC = by.SPEC
CACHE = "/data/art/cache/polyhaven"
OUT = os.path.join(REPO, "assets/textures/world/village/yard")
MATNAME = SPEC["atlas"]["material"]
S = bpy.context.scene
EDGE_BY_KIND = {"wall": 1.0, "roof": 0.25, "wood": 0.6, "none": 0.6, "burnt": 0.3}
GRAIN_U = ("weathered_brown_planks", "dark_planks")  # source images whose planks run along the image u axis


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", default=OUT)
	p.add_argument("--size", type=int, default=SPEC["atlas"]["size"])
	p.add_argument("--device", default="CUDA")
	p.add_argument("--samples", type=int, default=32)
	p.add_argument("--reuse", action="store_true")
	p.add_argument("--work", default="/data/art/work/panzer_lanes/village_r2/yard/bake")
	return p.parse_args(argv)


def lin(c):
	c = c / 255.0
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def col(rgb):
	return (lin(rgb[0]), lin(rgb[1]), lin(rgb[2]), 1.0)


def srgb_arr(x):
	x = np.clip(x, 0.0, 1.0)
	return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1 / 2.4) - 0.055)


def surface(name):
	"""Resolved surface config: yard entries with `base` inherit the vk_ entry and override keys."""
	sd = dict(SPEC["surfaces"][name])
	if "base" in sd:
		b = dict(SPEC["surfaces"][sd["base"]])
		b.update({k: v for k, v in sd.items() if k != "base"})
		sd = b
	return sd


_images = {}
_means = {}


def tex_path(sd):
	if sd.get("tex_path"):
		return sd["tex_path"]
	if sd.get("tex"):
		return os.path.join(CACHE, sd["tex"], "%s_diff_1k.jpg" % sd["tex"])
	return None


def image(path):
	if path not in _images:
		img = bpy.data.images.load(path, check_existing=True)
		img.colorspace_settings.name = "sRGB"
		_images[path] = img
	return _images[path]


def tex_mean(path):
	if path not in _means:
		img = image(path)
		px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
		img.pixels.foreach_get(px)
		px = px.reshape(-1, 4)[:, :3]
		px = np.where(px <= 0.04045, px / 12.92, ((px + 0.055) / 1.055) ** 2.4)
		_means[path] = px.mean(axis=0)
	return _means[path]


class NT:
	def __init__(self, mat):
		self.nt = mat.node_tree
		for n in list(self.nt.nodes):
			self.nt.nodes.remove(n)

	def n(self, kind, **kw):
		node = self.nt.nodes.new(kind)
		for k, v in kw.items():
			setattr(node, k, v)
		return node

	def link(self, a, b):
		self.nt.links.new(a, b)

	def math(self, op, a, b=None, clamp=False):
		m = self.n("ShaderNodeMath", operation=op, use_clamp=clamp)
		for i, v in enumerate((a, b)):
			if v is None:
				continue
			if isinstance(v, (int, float)):
				m.inputs[i].default_value = v
			else:
				self.link(v, m.inputs[i])
		return m.outputs[0]

	def smooth(self, x, e0, e1):
		m = self.n("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", clamp=True)
		m.inputs["From Min"].default_value = e0
		m.inputs["From Max"].default_value = e1
		self.link(x, m.inputs["Value"])
		return m.outputs["Result"]

	def mix(self, a, b, f, blend="MIX"):
		m = self.n("ShaderNodeMix", data_type="RGBA", blend_type=blend, clamp_result=True)
		for sock, v in ((m.inputs[6], a), (m.inputs[7], b), (m.inputs[0], f)):
			if isinstance(v, (int, float)):
				sock.default_value = v
			elif isinstance(v, tuple):
				sock.default_value = v
			else:
				self.link(v, sock)
		return m.outputs[2]

	def scale(self, c, f):
		m = self.n("ShaderNodeVectorMath", operation="SCALE")
		self.link(c, m.inputs[0])
		if isinstance(f, (int, float)):
			m.inputs["Scale"].default_value = f
		else:
			self.link(f, m.inputs["Scale"])
		return m.outputs[0]

	def combine(self, a, b, c):
		v = self.n("ShaderNodeCombineXYZ")
		for i, s in enumerate((a, b, c)):
			if isinstance(s, (int, float)):
				v.inputs[i].default_value = s
			else:
				self.link(s, v.inputs[i])
		return v.outputs[0]


def build_material(mat, name, period, tile_m):
	"""One material per (surface, prop); outputs selected per pass by set_pass()."""
	base_name, _, grain = name.partition("|")
	sd = surface(base_name)
	T = NT(mat)
	out = T.n("ShaderNodeOutputMaterial")
	tc = T.n("ShaderNodeTexCoord")
	obj = tc.outputs["Object"]
	sep = T.n("ShaderNodeSeparateXYZ")
	T.link(obj, sep.inputs[0])
	x, y, z = sep.outputs[0], sep.outputs[1], sep.outputs[2]
	nsep = T.n("ShaderNodeSeparateXYZ")
	T.link(tc.outputs["Normal"], nsep.inputs[0])
	nx, ny, nz = nsep.outputs[0], nsep.outputs[1], nsep.outputs[2]
	# noise coordinates: periodic in x for tile props (x on a circle of circumference L, w = z)
	if period:
		k = 2 * math.pi / period
		th = T.math("MULTIPLY", x, k)
		rr = period / (2 * math.pi)
		nvec = T.combine(T.math("MULTIPLY", T.math("COSINE", th), rr), T.math("MULTIPLY", T.math("SINE", th), rr), y)
		nw = z
	else:
		nvec, nw = obj, None
	ctr = [0]

	def noise(scale, detail=3.0, rough=0.55, stretch=None):
		ctr[0] += 1
		nn = T.n("ShaderNodeTexNoise", noise_dimensions="4D")
		v = nvec
		w = nw
		if stretch is not None:  # vertical streaks: squash z (or the periodic circle's w)
			if nw is None:
				v = T.combine(x, y, T.math("MULTIPLY", z, stretch))
			else:
				w = T.math("MULTIPLY", z, stretch)
		T.link(v, nn.inputs["Vector"])
		off = 3.17 * ctr[0] + 0.71 * len(base_name)
		if w is None:
			nn.inputs["W"].default_value = off
		else:
			T.link(T.math("ADD", w, off), nn.inputs["W"])
		nn.inputs["Scale"].default_value = scale
		nn.inputs["Detail"].default_value = detail
		nn.inputs["Roughness"].default_value = rough
		return nn.outputs["Fac"]

	tint = sd["tint"]
	kind = sd.get("weather", "none")
	path = tex_path(sd)
	height = None
	if path:
		img = image(path)
		s = 1.0 / tile_m
		src = sd.get("tex_path") or sd.get("tex") or ""
		gimg = "u" if any(g in src for g in GRAIN_U) else "v"
		# own box projection: per projection plane choose (u, v) so the grain axis lands on the image's grain axis
		axes = {"x": x, "y": y, "z": z}
		planes = {"x": ("y", "z"), "y": ("x", "z"), "z": ("x", "y")}
		samples = []
		for pn_, (a, b) in planes.items():
			if grain and grain in (a, b):
				other = b if grain == a else a
				u, v = (grain, other) if gimg == "u" else (other, grain)
			else:
				u, v = a, b
			uv = T.combine(T.math("MULTIPLY", axes[u], s), T.math("MULTIPLY", axes[v], s), 0.0)
			ti = T.n("ShaderNodeTexImage", interpolation="Cubic", extension="REPEAT")
			ti.image = img
			T.link(uv, ti.inputs["Vector"])
			samples.append((pn_, ti.outputs["Color"]))
		# hard-ish selection by the dominant normal axis (smooth 0.1 band to hide the switch on curved faces)
		wx = T.math("POWER", T.math("ABSOLUTE", nx), 8.0)
		wy = T.math("POWER", T.math("ABSOLUTE", ny), 8.0)
		wz = T.math("POWER", T.math("ABSOLUTE", nz), 8.0)
		tot = T.math("ADD", T.math("ADD", wx, wy), T.math("ADD", wz, 1e-6))
		wts = {"x": T.math("DIVIDE", wx, tot), "y": T.math("DIVIDE", wy, tot), "z": T.math("DIVIDE", wz, tot)}
		colr = None
		for pn_, c in samples:
			sc = T.scale(c, wts[pn_])
			if colr is None:
				colr = sc
			else:
				add = T.n("ShaderNodeVectorMath", operation="ADD")
				T.link(colr, add.inputs[0])
				T.link(sc, add.inputs[1])
				colr = add.outputs[0]
		hs = T.n("ShaderNodeHueSaturation")
		hs.inputs["Saturation"].default_value = sd.get("sat", 1.0)
		T.link(colr, hs.inputs["Color"])
		mean = tex_mean(path)
		gm = float(np.dot(mean, [0.2126, 0.7152, 0.0722]))
		f = [lin(tint[i]) / max(1e-4, (mean[i] * sd.get("sat", 1.0) + gm * (1 - sd.get("sat", 1.0)))) for i in range(3)]
		mul = T.n("ShaderNodeVectorMath", operation="MULTIPLY")
		mul.inputs[1].default_value = f
		T.link(hs.outputs["Color"], mul.inputs[0])
		base = mul.outputs[0]
		if sd.get("contrast", 1.0) != 1.0:
			base = T.mix(col(tint), base, sd["contrast"])
		bw = T.n("ShaderNodeRGBToBW")
		T.link(colr, bw.inputs[0])
		height = T.math("MULTIPLY", bw.outputs[0], 1.0 / max(gm, 1e-3) * 0.5)
	else:
		rgb = T.n("ShaderNodeRGB")
		rgb.outputs[0].default_value = col(tint)
		base = rgb.outputs[0]
	pattern = sd.get("pattern")
	if pattern == "log_ends":
		# sawn log ends: round Voronoi-centred discs in the face plane (x+y, z): pale end grain with growth rings,
		# a dark bark rim, near-black gaps between the logs
		vor = T.n("ShaderNodeTexVoronoi", feature="F1", voronoi_dimensions="2D")
		vor.inputs["Scale"].default_value = 1.0 / 0.14
		vor.inputs["Randomness"].default_value = 0.45
		T.link(T.combine(T.math("ADD", x, y), z, 0.0), vor.inputs["Vector"])
		d = vor.outputs["Distance"]
		inside = T.smooth(d, 0.6, 0.53)
		bark = T.math("MULTIPLY", T.smooth(d, 0.45, 0.53), inside)
		bwc = T.n("ShaderNodeRGBToBW")
		T.link(vor.outputs["Color"], bwc.inputs[0])
		var = T.math("ADD", 0.8, T.math("MULTIPLY", bwc.outputs[0], 0.35))
		rings = T.math("ADD", 0.9, T.math("MULTIPLY", T.math("SINE", T.math("MULTIPLY", d, 55.0)), 0.07))
		base = T.scale(T.scale(base, var), rings)
		base = T.mix(base, col((66, 50, 36)), bark)
		base = T.mix(col((38, 31, 24)), base, inside)
		height = T.math("ADD", T.math("MULTIPLY", inside, 0.8), T.math("MULTIPLY", T.math("SUBTRACT", 1.0, bark), 0.2))
	# ---- mottling and weathering by kind (as the buildings bake)
	big = noise(0.35)
	mott = T.math("ADD", 0.88, T.math("MULTIPLY", big, 0.24))
	base = T.scale(base, mott)
	if kind == "wall":
		gn = noise(1.7, 3.0, 0.6)
		zz = T.math("ADD", z, T.math("MULTIPLY", T.math("SUBTRACT", gn, 0.5), 0.6))
		band = T.smooth(zz, 0.7, 0.04)
		base = T.mix(base, col((70, 62, 50)), T.math("MULTIPLY", band, 0.5))
		streak = T.smooth(noise(1.6, 3.0, 0.6, stretch=0.18), 0.56, 0.74)
		vert = T.smooth(T.math("ABSOLUTE", nz), 0.5, 0.2)
		base = T.mix(base, T.mix(base, (0, 0, 0, 1), 0.5), T.math("MULTIPLY", T.math("MULTIPLY", streak, vert), 0.3))
		gr = noise(0.9, 2.0, 0.5)
		base = T.mix(base, col((84, 90, 62)), T.math("MULTIPLY", T.smooth(gr, 0.58, 0.72), T.math("MULTIPLY", band, 0.55)))
	elif kind == "roof":
		moss = T.smooth(noise(0.9, 4.0, 0.6), 0.6, 0.74)
		base = T.mix(base, col((86, 88, 58)), T.math("MULTIPLY", moss, 0.45))
		li = noise(3.5, 2.0, 0.5)
		base = T.mix(base, col((150, 146, 124)), T.math("MULTIPLY", T.smooth(li, 0.68, 0.78), 0.25))
	elif kind == "wood":
		lum = T.n("ShaderNodeRGBToBW")
		T.link(base, lum.inputs[0])
		base = T.mix(base, lum.outputs[0], 0.25)
		st = noise(1.0, 3.0, 0.6, stretch=0.4)
		base = T.mix(base, T.mix(base, (0, 0, 0, 1), 0.4), T.math("MULTIPLY", T.smooth(st, 0.55, 0.75), 0.3))
	elif kind == "burnt":
		soot = T.smooth(noise(0.8, 4.0, 0.6), 0.4, 0.7)
		base = T.mix(base, col((18, 17, 16)), T.math("MULTIPLY", soot, 0.55))
	if sd.get("moss", 0.0) > 0:
		up = T.smooth(nz, 0.45, 0.85)
		mn = T.smooth(noise(1.3, 4.0, 0.6), 0.38, 0.62)
		mm = T.math("MULTIPLY", T.math("MULTIPLY", up, mn), sd["moss"])
		base = T.mix(base, col((78, 90, 52)), mm)
		li = T.smooth(noise(4.0, 2.0, 0.5), 0.66, 0.76)
		base = T.mix(base, col((150, 148, 128)), T.math("MULTIPLY", li, 0.2))
	if sd.get("ivy"):
		# ivy mantles hanging from the coping and climbing from the foot, on the faces that carry this surface;
		# drape depth from periodic noise along x, leafy edge from a finer noise
		iv = sd["ivy"]
		hang = noise(1.0 / 1.0, 2.0, 0.5)
		depth = T.math("MULTIPLY", T.math("POWER", T.smooth(hang, iv.get("hang_lo", 0.4), iv.get("hang_hi", 0.72)), 1.3), iv.get("hang_m", 1.6))
		edge_n = T.math("MULTIPLY", T.math("SUBTRACT", noise(1.0 / 0.18, 3.0, 0.7), 0.5), 0.45)
		top = iv.get("top_m", 2.22)
		m1 = T.smooth(T.math("ADD", T.math("SUBTRACT", z, top), T.math("ADD", depth, edge_n)), -0.02, 0.04)
		climb = T.math("MULTIPLY", T.smooth(noise(1.0 / 0.8, 2.0, 0.5), iv.get("climb_lo", 0.55), iv.get("climb_hi", 0.8)), iv.get("climb_m", 1.3))
		m2 = T.smooth(T.math("SUBTRACT", T.math("ADD", climb, edge_n), z), -0.02, 0.04)
		ivm = T.math("MAXIMUM", m1, m2)
		leaf = noise(1.0 / 0.07, 3.0, 0.7)
		lc = T.mix(col(iv.get("dark", (40, 52, 32))), col(iv.get("light", (82, 98, 56))), T.smooth(leaf, 0.35, 0.7))
		base = T.mix(base, lc, ivm)
		height = T.mix(height, T.math("ADD", 0.6, T.math("MULTIPLY", leaf, 0.8)), ivm) if height is not None else leaf
	albedo = T.n("ShaderNodeEmission")
	T.link(base, albedo.inputs["Color"])
	rn = noise(2.0, 2.0, 0.5)
	rv = T.math("ADD", sd.get("rough", 0.9) - 0.05, T.math("MULTIPLY", rn, 0.1), clamp=True)
	rough = T.n("ShaderNodeEmission")
	cc = T.n("ShaderNodeCombineColor")
	T.link(rv, cc.inputs[0])
	cc.inputs[1].default_value = sd.get("edge", EDGE_BY_KIND.get(kind, 0.6))
	cc.inputs[2].default_value = 0.0
	T.link(cc.outputs[0], rough.inputs["Color"])
	bev = T.n("ShaderNodeBevel", samples=8)
	bev.inputs["Radius"].default_value = 0.03
	geo = T.n("ShaderNodeNewGeometry")
	dp = T.n("ShaderNodeVectorMath", operation="DOT_PRODUCT")
	T.link(bev.outputs["Normal"], dp.inputs[0])
	T.link(geo.outputs["True Normal"], dp.inputs[1])
	ev = T.math("MULTIPLY", T.math("SUBTRACT", 1.0, dp.outputs["Value"]), 8.0, clamp=True)
	edge = T.n("ShaderNodeEmission")
	T.link(ev, edge.inputs["Color"])
	diff = T.n("ShaderNodeBsdfDiffuse")
	ns = sd.get("normal", 1.0)
	if height is not None and ns > 0:
		bp = T.n("ShaderNodeBump")
		bp.inputs["Strength"].default_value = 0.45 * ns
		bp.inputs["Distance"].default_value = 0.02
		T.link(height, bp.inputs["Height"])
		T.link(bp.outputs["Normal"], diff.inputs["Normal"])
	mat.use_backface_culling = False
	return out, {"albedo": albedo, "rough": rough, "edge": edge, "normal": diff, "ao": diff, "ao_small": diff}


def tile_size(sd, sp):
	t = sd.get("size_m", 1.0)
	if sp["fit"] == "tile":
		L = sp["segment_m"]
		t = L / max(1, round(L / t))
	return t


def setup(device, samples):
	try:
		S.render.engine = "CYCLES"
	except TypeError as e:
		print("engine", e)
	S.cycles.samples = samples
	S.cycles.seed = SPEC["atlas"]["seed"]
	S.cycles.use_denoising = False
	S.cycles.device = "CPU"
	if device != "CPU":
		try:
			prefs = bpy.context.preferences.addons["cycles"].preferences
			prefs.compute_device_type = device
			prefs.get_devices()
			for d in prefs.devices:
				d.use = d.type == device
			S.cycles.device = "GPU"
		except Exception as e:
			print("GPU unavailable:", e)
	w = bpy.data.worlds.new("bake_world")
	S.world = w
	w.use_nodes = True
	bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
	bg.inputs["Color"].default_value = (1, 1, 1, 1)
	bg.inputs["Strength"].default_value = 1.0


def bake_pass(name, obj, target, mats, size, work, samples):
	path = os.path.join(work, "%s.npy" % name)
	for out, nodes in mats:
		out.id_data.links.new(nodes[name].outputs[0], out.inputs["Surface"])
	for ob in bpy.data.objects:
		ob.select_set(ob == obj)
	bpy.context.view_layer.objects.active = obj
	px = np.zeros(size * size * 4, dtype=np.float32)
	target.pixels.foreach_set(px)
	bk = S.render.bake
	bk.margin = SPEC["atlas"]["bake_margin_px"] * 2
	bk.margin_type = "EXTEND"
	bk.use_clear = False
	bk.target = "IMAGE_TEXTURES"
	t0 = time.time()
	if name in ("albedo", "rough", "edge"):
		S.cycles.samples = 16 if name == "edge" else 1
		bpy.ops.object.bake(type="EMIT")
	elif name.startswith("ao"):
		S.cycles.samples = samples
		S.world.light_settings.distance = 1.2 if name == "ao" else 0.2
		bpy.ops.object.bake(type="AO")
	else:
		S.cycles.samples = 4
		bk.normal_space = "TANGENT"
		bpy.ops.object.bake(type="NORMAL")
	print("BAKE %s %.1f s" % (name, time.time() - t0), flush=True)
	target.pixels.foreach_get(px)
	arr = px.reshape(size, size, 4)[:, :, :3].copy()
	np.save(path, arr)
	return arr


def down2(a):
	h, w = a.shape[0] // 2, a.shape[1] // 2
	return a.reshape(h, 2, w, 2, -1).mean(axis=(1, 3))


def save_png(arr, path, srgb):
	h, w = arr.shape[:2]
	img = bpy.data.images.new(os.path.basename(path), w, h, alpha=False, float_buffer=False)
	img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
	q = np.round(np.clip(arr, 0, 1) * 255.0) / 255.0
	rgba = np.concatenate([q, np.ones((h, w, 1))], axis=2).astype(np.float32)
	img.pixels.foreach_set(rgba.ravel())
	img.filepath_raw = path
	img.file_format = "PNG"
	S.render.image_settings.compression = 90
	img.save()
	print("WROTE", path)


def composite(p, out_dir):
	cfg = SPEC.get("bake", {})
	alb = p["albedo"]
	ao = np.clip(p["ao"][:, :, 0], 0, 1)
	cav = np.clip(p["ao_small"][:, :, 0], 0, 1)
	edge = np.clip(p["edge"][:, :, 0], 0, 1)
	rough = np.clip(p["rough"][:, :, 0], 0, 1)
	ew = np.clip(p["rough"][:, :, 1], 0, 1)
	aof, cvf = cfg.get("ao_floor", 0.5), cfg.get("cavity_floor", 0.6)
	a = alb * (aof + (1 - aof) * ao)[..., None] * (cvf + (1 - cvf) * cav)[..., None]
	convex = edge * np.clip((cav - 0.82) / 0.15, 0, 1) * ew
	lift = cfg.get("edge_lift", 0.2)
	a = a * (1 + lift * convex[..., None]) + 0.012 * convex[..., None]
	concave = edge * np.clip((0.9 - cav) / 0.3, 0, 1)
	dust = np.array([lin(c) for c in cfg.get("dust", [104, 94, 78])])
	a = a + (dust - a) * (0.25 * concave)[..., None]
	g = cfg.get("grade", {"sat": 0.9, "value": 0.95, "cool": [0.985, 1.0, 1.02]})
	lum = (a * np.array([0.2126, 0.7152, 0.0722])).sum(axis=2, keepdims=True)
	a = lum + (a - lum) * g["sat"]
	a = a * g["value"] * np.array(g["cool"])
	A_ = down2(srgb_arr(a))
	N = down2(p["normal"])
	v = N * 2 - 1
	v /= np.maximum(1e-6, np.linalg.norm(v, axis=2, keepdims=True))
	N = v * 0.5 + 0.5
	ORM = down2(np.stack([0.6 + 0.4 * ao, rough, np.zeros_like(ao)], axis=2))
	os.makedirs(out_dir, exist_ok=True)
	save_png(A_, os.path.join(out_dir, MATNAME + "_albedo.png"), True)
	save_png(N, os.path.join(out_dir, MATNAME + "_normal.png"), False)
	save_png(ORM, os.path.join(out_dir, MATNAME + "_orm.png"), False)


def main():
	a = args_()
	size = a.size * 2
	work = os.path.join(a.work, str(size))
	os.makedirs(work, exist_ok=True)
	names = ["albedo", "rough", "edge", "ao", "ao_small", "normal"]
	p = {}
	t0 = time.time()
	if a.reuse and all(os.path.exists(os.path.join(work, n + ".npy")) for n in names):
		for n in names:
			p[n] = np.load(os.path.join(work, n + ".npy"))
	else:
		global S
		by.reset_scene()
		S = bpy.context.scene
		setup(a.device, a.samples)
		ids = by.ids_all()
		built = by.build_all(ids, by.layout_offsets(ids))
		by.unwrap(built)
		col = S.collection
		mats = []
		originals = []
		for pid in ids:
			sp = by.PROPS[pid]
			period = sp["segment_m"] if sp["fit"] == "tile" else None
			for node, ob in built[pid]["objects"].items():
				originals.append(ob)
				for i, slot in enumerate(ob.material_slots):
					name = slot.material.name[len("kind_"):]
					m = bpy.data.materials.new("%s@%s" % (name, pid))
					m.use_nodes = True
					out, nodes = build_material(m, name, period, tile_size(surface(name.partition("|")[0]), sp))
					ob.material_slots[i].material = m
					mats.append((out, nodes))
			root = built[pid]["root"]
			fx, fy = sp["footprint_m"]
			bpy.ops.mesh.primitive_plane_add(size=1.0, location=tuple(root.location))
			gp = bpy.context.active_object
			gp.scale = (fx + 10 + (4 * sp["segment_m"] if period else 0), fy + 10, 1)
			gp.data.materials.append(bpy.data.materials.new("gnd_" + pid))
			if period:  # AO sees the neighbour segments
				for node, ob in built[pid]["objects"].items():
					for k in (-2, -1, 1, 2):
						d = ob.copy()
						col.objects.link(d)
						d.parent = None
						d.matrix_world = ob.matrix_world.copy()
						d.location.x += k * sp["segment_m"]
		# join the baked meshes into one object (Cycles bakes object by object over the whole image)
		for ob in bpy.data.objects:
			ob.select_set(ob in originals)
		for ob in originals:
			mw = ob.matrix_world.copy()
			ob.parent = None
			ob.matrix_world = mw
		bpy.context.view_layer.objects.active = originals[0]
		bpy.ops.object.join()
		obj = bpy.context.view_layer.objects.active
		target = bpy.data.images.new("bake_target", size, size, alpha=False, float_buffer=True)
		target.colorspace_settings.name = "Non-Color"
		for out, nodes in mats:
			nt = out.id_data
			tn = nt.nodes.new("ShaderNodeTexImage")
			tn.image = target
			nt.nodes.active = tn
		print("BAKE setup %.1f s" % (time.time() - t0), flush=True)
		for n in names:
			p[n] = bake_pass(n, obj, target, mats, size, work, a.samples)
	composite(p, a.out)
	print("BAKE TOTAL %.1f s" % (time.time() - t0))


if __name__ == "__main__":
	main()
