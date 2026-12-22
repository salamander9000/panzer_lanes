"""Do the per-plate values survive the bake? Area-weighted mean luminance (linear) of the albedo per plate group, unbaked (palette x vertex
colour) against baked (atlas), dunkelgelb parts only.  blender -b --factory-startup -P .../plate_values.py -- [folder with the unbaked glbs]"""
import json
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
ID = json.load(open(os.path.join(HERE, "spec.json"), encoding="utf-8"))["id"]
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RAW = argv[0] if argv else "/data/art/work/panzer_lanes/tank_texture/%s/input" % ID
lin = lambda c: np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
LUM = np.array([0.2126, 0.7152, 0.0722])


def pixels(im):
	return np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], -1)[..., :3]


def group(o, c, n):
	z = c.z
	if o == "Gun":
		return "gun tube" if c.y > 1.45 else None
	if o == "Turret":
		return "turret roof" if n.z > 0.97 and z < 2.73 else "turret sides" if abs(n.x) > 0.6 and z < 2.6 else None
	if o == "Hull":
		if n.z > 0.97 and 1.87 < z < 1.90:
			return "hull roof and deck"
		if 0.5 < n.y < 0.65 and 0.75 < n.z < 0.87:
			return "glacis"
		if abs(n.x) > 0.8 and 1.25 < z < 1.85:
			return "hull sides"
	return None


res = {}
for kind, folder in (("unbaked", RAW), ("baked", os.path.join(ROOT, "assets/models/tanks"))):
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o)
	bpy.ops.import_scene.gltf(filepath=os.path.join(folder, ID + ".glb"))
	bpy.context.view_layer.update()
	if kind == "baked":
		img = lin(pixels(bpy.data.images.load(os.path.join(ROOT, "assets/textures/tanks/%s/%s_albedo.png" % (ID, ID)))))
	for ob in [o for o in bpy.data.objects if o.name in ("Hull", "Turret", "Gun")]:
		me = ob.data
		me.calc_loop_triangles()
		if kind == "unbaked":
			img = lin(pixels(next(n for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE").image))
			col = me.color_attributes[0].data
		uv = me.uv_layers[0].data
		for t in me.loop_triangles:
			g = group(ob.name, ob.matrix_world @ t.center, ob.matrix_world.to_3x3() @ t.normal)
			if not g:
				continue
			for w in ((1 / 3, 1 / 3, 1 / 3), (0.6, 0.2, 0.2), (0.2, 0.6, 0.2), (0.2, 0.2, 0.6), (0.1, 0.45, 0.45), (0.45, 0.1, 0.45), (0.45, 0.45, 0.1)):
				u = sum(uv[l].uv.x * k for l, k in zip(t.loops, w)) % 1.0
				v = sum(uv[l].uv.y * k for l, k in zip(t.loops, w)) % 1.0
				c = img[min(int(v * img.shape[0]), img.shape[0] - 1), min(int(u * img.shape[1]), img.shape[1] - 1)]
				if kind == "unbaked":
					c = c * sum(np.array(col[l].color[:3]) * k for l, k in zip(t.loops, w))
				if c[0] > 1.9 * c[2] and c[1] > 0.6 * c[0]:  # dunkelgelb only, not the camo colours
					res.setdefault((g, kind), []).append((float(c @ LUM), t.area))
val = {k: sum(a * b for a, b in v) / sum(b for _, b in v) for k, v in res.items()}
for g in ("gun tube", "turret sides", "turret roof", "hull sides", "glacis", "hull roof and deck"):
	r = [val.get((g, k), float("nan")) for k in ("unbaked", "baked")]
	print("PLATE %-20s unbaked %.3f (%.2f of the gun)   baked %.3f (%.2f of the gun)" % (g, r[0], r[0] / val[("gun tube", "unbaked")], r[1], r[1] / val[("gun tube", "baked")]))
