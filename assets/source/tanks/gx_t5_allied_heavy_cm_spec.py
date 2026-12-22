#!/usr/bin/env python3
"""Spec generator of the garage-only Allied heavy casemate T5: writes specs/gx_al_heavy5_cm.json.

    python3 assets/source/tanks/gx_t5_allied_heavy_cm_spec.py [--out <spec.json>]

Metres, Blender X right / Y forward / Z up, origin on the ground under the hull centre (hull y -3.75 .. 3.75). Turret and
gun parts are in hull coordinates (the builder subtracts the node origin). What was measured and what is designed:
design/models/gx_t5_allied_heavy_cm/README.md. Built by build_gx_t5_allied_heavy_cm.py.
"""
import argparse
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
M = "measured on the reference photos: "
D = "DESIGNED (not visible on any reference): "
OD = "olive_drab_dark"

# ---------------------------------------------------------------------------------------------- layout
XI, XO = 1.01, 2.26          # track unit: inner / outer face
XP = 2.235                   # side panel face; the thick skirt plate stands 2.5 cm proud of it, to XO
ZT, ZFB, ZSB = 1.32, 0.97, 0.55   # unit top, front plate lower edge, skirt lower edge
YFT, YFB, YR = 3.54, 3.75, -3.75  # front plate top / lower edge, tail
BELTS = [[1.10, 1.585], [1.675, 2.16]]
RING = (0.0, 1.0, ZT)
CAST_TOP = 2.26
FACE_Y, GUN_Z = 2.975, 1.60  # flat seat face of the mantlet bulb, gun axis
TRUN_Y = 2.87
TIP_Y = 7.35                 # 11.1 m gun forward - 3.75
FL_K = (1.90 - ZT) / (2.24 - 1.28)   # flank slope dz/dx


def r4(v):
	return round(v, 4) + 0.0


def R(*v):
	return [r4(x) for x in v]


def part(name, t, doc=None, **k):
	p = {"name": name, "type": t}
	for a, b in k.items():
		if b is not None and b is not False:
			p[a] = b
	if k.get("edge_wear") is False:
		p["edge_wear"] = False
	if doc:
		p["_doc"] = doc
	return p


def obox(name, c, size, rot=None, doc=None, ew=False, **k):
	return part(name, "obox", doc, c=R(*c), size=R(*size), rot=R(*rot) if rot else None, edge_wear=None if ew else False, **k)


def cyl(name, p0, p1, r, segs=8, doc=None, **k):
	return part(name, "cyl", doc, p0=R(*p0), p1=R(*p1), r=r4(r), segs=segs, edge_wear=False, **k)


def lathe(name, p0, d, prof, segs=12, doc=None, **k):
	return part(name, "lathe", doc, p0=R(*p0), dir=R(*d), profile=[R(*q) for q in prof], segs=segs, edge_wear=False, **k)


def convex(name, pts, doc=None, **k):
	return part(name, "convex", doc, points=[R(*q) for q in pts], **k)


def prism(name, x, prof, doc=None, **k):
	return part(name, "prism_x", doc, x=R(*x), profile_yz=[R(*q) for q in prof], **k)


def tube(name, pts, r, segs=5, doc=None, **k):
	return part(name, "tube", doc, points=[R(*q) for q in pts], r=r4(r), segs=segs, edge_wear=False, **k)


def sub(a, b):
	return [x - y for x, y in zip(a, b)]


def add(a, b, k=1.0):
	return [x + y * k for x, y in zip(a, b)]


def cross(a, b):
	return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def unit(a):
	n = math.sqrt(sum(x * x for x in a))
	return [x / n for x in a]


def euler(u, v, n):
	"""XYZ Euler angles (degrees, the obox convention R = Rz Ry Rx) of a box with axes u (size x), v (size y), n (size z)."""
	return (math.degrees(math.atan2(v[2], n[2])), math.degrees(math.asin(max(-1, min(1, -u[2])))), math.degrees(math.atan2(u[1], u[0])))


class Plane:
	"""A flat plate through three points: boxes that lie on it along their whole outline."""

	def __init__(self, a, b, c):
		self.o = a
		self.n = unit(cross(sub(b, a), sub(c, a)))
		if self.n[2] < 0:
			self.n = [-x for x in self.n]

	def z(self, x, y):
		return self.o[2] - (self.n[0] * (x - self.o[0]) + self.n[1] * (y - self.o[1])) / self.n[2]

	def p(self, x, y, off=0.0):
		return add([x, y, self.z(x, y)], self.n, off)

	def rot(self, d=(0, 1)):
		"""Box angles with size y along the plan direction d and size z along the plate's normal."""
		v = [d[0], d[1], 0.0]
		k = sum(a * b for a, b in zip(v, self.n))
		v = unit([a - k * b for a, b in zip(v, self.n)])
		return euler(cross(v, self.n), v, self.n)

	def box(self, name, x, y, size, d=(0, 1), sink=0.004, doc=None, **k):
		"""Box `size` (across, along d, thick) standing on the plate at (x, y), sunk `sink` into it."""
		return obox(name, self.p(x, y, size[2] / 2 - sink), size, self.rot(d), doc, **k)


def boxpts(x0, x1, y0, y1, z0, z1):
	return [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]


# ---------------------------------------------------------------------------------------------- castings

def plan(hw, fy, z, yc=1.0, yr=-0.80, rr=0.34, e=3.0, n=9):
	"""Plan contour of the crew casting at height z: super-elliptic front, straight sides, rounded rear corners."""
	half = []
	for i in range(n + 1):
		t = math.pi / 2 * i / n
		half.append((hw * math.sin(t) ** (2 / e), yc + (fy - yc) * math.cos(t) ** (2 / e)))
	for i in range(4):
		t = math.pi / 2 * i / 3
		half.append((hw - rr + rr * math.cos(t), yr + rr - rr * math.sin(t)))
	right = [(x, y) for x, y in half]
	left = [(-x, y) for x, y in half[::-1] if x > 1e-6]
	return [R(x, y, z) for x, y in right + left]


CAST_E = 3.5
CAST = ((1.25, 1.246, 2.650), (1.31, 1.258, 2.664), (1.46, 1.272, 2.64), (1.60, 1.275, 2.60), (1.86, 1.27, 2.52), (1.98, 1.25, 2.475), (2.06, 1.215, 2.42), (2.125, 1.165, 2.35),
		(2.18, 1.09, 2.26), (2.225, 0.98, 2.15), (2.25, 0.87, 2.02), (CAST_TOP, 0.78, 1.90))   # z, half width, front y; the shoulder turns <= 16 deg per ring: no worn facet lines on the casting


CLIP = 0.992 / 1.252


def plan_clipped(hw, fy, z, yc=1.0, yr=0.80, e=CAST_E, n=8):
	"""The casting's front contour cut off at x = +-CLIP hw (the body between the track units): the same facets as plan() of the crew casting above it."""
	full = [(hw * math.sin(math.pi / 2 * i / n) ** (2 / e), yc + (fy - yc) * math.cos(math.pi / 2 * i / n) ** (2 / e)) for i in range(n + 1)]
	c = CLIP * hw
	k = next(i for i, p in enumerate(full) if p[0] > c)
	(x0, y0), (x1, y1) = full[k - 1], full[k]
	half = full[:k] + [(c, y0 + (y1 - y0) * (c - x0) / (x1 - x0)), (c, yr)]
	return [R(x, y, z) for x, y in half + [(-x, y) for x, y in half[::-1] if x > 1e-6]]


def cast_rear(z):
	return -0.80 + max(0.0, z - 1.86) * 0.30


def tilt(y, z):
	"""The casting's roof rises to the rear (photo A: 2.14 at y 2.0, 2.19 at y 1.5, 2.27 at the rear end)."""
	return z - 0.045 * (y + 0.6) * max(0.0, min(1.0, (z - 1.86) / 0.30))


