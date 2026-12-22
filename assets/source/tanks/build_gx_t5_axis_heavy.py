"""panzer_lanes garage-only Axis super-heavy T5 pieces (designed by the game, ADR 0067 / 0071): explicit-coordinate spec -> .glb.

    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_axis_heavy.py -- \
        --spec assets/source/tanks/specs/gx_ax_heavy5.json --out assets/models/tanks/gx_ax_heavy5.glb [--variants ...] [--strict]

Ids built with it (design/models/gx_t5_axis_heavy/README.md): gx_ax_heavy5 (+ _variants), gx_ax_heavy5_cm. The specs are written by
make_gx_t5_axis_heavy_specs.py. A thin module over build_luchs.py (build steps, checks, variants, determinism), all imported
unchanged and patched for this process only. It adds what a 9 m box hull with low side walls needs:

- Running gear (`running_gear.kind` "walled"): many small steel wheels in paired rows behind the side wall. The wall hides
  everything above the axles, so wheels, sprocket and idler are ARCS (`arc_deg`), and the track leaves out the links, faces and
  bars inside the walls (`track.hide`) and the faces that lie on the ground. Links on the exposed nose / tail wraps get their
  blocks (`track.blocks`).
- Part types `bolts` (low bolt heads without the hidden base) and `bead` (weld bead along a polyline on a plate); part key
  `drop_dirs` [[x, y, z], ...]: faces looking that way are deleted after the part is built, before its bevel (faces inside another
  part: atlas space and triangles); `hold` w: every face gets a narrow border loop, so the 45 deg chamfer plates shade flat up to w from the
  edge while the edge itself stays shared (texture_bake.edge_points only wears edges whose two faces share their vertices); `edge_bevel`
  {w, angle [lo, hi], y_max}: a bevel on chosen edges of a loft.
- A turret shell may be `loft_rings` (the rolled front); a gun may have a real bore (`bore_depth`), a plain
  muzzle band (`muzzle_paint_from`, `muzzle_paint`) and camouflage bands (`bands`, see paint_bands).
- `camo_map` (spec key): the camo of a hull longer than the palette's 6.4 x 4.8 m slot. The T4 module mirrors the pattern at the slot
  edge, which leaves mirror motifs on a long smooth wall (B433). Here every big plate has its own planar projection with its own
  place in the slot (real plate edges need no continuity), and a plate longer than the slot is cut into segments whose places are
  chosen (make_gx_t5_axis_heavy_specs.py, search on the pattern itself) so that the colours meet along the joint: no mirror, no
  jump. Narrow or shallow plates are unfolded into their neighbour's plane, so the pattern runs over the edge: `wrap` {x_out, x_min} on a wall
  rule (its chamfers), `hinge` {q, d, m} (line and outward direction in the neighbour's plane); `zone` {beyond, x_max}: everything raised on a
  plate takes that plate's place. Rule kinds: `plane` {n, o, u, v, segs, cut}, `roll` (the rolled turret front: arc lengths) and `cyl` (tubes: length and arc; `along` "x" = across the hull).
  The scale is `camo_scale` along both directions of every plate, so along / across is 1.0 also on leaning plates.
"""
import json
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_luchs as bl  # noqa: E402
import build_pz4g as pz  # noqa: E402
import build_tank as bt  # noqa: E402


def _spec():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	if "--spec" not in argv:
		return {}
	path = argv[argv.index("--spec") + 1]
	with open(path if os.path.isabs(path) else bt.repo_path(path)) as f:
		return json.load(f)


# The builders rewrite the shared palette.png / track.png (same bytes) and embed them; when several builds run at once a half-written file can end
# up in the glb. GX_TEX_DIR points this process at a private folder instead (the glb is the same).
bt.TEX_DIR = os.environ.get("GX_TEX_DIR", bt.TEX_DIR)
SPEC = _spec()
K = float(SPEC.get("camo_scale", 1.0))
RULES = SPEC.get("camo_map", [])


# ----------------------------------------------------------------------------------------------- part types

_ORIG_BUILD_ONE = pz.build_one


