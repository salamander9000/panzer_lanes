#!/usr/bin/env python3
"""Traversability numbers of a lanes_03 map JSON for the largest tank hull (own work, Python 3 stdlib only).

The widest hull of data/tanks is the Tiger I (3.7 x 6.32 m); the longest is the Churchill (2.8 x 7.44 m). A turning hull sweeps its
diagonal, so the strict test is a disc of the Tiger's half diagonal (3.66 m) plus a 0.3 m margin (a 8 m wide passage); the plain test is
the widest hull with 1.25 m a side (6.2 m, the generator's pass gap).

    python3 tools/maps/lanes_03_metrics.py data/maps/lanes_03.json [--broken] [--json out.json]

Numbers (inner area = the region between the two lanes, >= 8 m from a lane centre line, |x| <= 290; centre = the part with |x| <= 110):
  reach_share_<r>    share of the free inner cells (>= r m from every obstacle) that are connected to the lane strip on a 1 m grid
  free_share_<r>     share of the inner area (cells not inside an obstacle) that a disc of radius r fits in
  bottleneck_<pair>  widest-path bottleneck (m, = 2 x the clearance of the best route) between two places of the map
  passages_lt10      gaps of 3-10 m between two obstacles of the inner area (a hull can get through, tightly); slits: 0.3-3 m (a trap)
  sharp_tips         corners of cliff / forest / outcrop polygons with an interior angle < 89 deg and both edges >= 3 m (a wedge that points at the traffic)
  converging_pairs   pairs of obstacles within 12 m of each other whose facing edges meet at 8-60 deg ahead of the gap (a V)
"""

import argparse
import heapq
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
import lanes_v2_lib as v2  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
BOUNDS = ((-450.0, -230.0), (450.0, 230.0))
R_TURN = 3.96  # a disc of the Tiger's half diagonal (3.66 m) + 0.3 m
R_PLAIN = 3.1  # widest hull 3.7 m + 1.25 m a side = 6.2 m gap
CELL = 1.0


def apply_breaks(m):
	"""The map with every breakable obstacle broken (ADR 0068 / destructible_scenery.md): trees and walls gone, a house replaced by its
	remnant boxes (look ruin). Returns a new dict; the obstacles are copied."""
	out = dict(m)
	obs = []
	for o in m["obstacles"]:
		br = o.get("breakable")
		if not br:
			obs.append(o)
		elif br["kind"] == "house":
			for k, r in enumerate(br["remnant"]):
				obs.append({"id": "%s_rem%d" % (o["id"], k + 1), "kind": "box", "height": "high", "height_m": r["height_m"], "look": "ruin",
					"center": r["center"], "size": r["size"], "heading_deg": r["heading_deg"]})
	out["obstacles"] = obs
	return out


def inner_polygon(m):
	"""Closed outline of the area between the two lanes (north lane west -> east, south lane east -> west)."""
	ln = {l["id"]: [tuple(p) for p in l["points"]] for l in m["lanes"]}
	n, s = ln["lane_north"], ln["lane_south"]
	return n + list(reversed(s))


def point_in_poly(p, poly):
	x, z = p
	inside = False
	n = len(poly)
	for i in range(n):
		a, b = poly[i], poly[(i + 1) % n]
		if (a[1] > z) != (b[1] > z) and x < a[0] + (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]):
			inside = not inside
	return inside


