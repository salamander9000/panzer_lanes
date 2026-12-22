"""panzer_lanes garage-only Allied light T5 pieces (gx_al_light5; modular garage, ADR 0065 / 0067 / 0071; designed by the
game, ADR 0017): runs the build path of build_m24.py (over build_stuart.py) unchanged, with these additions for this
process only:

- running gear `build_wheels_light5`: four spaced dual road wheels on the ground plus one raised rear wheel of the same
  discs (`idler`, the track loop's rear circle), a big round suspension-arm boss per ground wheel (`bosses`: flanged cap
  with bolts, barrel to the hull side) with its arm, small return rollers, a front sprocket with a bolted toothed plate
  and a dished, recessed hub, free `parts` per side (track tensioner);
- track: `points` "links" (one straight shoe per link, cleats, connectors and guide teeth seated on the shoes) and `teeth` (tapered guide teeth inside the belt);
- part type `tube` {points, r, segs, closed}: a swept polyline (lamp hoops, lifting rings, handles, cables, ropes);
- part type `plate` {c, u, v, outline [[a, b]], t, in}: a flat polygon plate on a surface (outline in the u / v frame,
  `t` proud of it along u x v, `in` sunk below it);
- part types `slots` and `ports`: flat dark openings laid on the facets of a tube (shroud vents, muzzle-brake openings).

    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_light.py -- \
        --spec assets/source/tanks/specs/gx_al_light5.json --out assets/models/tanks/gx_al_light5.glb
    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_light.py -- \
        --spec assets/source/tanks/specs/gx_al_light5.json --variants assets/source/tanks/specs/gx_al_light5_variants.json \
        --out assets/models/tanks/gx_al_light5_variants.glb

Both specs are written by make_gx_t5_allied_light.py (next to this file).
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_m24 as m24  # noqa: E402  (imports build_stuart, which patches build_tank for this process)

st = m24.st
bt = st.bt
_build_one = st.build_one


# ----------------------------------------------------------------------------------------------- part types

def tube(node, pts, r, segs, paint="base", closed=False):
	"""Swept polyline: one ring of `segs` vertices per point in the bisecting plane, a parallel-transported frame."""
	P = [Vector(p) for p in pts]
	n = len(P)
	tang = []
	for i in range(n):
		a = P[i - 1] if (i > 0 or closed) else P[i]
		b = P[(i + 1) % n] if (i < n - 1 or closed) else P[i]
		tang.append((b - a).normalized())
	ref = Vector((0, 0, 1)) if abs(tang[0].z) < 0.9 else Vector((1, 0, 0))
	u = (ref - tang[0] * ref.dot(tang[0])).normalized()
	rings = []
	for i in range(n):
		u = (u - tang[i] * u.dot(tang[i])).normalized()
		v = tang[i].cross(u)
		rings.append([P[i] + (u * math.cos(2 * math.pi * k / segs) + v * math.sin(2 * math.pi * k / segs)) * r for k in range(segs)])
	if closed:
		rings.append(rings[0])
		faces = st.loft3(node, rings, paint, False, False)
		return faces
	return st.loft3(node, rings, paint)


def plate(node, p, paint):
	c, u, v = Vector(p["c"]), Vector(p["u"]).normalized(), Vector(p["v"]).normalized()
	n = u.cross(v)
	lo = [c + u * a + v * b - n * p.get("in", 0.01) for a, b in p["outline"]]
	hi = [c + u * a + v * b + n * p["t"] for a, b in p["outline"]]
	return st.loft3(node, [lo, hi], paint, False)  # no face against the surface it lies on


def _facets(p):
	"""The flat facets of a lathe tube about +y at c (radius R, `segs`, as Node.lathe builds it): [(angle, outward normal, tangent, apothem, width)]."""
	m = bt.axis_frame(p["c"], (0, 1, 0))
	n = p["segs"]
	out = []
	for i in range(n):
		a = 2 * math.pi * i / n
		nn = (m.to_3x3() @ Vector((math.cos(a), math.sin(a), 0))).normalized()
		tt = (m.to_3x3() @ Vector((-math.sin(a), math.cos(a), 0))).normalized()
		out.append((nn, tt, p["R"] * math.cos(math.pi / n), 2 * p["R"] * math.sin(math.pi / n)))
	return out


def _flat(node, pts, n, paint):
	f = node.bm.faces.new([node.bm.verts.new(q) for q in pts])
	f.normal_update()
	if f.normal.dot(n) < 0:
		f.normal_flip()
	f.material_index = bt.pid(paint)
	return f


def slots(node, p, paint):
	"""`rows` rings of flat dark openings lying on every second facet of a tube (staggered), `lift` above it: 2 triangles each."""
	c = Vector(p["c"])
	faces = []
	fc = _facets(p)
	for j in range(p["rows"]):
		for k in range(j % 2, len(fc), 2):
			nn, tt, ap, _ = fc[k]
			o = c + nn * (ap + p["lift"]) + Vector((0, p["step"] * j, 0))
			dy = Vector((0, p["len"] / 2, 0))
			faces.append(_flat(node, [o - tt * p["w"] / 2 - dy, o + tt * p["w"] / 2 - dy, o + tt * p["w"] / 2 + dy, o - tt * p["w"] / 2 + dy], nn, paint))
	return faces


def ports(node, p, paint):
	"""Round openings (radius `rad`, centres `y`) on the +x / -x side of a tube, laid over its facets `lift` above them."""
	c = Vector(p["c"])
	fc = _facets(p)
	n = len(fc)
	k0 = max(range(n), key=lambda i: fc[i][0].x * p["side"])
	w = fc[0][3]
	rad = p["rad"]
	cuts = {round(-rad + 2 * rad * i / p["cols"], 6) for i in range(p["cols"] + 1)}
	cuts |= {round((k + 0.5) * w, 6) for k in range(-6, 6) if abs((k + 0.5) * w) < rad}
	cuts = sorted(cuts)
	faces = []
	for yc in p["y"]:
		for a, b in zip(cuts, cuts[1:]):
			if b - a < 1e-4:
				continue
			k = round((a + b) / 2 / w)
			nn, tt, ap, _ = fc[(k0 + k) % n]
			q = []
			for u, sg in ((a, -1), (b, -1), (b, 1), (a, 1)):
				h = math.sqrt(max(rad * rad - u * u, 0.0))
				pt = c + nn * (ap + p["lift"]) + tt * (u - k * w) + Vector((0, yc + sg * h, 0))
				if not any((pt - x).length < 1e-6 for x in q):
					q.append(pt)
			if len(q) > 2:
				faces.append(_flat(node, q, nn, paint))
	return faces


def build_one(node, p):
	t = p["type"]
	if t == "tube":
		return tube(node, p["points"], p["r"], p.get("segs", 5), p.get("paint", "base"), p.get("closed", False))
	if t == "plate":
		return plate(node, p, p.get("paint", "base"))
	if t == "slots":
		return slots(node, p, p.get("paint", "black"))
	if t == "ports":
		return ports(node, p, p.get("paint", "black"))
	return _build_one(node, p)


# ----------------------------------------------------------------------------------------------- running gear

def _wheel(wn, rw, side, y, z):
	for d in rw["discs"]:
		st.lathe_x(wn, [tuple(q) for q in d["profile"]], side * d["x_out"], side, y, z, d.get("segs", rw["segs"]), d["paints"],
				   d.get("cap_out"), d.get("cap_in"))


def _bolts_x(wn, side, x, y, z, rc, n, r, h, paint, phase=0.5, sink=0.0):
	for k in range(n):
		a = 2 * math.pi * (k + phase) / n
		cy, cz = y + rc * math.cos(a), z + rc * math.sin(a)
		m = bt.axis_frame((side * x, cy, cz), (side, 0, 0))
		wn.lathe([(r, -sink), (r, h)], m, 4, paint, None, paint)


def _toothed(node, outer, inner, side, xc, w, paint):
	"""Toothed plate seen from outside: outer face and rim only."""
	x1, x0 = side * (xc + w / 2), side * (xc - w / 2)
	bm = node.bm
	O1, O0, I1 = ([bm.verts.new((x, y, z)) for y, z in ring] for x, ring in ((x1, outer), (x0, outer), (x1, inner)))
	n = len(outer)
	faces = []
	for i in range(n):
		j = (i + 1) % n
		for q in ((O0[i], O0[j], O1[j], O1[i]), (O1[i], O1[j], I1[j], I1[i])):
			f = bm.faces.new(q if side > 0 else q[::-1])
			f.material_index = bt.pid(paint)
			faces.append(f)
	return faces


def build_wheels_light5(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw, bo, idl = rg["road_wheels"], rg["bosses"], rg["idler"]
	for y in rw["y"]:
		_wheel(wn, rw, side, y, rw["z"])
	_wheel(wn, rw, side, idl["y"], idl["z"])  # the raised rear wheel: the same wheel, off the ground
	for y, yw in zip(bo["y"], rw["y"]):
		st.lathe_x(wn, [tuple(q) for q in bo["profile"]], side * bo["x_out"], side, y, bo["z"], bo["segs"], bo["paints"], bo["cap"], None)
		_bolts_x(wn, side, bo["x_out"], y, bo["z"], bo["bolt_rc"], bo["bolts"], bo["bolt_r"], bo["bolt_h"], bo.get("bolt_paint", "olive_drab_dark"), sink=0.008)
		m24._strut(wn, (side * bo["arm_x"], y, bo["z"]), (side * bo["arm_x"], yw, rw["z"]), bo["arm_w"], bo["arm_h"])
	arm = idl["arm"]
	m24._strut(wn, (side * arm["x"], arm["pivot"][0], arm["pivot"][1]), (side * arm["x"], idl["y"], idl["z"]), arm["w"], arm["h"])
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		for d in rr["discs"]:
			st.lathe_x(wn, [tuple(q) for q in d["profile"]], side * d["x_out"], side, y, z, rr["segs"], d["paints"], d.get("cap_out"), None)
		bx = rr["bracket"]
		st.obox(wn, (side * (bx["x"][0] + bx["x"][1]) / 2, y, z), (bx["x"][1] - bx["x"][0], bx["size"][0], bx["size"][1]), (0, 0, 0), "base")
	sp = rg["sprocket"]
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 4):  # flat-topped teeth: two points up, two points down per tooth
		a = 2 * math.pi * (i + 0.5) / (nt * 4)
		r = sp["r"] if i % 4 in (1, 2) else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	_toothed(wn, outer, inner, side, sp["ring_x"][0], sp["ring_w"], sp.get("ring_paint", "base"))
	st.annulus_x(wn, outer[::4], inner[::4], side * sp["ring_x"][1], sp["ring_w"], "steel_dark", inner_wall=False)
	st.lathe_x(wn, [tuple(q) for q in sp["hub_profile"]], side * sp["hub_out"], side, sp["y"], sp["z"], sp["segs"], sp["hub_paints"], sp["hub_cap"], None)
	_bolts_x(wn, side, sp["ring_x"][0] + sp["ring_w"] / 2, sp["y"], sp["z"], sp["bolt_rc"], sp["bolts"], sp["bolt_r"], 0.012, "olive_drab_dark")
	for part in rg.get("parts", []):
		m24._part_side(wn, part, side)
	return wn


class _links_loop:
	"""While active, st.track_loop hands build_stuart's track code points that fit a belt with one straight shoe per link: the first sample = the link
	joints (belt outline), the second the middles of the shoes (cleat centres), so every cleat lies on its shoe, also on the curves."""

	def __init__(self, rg):
		self.rg, self.orig = rg, st.track_loop

	def __enter__(self):
		sample, per = self.orig(self.rg)
		calls = []

		def patched(n):
			links = self.rg["track"]["points"]
			P = sample(links)
			mids = [((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) for a, b in zip(P, P[1:] + P[:1])]
			calls.append(n)
			return P if len(calls) == 1 else mids
		st.track_loop = lambda rg: (patched, per)

	def __exit__(self, *a):
		st.track_loop = self.orig


def _belt(rg):
	"""The belt's inner outline as build_stuart.build_track lays it (link joints, sagging between the supports of the top run) and its length."""
	sample, per = st.track_loop(rg)
	P = [Vector(q) for q in sample(rg["track"]["points"])]
	sup = sorted([rg["idler"]["y"]] + [y for y, z in rg["return_rollers"]["yz"]] + [rg["sprocket"]["y"]])
	amp = rg["track"].get("sag", 0.0)
	out = []
	for i, p in enumerate(P):
		d = (P[(i + 1) % len(P)] - P[i - 1]).normalized()
		q = p.copy()
		if amp and -d.x > 0.85 and sup[0] < p.x < sup[-1]:
			for a, b in zip(sup, sup[1:]):
				if a <= p.x <= b:
					q.y -= amp * math.sin(math.pi * (p.x - a) / (b - a))
					break
		out.append(q)
	return out, per


