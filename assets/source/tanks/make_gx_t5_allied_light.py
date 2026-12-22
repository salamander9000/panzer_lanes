"""Writes specs/gx_al_light5.json + specs/gx_al_light5_variants.json: the garage-only "designed by the game" Allied light T5
pieces (task garage-t5, group gx_t5_allied_light): hull, turret and light gun (base glb) and the autocannon Gun_gx_ac_al5
(variants glb). Built by build_gx_t5_allied_light.py. All coordinates in metres, Blender axes (x right, y forward, z up).

    python3 assets/source/tanks/make_gx_t5_allied_light.py
"""
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
# swatches re-toned in bake/gx_al_light5.json; the bake keeps dust, mud and edge wear off them (surface.rubber_names)
CAST, DISH, HOLE = "soviet_green", "uk_scc2_light", "uk_scc2_dark"   # turret casting olive | dark olive wheel dish | near-black openings
D = "DESIGNED (garage-only game design, ADR 0017 / 0067 / 0071): "


def R(v, n=4):
	return [round(float(x), n) for x in v]


def save(n, d):
	p = os.path.join(HERE, "specs", n)
	with open(p, "w") as f:
		json.dump(d, f, indent=1)
		f.write("\n")
	print("wrote", p)


def _kw(p, paint, kw):
	if paint:
		p["paint"] = paint
	p.update({k: v for k, v in kw.items() if v is not None})
	return p


def ob(name, c, size, rot=None, paint=None, **kw):
	p = {"name": name, "type": "obox", "c": R(c), "size": R(size)}
	if rot:
		p["rot"] = R(rot, 3)
	return _kw(p, paint, kw)


def cy(name, p0, p1, r, segs=8, paint=None, **kw):
	return _kw({"name": name, "type": "cyl", "p0": R(p0), "p1": R(p1), "r": r, "segs": segs}, paint, kw)


def lathe(name, p0, d, profile, segs=12, **kw):
	return _kw({"name": name, "type": "lathe", "p0": R(p0), "dir": R(d), "segs": segs, "profile": [R(q) for q in profile]}, None, kw)


def tube(name, pts, r, segs=5, paint=None, **kw):
	kw.setdefault("edge_wear", False)
	return _kw({"name": name, "type": "tube", "points": [R(p) for p in pts], "r": r, "segs": segs}, paint, kw)


def plate(name, c, u, v, outline, t, paint=None, **kw):
	kw.setdefault("edge_wear", False)
	return _kw({"name": name, "type": "plate", "c": R(c), "u": R(u), "v": R(v), "outline": [R(q) for q in outline], "t": t}, paint, kw)


def convex(name, pts, paint=None, **kw):
	return _kw({"name": name, "type": "convex", "points": [R(p) for p in pts]}, paint, kw)


def rings(name, rr, paint=None, **kw):
	return _kw({"name": name, "type": "loft_rings", "rings": [[R(p) for p in r] for r in rr]}, paint, kw)


def rr_section(hw, z0, z1, rc, y, xc=0.0, n=3):
	"""rounded-rectangle section (half width, z range, corner radius) at y"""
	out = []
	for sx in (-1, 1):
		for sz, zc in ((-1, z0 + rc), (1, z1 - rc)):
			for k in range(n):
				a = math.radians(90.0 * k / (n - 1))
				out.append(R([xc + sx * (hw - rc + rc * math.cos(a)), y, zc + sz * rc * math.sin(a)]))
	return out


def rr_ring(hw, z0, z1, rc, y, xc=0.0, n=3):
	"""the same section as an ordered ring (for loft_rings)"""
	out = []
	for sx, sz in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
		zc = z1 - rc if sz > 0 else z0 + rc
		ks = range(n) if sx * sz > 0 else range(n - 1, -1, -1)
		for k in ks:
			a = math.radians(90.0 * k / (n - 1))
			out.append(R([xc + sx * (hw - rc + rc * math.cos(a)), y, zc + sz * rc * math.sin(a)]))
	return out


# ================================================================================================ key frame
Z = 1.36                     # deck = turret ring height
RY = -0.56                   # ring centre
DT = -0.50                   # datum of the turret details (T below)
RP = 2.13                    # rear plate at y -RP (photo: the slab side ends ahead of the rear wheel)
GZ = round(Z + 0.39, 4)      # gun axis 1.75
TY = 0.30                    # trunnion
MY = 3.87                    # light gun muzzle (published overall length 6.27 with the 4.8 m hull)
LG = round(MY - RY, 4)
AC_TIP = round(TY + 1.60, 4)
AC = round(AC_TIP - RY, 4)
XS, XD = 1.55, 1.20          # hull side / deck edge (the chamfer between them)
ZF, ZC = 0.97, 1.14          # sponson floor / lower edge of the chamfer
XI, XO = 1.16, 1.575         # track inner / outer edge
GY0 = 1.05                   # glacis top edge
GS = -0.461                  # dz/dy of the glacis (65 deg from the vertical)


def gz(y):
	return Z + (y - GY0) * GS


def gy(z):
	return GY0 + (z - Z) / GS


_g = math.hypot(1.0, GS)
GN = (0.0, -GS / _g, 1.0 / _g)          # glacis normal
GT = (0.0, 1.0 / _g, GS / _g)           # down the glacis (forward)
GROT = math.degrees(math.atan(GS))      # obox rotation about x on the glacis


def G(x, y, h=0.0):
	"""point on the glacis at (x, y), h above it along the normal"""
	return [x, y + GN[1] * h, gz(y) + GN[2] * h]


def gob(name, x, y, size, h=0.0, rz=0.0, paint=None, **kw):
	"""obox lying on the glacis: its bottom h above the plate"""
	return ob(name, G(x, y, size[2] / 2 + h), size, [GROT, 0, rz], paint, **kw)


_c = math.hypot(XS - XD, Z - ZC)
CN = ((Z - ZC) / _c, (XS - XD) / _c)    # chamfer normal (x, z), right side
CROT = math.degrees(math.asin(CN[0]))


def CH(s, y, t, h=0.0):
	"""point on the chamfer: t 0 at the lower (outer) edge .. 1 at the deck edge"""
	return [s * (XS + (XD - XS) * t + CN[0] * h), y, ZC + (Z - ZC) * t + CN[1] * h]


def cob(name, s, y, t, size, h=0.0, paint=None, **kw):
	"""obox on the chamfer; size = (across the chamfer, along y, thickness)"""
	return ob(name, CH(s, y, t, size[2] / 2 + h), size, [0, s * CROT, 0], paint, **kw)


# ================================================================================================ hull
NOSE = [(1.80, gz(1.80) - 0.03), (gy(ZF) + 0.002, ZF - 0.002), (2.16, gz(2.16)), (2.235, 0.795), (2.29, 0.735), (2.32, 0.655), (2.32, 0.57),
		(2.29, 0.49), (2.235, 0.43), (2.16, 0.395), (2.05, 0.385)]
