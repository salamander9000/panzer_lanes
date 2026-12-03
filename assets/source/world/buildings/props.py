"""The building props of the world kit (houses, ruin, barn, shed, HQ, depot). Pure Python: each function takes the
prop's spec entry and returns {node name: geom.Mesh}. Key dimensions come from the spec (specs/buildings.json); the
construction logic and small part sizes are here.

Local axes: Blender X = footprint x, Y = footprint z forward (Godot -Z), Z up; origin = footprint centre on the ground.
The default game camera looks from Godot +Z = Blender -Y, so the street facade (door, most windows) faces -Y.
"""
import math

import geom as G
import parts as P


def roles(spec, prop):
	"""Role -> surface name for a prop: the spec's `roles` defaults overridden by the prop's `roles`."""
	r = dict(spec["roles"])
	r.update(prop.get("roles", {}))
	return r


def win_surfs(R, shutter=None):
	return {"frame": R["frame"], "glass": R["glass"], "sill": R["sill"], "lintel": R["lintel"],
			"shutter": shutter or R["shutter"], "door": R["door"]}


def facade(m, wall, items, R, seed=0):
	"""items: list of [kind, s, ...]: ["w", s, z0, w, h, shutters] / ["d", s, w, h] / ["dd", s, w, h]."""
	S = win_surfs(R)
	for k, it in enumerate(items):
		if it[0] == "w":
			_, s, z0, w, h = it[:5]
			sh = it[5] if len(it) > 5 else "open"
			P.window(m, wall, s, z0, w, h, S, shutters=sh)
		elif it[0] in ("d", "dd"):
			_, s, w, h = it[:4]
			P.door(m, wall, s, w, h, S, double=it[0] == "dd")
			if "canopy" in it[4:]:
				P.canopy(m, wall, s, w + 0.7, h + 0.42, R["roof"], R["verge"])


# ------------------------------------------------------------------------------------------------ houses
def house_gable(spec, p):
	"""Village house: main gable block (ridge along X) facing -Y, optional rear lean-to (+Y) and shed dormers."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	mb = p["main"]
	L, D, cy = mb["L"], mb["D"], mb["cy"]
	eave, ridge = mb["eave"], mb["ridge_top"]
	ovx, ovy = (fx - L) / 2, mb.get("ov_y", 0.3)
	old = m.push(P.place(0, cy))
	tr = 0.2
	k = (ridge - eave - tr) / (D / 2)
	P.block_walls(m, L, D, R["wall"], plinth=R.get("plinth"), plinth_h=mb.get("plinth_h", 0.45), gable="x",
				  eave=eave, ridge_under=ridge - tr, sides=tuple(mb.get("sides", ("-y", "+y", "-x", "+x"))))
	ends = (True, True)
	front_ov = ovy
	rear_ov = mb.get("ov_rear", ovy)
	top, bot, Y0 = P.gable_roof(m, L, D, eave, ridge, ovx, ovy, R["roof"], R["verge"], R["soffit"], tr=tr,
								ridge=R["ridge"], gutter=R["gutter"])
	if R.get("quoin"):
		P.quoins(m, L, D, mb.get("plinth_h", 0.45) if R.get("plinth") else 0.0, eave - 0.05, R["quoin"])
	hx, hy = L / 2, D / 2
	front = P.Wall((-hx, -hy, 0), (0, -1, 0))
	back = P.Wall((hx, hy, 0), (0, 1, 0))
	left = P.Wall((-hx, hy, 0), (-1, 0, 0))
	right = P.Wall((hx, -hy, 0), (1, 0, 0))
	facade(m, front, p.get("front", []), R)
	facade(m, back, p.get("back", []), R)
	facade(m, left, p.get("left", []), R)
	facade(m, right, p.get("right", []), R)
	# cornice under the eaves, downpipes at the corners
	P.cornice(m, L, D, eave - 0.02, R["sill"], sides=tuple(k for k in ("-y", "+y") if k in mb.get("sides", ("-y", "+y"))))
	for sy in ((-1, 1) if "+y" in mb.get("sides", ("-y", "+y")) else (-1,)):
		for sx in (-1, 1):
			m.box((sx * (hx - 0.12), sy * (hy + 0.09), (eave - 0.1) / 2), (0.08, 0.08, eave - 0.1), R["gutter"])
	for d in p.get("dormers", []):
		dormer(m, d, D, eave, ridge, k, R)
	for c in p.get("chimneys", []):
		x, yl = c["x"], c.get("y", 0.0)
		z0 = top(yl) - 0.5
		P.chimney(m, x, yl, z0, c.get("top", H), c.get("sx", 0.7), c.get("sy", 0.55), R["chimney"], R["chimney_cap"],
				  R["pot"], pots=c.get("pots", 2))
	m.pop(old)
	if "lean_to" in p:
		lt = p["lean_to"]
		lean_to(m, lt, fx, fy, R)
	return {"Body": m}


def dormer(m, d, D, eave, ridge, k, R):
	"""Shed dormer ('lucarne') on the -Y slope of a gable block (local frame of the block)."""
	x, w = d["x"], d.get("w", 1.5)
	yf = -D / 2 + d.get("setback", 0.3)
	z_front_top = d.get("top", eave + 1.3)
	kd = 0.18
	# where the dormer roof meets the main roof: ridge - k*(-y) = z_front_top + 0.15 + kd * (y - yf + 0.2)
	zr0 = z_front_top + 0.15
	# where the dormer roof meets the main roof, solve ridge + k*y = zr0 + kd*(y - (yf - 0.2)) for y < 0
	y_meet = (zr0 - kd * (yf - 0.2) - ridge) / (k - kd)
	y_back = y_meet + 0.25
	zb = eave - 0.1
	m.box((x, (yf + y_back) / 2, (zb + z_front_top) / 2), (w, y_back - yf, z_front_top - zb), R["wall_dormer"],
		  skip=("+z",), sides={"-y": R["wall_dormer"]})
	wall = P.Wall((x - w / 2, yf, 0), (0, -1, 0))
	S = win_surfs(R)
	h = d.get("win_h", 0.8)
	P.window(m, wall, w / 2, z_front_top - h - 0.22, d.get("win_w", 0.75), h, S, shutters="none", sill=False,
			 lintel=False)
	z_back = zr0 + kd * (y_back - (yf - 0.2)) + 0.02
	P.mono_roof(m, x - w / 2 - 0.12, x + w / 2 + 0.12, yf - 0.2, y_back, zr0, z_back, R["roof"], R["verge"],
				R["soffit"], tr=0.14)


def lean_to(m, lt, fx, fy, R):
	"""Rear lean-to (outshot) between y0 (against the main wall) and y1 (outer wall), mono roof falling outward."""
	x0, x1 = lt["x"]
	y0, y1 = lt["y"]
	z_hi, z_lo = lt["z_hi"], lt["z_lo"]
	ov = lt.get("ov", 0.3)
	sgn = 1 if y1 > y0 else -1
	wall_h = z_lo - 0.16 + (z_hi - z_lo) * (ov / (abs(y1 - y0) + ov)) - 0.02
	# side walls (trapezoids) + outer wall as one prism along X (cross-section in y, z)
	ya, yb = (y0, y1) if sgn > 0 else (y1, y0)
	slope = (z_hi - z_lo) / (abs(y1 - y0) + ov)
	z_at = lambda y: z_hi - 0.16 - slope * abs(y - y0)
	poly = [(ya, 0.0), (yb, 0.0), (yb, z_at(yb)), (ya, z_at(ya))]
	skip = (0, 2, 3) if sgn > 0 else (0, 1, 2)
	m.prism(poly, (x0, 0, 0), (0, 1, 0), (0, 0, 1), (x1 - x0, 0, 0), R["wall"], cap0=R["wall"], cap1=R["wall"],
			skip_edges=skip)
	ye = y1 + sgn * ov
	P.mono_roof(m, x0 - lt.get("ov_x", 0.25), x1 + lt.get("ov_x", 0.25), ye, y0 - sgn * 0.2, z_lo,
				z_hi + slope * 0.2, lt.get("roof", R["roof"]), R["verge"], R["soffit"], tr=0.14)
	if "items" in lt:
		n = (0, sgn, 0)
		wall = P.Wall((x1, y1, 0) if sgn > 0 else (x0, y1, 0), n)
		facade(m, wall, lt["items"], R)
	if R.get("plinth"):
		m.box(((x0 + x1) / 2, y1 + sgn * 0.017, 0.2), (x1 - x0 + 0.03, 0.035, 0.4), R["plinth"])


def house_l(spec, p):
	"""L-plan brick house: rear main block (ridge X), front-right cross wing (ridge Y, gable to -Y), front-left low
	lean-to with a felt roof."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	mb, wg = p["main"], p["wing"]
	tr = 0.2
	# main block
	L, D, cy, eave, ridge = mb["L"], mb["D"], mb["cy"], mb["eave"], mb["ridge_top"]
	ovx = (fx - L) / 2
	old = m.push(P.place(0, cy))
	P.block_walls(m, L, D, R["wall"], plinth=R.get("plinth"), gable="x", eave=eave, ridge_under=ridge - tr,
				  sides=tuple(mb.get("sides", ("-y", "+y", "-x", "+x"))))
	top, bot, Y0 = P.gable_roof(m, L, D, eave, ridge, ovx, mb.get("ov_y", 0.3), R["roof"], R["verge"], R["soffit"],
								tr=tr, ridge=R["ridge"], gutter=R["gutter"])
	hx, hy = L / 2, D / 2
	facade(m, P.Wall((hx, hy, 0), (0, 1, 0)), p.get("back", []), R)
	facade(m, P.Wall((-hx, hy, 0), (-1, 0, 0)), p.get("left", []), R)
	facade(m, P.Wall((hx, -hy, 0), (1, 0, 0)), p.get("right_main", []), R)
	facade(m, P.Wall((-hx, -hy, 0), (0, -1, 0)), p.get("front_main", []), R)
	for c in p.get("chimneys", []):
		P.chimney(m, c["x"], c.get("y", 0.0), top(c.get("y", 0.0)) - 0.5, c.get("top", H), c.get("sx", 0.6),
				  c.get("sy", 0.5), R["chimney"], R["chimney_cap"], R["pot"], pots=c.get("pots", 2))
	m.pop(old)
	# cross wing: local ridge along X, rotated so it runs along world Y
	Lw, Dw, cx, y0w, y1w = wg["D"], wg["W"], wg["cx"], wg["y0"], wg["y1"]
	cyw = (y0w + y1w) / 2
	old = m.push(P.place(cx, cyw, 90))
	Lw = y1w - y0w
	P.block_walls(m, Lw, Dw, R["wall"], plinth=R.get("plinth"), gable="x", eave=wg["eave"],
				  ridge_under=wg["ridge_top"] - tr, sides=("-y", "+y", "-x"))
	P.gable_roof(m, Lw, Dw, wg["eave"], wg["ridge_top"], wg.get("ov_end", 0.3), wg.get("ov_y", 0.3), R["roof"],
				 R["verge"], R["soffit"], tr=tr, ridge=R["ridge"], ends=(True, False), gutter=R["gutter"])
	m.pop(old)
	# wing facades in world frame
	hxw = Dw / 2
	facade(m, P.Wall((cx - hxw, y0w, 0), (0, -1, 0)), p.get("wing_front", []), R)
	facade(m, P.Wall((cx + hxw, y0w, 0), (1, 0, 0)), p.get("wing_right", []), R)
	# low lean-to in the front-left corner
	lt = p["lean_to"]
	x0, x1 = lt["x"]
	ya, yb = lt["y"]  # ya = outer (front) wall, yb = against the main block
	z_hi, z_lo, ov = lt["z_hi"], lt["z_lo"], lt.get("ov", 0.3)
	slope = (z_hi - z_lo) / (yb - ya + ov)
	z_at = lambda y: z_hi - 0.14 - slope * (yb - y)
	poly = [(ya, 0.0), (yb, 0.0), (yb, z_at(yb)), (ya, z_at(ya))]
	m.prism(poly, (x0, 0, 0), (0, 1, 0), (0, 0, 1), (x1 - x0, 0, 0), R["wall"], cap0=R["wall"], cap1=None,
			skip_edges=(0, 1, 2))
	P.mono_roof(m, x0 - lt.get("ov_x", 0.3), x1, ya - ov, yb + 0.2, z_lo, z_hi + slope * 0.2, lt["roof"],
				R["verge"], R["soffit"], tr=0.12)
	# roll-roofing seams (wood battens) down the felt slope every ~0.9 m, a flashing strip along the top
	ylo, yhi = ya - ov, yb + 0.2
	zt = lambda y: z_lo + slope * (y - ylo)
	n_s = int((x1 - x0 + lt.get("ov_x", 0.3)) / 0.9)
	for i in range(1, n_s + 1):
		x = x0 - lt.get("ov_x", 0.3) + i * (x1 - x0 + lt.get("ov_x", 0.3)) / (n_s + 1)
		a0, a1 = (x - 0.03, ylo + 0.02, zt(ylo + 0.02)), (x - 0.03, yhi - 0.25, zt(yhi - 0.25))
		b0, b1 = (x + 0.03, ylo + 0.02, zt(ylo + 0.02)), (x + 0.03, yhi - 0.25, zt(yhi - 0.25))
		up = (0, 0, 0.04)
		m.face([G.add(a0, up), G.add(b0, up), G.add(b1, up), G.add(a1, up)], R["timber"])
		m.face([a0, G.add(a0, up), G.add(a1, up), a1], R["timber"])
		m.face([b1, G.add(b1, up), G.add(b0, up), b0], R["timber"])
	m.box(((x0 - lt.get("ov_x", 0.3) + x1) / 2, yhi - 0.18, zt(yhi - 0.18) + 0.02), (x1 - x0 + lt.get("ov_x", 0.3), 0.3, 0.05),
		  R["zinc_flash"])
	facade(m, P.Wall((x0, ya, 0), (0, -1, 0)), lt.get("items", []), R)
	if R.get("plinth"):
		m.box(((x0 + x1) / 2, ya - 0.017, 0.2), (x1 - x0 + 0.03, 0.035, 0.4), R["plinth"])
	return {"Body": m}


