#!/usr/bin/env python3
"""The two villages of lanes_03 and the destructible-scenery helpers (task island-villages, round 2 2026-12-14, ADR 0064,
design/specs/destructible_scenery.md).

Own work, Python 3 stdlib only. Imported by `lanes_03.py` (which owns the map; this module never writes data/maps or the splat).

David rejected round 1 (a grid of identical boxes with wall stubs). Round 2 is composed, not scattered:

* `north` ("n"): a street village / bourg. A main street runs from the north lane to a small square with a landmark inn and a well, forks round the
  inn into two roads to the flank track, a side street leaves the square for the lane again; two courtyard farms with barn courts, cottage rows
  whose doors face the street, garden and orchard strips behind them, field edges.
* `south` ("s"): a bocage farm hamlet. A bending lane with a fork, a well on a green and a lone house at the fork, three farm courts along it, hedged fields.

Both are authored in the frame of the NORTH pocket (x east, z south; the north lane below, the flank track above) and emitted through `tf()`:
tag "n" as it is, tag "s" point-mirrored (-x, -z, heading + 180) like the skeleton.

Everything is built from ROLES (role -> look / kit prop / nominal size / breakable kind): swap the kit by editing that table only. Doors:
**front (door) = local +Z of the box = the direction opposite to the box's forward axis, so a box with `heading_deg` h has its door facing the compass
direction h + 180** (heading 0: door faces south; 90: west; 180: north; -90: east). The `door` of a piece in the layouts below is that compass direction.
(The CURRENT glbs of the old kit ignore the heading and face the map centre; the village kit r2 honours it, `vk_*` props via the obstacle's `prop` key.)

API for lanes_03.py (interface doc, M <-> V): `pocket(tag)`, `entries(tag)`, `add_village(b, tag) -> info`, `checks(m) -> [problems]`,
`keep_discs()` and `GATE_CELLS` (old names, still used by lanes_03 until it switches to `pocket`).
"""

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]

# --------------------------------------------------------------------------------------------------------------
# constants shared with lanes_03.py (breakable data) -- unchanged names
# --------------------------------------------------------------------------------------------------------------
FREE = 6.8  # the free width across a broken house (>= the widest hull 3.7 m + 2.5 m = 6.2 m plus a margin for the 0.1 m rounding)
STRIP = 6.4  # the strip rectangle the checks use, inside the free width with 0.2 m to spare on both sides
STRIP_MIN = 6.2
MARGIN = 0.15  # the remnant stands this far inside the footprint
END_FREE = 8.0  # the strip is free of other obstacles for this far beyond both ends of the footprint
WALL_T = 1.0  # thickness of a village wall span (kit: designed for 0.8-1.6)
WALL_LEN = (6.5, 8.0)
WALL_H = 2.5
REMNANT_H = 3.0
HOUSE_H, BARN_H, RUIN_H = 5.0, 7.0, 4.0
EDGE_GAP = 7.2  # solid village pieces keep this far from the pocket edge: M's obstacles stand outside it, and a gap to them must be < 1 m or >= 7 m
LANE_CLEAR = 14.0  # village obstacles keep this far from a lane centre line (half width 6 + the 3 m rule + a margin)

# --------------------------------------------------------------------------------------------------------------
# role table: the only place that knows the looks / kit ids / nominal sizes (village kit r2, /data/art/work/panzer_lanes/village_r2/kit_contract.md)
# --------------------------------------------------------------------------------------------------------------
# size = nominal (W along the door facade, D depth, H); rd / rh = remnant depth / height for a breakable house (gable strip); `solid` = never breakable
ROLES = {
	"cottage": dict(look="house", kit="vk_house_stone_cottage", size=(11.0, 7.5, 7.0), rd=3.0, rh=3.5),
	"farmhouse": dict(look="house", kit="vk_house_plaster_farm", size=(13.0, 8.5, 8.5), rd=3.2, rh=4.0),
	"timber": dict(look="house", kit="vk_house_halftimber", size=(11.0, 8.0, 8.0), rd=3.0, rh=3.5),
	"inn": dict(look="house", kit="vk_inn_landmark", size=(14.0, 10.0, 11.0), rd=3.4, rh=4.5),
	"barn": dict(look="barn", kit="vk_barn_stone", size=(16.0, 10.0, 8.0), rd=3.0, rh=3.5),
	"barn_timber": dict(look="barn", kit="vk_barn_timber", size=(14.0, 9.0, 7.5), rd=3.0, rh=3.0),
	"barn_ht": dict(look="barn", kit="vk_barn_halftimber", size=(15.0, 8.5, 7.0), rd=3.0, rh=3.0),
	"lean_to": dict(look="barn", kit="vk_lean_to", size=(8.0, 4.0, 3.5), solid=True),
	"outbuilding": dict(look="barn", kit="vk_outbuilding", size=(6.0, 5.0, 4.5), solid=True),
	"wall": dict(look="wall", kit="vk_wall_stone_high", h=WALL_H),
	"wall_brick": dict(look="wall", kit="vk_wall_brick_high", h=WALL_H),
	"fence_rail": dict(look="fence", kit="vk_fence_rail", h=1.2, t=0.3),
	"fence_paling": dict(look="fence", kit="vk_fence_paling", h=1.2, t=0.25),
	"hedge": dict(look="hedge", kit="hedge_bocage", h=1.4, t=2.2),
}
BREAKABLE_ROLES = ("cottage", "farmhouse", "timber", "inn", "barn", "barn_timber", "barn_ht")
SIZE_VAR = (0.96, 1.0, 1.04, 1.08)  # deterministic size variety (the kit allows +-15 %)


def _kit_props():
	"""Kit ids the validator accepts for an obstacle `prop`: world.json map.kit.props plus data/view/village_kit_ids.json (the village kit r2 contract ids)."""
	out = set()
	try:
		out |= set(json.loads((ROOT / "data" / "view" / "world.json").read_text())["map"]["kit"]["props"].keys())
	except Exception:
		pass
	try:
		out |= set(json.loads((ROOT / "data" / "view" / "village_kit_ids.json").read_text())["props"])
	except Exception:
		pass
	return out


KIT_PROPS = _kit_props()  # the `prop` key is written for every role whose kit id the validator accepts

# --------------------------------------------------------------------------------------------------------------
# lane and pocket (north-pocket frame)
# --------------------------------------------------------------------------------------------------------------
LANE_N = [(-170.0, -146.0), (-100.0, -125.0), (-35.0, -80.0), (35.0, -80.0), (100.0, -125.0), (170.0, -146.0)]  # lane_north centre line (skeleton)
POCKET_X = (-86.0, 82.0)
TOP_MID, TOP_SIDE = -168.0, -172.0  # pocket top (z): the forest V of the flank track dips to -170.8 at x -10..16; beside it the pocket reaches -172
MID_X = (-38.0, 28.0)

LAYOUTS = {"n": False, "s": True}  # tag -> emitted point-mirrored


def tf(tag, p):
	"""Point of the north-pocket frame -> world point of village `tag`."""
	return (-p[0], -p[1]) if LAYOUTS[tag] else (p[0], p[1])


def th(tag, h):
	return h + 180.0 if LAYOUTS[tag] else h


def _lane_dist(p):
	return min(gm.pt_seg_dist(p, LANE_N[i], LANE_N[i + 1]) for i in range(len(LANE_N) - 1))


def _lane_limit(x, top=-176.0):
	"""Largest z (toward the lane) at x with the lane centre line >= LANE_CLEAR away."""
	lo, hi = top, -60.0
	if _lane_dist((x, lo)) < LANE_CLEAR:
		return lo
	for _ in range(40):
		mid = (lo + hi) / 2.0
		if _lane_dist((x, mid)) >= LANE_CLEAR:
			lo = mid
		else:
			hi = mid
	return lo


