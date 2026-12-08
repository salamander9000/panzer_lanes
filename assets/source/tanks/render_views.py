"""Approval renders of a built tank .glb (imports the exported file, so the renders show exactly what ships).

    blender -b --factory-startup -P assets/source/tanks/render_views.py -- --glb assets/models/tanks/pz4h.glb \
        --out /data/art/work/panzer_lanes/tank_model/renders --views game,front34,rear34,side,wire,poses \
        [--device CPU|CUDA] [--samples 48] [--tag main] [--data data/tanks/germany/pz4h.json]

game view = the follow camera from data/view/camera.json (pitch, vertical fov, focus height) at 1920x1080, its distance
fitted like the game (default range preset of data/rules/ranges.json, the default zoom rectangle from the tank's sight,
CameraMath.fit_distance; --zoom 0..1 for close / far),
cropped around the tank at native pixel scale (prints the tank's on-screen length in px). Game views use the
recommended in-game light (INGAME below; --light game = the current data/view/world.json light), close-ups the
approval light (key sun turned away from the visible tank end so front, glacis, side and roof planes separate, sky
fill, Cycles occlusion). Ground colours follow data/view/world.json. Output PNGs: <out>/<tag>_<view>.png.
"""
import argparse
import json
import math
import os
import sys

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Euler, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))


def rp(p):
	return p if os.path.isabs(p) else os.path.join(REPO, p)


