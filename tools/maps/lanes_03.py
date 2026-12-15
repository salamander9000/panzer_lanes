#!/usr/bin/env python3
"""Live map lanes_03 (ADR 0055, v2 layout approved by David 2026-12-08): the builder `build()` that gen_maps.py hosts as
`build_lanes_03`, its data, the plan sidecar and the numbers.

Own work, Python 3 stdlib only. Run through `python3 tools/maps/gen_maps.py` (writes data/maps/lanes_03.json,
design/proposals/maps/lanes_03.plan.json and numbers_lanes_03.json), not directly; `python3 tools/maps/lanes_03.py --out DIR [--variant w=,e=]`
builds into a scratch directory (the layout search).

Layout: the skeleton (lanes, HQs, bunkers, depots, pillboxes, heal points, approach houses, and the 4 front pillboxes per team) is
point-symmetric and checked; the web of cliff islands, forest blocks and clearings is grown per half from a seeded jittered hex
lattice of cells (lanes_rework_lib.cell_islands: streets of STREET_GAP m between neighbours) and differs between the halves
(ADR 0056). The four HQ corners are closed forest blocks; the flank tracks are 14-35 m winding paths (teeth, loops, pockets, exits;
lanes_v2_track.py). Open ground is closed by forest blocks until the largest open circle is small; rock outcrops cut the long lines of sight
of the streets. Trees: a lone tree is a 2 x 2 m axis-aligned box; woods are single convex forest polygons (look `forest`, compounds of convex
parts for the strips) whose visual trees only live in the plan sidecar.
"""

import argparse
import json
import math
import os
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
import lanes_v2_lib as v2  # noqa: E402
import lanes_v2_track as T  # noqa: E402
import lanes_03_villages as VL  # noqa: E402
import lanes_03_metrics as MET  # noqa: E402
from lanes_rework_lib import (RBuilder, Cfg, add_lanes, add_hq_heal, add_depot, house, lane_of, noisy_blob, cell_islands, strictify,  # noqa: E402
	tidy_poly, clip_halfplane, closest_pair, Streets, Grid, sample, dist_to_pts, STRUCT_LOOKS, cover_near, z_at, off, tangent_heading, fl, zflip, pmirror, extra_checks,
	compute_numbers, finish_plan, plan_json, format_numbers, plen, obstacle_polys, fairness, rel_diff, run_all_checks)

REPO = Path(__file__).resolve().parents[2]
OUT_DEFAULT = REPO / "out" / "lanes_03"
ID = "lanes_03"

BOUNDS = ((-450.0, -230.0), (450.0, 230.0))
HQX, DEPOT_X = -355.0, -170.0
LANE_A = [(-340, 0), (-291, 0), (-281, -44), (-272, -90), (-250, -125), (-170, -146), (-100, -125), (-35, -80)]
STREET_GAP = 15.0  # cells end this far apart (streets 15-18 m)
STREET_MIN = 14.0
LANE_OFF = 14.5  # cells keep this far from a lane centre line
OPEN_TARGET = 25.0
FILL_TARGET = 21.5  # the fill closes circles above this; the check wants <= OPEN_TARGET
OPEN_FAIL = 34.0  # island-villages round 2: 30 -> 34 (the rounder, shorter cliff islands leave bigger gaps; fill_open still closes what it can)
BREAKERS = True
OUTCROP_HALF = 4.0  # half width of a sight-breaking rock outcrop (a finger of rock 8 m wide)
LANE_EXEMPT = 20.0  # route stretches this close to a lane centre line belong to the lane (exempt); a sight line ends there
SIGHT_EXCEPTIONS = {}  # route id -> own limit (m): a named, documented leftover of the hand-fixes (tools/maps/README.md), empty when every street is under SIGHT_MAX
SIGHT_MAX = 70.0  # longest straight unobstructed line along a flank track (m); island streets: SIGHT_INNER
BASE_R = 60.0  # base zone round the HQ and the heal point (exempt from the open-circle rule)
BAND_X = 103.0  # centre line of the front band (|x|)
GATE_Z = 43.0  # |z| of the inner gates
PITCH = {"w": 47.0, "e": 45.0}
CROSS_RANGE = (-244.0, -6.0)  # crossing times between the lane strips, west half (depot x -170 minus 74 m)
FRONT_PB = {"lane": (-108.0, -143.0), "inner": (-120.0, -GATE_Z)}  # west, north; the others are the z-flip and the mirror
CORNER_Z = 70.0  # |z| where the corner blocks behind the HQs end (toward the axis)
TRACK_SEED = "r2"
# island-villages (2026-12-13): open central routes. The web of the inner halves is thinned (interior sites are dropped, their neighbours grow),
# every web island / forest block is shrunk by WEB_INSET m and its corners rounded with a radius of WEB_ROUND m (a convex polygon opened by a disc:
# no wedge, no sliver narrower than 2 x (inset + round)); the lane-side ring of cells (<= WEB_RING m from a lane) is only touched lightly.
WEB_THIN = 0.42  # share of the interior web sites dropped
WEB_RING = 40.0  # cells this near a lane centre line (polygon to line) are the lane-side ring: rounded lightly, kept down to WEB_MIN_AREA_RING
WEB_KEEP = 56.0  # sites this near a lane centre line are never dropped (they form the openings of the lane)
WEB_INSET, WEB_ROUND = 4.0, 8.0
WEB_INSET_RING, WEB_ROUND_RING = 3.0, 5.0
CLIFF_MAX_W = 80.0  # a web cell wider than this (incircle diameter) becomes forest instead of a cliff island (the old limit was 52 m; the thinned web has bigger cells)
ISL_ASPECT = 1.4  # a web cliff island is at most this much longer than wide (no slabs)
ISL_ROUND, ISL_INSET_RING, ISL_ROUND_RING = 14.0, 2.0, 9.0  # corner radius of a cliff island (the lane-side ring: lighter, it forms the openings)
WEB_MIN_AREA = 520.0  # a rounded web cell smaller than this is dropped (ring cells: WEB_MIN_AREA_RING)
WEB_MIN_AREA_RING = 280.0
GATE_CELLS = {c for cells in getattr(VL, "GATE_CELLS", {}).values() for c in cells}  # the four exit plazas that open into a village
KEEP_DISCS = VL.keep_discs() if hasattr(VL, "keep_discs") else []  # the two villages: nothing else (cells, forest blobs, filler ruins, scattered trees) comes inside
TREE_CLEAR = 0.8  # a lone tree stands >= this far from every other obstacle (island-villages: trees break on contact, so no gap rule for them)
SIGHT_INNER = 160.0  # island streets / the centre crossing: longest straight line (m); flank tracks keep SIGHT_MAX
CLEARING_KINDS = ("ruin", "farm", "wreck", "cover")

NOTE = (
	"Lanes 03 (ADR 0055 amendment 2026-12-03, the v2 layout approved by David 2026-12-08), 900 x 460 m, 3v3 to 5v5, all values estimated. Two bent wave lanes (904 m) leave each HQ as one stem between the two AT bunkers; between them lies a web of cliff islands, rock outcrops and forest blocks (look forest: convex polygons, 10 m high) with streets 14-18 m wide and 15-17 clearings (20-40 m) that each hold something (ruin, farm, wreck, cover); the four HQ corners are closed forest blocks. One depot per lane per half with its pillbox (label Pillbox), and a front line of four pillboxes per team (label Front pillbox, ids pillbox_front_<w|e>_<n|s>_<lane|inner>: one beside each lane and one at each inner gate, forward of the depots, > 60 m from every own depot) whose `gates` list the depot of their half and lane side: a front pillbox is never paired with a depot, and its depot stays locked until it is dead. Winding flank tracks (14-35 m wide: teeth, loops, pockets with cover, side exits into clearings) run along the north and south edge from lane mouth to lane mouth; they have no pillbox. Lone trees are 2 x 2 m axis-aligned boxes. The heal point (a team-owned repair objective) stands 50 m behind each HQ, 27 m to one side, in a cliff horseshoe of three long segments. Point-symmetric skeleton: lanes, HQs, spawns, bunkers, depots, pillboxes, front pillboxes, heal points and the approach houses have a twin at (-x, -z) (heading + 180, teams swapped, ids w<->e and n<->s). Deliberately asymmetric per half (not mirror images, still fair by the generator's fairness check): islands, outcrops, forest blocks, clearings, openings, woods and farms. `free_roam` and `mid_duel` are not mirror images either; the `hq` start places are ordered by lane side and x-mirrored (north places first, the same z order for both teams), so the bots that share the HQ stem do not cross. Generated by tools/maps/gen_maps.py (tools/maps/lanes_03.py): edit the generator, not this file."
)


VARIANT = {"w": "e", "e": "b"}  # seed suffix per half (the fairness search picks the layout that passes the 10 % checks)


def rng_of(*keys):
	return random.Random(":".join(str(k) for k in keys))


# --------------------------------------------------------------------------------------------------------------
# helpers (from the round-1 lanes_03: road ground, lane-ordered starts, the heal horseshoe)
# --------------------------------------------------------------------------------------------------------------
HEAL_MIN_ENEMY_M = 100.0  # no enemy-reachable point closer than this to a heal point (howitzer reach)


def island_height(oid):
	"""Cliff height (m) of an island: 10 to 12 in half-metre steps, seeded by the id (byte-stable)."""
	return round(random.Random("height:" + oid).uniform(10.0, 12.0) * 2.0) / 2.0


def lane_point(lane, p):
	"""Point of the polyline nearest to p."""
	best, bp = 1e18, None
	for q in sample(lane, 0.5):
		d = math.hypot(q[0] - p[0], q[1] - p[1])
		if d < best:
			best, bp = d, q
	return bp


def _lane_ordered_starts(b, cfg):
	"""Both lanes leave each HQ as one 12 m stem (the lanes only fork in front of the bunkers), so a bot whose lane lies on the other side of
	its start place than the bots next to it blocks the stem (B277). The bots' lane split is by slot (data/ai/match.json: slots 0 and 1 on
	lane 0 = the north lane, slots 2, 3, 4 on lane 1 = the south lane, the same physical lane for both teams), so the n-th start place of a
	team lies on the side of its lane: north places for slots 0 and 1, south places for slots 2 to 4. Both teams use the same z order (the
	starts are x-mirrored, not point-mirrored; 'hq' is a free start list here, like free_roam)."""
	sx = cfg.spawn_x
	places = ((sx, -9), (sx + 9, -5), (sx, 0), (sx, 9), (sx + 9, 5))
	b.starts["hq"] = []
	for x, z in places:
		b.start("hq", 0, x, z, 90)
	for x, z in places:
		b.start("hq", 1, -x, z, 270)
	b.free_starts.add("hq")


def ground_between(b, oid, look, a, c, width, ext=1.0):
	"""Ground box from a to c, `width` wide, each end `ext` m longer (two chained boxes overlap by 2 ext)."""
	dx, dz = c[0] - a[0], c[1] - a[1]
	ln = math.hypot(dx, dz)
	b.ground(oid, look, (a[0] + c[0]) / 2.0, (a[1] + c[1]) / 2.0, width, ln + 2.0 * ext, math.degrees(math.atan2(dx, -dz)))


def thin_polyline(pts, rng, step):
	"""The points of the polyline `pts` at arc-length stations `step` (min, max) m apart (a random gap each), the first and the last point included. A dense
	polyline must be thinned before `road_chain`: its boxes between two neighbouring points (~1 m) would all be shorter than 3 m and dropped (round 2: the main
	flank tracks had no road at all, only the sparse loop branches had)."""
	out = [pts[0]]
	want = rng.uniform(*step)
	run = 0.0
	for i in range(len(pts) - 1):
		a, c = pts[i], pts[i + 1]
		ln = math.hypot(c[0] - a[0], c[1] - a[1])
		while run + ln >= want and ln > 1e-9:
			t = (want - run) / ln
			out.append((a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t))
			a = out[-1]
			ln = math.hypot(c[0] - a[0], c[1] - a[1])
			run = 0.0
			want = rng.uniform(*step)
		run += ln
	if math.hypot(out[-1][0] - pts[-1][0], out[-1][1] - pts[-1][1]) > 1e-6:
		if len(out) > 1 and math.hypot(out[-1][0] - pts[-1][0], out[-1][1] - pts[-1][1]) < 4.0:
			out[-1] = tuple(pts[-1])   # a short tail: the last station moves to the end
		else:
			out.append(tuple(pts[-1]))
	return out


def road_chain(b, prefix, pts, rng, width=(6.0, 7.0), step=(11.0, 15.0), wobble=0.5, look="road", ext=2.5):
	"""Chain of rotated ground boxes along a polyline: stations every 11-15 m (and at every corner), the inner stations
	pushed sideways by up to `wobble` m so the track is not ruler straight; boxes 6-7 m wide, each end `ext` m longer so neighbours overlap."""
	total = sum(math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(len(pts) - 1))
	if len(pts) > 2 and total / (len(pts) - 1) < 4.0:
		pts = thin_polyline(pts, rng, step)   # a densely sampled plan route (the flank tracks, a point every ~1 m): stations every `step` m along it
	stations = [pts[0]]
	for i in range(len(pts) - 1):
		a, c = pts[i], pts[i + 1]
		ln = math.hypot(c[0] - a[0], c[1] - a[1])
		if ln < 1e-6:
			continue
		k = max(1, int(round(ln / rng.uniform(*step))))
		nx, nz = -(c[1] - a[1]) / ln, (c[0] - a[0]) / ln
		for j in range(1, k + 1):
			t = j / float(k)
			w = 0.0 if (j == k and i == len(pts) - 2) else rng.uniform(-wobble, wobble)
			stations.append((a[0] + (c[0] - a[0]) * t + nx * w, a[1] + (c[1] - a[1]) * t + nz * w))
	n = 0
	for i in range(len(stations) - 1):
		if math.hypot(stations[i + 1][0] - stations[i][0], stations[i + 1][1] - stations[i][1]) < 3.0:
			continue
		n += 1
		ground_between(b, "%s_%02d" % (prefix, n), look, stations[i], stations[i + 1], rng.uniform(*width), ext)
	return n


def hull(points):
	"""Convex hull (Andrew's monotone chain)."""
	pts = sorted(set((round(p[0], 1), round(p[1], 1)) for p in points))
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


def heal_horseshoe(b, cfg, hx, hz, toward):
	"""The heal point's cliff horseshoe as three long irregular convex segments: the inner face of each is a chord at least 21.5 m from the
	ring centre (the ring is 20 m), the outer outline is uneven, the cuts between them are shared radial edges, heights differ a little
	(10.5-12 m). Open toward the HQ (110 degrees)."""
	rng = rng_of("heal_horseshoe", cfg.hqx)
	a0, a1 = toward + 55.0, toward + 305.0
	sweeps = [rng.uniform(72.0, 88.0), rng.uniform(86.0, 98.0)]
	sweeps.append((a1 - a0) - sum(sweeps))
	cuts = [a0]
	for sw in sweeps:
		cuts.append(cuts[-1] + sw)
	r_cut_out = [rng.uniform(31.5, 33.0) for _ in cuts]
	for k in range(3):
		t0, t1 = cuts[k], cuts[k + 1]
		half = math.radians(t1 - t0) / 2.0
		apothem = rng.uniform(21.8, 23.0)
		r_in = apothem / math.cos(half)
		pts = []
		for t, ro in ((t0, r_cut_out[k]), (t1, r_cut_out[k + 1])):
			tr = math.radians(t)
			pts.append((hx + r_in * math.cos(tr), hz + r_in * math.sin(tr)))
			pts.append((hx + ro * math.cos(tr), hz + ro * math.sin(tr)))
		for f in (0.28, 0.5, 0.72):  # uneven outer vertices between the cuts
			tr = math.radians(t0 + (t1 - t0) * (f + rng.uniform(-0.05, 0.05)))
			ro = rng.uniform(33.0, 33.8)
			pts.append((hx + ro * math.cos(tr), hz + ro * math.sin(tr)))
		b.poly("heal_cliff_w_%02d" % (k + 1), "rock", hull(pts), "high", round(rng.uniform(10.5, 12.0) * 2.0) / 2.0, terrain="cliff")


# --------------------------------------------------------------------------------------------------------------
# builder: 2 x 2 m lone trees, forest blocks
# --------------------------------------------------------------------------------------------------------------
class V2Builder(RBuilder):
	"""RBuilder with the v2 tree rules: a lone tree is a 2 x 2 m axis-aligned box (heading 0); a tree gap is either <= 2 m (closed) or
	>= PASS_GAP (passable), never in between; trees keep >= PASS_GAP from every other obstacle. Forest blocks (look `tree`, poly,
	high 10 m) are registered per group with their parts."""

	def __init__(self, *a, **k):
		super().__init__(*a, **k)
		self.forests = {}  # group id -> {"parts": [ids], "polys": [pts]}
		self.removed_trees = 0
		self._cache = None

	def _add(self, cat, d, owner, tree, mirror):
		self._cache = None
		super()._add(cat, d, owner, tree, mirror)

	def rollback(self, snap):
		"""Forget every item added after `snap` (= len(self.items) taken before)."""
		for it in self.items[snap:]:
			if it.cat == "obstacle":
				self.asym_ids.discard(it.d["id"])
		self.items = self.items[:snap]
		self._cache = None

	def obstacle_cache(self):
		if self._cache is None:
			self._cache = []
			for it in self.items:
				if it.cat == "obstacle":
					po = gm.poly_of(it.d)
					self._cache.append((gm.bbox(po), po, it.tree, it.d.get("look")))
		return self._cache

	def tree_ok(self, x, z, h=0.0):
		poly = gm.box_poly((x, z), (v2.TREE_BOX, v2.TREE_BOX), 0.0)
		b0, b1 = self.bounds
		for px, pz in poly:
			if px < b0[0] + 4 or px > b1[0] - 4 or pz < b0[1] + 4 or pz > b1[1] - 4:
				return False
		for ln in self.lanes:
			if gm.polyline_poly_dist([tuple(p) for p in ln["points"]], poly) < 9.6:
				return False
		lim = TREE_CLEAR
		bx0, bz0, bx1, bz1 = x - 1.0, z - 1.0, x + 1.0, z + 1.0
		for (ox0, oz0, ox1, oz1), po, is_tree, look in self.obstacle_cache():
			if ox0 > bx1 + lim or ox1 < bx0 - lim or oz0 > bz1 + lim or oz1 < bz0 - lim:
				continue
			if gm.poly_dist(poly, po) < lim:
				return False
		for it in self.items_of("objective"):
			if math.hypot(it.d["pos"][0] - x, it.d["pos"][1] - z) < it.d["radius_m"] + 3.0:
				return False
		return True

	def tree(self, tid, x, z, h=0.0):
		x, z = gm.r1(x), gm.r1(z)
		if not self.tree_ok(x, z):
			self.culled += 1
			return False
		self.box(tid, "tree", x, z, v2.TREE_BOX, v2.TREE_BOX, 0.0, height="high", height_m=10.0, tree=True)
		self.items[-1].d["breakable"] = {"kind": "tree"}  # a lone tree breaks on tank contact (destructible_scenery.md)
		return True

	def forest_part(self, gid, oid, pts):
		pts = v2.dedupe(v2.r1p(pts))
		self.poly(oid, "tree", pts, "high", 10.0)
		g = self.forests.setdefault(gid, {"parts": [], "polys": []})
		g["parts"].append(oid)
		g["polys"].append(pts)

	def drop_obstacles(self, ids):
		self._cache = None
		ids = set(ids)
		self.items = [it for it in self.items if not (it.cat == "obstacle" and it.d["id"] in ids)]
		self.asym_ids -= ids


