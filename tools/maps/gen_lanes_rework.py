#!/usr/bin/env python3
"""Plan-stage candidates for the lanes_02 rework (ADR 0055), round 2: lanes_03a "Island chain", lanes_03b "Braided
hidden roads", lanes_03c "River gorge".

Own work, Python 3 stdlib only. Helpers, the builder with asymmetric items, the checks, the drive grid, fairness and
numbers live in lanes_rework_lib.py; the builder, the checks and the serialiser come from gen_maps.py (untouched).
Writes, by default, into design/proposals/maps/:

  lanes_03a.json, lanes_03b.json, lanes_03c.json   real generator output (not live maps; they pass run_checks)
  lanes_03?.plan.json                              what a map JSON cannot hold: routes, openings, crossings, notes
  lanes_02.plan.json                               the same for today's map (derived by hand from its layout)
  numbers.json                                     geometry numbers per map incl. the west / east fairness table

Skeleton (lanes, HQ, spawn, heal point, bunkers, depots, approach cover) is point-symmetric. The inner area, the
openings, the flank routes and the dressing are authored per half (`with b.asym():`, not mirrored); the build fails
when the fairness check (lanes_rework_lib.fairness) finds the two teams more than 10 % apart.

Usage: python3 tools/maps/gen_lanes_rework.py [--out DIR] [--only lanes_03a|lanes_03b|lanes_03c]
The plans are rendered by tools/maps/render_proposal.py.
"""

import argparse
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
from lanes_rework_lib import *  # noqa: E402,F401,F403
from lanes_rework_lib import (RBuilder, Cfg, add_lanes, add_hq_heal, add_depot, house, lane_of, island, island_pts,  # noqa: E402
	grove, band, arc_wall, z_at, off, tangent_heading, fl, zflip, pmirror, plen, sample, extra_checks, run_all_checks,
	Grid, compute_numbers, format_numbers, finish_plan, plan_json, sym4, dist_to_pts)

REPO = gm.REPO
OUT_DEFAULT = REPO / "design" / "proposals" / "maps"


def blobs_pred(blobs):
	"""Predicate for grove(): inside any (x, z, r) disc."""
	return lambda x, z: any(math.hypot(x - bx, z - bz) <= br for bx, bz, br in blobs)


def point_along(pts, frac):
	"""Point at fraction `frac` of the polyline's length."""
	target = plen(pts) * frac
	run = 0.0
	for i in range(len(pts) - 1):
		seg = math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1])
		if run + seg >= target:
			t = (target - run) / seg if seg else 0.0
			return (pts[i][0] + (pts[i + 1][0] - pts[i][0]) * t, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t)
		run += seg
	return pts[-1]


def opening(oid, lane, half, lane_pts, x, to, clear=8.8, at=0.4):
	"""An opening from the lane at x into the inner area: straight connector from the lane to the point `to`; the
	marker sits `at` (fraction) along it, in the gap."""
	z = z_at(lane_pts, x)
	path = [(x, z), ((x + to[0]) / 2.0, (z + to[1]) / 2.0), to]
	return {"id": oid, "lane": lane, "half": half, "pos": point_along(path, at), "path": path, "clear": clear}


def screen_grove(b, prefix, track, lanes, excl, x0, x1, z0, z1):
	"""Hedgerow wood between a flank track and the lane: trees 10.5-26 m from the track on its lane side, only where the
	track runs within 52 m of a lane (cover against the lane, ADR 0055 round 3)."""
	tsamp = sample(track, 2.0)
	lsamp = []
	for lp in lanes:
		lsamp += sample(lp, 2.0)

	def dlane(p):
		return min(math.hypot(p[0] - q[0], p[1] - q[1]) for q in lsamp)

	tl = [(t, dlane(t)) for t in tsamp]

	def pred(x, z):
		d, dlq = min(((math.hypot(x - t[0], z - t[1]), dl) for t, dl in tl), key=lambda e: e[0])
		if d < 10.5 or d > 26.0 or dlq > 52.0:
			return False
		return dlane((x, z)) < dlq - 2.0

	return grove(b, prefix, pred, x0, x1, z0, z1, excl, spacing=9.6)


def hedgerow(b, prefix, track, lanes, excl):
	"""One row of trees every 9.6 m along the midline between a flank track and the nearest lane, wherever the track is
	23-52 m from it (a tree must stand >= 12 m from the lane and >= 10.5 m from the track)."""
	lsamp = []
	for lp in lanes:
		lsamp += sample(lp, 2.0)
	n, last = 0, None
	for p in sample(track, 1.0):
		q = min(lsamp, key=lambda t: (t[0] - p[0]) ** 2 + (t[1] - p[1]) ** 2)
		dq = math.hypot(p[0] - q[0], p[1] - q[1])
		if not 25.0 <= dq <= 52.0 or any(dist_to_pts(p, pts) < r for pts, r in excl):
			continue
		f = (dq - max(12.5, dq / 2.0)) / dq
		x, z = p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f
		if (last is not None and math.hypot(x - last[0], z - last[1]) < 9.6) or dist_to_pts((x, z), track) < 11.0:
			continue
		if b.tree("%s_%03d" % (prefix, n + 1), x, z, b.rng.uniform(0, 90)):
			n += 1
			last = (x, z)
	return n


def bunker_excl(cfg, r=36.0):
	bx = cfg.bunker_x
	return [([(bx, -18)], r), ([(bx, 18)], r), ([(-bx, -18)], r), ([(-bx, 18)], r)]


