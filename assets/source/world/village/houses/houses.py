"""Village kit r2, houses part: the four intact houses and their broken states. Pure Python on geom.Mesh; each builder
takes (spec, prop) and returns the Body mesh. Key dimensions come from specs/houses.json, construction logic and small
part sizes are here.

Local axes (Blender): X = footprint x (width), Y = footprint z (depth), Z up; origin = footprint centre on the ground.
The main facade faces Blender -Y = Godot +Z (kit contract v1). Every intact mesh stays inside the footprint box and
under height_m (the walls stand inside the box so roof overhangs end at its edge).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import anim_nodes as AN  # noqa: E402  (animation-node marks: they add no faces)
import geom as G
import parts as P
import vk_parts as V


def roles(spec, p):
	r = dict(spec["roles"])
	r.update(p.get("roles", {}))
	return r


def walls_of(x0, x1, y0, y1):
	"""The four wall frames of a rectangle and the map world coordinate -> s along each wall."""
	return {
		"front": (P.Wall((x0, y0, 0), (0, -1, 0)), lambda c: c - x0),
		"back": (P.Wall((x1, y1, 0), (0, 1, 0)), lambda c: x1 - c),
		"left": (P.Wall((x0, y1, 0), (-1, 0, 0)), lambda c: y1 - c),
		"right": (P.Wall((x1, y0, 0), (1, 0, 0)), lambda c: c - y0),
	}


def facade(m, wall, conv, items, R):
	"""items: dicts {k: w|d, c: world coordinate along the wall (x on front / back, y on the sides), ...}."""
	for it in items:
		s = conv(it["c"])
		if it["k"] == "w":
			V.win(m, wall, s, it["z"], it["w"], it["h"], R, shutters=it.get("sh", "open"),
				  panes=tuple(it.get("panes", (2, 3))), curtains=it.get("cur", True), surround=it.get("sur", False),
				  lintel=it.get("lin", True), flower_box=it.get("box", False), glass=it.get("glass", "glass"),
				  rail=it.get("rail", False), sill=it.get("sill", True))
		else:
			hood = None
			if it.get("hood"):
				hood = {"w": it["w"] + 0.8, "roof": R["hood_roof"], "edge": R["verge"], "depth": it.get("hood_d", 0.26)}
			V.door(m, wall, s, it["w"], it["h"], R, step=it.get("step", True), fanlight=it.get("fan", 0.0),
				   leaf=it.get("leaf", "door"), hood=hood, double=it.get("double", False),
				   step_depth=it.get("step_d", 0.26), lintel=it.get("lin", True))


def rect_walls(m, x0, x1, y0, y1, z0, z1, surf, sides=("front", "back", "left", "right")):
	if "front" in sides:
		m.face([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], surf)
	if "back" in sides:
		m.face([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], surf)
	if "left" in sides:
		m.face([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], surf)
	if "right" in sides:
		m.face([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], surf)


def plinth(m, x0, x1, y0, y1, h, surf, sides=("front", "back", "left", "right"), t=0.04):
	if "front" in sides:
		m.box(((x0 + x1) / 2, y0 - t / 2 + 0.005, h / 2), (x1 - x0 + 2 * t, t + 0.01, h), surf, skip=("+y",))
	if "back" in sides:
		m.box(((x0 + x1) / 2, y1 + t / 2 - 0.005, h / 2), (x1 - x0 + 2 * t, t + 0.01, h), surf, skip=("-y",))
	if "left" in sides:
		m.box((x0 - t / 2 + 0.005, (y0 + y1) / 2, h / 2), (t + 0.01, y1 - y0 + 2 * t, h), surf, skip=("+x",))
	if "right" in sides:
		m.box((x1 + t / 2 - 0.005, (y0 + y1) / 2, h / 2), (t + 0.01, y1 - y0 + 2 * t, h), surf, skip=("-x",))


def bench(m, x0, x1, y_wall, R, depth=0.26, h=0.45):
	"""Plank bench against a -Y facing wall."""
	m.box(((x0 + x1) / 2, y_wall - depth / 2 - 0.02, h - 0.03), (x1 - x0, depth, 0.06), R["bench"])
	for x in (x0 + 0.12, x1 - 0.12):
		m.box((x, y_wall - depth / 2 - 0.02, (h - 0.06) / 2), (0.07, depth - 0.04, h - 0.06), R["bench"])


# ================================================================================================ stone cottage
def cottage(spec, p):
	"""1.5-storey granite rubble cottage: raised stone gable parapets with kneelers and a chimney stack on each apex,
	steep slate roof between them, two gabled stone dormers, small shuttered windows, plank door under a stone lintel,
	bench by the door."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	hx, hy = fx / 2 - 0.15, fy / 2 - 0.3
	tg = p["parapet_t"]
	xi = hx - tg
	eave, ridge = p["eave"], p["ridge_top"]
	tr = 0.2
	AN.mark(m, "roof", ("gable_x", 0.0))
	top, bot, Y0 = P.gable_roof(m, 2 * xi, 2 * hy, eave, ridge, 0.0, fy / 2 - hy - 0.02, R["roof"], R["verge"],
								R["soffit"], tr=tr, ridge=R["ridge"], ends=(False, False))
	AN.mark(m, "Body")
	# long walls between the parapet gables
	rect_walls(m, -xi, xi, -hy, hy, 0.0, eave, R["wall"], sides=("front", "back"))
	# parapet gables (thick), coping on the sloped top, kneelers at the eave
	pk = 0.2
	zk = top(hy) + pk + 0.08
	poly = [(-hy, 0.0), (hy, 0.0), (hy, zk), (0.0, top(0) + pk), (-hy, zk)]
	for sx in (-1, 1):
		org = (sx * hx, 0, 0)
		m.prism(poly, org, (0, 1, 0), (0, 0, 1), (-sx * tg, 0, 0), R["wall"], cap0=R["wall"], cap1=R["wall"],
				edge_surfs=[R["wall"], R["wall"], R["coping"], R["coping"], R["wall"]])
		for sy in (-1, 1):
			yk = sy * (hy + (fy / 2 - hy - 0.03)) / 2 + sy * 0.0
			m.box((sx * (hx - tg / 2), sy * (hy + 0.12), zk - 0.18), (tg + 0.02, 0.3, 0.42), R["coping"], bevel=0.02)
	P.quoins(m, 2 * hx, 2 * hy, 0.0, eave - 0.05, R["quoin"], course=0.34, long=0.55, short=0.3)
	# damp plinth band
	plinth(m, -hx, hx, -hy, hy, 0.4, R["plinth"])
	# chimneys on the apexes
	for sx in (-1, 1):
		V.chimney(m, sx * (hx - tg / 2), 0.0, top(0) - 0.3, H, 0.6, 0.95, R["chimney"], R["chimney_cap"], R["pot"],
				  pots=2, axis="y")
	W = walls_of(-hx, hx, -hy, hy)
	for side in ("front", "back", "left", "right"):
		wall, conv = W[side]
		facade(m, wall, conv, p.get(side, []), R)
	# gabled stone dormers on the front slope
	k = (ridge - eave - tr) / hy
	AN.mark(m, "roof_front")
	for d in p.get("dormers", []):
		yf = -hy + d.get("setback", 0.3)
		zb = top(yf) - 0.25
		zt = d["zt"]
		kd = d.get("kd", 1.0)
		zr = zt + kd * d["w"] / 2 + 0.14
		y_back = -(ridge - zr - 0.08) / k
		V.gable_dormer(m, d["x"], d["w"], yf, zb, zt, y_back, R, kd=kd, win_w=d.get("win_w", 0.66),
					   win_h=d.get("win_h", 0.78), face="dormer_face", cheek="dormer_cheek")
	AN.mark(m, "Body")
	bench(m, *p["bench_x"], -hy, R)
	# hidden extras for the destruction animation (inner shell, attic trusses; cut off before the atlas layout)
	AN.begin_extras(m)
	AN.shell(m, -xi, xi, -hy, hy, 0.45, eave, lambda x, y: eave, R["interior"], R["rubble"], R["ash"],
			 sides=("front", "back"))
	for i, x in enumerate((-xi + 1.2, 0.0, xi - 1.2)):
		AN.truss(m, "beam_%d" % i, (x, -hy + 0.45), (x, hy - 0.45), eave - 0.1, bot(0) - 0.1, R["verge"])
	return m


