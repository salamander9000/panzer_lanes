"""panzer_lanes M4A1 (75) Sherman builder: explicit-coordinate spec (vertices placed on the blueprint views) -> one .glb.

    blender -b --factory-startup -P assets/source/tanks/build_m4_75.py -- \
        --spec assets/source/tanks/specs/m4_75.json --out assets/models/tanks/m4_75.glb [--blend x.blend] [--strict]

Same method as build_pz4g.py (David's blueprint-plane method, design/models/m4_75/README.md): every hull / turret
part is a list of coordinates read off the aligned views. The part types, the track loop and the data checks are
imported from build_pz4g.py; this module adds what the Sherman needs:

- VVSS running gear: twin-tyre road wheels in 3 bogies per side (bracket, volute spring housing, two swing arms,
  return roller on a trailing arm), plain-plate 13-tooth sprocket, solid disc idler (`build_wheels_vvss`).
- White star decals projected onto curved surfaces (`stars`: cast hull and turret are not flat).
- `loft_rings` sections for the cast hull (rounded shoulders), `convex` for the cast turret.
- Part key `edge_paint`: the part's convex bevel faces take that swatch instead of the pale edge-wear twin (soft
  worn edges on rounded castings); track end connectors (`running_gear.track.end_connector`); lathe bogie parts.
- Part key `edge_wear: false`: no worn edge on the part's bevels (thin frames, collars); spec key `bevel_normals`
  (normals updated before bevelling, B053) and part key `bevel_skip` (as build_pz4g.py).
- Deterministic export: canonical convex hulls, sorted bevel edges, sorted verts / faces before finalize.

Axes, node contract, palette, edge wear, grime, materials, track UVs and export are shared with build_tank.py:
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
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
from export_clean import foreign_props_stripped  # noqa: E402
import build_pz4g as pz  # noqa: E402  (part types, track loop, data checks)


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


def bevel_sorted(self, faces, w, segs=1, angle=30.0, skip_dir=None):
	"""bt.Node.bevel with the edges handed to bmesh in a fixed order (build_tank.py collects them in a set, whose
	order follows memory addresses and changed the output vertex order between runs). Same result otherwise."""
	if w <= 0 or not faces:
		return faces
	if BEVEL_NORMALS[0]:  # spec bevel_normals: obox / box / lathe faces have no normals yet (B053)
		self.bm.normal_update()
	edges = set()
	hidden = set()
	if skip_dir is not None:  # part key bevel_skip (as build_pz4g.py): the face lying against another part keeps sharp edges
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


BEVEL_NORMALS = [False]  # spec bevel_normals (set in main)

bt.Node.convex = convex_canonical  # this build process only; build_tank.py itself is unchanged
bt.Node.bevel = bevel_sorted


EDGE_BREAK = [0.0]  # spec paint.edge_break: default share of bevel faces left unworn (per part: `edge_break`)


def build_part(node, p):
	"""pz.build_part plus two worn-edge keys for cast parts, which have rounded edges instead of bevels:
	- `edge_paint`: the part's convex bevel faces take that swatch instead of the pale edge-wear twin;
	- `edge_break` (default spec paint.edge_break): that share of the bevel faces keeps the paint, so the worn
	  edges are broken like the pz4g's instead of continuous pinstripes;
	- `worn_bands` (broken by the same share, `break` per band): faces of the part whose normal lies in a band take `paint` (a worn line along the crest of a
	  rounded edge). Band metric = n.z / |(n.axis, n.z)| with |n.axis| > 0.2 (axis x: side-to-roof shoulders,
	  axis y with `sign`: deck-to-rear edge), or `z` (face centre height range, e.g. a turret roof rim); optional
	  `x_max` / `z_min` (face centre limits) end a band on a clean face column / row."""
	brk = p.get("edge_break", EDGE_BREAK[0])
	if not p.get("edge_paint") and not p.get("worn_bands") and not brk and p.get("edge_wear", True):
		return pz.build_part(node, p)
	before = set(node.bm.faces)
	pz.build_part(node, p)
	lay = node.edge_layer()
	lim = math.radians(5.0)
	new = [f for f in node.bm.faces if f not in before]
	if p.get("edge_wear", True) is False:  # thin frames / collars: bevel faces keep the paint (no pale rim, reads as tape)
		for f in new:
			f[lay] = 0
	if p.get("inner_paint"):  # open-topped turret (M10): faces looking into the shell take the darker interior paint
		ic = Vector((p.get("inner_center", (0.0, 0.0))[0], p.get("inner_center", (0.0, 0.0))[1]))
		zmax = p.get("inner_z_max", 99.0)
		for f in new:
			if not f.is_valid:
				continue
			f.normal_update()
			c, n = f.calc_center_median(), f.normal
			if c.z >= zmax:
				continue
			if n.z > 0.9:  # floor
				f.material_index = bt.pid(p.get("inner_floor_paint", p["inner_paint"]))
				f[lay] = 0
			elif n.x * (c.x - ic.x) + n.y * (c.y - ic.y) < 0:  # wall or ramp facing the turret's inside
				f.material_index = bt.pid(p["inner_paint"])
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
			if abs(c.x) > band.get("x_max", 99.0) or c.z < band.get("z_min", -99.0):  # end the band on a clean face column / row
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
	following the same loop and sag as pz.build_track."""
	tr = rg["track"]
	ec = tr.get("end_connector")
	if not ec:
		return
	tn = nodes["TrackL" if side < 0 else "TrackR"]
	sample, per = pz.track_loop(rg)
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


