"""Kit sheet renders of the nature props (imports the exported glbs + the baked atlas, so the renders show what ships).

    blender -b --factory-startup -P assets/source/world/nature/render_nature.py -- \
        --out /data/art/work/panzer_lanes/map_assets/nature/renders [--glb assets/models/world] [--engine cycles|workbench] \
        [--views close,game,footprint] [--only tree_oak,...] [--samples 32] [--device CUDA|CPU]

close = 3/4 view, approval light of the tank renders (render_views.py: key sun 40 deg, sky fill, AgX);
game = the follow camera (pitch 55, FOV 40, default zoom distance from data/view/camera.json, 2560x1440, in-game
light), cropped natively around the prop with the pz4g beside it for scale (tiles: a 3-segment run);
footprint = orthographic top + front view on white with the nominal footprint box / canopy circle / height line.
PNG per prop and view in --out; compose_nature.py builds the sheets.
"""
import argparse
import json
import math
import os
import sys
from types import SimpleNamespace

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets/source/tanks"))
import render_views as rv  # noqa: E402

SPEC = json.load(open(os.path.join(HERE, "specs/nature.json")))
PROPS = {k: v for k, v in SPEC["props"].items() if not k.startswith("_")}
TEX = os.path.join(REPO, "assets/textures/world/nature")
S = bpy.context.scene


def args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", required=True)
	p.add_argument("--glb", default=os.path.join(REPO, "assets/models/world"))
	p.add_argument("--engine", default="cycles")
	p.add_argument("--views", default="close,game,footprint")
	p.add_argument("--only", default="")
	p.add_argument("--samples", type=int, default=32)
	p.add_argument("--device", default="CUDA")
	p.add_argument("--tex", default=TEX)
	return p.parse_args(argv)


def clear():
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)


def atlas_material(name, canopy=False):
	m = bpy.data.materials.get("nat_" + name)
	if m:
		return m
	m = bpy.data.materials.new("nat_" + name)
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	paths = {k: os.path.join(A.tex, "world_nature_%s.png" % k) for k in ("albedo", "normal", "orm")}
	if not os.path.exists(paths["albedo"]):
		bsdf.inputs["Base Color"].default_value = (0.3, 0.3, 0.28, 1)
		return m
	def img(k, cs):
		n = nt.nodes.new("ShaderNodeTexImage")
		n.image = bpy.data.images.load(paths[k], check_existing=True)
		n.image.colorspace_settings.name = cs
		return n
	a = img("albedo", "sRGB")
	nt.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
	o = img("orm", "Non-Color")
	sep = nt.nodes.new("ShaderNodeSeparateColor")
	nt.links.new(o.outputs["Color"], sep.inputs[0])
	nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
	n = img("normal", "Non-Color")
	nm = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(n.outputs["Color"], nm.inputs["Color"])
	nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
	bsdf.inputs["Metallic"].default_value = 0.0
	return m


def load(pid, loc=(0, 0, 0), yaw=0.0):
	old = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=os.path.join(A.glb, pid + ".glb"))
	obs = list(set(bpy.data.objects) - old)
	for o in obs:
		if o.type == "MESH":
			for i, ms in enumerate(o.material_slots):
				if ms.material and ms.material.name.startswith("world_nature"):
					ms.material = atlas_material("canopy" if "canopy" in ms.material.name else "body")
	roots = [o for o in obs if o.parent is None]
	for r in roots:
		r.location = loc
		r.rotation_mode = "XYZ"
		r.rotation_euler = (0, 0, yaw)
	return obs


def load_tank(loc, yaw):
	old = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, "assets/models/tanks/pz4g.glb"))
	obs = list(set(bpy.data.objects) - old)
	for r in [o for o in obs if o.parent is None]:
		r.location = loc
		r.rotation_mode = "XYZ"
		r.rotation_euler = (0, 0, yaw)
	return obs