hull = [
	{"name": "lower_hull", "type": "prism_x", "x": [-1.10, 1.10], "bevel": 0.0,
	 "profile_yz": [R(q) for q in NOSE] + [[-1.85, 0.42], [-2.08, 0.56], [-RP, ZF], [-1.9, ZF + 0.03]],
	 "_doc": "lower hull between the tracks with the rounded cast nose (photo: nose x +-1.10, bottom 0.38-0.40, no edge between glacis and nose); raked lower rear (unseen side: designed)"},
	{"name": "upper_hull", "type": "convex", "roof": True, "bevel": 0.012, "mirror_points": True,
	 "points": [R(p) for p in ([0.0, RY, Z], [XD, GY0, Z], [XD, -RP, Z], [XS, gy(ZC), ZC], [XS, gy(ZF), ZF], [XS, -RP, ZC], [XS, -RP, ZF])],
	 "_doc": "very low upper hull over the tracks: slab side x 1.55 z 0.97-1.14, wide chamfer to the deck edge x 1.20 z 1.36, one long shallow glacis (65 deg from the vertical); the diagonal crease where chamfer and glacis meet is the photo's. First point = the deck at the ring"},
	{"name": "front_fender", "type": "strip_x", "thickness": 0.018, "x": [1.105, 1.575], "mirror": True, "bevel": 0.0, "edge_wear": False,
	 "polyline_yz": [[1.74, 1.05], [1.93, 1.0], [2.08, 0.978], [2.20, 0.95], [2.31, 0.90], [2.385, 0.83]],
	 "_doc": "thin front fender curving down over the sprocket (photo)"},
	{"name": "front_fender_web", "type": "prism_x", "x": [1.098, 1.112], "mirror": True, "edge_wear": False,
	 "profile_yz": [[1.80, 1.0], [1.93, 0.995], [2.08, 0.972], [2.20, 0.944], [2.31, 0.892], [2.37, 0.84], [2.30, 0.70], [2.1, 0.8]],
	 "_doc": "inner web that closes the fender against the falling glacis"},
	{"name": "rear_fender", "type": "strip_x", "thickness": 0.018, "x": [1.105, 1.575], "mirror": True, "bevel": 0.0, "edge_wear": False,
	 "polyline_yz": [[-2.05, 1.0], [-2.20, 0.985], [-2.31, 0.94], [-2.395, 0.85]], "_doc": "rear fender lip (photo)"},
	ob("side_lip", [1.557, -0.12, ZF + 0.008], [0.03, 3.98, 0.022], mirror=True, edge_wear=False, _doc="fender lip along the foot of the side"),
	ob("deck_seam", [XD - 0.02, -0.50, Z + 0.003], [0.022, 2.98, 0.012], mirror=True, edge_wear=False, _doc="weld bead along the deck edge"),
]
# glacis: the big access panel with its seam, latches, grab handles, lifting rings, louvred grille, headlights, travel lock
hull += [
	gob("glacis_panel", 0, 1.836, [1.90, 0.68, 0.012], edge_wear=False, _doc="front access panel (the seam line across the nose in the photo); carries the glacis star"),
]
GRX, GRY, GRW, GRL = 0.50, 1.31, 0.62, 0.36
hull += [
	gob("engine_grille", GRX, GRY, [GRW, GRL, 0.024], paint="rubber", edge_wear=False,
		_doc="louvred engine grille on the right of the glacis (0.62 x 0.36 m: a little deeper than the photo so that it reads from the game camera)"),
	gob("engine_grille_frame", GRX, GRY + 0.185, [GRW + 0.07, 0.04, 0.04], edge_wear=False),
	gob("engine_grille_frame", GRX, GRY - 0.185, [GRW + 0.07, 0.04, 0.04], edge_wear=False),
	gob("engine_grille_side", GRX - GRW / 2 - 0.015, GRY, [0.035, GRL + 0.04, 0.04], edge_wear=False),
	gob("engine_grille_side", GRX + GRW / 2 + 0.015, GRY, [0.035, GRL + 0.04, 0.04], edge_wear=False),
	gob("engine_grille_side", GRX, GRY, [0.022, GRL, 0.036], edge_wear=False),
]
for k in range(6):
	hull.append(gob("engine_louvre", GRX, GRY + 0.142 - k * 0.057, [GRW, 0.022, 0.036], paint="olive_drab", edge_wear=False))
for sx, yy in ((0.30, 1.64), (0.74, 1.64), (-0.28, 1.98), (0.30, 2.02), (-0.90, 1.99)):  # panel latches with a cross handle
	hull += [cy("latch", G(sx, yy, -0.015), G(sx, yy, 0.05), 0.026, 6, "olive_drab_dark", edge_wear=False),
			 ob("latch_bar", G(sx, yy, 0.045), [0.12, 0.022, 0.016], [GROT, 0, 12], "olive_drab_dark", edge_wear=False,
				standoff="cross handle on the latch stem")]


def handle(name, x, y, w=0.13, h=0.055, **kw):
	return tube(name, [G(x - w / 2, y, -0.02), G(x - w / 2 + 0.012, y, h), G(x + w / 2 - 0.012, y, h), G(x + w / 2, y, -0.02)], 0.011, 4, **kw)


hull += [handle("grab_handle", 0.96, 1.38), handle("grab_handle", 0.42, 1.84), handle("grab_handle", -0.26, 1.60), handle("grab_handle", -1.04, 1.50),
		 handle("grab_handle", 0.80, 1.98)]
for s in (-1, 1):
	c = G(s * 1.03, 1.79, 0.085)
	hull += [tube("lifting_ring", [[c[0] + s * 0.02 * math.sin(a), c[1] + 0.075 * math.sin(a), c[2] + 0.085 * math.cos(a)] for a in
								   (2 * math.pi * i / 10 for i in range(10))], 0.021, 4, closed=True,
				  _doc="big lifting rings at the glacis corners" if s > 0 else None),
			 gob("lifting_ring_foot", s * 1.03, 1.77, [0.06, 0.13, 0.03], edge_wear=False)]
	# headlight in a double hoop guard
	hx, hy = s * 0.60, 2.03
	b = G(hx, hy)
	hz = b[2] + 0.17
	hull += [
		lathe("headlight", [hx, hy - 0.10, hz], [0, 1, 0], [[0.045, 0.0], [0.080, 0.05], [0.082, 0.12], [0.090, 0.125], [0.090, 0.165], [0.070, 0.160]],
			  11, cap0="base", cap1="glass", paints=["base", "base", "base", "base", "metal_worn"],
			  _doc="headlight on its post (photo: tall hoop guards)" if s > 0 else None),
		ob("headlight_post", [hx, hy, hz - 0.12], [0.07, 0.10, 0.14], edge_wear=False),
	]
	for dy, w in ((0.0, 0.135), (0.13, 0.125)):
		yb = hy + dy
		pts = [G(hx - w, yb, -0.025)]
		pts += [[hx + w * math.cos(a), yb, hz + 0.01 + (w + 0.005) * math.sin(a)] for a in (math.radians(t) for t in (180, 144, 108, 72, 36, 0))]
		pts.append(G(hx + w, yb, -0.025))
		hull.append(tube("headlight_hoop", pts, 0.013, 4, "olive_drab_dark"))
	hull += [tube("headlight_hoop_tie", [[hx + w, hy, hz + 0.01], [hx + w * 0.93, hy + 0.13, hz + 0.01]], 0.011, 3, "olive_drab_dark") for w in (-0.135, 0.135)]
	# tow lugs with shackles low on the nose
	hull += [
		ob("tow_lug", [s * 0.72, 2.30, 0.53], [0.05, 0.10, 0.14], None, _doc="tow lug and shackle low on the cast nose" if s > 0 else None),
		tube("tow_shackle", [[s * 0.72 - 0.05, 2.335, 0.51], [s * 0.72 - 0.05, 2.375, 0.45], [s * 0.72, 2.39, 0.42], [s * 0.72 + 0.05, 2.375, 0.45], [s * 0.72 + 0.05, 2.335, 0.51]], 0.017, 4, "steel_dark"),
		cy("tow_shackle_pin", [s * 0.72 - 0.07, 2.335, 0.51], [s * 0.72 + 0.07, 2.335, 0.51], 0.02, 6, "steel_dark", edge_wear=False),
	]
# gun travel lock, folded back on the glacis (photo: hinged at the glacis foot, shown raised to the barrel)
LX = -0.06
hull += [
	gob("travel_lock_hinge", LX - 0.11, 2.06, [0.045, 0.10, 0.075], edge_wear=False),
	gob("travel_lock_hinge", LX + 0.11, 2.06, [0.045, 0.10, 0.075], edge_wear=False),
	cy("travel_lock_pin", G(LX - 0.15, 2.06, 0.045), G(LX + 0.15, 2.06, 0.045), 0.02, 6, "steel_dark", edge_wear=False),
	tube("travel_lock_arm", [G(LX - 0.075, 2.06, 0.045), G(LX - 0.022, 1.50, 0.05)], 0.024, 6, "olive_drab_dark", _doc="gun travel lock (V arm) folded back on the glacis"),
	tube("travel_lock_arm", [G(LX + 0.075, 2.06, 0.045), G(LX + 0.022, 1.50, 0.05)], 0.024, 6, "olive_drab_dark"),
	tube("travel_lock_claw", [G(LX + 0.085 * math.sin(a), 1.43 - 0.075 * math.cos(a), 0.05) for a in (math.radians(t) for t in (150, 100, 50, 0, -50, -100, -150))],
		 0.02, 5, "olive_drab_dark"),
	gob("travel_lock_rest", LX, 1.505, [0.11, 0.05, 0.066], edge_wear=False),
]
# driver's station left on the glacis break: a low hood with a ring of vision blocks under an overhanging lid (photo)
DX, DY = -0.60, 1.08
hood = [(-0.33, -0.23), (-0.33, 0.07), (-0.18, 0.21), (0.18, 0.21), (0.33, 0.07), (0.33, -0.23)]
hull.append(convex("driver_hood", [[DX + a, DY + b, zz] for a, b in hood for zz in (Z - 0.16, Z + 0.075)], "olive_drab_dark", bevel=0.0, edge_wear=False,
				   _doc="driver's hood on the left: vision blocks all round under a flat lid (photo)"))
