"""Building parts for the world buildings kit: gable / hip / lean-to blocks, wall openings, chimneys, quoins, ruined
walls, sandbags, crates. Pure Python on geom.Mesh (no bpy). Coordinates: Blender X right, Y forward, Z up, metres.

Every block is built in a local frame (ridge along local X, centred at the origin) and placed with Mesh.push(Xf).
"""
import math

import geom as G


def place(cx, cy, rot_deg=0.0):
	return G.translate((cx, cy, 0.0)) @ G.rotate((0, 0, 1), rot_deg)


class Wall:
	"""A wall face: origin on the outer face at ground, `a` along the wall (to the right seen from outside), outward
	normal n. Local frame for parts: x = along the wall, y = INTO the wall (so -y protrudes), z = up."""

	def __init__(self, origin, n):
		self.o = origin
		self.n = G.norm(n)
		self.a = G.cross((0, 0, 1), self.n)

	def xf(self):
		a, n = self.a, self.n
		r = ((a[0], -n[0], 0.0), (a[1], -n[1], 0.0), (a[2], -n[2], 1.0))
		return G.Xf(r, self.o)


def block_walls(m, L, D, wall, plinth=None, plinth_h=0.45, sides=("-y", "+y", "-x", "+x"), gable=None, eave=2.8,
				ridge_under=None, end_surf=None):
	"""Rectangular walls x in [-L/2, L/2], y in [-D/2, D/2] up to eave; gable = 'x' puts triangular gables on the
	x ends up to ridge_under (ridge along local X). Wall tops stay open (the roof covers them)."""
	hx, hy = L / 2, D / 2
	es = end_surf or wall
	if gable == "x":
		# long walls + gable ends as one prism along X (cross-section in y, z)
		poly = [(-hy, 0.0), (hy, 0.0), (hy, eave), (0.0, ridge_under), (-hy, eave)]
		m.prism(poly, (-hx, 0, 0), (0, 1, 0), (0, 0, 1), (L, 0, 0), wall,
				cap0=es if "-x" in sides else None, cap1=es if "+x" in sides else None,
				edge_surfs=[wall, wall, wall, wall, wall],
				skip_edges=tuple(i for i, k in ((0, None), (1, "+y"), (2, None), (3, None), (4, "-y")) if k is None or k not in sides))
	else:
		for k, c, s in (("-y", (0, -hy, eave / 2), (L, 0.0, eave)), ("+y", (0, hy, eave / 2), (L, 0.0, eave)),
						("-x", (-hx, 0, eave / 2), (0.0, D, eave)), ("+x", (hx, 0, eave / 2), (0.0, D, eave))):
			if k not in sides:
				continue
			x0, x1 = c[0] - s[0] / 2, c[0] + s[0] / 2
			y0, y1 = c[1] - s[1] / 2, c[1] + s[1] / 2
			if k == "-y":
				m.face([(x0, y0, 0), (x1, y0, 0), (x1, y0, eave), (x0, y0, eave)], wall)
			elif k == "+y":
				m.face([(x1, y1, 0), (x0, y1, 0), (x0, y1, eave), (x1, y1, eave)], wall)
			elif k == "-x":
				m.face([(x0, y1, 0), (x0, y0, 0), (x0, y0, eave), (x0, y1, eave)], wall)
			else:
				m.face([(x1, y0, 0), (x1, y1, 0), (x1, y1, eave), (x1, y0, eave)], wall)
	if plinth:
		t = 0.035
		for k in sides:
			if k in ("-y", "+y"):
				sy = -1 if k == "-y" else 1
				m.box((0, sy * (hy + t / 2 - 0.005), plinth_h / 2), (L + 2 * t, t + 0.01, plinth_h), plinth,
					  skip=("+y" if sy < 0 else "-y",))
			else:
				sx = -1 if k == "-x" else 1
				m.box((sx * (hx + t / 2 - 0.005), 0, plinth_h / 2), (t + 0.01, D + 2 * t, plinth_h), plinth,
					  skip=("+x" if sx < 0 else "-x",))


