"""panzer_lanes garage-only Allied heavy casemate T5 (gx_al_heavy5_cm): explicit-coordinate spec -> .glb.

    python3 assets/source/tanks/gx_t5_allied_heavy_cm_spec.py        # writes specs/gx_al_heavy5_cm.json
    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_heavy_cm.py -- \
        --spec assets/source/tanks/specs/gx_al_heavy5_cm.json --out assets/models/tanks/gx_al_heavy5_cm.glb [--strict]

A thin module over build_m24.py / build_stuart.py (both imported unchanged; the node contract, part types, checks, star
decals, finalize and export are theirs). It replaces only the running gear and adds two part types (this process only):

- `build_belts`: TWO belts side by side per side (`running_gear.track.belts` [[x inner, x outer], ...]), both in the one
  TrackL / TrackR node, with V-shaped grousers on the links the cameras can see (front and rear climbs) and end connectors
  on the belts' edges; U across each belt, V = belt length / link pitch, as every track of the fleet;
- `build_bogies`: small road wheels in pairs (one row per belt), a bogie bracket with its arms per pair, idler and
  sprocket drums, all in WheelsL / WheelsR;
- part type `tube` (round tube along a 3D polyline: lamp guards, cables) and `dots` (flat dark spots 1.5 mm proud of a
  plate x = const: drilled holes in the thick skirts, two triangles each).
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_m24 as m24  # noqa: E402  (imports build_stuart / build_tank; patches Node.convex / Node.bevel)

st = m24.st
bt = m24.bt


# ----------------------------------------------------------------------------------------------- part types

_build_one = st.build_one


def _tube(node, p):
	pts = [Vector(q) for q in p["points"]]
	n, r, closed = p.get("segs", 5), p["r"], p.get("closed", False)
	rings = []
	side = None
	for i, c in enumerate(pts):
		a = pts[i - 1] if (i > 0 or closed) else c
		b = pts[(i + 1) % len(pts)] if (i < len(pts) - 1 or closed) else c
		d = (b - a).normalized()
		if side is None:
			ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
			side = d.cross(ref).normalized()
		side = (side - d * side.dot(d)).normalized()
		up = d.cross(side)
		rings.append([c + (side * math.cos(2 * math.pi * k / n) + up * math.sin(2 * math.pi * k / n)) * r for k in range(n)])
	if closed:
		rings.append(rings[0])
	return st.loft3(node, rings, p.get("paint", "base"), not closed, not closed)


def _dots(node, p):
	x, a, s = p["x"], p["size"] / 2, 1 if p["x"] > 0 else -1
	faces = []
	for y, z in p["yz"]:
		vs = [node.bm.verts.new((x + s * 0.0015, y + dy * s, z + dz)) for dy, dz in ((-a, -a), (a, -a), (a, a), (-a, a))]
		f = node.bm.faces.new(vs)
		f.material_index = bt.pid(p.get("paint", "grille"))
		faces.append(f)
	return faces


def build_one(node, p):
	if p["type"] == "tube":
		return _tube(node, p)
	if p["type"] == "dots":
		return _dots(node, p)
	return _build_one(node, p)


st.build_one = build_one


# ----------------------------------------------------------------------------------------------- belts

def belt_loop(rg):
	"""Convex loop (y, z) of the belt's inner face, CCW seen from +X: dense on the idler / sprocket, plain on the runs."""
	sp, idl, rw = rg["sprocket"], rg["idler"], rg["road_wheels"]
	step = rg["track"].get("arc_deg", 18)
	pts = set()
	for y, z, r in [(sp["y"], sp["z"], sp["track_r"]), (idl["y"], idl["z"], idl["r"])]:
		pts |= {(round(y + r * math.cos(math.radians(a)), 6), round(z + r * math.sin(math.radians(a)), 6)) for a in range(0, 360, step)}
	for y in (rw["y"][0], rw["y"][-1]):
		pts |= {(round(y + rw["r"] * math.cos(math.radians(a)), 6), round(rw["z"] + rw["r"] * math.sin(math.radians(a)), 6))
				for a in range(180, 361, 15)}

	def cross(o, a, b):
		return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

	def half(seq):
		out = []
		for p in seq:
			while len(out) >= 2 and cross(out[-2], out[-1], p) <= 0:
				out.pop()
			out.append(p)
		return out[:-1]
	seq = sorted(pts)
	return [Vector(p) for p in half(seq) + half(seq[::-1])]


