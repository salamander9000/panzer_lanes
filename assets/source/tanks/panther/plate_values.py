"""Do the per-plate values David chose survive the bake? Mean luminance (linear) of the plates as the player sees them.
    blender -b --factory-startup -P .../plate_values.py -- <chosen unbaked glb> [<baked glb> [<albedo png>]]
A grid of parallel rays (4 cm) falls on the tank from 8 headings at the game camera's pitch; the first surface facing the camera counts,
so roof hidden under the turret does not. Unbaked value = palette x vertex colour, baked = atlas. `yellow`: only dunkelgelb spots (told
by the palette UV, which the baked glb keeps as its second UV set), `all paint`: with the camo colours. `exhausts`: mean sRGB colour."""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
ID = json.load(open(os.path.join(HERE, "spec.json"), encoding="utf-8"))["id"]
PAL = json.load(open(os.path.join(ROOT, "assets/source/tanks/palette.json"), encoding="utf-8"))
PITCH = abs(float(json.load(open(os.path.join(ROOT, "data/view/camera.json"), encoding="utf-8"))["follow"]["pitch_deg"]))
argv = sys.argv[sys.argv.index("--") + 1:]
BAKED = argv[1] if len(argv) > 1 else os.path.join(ROOT, "assets/models/tanks/%s.glb" % ID)
ALBEDO = argv[2] if len(argv) > 2 else os.path.join(ROOT, "assets/textures/tanks/%s/%s_albedo.png" % (ID, ID))
lin = lambda c: np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
srgb = lambda c: np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055)
LUM = np.array([0.2126, 0.7152, 0.0722])
TONE = {k: np.array(PAL["swatches"][k]["srgb"]) / 255 for k in ("dunkelgelb", "olivgruen", "rotbraun", "exhaust_rust", "steel_dark", "grille")}


def pixels(im):
	return np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], -1)[..., :3]


def at(img, uv):
	return img[min(int((uv[1] % 1.0) * img.shape[0]), img.shape[0] - 1), min(int((uv[0] % 1.0) * img.shape[1]), img.shape[1] - 1)]


def load(path, baked, palette):
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o)
	bpy.ops.import_scene.gltf(filepath=path)
	bpy.context.view_layer.update()
	ring = bpy.data.objects["Turret"].matrix_world.translation.copy()
	V, F, info = [], [], []
	for o in sorted((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: o.name):
		me = o.data
		me.calc_loop_triangles()
		if not baked and palette is None and o.name == "Hull":
			palette = pixels(next(n for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE").image)
		k = len(V)
		V += [o.matrix_world @ v.co - ring for v in me.vertices]
		uvs = [l.data for l in me.uv_layers]
		col = me.color_attributes[0].data if me.color_attributes else None
		for t in me.loop_triangles:
			F.append([k + i for i in t.vertices])
			info.append((o.name, [[tuple(u[l].uv) for l in t.loops] for u in uvs], [tuple(col[l].color[:3]) for l in t.loops] if col else None))
	return V, F, info, palette


def plate(name, p, n):
	"""Point and normal relative to the ring centre."""
	if name == "Gun":
		return "gun tube" if p.y > 1.68 else "mantlet"
	if name == "Turret":
		return "turret roof" if n.z > 0.95 and p.z < 0.85 else "turret sides" if n.z < 0.6 and p.z < 0.76 else None
	if name == "Hull":
		if n.z > 0.95 and -0.02 < p.z < 0.03 and p.y > -2.95:
			return "hull deck" if p.y < 0 else "hull roof, front"
		if 0.5 < n.y < 0.65 and 0.75 < n.z < 0.87:
			return "glacis"
		if abs(n.x) > 0.8 and -0.40 < p.z < -0.02:
			return "hull sides"
	return None


def measure(path, baked, palette, atlas=None):
	V, F, info, palette = load(path, baked, palette)
	bvh = BVHTree.FromPolygons(V, F, all_triangles=True)
	acc = {}
	for h in range(8):
		a, e = math.radians(h * 45 + 20), math.radians(PITCH)
		d = -Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
		u = d.cross(Vector((0, 0, 1))).normalized()
		w = u.cross(d)
		for i in range(-140, 141):
			for j in range(-110, 111):
				o = u * (i * 0.04) + w * (j * 0.04) - d * 12
				for _ in range(8):
					loc, n, idx, _d = bvh.ray_cast(o, d, 30)
					if loc is None or n.dot(d) < 0:
						break
					o = loc + d * 1e-4
				if loc is None or n.dot(d) >= 0:
					continue
				name, uvs, col = info[idx]
				if name.startswith("Track"):
					continue
				x, y, z = (V[q] for q in F[idx])
				v0, v1, v2 = y - x, z - x, loc - x
				d00, d01, d11, d20, d21 = v0.dot(v0), v0.dot(v1), v1.dot(v1), v2.dot(v0), v2.dot(v1)
				den = d00 * d11 - d01 * d01
				if den < 1e-14:
					continue
				b1, b2 = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
				mix = lambda q: tuple(q[0][c] * (1 - b1 - b2) + q[1][c] * b1 + q[2][c] * b2 for c in range(len(q[0])))
				pc = at(palette, mix(uvs[-1]))
				tone = min(TONE, key=lambda k: float(((TONE[k] - pc) ** 2).sum()))
				c = lin(at(atlas, mix(uvs[0]))) if baked else lin(pc) * np.array(mix(col))
				g = "exhausts" if tone == "exhaust_rust" else plate(name, loc, n) if tone in ("dunkelgelb", "olivgruen", "rotbraun") else None
				if g:
					acc.setdefault((g, "all"), []).append(c)
					if tone == "dunkelgelb":
						acc.setdefault((g, "yellow"), []).append(c)
	return {k: np.mean(v, axis=0) for k, v in acc.items()}, palette


chosen, pal_img = measure(argv[0], False, None)
baked, _ = measure(BAKED, True, pal_img, pixels(bpy.data.images.load(ALBEDO)))
for kind, title in (("yellow", "yellow"), ("all", "all paint")):
	gc, gb = (float(m[("gun tube", kind)] @ LUM) for m in (chosen, baked))
	print("PLATE %-10s %-18s %8s %10s   %8s %10s" % (title, "", "chosen", "/ gun", "baked", "/ gun"))
	for g in ("gun tube", "mantlet", "turret sides", "turret roof", "hull deck", "hull roof, front", "glacis", "hull sides"):
		a, b = (float(m[(g, kind)] @ LUM) if (g, kind) in m else float("nan") for m in (chosen, baked))
		print("PLATE %-10s %-18s %8.3f %10.2f   %8.3f %10.2f" % (title, g, a, a / gc, b, b / gb))
for nm, m in (("chosen", chosen), ("baked", baked)):
	c = m[("exhausts", "all")]
	print("PLATE exhausts %-7s sRGB %s luminance %.3f red / green %.2f (linear)" % (nm, tuple(int(round(v * 255)) for v in srgb(c)), float(c @ LUM), c[0] / c[1]))