def srgb_to_lin(c):
	return [(x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--glb", required=True)
	p.add_argument("--out", required=True)
	p.add_argument("--views", default="game,front34,rear34,side,wire,poses")
	p.add_argument("--device", default="CPU")
	p.add_argument("--samples", type=int, default=48)
	p.add_argument("--tag", default="main")
	p.add_argument("--data", default=None)
	p.add_argument("--zoom", type=float, default=None,
				   help="game view zoom position 0..1 (0 close, camera.json zoom_default = default, 1 far)")
	p.add_argument("--yaw", type=float, default=-35.0, help="hull heading for the game view, deg (+ = turn left)")
	p.add_argument("--turret", type=float, default=15.0)
	p.add_argument("--weathering", default="off", choices=["off", "preview"],
				   help="preview: mix the albedo towards dust / mud by the vertex colour alpha (paint.weathering mask), "
						"a hint of what the Godot tank shader does")
	p.add_argument("--light", default="ingame", choices=["ingame", "game"],
				   help="game views: recommended in-game light (INGAME) or the current data/view/world.json light")
	return p.parse_args(argv)


A = None
S = bpy.context.scene


def setup_render():
	try:
		S.render.engine = "CYCLES"
	except TypeError as e:
		print("engine", e)
	S.cycles.samples = A.samples
	S.cycles.use_denoising = True
	S.cycles.device = "CPU"
	if A.device != "CPU":
		try:
			prefs = bpy.context.preferences.addons["cycles"].preferences
			prefs.compute_device_type = A.device
			prefs.get_devices()
			for d in prefs.devices:
				d.use = d.type == A.device
			S.cycles.device = "GPU"
		except Exception as e:  # fall back to CPU
			print("GPU unavailable:", e)
	vt = [i.identifier for i in bpy.types.ColorManagedViewSettings.bl_rna.properties["view_transform"].enum_items]
	S.view_settings.view_transform = "AgX" if "AgX" in vt else "Filmic"
	S.render.image_settings.file_format = "PNG"
	S.render.image_settings.color_mode = "RGB"
	S.render.image_settings.compression = 90
	S.render.film_transparent = False


def import_tank():
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	bpy.ops.import_scene.gltf(filepath=rp(A.glb))
	obs = {o.name.split(".")[0]: o for o in bpy.data.objects}
	for o in obs.values():
		o.rotation_mode = "XYZ"
	# multiply the vertex colour (grime) into the albedo like the game does
	cattr = obs["Hull"].data.color_attributes
	cname = cattr[0].name if len(cattr) else ""
	for mat in bpy.data.materials:
		if not mat.node_tree:
			continue
		nt = mat.node_tree
		bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
		tex = next((n for n in nt.nodes if n.type == "TEX_IMAGE"), None)
		if not bsdf or not tex:
			continue
		att = next((n for n in nt.nodes if n.type in ("ATTRIBUTE", "VERTEX_COLOR")), None)
		if att:  # the glTF importer already multiplies COLOR_0 in
			if getattr(A, "weathering", "off") == "preview":
				src = next(l.from_node for l in nt.links if l.to_node == bsdf and l.to_socket.name == "Base Color")
				weathering_preview(nt, att, src, bsdf)
			continue
		for l in list(nt.links):
			if l.to_node == bsdf and l.to_socket.name == "Base Color":
				nt.links.remove(l)
		ca = nt.nodes.new("ShaderNodeVertexColor")
		ca.layer_name = cname
		mix = nt.nodes.new("ShaderNodeMix")
		mix.data_type = "RGBA"
		mix.blend_type = "MULTIPLY"
		mix.inputs["Factor"].default_value = 1.0
		nt.links.new(tex.outputs["Color"], mix.inputs[6])
		nt.links.new(ca.outputs["Color"], mix.inputs[7])
		nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
		if getattr(A, "weathering", "off") == "preview":
			weathering_preview(nt, ca, mix, bsdf)
	return obs


# Weathering preview (render_views.py --weathering preview): the albedo mixed towards dust (high) / mud (low) by
# mask = 1 - vertex alpha times PREVIEW_STRENGTH (1.0: the preview mix equals the mask); colours = palette swatches weather_dust / weather_mud.
PREVIEW_STRENGTH = 1.0


def weathering_preview(nt, ca, src, bsdf):
	"""ca: the colour attribute node (its Alpha = 1 - mask); src: the node feeding Base Color (albedo x grime)."""
	src_out = next(o for o in src.outputs if o.is_linked and any(l.to_node == bsdf for l in o.links))
	pal = json.load(open(rp("assets/source/tanks/palette.json")))
	sw = pal["swatches"]
	wcfg = pal.get("weathering", {})
	dust = srgb_to_lin([c / 255 for c in sw[wcfg.get("dust_swatch", "weather_dust")]["srgb"]]) + [1]
	mud = srgb_to_lin([c / 255 for c in sw[wcfg.get("mud_swatch", "weather_mud")]["srgb"]]) + [1]
	geo = nt.nodes.new("ShaderNodeNewGeometry")
	sep = nt.nodes.new("ShaderNodeSeparateXYZ")
	nt.links.new(geo.outputs["Position"], sep.inputs[0])
	rng = nt.nodes.new("ShaderNodeMapRange")
	rng.inputs["From Min"].default_value = 0.4
	rng.inputs["From Max"].default_value = 1.3
	nt.links.new(sep.outputs["Z"], rng.inputs["Value"])
	col = nt.nodes.new("ShaderNodeMix")
	col.data_type = "RGBA"
	col.inputs[6].default_value = mud
	col.inputs[7].default_value = dust
	nt.links.new(rng.outputs["Result"], col.inputs["Factor"])
	inv = nt.nodes.new("ShaderNodeMath")
	inv.operation = "SUBTRACT"
	inv.inputs[0].default_value = 1.0
	nt.links.new(ca.outputs["Alpha"], inv.inputs[1])
	k = nt.nodes.new("ShaderNodeMath")
	k.operation = "MULTIPLY"
	k.inputs[1].default_value = PREVIEW_STRENGTH
	nt.links.new(inv.outputs[0], k.inputs[0])
	out = nt.nodes.new("ShaderNodeMix")
	out.data_type = "RGBA"
	nt.links.new(k.outputs[0], out.inputs["Factor"])
	nt.links.new(src_out, out.inputs[6])
	nt.links.new(col.outputs[2], out.inputs[7])
	nt.links.new(out.outputs[2], bsdf.inputs["Base Color"])


# Recommended in-game light (Godot 4.7 Forward+), see design/models/pz4g/README.md "Lighting". Godot DirectionalLight3D
# rotation_degrees (pitch, yaw, 0) and light_energy; ambient from the ProceduralSkyMaterial of game/duel/duel.tscn.
# Blender equivalents: sun strength = pi * Godot energy (Godot drops the 1/pi of a Lambert diffuse), world strength =
# Godot ambient energy with the sky colours as the background (Cycles gives the sky occlusion SSAO approximates).
INGAME = {"sun_pitch_deg": -48.0, "sun_yaw_deg": -75.0, "sun_energy": 1.6, "sun_angle_deg": 1.5, "ambient_energy": 0.6,
		  "sky_top": (0.35, 0.5, 0.7), "sky_horizon": (0.7, 0.75, 0.8), "ground_bottom": (0.35, 0.4, 0.3)}
# Approval renders: key sun given relative to the camera (azimuth offset towards the tank's front for 3/4 front views),
# sky fill, AO from Cycles' own occlusion.
APPROVAL = {"elev_deg": 40.0, "energy": 3.6, "angle_deg": 2.0, "sky_strength": 0.42}


def godot_sun_dir(pitch_deg, yaw_deg):
	"""Direction the light travels, Blender axes, for a Godot light at rotation_degrees (pitch, yaw, 0)."""
	p, y = math.radians(pitch_deg), math.radians(yaw_deg)
	g = Euler((p, y, 0), "ZXY").to_matrix() @ Vector((0, 0, -1))
	return Vector((g.x, -g.z, g.y))


def sky_gradient(w, top, horizon, bottom, strength):
	"""Vertical sky gradient like Godot's ProceduralSkyMaterial (colours sRGB): bottom below the horizon."""
	nt = w.node_tree
	bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
	tc = nt.nodes.new("ShaderNodeTexCoord")
	sep = nt.nodes.new("ShaderNodeSeparateXYZ")
	nt.links.new(tc.outputs["Generated"], sep.inputs[0])
	ramp = nt.nodes.new("ShaderNodeValToRGB")
	mr = nt.nodes.new("ShaderNodeMapRange")
	mr.inputs["From Min"].default_value = -1.0
	mr.inputs["From Max"].default_value = 1.0
	nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
	nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
	el = ramp.color_ramp.elements
	el[0].position, el[0].color = 0.40, srgb_to_lin(bottom) + [1]
	el[1].position, el[1].color = 1.0, srgb_to_lin(top) + [1]
	e = el.new(0.5)
	e.color = srgb_to_lin(horizon) + [1]
	nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
	bg.inputs["Strength"].default_value = strength


def add_sun(d, energy, angle_deg):
	sun_data = bpy.data.lights.new("sun", "SUN")
	sun_data.energy = energy
	sun_data.angle = math.radians(angle_deg)
	sun = bpy.data.objects.new("sun", sun_data)
	S.collection.objects.link(sun)
	sun.rotation_euler = Vector(d).to_track_quat("-Z", "Y").to_euler()
	return sun


def key_azimuth(eye, rear=False, off=22.0):
	"""Approval key: `off` degrees from the camera azimuth, turned away from the tank end the camera sees (front or
	rear), so the long side and the roof take the light and the front / rear plates sit a step darker."""
	eye_az = math.degrees(math.atan2(eye[1], eye[0])) % 360
	d = ((270.0 if rear else 90.0) - eye_az + 540) % 360 - 180
	return eye_az - math.copysign(off, d)


def world_light(kind="game", key_azimuth_deg=None):
	"""kind: game (current data/view/world.json light), ingame (recommended in-game light, INGAME), approval (key sun
	from key_azimuth_deg (direction towards the sun, deg CCW from +X, Blender) at APPROVAL elevation, sky fill),
	studio (flat grey)."""
	w = bpy.data.worlds.new("w") if not S.world else S.world
	S.world = w
	w.use_nodes = True
	for n in list(w.node_tree.nodes):
		if n.type not in ("BACKGROUND", "OUTPUT_WORLD"):
			w.node_tree.nodes.remove(n)
	bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
	if kind == "ingame":
		g = INGAME
		sky_gradient(w, g["sky_top"], g["sky_horizon"], g["ground_bottom"], g["ambient_energy"])
		return add_sun(godot_sun_dir(g["sun_pitch_deg"], g["sun_yaw_deg"]), math.pi * g["sun_energy"], g["sun_angle_deg"])
	if kind == "approval":
		a = APPROVAL
		sky_gradient(w, INGAME["sky_top"], INGAME["sky_horizon"], INGAME["ground_bottom"], a["sky_strength"])
		az, el = math.radians(key_azimuth_deg if key_azimuth_deg is not None else 120.0), math.radians(a["elev_deg"])
		to_sun = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)))
		return add_sun(-to_sun, a["energy"], a["angle_deg"])
	if kind == "studio":
		bg.inputs["Color"].default_value = (0.9, 0.9, 0.9, 1)
		bg.inputs["Strength"].default_value = 1.0
	else:
		bg.inputs["Color"].default_value = (0.42, 0.52, 0.68, 1)
		bg.inputs["Strength"].default_value = 0.9
	wl = json.load(open(rp("data/view/world.json")))["light"]
	# Godot: light shines along its -Z after rotation (pitch, yaw); convert to Blender axes (x, -z, y)
	p, y = math.radians(wl["sun_pitch_deg"]), math.radians(wl["sun_yaw_deg"])
	g = Euler((p, y, 0), "ZXY").to_matrix() @ Vector((0, 0, -1))
	d = Vector((g.x, -g.z, g.y))
	sun_data = bpy.data.lights.new("sun", "SUN")
	sun_data.energy = 4.2
	sun_data.angle = math.radians(3)
	sun = bpy.data.objects.new("sun", sun_data)
	S.collection.objects.link(sun)
	sun.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
	return sun


