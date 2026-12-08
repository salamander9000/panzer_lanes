"""panzer_lanes M5A1 Stuart builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_stuart.py -- \
        --spec assets/source/tanks/specs/stuart.json --out assets/models/tanks/stuart.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_stuart.py -- --spec assets/source/tanks/specs/stuart.json \
        --variants assets/source/tanks/specs/stuart_variants.json --out assets/models/tanks/stuart_variants.glb

Round 2 + realism opt-in (2026-12-01): builds stuart.glb (9,810 tris) and stuart_variants.glb, byte-identical between builds.

Same method as build_m4_75.py (David's blueprint-plane method, design/models/stuart/README.md). Part types, the
track loop and the data checks are copies of build_pz4g.py's, the worn-edge keys, star decals, the swappable gun,
finalize, export and the deterministic order copies of build_m4_75.py's (both @ 782809f, both in flux in another
task); the module depends only on build_tank.py. This module adds what the Stuart needs:

- M3/M5 running gear: single 20 x 6 in road wheels in 2 VVSS bogies per side, 3 return rollers on hull brackets,
  front 13-tooth sprocket with a pressed star hub, a big spoked trailing idler on the ground with its arm and
  volute spring housing (`build_wheels_stuart`).
- Welded hull and turret as convex plate groups (`convex` parts); the hull roof check reads the parts marked `roof`.
- Part key `edge_wear: false` and paint keys `weathering` / `weather_paint_scale` as build_m4_75.py (realism pass,
  ADR 0035; the weathering mask itself is build_tank.finalize).
- Base parts are bevelled with their normals updated (B053: the m4 / pz4g base builds skip box bevels; this is a new
  model, so it starts with the fixed behaviour). The hull roof CHECK reads the first point of the part marked `roof`.
- A gun block may have no single tube (`profile: null` + `tip_y`), e.g. the designed twin .50 (two barrels as parts).
- `data_fallback` in the spec: the shape values used, with a WARN, while `data/tanks/allies/stuart.json` does not
  exist yet (they are the data proposal).

Axes and node contract as build_tank.py: Blender +Y forward, +X right, +Z up, origin on the ground under the hull
centre; Hull (root) > Turret (origin on the ring) > Gun (origin on the trunnion) > Muzzle; TrackL/R, WheelsL/R.
"""
import argparse
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
from export_clean import foreign_props_stripped  # noqa: E402

# ===================================================== copied from build_pz4g.py @ 782809f (not imported: that module is in
# flux in another task): primitives, spec part types, track loop, sorted bevel with normals, data checks

TOL = 0.02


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


def build_part_plain(node, p):
	bm = node.bm
	before = set(bm.faces)
	faces = build_one(node, p)
	if p.get("bevel"):
		faces = node.bevel(faces, p["bevel"], p.get("bevel_segs", 1))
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
		hz = tr.get("horn")
		if hz and nn.y > hz.get("min_up", 0.85):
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


def _bevel_sorted(self, faces, w, segs=1, angle=30.0):
	"""bt.Node.bevel with the edges handed to bmesh in a fixed order (B047), and with the face normals updated
	first: Node.loft does not compute normals, so in build_tank.py's version calc_face_angle reads 0 for obox / box
	parts and their `bevel` is silently skipped (the base pz4g.glb is built that way and stays so)."""
	if w <= 0 or not faces:
		return faces
	self.bm.normal_update()
	edges = set()
	for f in faces:
		for e in f.edges:
			if e.is_manifold and e.calc_face_angle(0.0) > math.radians(angle):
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


# ===================================================== helpers copied from build_m4_75.py @ 782809f (not imported:
# that module is being changed by another task; keep these in step by hand or move generic ones into build_tank.py)

# ----------------------------------------------------------------------------------------------- deterministic convex

_convex = bt.Node.convex


def _convex_hull(self, pts, paint="base", dissolve_deg=0.5):
	"""bt.Node.convex with the interior / unused vertices de-duplicated before deleting them (bmesh can list a
	vertex in both, which build_tank.py's version rejects when some input points lie inside the hull)."""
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
	for f in faces:
		f.material_index = bt.pid(paint)
	bmesh.ops.recalc_face_normals(self.bm, faces=faces)
	return faces


def convex_canonical(self, pts, paint="base", dissolve_deg=0.5):
	"""bt.Node.convex, then the hull rebuilt in a canonical order (faces sorted by their coordinates, each loop
	starting at its smallest vertex). bmesh's convex_hull / dissolve_limit return the same plates in a varying
	order from run to run, which made the exported vertex order (and so the glb bytes) change between builds."""
	faces = _convex_hull(self, pts, paint, dissolve_deg)
	bm = self.bm
	polys = []
	for f in faces:
		co = [tuple(round(c, 6) for c in v.co) for v in f.verts]
		k = co.index(min(co))
		polys.append(co[k:] + co[:k])
	polys.sort()
	verts = list({v for f in faces for v in f.verts})
	bmesh.ops.delete(bm, geom=verts, context="VERTS")
	vmap = {}
	for co in sorted({c for p in polys for c in p}):
		vmap[co] = bm.verts.new(co)
	out = []
	for p in polys:
		f = bm.faces.new([vmap[c] for c in p])
		f.material_index = bt.pid(paint)
		out.append(f)
	bm.normal_update()
	return out


