"""The village farm props (task village-kit-r2, part village_farm): three barns with their broken states, a lean-to
shed and a stone bakehouse. Pure Python: each builder takes (spec, prop entry) and returns {"Body": geom.Mesh}.
Key dimensions come from specs/farm.json; construction logic and small part sizes are here.

Local axes (Blender): X = footprint x (long axis), Y = footprint z (Godot -Z), Z up; origin = footprint centre on the
ground. The main facade (cart doors, door) faces Blender -Y = Godot +Z, toward the follow camera. Broken builders
return the `_broken_xn` mesh (remnant strip at the -X gable end); `_broken_xp` is its mirror (build_farm.py).
"""
import math
import os
import sys

import farm_ruins
from farm_geo import G, P, F, ext, beam, xbox, linspace, long_wall, gable_wall, niche, SagRoof, arch_door, slit, \
	plank_door, ash_floor, debris, stub_line, spill, patch_poly

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import anim_nodes as AN  # noqa: E402  (../anim_nodes.py: animation-node marks, they add no faces)


def roles(spec, p):
	r = dict(spec["roles"])
	r.update(p.get("roles", {}))
	return r


def S_of(R):
	return {"dark": R["dark"], "quoin": R["quoin"], "door": R["door"], "iron": R["iron"], "oak": R["oak"]}


def wall_pos(hx, hy):
	"""The four outer Walls of an L x D block: front (-Y), back (+Y), left (-X), right (+X); s from the left end seen
	from outside."""
	return {"front": P.Wall((-hx, -hy, 0), (0, -1, 0)), "back": P.Wall((hx, hy, 0), (0, 1, 0)),
			"left": P.Wall((-hx, hy, 0), (-1, 0, 0)), "right": P.Wall((hx, -hy, 0), (1, 0, 0))}


def remnant_x(p, side=-1):
	fx = p["footprint_m"][0]
	rd = p["breakable"]["rd"]
	return (-fx / 2 + 0.15, -fx / 2 + 0.15 + rd) if side < 0 else (fx / 2 - 0.15 - rd, fx / 2 - 0.15)


def clamp_poly(poly, zmax):
	return [(s, min(z, zmax)) for s, z in poly]


# ================================================================================================ stone barn
def anim_extras(m, R, hx, y0, y1, eave, under, yr, n, xr=None, open_x=()):
	"""Hidden extras of an intact barn for the destruction animation (../anim_nodes.py): inner faces of the walls up
	to the roof underside, wall tops, n attic trusses (beam_<n>: the barn's roof timbers that fold down). No floor
	(the open bays have their own). Cut off before the atlas layout; UVs borrowed from the part's atlas."""
	AN.begin_extras(m)
	AN.shell(m, -hx, hx, y0, y1, 0.4, eave, under, R["wall"], R["rubble"], None, open_x=open_x)
	a, b = xr if xr else (-hx + 1.0, hx - 1.0)
	for i in range(n):
		x = a + (b - a) * i / max(1, n - 1)
		AN.truss(m, "beam_%d" % i, (x, y0 + 0.4), (x, y1 - 0.4), eave - 0.1, under(x, yr) - 0.08, R["oak"])


