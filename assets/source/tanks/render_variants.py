"""Renders of the model variants (ADR 0025): imports <id>.glb and <id>_variants.glb, assembles loadouts the way the
game view will (Gun mesh + transform and Muzzle from Gun_<gun>, Kit_* nodes added under their `attach` node) and
renders each with render_views.py's cameras and lights.

    blender -b --factory-startup -P assets/source/tanks/render_variants.py -- --id pz4g \
        --out /data/art/work/panzer_lanes/model_variants/pz4g/renders \
        --combos "L/24=kwk37_l24;L/43=kwk40_l43;L/48 base=kwk40_l48;+ front kit=kwk40_l48+track_links+front_plates" \
        (M4: "M4A2=m3_75+hull:m4a2+track_links"; hull:<variant> swaps Hull.mesh, the gun's extras turret swaps Turret)
        [--views game,front34,ortho,poses] [--device CPU|CUDA] [--samples 32]

Outputs <out>/<n>_<view>.png per combination (n = index) and prints the game-view hull length in px.
game = follow camera from data/view/camera.json at 2560x1440 (native-pixel crop 200x150), recommended in-game light;
front34 = approval light 3/4 front; ortho = side / top / front orthographic (studio light, for overlays: 100 px/m);
poses = turret 90 deg + gun max elevation, turret 180 deg + gun depression; silhouette = right side, orthographic,
transparent, --px_per_m, centre (y 0.3, z 1.4) for blueprint overlays (+ _top centre y 0.3, _front centre z 1.4).
"""
import argparse
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_views as rv  # noqa: E402


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--id", required=True)
	p.add_argument("--out", required=True)
	p.add_argument("--combos", required=True, help='"label=gun+kitpart+kitpart;..."')
	p.add_argument("--views", default="game,front34")
	p.add_argument("--device", default="CPU")
	p.add_argument("--samples", type=int, default=32)
	p.add_argument("--px_per_m", type=float, default=100.0)
	p.add_argument("--yaw", type=float, default=150.0, help="game view hull heading, deg (+ = turn left; 150 = front 3/4 toward the camera)")
	p.add_argument("--turret", type=float, default=-10.0)
	p.add_argument("--cams", default="", help='view "cams": "name=ex,ey,ez,tx,ty,tz,lens[,turret,elev];..." (approval light, 900x600; photo matching)')
	return p.parse_args(argv)


def load(path):
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=rv.rp(path))
	new = [o for o in bpy.data.objects if o not in before]
	for o in new:
		o.rotation_mode = "XYZ"
	return {o.name: o for o in new}