def gable_roof(m, L, D, eave, ridge_top, ov_x, ov_y, roof, verge, soffit, tr=0.2, ridge=None, ends=(True, True),
			   gutter=None, fascia=None):
	"""Gable roof slab, ridge along local X. Wall faces at y = +-D/2 carry the slab underside at `eave`.
	Returns (top_z(y), bottom_z(y), Y0) helpers."""
	hy = D / 2
	k = (ridge_top - eave - tr) / hy
	Y0 = hy + ov_y

	def top(y):
		return ridge_top - k * abs(y)

	def bot(y):
		return top(y) - tr

	fas = fascia or verge
	# underside only on the eave overhang strips (inside the walls it is never seen)
	poly = [(-Y0, bot(-Y0)), (-hy, bot(-hy)), (0.0, bot(0.0)), (hy, bot(hy)), (Y0, bot(Y0)), (Y0, top(Y0)),
			(0.0, top(0.0)), (-Y0, top(-Y0))]
	x0 = -L / 2 - (ov_x if ends[0] else 0.0)
	x1 = L / 2 + (ov_x if ends[1] else 0.0)
	m.prism(poly, (x0, 0, 0), (0, 1, 0), (0, 0, 1), (x1 - x0, 0, 0), roof, cap0=None, cap1=None,
			edge_surfs=[soffit, soffit, soffit, soffit, fas, roof, roof, fas], skip_edges=(1, 2))
	# verge ends as two quads each (one concave chevron would waste its whole bounding box in the atlas)
	for x, on, sg in ((x0, ends[0], -1), (x1, ends[1], 1)):
		if not on:
			continue
		for ya, yb in ((-Y0, 0.0), (0.0, Y0)):
			q = [(x, ya, bot(ya)), (x, yb, bot(yb)), (x, yb, top(yb)), (x, ya, top(ya))]
			if sg < 0:
				q.reverse()
			m.face(q, verge)
	if ridge:
		# raised verge tiles along both gable edges of both slopes (crisp roof outline from above)
		for x, on in ((x0, ends[0]), (x1, ends[1])):
			if not on:
				continue
			xi = x + (0.09 if x < 0 else -0.09)
			for ya, yb in ((-Y0, 0.0), (0.0, Y0)):
				n = 2
				for kk in range(n):
					t0, t1 = kk / n, (kk + 1) / n
					y0_, y1_ = ya + (yb - ya) * t0, ya + (yb - ya) * t1
					q0 = (xi - 0.09, y0_, top(y0_) - 0.01)
					q1 = (xi + 0.09, y0_, top(y0_) - 0.01)
					q2 = (xi + 0.09, y1_, top(y1_) - 0.01)
					q3 = (xi - 0.09, y1_, top(y1_) - 0.01)
					up = (0, 0, 0.06)
					tq = [G.add(q, up) for q in (q0, q1, q2, q3)]
					fq = tq if ya < 0 else [tq[1], tq[0], tq[3], tq[2]]
					n_, _ = G.face_normal(fq)
					if n_[2] < 0:
						fq.reverse()
					m.face(fq, ridge)
					for a_, b_ in ((q0, q3), (q2, q1)):
						sq = [a_, b_, G.add(b_, up), G.add(a_, up)]
						nn, _ = G.face_normal(sq)
						if G.dot(nn, (a_[0] - xi, 0, 0)) < 0:
							sq.reverse()
						m.face(sq, ridge)
		w, hgt = 0.17, 0.1
		rp = [(-w, top(0) - 0.07), (w, top(0) - 0.07), (w * 0.62, top(0) + hgt), (-w * 0.62, top(0) + hgt)]
		m.prism(rp, (x0 + 0.02, 0, 0), (0, 1, 0), (0, 0, 1), (x1 - x0 - 0.04, 0, 0), ridge, cap0=ridge, cap1=ridge)
	if gutter:
		for sy in (-1, 1):
			m.box((0.5 * (x0 + x1), sy * (Y0 - 0.075), bot(Y0) - 0.04), (x1 - x0 - 0.06, 0.13, 0.11), gutter)
	return top, bot, Y0