for (a0, b0), (a1, b1), n in ((hood[1], hood[2], 1), (hood[2], hood[3], 2), (hood[3], hood[4], 1), (hood[0], hood[1], 1), (hood[4], hood[5], 1)):
	L = math.hypot(a1 - a0, b1 - b0)
	ang = math.degrees(math.atan2(b1 - b0, a1 - a0))
	nx, ny = -(b1 - b0) / L, (a1 - a0) / L
	for k in range(n):
		t = (k + 0.5) / n
		cx, cyy = DX + a0 + (a1 - a0) * t + nx * 0.004, DY + b0 + (b1 - b0) * t + ny * 0.004
		zc = Z + 0.028 if ny < 0.3 else Z + 0.012
		hull.append(ob("driver_vision_block", [cx, cyy, zc], [L / n - 0.05, 0.012, 0.075 if ny > 0.3 else 0.05], [0, 0, ang], "glass", edge_wear=False))
hull += [
	convex("driver_lid", [[DX + a * 1.09, DY + 0.01 + b * 1.09, zz] for a, b in hood for zz in (Z + 0.075, Z + 0.10)], bevel=0.008, edge_wear=False),
	lathe("driver_lid_dish", [DX, DY + 0.0, Z + 0.10], [0, 0, 1], [[0.22, 0.0], [0.215, 0.018], [0.0, 0.03]], 14, edge_wear=False),
	tube("driver_lid_handle", [[DX - 0.06, DY - 0.15, Z + 0.10], [DX - 0.05, DY - 0.15, Z + 0.15], [DX + 0.05, DY - 0.15, Z + 0.15], [DX + 0.06, DY - 0.15, Z + 0.10]], 0.011, 4, "olive_drab_dark"),
	ob("driver_lid_hinge", [DX + 0.36, DY - 0.05, Z + 0.06], [0.07, 0.14, 0.10], edge_wear=False),
]
# deck round the turret
hull += [
	cy("turret_race", [0, RY, Z - 0.02], [0, RY, Z + 0.008], 0.90, 24, "olive_drab_dark", edge_wear=False, _doc="turret race plate on the deck"),
	lathe("fuel_cap", [1.03, 0.62, Z], [0, 0, 1], [[0.075, -0.010], [0.075, 0.025], [0.0, 0.032]], 8, edge_wear=False),
	ob("deck_hatch", [-1.03, 0.68, Z + 0.006], [0.26, 0.34, 0.016], edge_wear=False),
	ob("deck_hatch_latch", [-1.03, 0.81, Z + 0.02], [0.08, 0.025, 0.018], paint="olive_drab_dark", edge_wear=False),
	ob("rear_deck_panel", [0, -1.85, Z + 0.004], [1.24, 0.30, 0.012], edge_wear=False, _doc=D + "crew-roof plate behind the turret"),
	ob("rear_deck_hinge", [0.42, -2.023, Z + 0.0148], [0.16, 0.04, 0.03], paint="olive_drab_dark", mirror=True, edge_wear=False),
	ob("rear_ventilator", [0.88, -1.87, Z + 0.02], [0.26, 0.30, 0.05], edge_wear=False),
	ob("rear_ventilator_slot", [0.88, -1.79, Z + 0.046], [0.20, 0.028, 0.012], paint="grille", edge_wear=False, repeat={"count": 4, "step": [0, -0.055, 0]}),
	cy("rear_tow_reel", [-1.035, -1.80, Z + 0.055], [-0.725, -1.80, Z + 0.055], 0.075, 10, "olive_drab_dark", edge_wear=False),
	tube("deck_lifting_ring", [[1.12, -1.62 + 0.05 * math.cos(a), Z + 0.05 * math.sin(a)] for a in (math.radians(q) for q in (-24, 35, 90, 145, 204))], 0.016, 4, mirror=True),
	ob("rear_reel_cheek", [-1.03, -1.80, Z + 0.0598], [0.025, 0.19, 0.12], standoff="reel cheek: a plate standing on its lower edge on the deck, carrying the reel", edge_wear=False, repeat={"count": 2, "step": [0.30, 0, 0]}),
]
# the thin rod on the right chamfer and the dark slots at the deck edge (photo); pioneer tools and tow cable on the left chamfer
hull += [
	ob("deck_slot", [1.115, 0.12, Z + 0.0035], [0.05, 0.30, 0.009], paint=HOLE, edge_wear=False, repeat={"count": 3, "step": [0, -0.36, 0]}, _doc="low slotted strip at the deck edge beside the turret (photo)"),
	tube("fender_rod", [CH(1, 0.95, 0.17, 0.02), CH(1, -0.55, 0.17, 0.02)], 0.017, 6, "steel_dark", _doc="long rod clipped to the right chamfer (photo)"),
	cob("fender_rod_clip", 1, 0.80, 0.17, [0.06, 0.04, 0.042], edge_wear=False, repeat={"count": 3, "step": [0, -0.6, 0]}),
	tube("tow_cable", [CH(-1, 0.98, 0.80, 0.02), CH(-1, 0.5, 0.86, 0.02), CH(-1, -0.4, 0.84, 0.02), CH(-1, -1.1, 0.86, 0.02), CH(-1, -1.22, 0.70, 0.02), CH(-1, -1.1, 0.56, 0.02),
						CH(-1, -0.3, 0.58, 0.02), CH(-1, 0.45, 0.56, 0.02)], 0.018, 5, "steel_dark", _doc="tow cable looped on the left chamfer"),
	cob("tow_cable_clip", -1, 0.35, 0.71, [0.18, 0.04, 0.045], edge_wear=False, repeat={"count": 3, "step": [0, -0.65, 0]}),
	cob("tow_cable_eye", -1, 1.03, 0.80, [0.07, 0.13, 0.035], paint="steel_dark", edge_wear=False),
	tube("shovel_handle", [CH(-1, 0.90, 0.22, 0.02), CH(-1, 0.04, 0.22, 0.014)], 0.018, 6, "wood_dark"),
	cob("shovel_blade", -1, -0.02, 0.22, [0.16, 0.26, 0.018], paint="steel_dark", edge_wear=False),
	tube("axe_handle", [CH(-1, -0.345, 0.22, 0.015), CH(-1, -0.98, 0.22, 0.015)], 0.017, 6, "wood_dark"),
	cob("axe_head", -1, -0.33, 0.22, [0.17, 0.075, 0.03], paint="steel_dark", edge_wear=False),
	cob("tool_clip", -1, 0.62, 0.22, [0.07, 0.04, 0.042], edge_wear=False, repeat={"count": 3, "step": [0, -0.62, 0]}),
	ob("side_step", [XS + 0.004, 0.30, 1.055], [0.012, 0.30, 0.08], mirror=True, paint="olive_drab_dark", edge_wear=False, _doc="recessed panel mark on the side (photo)"),
]
# rear: two crew doors (unseen side, designed after the text description), lights, tow points
for s in (-1, 1):
	hull += [
		ob("rear_door", [s * 0.40, -RP - 0.0151, 1.115], [0.74, 0.03, 0.27], bevel=0.012, _doc=D + "upper halves of the two rear crew doors" if s > 0 else None),
		ob("rear_door_hinge", [s * 0.805, -RP - 0.0176, 1.20], [0.06, 0.035, 0.05], paint="olive_drab_dark", edge_wear=False, repeat={"count": 2, "step": [0, 0, -0.14]}),
		ob("rear_door_handle", [s * 0.12, -RP - 0.0452, 1.115], [0.03, 0.03, 0.13], paint="olive_drab_dark", edge_wear=False),
		lathe("tail_light", [s * 1.32, -RP, 1.055], [0, -1, 0], [[0.05, 0.0], [0.05, 0.04], [0.04, 0.05]], 8, cap1="marking_red", edge_wear=False),
		ob("tail_light_guard", [s * 1.32, -RP - 0.025, 1.125], [0.15, 0.06, 0.014], paint="olive_drab_dark", edge_wear=False),
		ob("rear_tow_lug", [s * 0.80, -RP, 0.68], [0.05, 0.14, 0.16], [-16, 0, 0], edge_wear=False),
		tube("rear_shackle", [[s * 0.80 - 0.05, -RP - 0.04, 0.66], [s * 0.80 - 0.05, -RP - 0.09, 0.61], [s * 0.80, -RP - 0.105, 0.58], [s * 0.80 + 0.05, -RP - 0.09, 0.61], [s * 0.80 + 0.05, -RP - 0.04, 0.66]], 0.016, 4, "steel_dark"),
		cy("rear_shackle_pin", [s * 0.80 - 0.07, -RP - 0.04, 0.66], [s * 0.80 + 0.07, -RP - 0.04, 0.66], 0.02, 5, "steel_dark", edge_wear=False),
	]