# --------------------------------------------------------------------------------------------------------------
# candidate A: lanes_03a "Island chain"
# --------------------------------------------------------------------------------------------------------------
NOTE_A = (
	"Plan candidate A for the lanes_02 rework (ADR 0055, round 3), 770 x 380 m, 5v5, all values estimated. Two wave "
	"lanes only, bent, point-symmetric skeleton (lanes, HQ, spawn, heal point, bunkers, depots + pillboxes, approach "
	"cover); the lanes leave the HQ as one stem between the two bunkers and fork east of it. The land between the lanes "
	"is an island chain (Battleships): 16 irregular 12 m cliff islands (8 per half) and a ruin at the centre, gaps "
	"18-30 m; from a lane you see only into the gap in front of you and every gap is a choke. Three lane openings per "
	"lane per half, one centre crossing. A flank track per lane (north = the west team's sneak leg, south = the east "
	"team's) leaves the lane forward of the HQ bunkers, runs behind the depots out of every depot ring with a hedgerow "
	"wood between it and the lane, and ends at the enemy's lane mouth. Deliberately asymmetric per half: the island "
	"shapes and positions, the openings, the ruin clearing (west) and pond pocket (east), the flank track shape and "
	"the dressing. The heal point stands 50 m behind each HQ, offset 27 m to one side, in a cliff horseshoe open toward "
	"the HQ. Generated by tools/maps/gen_lanes_rework.py: edit the generator, not this file."
)

LANE_A = [(-285, 0), (-236, 0), (-226, -42), (-218, -86), (-200, -112), (-140, -122), (-80, -100), (-30, -70)]
# islands, north side (cx, cz, rx, rz, rot); the south side of a half is the z-flip
ISL_A_W = [(-174, -72, 24, 14, 14), (-106, -82, 22, 14, -10), (-46, -52, 20, 11, 25), (-140, -24, 26, 14, 8)]
ISL_A_E = [(178, -76, 22, 15, -16), (106, -80, 24, 13, 8), (44, -52, 18, 12, -22), (134, -26, 24, 15, -12)]


