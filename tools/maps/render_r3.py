#!/usr/bin/env python3
"""Plan renders of lanes_03 round 3 (task island-town-crushing, 2026-12-15): forests as trees and the central town.

    python3 tools/maps/render_r3.py [--out DIR] [--only 10,11,12]

10_plan_old_vs_new.png  today (origin/main) vs round 3 (forests drawn as the individual trees, the town), one scale, callouts, numbers
11_town_plan.png        the town close-up: streets (cobbles), the market square, buildings with their remnants and drive strips, decor, routes, legend, checks
12_forest_trees_closeup.png  one forest block: the old polygon fill vs the new individual trees (small / large, canopy squares, trunks)
At most 3440 x 1440 px. Reads data/maps/lanes_03.json, the plan sidecar and the numbers beside it. Pillow, own work.
"""

import argparse
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import render_map as rm  # noqa: E402
import render_villages as RV  # noqa: E402
import render_r2 as R2  # noqa: E402
from render_villages import Canvas, SS, fnt, INK  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
WIN = (-450, -230, 450, 230)
TREE_L, TREE_S = (46, 112, 52, 255), (126, 178, 84, 255)
HOUSE_COL = (178, 130, 112, 255)


def draw_trees(cv, m, canopy=False, simple=False):
	"""Trees of the round-3 map: canopy squares (translucent), trunks. Large dark green, small light green."""
	ov = None
	if canopy:
		ov = Image.new("RGBA", cv.im.size, (0, 0, 0, 0))
		od = ImageDraw.Draw(ov)
	for o in m["obstacles"]:
		if o.get("look") != "tree" or o["kind"] != "box":
			continue
		x, z = o["center"]
		if not (cv.win[0] - 6 <= x <= cv.win[2] + 6 and cv.win[1] - 6 <= z <= cv.win[3] + 6):
			continue
		br = o.get("breakable", {})
		big = br.get("crush") == "tree_large"
		if ov is not None:
			h = br.get("canopy_m", 4.0) / 2.0
			col = (60, 140, 70, 70) if big else (140, 200, 90, 80)
			od.rectangle((cv.P(x - h, z - h), cv.P(x + h, z + h)), fill=col, outline=(40, 100, 50, 150))
		r = (o["size"][0] / 2.0) * (1.0 if cv.sc >= 6 else 1.6)
		if simple:
			r = 0.9 if big else 0.6
		cv.circle(x, z, max(r, 0.4), TREE_L if big else TREE_S, (20, 60, 30, 255), 1)
	if ov is not None:
		cv.im = Image.alpha_composite(cv.im, ov)
		cv.d = ImageDraw.Draw(cv.im)


def draw_world(cv, m, trees=True):
	"""Ground, lanes, non-tree obstacles (RV.draw_map draws forest polygons and tree boxes; round-3 maps have no forest polygon)."""
	m2 = dict(m)
	m2["obstacles"] = [o for o in m["obstacles"] if o.get("look") != "tree"]
	RV.draw_map(cv, m2)
	if trees:
		draw_trees(cv, m, canopy=cv.sc >= 4, simple=cv.sc < 3)


def stats(m):
	import collections
	c = collections.Counter()
	for o in m["obstacles"]:
		br = o.get("breakable") or {}
		if o.get("look") == "tree":
			c["trees: " + br.get("crush", "tree (old 2 x 2 m box)" if o.get("kind") == "box" else "")] += 1
		elif o.get("look") == "forest":
			c["forest polygon parts"] += 1
		elif o.get("look") in ("house", "barn"):
			c["houses / barns"] += 1
		elif o.get("look") == "wall":
			c["wall spans"] += 1
		elif o.get("look") == "fence":
			c["fences"] += 1
	c["obstacles (all)"] = len(m["obstacles"])
	c["ground decals"] = len(m["ground"])
	return c