def build_belts(nodes, rg, side):
	tr = rg["track"]
	loop = belt_loop(rg)
	n = len(loop)
	acc = [0.0]
	for i in range(n):
		acc.append(acc[-1] + (loop[(i + 1) % n] - loop[i]).length)
	per = acc[-1]
	links = max(1, round(per / tr["link_pitch"]))
	pitch = per / links
	t = tr["thickness"]
	nm = "TrackL" if side < 0 else "TrackR"
	tn = bt.Node(nm, material="tank_track")
	nodes[nm] = tn
	bm, uv = tn.bm, tn.uv
	faces = []

	def seg_n(i):
		d = (loop[(i + 1) % n] - loop[i]).normalized()
		return Vector((d.y, -d.x))

	def add(vs, uvs):
		f = bm.faces.new(vs)
		f.material_index = bt.pid("track_tex")
		for lp, q in zip(f.loops, uvs):
			lp[uv].uv = q
		faces.append(f)

	def at(s):
		"""Point, tangent, outward normal at belt length s."""
		s %= per
		i = next(k for k in range(n) if acc[k + 1] >= s - 1e-9)
		d = (loop[(i + 1) % n] - loop[i]).normalized()
		return loop[i] + d * (s - acc[i]), d, Vector((d.y, -d.x))

	V = lambda x, q: bm.verts.new((side * x, q.x, q.y))
	nv = [(seg_n(i - 1) + seg_n(i)).normalized() for i in range(n)]

	def outer(s):
		"""Point on the belt's outer face at belt length s (the built polygon, bends included) and the outward normal there."""
		s %= per
		i = next(k for k in range(n) if acc[k + 1] >= s - 1e-9)
		f = (s - acc[i]) / (acc[i + 1] - acc[i])
		j = (i + 1) % n
		return (loop[i] + nv[i] * t).lerp(loop[j] + nv[j] * t, f), nv[i].lerp(nv[j], f).normalized()
	g, ec = tr["grouser"], tr["end_connector"]
	for bi, (xa, xb) in enumerate(tr["belts"]):
		ring = [(V(xa, p + m * t), V(xb, p + m * t), V(xb, p), V(xa, p)) for p, m in zip(loop, nv)]
		for i in range(n):
			j = (i + 1) % n
			v0, v1 = acc[i] / pitch, acc[i + 1] / pitch
			for k, (u0, u1) in enumerate(((0.0, 1.0), (0.0, 0.06), (1.0, 0.0), (0.0, 0.06))):
				k2 = (k + 1) % 4
				add((ring[i][k], ring[j][k], ring[j][k2], ring[i][k2]), ((u0, v0), (u0, v1), (u1, v1), (u1, v0)))
		xm = (xa + xb) / 2
		for li in range(links):
			s = (li + 0.5) * pitch
			c, d, m = at(s)
			vv = s / pitch
			climb = m.y < 0.75 and (c.x > g["front_y"] or c.x < g["rear_y"])
			if climb and m.y < 0.35:  # V grouser: two slanted bars, open end up (not on the tight top of the idler: they would stand off the belt)
				up = d if d.y >= 0 else -d
				for sg in (-1, 1):
					corners = []
					for (x, off) in ((xm + sg * g["in"], -g["rise"] / 2), (xm + sg * (xb - xa) / 2 * g["out"], g["rise"] / 2)):
						for w in (-1, 1):  # every corner follows the belt round the bends: foot 4 mm inside its outer face
							o = off + w * g["w"] / 2
							q, mm = outer(s + (o if d.y >= 0 else -o))
							corners.append((V(x, q - mm * 0.004), V(x, q + up * (-w * g["w"] * 0.18) + mm * g["h"])))
					(a0, a1), (b0, b1), (c0, c1), (d0, d1) = corners  # inner / outer end, lower / upper edge: top face and both flanks
					uvs = ((0.1, vv + 0.35), (0.9, vv + 0.35), (0.9, vv + 0.35), (0.1, vv + 0.35))
					add((a1, b1, d1, c1), uvs)
					add((a0, a1, c1, c0), uvs)
					add((b0, b1, d1, d0), uvs)
			# end connectors at the link joints: on the climbs on both edges, on the ground run on the outermost edge
			c, d, m = at(s + pitch / 2)
			ground = m.y < -0.9 and bi == len(tr["belts"]) - 1
			for xe, sx in ((xa, -1), (xb, 1)):
				if not (climb or (ground and sx > 0)):
					continue
				xo, xi = xe + sx * ec["out"], xe - sx * (ec["w"] - ec["out"])
				(qa, ma), (qb, mb) = outer(s + pitch / 2 - ec["len"] / 2), outer(s + pitch / 2 + ec["len"] / 2)
				lo, hi = -(t + ec["below"]), ec["above"]
				q = [qa + ma * lo, qb + mb * lo, qb + mb * hi, qa + ma * hi]
				vo = [V(xo, p_) for p_ in q]
				vi = [V(xi, qb - mb * 0.003), V(xi, qa - ma * 0.003)]  # the top slopes down onto the belt: no air under it
				add(vo, [(0.02, vv)] * 4)
				add((vo[2], vo[3], vi[1], vi[0]), [(0.02, vv)] * 4)
	bmesh.ops.recalc_face_normals(bm, faces=faces)
	# open little shells (grousers, connectors) can come out flipped: turn every face away from the belt's centre line
	bm.normal_update()
	xs = [side * (a + b) / 2 for a, b in tr["belts"]]
	flip = []
	for f in faces:
		if len(f.verts) != 4:
			continue
		co = f.calc_center_median()
		cx = min(xs, key=lambda x: abs(x - co.x))
		q = min((((Vector((co.y, co.z)) - loop[i]) - (loop[(i + 1) % n] - loop[i]) * max(0.0, min(1.0, (Vector((co.y, co.z)) - loop[i]).dot(loop[(i + 1) % n] - loop[i]) / (loop[(i + 1) % n] - loop[i]).length_squared))) for i in range(n)), key=lambda v: v.length)
		out = Vector((0.0, 0.0, 0.0))
		if q.length > t * 0.75:
			out = Vector((0.0, q.x, q.y)).normalized()
		half_w = (tr["belts"][0][1] - tr["belts"][0][0]) / 2
		if abs(co.x - cx) > half_w - 0.004:
			out = Vector((math.copysign(1.0, co.x - cx), 0.0, 0.0))
		if out.length > 0 and f.normal.dot(out) < -0.2:
			flip.append(f)
	if flip:
		bmesh.ops.reverse_faces(bm, faces=flip)
	tn.explicit_uv = True
	return pitch


