"""panzer_lanes Panther Ausf. G (Sept / Oct 1944) builder -> <id>.glb, <id>_variants.glb and their generated specs.

    blender -b --factory-startup -P <this file>                                    # everything, at its place in the repo
    blender -b --factory-startup -P <this file> -- --out <x.glb> [--variants] [--spec-out <x.json>] [--full] [--blend <x.blend>]

The id is spec.json `id`; all default paths follow from it. The model is described in design/models/<id>/README.md.

Written from scratch from the raw 4-view sheet and museum photos. The main
dimensions are in spec.json `measured`; plates are built on their true planes (side plate, glacis, rear plate, turret
sides), fittings sit in frames on those planes. From the shared code it uses only the generic parts: build_tank.py (Node
primitives, palette, camo, finalize) and build_pz4g.py (lofts, determinism fixes, decal bitmaps, vertex shade, export).

Axes and node contract as build_tank.py: Blender +Y forward, +X right, +Z up, origin on the ground under the hull centre;
Hull (root) > Turret (origin on the ring) > Gun (origin on the trunnion) > Muzzle (empty); TrackL/R, WheelsL/R under
Hull. The build works in the drawing's frame (origin = middle of the drawn hull); at the end the whole tank moves by
spec.json `origin_shift_y` into the game's frame. Deterministic. The palette / track images are written to a scratch folder, not over the shared textures.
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
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402

SPEC = json.load(open(os.path.join(HERE, "spec.json"), encoding="utf-8"))
ID = SPEC["id"]  # the only place that names the model: every default path follows from it
GLB = "assets/models/tanks/%s%s.glb"
SPECS = "assets/source/tanks/specs/%s%s.json"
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


# ----------------------------------------------------------------------------------------------- register of the detail parts

# Every detail part is noted here as it is placed; write_spec() turns the list into specs/<id>.json for the shared tools
# (check_attached.py, texture_bake.py) and seat_check.py. Coordinates are the drawing's; write_spec() adds the origin shift.
REG = []
FULL = ""  # --full: hidden faces kept, for the checkers (never shipped)


def reg_box(node, name, m, size, standoff=None, bevel=0.0):
	"""Note a box part: `m` = frame at its centre."""
	r = m.to_3x3().normalized()
	assert r.determinant() > 0.99, name
	e = r.to_euler("XYZ")
	d = {"name": name, "type": "obox", "c": m.translation.copy(), "size": [round(abs(v), 5) for v in size],
		 "rot": [round(math.degrees(a), 4) + 0.0 for a in e]}
	if bevel:
		d["bevel"] = bevel
	if standoff:
		d["standoff"] = standoff
	REG.append((node.name, d))


def reg_seat(node, name, kind, pts, into, standoff=None):
	"""Note a part that is not a box (round, cast, bent) by the outline it stands on: `into` points into the armour."""
	d = {"name": name, "type": kind, "outline": [Vector(p) for p in pts], "into": Vector(into).normalized()}
	if standoff:
		d["standoff"] = standoff
	REG.append((node.name, d))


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


def fit(node, name, m, c, size, paint="base", bottom=False, standoff=None):
	"""Box standing on a frame's plane; no worn edge, no face against the plate."""
	with no_wear(node):
		(x, y, z), (a, b, h) = c, size
		mm = m @ Matrix.Translation((x, y, z - h / 2))
		reg_box(node, name, m @ Matrix.Translation((x, y, z)), size, standoff)
		return node.loft([(bt.rect(a, b), 0.0), (bt.rect(a, b), h)], mm, paint, paint if bottom or FULL else None, paint)


def box(node, name, lo, hi, paint="base", bottom=False, standoff=None):
	return fit(node, name, Matrix(), [(a + b) / 2 for a, b in zip(lo, hi)], [b - a for a, b in zip(lo, hi)], paint, bottom, standoff)


def block(node, name, c, size, paint="base", m=None, bevel=0.0, standoff=None):
	"""Closed box on a frame (all six faces; the hidden ones go in cull_hidden)."""
	reg_box(node, name, (m if m is not None else Matrix()) @ Matrix.Translation(c), size, standoff, bevel)
	return node.box(c, size, paint, m, bevel)


def patch(node, m, w, h, paint):
	"""Flat dark panel (glass, port) on a frame."""
	return node.flat(bt.rect(w, h), m, paint)


def ringband(node, m, r, w, segs, paint="steel_dark"):
	"""Clamp band round a tube: one open strip."""
	return node.lathe([(r, -w / 2), (r, w / 2)], m, segs, paint)


def prism(node, prof, x0, x1, paint="base", bevel=0.0):
	return node.bevel(pz.prism_x(node, prof, x0, x1, paint), bevel)


def disc(node, name, m, r, h, segs, paint="base", top=None, r1=None, a0=0.0):
	"""Cylinder / cone frustum standing on a frame, open at the bottom."""
	reg_seat(node, name, "lathe", [m @ Vector((x, y, 0)) for x, y in bt.circle(r, segs)], -(m.to_3x3() @ Vector((0, 0, 1))))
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


def slab(node, name, m, poly, h, paint="base", bevel=0.0, top=None, standoff=None):
	"""Flat plate with outline `poly` on a frame, open at the bottom."""
	reg_seat(node, name, "plate", [m @ Vector((x, y, 0)) for x, y in poly], -(m.to_3x3() @ Vector((0, 0, 1))), standoff)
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
		box(n, "track_guard_ledge", (min(s * xi, s * xo), y0, lz - 0.012), (max(s * xi, s * xo), y1, lz + 0.012), bottom=True)
		for y in SKIRT_HOOKS:
			box(n, "skirt_hook", (min(s * 1.555, s * 1.60), y - 0.035, lz - 0.115), (max(s * 1.555, s * 1.60), y + 0.035, lz - 0.012), bottom=True,
				standoff="skirt hook, hangs from the track guard ledge")
		# front mudguard: curved sheet over the track, three pressed ribs
		mg = MUDGUARD
		with proj(n, 3):
			xs = sorted((s * (fw - 0.004), s * (xo - 0.016)))  # the lip closes it outside
			pz.strip_x(n, mg, 0.022, xs[0], xs[1])
			mudguard_ribs(n, s)
		# rolled outer lip of the mudguard
		with proj(n, 3):
			prism(n, MUDGUARD + [(2.70, 1.49), (2.94, 1.465), (3.11, 1.41), (3.24, 1.325), (3.32, 1.225)],
				  min(s * (xo - 0.016), s * xo), max(s * (xo - 0.016), s * xo))
	with proj(n, 3):
		build_front(n)
		build_roof(n)
		build_deck(n)
	with proj(n, 2):
		build_rear(n)
	with proj(n, 1):
		build_side_gear(n)


MUDGUARD = [(3.356, 1.254), (3.285, 1.36), (3.14, 1.452), (2.95, 1.511), (2.70, 1.536)]


def mudguard_ribs(n, s):
	"""Three low pressed ribs, each one strip: the cross-sections stand in the bisecting planes of the sheet's bends and are
	shared by the steps on both sides, so nothing opens at a bend."""
	pl = [Vector(p) for p in (MUDGUARD[0], MUDGUARD[1], MUDGUARD[2], MUDGUARD[3], (2.80, 1.526))]
	h, hw = 0.013, 0.021
	for x in (1.10, 1.29, 1.48):
		rows = []
		for i, p in enumerate(pl):
			ts = [(b - a).normalized() for a, b in zip(pl, pl[1:])][max(i - 1, 0):i + 1]
			nn = [Vector((-t.y, t.x)) * (1 if -t.y > 0 else -1) for t in ts]
			k = (nn[0] + nn[-1]).normalized()
			lift = 0.0015 if i == len(pl) - 1 else h
			foot, crest = p - k * 0.003, p + k * (lift / k.dot(nn[0]))
			rows.append([n.bm.verts.new((s * x + dx, q.x, q.y)) for dx, q in ((-hw, foot), (0, crest), (hw, foot))])
		faces = []
		for r0, r1 in zip(rows, rows[1:]):
			for j in (0, 1):
				faces.append(n.bm.faces.new([r0[j], r0[j + 1], r1[j + 1], r1[j]]))
		faces.append(n.bm.faces.new(rows[0]))  # blunt front end at the sheet's edge
		n.bm.normal_update()
		out = Vector((0, 0.45, 0.9))
		for f in faces[:-1]:
			f.material_index = bt.pid("base")
			if f.normal.dot(out) < 0:
				f.normal_flip()
		faces[-1].material_index = bt.pid("base")
		if faces[-1].normal.y < 0:
			faces[-1].normal_flip()


