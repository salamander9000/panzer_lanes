"""Do the round, cast and bent parts sit on the armour? (check_attached.py measures boxes only.)
    blender -b --factory-startup -P .../seat_check.py -- <glb built with `--full closed`> [generated spec json]
For every spec part with an `outline`: at each outline point and in the middle of each outline edge, 1 and 3 mm beside the part and 0.6 mm
beyond its foot, is there armour? Inside = most of seven rays find more ways out of solids than into them (the tank is a union
of solids; `--full closed` gives the ones built without a bottom one). If not, the gap = distance from the foot `into` the next surface. FAIL above 6 mm, WARN above
3 mm, declared stand-offs are listed. Exit code 1 on a FAIL."""
import json
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
HERE = os.path.dirname(os.path.abspath(__file__))
ID = json.load(open(os.path.join(HERE, "spec.json"), encoding="utf-8"))["id"]
SPEC = json.load(open(argv[1] if len(argv) > 1 else os.path.join(HERE, "..", "specs", ID + ".json"), encoding="utf-8"))
for o in list(bpy.data.objects):
	bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=argv[0])
bpy.context.view_layer.update()
count = {"OK": 0, "WARN": 0, "FAIL": 0, "STANDOFF": 0}
for node, parts in (("Hull", SPEC["hull"]), ("Turret", SPEC["turret"]), ("Gun", SPEC["gun"]["parts"])):
	o = bpy.data.objects[node]
	bvh = BVHTree.FromPolygons([o.matrix_world @ v.co for v in o.data.vertices], [list(p.vertices) for p in o.data.polygons])
	o.data.calc_loop_triangles()
	X = np.array([[tuple(o.matrix_world @ o.data.vertices[i].co) for i in t.vertices] for t in o.data.loop_triangles])
	A, E1, E2 = X[:, 0], X[:, 1] - X[:, 0], X[:, 2] - X[:, 0]
	N = np.cross(E1, E2)

	def winding(q, v):
		"""Ways out minus ways in along a ray, every triangle counted (also two lying in one plane)."""
		v = np.array(v)
		det = -(N @ v)
		s_ = np.array(q) - A
		c = np.cross(s_, v)
		with np.errstate(divide="ignore", invalid="ignore"):
			a_, b_, t = (E2 * c).sum(1) / det, -(E1 * c).sum(1) / det, (s_ * N).sum(1) / det
		hit = (np.abs(det) > 1e-14) & (a_ >= 0) & (b_ >= 0) & (a_ + b_ < 1) & (t > 0)
		return int((det[hit] < 0).sum()) - int((det[hit] > 0).sum())
	n = {}
	for p in parts:
		if "outline" not in p:
			continue
		n[p["name"]] = n.get(p["name"], 0) + 1
		pts, d = [Vector(q) for q in p["outline"]], Vector(p["into"])
		mid = sum(pts, Vector()) / len(pts)
		if len(pts) > 2 and p["type"] not in ("tube", "cyl") or p["name"] == "headlight_foot":
			pts += [(a + b) / 2 for a, b in zip(pts, pts[1:] + pts[:1])]
			pairs = [(q + (mid - q).normalized() * 0.002, [q + (q - mid).normalized() * k for k in (0.001, 0.003)]) for q in pts]
		else:  # bars and handles: the outline is the feet on the bar's axis; beside the foot = 2 cm away
			u = d.orthogonal().normalized()
			pairs = [(q, [q + k * 0.02 for k in (u, -u, d.cross(u), -d.cross(u))]) for q in pts]
		u = d.orthogonal().normalized()
		w = d.cross(u)

		def inside(q, r):
			votes = 0
			for v in (d, d + u * 0.31, d - u * 0.33, d + w * 0.29, d - w * 0.32, r, r + d * 0.7):
				votes += winding(q, v.normalized()) > 0
			return votes >= 4
		gaps = []
		for q, beside in pairs:
			if any(inside(b + d * 0.0006, (b - q).normalized()) for b in beside):
				gaps.append(0.0)
				continue
			o, g = q - d * 0.0005, 1.0
			for _ in range(4):  # the part's own foot looks along `into`: skip it
				h = bvh.ray_cast(o, d, 3.0)
				if h[0] is None:
					break
				if h[1].dot(d) < 0:
					g = max((h[0] - q).dot(d), 0.0)
					break
				o = h[0] + d * 2e-5
			gaps.append(g)
		g = max(gaps) * 1000
		v = "OK" if g <= 3 else "WARN" if g <= 6 else "FAIL"
		if v != "OK" and "standoff" in p:
			v = "STANDOFF"
		count[v] += 1
		if v != "OK":
			print("SEAT %-8s %-6s %-26s %-7s max gap %6.1f mm, %d of %d points over 3 mm %s" % (v, node, "%s~%d" % (p["name"], n[p["name"]]), p["type"], g,
				  sum(x > 0.003 for x in gaps), len(gaps), p.get("standoff", "")))
print("SEAT TOTAL", " ".join("%s %d" % kv for kv in count.items()))
sys.stdout.flush()
os._exit(1 if count["FAIL"] else 0)