def ground():
	g = json.load(open(rp("data/view/world.json")))["ground"]
	bpy.ops.mesh.primitive_plane_add(size=600, location=(0, 0, 0))
	pl = bpy.context.active_object
	pl.name = "ground"
	mat = bpy.data.materials.new("ground")
	mat.use_nodes = True
	nt = mat.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Roughness"].default_value = 0.95
	tc = nt.nodes.new("ShaderNodeTexCoord")
	sep = nt.nodes.new("ShaderNodeSeparateXYZ")
	nt.links.new(tc.outputs["Object"], sep.inputs[0])
	cell = float(g["cell_m"])

	def line(axis):
		m1 = nt.nodes.new("ShaderNodeMath"); m1.operation = "WRAP"
		m1.inputs[1].default_value = 0.0; m1.inputs[2].default_value = cell
		nt.links.new(sep.outputs[axis], m1.inputs[0])
		m2 = nt.nodes.new("ShaderNodeMath"); m2.operation = "LESS_THAN"; m2.inputs[1].default_value = 0.18
		nt.links.new(m1.outputs[0], m2.inputs[0])
		return m2

	lx, ly = line(0), line(1)
	mx = nt.nodes.new("ShaderNodeMath"); mx.operation = "MAXIMUM"
	nt.links.new(lx.outputs[0], mx.inputs[0]); nt.links.new(ly.outputs[0], mx.inputs[1])
	mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
	mix.inputs[6].default_value = srgb_to_lin(g["color"][:3]) + [1]
	mix.inputs[7].default_value = srgb_to_lin(g["grid_color"][:3]) + [1]
	nt.links.new(mx.outputs[0], mix.inputs["Factor"])
	nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
	pl.data.materials.append(mat)
	return pl