def build_front(n):
	# Kugelblende: cast blister for the hull MG, radio operator's (right) side; steeper towards the front
	m = glacis_frame(0.51, 1.655)
	rings = []
	for r, h, dv in ((0.270, -0.01, 0.0), (0.256, 0.045, -0.006), (0.205, 0.108, -0.026), (0.110, 0.148, -0.05)):
		rings.append([m @ Vector((r * math.cos(2 * math.pi * k / 16), dv + r * math.sin(2 * math.pi * k / 16) * (1.0 if h < 0.05 else 0.97), h)) for k in range(16)])
	pz.loft3(n, rings, "base", False, True)
	reg_seat(n, "bow_mg_blister", "convex", rings[0], -(m.to_3x3() @ Vector((0, 0, 1))))
	y, z = glacis_y(1.60) + 0.155, 1.655  # the opening in the blister's steep front, and the MG 34 barrel
	with no_wear(n):
		fm = bt.frame((0.51, y - 0.022, z - 0.006), (-1, 0, 0), Vector((0, -0.34, 0.94)).normalized(), Vector((0, 0.94, 0.34)).normalized())
		slab(n, "bow_mg_opening_lip", fm @ at(0, 0, -0.03), rounded(0.092, 0.060, 0.03, 2), 0.045, "base")
		n.flat(rounded(0.070, 0.042, 0.022, 2), fm @ at(0, 0, 0.0163), "grille")  # the dark opening
		reg_seat(n, "bow_mg_barrel", "lathe", [(0.51 + a, y - 0.05, z + b) for a, b in bt.circle(0.024, 8)], (0, -1, 0))
		pz.cyl(n, (0.51, y - 0.05, z), (0.51, y + 0.155, z + 0.012), 0.024, 8, "steel_dark")
		pz.cyl(n, (0.51, y + 0.155, z + 0.012), (0.51, y + 0.27, z + 0.018), 0.014, 6, "steel_dark")
	# Bosch headlight on its stalk, left mudguard
	with no_wear(n):
		reg_seat(n, "headlight_foot", "cyl", [(-1.233 + x, 2.86 + y, 1.51) for x, y in bt.circle(0.070, 8)], (0, 0, -1))
		reg_seat(n, "headlight_cable", "tube", [(-1.16, 2.84, 1.514), (-0.99, glacis_y(1.60) - 0.02, 1.60)], (0, 0, -1), "conduit from the mudguard to the glacis, held at the lamp foot and the glacis")
		pz.cyl(n, (-1.233, 2.86, 1.51), (-1.233, 2.86, 1.545), 0.070, 8)
		pz.cyl(n, (-1.233, 2.86, 1.53), (-1.233, 2.86, 1.64), 0.026, 6)
		lm = bt.axis_frame((-1.233, 2.775, 1.712), (0, 1, 0))
		reg_seat(n, "headlight_stalk", "lathe", [(-1.233 + a, 2.86 + b, 1.64) for a, b in bt.circle(0.026, 6)], (0, 0, 1))
		n.lathe([(0.040, 0.0), (0.082, 0.035), (0.090, 0.135), (0.074, 0.138)], lm, 12, "base", "base", "steel_dark")
		tube(n, [(-1.16, 2.84, 1.514), (-1.02, 2.76, 1.60), (-0.99, glacis_y(1.60) - 0.02, 1.60)], 0.012, 3, "steel_dark")
		patch(n, lm @ at(0, 0, 0.140), 0.10, 0.022, "glass")


def build_roof(n):
	z = ROOF
	# bolted plate over the drive with the two crew hatches
	slab(n, "drive_cover_plate", at(0, 1.442, z), rounded(1.028, 0.398, 0.15), 0.014)
	for s in (-1, 1):
		slab(n, "crew_hatch", at(s * 0.502, 1.575, z + 0.014), rounded(0.283, 0.191, 0.085, 2), 0.030)
		for dy in (-0.075, 0.075):  # hinges outboard, grab handle inboard
			box(n, "crew_hatch_hinge_arm", (min(s * 0.755, s * 0.90), 1.575 + dy - 0.03, z + 0.0139), (max(s * 0.755, s * 0.90), 1.575 + dy + 0.03, z + 0.066))
		box(n, "crew_hatch_hinge", (min(s * 0.775, s * 0.835), 1.46, z + 0.0139), (max(s * 0.775, s * 0.835), 1.69, z + 0.058))
		handle(n, "crew_hatch_handle", (s * 0.29, 1.50, z + 0.04), (s * 0.29, 1.65, z + 0.04), 0.045)
		handle(n, "roof_grab_rail", (s * 1.205, 1.50, z), (s * 1.205, 1.64, z), 0.075, 0.016)
	# driver's traversing periscope with its rain hood (left), fixed periscope (right)
	reg_seat(n, "driver_periscope_hood", "convex", [(x, y, z - (y - M["glacis_top_y"]) / M["glacis_run"] - 0.003) for x, y in ((-0.678, 2.255), (-0.428, 2.255), (-0.440, 2.190), (-0.666, 2.190))], (0, 0, -1))
	disc(n, "driver_periscope_ring", at(-0.553, 2.035, z - 0.01), 0.150, 0.036, 16)
	with no_wear(n):
		n.bevel(n.convex([(x, y, zz) for x0, y, z0, z1 in ((0.075, 1.95, z + 0.02, z + 0.085), (0.075, 2.13, z + 0.02, z + 0.105),
														   (0.125, 2.255, z - (2.255 - M["glacis_top_y"]) / M["glacis_run"] - 0.004, z + 0.105)) for x in (-0.553 - x0, -0.553 + x0) for zz in (z0, z1)]), 0)
	patch(n, bt.frame((-0.553, 2.2565, z + 0.054), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), 0.20, 0.060, "glass")
	rm = at(0.905, 2.0, z) @ Matrix.Rotation(math.radians(-50), 4, "Z")
	fit(n, "radio_operator_periscope", rm, (0, 0, 0.03), (0.21, 0.11, 0.06))
	patch(n, rm @ bt.frame((0, 0.0565, 0.035), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), 0.15, 0.03, "glass")
	# gun travel lock: folded down behind its bracket (raised on the sheet; the gun has to turn in the game)
	with no_wear(n):
		reg_seat(n, "travel_lock_bracket", "convex", [(x, y, z - 0.02) for x, y in ((-0.262, 2.045), (0.262, 2.045), (0.262, 2.15), (-0.262, 2.15))], (0, 0, -1))
		n.bevel(n.convex([(x, y, zz) for x0, zz in ((0.262, z - 0.02), (0.205, z + 0.105)) for x in (-x0, x0) for y in (2.045, 2.15)]), 0.010)
		for s in (-1, 1):
			block(n, "travel_lock_arm", (s * 0.082, 1.955, z + 0.068), (0.040, 0.21, 0.034), standoff="travel lock folded down: hinged on the bracket's cross tube")
		block(n, "travel_lock_yoke", (0, 1.85, z + 0.068), (0.205, 0.045, 0.038), standoff="travel lock folded down: end of its two arms")
	reg_seat(n, "travel_lock_tube", "lathe", [(e * 0.200, 2.098, z + 0.088) for e in (-1, 1)], (0, 0, -1))
	pz.cyl(n, (-0.245, 2.098, z + 0.088), (0.245, 2.098, z + 0.088), 0.024, 6, "steel_dark")
	# ring collar under the turret
	n.lathe([(0.985, 0.002), (0.955, 0.020)], at(RING.x, RING.y, z), 20, "grille")


def handle(n, name, a, b, h, r=0.011, up=None, paint="base"):
	"""Bent grab handle from a to b standing h off its plate; its two feet are what has to sit."""
	a, b = Vector(a), Vector(b)
	up = Vector(up) if up is not None else Vector((0, 0, 1))
	reg_seat(n, name, "tube", [a, b], -up)
	d = (b - a) * 0.12
	with no_wear(n):
		tube(n, [a, a + up * h + d * 0.3, b + up * h - d * 0.3, b], r, 3, paint, False)