def barn_stone(spec, p):
	"""Long Normandy limestone barn: two segmental-arch cart doors with plank leaves (one leaf open), dressed jambs
	and voussoirs, two buttresses, slit vents, quoins, a damp footing, a pitching door in the +X gable, a long pantile
	roof with a slight ridge sag and a few patches of newer tiles."""
	R = roles(spec, p)
	S = S_of(R)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	L, D, eave = p["L"], p["D"], p["eave"]
	hx, hy = L / 2, D / 2
	tr = 0.22
	zr = H - 0.13
	k = (zr - eave - tr) / hy
	ovy = fy / 2 - hy
	zF = eave + tr - k * ovy
	roof = SagRoof(-fx / 2, fx / 2, -fy / 2, fy / 2, 0.0, zr, zF, zF, tr, sag=p.get("sag", 0.14), nx=8, ywF=-hy, ywB=hy)
	AN.mark(m, "roof", ("gable_x", 0.0))  # the roof, its verge copings and moss patches
	roof.build(m, R["roof"], R["verge"], R["verge"], ridge=R["ridge"], ends=(False, False))
	# dressed-stone gable copings over both verges (light lines framing the roof from above), kneelers at the eaves
	cw, ch_ = 0.5, 0.12
	for sx in (-1, 1):
		xo, xi = sx * fx / 2, sx * (fx / 2 - cw)
		for ya, yb in ((-fy / 2, 0.0), (0.0, fy / 2)):
			ys = linspace(ya, yb, 2)
			for j in range(2):
				y0_, y1_ = ys[j], ys[j + 1]
				F(m, [(xi, y0_, roof.top(xi, y0_) + ch_), (xo, y0_, roof.top(xo, y0_) + ch_),
					  (xo, y1_, roof.top(xo, y1_) + ch_), (xi, y1_, roof.top(xi, y1_) + ch_)], R["coping"], (0, 0, 1))
				F(m, [(xo, y0_, roof.top(xo, y0_) + ch_), (xo, y1_, roof.top(xo, y1_) + ch_),
					  (xo, y1_, roof.top(xo, y1_) - tr - 0.06), (xo, y0_, roof.top(xo, y0_) - tr - 0.06)], R["coping"],
				  (sx, 0, 0))
				F(m, [(xi, y0_, roof.top(xi, y0_) + ch_), (xi, y1_, roof.top(xi, y1_) + ch_),
					  (xi, y1_, roof.top(xi, y1_) - 0.03), (xi, y0_, roof.top(xi, y0_) - 0.03)], R["coping"], (-sx, 0, 0))
		for y, sy in ((-fy / 2 + 0.03, -1), (fy / 2 - 0.03, 1)):
			F(m, [(xi, y, roof.top(xi, y) + ch_), (xo, y, roof.top(xo, y) + ch_), (xo, y, roof.top(xo, y) - tr - 0.06),
				  (xi, y, roof.top(xi, y) - tr - 0.06)], R["coping"], (0, sy, 0))
	for k_, (cx_, cy_, rx_, ry_) in enumerate(p.get("moss", [])):
		roof.blob(m, cx_, cy_, rx_, ry_, R["roof_moss"], 300 + k_)
	AN.mark(m, "Body")
	W = R["wall"]
	long_wall(m, -hx, hx, -hy, 0.0, eave, W, -1)
	long_wall(m, -hx, hx, hy, 0.0, eave, W, 1)
	for x, sg in ((-hx, -1), (hx, 1)):
		prof = [(hy, roof.top(x, hy) - tr), (0.0, roof.top(x, 0.0) - tr), (-hy, roof.top(x, -hy) - tr)]
		gable_wall(m, x, -hy, hy, prof, W, sg)
	# damp footing (proud batter course) and quoins
	fh = 0.6
	for sy in (-1, 1):
		m.box((0, sy * (hy + 0.05), fh / 2), (L + 0.2, 0.1, fh), R["damp"], skip=("+y" if sy < 0 else "-y", "+x", "-x"))
	for sx in (-1, 1):
		m.box((sx * (hx + 0.05), 0, fh / 2), (0.1, D + 0.2, fh), R["damp"], skip=("+x" if sx < 0 else "-x",))
	P.quoins(m, L, D, fh, eave - 0.05, R["quoin"], course=0.36, long=0.55, short=0.3, proud=0.04)
	w = wall_pos(hx, hy)
	for d in p["cart_doors"]:
		arch_door(m, w["front"], d["x"] + hx, d["w"], d["spring"], d["rise"], S, open_left=d.get("open", False))
	for d in p.get("back_doors", []):
		arch_door(m, w["back"], hx - d["x"], d["w"], d["spring"], d["rise"], S, ring=0.3, proud=0.08, n_v=5)
	# buttresses on the front wall: sloped profile, inside the eave overhang
	bd = ovy - 0.04
	for x in p.get("buttress_x", []):
		prof = [(0.0, 0.0), (bd, 0.0), (bd, 0.55), (0.14, 3.0), (0.0, 3.25)]
		ext(m, prof, (x - 0.4, -hy, 0.0), (0, -1, 0), (0, 0, 1), (0.8, 0, 0), R["quoin"], cap0=W, cap1=W, skip=(4,),
			edge_surfs=[W, R["damp"], R["quoin"], R["quoin"], W])
	for wn, items in p.get("slits", {}).items():
		for s, z0, h in items:
			slit(m, w[wn], s, z0, h, S)
	# pitching door high in the +X gable, with a hoist beam stub
	pd = p["pitch_door"]
	plank_door(m, w["right"], pd["s"], pd["w"], (pd["z0"], pd["z1"]), S, frame=R["quoin"])
	beam(m, (hx - 0.4, pd["s"] - hy, pd["z1"] + 0.45), (fx / 2 - 0.03, pd["s"] - hy, pd["z1"] + 0.45), 0.18, 0.18,
		 R["oak"])
	# owl hole in the -X gable
	old = m.push(w["left"].xf())
	m.box((hy, -0.01, eave + 1.3), (0.32, 0.02, 0.32), R["dark"], skip=("+y",))
	m.box((hy, -0.03, eave + 1.06), (0.6, 0.06, 0.12), R["quoin"], skip=("+y",))
	m.pop(old)
	anim_extras(m, R, hx, -hy, hy, eave, lambda x, y: roof.top(x, y) - tr - 0.04, 0.0, 4)
	return {"Body": m}


