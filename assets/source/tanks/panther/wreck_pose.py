"""Where the gun and the turret cut into the hull in the game's wreck pose.  blender -b --factory-startup -P .../wreck_pose.py -- <glb> [step deg]
Pose as game/view/tank_view.gd (_set_dead, _wreck_turret_rotation) with data/view/models.json `wreck`: turret shifted by
turret_offset_m, rotated (pitch, yaw + rel, roll) in Godot's Y-X-Z order, gun drooped. Per relative turret yaw: contact of the
surfaces (mesh overlap) and depth = how far the lowest gun / turret surface lies under the top of the hull part there."""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
STEP = int(argv[1]) if len(argv) > 1 else 5
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..")
W = json.load(open(os.path.join(ROOT, "data", "view", "models.json"), encoding="utf-8"))["wreck"]
for o in list(bpy.data.objects):
	bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=argv[0])
bpy.context.view_layer.update()
O = {o.name: o for o in bpy.data.objects}
T, G = O["Turret"].matrix_world.translation.copy(), O["Gun"].matrix_world.translation.copy()
TOWER = Vector((-0.862, T.y - 1.877))
REAR = T.y - 2.95  # behind the deck's rear edge: flame dampers


def part(c):
	if c.y < REAR:
		return "damper"
	if (Vector((c.x, c.y)) - TOWER).length < 0.50 and c.z > T.z + 0.03:
		return "tower"
	return "deck"


hv = [O["Hull"].matrix_world @ v.co for v in O["Hull"].data.vertices]
hp = [list(p.vertices) for p in O["Hull"].data.polygons]
hp = [p for p in hp if not (all((Vector((hv[i].x + 1.065, hv[i].y - T.y + 1.485))).length < 0.03 for i in p) and max(hv[i].z for i in p) > 2.3)]  # antenna rod
H = BVHTree.FromPolygons(hv, hp)


def samples(name):
	"""Vertices plus points along the long faces, the polygons, all in rest pose."""
	o = O[name]
	v = [o.matrix_world @ q.co for q in o.data.vertices]
	pts = list(v)
	for e in o.data.edges:
		a, b = (v[i] for i in e.vertices)
		k = int((b - a).length / 0.03)
		pts += [a.lerp(b, (i + 1) / (k + 1)) for i in range(k)]
	return v, [list(p.vertices) for p in o.data.polygons], pts


geo = {n: samples(n) for n in ("Gun", "Turret")}
off, tilt = W["turret_offset_m"], W["turret_tilt_deg"]
shift = Matrix.Translation(Vector((off[0], -off[2], off[1])))  # Godot x, y up, z back -> Blender
droop = Matrix.Translation(G) @ Matrix.Rotation(-math.radians(W["gun_droop_deg"]), 4, "X") @ Matrix.Translation(-G)
rows = []
for yaw in range(-180, 180, STEP):
	R = Matrix.Rotation(math.radians(yaw + tilt[1]), 4, "Z") @ Matrix.Rotation(math.radians(tilt[0]), 4, "X") @ Matrix.Rotation(-math.radians(tilt[2]), 4, "Y")
	M = shift @ Matrix.Translation(T) @ R @ Matrix.Translation(-T)
	res = {}
	for n, (v, p, pts) in geo.items():
		m = M @ droop if n == "Gun" else M
		if not BVHTree.FromPolygons([m @ q for q in v], p).overlap(H):
			continue
		for q in pts:
			w = m @ q
			h = H.ray_cast(Vector((w.x, w.y, 3.4)), Vector((0, 0, -1)), 5.0)
			if h[0] is not None and h[0].z > w.z and (h[0].z > T.z - 0.02 or part(h[0]) == "damper"):
				k = (n, part(h[0]))
				res[k] = max(res.get(k, 0.0), h[0].z - w.z)
	rows.append((yaw, res))
	print("WRECK yaw %+4d  %s" % (yaw, "  ".join("%s in %s %.1f cm" % (a.lower(), b, d * 100) for (a, b), d in sorted(res.items())) or "clear"))


def spans(ys):
	out = []
	for y in ys:
		if out and y - out[-1][1] <= STEP:
			out[-1][1] = y
		else:
			out.append([y, y])
	return ", ".join("%+d" % a if a == b else "%+d..%+d" % (a, b) for a, b in out)


for k in sorted({k for _, r in rows for k in r}):
	ys = [(y, r[k]) for y, r in rows if k in r]
	worst = max(ys, key=lambda t: t[1])
	print("WRECK SUMMARY %s in %s: %d of %d yaws (%s), deepest %.1f cm at yaw %+d" % (k[0].lower(), k[1], len(ys), len(rows), spans([y for y, _ in ys]), worst[1] * 100, worst[0]))
