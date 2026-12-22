"""panzer_lanes garage-only Axis light T5 pieces (designed by the game, ADR 0073 / 0017): explicit-coordinate spec -> .glb.

    python3 assets/source/tanks/make_spec_gx_t5_axis_light.py        # writes the two specs (they are generated)
    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_axis_light.py -- \
        --spec assets/source/tanks/specs/gx_ax_light5.json --out assets/models/tanks/gx_ax_light5.glb [--blend x.blend] [--strict]
    blender -b --factory-startup -P assets/source/tanks/build_gx_t5_axis_light.py -- \
        --spec assets/source/tanks/specs/gx_ax_light5.json --variants assets/source/tanks/specs/gx_ax_light5_variants.json \
        --out assets/models/tanks/gx_ax_light5_variants.glb

Id built with it (design/models/gx_t5_axis_light/README.md): gx_ax_light5 (light hull, light turret, light gun T5; the
variants glb adds the autocannon T5 `Gun_gx_ac_ax5`). Garage-only: no data/tanks file; the variants spec's
`data_proposal.tank` is the stand-in data.

A thin module over build_gx_t4_axis_light.py (imported unchanged: the camo fold + face cut with the spec keys `camo_scale` /
`camo_offset_m`, the determinism, checks, variants build and node contract of build_luchs.py / build_pz4g.py). It adds:

- `build_wheels_t5`: dual dished road wheels with lightening holes (`road_wheels.holes`), torsion-bar arms, bump stops, shock
  absorbers, dual return rollers on brackets, a two-ring rear sprocket with a dished, holed disc (`sprocket.disc_profile`,
  `holes`) and a two-ring spoked front idler;
- `build_track_t5`: the track belt cut at the links, so every cleat stands on it with its whole foot, bends included;
- `camo_ab` on a `loft_rings` part (the cast turret shell, the mantlets): per vertex camo coordinates, the pattern draped along the
  surface (`build_part_drape`, `finalize_drape`), because a box projection breaks the pattern all round a leaning casting;
- `build_gun_t5`: gun block keys `camo_shift` (the gun's own place in the camo slot), `profile_x` (the lathe profile repeated at
  these lateral offsets: a twin mount) and `tip_y` (the muzzle when the profile stops at an open brake made of parts).
"""
import math
import os
import sys

import bmesh
from mathutils import Vector, kdtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_tank as bt  # noqa: E402
import build_pz4g as pz  # noqa: E402
import build_luchs as bl  # noqa: E402
import build_gx_t4_axis_light  # noqa: E402,F401  (camo fold + cut patches; its wheels are replaced below)


def _holes(wn, side, xf, y, z, h):
	"""Dark lightening holes: small flat polygons just proud of a disc face at x = xf."""
	m = bt.frame((side * xf, y, z), (0, 1, 0), (0, 0, side), (side, 0, 0))
	for k in range(h["n"]):
		a = 2 * math.pi * (k + 0.5) / h["n"]
		c = (h["rc"] * math.cos(a), h["rc"] * math.sin(a))
		wn.flat([(c[0] + px, c[1] + py) for px, py in bt.circle(h["r"], h.get("sides", 6))], m, "grille")


