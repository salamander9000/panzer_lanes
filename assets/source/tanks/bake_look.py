"""Look check of a texture-baked tank (texture_bake.py output) in Cycles: the baked glb with its albedo / normal / ORM
maps, the approval light of render_views.py for close-ups and the in-game light for the game camera.

    blender -b --factory-startup -P assets/source/tanks/bake_look.py -- --tank pz4g \
        --out /data/art/work/panzer_lanes/tank_texture/renders [--albedo albedo|albedo_camo] [--views close,rear,game100,game200] \
        [--samples 64] [--device CPU|CUDA] [--tag pz4g] [--variant Turret=Turret_t23,Gun=Gun_m1a1_76]

game100 / game200: the follow camera of data/view/camera.json (pitch, fov) moved out until the hull is ~100 / ~200 px
long on a 1920x1080 frame, cropped at native pixel scale. --variant swaps base meshes for parts of <id>_variants.glb.
"""
import argparse
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import render_views as rv  # noqa: E402  (shared light, ground, camera helpers)


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--tank", required=True)
	p.add_argument("--out", required=True)
	p.add_argument("--albedo", default="albedo")
	p.add_argument("--textures", default="assets/textures/tanks")
	p.add_argument("--views", default="close,rear,game100,game200")
	p.add_argument("--samples", type=int, default=64)
	p.add_argument("--device", default="CUDA", help="Cycles device: CUDA (default, GTX 1080 Ti), OPTIX or CPU (falls back to CPU if no GPU)")
	p.add_argument("--tag", default=None)
	p.add_argument("--variant", default="")
	p.add_argument("--flat", action="store_true", help="no normal / ORM (albedo only), for before / after")
	return p.parse_args(argv)


UV0 = "UVMap"


def tex(nt, path, colour):
	n = nt.nodes.new("ShaderNodeTexImage")
	n.image = bpy.data.images.load(path, check_existing=True)
	n.image.colorspace_settings.name = "sRGB" if colour else "Non-Color"
	n.interpolation = "Linear"
	return n


def body_material(a):
	d = rv.rp(os.path.join(a.textures, a.tank))
	mat = bpy.data.materials.new("look_body")
	mat.use_nodes = True
	nt = mat.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	uv = nt.nodes.new("ShaderNodeUVMap")
	uv.uv_map = UV0
	alb = tex(nt, os.path.join(d, "%s_%s.png" % (a.tank, a.albedo)), True)
	nt.links.new(uv.outputs[0], alb.inputs["Vector"])
	nt.links.new(alb.outputs["Color"], bsdf.inputs["Base Color"])
	if not a.flat:
		orm = tex(nt, os.path.join(d, "%s_orm.png" % a.tank), False)
		nrm = tex(nt, os.path.join(d, "%s_normal.png" % a.tank), False)
		for t in (orm, nrm):
			nt.links.new(uv.outputs[0], t.inputs["Vector"])
		sep = nt.nodes.new("ShaderNodeSeparateColor")
		nt.links.new(orm.outputs["Color"], sep.inputs[0])
		nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
		nt.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
		nm = nt.nodes.new("ShaderNodeNormalMap")
		nm.uv_map = UV0
		nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
		nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
	else:
		bsdf.inputs["Roughness"].default_value = 0.75
	return mat


