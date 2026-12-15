"""Review renders of the shipped village-house glbs with the baked atlas (Cycles; the tank approval / in-game light and the
data-driven follow camera of assets/source/tanks/render_views.py, read-only; method of
assets/source/world/buildings/render_buildings.py).

	blender -b --factory-startup -P assets/source/world/village/houses/render_houses.py -- --out <dir> \
		[--ids vk_inn_landmark] [--views q34,back,game,top,front,pair,lineup] [--samples 32] [--device CUDA]

Per house <id> (PNG <out>/<id>_<view>.png):
  q34 / back   3/4 front-left / rear-right from 30 deg, approval light, pz4g beside it for scale (also q34 of _broken_xn)
  game         the follow camera (render_views.game_cam: pitch, FOV, default-zoom distance from data), in-game light,
               2560x1440 frame cropped around the house at native pixels (also for _broken_xn)
  top / front  ortho Workbench silhouettes at 40 px/m for the footprint overlay (top also for _broken_xn / _xp)
  pair         game camera: intact | broken_xn | broken_xp side by side, native px; <id>_pair.json carries the
               projected remnant box and drive strip outlines for the overlay (compose_houses.py draws them)
lineup: lineup_game.png (the four houses + a pz4g at the game camera) and lineup_q34.png.
"""
import argparse
import json
import math
import os
import sys
from types import SimpleNamespace

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "source", "tanks"))
import render_views as rv  # noqa: E402

S = bpy.context.scene
TEX = os.path.join(REPO, "assets", "textures", "world", "village", "houses")
PREFIX = "world_village_houses"
GW, GH = 2560, 1440


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", required=True)
	p.add_argument("--ids", default="")
	p.add_argument("--views", default="q34,back,game,top,front,pair,lineup")
	p.add_argument("--tex", default=TEX)
	p.add_argument("--models", default=os.path.join(REPO, "assets", "models", "world", "village"))
	p.add_argument("--samples", type=int, default=32)
	p.add_argument("--device", default="CUDA")
	return p.parse_args(argv)


def clear():
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob, do_unlink=True)


def baked_material(mat, tex):
	mat.use_nodes = True
	nt = mat.node_tree
	for n in list(nt.nodes):
		nt.nodes.remove(n)
	out = nt.nodes.new("ShaderNodeOutputMaterial")
	b = nt.nodes.new("ShaderNodeBsdfPrincipled")
	nt.links.new(b.outputs[0], out.inputs["Surface"])
	uv = nt.nodes.new("ShaderNodeUVMap")
	uv.uv_map = "UVMap"

	def img(name, cs):
		i = nt.nodes.new("ShaderNodeTexImage")
		i.image = bpy.data.images.load(os.path.join(tex, "%s_%s.png" % (PREFIX, name)), check_existing=True)
		i.image.colorspace_settings.name = cs
		i.interpolation = "Linear"
		nt.links.new(uv.outputs["UV"], i.inputs["Vector"])
		return i

	a = img("albedo", "sRGB")
	nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
	o = img("orm", "Non-Color")
	sep = nt.nodes.new("ShaderNodeSeparateColor")
	nt.links.new(o.outputs["Color"], sep.inputs[0])
	nt.links.new(sep.outputs[1], b.inputs["Roughness"])
	b.inputs["Metallic"].default_value = 0.0
	n = img("normal", "Non-Color")
	nm = nt.nodes.new("ShaderNodeNormalMap")
	nm.uv_map = "UVMap"
	nt.links.new(n.outputs["Color"], nm.inputs["Color"])
	nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
	mat.use_backface_culling = True


def load_glb(path):
	old = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path)
	return [o for o in bpy.data.objects if o not in old]


def ground(rgb=(0.36, 0.40, 0.27)):
	bpy.ops.mesh.primitive_plane_add(size=2000, location=(0, 0, 0))
	g = bpy.context.active_object
	g.name = "ground"
	mat = bpy.data.materials.new("ground")
	mat.use_nodes = True
	nt = mat.node_tree
	b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	nz = nt.nodes.new("ShaderNodeTexNoise")
	nz.inputs["Scale"].default_value = 0.15
	nz.inputs["Detail"].default_value = 6
	tc = nt.nodes.new("ShaderNodeTexCoord")
	nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
	mix = nt.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	mix.inputs[6].default_value = (*rv.srgb_to_lin([c * 0.92 for c in rgb]), 1)
	mix.inputs[7].default_value = (*rv.srgb_to_lin([c * 1.06 for c in rgb]), 1)
	nt.links.new(nz.outputs["Fac"], mix.inputs[0])
	nt.links.new(mix.outputs[2], b.inputs["Base Color"])
	b.inputs["Roughness"].default_value = 0.95
	g.data.materials.append(mat)
	return g


