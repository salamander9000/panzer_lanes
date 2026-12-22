"""Close-up renders of the glb in the approval light (render_views.py setup).
    blender -b --factory-startup -P .../closeups.py -- <glb> <outdir> [name,name,...] [samples]"""
import math
import os
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
sys.argv = ["x", "--", "--glb", argv[0], "--out", argv[1], "--device", "CUDA", "--samples", argv[3] if len(argv) > 3 else "40"]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import render_views as rv  # noqa: E402
from shots import VIEWS, shift_of  # noqa: E402

names = argv[2].split(",") if len(argv) > 2 and argv[2] != "all" else list(VIEWS)
rv.A = rv.args_()
os.makedirs(rv.A.out, exist_ok=True)
rv.setup_render()
obs = rv.import_tank()
bpy.context.view_layer.update()
obs["Hull"].location.y -= shift_of(obs["Turret"].matrix_world.translation.y)  # the views are set in the drawing's frame
rv.ground()
cam = rv.camera()
cam.data.clip_start = 0.05
for nm in names:
	eye, tgt, lens, ty, el, (w, h) = VIEWS[nm]
	for o in [o for o in bpy.data.objects if o.type == "LIGHT"]:
		bpy.data.objects.remove(o)
	az = 150.0 if nm == "top" else rv.key_azimuth(eye, eye[1] < 0)
	if nm in ("side", "side_right", "z_numerals") or nm.startswith("m_"):
		az = rv.key_azimuth(eye, False, 35.0)
	rv.world_light("approval", az)
	rv.pose(obs, 0, ty, el)
	cam.data.lens = lens
	rv.look_at(cam, Vector(eye), Vector(tgt))
	if nm == "top":
		cam.rotation_euler = (0, 0, math.radians(90))
	rv.render(os.path.join(rv.A.out, nm + ".png"), w, h)
