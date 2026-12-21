"""panzer_lanes opus56_panther builder (modelling experiment, not in the game): Panther Ausf. G, Sept / Oct 1944 -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/opus56_panther/build.py -- \
        [--out assets/models/tanks/opus56_panther.glb] [--blend <scratch.blend>]

Written from scratch from the raw 4-view sheet and museum photos (design/models/opus56_panther/README.md). The main
dimensions are in spec.json `measured`; plates are built on their true planes (side plate, glacis, rear plate, turret
sides), fittings sit in frames on those planes. From the shared code it uses only the generic parts: build_tank.py (Node
primitives, palette, camo, finalize) and build_pz4g.py (lofts, determinism fixes, decal bitmaps, vertex shade, export).

Axes and node contract as build_tank.py: Blender +Y forward, +X right, +Z up, origin on the ground under the hull centre;
Hull (root) > Turret (origin on the ring) > Gun (origin on the trunnion) > Muzzle (empty); TrackL/R, WheelsL/R under
Hull. Deterministic. The palette / track images are written to a scratch folder, not over the shared textures.
"""
import argparse
import json
import math
import os
import sys
import tempfile
from contextlib import contextmanager

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402

SPEC = json.load(open(os.path.join(HERE, "spec.json"), encoding="utf-8"))
M = SPEC["measured"]
ROOF = M["roof_z"]
RING = Vector(M["ring"])
TRUN = Vector(M["trunnion"])


# ----------------------------------------------------------------------------------------------- the hull's planes

def side_x(z):
	"""Outer face of the one-piece side plate."""
	return M["roof_hw"] + (ROOF - z) * M["side_lean"]


def glacis_y(z):
	return M["glacis_top_y"] + (ROOF - z) * M["glacis_run"]


def rear_y(z):
	return M["rear_top_y"] + (ROOF - z) * M["rear_run"]


def side_frame(s, y, z):
	"""Frame on the side plate (s = +1 right, -1 left): X along the hull, Y up the slope, Z outward."""
	k = math.hypot(1.0, M["side_lean"])
	n = Vector((s / k, 0, M["side_lean"] / k))
	u = Vector((0, s, 0))
	return bt.frame((s * side_x(z), y, z), u, n.cross(u), n)


def glacis_frame(x, z):
	k = math.hypot(1.0, M["glacis_run"])
	n = Vector((0, 1 / k, M["glacis_run"] / k))
	u = Vector((-1, 0, 0))
	return bt.frame((x, glacis_y(z), z), u, n.cross(u), n)


def rear_frame(x, z):
	k = math.hypot(1.0, M["rear_run"])
	n = Vector((0, -1 / k, -M["rear_run"] / k))
	u = Vector((1, 0, 0))
	return bt.frame((x, rear_y(z), z), u, n.cross(u), n)


# ----------------------------------------------------------------------------------------------- small helpers

def new_node(name, **kw):
	"""bt.Node plus a face layer naming the camo projection of a part (0 = by face normal, as finalize does)."""
	n = bt.Node(name, **kw)
	n.bm.faces.layers.int.new("proj")
	return n


@contextmanager
def proj(node, code):
	"""Camo of the parts made inside runs on from the plate they sit on, whatever way their own faces look:
	1 = side (y, z), 2 = front / rear (x, z), 3 = from above (y, x), 4 = rolled from front to top (x, z - y)."""
	before = set(node.bm.faces)
	yield
	lay = node.bm.faces.layers.int["proj"]
	for f in node.bm.faces:
		if f not in before and f[lay] == 0:
			f[lay] = code


def assign_uv(node, pal, paint_cfg):
	"""The UV step of bt.finalize with the per-part projection of `proj`."""
	node.bm.normal_update()
	base, camo = paint_cfg["base"], paint_cfg.get("camo")
	worn = bt.edge_faces(node, pal)
	lay = node.bm.faces.layers.int["proj"]
	for f in node.bm.faces:
		name = bt.PAINTS[f.material_index]
		if name == "base" and camo:
			c = f[lay] or 1 + max(range(3), key=lambda i: abs(f.normal[i]))
			for loop in f.loops:
				p = loop.vert.co + node.world
				a, b = {1: (p.y, p.z - 1.3), 2: (p.x, p.z - 1.3), 3: (p.y, p.x), 4: (p.x, (p.z - p.y) * 0.7071)}[c]
				loop[node.uv].uv = pal.camo_uv(camo, a + node.camo_shift, b, f in worn)
		else:
			uv = pal.swatch_uv(base if name in ("base", "base_plain") else name, f in worn)
			for loop in f.loops:
				loop[node.uv].uv = uv
	node.explicit_uv = True


@contextmanager
def no_wear(node):
	"""Parts under ~5 cm: their bevels take no pale worn edge (MODEL_GUIDE rule 10)."""
	before = set(node.bm.faces)
	yield
	lay = node.edge_layer()
	for f in node.bm.faces:
		if f not in before:
			f[lay] = 0


def fit(node, m, c, size, paint="base", bevel=0.0, bottom=False):
	"""Box standing on a frame's plane; no worn edge, no face against the plate."""
	with no_wear(node):
		(x, y, z), (a, b, h) = c, size
		mm = m @ Matrix.Translation((x, y, z - h / 2))
		f = node.loft([(bt.rect(a, b), 0.0), (bt.rect(a, b), h)], mm, paint, paint if bottom else None, paint)
		return node.bevel(f, bevel) if bevel else f


def box(node, lo, hi, paint="base", bevel=0.0, bottom=False):
	return fit(node, Matrix(), [(a + b) / 2 for a, b in zip(lo, hi)], [b - a for a, b in zip(lo, hi)], paint, bevel, bottom)


def patch(node, m, w, h, paint):
	"""Flat dark panel (glass, port) on a frame."""
	return node.flat(bt.rect(w, h), m, paint)


def ringband(node, m, r, w, segs, paint="steel_dark"):
	"""Clamp band round a tube: one open strip."""
	return node.lathe([(r, -w / 2), (r, w / 2)], m, segs, paint)


def prism(node, prof, x0, x1, paint="base", bevel=0.0):
	return node.bevel(pz.prism_x(node, prof, x0, x1, paint), bevel)


def disc(node, m, r, h, segs, paint="base", top=None, r1=None, a0=0.0):
	"""Cylinder / cone frustum standing on a frame, open at the bottom."""
	return node.lathe([(r, a0), (r if r1 is None else r1, h)], m, segs, paint, None, top or paint)


def at(x, y, z):
	return Matrix.Translation((x, y, z))


def tube(node, pts, r, segs, paint="base", caps=True):
	"""Round bar along a 3D polyline (rings in the bisecting planes)."""
	P = [Vector(p) for p in pts]
	rings = []
	ref = None
	for i, p in enumerate(P):
		d = Vector((0, 0, 0))
		if i > 0:
			d += (p - P[i - 1]).normalized()
		if i < len(P) - 1:
			d += (P[i + 1] - p).normalized()
		d.normalize()
		if ref is None:
			ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
		u = ref.cross(d).normalized()
		v = d.cross(u)
		ref = v
		rings.append([p + u * (r * math.cos(2 * math.pi * (k + 0.5) / segs)) + v * (r * math.sin(2 * math.pi * (k + 0.5) / segs))
					  for k in range(segs)])
	return pz.loft3(node, rings, paint, caps, caps)


def rounded(hx, hy, r, n=3):
	out = []
	for cx, cy, a0 in ((hx - r, hy - r, 0), (-hx + r, hy - r, 90), (-hx + r, -hy + r, 180), (hx - r, -hy + r, 270)):
		for i in range(n + 1):
			a = math.radians(a0 + 90 * i / n)
			out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
	return out


def slab(node, m, poly, h, paint="base", bevel=0.0, top=None):
	"""Flat plate with outline `poly` on a frame, open at the bottom."""
	f = node.loft([(poly, 0.0), (poly, h)], m, paint, None, top or paint)
	return node.bevel(f, bevel) if bevel else f


# ----------------------------------------------------------------------------------------------- hull