def _bolts(node, p):
	"""Bolt heads: `points`, one `normal`, r, h, segs; a tapered head without its base face."""
	n = Vector(p["normal"]).normalized()
	out = []
	for c in p["points"]:
		m = bt.axis_frame(Vector(c) - n * 0.004, n)
		r, h = p["r"], p["h"] + 0.004
		out += node.lathe([(r, 0.0), (r * 0.86, h)], m, p.get("segs", 6), p.get("paint", "base"), None, p.get("paint", "base"))
	return out


def _bead(node, p):
	"""Weld bead: a low ridge along `points` on a plate with normal(s) `normal` (one vector or one per point), width w, height h."""
	pts = [Vector(q) for q in p["points"]]
	ns = p["normal"]
	ns = [Vector(q).normalized() for q in ns] if isinstance(ns[0], (list, tuple)) else [Vector(ns).normalized()] * len(pts)
	w, h = p["w"] / 2, p["h"]
	rows = []
	for i, (c, n) in enumerate(zip(pts, ns)):
		d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		s = d.cross(n).normalized()
		rows.append([node.bm.verts.new(c - s * w - n * 0.003), node.bm.verts.new(c + n * h), node.bm.verts.new(c + s * w - n * 0.003)])
	out = []
	for a, b in zip(rows, rows[1:]):
		for k in (0, 1):
			f = node.bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
			f.material_index = bt.pid(p.get("paint", "base"))
			out.append(f)
	node.bm.normal_update()
	for f in out:
		if f.normal.dot(ns[0]) < 0:
			f.normal_flip()
	return out


def build_one(node, p):
	t = p["type"]
	if t == "bolts":
		faces = _bolts(node, p)
	elif t == "bead":
		faces = _bead(node, p)
	else:
		faces = _ORIG_BUILD_ONE(node, p)
	dd = p.get("drop_dirs")
	if dd:
		node.bm.normal_update()
		dirs = [Vector(d).normalized() for d in dd]
		dead = [f for f in faces if any(f.normal.dot(d) > 0.995 for d in dirs)]
		faces = [f for f in faces if f not in dead]
		bmesh.ops.delete(node.bm, geom=dead, context="FACES")
	eb = p.get("edge_bevel")
	if eb:
		node.bm.normal_update()
		lim = [math.radians(a) for a in eb["angle"]]
		es = [e for e in {e for f in faces for e in f.edges} if e.is_manifold and lim[0] < e.calc_face_angle(0.0) < lim[1]
			  and (e.verts[0].co.y + e.verts[1].co.y) / 2 < eb["y_max"]]
		es.sort(key=lambda e: sorted(tuple(round(c, 6) for c in v.co) for v in e.verts))
		res = bmesh.ops.bevel(node.bm, geom=es, offset=eb["w"], offset_type="OFFSET", segments=1, profile=0.5, affect="EDGES", clamp_overlap=False, material=-1)
		faces = [f for f in faces if f.is_valid] + list(res["faces"])
	if p.get("hold"):
		node.bm.normal_update()
		small = [f for f in faces if f.is_valid and f.calc_area() < 0.16]  # the narrow strips between two plates keep their shape
		fs = [f for f in faces if f.is_valid and f not in small]
		fs.sort(key=lambda f: [tuple(round(c, 6) for c in f.calc_center_median()), tuple(round(c, 4) for c in f.normal)])
		res = bmesh.ops.inset_individual(node.bm, faces=fs, thickness=p["hold"], depth=0.0, use_even_offset=True)
		faces = small + fs + list(res["faces"])
	return faces


pz.build_one = build_one


def build_turret(name, parts, ring, problems=None, dv=None):
	"""bl.build_turret for a shell given as `rings` or `points`."""
	tur = bt.Node(name, origin=ring, camo_shift=0.0)
	for p in parts:
		bl.build_part(tur, p)
	if problems is not None:
		shell = next(p for p in parts if p["name"] == "shell")
		pts = shell["points"] if "points" in shell else [v for r in shell["rings"] for v in r]
		pz.check("turret_height", max(v[2] for v in pts) - ring.z, dv["turret_height"], problems)
	return tur