# ----------------------------------------------------------------------------------------------- running gear

def build_wheels_vvss(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	wc = rg["wheel_x"]
	rw = rg["road_wheels"]
	xo = side * (wc + rw["width"] / 2)
	ho = rw.get("holes")
	for y in rw["y"]:
		pz.lathe_x(wn, [tuple(p) for p in rw["profile"]], xo, side, y, rw["z"], rw["segs"], rw["paints"],
				   rw.get("hub_paint", "base"), "base")
		if ho:  # openings between the spokes of the pressed wheel (dark flats just inside the outer face)
			xh = side * (wc + rw["width"] / 2 - ho["a"])
			m0 = bt.frame((xh, y, rw["z"]), (0, 1, 0), (0, 0, side), (side, 0, 0))
			for k in range(ho["n"]):
				ang = 2 * math.pi * (k + 0.5) / ho["n"]
				c = (ho["rc"] * math.cos(ang), ho["rc"] * math.sin(ang))
				wn.flat([(c[0] + px, c[1] + py) for px, py in bt.circle(ho["r"], ho.get("sides", 6))], m0, "grille")
	# VVSS bogies: parts relative to the pair centre (boxes, cylinders), swing arms to the hubs, trailing roller
	bg = rg["bogies"]
	for k in range(0, len(rw["y"]), 2):
		y0, y1 = rw["y"][k], rw["y"][k + 1]
		yc = (y0 + y1) / 2
		for part in bg["parts"]:
			if part.get("type") == "lathe":  # e.g. a volute spring: stepped rings along local z
				p0 = Vector(part["p0"])
				m = bt.axis_frame((side * p0.x, yc + p0.y, p0.z), part.get("dir", (0, 0, 1)))
				wn.lathe([tuple(x) for x in part["profile"]], m, part.get("segs", 8), part.get("paint", "base"),
						 part.get("paint", "base"), part.get("paint", "base"))
				continue
			if part.get("type", "obox") == "cyl":
				p0, p1 = Vector(part["p0"]), Vector(part["p1"])
				pz.cyl(wn, (side * p0.x, yc + p0.y, p0.z), (side * p1.x, yc + p1.y, p1.z), part["r"], part.get("segs", 8),
					   part.get("paint", "base"))
				continue
			c = Vector(part["c"])
			rot = list(part.get("rot", (0, 0, 0)))
			if side < 0:
				rot = [rot[0], -rot[1], -rot[2]]
			f = pz.obox(wn, (side * c.x, yc + c.y, c.z), part["size"], rot, part.get("paint", "base"))
			if part.get("bevel"):
				wn.bevel(f, part["bevel"])
		for yw in (y0, y1):  # swing arm: from the pivot under the spring housing out to the wheel hub
			a = Vector((side * bg["arm_x"], yc + math.copysign(bg["pivot_dy"], yw - yc), bg["pivot_z"]))
			b = Vector((side * bg["arm_x"], yw, rw["z"]))
			d = b - a
			ang = math.degrees(math.atan2(d.z, d.y))
			f = pz.obox(wn, (a + b) / 2, (bg["arm_w"], d.length + bg["arm_h"], bg["arm_h"]), (ang, 0, 0), "base")
			if bg.get("arm_bevel"):
				wn.bevel(f, bg["arm_bevel"])
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		pz.lathe_x(wn, [tuple(p) for p in rr["profile"]], side * (wc + rr["width"] / 2), side, y, z, rr["segs"], rr["paints"],
				   "steel_dark", "base")
	# sprocket: one toothed plate pair + domed hub
	sp = rg["sprocket"]
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * i / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	for dx in sp["ring_dx"]:
		pz.annulus_x(wn, outer, inner, side * (wc + dx), sp["ring_w"], "base", inner_wall=False)
	pz.lathe_x(wn, [tuple(p) for p in sp["hub_profile"]], side * (wc + sp["hub_out"]), side, sp["y"], sp["z"], sp["segs"],
			   sp.get("hub_paints", "base"), "steel_dark", "base")
	for i in range(sp.get("bolts", 0)):
		a = 2 * math.pi * (i + 0.5) / sp["bolts"]
		cy_, cz_ = sp["y"] + sp["bolt_rc"] * math.cos(a), sp["z"] + sp["bolt_rc"] * math.sin(a)
		x0 = side * (wc + sp["hub_out"] - sp["bolt_a"])
		pz.cyl(wn, (x0, cy_, cz_), (x0 + side * sp["bolt_h"], cy_, cz_), sp["bolt_r"], 4, "steel_dark")
	# final drive housing between hull and sprocket
	fd = sp["drive"]
	pz.cyl(wn, (side * fd["x"][0], sp["y"] + fd["dy"], sp["z"]), (side * fd["x"][1], sp["y"] + fd["dy"], sp["z"]), fd["r"], fd.get("segs", 10), "base")
	# idler: solid disc wheel (two dished discs) on a hub, bracket to the hull
	idl = rg["idler"]
	pz.lathe_x(wn, [tuple(p) for p in idl["profile"]], side * (wc + idl["width"] / 2), side, idl["y"], idl["z"], idl["segs"],
			   idl["paints"], "steel_dark", "base")
	br = idl["bracket"]
	pz.obox(wn, (side * br["c"][0], br["c"][1], br["c"][2]), br["size"], br.get("rot", (0, 0, 0)), "base")
	return wn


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
	d = pz.Decals()
	for c in mk.get("numbers", []):
		m = bt.frame(c["c"], c["u"], c["up"], Vector(c["u"]).cross(Vector(c["up"])))
		d.number(nodes[c.get("node", "Turret")], m, c)


# ----------------------------------------------------------------------------------------------- gun (swappable)

def load_gun(spec):
	"""The gun block: `spec["gun"]`, or the JSON file named by `spec["gun_ref"]` (repo-relative) when a variant
	spec swaps the gun (e.g. 76 mm M1 or 105 mm howitzer on the same hull and turret)."""
	if spec.get("gun_ref"):
		return bt.load_json(spec["gun_ref"])
	return spec["gun"]


def build_gun(g, trun, muzzle_y, problems):
	"""Gun node: everything that elevates with the gun, self-contained. `profile` = [[y, r]] lathe of the tube
	along +Y (world y, tip = ring y + data barrel length), `segs`, optional `paints`; `parts` = ordinary spec parts
	in world coordinates (gun shield / mantlet, sleeve, ports, muzzle brake). Origin = trunnion (spec trunnion_y,
	data gun axis height). Fixed turret parts (rotor shield, cheek ears) stay in `turret`."""
	gun = bt.Node("Gun", origin=trun)
	m = bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0))
	gun.lathe([(r, y) for y, r in g["profile"]], m, g["segs"], g.get("paints", "base"), "grille", "grille")
	for p in g.get("parts", []):
		build_part(gun, p)
	if abs(g["profile"][-1][0] - muzzle_y) > pz.TOL:
		pz.check("gun_tip_y", g["profile"][-1][0], muzzle_y, problems)
	return gun


