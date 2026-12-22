"""Writes assets/source/tanks/specs/gx_al_medium5.json and gx_al_medium5_cm.json (garage-only Allied medium T5 pieces, designed
by the game, ADR 0017): a round-cast medium (one-piece boat-shaped cast hull, low wide cast turret with a long bustle and
basket, long gun with a two-baffle brake) and a turretless casemate on the same hull.

    python3 assets/source/tanks/gen_gx_t5_allied_medium.py        # from the repo root, plain python3, no Blender

Also the home of `casting_rings`, the section maths of the builder's part type `casting` (build_gx_t5_allied_medium.py imports
it), so parts placed on the round castings here sit on exactly the surface the builder makes. Coordinates: metres, hull frame,
X right / Y forward / Z up, ground at z 0.
"""
import copy
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
SPECS = os.path.join(HERE, "specs")

D = "DESIGNED by the game (garage-only, ADR 0017 designed part): "
OD, ODD, ODW = "olive_drab", "olive_drab_dark", "olive_drab_worn"
CANVAS, CANVAS2 = "uk_scc2_light", "uk_scc2"  # canvas tones: re-toned to khaki in bake/<id>.json


# ------------------------------------------------------------------------------------------------ vectors
def r5(v):
	return [round(float(c), 5) + 0.0 for c in v]


def add(a, b, k=1.0):
	return [a[i] + b[i] * k for i in range(3)]


def sub(a, b):
	return [a[i] - b[i] for i in range(3)]


def dot(a, b):
	return sum(a[i] * b[i] for i in range(3))


def cross(a, b):
	return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def norm(a):
	l = math.sqrt(dot(a, a))
	return [c / l for c in a]


# ------------------------------------------------------------------------------------------------ castings
def catmull(keys, ts):
	"""Catmull-Rom through equally long tuples, evaluated at the key positions `ts` (k + fraction)."""
	out = []
	for t in ts:
		i = min(int(t), len(keys) - 2)
		f = t - i
		p = [keys[max(i - 1, 0)], keys[i], keys[i + 1], keys[min(i + 2, len(keys) - 1)]]
		out.append([0.5 * (2 * b + (-a + c) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (-a + 3 * b - 3 * c + d) * f ** 3)
					for a, b, c, d in zip(*p)])
	return out


def _quarter(f, n):
	"""n + 1 points of the curve f(t), t 0..1, spread half by arc length and half by turning angle (round corners get points)."""
	m = 160
	P = [f(i / m) for i in range(m + 1)]
	ds = [math.dist(P[i], P[i + 1]) for i in range(m)]
	an = [math.atan2(P[i + 1][1] - P[i][1], P[i + 1][0] - P[i][0]) for i in range(m)]
	da = [0.0] + [abs((an[i] - an[i - 1] + math.pi) % (2 * math.pi) - math.pi) for i in range(1, m)]
	S, T = sum(ds) or 1.0, sum(da) or 1.0
	acc = [0.0]
	for i in range(m):
		acc.append(acc[-1] + 0.5 * ds[i] / S + 0.5 * da[i] / T)
	out, k = [P[0]], 0
	for j in range(1, n):
		w = acc[-1] * j / n
		while acc[k + 1] < w:
			k += 1
		g = (w - acc[k]) / max(acc[k + 1] - acc[k], 1e-12)
		out.append(tuple(a + (b - a) * g for a, b in zip(P[k], P[k + 1])))
	out.append(P[-1])
	return out


def _se(t, a, b, e):
	"""superellipse quarter from (0, b) to (a, 0)"""
	s, c = math.sin(t * math.pi / 2), math.cos(t * math.pi / 2)
	return a * max(s, 0.0) ** (2 / e), b * max(c, 0.0) ** (2 / e)


def casting_rings(p):
	"""Rings of a `casting` part.
	axis "z": sections [z, y_front, y_rear, half_width, exp_front, exp_rear, y_widest, tilt_y, tilt] (z rises by tilt per metre
	behind tilt_y); axis "y": sections [y, half_width, z_bottom, z_crease, z_top, exp_belly, exp_top]. `n` = [quarter, quarter]
	point counts, `x` = lateral offset."""
	n0, n1 = p["n"]
	xo = p.get("x", 0.0)
	rings = []
	for s in p["sections"]:
		if p["axis"] == "z":
			z, yf, yr, hw, ef, er, yw, ty, tk = s
			A = [(x, yw + y) for x, y in _quarter(lambda t: _se(t, hw, yf - yw, ef), n0)]
			B = [(x, yw - y) for x, y in _quarter(lambda t: _se(1 - t, hw, yw - yr, er), n1)]
			half = [(x, y, z + tk * max(0.0, ty - y)) for x, y in A + B[1:]]
		else:
			y, hw, zb, zc, zt, eb, et = s
			A = [(x, zc - z) for x, z in _quarter(lambda t: _se(t, hw, zc - zb, eb), n0)]
			B = [(x, zc + z) for x, z in _quarter(lambda t: _se(1 - t, hw, zt - zc, et), n1)]
			half = [(x, y, z) for x, z in A + B[1:]]
		half[0] = (0.0,) + tuple(half[0][1:])
		half[-1] = (0.0,) + tuple(half[-1][1:])
		ring = [(xo + x, y, z) for x, y, z in half] + [(xo - x, y, z) for x, y, z in half[-2:0:-1]]
		rings.append([tuple(round(c, 5) for c in v) for v in ring])
	return rings


class Surf:
	"""Ray casts on a casting (its triangulated rings, then its flats): where details touch down."""

	def __init__(self, part):
		R = casting_rings(part)
		self.t = []
		n = len(R[0])
		for a, b in zip(R, R[1:]):
			for i in range(n):
				j = (i + 1) % n
				self.t += [(a[i], a[j], b[j]), (a[i], b[j], b[i])]
		for r in (R[0], R[-1]):
			self.t += [(r[0], r[i], r[i + 1]) for i in range(1, n - 1)]
		self.flats = [(f["p"], norm(f["n"])) for f in part.get("flats", [])]

	def hit(self, o, d):
		"""(point, outward normal) of the first surface along the ray"""
		best, bn = None, None
		for a, b, c in self.t:
			e1, e2 = sub(b, a), sub(c, a)
			h = cross(d, e2)
			det = dot(e1, h)
			if abs(det) < 1e-12:
				continue
			s = sub(o, a)
			u = dot(s, h) / det
			if u < -1e-9 or u > 1 + 1e-9:
				continue
			q = cross(s, e1)
			v = dot(d, q) / det
			if v < -1e-9 or u + v > 1 + 1e-9:
				continue
			t = dot(e2, q) / det
			if t > 1e-6 and (best is None or t < best):
				best, bn = t, cross(e1, e2)
		if best is None:
			raise ValueError("no hit %s %s" % (o, d))
		bn = norm(bn)
		if dot(bn, d) > 0:
			bn = [-c for c in bn]
		p = add(o, d, best)
		for fp, fn in self.flats:
			if dot(sub(p, fp), fn) > 0 and dot(d, fn) < 0:
				p = add(o, d, dot(sub(fp, o), fn) / dot(d, fn))
				bn = fn
		return p, bn

	def frame(self, o, d, e=0.05):
		"""Tangent Plane at the hit: the normal averaged over a small cross, so a facet edge does not tilt a detail."""
		p, n = self.hit(o, d)
		if any(abs(dot(sub(p, fp), fn)) < 1e-6 for fp, fn in self.flats):
			return Plane(p, n)
		ref = [0, 0, 1] if abs(d[2]) < 0.9 else [0, 1, 0]
		a = norm(cross(d, ref))
		b = cross(d, a)
		ns = [n]
		for k in (a, b):
			for s in (e, -e):
				try:
					ns.append(self.hit(add(o, k, s), d)[1])
				except ValueError:
					pass
		return Plane(p, norm([sum(c[i] for c in ns) for i in range(3)]))

	def top(self, x, y):
		return self.frame([x, y, 6.0], [0, 0, -1])

	def side(self, s, y, z):
		return self.frame([s * 6.0, y, z], [-s, 0, 0])

	def front(self, x, z):
		return self.frame([x, 8.0, z], [0, -1, 0])


class Plane:
	"""Tangent frame: origin o, outward normal n, u horizontal along the surface, v up it (on a roof u = right, v = forward)."""

	def __init__(self, o, n):
		self.o, self.n = list(o), norm(n)
		if abs(self.n[2]) > 0.9:
			self.u = norm(add([1, 0, 0], self.n, -self.n[0]))
		else:
			self.u = norm(cross([0, 0, 1], self.n))
		self.v = cross(self.n, self.u)

	def at(self, a, b, h=0.0):
		return add(add(add(self.o, self.u, a), self.v, b), self.n, h)

	def rot(self, turn=0.0):
		"""Blender XYZ Euler angles (degrees) of the frame, turned about its normal."""
		c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
		u = add([x * c for x in self.u], self.v, s)
		v = add([x * c for x in self.v], self.u, -s)
		return [round(math.degrees(a), 4) for a in (math.atan2(v[2], self.n[2]), -math.asin(max(-1.0, min(1.0, u[2]))), math.atan2(u[1], u[0]))]


def flat_for(surf, pl, half_u, half_v, margin=0.002):
	"""Flat (pad plane) parallel to the frame pl, deep enough that a mark of +-half_u x +-half_v lies wholly on it."""
	d = 0.0
	for i in range(-4, 5):
		for j in range(-4, 5):
			q = pl.at(half_u * i / 4, half_v * j / 4, 0.5)
			d = min(d, dot(sub(surf.hit(q, [-c for c in pl.n])[0], pl.o), pl.n))
	return {"p": r5(add(pl.o, pl.n, d - margin)), "n": r5(pl.n)}, d - margin