# ------------------------------------------------------------------------------------------------ ruin
def house_ruin(spec, p):
	"""Shell-damaged house: thick broken walls with real openings, both gables still standing to 4.5-5 m (the left one
	with its chimney), a remnant of the roof with bare rafters, a fallen roof section, rubble heaps of stone, brick and
	plaster debris and charred beams, all inside the footprint."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	L, D, eave, ridge = p["L"], p["D"], p["eave"], p["ridge_top"]
	t = 0.45
	hx, hy = L / 2, D / 2
	tr = 0.2
	k = (ridge - eave - tr) / hy
	gz = lambda y: ridge - tr - k * abs(y)  # gable top (roof underside) at y
	sd = p.get("seed", 7)
	W, Br = R["wall"], R["broken"]
	In = R["interior"]
	# the long walls butt between the full-depth gables (clip): no coplanar corner faces
	clip = (t, L - t)
	front = P.Wall((-hx, -hy, 0), (0, -1, 0))
	segs = [
		[(0, 0), (1.05, 0), (1.05, 3.2), (0.6, 3.3), (0, eave)],
		[(1.05, 0), (2.05, 0), (2.05, 0.85), (1.05, 0.85)],
		[(2.05, 0), (3.5, 0), (3.5, 2.4)] + [(2.9, 3.0), (2.05, 2.7)],
		[(4.6, 0), (5.6, 0), (5.6, 0.85), (4.6, 0.85)],
		[(5.6, 0), (7.3, 0), (7.3, 1.2), (6.7, 1.9), (6.1, 1.55), (5.6, 2.3)],
		[(8.3, 0), (9.6, 0), (9.6, 0.6), (8.9, 1.05), (8.3, 0.7)],
		[(9.6, 0), (L, 0), (L, 2.6), (10.6, 1.6), (10.1, 1.3)],
	]
	P.ruin_wall(m, front, segs, t, W, In, Br, clip=clip)
	# left gable (-X) standing to the roof line with a chimney
	left = P.Wall((-hx, hy, 0), (-1, 0, 0))
	P.ruin_wall(m, left, [[(0, 0), (D * 0.36, 0), (D * 0.36, 0.95), (D * 0.36 + 0.9, 0.95),
						   (D * 0.36 + 0.9, 0)] + [(D, 0), (D, eave - 0.1), (D * 0.5 + 0.35, gz(0.35)),
												   (D * 0.5 - 0.2, gz(0.2)), (1.1, gz(hy - 1.1) - 0.35),
												   (0.45, eave - 0.35), (0, eave - 0.15)]], t, W, In, Br)
	P.chimney(m, -hx + 0.55, 0.0, 1.0, H, 0.75, 0.6, R["chimney"], R["chimney_cap"], R["pot"], pots=1)
	# back wall (+Y): standing to the eave over most of its length
	back = P.Wall((hx, hy, 0), (0, 1, 0))
	P.ruin_wall(m, back, [
		[(0, 0), (1.6, 0), (1.6, 2.6), (1.1, 3.1), (0.5, 2.9), (0, eave)],
		[(2.6, 0), (4.5, 0), (4.5, 2.9), (3.9, 3.3), (3.1, 2.8), (2.6, 3.1)],
		[(5.5, 0), (L - 1.2, 0), (L - 1.2, eave), (L - 3.0, eave - 0.25), (L - 4.2, eave - 0.75), (5.5, 2.4)],
		[(L - 1.2, 0), (L, 0), (L, eave), (L - 1.2, eave)],
	], t, W, In, Br, clip=clip)
	# right gable (+X): shot through, a jagged peak to ~4.6 m with a window hole
	right = P.Wall((hx, -hy, 0), (1, 0, 0))
	P.ruin_wall(m, right, [
		[(0, 0), (D * 0.3, 0), (D * 0.3, 1.0), (D * 0.3 + 0.9, 1.0), (D * 0.3 + 0.9, 0), (D, 0), (D, eave - 0.3),
		 (D - 1.3, eave + 0.3), (D * 0.56, gz(0.06 * D) - 0.35), (D * 0.47, gz(0.03 * D) - 1.1), (D * 0.36, eave + 0.5),
		 (1.0, eave - 0.5), (0, eave - 1.1)],
	], t, W, In, Br)
	# remaining roof over the left end: slab from the gable to x = xr, rafters beyond
	xr = p.get("roof_keep_x", -2.6)
	old = m.push(P.place((-hx + xr) / 2, 0))
	Lk = xr + hx
	top, bot, Y0 = P.gable_roof(m, Lk, D, eave, ridge, 0.3, (fy - D) / 2, R["roof"], R["verge"], R["soffit"], tr=tr,
								ridge=R["ridge"], ends=(True, False))
	m.pop(old)
	Rr = G.rng(sd)
	for i, x in enumerate([xr + 0.5, xr + 1.1, xr + 1.7, xr + 2.4]):
		for sy in (-1, 1):
			ln = hy * (1.0 - 0.28 * i - 0.25 * Rr.random()) * (1 if sy < 0 else 0.8)
			y_a, y_b = 0.0, sy * ln
			a = (x, y_a, bot(y_a) - 0.08)
			b = (x, y_b, bot(y_b) - 0.08)
			d = G.sub(b, a)
			cen = G.lerp(a, b, 0.5)
			ang = math.degrees(math.atan2(d[2], d[1]))
			old = m.push(G.translate(cen) @ G.rotate((1, 0, 0), ang))
			m.box((0, 0, 0), (0.12, G.length(d), 0.16), R["char"])
			m.pop(old)
	m.box((xr + 1.2, 0, ridge - tr - 0.12), (2.6, 0.16, 0.18), R["char"])
	# fallen roof section leaning into the house (front right)
	old = m.push(G.translate((2.6, -1.4, 0)) @ G.rotate((0, 0, 1), 8) @ G.rotate((1, 0, 0), -24))
	m.slab([(-1.9, -1.2, 1.15), (1.9, -1.2, 1.15), (1.9, 1.3, 1.15), (-1.9, 1.3, 1.15)], 0.16, R["roof"], R["verge"])
	m.pop(old)
	# rubble: rough low heaps covered in chunky stone / brick / plaster debris and broken tiles
	box = (-fx / 2 + 0.05, -fy / 2 + 0.05, fx / 2 - 0.05, fy / 2 - 0.05)
	heaps = [((2.5, 0.3), 3.2, 3.4, 1.3, 12), ((-2.2, -0.6), 2.5, 2.5, 0.85, 10), ((4.8, -4.2), 1.5, 0.8, 0.5, 8),
			 ((-3.4, -4.3), 1.2, 0.7, 0.35, 8), ((5.0, 1.8), 0.9, 1.9, 0.8, 8)]
	for k_, (c, rx, ry, h, segs_) in enumerate(heaps):
		m.mound((c[0], c[1], 0), rx, ry, h, R["rubble"], sd + 1 + k_, rings=4, segs=segs_, rough=0.45, lo_box=box)
	Rb = G.rng(sd + 9)
	kinds = [R["rubble_brick"], R["wall"], R["rubble_brick"], R["quoin"], R["interior"], R["roof"]]
	for i in range(60):
		c, rx, ry, h, _ = heaps[i % len(heaps)]
		a = Rb.random() * 2 * math.pi
		r = math.sqrt(Rb.random()) * 0.9
		x = c[0] + math.cos(a) * rx * r
		y = c[1] + math.sin(a) * ry * r
		x = min(max(x, box[0] + 0.3), box[2] - 0.3)
		y = min(max(y, box[1] + 0.3), box[3] - 0.3)
		z = h * (1 - r ** 1.6) * 0.85
		kind = kinds[i % len(kinds)]
		if kind == R["roof"]:
			s3 = (0.5 + 0.3 * Rb.random(), 0.35 + 0.2 * Rb.random(), 0.04)
		else:
			s3 = (0.25 + 0.35 * Rb.random(), 0.2 + 0.25 * Rb.random(), 0.14 + 0.16 * Rb.random())
		tilt = min(1.0, z / 0.45)  # flat on bare ground, tumbled on the heaps
		o = m.push(G.translate((x, y, z + s3[2] * 0.5)) @ G.rotate((0, 0, 1), Rb.random() * 180) @
				   G.rotate((1, 0, 0), (Rb.random() * 50 - 25) * tilt) @ G.rotate((0, 1, 0), (Rb.random() * 40 - 20) * tilt))
		m.box((0, 0, 0), s3, kind, bevel=0.03 if (kind != R["roof"] and i % 3 == 0) else 0.0)
		m.pop(o)
	# charred beams in the rubble
	for c, rz, rx, l in (((1.2, 0.8, 1.0), 25, 18, 3.6), ((3.6, 1.6, 0.9), -40, -14, 3.0), ((-0.6, -1.9, 0.55), 70, 10, 2.6)):
		old = m.push(G.translate(c) @ G.rotate((0, 0, 1), rz) @ G.rotate((0, 1, 0), rx))
		m.box((0, 0, 0), (l, 0.18, 0.2), R["char"])
		m.pop(old)
	for i, (x, y) in enumerate(((3.9, -4.7), (4.3, -4.55), (-0.2, -4.75), (1.7, -4.8), (5.5, -3.2))):
		m.box((x, y, 0.12), (0.45, 0.3, 0.24), R["quoin"], bevel=0.04)
	return {"Body": m}


# ------------------------------------------------------------------------------------------------ barn and shed
def barn(spec, p):
	"""Normandy barn: stone base course, vertical weathered boards, big cart doors, hay-loft door in the gable,
	tiled gable roof with a ridge ventilator; timber posts at the corners."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	L, D, eave, ridge = p["L"], p["D"], p["eave"], p["ridge_top"]
	tr = 0.22
	ovx = (fx - L) / 2
	cy = p.get("cy", 0.0)
	ovy = fy / 2 + cy - D / 2
	has_lt = "lean_to" in p
	sides = ("-y", "-x", "+x") if has_lt else ("-y", "+y", "-x", "+x")
	old0 = m.push(P.place(0, cy))
	P.block_walls(m, L, D, R["wall"], gable="x", eave=eave, ridge_under=ridge - tr, sides=sides)
	top, bot, Y0 = P.gable_roof(m, L, D, eave, ridge, ovx, ovy, R["roof"], R["verge"], R["soffit"], tr=tr,
								ridge=R["ridge"])
	hx, hy = L / 2, D / 2
	# stone base course (proud ring)
	bh = p.get("base_h", 1.1)
	sys_ = (-1,) if has_lt else (-1, 1)
	for sy in sys_:
		m.box((0, sy * (hy + 0.03), bh / 2), (L + 0.12, 0.08, bh), R["base"], skip=("+y" if sy < 0 else "-y",))
	for sx in (-1, 1):
		m.box((sx * (hx + 0.03), 0, bh / 2), (0.08, D + 0.12, bh), R["base"], skip=("+x" if sx < 0 else "-x",))
	# timber posts / braces on the long walls
	for sy in sys_:
		for x in p.get("posts_x", []):
			m.box((x, sy * (hy + 0.06), (bh + eave) / 2), (0.22, 0.08, eave - bh), R["timber"], skip=("+y" if sy < 0 else "-y",))
		m.box((0, sy * (hy + 0.06), eave - 0.12), (L, 0.08, 0.22), R["timber"], skip=("+y" if sy < 0 else "-y",))
	for sx in (-1, 1):
		for sy in (-1, 1):
			m.box((sx * (hx - 0.05), sy * (hy - 0.05), eave / 2), (0.3, 0.3, eave), R["timber"], bevel=0.03)
	S = win_surfs(R, R["shutter"])
	S["door"] = R["barn_door"]
	front = P.Wall((-hx, -hy - 0.06, 0), (0, -1, 0))
	for d in p.get("doors", []):
		P.door(m, front, d["s"], d["w"], d["h"], S, step=False, double=d.get("double", False))
	back = P.Wall((hx, hy + 0.06, 0), (0, 1, 0))
	for d in p.get("back_doors", []):
		P.door(m, back, d["s"], d["w"], d["h"], S, step=False, double=d.get("double", False))
	# hay-loft doors in both gables
	for sx in (-1, 1):
		wall = P.Wall((sx * hx, -sx * hy, 0), (sx, 0, 0))
		old = m.push(wall.xf())
		s = hy
		zb = eave + 0.15
		m.box((s, -0.03, zb + 0.6), (1.5, 0.06, 1.2), R["barn_door"], skip=("+y",))
		m.box((s, -0.06, zb - 0.06), (1.8, 0.1, 0.12), R["timber"], skip=("+y",))
		m.box((s, -0.06, zb + 1.27), (1.8, 0.1, 0.12), R["timber"], skip=("+y",))
		# small vent slots below
		for ds in (-1.8, 1.8):
			m.box((s + ds, -0.02, 1.9), (0.14, 0.04, 0.7), R["glass"], skip=("+y",))
		m.pop(old)
	# gable timber framing: two posts, a tie beam at the eave and two braces per gable end
	for sx in (-1, 1):
		wall = P.Wall((sx * hx, -sx * hy, 0), (sx, 0, 0))
		old = m.push(wall.xf())
		for ds in (-0.3 * D, 0.3 * D):
			zt = top(ds) - tr - 0.05
			m.box((hy + ds, -0.05, (bh + zt) / 2), (0.2, 0.08, zt - bh), R["timber"], skip=("+y",))
		m.box((hy, -0.06, eave - 0.1), (D - 0.1, 0.08, 0.2), R["timber"], skip=("+y",))
		for sg in (-1, 1):
			a, b = (hy + sg * 0.3 * D, bh + 0.1), (hy + sg * 0.47 * D, eave - 0.2)
			ln = math.hypot(b[0] - a[0], b[1] - a[1])
			ang = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
			o2 = m.push(G.translate(((a[0] + b[0]) / 2, -0.05, (a[1] + b[1]) / 2)) @ G.rotate((0, 1, 0), -ang))
			m.box((0, 0, 0), (ln, 0.07, 0.18), R["timber"], skip=("+y",))
			m.pop(o2)
		m.pop(old)
	# rafter ends under the street-side eave overhang
	n_r = int(L / 0.9)
	for i in range(n_r + 1):
		x = -L / 2 + 0.15 + i * (L - 0.3) / n_r
		yb = -hy - ovy + 0.06
		zb = bot(yb) + 0.02
		m.box((x, (yb - hy) / 2, zb - 0.06), (0.1, abs(-hy - yb), 0.12), R["timber"], skip=("+y",))
	# repaired patch of newer tiles on the street slope (reads from above)
	for (px0, px1, y0, y1) in p.get("roof_patches", []):
		pts = [(px0, y0, top(y0) + 0.025), (px1, y0, top(y0) + 0.025), (px1, y1, top(y1) + 0.025), (px0, y1, top(y1) + 0.025)]
		m.slab(pts, 0.03, R["roof_patch"], R["roof_patch"])
	# ridge ventilator
	vx = p.get("vent_x", 2.0)
	zt = top(0)
	m.box((vx, 0, zt - 0.1 + 0.25), (1.0, 0.9, 0.5), R["timber"], skip=("-z",))
	old = m.push(G.translate((vx, 0, 0)))
	P.gable_roof(m, 1.0, 0.9, zt + 0.35, H, 0.15, 0.15, R["roof"], R["verge"], R["soffit"], tr=0.08)
	m.pop(old)
	m.pop(old0)
	if has_lt:
		lean_to(m, p["lean_to"], fx, fy, R)
		m.box((0, p["lean_to"]["y"][1] + 0.03, bh / 2 * 0.8), (L + 0.12, 0.08, bh * 0.8), R["base"], skip=("-y",))
	return {"Body": m}