def cast_z(x, y):
	"""Height of the crew casting's surface above the plan point (x, y)."""
	z = CAST_TOP
	while z > CAST[0][0]:
		i = next(k for k in range(len(CAST) - 1) if CAST[k + 1][0] >= z - 1e-9)
		(z0, h0, f0), (z1, h1, f1) = CAST[i], CAST[i + 1]
		t = (z - z0) / (z1 - z0)
		hw, fy = h0 + (h1 - h0) * t, f0 + (f1 - f0) * t
		inside = abs(x) < hw and y > cast_rear(z) and (y < 1.0 or (abs(x) / hw) ** CAST_E + ((y - 1.0) / (fy - 1.0)) ** CAST_E < 1.0)
		if inside:
			return tilt(y, z)
		z -= 0.005
	return CAST[0][0]


ROOF = Plane((0, -0.6, CAST_TOP), (1, -0.6, CAST_TOP), (0, 1.4, tilt(1.4, CAST_TOP)))


def smooth(pts, k=3):
	"""Catmull-Rom curve through plan points, k steps per span."""
	p = [pts[0]] + list(pts) + [pts[-1]]
	out = []
	for i in range(1, len(p) - 2):
		for j in range(k):
			t = j / k
			out.append(tuple(0.5 * (2 * p[i][a] + (p[i + 1][a] - p[i - 1][a]) * t + (2 * p[i - 1][a] - 5 * p[i][a] + 4 * p[i + 1][a] - p[i + 2][a]) * t * t
									+ (3 * p[i][a] - p[i - 1][a] - 3 * p[i + 1][a] + p[i + 2][a]) * t ** 3) for a in (0, 1)))
	return out + [tuple(pts[-1])]


def cutout(plane, x, y, hw, hl, ang, n, sx, doc=None):
	"""An opening in a plate: a black field flush with the plate inside a thin raised olive rim. n = 4 (box) or more (oval), turned `ang` degrees in plan."""
	ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))

	def ring(grow, off):
		out = []
		for i in range(n):
			a = 2 * math.pi * (i + 0.5) / n
			k = math.sqrt(2) if n == 4 else 1.0
			u, v = (hw * k + grow) * math.cos(a), (hl * k + grow) * math.sin(a)
			q = plane.p(x + u * ca - v * sa, y + u * sa + v * ca, off)
			out.append(R(q[0] * sx, q[1], q[2]))
		return out
	return [part("cutout_dark", "loft_rings", doc, rings=[ring(0.004, -0.006), ring(0.004, 0.0015)], paint="black", edge_wear=False),
			part("cutout_rim", "loft_rings", rings=[ring(0.022, -0.006), ring(0.018, 0.008), ring(0.003, 0.008), ring(0.0, -0.006), ring(0.022, -0.006)], cap0=False, cap1=False, edge_wear=False)]


BULB_TOP = 2.12   # photo A (gun level); photo B's 2.33 is the raised gun: the bulb turns with it


def bulb_ring(y, f, hw=0.60, z0=0.80, z1=BULB_TOP, e=2.5, n=28):
	zc, hz = (z0 + z1) / 2, (z1 - z0) / 2
	out = []
	for i in range(n):
		a = 2 * math.pi * (i + 0.5) / n
		c, s = math.cos(a), math.sin(a)
		fx, fz = f if isinstance(f, tuple) else (f, f)
		out.append(R(hw * fx * math.copysign(abs(c) ** (2 / e), c), y, zc + hz * fz * math.copysign(abs(s) ** (2 / e), s)))
	return out


# ---------------------------------------------------------------------------------------------- hull

FLANK = Plane((1.28, 0.57, 1.90), (2.205, 0.81, ZT + 0.002), (1.28, -2.3, 1.90))
DECK = [(-0.70, 2.21), (-1.35, 2.19), (-2.75, 2.03), (YR + 0.03, 1.62)]   # engine deck side profile (y, z)


def deck_plane(i):
	(y0, z0), (y1, z1) = DECK[i], DECK[i + 1]
	return Plane((0, y0, z0), (1, y0, z0), (0, y1, z1))


def dots_for_skirt():
	"""Hole pattern of the thick skirt: clusters over every bogie half, a row under the plate's top edge (photo A)."""
	yz = []
	for k in range(4):
		yc = 2.28 - 1.49 * k
		for y0 in (yc - 0.42, yc + 0.42):
			for dy in (-0.028, 0.028):   # double column over every wheel
				yz += [(y0 + dy, z) for z in (0.985, 0.905, 0.825, 0.745, 0.640)]
			yz += [(y0 + dy, z) for dy in (-0.105, 0.105) for z in (0.865, 0.785)]
		yz += [(yc + dy, z) for dy in (-0.03, 0.03) for z in (0.865, 0.785)]   # small group between the wheels of a pair
	free = lambda y, z: not (abs(y - 1.535) < 0.24 and abs(z - 0.82) < 0.24)   # the star's field stays clear
	return [R(y, z) for y, z in yz if -3.6 < y < 2.95 and free(y, z)]


def jib(tag, foot, d, h0, prof, th, head, block_z, doc, mirror=True, legs=()):
	"""Plated lifting jib in the vertical plane through `foot` along the plan direction d (outboard and rearward): convex
	plates [(s, h)] (with real openings between them), head pulley, two falls and the hook block."""
	d2 = unit([d[0], d[1], 0])
	nx = [-d2[1], d2[0], 0]
	P = lambda s, h, o=0.0: (foot[0] + d2[0] * s + nx[0] * o, foot[1] + d2[1] * s + nx[1] * o, h0 + h)
	out = []
	inset = (0.0, 0.0085, 0.0075, 0.0065 if len(prof) > 4 else 0.0025, 0.0025)   # the posts stand between boom and base plate, never on top of them; no two faces in one plane
	for i, poly in enumerate(prof):
		out.append(convex("jib_%s_plate" % tag, [P(s, h, o) for s, h in poly for o in (-th / 2 + inset[i], th / 2 - inset[i])], doc if i == 0 else None,
						  mirror=True, bevel=0.008 if i == 0 else None, edge_wear=None if i == 0 else False))
	s, h = head
	out.append(cyl("jib_%s_pulley" % tag, P(s, h, -0.075), P(s, h, 0.075), 0.075, 8, paint="steel_dark", mirror=True))
	bz = block_z
	b = P(s, 0)
	for o in (-0.045, 0.045):
		a = P(s, h, o)   # each end 1.5 cm inside the pulley / the hook block
		out.append(cyl("jib_%s_fall" % tag, (a[0], a[1], a[2] - 0.054), (b[0] + nx[0] * o, b[1] + nx[1] * o, bz + 0.089), 0.009, 4, paint="steel_dark", mirror=True))
	out.append(cyl("jib_%s_block" % tag, (b[0] + nx[0] * -0.05, b[1] + nx[1] * -0.05, bz + 0.04), (b[0] + nx[0] * 0.05, b[1] + nx[1] * 0.05, bz + 0.04),
				   0.07, 8, paint="steel_dark", mirror=True))
	hook = [(b[0], b[1], bz), (b[0], b[1], bz - 0.06), (b[0] + d2[0] * 0.05, b[1] + d2[1] * 0.05, bz - 0.10),
			(b[0] + d2[0] * 0.07, b[1] + d2[1] * 0.07, bz - 0.05)]
	out.append(tube("jib_%s_hook" % tag, hook, 0.016, 4, paint="steel_dark", mirror=True))
	return out