def build_03a():
	lane_n = LANE_A + [(-x, z) for x, z in reversed(LANE_A)]
	cfg = Cfg(-300, lane_n, -140)
	b = RBuilder("lanes_03a", "Lanes 03a Island chain (5v5, plan)", (-385, -190), (385, 190), NOTE_A)
	add_lanes(b, cfg)
	add_hq_heal(b, cfg)
	for tag, s, label in (("n", -1, "Depot N"), ("s", 1, "Depot S")):
		add_depot(b, cfg, tag, s, label)
		lane = lane_of(cfg, s)
		hx, hz = off(lane, -188, s * 19.0)  # approach cover, 48 m before the depot (skeleton)
		house(b, "house_w_%s_a" % tag, hx, hz, 12, 12, tangent_heading(lane, -188))
	lane_s = zflip(lane_n)

	# flank tracks (plan only): the north track runs from the west lane mouth (forward of the bunkers) behind both depots
	# to the east lane mouth (the sneak leg of the west team); the south track is its point mirror (the east team's)
	flank_w = [(-228, z_at(lane_n, -228)), (-246, -60), (-251, -96), (-244, -130), (-222, -160), (-190, -172), (-150, -176),
		(-110, -170), (-70, -162), (-30, -152)]
	flank_e = [(30, -152), (70, -160), (110, -170), (150, -174), (186, -170), (218, -162), (244, -126), (254, -92),
		(250, -60), (228, z_at(lane_n, 228))]
	flank_n = flank_w + flank_e
	plan = {"routes": [], "crossings": [], "openings": [], "notes": []}
	plan["routes"].append({"id": "flank_n", "name": "Flank track (sneak leg)", "kind": "flank", "pts": flank_n, "group": "flank"})
	plan["routes"].append({"id": "flank_s", "name": "Flank track (sneak leg)", "kind": "flank", "pts": pmirror(flank_n), "group": "flank"})

	# openings (lane -> gap between islands), west and east at different x; three per lane per half
	ow = [(-224, (-198, -50)), (-139, (-139, -52)), (-75, (-75, -44))]
	oe = [(222, (200, -46)), (143, (143, -52)), (72, (72, -40))]
	for half, lst in (("w", ow), ("e", oe)):
		for i, (x, to) in enumerate(lst):
			plan["openings"].append(opening("o_%s_n%d" % (half, i + 1), "n", half, lane_n, x, to, at=0.5))
			plan["openings"].append(opening("o_%s_s%d" % (half, i + 1), "s", half, lane_s, x, (to[0], -to[1]), at=0.5))

	# streets through the island web (plan): they join the openings; one centre crossing joins both lanes
	street_w = [(-198, -50), (-170, -50), (-139, -52), (-120, -53), (-96, -48), (-75, -44), (-62, -30), (-36, -24), (-22, -18)]
	street_e = [(200, -46), (178, -50), (143, -52), (112, -52), (88, -46), (72, -40), (58, -26), (30, -22), (22, -18)]
	for h, st in (("w", street_w), ("e", street_e)):
		plan["routes"].append({"id": "street_%s_n" % h, "name": "Island street", "kind": "inner", "pts": st, "group": "street"})
		plan["routes"].append({"id": "street_%s_s" % h, "name": "Island street", "kind": "inner", "pts": zflip(st), "group": "street"})
	centre = [(0, z_at(lane_n, 0)), (-18, -30), (-18, 30), (0, -z_at(lane_n, 0))]
	plan["routes"].append({"id": "centre_x", "name": "Centre crossing", "kind": "crossing", "pts": centre, "group": "centre"})
	b.box("ruin_mid", "ruin", 0, 0, 14, 10, 0, "high", 4.0, mirror=False)  # the centre gaps (19 m each side) stay chokes

	# --- asymmetric detail: islands, ruin clearing (west), pond pocket (east), woods, dressing -------------------
	with b.asym():
		for half, tbl in (("w", ISL_A_W), ("e", ISL_A_E)):
			for tag, s in (("n", -1), ("s", 1)):
				for i, (cx, cz, rx, rz, rot) in enumerate(tbl):
					island(b, "isl_%s_%s_%d" % (half, tag, i + 1), cx, fl(s, cz), rx, rz, rot if s < 0 else -rot)
		for i, (x, z, w, d) in enumerate([(-98, -9, 14, 1.8), (-98, 9, 14, 1.8), (-106, 0, 1.8, 16), (-80, 12, 8, 1.8)]):
			b.box("ruin_w_%d" % (i + 1), "ruin", x, z, w, d, 0, "high", 4.0)
		b.poly("pond_e", "river", island_pts(100, 4, 20, 11, 10, 8), None, 0.0, terrain="water")
		for tag, s in (("n", -1), ("s", 1)):
			house(b, "barn_w_%s" % tag, -166, fl(s, -150), 16, 11, 0, 7.0, "barn")
			house(b, "house_w_%s_f1" % tag, -100, fl(s, -143), 12, 12, 8)
			house(b, "barn_e_%s" % tag, 170, fl(s, -150), 18, 11, 0, 7.0, "barn")
			house(b, "house_e_%s_f1" % tag, 116, fl(s, -148), 12, 12, -6)
			b.ground("village_w_%s" % tag, "village", -166, fl(s, -148), 70, 44)
			b.ground("field_w_%s" % tag, "field", -86, fl(s, -138), 110, 44)
			b.ground("woods_w_%s" % tag, "woods_floor", -168, fl(s, -52), 56, 40)
			b.ground("village_e_%s" % tag, "village", 172, fl(s, -148), 76, 44)
			b.ground("field_e_%s" % tag, "field", 64, fl(s, -138), 100, 44)
			b.ground("woods_e_%s" % tag, "woods_floor", 122, fl(s, -52), 50, 40)
		b.ground("field_w_mid", "field", -90, 0, 60, 70)
		b.ground("mud_e_pond", "mud", 100, 4, 70, 36)
		excl = bunker_excl(cfg) + [(o["path"], 11.0) for o in plan["openings"]] + [(r["pts"], 10.0) for r in plan["routes"] if r["kind"] != "flank"]
		excl += [(centre, 11.0)]
		grove(b, "tree_e_pond", blobs_pred([(100, 4, 40)]), 55, 150, -40, 45, excl)
		grove(b, "tree_w_edge", blobs_pred([(-168, -50, 26), (-168, 50, 26), (-62, -28, 20), (-62, 28, 20)]), -200, -30, -80, 80, excl)
		grove(b, "tree_e_edge", blobs_pred([(122, -50, 22), (122, 50, 22), (202, -36, 20), (202, 36, 20), (30, -28, 16), (30, 28, 16)]), 10, 220, -80, 80, excl)
		# hedgerow woods between the flank tracks and the lanes
		hedgerow(b, "tree_hdg_n", flank_n, [lane_n, lane_s], excl)
		hedgerow(b, "tree_hdg_s", pmirror(flank_n), [lane_n, lane_s], excl)
		screen_grove(b, "tree_scr_n", flank_n, [lane_n, lane_s], excl, -262, 262, -190, 0)
		screen_grove(b, "tree_scr_s", pmirror(flank_n), [lane_n, lane_s], excl, -262, 262, 0, 190)

	plan["crossings"] = [
		{"n": 1, "label": "lane gap", "marks": [o["pos"] for o in plan["openings"]], "path": plan["openings"][1]["path"], "lane_to_lane": False},
		{"n": 2, "label": "centre crossing", "marks": [(-18, 0)], "path": centre},
		{"n": 3, "label": "flank mouth", "marks": [flank_w[0], (flank_w[0][0], -flank_w[0][1]), (228, z_at(lane_n, 228)), (-228, -z_at(lane_n, 228))]},
	]
	plan["notes"] = [
		{"pos": (-98, 0), "text": "ruin clearing"},
		{"pos": (100, 4), "text": "pond pocket"},
		{"pos": (-166, -150), "text": "farmyard"},
		{"pos": (-139, -158), "text": "pillbox covers the track"},
	]
	plan["side_objective"] = {"pos": (6, -30), "text": "possible side objective: central delivery spot"}
	plan["box_notes"] = ["Flank mouths leave the lane at x +-228, forward of the HQ bunkers (x +-248): the bunker pair covers them.",
		"North track = the west team's sneak leg, south = the east team's; both stay >= 30 m from every depot point."]
	return b, plan, cfg, [("isl_", 18.0)]


# --------------------------------------------------------------------------------------------------------------
# candidate B: lanes_03b "Braided hidden roads"
# --------------------------------------------------------------------------------------------------------------
NOTE_B = (
	"Plan candidate B for the lanes_02 rework (ADR 0055, round 3), 770 x 350 m, 5v5, all values estimated. Two wave "
	"lanes only, bent, point-symmetric skeleton; the lanes leave the HQ as one stem between the two bunkers. 12 m cliff "
	"walls follow the lane bend (woods where the lanes bow out); between them two hidden roads (north and south) run "
	"either side of a central ridge chain and cross over at three cross-cuts per half; every lane has three openings "
	"per half into the roads; the 20 m home throat leads into both roads from the lane stem. A flank track per lane "
	"(north = the west team's sneak leg, south = the east team's) leaves the lane forward of the HQ bunkers, runs behind "
	"the depots and pillboxes out of every depot ring with a hedgerow wood between it and the lane, and ends at the "
	"enemy's lane mouth. Deliberately asymmetric per half: wall pieces, opening and cross-cut positions, ridge pieces, "
	"the ruined-barn clearing (west) and the quarry pocket (east), the flank track shape, the dressing. Generated by "
	"tools/maps/gen_lanes_rework.py: edit the generator, not this file."
)
LANE_B = [(-285, 0), (-236, 0), (-226, -42), (-205, -98), (-140, -112), (-80, -92), (-30, -62)]
# per half: sign of x, wall bow factor, lane openings, cross-cut x, ridge pieces (cx, rx), ridge z shift
HALF_B = {
	"w": {"sx": -1, "k": 0.10, "gaps": [-160, -108, -62], "cuts": [-140, -85, -42], "ridge": [(-171, 22), (-112.5, 16.5), (-63.5, 10.5)], "dz": 2.5},
	"e": {"sx": 1, "k": 0.12, "gaps": [170, 118, 70], "cuts": [132, 80, 40], "ridge": [(172, 21), (106, 15), (60, 9)], "dz": -2.5},
}