# ------------------------------------------------------------------------------------------------ parts
def part(name, type_, paint=OD, doc=None, **kw):
	d = {"name": name, "type": type_, "paint": paint}
	if doc:
		d["_doc"] = D + doc
	d.update(kw)
	return d


def ob(name, c, size, paint=OD, doc=None, **kw):
	return part(name, "obox", paint, doc, c=r5(c), size=r5(size), **kw)


def sbox(name, pl, a, b, size, sink=0.006, paint=OD, doc=None, turn=0.0, h=0.0, **kw):
	"""Box standing on the frame pl at (a, b): size along u, v, n; sunk `sink` into the surface."""
	return ob(name, pl.at(a, b, h + size[2] / 2 - sink), size, paint, doc, rot=pl.rot(turn), **kw)


def cyl(name, p0, p1, r, segs=8, paint=OD, doc=None, **kw):
	return part(name, "cyl", paint, doc, p0=r5(p0), p1=r5(p1), r=r, segs=segs, edge_wear=False, **kw)


def lathe(name, p0, d, profile, segs=12, paint=OD, doc=None, **kw):
	return part(name, "lathe", paint, doc, p0=r5(p0), dir=r5(d), segs=segs, profile=profile, edge_wear=False, **kw)


def tube(name, pts, r, segs=5, paint=OD, doc=None, **kw):
	return part(name, "tube", paint, doc, points=[r5(p) for p in pts], r=r, segs=segs, **kw)


def cvx(name, pts, paint=OD, doc=None, **kw):
	return part(name, "convex", paint, doc, points=[r5(p) for p in pts], **kw)


def bolts(pl, ab, r=0.02, h=0.014, name="bolt", paint=OD, segs=6, **kw):
	return [lathe(name, pl.at(a, b, -0.004), pl.n, [[r, 0.0], [r, h + 0.004]], segs, paint, cap1=paint, **kw) for a, b in ab]


def bolt_on(surf_frame, r=0.02, h=0.016):
	return lathe("bolt", surf_frame.at(0, 0, -0.008), surf_frame.n, [[r, 0.0], [r, h + 0.008]], 6, OD, cap1=OD)


def ring_eye(name, pl, r=0.06, bar=0.014, turn=0.0, paint=ODD, doc=None):
	"""Lifting ring standing on the frame pl (a half hoop whose feet are in the casting)."""
	c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
	pts = []
	for k in range(6):
		a = math.pi * k / 5
		w = r * math.cos(a)
		pts.append(pl.at(w * c, w * s, -0.015 + 1.35 * r * math.sin(a) + (0.0 if 0 < k < 5 else -0.01)))
	return tube(name, pts, bar, 4, paint, doc, caps=False)


def house(name, stations, cz, paint=OD, doc=None, n=(5, 5), **kw):
	"""Soft rounded-rectangle casting along y with a flat closing face: stations [y, half width, half height, exponent, dz]."""
	return part(name, "casting", paint, doc, axis="y", n=list(n), sections=[r5((s[0], s[1], cz + s[4] - s[2], cz + s[4], cz + s[4] + s[2], s[3], s[3]))
																			for s in ((list(q) + [0.0])[:5] for q in stations)], **kw)


def roll(name, p0, p1, r, paint=CANVAS, straps=(0.25, 0.75), doc=None, segs=9):
	"""Canvas roll with rounded ends and dark straps."""
	d = sub(p1, p0)
	L = math.sqrt(dot(d, d))
	out = [lathe(name, p0, d, [[r * 0.68, 0.0], [r, 0.055], [r, L - 0.055], [r * 0.68, L]], segs, paint, doc, cap0=paint, cap1=paint)]
	for t in straps:
		q = add(p0, d, t)
		out.append(cyl(name + "_strap", add(q, norm(d), -0.022), add(q, norm(d), 0.022), r * 1.045, segs, "wood_dark"))
	return out


# ------------------------------------------------------------------------------------------------ main dimensions
ROOF = 1.63            # cast hull roof
RING = (0.0, 0.10, 1.68)
RING_R = 1.12
AXIS_Z, TRUN_Y = 2.07, 1.49
FACE_Y = 1.65          # turret mount face
FEN_IN, FX = 1.04, 1.815
FEN_Z = 1.41
WHEEL_Y = [round(1.98 - 0.79 * i, 3) for i in range(6)]
WHEEL_Z, WHEEL_R = 0.42, 0.34
ROLLER_Y = [round((a + b) / 2, 3) for a, b in zip(WHEEL_Y, WHEEL_Y[1:])]  # midway between the road wheels, as the photos show
ROLLER_Z, ROLLER_R = 1.075, 0.14
IDLER, SPROCKET, TENSION = (2.86, 0.90, 0.33), (-2.90, 0.90, 0.31), (-2.47, 0.56, 0.17)
TRACK_X = (1.10, 1.775)
STAR_BOW_Y = 2.96


# ------------------------------------------------------------------------------------------------ hull
def hull_casting():
	keys = [  # y, half width at the crease, z bottom, z crease, z top, exponent belly, exponent top
		(-3.38, .97, .80, 1.26, 1.55, 4.0, 5.0), (-3.28, 1.03, .60, 1.28, 1.61, 4.0, 6.0), (-2.6, 1.05, .47, 1.30, ROOF, 4.0, 6.0),
		(-0.8, 1.05, .47, 1.30, ROOF, 4.0, 6.0), (0.9, 1.05, .47, 1.30, ROOF, 4.0, 6.0), (1.6, 1.05, .47, 1.30, 1.645, 3.4, 4.5),
		(2.2, 1.07, .49, 1.28, 1.650, 2.3, 3.0), (2.60, 1.01, .55, 1.245, 1.585, 1.90, 2.3), (2.95, .888, .667, 1.205, 1.479, 1.86, 2.1)]
	ts = [0, 1, 2, 3.5, 5, 5.7, 6.4, 7]

	def nose(y):
		"""bow ahead of y 2.60: every outline runs into one round blunt point at y 3.50, no flat end patch"""
		u = (y - 2.60) / 0.90
		zc = 1.245 - 0.115 * u
		return (y, 1.01 * (1 - u ** 1.5) ** 0.5, zc - 0.695 * (1 - u ** 1.15) ** 0.6, zc, zc + 0.34 * (1 - u ** 1.2) ** 0.55, 1.90 + 0.1 * u, 2.3 - 0.3 * u)
	return part("hull_casting", "casting", OD, "one-piece round cast hull: a boat-shaped bow, a blunt point in plan with one soft crease from the nose "
				"to the flanks, the upper bow running up into the roof (z 1.63), a deep round belly below; deep narrow belly between the tracks",
				axis="y", n=[7, 9], sections=[r5(s) for s in catmull(keys, ts) + [nose(y) for y in (2.78, 2.95, 3.10, 3.23, 3.34, 3.42, 3.47, 3.498)]])


HULL = hull_casting()
_s0 = Surf(HULL)
_gl, GLACIS_DEPTH = flat_for(_s0, _s0.top(0.0, STAR_BOW_Y), 0.205, 0.205)
HULL["flats"] = [_gl]
HS = Surf(HULL)


def fender_profile():
	arc = [(2.93 + 0.50 * math.cos(math.radians(t)), 0.91 + 0.50 * math.sin(math.radians(t))) for t in (12, 27, 42, 57, 73, 90)]
	rear = [(-3.10 - 0.36 * math.sin(math.radians(t)), 1.05 + 0.36 * math.cos(math.radians(t))) for t in (0, 26, 52, 78)]
	return arc, rear


def stow_box(H, s, y, ln, h, x=1.47, w=0.56, hasps=2, doc=None):
	z = FEN_Z - 0.004
	H.append(ob("stowage_box", (s * x, y, z + h / 2), (w, ln, h), OD, doc, bevel=0.014, bevel_skip=[0, 0, -1]))
	H.append(ob("stowage_lid", (s * x, y, z + h + 0.008), (w + 0.025, ln + 0.025, 0.024), OD, edge_wear=False))
	for k in range(hasps):
		H.append(ob("box_hasp", (s * (x + w / 2 + 0.008), y + (k - (hasps - 1) / 2) * ln * 0.55, z + h - 0.045), (0.024, 0.06, 0.085), ODD, edge_wear=False))


def louvres(H, x, y, w, ln, z, bars, doc=None):
	H.append(ob("grille_frame", (x, y, z + 0.012), (w, ln, 0.034), OD, doc, bevel=0.008, bevel_skip=[0, 0, -1]))
	H.append(ob("grille_well", (x, y, z + 0.03), (w - 0.10, ln - 0.10, 0.006), "grille", edge_wear=False))
	st = (ln - 0.10) / bars
	H.append(part("louvre", "obox", OD, c=r5((x, y - (ln - 0.10) / 2 + st / 2, z + 0.045)), size=r5((w - 0.085, st * 0.52, 0.026)), rot=[24, 0, 0],
				  edge_wear=False, repeat={"count": bars, "step": [0, round(st, 5), 0]}, standoff="louvre blade spanning the grille well between the frame sides"))