def bevel_sorted(self, faces, w, segs=1, angle=30.0):
	"""bt.Node.bevel with the edges handed to bmesh in a fixed order (build_tank.py collects them in a set, whose
	order follows memory addresses and changed the output vertex order between runs). Same result otherwise."""
	if w <= 0 or not faces:
		return faces
	edges = set()
	for f in faces:
		for e in f.edges:
			if e.is_manifold and e.calc_face_angle(0.0) > math.radians(angle):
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
	"""Sort verts and faces by geometry. bmesh.ops (duplicate for repeat / mirror, bevel, convex_hull) return
	their elements in an order that can follow memory addresses, so the same spec gave differently ordered
	(but identical) meshes; this makes the exported glb byte-identical between builds."""
	r = lambda v: tuple(round(c, 5) for c in v)
	fkey = {f: (r(f.calc_center_median()), tuple(r(v.co) for v in f.verts), f.material_index) for f in bm.faces}
	vk = {v: (r(v.co), sorted(fkey[f][:2] for f in v.link_faces)) for v in bm.verts}
	vrank = {v: i for i, v in enumerate(sorted(bm.verts, key=lambda v: vk[v]))}  # bmesh sort keys must be numbers
	frank = {f: i for i, f in enumerate(sorted(bm.faces, key=lambda f: fkey[f]))}
	bm.verts.sort(key=lambda v: vrank[v])
	bm.faces.sort(key=lambda f: frank[f])
	bm.verts.index_update()
	bm.faces.index_update()


bt.Node.convex = convex_canonical  # this build process only; build_tank.py itself is unchanged
# (bevel: _bevel_sorted below, which also updates normals first; bevel_sorted kept for reference)


EDGE_BREAK = [0.0]  # spec paint.edge_break: default share of bevel faces left unworn (per part: `edge_break`)


def build_part(node, p):
	"""build_part plus two worn-edge keys for cast parts, which have rounded edges instead of bevels:
	- `edge_paint`: the part's convex bevel faces take that swatch instead of the pale edge-wear twin;
	- `edge_break` (default spec paint.edge_break): that share of the bevel faces keeps the paint, so the worn
	  edges are broken like the pz4g's instead of continuous pinstripes;
	- `worn_bands` (broken by the same share, `break` per band): faces of the part whose normal lies in a band take `paint` (a worn line along the crest of a
	  rounded edge). Band metric = n.z / |(n.axis, n.z)| with |n.axis| > 0.2 (axis x: side-to-roof shoulders,
	  axis y with `sign`: deck-to-rear edge), or `z` (face centre height range, e.g. a turret roof rim)."""
	brk = p.get("edge_break", EDGE_BREAK[0])
	if not p.get("edge_paint") and not p.get("worn_bands") and not brk and p.get("edge_wear", True):
		return build_part_plain(node, p)
	before = set(node.bm.faces)
	build_part_plain(node, p)
	lay = node.edge_layer()
	lim = math.radians(5.0)
	new = [f for f in node.bm.faces if f not in before]
	if p.get("edge_wear", True) is False:  # thin plates / small fittings: bevel faces keep the paint (realism pass)
		for f in new:
			f[lay] = 0
	if p.get("edge_paint"):
		for f in new:
			if not f[lay]:
				continue
			f[lay] = 0
			if not any(e.is_manifold and not e.is_convex and e.calc_face_angle(0.0) > lim for e in f.edges):
				f.material_index = bt.pid(p["edge_paint"])
	if brk:  # broken worn edges: a fixed pseudo-random share of the bevel faces keeps the paint
		for f in new:
			if f.is_valid and f[lay]:
				c = f.calc_center_median()
				h = math.sin(round(c.x, 4) * 12.9898 + round(c.y, 4) * 78.233 + round(c.z, 4) * 37.719) * 43758.5453
				if h - math.floor(h) < brk:
					f[lay] = 0
	for band in p.get("worn_bands", []):
		lo, hi = band["range"]
		bb = band.get("break", brk)
		for f in new:
			if not f.is_valid:
				continue
			f.normal_update()
			n = f.normal
			c = f.calc_center_median()
			h = math.sin(round(c.x, 4) * 39.346 + round(c.y, 4) * 11.135 + round(c.z, 4) * 83.155) * 43758.5453
			if h - math.floor(h) < bb:  # broken like the bevel edges
				continue
			if band.get("axis") == "z":
				ok = lo <= c.z <= hi and (band.get("any_normal") or n.z > 0.2)
			else:
				a = n["xyz".index(band["axis"])] * band.get("sign", 1) if band.get("sign") else abs(n["xyz".index(band["axis"])])
				ok = a > 0.2 and n.z > 0 and lo <= n.z / math.hypot(a, n.z) <= hi
			if ok:
				f.material_index = bt.pid(band["paint"])