def render_compare(old, new, side, nums, out):
	sc = 1.85
	pw = int(900 * sc)
	gap = 30
	W = pw * 2 + gap + 60
	H = 1330
	big = Canvas((0, 0, 1, 1), 1.0)
	big.im = Image.new("RGBA", (W * SS, H * SS), (236, 238, 224, 255))
	big.d = ImageDraw.Draw(big.im)
	for k, (m, name) in enumerate(((old, "today (origin/main): forests are polygons, trees 2 x 2 m boxes"), (new, "round 3: every forest tree is an obstacle (trunk + canopy), a town in the centre"))):
		cv = Canvas(WIN, sc)
		if k == 0:
			RV.draw_map(cv, m)
		else:
			draw_world(cv, m)
			for bf in m.get("backdrop_forests", []):
				cv.poly([tuple(p) for p in bf["points"]], (120, 150, 100, 90), (70, 100, 60, 200), 1)
		RV.draw_ruins(cv, m)
		if k == 1:
			R2.draw_net(cv, side, corridors=False)
			cv.text(0, -90, "market town + square (11_town_plan)", size=12, bold=True, fill=(120, 40, 30))
			cv.text(-300, -218, "forest: individual trees (small light, large dark)", size=11, bold=True, fill=(20, 90, 30))
			cv.text(0, 226, "backdrop forest strips beyond the bounds (view only)", size=10, bold=True, fill=(60, 90, 50))
		else:
			cv.text(0, -100, "centre: cover masses, fields", size=11, bold=True, fill=(170, 30, 20))
		cv.d.rectangle((cv.P(*WIN[:2]), cv.P(*WIN[2:])), outline=(90, 100, 80, 255), width=2 * SS)
		img = cv.im.convert("RGBA")
		x0 = 30 + k * (pw + gap)
		big.im.paste(img, (int(x0 * SS), 100 * SS))
		big.d.text((x0 * SS, 64 * SS), name, font=fnt(18, True), fill=INK)
	big.d.text((30 * SS, 14 * SS), "lanes_03: today vs round 3 (crushing, forests as trees, central town)", font=fnt(24, True), fill=INK)
	y = 100 + int(460 * sc) + 14
	co, cn = stats(old), stats(new)
	big.d.text((30 * SS, y * SS), "Obstacles today -> round 3", font=fnt(14, True), fill=(40, 90, 40))
	yy = y + 24
	for kname in sorted(set(co) | set(cn)):
		big.d.text((30 * SS, yy * SS), kname, font=fnt(12), fill=INK)
		big.d.text((430 * SS, yy * SS), "%d" % co[kname], font=fnt(12), fill=(170, 30, 20))
		big.d.text((500 * SS, yy * SS), "%d" % cn[kname], font=fnt(12, True), fill=(20, 90, 30))
		yy += 16
	t = nums["v2"].get("town", {})
	x2 = 760
	big.d.text((x2 * SS, y * SS), "Round 3 numbers (numbers_lanes_03.json)", font=fnt(14, True), fill=(40, 90, 40))
	lines = ["trees: %(tree_small)d small + %(tree_large)d large" % nums["v2"]["round3"]["trees"],
		"crush classes: " + ", ".join("%s %d" % kv for kv in sorted(nums["v2"]["round3"].get("crush", {}).items())),
		"forest block outlines (tree_groups) %d, backdrop forest strips %d" % (nums["v2"]["round3"]["tree_groups"], nums["v2"]["round3"]["backdrop_forests"]),
		"town: %s buildings, %s breakable, %s walls, %s sheds, %s garden trees" % (t.get("buildings"), t.get("breakable_houses"), t.get("walls"), t.get("sheds"), t.get("garden_trees")),
		"town kerb: nearest building %.2f m outside the street corridor" % t.get("street_kerb_min_m", 0.0)]
	yy = y + 24
	for ln in lines:
		big.d.text((x2 * SS, yy * SS), ln, font=fnt(12), fill=INK)
		yy += 16
	out_im = big.im.convert("RGB").resize((W, H), Image.LANCZOS)
	Path(out).parent.mkdir(parents=True, exist_ok=True)
	out_im.save(out)