def barn_shed(spec, p):
	"""Long open-fronted cart shed (aspect > 2.5): plank back and end walls, posts along the open side, rusty
	corrugated-iron mono roof falling to the open side; hay bales, a cart and a log pile inside."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]  # long side along Y
	H = p["height_m"]
	Lw = fy - 0.3  # walls along Y
	Dw = fx - 0.3  # depth along X
	z_hi, z_lo = H - 0.02, p.get("z_lo", 2.55)
	# local frame: long axis = local X, back wall (high) at local +Y, open side at local -Y; rotate +90 -> local X to
	# world Y, local +Y to world -X
	old = m.push(G.rotate((0, 0, 1), 90))
	hx, hy = Lw / 2, Dw / 2
	slope = (z_hi - z_lo) / fx
	ztop = lambda y: z_lo + slope * (y + fx / 2)  # roof top at local y
	# back wall + end walls (planks): prism along local X with the end trapezoids as caps
	poly = [(-hy + 0.35, 0.0), (hy, 0.0), (hy, ztop(hy) - 0.14), (-hy + 0.35, ztop(-hy + 0.35) - 0.14)]
	m.prism(poly, (-hx, 0, 0), (0, 1, 0), (0, 0, 1), (Lw, 0, 0), R["wall"], cap0=R["wall"], cap1=R["wall"],
			skip_edges=(0, 2, 3))
	# inner face of the back wall seen through the open front
	m.face([(hx, hy - 0.05, 0), (-hx, hy - 0.05, 0), (-hx, hy - 0.05, ztop(hy) - 0.15), (hx, hy - 0.05, ztop(hy) - 0.15)],
		   R["interior_wood"])
	# open front: posts and a top beam
	n = p.get("bays", 4)
	for i in range(n + 1):
		x = -hx + 0.1 + i * (Lw - 0.2) / n
		m.box((x, -hy + 0.12, (ztop(-hy) - 0.14) / 2), (0.2, 0.2, ztop(-hy) - 0.14), R["timber"], bevel=0.025)
	m.box((0, -hy + 0.12, ztop(-hy) - 0.25), (Lw, 0.22, 0.2), R["timber"])
	# roof
	P.mono_roof(m, -fy / 2, fy / 2, -fx / 2, fx / 2, z_lo, z_hi, R["roof"], R["verge"], R["soffit"], tr=0.1)
	# contents: hay bales, a cart, logs
	Rr = G.rng(p.get("seed", 11))
	for i in range(4):
		for j in range(2):
			for kz in range(3 - (i % 2)):
				m.box((-hx + 0.7 + i * 1.1, hy - 0.5 - j * 0.6, 0.22 + kz * 0.44), (1.0, 0.5, 0.42), R["hay"],
					  bevel=0.05)
	# cart (body + two wheels + shafts)
	cx = 1.6
	m.box((cx, -0.1, 0.95), (2.6, 1.6, 0.5), R["cart"], bevel=0.03)
	for sy in (-1, 1):
		m.cyl((cx, sy * 0.88, 0.62), (cx, sy * 0.98, 0.62), 0.6, 10, R["wheel"], caps=(True, True))
	m.box((cx - 2.0, -0.55, 0.75), (1.6, 0.08, 0.08), R["timber"])
	m.box((cx - 2.0, 0.35, 0.75), (1.6, 0.08, 0.08), R["timber"])
	# log pile at the far end
	for kz in range(3):
		for j in range(4 - kz):
			m.box((hx - 1.2, -0.9 + j * 0.42 + kz * 0.21, 0.2 + kz * 0.36), (1.9, 0.38, 0.36), R["logs"], bevel=0.08)
	m.pop(old)
	return {"Body": m}


# ------------------------------------------------------------------------------------------------ HQ
def hq(spec, p):
	"""Command post: two-storey stone farmhouse with a hipped slate roof, sandbagged ground-floor windows and door,
	sandbag breastwork round the front yard, radio mast; TeamMarker = air-recognition panel on the front roof slope +
	flag; Wreck = burnt-out shell with rubble."""
	R = roles(spec, p)
	body = G.Mesh("Body")
	team = G.Mesh("TeamMarker")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	L, D, cy, eave, ridge = p["L"], p["D"], p["cy"], p["eave"], p["ridge_top"]
	ov = (fx - L) / 2
	hx, hy = L / 2, D / 2
	m = body
	old = m.push(P.place(0, cy))
	P.block_walls(m, L, D, R["wall"], plinth=R.get("plinth"), plinth_h=0.55, gable=None, eave=eave)
	top, ze = P.hip_roof(m, L, D, eave, ridge, ov, R["roof"], R["verge"], ridge=R["ridge"])
	P.quoins(m, L, D, 0.55, eave - 0.05, R["quoin"], course=0.34, long=0.55, short=0.3)
	# string course between the floors
	for sy in (-1, 1):
		m.box((0, sy * (hy + 0.03), 2.95), (L + 0.08, 0.06, 0.16), R["sill"], skip=("+y" if sy < 0 else "-y",))
	for sx in (-1, 1):
		m.box((sx * (hx + 0.03), 0, 2.95), (0.06, D + 0.08, 0.16), R["sill"], skip=("+x" if sx < 0 else "-x",))
	front = P.Wall((-hx, -hy, 0), (0, -1, 0))
	back = P.Wall((hx, hy, 0), (0, 1, 0))
	left = P.Wall((-hx, hy, 0), (-1, 0, 0))
	right = P.Wall((hx, -hy, 0), (1, 0, 0))
	facade(m, front, p["front"], R)
	facade(m, back, p["back"], R)
	facade(m, left, p["sides"], R)
	facade(m, right, p["sides"], R)
	# sandbags filling the ground-floor windows of the front
	old2 = m.push(front.xf())
	for it in p["front"]:
		if it[0] == "w" and it[2] < 1.5:
			s, z0, w, h = it[1], it[2], it[3], it[4]
			m.box((s, -0.2, z0 + h * 0.42), (w + 0.5, 0.42, h * 0.84 + 0.1), R["sandbag"], bevel=0.07)
	m.pop(old2)
	for c in p.get("chimneys", []):
		P.chimney(m, c["x"], c.get("y", 0), ridge - 0.6, c["top"], 0.75, 0.6, R["chimney"], R["chimney_cap"],
				  R["pot"], pots=2)
	# team: air-recognition panel on the front (-Y) roof slope
	kk = (ridge - eave) / hy
	pw, pd = p.get("panel_w", 4.0), p.get("panel_d", 1.7)
	y_mid = -hy * 0.45
	zr = ze + kk * (hy + ov)

	def roof_z(y):
		return zr - kk * abs(y) + 0.05

	def panel(u, v):
		x = (u - 0.5) * pw
		y = y_mid + (v - 0.5) * pd
		sag = 0.03 * math.sin(math.pi * u) * math.sin(math.pi * v)
		return (x, y, roof_z(y) - sag)

	m.pop(old)
	old = team.push(P.place(0, cy))
	team.grid(panel, 3, 2, R["team"], thick=0.03)
	team.pop(old)
	# front yard: sandbag breastwork (textured blocks with a rounded top), gap for the path
	yb = cy - hy
	yf = -fy / 2 + 0.35
	sh = p.get("sandbag_h", 1.3)
	for x0, x1 in ((-fx / 2 + 0.35, -1.1), (0.9, fx / 2 - 0.35)):
		m.box(((x0 + x1) / 2, yf, sh / 2), (x1 - x0, 0.7, sh), R["sandbag_wall"], bevel=0.12)
	for sx in (-1, 1):
		m.box((sx * (fx / 2 - 0.35), (yf + yb) / 2 - 0.05, sh / 2), (0.7, yb - yf - 0.1, sh), R["sandbag_wall"],
			  bevel=0.12)
	# blast wall in front of the door
	m.box((0.0, yb - 1.25, 0.8), (2.6, 0.6, 1.6), R["sandbag_wall"], bevel=0.12)
	# crates / jerrycans in the yard
	for i, (x, y, s) in enumerate(((-3.6, yb - 1.0, (1.2, 0.7, 0.6)), (-3.5, yb - 1.0, (1.0, 0.6, 0.5)),
								   (3.2, yb - 0.9, (0.9, 0.9, 0.7)), (4.15, yb - 0.75, (0.6, 0.6, 0.5)))):
		z = 0.6 if i == 1 else 0.0
		P.crate(m, (x, y, z), s, R["crate"], lid=R["crate_lid"])
	# radio mast (front right corner), on a sandbag foot, with two yards
	mx, my = fx / 2 - 0.75, -fy / 2 + 0.85
	m.box((mx, my, 0.3), (0.8, 0.8, 0.6), R["sandbag_wall"], bevel=0.1)
	m.box((mx, my, (0.6 + H) / 2), (0.14, 0.14, H - 0.6), R["mast"])
	for z, w in ((H - 0.5, 1.4), (H - 1.3, 1.0)):
		m.box((mx - 0.0, my, z), (w, 0.06, 0.06), R["mast"])
	for dx, dy in ((-2.2, 0.0), (0.0, 2.6)):
		a = (mx, my, H - 1.5)
		b = (mx + dx, my + dy, 0.0)
		d = G.sub(b, a)
		ln = G.length(d)
		ax = G.norm(G.cross((0, 0, 1), d))
		ang = math.degrees(math.acos(max(-1, min(1, -d[2] / ln))))
		old = m.push(G.translate(G.lerp(a, b, 0.5)) @ G.rotate(ax, -ang))
		m.box((0, 0, 0), (0.035, 0.035, ln), R["mast"])
		m.pop(old)
	# flag pole (Body) + flag (TeamMarker), front left
	fxp, fyp = -fx / 2 + 0.75, -fy / 2 + 0.85
	m.box((fxp, fyp, 0.3), (0.7, 0.7, 0.6), R["sandbag_wall"], bevel=0.1)
	m.box((fxp, fyp, (0.6 + H - 0.1) / 2), (0.1, 0.1, H - 0.7), R["pole"])
	flag(team, fxp + 0.05, fyp, H - 0.2, 1.6, 1.05, R["team"])
	return {"Body": body, "TeamMarker": team, "Wreck": hq_wreck(spec, p, R)}


def flag(m, x, y, z_top, w, h, surf, segs=4, wave=0.12):
	"""Flag hanging from a pole at (x, y), towards +X, slightly waved, thickness 3 cm."""
	pts_top = []
	for i in range(segs + 1):
		t = i / segs
		pts_top.append((x + t * w, y + wave * math.sin(t * math.pi * 1.5), z_top - 0.12 * t))
	for i in range(segs):
		a, b = pts_top[i], pts_top[i + 1]
		al, bl = (a[0], a[1], a[2] - h), (b[0], b[1], b[2] - h)
		m.face([a, al, bl, b], surf)  # side facing -Y
		off = (0, 0.03, 0)
		m.face([G.add(b, off), G.add(bl, off), G.add(al, off), G.add(a, off)], surf)
		m.face([a, b, G.add(b, off), G.add(a, off)], surf)
	e = pts_top[-1]
	m.face([e, (e[0], e[1], e[2] - h), (e[0], e[1] + 0.03, e[2] - h), (e[0], e[1] + 0.03, e[2])], surf)


def hq_wreck(spec, p, R):
	w = G.Mesh("Wreck")
	fx, fy = p["footprint_m"]
	L, D, cy, eave = p["L"], p["D"], p["cy"], p["eave"]
	hx, hy = L / 2, D / 2
	t = 0.5
	W, Br, In = R["wall_burnt"], R["broken"], R["interior_burnt"]
	old = w.push(P.place(0, cy))
	P.ruin_wall(w, P.Wall((-hx, -hy, 0), (0, -1, 0)), [
		[(0, 0), (1.6, 0), (1.6, 3.6), (1.0, 4.4), (0.4, 3.9), (0, 4.6)],
		[(2.8, 0), (4.7, 0), (4.7, 1.1), (4.0, 1.9), (3.3, 1.4), (2.8, 2.5)],
		[(6.4, 0), (8.6, 0), (8.6, 2.9), (7.9, 2.2), (7.1, 3.1), (6.4, 2.6)],
		[(9.6, 0), (L, 0), (L, 4.2), (10.4, 3.3), (9.6, 3.7)],
	], t, W, In, Br, clip=(t, L - t))
	P.ruin_wall(w, P.Wall((-hx, hy, 0), (-1, 0, 0)), [
		[(0, 0), (D, 0), (D, 4.9), (D - 1.5, 4.1), (D - 2.7, 4.6), (3.0, 2.4), (1.6, 3.1), (0, 2.0)]], t, W, In, Br)
	P.ruin_wall(w, P.Wall((hx, hy, 0), (0, 1, 0)), [
		[(0, 0), (4.5, 0), (4.5, 2.2), (3.2, 3.4), (1.6, 2.6), (0, 4.0)],
		[(6.0, 0), (L, 0), (L, 3.4), (8.6, 4.4), (7.0, 2.8), (6.0, 3.0)]], t, W, In, Br, clip=(t, L - t))
	P.ruin_wall(w, P.Wall((hx, -hy, 0), (1, 0, 0)), [
		[(0, 0), (2.6, 0), (2.6, 1.8), (1.4, 2.6), (0, 3.6)],
		[(3.6, 0), (D, 0), (D, 3.9), (5.6, 3.0), (4.4, 1.6), (3.6, 1.9)]], t, W, In, Br)
	box = (-fx / 2 + 0.05, -fy / 2 + 0.05, fx / 2 - 0.05, fy / 2 - 0.05)
	w.mound((0.5, 0.2, 0), 4.6, 3.4, 2.1, R["rubble_burnt"], 31, rings=4, segs=12, lo_box=(-hx, -hy, hx, hy))
	w.mound((-3.2, -2.6, 0), 2.0, 1.4, 0.8, R["rubble_burnt"], 32, rings=3, segs=8, lo_box=(-hx - 0.4, -hy - 1.6, hx, hy))
	# collapsed roof slab pieces
	for c, rz, rx, s in (((2.6, 1.2, 1.7), 12, 28, (3.6, 2.6)), ((-2.6, 0.8, 1.4), -18, -22, (3.0, 2.4))):
		o = w.push(G.translate(c) @ G.rotate((0, 0, 1), rz) @ G.rotate((1, 0, 0), rx))
		w.slab([(-s[0] / 2, -s[1] / 2, 0), (s[0] / 2, -s[1] / 2, 0), (s[0] / 2, s[1] / 2, 0), (-s[0] / 2, s[1] / 2, 0)],
			   0.16, R["roof_burnt"], R["char"])
		w.pop(o)
	for c, rz, ry, l in (((0.0, 1.5, 2.3), 15, 12, 4.2), ((-1.0, -0.6, 1.6), -55, -20, 3.4),
						 ((3.4, -1.6, 1.0), 80, 15, 3.0)):
		o = w.push(G.translate(c) @ G.rotate((0, 0, 1), rz) @ G.rotate((0, 1, 0), ry))
		w.box((0, 0, 0), (l, 0.2, 0.22), R["char"])
		w.pop(o)
	w.pop(old)
	# sandbag breastwork, collapsed low
	yb = cy - hy
	yf = -fy / 2 + 0.4
	for x0, x1, h in ((-fx / 2 + 0.4, -2.6, 0.8), (-2.0, -1.1, 0.45), (0.9, 3.0, 0.7), (3.6, fx / 2 - 0.4, 0.9)):
		w.box(((x0 + x1) / 2, yf, h / 2), (x1 - x0, 0.8, h), R["sandbag_wall_burnt"], bevel=0.14)
	for sx in (-1, 1):
		w.box((sx * (fx / 2 - 0.4), (yf + yb) / 2, 0.35), (0.8, yb - yf - 0.3, 0.7), R["sandbag_wall_burnt"], bevel=0.14)
	# fallen mast across the yard
	o = w.push(G.translate((1.2, -fy / 2 + 2.2, 0.45)) @ G.rotate((0, 0, 1), 12) @ G.rotate((0, 1, 0), -4))
	w.box((0, 0, 0), (7.0, 0.14, 0.14), R["mast"])
	w.box((-3.0, 0, 0.0), (0.06, 1.3, 0.06), R["mast"])
	w.pop(o)
	w.box((fx / 2 - 0.75, -fy / 2 + 0.85, 0.3), (0.8, 0.8, 0.6), R["sandbag_wall_burnt"], bevel=0.1)
	w.box((-fx / 2 + 0.75, -fy / 2 + 0.85, 0.3), (0.7, 0.7, 0.6), R["sandbag_wall_burnt"], bevel=0.1)
	w.box((-fx / 2 + 0.75, -fy / 2 + 0.85, 1.6), (0.1, 0.1, 2.0), R["pole"])
	return w


# ------------------------------------------------------------------------------------------------ depot
def depot(spec, p):
	"""Supply yard as one compact block: tarp-covered crate stack at the back, crate stacks and fuel drums in front,
	jerrycan stacks, a camouflage net on a pole over the drum side; TeamMarker = pennant + cloth panel on the tarp."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	team = G.Mesh("TeamMarker")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	hx, hy = fx / 2, fy / 2
	Rr = G.rng(p.get("seed", 5))
	# back: tarp over a crate stack, x [-2.85, 1.3], y [-0.2, 2.85], top 2.7
	tx0, tx1, ty0, ty1, tz = -hx + 0.15, 1.3, -0.3, hy - 0.15, p.get("tarp_top", 2.75)
	# the crate stack under the tarp: only its sides below the hem show, so one box (no top)
	m.box(((tx0 + tx1) / 2, (ty0 + ty1) / 2, 0.35), (tx1 - tx0 - 0.2, ty1 - ty0 - 0.2, 0.7), R["crate_stack"],
		  skip=("+z",))

	def tarp(u, v):
		x = tx0 + u * (tx1 - tx0)
		y = ty0 + v * (ty1 - ty0)
		ex = min(u, 1 - u)
		ey = min(v, 1 - v)
		e = min(ex * (tx1 - tx0), ey * (ty1 - ty0))
		z = tz - 0.06 * math.sin(u * math.pi * 4) ** 2 * (1 if 0.1 < u < 0.9 else 0)
		if e < 0.01:
			z = 0.55
		elif e < 0.3:
			z = tz - 0.25 + 0.25 * (e / 0.3)
		return (x, y, z)

	m.grid(tarp, 8, 6, R["tarp"], thick=0.0, inside=((tx0 + tx1) / 2, (ty0 + ty1) / 2, 0.3))
	# tie-down ropes over the tarp, down to the ground at the front and back hem
	for x in (tx0 + 0.7, tx0 + 2.0, tx1 - 0.7):
		pts = [tarp((x - tx0) / (tx1 - tx0), v / 6) for v in range(7)]
		for a, b in zip(pts[:-1], pts[1:]):
			a2, b2 = G.add(a, (0, 0, 0.03)), G.add(b, (0, 0, 0.03))
			m.face([G.add(a2, (-0.035, 0, 0)), G.add(a2, (0.035, 0, 0)), G.add(b2, (0.035, 0, 0)), G.add(b2, (-0.035, 0, 0))],
				   R["rope"])
	# team cloth panel on the tarp top
	team.grid(lambda u, v: (tx0 + 0.9 + u * 2.0, ty0 + 0.9 + v * 1.3, tz + 0.03), 2, 1, R["team"], thick=0.02)
	# front right: fuel drums (2 x 4 standing, 3 on top), front of the tarp
	dr = 0.29
	for i in range(4):
		for j in range(2):
			x = 1.55 + j * 0.62 + 0.3
			y = -hy + 0.45 + i * 0.63
			m.cyl((x, y, 0.0), (x, y, 0.88), dr, 8, R["drum"], cap_surf=R["drum_top"])
			m.box((x, y, 0.3), (dr * 2.04, dr * 0.5, 0.04), R["drum_band"]) if False else None
	for i in range(3):
		x = 1.85
		y = -hy + 0.76 + i * 0.63
		m.cyl((x + 0.31, y, 0.88), (x + 0.31, y, 1.76), dr, 8, R["drum"], cap_surf=R["drum_top"])
	# drums along the right side behind
	for i in range(3):
		y = 0.2 + i * 0.63 + 0.3
		m.cyl((hx - 0.35, y, 0.0), (hx - 0.35, y, 0.88), dr, 8, R["drum_alt"], cap_surf=R["drum_top"])
		m.cyl((hx - 0.97, y, 0.0), (hx - 0.97, y, 0.88), dr, 8, R["drum"], cap_surf=R["drum_top"])
	# front left: ammo / ration crate stacks of different heights + jerrycan stacks
	stacks = [((-2.35, -2.35), (1.0, 0.75), 4), ((-1.25, -2.35), (1.0, 0.75), 3), ((-2.35, -1.45), (1.0, 0.8), 3),
			  ((-1.25, -1.45), (1.0, 0.8), 2), ((-0.2, -2.4), (0.8, 0.6), 2)]
	for (x, y), (sx, sy), n in stacks:
		for k in range(n):
			jx = (Rr.random() - 0.5) * 0.06
			s = R["crate"] if (k + int(x * 3)) % 3 else R["crate_olive"]
			P.crate(m, (x + jx, y, k * 0.42), (sx, sy, 0.4), s, lid=R["crate_lid"] if s == R["crate"] else s)
	# jerrycans: 3 x 2 x 3 block of cans as a block with a can-pattern texture + loose cans
	for (x, y, n) in ((0.75, -2.45, 3), (0.75, -1.55, 2), (-0.1, -1.4, 2)):
		for k in range(n):
			m.box((x, y, k * 0.36 + 0.18), (0.72, 0.8, 0.34), R["jerrycan"], bevel=0.03)
	# camo net over the drum side, hung from a pole at (1.9, -0.6) to 3.75 m
	px, py = 1.9, -0.6
	pole_top = H - 0.25

	def net(u, v):
		x = 0.25 + u * (hx - 0.03 - 0.25)
		y = -hy + 0.03 + v * (hy - 0.03 + 0.6)
		dx, dy = (x - px), (y - py)
		r = math.sqrt(dx * dx + dy * dy)
		z = pole_top - 0.62 * r - 0.08 * math.sin(u * 7.0 + v * 5.0)
		ex = min(u, 1 - u, v, 1 - v)
		return (x, y, max(min(z, pole_top), 1.95 + 0.3 * (1 - ex) if ex > 0.01 else 1.75))

	m.grid(net, 6, 7, R["net"], thick=0.0, inside=(px, py, 0.5))
	m.box((px, py, pole_top / 2), (0.1, 0.1, pole_top), R["pole"])
	# corner poles holding the net
	for x, y in ((0.3, -hy + 0.1), (hx - 0.1, -hy + 0.1), (hx - 0.1, 0.55)):
		m.box((x, y, 0.9), (0.07, 0.07, 1.8), R["pole"])
	# flag pole (front left corner) + pennant (TeamMarker)
	fxp, fyp = -hx + 0.12, -hy + 0.12
	m.box((fxp, fyp, (H - 0.02) / 2), (0.08, 0.08, H - 0.02), R["pole"])
	pennant(team, fxp + 0.04, fyp, H - 0.12, 1.2, 0.65, R["team"])
	return {"Body": m, "TeamMarker": team, "Wreck": depot_wreck(spec, p, R)}


