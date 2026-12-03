"""Bake the shared nature atlas (albedo, normal, ORM) for every prop of build_nature.py.

    flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/nature/bake_nature.py -- \
        [--out assets/textures/world/nature] [--size 2048] [--device CUDA|OPTIX|CPU] [--samples 32]

Rebuilds the props in memory with build_nature.py (same geometry and atlas UVs as the exported glbs), paints every
surface kind of specs/nature.json with a Cycles shader (CC0 tiling sources from assets/textures/world/nature/source,
box-projected in object space, graded to the muted NW-Europe palette, procedural moss / lichen / dirt / streak /
edge layers, height-map cavity, ray-traced AO) and bakes it into one 2048 atlas:

  world_nature_albedo.png  sRGB, AO and cavity partly multiplied in (like the tank bake)
  world_nature_normal.png  tangent space, OpenGL (Y+), from the box-projected height maps (bump)
  world_nature_orm.png     R = AO (floored at 0.5), G = roughness, B = metallic (0)

Tile props bake with copies of themselves at +-segment_m (AO and texture continue over the joint: textures repeat
an integer number of times per segment and the noise is periodic in x), every prop on its own patch of ground
(contact AO), 40 m+ from the next prop. Fixed seed; GPU (Cycles); run under the shared bake lock.
The glbs are not touched (build_nature.py writes them); the Godot materials are world_nature.tres /
world_nature_canopy.tres beside the PNGs.
"""
import argparse
import json
import math
import os
import sys
import time
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[3]
sys.path.insert(0, str(HERE))
import build_nature as bn  # noqa: E402

SPEC = bn.SPEC
KINDS = {k: v for k, v in SPEC["kinds"].items() if not k.startswith("_")}
SRC = REPO / "assets/textures/world/nature/source"
CANOPY_SHADE = ("leaf_oak", "leaf_poplar", "leaf_pine", "foliage_hedge")


def args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", default=str(REPO / "assets/textures/world/nature"))
	p.add_argument("--size", type=int, default=SPEC["atlas"]["size"])
	p.add_argument("--device", default="CUDA")
	p.add_argument("--samples", type=int, default=32)
	return p.parse_args(argv)