def build_hull(n):
	hw, lw, fw = M["roof_hw"], M["lower_hw"], M["flank_hw"]
	nose, bz = M["nose"], M["belly_z"]
	# lower hull tub (nose, belly, rear plate down to the belly); its top is buried in the sponson body
	zt, zb = M["sponson_front_z"], M["sponson_rear_z"]
	f = pz.prism_x(n, [(rear_y(bz), bz), (M["belly_front_y"], bz), tuple(nose), (glacis_y(zt), zt), (rear_y(zb), zb)], -lw, lw)
	n.bevel(f, 0.014, skip_dir=(0, 0, 1))
	n.bm.normal_update()  # its lid is buried in the sponson body; left in, it would bend the glacis normals along the seam
	bmesh.ops.delete(n.bm, geom=[g for g in n.bm.faces if g.normal.z > 0.9], context="FACES_ONLY")
	# upper hull: glacis, one-piece side plates, roof, rear plate; the sponson floor falls towards the rear (Ausf. G)
	zf, zr = M["sponson_front_z"], M["sponson_rear_z"]
	pts = []
	for s in (-1, 1):
		pts += [(s * hw, glacis_y(ROOF), ROOF), (s * hw, rear_y(ROOF), ROOF),
				(s * side_x(zf), glacis_y(zf), zf), (s * side_x(zr), rear_y(zr), zr)]
	n.bevel(n.convex(pts), 0.016, skip_dir=(0, 0, -1))
	for s in (-1, 1):
		x0, x1 = sorted((s * lw, s * fw))
		# lower side plate: carries the towing eyes in front (beside the mudguard) and behind the rear plate
		prism(n, [(2.55, bz), (3.02, 0.80), (3.33, 0.93), (3.385, 1.03), (3.356, 1.235), (3.28, 1.345), (3.14, 1.438), (2.95, 1.497),
				  (2.60, 1.50), (-2.60, 1.24), (-2.80, 1.24), (-2.915, 1.20), (-2.935, 1.03), (-2.86, 0.965), (-2.70, 0.94), (-2.42, bz)], x0, x1)
		for y, z in ((3.285, 1.055), (-2.865, 1.075)):  # shackle eyes
			with no_wear(n):
				for face in (s * (fw + 0.002), s * (lw - 0.002)):
					sg = 1 if face * s > s * s * lw else -1
					m = bt.axis_frame((face, y, z), (s * sg, 0, 0))
					n.flat(bt.circle(0.036, 8), m, "grille")
		# side plate standing proud of the rear plate (rounded ear at the top)
		a, b = 0.0, 0.10
		ear = [(1.25, a), (1.25, b * 0.8), (1.70, b), (1.80, b), (1.862, b * 0.55), (1.872, a)]
		t = 0.05
		ring_o = [(s * side_x(z), rear_y(z) - d, z) for z, d in ear]
		ring_i = [(s * (side_x(z) - t), rear_y(z) - d, z) for z, d in ear]
		pz.loft3(n, [ring_i, ring_o])
		# track guard ledge along the side plate, with the skirt hooks under it (no skirts fitted)
		lz = M["ledge_z"]
		y1, y0 = M["ledge_y"]
		xi, xo = side_x(lz) - 0.03, M["fender_hw"]
		box(n, (min(s * xi, s * xo), y0, lz - 0.012), (max(s * xi, s * xo), y1, lz + 0.012))
		for y in (2.35, 1.66, 0.68, -0.48, -1.65, -2.31):
			box(n, (min(s * 1.555, s * 1.60), y - 0.035, lz - 0.115), (max(s * 1.555, s * 1.60), y + 0.035, lz - 0.012))
		# front mudguard: curved sheet over the track, three pressed ribs
		mg = [(3.356, 1.254), (3.285, 1.36), (3.14, 1.452), (2.95, 1.511), (2.70, 1.536)]
		with proj(n, 3):
			xs = sorted((s * (fw - 0.004), s * (xo - 0.016)))  # the lip closes it outside
			pz.strip_x(n, mg, 0.022, xs[0], xs[1])
			mudguard_ribs(n, s)
		# rolled outer lip of the mudguard
		with proj(n, 3):
			prism(n, [(3.356, 1.254), (3.285, 1.36), (3.14, 1.452), (2.95, 1.511), (2.70, 1.536), (2.70, 1.49), (2.94, 1.465), (3.11, 1.41), (3.24, 1.325), (3.32, 1.225)],
				  min(s * (xo - 0.016), s * xo), max(s * (xo - 0.016), s * xo))
	with proj(n, 3):
		build_front(n)
		build_roof(n)
		build_deck(n)
	with proj(n, 2):
		build_rear(n)
	with proj(n, 1):
		build_side_gear(n)


def mudguard_ribs(n, s):
	"""Three pressed ribs, two faces per step."""
	for x in (1.10, 1.29, 1.48):
		rib = [(3.352, 1.262, 0.0), (3.285, 1.36, 0.016), (3.14, 1.452, 0.016), (2.95, 1.511, 0.016), (2.80, 1.527, 0.0)]
		for (ya, za, ha), (yb, zb, hb) in zip(rib, rib[1:]):
			nn = Vector((0, za - zb, yb - ya)) * -1.0
			nn = Vector((0, abs(nn.y), abs(nn.z))).normalized()
			ca, cb = Vector((s * x, ya, za)) + nn * ha, Vector((s * x, yb, zb)) + nn * hb
			for e in (-0.017, 0.017):
				ea, eb = Vector((s * x + e, ya, za)) + nn * 0.001, Vector((s * x + e, yb, zb)) + nn * 0.001
				vs = [ea, ca, cb, eb] if ha > 0 and hb > 0 else ([ea, cb, eb] if ha == 0 else [ea, ca, eb])
				if (vs[1] - vs[0]).cross(vs[2] - vs[0]).dot(nn) < 0:
					vs = vs[::-1]
				n.bm.faces.new([n.bm.verts.new(v) for v in vs]).material_index = bt.pid("base")


def build_front(n):
	# Kugelblende: cast blister for the hull MG, radio operator's (right) side; steeper towards the front
	m = glacis_frame(0.51, 1.655)
	rings = []
	for r, h, dv in ((0.270, -0.01, 0.0), (0.256, 0.045, -0.006), (0.205, 0.108, -0.026), (0.110, 0.148, -0.05)):
		rings.append([m @ Vector((r * math.cos(2 * math.pi * k / 16), dv + r * math.sin(2 * math.pi * k / 16) * (1.0 if h < 0.05 else 0.97), h)) for k in range(16)])
	pz.loft3(n, rings, "base", False, True)
	y, z = glacis_y(1.60) + 0.155, 1.655  # the opening in the blister's steep front, and the MG 34 barrel
	with no_wear(n):
		fm = bt.frame((0.51, y - 0.022, z - 0.006), (-1, 0, 0), Vector((0, -0.34, 0.94)).normalized(), Vector((0, 0.94, 0.34)).normalized())
		slab(n, fm @ at(0, 0, -0.03), rounded(0.092, 0.060, 0.03, 2), 0.045, "base")
		slab(n, fm @ at(0, 0, 0.0155), rounded(0.070, 0.042, 0.022, 2), 0.002, "grille")
		pz.cyl(n, (0.51, y - 0.05, z), (0.51, y + 0.155, z + 0.012), 0.024, 8, "steel_dark")
		pz.cyl(n, (0.51, y + 0.155, z + 0.012), (0.51, y + 0.27, z + 0.018), 0.014, 6, "steel_dark")
	# Bosch headlight on its stalk, left mudguard
	with no_wear(n):
		pz.cyl(n, (-1.233, 2.86, 1.51), (-1.233, 2.86, 1.545), 0.070, 8)
		pz.cyl(n, (-1.233, 2.86, 1.53), (-1.233, 2.86, 1.64), 0.026, 6)
		lm = bt.axis_frame((-1.233, 2.775, 1.712), (0, 1, 0))
		n.lathe([(0.040, 0.0), (0.082, 0.035), (0.090, 0.135), (0.074, 0.138)], lm, 12, "base", "base", "steel_dark")
		tube(n, [(-1.16, 2.84, 1.55), (-1.02, 2.76, 1.60), (-0.99, 2.60, 1.60)], 0.012, 3, "steel_dark")
		patch(n, lm @ at(0, 0, 0.140), 0.10, 0.022, "glass")