def pennant(m, x, y, z_top, w, h, surf):
	"""Triangular-ish swallow pennant, towards +X, 2 cm thick, slight wave."""
	n = 4
	top = [(x + w * i / n, y + 0.08 * math.sin(i / n * math.pi * 1.4), z_top - 0.05 * i / n) for i in range(n + 1)]
	bot = [(x + w * i / n, y + 0.08 * math.sin(i / n * math.pi * 1.4), z_top - h + (h * 0.42) * (i / n)) for i in range(n + 1)]
	off = (0, 0.025, 0)
	for i in range(n):
		m.face([top[i], bot[i], bot[i + 1], top[i + 1]], surf)
		m.face([G.add(top[i + 1], off), G.add(bot[i + 1], off), G.add(bot[i], off), G.add(top[i], off)], surf)
		m.face([top[i], top[i + 1], G.add(top[i + 1], off), G.add(top[i], off)], surf)
	m.face([top[-1], bot[-1], G.add(bot[-1], off), G.add(top[-1], off)], surf)


def depot_wreck(spec, p, R):
	w = G.Mesh("Wreck")
	fx, fy = p["footprint_m"]
	hx, hy = fx / 2, fy / 2
	# burnt, collapsed tarp heap
	w.mound((-0.8, 1.3, 0), 2.1, 1.5, 1.25, R["tarp_burnt"], 51, rings=3, segs=10, lo_box=(-hx, -hy, hx, hy))
	# charred crate remains
	for i, (x, y, z, s, rz) in enumerate(((-2.2, -2.2, 0, (1.0, 0.75, 0.4), 8), (-1.2, -2.3, 0, (1.0, 0.75, 0.35), -6),
										  (-2.3, -1.3, 0, (1.0, 0.8, 0.4), 15), (-2.2, -2.2, 0.4, (0.9, 0.7, 0.3), 25),
										  (0.6, -2.3, 0, (0.8, 0.7, 0.3), -20))):
		o = w.push(G.translate((x, y, z)) @ G.rotate((0, 0, 1), rz))
		P.crate(w, (0, 0, 0), s, R["crate_burnt"])
		w.pop(o)
	# drums: some standing scorched, some lying
	for x, y in ((2.1, -2.3), (2.65, -2.3), (2.1, -1.0), (2.65, 0.3)):
		w.cyl((x, y, 0), (x, y, 0.88), 0.29, 8, R["drum_burnt"], cap_surf=R["drum_burnt"])
	for c, rz in (((1.4, 0.9, 0.29), 30), ((0.4, -1.2, 0.29), -70), ((2.3, 1.9, 0.29), 95)):
		a = G.add(c, (-0.44 * math.cos(math.radians(rz)), -0.44 * math.sin(math.radians(rz)), 0))
		b = G.add(c, (0.44 * math.cos(math.radians(rz)), 0.44 * math.sin(math.radians(rz)), 0))
		w.cyl(a, b, 0.29, 8, R["drum_burnt"], cap_surf=R["drum_burnt"], caps=(True, True))
	w.mound((1.8, -0.5, 0), 1.2, 1.0, 0.35, R["rubble_burnt"], 52, rings=2, segs=8, lo_box=(-hx, -hy, hx, hy))
	# broken flag pole stub
	w.box((-hx + 0.12, -hy + 0.12, 0.8), (0.08, 0.08, 1.6), R["pole"])
	o = w.push(G.translate((-1.4, -hy + 0.5, 0.2)) @ G.rotate((0, 0, 1), 12) @ G.rotate((0, 1, 0), -4))
	w.box((0, 0, 0), (2.3, 0.08, 0.08), R["pole"])
	w.pop(o)
	return w


