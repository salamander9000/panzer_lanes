"""Town kit (vt_): square decor (market stall, fountain, bench, street lamp; blocks none) and the generic bulldozer
blade the view attaches to a tank carrying the dozer_blade item. Pure Python on town_lib.TMesh (one Body node).

Blender axes as the buildings: X = width, Y = depth (front = -Y = Godot +Z), Z up; origin = footprint centre on the
ground (the dozer blade: centre of the blade's back on the ground, forward = Godot +Z).
"""
import math

import geom as G
import town_lib as T
import vk_parts as V


def roles(spec, p):
	r = dict(spec["roles"])
	r.update(p.get("roles", {}))
	return r


def oct_ring(cx, cy, r, n=8, phase=0.5):
	return [(cx + r * math.cos(2 * math.pi * (k + phase) / n), cy + r * math.sin(2 * math.pi * (k + phase) / n)) for k in range(n)]


# ------------------------------------------------------------------------------------------------ market stall
def market_stall(spec, p):
	"""Trestle market stall: four posts, a pitched striped canvas roof with a scalloped valance, a plank counter with
	crates of produce (cabbages, apples, carrots) and baskets on the front (-Y) side, sacks and a crate under it, a
	stool behind."""
	R = roles(spec, p)
	m = T.TMesh()
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	hx, hy = fx / 2 - 0.15, fy / 2 - 0.12
	ze = p["eave_z"]
	for sx in (-1, 1):
		for sy in (-1, 1):
			m.box((sx * (hx - 0.05), sy * (hy - 0.25), (H - 0.12) / 2), (0.09, 0.09, H - 0.12), R["post"])
	# canvas roof (ridge along X), valance strips
	for sy in (-1, 1):
		q = [(-hx - 0.1, sy * (hy + 0.06), ze), (hx + 0.1, sy * (hy + 0.06), ze), (hx + 0.1, 0.0, H - 0.04), (-hx - 0.1, 0.0, H - 0.04)]
		n, _ = G.face_normal(q)
		if n[2] < 0:
			q.reverse()
		m.slab(q, 0.03, R["canvas"], R["canvas"])
		y = sy * (hy + 0.06)
		q = [(-hx - 0.1, y, ze - 0.22), (hx + 0.1, y, ze - 0.22), (hx + 0.1, y, ze), (-hx - 0.1, y, ze)]
		if sy > 0:
			q.reverse()
		m.face(q, R["canvas"])
	for sx in (-1, 1):  # gable triangles of canvas
		q = [(sx * (hx + 0.1), -hy - 0.06, ze), (sx * (hx + 0.1), hy + 0.06, ze), (sx * (hx + 0.1), 0.0, H - 0.04)]
		if sx < 0:
			q.reverse()
		m.face(q, R["canvas"])
	# counter on trestles
	zc = 0.86
	m.box((0, -0.35, zc - 0.03), (fx - 0.6, 1.1, 0.06), R["plank"])
	for x in (-1.3, 1.3):
		for y in (-0.75, 0.05):
			m.box((x, y, (zc - 0.06) / 2), (0.07, 0.07, zc - 0.06), R["post"])
	m.box((0, -0.9, zc - 0.25), (fx - 0.7, 0.03, 0.38), R["cloth"])
	# produce crates on the counter
	for i, (x, role) in enumerate(p["crates"]):
		m.box((x, -0.42, zc + 0.11), (0.62, 0.48, 0.22), R["crate"], top=R["crate"])
		m.mound((x, -0.42, zc + 0.2), 0.3, 0.23, 0.14, R[role], 31 + i, rings=2, segs=8, rough=0.25)
	# baskets
	for i, x in enumerate(p["baskets"]):
		m.cyl((x, -0.35, zc), (x, -0.35, zc + 0.2), 0.2, 8, R["basket"], cap_surf=R["produce_red" if i % 2 else "produce_orange"],
			  r1=0.24)
	# under the counter and behind
	for i, (x, y) in enumerate(p["sacks"]):
		m.mound((x, y, 0.0), 0.28, 0.22, 0.5, R["sack"], 41 + i, rings=3, segs=8, rough=0.2)
	m.box((1.2, 0.6, 0.18), (0.6, 0.45, 0.36), R["crate"], bevel=0.02)
	m.cyl((-1.0, 0.65, 0.0), (-1.0, 0.65, 0.45), 0.17, 8, R["post"], cap_surf=R["plank"])
	return m