# ----------------------------------------------------------------------------------------------- base build steps

def build_nodes(spec, dv, ring, trun, muzzle_y, problems):
	"""Every node of the base model (bmesh, not finalized) in the base build order; returns (nodes, link pitch)."""
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		build_part(hull, p)
	roof = next(p for p in spec["hull"] if p["name"] == "upper_hull")
	pz.check("hull_roof_z", max(v[2] for rg_ in roof["rings"] for v in rg_), dv["hull_roof_z"], problems)
	tur = bt.Node("Turret", origin=ring)
	nodes["Turret"] = tur
	for p in spec["turret"]:
		build_part(tur, p)
	shell = next(p for p in spec["turret"] if p["name"] == "shell")
	pz.check("turret_height", max(v[2] for v in shell["points"]) - ring.z, dv["turret_height"], problems)
	nodes["Gun"] = build_gun(load_gun(spec), trun, muzzle_y, problems)

	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = pz.build_track(nodes, rg, side)
		track_connectors(nodes, rg, side)
		build_wheels_vvss(nodes, rg, side)
	markings(nodes, spec["paint"].get("markings", {}))
	return nodes, pitch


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
		if scaled:  # paint.weather_paint_scale: e.g. the stars take only light weathering (mask x k)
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
		msg = "spec and data disagree by more than %.0f cm: %s" % (pz.TOL * 100, ", ".join(problems))
		if strict:
			raise SystemExit("ERROR " + msg)
		print("WARN " + msg)