class Field:
	"""1 m raster of one map: distance to the nearest obstacle (m, edge to edge), lane distance, the inner-area mask."""

	def __init__(self, m, with_inner=True):
		self.m = m
		self.R = v2.Raster(BOUNDS, CELL)
		for o in m["obstacles"]:
			if o.get("terrain") == "water":
				continue
			self.R.mark_poly(gm.poly_of(o))
		self.R.mark_border()
		self.d = [max(0.0, v - 0.5 * CELL) for v in self.R.dist()]
		RL = v2.Raster(BOUNDS, CELL)
		for l in m["lanes"]:
			RL.mark_line([tuple(p) for p in l["points"]])
		self.dl = RL.dist()
		poly = inner_polygon(m)
		self.inner = bytearray(self.R.nx * self.R.nz)
		self.lane_cells = []
		for j in range(self.R.nz if with_inner else 0):
			for i in range(self.R.nx):
				k = j * self.R.nx + i
				x, z = self.R.cxy(i, j)
				if self.dl[k] <= 5.0:
					self.lane_cells.append(k)
				if abs(x) <= 290.0 and self.dl[k] >= 8.0 and point_in_poly((x, z), poly):
					self.inner[k] = 1

	def idx(self, x, z):
		return int((z - self.R.z0) / CELL) * self.R.nx + int((x - self.R.x0) / CELL)

	def components(self, r, mask=None):
		"""Labels (list) of the 8-connected components of the cells with clearance >= r (lane strip cells count as free)."""
		R = self.R
		nx, nz = R.nx, R.nz
		lab = [0] * (nx * nz)
		cur = 0
		for k0 in range(nx * nz):
			if lab[k0] or not (self.d[k0] >= r) or R.a[k0]:
				continue
			cur += 1
			lab[k0] = cur
			st = [k0]
			while st:
				k = st.pop()
				i, j = k % nx, k // nx
				for dx in (-1, 0, 1):
					for dz in (-1, 0, 1):
						if not dx and not dz:
							continue
						ni, nj = i + dx, j + dz
						if 0 <= ni < nx and 0 <= nj < nz:
							nk = nj * nx + ni
							if not lab[nk] and self.d[nk] >= r and not R.a[nk]:
								lab[nk] = cur
								st.append(nk)
		return lab

	def reach(self, r, x_lim=None):
		"""(reach_share, free_share, n_cells) for the inner area (or its centre part |x| <= x_lim) with a disc of radius r."""
		lab = self.components(r)
		R = self.R
		lane_labels = set(lab[k] for k in self.lane_cells if lab[k])
		tot = free = reached = 0
		for j in range(R.nz):
			for i in range(R.nx):
				k = j * R.nx + i
				if not self.inner[k]:
					continue
				x = R.cxy(i, j)[0]
				if x_lim is not None and abs(x) > x_lim:
					continue
				if R.a[k]:
					continue
				tot += 1
				if self.d[k] >= r:
					free += 1
					if lab[k] in lane_labels:
						reached += 1
		return (reached / free if free else 0.0), free / max(1, tot), tot

	def snap(self, p, reach=30.0):
		"""The free cell within `reach` m of p with the largest clearance."""
		R = self.R
		ci, cj = int((p[0] - R.x0) / CELL), int((p[1] - R.z0) / CELL)
		best = (-1.0, None)
		r = int(reach / CELL)
		for j in range(max(0, cj - r), min(R.nz - 1, cj + r) + 1):
			for i in range(max(0, ci - r), min(R.nx - 1, ci + r) + 1):
				k = j * R.nx + i
				if (i - ci) ** 2 + (j - cj) ** 2 <= r * r and self.d[k] > best[0] - 0.0 and not R.a[k]:
					best = (self.d[k] - 0.02 * math.hypot(i - ci, j - cj), (i, j))
		return R.cxy(*best[1])

	def bottleneck(self, a, b):
		"""Widest-path bottleneck between two points: the largest c such that a route keeps >= c m from every obstacle (Dijkstra on
		max-min). Returns 2 c (the passage width, m)."""
		R = self.R
		nx, nz = R.nx, R.nz
		a, b = self.snap(a), self.snap(b)
		ka, kb = self.idx(*a), self.idx(*b)
		best = [-1.0] * (nx * nz)
		best[ka] = self.d[ka]
		heap = [(-self.d[ka], ka)]
		while heap:
			c, k = heapq.heappop(heap)
			c = -c
			if c < best[k]:
				continue
			if k == kb:
				return 2.0 * c
			i, j = k % nx, k // nx
			for dx in (-1, 0, 1):
				for dz in (-1, 0, 1):
					if not dx and not dz:
						continue
					ni, nj = i + dx, j + dz
					if 0 <= ni < nx and 0 <= nj < nz:
						nk = nj * nx + ni
						if R.a[nk]:
							continue
						nc = min(c, self.d[nk])
						if nc > best[nk]:
							best[nk] = nc
							heapq.heappush(heap, (-nc, nk))
		return 0.0


PAIRS = {
	"centre_N_lane_to_S_lane": ((0.0, -80.0), (0.0, 80.0)),
	"west_gate_N_to_east_gate_N": ((-103.0, -43.0), (103.0, -43.0)),
	"west_gate_N_to_east_gate_S": ((-103.0, -43.0), (103.0, 43.0)),
	"west_inner_to_east_inner": ((-150.0, 0.0), (150.0, 0.0)),
	"w_lane_inner_to_e_lane_inner_N": ((-200.0, -118.0), (200.0, -118.0)),
	"centre_to_w_gate_S": ((0.0, 0.0), (-103.0, 43.0)),
}