def _ring(w, r_out, r_in, n, teeth=False):
	out, inn = [], []
	for i in range(n):
		a = 2 * math.pi * i / n
		r = r_out
		if teeth:  # four points per tooth: root, root, tip, tip (square-topped teeth, narrower at the tip)
			k, m = divmod(i, 4)
			a = 2 * math.pi * (k + (0.02, 0.44, 0.58, 0.88)[m]) / (n // 4)
			r = r_out if m >= 2 else w["root_r"]
		out.append((w["y"] + r * math.cos(a), w["z"] + r * math.sin(a)))
		inn.append((w["y"] + r_in * math.cos(a), w["z"] + r_in * math.sin(a)))
	return out, inn


def build_wheels_t5(nodes, rg, side):
	wn = bt.Node("Wheels" + ("L" if side < 0 else "R"), grime=0.92)
	nodes[wn.name] = wn
	rw, sus, wc = rg["road_wheels"], rg["suspension"], rg["wheel_x"]
	w, xo, xi = rw["width"], rw["x"]["out"], rw["x"]["in"]
	for y in rw["y"]:
		pz.lathe_x(wn, [tuple(p) for p in rw["profile"]], side * (xo + w / 2), side, y, rw["z"], rw["segs"], rw["paints"], "steel_dark", None)
		pz.lathe_x(wn, [tuple(p) for p in rw["inner_profile"]], side * (xi + w / 2), side, y, rw["z"], rw["inner_segs"], rw["inner_paints"], None, None)
		_holes(wn, side, xo + w / 2 - rw["holes"]["a"], y, rw["z"], rw["holes"])
		ax = side * sus["arm_x"]
		pz.cyl(wn, (ax, y, rw["z"]), (side * sus["pivot_x"], y + sus["pivot"][0], rw["z"] + sus["pivot"][1]), sus["arm_r"], 6, "steel_dark", caps=False)
		pz.cyl(wn, (ax, y, rw["z"]), (side * (xo - 0.02), y, rw["z"]), sus["axle_r"], 6, "steel_dark", caps=False)
		bs = sus["bump_stop"]
		pz.obox(wn, (side * (rg["hull_x"] + bs["size"][0] / 2), y + bs["dy"], bs["z"]), bs["size"], (0, 0, 0), "base")
	sh = sus["shock"]
	for i in sus["shock_on"]:
		y, x = rw["y"][i], side * sh["x"]
		p0 = (x, y + sh["dy"][0], rw["z"] + sh["dz"][0])
		p1 = (x, y + sh["dy"][1], rw["z"] + sh["dz"][1])
		pm = tuple(a + (b - a) * 0.55 for a, b in zip(p0, p1))
		pz.cyl(wn, p0, pm, sh["r"], 8, "steel_dark")
		pz.cyl(wn, pm, p1, sh["r"] * 0.65, 6, "steel_dark")
	rr = rg["return_rollers"]
	for y, z in rr["yz"]:
		pz.lathe_x(wn, [tuple(q) for q in rr["profile"]], side * (rr["x"] + rr["width"] / 2), side, y, z, rr["segs"], rr["paints"], "steel_dark", None)
		pz.cyl(wn, (side * rg["hull_x"], y, z), (side * (rr["x"] - rr["width"] / 2 + 0.01), y, z), rr["axle_r"], 6, "steel_dark", caps=False)
	# rear sprocket: two toothed rings, a dished disc with holes, the final-drive axle
	sp = rg["sprocket"]
	out, inn = _ring(sp, sp["r"], sp["inner_r"], sp["teeth"] * 4, teeth=True)
	pz.annulus_x(wn, out, inn, side * (wc + sp["ring_dx"]), sp["ring_w"], "metal_worn", inner_wall=False)
	hw = sp["ring_w"] / 2
	pz.lathe_x(wn, [(sp["inner_r"], 0.0), (sp["r"], 0.0), (sp["r"], sp["ring_w"])], side * (wc - sp["ring_dx"] + hw), side, sp["y"], sp["z"], 12, "metal_worn")
	xd = wc + sp["ring_dx"] + sp["ring_w"] / 2 + sp["disc_out"]
	pz.lathe_x(wn, [tuple(p) for p in sp["disc_profile"]], side * xd, side, sp["y"], sp["z"], sp["segs"], sp["disc_paints"], "steel_dark", None)
	_holes(wn, side, xd - sp["holes"]["a"], sp["y"], sp["z"], sp["holes"])
	# front idler: a spoked outer ring (build_luchs) and a plain inner ring behind it
	idl = rg["idler"]
	bl._spoked_ring(wn, idl, side, wc)
	pz.lathe_x(wn, [(idl["inner_r"], 0.0), (idl["r"], 0.0), (idl["r"], idl["ring_w"])], side * (wc - idl["ring_dx"] + idl["ring_w"] / 2), side, idl["y"], idl["z"], 14, "base")
	return wn


def build_track_t5(nodes, rg, side):
	"""build_pz4g.build_track (same spec keys, link count, cleat shape and UV rules), but every cleat stands on the belt with its whole
	foot: the belt's corners lie midway between two links, so each link has one straight piece of belt under it. There the belt is cut
	independently of the links and the cleats follow the ideal curve (up to 1.8 cm of air at the bends). Straight runs are one piece.
	Same approach as build_gx_t5_axis_medium.py. No guide horns (spec `horn.x` is empty here)."""
	tr = rg["track"]
	if tr["horn"]["x"]:
		raise SystemExit("ERROR build_track_t5 builds no guide horns")
	sample, per = pz.track_loop(rg)
	links = max(1, round(per / tr["link_pitch"]))
	pitch, t = per / links, tr["thickness"]
	pts = [Vector(p) for p in sample(links * 2)]  # even index = centre of a link, odd = corner between two links
	sup = sorted([rg["idler"]["y"], rg["sprocket"]["y"]] + [y for y, _ in rg["return_rollers"]["yz"]])
	fine = []
	for i, p in enumerate(pts):  # the upper run sags between its supports
		d = (pts[(i + 1) % len(pts)] - pts[i - 1]).normalized()
		q = p.copy()
		if -d.x > 0.85 and sup[0] < p.x < sup[-1]:
			a, b = next((a, b) for a, b in zip(sup, sup[1:]) if a <= p.x <= b)
			q.y -= tr["sag"] * math.sin(math.pi * (p.x - a) / (b - a))
		fine.append(q)
	mid = []  # corner i, between link i and link i + 1, moved out so that the links' centres stay on the curve
	for i in range(links):
		c0, m, c1 = fine[2 * i], fine[2 * i + 1], fine[(2 * i + 2) % (2 * links)]
		mid.append(m * 2 - (c0 + c1) / 2)
	keep = []
	for i in range(links):  # a corner on the line between the last kept one and the next is dropped
		if keep and i < links - 1:
			a = mid[keep[-1]]
			d = (mid[i + 1] - a).normalized()
			if all(abs((mid[k] - a).cross(d)) < 0.0015 for k in range(keep[-1] + 1, i + 1)):
				continue
		keep.append(i)
	n = len(keep)
	P = [mid[i] for i in keep]
	seg = [(P[(j + 1) % n] - P[j]).normalized() for j in range(n)]
	nrm = [Vector((d.y, -d.x)) for d in seg]
	out = [P[j] + (nrm[j - 1] + nrm[j]) * (t / max(1.0 + nrm[j - 1].dot(nrm[j]), 0.5)) for j in range(n)]
	nm = "TrackL" if side < 0 else "TrackR"
	tn = nodes[nm] = bt.Node(nm, material="tank_track")
	new, faces = tn.bm.verts.new, []

	def add(vs, us, ws):
		f = tn.bm.faces.new(vs)
		f.material_index = bt.pid("track_tex")
		for loop, u, w in zip(f.loops, us, ws):
			loop[tn.uv].uv = (u, w)
		faces.append(f)
	x0, x1 = side * tr["x"][0], side * tr["x"][1]
	ring = [(new((x0, *o)), new((x1, *o)), new((x1, *p)), new((x0, *p))) for o, p in zip(out, P)]
	for j in range(n):
		a, b = ring[j], ring[(j + 1) % n]
		va, vb = keep[j] + 0.5, (keep[j + 1] if j < n - 1 else links + keep[0]) + 0.5
		for k in tr["faces"]:  # 0 outer, 1 outer edge, 2 inner, 3 hull-side edge
			u0, u1 = {0: (0.0, 1.0), 2: (1.0, 0.0)}.get(k, (0.0, 0.06))
			add((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]), (u0, u0, u1, u1), (va, vb, vb, va))
	g = tr["grouser"]
	xa, xb = side * (tr["x"][0] + g["inset"]), side * (tr["x"][1] - g["inset"])
	for i in range(1, links + 1):  # link i stands between corners i - 1 and i (the last one is link 0)
		j = max(m for m in range(n) if keep[m] <= i - 1)
		k1 = keep[j + 1] if j < n - 1 else links + keep[0]
		foot = P[j].lerp(P[(j + 1) % n], (i - 0.5 - keep[j]) / (k1 - keep[j])) + nrm[j] * (t - 0.001)  # 1 mm into the belt
		h = g["h"][(i % links) % len(g["h"])]
		cs = [foot + seg[j] * a + nrm[j] * b for a, b in ((-g["len"] / 2, 0.0), (g["len"] / 2, 0.0), (g["len"] * 0.375, h + 0.001), (-g["len"] * 0.375, h + 0.001))]
		v0, v1 = [new((xa, *c)) for c in cs], [new((xb, *c)) for c in cs]
		for k in (1, 2, 3):
			add((v0[k], v0[(k + 1) % 4], v1[(k + 1) % 4], v1[k]), (0.1, 0.9, 0.9, 0.1), [i + 0.35] * 4)
		add(v1, (0.1, 0.9, 0.9, 0.1), [i + 0.35] * 4)
	bmesh.ops.recalc_face_normals(tn.bm, faces=faces)
	tn.explicit_uv = True
	return pitch