def camera(name="cam"):
	cd = bpy.data.cameras.new(name)
	cam = bpy.data.objects.new(name, cd)
	S.collection.objects.link(cam)
	S.camera = cam
	return cam


def look_at(cam, eye, target):
	cam.location = eye
	cam.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()


def render(path, w, h, border=None):
	S.render.resolution_x, S.render.resolution_y = w, h
	S.render.resolution_percentage = 100
	if border:
		S.render.use_border = True
		S.render.use_crop_to_border = True
		S.render.border_min_x, S.render.border_max_x, S.render.border_min_y, S.render.border_max_y = border
	else:
		S.render.use_border = False
	S.render.filepath = path
	bpy.ops.render.render(write_still=True)
	print("RENDERED", path)


def pose(obs, yaw=0.0, turret=0.0, elev=0.0):
	obs["Hull"].rotation_euler = (0, 0, math.radians(yaw))
	obs["Turret"].rotation_euler = (0, 0, math.radians(turret))
	obs["Gun"].rotation_euler = (math.radians(elev), 0, 0)
	bpy.context.view_layer.update()


def tank_px(cam, obs, w, h):
	"""Screen points of the tank: hull ends + muzzle, and the bbox of all mesh corners."""
	S.render.resolution_x, S.render.resolution_y = w, h
	pts = []
	for o in obs.values():
		if o.type == "MESH":
			for c in o.bound_box:
				pts.append(o.matrix_world @ Vector(c))
	px = [world_to_camera_view(S, cam, p) for p in pts]
	xs = [p.x * w for p in px]
	ys = [(1 - p.y) * h for p in px]
	hull = obs["Hull"]
	ends = [world_to_camera_view(S, cam, hull.matrix_world @ Vector(v)) for v in ((0, 2.96, 0.9), (0, -2.96, 0.9))]
	length = math.hypot((ends[0].x - ends[1].x) * w, (ends[0].y - ends[1].y) * h)
	return (min(xs), min(ys), max(xs), max(ys)), length