def top_z(x):
	return TOP_MID if MID_X[0] <= x <= MID_X[1] else TOP_SIDE


def pocket_poly():
	"""The pocket in the north frame: top edge, east edge, the lane side offset LANE_CLEAR from the lane, west edge."""
	pts = [(POCKET_X[0], TOP_SIDE), (MID_X[0], TOP_SIDE), (MID_X[0], TOP_MID), (MID_X[1], TOP_MID), (MID_X[1], TOP_SIDE), (POCKET_X[1], TOP_SIDE)]
	xs = [POCKET_X[1] - 4.0 * k for k in range(int((POCKET_X[1] - POCKET_X[0]) / 4.0) + 1)]
	if xs[-1] > POCKET_X[0]:
		xs.append(POCKET_X[0])
	for x in xs:
		pts.append((x, _lane_limit(x)))
	return [(gm.r1(x), gm.r1(z)) for x, z in pts]


def pocket(tag):
	"""The ground the village needs in WORLD coordinates (M keeps it free of its own obstacles): {tag, poly: [[x, z], ...], note}."""
	return {"tag": tag, "poly": [[gm.r1(tf(tag, p)[0]), gm.r1(tf(tag, p)[1])] for p in pocket_poly()],
		"note": "convex hull not required; the village stands inside, roads leave through entries(tag)"}


def inside(poly, p, tol=0.0):
	n = len(poly)
	ins = False
	for i in range(n):
		a, b = poly[i], poly[(i + 1) % n]
		if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < a[0] + (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]):
			ins = not ins
	if ins:
		return True
	return tol > 0 and min(gm.pt_seg_dist(p, poly[i], poly[(i + 1) % n]) for i in range(n)) <= tol


# --------------------------------------------------------------------------------------------------------------
# small geometry helpers
# --------------------------------------------------------------------------------------------------------------
def dirv(compass_deg):
	"""Unit vector (x, z) of a compass direction (0 = north = -z, 90 = east)."""
	a = math.radians(compass_deg)
	return (math.sin(a), -math.cos(a))


def compass(dx, dz):
	return math.degrees(math.atan2(dx, -dz))


def norm_deg(h):
	h = (h + 180.0) % 360.0 - 180.0
	return h


def smooth(pts, step=3.0):
	"""Catmull-Rom curve through the control points (sampled ~every `step` m)."""
	if len(pts) < 3:
		out = []
		for i in range(len(pts) - 1):
			a, b = pts[i], pts[i + 1]
			n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / step))
			out += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)]
		return out + [tuple(pts[-1])]
	p = [pts[0]] + list(pts) + [pts[-1]]
	out = []
	for i in range(1, len(p) - 2):
		p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
		n = max(1, int(math.hypot(p2[0] - p1[0], p2[1] - p1[1]) / step))
		for k in range(n):
			t = k / n
			t2, t3 = t * t, t * t * t
			out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2 + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in (0, 1)))
	out.append(tuple(pts[-1]))
	return out


def poly_len(pts):
	return sum(math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(len(pts) - 1))


def nearest_on(pts, p):
	"""(distance, point, tangent compass deg) of the nearest point of the polyline `pts` to p."""
	best = (1e9, None, 0.0)
	for i in range(len(pts) - 1):
		a, b = pts[i], pts[i + 1]
		dx, dz = b[0] - a[0], b[1] - a[1]
		l2 = dx * dx + dz * dz
		if l2 < 1e-9:
			continue
		t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2))
		q = (a[0] + dx * t, a[1] + dz * t)
		d = math.hypot(p[0] - q[0], p[1] - q[1])
		if d < best[0]:
			best = (d, q, compass(dx, dz))
	return best


def local_to_world(c, h_deg, lx, lz):
	"""World point of the local point (lx along the width axis, lz along the depth axis, +lz = the box's forward = toward -z at heading 0)."""
	h = math.radians(h_deg)
	right = (math.cos(h), math.sin(h))
	fwd = (math.sin(h), -math.cos(h))
	return (c[0] + right[0] * lx + fwd[0] * lz, c[1] + right[1] * lx + fwd[1] * lz)


# --------------------------------------------------------------------------------------------------------------
# remnants (gable strip, per the kit contract) and the drive strip of a breakable house
# --------------------------------------------------------------------------------------------------------------
def remnant_for(c, w, d, h_deg, axis, side):
	"""The remnant box of a house box (centre c, size w x d, heading h_deg) for the generic farm houses of lanes_03.py: `axis` 'w' = the strip runs
	along the width (remnant = the wall on the +/- depth side), 'd' = along the depth (remnant = a gable wall on the +/- width side); `side` +1 / -1
	is the side the remnant stands on (local +z forward / +x right). Inside the footprint (MARGIN), FREE m of free width."""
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
	"""The `breakable` dict of the house obstacle `o` (a box), generic (lanes_03.py farm houses)."""
	return {"kind": "house", "remnant": [remnant_for(o["center"], o["size"][0], o["size"][1], o.get("heading_deg", 0.0), axis, side)]}


def gable_remnant(c, w, d, h_deg, side, rd, rh_m):
	"""Kit contract: a strip along one gable end (local -X `side` -1 / +X `side` +1): size [rd, d - 0.3], centre x = side * (w/2 - 0.15 - rd/2), z = 0."""
	lc = (side * (w / 2.0 - MARGIN - rd / 2.0), 0.0)
	cw = local_to_world(c, h_deg, *lc)
	return {"center": [gm.r1(cw[0]), gm.r1(cw[1])], "size": [gm.r1(rd), gm.r1(d - 2.0 * MARGIN)], "heading_deg": gm.r1(h_deg), "height_m": gm.r1(rh_m)}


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
# the plan: a list of pieces / streets / decals in the north frame, built by small helpers
# --------------------------------------------------------------------------------------------------------------
STREET_REQ = {"main": 14.0, "through": 13.0, "side": 9.0, "court": 7.0}  # clear width between solid things (main street: two big hulls pass)
STREET_W = {"main": 8.0, "through": 7.5, "side": 6.5, "court": 5.0}  # painted width of the surfaced street decal