def build_03b():
	lane_n = LANE_B + [(-x, z) for x, z in reversed(LANE_B)]
	cfg = Cfg(-300, lane_n, -140)
	b = RBuilder("lanes_03b", "Lanes 03b Braided hidden roads (5v5, plan)", (-385, -175), (385, 175), NOTE_B)
	add_lanes(b, cfg)
	add_hq_heal(b, cfg)
	for tag, s, label in (("n", -1, "Depot N"), ("s", 1, "Depot S")):
		add_depot(b, cfg, tag, s, label)
		lane = lane_of(cfg, s)
		hx, hz = off(lane, -188, s * 19.0)
		house(b, "house_w_%s_a" % tag, hx, hz, 12, 12, tangent_heading(lane, -188))
	T = 10.0

	def hw(h, x):
		"""Inner half width of the roads at x (m): bows with the lane, 10 m at the home throat (x = +-215)."""
		d = HALF_B[h]
		ax = abs(x)
		w = 30.0 + d["k"] * (abs(z_at(lane_n, x)) - 62.0)
		if ax > 185.0:
			w = 10.0 + (w - 10.0) * max(0.0, (215.0 - ax) / 30.0)
		return w

	def road_c(h, x, s):
		return (s * hw(h, x) + HALF_B[h]["dz"] + s * 11.0) / 2.0

	plan = {"routes": [], "crossings": [], "openings": [], "notes": []}
	lane_s = zflip(lane_n)
	for h, d in HALF_B.items():
		sx = d["sx"]
		x_in, x_out = (-215.0, -25.0) if sx < 0 else (25.0, 215.0)
		edges = sorted(d["gaps"])
		ranges, a = [], min(x_in, x_out)
		for g in edges:
			ranges.append((a, g - 10.0))
			a = g + 10.0
		ranges.append((a, max(x_in, x_out)))
		d["ranges"] = [(r0, r1) for r0, r1 in ranges if r1 - r0 > 6]
		# roads start on the lane stem at x = +-242 (the home throat), cross-cuts and openings (plan)
		for tag, s_ in (("n", -1), ("s", 1)):
			us = [242.0, 213.0, 203.0, 188.0] + [u for u in range(175, 29, -12)]
			zs_ = [0.0, 0.0, s_ * 8.0, s_ * 20.0] + [road_c(h, sx * u, s_) for u in range(175, 29, -12)]
			plan["routes"].append({"id": "road_%s_%s" % (h, tag), "name": "Hidden road", "kind": "inner",
				"pts": [(sx * u, z) for u, z in zip(us, zs_)], "group": "road"})
		for i, cx in enumerate(sorted(d["cuts"])):
			plan["routes"].append({"id": "cut_%s_%d" % (h, i + 1), "name": "Cross-cut", "kind": "inner",
				"pts": [(cx, road_c(h, cx, -1)), (cx, road_c(h, cx, 1))], "group": "cut"})
		for i, gx in enumerate(d["gaps"]):
			for tag, s, lp in (("n", -1, lane_n), ("s", 1, lane_s)):
				zc = road_c(h, gx, s)
				zl = z_at(lp, gx)
				frac = (abs(zl) - (hw(h, gx) + 5.0)) / max(1.0, abs(zl) - abs(zc))
				plan["openings"].append(opening("o_%s_%s%d" % (h, tag, i + 1), tag, h, lp, gx, (gx, zc), at=frac))
	# flank tracks (plan): north = the west team's sneak leg from its lane mouth to the east lane mouth, south = point mirror
	flank_w = [(-228, z_at(lane_n, -228)), (-246, -62), (-252, -100), (-240, -134), (-216, -156), (-190, -168), (-150, -169),
		(-110, -164), (-70, -154), (-30, -142)]
	flank_e = [(10, -140), (52, -150), (92, -162), (134, -167), (172, -162), (208, -156), (238, -126), (250, -92),
		(246, -58), (228, z_at(lane_n, 228))]
	flank_n = flank_w + flank_e
	plan["routes"].append({"id": "flank_n", "name": "Flank track (sneak leg)", "kind": "flank", "pts": flank_n, "group": "flank"})
	plan["routes"].append({"id": "flank_s", "name": "Flank track (sneak leg)", "kind": "flank", "pts": pmirror(flank_n), "group": "flank"})
	finish_plan(plan)

	with b.asym():
		for h, d in HALF_B.items():
			sx = d["sx"]
			for tag, s in (("n", -1), ("s", 1)):
				fi = lambda x, s=s, h=h: s * hw(h, x)
				fo = lambda x, s=s, h=h: s * (hw(h, x) + T)
				for k, (r0, r1) in enumerate(d["ranges"]):
					band(b, "cliff_%s_%s_%d" % (h, tag, k + 1), fi, fo, r0, r1)
			for k, (cx, rx) in enumerate(d["ridge"]):
				island(b, "ridge_%s_%d" % (h, k + 1), cx, d["dz"], rx, 11.0, 4.0 * sx, 6)
		for tag, s in (("n", -1), ("s", 1)):
			arc_wall(b, "quarry_e_%s" % tag, 146, fl(s, -70), 8.0, 14.0, 320.0 if s < 0 else 140.0, 580.0 if s < 0 else 400.0)
			for i, (x, z, w, dd, hd) in enumerate([(-130, -87, 16, 2, 0), (-137, -80, 2, 12, 0), (-123, -78, 2, 8, 0)]):
				b.box("ruin_w_%s_%d" % (tag, i + 1), "ruin", x, fl(s, z), w, dd, hd, "high", 4.0)
			house(b, "house_w_%s_f1" % tag, -104, fl(s, -132), 12, 12, 8)
			house(b, "house_e_%s_f1" % tag, 112, fl(s, -134), 12, 12, -10)
			b.ground("village_w_%s" % tag, "village", -190, fl(s, -138), 80, 50)
			b.ground("field_w_%s" % tag, "field", -92, fl(s, -138), 110, 44)
			b.ground("woods_w_%s" % tag, "woods_floor", -140, fl(s, -58), 150, 56)
			b.ground("mud_w_%s" % tag, "mud", -130, fl(s, -80), 30, 22)
			b.ground("village_e_%s" % tag, "village", 200, fl(s, -142), 70, 50)
			b.ground("field_e_%s" % tag, "field", 100, fl(s, -142), 120, 44)
			b.ground("woods_e_%s" % tag, "woods_floor", 130, fl(s, -58), 150, 56)
		b.ground("field_w_mid", "field", -10, 0, 40, 40)
		b.ground("mud_e_mid", "mud", 20, 0, 24, 24)
		excl = bunker_excl(cfg) + [(o["path"], 12.5) for o in plan["openings"]] + [([(-130, -80)], 21.0), ([(-130, 80)], 21.0), ([(146, -70)], 22.0), ([(146, 70)], 22.0)]
		for h, d in HALF_B.items():
			sx = d["sx"]
			for tag, s in (("n", -1), ("s", 1)):
				lane = lane_n if s < 0 else lane_s

				def pred(x, z, s=s, h=h, lane=lane):
					a = z_at(lane, x) - s * 12.0
					c = s * (hw(h, x) + T) + s * 9.0
					return min(a, c) <= z <= max(a, c) and 26 <= abs(x) <= 226
				grove(b, "tree_%s_%s" % (h, tag), pred, 26 if sx > 0 else -226, 226 if sx > 0 else -26, -120, 120, excl)
		hedgerow(b, "tree_hdg_n", flank_n, [lane_n, lane_s], excl)
		hedgerow(b, "tree_hdg_s", pmirror(flank_n), [lane_n, lane_s], excl)
		screen_grove(b, "tree_scr_n", flank_n, [lane_n, lane_s], excl, -262, 262, -175, 0)
		screen_grove(b, "tree_scr_s", pmirror(flank_n), [lane_n, lane_s], excl, -262, 262, 0, 175)
	plan["crossings"] = [
		{"n": 1, "label": "wall gap", "marks": [o["pos"] for o in plan["openings"]], "path": plan["openings"][1]["path"], "lane_to_lane": False},
		{"n": 2, "label": "cross-cut", "marks": [(cx, 0) for h in HALF_B.values() for cx in h["cuts"]],
			"path": [(-108, z_at(lane_n, -108)), (-108, road_c("w", -108, -1)), (-85, road_c("w", -85, -1)), (-85, road_c("w", -85, 1)),
				(-108, road_c("w", -108, 1)), (-108, z_at(lane_s, -108))]},
		{"n": 3, "label": "home throat", "marks": [(-215, 0), (215, 0)], "lane_to_lane": False,
			"path": [(-242, 0), (-213, 0), (-196, -15), (-175, road_c("w", -175, -1)), (-140, road_c("w", -140, -1)), (-85, road_c("w", -85, -1)), (-42, road_c("w", -42, -1))]},
		{"n": 4, "label": "flank mouth", "marks": [flank_w[0], (flank_w[0][0], -flank_w[0][1]), (228, z_at(lane_n, 228)), (-228, -z_at(lane_n, 228))]},
	]
	plan["notes"] = [
		{"pos": (-130, -80), "text": "ruined barn clearing"},
		{"pos": (146, -70), "text": "quarry pocket"},
		{"pos": (-139, -148), "text": "pillbox covers the track"},
		{"pos": (-112, 0), "text": "ridge chain"},
	]
	plan["side_objective"] = {"pos": (0, 0), "text": "possible side objective: central clearing"}
	plan["box_notes"] = ["Flank mouths leave the lane at x +-228, forward of the HQ bunkers (x +-248): the bunker pair covers them.",
		"North track = the west team's sneak leg, south = the east team's; both stay >= 30 m from every depot point."]
	finish_plan(plan)
	return b, plan, cfg, []


