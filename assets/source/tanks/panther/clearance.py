"""Clearances of the turning parts on the built glb.  blender -b --factory-startup -P .../clearance.py -- <glb>
Gun over hull: smallest vertical gap (ray down from every gun vertex outside the turret's own footprint) per turret yaw,
and the lowest elevation that stays clear. Turret over hull: the same for the turret at elevation 0. Antenna ignored."""
import math
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

glb = sys.argv[sys.argv.index("--") + 1]
for o in list(bpy.data.objects):
	bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=glb)
bpy.context.view_layer.update()
O = {o.name: o for o in bpy.data.objects}
verts, polys = [], []
for nm in ("Hull", "TrackL", "TrackR"):
	o = O[nm]
	k = len(verts)
	verts += [o.matrix_world @ v.co for v in o.data.vertices]
	for p in o.data.polygons:
		if max(verts[k + i].z for i in p.vertices) < 2.30:  # antenna rod out
			polys.append([k + i for i in p.vertices])
bvh = BVHTree.FromPolygons(verts, polys)
T = O["Turret"].matrix_world.translation.copy()
G = O["Gun"].matrix_world.translation.copy()
gun = [O["Gun"].matrix_world @ v.co for v in O["Gun"].data.vertices]
# also points along the tube: its vertices sit only at the ends of the taper
gun += [Vector((0, G.y + 0.605 + 0.1 * i, G.z - (0.094 - 0.0285 * i / 33))) for i in range(33)]
tur = [O["Turret"].matrix_world @ v.co for v in O["Turret"].data.vertices]


def gap(p):
	h = bvh.ray_cast(Vector((p.x, p.y, 3.2)), Vector((0, 0, -1)), 5.0)
	return p.z - h[0].z if h[0] is not None else 9.0


worst = {}
STEP = 5
for yaw in range(-180, 180, STEP):
	R = Matrix.Translation(T) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Translation(-T)
	tg = min(gap(R @ p) for p in tur)
	res = {}
	for el in (18, 10, 5, 2, 0, -2, -4, -6, -8):
		E = Matrix.Translation(G) @ Matrix.Rotation(math.radians(el), 4, "X") @ Matrix.Translation(-G)
		res[el] = min(gap(R @ E @ p) for p in gun)
	low = min([e for e in res if all(res[k] > 0 for k in res if k >= e)], default=None)
	worst[yaw] = (tg, res[0], low)
	if yaw % 30 == 0 or tg < 0 or res[0] < 0 or low is None or low > -8:
		print("CLEAR yaw %+4d  turret gap %.3f m  gun gap at 0 deg %.3f, at -8 deg %.3f, clear down to %s deg" % (yaw, tg, res[0], res[-8], low))
print("WORST over all %d yaws: turret gap %.3f m, gun gap at 0 deg %.3f m" % (len(worst), min(w[0] for w in worst.values()), min(w[1] for w in worst.values())))
# mantlet against the turret: gun vertices inside the rain sheet / shell front at the elevation extremes
tb = BVHTree.FromPolygons(tur, [list(p.vertices) for p in O["Turret"].data.polygons])
for el in (18, 0, -8):
	E = Matrix.Translation(G) @ Matrix.Rotation(math.radians(el), 4, "X") @ Matrix.Translation(-G)
	top = max((E @ p for p in gun if p.y < G.y + 0.525), key=lambda p: p.z)
	h = tb.ray_cast(Vector((0.3, top.y, 3.2)), Vector((0, 0, -1)), 1.0)
	print("MANTLET el %+d: highest point y %.3f z %.3f, turret surface above it z %s" % (el, top.y, top.z, "%.3f" % h[0].z if h[0] else "none"))
