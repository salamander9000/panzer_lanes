"""Review renders of the shipped town glbs with their baked atlases (Cycles; the tank approval / in-game light and the
data-driven follow camera of assets/source/tanks/render_views.py, the village houses' render helpers, read-only).

	blender -b --factory-startup -P assets/source/world/town/render_town.py -- --out <dir> \\
		[--ids vt_church] [--views q34,back,game,pair,top,front,roofless,lineup,square] [--samples 32] [--device CUDA]

Per asset <id> (PNG <out>/<id>_<view>.png):
  q34 / back   3/4 front-left / rear-right from 30 deg, approval light, pz4g beside it for scale (q34 also for the broken
               glbs)
  game         the follow camera (pitch, FOV, default-zoom distance from data), in-game light, 2560x1440 frame cropped
               around the asset at native pixels (also the broken glbs)
  pair         game camera: intact | broken_xn | broken_xp side by side; <id>_pair.json = projected remnant / drive outlines
  top / front  ortho Workbench silhouettes at 40 px/m for the footprint overlay (top also for the broken glbs)
  roofless     3/4 of the intact glb with its roof_* nodes hidden (what the destruction animation uncovers: shell, trusses)
lineup: lineup_game.png / lineup_q34.png = the town buildings beside vk_inn_landmark, vk_house_halftimber, vk_barn_stone and
a pz4g; square: square_game.png / square_top.png = a small market square laid out with the kit (top-down game camera).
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
sys.path.insert(0, os.path.join(REPO, "assets", "source", "world", "village", "houses"))
import render_houses as RH  # noqa: E402
import render_views as rv  # noqa: E402

S = bpy.context.scene
MODELS = os.path.join(REPO, "assets", "models", "world", "town")
VILLAGE = os.path.join(REPO, "assets", "models", "world", "village")
TEXDIRS = {
	"world_town_church": os.path.join(REPO, "assets", "textures", "world", "town", "church"),
	"world_town_buildings": os.path.join(REPO, "assets", "textures", "world", "town", "buildings"),
	"world_town_props": os.path.join(REPO, "assets", "textures", "world", "town", "props"),
	"world_village_houses": os.path.join(REPO, "assets", "textures", "world", "village", "houses"),
	"world_village_farm": os.path.join(REPO, "assets", "textures", "world", "village", "farm"),
	"world_village_yard": os.path.join(REPO, "assets", "textures", "world", "village", "yard"),
}
GW, GH = RH.GW, RH.GH


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", required=True)
	p.add_argument("--ids", default="")
	p.add_argument("--views", default="q34,back,game,pair,top,front,roofless,lineup,square")
	p.add_argument("--samples", type=int, default=32)
	p.add_argument("--device", default="CUDA")
	return p.parse_args(argv)


def specs():
	out = {}
	for part in ("church", "buildings", "props"):
		d = json.load(open(os.path.join(HERE, "specs", part + ".json")))
		for k, v in d["props"].items():
			if not k.startswith("_"):
				out[k] = v
	return out


def place(aid, at, yaw=0.0, hide=()):
	path = os.path.join(VILLAGE if aid.startswith("vk_") else MODELS, aid + ".glb")
	obs = RH.load_glb(path)
	root = next(o for o in obs if o.parent is None)
	root.location = at
	root.rotation_mode = "XYZ"
	root.rotation_euler = (0, 0, math.radians(yaw))
	for o in obs:
		if o.type == "MESH":
			if any(o.name.split(".")[0].startswith(h) for h in hide):
				o.hide_render = True
			for slot in o.material_slots:
				mat = slot.material
				if mat and not mat.get("baked"):
					base = mat.name.split(".")[0]
					RH.PREFIX = base
					RH.baked_material(mat, TEXDIRS[base])
					mat["baked"] = True
	return obs


def breakable(p):
	return "rd" in p or "rd_xn" in p


def rd_of(p, side):
	return p.get("rd_" + side, p.get("rd")), p.get("rh_" + side, p.get("rh"))


def game_view(path, fx, fy, cw=520, ch=380):
	rv.world_light("ingame")
	return RH.game_crop(path, 2.0, 0.0, cw, ch)


def main():
	A = args_()
	rv.A = SimpleNamespace(samples=A.samples, device=A.device)
	rv.setup_render()
	os.makedirs(A.out, exist_ok=True)
	SP = specs()
	ids = [k for k in SP if not A.ids or k in A.ids.split(",")]
	views = A.views.split(",")
	for pid in ids:
		p = SP[pid]
		fx, fy = p["footprint_m"]
		H = p["height_m"]
		brk = breakable(p)
		small = fx < 5
		kinds = [pid] + ([pid + "_broken_xn", pid + "_broken_xp"] if brk else [])
		for view in views:
			if view in ("q34", "back"):
				for aid in (kinds if view == "q34" else [pid]):
					RH.reset()
					RH.ground()
					place(aid, (0, 0, 0))
					if small:
						rv.world_light("approval", -60)
						cam = rv.camera()
						cam.data.lens = 50
						az = -125 if view == "q34" else 55
						e, a = math.radians(28), math.radians(az)
						tgt = Vector((0, 0, H * 0.4))
						eye = tgt + Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))) * (max(fx, H) * 2.6 + 1.5)
						rv.world_light("approval", rv.key_azimuth(eye))
						rv.look_at(cam, eye, tgt)
						rv.render(os.path.join(A.out, "%s_%s.png" % (aid, view)), 1200, 900)
					else:
						RH.q34(os.path.join(A.out, "%s_%s.png" % (aid, view)), fx, fy, max(H * 0.75, 9.0) if H > 14 else H,
							   rear=(view == "back"), wide=1.0)
			elif view == "roofless" and brk:
				RH.reset()
				RH.ground()
				place(pid, (0, 0, 0), hide=("roof",))
				RH.q34(os.path.join(A.out, "%s_roofless.png" % pid), fx, fy, H if H < 14 else 12.0)
			elif view == "game":
				for aid in kinds[:2] if brk else kinds:
					RH.reset()
					RH.ground()
					place(aid, (0, 0, 0))
					if pid != "vt_dozer_blade":
						RH.place_tank((fx / 2 + 4.0, -fy / 2 + 1.5, 0), 30)
					rv.world_light("ingame")
					cw = int(min(GW, max(360, (fx + 14) * 2560 / 150 * 1.25)))
					ch = int(min(GH, max(280, (fy + H * 0.6 + 8) * 2560 / 150 * 1.1)))
					RH.game_crop(os.path.join(A.out, "%s_game.png" % aid), 2.0, 0.0, cw, ch)
			elif view == "rear" and brk:
				RH.reset()
				RH.ground()
				place(pid, (0, 0, 0), yaw=180.0)
				rv.world_light("ingame")
				cw = int(min(GW, max(360, (fx + 14) * 2560 / 150 * 1.25)))
				RH.game_crop(os.path.join(A.out, "%s_game_rear.png" % pid), 2.0, 0.0, cw, 380)
			elif view in ("top", "front"):
				for aid in (kinds if view == "top" else [pid]):
					RH.reset()
					place(aid, (0, 0, 0))
					RH.silhouette(os.path.join(A.out, "%s_%s.png" % (aid, view)), fx, fy, H, view)
			elif view == "pair" and brk:
				RH.reset()
				RH.ground()
				gap = 4.0
				xs = (-(fx + gap), 0.0, fx + gap)
				for x, aid in zip(xs, kinds):
					place(aid, (x, 0, 0))
				RH.place_tank((xs[2] + fx / 2 + 4.0, -fy / 2 + 1.0, 0), 30)
				rv.world_light("ingame")
				cw = int(min(GW, (3 * fx + 2 * gap + 16) * 2560 / 150 * 1.05))
				ch = int(min(GH, (fy + 10 + (12 if H > 14 else 0)) * 2560 / 150 * 1.3))
				cam, x0, y0 = RH.game_crop(os.path.join(A.out, "%s_pair.png" % pid), 2.0, 0.0, cw, ch)
				meta = {"labels": ["intact", "broken_xn (remnant -X)", "broken_xp (remnant +X)"], "label_x": [], "boxes": []}
				for x, side in zip(xs, (None, "xn", "xp")):
					meta["label_x"].append(RH.project(cam, [(x, -fy / 2 - 1.5, 0)], x0, y0)[0])
					if side is None:
						continue
					rd, rh = rd_of(p, side)
					sg = -1 if side == "xn" else 1
					rcx = x + sg * (fx / 2 - 0.15 - rd / 2)
					g0, g1 = RH.box_edges(rcx, 0.0, rd, fy - 0.3, rh)
					dx0 = x + (-fx / 2 + 0.15 + rd if side == "xn" else -fx / 2 + 0.15)
					dx1 = x + (fx / 2 - 0.15 if side == "xn" else fx / 2 - 0.15 - rd)
					d0, _ = RH.box_edges((dx0 + dx1) / 2, 0.0, dx1 - dx0, fy, 0.0)
					f0, _ = RH.box_edges(x, 0.0, fx, fy, 0.0)
					meta["boxes"].append({"remnant_ground": RH.project(cam, g0, x0, y0), "remnant_top": RH.project(cam, g1, x0, y0),
										  "drive": RH.project(cam, d0, x0, y0), "footprint": RH.project(cam, f0, x0, y0),
										  "drive_m": round(dx1 - dx0, 2), "rd": rd, "rh": rh})
				json.dump(meta, open(os.path.join(A.out, "%s_pair.json" % pid), "w"))
	if "lineup" in views and not A.ids:
		RH.reset()
		RH.ground()
		order = ["vk_barn_stone", "vk_house_halftimber", "vk_inn_landmark", "vt_shop_a", "vt_shop_b", "vt_town_hall",
				 "vt_workshop", "vt_church"]
		widths = {"vk_barn_stone": 16.0, "vk_house_halftimber": 11.0, "vk_inn_landmark": 14.0}
		gap = 4.0
		total = sum(widths.get(q, SP.get(q, {}).get("footprint_m", [0])[0]) for q in order) + gap * (len(order) - 1)
		x = -total / 2
		for q in order:
			w = widths.get(q, SP.get(q, {}).get("footprint_m", [0])[0])
			place(q, (x + w / 2, 0, 0))
			x += w + (0.0 if q == "vt_shop_a" else gap)
		RH.place_tank((x + 2.0, -2.0, 0), 20)
		rv.world_light("ingame")
		RH.game_crop(os.path.join(A.out, "lineup_game.png"), 0.0, 0.0, int(min(GW, (total + 10) * 2560 / 150 * 1.05)), 760)
		e, a = math.radians(24), math.radians(-100)
		tgt = Vector((0, 0, 6.0))
		eye = tgt + Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))) * (total * 1.25)
		rv.world_light("approval", rv.key_azimuth(eye))
		cam = rv.camera()
		cam.data.lens = 50
		rv.look_at(cam, eye, tgt)
		rv.render(os.path.join(A.out, "lineup_q34.png"), 2600, 1000)
	if "square" in views and not A.ids:
		RH.reset()
		RH.ground((0.40, 0.40, 0.34))
		# a small square ~36 x 30 m: church on the north side, town hall east, a shop terrace west, workshop behind
		lay = [("vt_church", (0.0, 24.0), 0.0), ("vt_town_hall", (27.0, 2.0), -90.0),
			   ("vt_shop_a", (-24.0, 9.0), 90.0), ("vt_shop_b", (-24.0, 0.0), 90.0), ("vt_shop_a", (-24.0, -9.0), 90.0),
			   ("vt_workshop", (-6.0, -26.0), 180.0), ("vt_fountain", (0.0, 0.0), 0.0),
			   ("vt_market_stall", (-12.0, 10.0), 90.0), ("vt_market_stall", (-12.0, 3.0), 90.0),
			   ("vt_market_stall", (-12.0, -4.0), 90.0), ("vt_bench", (6.0, 13.5), 0.0), ("vt_bench", (14.5, -6.0), 90.0),
			   ("vt_lamp", (-15.5, 15.5), 0.0), ("vt_lamp", (15.5, 15.5), 0.0), ("vt_lamp", (15.5, -15.5), 0.0),
			   ("vt_lamp", (-15.5, -15.5), 0.0)]
		for aid, (x, y), yaw in lay:
			place(aid, (x, y, 0), yaw=yaw)
		RH.place_tank((6.0, -8.0, 0), 35)
		rv.world_light("ingame")
		cam = rv.camera()
		rv.game_cam(cam)
		S.render.resolution_x, S.render.resolution_y = GW, GH
		rv.render(os.path.join(A.out, "square_game.png"), GW, GH)
		cam = RH.cam_ortho((0, 0, 200), (0, 0, 0), 80)
		rv.render(os.path.join(A.out, "square_top.png"), 1600, 1600)


if __name__ == "__main__":
	main()