def hip_roof(m, L, D, eave, ridge_top, ov, roof, fascia, fascia_h=0.18, ridge=None):
	"""Hipped roof over walls L x D (local), equal pitch on all four sides, eave overhang ov."""
	X0, Y0 = L / 2 + ov, D / 2 + ov
	k = (ridge_top - eave) / (D / 2)
	ze = eave - k * ov + fascia_h * 0.5
	zr = ze + k * Y0
	xr = max(0.05, X0 - Y0)
	m.prism([(-X0, -Y0), (X0, -Y0), (X0, Y0), (-X0, Y0)], (0, 0, ze - fascia_h), (1, 0, 0), (0, 1, 0),
			(0, 0, fascia_h), fascia)
	E = [(-X0, -Y0, ze), (X0, -Y0, ze), (X0, Y0, ze), (-X0, Y0, ze)]
	R0, R1 = (-xr, 0.0, zr), (xr, 0.0, zr)
	m.face([E[0], E[1], R1, R0], roof)
	m.face([E[2], E[3], R0, R1], roof)
	m.face([E[1], E[2], R1], roof)
	m.face([E[3], E[0], R0], roof)
	if ridge:
		w, hgt = 0.16, 0.09
		rp = [(-w, zr - 0.07), (w, zr - 0.07), (w * 0.6, zr + hgt), (-w * 0.6, zr + hgt)]
		m.prism(rp, (-xr - 0.1, 0, 0), (0, 1, 0), (0, 0, 1), (2 * xr + 0.2, 0, 0), ridge, cap0=ridge, cap1=ridge)
		for sx in (-1, 1):  # hip ridges
			a = (sx * xr, 0.0, zr + 0.02)
			for sy in (-1, 1):
				b = G.lerp(a, (sx * X0, sy * Y0, ze + 0.02), 0.93)
				d = G.norm(G.sub(b, a))
				side = G.norm(G.cross(d, (0, 0, 1)))
				h = 0.09
				q0 = G.add(a, G.mul(side, h))
				q1 = G.add(b, G.mul(side, h))
				q2 = G.add(b, G.mul(side, -h))
				q3 = G.add(a, G.mul(side, -h))
				top0 = G.add(a, (0, 0, 0.07))
				top1 = G.add(b, (0, 0, 0.07))
				for tri in ([q0, q1, top1, top0], [q2, q3, top0, top1]):
					n, _ = G.face_normal(tri)
					if n[2] < 0:
						tri.reverse()
					m.face(tri, ridge)

	def top(x, y):
		return min(zr - k * abs(y), zr - k * max(0.0, abs(x) - xr))

	return top, ze


def mono_roof(m, x0, x1, y_lo, y_hi, z_lo, z_hi, roof, edge, soffit, tr=0.16, ridge=None, ov=0.3):
	"""Lean-to roof slab from the low eave (y_lo, z_lo top) to the high side (y_hi, z_hi top), along X. The underside
	exists only on the first `ov` metres from the low eave (the overhang)."""
	sg = 1 if y_hi > y_lo else -1
	ym = y_lo + sg * min(ov, abs(y_hi - y_lo))
	zm = z_lo + (z_hi - z_lo) * (ym - y_lo) / (y_hi - y_lo)
	if y_lo < y_hi:
		poly = [(y_lo, z_lo - tr), (ym, zm - tr), (y_hi, z_hi - tr), (y_hi, z_hi), (y_lo, z_lo)]
		es = [soffit, soffit, edge, roof, edge]
		skip = (1,)
	else:
		poly = [(y_hi, z_hi - tr), (ym, zm - tr), (y_lo, z_lo - tr), (y_lo, z_lo), (y_hi, z_hi)]
		es = [soffit, soffit, edge, roof, edge]
		skip = (0,)
	m.prism(poly, (x0, 0, 0), (0, 1, 0), (0, 0, 1), (x1 - x0, 0, 0), roof, cap0=edge, cap1=edge, edge_surfs=es,
			skip_edges=skip)