# --------------------------------------------------------------------------------------------------------------
# candidate C: lanes_03c "River gorge"
# --------------------------------------------------------------------------------------------------------------
NOTE_C = (
	"Plan candidate C for the lanes_02 rework (ADR 0055, round 3), 830 x 380 m, 5v5, all values estimated. Two wave "
	"lanes only, S-curves along the outer sides, point-symmetric skeleton; the lanes leave the HQ as one stem between "
	"the two bunkers. A river (26 m wide, gentle meander, ending in a pond at each end) runs east-west through the "
	"middle inside a real gorge: 12 m cliff banks 17 m from the water on both sides, the bank track between cliff and "
	"water, and a second path (the high path) in the woods behind the cliff, linked to the bank track at the 24 m "
	"openings (three per lane per half). Crossings: the bridge at the centre (fast) and two fords at different x (west "
	"x = -135, east x = +105), each with one row of tank traps leaving an 8 m gap (the deliberate low obstacles: one "
	"tank at a time, a slow risky crossing). Each lane has a village loop on its own half with an open bypass track "
	"~1.3x longer. Deliberately asymmetric per half: river pieces and ford positions, bank pieces and opening positions, "
	"the villages, bypass shapes and dressing. Generated by tools/maps/gen_lanes_rework.py: edit the generator, not "
	"this file."
)
LANE_C = [(-315, 0), (-266, 0), (-256, -40), (-215, -110), (-165, -115), (-110, -100), (-60, -125)]
HALF_C = {
	"w": {"sx": -1, "gaps": [-190, -135, -70], "ford": -135, "bank": (-205, -25), "outer": [-102, -89, -76], "inner": [-102, -36],
		"bypass": [(-132, None), (-130, -124), (-112, -144), (-84, -154), (-58, -152), (-38, -140), (-22, None)], "barn": (-242, -152)},
	"e": {"sx": 1, "gaps": [182, 105, 66], "ford": 105, "bank": (25, 198), "outer": [72, 86, 100], "inner": [96, 40],
		"bypass": [(134, None), (134, -128), (118, -148), (90, -158), (60, -150), (40, -138), (22, None)], "barn": (238, -148)},
}


