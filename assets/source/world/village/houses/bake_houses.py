"""Bake the village houses atlas (albedo, normal, ORM) from the builder's geometry (headless Blender, Cycles). A copy of
assets/source/world/buildings/bake_buildings.py (same passes and composite) with the house patterns added (louvre,
stripes, flowers, sign lettering from sign_inn.png) and the mirrored _broken_xp meshes left out (they reuse the xn UVs).

	flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/village/houses/bake_houses.py -- \
		[--device CUDA|CPU] [--size 2048] [--reuse] [--work /data/art/work/panzer_lanes/village_r2/houses/bake]

Reads specs/houses.json, builds every asset exactly as build_houses.py (same meshes, same atlas UVs: run both after
any change), lays them out apart on a ground plane and bakes at 2x the atlas size (anti-aliasing):

  albedo  EMIT of the surface shader: the CC0 tiling texture (Poly Haven, /data/art/cache/polyhaven/<id>/, sampled by
          the 'tile' UV in metres) re-toned to the spec tint, procedural patterns (sandbags, cans, crates, corrugated
          iron, glass, net, drums) and the weathering rules per surface kind (wall: ground dirt band, rain streaks,
          mottling; roof: lichen / moss, streaks down the slope; wood: greying; burnt: soot)
  rough   EMIT of the surface roughness (+ noise)
  edge    EMIT of a Cycles bevel-normal edge mask (convex and concave edges)
  ao      Cycles AO, 1.6 m (contact shadows, eaves, ground) and 0.25 m (cavity)
  normal  tangent-space normal of the texture normal maps / pattern bumps (OpenGL, Y+), in the atlas UV

The composite (numpy) multiplies floored AO / cavity into the albedo, lifts convex edges a little (worn arrises),
puts dust into concave corners, grades the whole atlas (muted, a little darker / cooler than the tanks) and writes
assets/textures/world/village/houses/world_village_houses_{albedo,normal,orm}.png (ORM: R = AO 0.6..1, G = roughness, B = 0).
Passes are cached in --work; --reuse composites from the cache (no GPU). Deterministic: fixed seeds, sorted inputs.
"""
import argparse
import json
import math
import os
import sys
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
sys.path.insert(0, HERE)
import build_houses as B  # noqa: E402

CACHE = "/data/art/cache/polyhaven"
OUT = os.path.join(REPO, "assets", "textures", "world", "village", "houses")
PREFIX = "world_village_houses"
S = bpy.context.scene
EDGE_BY_KIND = {"wall": 1.0, "roof": 0.25, "wood": 0.6, "none": 0.6, "burnt": 0.3}


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--device", default="CUDA")
	p.add_argument("--size", type=int, default=0, help="atlas size (default: spec atlas.size_px)")
	p.add_argument("--reuse", action="store_true", help="composite from cached passes only")
	p.add_argument("--work", default="/data/art/work/panzer_lanes/village_r2/houses/bake")
	p.add_argument("--samples", type=int, default=64)
	p.add_argument("--out", default=OUT)
	return p.parse_args(argv)


def lin(c):
	c = c / 255.0
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def srgb_arr(x):
	x = np.clip(x, 0.0, 1.0)
	return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1 / 2.4) - 0.055)


# ------------------------------------------------------------------------------------------------ scene
def setup(device, samples):
	try:
		S.render.engine = "CYCLES"
	except TypeError as e:
		print("engine", e)
	S.cycles.samples = samples
	S.cycles.seed = 7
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


_images = {}


def tex_image(tid, kind):
	key = (tid, kind)
	if key not in _images:
		path = os.path.join(CACHE, tid, "%s_%s_1k.jpg" % (tid, kind))
		img = bpy.data.images.load(path, check_existing=True)
		img.colorspace_settings.name = "sRGB" if kind == "diff" else "Non-Color"
		_images[key] = img
	return _images[key]


_means = {}