def fit_distance(rect, focus_h, pitch_deg, v_fov_deg, aspect):
	"""Port of CameraMath.fit_distance (game/view/camera_math.gd): camera distance at which the world rectangle
	rect = (east-west, north-south m) just fits a screen of aspect (width / height)."""
	p = math.radians(pitch_deg)
	tan_v = math.tan(math.radians(v_fov_deg) * 0.5)
	tan_h = tan_v * aspect
	fwd, up = (0.0, -math.sin(p), -math.cos(p)), (0.0, math.cos(p), -math.sin(p))
	best = 0.0
	for sx in (-1.0, 1.0):
		for sz in (-1.0, 1.0):
			rel = (sx * rect[0] * 0.5, -focus_h, sz * rect[1] * 0.5)
			c = sum(a * b for a, b in zip(rel, fwd))
			best = max(best, abs(rel[0]) / tan_h - c, abs(sum(a * b for a, b in zip(rel, up))) / tan_v - c)
	return best


def game_rect(sight_m=None, zoom=None, preset=None, mode="match"):
	"""The follow camera's world rectangle (m) as the game builds it (CameraRig + CameraMath): the range preset
	(data/rules/ranges.json, default = the mode's default preset), its camera_fit rule (default rectangle from the
	sight, ADR 0043: CameraMath.rects_from_sight) or the fixed zoom_rects_m, at zoom position zoom (default
	follow.zoom_default; geometric interpolation as CameraMath.zoom_rect). sight_m: the tank's own vision_m, else
	rules/sim.json vision.default_m; scaled by the preset's sight_mult like the match build does."""
	c = json.load(open(rp("data/view/camera.json")))["follow"]
	ranges = json.load(open(rp("data/rules/ranges.json")))
	pr = ranges["presets"][preset or ranges["defaults"][mode]]
	if sight_m is None:
		sight_m = json.load(open(rp("data/rules/sim.json")))["vision"]["default_m"]
	sight_m *= pr["sight_mult"]
	zr = c["zoom_rects_m"]
	close, default, far = zr["close"], zr["default"], zr["far"]
	if pr.get("camera_fit") and "default_from_sight" in c:
		rule = c["default_from_sight"]
		h = 2.0 * (sight_m * rule["fit_frac"] + rule["margin_m"])
		d = (h * default[0] / default[1], h)
		close = (min(close[0], d[0] * rule["close_max_frac"]), min(close[1], d[1] * rule["close_max_frac"]))
		default, far = d, (d[0] * rule["far_mult"], d[1] * rule["far_mult"])
	u = min(max(c["zoom_default"] if zoom is None else zoom, 0.0), 1.0)
	mid = c["zoom_default"]
	a, b, t = (close, default, u / mid if mid > 0 else 1.0) if u <= mid else (default, far, (u - mid) / (1.0 - mid) if mid < 1 else 0.0)
	return (a[0] * (b[0] / a[0]) ** t, a[1] * (b[1] / a[1]) ** t)


def game_distance_m(sight_m=None, zoom=None, aspect=16.0 / 9.0):
	"""Follow-camera distance (m) the game uses at that zoom on a screen of aspect, all from data (B328)."""
	c = json.load(open(rp("data/view/camera.json")))["follow"]
	return fit_distance(game_rect(sight_m, zoom), c["focus_height_m"], c["pitch_deg"], c["fov_deg"], aspect)


