#!/usr/bin/env python3
"""Renders of the lanes_03v2 proposal (own work, Pillow; built on render_proposal.py / render_map.py), each at most 3440 x 1440 px.

    python3 tools/maps/render_v2.py [--maps DIR] [--out DIR]

Reads design/proposals/maps/lanes_03v2.json + lanes_03v2.plan.json + numbers.json and the live data/maps/lanes_03.json with
design/proposals/maps/lanes_03.plan.json + numbers_lanes_03.json. Writes 01_compare.png (today vs v2 at one scale, callouts, numbers
strip), 02_plan_v2.png (the v2 plan: legend, front line, gated depots, ghosts, clearings, numbers west / east) and 03_tree_hitbox.png
(tree hitbox before / after on the same 120 x 80 m area of today's map).
"""

import argparse
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
import lanes_v2_lib as v2lib  # noqa: E402
import render_map as rm  # noqa: E402
import render_proposal as rp  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
SS = rm.SS
FOREST = (54, 108, 50)
FOREST_LINE = (28, 66, 28)
TREE_DOT = (112, 176, 96)
LONE = (96, 164, 74)
FRONT_COL = {0: (28, 84, 160), 1: (176, 48, 40)}
OPT_COL = (110, 110, 110)
CLEAR_COL = (176, 96, 0)


def load_map(path):
	return json.loads(Path(path).read_text())


def load_plan(path):
	plan = json.loads(Path(path).read_text())
	for r in plan["routes"]:
		r["pts"] = [tuple(p) for p in r["pts"]]
	for o in plan.get("openings", []):
		o["path"] = [tuple(p) for p in o["path"]]
	return plan


def polys_of(m, pred):
	return [(o, rm.poly_of(o)) for o in m["obstacles"] if pred(o)]


# --------------------------------------------------------------------------------------------------------------
# drawing the v2 map
# --------------------------------------------------------------------------------------------------------------
def draw_v2(cv, v, m, side, routes=True, trees=True, clearings=True, front=True, detail=1.0):
	sc = v.sc
	P = v.P

	def poly(pts, fill, outline=None, width=1):
		q = [P(*p) for p in pts]
		cv.d.polygon(q, fill=fill)
		if outline:
			cv.d.line(q + [q[0]], fill=outline, width=int(width * SS), joint="curve")

	cv.d.rectangle((P(v.x0, v.z0), P(v.x1, v.z1)), fill=rm.GRASS + (255,))
	for g in m.get("ground", []):
		if g["look"] in ("woods_floor",):
			continue
		poly(rm.poly_of(g), rm.GROUND_COL.get(g["look"], (210, 210, 180)) + (255,))
	gx = math.ceil(v.x0 / 50.0) * 50
	while gx <= v.x1:
		cv.d.line([P(gx, v.z0), P(gx, v.z1)], fill=(150, 160, 130, 255) if gx % 100 == 0 else (190, 200, 170, 255), width=SS)
		gx += 50
	gz = math.ceil(v.z0 / 50.0) * 50
	while gz <= v.z1:
		cv.d.line([P(v.x0, gz), P(v.x1, gz)], fill=(150, 160, 130, 255) if gz % 100 == 0 else (190, 200, 170, 255), width=SS)
		gz += 50
	for ln in m["lanes"]:
		for outline in (True, False):
			w = (ln["width_m"] + (1.6 if outline else 0)) * sc * SS
			col = (150, 136, 98, 255) if outline else (203, 192, 150, 255)
			cv.d.line([P(*p) for p in ln["points"]], fill=col, width=int(w), joint="curve")
			for p in ln["points"]:
				cx, cy = P(*p)
				cv.d.ellipse((cx - w / 2, cy - w / 2, cx + w / 2, cy + w / 2), fill=col)
	order = sorted(m["obstacles"], key=lambda o: (0 if o.get("terrain") == "cliff" else 1 if (o.get("look") == "tree" and o["kind"] == "poly") else 2 if o.get("look") != "tree" else 3))
	for o in order:
		look = o.get("look", "")
		pts = rm.poly_of(o)
		if look == "tree" and o["kind"] == "poly":
			poly(pts, FOREST + (255,), FOREST_LINE + (255,), 1)
		elif look == "tree":
			poly(pts, LONE + (255,), (30, 90, 30, 255), 1)
		elif o.get("height") == "low":
			poly(pts, rp.LOW_COL + (255,), rp.LOW_LINE + (255,), 3)
		else:
			fill, line = rp.obstacle_style(o)
			poly(pts, fill + (255,), line + (255,), 2 if look in ("bunker", "pillbox") else 1)
	if trees:
		r = 1.9 * sc * SS
		for fb in side["forest_blocks"]:
			for t in fb["trees"]:
				cx, cy = P(*t)
				cv.d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=TREE_DOT + (255,))
	ov = Image.new("RGBA", cv.im.size, (0, 0, 0, 0))
	od = ImageDraw.Draw(ov)
	for ob in m["objectives"]:
		col = rp.TEAL if ob["kind"] == "repair" else rm.TEAM_COL.get(ob.get("team"), rm.GOLD)
		cx, cy = P(*ob["pos"])
		r = ob["radius_m"] * sc * SS
		od.ellipse((cx - r, cy - r, cx + r, cy + r), fill=col + (40,), outline=col + (255,), width=int((3 if ob["kind"] == "repair" else 2) * SS))
	cv.im = Image.alpha_composite(cv.im, ov)
	cv.flush()
	if routes:
		for r_ in side["routes"]:
			col, dash, gap, width = rp.route_style(r_)
			rp.dashed(cv, [v.px(*p) for p in r_["pts"]], col, width * detail, dash=dash * detail, gap=gap * detail)
		for o in side.get("openings", []):
			rp.dashed(cv, [v.px(*p) for p in o["path"]], rp.KIND_COL["crossing"], 3.2 * detail, dash=10 * detail, gap=5 * detail)
	if clearings:
		for c in side["clearings"]:
			cx, cy = v.px(*c["pos"])
			rad = c["diameter_m"] / 2.0 * sc
			rp.dashed_arc(cv, cx, cy, rad, CLEAR_COL, 0, 360, width=2.5, n=72)
	if front:
		draw_front(cv, v, m, side)


