"""Helpers of the lanes_03v2 proposal (tools/maps/lanes_03v2.py): raster + exact distance transform (largest open circle),
forest strips along a polyline, visual tree filling inside a forest, the tree gap rule, the street widths and the front-line
checks (gate coverage on the 3 m drive grid). Own work, Python 3 stdlib only; imports gen_maps and lanes_rework_lib
(shared, untouched except for the additive `cross_range` argument of the numbers).
"""

import glob
import heapq
import json
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
from lanes_rework_lib import (Grid, sample, dist_to_pts, clip_halfplane, plen, pmirror, zflip, clearance, rel_diff)  # noqa: E402

REPO = Path(__file__).resolve().parents[2]


# --------------------------------------------------------------------------------------------------------------
# data-driven sizes
# --------------------------------------------------------------------------------------------------------------
def widest_hull_m():
	"""Widest tank hull (m) of data/tanks (the wave vehicles of data/units are narrower)."""
	best = 0.0
	for f in glob.glob(str(REPO / "data" / "tanks" / "*" / "*.json")):
		d = json.loads(Path(f).read_text())
		w = d.get("shape", {}).get("hull", {}).get("width_m", 0.0)
		best = max(best, float(w))
	return best


TANK_W = widest_hull_m()  # 3.7 (Tiger I)
PASS_GAP = round(TANK_W + 2.5, 2)  # clearly passable: widest hull + 2.5 m margin (6.2 m)
CLOSED_GAP = 2.0  # clearly closed: narrower than this
TREE_BOX = 2.0  # the lone tree's axis-aligned hitbox edge (m)


# --------------------------------------------------------------------------------------------------------------
# small geometry
# --------------------------------------------------------------------------------------------------------------
def area(poly):
	return abs(sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))) / 2.0


def centroid(poly):
	return (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))


def inside_depth(p, poly):
	"""Distance from p to the polygon outline (positive inside, negative outside)."""
	n = len(poly)
	d = min(gm.pt_seg_dist(p, poly[i], poly[(i + 1) % n]) for i in range(n))
	return d if gm.point_in_convex(p, poly) else -d


def incircle(poly, step=1.0):
	"""(x, z, r): approximate largest inscribed circle of a convex polygon (grid search, then refinement)."""
	x0, z0, x1, z1 = gm.bbox(poly)
	best = (0.0, 0.0, -1e9)
	x = x0
	while x <= x1:
		z = z0
		while z <= z1:
			d = inside_depth((x, z), poly)
			if d > best[2]:
				best = (x, z, d)
			z += step
		x += step
	cx, cz, r = best
	s = step
	while s > 0.05:
		moved = False
		for dx, dz in ((s, 0), (-s, 0), (0, s), (0, -s), (s, s), (s, -s), (-s, s), (-s, -s)):
			d = inside_depth((cx + dx, cz + dz), poly)
			if d > r:
				cx, cz, r, moved = cx + dx, cz + dz, d, True
		if not moved:
			s /= 2.0
	return cx, cz, r


def clip_rect(poly, x0, z0, x1, z1):
	"""Convex polygon clipped to the rectangle (still convex)."""
	for nx, nz, c in ((1, 0, x1), (-1, 0, -x0), (0, 1, z1), (0, -1, -z0)):
		if not poly:
			return poly
		poly = clip_halfplane(poly, nx, nz, c)
	return poly


def r1p(poly):
	return [(gm.r1(p[0]), gm.r1(p[1])) for p in poly]


def dedupe(poly):
	out = []
	for p in poly:
		if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 0.05:
			out.append(p)
	if len(out) > 1 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) <= 0.05:
		out.pop()
	return out


# --------------------------------------------------------------------------------------------------------------
# raster + exact Euclidean distance transform (Felzenszwalb / Huttenlocher), used for the largest open circle
# --------------------------------------------------------------------------------------------------------------
BIG = 1e12


def _dt1d(f, n):
	d = [0.0] * n
	v = [0] * n
	z = [0.0] * (n + 1)
	k = 0
	z[0], z[1] = -BIG, BIG
	for q in range(1, n):
		s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) / (2.0 * q - 2.0 * v[k])
		while s <= z[k]:
			k -= 1
			s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) / (2.0 * q - 2.0 * v[k])
		k += 1
		v[k] = q
		z[k] = s
		z[k + 1] = BIG
	k = 0
	for q in range(n):
		while z[k + 1] < q:
			k += 1
		d[q] = (q - v[k]) * (q - v[k]) + f[v[k]]
	return d