def build_gun_t5(name, g, trun, muzzle_y, problems):
	gun = bt.Node(name, origin=trun, camo_shift=g.get("camo_shift", 0.0))
	for dx in g.get("profile_x", [0.0]):
		m = bt.axis_frame((trun.x + dx, 0.0, trun.z), (0, 1, 0))
		gun.lathe([(r, y) for y, r in g["profile"]], m, g["segs"], g.get("paints", "base"), "grille", "grille")
	for p in g.get("parts", []):
		bl.build_part(gun, p)
	tip = g.get("tip_y", g["profile"][-1][0])
	if abs(tip - muzzle_y) > pz.TOL:
		pz.check("gun_tip_y", tip, muzzle_y, problems)
	return gun


# ----------------------------------------------------------------------------------------------- draped camo on the castings

_ORIG_PART = pz.build_part
_ORIG_FINALIZE = bt.finalize  # build_gx_t4_axis_light.finalize_cut


def build_part_drape(node, p):
	"""pz.build_part; a `loft_rings` part with `camo_ab` (per ring vertex [a, b] in metres of the camo slot) is noted on its node."""
	if "camo_ab" in p:
		if not hasattr(node, "drape"):
			node.drape = {}
		for ring, abs_ in zip(p["rings"], p["camo_ab"]):
			for v, ab in zip(ring, abs_):
				node.drape[tuple(v)] = ab
	return _ORIG_PART(node, p)