def hull_parts(cm=False):
	H = [copy.deepcopy(HULL)]
	if cm:  # no star under the travel lock: no pad either
		del H[0]["flats"]
	arc, rear = fender_profile()
	prof = [r5((y, z, 0))[:2] for y, z in arc + rear]
	H.append(part("fender", "strip_x", OD, "flat full-length fender over the track with a round front flap over the idler and a rounded rear end",
				  polyline_yz=prof, thickness=0.028, x=[FEN_IN, FX - 0.021], mirror=True, edge_wear=False))
	edge = [(2.93 + (y - 2.93) * 0.508 / 0.5, 0.91 + (z - 0.91) * 0.508 / 0.5) for y, z in arc] + [(-3.10 + (y + 3.10) * 0.368 / 0.36, 1.05 + (z - 1.05) * 0.368 / 0.36) for y, z in rear]
	H.append(part("fender_edge", "strip_x", OD, "rolled outer edge of the fender, 8 mm proud of the sheet", polyline_yz=[r5((y, z, 0))[:2] for y, z in edge], thickness=0.086,
				  x=[FX - 0.022, FX], mirror=True,
				  edge_wear=False))
	H.append(part("flap_web", "prism_x", OD, "inner web of the front flap against the bow", profile_yz=[r5((y, z, 0))[:2] for y, z in arc[1:]] +
				  [[2.30, 1.41], [2.30, 1.16], [2.95, 1.10], [3.28, 1.06]], x=[FEN_IN - 0.012, FEN_IN + 0.012], mirror=True, edge_wear=False))
	# engine deck and turret ring seat
	y0 = -1.80 if cm else -1.08
	H.append(part("engine_deck", "prism_x", OD, "flat engine deck laid on the cast hull behind the turret", x=[-1.06, 1.06], bevel=0.016,
				  profile_yz=[[-3.36, 1.48], [y0, 1.48], [y0 - 0.10, 1.655], [-3.33, 1.645]]))
	if not cm:
		H.append(lathe("ring_seat", (0, RING[1], 1.56), (0, 0, 1), [[RING_R + 0.05, 0.02], [RING_R, 0.12]], 32, OD,
					   "raised round seat of the turret ring, cast with the hull roof (every turret stands on it)", cap1=ODD))
	rows = ((-2.74, 0.90),) if cm else ((-1.94, 0.76), (-2.82, 0.86))
	for s in (1, -1):
		for y, ln in rows:
			louvres(H, s * 0.52, y, 0.90, ln, 1.65, 5 if ln < 0.8 else 6, "engine-deck grille doors with cross louvres" if s == 1 and ln > 0.8 else None)
		H.append(ob("deck_lifting_eye", (s * 1.00, -3.28, 1.68), (0.035, 0.10, 0.09), ODD, edge_wear=False))
	H.append(ob("deck_spine", (0, -2.45 if not cm else -2.72, 1.665), (0.10, 1.66 if not cm else 0.95, 0.04), OD, bevel=0.008))
	# skirts over the upper run only: the rollers stay visible
	if not cm:
		ys = [2.20 - 0.925 * k for k in range(6)]
		for k in range(5):
			a, b = ys[k] - 0.012, ys[k + 1] + 0.012
			H.append(part("skirt_panel", "skirt_plate", OD, "short bolted skirt panels over the track's upper run only (z 1.13..1.35, cut corners): "
						  "the return rollers and all the wheels stay visible" if k == 0 else None, x_out=[FX + 0.014, FX + 0.014], z_lean=[0.0, 1.0], thickness=0.02,
						  poly_yz=[r5(q + (0,))[:2] for q in ((a, 1.352), (b, 1.352), (b, 1.20), (b + 0.09, 1.13), (a - 0.09, 1.13), (a, 1.20))], inner_paint=ODD,
						  mirror=True, standoff="skirt plate hung on the fender edge by its bolts"))
			H += bolts(Plane((FX + 0.014, 0, 0), (1, 0, 0)), [((a + b) / 2, 1.31)], r=0.026, h=0.014, segs=6, mirror=True)
	# fender stowage and brackets
	if cm:
		for s in (1, -1):
			stow_box(H, s, -2.35, 0.68, 0.22, doc="stowage boxes on the rear fenders behind the shell" if s == 1 else None)
			stow_box(H, s, -2.95, 0.38, 0.18, hasps=1)
	else:
		for s in (1, -1):
			stow_box(H, s, -0.42, 0.92, 0.20, doc="row of low stowage boxes along the fenders" if s == 1 else None)
			stow_box(H, s, -1.45, 1.02, 0.22)
			stow_box(H, s, -2.55, 1.04, 0.19)
		stow_box(H, -1, 1.02, 0.62, 0.17, x=1.51, w=0.46, hasps=1)
		stow_box(H, 1, 1.02, 0.62, 0.17, x=1.51, w=0.46, hasps=1)
		for s in (1, -1):
			H.append(cyl("rod_tube", (s * 1.13, 0.55, FEN_Z + 0.075), (s * 1.13, 2.05, FEN_Z + 0.075), 0.055, 8, OD,
						 "long stowage tube along the inner edge of the fender" if s == 1 else None))
			for y in (0.80, 1.80):
				H.append(ob("tube_clamp", (s * 1.13, y, FEN_Z + 0.032), (0.15, 0.05, 0.08), ODD, edge_wear=False))
	for y in ((0.40, 1.52) if not cm else (2.12,)):
		H.append(cvx("fender_gusset", [(x, yy, z) for x in (1.20, 1.79) for yy, z in ((y - 0.012, FEN_Z - 0.005), (y + 0.012, FEN_Z - 0.005))] +
					 [(x, yy, FEN_Z + 0.10) for x in (1.20, 1.45) for yy in (y - 0.012, y + 0.012)], OD, mirror=True, edge_wear=False))
	# spare links (right front fender), pioneer tools (left)
	yl = 2.06 if not cm else 2.36
	for k in range(3):
		H.append(ob("spare_link", (1.46, yl + 0.205 * k, FEN_Z + 0.022), (0.56, 0.185, 0.055), "track_steel",
					"spare track links strapped to the right front fender" if k == 0 else None, bevel=0.008, edge_wear=False))
		H.append(ob("spare_link_bar", (1.46, yl + 0.205 * k, FEN_Z + 0.058), (0.50, 0.05, 0.03), "track_steel", edge_wear=False))
	for x in (1.28, 1.64):
		H.append(ob("link_strap", (x, yl + 0.205, FEN_Z + 0.076), (0.035, 0.62, 0.012), ODD, edge_wear=False, standoff="strap pulled over the spare links"))
	ty = 2.14 if not cm else 2.42
	H += [
		ob("shovel_handle", (-1.34, ty, FEN_Z + 0.018), (0.04, 0.74, 0.04), "wood_dark", "pioneer tools clamped on the left front fender", edge_wear=False,
		   standoff="held in the tool clamps"),
		ob("shovel_blade", (-1.34, ty - 0.46, FEN_Z + 0.011), (0.20, 0.24, 0.026), "steel_dark", edge_wear=False, standoff="held in the tool clamps"),
		ob("axe_handle", (-1.56, ty + 0.02, FEN_Z + 0.018), (0.04, 0.70, 0.04), "wood_dark", edge_wear=False, standoff="held in the tool clamps"),
		ob("axe_head", (-1.60, ty + 0.32, FEN_Z + 0.0205), (0.18, 0.09, 0.045), "steel_dark", edge_wear=False, standoff="held in the tool clamps"),
	]
	for y in (ty - 0.24, ty + 0.18):
		H.append(ob("tool_clamp", (-1.45, y, FEN_Z + 0.022), (0.36, 0.04, 0.05), ODD, edge_wear=False))
	# bow: lamp clusters in round hoops, tow eyes, driver's hatch, periscopes and vision hood
	LX, LY = 0.76, 2.62
	for s in (1, -1):
		b = HS.top(s * (LX - 0.12), LY).o
		zc = b[2] + 0.19
		H.append(ob("lamp_bracket", (s * LX, LY - 0.015, b[2] - 0.09), (0.42, 0.028, 0.38), ODD, "lamp cluster on the shoulder of the bow behind a round brush-guard hoop" if s == 1 else None,
					edge_wear=False, standoff="upright plate let into the bow casting along its lower edge"))
		for dx, r in ((-0.09, 0.085), (0.095, 0.064)):
			x = s * LX + s * dx
			H.append(lathe("headlamp", (x, LY - 0.05, zc - 0.03), (0, 1, 0), [[r * 0.5, 0.0], [r, 0.06], [r, 0.125], [r * 0.82, 0.13]], 8, OD, cap0=OD, cap1="glass"))
			H.append(cyl("lamp_post", (x, LY, b[2] + 0.02), (x, LY, zc - 0.05), 0.022, 4, ODD, caps=False))
		hy = LY + 0.16
		H.append(tube("lamp_hoop", [(s * LX + 0.205 * math.cos(2 * math.pi * k / 12), hy, zc - 0.02 + 0.205 * math.sin(2 * math.pi * k / 12)) for k in range(12)],
					  0.015, 4, ODD, closed=True))
		for a in (90, 210, 330):
			c, q = math.cos(math.radians(a)), math.sin(math.radians(a))
			H.append(tube("lamp_hoop_bar", [(s * LX, hy, zc - 0.02), (s * LX + 0.205 * c, hy, zc - 0.02 + 0.205 * q)], 0.011, 4, ODD, caps=False))
		for dx in (-0.17, 0.17):
			H.append(tube("lamp_hoop_leg", [(s * LX + dx, LY - 0.02, b[2] - 0.01), (s * LX + dx, hy, zc - 0.02 - 0.115)], 0.015, 4, ODD, caps=False))
		# tow eyes low on the bow
		p, n = HS.hit([s * 0.40, 8.0, 1.04], [0, -1, 0])
		H.append(ob("tow_lug", (s * 0.40, p[1] + 0.005, 1.04), (0.07, 0.22, 0.12), ODD, "tow lugs low on the round bow" if s == 1 else None, edge_wear=False))
		H.append(tube("tow_shackle", [(s * 0.40 + 0.065 * math.cos(a), p[1] + 0.09, 1.00 + 0.08 * math.sin(a)) for a in (2 * math.pi * (k + 0.5) / 6 for k in range(6))],
					  0.02, 4, ODD, closed=True))
	hx, hy = (0.0, 2.06) if not cm else (-0.30, 2.74)
	pl = HS.top(hx, hy)
	hr = 0.27 if not cm else 0.22
	H.append(lathe("driver_hatch", pl.at(0, 0, -0.03), pl.n, [[hr, 0.0], [hr, 0.055], [hr - 0.03, 0.072]], 16, OD, "driver's round hatch in the top of the bow", cap1=OD))
	H.append(sbox("driver_hatch_handle", pl, 0.0, 0.0, (0.16, 0.03, 0.03), sink=-0.035, paint=ODD, edge_wear=False))
	for dx, dy, yaw in ((-0.36, 0.26, 28), (0.36, 0.26, -28)) if not cm else ((-0.19, 0.24, 25), (0.04, 0.28, 0)):
		q = HS.top(hx + dx, hy + dy)
		H.append(sbox("driver_periscope", q, 0, 0, (0.17, 0.11, 0.095), sink=0.02, paint=OD, turn=yaw, edge_wear=False))
		c, k = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
		H.append(sbox("driver_periscope_glass", q, -0.056 * k, 0.056 * c, (0.13, 0.008, 0.05), sink=-0.012, paint="glass", turn=yaw, edge_wear=False))
	if not cm:
		q = HS.top(0.0, 2.46)
		H.append(ob("vision_hood", (0, 2.46, q.o[2] + 0.075), (0.54, 0.24, 0.23), OD, "driver's box-shaped vision hood at the top of the bow", bevel=0.022, bevel_skip=[0, 0, -1]))
		H.append(ob("vision_hood_lid", (0, 2.47, q.o[2] + 0.192), (0.565, 0.265, 0.022), OD, edge_wear=False, standoff="lid closing the hood, 12 mm lip all round"))
		for x in (-0.13, 0.13):
			H.append(ob("vision_hood_glass", (x, 2.581, q.o[2] + 0.115), (0.19, 0.008, 0.085), "glass", edge_wear=False))
	# rear plate
	ry = -3.38
	H.append(ob("rear_plate", (0, ry - 0.006, 1.20), (1.72, 0.05, 0.62), OD, "plain rear plate", bevel=0.02, bevel_skip=[0, 1, 0]))
	H.append(ob("phone_box", (0, ry - 0.055, 1.33), (0.56, 0.15, 0.30), OD, "large stowage / telephone box in the middle of the rear plate", bevel=0.03, bevel_skip=[0, 1, 0]))
	H.append(ob("phone_box_latch", (0, ry - 0.133, 1.24), (0.10, 0.02, 0.06), ODD, edge_wear=False))
	H.append(ob("tow_pintle", (0, ry - 0.055, 0.99), (0.20, 0.15, 0.17), "steel_dark", bevel=0.015, bevel_skip=[0, 1, 0], edge_wear=False))
	for s in (1, -1):
		H.append(ob("tail_lamp_box", (s * 0.62, ry - 0.0385, 1.30), (0.22, 0.073, 0.22), OD, bevel=0.015, bevel_skip=[0, 1, 0]))
		H.append(lathe("tail_lamp", (s * 0.62, ry - 0.07, 1.30), (0, -1, 0), [[0.08, 0.0], [0.08, 0.025], [0.06, 0.035]], 10, ODD, cap1="glass"))
		H.append(ob("rear_tow_lug", (s * 0.70, ry - 0.035, 0.98), (0.07, 0.15, 0.14), ODD, edge_wear=False))
		H.append(tube("rear_shackle", [(s * 0.70 + 0.065 * math.cos(a), ry - 0.075, 0.94 + 0.085 * math.sin(a)) for a in (2 * math.pi * (k + 0.5) / 6 for k in range(6))],
					  0.022, 4, ODD, closed=True))
	return H


