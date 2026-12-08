"""Review renders of the shipped building glbs with the baked atlas (Cycles, the tank approval / in-game light helpers of
assets/source/tanks/render_views.py, read-only).

	blender -b --factory-startup -P assets/source/world/buildings/render_buildings.py -- \
		--out /data/art/work/panzer_lanes/map_assets/buildings/renders [--ids house_a,hq] [--views q34,back,game,wreck,top,front]
		[--tex assets/textures/world/buildings] [--samples 32] [--device CPU]

Views per prop (PNG <out>/<id>_<view>.png):
  q34    3/4 front-left from 32 deg, approval light, pz4g beside it for scale
  back   3/4 rear-right
  game   the follow camera (render_views.game_cam: pitch, FOV and the fitted default-zoom distance from data), in-game light, native-pixel crop
  wreck  3/4 of the hidden Wreck (hq, depot)
  top / front   ortho Workbench silhouettes at 40 px/m for the footprint overlay (overlay.py draws the box)
Team parts are tinted (hq blue, depot red) to show the runtime tint; the glb material stays neutral.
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
sys.path.insert(0, os.path.join(REPO, "assets", "source", "tanks"))
import render_views as rv  # noqa: E402

S = bpy.context.scene
TEAM = {"hq": (0.25, 0.55, 1.0), "depot": (0.95, 0.25, 0.2), "supply": (0.95, 0.25, 0.2), "repair": (0.25, 0.55, 1.0),
		"observation": (0.95, 0.78, 0.25)}


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", required=True)
	p.add_argument("--ids", default="")
	p.add_argument("--views", default="q34,back,game,wreck,top,front")
	p.add_argument("--tex", default=os.path.join(REPO, "assets", "textures", "world", "buildings"))
	p.add_argument("--models", default=os.path.join(REPO, "assets", "models", "world"))
	p.add_argument("--samples", type=int, default=32)
	p.add_argument("--device", default="CPU")
	return p.parse_args(argv)


def clear():
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob, do_unlink=True)


def baked_material(mat, tex, tint=None):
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
		i.image = bpy.data.images.load(os.path.join(tex, "world_buildings_%s.png" % name), check_existing=True)
		i.image.colorspace_settings.name = cs
		i.interpolation = "Linear"
		nt.links.new(uv.outputs["UV"], i.inputs["Vector"])
		return i

	a = img("albedo", "sRGB")
	col = a.outputs["Color"]
	if tint:
		m = nt.nodes.new("ShaderNodeMix")
		m.data_type = "RGBA"
		m.blend_type = "MULTIPLY"
		m.inputs[0].default_value = 1.0
		nt.links.new(col, m.inputs[6])
		m.inputs[7].default_value = (*[rv.srgb_to_lin([c])[0] for c in tint], 1)
		col = m.outputs[2]
	nt.links.new(col, b.inputs["Base Color"])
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


def place_prop(A, pid, at, tex, wreck=False):
	obs = load_glb(os.path.join(A.models, pid + ".glb"))
	root = next(o for o in obs if o.parent is None)
	root.location = at
	for o in obs:
		base = o.name.split(".")[0]
		if base == "Wreck":
			o.hide_render = not wreck
		elif base in ("Body", "TeamMarker"):
			o.hide_render = wreck
		if o.type == "MESH":
			for slot in o.material_slots:
				if slot.material and not slot.material.get("baked"):
					team = slot.material.name.startswith("world_buildings_team")
					baked_material(slot.material, tex, TEAM.get(pid) if team else None)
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


def main():
	A = args_()
	rv.A = SimpleNamespace(samples=A.samples, device=A.device)
	rv.setup_render()
	os.makedirs(A.out, exist_ok=True)
	spec = json.load(open(os.path.join(HERE, "specs", "buildings.json")))
	ids = [p for p in spec["props"] if not p.startswith("_") and (not A.ids or p in A.ids.split(","))]
	views = A.views.split(",")
	tex = A.tex
	for pid in ids:
		p = spec["props"][pid]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		R = max(fx, fy, H * 1.1)
		has_wreck = pid in ("hq", "depot")
		for view in views:
			if view == "wreck" and not has_wreck:
				continue
			clear()
			for o in [x for x in bpy.data.objects if x.type in ("LIGHT", "CAMERA")]:
				bpy.data.objects.remove(o)
			ground()
			place_prop(A, pid, (0, 0, 0), tex, wreck=(view == "wreck"))
			path = os.path.join(A.out, "%s_%s.png" % (pid, view))
			if view in ("q34", "back", "wreck"):
				place_tank((fx / 2 + 4.5, -fy / 2 - 1.0, 0) if view != "back" else (-fx / 2 - 4.5, fy / 2 + 1.0, 0),
						   35 if view != "back" else 215)
				az = -125 if view in ("q34", "wreck") else 55
				e, a = math.radians(30), math.radians(az)
				tgt = Vector((0, 0, H * 0.35))
				eye = tgt + Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))) * (R * 1.75 + 9)
				rv.world_light("approval", rv.key_azimuth(eye))
				cam = rv.camera()
				cam.data.lens = 50
				rv.look_at(cam, eye, tgt)
				S.render.film_transparent = False
				rv.render(path, 1100, 760)
			elif view == "game":
				place_tank((fx / 2 + 4.0, -fy / 2 + 1.5, 0), 30)
				rv.world_light("ingame")
				cam = rv.camera()
				rv.game_cam(cam)
				W, Hh = 2560, 1440
				# crop around the prop + tank at native pixels
				cw, ch = 560, 420
				x0 = (W - cw) // 2 + 60
				y0 = (Hh - ch) // 2
				border = (x0 / W, (x0 + cw) / W, 1 - (y0 + ch) / Hh, 1 - y0 / Hh)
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
					cam = cam_ortho((0, 0, 100), (0, 0, 0), max(fx, fy) + 2)
					w, h = int((max(fx, fy) + 2) * ppm), int((max(fx, fy) + 2) * ppm)
				else:
					cam = cam_ortho((0, -100, H / 2), (0, 0, H / 2), max(fx, H) + 2)
					w, h = int((max(fx, H) + 2) * ppm), int((max(fx, H) + 2) * ppm)
				rv.render(path, w, h)
				S.render.engine = "CYCLES"
				S.render.film_transparent = False
				S.render.image_settings.color_mode = "RGB"
				json.dump({"ppm": ppm, "scale": cam.data.ortho_scale, "fx": fx, "fy": fy, "h": H},
						  open(path.replace(".png", ".json"), "w"))


if __name__ == "__main__":
	main()