def track_connectors(nodes, rg, side):
	"""End connectors: one block per link joint on the outer track edge (outer face and top only, budget),
	following the same loop and sag as build_track."""
	tr = rg["track"]
	ec = tr.get("end_connector")
	if not ec:
		return
	tn = nodes["TrackL" if side < 0 else "TrackR"]
	sample, per = track_loop(rg)
	links = max(1, round(per / tr["link_pitch"]))
	pitch = per / links
	pts = sample(links * 2)[1::2]  # link joints, half a pitch between the link centres

	def nrm(ps):
		out = []
		for i in range(len(ps)):
			a, b = Vector(ps[i - 1]), Vector(ps[(i + 1) % len(ps)])
			d = (b - a).normalized()
			out.append(Vector((d.y, -d.x)))
		return out
	sup = sorted([rg["idler"]["y"]] + [y for y, z in rg["return_rollers"]["yz"]] + [rg["sprocket"]["y"]])
	amp = tr.get("sag", 0.0)
	nn = nrm(pts)
	sag = []
	for (y, z), n_ in zip(pts, nn):
		if amp and n_.y > 0.85 and sup[0] < y < sup[-1]:
			for a, b in zip(sup, sup[1:]):
				if a <= y <= b:
					z -= amp * math.sin(math.pi * (y - a) / (b - a))
					break
		sag.append((y, z))
	nn = nrm(sag)
	t = tr["thickness"]
	xo = side * (tr["x"][1] + ec["out"])
	xi = side * (tr["x"][1] - ec["w"] + ec["out"])
	for i, (y, z) in enumerate(sag):
		c, n_ = Vector((y, z)), nn[i]
		d = Vector((-n_.y, n_.x))
		lo, hi = -ec["below"], t + ec["above"]
		q = [c + d * (-ec["len"] / 2) + n_ * lo, c + d * (ec["len"] / 2) + n_ * lo, c + d * (ec["len"] / 2) + n_ * hi, c + d * (-ec["len"] / 2) + n_ * hi]
		vo = [tn.bm.verts.new((xo, p_.x, p_.y)) for p_ in q]
		vi = [tn.bm.verts.new((xi, p_.x, p_.y)) for p_ in q]
		fs = [tn.bm.faces.new(vo), tn.bm.faces.new((vo[2], vo[3], vi[3], vi[2]))]  # outer face and top: what the cameras see
		vv = (per * (i + 0.5) / links) / pitch
		for f in fs:
			f.material_index = bt.pid("track_tex")
			for loop in f.loops:
				loop[tn.uv].uv = (0.02, vv)
		bmesh.ops.recalc_face_normals(tn.bm, faces=fs)


# ----------------------------------------------------------------------------------------------- star decals

def star_rows(n):
	"""n x n cell bitmap (top row first) of a five-point star, point up."""
	R, r_in = 0.5, 0.5 * 0.382
	pts = []
	for k in range(10):
		a = math.pi / 2 + k * math.pi / 5
		rr = R if k % 2 == 0 else r_in
		pts.append((rr * math.cos(a), rr * math.sin(a)))

	def inside(x, y):
		c = False
		for i in range(10):
			(x1, y1), (x2, y2) = pts[i], pts[(i + 1) % 10]
			if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
				c = not c
		return c
	rows = []
	for r in range(n):
		y = 0.5 - (r + 0.5) / n - 0.03  # star centred on its circumcircle
		rows.append([inside((c + 0.5) / n - 0.5, y) for c in range(n)])
	return rows