class Raster:
	"""Cells of `cell` m over the map bounds. mark_* sets cells to 1; dist() = distance (m) from each cell to the nearest marked
	cell (exact on the cell centres)."""

	def __init__(self, bounds, cell=2.0):
		(self.x0, self.z0), (self.x1, self.z1) = bounds
		self.cell = cell
		self.nx = int(math.ceil((self.x1 - self.x0) / cell))
		self.nz = int(math.ceil((self.z1 - self.z0) / cell))
		self.a = bytearray(self.nx * self.nz)

	def cxy(self, i, j):
		return (self.x0 + (i + 0.5) * self.cell, self.z0 + (j + 0.5) * self.cell)

	def mark_poly(self, poly, grow=0.0):
		x0, z0, x1, z1 = gm.bbox(poly)
		c = self.cell
		j0, j1 = max(0, int((z0 - grow - self.z0) / c)), min(self.nz - 1, int((z1 + grow - self.z0) / c) + 1)
		n = len(poly)
		for j in range(j0, j1 + 1):
			z = self.z0 + (j + 0.5) * c
			xs = []
			for k in range(n):
				a, b = poly[k], poly[(k + 1) % n]
				if (a[1] <= z < b[1]) or (b[1] <= z < a[1]):
					xs.append(a[0] + (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]))
			if len(xs) < 2:
				continue
			xa, xb = min(xs) - grow, max(xs) + grow
			i0, i1 = max(0, int(math.ceil((xa - self.x0) / c - 0.5))), min(self.nx - 1, int(math.floor((xb - self.x0) / c - 0.5)))
			row = j * self.nx
			for i in range(i0, i1 + 1):
				self.a[row + i] = 1

	def mark_disc(self, cx, cz, r):
		c = self.cell
		for j in range(max(0, int((cz - r - self.z0) / c)), min(self.nz - 1, int((cz + r - self.z0) / c) + 1) + 1):
			for i in range(max(0, int((cx - r - self.x0) / c)), min(self.nx - 1, int((cx + r - self.x0) / c) + 1) + 1):
				x, z = self.cxy(i, j)
				if (x - cx) ** 2 + (z - cz) ** 2 <= r * r:
					self.a[j * self.nx + i] = 1

	def mark_line(self, pts, step=None):
		step = step or self.cell * 0.5
		for p in sample(pts, step):
			i, j = int((p[0] - self.x0) / self.cell), int((p[1] - self.z0) / self.cell)
			if 0 <= i < self.nx and 0 <= j < self.nz:
				self.a[j * self.nx + i] = 1

	def mark_border(self):
		for i in range(self.nx):
			self.a[i] = 1
			self.a[(self.nz - 1) * self.nx + i] = 1
		for j in range(self.nz):
			self.a[j * self.nx] = 1
			self.a[j * self.nx + self.nx - 1] = 1

	def dist(self):
		"""Distance (m) from every cell centre to the nearest marked cell centre (marked cells: 0). List, row-major."""
		nx, nz = self.nx, self.nz
		cols = []
		for i in range(nx):
			f = [0.0 if self.a[j * nx + i] else BIG for j in range(nz)]
			cols.append(_dt1d(f, nz))
		out = [0.0] * (nx * nz)
		for j in range(nz):
			f = [cols[i][j] for i in range(nx)]
			d = _dt1d(f, nx)
			base = j * nx
			for i in range(nx):
				out[base + i] = math.sqrt(d[i]) * self.cell if d[i] < BIG / 2 else 1e6
		return out


def exact_clear(p, polys, bounds, limit=60.0):
	"""Distance from p to the nearest obstacle polygon or the map edge (polys: list of (bbox, poly))."""
	(x0, z0), (x1, z1) = bounds
	best = min(p[0] - x0, x1 - p[0], p[1] - z0, z1 - p[1])
	for (bx0, bz0, bx1, bz1), po in polys:
		if p[0] < bx0 - best or p[0] > bx1 + best or p[1] < bz0 - best or p[1] > bz1 + best:
			continue
		best = min(best, gm.pt_poly_dist(p, po))
		if best <= 0.0:
			return 0.0
	return best


