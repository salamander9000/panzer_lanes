"""panzer_lanes Pz III family builder (Pz III, StuG III): explicit-coordinate spec -> one .glb (ADR 0017).

    blender -b --factory-startup -P assets/source/tanks/build_pz3.py -- \
        --spec assets/source/tanks/specs/pz3.json --out assets/models/tanks/pz3.glb [--blend x.blend] [--strict]
    ... --variants assets/source/tanks/specs/pz3_variants.json --out assets/models/tanks/pz3_variants.glb

Same method and spec format as build_pz4g.py (David's blueprint-plane method): every hull / turret part is a list
of coordinates in metres read off the aligned drawing views (Blender X right, Y forward, Z up, origin on the ground
under the hull centre). This module is self-contained on purpose (the parallel `model-realism` task changes
build_pz4g.py); it imports only build_tank.py for the palette, camo, edge wear, grime, materials and decals.

Reuse for the StuG III (same chassis): a spec may `include` other spec files (repo-relative). Their `hull` parts
come first, their `running_gear` is the default; the including spec's keys win. `specs/pz3_chassis.json` holds the
Pz III J/L lower hull, fenders, chassis details and the torsion-bar running gear (6 road wheels, 3 return rollers,
front sprocket, rear idler); a StuG spec includes it and adds its superstructure.

Differences from build_pz4g.py:
- The geometry follows the spec's `blueprint` block (the drawing wins, ADR 0017); the data file is only compared
  (CHECK lines, WARN above 2 cm, --strict fails). No data file: `CHECK skipped`.
- Gun ids come from one mapping (`gun_ids`: role -> data gun id); variants name their guns by role.
- Deterministic in every build (canonical convex hulls, sorted bevel edges with normals updated so box / obox
  bevels apply (B053 does not apply here), sorted verts / faces before finalize: B047).
- Torsion-bar running gear (`build_wheels_torsion`): twin-disc road wheels with holes, trailing arms, bump stops,
  dampers, rollers on brackets, toothed sprocket rings with a dished hub, spoked idler.
- Guns may carry their own mantlet (`parts`), elevating with the tube; `trunnion_y` per gun.
- Kits (`Kit_<model part>`) with part types `skirt_plate` (optional `x_per_y` plan angle) and `wall` (`inner_paint`).
- Realism recipe (art_style "Realism pass"): opt-in `paint.weathering` (mask baked by build_tank.finalize; kits
  weather like their attach node), part key `edge_wear: false` for thin plates / fittings, bevels with normals updated.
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


# ----------------------------------------------------------------------------------------------- determinism

def _convex_canonical(self, pts, paint="base", dissolve_deg=0.5):
	"""Convex hull of explicit points, plates merged, rebuilt in a canonical order (B047)."""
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


def _bevel_sorted(self, faces, w, segs=1, angle=30.0):
	"""bt.Node.bevel with normals updated first and the edges in a fixed order (B047, B053)."""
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
	"""Patch the shared Node for this build process only (build_tank.py itself is unchanged)."""
	bt.Node.convex = _convex_canonical
	bt.Node.bevel = _bevel_sorted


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
	faces = node.loft([(bt.rect(sx, sy), -sz / 2), (bt.rect(sx, sy), sz / 2)], m, paint, paint, paint)
	bmesh.ops.recalc_face_normals(node.bm, faces=faces)
	return faces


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
	if t == "loft_rings":
		return loft3(node, p["rings"], paint, p.get("cap0", True), p.get("cap1", True))
	if t == "convex":
		pts = [tuple(v) for v in p["points"]]
		if p.get("mirror_points"):
			mx = p.get("mirror_x", 0.0)
			pts += [(2 * mx - x, y, z) for x, y, z in pts if abs(x - mx) > 1e-6]
		return node.convex(pts, paint)
	if t == "cyl":
		return cyl(node, p["p0"], p["p1"], p["r"], p.get("segs", 12), paint, p.get("caps", True), p.get("r1"))
	if t == "box":
		lo, hi = p["min"], p["max"]
		return obox(node, [(a + b) / 2 for a, b in zip(lo, hi)], [b - a for a, b in zip(lo, hi)], (0, 0, 0), paint)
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
	if t == "wall":  # open plan polyline [[x, y]] -> plate of thickness t from z0 to z1 (mitred corners)
		faces = node.wall([tuple(v) for v in p["points_xy"]], p["z"][0], p["z"][1], p["thickness"], paint)
		if p.get("inner_paint"):  # faces looking towards the polyline's centre (`centre_xy`, default the origin)
			cx, cy = p.get("centre_xy", (0.0, 0.0))
			for f in faces:
				f.normal_update()
				c = f.calc_center_median()
				if abs(f.normal.z) < 0.5 and f.normal.x * (c.x - cx) + f.normal.y * (c.y - cy) < 0:
					f.material_index = bt.pid(p["inner_paint"])
		return faces
	if t == "skirt_plate":  # flat plate outside the track: polygon in (y, z), outer face x leaning with z (and y)
		x0, x1 = p["x_out"]  # outer face x at z_lean[0] / z_lean[1]
		z0, z1 = p["z_lean"]
		dxy = p.get("x_per_y", [0.0, 0.0])  # optional plan angle: x += k * (y - y_ref) (bent front plates)
		th = p["thickness"]
		pts = []
		for y, z in p["poly_yz"]:
			xo = x0 + (x1 - x0) * (z - z0) / (z1 - z0) + dxy[0] * (y - dxy[1])
			pts += [(xo, y, z), (xo - th, y, z)]
		faces = node.convex(pts, paint)
		if p.get("inner_paint"):
			for f in faces:
				if f.normal.x < -0.5:
					f.material_index = bt.pid(p["inner_paint"])
		return faces
	raise ValueError("unknown part type " + t)


def build_part(node, p):
	bm = node.bm
	before = set(bm.faces)
	faces = build_one(node, p)
	if p.get("bevel"):
		node.bevel(faces, p["bevel"], p.get("bevel_segs", 1))
	new = [f for f in bm.faces if f not in before]
	if p.get("edge_wear", True) is False:  # thin plates / fittings: bevel faces keep the paint (no pale rim, reads as tape)
		lay = node.edge_layer()
		for f in new:
			if f.is_valid:
				f[lay] = 0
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
	"""Convex loop (y, z) around sprocket, idler, wheels and rollers, evenly resampled."""
	circles = [(rg["sprocket"]["y"], rg["sprocket"]["z"], rg["sprocket"]["track_r"]),
			   (rg["idler"]["y"], rg["idler"]["z"], rg["idler"]["track_r"])]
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


def _normals(pts):
	res = []
	for i in range(len(pts)):
		a, b = Vector(pts[i - 1]), Vector(pts[(i + 1) % len(pts)])
		d = (b - a).normalized()
		res.append(Vector((d.y, -d.x)))
	return res


def build_track(nodes, rg, side):
	"""Track belt (outer, edge, inner faces) with one grouser block per link and guide horns on the top run."""
	tr = rg["track"]
	sample, per = track_loop(rg)
	links = max(1, round(per / tr["link_pitch"]))
	pitch = per / links
	t = tr["thickness"]
	sup = sorted([rg["idler"]["y"]] + [y for y, z in rg["return_rollers"]["yz"]] + [rg["sprocket"]["y"]])
	amp = tr.get("sag", 0.0)

	def sag(pts):
		nn = _normals(pts)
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
	nrm = _normals(outline)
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
	g = tr["grouser"]
	centres = sag(sample(links))
	cn = _normals(centres)
	for i, (cy, cz) in enumerate(centres):
		c = Vector((cy, cz))
		nn = cn[i]
		d = Vector((-nn.y, nn.x))
		base = c + nn * t
		gh = g["h"][i % len(g["h"])] if isinstance(g["h"], list) else g["h"]
		corners = [base + d * a + nn * h for a, h in ((-g["len"] / 2, 0.0), (g["len"] / 2, 0.0), (g["len"] / 2 * 0.75, gh), (-g["len"] / 2 * 0.75, gh))]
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


def build_wheels_torsion(nodes, rg, side):
	"""Pz III torsion-bar running gear of one side (one mesh, no spin): twin-disc rubber-tyred road wheels with
	lightening holes and a dark hub cap, trailing swing arms to the hull, bump stops, dampers, return rollers on
	brackets, a toothed two-ring sprocket with a dished hub and holes, a spoked two-ring idler."""
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	wc = rg["wheel_x"]
	rw = rg["road_wheels"]
	xo = side * (wc + rw["width"] / 2)
	ho = rw.get("holes")
	for y in rw["y"]:
		lathe_x(wn, [tuple(p) for p in rw["profile"]], xo, side, y, rw["z"], rw["segs"], rw["paints"],
				rw.get("hub_paint", "base"), "base")
		if ho:
			xh = side * (wc + rw["width"] / 2 - ho["a"])
			m0 = bt.frame((xh, y, rw["z"]), (0, 1, 0), (0, 0, side), (side, 0, 0))
			for k in range(ho["n"]):
				ang = 2 * math.pi * (k + 0.5) / ho["n"]
				c = (ho["rc"] * math.cos(ang), ho["rc"] * math.sin(ang))
				wn.flat([(c[0] + px, c[1] + py) for px, py in bt.circle(ho["r"], ho.get("sides", 6))], m0, "grille")
	arm = rg.get("arms")
	if arm:
		for y in rw["y"]:  # trailing arm: pivot on the hull ahead of the wheel, down-back to the hub (inside the wheel)
			a = Vector((side * arm["x"], y + arm["dy"], arm["pivot_z"]))
			b = Vector((side * arm["x"], y, rw["z"]))
			d = b - a
			ang = math.degrees(math.atan2(d.z, d.y))
			obox(wn, (a + b) / 2, (arm["w"], d.length + arm["h"], arm["h"]), (ang, 0, 0), "base")
			cyl(wn, (side * rg["hull_x"], a.y, a.z), (side * (arm["x"] + arm["w"] / 2), a.y, a.z), arm["hub_r"], arm.get("hub_segs", 6), "base")
	for bs in rg.get("bump_stops", []):  # small brackets on the hull side above the wheel stations
		for y in bs["y"]:
			obox(wn, (side * bs["x"], y, bs["z"]), bs["size"], (0, 0, 0), "base")
	for dm in rg.get("dampers", []):
		cyl(wn, (side * dm["x"], dm["y"], dm["z"][0]), (side * dm["x"], dm["y"], dm["z"][1]), dm["r"], 8, "base")
		cyl(wn, (side * dm["x"], dm["y"], dm["z"][1] - dm.get("boot", 0.25)), (side * dm["x"], dm["y"], dm["z"][1]), dm["r"] * 1.3, 8, "base")
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		lathe_x(wn, [tuple(p) for p in rr["profile"]], side * (wc + rr["width"] / 2), side, y, z, rr["segs"], rr["paints"],
				"steel_dark", "base")
		obox(wn, (side * (rg["hull_x"] + rr["bracket_dx"] / 2), y, z), (rr["bracket_dx"], 0.09, 0.09), (0, 0, 0), "base")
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
	lathe_x(wn, [tuple(p) for p in sp["hub_profile"]], side * (wc + sp["hub_out"]), side, sp["y"], sp["z"], sp["segs"],
			sp.get("hub_paints", "base"), sp.get("cap_paint", "steel_dark"), "base")
	for i in range(sp["holes"]):
		a = 2 * math.pi * (i + 0.5) / sp["holes"]
		cy_, cz_ = sp["y"] + sp["hole_rc"] * math.cos(a), sp["z"] + sp["hole_rc"] * math.sin(a)
		xo_ = side * (wc + sp["hub_out"] - sp["hole_depth"])
		m1 = bt.frame((xo_, cy_, cz_), (0, 1, 0), (0, 0, side), (side, 0, 0))
		wn.flat(bt.circle(sp["hole_r"], sp.get("hole_sides", 6)), m1, "grille")
	fd = sp.get("drive")
	if fd:
		cyl(wn, (side * fd["x"][0], sp["y"], sp["z"]), (side * fd["x"][1], sp["y"], sp["z"]), fd["r"], fd.get("segs", 10), "base")
	idl = rg["idler"]
	segs = idl["segs"]
	ring_o = [(idl["y"] + idl["r"] * math.cos(2 * math.pi * i / segs), idl["z"] + idl["r"] * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
	ring_i = [(idl["y"] + idl["inner_r"] * math.cos(2 * math.pi * i / segs), idl["z"] + idl["inner_r"] * math.sin(2 * math.pi * i / segs)) for i in range(segs)]
	for dx in idl["ring_dx"]:
		x = side * (wc + dx)
		annulus_x(wn, ring_o, ring_i, x, idl["ring_w"], "base", inner_wall=False)
		for i in range(idl["spokes"]):
			a = 2 * math.pi * (i + 0.5) / idl["spokes"]
			p0 = (x, idl["y"] + idl["hub_r"] * math.cos(a), idl["z"] + idl["hub_r"] * math.sin(a))
			p1 = (x, idl["y"] + idl["inner_r"] * math.cos(a), idl["z"] + idl["inner_r"] * math.sin(a))
			cyl(wn, p0, p1, idl["spoke_r"], idl.get("spoke_segs", 4), "base", caps=False)
	lathe_x(wn, [(idl["hub_r"], 0.0), (idl["hub_r"], idl["hub_out"] + 0.12)], side * (wc + idl["hub_out"]), side,
			idl["y"], idl["z"], idl.get("hub_segs", 10), "base", "steel_dark", "base")
	cyl(wn, (side * (wc - 0.12), idl["y"], idl["z"]), (side * rg["hull_x"], idl["y"], idl["z"]), 0.07, 8, "base")
	return wn


# ----------------------------------------------------------------------------------------------- markings

class Decals(bt.TankBuilder):
	def __init__(self):  # only the bitmap decal helpers of TankBuilder are used
		pass


def markings(nodes, mk):
	d = Decals()
	for c in mk.get("crosses", []):
		m = bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"])))
		d.cross(nodes[c.get("node", "Hull")], m, c["size"])
	for c in mk.get("numbers", []):
		m = bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"])))
		d.number(nodes[c.get("node", "Turret")], m, c)


# ----------------------------------------------------------------------------------------------- spec, data checks

def load_spec(path):
	"""Spec with `include` resolved: included `hull` parts first, included keys as defaults."""
	spec = bt.load_json(path)
	for inc in spec.get("include", []):
		base = load_spec(inc)
		merged = dict(base)
		merged.update(spec)
		merged["hull"] = base.get("hull", []) + spec.get("hull", [])
		spec = merged
	return spec


def find_data(spec):
	p = spec.get("data")
	if p and os.path.exists(bt.repo_path(p)):
		return bt.load_json(p)
	print("CHECK skipped: no %s" % p)
	return None


def gun_file(gid):
	p = os.path.join("data", "guns", gid + ".json")
	return bt.load_json(p) if os.path.exists(bt.repo_path(p)) else None


def check(name, model_v, data_v, problems):
	diff = model_v - data_v
	flag = "WARN" if abs(diff) > TOL else "ok"
	print("CHECK %-16s drawing/model %.3f data %.3f diff %+.3f %s" % (name, model_v, data_v, diff, flag))
	if flag == "WARN":
		problems.append(name)


def data_checks(spec, data, ring, problems):
	"""Measured (spec blueprint and built mesh) vs the data file `shape` (estimates there; the drawing wins)."""
	if data is None:
		return
	sh = data["shape"]
	bp = spec["blueprint"]
	if "turret" in sh and spec.get("turret"):
		check("ring_y(pivot)", ring.y, sh["turret"]["pivot_offset_m"], problems)
		check("ring_z", ring.z, sh["turret"]["ring_height_m"], problems)
	check("gun_axis_z", bp["gun_axis_z"], sh["muzzle"]["height_m"], problems)
	base = spec["gun_ids"][spec.get("base_gun", "base")]
	g = gun_file(base)
	bl = g["barrel_length_m"] if g and "barrel_length_m" in g else sh["muzzle"]["barrel_length_m"]
	check("ring_to_muzzle", bp["muzzle_y"] - ring.y, bl, problems)
	for k, dk in (("hull_length", "length_m"), ("hull_width", "width_m"), ("hull_height", "height_m")):
		if k in bp:
			check(k, bp[k], sh["hull"][dk], problems)
	if "turret" in sh and "turret_box" in bp:
		tb = bp["turret_box"]
		check("turret_length", tb["length"], sh["turret"]["length_m"], problems)
		check("turret_width", tb["width"], sh["turret"]["width_m"], problems)
		check("turret_height", tb["height"], sh["turret"]["height_m"], problems)
		check("turret_box_off", tb["offset"], sh["turret"]["box_offset_m"], problems)


def report_problems(problems, strict):
	if problems:
		msg = "drawing and data differ by more than %.0f cm: %s (the drawing wins, ADR 0017; data proposal in the model README)" % (TOL * 100, ", ".join(problems))
		if strict:
			raise SystemExit("ERROR " + msg)
		print("WARN " + msg)


# ----------------------------------------------------------------------------------------------- gun, shading, export

def build_gun(name, g, trun, muzzle_y, problems):
	"""Gun node: lathe `profile` [[y, r]] of the tube along +Y (hull coordinates, tip = muzzle y) plus `parts`
	(mantlet, spaced plate, ports: everything that elevates with the gun); origin = trunnion."""
	gun = bt.Node(name, origin=trun)
	m = bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0))
	gun.lathe([(r, y) for y, r in g["profile"]], m, g["segs"], g.get("paints", "base"), "grille", "grille")
	for p in g.get("parts", []):
		build_part(gun, p)
	if abs(g["profile"][-1][0] - muzzle_y) > TOL:
		check("gun_tip_y " + name, g["profile"][-1][0], muzzle_y, problems)
	return gun


def vertex_shade(ob, ao):
	me = ob.data
	col = me.color_attributes["Col"]
	for poly in me.polygons:
		for li in poly.loop_indices:
			if ao.get("axis") == "nz":
				z = poly.normal.z
			else:
				z = me.vertices[me.loops[li].vertex_index].co["xyz".index(ao.get("axis", "z"))]
			t = min(max((z - ao["z0"]) / (ao["z1"] - ao["z0"]), 0.0), 1.0)
			k = ao["k0"] + (ao["k1"] - ao["k0"]) * t * t * (3 - 2 * t)
			c = col.data[li].color
			col.data[li].color = (c[0] * k, c[1] * k, c[2] * k, c[3])


def finalize_nodes(nodes, spec, pal, mats, camo_role=None, shade_role=None, camo_scale=None, extra_shade=()):
	"""Sorted, finalized objects. camo_role / shade_role map a node name to the node whose camo pattern / spec
	vertex_shade rules it takes (default: its own name); camo_scale {node: k}: k > 1 = smaller camo patches (big flat
	skirt plates; coordinates scaled and folded back into the slot, as build_pz4g.py); extra_shade: more rules by name."""
	obs = {}
	for nm, nd in nodes.items():
		canonical_order(nd.bm)
		pc = dict(spec["paint"])
		r = (camo_role or {}).get(nm, nm)
		if r in spec.get("node_camo", {}):
			pc["camo"] = spec["node_camo"][r]
		k = (camo_scale or {}).get(nm)
		if k:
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
	for ao in list(spec.get("vertex_shade", [])) + list(extra_shade):
		for nm, ob in obs.items():
			if (shade_role or {}).get(nm, nm) == ao["node"]:
				vertex_shade(ob, ao)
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


def extents(obs):
	for nm, ob in obs.items():
		vv = [v.co for v in ob.data.vertices]
		if not vv:
			continue
		lo = [min(v[i] for v in vv) for i in range(3)]
		hi = [max(v[i] for v in vv) for i in range(3)]
		print("EXTENT %-20s x %+.3f..%+.3f  y %+.3f..%+.3f  z %+.3f..%+.3f (node-local, Blender axes)" % (nm, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2]))


# ----------------------------------------------------------------------------------------------- build steps

def build_nodes(spec, ring, trun, problems):
	"""Hull, Turret (if any), Gun, tracks and wheels as bmesh nodes (not finalized); returns (nodes, link pitch)."""
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		build_part(hull, p)
	if spec.get("turret"):
		tur = bt.Node("Turret", origin=ring, camo_shift=spec.get("turret_camo_shift", 0.0))
		nodes["Turret"] = tur
		for p in spec["turret"]:
			build_part(tur, p)
	g = spec["guns"][spec.get("base_gun", "base")]
	nodes["Gun"] = build_gun("Gun", g, gun_trunnion(spec, g, trun), spec["blueprint"]["muzzle_y"], problems)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = build_track(nodes, rg, side)
		build_wheels_torsion(nodes, rg, side)
	markings(nodes, spec["paint"].get("markings", {}))
	return nodes, pitch


def gun_trunnion(spec, g, trun):
	return Vector((trun.x, g.get("trunnion_y", trun.y), trun.z))


def setup(args):
	spec = load_spec(args.spec)
	data = find_data(spec)
	pal = bt.Palette(bt.resolve(bt.load_json(spec["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(bt.TEX_DIR, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(bt.TEX_DIR, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False),
			"tank_track": bt.make_material("tank_track", trk_img, True)}
	bp = spec["blueprint"]
	ring = Vector((spec.get("ring_x", 0.0), bp["ring_y"], bp["ring_z"]))
	trun = Vector((spec.get("ring_x", 0.0), spec["trunnion_y"], bp["gun_axis_z"]))
	return spec, data, pal, mats, ring, trun


def build_base(args):
	spec, data, pal, mats, ring, trun = setup(args)
	deterministic()
	problems = []
	data_checks(spec, data, ring, problems)
	nodes, pitch = build_nodes(spec, ring, trun, problems)
	report_problems(problems, args.strict)
	obs = finalize_nodes(nodes, spec, pal, mats)
	g = spec["guns"][spec.get("base_gun", "base")]
	gt = gun_trunnion(spec, g, trun)
	has_turret = "Turret" in obs
	for nm, ob in obs.items():
		if nm == "Hull":
			continue
		if nm == "Gun":
			ob.parent = obs["Turret"] if has_turret else obs["Hull"]
			ob.location = gt - ring if has_turret else gt
		elif nm == "Turret":
			ob.parent = obs["Hull"]
			ob.location = ring
		else:
			ob.parent = obs["Hull"]
			ob.location = nodes[nm].origin
	muzzle = bpy.data.objects.new("Muzzle", None)
	bpy.context.scene.collection.objects.link(muzzle)
	muzzle.parent = obs["Gun"]
	muzzle.location = (0.0, spec["blueprint"]["muzzle_y"] - gt.y, 0.0)
	h = obs["Hull"]
	h["tank_id"] = spec["id"]
	h["track_link_pitch_m"] = round(pitch, 5)
	h["track_uv_note"] = "TrackL/TrackR: U across the track, V = belt length / link pitch (one link per texture tile); in Godot V grows in the direction the belt moves when driving forward"
	tris = tri_counts(obs)
	print("TRIS %s total=%d %s" % (spec["id"], sum(tris.values()), json.dumps(tris)))
	extents(obs)
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		export_glb(args.out)


def build_variants(args):
	"""<id>_variants.glb (ADR 0025): `Gun_<gun id>` (+ child `Muzzle_<gun id>`) for every gun role in the variants
	spec (`guns` {role: "base" | gun block}; role -> gun id via the spec's `gun_ids`), origin on its trunnion, pose in
	the Turret frame, extras slot / variant / attach / turret (+ base). Muzzle = the gun block's profile tip (drawing);
	compared with data/guns/<id>.json barrel_length_m (CHECK). `kits` {model part: {attach: Hull | Turret, parts,
	markings, camo_scale, for}}: `Kit_<model part>`, hull coordinates (a Turret kit's origin is the ring: identity in
	the Turret frame), extras slot kit / variant / attach / for; camo of the attach node, camo_scale > 1 = smaller
	patches; `vertex_shade` rules by node name. Prints HITBOX lines (width / length over the kit, data terms).
	No Turret_ / Hull_ variants yet (format of build_m4_75.py when a tank needs them)."""
	spec, data, pal, mats, ring, trun = setup(args)
	deterministic()
	vs = bt.load_json(args.variants)
	problems = []
	nodes, meta = {}, {}
	attach = "Turret" if spec.get("turret") else "Hull"
	for role, g in vs["guns"].items():
		if role.startswith("_"):
			continue
		gid = spec["gun_ids"][role]
		block = spec["guns"][role] if isinstance(g, str) else g  # "base" / "spec": the block in the main spec
		muzzle_y = block["profile"][-1][0]
		gt = gun_trunnion(spec, block, trun)
		gd = gun_file(gid)
		if gd and "barrel_length_m" in gd:
			check("barrel " + gid, muzzle_y - ring.y, gd["barrel_length_m"], problems)
		nm = "Gun_" + gid
		nodes[nm] = build_gun(nm, block, gt, muzzle_y, problems)
		ex = {"slot": "gun", "variant": gid, "attach": attach, "turret": "base"}
		if role == spec.get("base_gun"):
			ex["base"] = True
		meta[nm] = {"extras": ex, "loc": (gt - ring) if attach == "Turret" else gt, "muzzle": (0.0, muzzle_y - gt.y, 0.0)}
	d = Decals()
	for part, k in vs.get("kits", {}).items():
		if part.startswith("_"):
			continue
		tur = k["attach"] == "Turret"
		nm = "Kit_" + part
		# hull coordinates throughout (like the base Turret parts); a Turret kit's origin is the ring, so the node sits
		# at the identity in the Turret frame and turns with it
		nd = bt.Node(nm, origin=ring if tur else (0, 0, 0), camo_shift=spec.get("turret_camo_shift", 0.0) if tur else 0.0)
		nd.weather_as = k["attach"]  # weathering factor of the node the kit attaches to (build_tank.weather_factor)
		for p in k["parts"]:
			build_part(nd, p)
		mk = k.get("markings", {})
		for c in mk.get("crosses", []):
			d.cross(nd, bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"]))), c["size"])
		for c in mk.get("numbers", []):
			d.number(nd, bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"]))), c)
		nodes[nm] = nd
		meta[nm] = {"extras": {"slot": "kit", "variant": k.get("variant", part), "attach": k["attach"], "for": k.get("for", "base")},
					"loc": Vector((0, 0, 0)), "attach": k["attach"], "camo_scale": k.get("camo_scale")}
	report_problems(problems, args.strict)
	camo_role = {nm: ("Gun" if nm.startswith("Gun_") else meta[nm].get("attach")) for nm in nodes}
	shade_role = {nm: "Gun" for nm in nodes if nm.startswith("Gun_")}
	obs = finalize_nodes(nodes, spec, pal, mats, camo_role, shade_role,
						 {nm: m["camo_scale"] for nm, m in meta.items() if m.get("camo_scale")}, vs.get("vertex_shade", []))
	for nm, ob in obs.items():
		ob.location = meta[nm]["loc"]
		for k_, v_ in meta[nm]["extras"].items():
			ob[k_] = v_
		if "muzzle" not in meta[nm]:
			continue
		mz = bpy.data.objects.new("Muzzle_" + meta[nm]["extras"]["variant"], None)
		bpy.context.scene.collection.objects.link(mz)
		mz.parent = ob
		mz.location = meta[nm]["muzzle"]
	for nm, ob in obs.items():  # hit-box numbers (data terms) the kits change
		if meta[nm]["extras"]["slot"] != "kit":
			continue
		vv = [v.co for v in ob.data.vertices]
		xs, ys, zs = [v.x for v in vv], [v.y for v in vv], [v.z for v in vv]
		if meta[nm]["attach"] == "Hull":
			print("HITBOX %s hull frame: width over the part %.3f, y %.3f..%.3f, z %.3f..%.3f" % (nm, 2 * max(abs(x) for x in xs), min(ys), max(ys), min(zs), max(zs)))
		else:
			print("HITBOX %s turret frame (ring centre): width %.3f, length %.3f (y %.3f..%.3f, box centre %+.3f), z %.3f..%.3f above the ring" % (
				nm, max(xs) - min(xs), max(ys) - min(ys), min(ys), max(ys), (min(ys) + max(ys)) / 2, min(zs), max(zs)))
	tris = tri_counts(obs)
	print("TRIS %s_variants %s" % (spec["id"], json.dumps(tris)))
	extents(obs)
	if args.blend:
		os.makedirs(os.path.dirname(args.blend), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=args.blend)
	if args.out:
		export_glb(args.out)


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser()
	ap.add_argument("--spec", required=True)
	ap.add_argument("--out", default=None)
	ap.add_argument("--blend", default=None)
	ap.add_argument("--strict", action="store_true")
	ap.add_argument("--variants", default=None, help="variants spec: build <id>_variants.glb (ADR 0025) instead of the base")
	args = ap.parse_args(argv)
	if args.variants:
		build_variants(args)
	else:
		build_base(args)
