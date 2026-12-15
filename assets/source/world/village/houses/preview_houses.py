"""Quick geometry preview (no bake): every house and its xn ruin with flat surface tints, Workbench studio light.
Scratch tool for the build rounds; the review renders are render_houses.py.

	blender -b --factory-startup -P assets/source/world/village/houses/preview_houses.py -- --out <dir> [--ids a,b]
"""
import argparse
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_houses as B  # noqa: E402

S = bpy.context.scene


def lin(c):
	c = c / 255.0
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--out", required=True)
	ap.add_argument("--ids", default="")
	ap.add_argument("--kinds", default="intact,xn")
	A = ap.parse_args(argv)
	os.makedirs(A.out, exist_ok=True)
	spec = B.load_spec()
	built = B.build_meshes(spec)
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	mats = {}
	for k, v in spec["surfaces"].items():
		if k.startswith("_"):
			continue
		m = bpy.data.materials.new(k)
		t = v["tint"]
		m.diffuse_color = (lin(t[0]), lin(t[1]), lin(t[2]), 1)
		mats[k] = m
	names = sorted(mats)
	idx = {s: i for i, s in enumerate(names)}
	S.render.engine = "BLENDER_WORKBENCH"
	S.display.shading.light = "STUDIO"
	S.display.shading.color_type = "MATERIAL"
	S.display.shading.show_shadows = True
	S.display.shading.show_cavity = True
	S.display.shading.cavity_type = "BOTH"
	S.render.resolution_x, S.render.resolution_y = 1200, 800
	S.view_settings.view_transform = "Standard"
	bpy.ops.mesh.primitive_plane_add(size=400)
	g = bpy.context.active_object
	gm = bpy.data.materials.new("g")
	gm.diffuse_color = (0.16, 0.2, 0.1, 1)
	g.data.materials.append(gm)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	S.collection.objects.link(cam)
	S.camera = cam
	kinds = A.kinds.split(",")
	for i, (aid, kind, pid, m) in enumerate(built):
		if kind not in kinds or (A.ids and pid not in A.ids.split(",")):
			continue
		me = bpy.data.meshes.new(aid)
		me.from_pydata([tuple(v) for v in m.verts], [], [list(f) for f in m.faces])
		for n in names:
			me.materials.append(mats[n])
		me.polygons.foreach_set("material_index", [idx[s] for s in m.surfs])
		ob = bpy.data.objects.new(aid, me)
		S.collection.objects.link(ob)
		p = spec["props"][pid]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		R = max(fx, fy, H)
		for view, az, el in (("q34", -125, 28), ("back", 55, 28), ("game", -90, 55)):
			if view == "back" and kind != "intact":
				continue
			a, e = math.radians(az), math.radians(el)
			tgt = Vector((0, 0, H * 0.35))
			eye = tgt + Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))) * (R * 2.0 + 6)
			cam.location = eye
			cam.rotation_euler = (tgt - eye).to_track_quat("-Z", "Y").to_euler()
			cam.data.lens = 50
			S.render.filepath = os.path.join(A.out, "%s_%s.png" % (aid, view))
			bpy.ops.render.render(write_still=True)
		ob.hide_render = True


if __name__ == "__main__":
	main()
