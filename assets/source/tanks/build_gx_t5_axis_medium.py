"""panzer_lanes garage-only Axis medium tier-5 pieces (designed by the game, ADR 0065 / 0067 / 0071 / 0017): explicit-coordinate
spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_axis_medium.py -- \
        --spec assets/source/tanks/specs/gx_ax_medium5.json --out assets/models/tanks/gx_ax_medium5.glb [--blend x.blend] [--strict]

Ids built with it (design/models/gx_t5_axis_medium/README.md): gx_ax_medium5 (hull + turret + gun) and gx_ax_medium5_cm (a casemate
vehicle on its own hull: `Hull` = tub, tail and running gear, `Turret` = the fixed casemate with its collar and pot mantlet, `Gun` =
its own gun). The specs are written by gen_gx_t5_axis_medium.py. Garage-only: no data/tanks file, the variants spec's
`data_proposal.tank` is the stand-in the CHECK lines compare against.

A thin module over build_panther.py / build_luchs.py / build_pz4g.py (imported unchanged: spec format, part types, checks, determinism
B047 / B053, node contract). It adds, for this process only:

- part type `tube`: a round bar along an open polyline `points` (radius `r`, `segs`; mitred corners): racks, cables, handles.
- part key `open` on `convex`: outward normals [[x, y, z], ...]; faces looking that way are left out, so two nodes can share one
  unbroken plate without a worn seam (the casemate's side plate runs on into the tail's).
- a cast turret shell given as `loft_rings` (the turret height check reads its rings).
- running gear `style` "single_row": evenly spaced dished double road wheels in one row, return rollers, shock absorbers, a dished
  tyred front idler (`build_wheels_single`); anything else is build_panther's interleaved gear.
- part key `no_wear` (parts without `bevel`; always on `studs`): the part's facets are set 0.15 mm apart, so the bake finds no sharp edge
  on it and draws no edge wear (small blocks and bolts otherwise turn into pale squares and dashes).
- track: `build_track`, cleats standing on the belt's straight segments.
- camo projection without folds: `camo_scale` across and `camo_scale_along` along the hull are chosen so the whole vehicle fits into the
  palette's slot (the build stops when it doesn't), `camo_offset` moves it along, `camo_reverse` turns it end for end; `camo_warp`
  [amplitude, wavelength] m bends it in gentle waves (the shared pattern has straight checkerboard cuts along the hull; large plates need the
  part key `grid`, a cell size in m, to follow the waves); `camo_wrap` {node: {...}} unrolls the walls from the roof
  outwards (see `_ab`), so the pattern runs on over the flanks, the mudguards and a cast turret's front, and left and right differ (B433).
"""
import bisect
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402  (part types, lathe / cyl / obox helpers)
import build_luchs as bl  # noqa: E402  (base flow, data proposal, report lines)
import build_panther as bp  # noqa: E402  (interleaved gear, sprocket, hull_insets)


# ----------------------------------------------------------------------------------------------- part types

def tube(node, pts, r, segs, paint="base"):
	"""Closed round bar along an open polyline; the ring at each corner lies in the bisecting plane (mitre)."""
	P = [Vector(p) for p in pts]
	d = [(b - a).normalized() for a, b in zip(P, P[1:])]
	ref = Vector((0, 0, 1)) if abs(d[0].z) < 0.9 else Vector((1, 0, 0))
	u = d[0].cross(ref).normalized()
	rings = []
	for i, p in enumerate(P):
		din, dout = d[max(i - 1, 0)], d[min(i, len(d) - 1)]
		if i > 1:  # carry the frame round the corner behind this ring
			u = d[i - 2].rotation_difference(din) @ u
		v = din.cross(u)
		bis = (din + dout).normalized()
		ring = []
		for k in range(segs):
			a = 2 * math.pi * (k + 0.5) / segs
			o = (u * math.cos(a) + v * math.sin(a)) * r
			ring.append(tuple(p + o - din * (o.dot(bis) / max(din.dot(bis), 0.35))))
		rings.append(ring)
	return pz.loft3(node, rings, paint, True, True)


_ORIG_BUILD_ONE = pz.build_one