# --------------------------------------------------------------------------------------------------------------
# site lattice
# --------------------------------------------------------------------------------------------------------------
def lattice_sites(half, lane_n, avoid):
	"""Cell seeds of one half, authored on the north side (z <= 0, row 0 on the axis): list of (id_stem, x, z, rx, rz, rot, zone, row).
	`avoid(x, z)` -> True drops a seed."""
	sgn = -1.0 if half == "w" else 1.0
	P = PITCH[half]
	prow = P * 0.866
	rr = rng_of("lattice", half, VARIANT[half])
	out = []
	for j in range(0, 7):
		for i in range(0, 12):
			u = 10.0 + (i + 0.5 * (j % 2)) * P + (0.0 if j == 0 else rr.uniform(-0.15, 0.15) * P)
			x = sgn * (u if j else u + 0.0)
			z = -j * prow + (rr.uniform(-0.13, 0.13) * P if j else 0.0)
			if abs(x) > 436.0 or z < -218.0:
				continue
			if avoid(x, z):
				continue
			r0 = 0.84 * P * rr.uniform(0.92, 1.12)
			out.append((x, z, r0, r0 * rr.uniform(0.9, 1.1), rr.uniform(-90.0, 90.0), j))
	return out


def web_zone(x, z, row, lane_n):
	"""True for a lattice site inside the lane octagon (the web), False for the 'out' cells between a lane and the flank track."""
	return row == 0 or z > z_at(lane_n, x) + 12.0


def thin_web(ls, half, lane_n, lanes_both):
	"""Drops about WEB_THIN of the interior web sites (more than WEB_KEEP m from a lane, no two dropped sites within 1.25 pitch of each other): the
	cells of their neighbours grow into the space, so the web has fewer, bigger islands. Seeded per half; the south copies follow the north."""
	rr = rng_of("thin", half, VARIANT[half])
	cand = [k for k, (x, z, rx, rz, rot, row) in enumerate(ls)
		if web_zone(x, z, row, lane_n) and min(dist_to_pts((x, z), ln) for ln in lanes_both) > WEB_KEEP]
	rr.shuffle(cand)
	dropped = []
	for k in cand:
		if len(dropped) >= int(round(WEB_THIN * len(cand))):
			break
		if all(math.hypot(ls[k][0] - ls[d][0], ls[k][1] - ls[d][1]) >= 1.25 * PITCH[half] for d in dropped):
			dropped.append(k)
	gone = set(dropped)
	return [s_ for k, s_ in enumerate(ls) if k not in gone]


def round_poly(poly, inset, r):
	"""Convex polygon opened by a disc: shrunk by `inset` m, then every corner rounded with radius r. The result lies inside the polygon shrunk by
	`inset`; a polygon thinner than 2 x (inset + r) vanishes ([]), a wedge loses its tip. Returns the points rounded to 0.1 m (convex, strict)."""
	if len(poly) < 3:
		return []
	cx, cz = v2.centroid(poly)
	d = inset + r
	inner = list(poly)
	n = len(poly)
	for i in range(n):
		a, c = poly[i], poly[(i + 1) % n]
		ex, ez = c[0] - a[0], c[1] - a[1]
		ln = math.hypot(ex, ez)
		if ln < 1e-9:
			continue
		nx, nz = -ez / ln, ex / ln
		if (cx - a[0]) * nx + (cz - a[1]) * nz < 0:
			nx, nz = -nx, -nz  # inward
		inner = clip_halfplane(inner, nx, nz, nx * a[0] + nz * a[1] + d, keep_ge=True)
		if len(inner) < 3:
			return []
	if v2.area(inner) < 1.0:
		return []
	out = []
	m = len(inner)
	icx, icz = v2.centroid(inner)
	for i in range(m):
		p = inner[i]
		q0, q1 = inner[i - 1], inner[(i + 1) % m]
		a0 = _outward_angle(q0, p, icx, icz)
		a1 = _outward_angle(p, q1, icx, icz)
		while a1 < a0:
			a1 += 2.0 * math.pi
		if a1 - a0 > math.pi:
			a1 -= 2.0 * math.pi
			a0, a1 = a1, a0
		k = max(1, int(math.ceil((a1 - a0) / math.radians(20.0))))
		for j in range(k + 1):
			t = a0 + (a1 - a0) * j / float(k)
			out.append((p[0] + r * math.cos(t), p[1] + r * math.sin(t)))
	return strictify(tidy_poly(out, min_edge=1.2))


def _outward_angle(a, b, cx, cz):
	"""Angle (rad) of the outward normal of the edge a -> b of a polygon whose centroid is (cx, cz)."""
	ex, ez = b[0] - a[0], b[1] - a[1]
	nx, nz = ez, -ex
	if (cx - a[0]) * nx + (cz - a[1]) * nz > 0:
		nx, nz = -nx, -nz
	return math.atan2(nz, nx)


def cap_elongation(poly, aspect):
	"""A convex polygon shortened along its long axis (principal axis of its vertices) to at most `aspect` x its width: both ends are cut by lines
	across the axis, symmetric about the middle of the extent. A polygon already short enough is returned as it is."""
	n = len(poly)
	cx, cz = sum(p[0] for p in poly) / n, sum(p[1] for p in poly) / n
	sxx = sum((p[0] - cx) ** 2 for p in poly)
	szz = sum((p[1] - cz) ** 2 for p in poly)
	sxz = sum((p[0] - cx) * (p[1] - cz) for p in poly)
	th = 0.5 * math.atan2(2.0 * sxz, sxx - szz)
	ux, uz = math.cos(th), math.sin(th)
	a = [(p[0] - cx) * ux + (p[1] - cz) * uz for p in poly]
	b = [-(p[0] - cx) * uz + (p[1] - cz) * ux for p in poly]
	length, width = max(a) - min(a), max(b) - min(b)
	if length <= aspect * width:
		return poly
	mid = 0.5 * (max(a) + min(a))
	half = 0.5 * aspect * width
	out = clip_halfplane(poly, ux, uz, ux * cx + uz * cz + mid + half)
	out = clip_halfplane(out, ux, uz, ux * cx + uz * cz + mid - half, keep_ge=True)
	return out if len(out) >= 3 else poly


def open_web(info, meta, lane_n):
	"""Rounds the islands and forest blocks of the web (zone web*, not the front band, not forced clearings): see WEB_*. Cells that vanish or end
	smaller than WEB_MIN_AREA become 'drop'. Returns the number dropped."""
	lanes_both = [lane_n, zflip(lane_n)]
	dropped = 0
	for sid, inf in sorted(info.items()):
		mt = meta.get(sid)
		if not mt or mt.get("band") or mt.get("force") or inf.get("type") not in ("isl", "forest") or not mt["zone"].startswith("web"):
			continue
		cx, cz = v2.centroid(inf["poly"])
		ring = min(gm.polyline_poly_dist(ln, inf["poly"]) for ln in lanes_both) <= WEB_RING
		inset, rad = (WEB_INSET_RING, WEB_ROUND_RING) if ring else (WEB_INSET, WEB_ROUND)
		poly0 = inf["poly"]
		if inf["type"] == "isl":  # cliff islands read as slabs when long and pointed: cap the elongation, then open with a bigger disc (playtest round 2)
			poly0 = cap_elongation(poly0, ISL_ASPECT)
			inset, rad = (ISL_INSET_RING, ISL_ROUND_RING) if ring else (WEB_INSET, ISL_ROUND)
		poly = round_poly(poly0, inset, rad)
		if len(poly) < 3 or v2.area(poly) < (WEB_MIN_AREA_RING if ring else WEB_MIN_AREA):
			inf["type"] = "drop"
			dropped += 1
			continue
		inf["poly"] = poly
	return dropped


def build(mid_ruin=True):
	lane_n = LANE_A + [(-x, z) for x, z in reversed(LANE_A)]
	lane_s = zflip(lane_n)
	cfg = Cfg(HQX, lane_n, DEPOT_X)
	b = V2Builder(ID, "Lanes 03 (3v3-5v5, forest and rock web)", BOUNDS[0], BOUNDS[1], NOTE)
	b.tree_gap = 2.5
	add_lanes(b, cfg)
	add_hq_heal(b, cfg, heal_wall=heal_horseshoe)
	_lane_ordered_starts(b, cfg)
	approach = []
	for tag, s, label in (("n", -1, "Depot N"), ("s", 1, "Depot S")):
		add_depot(b, cfg, tag, s, label, off_pill=31.0)
		lane = lane_of(cfg, s)
		hx, hz = off(lane, DEPOT_X - 48.0, s * 19.0)
		house(b, "house_w_%s_a" % tag, hx, hz, 12, 12, tangent_heading(lane, DEPOT_X - 48.0))
		approach.append((hx, hz))
	pocket = []
	for tag, s_ in (("n", -1), ("s", 1)):  # two ruins flank each depot pocket (cover within 40 m of the depot; skeleton, mirrored)
		lane = lane_of(cfg, s_)
		for k, dxo in (("a", -36.0), ("b", 16.0)):
			x = DEPOT_X + dxo
			px, pz = off(lane, x, s_ * 27.0)
			b.box("ruin_depot_w_%s_%s" % (tag, k), "ruin", px, pz, 10, 8, tangent_heading(lane, x), "high", 4.0)
			pocket.append((px, pz))
	if mid_ruin:
		b.box("ruin_mid", "ruin", 0, 0, 14, 10, 0, "high", 4.0, mirror=False)
	b.ground("mud_hq_w", "mud", cfg.hqx, 0, 34, 30, 0)
	b.ground("village_hq_w", "village", cfg.hqx - 2, 1, 22, 20, 12)
	b.ground("village_heal_w", "village", cfg.heal[0], cfg.heal[1], 24, 24, -8)

	# --- front line (skeleton): 4 pillboxes per team, authored north-west, z-flip for the south, point mirror for the east ---------------
	front = []  # (id, x, z, gate (x, z), kind, half, depot)
	for tag, s in (("n", -1), ("s", 1)):
		for kind in ("lane", "inner"):
			x, z = FRONT_PB[kind]
			z = fl(s, z)
			if kind == "lane":
				hd = tangent_heading(lane_of(cfg, s), x)
				gate = (-BAND_X, z_at(lane_of(cfg, s), -BAND_X))
			else:
				hd = 90.0
				gate = (-BAND_X, fl(s, -GATE_Z))
			pid = "pillbox_front_w_%s_%s" % (tag, kind)
			b.box(pid, "pillbox", x, z, 6, 6, hd, "high", 2.5, owner=pid)
			b.objective(pid, "bunker", 0, x, z, 6, "Pillbox")
			front.append({"id": pid, "x": x, "z": z, "gate": gate, "kind": kind, "tag": tag})

	# --- flank tracks (round 2: bends, loops, pockets, exits) and the corner blocks behind the HQs; plan geometry first: the cells keep clear ---
	spec = T.pieces_spec(lambda x: z_at(lane_n, x))
	pieces = {"n_w": T.make_piece("n_w", spec["w"], TRACK_SEED), "n_e": T.make_piece("n_e", spec["e"], TRACK_SEED),
		"s_w": T.make_piece("s_w", T.rotate_spec(spec["e"], exit_at=(-38.0, 199.5)), TRACK_SEED, seed_key="n_e"), "s_e": T.make_piece("s_e", T.rotate_spec(spec["w"], exit_at=(52.0, 199.5)), TRACK_SEED, seed_key="n_w")}
	rect = (-448.0, -228.0, 448.0, 228.0)
	corners = {}
	for key, pc in pieces.items():
		poly = T.corner_polygon(pc, CORNER_Z, rect)
		parts = []
		if poly:
			for part in T.merge_convex(T.triangulate(poly)):
				part = strictify([(gm.r1(p[0]), gm.r1(p[1])) for p in part])
				if len(part) >= 3 and v2.area(part) > 8.0:
					parts.append(part)
		corners[key] = parts
	mains = [pc["main"] for pc in pieces.values()]

	# --- cells ---------------------------------------------------------------------------------------------------------------------------
	depots = [(DEPOT_X, z_at(lane_n, DEPOT_X)), (DEPOT_X, -z_at(lane_n, DEPOT_X)), (-DEPOT_X, z_at(lane_n, DEPOT_X)), (-DEPOT_X, -z_at(lane_n, DEPOT_X))]
	pill_depot = [(o["pos"][0], o["pos"][1]) for o in b.result()["objectives"] if o["id"].startswith("pillbox_") and "front" not in o["id"]]
	fronts_all = [(f["x"], f["z"]) for f in front] + [(-f["x"], -f["z"]) for f in front]
	bunkers = [(-HQX - 52.0 + 2 * 0, 0)]  # placeholder, replaced below
	bunker_x = cfg.bunker_x
	bunkers = [(bunker_x, -18), (bunker_x, 18), (-bunker_x, -18), (-bunker_x, 18)]
	hq = [(HQX, 0.0), (-HQX, 0.0)]
	heal = [cfg.heal, (-cfg.heal[0], -cfg.heal[1])]
	lanes_both = [lane_n, lane_s]

	def avoid(x, z):
		if abs(abs(x) - BAND_X) < 30.0:
			return True  # the band is authored by hand
		if any(math.hypot(x - hx, z - hz) < 80.0 for hx, hz in hq + heal):
			return True
		if min(dist_to_pts((x, z), ln) for ln in lanes_both) < 13.0:
			return True
		if any(math.hypot(x - dx, z - dz) < 34.0 for dx, dz in depots + pill_depot):
			return True
		if any(math.hypot(x - fx, z - fz) < 16.0 for fx, fz in fronts_all):
			return True
		if any(math.hypot(x - bx, z - bz) < 22.0 for bx, bz in bunkers):
			return True
		if math.hypot(x, z) < 12.0 and abs(z) < 1.0 and False:
			return True
		if any(math.hypot(x - kx, z - kz) < kr + 8.0 for kx, kz, kr in KEEP_DISCS):
			return True  # a village stands here
		if any(dist_to_pts((x, z), mn) < 34.0 for mn in mains):
			return True
		if any(gm.pt_poly_dist((x, z), part) < 26.0 for parts in corners.values() for part in parts):
			return True
		return False

	sites = []  # (id, x, z, rx, rz, rot)
	meta = {}  # id -> {"half", "zone", "row"}
	flips = {}  # id -> flipped id
	for half in ("w", "e"):
		sgn = -1.0 if half == "w" else 1.0
		ls = lattice_sites(half, lane_n, avoid)
		ls = thin_web(ls, half, lane_n, lanes_both)
		for k, (x, z, rx, rz, rot, row) in enumerate(ls):
			stem = "%s_%d" % (half, k + 1)
			zl = z_at(lane_n, x)  # north lane z at x (negative)
			if row == 0:
				zone = "web"
			else:
				zone = "web" if z > zl + 12.0 else "out"
			zone = zone + ("_nml" if abs(x) < BAND_X - 20.0 else "")
			if row == 0:
				sites.append(("cell_%s_m_%d" % (half, k + 1), x, 0.0, rx, rz, rot))
				meta["cell_%s_m_%d" % (half, k + 1)] = {"half": half, "zone": zone, "row": 0, "x": x, "z": 0.0}
			else:
				for tag, s in (("n", -1), ("s", 1)):
					cid = "cell_%s_%s_%d" % (half, tag, k + 1)
					sites.append((cid, x, fl(s, z), rx, rz, rot if s < 0 else -rot))
					meta[cid] = {"half": half, "zone": zone, "row": row, "x": x, "z": fl(s, z), "tag": tag}
		# an island in the fork between the two lanes behind the HQ (breaks the long street across it)
		sites.append(("isl_%s_m_f" % half, sgn * 258.0, 0.0, 12.0, 34.0, 0.0))
		meta["isl_%s_m_f" % half] = {"half": half, "zone": "band", "row": 0, "x": sgn * 258.0, "z": 0.0, "band": True, "tag": "m"}
		# the front band by hand (cliff): 2 cells per side of the axis + the long one on the axis
		bx = sgn * BAND_X
		sites.append(("isl_%s_n_b1" % half, bx, -86.0, 13.0, 36.0, 0.0))  # the band is staggered by 12 m: no straight street along it
		sites.append(("isl_%s_s_b1" % half, bx, 86.0, 13.0, 36.0, 0.0))
		sites.append(("isl_%s_m_b" % half, bx - sgn * 12.0, 0.0, 13.0, 64.0, 0.0))
		for cid, tg in (("isl_%s_n_b1" % half, "n"), ("isl_%s_s_b1" % half, "s"), ("isl_%s_m_b" % half, "m")):
			meta[cid] = {"half": half, "zone": "band", "row": 0, "x": bx, "z": 0.0, "band": True, "tag": tg}

	# side exits of the tracks: a clearing (round, 29 m across) 47 m from the route, behind the gap in the wall
	explicit, blockers_pre = {}, []
	def wall_quads(skip_key, skip_idx):
		out = []
		for k_, pc_ in pieces.items():
			for qi_, q_ in enumerate(pc_["quads_in"]):
				if not (k_ == skip_key and qi_ in skip_idx):
					out.append(q_)
			out += pc_["quads_out"]
		return out

	for key, pc in pieces.items():
		for k, ex in enumerate(pc["exits"]):
			R, nrm = pc["R"][ex["i"]], pc["normals"][ex["i"]]
			pos = None
			wq = wall_quads(key, set(pc["exit_quads"]))
			for D in (47.0, 50.0, 53.0, 56.0, 44.0, 60.0, 64.0):
				x, z = R[0] + nrm[0] * D, R[1] + nrm[1] * D
				if min(dist_to_pts((x, z), lane_n), dist_to_pts((x, z), lane_s)) < 38.0:
					continue
				if any(gm.pt_poly_dist((x, z), q) < 31.0 for q in wq):
					continue
				pos = (x, z)
				break
			if pos is None:
				pos = (R[0] + nrm[0] * 47.0, R[1] + nrm[1] * 47.0)
			x, z = pos
			half, tag = ("w" if x < 0 else "e"), ("n" if z < 0 else "s")
			cid = "cell_%s_%s_x%s%d" % (half, tag, key[0], k + 1)
			sites.append((cid, x + 0.5, z, 17.0, 17.0, 0.0))
			meta[cid] = {"half": half, "zone": "out", "row": 1, "x": x, "z": z, "tag": tag, "force": "clearing", "exit_of": key}
			explicit[cid] = [(x + 14.5 * math.cos(2.0 * math.pi * j / 16.0 + 0.3), z + 14.5 * math.sin(2.0 * math.pi * j / 16.0 + 0.3)) for j in range(16)]
			blockers_pre.append((x, z, 14.5, STREET_GAP + 0.3))

	blockers = list(blockers_pre)
	for dx, dz in depots:
		blockers.append((dx, dz, 22.0, 9.0))
	for px, pz in pill_depot:
		blockers.append((px, pz, 3.0, 11.0))
	for hx, hz in approach + [(-hx, -hz) for hx, hz in approach]:
		blockers.append((hx, hz, 7.0, 10.0))
	for hx, hz in pocket + [(-hx, -hz) for hx, hz in pocket]:
		blockers.append((hx, hz, 6.5, 12.0))
	for fx, fz in fronts_all:
		blockers.append((fx, fz, 3.0, 14.2))
	for bx, bz in bunkers:
		blockers.append((bx, bz, 3.0, 33.0))
	for hx, hz in hq:
		blockers.append((hx, hz, 30.0, 30.0))
	for hx, hz in heal:
		blockers.append((hx, hz, 34.0, 14.0))
	blockers.append((0.0, 0.0, 8.0, 19.0))
	for kx, kz, kr in KEEP_DISCS:
		blockers.append((kx, kz, kr, STREET_GAP))
	# the strips and corner blocks: small discs along their boundaries keep the cells STREET_GAP away
	def edge_discs(q, step=7.0):
		for i_ in range(len(q)):
			p0, p1 = q[i_], q[(i_ + 1) % len(q)]
			k = max(1, int(math.hypot(p1[0] - p0[0], p1[1] - p0[1]) / step))
			for j_ in range(k):
				t_ = j_ / float(k)
				blockers.append((p0[0] + (p1[0] - p0[0]) * t_, p0[1] + (p1[1] - p0[1]) * t_, 0.5, STREET_GAP + 0.2))

	for key, pc in pieces.items():
		for qi, q in enumerate(pc["quads_in"]):
			if qi not in pc["exit_quads"]:
				edge_discs(q)
		for q in pc["quads_out"]:
			edge_discs(q)
		for part in corners[key]:
			edge_discs(part, 9.0)
	polys = cell_islands(sites, blockers, [lane_n, lane_s], STREET_GAP, LANE_OFF, n=48, noise=0.2)
	polys.update({k: strictify([(gm.r1(p[0]), gm.r1(p[1])) for p in v]) for k, v in explicit.items()})
	return b, cfg, lane_n, lane_s, front, pieces, corners, sites, meta, polys, blockers