def tex_mean(tid):
	"""Mean linear colour of a diffuse texture."""
	if tid not in _means:
		img = tex_image(tid, "diff")
		px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
		img.pixels.foreach_get(px)
		px = px.reshape(-1, 4)[:, :3]  # byte images: raw sRGB / 255 (no colour management)
		px = np.where(px <= 0.04045, px / 12.92, ((px + 0.055) / 1.055) ** 2.4)
		_means[tid] = px.mean(axis=0)
	return _means[tid]


class NT:
	"""Small node-tree helper."""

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

	def noise(self, vec, scale, detail=3.0, rough=0.55, w=None):
		nz = self.n("ShaderNodeTexNoise", noise_dimensions="4D")
		nz.inputs["Scale"].default_value = scale
		nz.inputs["Detail"].default_value = detail
		nz.inputs["Roughness"].default_value = rough
		self.link(vec, nz.inputs["Vector"])
		if w is not None:
			self.link(w, nz.inputs["W"])
		return nz.outputs["Fac"]

	def scale_vec(self, vec, s):
		m = self.n("ShaderNodeMapping", vector_type="POINT")
		m.inputs["Scale"].default_value = s
		self.link(vec, m.inputs["Vector"])
		return m.outputs["Vector"]


def col(rgb):
	return (lin(rgb[0]), lin(rgb[1]), lin(rgb[2]), 1.0)


def _uv_u(T, uvt):
	sep = T.n("ShaderNodeSeparateXYZ")
	T.link(uvt, sep.inputs[0])
	return sep.outputs["X"]


def _uv_v(T, uvt):
	sep = T.n("ShaderNodeSeparateXYZ")
	T.link(uvt, sep.inputs[0])
	return sep.outputs["Y"]