# ------------------------------------------------------------------------------------------------ running gear
WHEEL = [[0.056, -0.016], [0.062, 0.026], [0.112, 0.032], [0.225, 0.080], [0.262, 0.004], [WHEEL_R, 0.012], [WHEEL_R, 0.17]]
WHEEL_PAINT = [OD, OD, OD, OD, "rubber", "rubber"]
XO = 1.70
running_gear = {
	"_doc": D + "torsion-bar running gear: six evenly spaced paired road wheels (r 0.34, 0.79 m apart), a front idler as large as a road wheel and raised "
			"clear of the ground, five small return rollers midway between the wheels, a small toothed rear sprocket with a tension wheel ahead of it, 0.68 m track",
	"track": {"x": list(TRACK_X), "thickness": 0.07, "link_pitch": 0.18, "points": 88, "sag": 0.0, "faces": [0, 1, 2],
			  "grouser": {"len": 0.09, "h": [0.034, 0.02], "inset": 0.03, "skip_inner_cap": True}, "horn": {"x": [], "w": 0.05, "len": 0.08, "h": 0.08, "min_up": 0.85}},
	"loop_circles": [list(IDLER), list(SPROCKET), list(TENSION)] + [[y, WHEEL_Z, WHEEL_R] for y in WHEEL_Y] + [[y, ROLLER_Z, ROLLER_R] for y in ROLLER_Y],
	"sprocket": {"y": SPROCKET[0], "z": SPROCKET[1], "track_r": SPROCKET[2], "r": 0.355, "root_r": 0.305, "inner_r": 0.14, "teeth": 13, "ring_x": [1.745],
				 "ring_w": 0.045, "hub_out": 1.765, "segs": 14, "hub_profile": [[0.07, -0.02], [0.09, 0.05], [0.19, 0.06], [0.215, -0.012], [0.25, 0.0], [0.25, 0.42]],
				 "hub_paints": [OD, ODD, ODD, OD, ODD]},
	"idler": {"y": IDLER[0], "z": IDLER[1], "r": IDLER[2]},
	"return_rollers": {"yz": [], "r": 0.0},
	"wheels": [
		{"_doc": "road wheels, outer disc: hub, deep dish, rim, dark tyre", "x_out": XO, "y": WHEEL_Y, "z": WHEEL_Z, "segs": 18, "hub_paint": ODD, "profile": WHEEL, "paints": WHEEL_PAINT},
		{"_doc": "road wheels, inner disc behind the guide gap", "x_out": XO, "y": WHEEL_Y, "z": WHEEL_Z, "segs": 9, "hub_paint": "rubber",
		 "profile": [[WHEEL_R, 0.26], [WHEEL_R, 0.44]], "paints": ["rubber"]},
		{"_doc": "front idler: the same wheel, raised", "x_out": XO, "y": [IDLER[0]], "z": IDLER[1], "segs": 18, "hub_paint": ODD,
		 "profile": [[r if r < 0.3 else IDLER[2], a] for r, a in WHEEL], "paints": WHEEL_PAINT},
		{"_doc": "front idler, inner disc", "x_out": XO, "y": [IDLER[0]], "z": IDLER[1], "segs": 9, "hub_paint": "rubber",
		 "profile": [[IDLER[2], 0.26], [IDLER[2], 0.44]], "paints": ["rubber"]},
		{"_doc": "return rollers", "x_out": 1.67, "y": ROLLER_Y, "z": ROLLER_Z, "segs": 9, "hub_paint": OD,
		 "profile": [[0.05, -0.012], [0.055, 0.03], [0.102, 0.03], [ROLLER_R, 0.0], [ROLLER_R, 0.36]], "paints": [OD, OD, "rubber", "rubber"]},
		{"_doc": "tension wheel ahead of the sprocket", "x_out": 1.67, "y": [TENSION[0]], "z": TENSION[1], "segs": 10, "hub_paint": OD,
		 "profile": [[0.055, -0.012], [0.06, 0.03], [0.122, 0.03], [TENSION[2], 0.0], [TENSION[2], 0.36]], "paints": [OD, OD, "rubber", "rubber"]},
	],
	"bogie_parts": [],
	"bolt_ring": {"_doc": "hub flange of road wheels and idler: every other face dark, a painted bolt ring", "r": [0.060, 0.114], "paint": ODD, "centres": [[y, WHEEL_Z] for y in WHEEL_Y] + [[IDLER[0], IDLER[1]]]},
	"drop_inner_caps": True,
	"_drop_inner_caps": "the wheels' closing discs on the hull side are never seen: deleted after the build",
}
_bp = running_gear["bogie_parts"]
for _i, _y in enumerate(WHEEL_Y):
	_bp.append(cyl("swing_arm", (0.94 if _i else 0.72, _y + 0.36, 0.68), (1.20, _y, WHEEL_Z), 0.062, 5, OD, "trailing arms of the road wheels" if _i == 0 else None, caps=False))
	if _i in (0, 1, 5):
		_bp.append(cyl("shock_absorber", (1.15, _y + 0.10, 0.60), (1.03, _y + 0.36, 1.10), 0.045, 5, ODD, caps=False))
for _y in ROLLER_Y:
	_bp.append(ob("roller_bracket", (1.14, _y, ROLLER_Z), (0.34, 0.10, 0.10), OD, edge_wear=False))
_bp.append(lathe("final_drive", (0.98, SPROCKET[0], SPROCKET[1]), (1, 0, 0), [[0.27, 0.0], [0.27, 0.14], [0.18, 0.24]], 10, OD, "final drive housing", cap1=OD))
CULL = {"_doc": "faces of the track's top run wholly behind the skirts and under the fenders are deleted (never seen)", "z_min": 1.19, "y_abs_max": 2.15, "tracks": True}


