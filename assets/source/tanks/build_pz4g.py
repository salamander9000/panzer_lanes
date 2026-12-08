"""panzer_lanes Pz IV G builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_pz4g.py -- \
        --spec assets/source/tanks/specs/pz4g.json --out assets/models/tanks/pz4g.glb [--blend x.blend] [--strict]

Unlike build_tank.py (parametric), every hull / turret part here is a list of coordinates in metres read off the
aligned blueprint planes (side / top / front / rear) and photos: side profiles extruded across X, Y-lofts of (X, Z)
sections, two-ring lofts with explicit 3D vertices, oriented boxes on sloped plates, cylinders, lathes; any part can
be repeated (`repeat`) and mirrored across x = 0 (`mirror`). The running gear is generated from the measured centres
and diameters in `running_gear` (twin road wheels, leaf-spring bogies, toothed sprocket rings, spoked idler,
rollers, track loop with grouser bumps).

The data file named by the spec (`data`) is the authority for the numbers the sim uses: ring position and height,
gun axis height and ring-to-muzzle length come from data/tanks/<nation>/<id>.json `shape`; the spec's `blueprint`
block keeps what was measured, and the build prints a CHECK line for every pair (WARN when they differ by more than
2 cm; --strict makes that an error). Hull roof and turret height are measured on the built mesh and checked too.

Axes, node contract, palette, camo, grime, materials, track UVs and export are shared with build_tank.py (imported):
Blender +Y forward, +X right, +Z up, origin on the ground under the hull centre; glTF turns +Y into Godot -Z.
Hull (root) > Turret (origin on the ring) > Gun (origin on the trunnion) > Muzzle (empty); TrackL/TrackR,
WheelsL/WheelsR under Hull. Deterministic: no randomness, fixed vertex order.
"""
import argparse
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
from export_clean import foreign_props_stripped  # noqa: E402

TOL = 0.02


# ----------------------------------------------------------------------------------------------- primitives

def loft3(node, rings, paint="base", cap0=True, cap1=True):
	bm = node.bm
	vs = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
	faces = []
	n = len(vs[0])
	for r in range(len(vs) - 1):
		for i in range(n):
			j = (i + 1) % n
			faces.append(bm.faces.new((vs[r][i], vs[r][j], vs[r + 1][j], vs[r + 1][i])))
	if cap0:
		faces.append(bm.faces.new(vs[0][::-1]))
	if cap1:
		faces.append(bm.faces.new(vs[-1]))
	for f in faces:
		f.material_index = bt.pid(paint)
	bmesh.ops.recalc_face_normals(bm, faces=faces)
	return faces


def prism_x(node, prof, x0, x1, paint="base"):
	return loft3(node, [[(x0, y, z) for y, z in prof], [(x1, y, z) for y, z in prof]], paint)


def strip_x(node, pl, t, x0, x1, paint="base"):
	"""Polyline in (Y, Z) thickened by t downwards, extruded from x0 to x1."""
	P = [Vector(p) for p in pl]
	top, bot = [], []
	for i, p in enumerate(P):
		ts = []
		if i > 0:
			ts.append((p - P[i - 1]).normalized())
		if i < len(P) - 1:
			ts.append((P[i + 1] - p).normalized())
		nn = []
		for t_ in ts:
			n_ = Vector((-t_.y, t_.x))
			nn.append(n_ if n_.y < 0 else -n_)
		k = (nn[0] + nn[-1]).normalized()
		s = 1.0 / max(k.dot(nn[0]), 0.3)
		top.append(p)
		bot.append(p + k * t * s)
	prof = [tuple(v) for v in top] + [tuple(v) for v in reversed(bot)]
	return prism_x(node, prof, x0, x1, paint)


def cyl(node, p0, p1, r, segs, paint="base", caps=True, r1=None):
	d = Vector(p1) - Vector(p0)
	m = bt.axis_frame(p0, d)
	return node.lathe([(r, 0.0), (r if r1 is None else r1, d.length)], m, segs, paint,
					  paint if caps else None, paint if caps else None)


def obox(node, c, size, rot=(0, 0, 0), paint="base"):
	m = Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4()
	sx, sy, sz = size
	return node.loft([(bt.rect(sx, sy), -sz / 2), (bt.rect(sx, sy), sz / 2)], m, paint, paint, paint)


def annulus_x(node, outer, inner, xc, w, paint="base", inner_wall=True):
	"""Ring in the YZ plane: outer / inner = [(y, z)] with the same count, extruded over X xc +- w/2."""
	bm = node.bm
	x0, x1 = xc - w / 2, xc + w / 2
	O0 = [bm.verts.new((x0, y, z)) for y, z in outer]
	O1 = [bm.verts.new((x1, y, z)) for y, z in outer]
	I0 = [bm.verts.new((x0, y, z)) for y, z in inner]
	I1 = [bm.verts.new((x1, y, z)) for y, z in inner]
	n = len(outer)
	faces = []
	for i in range(n):
		j = (i + 1) % n
		faces.append(bm.faces.new((O0[i], O0[j], O1[j], O1[i])))
		if inner_wall:
			faces.append(bm.faces.new((I0[j], I0[i], I1[i], I1[j])))
		faces.append(bm.faces.new((O0[j], O0[i], I0[i], I0[j])))
		faces.append(bm.faces.new((O1[i], O1[j], I1[j], I1[i])))
	for f in faces:
		f.material_index = bt.pid(paint)
	bmesh.ops.recalc_face_normals(bm, faces=faces)
	return faces


def lathe_x(node, profile, xc_out, side, cy, cz, segs, paints, cap0=None, cap1=None):
	"""profile [(r, a)] with a measured inwards (towards the hull) from x = xc_out."""
	m = bt.axis_frame((xc_out, cy, cz), (-side, 0, 0))
	return node.lathe(profile, m, segs, paints, cap0, cap1)


# ----------------------------------------------------------------------------------------------- spec parts