class Plan:
	"""One village in the north frame. Helper methods author pieces; `add_village` turns the plan into builder items."""

	def __init__(self, name):
		self.name = name
		self.pieces = []  # dict(id, role, c, size(W, D, H), door, rem)
		self.runs = []  # dict(id, role, c, size, h, kind: wall|fence|hedge)
		self.streets = []  # dict(id, pts (control), kind, width, line (smooth))
		self.decals = []  # dict(id, look, c, size, h)
		self.trees = []  # (x, z)
		self.orchards = []  # (rect, spacing, seed, jitter)
		self.entries = []  # dict(id, side, point, dir, width)
		self.routes = []  # dict(id, pts (control points of the drive line), width)
		self.centre = (0.0, -128.0)  # the middle of the village (the square / the fork): the old checks drive to it
		self.dressing = []  # (prop, c, heading): decoration the view adds (wells, carts, troughs, woodpiles); never a collider
		self.n = 0

	# -- pieces --------------------------------------------------------------------------------------------
	def piece(self, pid, role, c, door, rem=None, scale=None):
		"""A building: role, centre c, door = compass direction the door faces, rem = remnant side (+1 / -1 local x) or None = auto."""
		r = ROLES[role]
		w0, d0, h0 = r["size"]
		self.n += 1
		hv = sum(ord(ch) * (k + 1) for k, ch in enumerate(pid))  # size variety from the id: stable when pieces are added or removed
		kw, kd = (scale if scale else (SIZE_VAR[hv % 4], SIZE_VAR[(hv * 3 + 1) % 4]))
		if role in ("lean_to", "outbuilding"):
			kw = kd = 1.0
		self.pieces.append(dict(id=pid, role=role, c=c, size=(round(w0 * kw, 1), round(d0 * kd, 1), round(h0 * (0.5 * (kw + kd)), 1)), door=door, rem=rem))
		return self.pieces[-1]

	def run(self, kind, prefix, start, direction, items, role=None):
		"""A run of wall spans / fence pieces / hedge pieces from `start` along the compass `direction`. items: a number = one piece of that length
		(wall 6.5-8; fence <= 12; hedge any) following the previous one after a 0.2 m closed joint; ('gap', g) = an open gap of g m. Returns the end point."""
		role = role or {"wall": "wall", "fence": "fence_rail", "hedge": "hedge"}[kind]
		r = ROLES[role]
		d = dirv(direction)
		s = 0.0
		k = 0
		for it in items:
			if isinstance(it, tuple):
				if it[1] >= 7.0 and kind in ("wall", "hedge"):  # a tank gate: gateposts (decoration) in the gap, along the run
					self.dressing.append(("vk_gateposts_stone", (start[0] + d[0] * (s + it[1] / 2.0), start[1] + d[1] * (s + it[1] / 2.0)), direction - 90.0))
				s += it[1]
				continue
			k += 1
			t = r.get("t", WALL_T)
			cx, cz = start[0] + d[0] * (s + it / 2.0), start[1] + d[1] * (s + it / 2.0)
			self.runs.append(dict(id="%s_%d" % (prefix, k), role=role, kind=kind, c=(cx, cz), size=(it, t), h=norm_deg(direction - 90.0), height_m=r["h"]))
			s += it + 0.2
		return (start[0] + d[0] * s, start[1] + d[1] * s)

	def terrace(self, prefix, roles, c0, along, door, gap=0.5, rems=None):
		"""A row of abutting buildings (closed joints of `gap` m) from the centre c0 of the first one along the compass direction `along`, all with their door
		facing the compass direction `door` (the row runs along the street, the door side looks at it). Returns the last piece."""
		a = dirv(along)
		c = c0
		prev = None
		last = None
		for i, role in enumerate(roles):
			self.n += 1
			w0 = ROLES[role]["size"][0]
			pc = self.piece("%s_%d" % (prefix, i + 1), role, c, door, rem=(rems[i] if rems else None))
			w = pc["size"][0]
			if prev is not None:
				step = (prev + w) / 2.0 + gap
				c = (c[0] + a[0] * step, c[1] + a[1] * step)
				pc["c"] = c
			prev = w
			last = pc
			c = pc["c"]
		return last

	def row(self, prefix, street_id, s_mid, side, setback, roles, gap=0.6, rems=None):
		"""A straight terrace along a street: the buildings (closed joints of `gap` m) are centred on arc length `s_mid` of the street's centre line, their
		facades `setback` m from it, on the `side` of the direction of travel (+1 right, -1 left), doors toward the street. Returns the pieces."""
		st = next(x for x in self.streets if x["id"] == street_id)
		ln = st["line"]
		acc = 0.0
		q, t = ln[0], (0.0, -1.0)
		for i in range(len(ln) - 1):
			sl = math.hypot(ln[i + 1][0] - ln[i][0], ln[i + 1][1] - ln[i][1])
			if acc + sl >= s_mid or i == len(ln) - 2:
				f = max(0.0, min(1.0, (s_mid - acc) / max(sl, 1e-6)))
				q = (ln[i][0] + (ln[i + 1][0] - ln[i][0]) * f, ln[i][1] + (ln[i + 1][1] - ln[i][1]) * f)
				t = ((ln[i + 1][0] - ln[i][0]) / sl, (ln[i + 1][1] - ln[i][1]) / sl)
				break
			acc += sl
		pn = (-t[1] * side, t[0] * side)  # toward the row's side
		door = compass(-pn[0], -pn[1])
		sizes = [ROLES[r]["size"] for r in roles]
		ws = [round(sz[0] * SIZE_VAR[(sum(ord(ch) * (j + 1) for j, ch in enumerate("%s_%d" % (prefix, k + 1))) * 3 + 1) % 4], 1) for k, sz in enumerate(sizes)]
		total = sum(ws) + gap * (len(ws) - 1)
		pos = -total / 2.0
		out = []
		for k, role in enumerate(roles):
			sc = pos + ws[k] / 2.0
			pos += ws[k] + gap
			d = sizes[k][1]
			c = (q[0] + t[0] * sc + pn[0] * (setback + d / 2.0), q[1] + t[1] * sc + pn[1] * (setback + d / 2.0))
			out.append(self.piece("%s_%d" % (prefix, k + 1), role, c, door, rem=(rems[k] if rems else None), scale=(ws[k] / sizes[k][0], 1.0)))
		return out

	def edge_run(self, kind, prefix, street_id, s0, s1, off, side, gaps=(), role=None, piece=(8.0, 11.0), joint=0.5):
		"""Hedge / fence / wall pieces along a street's edge: from arc length s0 to s1, `off` m from the centre line on the `side` of travel (+1 right, -1
		left), each piece (8-11 m, joints of `joint` m) turned to the local tangent; `gaps` = [(a, b), ...] arc intervals left open (gates, junctions)."""
		role = role or {"wall": "wall", "fence": "fence_rail", "hedge": "hedge"}[kind]
		r = ROLES[role]
		st = next(x for x in self.streets if x["id"] == street_id)
		ln = [st["line"][0]]
		for q in st["line"][1:]:
			if math.hypot(q[0] - ln[-1][0], q[1] - ln[-1][1]) > 0.01:
				ln.append(q)
		cum = [0.0]
		for i in range(len(ln) - 1):
			cum.append(cum[-1] + math.hypot(ln[i + 1][0] - ln[i][0], ln[i + 1][1] - ln[i][1]))

		def at(sv):
			sv = max(0.0, min(cum[-1], sv))
			for i in range(len(ln) - 1):
				if sv <= cum[i + 1] + 1e-9:
					f = (sv - cum[i]) / max(cum[i + 1] - cum[i], 1e-9)
					t = ((ln[i + 1][0] - ln[i][0]) / (cum[i + 1] - cum[i]), (ln[i + 1][1] - ln[i][1]) / (cum[i + 1] - cum[i]))
					return (ln[i][0] + (ln[i + 1][0] - ln[i][0]) * f, ln[i][1] + (ln[i + 1][1] - ln[i][1]) * f), t
			return ln[-1], (0.0, -1.0)

		def free(a, b):
			return not any(g0 < b and a < g1 for g0, g1 in gaps)

		sv = s0
		k = 0
		while sv < s1 - 3.0:
			L = min(piece[1], max(piece[0], (s1 - sv)))
			a, b = sv, min(s1, sv + L)
			if b - a < 3.0:
				break
			if free(a, b):
				# the piece's centre is on the offset line at the middle; its direction is the chord between its end points on that line
				pts = []
				for sx in (a, b):
					q, t = at(sx)
					pts.append((q[0] + (-t[1] * side) * off, q[1] + (t[0] * side) * off))
				dx, dz = pts[1][0] - pts[0][0], pts[1][1] - pts[0][1]
				ln_ = math.hypot(dx, dz)
				k += 1
				cm = ((pts[0][0] + pts[1][0]) / 2.0, (pts[0][1] + pts[1][1]) / 2.0)
				self.runs.append(dict(id="%s_%d" % (prefix, k), role=role, kind=kind, c=cm, size=(round(ln_ - joint, 1), r.get("t", WALL_T)), h=norm_deg(compass(dx, dz) - 90.0), height_m=r["h"]))
			sv = b + (0.0 if not free(a, b) else 0.0)
			sv += 0.0
		return k

	def orchard(self, rect, spacing=9.0, seed=1, jitter=1.2):
		"""Fruit trees on a jittered grid inside the rectangle (x0, z0, x1, z1); the ones that would stand in a strip window, a street corridor or too
		close to a building are dropped by `realise`."""
		self.orchards.append((rect, spacing, seed, jitter))

	# -- streets and decals --------------------------------------------------------------------------------
	def street(self, sid, pts, kind, width=None):
		self.streets.append(dict(id=sid, pts=list(pts), kind=kind, width=width or STREET_W[kind], line=smooth(pts, 3.0)))
		return self.streets[-1]

	def decal(self, did, look, c, size, h=0.0):
		self.decals.append(dict(id=did, look=look, c=c, size=size, h=h))

	def entry(self, eid, side, point, dir_deg, width):
		self.entries.append(dict(id=eid, side=side, point=point, dir=dir_deg, width=width))

	def route(self, rid, pts, width=14.0, pass_=True):
		"""A drive route lane -> flank (or lane -> square): `pass_` False only for a single-track farm-court / yard stub (none today: every route here is a through road)."""
		self.routes.append(dict(id=rid, pts=list(pts), width=width, pass_=pass_))

	def tree(self, x, z):
		self.trees.append((x, z))

	def prop(self, prop, c, h=0.0):
		self.dressing.append((prop, c, h))