def refine_open_circle(p, polys, bounds, start_step=2.0, allowed=None):
	"""Hill-climb the centre of the largest empty circle around p with exact distances (only through points `allowed(x, z)`
	accepts). Returns (x, z, r)."""
	cx, cz = p
	r = exact_clear((cx, cz), polys, bounds)
	s = start_step
	while s > 0.1:
		moved = False
		for dx, dz in ((s, 0), (-s, 0), (0, s), (0, -s), (s, s), (s, -s), (-s, s), (-s, -s)):
			if allowed is not None and not allowed(cx + dx, cz + dz):
				continue
			d = exact_clear((cx + dx, cz + dz), polys, bounds)
			if d > r + 1e-9:
				cx, cz, r, moved = cx + dx, cz + dz, d, True
		if not moved:
			s /= 2.0
	return cx, cz, r


# --------------------------------------------------------------------------------------------------------------
# forest strips along a polyline (flank track walls)
# --------------------------------------------------------------------------------------------------------------
def miter_normals(pts):
	"""Left normals (-tz, tx) at the nodes of a polyline, mitred (scaled by 1 / cos of half the turn, at most 1.7)."""
	norms = []
	for i in range(len(pts) - 1):
		dx, dz = pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]
		ln = math.hypot(dx, dz)
		norms.append((-dz / ln, dx / ln))
	out = [norms[0]]
	for i in range(1, len(pts) - 1):
		a, b = norms[i - 1], norms[i]
		mx, mz = a[0] + b[0], a[1] + b[1]
		ml = math.hypot(mx, mz)
		mx, mz = mx / ml, mz / ml
		cosh = max(0.59, mx * a[0] + mz * a[1])
		out.append((mx / cosh, mz / cosh))
	out.append(norms[-1])
	return out


def strip_quads(pts, d0, d1s, side=1):
	"""Convex quads (shared edges at the nodes) between the offsets d0 and d1s[i] of the polyline on its left (side=+1, the
	(-tz, tx) normal) or right (-1) side. Quads that turn out not to be convex are split into two triangles."""
	nm = miter_normals(pts)
	d0s = d0 if isinstance(d0, (list, tuple)) else [d0] * len(pts)
	inner = [(p[0] + side * n[0] * d, p[1] + side * n[1] * d) for p, n, d in zip(pts, nm, d0s)]
	outer = [(p[0] + side * n[0] * d, p[1] + side * n[1] * d) for p, n, d in zip(pts, nm, d1s)]
	out = []
	for i in range(len(pts) - 1):
		q = [inner[i], inner[i + 1], outer[i + 1], outer[i]]
		if gm.is_convex(q):
			out.append(q)
		else:
			out.append([inner[i], inner[i + 1], outer[i + 1]])
			out.append([inner[i], outer[i + 1], outer[i]])
	return out


# --------------------------------------------------------------------------------------------------------------
# visual trees inside a forest
# --------------------------------------------------------------------------------------------------------------
def fill_trees(polys, rng, spacing=6.0, margin=1.0, jitter=1.3):
	"""Jittered hex lattice of tree positions inside the union of convex `polys`, each >= `margin` m inside its polygon and at
	least spacing * 0.7 from every other tree. Deterministic for the given rng."""
	x0 = min(gm.bbox(p)[0] for p in polys)
	z0 = min(gm.bbox(p)[1] for p in polys)
	x1 = max(gm.bbox(p)[2] for p in polys)
	z1 = max(gm.bbox(p)[3] for p in polys)
	boxes = [gm.bbox(p) for p in polys]
	trees = []
	dz = spacing * 0.866
	j = 0
	z = z0
	while z <= z1:
		x = x0 + (spacing / 2.0 if j % 2 else 0.0)
		while x <= x1:
			jx, jz = rng.uniform(-jitter, jitter), rng.uniform(-jitter, jitter)
			p = (round(x + jx, 1), round(z + jz, 1))
			for (bx0, bz0, bx1, bz1), po in zip(boxes, polys):
				if p[0] < bx0 or p[0] > bx1 or p[1] < bz0 or p[1] > bz1:
					continue
				if inside_depth(p, po) >= margin:
					if all(math.hypot(p[0] - t[0], p[1] - t[1]) >= spacing * 0.7 for t in trees[-12:]):
						trees.append(p)
					break
			x += spacing
		z += dz
		j += 1
	# a second pass of the previous-row neighbours is not needed: the lattice spacing already keeps trees apart
	return trees