# ------------------------------------------------------------------------------------------------ turret
def turret_casting():
	# z, y front, y rear, half width, exponent front, exponent rear, y widest, (z rises by `tilt` per m behind tilt_y)
	low = [(1.68, 1.17, -0.97, 1.09, 2.0, 2.1, 0.10, -0.5, 0.0), (1.735, 1.45, -1.14, 1.33, 2.3, 2.3, 0.0, -0.5, 0.0),
		   (1.82, 1.69, -1.30, 1.46, 2.5, 2.6, -0.15, -0.6, 0.0), (1.90, 1.77, -1.42, 1.50, 2.6, 2.8, -0.25, -0.8, 0.0)]
	up = [(1.955, 1.785, -2.40, 1.505, 2.6, 3.2, -0.30, -0.9, 0.055), (2.03, 1.78, -2.55, 1.485, 2.6, 3.2, -0.32, -0.9, 0.05),
		  (2.18, 1.73, -2.58, 1.395, 2.6, 3.2, -0.35, -0.9, 0.03), (2.33, 1.61, -2.52, 1.295, 2.55, 3.2, -0.38, -0.9, 0.0),
		  (2.44, 1.42, -2.43, 1.195, 2.45, 3.1, -0.40, -0.9, -0.012), (2.515, 1.16, -2.28, 1.06, 2.35, 3.0, -0.42, -0.9, -0.022),
		  (2.565, .82, -2.06, .88, 2.2, 2.8, -0.45, -0.9, -0.030), (2.590, .38, -1.74, .62, 2.0, 2.6, -0.50, -0.9, -0.034)]
	secs = low + catmull(up, [0, 1, 2, 3, 4, 5, 6, 7])
	return part("shell", "casting", OD, "low wide round cast turret: widest just above the ring, sides leaning in ~33 deg to a soft shoulder and a nearly flat roof, blunt "
				"round front, a long bustle whose underside rises to the rear over an undercut ring; flat pads for the stars and the roof mark",
				axis="z", n=[11, 11], sections=[r5(s) for s in secs])


TUR = turret_casting()
_s0 = Surf(TUR)
STAR_T = 0.42
_star = _s0.side(1, -0.80, 2.17)
_f1, TUR_DEPTH = flat_for(_s0, _star, STAR_T * 0.5, STAR_T * 0.5)
_roofpl = Plane(_s0.hit([0, -1.42, 6.0], [0, 0, -1])[0], norm(_s0.top(0, -1.42).n))
_roofpl = Plane(_roofpl.o, [0.0, _roofpl.n[1], _roofpl.n[2]])
_f2, ROOF_DEPTH = flat_for(_s0, _roofpl, 0.25, 0.25)
TUR["flats"] = [_f1, {"p": [-_f1["p"][0]] + _f1["p"][1:], "n": [-_f1["n"][0]] + _f1["n"][1:]}, _f2, {"p": [0, FACE_Y - 0.03, AXIS_Z], "n": [0, 1, 0]}]
TS = Surf(TUR)


def cupola(T, surf, x, y, r=0.42, doc=None):
	"""Low open-ring cupola with vision blocks, a round lid and the machine gun outside it."""
	z = surf.hit([x, y, 6.0], [0, 0, -1])[0][2]
	lo = min(surf.hit([x + r * math.cos(a), y + r * math.sin(a), 6.0], [0, 0, -1])[0][2] for a in (math.pi * k / 4 for k in range(8)))
	T.append(lathe("cupola", (x, y, lo - 0.02), (0, 0, 1), [[r + 0.02, 0.0], [r, z - lo + 0.09], [r - 0.05, z - lo + 0.15], [r - 0.10, z - lo + 0.155],
					[r - 0.12, z - lo + 0.20]], 18, OD, doc, paints=[OD, OD, ODD, OD], cap1=OD))
	for k in range(6):
		a = math.radians(30 + 60 * k)
		c = (x + (r - 0.055) * math.cos(a), y + (r - 0.055) * math.sin(a), z + 0.108)
		T.append(ob("cupola_block", c, (0.17, 0.09, 0.13), OD, rot=[0, 0, 30 + 60 * k - 90], edge_wear=False,
					standoff="block let 5 cm into the cupola ring"))
		T.append(ob("cupola_glass", (x + (r - 0.005) * math.cos(a), y + (r - 0.005) * math.sin(a), z + 0.14), (0.13, 0.012, 0.04), "glass", rot=[0, 0, 30 + 60 * k - 90],
					edge_wear=False))
	# machine gun on a cradle ahead of the lid
	mz = z + 0.34
	T += [
		ob("mg_cradle", (x + 0.03, y + 0.10, z + 0.225), (0.24, 0.12, 0.13), ODD, edge_wear=False),
		ob("mg_shield_box", (x + 0.03, y + 0.02, mz), (0.30, 0.44, 0.17), OD, "machine gun in a small armoured box outside the low cupola" if doc else None, bevel=0.03,
		   standoff="machine gun body carried on its cradle"),
		ob("mg_feed_box", (x + 0.215, y + 0.02, mz - 0.01), (0.13, 0.26, 0.17), ODD, edge_wear=False),
		cyl("mg_jacket", (x + 0.03, y + 0.22, mz + 0.01), (x + 0.03, y + 0.52, mz + 0.02), 0.036, 6, "steel_dark"),
		cyl("mg_barrel", (x + 0.03, y + 0.495, mz + 0.02), (x + 0.03, y + 1.06, mz + 0.038), 0.021, 6, "steel_dark"),
	]
	for s in (1, -1):
		T.append(ob("mg_grip", (x + 0.03 + s * 0.06, y - 0.24, mz + 0.01), (0.03, 0.12, 0.03), "steel_dark", edge_wear=False))
	return z


def roof_hatch(T, surf, x, y, r=0.30, doc=None):
	pl = surf.top(x, y)
	T.append(lathe("loader_hatch", pl.at(0, 0, -0.045), pl.n, [[r + 0.045, 0.0], [r + 0.045, 0.062], [r, 0.068], [r - 0.015, 0.105]], 18, OD, doc,
				   paints=[OD, ODD, OD], cap1=OD))
	T.append(sbox("loader_hinge", pl, 0.0, -(r + 0.01), (0.30, 0.09, 0.09), sink=0.03, paint=ODD, edge_wear=False))
	T.append(sbox("loader_handle", pl, 0.0, 0.10, (0.16, 0.03, 0.035), sink=-0.055, paint=ODD, edge_wear=False))
	q = surf.top(x, y + r + 0.17)
	T.append(sbox("loader_periscope", q, 0, 0, (0.19, 0.14, 0.11), sink=0.02, paint=OD, edge_wear=False))
	T.append(sbox("loader_periscope_glass", q, 0, 0.071, (0.14, 0.008, 0.05), sink=-0.025, paint="glass", edge_wear=False))


def eye_bulge(T, surf, y, z, r=0.165, doc=None):
	"""Small armoured rangefinder eye on each side."""
	for s in (1, -1):
		p = surf.hit([s * 6, y, z], [-s, 0, 0])[0]
		T.append(lathe("rangefinder_eye", (p[0] - s * 0.30, y, z), (s, 0, 0), [[r * 1.08, 0.0], [r * 1.02, 0.33], [r * 0.78, 0.39], [r * 0.48, 0.405]], 14, OD,
					   doc if s == 1 else None, cap1="glass", paints=[OD, OD, ODD]))


def rail(T, surf, s, ys, z, off=0.075, r=0.016, name="grab_rail", doc=None):
	fr = [surf.side(s, y, z) for y in ys]
	T.append(tube(name, [f.at(0, 0, off) for f in fr], r, 5, ODD, doc))
	for f in fr:
		T.append(tube(name + "_post", [f.at(0, 0, -0.015), f.at(0, 0, off)], r * 0.9, 4, ODD, caps=False))


def ventilator(T, surf, x, y):
	q = surf.top(x, y)
	T.append(lathe("ventilator", q.at(0, 0, -0.03), q.n, [[0.165, 0.0], [0.165, 0.055], [0.19, 0.07], [0.12, 0.115]], 12, OD, "ventilator dome", paints=[ODD, OD, OD], cap1=OD))


def antenna(T, surf, x, y, h=1.35):
	p = surf.hit([x, y, 6.0], [0, 0, -1])[0]
	T.append(lathe("aerial_base", (x, y, p[2] - 0.03), (0, 0, 1), [[0.062, 0.0], [0.062, 0.07], [0.034, 0.17]], 7, ODD, cap1=ODD))
	T.append(cyl("aerial", (x, y, p[2] + 0.13), (x, y - 0.10, p[2] + h), 0.0085, 3, "steel_dark", r1=0.005, caps=False))