# ================================================================================================ timber barn
def barn_timber(spec, p):
	"""Grey vertical-boarded barn on a granite plinth: a wall-dormer hay gable on the front with an open loft door,
	straw and a hoist beam under its hood, a sliding plank door half open on an iron rail (dark bay with straw inside),
	oak corner posts, an old slate-dark tile roof with a sagging ridge patched with rusty corrugated-iron sheets."""
	R = roles(spec, p)
	S = S_of(R)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	L, eave = p["L"], p["eave"]
	ovf, ovb = p["ov_front"], p["ov_back"]
	yF, yB = -fy / 2, fy / 2
	ywF, ywB = yF + ovf, yB - ovb
	hx = L / 2
	cy = (ywF + ywB) / 2
	hd = (ywB - ywF) / 2
	tr = 0.2
	zr = H - 0.13
	k = (zr - eave - tr) / hd
	zF = eave + tr - k * ovf
	zB = eave + tr - k * ovb
	hg = p["hay_gable"]
	xc, wd, kg = hg["x"], hg["w"], hg["pitch"]
	wr = wd / 2 + 0.22
	roof = SagRoof(-fx / 2, fx / 2, yF, yB, cy, zr, zF, zB, tr, sag=p.get("sag", 0.2), nx=8, ywF=ywF, ywB=ywB)
	AN.mark(m, "roof", ("gable_x", cy))  # the roof and its corrugated patches
	roof.build(m, R["roof"], R["verge"], R["verge"], ridge=R["ridge"], front_gap=(xc - wr, xc + wr), end_walls=(-hx, hx))
	for (xa, xb, ya, yb, skew) in p.get("iron_patches", []):
		roof.corrugated(m, xa, xb, ya, yb, [R["roof_iron"], R["roof_iron_rust"]], R["iron"], skew=skew)
	AN.mark(m, "Body")
	W = R["wall"]
	ph = p["plinth_h"]
	sd = p["slide_door"]
	da, db, dh = sd["x0"], sd["x1"], sd["h"]
	dm = (da + db) / 2
	long_wall(m, -hx, hx, ywF, 0.0, eave, W, -1, holes=[(da, dm, 0.0, dh)])
	long_wall(m, -hx, hx, ywB, 0.0, eave, W, 1)
	for x, sg in ((-hx, -1), (hx, 1)):
		prof = [(ywB, roof.top(x, ywB) - tr), (cy, roof.top(x, cy) - tr), (ywF, roof.top(x, ywF) - tr)]
		gable_wall(m, x, ywF, ywB, prof, W, sg)
	# granite plinth (not across the door opening)
	for (xa, xb) in ((-hx - 0.06, da), (db, hx + 0.06)):
		m.box(((xa + xb) / 2, ywF - 0.04, ph / 2), (xb - xa, 0.08, ph), R["plinth"], skip=("+y",))
	m.box((0, ywB + 0.04, ph / 2), (L + 0.12, 0.08, ph), R["plinth"], skip=("-y",))
	for sx in (-1, 1):
		m.box((sx * (hx + 0.04), cy, ph / 2), (0.08, ywB - ywF + 0.16, ph), R["plinth"], skip=("+x" if sx < 0 else "-x",))
	# oak corner posts, a mid rail, posts beside the door
	for sx in (-1, 1):
		for yy in (ywF, ywB):
			m.box((sx * (hx - 0.06), yy + (0.06 if yy > 0 else -0.06) * 0, (ph + eave) / 2), (0.26, 0.26, eave - ph),
				  R["oak"], bevel=0.03)
	for xx in (da - 0.12, db + 0.12):
		m.box((xx, ywF - 0.06, (ph + eave) / 2 - 0.1), (0.2, 0.12, eave - ph - 0.2), R["oak"], skip=("+y",))
	m.box((0, ywF - 0.05, eave - 0.12), (L, 0.1, 0.2), R["oak"], skip=("+y",))
	# sliding door: iron rail, the closed leaf on the right, the open leaf slid over the wall to the left
	lw = dm - da
	yl = ywF - 0.17
	m.box(((da - lw - 0.1 + db + 0.1) / 2, ywF - 0.2, dh + 0.12), (db - da + lw + 0.2, 0.06, 0.1), R["iron"], skip=("+y",))
	for x0 in (dm, da - lw):
		xbox(m, (x0 + lw / 2, yl + 0.03, dh / 2 + 0.03), (lw - 0.02, 0.06, dh), R["door"])
		for zz in (0.5, dh - 0.4):
			m.box((x0 + lw / 2, yl - 0.006, zz), (lw - 0.1, 0.012, 0.12), R["oak"], skip=("+y",))
		beam(m, (x0 + 0.1, yl - 0.006, 0.55), (x0 + lw - 0.1, yl - 0.006, dh - 0.45), 0.012, 0.12, R["oak"])
	niche(m, da, dm, ywF, 2.6, 0.0, dh, R["dark"], R["dark"], R["floor"])
	m.mound((da + 0.9, ywF + 2.1, 0), 1.1, 0.8, 1.2, R["straw"], 31, rings=3, segs=8, rough=0.25,
			lo_box=(da + 0.05, ywF + 0.4, dm - 0.05, ywF + 2.55))
	# hay gable (wall dormer) breaking the front eave: wall with an open loft door, roof hood with a hoist beam
	zc = eave + tr + kg * wr - 0.05  # top of its ridge
	zgu = lambda x: zc - kg * abs(x - xc) - tr  # its roof underside over the gable wall
	ld = hg["door"]  # [w, z0, z1]
	lx0, lx1 = xc - ld[0] / 2, xc + ld[0] / 2
	# gable wall pieces around the loft door
	xa_, xb_ = xc - wd / 2, xc + wd / 2
	F(m, [(xa_, ywF, eave), (xb_, ywF, eave), (xb_, ywF, ld[1]), (xa_, ywF, ld[1])], W, (0, -1, 0))
	F(m, [(xa_, ywF, ld[1]), (lx0, ywF, ld[1]), (lx0, ywF, zgu(lx0)), (xa_, ywF, zgu(xa_))], W, (0, -1, 0))
	F(m, [(lx1, ywF, ld[1]), (xb_, ywF, ld[1]), (xb_, ywF, zgu(xb_)), (lx1, ywF, zgu(lx1))], W, (0, -1, 0))
	F(m, [(lx0, ywF, ld[2]), (lx1, ywF, ld[2]), (lx1, ywF, zgu(lx1)), (xc, ywF, zgu(xc)), (lx0, ywF, zgu(lx0))], W,
	  (0, -1, 0))
	# side cheeks of the dormer between the eave and its roof (inside the main roof: only the part above it shows)
	def meet(x, z):
		lo, hi = yF, cy
		for _ in range(40):
			mid = (lo + hi) / 2
			lo, hi = (mid, hi) if roof.top(x, mid) < z else (lo, mid)
		return lo

	ymeet = meet(xc, zc) + 0.15
	for sx in (-1, 1):
		x = xc + sx * wd / 2
		F(m, [(x, ywF, eave), (x, ymeet, eave), (x, ymeet, zgu(x)), (x, ywF, zgu(x))], W, (sx, 0, 0))
	niche(m, lx0, lx1, ywF, 1.4, ld[1], ld[2], R["dark"], R["dark"], R["straw"])
	m.mound((xc, ywF + 0.9, ld[1]), 0.65, 0.5, 0.55, R["straw"], 33, rings=3, segs=8, rough=0.3,
			lo_box=(lx0 + 0.03, ywF + 0.2, lx1 - 0.03, ywF + 1.35))
	plank_door(m, P.Wall((xa_, ywF, 0), (0, -1, 0)), xc - xa_, ld[0], (ld[1], ld[2]), S, surf=R["loft_door"],
			   frame=R["oak"], open_frac=1.0)
	# the two loft door leaves swung open outward, square to the wall (inside the hood overhang)
	for x in (lx0 - 0.06, lx1 + 0.06):
		m.box((x, ywF - 0.3, (ld[1] + ld[2]) / 2), (0.04, ld[0] / 2, ld[2] - ld[1] - 0.05), R["loft_door"])
	# its roof: two slopes from the front edge back into the main roof, verge fascia, ridge cap
	AN.mark(m, "roof_front")  # the hay gable's hood falls with the front slope
	yfr = yF + 0.01
	ybk = ymeet
	ztr = lambda x: zc - kg * abs(x - xc)
	for sx in (-1, 1):
		xe = xc + sx * wr
		# where the dormer eave line meets the main roof (valley foot)
		ze = ztr(xe)
		yv = max(meet(xe, ze) + 0.1, yF + 0.2)
		F(m, [(xe, yfr, ze), (xc, yfr, zc), (xc, ybk, zc), (xe, yv, ze)], R["roof"], (0, 0, 1))
		F(m, [(xe, yfr, ze), (xc, yfr, zc), (xc, yfr, zc - tr), (xe, yfr, ze - tr)], R["verge"], (0, -1, 0))
		F(m, [(xe, yfr, ze), (xe, yv, ze), (xe, yv, ze - tr), (xe, yfr, ze - tr)], R["verge"], (sx, 0, 0))
		F(m, [(xe, yfr, ze - tr), (xc, yfr, zc - tr), (xc, ywF, zc - tr), (xe, ywF, ze - tr)], R["verge"], (0, 0, -1))
		F(m, [(xc, yfr, zc + 0.1), (xc + sx * 0.18, yfr, zc - 0.18 * kg), (xc + sx * 0.18, ybk, zc - 0.18 * kg),
			  (xc, ybk, zc + 0.1)], R["ridge"], (sx, 0, 1))
	F(m, [(xc - 0.18, yfr, zc - 0.18 * kg), (xc + 0.18, yfr, zc - 0.18 * kg), (xc, yfr, zc + 0.1)], R["ridge"], (0, -1, 0))
	AN.mark(m, "Body")
	# hoist beam under the hood, pulley block, rope and hook
	zb = ld[2] + 0.28
	beam(m, (xc, ywF + 0.3, zb), (xc, yF + 0.05, zb), 0.2, 0.2, R["oak"])
	m.box((xc, yF + 0.3, zb - 0.22), (0.14, 0.2, 0.24), R["oak"])
	m.box((xc, yF + 0.3, (zb - 0.34 + ld[1] + 0.3) / 2), (0.035, 0.035, zb - 0.34 - ld[1] - 0.3), R["rope"])
	m.box((xc, yF + 0.3, ld[1] + 0.25), (0.08, 0.05, 0.12), R["iron"])
	anim_extras(m, R, hx, ywF, ywB, eave, lambda x, y: roof.top(x, y) - tr - 0.04, cy, 4,
				open_x=[(da - 0.3, dm + 0.3), (lx0 - 0.3, lx1 + 0.3)])
	return {"Body": m}