def hull_parts():
	H = []
	# --- body between the units
	H.append(prism("lower_hull", (-XI, XI), [(2.05, 0.60), (1.90, 0.42), (-3.20, 0.42), (-3.62, 0.86), (-3.62, 1.55), (-0.2, 1.75), (2.05, 1.55)],
				   "lower hull between the track units (inner width 2.02 m, " + M + "unit inner faces x 1.01); belly and lower rear plate: " + D.lower()[:-2]))
	rings = []
	for z, hw, fy in ((0.36, 1.00, 2.24), (0.48, 1.16, 2.46), (0.74, 1.235, 2.61), (1.05, 1.252, 2.655), (1.32, 1.252, 2.657)):
		rings.append(plan_clipped(hw, fy, z))
	H.append(part("nose_casting", "loft_rings", M + "one cast body with the crew casting: its front goes on down between the units (cut off at their inner faces), rounded towards the belly", rings=rings))
	dp = [(0.0, y, z + (0.0 if i else 0.03)) for i, (y, z) in enumerate(DECK)]
	pts = [(0.0, DECK[0][0], DECK[0][1])]
	for (y, z), xe in zip(DECK, (1.02, 1.02, 1.00, 0.96)):
		pts += [(0.0, y, z), (xe, y, z)]
	pts += [(1.30, -0.70, 1.88), (1.30, -2.32, 1.88), (1.12, YR + 0.03, 1.50), (1.12, YR + 0.03, 1.47), (1.30, -0.70, 1.25), (1.30, -2.32, 1.25), (0, YR + 0.03, 1.47), (0, -0.70, 1.25), (0, -2.32, 1.25)]
	del dp
	H.append(convex("engine_deck", pts, "first point = the deck right behind the crew casting (hull_roof_z CHECK). Raised engine deck falling to the "
					"tail in three flat folds (" + M + "its outline behind the casting z 2.20 -> 2.07 over y -0.2 .. -2.7)", mirror_points=True, bevel=0.014, roof=True))
	H.append(convex("flank", [(1.28, 0.57, 1.90), (1.22, 2.05, ZT - 0.002), (2.205, 0.81, ZT + 0.002), (2.205, YR + 0.034, ZT + 0.002), (1.28, -2.3, 1.90), (1.12, YR + 0.034, 1.50),
							  (0.90, 0.57, 1.90), (0.90, 2.05, ZT), (0.90, -2.3, 1.90), (0.90, YR + 0.034, 1.50), (0.90, 2.05, 1.27), (1.22, 2.05, 1.27),
							  (2.205, 0.81, 1.27), (2.205, YR + 0.034, 1.27), (0.90, YR + 0.034, 1.27)],
					M + "long flank plates from the casting / deck down over both belts to the skirt top, with the triangular front facet (apex x 1.28 y 0.57 z 1.88, "
					"ridge down to the skirt top at y 0.81) and the fold down to the tail", mirror=True, bevel=0.012))
	# --- track units
	# no two visible faces of the unit overlap in one plane (they would bake black): the front block butts against the inside of
	# the side panel, the top plate lies 4 mm below the panel's top edge, the flank's foot just inside the panel
	H.append(prism("unit_front", (XI, 2.1755), [(YFT, ZT), (YFB, ZFB), (3.69, 0.945), (3.50, 1.12), (3.40, 1.27), (3.40, ZT)],
				   M + "flat front plate of the track unit, 1.25 m wide, leaning: its lower edge (y 3.75, z 0.97) stands 0.21 m ahead of the top edge", mirror=True, bevel=0.014))
	H.append(prism("unit_top", (XI + 0.0015, 2.185), [(3.405, ZT - 0.004), (YR + 0.02, ZT - 0.004), (YR + 0.02, 1.265), (3.405, 1.265)], M + "flat top plate of the unit, z 1.32", mirror=True))
	H.append(prism("unit_side", (2.175, XP), [(YFT, ZT), (YFB, ZFB), (3.0, ZSB), (-3.62, ZSB), (YR, 0.68), (YR, ZT)],
				   M + "side panel: the lower front edge runs down and back from the front plate to the skirt corner (y 3.0, z 0.55)", mirror=True, bevel=0.010))
	sk = [(3.17, 1.06), (3.325, 0.745), (2.995, 0.56), (-3.60, 0.56), (-3.73, 0.69), (-3.73, 1.06)]
	H.append(convex("skirt_plate", [(XO, y, z) for y, z in sk] + [(XP - 0.01, y, z) for y, z in sk] + [(XP + 0.001, 3.10, 1.30), (XP + 0.001, -3.73, 1.30), (XP - 0.01, 3.10, 1.30), (XP - 0.01, -3.73, 1.30)],
					M + "thick full-length skirt plate, 2.5 cm proud of the side panel below z 1.06 and running out to it at the top (no step line on the photos), with its slanting front end", mirror=True, bevel=0.012))
	for sx in (1, -1):
		H.append(part("skirt_holes", "dots", M + "clusters of drilled holes in the thick skirt" if sx > 0 else None, x=r4(sx * XO), size=0.030, yz=dots_for_skirt(), paint="grille", edge_wear=False))
	H.append(obox("skirt_bolt", (XP + 0.007, 2.70, 1.22), (0.030, 0.045, 0.045), (0, -5.9, 0), mirror=True, repeat={"count": 6, "step": [0, -1.20, 0]}))
	H.append(prism("inner_skirt", (XI + 0.003, 1.065), [(3.45, 1.28), (YFB - 0.03, ZFB), (3.0, ZSB), (2.10, ZSB), (1.85, 0.80), (1.85, 1.28)],
				   M + "short inner skirt at the front of each unit, cut off where the nose closes the gap", mirror=True, bevel=0.008, edge_wear=False))
	H.append(prism("inner_skirt_plate", (0.988, XI + 0.004), [(3.17, 1.05), (3.31, 0.745), (2.99, 0.56), (2.36, 0.56), (2.20, 1.05)], M + "its thick plate", mirror=True, edge_wear=False))
	H.append(prism("unit_rear", (0.995, 2.175), [(YR + 0.01, ZT - 0.02), (YR + 0.01, 0.86), (YR + 0.05, 0.86), (YR + 0.05, ZT - 0.02)], D + "plate closing the unit's tail above the belts", mirror=True, edge_wear=False))
	H.append(prism("unit_rear_cheek", (0.991, 1.05), [(YR + 0.03, ZT - 0.03), (YR + 0.03, 0.86), (-3.52, 0.62), (-3.45, 0.62), (-3.45, ZT - 0.03)], D + "inner cheek closing the unit against the hull's tail", mirror=True, edge_wear=False))
	H.append(prism("mud_flap", (1.12, 2.15), [(YR + 0.012, 0.90), (YR + 0.012, 0.70), (YR + 0.03, 0.70), (YR + 0.03, 0.90)], D + "rubber mud flap", mirror=True, paint="rubber", edge_wear=False))
	# seam where the outer half of the unit bolts on (x 1.63): a strip with lugs on the front plate and the tail
	fp = lambda x, t, off: (x, YFT + (YFB - YFT) * t + 0.857 * off, ZT + (ZFB - ZT) * t + 0.515 * off)
	fr = (-59.0, 0, 0)     # box z axis along the front plate's normal
	H.append(obox("unit_seam", fp(1.63, 0.5, 0.004), (0.022, 0.36, 0.016), fr, "seam between the unit's inner and outer half", mirror=True, paint=OD))
	# tow bracket: two triangular gussets, pin and shackle
	for x in (1.52, 1.72):
		H.append(convex("tow_gusset", [fp(x + dx, t, o) for dx in (-0.018, 0.018) for t, o in ((0.18, -0.01), (0.86, -0.01), (0.42, 0.13), (0.62, 0.13))],
						M + "towing bracket in the middle of each front plate: triangular gussets and pin" if x < 1.6 else None, mirror=True, edge_wear=False))
	a = fp(1.48, 0.50, 0.095)
	H.append(cyl("tow_pin", a, (1.76, a[1], a[2]), 0.034, 8, paint="steel_dark", mirror=True))
	# lamps in wire guards
	for i, x, side in ((0, 1.50, 1), (0, 1.50, -1), (1, 1.14, 1), (1, 1.76, -1)):   # the right unit's second hoop sits inboard (photo A)
		x *= side
		# feet 2 cm deep in the unit top (every rod end overlaps its support by >= 1 cm)
		hoop = [(x - 0.105, 3.38, 1.294), (x - 0.105, 3.38, 1.55), (x - 0.055, 3.38, 1.665), (x + 0.055, 3.38, 1.665), (x + 0.105, 3.38, 1.55), (x + 0.105, 3.38, 1.294)]
		H.append(tube("lamp_guard", hoop, 0.016, 4, M + "lamps under wire hoops on the unit fronts, two a side" if not i else None, paint=OD))
		H.append(tube("lamp_guard_stay", [(x, 3.384, 1.674), (x, 3.22, 1.294)], 0.012, 3, paint=OD))
		H.append(cyl("lamp_post", (x, 3.34, 1.294), (x, 3.34, 1.45), 0.028, 5))
		if i == 0:
			H.append(lathe("headlamp", (x, 3.27, 1.49), (0, 1, 0), [(0.05, 0.0), (0.088, 0.075), (0.088, 0.125), (0.0, 0.14)], 10, paints=["base", "base", "glass"], cap0="base"))
			H.append(lathe("marker_lamp", (x, 3.31, 1.605), (0, 1, 0), [(0.03, 0.0), (0.034, 0.06), (0.0, 0.065)], 5, paint=OD))
		else:
			H.append(obox("dark_fitting", (x, 3.335, 1.485), (0.095, 0.11, 0.135), paint="steel_dark", standoff="stands on its post (lamp_post, a cyl), 3 cm deep on it", doc=M + "a darker, squarer fitting in the second hoop, not a second lamp" if side > 0 else None))
			H.append(lathe("dark_fitting_cap", (x, 3.335, 1.545), (0, 0, 1), [(0.036, 0.0), (0.036, 0.045), (0.0, 0.055)], 6, paint="steel_dark"))
	H.append(obox("unit_top_cleat", (1.94, 3.44, ZT + 0.018), (0.075, 0.09, 0.044), mirror=True, repeat={"count": 3, "step": [0.115, 0, 0]}, paint=OD))
	H.append(obox("unit_top_cleat_inner", (1.09, 2.95, ZT + 0.018), (0.075, 0.09, 0.044), mirror=True, paint=OD))
	H.append(obox("unit_top_hatch", (1.80, 2.80, ZT + 0.003), (0.46, 0.62, 0.032), mirror=True, bevel=0.005, doc=D + "access plate over the idlers"))   # 9 mm deep in the unit top
	H.append(obox("unit_top_hatch_bolt", (1.63, 3.04, ZT + 0.022), (0.03, 0.03, 0.014), mirror=True, repeat={"count": 2, "step": [0.34, 0, 0]}, paint=OD))
	H.append(cyl("staff_tube", (2.13, 2.30, ZT + 0.045), (2.13, 1.35, ZT + 0.045), 0.040, 8, M + "tube stowed along the skirt top below the front facet", mirror=True))
	H.append(obox("staff_clamp", (2.13, 2.20, ZT + 0.032), (0.11, 0.05, 0.104), mirror=True, repeat={"count": 2, "step": [0, -0.72, 0]}, paint=OD))
	# --- lifting jibs, swung outboard (they handle the outer belts)
	fd = (0.10, -1.45)
	H += jib("front", (1.35, 2.95), fd, ZT, [
		[(0.02, 0.17), (0.02, 0.27), (1.30, 0.74), (1.47, 0.71), (1.45, 0.60), (0.80, 0.38)], [(0.02, -0.02), (0.02, 0.24), (0.14, 0.28), (0.14, -0.02)],
		[(0.52, -0.02), (0.66, 0.36), (0.84, 0.42), (0.70, -0.02)], [(-0.04, -0.01), (-0.04, 0.07), (0.78, 0.07), (0.78, -0.01)]], 0.060, (1.42, 0.665), 1.60,
		M + "front lifting jib on the unit top behind the lamps, lying fore and aft with its head to the rear, z 2.0. Placed by eye: it fits the near side in both photos; each photo shows a jib on its near side only, so the fore-and-aft pose on both sides is a choice (it follows the chosen illustration)")
	slope = lambda s: FLANK.z(1.27 + s * 0.8 / math.hypot(0.8, 0.5), -2.0) - 1.89
	H += jib("rear", (1.27, -2.35), (0.80, -0.50), 1.89, [
		[(0.0, 0.15), (0.0, 0.24), (0.80, 0.63), (0.92, 0.61), (0.92, 0.50), (0.62, 0.27)], [(0.0, 0.05), (0.0, 0.20), (0.13, 0.26), (0.13, 0.05)],
		[(0.33, 0.05), (0.33, 0.34), (0.42, 0.38), (0.42, 0.05)], [(0.54, 0.05), (0.54, 0.30), (0.66, 0.32), (0.66, slope(0.66) - 0.05), (0.54, slope(0.54) - 0.05)],
		[(-0.05, 0.08), (0.60, 0.08), (0.60, slope(0.60) - 0.05), (-0.05, slope(-0.05) - 0.05)]], 0.060, (0.87, 0.555), 1.78,
		M + "taller rear crane: plated boom with two openings, outboard over the flank, head z 2.5, hook block hanging (placed by eye from both photos)")
	H.append(obox("jib_front_foot", (1.377, 2.55, ZT + 0.012), (0.20, 0.90, 0.03), (0, 0, math.degrees(math.atan2(-fd[0], fd[1])) - 180), mirror=True, paint=OD))
	# --- hinge rail along the top of the flank
	H.append(cyl("flank_rail", (1.30, 0.22, 1.955), (1.30, -2.12, 1.955), 0.026, 6, M + "rail through three lug brackets along the top of the flank", mirror=True, paint="steel_dark"))
	for y in (0.12, -0.98, -2.05):
		p0, p1 = FLANK.p(1.52, y, -0.01), (1.25, y, 1.86)
		H.append(convex("flank_lug", [(p1[0], y + s, p1[2]) for s in (-0.10, 0.10)] + [(p0[0], y + s, p0[2]) for s in (-0.05, 0.05)] +
						[(1.265, y + s, 2.005) for s in (-0.09, 0.09)] + [(1.335, y + s, 2.005) for s in (-0.09, 0.09)], mirror=True, edge_wear=False))
	# --- stowage on the flanks (tools both sides, a bin on the right, a rolled net on the left)
	along = (0, 1)
	for sx in (1, -1):
		H += cutout(FLANK, 1.74, 0.30, 0.065, 0.165, -24, 8, sx, M + "openings in the flank plate: dark cut-outs with a thin rim, the front one oval" if sx > 0 else None)
		H += cutout(FLANK, 1.66, -0.33, 0.075, 0.095, -18, 4, sx)
	H.append(FLANK.box("flank_bin", 1.90, -1.28, (0.40, 1.42, 0.20), along, 0.010, M + "stowage bin on the right flank (dark side wall in photo B)", bevel=0.010, ew=True))
	H.append(FLANK.box("flank_bin_lid", 1.90, -1.28, (0.42, 1.44, 0.022), along, -0.186, bevel=0.005, ew=True))
	H.append(FLANK.box("flank_bin_strap", 1.90, -0.90, (0.424, 0.04, 0.012), along, -0.206, paint=OD, repeat={"count": 2, "step": [0, -0.76, 0]}))
	# left flank tools
	L = []
	L.append(FLANK.box("axe_handle", 1.98, -0.55, (0.035, 0.78, 0.035), along, 0.003, M + "pioneer tools strapped along the left flank", paint="wood"))
	L.append(FLANK.box("axe_head", 1.98, -0.96, (0.15, 0.10, 0.042), along, 0.003, paint="steel_dark"))
	L.append(FLANK.box("crowbar", 1.80, -1.10, (0.032, 1.05, 0.03), along, 0.003, paint="steel_dark"))
	L.append(FLANK.box("shovel_handle", 1.90, -1.62, (0.035, 0.72, 0.035), along, 0.003, paint="wood"))
	L.append(FLANK.box("shovel_blade", 1.90, -2.10, (0.20, 0.28, 0.028), along, 0.003, paint="steel_dark"))
	for x, y in ((1.98, -0.35), (1.98, -0.78), (1.80, -0.75), (1.80, -1.45), (1.90, -1.38), (1.90, -1.86)):
		L.append(FLANK.box("tool_clamp", x, y, (0.085, 0.04, 0.050), along, 0.003, paint=OD))
	L.append(FLANK.box("flank_locker", 2.02, -2.95, (0.30, 0.62, 0.15), along, 0.010, M + "low locker at the tail of the left flank", bevel=0.008, ew=True))
	L.append(FLANK.box("flank_locker_hasp", 2.02, -2.95, (0.06, 0.05, 0.012), along, -0.139, paint=OD))
	H += [mirror_part(p) for p in L]
	p = [FLANK.p(1.66, y, 0.055) for y in (-1.15, -1.28, -2.22, -2.35)]
	H.append(mirror_part(part("net_roll", "lathe", M + "rolled camouflage net on the upper left flank", p0=R(1.62, -1.72, FLANK.p(1.62, -1.72, 0.062)[2]), dir=[0, -1, 0], segs=10,
							  profile=[R(0.05, 0.0), R(0.078, 0.02), R(0.070, 0.18), R(0.082, 0.30), R(0.078, 0.44), R(0.05, 0.46)], paint="british_green", cap0="british_green", cap1="british_green", edge_wear=False)))
	del p
	for y in (-1.82, -2.06):
		H.append(mirror_part(FLANK.box("net_strap", 1.62, y, (0.185, 0.035, 0.150), along, 0.012, paint=OD, standoff="strap looped round the rolled net (lathe), its feet on the flank")))
	# right rear flank: tow cable loop, spare links
	H.append(FLANK.box("spare_link", 2.03, -2.76, (0.36, 0.13, 0.045), along, 0.004, D + "spare track links on the right tail flank, behind the crane", paint="track_steel", repeat={"count": 3, "step": [0, -0.165, 0]}))
	H.append(FLANK.box("spare_link_bar", 2.03, -2.925, (0.05, 0.46, 0.022), along, -0.036, paint=OD))
	path = smooth([(1.575, 0.42), (1.565, 0.12), (1.515, -0.36), (1.565, -0.98), (1.620, -1.50), (1.575, -2.05), (1.600, -2.20)], 3)
	H.append(tube("tow_cable", [FLANK.p(x, y, 0.012) for x, y in path], 0.022, 7, D + "tow cable laid along the right flank in a smooth curve, an eye at each end lying on the plate", paint="steel_dark"))
	for (x0, y0), (x1, y1) in ((path[1], path[0]), (path[-2], path[-1])):
		k = 0.055 / math.hypot(x1 - x0, y1 - y0)
		ex, ey = x1 + (x1 - x0) * k, y1 + (y1 - y0) * k
		H.append(tube("tow_cable_eye", [FLANK.p(ex + 0.050 * math.cos(math.pi * i / 5), ey + 0.062 * math.sin(math.pi * i / 5), 0.008) for i in range(10)], 0.016, 5, closed=True, paint="steel_dark"))
	for i in (4, 13):
		(x0, y0), (x1, y1) = path[i - 1], path[i + 1]
		H.append(FLANK.box("cable_clamp", path[i][0], path[i][1], (0.11, 0.05, 0.046), (x1 - x0, y1 - y0), 0.006, paint=OD))
	# --- engine deck
	P1, P2, P3 = deck_plane(0), deck_plane(1), deck_plane(2)
	H.append(P2.box("deck_grille", 0.62, -2.05, (0.66, 1.16, 0.010), along, 0.004, D + "air grilles either side of the flat centre strip", mirror=True, paint="black"))
	for i in range(7):
		H.append(P2.box("deck_grille_slat", 0.62, -1.52 - i * 0.176, (0.66, 0.055, 0.026), along, 0.004, mirror=True))
	for x in (0.275, 0.965):
		H.append(P2.box("deck_grille_frame", x, -2.05, (0.045, 1.24, 0.036), along, 0.004, mirror=True))
	for y in (-1.455, -2.645):
		H.append(P2.box("deck_grille_frame_end", 0.62, y, (0.728, 0.045, 0.031), along, 0.004, mirror=True))
	H.append(P3.box("tail_hatch", 0.50, -3.22, (0.78, 0.66, 0.026), along, 0.004, D + "engine access doors on the falling tail plate", mirror=True, bevel=0.006, ew=True))
	H.append(P3.box("tail_hatch_hinge", 0.50, -2.90, (0.16, 0.06, 0.045), along, 0.003, mirror=True, paint=OD))
	H.append(P3.box("tail_hatch_handle", 0.50, -3.46, (0.18, 0.035, 0.050), along, 0.003, mirror=True, paint=OD))
	H.append(P1.box("deck_plate", 0.0, -1.10, (0.90, 0.38, 0.018), along, 0.004, D + "access plate behind the casting", bevel=0.004))
	for x, y, pl in ((0.92, -1.26, P1), (0.92, -2.84, P3)):
		H.append(pl.box("deck_lifting_eye", x - 0.02, y, (0.035, 0.11, 0.10), along, 0.012, mirror=True))
	# --- tail (nothing of it is visible on a photo)
	yr = -3.62
	H.append(obox("rear_door", (0.0, yr - 0.018, 1.24), (0.74, 0.044, 0.46), doc=D + "engine door in the rear plate", bevel=0.008, ew=True))
	H.append(obox("rear_door_hinge", (-0.41, yr - 0.020, 1.38), (0.10, 0.05, 0.06), repeat={"count": 2, "step": [0, 0, -0.28]}, paint=OD))
	H.append(obox("rear_door_handle", (0.28, yr - 0.055, 1.24), (0.045, 0.030, 0.16), paint=OD))
	H.append(lathe("exhaust_pipe", (0.63, yr + 0.02, 1.33), (0, -1, 0), [(0.115, 0.0), (0.115, 0.045), (0.080, 0.050), (0.080, 0.17), (0.060, 0.17), (0.0, 0.11)], 10, D + "two exhausts on round flanges, out of the rear plate under the overhanging deck edge", mirror=True,
				   paints=[OD, OD, "exhaust_rust", "exhaust_rust", "grille"]))
	H.append(obox("tow_pintle", (0.0, yr - 0.050, 0.955), (0.24, 0.12, 0.13), doc=D + "towing pintle and eyes", bevel=0.010, ew=True))
	H.append(cyl("tow_pintle_jaw", (0.0, yr - 0.10, 0.905), (0.0, yr - 0.10, 1.03), 0.055, 8, paint="steel_dark"))
	for x in (0.55, 0.63):
		H.append(obox("rear_tow_eye", (x, yr - 0.045, 1.02), (0.030, 0.12, 0.15), mirror=True))
	H.append(cyl("rear_tow_eye_pin", (0.52, yr - 0.07, 1.02), (0.66, yr - 0.07, 1.02), 0.022, 6, mirror=True, paint="steel_dark"))
	H.append(obox("phone_box", (-1.67, YR - 0.021, 1.08), (0.20, 0.070, 0.26), doc=D + "infantry telephone box", bevel=0.008, ew=True))
	H.append(obox("tail_lamp", (1.93, YR - 0.028, 1.20), (0.15, 0.09, 0.10), mirror=True, paint=OD))
	H.append(obox("tail_lamp_lens", (1.93, YR - 0.076, 1.20), (0.10, 0.012, 0.055), mirror=True, paint="marking_red"))
	H.append(obox("tail_unit_eye", (1.30, YR - 0.025, 1.12), (0.035, 0.10, 0.14), mirror=True))
	H.append(obox("tail_unit_eye", (1.40, YR - 0.025, 1.12), (0.035, 0.10, 0.14), mirror=True))
	H.append(cyl("tail_unit_eye_pin", (1.26, YR - 0.045, 1.12), (1.44, YR - 0.045, 1.12), 0.022, 6, mirror=True, paint="steel_dark"))
	# lugs low on the nose casting
	for x in (0.17, 0.27):
		H.append(convex("nose_lug", [(x + dx, y, z) for dx in (-0.018, 0.018) for y, z in ((2.56, 0.84), (2.56, 0.64), (2.80, 0.70), (2.80, 0.80))],
						M + "towing lugs low on the nose casting" if x < 0.2 else None, mirror=True, edge_wear=False))
	H.append(cyl("nose_lug_pin", (0.12, 2.76, 0.75), (0.32, 2.76, 0.75), 0.024, 6, mirror=True, paint="steel_dark"))
	return H