def build_roof(n):
	z = ROOF
	# bolted plate over the drive with the two crew hatches
	slab(n, at(0, 1.442, z), rounded(1.028, 0.398, 0.15), 0.014)
	for s in (-1, 1):
		slab(n, at(s * 0.502, 1.575, z + 0.014), rounded(0.283, 0.191, 0.085, 2), 0.030)
		for dy in (-0.075, 0.075):  # hinges outboard, grab handle inboard
			box(n, (min(s * 0.755, s * 0.90), 1.575 + dy - 0.03, z + 0.012), (max(s * 0.755, s * 0.90), 1.575 + dy + 0.03, z + 0.066))
		box(n, (min(s * 0.775, s * 0.835), 1.46, z + 0.012), (max(s * 0.775, s * 0.835), 1.69, z + 0.058))
		handle(n, (s * 0.29, 1.50, z + 0.04), (s * 0.29, 1.65, z + 0.04), 0.045)
		handle(n, (s * 1.205, 1.50, z), (s * 1.205, 1.64, z), 0.075, 0.016)
	# driver's traversing periscope with its rain hood (left), fixed periscope (right)
	disc(n, at(-0.553, 2.035, z - 0.01), 0.150, 0.036, 16)
	with no_wear(n):
		n.bevel(n.convex([(x, y, zz) for x0, y, z0, z1 in ((0.075, 1.95, z + 0.02, z + 0.085), (0.075, 2.13, z + 0.02, z + 0.105),
														   (0.125, 2.255, z + 0.0, z + 0.105)) for x in (-0.553 - x0, -0.553 + x0) for zz in (z0, z1)]), 0)
	patch(n, bt.frame((-0.553, 2.2565, z + 0.054), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), 0.20, 0.060, "glass")
	rm = at(0.905, 2.0, z) @ Matrix.Rotation(math.radians(-50), 4, "Z")
	fit(n, rm, (0, 0, 0.03), (0.21, 0.11, 0.06))
	patch(n, rm @ bt.frame((0, 0.0565, 0.035), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), 0.15, 0.03, "glass")
	# gun travel lock: folded down behind its bracket (raised on the sheet; the gun has to turn in the game)
	with no_wear(n):
		n.bevel(n.convex([(x, y, zz) for x0, zz in ((0.262, z - 0.02), (0.205, z + 0.105)) for x in (-x0, x0) for y in (2.045, 2.15)]), 0.010)
		for s in (-1, 1):
			n.box((s * 0.082, 1.955, z + 0.068), (0.040, 0.21, 0.034), "base")
		n.box((0, 1.85, z + 0.068), (0.205, 0.045, 0.038), "base")
	pz.cyl(n, (-0.245, 2.098, z + 0.088), (0.245, 2.098, z + 0.088), 0.024, 6, "steel_dark")
	# ring collar under the turret
	n.lathe([(0.985, 0.002), (0.955, 0.020)], at(RING.x, RING.y, z), 24, "grille")


def handle(n, a, b, h, r=0.011, up=None, paint="base"):
	"""Bent grab handle from a to b standing h off its plate."""
	a, b = Vector(a), Vector(b)
	up = Vector(up) if up is not None else Vector((0, 0, 1))
	d = (b - a) * 0.12
	with no_wear(n):
		tube(n, [a, a + up * h + d * 0.3, b + up * h - d * 0.3, b], r, 3, paint, False)


def grille(n, x0, x1, y0, y1):
	"""Air intake: raised frame, dark well, lengthwise armour slats."""
	z = ROOF
	f = 0.032
	box(n, (x0 + f, y0 + f, z), (x1 - f, y1 - f, z + 0.008), "grille")
	for lo, hi in (((x0, y0), (x1, y0 + f)), ((x0, y1 - f), (x1, y1)), ((x0, y0 + f), (x0 + f, y1 - f)), ((x1 - f, y0 + f), (x1, y1 - f))):
		box(n, (lo[0], lo[1], z - 0.01), (hi[0], hi[1], z + 0.022))
	k = 5
	w = (x1 - x0 - 2 * f) / k
	for i in range(k):
		cx = x0 + f + (i + 0.5) * w
		# slat: a sloping face with a dark step behind it
		a, b, za, zb = cx - w * 0.36, cx + w * 0.30, z + 0.020, z + 0.010
		n.flat([(-(b - a) / 2, y0 + f), ((b - a) / 2, y0 + f), ((b - a) / 2, y1 - f), (-(b - a) / 2, y1 - f)],
			   at((a + b) / 2, 0, (za + zb) / 2) @ Matrix.Rotation(math.atan2(za - zb, b - a), 4, "Y"), "base")


def build_deck(n):
	z = ROOF
	# armoured centre panel, engine hatch with its two mushroom vents, filler caps, coolant cap
	slab(n, at(0, -2.242, z), bt.rect(1.095, 1.731), 0.012)
	slab(n, at(0, -1.931, z + 0.012), rounded(0.375, 0.505, 0.10, 2), 0.012)
	for x in (-0.178, 0.182):
		n.lathe([(0.120, 0.045), (0.166, 0.066), (0.158, 0.098)], at(x, -2.052, z), 14, ["grille", "base"], None, "base")
	for y in (-1.80, -2.245):  # hatch hinges, right edge
		box(n, (0.335, y - 0.065, z + 0.010), (0.47, y + 0.065, z + (0.024 if y > -2 else 0.060)))
	for x, r in ((0.302, 0.130), (-0.310, 0.150)):
		disc(n, at(x, -2.78, z + 0.014), r, 0.034, 14, r1=r - 0.022)
		disc(n, at(x, -2.78, z + 0.048), 0.030, 0.014, 6, "steel_dark")
	disc(n, at(0, -2.59, z + 0.014), 0.132, 0.045, 12, r1=0.115)
	disc(n, at(0, -2.59, z + 0.059), 0.078, 0.004, 10, "steel_dark")
	handle(n, (-0.30, -2.35, z + 0.046), (-0.30, -2.08, z + 0.046), 0.05)
	for s in (-1, 1):
		xa, xb = (0.565, 1.238) if s > 0 else (-1.238, -0.565)
		grille(n, xa, xb, -1.575, -1.278)
		grille(n, xa, xb, -2.925, -2.645)
	# right fan: armoured ring and grating
	fan(n, 0.862, -2.097, z, 0.045)
	# left fan: the crew-compartment heater's raised tower with its duct towards the centre panel (late 1944)
	cx, cy, h = -0.862, -2.097, 0.205
	# front of the duct cut back up to 10 cm from the sheet: the mantlet's chin corners sweep past at r 1.72
	outline = [(cx + 0.345 * math.cos(math.radians(a)), cy + 0.345 * math.sin(math.radians(a))) for a in range(75, 271, 15)]
	outline += [(cx + 0.42, cy - 0.345), (cx + 0.455, cy - 0.30), (cx + 0.455, cy + 0.172), (cx + 0.31, cy + 0.216), (cx + 0.20, cy + 0.258)]
	n.bevel(n.loft([(outline, 0.0), (outline, h)], at(0, 0, z), "base", None, "base"), 0.014)
	fan(n, cx, cy, z + h - 0.004, 0.022)
	fit(n, at(cx + 0.462, cy - 0.07, z + h - 0.06), (0, 0, 0), (0.04, 0.40, 0.07), bottom=True)
	# lifting lugs
	for s in (-1, 1):
		handle(n, (s * 1.20, -3.04, z), (s * 1.05, -3.04, z), 0.065, 0.015)
	# antenna pot and rod, left, in front of the fan tower
	disc(n, at(-1.065, -1.705, z), 0.088, 0.034, 10)
	disc(n, at(-1.065, -1.705, z + 0.034), 0.045, 0.080, 8, r1=0.034)
	pz.cyl(n, (-1.065, -1.705, z + 0.11), (-1.065, -1.705, z + 1.45), 0.011, 3, "steel_dark", False, 0.005)


def fan(n, x, y, z, h):
	"""Cooling-air outlet: armoured ring, dark well with ribs, centre cap."""
	n.lathe([(0.340, 0.0), (0.332, h), (0.288, h), (0.286, h - 0.016)], at(x, y, z), 20, ["base", "base", "grille"], None, "grille")
	disc(n, at(x, y, z), 0.120, h - 0.002, 12)
	for k in range(8):
		m = at(x, y, z + h - 0.006) @ Matrix.Rotation(2 * math.pi * (k + 0.5) / 8, 4, "Z") @ at(0.204, 0, 0)
		patch(n, m, 0.18, 0.034, "base")