def build_one(node, p):
	t = p["type"]
	paint = p.get("paint", "base")
	if t == "prism_x":
		return prism_x(node, p["profile_yz"], p["x"][0], p["x"][1], paint)
	if t == "strip_x":
		return strip_x(node, p["polyline_yz"], p["thickness"], p["x"][0], p["x"][1], paint)
	if t == "loft_y":
		hw, thw, zb = p["half_width"], p["top_half_width"], p["bottom_z"]
		rings = [[(-hw, y, zb), (hw, y, zb), (hw, y, zc), (thw, y, zt), (-thw, y, zt), (-hw, y, zc)] for y, zt, zc in p["stations"]]
		return loft3(node, rings, paint)
	if t == "loft_rings":
		return loft3(node, p["rings"], paint, p.get("cap0", True), p.get("cap1", True))
	if t == "convex":  # convex hull of explicit points (flat plates meeting at their true corners, e.g. a turret shell)
		pts = [tuple(v) for v in p["points"]]
		if p.get("mirror_points"):  # points given for one side only: add their mirror across x = mirror_x
			mx = p.get("mirror_x", 0.0)
			pts += [(2 * mx - x, y, z) for x, y, z in pts if abs(x - mx) > 1e-6]
		return node.convex(pts, paint)
	if t == "cyl":
		return cyl(node, p["p0"], p["p1"], p["r"], p.get("segs", 12), paint, p.get("caps", True), p.get("r1"))
	if t == "box":
		return node.box_minmax(p["min"], p["max"], paint)
	if t == "obox":
		return obox(node, p["c"], p["size"], p.get("rot", (0, 0, 0)), paint)
	if t == "studs":
		faces = []
		nrm = Vector(p["normal"]).normalized()
		ref = Vector((0, 0, 1)) if abs(nrm.z) < 0.9 else Vector((1, 0, 0))
		u = ref.cross(nrm).normalized()
		v = nrm.cross(u)
		a, hgt = p["size"] / 2, p["height"]
		for c in p["points"]:
			c = Vector(c)
			b = [node.bm.verts.new(c + (u * x + v * y) * a) for x, y in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
			top = node.bm.verts.new(c + nrm * hgt)
			for k in range(4):
				f = node.bm.faces.new((b[k], b[(k + 1) % 4], top))
				f.material_index = bt.pid(paint)
				faces.append(f)
		return faces
	if t == "lathe":
		m = bt.axis_frame(p["p0"], p["dir"])
		return node.lathe([tuple(x) for x in p["profile"]], m, p.get("segs", 12), p.get("paints", paint),
						  p.get("cap0"), p.get("cap1"))
	if t == "skirt_plate":  # flat plate hanging outside the track: polygon in (y, z), outer face leaning with z
		x0, x1 = p["x_out"]  # outer face x at z_lean[0] / z_lean[1] (lean out at the top)
		z0, z1 = p["z_lean"]
		th = p["thickness"]
		pts = []
		for y, z in p["poly_yz"]:
			xo = x0 + (x1 - x0) * (z - z0) / (z1 - z0)
			pts += [(xo, y, z), (xo - th, y, z)]
		faces = node.convex(pts, paint)
		if p.get("inner_paint"):  # the face towards the hull (built on the +x side; mirror copies keep it)
			for f in faces:
				if f.normal.x < -0.5:
					f.material_index = bt.pid(p["inner_paint"])
		return faces
	if t == "wall":  # open plan polyline [[x, y]] -> plate of thickness t from z0 to z1 (mitred corners)
		faces = node.wall([tuple(v) for v in p["points_xy"]], p["z"][0], p["z"][1], p["thickness"], paint)
		if p.get("inner_paint"):  # faces looking towards the polyline's centre (x, y) = 0
			for f in faces:
				c = f.calc_center_median()
				if abs(f.normal.z) < 0.5 and f.normal.x * c.x + f.normal.y * c.y < 0:
					f.material_index = bt.pid(p["inner_paint"])
		return faces
	raise ValueError("unknown part type " + t)


def build_part(node, p):
	bm = node.bm
	before = set(bm.faces)
	faces = build_one(node, p)
	if p.get("bevel"):  # bevel_skip [x, y, z]: no bevel on the edges of the face looking that way (against a plate)
		faces = node.bevel(faces, p["bevel"], p.get("bevel_segs", 1), skip_dir=p.get("bevel_skip"))
	new = [f for f in bm.faces if f not in before]
	rep = p.get("repeat")
	if rep:
		step = Vector(rep["step"])
		base = list(new)
		for i in range(1, rep["count"]):
			res = bmesh.ops.duplicate(bm, geom=base)
			vs = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
			bmesh.ops.translate(bm, verts=vs, vec=step * i)
			new += [e for e in res["geom"] if isinstance(e, bmesh.types.BMFace)]
	if p.get("mirror"):
		mx = p.get("mirror_x", 0.0)
		res = bmesh.ops.duplicate(bm, geom=list(new))
		vs = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
		for v in vs:
			v.co.x = 2 * mx - v.co.x
		bmesh.ops.reverse_faces(bm, faces=[e for e in res["geom"] if isinstance(e, bmesh.types.BMFace)])


# ----------------------------------------------------------------------------------------------- running gear

def track_loop(rg):
	"""Convex loop (y, z) around sprocket, idler, wheels and rollers, CCW from +X, evenly resampled."""
	circles = [(rg["sprocket"]["y"], rg["sprocket"]["z"], rg["sprocket"]["track_r"]),
			   (rg["idler"]["y"], rg["idler"]["z"], rg["idler"]["r"])]
	rw = rg["road_wheels"]
	circles += [(y, rw["z"], rw["r"]) for y in rw["y"]]
	circles += [(y, z, rg["return_rollers"]["r"]) for y, z in rg["return_rollers"]["yz"]]
	pts = sorted({(round(cy + r * math.cos(2 * math.pi * i / 64), 6), round(cz + r * math.sin(2 * math.pi * i / 64), 6))
				  for cy, cz, r in circles for i in range(64)})

	def cross(o, a, b):
		return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

	lower, upper = [], []
	for p in pts:
		while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
			lower.pop()
		lower.append(p)
	for p in reversed(pts):
		while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
			upper.pop()
		upper.append(p)
	hull = lower[:-1] + upper[:-1]
	segl = [math.dist(hull[i], hull[(i + 1) % len(hull)]) for i in range(len(hull))]
	per = sum(segl)

	def sample(n):
		out, acc, k = [], 0.0, 0
		for j in range(n):
			target = per * j / n
			while acc + segl[k] < target:
				acc += segl[k]
				k += 1
			f = (target - acc) / segl[k]
			a, b = hull[k], hull[(k + 1) % len(hull)]
			out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
		return out
	return sample, per


def build_track(nodes, rg, side):
	tr = rg["track"]
	sample, per = track_loop(rg)
	links = max(1, round(per / tr["link_pitch"]))
	pitch = per / links
	t = tr["thickness"]

	def normals(pts):
		res = []
		for i in range(len(pts)):
			a, b = Vector(pts[i - 1]), Vector(pts[(i + 1) % len(pts)])
			d = (b - a).normalized()
			res.append(Vector((d.y, -d.x)))
		return res

	# the upper run sags between its supports (sprocket top, return rollers, idler top)
	sup = sorted([rg["idler"]["y"]] + [y for y, z in rg["return_rollers"]["yz"]] + [rg["sprocket"]["y"]])
	amp = tr.get("sag", 0.0)

	def sag(pts):
		nn = normals(pts)
		out = []
		for p, n_ in zip(pts, nn):
			y, z = p
			if amp and n_.y > 0.85 and sup[0] < y < sup[-1]:
				for a, b in zip(sup, sup[1:]):
					if a <= y <= b:
						z -= amp * math.sin(math.pi * (y - a) / (b - a))
						break
			out.append((y, z))
		return out
	outline = sag(sample(tr["points"]))
	n = len(outline)
	nrm = normals(outline)
	nm = "TrackL" if side < 0 else "TrackR"
	tn = bt.Node(nm, material="tank_track")
	nodes[nm] = tn
	xa, xb = side * tr["x"][0], side * tr["x"][1]
	ring = []
	for i in range(n):
		p = Vector(outline[i])
		o = p + nrm[i] * t
		ring.append((tn.bm.verts.new((xa, o.x, o.y)), tn.bm.verts.new((xb, o.x, o.y)),
					 tn.bm.verts.new((xb, p.x, p.y)), tn.bm.verts.new((xa, p.x, p.y))))
	s_acc = [per * i / n for i in range(n)] + [per]
	faces = []

	def uv_face(f, us, vs_):
		for loop, uv in zip(f.loops, zip(us, vs_)):
			loop[tn.uv].uv = uv
	for i in range(n):
		j = (i + 1) % n
		vi, vj = s_acc[i] / pitch, s_acc[i + 1] / pitch
		for k in tr.get("faces", (0, 1, 2, 3)):  # 0 outer, 1 outer edge, 2 inner, 3 hull-side edge
			k2 = (k + 1) % 4
			f = tn.bm.faces.new((ring[i][k], ring[j][k], ring[j][k2], ring[i][k2]))
			f.material_index = bt.pid("track_tex")
			faces.append(f)
			u0, u1 = ((0.0, 1.0) if k == 0 else (1.0, 0.0)) if k in (0, 2) else (0.0, 0.06)
			uv_face(f, (u0, u0, u1, u1), (vi, vj, vj, vi))
	# grouser bumps: one raised bar across the outer face per link (the toothed outline of the real track)
	g = tr["grouser"]
	centres = sag(sample(links))
	cn = normals(centres)
	for i, (cy, cz) in enumerate(centres):
		c = Vector((cy, cz))
		nn = cn[i]
		d = Vector((-nn.y, nn.x))
		base = c + nn * t
		corners = []
		gh = g["h"][i % len(g["h"])] if isinstance(g["h"], list) else g["h"]  # alternating link blocks
		for a, h in ((-g["len"] / 2, 0.0), (g["len"] / 2, 0.0), (g["len"] / 2 * 0.75, gh), (-g["len"] / 2 * 0.75, gh)):
			q = base + d * a + nn * h
			corners.append(q)
		x0, x1 = side * (tr["x"][0] + g["inset"]), side * (tr["x"][1] - g["inset"])
		v0 = [tn.bm.verts.new((x0, q.x, q.y)) for q in corners]
		v1 = [tn.bm.verts.new((x1, q.x, q.y)) for q in corners]
		fs = [tn.bm.faces.new((v0[k], v0[(k + 1) % 4], v1[(k + 1) % 4], v1[k])) for k in range(1, 4)]
		if not g.get("skip_inner_cap"):
			fs.append(tn.bm.faces.new(v0[::-1]))
		fs.append(tn.bm.faces.new(v1))
		vv = (s_acc[0] + per * i / links) / pitch + 0.35
		for f in fs:
			f.material_index = bt.pid("track_tex")
			uv_face(f, (0.1, 0.9, 0.9, 0.1)[:len(f.loops)], [vv] * len(f.loops))
		faces += fs
		# guide horn on the inner face of the upper run (hangs down between the return rollers)
		hz = tr["horn"]
		if nn.y > hz.get("min_up", 0.85):
			for xc in hz["x"]:
				xc = side * xc
				ctr = c - nn * (hz["h"] / 2)
				hv = [ctr + d * (hz["len"] / 2), ctr - d * (hz["len"] / 2)]
				q = [(hv[0] + nn * hz["h"] / 2), (hv[1] + nn * hz["h"] / 2), (hv[1] - nn * hz["h"] / 2), (hv[0] - nn * hz["h"] / 2)]
				w0 = [tn.bm.verts.new((xc - hz["w"] / 2, p_.x, p_.y)) for p_ in q]
				w1 = [tn.bm.verts.new((xc + hz["w"] / 2, p_.x, p_.y)) for p_ in q]
				hf = [tn.bm.faces.new((w0[k], w0[(k + 1) % 4], w1[(k + 1) % 4], w1[k])) for k in range(1, 4)]
				hf.append(tn.bm.faces.new(w0[::-1]))
				hf.append(tn.bm.faces.new(w1))
				for f in hf:
					f.material_index = bt.pid("track_tex")
					uv_face(f, (0.45, 0.55, 0.55, 0.45), [vv] * 4)
				faces += hf
	bmesh.ops.recalc_face_normals(tn.bm, faces=faces)
	tn.explicit_uv = True
	return pitch


def build_wheels(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	wc = rg["wheel_x"]
	rw = rg["road_wheels"]
	xo = side * (wc + rw["width"] / 2)
	paints = rw["paints"]
	ho = rw.get("holes")
	for y in rw["y"]:
		lathe_x(wn, [tuple(p) for p in rw["profile"]], xo, side, y, rw["z"], rw["segs"], paints, rw.get("hub_paint", "base"),
				rw.get("inner_cap", "base"))  # inner_cap null: no cap on the hull side (never seen)
		if ho:
			xh = side * (wc + rw["width"] / 2 - ho["a"])
			m0 = bt.frame((xh, y, rw["z"]), (0, 1, 0), (0, 0, side), (side, 0, 0))
			for k in range(ho["n"]):
				ang = 2 * math.pi * (k + 0.5) / ho["n"]
				c = (ho["rc"] * math.cos(ang), ho["rc"] * math.sin(ang))
				wn.flat([(c[0] + px, c[1] + py) for px, py in bt.circle(ho["r"], ho.get("sides", 6))], m0, "grille")
	# leaf-spring bogies: hull bracket + quarter-elliptic spring box over the pair + two swing arms
	bg = rg["bogies"]
	for k in range(0, len(rw["y"]), 2):
		y0, y1 = rw["y"][k], rw["y"][k + 1]
		yc = (y0 + y1) / 2
		for part in bg["parts"]:
			c = Vector(part["c"])
			c = Vector((side * c.x, yc + c.y, c.z))
			rot = list(part.get("rot", (0, 0, 0)))
			if side < 0:
				rot = [rot[0], -rot[1], -rot[2]]
			obox(wn, c, part["size"], rot, part.get("paint", "base"))
		for yw in ((y0, y1) if bg.get("arm_r") else ()):  # swing arm from the bracket to the wheel hub (inside the wheel)
			a = Vector((side * bg["arm_x"], yc, bg["pivot_z"]))
			b = Vector((side * bg["arm_x"], yw, rw["z"]))
			cyl(wn, a, b, bg["arm_r"], 6, "base")
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		lathe_x(wn, [tuple(p) for p in rr["profile"]], side * (wc + rr["width"] / 2), side, y, z, rr["segs"], rr["paints"], "base",
				rr.get("inner_cap", "base"))
		obox(wn, (side * (rg["hull_x"] + 0.06), y, z), (0.12, 0.08, 0.08), (0, 0, 0), "base")
	# sprocket: two toothed rings + dished hub with dark lightening holes
	sp = rg["sprocket"]
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * i / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	for dx in sp["ring_dx"]:
		annulus_x(wn, outer, inner, side * (wc + dx), sp["ring_w"], "base", inner_wall=False)
	lathe_x(wn, [tuple(p) for p in sp["hub_profile"]], side * (wc + sp["hub_out"]), side, sp["y"], sp["z"], sp["segs"], "base", "base", "base")
	for i in range(sp["holes"]):
		a = 2 * math.pi * (i + 0.5) / sp["holes"]
		cy_, cz_ = sp["y"] + sp["hole_rc"] * math.cos(a), sp["z"] + sp["hole_rc"] * math.sin(a)
		xo_ = side * (wc + sp["hub_out"] - sp["hole_depth"])
		m1 = bt.frame((xo_, cy_, cz_), (0, 1, 0), (0, 0, side), (side, 0, 0))
		wn.flat(bt.circle(sp["hole_r"], 4), m1, "grille")
	# idler: two spoked rings
	idl = rg["idler"]
	segs = idl["segs"]
	ring_o = [(idl["y"] + idl["r"] * math.cos(2 * math.pi * i / segs), idl["z"] + idl["r"] * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
	ring_i = [(idl["y"] + idl["inner_r"] * math.cos(2 * math.pi * i / segs), idl["z"] + idl["inner_r"] * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
	for dx in idl["ring_dx"]:
		x = side * (wc + dx)
		annulus_x(wn, ring_o, ring_i, x, idl["ring_w"], "base", inner_wall=False)
		for i in range(idl["spokes"]):
			a = 2 * math.pi * i / idl["spokes"]
			p0 = (x, idl["y"] + 0.06 * math.cos(a), idl["z"] + 0.06 * math.sin(a))
			p1 = (x, idl["y"] + idl["inner_r"] * math.cos(a), idl["z"] + idl["inner_r"] * math.sin(a))
			cyl(wn, p0, p1, idl["spoke_r"], idl.get("spoke_segs", 5), "base", caps=False)
	cyl(wn, (side * (wc + idl["hub_out"]), idl["y"], idl["z"]), (side * (rg["hull_x"]), idl["y"], idl["z"]), 0.075, idl.get("hub_segs", 10), "base")
	return wn


# ----------------------------------------------------------------------------------------------- markings

class Decals(bt.TankBuilder):
	def __init__(self):  # only the bitmap helpers of TankBuilder are used
		pass


def markings(nodes, mk):
	d = Decals()
	for c in mk.get("crosses", []):
		m = bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"])))
		d.cross(nodes[c.get("node", "Hull")], m, c["size"])
	for c in mk.get("numbers", []):
		m = bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"])))
		d.number(nodes[c.get("node", "Turret")], m, c)


# ----------------------------------------------------------------------------------------------- determinism (variants only)

def _convex_canonical(self, pts, paint="base", dissolve_deg=0.5):
	"""Convex hull of explicit points rebuilt in a canonical order (same fix as build_m4_75.py, B047): bmesh's
	convex_hull / dissolve_limit return the plates in a varying order from run to run."""
	vs = [self.bm.verts.new(Vector(p)) for p in pts]
	res = bmesh.ops.convex_hull(self.bm, input=vs, use_existing_faces=False)
	junk = []
	for g in res["geom_interior"] + res["geom_unused"]:
		if isinstance(g, bmesh.types.BMVert) and g not in junk:
			junk.append(g)
	if junk:
		bmesh.ops.delete(self.bm, geom=junk, context="VERTS")
	faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace) and g.is_valid]
	edges = list({e for f in faces for e in f.edges})
	verts = list({v for f in faces for v in f.verts})
	bmesh.ops.dissolve_limit(self.bm, angle_limit=math.radians(dissolve_deg), use_dissolve_boundaries=False,
							 verts=verts, edges=edges, delimit=set())
	faces = list({f for v in verts if v.is_valid for f in v.link_faces})
	polys = []
	for f in faces:
		co = [tuple(round(c, 6) for c in v.co) for v in f.verts]
		k = co.index(min(co))
		polys.append(co[k:] + co[:k])
	polys.sort()
	bmesh.ops.delete(self.bm, geom=list({v for f in faces for v in f.verts}), context="VERTS")
	vmap = {co: self.bm.verts.new(co) for co in sorted({c for p in polys for c in p})}
	out = []
	for p in polys:
		f = self.bm.faces.new([vmap[c] for c in p])
		f.material_index = bt.pid(paint)
		out.append(f)
	bmesh.ops.recalc_face_normals(self.bm, faces=out)
	return out


def _bevel_sorted(self, faces, w, segs=1, angle=30.0, skip_dir=None):
	"""bt.Node.bevel with the edges handed to bmesh in a fixed order (B047), and with the face normals updated
	first: Node.loft does not compute normals, so in build_tank.py's version calc_face_angle reads 0 for obox / box
	parts and their `bevel` is silently skipped (B053; fixed for build_pz4g.py by deterministic())."""
	if w <= 0 or not faces:
		return faces
	self.bm.normal_update()
	edges = set()
	hidden = set()
	if skip_dir is not None:  # the face that lies against another part: its edges stay sharp (never seen)
		sd = Vector(skip_dir).normalized()
		hidden = {e for f in faces if f.normal.dot(sd) > 0.7 for e in f.edges}
	for f in faces:
		for e in f.edges:
			if e.is_manifold and e not in hidden and e.calc_face_angle(0.0) > math.radians(angle):
				edges.add(e)
	if not edges:
		return faces
	key = lambda e: sorted(tuple(round(c, 6) for c in v.co) for v in e.verts)
	res = bmesh.ops.bevel(self.bm, geom=sorted(edges, key=key), offset=w, offset_type="OFFSET", segments=segs,
						  profile=0.5, affect="EDGES", clamp_overlap=True, material=-1)
	lay = self.edge_layer()
	for f in res.get("faces", []):
		f[lay] = 1
	return [f for f in faces if f.is_valid] + list(res.get("faces", []))


def canonical_order(bm):
	"""Sort verts and faces by geometry so the exported glb is byte-identical between builds (B047)."""
	r = lambda v: tuple(round(c, 5) for c in v)
	fkey = {f: (r(f.calc_center_median()), tuple(r(v.co) for v in f.verts), f.material_index) for f in bm.faces}
	vk = {v: (r(v.co), sorted(fkey[f][:2] for f in v.link_faces)) for v in bm.verts}
	vrank = {v: i for i, v in enumerate(sorted(bm.verts, key=lambda v: vk[v]))}
	frank = {f: i for i, f in enumerate(sorted(bm.faces, key=lambda f: fkey[f]))}
	bm.verts.sort(key=lambda v: vrank[v])
	bm.faces.sort(key=lambda f: frank[f])
	bm.verts.index_update()
	bm.faces.index_update()


def deterministic():
	"""Patch the shared Node for this build process only (base and variants builds since 2026-11-30, model-realism:
	B047 byte-identical rebuilds, B053 box / obox parts bevelled in the base too)."""
	bt.Node.convex = _convex_canonical
	bt.Node.bevel = _bevel_sorted


# ----------------------------------------------------------------------------------------------- data checks

def data_values(spec, data):
	sh = data["shape"]
	ring_y = sh["turret"]["pivot_offset_m"]
	return {"ring_y": ring_y, "ring_z": sh["turret"]["ring_height_m"], "gun_axis_z": sh["muzzle"]["height_m"],
			"muzzle_y": ring_y + sh["muzzle"]["barrel_length_m"], "hull_roof_z": sh["hull"]["height_m"],
			"turret_height": sh["turret"]["height_m"]}


def check(name, spec_v, data_v, problems):
	diff = spec_v - data_v
	flag = "WARN" if abs(diff) > TOL else "ok"
	print("CHECK %-14s blueprint/model %.3f data %.3f diff %+.3f %s" % (name, spec_v, data_v, diff, flag))
	if flag == "WARN":
		problems.append(name)


def zmax(node):
	return max(v.co.z for v in node.bm.verts)


# ----------------------------------------------------------------------------------------------- gun, shading, export

def build_gun(name, g, trun, muzzle_y, problems):
	"""Gun node: lathe `profile` [[y, r]] along +Y in hull coordinates (tip = ring y + data barrel length) plus
	`parts` (brake ports ...); origin = trunnion."""
	gun = bt.Node(name, origin=trun)
	m = bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0))
	gun.lathe([(r, y) for y, r in g["profile"]], m, g["segs"], g.get("paints", "base"), "grille", "grille")
	for p in g.get("parts", []):
		build_part(gun, p)
	if abs(g["profile"][-1][0] - muzzle_y) > TOL:
		check("gun_tip_y", g["profile"][-1][0], muzzle_y, problems)
	return gun


def vertex_shade(ob, ao):
	"""Value multiplier along a node-local axis (readability from the game camera), or with `center` [x, y, z] by
	the distance from that point (k0 within z0 metres, k1 beyond z1: e.g. soot round the exhaust)."""
	me = ob.data
	col = me.color_attributes["Col"]
	cen = Vector(ao["center"]) if "center" in ao else None
	for poly in me.polygons:
		for li in poly.loop_indices:
			co = me.vertices[me.loops[li].vertex_index].co
			z = (co - cen).length if cen is not None else co["xyz".index(ao.get("axis", "z"))]
			t = min(max((z - ao["z0"]) / (ao["z1"] - ao["z0"]), 0.0), 1.0)
			k = ao["k0"] + (ao["k1"] - ao["k0"]) * t * t * (3 - 2 * t)
			c = col.data[li].color
			col.data[li].color = (c[0] * k, c[1] * k, c[2] * k, c[3])


def tri_count(ob):
	dg = bpy.context.evaluated_depsgraph_get()
	me = ob.evaluated_get(dg).to_mesh()
	me.calc_loop_triangles()
	n = len(me.loop_triangles)
	ob.evaluated_get(dg).to_mesh_clear()
	return n


def export_glb(path):
	out = bt.repo_path(path)
	os.makedirs(os.path.dirname(out), exist_ok=True)
	props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
	kw = dict(filepath=out, export_format="GLB", use_selection=False, export_apply=True, export_yup=True,
			  export_extras=True, export_vertex_color="NAME", export_vertex_color_name="Col", export_all_vertex_colors=False,
			  export_cameras=False, export_lights=False, export_animations=False, export_image_format="AUTO", export_materials="EXPORT")
	with foreign_props_stripped():  # B327: no mcp-for-blender props in the glb
		bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props})
	print("WROTE", out)