def tank_sight_m():
	"""vision_m of the --data tank file, None (= the rules default) without one."""
	if A is None or not getattr(A, "data", None):
		return None
	return json.load(open(rp(A.data))).get("vision_m")


def game_cam(cam, focus=None, aspect=1920 / 1080, zoom=None):
	"""The follow camera from data: pitch, vertical fov, focus height, clip from data/view/camera.json; the
	distance fitted like the game (game_distance_m) for a 16:9 render (B328: no fixed distance)."""
	c = json.load(open(rp("data/view/camera.json")))["follow"]
	pitch = math.radians(c["pitch_deg"])
	dist = game_distance_m(tank_sight_m(), zoom if zoom is not None else getattr(A, "zoom", None), aspect)
	print("GAMECAM distance %.1f m (pitch %g, fov %g, rect %.1f x %.1f m)" % ((dist, c["pitch_deg"], c["fov_deg"])
		  + tuple(game_rect(tank_sight_m(), zoom if zoom is not None else getattr(A, "zoom", None)))))
	focus = Vector((0, 0, c["focus_height_m"])) if focus is None else Vector(focus)
	eye = focus + Vector((0, -math.cos(pitch), math.sin(pitch))) * dist
	look_at(cam, eye, focus)
	cam.data.sensor_fit = "VERTICAL"
	cam.data.angle_y = math.radians(c["fov_deg"])
	cam.data.clip_start = c["near_m"]
	cam.data.clip_end = c["far_m"]


def crop_border(bb, cw, ch, w=1920, h=1080):
	cx, cy = (bb[0] + bb[2]) / 2, (bb[1] + bb[3]) / 2
	x0 = int(round(cx - cw / 2)); y0 = int(round(cy - ch / 2))
	return (x0 / w, (x0 + cw) / w, 1 - (y0 + ch) / h, 1 - y0 / h)


def load_px(path):
	img = bpy.data.images.load(path)
	w, h = img.size
	a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, :3]
	bpy.data.images.remove(img)
	return a


def fit(a, h, w):
	out = np.zeros((h, w, 3), dtype=np.float32)
	hh, ww = min(h, a.shape[0]), min(w, a.shape[1])
	out[:hh, :ww] = a[:hh, :ww]
	if hh < h:
		out[hh:, :ww] = a[hh - 1:hh, :ww]
	if ww < w:
		out[:, ww:] = out[:, ww - 1:ww]
	return out


def save_px(arr, path):
	h, w, _ = arr.shape
	img = bpy.data.images.new("tmp_out", w, h, alpha=False)
	rgba = np.ones((h, w, 4), dtype=np.float32)
	rgba[..., :3] = arr[::-1]
	img.pixels.foreach_set(rgba.ravel())
	img.filepath_raw = path
	img.file_format = "PNG"
	img.save()
	bpy.data.images.remove(img)
	print("SAVED", path)