def build_rear(n):
	for s in (-1, 1):
		# armoured stowage bin: outer face folded forward, hinged lid, pressed ribs
		def R(x, z, off):  # off = horizontal distance behind the rear plate
			return (s * x, rear_y(z) - off, z)
		pts = [R(0.614, 1.246, 0.0), R(0.614, 1.246, 0.318), R(0.614, 1.652, 0.343), R(0.614, 1.775, 0.125), R(0.614, 1.80, 0.0),
			   R(1.06, 1.246, 0.318), R(1.06, 1.652, 0.343), R(1.02, 1.775, 0.125), R(1.02, 1.80, 0.0),
			   R(1.436, 1.246, 0.0), R(1.436, 1.246, 0.10), R(1.436, 1.47, 0.12), R(1.436, 1.50, 0.0), R(1.18, 1.72, 0.0), R(1.21, 1.655, 0.24)]
		n.bevel(n.convex(pts, dissolve_deg=1.5), 0.012)
		a, b = Vector(R(0.60, 1.655, 0.345)), Vector(R(0.60, 1.785, 0.115))  # lid
		d = (b - a)
		up = Vector((0, -d.z, -(-d.y))).normalized()
		if up.z < 0:
			up = -up
		lm = bt.frame((a + b) / 2 + Vector((s * 0.215, 0, 0)), (1, 0, 0), up.cross(Vector((1, 0, 0))), up)
		fit(n, lm, (0, 0, 0.012), (0.44, d.length + 0.02, 0.020))
		for x in (0.72, 0.84, 0.96):
			with no_wear(n):
				p0, p1 = Vector(R(x, 1.29, 0.3207)), Vector(R(x, 1.61, 0.3404))
				v = (p1 - p0).normalized()
				nn = Vector((1, 0, 0)).cross(v)
				if nn.y > 0:
					nn = -nn
				rm = bt.frame((p0 + p1) / 2, v.cross(nn), v, nn)
				n.bevel(n.loft([(bt.rect(0.034, (p1 - p0).length), -0.004), (bt.rect(0.012, (p1 - p0).length - 0.03), 0.013)], rm, "base", None, "base"), 0)
		# exhaust: cast armour box on the plate, pipe, flame damper with its bent end
		x = s * 0.346
		bm_ = rear_frame(x, 1.235)
		with no_wear(n):
			n.bevel(n.convex([bm_ @ Vector(p) for p in ((-0.128, -0.205, 0), (0.128, -0.205, 0), (0.128, 0.175, 0), (-0.128, 0.175, 0),
														  (-0.095, -0.165, 0.185), (0.095, -0.165, 0.185), (0.112, 0.165, 0.215), (-0.112, 0.165, 0.215))]), 0.016)
			c0 = Vector((x, -3.045, 1.36))
			pz.cyl(n, c0, (x, -3.20, 1.52), 0.066, 10, "exhaust_rust", False)
			ax = Vector((0, -0.527, 0.85))
			lo = Vector((x, -3.225, 1.426))
			j = Vector((x, -3.547, 1.946))
			path = [lo, j, Vector((x, -3.632, 2.045)), Vector((x, -3.805, 2.052))]
			tube(n, path, 0.120, 12, "exhaust_rust", False)
			# dark ends (inside of the tube)
			t_in = (path[1] - path[0]).normalized()
			n.flat(bt.circle(0.114, 12), bt.axis_frame(path[0] + t_in * 0.004, -t_in), "grille")
			t_out = (path[-1] - path[-2]).normalized()
			n.flat(bt.circle(0.114, 12), bt.axis_frame(path[-1] - t_out * 0.004, t_out), "grille")
			for zz in (1.53, 1.80):  # clamp bands
				q = lo + ax * ((zz - lo.z) / ax.z)
				ringband(n, bt.axis_frame(q, ax), 0.126, 0.045, 12)
			tube(n, [(s * 0.346, -3.36, 1.78), (s * 0.346, rear_y(1.79) + 0.02, 1.79)], 0.026, 6)
		# round covers low on the rear plate
		disc(n, rear_frame(s * 0.665, 0.945), 0.100, 0.020, 10)
		disc(n, rear_frame(s * 0.395, 0.915), 0.072, 0.020, 8)
	# engine access cover with the crank port
	m = rear_frame(0.0, 0.985)
	disc(n, m, 0.252, 0.030, 18, r1=0.240)
	disc(n, m @ at(0.0, -0.03, 0.03), 0.058, 0.022, 10)
	for k in range(6):
		a = math.radians(60 * k + 30)
		fit(n, m, (0.205 * math.cos(a), 0.205 * math.sin(a), 0.034), (0.034, 0.034, 0.012), "steel_dark")
	# 20 t jack, upright between the exhausts
	jm = rear_frame(0.0, 1.55)
	with no_wear(n):
		n.box((0, -0.265, 0.085), (0.20, 0.050, 0.15), "base", jm)
		n.lathe([(0.066, -0.24), (0.066, 0.05), (0.050, 0.06), (0.050, 0.20)], jm @ at(0, 0, 0.085) @ Matrix.Rotation(math.radians(-90), 4, "X"), 10, "steel_dark", None, "steel_dark")
		n.box((0, 0.225, 0.085), (0.13, 0.045, 0.12), "steel_dark", jm)
		n.box((0.095, -0.02, 0.06), (0.030, 0.36, 0.05), "metal_worn", jm)
		for v in (-0.12, 0.13):
			n.box((0, v, 0.05), (0.20, 0.035, 0.12), "base", jm)
	# towing bracket low in the centre
	with no_wear(n):
		tm = rear_frame(0.0, 0.66)
		n.box((-0.05, 0, 0.05), (0.03, 0.13, 0.10), "base", tm)
		n.box((0.05, 0, 0.05), (0.03, 0.13, 0.10), "base", tm)


def spare_links(n, s, yc, rows):
	"""A hung section of spare track: link plates 0.66 long, two rows, guide horns outward."""
	for r in range(rows):
		m = side_frame(s, yc, 1.775 - 0.137 * r)
		off = 0.040 if r == 0 else 0.046
		fit(n, m, (0, 0, off), (0.640, 0.132, 0.034), "track_steel")
		fit(n, m, (0, -0.030, off + 0.024), (0.600, 0.030, 0.018), "track_steel")
		for x in (-0.19, 0.19):
			f = n.loft([([(x - 0.028, -0.012), (x + 0.028, -0.012), (x + 0.028, 0.062), (x - 0.028, 0.062)], off + 0.015),
						([(x - 0.016, 0.004), (x + 0.016, 0.004), (x + 0.016, 0.034), (x - 0.016, 0.034)], off + 0.080)], m, "track_steel", None, "track_steel")


