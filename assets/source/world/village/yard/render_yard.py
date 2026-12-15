"""Review renders of the village yard kit (imports the exported glbs + the baked atlas, so the renders show what ships).

    blender -b --factory-startup -P assets/source/world/village/yard/render_yard.py -- \
        --out /data/art/work/panzer_lanes/village_r2/yard/renders [--glb assets/models/world/village] \
        [--views close,game,footprint,broken,vignette,lineup] [--only vk_well,...] [--samples 32] [--device CUDA|CPU] \
        [--engine cycles|workbench]

close     3/4 view, approval light of the tank renders (render_views.py), tiles as a 3-segment run
game      follow camera (pitch 55, FOV 40, default zoom distance from data/view/camera.json, 2560x1440 frame, in-game
          light), rendered as a native crop around the prop, a 6 x 3 x 2.2 m tank-sized box beside it for scale
footprint orthographic top + front on white with the nominal footprint box (red) and height
broken    intact vs broken high-wall spans side by side at the game camera, span boxes outlined in red on the ground
vignette  a small yard (wall run with gateway + gate, fences, low wall, well, trough, woodpile, cart, laundry) at the
          game camera (native crop) and a low 3/4 view
lineup    every prop of the part in two rows at the game camera next to the tank-sized box
compose_yard.py builds the sheets.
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
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets/source/tanks"))
import render_views as rv  # noqa: E402

SPEC = json.load(open(os.path.join(HERE, "specs/yard.json")))
PROPS = {k: v for k, v in SPEC["props"].items() if not k.startswith("_")}
MATNAME = SPEC["atlas"]["material"]
TEX = os.path.join(REPO, "assets/textures/world/village/yard")
S = bpy.context.scene
A = None


def args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", required=True)
	p.add_argument("--glb", default=os.path.join(REPO, "assets/models/world/village"))
	p.add_argument("--engine", default="cycles")
	p.add_argument("--views", default="close,game,footprint,broken,vignette,lineup")
	p.add_argument("--only", default="")
	p.add_argument("--samples", type=int, default=32)
	p.add_argument("--device", default="CUDA")
	p.add_argument("--tex", default=TEX)
	return p.parse_args(argv)


def clear():
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)


def atlas_material():
	m = bpy.data.materials.get("yard_atlas")
	if m:
		return m
	m = bpy.data.materials.new("yard_atlas")
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	paths = {k: os.path.join(A.tex, "%s_%s.png" % (MATNAME, k)) for k in ("albedo", "normal", "orm")}
	if not os.path.exists(paths["albedo"]):
		bsdf.inputs["Base Color"].default_value = (0.3, 0.3, 0.28, 1)
		return m

	def img(k, cs):
		n = nt.nodes.new("ShaderNodeTexImage")
		n.image = bpy.data.images.load(paths[k], check_existing=True)
		n.image.colorspace_settings.name = cs
		return n
	a = img("albedo", "sRGB")
	o = img("orm", "Non-Color")
	sep = nt.nodes.new("ShaderNodeSeparateColor")
	nt.links.new(o.outputs["Color"], sep.inputs[0])
	# Godot ORMMaterial3D: AO (R) only affects the ambient light; approximate by a mild multiply into the albedo
	mix = nt.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	mix.blend_type = "MULTIPLY"
	mix.inputs[0].default_value = 0.35
	nt.links.new(a.outputs["Color"], mix.inputs[6])
	nt.links.new(sep.outputs[0], mix.inputs[7])
	nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
	nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
	n = img("normal", "Non-Color")
	nm = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(n.outputs["Color"], nm.inputs["Color"])
	nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
	bsdf.inputs["Metallic"].default_value = 0.0
	m.use_backface_culling = True
	return m


def load(pid, loc=(0, 0, 0), yaw=0.0, scale=(1, 1, 1)):
	old = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=os.path.join(A.glb, pid + ".glb"))
	obs = list(set(bpy.data.objects) - old)
	for o in obs:
		if o.type == "MESH":
			for ms in o.material_slots:
				if ms.material and ms.material.name.startswith(MATNAME):
					ms.material = atlas_material()
	for r in [o for o in obs if o.parent is None]:
		r.location = loc
		r.rotation_mode = "XYZ"
		r.rotation_euler = (0, 0, yaw)
		r.scale = scale
	return obs


def run(pid, start, yaw, n, thick=1.0):
	"""n segments of a tile prop from start (segment edge), along yaw (deg 0 = +X)."""
	L = PROPS[pid]["segment_m"]
	c, s_ = math.cos(yaw), math.sin(yaw)
	for k in range(n):
		load(pid, (start[0] + (k + 0.5) * L * c, start[1] + (k + 0.5) * L * s_, 0), yaw, (1, thick, 1))


def tank_box(loc, yaw=0.0):
	bpy.ops.mesh.primitive_cube_add(size=1.0, location=(loc[0], loc[1], 1.1))
	b = bpy.context.active_object
	b.scale = (6.0, 3.0, 2.2)
	b.rotation_euler = (0, 0, yaw)
	m = bpy.data.materials.new("tankbox")
	m.use_nodes = True
	bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Base Color"].default_value = rv.srgb_to_lin([0.42, 0.44, 0.34]) + [1]
	bsdf.inputs["Roughness"].default_value = 0.8
	b.data.materials.append(m)
	return b


def ground(size=300):
	bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, 0))
	pl = bpy.context.active_object
	m = bpy.data.materials.new("grass")
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Roughness"].default_value = 0.95
	tc = nt.nodes.new("ShaderNodeTexCoord")
	im = nt.nodes.new("ShaderNodeTexImage")
	im.image = bpy.data.images.load(os.path.join(REPO, "assets/textures/world/nature/source/Grass004_albedo.jpg"), check_existing=True)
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
	mix.inputs[6].default_value = rv.srgb_to_lin([0.36, 0.42, 0.26]) + [1]
	nt.links.new(hsv.outputs["Color"], mix.inputs[7])
	nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
	pl.data.materials.append(m)
	return pl


def setup(engine):
	if engine == "workbench":
		S.render.engine = "BLENDER_WORKBENCH"
		S.display.shading.light = "STUDIO"
		S.display.shading.color_type = "MATERIAL"
		S.display.shading.show_cavity = True
		S.display.shading.show_backface_culling = True
		S.display.shading.show_shadows = True
		S.render.image_settings.file_format = "PNG"
	else:
		rv.A = SimpleNamespace(samples=A.samples, device=A.device)
		rv.setup_render()


def frame_box(pid):
	sp = PROPS[pid]
	L, D = sp["footprint_m"]
	H = sp["height_m"] if "rubble_max_m" not in sp else 1.0
	if sp["fit"] == "tile":
		L = sp["segment_m"] * 3
	return L, D, H


def place_prop(pid, origin=(0, 0, 0)):
	sp = PROPS[pid]
	if sp["fit"] == "tile":
		L = sp["segment_m"]
		for k in (-1, 0, 1):
			load(pid, (origin[0] + k * L, origin[1], origin[2]))
	else:
		load(pid, origin)


def game_camera(focus_xy=(0, 0)):
	cam = rv.camera()
	c = json.load(open(os.path.join(REPO, "data/view/camera.json")))["follow"]
	pitch = math.radians(c["pitch_deg"])
	focus = Vector((focus_xy[0], focus_xy[1], c["focus_height_m"]))
	rv.look_at(cam, focus + Vector((0, -math.cos(pitch), math.sin(pitch))) * rv.game_distance_m(), focus)  # B328
	cam.data.sensor_fit = "VERTICAL"
	cam.data.angle_y = math.radians(c["fov_deg"])
	return cam


def render_crop(path, cw, ch):
	w, h = 2560, 1440
	x0, y0 = (w - cw) // 2, (h - ch) // 2
	rv.render(path, w, h, (x0 / w, (x0 + cw) / w, 1 - (y0 + ch) / h, 1 - y0 / h))


def view_close(pid):
	clear()
	ground()
	place_prop(pid)
	L, D, H = frame_box(pid)
	cam = rv.camera()
	R = 0.5 * math.sqrt(L * L + D * D + H * H)
	az, el = math.radians(-62), math.radians(26 if H > 2 else 32)
	tgt = Vector((0, 0, H * 0.4))
	eye = tgt + Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))) * max(R, 1.6) * 3.4
	cam.data.lens = 50
	rv.look_at(cam, eye, tgt)
	rv.world_light("approval", rv.key_azimuth(eye))
	rv.render(os.path.join(A.out, "%s_close.png" % pid), 900, 640)


def view_game(pid):
	clear()
	ground(600)
	L, D, H = frame_box(pid)
	place_prop(pid)
	tank_box((0.0, -(D / 2 + 3.2)))
	game_camera((0, -D / 2 - 1.0))
	rv.world_light("ingame")
	render_crop(os.path.join(A.out, "%s_game.png" % pid), 560, 360)


def line_obj(name, pts, closed=True, z=0.0, colour=(1, 0.1, 0.05), w=0.02):
	cu = bpy.data.curves.new(name, "CURVE")
	cu.dimensions = "3D"
	cu.bevel_depth = w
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
	clear()
	sp = PROPS[pid]
	fx, fy = sp["footprint_m"]
	H = sp["height_m"]
	load(pid)
	hx, hy = fx / 2, fy / 2
	line_obj("fp", [(-hx, -hy, H + 0.05), (hx, -hy, H + 0.05), (hx, hy, H + 0.05), (-hx, hy, H + 0.05)])
	line_obj("hf", [(-hx, -hy - 0.5, 0), (hx, -hy - 0.5, 0), (hx, -hy - 0.5, H), (-hx, -hy - 0.5, H)])
	if "rubble_max_m" in sp:
		r = sp["rubble_max_m"]
		line_obj("rb", [(-hx, -hy - 0.5, r), (hx, -hy - 0.5, r)], closed=False, colour=(0.1, 0.4, 1))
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
	cam.data.ortho_scale = max(fx, fy) * 1.2 + 0.4
	rv.look_at(cam, Vector((0, 0, 50)), Vector((0, 0, 0)))
	rv.render(os.path.join(A.out, "%s_fp_top.png" % pid), 520, 520)
	cam.data.ortho_scale = max(fx, H) * 1.2 + 0.4
	rv.look_at(cam, Vector((0, -60, H / 2)), Vector((0, 0, H / 2)))
	rv.render(os.path.join(A.out, "%s_fp_front.png" % pid), 520, 520)


def outline_span(x0, x1, yc, d, colour=(1, 0.12, 0.05)):
	line_obj("span%.1f_%.1f" % (x0, yc), [(x0, yc - d / 2, 0.03), (x1, yc - d / 2, 0.03), (x1, yc + d / 2, 0.03), (x0, yc + d / 2, 0.03)],
			 colour=colour, w=0.05)


def view_broken():
	"""Intact (left) vs broken (right) spans of both high walls at the game camera, span boxes outlined."""
	clear()
	ground(600)
	rows = (("vk_wall_stone_high", 5.0, 4), ("vk_wall_brick_high", -5.0, 3))
	for pid, y, n in rows:
		L = PROPS[pid]["segment_m"]
		span = n * L
		run(pid, (-2.0 - span, y), 0.0, n, thick=1.2)
		run(pid + "_broken", (2.0, y), 0.0, n, thick=1.2)
		outline_span(-2.0 - span, -2.0, y, 1.2)
		outline_span(2.0, 2.0 + span, y, 1.2)
	tank_box((17.0, 0.0))
	game_camera((3.0, -1.0))
	rv.world_light("ingame")
	render_crop(os.path.join(A.out, "broken_game.png"), 760, 300)
	cam = rv.camera("cam3")
	tgt = Vector((1.0, 0.0, 0.6))
	az, el = math.radians(-72), math.radians(30)
	eye = tgt + Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))) * 34.0
	cam.data.lens = 50
	rv.look_at(cam, eye, tgt)
	for o in [x for x in bpy.data.objects if x.type == "LIGHT"]:
		bpy.data.objects.remove(o)
	rv.world_light("approval", rv.key_azimuth(eye))
	rv.render(os.path.join(A.out, "broken_close.png"), 1600, 800)


def vignette_scene():
	ground(600)
	# north wall run with a gateway: stone high wall west, brick high wall east (y = 6, thickness 1.0)
	run("vk_wall_stone_high", (-14.6, 6.0), 0.0, 6)
	load("vk_gateposts_stone", (0.0, 6.0, 0))
	run("vk_wall_brick_high", (2.6, 6.0), 0.0, 4)
	load("vk_gate_wood", (4.35, 5.05, 0))
	# west paling fence and east rail fence (north-south), low dry-stone wall south-west with a gap
	run("vk_fence_paling", (-15.2, -8.0), math.pi / 2, 7, thick=1.0)
	run("vk_fence_rail", (15.2, -9.0), math.pi / 2, 6, thick=1.0)
	run("vk_wall_stone_low", (-14.6, -9.4), 0.0, 5)
	load("vk_well", (-6.0, 0.5, 0), 0.2)
	load("vk_trough", (-3.2, 4.65, 0))
	load("vk_woodpile", (-10.0, 4.5, 0))
	load("vk_cart_farm", (7.5, 0.2, 0), -0.35)
	load("vk_laundry_line", (-8.0, -5.0, 0), 0.05)
	tank_box((4.0, -7.0), 0.1)


def view_vignette():
	clear()
	vignette_scene()
	game_camera((0.0, -1.0))
	rv.world_light("ingame")
	render_crop(os.path.join(A.out, "vignette_game.png"), 720, 430)
	cam = rv.camera("cam2")
	tgt = Vector((-1.0, 1.0, 0.8))
	az, el = math.radians(-70), math.radians(24)
	eye = tgt + Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))) * 38.0
	cam.data.lens = 50
	rv.look_at(cam, eye, tgt)
	for o in [x for x in bpy.data.objects if x.type == "LIGHT"]:
		bpy.data.objects.remove(o)
	rv.world_light("approval", rv.key_azimuth(eye))
	rv.render(os.path.join(A.out, "vignette_close.png"), 1600, 900)


def view_lineup():
	clear()
	ground(600)
	walls = ["vk_wall_stone_high", "vk_wall_stone_high_broken", "vk_wall_brick_high", "vk_wall_brick_high_broken",
			 "vk_wall_stone_low", "vk_fence_rail", "vk_fence_paling"]
	x = -34.0
	for pid in walls:
		L = PROPS[pid]["segment_m"]
		n = 3 if L >= 2.5 else 4
		run(pid, (x, 5.0), 0.0, n)
		x += n * L + 2.0
	decor = ["vk_gateposts_stone", "vk_gate_wood", "vk_well", "vk_trough", "vk_woodpile", "vk_cart_farm", "vk_laundry_line"]
	x = -32.0
	for pid in decor:
		w = PROPS[pid]["footprint_m"][0]
		load(pid, (x + w / 2, -2.0, 0))
		x += w + 2.5
	tank_box((x + 3.5, -2.0))
	game_camera((1.0, 0.5))
	rv.world_light("ingame")
	render_crop(os.path.join(A.out, "lineup_game.png"), 1300, 220)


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
	if "broken" in views:
		view_broken()
	if "vignette" in views:
		view_vignette()
	if "lineup" in views:
		view_lineup()


if __name__ == "__main__":
	main()