BUILDERS = {
	"house_gable": house_gable,
	"house_l": house_l,
	"house_ruin": house_ruin,
	"barn": barn,
	"barn_shed": barn_shed,
	"hq": hq,
	"depot": depot,
}


# ------------------------------------------------------------------------------------------------ optional sites
def supply(spec, p):
	"""Supply stack (front_01 'supply' site): a low tarp-covered stack of ammunition and ration boxes, open crate
	stacks, jerrycans and a few drums, one compact block; TeamMarker = pennant on a short pole."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	team = G.Mesh("TeamMarker")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	hx, hy = fx / 2, fy / 2
	Rr = G.rng(p.get("seed", 21))
	tx0, tx1, ty0, ty1, tz = -hx + 0.15, 0.6, -hy + 0.5, hy - 0.15, H - 0.45
	m.box(((tx0 + tx1) / 2, (ty0 + ty1) / 2, 0.3), (tx1 - tx0 - 0.2, ty1 - ty0 - 0.2, 0.6), R["crate_stack"], skip=("+z",))

	def tarp(u, v):
		x = tx0 + u * (tx1 - tx0)
		y = ty0 + v * (ty1 - ty0)
		e = min(min(u, 1 - u) * (tx1 - tx0), min(v, 1 - v) * (ty1 - ty0))
		z = tz - 0.05 * math.sin(u * math.pi * 3) ** 2
		if e < 0.01:
			z = 0.45
		elif e < 0.25:
			z = tz - 0.2 + 0.2 * (e / 0.25)
		return (x, y, z)

	m.grid(tarp, 6, 4, R["tarp"], inside=((tx0 + tx1) / 2, (ty0 + ty1) / 2, 0.3))
	for x in (tx0 + 0.6, tx1 - 0.6):
		pts = [tarp((x - tx0) / (tx1 - tx0), v / 4) for v in range(5)]
		for a, b in zip(pts[:-1], pts[1:]):
			a2, b2 = G.add(a, (0, 0, 0.03)), G.add(b, (0, 0, 0.03))
			m.face([G.add(a2, (-0.035, 0, 0)), G.add(a2, (0.035, 0, 0)), G.add(b2, (0.035, 0, 0)), G.add(b2, (-0.035, 0, 0))],
				   R["rope"])
	# open crate stacks in front of the tarp and on the right
	for (x, y), (sx, sy), n in (((-2.3, -1.6), (0.9, 0.6), 3), ((-1.3, -1.6), (0.9, 0.6), 2), ((-0.3, -1.6), (0.8, 0.6), 2),
								((1.2, 1.3), (0.9, 0.7), 4), ((1.2, 0.45), (0.9, 0.7), 3)):
		for k in range(n):
			jx = (Rr.random() - 0.5) * 0.06
			s = R["crate"] if (k + int(x * 3)) % 3 else R["crate_olive"]
			P.crate(m, (x + jx, y, k * 0.42), (sx, sy, 0.4), s, lid=R["crate_lid"] if s == R["crate"] else s)
	for (x, y, n) in ((2.3, 1.3, 3), (2.3, 0.45, 2)):
		for k in range(n):
			m.box((x, y, k * 0.36 + 0.18), (0.7, 0.75, 0.34), R["jerrycan"], bevel=0.03)
	for i, (x, y) in enumerate(((1.15, -1.45), (1.75, -1.45), (2.4, -1.45), (1.45, -0.9))):
		m.cyl((x, y, 0.0), (x, y, 0.88), 0.29, 8, R["drum"] if i % 2 == 0 else R["drum_alt"], cap_surf=R["drum_top"])
	fxp, fyp = -hx + 0.1, -hy + 0.1
	m.box((fxp, fyp, (H - 0.02) / 2), (0.07, 0.07, H - 0.02), R["pole"])
	pennant(team, fxp + 0.035, fyp, H - 0.1, 0.9, 0.5, R["team"])
	return {"Body": m, "TeamMarker": team}


def repair(spec, p):
	"""Field repair workshop (front_01 'repair' site): one deep plank workshop over the whole footprint, rusty
	corrugated-iron gable roof, windows in the long walls, open on the +X gable end (posts and a tie beam); inside a
	timber A-frame gantry with a chain hoist over an engine, a workbench, a spare engine on a stand, road wheels and
	drums. TeamMarker = pennant on a short pole on the closed gable."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	team = G.Mesh("TeamMarker")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	ov = 0.15
	L, D = fx - 2 * ov, fy - 2 * ov
	hx, hy = L / 2, D / 2
	eave, ridge = p.get("eave", 2.7), p.get("ridge_top", 3.45)
	tr = 0.12
	P.block_walls(m, L, D, R["wall"], gable="x", eave=eave, ridge_under=ridge - tr, sides=("-y", "+y", "-x"))
	top, bot, Y0 = P.gable_roof(m, L, D, eave, ridge, ov, ov, R["roof"], R["verge"], R["soffit"], tr=tr, ridge=R["ridge"])
	# inner faces of the walls (seen through the open end)
	iw = R["interior_wood"]
	m.face([(hx, hy - 0.04, 0), (-hx + 0.04, hy - 0.04, 0), (-hx + 0.04, hy - 0.04, eave), (hx, hy - 0.04, eave)], iw)
	m.face([(-hx + 0.04, -hy + 0.04, 0), (hx, -hy + 0.04, 0), (hx, -hy + 0.04, eave), (-hx + 0.04, -hy + 0.04, eave)], iw)
	m.face([(-hx + 0.04, hy - 0.04, 0), (-hx + 0.04, -hy + 0.04, 0), (-hx + 0.04, -hy + 0.04, eave),
			(-hx + 0.04, 0, bot(0) - 0.02), (-hx + 0.04, hy - 0.04, eave)], iw)
	# open +X end: corner posts, a middle post pair and the tie beam
	for y in (-hy + 0.1, -0.9, 0.9, hy - 0.1):
		m.box((hx - 0.1, y, eave / 2), (0.2, 0.2, eave), R["timber"], bevel=0.02)
	m.box((hx - 0.1, 0, eave - 0.12), (0.22, D, 0.24), R["timber"])
	# windows in the long walls
	facade(m, P.Wall((-hx, -hy, 0), (0, -1, 0)), p.get("front", []), R)
	facade(m, P.Wall((hx, hy, 0), (0, 1, 0)), p.get("back", []), R)
	# inside: A-frame gantry near the open end, engine on the hoist
	gx = hx - 1.6
	gh = eave - 0.3
	for sy_ in (-1, 1):
		for sx in (-1, 1):
			a = (gx, sy_ * 1.3, gh)
			b = (gx + sx * 0.7, sy_ * 1.3, 0.04)
			d = G.sub(b, a)
			ln = G.length(d)
			ang = math.degrees(math.atan2(d[0], -d[2]))
			o = m.push(G.translate(G.lerp(a, b, 0.5)) @ G.rotate((0, 1, 0), -ang))
			m.box((0, 0, 0), (0.14, 0.14, ln), R["timber"])
			m.pop(o)
	m.box((gx, 0, gh + 0.08), (0.18, 2.9, 0.18), R["mast"])
	m.box((gx, 0.2, gh - 0.45), (0.05, 0.05, 0.8), R["mast"])
	m.box((gx, 0.2, 0.95), (1.0, 0.8, 0.65), R["engine"], bevel=0.04)
	m.box((gx, 0.2, 0.3), (1.2, 1.0, 0.3), R["crate"], bevel=0.02)
	# workbench along the back wall, spare engine on a stand, wheel stack, drums
	m.box((-1.8, hy - 0.45, 0.45), (3.2, 0.7, 0.9), R["timber"], top=R["wood_weathered"], bevel=0.02)
	m.box((-3.0, -0.6, 0.55), (1.2, 0.9, 0.75), R["engine"], bevel=0.04)
	m.box((-3.0, -0.6, 0.08), (1.4, 1.0, 0.16), R["timber"])
	for kz in range(4):
		m.cyl((0.6, -hy + 0.7, kz * 0.2), (0.6, -hy + 0.7, kz * 0.2 + 0.18), 0.4, 10, R["wheel_steel"],
			  cap_surf=R["wheel_steel"])
	for i, (x, y) in enumerate(((-4.2, hy - 0.5), (-4.2, hy - 1.1), (1.6, hy - 0.5))):
		m.cyl((x, y, 0.0), (x, y, 0.88), 0.29, 8, R["drum"] if i % 2 else R["drum_alt"], cap_surf=R["drum_top"])
	# pennant pole on the ridge of the closed gable
	px = -hx + 0.25
	m.box((px, 0, (top(0) - 0.1 + H - 0.02) / 2), (0.06, 0.06, H - 0.02 - top(0) + 0.1), R["pole"])
	pennant(team, px + 0.03, 0, H - 0.06, 0.7, 0.36, R["team"])
	return {"Body": m, "TeamMarker": team}


