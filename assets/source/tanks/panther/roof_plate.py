"""Where can the team plate lie? Largest flat clear rectangles on the turret roof, in the Godot Turret frame.
    blender -b --factory-startup -P .../roof_plate.py -- [glb]
Rays from above on a 1 cm grid; clear = roof within 4 mm of its flat height, with 1.5 cm air to everything that stands up."""
import json
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ID = json.load(open(os.path.join(HERE, "spec.json"), encoding="utf-8"))["id"]
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
glb = argv[0] if argv else os.path.join(HERE, "..", "..", "..", "models", "tanks", ID + ".glb")
for o in list(bpy.data.objects):
	bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(glb))
bpy.context.view_layer.update()
T = bpy.data.objects["Turret"]
b = BVHTree.FromPolygons([v.co.copy() for v in T.data.vertices], [list(p.vertices) for p in T.data.polygons])
xs, ys = np.arange(-1.0, 1.001, 0.01), np.arange(-1.2, 1.201, 0.01)
H = np.array([[(lambda h: h[0].z if h[0] else -1.0)(b.ray_cast(Vector((x, y, 3)), Vector((0, 0, -1)))) for x in xs] for y in ys])
v, n_ = np.unique(np.round(H[(H > 0.7) & (H < 0.9)], 3), return_counts=True)
roof = v[np.argmax(n_)]
bad = np.abs(H - roof) > 0.004
for _ in range(2):  # 1.5 - 2 cm air
	g = bad.copy()
	g[1:] |= bad[:-1]
	g[:-1] |= bad[1:]
	g[:, 1:] |= bad[:, :-1]
	g[:, :-1] |= bad[:, 1:]
	bad = g
S = np.pad(np.cumsum(np.cumsum(bad, 0), 1), ((1, 0), (1, 0)))
print("ROOF flat height %.3f above the ring" % roof)
for w, l in ((0.5, 0.45), (0.45, 0.45), (0.42, 0.5), (0.40, 0.5), (0.40, 0.45), (0.40, 0.4), (0.38, 0.6), (0.36, 0.6), (0.36, 0.5), (0.34, 0.6), (0.34, 0.7), (0.30, 0.7)):
	a, c = int(round(w * 100)), int(round(l * 100))
	n = S[c:, a:] - S[:-c, a:] - S[c:, :-a] + S[:-c, :-a]
	k = np.argwhere(n == 0)
	if len(k):
		m = k.mean(0)
		i, j = k[np.argmin(((k - m) ** 2).sum(1))]
		print("ROOF %.2f x %.2f fits at %d places, e.g. centre x %+.2f z %+.2f (Godot Turret frame)" % (w, l, len(k), xs[j] + w / 2, -(ys[i] + l / 2)))
	else:
		print("ROOF %.2f x %.2f does not fit" % (w, l))