def river_c(x):
	"""Centre line z of the river of lanes_03c (odd in x, so the river is point-symmetric)."""
	return 10.0 * math.sin(math.pi * x / 110.0)


def build_03c():
	lane_n = LANE_C + [(0, -110)] + [(-x, z) for x, z in reversed(LANE_C)]
	cfg = Cfg(-330, lane_n, -165)
	b = RBuilder("lanes_03c", "Lanes 03c River gorge (5v5, plan)", (-415, -190), (415, 190), NOTE_C)
	add_lanes(b, cfg)
	add_hq_heal(b, cfg)
	lane_s = zflip(lane_n)
	for tag, s, label in (("n", -1, "Depot N"), ("s", 1, "Depot S")):
		add_depot(b, cfg, tag, s, label)
		lane = lane_of(cfg, s)
		hx, hz = off(lane, -205, s * 19.0)
		house(b, "house_w_%s_a" % tag, hx, hz, 12, 12, tangent_heading(lane, -205))
	# symmetric: a round pond closes the river at each end, the bridge (deck once, rails mirrored)
	cp = river_c(-215.0)
	b.poly("pond_w", "river", [(-215, cp - 13), (-222, cp - 14), (-233, cp - 14), (-241, cp - 7), (-245, cp), (-241, cp + 7),
		(-233, cp + 14), (-222, cp + 14), (-215, cp + 13)], None, 0.0, terrain="water")
	b.ground("bridge_deck", "bridge", 0, 0, 12, 34, mirror=False)
	b.box("rail_w", "bridge_rail", -6.6, 0, 0.8, 22, 0, "low", 1.0)

	def fa(x):
		return river_c(x) - 13.0

	def fb(x):
		return river_c(x) + 13.0

	def bank_z(x, s):
		return river_c(x) + s * (21.0 + 0.3 * max(0.0, abs(x) - 200.0))  # the bank track, 8 m from the water edge (bends away from the ponds)

	def high_z(x, s):
		return river_c(x) + s * 52.0  # the high path in the woods behind the cliff

	plan = {"routes": [], "crossings": [], "openings": [], "notes": []}
	mouth = (-256.0, z_at(lane_n, -256.0))
	xs = list(range(-250, 251, 25))
	bank_n = [mouth] + [(float(x), bank_z(x, -1)) for x in xs] + [(-mouth[0], mouth[1])]
	high_n = [mouth, (-246.0, -50.0)] + [(float(x), high_z(x, -1)) for x in range(-235, 236, 25)] + [(246.0, -50.0), (-mouth[0], mouth[1])]
	plan["routes"].append({"id": "bank_n", "name": "Bank track", "kind": "inner", "pts": bank_n, "group": "bank"})
	plan["routes"].append({"id": "bank_s", "name": "Bank track", "kind": "inner", "pts": pmirror(bank_n), "group": "bank"})
	plan["routes"].append({"id": "high_n", "name": "High path (woods)", "kind": "inner", "pts": high_n, "group": "high"})
	plan["routes"].append({"id": "high_s", "name": "High path (woods)", "kind": "inner", "pts": pmirror(high_n), "group": "high"})
	for h, d in HALF_C.items():
		for tag, s, lp in (("n", -1, lane_n), ("s", 1, lane_s)):
			for i, gx in enumerate(d["gaps"]):
				zl, zb = z_at(lp, gx), bank_z(gx, s)
				zg = river_c(gx) + s * 34.5
				plan["openings"].append(opening("o_%s_%s%d" % (h, tag, i + 1), tag, h, lp, gx, (gx, zb), clear=7.5, at=abs(zl - zg) / max(1.0, abs(zl - zb))))
			byp = [(x, z_at(lp, x) if z is None else fl(s, z)) for x, z in d["bypass"]]
			plan["routes"].append({"id": "bypass_%s_%s" % (h, tag), "name": "Bypass", "kind": "loop", "pts": byp, "group": "bypass"})
	plan["routes"].append({"id": "bridge_n", "name": "Bridge", "kind": "crossing", "group": "bridge", "clear": 5.5,
		"pts": [(0, z_at(lane_n, 0)), (0, -18), (0, 18), (0, -z_at(lane_n, 0))]})
	for h, d in HALF_C.items():
		xf = float(d["ford"])
		plan["routes"].append({"id": "ford_%s" % h, "name": "Ford", "kind": "crossing", "group": "ford", "clear": 3.8,
			"pts": [(xf, bank_z(xf, -1)), (xf, -16), (xf, river_c(xf)), (xf, 16), (xf, bank_z(xf, 1))]})
	finish_plan(plan)

	with b.asym():
		for h, d in HALF_C.items():
			sx = d["sx"]
			xf = d["ford"]
			if sx < 0:
				band(b, "river_w_a", fa, fb, -215, xf - 12, look="river", height_m=0.0, terrain="water", step=24.0, height=None)
				band(b, "river_w_b", fa, fb, xf + 12, -6, look="river", height_m=0.0, terrain="water", step=24.0, height=None)
			else:
				band(b, "river_e_a", fa, fb, 6, xf - 12, look="river", height_m=0.0, terrain="water", step=24.0, height=None)
				band(b, "river_e_b", fa, fb, xf + 12, 215, look="river", height_m=0.0, terrain="water", step=24.0, height=None)
			zt = river_c(float(xf))
			b.ground("ford_%s" % h, "ford", xf, zt, 24, 30)
			b.box("traps_ford_%s_a" % h, "tank_traps", xf - 7.75, zt, 7.5, 1.5, 0, "low", 1.0)
			b.box("traps_ford_%s_b" % h, "tank_traps", xf + 7.75, zt, 7.5, 1.5, 0, "low", 1.0)
			# the gorge: cliff banks 17 m from the water (inner face), 9 m thick, the openings cut out
			x0, x1 = d["bank"]
			edges = sorted(d["gaps"])
			ranges, a = [], x0
			for g in edges:
				ranges.append((a, g - 12.0))
				a = g + 12.0
			ranges.append((a, x1))
			for tag, s in (("n", -1), ("s", 1)):
				lp = lane_n if s < 0 else lane_s
				for k, (r0, r1) in enumerate([r for r in ranges if r[1] - r[0] > 6]):
					band(b, "bank_%s_%s_%d" % (h, tag, k + 1), lambda x, s=s: river_c(x) + s * 30.0,
						lambda x, s=s: river_c(x) + s * 39.0, r0, r1)
				for i, x in enumerate(d["outer"]):
					hx, hz = off(lp, x, s * 17.0)
					house(b, "house_%s_%s_o%d" % (h, tag, i + 1), hx, hz, 11, 11, tangent_heading(lp, x))
				for i, x in enumerate(d["inner"]):
					hx, hz = off(lp, x, -s * 15.5)
					house(b, "house_%s_%s_i%d" % (h, tag, i + 1), hx, hz, 11, 12, tangent_heading(lp, x))
				bx, bz = d["barn"]
				house(b, "barn_%s_%s" % (h, tag), bx, fl(s, bz), 16, 11, 0, 7.0, "barn")
				b.ground("village_%s_%s" % (h, tag), "village", sum(d["outer"]) / 3.0, fl(s, -108), 70, 52)
				b.ground("field_%s_%s" % (h, tag), "field", sum(d["outer"]) / 3.0, fl(s, -146), 120, 46)
				b.ground("woods_%s_%s" % (h, tag), "woods_floor", sx * 120, fl(s, -66), 200, 44)
		hp, bn = high_n, bank_n
		excl = bunker_excl(cfg) + [(o["path"], 12.5) for o in plan["openings"]] + [(bn, 10.5), (pmirror(bn), 10.5), (hp, 10.5), (pmirror(hp), 10.5)]
		excl += [([(0, -108), (0, -18)], 12.0), ([(0, 108), (0, 18)], 12.0)]
		for h, d in HALF_C.items():
			sx = d["sx"]
			for tag, s in (("n", -1), ("s", 1)):
				lp = lane_n if s < 0 else lane_s

				def pred(x, z, s=s, lp=lp):
					a = z_at(lp, x) - s * 14.0
					c = river_c(x) + s * 48.0
					return min(a, c) <= z <= max(a, c)
				grove(b, "tree_%s_%s" % (h, tag), pred, 28 if sx > 0 else -236, 236 if sx > 0 else -28, -100, 100, excl)
				cx, cz = off(lp, d["outer"][0] - 52, s * 44.0)
				b.copse("tree_%s_c_%s" % (h, tag), cx, cz, 3)
		b.ground("mud_a", "mud", 0, 0, 40, 20, mirror=False)

	plan["crossings"] = [
		{"n": 1, "label": "bridge", "marks": [(0, 0)], "path": [(0, z_at(lane_n, 0)), (0, -18), (0, 18), (0, -z_at(lane_n, 0))], "clear": 5.5},
		{"n": 2, "label": "ford (8 m gap)", "marks": [(-135, river_c(-135.0)), (105, river_c(105.0))],
			"path": [(-135, z_at(lane_n, -135)), (-135, bank_z(-135, -1)), (-135, -16), (-135, river_c(-135.0)), (-135, 16), (-135, bank_z(-135, 1)),
				(-135, z_at(lane_s, -135))], "clear": 3.8},
		{"n": 3, "label": "gorge opening", "marks": [o["pos"] for o in plan["openings"]], "path": plan["openings"][1]["path"], "lane_to_lane": False},
	]
	plan["notes"] = [
		{"pos": (-76, -112), "text": "village street"},
		{"pos": (-84, -170), "text": "open bypass"},
		{"pos": (-232, cp), "text": "pond"},
		{"pos": (-100, -66), "text": "woods behind the cliff"},
		{"pos": (-80, -38), "text": "cliff bank"},
	]
	plan["side_objective"] = {"pos": (0, -50), "text": "possible side objective: bridge head"}
	wf, ef = -135.0, 105.0
	wd, ed = 165.0, 165.0
	plan["box_notes"] = [
		"Ford gap 8 m: one tank at a time, bot jam risk.",
		"Ford asymmetry (deliberate): west ford 30 m from the west depots, east ford 60 m from the east depots. Fair: each ford "
		"is 330 m on the lane axis from the own plus the enemy depots (30 + 300 vs 60 + 270), the lane-to-bank links are similar "
		"(%d vs %d m) and the measured crossing times are within 10 %% (fairness table)." % (
			round(abs(z_at(lane_n, wf) - bank_z(wf, -1))), round(abs(z_at(lane_n, ef) - bank_z(ef, -1)))),
		"Flank / bank: bank track %d m from the water, cliff 17 m, high path 52 m behind it, linked at the openings." % 8]
	del wd, ed
	finish_plan(plan)
	return b, plan, cfg, []


