"""Proof that no marking plate of the builder is left in the baked glbs, and that the markings are whole in the texture.
    blender -b --factory-startup -P .../check_baked_markings.py -- [folder with the unbaked glbs of the same build]
1. Every face of every body mesh in <id>.glb and <id>_variants.glb whose old palette UV (second UV set) is a marking paint (white, black,
   marking red, and their worn twins) is counted: this model uses those paints for markings only, so the count must be 0.
2. With the unbaked glbs (default: the bake's input cache): their marking faces are the decals; none of these faces may be found again in
   the baked mesh (same three corners within 0.05 mm), and unbaked minus baked triangles must be exactly the decals.
3. On a 4 mm grid over each marking a ray meets the plate; the albedo there must be dark inside the fill and light on the outline.
   Reported: share of grid points with the right tone, for the default and the camo albedo. Exit code 1 on a failure."""
import json
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import texture_bake as tb  # noqa: E402  (marking_sdf: the shapes as painted)

ID = json.load(open(os.path.join(HERE, "spec.json"), encoding="utf-8"))["id"]
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
PAL = json.load(open(os.path.join(ROOT, "assets/source/tanks/palette.json"), encoding="utf-8"))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RAW = argv[0] if argv else "/data/art/work/panzer_lanes/tank_texture/%s/input" % ID
PAINTS = ("white", "black", "marking_red")
CELLS = {}
for nm in PAINTS:
	if nm in PAL["swatches"]:
		i = PAL["swatches"][nm]["index"]
		CELLS[i] = CELLS[i + PAL["edge_wear"]["swatch_index_offset"]] = nm


def load(path):
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o)
	bpy.ops.import_scene.gltf(filepath=path)
	bpy.context.view_layer.update()
	out = {}
	for o in bpy.data.objects:
		if o.type != "MESH" or o.name.startswith("Track"):
			continue
		me = o.data
		me.calc_loop_triangles()
		uv = me.uv_layers[-1].data  # palette UV: the only set before the bake, the second one after it
		tris = []
		for t in me.loop_triangles:
			c = sum((uv[li].uv for li in t.loops), Vector((0, 0))) / 3
			row, col = int((1 - c.y) * PAL["size"]) // PAL["swatch_px"], int(c.x * PAL["size"]) // PAL["swatch_px"]
			name = CELLS.get(row * (PAL["size"] // PAL["swatch_px"]) + col) if row < PAL["swatch_rows"] else None
			tris.append((name, [o.matrix_world @ me.vertices[i].co for i in t.vertices], [me.uv_layers[0].data[li].uv.copy() for li in t.loops]))
		out[o.name] = tris
	return out


key = lambda t: tuple(sorted(tuple(round(c / 5e-5) for c in p) for p in t))
bad = 0
baked = {}
for suffix in ("", "_variants"):
	b = load(os.path.join(ROOT, "assets/models/tanks/%s%s.glb" % (ID, suffix)))
	baked.update(b)
	raw_path = os.path.join(RAW, ID + suffix + ".glb")
	raw = load(raw_path) if os.path.exists(raw_path) else {}
	for nm, tris in sorted(b.items()):
		left = sum(1 for t in tris if t[0])
		line = "LEFTOVER %s%s %-20s marking-paint faces in the baked mesh: %d" % (ID, suffix, nm, left)
		if nm in raw:
			dec = [t for t in raw[nm] if t[0]]
			have = {key(t[1]) for t in tris}
			again = sum(1 for t in dec if key(t[1]) in have)
			line += "; decal triangles before the bake %d, found again %d, triangles %d -> %d (minus %d)" % (len(dec), again, len(raw[nm]), len(tris), len(raw[nm]) - len(tris))
			left += again + (len(raw[nm]) - len(tris) != len(dec))
		bad += left > 0
		print(line)
if not RAW or not os.path.exists(os.path.join(RAW, ID + ".glb")):
	print("LEFTOVER no unbaked glbs in %s: only count 1 was made" % RAW)

marks = json.load(open(os.path.join(ROOT, "assets/source/tanks/specs/%s.json" % ID), encoding="utf-8"))["paint"]["markings"]
images = {}
for kind in ("albedo", "albedo_camo"):
	im = bpy.data.images.load(os.path.join(ROOT, "assets/textures/tanks/%s/%s_%s.png" % (ID, ID, kind)))
	images[kind] = np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], -1)[..., :3]
for kind, lst in (("cross", marks["crosses"]), ("number", marks["numbers"])):
	for m in lst:
		tris = baked[m["node"]]
		bvh = BVHTree.FromPolygons([p for t in tris for p in t[1]], [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(len(tris))], all_triangles=True)
		c, u, up = (Vector(m[k]) for k in ("c", "u", "up"))
		n = u.cross(up)
		w = m["size"] / 2 if kind == "cross" else m["height"] * 1.35
		h = m["size"] / 2 if kind == "cross" else m["height"] * 0.56
		X, Y = np.meshgrid(np.arange(-w, w, 0.004), np.arange(-h, h, 0.004))
		x, y = X.ravel(), Y.ravel()
		fill, line = tb.marking_sdf(dict(m, kind=kind), x, y)
		want = np.where(fill < -0.006, 1, np.where((line < -0.003) & (fill > 0.003), 2, 0))
		off, got = 0.0, {k: np.zeros(len(x)) for k in images}
		for i in np.nonzero(want)[0]:
			hit = bvh.ray_cast(c + u * float(x[i]) + up * float(y[i]) + n * 0.05, -n, 0.1)
			if hit[0] is None:
				off = 1.0
				continue
			off = max(off, abs(hit[3] - 0.05))
			t = tris[hit[2]]
			a, b_, d = t[1]
			v0, v1, v2 = b_ - a, d - a, hit[0] - a
			d00, d01, d11, d20, d21 = v0.dot(v0), v0.dot(v1), v1.dot(v1), v2.dot(v0), v2.dot(v1)
			den = d00 * d11 - d01 * d01
			p, q = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
			uv = t[2][0] * (1 - p - q) + t[2][1] * p + t[2][2] * q
			for k, im in images.items():
				got[k][i] = im[min(int(uv.y * im.shape[0]), im.shape[0] - 1), min(int(uv.x * im.shape[1]), im.shape[1] - 1)].mean()
		r = []
		for k, g in got.items():
			f, o = (g[want == 1] < 0.36).mean(), (g[want == 2] > 0.42).mean()
			r.append("%s fill dark %.1f %%, outline light %.1f %%" % (k, f * 100, o * 100))
			bad += f < 0.97 or o < 0.90
		bad += off > 0.0015
		print("MARKING %s %s at y %.2f: plate within %.2f mm of the marking's plane; %s" % (m["node"], m.get("text", kind), m["c"][1], off * 1000, "; ".join(r)))
print("BAKED MARKINGS", "ok" if not bad else "%d FAILURES" % bad)
sys.stdout.flush()
os._exit(1 if bad else 0)
