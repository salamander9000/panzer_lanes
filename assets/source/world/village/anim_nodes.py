"""Village kit r2: named animation nodes on the breakable houses and barns (the town kit's convention,
../town/README.md "Animation nodes"), without moving a single atlas UV.

How it works (pure Python, no bpy except in to_object):
- The builders call mark(m, tag[, split]) before / after the faces of a roof (or a chimney, a dormer, a lean-to post):
  marks do not add or change faces, they only record "faces from here on belong to <tag>". Faces before any mark and
  after mark(m, "Body") stay in Body.
- At the very end of an intact builder, begin_extras(m) and then the hidden extras the town kit also has: an inner
  shell (inner wall faces, wall tops, a dark floor) and attic trusses (beam_<n>). strip(m) cuts them off: the atlas
  layout and the bake see exactly the old mesh (same faces in the same order = same UVs, no rebake), and finalize()
  appends the extras afterwards with UVs borrowed from an existing island of the same surface (a shrunken rectangle
  inside the largest face of that surface in the part's atlas). The extras are inside the closed building, hidden by
  the roof until the view moves the roof nodes.
- finalize() resolves the tags per face (splitting a whole roof into slopes by normal / centroid), the pivots (the
  town kit's node_pivot rules, or explicit pivots) and the node extras (town_lib.node_extras, plus overrides).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
for p in (os.path.join(REPO, "assets", "source", "world", "buildings"), os.path.join(HERE, "houses"),
		  os.path.join(REPO, "assets", "source", "world", "town")):
	if p not in sys.path:
		sys.path.insert(0, p)

import geom as G  # noqa: E402
import town_lib as TL  # noqa: E402


# ------------------------------------------------------------------------------------------------ builder side
def mark(m, tag, split=None):
	"""Faces added from now on belong to node `tag`; split = ('gable_x', y_ridge) | ('gable_y', x_ridge) |
	('hip', x0, x1, y_ridge): the tag is a whole roof, finalize() splits it into <tag>_front/_back/_left/_right."""
	if not hasattr(m, "marks"):
		m.marks, m.splits, m.pivots, m.hinge = [], {}, {}, {}
	m.marks.append((len(m.faces), tag))
	if split:
		m.splits[tag] = split


def pivot(m, tag, p, hinge=None):
	mark_init(m)
	m.pivots[tag] = tuple(p)
	if hinge:
		m.hinge[tag] = hinge


def mark_init(m):
	if not hasattr(m, "marks"):
		m.marks, m.splits, m.pivots, m.hinge = [], {}, {}, {}


def begin_extras(m):
	mark_init(m)
	m.extras_from = len(m.faces)
	mark(m, "Body")


def _orient(m, pts, want, surf):
	n, _ = G.face_normal(pts)
	m.face(list(pts) if G.dot(n, want) >= 0 else list(reversed(pts)), surf)


def shell(m, x0, x1, y0, y1, t, eave, top, surf_in, surf_top, floor, sides=("front", "back", "left", "right"), n=8,
		  open_x=()):
	"""Inner faces of the rectangular walls x0..x1, y0..y1 (outer lines, thickness t), each up to top(x, y) sampled
	at n + 1 points (so gables and half-hips follow the roof underside), wall tops where the wall stops at the eave,
	and a floor. All faces look into the building."""
	a0, a1, b0, b1 = x0 + t, x1 - t, y0 + t, y1 - t
	segs = {"front": ((a0, b0), (a1, b0), (0, 1, 0), (x0, y0), (x1, y0)),
			"back": ((a0, b1), (a1, b1), (0, -1, 0), (x0, y1), (x1, y1)),
			"left": ((a0, b0), (a0, b1), (1, 0, 0), (x0, y0), (x0, y1)),
			"right": ((a1, b0), (a1, b1), (-1, 0, 0), (x1, y0), (x1, y1))}
	# open bays (x ranges) seen through from outside: no inner faces of the long walls behind them
	cuts = sorted(open_x)
	expanded = []
	for side in sides:
		a, b, want, oa, ob = segs[side]
		if side in ("front", "back") and cuts:
			xs = [a[0]]
			for xa, xb in cuts:
				xs += [max(a[0], xa), min(b[0], xb)]
			xs.append(b[0])
			for i in range(0, len(xs), 2):
				if xs[i + 1] - xs[i] > 0.05:
					expanded.append((side + "_part", (xs[i], a[1]), (xs[i + 1], a[1]), want, (xs[i], oa[1]), (xs[i + 1], oa[1])))
		else:
			expanded.append((side, a, b, want, oa, ob))
	for side, a, b, want, oa, ob in expanded:
		pts = [(a[0], a[1], 0.02), (b[0], b[1], 0.02)]
		zs = []
		for i in range(n, -1, -1):
			f = i / n
			x, y = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
			z = max(eave, top(x, y))
			zs.append(z)
			pts.append((x, y, z))
		_orient(m, pts, want, surf_in)
		if max(zs) - min(zs) < 0.05:  # an eave wall: its top strip shows when the roof is gone
			_orient(m, [(oa[0], oa[1], eave), (ob[0], ob[1], eave), (b[0], b[1], eave), (a[0], a[1], eave)], (0, 0, 1),
					surf_top)
	if floor:
		m.face([(a0, b0, 0.03), (a1, b0, 0.03), (a1, b1, 0.03), (a0, b1, 0.03)], floor)


def truss(m, name, a, b, z_tie, z_apex, surf, t=0.2, hinge="x"):
	"""Attic truss from plan point a (its front end, the pivot) to b: tie beam at z_tie, two principal rafters and a
	king post up to z_apex at the middle; its own node."""
	mark_init(m)
	prev = m.marks[-1][1] if m.marks else "Body"
	mark(m, name)
	mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
	d = G.norm((b[0] - a[0], b[1] - a[1], 0.0))
	A = (a[0], a[1], z_tie)
	B = (b[0], b[1], z_tie)
	A1 = (a[0] + d[0] * 0.1, a[1] + d[1] * 0.1, z_tie + 0.1)
	B1 = (b[0] - d[0] * 0.1, b[1] - d[1] * 0.1, z_tie + 0.1)
	M = (mid[0], mid[1], z_apex)
	import vk_parts as V
	V.beam(m, A, B, (t, t), surf)
	V.beam(m, A1, M, (t * 0.8, t * 0.8), surf)
	V.beam(m, B1, M, (t * 0.8, t * 0.8), surf)
	V.beam(m, (mid[0], mid[1], z_tie + 0.1), (mid[0], mid[1], z_apex - 0.1), (t * 0.7, t * 0.7), surf)
	pivot(m, name, A, hinge)
	mark(m, prev)


# ------------------------------------------------------------------------------------------------ build side
def strip(m):
	"""The mesh without its extras (identical to the pre-node builder output), carrying the full mesh along."""
	k = getattr(m, "extras_from", None)
	if k is None:
		return m
	out = G.Mesh(m.name)
	nv = m.faces[k][0] if k < len(m.faces) else len(m.verts)
	out.verts = m.verts[:nv]
	out.faces = m.faces[:k]
	out.surfs = m.surfs[:k]
	out.full = m
	return out


def _split(spec, pts, n):
	c = TL.centroid(pts)
	kind = spec[0]
	if kind == "gable_x":
		if n[1] < -0.15:
			return "_front"
		if n[1] > 0.15:
			return "_back"
		return "_front" if c[1] < spec[1] else "_back"
	if kind == "gable_y":
		if n[0] < -0.15:
			return "_left"
		if n[0] > 0.15:
			return "_right"
		return "_left" if c[0] < spec[1] else "_right"
	# hip: (x0, x1, y_ridge)
	ax, ay = abs(n[0]), abs(n[1])
	if max(ax, ay) > 0.15:
		if ax > ay:
			return "_left" if n[0] < 0 else "_right"
		return "_front" if n[1] < 0 else "_back"
	if c[0] < spec[1] - 0.05:
		return "_left"
	if c[0] > spec[2] + 0.05:
		return "_right"
	return "_front" if c[1] < spec[3] else "_back"


def tags_of(m):
	marks = getattr(m, "marks", [])
	splits = getattr(m, "splits", {})
	out, j, cur = [], 0, "Body"
	for i, f in enumerate(m.faces):
		while j < len(marks) and marks[j][0] <= i:
			cur = marks[j][1]
			j += 1
		tag = cur
		if tag in splits:
			pts = [m.verts[q] for q in f]
			n, _ = G.face_normal(pts)
			tag = tag + _split(splits[tag], pts, n)
		out.append(tag)
	return out


def donor_rects(meshes, uvs):
	"""Surface -> (u0, v0, u1, v1): the central 40 % of the UV box of the largest face of that surface."""
	best = {}
	for m, uv in zip(meshes, uvs):
		for i, s in enumerate(m.surfs):
			_, area = G.face_normal([m.verts[q] for q in m.faces[i]])
			if s not in best or area > best[s][0]:
				us = [c[0] for c in uv[i]]
				vs = [c[1] for c in uv[i]]
				best[s] = (area, min(us), min(vs), max(us), max(vs))
	out = {}
	for s, (_, u0, v0, u1, v1) in best.items():
		du, dv = (u1 - u0) * 0.3, (v1 - v0) * 0.3
		out[s] = (u0 + du, v0 + dv, u1 - du, v1 - dv)
	return out


def finalize(m, uv, rects, fallback):
	"""For an intact mesh from strip(): (full mesh, full uv, tags, nodes) with the extras' UVs borrowed (rects:
	donor_rects of the part; fallback: surface -> another surface whose rect to use)."""
	full = getattr(m, "full", m)
	k = len(m.faces)
	fuv = list(uv)
	for i in range(k, len(full.faces)):
		s = full.surfs[i]
		r = rects.get(s) or rects.get(fallback.get(s, ""))
		pts = [full.verts[q] for q in full.faces[i]]
		n, _ = G.face_normal(pts)
		import atlas
		bu, bv = atlas.basis(n)
		loc = [(G.dot(p, bu), G.dot(p, bv)) for p in pts]
		lu0, lv0 = min(q[0] for q in loc), min(q[1] for q in loc)
		su = max(1e-6, max(q[0] for q in loc) - lu0)
		sv = max(1e-6, max(q[1] for q in loc) - lv0)
		fuv.append([(r[0] + (q[0] - lu0) / su * (r[2] - r[0]), r[1] + (q[1] - lv0) / sv * (r[3] - r[1])) for q in loc])
	tags = tags_of(full)
	nodes = ["Body"] + [t for i, t in enumerate(tags) if t != "Body" and t not in tags[:i]]
	full.pivots = getattr(full, "pivots", {})
	info = {}
	for nd in nodes[1:]:
		idx = [i for i, t in enumerate(tags) if t == nd]
		pv = TL.node_pivot(full, nd, idx)
		e = TL.node_extras(nd)
		if nd in getattr(full, "hinge", {}):
			e["hinge_axis"] = full.hinge[nd]
		e["pivot"] = [round(pv[0], 4), round(pv[2], 4), round(-pv[1], 4)]
		e["tris"] = sum(len(full.faces[i]) - 2 for i in idx)
		info[nd] = (pv, idx, e)
	return full, fuv, tags, nodes, info


def to_object(bpy, name, mesh, uv, faces, pivot_, mat):
	verts, polys, k = [], [], 0
	for i in faces:
		f = mesh.faces[i]
		polys.append(list(range(k, k + len(f))))
		verts.extend((mesh.verts[j][0] - pivot_[0], mesh.verts[j][1] - pivot_[1], mesh.verts[j][2] - pivot_[2]) for j in f)
		k += len(f)
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], polys)
	me.update(calc_edges=True)
	ua = me.uv_layers.new(name="atlas")
	ua.data.foreach_set("uv", [c for i in faces for q in uv[i] for c in q])
	ua.active_render = True
	for poly in me.polygons:
		poly.use_smooth = False
	me.materials.append(mat)
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	ob.location = pivot_
	return ob


def export_nodes(bpy, root, fin, mat):
	"""Body + one object per node under root (node extras as custom properties, without the pivot)."""
	full, fuv, tags, nodes, info = fin
	for nd in nodes:
		idx = [i for i, t in enumerate(tags) if t == nd]
		if not idx:
			continue
		pv = info[nd][0] if nd in info else (0.0, 0.0, 0.0)
		ob = to_object(bpy, nd, full, fuv, idx, pv, mat)
		ob.parent = root
		for k, v in (info[nd][2] if nd in info else {}).items():
			if k != "pivot":
				ob[k] = v


def anim_manifest(fin):
	return {nd: e for nd, (pv, idx, e) in fin[4].items()}