def tower(spec, p):
	"""Observation tower (front_01 'observation' site): four splayed timber legs with X braces, a plank platform
	with a parapet at 7.4 m, a pyramid roof and a ladder. TeamMarker = pennant on the roof finial."""
	R = roles(spec, p)
	m = G.Mesh("Body")
	team = G.Mesh("TeamMarker")
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	b0 = min(fx, fy) / 2 - 0.15  # leg half-spread at the ground
	b1 = 1.15  # at the platform
	zp = p.get("platform_z", 7.4)

	def leg(sx, sy, z):
		t = z / zp
		r = b0 + (b1 - b0) * t
		return (sx * r, sy * r, z)

	for sx in (-1, 1):
		for sy in (-1, 1):
			a, b = leg(sx, sy, 0.04), leg(sx, sy, zp)
			d = G.sub(b, a)
			ax = G.norm(G.cross((0, 0, 1), d))
			ang = math.degrees(math.acos(d[2] / G.length(d)))
			o = m.push(G.translate(G.lerp(a, b, 0.5)) @ G.rotate(ax, ang))
			m.box((0, 0, 0), (0.22, 0.22, G.length(d)), R["timber"])
			m.pop(o)
	# braces: horizontal rings + X on each side between rings
	rings = [0.4, 2.8, 5.2]
	for z in rings:
		for k in range(4):
			sx, sy = [(-1, -1), (1, -1), (1, 1), (-1, 1)][k], [(1, -1), (1, 1), (-1, 1), (-1, -1)][k]
			a, b = leg(*sx, z), leg(*sy, z)
			d = G.sub(b, a)
			o = m.push(G.translate(G.lerp(a, b, 0.5)) @ G.rotate((0, 0, 1), math.degrees(math.atan2(d[1], d[0]))))
			m.box((0, 0, 0), (G.length(d), 0.1, 0.14), R["timber"])
			m.pop(o)
	for z0, z1 in ((rings[0], rings[1]), (rings[1], rings[2]), (rings[2], zp - 0.2)):
		for side in range(4):
			c = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
			pa, pb = c[side], c[(side + 1) % 4]
			for (s0, s1) in ((pa, pb), (pb, pa)):
				a, b = leg(*s0, z0), leg(*s1, z1)
				nrm = G.norm((pa[0] + pb[0], pa[1] + pb[1], 0))
				d = G.sub(b, a)
				ln = G.length(d)
				# box along local X aligned with d, thin along the side normal
				xa = G.norm(d)
				ya = nrm
				za = G.cross(xa, ya)
				o = m.push(G.translate(G.add(G.lerp(a, b, 0.5), G.mul(nrm, 0.05))) @ G.Xf(
					((xa[0], ya[0], za[0]), (xa[1], ya[1], za[1]), (xa[2], ya[2], za[2]))))
				m.box((0, 0, 0), (ln, 0.06, 0.12), R["timber"])
				m.pop(o)
	# plank-clad base: a closed frustum just inside the legs up to clad_z, so the blocking box reads as one tower;
	# the legs and the X braces stay outside it as relief
	zc = p.get("clad_z", 3.8)
	rc = lambda z: b0 + (b1 - b0) * z / zp - 0.07
	C0 = [(sx * rc(0.0), sy * rc(0.0), 0.0) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
	C1 = [(sx * rc(zc), sy * rc(zc), zc) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
	for i in range(4):
		j = (i + 1) % 4
		m.face([C0[i], C0[j], C1[j], C1[i]], R["clad"])
	m.face(C1, R["wood_weathered"])
	# door in the -Y face of the base, a plank belt at the top of the cladding
	ang = math.degrees(math.atan2(b0 - b1, zp))
	o = m.push(G.translate((0, -rc(1.0) - 0.02, 1.0)) @ G.rotate((1, 0, 0), -ang))
	m.box((0, 0, 0), (0.9, 0.05, 1.9), R["barn_door"], skip=("+y",))
	m.pop(o)
	for i in range(4):
		j = (i + 1) % 4
		a_, b_ = C1[i], C1[j]
		n_ = G.norm((a_[0] + b_[0], a_[1] + b_[1], 0))
		lo = [G.add(G.add(q, (0, 0, -0.22)), G.mul(n_, 0.0)) for q in (a_, b_)]
		hi = [G.add(q, G.mul(n_, 0.05)) for q in (a_, b_)]
		lo2 = [G.add(q, G.mul(n_, 0.05)) for q in lo]
		m.face([lo2[0], lo2[1], hi[1], hi[0]], R["timber"])
		m.face([hi[0], hi[1], b_, a_], R["timber"])
	# platform, parapet, posts, roof
	pw = b1 + 0.45
	m.box((0, 0, zp + 0.06), (2 * pw, 2 * pw, 0.12), R["wood_weathered"])
	for k, (c, s) in enumerate((((0, -pw + 0.04, zp + 0.6), (2 * pw, 0.08, 0.95)), ((0, pw - 0.04, zp + 0.6), (2 * pw, 0.08, 0.95)),
								((-pw + 0.04, 0, zp + 0.6), (0.08, 2 * pw, 0.95)), ((pw - 0.04, 0, zp + 0.6), (0.08, 2 * pw, 0.95)))):
		m.box(c, s, R["wood_weathered"])
	zr0 = zp + 1.95
	for sx in (-1, 1):
		for sy in (-1, 1):
			m.box((sx * (pw - 0.06), sy * (pw - 0.06), (zp + zr0) / 2), (0.1, 0.1, zr0 - zp), R["timber"])
	ro = pw + 0.05
	ze, zt = zr0, H - 0.35
	E = [(-ro, -ro, ze), (ro, -ro, ze), (ro, ro, ze), (-ro, ro, ze)]
	apex = (0, 0, zt)
	for i in range(4):
		m.face([E[i], E[(i + 1) % 4], apex], R["roof"])
	m.prism([(-ro, -ro), (ro, -ro), (ro, ro), (-ro, ro)], (0, 0, ze - 0.1), (1, 0, 0), (0, 1, 0), (0, 0, 0.1), R["verge"])
	m.box((0, 0, (zt + H - 0.1) / 2), (0.07, 0.07, H - 0.1 - zt + 0.1), R["pole"])
	pennant(team, 0.035, 0, H - 0.02, 0.8, 0.4, R["team"])
	# ladder on the -Y side, from the top of the clad base to the platform hatch
	for xo in (-0.25, 0.25):
		a = (xo + 0.0, -rc(zc) - 0.16, zc)
		b = (xo + 0.0, -b1 - 0.12, zp)
		d = G.sub(b, a)
		ang = math.degrees(math.atan2(d[1], d[2]))
		o = m.push(G.translate(G.lerp(a, b, 0.5)) @ G.rotate((1, 0, 0), -ang))
		m.box((0, 0, 0), (0.07, 0.07, G.length(d)), R["timber"])
		m.pop(o)
	return {"Body": m, "TeamMarker": team}


BUILDERS.update({"supply": supply, "repair": repair, "tower": tower})