# --------------------------------------------------------------------------------------------------------------
# cell types, clearings, forests
# --------------------------------------------------------------------------------------------------------------
ZONE_P = {  # (cliff, forest, clearing) shares by zone
	"web": (0.40, 0.34, 0.26), "web_nml": (0.30, 0.46, 0.24), "out": (0.06, 0.55, 0.39), "out_nml": (0.08, 0.55, 0.37)}
PURPOSE = {"ruin": "ruin clearing", "farm": "farm", "wreck": "wreck field", "cover": "cover yard"}


def classify(sites, meta, polys, lane_n):
	"""Type per cell id: 'isl' (cliff), 'forest', 'clearing' (+ purpose), or 'drop'. Types are decided on the north / axis cell of
	a pair and copied to its z-flip, so the two sides of a half match; a copy whose own shape does not fit falls back to forest."""
	info = {}
	for sid, x, z, rx, rz, rot in sites:
		poly = polys.get(sid)
		if not poly or len(poly) < 3:
			info[sid] = {"type": "drop"}
			continue
		cx, cz, r = v2.incircle(poly, 1.5)
		info[sid] = {"poly": poly, "inc": (cx, cz, r), "area": v2.area(poly), "type": None}
	picks = {}
	for half in ("w", "e"):
		rr = rng_of("types", half, VARIANT[half])
		ids = sorted([sid for sid, mt in meta.items() if mt["half"] == half and not mt.get("band") and mt.get("tag", "n") in ("n", "m")])
		# clearings first: 7 cells of 20-40 m across, 58 m apart at least (zone-independent), then cliff / forest by the zone shares
		forced = [sid for sid in ids if meta[sid].get("force") == "clearing"]
		cand = [sid for sid in ids if not meta[sid].get("force") and info[sid].get("type") != "drop" and 20.0 <= 2.0 * info[sid]["inc"][2] <= 40.0 and not meta[sid]["zone"].startswith("band")]
		rr.shuffle(cand)
		chosen = list(forced)
		for sid in cand:
			if len(chosen) >= 5:
				break
			if all(math.hypot(meta[sid]["x"] - meta[o]["x"], meta[sid]["z"] - meta[o]["z"]) >= 58.0 for o in chosen):
				chosen.append(sid)
		for sid in ids:
			if info[sid].get("type") == "drop":
				picks[sid] = "drop"
				continue
			if sid in chosen:
				picks[sid] = "clearing"
				continue
			if meta[sid].get("force"):
				picks[sid] = meta[sid]["force"]
				continue
			cl, fo, ci = ZONE_P[meta[sid]["zone"]]
			t = "isl" if rr.random() < cl / (cl + fo) else "forest"
			if t == "isl" and 2.0 * info[sid]["inc"][2] > (CLIFF_MAX_W if meta[sid]["zone"].startswith("web") else 52.0):
				t = "forest"
			picks[sid] = t
	for sid, mt in meta.items():
		if mt.get("band"):
			info.setdefault(sid, {})["type"] = "isl"
			continue
		if info[sid].get("type") == "drop":
			continue
		key = sid
		if mt.get("tag") == "s":
			key = sid.replace("_s_", "_n_")
		t = mt.get("force") or picks.get(key, "forest")
		if t == "drop":
			t = "forest"
		if t == "clearing":
			d = 2.0 * info[sid]["inc"][2]
			if not 20.0 <= d <= 40.0:
				t = "forest"
		info[sid]["type"] = t
	# thin slivers: not worth an obstacle
	for sid, inf in info.items():
		if inf.get("type") in ("isl", "forest") and inf["inc"][2] < 4.5:
			inf["type"] = "drop"
	open_web(info, meta, lane_n)
	# purposes per half: the biggest clearings are farms (house + barn), the others cycle ruin / wreck / cover
	for half in ("w", "e"):
		cl = sorted([sid for sid, inf in info.items() if inf.get("type") == "clearing" and meta[sid]["half"] == half],
			key=lambda s_: -info[s_]["inc"][2])
		rr = rng_of("purpose", half)
		n_farm = max(2, len(cl) // 4)
		rest = ["ruin", "wreck", "cover"]
		for k, sid in enumerate(cl):
			if k < n_farm and info[sid]["inc"][2] >= 13.5:
				info[sid]["purpose"] = "farm"
			else:
				if k % 3 == 0:
					rr.shuffle(rest)
				info[sid]["purpose"] = rest[k % 3]
	return info


def poly_inside(poly, cell, margin):
	return all(v2.inside_depth(p, cell) >= margin for p in poly)


def clearing_contents(b, sid, inf, rr):
	"""Obstacles and decals of one clearing; returns its description {purpose, centre, diameter, items}."""
	cx, cz, r = inf["inc"]
	cell = inf["poly"]
	purpose = inf["purpose"]
	items = []
	tid = sid.replace("cell_", "")

	def fits(poly):
		return poly_inside(poly, cell, 3.0) and item_ok(b, [poly])

	if purpose == "farm" and r < 13.5:
		purpose = "ruin"
	for attempt in range(90):
		if attempt in (30, 60):  # nothing of this kind fits: a smaller one
			purpose = {"farm": "ruin", "ruin": "cover", "cover": "wreck", "wreck": "wreck"}[purpose]
		ang = rr.uniform(0.0, 180.0)
		ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
		if purpose == "farm":
			hp, bp = (cx - 7.0 * ca, cz - 7.0 * sa), (cx + 8.0 * ca, cz + 8.0 * sa)
			hh, bh = gm.r1(rr.uniform(-12.0, 12.0)), gm.r1(rr.uniform(-8.0, 8.0))
			pi_, pb = gm.box_poly(hp, (11, 11), hh), gm.box_poly(bp, (14, 10), bh)
			if fits(pi_) and fits(pb) and gm.poly_dist(pi_, pb) > 2.5:
				b.box("house_%s" % tid, "house", hp[0], hp[1], 11, 11, hh, "high", 5.0)
				b.box("barn_%s" % tid, "barn", bp[0], bp[1], 14, 10, bh, "high", 7.0)
				items += ["house_%s" % tid, "barn_%s" % tid]
				b.ground("village_%s" % tid, "village", cx, cz, min(2 * r, 30.0), min(2 * r - 2, 24.0), ang)
				b.ground("field_%s" % tid, "field", cx + 3.0 * sa, cz - 3.0 * ca, 14.0, 10.0, ang + 90.0)
				break
		elif purpose == "ruin":
			px, pz = cx + rr.uniform(-2.0, 2.0), cz + rr.uniform(-2.0, 2.0)
			hh = gm.r1(rr.uniform(-25.0, 25.0))
			pi_ = gm.box_poly((px, pz), (12, 10), hh)
			if fits(pi_):
				b.box("ruin_%s" % tid, "ruin", px, pz, 12, 10, hh, "high", 5.0)
				items.append("ruin_%s" % tid)
				wp = (px + 6.5 * ca, pz + 6.5 * sa)
				wh = gm.r1(ang + 90.0)
				ww = gm.box_poly(wp, (1.6, 8.0), wh)
				if fits(ww) and not gm.poly_overlap(ww, pi_) and gm.poly_dist(ww, pi_) > 2.0:
					b.box("wall_%s" % tid, "wall", wp[0], wp[1], 1.6, 8.0, wh, "high", 2.5)
					items.append("wall_%s" % tid)
				b.ground("village_%s" % tid, "village", cx, cz, min(2 * r, 26.0), min(2 * r - 2, 22.0), ang)
				break
		elif purpose == "wreck":
			p1 = (cx - 4.5 * ca, cz - 4.5 * sa)
			p2 = (cx + 4.5 * ca + 2.0 * sa, cz + 4.5 * sa - 2.0 * ca)
			h1, h2 = gm.r1(rr.uniform(0.0, 180.0)), gm.r1(rr.uniform(0.0, 180.0))
			q1, q2 = gm.box_poly(p1, (6.2, 2.1), h1), gm.box_poly(p2, (6.2, 2.1), h2)
			if fits(q1) and fits(q2) and gm.poly_dist(q1, q2) > 3.0:
				b.box("hulk_%s_1" % tid, "tank_traps", p1[0], p1[1], 6.2, 2.1, h1, "low", 1.0)
				b.box("hulk_%s_2" % tid, "tank_traps", p2[0], p2[1], 6.2, 2.1, h2, "low", 1.0)
				items += ["hulk_%s_1" % tid, "hulk_%s_2" % tid]
				b.ground("mud_%s" % tid, "mud", cx, cz, min(2 * r - 2, 22.0), min(2 * r - 4, 16.0), ang)
				break
		else:  # cover: three high wall pieces round the centre
			ok = True
			made = []
			for k in range(3):
				a = math.radians(ang + 120.0 * k)
				wp = (cx + 6.5 * math.cos(a), cz + 6.5 * math.sin(a))
				wh = gm.r1(math.degrees(a) + 90.0 + rr.uniform(-15.0, 15.0))
				poly = gm.box_poly(wp, (9.0, 1.6), wh)
				if not fits(poly):
					ok = False
					break
				made.append((wp, wh))
			if ok:
				for k, (wp, wh) in enumerate(made):
					b.box("wall_%s_%d" % (tid, k + 1), "wall", wp[0], wp[1], 9.0, 1.6, wh, "high", 2.5)
					items.append("wall_%s_%d" % (tid, k + 1))
				b.ground("mud_%s" % tid, "mud", cx, cz, min(2 * r - 2, 20.0), min(2 * r - 4, 16.0), ang)
				break
	else:
		return None
	return {"id": tid, "purpose": purpose, "label": PURPOSE[purpose], "pos": [gm.r1(cx), gm.r1(cz)], "diameter_m": gm.r1(2 * r), "items": items, "half": meta_half(sid)}


def meta_half(sid):
	return sid.split("_")[1]


# --------------------------------------------------------------------------------------------------------------
# lone trees: copses (closed clusters) and hedgerows (closed rows with passable gaps)
# --------------------------------------------------------------------------------------------------------------
def copse(b, prefix, cx, cz, rr, count=6, ok=None):
	"""Compact cluster of lone trees 3.2-3.8 m apart (gaps 1.2-1.8 m: closed). Returns the positions placed."""
	placed, tries = [], 0
	while len(placed) < count and tries < 90:
		tries += 1
		if not placed:
			x, z = cx, cz
		else:
			bx, bz = placed[rr.randrange(len(placed))]
			a, d = rr.uniform(0.0, 2.0 * math.pi), rr.uniform(3.2, 3.8)
			x, z = bx + math.cos(a) * d, bz + math.sin(a) * d
		if (ok is None or ok(x, z)) and b.tree("%s_%02d" % (prefix, len(placed) + 1), x, z):
			placed.append((gm.r1(x), gm.r1(z)))
	return placed


def hedgerow(b, prefix, a, ang_deg, length, rr, gaps=1, ok=None):
	"""Row of lone trees every 3.5-3.7 m along the direction `ang_deg` from `a`, `gaps` places where the step is 9.8 m (box gap
	about 7.8 m: passable) so the row is closed everywhere else. Returns the number of trees placed."""
	ux, uz = math.cos(math.radians(ang_deg)), math.sin(math.radians(ang_deg))
	est = int(length / 3.6)
	gap_at = set(rr.sample(range(2, max(3, est - 2)), min(gaps, max(0, est - 4)))) if est > 6 else set()
	s, k, placed = 0.0, 0, 0
	while s <= length:
		x, z = a[0] + ux * s, a[1] + uz * s
		if ok is not None and not ok(x, z):
			return -1
		if b.tree("%s_%02d" % (prefix, k + 1), x, z):
			placed += 1
		s += 9.8 if k in gap_at else rr.uniform(3.5, 3.7)
		k += 1
	return placed


# --------------------------------------------------------------------------------------------------------------
# routes
# --------------------------------------------------------------------------------------------------------------
def clr_at(p, polys, limit=14.0):
	return clearance(p, polys, limit)


from lanes_rework_lib import clearance, douglas_peucker  # noqa: E402


def polish_route(pts, polys, step=4.0, reach=6.0, cap=9.5, move_last=False):
	"""Move the points of a route (every `step` m) to the local maximum of the clearance within `reach` m (capped at `cap`), keep the
	two ends, simplify. Plan only."""
	smp = sample(pts, step)
	out = [smp[0]]
	for p in smp[1:-1]:
		best, bp = min(clr_at(p, polys, cap), cap), p
		s = reach
		cur = p
		while s > 0.4:
			moved = False
			for dx, dz in ((s, 0), (-s, 0), (0, s), (0, -s), (s, s), (s, -s), (-s, s), (-s, -s)):
				q = (cur[0] + dx, cur[1] + dz)
				if math.hypot(q[0] - p[0], q[1] - p[1]) > reach:
					continue
				c = min(clr_at(q, polys, cap), cap)
				if c > best + 1e-6:
					best, cur, moved = c, q, True
			if not moved:
				s /= 2.0
		out.append(cur)
	last = smp[-1]
	if move_last:
		best, cur = min(clr_at(last, polys, cap), cap), last
		for _ in range(6):
			for dx, dz in ((2, 0), (-2, 0), (0, 2), (0, -2), (1.5, 1.5), (-1.5, -1.5), (1.5, -1.5), (-1.5, 1.5)):
				q = (cur[0] + dx, cur[1] + dz)
				c = min(clr_at(q, polys, cap), cap)
				if c > best + 1e-6 and math.hypot(q[0] - last[0], q[1] - last[1]) <= 6.0:
					best, cur = c, q
		last = cur
	out.append(last)
	return douglas_peucker(out, 0.7)


def polish2(pts, polys):
	return polish_route(polish_route(pts, polys), polys, step=3.0, reach=4.0)


def lane_adjacent(info, meta, half, lane_n):
	"""North-side cells of a half touching the inner side of the north lane within 24 m, HQ side first."""
	out = []
	for sid, inf in info.items():
		mt = meta.get(sid)
		if not mt or mt["half"] != half or mt.get("tag") != "n" or inf.get("type") in (None, "drop"):
			continue
		poly = inf["poly"]
		cx, cz = v2.centroid(poly)
		if abs(cx) < BAND_X - 8.0 or abs(cx) > 290.0:
			continue
		d = min(gm.polyline_poly_dist(lane_n, poly), 99.0)
		if d <= 36.0 and cz > z_at(lane_n, cx) + 5.0:
			out.append((abs(cx), sid))
	out.sort(reverse=True)
	return [sid for _, sid in out]


# --------------------------------------------------------------------------------------------------------------
# assembly
# --------------------------------------------------------------------------------------------------------------
def half_of(x):
	return "w" if x < 0 else "e"


def tag_of(z):
	return "n" if z < 0 else "s"


def add_forest_group(b, gid, polys_pts, prefix=None):
	for k, pts in enumerate(polys_pts):
		oid = gid if len(polys_pts) == 1 else "%s_%02d" % (gid, k + 1)
		b.forest_part(gid, oid, pts)


def clear_of_all(b, polys_i, objectives=(), rings=6.0):
	"""True when no polygon overlaps any obstacle (not even a cliff) and none stands within `rings` m of an objective ring."""
	for (ox0, oz0, ox1, oz1), po, is_tree, look in b.obstacle_cache():
		for ip in polys_i:
			if gm.bbox_gap(ip, po) > 0.2:
				continue
			if gm.poly_overlap(ip, po):
				return False
	for ob in objectives:
		for ip in polys_i:
			if gm.pt_poly_dist(tuple(ob["pos"]), ip) < ob["radius_m"] + rings:
				return False
	return True


def item_ok(b, polys_i):
	"""True when none of the polygons overlaps a forest piece or lone tree, or stands 2-6.2 m from a forest piece (a lone tree breaks on contact:
	it only has to stay 0.3 m clear)."""
	for (ox0, oz0, ox1, oz1), po, is_tree, look in b.obstacle_cache():
		if look != "tree":
			continue
		for ip in polys_i:
			if gm.bbox_gap(ip, po) > v2.PASS_GAP + 0.1:
				continue
			g = gm.poly_dist(ip, po)
			if is_tree:
				if g <= 0.3:
					return False
			elif g <= 0.05 or v2.CLOSED_GAP < g < v2.PASS_GAP + 0.05:
				return False
	return True


def assemble(cells=True, villages=True, min_wall_area=12.0):
	"""The skeleton, the flank tracks and (cells=True) the old island web; round 2 (lanes_03_r2.py) builds with cells=False, villages=False."""
	b, cfg, lane_n, lane_s, front, pieces, corners, sites, meta, polys, blockers = build(mid_ruin=cells)
	info = classify(sites, meta, polys, lane_n)
	W = {"front": front, "pieces": pieces, "corners": corners, "info": info, "meta": meta, "lane_n": lane_n, "lane_s": lane_s, "cfg": cfg}
	clearings, notes = [], []
	bx_ = cfg.bunker_x
	bunkers = [(bx_, -18), (bx_, 18), (-bx_, -18), (-bx_, 18)]
	lanes_both = [lane_n, lane_s]
	with b.asym():
		# --- cells -----------------------------------------------------------------------------------------------------------------------
		for sid in sorted(info if cells else []):
			inf = info[sid]
			t = inf.get("type")
			if t in (None, "drop"):
				continue
			poly = v2.clip_rect(inf["poly"], -444.0, -224.0, 444.0, 224.0)
			poly = strictify(poly)
			if len(poly) < 3:
				inf["type"] = "drop"
				continue
			inf["poly"] = poly
			name = sid[5:] if sid.startswith("cell_") else sid[4:]
			if t == "isl":
				oid = sid if sid.startswith("isl_") else "isl_" + name
				b.poly(oid, "rock", poly, "high", island_height(oid), terrain="cliff")
				inf["oid"] = oid
			elif t == "clearing" and sid in GATE_CELLS:  # the exit plaza of a flank track that opens into a village: the village brings its own cover
				cx_, cz_, r_ = inf["inc"]
				cl = {"id": sid.replace("cell_", ""), "purpose": "village", "label": "village gate", "pos": [gm.r1(cx_), gm.r1(cz_)], "diameter_m": gm.r1(2 * r_),
					"items": [], "half": meta_half(sid)}
				clearings.append(cl)
				inf["oid"] = None
			elif t == "clearing":
				cl = clearing_contents(b, sid, inf, rng_of("content", sid))
				if cl is None:
					inf["type"] = "forest"
					t = "forest"
				else:
					clearings.append(cl)
					inf["oid"] = None
			if inf["type"] == "forest":
				gid = "forest_" + name
				add_forest_group(b, gid, [poly])
				inf["oid"] = gid
		# --- flank-track walls: one compound forest per side of the track chain (north / south, inner / outer) -------------------------
		chains = {}
		for key in sorted(pieces):
			pc = pieces[key]
			mouth = pc["R"][0] if abs(pc["R"][0][1]) < abs(pc["R"][-1][1]) else pc["R"][-1]
			near_mouth = {qi for qi, q in enumerate(pc["quads_in"]) if math.hypot(v2.centroid(q)[0] - mouth[0], v2.centroid(q)[1] - mouth[1]) < 14.0}
			for side, quads, skip in (("in", pc["quads_in"], set(pc["exit_quads"]) | near_mouth), ("out", pc["quads_out"], set())):
				for qi, q in enumerate(quads):
					if qi in skip:
						continue
					q = v2.clip_rect(q, -448.0, -228.0, 448.0, 228.0)
					q = strictify(q) if q else q
					if len(q) < 3:
						continue
					for ln in lanes_both:
						if gm.polyline_poly_dist(ln, q) < 11.5:
							cc = v2.centroid(q)
							pnear = min(sample(ln, 0.5), key=lambda t: (t[0] - cc[0]) ** 2 + (t[1] - cc[1]) ** 2)
							dd = math.hypot(cc[0] - pnear[0], cc[1] - pnear[1])
							if dd < 1e-6:
								q = []
								break
							nx, nz = (cc[0] - pnear[0]) / dd, (cc[1] - pnear[1]) / dd
							q = clip_halfplane(q, nx, nz, nx * pnear[0] + nz * pnear[1] + 11.0, keep_ge=True)
							q = strictify(q) if q else q
							if len(q) < 3:
								break
					if len(q) < 3:
						continue
					for bk in bunkers:
						if gm.pt_poly_dist(bk, q) < 31.0:
							cc = v2.centroid(q)
							dd = math.hypot(cc[0] - bk[0], cc[1] - bk[1])
							nx, nz = (cc[0] - bk[0]) / dd, (cc[1] - bk[1]) / dd
							q = clip_halfplane(q, nx, nz, nx * bk[0] + nz * bk[1] + 31.5, keep_ge=True)
							q = strictify(q) if q else q
							if len(q) < 3:
								break
					if len(q) < 3 or v2.area(q) < (min_wall_area if min(dist_to_pts(v2.centroid(q), ln) for ln in lanes_both) < 30.0 else 12.0):  # slivers beside a lane (the clipped mouth triangles) are dropped
						continue
					chains.setdefault("forest_flank_%s_%s" % (key[0], side), []).append((key, q))
		for gid in sorted(chains):
			chain, side_ = gid.rsplit("_", 1)
			count = {}
			for key, q in chains[gid]:
				count[key] = count.get(key, 0) + 1
				b.forest_part(gid, "%s_%s_%s_%02d" % (chain, key[2:], side_, count[key]), q)
		# --- loops (rock outcrop or forest block the path splits round), pockets with their cover, corner blocks --------------------------
		track_info = []
		for key in sorted(pieces):
			pc = pieces[key]
			for k, isl in enumerate(T.island_polys(pc)):
				poly = strictify([(gm.r1(p[0]), gm.r1(p[1])) for p in isl["poly"]])
				if isl["kind"] == "rock":
					oid = "rock_flank_%s_%d" % (key, k + 1)
					b.poly(oid, "rock", poly, "high", 3.5, terrain="cliff")
				else:
					oid = "forest_loop_%s_%d" % (key, k + 1)
					add_forest_group(b, oid, [poly])
				track_info.append({"key": key, "feature": "loop", "kind": isl["kind"], "id": oid, "pos": [gm.r1(isl["at"][0]), gm.r1(isl["at"][1])]})
			track_info.append({"key": key, "feature": "teeth", "count": len(pc["butts"])})
			for k, sp in enumerate(T.pocket_spots(pc)):
				t = sp["tangent"]
				hd = gm.r1(math.degrees(math.atan2(t[1], t[0])))
				i_, side = sp["i"], sp["side"]
				nrm = pc["normals"][i_]
				h_ = pc["h_in"][i_] if side > 0 else pc["h_out"][i_]
				ids_ = []
				placed_c = None
				for dd in (0.0, 0.8, 1.6, 2.4, 3.2, 4.0):  # slide the item toward the route until it keeps the tree gap rule to the walls
					u = side * (h_ - 7.0 - dd)
					c = (pc["R"][i_][0] + nrm[0] * u, pc["R"][i_][1] + nrm[1] * u)
					if sp["kind"] == "wall":
						polys_i = [gm.box_poly(c, (9.0, 1.6), hd)]
					elif sp["kind"] == "rocks":
						polys_i = [strictify([(gm.r1(p[0]), gm.r1(p[1])) for p in T.lens(c, t, 3.5, 2.0, 8)])]
					elif sp["kind"] == "wreck":
						polys_i = [gm.box_poly((c[0] + t[0] * 4.0 * sg, c[1] + t[1] * 4.0 * sg), (6.2, 2.1), hd) for sg in (-1.0, 1.0)]
					else:
						polys_i = []
						break
					if item_ok(b, polys_i):
						placed_c = c
						break
				if sp["kind"] != "trees" and placed_c is None:
					continue
				c = placed_c or sp["pos"]
				if sp["kind"] == "wall":
					b.box("wall_flank_%s_%d" % (key, k + 1), "wall", c[0], c[1], 9.0, 1.6, hd, "high", 2.5)
					ids_.append("wall_flank_%s_%d" % (key, k + 1))
				elif sp["kind"] == "rocks":
					oid = "rock_flank_pk_%s_%d" % (key, k + 1)
					b.poly(oid, "rock", polys_i[0], "high", 3.5, terrain="cliff")
					ids_.append(oid)
				elif sp["kind"] == "wreck":
					for j, sgn_ in enumerate((-1.0, 1.0)):
						oid = "hulk_flank_%s_%d_%d" % (key, k + 1, j + 1)
						b.box(oid, "tank_traps", c[0] + t[0] * 4.0 * sgn_, c[1] + t[1] * 4.0 * sgn_, 6.2, 2.1, hd, "low", 1.0)
						ids_.append(oid)
				else:  # tree clump tucked against the back wall (closed gap to the forest)
					n_ok = 0
					for j, off_ in enumerate((-5.0, -1.5, 2.0, 5.5)):
						u = side * (h_ - 2.4)
						if b.tree("tree_flank_%s_%d_%d" % (key, k + 1, j + 1), pc["R"][i_][0] + nrm[0] * u + t[0] * off_, pc["R"][i_][1] + nrm[1] * u + t[1] * off_):
							n_ok += 1
					if n_ok:
						ids_.append("tree_flank_%s_%d" % (key, k + 1))
				track_info.append({"key": key, "feature": "pocket", "kind": sp["kind"], "ids": ids_, "pos": [gm.r1(c[0]), gm.r1(c[1])], "side": "inner" if sp["side"] > 0 else "outer"})
			for ex in pc["exits"]:
				track_info.append({"key": key, "feature": "exit", "pos": [gm.r1(ex["at"][0]), gm.r1(ex["at"][1])]})
		for key in sorted(corners):
			if corners[key]:
				add_forest_group(b, "forest_corner_%s" % key, corners[key])
		if villages:
			W["villages"] = {tag: VL.add_village(b, tag) for tag in ("n", "s")}
	W["track_info"] = track_info
	return b, W, clearings


# --------------------------------------------------------------------------------------------------------------
# largest open circle and the fill
# --------------------------------------------------------------------------------------------------------------
def objective_discs(m):
	return [(o["pos"][0], o["pos"][1], o["radius_m"]) for o in m["objectives"]]


def open_state(b, lines, cell=2.0):
	"""Distance field to the nearest obstacle / map edge on a raster, and the mask of cells excluded from the largest-open-circle
	rule (lane strips, objective rings, the base zones round HQ and heal point, the flank tracks and street corridors)."""
	m = b.result()
	Ro = v2.Raster(BOUNDS, cell)
	for o in m["obstacles"]:
		Ro.mark_poly(gm.poly_of(o))
	Ro.mark_border()
	fo = Ro.dist()
	Rl = v2.Raster(BOUNDS, cell)
	for ln in m["lanes"]:
		Rl.mark_line([tuple(p) for p in ln["points"]])
	dl = Rl.dist()
	Rc = v2.Raster(BOUNDS, cell)
	for ln in lines:
		Rc.mark_line(ln)
	dc = Rc.dist()
	discs = objective_discs(m)
	bases = [(o["pos"][0], o["pos"][1]) for o in m["objectives"] if o["kind"] in ("hq",) or o["id"].startswith("heal_")]
	nx, nz = Ro.nx, Ro.nz
	R = [0.0] * (nx * nz)
	ex = bytearray(nx * nz)
	for j in range(nz):
		for i in range(nx):
			k = j * nx + i
			R[k] = max(0.0, fo[k] - 0.5 * cell)
			x, z = Ro.cxy(i, j)
			if dl[k] <= 6.0 or dc[k] <= 9.0:
				ex[k] = 1
				continue
			if any((x - cx) ** 2 + (z - cz) ** 2 <= r * r for cx, cz, r in discs) or any((x - hx) ** 2 + (z - hz) ** 2 <= BASE_R * BASE_R for hx, hz in bases):
				ex[k] = 1
	return Ro, R, ex, dl, dc


def open_allowed(m, lines):
	"""Exact version of the exclusion mask of open_state: centres of the largest-open-circle rule."""
	discs = objective_discs(m)
	bases = [(o["pos"][0], o["pos"][1]) for o in m["objectives"] if o["kind"] == "hq" or o["id"].startswith("heal_")]
	lanes = [[tuple(p) for p in ln["points"]] for ln in m["lanes"]]

	def ok(x, z):
		if any(dist_to_pts((x, z), ln) <= 6.0 for ln in lanes) or any(dist_to_pts((x, z), ln) <= 9.0 for ln in lines):
			return False
		if any((x - cx) ** 2 + (z - cz) ** 2 <= r * r for cx, cz, r in discs) or any((x - hx) ** 2 + (z - hz) ** 2 <= BASE_R * BASE_R for hx, hz in bases):
			return False
		return True
	return ok


def largest_open(b, lines, cell=2.0, top=6):
	"""(radius, (x, z), [(radius, x, z)...]) of the largest obstacle-free circle outside the excluded zones, refined with exact
	distances."""
	Ro, R, ex, dl, dc = open_state(b, lines, cell)
	m = b.result()
	polys = [(gm.bbox(po), po) for po in (gm.poly_of(o) for o in m["obstacles"])]
	allowed = open_allowed(m, lines)
	cand = sorted(((R[k], k) for k in range(len(R)) if not ex[k]), reverse=True)
	out = []
	for r, k in cand[:4000]:
		i, j = k % Ro.nx, k // Ro.nx
		x, z = Ro.cxy(i, j)
		if any(math.hypot(x - q[1], z - q[2]) < 10.0 for q in out):
			continue
		cx, cz, rr_ = v2.refine_open_circle((x, z), polys, BOUNDS, allowed=allowed)
		out.append((rr_, cx, cz))
		if len(out) >= top:
			break
	out.sort(reverse=True)
	return out[0][0], (out[0][1], out[0][2]), out


def fill_open(b, cfg, lines, max_iter=14):
	"""Close the biggest open circles with forest blobs (convex, noisy) until the largest is <= OPEN_TARGET m (or nothing more fits).
	A blob stands >= STREET_GAP from every obstacle, >= 12.5 m from a lane centre, >= 10.5 m from a plan route / flank track and
	>= BASE_R - 8 from the HQ and heal point. The centre of a blob is moved (hill climb) to where the biggest blob fits near the
	open circle. Returns the number placed."""
	placed = 0
	m0 = b.result()
	hq_heal = [(o["pos"][0], o["pos"][1]) for o in m0["objectives"] if o["kind"] == "hq" or o["id"].startswith("heal_")]
	lane_lines = [[tuple(p) for p in ln["points"]] for ln in m0["lanes"]]
	allowed = open_allowed(m0, lines)
	for it in range(max_iter):
		Ro, R, ex, dl, dc = open_state(b, lines)
		cand = sorted(((R[k], k) for k in range(len(R)) if not ex[k] and R[k] > FILL_TARGET), reverse=True)
		if not cand:
			break
		polys = [(gm.bbox(po), po) for po in (gm.poly_of(o) for o in b.result()["obstacles"])]

		def room(x, z):
			r = v2.exact_clear((x, z), polys, BOUNDS) - STREET_GAP - 0.4
			r = min(r, dist_to_pts((x, z), lane_lines[0]) - 12.5, dist_to_pts((x, z), lane_lines[1]) - 12.5)
			for ln in lines:
				r = min(r, dist_to_pts((x, z), ln) - 10.5)
			for hx, hz in hq_heal:
				r = min(r, math.hypot(x - hx, z - hz) - (BASE_R - 8.0))
			for kx, kz, kr in KEEP_DISCS:
				r = min(r, math.hypot(x - kx, z - kz) - kr - 6.0)
			for ob in m0["objectives"]:
				r = min(r, math.hypot(x - ob["pos"][0], z - ob["pos"][1]) - ob["radius_m"] - 3.0)
			return min(r, 17.5)

		mine = []
		tried = 0
		for r0, k in cand:
			if tried > 400:
				break
			i, j = k % Ro.nx, k // Ro.nx
			x, z = Ro.cxy(i, j)
			if any(math.hypot(x - q[0], z - q[1]) < 30.0 for q in mine):
				continue
			tried += 1
			best = room(x, z)
			s_ = 6.0
			while s_ > 0.7:
				moved = False
				for dx, dz in ((s_, 0), (-s_, 0), (0, s_), (0, -s_), (s_, s_), (s_, -s_), (-s_, s_), (-s_, -s_)):
					v = room(x + dx, z + dz)
					if v > best + 1e-6:
						best, x, z, moved = v, x + dx, z + dz, True
				if not moved:
					s_ /= 2.0
			if best < 7.5:
				continue
			sid = "forest_%s_%s_f%d" % (half_of(x), tag_of(z), placed + 1)
			rr = rng_of("fill", sid)
			scale = best / 1.28
			pts = []
			for _ in range(7):
				pts = noisy_blob(sid, x, z, scale, scale * rr.uniform(0.85, 1.15), rr.uniform(0.0, 180.0), n=16, amp=0.22)
				pts = strictify(v2.clip_rect(pts, -444.0, -224.0, 444.0, 224.0)) if pts else []
				if len(pts) < 3:
					break
				bad = False
				for (bx0, bz0, bx1, bz1), po in polys:
					if gm.bbox_gap(pts, po) > STREET_GAP:
						continue
					if gm.poly_dist(pts, po) < STREET_GAP - 0.3:
						bad = True
						break
				if not bad:
					break
				scale *= 0.88
			else:
				pts = []
			if len(pts) >= 3 and v2.area(pts) > 120.0:
				with b.asym():
					b.forest_part(sid, sid, pts)
				placed += 1
				mine.append((x, z))
				polys.append((gm.bbox(pts), pts))
		if not mine:
			break
	return placed


def fill_content(b, lines, max_circles=14):
	"""What forest blobs cannot close (lane verges, the fork between the lanes): a ruin (12 x 10 m, high 4 m) in the middle of each
	remaining open circle above OPEN_TARGET m. Returns the list of ruins placed ({id, pos})."""
	out = []
	m0 = b.result()
	bunker_pts = [tuple(o["pos"]) for o in m0["objectives"] if o["id"].startswith("bunker_hq_")]  # a filler ruin keeps the 30 m of open ground round an HQ bunker
	polys0 = None
	for it in range(3):
		res = largest_open(b, lines, top=max_circles)
		todo = [c for c in res[2] if c[0] > OPEN_TARGET - 0.5]
		if not todo:
			break
		polys0 = [(gm.bbox(po), po) for po in (gm.poly_of(o) for o in b.result()["obstacles"])]
		for r, x0, z0 in todo:
			if any(math.hypot(x0 - q["pos"][0], z0 - q["pos"][1]) < 20.0 for q in out) or any(math.hypot(x0 - kx, z0 - kz) < kr for kx, kz, kr in KEEP_DISCS):
				continue
			best, bp = -1e9, None
			for dx in range(-15, 16, 3):
				for dz in range(-15, 16, 3):
					x, z = x0 + dx, z0 + dz
					if math.hypot(dx, dz) > 15.0 or any(math.hypot(x - kx, z - kz) < kr + 8.0 for kx, kz, kr in KEEP_DISCS) or any(math.hypot(x - bx_, z - bz_) < 40.0 for bx_, bz_ in bunker_pts):
						continue
					lane_d = min(dist_to_pts((x, z), [tuple(p) for p in ln["points"]]) for ln in m0["lanes"])
					line_d = min(dist_to_pts((x, z), ln) for ln in lines)
					ring = min(math.hypot(x - o["pos"][0], z - o["pos"][1]) - o["radius_m"] - 9.0 for o in m0["objectives"])
					sc = min(v2.exact_clear((x, z), polys0, BOUNDS) - 16.0, lane_d - 18.0, line_d - 14.5, ring)
					if sc > best:
						best, bp = sc, (x, z)
			if bp is None or best < 0.0:
				continue
			x, z = bp
			hd = gm.r1(rng_of("content", round(x), round(z)).uniform(-30.0, 30.0))
			oid = "ruin_%s_%s_x%d" % (half_of(x), tag_of(z), len(out) + 1)
			with b.asym():
				b.box(oid, "ruin", x, z, 12.0, 10.0, hd, "high", 4.0)
			out.append({"id": oid, "pos": [gm.r1(x), gm.r1(z)]})
	return out


# --------------------------------------------------------------------------------------------------------------
# finishing: lone trees, plan routes, fill, roads, visual trees
# --------------------------------------------------------------------------------------------------------------
def balance_cover(b, lines):
	"""Fairness by design: the high cover within 40 m of the depots must not differ by more than 1 between the halves. A depot with fewer than
	(most - 1) pieces / tree clusters gets a ruin (12 x 10 m, high 4 m) in the best free spot 18-34 m from the depot. Returns the ruins placed."""
	m0 = b.result()
	objs = {o["id"]: o for o in m0["objectives"]}
	depots = sorted(i for i, o in objs.items() if o["kind"] == "depot")
	mv0 = numbers_view(m0)
	cnt = {d: sum(cover_near(mv0, objs[d]["pos"])) for d in depots}
	target = max(cnt.values()) - 1
	out = []
	for d in depots:
		need = target - cnt[d]
		for k in range(max(0, need)):
			m1 = b.result()
			polys0 = [(gm.bbox(po), po) for po in (gm.poly_of(o) for o in m1["obstacles"])]
			dx0, dz0 = objs[d]["pos"]
			best, bp = -1e9, None
			for rad in (20, 24, 28, 32):
				for ang in range(0, 360, 15):
					x, z = dx0 + rad * math.cos(math.radians(ang)), dz0 + rad * math.sin(math.radians(ang))
					lane_d = min(dist_to_pts((x, z), [tuple(p) for p in ln["points"]]) for ln in m1["lanes"])
					line_d = min(dist_to_pts((x, z), ln) for ln in lines)
					ring = min(math.hypot(x - o["pos"][0], z - o["pos"][1]) - o["radius_m"] - 9.0 for o in m1["objectives"])
					sc = min(v2.exact_clear((x, z), polys0, BOUNDS) - 14.0, lane_d - 18.0, line_d - 14.5, ring)
					if sc > best:
						best, bp = sc, (x, z)
			if bp is None or best < 0.0:
				continue
			x, z = bp
			hd = gm.r1(rng_of("balance", d, k).uniform(-30.0, 30.0))
			oid = "ruin_bal_%s_%d" % (d[6:], k + 1)
			with b.asym():
				b.box(oid, "ruin", x, z, 12.0, 10.0, hd, "high", 4.0)
			out.append({"id": oid, "pos": [gm.r1(x), gm.r1(z)], "depot": d})
	return out


def scatter_lone(b, lines, W):
	"""Lone trees (2 x 2 m boxes) in the open pockets: hedgerows (closed rows with one passable gap), copses (closed clusters) and
	single edge trees 1-2 m off a forest or cliff (closed gap). Every tree stands >= 9.5 m from the plan routes. Returns counts."""
	rr = rng_of("scatter")

	bk = [(W["cfg"].bunker_x * sx, 18.0 * sz) for sx in (-1, 1) for sz in (-1, 1)]

	def ok(x, z):
		return (not any(dist_to_pts((x, z), ln) < 9.5 for ln in lines) and all(math.hypot(x - bx, z - bz) > 36.0 for bx, bz in bk)
			and not any(math.hypot(x - kx, z - kz) < kr + 3.0 for kx, kz, kr in KEEP_DISCS))

	counts = {"hedgerows": 0, "copses": 0, "edge": 0}
	for tries, kind in ((1500, "hedgerows"), (600, "copses")):
		want = 8 if kind == "hedgerows" else 10
		for _ in range(tries):
			if counts[kind] >= want:
				break
			x, z = rr.uniform(-430.0, 430.0), rr.uniform(-215.0, 215.0)
			snap = len(b.items)
			if kind == "hedgerows":
				n = hedgerow(b, "tree_hdg_%d" % (counts[kind] + 1), (x, z), rr.uniform(0.0, 360.0), rr.uniform(20.0, 32.0), rr, 1, ok)
				good = n >= 6
			else:
				n = len(copse(b, "tree_cop_%d" % (counts[kind] + 1), x, z, rr, rr.randint(4, 6), ok))
				good = n >= 4
			if good:
				counts[kind] += 1
			else:
				b.rollback(snap)
	# edge trees
	for gid in sorted(b.forests):
		if gid.startswith("forest_flank"):
			continue
		g = b.forests[gid]
		for oid, pts in zip(g["parts"], g["polys"]):
			if v2.area(pts) < 150.0 or counts["edge"] >= 40:
				continue
			cc = v2.centroid(pts)
			for i in range(len(pts)):
				if rr.random() > 0.3:
					continue
				a_, c_ = pts[i], pts[(i + 1) % len(pts)]
				t = rr.uniform(0.25, 0.75)
				px, pz = a_[0] + (c_[0] - a_[0]) * t, a_[1] + (c_[1] - a_[1]) * t
				dx, dz = px - cc[0], pz - cc[1]
				ln = math.hypot(dx, dz)
				x, z = px + dx / ln * 2.3, pz + dz / ln * 2.3
				if ok(x, z) and b.tree("tree_edge_%d" % (counts["edge"] + 1), x, z):
					counts["edge"] += 1
	return counts


def band_gates(info):
	"""The inner gate of each half's front band (north): midpoint of the closest pair of the band cell and the axis cell."""
	out = {}
	for half in ("w", "e"):
		pa, pb, d = closest_pair(info["isl_%s_n_b1" % half]["poly"], info["isl_%s_m_b" % half]["poly"])
		ux, uz = -(pb[1] - pa[1]), pb[0] - pa[0]
		ln = math.hypot(ux, uz)
		out[half] = {"center": ((pa[0] + pb[0]) / 2.0, (pa[1] + pb[1]) / 2.0), "width_m": d, "dir": (ux / ln, uz / ln)}
	return out


def build_plan(b, W):
	"""Plan sidecar: flank tracks, openings, street routes through the web, gate routes, centre crossing, crossings."""
	info, meta, lane_n, lane_s, cfg = W["info"], W["meta"], W["lane_n"], W["lane_s"], W["cfg"]
	m = b.result()
	polys = obstacle_polys(m)
	pcs = W["pieces"]
	flank_n = [tuple(p) for p in pcs["n_w"]["main"]] + [tuple(p) for p in pcs["n_e"]["main"][1:]]
	flank_s = [tuple(p) for p in pcs["s_e"]["main"]] + [tuple(p) for p in pcs["s_w"]["main"][1:]]
	plan = {"routes": [], "crossings": [], "openings": [], "notes": []}
	plan["routes"].append({"id": "flank_n", "name": "Flank track (sneak leg)", "kind": "flank", "pts": flank_n, "group": "flank", "clear": 3.0})
	plan["routes"].append({"id": "flank_s", "name": "Flank track (sneak leg)", "kind": "flank", "pts": flank_s, "group": "flank", "clear": 3.0})
	for key in sorted(pcs):
		for k, alt in enumerate(pcs[key]["alts"]):
			plan["routes"].append({"id": "flank_loop_%s_%d" % (key, k + 1), "name": "Flank track loop branch", "kind": "loop", "pts": [tuple(p) for p in alt],
				"group": "flank_loop", "clear": 3.0})
	W["corridors"] = [d for pc in pcs.values() for d in pc["corridor"]]
	grid = Grid(m)
	streets = Streets(grid)
	streets.WIDE = 26.0
	problems = []
	for half in ("w", "e"):
		adj = lane_adjacent(info, meta, half, lane_n)
		if len(adj) < 4:
			problems.append("half %s: only %d cells touch the inner side of the north lane (need 4 for 3 openings)" % (half, len(adj)))
			continue
		for k in range(3):
			ia, ib = adj[k], adj[k + 1]
			pa, pb, dist_ = closest_pair(info[ia]["poly"], info[ib]["poly"])
			v = ((pa[0] + pb[0]) / 2.0, (pa[1] + pb[1]) / 2.0)
			ux, uz = -(pb[1] - pa[1]), pb[0] - pa[0]
			ln_ = math.hypot(ux, uz)
			ux, uz = ux / ln_, uz / ln_
			lp = lane_point(lane_n, v)
			if ux * (lp[0] - v[0]) + uz * (lp[1] - v[1]) < 0:
				ux, uz = -ux, -uz
			mouth = v
			for _ in range(400):
				mouth = (mouth[0] + ux, mouth[1] + uz)
				if dist_to_pts(mouth, lane_n) < 1.5:
					break
			length = 14.0
			end = (v[0] - ux * length, v[1] - uz * length)
			while length > 5.0 and clr_at(end, polys, 9.0) < 6.0:
				length -= 3.0
				end = (v[0] - ux * length, v[1] - uz * length)
			path = polish_route([mouth, v, end], polys, move_last=True)
			trim = OPENING_TRIM.get((half, k), 0.0)
			if trim > 0.0:  # the opening ends earlier: the corridor behind it stays free for an authored outcrop
				dense = sample(path, 1.0)
				path = dense[:max(3, len(dense) - int(trim))]
			plan["openings"].append({"id": "o_%s_n%d" % (half, k + 1), "lane": "n", "half": half, "pos": v, "path": path, "clear": 3.5 if k == 0 else 4.0, "gap_m": round(dist_, 1)})
			plan["openings"].append({"id": "o_%s_s%d" % (half, k + 1), "lane": "s", "half": half, "pos": (v[0], -v[1]), "path": zflip(path), "clear": 3.5 if k == 0 else 4.0, "gap_m": round(dist_, 1)})
			end = path[-1]
			inner = streets.route(end, (end[0], -end[1]))
			if inner is None:
				problems.append("no street route for opening o_%s_n%d" % (half, k + 1))
				continue
			cross = polish2(path[:-1] + inner + zflip(list(reversed(path)))[1:], polys)
			plan["routes"].append({"id": "street_%s_%d" % (half, k + 1), "name": "Island street", "kind": "inner", "pts": cross, "group": "street", "clear": 4.0})
	c0 = (0.0, z_at(lane_n, 0.0))
	centre = streets.route(c0, (0.0, -c0[1]))
	centre = polish_route(centre, polys)
	plan["routes"].append({"id": "centre_x", "name": "Centre crossing", "kind": "crossing", "pts": centre, "group": "centre", "clear": 4.0})
	# gate routes: through each inner gate of the front band, from the no-man's land to the own side
	gates = band_gates(info)
	gate_routes = {}
	for half, sgn in (("w", -1.0), ("e", 1.0)):
		g = gates[half]
		gx, gz, ux, uz = g["center"][0], g["center"][1], g["dir"][0], g["dir"][1]
		if ux * sgn > 0:  # point u toward the centre of the map
			ux, uz = -ux, -uz
		def free_at(d):
			for dd in (d, d - 6.0, d - 12.0, d - 18.0, d - 24.0):
				if dd < 6.0:
					break
				q = (gx + ux * dd, gz + uz * dd)
				if clr_at(q, polys, 9.0) >= 7.0:
					return q
			return (gx, gz)
		a = free_at(38.0)
		c = (gx - ux * 6.0, gz - uz * 6.0)
		r1_ = streets.route(a, (gx, gz))
		r2_ = streets.route((gx, gz), c)
		if r1_ is None or r2_ is None:
			problems.append("no gate route at %s" % ((gx, gz),))
			continue
		pts = polish_route(r1_ + r2_[1:], polys)
		gate_routes[half] = pts
		plan["routes"].append({"id": "gate_%s_n" % half, "name": "Front gate (inner)", "kind": "inner", "pts": pts, "group": "gate", "clear": 4.0})
		plan["routes"].append({"id": "gate_%s_s" % half, "name": "Front gate (inner)", "kind": "inner", "pts": zflip(pts), "group": "gate", "clear": 4.0})
	return plan, grid, streets, gate_routes, problems


# --------------------------------------------------------------------------------------------------------------
# tree gap rule, street widths
# --------------------------------------------------------------------------------------------------------------
def is_treeclass(o):
	"""Forest pieces (look tree, polygon). Lone trees are exempt from the gap rule: they break on tank contact (destructible_scenery.md)."""
	return o.get("look") == "tree" and o["kind"] == "poly"


def group_of(oid, b):
	"""Forest group of an obstacle id; the outer wall pieces of a track piece and its corner block count as one forest (they share edges)."""
	if oid.startswith("forest_corner_"):
		return "family_outer_" + oid[len("forest_corner_")]
	if oid.startswith("forest_flank_") and "_out_" in oid:
		return "family_outer_" + oid.split("_")[2]
	for gid, g in b.forests.items():
		if oid in g["parts"]:
			return gid
	return oid


def tree_gap_violations(b, m, limit=None):
	"""Pairs (A, B, gap) with A a tree / forest piece, B any other obstacle (not a part of the same forest) and CLOSED_GAP < gap <
	PASS_GAP."""
	limit = limit or v2.PASS_GAP
	obs = [(o, gm.poly_of(o)) for o in m["obstacles"] if o.get("terrain") != "water"]
	box = [gm.bbox(po) for _, po in obs]
	grp = {o["id"]: group_of(o["id"], b) for o, _ in obs if is_treeclass(o)}
	out = []
	for i in range(len(obs)):
		a, pa = obs[i]
		if not is_treeclass(a):
			continue
		ax0, az0, ax1, az1 = box[i]
		for j in range(len(obs)):
			if i == j:
				continue
			o2, p2 = obs[j]
			if is_treeclass(o2) and j < i:
				continue
			bx0, bz0, bx1, bz1 = box[j]
			if bx0 > ax1 + limit or bx1 < ax0 - limit or bz0 > az1 + limit or bz1 < az0 - limit:
				continue
			if is_treeclass(o2) and grp[a["id"]] == grp[o2["id"]]:
				continue
			if b.owners().get(o2["id"]) is not None and False:
				continue
			d = gm.poly_dist(pa, p2)
			if v2.CLOSED_GAP < d < limit - 1e-6:
				out.append((a["id"], o2["id"], round(d, 2)))
	return out


def prune_trees(b):
	"""Remove lone trees until the gap rule holds (the dressing yields, never the layout). Returns the number removed."""
	removed = 0
	for _ in range(8):
		m = b.result()
		bad = tree_gap_violations(b, m)
		if not bad:
			break
		lone = b.trees()
		cnt = {}
		for a, c, d in bad:
			for t in (a, c):
				if t in lone:
					cnt[t] = cnt.get(t, 0) + 1
		gone = set()
		for a, c, d in bad:
			if a in gone or c in gone:
				continue
			cands = [t for t in (a, c) if t in lone]
			if not cands:
				continue
			gone.add(max(cands, key=lambda t: (cnt[t], t)))
		if not gone:
			break
		b.drop_obstacles(gone)
		removed += len(gone)
	b.removed_trees = removed
	return removed


def mass_gaps(b, m):
	"""Gaps between big obstacles (cliff islands and forest pieces of different forests): list of (a, c, gap) below 40 m."""
	items = []
	grp = {}
	for o in m["obstacles"]:
		if o.get("terrain") == "cliff" and o["id"].startswith("isl_") or (o.get("look") == "tree" and o["kind"] == "poly"):
			items.append((o["id"], gm.poly_of(o)))
			grp[o["id"]] = group_of(o["id"], b)
	out = []
	for x_, y_, d in v2.pair_gaps(items, 40.0):
		if grp[x_] == grp[y_]:
			continue
		out.append((x_, y_, round(d, 2)))
	return out


# --------------------------------------------------------------------------------------------------------------
# front-line checks and gate coverage
# --------------------------------------------------------------------------------------------------------------
def front_entries(b, m, W, gates):
	"""Sidecar entries of the 8 front pillboxes (4 per team) with the gate each one guards."""
	objs = {o["id"]: o for o in m["objectives"]}
	lane_n, lane_s = W["lane_n"], W["lane_s"]
	out = []
	for oid, o in sorted(objs.items()):
		if not oid.startswith("pillbox_front_"):
			continue
		toks = oid.split("_")  # pillbox front <w|e> <n|s> <lane|inner>
		half, tag, kind = toks[2], toks[3], toks[4]
		x, z = o["pos"]
		if kind == "lane":
			lane = lane_n if tag == "n" else lane_s
			gx = (-BAND_X) if half == "w" else BAND_X
			gate = (gx, z_at(lane, gx))
			width = None
		else:
			g = gates[half]["center"]
			gate = (g[0], g[1] if tag == "n" else -g[1])
			width = gates[half]["width_m"]
		out.append({"id": oid, "team": o["team"], "half": "north" if tag == "n" else "south", "kind": kind, "pos": [x, z], "gates_depot": "depot_%s_%s" % (half, tag),
			"gate_center": [gm.r1(gate[0]), gm.r1(gate[1])], "gate_width_m": None if width is None else gm.r1(width)})
	return out


def front_checks(m, entries, polys):
	errs = []
	objs = {o["id"]: o for o in m["objectives"]}
	by_team = {0: [], 1: []}
	for e in entries:
		by_team[e["team"]].append(e)
	for team, lst in by_team.items():
		tag = "w" if team == 0 else "e"
		if len(lst) != 4:
			errs.append("front line: team %d has %d pillboxes (need 4)" % (team, len(lst)))
		deps = [o for o in m["objectives"] if o["kind"] == "depot" and o["team"] == team]
		for e in lst:
			px, pz = e["pos"]
			for d in deps:
				dd = math.hypot(px - d["pos"][0], pz - d["pos"][1])
				if dd <= 60.0:
					errs.append("front pillbox %s is %.1f m from own depot %s (> 60 needed: the depot pairing)" % (e["id"], dd, d["id"]))
				if abs(px) >= abs(d["pos"][0]):
					errs.append("front pillbox %s is not forward of the depots (|x| %.0f >= %.0f)" % (e["id"], abs(px), abs(d["pos"][0])))
			gd = math.hypot(px - e["gate_center"][0], pz - e["gate_center"][1])
			if gd > 25.0:
				errs.append("front pillbox %s is %.1f m from its gate (<= 25)" % (e["id"], gd))
			c = clearance(tuple(e["gate_center"]), polys, 9.0)
			if c < 7.0:
				errs.append("gate of %s is only %.1f m wide (clear half %.1f; >= 14 needed)" % (e["id"], 2 * c, c))
			if e["gate_width_m"] is not None and e["gate_width_m"] < STREET_MIN:
				errs.append("gate of %s is only %.1f m wide between the band cells" % (e["id"], e["gate_width_m"]))
	return errs


def gate_coverage(b, m, grid, W, entries, plan):
	"""On the 3 m drive grid, with the 40 m discs round a team's front pillboxes blocked, which of the team's depots can the centre
	still reach? Run once with the flank corridors open (report) and once with them blocked too (must reach none)."""
	out = {"errors": [], "teams": {}, "bypass_routes": []}
	corridor = v2.mark_discs(grid, W["corridors"], bytearray(grid.nx * grid.nz))
	centre_src = [(0.0, z_at(W["lane_n"], 0.0)), (0.0, -z_at(W["lane_n"], 0.0)), (0.0, 0.0)]
	centre_src = [p for p in centre_src if not grid.blocked[grid.idx_of(p)]] or [(0.0, 20.0)]
	objs = {o["id"]: o for o in m["objectives"]}
	for team, tag in ((0, "w"), (1, "e")):
		pills = [e for e in entries if e["team"] == team]
		discs = v2.disc_cells(grid, [tuple(e["pos"]) for e in pills], 40.0)
		deps = [o for o in m["objectives"] if o["kind"] == "depot" and o["team"] == team]
		res = {}
		for label, extra in (("flank_open", discs), ("flank_blocked", bytearray(max(a, c) for a, c in zip(discs, corridor)))):
			seen = v2.flood(grid, centre_src, extra)
			reach = []
			for d in deps:
				k = grid.idx_of(d["pos"])
				hit = bool(seen[k]) and not extra[k]
				reach.append({"depot": d["id"], "reachable": hit})
			res[label] = reach
		out["teams"][tag] = res
		for r in res["flank_blocked"]:
			if r["reachable"]:
				out["errors"].append("gate coverage: %s is reachable from the centre with the front pillboxes' 40 m discs and the flank corridor blocked" % r["depot"])
		if not any(r["reachable"] for r in res["flank_open"]):
			out["teams"][tag]["note"] = "the flank track does not reach the depots either"
	# plan routes that get from the centre area into a protected half without a pillbox disc on the way
	for r in plan["routes"]:
		if r["group"] == "centre":
			continue
		for tag, sgn in (("w", -1.0), ("e", 1.0)):
			pills = [tuple(e["pos"]) for e in entries if e["team"] == (0 if tag == "w" else 1)]
			pts = sample(r["pts"], 2.0)
			deep = [p for p in pts if sgn * p[0] > BAND_X + 25.0]  # protected side
			mid = [p for p in pts if sgn * p[0] < BAND_X - 40.0]  # no-man's land side (incl. the other half)
			if deep and mid and not any(math.hypot(p[0] - q[0], p[1] - q[1]) <= 40.0 for p in pts for q in pills):
				out["bypass_routes"].append({"route": r["id"], "kind": r["kind"], "team": 0 if tag == "w" else 1})
	for r in out["bypass_routes"]:
		if r["kind"] not in ("flank", "loop"):
			out["errors"].append("gate coverage: plan route %s gets into team %d's side without passing a front pillbox's disc" % (r["route"], r["team"]))
	return out


# --------------------------------------------------------------------------------------------------------------
# numbers
# --------------------------------------------------------------------------------------------------------------
def numbers_view(m):
	"""Copy of the map for the shared numbers code: forest polygons get a `center` (cover_near treats `tree` looks as points)."""
	out = dict(m)
	obs = []
	for o in m["obstacles"]:
		if o.get("look") == "tree" and o["kind"] == "poly":
			o = dict(o)
			o["center"] = list(v2.centroid(gm.poly_of(o)))
		obs.append(o)
	out["obstacles"] = obs
	return out


def v2_numbers(b, m, plan, cfg, grid, entries, mgaps, open_res, cov, clearings, problems_gap, W_sights, W_info):
	mv = numbers_view(m)
	num = compute_numbers(mv, plan, cfg.bunker_x, grid=grid, cross_range=CROSS_RANGE)
	objs = {o["id"]: o for o in m["objectives"]}
	dist_w = v2.dijkstra(grid, tuple(objs["spawn_w"]["pos"]))
	dist_e = v2.dijkstra(grid, tuple(objs["spawn_e"]["pos"]))
	own = {0: [], 1: []}
	enemy = {0: [], 1: []}
	for e in entries:
		t = e["team"]
		d_own = v2.drive_to(grid, dist_w if t == 0 else dist_e, e["pos"])
		d_en = v2.drive_to(grid, dist_e if t == 0 else dist_w, e["pos"])
		own[t].append((e["id"], d_own))
		enemy[t].append((e["id"], d_en))
	v = {"front_own": {}, "front_enemy": {}}
	for t, tag in ((0, "west"), (1, "east")):
		v["front_own"][tag] = {k: round(d) for k, d in sorted(own[t])}
		v["front_enemy"][tag] = {k: round(d) for k, d in sorted(enemy[t])}
	for k, (a, c) in enumerate(zip(sorted(d for _, d in own[0]), sorted(d for _, d in own[1]))):
		num["fairness"]["spawn_to_front_pillbox_%d_m" % (k + 1)] = {"west": round(a), "east": round(c)}
		if rel_diff(a, c) > 0.10:
			num["fairness_errors"].append("fairness spawn_to_front_pillbox_%d_m: west %d vs east %d differ by more than 10 %%" % (k + 1, round(a), round(c)))
	for k, (a, c) in enumerate(zip(sorted(d for _, d in enemy[0]), sorted(d for _, d in enemy[1]))):
		num["fairness"]["enemy_spawn_to_front_pillbox_%d_m" % (k + 1)] = {"west": round(a), "east": round(c)}
		if rel_diff(a, c) > 0.10:
			num["fairness_errors"].append("fairness enemy_spawn_to_front_pillbox_%d_m: west %d vs east %d differ by more than 10 %%" % (k + 1, round(a), round(c)))
	widths = [d for _, _, d in mgaps if STREET_MIN - 0.5 <= d < 24.0]
	v["street_width_m"] = {"min": round(min(widths), 1) if widths else None, "mean": round(sum(widths) / len(widths), 1) if widths else None,
		"count": len(widths)}
	v["largest_open_circle_m"] = round(open_res[0], 1)
	v["largest_open_circle_at"] = [round(open_res[1][0]), round(open_res[1][1])]
	v["largest_open_circles_top"] = [[round(r, 1), round(x), round(z)] for r, x, z in open_res[2]]
	lone = [o for o in m["obstacles"] if o.get("look") == "tree" and o["kind"] == "box"]
	fparts = [o for o in m["obstacles"] if o.get("look") == "tree" and o["kind"] == "poly"]
	area_map = (m["bounds"]["max"][0] - m["bounds"]["min"][0]) * (m["bounds"]["max"][1] - m["bounds"]["min"][1])
	farea = sum(v2.area(gm.poly_of(o)) for o in fparts)
	v["trees_lone"] = len(lone)
	v["lone_trees_pruned"] = b.removed_trees
	v["forest_blocks"] = len(b.forests)
	v["forest_parts"] = len(fparts)
	v["forest_area_share"] = round(farea / area_map, 3)
	v["forest_visual_trees"] = sum(len(g.get("trees", [])) for g in b.forests.values())
	isl = [o for o in m["obstacles"] if o["id"].startswith("isl_")]
	v["islands"] = len(isl)
	v["island_area_share"] = round(sum(v2.area(gm.poly_of(o)) for o in isl) / area_map, 3)
	v["clearings"] = len(clearings)
	v["clearings_per_half"] = {h: sum(1 for c in clearings if c["half"] == h) for h in ("w", "e")}
	v["tree_hitbox_m"] = v2.TREE_BOX
	v["pass_gap_m"] = v2.PASS_GAP
	v["widest_hull_m"] = v2.TANK_W
	v["gate_coverage"] = cov["teams"]
	v["gate_bypass_routes"] = cov["bypass_routes"]
	v["tree_gap_violations"] = len(problems_gap)
	v["sight_lines_m"] = {k: x["len_m"] for k, x in W_sights.items()}
	v["sight_flank_max_m"] = max(x["len_m"] for x in W_sights.values() if x["kind"] in ("flank", "loop"))
	v["sight_streets_max_m"] = max((x["len_m"] for x in W_sights.values() if x["kind"] in ("inner", "crossing")), default=0.0)
	v["flank_track_m"] = round(plen([r for r in plan["routes"] if r["id"] == "flank_n"][0]["pts"]))
	v["flank_loops"] = sum(1 for t in W_info if t["feature"] == "loop") // 2
	v["flank_pockets"] = sum(1 for t in W_info if t["feature"] == "pocket") // 2
	v["flank_exits"] = sum(1 for t in W_info if t["feature"] == "exit") // 2
	num["v2"] = v
	num["trees"] = len(lone)  # the lone trees (the numbers box reads this)
	return num



# --------------------------------------------------------------------------------------------------------------
# destructible scenery (ADR 0068, design/specs/destructible_scenery.md): the `breakable` keys and their checks
# --------------------------------------------------------------------------------------------------------------
def is_farm_house(o):
	"""A house / barn of a farm clearing (not a village one, not the depot approach house `house_w_n_a`)."""
	return o["id"].startswith(("house_", "barn_")) and not o["id"].endswith("_a") and o["kind"] == "box"


def mark_breakables(b):
	"""Walls: every wall span of 6.2 m or more is breakable (`wall`). Farm houses and barns: `house` with a remnant on the side toward the middle of
	the map (the cover keeps facing the fight) when the drive strip across the footprint opens onto free ground at both ends; otherwise the house
	stays solid. Lone trees were marked when they were placed. Returns counts."""
	m = b.result()
	polys = [(o, gm.poly_of(o)) for o in m["obstacles"] if o.get("terrain") != "water"]
	cnt = {"walls": 0, "farm_houses": 0, "farm_houses_solid": 0}
	for o in m["obstacles"]:
		if o.get("look") == "wall" and o["kind"] == "box" and "breakable" not in o and max(o["size"]) >= VL.STRIP_MIN:
			o["breakable"] = {"kind": "wall"}
			cnt["walls"] += 1
		elif is_farm_house(o) and "breakable" not in o:
			best = None
			for axis in ("d", "w"):
				for side in (1, -1):
					o2 = dict(o)
					o2["breakable"] = VL.breakable_house(o, axis, side)
					if not strip_free(o2, polys):
						continue
					rc = o2["breakable"]["remnant"][0]["center"]
					score = math.hypot(rc[0], rc[1])
					if best is None or score < best[0]:
						best = (score, o2["breakable"])
			if best:
				o["breakable"] = best[1]
				cnt["farm_houses"] += 1
			else:
				cnt["farm_houses_solid"] += 1
	return cnt


def strip_free(o, polys):
	"""True when the two end pieces of the drive strip of the breakable house `o` (END_FREE m long beyond the footprint) touch no other obstacle
	(0.05 m clear), and lie inside the map."""
	strip, ends = VL.strip_of(o)
	for e in ends:
		for q in e:
			if abs(q[0]) > BOUNDS[1][0] - 4.0 or abs(q[1]) > BOUNDS[1][1] - 4.0:
				return False
		for o2, p2 in polys:
			if o2["id"] == o["id"]:
				continue
			if gm.bbox_gap(e, p2) > 0.1:
				continue
			if gm.poly_overlap(e, p2) or gm.poly_dist(e, p2) < 0.05:
				return False
	return True


def scenery_checks(m):
	"""Generator checks of the `breakable` data: (a) every remnant lies inside its footprint; (b) the drive strip across a broken house exists (the
	footprint minus the remnant leaves >= 6.2 m) and its ends open onto free ground; (d) a breakable wall is a single span of 6.2 m or more, village walls
	6.5-8 m; trees are 2 x 2 m lone boxes; (a remnant is lower than its house). Returns (errors, counts)."""
	errs = []
	polys = [(o, gm.poly_of(o)) for o in m["obstacles"] if o.get("terrain") != "water"]
	cnt = {"trees": 0, "walls": 0, "houses": 0, "barns": 0}
	for o, po in polys:
		br = o.get("breakable")
		if not br:
			continue
		k = br["kind"]
		if k == "tree":
			cnt["trees"] += 1
			if o.get("look") != "tree" or o["kind"] != "box":
				errs.append("breakable tree %s is not a lone tree box" % o["id"])
		elif k == "wall":
			cnt["walls"] += 1
			if o.get("look") != "wall" or o["kind"] != "box":
				errs.append("breakable wall %s is not a wall box" % o["id"])
			ln = max(o["size"])
			if ln < VL.STRIP_MIN - 1e-6:
				errs.append("breakable wall %s is only %.1f m long (a broken span must be >= %.1f m)" % (o["id"], ln, VL.STRIP_MIN))
			if o["id"].startswith("vil_") and not (VL.WALL_LEN[0] - 1e-6 <= ln <= VL.WALL_LEN[1] + 1e-6):
				errs.append("village wall %s is %.1f m long (6.5-8 m)" % (o["id"], ln))
		elif k == "house":
			cnt["barns" if o.get("look") == "barn" else "houses"] += 1
			if o.get("look") not in ("house", "barn") or o["kind"] != "box":
				errs.append("breakable house %s is not a house / barn box" % o["id"])
				continue
			if not br.get("remnant"):
				errs.append("breakable house %s has no remnant" % o["id"])
				continue
			for r in br["remnant"]:
				rp = gm.box_poly(r["center"], r["size"], r.get("heading_deg", 0.0))
				if not all(gm.point_in_convex(q, po) or gm.pt_poly_dist(q, po) < 0.02 for q in rp):
					errs.append("remnant of %s lies outside its footprint" % o["id"])
				if r["height_m"] > o["height_m"]:
					errs.append("remnant of %s is higher than the house" % o["id"])
			strip, ends = VL.strip_of(o)
			if not all(gm.point_in_convex(q, po) or gm.pt_poly_dist(q, po) < 0.02 for q in strip):
				errs.append("drive strip of %s is not inside the footprint" % o["id"])
			for r in br["remnant"]:
				rp = gm.box_poly(r["center"], r["size"], r.get("heading_deg", 0.0))
				if gm.poly_overlap(strip, rp):
					errs.append("drive strip of %s overlaps its remnant" % o["id"])
			if not strip_free(o, polys):
				errs.append("the drive strip of %s does not open onto free ground at both ends" % o["id"])
	return errs, cnt


def broken_state(m):
	"""The map with everything breakable broken (the same rule the sim applies)."""
	return MET.apply_breaks(m)


def village_checks(m, mb, W):
	"""Each village (intact and with everything broken): >= 2 entrances from the lane side and >= 2 from the flank-track side, every entrance
	reachable for a turning hull (a disc of the Tiger's half diagonal + 0.3 m, MET.R_TURN) from the middle of the main street, main street (the
	widest route between the two track entrances and between each lane entrance and the middle) >= 10 m. Returns (errors, numbers)."""
	errs, nums = [], {}
	for state, mm in (("intact", m), ("broken", mb)):
		f = MET.Field(mm, with_inner=False)
		lab = f.components(MET.R_TURN)
		for tag, info in W["villages"].items():
			ent = info["entrances"]
			if len(ent["lane"]) < 2 or len(ent["track"]) < 2:
				errs.append("village %s needs >= 2 entrances from the lane and >= 2 from the flank track" % tag)
			centre = f.snap(tuple(ent["centre"]), 8.0)
			lc = lab[f.idx(*centre)]
			row = nums.setdefault(tag, {})
			bad = []
			widths = []
			for side in ("lane", "track"):
				for p in ent[side]:
					q = f.snap(tuple(p), 6.0)
					if f.d[f.idx(*q)] < MET.R_TURN or lab[f.idx(*q)] != lc or lc == 0:
						bad.append((side, p))
					widths.append((side, round(f.bottleneck(q, centre), 1)))
			for side, p in bad:
				errs.append("village %s (%s): the %s entrance %s is not reachable for a turning hull from the main street" % (tag, state, side, p))
			tw = f.bottleneck(f.snap(tuple(ent["track"][0]), 6.0), f.snap(tuple(ent["track"][-1]), 6.0))
			if tw < 10.0:
				errs.append("village %s (%s): the main street (track entrance to track entrance) is only %.1f m wide (>= 10)" % (tag, state, tw))
			for side, w in widths:
				if w < 10.0:
					errs.append("village %s (%s): a %s entrance to the middle is only %.1f m wide (>= 10)" % (tag, state, side, w))
			row[state] = {"main_street_m": round(tw, 1), "entrance_widths_m": [w for _, w in widths], "entrances_reachable": not bad}
			if state == "intact":
				# the hull sweep: the largest hull (rectangle along the line) keeps SWEEP_CLEAR m from every solid obstacle, the turning disc TURN_R m
				polys = VL.solid_polys(mm)
				sweep = {}
				for lname, line in sorted(info["lines"].items()):
					wh, wd = VL.sweep_line(polys, line)
					sweep[lname] = {"hull_gap_m": round(wh[0], 2), "disc_m": round(wd[0], 2)}
					if wh[0] < VL.SWEEP_CLEAR:
						errs.append("village %s: the %s line passes %.2f m from %s near (%.0f, %.0f) with the largest hull (>= %.1f m)" % (tag, lname, wh[0], wh[2], wh[1][0], wh[1][1], VL.SWEEP_CLEAR))
					if wd[0] < VL.TURN_R:
						errs.append("village %s: the %s line leaves only %.2f m for the turning disc at (%.0f, %.0f), %s (>= %.2f m)" % (tag, lname, wd[0], wd[1][0], wd[1][1], wd[2], VL.TURN_R))
				row["sweep"] = sweep
				# through lines: two straight lines from the lane side to the flank side between the buildings
				if len(info["through"]) < 2:
					errs.append("village %s needs >= 2 straight lane -> flank through lines" % tag)
				for tname in info["through"]:
					line = info["lines"][tname]
					for end in (line[0], line[-1]):
						q = f.snap(tuple(end), 3.0)
						if lab[f.idx(*q)] != lc or f.d[f.idx(*q)] < MET.R_TURN:
							errs.append("village %s: the end %s of through line %s is not reachable for a turning hull" % (tag, end, tname))
				vids = [o["id"] for o in mm["obstacles"] if o["id"].startswith("vil_%s_" % tag)]
				gv = VL.gap_violations(mm, vids)
				for a_, b_, d_ in gv[:10]:
					errs.append("village %s gap rule: %s / %s are %.1f m apart (closed < 1 m or >= 7 m)" % (tag, a_, b_, d_))
				row["gap_rule_violations"] = len(gv)
	return errs, nums

# --------------------------------------------------------------------------------------------------------------
# generate, check, write
# --------------------------------------------------------------------------------------------------------------
def woods_decals(b):
	"""woods_floor ground decal under every forest piece (view only)."""
	n = 0
	with b.asym():
		for gid, g in sorted(b.forests.items()):
			for oid, pts in zip(g["parts"], g["polys"]):
				b._add("ground", {"id": "wf_" + oid, "look": "woods_floor", "kind": "poly", "points": [[gm.r1(p[0]), gm.r1(p[1])] for p in pts]}, None, False, False)
				n += 1
	return n


def sight_limit(rid, kind):
	"""Longest allowed straight line along a route: flank tracks SIGHT_MAX, island streets and the centre crossing SIGHT_INNER (relaxed, see README)."""
	return SIGHT_EXCEPTIONS.get(rid, SIGHT_INNER if kind in ("inner", "crossing") else SIGHT_MAX)


def route_sight(field, pts, W):
	"""Longest sight line of a route outside the lanes: the route is cut where it comes within LANE_EXEMPT m of a lane centre line and
	every piece is measured by `lanes_v2_lib.longest_sight`. Returns (length, a, b)."""
	smp = sample(pts, 2.0)
	lanes = (W["lane_n"], W["lane_s"])
	pieces, cur = [], []
	for q in smp:
		if min(dist_to_pts(q, ln) for ln in lanes) < LANE_EXEMPT:
			if len(cur) >= 2:
				pieces.append(cur)
			cur = []
		else:
			cur.append(q)
	if len(cur) >= 2:
		pieces.append(cur)
	best = (0.0, smp[0], smp[0])
	for pc in pieces:
		r_ = v2.longest_sight(field, pc)
		if r_[0] > best[0]:
			best = r_
	return best


def ray_dist(field, p, d, limit=46.0, margin=0.8):
	"""Distance from p along the unit vector d to the first obstacle (clear field below `margin`), up to `limit`."""
	t = 0.0
	while t < limit:
		if field.at(p[0] + d[0] * t, p[1] + d[1] * t) < margin:
			return t
		t += 0.5
	return limit


BOULDER = (6.5, 4.5)  # semi axes of a sight-breaking boulder of an island street (round, cliff, 4.5 m)
BOULDER_MAX = 2  # per street
BOULDER_CLEAR = 10.0  # a boulder stands >= this far from every obstacle: both passages beside it are wide


def place_boulder(b, W, field, m, pa, pb, rid, protect, bk, placed):
	"""One round boulder (an ellipse of BOULDER semi axes, cliff, 4.5 m) on the straight sight line pa -> pb of an island street / the crossing, at the
	spot nearest its middle that keeps BOULDER_CLEAR m from every obstacle, 12 m from the lanes, 16 m from objectives and bunkers, and its protected
	routes. It breaks the line without making a pinch (every passage beside it is >= 12 m). Returns True when one was placed."""
	if sum(1 for q in placed if q["route"] == rid) >= BOULDER_MAX:
		return False
	L = math.hypot(pb[0] - pa[0], pb[1] - pa[1])
	t = ((pb[0] - pa[0]) / L, (pb[1] - pa[1]) / L)
	n = (-t[1], t[0])
	need = BOULDER[1] + BOULDER_CLEAR
	for frac in (0.5, 0.44, 0.56, 0.38, 0.62, 0.32, 0.68, 0.26, 0.74, 0.2, 0.8):
		for lat in (0.0, 6.0, -6.0, 12.0, -12.0):
			p = (pa[0] + t[0] * L * frac + n[0] * lat, pa[1] + t[1] * L * frac + n[1] * lat)
			if field.at(p[0], p[1]) < need:
				continue
			if min(dist_to_pts(p, ln) for ln in (W["lane_n"], W["lane_s"])) < BOULDER[0] + 12.0 + 6.0:
				continue
			if any(math.hypot(p[0] - bx_, p[1] - bz_) < 48.0 for bx_, bz_ in bk) or any(math.hypot(p[0] - o["pos"][0], p[1] - o["pos"][1]) < o["radius_m"] + 16.0 for o in m["objectives"]):
				continue
			if any(math.hypot(p[0] - q["pos"][0], p[1] - q["pos"][1]) < 30.0 for q in placed if q["route"] == rid):
				continue
			poly = strictify([(gm.r1(c[0]), gm.r1(c[1])) for c in T.lens(p, (n[0], n[1]), BOULDER[0], BOULDER[1], 14)])
			if len(poly) < 3 or not item_ok(b, [poly]) or not clear_of_all(b, [poly], m["objectives"], 12.0):
				continue
			if not all(gm.polyline_poly_dist(pp, poly) >= need_ for pp, need_ in protect):
				continue
			oid = "rock_street_%d" % (len(placed) + 1)
			with b.asym():
				b.poly(oid, "rock", poly, "high", 4.5, terrain="cliff")
			placed.append({"id": oid, "pos": [gm.r1(p[0]), gm.r1(p[1])], "route": rid})
			return True
	return False


def break_sights(b, W, plan, rounds=8):
	"""Island streets with a straight line of sight of SIGHT_MAX or more: rock outcrops (3.5 m high, 9 m long) that jut out of the walls of the
	street every 24 m along the longest line, alternately from the two sides; each tip stands 1 m past the middle of the street, so the passage
	(>= 8 m) weaves from side to side and no straight line passes three of them (the same teeth as in the flank tracks). Streets narrower than
	18 m are left alone. Plan routes are rebuilt after every round (build_plan). Returns the outcrops placed."""
	placed = []
	bk = [(W["cfg"].bunker_x * sx_, 18.0 * sz_) for sx_ in (-1, 1) for sz_ in (-1, 1)]
	for rd in range(rounds):
		m = b.result()
		field = v2.ClearField(m["obstacles"], BOUNDS)
		fails = []
		protect = [(r["pts"], 10.0) for r in plan["routes"] if r["id"].startswith("gate")] + [(o["path"], 7.0) for o in plan["openings"]] + [(r["pts"], 4.6) for r in plan["routes"] if r["kind"] == "loop"]
		for r in plan["routes"]:
			if r["kind"] in ("inner", "crossing", "flank"):
				L, pa, pb = route_sight(field, r["pts"], W)
				if L >= sight_limit(r["id"], r["kind"]):
					fails.append((L, pa, pb, r["id"]))
		if not fails:
			break
		added = 0
		for L, pa, pb, rid in sorted(fails, key=lambda f_: (not f_[3].startswith("flank"), -f_[0])):
			if rid == "flank_s":  # the twin of flank_n: it gets the 180 degree rotated rocks of flank_n
				continue
			if not rid.startswith("flank"):  # island streets and the centre crossing: a round boulder you drive round (island-villages), no wedge
				if place_boulder(b, W, field, m, pa, pb, rid, protect, bk, placed):
					added += 1
				continue
			ang = math.atan2(pb[1] - pa[1], pb[0] - pa[0])
			t = (math.cos(ang), math.sin(ang))
			n = (-t[1], t[0])
			side_ = 1.0 if ((len(placed) % 2 == 0) if rid != "flank_n" else (sum(1 for q in placed if q["route"] == rid) % 2 == 0)) else -1.0

			def try_tooth(s_k, side_):
				p = (pa[0] + t[0] * s_k, pa[1] + t[1] * s_k)
				dbg = os.environ.get("PL_DBG") and rid.startswith("flank")
				if dbg:
					print("tooth", rid, round(s_k), [round(v) for v in p], round(field.at(p[0], p[1]), 1), round(min(dist_to_pts(p, ln) for ln in (W["lane_n"], W["lane_s"]))), round(ray_dist(field, p, n)), round(ray_dist(field, p, (-n[0], -n[1]))))
				if field.at(p[0], p[1]) < 1.4 or min(dist_to_pts(p, ln) for ln in (W["lane_n"], W["lane_s"])) < LANE_EXEMPT + 4.0 or any(math.hypot(p[0] - bx_, p[1] - bz_) < 48.0 for bx_, bz_ in bk) or any(o["id"].startswith("pillbox") and math.hypot(p[0] - o["pos"][0], p[1] - o["pos"][1]) < (32.0 if "front" in o["id"] else 46.0) for o in m["objectives"]):
					return False
				dl, dr = ray_dist(field, p, n), ray_dist(field, p, (-n[0], -n[1]))
				if dl + dr < 20.0:
					return False
				if dl + dr > 90.0:  # open ground: a free-standing wedge, 10 m deep
					dl = dr = 10.0
				c = (dl - dr) / 2.0
				for scale, hl in ((1.0, OUTCROP_HALF),):
					# a chunky finger of rock (capsule: 2 * hl wide, rounded tip) that juts out of the wall to 1 m past the middle of the street
					if side_ > 0:
						base_, tip_ = dl - 0.3, c - 1.0
						if base_ - tip_ < hl + 2.0:
							continue
						cu = tip_ + hl
						rows = [(-hl, base_), (hl, base_)] + [(hl * math.cos(math.radians(a_)), cu - hl * math.sin(math.radians(a_))) for a_ in range(0, 181, 30)]
					else:
						base_, tip_ = -dr + 0.3, c + 1.0
						if tip_ - base_ < hl + 2.0:
							continue
						cu = tip_ - hl
						rows = [(-hl, base_), (hl, base_)] + [(hl * math.cos(math.radians(a_)), cu + hl * math.sin(math.radians(a_))) for a_ in range(0, 181, 30)]
					pts = [(p[0] + t[0] * tt + n[0] * uu, p[1] + t[1] * tt + n[1] * uu) for tt, uu in rows]
					poly = strictify([(gm.r1(q[0]), gm.r1(q[1])) for q in pts])
					if rid.startswith("flank") and min(field.at(q[0], q[1]) for q in pts[2:]) < 6.5:
						continue
					if len(poly) >= 3 and item_ok(b, [poly]) and clear_of_all(b, [poly], m["objectives"], 12.0) and all(gm.polyline_poly_dist(ln, poly) >= 12.0 for ln in (W["lane_n"], W["lane_s"])) and all(gm.polyline_poly_dist(pp, poly) >= need_ for pp, need_ in protect):
						oid = "rock_street_%d" % (len(placed) + 1)
						with b.asym():
							b.poly(oid, "rock", poly, "high", 4.5, terrain="cliff")
						placed.append({"id": oid, "pos": [gm.r1(p[0]), gm.r1(p[1])], "route": rid})
						if rid == "flank_n":
							twin = [(-q[0], -q[1]) for q in poly]
							if item_ok(b, [twin]):
								with b.asym():
									b.poly("rock_street_%dt" % (len(placed)), "rock", twin, "high", 4.5, terrain="cliff")
						return True
				return False

			for s_nom in range(12, int(L) - 8, 24):
				for off in (0, -6, 6, -12, 12, -18, 18):
					s_k = s_nom + off
					if s_k < 4 or s_k > L - 4:
						continue
					if try_tooth(s_k, side_):
						added += 1
						side_ = -side_
						break
					if try_tooth(s_k, -side_):
						added += 1
						break
		if not added:
			break
		plan, _, _, _, _ = build_plan(b, W)
	return placed


def mouth_cover(b, W, plan, avoid=None):
	"""Where a flank route is within 50 m of a lane, more than 40 m of track from its mouth, with nothing high (>= 4 m) on the line to the lane
	(the flank check of `lanes_rework_lib.flank_checks`): one 4.5 m rock outcrop in the middle of that line. Returns the rocks placed."""
	placed = []
	m = b.result()
	cover = [gm.poly_of(o) for o in m["obstacles"] if o.get("height") == "high" and o.get("height_m", 0) >= 4.0 and o.get("look") not in STRUCT_LOOKS]
	lane_pts = []
	for ln in (W["lane_n"], W["lane_s"]):
		lane_pts += sample([tuple(q) for q in ln], 1.0)
	for r in plan["routes"]:
		if r["kind"] != "flank":
			continue
		pts = sample(r["pts"], 2.0)
		total = v2.plen(pts)
		run = 0.0
		for i, q_ in enumerate(pts):
			if i:
				run += math.hypot(q_[0] - pts[i - 1][0], q_[1] - pts[i - 1][1])
			if run < 40.0 or total - run < 40.0:
				continue
			q = min(lane_pts, key=lambda t: (t[0] - q_[0]) ** 2 + (t[1] - q_[1]) ** 2)
			dq = math.hypot(q_[0] - q[0], q_[1] - q[1])
			if not 12.0 < dq <= 50.0:
				continue
			if any(gm.polyline_poly_dist([q_, q], po) <= 3.5 for po in cover):
				continue
			ux, uz = (q[0] - q_[0]) / dq, (q[1] - q_[1]) / dq
			done = False
			for fr in (0.5, 0.4, 0.6, 0.3, 0.7, 0.25, 0.75, 0.2, 0.8, 0.15, 0.85, 0.1, 0.9):
				for (a_, b_), lat in ((ab_, lat_) for ab_ in ((5.0, 3.0), (3.5, 2.5)) for lat_ in (0.0, 2.5, -2.5)):
					mid = (q_[0] + (q[0] - q_[0]) * fr - uz * lat, q_[1] + (q[1] - q_[1]) * fr + ux * lat)
					poly = strictify([(gm.r1(c[0]), gm.r1(c[1])) for c in T.lens(mid, (-uz, ux), a_, b_)])
					if len(poly) >= 3 and item_ok(b, [poly]) and clear_of_all(b, [poly], m["objectives"], 16.0) and all(gm.polyline_poly_dist(rr["pts"], poly) >= 5.0 for rr in plan["routes"] if rr["kind"] in ("flank", "loop")) and all(gm.polyline_poly_dist(ap, poly) >= need_ for ap, need_ in (avoid or [])):
						oid = "rock_cover_%d" % (len(placed) + 1)
						with b.asym():
							b.poly(oid, "rock", poly, "high", 4.5, terrain="cliff")
						cover.append(poly)
						placed.append({"id": oid, "pos": [gm.r1(mid[0]), gm.r1(mid[1])], "route": r["id"]})
						done = True
						break
				if done:
					break
	return placed


def detour(field, a, c, need, box):
	"""Cheapest path from a to c over a 1 m grid inside `box` (x0, z0, x1, z1) that keeps clear of obstacles (spots under 1.6 m clear are closed,
	spots under `need` cost extra). Returns a point list or None."""
	import heapq
	x0, z0, x1, z1 = box
	nx, nz = int(x1 - x0) + 1, int(z1 - z0) + 1

	def cell(p):
		return (min(nx - 1, max(0, int(round(p[0] - x0)))), min(nz - 1, max(0, int(round(p[1] - z0)))))
	src, dst = cell(a), cell(c)
	dist = {src: 0.0}
	prev = {}
	pq = [(0.0, src)]
	while pq:
		d, u = heapq.heappop(pq)
		if u == dst:
			break
		if d > dist.get(u, 1e18):
			continue
		for dx in (-1, 0, 1):
			for dz in (-1, 0, 1):
				if not dx and not dz:
					continue
				v = (u[0] + dx, u[1] + dz)
				if not (0 <= v[0] < nx and 0 <= v[1] < nz):
					continue
				f_ = field.at(x0 + v[0], z0 + v[1])
				if f_ < 1.6 and v != dst:
					continue
				w = math.hypot(dx, dz) * (1.0 + (max(0.0, need - f_) * 1.5))
				nd = d + w
				if nd < dist.get(v, 1e18):
					dist[v] = nd
					prev[v] = u
					heapq.heappush(pq, (nd, v))
	if dst not in prev and dst != src:
		return None
	path = [dst]
	while path[-1] != src:
		path.append(prev[path[-1]])
	path.reverse()
	return [(x0 + q[0], z0 + q[1]) for q in path]


def nudge_routes(plan, field, need=3.6):
	"""The flank / loop routes are fixed polylines of the track pieces; the rock outcrops placed later (sight breakers, mouth cover) can stand
	close to them. Every stretch of a route that comes nearer than `need` m to an obstacle is replaced by the cheapest detour over a 1 m grid
	(`detour`) between the last good point before it and the first good point after it, then smoothed where that keeps the clearance."""
	items = [(r, "pts", need) for r in plan["routes"] if r["kind"] in ("flank", "loop")] + [(o, "path", o["clear"] + 0.15) for o in plan["openings"]]
	items += [(r, "pts", r["clear"] + 0.5) for r in plan["routes"] if r["group"] == "street"]  # island streets too (island-villages): the first one hugs the flank mouth strip
	for r, key, need in items:
		pts = [tuple(q) for q in sample(r[key], 1.0)]
		bad = [i for i, q in enumerate(pts) if field.at(q[0], q[1]) < need]
		if not bad:
			continue
		out, i = [], 0
		while i < len(pts):
			if field.at(pts[i][0], pts[i][1]) >= need:
				out.append(pts[i])
				i += 1
				continue
			j = i
			while j < len(pts) and field.at(pts[j][0], pts[j][1]) < need:
				j += 1
			a0 = max(0, i - 6)
			c0 = min(len(pts) - 1, j + 5)
			while a0 > 0 and field.at(pts[a0][0], pts[a0][1]) < need:
				a0 -= 1
			while c0 < len(pts) - 1 and field.at(pts[c0][0], pts[c0][1]) < need:
				c0 += 1
			xs = [q[0] for q in pts[a0:c0 + 1]]
			zs = [q[1] for q in pts[a0:c0 + 1]]
			box = (min(xs) - 14.0, min(zs) - 14.0, max(xs) + 14.0, max(zs) + 14.0)
			path = detour(field, pts[a0], pts[c0], need, box)
			back = min(len(out), i - a0)
			if back > 0:
				del out[len(out) - back:]
			if path:
				out.extend(path)
			else:
				out.extend(pts[a0:c0 + 1])
			i = c0 + 1
		# smooth where the clearance does not suffer
		for _ in range(3):
			sm = list(out)
			for k in range(1, len(out) - 1):
				cand = (0.25 * out[k - 1][0] + 0.5 * out[k][0] + 0.25 * out[k + 1][0], 0.25 * out[k - 1][1] + 0.5 * out[k][1] + 0.25 * out[k + 1][1])
				if field.at(cand[0], cand[1]) >= min(need, field.at(out[k][0], out[k][1])):
					sm[k] = cand
			out = sm
		r[key] = [(gm.r1(q[0]), gm.r1(q[1])) for q in sample(out, 2.0)]


def repair_clear(b, plan, passes=8):
	"""Route centre lines must keep `clear` m from every obstacle: what is movable gives way. A cliff island shrinks toward its centre (its
	street only gets wider), a rock outcrop / ruin / house / wreck / wall slides away from the route. Returns the ids changed."""
	movable = ("isl_", "rock_street_", "rock_cover_", "hulk_", "ruin_", "house_", "barn_", "wall_")
	changed = []
	lines = [(r["pts"], r["clear"]) for r in plan["routes"] if r["kind"] in ("inner", "crossing")] + [(o["path"], o["clear"]) for o in plan["openings"]]
	for _ in range(passes):
		m = b.result()
		field = v2.ClearField(m["obstacles"], BOUNDS)
		obs = [(o, gm.poly_of(o)) for o in m["obstacles"] if o["id"].startswith(movable) and not o["id"].startswith(("ruin_hq", "house_w_hq", "house_e_hq"))]
		moved = False
		for pts0, need in lines:
			for q in sample(pts0, 0.5):
				if field.at(q[0], q[1]) >= need + 0.9:  # the raster field reads up to 0.75 m too wide (1.5 m cells)
					continue
				best, bd = None, 1e18
				for o, po in obs:
					d = gm.pt_poly_dist(q, po)
					if d < bd:
						best, bd = (o, po), d
				if best is None or bd >= need + 0.15:
					continue
				o, po = best
				cx, cz = v2.centroid(po)
				if o["id"].startswith(("isl_", "rock_street_")):  # shrink toward the centre: a slide could squeeze the piece against the next route (a boulder between two streets)
					f = max(0.7, 1.0 - (need - bd + 0.4) / max(8.0, math.hypot(q[0] - cx, q[1] - cz)))
					o["points"] = [list(p_) for p_ in strictify([(gm.r1(cx + (p_[0] - cx) * f), gm.r1(cz + (p_[1] - cz) * f)) for p_ in o["points"]])]
				else:
					dx, dz = cx - q[0], cz - q[1]
					ln = math.hypot(dx, dz) or 1.0
					push = need - bd + 0.4
					if o["kind"] == "box":
						o["center"] = [gm.r1(o["center"][0] + dx / ln * push), gm.r1(o["center"][1] + dz / ln * push)]
					else:
						o["points"] = [[gm.r1(p_[0] + dx / ln * push), gm.r1(p_[1] + dz / ln * push)] for p_ in o["points"]]
				if o["id"] not in changed:
					changed.append(o["id"])
				moved = True
				break  # one change per route and pass: the field is stale after it
		b._cache = None
		if not moved:
			break
	return changed


# Authored rock outcrops of the inner area (per half, like the SITES tables of the old lanes_03): (id, centre x, centre z, semi axis along the
# heading, semi axis across, heading deg). Each sits on the long chord of a street that the automatic breakers could not cut, so the street
# bends round it (dog-leg between the outcrop and an island). Cliff look, 4.5 m high.
# Openings that end earlier (half, index) -> metres cut off the inner end of the path (the inner end is where the street route starts).
OPENING_TRIM = {("w", 0): 10.0}
OUTCROPS = []  # the two authored outcrops of the old web are gone with it (island-villages: the rock outcrops are not wanted any more)
# Islands made smaller by hand (scale about the centroid) to open a street where an outcrop has to leave a passage of 14 m on one side.
ISLAND_SCALE = {}


def place_outcrops(b):
	"""The authored outcrops: blob-like ellipses (16 vertices), cliff, high; and the hand-scaled islands."""
	for o in b.result()["obstacles"]:
		f = ISLAND_SCALE.get(o["id"])
		if f:
			cx, cz = v2.centroid(gm.poly_of(o))
			o["points"] = [list(p_) for p_ in strictify([(gm.r1(cx + (p_[0] - cx) * f), gm.r1(cz + (p_[1] - cz) * f)) for p_ in o["points"]])]
	b._cache = None
	for oid, cx, cz, sa, sb, hd in OUTCROPS:
		h = math.radians(hd)
		poly = []
		for j in range(16):
			t = 2.0 * math.pi * j / 16.0
			x, z = sa * math.cos(t), sb * math.sin(t)
			poly.append((gm.r1(cx + x * math.cos(h) - z * math.sin(h)), gm.r1(cz + x * math.sin(h) + z * math.cos(h))))
		with b.asym():
			b.poly(oid, "rock", strictify(poly), "high", 4.5, terrain="cliff")


_T0 = [0.0]


def stage(name):
	"""Prints the seconds since the last stage when PL_TIME is set (where the ~7 minutes of a build go)."""
	if os.environ.get("PL_TIME"):
		import time
		now = time.time()
		print("[%6.1fs] %s" % (now - _T0[0], name), flush=True)
		_T0[0] = now


def generate(force=False, verbose=True):
	"""Build the whole map. Returns (builder, map dict, plan dict, sidecar dict, numbers dict, errors)."""
	stage("start")
	b, W, clearings = assemble()
	stage("assemble")
	plan, grid0, streets, gate_routes, problems = build_plan(b, W)
	stage("build_plan")
	covers = mouth_cover(b, W, plan)
	stage("mouth_cover")
	breakers = break_sights(b, W, plan) if BREAKERS else []
	stage("break_sights")
	if breakers or covers:
		plan, grid0, streets, gate_routes, problems = build_plan(b, W)
	if OUTCROPS or ISLAND_SCALE:  # authored fixes go in after the automatic breakers, so those stay as they are; the routes are planned again
		place_outcrops(b)
		plan, grid0, streets, gate_routes, problems = build_plan(b, W)
	W["breakers"] = breakers
	nudge_routes(plan, v2.ClearField(b.result()["obstacles"], BOUNDS))
	stage("plan again + nudge")
	lines = [r["pts"] for r in plan["routes"]] + [o["path"] for o in plan["openings"]]
	with b.asym():
		lone = scatter_lone(b, lines, W)
	stage("scatter_lone")
	placed = fill_open(b, W["cfg"], lines)
	stage("fill_open")
	ruins = fill_content(b, lines)
	ruins += balance_cover(b, lines)
	stage("fill_content + balance")
	if verbose:
		print("lone trees:", lone, " fill: %d forest blobs, %d filler ruins" % (placed, len(ruins)))
	# roads: ground boxes along every plan route
	with b.asym():
		for r in plan["routes"]:
			if r["kind"] in ("flank", "loop"):
				road_chain(b, "road_" + r["id"], r["pts"], rng_of("road", r["id"]), (6.0, 7.0), wobble=0.7)
			else:
				road_chain(b, "road_" + r["id"], r["pts"], rng_of("road", r["id"]))
	woods_decals(b)
	stage("roads")
	pruned = prune_trees(b)
	stage("prune_trees")
	moved = repair_clear(b, plan)
	stage("repair_clear")
	brk = mark_breakables(b)
	if verbose and moved:
		print("moved / shrunk to keep the routes clear:", ", ".join(moved))
	m = b.result()
	# visual trees
	for gid, g in sorted(b.forests.items()):
		g["trees"] = v2.fill_trees(g["polys"], rng_of("vtrees", gid))
	finish_plan(plan)
	grid = Grid(m)
	polys = obstacle_polys(m)
	gates = band_gates(W["info"])
	entries = front_entries(b, m, W, gates)
	stage("visual trees, grid")
	errs = [e for e in gm.run_checks(b)]
	stage("run_checks")
	# the parts of one forest share edges: their overlap reports are not problems
	errs = [e for e in errs if not (e.startswith("overlap: ") and _same_forest(b, e))]
	errs += problems
	mv = numbers_view(m)
	gaps = [("isl_", STREET_MIN)]
	errs += extra_checks(mv, plan, gaps)
	errs += front_checks(m, entries, polys)
	gv = tree_gap_violations(b, m)
	for a, c, d in gv[:30]:
		errs.append("tree gap rule: %s / %s only %.1f m apart (neither <= %.0f nor >= %.1f)" % (a, c, d, v2.CLOSED_GAP, v2.PASS_GAP))
	if len(gv) > 30:
		errs.append("tree gap rule: %d more" % (len(gv) - 30))
	mg = mass_gaps(b, m)
	for a, c, d in mg:
		if 0.5 < d < STREET_MIN:
			errs.append("street gap %s / %s is only %.1f m (need >= %.0f or touching)" % (a, c, d, STREET_MIN))
	stage("extra checks, tree gap, mass gaps")
	open_res = largest_open(b, lines)
	stage("largest_open")
	if open_res[0] > OPEN_FAIL:
		errs.append("largest open circle %.1f m at (%.0f, %.0f) (fail above %.0f, target %.0f)" % (open_res[0], open_res[1][0], open_res[1][1], OPEN_FAIL, OPEN_TARGET))
	cov = gate_coverage(b, m, grid, W, entries, plan)
	errs += cov["errors"]
	for h in ("w", "e"):
		n = sum(1 for c in W_clearings(clearings) if c["half"] == h)
		if n < 6:
			errs.append("half %s has only %d clearings (need >= 6)" % (h, n))
	for c in clearings:
		if not 20.0 <= c["diameter_m"] <= 40.0:
			errs.append("clearing %s is %.1f m across (20-40)" % (c["id"], c["diameter_m"]))
	# every objective reachable from the west spawn on the drive grid
	seen = v2.flood(grid, [tuple(next(o for o in m["objectives"] if o["id"] == "spawn_w")["pos"])])
	for o in m["objectives"]:
		if o["kind"] in ("depot", "spawn", "repair", "hq") and not seen[grid.idx_of(o["pos"])]:
			if grid.blocked[grid.idx_of(o["pos"])]:
				continue
			errs.append("objective %s is not reachable from the west spawn on the drive grid" % o["id"])
	# sight lines: the longest straight, unobstructed line between two points of a route (>= 1.5 m from every obstacle along it)
	field = v2.ClearField(m["obstacles"], BOUNDS)
	sights = {}
	for r in plan["routes"]:
		if r["kind"] in ("flank", "loop", "inner", "crossing"):
			L, pa, pb = route_sight(field, r["pts"], W)
			sights[r["id"]] = {"len_m": round(L, 1), "from": [gm.r1(pa[0]), gm.r1(pa[1])], "to": [gm.r1(pb[0]), gm.r1(pb[1])], "kind": r["kind"]}
			limit = sight_limit(r["id"], r["kind"])
			if L >= limit:
				errs.append("sight line along %s is %.0f m (limit %.0f) from (%.0f, %.0f) to (%.0f, %.0f)" % (r["id"], L, limit, pa[0], pa[1], pb[0], pb[1]))
	W["sights"] = sights
	stage("gate cov, reach, sights")
	# every side exit leads into a clearing that exists and is reachable from the track
	cl_ids = {c["id"] for c in clearings}
	seen_t = v2.flood(grid, [tuple(W["pieces"]["n_w"]["main"][0])])
	exits_ok = []
	for sid, mt in W["meta"].items():
		if not mt.get("exit_of"):
			continue
		tid = sid[5:]
		cl = next((c for c in clearings if c["id"] == tid), None)
		if cl is None:
			errs.append("exit clearing %s did not become a clearing (type %s)" % (tid, W["info"][sid].get("type")))
			continue
		pc = W["pieces"][mt["exit_of"]]
		start = pc["main"][pc["exits"][0]["i"]]
		reach = v2.flood(grid, [tuple(start)])
		okc = False
		for dxx in range(-14, 15, 3):
			for dzz in range(-14, 15, 3):
				p_ = (cl["pos"][0] + dxx, cl["pos"][1] + dzz)
				if dxx * dxx + dzz * dzz <= 196 and reach[grid.idx_of(p_)] and not grid.blocked[grid.idx_of(p_)]:
					okc = True
		if not okc:
			errs.append("exit clearing %s is not reachable from the track" % tid)
		exits_ok.append({"clearing": tid, "track": mt["exit_of"], "pos": cl["pos"], "purpose": cl["label"]})
	W["exits"] = exits_ok
	# destructible scenery: data checks, then the broken state (every breakable gone / replaced by its remnant) against the drive-grid checks
	e_sc, cnt_sc = scenery_checks(m)
	errs += e_sc
	mb = broken_state(m)
	stage("scenery checks")
	e_vl, num_vl = village_checks(m, mb, W)
	errs += e_vl
	stage("village checks")
	num = v2_numbers(b, m, plan, W["cfg"], grid, entries, mg, open_res, cov, clearings, gv, sights, W["track_info"])
	errs += num["fairness_errors"]
	grid_b = Grid(mb)
	cov_b = gate_coverage(b, mb, grid_b, W, entries, plan)
	errs += ["broken state: " + e for e in cov_b["errors"]]
	seen_b = v2.flood(grid_b, [tuple(next(o for o in mb["objectives"] if o["id"] == "spawn_w")["pos"])])
	for o in mb["objectives"]:
		if o["kind"] in ("depot", "spawn", "repair", "hq") and not seen_b[grid_b.idx_of(o["pos"])] and not grid_b.blocked[grid_b.idx_of(o["pos"])]:
			errs.append("broken state: objective %s is not reachable from the west spawn on the drive grid" % o["id"])
	num_b = v2_numbers(b, mb, plan, W["cfg"], grid_b, entries, mg, open_res, cov_b, clearings, gv, sights, W["track_info"])
	errs += ["broken state: " + e for e in num_b["fairness_errors"]]
	num["v2"]["breakable"] = dict(cnt_sc, farm_houses_solid=brk["farm_houses_solid"], broken_state_fairness=num_b["fairness"], broken_state_gate_coverage=cov_b["teams"])
	num["v2"]["villages"] = num_vl
	stage("broken-state checks")
	if min(num["west"]["nearest_enemy_m"], num["east"]["nearest_enemy_m"]) < HEAL_MIN_ENEMY_M:
		errs.append("an enemy-reachable point is closer than %.0f m to a heal point" % HEAL_MIN_ENEMY_M)
	stage("numbers")
	side = sidecar(b, plan, W, clearings, entries, gates, cov, num)
	return b, m, plan, side, num, errs


def W_clearings(c):
	return c


def _same_forest(b, e):
	a, c = e[len("overlap: "):].split(" and ")
	return group_of(a, b) == group_of(c, b) and a in sum((g["parts"] for g in b.forests.values()), [])


def sidecar(b, plan, W, clearings, entries, gates, cov, num):
	out = json.loads(json.dumps(plan_json(plan)))
	out["forest_blocks"] = [{"id": gid, "parts": g["parts"], "trees": [[p[0], p[1]] for p in g["trees"]], "look_proposed": "forest"}
		for gid, g in sorted(b.forests.items())]
	out["front_line"] = entries
	out["clearings"] = sorted(clearings, key=lambda c: c["id"])
	out["openings_gap_m"] = {o["id"]: o["gap_m"] for o in plan["openings"] if "gap_m" in o}
	out["gate_coverage"] = {"teams": cov["teams"], "bypass_routes": cov["bypass_routes"]}
	out["gates"] = {h: {"center": [gm.r1(g["center"][0]), gm.r1(g["center"][1])], "width_m": gm.r1(g["width_m"])} for h, g in gates.items()}
	out["flank_track"] = {"features": W["track_info"], "exits": W["exits"], "sight_lines": W["sights"],
		"stations": {k: [[gm.r1(pc["R"][i][0]), gm.r1(pc["R"][i][1]), gm.r1(pc["h_in"][i] + pc["h_out"][i])] for i in range(0, len(pc["R"]), 2)] for k, pc in W["pieces"].items()},
		"corridor": {k: [[gm.r1(x), gm.r1(z), gm.r1(r)] for x, z, r in pc["corridor"]] for k, pc in W["pieces"].items()}}
	m_ = b.result()
	by_id = {o["id"]: o for o in m_["obstacles"]}
	vill = {}
	for tag, info in W["villages"].items():
		entry = {"name": info["name"], "yards": info["yards"], "ruins": info["ruins"], "trees": info["trees"], "entrances": info["entrances"], "routes": info["routes"], "walls": [], "houses": []}
		for wid in info["walls"]:
			o = by_id[wid]
			entry["walls"].append({"id": wid, "center": o["center"], "size": o["size"], "heading_deg": o["heading_deg"]})
		for hid in info["houses"]:
			o = by_id[hid]
			strip, ends = VL.strip_of(o)
			entry["houses"].append({"id": hid, "look": o["look"], "center": o["center"], "size": o["size"], "heading_deg": o["heading_deg"], "remnant": o["breakable"]["remnant"],
				"strip": [[gm.r1(q[0]), gm.r1(q[1])] for q in strip]})
		vill[tag] = entry
	out["villages"] = vill
	out["breakable_houses"] = [{"id": o["id"], "look": o["look"], "center": o["center"], "size": o["size"], "heading_deg": o["heading_deg"], "remnant": o["breakable"]["remnant"],
		"strip": [[gm.r1(q[0]), gm.r1(q[1])] for q in VL.strip_of(o)[0]]} for o in m_["obstacles"] if o.get("breakable", {}).get("kind") == "house"]
	out["corner_blocks"] = {k: [gid for gid in sorted(b.forests) if gid == "forest_corner_" + k] for k in sorted(W["pieces"])}
	out["notes"] = [{"pos": c["pos"], "text": c["label"]} for c in sorted(clearings, key=lambda c: c["id"])]
	out["box_notes"] = [
		"Front line: 4 pillboxes per team (lane + inner gate, north and south) at |x| 108-125, > 60 m from every own depot. A depot can only be captured after its half's front pillboxes are dead (live rule); they never flip team.",
		"Flank tracks stay ungated: winding forest paths 14-30 m wide (loops round an outcrop or a forest block, pockets with cover, side exits into clearings) from lane mouth to lane mouth.",
		"Lone tree = 2 x 2 m axis-aligned box (trunk + lower canopy); gaps either closed (< 2 m) or passable (>= %.1f m = widest hull %.1f m + 2.5 m)." % (v2.PASS_GAP, v2.TANK_W)]
	return out


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--out", default=str(OUT_DEFAULT), help="output directory (default out/lanes_03; the live files are written by gen_maps.py)")
	ap.add_argument("--force", action="store_true", help="write the files even when a check fails (to look at them)")
	ap.add_argument("--track-seed", default=None, help="seed of the flank-track widths (default: the built-in one)")
	ap.add_argument("--variant", default=",".join("%s=%s" % kv for kv in VARIANT.items()), help="seed suffix per half, e.g. w=,e=b (default: the built-in layout)")
	a = ap.parse_args()
	global TRACK_SEED
	if a.track_seed:
		TRACK_SEED = a.track_seed
	for kv in a.variant.split(","):
		h, _, v_ = kv.partition("=")
		VARIANT[h.strip()] = v_.strip()
	b, m, plan, side, num, errs = generate()
	print("%s: %d obstacles (%d lone trees, %d forest blocks, %d pieces), %d ground, %d objectives" % (
		ID, len(m["obstacles"]), len(b.trees()), len(b.forests), sum(len(g["parts"]) for g in b.forests.values()), len(m["ground"]), len(m["objectives"])))
	print(format_numbers(ID, num))
	print(json.dumps(num["v2"], indent=1)[:3000])
	if errs:
		print("CHECK FAILED (%d problems):" % len(errs))
		for e in errs[:80]:
			print("   - " + e)
		if not a.force:
			sys.exit(1)
	out = Path(a.out)
	out.mkdir(parents=True, exist_ok=True)
	(out / (ID + ".json")).write_text(gm.serialise(m), encoding="utf-8")
	(out / (ID + ".plan.json")).write_text(json.dumps(side, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
	nj = out / "numbers.json"
	numbers = json.loads(nj.read_text()) if nj.exists() else {}
	numbers[ID] = json.loads(json.dumps(num))
	nj.write_text(json.dumps(numbers, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
	print("wrote", out / (ID + ".json"), out / (ID + ".plan.json"), nj)


if __name__ == "__main__":
	main()


# --------------------------------------------------------------------------------------------------------------
# hosting by gen_maps.py (`build_lanes_03`)
# --------------------------------------------------------------------------------------------------------------
def live_map(b, trees=True):
	"""The builder's map in the live dialect: forest polygons renamed to look `forest`, then (round 3, `trees`) converted to individual trees by
	`lanes_03_trees.convert` (every forest part, lone tree, wall span and fence; `tree_groups`, `backdrop_forests`). Returns a new dict."""
	m = dict(b.result())
	m["obstacles"] = [dict(o, look="forest") if (o.get("look") == "tree" and o["kind"] == "poly") else o for o in m["obstacles"]]
	if trees:
		import lanes_03_trees as T
		m, _ = T.convert(m, b.forests, BOUNDS)
	return m


class Hosted:
	"""What gen_maps.py sees: the finished builder in the live JSON dialect. Forest blocks are `forest` obstacles (internally `tree` polygons,
	so that the tree rules and the cover counts keep working), the front pillboxes are labelled "Front pillbox" and carry `gates` (the depot of
	their half and lane side). The checks have run in `generate()` (own_checks): `post_checks()` returns their problems."""
	own_checks = True

	def __init__(self, b, plan, side, num, errs):
		self.b, self.plan, self.side, self.num, self.errs = b, plan, side, num, errs
		self.culled = b.culled
		self.nudges = b.nudges

	def result(self):
		m = live_map(self.b)
		objs = []
		for o in m["objectives"]:
			if o["id"].startswith("pillbox_front_"):
				p = o["id"].split("_")  # pillbox front <half> <n|s> <lane|inner>
				o = dict(o, label="Front pillbox", gates=["depot_%s_%s" % (p[2], p[3])])
			objs.append(o)
		m["objectives"] = objs
		if getattr(self.b, "dressing", None):
			m["dressing"] = list(self.b.dressing)
		return m

	def trees(self):
		return self.b.trees()

	def post_checks(self):
		return list(self.errs)

	def write_extras(self, out_dir):
		out_dir = Path(out_dir)
		out_dir.mkdir(parents=True, exist_ok=True)
		(out_dir / (ID + ".plan.json")).write_text(json.dumps(self.side, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
		(out_dir / ("numbers_" + ID + ".json")).write_text(json.dumps(self.num, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
		print(format_numbers(ID, self.num))


def build_live():
	"""Returns (builder, extra corridors) for gen_maps.py."""
	import lanes_03_r2  # round 2 (2026-12-14): the road network replaces the island web; `generate()` above is the round-1 generator (kept for reference)
	b, m, plan, side, num, errs = lanes_03_r2.generate_r2(verbose=False)
	return Hosted(b, plan, side, num, errs), []