def track_connectors(nodes, rg, side):
	"""One end connector per link at the leading end of its shoe: outer face and a roof that slopes from the belt (inner edge) up to a raised outer lip.
	The whole foot lies along one straight shoe, also on the curves."""
	tr = dict(rg["track"])
	if tr["points"] == "links":
		tr["points"] = max(1, round(st.track_loop(rg)[1] / tr["link_pitch"]))
	ec, t = tr["end_connector"], tr["thickness"]
	P, _ = _belt(dict(rg, track=tr))
	bm = nodes["TrackL" if side < 0 else "TrackR"].bm
	uv = nodes["TrackL" if side < 0 else "TrackR"].uv
	xo, xi = side * (tr["x"][1] + ec["out"]), side * (tr["x"][1] - ec["w"])
	for i, a in enumerate(P):
		b = P[(i + 1) % len(P)]
		d = (b - a).normalized()
		n = Vector((d.y, -d.x))
		c = a + d * (ec["len"] / 2 + ec["gap"])
		e = [c - d * ec["len"] / 2, c + d * ec["len"] / 2]
		lo, hi, seat = -ec["below"], t + ec["above"], t + ec["seat"]
		v = lambda x, q, h: bm.verts.new((x, (q + n * h).x, (q + n * h).y))
		o = [v(xo, e[0], lo), v(xo, e[1], lo), v(xo, e[1], hi), v(xo, e[0], hi)]
		w = [v(xi, e[1], seat), v(xi, e[0], seat)]
		mid = Vector((side * tr["x"][0], c.x, c.y))
		for f in (bm.faces.new(o), bm.faces.new((o[3], o[2], w[0], w[1]))):
			f.normal_update()
			if f.normal.dot(f.calc_center_median() - mid) < 0:
				f.normal_flip()
			f.material_index = bt.pid("track_tex")
			for loop in f.loops:
				loop[uv].uv = (0.02, i + 0.5)