# ------------------------------------------------------------------------------------------------ fountain
def fountain(spec, p):
	"""Town fountain: octagonal stone basin with a moulded rim and dark water, a central octagonal shaft carrying a
	small upper bowl and a finial, four iron spouts."""
	R = roles(spec, p)
	m = T.TMesh()
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	r_out = fx / 2 - 0.08
	r_in = r_out - 0.28
	zr = p["rim_z"]
	zw = zr - 0.14
	ro = oct_ring(0, 0, r_out)
	ri = oct_ring(0, 0, r_in)
	# plinth step
	ps = oct_ring(0, 0, fx / 2 - 0.01)
	T.wall_band(m, [(q[0], q[1]) for q in ps], 0.0, 0.14, R["stone_damp"])
	for i in range(8):
		a, b = ps[i], ps[(i + 1) % 8]
		c, d = ro[(i + 1) % 8], ro[i]
		m.face([(a[0], a[1], 0.14), (b[0], b[1], 0.14), (c[0], c[1], 0.14), (d[0], d[1], 0.14)], R["stone_damp"])
	T.wall_band(m, [(q[0], q[1]) for q in ro], 0.14, zr, R["stone"])
	for i in range(8):
		a, b = ro[i], ro[(i + 1) % 8]
		c, d = ri[(i + 1) % 8], ri[i]
		m.face([(a[0], a[1], zr), (b[0], b[1], zr), (c[0], c[1], zr), (d[0], d[1], zr)], R["rim"])
		m.face([(d[0], d[1], zr), (c[0], c[1], zr), (c[0], c[1], zw), (d[0], d[1], zw)], R["stone_damp"])
	m.face([(q[0], q[1], zw) for q in ri], R["water"])
	# shaft, bowl, finial
	sh = oct_ring(0, 0, 0.2)
	T.wall_band(m, [(q[0], q[1]) for q in sh], zw, p["bowl_z"], R["stone"])
	m.cyl((0, 0, p["bowl_z"] - 0.18), (0, 0, p["bowl_z"]), 0.22, 8, R["stone"], cap_surf=None, caps=(False, False), r1=0.55)
	bo = oct_ring(0, 0, 0.55)
	bi = oct_ring(0, 0, 0.44)
	zb = p["bowl_z"]
	T.wall_band(m, [(q[0], q[1]) for q in bo], zb, zb + 0.16, R["rim"])
	for i in range(8):
		a, b = bo[i], bo[(i + 1) % 8]
		c, d = bi[(i + 1) % 8], bi[i]
		m.face([(a[0], a[1], zb + 0.16), (b[0], b[1], zb + 0.16), (c[0], c[1], zb + 0.16), (d[0], d[1], zb + 0.16)], R["rim"])
	m.face([(q[0], q[1], zb + 0.1) for q in bi], R["water"])
	m.cyl((0, 0, zb + 0.1), (0, 0, H - 0.3), 0.11, 8, R["stone"], cap_surf=R["stone"], r1=0.08)
	m.cyl((0, 0, H - 0.3), (0, 0, H), 0.16, 8, R["stone"], cap_surf=R["stone"], r1=0.02)
	for k in range(4):
		a = math.pi / 2 * k
		V.beam(m, (0.18 * math.cos(a), 0.18 * math.sin(a), zr + 0.55), (0.48 * math.cos(a), 0.48 * math.sin(a), zr + 0.5),
			   (0.05, 0.05), R["iron"])
	return m


# ------------------------------------------------------------------------------------------------ bench
def bench(spec, p):
	"""Public bench: three seat slats and two back slats (painted green) on two cast-iron side frames."""
	R = roles(spec, p)
	m = T.TMesh()
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	L = fx - 0.06
	for i in range(3):
		y = -0.2 + 0.13 * i
		m.box((0, y, 0.44), (L, 0.11, 0.035), R["slat"])
	for i, z in enumerate((0.62, 0.77)):
		m.box((0, 0.2 + 0.02 * i, z), (L, 0.035, 0.11), R["slat"])
	for x in (-L / 2 + 0.2, L / 2 - 0.2):
		V.beam(m, (x, -0.22, 0.0), (x, -0.2, 0.42), (0.05, 0.05), R["iron"])
		V.beam(m, (x, 0.16, 0.0), (x, 0.22, H - 0.02), (0.05, 0.05), R["iron"])
		m.box((x, 0.0, 0.405), (0.05, 0.5, 0.04), R["iron"])
	return m