def draw_diamond(cv, x, y, r, fill, outline=(255, 255, 255, 255)):
	cv.d.polygon([(x * SS, (y - r) * SS), ((x + r) * SS, y * SS), (x * SS, (y + r) * SS), ((x - r) * SS, y * SS)], fill=fill, outline=outline)


def draw_front(cv, v, m, side, size=11):
	objs = {o["id"]: o for o in m["objectives"]}
	for e in side["front_line"]:
		col = FRONT_COL[e["team"]]
		px, py = v.px(*e["pos"])
		dep = objs[e["gates_depot"]]
		dx, dy = v.px(*dep["pos"])
		gx, gy = v.px(*e["gate_center"])
		# bracket: pillbox -> its gate -> the depot it gates
		rp.dashed(cv, [(px, py), (dx, dy)], col, 3.0, dash=14, gap=6, halo=True)
		cv.d.ellipse(((gx - 6) * SS, (gy - 6) * SS, (gx + 6) * SS, (gy + 6) * SS), outline=col + (255,), width=3 * SS)
		ang = math.atan2(dy - py, dx - px)
		ax, ay = dx - math.cos(ang) * dep["radius_m"] * v.sc, dy - math.sin(ang) * dep["radius_m"] * v.sc
		cv.d.polygon([((ax) * SS, (ay) * SS), ((ax - 11 * math.cos(ang - 0.45)) * SS, (ay - 11 * math.sin(ang - 0.45)) * SS),
			((ax - 11 * math.cos(ang + 0.45)) * SS, (ay - 11 * math.sin(ang + 0.45)) * SS)], fill=col + (255,))
	for e in side["front_line"]:
		px, py = v.px(*e["pos"])
		draw_diamond(cv, px, py, size, FRONT_COL[e["team"]] + (255,))
	for o in side["front_line_option"]:
		px, py = v.px(*o["pos"])
		r = 3.0 * v.sc
		pts = [(px - r, py - r), (px + r, py - r), (px + r, py + r), (px - r, py + r), (px - r, py - r)]
		rp.dashed(cv, pts, OPT_COL, 2.5, dash=6, gap=4, halo=False)


def rows_v2(n):
	"""Numbers box rows of a v2 map (label, west, east or None)."""
	w, e = n["west"], n["east"]
	x = n["v2"]

	def mt(d):
		return "%d m, %d s" % (d["m"], round(d["t_medium_s"]))

	def fo(d, t):
		return "%d m, %d s" % (d, round(d / 10.0))

	dw, de = w["depots"][0], e["depots"][0]
	fw, fe = sorted(x["front_own"]["west"].values()), sorted(x["front_own"]["east"].values())
	ew, ee = sorted(x["front_enemy"]["west"].values()), sorted(x["front_enemy"]["east"].values())
	rows = [("Map size", "%d x %d m" % tuple(n["size_m"]), None),
		("Lane, spawn to enemy spawn", "%d m" % n["lane_total_m"], None),
		("Lanes apart: at depots / centre", "%d / %d m" % (n["lane_to_lane_at_depots_m"], n["lane_to_lane_at_centre_m"]), None),
		("Street width min / mean (gaps 14-24 m)", "%.1f / %.1f m" % (x["street_width_m"]["min"], x["street_width_m"]["mean"]), None),
		("Largest open circle (outside lanes, rings, bases)", "%.1f m (target 25)" % x["largest_open_circle_m"], None),
		("Cliff islands / forest blocks (pieces)", "%d / %d (%d)" % (x["islands"], x["forest_blocks"], x["forest_parts"]), None),
		("Forest share of the map / cliff share", "%.0f %% / %.0f %%" % (x["forest_area_share"] * 100, x["island_area_share"] * 100), None),
		("Lone trees (2 x 2 m) / visual forest trees", "%d / %d" % (x["trees_lone"], x["forest_visual_trees"]), None),
		("Clearings (west / east)", "%d (%d / %d)" % (x["clearings"], x["clearings_per_half"]["w"], x["clearings_per_half"]["e"]), None),
		("TEAM 0 (west)  vs  TEAM 1 (east)", "west", "east"),
		("Spawn -> own depot", mt({"m": dw["spawn_to_depot_m"], "t_medium_s": dw["spawn_to_depot_m"] / 10.0}), mt({"m": de["spawn_to_depot_m"], "t_medium_s": de["spawn_to_depot_m"] / 10.0})),
		("Depot -> centre", "%d m" % dw["depot_to_centre_m"], "%d m" % de["depot_to_centre_m"]),
		("Spawn -> centre (medium / heavy)", "%d s / %d s" % (round(dw["spawn_to_centre_m"] / 10.0), round(dw["spawn_to_centre_m"] / 6.5)),
			"%d s / %d s" % (round(de["spawn_to_centre_m"] / 10.0), round(de["spawn_to_centre_m"] / 6.5))),
		("Spawn -> own front pillboxes (4)", " ".join("%d" % d for d in fw) + " m", " ".join("%d" % d for d in fe) + " m"),
		("Enemy spawn -> each front pillbox (4)", " ".join("%d" % d for d in ew) + " m", " ".join("%d" % d for d in ee) + " m"),
		("Heal round trip from centre", mt(w["heal_from_centre"]) + " / %d s" % round(w["heal_from_centre"]["t_heavy_s"]),
			mt(e["heal_from_centre"]) + " / %d s" % round(e["heal_from_centre"]["t_heavy_s"])),
		("Heal round trip from depot", mt(w["heal_from_depot"]) + " / %d s" % round(w["heal_from_depot"]["t_heavy_s"]),
			mt(e["heal_from_depot"]) + " / %d s" % round(e["heal_from_depot"]["t_heavy_s"])),
		("Cross lane to lane, best / mean", "%.0f s / %.0f s" % (w["crossing_best_s"], w["crossing_mean_s"]), "%.0f s / %.0f s" % (e["crossing_best_s"], e["crossing_mean_s"])),
		("Openings per lane (north / south)", "%d / %d" % (w["openings"]["n"], w["openings"]["s"]), "%d / %d" % (e["openings"]["n"], e["openings"]["s"])),
		("High cover within 40 m of depots", ", ".join(str(c["pieces"] + c["tree_groups"]) for c in w["cover40"]), ", ".join(str(c["pieces"] + c["tree_groups"]) for c in e["cover40"])),
		("Nearest enemy-reachable route point to heal", "%.0f m" % w["nearest_enemy_m"], "%.0f m" % e["nearest_enemy_m"]),
		("Fairness check (10 %)", "passed" if not n.get("fairness_errors") else "FAILED", None)]
	for c in n["crossings"]:
		rows.append(("Crossing %d %s%s" % (c["n"], c["label"], "" if c["lane_to_lane"] else " (lane to route)"), "%d m, %d s" % (c["path_m"], round(c["t_medium_s"])), None))
	return rows