# --------------------------------------------------------------------------------------------------------------
# gaps between obstacles
# --------------------------------------------------------------------------------------------------------------
def pair_gaps(items, limit):
	"""All pairs (a, b, gap) of items [(id, poly)] closer than `limit` m (gap = polygon distance, 0 = touching / overlapping)."""
	boxes = [gm.bbox(po) for _, po in items]
	out = []
	for i in range(len(items)):
		for j in range(i + 1, len(items)):
			if gm.bbox_gap(items[i][1], items[j][1]) > limit:
				continue
			d = gm.poly_dist(items[i][1], items[j][1])
			if d < limit:
				out.append((items[i][0], items[j][0], d))
	return out


# --------------------------------------------------------------------------------------------------------------
# drive grid helpers
# --------------------------------------------------------------------------------------------------------------
def dijkstra(grid, src):
	"""Shortest drive (m) from the point `src` to every free cell of the 3 m drive grid (16 moves). List by cell index."""
	nx = grid.nx
	INF = 1e18
	dist = [INF] * (nx * grid.nz)
	k0 = grid.idx_of(src)
	if grid.blocked[k0]:
		raise ValueError("start %s is blocked on the drive grid" % (src,))
	dist[k0] = 0.0
	heap = [(0.0, k0)]
	cost = [math.hypot(dx, dz) * grid.CELL for dx, dz in grid.MOVES]
	while heap:
		d, k = heapq.heappop(heap)
		if d > dist[k]:
			continue
		i, j = k % nx, k // nx
		for (dx, dz), c in zip(grid.MOVES, cost):
			ni, nj = i + dx, j + dz
			if ni < 0 or nj < 0 or ni >= nx or nj >= grid.nz:
				continue
			nk = nj * nx + ni
			if grid.blocked[nk]:
				continue
			nd = d + c
			if nd < dist[nk]:
				dist[nk] = nd
				heapq.heappush(heap, (nd, nk))
	return dist


def drive_to(grid, dist, p, reach=14.0):
	"""Drive distance (m) from the Dijkstra source to the nearest free cell within `reach` m of p, plus the straight rest."""
	best = 1e18
	r = int(reach / grid.CELL) + 1
	ci, cj = grid.ix(p[0]), grid.iz(p[1])
	for j in range(max(0, cj - r), min(grid.nz - 1, cj + r) + 1):
		for i in range(max(0, ci - r), min(grid.nx - 1, ci + r) + 1):
			k = j * grid.nx + i
			if dist[k] >= 1e17:
				continue
			q = grid.cxy(i, j)
			e = math.hypot(q[0] - p[0], q[1] - p[1])
			if e <= reach and dist[k] + e < best:
				best = dist[k] + e
	return best


def flood(grid, sources, blocked_extra=None, corridor=None):
	"""Set (bytearray) of cells reachable from the source points (8-connected) when `blocked_extra` cells (bytearray) are
	blocked in addition to the grid's own; sources that are blocked are skipped."""
	nx = grid.nx
	seen = bytearray(nx * grid.nz)
	dq = []
	for s in sources:
		k = grid.idx_of(s)
		if grid.blocked[k] or (blocked_extra and blocked_extra[k]) or seen[k]:
			continue
		seen[k] = 1
		dq.append(k)
	while dq:
		k = dq.pop()
		i, j = k % nx, k // nx
		for dx, dz in grid.MOVES[:8]:
			ni, nj = i + dx, j + dz
			if 0 <= ni < nx and 0 <= nj < grid.nz:
				nk = nj * nx + ni
				if not seen[nk] and not grid.blocked[nk] and not (blocked_extra and blocked_extra[nk]):
					seen[nk] = 1
					dq.append(nk)
	return seen


def disc_cells(grid, centres, r):
	"""bytearray over the drive grid: 1 for cells within r m of any centre."""
	out = bytearray(grid.nx * grid.nz)
	for cx, cz in centres:
		for j in range(max(0, grid.iz(cz - r)), min(grid.nz - 1, grid.iz(cz + r)) + 1):
			for i in range(max(0, grid.ix(cx - r)), min(grid.nx - 1, grid.ix(cx + r)) + 1):
				q = grid.cxy(i, j)
				if (q[0] - cx) ** 2 + (q[1] - cz) ** 2 <= r * r:
					out[j * grid.nx + i] = 1
	return out