def build_one(node, p):
	if p["type"] == "tube":
		faces = tube(node, p["points"], p["r"], p.get("segs", 5), p.get("paint", "base"))
		if p.get("end_paint"):
			faces[-1].material_index = bt.pid(p["end_paint"])  # the cap at the last point (an open pipe end)
		return faces
	faces = _ORIG_BUILD_ONE(node, p)
	if p["type"] == "convex" and p.get("open"):
		node.bm.normal_update()
		dirs = [Vector(n).normalized() for n in p["open"]]
		drop = {f for f in faces if any(f.normal.dot(n) > 0.94 for n in dirs)}
		if not drop:
			raise SystemExit("ERROR part %s: no face looks towards `open` %s" % (p.get("name"), p["open"]))
		faces = [f for f in faces if f not in drop]
		bmesh.ops.delete(node.bm, geom=sorted(drop, key=lambda f: tuple(f.calc_center_median())), context="FACES")
	if p.get("grid"):
		faces = _grid(node, faces, p["grid"])
	if p["type"] == "studs" or p.get("no_wear"):
		if p.get("bevel"):
			raise SystemExit("ERROR part %s: no_wear doesn't go with bevel" % p.get("name"))
		faces = _apart(node, faces)
	return faces


def _grid(node, faces, cell):
	"""The part's faces cut at every plane x, y, z = (k + 0.5) * cell (all of them by all planes, so neighbours share their vertices)."""
	bm, faces = node.bm, list(faces)
	for ax in range(3):
		vs = [v.co[ax] for f in faces for v in f.verts]
		for k in range(math.floor(min(vs) / cell) - 1, math.ceil(max(vs) / cell) + 1):
			c = (k + 0.5) * cell
			if not min(vs) + 0.12 < c < max(vs) - 0.12:
				continue
			co, no = Vector((0, 0, 0)), Vector((0, 0, 0))
			co[ax], no[ax] = c, 1.0
			for seq in (bm.verts, bm.edges, bm.faces):
				seq.index_update()
			others = set(bm.faces) - set(faces)
			geom = sorted({v for f in faces for v in f.verts}, key=lambda g: g.index) + sorted({e for f in faces for e in f.edges}, key=lambda g: g.index) + faces
			bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-5)
			faces = [f for f in bm.faces if f not in others]
	return faces


def _apart(node, faces, gap=0.00015):
	"""Every facet on its own vertices, drawn in by `gap` towards its centre (the bake merges only vertices that share a place)."""
	out = []
	for f in faces:
		c = f.calc_center_median()
		vs = [node.bm.verts.new(v.co + (c - v.co).normalized() * gap) for v in f.verts]
		g = node.bm.faces.new(vs)
		g.material_index = f.material_index
		g.smooth = f.smooth
		out.append(g)
	bmesh.ops.delete(node.bm, geom=list(faces), context="FACES")
	return out


def build_turret(name, parts, ring, problems=None, dv=None):
	"""build_luchs.build_turret, with a shell given by `points` (convex) or `rings` (loft_rings)."""
	tur = bt.Node(name, origin=ring, camo_shift=0.0)
	for p in parts:
		bl.build_part(tur, p)
	if problems is not None:
		shell = next(p for p in parts if p["name"] == "shell")
		pts = shell["points"] if "points" in shell else [v for r in shell["rings"] for v in r]
		pz.check("turret_height", max(v[2] for v in pts) - ring.z, dv["turret_height"], problems)
	return tur


_ORIG_BUILD_GUN = bl.build_gun


def build_gun(name, g, trun, muzzle_y, problems):
	"""build_luchs.build_gun; key `bore` [radius, depth] opens the muzzle (dark inside) instead of closing it with a flat disc."""
	if "bore" not in g:
		return _ORIG_BUILD_GUN(name, g, trun, muzzle_y, problems)
	gun = bt.Node(name, origin=trun)
	r, depth = g["bore"]
	tip = g["profile"][-1][0]
	gun.lathe([(q, y) for y, q in g["profile"]] + [(r, tip), (r, tip - depth)], bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0)), g["segs"],
			  list(g["paints"]) + ["steel_dark", "grille"], "grille", "grille")
	for p in g.get("parts", []):
		bl.build_part(gun, p)
	if abs(tip - muzzle_y) > pz.TOL:
		pz.check("gun_tip_y", tip, muzzle_y, problems)
	return gun