# ------------------------------------------------------------------------------------------------ lamp
def lamp(spec, p):
	"""Cast-iron street lamp: fluted base, tapered post, cross arm, a four-sided lantern with a pyramid cap."""
	R = roles(spec, p)
	m = T.TMesh()
	H = p["height_m"]
	m.cyl((0, 0, 0), (0, 0, 0.55), 0.17, 8, R["iron"], cap_surf=R["iron"], r1=0.12)
	m.cyl((0, 0, 0.55), (0, 0, H - 0.95), 0.07, 8, R["iron"], r1=0.05)
	m.box((0, 0, H - 1.05), (0.42, 0.05, 0.05), R["iron"])
	zl = H - 0.9
	m.box((0, 0, zl + 0.02), (0.3, 0.3, 0.04), R["iron"])
	m.box((0, 0, zl + 0.28), (0.26, 0.26, 0.48), R["iron"], sides={"-x": R["glass"], "+x": R["glass"], "-y": R["glass"],
																	"+y": R["glass"]})
	for sx in (-1, 1):
		for sy in (-1, 1):
			m.box((sx * 0.14, sy * 0.14, zl + 0.28), (0.03, 0.03, 0.5), R["iron"])
	c = [(-0.2, -0.2), (0.2, -0.2), (0.2, 0.2), (-0.2, 0.2)]
	for i in range(4):
		a, b = c[i], c[(i + 1) % 4]
		m.face([(a[0], a[1], zl + 0.53), (b[0], b[1], zl + 0.53), (0, 0, H - 0.1)], R["iron"])
	m.cyl((0, 0, H - 0.12), (0, 0, H), 0.035, 6, R["iron"])
	return m


# ------------------------------------------------------------------------------------------------ dozer blade
def dozer_blade(spec, p):
	"""Generic tank bulldozer blade (M1 dozer pattern): curved moldboard with a top lip, bolted cutting edge, end
	plates, back ribs and a back frame bar, two push arms running back to the hull sides and two lift struts.
	Origin = centre of the blade's back on the ground; forward = Blender -Y (Godot +Z); arms reach back to
	+arm_back_m (under the hull)."""
	R = roles(spec, p)
	m = T.TMesh()
	W = p["footprint_m"][0]
	D = p["footprint_m"][1]
	H = p["height_m"]
	hw = W / 2
	# moldboard profile (y, z) front surface, bottom (cutting edge) to the top lip
	prof = [(-D + 0.02, 0.0), (-D + 0.18, 0.18), (-D + 0.3, 0.42), (-D + 0.34, 0.66), (-D + 0.3, 0.86), (-D + 0.2, H - 0.04),
			(-D + 0.12, H)]
	tk = 0.06
	back = [(y + tk, z) for y, z in prof]
	for i in range(len(prof) - 1):
		(ya, za), (yb, zb) = prof[i], prof[i + 1]
		m.face([(-hw, ya, za), (hw, ya, za), (hw, yb, zb), (-hw, yb, zb)], R["blade"])
		(ya, za), (yb, zb) = back[i], back[i + 1]
		m.face([(hw, ya, za), (-hw, ya, za), (-hw, yb, zb), (hw, yb, zb)], R["blade_back"])
	(ya, za), (yb, zb) = prof[-1], back[-1]
	m.face([(-hw, ya, za), (hw, ya, za), (hw, yb, zb), (-hw, yb, zb)][::-1], R["blade"])
	# end plates
	for sx in (-1, 1):
		poly = [(y, z) for y, z in prof] + [(y, z) for y, z in reversed(back)]
		pts = [(sx * hw, y, z) for y, z in poly]
		n, _ = G.face_normal(pts)
		if n[0] * sx < 0:
			pts.reverse()
		m.face(pts, R["blade_back"])
		m.box((sx * (hw - 0.03), (yb - 0.02) / 2, 0.55), (0.06, -yb + 0.02, 0.8), R["blade_back"])
	# cutting edge (darker, bolted)
	m.box((0, -D + 0.1, 0.08), (W - 0.02, 0.06, 0.18), R["edge"], bevel=0.01)
	# back ribs and frame bar
	yb = max(y for y, _ in back) + 0.01  # deepest point of the back curve
	for x in (-1.2, -0.4, 0.4, 1.2):
		m.box((x, yb / 2 - 0.01, 0.55), (0.07, -yb - 0.02, 0.8), R["blade_back"])
		V.beam(m, (x, back[1][0] + 0.03, back[1][1]), (x, yb + 0.02, 0.3), (0.06, 0.06), R["blade_back"])
		V.beam(m, (x, back[-2][0] + 0.03, back[-2][1]), (x, yb + 0.02, 0.85), (0.06, 0.06), R["blade_back"])
	m.box((0, -0.06, 0.55), (W - 0.2, 0.12, 0.16), R["blade_back"], bevel=0.02)
	# push arms back to the hull sides, lift struts
	ab = p["arm_back_m"]
	for sx in (-1, 1):
		x = sx * (hw - 0.2)
		V.beam(m, (x, -0.1, 0.35), (x, ab, 0.55), (0.14, 0.18), R["arm"])
		m.box((x, ab - 0.08, 0.55), (0.2, 0.2, 0.22), R["arm"], bevel=0.03)
		V.beam(m, (x * 0.7, -0.1, 0.95), (x * 0.92, ab * 0.75, 0.62), (0.09, 0.09), R["arm"])
	return m


BUILDERS = {"market_stall": market_stall, "fountain": fountain, "bench": bench, "lamp": lamp, "dozer_blade": dozer_blade}