bl.build_turret = build_turret


def paint_bands(gun, trun, bands):
	"""Camouflage bands round a tube: {y0, y1, paint, tilt [about x, about z] deg}: the tube's base-colour faces are cut along two parallel tilted
	planes and the faces between them get a palette paint. The tube keeps its base colour between the bands (an unbroken line at the game camera)."""
	bm = gun.bm
	base = bt.pid("base")
	for b in bands:
		ax, az = (math.radians(a) for a in b["tilt"])
		n = Vector((math.sin(az), math.cos(az) * math.cos(ax), math.sin(ax))).normalized()
		for y in (b["y0"], b["y1"]):
			fs = [f for f in bm.faces if f.material_index == base]
			geom = list(dict.fromkeys(v for f in fs for v in f.verts)) + list(dict.fromkeys(e for f in fs for e in f.edges)) + fs
			bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=Vector((trun.x, y, trun.z)), plane_no=n)
		for f in bm.faces:
			if f.material_index == base:
				d = f.calc_center_median() - Vector((trun.x, b["y0"], trun.z))
				if 0.0 < d.dot(n) < (b["y1"] - b["y0"]) * n.y:
					f.material_index = bt.pid(b["paint"])


def build_gun(name, g, trun, muzzle_y, problems):
	"""bl.build_gun with a real bore: from the last profile point (the tip) a dark tube goes `bore_depth` back, so the muzzle reads as a hole."""
	gun = bt.Node(name, origin=trun)
	m = bt.axis_frame((trun.x, 0.0, trun.z), (0, 1, 0))
	prof = [(r, y) for y, r in g["profile"]]
	paints = ["base"] * (len(prof) - 1)
	dep = g.get("bore_depth", 0.0)
	if dep:
		prof.append((prof[-1][0] * 0.96, prof[-1][1] - dep))
		paints.append("grille")
	for i, (y, _r) in enumerate(g["profile"][:-1]):
		if y >= g.get("muzzle_paint_from", 1e9):  # plain dark muzzle band
			paints[i] = g["muzzle_paint"]
	gun.lathe(prof, m, g["segs"], paints, "grille", "grille")
	paint_bands(gun, trun, g.get("bands", []))
	for p in g.get("parts", []):
		bl.build_part(gun, p)
	if abs(g["profile"][-1][0] - muzzle_y) > pz.TOL:
		pz.check("gun_tip_y", g["profile"][-1][0], muzzle_y, problems)
	return gun


bl.build_gun = build_gun


# ----------------------------------------------------------------------------------------------- running gear

def arc_lathe(node, prof, x_out, side, cy, cz, segs, a0, a1, paints, cap=None, cap_in=None):
	"""Lathe about the x axis at (cy, cz), only from angle a0 to a1 (deg, 0 = +y, 90 = up). prof [(r, a)], a inwards from x_out."""
	bm = node.bm
	rows = []
	for r, a in prof:
		row = []
		for i in range(segs + 1):
			t = math.radians(a0 + (a1 - a0) * i / segs)
			row.append(bm.verts.new((side * (x_out - a), cy + r * math.cos(t), cz + r * math.sin(t))))
		rows.append(row)
	faces = []
	for k in range(len(rows) - 1):
		for i in range(segs):
			f = bm.faces.new((rows[k][i], rows[k][i + 1], rows[k + 1][i + 1], rows[k + 1][i]))
			f.material_index = bt.pid(paints[k] if isinstance(paints, list) else paints)
			faces.append(f)
	for row, paint in ((rows[0], cap), (rows[-1], cap_in)):
		if paint:
			f = bm.faces.new(row)
			f.material_index = bt.pid(paint)
			faces.append(f)
	bm.normal_update()
	# outward: away from the axis / towards the outside
	mid = Vector((side * (x_out - prof[-1][1] / 2 - 0.05), cy, cz))
	for f in faces:
		if f.normal.dot(f.calc_center_median() - mid) < 0:
			f.normal_flip()
	return faces