def poly_stats(m):
	"""(passages_lt10, slits, sharp_tips, converging_pairs) over the obstacles of the inner area (+ 15 m)."""
	poly = inner_polygon(m)
	items = []
	for o in m["obstacles"]:
		if o.get("terrain") == "water" or o.get("look") in ("tree",) and o["kind"] == "box":
			continue
		if o["id"].startswith(("hq_", "bunker_hq", "heal_", "pillbox", "bld_")):
			continue
		po = gm.poly_of(o)
		cx, cz = v2.centroid(po)
		if abs(cx) > 300.0:
			continue
		if not (point_in_poly((cx, cz), poly) or min(math.hypot(cx - q[0], cz - q[1]) for q in poly) < 15.0 and point_in_poly((cx, cz * 0.9), poly)):
			continue
		items.append((o, po))
	passages = slits = tips = conv = 0
	tip_list, conv_list = [], []
	for o, po in items:
		if o["kind"] != "poly" or o["id"].startswith(("forest_flank", "forest_corner", "forest_loop", "rock_flank")):
			continue
		n = len(po)
		for i in range(n):
			a, b, c = po[i - 1], po[i], po[(i + 1) % n]
			e1, e2 = (a[0] - b[0], a[1] - b[1]), (c[0] - b[0], c[1] - b[1])
			l1, l2 = math.hypot(*e1), math.hypot(*e2)
			if l1 < 3.0 or l2 < 3.0:
				continue
			ang = math.degrees(math.acos(max(-1.0, min(1.0, (e1[0] * e2[0] + e1[1] * e2[1]) / (l1 * l2)))))
			if ang < 89.0:
				tips += 1
				tip_list.append((o["id"], round(b[0]), round(b[1]), round(ang)))
	for i in range(len(items)):
		for j in range(i + 1, len(items)):
			(oa, pa), (ob, pb) = items[i], items[j]
			if gm.bbox_gap(pa, pb) > 12.0:
				continue
			g = gm.poly_dist(pa, pb)
			if g >= 12.0:
				continue
			if 3.0 <= g < 10.0:
				passages += 1
			elif 0.3 < g < 3.0:
				slits += 1
			ang = converge_angle(pa, pb, g)
			if ang is not None and 8.0 <= ang <= 60.0:
				conv += 1
				conv_list.append((oa["id"], ob["id"], round(g, 1), round(ang)))
	return passages, slits, tips, conv, tip_list, conv_list


def nearest_edges(pa, pb):
	"""Edges (as (p, q) pairs) of the two polygons that are closest to each other, and the closest distance."""
	best = (1e18, None, None)
	for P, Q in ((pa, pb), (pb, pa)):
		for v in P:
			for i in range(len(Q)):
				a, c = Q[i], Q[(i + 1) % len(Q)]
				d = gm.pt_seg_dist(v, a, c)
				if d < best[0] - 1e-9:
					n = len(P)
					vi = P.index(v)
					best = (d, (P[vi - 1], v, P[(vi + 1) % n]), (a, c))
	return best


def converge_angle(pa, pb, g):
	"""Angle (deg) between the two facing edges when their lines meet within 30 m of the gap, else None (parallel or diverging)."""
	d, vert, edge = nearest_edges(pa, pb)
	if vert is None:
		return None
	prv, v, nxt = vert
	a, c = edge
	ex, ez = c[0] - a[0], c[1] - a[1]
	best = None
	for w in (prv, nxt):
		dx, dz = w[0] - v[0], w[1] - v[1]
		den = dx * ez - dz * ex
		if abs(den) < 1e-9:
			continue
		ang = math.degrees(math.acos(max(-1.0, min(1.0, abs(dx * ex + dz * ez) / (math.hypot(dx, dz) * math.hypot(ex, ez))))))
		t = ((a[0] - v[0]) * ez - (a[1] - v[1]) * ex) / den
		if t <= 0.0 or t * math.hypot(dx, dz) > 30.0:
			continue
		if best is None or ang < best:
			best = ang
	return best


def measure(m, label=""):
	f = Field(m)
	out = {"label": label}
	for name, r in (("turn_%.2f" % R_TURN, R_TURN), ("plain_%.2f" % R_PLAIN, R_PLAIN), ("ten_m_5.0", 5.0)):
		rs, fs, n = f.reach(r)
		rc, fc, nc = f.reach(r, 110.0)
		out["reach_share_" + name] = round(rs, 3)
		out["free_share_" + name] = round(fs, 3)
		out["centre_reach_share_" + name] = round(rc, 3)
		out["centre_free_share_" + name] = round(fc, 3)
	out["bottleneck_m"] = {k: round(f.bottleneck(a, b), 1) for k, (a, b) in PAIRS.items()}
	p, s, t, c, tl, cl = poly_stats(m)
	out.update({"passages_lt10": p, "slits_0.3_3": s, "sharp_tips": t, "converging_pairs": c})
	out["_tips"], out["_conv"] = tl, cl
	return out


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("map_json")
	ap.add_argument("--broken", action="store_true", help="measure with every breakable broken")
	ap.add_argument("--json", default=None)
	a = ap.parse_args()
	m = json.loads(Path(a.map_json).read_text())
	if a.broken:
		m = apply_breaks(m)
	res = measure(m, a.map_json + (" (broken)" if a.broken else ""))
	view = {k: v for k, v in res.items() if not k.startswith("_")}
	print(json.dumps(view, indent=1))
	if a.json:
		Path(a.json).write_text(json.dumps(res, indent=1))


if __name__ == "__main__":
	main()
