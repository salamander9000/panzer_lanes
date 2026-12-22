"""Renders of the BAKED model with its full textures (bake_look.py material, render_views.py light), same cameras as closeups.py.
    blender -b --factory-startup -P .../baked_shots.py -- <outdir> <view,view,...|game> [--kit] [--camo] [--samples 40]
`game`: native-pixel tiles of the follow camera, 7 headings at default and far zoom -> <outdir>/<tag>_<zoom>_<heading>.png."""
import argparse
import json
import math
import os
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
ap = argparse.ArgumentParser()
ap.add_argument("out")
ap.add_argument("views")
ap.add_argument("--kit", action="store_true")
ap.add_argument("--camo", action="store_true")
ap.add_argument("--samples", default="40")
ap.add_argument("--plate", default=None, help="x,y,z,width,length (Godot Turret frame): show a proposed team plate")
a = ap.parse_args(argv)
HERE = os.path.dirname(os.path.abspath(__file__))
ID = json.load(open(os.path.join(HERE, "spec.json"), encoding="utf-8"))["id"]
sys.path[:0] = [HERE, os.path.dirname(HERE)]
kit = "+Kit=Kit_schuerzen_hull" if a.kit else ""
look = ["x", "--", "--tank", ID, "--out", a.out, "--albedo", "albedo_camo" if a.camo else "albedo"] + (["--variant", kit] if kit else [])
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import bake_look as bl  # noqa: E402
import render_views as rv  # noqa: E402
from shots import VIEWS, shift_of  # noqa: E402

sys.argv = look
la = bl.args_()
sys.argv = ["x", "--", "--glb", "assets/models/tanks/%s.glb" % ID, "--out", a.out, "--device", "CUDA", "--samples", a.samples]
rv.A = rv.args_()
os.makedirs(a.out, exist_ok=True)
rv.setup_render()
obs = bl.import_baked(la)
for o in [o for o in bpy.data.objects if o.hide_render]:
	bpy.data.objects.remove(o)
bpy.context.view_layer.update()
rv.ground()
if a.plate:
	px, py, pz_, w_, l_ = map(float, a.plate.split(","))
	bpy.ops.mesh.primitive_cube_add(size=1.0)
	q = bpy.context.active_object
	q.name = "team_plate"
	q.scale = (w_, l_, 0.02)
	q.parent, q.location = obs["Turret"], (px, -pz_, py)
	mt = bpy.data.materials.new("team")
	mt.use_nodes = True
	next(n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.02, 0.10, 0.55, 1)
	q.data.materials.append(mt)
if a.views == "game":
	rv.world_light("ingame")
	tank = {k: o for k, o in obs.items() if o.name in bpy.data.objects and k != "ground"}
	for zn, zoom in (("default", None), ("far", 1.0)):
		cam = rv.camera()
		rv.game_cam(cam, None, 2560 / 1440, zoom)
		for yaw in (0, 35, 90, 150, 180, 270, 320):
			rv.pose(tank, yaw, 0, 0)
			bb, ln = rv.tank_px(cam, tank, 2560, 1440)
			rv.render(os.path.join(a.out, "%s_%s_%03d.png" % ("kit" if a.kit else "base", zn, yaw)), 2560, 1440, rv.crop_border(bb, 176, 150, 2560, 1440))
	sys.exit()
obs["Hull"].location.y -= shift_of(obs["Turret"].matrix_world.translation.y)  # the views are set in the drawing's frame
cam = rv.camera()
cam.data.clip_start = 0.05
for nm in a.views.split(","):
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
	rv.render(os.path.join(a.out, nm + ".png"), w, h)