# ================================================================================================ plaster farmhouse
def farmhouse(spec, p):
	"""Two-storey lime-plastered farmhouse, five bays: hipped terracotta roof with two ridge chimneys and two hipped
	dormers, dressed quoins and window surrounds, louvred shutters, central door with a hood and step, grey plinth."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	ov = 0.3
	hx, hy = fx / 2 - ov, fy / 2 - ov
	eave = p["eave"]
	kk = math.tan(math.radians(p["pitch_deg"]))
	ridge_top = eave + kk * hy
	rect_walls(m, -hx, hx, -hy, hy, 0.0, eave, R["wall"])
	AN.mark(m, "roof", ("hip", -max(0.05, hx - hy), max(0.05, hx - hy), 0.0))
	top, ze = P.hip_roof(m, 2 * hx, 2 * hy, eave, ridge_top, ov, R["roof"], R["verge"], fascia_h=0.18,
						 ridge=R["ridge"])
	AN.mark(m, "Body")
	plinth(m, -hx, hx, -hy, hy, 0.55, R["plinth"])
	P.quoins(m, 2 * hx, 2 * hy, 0.55, eave - 0.3, R["quoin"], course=0.36, long=0.6, short=0.34)
	P.cornice(m, 2 * hx, 2 * hy, eave - 0.05, R["cornice"], sides=("-y", "+y"), h=0.2, proud=0.1)
	# first-floor band (string course) on the front
	m.box((0, -hy - 0.03, p["band_z"]), (2 * hx - 0.6, 0.06, 0.14), R["cornice"], skip=("+y",))
	zr = ze + kk * (hy + ov)
	for i, c in enumerate(p["chimneys"]):  # ridge stacks: they fall with the roof (own nodes)
		AN.mark(m, "roof_chimney_%d" % i)
		V.chimney(m, c["x"], c.get("y", 0.0), zr - 0.5, H, 0.62, 0.75, R["chimney"], R["chimney_cap"], R["pot"],
				  pots=2, band=R["chimney_cap"])
	AN.mark(m, "Body")
	W = walls_of(-hx, hx, -hy, hy)
	for side in ("front", "back", "left", "right"):
		wall, conv = W[side]
		facade(m, wall, conv, p.get(side, []), R)
	AN.mark(m, "roof_front")
	for d in p.get("dormers", []):
		yf = -hy + d.get("setback", 0.95)
		zs = zr - kk * abs(yf)
		zb = zs - 0.2
		zt = d["zt"]
		kd = d.get("kd", 0.8)
		zrd = zt + 0.04 + kd * (d["w"] / 2 + 0.14)
		y_back = -(zr - zrd - 0.1) / kk
		V.hipped_dormer(m, d["x"], d["w"], yf, zb, zt, y_back, R, kd=kd, win_w=d.get("win_w", 0.66),
						win_h=d.get("win_h", 0.72))
	AN.mark(m, "Body")
	# downpipes at the front corners
	for sx in (-1, 1):
		m.box((sx * (hx - 0.2), -hy - 0.06, (eave - 0.1) / 2), (0.08, 0.08, eave - 0.1), R["gutter"])
	AN.begin_extras(m)
	AN.shell(m, -hx, hx, -hy, hy, 0.5, eave, lambda x, y: eave, R["interior"], R["rubble"], R["ash"])
	xr = max(0.05, hx - hy)
	for i, x in enumerate((-xr, 0.0, xr)):
		AN.truss(m, "beam_%d" % i, (x, -hy + 0.5), (x, hy - 0.5), eave - 0.1, zr - 0.45, R["verge"])
	return m


# ================================================================================================ half-timbered house
def halftimber(spec, p):
	"""Normandy colombage house turned gable-to-street (ridge along Y): brick ground floor on a damp stone plinth,
	close-studded oak frame with daub on the first-floor band and the tall jettied front gable (braces, collar rail),
	steep old-tile roof with dark bargeboards and a finial, brick chimney through the west slope, a weather-boarded
	lean-to (woodshed) along the east side under a mono roof."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	x0, x1 = p["main_x"]
	cx = (x0 + x1) / 2
	hw = (x1 - x0) / 2
	ly = p["main_y"]  # half length along Y
	eave, ridge = p["eave"], p["ridge_top"]
	gz = p["ground_z"]  # top of the brick storey
	tr = 0.22
	k = (ridge - eave - tr) / hw
	jet = p["jetty"]

	def under(x):  # roof underside over the walls
		return ridge - tr - k * abs(x - cx)

	# roof (ridge along Y): gable_roof in a frame rotated so its local X runs along world Y
	AN.mark(m, "roof", ("gable_y", cx))
	old = m.push(P.place(cx, 0.0, 90))
	P.gable_roof(m, 2 * ly, 2 * hw, eave, ridge, fy / 2 - ly, 0.3, R["roof"], R["verge"], R["soffit"], tr=tr,
				 ridge=R["ridge"])
	m.pop(old)
	AN.mark(m, "Body")
	# walls: brick ground storey, daub above
	rect_walls(m, x0, x1, -ly, ly, 0.0, gz, R["brick"], sides=("front", "back", "left", "right"))
	rect_walls(m, x0, x1, -ly, ly, gz, eave, R["daub"], sides=("front", "back", "left", "right"))
	# rear gable triangle, flush
	m.face([(x1, ly, eave), (x0, ly, eave), (cx, ly, under(cx))], R["daub"])
	# jettied front gable: a thick triangle proud of the front wall by `jet`
	yj = -ly - jet
	tri = [(x0, eave), (x1, eave), (cx, under(cx))]
	m.prism(tri, (0, yj, 0), (1, 0, 0), (0, 0, 1), (0, jet, 0), R["daub"], cap0=R["daub"], cap1=None,
			edge_surfs=[R["daub"], R["daub"], R["daub"]])
	plinth(m, x0, x1, -ly, ly, 0.45, R["plinth"], sides=("front", "back", "left"))
	# ---- colombage on the front: sill beam, close studs, corner posts; bressummer + studs + braces in the gable
	S = R
	fw = V.P.Wall((x0, -ly, 0), (0, -1, 0))
	old = m.push(fw.xf())
	wl = x1 - x0
	yb = -0.05
	V.wall_beam(m, 0.0, gz + 0.08, wl, gz + 0.08, 0.17, 0.06, R["timber"], yb)
	win_spans = [(w_["c"] - x0 - w_["w"] / 2 - 0.1, w_["c"] - x0 + w_["w"] / 2 + 0.1) for w_ in p["front"]
				 if w_["k"] == "w" and w_["z"] > gz - 0.1 and w_["z"] < eave]
	n = int(wl / 0.42)
	for i in range(n + 1):
		s = 0.08 + (wl - 0.16) * i / n
		if any(a < s < b for a, b in win_spans):
			continue
		V.wall_beam(m, s, gz + 0.16, s, eave, 0.13 if 0 < i < n else 0.2, 0.05, R["timber"], yb + 0.01)
	m.pop(old)
	gw = V.P.Wall((x0, yj, 0), (0, -1, 0))
	old = m.push(gw.xf())
	ybj = -0.05
	V.wall_beam(m, -0.05, eave + 0.06, wl + 0.05, eave + 0.06, 0.24, 0.08, R["timber"], ybj - 0.02)  # bressummer
	zc = p["collar_z"]
	half = wl / 2

	def ztop(s):
		return under(x0 + s) - 0.06

	# collar rail
	sa = half - (ridge - tr - zc) / k + 0.05
	V.wall_beam(m, sa, zc, wl - sa, zc, 0.15, 0.05, R["timber"], ybj)
	g_spans = [(w_["c"] - x0 - w_["w"] / 2 - 0.1, w_["c"] - x0 + w_["w"] / 2 + 0.1, w_["z"], w_["z"] + w_["h"])
			   for w_ in p["gable_windows"]]
	n = int(wl / 0.45)
	for i in range(1, n):
		s = wl * i / n
		zt_ = ztop(s)
		for za, zb in ((eave + 0.18, min(zc - 0.07, zt_)), (zc + 0.07, zt_)):
			if zb - za < 0.25:
				continue
			blocked = [g for g in g_spans if g[0] < s < g[1] and g[2] < zb and g[3] > za]
			if blocked:
				g = blocked[0]
				if g[2] - 0.1 - za > 0.2:
					V.wall_beam(m, s, za, s, g[2] - 0.1, 0.12, 0.05, R["timber"], ybj)
				if zb - (g[3] + 0.1) > 0.2:
					V.wall_beam(m, s, g[3] + 0.1, s, zb, 0.12, 0.05, R["timber"], ybj)
				continue
			V.wall_beam(m, s, za, s, zb, 0.12, 0.05, R["timber"], ybj)
	# braces from the bressummer ends up toward the collar
	for sg in (-1, 1):
		a = half + sg * (half - 0.25)
		b = half + sg * (half - 1.45)
		V.wall_beam(m, a, eave + 0.16, b, zc - 0.08, 0.14, 0.05, R["timber"], ybj - 0.005)
	# St Andrew cross panel under the apex
	za = zc + 0.1
	zb = ztop(half) - 0.25
	if zb - za > 0.6:
		V.wall_beam(m, half - 0.45, za, half + 0.45, zb, 0.11, 0.05, R["timber"], ybj - 0.008)
		V.wall_beam(m, half + 0.45, za, half - 0.45, zb, 0.11, 0.05, R["timber"], ybj - 0.012)
	m.pop(old)
	# rear gable: sill beam, tie beam, collar and studs (lighter than the street gable), skipping its windows
	rw = P.Wall((x1, ly, 0), (0, 1, 0))  # s = x1 - x
	old = m.push(rw.xf())
	V.wall_beam(m, 0.0, gz + 0.08, wl, gz + 0.08, 0.17, 0.06, R["timber"], -0.05)
	V.wall_beam(m, 0.0, eave + 0.05, wl, eave + 0.05, 0.2, 0.06, R["timber"], -0.05)
	V.wall_beam(m, sa, zc, wl - sa, zc, 0.15, 0.05, R["timber"], -0.05)
	r_spans = [(x1 - w_["c"] - w_["w"] / 2 - 0.12, x1 - w_["c"] + w_["w"] / 2 + 0.12, w_["z"], w_["z"] + w_["h"])
			   for w_ in p.get("back", []) if w_["k"] == "w"]
	n = int(wl / 0.6)
	for i in range(1, n):
		s = wl * i / n
		zt_ = ztop(wl - s)
		for za, zb in ((gz + 0.16, eave - 0.05), (eave + 0.15, min(zc - 0.07, zt_)), (zc + 0.07, zt_)):
			if zb - za < 0.25 or any(a < s < b and g0 < zb and g1 > za for a, b, g0, g1 in r_spans):
				continue
			V.wall_beam(m, s, za, s, zb, 0.13, 0.05, R["timber"], -0.045)
	m.pop(old)
	# side band studs on the west side (x0), sill beam and braces
	sw = V.P.Wall((x0, ly, 0), (-1, 0, 0))
	old = m.push(sw.xf())
	L2 = 2 * ly
	V.wall_beam(m, 0.0, gz + 0.08, L2, gz + 0.08, 0.17, 0.06, R["timber"], -0.05)
	side_spans = [(ly - w_["c"] - w_["w"] / 2 - 0.1, ly - w_["c"] + w_["w"] / 2 + 0.1) for w_ in p.get("left", [])
				  if w_["k"] == "w" and w_["z"] > gz - 0.1]
	n = int(L2 / 0.5)
	for i in range(n + 1):
		s = 0.08 + (L2 - 0.16) * i / n
		if any(a < s < b for a, b in side_spans):
			continue
		V.wall_beam(m, s, gz + 0.16, s, eave - 0.02, 0.13, 0.05, R["timber"], -0.04)
	m.pop(old)
	# ---- lean-to woodshed on the east side
	lt = p["lean_to"]
	lx0, lx1 = x1, lt["x1"]
	ly0, ly1 = lt["y"]
	z_hi, z_lo = lt["z_hi"], lt["z_lo"]
	xe = fx / 2
	slope = (z_hi - z_lo) / (xe - lx0 + 0.05)
	und = lambda x: z_hi - 0.16 - slope * (x - (lx0 - 0.05))
	m.face([(lx1, ly0, 0), (lx1, ly1, 0), (lx1, ly1, und(lx1)), (lx1, ly0, und(lx1))], R["boards"])
	m.face([(lx0, ly0, 0), (lx1, ly0, 0), (lx1, ly0, und(lx1)), (lx0, ly0, und(lx0))], R["boards"])
	m.face([(lx1, ly1, 0), (lx0, ly1, 0), (lx0, ly1, und(lx0)), (lx1, ly1, und(lx1))], R["boards"])
	AN.mark(m, "roof_lean")
	old = m.push(P.place(0, 0, -90))
	P.mono_roof(m, -(ly1 + 0.25), -(ly0 - 0.25), xe, lx0 - 0.05, z_lo, z_hi, R["roof_lean"], R["verge"], R["soffit"],
				tr=0.14, ov=xe - lx1)
	m.pop(old)
	AN.mark(m, "Body")
	AN.pivot(m, "roof_lean", (lx0 - 0.05, (ly0 + ly1) / 2, z_hi), "z")
	# lean-to plank door and a window on the front
	lw = P.Wall((lx0, ly0, 0), (0, -1, 0))
	V.door(m, lw, lt["door_s"], 1.0, 1.85, R, step=False, lintel=False, leaf="door_shed")
	# corner posts of the lean-to
	for i, y in enumerate((ly0, ly1)):
		AN.mark(m, "beam_post_%d" % i)
		m.box((lx1 - 0.06, y, und(lx1) / 2), (0.14, 0.14, und(lx1)), R["timber"])
		AN.pivot(m, "beam_post_%d" % i, (lx1 - 0.06, y, 0.0))
	AN.mark(m, "Body")
	# ---- openings
	W = walls_of(x0, x1, -ly, ly)
	for side in ("front", "back", "left"):
		wall, conv = W[side]
		facade(m, wall, conv, p.get(side, []), R)
	facade(m, gw, lambda c: c - x0, p["gable_windows"], R)
	# chimney through the west slope, finial on the front apex
	c = p["chimney"]
	AN.mark(m, "roof_chimney_0")  # a slope stack: falls with the roof
	V.chimney(m, c["x"], c["y"], under(c["x"]) - 0.1, H, 0.62, 0.8, R["chimney"], R["chimney_cap"], R["pot"],
			  pots=2, axis="y", band=R["chimney_cap"])
	AN.mark(m, "roof_left")  # the finial on the ridge end
	yfin = -fy / 2 + 0.25
	m.box((cx, yfin, ridge + 0.06), (0.2, 0.2, 0.2), R["finial"], bevel=0.03)
	m.box((cx, yfin, ridge + 0.26), (0.1, 0.1, H - ridge - 0.28), R["finial"])
	AN.mark(m, "Body")
	AN.begin_extras(m)
	AN.shell(m, x0, x1, -ly, ly, 0.4, eave, lambda x, y: under(x) - 0.03, R["interior"], R["rubble"], R["ash"])
	for i, y in enumerate((-ly + 1.4, 0.0, ly - 1.4)):
		AN.truss(m, "beam_%d" % i, (x0 + 0.4, y), (x1 - 0.4, y), eave - 0.1, under(cx) - 0.1, R["timber"], hinge="z")
	return m


