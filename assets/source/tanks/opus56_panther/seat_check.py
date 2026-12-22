"""Do the round, cast and bent parts sit on the armour? (check_attached.py measures boxes only.)
    blender -b --factory-startup -P .../seat_check.py -- <glb built with --full> [generated spec json]
For every spec part with an `outline`: from each outline point (pulled 2 mm towards the middle) and from the middle of each
outline edge a ray goes `into` the armour, starting 0.5 mm inside the part. Gap = distance from the part's foot to the first
surface of the same node; gap 0 when that is hit from behind, or when a point just beside the foot lies under a surface
(the foot is sunk in). FAIL above 6 mm, WARN above 3 mm, declared
stand-offs are listed. The parts have no face at the foot, so a part never hits itself there. Exit code 1 on a FAIL."""
import json
import os
import sys

import bpy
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
		gaps = []
		for q, beside in pairs:
			hit = bvh.ray_cast(q - d * 0.0005, d, 1.0)
			g = 1.0 if hit[0] is None else 0.0 if hit[1].dot(d) > 0 else max(hit[3] - 0.0005, 0.0)
			for b in beside:  # under a surface right beside the part (or in a bevel's flank there): the foot is sunk into it
				up = bvh.ray_cast(b, -d, 0.05)
				if up[0] is not None and up[1].dot(-d) > 0:
					g = 0.0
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
