"""Review renders of the farm glbs with the baked atlas (Cycles; light / camera helpers of
assets/source/tanks/render_views.py, read-only; same method as assets/source/world/buildings/render_buildings.py).

	blender -b --factory-startup -P assets/source/world/village/farm/render_farm.py -- --out <dir> [--ids vk_barn_stone]
		[--views q34,back,game,top,front,lineup] [--samples 32] [--device CUDA]

Per glb id (PNG <out>/<id>_<view>.png):
  q34    3/4 front-left from 30 deg, approval light, pz4g beside it for scale
  back   3/4 rear-right
  game   the follow camera from data (pitch, fov, default-zoom distance; the prop at the screen centre), in-game light,
         full 2560 x 1440 frame (native px); <id>_game.json = screen polygons of the footprint box, the remnant box and the
         drive strip (for compose_farm.py overlays)
  top / front   ortho Workbench silhouettes at 40 px/m (overlay with the nominal box)
lineup: every intact prop in a row and the three broken_xn / one broken_xp behind, pz4g for scale, the game camera
(<out>/lineup_game.png, native px).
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
sys.path.insert(0, HERE)
import render_views as rv  # noqa: E402

S = bpy.context.scene
MAT = "world_village_farm"


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", required=True)
	p.add_argument("--ids", default="")
	p.add_argument("--views", default="q34,back,game,top,front,lineup")
	p.add_argument("--tex", default=os.path.join(REPO, "assets", "textures", "world", "village", "farm"))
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
		i.image = bpy.data.images.load(os.path.join(tex, "%s_%s.png" % (MAT, name)), check_existing=True)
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


def load_glb(path):
	old = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path)
	return [o for o in bpy.data.objects if o not in old]


def ground(rgb=(0.36, 0.42, 0.26)):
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


def place(A, gid, at, yaw=0.0):
	obs = load_glb(os.path.join(A.models, gid + ".glb"))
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


def project(cam, pts, w, h):
	out = []
	for p in pts:
		c = world_to_camera_view(S, cam, Vector(p))
		out.append([round(c.x * w, 1), round((1 - c.y) * h, 1)])
	return out


def box_pts(x0, x1, y0, y1, z):
	return [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]


def main():
	A = args_()
	rv.A = SimpleNamespace(samples=A.samples, device=A.device)
	rv.setup_render()
	os.makedirs(A.out, exist_ok=True)
	import build_farm as B
	spec = B.load_spec()
	entries = []
	for pid in B.prop_ids(spec):
		entries.append((pid, pid, 0))
		if spec["props"][pid].get("breakable"):
			entries += [(pid + "_broken_xn", pid, -1), (pid + "_broken_xp", pid, 1)]
	sel = [e for e in entries if not A.ids or e[0] in A.ids.split(",") or e[1] in A.ids.split(",")]
	views = A.views.split(",")
	for gid, pid, side in sel:
		p = spec["props"][pid]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		R = max(fx, fy, H * 1.1)
		for view in views:
			if view == "lineup":
				continue
			if side and view in ("back", "front"):
				continue
			clear()
			ground()
			place(A, gid, (0, 0, 0))
			path = os.path.join(A.out, "%s_%s.png" % (gid, view))
			if view in ("q34", "back"):
				place_tank((fx / 2 + 4.5, -fy / 2 - 1.0, 0) if view != "back" else (-fx / 2 - 4.5, fy / 2 + 1.0, 0),
						   35 if view != "back" else 215)
				az = -125 if view == "q34" else 55
				e, a = math.radians(30), math.radians(az)
				tgt = Vector((0, 0, H * 0.35))
				eye = tgt + Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))) * (R * 1.75 + 9)
				rv.world_light("approval", rv.key_azimuth(eye))
				cam = rv.camera()
				cam.data.lens = 50
				rv.look_at(cam, eye, tgt)
				rv.render(path, 1100, 760)
			elif view == "game":
				place_tank((fx / 2 + 5.0, -fy / 2 + 1.5, 0), 30)
				rv.world_light("ingame")
				cam = rv.camera()
				rv.game_cam(cam)
				W, Hh = 2560, 1440
				cw, ch = 1040, 640
				x0c, y0c = (W - cw) // 2 + 90, (Hh - ch) // 2 - 10
				border = (x0c / W, (x0c + cw) / W, 1 - (y0c + ch) / Hh, 1 - y0c / Hh)
				# the projection uses the scene's frame: set the full 2560 x 1440 frame first (r1 projected with the
				# previous render's size, so the overlays came out ~1.28x too large)
				S.render.resolution_x, S.render.resolution_y, S.render.resolution_percentage = W, Hh, 100
				S.render.use_border = False
				bpy.context.view_layer.update()

				def pj(pts):
					return [[x - x0c, y - y0c] for x, y in project(cam, pts, W, Hh)]

				meta = {"w": cw, "h": ch, "crop_of": [W, Hh, x0c, y0c], "fx": fx, "fy": fy, "h_m": H,
						"footprint": pj(box_pts(-fx / 2, fx / 2, -fy / 2, fy / 2, 0.0))}
				if side:
					x0, x1, y0, y1, rh = B.remnant(p, side)
					meta["remnant_ground"] = pj(box_pts(x0, x1, y0, y1, 0.0))
					meta["remnant_top"] = pj(box_pts(x0, x1, y0, y1, rh))
					d0, d1 = (x1, fx / 2 - 0.15) if side < 0 else (-fx / 2 + 0.15, x0)
					meta["drive"] = pj(box_pts(d0, d1, -fy / 2, fy / 2, 0.0))
					meta["drive_m"] = round(d1 - d0, 2)
					meta["rh"] = rh
				json.dump(meta, open(path.replace(".png", ".json"), "w"))
				rv.render(path, W, Hh, border)
			elif view in ("top", "front"):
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
				S.render.engine = "CYCLES"
				S.render.film_transparent = False
				S.render.image_settings.color_mode = "RGB"
				json.dump({"ppm": ppm, "scale": sc, "fx": fx, "fy": fy, "h": H}, open(path.replace(".png", ".json"), "w"))
	if "lineup" in views:
		clear()
		ground()
		row1 = [("vk_barn_stone", 16), ("vk_barn_timber", 14), ("vk_barn_halftimber", 15), ("vk_lean_to", 8),
				("vk_outbuilding", 6)]
		gap = 4.0
		x = -(sum(w for _, w in row1) + gap * (len(row1) - 1)) / 2
		for gid, wdt in row1:
			place(A, gid, (x + wdt / 2, 9.0, 0))
			x += wdt + gap
		row2 = [("vk_barn_stone_broken_xn", 16), ("vk_barn_timber_broken_xn", 14), ("vk_barn_halftimber_broken_xn", 15),
				("vk_barn_stone_broken_xp", 16)]
		x = -(sum(w for _, w in row2) + gap * (len(row2) - 1)) / 2
		for gid, wdt in row2:
			place(A, gid, (x + wdt / 2, -6.0, 0))
			x += wdt + gap
		place_tank((0.0, 0.5, 0), 90)
		place_tank((-26.0, -15.0, 0), 20)
		rv.world_light("ingame")
		cam = rv.camera()
		rv.game_cam(cam)
		rv.render(os.path.join(A.out, "lineup_game.png"), 2560, 1440)


if __name__ == "__main__":
	main()