def import_baked(a):
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	bpy.ops.import_scene.gltf(filepath=rv.rp("assets/models/tanks/%s.glb" % a.tank))
	obs = {o.name: o for o in bpy.data.objects}
	if a.variant:
		before = set(bpy.data.objects)
		bpy.ops.import_scene.gltf(filepath=rv.rp("assets/models/tanks/%s_variants.glb" % a.tank))
		parts = {o.name: o for o in bpy.data.objects if o not in before}
		for pair in a.variant.split(","):
			base, part = pair.split("=")
			if base.startswith("+"):  # kit: add under its attach node
				p = parts[part]
				att = obs[p.get("attach", "Hull")]
				mb = p.matrix_basis.copy()
				p.parent = att
				p.matrix_basis = mb
				continue
			obs[base].data = parts[part].data
			if base == "Gun":
				obs["Gun"].location = parts[part].location
				m = next((c for c in parts[part].children), None)
				if m is not None:
					obs["Muzzle"].location = m.location
		for nm, p in parts.items():
			if p.parent is None and not any(p.name == x.split("=")[1] and x.startswith("+") for x in a.variant.split(",")):
				p.hide_render = True
	global UV0
	UV0 = obs["Hull"].data.uv_layers[0].name  # the importer's name of TEXCOORD_0 (the atlas)
	mat = body_material(a)
	for o in bpy.data.objects:
		if o.type != "MESH" or not o.data.materials:
			continue
		m0 = o.data.materials[0]
		if m0.name.startswith(a.tank + "_body"):
			o.data.materials[0] = mat
		elif m0.name.startswith("tank_track"):  # multiply the vertex colour like the game's track material
			nt = m0.node_tree
			bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
			t = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
			if not any(n.type == "VERTEX_COLOR" for n in nt.nodes):
				ca = nt.nodes.new("ShaderNodeVertexColor")
				ca.layer_name = o.data.color_attributes[0].name
				mix = nt.nodes.new("ShaderNodeMix")
				mix.data_type = "RGBA"
				mix.blend_type = "MULTIPLY"
				mix.inputs["Factor"].default_value = 1.0
				nt.links.new(t.outputs["Color"], mix.inputs[6])
				nt.links.new(ca.outputs["Color"], mix.inputs[7])
				nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
	for o in obs.values():
		o.rotation_mode = "XYZ"
	return obs


def clear_lights():
	for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA")]:
		bpy.data.objects.remove(o)


def game_view(obs, path, target_px):
	rv.world_light("ingame")
	gnd = rv.ground()
	cam = rv.camera()
	rv.game_cam(cam)
	rv.pose(obs, -35.0, 15.0, 0)
	focus = Vector((0, 0, 1.0))
	d0 = (cam.location - focus).length
	bb, ln = rv.tank_px(cam, obs, 1920, 1080)
	k = ln / target_px
	cam.location = focus + (cam.location - focus) * k
	bpy.context.view_layer.update()
	bb, ln = rv.tank_px(cam, obs, 1920, 1080)
	print("GAMEVIEW %s distance %.1f m, hull %.0f px" % (path, d0 * k, ln))
	w = int(target_px * 2.4)
	rv.render(path, 1920, 1080, rv.crop_border(bb, w, int(w * 0.66)))
	bpy.data.objects.remove(gnd)
	rv.S.world = None
	clear_lights()


def main():
	a = args_()
	rv.A = argparse.Namespace(samples=a.samples, device=a.device, weathering="off")
	os.makedirs(a.out, exist_ok=True)
	rv.setup_render()
	obs = import_baked(a)
	tag = a.tag or "%s_%s" % (a.tank, a.albedo)
	out = lambda v: os.path.join(a.out, "%s_%s.png" % (tag, v))
	views = a.views.split(",")
	if "close" in views or "rear" in views:
		gnd = rv.ground()
		cam = rv.camera()
		cam.data.lens = 50
		if "close" in views:
			rv.world_light("approval", rv.key_azimuth((-11.0, 13.0), False))
			rv.pose(obs, 0, -12, 4)
			rv.look_at(cam, Vector((-9.0, 10.6, 5.2)), Vector((0, 0.5, 1.1)))
			rv.render(out("close"), 1200, 800)
			for o in [o for o in bpy.data.objects if o.type == "LIGHT"]:
				bpy.data.objects.remove(o)
		if "rear" in views:
			rv.world_light("approval", rv.key_azimuth((10.0, -13.0), True))
			rv.pose(obs, 0, 20, 0)
			rv.look_at(cam, Vector((10.0, -13.0, 6.8)), Vector((0, -0.4, 1.1)))
			rv.render(out("rear"), 1200, 800)
		bpy.data.objects.remove(gnd)
		rv.S.world = None
		clear_lights()
	for v in views:
		if v.startswith("game"):
			game_view(obs, out(v), float(v[4:]))


if __name__ == "__main__":
	main()
