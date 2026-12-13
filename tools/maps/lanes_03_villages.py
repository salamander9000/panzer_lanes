#!/usr/bin/env python3
"""The two villages of lanes_03 and the destructible-scenery data (task island-villages 2026-12-13, ADR 0064, design/specs/destructible_scenery.md).

Own work, Python 3 stdlib only. Imported by `lanes_03.py`; the layouts are authored here in the frame of the NORTH pocket (the empty ground between
the north lane and the north flank track, x -87..74, z -170..-95). The skeleton is point-symmetric, so the south pocket is the point mirror of the
north one: layout "n" is built as it is, layout "s" is authored in the same frame and emitted at (-x, -z) with heading + 180. The two layouts differ
(ADR 0056 per-side detail): a street village north, a square village south, with the same budget (houses, walls, ruins) and the same entrances.

Contract with the map data (destructible_scenery.md): a village house / barn is a box with `breakable: {kind: house, remnant: [...]}`: the remnant
(a wall of the ruin, 3 m high) stands inside the footprint and leaves a straight strip STRIP m wide across it that opens onto free ground at both
ends; a yard wall is one span (6.5-8 m, `breakable: {kind: wall}`, so a broken span is a real opening); the lone trees are `breakable: {kind: tree}`.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402

FREE = 6.8  # the free width across a broken house: footprint minus remnant (>= the widest hull 3.7 m + 2.5 m = 6.2 m, plus a margin for the 0.1 m rounding)
STRIP = 6.4  # the strip rectangle the checks use, inside the free width with 0.2 m to spare on both sides
STRIP_MIN = 6.2
MARGIN = 0.15  # the remnant stands this far inside the footprint (the 0.1 m rounding of the JSON must not push a corner out)
END_FREE = 8.0  # the strip is free of other obstacles for this far beyond both ends of the footprint
WALL_T = 1.6  # thickness of a wall span (like every wall of the map)
WALL_LEN = (6.5, 8.0)
WALL_H = 2.5
REMNANT_H = 3.0
HOUSE_H, BARN_H, RUIN_H = 5.0, 7.0, 4.0
LANE_CLEAR = 13.0  # village obstacles keep this far from a lane centre line (lane half width 6 + the 3 m rule + a margin)


def local_to_world(c, h_deg, lx, lz):
	"""World point of the local point (lx along the width axis, lz along the depth axis, +lz = forward = toward -z at heading 0)."""
	h = math.radians(h_deg)
	right = (math.cos(h), math.sin(h))
	fwd = (math.sin(h), -math.cos(h))
	return (c[0] + right[0] * lx + fwd[0] * lz, c[1] + right[1] * lx + fwd[1] * lz)


def remnant_for(c, w, d, h_deg, axis, side):
	"""The remnant box of a house box (centre c, size w x d, heading h_deg): `axis` is the direction of the drive strip ('w': the strip runs along
	the width, so the remnant is the wall on the +/- depth side; 'd': it runs along the depth, the remnant is a gable wall on the +/- width side);
	`side` +1 / -1 is the side the remnant stands on (local +z forward / +x right). Inside the footprint (MARGIN), FREE m of free width."""
	if axis == "w":
		dr = d - FREE - MARGIN
		lc = (0.0, side * (d / 2.0 - MARGIN - dr / 2.0))
		size = (w - 2.0 * MARGIN, dr)
	else:
		wr = w - FREE - MARGIN
		lc = (side * (w / 2.0 - MARGIN - wr / 2.0), 0.0)
		size = (wr, d - 2.0 * MARGIN)
	cw = local_to_world(c, h_deg, *lc)
	return {"center": [gm.r1(cw[0]), gm.r1(cw[1])], "size": [gm.r1(size[0]), gm.r1(size[1])], "heading_deg": gm.r1(h_deg), "height_m": REMNANT_H}


def breakable_house(o, axis, side):
	"""The `breakable` dict of the house obstacle `o` (a box)."""
	return {"kind": "house", "remnant": [remnant_for(o["center"], o["size"][0], o["size"][1], o.get("heading_deg", 0.0), axis, side)]}


def strip_of(o):
	"""(strip polygon across the footprint, the two end polygons) of a breakable house obstacle `o`: the strip is the free part of the footprint (a
	rectangle STRIP wide), the ends are END_FREE m long, STRIP_MIN wide, beyond the footprint along the strip."""
	rem = o["breakable"]["remnant"][0]
	h = o.get("heading_deg", 0.0)
	w, d = o["size"]
	c = o["center"]
	hr = math.radians(h)
	right, fwd = (math.cos(hr), math.sin(hr)), (math.sin(hr), -math.cos(hr))
	dx, dz = rem["center"][0] - c[0], rem["center"][1] - c[1]
	lx, lz = dx * right[0] + dz * right[1], dx * fwd[0] + dz * fwd[1]
	if rem["size"][0] < w - 0.5:  # a gable wall: the strip runs along the depth
		side = 1 if lx > 0 else -1
		free_c = -side * (rem["size"][0] + MARGIN) / 2.0
		mid = local_to_world(c, h, free_c, 0.0)
		strip = gm.box_poly(mid, (STRIP, d), h)
		ends = [gm.box_poly(local_to_world(c, h, free_c, sg * (d / 2.0 + END_FREE / 2.0)), (STRIP_MIN, END_FREE), h) for sg in (-1, 1)]
	else:  # a long wall: the strip runs along the width
		side = 1 if lz > 0 else -1
		free_c = -side * (rem["size"][1] + MARGIN) / 2.0
		mid = local_to_world(c, h, 0.0, free_c)
		strip = gm.box_poly(mid, (w, STRIP), h)
		ends = [gm.box_poly(local_to_world(c, h, sg * (w / 2.0 + END_FREE / 2.0), free_c), (END_FREE, STRIP_MIN), h) for sg in (-1, 1)]
	return strip, ends


# --------------------------------------------------------------------------------------------------------------
# layouts in the north-pocket frame. Houses: dict(id, look, c, size, h, axis, side); walls: dict(id, c, len, h); ruins: dict(id, c, size, h);
# yards: dict(id, c, size, h) (ground decal `village`); routes: drawing aids (main street, entrances) for the renders and the route check.
# --------------------------------------------------------------------------------------------------------------
# Gap rule inside a village (playtest round 2): between two non-tree obstacles a gap is either closed (< 1 m) or >= 7 m; walls abut a house (0.3 m) and end
# free. The two through lines (straight north-south, lane side to flank side) and the main street run between buildings.
LAYOUT_A = {
	"name": "Street village",
	"houses": [
		dict(id="house_1", look="house", c=(-38, -144), size=(12, 10), h=4, axis="d", side=1),
		dict(id="barn_1", look="barn", c=(-5, -145), size=(14, 10), h=-2, axis="d", side=-1),
		dict(id="house_2", look="house", c=(26, -144), size=(12, 10), h=-4, axis="d", side=1),
		dict(id="house_3", look="house", c=(-42, -120), size=(12, 10), h=-6, axis="d", side=-1),
		dict(id="house_4", look="house", c=(-8, -118), size=(11, 10), h=2, axis="d", side=1),
		dict(id="house_5", look="house", c=(26, -120), size=(12, 10), h=6, axis="d", side=-1),
	],
	"walls": [  # each abuts a house (closed gap) and ends free: the cross streets stay 11-13 m wide
		dict(id="wall_1", c=(-28.2, -144.4), len=7, h=4), dict(id="wall_2", c=(5.8, -145), len=7, h=-2),
		dict(id="wall_3", c=(-47.9, -144), len=7, h=0), dict(id="wall_4", c=(35.9, -144), len=7, h=0),
		dict(id="wall_5", c=(-51.9, -120), len=7.5, h=0), dict(id="wall_6", c=(36.1, -120), len=7.5, h=0),
		dict(id="wall_7", c=(-1.4, -118), len=7.5, h=90),
	],
	"ruins": [
		dict(id="ruin_1", c=(-90, -150), size=(10, 8), h=20),
		dict(id="ruin_2", c=(68, -146), size=(10, 8), h=-20),
	],
	"trees": [(-74, -128), (-71.5, -125.5), (-76, -124), (64, -128), (66.5, -125.5), (62, -124), (-5, -164), (-2.5, -162.5), (5, -165), (7.5, -163.5)],
	"yards": [
		dict(id="gate_w", c=(-72, -150), size=(26, 20), h=-10), dict(id="gate_e", c=(50, -152), size=(26, 20), h=8),
		dict(id="yard_1", c=(-38, -144), size=(20, 18), h=4), dict(id="yard_2", c=(-5, -145), size=(22, 18), h=-2), dict(id="yard_3", c=(26, -144), size=(20, 18), h=-4),
		dict(id="yard_4", c=(-42, -120), size=(20, 18), h=-6), dict(id="yard_5", c=(-8, -118), size=(19, 18), h=2), dict(id="yard_6", c=(26, -120), size=(20, 18), h=6),
	],
	"routes": {
		"main_street": [(-66, -172), (-62, -150), (-54, -134), (-28, -132), (-8, -131), (18, -132), (42, -134), (50, -150), (55, -174)],
	},
	"lines": {  # polylines the hull sweep drives (north-pocket frame)
		"main_street": [(-66, -170), (-62, -150), (-54, -134), (-28, -132), (-8, -131), (18, -132), (42, -134), (50, -150), (55, -170)],
		"through_1": [(-19, -98), (-19, -165)],
		"through_2": [(14.5, -98), (14.5, -165)],
		"lane_3_leg": [(-62, -108), (-62, -128), (-58, -136)],
		"lane_4_leg": [(56, -112), (50, -124), (42, -134)],
	},
}
LAYOUT_B = {
	"name": "Square village",
	"houses": [
		dict(id="barn_1", look="barn", c=(-4, -152), size=(14, 10), h=0, axis="d", side=1),
		dict(id="house_1", look="house", c=(-44, -136), size=(12, 10), h=90, axis="d", side=1),
		dict(id="house_2", look="house", c=(34, -134), size=(12, 10), h=-90, axis="d", side=-1),
		dict(id="house_3", look="house", c=(-20, -112), size=(12, 10), h=4, axis="d", side=-1),
		dict(id="house_4", look="house", c=(12, -112), size=(12, 10), h=-4, axis="d", side=1),
	],
	"walls": [
		dict(id="wall_3", c=(-44, -145.8), len=7, h=90), dict(id="wall_4", c=(34, -143.8), len=7, h=90),
		dict(id="wall_5", c=(-14.8, -152), len=7, h=0), dict(id="wall_6", c=(6.8, -152), len=7, h=0),
	],
	"ruins": [
		dict(id="ruin_1", c=(-90, -150), size=(10, 8), h=-15),
		dict(id="ruin_2", c=(66, -146), size=(10, 8), h=25),
	],
	"trees": [(-4, -134), (-1.5, -131.5), (-6, -131), (-74, -128), (-71.5, -125.5), (-76, -124), (64, -128), (66.5, -125.5), (62, -124)],
	"yards": [
		dict(id="gate_w", c=(-72, -150), size=(26, 20), h=-10), dict(id="gate_e", c=(50, -152), size=(26, 20), h=8),
		dict(id="yard_1", c=(-4, -152), size=(22, 18), h=0), dict(id="yard_2", c=(-44, -136), size=(18, 20), h=90), dict(id="yard_3", c=(34, -134), size=(18, 20), h=90),
		dict(id="yard_4", c=(-20, -112), size=(20, 18), h=4), dict(id="yard_5", c=(12, -112), size=(20, 18), h=-4), dict(id="square", c=(-4, -132), size=(26, 28), h=0),
	],
	"routes": {
		"main_street": [(-66, -172), (-64, -146), (-62, -130), (-54, -123), (-30, -124), (-6, -130), (14, -124), (30, -120), (52, -124), (54, -140), (54, -172)],
	},
	"lines": {
		"main_street": [(-66, -170), (-64, -146), (-62, -130), (-54, -123), (-30, -124), (-6, -130), (14, -124), (30, -120), (52, -124), (54, -140), (54, -170)],
		"through_1": [(-32, -98), (-32, -165)],
		"through_2": [(23.5, -98), (23.5, -165)],
		"lane_1_leg": [(-4, -102), (-4, -118), (-6, -130)],
	},
}

# entrance points (north-pocket frame): open ground just outside the village on the lane side and on the flank-track side. `centre` is the middle of the
# main street. The checks drive a turning-hull disc from every entrance to the centre; `through` names the two straight lane -> flank lines.
LAYOUT_A["entrances"] = {"lane": [(-19, -100), (14.5, -100), (-62, -108), (56, -112)], "track": [(-66, -166), (52, -166)], "centre": (-8, -131)}
LAYOUT_B["entrances"] = {"lane": [(-4, -102), (-32, -100), (23.5, -100)], "track": [(-66, -166), (52, -166)], "centre": (-6, -130)}
for _lay in (LAYOUT_A, LAYOUT_B):
	_lay["through"] = ["through_1", "through_2"]
LAYOUTS = {"n": (LAYOUT_A, False), "s": (LAYOUT_B, True)}  # village tag -> (layout, emitted point-mirrored)
# keep-out discs (x, z, r) of a village in the north-pocket frame: no island cell, forest blob, filler ruin or scattered tree comes inside
KEEP = [(-38.0, -133.0, 30.0), (-4.0, -133.0, 30.0), (28.0, -133.0, 30.0), (-90.0, -150.0, 10.0), (68.0, -146.0, 10.0),
	(-66.0, -166.0, 10.0), (53.0, -166.0, 10.0), (-62.0, -108.0, 9.0), (56.0, -112.0, 9.0)]
# the lane-side and flank-side ends of the through lines (both layouts): nothing may be dropped on them
KEEP += [(x, -100.0, 9.0) for x in (-32.0, -19.0, -4.0, 14.5, 23.5)] + [(x, -165.0, 8.0) for x in (-32.0, -19.0, 14.5, 23.5)]
# the exit plazas of the flank track that open into the pocket (cell ids): their old cover-yard walls give way to the village
GATE_CELLS = {"n": ("cell_w_n_xn1", "cell_e_n_xn1"), "s": ("cell_w_s_xs1", "cell_e_s_xs1")}


def tf(tag, p):
	"""Point of the north-pocket frame -> world point of village `tag`."""
	return (-p[0], -p[1]) if LAYOUTS[tag][1] else (p[0], p[1])


def th(tag, h):
	return h + 180.0 if LAYOUTS[tag][1] else h


def keep_discs():
	"""All keep-out discs of both villages in world coordinates."""
	return [(tf(t, (x, z))[0], tf(t, (x, z))[1], r) for t in LAYOUTS for x, z, r in KEEP]


def add_village(b, tag):
	"""Adds the obstacles and ground decals of village `tag` ('n' / 's') to the builder (inside an asym block). Returns the info dict for the plan
	sidecar and the checks: ids of the houses (with remnants), walls, ruins, trees, entrances, main street."""
	lay, _ = LAYOUTS[tag]
	info = {"tag": tag, "name": lay["name"], "houses": [], "walls": [], "ruins": [], "trees": [], "yards": [], "entrances": {}, "routes": {}}
	for y in lay["yards"]:
		c = tf(tag, y["c"])
		oid = "vil_%s_%s" % (tag, y["id"])
		b.ground(oid, "village", c[0], c[1], y["size"][0], y["size"][1], th(tag, y["h"]), mirror=False)
		info["yards"].append(oid)
	for hs in lay["houses"]:
		c = tf(tag, hs["c"])
		oid = "vil_%s_%s" % (tag, hs["id"])
		b.box(oid, hs["look"], c[0], c[1], hs["size"][0], hs["size"][1], th(tag, hs["h"]), "high", BARN_H if hs["look"] == "barn" else HOUSE_H)
		o = b.items[-1].d
		o["breakable"] = breakable_house(o, hs["axis"], hs["side"])
		info["houses"].append(oid)
	for w in lay["walls"]:
		c = tf(tag, w["c"])
		oid = "vil_%s_%s" % (tag, w["id"])
		b.box(oid, "wall", c[0], c[1], w["len"], WALL_T, th(tag, w["h"]), "high", WALL_H)
		b.items[-1].d["breakable"] = {"kind": "wall"}
		info["walls"].append(oid)
	for r in lay["ruins"]:
		c = tf(tag, r["c"])
		oid = "vil_%s_%s" % (tag, r["id"])
		b.box(oid, "ruin", c[0], c[1], r["size"][0], r["size"][1], th(tag, r["h"]), "high", RUIN_H)
		info["ruins"].append(oid)
	for k, t in enumerate(lay["trees"]):
		c = tf(tag, t)
		oid = "vil_%s_tree_%d" % (tag, k + 1)
		if b.tree(oid, c[0], c[1]):
			info["trees"].append(oid)
	info["entrances"] = {k: ([[gm.r1(tf(tag, p)[0]), gm.r1(tf(tag, p)[1])] for p in v] if k != "centre" else [gm.r1(tf(tag, v)[0]), gm.r1(tf(tag, v)[1])])
		for k, v in lay["entrances"].items()}
	info["routes"] = {k: [[gm.r1(tf(tag, p)[0]), gm.r1(tf(tag, p)[1])] for p in v] for k, v in lay["routes"].items()}
	info["lines"] = {k: [(gm.r1(tf(tag, p)[0]), gm.r1(tf(tag, p)[1])) for p in v] for k, v in lay["lines"].items()}
	info["through"] = list(lay["through"])
	return info


# --------------------------------------------------------------------------------------------------------------
# checks on the built map (called by lanes_03.py): hull sweep of the village lines, gap rule
# --------------------------------------------------------------------------------------------------------------
def hull_dims():
	"""(width, length) of the widest hull of data/tanks (Tiger I 3.7 x 6.32 m)."""
	import glob
	import json
	best = (0.0, 0.0)
	root = Path(__file__).resolve().parents[2]
	for f in glob.glob(str(root / "data" / "tanks" / "*" / "*.json")):
		h = json.loads(Path(f).read_text()).get("shape", {}).get("hull", {})
		if float(h.get("width_m", 0.0)) > best[0]:
			best = (float(h["width_m"]), float(h.get("length_m", 0.0)))
	return best


HULL_W, HULL_L = hull_dims()
SWEEP_CLEAR = 1.5  # the hull rectangle (oriented along the line) keeps this far from every obstacle
TURN_R = 3.96 + 0.3  # the turning disc of the Tiger (half diagonal 3.66 m + 0.3 m) plus 0.3 m


def solid_polys(m, ignore_ids=()):
	"""(id, polygon, bbox) of every obstacle a hull has to drive round: lone trees (they break on contact) and water excluded."""
	out = []
	for o in m["obstacles"]:
		if o.get("terrain") == "water" or (o.get("look") == "tree" and o["kind"] == "box") or o["id"] in ignore_ids:
			continue
		po = gm.poly_of(o)
		out.append((o["id"], po, gm.bbox(po)))
	return out


def sweep_line(polys, line, step=0.5):
	"""Drives a hull rectangle along the polyline `line` (heading = the tangent): returns (worst hull gap m, where, obstacle id, worst disc clearance m, where,
	id). The hull gap is the polygon distance of the hull rectangle to the nearest obstacle; the disc clearance is the distance of the centre point."""
	pts = []
	for i in range(len(line) - 1):
		a, b = line[i], line[i + 1]
		ln = math.hypot(b[0] - a[0], b[1] - a[1])
		k = max(1, int(ln / step))
		for j in range(k):
			t = j / float(k)
			pts.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, math.degrees(math.atan2(b[0] - a[0], -(b[1] - a[1])))))
	pts.append((line[-1][0], line[-1][1], pts[-1][2]))
	worst_h, worst_d = (1e9, None, None), (1e9, None, None)
	reach = HULL_L / 2.0 + SWEEP_CLEAR + 0.5
	for x, z, hd in pts:
		hull = gm.box_poly((x, z), (HULL_W, HULL_L), hd)
		for oid, po, (bx0, bz0, bx1, bz1) in polys:
			if bx0 > x + reach + 8 or bx1 < x - reach - 8 or bz0 > z + reach + 8 or bz1 < z - reach - 8:
				continue
			d = gm.poly_dist(hull, po)
			if gm.poly_overlap(hull, po):
				d = 0.0
			if d < worst_h[0]:
				worst_h = (d, (x, z), oid)
			dc = gm.pt_poly_dist((x, z), po)
			if dc < worst_d[0]:
				worst_d = (dc, (x, z), oid)
	return worst_h, worst_d


def gap_violations(m, village_ids):
	"""Pairs (a, b, gap) where one of them is a village obstacle (`village_ids`), neither is a lone tree, and the gap is in [1, 7) m: a village gap is either
	closed (< 1 m) or >= 7 m. A house and its own remnant are one piece (the remnants are not obstacles of the intact map)."""
	polys = solid_polys(m)
	vset = set(village_ids)
	out = []
	for i in range(len(polys)):
		ia, pa, ba = polys[i]
		for j in range(i + 1, len(polys)):
			ib, pb, bb = polys[j]
			if ia not in vset and ib not in vset:
				continue
			if ba[0] > bb[2] + 7 or bb[0] > ba[2] + 7 or ba[1] > bb[3] + 7 or bb[1] > ba[3] + 7:
				continue
			d = gm.poly_dist(pa, pb)
			if 1.0 <= d < 7.0 and not gm.poly_overlap(pa, pb):
				out.append((ia, ib, round(d, 2)))
	return out