hull += [
	ob("rear_lower_door", [0, -RP + 0.022, 0.82], [1.36, 0.05, 0.25], [7.0, 0, 0], bevel=0.01, _doc=D + "lower door sill plate"),
	ob("rear_pintle", [0, -RP - 0.01, 0.63], [0.22, 0.12, 0.13], edge_wear=False),
	ob("rear_step", [0.45, -RP + 0.012, 0.70], [0.24, 0.07, 0.03], paint="olive_drab_dark", mirror=True, edge_wear=False),
]

# ================================================================================================ turret (hull frame)


def T(x, dy, dz):
	"""turret detail: dy from the datum DT"""
	return R([x, DT + dy, Z + dz])


def TR(x, dy, dz):
	"""cast saucer: dy from the ring centre"""
	return R([x, RY + dy, Z + dz])


# the cast saucer: base ring, flared undercut skirt lip, belt, seam; the front runs out into a broad sloped apron
LEV = [  # dz, rear radius, front corners A (nose edge), B (cheek), C (side, where the skirt starts)
	(0.018, 0.80, (0.44, 1.232), (0.872, 0.788), (0.955, 0.16)),
	(0.064, 0.812, (0.44, 1.229), (0.870, 0.786), (0.955, 0.16)),
	(0.225, 1.115, (0.36, 0.84), (0.82, 0.58), (1.05, 0.12)),
	(0.255, 1.125, None, None, None),
	(0.375, 1.03, (0.32, 0.60), (0.73, 0.47), (1.0, 0.08)),
]
NR = 9


def lerp(a, b, t):
	return tuple(p + (q - p) * t for p, q in zip(a, b))


for i, l in enumerate(LEV):
	if l[2] is None:
		lo = LEV[i - 1]
		hi = LEV[i + 1]
		t = (l[0] - lo[0]) / (hi[0] - lo[0])
		LEV[i] = (l[0], l[1], lerp(lo[2], hi[2], t), lerp(lo[3], hi[3], t), lerp(lo[4], hi[4], t))


def cut(p, q, r_, c):
	"""corner q of p-q-r_ cut c before and after it (a cast corner instead of a fold: no edge-wear line in the bake)"""
	out = []
	for o in (p, r_):
		d = math.dist(o, q)
		out.append((q[0] + (o[0] - q[0]) * c / d, q[1] + (o[1] - q[1]) * c / d))
	return out


def outline(A_, B_, C_, r, dz, inset=0.0):
	"""closed plan outline of the cast body at height dz: nose edge, cheek, side, then round the rear at radius r"""
	A_, B_, C_ = ((q[0] - inset, q[1] - inset) for q in (A_, B_, C_))
	half = [(0.0, A_[1])] + cut((0.0, A_[1]), A_, B_, 0.07) + cut(A_, B_, C_, 0.10) + [C_]
	a0, rc = math.atan2(C_[0], C_[1]), math.hypot(*C_)
	for j in range(1, NR + 1):
		a = a0 + (math.pi - a0) * j / NR
		t = min(j / 3.0, 1.0)
		t = t * t * (3 - 2 * t)
		rr = rc + (r - rc) * t
		half.append((rr * math.sin(a), rr * math.cos(a)))
	return [TR(x, y, dz) for x, y in half] + [TR(-x, y, dz) for x, y in half[-2:0:-1]]


shell = [outline(A_, B_, C_, r, dz) for dz, r, A_, B_, C_ in LEV]
tur = [
	{"name": "shell", "type": "loft_rings", "cap0": False, "paint": CAST, "edge_wear": False, "rings": shell, "points": [TR(0, 0, 0), TR(0, 0, 0.72)],
	 "_doc": "small cast turret body: narrow ring, flared undercut skirt (lip dz 0.24, r 1.07) at the sides and rear, belt and seam above it, running forward into a broad shallow apron that ends in a near-vertical 4.6 cm lip over a dark joint (photo); flat ledge at dz 0.375 for the domes. `points` only feeds the turret_height CHECK"},
	rings("base_joint", [outline(*LEV[0][2:], 0.835, -0.012, 0.022), outline(*LEV[0][2:], 0.835, 0.030, 0.022)], HOLE, cap0=False, cap1=False, edge_wear=False,
		  _doc="dark joint all round between the casting and the deck (photo)"),
	{"name": "belt_seam", "type": "tube", "closed": True, "segs": 4, "r": 0.013, "edge_wear": False, "paint": CAST,
	 "points": [R([p[0] * 0.995, RY + (p[1] - RY) * 0.995, p[2] + 0.001]) for p in shell[-1][2:-1]], "_doc": "thin raised rim along the ledge under the domes (photo)"},
]
tur[-1]["closed"] = False
for q_, sg in ((tur[-1]["points"][0], 1), (tur[-1]["points"][-1], -1)):   # both rim ends run into the sight hoods
	q_[0] = round(q_[0] + sg * 0.035, 4)
# oval port plates on the belt
for s in (-1, 1):
	for deg in (103, 131, 158):
		a = math.radians(deg)
		rb = 1.079
		n = (s * math.sin(a) * 0.77, math.cos(a) * 0.77, 0.64)
		u = (s * -math.cos(a) * -1, -math.sin(a) * 1, 0.0) if s < 0 else (math.cos(a), -math.sin(a), 0.0)
		u = (math.cos(a) * s, -math.sin(a), 0.0)
		v = (n[1] * u[2] - n[2] * u[1], n[2] * u[0] - n[0] * u[2], n[0] * u[1] - n[1] * u[0])
		if v[2] < 0:
			u = tuple(-q for q in u)
			v = tuple(-q for q in v)
		c = TR(s * rb * math.sin(a), rb * math.cos(a), 0.31)
		oval = [[0.075 * (1 if q < 90.005 else -1) + 0.045 * math.cos(math.radians(q)), 0.045 * math.sin(math.radians(q))] for q in (-90, -30, 30, 90, 90.01, 150, 210, 270)]
		tur.append(plate("port_plate", c, u, v, oval, 0.016, **{"in": 0.03}, _doc="oval bolted port plates on the belt (photo)" if (s > 0 and deg == 103) else None))
		tur.append(plate("port_plate_lid", c, u, v, [[p * 0.72, q * 0.62] for p, q in oval], 0.021, "olive_drab_dark", **{"in": 0.0}))