def grille(n, x0, x1, y0, y1):
	"""Air intake: raised frame, dark well, lengthwise armour slats."""
	z = ROOF
	f = 0.032
	box(n, "air_intake_well", (x0 + f, y0 + f, z), (x1 - f, y1 - f, z + 0.008), "grille")
	for lo, hi in (((x0, y0), (x1, y0 + f)), ((x0, y1 - f), (x1, y1)), ((x0, y0 + f), (x0 + f, y1 - f)), ((x1 - f, y0 + f), (x1, y1 - f))):
		box(n, "air_intake_frame", (lo[0], lo[1], z - 0.01), (hi[0], hi[1], z + 0.022))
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
	slab(n, "engine_deck_panel", at(0, -2.242, z), bt.rect(1.095, 1.731), 0.012)
	slab(n, "engine_hatch", at(0, -1.931, z + 0.012), rounded(0.375, 0.505, 0.10, 2), 0.012)
	for x in (-0.178, 0.182):
		reg_seat(n, "engine_hatch_vent", "lathe", [(x + a, -2.052 + b, z + 0.022) for a, b in bt.circle(0.120, 14)], (0, 0, -1))
		n.lathe([(0.120, 0.022), (0.166, 0.066), (0.158, 0.098)], at(x, -2.052, z), 14, ["grille", "base"], None, "base")
	for y in (-1.80, -2.245):  # hatch hinges, right edge
		box(n, "engine_hatch_hinge", (0.335, y - 0.065, z + 0.010), (0.47, y + 0.065, z + (0.024 if y > -2 else 0.060)))
	for x, r in ((0.302, 0.130), (-0.310, 0.150)):
		disc(n, "filler_cap", at(x, -2.78, z + 0.012), r, 0.034, 14, r1=r - 0.022)
		disc(n, "filler_cap_bolt", at(x, -2.78, z + 0.046), 0.030, 0.014, 6, "steel_dark")
	disc(n, "coolant_cap", at(0, -2.59, z + 0.012), 0.132, 0.045, 12, r1=0.115)
	disc(n, "coolant_cap_top", at(0, -2.59, z + 0.057), 0.078, 0.004, 10, "steel_dark")
	handle(n, "engine_hatch_handle", (-0.30, -2.35, z + 0.022), (-0.30, -2.08, z + 0.022), 0.074)
	for s in (-1, 1):
		xa, xb = (0.565, 1.238) if s > 0 else (-1.238, -0.565)
		grille(n, xa, xb, -1.575, -1.278)
		grille(n, xa, xb, -2.925, -2.645)
	# right fan: armoured ring and grating
	fan(n, 0.862, -2.097, z, 0.045)
	# left fan: the crew-compartment heater's raised tower with its duct towards the centre panel (late 1944)
	cx, cy, h = -0.862, -2.097, 0.205
	# front of the duct cut back up to 10 cm from the sheet: the mantlet's chin corners sweep past at r 1.72; the round part stays
	# whole there, so the fan ring stands on it all round
	outline = [(cx + r_ * math.cos(math.radians(a)), cy + r_ * math.sin(math.radians(a))) for a in range(45, 271, 15) for r_ in (0.343 if a < 75 else 0.345,)]
	outline += [(cx + 0.42, cy - 0.345), (cx + 0.455, cy - 0.30), (cx + 0.455, cy + 0.172)]
	reg_seat(n, "crew_heater_tower", "plate", [(x, y, z) for x, y in outline], (0, 0, -1))
	n.bevel(n.loft([(outline, 0.0), (outline, h)], at(0, 0, z), "base", None, "base"), 0.014)
	fan(n, cx, cy, z + h - 0.014, 0.032, 0.322, 24, 0.0)  # same 15 deg facets as the tower, 1 cm inside its rim: an even edge
	fit(n, "heater_duct_flap", at(cx + 0.462, cy - 0.07, z + h - 0.06), (0, 0, 0), (0.04, 0.40, 0.07), bottom=True)
	# lifting lugs
	for s in (-1, 1):
		handle(n, "deck_lifting_eye", (s * 1.20, -3.04, z), (s * 1.05, -3.04, z), 0.065, 0.015)
	# antenna pot and rod, left, in front of the fan tower
	disc(n, "antenna_base", at(-1.065, -1.705, z), 0.088, 0.034, 10)
	disc(n, "antenna_pot", at(-1.065, -1.705, z + 0.034), 0.045, 0.080, 8, r1=0.034)
	reg_seat(n, "antenna_rod", "lathe", [(-1.065 + a, -1.705 + b, z + 0.11) for a, b in bt.circle(0.011, 3)], (0, 0, -1))
	pz.cyl(n, (-1.065, -1.705, z + 0.11), (-1.065, -1.705, z + 1.45), 0.011, 3, "steel_dark", False, 0.005)


def fan(n, x, y, z, h, r=0.340, segs=20, phase=0.5):
	"""Cooling-air outlet: armoured ring, dark well with ribs, centre cap."""
	reg_seat(n, "fan_ring", "lathe", [(x + a, y + b, z) for a, b in bt.circle(r, segs, phase)], (0, 0, -1))
	n.lathe([(r, 0.0), (r - 0.006, h), (0.288, h), (0.286, h - 0.016)], at(x, y, z), segs, ["base", "base", "grille"], None, "grille", phase)
	disc(n, "fan_cap", at(x, y, z), 0.120, h - 0.002, 12)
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
		reg_seat(n, "stowage_bin", "convex", [pts[i] for i in (0, 4, 8, 13, 12, 9)], -(rear_frame(0, 1.5).to_3x3() @ Vector((0, 0, 1))))
		n.bevel(n.convex(pts, dissolve_deg=1.5), 0.012)
		a, b = Vector(R(0.614, 1.652, 0.343)), Vector(R(0.614, 1.775, 0.125))  # lid, on the bin's sloping top
		d = (b - a)
		up = Vector((0, -d.z, -(-d.y))).normalized()
		if up.z < 0:
			up = -up
		lm = bt.frame((a + b) / 2 + Vector((s * 0.212, 0, 0)), (1, 0, 0), up.cross(Vector((1, 0, 0))), up)
		fit(n, "stowage_bin_lid", lm, (0, 0, 0.010), (0.400, d.length - 0.022, 0.024))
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
		reg_seat(n, "exhaust_armour_box", "convex", [bm_ @ Vector(p) for p in ((-0.128, -0.205, 0), (0.128, -0.205, 0), (0.128, 0.175, 0), (-0.128, 0.175, 0))],
				 -(bm_.to_3x3() @ Vector((0, 0, 1))))
		reg_seat(n, "flame_damper_stay", "tube", [(x, rear_y(1.79) + 0.02, 1.79)], (0, 1, 0))
		with no_wear(n):
			n.bevel(n.convex([bm_ @ Vector(p) for p in ((-0.128, -0.205, 0), (0.128, -0.205, 0), (0.128, 0.175, 0), (-0.128, 0.175, 0),
														  (-0.095, -0.165, 0.185), (0.095, -0.165, 0.185), (0.112, 0.165, 0.215), (-0.112, 0.165, 0.215))]), 0.016)
			c0 = Vector((x, -2.962, 1.274))  # starts inside the armour box
			pd = (Vector((x, -3.20, 1.52)) - c0).normalized()
			pf = bt.axis_frame(c0, pd)
			reg_seat(n, "exhaust_pipe", "lathe", [pf @ Vector((a, b, 0)) for a, b in bt.circle(0.066, 10)], -pd)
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
		disc(n, "rear_round_cover", rear_frame(s * 0.665, 0.945), 0.100, 0.020, 10)
		disc(n, "rear_round_cover", rear_frame(s * 0.395, 0.915), 0.072, 0.020, 8)
	# engine access cover with the crank port
	m = rear_frame(0.0, 0.985)
	disc(n, "engine_access_cover", m, 0.252, 0.030, 18, r1=0.240)
	disc(n, "crank_port", m @ at(0.0, -0.03, 0.03), 0.058, 0.022, 10)
	for k in range(6):
		a = math.radians(60 * k + 30)
		fit(n, "access_cover_bolt", m, (0.205 * math.cos(a), 0.205 * math.sin(a), 0.034), (0.034, 0.034, 0.012), "steel_dark")
	# 20 t jack, upright between the exhausts
	jm = rear_frame(0.0, 1.55)
	with no_wear(n):
		block(n, "jack_foot_bracket", (0, -0.265, 0.077), (0.20, 0.050, 0.166), "base", jm)
		reg_seat(n, "jack_body", "lathe", [jm @ Vector((a, -0.24, 0.085 + b)) for a, b in bt.circle(0.066, 10)], -(jm.to_3x3() @ Vector((0, 1, 0))))
		n.lathe([(0.066, -0.24), (0.066, 0.05), (0.050, 0.06), (0.050, 0.20)], jm @ at(0, 0, 0.085) @ Matrix.Rotation(math.radians(-90), 4, "X"), 10, "steel_dark", None, "steel_dark")
		block(n, "jack_head", (0, 0.225, 0.085), (0.13, 0.045, 0.12), "steel_dark", jm, standoff="top claw of the jack, on the jack's ram")
		block(n, "jack_lever", (0.095, -0.02, 0.06), (0.030, 0.36, 0.05), "metal_worn", jm, standoff="lever clipped through the two jack brackets")
		for v in (-0.12, 0.13):
			block(n, "jack_bracket", (0, v, 0.055), (0.20, 0.035, 0.11), "base", jm)
	# towing bracket low in the centre
	with no_wear(n):
		tm = rear_frame(0.0, 0.66)
		block(n, "towing_bracket", (-0.05, 0, 0.05), (0.03, 0.13, 0.10), "base", tm)
		block(n, "towing_bracket", (0.05, 0, 0.05), (0.03, 0.13, 0.10), "base", tm)


def spare_links(n, s, yc, rows):
	"""A hung section of spare track: link plates 0.66 long, two rows, guide horns outward."""
	for r in range(rows):
		m = side_frame(s, yc, 1.775 - 0.137 * r)
		off = 0.040 if r == 0 else 0.046
		fit(n, "spare_track_link", m, (0, 0, off), (0.640, 0.132, 0.034), "track_steel", bottom=True, standoff="spare links hang from the hooks of the rail above, about 2 cm off the plate")
		fit(n, "spare_track_link_cleat", m, (0, -0.030, off + 0.024), (0.600, 0.030, 0.018), "track_steel")
		for x in (-0.19, 0.19):
			b_ = [(x + u, v, off + 0.015) for u, v in ((-0.028, -0.012), (0.028, -0.012), (0.028, 0.062), (-0.028, 0.062))]
			t_ = [(x - 0.017, 0.020, off + 0.082), (x + 0.017, 0.020, off + 0.082)]  # ridge
			vb, vt = ([n.bm.verts.new(m @ Vector(p)) for p in q] for q in (b_, t_))
			for f in ((vb[0], vb[1], vt[1], vt[0]), (vb[2], vb[3], vt[0], vt[1]), (vb[1], vb[2], vt[1]), (vb[3], vb[0], vt[0])):
				n.bm.faces.new(f).material_index = bt.pid("track_steel")


