"""Close-up renders of the glb in the approval light (render_views.py setup).
    blender -b --factory-startup -P .../closeups.py -- <glb> <outdir> [name,name,...] [samples]"""
import math
import os
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
sys.argv = ["x", "--", "--glb", argv[0], "--out", argv[1], "--device", "CUDA", "--samples", argv[3] if len(argv) > 3 else "40"]
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import render_views as rv  # noqa: E402

VIEWS = {  # eye, target, lens, turret yaw, gun elevation, size
	"front34": ((-7.6, 10.2, 4.6), (0, 0.95, 1.15), 50, 0, 0, (1600, 1000)),
	"front34r": ((7.6, 10.2, 4.6), (0, 0.95, 1.15), 50, 0, 0, (1600, 1000)),
	"rear34": ((6.8, -9.2, 4.9), (0, -0.35, 1.15), 50, 0, 0, (1600, 1000)),
	"rear34l": ((-6.8, -9.2, 4.9), (0, -0.35, 1.15), 50, 0, 0, (1600, 1000)),
	"side": ((-16.5, 0.9, 1.75), (0, 0.9, 1.3), 62, 0, 0, (1800, 760)),
	"side_right": ((16.5, 0.9, 1.75), (0, 0.9, 1.3), 62, 0, 0, (1800, 760)),
	"front": ((-0.6, 14.0, 2.4), (0, 0, 1.4), 85, 0, 0, (1200, 1000)),
	"rear": ((0.6, -14.0, 2.6), (0, 0, 1.4), 85, 0, 0, (1200, 1000)),
	"top": ((-0.01, 0.75, 21.0), (0, 0.75, 0), 70, 0, 0, (1500, 1000)),
	"z_mantlet": ((-3.4, 5.2, 3.4), (-0.1, 1.0, 2.2), 50, 0, 0, (1500, 1000)),
	"z_deck": ((-2.9, -5.6, 5.4), (0, -2.0, 1.9), 50, 0, 0, (1500, 1000)),
	"z_wheels": ((-6.0, 3.6, 1.2), (-1.4, 1.2, 0.75), 50, 0, 0, (1500, 900)),
	"z_rear": ((3.6, -7.2, 2.6), (0.1, -2.9, 1.35), 50, 0, 0, (1500, 1000)),
	"z_roof": ((-2.6, -0.2, 6.0), (0, 0.6, 2.4), 50, 0, 0, (1500, 1000)),
	"z_brake": ((-1.5, 6.9, 2.9), (0, 5.05, 2.3), 60, 0, 0, (1200, 800)),
	"ph_saumur": ((4.3, 7.9, 2.7), (0.1, 1.0, 1.35), 32, 0, 3, (1440, 960)),
	"ph_bov_fl": ((-3.3, 9.2, 2.1), (0.1, 1.0, 1.45), 34, 5, 0, (1440, 960)),
	"ph_bov_rl": ((-4.6, -7.5, 2.7), (0.1, -1.3, 1.35), 34, 0, 0, (1440, 960)),
	"ph_bov_side": ((-7.0, -5.0, 1.7), (-0.6, -0.5, 1.3), 34, 0, 0, (1440, 1080)),
	"pose_l90_e18": ((-9.0, 8.0, 4.6), (-1.0, 0.0, 1.5), 40, 90, 18, (1200, 800)),
	"pose_r90_d8": ((9.0, 8.0, 4.6), (1.0, 0.0, 1.5), 40, -90, -8, (1200, 800)),
	"pose_180_0": ((-6.0, -11.0, 4.6), (0, -1.6, 1.5), 45, 180, 0, (1200, 800)),
	"pose_150_d6": ((-8.0, -9.0, 5.2), (-0.6, -1.6, 1.5), 45, 150, -6, (1200, 800)),
	"z_right": ((5.6, 1.6, 2.9), (1.35, 0.3, 1.6), 50, 0, 0, (1500, 900)),
}
names = argv[2].split(",") if len(argv) > 2 and argv[2] != "all" else list(VIEWS)
rv.A = rv.args_()
os.makedirs(rv.A.out, exist_ok=True)
rv.setup_render()
obs = rv.import_tank()
rv.ground()
cam = rv.camera()
cam.data.clip_start = 0.05
for nm in names:
	eye, tgt, lens, ty, el, (w, h) = VIEWS[nm]
	for o in [o for o in bpy.data.objects if o.type == "LIGHT"]:
		bpy.data.objects.remove(o)
	az = 150.0 if nm == "top" else rv.key_azimuth(eye, eye[1] < 0)
	if nm in ("side", "side_right"):
		az = rv.key_azimuth(eye, False, 35.0)
	rv.world_light("approval", az)
	rv.pose(obs, 0, ty, el)
	cam.data.lens = lens
	rv.look_at(cam, Vector(eye), Vector(tgt))
	if nm == "top":
		cam.rotation_euler = (0, 0, math.radians(90))
	rv.render(os.path.join(rv.A.out, nm + ".png"), w, h)