def door_point(pc, extra=0.0):
	w, d, _ = pc["size"]
	v = dirv(pc["door"])
	return (pc["c"][0] + v[0] * (d / 2.0 + extra), pc["c"][1] + v[1] * (d / 2.0 + extra))


def heading_of(pc):
	"""Box heading that puts the door on the compass direction `door` (door = heading + 180)."""
	return norm_deg(pc["door"] - 180.0)


def street_lines(plan, kinds=None):
	return [s for s in plan.streets if kinds is None or s["kind"] in kinds]


# --------------------------------------------------------------------------------------------------------------
# layout NORTH: street village / bourg
# --------------------------------------------------------------------------------------------------------------
def layout_north():
	p = Plan("Street village")
	sq = (0.0, -128.0)
	# --- streets (control points; main street 14 m clear, side streets 9 m) ---
	p.street("main", [(-3.0, -96.0), (-4.5, -104.0), (-3.0, -112.0), (-2.0, -117.0)], "main")
	p.street("west", [(-4.4, -108.0), (-20.0, -107.5), (-36.0, -108.0), (-50.0, -111.5), (-62.0, -118.0), (-71.5, -123.5)], "through")
	p.street("east", [(-3.8, -99.5), (14.0, -99.5), (32.0, -103.5), (48.0, -109.5), (60.0, -116.0), (70.0, -123.5)], "through")
	p.street("branch_w", [(-11.0, -139.0), (-17.0, -147.0), (-27.0, -157.0), (-36.0, -166.0)], "through", 7.0)
	p.street("branch_e", [(11.0, -139.0), (17.0, -147.0), (24.0, -157.0), (31.0, -166.0)], "through", 7.0)
	p.decal("square", "street", sq, (28.0, 22.0), 0.0)
	p.entry("L1", "lane", (-3.0, -95.0), 180.0, 14.0)
	p.entry("L2", "lane", (-72.0, -124.0), 215.0, 9.0)
	p.entry("L3", "lane", (70.5, -124.0), 145.0, 9.0)
	p.entry("F1", "flank", (-36.5, -168.0), 0.0, 10.0)
	p.entry("F2", "flank", (31.5, -168.0), 0.0, 10.0)
	main = [(-3.0, -96.0), (-4.5, -104.0), (-3.0, -112.0), (-2.0, -117.0)]
	p.route("main_flank_w", main + [(-7.5, -128.0), (-11.0, -139.0), (-17.0, -147.0), (-27.0, -157.0), (-36.0, -167.0)])
	p.route("main_flank_e", main + [(7.5, -128.0), (11.0, -139.0), (17.0, -147.0), (24.0, -157.0), (31.0, -167.0)])
	p.route("west_street", [(-4.5, -104.0), (-4.4, -108.0), (-20.0, -107.5), (-36.0, -108.0), (-50.0, -111.5), (-62.0, -118.0), (-71.5, -123.5)], 13.0)
	p.route("east_street", [(-4.5, -104.0), (-3.8, -99.5), (14.0, -99.5), (32.0, -103.5), (48.0, -109.5), (60.0, -116.0), (70.0, -123.5)], 13.0)
	# --- the square: well in the middle, the inn at the fork, orchards in the two corners ---
	p.prop("vk_well", (0.0, -128.0))  # the well in the middle of the square: decoration (blocks nothing), the drive routes pass it on both sides
	p.piece("inn", "inn", (0.0, -152.0), 180.0, rem=1)
	p.orchard((-34.0, -150.0, -15.0, -124.0), 8.5, 1)
	p.orchard((15.0, -150.0, 34.0, -124.0), 8.5, 2)
	p.decal("garden_w", "garden", (-25.0, -137.0), (24.0, 28.0), 0.0)
	p.decal("garden_e", "garden", (25.0, -137.0), (24.0, 28.0), 0.0)
	# --- main street stub east side, west and east rows (doors to the street) ---
	p.piece("main_e", "cottage", (10.5, -113.0), 270.0)
	p.row("row_w", "west", 25.0, 1, 7.8, ["cottage", "timber"])
	p.piece("e_cot", "cottage", (41.8, -158.8), 270.0)
	p.row("bw", "branch_w", 18.0, -1, 6.8, ["cottage"])
	# inn yard walls: a span either side of the inn, abutting its gables
	p.run("fence", "fence_og_w", (-37.5, -150.0), 180.0, [8.0], "fence_paling")
	p.run("fence", "fence_inn_w", (-8.0, -152.0), 270.0, [4.5], "fence_paling")
	p.run("fence", "fence_inn_e", (8.0, -152.0), 90.0, [4.5], "fence_paling")
	p.row("row_e", "east", 44.0, -1, 7.8, ["timber", "cottage"])
	# fences closing the gaps between the rows and their neighbours (they start on a house corner and end on a wall or a house)
	p.run("fence", "fence_lk_w", (-40.6, -124.0), -37.0, [8.8], "fence_paling")
	p.run("fence", "fence_lk_e", (45.3, -125.0), 40.4, [6.5], "fence_paling")
	# --- Farm A (west): farmhouse on the north, barn on the west, wall with a gate to the south ---
	p.piece("fa_house", "farmhouse", (-54.0, -158.5), 180.0)
	p.piece("fa_barn", "barn_timber", (-73.0, -148.0), 90.0)
	p.run("wall", "wall_fa_s", (-72.0, -132.5), 90.0, [7.0, ("gap", 11.0), 7.2])
	p.run("wall", "wall_fa_e", (-46.1, -133.2), 0.0, [7.2])
	p.piece("fa_shed", "outbuilding", (-44.0, -158.5), 180.0)
	p.prop("vk_well", (-52.0, -143.0))
	p.prop("vk_cart_farm", (-58.0, -139.0), 20.0)
	p.prop("vk_woodpile", (-66.0, -154.0), 90.0)
	p.prop("vk_trough", (-60.0, -137.0))
	p.prop("vk_laundry_line", (-22.0, -136.0), 90.0)
	p.prop("vk_cart_farm", (66.0, -143.0), 35.0)
	p.prop("vk_trough", (58.0, -146.0))
	p.prop("vk_woodpile", (56.0, -150.0))
	p.decal("fa_court", "yard", (-54.5, -146.0), (30.0, 20.0), 0.0)
	# --- Farm B (east) ---
	p.piece("fb_house", "farmhouse", (48.6, -139.0), 90.0)
	p.piece("fb_barn", "barn", (66.0, -159.0), 180.0)
	p.run("wall", "wall_fb_s", (53.1, -134.5), 90.0, [7.4, ("gap", 9.0)])
	p.decal("fb_court", "yard", (66.5, -146.0), (30.0, 20.0), 0.0)
	p.decal("field_ne", "field", (72.0, -162.0), (24.0, 22.0), 0.0)
	p.decal("field_nw", "field", (-76.0, -165.0), (20.0, 14.0), 0.0)
	return p


