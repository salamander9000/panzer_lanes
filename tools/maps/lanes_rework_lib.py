"""Shared helpers for the lanes_02 rework candidates (ADR 0055): geometry, builder with asymmetric items, common
skeleton (HQ, heal point, bunkers, depots), checks, a drive grid (crossing times, reach), fairness, numbers, plan JSON.

Own work, Python 3 stdlib only. Used by gen_lanes_rework.py; imports the builder, the checks and the serialiser of
gen_maps.py (which stays untouched).
"""

import heapq
import json
import math
import random
import re
import sys
from collections import deque
from contextlib import contextmanager
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
from gen_maps import MapBuilder, r1  # noqa: E402

MEDIUM_MS, HEAVY_MS = 10.0, 6.5
STRUCT_LOOKS = {"hq", "depot", "bunker", "pillbox"}


# --------------------------------------------------------------------------------------------------------------
# polyline helpers (lanes and routes are x-monotone where they are used as functions of x)
# --------------------------------------------------------------------------------------------------------------
def zflip(pts):
	return [(x, -z) for x, z in pts]


def pmirror(pts):
	"""Point mirror, order reversed (the east half of a route authored in the west)."""
	return [(-x, -z) for x, z in reversed(pts)]


def plen(pts):
	return sum(math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(len(pts) - 1))


def z_at(pts, x):
	"""z of an x-monotone polyline at x (clamped to the end points)."""
	if x <= pts[0][0]:
		return pts[0][1]
	for i in range(len(pts) - 1):
		a, b = pts[i], pts[i + 1]
		if a[0] <= x <= b[0]:
			t = 0.0 if b[0] == a[0] else (x - a[0]) / (b[0] - a[0])
			return a[1] + (b[1] - a[1]) * t
	return pts[-1][1]


def normal_at(pts, x, win=12.0):
	"""Unit normal (-tz, tx) of the polyline at x (tangent averaged over +-win m). East-going: +z (south)."""
	x0, x1 = x - win, x + win
	a, b = (x0, z_at(pts, x0)), (x1, z_at(pts, x1))
	tx, tz = b[0] - a[0], b[1] - a[1]
	ln = math.hypot(tx, tz)
	return (-tz / ln, tx / ln)


def tangent_heading(pts, x, win=12.0):
	"""Box heading (deg, clockwise from north) of the polyline direction at x."""
	x0, x1 = x - win, x + win
	return math.degrees(math.atan2(x1 - x0, -(z_at(pts, x1) - z_at(pts, x0))))


def off(pts, x, d):
	"""Point at lateral offset d (m, along the normal (-tz, tx)) from the polyline at x."""
	n = normal_at(pts, x)
	return (x + n[0] * d, z_at(pts, x) + n[1] * d)


def sample(pts, step=1.0):
	out = [pts[0]]
	for i in range(len(pts) - 1):
		a, b = pts[i], pts[i + 1]
		ln = math.hypot(b[0] - a[0], b[1] - a[1])
		k = max(1, int(math.ceil(ln / step)))
		for j in range(1, k + 1):
			out.append((a[0] + (b[0] - a[0]) * j / k, a[1] + (b[1] - a[1]) * j / k))
	return out


def arc_at(pts, p):
	"""Arc length along pts of the point nearest to p."""
	best, best_s, s = 1e18, 0.0, 0.0
	for i in range(len(pts) - 1):
		a, b = pts[i], pts[i + 1]
		dx, dz = b[0] - a[0], b[1] - a[1]
		seg = math.hypot(dx, dz)
		t = 0.0 if seg == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (seg * seg)))
		q = (a[0] + dx * t, a[1] + dz * t)
		d = math.hypot(p[0] - q[0], p[1] - q[1])
		if d < best:
			best, best_s = d, s + seg * t
		s += seg
	return best_s


def arc_at_x(pts, x):
	s = 0.0
	for i in range(len(pts) - 1):
		a, b = pts[i], pts[i + 1]
		seg = math.hypot(b[0] - a[0], b[1] - a[1])
		if a[0] <= x <= b[0]:
			return s + seg * (0.0 if b[0] == a[0] else (x - a[0]) / (b[0] - a[0]))
		s += seg
	return s