def turret_parts():
	T = [copy.deepcopy(TUR)]
	T[0]["points"] = [[0, 0, 2.590]]  # read by the build path's height check only
	T.append(house("gun_port", [[FACE_Y - 0.34, .775, .385, 3.2], [FACE_Y - 0.025, .775, .385, 3.2], [FACE_Y, .75, .36, 3.2]], AXIS_Z, OD,
				   "low raised rim on the flat front face of the turret: mantlets of every size seat against it", edge_wear=False))
	T.append(ob("gun_opening", (0, FACE_Y + 0.001, AXIS_Z), (0.62, 0.008, 0.40), "grille", edge_wear=False))
	for x, z in ((-0.87, 1.96), (-0.90, 2.12), (-0.82, 2.29), (-0.60, 2.43), (0.60, 2.43), (0.82, 2.29), (0.90, 2.12), (0.87, 1.96)):
		T.append(bolt_on(TS.front(x, z), 0.028, 0.022))
	z = cupola(T, TS, 0.53, -0.48, doc="low commander's cupola, right side of the roof, six vision blocks")
	roof_hatch(T, TS, -0.53, -0.50, doc="loader's round hatch, left side of the roof")
	eye_bulge(T, TS, 0.10, 2.335, doc="small rangefinder eye on each side of the turret, high on the shoulder")
	for s in (1, -1):
		rail(T, TS, s, (-0.32, -0.80, -1.28), 2.425, doc="long hand rail along each side" if s == 1 else None)
		T.append(ring_eye("lifting_ring", TS.top(s * 0.74, 0.76), 0.075, 0.018, 90, doc="lifting rings on the front shoulders and the bustle" if s == 1 else None))
		T.append(ring_eye("lifting_ring", TS.top(s * 0.80, -1.78), 0.065, 0.016, 90))
	# searchlight left of the gun, on its own bracket on the turret front
	sx, sy = -0.40, 1.02
	q = TS.top(sx, sy)
	zc = q.o[2] + 0.33
	T += [
		ob("searchlight_base", (sx, sy, q.o[2] + 0.03), (0.26, 0.26, 0.13), ODD, "searchlight on a bracket on the turret front, left of the gun", bevel=0.015, bevel_skip=[0, 0, -1], edge_wear=False),
		ob("searchlight_fork", (sx - 0.215, sy, zc - 0.10), (0.03, 0.10, 0.31), ODD, edge_wear=False, standoff="fork arm of the lamp, stands on the cross piece"),
		ob("searchlight_fork", (sx + 0.215, sy, zc - 0.10), (0.03, 0.10, 0.31), ODD, edge_wear=False, standoff="fork arm of the lamp, stands on the cross piece"),
		ob("searchlight_cross", (sx, sy, zc - 0.245), (0.46, 0.10, 0.03), ODD, edge_wear=False, standoff="cross piece bolted on the base block"),
		lathe("searchlight", (sx, sy - 0.17, zc), (0, 1, 0), [[0.10, 0.0], [0.19, 0.06], [0.215, 0.14], [0.222, 0.34], [0.188, 0.345]], 16, OD, cap0=OD, cap1="glass", paints=[OD, OD, OD, ODD]),
	]
	# gunner's roof periscope, ventilator dome
	q = TS.top(0.42, 0.44)
	T.append(sbox("gunner_periscope", q, 0, 0, (0.26, 0.20, 0.13), sink=0.03, paint=OD, bevel=0.018))
	T.append(sbox("gunner_periscope_glass", q, 0, 0.101, (0.19, 0.008, 0.06), sink=-0.03, paint="glass", edge_wear=False))
	ventilator(T, TS, 0.0, -0.96)
	antenna(T, TS, -0.72, -1.55)
	antenna(T, TS, 0.74, -1.52)
	# long basket round the bustle
	BX, B0, B1, Z0, Z1 = 1.62, -1.42, -3.22, 1.985, 2.40
	B = lambda n, a, b, r=0.020, sg=4, doc=None: T.append(cyl(n, a, b, r, sg, OD, doc, caps=n == "basket_rail"))  # noqa: E731
	for zz, r in ((Z0, 0.024), ((Z0 + Z1) / 2, 0.016), (Z1, 0.026)):
		for s in (1, -1):
			B("basket_rail", (s * BX, B0, zz), (s * BX, B1, zz), r, doc="long stowage basket round the bustle and past both flanks (reads from the game camera), "
			  "bars on brackets welded to the turret" if (zz == Z0 and s == 1) else None)
		B("basket_rail", (-BX, B1, zz), (BX, B1, zz), r)
	for s in (1, -1):
		for y in (B0, -1.87, -2.32, -2.77, B1):
			B("basket_post", (s * BX, y, Z0), (s * BX, y, Z1), 0.018)
		for y, zz in ((B0, Z0), (B0, (Z0 + Z1) / 2)):
			p = TS.hit([s * 6, y, zz], [-s, 0, 0])[0]
			B("basket_bracket", (p[0] - s * 0.03, y, zz), (s * BX, y, zz), 0.022)
	for k in range(1, 6):
		x = -BX + 2 * BX * k / 6
		B("basket_post", (x, B1, Z0), (x, B1, Z1), 0.018)
	FLOOR = (-1.72, -2.10, -2.50, -2.72, -2.92)
	for y in FLOOR:
		B("basket_floor", (-BX, y, Z0), (BX, y, Z0), 0.018)
	for x in (-1.08, -0.36, 0.36, 1.08):
		p = TS.hit([x, -8.0, 2.10], [0, 1, 0])[0]
		B("basket_floor", (x, p[1] + 0.06, 2.10), (x, B1, Z0), 0.018)
	# loads sink 1.3 cm onto the floor bars (flat tops at 0.707 r; a roll's lowest corner is 0.985 r under its axis)
	top = Z0 + 0.018 * 0.707 - 0.013
	ty, tz = -2.90, top + 0.985 * 0.195
	T += roll("tarp_roll", (-1.12, ty, tz), (0.62, ty, tz), 0.195, CANVAS, (0.2, 0.5, 0.8), "canvas rolls, boxes and cans in the basket")
	T += roll("bedroll", (-1.43, -1.62, top + 0.133), (-1.43, -2.42, top + 0.133), 0.135, CANVAS2)
	T += roll("bedroll", (1.43, -1.56, top + 0.133), (1.43, -2.20, top + 0.133), 0.135, CANVAS)
	# the small roll lies in the valley between the bustle and the big roll, touching both
	z = tz + 0.26
	while True:
		y = max(TS.hit([x, -8.0, z], [0, 1, 0])[0][1] for x in (-0.05, 0.40)) - 0.094 + 0.014
		if math.hypot(y - ty, z - tz) <= (0.195 + 0.10) * 0.94 - 0.014:
			break
		z -= 0.002
		assert z > tz, "small roll falls through"
	T += roll("bedroll", (-0.55, y, z), (0.45, y, z), 0.10, CANVAS2)
	for k, x in enumerate((0.84, 1.06, 1.28)):
		T.append(ob("jerrycan", (x, -2.98, top + 0.22), (0.17, 0.34, 0.44), ODD if k != 1 else OD, bevel=0.022, bevel_skip=[0, 0, -1], edge_wear=False, standoff="stands on the basket floor bars"))
		T.append(ob("jerrycan_handle", (x, -2.98, top + 0.44 + 0.0075), (0.04, 0.16, 0.035), ODD, edge_wear=False))
	T.append(ob("ammo_box", (1.40, -2.52, top + 0.10), (0.30, 0.34, 0.20), OD, bevel=0.012, edge_wear=False, standoff="stands on the basket floor bars"))
	return T


# ------------------------------------------------------------------------------------------------ gun
def gun_block(trun_y, axis_z):
	dy, dz = trun_y - TRUN_Y, axis_z - AXIS_Z
	f = FACE_Y
	prof = [(f + 0.08, .235, OD), (f + 0.24, .230, OD), (f + 0.29, .200, OD), (f + 0.50, .168, ODD), (f + 0.51, .142, OD), (f + 0.59, .138, OD), (f + 0.60, .116, OD),
			(3.86, .106, ODD), (3.87, .148, OD), (3.93, .168, OD), (4.56, .168, OD), (4.62, .148, ODD), (4.63, .102, OD), (5.14, .096, OD),
			(5.15, .150, OD), (5.18, .165, OD), (5.36, .165, "grille"), (5.36, .084, "grille"), (5.52, .084, OD), (5.52, .165, OD), (5.71, .165, OD), (5.75, .135, ODD), (5.83, .112, ODD)]  # the tip stays the last point: it places the Muzzle
	st = [[f - 0.17, .70, .345, 3.0], [f + 0.03, .70, .345, 3.0], [f + 0.10, .655, .315, 3.0], [f + 0.15, .55, .255, 2.8], [f + 0.175, .40, .185, 2.6]]
	sh = house("mantlet", [[y + dy] + r for y, *r in st], axis_z, OD, "wide rounded cast gun shield (1.40 x 0.69 m) bulging out of the turret front, its flat back seats on any "
			   "mount; coax and sight ports either side, lifting rings on top", edge_wear=False)
	P = lambda x, y, z: (x, y + dy, z + dz)  # noqa: E731
	# narrower than the shield's wings, so it never decides where the gun seats (GarageFit reads the wings)
	sleeve = house("gun_cradle", [[f - 0.48 + dy, .25, .22, 3.0, .045], [f - 0.10 + dy, .25, .22, 3.0, .045]], axis_z, ODD, "gun cradle behind the shield: fills the wedge "
				   "between the shield and a sloped front plate on small older turrets, hidden inside the big ones", n=(4, 4), edge_wear=False)
	parts = [sh, sleeve,
			 lathe("coax_port", P(0.37, f + 0.09, AXIS_Z + 0.03), (0, 1, 0), [[0.060, 0.0], [0.060, 0.115], [0.036, 0.12]], 9, OD, cap1="grille"),
			 lathe("sight_port", P(-0.41, f + 0.08, AXIS_Z + 0.08), (0, 1, 0), [[0.052, 0.0], [0.052, 0.11], [0.034, 0.115]], 9, OD, cap1="glass")]
	parts.append(lathe("muzzle_bore", P(0, 5.83, AXIS_Z), (0, 1, 0), [[.112, 0.0], [.074, 0.0], [.066, -0.20]], 14, OD, "open dark bore behind a painted rim", paints=[ODD, "grille"], cap1="grille"))
	for x in (-0.36, 0.36):
		pl = Plane(P(x, f - 0.03, AXIS_Z + 0.335), (0, 0, 1))
		parts.append(ring_eye("mantlet_ring", pl, 0.055, 0.015, 90))
	for x, z in ((-.54, .13), (-.54, -.14), (.54, .13), (.54, -.14)):
		parts.append(lathe("mantlet_bolt", P(x, f + 0.09, AXIS_Z + z), (0, 1, 0), [[0.024, 0.0], [0.024, 0.055]], 5, OD, cap1=OD))
	return {"_doc": D + "medium gun T5 (fictional): trunnion -> muzzle 4.34 m, a stepped cast collar, a thick tube (r 0.116 -> 0.096, thicker than the T4 medium gun's 0.078 so "
			"it reads from above), a large drum bulge far forward and a two-baffle drum brake; the wide rounded shield is its mantlet",
			"segs": 14, "cap1": None, "profile": [[round(y + dy, 4), r] for y, r, _ in prof], "paints": [c for _, _, c in prof[:-1]], "parts": parts}