def build_material(name, sd, target):
	"""One material per surface with all pass outputs; set_pass() relinks the output."""
	mat = bpy.data.materials.new("bake_" + name)
	mat.use_nodes = True
	T = NT(mat)
	out = T.n("ShaderNodeOutputMaterial")
	img_node = T.n("ShaderNodeTexImage")
	img_node.image = target
	T.nt.nodes.active = img_node
	uvt = T.n("ShaderNodeUVMap", uv_map="tile").outputs["UV"]
	tc = T.n("ShaderNodeTexCoord")
	obj = tc.outputs["Object"]
	oinfo = T.n("ShaderNodeObjectInfo")
	rnd = T.math("MULTIPLY", oinfo.outputs["Location"], 0.0)  # one joined object: variation comes from the object-space position
	sep = T.n("ShaderNodeSeparateXYZ")
	T.link(obj, sep.inputs[0])
	z = sep.outputs["Z"]
	size = sd.get("size_m", 2.0)
	tuv = T.scale_vec(uvt, (1.0 / size, 1.0 / size, 1.0))
	tint = sd["tint"]
	tid = sd.get("tex")
	kind = sd.get("weather", "none")
	pattern = sd.get("pattern")
	# ---- base colour
	if tid:
		ti = T.n("ShaderNodeTexImage", interpolation="Cubic")
		ti.image = tex_image(tid, "diff")
		T.link(tuv, ti.inputs["Vector"])
		hs = T.n("ShaderNodeHueSaturation")
		hs.inputs["Saturation"].default_value = sd.get("sat", 1.0)
		T.link(ti.outputs["Color"], hs.inputs["Color"])
		mean = tex_mean(tid)
		gm = float(np.dot(mean, [0.2126, 0.7152, 0.0722]))
		f = [lin(tint[i]) / max(1e-4, (mean[i] * sd.get("sat", 1.0) + gm * (1 - sd.get("sat", 1.0)))) for i in range(3)]
		mul = T.n("ShaderNodeVectorMath", operation="MULTIPLY")
		mul.inputs[1].default_value = f
		T.link(hs.outputs["Color"], mul.inputs[0])
		base = mul.outputs[0]
		if sd.get("contrast", 1.0) != 1.0:  # pull the texture's variation toward its mean (the tint)
			base = T.mix(col(tint), base, sd["contrast"])
	else:
		rgb = T.n("ShaderNodeRGB")
		rgb.outputs[0].default_value = col(tint)
		base = rgb.outputs[0]
	height = None  # bump height for patterns
	# ---- patterns
	if pattern in ("bags", "cans", "crates"):
		bw, bh, off, mortar = {"bags": (0.58, 0.17, 0.5, 0.018), "cans": (0.19, 0.36, 0.0, 0.022),
							   "crates": (0.62, 0.36, 0.5, 0.02)}[pattern]
		br = T.n("ShaderNodeTexBrick", offset=off, offset_frequency=2)
		br.inputs["Scale"].default_value = 1.0
		br.inputs["Brick Width"].default_value = bw
		br.inputs["Row Height"].default_value = bh
		br.inputs["Mortar Size"].default_value = mortar
		br.inputs["Mortar Smooth"].default_value = 0.6
		br.inputs["Bias"].default_value = 0.0
		br.inputs["Color1"].default_value = (1.08, 1.08, 1.08, 1)
		br.inputs["Color2"].default_value = (0.86, 0.86, 0.84, 1)
		br.inputs["Mortar"].default_value = (0.32, 0.31, 0.3, 1)
		T.link(uvt, br.inputs["Vector"])
		m2 = T.n("ShaderNodeVectorMath", operation="MULTIPLY")
		T.link(base, m2.inputs[0])
		T.link(br.outputs["Color"], m2.inputs[1])
		base = m2.outputs[0]
		height = T.math("SUBTRACT", 1.0, br.outputs["Fac"])
	elif pattern == "corrugated":
		wv = T.n("ShaderNodeTexWave", wave_type="BANDS", bands_direction="X", wave_profile="SIN")
		wv.inputs["Scale"].default_value = 1.0 / 0.16
		wv.inputs["Distortion"].default_value = 0.0
		T.link(uvt, wv.inputs["Vector"])
		height = wv.outputs["Fac"]
		# rust runs down the corrugations
		rn = T.noise(T.scale_vec(uvt, (2.5, 0.35, 1.0)), 2.6, 2.0, 0.45, rnd)
		base = T.mix(base, col((106, 70, 50)), T.math("MULTIPLY", T.smooth(rn, 0.5, 0.72), 0.18))
		shade = T.math("ADD", 0.86, T.math("MULTIPLY", height, 0.22))
		mm = T.n("ShaderNodeVectorMath", operation="SCALE")
		T.link(base, mm.inputs[0])
		T.link(shade, mm.inputs["Scale"])
		base = mm.outputs[0]
	elif pattern == "glass":
		# dark glass, lighter sky reflection toward the top of each pane, faint bluish tone
		gr = T.math("FRACT", T.math("MULTIPLY", z, 1.0 / 1.3))
		refl = T.smooth(gr, 0.35, 0.95)
		base = T.mix(base, col((92, 104, 116)), T.math("MULTIPLY", refl, 0.55))
	elif pattern == "net":
		nn = T.noise(obj, 1.1, 3.0, 0.5, rnd)
		base = T.mix(base, col((88, 78, 52)), T.smooth(nn, 0.5, 0.56))
		n2 = T.noise(obj, 2.3, 2.0, 0.5, rnd)
		base = T.mix(base, col((40, 46, 32)), T.math("MULTIPLY", T.smooth(n2, 0.55, 0.62), 0.8))
		vor = T.n("ShaderNodeTexVoronoi", feature="F1")
		vor.inputs["Scale"].default_value = 9.0
		T.link(obj, vor.inputs["Vector"])
		holes = T.smooth(vor.outputs["Distance"], 0.25, 0.08)
		base = T.mix(base, col((24, 26, 20)), T.math("MULTIPLY", holes, 0.6))
		height = vor.outputs["Distance"]
	elif pattern == "drum":
		# rolling hoops at 1/3 and 2/3 of 0.88 m (object z modulo the drum height)
		zz = T.math("FRACT", T.math("MULTIPLY", z, 1 / 0.88))
		hoop = T.math("MAXIMUM", T.smooth(T.math("ABSOLUTE", T.math("SUBTRACT", zz, 0.333)), 0.035, 0.012),
					  T.smooth(T.math("ABSOLUTE", T.math("SUBTRACT", zz, 0.667)), 0.035, 0.012))
		base = T.mix(base, T.mix(base, (0, 0, 0, 1), 0.35), hoop)
		height = hoop
		rn = T.noise(obj, 3.0, 4.0, 0.6, rnd)
		base = T.mix(base, col((96, 60, 40)), T.math("MULTIPLY", T.smooth(rn, 0.6, 0.75), 0.5))
	elif pattern == "louvre":
		# horizontal slats every 6 cm: a dark gap line under each slat, lit slat tops
		zz = T.math("FRACT", T.math("MULTIPLY", _uv_v(T, uvt), 1.0 / 0.065))
		gap = T.smooth(zz, 0.18, 0.02)
		base = T.mix(base, T.mix(base, (0, 0, 0, 1), 0.55), gap)
		height = zz
	elif pattern == "stripes":
		st = sd["stripe"]
		uu = T.math("FRACT", T.math("MULTIPLY", _uv_u(T, uvt), 1.0 / (2.0 * st["w_m"])))
		band = T.math("GREATER_THAN", uu, 0.5)
		base = T.mix(base, col(st["color"]), band)
		height = T.math("MULTIPLY", T.smooth(T.math("ABSOLUTE", T.math("SUBTRACT", uu, 0.5)), 0.02, 0.0), 0.3)
	elif pattern == "flowers":
		vor = T.n("ShaderNodeTexVoronoi", feature="F1")
		vor.inputs["Scale"].default_value = 26.0
		T.link(obj, vor.inputs["Vector"])
		blossom = T.smooth(vor.outputs["Distance"], 0.32, 0.18)
		pick = T.n("ShaderNodeSeparateColor")
		T.link(vor.outputs["Color"], pick.inputs[0])
		red = T.math("GREATER_THAN", pick.outputs[0], 0.45)
		bl = T.math("MULTIPLY", blossom, red)
		base = T.mix(base, col((150, 46, 40)), bl)
		height = T.math("SUBTRACT", 1.0, vor.outputs["Distance"])
	elif pattern == "sign":
		sg = sd["sign"]
		x0, z0, w, h = sg["rect_m"]
		mp = T.n("ShaderNodeMapping", vector_type="POINT")
		mp.inputs["Location"].default_value = (-x0 / w, -z0 / h, 0.0)
		mp.inputs["Scale"].default_value = (1.0 / w, 1.0 / h, 1.0)
		T.link(uvt, mp.inputs["Vector"])
		si = T.n("ShaderNodeTexImage", interpolation="Linear", extension="CLIP")
		si.image = bpy.data.images.load(os.path.join(HERE, sg["image"]), check_existing=True)
		si.image.colorspace_settings.name = "Non-Color"
		T.link(mp.outputs["Vector"], si.inputs["Vector"])
		base = T.mix(base, col(sg["ink"]), si.outputs["Color"])
	# ---- weathering by kind
	big = T.noise(obj, 0.35, 3.0, 0.5, rnd)
	mott = T.math("ADD", 0.88, T.math("MULTIPLY", big, 0.24))
	sc = T.n("ShaderNodeVectorMath", operation="SCALE")
	T.link(base, sc.inputs[0])
	T.link(mott, sc.inputs["Scale"])
	base = sc.outputs[0]
	if kind == "wall":
		gn = T.noise(obj, 1.7, 3.0, 0.6, rnd)
		zz = T.math("ADD", z, T.math("MULTIPLY", T.math("SUBTRACT", gn, 0.5), 0.6))
		band = T.smooth(zz, 0.85, 0.05)
		base = T.mix(base, col((70, 62, 50)), T.math("MULTIPLY", band, 0.55))
		st = T.noise(T.scale_vec(obj, (5.0, 5.0, 0.28)), 1.0, 3.0, 0.6, rnd)
		streak = T.smooth(st, 0.56, 0.74)
		base = T.mix(base, T.mix(base, (0, 0, 0, 1), 0.5), T.math("MULTIPLY", streak, 0.32))
		gr = T.noise(obj, 0.9, 2.0, 0.5, rnd)
		base = T.mix(base, col((84, 90, 62)), T.math("MULTIPLY", T.smooth(gr, 0.62, 0.75), T.math("MULTIPLY", band, 0.5)))
	elif kind == "roof":
		mn = T.noise(obj, 0.9, 4.0, 0.6, rnd)
		moss = T.smooth(mn, 0.6, 0.74)
		base = T.mix(base, col((86, 88, 58)), T.math("MULTIPLY", moss, 0.45))
		li = T.noise(obj, 3.5, 2.0, 0.5, rnd)
		base = T.mix(base, col((150, 146, 124)), T.math("MULTIPLY", T.smooth(li, 0.68, 0.78), 0.25))
		st = T.noise(T.scale_vec(uvt, (3.0, 0.22, 1.0)), 1.0, 3.0, 0.6, rnd)
		base = T.mix(base, T.mix(base, (0, 0, 0, 1), 0.45), T.math("MULTIPLY", T.smooth(st, 0.55, 0.75), 0.35))
	elif kind == "wood":
		lum = T.n("ShaderNodeRGBToBW")
		T.link(base, lum.inputs[0])
		base = T.mix(base, lum.outputs[0], 0.25)
		st = T.noise(T.scale_vec(obj, (6.0, 6.0, 0.4)), 1.0, 3.0, 0.6, rnd)
		base = T.mix(base, T.mix(base, (0, 0, 0, 1), 0.4), T.math("MULTIPLY", T.smooth(st, 0.55, 0.75), 0.3))
	elif kind == "burnt":
		sn = T.noise(obj, 0.8, 4.0, 0.6, rnd)
		soot = T.math("ADD", T.smooth(sn, 0.4, 0.7), T.smooth(z, 1.0, 4.0), clamp=True)
		base = T.mix(base, col((18, 17, 16)), T.math("MULTIPLY", soot, 0.6))
	albedo = T.n("ShaderNodeEmission")
	T.link(base, albedo.inputs["Color"])
	# ---- roughness pass
	rn = T.noise(obj, 2.0, 2.0, 0.5, rnd)
	rv = T.math("ADD", sd.get("rough", 0.9) - 0.05, T.math("MULTIPLY", rn, 0.1), clamp=True)
	rough = T.n("ShaderNodeEmission")
	cc = T.n("ShaderNodeCombineColor")
	T.link(rv, cc.inputs[0])
	cc.inputs[1].default_value = sd.get("edge", EDGE_BY_KIND.get(kind, 0.6))  # G: how much the worn-edge lift applies
	cc.inputs[2].default_value = 0.0
	T.link(cc.outputs[0], rough.inputs["Color"])
	# ---- edge pass
	bev = T.n("ShaderNodeBevel", samples=8)
	bev.inputs["Radius"].default_value = 0.04
	geo = T.n("ShaderNodeNewGeometry")
	dp = T.n("ShaderNodeVectorMath", operation="DOT_PRODUCT")
	T.link(bev.outputs["Normal"], dp.inputs[0])
	T.link(geo.outputs["True Normal"], dp.inputs[1])
	ev = T.math("MULTIPLY", T.math("SUBTRACT", 1.0, dp.outputs["Value"]), 8.0, clamp=True)
	edge = T.n("ShaderNodeEmission")
	T.link(ev, edge.inputs["Color"])
	# ---- normal pass (texture normal map + pattern bump)
	diff = T.n("ShaderNodeBsdfDiffuse")
	nrm = None
	ns = sd.get("normal", 1.0)
	if tid and ns > 0:
		ni = T.n("ShaderNodeTexImage", interpolation="Cubic")
		ni.image = tex_image(tid, "nor_gl")
		T.link(tuv, ni.inputs["Vector"])
		nm = T.n("ShaderNodeNormalMap", space="TANGENT", uv_map="tile")
		nm.inputs["Strength"].default_value = ns
		T.link(ni.outputs["Color"], nm.inputs["Color"])
		nrm = nm.outputs["Normal"]
	if height is not None:
		bp = T.n("ShaderNodeBump")
		bp.inputs["Strength"].default_value = 0.7
		bp.inputs["Distance"].default_value = 0.03
		T.link(height, bp.inputs["Height"])
		if nrm is not None:
			T.link(nrm, bp.inputs["Normal"])
		nrm = bp.outputs["Normal"]
	if nrm is not None:
		T.link(nrm, diff.inputs["Normal"])
	mat.use_backface_culling = False
	return mat, out, {"albedo": albedo, "rough": rough, "edge": edge, "normal": diff, "ao": diff, "ao_small": diff}