def main():
	global A
	A = args_()
	os.makedirs(A.out, exist_ok=True)
	setup_render()
	obs = import_tank()
	views = A.views.split(",")
	out = lambda v: os.path.join(A.out, "%s_%s.png" % (A.tag, v))

	if "game" in views or "gametile" in views:
		world_light(A.light)
		gnd = ground()
		cam = camera()
		game_cam(cam)
		pose(obs, A.yaw, A.turret, 0)
		bb, ln = tank_px(cam, obs, 1920, 1080)
		print("GAMEVIEW tank hull length %.1f px, bbox %.0fx%.0f px" % (ln, bb[2] - bb[0], bb[3] - bb[1]))
		if "game" in views:
			render(out("game_a"), 1920, 1080, crop_border(bb, 800, 600))
			tiles = [render_tile(obs, cam, out("game_b"), 150, 40, 400, 300), render_tile(obs, cam, out("game_c"), 80, -60, 400, 300)]
			a = fit(load_px(out("game_a")), 600, 800)
			b, c = fit(load_px(out("game_b")), 300, 400), fit(load_px(out("game_c")), 300, 400)
			comp = np.concatenate([a, np.concatenate([b, c], axis=0)], axis=1)
			save_px(comp, out("game_view"))
		else:
			render(out("gametile"), 1920, 1080, crop_border(bb, 600, 450))
		bpy.data.objects.remove(gnd)
		S.world = None
		for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA")]:
			bpy.data.objects.remove(o)

	if "front34" in views or "rear34" in views or "shade" in views:
		gnd = ground()
		cam = camera()
		cam.data.lens = 50
		pose(obs, 0, 0, 0)

		def key(eye, rear=False):
			for o in [o for o in bpy.data.objects if o.type == "LIGHT"]:
				bpy.data.objects.remove(o)
			world_light("approval", key_azimuth(eye, rear))
		if "front34" in views:
			key((-11.0, 13.0), False)
			pose(obs, 0, -12, 4)
			look_at(cam, Vector((-11.0, 13.0, 6.5)), Vector((0, 0.6, 1.1)))
			render(out("front34"), 1200, 800)
		if "rear34" in views:
			key((10.0, -13.0), True)
			pose(obs, 0, 20, 0)
			look_at(cam, Vector((10.0, -13.0, 6.8)), Vector((0, -0.4, 1.1)))
			render(out("rear34"), 1200, 800)
		if "shade" in views:
			key((-6.5, 7.6), False)
			pose(obs, 0, -12, 4)
			look_at(cam, Vector((-6.5, 7.6, 4.0)), Vector((0, 0.9, 1.3)))
			render(out("shade"), 640, 420)
		bpy.data.objects.remove(gnd)
		for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA")]:
			bpy.data.objects.remove(o)

	if "poses" in views:
		world_light("approval", 160.0)
		gnd = ground()
		cam = camera()
		cam.data.lens = 50
		paths = []
		for i, (tr, el, eye) in enumerate(((90, 20, (-13, 6, 5)), (180, -8, (12, 8, 5)), (-90, -8, (-12, -8, 6)), (0, 20, (13, 3, 3)))):
			pose(obs, 0, tr, el)
			look_at(cam, Vector(eye), Vector((0, 0, 1.2)))
			p = out("pose%d" % i)
			render(p, 600, 400)
			paths.append(p)
		im = [fit(load_px(p), 400, 600) for p in paths]
		save_px(np.concatenate([np.concatenate(im[:2], axis=1), np.concatenate(im[2:], axis=1)], axis=0), out("poses"))
		bpy.data.objects.remove(gnd)
		for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA")]:
			bpy.data.objects.remove(o)

	if "side" in views:
		side_view(obs, out("side_proportion"))
	if "top" in views:
		world_light("studio")
		cam = camera()
		cam.data.type = "ORTHO"
		cam.data.ortho_scale = 9.5
		pose(obs, 0, 0, 0)
		look_at(cam, Vector((0, 0.5, 30)), Vector((0, 0.5, 0)))
		render(out("top"), 900, 1000)
		for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA")]:
			bpy.data.objects.remove(o)
	if "wire" in views:
		wire_view(obs, out("wireframe"))


def render_tile(obs, cam, path, yaw, turret, cw, ch):
	pose(obs, yaw, turret, 0)
	bb, ln = tank_px(cam, obs, 1920, 1080)
	print("GAMEVIEW yaw %d hull length %.1f px" % (yaw, ln))
	render(path, 1920, 1080, crop_border(bb, cw, ch))
	return path


def emissive(name, rgb):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	for n in list(nt.nodes):
		if n.type != "OUTPUT_MATERIAL":
			nt.nodes.remove(n)
	e = nt.nodes.new("ShaderNodeEmission")
	e.inputs["Color"].default_value = list(rgb) + [1]
	e.inputs["Strength"].default_value = 1.0
	out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
	nt.links.new(e.outputs[0], out.inputs["Surface"])
	return m


