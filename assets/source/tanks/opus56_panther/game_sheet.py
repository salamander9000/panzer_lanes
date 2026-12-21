"""Game-camera sheet at native pixels (2560 x 1440, the follow camera of render_views.game_cam), default and far zoom.
    blender -b --factory-startup -P .../game_sheet.py -- <out.png dir> <label=glb> [<label=glb> ...]
Each row = one tank, each tile = one heading (turret straight ahead; 150 = gun toward the camera). Not rescaled."""
import json
import os
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]
TANKS = [a.split("=", 1) for a in argv[1:]]
sys.argv = ["x", "--", "--glb", TANKS[0][1], "--out", OUT, "--device", "CUDA", "--samples", "64"]
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import bpy  # noqa: E402
import render_views as rv  # noqa: E402

W, H, TW, TH = 2560, 1440, 176, 150
info = {}
for lab, glb in TANKS:
	rv.A = rv.args_()
	rv.A.glb = glb
	rv.setup_render()
	obs = rv.import_tank()
	rv.world_light("ingame")
	rv.ground()
	for zn, zoom in (("default", None), ("far", 1.0)):
		cam = rv.camera()
		rv.game_cam(cam, None, W / H, zoom)
		for yaw in (0, 35, 90, 150, 180, 270, 320):
			rv.pose(obs, yaw, 0, 0)
			bb, ln = rv.tank_px(cam, obs, W, H)
			info["%s_%s_%d" % (lab, zn, yaw)] = round(ln, 1)
			rv.render(os.path.join(OUT, "g_%s_%s_%03d.png" % (lab, zn, yaw)), W, H, rv.crop_border(bb, TW, TH, W, H))
json.dump(info, open(os.path.join(OUT, "game_px.json"), "w"), indent=1)