def lin(c):
	return [((x / 255.0) / 12.92) if x / 255.0 <= 0.04045 else ((x / 255.0 + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


# ---------------------------------------------------------------- node helpers

class G:
	def __init__(self, mat):
		self.nt = mat.node_tree
		for n in list(self.nt.nodes):
			self.nt.nodes.remove(n)

	def n(self, t, **kw):
		node = self.nt.nodes.new(t)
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

	def maprange(self, v, a, b, c=0.0, d=1.0, smooth=True):
		m = self.n("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP" if smooth else "LINEAR", clamp=True)
		self.link(v, m.inputs["Value"])
		m.inputs["From Min"].default_value = a
		m.inputs["From Max"].default_value = b
		m.inputs["To Min"].default_value = c
		m.inputs["To Max"].default_value = d
		return m.outputs["Result"]

	def mix(self, fac, a, b, blend="MIX"):
		m = self.n("ShaderNodeMix", data_type="RGBA", blend_type=blend)
		for sock, v in ((m.inputs[0], fac), (m.inputs[6], a), (m.inputs[7], b)):
			if isinstance(v, (int, float)):
				sock.default_value = v
			elif isinstance(v, (list, tuple)):
				sock.default_value = v
			else:
				self.link(v, sock)
		return m.outputs[2]

	def grey(self, v):
		c = self.n("ShaderNodeCombineColor")
		for i in range(3):
			self.link(v, c.inputs[i])
		return c.outputs[0]


def build_material(mat, kind, cfg, period, tile_m):
	"""Shader with four outputs selected by set_pass: albedo / ao / rough (emission) and normal (BSDF)."""
	g = G(mat)
	out = g.n("ShaderNodeOutputMaterial")
	tc = g.n("ShaderNodeTexCoord")
	obj = tc.outputs["Object"]
	sep = g.n("ShaderNodeSeparateXYZ")
	g.link(obj, sep.inputs[0])
	x, y, z = sep.outputs[0], sep.outputs[1], sep.outputs[2]
	nsep = g.n("ShaderNodeSeparateXYZ")
	g.link(tc.outputs["Normal"], nsep.inputs[0])
	nz = nsep.outputs[2]
	# noise coordinates: periodic in x for tile props (x on a circle of circumference L)
	if period:
		k = 2 * math.pi / period
		th = g.math("MULTIPLY", x, k)
		rr = period / (2 * math.pi)
		cx = g.math("MULTIPLY", g.math("COSINE", th), rr)
		cy = g.math("MULTIPLY", g.math("SINE", th), rr)
		cv = g.n("ShaderNodeCombineXYZ")
		g.link(cx, cv.inputs[0]); g.link(cy, cv.inputs[1]); g.link(y, cv.inputs[2])
		vec, w = cv.outputs[0], z
		vec_s, w_s = vec, g.math("MULTIPLY", z, 0.15)
	else:
		vec, w = obj, None
		cs = g.n("ShaderNodeCombineXYZ")
		g.link(x, cs.inputs[0]); g.link(y, cs.inputs[1]); g.link(g.math("MULTIPLY", z, 0.15), cs.inputs[2])
		vec_s, w_s = cs.outputs[0], None
	seed_ctr = [0]

	def noise(cell, streak=False, detail=2.0):
		seed_ctr[0] += 1
		nn = g.n("ShaderNodeTexNoise", noise_dimensions="4D")
		g.link(vec_s if streak else vec, nn.inputs["Vector"])
		ww = w_s if streak else w
		off = 3.17 * seed_ctr[0] + 0.71 * len(kind)
		if ww is None:
			nn.inputs["W"].default_value = off
		else:
			g.link(g.math("ADD", ww, off), nn.inputs["W"])
		nn.inputs["Scale"].default_value = 1.0 / cell
		nn.inputs["Detail"].default_value = detail
		nn.inputs["Roughness"].default_value = 0.55
		return nn.outputs["Fac"]

	# source texture, box projected (grain x: swap x and z so the image's v axis runs along x)
	src = cfg.get("src")
	h = None
	if src:
		mp = g.n("ShaderNodeMapping")
		g.link(obj, mp.inputs["Vector"])
		s = 1.0 / tile_m
		mp.inputs["Scale"].default_value = (s, s, s)
		if cfg.get("grain") == "x":
			mp.inputs["Rotation"].default_value = (0.0, math.pi / 2, 0.0)

		def img(name, cs):
			t = g.n("ShaderNodeTexImage", projection="BOX", projection_blend=0.3, extension="REPEAT", interpolation="Cubic")
			t.image = bpy.data.images.load(str(SRC / name), check_existing=True)
			t.image.colorspace_settings.name = cs
			g.link(mp.outputs["Vector"], t.inputs["Vector"])
			return t.outputs["Color"]
		col = img(src + "_albedo.jpg", "sRGB")
		h = img(src + "_height.jpg", "Non-Color")
		h = g.math("MULTIPLY", h, 1.0)
		if cfg.get("contrast"):  # flatten the source's own low-frequency mottle (it repeats with tile_m)
			bc = g.n("ShaderNodeBrightContrast")
			bc.inputs["Contrast"].default_value = cfg["contrast"]
			g.link(col, bc.inputs["Color"])
			col = bc.outputs["Color"]
		hsv = g.n("ShaderNodeHueSaturation")
		hsv.inputs["Saturation"].default_value = cfg.get("sat", 1.0)
		hsv.inputs["Value"].default_value = cfg.get("val", 1.0)
		g.link(col, hsv.inputs["Color"])
		bwn = g.n("ShaderNodeRGBToBW")
		g.link(hsv.outputs["Color"], bwn.inputs[0])
		bw = bwn.outputs[0]
		bw2 = g.math("MULTIPLY", bw, 2.2)
		tinted = g.mix(1.0, lin(cfg["tint"]), g.grey(bw2), "MULTIPLY")
		base = g.mix(cfg.get("tint_mix", 0.5), hsv.outputs["Color"], tinted)
	else:
		bw = g.math("ADD", g.math("MULTIPLY", noise(0.05, detail=4.0), 0.3), 0.35)
		h = noise(0.04, detail=4.0)
		base = g.mix(1.0, lin(cfg["tint"]), g.grey(g.math("MULTIPLY", bw, 2.0)), "MULTIPLY")
	if "var" in cfg:
		v = cfg["var"]
		f = g.maprange(noise(v["cell_m"]), 0.25, 0.75, 1 - v["amp"], 1 + v["amp"], smooth=False)
		base = g.mix(1.0, base, g.grey(f), "MULTIPLY")
	for L in cfg.get("layers", []):
		mask = None
		mk = L["mask"]

		def mul(a, b):
			return b if a is None else g.math("MULTIPLY", a, b)
		if "noise" in mk:
			c, lo, hi = mk["noise"]
			mask = mul(mask, g.maprange(noise(c), lo, hi))
		if "streak" in mk:
			c, lo, hi = mk["streak"]
			mask = mul(mask, g.maprange(noise(c, streak=True), lo, hi))
		if "nz" in mk:
			mask = mul(mask, g.maprange(nz, mk["nz"][0], mk["nz"][1]))
		if "below" in mk:
			mask = mul(mask, g.maprange(z, mk["below"][0], mk["below"][1], 1.0, 0.0))
		if "above" in mk:
			mask = mul(mask, g.maprange(z, mk["above"][0], mk["above"][1], 0.0, 1.0))
		if "edge" in mk:
			wdt, lo, hi = mk["edge"]
			bev = g.n("ShaderNodeBevel", samples=8)
			bev.inputs["Radius"].default_value = wdt
			geo = g.n("ShaderNodeNewGeometry")
			dot = g.n("ShaderNodeVectorMath", operation="DOT_PRODUCT")
			g.link(bev.outputs[0], dot.inputs[0]); g.link(geo.outputs["Normal"], dot.inputs[1])
			e = g.math("SUBTRACT", 1.0, dot.outputs["Value"])
			mask = mul(mask, g.maprange(e, lo, hi))
		if "cavity" in mk and h is not None:
			mask = mul(mask, g.maprange(h, mk["cavity"][0], mk["cavity"][1], 1.0, 0.0))
		det = L.get("detail", 0.5)
		dm = g.math("ADD", g.math("MULTIPLY", g.math("SUBTRACT", g.math("MULTIPLY", bw, 2.0), 1.0), det), 1.0)
		lc = g.mix(1.0, lin(L["col"]), g.grey(dm), "MULTIPLY")
		base = g.mix(g.math("MULTIPLY", mask, L.get("mix", 1.0)), base, lc)
	if kind in CANOPY_SHADE:
		base = g.mix(1.0, base, g.grey(g.maprange(nz, -0.8, 0.85, 0.7, 1.08, smooth=False)), "MULTIPLY")
	cav = cfg.get("cavity", 0.0)
	if cav and h is not None:
		cm = g.math("ADD", g.math("MULTIPLY", h, cav), 1.0 - cav)
		base = g.mix(1.0, base, g.grey(cm), "MULTIPLY")
	ao = g.n("ShaderNodeAmbientOcclusion", samples=16, only_local=False)
	ao.inputs["Distance"].default_value = cfg.get("ao_dist", 1.0)
	aa = cfg.get("ao_albedo", 0.5)
	aom = g.math("ADD", g.math("MULTIPLY", ao.outputs["AO"], aa), 1.0 - aa)
	albedo = g.mix(1.0, base, g.grey(aom), "MULTIPLY")
	# outputs
	em_alb = g.n("ShaderNodeEmission")
	g.link(albedo, em_alb.inputs["Color"])
	em_ao = g.n("ShaderNodeEmission")
	g.link(g.grey(ao.outputs["AO"]), em_ao.inputs["Color"])
	rough = g.math("ADD", g.math("MULTIPLY", g.math("SUBTRACT", 0.5, h), 0.12), cfg.get("rough", 0.9), clamp=True)
	em_r = g.n("ShaderNodeEmission")
	g.link(g.grey(rough), em_r.inputs["Color"])
	bsdf = g.n("ShaderNodeBsdfPrincipled")
	bump = g.n("ShaderNodeBump")
	bump.inputs["Strength"].default_value = min(1.0, 0.55 * cfg.get("bump", 0.5))
	bump.inputs["Distance"].default_value = 0.02
	g.link(h, bump.inputs["Height"])
	g.link(bump.outputs["Normal"], bsdf.inputs["Normal"])
	target = g.n("ShaderNodeTexImage", name="BAKE_TARGET")
	mat["_outs"] = 1
	g.outs = {"albedo": em_alb.outputs[0], "ao": em_ao.outputs[0], "rough": em_r.outputs[0], "normal": bsdf.outputs[0]}
	return g, out, target


def kind_tile(kind, cfg, sp):
	t = cfg.get("tile_m", 1.0)
	if sp["fit"] == "tile":
		L = sp["segment_m"]
		t = L / max(1, round(L / t))
	return t


def main():
	a = args()
	t0 = time.time()
	bn.reset_scene()
	ids = bn.ids_all()
	built = bn.build_all(ids, bn.layout_offsets(ids))
	bn.unwrap(built)
	scene = bpy.context.scene
	col = scene.collection
	# per prop x kind materials (tile period and texture repeat depend on the prop)
	graphs = []
	targets = []
	bake_objs = []
	for pid in ids:
		sp = bn.PROPS[pid]
		period = sp["segment_m"] if sp["fit"] == "tile" else None
		for node, ob in built[pid]["objects"].items():
			bake_objs.append(ob)
			for i, slot in enumerate(ob.material_slots):
				kind = slot.material.name[len("kind_"):]
				m = bpy.data.materials.new("%s@%s" % (kind, pid))
				m.use_nodes = True
				g, out, target = build_material(m, kind, KINDS[kind], period, kind_tile(kind, KINDS[kind], sp))
				ob.material_slots[i].material = m
				graphs.append((g, out))
				targets.append((m, target))
		# AO context: ground patch + neighbours of tile segments
		root = built[pid]["root"]
		if pid != "bridge_deck_stone":
			fx, fy = sp["footprint_m"]
			bpy.ops.mesh.primitive_plane_add(size=1.0, location=tuple(root.location))
			gp = bpy.context.active_object
			gp.scale = (fx + 10 + (2 * sp["segment_m"] if period else 0), fy + 10, 1)
		if period:
			for node, ob in built[pid]["objects"].items():
				for k in (-2, -1, 1, 2):
					d = ob.copy()
					col.objects.link(d)
					d.parent = None
					d.matrix_world = ob.matrix_world.copy()
					d.location.x += k * sp["segment_m"]
	print("BAKE setup %.1fs" % (time.time() - t0))
	try:
		scene.render.engine = "CYCLES"
	except TypeError as e:
		print(e)
	scene.cycles.device = "CPU"
	if a.device != "CPU":
		try:
			prefs = bpy.context.preferences.addons["cycles"].preferences
			prefs.compute_device_type = a.device
			prefs.get_devices()
			for d in prefs.devices:
				d.use = d.type == a.device
			scene.cycles.device = "GPU"
		except Exception as e:
			print("GPU unavailable:", e)
	scene.cycles.seed = SPEC["atlas"]["seed"]
	scene.cycles.use_denoising = False
	scene.render.bake.margin = SPEC["atlas"]["bake_margin_px"]
	scene.render.bake.margin_type = "EXTEND"
	size = a.size
	imgs = {}
	for name, cs in (("albedo", "sRGB"), ("ao", "Non-Color"), ("rough", "Non-Color"), ("normal", "Non-Color")):
		im = bpy.data.images.new("bake_" + name, size, size, alpha=False, float_buffer=False)
		im.colorspace_settings.name = cs
		imgs[name] = im
	samples = {"albedo": a.samples, "ao": a.samples, "rough": 4, "normal": 8}
	for pas in ("albedo", "ao", "rough", "normal"):
		t1 = time.time()
		for (g, out) in graphs:
			g.link(g.outs[pas], out.inputs["Surface"])
		for m, t in targets:
			t.image = imgs[pas]
			m.node_tree.nodes.active = t
		bpy.ops.object.select_all(action="DESELECT")
		for o in bake_objs:
			o.select_set(True)
		bpy.context.view_layer.objects.active = bake_objs[0]
		scene.cycles.samples = samples[pas]
		btype = "NORMAL" if pas == "normal" else "EMIT"
		kw = dict(type=btype, use_clear=True, margin=SPEC["atlas"]["bake_margin_px"], margin_type="EXTEND", target="IMAGE_TEXTURES")
		if btype == "NORMAL":
			kw.update(normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
		bpy.ops.object.bake(**kw)
		print("BAKE %s %.1fs" % (pas, time.time() - t1))
	os.makedirs(a.out, exist_ok=True)

	def px(im):
		arr = np.empty(size * size * 4, dtype=np.float32)
		im.pixels.foreach_get(arr)
		return arr.reshape(size, size, 4)

	def save(arr, name, cs):
		im = bpy.data.images.new(name, size, size, alpha=False, float_buffer=False)
		im.colorspace_settings.name = cs
		q = np.round(np.clip(arr, 0, 1) * 255.0) / 255.0
		im.pixels.foreach_set(q.astype(np.float32).ravel())
		im.filepath_raw = os.path.join(a.out, name + ".png")
		im.file_format = "PNG"
		im.save()
		print("WROTE", im.filepath_raw)
	alb = px(imgs["albedo"])
	save(alb, "world_nature_albedo", "sRGB")
	nrm = px(imgs["normal"])
	save(nrm, "world_nature_normal", "Non-Color")
	ao = px(imgs["ao"])[..., 0]
	ro = px(imgs["rough"])[..., 0]
	orm = np.zeros((size, size, 4), dtype=np.float32)
	orm[..., 0] = 0.5 + 0.5 * ao
	orm[..., 1] = ro
	orm[..., 2] = 0.0
	orm[..., 3] = 1.0
	save(orm, "world_nature_orm", "Non-Color")
	print("BAKE total %.1fs" % (time.time() - t0))


if __name__ == "__main__":
	main()