def window(m, wall, s, z0, w, h, S, shutters="open", mullion=True, sill=True, lintel=True, seed=0):
	"""Window on a Wall at along-position s, sill height z0. S: surfaces dict with frame, glass, sill, lintel,
	shutter. shutters: open | closed | half | none."""
	old = m.push(wall.xf())
	fw, fd = 0.08, 0.05
	z1 = z0 + h
	m.box((s, -fd / 2 + 0.01, z0 + h / 2), (w + 2 * fw, fd + 0.02, h + 2 * fw), S["frame"], skip=("+y",))
	y = -fd - 0.005
	if shutters == "closed":
		m.box((s, -fd - 0.02, z0 + h / 2), (w + 0.06, 0.04, h + 0.04), S["shutter"], skip=("+y",))
	else:
		m.face([(s - w / 2, y, z0), (s + w / 2, y, z0), (s + w / 2, y, z1), (s - w / 2, y, z1)], S["glass"])
		if mullion:
			y2 = y - 0.006
			m.face([(s - 0.03, y2, z0), (s + 0.03, y2, z0), (s + 0.03, y2, z1), (s - 0.03, y2, z1)], S["frame"])
			zm = z0 + h * 0.62
			m.face([(s - w / 2, y2, zm - 0.03), (s + w / 2, y2, zm - 0.03), (s + w / 2, y2, zm + 0.03),
					(s - w / 2, y2, zm + 0.03)], S["frame"])
		if shutters in ("open", "half"):
			sw = w / 2 + 0.03
			sides = (-1, 1) if shutters == "open" else (-1,)
			for sg in sides:
				m.box((s + sg * (w / 2 + fw + sw / 2 + 0.015), -0.025, z0 + h / 2), (sw, 0.04, h + 0.04), S["shutter"],
					  skip=("+y",))
			if shutters == "half":
				m.box((s + w / 4 + 0.015, -fd - 0.02, z0 + h / 2), (w / 2 + 0.03, 0.04, h + 0.04), S["shutter"],
					  skip=("+y",))
	if sill:
		m.box((s, -0.07, z0 - fw - 0.04), (w + 2 * fw + 0.16, 0.14, 0.08), S["sill"], skip=("+y",))
	if lintel:
		m.box((s, -0.035, z1 + fw + 0.08), (w + 2 * fw + 0.2, 0.07, 0.16), S["lintel"], skip=("+y",))
	m.pop(old)


def door(m, wall, s, w, h, S, step=True, arch=False, double=False):
	old = m.push(wall.xf())
	fw = 0.09
	m.box((s, -0.03, (h + fw) / 2), (w + 2 * fw, 0.08, h + fw), S["frame"], skip=("+y",))
	if double:
		for sg in (-1, 1):
			m.box((s + sg * w / 4, -0.075, h / 2 - 0.02), (w / 2 - 0.02, 0.03, h - 0.06), S["door"], skip=("+y",))
	else:
		m.box((s, -0.075, h / 2 - 0.02), (w, 0.03, h - 0.06), S["door"], skip=("+y",))
	if S.get("lintel"):
		m.box((s, -0.04, h + fw + 0.08), (w + 2 * fw + 0.24, 0.08, 0.16), S["lintel"], skip=("+y",))
	if step:
		m.box((s, -0.16, 0.07), (w + 0.4, 0.3, 0.14), S["sill"], skip=("+y",))
	m.pop(old)


def quoins(m, L, D, z0, z1, surf, course=0.3, long=0.5, short=0.28, proud=0.03):
	"""Dressed corner stones on the four corners of an L x D block (local frame), alternating long / short."""
	hx, hy = L / 2, D / 2
	n = max(1, int((z1 - z0) / course))
	ch = (z1 - z0) / n
	for sx in (-1, 1):
		for sy in (-1, 1):
			for i in range(n):
				lx, ly = (long, short) if (i + (sx > 0) + (sy > 0)) % 2 == 0 else (short, long)
				zc = z0 + (i + 0.5) * ch
				c = (sx * (hx - lx / 2 + proud), sy * (hy - ly / 2 + proud), zc)
				m.box(c, (lx, ly, ch - 0.035), surf, skip=("+x" if sx < 0 else "-x", "+y" if sy < 0 else "-y"))


def chimney(m, cx, cy, z0, z1, sx, sy, body, cap, pot, bevel=0.03, pots=2):
	"""Chimney stack from z0 (under the roof) to z1 (top of the pots)."""
	cap_h = 0.1
	pot_h = 0.3 if pots else 0.0
	zt = z1 - pot_h - cap_h
	m.box((cx, cy, (z0 + zt) / 2), (sx, sy, zt - z0), body, bevel=bevel)
	m.box((cx, cy, zt + cap_h / 2), (sx + 0.12, sy + 0.12, cap_h), cap, bevel=0.02)
	for i in range(pots):
		px = cx + (i - (pots - 1) / 2) * (sx * 0.45)
		m.box((px, cy, zt + cap_h + pot_h / 2), (0.18, 0.18, pot_h), pot, bevel=0.015)


def gutters_downpipe(m, x, y, z_top, surf, s=0.09):
	m.box((x, y, z_top / 2), (s, s, z_top), surf)