def build_side_gear(n):
	for s in (-1, 1):
		# rail with hooks for the spare links, both sides at the rear
		m = side_frame(s, -2.07, 1.845)
		fit(n, m, (0, 0, 0.040), (1.72, 0.022, 0.022), "steel_dark")
		for y in (-1.33, -1.66, -2.03, -2.40, -2.80):
			fit(n, side_frame(s, y, 1.845), (0, 0.004, 0.034), (0.045, 0.05, 0.068))
		spare_links(n, s, -1.835, 2)
		spare_links(n, s, -2.525, 2)
		for y in (2.02, 1.29):  # tool rack uprights
			fit(n, side_frame(s, y, 1.70), (0, 0, 0.020), (0.030, 0.36, 0.028))
	# left: tube for the gun cleaning rods with end caps and straps
	zc = 1.764
	k = math.hypot(1.0, M["side_lean"])
	off = 0.094
	x = -(side_x(zc) + off / k)
	zt = zc + off * M["side_lean"] / k
	n.lathe([(0.086, 0.0), (0.086, 1.99), (0.075, 2.01)], bt.axis_frame((x, -0.975, zt), (0, 1, 0)), 12, "base", "steel_dark", "base")
	with no_wear(n):
		for y in (-0.60, 0.22, 0.86):
			ringband(n, bt.axis_frame((x, y, zt), (0, 1, 0)), 0.092, 0.045, 12)
			n.box((0, -0.135, 0.02), (0.045, 0.20, 0.035), "base", side_frame(-1, y, zc))
		# left tools: shovel, axe, crowbar
		def bar(s, y0, y1, z, r, paint, o=0.05):
			f0, f1 = side_frame(s, y0, z) @ Vector((0, 0, o)), side_frame(s, y1, z) @ Vector((0, 0, o))
			pz.cyl(n, f0, f1, r, 6, paint)
		bar(-1, 1.62, 2.28, 1.625, 0.020, "wood")
		slab(n, side_frame(-1, 1.45, 1.625) @ at(0, 0, 0.035), rounded(0.15, 0.085, 0.045, 2), 0.022, "steel_dark")
		bar(-1, 1.40, 2.10, 1.775, 0.020, "wood")
		fit(n, side_frame(-1, 2.12, 1.760), (0, 0, 0.05), (0.085, 0.17, 0.034), "steel_dark")
		bar(-1, 1.22, 2.20, 1.705, 0.013, "steel_dark", 0.034)
		# right tools: sledge hammer, crowbar, jack block, fire extinguisher, cable cutters
		bar(1, 1.36, 2.08, 1.775, 0.021, "wood")
		fit(n, side_frame(1, 2.10, 1.775), (0, 0, 0.055), (0.10, 0.15, 0.09), "steel_dark")
		bar(1, 1.24, 2.26, 1.690, 0.014, "steel_dark", 0.034)
		bar(1, 1.52, 2.02, 1.605, 0.032, "steel_dark", 0.045)
		n.box((0, 0, 0.100), (0.52, 0.20, 0.17), "wood_dark", side_frame(1, 0.845, 1.70), 0.012)
		for y in (0.66, 1.03):
			n.box((0, 0, 0.100), (0.035, 0.216, 0.186), "steel_dark", side_frame(1, y, 1.70))
		# right, as on the Saumur tank: cable clipped along the top edge with its eye in front, two loop brackets behind the block
		pts = [side_frame(1, y, z) @ Vector((0, 0, 0.034)) for y, z in ((-1.42, 1.800), (-1.10, 1.838), (0.20, 1.842), (1.30, 1.842), (1.62, 1.822), (1.90, 1.832))]
		tube(n, pts, 0.021, 4, "steel_dark")
		fit(n, side_frame(1, 1.97, 1.832), (0, 0, 0.034), (0.15, 0.07, 0.04), "steel_dark")
		for y in (-0.62, 0.36, 1.18):
			n.box((0, 0, 0.03), (0.04, 0.07, 0.07), "base", side_frame(1, y, 1.840))
		for y in (-0.25, -1.00):
			a, b = side_frame(1, y, 1.575), side_frame(1, y, 1.800)
			handle(n, a @ Vector((0, 0, 0)), b @ Vector((0, 0, 0)), 0.11, 0.016, a.to_3x3() @ Vector((0, 0, 1)))


# ----------------------------------------------------------------------------------------------- turret

T_BASE, T_TOP = 1.910, 2.704  # base 2 cm over the roof: the corners sweep over the engine hatch
SHELL = {  # right half; bottom ring, then roof (roof falls 6 cm to the front edge from y 0.064 on)
	"b_front": (1.069, 0.930, T_BASE), "b_wide": (1.2227, -0.7715, T_BASE), "b_rear": (0.764, -1.410, T_BASE),
	"t_front": (0.7455, 0.795, 2.646), "t_break": (0.7865, 0.064, T_TOP), "t_wide": (0.8515, -0.665, T_TOP), "t_rear": (0.5656, -1.063, T_TOP)}


def turret_side_frame(s, y, z, rear=False):
	"""Frame on the long side plate (or the rear corner plate) of the shell: X horizontal along the plate, Y up, Z out."""
	a, b, c = (SHELL[k] for k in (("b_rear", "b_wide", "t_wide") if rear else ("b_wide", "b_front", "t_front")))
	a, b, c = (Vector((s * p[0], p[1], p[2])) for p in (a, b, c))
	u = (b - a).normalized() * (1 if s > 0 else -1)
	nn = (b - a).cross(c - a).normalized() * (1 if s > 0 else -1)
	if nn.x * s < 0:
		nn = -nn
	# point of the plane at (y, z)
	x = a.x + ((a.y - y) * nn.y + (a.z - z) * nn.z) / nn.x
	return bt.frame((x, y, z), u, nn.cross(u), nn)


def roof_z(y):
	return T_TOP if y < 0.064 else T_TOP - (y - 0.064) * 0.058 / 0.731


def build_turret(n):
	pts = [(s * p[0], p[1], p[2]) for p in SHELL.values() for s in (-1, 1)]
	n.bevel(n.convex(pts, dissolve_deg=0.8), 0.018)
	# half-round cheeks of the front plate that the mantlet turns around
	c = Vector((0.925, 2.328))
	arc = [(c.x + 0.232 * math.cos(math.radians(a)), c.y + 0.232 * math.sin(math.radians(a))) for a in range(-90, 91, 18)]
	with proj(n, 1):
		prism(n, [(0.80, c.y - 0.232)] + arc + [(0.80, c.y + 0.232)], -0.742, 0.742)
	# rain sheet over the mantlet gap
	with no_wear(n):
		n.convex([(x, y, z) for x in (-0.735, 0.735) for y, z in ((0.77, 2.640), (0.77, 2.668), (1.105, 2.640), (1.105, 2.654))])
	# --- roof
	# cast cupola: seven periscope hoods, lid with its swing arm
	cx, cy = -0.3547, -0.5594
	with proj(n, 3):
		turret_roof(n, cx, cy)
	with proj(n, 2):
		turret_rear(n)
	with proj(n, 1):
		for s in (-1, 1):  # camouflage loops, five a side as drawn
			for y, z, rr in ((0.27, 2.44, False), (-0.53, 2.466, False), (0.626, 2.115, False), (-0.162, 2.124, False), (-0.976, 2.14, True)):
				fit(n, turret_side_frame(s, y, z, rr), (0, 0, 0.012), (0.085, 0.018, 0.030))