# two tall cast domes (cupolas), flat towards the cleft
DXC, DYC = 0.585, -0.13
CLEFT = 0.275
NS = 18
for s in (-1, 1):
	rr = []
	for dz, k in ((0.35, 1.0), (0.425, 0.965), (0.55, 0.79), (0.66, 0.57), (0.725, 0.35)):
		ring = []
		for i in range(NS):
			a = 2 * math.pi * (i + 0.5) / NS
			x = DXC + 0.405 * k * math.cos(a)
			sy = math.sin(a)
			y = DYC + (0.43 if sy > 0 else 0.63) * k * sy
			ring.append(T(s * max(x, CLEFT), y, dz))
		rr.append(ring)
	tur.append(rings("dome", rr, cap0=False, edge_wear=False, _doc="tall cast cupola dome each side of the cleft (photo: right commander, left gunner)" if s > 0 else None))
	tur += [
		lathe("cupola_ring", T(s * 0.60, -0.30, 0.655), [0, 0, 1], [[0.225, -0.07], [0.225, 0.05], [0.19, 0.065]], 14, cap1="olive_drab_dark", edge_wear=False),
		lathe("cupola_hatch", T(s * 0.60, -0.30, 0.72), [0, 0, 1], [[0.19, 0.0], [0.185, 0.022], [0.12, 0.04]], 14, cap1="base", edge_wear=False, _doc="hatch lid" if s > 0 else None),
		ob("cupola_hatch_hinge", T(s * 0.60, -0.49, 0.69), [0.18, 0.09, 0.09], paint="olive_drab_dark", edge_wear=False),
		tube("cupola_hatch_handle", [T(s * 0.60 - 0.05, -0.33, 0.742), T(s * 0.60 - 0.04, -0.33, 0.80), T(s * 0.60 + 0.04, -0.33, 0.80), T(s * 0.60 + 0.05, -0.33, 0.742)], 0.010, 4, "olive_drab_dark"),
	]
	# machine-gun pod: a bulging cast jaw box in front of the dome
	k = 1.0 if s > 0 else 0.90
	px = s * 0.625
	zc = 0.60
	tur += [
		convex("mg_pod", rr_section(0.20 * k, zc - 0.155 * k, zc + 0.15 * k, 0.07, DT + 0.04, n=4) + rr_section(0.215 * k, zc - 0.17 * k, zc + 0.145 * k, 0.08, DT + 0.32, n=4)
			   + rr_section(0.185 * k, zc - 0.13 * k, zc + 0.095 * k, 0.07, DT + 0.46, n=4) + rr_section(0.11 * k, zc - 0.07 * k, zc + 0.05 * k, 0.045, DT + 0.525, n=4), bevel=0.0, edge_wear=False,
			   _doc="rounded cast MG housing bulging out of the dome front (photo)" if s > 0 else None),
		convex("mg_pod_canvas", rr_section(0.222 * k, zc - 0.10, zc + 0.165 * k, 0.07, DT + 0.02) + rr_section(0.226 * k, zc - 0.08, zc + 0.158 * k, 0.07, DT + 0.19), "british_green", edge_wear=False,
			   _doc="canvas dust cover where the housing meets the dome (photo)" if s > 0 else None),
		ob("mg_pod_neck", T(px - s * 0.02, 0.16, 0.40), [0.24, 0.30, 0.14], paint="olive_drab_dark", edge_wear=False),
	]
	for q in tur[-3:-1]:
		q["points"] = [R([p[0] + px, p[1], p[2] + Z]) for p in q["points"]]
	# sight hood: a box with a deep window right beside the gun, on both cheeks (photo right, photo left)
	hx = s * 0.52
	tur += [
		convex("sight_hood", [T(hx + a, d, zz) for a in (-0.135, 0.135) for d, zz in ((0.765, 0.17), (0.745, 0.455), (0.34, 0.50), (0.34, 0.30))], bevel=0.016,
			   _doc="boxy sight hood on each cheek beside the gun (photo)" if s > 0 else None),
		ob("sight_window", T(hx, 0.7555, 0.335), [0.20, 0.012, 0.175], [4.0, 0, 0], "glass", edge_wear=False),
		ob("sight_window_brow", T(hx, 0.764, 0.438), [0.25, 0.045, 0.022], [4.0, 0, 0], edge_wear=False),
	]
	# periscope heads: the highest points
	tur += [
		convex("periscope_base", [T(s * 0.63 + a, -0.055 + b, zz) for zz, k in ((0.60, 1.0), (0.775, 1.0)) for a in (-0.155, 0.155) for b in (-0.095, 0.095)], edge_wear=False),
		ob("periscope_head", T(s * 0.63, -0.055, 0.8374), [0.29, 0.17, 0.125], bevel=0.014, _doc="tall boxy periscope head (top 2.26)" if s > 0 else None),
		ob("periscope_window", T(s * 0.63, 0.0349, 0.822), [0.235, 0.010, 0.075], paint="glass", edge_wear=False),
		ob("periscope_brow", T(s * 0.63, 0.0449, 0.873), [0.255, 0.03, 0.016], edge_wear=False),
	]
tur += [
	ob("cleft_periscope", T(0.345, 0.33, 0.5725), [0.125, 0.17, 0.435], bevel=0.012, standoff="column with its foot sunk 2 cm into the turret roof, standing free beside the MG pod", _doc="second periscope column on the cleft edge of the right dome (photo)"),
	ob("cleft_periscope_window", T(0.345, 0.418, 0.735), [0.09, 0.010, 0.07], paint="glass", edge_wear=False),
	lathe("spot_dome", T(-0.36, 0.14, 0.60), [0, 0, 1], [[0.075, 0.0], [0.075, 0.07], [0.055, 0.115], [0.0, 0.135]], 10, edge_wear=False, _doc="small round head on the left cleft edge (photo)"),
]
# machine guns
MR = T(0.645, 0.47, 0.645)
el = math.radians(16)


def along(p, a, d):
	return [p[0], p[1] + math.cos(a) * d, p[2] + math.sin(a) * d]


tur += [
	lathe("mg50_jacket", along(MR, el, -0.02), [0, math.cos(el), math.sin(el)], [[0.062, 0.0], [0.062, 0.06], [0.046, 0.07], [0.046, 0.30], [0.038, 0.31]], 8, paints="steel_dark", cap0="steel_dark", cap1="steel_dark", edge_wear=False,
		  _doc="heavy MG of the right cupola, raised as in the photo (clears wide mantlets)"),
	cy("mg50_barrel", along(MR, el, 0.27), along(MR, el, 0.92), 0.028, 7, "steel_dark", edge_wear=False),
	cy("mg50_muzzle", along(MR, el, 0.90), along(MR, el, 0.97), 0.036, 7, "steel_dark", edge_wear=False),
	cy("mg50_ring", along(MR, el, 0.10), along(MR, el, 0.125), 0.056, 8, "olive_drab_dark", edge_wear=False, repeat={"count": 2, "step": R([0, 0.085 * math.cos(el), 0.075 * math.sin(el)])}),
]
ML = T(-0.645, 0.47, 0.625)
e2 = math.radians(7)
tur += [
	cy("mg30_jacket", along(ML, e2, -0.02), along(ML, e2, 0.46), 0.033, 7, "steel_dark", edge_wear=False, _doc="light MG of the left cupola (photo)"),
	cy("mg30_barrel", along(ML, e2, 0.43), along(ML, e2, 0.60), 0.019, 6, "steel_dark", edge_wear=False),
]
# the gun cradle sunk in the cleft, under its canvas (belongs to the turret: it carries every gun's mantlet)
cr = [(0.82, 0.235, 0.17, 0.615, 0.09), (0.60, 0.255, 0.15, 0.655, 0.10), (0.25, 0.275, 0.20, 0.665, 0.10), (-0.20, 0.27, 0.25, 0.635, 0.09), (-0.50, 0.24, 0.30, 0.55, 0.08)]
crr = [rr_ring(hw, Z + z0, Z + z1, rc, DT + dy, n=4) for dy, hw, z0, z1, rc in cr]
tur += [
	rings("gun_cradle", crr, "british_green", edge_wear=False, _doc="gun cradle in the cleft between the domes under its canvas cover (photo); its front face is the seat of every mantlet"),
]
for dy, hw, z1, sag in ((0.68, 0.262, 0.648, 0.03), (0.42, 0.278, 0.672, -0.03), (0.02, 0.282, 0.658, 0.03)):
	tur.append(tube("canvas_rope", [T(-hw + 0.03, dy - sag, 0.42), T(-hw * 0.93, dy, z1 - 0.055), T(-hw * 0.62, dy + sag, z1), T(hw * 0.62, dy - sag, z1), T(hw * 0.93, dy, z1 - 0.055), T(hw - 0.03, dy + sag, 0.42)], 0.011, 4, "olive_drab_dark"))
# canvas-lined trough with its frame rails on the apron below the gun
fa, fb = LEV[1], LEV[2]


def AP(x, dy, h=0.0):
	"""point on the apron slope (between the base edge and the lip level)"""
	t = (fa[2][1] - dy) / (fa[2][1] - fb[2][1])
	u, w = fa[2][1] - fb[2][1], fb[0] - fa[0]
	n = math.hypot(u, w)
	return TR(x, dy + h * w / n, fa[0] + w * t + h * u / n)