def layout_south():
	p = Plan("Bocage hamlet")
	F = (13.0, -130.0)
	p.centre = F
	# --- the bending lane with a fork; two field tracks to the lane slopes ---
	p.street("lane", [(22.0, -96.0), (21.0, -106.0), (17.0, -116.0), (14.0, -124.0), F], "through", 7.0)
	p.street("nw", [F, (5.0, -136.0), (-5.0, -141.0), (-15.0, -146.0), (-24.0, -151.0), (-31.0, -158.0), (-37.0, -165.0), (-41.0, -171.0)], "through", 7.0)
	p.street("ne", [F, (18.0, -138.0), (25.0, -146.0), (31.0, -154.0), (37.0, -161.0), (41.0, -167.0), (43.0, -171.0)], "through", 7.0)
	p.street("track_w", [(-5.0, -141.0), (-18.0, -138.0), (-30.0, -131.0), (-42.0, -124.0), (-52.0, -119.5), (-66.0, -121.0), (-68.0, -121.5)], "through", 7.0)
	p.street("track_e", [(19.0, -110.5), (30.0, -109.0), (46.0, -112.0), (58.0, -117.0), (70.0, -123.5)], "through", 7.0)
	p.entry("L1", "lane", (22.0, -95.0), 180.0, 9.0)
	p.entry("L2", "lane", (-72.5, -125.0), 215.0, 9.0)
	p.entry("L3", "lane", (70.5, -124.0), 145.0, 9.0)
	p.entry("F1", "flank", (-41.0, -171.5), 0.0, 10.0)
	p.entry("F2", "flank", (43.0, -172.0), 0.0, 10.0)
	p.route("lane_nw", [(22.0, -96.0), (21.0, -106.0), (17.0, -116.0), (14.0, -124.0), F, (5.0, -136.0), (-5.0, -141.0), (-15.0, -146.0), (-24.0, -151.0), (-31.0, -158.0), (-37.0, -165.0), (-41.0, -171.0)], 13.0)
	p.route("lane_ne", [(22.0, -96.0), (21.0, -106.0), (17.0, -116.0), (14.0, -124.0), F, (18.0, -138.0), (25.0, -146.0), (31.0, -154.0), (37.0, -161.0), (41.0, -167.0), (43.0, -171.0)], 13.0)
	p.route("track_w", [(5.0, -136.0), (-5.0, -141.0), (-18.0, -138.0), (-30.0, -131.0), (-42.0, -124.0), (-52.0, -119.5), (-66.0, -121.0), (-72.5, -123.5)], 13.0)
	p.route("track_e", [(17.0, -116.0), (19.0, -110.5), (30.0, -109.0), (46.0, -112.0), (58.0, -117.0), (70.0, -123.5)], 13.0)
	# --- the fork: a well on a green, a lone house behind it ---
	p.prop("vk_well", (11.0, -142.0))  # well on the green at the fork (decoration)
	p.piece("fork_house", "timber", (3.0, -153.0), 180.0)
	p.decal("green", "garden", (3.0, -147.0), (16.0, 20.0), 0.0)
	# --- Farm 1 (west): house west, barn north, court open to the field track in the south behind a hedge with a gate ---
	p.piece("f1_house", "farmhouse", (-67.0, -143.0), 90.0)
	p.piece("f1_barn", "barn_timber", (-47.0, -153.0), 180.0)
	p.run("hedge", "hedge_f1_s", (-62.4, -135.0), 90.0, [8.0, ("gap", 8.0), 6.0])
	p.run("hedge", "hedge_f1_e", (-39.0, -135.0), 0.0, [13.2])
	p.decal("f1_court", "yard", (-54.0, -142.0), (34.0, 20.0), 0.0)
	# --- Farm 2 (east of the lane, north of the east track): house west, barn north ---
	p.piece("f2_house", "timber", (30.0, -127.0), 90.0)
	p.piece("f2_barn", "barn_ht", (49.0, -140.0), 180.0)
	p.run("hedge", "hedge_f2_s", (42.8, -125.5), 90.0, [("gap", 8.0), 6.2])
	p.run("hedge", "hedge_f2_e", (57.7, -126.8), 0.0, [8.5])
	p.decal("f2_court", "yard", (46.0, -128.0), (26.0, 18.0), 0.0)
	# --- Farm 3 (far north-east) ---
	p.piece("f3_house", "cottage", (62.0, -158.0), 270.0)
	p.piece("f3_shed", "outbuilding", (70.0, -142.5), 180.0)
	# --- paling fences along the green, field edges ---
	p.run("fence", "fence_orch_n", (-27.0, -121.0), 90.0, [8.5, ("gap", 3.5), 8.0], "fence_rail")
	p.run("fence", "fence_orch_w", (-27.0, -120.0), 180.0, [10.5, ("gap", 3.0)], "fence_rail")
	p.run("hedge", "hedge_nw", (-78.0, -163.5), 90.0, [15.0], None)
	# (round 2 playtest, M: the lane-side cottage "lc" at (4, -114) stood on the straight line from the centre crossing (world (0, 106)) and trapped a tank that left the paint: dropped, the lane
	# side is open grass with the orchard)
	p.piece("f2_shed", "outbuilding", (38.2, -142.0), 180.0)
	p.decal("field_e", "field", (72.0, -162.0), (22.0, 20.0), 0.0)
	p.decal("field_w", "field", (-70.0, -166.0), (28.0, 12.0), 0.0)
	p.decal("garden_c", "garden", (-14.0, -150.0), (24.0, 20.0), 0.0)
	p.orchard((-26.0, -152.0, -6.0, -134.0), 8.5, 3)
	p.orchard((-26.0, -118.0, -8.0, -100.0), 8.5, 4)
	p.orchard((26.0, -156.0, 36.0, -140.0), 8.5, 5)
	p.prop("vk_cart_farm", (-52.0, -136.0), 15.0)
	p.prop("vk_woodpile", (-62.0, -152.0), 90.0)
	p.prop("vk_trough", (-56.0, -132.0))
	p.prop("vk_cart_farm", (46.0, -122.0), 200.0)
	p.prop("vk_woodpile", (53.0, -131.0))
	return p


PLANS = {"n": layout_north, "s": layout_south}
_PLAN_CACHE = {}


def plan_of(tag):
	"""The (cached) plan of village `tag` in the north frame."""
	if tag not in _PLAN_CACHE:
		_PLAN_CACHE[tag] = PLANS[tag]()
	return _PLAN_CACHE[tag]


# --------------------------------------------------------------------------------------------------------------
# realise: plan -> world data (obstacles, ground decals, info)
# --------------------------------------------------------------------------------------------------------------
def _wpt(tag, p):
	q = tf(tag, p)
	return (gm.r1(q[0]), gm.r1(q[1]))


def _strip_blockers(plan, pc, side, others):
	"""True when the drive strip ends of piece `pc` with remnant side `side` touch none of the other plan items (`others`: polygons)."""
	w, d, h = pc["size"]
	r = ROLES[pc["role"]]
	hd = heading_of(pc)
	o = {"center": list(pc["c"]), "size": [w, d], "heading_deg": hd,
		"breakable": {"remnant": [gable_remnant(pc["c"], w, d, hd, side, r["rd"], r["rh"] * h / r["size"][2])]}}
	strip, ends = strip_of(o)
	for e in ends:
		for q in others:
			if gm.bbox_gap(e, q) > 0.1:
				continue
			if gm.poly_overlap(e, q) or gm.poly_dist(e, q) < 0.05:
				return False
	return True