# ----------------------------------------------------------------------------------------------- variants (ADR 0025)

def build_conversions(vs, spec, nodes, meta, decals, problems):
	"""Conversions in the family's variants glb (ADR 0038; Jagdpanzer IV / Brummbaer on the Pz IV G), all in hull
	coordinates. Added 2026-12-01 (models-t2); a variants spec without these keys builds exactly what it did before.
	- `hulls` {variant: {drop: [base hull part names], add: [parts], markings: {crosses}}}: node `Hull_<variant>` =
	  the base spec's hull part list minus `drop` plus `add` (the running gear and tracks stay the base nodes), extras
	  slot hull, variant (+ the block's `extras`, e.g. `no_kit_parts`: kit model parts this variant has no model for by
	  design); mesh at the Hull frame origin.
	- `turrets` {variant: {pivot: [x, y, z], parts}}: node `Turret_<variant>` (a casemate's gun mount, ADR 0037), origin
	  and transform = the pivot; camo continues the hull's (camo_node, default Hull); `extras` as for hulls.
	- `mount_guns` {node name: gun block + gun (data id), turret (variant), trunnion [x, y, z]}: `Gun_<gun>_<turret>`
	  posed in that Turret's frame (extras slot gun, variant = gun id, attach Turret, turret), child `Muzzle_<gun>` at the
	  profile tip; `hull_centre_to_muzzle` (casemate data) printed against `check` when given."""
	for hv, h in vs.get("hulls", {}).items():
		if hv.startswith("_"):
			continue
		nm = "Hull_" + hv
		nd = bt.Node(nm)
		drop = set(h.get("drop", []))
		missing = drop - {p.get("name") for p in spec["hull"]}
		if missing:
			raise SystemExit("ERROR %s drops unknown base hull parts: %s" % (nm, sorted(missing)))
		for p in spec["hull"]:
			if p.get("name") not in drop:
				build_part(nd, p)
		for p in h.get("add", []):
			build_part(nd, p)
		for c in h.get("markings", {}).get("crosses", []):
			decals.cross(nd, bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"]))), c["size"])
		nodes[nm] = nd
		meta[nm] = {"extras": dict({"slot": "hull", "variant": hv}, **h.get("extras", {})), "loc": Vector((0, 0, 0)), "camo_node": "Hull",
					"shade_node": None}
		vv = [v.co for v in nd.bm.verts]
		print("HULL %s x %.3f..%.3f y %.3f..%.3f z max %.3f" % (nm, min(v.x for v in vv), max(v.x for v in vv),
			min(v.y for v in vv), max(v.y for v in vv), max(v.z for v in vv)))
	pivots = {}
	for tv, t in vs.get("turrets", {}).items():
		if tv.startswith("_"):
			continue
		nm = "Turret_" + tv
		pv = Vector(t["pivot"])
		pivots[tv] = pv
		nd = bt.Node(nm, origin=pv)
		for p in t["parts"]:
			build_part(nd, p)
		nodes[nm] = nd
		meta[nm] = {"extras": dict({"slot": "turret", "variant": tv}, **t.get("extras", {})), "loc": pv, "camo_node": t.get("camo_node", "Hull"),
					"shade_node": None}
	for nm, g in vs.get("mount_guns", {}).items():
		if nm.startswith("_"):
			continue
		trun_g = Vector(g["trunnion"])
		tip = g["profile"][-1][0]
		nodes[nm] = build_gun(nm, g, trun_g, tip, problems)
		meta[nm] = {"extras": {"slot": "gun", "variant": g["gun"], "attach": "Turret", "turret": g["turret"]},
					"loc": trun_g - pivots[g["turret"]], "muzzle": (0.0, tip - trun_g.y, 0.0), "camo_node": g.get("camo_node", "Gun"),
					"shade_node": "Gun"}
		ck = g.get("check", {})
		print("MOUNT %s pivot %s trunnion %s muzzle (x %+.3f, y %.3f, z %.3f)" % (nm, tuple(round(c, 3) for c in pivots[g["turret"]]),
			tuple(round(c, 3) for c in trun_g), trun_g.x, tip, trun_g.z))
		for k, v in (("hull_centre_to_muzzle", tip), ("gun_axis_z", trun_g.z)):
			if k in ck:
				check("%s %s" % (k, g["turret"]), v, ck[k], problems)


def build_variants(args, spec, pal, mats, ring, trun, problems):
	"""<id>_variants.glb: every swappable part as a top-level node with glTF extras (ADR 0025).

	Variants spec (`--variants specs/<id>_variants.json`):
	- `guns` {gun id: gun block | "base"}: same format as the spec's `gun`; "base" = the base glb's gun. Muzzle =
	  ring y + data/guns/<id>.json barrel_length_m (the profile tip is checked against it). Node `Gun_<id>`, origin
	  on the trunnion, transform = its pose in the Turret frame; child empty `Muzzle_<id>`.
	- `kits` {model part: {attach: Hull | Turret, parts: [...], markings: {crosses, numbers}, camo_scale}}: node
	  `Kit_<part>`; camo_scale > 1 = smaller camo patches (big flat skirt plates).
	  Hull kits use hull coordinates; Turret kits turret-local coordinates (origin on the ring centre), so the node
	  sits at the identity in its attach frame. Camo: the attach node's pattern (spec node_camo), turret shift for
	  Turret kits.
	- `vertex_shade`: as the spec's, by node name; every Gun_* also gets the spec's rules for "Gun".
	The base glb is not built here; both builds sort their meshes (B047 fixes) so two builds are byte-identical."""
	deterministic()
	vs = bt.load_json(args.variants)
	nodes, meta = {}, {}
	for gid, g in vs["guns"].items():
		if gid.startswith("_"):
			continue
		gd = bt.load_json(os.path.join("data", "guns", gid + ".json"))
		muzzle_y = ring.y + gd["barrel_length_m"]
		block = spec["gun"] if g == "base" else g
		nm = "Gun_" + gid
		print("GUN %s barrel_length_m %.3f muzzle_y %.3f tip %.3f" % (gid, gd["barrel_length_m"], muzzle_y, block["profile"][-1][0]))
		nodes[nm] = build_gun(nm, block, trun, muzzle_y, problems)
		meta[nm] = {"extras": {"slot": "gun", "variant": gid, "attach": "Turret", "turret": vs.get("gun_turret", {}).get(gid, "base")},
					"loc": trun - ring, "muzzle": (0.0, muzzle_y - trun.y, 0.0), "camo_node": "Gun", "shade_node": "Gun"}
	d = Decals()
	for part, k in vs["kits"].items():
		if part.startswith("_"):
			continue
		tur = k["attach"] == "Turret"
		nm = "Kit_" + part
		nd = bt.Node(nm, world=ring if tur else (0, 0, 0), camo_shift=spec.get("turret_camo_shift", 0.0) if tur else 0.0)
		nd.weather_as = k["attach"]  # weathering factor of the node the kit attaches to
		for p in k["parts"]:
			build_part(nd, p)
		mk = k.get("markings", {})
		for c in mk.get("crosses", []):
			d.cross(nd, bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"]))), c["size"])
		for c in mk.get("numbers", []):
			d.number(nd, bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"]))), c)
		nodes[nm] = nd
		meta[nm] = {"extras": {"slot": "kit", "variant": k.get("variant", part), "attach": k["attach"], "for": k.get("for", "base")},
					"loc": Vector((0, 0, 0)), "camo_node": k["attach"], "shade_node": None, "camo_scale": k.get("camo_scale")}
	build_conversions(vs, spec, nodes, meta, d, problems)
	if problems:
		msg = "spec and data disagree by more than %.0f cm: %s" % (TOL * 100, ", ".join(problems))
		if args.strict:
			raise SystemExit("ERROR " + msg)
		print("WARN " + msg)

	obs = {}
	for nm, nd in nodes.items():
		canonical_order(nd.bm)
		pc = dict(spec["paint"])
		cn = meta[nm]["camo_node"]
		if cn in spec.get("node_camo", {}):
			pc["camo"] = spec["node_camo"][cn]
		k = meta[nm].get("camo_scale")
		if k:  # smaller patches on big flat plates (skirts): coordinates scaled, folded back into the slot
			orig = pal.camo_uv
			ha, hb = (m / 2 - 0.05 for m in pal.cfg["camo_slot_m"])

			def fold(x, half):
				t = (x + half) % (4 * half)
				return (t if t < 2 * half else 4 * half - t) - half
			pal.camo_uv = lambda pat, a, b, edge=False: orig(pat, fold(a * k, ha), fold(b * k, hb), edge)
			obs[nm] = bt.finalize(nd, pal, pc, spec.get("shading", "soft"), mats)
			pal.camo_uv = orig
		else:
			obs[nm] = bt.finalize(nd, pal, pc, spec.get("shading", "soft"), mats)
	for nm, ob in obs.items():
		for ao in spec.get("vertex_shade", []):
			if meta[nm]["shade_node"] and ao["node"] == meta[nm]["shade_node"]:
				vertex_shade(ob, ao)
		for ao in vs.get("vertex_shade", []):
			if ao["node"] == nm:
				vertex_shade(ob, ao)
		ob.location = meta[nm]["loc"]
		for k_, v_ in meta[nm]["extras"].items():
			ob[k_] = v_
		if "muzzle" in meta[nm]:
			mz = bpy.data.objects.new("Muzzle_" + meta[nm]["extras"]["variant"], None)
			bpy.context.scene.collection.objects.link(mz)
			mz.parent = ob
			mz.location = meta[nm]["muzzle"]

	tris = {nm: tri_count(ob) for nm, ob in obs.items()}
	print("TRIS %s_variants %s" % (spec["id"], json.dumps(tris)))
	# hit-box numbers (data terms) the kits change: hull width over the skirts, turret box over the turret skirt
	for nm, ob in obs.items():
		vv = [v.co for v in ob.data.vertices]
		if meta[nm]["extras"].get("slot") != "kit" or not vv:
			continue
		xs, ys, zs = [v.x for v in vv], [v.y for v in vv], [v.z for v in vv]
		if meta[nm]["extras"]["attach"] == "Hull":
			print("HITBOX %s hull frame: width over the part %.3f (|x| max %.3f), y %.3f..%.3f, z %.3f..%.3f" % (
				nm, 2 * max(abs(x) for x in xs), max(abs(x) for x in xs), min(ys), max(ys), min(zs), max(zs)))
		else:
			print("HITBOX %s turret frame (ring centre): width %.3f, length %.3f (y %.3f..%.3f, box centre %+.3f), z %.3f..%.3f above the ring" % (
				nm, max(xs) - min(xs), max(ys) - min(ys), min(ys), max(ys), (min(ys) + max(ys)) / 2, min(zs), max(zs)))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		export_glb(args.out)
		if vs.get("mount_guns"):
			glb_strip_dup_suffix(args.out)


def glb_strip_dup_suffix(path):
	"""Blender keeps object names unique, so a second `Muzzle_<gun>` (a gun posed for a conversion's mount, ADR 0038)
	exports as `Muzzle_<gun>.001`; the view looks the muzzle up by its plain name under its own gun node. Rename those
	glTF nodes back (glTF names need not be unique) and re-pack the GLB (deterministic)."""
	import re
	import struct
	out = bt.repo_path(path)
	b = open(out, "rb").read()
	jl = struct.unpack("<I", b[12:16])[0]
	j = json.loads(b[20:20 + jl])
	rest = b[20 + jl:]
	n = 0
	for nd in j.get("nodes", []):
		m = re.match(r"^(Muzzle_.+)\.\d{3}$", nd.get("name", ""))
		if m:
			nd["name"] = m.group(1)
			n += 1
	if not n:
		return
	js = json.dumps(j, separators=(",", ":")).encode()
	js += b" " * ((4 - len(js) % 4) % 4)
	body = struct.pack("<I", len(js)) + b"JSON" + js + rest
	open(out, "wb").write(b[:8] + struct.pack("<I", 12 + len(body)) + body)
	print("RENAMED %d duplicate muzzle node name(s) in %s" % (n, out))


# ----------------------------------------------------------------------------------------------- main

def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--spec", required=True)
	ap.add_argument("--out", default=None)
	ap.add_argument("--blend", default=None)
	ap.add_argument("--strict", action="store_true")
	ap.add_argument("--variants", default=None, help="variants spec: build <id>_variants.glb (ADR 0025) instead of the base")
	args = ap.parse_args(argv)
	spec = bt.load_json(args.spec)
	data = bt.load_json(spec["data"])
	pal = bt.Palette(bt.resolve(bt.load_json(spec["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(bt.TEX_DIR, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(bt.TEX_DIR, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False),
			"tank_track": bt.make_material("tank_track", trk_img, True)}

	dv = data_values(spec, data)
	bp = spec["blueprint"]
	ring = Vector((spec["ring_x"], dv["ring_y"], dv["ring_z"]))
	trun = Vector((spec["ring_x"], spec["trunnion_y"], dv["gun_axis_z"]))
	muzzle_y = dv["muzzle_y"]
	problems = []
	for k in ("ring_y", "ring_z", "gun_axis_z", "muzzle_y"):
		check(k, bp[k], dv[k], problems)
	deterministic()  # B047 (sorted bevels / canonical hulls / sorted meshes) and B053 (normals before the bevel)
	if args.variants:
		return build_variants(args, spec, pal, mats, ring, trun, problems)

	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		build_part(hull, p)
	sup = next(p for p in spec["hull"] if p["name"] == "superstructure")
	check("hull_roof_z", max(z for y, z in sup["profile_yz"]), dv["hull_roof_z"], problems)
	tur = bt.Node("Turret", origin=ring, camo_shift=spec.get("turret_camo_shift", 0.0))
	nodes["Turret"] = tur
	for p in spec["turret"]:
		build_part(tur, p)
	shell = next(p for p in spec["turret"] if p["name"] == "shell")
	shell_pts = shell["points"] if "points" in shell else [v for rg_ in shell["rings"] for v in rg_]
	check("turret_height", max(v[2] for v in shell_pts) - ring.z, dv["turret_height"], problems)
	nodes["Gun"] = build_gun("Gun", spec["gun"], trun, muzzle_y, problems)

	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = build_track(nodes, rg, side)
		build_wheels(nodes, rg, side)
	markings(nodes, spec["paint"].get("markings", {}))
	if problems:
		msg = "spec and data disagree by more than %.0f cm: %s" % (TOL * 100, ", ".join(problems))
		if args.strict:
			raise SystemExit("ERROR " + msg)
		print("WARN " + msg)

	obs = {}
	for nm, nd in nodes.items():
		canonical_order(nd.bm)
		pc = dict(spec["paint"])
		if nm in spec.get("node_camo", {}):  # e.g. a smaller, softer pattern on the turret so it separates from the hull
			pc["camo"] = spec["node_camo"][nm]
		obs[nm] = bt.finalize(nd, pal, pc, spec.get("shading", "soft"), mats)
	for ao in spec.get("vertex_shade", []):  # value contrast for readability (local z of the node)
		vertex_shade(obs[ao["node"]], ao)
	for nm, ob in obs.items():
		if nm == "Hull":
			continue
		if nm == "Gun":
			ob.parent = obs["Turret"]
			ob.location = trun - ring
		elif nm == "Turret":
			ob.parent = obs["Hull"]
			ob.location = ring
		else:
			ob.parent = obs["Hull"]
			ob.location = nodes[nm].origin
	muzzle = bpy.data.objects.new("Muzzle", None)
	bpy.context.scene.collection.objects.link(muzzle)
	muzzle.parent = obs["Gun"]
	muzzle.location = (0.0, muzzle_y - trun.y, 0.0)
	h = obs["Hull"]
	h["tank_id"] = spec["id"]
	h["track_link_pitch_m"] = round(pitch, 5)
	h["track_uv_note"] = "TrackL/TrackR: U across the track, V = belt length / link pitch (one link per texture tile); in Godot V grows in the direction the belt moves when driving forward"

	dg = bpy.context.evaluated_depsgraph_get()
	tris = {}
	for nm, ob in obs.items():
		me = ob.evaluated_get(dg).to_mesh()
		me.calc_loop_triangles()
		tris[nm] = len(me.loop_triangles)
		ob.evaluated_get(dg).to_mesh_clear()
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		out = bt.repo_path(args.out)
		os.makedirs(os.path.dirname(out), exist_ok=True)
		props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
		kw = dict(filepath=out, export_format="GLB", use_selection=False, export_apply=True, export_yup=True,
				  export_extras=True, export_vertex_color="NAME", export_vertex_color_name="Col", export_all_vertex_colors=False,
				  export_cameras=False, export_lights=False, export_animations=False, export_image_format="AUTO", export_materials="EXPORT")
		with foreign_props_stripped():  # B327: no mcp-for-blender props in the glb
			bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props})
		print("WROTE", out)


if __name__ == "__main__":
	main()
