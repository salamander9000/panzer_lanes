"""panzer_lanes garage-only Allied heavy T5 pieces (hull, turret, heavy gun, howitzer): explicit-coordinate spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_heavy.py -- \
        --spec assets/source/tanks/specs/gx_al_heavy5.json --out assets/models/tanks/gx_al_heavy5.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_heavy.py -- --spec assets/source/tanks/specs/gx_al_heavy5.json \
        --variants assets/source/tanks/specs/gx_al_heavy5_variants.json --out assets/models/tanks/gx_al_heavy5_variants.glb

Id built with it (design/models/gx_t5_allied_heavy/README.md): gx_al_heavy5. The spec is written by
gen_gx_t5_allied_heavy.py (same folder). A thin module over build_m24.py / build_stuart.py, both imported unchanged: same
part types, gun, markings, determinism (B047 / B053), checks and node contract. It swaps in only:

- `build_track_t5`: the wide track of this hull: a belt (`track.x`) with the shared scrolling track texture, plus per link
  an outer row of extended end connectors (`track.connector`: thin plates over the joints) and, where a run is open to view
  (the front run beside the bow and the rear run, |normal z| < `track.open_nz`), shoes with raised chevron bars, a centre
  connector and an inner connector (`track.chevron`). On the ground run an optional plain `track.grouser` bar per link;
  the top run under the fender carries none. `track.front_slack`: the free run ahead of the first wheel bellies out.
- `build_wheels_t5`: deeply dished road wheels on trailing arms at the measured stations, a raised front idler that is the
  same wheel, small return rollers, a rear sprocket with final-drive housing.
- `build_nodes`: as build_m24.build_nodes, but the turret shell may be a `loft_rings` casting.
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_m24 as m24  # noqa: E402

st = m24.st
bt = m24.bt


# ----------------------------------------------------------------------------------------------- track

def _normals(pts):
	out = []
	for i in range(len(pts)):
		d = (Vector(pts[(i + 1) % len(pts)]) - Vector(pts[i - 1])).normalized()
		out.append(Vector((d.y, -d.x)))
	return out


def _sag(pts, rg):
	"""The top run hangs a little between its supports (sprocket, return rollers, idler)."""
	amp = rg["track"].get("sag", 0.0)
	sup = sorted([rg["idler"]["y"]] + [y for y, _ in rg["return_rollers"]["yz"]] + [rg["sprocket"]["y"]])
	slack = rg["track"].get("front_slack", 0.0)  # the free run between the raised front idler and the first road wheel bellies out
	z0, z1 = 0.16, rg["idler"]["z"]
	out = []
	for (y, z), n in zip(pts, _normals(pts)):
		if slack and n.x > 0.05 and n.y < -0.15 and z0 < z < z1 and y > rg["road_wheels"]["y"][0]:
			k = slack * math.sin(math.pi * ((z - z0) / (z1 - z0)) ** 0.8)
			y, z = y + n.x * k, z + n.y * k
		elif amp and n.y > 0.85:
			for a, b in zip(sup, sup[1:]):
				if a <= y <= b:
					z -= amp * math.sin(math.pi * (y - a) / (b - a))
					break
		out.append((y, z))
	return out


def build_track_t5(nodes, rg, side):
	tr = rg["track"]
	sample, per = st.track_loop(rg)
	links = max(1, round(per / tr["link_pitch"]))
	pitch = per / links
	t = tr["thickness"]
	tn = bt.Node("TrackL" if side < 0 else "TrackR", material="tank_track")
	nodes[tn.name] = tn
	bm = tn.bm
	made = []

	def face(vs, uvs):
		f = bm.faces.new(vs)
		f.material_index = bt.pid("track_tex")
		for loop, uv in zip(f.loops, uvs):
			loop[tn.uv].uv = uv
		made.append(f)

	# one curve for everything: link centres (even) and joints (odd). The belt's flats are as long as they can be without
	# leaving the curve by more than `belt_tol` (m; `belt_tol_top` on the top run under the fender), so the shoes lie on it.
	fine = _sag(sample(links * 2), rg)
	fn = _normals(fine)
	keep = [0]
	for i in range(2, len(fine) + 1):
		a, b = Vector(fine[keep[-1]]), Vector(fine[i % len(fine)])
		e = (b - a).normalized()
		off = max(abs(e.x * (fine[k][1] - a.y) - e.y * (fine[k][0] - a.x)) for k in range(keep[-1] + 1, i))
		if off > (tr["belt_tol_top"] if fn[i - 1].y > 0.97 else tr["belt_tol"]):
			keep.append(i - 1)
	outline = [fine[i] for i in keep]
	n = len(outline)
	nrm = [fn[i] for i in keep]
	xa, xb = side * tr["x"][0], side * tr["x"][1]
	ring = []
	for p_, n_ in zip(outline, nrm):
		p = Vector(p_)
		o = p + n_ * t
		ring.append((bm.verts.new((xa, o.x, o.y)), bm.verts.new((xb, o.x, o.y)), bm.verts.new((xb, p.x, p.y)), bm.verts.new((xa, p.x, p.y))))
	for i in range(n):
		j = (i + 1) % n
		vi, vj = keep[i] / 2, (keep[i + 1] if i + 1 < n else links * 2) / 2   # one link per texture tile
		for k in tr.get("faces", (0, 1, 2, 3)):
			k2 = (k + 1) % 4
			u0, u1 = ((0.0, 1.0) if k == 0 else (1.0, 0.0)) if k in (0, 2) else (0.0, 0.06)
			face((ring[i][k], ring[j][k], ring[j][k2], ring[i][k2]), ((u0, vi), (u0, vj), (u1, vj), (u1, vi)))

	def bar(c, d, nn, x0, s0, x1, s1, half, h, vv, u, ends=(False, True), lo=None):
		"""Raised bar across the shoe from (x0, along s0) to (x1, along s1); `half` = half length along the belt."""
		lo = t - 0.010 if lo is None else lo   # rooted 1 cm in the belt
		q = []
		for x, s in ((x0, s0), (x1, s1)):
			row = []
			for a, hh in ((-half, lo), (-half * 0.7, h), (half * 0.7, h), (half, lo)):
				w = c + d * (s + a) + nn * hh
				row.append(bm.verts.new((side * x, w.x, w.y)))
			q.append(row)
		for k in range(3):
			face((q[0][k], q[0][k + 1], q[1][k + 1], q[1][k]), [(u, vv)] * 4)
		for e, row in zip(ends, q):
			if e:
				face(row, [(u, vv)] * 4)

	def plate(c, d, nn, x0, x1, s, half, z, vv):
		"""Extended end connector: thin plate from the shoe edge out to x1, bridging the joint at s along the belt."""
		q = []
		for x, k in ((x0, 1.0), (x1, 0.94)):
			q.append([bm.verts.new((side * x, w.x, w.y)) for w in (c + d * (s + a * k) + nn * h for a, h in ((-half, z[0]), (-half, z[1]), (half, z[1]), (half, z[0])))])
		for k in range(4):
			if k == 1 and nn.y < -0.93:  # lies on the ground
				continue
			face((q[0][k], q[0][(k + 1) % 4], q[1][(k + 1) % 4], q[1][k]), [(0.3, vv)] * 4)
		face(q[1], [(0.3, vv)] * 4)

	centres, cn = fine[0::2], fn[0::2]
	x0, x1 = tr["x"]
	cx = (x0 + x1) / 2
	ch, co, gr = tr["chevron"], tr["connector"], tr.get("grouser")
	for i, (cy, cz) in enumerate(centres):
		c, nn = Vector((cy, cz)), cn[i]
		d = Vector((-nn.y, nn.x))
		vv = i / links * per / pitch + 0.35
		if nn.y > 0.85:  # top run, under the fender: belt only
			continue
		jc, jn = Vector(fine[2 * i + 1]), fn[2 * i + 1]   # the joint after this link, on the curve
		jd = Vector((-jn.y, jn.x))
		plate(jc, jd, jn, x1 - 0.01, co["x_out"], 0.0, co["len"] / 2, co["z"], vv)
		if abs(nn.y) < tr["open_nz"]:  # open run: chevron shoes (bars drop from the shoe edges to the centre connector)
			hc = ch["centre_w"] / 2
			s = ch["rise"] / 2
			bar(c, d, nn, x0 + 0.045, s, cx - hc, -s, ch["bar"] / 2, t + ch["h"], vv, 0.3, ends=(True, False))
			bar(c, d, nn, cx + hc, -s, x1 - 0.045, s, ch["bar"] / 2, t + ch["h"], vv, 0.3, ends=(False, True))
			bar(jc, jd, jn, cx - hc, 0.0, cx + hc, 0.0, ch["centre_l"] / 2, t + ch["h"] + 0.002, vv, 0.3, ends=(True, True))
			bar(jc, jd, jn, x0 - 0.004, 0.0, x0 + 0.035, 0.0, ch["centre_l"] / 2, t + ch["h"], vv, 0.3, ends=(True, True))
			bar(jc, jd, jn, x1 - 0.04, 0.0, x1 + 0.004, 0.0, ch["centre_l"] / 2, t + ch["h"], vv, 0.3, ends=(True, True))
		elif gr:
			bar(c, d, nn, x0 + 0.02, 0.0, x1 - 0.02, 0.0, gr["len"] / 2, t + gr["h"], vv, 0.3)
	bmesh.ops.recalc_face_normals(bm, faces=made)
	tn.explicit_uv = True
	return pitch


# ----------------------------------------------------------------------------------------------- wheels

def _wheel(wn, w, side, y, z):
	st.lathe_x(wn, [tuple(p) for p in w["profile"]], side * w["x_out"], side, y, z, w["segs"], w["paints"], w.get("cap_out", "base"), None)


def _swing_arm(wn, side, a, pivot, hub):
	"""Diagonal arm from inside the hull wall (x a.x_in, at the pivot) to a flange through the wheel's disc (x a.x_out, round the hub).
	Both end faces look along x; pivot / hub = (y, z), a.pivot_size / a.hub_size = (length, height) of the end faces."""
	rings = []
	for x, (y, z), (ln, h) in ((a["x_in"], pivot, a["pivot_size"]), (a["x_out"], hub, a["hub_size"])):
		rings.append([(side * x, y + sy * ln / 2, z + sz * h / 2) for sy, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
	return st.loft3(wn, rings, a.get("paint", "base"))


def build_wheels_t5(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw = rg["road_wheels"]
	sus = rg["suspension"]
	for i, y in enumerate(rw["y"]):
		_wheel(wn, rw["wheel"], side, y, rw["z"])
		pivot = sus["pivot_first"] if i == 0 else sus["pivot"]
		hb = rw.get("hub_bolts")
		if hb:
			for k in range(hb["n"]):
				a = 2 * math.pi * (k + 0.5) / hb["n"]
				p = (side * hb["x"], y + hb["rc"] * math.cos(a), rw["z"] + hb["rc"] * math.sin(a))
				st.obox(wn, p, (hb["h"], hb["size"], hb["size"]), (math.degrees(a), 0, 0), "olive_drab_dark")
		_swing_arm(wn, side, sus["arm"], (y + pivot[0], rw["z"] + pivot[1]), (y, rw["z"]))
	idl = rg["idler"]
	_wheel(wn, rw["wheel"], side, idl["y"], idl["z"])
	_swing_arm(wn, side, sus["arm"], idl["arm_pivot"], (idl["y"], idl["z"]))
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		_wheel(wn, rr["wheel"], side, y, z)
	sp = rg["sprocket"]
	nt = sp["teeth"]
	outer, inner = [], []
	for i in range(nt * 2):
		a = 2 * math.pi * (i + 0.25) / (nt * 2)
		r = sp["r"] if i % 2 == 1 else sp["root_r"]
		outer.append((sp["y"] + r * math.cos(a), sp["z"] + r * math.sin(a)))
		inner.append((sp["y"] + sp["inner_r"] * math.cos(a), sp["z"] + sp["inner_r"] * math.sin(a)))
	st.annulus_x(wn, outer, inner, side * sp["ring_x"], sp["ring_w"], "base", inner_wall=False)
	_wheel(wn, sp["hub"], side, sp["y"], sp["z"])
	_wheel(wn, sp["drive"], side, sp["y"], sp["z"])
	return wn


# ----------------------------------------------------------------------------------------------- build steps

def build_nodes(spec, dv, ring, trun, muzzle_y, problems):
	nodes = {}
	hull = bt.Node("Hull")
	nodes["Hull"] = hull
	for p in spec["hull"]:
		st.build_part(hull, p)
	roof = [p["points"][0][-1] for p in spec["hull"] if p.get("roof")]
	st.check("hull_roof_z", max(roof), dv["hull_roof_z"], problems)
	tur = bt.Node("Turret", origin=ring)
	nodes["Turret"] = tur
	for p in spec["turret"]:
		st.build_part(tur, p)
	shell = next(p for p in spec["turret"] if p["name"] == "shell")
	top = max(v[2] for r in shell["rings"] for v in r)
	st.check("turret_height", top - ring.z, dv["turret_height"], problems)
	nodes["Gun"] = st.build_gun(st.load_gun(spec), trun, muzzle_y, problems)
	rg = spec["running_gear"]
	pitch = None
	for side in (-1, 1):
		pitch = build_track_t5(nodes, rg, side)
		build_wheels_t5(nodes, rg, side)
	mk = spec["paint"].get("markings", {})  # numbers have no preview geometry here: the bake paints them from the spec
	st.markings(nodes, {k: v for k, v in mk.items() if k != "numbers"})
	return nodes, pitch


m24.build_nodes = build_nodes  # this process only

if __name__ == "__main__":
	m24.main()