def set_pass(mats, name):
	for mat, out, nodes in mats:
		node = nodes[name]
		mat.node_tree.links.new(node.outputs[0], out.inputs["Surface"])


def bake_pass(name, objs, target, mats, size, work, samples):
	path = os.path.join(work, "%s.npy" % name)
	set_pass(mats, name)
	for ob in bpy.data.objects:
		ob.select_set(False)
	for ob in objs:
		ob.select_set(True)
	bpy.context.view_layer.objects.active = objs[0]
	target.generated_color = (0, 0, 0, 1)
	px = np.zeros(size * size * 4, dtype=np.float32)
	target.pixels.foreach_set(px)
	bk = S.render.bake
	bk.margin = 8
	bk.margin_type = "EXTEND"
	bk.use_clear = False
	bk.target = "IMAGE_TEXTURES"
	t0 = time.time()
	if name in ("albedo", "rough", "edge"):
		S.cycles.samples = 16 if name == "edge" else 1
		bpy.ops.object.bake(type="EMIT")
	elif name.startswith("ao"):
		S.cycles.samples = samples
		S.world.light_settings.distance = 1.6 if name == "ao" else 0.25
		bpy.ops.object.bake(type="AO")
	elif name == "normal":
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
	"""arr: HxWx3 in 0..1 (top row = v 1 as Blender stores bottom-up: flip handled by using Blender's own writer)."""
	h, w = arr.shape[:2]
	img = bpy.data.images.new(os.path.basename(path), w, h, alpha=False, float_buffer=False)
	img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
	q = np.round(np.clip(arr, 0, 1) * 255.0) / 255.0  # byte image pixels are written raw (alpha 1)
	rgba = np.concatenate([q, np.ones((h, w, 1))], axis=2).astype(np.float32)
	img.pixels.foreach_set(rgba.ravel())
	img.filepath_raw = path
	img.file_format = "PNG"
	S.render.image_settings.compression = 90
	img.save()
	print("WROTE", path)