def mirror_part(p):
	"""The part mirrored across x = 0 (one-sided stowage)."""
	q = json.loads(json.dumps(p))
	t = q["type"]
	if t == "obox":
		q["c"][0] = r4(-q["c"][0])
		if q.get("rot"):
			q["rot"] = R(q["rot"][0], -q["rot"][1], -q["rot"][2])
	elif t == "lathe":
		q["p0"][0] = r4(-q["p0"][0])
		q["dir"][0] = r4(-q["dir"][0])
	else:
		raise ValueError(t)
	return q


# ---------------------------------------------------------------------------------------------- superstructure

ROOF_Y = 1.45


def turret_parts():
	T = []
	rings = [[R(x, y, tilt(y, zz)) for x, y, zz in plan(hw, fy, z, yr=cast_rear(z), rr=0.32, e=CAST_E, n=8)] for z, hw, fy in CAST]
	T.append(part("shell", "loft_rings", M + "one-piece crew casting: full round front, shoulders rolling into a flat roof rising from z 2.14 at the front to 2.26, rear end y about -0.8 behind the "
				  "commander's cupola (the side end measured about -0.15 .. -0.5, uncertain)", rings=rings, points=[[0.0, 0.0, CAST_TOP]], _points="only read by the turret_height CHECK"))
	T.append(part("mantlet_bulb", "loft_rings", M + "tall rounded mantlet bulb, 1.2 m wide, z 0.80 .. 2.12 (photo A, gun level): the casting's roof runs on from its top edge, slightly rising to the driver's cupola; front 0.8 m behind the "
				  "unit fronts. Its middle is a flat 0.70 x 0.77 m seat face with a shallow dome round it (game design: every garage gun seats on it)",
				  rings=[bulb_ring(1.80, (0.88, 1.0)), bulb_ring(2.10, (0.96, 1.0)), bulb_ring(2.46, 1.0), bulb_ring(2.66, 0.98), bulb_ring(2.80, (0.93, 0.94)), bulb_ring(2.89, (0.84, 0.855)), bulb_ring(2.945, (0.72, 0.73)), bulb_ring(FACE_Y, (0.58, 0.58))]))
	T.append(part("bulb_seam", "loft_rings", M + "raised joint line where the bulb leaves the casting", edge_wear=False, cap0=False, cap1=False,
				  rings=[bulb_ring(2.56, 0.985), bulb_ring(2.59, 1.02), bulb_ring(2.635, 0.975)]))
	T.append(lathe("gun_aperture", (0, FACE_Y - 0.03, GUN_Z), (0, 1, 0), [(0.235, 0.0), (0.235, 0.036), (0.215, 0.053), (0.0, 0.053)], 16, "plain shallow boss round the gun root, no dark gap (photo A)"))
	T.append(lathe("bulb_sight", (0.30, 2.852, 1.877), (0, 1, 0.35), [(0.052, 0.0), (0.052, 0.085), (0.034, 0.090)], 10, M + "sight opening in the bulb beside the gun (photo B), its rim standing a little out of the casting", paints=["base", "base"], cap0="base", cap1="black"))
	T.append(obox("bulb_lifting_eye", (0.26, 2.44, 2.114), (0.035, 0.13, 0.10), mirror=True))
	# --- driver's cupola, left front, lid open
	dx, dy = -0.74, 1.38
	T.append(lathe("driver_cupola", (dx, dy, 2.18), (0, 0, 1), [(0.485, -0.27), (0.475, -0.02), (0.455, 0.03), (0.42, 0.06), (0.42, 0.10), (0.375, 0.115), (0.365, 0.175), (0.30, 0.195), (0.27, 0.185), (0.26, -0.03), (0.0, -0.03)], 18,
				   M + "driver's cupola on the left: flared cast base, stepped ring z 2.37, lid open; its foot runs down into the casting's shoulder all round", paints=["base"] * 8 + [OD, OD], cap0="base"))
	T.append(cyl("driver_hatch_dark", (dx, dy, 2.14), (dx, dy, 2.20), 0.264, 18, "dark inside of the open hatch: a closed disc, no open sheet in a marking colour", paint="black"))
	for a in (-62, -20, 22, 64):
		s, c = math.sin(math.radians(a)), math.cos(math.radians(a))
		T.append(obox("driver_periscope", (dx + s * 0.375, dy + c * 0.375, 2.325), (0.15, 0.055, 0.055), (0, 0, -a), paint="glass"))
	op, h = math.radians(124), unit([-0.10, -0.99, 0])            # opened 124 deg about a hinge at the rear
	n = [h[0] * math.sin(op), h[1] * math.sin(op), math.cos(op)]   # the lid's outer face
	hg = [dx + h[0] * 0.33, dy + h[1] * 0.33, 2.365]
	lc = [hg[0] - h[0] * math.cos(op) * 0.30, hg[1] - h[1] * math.cos(op) * 0.30, hg[2] + math.sin(op) * 0.30]
	T.append(lathe("driver_lid", add(lc, n, -0.022), n, [(0.27, 0.0), (0.285, 0.030), (0.23, 0.048), (0.0, 0.062)], 16, M + "round lid standing open behind the opening", cap0=OD))
	ax = [-h[1], h[0], 0.0]
	T.append(obox("driver_lid_pad", add(lc, n, -0.034), (0.30, 0.10, 0.028), euler(ax, cross(n, ax), n), paint="grille", standoff="padding on the open lid's inner face, held by the lid (lathe)"))
	T.append(obox("driver_lid_hinge", (hg[0], hg[1] + 0.01, hg[2] - 0.035), (0.20, 0.07, 0.10), (0, 0, math.degrees(math.atan2(ax[1], ax[0]))), paint=OD))
	# --- commander's cupola behind it on the right, .50 on its ring
	cx, cy = 0.73, -0.33
	T.append(lathe("commander_cupola", (cx, cy, 2.24), (0, 0, 1), [(0.472, -0.36), (0.470, -0.10), (0.458, -0.04), (0.43, 0.005), (0.385, 0.02), (0.37, 0.13), (0.32, 0.155), (0.29, 0.235), (0.19, 0.325), (0.0, 0.36)], 18,
				   M + "commander's cupola on the right, behind the driver's (photo A and B: y about -0.35); body z 2.39 (published), high domed lid to z 2.60 (photo A). Its foot is a cast collar running down into the casting's shoulder all round", cap0="base"))
	for k in range(6):
		a = 60 * k + 30
		s, c = math.sin(math.radians(a)), math.cos(math.radians(a))
		T.append(obox("cupola_block", (cx + s * 0.374, cy + c * 0.374, 2.320), (0.16, 0.040, 0.062), (0, 0, -a), paint="glass"))
	T.append(tube("cupola_lid_handle", [(cx - 0.07, cy, 2.57), (cx - 0.07, cy, 2.635), (cx + 0.07, cy, 2.635), (cx + 0.07, cy, 2.57)], 0.012, 4, paint="steel_dark"))
	rr, rz = 0.57, 2.525
	T.append(tube("mg_ring", [(cx + rr * math.cos(2 * math.pi * k / 18), cy + rr * math.sin(2 * math.pi * k / 18), rz) for k in range(18)], 0.024, 5, M + "gun ring standing on posts round the cupola (r 0.57 "
				  "at x 0.73 y -0.33 matches its outline in both photos)", closed=True, paint=OD))
	for deg, rb, zb in ((-22, 0.440, 2.15), (45, 0.51, None), (110, 0.57, None), (180, 0.57, None), (238, 0.440, 2.17), (292, 0.440, 2.17)):   # three stand on the roof, three on the cupola's collar
		a = math.radians(deg)
		xb, yb = cx + rb * math.cos(a), cy + rb * math.sin(a)
		T.append(cyl("mg_ring_post", (xb, yb, zb or cast_z(xb, yb) - 0.04), (cx + rr * math.cos(a), cy + rr * math.sin(a), rz), 0.019, 5, paint=OD))
	# the .50 parked on the right side of the ring (both photos), muzzle forward, top z 2.84
	a = math.radians(-22)
	cx, gy = cx + rr * math.cos(a), cy + rr * math.sin(a)
	T.append(cyl("mg_pintle", (cx, gy, rz - 0.03), (cx, gy, 2.70), 0.030, 6, M + "machine gun on the right side of the ring, muzzle forward", paint=OD))
	T.append(obox("mg_cradle", (cx, gy, 2.703), (0.11, 0.20, 0.050), paint=OD, standoff="cradle on the pintle (cyl) of the gun ring"))
	T.append(obox("mg_receiver", (cx, gy - 0.10, 2.765), (0.085, 0.50, 0.110), paint="steel_dark", bevel=0.008, held_by="mg_cradle"))
	T.append(cyl("mg_jacket", (cx, gy + 0.12, 2.775), (cx, gy + 0.44, 2.775), 0.034, 8, paint="steel_dark"))
	T.append(cyl("mg_barrel", (cx, gy + 0.40, 2.775), (cx, gy + 1.02, 2.775), 0.020, 6, paint="steel_dark"))
	T.append(obox("mg_sight", (cx, gy - 0.10, 2.823), (0.03, 0.05, 0.036), paint="steel_dark"))
	T.append(obox("mg_ammo_box", (cx - 0.113, gy - 0.02, 2.755), (0.165, 0.26, 0.17), paint=OD, bevel=0.006, standoff="ammunition box hung on the receiver's left side (1.2 cm into it)"))
	T.append(obox("mg_grips", (cx, gy - 0.36, 2.755), (0.16, 0.06, 0.035), paint="steel_dark", held_by="mg_receiver"))
	# --- roof
	T.append(ROOF.box("gunner_periscope", 0.50, 1.36, (0.24, 0.20, 0.13), sink=0.012, doc=M + "large periscope box on the right roof front", bevel=0.010, ew=True))
	T.append(obox("gunner_periscope_glass", (0.50, 1.462, ROOF.z(0.50, 1.46) + 0.066), (0.17, 0.012, 0.060), ROOF.rot(), paint="glass"))
	T.append(lathe("roof_vent", ROOF.p(0.0, 0.50, -0.01), ROOF.n, [(0.20, 0.0), (0.20, 0.035), (0.155, 0.075), (0.0, 0.085)], 12, D + "ventilator"))
	T.append(lathe("loader_hatch", ROOF.p(-0.42, -0.20, -0.01), ROOF.n, [(0.31, 0.0), (0.31, 0.028), (0.275, 0.045), (0.0, 0.050)], 16, D + "loader's hatch on the left rear of the roof"))
	T.append(ROOF.box("loader_hatch_hinge", -0.42, -0.495, (0.22, 0.09, 0.050), sink=0.012, paint=OD))
	T.append(tube("loader_hatch_handle", [ROOF.p(-0.50, -0.05, 0.015), ROOF.p(-0.50, -0.05, 0.075), ROOF.p(-0.34, -0.05, 0.075), ROOF.p(-0.34, -0.05, 0.015)], 0.011, 4, paint="steel_dark"))
	T.append(ROOF.box("roof_periscope", -0.08, 1.05, (0.17, 0.12, 0.085), sink=0.010, paint=OD, doc=D + "loader's periscope"))
	T.append(cyl("antenna_base", (-0.92, -0.20, cast_z(-0.92, -0.20) - 0.03), (-0.92, -0.20, 2.31), 0.045, 6, M + "short antenna at the left rear of the casting", paint=OD))
	T.append(cyl("antenna", (-0.92, -0.20, 2.28), (-0.92, -0.20, 2.62), 0.013, 5, paint="steel_dark"))
	for x, y in ((1.10, 0.62), (-0.60, -0.66)):
		z = cast_z(x, y) - 0.05
		T.append(convex("casting_lifting_eye", [(x + a, y + b, z + c) for a in (-0.02, 0.02) for b, c in ((-0.09, 0.0), (0.09, 0.0), (-0.045, 0.15), (0.045, 0.15))], mirror=y > 0, edge_wear=False))
	return T