def build_wheels(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw = rg["road_wheels"]
	a0, a1 = rw["arc_deg"]
	for i, y in enumerate(rw["y"]):
		for row in rw["stations"][i % len(rw["stations"])]:
			rd = rw["rows"][row]
			kd = rw[rd["kind"]]
			arc_lathe(wn, kd["profile"], rd["x_out"], side, y, rw["z"], kd["segs"], a0, a1, kd["paints"], kd.get("cap"))
	for w in (rg["sprocket"], rg["idler"]):
		b0, b1 = w["arc_deg"]
		arc_lathe(wn, w["profile"], w["x_out"], side, w["y"], w["z"], w["segs"], b0, b1, w["paints"], w.get("cap"))
	for p in rg.get("parts", []):  # bogie carriers etc., right side coordinates
		q = dict(p)
		q["c"] = [side * p["c"][0], p["c"][1], p["c"][2]]
		bl.build_part(wn, q)
	return wn


def build_track(nodes, rg, side):
	"""Track of a hull with low side walls: only what can be seen (module doc). UVs as build_pz4g.build_track (U across, V per link)."""
	tr = rg["track"]
	sample, per = pz.track_loop(rg)
	links = max(1, round(per / tr["link_pitch"]))
	pitch = per / links
	t = tr["thickness"]
	hd = tr["hide"]
	nm = "TrackL" if side < 0 else "TrackR"
	tn = bt.Node(nm, material="tank_track")
	nodes[nm] = tn
	bm = tn.bm

	def normals(pts):
		out = []
		for i in range(len(pts)):
			d = (Vector(pts[(i + 1) % len(pts)]) - Vector(pts[i - 1])).normalized()
			out.append(Vector((d.y, -d.x)))
		return out

	def hidden(c):
		return c[1] > hd["z"] and hd["y"][0] < c[0] < hd["y"][1]
	outline = sample(2 * links)[1::2]   # the belt bends between two links: every bar lies on one flat piece of the belt, never across a bend
	nrm = normals(outline)
	n = len(outline)
	xa, xb = side * tr["x"][0], side * tr["x"][1]
	faces = []

	def uvf(f, uvs, want):
		f.material_index = bt.pid("track_tex")
		for lp, uv in zip(f.loops, uvs):
			lp[tn.uv].uv = uv
		f.normal_update()
		if f.normal.dot(want) < 0:
			f.normal_flip()
		faces.append(f)
	ring = []
	for i in range(n):
		p = Vector(outline[i])
		o = p + nrm[i] * t
		ring.append([Vector((xa, o.x, o.y)), Vector((xb, o.x, o.y)), Vector((xb, p.x, p.y)), Vector((xa, p.x, p.y))])
	cache = {}

	def vert(i, k):
		if (i, k) not in cache:
			cache[(i, k)] = bm.verts.new(ring[i][k])
		return cache[(i, k)]
	for i in range(n):
		j = (i + 1) % n
		mid = ((outline[i][0] + outline[j][0]) / 2, (outline[i][1] + outline[j][1]) / 2)
		if hidden(mid):
			continue
		nn = (nrm[i] + nrm[j]).normalized()
		vi, vj = i + 0.5, i + 1.5
		wants = [Vector((0, nn.x, nn.y)), Vector((side, 0, 0)), Vector((0, -nn.x, -nn.y)), Vector((-side, 0, 0))]
		for k in range(4):
			if k == 0 and nn.y < -0.97:  # lies on the ground
				continue
			if k == 3 and nn.y < -0.97:  # hull-side edge of the ground run: under the belly
				continue
			k2 = (k + 1) % 4
			u0, u1 = ((0.0, 1.0) if k == 0 else (1.0, 0.0)) if k in (0, 2) else (0.0, 0.06)
			uvf(bm.faces.new((vert(i, k), vert(j, k), vert(j, k2), vert(i, k2))), ((u0, vi), (u0, vj), (u1, vj), (u1, vi)), wants[k])
	outer = [Vector(outline[i]) + nrm[i] * t for i in range(n)]
	g = tr["bar"]
	sink = 0.012   # bars and blocks reach this far into the belt
	b = tr["blocks"]

	def bar(base, nn, d, x0, x1, ln, h, vv, ends, ground):
		co = [base + d * a + nn * hh for a, hh in ((-ln / 2, -sink), (ln / 2, -sink), (ln * 0.36, h), (-ln * 0.36, h))]
		v0 = [bm.verts.new((x0, q.x, q.y)) for q in co]
		v1 = [bm.verts.new((x1, q.x, q.y)) for q in co]
		cen = sum((Vector((0, q.x, q.y)) for q in co), Vector()) / 4
		for k in (1, 2, 3):
			if ground and k == 2:
				continue
			f = bm.faces.new((v0[k], v0[(k + 1) % 4], v1[(k + 1) % 4], v1[k]))
			want = f.calc_center_median() - cen
			want.x = 0
			uvf(f, ((0.1, vv), (0.1, vv), (0.9, vv), (0.9, vv)), want)
		outer = v1 if abs(x1) > abs(x0) else v0
		inner = v0 if outer is v1 else v1
		uvf(bm.faces.new(outer), ((0.1, vv),) * 4, Vector((side, 0, 0)))
		if ends:
			uvf(bm.faces.new(inner), ((0.1, vv),) * 4, Vector((-side, 0, 0)))
	for i in range(n):
		q0, q1 = outer[i - 1], outer[i]     # link i lies between the bends i - 1 and i
		if hidden((Vector(outline[i - 1]) + Vector(outline[i])) / 2):
			continue
		d = (q1 - q0).normalized()
		nn = Vector((d.y, -d.x))
		ground = nn.y < -0.97
		c = (q0 + q1) / 2
		vv = i + 0.35
		bar(c, nn, d, xa, xb, g["len"], g["h"][i % len(g["h"])], vv, not ground, ground)
		if not ground:  # connector blocks between two bars, on the wraps one sees from the front and the rear
			c2 = q1
			nn = nrm[i]
			d = Vector((-nn.y, nn.x))
			w = (tr["x"][1] - tr["x"][0] - 2 * b["inset"]) / b["count"]
			for k in range(b["count"]):
				x0 = tr["x"][0] + b["inset"] + k * w + b["gap"] / 2
				bar(c2, nn, d, side * x0, side * (x0 + w - b["gap"]), b["len"], b["h"], vv + 0.3, True, False)
	tn.explicit_uv = True
	return pitch


bl.build_wheels_luchs = build_wheels
pz.build_track = build_track


# ----------------------------------------------------------------------------------------------- camo projection

_ORIG_FINALIZE = bt.finalize
MARGIN = 0.05
STAT = {}


def _fold(x, half):
	t = (x + half) % (4 * half)
	return (t if t < 2 * half else 4 * half - t) - half


def _lerp_table(tab, z, k):
	if z <= tab[0][0]:
		return tab[0][k]
	for a, b in zip(tab, tab[1:]):
		if z <= b[0]:
			f = (z - a[0]) / (b[0] - a[0])
			return a[k] + (b[k] - a[k]) * f
	return tab[-1][k]


def _roll_ab(r, p):
	"""Rolled turret front: a = arc length of the plan section from the centre line, b = arc length of the profile at its nearest point, so a casting
	that stands on the roll (the mantlet) and its edges continue the pattern. `prof` [y, z, arc] also runs back over the roof edge."""
	x, y, z = p.x - r["o"][0], p.y - r["o"][1], p.z - r["o"][2]
	tab = r["table"]  # rows [z, half width, side edge y, front y, profile arc]
	hw, ey, fy, s = (_lerp_table(tab, z, k) for k in (1, 2, 3, 4))
	P = [Vector((fx * hw, ey + (fy - ey) * q)) for fx, q in r["plan"]]  # from the centre line outwards
	q = Vector((abs(x), y))
	best, arc, acc = 1e9, 0.0, 0.0
	for a, b in zip(P, P[1:]):
		d = b - a
		ln = d.length
		t = min(max((q - a).dot(d) / max(ln * ln, 1e-9), 0.0), 1.0)
		dist = (q - (a + d * t)).length
		if dist < best - 1e-7:
			best, arc = dist, acc + ln * t
		acc += ln
	def at_x(k):  # value (0 = depth share, 1 = arc) of the plan section at |x|
		v, ac = abs(x) / hw, 0.0
		for (fa, qa), (fb, qb), a, b in zip(r["plan"], r["plan"][1:], P, P[1:]):
			ln = (b - a).length
			if v <= fb or fb >= 1.0:
				t = min((v - fa) / (fb - fa), 1.0)
				return qa + (qb - qa) * t if k == 0 else ac + ln * t
			ac += ln
	if "prof" in r:
		if z > tab[-1][0] - 0.004:  # on the roof: straight back from the edge
			arc = at_x(1)
		q = Vector((fy + y - (ey + (fy - ey) * at_x(0)), z))  # moved to the centre plane, same distance in front of the roll
		best = 1e9
		for (ya, za, sa), (yb, zb, sb) in zip(r["prof"], r["prof"][1:]):
			a, d = Vector((ya, za)), Vector((yb - ya, zb - za))
			t = min(max((q - a).dot(d) / d.length_squared, 0.0), 1.0)
			dist = (q - (a + d * t)).length
			if dist < best - 1e-7:
				best, s = dist, sa + (sb - sa) * t
	return math.copysign(arc, x), s


def _rule_for(node, f):
	c = f.calc_center_median()
	best, br = -2.0, None
	for r in RULES:
		if not node.name.startswith(r["node"]):
			continue
		if r["kind"] == "plane":
			if any(not lo <= c["xyz".index(ax)] <= hi for ax, (lo, hi) in r.get("box", {}).items()):
				continue
			s = f.normal.dot(Vector(r["n"]).normalized())
			if "wrap" in r and s > 0.5 and abs(c.x) > r["wrap"]["x_min"]:
				s = 3.0
			if "zone" in r:
				bx, by, bz, d = r["zone"]["beyond"]
				if bx * abs(c.x) + by * c.y + bz * c.z > d and abs(c.x) < r["zone"]["x_max"]:
					s = 2.4
		elif r["kind"] == "roll":
			bx, by, bz, d = r["beyond"]
			s = 3.0 if bx * abs(c.x) + by * c.y + bz * c.z > d and f.normal.z < 0.93 and c.z < r["z_max"] else -2.0
			if "roof_y" in r and c.y > r["roof_y"] and f.normal.z >= 0.93:  # nearly flat faces in front of the roof's weld seam: roof edge, mantlet top
				s = 3.0
		else:  # cyl (with `beyond`: only what lies in front of that plane and within `x_max`)
			s = 2.5
			if "beyond" in r:
				bx, by, bz, d = r["beyond"]
				s = 2.5 if bx * abs(c.x) + by * c.y + bz * c.z > d and abs(c.x) < r["x_max"] else -2.0
				if "r_max" in r and (math.hypot(c.x - r["axis"][0], c.z - r["axis"][1]) > r["r_max"] or f.normal.dot(Vector((bx, by, bz))) > 0.995):
					s = -2.0   # a casting standing on that plane: not the plate itself nor what lies further out on it
		if s > best:
			best, br = s, r
	return br


def _ab(r, p, c, n):
	if r["kind"] == "plane":
		if "wrap" in r:  # a chamfer unfolds into the wall's plane: slant length instead of its projection
			t = max(r["wrap"]["x_out"] - abs(p.x), 0.0)
			nyz = math.hypot(n.y, n.z)
			if t > 0.0 and nyz > 0.2 and abs(n.x) > 0.5:
				e = t * (1.0 - abs(n.x)) / (nyz * nyz)
				p = Vector((p.x, p.y + n.y * e, p.z + n.z * e))
		if "hinge" in r:  # a plate beyond a shallow edge unfolds into the neighbour's plane
			q, dd, m = (Vector(r["hinge"][k]) for k in ("q", "d", "m"))
			w = p - q
			s = w.dot(dd)
			p = q + dd * s + m * (w - dd * s).length
		d = p - Vector(r["o"])
		a, b = d.dot(Vector(r["u"])), d.dot(Vector(r["v"]))
	elif r["kind"] == "roll":
		a, b = _roll_ab(r, p)
	elif r.get("along") == "x":  # a tube across the hull: axis = (y, z)
		th = math.atan2(p.y - r["axis"][0], p.z - r["axis"][1])
		tc = math.atan2(c.y - r["axis"][0], c.z - r["axis"][1])
		a, b = p.x, (th + 2 * math.pi * round((tc - th) / (2 * math.pi))) * r["r"]
	else:
		dx, dz = p.x - r["axis"][0], p.z - r["axis"][1]
		cx, cz = c.x - r["axis"][0], c.z - r["axis"][1]
		tc = math.atan2(cx, cz)  # 0 on top, the seam underneath
		th = math.atan2(dx, dz)
		th += 2 * math.pi * round((tc - th) / (2 * math.pi))
		a, b = p.y - r["o_y"], th * r["r"]
	return a, b


def _seg(r, c):
	segs = r.get("segs", [{}])
	cut = r.get("cut")
	i = 0
	if cut:
		i = sum(1 for at in cut["at"] if c["xyz".index(cut["axis"])] > at)
	return segs[min(i, len(segs) - 1)]


def finalize_mapped(node, pal, paint_cfg, shading, mats):
	camo = paint_cfg.get("camo")
	if not RULES or not camo or node.explicit_uv or not any(node.name.startswith(r["node"]) for r in RULES):
		return _ORIG_FINALIZE(node, pal, paint_cfg, shading, mats)
	bm = node.bm
	base_id = bt.pid("base")
	bm.normal_update()
	for r in RULES:
		cut = r.get("cut")
		if not cut or not node.name.startswith(r["node"]):
			continue
		for at in cut["at"]:
			fs = [f for f in bm.faces if f.material_index == base_id and _rule_for(node, f) is r]
			if not fs:
				continue
			no, co = Vector((0, 0, 0)), Vector((0, 0, 0))
			i = "xyz".index(cut["axis"])
			no[i], co[i] = 1.0, at
			bm.edges.index_update()
			geom = sorted({v for f in fs for v in f.verts}, key=lambda v: v.index) + sorted({e for f in fs for e in f.edges}, key=lambda e: e.index) + fs
			bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=no)
			pz.canonical_order(bm)
			bm.normal_update()
	pz.canonical_order(bm)
	bm.normal_update()
	worn = bt.edge_faces(node, pal) if paint_cfg.get("edge_wear", True) else set()
	ha, hb = (m / 2 - MARGIN for m in pal.cfg["camo_slot_m"])
	uvs, over = {}, 0.0
	for i, f in enumerate(bm.faces):
		if f.material_index != base_id:
			continue
		r = _rule_for(node, f)
		c = f.calc_center_median()
		sg = _seg(r, c)
		out = []
		bad = False
		for lp in f.loops:
			a, b = _ab(r, lp.vert.co, c, f.normal)
			k = 0.0 if r.get("plain") else K  # `plain`: undersides get one point of the base colour
			a = a * k * sg.get("fa", 1) + sg.get("da", 0.0)
			b = b * k * sg.get("fb", 1) + sg.get("db", 0.0)
			bad = bad or abs(a) > ha + 0.06 or abs(b) > hb + 0.06
			out.append(pal.camo_uv(camo, _fold(a, ha), _fold(b, hb), f in worn))
		uvs[i] = out
		if bad:
			over += f.calc_area()
			STAT[(node.name, r["name"])] = STAT.get((node.name, r["name"]), 0.0) + f.calc_area()
	print("CAMO %s: %d mapped faces, %.2f m2 outside the slot (folded) %s" % (node.name, len(uvs), over,
		{k[1]: round(v, 2) for k, v in sorted(STAT.items()) if k[0] == node.name}))
	ob = _ORIG_FINALIZE(node, pal, paint_cfg, shading, mats)
	me = ob.data
	lay = me.uv_layers[0].data
	for i, uv in sorted(uvs.items()):
		for li, q in zip(me.polygons[i].loop_indices, uv):
			lay[li].uv = q
	return ob


bt.finalize = finalize_mapped

if __name__ == "__main__":
	bl.main()