def dist_to_pts(p, pts):
	if len(pts) == 1:
		return math.hypot(p[0] - pts[0][0], p[1] - pts[0][1])
	return min(gm.pt_seg_dist(p, pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def fl(s, z):
	"""North-authored z -> side s (-1 north: unchanged, +1 south: flipped)."""
	return z if s < 0 else -z


def fp(s, pts):
	return [(x, fl(s, z)) for x, z in pts]


# --------------------------------------------------------------------------------------------------------------
# shapes
# --------------------------------------------------------------------------------------------------------------
def band(b, prefix, f_a, f_b, x0, x1, look="rock", height_m=12.0, terrain="cliff", step=22.0, height="high"):
	"""Strip of convex quads between z = f_a(x) and z = f_b(x), x0..x1, pieces at most `step` wide (shared edges are
	exact, so the pieces touch without overlapping). Returns the number of pieces."""
	n = max(1, int(math.ceil((x1 - x0) / step)))
	xs = [x0 + (x1 - x0) * i / n for i in range(n + 1)]
	for i in range(n):
		pts = [(xs[i], f_a(xs[i])), (xs[i + 1], f_a(xs[i + 1])), (xs[i + 1], f_b(xs[i + 1])), (xs[i], f_b(xs[i]))]
		b.poly("%s_%02d" % (prefix, i + 1), look, pts, height, height_m, terrain=terrain if terrain else None)
	return n


def arc_wall(b, prefix, cx, cz, r_in, r_out, a0, a1, step=20.0, height_m=12.0):
	"""Ring segment of convex trapezoids (a cliff horseshoe); angles in degrees, x = cos, z = sin."""
	n = max(1, int(round((a1 - a0) / step)))
	for i in range(n):
		t0 = math.radians(a0 + (a1 - a0) * i / n)
		t1 = math.radians(a0 + (a1 - a0) * (i + 1) / n)
		pts = [(cx + r_in * math.cos(t0), cz + r_in * math.sin(t0)), (cx + r_in * math.cos(t1), cz + r_in * math.sin(t1)),
			(cx + r_out * math.cos(t1), cz + r_out * math.sin(t1)), (cx + r_out * math.cos(t0), cz + r_out * math.sin(t0))]
		b.poly("%s_%02d" % (prefix, i + 1), "rock", pts, "high", height_m, terrain="cliff")


def island_pts(cx, cz, rx, rz, rot_deg, n=7, phase=0.0):
	"""Convex irregular polygon: n vertices on an ellipse at unevenly spaced angles, rotated."""
	rot = math.radians(rot_deg)
	pts = []
	for k in range(n):
		a = 2.0 * math.pi * (k + 0.28 * math.sin(1.9 * k + phase)) / n
		x, z = rx * math.cos(a), rz * math.sin(a)
		pts.append((cx + x * math.cos(rot) - z * math.sin(rot), cz + x * math.sin(rot) + z * math.cos(rot)))
	return pts


def island(b, oid, cx, cz, rx, rz, rot, n=7, height_m=12.0, look="rock", terrain="cliff"):
	b.poly(oid, look, island_pts(cx, cz, rx, rz, rot, n, phase=(sum(ord(c) for c in oid) % 7)), "high", height_m,
		terrain=terrain)


def clip_halfplane(poly, nx, nz, c, keep_ge=False):
	"""Convex polygon clipped to {p: dot(p, n) <= c} (or >= c with keep_ge); Sutherland-Hodgman."""
	def val(p):
		v = p[0] * nx + p[1] * nz - c
		return -v if keep_ge else v

	out = []
	for i in range(len(poly)):
		a, b = poly[i], poly[(i + 1) % len(poly)]
		va, vb = val(a), val(b)
		if va <= 0:
			out.append(a)
		if (va < 0 < vb) or (vb < 0 < va):
			t = va / (va - vb)
			out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
	return out


def tidy_poly(poly, min_edge=1.5, min_turn=1e-3):
	"""Round to 0.1 m (the JSON precision), drop repeated and nearly collinear vertices; [] when nothing sensible is left."""
	pts = []
	for p in poly:
		q = (r1(p[0]), r1(p[1]))
		if not pts or math.hypot(q[0] - pts[-1][0], q[1] - pts[-1][1]) >= min_edge:
			pts.append(q)
	while len(pts) > 1 and math.hypot(pts[0][0] - pts[-1][0], pts[0][1] - pts[-1][1]) < min_edge:
		pts.pop()
	changed = True
	while changed and len(pts) >= 3:
		changed = False
		for i in range(len(pts)):
			a, b, c = pts[i - 1], pts[i], pts[(i + 1) % len(pts)]
			cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
			la, lc = math.hypot(b[0] - a[0], b[1] - a[1]), math.hypot(c[0] - b[0], c[1] - b[1])
			if abs(cr) < min_turn * la * lc:
				pts.pop(i)
				changed = True
				break
	return pts if len(pts) >= 3 else []


def noisy_blob(sid, sx, sz, rx, rz, rot, n=40, amp=0.2, jitter=0.03):
	"""Convex irregular blob: the intersection of `n` half-planes tangent to the ellipse (rx, rz, rotated by rot degrees)
	at unevenly spaced angles, each pushed in or out by a seeded radial factor 1 + amp x (a few low harmonics) + jitter,
	so the radius varies by about +-amp and the outline has many unequal facets. Convex by construction (a half-plane
	whose noise puts it behind its neighbours simply drops out). Seeded by the id (byte-stable)."""
	rng = random.Random("blob:" + sid)
	rr = math.radians(rot)
	ph = [rng.uniform(0.0, 2.0 * math.pi) for _ in range(3)]
	k2, k3 = rng.uniform(0.45, 0.7), rng.uniform(0.15, 0.3)
	poly = [(sx + 3.0 * max(rx, rz) * ux, sz + 3.0 * max(rx, rz) * uz) for ux, uz in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
	for k in range(n):
		a = 2.0 * math.pi * (k + rng.uniform(-0.35, 0.35)) / n
		f = 1.0 + amp * (0.35 * math.cos(a + ph[0]) + k2 * math.cos(2.0 * a + ph[1]) + k3 * math.cos(3.0 * a + ph[2]))
		f += rng.uniform(-jitter, jitter)
		h = math.hypot(rx * math.cos(a), rz * math.sin(a)) * f
		nx, nz = math.cos(a + rr), math.sin(a + rr)
		poly = clip_halfplane(poly, nx, nz, nx * sx + nz * sz + h)
	return poly


def strictify(poly):
	"""Round to 0.1 m and drop every vertex whose turn is collinear (|cross| < 1e-6) or goes against the polygon's winding, so the
	data validator's exact convexity test (no tolerance) passes."""
	pts = [(r1(p[0]), r1(p[1])) for p in poly]
	changed = True
	while changed and len(pts) >= 3:
		changed = False
		area = sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))
		for i in range(len(pts)):
			a, b, c = pts[i - 1], pts[i], pts[(i + 1) % len(pts)]
			cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
			if abs(cr) < 1e-6 or cr * area < 0:
				pts.pop(i)
				changed = True
				break
	return pts if len(pts) >= 3 else []


def clip_bulge(poly, nx, nz, c, rng, keep_ge=False, radius=(40.0, 80.0), angles=((4.0, 7.0), (9.0, 13.0), (15.0, 21.0))):
	"""Like clip_halfplane for {p: dot(p, n) <= c}, but the cut face is a shallow arc: besides the line itself the polygon is
	clipped by tangents of a circle (radius from `radius`, seeded) that touches the line from inside at the polygon's
	nearest vertex, at +-angles (deg, ranges per ring). The result stays inside the half-plane (a gap shifted by the
	cut stays at least as wide), has up to 2 x len(angles) more vertices, and is still convex."""
	if keep_ge:
		nx, nz, c = -nx, -nz, -c
	if not poly:
		return poly
	top = max(poly, key=lambda p: p[0] * nx + p[1] * nz)
	if top[0] * nx + top[1] * nz <= c:
		return poly
	over = top[0] * nx + top[1] * nz - c
	ax, az = top[0] - nx * over, top[1] - nz * over
	r = rng.uniform(*radius)
	cx, cz = ax - nx * r, az - nz * r
	poly = clip_halfplane(poly, nx, nz, c)
	for lo, hi in angles:
		for sign in (-1.0, 1.0):
			d = math.radians(sign * rng.uniform(lo, hi))
			mx, mz = nx * math.cos(d) - nz * math.sin(d), nx * math.sin(d) + nz * math.cos(d)
			poly = clip_halfplane(poly, mx, mz, mx * cx + mz * cz + r)
			if not poly:
				return poly
	return poly


def densify(poly, target, rng, bulge=0.4, min_edge=6.0):
	"""Insert vertices into the longest edges until the polygon has `target` of them: each new vertex sits near the middle
	of the edge, pushed out by at most `bulge` m (less when that would break convexity), so the outline gets more, unequal
	facets (the cliff mesh moves every vertex). Stays convex; the result is rounded to 0.1 m like the JSON."""
	poly = list(poly)
	skip = set()
	while len(poly) < target:
		edges = sorted(((math.hypot(poly[(i + 1) % len(poly)][0] - poly[i][0], poly[(i + 1) % len(poly)][1] - poly[i][1]), i)
			for i in range(len(poly)) if (poly[i], poly[(i + 1) % len(poly)]) not in skip), reverse=True)
		if not edges or edges[0][0] < min_edge:
			break
		ln, i = edges[0]
		a, b = poly[i], poly[(i + 1) % len(poly)]
		t = rng.uniform(0.38, 0.62)
		cx, cz = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
		ox, oz = -(b[1] - a[1]) / ln, (b[0] - a[0]) / ln  # one of the two normals: pick the outward one
		mx = sum(p[0] for p in poly) / len(poly)
		mz = sum(p[1] for p in poly) / len(poly)
		if (cx - mx) * ox + (cz - mz) * oz < 0:
			ox, oz = -ox, -oz
		d = min(bulge, 0.05 * ln) * rng.uniform(0.5, 1.0)
		for _ in range(5):
			new = poly[:i + 1] + [(round(cx + ox * d, 1), round(cz + oz * d, 1))] + poly[i + 1:]
			if gm.is_convex(new):
				poly = new
				break
			d *= 0.5
		else:
			skip.add((a, b))
	return poly


def cell_islands(sites, blockers, lane_lines, gap=20.0, lane_off=15.0, n=10, noise=0.0):
	"""Island chain by cells: every site (id, x, z, rx, rz, rot) grows an irregular n-gon (ellipse of radii rx, rz, rotated)
	that is clipped by the bisector to every other site, shifted by gap / 2 (so two neighbours end `gap` m apart), by the
	disc round every blocker (x, z, r, gap_m: kept `gap_m` clear of that disc) and by the tangent to every lane polyline
	at its nearest point (kept `lane_off` m from the lane centre line). Convex by construction. With `noise` > 0 the n-gon
	is a `noisy_blob` of `n` facets and radial noise `noise` instead (seeded by the site id). Returns {id: points}."""
	out = {}
	for sid, sx, sz, rx, rz, rot in sites:
		rr = math.radians(rot)
		phase = sum(ord(ch) for ch in sid) % 7
		poly = []
		if noise > 0.0:
			poly = noisy_blob(sid, sx, sz, rx, rz, rot, n, noise)
		else:
			for k in range(n):
				a = 2.0 * math.pi * (k + 0.22 * math.sin(1.9 * k + phase)) / n
				x, z = rx * math.cos(a), rz * math.sin(a)
				poly.append((sx + x * math.cos(rr) - z * math.sin(rr), sz + x * math.sin(rr) + z * math.cos(rr)))
		reach = max(rx, rz)
		frng = random.Random("facet:" + sid)

		def clip(poly, nx, nz, c, keep_ge=False):
			if noise > 0.0:
				return clip_bulge(poly, nx, nz, c, frng, keep_ge)
			return clip_halfplane(poly, nx, nz, c, keep_ge)

		for oid, ox, oz, orx, orz, _ in sites:
			if oid == sid:
				continue
			d = math.hypot(ox - sx, oz - sz)
			if d > reach + max(orx, orz) + gap + 2.0:
				continue
			poly = clip(poly, (ox - sx) / d, (oz - sz) / d, ((ox - sx) * sx + (oz - sz) * sz) / d + d / 2.0 - gap / 2.0)
		for bx, bz, br, bgap in blockers:
			d = math.hypot(bx - sx, bz - sz)
			if d > reach + br + bgap + 2.0:
				continue
			poly = clip(poly, (bx - sx) / d, (bz - sz) / d, ((bx - sx) * sx + (bz - sz) * sz) / d + d - br - bgap)
		for lane in lane_lines:
			for i in range(len(lane) - 1):
				a, bb = lane[i], lane[i + 1]
				dx, dz = bb[0] - a[0], bb[1] - a[1]
				seg2 = dx * dx + dz * dz
				t = max(0.0, min(1.0, ((sx - a[0]) * dx + (sz - a[1]) * dz) / seg2))
				px, pz = a[0] + dx * t, a[1] + dz * t
				d = math.hypot(sx - px, sz - pz)
				if d > reach + lane_off + 2.0 or d < 1e-6:
					continue
				nx, nz = (sx - px) / d, (sz - pz) / d
				poly = clip(poly, nx, nz, nx * px + nz * pz + lane_off, keep_ge=True)
		poly = tidy_poly(poly)
		if noise > 0.0 and poly:
			poly = densify(poly, random.Random("dens:" + sid).randint(25, 31), random.Random("dens2:" + sid), min_edge=3.5)
			poly = strictify(poly)
		out[sid] = poly
	return out


def grove(b, prefix, pred, x0, x1, z0, z1, excl=(), spacing=11.0):
	"""Hex lattice of trees (as MapBuilder.wood) kept where pred(x, z) holds and no exclusion polyline
	(pts, radius) is closer than its radius to the lattice point."""
	n = 0
	dz = spacing * 0.866
	j = 0
	z = z0
	while z <= z1:
		x = x0 + (spacing / 2.0 if j % 2 else 0.0)
		while x <= x1:
			jx, jz, jh = b.rng.uniform(-0.8, 0.8), b.rng.uniform(-0.8, 0.8), b.rng.uniform(0, 90)
			if pred(x, z) and not any(dist_to_pts((x, z), pts) < r for pts, r in excl):
				if b.tree("%s_%03d" % (prefix, n + 1), x + jx, z + jz, jh):
					n += 1
			x += spacing
		z += dz
		j += 1
	return n


# --------------------------------------------------------------------------------------------------------------
# builder with asymmetric items
# --------------------------------------------------------------------------------------------------------------
class RBuilder(MapBuilder):
	"""MapBuilder where items authored inside `with b.asym():` are NOT mirrored: both halves are authored, their ids
	are remembered so the point-symmetry errors of run_checks can be filtered for exactly those ids."""

	def __init__(self, *a, **k):
		super().__init__(*a, **k)
		self.asym_ids = set()
		self._asym = False

	@contextmanager
	def asym(self):
		self._asym = True
		try:
			yield self
		finally:
			self._asym = False

	def _add(self, cat, d, owner, tree, mirror):
		if self._asym:
			mirror = False
			self.asym_ids.add(d["id"])
		super()._add(cat, d, owner, tree, mirror)


def run_all_checks(b, extra=()):
	"""run_checks (it skips the point-symmetry check of the builder's asymmetric ids, only that check) plus the extra
	errors."""
	return gm.run_checks(b) + list(extra)


# --------------------------------------------------------------------------------------------------------------
# common skeleton (point-symmetric): HQ, spawn, bunkers, heal point + horseshoe, depots, starts
# --------------------------------------------------------------------------------------------------------------
class Cfg:
	def __init__(self, hqx, lane_n, depot_x, bunker_dx=52.0, heal_dz=-27.0):
		self.hqx = hqx
		self.spawn_x = hqx + 15
		self.heal = (hqx - 50.0, heal_dz)  # 50 m behind the HQ, offset ~27 m to one side (west team toward -z)
		self.bunker_x = hqx + bunker_dx
		self.lane_n = lane_n
		self.lane_s = [(-x, -z) for x, z in reversed(lane_n)]
		self.depot_x = depot_x


def add_lanes(b, cfg):
	b.lane("lane_north", "North lane", cfg.lane_n)
	b.lane("lane_south", "South lane", cfg.lane_s)


def lane_of(cfg, s):
	"""Lane polyline of the west half on side s (-1 north, +1 south) as a function of x."""
	return cfg.lane_n if s < 0 else zflip(cfg.lane_n)


def add_hq_heal(b, cfg, heal_wall=None):
	"""HQ, spawn, bunkers, heal point and its cliff horseshoe (`arc_wall` ring, or `heal_wall(b, cfg, hx, hz, toward_deg)`
	when given: it must add the mirrored items `heal_cliff_w_*`), starts."""
	hqx = cfg.hqx
	b.box("hq_w", "hq", hqx - 6, 0, 12, 12, 0, "high", 8.0, owner="hq_w")
	b.objective("hq_w", "hq", 0, hqx, 0, 26, "HQ")
	b.objective("spawn_w", "spawn", 0, cfg.spawn_x, 0, 8, "Spawn")
	for tag, z in (("n", -18), ("s", 18)):
		b.box("bunker_hq_w_" + tag, "bunker", cfg.bunker_x, z, 6, 6, 0, "high", 2.5, owner="bunker_hq_w_" + tag)
		b.objective("bunker_hq_w_" + tag, "bunker", 0, cfg.bunker_x, z, 6, "AT bunker")
	# heal point behind the HQ, offset to one side (Battleships repair bay), in a cliff horseshoe open toward the HQ
	hx, hz = cfg.heal
	b.objective("heal_w", "repair", 0, hx, hz, 20, "Heal point")
	toward = math.degrees(math.atan2(0.0 - hz, hqx - hx))
	if heal_wall is None:
		arc_wall(b, "heal_cliff_w", hx, hz, 25.0, 33.0, toward + 55.0, toward + 305.0)
	else:
		heal_wall(b, cfg, hx, hz, toward)
	sx = cfg.spawn_x
	places = ((sx, 0), (sx, -9), (sx, 9), (sx + 9, -5), (sx + 9, 5))
	for x, z in places:
		b.start("hq", 0, x, z, 90)
	for x, z in places:
		b.start("hq", 1, -x, -z, 270)
	n = cfg.lane_n
	b.start("free_roam", 0, -100, z_at(n, -100), 90)
	b.start("free_roam", 1, -cfg.spawn_x, 0, 270)
	b.start("mid_duel", 0, -35, z_at(n, -35), 90)
	b.start("mid_duel", 1, 35, z_at(n, 35), 270)
	b.free_starts.update(("free_roam", "mid_duel"))


def add_depot(b, cfg, tag, s, label, off_bld=13.0, off_pill=36.0):
	"""Depot on the lane of side s at cfg.depot_x; building and pillbox on the outer side, aligned to the lane."""
	pts = lane_of(cfg, s)
	x = cfg.depot_x
	z = z_at(pts, x)
	did = "depot_w_" + tag
	b.objective(did, "depot", 0, x, z, 22, label)
	n = normal_at(pts, x)
	hd = tangent_heading(pts, x)
	b.box("bld_" + did, "depot", x + s * n[0] * off_bld, z + s * n[1] * off_bld, 6, 6, hd, "high", 4.0, owner=did)
	px, pz = x + s * n[0] * off_pill, z + s * n[1] * off_pill
	b.box("pillbox_w_" + tag, "pillbox", px, pz, 6, 6, hd, "high", 2.5, owner="pillbox_w_" + tag)
	b.objective("pillbox_w_" + tag, "bunker", 0, px, pz, 6, "Pillbox")


def house(b, oid, x, z, w, d, h, height_m=5.0, look="house"):
	b.box(oid, look, x, z, w, d, h, "high", height_m)


# --------------------------------------------------------------------------------------------------------------
# tree and opening helpers shared by the builders
# --------------------------------------------------------------------------------------------------------------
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
# checks beyond run_checks
# --------------------------------------------------------------------------------------------------------------
def obstacle_polys(m):
	return [(o, gm.poly_of(o)) for o in m["obstacles"]]


def clearance(p, polys, limit):
	"""Smallest distance from p to any obstacle polygon (early out above `limit`); remembers the id."""
	best = 1e9
	for o, po in polys:
		x0, z0, x1, z1 = gm.bbox(po)
		if p[0] < x0 - limit or p[0] > x1 + limit or p[1] < z0 - limit or p[1] > z1 + limit:
			continue
		d = gm.pt_poly_dist(p, po)
		if d < best:
			best = d
			clearance.last = o["id"]
	return best


def all_paths(plan):
	out = []
	for r in plan["routes"]:
		out.append((r["id"], r["pts"], r.get("clear", 7.0)))
	for o in plan.get("openings", []):
		out.append(("opening " + o["id"], o["path"], o.get("clear", 8.8)))
	for c in plan["crossings"]:
		if c.get("path"):
			out.append(("crossing %d %s" % (c["n"], c["label"]), c["path"], c.get("clear", 7.0)))
	return out


def extra_checks(m, plan, min_gap_prefixes=()):
	errs = []
	polys = obstacle_polys(m)
	by_id = {o["id"]: po for o, po in polys}
	objs = {o["id"]: o for o in m["objectives"]}
	for ob in m["objectives"]:
		if ob["id"].startswith("bunker_hq_"):
			for o, po in polys:
				if o["id"] == ob["id"]:
					continue
				d = gm.pt_poly_dist(tuple(ob["pos"]), po)
				if d < 30.0:
					errs.append("bunker %s: %s only %.1f m away (open ground needs >= 30)" % (ob["id"], o["id"], d))
			for dp in m["objectives"]:
				if dp["kind"] == "depot":
					dd = math.hypot(dp["pos"][0] - ob["pos"][0], dp["pos"][1] - ob["pos"][1])
					if dd <= 60.0:
						errs.append("bunker %s is %.1f m from %s (> 60 needed)" % (ob["id"], dd, dp["id"]))
		if ob["id"].startswith("depot_"):
			pb = objs.get("pillbox_" + ob["id"][len("depot_"):])
			if pb is None:
				errs.append("depot %s has no pillbox" % ob["id"])
				continue
			d = math.hypot(pb["pos"][0] - ob["pos"][0], pb["pos"][1] - ob["pos"][1])
			if not 30.0 <= d <= 40.0:
				errs.append("pillbox of %s is %.1f m away (30-40)" % (ob["id"], d))
	b0, b1 = m["bounds"]["min"], m["bounds"]["max"]
	for hid in ("heal_w", "heal_e"):
		h = objs[hid]
		edge = min(h["pos"][0] - h["radius_m"] - b0[0], b1[0] - h["pos"][0] - h["radius_m"],
			h["pos"][1] - h["radius_m"] - b0[1], b1[1] - h["pos"][1] - h["radius_m"])
		if edge < 5.0:
			errs.append("%s ring is only %.1f m inside the bounds" % (hid, edge))
	for hq in ("hq_w", "hq_e"):
		for o, po in polys:
			if o["id"] in ("hq_w", "hq_e"):
				continue
			if gm.bbox_gap(by_id[hq], po) < 14.0 and gm.poly_dist(by_id[hq], po) < 14.0:
				errs.append("%s is only %.1f m from the %s box (passage >= 14)" % (o["id"], gm.poly_dist(by_id[hq], po), hq))
	for name, pts, need in all_paths(plan):
		worst = 1e9
		for p in sample(pts, 1.0):
			worst = min(worst, clearance(p, polys, need + 1.0))
			if worst < need - 1e-6:
				errs.append("route %s: %s only %.1f m from the centre line near (%.0f, %.0f) (need >= %.1f)" % (
					name, getattr(clearance, "last", "?"), worst, p[0], p[1], need))
				break
	errs += flank_checks(m, plan, polys)
	for prefix, need in min_gap_prefixes:
		group = [(o["id"], po) for o, po in polys if o["id"].startswith(prefix)]
		for i in range(len(group)):
			for j in range(i + 1, len(group)):
				if gm.bbox_gap(group[i][1], group[j][1]) > need:
					continue
				d = gm.poly_dist(group[i][1], group[j][1])
				if d < need:
					errs.append("gap %s / %s is only %.1f m (need >= %.0f)" % (group[i][0], group[j][0], d, need))
	return errs


def flank_checks(m, plan, polys):
	"""Flank / sneak tracks: both mouths on the lane forward of the HQ bunker line, >= 30 m from every depot point,
	and wherever the track is within 50 m of a lane (more than 12 m from it and more than 40 m of track from a mouth) a high piece (tree, cliff, house >= 4 m) stands
	on the line between the track and the lane (within 3.5 m of the line)."""
	errs = []
	flanks = [r for r in plan["routes"] if r["kind"] == "flank"]
	if not flanks:
		return errs
	depots = [o["pos"] for o in m["objectives"] if o["kind"] == "depot"]
	bunker_x = abs(next(o for o in m["objectives"] if o["id"] == "bunker_hq_w_n")["pos"][0])
	lane_pts = []
	for ln in m["lanes"]:
		lane_pts += sample([tuple(q) for q in ln["points"]], 1.0)
	cover = [(gm.bbox(po), po) for o, po in polys if o.get("height") == "high" and o.get("height_m", 0) >= 4.0
		and o.get("look") not in STRUCT_LOOKS]
	for r in flanks:
		for p in (r["pts"][0], r["pts"][-1]):
			if abs(p[0]) > bunker_x + 0.5:
				errs.append("flank %s: a mouth at x %.0f is behind the HQ bunker line (|x| <= %.0f)" % (r["id"], p[0], bunker_x))
		bad_depot, bad_cover = None, []
		total = plen(r["pts"])
		run = 0.0
		prev = None
		for p in sample(r["pts"], 2.0):
			run += 0.0 if prev is None else math.hypot(p[0] - prev[0], p[1] - prev[1])
			prev = p
			mouth = run < 40.0 or total - run < 40.0  # the 40 m next to a mouth are covered by the bunker pair, not by trees
			for d in depots:
				if math.hypot(p[0] - d[0], p[1] - d[1]) < 30.0:
					bad_depot = bad_depot or (p, d)
			q = min(lane_pts, key=lambda t: (t[0] - p[0]) ** 2 + (t[1] - p[1]) ** 2)
			dq = math.hypot(p[0] - q[0], p[1] - q[1])
			if 12.0 < dq <= 50.0 and not mouth:
				sx0, sx1 = min(p[0], q[0]) - 3.5, max(p[0], q[0]) + 3.5
				sz0, sz1 = min(p[1], q[1]) - 3.5, max(p[1], q[1]) + 3.5
				ok = False
				for (bx0, bz0, bx1, bz1), po in cover:
					if bx1 < sx0 or bx0 > sx1 or bz1 < sz0 or bz0 > sz1:
						continue
					if gm.polyline_poly_dist([p, q], po) <= 3.5:
						ok = True
						break
				if not ok:
					bad_cover.append(p)
		if bad_depot:
			errs.append("flank %s runs %.0f m from a depot point near (%.0f, %.0f) (need >= 30)" % (r["id"], math.hypot(
				bad_depot[0][0] - bad_depot[1][0], bad_depot[0][1] - bad_depot[1][1]), bad_depot[0][0], bad_depot[0][1]))
		if bad_cover:
			errs.append("flank %s: %d points within 50 m of a lane have no high cover on the line to the lane, first near (%.0f, %.0f)" % (
				r["id"], len(bad_cover), bad_cover[0][0], bad_cover[0][1]))
	return errs


# --------------------------------------------------------------------------------------------------------------
# drive grid: crossing times through the inner area, reach (a coarse stand-in for a tank's navigation)
# --------------------------------------------------------------------------------------------------------------
class Grid:
	CELL = 3.0
	INFL = 2.6  # a tank hull (3 m wide) plus margin

	def __init__(self, m):
		self.m = m
		(self.x0, self.z0), (self.x1, self.z1) = m["bounds"]["min"], m["bounds"]["max"]
		c = self.CELL
		self.nx, self.nz = int((self.x1 - self.x0) / c) + 1, int((self.z1 - self.z0) / c) + 1
		self.blocked = bytearray(self.nx * self.nz)
		self.strip = bytearray(self.nx * self.nz)  # 1 = north lane strip, 2 = south lane strip
		for o in m["obstacles"]:
			po = gm.poly_of(o)
			bx0, bz0, bx1, bz1 = gm.bbox(po)
			i0, i1 = self.ix(bx0 - self.INFL), self.ix(bx1 + self.INFL)
			j0, j1 = self.iz(bz0 - self.INFL), self.iz(bz1 + self.INFL)
			for j in range(max(0, j0), min(self.nz - 1, j1) + 1):
				for i in range(max(0, i0), min(self.nx - 1, i1) + 1):
					if self.blocked[j * self.nx + i]:
						continue
					if gm.pt_poly_dist(self.cxy(i, j), po) <= self.INFL:
						self.blocked[j * self.nx + i] = 1
		for ln in m["lanes"]:
			tag = 1 if ln["id"] == "lane_north" else 2
			for p in sample([tuple(q) for q in ln["points"]], 1.5):
				for j in range(self.iz(p[1] - 5.5), self.iz(p[1] + 5.5) + 1):
					for i in range(self.ix(p[0] - 5.5), self.ix(p[0] + 5.5) + 1):
						if 0 <= i < self.nx and 0 <= j < self.nz and math.hypot(self.cxy(i, j)[0] - p[0], self.cxy(i, j)[1] - p[1]) <= 5.0:
							self.strip[j * self.nx + i] = tag

	def ix(self, x):
		return int(math.floor((x - self.x0) / self.CELL))

	def iz(self, z):
		return int(math.floor((z - self.z0) / self.CELL))

	def cxy(self, i, j):
		return (self.x0 + (i + 0.5) * self.CELL, self.z0 + (j + 0.5) * self.CELL)

	def idx_of(self, p):
		return self.iz(p[1]) * self.nx + self.ix(p[0])

	MOVES = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1), (2, 1), (2, -1), (-2, 1), (-2, -1),
		(1, 2), (1, -2), (-1, 2), (-1, -2)]

	def crossing_samples(self, xa, xb, step=10.0):
		"""Shortest drive (m) from the south lane strip to the north lane strip through the area between the lanes,
		x kept in [xa, xb], the lane strips not driven along; one value per north-lane sample point."""
		nx = self.nx
		INF = 1e18
		dist = [INF] * (nx * self.nz)
		heap = []
		for j in range(self.nz):
			for i in range(nx):
				k = j * nx + i
				x = self.cxy(i, j)[0]
				if self.strip[k] == 2 and not self.blocked[k] and xa <= x <= xb:
					dist[k] = 0.0
					heap.append((0.0, k))
		heapq.heapify(heap)
		cost = [math.hypot(dx, dz) * self.CELL for dx, dz in self.MOVES]
		while heap:
			d, k = heapq.heappop(heap)
			if d > dist[k]:
				continue
			if self.strip[k] == 1:
				continue  # targets are not driven through
			i, j = k % nx, k // nx
			for (dx, dz), c in zip(self.MOVES, cost):
				ni, nj = i + dx, j + dz
				if ni < 0 or nj < 0 or ni >= nx or nj >= self.nz:
					continue
				nk = nj * nx + ni
				if self.blocked[nk]:
					continue
				x = self.x0 + (ni + 0.5) * self.CELL
				if x < xa or x > xb:
					continue
				if self.strip[nk] == 2:
					continue  # the south lane strip is the source
				nd = d + c
				if nd < dist[nk]:
					dist[nk] = nd
					heapq.heappush(heap, (nd, nk))
		out = []
		ln = [tuple(p) for p in self.m["lanes"][0]["points"]]
		for p in sample(ln, 1.0):
			if abs(p[0] - round(p[0] / step) * step) > 0.5 or not (xa + 12 <= p[0] <= xb - 12):
				continue
			best = INF
			for j in range(self.iz(p[1] - 6), self.iz(p[1] + 6) + 1):
				for i in range(self.ix(p[0] - 6), self.ix(p[0] + 6) + 1):
					if 0 <= i < nx and 0 <= j < self.nz and self.strip[j * nx + i] == 1:
						best = min(best, dist[j * nx + i])
			if best < INF:
				out.append((round(p[0]), best))
		return out

	def reachable(self, start):
		"""Set of free cell indices reachable from the point `start` (8-connected)."""
		nx = self.nx
		k0 = self.idx_of(start)
		seen = bytearray(nx * self.nz)
		if self.blocked[k0]:
			return seen
		seen[k0] = 1
		dq = deque([k0])
		while dq:
			k = dq.popleft()
			i, j = k % nx, k // nx
			for dx, dz in self.MOVES[:8]:
				ni, nj = i + dx, j + dz
				if 0 <= ni < nx and 0 <= nj < self.nz:
					nk = nj * nx + ni
					if not seen[nk] and not self.blocked[nk]:
						seen[nk] = 1
						dq.append(nk)
		return seen