def star(node, bvh, c, u, up, size, cells, max_run, lift, paint="white"):
	"""Projected star: row runs (max `max_run` cells long) as quads, each corner moved onto the surface below
	(ray along -normal from 0.3 m out) and lifted `lift` off it, so the decal follows a curved casting."""
	c, u, up = Vector(c), Vector(u).normalized(), Vector(up).normalized()
	n = u.cross(up)
	rows = star_rows(cells)
	cell = size / cells

	def proj(p):
		o = p + n * 0.3
		hit, nrm, _, _ = bvh.ray_cast(o, -n, 0.6)
		return (hit + n * lift) if hit is not None else p + n * lift
	faces = []
	for r, row in enumerate(rows):
		ci = 0
		while ci < cells:
			if not row[ci]:
				ci += 1
				continue
			e = ci
			while e + 1 < cells and row[e + 1] and e + 1 - ci < max_run:
				e += 1
			x0, x1 = (ci - cells / 2) * cell, (e + 1 - cells / 2) * cell
			y1, y0 = (cells / 2 - r) * cell, (cells / 2 - r - 1) * cell
			vs = [node.bm.verts.new(proj(c + u * x + up * y)) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
			f = node.bm.faces.new(vs)
			f.material_index = bt.pid(paint)
			faces.append(f)
			ci = e + 1
	return faces


def star_mesh(node, bvh, c, u, up, size, sub, lift, paint="white"):
	"""Five-point star as real geometry: a fan of 10 triangles from the centre (crisp outline at any distance),
	each split `sub` times into 4 so its vertices can follow a curved casting; every vertex is moved onto the
	surface below (ray along -normal) and lifted `lift` off it."""
	c, u, up = Vector(c), Vector(u).normalized(), Vector(up).normalized()
	n = u.cross(up)
	R, ri = size / 2, size / 2 * 0.382
	ring = []
	for k in range(10):
		a = math.pi / 2 + k * math.pi / 5
		rr = R if k % 2 == 0 else ri
		ring.append((rr * math.cos(a), rr * math.sin(a)))
	tris = [((0.0, 0.0), ring[k], ring[(k + 1) % 10]) for k in range(10)]
	for _ in range(sub):
		nt = []
		for a, b, d in tris:
			ab = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
			bd = ((b[0] + d[0]) / 2, (b[1] + d[1]) / 2)
			da = ((d[0] + a[0]) / 2, (d[1] + a[1]) / 2)
			nt += [(a, ab, da), (ab, b, bd), (da, bd, d), (ab, bd, da)]
		tris = nt
	vmap = {}

	def vert(q):
		k = (round(q[0], 6), round(q[1], 6))
		if k not in vmap:
			p_ = c + u * q[0] + up * q[1]
			hit = bvh.ray_cast(p_ + n * 0.3, -n, 0.6)[0] if bvh is not None else None  # flat: no projection
			vmap[k] = node.bm.verts.new((hit if hit is not None else p_) + n * lift)
		return vmap[k]
	faces = []
	for t in tris:
		f = node.bm.faces.new([vert(q) for q in t])
		f.material_index = bt.pid(paint)
		faces.append(f)
	return faces


def markings(nodes, mk):
	bvhs = {}
	for s in mk.get("stars", []):
		nd = nodes[s.get("node", "Hull")]
		if nd.name not in bvhs:  # surface as built before any decal
			nd.bm.normal_update()
			bvhs[nd.name] = BVHTree.FromBMesh(nd.bm)
		if "sub" in s:
			star_mesh(nd, None if s.get("flat") else bvhs[nd.name], s["c"], s["u"], s["up"], s["size"], s["sub"], s.get("lift", 0.004), s.get("paint", "white"))
		else:
			star(nd, bvhs[nd.name], s["c"], s["u"], s["up"], s["size"], s.get("cells", 19), s.get("max_run", 3),
				 s.get("lift", 0.004), s.get("paint", "white"))
	if mk.get("numbers"):
		raise ValueError("numbers markings need build_pz4g.Decals; not supported in build_stuart.py")


# ----------------------------------------------------------------------------------------------- gun (swappable)

def load_gun(spec):
	"""The gun block: `spec["gun"]`, or the JSON file named by `spec["gun_ref"]` (repo-relative) when a variant
	spec swaps the gun (e.g. 76 mm M1 or 105 mm howitzer on the same hull and turret)."""
	if spec.get("gun_ref"):
		return bt.load_json(spec["gun_ref"])
	return spec["gun"]


def build_gun_tube(g, trun, muzzle_y, problems):
	"""Gun node: everything that elevates with the gun, self-contained. `profile` = [[y, r]] lathe of the tube
	along +Y (world y, tip = ring y + data barrel length), `segs`, optional `paints`; `parts` = ordinary spec parts
	in world coordinates (gun shield / mantlet, sleeve, ports, muzzle brake). Origin = trunnion (spec trunnion_y,
	data gun axis height). Fixed turret parts (rotor shield, cheek ears) stay in `turret`."""
	gun = bt.Node("Gun", origin=trun)
	m = bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0))
	gun.lathe([(r, y) for y, r in g["profile"]], m, g["segs"], g.get("paints", "base"), "grille", "grille")
	for p in g.get("parts", []):
		build_part(gun, p)
	if abs(g["profile"][-1][0] - muzzle_y) > TOL:
		check("gun_tip_y", g["profile"][-1][0], muzzle_y, problems)
	return gun

