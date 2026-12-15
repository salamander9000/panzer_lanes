"""Geometry helpers of the village farm part (pure Python on the buildings kit's geom.Mesh, no bpy).

Blender axes: X = footprint x (long axis), Y = footprint z (Godot -Z; the main facade faces Blender -Y = Godot +Z),
Z up, metres. Every face is oriented explicitly against a wanted normal (`orient`), so no helper depends on the
winding of its input.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "assets", "source", "world", "buildings"))

import geom as G  # noqa: E402
import parts as P  # noqa: E402


def orient(pts, want):
	n, _ = G.face_normal(pts)
	return list(pts) if G.dot(n, want) >= 0 else list(reversed(pts))


def F(m, pts, surf, want):
	"""Face with its normal turned toward `want` (local frame of the mesh's current transform)."""
	m.face(orient(pts, want), surf)


def ext(m, poly, o, u, v, w, surf, cap0=None, cap1=None, edge_surfs=None, skip=()):
	"""Polygon (2D in the plane o + x u + y v) extruded by w. Side faces outward; cap0 at the start plane faces -w,
	cap1 at the end plane faces +w. skip: edge indices without a side face."""
	area = 0.0
	n = len(poly)
	for i in range(n):
		a, b = poly[i], poly[(i + 1) % n]
		area += a[0] * b[1] - b[0] * a[1]
	sg = 1.0 if area > 0 else -1.0
	Pp = [G.add(o, G.add(G.mul(u, p[0]), G.mul(v, p[1]))) for p in poly]
	Q = [G.add(p, w) for p in Pp]
	for i in range(n):
		if i in skip:
			continue
		j = (i + 1) % n
		a, b = poly[i], poly[j]
		d = (sg * (b[1] - a[1]), -sg * (b[0] - a[0]))
		want = G.add(G.mul(u, d[0]), G.mul(v, d[1]))
		F(m, [Pp[i], Pp[j], Q[j], Q[i]], edge_surfs[i] if edge_surfs else surf, want)
	nw = G.norm(w)
	if cap0:
		F(m, Pp, cap0, G.mul(nw, -1))
	if cap1:
		F(m, Q, cap1, nw)


def beam(m, a, b, w, h, surf, bevel=0.0):
	"""Rectangular beam from point a to point b (cross-section w wide, h high, w horizontal)."""
	d = G.sub(b, a)
	ln = G.length(d)
	e1 = G.norm(d)
	ref = (0.0, 0.0, 1.0) if abs(e1[2]) < 0.95 else (1.0, 0.0, 0.0)
	e2 = G.norm(G.cross(ref, e1))
	e3 = G.cross(e1, e2)
	r = ((e1[0], e2[0], e3[0]), (e1[1], e2[1], e3[1]), (e1[2], e2[2], e3[2]))
	old = m.push(G.Xf(r, G.lerp(a, b, 0.5)))
	m.box((0, 0, 0), (ln, w, h), surf, bevel=bevel)
	m.pop(old)


def xbox(m, c, s, surf, yaw=0.0, tilt=0.0, bevel=0.0, top=None):
	"""Box rotated by yaw (deg, around Z) then tilted (deg, around its local X)."""
	old = m.push(G.translate(c) @ G.rotate((0, 0, 1), yaw) @ G.rotate((1, 0, 0), tilt))
	m.box((0, 0, 0), s, surf, bevel=bevel, top=top)
	m.pop(old)


def linspace(a, b, n):
	return [a + (b - a) * i / n for i in range(n + 1)]


# ------------------------------------------------------------------------------------------------ walls
def long_wall(m, x0, x1, y, z0, z1, surf, out_sign, holes=()):
	"""Flat wall in the plane y = const from x0 to x1, z0 to z1 (z1: number or function of x), facing out_sign * Y.
	holes: list of (xa, xb, za, zb) rectangles (inside the wall) left open."""
	zt = z1 if callable(z1) else (lambda x, _z=z1: _z)
	want = (0.0, float(out_sign), 0.0)
	hs = sorted(holes)
	xs = [x0]
	for h in hs:
		xs += [h[0], h[1]]
	xs.append(x1)
	# full-height strips between holes
	for i in range(0, len(xs), 2):
		a, b = xs[i], xs[i + 1]
		if b - a > 1e-4:
			F(m, [(a, y, z0), (b, y, z0), (b, y, zt(b)), (a, y, zt(a))], surf, want)
	for h in hs:
		a, b, za, zb = h
		if za - z0 > 1e-4:
			F(m, [(a, y, z0), (b, y, z0), (b, y, za), (a, y, za)], surf, want)
		F(m, [(a, y, zb), (b, y, zb), (b, y, zt(b)), (a, y, zt(a))], surf, want)


def gable_wall(m, x, y0, y1, prof, surf, out_sign):
	"""End wall in the plane x = const: polygon from (y0, 0) to (y1, 0) then up along prof (list of (y, z) from y1
	back to y0), facing out_sign * X."""
	pts = [(x, y0, 0.0), (x, y1, 0.0)] + [(x, yy, zz) for yy, zz in prof]
	F(m, pts, surf, (float(out_sign), 0.0, 0.0))


def niche(m, xa, xb, y_open, depth, za, zb, back, sides, floor, out_sign=-1):
	"""Inside of an opening in a wall at y = y_open (wall facing out_sign * Y): inward-facing back wall, side walls and
	floor, so the opening shows a dark room instead of the outside."""
	yi = y_open - out_sign * depth
	F(m, [(xa, yi, za), (xb, yi, za), (xb, yi, zb), (xa, yi, zb)], back, (0, out_sign, 0))
	F(m, [(xa, y_open, za), (xa, yi, za), (xa, yi, zb), (xa, y_open, zb)], sides, (1, 0, 0))
	F(m, [(xb, y_open, za), (xb, yi, za), (xb, yi, zb), (xb, y_open, zb)], sides, (-1, 0, 0))
	if floor:
		F(m, [(xa, y_open, za + 0.005), (xb, y_open, za + 0.005), (xb, yi, za + 0.005), (xa, yi, za + 0.005)], floor,
		  (0, 0, 1))
	return yi


# ------------------------------------------------------------------------------------------------ roofs
class SagRoof:
	"""Gable roof slab, ridge along X at y = yr, with a sagging ridge. Top surface: plane per slope minus
	sag * (1 - ((x - xm) / hl)^2) * (0.35 + 0.65 * (1 - |y - yr| / span)). Faces: top grid (nx segments along X, two
	rows per slope), fascia at the eave edges, verges at both ends, the underside only on the eave overhangs (wall
	lines ywF / ywB), a ridge cap. front_gap = (xa, xb): the front eave is cut back to the wall line between xa and xb
	(a wall dormer breaks the eave)."""

	def __init__(self, x0, x1, yF, yB, yr, zr, zF, zB, tr, sag=0.0, nx=8, ywF=None, ywB=None, lip=0.0, lip_drop=0.0):
		self.x0, self.x1, self.yF, self.yB, self.yr = x0, x1, yF, yB, yr
		self.zr, self.zF, self.zB, self.tr, self.sag, self.nx = zr, zF, zB, tr, sag, nx
		self.ywF, self.ywB = ywF, ywB
		self.xm, self.hl = (x0 + x1) / 2, (x1 - x0) / 2
		self.lip, self.lip_drop = lip, lip_drop  # rounded edges (thatch): the top rolls down by lip_drop over lip

	def plane(self, y):
		if y <= self.yr:
			return self.zF + (self.zr - self.zF) * (y - self.yF) / (self.yr - self.yF)
		return self.zr + (self.zB - self.zr) * (y - self.yr) / (self.yB - self.yr)

	def top(self, x, y):
		span = (self.yr - self.yF) if y <= self.yr else (self.yB - self.yr)
		f = 0.35 + 0.65 * max(0.0, 1 - abs(y - self.yr) / span)
		t = max(0.0, 1 - ((x - self.xm) / self.hl) ** 2)
		z = self.plane(y) - self.sag * t * f
		if self.lip > 0:
			d = min(y - self.yF, self.yB - y, x - self.x0, self.x1 - x)
			if d < self.lip:
				z -= self.lip_drop * (1 - max(0.0, d) / self.lip) ** 2
		return z

	def pt(self, x, y, dz=0.0):
		return (x, y, self.top(x, y) + dz)

	def build(self, m, roof, fascia, soffit, ridge=None, ends=(True, True), front_gap=None, xs_extra=(),
			  ridge_w=0.2, ridge_h=0.12, end_walls=None):
		lip = self.lip
		lx = [self.x0 + lip * 0.4, self.x0 + lip, self.x1 - lip, self.x1 - lip * 0.4] if lip > 0 else []
		xs = sorted(set([round(x, 5) for x in linspace(self.x0, self.x1, self.nx)] + [round(x, 5) for x in xs_extra]
						+ [round(x, 5) for x in lx]
						+ ([round(front_gap[0], 5), round(front_gap[1], 5)] if front_gap else [])))
		yF, yB, yr, tr = self.yF, self.yB, self.yr, self.tr
		ywF = self.ywF if self.ywF is not None else yF
		ywB = self.ywB if self.ywB is not None else yB
		rows_f = [yF, ywF, (ywF + yr) / 2, yr] if ywF > yF + 1e-4 else [yF, (yF + yr) / 2, yr]
		rows_b = [yr, (yr + ywB) / 2, ywB, yB] if ywB < yB - 1e-4 else [yr, (yr + yB) / 2, yB]
		if lip > 0:
			rows_f = sorted(set(round(v, 5) for v in rows_f + [yF + lip * 0.4, yF + lip]))
			rows_b = sorted(set(round(v, 5) for v in rows_b + [yB - lip * 0.4, yB - lip]))

		def in_gap(xa, xb):
			return front_gap is not None and xa >= front_gap[0] - 1e-6 and xb <= front_gap[1] + 1e-6

		for i in range(len(xs) - 1):
			xa, xb = xs[i], xs[i + 1]
			gap = in_gap(xa, xb)
			for rows in (rows_f, rows_b):
				for j in range(len(rows) - 1):
					ya, yb = rows[j], rows[j + 1]
					if gap and rows is rows_f and yb <= ywF + 1e-6:
						continue
					F(m, [self.pt(xa, ya), self.pt(xb, ya), self.pt(xb, yb), self.pt(xa, yb)], roof, (0, 0, 1))
			# eave fascia
			ye = ywF if gap else yF
			F(m, [self.pt(xa, ye), self.pt(xb, ye), self.pt(xb, ye, -tr), self.pt(xa, ye, -tr)], fascia, (0, -1, 0))
			F(m, [self.pt(xa, yB), self.pt(xb, yB), self.pt(xb, yB, -tr), self.pt(xa, yB, -tr)], fascia, (0, 1, 0))
			# underside on the overhangs
			if ywF > yF + 1e-4 and not gap:
				F(m, [self.pt(xa, yF, -tr), self.pt(xb, yF, -tr), self.pt(xb, ywF, -tr), self.pt(xa, ywF, -tr)], soffit,
				  (0, 0, -1))
			if ywB < yB - 1e-4:
				F(m, [self.pt(xa, ywB, -tr), self.pt(xb, ywB, -tr), self.pt(xb, yB, -tr), self.pt(xa, yB, -tr)], soffit,
				  (0, 0, -1))
		if front_gap:
			for x, sg in ((front_gap[0], 1), (front_gap[1], -1)):
				F(m, [self.pt(x, yF), self.pt(x, ywF), self.pt(x, ywF, -tr), self.pt(x, yF, -tr)], fascia, (sg, 0, 0))
		allrows = rows_f + rows_b[1:]
		for x, on, sg in ((self.x0, ends[0], -1), (self.x1, ends[1], 1)):
			if not on:
				continue
			for j in range(len(allrows) - 1):
				ya, yb = allrows[j], allrows[j + 1]
				F(m, [self.pt(x, ya), self.pt(x, yb), self.pt(x, yb, -tr), self.pt(x, ya, -tr)], fascia, (sg, 0, 0))
		if end_walls:
			# soffits under the verge overhangs, from the roof end back to the gable walls
			for x, xw in ((self.x0, end_walls[0]), (self.x1, end_walls[1])):
				for j in range(len(allrows) - 1):
					ya, yb = allrows[j], allrows[j + 1]
					F(m, [self.pt(x, ya, -tr), self.pt(x, yb, -tr), self.pt(xw, yb, -tr), self.pt(xw, ya, -tr)], soffit,
					  (0, 0, -1))
		if ridge:
			w, h = ridge_w, ridge_h
			for i in range(len(xs) - 1):
				xa, xb = xs[i], xs[i + 1]
				A = [(x, yr - w, self.top(x, yr - w) - 0.01) for x in (xa, xb)]
				B = [(x, yr, self.top(x, yr) + h) for x in (xa, xb)]
				C = [(x, yr + w, self.top(x, yr + w) - 0.01) for x in (xa, xb)]
				F(m, [A[0], A[1], B[1], B[0]], ridge, (0, -1, 1))
				F(m, [B[0], B[1], C[1], C[0]], ridge, (0, 1, 1))
			for x, sg in ((self.x0, -1), (self.x1, 1)):
				F(m, [(x, yr - w, self.top(x, yr - w) - 0.01), (x, yr, self.top(x, yr) + h),
					  (x, yr + w, self.top(x, yr + w) - 0.01)], ridge, (sg, 0, 0))

	def corrugated(self, m, xa, xb, ya, yb, surfs, edge, pitch=0.5, amp=0.06, dz=0.04, skew=0.0, sheet=4):
		"""Corrugated-iron sheets lying on the roof: ribs every `pitch` (crests amp above the troughs), lifted dz, a
		dark lower edge; `skew` shifts x with y (a skewed patch); the surface changes every `sheet` ribs (rust)."""
		n = max(2, int(round((xb - xa) / (pitch / 2))))
		n += n % 2
		xs = linspace(xa, xb, n)
		ys = [ya, (ya + yb) / 2, yb]

		def Pt(i, y, low=False):
			h = -0.01 if low else dz + (amp if i % 2 == 1 else 0.0)
			return self.pt(xs[i] + skew * (y - ya), y, h)

		for i in range(n):
			s = surfs[(i // (2 * sheet)) % len(surfs)]
			for j in range(2):
				F(m, [Pt(i, ys[j]), Pt(i + 1, ys[j]), Pt(i + 1, ys[j + 1]), Pt(i, ys[j + 1])], s, (0, 0, 1))
		lo = ya if self.plane(ya) < self.plane(yb) else yb
		sy = -1 if lo == ya else 1
		for i in range(n):
			F(m, [Pt(i, lo), Pt(i + 1, lo), Pt(i + 1, lo, True), Pt(i, lo, True)], edge, (0, sy, 0))
		for i, sg in ((0, -1), (n, 1)):
			F(m, [Pt(i, ya), Pt(i, yb), Pt(i, yb, True), Pt(i, ya, True)], edge, (sg, 0, 0))

	def blob(self, m, cx, cy, rx, ry, surf, seed, n=9, dz=0.015):
		"""Irregular flat patch lying on the roof (moss, lichen), a fan of triangles following the roof surface."""
		R = G.rng(seed)
		c = self.pt(cx, cy, dz)
		pts = []
		for i in range(n):
			a = 2 * math.pi * i / n
			k = 0.55 + 0.45 * R.random()
			pts.append(self.pt(cx + math.cos(a) * rx * k, cy + math.sin(a) * ry * k, dz))
		for i in range(n):
			F(m, [c, pts[i], pts[(i + 1) % n]], surf, (0, 0, 1))

	def patch(self, m, xa, xb, ya, yb, surf, dz=0.03, n=2, corrugated_edge=None):
		"""A thin sheet lying on the roof (newer tiles, a corrugated-iron repair) from (xa, ya) to (xb, yb)."""
		xs = linspace(xa, xb, n)
		for i in range(n):
			F(m, [self.pt(xs[i], ya, dz), self.pt(xs[i + 1], ya, dz), self.pt(xs[i + 1], yb, dz), self.pt(xs[i], yb, dz)],
			  surf, (0, 0, 1))
		e = corrugated_edge or surf
		lo, hi = (ya, yb) if self.plane(ya) < self.plane(yb) else (yb, ya)
		sy = -1 if lo < hi else 1
		for i in range(n):
			F(m, [self.pt(xs[i], lo, dz), self.pt(xs[i + 1], lo, dz), self.pt(xs[i + 1], lo, -0.01), self.pt(xs[i], lo, -0.01)],
			  e, (0, sy, 0))
		for x, sg in ((xa, -1), (xb, 1)):
			F(m, [self.pt(x, ya, dz), self.pt(x, yb, dz), self.pt(x, yb, -0.01), self.pt(x, ya, -0.01)], e, (sg, 0, 0))


# ------------------------------------------------------------------------------------------------ openings
def arch_pts(s, w, spring, rise, n=6):
	"""Segmental arch outline points from the right springing to the left one (s = centre along the wall)."""
	hw = w / 2
	R = (hw * hw + rise * rise) / (2 * rise)
	zc = spring + rise - R
	a0 = math.asin(hw / R)
	pts = []
	for i in range(n + 1):
		a = -a0 + 2 * a0 * i / n
		pts.append((s + R * math.sin(a), zc + R * math.cos(a)))
	return list(reversed(pts)), R, zc


def arch_door(m, wall, s, w, spring, rise, S, open_left=False, ring=0.42, proud=0.12, n_v=7):
	"""Segmental-arch cart door on a Wall: dressed jamb blocks and voussoirs proud of the wall, two plank leaves set
	back, iron straps, a dark void behind (and instead of the left leaf when open_left)."""
	old = m.push(wall.xf())
	pts, R_, zc = arch_pts(s, w, spring, rise, n=8)
	# dark void just in front of the wall plane
	outline = [(s - w / 2, 0.0), (s + w / 2, 0.0)] + pts  # pts run right -> left
	F(m, [(x, -0.006, z) for x, z in outline], S["dark"], (0, -1, 0))
	# leaves (right half / left half), set back from the ring face; pts run right -> left, pts[mid] = crown
	mid = len(pts) // 2
	g, e = 0.015, 0.02
	right = [(s + g, 0.0), (s + w / 2 - e, 0.0)] + [(min(x, s + w / 2 - e), z - e) for x, z in pts[:mid]] + \
		[(s + g, pts[mid][1] - e)]
	left = [(s - w / 2 + e, 0.0), (s - g, 0.0), (s - g, pts[mid][1] - e)] + \
		[(max(x, s - w / 2 + e), z - e) for x, z in pts[mid + 1:]]
	for lf in ([right] if open_left else [right, left]):
		ext(m, lf, (0, -0.05, 0), (1, 0, 0), (0, 0, 1), (0, 0.04, 0), S["door"], cap0=S["door"])
	# iron straps across the leaves
	for zz in (0.5, spring * 0.5 + 0.2, spring - 0.25):
		for sg in ((1,) if open_left else (-1, 1)):
			x0, x1 = (s + 0.05, s + w / 2 - 0.12) if sg > 0 else (s - w / 2 + 0.12, s - 0.05)
			m.box(((x0 + x1) / 2, -0.06, zz), (x1 - x0, 0.02, 0.09), S["iron"], skip=("+y",))
	# jambs: stacked dressed blocks, alternating widths
	nb = max(2, int(round(spring / 0.55)))
	bh = spring / nb
	for sg in (-1, 1):
		for i in range(nb):
			bw = ring if i % 2 == 0 else ring * 0.72
			cx = s + sg * (w / 2 + bw / 2)
			m.box((cx, -proud / 2 + 0.005, bh * (i + 0.5)), (bw, proud + 0.01, bh - 0.03), S["quoin"], skip=("+y",))
	# voussoirs: wedges between the inner arc and an outer arc
	a0 = math.asin((w / 2) / R_)
	for i in range(n_v):
		t0, t1 = -a0 + 2 * a0 * i / n_v, -a0 + 2 * a0 * (i + 1) / n_v
		r1 = R_ + ring * (1.25 if i == n_v // 2 else 1.0)
		quad = [(s + R_ * math.sin(t0), zc + R_ * math.cos(t0)), (s + R_ * math.sin(t1), zc + R_ * math.cos(t1)),
				(s + r1 * math.sin(t1), zc + r1 * math.cos(t1)), (s + r1 * math.sin(t0), zc + r1 * math.cos(t0))]
		# shrink a little for the joints
		cxq = sum(p[0] for p in quad) / 4
		czq = sum(p[1] for p in quad) / 4
		quad = [(cxq + (x - cxq) * 0.94, czq + (z - czq) * 0.94) for x, z in quad]
		ext(m, quad, (0, -proud, 0), (1, 0, 0), (0, 0, 1), (0, proud - 0.005, 0), S["quoin"], cap0=S["quoin"])
	m.pop(old)


def slit(m, wall, s, z0, h, S, w=0.14, surround=0.16):
	"""Narrow ventilation slit with a dressed surround (two jamb stones, lintel, sill)."""
	old = m.push(wall.xf())
	m.box((s, -0.01, z0 + h / 2), (w, 0.02, h), S["dark"], skip=("+y",))
	for sg in (-1, 1):
		m.box((s + sg * (w / 2 + surround / 2), -0.035, z0 + h / 2), (surround, 0.07, h + 0.1), S["quoin"], skip=("+y",))
	m.box((s, -0.04, z0 + h + 0.12), (w + 2 * surround + 0.14, 0.08, 0.2), S["quoin"], skip=("+y",))
	m.box((s, -0.04, z0 - 0.08), (w + 2 * surround + 0.06, 0.08, 0.14), S["quoin"], skip=("+y",))
	m.pop(old)


def plank_door(m, wall, s, w, h, S, surf=None, frame=None, step=None, straps=True, open_frac=0.0):
	"""Plank door (or hatch with z0 > 0 via h tuple) on a Wall: frame, leaf (or dark void), iron straps."""
	z0, z1 = (0.0, h) if not isinstance(h, tuple) else h
	old = m.push(wall.xf())
	fr = frame or S["oak"]
	fw = 0.12
	m.box((s, -0.035, z1 + fw / 2), (w + 2 * fw, 0.07, fw), fr, skip=("+y",))
	for sg in (-1, 1):
		m.box((s + sg * (w / 2 + fw / 2), -0.035, (z0 + z1) / 2), (fw, 0.07, z1 - z0), fr, skip=("+y",))
	if z0 > 0.05:
		m.box((s, -0.045, z0 - 0.05), (w + 2 * fw + 0.1, 0.09, 0.1), fr, skip=("+y",))
	m.box((s, -0.006, (z0 + z1) / 2), (w, 0.012, z1 - z0), S["dark"], skip=("+y",))
	lw = w * (1 - open_frac)
	if lw > 0.05:
		m.box((s - w / 2 + lw / 2, -0.03, (z0 + z1) / 2), (lw, 0.04, z1 - z0 - 0.02), surf or S["door"], skip=("+y",))
		if straps:
			for zz in (z0 + 0.25 * (z1 - z0), z0 + 0.78 * (z1 - z0)):
				m.box((s - w / 2 + lw * 0.42, -0.055, zz), (lw * 0.8, 0.015, 0.07), S["iron"], skip=("+y",))
	if step:
		m.box((s, -0.14, 0.06), (w + 0.4, 0.26, 0.12), step, skip=("+y",))
	m.pop(old)


# ------------------------------------------------------------------------------------------------ ruins and debris
def ash_floor(m, x0, x1, y0, y1, surf, seed, z=0.015, n=6, jit=0.35):
	"""Jagged burnt floor patch (one upward face) over the rectangle."""
	R = G.rng(seed)
	pts = []
	for k, (a, b) in enumerate((((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0)))):
		for i in range(n):
			t = i / n
			p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
			if i > 0:
				# jitter inward only
				dx, dy = (b[1] - a[1]), -(b[0] - a[0])
				L = math.hypot(dx, dy)
				d = -R.random() * jit
				p = (p[0] + dx / L * d, p[1] + dy / L * d)
			pts.append((p[0], p[1], z))
	F(m, pts, surf, (0, 0, 1))


def debris(m, seed, x0, x1, y0, y1, n, kinds, hmax=0.32, sizes=None):
	"""Flat low debris (tiles, stones, boards) scattered in the rectangle, every piece below hmax."""
	R = G.rng(seed)
	for i in range(n):
		surf, kind = kinds[i % len(kinds)]
		x = x0 + (x1 - x0) * R.random()
		y = y0 + (y1 - y0) * R.random()
		if kind == "tile":
			s = (0.4 + 0.35 * R.random(), 0.28 + 0.2 * R.random(), 0.04)
			tilt = (R.random() - 0.5) * 16
		elif kind == "stone":
			s = (0.22 + 0.3 * R.random(), 0.18 + 0.22 * R.random(), 0.1 + 0.12 * R.random())
			tilt = (R.random() - 0.5) * 12
		elif kind == "board":
			s = (1.0 + 1.4 * R.random(), 0.16 + 0.08 * R.random(), 0.05)
			tilt = (R.random() - 0.5) * 8
		else:  # beam
			s = (1.6 + 1.6 * R.random(), 0.2, 0.18)
			tilt = 0.0
		r = max(s[0], s[1]) / 2 + 0.05
		x = min(max(x, x0 + r), x1 - r) if x1 - x0 > 2 * r else (x0 + x1) / 2
		y = min(max(y, y0 + r), y1 - r) if y1 - y0 > 2 * r else (y0 + y1) / 2
		ext_h = abs(math.sin(math.radians(tilt))) * s[1] / 2 + s[2] / 2 * math.cos(math.radians(tilt))
		z = min(ext_h + 0.01 + R.random() * 0.06, hmax - ext_h)
		xbox(m, (x, y, z), s, surf, yaw=R.random() * 180, tilt=tilt, bevel=0.025 if kind == "stone" else 0.0)


def stub_line(m, seed, x0, x1, y, thick, hmin, hmax, surf, along="x", n=None, gaps=()):
	"""Low foundation stub of a fallen wall: a row of blocks of random height between hmin and hmax."""
	R = G.rng(seed)
	L = x1 - x0
	n = n or max(1, int(L / 0.9))
	seg = L / n
	for i in range(n):
		a = x0 + i * seg
		b = a + seg * (0.9 + 0.08 * R.random())
		if any(a < g1 and b > g0 for g0, g1 in gaps):
			continue
		h = hmin + (hmax - hmin) * R.random()
		c = ((a + b) / 2, y, h / 2)
		s = (b - a, thick * (0.85 + 0.15 * R.random()), h)
		if along == "y":
			c = (y, (a + b) / 2, h / 2)
			s = (s[1], s[0], h)
		m.box(c, s, surf, bevel=0.03)


def mirror_x(mesh, name=None):
	"""Mirror copy (x -> -x) with every face reversed (normals stay outward); same face order (UVs can be shared)."""
	out = G.Mesh(name or mesh.name)
	out.verts = [(-v[0] + 0.0, v[1], v[2]) for v in mesh.verts]
	out.faces = [tuple(reversed(f)) for f in mesh.faces]
	out.surfs = list(mesh.surfs)
	return out


def patch_poly(m, seed, c, r, surf, z=0.025, n=7):
	"""Irregular flat patch (dust / ash) around c with radius ~r."""
	R = G.rng(seed)
	pts = []
	for i in range(n):
		a = 2 * math.pi * i / n
		rr = r * (0.65 + 0.35 * R.random())
		pts.append((c[0] + math.cos(a) * rr * 1.3, c[1] + math.sin(a) * rr, z))
	F(m, pts, surf, (0, 0, 1))


def spill(m, seed, rx1, xe, y0, y1, kinds, dust=None):
	"""Debris of a burnt-out barn outside the remnant: a spill band next to the remnant, bands along the fallen long
	walls, a few pieces near the far gable, the middle of the drive strip kept sparse; dust patches."""
	debris(m, seed, rx1 + 0.1, rx1 + 2.4, y0 + 0.3, y1 - 0.3, 16, kinds)
	debris(m, seed + 1, rx1 + 0.1, xe - 0.3, y0 + 0.2, y0 + 1.4, 10, kinds)
	debris(m, seed + 2, rx1 + 0.1, xe - 0.3, y1 - 1.4, y1 - 0.2, 10, kinds)
	debris(m, seed + 3, xe - 1.8, xe - 0.3, y0 + 0.3, y1 - 0.3, 7, kinds)
	debris(m, seed + 4, rx1 + 2.4, xe - 1.8, y0 + 1.4, y1 - 1.4, 5, kinds)
	if dust:
		R = G.rng(seed + 5)
		for i in range(3):
			x = rx1 + 1.0 + (xe - rx1 - 2.0) * (i + R.random()) / 3
			y = y0 + 1.2 + (y1 - y0 - 2.4) * R.random()
			patch_poly(m, seed + 10 + i, (x, y), 0.5 + 0.4 * R.random(), dust, z=0.022 + 0.004 * i)


# ------------------------------------------------------------------------------------------------ ruin recipes (round 2)
def rubble_floor(m, seed, x0, x1, y0, y1, box, surf, n=9, jit=0.45, z=0.012):
	"""Rubble / dust floor over the old building outline; the edge jitters in and out (spill breaking the rectangle),
	clamped to box = (bx0, by0, bx1, by1)."""
	R = G.rng(seed)
	pts = []
	for (a, b) in (((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))):
		for i in range(n):
			t = i / n
			p = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
			dx, dy = (b[1] - a[1]), -(b[0] - a[0])
			L = math.hypot(dx, dy)
			d = (R.random() * 2 - 0.8) * jit
			p = [p[0] + dx / L * d, p[1] + dy / L * d]
			p = [min(max(p[0], box[0]), box[2]), min(max(p[1], box[1]), box[3])]
			pts.append((p[0], p[1], z))
	F(m, pts, surf, (0, 0, 1))


def blobs(m, seed, items, surf, z0=0.022):
	"""Irregular flat patches [(cx, cy, rx, ry)] (ash, burnt floor) at stepped heights (no coplanar overlaps)."""
	for i, (cx, cy, rx, ry) in enumerate(items):
		R = G.rng(seed + i)
		n = 10
		pts = []
		for k in range(n):
			a = 2 * math.pi * k / n
			f = 0.6 + 0.4 * R.random()
			pts.append((cx + math.cos(a) * rx * f, cy + math.sin(a) * ry * f, z0 + 0.004 * i))
		F(m, pts, surf, (0, 0, 1))


def broken_stubs(m, seed, a0, a1, c, thick, surf, along="x", out=-1, hmin=0.1, hmax=0.33, gap=0.35, lim=None):
	"""Foundation of a fallen wall: pieces 0.4-3 m long with ~gap of the length missing, heights hmin-hmax, a few
	tumbled outward (out = sign of the outside along the cross axis), clamped to lim = (lo, hi) on the cross axis."""
	R = G.rng(seed)
	s = a0
	while s < a1 - 0.3:
		if R.random() < gap:
			s += 0.5 + 1.3 * R.random()
			continue
		ln = min(0.4 + 2.6 * R.random() ** 1.5, a1 - s)
		h = hmin + (hmax - hmin) * R.random()
		tumbled = R.random() < 0.25
		off = out * (0.15 + 0.25 * R.random()) if tumbled else (R.random() - 0.5) * 0.08
		cc = c + off
		if lim:
			cc = min(max(cc, lim[0] + thick / 2 + 0.05), lim[1] - thick / 2 - 0.05)
		yaw = (R.random() - 0.5) * (16 if tumbled else 5)
		hh = h * (0.6 if tumbled else 1.0)
		if along == "x":
			xbox(m, (s + ln / 2, cc, hh / 2), (ln, thick * (0.75 + 0.25 * R.random()), hh), surf, yaw=yaw)
		else:
			xbox(m, (cc, s + ln / 2, hh / 2), (thick * (0.75 + 0.25 * R.random()), ln, hh), surf, yaw=yaw)
		s += ln + 0.05


def scatter(m, seed, region, n, kinds, hmax=0.32):
	"""Low debris by kind in region (x0, x1, y0, y1): block (dressed / rubble stone), tile (shard), board (long thin),
	sheet (corrugated sheet), lump (daub lump), oak (long dark beam); every piece below hmax and inside region."""
	R = G.rng(seed)
	x0, x1, y0, y1 = region
	for i in range(n):
		surf, kind = kinds[i % len(kinds)]
		tilt = 0.0
		if kind == "block":
			s = (0.3 + 0.3 * R.random(), 0.22 + 0.2 * R.random(), 0.16 + 0.1 * R.random())
			tilt = (R.random() - 0.5) * 14
		elif kind == "tile":
			s = (0.35 + 0.3 * R.random(), 0.25 + 0.15 * R.random(), 0.035)
			tilt = (R.random() - 0.5) * 18
		elif kind == "board":
			s = (1.6 + 1.6 * R.random(), 0.18 + 0.06 * R.random(), 0.04)
			tilt = (R.random() - 0.5) * 6
		elif kind == "sheet":
			s = (1.8 + 0.6 * R.random(), 0.85, 0.035)
			tilt = (R.random() - 0.5) * 8
		elif kind == "lump":
			s = (0.25 + 0.35 * R.random(), 0.2 + 0.3 * R.random(), 0.12 + 0.12 * R.random())
			tilt = (R.random() - 0.5) * 24
		else:  # oak beam
			s = (2.0 + 1.6 * R.random(), 0.22, 0.2)
		yaw = R.random() * 180
		if max(s[0], s[1]) > 0.9 and min(x1 - x0, y1 - y0) < max(s[0], s[1]) + 0.2:
			# long pieces in a narrow band lie along the band
			yaw = (0.0 if x1 - x0 >= y1 - y0 else 90.0) + (R.random() - 0.5) * 24
		c, sn = abs(math.cos(math.radians(yaw))), abs(math.sin(math.radians(yaw)))
		ex = c * s[0] / 2 + sn * s[1] / 2 + 0.05
		ey = sn * s[0] / 2 + c * s[1] / 2 + 0.05
		x = x0 + ex + (x1 - x0 - 2 * ex) * R.random() if x1 - x0 > 2 * ex else (x0 + x1) / 2
		y = y0 + ey + (y1 - y0 - 2 * ey) * R.random() if y1 - y0 > 2 * ey else (y0 + y1) / 2
		eh = abs(math.sin(math.radians(tilt))) * s[1] / 2 + s[2] / 2 * math.cos(math.radians(tilt))
		z = min(eh + 0.005 + R.random() * 0.05, hmax - eh)
		xbox(m, (x, y, z), s, surf, yaw=yaw, tilt=tilt, bevel=0.04 if kind in ("block", "lump") and i % 4 == 0 else 0.0)