def place(A, aid, at, yaw=0.0):
	obs = load_glb(os.path.join(A.models, aid + ".glb"))
	root = next(o for o in obs if o.parent is None)
	root.location = at
	root.rotation_mode = "XYZ"
	root.rotation_euler = (0, 0, math.radians(yaw))
	for o in obs:
		if o.type == "MESH":
			for slot in o.material_slots:
				if slot.material and not slot.material.get("baked"):
					baked_material(slot.material, A.tex)
					slot.material["baked"] = True
	return obs


def place_tank(at, yaw):
	obs = load_glb(os.path.join(REPO, "assets", "models", "tanks", "pz4g.glb"))
	root = next(o for o in obs if o.parent is None)
	root.location = at
	root.rotation_mode = "XYZ"
	root.rotation_euler = (0, 0, math.radians(yaw))
	return obs


def cam_ortho(eye, target, scale):
	cam = rv.camera()
	cam.data.type = "ORTHO"
	cam.data.ortho_scale = scale
	rv.look_at(cam, Vector(eye), Vector(target))
	return cam


def reset():
	clear()
	S.render.engine = "CYCLES"
	S.render.film_transparent = False
	S.render.image_settings.color_mode = "RGB"
	S.render.use_border = False


def q34(path, fx, fy, H, rear=False, wide=1.0):
	place_tank((fx / 2 + 4.5, -fy / 2 - 1.0, 0) if not rear else (-fx / 2 - 4.5, fy / 2 + 1.0, 0), 35 if not rear else 215)
	az = -125 if not rear else 55
	R = max(fx, fy, H * 1.1) * wide
	e, a = math.radians(30), math.radians(az)
	tgt = Vector((0, 0, H * 0.35))
	eye = tgt + Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))) * (R * 1.75 + 9)
	rv.world_light("approval", rv.key_azimuth(eye))
	cam = rv.camera()
	cam.data.lens = 50
	rv.look_at(cam, eye, tgt)
	rv.render(path, 1400, 960)


def game_crop(path, cx, cy, cw, ch):
	"""Render the follow camera centred on world (0, 0) at 2560x1440, cropped to cw x ch px around the screen
	point of world (cx, cy, 0)."""
	cam = rv.camera()
	rv.game_cam(cam)
	S.render.resolution_x, S.render.resolution_y = GW, GH
	bpy.context.view_layer.update()
	p = world_to_camera_view(S, cam, Vector((cx, cy, 0.0)))
	sx, sy = p.x * GW, (1 - p.y) * GH
	x0 = int(round(sx - cw / 2))
	y0 = int(round(sy - ch / 2))
	x0 = min(max(0, x0), GW - cw)
	y0 = min(max(0, y0), GH - ch)
	border = (x0 / GW, (x0 + cw) / GW, 1 - (y0 + ch) / GH, 1 - y0 / GH)
	rv.render(path, GW, GH, border)
	return cam, x0, y0


def project(cam, pts, x0, y0):
	out = []
	for q in pts:
		p = world_to_camera_view(S, cam, Vector(q))
		out.append((round(p.x * GW - x0, 1), round((1 - p.y) * GH - y0, 1)))
	return out


def box_edges(cx, cy, sx, sy, h):
	g = [(cx - sx / 2, cy - sy / 2), (cx + sx / 2, cy - sy / 2), (cx + sx / 2, cy + sy / 2), (cx - sx / 2, cy + sy / 2)]
	return [(x, y, 0.03) for x, y in g], [(x, y, h) for x, y in g]


def silhouette(path, fx, fy, H, view):
	for ob in bpy.data.objects:
		if ob.name == "ground":
			ob.hide_render = True
	S.render.engine = "BLENDER_WORKBENCH"
	S.display.shading.light = "FLAT"
	S.display.shading.color_type = "SINGLE"
	S.display.shading.single_color = (0.05, 0.05, 0.05)
	S.render.film_transparent = True
	S.render.image_settings.color_mode = "RGBA"
	ppm = 40
	if view == "top":
		sc = max(fx, fy) + 2
		cam_ortho((0, 0, 100), (0, 0, 0), sc)
	else:
		sc = max(fx, H) + 2
		cam_ortho((0, -100, H / 2), (0, 0, H / 2), sc)
	rv.render(path, int(sc * ppm), int(sc * ppm))
	json.dump({"ppm": ppm, "scale": sc, "fx": fx, "fy": fy, "h": H}, open(path.replace(".png", ".json"), "w"))