# ----------------------------------------------------------------------------------------------- variants (ADR 0025)

def build_variants(args, spec, pal, mats, dv, ring, trun, muzzle_y, problems):
	"""<id>_variants.glb (ADR 0025): every swappable part as a top-level node with glTF extras `slot`, `variant`,
	`attach` and `turret` (guns) / `for` (kits) / `kit` (hull variants) / `gun` (turret variants) / `base`.

	The base Hull, Turret and Gun are built by the base build steps in this process (same code, same order), so
	`Hull_<base>`, `Turret_<base>` and `Gun_<base gun>` are identical to the nodes of <id>.glb (running gear dropped).
	Variants spec (`--variants specs/<id>_variants.json`), hull coordinates throughout:
	- `hulls` {variant: "base" | {parts, markings, kit}}: `Hull_<variant>`, mesh in the Hull frame (replaces Hull.mesh;
	  running gear, tracks and ring shared). `kit` = the data kit that selects it (extras, for the view).
	- `turrets` {variant: "base" | {parts, markings}}: `Turret_<variant>`, origin on the ring, pose in the Hull frame.
	- `guns` {gun id: "base" | gun block (+ `trunnion_y`)}: `Gun_<id>` origin on its trunnion, pose in the Turret
	  frame, child `Muzzle_<id>` at ring y + data/guns/<id>.json barrel_length_m ("base": the base gun and muzzle).
	  `gun_turret` {gun id: turret variant} -> extras `turret`.
	- `kits` {name: {attach, for, variant (default name), parts, markings}}: `Kit_<name>`, extras variant = the data
	  model part, `for` = the hull (attach Hull) or turret (attach Turret) variant it fits.
	New variant parts are bevelled with their normals updated (obox / lathe bevels apply; the base build leaves them
	unbevelled, B047 note), base copies are untouched."""
	vs = bt.load_json(args.variants)
	base_nodes, _ = build_nodes(spec, dv, ring, trun, muzzle_y, problems)
	for nm in ("TrackL", "TrackR", "WheelsL", "WheelsR"):
		base_nodes.pop(nm).bm.free()
	bh = next(k for k, v in vs["hulls"].items() if v == "base")
	btu = next(k for k, v in vs["turrets"].items() if v == "base")
	bg = next(k for k, v in vs["guns"].items() if v == "base")
	gt = vs.get("gun_turret", {})
	rename = {"Hull": "Hull_" + bh, "Turret": "Turret_" + btu, "Gun": "Gun_" + bg}
	meta = {"Hull_" + bh: {"extras": {"slot": "hull", "variant": bh, "attach": "Hull", "base": True}, "loc": Vector((0, 0, 0))},
			"Turret_" + btu: {"extras": {"slot": "turret", "variant": btu, "attach": "Hull", "base": True}, "loc": ring.copy()},
			"Gun_" + bg: {"extras": {"slot": "gun", "variant": bg, "attach": "Turret", "turret": gt.get(bg, btu), "base": True},
						  "loc": trun - ring, "muzzle": (0.0, muzzle_y - trun.y, 0.0)}}
	obs = {rename[k]: v for k, v in finalize_nodes(base_nodes, spec, pal, mats).items()}
	for nm, ob in obs.items():
		ob.name = nm
		ob.data.name = nm

	bt.Node.bevel = pz._bevel_sorted  # variant parts only: normals updated before bevelling
	nodes, role = {}, {}
	for v, h in vs["hulls"].items():
		if h == "base" or v.startswith("_"):
			continue
		nm = "Hull_" + v
		nd = bt.Node(nm)
		for p in h["parts"]:
			build_part(nd, p)
		markings({"Hull": nd}, h.get("markings", {}))
		nodes[nm], role[nm] = nd, "Hull"
		meta[nm] = {"extras": {"slot": "hull", "variant": v, "attach": "Hull", "kit": h.get("kit", "")}, "loc": Vector((0, 0, 0))}
		if h.get("ring_pos"):
			meta[nm]["extras"]["ring_pos"] = h["ring_pos"]
	t_ring = {}  # turret variant -> its own ring centre (turret key `ring` [x, y, z], e.g. the M10; default the base ring)
	for v, t in vs["turrets"].items():
		if t == "base" or v.startswith("_"):
			continue
		nm = "Turret_" + v
		if t.get("ring"):
			t_ring[v] = Vector(t["ring"])
		nd = bt.Node(nm, origin=t_ring.get(v, ring))
		for p in t["parts"]:
			build_part(nd, p)
		markings({"Turret": nd}, t.get("markings", {}))
		nodes[nm], role[nm] = nd, "Turret"
		gun_ids = [vs["guns"][g].get("gun", g) if isinstance(vs["guns"].get(g), dict) else g for g, tv in gt.items() if tv == v]
		meta[nm] = {"extras": {"slot": "turret", "variant": v, "attach": "Hull", "gun": ",".join(gun_ids)}, "loc": t_ring.get(v, ring).copy()}
	gprop = vs.get("data_proposal", {}).get("guns", {})
	for gid, g in vs["guns"].items():
		if g == "base" or gid.startswith("_"):
			continue
		# gun key `gun` (data gun id; default the key): a key such as `m3_90_m36` builds node Gun_m3_90_m36 (extras
		# variant m3_90, the `Gun_<gun>_<turret>` lookup of variant_assembly.gd) for a gun shared with another family
		gdid = g.get("gun", gid)
		gd = bt.load_json(os.path.join("data", "guns", gdid + ".json"))
		gring = t_ring.get(gt.get(gid, btu), ring)  # the ring of the turret the gun sits in
		# gun keys `axis_z` (own gun axis height) and data_proposal.guns.<id>.barrel_length_m: only for guns whose
		# turret has its own `ring` (M10); the other guns keep the base axis and the data file's length (output unchanged)
		own = gring is not ring
		if own and g.get("barrel_length_m") is not None:
			# gun key `barrel_length_m` (M36): ring -> muzzle measured on the drawing, for a shared gun file without one
			# (the tank configuration's shape.muzzle carries it in the data); `data_check` names that configuration
			blen = g["barrel_length_m"]
		else:
			blen = gprop.get(gid, {}).get("barrel_length_m", gd["barrel_length_m"]) if own else gd["barrel_length_m"]
		my = gring.y + blen
		tr = Vector((gring.x, g.get("trunnion_y", spec["trunnion_y"]), g.get("axis_z", dv["gun_axis_z"]) if own else dv["gun_axis_z"]))
		print("GUN %s barrel_length_m %.3f muzzle_y %.3f tip %.3f trunnion_y %.3f axis_z %.3f" % (gid, blen, my, g["profile"][-1][0], tr.y, tr.z))
		if g.get("data_check"):  # measured vs the tank data (configuration shape.muzzle > gun file > tank shape.muzzle)
			dc = g["data_check"]
			td = bt.load_json(dc["tank"])
			cs = next((c.get("shape", {}) for c in td.get("configurations", []) if c.get("id") == dc.get("configuration")), {})
			dmz = dict(td.get("shape", {}).get("muzzle", {}))
			dmz.update({k: v for k, v in gd.items() if k == "barrel_length_m"})
			dmz.update(cs.get("muzzle", {}))
			dtu = dict(td.get("shape", {}).get("turret", {}))
			dtu.update(cs.get("turret", {}))
			pz.check("%s ring_z" % gid, gring.z, dtu.get("ring_height_m", gring.z), problems)
			pz.check("%s gun_axis_z" % gid, tr.z, dmz.get("height_m", tr.z), problems)
			pz.check("%s barrel_length_m" % gid, blen, dmz.get("barrel_length_m", blen), problems)
		nm = "Gun_" + gid
		nd = build_gun(g, tr, my, problems)
		nd.name = nm
		nodes[nm], role[nm] = nd, "Gun"
		meta[nm] = {"extras": {"slot": "gun", "variant": gdid, "attach": "Turret", "turret": gt.get(gid, btu)}, "loc": tr - gring,
					"muzzle": (0.0, my - tr.y, 0.0)}
	for k, kit in vs["kits"].items():
		if k.startswith("_"):
			continue
		nm = "Kit_" + k
		tur = kit["attach"] == "Turret"
		nd = bt.Node(nm, origin=ring if tur else (0, 0, 0))
		for p in kit["parts"]:
			build_part(nd, p)
		markings({kit["attach"]: nd}, kit.get("markings", {}))
		nodes[nm], role[nm] = nd, kit["attach"]
		meta[nm] = {"extras": {"slot": "kit", "variant": kit.get("variant", k), "attach": kit["attach"], "for": kit.get("for", "base")},
					"loc": ring.copy() if tur else Vector((0, 0, 0))}
	report_problems(problems, args.strict)
	obs.update(finalize_nodes(nodes, spec, pal, mats, role))

	for nm, ob in obs.items():
		ob.location = meta[nm]["loc"]
		for k_, v_ in meta[nm]["extras"].items():
			ob[k_] = v_
		if "muzzle" in meta[nm]:
			# Muzzle_<node suffix> (= the variant for every gun but a `gun`-keyed one such as Gun_m3_90_m36 ->
			# Muzzle_m3_90_m36; variant_assembly.gd takes the gun part's one Muzzle_* child)
			mz = bpy.data.objects.new("Muzzle_" + nm.split("_", 1)[1], None)
			bpy.context.scene.collection.objects.link(mz)
			mz.parent = ob
			mz.location = meta[nm]["muzzle"]
	tris = tri_counts(obs)
	print("TRIS %s_variants %s" % (spec["id"], json.dumps(tris)))
	for nm, ob in obs.items():  # extents in the attach frame (hit-box numbers in data terms are derived from these)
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
	data = bt.load_json(spec["data"])
	pal = bt.Palette(bt.resolve(bt.load_json(spec["palette"]), {}))
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	pal_img = bt.save_png(pal.image(), "tank_palette", os.path.join(bt.TEX_DIR, "palette.png"))
	trk_img = bt.save_png(pal.track_image(), "tank_track", os.path.join(bt.TEX_DIR, "track.png"))
	mats = {"tank_palette": bt.make_material("tank_palette", pal_img, False),
			"tank_track": bt.make_material("tank_track", trk_img, True)}

	dv = pz.data_values(spec, data)
	bp = spec["blueprint"]
	ring = Vector((spec["ring_x"], dv["ring_y"], dv["ring_z"]))
	trun = Vector((spec["ring_x"], spec["trunnion_y"], dv["gun_axis_z"]))
	muzzle_y = dv["muzzle_y"]
	problems = []
	for k in ("ring_y", "ring_z", "gun_axis_z", "muzzle_y"):
		pz.check(k, bp[k], dv[k], problems)

	EDGE_BREAK[0] = spec["paint"].get("edge_break", 0.0)
	BEVEL_NORMALS[0] = bool(spec.get("bevel_normals"))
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
