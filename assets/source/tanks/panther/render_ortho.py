"""Blender: ortho Workbench renders of the glb in the drawing's frames. args: <glb> <outdir> [viewsdir]"""
import json
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, out = argv[0], argv[1]
VD = argv[2] if len(argv) > 2 else "/data/art/work/panzer_lanes/opus56_panther/views"
J = json.load(open(VD + "/views.json"))
P = J["px_per_m"]


def shift_of(turret_y):
	"""Frame shift of a glb against the drawing: its turret ring minus the measured one (0 for the first build)."""
	sp = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "spec.json"), encoding="utf-8"))
	return turret_y - sp["measured"]["ring"][1]


for ob in list(bpy.data.objects):
	bpy.data.objects.remove(ob)
bpy.ops.import_scene.gltf(filepath=glb)
bpy.context.view_layer.update()
DY = shift_of(bpy.data.objects["Turret"].matrix_world.translation.y)  # the cameras stand in the drawing's frame
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.render.film_transparent = True
sc.view_settings.view_transform = "Standard"
sh = sc.display.shading
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.type = "ORTHO"
cam.data.clip_start, cam.data.clip_end = 0.1, 100
for name, v in J["views"].items():
	w, h = v["size_px"]
	ox, oy = v["origin_px"]
	right, up = Vector(v["right"]), Vector(v["up"])
	zc = right.cross(up)
	m = Matrix((right, up, zc)).transposed().to_4x4()
	m.translation = right * ((w / 2 - ox) / P) + up * ((oy - h / 2) / P) + zc * 30 + Vector((0, DY, 0))
	cam.matrix_world = m
	sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
	cam.data.ortho_scale = max(w, h) / P
	sh.light, sh.color_type, sh.single_color = "STUDIO", "SINGLE", (0.62, 0.66, 0.45)
	sh.show_object_outline, sh.object_outline_color, sh.show_cavity = True, (0, 0, 0), True
	sc.render.filepath = "%s/r_%s.png" % (out, name)
	bpy.ops.render.render(write_still=True)
	sh.light, sh.single_color, sh.show_object_outline, sh.show_cavity = "FLAT", (1, 1, 1), False, False
	sc.render.filepath = "%s/m_%s.png" % (out, name)
	bpy.ops.render.render(write_still=True)