def closest_pair(pa, pb):
	"""Closest points (a, b, distance) of two convex polygons (vertex to edge, both ways)."""
	best = (None, None, 1e18)
	for src, dst, flip in ((pa, pb, False), (pb, pa, True)):
		for v in src:
			for i in range(len(dst)):
				a, c = dst[i], dst[(i + 1) % len(dst)]
				dx, dz = c[0] - a[0], c[1] - a[1]
				t = max(0.0, min(1.0, ((v[0] - a[0]) * dx + (v[1] - a[1]) * dz) / (dx * dx + dz * dz)))
				q = (a[0] + dx * t, a[1] + dz * t)
				d = math.hypot(v[0] - q[0], v[1] - q[1])
				if d < best[2]:
					best = ((q, v, d) if flip else (v, q, d))
	return best


class Streets:
	"""Plan routes through the island web on the drive grid: the shortest way that keeps away from the cliffs (cost grows
	where the clearance to an obstacle is below WIDE m), simplified to a polyline. Used for the plan only (what a tank
	can drive), never for the map data."""
	WIDE = 14.0

	def __init__(self, grid):
		self.g = grid
		nx, nz = grid.nx, grid.nz
		INF = 1e9
		self.clr = [INF] * (nx * nz)  # distance (m) from the cell to the nearest blocked cell, chamfer
		heap = []
		for k in range(nx * nz):
			if grid.blocked[k]:
				self.clr[k] = 0.0
				heap.append((0.0, k))
		heapq.heapify(heap)
		while heap:
			d, k = heapq.heappop(heap)
			if d > self.clr[k]:
				continue
			i, j = k % nx, k // nx
			for dx, dz in grid.MOVES[:8]:
				ni, nj = i + dx, j + dz
				if 0 <= ni < nx and 0 <= nj < nz:
					nk = nj * nx + ni
					nd = d + math.hypot(dx, dz) * grid.CELL
					if nd < self.clr[nk]:
						self.clr[nk] = nd
						heapq.heappush(heap, (nd, nk))

	def route(self, a, b, simplify=2.0):
		g = self.g
		nx, nz = g.nx, g.nz
		ka, kb = g.idx_of(a), g.idx_of(b)
		dist = {ka: 0.0}
		prev = {}
		heap = [(0.0, ka)]
		cost_cell = {}

		def f(k):
			c = cost_cell.get(k)
			if c is None:
				c = cost_cell[k] = 1.0 + 4.0 * max(0.0, self.WIDE - (self.clr[k] + g.INFL)) / self.WIDE
			return c

		while heap:
			d, k = heapq.heappop(heap)
			if k == kb:
				break
			if d > dist.get(k, 1e18):
				continue
			i, j = k % nx, k // nx
			for dx, dz in g.MOVES[:8]:
				ni, nj = i + dx, j + dz
				if not (0 <= ni < nx and 0 <= nj < nz):
					continue
				nk = nj * nx + ni
				if g.blocked[nk]:
					continue
				nd = d + math.hypot(dx, dz) * g.CELL * f(nk)
				if nd < dist.get(nk, 1e18):
					dist[nk] = nd
					prev[nk] = k
					heapq.heappush(heap, (nd, nk))
		if kb not in dist:
			return None
		cells = [kb]
		while cells[-1] != ka:
			cells.append(prev[cells[-1]])
		pts = [a] + [g.cxy(k % nx, k // nx) for k in reversed(cells)][1:-1] + [b]
		return douglas_peucker(pts, simplify)


def douglas_peucker(pts, tol):
	if len(pts) < 3:
		return list(pts)
	a, b = pts[0], pts[-1]
	worst, wi = 0.0, 0
	for i in range(1, len(pts) - 1):
		d = gm.pt_seg_dist(pts[i], a, b)
		if d > worst:
			worst, wi = d, i
	if worst <= tol:
		return [a, b]
	return douglas_peucker(pts[:wi + 1], tol)[:-1] + douglas_peucker(pts[wi:], tol)


BASE_R = 60.0  # the defender's base: within 60 m of its own HQ point


def reach_points(m, plan):
	"""Every point an enemy can drive on: both lanes, all sidecar routes, openings and crossing paths (1 m steps)."""
	pts = []
	for ln in m["lanes"]:
		pts += [(p, ln["id"]) for p in sample([tuple(q) for q in ln["points"]], 1.0)]
	for r in plan["routes"]:
		pts += [(p, r["id"]) for p in sample(r["pts"], 1.0)]
	for o in plan.get("openings", []):
		pts += [(p, o["id"]) for p in sample(o["path"], 1.0)]
	for c in plan["crossings"]:
		if c.get("path"):
			pts += [(p, "crossing %d" % c["n"]) for p in sample(c["path"], 1.0)]
	return pts


def nearest_enemy_route(m, plan, team):
	"""Distance from the team's heal point to the nearest enemy-reachable route point outside the team's own base
	(within BASE_R of its own HQ point): lanes, routes, openings and crossing paths. Returns (m, point, route id)."""
	objs = {o["id"]: o for o in m["objectives"]}
	tag = "w" if team == 0 else "e"
	hq = objs["hq_" + tag]["pos"]
	heal = objs.get("heal_" + tag, objs["hq_" + tag])["pos"]
	best = (1e9, None, None)
	for p, rid in reach_points(m, plan):
		if math.hypot(p[0] - hq[0], p[1] - hq[1]) <= BASE_R:
			continue
		d = math.hypot(p[0] - heal[0], p[1] - heal[1])
		if d < best[0]:
			best = (d, p, rid)
	return best


# --------------------------------------------------------------------------------------------------------------
# numbers and fairness
# --------------------------------------------------------------------------------------------------------------
def home_leg(spawn, heal, hq_pt):
	"""Path from the spawn to the heal ring edge, round the HQ box (waypoint 13 m beside the box end)."""
	hx, hz, hr = heal
	d_spawn = math.hypot(spawn[0] - hx, spawn[1] - hz)
	if d_spawn <= hr:
		return 0.0
	if hx >= hq_pt[0]:
		return d_spawn - hr
	way = (hq_pt[0] - 6.0, -13.0 if hz < 0 else 13.0)
	return math.hypot(way[0] - spawn[0], way[1] - spawn[1]) + math.hypot(way[0] - hx, way[1] - hz) - hr


def drive(len_m):
	return {"m": round(len_m), "t_medium_s": round(len_m / MEDIUM_MS, 1), "t_heavy_s": round(len_m / HEAVY_MS, 1)}


def stem(oid):
	return re.sub(r"_\d+$", "", oid)


def cover_near(m, point, reach=40.0):
	"""High pieces (grouped by id stem, trees by cluster) within `reach` m of a point: (pieces, tree_clusters)."""
	stems, trees = set(), []
	for o in m["obstacles"]:
		if o.get("height") != "high" or o.get("look") in STRUCT_LOOKS:
			continue
		po = gm.poly_of(o)
		if gm.pt_poly_dist(tuple(point), po) > reach:
			continue
		if o.get("look") == "tree":
			trees.append(tuple(o["center"]))
		else:
			stems.add(stem(o["id"]))
	clusters, seen = 0, set()
	for i in range(len(trees)):
		if i in seen:
			continue
		clusters += 1
		stack = [i]
		seen.add(i)
		while stack:
			a = stack.pop()
			for j in range(len(trees)):
				if j not in seen and math.hypot(trees[a][0] - trees[j][0], trees[a][1] - trees[j][1]) <= 15.0:
					seen.add(j)
					stack.append(j)
	return len(stems), clusters


def longest_open_lane(m, lane, bunker_x, trees=True, reach=25.0):
	"""Longest stretch (m) of the lane between the two HQ bunker lines with no high piece within `reach` m."""
	pieces = [gm.poly_of(o) for o in m["obstacles"] if o.get("height") == "high" and o.get("look") not in STRUCT_LOOKS
		and (trees or o.get("look") != "tree")]
	boxes = [(gm.bbox(po), po) for po in pieces]
	run = best = 0.0
	run_start = best_at = None
	for p in sample(lane, 1.0):
		if abs(p[0]) > abs(bunker_x):
			run, run_start = 0.0, None
			continue
		near = False
		for (x0, z0, x1, z1), po in boxes:
			if p[0] < x0 - reach or p[0] > x1 + reach or p[1] < z0 - reach or p[1] > z1 + reach:
				continue
			if gm.pt_poly_dist(p, po) <= reach:
				near = True
				break
		if near:
			run, run_start = 0.0, None
		else:
			run_start = run_start or p
			run += 1.0
			if run > best:
				best, best_at = run, run_start
	return best, best_at


def team_numbers(m, plan, grid, team, bunker_dx_x, cross_range=None):
	"""Numbers of one team (0 = west, 1 = east), all computed on the team's own side (the east by point mirror).
	`cross_range` = (xa, xb) of the west half for the crossing times (default (-214, -6), lanes_03)."""
	lanes = {ln["id"]: [tuple(p) for p in ln["points"]] for ln in m["lanes"]}
	ln = lanes["lane_north"]
	sgn = -1.0 if team == 0 else 1.0
	objs = {o["id"]: o for o in m["objectives"]}
	tag = "w" if team == 0 else "e"
	hq, spawn = objs["hq_" + tag], objs["spawn_" + tag]
	heal = objs.get("heal_" + tag, hq)  # lanes_02: the HQ ring heals
	total = plen(ln)
	s_mid = arc_at_x(ln, 0.0)
	out = {}
	# distance along the lane from the team's spawn: west from the start, east from the end
	def own_arc(s):
		return s if team == 0 else total - s
	deps = []
	for lid in ("lane_north", "lane_south"):
		lane = lanes[lid]
		for did, d in objs.items():
			if d["kind"] == "depot" and d["id"].startswith("depot_" + tag):
				if dist_to_pts(tuple(d["pos"]), lane) < 1.0:
					tot = plen(lane)
					s_d = arc_at(lane, tuple(d["pos"]))
					s_c = arc_at_x(lane, 0.0)
					own_d = s_d if team == 0 else tot - s_d
					own_c = s_c if team == 0 else tot - s_c
					deps.append({"id": did, "spawn_to_depot_m": round(own_d), "depot_to_centre_m": round(abs(own_c - own_d)),
						"spawn_to_centre_m": round(own_c)})
	out["depots"] = sorted(deps, key=lambda e: e["id"])
	# heal: from the lane point at x = 0 and from the own depot, back to the spawn, round the HQ box, to the ring edge
	def mir(p):
		return (sgn * -1.0 * p[0], sgn * -1.0 * p[1]) if team == 1 else p
	leg = home_leg(mir(tuple(spawn["pos"])), (mir(tuple(heal["pos"]))[0], mir(tuple(heal["pos"]))[1], heal["radius_m"]),
		mir(tuple(hq["pos"])))
	out["heal_leg_m"] = round(leg, 1)
	out["heal_from_centre"] = drive(2.0 * (own_arc(s_mid) + leg))
	dmin = min(deps, key=lambda e: e["spawn_to_depot_m"])
	out["heal_from_depot"] = drive(2.0 * (dmin["spawn_to_depot_m"] + leg))
	# crossing times through the inner area in this half
	xa, xb = (-214.0, -6.0) if team == 0 else (6.0, 214.0)
	if cross_range:
		xa, xb = (cross_range if team == 0 else (-cross_range[1], -cross_range[0]))
	samples = grid.crossing_samples(xa, xb)
	times = [d / MEDIUM_MS for _, d in samples]
	out["crossing_best_s"] = round(min(times), 1) if times else None
	out["crossing_mean_s"] = round(sum(times) / len(times), 1) if times else None
	out["crossing_samples"] = [(x, round(d / MEDIUM_MS, 1)) for x, d in samples]
	# nearest enemy-reachable route point to the heal point (outside the own base = 60 m round the own HQ point)
	ne, ne_p, ne_id = nearest_enemy_route(m, plan, team)
	out["nearest_enemy_m"] = round(ne, 1)
	out["nearest_enemy_at"] = [round(ne_p[0]), round(ne_p[1]), ne_id]
	# high cover within 40 m of each own depot
	cov = []
	for d in out["depots"]:
		pcs, tr = cover_near(m, objs[d["id"]]["pos"])
		cov.append({"id": d["id"], "pieces": pcs, "tree_groups": tr})
	out["cover40"] = cov
	# openings per lane per half
	cnt = {"n": 0, "s": 0}
	for o in plan.get("openings", []):
		if o["half"] == tag:
			cnt[o["lane"]] += 1
	out["openings"] = cnt
	return out


def rel_diff(a, b):
	return abs(a - b) / max(abs(a), abs(b), 1e-9)


def fairness(w, e):
	"""Compare the west (team 0) and east (team 1) numbers; returns (table, errors)."""
	errs, table = [], {}

	def num(name, a, b, tol=0.10):
		table[name] = {"west": a, "east": b}
		if a is None or b is None or rel_diff(a, b) > tol:
			errs.append("fairness %s: west %s vs east %s differ by more than %d %%" % (name, a, b, round(tol * 100)))

	# the two depots of a team, matched by lane geometry: sorted by spawn distance
	for k, (dw, de) in enumerate(zip(sorted(w["depots"], key=lambda d: d["spawn_to_depot_m"]),
			sorted(e["depots"], key=lambda d: d["spawn_to_depot_m"]))):
		num("spawn_to_depot_%d_m" % (k + 1), dw["spawn_to_depot_m"], de["spawn_to_depot_m"])
		num("depot_to_centre_%d_m" % (k + 1), dw["depot_to_centre_m"], de["depot_to_centre_m"])
	num("heal_from_centre_m", w["heal_from_centre"]["m"], e["heal_from_centre"]["m"])
	num("heal_from_depot_m", w["heal_from_depot"]["m"], e["heal_from_depot"]["m"])
	num("crossing_best_s", w["crossing_best_s"], e["crossing_best_s"])
	num("crossing_mean_s", w["crossing_mean_s"], e["crossing_mean_s"])
	num("nearest_enemy_to_heal_m", w["nearest_enemy_m"], e["nearest_enemy_m"])
	for lane in ("n", "s"):
		a, b = w["openings"][lane], e["openings"][lane]
		table["openings_lane_%s" % lane] = {"west": a, "east": b}
		if a != b:
			errs.append("fairness openings lane %s: west %d vs east %d (must be equal)" % (lane, a, b))
	cw = sorted(c["pieces"] + c["tree_groups"] for c in w["cover40"])
	ce = sorted(c["pieces"] + c["tree_groups"] for c in e["cover40"])
	for k, (a, b) in enumerate(zip(cw, ce)):
		table["cover40_depot_%d" % (k + 1)] = {"west": a, "east": b}
		if abs(a - b) > 1:
			errs.append("fairness high cover within 40 m of depot %d: west %d vs east %d (+-1 allowed)" % (k + 1, a, b))
	return table, errs


def compute_numbers(m, plan, cfg_bunker_x, today=False, grid=None, with_teams=True, cross_range=None):
	"""Geometry numbers of one map from its JSON and plan (`cross_range`: see team_numbers)."""
	lanes = {ln["id"]: [tuple(p) for p in ln["points"]] for ln in m["lanes"]}
	ln, ls = lanes["lane_north"], lanes["lane_south"]
	b0, b1 = m["bounds"]["min"], m["bounds"]["max"]
	objs = {o["id"]: o for o in m["objectives"]}
	num = {"size_m": [round(b1[0] - b0[0]), round(b1[1] - b0[1])], "lane_total_m": round(plen(ln)),
		"trees": sum(1 for o in m["obstacles"] if o.get("look") == "tree"),
		"islands": sum(1 for o in m["obstacles"] if o["id"].startswith("isl_")),
		"heal_is_hq_ring": today}
	dep, dep_s = objs["depot_w_n"], objs["depot_w_s"]
	s_dep, s_mid = arc_at(ln, tuple(dep["pos"])), arc_at_x(ln, 0.0)
	num["spawn_to_depot"] = drive(s_dep)
	num["depot_to_centre"] = drive(s_mid - s_dep)
	num["spawn_to_centre"] = drive(s_mid)
	num["lane_to_lane_at_depots_m"] = round(math.hypot(dep["pos"][0] - dep_s["pos"][0], dep["pos"][1] - dep_s["pos"][1]))
	num["lane_to_lane_at_centre_m"] = round(abs(z_at(ln, 0.0) - z_at(ls, 0.0)))
	lo, lo_at = longest_open_lane(m, ln, cfg_bunker_x, trees=True)
	lo2, _ = longest_open_lane(m, ln, cfg_bunker_x, trees=False)
	num["longest_open_lane_m"], num["longest_open_lane_no_trees_m"] = round(lo), round(lo2)
	op = {"w_n": 0, "w_s": 0, "e_n": 0, "e_s": 0}
	for o in plan.get("openings", []):
		op["%s_%s" % (o["half"], o["lane"])] += 1
	num["openings_per_lane_half"] = op
	cr = []
	for c in plan["crossings"]:
		if c.get("path"):
			cr.append({"n": c["n"], "label": c["label"], "path_m": round(plen(c["path"])),
				"t_medium_s": round(plen(c["path"]) / MEDIUM_MS, 1), "lane_to_lane": bool(c.get("lane_to_lane", True))})
	num["crossings"] = cr
	rt_ = []
	seen = set()
	for r in plan["routes"]:
		key = r.get("group", r["id"])
		if key in seen or key.startswith("link"):
			continue
		seen.add(key)
		length = plen(r["pts"])
		ent = {"id": key, "name": r["name"], "kind": r["kind"], "len_m": round(length), "t_medium_s": round(length / MEDIUM_MS, 1)}
		if r["kind"] in ("flank", "loop"):
			lane = ln if dist_to_pts(r["pts"][0], ln) <= dist_to_pts(r["pts"][0], ls) else ls
			a, c = arc_at(lane, r["pts"][0]), arc_at(lane, r["pts"][-1])
			ent["lane_between_m"] = round(abs(c - a))
			ent["detour_factor"] = round(length / max(1.0, abs(c - a)), 2)
		rt_.append(ent)
	num["routes"] = rt_
	if with_teams:
		grid = grid or Grid(m)
		w = team_numbers(m, plan, grid, 0, cfg_bunker_x, cross_range)
		e = team_numbers(m, plan, grid, 1, -cfg_bunker_x, cross_range)
		table, errs = fairness(w, e)
		num["west"], num["east"] = w, e
		num["fairness"] = table
		num["fairness_errors"] = errs
		num["heal_from_centre"] = w["heal_from_centre"]
		num["heal_from_depot"] = w["heal_from_depot"]
		num["nearest_enemy_to_heal_m"] = min(w["nearest_enemy_m"], e["nearest_enemy_m"])
		num["crossing_best_s"] = {"west": w["crossing_best_s"], "east": e["crossing_best_s"]}
		num["crossing_mean_s"] = {"west": w["crossing_mean_s"], "east": e["crossing_mean_s"]}
	return num


def format_numbers(name, n):
	lines = ["%s  (%d x %d m, %d trees, %d islands)" % (name, n["size_m"][0], n["size_m"][1], n["trees"], n["islands"])]
	lines.append("  lane %d m; spawn->depot %d m %.0fs; ->centre %d m %.0fs (heavy %.0fs); lanes apart %d (depots) / %d (centre)" % (
		n["lane_total_m"], n["spawn_to_depot"]["m"], n["spawn_to_depot"]["t_medium_s"], n["spawn_to_centre"]["m"],
		n["spawn_to_centre"]["t_medium_s"], n["spawn_to_centre"]["t_heavy_s"], n["lane_to_lane_at_depots_m"],
		n["lane_to_lane_at_centre_m"]))
	if "heal_from_centre" in n:
		lines.append("  heal trip centre %d m %.0fs/%.0fs heavy, depot %d m %.0fs/%.0fs; nearest enemy point to heal %s m" % (
			n["heal_from_centre"]["m"], n["heal_from_centre"]["t_medium_s"], n["heal_from_centre"]["t_heavy_s"],
			n["heal_from_depot"]["m"], n["heal_from_depot"]["t_medium_s"], n["heal_from_depot"]["t_heavy_s"],
			n.get("nearest_enemy_to_heal_m")))
	lines.append("  openings per lane per half %s; crossing best/mean s west %s / east %s" % (
		n["openings_per_lane_half"], n.get("crossing_best_s"), n.get("crossing_mean_s")))
	lines.append("  longest lane run without cover: %d m (houses/cliffs only %d m)" % (
		n["longest_open_lane_m"], n["longest_open_lane_no_trees_m"]))
	for c in n["crossings"]:
		lines.append("  crossing %d %-26s %4d m %5.1fs" % (c["n"], c["label"], c["path_m"], c["t_medium_s"]))
	for r in n["routes"]:
		extra = "  (lane between %d m, x%.2f)" % (r["lane_between_m"], r["detour_factor"]) if "detour_factor" in r else ""
		lines.append("  route %-22s %-8s %4d m %5.1fs%s" % (r["name"], r["kind"], r["len_m"], r["t_medium_s"], extra))
	for k, v in n.get("fairness", {}).items():
		lines.append("  fair %-28s west %-7s east %s" % (k, v["west"], v["east"]))
	for e in n.get("fairness_errors", []):
		lines.append("  !! " + e)
	return "\n".join(lines)


# --------------------------------------------------------------------------------------------------------------
# plan sidecar
# --------------------------------------------------------------------------------------------------------------
def sym4(rid, name, kind, nw, clear=7.0):
	"""Four routes from one authored in the north-west: z-flip (south-west) and the point mirrors (east)."""
	sw = zflip(nw)
	out = []
	for tag, pts in (("w_n", nw), ("w_s", sw), ("e_s", pmirror(nw)), ("e_n", pmirror(sw))):
		out.append({"id": "%s_%s" % (rid, tag), "name": name, "kind": kind, "pts": [tuple(p) for p in pts],
			"group": rid, "clear": clear})
	return out


def rt(pts):
	return [[r1(x), r1(z)] for x, z in pts]


def finish_plan(plan):
	for r in plan["routes"]:
		r["pts"] = [tuple(p) for p in r["pts"]]
	for o in plan.get("openings", []):
		o["path"] = [tuple(p) for p in o["path"]]
		o["pos"] = tuple(o["pos"])
	for c in plan["crossings"]:
		if c.get("path"):
			c["path"] = [tuple(p) for p in c["path"]]
	plan.setdefault("openings", [])
	plan.setdefault("notes", [])
	plan.setdefault("low_obstacles", [])
	return plan


def plan_json(plan):
	out = {"routes": [], "openings": [], "crossings": [], "notes": [{"pos": rt([n["pos"]])[0], "text": n["text"]} for n in plan["notes"]],
		"low_obstacles": [{"pos": rt([n["pos"]])[0], "text": n["text"]} for n in plan.get("low_obstacles", [])]}
	if plan.get("box_notes"):
		out["box_notes"] = list(plan["box_notes"])
	if plan.get("side_objective"):
		so = plan["side_objective"]
		out["side_objective"] = {"pos": rt([so["pos"]])[0], "text": so["text"]}
	for r in plan["routes"]:
		out["routes"].append({"id": r["id"], "name": r["name"], "kind": r["kind"], "group": r.get("group", r["id"]),
			"pts": rt(r["pts"])})
	for o in plan.get("openings", []):
		out["openings"].append({"id": o["id"], "lane": o["lane"], "half": o["half"], "pos": rt([o["pos"]])[0],
			"path": rt(o["path"])})
	for c in plan["crossings"]:
		ent = {"n": c["n"], "label": c["label"], "marks": rt(c["marks"])}
		if c.get("path"):
			ent["path"] = rt(c["path"])
			ent["lane_to_lane"] = bool(c.get("lane_to_lane", True))
		out["crossings"].append(ent)
	return out