# ----------------------------------------------------------------------------------------------- bogies

def build_bogies(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw = rg["road_wheels"]

	def disc(block, y, z):
		face = block.get("face", 1)  # 1: the disc looks outboard, -1: inboard
		st.lathe_x(wn, [tuple(p) for p in block["profile"]], side * block["x_out"], side * face, y, z, block["segs"], block["paints"],
				   block.get("cap_out"), block.get("cap_in"))

	for i, y in enumerate(rw["y"]):
		for row in rw["rows"]:
			if i in row.get("stations", range(99)):
				disc(row, y, rw["z"])
				hb = row.get("hub_bolts")
				if hb:
					for k in range(hb["n"]):
						a = 2 * math.pi * (k + 0.5) / hb["n"]
						cy, cz = y + hb["rc"] * math.cos(a), rw["z"] + hb["rc"] * math.sin(a)
						x0 = side * hb["x"]
						m = bt.frame((x0, cy, cz), (0, 1, 0), (0, 0, side), (side, 0, 0))
						wn.flat(bt.circle(hb["r"], 4), m, hb.get("paint", "steel_dark"))
	for k in range(0, len(rw["y"]), 2):  # one bogie per pair: parts relative to the pair centre
		yc = (rw["y"][k] + rw["y"][k + 1]) / 2
		for part in rg["bogie"]["parts"]:
			if k // 2 in part.get("pairs", range(99)):
				m24._part_side(wn, part, side, (0.0, yc, rw["z"]))
	for drum in rg["idler"]["drums"]:
		disc(drum, rg["idler"]["y"], rg["idler"]["z"])
	sp = rg["sprocket"]
	for drum in sp["drums"]:
		disc(drum, sp["y"], sp["z"])
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * (i + 0.25) / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	for xc in sp["ring_x"]:
		st.annulus_x(wn, outer, inner, side * xc, sp["ring_w"], "base", inner_wall=False)
	return wn


_gun_tube = st.build_gun_tube


def build_gun_tube(g, trun, muzzle_y, problems):
	"""build_stuart's gun tube, or with `bore` {r, depth} the same tube with a real hole in its olive front face."""
	b = g.get("bore")
	if not b:
		return _gun_tube(g, trun, muzzle_y, problems)
	gun = bt.Node("Gun", origin=trun)
	tip = g["profile"][-1][0]
	prof = [(r, y) for y, r in g["profile"]] + [(b["r"], tip), (b["r"] * 0.94, tip - b["depth"])]
	gun.lathe(prof, bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0)), g["segs"], list(g["paints"]) + ["base", "black"], "grille", "black")
	for p in g.get("parts", []):
		st.build_part(gun, p)
	if abs(tip - muzzle_y) > st.TOL:
		st.check("gun_tip_y", tip, muzzle_y, problems)
	return gun


st.build_gun_tube = build_gun_tube
st.build_track = build_belts
st.track_connectors = lambda nodes, rg, side: None
m24.build_wheels_m24 = build_bogies

if __name__ == "__main__":
	m24.main()