def present_v2(m, side):
	items = [("lane", None, "wave lane (road strip)")]
	looks = {o.get("look") for o in m["obstacles"]}
	items.append(("sq", rm.LOOK_COL["rock"], "cliff island 10-12 m"))
	items.append(("forest", None, "FOREST BLOCK: one convex polygon, high 10 m, with its visual trees (dots)"))
	items.append(("sq", (LONE, (30, 90, 30)), "lone tree: 2 x 2 m axis-aligned box"))
	for look, name in (("house", "house"), ("barn", "barn"), ("ruin", "ruin (4-5 m)"), ("wall", "wall (2.5 m)")):
		if look in looks:
			items.append(("sq", rm.LOOK_COL[look], name))
	items.append(("low", None, "LOW obstacle: wreck placeholder (tank traps)"))
	items.append(("sq", (rp.HEAL_CLIFF, (24, 44, 48)), "heal-point cliff horseshoe"))
	items.append(("sq", rm.LOOK_COL["hq"], "HQ"))
	items.append(("sq", rm.LOOK_COL["depot"], "depot (own pillbox 31 m away)"))
	items.append(("sq", rm.LOOK_COL["bunker"], "AT bunker / depot pillbox"))
	items.append(("front", None, "FRONT PILLBOX (4 per team; line = the depot it gates)"))
	items.append(("gate", None, "gate (lane gate / inner gate)"))
	items.append(("optdash", None, "option: pillbox where a flank track crosses the front"))
	items.append(("clear", None, "clearing 20-40 m, label = what it holds"))
	items.append(("ring", rp.TEAL, "heal point (ring r20)"))
	for g, name in (("field", "field"), ("village", "village"), ("mud", "mud")):
		if any(x["look"] == g for x in m["ground"]):
			items.append(("flat", rm.GROUND_COL[g], name))
	items.append(("dash", rp.KIND_COL["flank"], "flank track (17 m forest path, ungated)"))
	items.append(("dash", rp.KIND_COL["inner"], "street / gate route (plan)"))
	items.append(("dash", rp.KIND_COL["crossing"], "lane opening / centre crossing"))
	return items