def ground(size=300):
	bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, 0))
	pl = bpy.context.active_object
	m = bpy.data.materials.new("grass")
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Roughness"].default_value = 0.95
	tc = nt.nodes.new("ShaderNodeTexCoord")
	src = os.path.join(TEX, "source/Grass004_albedo.jpg")
	im = nt.nodes.new("ShaderNodeTexImage")
	im.image = bpy.data.images.load(src, check_existing=True)
	mp = nt.nodes.new("ShaderNodeMapping")
	mp.inputs["Scale"].default_value = (0.5, 0.5, 0.5)
	nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
	nt.links.new(mp.outputs["Vector"], im.inputs["Vector"])
	hsv = nt.nodes.new("ShaderNodeHueSaturation")
	hsv.inputs["Saturation"].default_value = 0.35
	hsv.inputs["Value"].default_value = 0.85
	nt.links.new(im.outputs["Color"], hsv.inputs["Color"])
	mix = nt.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	mix.inputs["Factor"].default_value = 0.55
	mix.inputs[6].default_value = rv.srgb_to_lin([0.36 * 255 / 255, 0.42, 0.26]) + [1]
	nt.links.new(hsv.outputs["Color"], mix.inputs[7])
	nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
	pl.data.materials.append(m)
	return pl


def setup(engine):
	if engine == "workbench":
		S.render.engine = "BLENDER_WORKBENCH"
		S.display.shading.light = "STUDIO"
		S.display.shading.color_type = "SINGLE"
		S.display.shading.show_cavity = True
		S.display.shading.show_backface_culling = True  # as Godot: a flipped face shows as a hole
		S.display.shading.show_shadows = True
		S.render.image_settings.file_format = "PNG"
	else:
		rv.A = SimpleNamespace(samples=A.samples, device=A.device)
		rv.setup_render()


def frame_box(pid):
	sp = PROPS[pid]
	L, D = sp["footprint_m"]
	H = sp["height_m"]
	if sp["fit"] == "tile":
		L *= 3
	return L, D, H


def place_prop(pid, yaw=0.0, origin=(0, 0, 0)):
	sp = PROPS[pid]
	obs = []
	if sp["fit"] == "tile":
		L = sp["segment_m"]
		for k in (-1, 0, 1):
			c, s_ = math.cos(yaw), math.sin(yaw)
			obs += load(pid, (origin[0] + k * L * c, origin[1] + k * L * s_, origin[2]), yaw)
	else:
		obs += load(pid, origin, yaw)
	return obs


def view_close(pid):
	clear()
	ground()
	place_prop(pid)
	L, D, H = frame_box(pid)
	if pid == "bridge_deck_stone":
		place_prop("bridge_rail_stone", 0.0, (-4.0, 8.6, 0))
		place_prop("bridge_rail_stone", 0.0, (8.0, 8.6, 0))
	cam = rv.camera()
	R = 0.5 * math.sqrt(L * L + D * D + H * H)
	az, el = math.radians(-58), math.radians(24 if H > 4 else 30)
	tgt = Vector((0, 0, H * 0.45))
	eye = tgt + Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))) * R * 3.7
	cam.data.lens = 50
	rv.look_at(cam, eye, tgt)
	rv.world_light("approval", rv.key_azimuth(eye))
	rv.render(os.path.join(A.out, "%s_close.png" % pid), 900, 640)


def view_game(pid):
	"""Follow camera at the default zoom (2560x1440 frame, rendered as a native crop around the prop)."""
	clear()
	ground(600)
	sp = PROPS[pid]
	L, D, H = frame_box(pid)
	place_prop(pid, math.radians(0.0))
	# pz4g parked beside, hull along the prop, 2 m clear of the footprint
	load_tank((0.0, -(D / 2 + 3.6), 0), math.radians(90))
	cam = rv.camera()
	c = json.load(open(os.path.join(REPO, "data/view/camera.json")))["follow"]
	pitch = math.radians(c["pitch_deg"])
	dist = rv.game_distance_m()  # B328: fitted like the game, not a fixed 103 m
	focus = Vector((0, -D / 4, c["focus_height_m"]))
	eye = focus + Vector((0, -math.cos(pitch), math.sin(pitch))) * dist
	rv.look_at(cam, eye, focus)
	cam.data.sensor_fit = "VERTICAL"
	cam.data.angle_y = math.radians(c["fov_deg"])
	rv.world_light("ingame")
	w, h = 2560, 1440
	cw, ch = (560, 360) if pid != "bridge_deck_stone" else (760, 480)
	x0, y0 = (w - cw) // 2, (h - ch) // 2
	border = (x0 / w, (x0 + cw) / w, 1 - (y0 + ch) / h, 1 - y0 / h)
	rv.render(os.path.join(A.out, "%s_game.png" % pid), w, h, border)