def render_town(new, side, nums, out):
	win = (-100.0, -84.0, 100.0, 84.0)
	sc = 6.2
	cv = Canvas(win, sc, margin=(30, 70, 520, 40))
	draw_world(cv, new)
	town = side["town"]
	roads = side["roads"]
	R2.overlay(cv, [R2.corridor_poly([tuple(p) for p in r["points"]], r["clear_width_m"] / 2.0) for r in roads.values()], (255, 255, 255, 55))
	sq = town["square"]
	cx, cz = sq["c"]
	hw, hd = sq["size"][0] / 2.0, sq["size"][1] / 2.0
	cv.poly([(cx - hw, cz - hd), (cx + hw, cz - hd), (cx + hw, cz + hd), (cx - hw, cz + hd)], None, (150, 40, 40, 255), 2)
	cv.circle(cx, cz, 14.0, None, (190, 120, 30, 255), 1.5)
	cv.text(cx, cz, "market square %d x %d m\nmiddle empty (objective disc r 14 m)" % (sq["size"][0], sq["size"][1]), size=10, bold=True, fill=(150, 40, 40))
	for o in new["obstacles"]:
		if not o["id"].startswith("town_") or o.get("kind") != "box":
			continue
		look = o["look"]
		if look in ("house", "barn"):
			po = rm.box_poly(o["center"], o["size"], o.get("heading_deg", 0.0))
			col = (150, 60, 60, 255) if o["id"] in ("town_ef_1", "town_wf_1") else HOUSE_COL
			cv.poly(po, col, (60, 24, 20, 255), 1.5)
			br = o.get("breakable")
			if br:
				for r in br["remnant"]:
					cv.poly(rm.box_poly(r["center"], r["size"], r["heading_deg"]), (92, 84, 76, 255), (20, 14, 8, 255), 1.4)
				import lanes_03_villages as VL
				strip, ends = VL.strip_of(o)
				cv.line(strip + [strip[0]], RV.STREET + (255,), 1.0, dash=4)
			hv = (math.sin(math.radians(o.get("heading_deg", 0.0) + 180.0)), -math.cos(math.radians(o.get("heading_deg", 0.0) + 180.0)))
			dp = (o["center"][0] + hv[0] * o["size"][1] / 2.0, o["center"][1] + hv[1] * o["size"][1] / 2.0)
			cv.circle(dp[0], dp[1], 0.9, (250, 230, 40, 255), (0, 0, 0, 255), 1)
	for o in new["obstacles"]:
		if o["id"].startswith("town_tw_"):
			cv.poly(rm.box_poly(o["center"], o["size"], o.get("heading_deg", 0.0)), (176, 176, 176, 255), (20, 20, 20, 255), 1.4)
	names = {"town_ef_1": "church (tower N)", "town_wf_1": "town hall"}
	for o in new["obstacles"]:
		if o["id"] in names:
			cv.text(o["center"][0], o["center"][1], names[o["id"]], size=10, bold=True, fill=(255, 255, 255), plate=False)
	DEC = {"vt_market_stall": (230, 160, 40), "vt_bench": (120, 80, 40), "vt_lamp": (255, 240, 120), "vt_fountain": (60, 140, 220)}
	for d in new.get("dressing", []):
		if d["id"].startswith("town_dr_"):
			col = DEC.get(d["prop"], (140, 120, 90))
			cv.circle(d["center"][0], d["center"][1], 1.3 if d["prop"] == "vt_fountain" else 0.8, col + (255,), (30, 30, 30, 255), 1)
	for d in side["drive_routes"]:
		if d["kind"] == "town":
			cv.line([tuple(p) for p in d["points"]], (130, 40, 160, 255), 1.8, dash=5)
	for rid, r in roads.items():
		cv.line([tuple(p) for p in r["points"]], R2.ROUTE_COL[r["kind"]] + (255,), 1.6, dash=7)
	cv.text(-60, -21, "M: cross-map road", size=10, bold=True, fill=(160, 30, 30))
	cv.text(2, 56, "middle street Sc", size=10, bold=True, fill=(20, 60, 160))
	cv.text(-70, 34, "outer crossing (bypass)", size=9, bold=True, fill=(20, 60, 160))
	cv.d.rectangle((cv.P(*win[:2]), cv.P(*win[2:])), outline=(90, 100, 80, 255), width=2 * SS)
	bg = (236, 238, 224, 255)  # the world is drawn past the window: blank the margins
	for box in ((cv.ml + cv.w, 0, cv.im.width // SS, cv.im.height // SS), (0, 0, cv.im.width // SS, cv.mt), (0, cv.mt + cv.h, cv.im.width // SS, cv.im.height // SS), (0, 0, cv.ml, cv.im.height // SS)):
		cv.d.rectangle((box[0] * SS, box[1] * SS, box[2] * SS, box[3] * SS), fill=bg)
	RV.header(cv, "lanes_03 round 3: the market town (centre of the map)", "200 x 168 m window, 6.2 px/m; breakable houses show the gable remnant (dark) and the drive strip (blue dashes), yellow dot = door")
	x0 = cv.ml + cv.w + 20
	y = 80
	y = RV.panel_text(cv, x0, y, [("Legend", "h")], 13)
	items = [("rect", HOUSE_COL, "breakable house / shop / barn"), ("rect", (150, 60, 60, 255), "church (tower end stays) / town hall (hp x2 / x1.5)"), ("rect", (92, 84, 76, 255), "gable remnant (solid after the break)"),
		("rect", (176, 176, 176, 255), "breakable wall span (yard gate between)"), ("rect", TREE_L, "tree (large dark / small light; canopy square)"), ("dash", RV.STREET + (255,), "drive strip across a broken house"),
		("dash", (130, 40, 160, 255), "town drive route (through the square)"), ("rect", (255, 255, 255, 120), "clear corridor of M / Sc / outer crossings")]
	for kind, col, label in items:
		cy = y + 6
		if kind == "rect":
			cv.d.rectangle((x0 * SS, (cy - 5) * SS, (x0 + 20) * SS, (cy + 5) * SS), fill=col, outline=(40, 40, 40, 255))
		else:
			cv.d.line((x0 * SS, cy * SS, (x0 + 20) * SS, cy * SS), fill=col, width=2 * SS)
		cv.d.text(((x0 + 30) * SS, cy * SS), label, font=fnt(11), fill=INK, anchor="lm")
		y += 20
	t = nums["v2"]["town"]
	y += 12
	lines = [("Town as built", "h"), ("%s buildings (%s breakable, church / hall hp_mult 2.0 / 1.5)" % (t["buildings"], t["breakable_houses"]), None),
		("%s wall spans, %s sheds, %s garden trees" % (t["walls"], t["sheds"], t["garden_trees"]), None), ("kerb: buildings stand >= %.2f m outside the clear corridor" % t["street_kerb_min_m"], None),
		("opposing pass (2 hulls abreast) hull gap: min %.1f m" % min(v for v in t["opposing_pass_hull_gap_m"].values() if v < 1000), None),
		("square: nothing inside; objective disc r 14 m free", None), ("all facades face a street / the square", None), ("solid (no remnant strip): %s" % (", ".join(t["houses_solid"]) or "none"), None)]
	y = RV.panel_text(cv, x0, y, lines, 12, 17)
	cv.finish(out)


def render_forest(old, new, out):
	win = (-200.0, -122.0, -120.0, -84.0)
	sc = 14.0
	W = int((win[2] - win[0]) * sc)
	H = int((win[3] - win[1]) * sc)
	big = Canvas((0, 0, 1, 1), 1.0)
	gap = 20
	big.im = Image.new("RGBA", ((W * 2 + gap + 40) * SS, (H + 110) * SS), (236, 238, 224, 255))
	big.d = ImageDraw.Draw(big.im)
	for k, (m, name) in enumerate(((old, "today: a forest polygon, trees drawn by the view only"), (new, "round 3: every tree an obstacle - canopy square (sight / shells), trunk (hulls); small light / large dark"))):
		cv = Canvas(win, sc)
		if k == 0:
			RV.draw_map(cv, m)
		else:
			draw_world(cv, m)
		cv.d.rectangle((cv.P(*win[:2]), cv.P(*win[2:])), outline=(90, 100, 80, 255), width=2 * SS)
		big.im.paste(cv.im.convert("RGBA"), (int((20 + k * (W + gap)) * SS), 80 * SS))
		big.d.text(((20 + k * (W + gap)) * SS, 50 * SS), name, font=fnt(14, True), fill=INK)
	big.d.text((20 * SS, 12 * SS), "Forest block forest_nw_b (x -200..-120, z -122..-84), 14 px/m", font=fnt(20, True), fill=INK)
	out_im = big.im.convert("RGB").resize((W * 2 + gap + 40, H + 110), Image.LANCZOS)
	Path(out).parent.mkdir(parents=True, exist_ok=True)
	out_im.save(out)


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--old", default="git:origin/main:data/maps/lanes_03.json")
	ap.add_argument("--map", default=str(REPO / "data" / "maps" / "lanes_03.json"))
	ap.add_argument("--plan", default=str(REPO / "design" / "proposals" / "maps" / "lanes_03.plan.json"))
	ap.add_argument("--numbers", default=str(REPO / "design" / "proposals" / "maps" / "numbers_lanes_03.json"))
	ap.add_argument("--out", default="/data/panzer_lanes/review/island_town_crushing_2026-12-15")
	ap.add_argument("--only", default="10,11,12")
	a = ap.parse_args()
	new = RV.load_map(a.map)
	old = RV.load_map(a.old)
	side = json.loads(Path(a.plan).read_text())
	nums = json.loads(Path(a.numbers).read_text())
	out = Path(a.out)
	only = set(a.only.split(","))
	if "10" in only:
		render_compare(old, new, side, nums, out / "10_plan_old_vs_new.png")
	if "11" in only:
		render_town(new, side, nums, out / "11_town_plan.png")
	if "12" in only:
		render_forest(old, new, out / "12_forest_trees_closeup.png")
	print("wrote renders into", out)


if __name__ == "__main__":
	main()