def turret_roof(n, cx, cy):
	"""Cast cupola with seven periscope hoods and swing-arm lid, loader's hatch, roof fittings."""
	cm = at(cx, cy, 0)
	n.lathe([(0.462, 2.694), (0.455, 2.750), (0.428, 2.835), (0.396, 2.880), (0.372, 2.890)], cm, 26, "base", None, "base")
	for k in range(7):
		a = 2 * math.pi * k / 7
		hm = cm @ Matrix.Rotation(-a, 4, "Z")
		n.convex([hm @ Vector(p) for p in ((-0.066, 0.272, 2.880), (0.066, 0.272, 2.880), (-0.080, 0.392, 2.872), (0.080, 0.392, 2.872),
											(-0.050, 0.268, 2.932), (0.050, 0.268, 2.932), (-0.070, 0.400, 2.962), (0.070, 0.400, 2.962))])
		patch(n, hm @ bt.frame((0, 0.3985, 2.916), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), 0.106, 0.046, "glass")
	n.lathe([(0.262, 2.884), (0.258, 2.926), (0.10, 2.950)], cm, 18, "base", None, "base")
	with no_wear(n):
		n.box((cx - 0.20, cy, 2.952), (0.40, 0.085, 0.032), "base")
		pz.cyl(n, (cx - 0.385, cy, 2.885), (cx - 0.385, cy, 2.990), 0.045, 8)
		pz.cyl(n, (cx, cy, 2.94), (cx, cy, 2.985), 0.040, 8)
	# loader's hatch with its bullet-splash arc and handle
	lz = roof_z(0.262)
	lm = at(0.374, 0.262, lz) @ Matrix.Rotation(math.radians(-2.3), 4, "X")
	disc(n, lm, 0.226, 0.030, 20, r1=0.216)
	with no_wear(n):
		arc = [(0.262 * math.cos(math.radians(a)), 0.262 * math.sin(math.radians(a))) for a in range(0, 181, 30)]
		for p, q in zip(arc, arc[1:]):
			mid = Vector(((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, 0.018))
			fit(n, lm @ at(*mid) @ Matrix.Rotation(math.atan2(q[1] - p[1], q[0] - p[0]), 4, "Z"), (0, 0, 0), (math.dist(p, q) + 0.004, 0.022, 0.036))
		fit(n, lm, (0, -0.235, 0.022), (0.20, 0.07, 0.044))
	handle(n, lm @ Vector((-0.06, 0.05, 0.03)), lm @ Vector((0.06, 0.05, 0.03)), 0.04)
	# Nahverteidigungswaffe, loader's periscope, roof periscope hood, cupola sight vane
	disc(n, at(0.613, -0.600, T_TOP), 0.122, 0.026, 16, r1=0.112)
	disc(n, at(0.613, -0.600, T_TOP + 0.026), 0.045, 0.018, 8, "steel_dark")
	pm = at(0.003, 0.090, roof_z(0.09))
	fit(n, pm, (0, 0, 0.024), (0.215, 0.125, 0.050))
	patch(n, pm @ bt.frame((0, 0.064, 0.030), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), 0.16, 0.026, "glass")
	fit(n, at(0.560, -0.170, T_TOP) @ Matrix.Rotation(math.radians(-14), 4, "Z"), (0, 0, 0.012), (0.11, 0.19, 0.026))
	fit(n, at(-0.300, 0.02, T_TOP), (0, 0, 0.045), (0.09, 0.022, 0.09), "steel_dark")
	# lifting eyes
	for x, y in ((-0.585, 0.63), (0.585, 0.63), (0.70, -0.40), (0.02, -0.965)):
		a = 0.055
		z = roof_z(y) - 0.004
		handle(n, (x - a, y, z), (x + a, y, z), 0.075, 0.016)


def turret_rear(n):
	"""Round escape hatch with its splash guard and handle, pistol port."""
	p, q = Vector((0, -1.410, T_BASE)), Vector((0, -1.063, T_TOP))
	v = (q - p).normalized()
	u = Vector((1, 0, 0))
	nn = u.cross(v)

	def rf(x, z):
		return bt.frame(p + (q - p) * ((z - T_BASE) / (T_TOP - T_BASE)) + u * x, u, v, nn)
	hm = rf(0.264, 2.315)
	disc(n, hm, 0.250, 0.024, 20, r1=0.240)
	with no_wear(n):
		arc = [(0.272 * math.cos(math.radians(a)), 0.272 * math.sin(math.radians(a))) for a in range(0, 181, 30)]
		for a_, b_ in zip(arc, arc[1:]):
			mid = at((a_[0] + b_[0]) / 2, (a_[1] + b_[1]) / 2, 0.016)
			fit(n, hm @ mid @ Matrix.Rotation(math.atan2(b_[1] - a_[1], b_[0] - a_[0]), 4, "Z"), (0, 0, 0), (math.dist(a_, b_) + 0.004, 0.020, 0.032))
	handle(n, hm @ Vector((-0.11, 0.09, 0.02)), hm @ Vector((0.11, 0.09, 0.02)), 0.05, 0.012, nn)
	disc(n, hm @ at(0, 0, 0.024), 0.030, 0.010, 8, "steel_dark")
	disc(n, rf(-0.085, 2.325), 0.042, 0.045, 8, r1=0.034)

# ----------------------------------------------------------------------------------------------- gun

def build_gun(n):
	"""Everything that elevates, in hull coordinates; node origin = trunnion."""
	ty, tz = TRUN.y, TRUN.z
	# Topfblende with the chin (Sept 1944 on): outer face from the side view, inner face the arc round the cheeks
	outer = [(1.000, 2.012), (1.303, 2.021), (1.318, 2.090), (1.324, 2.180), (1.325, 2.270), (1.314, 2.354), (1.284, 2.445),
			 (1.226, 2.528), (1.138, 2.596), (1.040, 2.630), (0.930, 2.640)]
	inner = [(ty + 0.245 * math.cos(math.radians(a)), 2.328 + 0.245 * math.sin(math.radians(a))) for a in range(90, -73, -18)]
	f = pz.prism_x(n, outer + inner, -0.765, 0.765)
	with proj(n, 4):
		n.bevel(f, 0.020)
		lay = n.bm.faces.layers.int["proj"]
		for g in f:
			if g.is_valid:
				g[lay] = 4
	m = bt.axis_frame((0, 0, tz), (0, 1, 0))
	# sleeve cone, tube (true taper), brake collar, first baffle
	n.lathe([(0.262, 1.27), (0.222, 1.345), (0.190, 1.415), (0.176, 1.474), (0.112, 1.480), (0.112, 1.522), (0.094, 1.524), (0.0655, 4.806), (0.076, 4.808),
			 (0.077, 4.920), (0.113, 5.085), (0.122, 5.110), (0.122, 5.140), (0.100, 5.150)], m, 16, "base", None, "grille")
	# two-chamber muzzle brake: narrow core open to both sides, dark ports, front baffle with the bore
	core = [(0.060, 0.104), (-0.060, 0.104), (-0.086, 0.070), (-0.086, -0.070), (-0.060, -0.104), (0.060, -0.104), (0.086, -0.070), (0.086, 0.070)]
	bmf = bt.frame((0, 0, tz), (-1, 0, 0), (0, 0, 1), (0, 1, 0))
	with no_wear(n):
		n.loft([(core, 5.142), (core, 5.290)], bmf, "base")
		for s in (-1, 1):
			n.box((s * 0.080, 5.215, tz), (0.016, 0.112, 0.128), "grille")
			ports = []  # rear chamber: a port widening towards the muzzle, wrapped on the cone
			for y, r, angs in ((4.968, 0.0935, (-16, -6, 6, 16)), (5.078, 0.1175, (-34, -11.25, 11.25, 34))):
				ports.append([Vector((s * r * math.cos(math.radians(t)), y, tz + r * math.sin(math.radians(t)))) for t in angs])
			for k in (0, 1, 2):
				q = [ports[0][k], ports[1][k], ports[1][k + 1], ports[0][k + 1]]
				if (q[1] - q[0]).cross(q[2] - q[0]).x * s < 0:
					q = q[::-1]
				n.bm.faces.new([n.bm.verts.new(v) for v in q]).material_index = bt.pid("grille")
	n.lathe([(0.075, 5.272), (0.114, 5.288), (0.114, 5.325), (0.106, M["muzzle_y"]), (0.052, M["muzzle_y"]), (0.048, 5.31)], m, 16,
			["base", "base", "base", "steel_dark", "grille"], None, "grille")
	# sight aperture (gunner, left) and coaxial MG (right)
	with no_wear(n):
		for x, r in ((-0.390, 0.040), (0.490, 0.036)):
			mm = bt.axis_frame((x, 1.290, 2.352), Vector((0, 1, 0.10)))
			n.lathe([(r + 0.012, 0.0), (r + 0.010, 0.030), (r, 0.026)], mm, 10, "base", None, "grille")
		pz.cyl(n, (0.490, 1.30, 2.352), (0.490, 1.365, 2.352), 0.013, 6, "steel_dark")


# ----------------------------------------------------------------------------------------------- running gear

def track_path():
	"""Closed line of the links' inner (wheel side) face, counter-clockwise seen from +X (bottom run towards the front)."""
	t = M["plate_t"]
	circles = [(M["sprocket"][0], M["sprocket"][1], 0.352), (M["idler"][0], M["idler"][1], 0.307)]
	circles += [(M["wheel_y0"] - i * M["wheel_pitch"], M["wheel_z"], M["wheel_r"]) for i in range(8)]
	pts = sorted({(round(cy + r * math.cos(2 * math.pi * i / 96), 6), round(cz + r * math.sin(2 * math.pi * i / 96), 6))
				  for cy, cz, r in circles for i in range(96)})

	def cross(o, a, b):
		return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
	lower, upper = [], []
	for seq, out in ((pts, lower), (reversed(pts), upper)):
		for p in seq:
			while len(out) >= 2 and cross(out[-2], out[-1], p) <= 0:
				out.pop()
			out.append(p)
	hull = lower[:-1] + upper[:-1]
	# the free top edge of the hull (sprocket -> idler) is replaced by the measured sagging run
	i = max(range(len(hull)), key=lambda k: hull[k][0] - hull[(k + 1) % len(hull)][0])
	return hull[:i + 1] + [(y, z - t) for y, z in M["track_top_yz"]] + hull[i + 1:]


def resample(path, n):
	seg = [math.dist(path[i], path[(i + 1) % len(path)]) for i in range(len(path))]
	per = sum(seg)
	out, acc, k = [], 0.0, 0
	for j in range(n):
		target = per * j / n
		while acc + seg[k] < target:
			acc += seg[k]
			k += 1
		f = (target - acc) / seg[k]
		a, b = path[k], path[(k + 1) % len(path)]
		out.append(Vector((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f)))
	return out, per


def build_track(n, s):
	"""One rigid plate per link, a cleat across it, the outer guide horn where the inside of the belt can be seen."""
	N = M["links"]
	P, per = resample(track_path(), N)
	t = M["plate_t"]
	xa, xb = s * M["track_x"][0], s * M["track_x"][1]
	bm, uvl = n.bm, n.uv
	mat = bt.pid("track_tex")

	def quad(vs, uv, faces):
		f = bm.faces.new([bm.verts.new(v) for v in vs])
		f.material_index = mat
		for loop, c in zip(f.loops, uv):
			loop[uvl].uv = c
		faces.append(f)

	def oriented(vs, uv, outward):
		"""Quad facing `outward`."""
		a, b, c = (Vector(v) for v in vs[:3])
		if (b - a).cross(c - a).dot(Vector(outward)) < 0:
			vs, uv = vs[::-1], uv[::-1]
		quad(vs, uv, faces)

	faces = []
	nodes_n = []
	for i in range(N):
		a, b = P[i - 1], P[(i + 1) % N]
		d = (b - a).normalized()
		nodes_n.append(Vector((d.y, -d.x)))
	O = [p + q * t for p, q in zip(P, nodes_n)]
	for i in range(N):
		j = (i + 1) % N
		v0, v1 = i, i + 1
		p0, p1, o0, o1 = P[i], P[j], O[i], O[j]
		nn = (nodes_n[i] + nodes_n[j]).normalized()
		d = (o1 - o0).normalized()
		out3 = (0, nn.x, nn.y)
		ground = nn.y < -0.985  # lying on the ground: no outer face, no cleat faces but the toothed edge
		if not ground:
			oriented([(xa, *o0), (xb, *o0), (xb, *o1), (xa, *o1)], [(0, v0), (1, v0), (1, v1), (0, v1)], out3)
		oriented([(xa, *p0), (xb, *p0), (xb, *p1), (xa, *p1)], [(0, v0), (1, v0), (1, v1), (0, v1)], (0, -nn.x, -nn.y))
		oriented([(xb, *o0), (xb, *o1), (xb, *p1), (xb, *p0)], [(0.0, v0), (0.0, v1), (0.06, v1), (0.06, v0)], (s, 0, 0))
		if abs(nn.x) > 0.25:  # hull-side edge: only at the two ends, where it shows from the front / rear
			oriented([(xa, *o0), (xa, *o1), (xa, *p1), (xa, *p0)], [(0.0, v0), (0.0, v1), (0.06, v1), (0.06, v0)], (-s, 0, 0))
		# cleat: trapezoid bar over the whole width, ends cut back
		c = o0 + (o1 - o0) * 0.36
		h, w0, w1 = 0.035, 0.034, 0.017
		q = [c - d * w0, c - d * w1 + nn * h, c + d * w1 + nn * h, c + d * w0]
		e0, e1 = s * (M["track_x"][0] + 0.012), s * (M["track_x"][1] - 0.012)
		f0, f1 = s * (M["track_x"][0] + 0.045), s * (M["track_x"][1] - 0.045)
		L = [(e0, *q[0]), (f0, *q[1]), (f0, *q[2]), (e0, *q[3])]
		Rr = [(e1, *q[0]), (f1, *q[1]), (f1, *q[2]), (e1, *q[3])]
		vv = v0 + 0.31
		uvb = [(0.12, vv), (0.88, vv), (0.88, vv), (0.12, vv)]
		uvd = [(0.12, v0 + 0.55), (0.88, v0 + 0.55), (0.88, v0 + 0.55), (0.12, v0 + 0.55)]
		if not ground:
			for k, dirv in ((0, -d + nn * 0.5), (1, nn), (2, d + nn * 0.5)):
				oriented([L[k], Rr[k], Rr[k + 1], L[k + 1]], uvb if k == 1 else uvd, (0, dirv.x, dirv.y))
		oriented(Rr, uvd, (s, 0, 0))
		# guide horn between the outer two wheel rows (the real link's loop as a solid wedge)
		pm = (p0 + p1) / 2
		if pm.y > 0.93 or pm.x > 2.35 or pm.x < -1.95:
			xh = s * 1.485
			b0, b1 = pm - d * 0.042, pm + d * 0.042
			t0, t1 = pm - d * 0.018 - nn * 0.085, pm + d * 0.018 - nn * 0.085
			uvh = [(0.5, v0 + 0.3)] * 4
			for dx in (s, -s):
				oriented([(xh + dx * 0.016, *b0), (xh + dx * 0.016, *b1), (xh, *t1), (xh, *t0)], uvh, (dx, 0, 0))
	n.explicit_uv = True
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
	return per / N


def ring_face(n, outer, inner, xf, s, w):
	"""Flat ring seen from outside: face at x = xf, rim and inner wall w deep; no back face."""
	bm = n.bm
	rows = [[bm.verts.new((x, y, z)) for y, z in pts] for pts, x in ((outer, xf - s * w), (outer, xf), (inner, xf), (inner, xf - s * w))]
	k = len(outer)
	for a, b in zip(rows, rows[1:]):
		for i in range(k):
			j = (i + 1) % k
			vs = [a[i], a[j], b[j], b[i]]
			bm.faces.new(vs if s > 0 else vs[::-1]).material_index = bt.pid("base")


def build_wheels(n, s):
	z = M["wheel_z"]
	r = M["wheel_r"]
	base, rub, dk = "base", "rubber", "steel_dark"
	# dished steel disc, tyre, bolted hub with its domed cap; outer axles (2, 4, 6, 8) stand in front of the inner ones
	front = [(0.052, -0.012), (0.084, 0.048), (0.158, 0.052), (0.182, 0.084), (0.336, 0.012), (0.356, 0.0), (r, 0.0), (r, 0.104)]
	frontp = [base, base, base, base, base, rub, rub]
	back = [(0.052, -0.012), (0.084, 0.048), (0.176, 0.058), (0.352, 0.006), (r, 0.004), (r, 0.104)]
	backp = [base, base, base, rub, rub]
	hub = lambda xf, y, k: [n.flat([(0.121 * math.cos(a) + u, 0.121 * math.sin(a) + v) for u, v in bt.rect(0.026, 0.026)],
									bt.frame((s * xf, y, z), (0, s, 0), (0, 0, 1), (s, 0, 0)), dk) for a in (2 * math.pi * (i + 0.5) / k for i in range(k))]
	for i in range(8):
		y = M["wheel_y0"] - i * M["wheel_pitch"]
		if i % 2:
			pz.lathe_x(n, front, s * 1.587, s, y, z, 20, frontp, base, None)
			hub(1.587 - 0.046, y, 8)
			pz.lathe_x(n, [(r, 0.0), (r, 0.104)], s * 1.122, s, y, z, 12, rub, rub, None)  # its inner disc
		else:
			pz.lathe_x(n, back, s * 1.462, s, y, z, 16, backp, base, None)
			hub(1.462 - 0.046, y, 8)
			if i == 0:
				pz.lathe_x(n, [(r, 0.0), (r, 0.104)], s * 1.270, s, y, z, 14, rub, None, "steel_dark")
	# front sprocket: toothed ring on a six-spoked face, inner ring, big domed hub; final drive housing behind it
	sy, sz = M["sprocket"]
	nt = 17
	o, inn = [], []
	for k in range(nt * 2):
		a = math.pi * k / nt
		rr = 0.392 if k % 2 else 0.338
		o.append((sy + rr * math.cos(a), sz + rr * math.sin(a)))
		inn.append((sy + 0.268 * math.cos(a), sz + 0.268 * math.sin(a)))
	ring_face(n, o, inn, s * 1.457, s, 0.034)
	pz.lathe_x(n, [(0.350, 0.0), (0.350, 0.05)], s * 1.175, s, sy, sz, 14, base, base, base)
	for k in range(6):
		a = math.pi * k / 3 + math.pi / 6
		m = bt.frame((s * 1.440, sy, sz), (0, math.cos(a), math.sin(a)), (0, -s * math.sin(a), s * math.cos(a)), (s, 0, 0))
		n.flat([(0.13, -0.062), (0.285, -0.047), (0.285, 0.047), (0.13, 0.062)], m @ at(0, 0, 0.010), base)
	pz.lathe_x(n, [(0.085, 0.0), (0.122, 0.014), (0.128, 0.058), (0.174, 0.066)], s * 1.520, s, sy, sz, 16, [base, base, dk], base, None)
	pz.cyl(n, (s * 1.42, sy, sz), (s * 1.10, sy, sz), 0.225, 12, "steel_dark", False)
	pz.lathe_x(n, [(0.27, 0.0), (0.30, 0.18)], s * 1.100, s, sy, sz, 12, base, base, None)
	# rear idler: rim, six spokes, hub
	iy, iz = M["idler"]
	seg = 18
	ro = [(iy + 0.302 * math.cos(2 * math.pi * k / seg), iz + 0.302 * math.sin(2 * math.pi * k / seg)) for k in range(seg)]
	ri = [(iy + 0.246 * math.cos(2 * math.pi * k / seg), iz + 0.246 * math.sin(2 * math.pi * k / seg)) for k in range(seg)]
	ring_face(n, ro, ri, s * 1.462, s, 0.060)
	pz.lathe_x(n, [(0.302, 0.0), (0.302, 0.06)], s * 1.200, s, iy, iz, 14, base, "steel_dark", base)
	for k in range(6):
		a = math.pi * k / 3 + math.pi / 2
		m = bt.frame((s * 1.425, iy, iz), (0, math.cos(a), math.sin(a)), (0, -s * math.sin(a), s * math.cos(a)), (s, 0, 0))
		for e in (-1, 1):  # ridged spoke: two faces
			q = [(0.07, 0.0, 0.035), (0.255, 0.0, 0.022), (0.255, e * 0.024, 0.0), (0.07, e * 0.036, 0.0)]
			n.bm.faces.new([n.bm.verts.new(m @ Vector(v)) for v in (q if e < 0 else q[::-1])][::-1]).material_index = bt.pid(base)
	pz.lathe_x(n, [(0.050, 0.0), (0.105, 0.006), (0.118, 0.050), (0.118, 0.110)], s * 1.500, s, iy, iz, 12, [dk, base, base], base, None)
	pz.cyl(n, (s * 1.40, iy, iz), (s * 0.92, iy, iz), 0.085, 8, "steel_dark", False)
	# small guide roller behind the sprocket
	pz.lathe_x(n, [(0.045, 0.0), (0.082, 0.012), (0.082, 0.20)], s * 1.20, s, 2.463, 1.062, 12, [base, rub], dk, "steel_dark")


# ----------------------------------------------------------------------------------------------- markings

def markings(nodes):
	d = pz.Decals()
	hull, tur = nodes["Hull"], nodes["Turret"]
	num = {"text": SPEC["paint"]["number"], "fill": "black", "outline": "white", "height": 0.27}
	for s in (-1, 1):
		d.cross(hull, side_frame(s, -0.63 if s > 0 else -1.255, 1.685) @ at(0, 0, 0.003), 0.27)
		d.number(tur, turret_side_frame(s, -0.17, 2.302) @ at(0, 0, 0.004), num)
	p, q = Vector((0, -1.410, T_BASE)), Vector((0, -1.063, T_TOP))
	v = (q - p).normalized()
	u = Vector((1, 0, 0))
	z = 2.50
	d.number(tur, bt.frame(p + (q - p) * ((z - T_BASE) / (T_TOP - T_BASE)) + Vector((-0.30, 0, 0)) + u.cross(v) * 0.004, u, v, u.cross(v)), dict(num, height=0.17))


# ----------------------------------------------------------------------------------------------- main

def plate_shade(ob, cfg):
	"""Value per plate instead of a height gradient: roof and deck, fittings on them, glacis (readability, spec.json)."""
	me = ob.data
	col = me.color_attributes["Col"]
	k = math.hypot(1.0, M["glacis_run"])
	gn = Vector((0, 1 / k, M["glacis_run"] / k))
	for p in me.polygons:
		c, nn = p.center, p.normal
		if c.z > ROOF - 0.012 and c.y > -3.17:
			f = cfg["roof"] if c.z < ROOF + 0.0135 or nn.z < 0.9 else cfg["roof_fittings"]
		elif nn.dot(gn) > 0.995 and abs((Vector((0, glacis_y(c.z), c.z)) - Vector((0, c.y, c.z))).length) < 0.02:
			f = cfg["glacis"]
		else:
			continue
		for li in p.loop_indices:
			q = col.data[li].color
			col.data[li].color = (q[0] * f, q[1] * f, q[2] * f, q[3])


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--out", default="assets/models/tanks/opus56_panther.glb")
	ap.add_argument("--blend", default=None)
	args = ap.parse_args(argv)
	pz.deterministic()
	pal = bt.Palette(bt.resolve(bt.load_json(SPEC["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	tmp = tempfile.mkdtemp(prefix="opus56_panther_")
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(tmp, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(tmp, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False), "tank_track": bt.make_material("tank_track", trk_img, True)}

	nodes = {"Hull": new_node("Hull"), "Turret": new_node("Turret", origin=RING, camo_shift=SPEC["turret_camo_shift"]),
			 "Gun": new_node("Gun", origin=TRUN, camo_shift=SPEC["turret_camo_shift"])}
	build_hull(nodes["Hull"])
	build_turret(nodes["Turret"])
	with proj(nodes["Gun"], 3):
		build_gun(nodes["Gun"])
	pitch = 0.0
	for s, k in ((-1, "L"), (1, "R")):
		nodes["Track" + k] = bt.Node("Track" + k, material="tank_track")
		pitch = build_track(nodes["Track" + k], s)
		nodes["Wheels" + k] = new_node("Wheels" + k, grime=0.92)
		build_wheels(nodes["Wheels" + k], s)
	markings(nodes)

	obs = {}
	paint = bt.resolve(SPEC["paint"], {})
	for nm, nd in nodes.items():
		pz.canonical_order(nd.bm)
		pc = dict(paint)
		if nm in SPEC["node_camo"]:
			pc["camo"] = SPEC["node_camo"][nm]
		if not nd.explicit_uv:
			assign_uv(nd, pal, pc)
		obs[nm] = bt.finalize(nd, pal, pc, SPEC["shading"], mats)
	for ao in SPEC["vertex_shade"]:
		pz.vertex_shade(obs[ao["node"]], ao)
	plate_shade(obs["Hull"], SPEC["plate_shade"])
	hull = obs["Hull"]
	for nm, ob in obs.items():
		if nm == "Gun":
			ob.parent, ob.location = obs["Turret"], TRUN - RING
		elif nm == "Turret":
			ob.parent, ob.location = hull, RING
		elif nm != "Hull":
			ob.parent = hull
	muz = bpy.data.objects.new("Muzzle", None)
	bpy.context.scene.collection.objects.link(muz)
	muz.parent, muz.location = obs["Gun"], (0.0, M["muzzle_y"] - TRUN.y, 0.0)
	hull["tank_id"] = SPEC["id"]
	hull["track_link_pitch_m"] = round(pitch, 5)
	hull["track_uv_note"] = "TrackL/TrackR: U across the track, V = belt length / link pitch (one link per texture tile); in Godot V grows in the direction the belt moves when driving forward"

	tris = {nm: pz.tri_count(ob) for nm, ob in obs.items()}
	print("TRIS %s total=%d %s" % (SPEC["id"], sum(tris.values()), json.dumps(tris)))
	bpy.context.view_layer.update()
	lo, hi = Vector((9, 9, 9)), Vector((-9, -9, -9))
	for nm, ob in obs.items():
		vv = [ob.matrix_world @ v.co for v in ob.data.vertices]
		a = Vector([min(v[i] for v in vv) for i in range(3)])
		b = Vector([max(v[i] for v in vv) for i in range(3)])
		print("EXTENT %-7s x %.3f..%.3f  y %.3f..%.3f  z %.3f..%.3f" % (nm, a.x, b.x, a.y, b.y, a.z, b.z))
		lo, hi = Vector(map(min, lo, a)), Vector(map(max, hi, b))
	print("LINK pitch %.4f m, %d links per side" % (pitch, M["links"]))
	pub = (("wheel pitch x 7 = ground contact", M["wheel_pitch"] * 7, 3.92), ("width over fenders", 2 * M["fender_hw"], 3.27),
		   ("track width", M["track_x"][1] - M["track_x"][0], 0.66), ("tread", sum(M["track_x"]), 2.61),
		   ("height (cupola hoods)", 2.962, 2.99), ("clearance", M["belly_z"], 0.56), ("wheel diameter", 2 * M["wheel_r"], 0.86),
		   ("gun forward, muzzle -> bins", M["muzzle_y"] + 3.388, 8.66), ("link pitch", pitch, 0.153))
	for nm, v, p in pub:
		print("CHECK %-34s model %.3f published %.3f diff %+.3f %s" % (nm, v, p, v - p, "ok" if abs(v - p) <= max(0.02, p * 0.01) else "WARN"))
	if args.blend:
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	pz.export_glb(args.out)


if __name__ == "__main__":
	main()