# ================================================================================================ half-timber barn
def colombage(m, wall, length, z0, z1, R, spacing=0.75, open_=(), braces=(), rail=None, gable=None):
	"""Oak frame on a Wall: sill beam on the plinth, top plate, studs at ~spacing (skipped in the open ranges), an
	optional mid rail and diagonal braces [(s0, s1)]; gable(s) -> stud top for studs above the plate."""
	old = m.push(wall.xf())
	oak = R["oak"]
	pr = 0.07
	m.box((length / 2, -pr / 2, z0 - 0.09), (length, pr, 0.18), oak, skip=("+y",))
	m.box((length / 2, -pr / 2, z1 + 0.1), (length, pr, 0.2), oak, skip=("+y",))
	n = max(1, int(round(length / spacing)))
	for i in range(n + 1):
		s = 0.1 + (length - 0.2) * i / n
		if any(a - 0.05 <= s <= b + 0.05 for a, b in open_):
			continue
		wdt = 0.22 if i in (0, n) else 0.15
		m.box((s, -pr / 2, (z0 + z1) / 2), (wdt, pr, z1 - z0), oak, skip=("+y",))
		if gable:
			zt = gable(s)
			if zt > z1 + 0.35:
				m.box((s, -pr / 2, (z1 + 0.2 + zt) / 2), (wdt, pr, zt - z1 - 0.2), oak, skip=("+y",))
	if rail:
		segs = [(0.0, length)]
		for a, b in open_:
			segs = [q for s0, s1 in segs for q in ((s0, min(s1, a)), (max(s0, b), s1)) if q[1] - q[0] > 0.1]
		for s0, s1 in segs:
			m.box(((s0 + s1) / 2, -pr / 2 - 0.005, rail), (s1 - s0, pr, 0.14), oak, skip=("+y",))
	for s0, s1 in braces:
		a = (s0, -pr / 2 - 0.01, z0 + 0.05)
		b = (s1, -pr / 2 - 0.01, z1 - 0.05)
		ln = math.hypot(s1 - s0, z1 - z0 - 0.1)
		ang = math.degrees(math.atan2(z1 - z0 - 0.1, s1 - s0))
		o2 = m.push(G.translate(G.lerp(a, b, 0.5)) @ G.rotate((0, 1, 0), -ang))
		m.box((0, 0, 0), (ln, pr, 0.15), oak, skip=("+y",))
		m.pop(o2)
	m.pop(old)