def line_cells(grid, pts, r):
	"""bytearray: 1 for cells within r m of the polyline."""
	out = bytearray(grid.nx * grid.nz)
	for p in sample(pts, grid.CELL * 0.8):
		for j in range(max(0, grid.iz(p[1] - r)), min(grid.nz - 1, grid.iz(p[1] + r)) + 1):
			for i in range(max(0, grid.ix(p[0] - r)), min(grid.nx - 1, grid.ix(p[0] + r)) + 1):
				q = grid.cxy(i, j)
				if (q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2 <= r * r:
					out[j * grid.nx + i] = 1
	return out


# --------------------------------------------------------------------------------------------------------------
# sight lines
# --------------------------------------------------------------------------------------------------------------
class ClearField:
	"""Distance (m) from every cell centre to the nearest obstacle (or the map edge) on a raster of `cell` m: used to ask whether a
	straight line is unobstructed (every sample of it at least `margin` m from every obstacle: a tank could drive it)."""

	def __init__(self, obstacles, bounds, cell=1.5):
		self.r = Raster(bounds, cell)
		for o in obstacles:
			if o.get("terrain") == "water":
				continue
			po = gm.poly_of(o)
			self.r.mark_poly(po, grow=0.5 * cell)
			for i in range(len(po)):  # thin tips: the edges themselves are obstacle too
				self.r.mark_line([po[i], po[(i + 1) % len(po)]], 0.4)
		self.r.mark_border()
		self.d = self.r.dist()

	def at(self, x, z):
		r = self.r
		i, j = int((x - r.x0) / r.cell), int((z - r.z0) / r.cell)
		if i < 0 or j < 0 or i >= r.nx or j >= r.nz:
			return 0.0
		return self.d[j * r.nx + i] - 0.5 * r.cell

	def clear_line(self, a, b, margin, step=1.2):
		n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / step))
		for k in range(n + 1):
			t = k / float(n)
			if self.at(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) < margin:
				return False
		return True


def longest_sight(field, pts, margin=1.5, step=2.0, max_len=260.0, band=12.0):
	"""Longest straight line between two points of the route `pts` (sampled every `step` m) that is unobstructed (>= `margin` m from every
	obstacle along its whole length) and stays within `band` m of the route (inside the corridor, not across open ground beside it).
	Returns (length_m, a, b)."""
	smp = sample(pts, step)
	mask = Raster(((field.r.x0, field.r.z0), (field.r.x1, field.r.z1)), field.r.cell)
	for p in smp:
		mask.mark_disc(p[0], p[1], band)
	best = (0.0, smp[0], smp[0])
	n = len(smp)

	def inside(a, b):
		k = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 1.5))
		for q in range(k + 1):
			t = q / float(k)
			x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
			i, j = int((x - mask.x0) / mask.cell), int((z - mask.z0) / mask.cell)
			if not (0 <= i < mask.nx and 0 <= j < mask.nz) or not mask.a[j * mask.nx + i]:
				return False
		return True

	for i in range(n):
		a = smp[i]
		j = min(n - 1, i + int(max_len / step))
		while j > i:
			b = smp[j]
			d = math.hypot(b[0] - a[0], b[1] - a[1])
			if d <= best[0]:
				j -= 1
				continue
			if field.clear_line(a, b, margin) and inside(a, b):
				best = (d, a, b)
				break
			j -= 1
	return best


def mark_discs(grid, discs, out):
	"""Mark (1) in the bytearray `out` every drive-grid cell within r of any (x, z, r) of `discs`."""
	for cx, cz, r in discs:
		for j in range(max(0, grid.iz(cz - r)), min(grid.nz - 1, grid.iz(cz + r)) + 1):
			for i in range(max(0, grid.ix(cx - r)), min(grid.nx - 1, grid.ix(cx + r)) + 1):
				q = grid.cxy(i, j)
				if (q[0] - cx) ** 2 + (q[1] - cz) ** 2 <= r * r:
					out[j * grid.nx + i] = 1
	return out