def _seat_cleats(bm, tr):
	"""Lays every cleat along the outer face of its shoe, 2 mm sunk. build_stuart makes 4 belt vertices per link first, then 8 per cleat
	(foot, foot, top, top; hull side, then outside)."""
	bm.verts.ensure_lookup_table()
	vs, n, g = bm.verts, tr["points"], tr["grouser"]
	for i in range(n):
		a, b = vs[4 * i].co.yz, vs[4 * ((i + 1) % n)].co.yz
		d = (b - a).normalized()
		nn = Vector((d.y, -d.x))
		h = g["h"][i % len(g["h"])] if isinstance(g["h"], list) else g["h"]
		for k, (u, w) in enumerate(((-0.5, -0.002), (0.5, -0.002), (0.375, h), (-0.375, h))):
			q = (a + b) / 2 + d * (g["len"] * u) + nn * w
			for v in (vs[4 * n + 8 * i + k], vs[4 * n + 8 * i + k + 4]):
				assert (v.co.yz - q).length < 0.03, "cleat vertex order changed in build_stuart.build_track"
				v.co.yz = q


def build_track(nodes, rg, side):
	"""`track.points` "links": one outline vertex per link, so every grouser sits on a vertex (no gaps on the end curves)."""
	tr = dict(rg["track"])
	if tr["points"] == "links":
		tr["points"] = max(1, round(st.track_loop(rg)[1] / tr["link_pitch"]))
	rg = dict(rg, track=tr)
	with _links_loop(rg):
		pitch = _build_track(nodes, rg, side)
	_seat_cleats(nodes["TrackL" if side < 0 else "TrackR"].bm, tr)
	te = tr.get("teeth")
	if te:  # tapered guide teeth on the inside of every link of the straight runs (4 triangles each)
		tn = nodes["TrackL" if side < 0 else "TrackR"]
		pts, _ = _belt(rg)
		for i, a in enumerate(pts):
			b = pts[(i + 1) % len(pts)]
			d = (b - a).normalized()
			nn = Vector((d.y, -d.x))  # outward
			if abs(nn.y) < te["min_nz"]:
				continue
			c = (a + b) / 2  # the middle of the shoe's inner face
			base = [(side * te["x"] + sx * te["w"] / 2, c + d * (sy * te["len"] / 2)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
			vs = [tn.bm.verts.new((x, q.x, q.y)) for x, q in base]
			tip = c - nn * te["h"]
			top = tn.bm.verts.new((side * te["x"], tip.x, tip.y))
			fs = [tn.bm.faces.new((vs[k], vs[(k + 1) % 4], top)) for k in range(4)]
			mid = Vector((side * te["x"], c.x, c.y)) - Vector((0, nn.x, nn.y)) * te["h"] * 0.3
			for f in fs:
				f.normal_update()
				if f.normal.dot(f.calc_center_median() - mid) < 0:
					f.normal_flip()
				f.material_index = bt.pid("track_tex")
				for loop in f.loops:
					loop[tn.uv].uv = (0.5, i + 0.5)
	return pitch


_build_track = st.build_track
st.track_connectors = track_connectors
st.build_track = build_track
st.build_one = build_one
m24.build_wheels_m24 = build_wheels_light5

if __name__ == "__main__":
	m24.main()