def line_obj(name, pts, closed=True, z=0.0, colour=(1, 0.1, 0.05)):
	cu = bpy.data.curves.new(name, "CURVE")
	cu.dimensions = "3D"
	cu.bevel_depth = 0.02
	sp = cu.splines.new("POLY")
	sp.points.add(len(pts) - 1)
	for i, p in enumerate(pts):
		sp.points[i].co = (p[0], p[1], p[2] if len(p) > 2 else z, 1)
	sp.use_cyclic_u = closed
	ob = bpy.data.objects.new(name, cu)
	S.collection.objects.link(ob)
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	em = m.node_tree.nodes.new("ShaderNodeEmission")
	em.inputs["Color"].default_value = (*colour, 1)
	out = next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL")
	m.node_tree.links.new(em.outputs[0], out.inputs[0])
	cu.materials.append(m)
	return ob


def view_footprint(pid):
	"""Top and front orthographic views with the nominal box (red), canopy circle (orange), segment ends (blue)."""
	clear()
	sp = PROPS[pid]
	fx, fy = sp["footprint_m"]
	H = sp["height_m"]
	load(pid)
	hx, hy = fx / 2, fy / 2
	line_obj("fp", [(-hx, -hy, H + 0.05), (hx, -hy, H + 0.05), (hx, hy, H + 0.05), (-hx, hy, H + 0.05)])
	if "canopy_radius_m" in sp:
		r = sp["canopy_radius_m"]
		line_obj("circ", [(r * math.cos(t * math.pi / 32), r * math.sin(t * math.pi / 32), H + 0.06) for t in range(64)],
				 colour=(1, 0.55, 0))
	# front view frame: footprint x and height (in the XZ plane, in front of the prop)
	zb = -sp.get("below_ground_m", 0.0)
	line_obj("hf", [(-hx, -hy - 0.5, 0), (hx, -hy - 0.5, 0), (hx, -hy - 0.5, H), (-hx, -hy - 0.5, H)])
	if zb < 0:
		line_obj("gl", [(-hx - 1, -hy - 0.6, 0), (hx + 1, -hy - 0.6, 0)], closed=False, colour=(0.1, 0.4, 1))
	w = bpy.data.worlds.new("w") if not S.world else S.world
	S.world = w
	w.use_nodes = True
	bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
	bg.inputs["Color"].default_value = (1, 1, 1, 1)
	bg.inputs["Strength"].default_value = 1.0
	for o in [x for x in bpy.data.objects if x.type in ("LIGHT", "CAMERA")]:
		bpy.data.objects.remove(o)
	rv.add_sun(Vector((0.3, 0.5, -1)).normalized(), 3.0, 5)
	cam = rv.camera()
	cam.data.type = "ORTHO"
	m = max(fx, fy, H) * 1.25 + 0.6
	cam.data.ortho_scale = m
	rv.look_at(cam, Vector((0, 0, 50)), Vector((0, 0, 0)))
	rv.render(os.path.join(A.out, "%s_fp_top.png" % pid), 520, 520)
	cam.data.ortho_scale = max(fx, H - zb) * 1.2 + 0.6
	rv.look_at(cam, Vector((0, -60, (H + zb) / 2)), Vector((0, 0, (H + zb) / 2)))
	rv.render(os.path.join(A.out, "%s_fp_front.png" % pid), 520, 520)