# ---------------------------------------------------------------------------------------------- gun

def gun():
	prof = [(2.90, 0.152), (6.52, 0.106), (6.52, 0.134), (6.61, 0.138), (6.63, 0.150), (6.74, 0.186), (7.08, 0.190), (7.27, 0.158), (TIP_Y - 0.012, 0.128), (TIP_Y, 0.116)]
	return {"segs": 16, "_doc": M + "long plain tube straight out of the bulb and the thick bulbous muzzle piece with side openings (0.8 m long). Tube and muzzle piece about "
			"12-15 % over the measured thickness: read at the game camera (MODEL_GUIDE rule 3)",
			"profile": [R(*p) for p in prof], "paints": ["base"] * 9,
			"bore": {"_doc": M + "clear round hole in the olive front face, 0.3 of the muzzle piece's diameter, black inside", "r": 0.058, "depth": 0.12},
			"parts": [
				lathe("root_collar", (0, 2.92, GUN_Z), (0, 1, 0), [(0.185, 0.0), (0.185, 0.082), (0.165, 0.100), (0.130, 0.103)], 16, doc="collar round the tube: its front edge closes onto the tube, its rear end lies 5.5 cm inside the bulb"),
				obox("muzzle_port", (0.180, 6.92, GUN_Z), (0.030, 0.26, 0.14), paint="black", mirror=True, doc="side opening of the muzzle piece"),
				obox("muzzle_port_lip", (0.178, 6.775, GUN_Z), (0.044, 0.035, 0.19), mirror=True)]}