av = [b - a for a, b in zip(AP(0, 1.19), AP(0, 0.86))]
tur += [
	plate("trough_canvas", AP(0, 1.02), [-1, 0, 0], av, [[-0.10, -0.17], [0.10, -0.17], [0.205, 0.19], [-0.205, 0.19]], 0.012, "british_green", _doc="canvas-lined trough on the apron under the gun (photo)"),
	tube("trough_rail", [AP(-0.22, 0.855, 0.008), AP(-0.115, 1.185, 0.008), AP(0.115, 1.185, 0.008), AP(0.22, 0.855, 0.008)], 0.016, 5),
]
for s in (-1, 1):
	c = AP(s * 0.36, 0.99, 0.0)
	tur.append(tube("turret_lifting_eye", [[c[0], c[1] + 0.055 * math.sin(a), c[2] + 0.004 + 0.075 * math.cos(a)] for a in (math.radians(q) for q in (-128, -70, -25, 25, 70, 128))], 0.017, 5,
					_doc="lifting eyes on the apron (photo)" if s > 0 else None))
# rear of the cleft: bridge, ejection hatch, stowage bin, aerials
tur += [
	convex("rear_bridge", [T(sx * x, dy, dz) for sx in (-1, 1) for x, dy, dz in ((0.30, -0.35, 0.36), (0.30, -0.35, 0.56), (0.30, -0.70, 0.52), (0.28, -0.90, 0.36))], bevel=0.014, _doc=D + "cast bridge between the domes behind the cradle"),
	ob("ejection_hatch", T(0, -0.8073, 0.4431), [0.30, 0.033, 0.15], [-51.3, 0, 0], "olive_drab_dark", edge_wear=False, _doc="case ejection hatch on the bridge's rear slope"),
	ob("rear_bin", T(-0.405, -0.780, 0.4476), [0.34, 0.16, 0.145], [0, 0, -29.5], _doc="stowage bin on the turret rear (photo: boxes behind the right dome)"),
	ob("rear_bin", T(0.405, -0.780, 0.4476), [0.34, 0.16, 0.145], [0, 0, 29.5]),
	ob("rear_bin_lid", T(-0.405, -0.780, 0.5271), [0.342, 0.162, 0.014], [0, 0, -29.5], paint="olive_drab_dark", edge_wear=False),
	ob("rear_bin_lid", T(0.405, -0.780, 0.5271), [0.342, 0.162, 0.014], [0, 0, 29.5], paint="olive_drab_dark", edge_wear=False),
]
for s, h in ((1, 1.35), (-1, 1.05)):
	b = T(s * 0.16, -0.945, 0.355)
	tur += [cy("aerial_base", b, [b[0], b[1], b[2] + 0.15], 0.035, 8, "olive_drab_dark", edge_wear=False),
			cy("aerial", [b[0], b[1], b[2] + 0.13], [b[0], b[1] - 0.07, b[2] + h], 0.007, 4, "steel_dark", edge_wear=False)]

# ================================================================================================ light gun
def gsec(dy, hw, hz, rc, dzc=0.0):
	return rr_ring(hw, GZ + dzc - hz, GZ + dzc + hz, rc, TY + dy, n=4)


SL0 = TY + 0.33          # ribbed cradle sleeve (photo y 0.62 .. 1.15)
gun_parts = [
	rings("inner_neck", [gsec(-0.135, 0.22, 0.195, 0.07), gsec(-0.05, 0.24, 0.213, 0.07)], "olive_drab_dark", edge_wear=False, cap1=False,
		  _doc=D + "inner neck behind the mantlet: closes the wedge between a leaning turret front and the mantlet on older turrets"),
	rings("canvas_mantlet", [gsec(-0.09, 0.27, 0.225, 0.09), gsec(0.03, 0.30, 0.245, 0.11), gsec(0.10, 0.285, 0.235, 0.11, 0.005), gsec(0.17, 0.262, 0.222, 0.12), gsec(0.23, 0.215, 0.195, 0.13), gsec(0.32, 0.168, 0.165, 0.13), gsec(0.36, 0.150, 0.150, 0.13)],
		  "british_green", edge_wear=False, _doc="canvas-covered mantlet: tapers from the cradle to the ribbed sleeve (photo)"),
	tube("canvas_mantlet_rope", [[0.302 * math.copysign(abs(math.cos(a)) ** 0.55, math.cos(a)), TY + 0.055, GZ + 0.247 * math.copysign(abs(math.sin(a)) ** 0.55, math.sin(a))] for a in (2 * math.pi * i / 16 for i in range(16))], 0.012, 3, "olive_drab_dark", closed=True),
	tube("canvas_mantlet_rope", [[0.178 * math.cos(a), TY + 0.315, GZ + 0.174 * math.sin(a)] for a in (2 * math.pi * i / 12 for i in range(12))], 0.011, 3, "olive_drab_dark", closed=True),
	lathe("cradle_sleeve", [0, SL0, GZ], [0, 1, 0], [[0.128, 0.0], [0.128, 0.50], [0.112, 0.515]], 16, paints="base", cap1="olive_drab_dark", edge_wear=False, _doc="ribbed recoil cradle (photo)"),
]
for y0, w, r in ((0.04, 0.035, 0.152), (0.155, 0.024, 0.147), (0.275, 0.024, 0.147), (0.395, 0.080, 0.150)):
	prof = [[0.126, 0.0], [r, 0.004], [r, w - 0.004], [0.126, w]] if w > 0.03 else [[0.126, 0.0], [r, w / 2], [0.126, w]]
	gun_parts.append(lathe("cradle_rib", [0, SL0 + y0, GZ], [0, 1, 0], prof, 14, paints="olive_drab_dark" if w < 0.03 else "base", edge_wear=False))
gun_parts += [
	ob("cradle_buffer", [0.0, SL0 + 0.24, GZ - 0.135], [0.10, 0.40, 0.09], bevel=0.012, edge_wear=False),
	ob("cradle_clamp", [0.158, SL0 + 0.435, GZ + 0.0], [0.04, 0.066, 0.075], paint="olive_drab_dark", bevel=0.008, edge_wear=False),
	lathe("evacuator_band", [0, 3.495, GZ], [0, 1, 0], [[0.109, 0.0], [0.119, 0.004], [0.119, 0.03], [0.109, 0.034]], 14, paints="olive_drab_dark", edge_wear=False),
]
BR = 0.083
gun_parts.append(lathe("bore", [0, MY - 0.0185, GZ], [0, 1, 0], [[0.054, 0.0], [0.052, 0.002]], 10, paints=HOLE, cap1=HOLE, edge_wear=False, _doc="bottom of the sunk bore, near-black"))
for s in (-1, 1):   # big round side openings of the brake, flush patches on the tube's facets
	gun_parts.append({"name": "brake_opening", "type": "ports", "c": R([0, 0, GZ]), "R": BR, "segs": 14, "side": s, "y": [3.652, 3.772], "rad": 0.056, "lift": 0.0015, "cols": 8, "paint": HOLE, "edge_wear": False,
					  "_doc": "two big round side openings of the muzzle brake (photo)"})
gun = {
	"_doc": D + "light gun T5: long slim barrel with a bore-evacuator drum well forward and a brake with round side openings, in a ribbed recoil cradle and a canvas-covered mantlet (photo). Ring -> muzzle 4.37 (T4 3.80). Tube radius 0.088 -> 0.068 (a little over the photo, so that the muzzle half holds 2 px at the game camera). Cosmetic outer shape only.",
	"segs": 14, "trunnion_y": TY,
	"profile": [[TY + 0.80, 0.094], [3.24, 0.071], [3.255, 0.100], [3.275, 0.110], [3.535, 0.110], [3.555, 0.100], [3.565, 0.074], [3.578, 0.074], [3.585, BR], [3.832, BR], [3.838, BR + 0.010], [MY, BR + 0.010], [MY, 0.056], [MY - 0.018, 0.054]],
	"paints": ["base"] * 12 + [HOLE],
	"parts": gun_parts,
}