def build_side_gear(n):
	for s in (-1, 1):
		# rail with hooks for the spare links, both sides at the rear
		m = side_frame(s, -2.07, 1.845)
		fit(n, "spare_track_rail", m, (0, 0, 0.040), (1.72, 0.022, 0.022), "steel_dark", bottom=True, standoff="rail for the spare links, carried by five hooks welded to the plate")
		for y in (-1.33, -1.66, -2.03, -2.40, -2.80):
			fit(n, "spare_track_hook", side_frame(s, y, 1.845), (0, 0.004, 0.034), (0.045, 0.05, 0.068))
		spare_links(n, s, -1.835, 2)
		spare_links(n, s, -2.525, 2)
		for y in (2.02, 1.29):  # tool rack uprights
			fit(n, "tool_rack_upright", side_frame(s, y, 1.70), (0, 0, 0.017), (0.030, 0.36, 0.034))
	# left: tube for the gun cleaning rods with end caps and straps
	zc = 1.764
	k = math.hypot(1.0, M["side_lean"])
	off = 0.094
	x = -(side_x(zc) + off / k)
	zt = zc + off * M["side_lean"] / k
	reg_seat(n, "cleaning_rod_tube", "cyl", [side_frame(-1, y, zc) @ Vector((0, -0.045, 0.024)) for y in (-0.60, 0.22, 0.86)], -(side_frame(-1, 0, zc).to_3x3() @ Vector((0, 0, 1))))
	n.lathe([(0.086, 0.0), (0.086, 1.99), (0.075, 2.01)], bt.axis_frame((x, -0.975, zt), (0, 1, 0)), 12, "base", "steel_dark", "base")
	with no_wear(n):
		for y in (-0.60, 0.22, 0.86):
			ringband(n, bt.axis_frame((x, y, zt), (0, 1, 0)), 0.092, 0.045, 12)
			block(n, "cleaning_rod_tube_bracket", (0, -0.135, 0.018), (0.045, 0.20, 0.036), "base", side_frame(-1, y, zc))
		# left tools: shovel, axe, crowbar
		def bar(name, s, y0, y1, z, r, paint, o=0.05):
			f0, f1 = side_frame(s, y0, z) @ Vector((0, 0, o)), side_frame(s, y1, z) @ Vector((0, 0, o))
			reg_seat(n, name, "cyl", [f0, f1], -(side_frame(s, y0, z).to_3x3() @ Vector((0, 0, 1))), "long tool lying in the clips of the tool rack uprights")
			pz.cyl(n, f0, f1, r, 6, paint)
		bar("shovel_handle", -1, 1.62, 2.28, 1.625, 0.020, "wood")
		slab(n, "shovel_blade", side_frame(-1, 1.45, 1.625) @ at(0, 0, 0.035), rounded(0.15, 0.085, 0.045, 2), 0.022, "steel_dark", standoff="shovel blade on its handle, over the rack upright")
		bar("axe_handle", -1, 1.40, 2.10, 1.775, 0.020, "wood")
		fit(n, "axe_head", side_frame(-1, 2.12, 1.760), (0, 0, 0.05), (0.085, 0.17, 0.034), "steel_dark", standoff="axe head on its handle, which lies in the tool rack")
		bar("crowbar", -1, 1.22, 2.20, 1.705, 0.013, "steel_dark", 0.034)
		# right tools: sledge hammer, crowbar, jack block, fire extinguisher, cable cutters
		bar("sledge_handle", 1, 1.36, 2.08, 1.775, 0.021, "wood")
		fit(n, "sledge_head", side_frame(1, 2.10, 1.775), (0, 0, 0.045), (0.10, 0.15, 0.09), "steel_dark")
		bar("crowbar", 1, 1.24, 2.26, 1.690, 0.014, "steel_dark", 0.034)
		bar("fire_extinguisher", 1, 1.52, 2.02, 1.605, 0.032, "steel_dark", 0.045)
		block(n, "jack_block", (0, 0, 0.085), (0.52, 0.20, 0.17), "wood_dark", side_frame(1, 0.845, 1.70), 0.012)
		for y in (0.66, 1.03):
			block(n, "jack_block_strap", (0, 0, 0.0895), (0.035, 0.216, 0.179), "steel_dark", side_frame(1, y, 1.70))
		# right, as on the Saumur tank: cable clipped along the top edge with its eye in front, two loop brackets behind the block
		pts = [side_frame(1, y, z) @ Vector((0, 0, 0.034)) for y, z in ((-1.42, 1.800), (-1.10, 1.838), (0.20, 1.842), (1.30, 1.842), (1.62, 1.822), (1.90, 1.832))]
		reg_seat(n, "tow_cable", "tube", pts, -(side_frame(1, 0, 1.84).to_3x3() @ Vector((0, 0, 1))), "tow cable, held by three clamps and the first spare link hook")
		tube(n, pts, 0.021, 4, "steel_dark")
		fit(n, "tow_cable_eye", side_frame(1, 1.97, 1.832), (0, 0, 0.034), (0.15, 0.07, 0.04), "steel_dark", standoff="eye at the end of the tow cable, held by the cable clamps")
		for y in (-0.62, 0.36, 1.18):
			block(n, "tow_cable_clamp", (0, 0, 0.03), (0.04, 0.07, 0.07), "base", side_frame(1, y, 1.840))
		for y in (-0.25, -1.00):
			a, b = side_frame(1, y, 1.575), side_frame(1, y, 1.800)
			handle(n, "loop_bracket", a @ Vector((0, 0, 0)), b @ Vector((0, 0, 0)), 0.11, 0.016, a.to_3x3() @ Vector((0, 0, 1)))


# ----------------------------------------------------------------------------------------------- hull skirts (kit)

GUN = "kwk42_l70"
KIT = "Kit_schuerzen_hull"
SKIRT_HOOKS = (2.35, 1.66, 0.68, -0.48, -1.65, -2.31)  # brackets under the guard ledge, side view
SKIRT = {  # per plate, front to rear: shift along the hull, bottom edge h, half-width at the bottom edge, roll in degrees
	-1: ((0.000, 0.912, 1.708, 0.15), (0.004, 0.905, 1.710, -0.20), (-0.005, 0.914, 1.703, 0.25), (0.003, 0.908, 1.707, 0.00), (-0.003, 0.903, 1.710, -0.30), (0.002, 0.913, 1.705, 0.20)),
	1: ((-0.002, 0.908, 1.710, -0.20), (0.005, 0.915, 1.704, 0.10), (0.000, 0.904, 1.709, -0.15), (-0.004, 0.911, 1.710, 0.30), (0.004, 0.907, 1.702, 0.00), (-0.003, 0.912, 1.708, -0.25))}


def build_skirts(n):
	"""Six 5 mm Schuerzen a side, hung on the guard ledge. Front and rear view of the sheet: from the ledge's outer edge at h 1.53
	they flare to |x| 1.70-1.71 at h 0.91, no two quite alike. Rear end from the top view (y -2.88); the front end at the start of
	the mudguard after the Overloon tank, so the sprocket stays in view. Hook tongues through slots near the top corners after
	the Bovington plate; the brackets under the ledge hold them off below. Drawn 8 mm thick, so the edge shows close up."""
	y1, y0, t, ztop = 2.70, -2.88, 0.008, 1.546
	pitch = (y1 - y0) / 6
	xe, ze = M["fender_hw"] + 0.0005, M["ledge_z"] + 0.012  # outer top edge of the ledge
	for s in (-1, 1):
		for i, (dy, zb, xb, roll) in enumerate(SKIRT[s]):
			lean = math.atan2(xb - xe - t, ze - zb)
			nn = Vector((s * math.cos(lean), 0, math.sin(lean)))
			u = Vector((0, s, 0))
			h = (ztop - zb) / math.cos(lean)
			mid = Vector((s * (xe + (ze - (ztop + zb) / 2) * math.tan(lean)), y1 - pitch * (i + 0.5) + dy, (ztop + zb) / 2))
			m = bt.frame(mid, u, nn.cross(u), nn) @ Matrix.Rotation(math.radians(roll), 4, "Z")
			fit(n, "skirt_plate", m, (0, 0, t / 2), (pitch - 0.026, h, t), bottom=True, standoff="hull skirt: hangs on the guard ledge by two hook tongues, held off by the bracket below")
			for e in (-1, 1):
				q = (e * (pitch / 2 - 0.085), h / 2 - 0.052)
				patch(n, m @ at(*q, t + 0.0008), 0.036, 0.078, "grille")  # slot
				fit(n, "skirt_hook_tongue", m, (*q, t + 0.004), (0.024, 0.058, 0.020))
			for y in SKIRT_HOOKS:
				if abs(y - mid.y) < pitch / 2:
					xi = xe + (ze - 1.44) * math.tan(lean) + 0.004
					a, b = sorted((s * 1.594, s * xi))
					box(n, "skirt_bracket", (a, y - 0.022, 1.428), (b, y + 0.022, 1.452), bottom=True)


# ----------------------------------------------------------------------------------------------- turret

T_BASE, T_TOP = 1.910, 2.704  # base 2 cm over the roof: the corners sweep over the engine hatch
SHELL = {  # right half, side plate one plane (R2: t_break / t_wide moved in 1 mm); bottom ring, then roof (roof falls 6 cm to the front edge from y 0.064 on)
	"b_front": (1.069, 0.930, T_BASE), "b_wide": (1.2227, -0.7715, T_BASE), "b_rear": (0.764, -1.410, T_BASE),
	"t_front": (0.7455, 0.795, 2.646), "t_break": (0.7851, 0.064, T_TOP), "t_wide": (0.8509, -0.665, T_TOP), "t_rear": (0.5656, -1.063, T_TOP)}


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
	reg_seat(n, "mantlet_rain_sheet", "plate", [(-0.735, 0.79, 2.640), (0.735, 0.79, 2.640)], (0, 0, -1), "rain sheet over the mantlet gap: rear edge under the turret roof edge, front edge free")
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
				# bent-rod loops for branches; seated: 5 mm in the plate, 15 mm proud (R1: a 27 mm high block)
				fit(n, "camouflage_loop", turret_side_frame(s, y, z, rr), (0, 0, 0.005), (0.085, 0.016, 0.020))