def shade(ob, ao):
	"""One spec `vertex_shade` rule: value multiplier along a node-local axis, or by face slope (`axis` nz)."""
	me = ob.data
	col = me.color_attributes["Col"]
	for poly in me.polygons:
		for li in poly.loop_indices:
			if ao.get("axis") == "nz":  # by face slope: tops lighter than sides
				z = poly.normal.z
			else:
				z = me.vertices[me.loops[li].vertex_index].co["xyz".index(ao.get("axis", "z"))]
			t = min(max((z - ao["z0"]) / (ao["z1"] - ao["z0"]), 0.0), 1.0)
			k = ao["k0"] + (ao["k1"] - ao["k0"]) * t * t * (3 - 2 * t)
			c = col.data[li].color
			col.data[li].color = (c[0] * k, c[1] * k, c[2] * k, c[3])


def finalize_nodes(nodes, spec, pal, mats, role=None):
	"""Sorted, finalized objects; spec vertex_shade rules applied by node name (`role` maps a node name to the
	base node whose rules it takes, e.g. Hull_m4a2 -> Hull)."""
	obs = {}
	wscale = spec["paint"].get("weather_paint_scale", {}) if spec["paint"].get("weathering") is not None else {}
	for nm, nd in nodes.items():
		canonical_order(nd.bm)
		pc = dict(spec["paint"])
		if nm in spec.get("node_camo", {}):
			pc["camo"] = spec["node_camo"][nm]
		scaled = [(f.index, wscale[bt.PAINTS[f.material_index]]) for f in nd.bm.faces if bt.PAINTS[f.material_index] in wscale]
		obs[nm] = bt.finalize(nd, pal, pc, spec.get("shading", "soft"), mats)
		if scaled:  # paint.weather_paint_scale (as build_m4_75.py): e.g. the stars take only light weathering (mask x k)
			me = obs[nm].data
			col = me.color_attributes["Col"]
			for fi, k in scaled:
				for li in me.polygons[fi].loop_indices:
					c = col.data[li].color
					col.data[li].color = (c[0], c[1], c[2], 1.0 - (1.0 - c[3]) * k)
	for ao in spec.get("vertex_shade", []):  # value contrast for readability (node-local axis)
		for nm, ob in obs.items():
			if (role or {}).get(nm, nm) == ao["node"]:
				shade(ob, ao)
	return obs


def tri_counts(obs):
	dg = bpy.context.evaluated_depsgraph_get()
	tris = {}
	for nm, ob in obs.items():
		me = ob.evaluated_get(dg).to_mesh()
		me.calc_loop_triangles()
		tris[nm] = len(me.loop_triangles)
		ob.evaluated_get(dg).to_mesh_clear()
	return tris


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


def report_problems(problems, strict):
	if problems:
		msg = "spec and data disagree by more than %.0f cm: %s" % (TOL * 100, ", ".join(problems))
		if strict:
			raise SystemExit("ERROR " + msg)
		print("WARN " + msg)


bt.Node.bevel = _bevel_sorted  # base and variants: normals updated before bevelling, sorted edges (B047 / B053)


# ----------------------------------------------------------------------------------------------- data

def load_data(spec):
	"""The tank's data file (for the CHECK lines), or the spec's `data_fallback` (WARN) while it does not exist. The
	geometry itself follows the drawing: ring, gun axis and muzzle come from `data_fallback` (= the measured values,
	the data proposal), as build_pz2.py applies its proposal over the data file."""
	path = bt.repo_path(spec["data"])
	if os.path.exists(path):
		return bt.load_json(spec["data"])
	print("WARN data file %s missing: using the spec's data_fallback (= data proposal)" % spec["data"])
	return spec["data_fallback"]


def gun_barrel_length(gid, proposal):
	"""Ring-to-muzzle of a variant gun: the variants spec's data_proposal (measured / designed) first, the gun's data
	file otherwise; a CHECK line compares the two."""
	p = os.path.join("data", "guns", gid + ".json")
	data_v = bt.load_json(p).get("barrel_length_m") if os.path.exists(bt.repo_path(p)) else None
	if proposal is None:
		return data_v
	if data_v is not None:
		print("CHECK %-14s blueprint/model %.3f data %.3f diff %+.3f %s" % ("barrel_" + gid, proposal, data_v, proposal - data_v,
																		 "WARN" if abs(proposal - data_v) > TOL else "ok"))
	return proposal


# ----------------------------------------------------------------------------------------------- gun

def build_gun(g, trun, muzzle_y, problems, name="Gun"):
	"""build_gun_tube, plus guns without a single tube (`profile` null): `tip_y` is checked instead."""
	if g.get("profile"):
		gun = build_gun_tube(g, trun, muzzle_y, problems)
		gun.name = name
		return gun
	gun = bt.Node(name, origin=trun)
	for p in g.get("parts", []):
		build_part(gun, p)
	if abs(g["tip_y"] - muzzle_y) > TOL:
		check("gun_tip_y", g["tip_y"], muzzle_y, problems)
	return gun