# ================================================================================================ running gear
rg = {
	"hull_x": 1.10,
	"track": {"x": [XI, XO], "thickness": 0.055, "link_pitch": 0.172, "points": "links", "sag": 0.012, "faces": [0, 1, 2],
			  "_doc": "0.415 m track, exposed all round, no skirts; tapered guide teeth on the inside of the belt (photo)",
			  "grouser": {"len": 0.10, "h": [0.016, 0.013], "inset": 0.02, "skip_inner_cap": True},
			  "teeth": {"x": 1.37, "w": 0.06, "len": 0.075, "h": 0.095, "min_nz": 0.55},
			  "end_connector": {"len": 0.055, "w": 0.035, "out": 0.003, "below": 0.0, "above": 0.014, "seat": 0.002, "gap": 0.004}},
	"road_wheels": {
		"r": 0.28, "z": 0.34, "segs": 16, "y": [1.31, 0.43, -0.44, -1.49],
		"_doc": "four spaced dual road wheels on the ground (photo solve: 0.52 m; built 0.56, +8 %, a small game-camera exaggeration); wider gap before the raised rear wheel's neighbour as in the photo",
		"discs": [
			{"x_out": 1.535, "cap_out": "olive_drab_dark", "paints": ["base", DISH, DISH, DISH, "base", "rubber", "rubber"],
			 "profile": [[0.036, -0.012], [0.060, 0.004], [0.072, 0.070], [0.205, 0.100], [0.222, 0.022], [0.243, 0.0], [0.280, 0.006], [0.280, 0.13]]},
			{"x_out": 1.335, "cap_out": None, "segs": 12, "paints": ["rubber", "rubber"], "profile": [[0.20, 0.0], [0.280, 0.006], [0.280, 0.13]]}]},
	"bosses": {
		"y": [1.67, 0.79, -0.08, -1.13], "z": 0.545, "x_out": 1.505, "segs": 12, "cap": "base",
		"_doc": "big round suspension-arm bosses between the wheels, one per arm (photo)",
		"profile": [[0.106, -0.020], [0.114, 0.0], [0.156, 0.004], [0.156, 0.045], [0.132, 0.055], [0.132, 0.40]],
		"paints": ["base", "base", "base", "base", "olive_drab_dark"],
		"bolts": 6, "bolt_rc": 0.134, "bolt_r": 0.013, "bolt_h": 0.012, "arm_x": 1.1425, "arm_w": 0.125, "arm_h": 0.11},
	"return_rollers": {"r": 0.125, "segs": 10, "yz": [[0.59, 0.74], [-1.29, 0.74]], "_doc": "two small return rollers (photo)",
					   "discs": [{"x_out": 1.475, "cap_out": "base", "paints": ["base", "olive_drab_dark", "base", "rubber", "rubber"],
								  "profile": [[0.045, -0.006], [0.055, 0.010], [0.085, 0.018], [0.098, 0.0], [0.125, 0.006], [0.125, 0.10]]},
								 {"x_out": 1.33, "cap_out": None, "paints": ["rubber"], "profile": [[0.125, 0.0], [0.125, 0.10]]}],
					   "bracket": {"x": [1.10, 1.24], "size": [0.09, 0.09]}},
	"sprocket": {"y": 2.055, "z": 0.60, "r": 0.298, "root_r": 0.250, "track_r": 0.262, "inner_r": 0.168, "teeth": 13, "ring_x": [1.525, 1.235], "ring_w": 0.034,
				 "segs": 14, "hub_out": 1.542, "hub_cap": "base", "_doc": "front drive sprocket: bolted toothed plate with a deep dished hub (photo)",
				 "hub_profile": [[0.06, 0.040], [0.115, 0.062], [0.145, 0.105], [0.168, 0.105], [0.168, 0.0], [0.185, 0.0], [0.200, 0.034], [0.200, 0.32]],
				 "hub_paints": ["base", "base", DISH, DISH, "base", "base", "olive_drab_dark"],
				 "bolts": 7, "bolt_rc": 0.225, "bolt_r": 0.014},
	"idler": {"y": -2.06, "z": 0.58, "r": 0.28, "_doc": "the raised rear wheel: the same road wheel, off the ground, as the idler (photo)",
			  "arm": {"x": 1.165, "pivot": [-1.72, 0.66], "w": 0.08, "h": 0.11}},
	"parts": [
		{"type": "cyl", "p0": [1.47, 1.60, 0.80], "p1": [1.47, 1.80, 0.80], "r": 0.045, "segs": 8},
		{"type": "cyl", "p0": [1.47, 1.46, 0.80], "p1": [1.47, 1.62, 0.80], "r": 0.030, "segs": 8, "paint": "steel_dark"},
		{"type": "obox", "c": [1.40, 1.80, 0.785], "size": [0.17, 0.08, 0.13], "bevel": 0.01},
		{"type": "obox", "c": [1.40, 1.46, 0.79], "size": [0.17, 0.06, 0.08]},
		{"type": "obox", "c": [1.20, 1.63, 0.79], "size": [0.24, 0.42, 0.07]},
		{"type": "lathe_x", "x_out": 1.23, "y": 2.055, "z": 0.60, "segs": 12, "profile": [[0.20, 0.0], [0.20, 0.14]], "cap0": "base"},
	],
	"_doc": "own running gear of build_gx_t5_allied_light.py; `parts`: track tensioner behind the sprocket (photo) and the final-drive housing",
}

# ================================================================================================ paint
paint = {
	"base": "olive_drab", "camo": None, "edge_break": 0.15,
	"weathering": {"_doc": "low hull (deck 1.36): the bands of the T4 light scaled down so the slab sides keep their olive; running gear 0.6 (tyres stay dark)",
				   "mud_z": [0.35, 0.62], "mud_high": [0.42, 0.55, 1.0], "nodes": {"WheelsL": 0.6, "WheelsR": 0.6}, "paint_min": {"white": 0.08}},
	"weather_paint_scale": {"white": 0.4},
	"markings": {"stars": [
		{"_doc": "star on the left of the flat glacis panel (the one mark that reads from above)", "c": R(G(-0.68, 1.675, 0.012)), "u": [-1, 0, 0], "up": R([-q for q in GT]), "size": 0.30, "sub": 0, "flat": True, "lift": 0.0015},
		{"_doc": "right rear chamfer plate", "c": R(CH(1, -1.52, 0.5)), "u": [0, 1, 0], "up": R([XD - XS, 0, Z - ZC]), "size": 0.32, "sub": 0, "flat": True, "lift": 0.0015},
		{"c": R(CH(-1, -1.52, 0.5)), "u": [0, -1, 0], "up": R([XS - XD, 0, Z - ZC]), "size": 0.32, "sub": 0, "flat": True, "lift": 0.0015},
	]},
}
vertex_shade = [
	{"_doc": "dark collar at the turret base (ring band)", "node": "Turret", "z0": -0.01, "z1": 0.02, "k0": 0.6, "k1": 1.0},
	{"_doc": "turret: tops lighter than walls", "node": "Turret", "axis": "nz", "z0": 0.0, "z1": 0.9, "k0": 0.88, "k1": 1.0},
	{"_doc": "undercut below the skirt lip", "node": "Turret", "axis": "nz", "z0": -0.7, "z1": -0.2, "k0": 0.72, "k1": 1.0},
	{"_doc": "hull: tops lighter than sides", "node": "Hull", "axis": "nz", "z0": 0.2, "z1": 0.9, "k0": 0.86, "k1": 1.0},
	{"_doc": "hull deck a step darker than the turret (value step from above)", "node": "Hull", "z0": 1.24, "z1": 1.37, "k0": 1.0, "k1": 0.9},
	{"_doc": "running gear a step darker than the hull", "node": "WheelsL", "z0": -9, "z1": 9, "k0": 0.86, "k1": 0.86},
	{"node": "WheelsR", "z0": -9, "z1": 9, "k0": 0.86, "k1": 0.86},
	{"_doc": "gun darker than the hull", "node": "Gun", "z0": -9, "z1": 9, "k0": 0.9, "k1": 0.9},
]


def clean(parts):
	for p in parts:
		if p.get("_doc", 1) is None:
			del p["_doc"]
	return parts