# ------------------------------------------------------------------------------------------------ casemate
CM_AXIS, CM_FACE = 1.95, 2.39
CM_TRUN = round(CM_FACE - 0.16, 3)


def shell_casting():
	keys = [(1.395, 2.60, -2.02, 1.795, 2.2, 3.4, .1, 0, 0), (1.50, 2.52, -1.97, 1.79, 2.2, 3.4, .1, 0, 0), (1.62, 2.40, -1.90, 1.74, 2.2, 3.4, .1, 0, 0),
			(1.73, 2.27, -1.83, 1.665, 2.2, 3.3, .1, 0, 0), (1.88, 2.09, -1.75, 1.555, 2.2, 3.2, .05, 0, 0), (2.06, 1.84, -1.66, 1.415, 2.2, 3.1, -.02, 0, 0),
			(2.22, 1.55, -1.55, 1.255, 2.2, 3.0, -.08, 0, 0), (2.35, 1.21, -1.38, 1.05, 2.15, 2.8, -.1, 0, 0), (2.44, .84, -1.13, .81, 2.1, 2.6, -.1, 0, 0),
			(2.485, .42, -.78, .52, 2.0, 2.4, -.1, 0, 0)]
	return part("shell", "casting", OD, "one broad low cast shell instead of a turret, no ring: grows out of both fenders over the full hull width, from the top of the bow to y -1.9, "
				"round front, sides leaning in ~38 deg, crowned roof 2.49 m; flat pads for the stars", axis="z", n=[12, 12], sections=[r5(k) for k in keys])


SHELL = shell_casting()
_s0 = Surf(SHELL)
_cst = _s0.side(1, -0.45, 1.93)
STAR_C = 0.44
_f3, CM_DEPTH = flat_for(_s0, _cst, STAR_C * 0.5, STAR_C * 0.5)
SHELL["flats"] = [_f3, {"p": [-_f3["p"][0]] + _f3["p"][1:], "n": [-_f3["n"][0]] + _f3["n"][1:]}]
CS = Surf(SHELL)
HOUSE = house("gun_house", [[0.70, .62, .30, 2.8, .14], [1.20, .84, .385, 3.0, .055], [1.65, .95, .42, 3.2, .015], [2.05, .99, .43, 3.4], [CM_FACE - 0.13, .985, .42, 3.4], [CM_FACE - 0.04, .94, .375, 3.4],
							[CM_FACE, .85, .315, 3.4]], CM_AXIS, OD, "wide rounded-rectangle gun housing cast in one with the shell; its flat face takes every mantlet from small to large", n=(6, 6),
			  edge_wear=False)
_s0 = Surf(HOUSE)
STAR_H = 0.42
_hpl = _s0.top(0.0, 1.98)
_hpl = Plane(_hpl.o, [0.0, _hpl.n[1], _hpl.n[2]])
_f4, HOUSE_DEPTH = flat_for(_s0, _hpl, STAR_H * 0.5, STAR_H * 0.5)
HOUSE["flats"] = [_f4]