def _plan_polys(plan, skip_id=None):
	out = []
	for pc in plan.pieces:
		if pc["id"] != skip_id:
			out.append(gm.box_poly(pc["c"], pc["size"][:2], heading_of(pc)))
	for r in plan.runs:
		out.append(gm.box_poly(r["c"], r["size"], r["h"]))
	for x, z in plan.trees:
		out.append(gm.box_poly((x, z), (2.0, 2.0), 0.0))
	return out


def _frac(x):
	return x - math.floor(x)


def _orchard_trees(plan, obs_by_id, tag):
	"""Frame positions of the orchard trees: a jittered grid in every orchard rectangle minus what is in the way (strip windows and strips of the
	breakable houses, buildings, walls and fences, street corridors, routes, the square, the pocket edge)."""
	if not plan.orchards:
		return []
	bad = []  # (polygon, margin)
	for pc in plan.pieces:
		po = gm.box_poly(pc["c"], pc["size"][:2], heading_of(pc))
		bad.append((po, 2.5))
		if pc["role"] in BREAKABLE_ROLES:
			o = obs_by_id["vil_%s_%s" % (tag, pc["id"])]
			side = o["rem_side"]
			w, d, h = pc["size"]
			r = ROLES[pc["role"]]
			of = {"center": list(pc["c"]), "size": [w, d], "heading_deg": heading_of(pc),
				"breakable": {"remnant": [gable_remnant(pc["c"], w, d, heading_of(pc), side, r["rd"], r["rh"])]}}
			strip, ends = strip_of(of)
			for e in ends:
				bad.append((e, 1.2))
	for rn in plan.runs:
		bad.append((gm.box_poly(rn["c"], rn["size"], rn["h"]), 1.5))
	for dc in plan.decals:
		if dc["id"] == "square":
			bad.append((gm.box_poly(dc["c"], dc["size"], dc["h"]), 1.0))
	pk = pocket_poly()
	out = []
	for rect, spacing, seed, jit in plan.orchards:
		x0, z0, x1, z1 = rect
		k = 0
		z = z0
		row = 0
		while z <= z1:
			x = x0 + (spacing / 2.0 if row % 2 else 0.0)
			while x <= x1:
				k += 1
				jx = (_frac(math.sin(k * 12.9898 + seed * 78.233) * 43758.5453) - 0.5) * 2.0 * jit
				jz = (_frac(math.sin(k * 39.346 + seed * 11.135) * 24634.6345) - 0.5) * 2.0 * jit
				q = (gm.r1(x + jx), gm.r1(z + jz))
				x += spacing
				tp = gm.box_poly(q, (2.0, 2.0), 0.0)
				if not all(inside(pk, c, 0.0) and min(gm.pt_seg_dist(c, pk[i], pk[(i + 1) % len(pk)]) for i in range(len(pk))) > 3.0 for c in tp):
					continue
				if any(gm.poly_dist(tp, po) < mg for po, mg in bad):
					continue
				if any(nearest_on(s["line"], q)[0] < STREET_REQ[s["kind"]] / 2.0 + 1.6 for s in plan.streets):
					continue
				if any(nearest_on(smooth(r["pts"], 4.0), q)[0] < 6.5 for r in plan.routes):
					continue
				if any(math.hypot(q[0] - t[0], q[1] - t[1]) < 4.0 for t in out):
					continue
				out.append(q)
			z += spacing * 0.866
			row += 1
	return out