def water(x0, x1, y0, y1):
	bpy.ops.mesh.primitive_plane_add(size=1.0, location=((x0 + x1) / 2, (y0 + y1) / 2, 0.004))
	pl = bpy.context.active_object
	pl.scale = (x1 - x0, y1 - y0, 1)
	m = bpy.data.materials.new("water")
	m.use_nodes = True
	bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Base Color"].default_value = rv.srgb_to_lin([0.16, 0.2, 0.2]) + [1]
	bsdf.inputs["Roughness"].default_value = 0.15
	pl.data.materials.append(m)


def run(pid, start, yaw, n):
	"""n segments of a tile prop from start, along yaw."""
	L = PROPS[pid]["segment_m"]
	c, s_ = math.cos(yaw), math.sin(yaw)
	for k in range(n):
		load(pid, (start[0] + (k + 0.5) * L * c, start[1] + (k + 0.5) * L * s_, 0), yaw)


def view_scene():
	"""A small piece of map at the default game camera, full 2560x1440 frame (what the player sees)."""
	clear()
	ground(600)
	water(15.0, 35.0, -60.0, 60.0)
	load("bridge_deck_stone", (25.0, 15.0, 0))
	run("bridge_rail_stone", (11.0, 15.0 - 8.6), 0.0, 7)
	run("bridge_rail_stone", (11.0, 15.0 + 8.6), 0.0, 7)
	run("hedge_bocage", (-50.0, -26.0), 0.0, 6)
	run("wall_stone_low", (-30.0, -14.0), math.pi / 2, 3)
	run("wall_stone_high", (-8.0, -36.0), 0.0, 3)
	run("fence_wood_low", (-44.0, 4.0), 0.0, 4)
	trees = [("tree_oak", -40, 22), ("tree_oak", -30, 30), ("tree_poplar", -50, 30), ("tree_pine", -38, 38), ("tree_oak", -22, 24),
			 ("tree_poplar", -46, 14), ("tree_pine", -28, 40), ("tree_oak", -55, 40), ("tree_poplar", 45, -5), ("tree_poplar", 45, 5)]
	for i, (pid, x, y) in enumerate(trees):
		load(pid, (x, y, 0), i * 1.37)
	load("rock_outcrop_l", (52.0, 30.0, 0), 0.4)
	load("rock_outcrop_m", (45.0, -28.0, 0), 2.0)
	load("rock_outcrop_s", (52.0, -20.0, 0), 1.0)
	load("telegraph_pole", (-12.0, -10.0, 0), 0.0)
	load("telegraph_pole", (-12.0, 25.0, 0), 0.0)
	load("crate_stack", (4.0, -20.0, 0), 0.3)
	load("hay_bales", (-16.0, 12.0, 0), 1.0)
	load("fuel_drums", (8.0, -17.0, 0), 0.0)
	load("cart_wreck", (-24.0, -20.0, 0), 2.4)
	load_tank((0.0, -4.0, 0), math.radians(80))
	load_tank((-8.0, 8.0, 0), math.radians(150))
	cam = rv.camera()
	c = json.load(open(os.path.join(REPO, "data/view/camera.json")))["follow"]
	pitch = math.radians(c["pitch_deg"])
	focus = Vector((0, 0, c["focus_height_m"]))
	rv.look_at(cam, focus + Vector((0, -math.cos(pitch), math.sin(pitch))) * rv.game_distance_m(), focus)  # B328
	cam.data.sensor_fit = "VERTICAL"
	cam.data.angle_y = math.radians(c["fov_deg"])
	rv.world_light("ingame")
	rv.render(os.path.join(A.out, "scene_game.png"), 2560, 1440)


def main():
	global A
	A = args()
	os.makedirs(A.out, exist_ok=True)
	setup(A.engine)
	ids = [s for s in A.only.split(",") if s] or list(PROPS)
	views = A.views.split(",")
	for pid in ids:
		if "close" in views:
			view_close(pid)
		if "game" in views:
			view_game(pid)
		if "footprint" in views:
			view_footprint(pid)
	if "scene" in views:
		view_scene()


A = None
if __name__ == "__main__":
	main()