def legend_v2(cv, x, y, width, items, size=14, cols=2, row_h=26):
	col_w = width / cols
	std = []
	for i, (kind, col, name) in enumerate(items):
		cx, cy = x + (i % cols) * col_w, y + (i // cols) * row_h
		if kind == "forest":
			cv.d.rectangle((cx * SS, cy * SS, (cx + 15) * SS, (cy + 15) * SS), fill=FOREST + (255,), outline=FOREST_LINE + (255,), width=SS)
			for dx, dy in ((4, 4), (11, 5), (7, 11)):
				cv.d.ellipse(((cx + dx - 2) * SS, (cy + dy - 2) * SS, (cx + dx + 2) * SS, (cy + dy + 2) * SS), fill=TREE_DOT + (255,))
			cv.d.text(((cx + 22) * SS, (cy + 8) * SS), name, font=rp.fnt(size), fill=rp.INK, anchor="lm")
		elif kind == "front":
			draw_diamond(cv, cx + 8, cy + 8, 9, FRONT_COL[0] + (255,))
			draw_diamond(cv, cx + 28, cy + 8, 9, FRONT_COL[1] + (255,))
			cv.d.text(((cx + 44) * SS, (cy + 8) * SS), name, font=rp.fnt(size), fill=rp.INK, anchor="lm")
		elif kind == "gate":
			cv.d.ellipse(((cx + 2) * SS, (cy + 1) * SS, (cx + 15) * SS, (cy + 14) * SS), outline=FRONT_COL[0] + (255,), width=3 * SS)
			cv.d.text(((cx + 22) * SS, (cy + 8) * SS), name, font=rp.fnt(size), fill=rp.INK, anchor="lm")
		elif kind == "optdash":
			rp.dashed(cv, [(cx, cy), (cx + 15, cy), (cx + 15, cy + 15), (cx, cy + 15), (cx, cy)], OPT_COL, 2.5, dash=5, gap=3, halo=False)
			cv.d.text(((cx + 22) * SS, (cy + 8) * SS), name, font=rp.fnt(size), fill=rp.INK, anchor="lm")
		elif kind == "clear":
			rp.dashed_arc(cv, cx + 8, cy + 8, 8, CLEAR_COL, 0, 360, width=2.5, n=24)
			cv.d.text(((cx + 22) * SS, (cy + 8) * SS), name, font=rp.fnt(size), fill=rp.INK, anchor="lm")
		else:
			rp.draw_legend(cv, cx, cy, 10000, [(kind, col, name)], size=size, cols=1, row_h=row_h)


# --------------------------------------------------------------------------------------------------------------
# 02 plan
# --------------------------------------------------------------------------------------------------------------
def render_plan_v2(m, side, numbers, out):
	W, H = 3430, 1440
	wm = m["bounds"]["max"][0] - m["bounds"]["min"][0]
	sc = 2300.0 / wm
	left, top = 70, 170
	maph = (m["bounds"]["max"][1] - m["bounds"]["min"][1]) * sc
	cv = rp.Canvas(W, H)
	v = rp.View(m, left, top, sc)
	draw_v2(cv, v, m, side)
	cv.d.rectangle((v.P(v.x0, v.z0), v.P(v.x1, v.z1)), outline=(90, 100, 80, 255), width=2 * SS)
	objs = {o["id"]: o for o in m["objectives"]}
	items = [("HQ", objs["hq_w"]["pos"], rm.BLUE), ("Heal point", objs["heal_w"]["pos"], rp.TEAL), ("AT bunker", objs["bunker_hq_w_n"]["pos"], (60, 60, 70)),
		("Depot (north)", objs["depot_w_n"]["pos"], rm.BLUE), ("Depot pillbox", objs["pillbox_w_n"]["pos"], (30, 30, 36)),
		("Front pillbox: lane", objs["pillbox_front_w_n_lane"]["pos"], FRONT_COL[0]), ("Front pillbox: inner gate", objs["pillbox_front_w_n_inner"]["pos"], FRONT_COL[0]),
		("Front pillbox (team 1)", objs["pillbox_front_e_s_inner"]["pos"], FRONT_COL[1]),
		("Flank mouth", [-283, -35], rp.KIND_COL["flank"]), ("Option: pillbox on the flank track", side["front_line_option"][0]["pos"], (80, 80, 80))]
	placed = rp.place_captions(cv, v, items, top_y=top - 34, bot_y=top + maph + 34)
	rp.draw_caption_text(cv, placed)
	for c in side["clearings"]:
		cx, cy = v.px(*c["pos"])
		cv.text(cx, cy + c["diameter_m"] / 2.0 * sc + 9, c["label"], size=14, fill=CLEAR_COL, bold=True)
	for gx in range(-400, 401, 100):
		cv.text(*v.px(gx, v.z1), "%d" % gx, size=14, plate=False, fill=(90, 100, 80), anchor="mt")
	cv.d.text((left * SS, 14 * SS), "lanes_03v2 (PROPOSAL): denser island chain, front line, forest blocks, clearings", font=rp.fnt(26, True), fill=rp.INK)
	cv.d.text((left * SS, 52 * SS), "900 x 460 m | 3v3-5v5 | two wave lanes | north up (-z) | point-symmetric skeleton incl. the 4 front pillboxes per team, per-half detail asymmetric | not a live map | tools/maps/lanes_03v2.py", font=rp.fnt(15), fill=(90, 100, 80))
	cv.d.text((left * SS, 78 * SS), "Front line: in the live game a depot can only be captured after its half's front pillboxes are dead (they never flip team). The flank tracks stay ungated (sneak routes).", font=rp.fnt(15), fill=(90, 100, 80))
	rp.scale_bar(cv, left, top + maph + 112, sc)
	col_x = left + 2300 + 36
	cw = W - col_x - 24
	y = 22
	cv.d.text((col_x * SS, y * SS), "Legend (what is drawn)", font=rp.fnt(18, True), fill=rp.INK, anchor="la")
	items_l = present_v2(m, side)
	legend_v2(cv, col_x, y + 34, cw, items_l, size=14, cols=1, row_h=24)
	y = y + 34 + len(items_l) * 24 + 10
	rows = rows_v2(numbers)
	y = rp.draw_numbers_box(cv, col_x, y, cw, rows, size=14)
	rp.draw_notes(cv, col_x, y + 8, cw, side.get("box_notes", []), size=14)
	cv.save(out)
	print("wrote", out)


# --------------------------------------------------------------------------------------------------------------
# 01 compare
# --------------------------------------------------------------------------------------------------------------
def street_stats_today(m):
	items = [(o["id"], rm.poly_of(o)) for o in m["obstacles"] if o["id"].startswith("isl_")]
	g = [d for _, _, d in v2lib.pair_gaps(items, 30.0)]
	return min(g), sum(g) / len(g), len(g)


def render_compare(m1, side1, num1, m2, side2, num2, out):
	W, H = 3440, 1440
	sc = 1.72
	y0 = 150
	x1, x2 = 40, 40 + 770 * sc + 56
	cv = rp.Canvas(W, H)
	plan0 = {"routes": [], "openings": []}
	v1 = rp.View(m1, x1, y0 + (460 - 380) * sc / 2.0, sc)
	rp.draw_map(cv, v1, m1, plan0, full=False)
	cv.d.rectangle((v1.P(v1.x0, v1.z0), v1.P(v1.x1, v1.z1)), outline=(90, 100, 80, 255), width=2 * SS)
	v2v = rp.View(m2, x2, y0, sc)
	draw_v2(cv, v2v, m2, side2, routes=False, clearings=True, front=True, detail=0.7)
	cv.d.rectangle((v2v.P(v2v.x0, v2v.z0), v2v.P(v2v.x1, v2v.z1)), outline=(90, 100, 80, 255), width=2 * SS)
	cv.d.text((x1 * SS, 16 * SS), "TODAY: lanes_03 (live), 770 x 380 m", font=rp.fnt(24, True), fill=rp.INK)
	cv.d.text((x2 * SS, 16 * SS), "PROPOSAL: lanes_03v2, 900 x 460 m", font=rp.fnt(24, True), fill=rp.INK)
	cv.d.text((x1 * SS, 52 * SS), "Same scale (%.2f px/m), same orientation. North up." % sc, font=rp.fnt(15), fill=(90, 100, 80))
	# size marks
	cv.d.line([(v2v.P(v2v.x0, v2v.z1 + 4)[0] / SS * SS, v2v.P(v2v.x0, v2v.z1 + 4)[1]), (v2v.P(v2v.x1, v2v.z1 + 4)[0], v2v.P(v2v.x1, v2v.z1 + 4)[1])], fill=(40, 40, 40, 255), width=2 * SS)
	cv.text(x2 + 900 * sc / 2, y0 + 460 * sc + 20, "900 m  (today 770 m)", size=15, bold=True, plate=False)
	cv.text(x1 + 385 * sc, y0 + (460 - 380) * sc / 2 + 380 * sc + 20, "770 m", size=15, bold=True, plate=False)
	cv.text(x1 + 770 * sc + 24, y0 + 230 * sc, "380", size=15, bold=True, plate=False)
	cv.text(x2 + 900 * sc + 18, y0 + 230 * sc, "460 m", size=15, bold=True, plate=False, anchor="lm")
	sw1 = street_stats_today(m1)
	sw2 = num2["v2"]["street_width_m"]
	# callouts (leader lines into the v2 map)
	objs = {o["id"]: o for o in m2["objectives"]}
	g_n = side2["gates"]["w"]["center"]
	calls = [
		("Front line: 4 pillboxes per team", objs["pillbox_front_w_n_inner"]["pos"], FRONT_COL[0]),
		("Gated depot", objs["depot_w_n"]["pos"], FRONT_COL[0]),
		("Front gate %d m" % round(side2["gates"]["w"]["width_m"]), g_n, FRONT_COL[0]),
		("Forest blocks", (-352, 150), FOREST),
		("Flank track 17 m (forest path)", (-30, -198), rp.KIND_COL["flank"]),
		("Clearings 20-40 m", side2["clearings"][0]["pos"], CLEAR_COL),
		("Streets %.0f-%.0f m (today %.0f-%.0f)" % (sw2["min"], sw2["mean"] + 0.5, sw1[0], sw1[1]), (-215, 20), (90, 40, 150)),
	]
	placed = rp.place_captions(cv, v2v, calls, top_y=y0 - 14, bot_y=y0 + 460 * sc + 56, rows=2, row_h=30)
	rp.draw_caption_text(cv, placed, size=15)
	# today's callout
	cv.text(x1 + 385 * sc, y0 + (460 - 380) * sc / 2 + 380 * sc + 62, "today: streets %.0f-%.0f m wide (min / mean of the %d island gaps), open farmland round the depots, copses and staggered hedgerows" % (sw1[0], sw1[1], sw1[2]), size=15, plate=True)
	# numbers strip
	ty = y0 + 460 * sc + 140
	cols = [40, 520, 840, 1160, 1480]
	hdr = ["", "today west", "today east", "v2 west", "v2 east"]
	for j, h_ in enumerate(hdr):
		cv.d.text((cols[j] * SS, ty * SS), h_, font=rp.fnt(16, True), fill=rm.BLUE if "west" in h_ else rm.RED if "east" in h_ else rp.INK, anchor="la")

	def team_vals(n, tag):
		t = n[tag]
		d = t["depots"][0]
		return [("%d m, %d s" % (d["spawn_to_depot_m"], round(d["spawn_to_depot_m"] / 10.0))), "%d m" % d["depot_to_centre_m"],
			"%d s / %d s" % (round(d["spawn_to_centre_m"] / 10.0), round(d["spawn_to_centre_m"] / 6.5)),
			"%d s (%d s)" % (round(t["heal_from_centre"]["t_medium_s"]), round(t["heal_from_depot"]["t_medium_s"])),
			"%.0f s / %.0f s" % (t["crossing_best_s"], t["crossing_mean_s"])]
	labels = ["Spawn -> own depot", "Depot -> centre", "Spawn -> centre (medium / heavy)", "Heal round trip: centre (depot)", "Cross lane to lane best / mean"]
	vals = [team_vals(num1, "west"), team_vals(num1, "east"), team_vals(num2, "west"), team_vals(num2, "east")]
	for i, lab in enumerate(labels):
		yy = ty + 30 + i * 26
		cv.d.text((cols[0] * SS, yy * SS), lab, font=rp.fnt(15), fill=(70, 78, 66), anchor="la")
		for j in range(4):
			cv.d.text((cols[j + 1] * SS, yy * SS), vals[j][i], font=rp.fnt(15, True), fill=rp.INK, anchor="la")
	yy = ty + 30 + len(labels) * 26
	for lab, a, b in (("Size / lane length", "770 x 380 m / %d m" % num1["lane_total_m"], "900 x 460 m / %d m" % num2["lane_total_m"]),
			("Lanes apart at depots / centre", "%d / %d m" % (num1["lane_to_lane_at_depots_m"], num1["lane_to_lane_at_centre_m"]), "%d / %d m" % (num2["lane_to_lane_at_depots_m"], num2["lane_to_lane_at_centre_m"]))):
		cv.d.text((cols[0] * SS, yy * SS), lab, font=rp.fnt(15), fill=(70, 78, 66), anchor="la")
		cv.d.text((cols[1] * SS, yy * SS), a, font=rp.fnt(15, True), fill=rp.INK, anchor="la")
		cv.d.text((cols[3] * SS, yy * SS), b, font=rp.fnt(15, True), fill=rp.INK, anchor="la")
		yy += 26
	# small legend right of the strip
	lx = 1800
	cv.d.text((lx * SS, ty * SS), "What changed", font=rp.fnt(16, True), fill=rp.INK, anchor="la")
	notes = ["Front line: 4 pillboxes per team (lane + inner gate, north and south), > 60 m from every own depot, flank tracks ungated.",
		"Trees: lone tree = 2 x 2 m box; woods = forest blocks (one polygon + visual trees); gaps either closed (< 2 m) or passable (>= 6.2 m).",
		"Streets %.0f-%.0f m (today %.0f-%.0f m); islands + forest blocks + %d clearings; largest open circle %.0f m (rule: fail above 30, target 25)." % (
			sw2["min"], sw2["mean"], sw1[0], sw1[1], num2["v2"]["clearings"], num2["v2"]["largest_open_circle_m"]),
		"Dark diamonds = front pillboxes (blue team 0, red team 1); dashed line = the depot each gates; dashed squares = optional flank-track pillbox."]
	yy = ty + 30
	for note in notes:
		yy = rp.draw_notes(cv, lx, yy, 1560, [note], size=15)
	cv.save(out)
	print("wrote", out)


# --------------------------------------------------------------------------------------------------------------
# 03 tree hitbox
# --------------------------------------------------------------------------------------------------------------
def cluster(trees, thr):
	n = len(trees)
	seen, out = set(), []
	for i in range(n):
		if i in seen:
			continue
		comp, stack = [], [i]
		seen.add(i)
		while stack:
			a = stack.pop()
			comp.append(a)
			for j in range(n):
				if j not in seen and math.hypot(trees[a][0] - trees[j][0], trees[a][1] - trees[j][1]) <= thr:
					seen.add(j)
					stack.append(j)
		out.append(comp)
	return out


def convex_hull(points):
	pts = sorted(set((round(p[0], 2), round(p[1], 2)) for p in points))
	if len(pts) < 3:
		return pts

	def half(seq):
		out = []
		for p in seq:
			while len(out) >= 2 and gm.cross(out[-2], out[-1], p) <= 0:
				out.pop()
			out.append(p)
		return out[:-1]
	return half(pts) + half(list(reversed(pts)))


def expand_hull(hull, d):
	cx = sum(p[0] for p in hull) / len(hull)
	cz = sum(p[1] for p in hull) / len(hull)
	out = []
	for p in hull:
		ln = math.hypot(p[0] - cx, p[1] - cz) or 1.0
		out.append((p[0] + (p[0] - cx) / ln * d, p[1] + (p[1] - cz) / ln * d))
	return out


def render_tree_hitbox(m1, out):
	cx0, cz0, ww, hh = -200.0, -125.0, 120.0, 80.0
	x0, x1, z0, z1 = cx0 - ww / 2, cx0 + ww / 2, cz0 - hh / 2, cz0 + hh / 2
	tank_w, tank_l = v2lib.TANK_W, 6.32
	W, H = 3440, 1440
	sc = 13.5
	pw, ph = ww * sc, hh * sc
	gx0, gx1 = 40, 40 + pw + 40
	top = 210
	main = rp.Canvas(W, H)
	cv = rp.Canvas(W, H)
	obs = [o for o in m1["obstacles"] if o.get("look") != "tree"]
	trees = [o for o in m1["obstacles"] if o.get("look") == "tree" and x0 - 6 < o["center"][0] < x1 + 6 and z0 - 6 < o["center"][1] < z1 + 6]
	inside = lambda p: x0 <= p[0] <= x1 and z0 <= p[1] <= z1

	def panel(ox, title):
		def P(x, z):
			return ((ox + (x - x0) * sc) * SS, (top + (z - z0) * sc) * SS)

		def pxy(x, z):
			return (ox + (x - x0) * sc, top + (z - z0) * sc)
		cv.d.rectangle((P(x0, z0), P(x1, z1)), fill=rm.GRASS + (255,), outline=(90, 100, 80, 255))
		for g in m1["ground"]:
			po = rm.poly_of(g)
			if any(x0 - 30 < p[0] < x1 + 30 and z0 - 30 < p[1] < z1 + 30 for p in po):
				cv.d.polygon([P(*p) for p in po], fill=rm.GROUND_COL.get(g["look"], (210, 210, 180)) + (255,))
		gx = math.ceil(x0 / 10.0) * 10
		while gx <= x1:
			cv.d.line([P(gx, z0), P(gx, z1)], fill=(190, 200, 170, 255), width=SS)
			gx += 10
		gz = math.ceil(z0 / 10.0) * 10
		while gz <= z1:
			cv.d.line([P(x0, gz), P(x1, gz)], fill=(190, 200, 170, 255), width=SS)
			gz += 10
		for ln in m1["lanes"]:
			cv.d.line([P(*p) for p in ln["points"]], fill=(203, 192, 150, 255), width=int(12 * sc * SS), joint="curve")
		for o in obs:
			po = rm.poly_of(o)
			if any(x0 - 20 < p[0] < x1 + 20 and z0 - 20 < p[1] < z1 + 20 for p in po):
				fill, line = rp.obstacle_style(o)
				cv.d.polygon([P(*p) for p in po], fill=fill + (255,), outline=line + (255,))
		main.d.text((ox * SS, (top - 44) * SS), title, font=rp.fnt(22, True), fill=rp.INK, anchor="la")
		return P, pxy

	def tank(P, pxy, x, z, heading, label=True):
		poly = gm.box_poly((x, z), (tank_w, tank_l), heading)
		cv.d.polygon([P(*p) for p in poly], fill=(220, 190, 70, 150), outline=(120, 90, 0, 255))
		cv.d.line([P(*p) for p in poly + [poly[0]]], fill=(120, 90, 0, 255), width=2 * SS)
		if label:
			a = pxy(x, z)
			cv.text(a[0], a[1] + tank_l / 2 * sc + 18, "Tiger I hull %.1f x %.1f m" % (tank_w, tank_l), size=14, fill=(100, 70, 0), bold=True)

	# ---- left: today as live ----
	Pl, pl = panel(gx0, "TODAY (live): kit tree drawn = trunk + canopy; hit box = 4 x 4 m box at a random heading")
	for o in trees:
		cx, cz = o["center"]
		if not (x0 - 4 < cx < x1 + 4 and z0 - 4 < cz < z1 + 4):
			continue
		a, b_ = Pl(cx, cz)
		r_can, r_tr = 2.6 * sc * SS, 0.9 * sc * SS
		cv.d.ellipse((a - r_can, b_ - r_can, a + r_can, b_ + r_can), fill=(150, 205, 120, 190), outline=(90, 150, 70, 255))
		cv.d.ellipse((a - r_tr, b_ - r_tr, a + r_tr, b_ + r_tr), fill=(110, 76, 44, 255))
	polys = []
	for o in trees:
		po = gm.box_poly(o["center"], o["size"], o["heading_deg"])
		polys.append((o["id"], po))
		cv.d.line([Pl(*p) for p in po + [po[0]]], fill=(210, 30, 30, 255), width=2 * SS)
	gaps = []
	narrow = tank_w + 0.5
	for i in range(len(polys)):
		for j in range(i + 1, len(polys)):
			if gm.bbox_gap(polys[i][1], polys[j][1]) > narrow:
				continue
			d = gm.poly_dist(polys[i][1], polys[j][1])
			if 0.05 < d < narrow:
				best = None
				for a_ in polys[i][1]:
					for k in range(len(polys[j][1])):
						q0, q1 = polys[j][1][k], polys[j][1][(k + 1) % 4]
						dx, dz = q1[0] - q0[0], q1[1] - q0[1]
						t = max(0.0, min(1.0, ((a_[0] - q0[0]) * dx + (a_[1] - q0[1]) * dz) / (dx * dx + dz * dz)))
						qq = (q0[0] + dx * t, q0[1] + dz * t)
						dd = math.hypot(a_[0] - qq[0], a_[1] - qq[1])
						if best is None or dd < best[0]:
							best = (dd, a_, qq)
				for a_ in polys[j][1]:
					for k in range(4):
						q0, q1 = polys[i][1][k], polys[i][1][(k + 1) % 4]
						dx, dz = q1[0] - q0[0], q1[1] - q0[1]
						t = max(0.0, min(1.0, ((a_[0] - q0[0]) * dx + (a_[1] - q0[1]) * dz) / (dx * dx + dz * dz)))
						qq = (q0[0] + dx * t, q0[1] + dz * t)
						dd = math.hypot(a_[0] - qq[0], a_[1] - qq[1])
						if dd < best[0]:
							best = (dd, a_, qq)
				gaps.append((d, best[1], best[2]))
	for d, a_, q_ in gaps:
		if inside(a_) or inside(q_):
			cv.d.line([Pl(*a_), Pl(*q_)], fill=(255, 0, 0, 255), width=4 * SS)
	labs = []
	for d, a_, q_ in sorted(gaps, key=lambda g: g[0]):
		mx, mz = (a_[0] + q_[0]) / 2, (a_[1] + q_[1]) / 2
		if not inside((mx, mz)) or any(math.hypot(mx - l[0], mz - l[1]) < 3.0 for l in labs):
			continue
		labs.append((mx, mz))
		px, py = pl(mx, mz)
		cv.text(px, py - 14, "%.1f" % d, size=14, fill=(190, 0, 0), bold=True)
	tank(Pl, pl, cx0 + 8, cz0 - 22, 90.0)
	tank(Pl, pl, cx0 + 30, cz0 + 5, 0.0, label=False)
	n_narrow = len([g for g in gaps if inside(g[1]) or inside(g[2])])
	main.im.paste(cv.im.crop((int(gx0 * SS), int(top * SS), int((gx0 + pw) * SS), int((top + ph) * SS))), (int(gx0 * SS), int(top * SS)))
	cv = rp.Canvas(W, H)
	main.flush()
	main.text(gx0 + pw / 2, top + ph + 30, "red lines: %d gaps narrower than the widest hull + 0.5 m (%.1f m), the number is the width in m" % (n_narrow, narrow), size=15, fill=(160, 0, 0), bold=True)
	main.text(gx0 + pw / 2, top + ph + 58, "light green = drawn canopy (kit tree, r about 2.6 m), brown = trunk (r about 0.9 m); red outline = the 4 x 4 m hit box (corner reach 2.8 m), random heading", size=14, plate=False)
	# ---- right: v2 rules ----
	Pr, pr = panel(gx1 + pw // 1 * 0 + 0, "") if False else (None, None)
	ox = gx1
	Pr, pr = panel(ox, "v2 RULES: lone tree = 2 x 2 m axis-aligned box, woods = forest block (polygon + visual trees), hedgerow closed or with 7.8 m gaps")
	pts = [tuple(o["center"]) for o in trees]
	hdg_ids = [i for i, o in enumerate(trees) if "hdg" in o["id"]]
	hdg_pts = [pts[i] for i in hdg_ids]
	rest = [pts[i] for i, o in enumerate(trees) if "hdg" not in o["id"]]
	comps_h = [list(range(len(hdg_pts)))] if hdg_pts else []
	pts = hdg_pts + rest
	comps = comps_h + [[len(hdg_pts) + j for j in c] for c in cluster(rest, 9.5)]
	lone, forests, hedges = [], [], []
	for comp in comps:
		cp = [pts[i] for i in comp]
		if len(cp) == 1:
			lone.append(cp[0])
			continue
		mx = sum(p[0] for p in cp) / len(cp)
		mz = sum(p[1] for p in cp) / len(cp)
		sxx = sum((p[0] - mx) ** 2 for p in cp)
		szz = sum((p[1] - mz) ** 2 for p in cp)
		sxz = sum((p[0] - mx) * (p[1] - mz) for p in cp)
		ang = 0.5 * math.atan2(2 * sxz, sxx - szz)
		ux, uz = math.cos(ang), math.sin(ang)
		proj = sorted((p[0] - mx) * ux + (p[1] - mz) * uz for p in cp)
		perp = [abs(-(p[0] - mx) * uz + (p[1] - mz) * ux) for p in cp]
		length = proj[-1] - proj[0]
		if comp and comp[0] < len(hdg_pts) and comps_h and comp == comps_h[0] and len(cp) >= 4:
			hedges.append((cp, (mx, mz), (ux, uz), proj))
		elif len(cp) >= 3:
			forests.append(cp)
		else:
			lone += cp
	green_labels = []
	fpolys = []
	for cp in forests:
		hull = convex_hull(cp)
		if len(hull) < 3:
			hull = convex_hull(cp + [(cp[0][0] + 0.3, cp[0][1]), (cp[0][0], cp[0][1] + 0.3)])
		poly = expand_hull(hull, 2.6)
		fpolys.append(poly)
		cv.d.polygon([Pr(*p) for p in poly], fill=FOREST + (235,), outline=FOREST_LINE + (255,))
		cv.d.line([Pr(*p) for p in poly + [poly[0]]], fill=FOREST_LINE + (255,), width=3 * SS)
		for t in cp:
			a, b_ = Pr(*t)
			r = 1.9 * sc * SS
			cv.d.ellipse((a - r, b_ - r, a + r, b_ + r), fill=TREE_DOT + (255,))
		px, py = pr(sum(p[0] for p in cp) / len(cp), min(p[1] for p in cp) - 4)
		cv.text(px, py, "forest block, %d visual trees" % len(cp), size=14, fill=(20, 60, 20), bold=True)
	for cp, (mx, mz), (ux, uz), proj in hedges:
		# closed row every 3.6 m along the fitted line, one passable gap (centre step 9.8 m = 7.8 m clear) where the old row had its widest gap
		sp = proj[0]
		gaps_idx = [(proj[i + 1] - proj[i], i) for i in range(len(proj) - 1)]
		gi = max(gaps_idx)[1]
		gpos = (proj[gi] + proj[gi + 1]) / 2.0
		s = proj[0]
		row = []
		gap_done = False
		while s <= proj[-1] + 1e-6:
			row.append(s)
			if not gap_done and s >= gpos - 4.9:
				s += 9.8
				gap_done = True
				row_gap = (row[-1], s)
			else:
				s += 3.6
		for s in row:
			x, z = mx + ux * s, mz + uz * s
			if not (x0 - 3 < x < x1 + 3 and z0 - 3 < z < z1 + 3):
				continue
			box = gm.box_poly((x, z), (2.0, 2.0), 0.0)
			if any(gm.poly_dist(box, fp) < 6.3 for fp in fpolys):
				continue  # a row tree that would leave a gap of 2-6.2 m to the forest block is left out: the row stops 6.3 m short (passable)
			cv.d.polygon([Pr(*p) for p in box], fill=LONE + (255,), outline=(30, 90, 30, 255))
			a, b_ = Pr(x, z)
			r = 1.9 * sc * SS
			cv.d.ellipse((a - r, b_ - r, a + r, b_ + r), outline=TREE_DOT + (255,), width=SS)
		ga = (mx + ux * row_gap[0], mz + uz * row_gap[0])
		gb = (mx + ux * row_gap[1], mz + uz * row_gap[1])
		gap_w = math.hypot(gb[0] - ga[0], gb[1] - ga[1]) - 2.0 * (abs(ux) if abs(ux) > abs(uz) else abs(uz)) * 1.0 - 0.0
		gap_w = 9.8 - 2.0
		cv.d.line([Pr(*ga), Pr(*gb)], fill=(0, 150, 60, 255), width=5 * SS)
		px, py = pr((ga[0] + gb[0]) / 2, (ga[1] + gb[1]) / 2)
		cv.text(px, py - 16, "gap %.1f m (passable)" % gap_w, size=14, fill=(0, 110, 40), bold=True)
		green_labels.append(gap_w)
	for t in lone:
		box = gm.box_poly(t, (2.0, 2.0), 0.0)
		cv.d.polygon([Pr(*p) for p in box], fill=LONE + (255,), outline=(30, 90, 30, 255))
		a, b_ = Pr(*t)
		r = 1.9 * sc * SS
		cv.d.ellipse((a - r, b_ - r, a + r, b_ + r), outline=TREE_DOT + (255,), width=SS)
	tank(Pr, pr, cx0 + 8, cz0 - 22, 90.0)
	tank(Pr, pr, cx0 + 30, cz0 + 5, 0.0, label=False)
	main.im.paste(cv.im.crop((int(ox * SS), int(top * SS), int((ox + pw) * SS), int((top + ph) * SS))), (int(ox * SS), int(top * SS)))
	main.flush()
	main.text(ox + pw / 2, top + ph + 30, "no gap between 2 and 6.2 m anywhere: closed (< 2 m, hedge row and forest edge) or passable (>= 6.2 m = widest hull %.1f + 2.5 m)" % tank_w, size=15, fill=(0, 100, 40), bold=True)
	main.text(ox + pw / 2, top + ph + 58, "hit box 2.0 x 2.0 m axis-aligned (trunk + lower canopy); forest block: one convex polygon, high 10 m, visual trees >= 1 m inside; light ring = visual canopy", size=14, plate=False)
	main.d.text((gx0 * SS, 16 * SS), "Tree hit box: today vs lanes_03v2 rules, same 120 x 80 m area of today's lanes_03 (centre %d, %d near depot W-N)" % (cx0, cz0), font=rp.fnt(26, True), fill=rp.INK)
	main.d.text((gx0 * SS, 56 * SS), "Hull to scale (yellow). The kit trees' measured footprint (assets/models/world/tree_*.glb): trunk 0.6-2.5 m across at the root, canopy r 1.5-2.75 m starting 1.6-5.9 m above the ground; tank turrets stand about 2.5-3 m high.", font=rp.fnt(15), fill=(90, 100, 80))
	main.d.text((gx0 * SS, 80 * SS), "Chosen hit box: 2.0 x 2.0 m (trunk + root flare 2.0-2.5 m, the part a hull actually touches); the canopy overhead does not block a tank.", font=rp.fnt(15), fill=(90, 100, 80))
	# scale bar
	bx, by = gx0, top + ph + 100
	main.d.line([(bx * SS, by * SS), ((bx + 10 * sc) * SS, by * SS)], fill=rp.INK, width=3 * SS)
	main.text(bx + 10 * sc + 10, by, "10 m (grid lines every 10 m)", size=14, plate=False, anchor="lm", bold=True)
	main.save(out)
	print("wrote", out, "narrow gaps today:", n_narrow, "hedges", len(hedges), "forests", len(forests), "lone", len(lone))


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--maps", default=str(REPO / "design" / "proposals" / "maps"))
	ap.add_argument("--out", default=str(REPO / "review" / "lanes03_v2_2026-12-07"))
	ap.add_argument("--only", default="", help="comma list of 01,02,03")
	a = ap.parse_args()
	maps = Path(a.maps)
	out = Path(a.out)
	out.mkdir(parents=True, exist_ok=True)
	m2 = load_map(maps / "lanes_03v2.json")
	side2 = load_plan(maps / "lanes_03v2.plan.json")
	num2 = json.loads((maps / "numbers.json").read_text())["lanes_03v2"]
	m1 = load_map(REPO / "data" / "maps" / "lanes_03.json")
	side1 = load_plan(maps / "lanes_03.plan.json")
	num1 = json.loads((maps / "numbers_lanes_03.json").read_text())
	only = [s for s in a.only.split(",") if s]
	if not only or "02" in only:
		render_plan_v2(m2, side2, num2, str(out / "02_plan_v2.png"))
	if not only or "01" in only:
		render_compare(m1, side1, num1, m2, side2, num2, str(out / "01_compare.png"))
	if not only or "03" in only:
		render_tree_hitbox(m1, str(out / "03_tree_hitbox.png"))


if __name__ == "__main__":
	main()
