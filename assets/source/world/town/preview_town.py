"""Quick geometry preview (no bake): the town props and their xn / xp ruins with flat surface tints, Workbench studio
light. Scratch tool for the build rounds; the review renders are render_town.py.

	blender -b --factory-startup -P assets/source/world/town/preview_town.py -- --out <dir> [--part church] [--ids a,b]
		[--kinds intact,xn,xpc] [--views q34,back,game,top] [--hide roof]
"""
import argparse
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_town as B  # noqa: E402

S = bpy.context.scene


def lin(c):
	c = c / 255.0
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--out", required=True)
	ap.add_argument("--part", default="church,buildings,props")
	ap.add_argument("--ids", default="")
	ap.add_argument("--kinds", default="intact,xn,xpc")
	ap.add_argument("--views", default="q34,back,game")
	ap.add_argument("--hide", default="", help="node prefixes to leave out (roof, beam)")
	A = ap.parse_args(argv)
	os.makedirs(A.out, exist_ok=True)
	S.render.engine = "BLENDER_WORKBENCH"
	S.display.shading.light = "STUDIO"
	S.display.shading.color_type = "MATERIAL"
	S.display.shading.show_shadows = True
	S.display.shading.show_cavity = True
	S.display.shading.cavity_type = "BOTH"
	S.render.resolution_x, S.render.resolution_y = 1400, 900
	S.view_settings.view_transform = "Standard"
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	bpy.ops.mesh.primitive_plane_add(size=400)
	g = bpy.context.active_object
	gm = bpy.data.materials.new("g")
	gm.diffuse_color = (0.16, 0.2, 0.1, 1)
	g.data.materials.append(gm)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	S.collection.objects.link(cam)
	S.camera = cam
	hide = [h for h in A.hide.split(",") if h]
	for part in A.part.split(","):
		spec = B.load_spec(part)
		built = B.build_meshes(spec)
		mats = {}
		for k, v in spec["surfaces"].items():
			if k.startswith("_"):
				continue
			m = bpy.data.materials.new(part + k)
			t = v["tint"]
			m.diffuse_color = (lin(t[0]), lin(t[1]), lin(t[2]), 1)
			mats[k] = m
		names = sorted(mats)
		idx = {s: i for i, s in enumerate(names)}
		for i, (aid, kind, pid, m) in enumerate(built):
			if kind not in A.kinds.split(",") or (A.ids and pid not in A.ids.split(",")):
				continue
			keep = [j for j in range(len(m.faces)) if not (hasattr(m, "fnodes") and any(m.fnodes[j].startswith(h) for h in hide))]
			me = bpy.data.meshes.new(aid)
			vs, fs, k = [], [], 0
			for j in keep:
				f = m.faces[j]
				fs.append(list(range(k, k + len(f))))
				vs.extend(tuple(m.verts[q]) for q in f)
				k += len(f)
			me.from_pydata(vs, [], fs)
			for n in names:
				me.materials.append(mats[n])
			me.polygons.foreach_set("material_index", [idx[m.surfs[j]] for j in keep])
			ob = bpy.data.objects.new(aid, me)
			S.collection.objects.link(ob)
			p = spec["props"][pid]
			fx, fy = p["footprint_m"]
			H = p["height_m"]
			R = max(fx, fy, H * 0.8)
			for view, az, el in (("q34", -125, 28), ("back", 55, 28), ("game", -90, 55), ("top", -90, 89.9), ("side", -90, 3)):
				if view not in A.views.split(","):
					continue
				a, e = math.radians(az), math.radians(el)
				tgt = Vector((0, 0, H * 0.3))
				eye = tgt + Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))) * (R * 1.9 + 5)
				cam.location = eye
				cam.rotation_euler = (tgt - eye).to_track_quat("-Z", "Y").to_euler()
				cam.data.lens = 50
				S.render.filepath = os.path.join(A.out, "%s_%s%s.png" % (aid, view, "_" + "-".join(hide) if hide else ""))
				bpy.ops.render.render(write_still=True)
			ob.hide_render = True


if __name__ == "__main__":
	main()