def side_view(obs, path):
	"""Orthographic right-side view (front to the right) with the real-dimension outline from the data file."""
	world_light("studio")
	pose(obs, 0, 0, 0)
	cam = camera()
	cam.data.type = "ORTHO"
	cam.data.ortho_scale = 9.6
	look_at(cam, Vector((30, 0.55, 1.6)), Vector((0, 0.55, 1.6)))
	d = json.load(open(rp(A.data))) if A.data else None
	red = emissive("line_red", (0.85, 0.05, 0.05))
	blue = emissive("line_blue", (0.05, 0.25, 0.9))
	extra = []

	def seg(a, b, mat, w=0.018):
		a, b = Vector((2.5, a[0], a[1])), Vector((2.5, b[0], b[1]))
		c = (a + b) / 2
		ln = (b - a).length
		bpy.ops.mesh.primitive_cube_add(size=1, location=c)
		o = bpy.context.active_object
		o.scale = (0.001, max(ln, w) if abs(b.y - a.y) > 1e-6 else w, max(ln, w) if abs(b.z - a.z) > 1e-6 else w)
		o.data.materials.append(mat)
		extra.append(o)

	def label(txt, y, z, mat, size=0.17):
		cu = bpy.data.curves.new("t", "FONT")
		cu.body = txt
		cu.size = size
		o = bpy.data.objects.new("t", cu)
		S.collection.objects.link(o)
		o.location = (2.6, y, z)
		o.rotation_euler = (math.radians(90), 0, math.radians(90))
		o.data.materials.append(mat)
		extra.append(o)

	if d:
		dm = d["historical"]["dimensions_m"]
		sh = d["shape"]
		L = dm["hull_length"]
		H = dm["height_overall_cupola"]
		roof = sh["hull"]["height_m"]
		gun = dm["length_gun_forward"]
		mz = sh["muzzle"]["height_m"]
		pv = sh["turret"]["pivot_offset_m"]
		tl, th = sh["turret"]["length_m"], sh["turret"]["height_m"]
		r0, f0 = -L / 2, L / 2
		seg((r0, 0), (f0, 0), red); seg((r0, 0), (r0, roof), red); seg((f0, 0), (f0, roof), red)
		seg((r0, roof), (f0, roof), red)
		seg((r0 - 0.3, H), (f0, H), red)
		seg((pv - tl / 2, roof + th), (pv + tl / 2, roof + th), blue)
		seg((pv - tl / 2, roof), (pv - tl / 2, roof + th), blue); seg((pv + tl / 2, roof), (pv + tl / 2, roof + th), blue)
		seg((pv, mz), (r0 + gun, mz), blue, 0.01)
		seg((r0 + gun, mz - 0.25), (r0 + gun, mz + 0.25), red)
		seg((pv, roof - 0.12), (pv, roof + 0.12), blue)
		label("hull %.2f m, roof %.2f" % (L, roof), -1.2, 0.08, red)
		label("overall %.2f (cupola)" % H, r0 - 0.3, H + 0.06, red)
		label("muzzle: %.2f m from hull rear, h %.2f" % (gun, mz), 1.2, mz + 0.30, red)
		label("data turret box %.1f x %.1f, pivot +%.2f" % (tl, th, pv), -1.6, roof + th + 0.45, blue, 0.15)
	render(path, 1600, 820)
	for o in extra:
		bpy.data.objects.remove(o)
	for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA")]:
		bpy.data.objects.remove(o)


def wire_view(obs, path):
	world_light("studio")
	white = bpy.data.materials.new("flatwhite")
	white.use_nodes = True
	b = next(n for n in white.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1)
	black = emissive("wire", (0.02, 0.02, 0.02))
	pose(obs, 0, -20, 0)
	for o in [o for o in obs.values() if o.type == "MESH"]:
		o.data.materials.clear()
		o.data.materials.append(white)
		w = o.copy()
		w.data = o.data.copy()
		w.data.materials.clear()
		w.data.materials.append(black)
		S.collection.objects.link(w)
		w.parent = o.parent
		w.matrix_world = o.matrix_world
		w.modifiers.clear()
		w.modifiers.new("tri", "TRIANGULATE")
		wm = w.modifiers.new("wire", "WIREFRAME")
		wm.thickness = 0.007
		wm.use_even_offset = False
		wm.use_replace = True
	cam = camera()
	cam.data.lens = 50
	look_at(cam, Vector((-9.5, 11.5, 7.5)), Vector((0, 0.5, 1.0)))
	render(path, 1400, 900)


if __name__ == "__main__":
	main()