# ---------------------------------------------------------------------------------------------- running gear

def running_gear():
	ys = []
	for k in range(4):
		c = 2.28 - 1.49 * k
		ys += [r4(c + 0.42), r4(c - 0.42)]
	r, z = 0.24, 0.325
	return {
		"_doc": M + "eight small wheel stations a side in four pairs (0.84 m in a pair, 0.65 m between pairs), y 2.70 .. -2.61, nearly in full view under the skirt; two belts "
				"0.49 m wide side by side with a 9 cm gap. Idler / sprocket centres and all inner faces: estimates",
		"track": {"belts": BELTS, "thickness": 0.065, "link_pitch": 0.162, "arc_deg": 24, "x": [BELTS[0][0], BELTS[1][1]],
				  "grouser": {"front_y": 2.45, "rear_y": -2.45, "w": 0.055, "h": 0.030, "rise": 0.075, "in": 0.018, "out": 0.90},
				  "end_connector": {"len": 0.075, "w": 0.045, "out": 0.012, "below": 0.004, "above": 0.018}},
		"road_wheels": {"r": r, "z": z, "y": ys, "rows": [
			{"_doc": "outer row, dished disc outboard", "x_out": 2.125, "face": 1, "segs": 14, "profile": [[0.075, -0.018], [0.145, 0.036], [0.190, 0.0], [r, 0.012], [r, 0.40]],
			 "paints": ["base", "base", "rubber_light", "rubber"], "cap_out": OD, "hub_bolts": {"n": 5, "rc": 0.112, "r": 0.013, "x": 2.1165}},
			{"_doc": "inner row, dished disc inboard: only the front pair is ever visible", "x_out": 1.135, "face": -1, "segs": 12, "stations": [0, 1],
			 "profile": [[0.085, -0.01], [0.145, 0.036], [0.190, 0.0], [r, 0.012], [r, 0.40]], "paints": ["base", "base", "rubber_light", "rubber"], "cap_out": OD},
			{"_doc": "inner row behind the hull side: treads only", "x_out": 1.135, "face": -1, "segs": 8, "stations": [2, 3, 4, 5, 6, 7], "profile": [[r, 0.0], [r, 0.40]], "paints": ["rubber"]}]},
		"bogie": {"_doc": M + "per pair: flat bracket under the skirt edge, curved arms between the wheels", "parts": [
			{"c": [2.13, 0.0, 0.225], "size": [0.24, 0.30, 0.022]},
			{"c": [2.05, 0.0, 0.31], "size": [0.10, 0.34, 0.16]},
			{"c": [2.10, 0.155, 0.10], "size": [0.05, 0.27, 0.075], "rot": [-38, 0, 0]},
			{"c": [2.10, -0.155, 0.10], "size": [0.05, 0.27, 0.075], "rot": [38, 0, 0]},
			{"c": [2.10, 0.0, 0.165], "size": [0.055, 0.17, 0.10], "paint": OD},
			{"c": [1.16, 0.0, 0.2125], "size": [0.12, 0.30, 0.022], "pairs": [0]},   # 1.1 cm deep on the two arms below it
			{"c": [1.15, 0.155, 0.10], "size": [0.05, 0.27, 0.075], "rot": [-38, 0, 0], "pairs": [0]},
			{"c": [1.15, -0.155, 0.10], "size": [0.05, 0.27, 0.075], "rot": [38, 0, 0], "pairs": [0]}]},
		"return_rollers": {"yz": [], "r": 0.1},
		"idler": {"y": 3.08, "z": 0.80, "r": 0.36, "drums": [
			{"x_out": 2.13, "face": 1, "segs": 12, "profile": [[0.10, -0.01], [0.27, 0.03], [0.35, 0.0], [0.35, 0.40]], "paints": ["base", "base", OD], "cap_out": "base"},
			{"x_out": 1.13, "face": -1, "segs": 12, "profile": [[0.12, 0.0], [0.27, 0.03], [0.35, 0.0], [0.35, 0.40]], "paints": ["base", "base", OD], "cap_out": "base"}]},
		"sprocket": {"y": -3.16, "z": 0.77, "r": 0.415, "root_r": 0.355, "inner_r": 0.25, "track_r": 0.36, "teeth": 11, "ring_x": [2.128], "ring_w": 0.035, "drums": [
			{"x_out": 2.10, "face": 1, "segs": 12, "profile": [[0.09, -0.05], [0.14, -0.03], [0.26, 0.0], [0.26, 0.42]], "paints": ["base", "base", OD], "cap_out": "base"},
			{"x_out": 1.13, "face": -1, "segs": 10, "profile": [[0.26, 0.0], [0.26, 0.42]], "paints": [OD], "cap_out": "base"}]},
	}