class HipHalfRoof:
	"""Roof hipped at -X, half-hipped (jerkinhead) at +X, eave line at the footprint box (X0, Y0)."""

	def __init__(self, X0, Y0, ze, zr, zh, k, ke, tr):
		self.X0, self.Y0, self.ze, self.zr, self.zh, self.k, self.ke, self.tr = X0, Y0, ze, zr, zh, k, ke, tr
		self.xr0 = -X0 + (zr - ze) / ke
		self.xr1 = X0 - (zr - zh) / ke
		self.yh = Y0 - (zh - ze) / k

	def top(self, x, y):
		zs = self.ze + self.k * (self.Y0 - abs(y))
		zh0 = self.ze + self.ke * (x + self.X0)
		zh1 = self.zh + self.ke * (self.X0 - x)
		return min(zs, zh0, zh1, self.zr)

	def build(self, m, roof, fascia, ridge, xw, yw):
		X0, Y0, ze, zr, zh, tr = self.X0, self.Y0, self.ze, self.zr, self.zh, self.tr
		xr0, xr1, yh = self.xr0, self.xr1, self.yh
		for sy in (-1, 1):
			F(m, [(-X0, sy * Y0, ze), (X0, sy * Y0, ze), (X0, sy * yh, zh), (xr1, 0, zr), (xr0, 0, zr)], roof, (0, 0, 1))
		F(m, [(-X0, Y0, ze), (-X0, -Y0, ze), (xr0, 0, zr)], roof, (0, 0, 1))
		F(m, [(X0, -yh, zh), (X0, yh, zh), (xr1, 0, zr)], roof, (0, 0, 1))
		# fascia (thickness) along every outer edge
		edges = [((-X0, -Y0, ze), (X0, -Y0, ze), (0, -1, 0)), ((-X0, Y0, ze), (X0, Y0, ze), (0, 1, 0)),
				 ((-X0, -Y0, ze), (-X0, Y0, ze), (-1, 0, 0)), ((X0, -Y0, ze), (X0, -yh, zh), (1, 0, 0)),
				 ((X0, yh, zh), (X0, Y0, ze), (1, 0, 0)), ((X0, -yh, zh), (X0, yh, zh), (1, 0, 0))]
		dn = (0, 0, -tr)
		for a, b, wv in edges:
			F(m, [a, b, G.add(b, dn), G.add(a, dn)], fascia, wv)
		# soffits on the eave overhangs (sloped, so they stay above the drop threshold) and under the verges
		zi = ze - tr + self.k * (Y0 - yw)
		for sy in (-1, 1):
			F(m, [(-X0, sy * Y0, ze - tr), (xw, sy * Y0, ze - tr), (xw, sy * yw, zi), (-xw, sy * yw, zi)], fascia,
			  (0, 0, -1))
			F(m, [(X0, sy * Y0, ze - tr), (X0, sy * yh, zh - tr), (xw, sy * yh, zh - tr), (xw, sy * Y0, ze - tr)], fascia,
			  (0, 0, -1))
		F(m, [(-X0, -Y0, ze - tr), (-X0, Y0, ze - tr), (-xw, yw, zi), (-xw, -yw, zi)], fascia, (0, 0, -1))
		# ridge and hip caps
		w, h = 0.17, 0.11

		def cap(a, b):
			d = G.norm(G.sub(b, a))
			side = G.norm(G.cross(d, (0, 0, 1)))
			up = (0, 0, h)
			a1, b1 = G.add(a, up), G.add(b, up)
			for sg in (-1, 1):
				o = G.mul(side, sg * w)
				q = [G.add(a, G.add(o, (0, 0, -0.06))), G.add(b, G.add(o, (0, 0, -0.06))), b1, a1]
				F(m, q, ridge, G.add(G.mul(side, sg), (0, 0, 1)))
		cap((xr0, 0, zr), (xr1, 0, zr))
		for sy in (-1, 1):
			cap((xr0, 0, zr), G.lerp((xr0, 0, zr), (-X0, sy * Y0, ze), 0.95))
			cap((xr1, 0, zr), G.lerp((xr1, 0, zr), (X0, sy * yh, zh), 0.8))


