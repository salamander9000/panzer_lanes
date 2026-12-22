"""Tanks side by side at one scale in the approval light. blender -b ... -P lineup.py -- <out dir> <glb> [<glb> ...]"""
import os
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
OUT, GLBS = argv[0], argv[1:]
sys.argv = ["x", "--", "--glb", GLBS[0], "--out", OUT, "--device", "CUDA", "--samples", "40"]
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import render_views as rv  # noqa: E402

rv.A = rv.args_()
rv.setup_render()
for o in list(bpy.data.objects):
	bpy.data.objects.remove(o)
for i, g in enumerate(GLBS):
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=g)
	for o in set(bpy.data.objects) - before:
		if o.parent is None:
			o.location.x += 5.0 * (i - (len(GLBS) - 1) / 2)
rv.ground()
cam = rv.camera()
for nm, eye, tgt, lens, size in (("lineup_front34", (-11.5, 17.5, 8.0), (0.2, 0.8, 0.9), 50, (1800, 900)),
								 ("lineup_top", (0.0, -14.0, 20.0), (0, 0.4, 1.0), 62, (1800, 1000))):
	for o in [o for o in bpy.data.objects if o.type == "LIGHT"]:
		bpy.data.objects.remove(o)
	rv.world_light("approval", rv.key_azimuth(eye, eye[1] < 0))
	cam.data.lens = lens
	rv.look_at(cam, Vector(eye), Vector(tgt))
	rv.render(os.path.join(OUT, nm + ".png"), *size)
