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
LAYOUT_A = {
	"name": "Street village",
	"houses": [
		dict(id="house_1", look="house", c=(-38, -144), size=(12, 10), h=6, axis="d", side=1),
		dict(id="barn_1", look="barn", c=(-5, -145), size=(14, 10), h=-2, axis="d", side=-1),
		dict(id="house_2", look="house", c=(26, -144), size=(12, 10), h=-6, axis="d", side=1),
		dict(id="house_3", look="house", c=(-42, -120), size=(12, 10), h=-8, axis="d", side=-1),
		dict(id="house_4", look="house", c=(-8, -118), size=(11, 10), h=3, axis="d", side=1),
		dict(id="house_5", look="house", c=(24, -120), size=(12, 10), h=8, axis="d", side=-1),
	],
	"walls": [
		dict(id="wall_1", c=(-27.5, -144), len=7, h=6), dict(id="wall_2", c=(-19.5, -145), len=7, h=2),
		dict(id="wall_3", c=(6.5, -145), len=7, h=-2), dict(id="wall_4", c=(14.5, -144.5), len=7, h=-4),
		dict(id="wall_5", c=(-50, -105), len=7.5, h=18), dict(id="wall_6", c=(-42, -103), len=7.5, h=8),
		dict(id="wall_7", c=(33, -103), len=7.5, h=-8), dict(id="wall_8", c=(41, -105), len=7.5, h=-18),
	],
	"ruins": [
		dict(id="ruin_1", c=(-68, -124), size=(10, 8), h=20),
		dict(id="ruin_2", c=(56, -124), size=(10, 8), h=-20),
	],
	"trees": [(-52, -134), (-49.5, -131.5), (-54, -130), (46, -134), (48.5, -131.5), (50, -136), (-20, -164), (-17, -163), (8, -164), (11, -165)],
	"yards": [
		dict(id="gate_w", c=(-72, -150), size=(26, 20), h=-10), dict(id="gate_e", c=(50, -152), size=(26, 20), h=8),
		dict(id="yard_1", c=(-38, -144), size=(20, 18), h=6), dict(id="yard_2", c=(-5, -145), size=(22, 18), h=-2), dict(id="yard_3", c=(26, -144), size=(20, 18), h=-6),
		dict(id="yard_4", c=(-42, -120), size=(20, 18), h=-8), dict(id="yard_5", c=(-8, -118), size=(19, 18), h=3), dict(id="yard_6", c=(24, -120), size=(20, 18), h=8),
	],
	"routes": {
		"main_street": [(-66, -172), (-62, -150), (-36, -133), (-8, -131), (18, -132), (40, -138), (52, -156), (55, -174)],
	},
}
LAYOUT_B = {
	"name": "Square village",
	"houses": [
		dict(id="barn_1", look="barn", c=(-6, -155), size=(14, 10), h=0, axis="d", side=1),
		dict(id="house_1", look="house", c=(-37, -134), size=(12, 10), h=90, axis="d", side=1),
		dict(id="house_2", look="house", c=(25, -135), size=(12, 10), h=-90, axis="d", side=-1),
		dict(id="house_3", look="house", c=(-21, -111), size=(12, 10), h=4, axis="d", side=-1),
		dict(id="house_4", look="house", c=(9, -111), size=(12, 10), h=-4, axis="d", side=1),
	],
	"walls": [
		dict(id="wall_1", c=(-53, -141), len=7, h=90), dict(id="wall_2", c=(-53.5, -132.5), len=7, h=88),
		dict(id="wall_3", c=(41, -142), len=7, h=90), dict(id="wall_4", c=(41.5, -133.5), len=7, h=92),
		dict(id="wall_5", c=(-35, -100), len=7.5, h=10), dict(id="wall_6", c=(-27, -99), len=7.5, h=6),
		dict(id="wall_7", c=(18, -99), len=7.5, h=-6), dict(id="wall_8", c=(26, -100), len=7.5, h=-10),
	],
	"ruins": [
		dict(id="ruin_1", c=(-70, -128), size=(10, 8), h=-15),
		dict(id="ruin_2", c=(54, -118), size=(10, 8), h=25),
	],
	"trees": [(-6, -134), (-3.5, -131.5), (-8, -131), (-62, -146), (-60, -143.5), (-64, -142), (48, -146), (50.5, -143.5), (46, -142)],
	"yards": [
		dict(id="gate_w", c=(-72, -150), size=(26, 20), h=-10), dict(id="gate_e", c=(50, -152), size=(26, 20), h=8),
		dict(id="yard_1", c=(-6, -155), size=(22, 18), h=0), dict(id="yard_2", c=(-37, -134), size=(18, 20), h=90), dict(id="yard_3", c=(25, -135), size=(18, 20), h=90),
		dict(id="yard_4", c=(-21, -111), size=(20, 18), h=4), dict(id="yard_5", c=(9, -111), size=(20, 18), h=-4), dict(id="square", c=(-6, -133), size=(32, 22), h=0),
	],
	"routes": {
		"main_street": [(-68, -172), (-62, -150), (-46, -140), (-6, -134), (36, -140), (50, -152), (55, -174)],
	},
}


# entrance points (north-pocket frame): open ground just outside the village on the lane side and on the flank-track side. `centre` is the middle of the
# main street. The checks drive a turning-hull disc from every entrance to the centre.
LAYOUT_A["entrances"] = {"lane": [(-25, -104), (8, -104), (-60, -112), (45, -112)], "track": [(-66, -166), (52, -166)], "centre": (-8, -132)}
LAYOUT_B["entrances"] = {"lane": [(-5, -104), (-46, -108), (40, -108)], "track": [(-66, -166), (52, -166)], "centre": (-6, -133)}
LAYOUTS = {"n": (LAYOUT_A, False), "s": (LAYOUT_B, True)}  # village tag -> (layout, emitted point-mirrored)
# keep-out discs (x, z, r) of a village in the north-pocket frame: no island cell, forest blob, filler ruin or scattered tree comes inside
KEEP = [(-38.0, -133.0, 30.0), (-4.0, -133.0, 30.0), (28.0, -133.0, 30.0)]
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
	return info