# ----------------------------------------------------------------------------------------------- running gear

def _rim_marks(wn, rg, side):
	"""Disc key `rim_bolts` {n, rc, size, a}: a ring of flat dark squares lying on the disc, `a` behind its outer face (painted bolts)."""
	rw = rg["road_wheels"]
	for k, y in enumerate(rw["y"]):
		for row in rw["pairs"][k % 2]:
			d = rw["discs"][row]
			b = d.get("rim_bolts")
			if not b:
				continue
			x, h = side * (d["x"] + rw["width"] / 2 - b["a"]), b["size"] / 2
			for j in range(b["n"]):
				t = 2 * math.pi * (j + 0.5) / b["n"]
				c, s = math.cos(t), math.sin(t)
				q = [(x, y + (b["rc"] + u) * c - v * s, rw["z"] + (b["rc"] + u) * s + v * c) for u, v in ((-h, -h), (h, -h), (h, h), (-h, h))]
				f = wn.bm.faces.new([wn.bm.verts.new(p) for p in (q if side > 0 else q[::-1])])
				f.material_index = bt.pid("steel_dark")


def _disc(wn, d, side, y, z, bolts=None):
	"""Wheel disc: lathe `profile` [[r, a]] (a inwards from the outer face x_out), optional ring of bolt heads."""
	pz.lathe_x(wn, [tuple(p) for p in d["profile"]], side * d["x_out"], side, y, z, d["segs"], d["paints"], d.get("cap0", "steel_dark"), None)
	if bolts:
		xf = side * (d["x_out"] - bolts["a"])
		ang = [2 * math.pi * (j + 0.5) / bolts["n"] for j in range(bolts["n"])]
		pts = [(xf, y + bolts["rc"] * math.cos(a), z + bolts["rc"] * math.sin(a)) for a in ang]
		pz.build_one(wn, {"type": "studs", "points": pts, "normal": [side, 0, 0], "size": bolts["size"], "height": bolts["h"], "paint": "steel_dark"})


def build_wheels_single(nodes, rg, side):
	"""Evenly spaced double road wheels in one row; swing arm per wheel, shock absorbers on `shock_on`, bump stops on the others."""
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw, sus = rg["road_wheels"], rg["suspension"]
	z = rw["z"]
	for i, y in enumerate(rw["y"]):
		_disc(wn, rw["outer"], side, y, z, rw["bolts"])
		_disc(wn, rw["inner"], side, y, z)
		ax, piv = side * sus["arm_x"], sus["pivot"]
		pz.cyl(wn, (ax, y, z), (ax, y + piv[0], z + piv[1]), sus["arm_r"], 6, "steel_dark", caps=False)
		if i in sus["shock_on"]:
			sh = sus["shock"]
			top = (side * sh["x"], y + sh["top"][0], z + sh["top"][1])
			pz.cyl(wn, (side * sh["x"], y + sh["bottom"][0], z + sh["bottom"][1]), top, sh["r"], 6, "base", caps=False)
			pz.obox(wn, top, sh["bracket"], (0, 0, 0), "base")
		else:
			bs = sus["bump"]
			pz.obox(wn, (side * bs["x"], y + bs["at"][0], z + bs["at"][1]), bs["size"], (0, 0, 0), "steel_dark")
	rr = rg["return_rollers"]
	for y, zr in rr["yz"]:
		_disc(wn, rr["disc"], side, y, zr)
		pz.cyl(wn, (side * rg["hull_x"], y, zr), (side * (rr["disc"]["x_out"] - 0.10), y, zr), 0.045, 6, "base", caps=False)
	bp._sprocket(wn, rg["sprocket"], side)
	idl = rg["idler"]
	_disc(wn, idl["outer"], side, idl["y"], idl["z"], idl["bolts"])
	_disc(wn, idl["inner"], side, idl["y"], idl["z"])
	pz.cyl(wn, (side * rg["hull_x"], idl["y"], idl["z"]), (side * (idl["outer"]["x_out"] - 0.12), idl["y"], idl["z"]), 0.07, 8, "base", caps=False)
	return wn