def main():
	A = args_()
	rv.A = argparse.Namespace(samples=A.samples, device=A.device, glb="assets/models/tanks/%s.glb" % A.id)
	os.makedirs(A.out, exist_ok=True)
	rv.setup_render()
	S = bpy.context.scene
	obs = rv.import_tank()  # base, with the vertex-colour multiply on the shared material
	var = load("assets/models/tanks/%s_variants.glb" % A.id)
	for o in var.values():  # the importer may give the variant meshes their own material copies: use the base one
		if o.type == "MESH":
			o.data.materials[0] = obs["Hull"].data.materials[0]
	parked = Matrix.Translation((0, 0, -100))
	pose_in_turret = {nm: o.matrix_basis.copy() for nm, o in var.items() if nm.startswith("Gun_")}
	turret_pose = {nm: o.matrix_basis.copy() for nm, o in var.items() if nm.startswith("Turret_")}
	kits = []  # (object, model part, attach, for)
	for nm, o in var.items():
		if nm.startswith("Kit_"):
			att = obs[o["attach"]]
			mb = o.matrix_basis.copy()
			o.parent = att
			o.matrix_parent_inverse = Matrix()
			o.matrix_basis = mb
			kits.append((o, o.get("variant", nm[4:]), o["attach"], o.get("for", "base")))
		elif nm.startswith(("Gun_", "Hull_", "Turret_")):
			o.matrix_world = parked
	base_hull = next((o["variant"] for nm, o in var.items() if nm.startswith("Hull_") and o.get("base")), "base")
	combos = []
	for c in A.combos.split(";"):
		label, spec = c.split("=")
		parts = spec.split("+")
		hv = next((p[5:] for p in parts if p.startswith("hull:")), base_hull)
		combos.append((label, parts[0], [p for p in parts[1:] if not p.startswith("hull:")], hv))

	def assemble(gun, kit_parts, hvar):
		g = var["Gun_" + gun]
		tvar = g.get("turret", "base")
		obs["Gun"].data = g.data
		obs["Gun"].matrix_basis = pose_in_turret["Gun_" + gun].copy()
		mz = var["Muzzle_" + gun]
		obs["Muzzle"].matrix_basis = mz.matrix_basis.copy()
		if "Hull_" + hvar in var:  # hull / turret variants (ADR 0025): swap the meshes, keep the nodes
			obs["Hull"].data = var["Hull_" + hvar].data
		if "Turret_" + tvar in var:
			obs["Turret"].data = var["Turret_" + tvar].data
			obs["Turret"].matrix_basis = turret_pose["Turret_" + tvar].copy()
		vis = {k: v for k, v in obs.items()}
		for o, part, att, fo in kits:
			on = part in kit_parts and fo == (hvar if att == "Hull" else tvar)
			o.hide_render = not on
			if on:
				vis[o.name] = o
		bpy.context.view_layer.update()
		return vis

	views = A.views.split(",")
	for i, (label, gun, kp, hv) in enumerate(combos):
		vis = assemble(gun, kp, hv)
		out = lambda v: os.path.join(A.out, "%d_%s.png" % (i, v))
		mzl = obs["Muzzle"].matrix_world.translation
		print("COMBO %d %s gun %s kits %s hull %s muzzle (blender) %.3f %.3f %.3f" % (i, label, gun, kp, hv, mzl.x, mzl.y, mzl.z))
		if "game" in views:
			rv.world_light("ingame")
			gnd = rv.ground()
			cam = rv.camera()
			rv.game_cam(cam)
			rv.pose(obs, A.yaw, A.turret, 0)
			W, H = 2560, 1440
			bb, ln = rv.tank_px(cam, vis, W, H)
			print("GAMEVIEW %d hull length %.1f px at %dx%d" % (i, ln, W, H))
			rv.render(out("game"), W, H, rv.crop_border(bb, 200, 150, W, H))
			cleanup(gnd)
		if "front34" in views:
			gnd = rv.ground()
			cam = rv.camera()
			cam.data.lens = 50
			eye = (-11.0, 13.0)
			rv.world_light("approval", rv.key_azimuth(eye, False))
			rv.pose(obs, 0, -12, 4)
			rv.look_at(cam, Vector((-9.0, 10.6, 5.2)), Vector((0, 0.7, 1.2)))
			rv.render(out("front34"), 900, 600)
			cleanup(gnd)
		if "rear34" in views:
			gnd = rv.ground()
			cam = rv.camera()
			cam.data.lens = 50
			rv.world_light("approval", rv.key_azimuth((10.0, -13.0), True))
			rv.pose(obs, 0, 20, 0)
			rv.look_at(cam, Vector((10.0, -13.0, 6.8)), Vector((0, -0.4, 1.1)))
			rv.render(out("rear34"), 900, 600)
			cleanup(gnd)
		if "ortho" in views:
			rv.world_light("studio")
			cam = rv.camera()
			cam.data.type = "ORTHO"
			rv.pose(obs, 0, 0, 0)
			ppm = A.px_per_m
			for v, eye, tgt, w, h in (("side", (30, 0.3, 1.4), (0, 0.3, 1.4), 9.0, 3.2), ("top", (0, 0.3, 30), (0, 0.3, 0), 9.0, 4.0),
									  ("front", (0, 30, 1.4), (0, 0, 1.4), 4.0, 3.2)):
				cam.data.ortho_scale = max(w, h)
				rv.look_at(cam, Vector(eye), Vector(tgt))
				if v == "top":
					cam.rotation_euler = (0, 0, math.radians(90))
				S.render.resolution_x, S.render.resolution_y = int(w * ppm), int(h * ppm)
				rv.render(out("ortho_" + v), int(w * ppm), int(h * ppm))
			cleanup(None)
		if "silhouette" in views:  # transparent orthographic side (right) / top / front at px_per_m, for blueprint overlays
			rv.world_light("studio")
			cam = rv.camera()
			cam.data.type = "ORTHO"
			rv.pose(obs, 0, 0, 0)
			ppm = A.px_per_m
			S.render.film_transparent = True
			S.render.image_settings.color_mode = "RGBA"
			for v, eye, tgt, w, h in (("", (30, 0.3, 1.4), (0, 0.3, 1.4), 9.0, 3.2), ("_top", (0, 0.3, 30), (0, 0.3, 0), 9.0, 4.0),
									  ("_front", (0, 30, 1.4), (0, 0, 1.4), 4.0, 3.2)):
				cam.data.ortho_scale = max(w, h)
				rv.look_at(cam, Vector(eye), Vector(tgt))
				if v == "_top":
					cam.rotation_euler = (0, 0, math.radians(90))
				rv.render(out("silhouette" + v), int(round(w * ppm)), int(round(h * ppm)))
			S.render.film_transparent = False
			S.render.image_settings.color_mode = "RGB"
			cleanup(None)
		if "cams" in views:  # free cameras (matching reference photos), approval light keyed from the camera side
			for cdef in [c for c in A.cams.split(";") if c]:
				nm, vals = cdef.split("=")
				v = [float(x) for x in vals.split(",")]
				gnd = rv.ground()
				cam = rv.camera()
				cam.data.lens = v[6]
				rv.world_light("approval", rv.key_azimuth((v[0], v[1]), v[1] < 0))
				rv.pose(obs, 0, v[7] if len(v) > 7 else 0.0, v[8] if len(v) > 8 else 0.0)
				rv.look_at(cam, Vector(v[0:3]), Vector(v[3:6]))
				rv.render(out("cam_" + nm), 900, 600)
				cleanup(gnd)
		if "poses" in views:
			rv.world_light("approval", 160.0)
			gnd = rv.ground()
			cam = rv.camera()
			cam.data.lens = 50
			for j, (tr, el, eye) in enumerate(((90, 20, (-13, 6, 5)), (180, -8, (12, 8, 5)), (-90, -8, (-12, -8, 6)), (0, 20, (13, 3, 3)))):
				rv.pose(obs, 0, tr, el)
				rv.look_at(cam, Vector(eye), Vector((0, 0, 1.2)))
				rv.render(out("pose%d" % j), 600, 400)
			cleanup(gnd)
		rv.pose(obs, 0, 0, 0)


def cleanup(gnd):
	if gnd:
		bpy.data.objects.remove(gnd)
	for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA")]:
		bpy.data.objects.remove(o)


if __name__ == "__main__":
	main()