def barn_halftimber(spec, p):
	"""Pays d'Auge press-house / cart barn: oak colombage with pale daub on a damp stone plinth, one open cart bay
	(dark interior with a cart and cider barrels), a plank door and a hatch, a steep mossy-tile roof hipped at -X and
	half-hipped (jerkinhead) at +X over a framed gable."""
	R = roles(spec, p)
	S = S_of(R)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	L, D, eave = p["L"], p["D"], p["eave"]
	hx, hy = L / 2, D / 2
	X0, Y0 = fx / 2, fy / 2
	tr = 0.22
	zr = H - 0.12
	k = (zr - eave - tr) / hy
	ze = eave + tr - k * (Y0 - hy)
	roof = HipHalfRoof(X0, Y0, ze, zr, p["zh"], k, p["k_end"], tr)
	AN.mark(m, "roof", ("hip", roof.xr0, roof.xr1, 0.0))
	roof.build(m, R["roof"], R["verge"], R["ridge"], hx, hy)
	AN.mark(m, "Body")
	W = R["wall"]
	bay = p["bay"]  # [x0, x1, h]
	bx0, bx1, bh = bay
	long_wall(m, -hx, hx, -hy, 0.0, eave, W, -1, holes=[(bx0, bx1, 0.0, bh)])
	long_wall(m, -hx, hx, hy, 0.0, eave, W, 1)
	gable_wall(m, -hx, -hy, hy, [(hy, eave), (-hy, eave)], W, -1)
	# +X gable up to the half-hip
	zg = lambda y: roof.top(hx, y) - tr
	yq = roof.Y0 - (roof.top(hx, 0) - ze) / k
	gable_wall(m, hx, -hy, hy, [(hy, eave), (yq, zg(0)), (-yq, zg(0)), (-hy, eave)], W, 1)
	# plinth
	ph = p["plinth_h"]
	for (xa, xb) in ((-hx - 0.05, bx0), (bx1, hx + 0.05)):
		m.box(((xa + xb) / 2, -hy - 0.05, ph / 2), (xb - xa, 0.1, ph), R["plinth"], skip=("+y",))
	m.box((0, hy + 0.05, ph / 2), (L + 0.1, 0.1, ph), R["plinth"], skip=("-y",))
	for sx in (-1, 1):
		m.box((sx * (hx + 0.05), 0, ph / 2), (0.1, D + 0.2, ph), R["plinth"], skip=("+x" if sx < 0 else "-x",))
	w = wall_pos(hx, hy)
	z0, z1 = ph + 0.18, eave - 0.2
	sb0, sb1 = bx0 + hx, bx1 + hx
	colombage(m, w["front"], L, z0, z1, R, spacing=0.62, open_=[(sb0 - 0.05, sb1 + 0.05)], rail=1.75,
			  braces=[(0.3, 1.5), (L - 0.3, L - 1.5)])
	colombage(m, w["back"], L, z0, z1, R, spacing=0.62, rail=1.75, braces=[(0.3, 1.5), (L - 0.3, L - 1.5)])
	colombage(m, w["left"], D, z0, z1, R, spacing=0.62, rail=1.75, braces=[(0.3, 1.5), (D - 0.3, D - 1.5)])
	colombage(m, w["right"], D, z0, z1, R, spacing=0.62, rail=1.75, gable=lambda s: zg(s - hy) - 0.08)
	# bay posts and the lintel beam over the bay; dark interior with a cart and barrels
	for x in (bx0 - 0.13, bx1 + 0.13):
		m.box((x, -hy - 0.02, (z1 + 0.2) / 2), (0.26, 0.16, z1 + 0.2), R["oak"], bevel=0.03)
	for sg in (-1, 1):
		x = bx0 - 0.13 if sg < 0 else bx1 + 0.13
		beam(m, (x, -hy - 0.06, bh - 0.75), (x - sg * 0.7, -hy - 0.06, bh - 0.02), 0.08, 0.14, R["oak"])
	dep = p["bay_depth"]
	niche(m, bx0, bx1, -hy, dep, 0.0, bh, R["interior"], R["interior"], R["floor"])
	# cart: bed with side boards on two spoked-looking wheels, shafts down toward the opening
	cx, cyy = (bx0 + bx1) / 2 + 0.2, -hy + dep * 0.55
	m.box((cx, cyy, 0.95), (1.5, 2.4, 0.12), R["cart"])
	for sx in (-1, 1):
		m.box((cx + sx * 0.72, cyy, 1.2), (0.06, 2.4, 0.4), R["cart"])
		m.cyl((cx + sx * 0.82, cyy + 0.3, 0.62), (cx + sx * 0.94, cyy + 0.3, 0.62), 0.62, 12, R["wheel"],
			  caps=(True, True))
	m.box((cx, cyy + 1.18, 1.2), (1.5, 0.06, 0.4), R["cart"])
	for sx in (-1, 1):
		beam(m, (cx + sx * 0.45, cyy - 1.1, 0.9), (cx + sx * 0.5, -hy + 0.5, 0.08), 0.08, 0.08, R["cart"])
	for (bx, by) in ((bx0 + 0.45, -hy + dep - 0.5), (bx0 + 0.45, -hy + dep - 1.25), (bx1 - 0.4, -hy + dep - 0.45)):
		m.cyl((bx, by, 0.0), (bx, by, 0.95), 0.36, 8, R["barrel"], caps=(False, True))
		for zz in (0.18, 0.77):
			m.cyl((bx, by, zz - 0.03), (bx, by, zz + 0.03), 0.375, 8, R["iron_rust"], caps=(False, False))
	m.box((bx0 + 1.6, -hy + dep - 0.3, 0.4), (0.9, 0.5, 0.8), R["straw"], bevel=0.05)
	# plank door and a hatch
	for d in p.get("doors", []):
		plank_door(m, w["front"], d["x"] + hx, d["w"], d["h"] if isinstance(d["h"], float) else tuple(d["h"]), S,
				   surf=R.get(d.get("surf", "door"), R["door"]), step=R["quoin"] if d.get("step") else None)
	anim_extras(m, R, hx, -hy, hy, eave, lambda x, y: roof.top(x, y) - tr - 0.04, 0.0, 3, xr=(roof.xr0, roof.xr1),
				open_x=[(bx0 - 0.3, bx1 + 0.3)])
	return {"Body": m}