def build_wheels(nodes, rg, side):
	if rg.get("style") == "single_row":
		return build_wheels_single(nodes, rg, side)
	wn = bp.build_wheels_panther(nodes, rg, side)
	_rim_marks(wn, rg, side)
	rw, ax = rg["road_wheels"], rg["suspension"]["arm_x"]
	for k, y in enumerate(rw["y"]):  # disc key `stub_x`: axle stub from the swing arm through that disc's cap
		for row in rw["pairs"][k % 2]:
			if "stub_x" in rw["discs"][row]:
				pz.cyl(wn, (side * ax, y, rw["z"]), (side * rw["discs"][row]["stub_x"], y, rw["z"]), 0.035, 6, "steel_dark")
	return wn


# ----------------------------------------------------------------------------------------------- track

def _sagged(rg, pts):
	"""pts = [(y, z)] of the ideal loop, the upper run lowered between its supports (as build_pz4g.build_track)."""
	amp = rg["track"].get("sag", 0.0)
	sup = sorted([rg["idler"]["y"], rg["sprocket"]["y"]] + [y for y, _ in rg["return_rollers"]["yz"]])
	out = []
	for i, (y, z) in enumerate(pts):
		a, b = Vector(pts[i - 1]), Vector(pts[(i + 1) % len(pts)])
		if amp and -(b - a).normalized().x > 0.85 and sup[0] < y < sup[-1]:  # n.z of the outward normal
			for s0, s1 in zip(sup, sup[1:]):
				if s0 <= y <= s1:
					z -= amp * math.sin(math.pi * (y - s0) / (s1 - s0))
					break
		out.append(Vector((y, z)))
	return out


