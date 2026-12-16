#!/usr/bin/env python3
"""lanes_03 round 2 (task island-villages, David 2026-12-14: "village looks terrible, no real roads, middle still cramped, no passing through it").

Own work, Python 3 stdlib only. The generator of the live lanes_03 (`lanes_03.build_live()` calls `generate_r2()`); the skeleton (lanes, HQs, bunkers,
depots, heal points, front pillboxes with their gates, depot-pocket ruins, approach houses), the flank tracks with their loops, pockets, exits and the closed
HQ corners are `lanes_03.assemble(cells=False, villages=False)`; this file adds what replaces the island web:

  - one broad cross-map road M along z = 0 from the west junction to the east junction (clear corridor 32 m, painted `road_main` 16 m), forking at both ends
    into two lane legs (swept fillets, radius 45 m) that meet the lanes next to the HQ stems; the front band's centre island is gone, so M passes between the
    two inner front pillboxes (43 m from each: the gate-coverage discs of the inner pillboxes are 48 m = about their 50 m gun range);
  - three straight north-south crossings (x = -72, 0, +72) from the north lane to the south lane, clear corridor 28 m, junction pads on M;
  - a few big rounded cover masses (forest blocks and cliffs) BETWEEN the corridors, never in them; the front band keeps its two outer cliffs per half;
  - the two village pockets (lanes_03_villages.py) with `road` links to the lane and openings in the flank-track wall;
  - `drive_routes` in the plan sidecar: the centre lines the sim harness drives.
Everything else of round 1 (island cells, outcrops, hulks, clearings, lone-tree scatter, fill, sight / open-circle rules) is gone for lanes_03.
"""

import json
import math
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
import lanes_03 as L  # noqa: E402
VL = L.VL  # the village module (lanes_03_villages.py: pocket / entries / add_village / checks)
import lanes_v2_lib as v2  # noqa: E402
import lanes_03_town as TW  # noqa: E402  (round 3: the central town)
from lanes_rework_lib import (Grid, noisy_blob, strictify, sample, zflip, pmirror, z_at, dist_to_pts, extra_checks, finish_plan, plan_json, obstacle_polys)  # noqa: E402

REPO = Path(__file__).resolve().parents[2]

# --- the road network (all point-symmetric; z-flip pairs are the north / south copies) -------------------------------------------------------------
MX = 215.0  # the cross-map road M runs from (-MX, 0) to (MX, 0)
CLEAR_MAIN, CLEAR_X, CLEAR_LEG = 32.0, 28.0, 28.0  # clear corridor widths (m): nothing solid within half of it of the centre line
PAINT = 16.0  # painted width of road_main inside the corridor
SECONDARY = 9.0  # painted width of `road` links (village approach, flank connectors)
MIN_RADIUS = 40.0
LEG_RADIUS = 45.0
XC = (-72.0, 0.0, 72.0)  # the north-south crossings (x at the lanes)
BOW_M = 22.0  # the cross-map road bows north by this much in the middle (z = -BOW_M (1 - (x / MX)^2)^2: flat at both ends, one hump, radius >= 500 m)
BOW_X = 10.0  # the outer crossings bow toward the centre by this much (peak, north of the middle: the junctions with M are staggered; radius >= 150 m); the centre crossing stays straight (the x-mirror axis)
FILLET_R = 20.0  # radius of the curb returns (swept fillets) where a main road meets another road or a lane
LINK_FILLET_R = 12.0  # the same for the 9 m village links
LANE_HALF = 6.0  # the lane strip is 12 m wide
MAX_TANGENT = 40.0  # a curb return never reaches further than this along an edge (acute junctions get a smaller radius)
LEG_NW = [(-MX, 0.0), (-240.0, -2.0), (-262.0, -26.0), (-276.3, -68.0)]  # west north leg: M's west junction -> the north lane next to the HQ stem
JUNCTION_R = 17.5  # a junction keeps a disc of 35 m diameter free of obstacles
GATE_R = {"inner": 48.0, "lane": 40.0}  # gate-coverage disc round a front pillbox (m): the inner pillboxes cover M at 43 m (gun range 50 m)
GATES = {"w": {"center": (-105.0, -26.0), "width_m": 106.0}, "e": {"center": (105.0, -26.0), "width_m": 106.0}}  # inner gate = the opening between the band's two cliffs
BAND = {"n_b1": (103.0, -82.0, 12.5, 28.0), "s_b1": (103.0, 82.0, 12.5, 28.0)}  # band cliffs: |x|, z, rx, rz (the centre island of the band is gone)

# cover masses of the west half (the east half is their x-mirror: x -> -x, rot -> -rot; north and south differ because the road bows north):
# (id, kind west, kind east, x, z, rx, rz, rot, amp). Elongated / irregular rounded masses of different sizes, no two cells alike.
MASSES = [("nw_a", "cliff", "forest", -30.0, -52.0, 6.0, 12.0, 20.0, 0.12), ("nw_b", "forest", "forest", -160.0, -104.0, 30.0, 18.0, 14.0, 0.22),
	("nw_c", "cliff", "cliff", -142.0, -68.0, 7.0, 14.0, 8.0, 0.16), ("nw_d", "forest", "cliff", -228.0, -90.0, 10.0, 26.0, 65.0, 0.18),
	("sw_a", "cliff", "forest", -34.0, 58.0, 6.0, 9.0, 30.0, 0.12), ("sw_b", "cliff", "forest", -165.0, 80.0, 26.0, 16.0, -12.0, 0.22),
	("sw_c", "forest", "cliff", -139.0, 102.0, 6.5, 13.0, 6.0, 0.16), ("sw_d", "forest", "forest", -226.0, 84.0, 10.0, 24.0, -60.0, 0.18)]
# hedgerow-lined field plots (west half; the east half is the mirror): (id, x0, z0, x1, z1, hedge sides N / S / W (outer) / E (inner)), the `field` decal
# covers the plot, the hedges (rows of lone trees with a gate gap) stand on the listed sides, the open sides face a road
FIELDS = [("nw_1", -184.0, -76.0, -142.0, -36.0, "NWSE"), ("sw_1", -48.0, 14.0, -22.0, 46.0, "NWE"), ("sw_2", -184.0, 20.0, -142.0, 50.0, "NWSE")]
# orchards (jittered grid of fruit trees, 9 m): (id, x0, z0, x1, z1)
ORCHARDS = [("nw", -210.0, -70.0, -182.0, -38.0), ("sw", -212.0, 40.0, -182.0, 62.0)]
# tree belts (polylines of lone trees every 3.6 m with a gate gap every 6th step) beside the roads, west half, mirrored
BELTS = [("nw_m", [(-212.0, -27.0), (-165.0, -27.0), (-120.0, -33.0)], 7), ("nw_c", [(-19.0, -72.0), (-19.0, -44.0)], 9), ("sw_c", [(-19.0, 24.0), (-19.0, 68.0)], 9)]
# tree groups (copses of 4-5 lone trees, breakable) beside the roads, in the x-mirrored pairs; centres only, the placement keeps them out of the corridors
TOWN_ON = True  # round 3: the central town (lanes_03_town.py); `--no-town` builds the round-2 centre (the trees-only file)
TOWN_DROP = {"masses": ("nw_a", "sw_a"), "fields": ("sw_1",), "belts": ("nw_c", "sw_c")}  # round-2 cover that stands where the town is
COPSES = [(100.0, -36.0), (135.0, 30.0), (200.0, -32.0), (60.0, -60.0), (62.0, 50.0)]


def _known(look):
	try:
		return look in (REPO / "sim" / "data" / "data_db.gd").read_text() and os.environ.get("PL_ROAD_LOOKS") != "legacy"
	except OSError:
		return False


def road_main_look():
	"""`road_main` when the sim validator knows it (sim/data/data_db.gd), else the existing `road` look (the decals are the same boxes)."""
	return "road_main" if _known("road_main") else "road"


# --------------------------------------------------------------------------------------------------------------
# geometry helpers
# --------------------------------------------------------------------------------------------------------------
def dense(pts, step):
	"""The polyline resampled every `step` m (the corners are kept)."""
	out = [pts[0]]
	for a, c in zip(pts, pts[1:]):
		ln = math.hypot(c[0] - a[0], c[1] - a[1])
		k = max(1, int(ln / step))
		for j in range(1, k + 1):
			out.append((a[0] + (c[0] - a[0]) * j / k, a[1] + (c[1] - a[1]) * j / k))
	return out