def main():
	A = args_()
	rv.A = SimpleNamespace(samples=A.samples, device=A.device)
	rv.setup_render()
	os.makedirs(A.out, exist_ok=True)
	spec = json.load(open(os.path.join(HERE, "specs", "houses.json")))
	ids = [p for p in spec["props"] if not p.startswith("_") and (not A.ids or p in A.ids.split(","))]
	views = A.views.split(",")
	for pid in ids:
		p = spec["props"][pid]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		rd, rh = p["rd"], p["rh"]
		for view in views:
			if view in ("q34", "back"):
				for aid in ([pid, pid + "_broken_xn"] if view == "q34" else [pid]):
					reset()
					ground()
					place(A, aid, (0, 0, 0))
					q34(os.path.join(A.out, "%s_%s.png" % (aid, view)), fx, fy, H, rear=(view == "back"))
			elif view == "game":
				for aid in (pid, pid + "_broken_xn"):
					reset()
					ground()
					place(A, aid, (0, 0, 0))
					place_tank((fx / 2 + 4.0, -fy / 2 + 1.5, 0), 30)
					rv.world_light("ingame")
					game_crop(os.path.join(A.out, "%s_game.png" % aid), 2.0, 0.0, 480, 340)
			elif view == "rear":  # the house turned 180 deg (heading 180) at the game camera: its back and far slope
				reset()
				ground()
				place(A, pid, (0, 0, 0), yaw=180.0)
				place_tank((fx / 2 + 4.0, -fy / 2 + 1.5, 0), 30)
				rv.world_light("ingame")
				game_crop(os.path.join(A.out, "%s_game_rear.png" % pid), 2.0, 0.0, 480, 340)
			elif view in ("top", "front"):
				for aid in ([pid, pid + "_broken_xn", pid + "_broken_xp"] if view == "top" else [pid]):
					reset()
					place(A, aid, (0, 0, 0))
					silhouette(os.path.join(A.out, "%s_%s.png" % (aid, view)), fx, fy, H, view)
			elif view == "pair":
				reset()
				ground()
				gap = 4.0
				xs = (-(fx + gap), 0.0, fx + gap)
				for x, aid in zip(xs, (pid, pid + "_broken_xn", pid + "_broken_xp")):
					place(A, aid, (x, 0, 0))
				place_tank((xs[2] + fx / 2 + 4.0, -fy / 2 + 1.0, 0), 30)
				rv.world_light("ingame")
				cw = int(min(GW, (3 * fx + 2 * gap + 16) * 2560 / 150 * 1.05))
				cam, x0, y0 = game_crop(os.path.join(A.out, "%s_pair.png" % pid), 2.0, 0.0, cw, 520)
				meta = {"labels": ["intact", "broken_xn (remnant -X)", "broken_xp (remnant +X)"], "label_x": [],
						"boxes": []}
				yr = (fy - 0.3) / 2
				for x, side in zip(xs, (None, "xn", "xp")):
					meta["label_x"].append(project(cam, [(x, -fy / 2 - 1.5, 0)], x0, y0)[0])
					if side is None:
						continue
					sg = -1 if side == "xn" else 1
					rcx = x + sg * (fx / 2 - 0.15 - rd / 2)
					g0, g1 = box_edges(rcx, 0.0, rd, fy - 0.3, rh)
					dcx = x - sg * (rd / 2) * 1.0  # drive strip: rest of the footprint
					dx0 = x + (-fx / 2 + 0.15 + rd if side == "xn" else -fx / 2 + 0.15)
					dx1 = x + (fx / 2 - 0.15 if side == "xn" else fx / 2 - 0.15 - rd)
					d0, _ = box_edges((dx0 + dx1) / 2, 0.0, dx1 - dx0, fy, 0.0)
					f0, _ = box_edges(x, 0.0, fx, fy, 0.0)
					meta["boxes"].append({"remnant_ground": project(cam, g0, x0, y0), "remnant_top": project(cam, g1, x0, y0),
										  "drive": project(cam, d0, x0, y0), "footprint": project(cam, f0, x0, y0),
										  "drive_m": round(dx1 - dx0, 2)})
				json.dump(meta, open(os.path.join(A.out, "%s_pair.json" % pid), "w"))
	if "lineup" in views and not A.ids:
		reset()
		ground()
		order = [q for q in spec["props"] if not q.startswith("_")]
		widths = [spec["props"][q]["footprint_m"][0] for q in order]
		gap = 5.0
		total = sum(widths) + gap * (len(widths) - 1) + 10
		x = -total / 2
		for q, w in zip(order, widths):
			place(A, q, (x + w / 2, 0, 0))
			x += w + gap
		place_tank((x + 3.0, -1.0, 0), 20)
		rv.world_light("ingame")
		game_crop(os.path.join(A.out, "lineup_game.png"), 0.0, 0.0, int(min(GW, (total + 8) * 2560 / 150 * 1.1)), 600)
		e, a = math.radians(30), math.radians(-100)
		tgt = Vector((0, 0, 3.0))
		eye = tgt + Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))) * (total * 1.55)
		rv.world_light("approval", rv.key_azimuth(eye))
		cam = rv.camera()
		cam.data.lens = 50
		rv.look_at(cam, eye, tgt)
		rv.render(os.path.join(A.out, "lineup_q34.png"), 2400, 1000)


if __name__ == "__main__":
	main()