def build_track(nodes, rg, side):
	"""build_pz4g.build_track (same spec keys, UVs, link count, cleat and horn shapes), but the belt's corners lie midway between two
	links, so every cleat stands on a straight segment with its whole foot (there the belt was cut coarser than the links, and the cleats
	followed the ideal curve: up to 5 cm of air at the bends). Corners that don't bend the belt are left out."""
	tr = rg["track"]
	sample, per = pz.track_loop(rg)
	links = max(1, round(per / tr["link_pitch"]))
	pitch, t = per / links, tr["thickness"]
	fine = _sagged(rg, sample(links * 2))  # even index = link centre, odd = corner between two links
	mid = []  # corner i lies between link i and link i + 1, moved out so the links' centres stay on the ideal curve (the belt touches the wheels)
	for i in range(links):
		c0, m, c1 = fine[2 * i], fine[2 * i + 1], fine[(2 * i + 2) % (2 * links)]
		mid.append(m + (m - (c0 + c1) / 2))
	keep = []
	for i in range(links):  # dropped when it lies on the line between the last kept corner and the next one
		if keep:
			a, b = mid[keep[-1]], mid[(i + 1) % links]
			d = (b - a).normalized()
			if i < links - 1 and all(abs((mid[k] - a).cross(d)) < 0.0015 for k in range(keep[-1] + 1, i + 1)):
				continue
		keep.append(i)
	P = [mid[i] for i in keep]
	n = len(P)
	seg = [(P[(j + 1) % n] - P[j]).normalized() for j in range(n)]
	nrm = [Vector((d.y, -d.x)) for d in seg]  # outward
	outer = []
	for j in range(n):
		k = nrm[j - 1] + nrm[j]
		outer.append(P[j] + k * (t / max(1.0 + nrm[j - 1].dot(nrm[j]), 0.5)))  # mitre: every segment keeps its thickness
	nm = "TrackL" if side < 0 else "TrackR"
	tn = nodes[nm] = bt.Node(nm, material="tank_track")
	x0, x1 = side * tr["x"][0], side * tr["x"][1]
	new = tn.bm.verts.new
	ring = [(new((x0, *o)), new((x1, *o)), new((x1, *p)), new((x0, *p))) for o, p in zip(outer, P)]
	faces = []

	def add(vs, us, v):
		f = tn.bm.faces.new(vs)
		f.material_index = bt.pid("track_tex")
		for loop, u, w in zip(f.loops, us, v):
			loop[tn.uv].uv = (u, w)
		faces.append(f)
	for j in range(n):
		a, b = ring[j], ring[(j + 1) % n]
		va, vb = keep[j] + 0.5, (keep[j + 1] if j < n - 1 else links) + 0.5
		for k in tr.get("faces", (0, 1, 2, 3)):  # 0 outer, 1 outer edge, 2 inner, 3 hull-side edge
			u0, u1 = {0: (0.0, 1.0), 2: (1.0, 0.0)}.get(k, (0.0, 0.06))
			add((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]), (u0, u0, u1, u1), (va, vb, vb, va))
	g, hz = tr["grouser"], tr["horn"]
	xa, xb = side * (tr["x"][0] + g["inset"]), side * (tr["x"][1] - g["inset"])
	for i in range(1, links + 1):  # link i stands between corners i - 1 and i; the last one is link 0
		j = bisect.bisect_right(keep, i - 1) - 1
		k1 = keep[j + 1] if j < n - 1 else links
		q = P[j].lerp(P[(j + 1) % n], (i - 0.5 - keep[j]) / (k1 - keep[j]))
		d, nn = seg[j], nrm[j]
		h = g["h"][i % len(g["h"])] if isinstance(g["h"], list) else g["h"]
		foot = q + nn * (t - 0.001)
		cs = [foot + d * a + nn * b for a, b in ((-g["len"] / 2, 0), (g["len"] / 2, 0), (g["len"] * 0.375, h + 0.001), (-g["len"] * 0.375, h + 0.001))]
		v0, v1 = [new((xa, *c)) for c in cs], [new((xb, *c)) for c in cs]
		vv = [i + 0.35] * 4
		for k in (1, 2, 3):
			add((v0[k], v0[(k + 1) % 4], v1[(k + 1) % 4], v1[k]), (0.1, 0.9, 0.9, 0.1), vv)
		if not g.get("skip_inner_cap"):
			add(v0[::-1], (0.1, 0.9, 0.9, 0.1), vv)
		add(v1, (0.1, 0.9, 0.9, 0.1), vv)
		if nn.y > hz.get("min_up", 0.85):  # guide horn on the inner face of the upper run
			for xc in hz["x"]:
				hs = [q + d * a - nn * b for a, b in ((hz["len"] / 2, -0.001), (-hz["len"] / 2, -0.001), (-hz["len"] / 2, hz["h"]), (hz["len"] / 2, hz["h"]))]
				w0, w1 = ([new((side * xc + sg * hz["w"] / 2, *c)) for c in hs] for sg in (-1, 1))
				for k in (1, 2, 3):
					add((w0[k], w0[(k + 1) % 4], w1[(k + 1) % 4], w1[k]), (0.45, 0.55, 0.55, 0.45), vv)
				add(w0[::-1], (0.45, 0.55, 0.55, 0.45), vv)
				add(w1, (0.45, 0.55, 0.55, 0.45), vv)
	bmesh.ops.recalc_face_normals(tn.bm, faces=faces)
	tn.explicit_uv = True
	return pitch


# ----------------------------------------------------------------------------------------------- camo projection

_CFG = {}


def _halves(pal):
	return [m / 2 - 0.05 for m in pal.cfg["camo_slot_m"]]


def _unrolled(n, c, w):
	"""Does the face (normal n, centre c) take the roof pattern? Not: fittings above the roof, undersides, rear plates and tub sides
	where the wrap says so."""
	return (c.z < w["z"] + w.get("above", 0.02) and n.z > w.get("nz_min", -2.0) and not (w.get("rear_box") and n.y < -0.8)
			and not (abs(c.x) < w.get("tub_x", 0.0) and abs(n.x) > 0.8))