# ----------------------------------------------------------------------------------------------- running gear

def build_wheels_stuart(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	wc = rg["wheel_x"]
	rw = rg["road_wheels"]
	ho = rw.get("holes")
	for y in rw["y"]:  # single 20 x 6 in tyred wheel, dished pressed disc with openings
		lathe_x(wn, [tuple(p) for p in rw["profile"]], side * (wc + rw["width"] / 2), side, y, rw["z"], rw["segs"],
				   rw["paints"], rw.get("hub_paint", "base"), "base")
		if ho:
			xh = side * (wc + rw["width"] / 2 - ho["a"])
			m0 = bt.frame((xh, y, rw["z"]), (0, 1, 0), (0, 0, side), (side, 0, 0))
			for k in range(ho["n"]):
				ang = 2 * math.pi * (k + 0.5) / ho["n"]
				c = (ho["rc"] * math.cos(ang), ho["rc"] * math.sin(ang))
				wn.flat([(c[0] + px, c[1] + py) for px, py in bt.circle(ho["r"], ho.get("sides", 6))], m0, "grille")
	bg = rg["bogies"]  # VVSS bogies: parts relative to the pair centre, arms from the gudgeon to the hubs
	for k in range(0, len(rw["y"]), 2):
		y0, y1 = rw["y"][k], rw["y"][k + 1]
		yc = (y0 + y1) / 2
		for part in bg["parts"]:
			t = part.get("type", "obox")
			if t == "lathe":
				p0 = Vector(part["p0"])
				m = bt.axis_frame((side * p0.x, yc + p0.y, p0.z), part.get("dir", (0, 0, 1)))
				pnt = part.get("paint", "base")
				wn.lathe([tuple(x) for x in part["profile"]], m, part.get("segs", 8), pnt, pnt, pnt)
			elif t == "cyl":
				p0, p1 = Vector(part["p0"]), Vector(part["p1"])
				cyl(wn, (side * p0.x, yc + p0.y, p0.z), (side * p1.x, yc + p1.y, p1.z), part["r"], part.get("segs", 8),
					   part.get("paint", "base"))
			else:
				c = Vector(part["c"])
				rot = list(part.get("rot", (0, 0, 0)))
				if side < 0:
					rot = [rot[0], -rot[1], -rot[2]]
				f = obox(wn, (side * c.x, yc + c.y, c.z), part["size"], rot, part.get("paint", "base"))
				if part.get("bevel"):
					wn.bevel(f, part["bevel"])
		for yw in (y0, y1):
			a = Vector((side * bg["arm_x"], yc + math.copysign(bg["pivot_dy"], yw - yc), bg["pivot_z"]))
			b = Vector((side * bg["arm_x"], yw, rw["z"]))
			d = b - a
			ang = math.degrees(math.atan2(d.z, d.y))
			obox(wn, (a + b) / 2, (bg["arm_w"], d.length + bg["arm_h"], bg["arm_h"]), (ang, 0, 0), "base")
	rr = rg["return_rollers"]  # on short brackets from the lower hull side
	for y, z in rr["yz"]:
		lathe_x(wn, [tuple(p) for p in rr["profile"]], side * (wc + rr["width"] / 2), side, y, z, rr["segs"], rr["paints"],
				   "steel_dark", "base")
		bs = rr["bracket"]["size"]
		x_in = rg["hull_x"]
		x_out = wc - rr["width"] / 2
		obox(wn, (side * (x_in + x_out) / 2, y, z), (x_out - x_in, bs[1], bs[2]), (0, 0, 0), "base")
	sp = rg["sprocket"]  # toothed plate + pressed star hub
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * i / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	for dx in sp["ring_dx"]:
		annulus_x(wn, outer, inner, side * (wc + dx), sp["ring_w"], "base", inner_wall=False)
	lathe_x(wn, [tuple(p) for p in sp["hub_profile"]], side * (wc + sp["hub_out"]), side, sp["y"], sp["z"], sp["segs"],
			   sp.get("hub_paints", "base"), "steel_dark", "base")
	for i in range(sp.get("star_ribs", 0)):  # raised ribs of the pressed star (Stuart sprocket)
		a = 2 * math.pi * (i + 0.5) / sp["star_ribs"]
		rm = (sp["inner_r"] + sp["root_r"]) / 2
		c = (side * (wc + sp["hub_out"] - 0.01), sp["y"] + rm * math.cos(a), sp["z"] + rm * math.sin(a))
		obox(wn, c, (0.02, sp["root_r"] - sp["inner_r"], 0.025), (math.degrees(a), 0, 0), "base")
	for i in range(sp.get("bolts", 0)):
		a = 2 * math.pi * (i + 0.5) / sp["bolts"]
		cy_, cz_ = sp["y"] + sp["bolt_rc"] * math.cos(a), sp["z"] + sp["bolt_rc"] * math.sin(a)
		x0 = side * (wc + sp["hub_out"] - sp["bolt_a"])
		cyl(wn, (x0, cy_, cz_), (x0 + side * sp["bolt_h"], cy_, cz_), sp["bolt_r"], 4, "steel_dark")
	fd = sp["drive"]
	cyl(wn, (side * fd["x"][0], sp["y"] + fd["dy"], sp["z"]), (side * fd["x"][1], sp["y"] + fd["dy"], sp["z"]), fd["r"],
		   fd.get("segs", 10), "base")
	idl = rg["idler"]  # spoked trailing idler: rim ring, hub, spokes, arm to the hull pivot, spring housing
	xo = side * (wc + idl["width"] / 2)
	n = idl["segs"]
	ring_o = [(idl["y"] + idl["r"] * math.cos(2 * math.pi * i / n), idl["z"] + idl["r"] * math.sin(2 * math.pi * i / n)) for i in range(n)]
	ring_i = [(idl["y"] + idl["rim"]["r_in"] * math.cos(2 * math.pi * i / n), idl["z"] + idl["rim"]["r_in"] * math.sin(2 * math.pi * i / n))
			  for i in range(n)]
	annulus_x(wn, ring_o, ring_i, side * wc, idl["width"], idl["rim"]["paints"][0])
	spk = idl["spokes"]
	cyl(wn, (side * (wc - idl["width"] / 2), idl["y"], idl["z"]), (side * (wc + idl["width"] / 2 + 0.03), idl["y"], idl["z"]),
		   spk["r_hub"], 10, "base")
	for i in range(spk["n"]):
		a = 2 * math.pi * (i + 0.5) / spk["n"]
		rm = (spk["r_hub"] + idl["rim"]["r_in"]) / 2
		c = (side * (wc + idl["width"] / 2 - 0.03), idl["y"] + rm * math.cos(a), idl["z"] + rm * math.sin(a))
		obox(wn, c, (spk["t"], idl["rim"]["r_in"] - spk["r_hub"] + 0.02, spk["w"]), (math.degrees(a), 0, 0), "base")
	arm = idl["arm"]
	a = Vector((side * arm["pivot"][0], arm["pivot"][1], arm["pivot"][2]))
	b = Vector((side * arm["pivot"][0], idl["y"], idl["z"]))
	d = b - a
	obox(wn, (a + b) / 2, (arm["w"], d.length + arm["h"], arm["h"]), (math.degrees(math.atan2(d.z, d.y)), 0, 0), "base")
	sh = idl["spring_housing"]
	obox(wn, (side * sh["c"][0], sh["c"][1], sh["c"][2]), sh["size"], (0, 0, 0), "base")
	return wn


# ----------------------------------------------------------------------------------------------- base build steps

def build_nodes(spec, dv, ring, trun, muzzle_y, problems):
	"""Every node of the base model (bmesh, not finalized); returns (nodes, link pitch). Same order as """
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		build_part(hull, p)
	# hull roof = the fighting-compartment roof the ring sits on: first point of the `roof` part (its front roof corner)
	roof = [(p.get("points") or p.get("profile_yz"))[0][-1] for p in spec["hull"] if p.get("roof")]
	check("hull_roof_z", max(roof), dv["hull_roof_z"], problems)
	tur = bt.Node("Turret", origin=ring)
	nodes["Turret"] = tur
	for p in spec["turret"]:
		build_part(tur, p)
	shell = next(p for p in spec["turret"] if p["name"] == "shell")
	check("turret_height", max(v[2] for v in shell["points"]) - ring.z, dv["turret_height"], problems)
	nodes["Gun"] = build_gun(load_gun(spec), trun, muzzle_y, problems)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = build_track(nodes, rg, side)
		track_connectors(nodes, rg, side)
		build_wheels_stuart(nodes, rg, side)
	markings(nodes, spec["paint"].get("markings", {}))
	return nodes, pitch


# ----------------------------------------------------------------------------------------------- variants (ADR 0025)

def build_variants(args, spec, pal, mats, dv, ring, trun, muzzle_y, problems):
	"""stuart_variants.glb: `Hull_m5a1`, `Turret_m5a1`, `Gun_m6_37` (base copies, extras `base`) and every other gun
	of the variants spec as `Gun_<id>` + `Muzzle_<id>` (pose in the Turret frame). Like build_variants, guns only
	plus base copies; hull / turret variants and kits are not needed for the Stuart yet."""
	vs = bt.load_json(args.variants)
	base_nodes, _ = build_nodes(spec, dv, ring, trun, muzzle_y, problems)
	for nm in ("TrackL", "TrackR", "WheelsL", "WheelsR"):
		base_nodes.pop(nm).bm.free()
	bh = next(k for k, v in vs["hulls"].items() if v == "base")
	btu = next(k for k, v in vs["turrets"].items() if v == "base")
	bgun = next(k for k, v in vs["guns"].items() if v == "base")
	gt = vs.get("gun_turret", {})
	rename = {"Hull": "Hull_" + bh, "Turret": "Turret_" + btu, "Gun": "Gun_" + bgun}
	meta = {"Hull_" + bh: {"extras": {"slot": "hull", "variant": bh, "attach": "Hull", "base": True}, "loc": Vector((0, 0, 0))},
			"Turret_" + btu: {"extras": {"slot": "turret", "variant": btu, "attach": "Hull", "base": True}, "loc": ring.copy()},
			"Gun_" + bgun: {"extras": {"slot": "gun", "variant": bgun, "attach": "Turret", "turret": gt.get(bgun, btu), "base": True},
							"loc": trun - ring, "muzzle": (0.0, muzzle_y - trun.y, 0.0)}}
	obs = {rename[k]: v for k, v in finalize_nodes(base_nodes, spec, pal, mats).items()}
	for nm, ob in obs.items():
		ob.name = nm
		ob.data.name = nm
	nodes, role = {}, {}
	prop = vs.get("data_proposal", {})
	for gid, g in vs["guns"].items():
		if g == "base" or gid.startswith("_"):
			continue
		bl = gun_barrel_length(gid, prop.get("guns", {}).get(gid, {}).get("barrel_length_m"))
		my = ring.y + bl
		tr = Vector((ring.x, g.get("trunnion_y", spec["trunnion_y"]), trun.z))
		tip = g["profile"][-1][0] if g.get("profile") else g["tip_y"]
		print("GUN %s barrel_length_m %.3f muzzle_y %.3f tip %.3f trunnion_y %.3f" % (gid, bl, my, tip, tr.y))
		nm = "Gun_" + gid
		nodes[nm], role[nm] = build_gun(g, tr, my, problems, nm), "Gun"
		meta[nm] = {"extras": {"slot": "gun", "variant": gid, "attach": "Turret", "turret": gt.get(gid, btu)}, "loc": tr - ring,
					"muzzle": (0.0, my - tr.y, 0.0)}
	report_problems(problems, args.strict)
	obs.update(finalize_nodes(nodes, spec, pal, mats, role))
	for nm, ob in obs.items():
		ob.location = meta[nm]["loc"]
		for k_, v_ in meta[nm]["extras"].items():
			ob[k_] = v_
		if "muzzle" in meta[nm]:
			mz = bpy.data.objects.new("Muzzle_" + meta[nm]["extras"]["variant"], None)
			bpy.context.scene.collection.objects.link(mz)
			mz.parent = ob
			mz.location = meta[nm]["muzzle"]
	tris = tri_counts(obs)
	print("TRIS %s_variants %s" % (spec["id"], json.dumps(tris)))
	for nm, ob in obs.items():
		vv = [v.co for v in ob.data.vertices]
		lo = [min(v[i] for v in vv) for i in range(3)]
		hi = [max(v[i] for v in vv) for i in range(3)]
		print("EXTENT %-22s x %+.3f..%+.3f  y %+.3f..%+.3f  z %+.3f..%+.3f (node-local, Blender axes)" % (nm, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2]))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		export_glb(args.out)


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
	data = load_data(spec)
	pal = bt.Palette(bt.resolve(bt.load_json(spec["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(bt.TEX_DIR, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(bt.TEX_DIR, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False),
			"tank_track": bt.make_material("tank_track", trk_img, True)}
	dv = data_values(spec, data)  # the data file: CHECK lines only
	mv = data_values(spec, spec["data_fallback"])  # the model's own (measured) values: geometry
	bp = spec["blueprint"]
	ring = Vector((spec["ring_x"], mv["ring_y"], mv["ring_z"]))
	trun = Vector((spec["ring_x"], spec["trunnion_y"], mv["gun_axis_z"]))
	muzzle_y = mv["muzzle_y"]
	problems = []
	for k in ("ring_y", "ring_z", "gun_axis_z", "muzzle_y"):
		check(k, bp[k], dv[k], problems)
	EDGE_BREAK[0] = spec["paint"].get("edge_break", 0.0)
	if args.variants:
		return build_variants(args, spec, pal, mats, dv, ring, trun, muzzle_y, problems)
	nodes, pitch = build_nodes(spec, dv, ring, trun, muzzle_y, problems)
	report_problems(problems, args.strict)
	obs = finalize_nodes(nodes, spec, pal, mats)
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
	tris = tri_counts(obs)
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		export_glb(args.out)


if __name__ == "__main__":
	main()