# --------------------------------------------------------------------------------------------------------------
# lanes_02 (today), plan derived by hand from its layout, for the same numbers
# --------------------------------------------------------------------------------------------------------------
def plan_lanes_02(m):
	lane_n = [tuple(p) for p in m["lanes"][0]["points"]]
	inner = [(-245, 0), (-175, 8), (-70, 8), (70, -8), (175, -8), (245, 0)]
	plan = {"routes": [{"id": "inner", "name": "Hidden road", "kind": "inner", "pts": inner, "group": "inner"}],
		"openings": [], "notes": [],
		"crossings": [
			{"n": 1, "label": "Throat from home", "marks": [(-175, 8), (175, -8)], "path": [(-245, 0), (-175, 8), (-70, 8),
				(0, 0)], "lane_to_lane": False},
			{"n": 2, "label": "Wall gaps x +-80", "marks": [(-80, -20), (-80, 36), (80, -36), (80, 20)],
				"path": [(-80, -75), (-80, 8), (-80, 75)]},
			{"n": 3, "label": "Centre clearing", "marks": [(0, 0)], "path": [(0, -75), (0, 0), (0, 75)]},
		]}
	for half, x in (("w", -80), ("e", 80)):
		plan["openings"].append({"id": "o_%s_n" % half, "lane": "n", "half": half, "pos": (x, -40), "path": [(x, -75), (x, -40), (x, -5)]})
		plan["openings"].append({"id": "o_%s_s" % half, "lane": "s", "half": half, "pos": (x, 40), "path": [(x, 75), (x, 40), (x, 5)]})
	return finish_plan(plan)