def realise(tag):
	"""Plan of village `tag` -> dict(obstacles=[...], grounds=[...], info=...) in WORLD coordinates (ids `vil_<tag>_*`). Obstacle dicts:
	{id, look, c, size, h, height, height_m, breakable?, prop?}; ground dicts: {id, look, c, size, h}."""
	plan = plan_of(tag)
	obs, gr = [], []
	info = {"tag": tag, "name": plan.name, "houses": [], "walls": [], "fences": [], "hedges": [], "ruins": [], "trees": [], "yards": [], "solid_pieces": []}
	for pc in plan.pieces:
		r = ROLES[pc["role"]]
		w, d, h = pc["size"]
		hd = heading_of(pc)
		c = _wpt(tag, pc["c"])
		o = dict(id="vil_%s_%s" % (tag, pc["id"]), look=r["look"], c=c, size=(w, d), h=gm.r1(th(tag, hd)), height="high", height_m=h)
		if r.get("kit") and r["kit"] in KIT_PROPS:
			o["prop"] = r["kit"]
		if pc["role"] in BREAKABLE_ROLES:
			others = _plan_polys(plan, pc["id"])
			side = pc["rem"]
			if side is None:
				side = 1 if _strip_blockers(plan, pc, 1, others) or not _strip_blockers(plan, pc, -1, others) else -1
			rem = gable_remnant(c, w, d, o["h"], side, r["rd"], r["rh"] * h / r["size"][2])
			o["breakable"] = {"kind": "house", "remnant": [rem]}
			o["rem_side"] = side
			info["houses"].append(o["id"])
		elif r["look"] == "ruin":
			info["ruins"].append(o["id"])
		else:
			info["solid_pieces"].append(o["id"])
		obs.append(o)
	for rn in plan.runs:
		r = ROLES[rn["role"]]
		o = dict(id="vil_%s_%s" % (tag, rn["id"]), look=r["look"], c=_wpt(tag, rn["c"]), size=rn["size"], h=gm.r1(th(tag, rn["h"])), height="high", height_m=r["h"])
		if rn["kind"] == "wall":
			o["breakable"] = {"kind": "wall"}
			info["walls"].append(o["id"])
		elif rn["kind"] == "fence":
			o["height"] = "low"
			o["breakable"] = {"kind": "fence"}
			info["fences"].append(o["id"])
		else:
			o["height"] = "low"
			info["hedges"].append(o["id"])
		if r.get("kit") and r["kit"] in KIT_PROPS:
			o["prop"] = r["kit"]
		obs.append(o)
	# ground decals: field / garden / yard first, then paths, then the streets (later layers draw above)
	order = {"field": 0, "garden": 1, "yard": 2, "path": 3, "street": 4}
	k = 0
	for dc in sorted(plan.decals, key=lambda d_: order[d_["look"]]):
		k += 1
		gr.append(dict(id="vil_%s_g%02d_%s" % (tag, k, dc["id"]), look=dc["look"], c=_wpt(tag, dc["c"]), size=dc["size"], h=gm.r1(th(tag, dc["h"]))))
		info["yards"].append(gr[-1]["id"])
	street_lines_ = [s["line"] for s in plan.streets]
	for pc in plan.pieces:  # paths to doors (2.5 m)
		if pc["role"] not in BREAKABLE_ROLES:
			continue
		dp = door_point(pc, 0.3)
		best = min((nearest_on(ln, dp) + (ln,) for ln in street_lines_), key=lambda t: t[0])
		dist, q = best[0], best[1]
		if dist < 3.5:
			continue
		sw = 0.5 * next(s["width"] for s in plan.streets if s["line"] is best[3])
		ln = dist - sw + 0.8
		if ln <= 0.5:
			continue
		v = ((q[0] - dp[0]) / dist, (q[1] - dp[1]) / dist)
		mid = (dp[0] + v[0] * (ln / 2.0 - 0.3), dp[1] + v[1] * (ln / 2.0 - 0.3))
		k += 1
		gr.append(dict(id="vil_%s_g%02d_path_%s" % (tag, k, pc["id"]), look="path", c=_wpt(tag, mid), size=(2.5, ln), h=gm.r1(th(tag, compass(v[0], v[1])))))
	for s in plan.streets:  # surfaced streets: a box per sample step, overlapping at the joints
		ln = s["line"]
		for i in range(len(ln) - 1):
			a, b = ln[i], ln[i + 1]
			sl = math.hypot(b[0] - a[0], b[1] - a[1])
			if sl < 0.5:
				continue
			k += 1
			gr.append(dict(id="vil_%s_g%02d_%s" % (tag, k, s["id"]), look="street", c=_wpt(tag, ((a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0)),
				size=(s["width"], sl + 1.2), h=gm.r1(th(tag, compass(b[0] - a[0], b[1] - a[1])))))
	frame_trees = list(plan.trees) + _orchard_trees(plan, {o["id"]: o for o in obs}, tag)
	trees = [dict(id="vil_%s_tree_%d" % (tag, i + 1), c=_wpt(tag, t)) for i, t in enumerate(frame_trees)]
	ent = [dict(id=e["id"], side=e["side"], point=list(_wpt(tag, e["point"])), dir_deg=gm.r1((e["dir"] + (180.0 if LAYOUTS[tag] else 0.0)) % 360.0), width_m=e["width"]) for e in plan.entries]
	streets = [dict(id=s["id"], kind=s["kind"], width_m=s["width"], clear_m=STREET_REQ[s["kind"]], points=[list(_wpt(tag, q)) for q in s["line"]]) for s in plan.streets]
	routes = [dict(id=r["id"], kind="village", **{"pass": r["pass_"]}, width_m=r["width"], points=[list(_wpt(tag, q)) for q in smooth(r["pts"], 2.0)]) for r in plan.routes]
	dressing = [dict(id="vil_%s_dr_%d" % (tag, k + 1), prop=pr, center=list(_wpt(tag, c)), heading_deg=gm.r1(th(tag, h))) for k, (pr, c, h) in enumerate(plan.dressing)]
	info.update(trees_spec=trees, entries=ent, streets=streets, drive_routes=routes, dressing=dressing)
	return dict(obstacles=obs, grounds=gr, info=info)


def entries(tag):
	"""[{id, side: 'lane'|'flank', point: [x, z] world, dir_deg (compass, pointing OUT of the pocket), width_m}]: where the village's roads leave the pocket."""
	return realise(tag)["info"]["entries"]


# --------------------------------------------------------------------------------------------------------------
# add_village (called by lanes_03.py inside an asym block)
# --------------------------------------------------------------------------------------------------------------
def add_village(b, tag):
	"""Adds the obstacles and ground decals of village `tag` ('n' / 's') to the builder (inside an asym block). Returns the info dict for the plan
	sidecar and the checks: houses / walls / fences / hedges / ruins / trees / yards ids, `entries`, `streets` (centre lines with width), `drive_routes`;
	plus the old keys `entrances` {lane, track, centre}, `routes` {name: line}, `lines`, `through` that the previous village_checks of lanes_03.py read."""
	R = realise(tag)
	info = R["info"]
	for g in R["grounds"]:
		b.ground(g["id"], g["look"], g["c"][0], g["c"][1], g["size"][0], g["size"][1], g["h"], mirror=False)
	for o in R["obstacles"]:
		b.box(o["id"], o["look"], o["c"][0], o["c"][1], o["size"][0], o["size"][1], o["h"], o["height"], o["height_m"], mirror=False)
		d = b.items[-1].d
		if "breakable" in o:
			d["breakable"] = o["breakable"]
		if "prop" in o:
			d["prop"] = o["prop"]
	trees = []
	for t in info.pop("trees_spec"):
		if b.tree(t["id"], t["c"][0], t["c"][1]):
			trees.append(t["id"])
	info["trees"] = trees
	ent = info["entries"]
	cs = _wpt(tag, plan_of(tag).centre)
	info["entrances"] = {"lane": [e["point"] for e in ent if e["side"] == "lane"], "track": [e["point"] for e in ent if e["side"] == "flank"], "centre": list(cs)}
	info["routes"] = {s["id"]: s["points"] for s in info["streets"]}
	info["lines"] = {r["id"]: [tuple(q) for q in r["points"]] for r in info["drive_routes"]}
	info["through"] = [r["id"] for r in info["drive_routes"] if r["id"].startswith("main_flank")][:2]
	return info


# --------------------------------------------------------------------------------------------------------------
# old keep-out discs and gate cells (lanes_03.py uses them until it switches to pocket())
# --------------------------------------------------------------------------------------------------------------
GATE_CELLS = {"n": ("cell_w_n_xn1", "cell_e_n_xn1"), "s": ("cell_w_s_xs1", "cell_e_s_xs1")}


def keep_discs():
	"""Discs (x, z, r) in world coordinates that cover both pockets (coarse: a 16 m grid inside the pocket, r 14)."""
	out = []
	poly = pocket_poly()
	for t in LAYOUTS:
		x = POCKET_X[0]
		while x <= POCKET_X[1]:
			z = TOP_SIDE
			while z <= 0.0:
				if inside(poly, (x, z), 6.0):
					q = tf(t, (x, z))
					out.append((q[0], q[1], 14.0))
				z += 16.0
			x += 16.0
	return out


# --------------------------------------------------------------------------------------------------------------
# checks on the built map
# --------------------------------------------------------------------------------------------------------------
def hull_dims():
	"""(width, length) of the widest hull of data/tanks (Tiger I 3.7 x 6.32 m)."""
	import glob
	best = (0.0, 0.0)
	for f in glob.glob(str(ROOT / "data" / "tanks" / "*" / "*.json")):
		h = json.loads(Path(f).read_text()).get("shape", {}).get("hull", {})
		if float(h.get("width_m", 0.0)) > best[0]:
			best = (float(h["width_m"]), float(h.get("length_m", 0.0)))
	return best


HULL_W, HULL_L = hull_dims()
SWEEP_CLEAR = 1.5  # the hull rectangle (oriented along the line) keeps this far from every solid obstacle
TURN_R = 3.96 + 0.3  # the turning disc of the Tiger (half diagonal 3.66 m + 0.3 m) plus 0.3 m


def _is_soft(o):
	"""Lone trees and breakable fences yield to a hull: not solid for passability."""
	return (o.get("look") == "tree" and o["kind"] == "box") or o.get("breakable", {}).get("kind") == "fence"


def solid_polys(m, ignore_ids=()):
	"""(id, polygon, bbox) of every obstacle a hull has to drive round: lone trees, breakable fences (they break on contact) and water excluded."""
	out = []
	for o in m["obstacles"]:
		if o.get("terrain") == "water" or _is_soft(o) or o["id"] in ignore_ids:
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
	"""Pairs (a, b, gap) where one of them is a village obstacle (`village_ids`), neither is soft (tree / fence), and the gap is in [1, 7) m: a village gap is
	either closed (< 1 m, a wall abutting a house) or >= 7 m (a hull passes). A house and its own remnant are one piece."""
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


def street_clearance(polys, line, step=1.0):
	"""[(point, clearance m = 2 x the distance from the centre line to the nearest solid, obstacle id)] every `step` m along `line`."""
	out = []
	for i in range(len(line) - 1):
		a, b = line[i], line[i + 1]
		ln = math.hypot(b[0] - a[0], b[1] - a[1])
		k = max(1, int(ln / step))
		for j in range(k + (1 if i == len(line) - 2 else 0)):
			t = j / float(k)
			q = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
			best = (1e9, None)
			for oid, po, (bx0, bz0, bx1, bz1) in polys:
				if bx0 > q[0] + 16 or bx1 < q[0] - 16 or bz0 > q[1] + 16 or bz1 < q[1] - 16:
					continue
				d = gm.pt_poly_dist(q, po)
				if gm.point_in_convex(q, po):
					d = 0.0
				if d < best[0]:
					best = (d, oid)
			out.append((q, 2.0 * best[0], best[1]))
	return out


def checks(m, tags=("n", "s")):
	"""The villages' own checks on the built map `m` (world coordinates): returns a list of problem strings (empty = fine). Per village: >= 2 lane and
	>= 2 flank entries, every entry the end of a drive route; every street keeps its clear width (main 14, side 9, court 7 m) between solid things;
	the largest hull's rectangle sweeps every drive route with >= 1.5 m to every solid thing; the route graph connects all entries; gap rule (closed
	< 1 m or >= 7 m); the drive strip of every breakable house opens onto free ground at both ends (nothing, not even a tree or fence); walls
	are 6.5-8 m spans; buildings, walls and fences stand inside the pocket; trees and fences stay off the streets."""
	errs = []
	polys_all = solid_polys(m)
	obs_all = [(o["id"], gm.poly_of(o)) for o in m["obstacles"] if o.get("terrain") != "water"]
	for tag in tags:
		R = realise(tag)
		info = R["info"]
		pre = "vil_%s_" % tag
		mine = [o for o in m["obstacles"] if o["id"].startswith(pre)]
		if not mine:
			errs.append("village %s: no obstacles on the map" % tag)
			continue
		ent = info["entries"]
		if sum(1 for e in ent if e["side"] == "lane") < 2 or sum(1 for e in ent if e["side"] == "flank") < 2:
			errs.append("village %s needs >= 2 entries on the lane side and >= 2 on the flank side" % tag)
		# pocket
		pk = [tuple(q) for q in pocket(tag)["poly"]]
		for o in mine:
			if o.get("look") == "tree":
				continue
			solid = True  # fences too: the generator's tree gap rule looks at them next to forest pieces
			for q in gm.poly_of(o):
				if not inside(pk, q, 0.15):
					errs.append("village %s: %s leaves the pocket at (%.1f, %.1f)" % (tag, o["id"], q[0], q[1]))
					break
				if solid and min(gm.pt_seg_dist(q, pk[i], pk[(i + 1) % len(pk)]) for i in range(len(pk))) < EDGE_GAP - 0.05:
					errs.append("village %s: the solid %s is closer than %.0f m to the pocket edge at (%.1f, %.1f) (M's obstacles stand outside it)" % (tag, o["id"], EDGE_GAP, q[0], q[1]))
					break
		# streets: clear width
		for s in info["streets"]:
			bad = None
			for q, cl, oid in street_clearance(polys_all, [tuple(p) for p in s["points"]]):
				if cl < s["clear_m"] - 1e-6 and (bad is None or cl < bad[1]):
					bad = (q, cl, oid)
			if bad:
				errs.append("village %s: street %s is only %.1f m clear at (%.0f, %.0f) next to %s (>= %.0f m)" % (tag, s["id"], bad[1], bad[0][0], bad[0][1], bad[2], s["clear_m"]))
		# routes: the largest hull rectangle
		for r in info["drive_routes"]:
			wh, wd = sweep_line(polys_all, [tuple(p) for p in r["points"]])
			if wh[0] < SWEEP_CLEAR:
				errs.append("village %s: route %s passes %.2f m from %s near (%.0f, %.0f) with the largest hull (>= %.1f m)" % (tag, r["id"], wh[0], wh[2], wh[1][0], wh[1][1], SWEEP_CLEAR))
		# every entry is the end of a route and the routes reach all of them
		ends = {}
		for r in info["drive_routes"]:
			for q in (r["points"][0], r["points"][-1]):
				ends.setdefault(tuple(gm.r1(v) for v in q), r["id"])
		for e in ent:
			if not any(math.hypot(e["point"][0] - q[0], e["point"][1] - q[1]) < 2.5 for q in ends):
				errs.append("village %s: entry %s is not the end of a drive route" % (tag, e["id"]))
		# route graph connectivity (routes meet where their points come within 1.5 m)
		comp = list(range(len(info["drive_routes"])))

		def find(a):
			while comp[a] != a:
				comp[a] = comp[comp[a]]
				a = comp[a]
			return a
		rs = info["drive_routes"]
		for i in range(len(rs)):
			for j in range(i + 1, len(rs)):
				if any(math.hypot(p[0] - q[0], p[1] - q[1]) < 1.5 for p in rs[i]["points"] for q in rs[j]["points"]):
					comp[find(i)] = find(j)
		if len({find(i) for i in range(len(rs))}) > 1:
			errs.append("village %s: the drive routes do not form one connected road network" % tag)
		# gap rule
		gv = gap_violations(m, [o["id"] for o in mine])
		for a_, b_, d_ in gv[:12]:
			errs.append("village %s gap rule: %s / %s are %.1f m apart (closed < 1 m or >= 7 m)" % (tag, a_, b_, d_))
		# nothing overlaps (the generator's own check would fail the build)
		others = [(o2["id"], gm.poly_of(o2)) for o2 in m["obstacles"] if o2.get("terrain") != "water"]
		for o in mine:
			po = gm.poly_of(o)
			for oid, p2 in others:
				if oid == o["id"] or (oid.startswith(pre) and oid < o["id"]):
					continue
				if gm.bbox_gap(po, p2) > 0.0:
					continue
				if gm.poly_overlap(po, p2):
					errs.append("village %s: %s overlaps %s" % (tag, o["id"], oid))
		# strips
		for o in mine:
			br = o.get("breakable", {})
			if br.get("kind") == "house":
				strip, ends_ = strip_of(o)
				for e in ends_:
					for oid, po in obs_all:
						if oid == o["id"]:
							continue
						if gm.bbox_gap(e, po) > 0.1:
							continue
						if gm.poly_overlap(e, po) or gm.poly_dist(e, po) < 0.05:
							errs.append("village %s: the drive strip of %s is blocked at one end by %s" % (tag, o["id"], oid))
							break
			elif br.get("kind") == "wall":
				ln = max(o["size"])
				if not (WALL_LEN[0] - 1e-6 <= ln <= WALL_LEN[1] + 1e-6):
					errs.append("village %s: wall %s is %.1f m (6.5-8 m)" % (tag, o["id"], ln))
		# dressing (wells, carts, ...): off every street corridor and drive route, outside every obstacle and strip window
		for dr in info["dressing"]:
			q = tuple(dr["center"])
			for s_ in info["streets"]:
				if min(math.hypot(q[0] - p_[0], q[1] - p_[1]) for p_ in s_["points"]) < s_["clear_m"] / 2.0 - 0.01 and dr["prop"] != "vk_well":
					errs.append("village %s: %s at (%.0f, %.0f) stands in the corridor of street %s" % (tag, dr["prop"], q[0], q[1], s_["id"]))
					break
			for r_ in info["drive_routes"]:
				if min(math.hypot(q[0] - p_[0], q[1] - p_[1]) for p_ in r_["points"]) < 3.0:
					errs.append("village %s: %s at (%.0f, %.0f) stands on drive route %s" % (tag, dr["prop"], q[0], q[1], r_["id"]))
					break
			dp = gm.box_poly(q, (2.0, 2.0), 0.0)
			for oid, p2 in others:
				if oid.startswith(pre) and gm.poly_dist(dp, p2) < 0.3:
					errs.append("village %s: %s at (%.0f, %.0f) is inside / against %s" % (tag, dr["prop"], q[0], q[1], oid))
			for o in mine:
				if o.get("breakable", {}).get("kind") == "house":
					for e in strip_of(o)[1] + [strip_of(o)[0]]:
						if gm.poly_dist(dp, e) < 0.5 or gm.poly_overlap(dp, e):
							errs.append("village %s: %s at (%.0f, %.0f) stands in the drive strip of %s" % (tag, dr["prop"], q[0], q[1], o["id"]))
							break
		# trees and fences stay off the streets
		for o in mine:
			if not _is_soft(o):
				continue
			po = gm.poly_of(o)
			for s in info["streets"]:
				if min(gm.pt_poly_dist(tuple(q), po) for q in s["points"][::2]) < s["clear_m"] / 2.0 - 0.01:
					errs.append("village %s: %s stands in the corridor of street %s" % (tag, o["id"], s["id"]))
					break
	return errs