spec = {
	"_doc": "GARAGE ONLY, DESIGNED BY THE GAME (ADR 0017 / 0065 / 0067 / 0071): the Allied light hull, turret and light gun T5 of the modular garage, a stylised 1950s light tank prototype look: very low squat hull with one long shallow glacis over a rounded cast nose, front sprocket, four spaced road wheels plus a raised rear wheel as idler, a small cast turret with a flared skirt and two tall cupolas with the gun cradle sunk between them. No data file: the geometry follows data_fallback. Generated by make_gx_t5_allied_light.py; edit there.",
	"id": "gx_al_light5",
	"data": "data/tanks/allies/gx_al_light5.json",
	"data_fallback": {
		"_doc": "garage-only model, no data file: the model's own shape; the geometry follows it",
		"gun": "gx_lg_al5",
		"shape": {"hull": {"length_m": 4.8, "width_m": 3.15, "height_m": Z, "front_inset_from_m": 0.6, "front_top_inset_m": 1.35, "rear_inset_from_m": 0.6, "rear_top_inset_m": 0.26},
				  "turret": {"length_m": 2.32, "width_m": 2.15, "height_m": 0.72, "pivot_offset_m": RY, "box_offset_m": 0.09, "ring_height_m": Z},
				  "muzzle": {"barrel_length_m": LG, "height_m": GZ}},
		"configurations": [{"id": "gun_lg5", "stock": True, "shape": {"muzzle": {"barrel_length_m": LG}}}]},
	"palette": "assets/source/tanks/palette.json", "shading": "soft",
	"blueprint": {"ring_y": RY, "ring_z": Z, "gun_axis_z": GZ, "muzzle_y": MY, "_note": "from the camera solve of the reference photo (+-5-10 cm) and the published length / width / height"},
	"ring_x": 0.0, "trunnion_y": TY, "paint": paint, "node_camo": {}, "vertex_shade": vertex_shade,
	"hull": clean(hull), "turret": clean(tur), "gun": gun, "running_gear": rg,
}
clean(gun["parts"])
save("gx_al_light5.json", spec)

# ================================================================================================ variants: autocannon
S0 = TY + 0.24   # shroud start
SR = 0.185       # shroud radius
S1 = TY + 1.04   # shroud end
B3 = 0.092       # barrel pitch radius
ac_parts = [
	rings("inner_neck", [gsec(-0.135, 0.31, 0.200, 0.08), gsec(-0.05, 0.33, 0.215, 0.08)], "olive_drab_dark", edge_wear=False, cap1=False,
		  _doc=D + "inner neck behind the mount block (as the light gun's)"),
	convex("rotor_mount", rr_section(0.36, GZ - 0.235, GZ + 0.225, 0.10, TY - 0.10) + rr_section(0.36, GZ - 0.235, GZ + 0.225, 0.10, TY + 0.08) + rr_section(0.27, GZ - 0.20, GZ + 0.195, 0.12, TY + 0.20),
		   bevel=0.012, edge_wear=False, _doc="cast mount block +-0.36 m, from 10 cm behind to 20 cm ahead of the trunnion"),
	lathe("shroud_collar", [0, TY + 0.17, GZ], [0, 1, 0], [[0.205, 0.0], [0.215, 0.02], [0.215, 0.09], [0.20, 0.105], [SR - 0.006, 0.107]], 18, paints="base", edge_wear=False),
	lathe("shroud", [0, S0, GZ], [0, 1, 0], [[SR, 0.0], [SR, S1 - S0], [SR - 0.02, S1 - S0 + 0.012], [SR - 0.035, S1 - S0 - 0.03]], 18, paints=["rubber_light", "rubber_light", HOLE], cap1=HOLE, edge_wear=False,
		  _doc=D + "short round ventilated shroud round the three barrels (rubber_light cell: a dark non-metallic grey whose dust the bake caps, so it stays dark from above)"),
	{"name": "shroud_slot", "type": "slots", "c": R([0, S0 + 0.21, GZ]), "R": SR, "segs": 18, "rows": 3, "step": 0.205, "len": 0.145, "w": 0.048, "lift": 0.002, "paint": HOLE, "edge_wear": False},
	lathe("shroud_band", [0, S0 + 0.115, GZ], [0, 1, 0], [[SR, 0.0], [SR + 0.012, 0.004], [SR + 0.012, 0.022], [SR, 0.026]], 18, paints="olive_drab_dark", edge_wear=False),
	lathe("shroud_front_ring", [0, S1 - 0.045, GZ], [0, 1, 0], [[SR, 0.0], [SR + 0.022, 0.006], [SR + 0.022, 0.045], [SR - 0.01, 0.052]], 18, paints="track_steel", edge_wear=False),
	ob("feed_box", [0.395, TY + 0.44, GZ + 0.0], [0.24, 0.50, 0.32], _doc=D + "side feed box on the right of the shroud (the T4 family's magazine stood on top)"),
	ob("feed_box_lid", [0.395, TY + 0.44, GZ + 0.1671], [0.242, 0.502, 0.014], paint="olive_drab_dark", edge_wear=False),
	ob("feed_box_strap", [0.395, TY + 0.30, GZ + 0.004], [0.25, 0.03, 0.335], paint="olive_drab_dark", edge_wear=False, repeat={"count": 2, "step": [0, 0.28, 0]}),
	ob("feed_box_hasp", [0.516, TY + 0.44, GZ + 0.11], [0.014, 0.06, 0.07], paint="olive_drab_dark", edge_wear=False),
	convex("feed_saddle", [[x, TY + 0.44 + dy, GZ + z] for x, w, h in ((0.12, 0.17, 0.09), (0.2751, 0.249, 0.159)) for dy in (-w, w) for z in (-h, h)], "steel_dark", edge_wear=False,
		   _doc="feed trunk and saddle that carries the box on the shroud"),
	convex("drive_housing", [[-x, TY + 0.36 + dy, GZ + z] for x, w, h in ((0.13, 0.15, 0.10), (0.235, 0.13, 0.085), (0.27, 0.10, 0.055)) for dy in (-w, w) for z in (-h - 0.01, h - 0.01)], bevel=0.0, edge_wear=False,
		   _doc=D + "small cast housing sunk into the left of the shroud, balancing the feed box"),
	lathe("coax_port", [-0.24, TY + 0.10, GZ + 0.14], [0, 1, 0], [[0.034, 0.0], [0.034, 0.10], [0.02, 0.105]], 8, cap1="grille", paints="olive_drab_dark", edge_wear=False),
	lathe("barrel_clamp", [0, TY + 1.33, GZ], [0, 1, 0], [[0.05, 0.0], [0.152, 0.004], [0.152, 0.05], [0.05, 0.054]], 15, paints="track_steel", cap0="track_steel", cap1="track_steel", edge_wear=False,
		  _doc="clamp disc that ties the three barrels together ahead of the shroud"),
]
for k in range(3):
	a = math.radians(120 * k)
	x, z = B3 * math.sin(a), GZ + B3 * math.cos(a)
	ac_parts.append(lathe("barrel", [x, S1 - 0.06, z], [0, 1, 0], [[0.044, 0.0], [0.044, AC_TIP - S1 + 0.06 - 0.12], [0.056, AC_TIP - S1 + 0.06 - 0.115], [0.056, AC_TIP - S1 + 0.06], [0.03, AC_TIP - S1 + 0.06], [0.026, AC_TIP - S1 + 0.02]], 10,
						  paints=["rubber_light", "rubber_light", "rubber_light", "metal_worn", HOLE], cap1=HOLE, edge_wear=False, _doc="three barrels, one on top, two below" if k == 0 else None))
ac = {
	"_doc": D + "autocannon T5 of the Allied garage family, an arcade invention (no real weapon, calibre or mechanism): a three-barrel cluster in a short round ventilated shroud with a feed box on its right side. Read: a thick short bundle with a box beside it; T4 is one long line with a disc on top, T3 two ribbed lines, the Axis T5 two long parallel barrels. Gun frame = gx_al_light5's Gun.",
	"segs": 12, "trunnion_y": TY, "designed": True, "profile": None, "tip_y": AC_TIP, "parts": clean(ac_parts),
}
vs = {
	"_doc": "gx_al_light5_variants.glb (ADR 0025 convention, garage only): base copies (Hull_gx_al5, Turret_gx_al5, Gun_gx_lg_al5, extras base) plus the designed Allied autocannon T5 Gun_gx_ac_al5 (+ Muzzle_gx_ac_al5) in the gun frame of the base Gun. Generated by make_gx_t5_allied_light.py.",
	"hulls": {"gx_al5": "base"}, "turrets": {"gx_al5": "base"},
	"gun_turret": {"gx_lg_al5": "gx_al5", "gx_ac_al5": "gx_al5"}, "kits": {},
	"guns": {"gx_lg_al5": "base", "gx_ac_al5": ac},
	"data_proposal": {"_doc": "garage only: no data file; ring -> muzzle of the designed autocannon for its Muzzle node", "guns": {"gx_ac_al5": {"barrel_length_m": AC}}},
}
save("gx_al_light5_variants.json", vs)