BUILDERS = {"lanes_03a": build_03a, "lanes_03b": build_03b, "lanes_03c": build_03c}


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--out", default=str(OUT_DEFAULT), help="output directory (default design/proposals/maps)")
	ap.add_argument("--force", action="store_true", help="write the files even when a check fails (to look at them)")
	ap.add_argument("--only", choices=sorted(BUILDERS), help="build just one candidate")
	args = ap.parse_args()
	out = Path(args.out)
	numbers = {}
	failed = False
	m02 = json.loads((REPO / "data" / "maps" / "lanes_02.json").read_text())
	p02 = plan_lanes_02(m02)
	numbers["lanes_02"] = compute_numbers(m02, p02, -216.0, today=True)
	numbers["lanes_02"].pop("fairness_errors", None)
	for mid, fn in BUILDERS.items():
		if args.only and args.only != mid:
			continue
		b, plan, cfg, gaps = fn()
		finish_plan(plan)
		m = b.result()
		errs = run_all_checks(b, extra_checks(m, plan, gaps))
		print("%s: %d obstacles (%d trees, %d culled, %d asym), %d ground, %d objectives" % (
			mid, len(m["obstacles"]), len(b.trees()), b.culled, len(b.asym_ids), len(m["ground"]), len(m["objectives"])))
		num = compute_numbers(m, plan, cfg.bunker_x)
		errs += num["fairness_errors"]
		if min(num["west"]["nearest_enemy_m"], num["east"]["nearest_enemy_m"]) < 100.0:
			errs.append("an enemy-reachable point is closer than 100 m to a heal point")
		if mid == "lanes_03c":
			dx = abs(next(o for o in m["objectives"] if o["id"] == "depot_w_n")["pos"][0])
			wf, ef = HALF_C["w"]["ford"], HALF_C["e"]["ford"]
			num["ford_asymmetry"] = {"west_ford_x": wf, "east_ford_x": ef,
				"west_ford_to_own_depots_m": round(dx - abs(wf)), "east_ford_to_own_depots_m": round(dx - abs(ef)),
				"west_ford_to_enemy_depots_m": round(dx + abs(wf)), "east_ford_to_enemy_depots_m": round(dx + abs(ef)),
				"link_lane_to_bank_w_m": round(abs(z_at(cfg.lane_n, wf) - (river_c(wf) - 21.0))),
				"link_lane_to_bank_e_m": round(abs(z_at(cfg.lane_n, ef) - (river_c(ef) - 21.0)))}
		numbers[mid] = num
		if errs:
			failed = True
			print("  CHECK FAILED (%d problems):" % len(errs))
			for e in errs[:80]:
				print("   - " + e)
			if not args.force:
				continue
		out.mkdir(parents=True, exist_ok=True)
		(out / (mid + ".json")).write_text(gm.serialise(m), encoding="utf-8")
		(out / (mid + ".plan.json")).write_text(json.dumps(plan_json(plan), indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
		print("  checks passed, wrote %s" % (out / (mid + ".json")))
	for k, v in numbers.items():
		print(format_numbers(k, v))
	if failed and not args.force:
		sys.exit(1)
	out.mkdir(parents=True, exist_ok=True)
	(out / "lanes_02.plan.json").write_text(json.dumps(plan_json(p02), indent=1) + "\n", encoding="utf-8")
	(out / "numbers.json").write_text(json.dumps(numbers, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
	main()