def composite(p, spec, size, out_dir):
	alb = p["albedo"]
	ao = np.clip(p["ao"][:, :, 0], 0, 1)
	cav = np.clip(p["ao_small"][:, :, 0], 0, 1)
	edge = np.clip(p["edge"][:, :, 0], 0, 1)
	rough = np.clip(p["rough"][:, :, 0], 0, 1)
	ew = np.clip(p["rough"][:, :, 1], 0, 1)
	nrm = p["normal"]
	cfg = spec.get("bake", {})
	# AO floored, cavity
	aof = cfg.get("ao_floor", 0.5)
	cvf = cfg.get("cavity_floor", 0.55)
	a = alb * (aof + (1 - aof) * ao)[..., None] * (cvf + (1 - cvf) * cav)[..., None]
	# worn convex edges: edge mask where the small AO is open
	convex = edge * np.clip((cav - 0.82) / 0.15, 0, 1) * ew
	lift = cfg.get("edge_lift", 0.22)
	a = a * (1 + lift * convex[..., None]) + 0.012 * convex[..., None]
	# dust in concave corners
	concave = edge * np.clip((0.9 - cav) / 0.3, 0, 1)
	dust = np.array([lin(c) for c in cfg.get("dust", [104, 94, 78])])
	a = a + (dust - a) * (0.25 * concave)[..., None]
	# grade: muted, a little darker / cooler than the units
	g = cfg.get("grade", {"sat": 0.9, "value": 0.95, "cool": [0.985, 1.0, 1.02]})
	lum = (a * np.array([0.2126, 0.7152, 0.0722])).sum(axis=2, keepdims=True)
	a = lum + (a - lum) * g["sat"]
	a = a * g["value"] * np.array(g["cool"])
	A = down2(srgb_arr(a)) if size else srgb_arr(a)
	N = down2(nrm)
	v = N * 2 - 1
	v /= np.maximum(1e-6, np.linalg.norm(v, axis=2, keepdims=True))
	N = v * 0.5 + 0.5
	ORM = np.stack([0.6 + 0.4 * ao, rough, np.zeros_like(ao)], axis=2)
	ORM = down2(ORM)
	os.makedirs(out_dir, exist_ok=True)
	save_png(A, os.path.join(out_dir, PREFIX + "_albedo.png"), True)
	save_png(N, os.path.join(out_dir, PREFIX + "_normal.png"), False)
	save_png(ORM, os.path.join(out_dir, PREFIX + "_orm.png"), False)