def _ab(node, n, c, p, w):
	"""Projection coordinates (metres) of world point p on a face with normal n and centre c: along the hull, across it. With a wrap w
	the walls are unrolled outwards from the roof: seen from above, plus `q` metres outwards per metre below the roof height `z`.
	Outwards = away from the box |x| <= x0, y0 <= y <= y1 (faded in over `ramp` m), so it turns smoothly from the flank over the cheek to
	the front, and neither a flank edge nor a cheek nor a mudguard cuts a patch."""
	if w and _unrolled(n, c, w):
		sx, sy = max(abs(p.x) - w["x0"], 0.0), p.y - min(max(p.y, w["y0"]), w["y1"])
		r, drop = math.hypot(sx, sy), max(w["z"] - p.z, 0.0) * w["q"]
		k = drop / max(r, w["ramp"])
		a, b = p.y + (sy * k if w.get("forward") else 0.0), math.copysign(abs(p.x) + sx * k, p.x)
	else:
		ax = max(range(3), key=lambda i: abs(n[i]))
		a, b = ((p.y, p.z - 1.3), (p.x, p.z - 1.3), (p.y, p.x))[ax]
	a = (a + node.camo_shift + _CFG["offset"]) * _CFG["dir"]
	if _CFG["warp"]:
		(amp, ln), t = _CFG["warp"], 2 * math.pi
		return a + 0.6 * amp * math.sin(t * b / ln + 0.7) * max(math.cos(a / 3.85 * math.pi / 2), 0.0), b + amp * math.sin(t * a / ln)
	return a, b


_ORIG_CAMO_UV = bt.Palette.camo_uv
_ORIG_FINALIZE = bt.finalize


def finalize(node, pal, paint_cfg, shading, mats):
	"""build_tank.finalize with this module's projection: the coordinates of every `base` loop are worked out here, in the order the
	original asks for them (faces, then loops)."""
	if not paint_cfg.get("camo") or node.explicit_uv:
		return _ORIG_FINALIZE(node, pal, paint_cfg, shading, mats)
	wrap = _CFG["wrap"].get(node.name)
	pz.canonical_order(node.bm)
	node.bm.normal_update()
	ka, kb = _CFG["along"], _CFG["scale"]
	ha, hb = _halves(pal)
	queue = []
	for f in node.bm.faces:
		if bt.PAINTS[f.material_index] != "base":
			continue
		c = f.calc_center_median() + node.world
		for loop in f.loops:
			a, b = _ab(node, f.normal, c, loop.vert.co + node.world, wrap)
			if abs(a * ka) > ha + 0.05 or abs(b * kb) > hb + 0.05:
				raise SystemExit("ERROR camo projection: %s runs off the pattern at %s (a %.2f of %.2f, b %.2f of %.2f)" % (
					node.name, tuple(round(v, 2) for v in loop.vert.co + node.world), a * ka, ha, b * kb, hb))
			queue.append((a * ka, b * kb))
	it = iter(queue)
	bt.Palette.camo_uv = lambda self, pat, a, b, edge=False: _ORIG_CAMO_UV(self, pat, *next(it), edge)
	try:
		ob = _ORIG_FINALIZE(node, pal, paint_cfg, shading, mats)
	finally:
		bt.Palette.camo_uv = _ORIG_CAMO_UV
	if next(it, None) is not None:
		raise SystemExit("ERROR camo projection: coordinates left over on " + node.name)
	return ob


# ----------------------------------------------------------------------------------------------- main

_ORIG_CHECK = pz.check


def check_roof(roof_z):
	"""build_luchs reads the hull roof off the `superstructure` prism; here the roof is the part marked `roof` (the prism is a hidden body)."""
	return lambda name, v, data, problems: _ORIG_CHECK(name, roof_z if name == "hull_roof_z" else v, data, problems)


def main():
	spec = bt.load_json(sys.argv[sys.argv.index("--spec") + 1])
	_CFG.update(warp=spec.get("camo_warp"), dir=-1.0 if spec.get("camo_reverse") else 1.0, scale=float(spec.get("camo_scale", 1.0)), along=float(spec.get("camo_scale_along", spec.get("camo_scale", 1.0))), offset=float(spec.get("camo_offset", 0.0)), wrap=spec.get("camo_wrap", {}))
	pz.check = check_roof(max(q[2] for p in spec["hull"] if p.get("roof") for q in p["points"]))
	pz.build_one = build_one
	bl.build_turret = build_turret
	bl.build_gun = build_gun
	bl.build_wheels_luchs = build_wheels
	pz.build_track = build_track
	bt.finalize = finalize
	bl.main()
	bp.hull_insets(spec["blueprint"].get("hull_roof_z", 1.90))


if __name__ == "__main__":
	main()
