"""panzer_lanes garage-only Allied medium T5 pieces (gx_al_medium5, gx_al_medium5_cm; modular garage, ADR 0065; designed by
the game, ADR 0017): the build path of build_gx_t4_allied_medium.py (unchanged, which runs build_matilda2.py + uk_common.py)
plus two part types for this process only, for smooth round castings:

- `casting`: a closed smooth loft through superellipse sections (`axis` "z": horizontal sections of a turret / superstructure
  shell; `axis` "y": cross sections of a boat-shaped hull), evaluated by gen_gx_t5_allied_medium.casting_rings, then cut by the
  planes of `flats` ([{p, n}]): each cut is closed with one flat face, a machined pad in the casting, so a star or a mount
  lies on one plane;
- `tube`: a round bar of radius `r` swept along `points` (`closed` for a hoop): lamp hoops, lifting rings, hand rails;

- `patch`: an open smooth sheet through `rows` of points (a cast fillet between two castings); with `stitch` [part of the first points, part of the
  last points] both castings are cut along the sheet's edges, lose the strip hidden under it and share its edge vertices: one skin, no step or seam;

and the running-gear keys `drop_inner_caps` (the wheels' closing discs on the hull side are deleted) and `bolt_ring` {r, paint, centres} (every other
face of the hub flange in another paint: a bolt ring without extra triangles). The track cleats are seated on the belt as built (`build_track`).

    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_medium.py -- \
        --spec assets/source/tanks/specs/gx_al_medium5.json --out assets/models/tanks/gx_al_medium5.glb

Both specs are written by assets/source/tanks/gen_gx_t5_allied_medium.py (plain python3).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_gx_t4_allied_medium as t4  # noqa: E402  (patches build_matilda2 with bogie_parts, cull_hidden, gun_x)
import build_pz4g as pz  # noqa: E402
import build_tank as bt  # noqa: E402
import gen_gx_t5_allied_medium as gen  # noqa: E402
import uk_common as uk  # noqa: E402

_build_one = pz.build_one
SNAP_M = 2e-4
_sheets = {}  # node name -> centres of the faces of its stitched sheets
_castings = {}  # name -> one point of each casting built (to find its faces again)


def _cap_cut(bm, edges, pid):
	"""Close the one open loop a plane cut left with a single flat face."""
	nxt = {}
	for e in edges:
		a, b = e.verts
		nxt.setdefault(a, []).append(b)
		nxt.setdefault(b, []).append(a)
	if any(len(v) != 2 for v in nxt.values()):
		raise SystemExit("ERROR casting flat: the cut is not one closed loop")
	start = min(nxt, key=lambda v: tuple(round(c, 6) for c in v.co))
	second = min(nxt[start], key=lambda v: tuple(round(c, 6) for c in v.co))
	loop = [start, second]
	while True:
		a, b = loop[-2], loop[-1]
		c = nxt[b][0] if nxt[b][1] is a else nxt[b][1]
		if c is start:
			break
		loop.append(c)
	if len(loop) != len(nxt):
		raise SystemExit("ERROR casting flat: several loops")
	f = bm.faces.new(loop)
	f.material_index = pid
	return f


def casting(node, p, paint):
	bm = node.bm
	faces = pz.loft3(node, gen.casting_rings(p), paint)
	pid = bt.pid(paint)
	for fl in p.get("flats", []):
		n = Vector(fl["n"]).normalized()
		geom = list(faces) + list({e for f in faces for e in f.edges}) + list({v for f in faces for v in f.verts})
		res = bmesh.ops.bisect_plane(bm, geom=geom, dist=2e-4, plane_co=Vector(fl["p"]), plane_no=n, clear_outer=True)
		cut = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
		faces = [f for f in res["geom"] if isinstance(f, bmesh.types.BMFace) and f.is_valid]
		faces.append(_cap_cut(bm, [e for e in cut if e.is_valid], pid))
	bmesh.ops.recalc_face_normals(bm, faces=faces)
	_castings[p["name"]] = min(faces[0].verts, key=lambda v: tuple(v.co)).co.copy()
	return faces


def tube(node, p, paint):
	pts = [Vector(q) for q in p["points"]]
	n, closed, segs, r = len(pts), p.get("closed", False), p.get("segs", 5), p["r"]
	tan = []
	for i in range(n):
		a = pts[i - 1] if (i > 0 or closed) else pts[i]
		b = pts[(i + 1) % n] if (i < n - 1 or closed) else pts[i]
		tan.append((b - a).normalized())
	ref = Vector((0, 0, 1)) if abs(tan[0].z) < 0.9 else Vector((1, 0, 0))
	u = (ref - tan[0] * ref.dot(tan[0])).normalized()
	rings = []
	for i in range(n):
		u = (u - tan[i] * u.dot(tan[i])).normalized()
		v = tan[i].cross(u)
		rings.append([pts[i] + (u * math.cos(a) + v * math.sin(a)) * r for a in (2 * math.pi * (k + 0.5) / segs for k in range(segs))])
	if closed:
		bm = node.bm
		vs = [[bm.verts.new(q) for q in ring] for ring in rings]
		faces = []
		for i in range(n):
			j = (i + 1) % n
			for k in range(segs):
				m = (k + 1) % segs
				faces.append(bm.faces.new((vs[i][k], vs[i][m], vs[j][m], vs[j][k])))
		for f in faces:
			f.material_index = bt.pid(paint)
		bmesh.ops.recalc_face_normals(bm, faces=faces)
		return faces
	caps = p.get("caps", True)
	return pz.loft3(node, rings, paint, caps, caps)


def build_one(node, p):
	if p["type"] == "casting":
		return casting(node, p, p.get("paint", "base"))
	if p["type"] == "tube":
		return tube(node, p, p.get("paint", "base"))
	if p["type"] == "patch":
		return patch(node, p, p.get("paint", "base"))
	return _build_one(node, p)


pz.build_one = build_one
_build_wheels = t4.uk_build.build_wheels


def patch(node, p, paint):
	"""Open smooth sheet through `rows` of points (a cast fillet), faces turned away from `out`."""
	bm = node.bm
	rows = [[Vector(q) for q in row] for row in p["rows"]]
	if p.get("stitch"):
		faces = stitched(bm, rows, p["stitch"], bt.pid(paint))
		_sheets.setdefault(node.name, []).extend(f.calc_center_median() for f in faces)
		return faces
	vs = [[bm.verts.new(q) for q in row] for row in rows]
	faces = []
	for a, b in zip(vs, vs[1:]):
		for i in range(len(a) - 1):
			f = bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
			f.normal_update()
			f.material_index = bt.pid(paint)
			faces.append(f)
	away = Vector(p["out"])
	if sum(f.normal.dot(away) * f.calc_area() for f in faces) > 0:
		bmesh.ops.reverse_faces(bm, faces=faces)
	return faces


_finalize = bt.finalize


def finalize(node, *args):
	"""build_tank.finalize; the corner normals of a stitched sheet then get a tilt of 1e-4 (0.006 degrees, invisible). texture_bake.py welds vertices of equal
	place and normal: without the tilt sheet and castings unwrap as one island that folds over itself in the atlas."""
	name, origin = node.name, node.origin.copy()
	ob = _finalize(node, *args)
	if name in _sheets:
		me = ob.data
		ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()  # with the weighted-normal modifier of "soft" shading, replaced here
		nor = [n.vector.copy() for n in ev.corner_normals]
		if len(nor) != len(me.loops):
			raise SystemExit("ERROR patch stitch: a modifier changes the mesh of %s" % name)
		ob.modifiers.clear()
		for q in _sheets[name]:
			f = min(me.polygons, key=lambda f: (f.center - (q - origin)).length_squared)
			for i in f.loop_indices:
				nor[i] = (nor[i] + Vector((1e-4, 1e-4, 0.0))).normalized()
		at = me.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER")
		at.data.foreach_set("vector", [c for n in nor for c in n])
		me.update()
	return ob


bt.finalize = finalize


def _island(bm, name):
	"""The connected faces of the casting `name`, in mesh order."""
	at = _castings[name]
	v = min((v for v in bm.verts if v.link_faces), key=lambda v: (v.co - at).length_squared)
	seen, st = set(v.link_faces), list(v.link_faces)
	while st:
		for e in st.pop().edges:
			for f in e.link_faces:
				if f not in seen:
					seen.add(f)
					st.append(f)
	bm.faces.index_update()
	return sorted(seen, key=lambda f: f.index)


def _tree(faces):
	vs = sorted({v for f in faces for v in f.verts}, key=lambda v: v.index)
	at = {v: i for i, v in enumerate(vs)}
	return BVHTree.FromPolygons([v.co.copy() for v in vs], [[at[v] for v in f.verts] for f in faces])


def _exit(f, v, a, d, pn):
	"""Where the line from `a` along `d` in the plane `pn` leaves the face `f` (entered at `v`): (distance along d, edge or vertex, point)."""
	best = None
	for u in f.verts:
		t = (u.co - a).dot(d)
		if u is not v and abs((u.co - a).dot(pn)) < SNAP_M and t > ((v.co - a).dot(d) + SNAP_M if v else SNAP_M):
			if best is None or t < best[0]:
				best = (t, u, u.co.copy())
	for e in f.edges:
		if v in e.verts:
			continue
		p, q = e.verts
		dp, dq = (p.co - a).dot(pn), (q.co - a).dot(pn)
		if min(abs(dp), abs(dq)) < SNAP_M or dp * dq >= 0:
			continue
		x = p.co.lerp(q.co, dp / (dp - dq))
		t = (x - a).dot(d)
		if t > ((v.co - a).dot(d) if v else 0.0) + 1e-6 and (best is None or t < best[0]):
			best = (t, e, x)
	return best


def _on(out):
	"""The vertex at an exit of `_exit`: the one there, or a new one on the edge."""
	w = out[1]
	if isinstance(w, bmesh.types.BMEdge):
		w = bmesh.utils.edge_split(w, w.verts[0], (out[2] - w.verts[0].co).length / w.calc_length())[1]
		w.co = out[2]
	return w


def _cut(bm, name, line, inward):
	"""Splits the faces of the casting exactly along the points of `line` (on its surface), a little past both ends (`inward`); returns the vertices
	of each piece between two points."""
	pts = [line[0] + inward[0]] + line + [line[-1] + inward[1]]
	faces = _island(bm, name)
	bm.verts.index_update()
	tree = _tree(faces)
	pts = [tree.find_nearest(q)[0] for q in pts]
	# start on the edge of the face just before the first point; the last piece runs to the edge of the face behind the last point
	back = (pts[0] - pts[1]).normalized()
	face = faces[tree.find_nearest(pts[1] + back * 1e-3)[2]]
	o = tree.find_nearest(pts[1] + back * 1e-3)[0]
	out = _exit(face, None, o, back, back.cross(face.normal).normalized())
	v = _on(out)
	pts[0], pend, path, at, face = v.co.copy(), [], [v], {}, None
	for k, (a, b) in enumerate(zip(pts, pts[1:])):
		d, steps = (b - a).normalized(), 0
		nrm = sum((tree.find_nearest(a.lerp(b, (i + 0.5) / 24))[1] for i in range(24)), Vector())
		pn = d.cross(nrm).normalized()
		goal = (b - a).dot(d) if k < len(pts) - 2 else 9.0
		while True:
			steps += 1
			if steps > 200:
				raise SystemExit("ERROR patch stitch: lost on %s at %s" % (name, tuple(a)))
			if face is None:
				run = [(e, (b - v.co).dot((e.other_vert(v).co - v.co).normalized())) for e in v.link_edges]  # the next point lies on an edge from here
				run = [(e, t) for e, t in run if SNAP_M < t < e.calc_length() - SNAP_M and (v.co.lerp(e.other_vert(v).co, t / e.calc_length()) - b).length < SNAP_M]
				if run and goal < 9.0:
					v = bmesh.utils.edge_split(run[0][0], v, run[0][1] / run[0][0].calc_length())[1]
					path.append(v)
					at[k + 1] = v
					break
				opt = [(f, _exit(f, v, a, d, pn)) for f in v.link_faces]
				opt = [(f, x) for f, x in opt if x]
				if not opt:
					raise SystemExit("ERROR patch stitch: no way on from %s on %s" % (tuple(v.co), name))
				face, out = max(opt, key=lambda o: o[1][0])
			else:
				out = _exit(face, v if not pend else None, a, d, pn)
				if out is None:
					raise SystemExit("ERROR patch stitch: no exit at %s on %s" % (tuple(a), name))
			if goal < out[0] - SNAP_M:  # the next point lies inside this face
				pend.append((k + 1, b))
				break
			w = _on(out)
			if pend or not any(e.other_vert(v) is w for e in v.link_edges):
				old = set(face.verts)
				new = bmesh.utils.face_split(face, v, w, coords=[q for _i, q in pend])[0] if pend else bmesh.utils.face_split(face, v, w)[0]
				mid = [u for u in new.verts if u not in old]
				for i, q in pend:
					at[i] = min(mid, key=lambda u: (u.co - q).length_squared)
					path.append(at[i])
			path.append(w)
			v, face, pend = w, None, []
			if k == len(pts) - 2:
				break
			if goal <= out[0] + SNAP_M:
				at[k + 1] = w
				break
	n = len(line)
	idx = [path.index(at[i]) for i in range(1, n + 1)]
	return [path[i:j + 1] for i, j in zip(idx, idx[1:])]


def _inside(tree, q):
	n, o, d = 0, q.copy(), Vector((0.013, 0.027, 1.0)).normalized()
	while True:
		h = tree.ray_cast(o, d)
		if h[0] is None:
			return n % 2 == 1
		n, o = n + 1, h[0] + d * 1e-5


def _strip(cut, inner, flip):
	"""Triangles between a cut edge (many points) and the one or two inner points beside it: no slivers along the cut's curve."""
	out, j = [], 0
	for i in range(len(cut) - 1):
		if j == 0 and len(inner) > 1 and (cut[i].co - inner[1].co).length < (cut[i].co - inner[0].co).length:
			out.append([inner[0], cut[i], inner[1]])
			j = 1
		out.append([inner[j], cut[i], cut[i + 1]])
	if j == 0 and len(inner) > 1:
		out.append([inner[0], cut[-1], inner[1]])
	return [list(reversed(t)) for t in out] if flip else out