def main():
	A = args_()
	spec = B.load_spec()
	size = (A.size or spec["atlas"]["size_px"]) * 2
	work = os.path.join(A.work, str(size))
	os.makedirs(work, exist_ok=True)
	names = ["albedo", "rough", "edge", "ao", "ao_small", "normal"]
	p = {}
	t0 = time.time()
	if A.reuse and all(os.path.exists(os.path.join(work, n + ".npy")) for n in names):
		for n in names:
			p[n] = np.load(os.path.join(work, n + ".npy"))
	else:
		setup(A.device, A.samples)
		for ob in list(bpy.data.objects):
			bpy.data.objects.remove(ob)
		built = B.build_meshes(spec)
		d, uv, tile = B.layout(spec, built)
		sign_surfs = {k for k, v in spec["surfaces"].items() if not k.startswith("_") and v.get("pattern") == "sign"}
		target = bpy.data.images.new("bake_target", size, size, alpha=False, float_buffer=True)
		target.colorspace_settings.name = "Non-Color"
		surfs = sorted(k for k in spec["surfaces"] if not k.startswith("_"))
		mats = [build_material(s, spec["surfaces"][s], target) for s in surfs]
		idx = {s: i for i, s in enumerate(surfs)}
		objs = []
		col_x = {}
		x = 0.0
		for pid in B.prop_ids(spec):
			fx, fy = spec["props"][pid]["footprint_m"]
			col_x[pid] = x + fx / 2
			x += fx + 30.0
		for i, (aid, kind, pid, m) in enumerate(built):
			if kind == "xp":  # mirror of xn: same UV islands, baked once
				continue
			# per-asset tile offset so the assets do not repeat the same texture placement (not on the sign: its
			# lettering is placed by the face's own metres)
			h = sum(ord(c) * (k + 1) for k, c in enumerate(aid))
			off = ((h % 97) * 0.731, (h % 89) * 0.519)
			tl = [[(u, v) if m.surfs[fi] in sign_surfs else (u + off[0], v + off[1]) for (u, v) in f]
				  for fi, f in enumerate(tile[i])]
			ob = B.to_object(bpy, aid, m, uv[i], tl, materials=[mt for mt, _, _ in mats], surf_index=idx)
			ob.location = (col_x[pid], 60.0 if kind == "xn" else 0.0, 0.0)
			objs.append(ob)
		# one object: Cycles bakes object by object over the whole image, so 18 objects cost 18 full passes
		for ob in bpy.data.objects:
			ob.select_set(ob in objs)
		bpy.context.view_layer.objects.active = objs[0]
		bpy.ops.object.join()
		objs = [bpy.context.view_layer.objects.active]
		objs[0].name = "bake_all"
		bpy.ops.mesh.primitive_plane_add(size=4000, location=(x / 2, 30, 0))
		gnd = bpy.context.active_object
		gm = bpy.data.materials.new("ground")
		gnd.data.materials.append(gm)
		for n in names:
			p[n] = bake_pass(n, objs, target, mats, size, work, A.samples)
	t1 = time.time()
	composite(p, spec, size, A.out)
	print("BAKE TOTAL %.1f s (passes %.1f s)" % (time.time() - t0, t1 - t0))


if __name__ == "__main__":
	main()