def fillet(pts, radius, step=3.0):
	"""A polyline with every interior corner replaced by a circular arc of `radius` (tangent length R tan(theta / 2), limited to what the two segments
	allow), sampled every ~`step` m. Returns the dense polyline."""
	n = len(pts)
	seg = [(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(n - 1)]
	ln = [math.hypot(*s) for s in seg]
	tl = [0.0] * n
	for i in range(1, n - 1):
		a1, a2 = math.atan2(seg[i - 1][1], seg[i - 1][0]), math.atan2(seg[i][1], seg[i][0])
		th = abs((a2 - a1 + math.pi) % (2 * math.pi) - math.pi)
		tl[i] = radius * math.tan(th / 2.0) if th > 1e-6 else 0.0
	for i in range(1, n - 1):  # a segment between two corners gives each at most half of it
		room_in = ln[i - 1] * (0.5 if i > 1 else 1.0)
		room_out = ln[i] * (0.5 if i < n - 2 else 1.0)
		tl[i] = min(tl[i], room_in, room_out)
	out = [pts[0]]
	for i in range(1, n - 1):
		d_in = (seg[i - 1][0] / ln[i - 1], seg[i - 1][1] / ln[i - 1])
		d_out = (seg[i][0] / ln[i], seg[i][1] / ln[i])
		t = tl[i]
		p0 = (pts[i][0] - d_in[0] * t, pts[i][1] - d_in[1] * t)
		p1 = (pts[i][0] + d_out[0] * t, pts[i][1] + d_out[1] * t)
		out.append(p0)
		if t > 1e-6:
			cross = d_in[0] * d_out[1] - d_in[1] * d_out[0]
			th = math.atan2(cross, d_in[0] * d_out[0] + d_in[1] * d_out[1])
			r_eff = t / math.tan(abs(th) / 2.0)
			sgn = 1.0 if cross > 0 else -1.0
			cx, cz = p0[0] - d_in[1] * sgn * r_eff, p0[1] + d_in[0] * sgn * r_eff
			a0 = math.atan2(p0[1] - cz, p0[0] - cx)
			k = max(2, int(abs(th) * r_eff / step))
			for j in range(1, k):
				a = a0 + sgn * abs(th) * j / k
				out.append((cx + r_eff * math.cos(a), cz + r_eff * math.sin(a)))
		out.append(p1)
	out.append(pts[-1])
	return dense(out, step)


def min_radius(pts, base=12.0):
	"""Smallest circumradius (m) of three points `base` m apart along the polyline (a straight line gives 1e9)."""
	smp = sample(pts, base)
	best = 1e9
	for i in range(1, len(smp) - 1):
		a, b, c = smp[i - 1], smp[i], smp[i + 1]
		cross = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
		if abs(cross) < 1e-9:
			continue
		la, lb, lc = math.hypot(b[0] - a[0], b[1] - a[1]), math.hypot(c[0] - b[0], c[1] - b[1]), math.hypot(c[0] - a[0], c[1] - a[1])
		best = min(best, la * lb * lc / (2.0 * abs(cross)))
	return best


FLANK_PAINT = 9.0  # painted width of the flank tracks and their loops (`road` look)
FLANK_CLEAR = 14.0  # the flank tracks and their loop branches: a smooth corridor, >= 14 m clear (7 m each side of the centre line, a bit more than two Tigers abreast)
TWO_TIGERS = 13.0  # two Tigers abreast: 2 x 3.7 m + 2.5 m between + 2 x 1.5 m at the edges, rounded (declared width of every main route)
LANE_EDGE = 7.0
EXTEND_M = 0.0  # the corridor check continues a lane join this far beyond the road's end (the road ends LANE_EDGE m from the lane centre line)  # roads end this far from a lane centre line (the lane strip is 12 m wide; the painted road overlaps its edge)


def trim_from_lane(pts, lane_pts, d=LANE_EDGE):
	"""The polyline without the stretch nearer than `d` m to the lane polyline at its END (the end touches the lane)."""
	out = list(pts)
	while len(out) > 2 and min(math.hypot(out[-1][0] - q[0], out[-1][1] - q[1]) for q in lane_pts) < d:
		out.pop()
	a, c = out[-2], out[-1]
	ln = math.hypot(c[0] - a[0], c[1] - a[1])
	k = int(ln)
	for j in range(k):
		t = 1.0 - j / max(1.0, ln)
		p = (a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t)
		if min(math.hypot(p[0] - q[0], p[1] - q[1]) for q in lane_pts) >= d:
			return out[:-1] + [p]
	return out


def lane_polylines():
	"""The two lane centre lines, densely sampled (1 m): [north, south]."""
	lane_n0 = L.LANE_A + [(-x, z) for x, z in reversed(L.LANE_A)]
	return [sample(lane_n0, 1.0), sample(zflip(lane_n0), 1.0)]


def lane_points():
	return lane_polylines()[0] + lane_polylines()[1]


def extend_to_lane(pts, lane_pts):
	"""The polyline with each end that touches a lane (within LANE_EDGE + 1 m of its centre line) continued straight on past the lane centre line by 2 m:
	the corridor of a road includes the hull joining the lane."""
	out = list(pts)
	for end in (0, -1):
		q = out[end]
		dl = min(math.hypot(q[0] - c[0], q[1] - c[1]) for c in lane_pts)
		if dl < LANE_EDGE + 1.0:
			nb = out[end + (1 if end == 0 else -1)]
			ux, uz = q[0] - nb[0], q[1] - nb[1]
			ln = math.hypot(ux, uz) or 1.0
			e = (q[0] + ux / ln * EXTEND_M, q[1] + uz / ln * EXTEND_M)
			out = out + [e] if end == -1 else [e] + out
	return out


def m_z(x):
	"""z of the cross-map road at x (a flat-ended hump to the north)."""
	u = max(-1.0, min(1.0, x / MX))
	return -BOW_M * (1.0 - u * u) ** 2


def x_cross(x0, z, zm):
	"""x of the crossing that meets the lane at x0 (zm = its half length) at height z: one bow toward the centre, flat at both ends, its peak (BOW_X) at about
	a third of the way from the north lane (t ** 0.65 moves the middle of the hump north)."""
	if abs(x0) < 1e-6:
		return 0.0
	t = max(0.0, min(1.0, (z + zm) / (2.0 * zm))) ** 0.65
	return x0 - math.copysign(BOW_X, x0) * (4.0 * t * (1.0 - t)) ** 2


def network():
	"""The road network: ({id: {"kind", "pts", "width_m" (clear corridor), "paint_m", "class"}}, junction points)."""
	lane_n0 = L.LANE_A + [(-x, z) for x, z in reversed(L.LANE_A)]
	lane_pts = sample(lane_n0, 1.0)
	leg = trim_from_lane(fillet(LEG_NW, LEG_RADIUS), lane_pts)
	legs = {"west_north_leg": leg, "west_south_leg": zflip(leg), "east_south_leg": pmirror(leg), "east_north_leg": pmirror(zflip(leg))}
	roads = {"cross_map": {"kind": "gate_to_gate", "pts": [(x, m_z(x)) for x in [-MX + 5.0 * k for k in range(int(2 * MX / 5.0) + 1)]], "width_m": CLEAR_MAIN, "paint_m": PAINT, "class": "main"}}
	for name, pts in legs.items():
		roads[name] = {"kind": "lane_entry", "pts": pts, "width_m": CLEAR_LEG, "paint_m": PAINT, "class": "main"}
	junctions = [(-MX, 0.0), (MX, 0.0)]
	for x0 in XC:
		zn = z_at(lane_n0, x0)
		zm = -zn - LANE_EDGE
		zs = [-zm + 6.0 * k for k in range(int(2 * zm / 6.0) + 1)]
		if zs[-1] < zm - 0.5:
			zs.append(zm)
		pts = [(x_cross(x0, z, zm), z) for z in zs]
		roads["crossing_%s" % ("w" if x0 < 0 else "e" if x0 > 0 else "c")] = {"kind": "north_south", "pts": pts, "width_m": CLEAR_X, "paint_m": PAINT, "class": "main"}
		z = 0.0
		for _ in range(30):  # where the crossing meets the cross-map road
			z = m_z(x_cross(x0, z, zm))
		junctions.append((x_cross(x0, z, zm), z))
	return roads, junctions


# --------------------------------------------------------------------------------------------------------------
# ground decals and cover
# --------------------------------------------------------------------------------------------------------------
def paint(b, prefix, look, pts, width, step=8.0, ext=3.0):
	"""A continuous painted road: boxes along the polyline every `step` m, each `ext` m longer than its stretch at both ends (overlap: no gaps at curves)."""
	smp = dense(pts, step)
	n = 0
	for i in range(len(smp) - 1):
		a, c = smp[i], smp[i + 1]
		if math.hypot(c[0] - a[0], c[1] - a[1]) < 0.5:
			continue
		n += 1
		L.ground_between(b, "%s_%03d" % (prefix, n), look, a, c, width, ext)
	return n


def _unit(v):
	ln = math.hypot(v[0], v[1]) or 1.0
	return (v[0] / ln, v[1] / ln)


def nearest_sample(polys, p):
	"""(polyline index, sample index, distance) of the sample nearest to p among the polylines (each densely sampled)."""
	best = (0, 0, 1e9)
	for k, pl in enumerate(polys):
		for i, q in enumerate(pl):
			d = math.hypot(q[0] - p[0], q[1] - p[1])
			if d < best[2]:
				best = (k, i, d)
	return best


def tangent_at(pl, i, span=6):
	"""Unit direction of the sampled polyline `pl` at sample i (chord over +- span samples)."""
	a, c = pl[max(0, i - span)], pl[min(len(pl) - 1, i + span)]
	return _unit((c[0] - a[0], c[1] - a[1]))


def ray_hit(p, d, polys, tol=0.7, reach=120.0):
	"""The point where the ray from p along d first comes within `tol` m of one of the polylines (None when it does not within `reach` m)."""
	t = 0.0
	while t <= reach:
		q = (p[0] + d[0] * t, p[1] + d[1] * t)
		if nearest_sample(polys, q)[2] <= tol:
			return q
		t += 0.5
	return None


def corner_patch(b, pid, look, J, a, h_a, c, h_c, radius):
	"""A curb return: the fillet between the edge of a strip along direction `a` (half width h_a, through J) and the edge of a strip along `c` (half width h_c,
	through J), in the quadrant of the two unit directions a and c (pointing away from J). Ground triangles of `look` (a fan from a point 1.5 m inside both strips: the patch overlaps them)."""
	det = -a[0] * c[1] + c[0] * a[1]
	if abs(det) < 0.05:
		return False
	n_a = (-a[1], a[0])
	if n_a[0] * c[0] + n_a[1] * c[1] < 0:
		n_a = (a[1], -a[0])
	n_c = (-c[1], c[0])
	if n_c[0] * a[0] + n_c[1] * a[1] < 0:
		n_c = (c[1], -c[0])
	w = (n_c[0] * h_c - n_a[0] * h_a, n_c[1] * h_c - n_a[1] * h_a)
	sp = (w[0] * -c[1] - -c[0] * w[1]) / det
	P = (J[0] + n_a[0] * h_a + a[0] * sp, J[1] + n_a[1] * h_a + a[1] * sp)
	phi = math.acos(max(-1.0, min(1.0, a[0] * c[0] + a[1] * c[1])))
	if phi < 0.2 or phi > math.pi - 0.05:
		return False
	r = min(radius, MAX_TANGENT * math.tan(phi / 2.0))
	td = r / math.tan(phi / 2.0)
	T1, T2 = (P[0] + a[0] * td, P[1] + a[1] * td), (P[0] + c[0] * td, P[1] + c[1] * td)
	bis = _unit((a[0] + c[0], a[1] + c[1]))
	dO = r / math.sin(phi / 2.0)
	O = (P[0] + bis[0] * dO, P[1] + bis[1] * dO)
	a0, a1 = math.atan2(T1[1] - O[1], T1[0] - O[0]), math.atan2(T2[1] - O[1], T2[0] - O[0])
	da = (a1 - a0 + math.pi) % (2.0 * math.pi) - math.pi
	arc = [(O[0] + r * math.cos(a0 + da * k / 4.0), O[1] + r * math.sin(a0 + da * k / 4.0)) for k in range(5)]
	pin = 1.5
	pin_pt = (P[0] - n_a[0] * pin - n_c[0] * pin, P[1] - n_a[1] * pin - n_c[1] * pin)
	ring = [(T1[0] - n_a[0] * pin, T1[1] - n_a[1] * pin)] + arc + [(T2[0] - n_c[0] * pin, T2[1] - n_c[1] * pin)]
	for k in range(len(ring) - 1):  # the region between the corner and the arc is concave: a fan of convex triangles (ground polygons must be convex)
		tri = [pin_pt, ring[k], ring[k + 1]]
		b._add("ground", {"id": "%s_%d" % (pid, k + 1), "look": look, "kind": "poly", "points": [[gm.r1(x), gm.r1(z)] for x, z in tri]}, None, False, False)
	return True


def corners(b, prefix, look, J, a, h_a, c, h_c, radius):
	"""The four curb returns of a crossing of two strips (directions a and c through J, any sign)."""
	n = 0
	for sa in (1.0, -1.0):
		for sc in (1.0, -1.0):
			n += int(corner_patch(b, "%s_%d" % (prefix, n + 1), look, J, (a[0] * sa, a[1] * sa), h_a, (c[0] * sc, c[1] * sc), h_c, radius))
	return n


def join_polys(lane_polys, pts, end, *, tol=0.7):
	"""(hit point C on the target polylines, unit direction d toward them, (poly index, sample index)) for the `end` (0 or -1) of the road polyline `pts` that
	points at one of the `lane_polys`, or None."""
	q = pts[end]
	nb = pts[1] if end == 0 else pts[-2]
	d = _unit((q[0] - nb[0], q[1] - nb[1]))
	C = ray_hit(q, d, lane_polys, tol)
	if C is None:
		return None
	k, i, _ = nearest_sample(lane_polys, C)
	return C, d, (k, i)


def join_corners(b, prefix, look, C, d, tgt, lane_polys, h_target, h_road, radius):
	"""The two curb returns where a road arriving along d meets the strip (half width h_target) of the polyline lane_polys[tgt[0]] at C."""
	k, i = tgt
	t = tangent_at(lane_polys[k], i)
	n = 0
	for sg in (1.0, -1.0):
		n += int(corner_patch(b, "%s_%d" % (prefix, n + 1), look, C, (t[0] * sg, t[1] * sg), h_target, (-d[0], -d[1]), h_road, radius))
	return n


def mirror_pts(pts):
	return [(-x, z) for x, z in pts]


def belt(b, prefix, pts, rr, ok, gap_every):
	"""A tree belt: lone trees every 3.5-3.7 m along the polyline, a gate gap (two steps left out) every `gap_every` trees, the places that are not `ok` left
	out too. Returns the number of trees."""
	smp = sample(pts, 1.0)
	s_next, run, k, n = 0.0, 0.0, 0, 0
	for i in range(len(smp)):
		if i:
			run += math.hypot(smp[i][0] - smp[i - 1][0], smp[i][1] - smp[i - 1][1])
		if run + 1e-9 < s_next:
			continue
		k += 1
		s_next = run + rr.uniform(3.5, 3.7)
		if k % gap_every in (0, 1):
			continue
		if ok(smp[i][0], smp[i][1]) and b.tree("%s_%02d" % (prefix, k), smp[i][0], smp[i][1]):
			n += 1
	return n


def field_poly(x0, z0, x1, z1):
	"""A plot with rounded corners (the `field` decal): points counter-clockwise."""
	r = min(6.0, (x1 - x0) / 4.0, (z1 - z0) / 4.0)
	pts = []
	for cx, cz, a0 in ((x1 - r, z1 - r, 0.0), (x0 + r, z1 - r, 90.0), (x0 + r, z0 + r, 180.0), (x1 - r, z0 + r, 270.0)):
		for k in range(5):
			a = math.radians(a0 + 90.0 * k / 4.0)
			pts.append([gm.r1(cx + r * math.cos(a)), gm.r1(cz + r * math.sin(a))])
	return pts


def cover_masses(b, roads):
	"""The cover masses, tree groups, field plots with hedgerows, orchards, tree belts and the band's cliffs. Returns the list of {id, kind, pos, size} for the
	sidecar."""
	out = []
	for mid, kw, ke, x, z, rx, rz, rot, amp in MASSES:
		if TOWN_ON and mid in TOWN_DROP["masses"]:
			continue
		for sx, kind in ((1.0, kw), (-1.0, ke)):
			oid = "%s_%s" % (mid, "w" if sx > 0 else "e")
			cx = x if sx > 0 else -x
			pts = strictify([(gm.r1(p[0]), gm.r1(p[1])) for p in noisy_blob("r2mass_" + oid, cx, z, rx, rz, rot * sx, n=36, amp=amp)])
			if kind == "cliff":
				oid = "isl_" + oid
				b.poly(oid, "rock", pts, "high", L.island_height(oid), terrain="cliff")
			else:
				oid = "forest_" + oid
				L.add_forest_group(b, oid, [pts])
			out.append({"id": oid, "kind": kind, "pos": [cx, z], "size": [rx, rz]})
	for half, sx in (("w", -1.0), ("e", 1.0)):
		for tag, (bx, bz, rx, rz) in BAND.items():
			oid = "isl_%s_%s" % (half, tag)
			pts = strictify([(gm.r1(p[0]), gm.r1(p[1])) for p in noisy_blob("r2band_" + oid, sx * bx, bz, rx, rz, 0.0, n=32, amp=0.08)])
			b.poly(oid, "rock", pts, "high", L.island_height(oid), terrain="cliff")
			out.append({"id": oid, "kind": "cliff", "pos": [sx * bx, bz], "size": [rx, rz], "band": True})
	# trees: every tree >= half the corridor + 4 m from every road centre line
	lines = [(r["pts"], r["width_m"] / 2.0 + 4.0) for r in roads.values()]

	def ok(x, z):
		if TOWN_ON and TW.TOWN_BOX[0] <= x <= TW.TOWN_BOX[2] and TW.TOWN_BOX[1] <= z <= TW.TOWN_BOX[3]:
			return False  # the town's streets, yards and strips are its own
		return all(dist_to_pts((x, z), pts) >= need for pts, need in lines)

	for fid, x0, z0, x1, z1, sides in FIELDS:  # field plots: the decal, then the hedgerows on the listed sides
		if TOWN_ON and fid in TOWN_DROP["fields"]:
			continue
		for sx in (1.0, -1.0):
			xa, xb = (x0, x1) if sx > 0 else (-x1, -x0)
			tag = "%s_%s" % (fid, "w" if sx > 0 else "e")
			b._add("ground", {"id": "field_" + tag, "look": "field", "kind": "poly", "points": field_poly(xa, z0, xb, z1)}, None, False, False)
			rr = L.rng_of("r2field", tag)
			edges = {"N": [(xa, z0), (xb, z0)], "S": [(xa, z1), (xb, z1)], "W": [(xa, z0), (xa, z1)] if sx > 0 else [(xb, z0), (xb, z1)],
				"E": [(xb, z0), (xb, z1)] if sx > 0 else [(xa, z0), (xa, z1)]}  # W = the outer edge, E = the inner one (the east half mirrors)
			n = 0
			for sd in sides:
				n += belt(b, "hedge_%s_%s" % (tag, sd), edges[sd], rr, ok, 6)
			out.append({"id": "field_" + tag, "kind": "field", "pos": [(xa + xb) / 2.0, (z0 + z1) / 2.0], "size": [abs(xb - xa), z1 - z0], "hedge_trees": n})
	for oid0, x0, z0, x1, z1 in ORCHARDS:  # orchards: a jittered grid of fruit trees
		for sx in (1.0, -1.0):
			xa, xb = (x0, x1) if sx > 0 else (-x1, -x0)
			tag = "%s_%s" % (oid0, "w" if sx > 0 else "e")
			rr = L.rng_of("r2orchard", tag)
			n, k = 0, 0
			zc = z0 + 4.0
			while zc <= z1:
				xc = xa + 4.0 + (4.5 if int((zc - z0) / 9.0) % 2 else 0.0)
				while xc <= xb - 3.0:
					k += 1
					x, z = xc + rr.uniform(-0.8, 0.8), zc + rr.uniform(-0.8, 0.8)
					if ok(x, z) and b.tree("orchard_%s_%02d" % (tag, k), x, z):
						n += 1
					xc += 9.0
				zc += 9.0
			out.append({"id": "orchard_" + tag, "kind": "orchard", "pos": [(xa + xb) / 2.0, (z0 + z1) / 2.0], "size": [abs(xb - xa), z1 - z0], "trees": n})
	for bid, pts, gap in BELTS:
		if TOWN_ON and bid in TOWN_DROP["belts"]:
			continue
		for sx in (1.0, -1.0):
			tag = "%s_%s" % (bid, "w" if sx > 0 else "e")
			line = pts if sx > 0 else mirror_pts(pts)
			n = belt(b, "belt_" + tag, line, L.rng_of("r2belt", tag), ok, gap)
			out.append({"id": "belt_" + tag, "kind": "belt", "pos": [line[len(line) // 2][0], line[len(line) // 2][1]], "size": [n, 0]})
	k = 0
	for cx, cz in COPSES:
		for sx in ((-1.0, 1.0) if cx > 0 else (1.0,)):
			k += 1
			placed = L.copse(b, "tree_grp_%d" % k, sx * cx, cz, L.rng_of("r2copse", k), 5 if k % 2 else 4, ok)
			if placed:
				out.append({"id": "tree_grp_%d" % k, "kind": "trees", "pos": [sx * cx, cz], "size": [len(placed), 0]})
	return out


# --------------------------------------------------------------------------------------------------------------
# checks
# --------------------------------------------------------------------------------------------------------------
def solid_all(m):
	"""(id, polygon, bbox) of every obstacle: low ones (hulks, fences) and breakable ones (trees, walls, houses) count as solid."""
	out = []
	for o in m["obstacles"]:
		if o.get("terrain") == "water":
			continue
		po = gm.poly_of(o)
		out.append((o["id"], po, gm.bbox(po)))
	return out


def corridor_clearance(polys, pts, half, step=1.0):
	"""(smallest distance m from the centre line to any obstacle, where, id)."""
	best = (1e9, None, None)
	reach = half + 6.0
	for p in sample(pts, step):
		for oid, po, (x0, z0, x1, z1) in polys:
			if p[0] < x0 - reach or p[0] > x1 + reach or p[1] < z0 - reach or p[1] > z1 + reach:
				continue
			d = gm.pt_poly_dist(p, po)
			if d < best[0]:
				best = (d, p, oid)
	return best


def road_checks(m, roads, junctions, links):
	"""Corridor clearance of every road (nothing solid within width / 2 of the centre line, low and breakable pieces count), minimum curve radius,
	junction discs; the village links and flank connectors need their own width / 2. Returns (errors, info for the numbers)."""
	errs, info = [], {"corridor": {}, "radius": {}, "junctions": {}}
	polys = solid_all(m)
	lane_pts = lane_points()
	for rid, r in list(sorted(roads.items())) + list(sorted(links.items())):
		if r["width_m"] < TWO_TIGERS - 1e-6:
			errs.append("%s: declared width %.1f m is below two Tigers abreast with margins (%.1f m)" % (rid, r["width_m"], TWO_TIGERS))
	for rid, r in sorted(roads.items()):
		pts = extend_to_lane(r["pts"], lane_pts)
		d, p, oid = corridor_clearance(polys, pts, r["width_m"] / 2.0)
		info["corridor"][rid] = {"width_m": r["width_m"], "clear_half_m": round(min(d, 99.0), 1)}
		if d < r["width_m"] / 2.0:
			errs.append("road %s: %s stands %.1f m from the centre line near (%.0f, %.0f) (clear corridor %.0f m = %.1f m each side)" % (rid, oid, d, p[0], p[1], r["width_m"], r["width_m"] / 2.0))
		rad = min_radius(r["pts"])
		info["radius"][rid] = round(min(rad, 9999.0), 1)
		if rad < MIN_RADIUS - 2.0:
			errs.append("road %s: curve radius %.1f m (>= %.0f m)" % (rid, rad, MIN_RADIUS))
	boxes = [(bb, po) for _, po, bb in polys]
	for x, z in junctions:
		c = v2.exact_clear((x, z), boxes, L.BOUNDS)
		info["junctions"]["%d,%d" % (x, z)] = round(min(c, 99.0), 1)
		if c < JUNCTION_R:
			errs.append("junction (%.0f, %.0f): free disc only %.1f m (>= %.1f m, a 35 m turning area)" % (x, z, c, JUNCTION_R))
	for rid, r in sorted(links.items()):
		d, p, oid = corridor_clearance(polys, r["pts"], r["width_m"] / 2.0)
		info["corridor"][rid] = {"width_m": r["width_m"], "clear_half_m": round(min(d, 99.0), 1)}
		if d < r["width_m"] / 2.0:
			errs.append("link %s: %s stands %.1f m from the centre line near (%.0f, %.0f) (needs %.1f m)" % (rid, oid, d, p[0], p[1], r["width_m"] / 2.0))
	return errs, info


def flank_checks(m, plan):
	"""The flank tracks (main route and loop branches): nothing solid within FLANK_CLEAR / 2 of the centre line (no teeth, no wedge pockets).
	Returns (errors, {route id: clear width m}), the width being what the route drive declares (2 x the smallest distance, down to 0.5 m)."""
	errs, widths = [], {}
	polys = solid_all(m)
	for r in plan["routes"]:
		if r["kind"] not in ("flank", "loop"):
			continue
		d, p, oid = corridor_clearance(polys, r["pts"], FLANK_CLEAR / 2.0, 2.0)
		widths[r["id"]] = math.floor(min(d, 20.0) * 4.0) / 2.0
		if d < FLANK_CLEAR / 2.0:
			errs.append("flank route %s: %s stands %.1f m from the centre line near (%.0f, %.0f) (needs %.1f m)" % (r["id"], oid, d, p[0], p[1], FLANK_CLEAR / 2.0))
	return errs, widths


def gate_coverage_r2(grid, W, m, entries, plan):
	"""As lanes_03.gate_coverage, but the discs are GATE_R: 48 m round an inner front pillbox (M passes 43 m from it), 40 m round a lane pillbox."""
	out = {"errors": [], "teams": {}, "bypass_routes": []}
	corridor = v2.mark_discs(grid, W["corridors"], bytearray(grid.nx * grid.nz))
	centre_src = [(0.0, z_at(W["lane_n"], 0.0)), (0.0, -z_at(W["lane_n"], 0.0)), (0.0, 0.0)]
	centre_src = [p for p in centre_src if not grid.blocked[grid.idx_of(p)]] or [(0.0, 20.0)]
	for team, tag in ((0, "w"), (1, "e")):
		pills = [e for e in entries if e["team"] == team]
		discs = bytearray(grid.nx * grid.nz)
		for e in pills:
			dc = v2.disc_cells(grid, [tuple(e["pos"])], GATE_R[e["kind"]])
			discs = bytearray(max(a, c) for a, c in zip(discs, dc))
		deps = [o for o in m["objectives"] if o["kind"] == "depot" and o["team"] == team]
		res = {}
		for label, extra in (("flank_open", discs), ("flank_blocked", bytearray(max(a, c) for a, c in zip(discs, corridor)))):
			seen = v2.flood(grid, centre_src, extra)
			res[label] = [{"depot": d["id"], "reachable": bool(seen[grid.idx_of(d["pos"])]) and not extra[grid.idx_of(d["pos"])]} for d in deps]
		out["teams"][tag] = res
		for r in res["flank_blocked"]:
			if r["reachable"]:
				out["errors"].append("gate coverage: %s is reachable from the centre with the front pillboxes' discs (48 m inner, 40 m lane) and the flank corridor blocked" % r["depot"])
		if not any(r["reachable"] for r in res["flank_open"]):
			out["teams"][tag]["note"] = "the flank track does not reach the depots either"
	for r in plan["routes"]:
		for tag, sgn in (("w", -1.0), ("e", 1.0)):
			team = 0 if tag == "w" else 1
			pills = [(tuple(e["pos"]), GATE_R[e["kind"]]) for e in entries if e["team"] == team]
			pts = sample(r["pts"], 2.0)
			deep = [p for p in pts if sgn * p[0] > L.BAND_X + 25.0]
			mid = [p for p in pts if sgn * p[0] < L.BAND_X - 40.0]
			if deep and mid and not any(math.hypot(p[0] - q[0], p[1] - q[1]) <= rr for p in pts for q, rr in pills):
				out["bypass_routes"].append({"route": r["id"], "kind": r["kind"], "team": team})
	for r in out["bypass_routes"]:
		if r["kind"] not in ("flank", "loop"):
			out["errors"].append("gate coverage: route %s gets into team %d's side without passing a front pillbox's disc" % (r["route"], r["team"]))
	return out


# --------------------------------------------------------------------------------------------------------------
# generate
# --------------------------------------------------------------------------------------------------------------
def village_entry_points(tag, info):
	"""Entries of a village: [{id, side, point, width_m}] from V's `entries(tag)` when it exists, else the placeholder (the entrances of the current layout)."""
	if hasattr(VL, "entries"):
		return [dict(e) for e in VL.entries(tag)]
	out = []
	for k, p in enumerate(info["entrances"]["lane"]):
		out.append({"id": "L%d" % (k + 1), "side": "lane", "point": list(p), "width_m": 14.0})
	for k, p in enumerate(([(-36.5, -168.0), (31.5, -168.0)] if tag == "n" else [(36.5, 168.0), (-31.5, 168.0)])):  # the flank openings of lanes_v2_track (exits at x -36.5 / 31.5)
		out.append({"id": "F%d" % (k + 1), "side": "flank", "point": list(p), "width_m": 10.0})
	return out


def nearest(pts, p):
	return min(pts, key=lambda t: (t[0] - p[0]) ** 2 + (t[1] - p[1]) ** 2)


def generate_r2(verbose=True):
	"""Returns (builder, map dict, plan dict, sidecar dict, numbers dict, errors)."""
	L.stage("start")
	b, W, _clearings = L.assemble(cells=False, villages=False, min_wall_area=60.0)
	L.stage("skeleton + flank tracks")
	cfg, lane_n, lane_s, pieces = W["cfg"], W["lane_n"], W["lane_s"], W["pieces"]
	# --- plan routes: the flank tracks and their loops (the road network is added below) -------------------------------------------------------
	flank_n = [tuple(p) for p in pieces["n_w"]["main"]] + [tuple(p) for p in pieces["n_e"]["main"][1:]]
	flank_s = [tuple(p) for p in pieces["s_e"]["main"]] + [tuple(p) for p in pieces["s_w"]["main"][1:]]
	plan = {"routes": [], "crossings": [], "openings": [], "notes": []}
	plan["routes"].append({"id": "flank_n", "name": "Flank track (sneak leg)", "kind": "flank", "pts": flank_n, "group": "flank", "clear": 3.0})
	plan["routes"].append({"id": "flank_s", "name": "Flank track (sneak leg)", "kind": "flank", "pts": flank_s, "group": "flank", "clear": 3.0})
	for key in sorted(pieces):
		for k, alt in enumerate(pieces[key]["alts"]):
			plan["routes"].append({"id": "flank_loop_%s_%d" % (key, k + 1), "name": "Flank track loop branch", "kind": "loop", "pts": [tuple(p) for p in alt],
				"group": "flank_loop", "clear": 3.0})
	W["corridors"] = [d for pc in pieces.values() for d in pc["corridor"]]
	roads, junctions = network()
	lp = lane_points()
	avoid = [(extend_to_lane(r["pts"], lp), r["width_m"] / 2.0 + 0.05) for r in roads.values() if r["kind"] in ("lane_entry", "north_south")]  # no mouth-cover rock in a lane join
	covers = L.mouth_cover(b, W, plan, avoid)
	L.nudge_routes(plan, v2.ClearField(b.result()["obstacles"], L.BOUNDS))  # the flank routes keep 3.6 m from the rocks the mouth cover added
	L.stage("mouth cover")
	look_main = road_main_look()
	links = {}
	with b.asym():
		if TOWN_ON:  # before the cover trees: they keep clear of its buildings
			town_plan = TW.build_plan(roads)
			town_info = TW.emit(b, town_plan, roads)
			b.town_info = town_info
		masses = cover_masses(b, roads)
		W["villages"] = {tag: VL.add_village(b, tag) for tag in ("n", "s")}
		# --- painted roads: every road ends in a swept fillet onto the road or lane it meets (curb returns, radius >= 20 m), no hard ends -------------------
		lanes_s = lane_polylines()
		tracks_s = [sample([tuple(q) for q in pc["main"]], 1.0) for pc in pieces.values()]  # the flank tracks (centre lines), for the village roads that join them
		for rid, r in sorted(roads.items()):
			pts = list(r["pts"])
			for end in (0, -1):  # an end that touches a lane runs on to the lane's centre line (the lane look wins over the road under it) and gets its two curb returns
				if min(math.hypot(pts[end][0] - c[0], pts[end][1] - c[1]) for c in lane_points()) < LANE_EDGE + 1.0:
					j = join_polys(lanes_s, pts, end)
					if j:
						C, d, tgt = j
						pts = pts + [C] if end == -1 else [C] + pts
						join_corners(b, "rm_%s_%s" % (rid, "a" if end == 0 else "b"), look_main, C, d, tgt, lanes_s, LANE_HALF, r["paint_m"] / 2.0, FILLET_R)
			paint(b, "rm_" + rid, look_main, pts, r["paint_m"])
		M_pts = sample(roads["cross_map"]["pts"], 1.0)
		for k, cid in enumerate(("crossing_w", "crossing_c", "crossing_e")):  # the three X junctions of the cross-map road: four curb returns each
			J = junctions[2 + k]
			c_pts = sample(roads[cid]["pts"], 1.0)
			a_t = tangent_at(M_pts, nearest_sample([M_pts], J)[1])
			c_t = tangent_at(c_pts, nearest_sample([c_pts], J)[1])
			corners(b, "rm_x%d" % (k + 1), look_main, J, a_t, roads["cross_map"]["paint_m"] / 2.0, c_t, roads[cid]["paint_m"] / 2.0, FILLET_R)
		# the flank tracks and their loop branches: continuous `road` decals (9 m, inside the >= 14 m clear corridor) along their centre lines, so the track reads as a track
		for r in plan["routes"]:
			if r["kind"] in ("flank", "loop"):
				paint(b, "rd_" + r["id"], "road", sample([tuple(q) for q in r["pts"]], 6.0), FLANK_PAINT, step=100.0, ext=3.0)
		# secondary roads: village lane links, village flank connectors (an opening in the flank wall: the exit of the track piece). They start 1 m inside V's 6.5 m `street`
		# stub past the entry and run on to the lane (or the track's centre line) with curb returns; the stretch of the track next to a flank link is painted too (a foot)
		flank_exits = [tuple(t["pos"]) for t in W["track_info"] if t["feature"] == "exit"]
		for tag, info in sorted(W["villages"].items()):
			for e in village_entry_points(tag, info):
				p = tuple(e["point"])
				dv = (math.sin(math.radians(e["dir_deg"])), -math.cos(math.radians(e["dir_deg"]))) if "dir_deg" in e else None
				lid = "link_%s_%s" % (tag, e["id"])
				if e["side"] == "lane":
					lane = lane_n if p[1] < 0 else lane_s
					lpts = sample(lane, 1.0)
					q = nearest(lpts, p)
					if dv:  # along the entry's own direction until the lane edge, else the nearest lane point
						for k in range(1, 90):
							t = (p[0] + dv[0] * k, p[1] + dv[1] * k)
							if min(math.hypot(t[0] - c[0], t[1] - c[1]) for c in lpts) <= LANE_EDGE:
								q = t
								break
					pts = [p, q]
					s0 = (p[0] + dv[0] * 5.5, p[1] + dv[1] * 5.5) if dv else p
					C = ray_hit(s0, _unit((q[0] - s0[0], q[1] - s0[1])), lanes_s)
					paint_pts = [s0, C or q]
					if C:
						d = _unit((C[0] - s0[0], C[1] - s0[1]))
						k2, i2, _ = nearest_sample(lanes_s, C)
						join_corners(b, "rd_%s_c" % lid, "road", C, d, (k2, i2), lanes_s, LANE_HALF, SECONDARY / 2.0, LINK_FILLET_R)
				else:
					q = nearest(flank_exits, p)
					pts = [p, ((p[0] + q[0]) / 2.0, (p[1] + q[1]) / 2.0), q]
					s0 = (p[0] + dv[0] * 5.5, p[1] + dv[1] * 5.5) if dv else p
					d = _unit((q[0] - s0[0], q[1] - s0[1]))
					paint_pts = [s0, q]
					k2, i2, _ = nearest_sample(tracks_s, q)
					tr = tracks_s[k2]
					t = tangent_at(tr, i2)
					foot = [tr[max(0, i2 - 6)], tr[i2], tr[min(len(tr) - 1, i2 + 6)]]  # 12 m of the track painted as a `road` foot (under the curb returns)
					paint(b, "rd_%s_foot" % lid, "road", foot, SECONDARY, step=6.0, ext=2.0)
					join_corners(b, "rd_%s_c" % lid, "road", tr[i2], d, (k2, i2), tracks_s, SECONDARY / 2.0, SECONDARY / 2.0, LINK_FILLET_R)
				links[lid] = {"pts": pts, "width_m": max(float(e["width_m"]), TWO_TIGERS), "kind": "link", "side": e["side"]}
				paint(b, "rd_" + lid, "road", paint_pts, SECONDARY, step=6.0, ext=2.0)
		if TOWN_ON:  # the cobbles go over the painted roads
			TW.emit_ground(b, roads)
		L.woods_decals(b)
	b.dressing = [dict(d) for tag in ("n", "s") for d in W["villages"][tag].get("dressing", [])] + (list(town_info["dressing"]) if TOWN_ON else [])  # view-only decorative props of both villages (top-level `dressing` key)
	L.stage("roads + masses + villages")
	brk = L.mark_breakables(b)
	m = b.result()
	for gid, g in sorted(b.forests.items()):
		g["trees"] = v2.fill_trees(g["polys"], L.rng_of("vtrees", gid))
	# plan routes of the roads (enemy-reachable points, the gate bypass check) and the openings (the mouths on the lanes, for the fairness count)
	for rid, r in sorted(roads.items()):
		plan["routes"].append({"id": "road_" + rid, "name": rid.replace("_", " "), "kind": "inner", "pts": [tuple(p) for p in r["pts"]], "group": "road", "clear": 4.0})
	for rid, r in sorted(links.items()):
		plan["routes"].append({"id": "road_" + rid, "name": rid, "kind": "inner", "pts": [tuple(p) for p in r["pts"]], "group": "road_link", "clear": 3.0})
	mouths = (("west_north_leg", "w", "n", True), ("west_south_leg", "w", "s", True), ("east_north_leg", "e", "n", True), ("east_south_leg", "e", "s", True),
		("crossing_w", "w", "n", False), ("crossing_w", "w", "s", False), ("crossing_e", "e", "n", False), ("crossing_e", "e", "s", False))
	for rid, half, lane, leg in mouths:
		pts = [tuple(p) for p in roads[rid]["pts"]]
		lane_end_first = (pts[0][1] < 0) == (lane == "n")  # which end of the polyline lies on this lane
		path = pts if lane_end_first else list(reversed(pts))
		plan["openings"].append({"id": "o_%s_%s_%s" % (half, lane, rid), "lane": lane, "half": half, "pos": path[0], "path": sample(path, 5.0)[:8], "clear": 4.0})
	finish_plan(plan)
	L.stage("plan")
	polys = obstacle_polys(m)
	grid = Grid(m)
	gates = {h: {"center": g["center"], "width_m": g["width_m"], "dir": (1.0, 0.0)} for h, g in GATES.items()}
	entries = L.front_entries(b, m, W, gates)
	errs = list(gm.run_checks(b))
	errs = [e for e in errs if not (e.startswith("overlap: ") and L._same_forest(b, e))]
	mv = L.numbers_view(m)
	errs += extra_checks(mv, plan, [])
	errs += L.front_checks(m, entries, polys)
	L.stage("run + plan + front checks")
	seen = v2.flood(grid, [tuple(next(o for o in m["objectives"] if o["id"] == "spawn_w")["pos"])])
	for o in m["objectives"]:
		if o["kind"] in ("depot", "spawn", "repair", "hq") and not seen[grid.idx_of(o["pos"])] and not grid.blocked[grid.idx_of(o["pos"])]:
			errs.append("objective %s is not reachable from the west spawn on the drive grid" % o["id"])
	cov = gate_coverage_r2(grid, W, m, entries, plan)
	errs += cov["errors"]
	# --- the road checks (corridor clearance, curve radius, junction discs, flank openings) ---------------------------------------------------
	e_rd, road_info = road_checks(m, roads, junctions, links)
	errs += e_rd
	e_fl, flank_w = flank_checks(m, plan)
	errs += e_fl
	boxes = [(bb, po) for _, po, bb in solid_all(m)]
	for lid, r in sorted(links.items()):
		if r["side"] == "flank":
			mid = r["pts"][1]
			c = v2.exact_clear(mid, boxes, L.BOUNDS)
			if c < (r["width_m"] + 4.0) / 2.0:
				errs.append("village link %s: only %.1f m free at the flank-wall opening (needs width + 4 m = %.0f m)" % (lid, 2 * c, r["width_m"] + 4.0))
	# the pockets stay free of everything that is not the village's own (islands, forest, rocks, trees, tank traps, flank wall pieces)
	if hasattr(VL, "pocket"):
		for tag in ("n", "s"):
			pk = [tuple(q) for q in VL.pocket(tag)["poly"]]
			for o in m["obstacles"]:
				if o["id"].startswith("vil_%s_" % tag) or o.get("terrain") == "water":
					continue
				po = gm.poly_of(o)
				if any(VL.inside(pk, q, 0.0) for q in po) or any(gm.pt_poly_dist(q, po) < 0.5 and VL.inside(pk, q, 0.0) for q in pk):
					errs.append("pocket %s: %s stands inside the village pocket" % (tag, o["id"]))
	L.stage("road checks")
	e_sc, cnt_sc = L.scenery_checks(m)
	mb = L.broken_state(m)
	if hasattr(VL, "checks"):  # V's module owns the village checks (strips, hull sweeps, gap rule, streets)
		errs += [e for e in e_sc if "vil_" not in e]
		errs += list(VL.checks(m))
		num_vl = {}
	else:
		errs += e_sc
		e_vl, num_vl = L.village_checks(m, mb, W)
		errs += e_vl
	L.stage("scenery + village checks")
	# --- numbers ----------------------------------------------------------------------------------------------------------------------------
	W["sights"] = {}
	field = v2.ClearField(m["obstacles"], L.BOUNDS)
	for r in plan["routes"]:
		if r["kind"] in ("flank", "loop"):
			Lr, pa, pb = L.route_sight(field, r["pts"], W)
			W["sights"][r["id"]] = {"len_m": round(Lr, 1), "from": [gm.r1(pa[0]), gm.r1(pa[1])], "to": [gm.r1(pb[0]), gm.r1(pb[1])], "kind": r["kind"]}
	open_res = L.largest_open(b, [r["pts"] for r in plan["routes"]])
	W["exits"] = [{"clearing": "exit", "track": t["key"], "pos": t["pos"], "purpose": "village gate"} for t in W["track_info"] if t["feature"] == "exit"]
	num = L.v2_numbers(b, m, plan, cfg, grid, entries, [], open_res, cov, [], [], W["sights"], W["track_info"])
	errs += num["fairness_errors"]
	if min(num["west"]["nearest_enemy_m"], num["east"]["nearest_enemy_m"]) < L.HEAL_MIN_ENEMY_M:
		errs.append("an enemy-reachable point is closer than %.0f m to a heal point" % L.HEAL_MIN_ENEMY_M)
	grid_b = Grid(mb)
	cov_b = gate_coverage_r2(grid_b, W, mb, entries, plan)
	errs += ["broken state: " + e for e in cov_b["errors"]]
	seen_b = v2.flood(grid_b, [tuple(next(o for o in mb["objectives"] if o["id"] == "spawn_w")["pos"])])
	for o in mb["objectives"]:
		if o["kind"] in ("depot", "spawn", "repair", "hq") and not seen_b[grid_b.idx_of(o["pos"])] and not grid_b.blocked[grid_b.idx_of(o["pos"])]:
			errs.append("broken state: objective %s is not reachable from the west spawn on the drive grid" % o["id"])
	num_b = L.v2_numbers(b, mb, plan, cfg, grid_b, entries, [], open_res, cov_b, [], [], W["sights"], W["track_info"])
	errs += ["broken state: " + e for e in num_b["fairness_errors"]]
	num["v2"]["breakable"] = dict(cnt_sc, farm_houses_solid=brk["farm_houses_solid"], broken_state_fairness=num_b["fairness"], broken_state_gate_coverage=cov_b["teams"])
	num["v2"]["villages"] = num_vl
	num["v2"]["roads"] = road_info
	num["v2"]["cover_masses"] = len(masses)
	L.stage("numbers + broken state")
	# --- drive routes for the sim harness ----------------------------------------------------------------------------------------------------
	def pts_out(pts, step=None):
		q = sample(pts, step) if step else list(pts)
		return [[gm.r1(x), gm.r1(z)] for x, z in q]
	drive = []
	for rid, r in sorted(roads.items()):
		drive.append({"id": rid, "kind": r["kind"], "points": pts_out(r["pts"], 10.0 if len(r["pts"]) > 2 else None), "width_m": r["width_m"]})
	for r in plan["routes"]:  # the flank tracks and their loop branches, driven with their measured clear width
		if r["kind"] in ("flank", "loop"):
			drive.append({"id": r["id"], "kind": r["kind"], "points": pts_out(r["pts"], 10.0), "width_m": flank_w[r["id"]]})
	mid_m = sample(roads["cross_map"]["pts"], 10.0)[1:-1]
	def from_point(pts, p):
		"""The polyline oriented so that it starts at the end nearer to `p`."""
		return list(pts) if math.hypot(pts[0][0] - p[0], pts[0][1] - p[1]) <= math.hypot(pts[-1][0] - p[0], pts[-1][1] - p[1]) else list(reversed(pts))
	for rid, a, c in (("wn_to_es", "west_north_leg", "east_south_leg"), ("ws_to_en", "west_south_leg", "east_north_leg")):
		pts = from_point(roads[a]["pts"], (MX, 0.0))[::-1] + mid_m + from_point(roads[c]["pts"], (MX, 0.0))  # lane -> west junction -> M -> east junction -> lane
		drive.append({"id": "cross_map_lane_to_lane_" + rid, "kind": "gate_to_gate", "points": pts_out(pts, 10.0), "width_m": CLEAR_LEG})
	for tag, info in sorted(W["villages"].items()):
		if info.get("drive_routes"):  # V's drive routes (id, kind, width_m, points)
			for r in info["drive_routes"]:
				drive.append({"id": "village_%s_%s" % (tag, r["id"]), "kind": "village", "points": pts_out([tuple(q) for q in r["points"]]), "width_m": r["width_m"]})
		else:
			for lname, line in sorted(info["lines"].items()):
				drive.append({"id": "village_%s_%s" % (tag, lname), "kind": "village", "points": pts_out(line), "width_m": 10.0})
		for lid, r in sorted(links.items()):
			if lid.startswith("link_%s_" % tag):
				drive.append({"id": "village_%s" % lid, "kind": "lane_entry" if r["side"] == "lane" else "village", "points": pts_out(r["pts"]), "width_m": r["width_m"]})
	m3 = L.live_map(b)  # round 3: forests, lone trees, walls and fences as the sim will read them
	e_r3, num_r3 = round3_checks(b, m3, roads)
	errs += e_r3
	num["v2"]["round3"] = num_r3
	b.final_map = m3
	mb3 = L.broken_state(m3)  # every breakable broken, the forests' trees too (the all-crushed stress state)
	grid_b3 = Grid(mb3)
	cov_b3 = gate_coverage_r2(grid_b3, W, mb3, entries, plan)
	errs += ["broken state (forests too): " + e for e in cov_b3["errors"]]
	seen_b3 = v2.flood(grid_b3, [tuple(next(o for o in mb3["objectives"] if o["id"] == "spawn_w")["pos"])])
	for o in mb3["objectives"]:
		if o["kind"] in ("depot", "spawn", "repair", "hq") and not seen_b3[grid_b3.idx_of(o["pos"])] and not grid_b3.blocked[grid_b3.idx_of(o["pos"])]:
			errs.append("broken state (forests too): objective %s is not reachable from the west spawn on the drive grid" % o["id"])
	num_b3 = L.v2_numbers(b, mb3, plan, cfg, grid_b3, entries, [], open_res, cov_b3, [], [], W["sights"], W["track_info"])
	errs += ["broken state (forests too): " + e for e in num_b3["fairness_errors"]]
	num["v2"]["breakable"]["all_trees_broken_fairness"] = num_b3["fairness"]
	num["v2"]["breakable"]["all_trees_broken_gate_coverage"] = cov_b3["teams"]
	if TOWN_ON:  # round 3: the town (routes through the square, checks, numbers)
		tr = TW.drive_routes(roads)
		boxes_t = solid_all(m)
		for r in tr:
			d_, p_, oid_ = corridor_clearance(boxes_t, [tuple(q) for q in r["points"]], r["width_m"] / 2.0, 1.0)
			if d_ < r["width_m"] / 2.0:
				errs.append("town route %s: %s stands %.1f m from the centre line near (%.0f, %.0f) (needs %.1f m)" % (r["id"], oid_, d_, p_[0], p_[1], r["width_m"] / 2.0))
		drive += tr
		e_tw, num_tw = TW.checks(m, town_info, roads)
		errs += e_tw
		num["v2"]["town"] = dict(num_tw, houses_solid=town_info["solid"], sheds=len(town_info["sheds"]), garden_trees=len(town_info["trees"]), routes=[r["id"] for r in tr])
		b.town_numbers = num["v2"]["town"]
	side = sidecar_r2(b, plan, W, masses, entries, gates, cov, roads, links, drive, junctions)
	if TOWN_ON:
		side["town"] = {"square": town_info["square"], "buildings": town_info["pieces"], "houses_breakable": town_info["houses"], "solid": town_info["solid"], "sheds": town_info["sheds"], "walls": town_info["walls"],
			"streets": {rid: {"road": rid, "from_to": [TW.COBBLE[rid][0], TW.COBBLE[rid][1]], "axis": TW.COBBLE[rid][2], "cobble_m": TW.COBBLE[rid][3]} for rid in sorted(TW.COBBLE)}, "extent": list(TW.TOWN_BOX)}
	return b, m, plan, side, num, errs


def round3_checks(b, m3, roads):
	"""Round-3 data checks on the converted map `m3` (individual trees): ids unique, everything inside the bounds, trunks keep clear of every other obstacle and of each
	other, of the lanes (the wave vehicles' paths: 8 m from the centre line) and of every road corridor (large trees are solid in the intact state), class / size / canopy
	rules, every group id has an outline. Returns (errors, numbers)."""
	errs, num = [], {}
	obs = m3["obstacles"]
	ids = [o["id"] for o in obs]
	if len(set(ids)) != len(ids):
		errs.append("round 3: duplicate obstacle ids (%d)" % (len(ids) - len(set(ids))))
	bx0, bz0, bx1, bz1 = L.BOUNDS[0][0], L.BOUNDS[0][1], L.BOUNDS[1][0], L.BOUNDS[1][1]
	trees = [o for o in obs if o.get("look") == "tree"]
	groups = {g["id"].split("_")[0] and g["id"] for g in m3.get("tree_groups", [])}
	cell = 8.0
	grid = {}
	for o in obs:
		if o.get("terrain") == "water" or o.get("look") == "tree":
			continue
		po = gm.poly_of(o)
		x0, z0, x1, z1 = gm.bbox(po)
		for cx in range(int((x0 - 2) // cell), int((x1 + 2) // cell) + 1):
			for cz in range(int((z0 - 2) // cell), int((z1 + 2) // cell) + 1):
				grid.setdefault((cx, cz), []).append((o["id"], po))
	tgrid = {}
	lanes = [[tuple(p) for p in ln["points"]] for ln in m3["lanes"]]
	lines = [(rid, r["pts"], r["width_m"] / 2.0) for rid, r in roads.items()]
	cnt = {"tree_small": 0, "tree_large": 0}
	bad = 0
	for o in trees:
		br = o["breakable"]
		cnt[br["crush"]] += 1
		x, z = o["center"]
		t = o["size"][0]
		if abs(t - (0.5 if br["crush"] == "tree_small" else 0.9)) > 1e-6:
			errs.append("round 3: %s trunk %.1f m does not fit its class %s" % (o["id"], t, br["crush"]))
		if br["canopy_m"] < t or br["canopy_m"] > 9.0:
			errs.append("round 3: %s canopy %.1f m out of range" % (o["id"], br["canopy_m"]))
		if not (bx0 + 1 <= x <= bx1 - 1 and bz0 + 1 <= z <= bz1 - 1):
			errs.append("round 3: tree %s stands outside / on the bounds" % o["id"])
		if br.get("group") and br["group"] not in groups and not any(g.startswith(br["group"]) for g in groups):
			errs.append("round 3: tree %s names the group %s without an outline" % (o["id"], br["group"]))
		for ob_ in m3.get("objectives", []):
			if ob_.get("radius_m") and math.hypot(x - ob_["pos"][0], z - ob_["pos"][1]) < float(ob_["radius_m"]) + br["canopy_m"] / 2.0 + 2.0 and br.get("group"):
				errs.append("round 3: the crown of %s reaches over the ring of %s (>= 2 m clear)" % (o["id"], ob_["id"]))
		po = gm.box_poly((x, z), o["size"], 0.0)
		for oid, pq in grid.get((int(x // cell), int(z // cell)), []):
			if gm.bbox_gap(po, pq) < 0.2 and gm.poly_dist(po, pq) < 0.2:
				bad += 1
				if bad < 12:
					errs.append("round 3: tree %s trunk is %.2f m from %s" % (o["id"], gm.poly_dist(po, pq), oid))
		tgrid.setdefault((int(x // 4.0), int(z // 4.0)), []).append((o["id"], x, z, t))
		if min(dist_to_pts((x, z), ln) for ln in lanes) < 8.0:
			errs.append("round 3: tree %s stands %.1f m from a lane centre line (wave paths keep >= 8 m)" % (o["id"], min(dist_to_pts((x, z), ln) for ln in lanes)))
		for rid, pts, half in lines:
			if abs(x) < 240 and dist_to_pts((x, z), pts) < half - 0.01:
				errs.append("round 3: tree %s stands inside the corridor of road %s" % (o["id"], rid))
				break
	for (cx, cz), lst in tgrid.items():
		for (i1, x1_, z1_, t1) in lst:
			for dx in (-1, 0, 1):
				for dz in (-1, 0, 1):
					for (i2, x2_, z2_, t2) in tgrid.get((cx + dx, cz + dz), []):
						if i1 < i2 and max(abs(x1_ - x2_), abs(z1_ - z2_)) < (t1 + t2) / 2.0 + 0.3:
							errs.append("round 3: trunks of %s and %s are %.2f m apart" % (i1, i2, max(abs(x1_ - x2_), abs(z1_ - z2_)) - (t1 + t2) / 2.0))
	num["trees"] = cnt
	num["tree_groups"] = len(m3.get("tree_groups", []))
	num["backdrop_forests"] = len(m3.get("backdrop_forests", []))
	num["obstacles"] = len(obs)
	for o in obs:
		cr = o.get("breakable", {}).get("crush")
		if cr:
			num.setdefault("crush", {}).setdefault(cr, 0)
			num["crush"][cr] += 1
	return errs, num


def sidecar_r2(b, plan, W, masses, entries, gates, cov, roads, links, drive, junctions):
	out = json.loads(json.dumps(plan_json(plan)))
	out["forest_blocks"] = [{"id": gid, "parts": g["parts"], "trees": [[p[0], p[1]] for p in g["trees"]], "look_proposed": "forest"} for gid, g in sorted(b.forests.items())]
	out["front_line"] = entries
	out["clearings"] = []
	out["gate_coverage"] = {"teams": cov["teams"], "bypass_routes": cov["bypass_routes"]}
	out["gates"] = {h: {"center": [g["center"][0], g["center"][1]], "width_m": g["width_m"]} for h, g in gates.items()}
	pcs = W["pieces"]
	out["flank_track"] = {"features": W["track_info"], "exits": W["exits"], "sight_lines": W["sights"],
		"stations": {k: [[gm.r1(pc["R"][i][0]), gm.r1(pc["R"][i][1]), gm.r1(pc["h_in"][i] + pc["h_out"][i])] for i in range(0, len(pc["R"]), 2)] for k, pc in pcs.items()},
		"corridor": {k: [[gm.r1(x), gm.r1(z), gm.r1(r)] for x, z, r in pc["corridor"]] for k, pc in pcs.items()}}
	out["corner_blocks"] = {k: [gid for gid in sorted(b.forests) if gid == "forest_corner_" + k] for k in sorted(pcs)}
	out["roads"] = {rid: {"class": r["class"], "kind": r["kind"], "points": [[gm.r1(x), gm.r1(z)] for x, z in sample(r["pts"], 6.0)], "clear_width_m": r["width_m"], "paint_m": r["paint_m"]}
		for rid, r in sorted(roads.items())}
	out["road_links"] = {rid: {"points": [[gm.r1(x), gm.r1(z)] for x, z in r["pts"]], "width_m": r["width_m"], "side": r["side"]} for rid, r in sorted(links.items())}
	out["junctions"] = [[x, z, JUNCTION_R] for x, z in junctions]
	out["cover_masses"] = masses
	out["drive_routes"] = drive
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
			entry["houses"].append({"id": hid, "look": o["look"], "center": o["center"], "size": o["size"], "heading_deg": o["heading_deg"], "remnant": o["breakable"]["remnant"]})
		vill[tag] = entry
	out["villages"] = vill
	out["notes"] = []
	out["box_notes"] = [
		"Round 2 (David 2026-12-14): one broad cross-map road along z = 0 (clear corridor 32 m), three straight north-south crossings (x -72, 0, 72; 28 m), big junction pads, a few big rounded cover masses between the corridors, two village pockets; no island web, outcrops, hulks, clearings or scattered lone trees any more.",
		"The inner front pillboxes cover the cross-map road (43 m away, gun range 50 m): their gate-coverage discs are 48 m; the lane pillboxes keep 40 m. The band's centre island is gone."]
	return out


def main():
	import argparse
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--out", default=str(REPO / "out" / "lanes_03"))
	ap.add_argument("--force", action="store_true")
	ap.add_argument("--no-town", action="store_true", help="the round-2 centre without the town (the trees-only file)")
	a = ap.parse_args()
	global TOWN_ON
	TOWN_ON = not a.no_town
	b, m, plan, side, num, errs = generate_r2()
	print(L.format_numbers(L.ID, num))
	if errs:
		print("CHECK FAILED (%d problems):" % len(errs))
		for e in errs[:80]:
			print("   - " + e)
		if not a.force:
			sys.exit(1)
	out = Path(a.out)
	out.mkdir(parents=True, exist_ok=True)
	(out / (L.ID + ".json")).write_text(gm.serialise(b.final_map), encoding="utf-8")  # the live dialect (round 3: individual trees)
	(out / (L.ID + ".plan.json")).write_text(json.dumps(side, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
	(out / ("numbers_" + L.ID + ".json")).write_text(json.dumps(num, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
	print("wrote", out)


if __name__ == "__main__":
	main()