def fillet(w=0.075):
	"""Cast fillet where the gun housing leaves the shell. One column per lengthwise line of the housing: P where the line surfaces from the shell, A
	`w` further along the same line, B `w` out on the shell; a concave strip runs A - B past P. The builder stitches it into both
	castings (a sheet laid on them leaves a pale line along its edge in the bake). Narrower on the roof, a point on the seam at the lower ends."""
	R = casting_rings(HOUSE)
	n = len(R[0])
	hs, cols = Surf(HOUSE), []

	def under(p):  # height of the shell over p (positive: p is inside the shell)
		try:
			return CS.hit([p[0], p[1], 6.0], [0, 0, -1])[0][2] - p[2]
		except ValueError:
			return -1.0
	for j in range(n // 2, -1, -1):  # from the roof centre down the right flank
		line = [list(r[j]) for r in R]
		for i, (a, b) in enumerate(zip(line, line[1:])):
			if under(a) > 0 >= under(b):
				lo, hi = a, b
				for _ in range(20):
					m = [(x + y) / 2 for x, y in zip(lo, hi)]
					lo, hi = (m, hi) if under(m) > 0 else (lo, m)
				if lo[1] < CM_FACE - 0.22 and lo[2] > CM_AXIS - 0.32:
					cols.append((lo, i, line))
				break
	half = []
	for k, (p, i, line) in enumerate(cols):
		s = k / (len(cols) - 1)
		ww = w * min(1.0, 0.45 + 1.6 * s, 0.35 + 2.5 * (1 - s))
		if k == len(cols) - 1:
			half.append([p] * 4)
			break
		left_, A = ww, p
		for q in line[i + 1:]:  # along the housing line
			d = math.dist(A, q)
			if d >= left_:
				A = add(A, sub(q, A), left_ / d)
				break
			A, left_ = q, left_ - d
		for fp, fn in hs.flats:  # the star's flat cuts the roof: down onto it
			A = add(A, fn, min(0.0, -dot(sub(A, fp), fn)))
		nh, ns = _near(hs, p), _near(CS, p)
		B = CS.hit(add(add(p, norm(sub(nh, [dot(nh, ns) * c for c in ns])), ww), ns, 0.25), [-c for c in ns])[0]
		half.append([[A[c] * (1 - u) ** 2 + p[c] * 2 * u * (1 - u) + B[c] * u * u for c in range(3)] for u in (0, 0.22, 0.6, 1.0)])
	mir = [[[-q[0], q[1], q[2]] for q in r] for r in half[:0:-1]]
	return part("house_fillet", "patch", OD, "cast fillet between gun housing and shell, about 7 cm, fading out on the roof", rows=[[r5(q) for q in r] for r in mir + half],
				out=[0.0, 0.0, -1.0], edge_wear=False, stitch=[HOUSE["name"], SHELL["name"]])


def _near(surf, p):
	"""outward normal of the surface at a point on it"""
	best = None
	for a, b, c in surf.t:
		n_ = cross(sub(b, a), sub(c, a))
		l = math.sqrt(dot(n_, n_))
		if l < 1e-10:
			continue
		n_ = [x / l for x in n_]
		h = dot(sub(p, a), n_)
		q = add(p, n_, -h)
		out = 0.0
		for u, v in ((a, b), (b, c), (c, a)):
			out = max(out, -dot(cross(sub(v, u), sub(q, u)), n_) / max(math.dist(u, v), 1e-9))
		d = abs(h) + out
		if best is None or d < best[0]:
			best = (d, n_)
	n_ = best[1]
	return n_ if n_[0] * p[0] + n_[2] * (p[2] - 1.5) + 0.2 * n_[1] * (p[1] - 0.5) > 0 else [-c for c in n_]


def cm_parts():
	T = [copy.deepcopy(SHELL)]
	T[0]["points"] = [[0, 0, 2.485]]
	T.append(copy.deepcopy(HOUSE))
	T.append(fillet())
	T.append(ob("gun_opening", (0, CM_FACE + 0.001, CM_AXIS), (0.62, 0.008, 0.40), "grille", edge_wear=False))
	face = Plane((0, CM_FACE - 0.02, CM_AXIS), (0, 1, 0))
	T += bolts(face, [(s * a, b) for s in (1, -1) for a, b in ((0.77, 0.12), (0.77, -0.12))], r=0.028, h=0.035, name="house_bolt")
	cupola(T, CS, 0.53, -0.62, doc="low commander's cupola, right rear of the shell, machine gun outside it")
	roof_hatch(T, CS, -0.53, -0.62, doc="loader's round hatch, left rear of the shell")
	eye_bulge(T, CS, 0.42, 2.13, 0.17, doc="small rangefinder eye on each side of the shell")
	q = CS.top(-0.42, 0.62)
	T.append(sbox("sight_hood", q, 0, 0, (0.32, 0.24, 0.17), sink=0.045, paint=OD, doc="gunner's sight hood on the front of the roof", bevel=0.02))
	T.append(sbox("sight_hood_glass", q, 0, 0.121, (0.24, 0.008, 0.075), sink=-0.035, paint="glass", edge_wear=False))
	ventilator(T, CS, 0.0, -0.98)
	for s in (1, -1):
		rail(T, CS, s, (-0.10, -0.55, -1.00), 2.215, doc="hand rail along each side of the roof" if s == 1 else None)
		T.append(ring_eye("lifting_ring", CS.top(s * 0.98, 0.80), 0.075, 0.018, 90, doc="lifting rings" if s == 1 else None))
		T.append(ring_eye("lifting_ring", CS.top(s * 0.86, -1.18), 0.07, 0.017, 90))
	antenna(T, CS, -0.72, -1.22)
	antenna(T, CS, 0.74, -1.26)
	# spare links on the right flank, tool rack on the left flank: they follow the round shell
	for k in range(4):
		pl = CS.side(1, 1.02 - 0.0 * k - 0.19 * k, 1.80)
		T.append(sbox("side_link", pl, 0, 0, (0.165, 0.40, 0.05), sink=0.012, paint="track_steel", doc="spare track links hung on the right flank" if k == 0 else None, bevel=0.007,
					  edge_wear=False))
		T.append(sbox("side_link_bar", pl, 0, 0, (0.045, 0.35, 0.03), sink=-0.034, paint="track_steel", edge_wear=False))
	pl = CS.side(-1, 0.72, 1.80)
	T.append(sbox("side_box", pl, 0, 0, (0.70, 0.34, 0.17), sink=0.04, paint=OD, doc="stowage box on the left flank", bevel=0.016))
	T.append(sbox("side_box_lid", pl, 0, 0.12, (0.71, 0.08, 0.028), sink=-0.118, paint=OD, edge_wear=False))
	for a in (-0.2, 0.2):
		T.append(sbox("side_box_hasp", pl, a, 0.05, (0.06, 0.08, 0.02), sink=-0.126, paint=ODD, edge_wear=False))
	# rear: canvas roll and box standing on the deck (sunk 1.3 cm) behind the shell, the roll against the shell, the box against the rack bar
	DECK = 1.655 - 0.013
	for s in (1, -1):
		T.append(tube("rack_side", [CS.hit([s * 0.92, -8, 1.95], [0, 1, 0])[0], (s * 0.92, -2.12, 1.95), (s * 0.92, -2.12, 1.63)], 0.02, 5, OD, "low stowage rack on the shell's rear" if s == 1 else None))
	T.append(tube("rack_bar", [(-0.92, -2.12, 1.95), (0.92, -2.12, 1.95)], 0.02, 5, OD))
	T.append(tube("rack_bar", [(-0.92, -2.12, 1.74), (0.92, -2.12, 1.74)], 0.02, 5, OD))
	T += roll("tarp_roll", (-0.84, -1.955, DECK + 0.133), (0.50, -1.955, DECK + 0.133), 0.135, CANVAS, (0.22, 0.78))
	T.append(ob("ammo_box", (0.71, -2.015, DECK + 0.10), (0.30, 0.20, 0.20), OD, bevel=0.012, edge_wear=False, standoff="stands in the rear rack on the deck"))
	return T


def travel_lock():
	"""Open gun cradle on the bow (Hull node): two legs and a U wide enough for thick barrels."""
	y, H = 3.17, []
	LR, LD = 0.332, 0.338  # cradle bar radius sideways / down: the thickest howitzer sleeve (0.28) stays clear
	for s in (1, -1):
		q = HS.top(s * 0.52, y)
		H.append(sbox("lock_foot", q, 0, 0, (0.18, 0.20, 0.07), sink=0.02, paint=ODD, bevel=0.012, edge_wear=False,
					  doc="travel lock: an open cradle under the gun on two braced legs, clear of thick barrels" if s == 1 else None))
		H.append(tube("lock_leg", [(s * 0.52, y, q.o[2] + 0.02), (s * LR * math.cos(math.radians(46)), y, CM_AXIS - LD * math.sin(math.radians(46)))], 0.040, 6, OD,
					  "leg, runs into the middle of the cradle bar" if s == 1 else None))
	U = [(LR * math.cos(a), y, CM_AXIS + LD * math.sin(a)) for a in (math.radians(180 + 180 * k / 10) for k in range(11))]
	H.append(tube("lock_cradle", [(-LR, y, CM_AXIS + 0.10)] + U + [(LR, y, CM_AXIS + 0.10)], 0.036, 6, OD))
	H.append(tube("lock_brace", [(-0.41, y, 1.55), (0.41, y, 1.55)], 0.028, 5, ODD))
	return H


# ------------------------------------------------------------------------------------------------ paint, assembly
WEATHER = {"_doc": "weathering recipe (ADR 0035), palette defaults; mud band ends at 1.25 m, under the fenders (1.41); running gear factor as the T4 medium",
		   "mud_high": [0.45, 0.7, 1.25], "nodes": {"WheelsL": 0.45, "WheelsR": 0.45}}
VSHADE = [
	{"_doc": "hull: tops lighter than sides", "node": "Hull", "axis": "nz", "z0": 0.2, "z1": 0.9, "k0": 0.86, "k1": 1.0},
	{"_doc": "hull roof / deck a step darker than the turret roof (rule 13)", "node": "Hull", "z0": 1.50, "z1": 1.66, "k0": 1.0, "k1": 0.82},
	{"_doc": "running gear full value", "node": "WheelsL", "z0": -9, "z1": 9, "k0": 1.0, "k1": 1.0},
	{"node": "WheelsR", "z0": -9, "z1": 9, "k0": 1.0, "k1": 1.0},
]


def star(fl_or_frame, size, node=None, doc=None, flip=False):
	"""Star centred on a flat pad: exactly on its plane."""
	pl = fl_or_frame
	d = {"_doc": doc, "c": r5(pl.o), "u": r5(pl.u), "up": r5(pl.v), "size": size, "sub": 0, "lift": 0.002}
	if node:
		d["node"] = node
	return d


def on_flat(pl, fl):
	"""The frame pl moved along its normal onto the flat."""
	return Plane(add(pl.o, pl.n, dot(sub(fl["p"], pl.o), pl.n)), fl["n"])


def mirror(pl):
	return Plane([-pl.o[0], pl.o[1], pl.o[2]], [-pl.n[0], pl.n[1], pl.n[2]])


def common(id_, doc, shape, turret, gun, trun_y, axis_z, vshade, stars, hull, cull=False):
	sp = {
		"_doc": doc, "id": id_, "data": "assets/source/tanks/specs/%s.json" % id_, "palette": "assets/source/tanks/palette.json", "shading": "soft",
		"gun_ids": {"_doc": "role -> gun id (garage-only, no data file)", "base": "gx_al_medium_gun5"},
		"blueprint": {"_note": "designed: every value is the spec's own design value", "ring_y": RING[1], "ring_z": RING[2], "gun_axis_z": axis_z, "hull_length": 6.97,
					  "hull_width": 3.63, "hull_roof_z": RING[2]},
		"shape": shape, "ring_x": 0.0, "trunnion_y": trun_y,
		"paint": {"base": OD, "camo": None, "edge_break": 0.15, "weathering": copy.deepcopy(WEATHER),
				  "markings": {"_doc": "plain Allied white stars, each on one flat pad of its casting", "stars": stars}},
		"node_camo": {}, "vertex_shade": vshade, "hull": hull, "turret": turret, "gun": gun, "running_gear": dict(running_gear)}
	if cull:
		sp["running_gear"]["cull_hidden"] = CULL
	return sp


def shape(height, axis_z, barrel):
	return {"_doc": "the model's own shape (read by the builder as its data file; garage-only, never a sim value)",
			"hull": {"height_m": RING[2], "length_m": 6.97, "width_m": 3.63}, "turret": {"pivot_offset_m": RING[1], "ring_height_m": RING[2], "height_m": round(height, 3)},
			"muzzle": {"height_m": axis_z, "barrel_length_m": round(barrel, 3)}}


def dump(spec):
	path = os.path.join(SPECS, spec["id"] + ".json")
	with open(path, "w") as f:
		json.dump(spec, f, indent="\t")
		f.write("\n")
	print("wrote", os.path.relpath(path))


GEN = "Built with build_gx_t5_allied_medium.py; this file is written by gen_gx_t5_allied_medium.py. `data` points at this file: its `shape` block is the model's own shape."


def main():
	gl = on_flat(_s0_glacis, HULL["flats"][0])
	stars_h = [star(gl, 0.42, None, "white star on the flat pad on the upper bow")]
	# tank
	g = gun_block(TRUN_Y, AXIS_Z)
	ts = on_flat(_star, _f1)
	stars = stars_h + [star(ts, STAR_T, "Turret", "white star on the flat pad on each turret side"), star(mirror(ts), STAR_T, "Turret"),
					   star(on_flat(_roofpl, _f2), 0.46, "Turret", "white star on the flat of the bustle roof, seen from above")]
	vt = [{"_doc": "dark undercut at the turret base (rule 13)", "node": "Turret", "z0": 0.02, "z1": 0.16, "k0": 0.45, "k1": 1.0},
		  {"_doc": "turret: tops lighter than walls", "node": "Turret", "axis": "nz", "z0": 0.0, "z1": 0.9, "k0": 0.88, "k1": 1.0}] + VSHADE
	dump(common("gx_al_medium5", "gx_al_medium5: garage-only Allied medium hull T5 + medium turret T5 + medium gun T5 (modular garage, ADR 0065; DESIGNED by the game, "
				"ADR 0017): an early post-war round-cast medium. " + GEN, shape(2.590 - RING[2], AXIS_Z, g["profile"][-1][0] - RING[1]), turret_parts(), g, TRUN_Y, AXIS_Z, vt, stars,
				hull_parts(False), cull=True))
	# casemate
	g = gun_block(CM_TRUN, CM_AXIS)
	cs = on_flat(_cst, _f3)
	stars = [star(cs, STAR_C, "Turret", "white star on the flat pad on each flank of the shell"), star(mirror(cs), STAR_C, "Turret"),
			 star(on_flat(_hpl, _f4), STAR_H, "Turret", "white star on the flat top of the gun housing, seen from above")]
	vc = [{"_doc": "shell: tops lighter than walls", "node": "Turret", "axis": "nz", "z0": 0.0, "z1": 0.9, "k0": 0.88, "k1": 1.0}] + VSHADE
	dump(common("gx_al_medium5_cm", "gx_al_medium5_cm: garage-only Allied medium casemate T5 (modular garage, ADR 0065; DESIGNED by the game, ADR 0017): the gx_al_medium5 hull with one "
				"broad low cast shell instead of a turret. Turret node = the fixed shell (origin on the hull's ring point), Gun node = its mount. " + GEN,
				shape(2.485 - RING[2], CM_AXIS, g["profile"][-1][0] - RING[1]), cm_parts(), g, CM_TRUN, CM_AXIS, vc, stars, hull_parts(True) + travel_lock()))
	print("flat depths (m): bow %.4f turret %.4f roof %.4f shell %.4f house %.4f" % (GLACIS_DEPTH, TUR_DEPTH, ROOF_DEPTH, CM_DEPTH, HOUSE_DEPTH))


_s0_glacis = Surf({k: v for k, v in HULL.items() if k != "flats"}).top(0.0, STAR_BOW_Y)

if __name__ == "__main__":
	main()