# ================================================================================================ inn
def inn(spec, p):
	"""Village inn / café-hotel, the landmark: three-bay-wide pale limestone block of two storeys under a tall slate
	mansard (zinc top, three front and two rear dormers), end walls rising as parapets with wide multi-flue chimney
	stacks, ground-floor shopfront (oxblood timber, big lit windows, café door, hotel door with fanlight) under a painted
	sign band and a striped canvas awning on iron brackets, French windows with balconette rails and oxblood shutters."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	hx = fx / 2 - 0.15
	te = p["end_t"]
	xi = hx - te
	yf, yb = p["front_y"], p["back_y"]
	cy = (yf + yb) / 2
	hd = (yb - yf) / 2
	eave = p["eave"]
	ov = 0.3
	Y0 = hd + ov
	Yb = p["break_in"]
	z_e, z_b, z_r = p["z_eave_top"], p["z_break"], p["z_ridge"]
	tr = 0.2

	def mtop(y):  # mansard top surface (y relative to cy)
		a = abs(y)
		if a >= Yb:
			return z_e + (Y0 - a) / (Y0 - Yb) * (z_b - z_e)
		return z_b + (Yb - a) / Yb * (z_r - z_b)

	# walls
	rect_walls(m, -xi, xi, yf, yb, 0.0, eave, R["wall"], sides=("front", "back"))
	prof = [(-hd, 0.0), (hd, 0.0), (hd, mtop(hd) + 0.12), (Yb, z_b + 0.12), (0.0, z_r + 0.12), (-Yb, z_b + 0.12),
			(-hd, mtop(hd) + 0.12)]
	for sx in (-1, 1):
		m.prism(prof, (sx * hx, cy, 0), (0, 1, 0), (0, 0, 1), (-sx * te, 0, 0), R["wall"], cap0=R["wall"],
				cap1=R["wall"], edge_surfs=[R["wall"], R["wall"], R["coping"], R["coping"], R["coping"],
											R["coping"], R["wall"]])
	# mansard slab between the end walls
	# CCW in (y, z): underside left to right, up the +Y eave, top surface right to left
	poly = [(-Y0, z_e - tr), (-Yb, z_b - tr), (0.0, z_r - tr), (Yb, z_b - tr), (Y0, z_e - tr),
			(Y0, z_e), (Yb, z_b), (0.0, z_r), (-Yb, z_b), (-Y0, z_e)]
	es = [R["soffit"]] * 4 + [R["verge"], R["roof"], R["roof_top"], R["roof_top"], R["roof"], R["verge"]]
	AN.mark(m, "roof", ("gable_x", cy))
	m.prism(poly, (-xi, cy, 0), (0, 1, 0), (0, 0, 1), (2 * xi, 0, 0), R["roof"], cap0=R["verge"], cap1=R["verge"],
			edge_surfs=es, skip_edges=(1, 2))
	# zinc roll at the break and on the ridge
	for sy in (-1, 1):
		m.box((0, cy + sy * Yb, z_b + 0.02), (2 * xi, 0.12, 0.08), R["ridge"])
	m.box((0, cy, z_r + 0.02), (2 * xi, 0.14, 0.08), R["ridge"])
	AN.mark(m, "Body")
	for y, sg in ((yf, -1), (yb, 1)):
		m.box((0, y + sg * 0.09, eave - 0.05), (2 * hx + 0.04, 0.2, 0.3), R["coping"], skip=("+y" if sg < 0 else "-y",))
	old = m.push(G.translate((0, cy, 0)))
	P.quoins(m, 2 * hx, 2 * hd, 0.0, eave - 0.25, R["quoin"], course=0.4, long=0.6, short=0.36)
	m.pop(old)
	plinth(m, -hx, hx, yf, yb, 0.35, R["plinth"], sides=("back", "left", "right"))
	# string course over the ground floor
	m.box((0, yf - 0.03, p["band_z"]), (2 * hx, 0.06, 0.16), R["coping"], skip=("+y",))
	# chimneys on the end walls
	for sx in (-1, 1):
		V.chimney(m, sx * (hx - te / 2 - 0.02), cy + p["chimney_dy"], z_r - 0.6, H, 0.52, 1.5, R["chimney"],
				  R["chimney_cap"], R["pot"], pots=3, axis="y", band=R["chimney_cap"])
	# ---- shopfront
	sf = p["shopfront"]
	sx0, sx1, sz = sf["x0"], sf["x1"], sf["top"]
	m.box(((sx0 + sx1) / 2, yf - 0.07, sz / 2), (sx1 - sx0, 0.14, sz), R["shop"], skip=("+y",))
	ys = yf - 0.14
	for g in sf["glass"]:
		a, b, z0, z1 = g
		m.face([(a, ys - 0.005, z0), (b, ys - 0.005, z0), (b, ys - 0.005, z1), (a, ys - 0.005, z1)], R["glass_lit"])
		# café curtain on a rod across the lower third, glazing bars
		zc = z0 + (z1 - z0) * 0.38
		m.face([(a, ys - 0.008, z0), (b, ys - 0.008, z0), (b, ys - 0.008, zc), (a, ys - 0.008, zc)], R["curtain"])
		nb = max(1, int(round((b - a) / 0.9)))
		for i in range(1, nb):
			x = a + (b - a) * i / nb
			m.face([(x - 0.03, ys - 0.012, z0), (x + 0.03, ys - 0.012, z0), (x + 0.03, ys - 0.012, z1),
					(x - 0.03, ys - 0.012, z1)], R["shop"])
		m.face([(a, ys - 0.012, zc - 0.03), (b, ys - 0.012, zc - 0.03), (b, ys - 0.012, zc + 0.03),
				(a, ys - 0.012, zc + 0.03)], R["shop"])
		# stall riser panel below the window
		m.box(((a + b) / 2, ys - 0.02, z0 / 2), (b - a - 0.1, 0.04, z0 - 0.12), R["shop_panel"], skip=("+y",))
	for d in sf["doors"]:
		a, b, h = d["x0"], d["x1"], d["h"]
		m.box(((a + b) / 2, ys - 0.02, h / 2), (b - a, 0.04, h), R[d.get("leaf", "door")], skip=("+y",))
		if d.get("glass"):
			m.face([(a + 0.12, ys - 0.045, h * 0.45), (b - 0.12, ys - 0.045, h * 0.45), (b - 0.12, ys - 0.045, h - 0.15),
					(a + 0.12, ys - 0.045, h - 0.15)], R["glass_lit"])
		if d.get("fan"):
			m.face([(a, ys - 0.005, h + 0.06), (b, ys - 0.005, h + 0.06), (b, ys - 0.005, sz - 0.12),
					(a, ys - 0.005, sz - 0.12)], R["glass"])
		m.box(((a + b) / 2, ys - 0.14, 0.07), (b - a + 0.4, 0.28, 0.14), R["step"], skip=("+y",))
	# sign band with the painted lettering, a small cornice over it
	sb = p["sign"]
	m.box(((sb["x0"] + sb["x1"]) / 2, yf - 0.09, (sb["z0"] + sb["z1"]) / 2), (sb["x1"] - sb["x0"], 0.18, sb["z1"] - sb["z0"]),
		  R["shop"], sides={"-y": R["sign"]}, skip=("+y",))
	m.box(((sb["x0"] + sb["x1"]) / 2, yf - 0.14, sb["z1"] + 0.06), (sb["x1"] - sb["x0"] + 0.2, 0.28, 0.12), R["shop"],
		  skip=("+y",))
	# striped awning on iron brackets
	aw = p["awning"]
	a0, a1 = aw["x0"], aw["x1"]
	zw, zo, ye = aw["z_wall"], aw["z_out"], -fy / 2 + 0.04
	m.slab([(a0, ye, zo), (a1, ye, zo), (a1, ys - 0.02, zw), (a0, ys - 0.02, zw)], 0.04, R["awning"], R["awning"])
	m.face([(a0, ye, zo - aw["valance"]), (a1, ye, zo - aw["valance"]), (a1, ye, zo), (a0, ye, zo)], R["awning"])
	for sg in (-1, 1):  # valance ends
		x = a0 if sg < 0 else a1
		q = [(x, ye, zo - aw["valance"]), (x, ye + 0.03, zo - aw["valance"]), (x, ye + 0.03, zo), (x, ye, zo)]
		if sg < 0:
			q.reverse()
		m.face(q, R["awning"])
	for x in aw["brackets"]:
		V.beam(m, (x, ys - 0.02, zw - 0.75), (x, ye + 0.1, zo - 0.03), (0.04, 0.04), R["iron"])
	# bench under the right window
	bench(m, *p["bench_x"], ys, R, depth=0.24)
	# ---- openings above
	W = walls_of(-xi, xi, yf, yb)
	for side in ("front", "back"):
		wall, conv = W[side]
		facade(m, wall, conv, p.get(side, []), R)
	for side, wall, conv in (("left", P.Wall((-hx, yb, 0), (-1, 0, 0)), lambda c: yb - c),
							 ("right", P.Wall((hx, yf, 0), (1, 0, 0)), lambda c: c - yf)):
		facade(m, wall, conv, p.get(side, []), R)
	# dormers in the lower mansard slope, front and rear
	for d in p["dormers"]:
		rear = d.get("rear", False)
		a = d["a"]  # distance of the dormer face from cy
		zs = mtop(a)
		zt = d["zt"]
		kd = 0.6
		zr = zt + kd * d["w"] / 2 + 0.14
		# back end: where the mansard surface rises above the dormer ridge
		yback = a - 0.3
		while yback > 0.2 and mtop(yback) < zr + 0.06:
			yback -= 0.02
		AN.mark(m, "roof_back" if rear else "roof_front")
		old = m.push(G.translate((0, cy, 0)) @ (G.rotate((0, 0, 1), 180) if rear else G.IDENTITY))
		V.gable_dormer(m, d["x"] * (-1 if rear else 1), d["w"], -a, zs - 0.3, zt, -yback, R, kd=kd,
					   win_w=d.get("win_w", 0.72), win_h=d.get("win_h", 0.95), panes=(2, 3), face="dormer_face",
					   cheek="dormer_cheek")
		m.pop(old)
		AN.mark(m, "Body")
	AN.begin_extras(m)
	AN.shell(m, -xi, xi, yf, yb, 0.5, eave, lambda x, y: eave, R["interior"], R["rubble"], R["ash"],
			 sides=("front", "back"))
	for i, x in enumerate((-xi + 1.5, 0.0, xi - 1.5)):
		AN.truss(m, "beam_%d" % i, (x, yf + 0.5), (x, yb - 0.5), eave - 0.1, z_r - 0.45, R["soffit"])
	return m


# ================================================================================================ broken states
def ruin(spec, p, R):
	"""Broken state with the remnant at the -X end (the +X variant is its mirror): the end wall standing to rh with
	the chimney breast and fireplace, short returns of the front and back walls stepping down, window holes, charred
	joists and a fallen rafter, a rubble heap and a fallen roof piece, all inside the remnant box; the rest of the
	footprint is a burnt floor with low wall footings, flat debris and charred beams (<= 0.35 m)."""
	c = p["ruin"]
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	rd, rh = p["rd"], p["rh"]
	xr0 = -fx / 2 + 0.15
	xr1 = xr0 + rd
	yr = (fy - 0.3) / 2
	xo, y0, y1, t = c["x_out"], c["y0"], c["y1"], c["t"]
	xfar = c["x_far"]
	sd = c.get("seed", 11)
	S = {"outer": R[c["outer"]], "outer_high": R[c.get("outer_high", "wall_burnt")], "inner": R["interior"],
		 "inner_high": R["interior_burnt"], "top": R[c.get("top", "rubble")], "reveal": R[c.get("reveal", "wall_burnt")]}
	Dw = y1 - y0
	zs = c.get("zsplit", 1.9)
	# ---- end wall
	chy = c["chimney_y"]
	top = V.jag_profile(Dw, rh * 0.78, rh * 0.7, [(y1 - chy, rh, 1.5)] + [(y1 - a, z, w) for a, z, w in c.get("peaks", [])],
						sd, amp=0.22, zmax=rh, zmin=zs + 0.4)
	holes = [(y1 - b, y1 - a, za, zb) for a, b, za, zb in c.get("end_holes", [])]
	end_top = c.get("end_solid_top")  # half-timber: brick up to here, charred studs above
	if end_top:
		top = V.jag_profile(Dw, end_top, end_top - 0.15, [], sd, amp=0.12, zmax=end_top + 0.1, zmin=end_top - 0.4)
		zs = None
	V.ruin_wall(m, P.Wall((xo, y1, 0), (-1, 0, 0)), Dw, top, holes, t, S, zsplit=zs)
	if end_top:
		Rs = G.rng(sd + 3)
		n = int(Dw / 0.55)
		for i in range(n + 1):
			y = y1 - 0.1 - (Dw - 0.2) * i / n
			if any(a - 0.05 < y < b + 0.05 for a, b, _, _ in c.get("end_holes", []) if _ > end_top - 0.5):
				continue
			if Rs.random() < 0.3:
				continue
			zt_ = end_top + (rh - end_top) * (0.45 + 0.55 * Rs.random())
			if abs(y - chy) < 1.0:
				zt_ = rh - 0.02
			m.box((xo + 0.1, y, (end_top - 0.1 + zt_) / 2), (0.15, 0.15, zt_ - end_top + 0.1), R["char"])
		# charred sill beam fragments and a few burnt daub panels
		m.box((xo + 0.1, (y0 + y1) / 2 + 0.6, end_top + 0.02), (0.2, Dw * 0.7, 0.16), R["char"])
		for a, b in c.get("daub_panels", []):
			m.box((xo + 0.1, (a + b) / 2, end_top + 0.55), (0.08, b - a, 0.85), R["daub_burnt"])
	# ---- return walls (front and back)
	Lr = xr1 - 0.1 - xo
	for side in ("front", "back"):
		holes_w = []
		for a, b, za, zb in c.get(side + "_holes", []):
			s_a, s_b = (a - xo, b - xo) if side == "front" else ((xo + Lr) - b, (xo + Lr) - a)
			holes_w.append((s_a, s_b, za, zb))
		width = Lr - t
		if side == "front":
			tp = V.jag_profile(width, rh * 0.86, c.get("ret_low", 1.2), [], sd + 5, amp=0.2, zmax=rh, zmin=0.6)
			tp = [(s + t, z) for s, z in tp]
			tp = [(0.0, tp[0][1])] + tp
			wall = P.Wall((xo, y0, 0), (0, -1, 0))
			V.ruin_wall(m, wall, Lr, tp, holes_w + [(0.0, t, 0.0, rh + 1)], t, S, zsplit=c.get("zsplit", 1.9),
						end_right="top", end_left="outer")
		else:
			tp = V.jag_profile(width, c.get("ret_low", 1.2) + 0.3, rh * 0.82, [], sd + 7, amp=0.2, zmax=rh, zmin=0.6)
			tp = tp + [(Lr, tp[-1][1])]
			wall = P.Wall((xo + Lr, y1, 0), (0, 1, 0))
			V.ruin_wall(m, wall, Lr, tp, holes_w + [(Lr - t, Lr, 0.0, rh + 1)], t, S, zsplit=c.get("zsplit", 1.9),
						end_left="top", end_right="outer")
	if c.get("front_bank"):
		fb = c["front_bank"]
		yb0 = -fy / 2 + 0.15
		m.mound(((xr0 + xr1) / 2, (yb0 + y0) / 2 + 0.1, 0), rd / 2 + 0.2, (y0 - yb0) / 2 + 0.35, fb["h"], R["rubble"],
				sd + 80, rings=3, segs=10, rough=0.35, lo_box=(xr0 + 0.05, yb0, xr1 - 0.05, y0 + 0.6))
		for i, (dx, role, size, ang) in enumerate(fb["pieces"]):
			o = m.push(G.translate((xr0 + rd * dx, (yb0 + y0) / 2, size[2] / 2 + 0.35)) @ G.rotate((0, 0, 1), ang) @
					   G.rotate((1, 0, 0), 28))
			m.box((0, 0, 0), size, R[role])
			m.pop(o)
	# surviving chimney stack in the gable wall (<= rh): the Normandy ruin cue
	if c.get("stack"):
		st = c["stack"]
		zs0 = st["z0"]
		sx_ = t + 0.3  # flush with the gable's outer face (the remnant box edge), proud on the inside
		m.box((xo + sx_ / 2 + 0.002, chy, (zs0 + rh - 0.02) / 2), (sx_, st["w"], rh - 0.02 - zs0), R["chimney"],
			  top=R["chimney_cap"], bevel=0.03, skip=("-x",))
		cxs = xo + sx_ / 2
		m.face([(cxs - 0.12, chy - 0.2, rh - 0.015), (cxs + 0.12, chy - 0.2, rh - 0.015),
				(cxs + 0.12, chy + 0.2, rh - 0.015), (cxs - 0.12, chy + 0.2, rh - 0.015)], R["void"])
	# ---- chimney breast with fireplace on the inside of the end wall (or a free stack, half-timber)
	cxb = c.get("chimney_x", xo + t + 0.3)
	cw = c.get("chimney_w", 1.4)
	zc = rh - 0.03
	m.box((cxb, chy, zc / 2), (0.6, cw, zc), R["wall_burnt"], top=R["rubble"])
	m.face([(cxb + 0.305, chy - cw * 0.32, 0.02), (cxb + 0.305, chy + cw * 0.32, 0.02),
			(cxb + 0.305, chy + cw * 0.32, 0.95), (cxb + 0.305, chy - cw * 0.32, 0.95)], R["void"])
	m.box((cxb + 0.36, chy, 1.02), (0.14, cw * 0.8, 0.14), R["char"])
	m.face([(cxb - 0.12, chy - 0.18, zc + 0.005), (cxb + 0.12, chy - 0.18, zc + 0.005), (cxb + 0.12, chy + 0.18, zc + 0.005),
			(cxb - 0.12, chy + 0.18, zc + 0.005)], R["void"])
	# ---- charred joists out of the end wall, a fallen rafter, a fallen roof piece, rubble heaps (remnant box)
	Rj = G.rng(sd + 1)
	jz = c["joist_z"]
	xin = xo + t if not end_top else xo + 0.2
	for i, y in enumerate(c["joists_y"]):
		ln = 0.7 + 1.2 * Rj.random()
		drop = 0.15 + 0.45 * Rj.random()
		a = (xin - 0.05, y, jz)
		b = (min(xin + ln, xr1 - 0.25), y + (Rj.random() - 0.5) * 0.3, jz - drop)
		V.beam(m, a, b, (0.14, 0.18), R["char"])
	rf = c["rafter"]
	V.beam(m, (xin + 0.1, rf[0], rh - 0.25), (xr1 - 0.3, rf[1], 0.12), (0.16, 0.16), R["char"])
	# fallen roof piece leaning against the inside of the end wall
	fr = c.get("roof_piece")
	if fr:
		ya, yb_ = fr
		zt_ = min(rh * 0.72, rh - 0.6)
		xb = min(xin + 1.9, xr1 - 0.2)
		m.slab([(xin + 0.1, ya, zt_), (xin + 0.1, yb_, zt_), (xb, yb_, 0.2), (xb, ya, 0.2)][::-1], 0.1,
			   R["roof_burnt"], R["char"])
	box_r = (xin + 0.05, y0 + t + 0.05, xr1 - 0.08, y1 - t - 0.05)
	heaps = c["heaps"]
	for i, (hy_, ry, h) in enumerate(heaps):
		cxh = (box_r[0] + box_r[2]) / 2 + 0.2
		rx = (box_r[2] - box_r[0]) / 2
		m.mound((cxh, hy_, 0), rx * 1.1, ry, min(max(h * 1.45, 1.55), rh * 0.58), R["rubble"], sd + 20 + i, rings=3,
				segs=10, rough=0.35, lo_box=box_r)
	# broken cross-wall closing the remnant toward the drive strip (1.5 .. 2.5 m, one notch): the remnant reads as a
	# solid block of cover, not as an enterable room
	cw_t = 0.4
	S2 = dict(S)
	S2.update({"outer": R["interior"], "outer_high": R["interior_burnt"], "inner": R["interior"],
			   "inner_high": R["interior_burnt"]})
	wc = Dw - 2 * t
	ctop = V.jag_profile(wc, 2.2, 1.9, [(wc * 0.35, min(2.5, rh - 0.4), 1.2)], sd + 9, amp=0.28, step=0.5,
						 zmax=min(2.5, rh - 0.3), zmin=1.5)
	na = c.get("cross_notch", 0.6)
	V.ruin_wall(m, P.Wall((xr1 - 0.08, y0 + t, 0), (1, 0, 0)), wc, ctop, [(wc * na, wc * na + 0.8, 1.05, 9.0)], cw_t, S2,
				zsplit=1.2, end_left="outer", end_right="outer")
	Rb = G.rng(sd + 30)
	kinds = [R[k] for k in c.get("bits", ["rubble", "debris_tile", "wall", "char", "rubble"])]
	for i in range(c.get("n_heap_bits", 22)):
		hy_, ry, h = heaps[i % len(heaps)]
		x = box_r[0] + (box_r[2] - box_r[0]) * (0.15 + 0.7 * Rb.random())
		y = hy_ + (Rb.random() - 0.5) * 1.6 * ry
		y = min(max(y, box_r[1] + 0.25), box_r[3] - 0.25)
		r_ = min(1.0, abs(y - hy_) / ry)
		z = h * (1 - r_ ** 1.6) * 0.6
		kind = kinds[i % len(kinds)]
		s3 = (0.5, 0.35, 0.05) if kind == R["debris_tile"] else (0.25 + 0.3 * Rb.random(), 0.2 + 0.2 * Rb.random(),
																	0.14 + 0.12 * Rb.random())
		if kind == R["char"]:
			s3 = (0.8 + 0.5 * Rb.random(), 0.14, 0.14)
		mg = max(s3[0], s3[1]) / 2 + 0.05
		x = min(max(x, box_r[0] + mg), box_r[2] - mg)
		o = m.push(G.translate((x, y, z + s3[2] * 0.5 + 0.1)) @ G.rotate((0, 0, 1), Rb.random() * 180) @
				   G.rotate((1, 0, 0), (Rb.random() - 0.5) * 40))
		m.box((0, 0, 0), s3, kind)
		m.pop(o)
	# ---- the rest of the footprint (<= 0.35 m): rubble / dust floor with irregular burnt patches, uneven broken
	# footings, low mounds against the remnant and spilling over the outline, the house's own debris recipe
	xin_far = xfar - t
	Rf = G.rng(sd + 40)

	def blob(cx_, cy_, rx_, ry_, z, n, seed, clip, surf):
		Rq = G.rng(seed)
		pts = []
		for i in range(n):
			a = 2 * math.pi * (i + (Rq.random() - 0.5) * 0.5) / n
			r = 0.45 + 0.55 * Rq.random()
			x = min(max(cx_ + math.cos(a) * rx_ * r, clip[0]), clip[2])
			y = min(max(cy_ + math.sin(a) * ry_ * r, clip[1]), clip[3])
			pts.append((x, y, z))
		m.face(pts, surf)

	# floor: the interior rectangle with a ragged outline (points jittered inward)
	fl = []
	x_a, x_b, y_a, y_b = xin, xin_far, y0 + t, y1 - t
	edges = [((x_a, y_a), (x_b, y_a), (0, 1)), ((x_b, y_a), (x_b, y_b), (-1, 0)), ((x_b, y_b), (x_a, y_b), (0, -1)),
			 ((x_a, y_b), (x_a, y_a), (1, 0))]
	for (pa, pb, nrm) in edges:
		ln = math.hypot(pb[0] - pa[0], pb[1] - pa[1])
		k = max(2, int(ln / 1.1))
		for i in range(k):
			f = i / k
			j = 0.0 if i == 0 else 0.05 + 0.4 * Rf.random()
			fl.append((pa[0] + (pb[0] - pa[0]) * f + nrm[0] * j, pa[1] + (pb[1] - pa[1]) * f + nrm[1] * j, 0.02))
	m.face(fl, R.get(c.get("floor", "floor"), c.get("floor")))
	clip = (x_a + 0.1, y_a + 0.1, x_b - 0.1, y_b - 0.1)
	for i, (u, v, rx_, ry_) in enumerate(c["ash"]):
		bx = xr1 - 0.6 + (xin_far - xr1 + 0.4) * u
		by = y_a + (y_b - y_a) * v
		blob(bx, by, rx_, ry_, 0.03, 14, sd + 42 + i, clip, R["ash"])

	def footing(wall, s_from, s_to, seed):
		"""Broken wall base 0.1 .. 0.32 m from s_from to s_to: runs of 0.5 .. 3 m with irregular breaches."""
		Rq = G.rng(seed)
		width = s_to
		tp = V.jag_profile(width, 0.24, 0.2, [], seed, amp=0.11, step=0.4, zmax=0.32, zmin=0.08)
		holes = [(0.0, s_from, 0.0, 1.0)]
		s_ = s_from + (0.0 if Rq.random() < 0.6 else 0.3 + 0.6 * Rq.random())
		if s_ > s_from:
			holes.append((s_from, s_, 0.0, 1.0))
		while s_ < s_to - 0.4:
			run = 0.5 + 2.5 * Rq.random() ** 0.8
			s_ += run
			if s_ >= s_to - 0.3:
				break
			gap = 0.3 + 1.0 * Rq.random()
			holes.append((s_, min(s_to, s_ + gap), 0.0, 1.0))
			s_ += gap
		V.ruin_wall(m, wall, width, tp, holes, t, S, zsplit=None, end_left="top", end_right="top")

	footing(P.Wall((xo, y0, 0), (0, -1, 0)), xr1 + 0.1 - xo, xfar - t - xo, sd + 43)
	footing(P.Wall((xfar - t, y1, 0), (0, 1, 0)), 0.0, xfar - t - (xr1 + 0.1), sd + 44)
	footing(P.Wall((xfar, y0, 0), (1, 0, 0)), 0.0, Dw, sd + 45)
	fbox = (-fx / 2 + 0.1, -fy / 2 + 0.1, fx / 2 - 0.1, fy / 2 - 0.1)
	free = (xr1 + 0.25, y0 + 0.2, xfar - 0.15, y1 - 0.2)
	Rp = G.rng(sd + 70)
	# low mounds: one against the remnant's cross-wall, a few toward the strip, some spilled over the footings
	mounds = [(xr1 + 0.45, y0 + (y1 - y0) * (0.25 + 0.5 * Rp.random()), 0.9, 1.6)]
	for u, v, r in c["low_mounds"]:
		mounds.append((free[0] + (free[2] - free[0]) * u, free[1] + (free[3] - free[1]) * v, r, r * (0.6 + 0.5 * Rp.random())))
	for i, (x, y, rx_, ry_) in enumerate(mounds):
		m.mound((x, y, 0), rx_, ry_, 0.33 / 1.36, R[c.get("mound", "rubble")], sd + 50 + i, rings=2, segs=9, rough=0.35,
				lo_box=fbox)
	# the house's own debris on the floor (kinds: block, shard, lump, beam, scrap, board)
	Rs = G.rng(sd + 60)

	def lifted(s3, tilt):
		return 0.5 * s3[1] * abs(math.sin(math.radians(tilt))) + 0.5 * s3[2] * math.cos(math.radians(tilt)) + 0.006

	for kind, role, count in c["debris"]:
		surf = R[role]
		clusters = [(free[0] + (free[2] - free[0]) * Rs.random(), free[1] + (free[3] - free[1]) * Rs.random())
					for _ in range(max(1, count // 4))]
		for i in range(count):
			cx_, cy_ = clusters[i % len(clusters)]
			spread = 1.6 if kind in ("shard", "block") else 2.4
			x = min(max(cx_ + (Rs.random() - 0.5) * spread, free[0]), free[2])
			y = min(max(cy_ + (Rs.random() - 0.5) * spread, free[1]), free[3])
			yaw = Rs.random() * 180
			if kind == "lump":
				r = 0.18 + 0.2 * Rs.random()
				m.mound((x, y, 0.0), r, r * (0.6 + 0.4 * Rs.random()), 0.12 + 0.1 * Rs.random(), surf, sd + 300 + i,
						rings=2, segs=6, rough=0.3, lo_box=fbox)
				continue
			if kind == "block":
				sc = (0.2, 0.32, 0.48)[int(Rs.random() * 3)]
				s3 = (sc * (0.9 + 0.4 * Rs.random()), sc * (0.6 + 0.3 * Rs.random()), min(0.22, sc * (0.45 + 0.2 * Rs.random())))
				tilt, bev = (Rs.random() - 0.5) * 24, 0.035
			elif kind == "shard":
				s3 = (0.26 + 0.2 * Rs.random(), 0.18 + 0.12 * Rs.random(), 0.03)
				tilt, bev = (Rs.random() - 0.5) * 44, 0.0
			elif kind == "beam":
				s3 = (1.4 + 1.4 * Rs.random(), 0.16, 0.16)
				tilt, bev = 0.0, 0.0
			elif kind == "scrap":  # a strip of the awning / sign lying in the rubble
				s3 = (1.5, 0.55, 0.03)
				tilt, bev = 8.0, 0.0
			else:  # board
				s3 = (1.1 + 0.4 * Rs.random(), 0.24, 0.04)
				tilt, bev = (Rs.random() - 0.5) * 16, 0.0
			mg = max(s3[0], s3[1]) / 2
			x = min(max(x, fbox[0] + mg), fbox[2] - mg)
			y = min(max(y, fbox[1] + mg), fbox[3] - mg)
			o = m.push(G.translate((x, y, lifted(s3, tilt))) @ G.rotate((0, 0, 1), yaw) @ G.rotate((1, 0, 0), tilt))
			m.box((0, 0, 0), s3, surf, bevel=bev)
			m.pop(o)
	return m


BUILDERS = {"cottage": cottage, "farmhouse": farmhouse, "halftimber": halftimber, "inn": inn}