def spec():
	star = {"sub": 0, "flat": True}
	s = 0.36
	P2 = deck_plane(1)
	c = P2.p(0.0, -2.05, 0.004)
	up = unit([0, DECK[1][0] - DECK[2][0], DECK[1][1] - DECK[2][1]])
	stars = [dict(star, _doc="small white star flat on the thick skirt plate, each side", c=R(XO + 0.004, 1.535, 0.82), u=[0, 1, 0], up=[0, 0, 1], size=s, lift=0.0),
			 dict(star, c=R(-XO - 0.004, 1.535, 0.82), u=[0, -1, 0], up=[0, 0, 1], size=s, lift=0.0),
			 dict(star, _doc="air-recognition star on the flat centre strip of the engine deck", c=R(*c), u=[1, 0, 0], up=R(*up), size=0.40, lift=0.0)]
	shape = {"hull": {"length_m": 7.5, "width_m": 4.52, "height_m": DECK[0][1]}, "turret": {"length_m": 3.8, "width_m": 2.53, "height_m": r4(CAST_TOP - ZT), "pivot_offset_m": RING[1],
			 "box_offset_m": 0.0, "ring_height_m": ZT}, "muzzle": {"barrel_length_m": r4(TIP_Y - RING[1]), "height_m": GUN_Z}}
	return {
		"_doc": "GARAGE ONLY (garage-t5, ADR 0065 / 0067 / 0071): Allied heavy casemate T5, a very broad low turretless hull on twin belts. Turret node = the fixed crew casting with the "
				"mantlet bulb (origin on the unit-top level under the casting), Gun node = the mount just behind the bulb's flat seat face. Generated by "
				"assets/source/tanks/gx_t5_allied_heavy_cm_spec.py (change that, then rebuild); design/models/gx_t5_allied_heavy_cm/README.md.",
		"id": "gx_al_heavy5_cm", "data": "data/tanks/allies/gx_al_heavy5_cm.json",
		"data_fallback": {"_doc": "the model's own values (geometry); no data file exists for a garage-only id (build_m24 warns and uses this)", "gun": "gx_heavy_al5_cm", "shape": shape,
						  "configurations": [{"id": "gun", "stock": True, "shape": {"muzzle": {"barrel_length_m": r4(TIP_Y - RING[1])}}}]},
		"palette": "assets/source/tanks/palette.json", "shading": "soft",
		"blueprint": {"ring_y": RING[1], "ring_z": RING[2], "gun_axis_z": GUN_Z, "muzzle_y": TIP_Y}, "ring_x": 0.0, "trunnion_y": TRUN_Y,
		"paint": {"base": "olive_drab", "camo": None, "edge_break": 0.15,
				  "weathering": {"nodes": {"WheelsL": 0.6, "WheelsR": 0.6, "Turret": 0.85}, "paint_min": {"white": 0.08}, "mud_high": [0.45, 0.65, 1.10]},
				  "weather_paint_scale": {"white": 0.4, "rubber": 0.5, "grille": 0.3, "black": 0.3}, "markings": {"stars": stars}},
		"node_camo": {},
		"vertex_shade": [
			{"_doc": "tops lighter than walls", "node": "Turret", "axis": "nz", "z0": 0.0, "z1": 0.9, "k0": 0.86, "k1": 1.0},
			{"node": "Hull", "axis": "nz", "z0": 0.2, "z1": 0.9, "k0": 0.86, "k1": 1.0},
			{"_doc": "running gear a step darker than the hull", "node": "WheelsL", "z0": -9, "z1": 9, "k0": 0.84, "k1": 0.84}, {"node": "WheelsR", "z0": -9, "z1": 9, "k0": 0.84, "k1": 0.84},
			{"_doc": "gun darker than the hull (reads as a line far out)", "node": "Gun", "z0": -9, "z1": 9, "k0": 0.82, "k1": 0.82},
			{"_doc": "engine deck and flanks a step darker than the casting's roof", "node": "Hull", "z0": 1.30, "z1": 1.55, "k0": 1.0, "k1": 0.86}],
		"hull": hull_parts(), "turret": turret_parts(), "gun": gun(), "running_gear": running_gear()}


if __name__ == "__main__":
	ap = argparse.ArgumentParser()
	ap.add_argument("--out", default=os.path.join(HERE, "specs", "gx_al_heavy5_cm.json"))
	a = ap.parse_args()
	with open(a.out, "w") as f:
		json.dump(spec(), f, indent="\t")
		f.write("\n")
	print("WROTE", a.out)