# ================================================================================================ lean-to
def lean_to(spec, p):
	"""Open-front lean-to shed: boarded back and end walls (the +X end half-height), four oak posts and a plate,
	a rusty corrugated-iron mono roof falling to the open front; sacks, a wheelbarrow, a cart wheel, a log stack, a
	ladder and long-handled tools inside."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	hx = fx / 2 - 0.15
	yb = fy / 2 - 0.15
	yp = -fy / 2 + p["post_inset"]
	z_hi, z_lo = H - 0.02, p["z_lo"]
	tr = 0.12
	slope = (z_hi - z_lo) / fy
	ztop = lambda y: z_lo + slope * (y + fy / 2)
	P.mono_roof(m, -fx / 2, fx / 2, -fy / 2, fy / 2, z_lo, z_hi, R["roof"], R["verge"], R["verge"], tr=tr, ov=0.6)
	# lap strips of the corrugated sheets down the slope (sheet joints read from above)
	for x in linspace(-fx / 2, fx / 2, 9)[1:-1]:
		a, b = (x, -fy / 2 + 0.02, z_lo + slope * 0.02), (x, fy / 2 - 0.4, z_hi - slope * 0.4)
		up = (0, 0, 0.035)
		F(m, [G.add((x - 0.05, a[1], a[2]), up), G.add((x + 0.05, a[1], a[2]), up), G.add((x + 0.05, b[1], b[2]), up),
			  G.add((x - 0.05, b[1], b[2]), up)], R["iron_rust"], (0, 0, 1))
		F(m, [(x - 0.05, a[1], a[2] - 0.01), (x - 0.05, b[1], b[2] - 0.01), G.add((x - 0.05, b[1], b[2]), up),
			  G.add((x - 0.05, a[1], a[2]), up)], R["iron_rust"], (-1, 0, 0))
		F(m, [(x + 0.05, a[1], a[2] - 0.01), (x + 0.05, b[1], b[2] - 0.01), G.add((x + 0.05, b[1], b[2]), up),
			  G.add((x + 0.05, a[1], a[2]), up)], R["iron_rust"], (1, 0, 0))
	# back wall outer and inner faces, end walls
	zw = lambda y: ztop(y) - tr - 0.01
	F(m, [(-hx, yb, 0), (hx, yb, 0), (hx, yb, zw(yb)), (-hx, yb, zw(yb))], R["wall"], (0, 1, 0))
	F(m, [(-hx, yb - 0.04, 0), (hx, yb - 0.04, 0), (hx, yb - 0.04, zw(yb)), (-hx, yb - 0.04, zw(yb))], R["wall_in"], (0, -1, 0))
	for sx in (-1, 1):
		y0 = yp + 0.1 if sx < 0 else yb - 1.6
		ztop_end = (lambda y: zw(y)) if sx < 0 else (lambda y: 1.3)
		pts = [(sx * hx, y0, 0), (sx * hx, yb, 0), (sx * hx, yb, ztop_end(yb)), (sx * hx, y0, ztop_end(y0))]
		F(m, pts, R["wall"], (sx, 0, 0))
		F(m, [(x - sx * 0.04, y, z) for x, y, z in pts], R["wall_in"], (-sx, 0, 0))
	# posts and plate
	zp = ztop(yp) - tr
	for x in p["posts_x"]:
		m.box((x, yp, zp / 2), (0.2, 0.2, zp), R["post"], bevel=0.025)
	m.box((0, yp, zp - 0.1), (2 * hx, 0.22, 0.2), R["post"])
	beam(m, (-hx + 0.1, yp + 0.1, zp - 0.7), (-hx + 0.1, yp + 0.8, zp - 0.1), 0.1, 0.12, R["post"])
	# contents: sacks (front left), wheelbarrow, cart wheel against a post, log stack (right end), ladder, tools
	Rr = G.rng(p.get("seed", 71))
	for i, (x, y, z, yaw) in enumerate(((-2.6, -0.6, 0.0, 8), (-2.0, -0.7, 0.0, -10), (-2.3, -0.2, 0.0, 20),
										(-2.35, -0.5, 0.34, 80), (-3.2, 0.3, 0.0, 0), (-3.1, 0.9, 0.0, 30))):
		xbox(m, (x, y, z + 0.17), (0.75, 0.48, 0.34), R["sack"], yaw=yaw, bevel=0.1)
	# wheelbarrow: tray, wheel, handles, legs
	bxc, byc = -0.6, -0.9
	ext(m, [(-0.5, 0.55), (0.5, 0.55), (0.35, 0.28), (-0.4, 0.25)], (bxc - 0.45, byc, 0.0), (1, 0, 0), (0, 0, 1),
		(0, 0.6, 0), R["barrow"], cap0=R["barrow"], cap1=R["barrow"], skip=())
	m.cyl((bxc - 1.05, byc + 0.24, 0.22), (bxc - 1.05, byc + 0.36, 0.22), 0.22, 8, R["iron_rust"], caps=(True, True))
	for dy in (0.04, 0.56):
		beam(m, (bxc - 1.1, byc + dy, 0.24), (bxc + 0.9, byc + dy, 0.62), 0.05, 0.06, R["post"])
		m.box((bxc + 0.45, byc + dy, 0.17), (0.05, 0.05, 0.34), R["post"])
	m.cyl((p["posts_x"][1] + 0.7, yp + 0.2, 0.64), (p["posts_x"][1] + 0.72, yp + 0.3, 0.64), 0.62, 12, R["wheel"],
		  caps=(True, True))
	for kz in range(4):
		for j in range(5 - (kz > 2)):
			m.box((2.75, -0.9 + j * 0.44 + kz * 0.1, 0.19 + kz * 0.36), (1.6, 0.38, 0.36), R["logs"], bevel=0.07)
	# ladder against the back wall, tools leaning on it
	for dx in (-0.25, 0.25):
		beam(m, (0.9 + dx, yb - 0.6, 0.02), (0.9 + dx, yb - 0.12, zw(yb) - 0.2), 0.07, 0.07, R["post"])
	for i in range(6):
		z = 0.35 + i * 0.42
		y = yb - 0.6 + (0.48) * (z / (zw(yb) - 0.2))
		m.box((0.9, y, z), (0.5, 0.04, 0.04), R["post"])
	for x, tilt in ((-1.6, 14), (-1.35, 10), (-1.1, 16)):
		beam(m, (x, yb - 0.55, 0.02), (x + 0.1, yb - 0.08, 1.75), 0.04, 0.04, R["post"])
	m.box((-1.35 + 0.1, yb - 0.5, 0.15), (0.25, 0.03, 0.3), R["iron"])
	m.cyl((-0.3, 1.4, 0), (-0.3, 1.4, 0.9), 0.34, 8, R["barrel"], caps=(False, True))
	return {"Body": m}


# ================================================================================================ outbuilding
def outbuilding(spec, p):
	"""Small limestone bakehouse: steep old-thatch gable roof with thick rolled eaves and verges and a dark ridge roll,
	a sooty brick chimney at the +X end, the bread-oven bulge on the +X gable under a small tiled cap (seen from the
	front and in plan), a plank door and a shuttered hatch on the front, quoins."""
	R = roles(spec, p)
	S = S_of(R)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	L, eave, xc = p["L"], p["eave"], p["x_c"]
	ywF, ywB = p["y_walls"]
	x0w, x1w = xc - L / 2, xc + L / 2
	hx = L / 2
	cy = (ywF + ywB) / 2
	hd = (ywB - ywF) / 2
	yF, yB = -fy / 2, fy / 2
	tr = p["thatch_t"]
	zr = p["ridge_top"]
	k = (zr - eave - tr) / hd
	zF = eave + tr - k * (ywF - yF)
	zB = eave + tr - k * (yB - ywB)
	ov = p.get("ov_x", 0.3)
	roof = SagRoof(x0w - ov, x1w + ov, yF, yB, cy, zr, zF, zB, tr, sag=0.06, nx=4, ywF=ywF, ywB=ywB,
				   lip=p.get("lip", 0.45), lip_drop=p.get("lip_drop", 0.22))
	roof.build(m, R["roof"], R["roof"], R["roof"], ridge=R["ridge"], ridge_w=0.26, ridge_h=0.2, end_walls=(x0w, x1w))
	W = R["wall"]
	long_wall(m, x0w, x1w, ywF, 0.0, eave, W, -1)
	long_wall(m, x0w, x1w, ywB, 0.0, eave, W, 1)
	for x, sg in ((x0w, -1), (x1w, 1)):
		# gable up into the roof (the roof hides the top), so no gap opens under the ridge
		prof = [(ywB, roof.top(x, ywB) - tr + 0.05), (cy, roof.top(x, cy) - 0.08), (ywF, roof.top(x, ywF) - tr + 0.05)]
		gable_wall(m, x, ywF, ywB, prof, W, sg)
	old = m.push(P.place(xc, cy))
	P.quoins(m, L, ywB - ywF, 0.0, eave - 0.05, R["quoin"], course=0.32, long=0.45, short=0.26, proud=0.035)
	m.pop(old)
	w = wall_pos(hx, hd)
	oldc = m.push(G.translate((xc, cy, 0)))
	d = p["door"]
	plank_door(m, w["front"], d["x"] - xc + hx, d["w"], d["h"], S, surf=R["door"], frame=R["quoin"], step=R["mortar"])
	hch = p["hatch"]
	plank_door(m, w["front"], hch["x"] - xc + hx, hch["w"], tuple(hch["z"]), S, surf=R["shutter"], frame=R["quoin"])
	slit(m, w["left"], hd, 1.1, 0.55, S)
	m.pop(oldc)
	# sooty brick chimney through the ridge at the +X end: brick stack, soot-blackened top, mortar cap, one pot
	c = p["chimney"]
	z0 = roof.top(c["x"], cy) - 0.6
	zcap = H - 0.3 - 0.1
	zs = zcap - 0.55
	m.box((c["x"], cy, (z0 + zs) / 2), (c["sx"], c["sy"], zs - z0), R["chimney"], bevel=0.03)
	m.box((c["x"], cy, (zs + zcap) / 2), (c["sx"], c["sy"], zcap - zs), R["chimney_soot"], bevel=0.03)
	m.box((c["x"], cy, zcap + 0.05), (c["sx"] + 0.1, c["sy"] + 0.1, 0.1), R["mortar"], bevel=0.02)
	m.box((c["x"], cy, zcap + 0.25), (0.2, 0.2, 0.3), R["chimney_soot"], bevel=0.015)
	# bread oven: half-octagon bulge on the +X gable, low walls and a sloped cap of tiles
	ovn = p["oven"]
	rx_, ry_, oh = ovn["rx"], ovn["ry"], ovn["h"]
	n = 4
	pts = [(x1w + rx_ * math.sin(math.pi * i / n), cy - ry_ * math.cos(math.pi * i / n)) for i in range(n + 1)]
	for i in range(n):
		a, b = pts[i], pts[i + 1]
		mid = ((a[0] + b[0]) / 2 - x1w, (a[1] + b[1]) / 2 - cy)
		F(m, [(a[0], a[1], 0), (b[0], b[1], 0), (b[0], b[1], oh), (a[0], a[1], oh)], W, (mid[0], mid[1], 0))
	apex = (x1w + 0.02, cy, oh + ovn["cap"])
	for i in range(n):
		a, b = pts[i], pts[i + 1]
		ao = (x1w + (a[0] - x1w) * 1.06, cy + (a[1] - cy) * 1.06, oh - 0.05)
		bo = (x1w + (b[0] - x1w) * 1.06, cy + (b[1] - cy) * 1.06, oh - 0.05)
		F(m, [ao, bo, apex], R["oven_roof"], (0, 0, 1))
		F(m, [ao, bo, (bo[0], bo[1], bo[2] - 0.08), (ao[0], ao[1], ao[2] - 0.08)], R["oven_roof"],
		  ((a[0] + b[0]) / 2 - x1w, (a[1] + b[1]) / 2 - cy, 0))
	return {"Body": m}


def _ruin(fn):
	return lambda spec, p: fn(spec, p, roles(spec, p))


BUILDERS = {
	"barn_stone": barn_stone,
	"barn_stone_broken": _ruin(farm_ruins.barn_stone_broken),
	"barn_timber": barn_timber,
	"barn_timber_broken": _ruin(farm_ruins.barn_timber_broken),
	"barn_halftimber": barn_halftimber,
	"barn_halftimber_broken": _ruin(farm_ruins.barn_halftimber_broken),
	"lean_to": lean_to,
	"outbuilding": outbuilding,
}