def stitched(bm, rows, names, pid):
	"""The sheet as one skin with the two castings: see `patch` in the module text. The first and the last row are single points on the seam."""
	bm.verts.index_update()
	bm.edges.index_update()
	solid = [_tree(_island(bm, n)) for n in names]
	mid = [rows[0][0], rows[-1][0]]
	pieces = []
	for side, name in ((0, names[0]), (-1, names[1])):
		into = []  # past the ends the cut runs on into the other casting, away from the sheet
		for end, nxt in ((0, 1), (-1, -2)):
			p, other = mid[end], rows[nxt][-1 if side == 0 else 0]
			to = other - rows[nxt][side]
			into.append(to.normalized() * 0.03 + (p - rows[nxt][side]).normalized() * 0.01)
		pieces.append(_cut(bm, name, [r[side] for r in rows], into))
	inner = [[None if i in (0, len(rows) - 1) else bm.verts.new(q) for q in r[1:-1]] for i, r in enumerate(rows)]
	loops, short = [], []
	for k in range(len(rows) - 1):
		p0, p1 = [v for v in inner[k] if v], [v for v in inner[k + 1] if v]
		loops += _strip(pieces[0][k], p0[:1] + p1[:1], True)
		for i in range(max(len(p0), len(p1)) - 1):
			loops.append(p0[i:i + 2] + list(reversed(p1[i:i + 2])))
			if len(loops[-1]) == 2:
				short.append((loops[-1], 0 if k == 0 else -1))
		loops += _strip(pieces[1][k], p0[-1:] + p1[-1:], False)
	for k, tip in ((0, 0), (len(rows) - 2, -1)):  # the first and the last column are one point on the seam, a vertex of both castings
		t, u = pieces[0][k][tip], pieces[1][k][tip]
		bmesh.ops.pointmerge(bm, verts=[t, u], merge_co=t.co.copy())
		keep = t if t.is_valid else u
		pieces[0][k][tip] = pieces[1][k][tip] = keep
		for lp in loops:
			lp[:] = [v if v.is_valid else keep for v in lp]
		for lp, end in short:
			if end == tip:
				lp.append(keep)
	edge = [{v for q in pc for v in q} for pc in pieces]
	sheet = BVHTree.FromPolygons([q for r in rows for q in r], [[k * len(rows[0]) + i, k * len(rows[0]) + i + 1, (k + 1) * len(rows[0]) + i + 1, (k + 1) * len(rows[0]) + i]
							  for k in range(len(rows) - 1) for i in range(len(rows[0]) - 1)])
	dead = []
	for i in (0, 1):
		for f in sorted({f for v in edge[i] for f in v.link_faces if len(edge[i] & set(f.verts)) > 1}, key=lambda f: tuple(round(c, 6) for c in f.calc_center_median())):
			c = f.calc_center_median()
			hid = True
			for q in [c] + [v.co.lerp(c, 0.06) for v in f.verts]:
				h = sheet.ray_cast(q - f.normal * 0.01, f.normal, 0.07)  # from below: the sheet's chords dip under the curved surface
				hid = hid and (h[0] is not None or _inside(solid[1 - i], q))
			if hid and f not in dead:
				dead.append(f)
	bmesh.ops.delete(bm, geom=dead, context="FACES")
	faces = []
	for lp in loops:
		lp = [v for i, v in enumerate(lp) if v is not lp[i - 1]]
		f = bm.faces.new(lp)
		f.material_index = pid
		f.normal_update()
		faces.append(f)
	e = next(e for e in pieces[1][len(rows) // 2][0].link_edges if len(e.link_faces) == 2 and sum(f in faces for f in e.link_faces) == 1)
	if not e.is_contiguous:
		bmesh.ops.reverse_faces(bm, faces=faces)
	bad = [e for f in faces for e in f.edges if len(e.link_faces) != 2 or not e.is_contiguous]
	if bad:
		raise SystemExit("ERROR patch stitch: %d open or doubled edges, first at %s" % (len(bad), tuple(bad[0].verts[0].co)))
	print("STITCH %s: %d faces, %d hidden faces dropped" % ("+".join(names), len(faces), len(dead)))
	return faces


def build_wheels(nodes, rg, side):
	"""T4 running gear; with `drop_inner_caps` the closing discs facing the hull are deleted, but for the front idler's (y > 2.2),
	which shows beside the narrow bow."""
	wn = _build_wheels(nodes, rg, side)
	ring = rg.get("bolt_ring")
	if ring:
		lo, hi = ring["r"]
		for f in wn.bm.faces:
			if len(f.verts) != 4 or f.calc_center_median().x * side < 1.6:
				continue
			for cy, cz in ring["centres"]:
				d = [math.hypot(v.co.y - cy, v.co.z - cz) for v in f.verts]
				if min(d) > lo and max(d) < hi and max(d) - min(d) > 0.03:
					c = f.calc_center_median()
					if int(round(math.degrees(math.atan2(c.z - cz, c.y - cy)) % 360 / 20)) % 2:
						f.material_index = bt.pid(ring["paint"])
	if rg.get("drop_inner_caps"):
		wn.bm.normal_update()
		dead = [f for f in wn.bm.faces if len(f.verts) > 6 and f.normal.x * side < -0.99 and f.calc_center_median().y < 2.2]
		bmesh.ops.delete(wn.bm, geom=dead, context="FACES")
		wn.bm.normal_update()
	if rg.get("cull_hidden", {}).get("tracks"):
		drop_beltless_cleats(nodes["Track" + ("L" if side < 0 else "R")].bm, rg)
	return wn


def drop_beltless_cleats(bm, rg):
	"""Behind the skirts the belt's top run is culled; a cleat at the cut that lost faces or its belt goes too."""
	tr = rg["track"]
	wide = tr["x"][1] - tr["x"][0]
	belt = [f for f in bm.faces if max(abs(v.co.x) for v in f.verts) - min(abs(v.co.x) for v in f.verts) > wide - 1e-4]
	seen, dead = set(), []
	for v in list(bm.verts):
		if v in seen or not v.link_faces:
			continue
		isl, st = {v}, [v]
		while st:
			for e in st.pop().link_edges:
				for w in e.verts:
					if w not in isl:
						isl.add(w)
						st.append(w)
		seen |= isl
		if len(isl) > 8 or any(f in belt for w in isl for f in w.link_faces):
			continue
		if len(isl) < 8:  # the cull took a part of this cleat
			dead += list(isl)
			continue
		foot = {(round(w.co.y, 5), round(w.co.z, 5)) for w in isl}
		held = 0
		for y, z in foot:
			q = Vector((y, z))
			for f in belt:
				a, b = {(round(w.co.y, 6), round(w.co.z, 6)) for w in f.verts} if len({(round(w.co.y, 6), round(w.co.z, 6)) for w in f.verts}) == 2 else ((0, 0), (0, 0))
				a, d = Vector(a), Vector(b) - Vector(a)
				if d.length > 0 and (a + d * min(max((q - a).dot(d) / d.length_squared, 0.0), 1.0) - q).length < 0.004:
					held += 1
					break
		if held < 2:  # both foot edges must lie on the belt
			dead += list(isl)
	bmesh.ops.delete(bm, geom=dead, context="VERTS")
	bm.normal_update()


t4.uk_build.build_wheels = build_wheels
_build_track = uk.build_track
CLEAT_SINK_M = 0.002


def build_track(nodes, rg, side):
	"""The shared track with every cleat seated on the belt as built: build_pz4g places the cleats on the ideal curve, but the belt is a polygon of
	`points` chords, so at the bends the cleats stood off it. Both foot edges of each cleat move to the nearest point of the belt's outer
	outline (2 mm deep), its top edges with them."""
	pitch = _build_track(nodes, rg, side)
	bm = nodes["Track" + ("L" if side < 0 else "R")].bm
	bm.verts.ensure_lookup_table()
	n = rg["track"]["points"]
	outer = [Vector((bm.verts[4 * i].co.y, bm.verts[4 * i].co.z)) for i in range(n)]  # per belt section: 2 outer, 2 inner vertices
	cleats = len(bm.verts) - 4 * n
	if rg["track"]["horn"]["x"] or cleats % 8:
		raise SystemExit("ERROR track: cleat seating expects 8 vertices per cleat and no guide horns")
	mid = sum(outer, Vector((0.0, 0.0))) / n
	for b in range(4 * n, len(bm.verts), 8):
		for foot, top in ((0, 3), (1, 2)):
			q = Vector((bm.verts[b + foot].co.y, bm.verts[b + foot].co.z))
			best = None
			for i in range(n):
				a, d = outer[i], outer[(i + 1) % n] - outer[i]
				p = a + d * min(max((q - a).dot(d) / d.length_squared, 0.0), 1.0)
				if best is None or (p - q).length < best[0]:
					nrm = Vector((d.y, -d.x)).normalized()
					best = ((p - q).length, p, nrm if nrm.dot(p - mid) > 0 else -nrm)
			delta = best[1] - best[2] * CLEAT_SINK_M - q
			for k in (foot, top, foot + 4, top + 4):
				bm.verts[b + k].co.y += delta.x
				bm.verts[b + k].co.z += delta.y
	bm.normal_update()
	return pitch


uk.build_track = build_track

if __name__ == "__main__":
	t4.uk_build.main()