def turret_roof(n, cx, cy):
	"""Cast cupola with seven periscope hoods and swing-arm lid, loader's hatch, roof fittings."""
	cm = at(cx, cy, 0)
	reg_seat(n, "cupola", "lathe", [(cx + a, cy + b, 2.694) for a, b in bt.circle(0.462, 26)], (0, 0, -1))
	n.lathe([(0.462, 2.694), (0.455, 2.750), (0.428, 2.835), (0.385, 2.886)], cm, 26, "base", None, "base")
	for k in range(7):
		a = 2 * math.pi * k / 7
		hm = cm @ Matrix.Rotation(-a, 4, "Z")
		reg_seat(n, "cupola_periscope_hood", "convex", [hm @ Vector(p) for p in ((-0.066, 0.272, 2.880), (0.066, 0.272, 2.880), (0.080, 0.392, 2.852), (-0.080, 0.392, 2.852))], (0, 0, -1))
		n.convex([hm @ Vector(p) for p in ((-0.066, 0.272, 2.880), (0.066, 0.272, 2.880), (-0.080, 0.392, 2.852), (0.080, 0.392, 2.852),
											(-0.050, 0.268, 2.932), (0.050, 0.268, 2.932), (-0.070, 0.400, 2.962), (0.070, 0.400, 2.962))])
		patch(n, hm @ bt.frame((0, 0.3985, 2.916), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), 0.106, 0.046, "glass")
	reg_seat(n, "cupola_lid", "lathe", [(cx + a, cy + b, 2.884) for a, b in bt.circle(0.262, 18)], (0, 0, -1))
	n.lathe([(0.262, 2.884), (0.258, 2.926), (0.10, 2.950)], cm, 18, "base", None, "base")
	with no_wear(n):
		block(n, "cupola_lid_arm", (cx - 0.20, cy, 2.952), (0.40, 0.085, 0.032), standoff="swing arm of the lid: from its pivot post on the cupola rim to the lid's centre boss")
		reg_seat(n, "cupola_lid_pivot", "lathe", [(cx - 0.385 + a, cy + b, 2.818) for a, b in bt.circle(0.045, 8)], (0, 0, -1))
		pz.cyl(n, (cx - 0.385, cy, 2.818), (cx - 0.385, cy, 2.990), 0.045, 8)  # foot sunk in the rounded shoulder
		reg_seat(n, "cupola_lid_boss", "lathe", [(cx + a, cy + b, 2.94) for a, b in bt.circle(0.040, 8)], (0, 0, -1))
		pz.cyl(n, (cx, cy, 2.94), (cx, cy, 2.985), 0.040, 8)
	# loader's hatch with its bullet-splash arc and handle
	lz = roof_z(0.262)
	lm = at(0.374, 0.262, lz) @ Matrix.Rotation(-math.atan2(0.058, 0.731), 4, "X")  # lies in the falling front part of the roof
	disc(n, "loader_hatch", lm, 0.226, 0.030, 20, r1=0.216)
	with no_wear(n):
		arc = [(0.262 * math.cos(math.radians(a)), 0.262 * math.sin(math.radians(a))) for a in range(0, 181, 30)]
		for p, q in zip(arc, arc[1:]):
			mid = Vector(((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, 0.018))
			fit(n, "loader_hatch_splash_guard", lm @ at(*mid) @ Matrix.Rotation(math.atan2(q[1] - p[1], q[0] - p[0]), 4, "Z"), (0, 0, 0), (math.dist(p, q) + 0.004, 0.022, 0.036))
		fit(n, "loader_hatch_hinge", lm, (0, -0.235, 0.019), (0.20, 0.07, 0.050))
	handle(n, "loader_hatch_handle", lm @ Vector((-0.06, 0.05, 0.03)), lm @ Vector((0.06, 0.05, 0.03)), 0.04)
	# Nahverteidigungswaffe, loader's periscope, roof periscope hood, cupola sight vane
	disc(n, "close_defence_weapon", at(0.613, -0.600, T_TOP), 0.122, 0.026, 16, r1=0.112)
	disc(n, "close_defence_weapon_cap", at(0.613, -0.600, T_TOP + 0.026), 0.045, 0.018, 8, "steel_dark")
	pm = at(0.003, 0.090, roof_z(0.09))
	fit(n, "loader_periscope", pm, (0, 0, 0.022), (0.215, 0.125, 0.054))
	patch(n, pm @ bt.frame((0, 0.064, 0.030), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), 0.16, 0.026, "glass")
	fit(n, "roof_periscope_hood", at(0.560, -0.170, T_TOP) @ Matrix.Rotation(math.radians(-14), 4, "Z"), (0, 0, 0.012), (0.11, 0.19, 0.026))
	fit(n, "sight_vane", at(-0.300, 0.02, T_TOP), (0, 0, 0.045), (0.09, 0.022, 0.09), "steel_dark")
	# lifting eyes
	for x, y in ((-0.585, 0.63), (0.585, 0.63), (0.70, -0.40), (0.02, -0.965)):
		a = 0.055
		z = roof_z(y) - 0.004
		handle(n, "turret_lifting_eye", (x - a, y, z), (x + a, y, z), 0.075, 0.016)


def turret_rear(n):
	"""Round escape hatch with its splash guard and handle, pistol port."""
	p, q = Vector((0, -1.410, T_BASE)), Vector((0, -1.063, T_TOP))
	v = (q - p).normalized()
	u = Vector((1, 0, 0))
	nn = u.cross(v)

	def rf(x, z):
		return bt.frame(p + (q - p) * ((z - T_BASE) / (T_TOP - T_BASE)) + u * x, u, v, nn)
	hm = rf(0.264, 2.315)
	disc(n, "escape_hatch", hm, 0.250, 0.024, 20, r1=0.240)
	with no_wear(n):
		arc = [(0.272 * math.cos(math.radians(a)), 0.272 * math.sin(math.radians(a))) for a in range(0, 181, 30)]
		for a_, b_ in zip(arc, arc[1:]):
			mid = at((a_[0] + b_[0]) / 2, (a_[1] + b_[1]) / 2, 0.016)
			fit(n, "escape_hatch_splash_guard", hm @ mid @ Matrix.Rotation(math.atan2(b_[1] - a_[1], b_[0] - a_[0]), 4, "Z"), (0, 0, 0), (math.dist(a_, b_) + 0.004, 0.020, 0.032))
	handle(n, "escape_hatch_handle", hm @ Vector((-0.11, 0.09, 0.02)), hm @ Vector((0.11, 0.09, 0.02)), 0.05, 0.012, nn)
	disc(n, "escape_hatch_bolt", hm @ at(0, 0, 0.024), 0.030, 0.010, 8, "steel_dark")
	disc(n, "pistol_port", rf(-0.085, 2.325), 0.042, 0.045, 8, r1=0.034)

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
	# collar: round in front, its rear edge follows the curved mantlet 1.2 cm under the surface all round
	segs = 16
	circ = [Vector((math.cos(a), math.sin(a))) for a in (2 * math.pi * (k + 0.5) / segs for k in range(segs))]

	def mantlet_y(z):
		for (ya, za), (yb, zb) in zip(outer, outer[1:]):
			if za <= z <= zb and zb - za > 0.02:
				return ya + (yb - ya) * (z - za) / (zb - za)
		raise ValueError(z)
	rear = []
	for c in circ:
		q = Vector((c.x * 0.230, 0, tz + c.y * 0.230))
		rear.append(Vector((q.x, mantlet_y(q.z) - 0.012, q.z)))
	reg_seat(n, "gun_collar", "lathe", rear, (0, -1, 0))
	pz.loft3(n, [rear] + [[Vector((c.x * r, y, tz + c.y * r)) for c in circ] for r, y in ((0.222, 1.345), (0.190, 1.415), (0.176, 1.474), (0.112, 1.480))],
			 "base", False, False)
	# tube (true taper), brake collar, first baffle
	n.lathe([(0.112, 1.480), (0.112, 1.522), (0.094, 1.524), (0.0655, 4.806), (0.076, 4.808),
			 (0.077, 4.920), (0.113, 5.085), (0.122, 5.110), (0.122, 5.140), (0.100, 5.150)], m, 16, "base", None, "grille")
	# two-chamber muzzle brake: the front chamber is open to both sides between an upper and a lower web; the rear chamber's ports
	# are dark patches on the cone; front baffle with the bore
	with no_wear(n):
		for e in (-1, 1):
			web = [(-0.046, e * 0.101), (0.046, e * 0.101), (0.086, e * 0.070), (-0.086, e * 0.070)]  # inside the baffle rings
			pz.loft3(n, [[Vector((x, y, tz + z)) for x, z in web] for y in (5.142, 5.290)], "base", False, False)
		for s in (-1, 1):
			ports = []  # rear chamber: a port widening towards the muzzle, wrapped on the cone
			for y, r, angs in ((4.968, 0.0935, (-16, -6, 6, 16)), (5.078, 0.1175, (-34, -11.25, 11.25, 34))):
				ports.append([Vector((s * r * math.cos(math.radians(t)), y, tz + r * math.sin(math.radians(t)))) for t in angs])
			for k in (0, 1, 2):
				q = [ports[0][k], ports[1][k], ports[1][k + 1], ports[0][k + 1]]
				if (q[1] - q[0]).cross(q[2] - q[0]).x * s < 0:
					q = q[::-1]
				n.bm.faces.new([n.bm.verts.new(v) for v in q]).material_index = bt.pid("grille")
	n.lathe([(0.114, 5.288), (0.114, 5.325), (0.106, M["muzzle_y"]), (0.052, M["muzzle_y"]), (0.048, 5.31)], m, 16,
			["base", "base", "steel_dark", "grille"], "grille", "grille")
	# sight aperture (gunner, left) and coaxial MG (right)
	with no_wear(n):
		for x, r in ((-0.390, 0.040), (0.490, 0.036)):
			mm = bt.axis_frame((x, 1.290, 2.352), Vector((0, 1, 0.10)))
			reg_seat(n, "gunner_sight_aperture" if x < 0 else "coaxial_mg_aperture", "lathe", [mm @ Vector((a, b, 0)) for a, b in bt.circle(r + 0.012, 10)], (0, -1, 0))
			n.lathe([(r + 0.012, 0.0), (r + 0.010, 0.030), (r, 0.026)], mm, 10, "base", None, "grille")
		reg_seat(n, "coaxial_mg_barrel", "lathe", [(0.490 + a, 1.30, 2.352 + b) for a, b in bt.circle(0.013, 6)], (0, -1, 0))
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
	flat_run = [i for i in range(N - 1) if abs(P[i].y - P[i + 1].y) < 1e-6 and P[i].y < 0.2]  # links lying flat on the ground
	step = {}  # first link of a group -> links in it; the others get no plate faces of their own
	for g in range(0, len(flat_run), 4):
		grp = flat_run[g:g + 4]
		if grp[-1] - grp[0] == len(grp) - 1:
			step.update({i: 0 for i in grp})
			step[grp[0]] = len(grp)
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
		k = step.get(i, 1)
		if k:
			pk, ok, vk = P[(i + k) % N], O[(i + k) % N], i + k
			oriented([(xa, *p0), (xb, *p0), (xb, *pk), (xa, *pk)], [(0, v0), (1, v0), (1, vk), (0, vk)], (0, -nn.x, -nn.y))
			oriented([(xb, *o0), (xb, *ok), (xb, *pk), (xb, *p0)], [(0.0, v0), (0.0, vk), (0.06, vk), (0.06, v0)], (s, 0, 0))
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
		if abs(nn.x) > 0.25:  # hull-side end of the cleat: seen past the nose and the tail
			oriented(L, uvd, (-s, 0, 0))
		# guide horn between the outer two wheel rows (the real link's loop as a solid wedge)
		pm = (p0 + p1) / 2
		wrap = math.dist(pm, M["sprocket"]) < 0.40  # there the horns run behind the outer toothed ring
		if (pm.y > 0.93 or pm.x > 2.35 or pm.x < -1.95) and not wrap:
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


def plate_with_holes(n, outer, holes, c, s, w):
	"""Flat plate seen from outside, outline `outer` and `holes` in (y, z) round c: face at c.x, rim w deep (0 = none); no back face."""
	loops = [[Vector((y, z, 0)) for y, z in outer]] + [[Vector((y, z, 0)) for y, z in h[::-1]] for h in holes]
	flat = [p for lp in loops for p in lp]
	face = [n.bm.verts.new((c[0], c[1] + p.x, c[2] + p.y)) for p in flat]
	for t in tessellate_polygon(loops):
		a, b, d = (flat[i] for i in t)
		t = t if (b - a).cross(d - a).z * s > 0 else t[::-1]
		n.bm.faces.new([face[i] for i in t]).material_index = bt.pid("base")
	if not w:
		return
	k = len(outer)
	back = [n.bm.verts.new(v.co - Vector((s * w, 0, 0))) for v in face[:k]]
	for i in range(k):
		j = (i + 1) % k
		vs = [face[i], back[i], back[j], face[j]]
		n.bm.faces.new(vs if s > 0 else vs[::-1]).material_index = bt.pid("base")


def build_wheels(n, s):
	z = M["wheel_z"]
	r = M["wheel_r"]
	base, rub, dk = "base", "rubber", "steel_dark"
	# dished steel disc, tyre, hub flange with bolts, domed cap; outer axles (2, 4, 6, 8) stand in front of the inner ones
	# (the tyre is its own ring, so its shading stays apart from the dish)
	front, front_tyre = [(0.158, 0.052), (0.182, 0.084), (0.352, 0.002)], [(0.352, 0.002), (r, 0.0), (r, 0.104)]
	back, back_tyre = [(0.130, 0.0502), (0.352, 0.006)], [(0.352, 0.006), (r, 0.004), (r, 0.104)]

	def hub(xo, xf, y, k):
		pz.lathe_x(n, [(0.052, -0.012), (0.084, 0.052)], s * xo, s, y, z, 12, base, base, None)
		for a in (2 * math.pi * (i + 0.5) / k for i in range(k)):
			n.flat([(0.121 * math.cos(a) + u, 0.121 * math.sin(a) + v) for u, v in bt.rect(0.026, 0.026)],
				   bt.frame((s * xf, y, z), (0, s, 0), (0, 0, 1), (s, 0, 0)), dk)
	for i in range(8):
		y = M["wheel_y0"] - i * M["wheel_pitch"]
		if i % 2:
			pz.lathe_x(n, front, s * 1.587, s, y, z, 20, base, base, None)
			pz.lathe_x(n, front_tyre, s * 1.587, s, y, z, 20, rub, None, dk)  # dark back: seen under the hull from low angles
			hub(1.587, 1.587 - 0.049, y, 8)
			if i == 7:  # its inner disc, seen past the idler
				pz.lathe_x(n, [(r, 0.0), (r, 0.104)], s * 1.122, s, y, z, 14, rub, rub, dk)
		else:
			pz.lathe_x(n, back, s * 1.462, s, y, z, 16, base, base, None)
			pz.lathe_x(n, back_tyre, s * 1.462, s, y, z, 16, rub, None, dk)
			hub(1.462, 1.462 - 0.047, y, 8)
			if i == 0:
				pz.lathe_x(n, [(r, 0.0), (r, 0.104)], s * 1.270, s, y, z, 14, rub, None, "steel_dark")
	# front sprocket: toothed ring on a six-spoked face, inner ring, big domed hub; final drive housing behind it
	sy, sz = M["sprocket"]
	nt = 17
	o = []  # short blunt teeth (tips on the measured 0.392) on a ring that runs through from r 0.30 to 0.352
	for k in range(nt):
		for da, rr in ((-0.115, 0.352), (-0.070, 0.392), (0.070, 0.392), (0.115, 0.352)):
			a = 2 * math.pi * k / nt + da
			o.append((rr * math.cos(a), rr * math.sin(a)))
	opening = [(0.158, -0.022), (0.234, -0.084), (0.264, -0.091), (0.289, -0.072), (0.300, 0.0), (0.289, 0.072), (0.264, 0.091), (0.234, 0.084), (0.158, 0.022)]
	holes = []  # six rounded openings between the spokes (sheet, side view; Bovington)
	for k in range(6):
		ca, sa = math.cos(math.pi * k / 3), math.sin(math.pi * k / 3)
		holes.append([(u * ca - v * sa, u * sa + v * ca) for u, v in opening])
	plate_with_holes(n, o, holes, (s * 1.457, sy, sz), s, 0.034)
	rim = [(0.302 * math.cos(math.pi * k / 6), 0.302 * math.sin(math.pi * k / 6)) for k in range(12)]
	plate_with_holes(n, o, [rim], (s * (1.457 - 0.034), sy, sz), -s, 0.0)  # back of the toothed ring
	pz.lathe_x(n, [(0.350, 0.0), (0.350, 0.05)], s * 1.175, s, sy, sz, 14, base, base, base)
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
	pz.lathe_x(n, [(0.045, 0.0), (0.082, 0.012), (0.082, 0.20)], s * 1.20, s, 2.463, 1.062, 10, [base, rub], dk, "steel_dark")


# ----------------------------------------------------------------------------------------------- markings

DECAL = 0.0012  # preview decals 1.2 mm off the plate (rule: at most 1.5); the bake replaces them by paint


def marking_list():
	"""The markings with their true places on the plates, in the drawing's frame: one list for the preview decals and the spec."""
	crosses, numbers = [], []
	paint = {"text": SPEC["paint"]["number"], "fill": "black", "outline": "white"}
	for s in (-1, 1):
		crosses.append(("Hull", side_frame(s, -0.63 if s > 0 else -1.255, 1.685), {"size": 0.27}))
		numbers.append(("Turret", turret_side_frame(s, -0.17, 2.302), dict(paint, height=0.27)))
	p, q = Vector((0, -1.410, T_BASE)), Vector((0, -1.063, T_TOP))
	v = (q - p).normalized()
	u = Vector((1, 0, 0))
	numbers.append(("Turret", bt.frame(p + (q - p) * ((2.50 - T_BASE) / (T_TOP - T_BASE)) + Vector((-0.30, 0, 0)), u, v, u.cross(v)), dict(paint, height=0.17)))
	return crosses, numbers


def markings(nodes):
	d = pz.Decals()
	crosses, numbers = marking_list()
	for nm, m, k in crosses:
		d.cross(nodes[nm], m @ at(0, 0, DECAL), k["size"])
	for nm, m, k in numbers:
		d.number(nodes[nm], m @ at(0, 0, DECAL), k)


# ----------------------------------------------------------------------------------------------- hidden faces

CULL_DIRS = 500
CULL_SHARE, CULL_AREA = 0.005, 0.00003  # a face goes when it shows to under 0.5 % of the directions it looks at AND never more than 0.3 cm2


CULL_GROUPS = (("Hull", "TrackL", "TrackR", "WheelsL", "WheelsR"), ("Turret",), ("Gun",))


def cull_hidden(nodes, groups=CULL_GROUPS):
	"""Drop the faces nobody outside the tank sees: buried in armour, lying against a plate, behind the interleaved wheels. From
	points spread over each face, rays go out in CULL_DIRS directions (whole sphere down to 12 deg below the horizon, so a tilted
	tank or wreck shows no hole). A ray is stopped only where it meets a surface from behind, as the game's back-face culling
	draws it. Slivers glimpsed through a gap (CULL_SHARE and CULL_AREA) go too. What can move does not hide anything: the turret
	and the gun don't cover the hull or each other."""
	dirs = []
	for i in range(CULL_DIRS // 2):
		z = 1.0 - (i + 0.5) * (1.0 + math.sin(math.radians(12.0))) / (CULL_DIRS // 2)
		a = i * math.pi * (3.0 - math.sqrt(5.0))
		x, y = math.sqrt(1 - z * z) * math.cos(a), math.sqrt(1 - z * z) * math.sin(a)
		dirs += [Vector((x, y, z)), Vector((-x, y, z))]  # both sides of the tank judged alike
	cut = {}
	for grp in groups:
		verts, tris, owner = [], [], []
		for nm in grp:
			bm = nodes[nm].bm
			bm.normal_update()
			bm.verts.index_update()
			o = len(verts)
			verts += [v.co.copy() for v in bm.verts]
			for t in bm.calc_loop_triangles():
				tris.append([o + lp.vert.index for lp in t])
				owner.append((nm, t[0].face))
		bvh = BVHTree.FromPolygons(verts, tris, all_triangles=True)
		by_face = {}
		for t, (nm, f) in zip(tris, owner):
			by_face.setdefault((nm, f), []).append([verts[i] for i in t])

		def free(p, d):
			for _ in range(12):
				hit = bvh.ray_cast(p, d)
				if hit[0] is None:
					return True
				if hit[1].dot(d) > 0:
					return False
				p = hit[0] + d * 1e-4
			return False

		def seen(f, ts):
			nn = f.normal
			ds = [(d, d.dot(nn)) for d in dirs if d.dot(nn) > 0.03]
			total = sum(c for d, c in ds)
			area = max(f.calc_area(), 1e-12)
			pts = []
			for a, b, c in ts:
				k = min(max(2, int(math.ceil(max((a - b).length, (b - c).length, (c - a).length) / 0.05))), 24)
				w = (b - a).cross(c - a).length / 2 / area / (k * (k + 1) / 2)
				for i in range(k):
					for j in range(k - i):
						pts.append((a + (b - a) * ((i + 1 / 3) / k) + (c - a) * ((j + 1 / 3) / k) + nn * 0.0008, w))
			share = 0.0
			for d, c in ds:
				vis = 0.0
				for p, w in pts:
					if free(p, d):
						vis += w
						if vis * area * c > CULL_AREA:
							return True
				share += vis * c / total
				if share > CULL_SHARE:
					return True
			return False
		dead = {nm: [] for nm in grp}
		for (nm, f), ts in by_face.items():
			if not seen(f, ts):
				dead[nm].append(f)
		for nm in grp:
			cut[nm] = sum(len(f.verts) - 2 for f in dead[nm])
			bmesh.ops.delete(nodes[nm].bm, geom=dead[nm], context="FACES")
	print("CULL hidden triangles dropped: total=%d %s" % (sum(cut.values()), json.dumps(cut)))


# ----------------------------------------------------------------------------------------------- the spec for the shared tools

GENERATED = "GENERATED by %s: do not edit by hand, change build.py or its spec.json and build again. " % os.path.relpath(os.path.abspath(__file__), bt.repo_path("."))


def rnd(v, k=5):
	return [round(c, k) + 0.0 for c in v]


def spec_parts(dy):
	"""The noted parts per node, in the frame of the exported glb."""
	r, sh = rnd, Vector((0, dy, 0))
	parts = {"Hull": [], "Turret": [], "Gun": [], KIT: []}
	for nm, d in REG:
		d = dict(d)
		if "c" in d:
			d["c"] = r(d["c"] + sh)
		else:
			d["outline"] = [r(p + sh) for p in d["outline"]]
			d["into"] = r(d["into"])
		parts.setdefault(nm, []).append(d)
	return parts


def write_spec(path, dy):
	"""specs/<id>.json in the family format, in the frame of the exported glb."""
	parts, r, sh = spec_parts(dy), rnd, Vector((0, dy, 0))
	marks = {"crosses": [], "numbers": []}
	for key, lst in zip(marks, marking_list()):
		for nm, m, k in lst:
			marks[key].append(dict({"c": r(m.translation + sh), "u": r(m.col[0].xyz), "up": r(m.col[1].xyz)}, **k, node=nm))
	out = {"_doc": GENERATED +
		   "For the shared tools only (check_attached.py, texture_bake.py); the glb is not built from this file. Frame of the exported glb: metres, X right, Y "
		   "forward, Z up, origin_shift_y already applied. obox parts are the boxes as placed; parts with an `outline` (round, cast or bent) are not boxes: "
		   "seat_check.py beside build.py tests that outline along `into`.",
		   "id": ID, "data": SPEC["data"], "palette": SPEC["palette"], "shading": SPEC["shading"], "origin_shift_y": dy,
		   "paint": {"base": SPEC["paint"]["base"], "camo": SPEC["paint"]["camo"], "weathering": SPEC["paint"]["weathering"], "markings": marks},
		   "turret_camo_shift": SPEC["turret_camo_shift"], "node_camo": SPEC["node_camo"],
		   "hull": parts["Hull"], "turret": parts["Turret"], "gun": {"parts": parts["Gun"]}}

	dump_spec(path, out)
	print("WROTE", path, {k: len(v) for k, v in parts.items() if v})


def dump_spec(path, out):
	def dump(v, ind):  # one part per line
		if isinstance(v, dict) and ind < 3 and v:
			return "{\n" + ",\n".join(" " * (ind + 1) + json.dumps(k) + ": " + dump(x, ind + 1) for k, x in v.items()) + "\n" + " " * ind + "}"
		if isinstance(v, list) and v and isinstance(v[0], dict):
			return "[\n" + ",\n".join(" " * (ind + 1) + json.dumps(x) for x in v) + "\n" + " " * ind + "]"
		return json.dumps(v)
	with open(path, "w", encoding="utf-8") as f:
		f.write(dump(out, 0) + "\n")


def write_variants_spec(path, dy, box):
	"""specs/<id>_variants.json (ADR 0025 format) with the measured shape as a data proposal; `box` from measure()."""
	data = bt.load_json(SPEC["data"])
	muzzle = {"barrel_length_m": box["barrel"], "height_m": box["axis"]}
	hull = dict(data["shape"]["hull"], length_m=box["length"], width_m=box["width"], height_m=box["ring_z"],
				front_inset_from_m=round(M["nose"][1], 3), front_top_inset_m=round(M["nose"][0] - M["glacis_top_y"], 3))
	tur = dict(data["shape"]["turret"], length_m=box["t_length"], width_m=box["t_width"], height_m=box["t_height"],
			   pivot_offset_m=box["ring_y"], box_offset_m=box["t_offset"], ring_height_m=box["ring_z"])
	conf = [dict(c, shape=dict(c.get("shape", {}), muzzle=dict(muzzle))) for c in data["configurations"]]
	dump_spec(path, {
		"_doc": GENERATED + "Variants glb: the base gun and the hull skirts. The builder does not read this file; the shared checks and the bake do.",
		"guns": {GUN: "base"},
		"kits": {KIT[4:]: {"attach": "Hull", "variant": KIT[4:], "for": "base", "parts": spec_parts(dy)[KIT]}},
		"data_proposal": {
			"_doc": "PROPOSAL, measured on this model; data/ is unchanged. Hull box = nose edge to the rear plate's top edge, centred on the hull origin (its ends "
					"lie within 4 cm of the box); no rear inset, the rear plate leans the other way; bins and exhausts stand out behind it. Turret box = shell and mantlet, no cupola. "
					"`configurations` = the data file's, with this gun's muzzle.",
			"tank": {"shape": {"hull": hull, "turret": tur, "muzzle": muzzle}, "configurations": conf}}})
	print("WROTE", path)


def measure(obs):
	"""The data's boxes, read off the finished meshes (exported frame); height and length to the centimetre the drawing gives."""
	P = {k: [ob.matrix_world @ v.co for v in ob.data.vertices] for k, ob in obs.items()}
	dy = SPEC["origin_shift_y"]
	ring = RING + Vector((0, dy, 0))
	shell = [v for v in P["Turret"] if v.z < T_TOP + 0.002 and v.y - dy < 0.94]
	front = max(v.y for v in P["Gun"] if v.z < M["trunnion"][2] - 0.23)  # chin of the mantlet
	lo, hi = min(v.y for v in shell), max(front, max(v.y for v in P["Gun"] if abs(v.x) > 0.6))
	b = {"length": round(M["nose"][0] - M["rear_top_y"] + 0.01, 2), "width": round(2 * max(abs(v.x) for v in P["Hull"]), 2),
		 "ring_y": round(ring.y, 3), "ring_z": round(ring.z, 3), "t_length": round(hi - lo, 2), "t_offset": round((hi + lo) / 2 - ring.y, 2),
		 "t_width": round(2 * max(abs(v.x) for v in shell), 2), "t_height": round(T_TOP - ring.z, 2),
		 "barrel": round(max(v.y for v in P["Gun"]) - ring.y, 3), "axis": round(TRUN.z, 3)}
	print("MEASURED", json.dumps(b))
	return b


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


def scene():
	"""Empty scene, palette and the two materials (images in a scratch folder)."""
	pz.deterministic()
	for coll in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images):
		for it in list(coll):
			coll.remove(it)
	REG.clear()
	pal = bt.Palette(bt.resolve(bt.load_json(SPEC["palette"]), {}))
	tmp = tempfile.mkdtemp(prefix=ID + "_")
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(tmp, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(tmp, "track.png"))
	return pal, {"tank_palette": bt.make_material("tank_palette", pal_img, False), "tank_track": bt.make_material("tank_track", trk_img, True)}


def close_solids(nodes):
	"""--full closed: a bottom for every part built without one, so the checkers can tell inside from outside. Flat patches stay open."""
	for nd in nodes.values():
		edges = [e for e in nd.bm.edges if e.is_boundary and not all(x.is_boundary for x in e.link_faces[0].edges)]
		bmesh.ops.holes_fill(nd.bm, edges=edges, sides=0)
		nd.bm.normal_update()


def finish(nodes, pal, mats):
	"""Meshes with UVs, vertex colours and shades, still in the drawing's frame."""
	obs = {}
	paint = bt.resolve(SPEC["paint"], {})
	for nm, nd in nodes.items():
		pz.canonical_order(nd.bm)
		pc = dict(paint)
		base = "Gun" if nm.startswith("Gun_") else nm
		if base in SPEC["node_camo"]:
			pc["camo"] = SPEC["node_camo"][base]
		if not nd.explicit_uv:
			assign_uv(nd, pal, pc)
		obs[nm] = bt.finalize(nd, pal, pc, SPEC["shading"], mats)
		for ao in SPEC["vertex_shade"]:
			if ao["node"] == base:
				pz.vertex_shade(obs[nm], ao)
	return obs


def empty(name, parent):
	mz = bpy.data.objects.new(name, None)
	bpy.context.scene.collection.objects.link(mz)
	mz.parent, mz.location = parent, (0.0, M["muzzle_y"] - TRUN.y, 0.0)


def gun_node(name):
	n = new_node(name, origin=TRUN, camo_shift=SPEC["turret_camo_shift"])
	with proj(n, 3):
		build_gun(n)
	return n


def build_base(out, spec_out=None, blend=None):
	pal, mats = scene()
	nodes = {"Hull": new_node("Hull"), "Turret": new_node("Turret", origin=RING, camo_shift=SPEC["turret_camo_shift"])}
	build_hull(nodes["Hull"])
	build_turret(nodes["Turret"])
	nodes["Gun"] = gun_node("Gun")
	pitch = 0.0
	for s, k in ((-1, "L"), (1, "R")):
		nodes["Track" + k] = bt.Node("Track" + k, material="tank_track")
		pitch = build_track(nodes["Track" + k], s)
		nodes["Wheels" + k] = new_node("Wheels" + k, grime=0.92)
		build_wheels(nodes["Wheels" + k], s)
	markings(nodes)
	if not FULL:
		cull_hidden(nodes)
	elif FULL == "closed":
		close_solids(nodes)
	obs = finish(nodes, pal, mats)
	plate_shade(obs["Hull"], SPEC["plate_shade"])
	hull = obs["Hull"]
	# frame origin: the finished tank moves rigidly; paint, shading and spec.json `measured` stay in the drawing's frame
	dy = SPEC["origin_shift_y"]
	for nm in ("Hull", "TrackL", "TrackR", "WheelsL", "WheelsR"):
		obs[nm].data.transform(Matrix.Translation((0, dy, 0)))
	for nm, ob in obs.items():
		if nm == "Gun":
			ob.parent, ob.location = obs["Turret"], TRUN - RING
		elif nm == "Turret":
			ob.parent, ob.location = hull, RING + Vector((0, dy, 0))
		elif nm != "Hull":
			ob.parent = hull
	empty("Muzzle", obs["Gun"])
	hull["tank_id"] = ID
	hull["track_link_pitch_m"] = round(pitch, 5)
	hull["track_uv_note"] = "TrackL/TrackR: U across the track, V = belt length / link pitch (one link per texture tile); in Godot V grows in the direction the belt moves when driving forward"

	tris = {nm: pz.tri_count(ob) for nm, ob in obs.items()}
	print("TRIS %s total=%d %s" % (ID, sum(tris.values()), json.dumps(tris)))
	bpy.context.view_layer.update()
	for nm, ob in obs.items():
		vv = [ob.matrix_world @ v.co for v in ob.data.vertices]
		a = Vector([min(v[i] for v in vv) for i in range(3)])
		b = Vector([max(v[i] for v in vv) for i in range(3)])
		print("EXTENT %-7s x %.3f..%.3f  y %.3f..%.3f  z %.3f..%.3f" % (nm, a.x, b.x, a.y, b.y, a.z, b.z))
	print("LINK pitch %.4f m, %d links per side" % (pitch, M["links"]))
	pub = (("wheel pitch x 7 = ground contact", M["wheel_pitch"] * 7, 3.92), ("width over fenders", 2 * M["fender_hw"], 3.27),
		   ("track width", M["track_x"][1] - M["track_x"][0], 0.66), ("tread", sum(M["track_x"]), 2.61),
		   ("height (cupola hoods)", 2.962, 2.99), ("clearance", M["belly_z"], 0.56), ("wheel diameter", 2 * M["wheel_r"], 0.86),
		   ("gun forward, muzzle -> bins", M["muzzle_y"] + 3.388, 8.66), ("link pitch", pitch, 0.153))
	for nm, v, p in pub:
		print("CHECK %-34s model %.3f published %.3f diff %+.3f %s" % (nm, v, p, v - p, "ok" if abs(v - p) <= max(0.02, p * 0.01) else "WARN"))
	box = measure(obs)
	if spec_out:
		write_spec(bt.repo_path(spec_out), dy)
	if blend:
		bpy.ops.wm.save_as_mainfile(filepath=blend)
	pz.export_glb(out)
	return box


def build_variants(out, spec_out=None, box=None):
	"""<id>_variants.glb (ADR 0025): the base gun and the skirts kit as top-level nodes with extras. No turret copy (B235)."""
	pal, mats = scene()
	dy = SPEC["origin_shift_y"]
	gn, kn = "Gun_" + GUN, KIT
	nodes = {gn: gun_node(gn), kn: new_node(kn)}
	nodes[kn].weather_as = "Hull"
	with proj(nodes[kn], 1):  # the pattern of the hull side runs on
		build_skirts(nodes[kn])
	if not FULL:
		cull_hidden({"Gun": nodes[gn]}, (("Gun",),))  # the same cut as the base gun: same mesh, same place in the atlas
	obs = finish(nodes, pal, mats)
	obs[kn].data.transform(Matrix.Translation((0, dy, 0)))
	obs[gn].location = TRUN - RING
	empty("Muzzle_" + GUN, obs[gn])
	for nm, ex in ((gn, {"slot": "gun", "variant": GUN, "attach": "Turret", "turret": "base"}),
				   (kn, {"slot": "kit", "variant": KIT[4:], "attach": "Hull", "for": "base"})):
		for k, v in ex.items():
			obs[nm][k] = v
	print("TRIS %s_variants %s" % (ID, json.dumps({nm: pz.tri_count(ob) for nm, ob in obs.items()})))
	v = [q.co for q in obs[kn].data.vertices]
	print("HITBOX %s hull frame: width over the skirts %.3f, y %.3f..%.3f, z %.3f..%.3f" % (kn, 2 * max(abs(c.x) for c in v), min(c.y for c in v), max(c.y for c in v),
		  min(c.z for c in v), max(c.z for c in v)))
	if spec_out:
		write_variants_spec(bt.repo_path(spec_out), dy, box)
	pz.export_glb(out)


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser(description="no arguments: both glbs and both generated specs at their places in the repo")
	ap.add_argument("--out", default=None, help="one glb only, to this path: the base, or with --variants the variants; writes no spec by itself")
	ap.add_argument("--variants", nargs="?", const=True, default=None, help="with --out: the variants glb (a path, as texture_bake.py passes, is not read)")
	ap.add_argument("--spec", default=None, help="accepted for texture_bake.py; the input is always spec.json beside this file")
	ap.add_argument("--spec-out", default=None, help="with --out (base): also write the generated spec there")
	ap.add_argument("--full", nargs="?", const="open", default="", choices=("open", "closed"), help="keep the hidden faces: `--full` for check_attached.py, `--full closed` for "
					"seat_check.py (also a bottom for every part built without one)")
	ap.add_argument("--blend", default=None)
	args = ap.parse_args(argv)
	global FULL
	FULL = args.full
	if args.out is None:
		box = build_base(GLB % (ID, ""), SPECS % (ID, ""), args.blend)
		build_variants(GLB % (ID, "_variants"), SPECS % (ID, "_variants"), box)
	elif args.variants:
		build_variants(args.out)
	else:
		build_base(args.out, args.spec_out, args.blend)


if __name__ == "__main__":
	main()