def ruin_wall(m, wall, segs, t, outer, inner, broken, seed=0, clip=None):
	"""Broken wall with thickness t (into the building). segs: list of 2D outline polygons (s, z) in the wall plane,
	counter-clockwise; edges whose both ends lie above 0.05 m and are not vertical take the `broken` surface.
	clip = (s0, s1): clamp the outline to that range (walls that butt between the two full-length walls, so no end
	face lies in another wall's outer plane: coplanar ends z-fight and bake black)."""
	old = m.push(wall.xf())
	for poly in segs:
		if clip:
			poly = [(min(max(s, clip[0]), clip[1]), z) for s, z in poly]
			dedup = []
			for q in poly:
				if not dedup or q != dedup[-1]:
					dedup.append(q)
			poly = dedup[:-1] if len(dedup) > 1 and dedup[0] == dedup[-1] else dedup
			if len(poly) < 3:
				continue
		n = len(poly)
		es = []
		for i in range(n):
			a, b = poly[i], poly[(i + 1) % n]
			horizontalish = abs(b[0] - a[0]) > 1e-4
			if (a[1] > 0.05 or b[1] > 0.05) and horizontalish:
				es.append(broken)
			else:
				es.append(outer)
		# polygon in local (x, z) plane: u = x, v = z, extrude +y (inward)
		m.prism(poly, (0, 0, 0), (1, 0, 0), (0, 0, 1), (0, t, 0), outer, cap0=outer, cap1=inner, edge_surfs=es)
	m.pop(old)


def jagged(s0, s1, z_left, z_right, seed, amp=0.5, n=5, z_min=0.3):
	"""Outline points of a broken top from s1 back to s0 (for CCW wall polygons: bottom left -> bottom right -> up)."""
	R = G.rng(seed)
	pts = []
	for i in range(n + 1):
		t = 1 - i / n
		s = s0 + (s1 - s0) * t
		z = z_left + (z_right - z_left) * t
		if 0 < i < n:
			z += (R.random() - 0.5) * 2 * amp
			s += (R.random() - 0.5) * (s1 - s0) / n * 0.5
		pts.append((s, max(z_min, z)))
	return pts


def sandbag_row(m, x0, x1, y, z, surf, bag=(0.55, 0.32, 0.16), along="x", seed=0, offset=0.0, surf_alt=None):
	"""A course of sandbags along X (or Y) from x0 to x1 at depth y, base height z. Bags are low pillow boxes."""
	R = G.rng(seed)
	L = abs(x1 - x0)
	n = max(1, int(round(L / bag[0])))
	bl = L / n
	for i in range(n):
		c = min(x0, x1) + (i + 0.5) * bl + offset * (1 if i < n - 1 else 0) * 0
		sx = bl * (0.96 + 0.03 * R.random())
		sy = bag[1] * (0.95 + 0.08 * R.random())
		s = surf if (surf_alt is None or R.random() > 0.25) else surf_alt
		if along == "x":
			m.box((c, y + (R.random() - 0.5) * 0.03, z + bag[2] / 2), (sx, sy, bag[2]), s, bevel=0.045)
		else:
			m.box((y + (R.random() - 0.5) * 0.03, c, z + bag[2] / 2), (sy, sx, bag[2]), s, bevel=0.045)


def crate(m, c, s, surf, lid=None, bevel=0.02):
	m.box((c[0], c[1], c[2] + s[2] / 2), s, surf, top=lid or surf, bevel=bevel)


def canopy(m, wall, s, w, z, roof, edge, depth=0.28, drop=0.1):
	"""Small lean-to hood over a door: mono slab from the wall (z) falling outward over depth, two brackets."""
	old = m.push(wall.xf())
	# local: x along the wall, -y outward
	pts = [(s - w / 2, -depth, z - drop), (s + w / 2, -depth, z - drop), (s + w / 2, 0.02, z), (s - w / 2, 0.02, z)]
	m.slab(pts, 0.08, roof, edge)
	for sg in (-1, 1):
		m.box((s + sg * (w / 2 - 0.12), -depth * 0.45, z - drop - 0.12), (0.07, depth * 0.8, 0.07), edge)
	m.pop(old)


def cornice(m, L, D, z, surf, sides=("-y", "+y"), h=0.16, proud=0.07):
	"""Stone band under the eaves on the long walls (a shadow line under the roof edge)."""
	for k in sides:
		sy = -1 if k == "-y" else 1
		m.box((0, sy * (D / 2 + proud / 2 - 0.01), z - h / 2), (L + 2 * proud, proud + 0.02, h), surf,
			  skip=("+y" if sy < 0 else "-y",))