def finalize_drape(node, pal, paint_cfg, shading, mats):
	"""Faces made only of noted vertices take their palette UV from `camo_ab` instead of the box projection, so the pattern
	runs unbroken over a casting."""
	drape, shift, origin = getattr(node, "drape", None), node.camo_shift, node.origin.copy()
	ob = _ORIG_FINALIZE(node, pal, paint_cfg, shading, mats)
	camo = paint_cfg.get("camo")
	if not drape or not camo:
		return ob
	me = ob.data
	uv = me.uv_layers[0].data
	keys = sorted(drape)
	tree = kdtree.KDTree(len(keys))
	for i, k in enumerate(keys):
		tree.insert(k, i)
	tree.balance()

	def look(co):
		_, i, d = tree.find(co)
		return drape[keys[i]] if d < 0.0015 else None
	n = 0
	for f in me.polygons:
		ab = [look(me.vertices[i].co + origin) for i in f.vertices]
		if any(x is None for x in ab):
			continue
		n += 1
		for li, (a, b) in zip(f.loop_indices, ab):
			uv[li].uv = pal.camo_uv(camo, a + shift, b)
	print("DRAPE %s %d faces" % (ob.name, n))
	return ob


# ----------------------------------------------------------------------------------------------- turret crosses in the variants glb

_ORIG_MARKINGS = pz.markings


def markings_turret(nodes, mk):
	"""build_luchs' variants build marks its `Turret_*` copies with the numbers only; add the spec's Turret crosses, so the base
	turret copy equals the base glb's turret (the bake then shares its atlas islands and strips its decal faces)."""
	if set(nodes) == {"Turret"} and "crosses" not in mk and mk.get("numbers") and "--spec" in sys.argv:
		spec = bt.load_json(sys.argv[sys.argv.index("--spec") + 1])
		mk = dict(mk, crosses=[c for c in spec["paint"]["markings"].get("crosses", []) if c.get("node") == "Turret"])
	return _ORIG_MARKINGS(nodes, mk)


pz.markings = markings_turret
pz.build_part = build_part_drape
bt.finalize = finalize_drape
pz.build_track = build_track_t5
bl.build_wheels_luchs = build_wheels_t5
bl.build_gun = build_gun_t5

if __name__ == "__main__":
	bl.main()
