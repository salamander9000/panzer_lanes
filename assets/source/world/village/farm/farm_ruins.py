"""Broken states of the three farm barns (round 2): each returns the `_broken_xn` mesh (remnant strip at the -X gable end);
`_broken_xp` is its mirror (build_farm.py).

Common layout (contract): the remnant box x in [rx0, rx1] (rx0 = -W/2 + 0.15, rx1 = rx0 + rd) is a solid ruin up to rh:
the end wall, the corner stubs of both long walls, and a closed inner face toward the drive strip (a broken cross-wall /
bank 1.5-2.5 m high along >= 80 % of the depth) with a pale rubble mound >= 1.5 m behind it and a few charred rafters
on top. The rest of the footprint: a pale rubble / dust floor with a ragged edge, 2-3 ash patches, foundation stubs
0.1-0.33 m with ~35 % gaps (some tumbled outward), and the barn's own debris (<= 0.33 m):
  stone: limestone / dressed blocks and pantile heaps; timber: grey boards, corrugated sheets, granite plinth stones;
  half-timber: daub lumps, dark oak beams, mossy tiles (and the burnt cart wheel and barrel hoops of the bay).
"""
import math

from farm_geo import G, P, F, beam, xbox, rubble_floor, blobs, broken_stubs, scatter


def _rem(p):
	fx = p["footprint_m"][0]
	rd = p["breakable"]["rd"]
	return -fx / 2 + 0.15, -fx / 2 + 0.15 + rd


def _clamp(poly, zmax):
	return [(s, min(z, zmax)) for s, z in poly]


def _walls(hx, y0, y1):
	return {"front": P.Wall((-hx, y0, 0), (0, -1, 0)), "back": P.Wall((hx, y1, 0), (0, 1, 0)),
			"left": P.Wall((-hx, y1, 0), (-1, 0, 0))}


def charred_frame(m, wall, s0, s1, z0, R, seed, hmin, hmax, panel_p, panel_h, panel, panel_top, ch, spacing=0.65,
				  braces=(), rail=1.75):
	"""Burnt colombage on a Wall (local x along, -y out): charred posts of random height proud of the wall plane, daub
	panels left in some bays (burnt tops), pieces of the mid rail and braces in charred oak."""
	Rr = G.rng(seed)
	old = m.push(wall.xf())
	n = max(1, int(round((s1 - s0) / spacing)))
	xs = [s0 + (s1 - s0) * i / n for i in range(n + 1)]
	hs = []
	for i, s in enumerate(xs):
		h = hmin + (hmax - hmin) * Rr.random() if 0 < i < n else hmax
		hs.append(h)
		m.box((s, -0.07, (z0 + h) / 2), (0.17, 0.1, h - z0), ch, skip=("+y",))
	for i in range(n):
		if Rr.random() < panel_p:
			ph = panel_h[0] + (panel_h[1] - panel_h[0]) * Rr.random()
			ph = min(ph, hs[i] - 0.05, hs[i + 1] - 0.05)
			if ph > z0 + 0.2:
				m.box(((xs[i] + xs[i + 1]) / 2, -0.01, (z0 + ph) / 2), (xs[i + 1] - xs[i] - 0.1, 0.08, ph - z0), panel,
					  top=panel_top, skip=("+y",))
		if rail and Rr.random() < 0.6 and min(hs[i], hs[i + 1]) > rail + 0.1:
			m.box(((xs[i] + xs[i + 1]) / 2, -0.075, rail), (xs[i + 1] - xs[i] + 0.12, 0.1, 0.15), ch, skip=("+y",))
	for a, b in braces:
		beam(m, (a[0], -0.08, a[1]), (b[0], -0.08, b[1]), 0.1, 0.15, ch)
	m.pop(old)


# ================================================================================================ stone barn
def barn_stone_broken(spec, p, R):
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	L, D = p["L"], p["D"]
	hx, hy = L / 2, D / 2
	rh = p["breakable"]["rh"]
	rx0, rx1 = _rem(p)
	zt = rh - 0.06
	t = 0.6
	sd = p.get("seed", 21)
	box = (-fx / 2 + 0.05, -fy / 2 + 0.05, fx / 2 - 0.05, fy / 2 - 0.05)
	rubble_floor(m, sd, -hx, hx, -hy, hy, box, R["floor_ruin"])
	blobs(m, sd + 1, [(-1.4, 0.9, 1.9, 1.3), (3.9, -1.5, 1.5, 1.0), (rx1 + 1.6, -2.7, 1.1, 0.8)], R["ash"])
	w = _walls(hx, -hy, hy)
	# end gable, corner stubs of the long walls
	gl = _clamp([(0.0, 0.0), (D, 0.0)] + P.jagged(0.0, D, 2.9, 3.2, sd, amp=0.5, n=8, z_min=2.3), zt)
	P.ruin_wall(m, w["left"], [gl], t, R["wall"], R["interior"], R["stone_burnt"])
	run = rx1 - 0.1 - (-hx + t)
	front = [(t, 0.0), (t + run, 0.0), (t + run, 1.9), (t + run * 0.75, 2.4), (t + run * 0.5, 2.9), (t + run * 0.25, zt - 0.1),
			 (t, zt)]
	P.ruin_wall(m, w["front"], [_clamp(front, zt)], t, R["wall"], R["interior"], R["stone_burnt"])
	s0 = L - t - run
	back = [(s0, 0.0), (L - t, 0.0), (L - t, zt - 0.1), (s0 + run * 0.55, 3.0), (s0 + run * 0.2, 2.3), (s0, 1.9)]
	P.ruin_wall(m, w["back"], [_clamp(back, zt)], t, R["wall"], R["interior"], R["stone_burnt"])
	for sy in (-1, 1):
		for i in range(6):
			lx, ly = (0.55, 0.3) if i % 2 == 0 else (0.3, 0.55)
			zc = 0.4 + i * 0.44
			m.box((-hx + lx / 2 - 0.04, sy * (hy - ly / 2 + 0.04), zc), (lx, ly, 0.4), R["quoin"],
				  skip=("+x", "+y" if sy < 0 else "-y"))
	# closed inner face: a broken limestone cross-wall facing the drive strip, rubble on its top edge
	tc = 0.55
	cw = P.Wall((rx1 - 0.08, -hy, 0), (1, 0, 0))
	cpoly = [(t, 0.0), (D - t, 0.0)] + P.jagged(t, D - t, 2.3, 2.0, sd + 2, amp=0.35, n=9, z_min=1.6)
	P.ruin_wall(m, cw, [_clamp(cpoly, 2.5)], tc, R["wall"], R["rubble"], R["rubble"])
	# pale rubble mound and a pantile heap filling the inside, three charred rafters on top
	xi0, xi1 = -hx + t, rx1 - 0.08 - tc
	lb = (xi0 - 0.3, -hy + 0.1, rx1 - 0.1, hy - 0.1)
	xm = (xi0 + xi1) / 2
	m.mound((xm, 0.6, 0), (xi1 - xi0) / 2 + 0.5, 3.7, 2.1, R["rubble"], sd + 7, rings=4, segs=12, rough=0.25, lo_box=lb)
	m.mound((xm, -2.6, 0), 1.0, 1.5, 1.8, R["tile_heap"], sd + 8, rings=3, segs=9, rough=0.3, lo_box=lb)
	m.mound((xm + 0.2, 3.1, 0), 0.9, 1.1, 1.6, R["rubble"], sd + 9, rings=3, segs=8, rough=0.3, lo_box=lb)
	ch = R["char"]
	for a, b in (((rx0 + 0.7, 2.2, zt - 0.25), (rx1 - 0.4, 1.0, 2.2)), ((rx0 + 0.7, -0.9, zt - 0.2), (rx1 - 0.4, -2.3, 2.3)),
				 ((rx0 + 1.4, -3.6, 2.5), (rx0 + 1.8, 2.8, 2.6))):
		beam(m, a, b, 0.16, 0.2, ch)
	# open part: foundation stubs with gaps, limestone blocks and tile heaps along the fallen walls, a spill at the
	# foot of the cross-wall, the middle kept sparse
	for sy in (-1, 1):
		broken_stubs(m, sd + 11 + sy, rx1 + 0.2, hx, sy * (hy - t / 2), t, R["wall"], out=sy, lim=(-fy / 2, fy / 2))
	broken_stubs(m, sd + 13, -hy + t, hy - t, hx - t / 2, t, R["wall"], along="y", out=1, lim=(-fx / 2, fx / 2))
	blocks = [(R["wall"], "block"), (R["quoin"], "block"), (R["tile_heap"], "tile"), (R["wall"], "block"),
			  (R["tile_heap"], "tile")]
	scatter(m, sd + 14, (rx1 + 0.05, rx1 + 1.6, -hy + 0.4, hy - 0.4), 18, blocks)
	scatter(m, sd + 15, (rx1 + 1.6, hx - 0.2, -hy - 0.4, -hy + 1.2), 12, blocks)
	scatter(m, sd + 16, (rx1 + 1.6, hx - 0.2, hy - 1.2, hy + 0.4), 12, blocks)
	scatter(m, sd + 17, (hx - 1.4, hx + 0.2, -hy + 0.5, hy - 0.5), 8, blocks)
	scatter(m, sd + 18, (rx1 + 2.5, hx - 2.0, -hy + 1.5, hy - 1.5), 5, blocks)
	ob = (rx1 + 0.02, -fy / 2 + 0.1, fx / 2 - 0.1, fy / 2 - 0.1)
	for k, (x, y, rx, ry, s) in enumerate(((rx1 + 0.35, -1.2, 0.45, 1.6, R["rubble"]), (rx1 + 0.35, 2.0, 0.4, 1.3, R["rubble"]),
										   (2.6, -hy + 0.5, 1.2, 0.6, R["tile_heap"]), (-2.2, hy - 0.5, 1.0, 0.6, R["tile_heap"]),
										   (5.6, hy - 0.6, 0.9, 0.5, R["rubble"]))):
		m.mound((x, y, 0), rx, ry, 0.24, s, sd + 20 + k, rings=3, segs=8, rough=0.3, lo_box=ob)
	return {"Body": m}


# ================================================================================================ timber barn
def barn_timber_broken(spec, p, R):
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	L = p["L"]
	hx = L / 2
	ywF, ywB = -fy / 2 + p["ov_front"], fy / 2 - p["ov_back"]
	cy = (ywF + ywB) / 2
	Dw = ywB - ywF
	rh = p["breakable"]["rh"]
	rx0, rx1 = _rem(p)
	zt = rh - 0.06
	ph = p["plinth_h"]
	sd = p.get("seed", 41)
	ch = R["char"]
	box = (-fx / 2 + 0.05, -fy / 2 + 0.05, fx / 2 - 0.05, fy / 2 - 0.05)
	rubble_floor(m, sd, -hx, hx, ywF, ywB, box, R["floor_ruin"], jit=0.35)
	blobs(m, sd + 1, [(0.4, cy + 0.6, 2.4, 1.7), (4.3, cy - 1.6, 1.6, 1.2), (rx1 + 1.4, cy + 2.2, 1.2, 0.9)], R["ash"])
	t = 0.5
	# granite plinth of the end and the corners, full height
	m.box((-hx + t / 2, cy, ph / 2), (t, Dw, ph), R["plinth"], bevel=0.03)
	for yy in (ywF + t / 2, ywB - t / 2):
		m.box(((-hx + t + rx1 - 0.1) / 2, yy, ph / 2), (rx1 - 0.1 - (-hx + t), t, ph), R["plinth"], bevel=0.03)
	# charred posts and grey board panels on the end and the corners
	for (x, y, h) in ((-hx + 0.15, ywF + 0.15, zt), (-hx + 0.15, ywB - 0.15, zt - 0.3), (-hx + 0.15, cy, zt),
					  (-hx + 0.15, cy + 2.1, zt - 0.2), (rx1 - 0.3, ywF + 0.15, 2.4), (rx1 - 0.3, ywB - 0.15, 2.1)):
		m.box((x, y, h / 2), (0.24, 0.24, h), ch, bevel=0.03)
	w = _walls(hx, ywF, ywB)
	gl = [(0.3, ph), (Dw - 0.3, ph)] + P.jagged(0.3, Dw - 0.3, 2.5, 2.8, sd, amp=0.35, n=7, z_min=1.9)
	P.ruin_wall(m, w["left"], [_clamp(gl, zt - 0.05)], 0.06, R["wall"], ch, ch)
	run = rx1 - 0.15 - (-hx)
	P.ruin_wall(m, w["front"], [[(0.35, ph), (run, ph), (run, 1.9), (run * 0.7, 2.4), (run * 0.4, 2.8), (0.35, 2.85)]],
				0.06, R["wall"], ch, ch)
	P.ruin_wall(m, w["back"], [[(L - run, ph), (L - 0.35, ph), (L - 0.35, 2.7), (L - run * 0.5, 2.5), (L - run, 2.0)]],
				0.06, R["wall"], ch, ch)
	# closed inner face: granite plinth course with a scorched grey board screen on it, facing the strip
	m.box((rx1 - 0.33, cy, ph / 2), (0.5, Dw - 1.0, ph), R["plinth"], bevel=0.03)
	cw = P.Wall((rx1 - 0.1, ywF, 0), (1, 0, 0))
	cpoly = [(0.5, ph), (Dw - 0.5, ph)] + P.jagged(0.5, Dw - 0.5, 2.2, 2.0, sd + 2, amp=0.3, n=8, z_min=1.7)
	P.ruin_wall(m, cw, [_clamp(cpoly, 2.5)], 0.08, R["wall"], ch, R["wall"])
	# inside: granite rubble mound, a heap of grey boards leaning in, an ash heap, charred rafters
	lb = (rx0 + 0.1, ywF + 0.1, rx1 - 0.25, ywB - 0.1)
	xm = (-hx + t + rx1 - 0.6) / 2
	m.mound((xm, cy + 0.6, 0), 1.3, 3.3, 1.9, R["plinth"], sd + 5, rings=4, segs=12, rough=0.25, lo_box=lb)
	m.mound((xm, cy - 2.6, 0), 1.0, 1.1, 1.5, R["ash"], sd + 6, rings=3, segs=8, rough=0.3, lo_box=lb)
	for i, (y, ang) in enumerate(((cy - 1.6, 28), (cy - 0.6, -22), (cy + 1.4, 30), (cy + 2.6, -26))):
		xbox(m, (xm + 0.1, y, 1.35), (1.6, 0.9, 0.05), R["wall"], yaw=90 + ang * 0.3, tilt=ang)
	for a, b in (((rx0 + 0.35, cy + 2.3, zt - 0.15), (rx1 - 0.4, cy + 0.6, 2.1)),
				 ((rx0 + 0.35, cy - 0.3, zt - 0.1), (rx1 - 0.4, cy - 2.4, 2.0)),
				 ((rx0 + 1.2, ywF + 0.4, 2.2), (rx0 + 1.6, ywB - 0.4, 2.4))):
		beam(m, a, b, 0.15, 0.18, ch)
	# open part: granite stubs with gaps, grey boards in bunches, corrugated sheets, plinth stones
	for yy, sy in ((ywF + t / 2, -1), (ywB - t / 2, 1)):
		broken_stubs(m, sd + 8 + sy, rx1 + 0.2, hx, yy, t, R["plinth"], out=sy, lim=(-fy / 2, fy / 2))
	broken_stubs(m, sd + 11, ywF + t, ywB - t, hx - t / 2, t, R["plinth"], along="y", out=1, lim=(-fx / 2, fx / 2))
	boards = [(R["wall"], "board"), (R["wall"], "board"), (R["plinth"], "block"), (R["wall_burnt"], "board")]
	scatter(m, sd + 12, (rx1 + 0.05, rx1 + 1.8, ywF + 0.4, ywB - 0.4), 14, boards)
	scatter(m, sd + 13, (rx1 + 1.5, hx - 0.2, ywF - 0.3, ywF + 1.3), 10, boards)
	scatter(m, sd + 14, (rx1 + 1.5, hx - 0.2, ywB - 1.3, ywB + 0.2), 10, boards)
	scatter(m, sd + 15, (rx1 + 1.0, hx - 0.5, ywF + 1.0, ywB - 1.0), 6,
			[(R["roof_iron"], "sheet"), (R["roof_iron_rust"], "sheet")])
	scatter(m, sd + 16, (hx - 1.5, hx + 0.2, ywF + 0.4, ywB - 0.4), 7, [(R["plinth"], "block"), (R["wall"], "board")])
	xbox(m, (-0.2, ywF + 1.1, 0.04), (2.0, 3.0, 0.06), R["door_burnt"], yaw=84)
	return {"Body": m}


# ================================================================================================ half-timber barn
def barn_halftimber_broken(spec, p, R):
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	L, D = p["L"], p["D"]
	hx, hy = L / 2, D / 2
	rh = p["breakable"]["rh"]
	rx0, rx1 = _rem(p)
	zt = rh - 0.06
	ph = p["plinth_h"]
	sd = p.get("seed", 61)
	ch = R["char"]
	box = (-fx / 2 + 0.05, -fy / 2 + 0.05, fx / 2 - 0.05, fy / 2 - 0.05)
	rubble_floor(m, sd, -hx, hx, -hy, hy, box, R["floor_ruin"], jit=0.4)
	blobs(m, sd + 1, [(-1.8, -0.7, 1.7, 1.2), (5.6, 1.2, 1.5, 1.1)], R["ash"])
	t = 0.45
	m.box((-hx + t / 2, 0, ph / 2), (t, D, ph), R["plinth"], bevel=0.03)
	for sy in (-1, 1):
		m.box(((-hx + t + rx1 - 0.1) / 2, sy * (hy - t / 2), ph / 2), (rx1 - 0.1 - (-hx + t), t, ph), R["plinth"],
			  bevel=0.03)
	w = _walls(hx, -hy, hy)
	z0 = ph + 0.02
	m.box((-hx + 0.12, 0, z0 + 0.08), (0.18, D, 0.16), ch)
	# burnt colombage: charred posts and braces over the infill, bays fallen out
	charred_frame(m, w["left"], 0.1, D - 0.1, z0, R, sd + 2, 1.5, zt, 0.55, (1.1, 1.8), R["wall"], R["daub_burnt"], ch,
				  braces=[((0.2, z0 + 0.1), (1.5, 2.6)), ((D - 0.2, z0 + 0.1), (D - 1.5, 2.6))])
	run = rx1 - 0.1 - (-hx)
	charred_frame(m, w["front"], 0.1, run, z0, R, sd + 3, 1.4, zt - 0.1, 0.6, (1.0, 1.7), R["wall"], R["daub_burnt"], ch,
				  braces=[((0.2, z0 + 0.1), (1.3, 2.4))])
	charred_frame(m, w["back"], L - run, L - 0.1, z0, R, sd + 4, 1.4, zt - 0.2, 0.6, (1.0, 1.7), R["wall"],
				  R["daub_burnt"], ch)
	# closed inner face: a broken colombage cross-frame with daub panels toward the strip, a daub / rubble bank behind
	cw = P.Wall((rx1 - 0.15, -hy, 0), (1, 0, 0))
	charred_frame(m, cw, t, D - t, z0, R, sd + 5, 1.8, 2.5, 0.9, (1.6, 2.3), R["wall"], R["daub_burnt"], ch, spacing=0.7)
	m.box((rx1 - 0.35, 0, z0 + 0.08), (0.16, D - 2 * t, 0.16), ch)
	lb = (rx0 + 0.1, -hy + 0.1, rx1 - 0.2, hy - 0.1)
	m.mound((rx1 - 0.9, 0.0, 0), 0.75, 3.5, 1.7, R["lump_floor"], sd + 6, rings=4, segs=12, rough=0.25, lo_box=lb)
	xm = (-hx + t + rx1 - 0.9) / 2
	m.mound((xm, 1.2, 0), 1.0, 2.4, 1.8, R["tile_heap"], sd + 7, rings=4, segs=10, rough=0.3, lo_box=lb)
	m.mound((xm, -2.2, 0), 0.9, 1.3, 1.6, R["lump_floor"], sd + 8, rings=3, segs=8, rough=0.3, lo_box=lb)
	Rl = G.rng(sd + 9)
	for i in range(10):
		x = rx0 + 0.6 + (rx1 - rx0 - 1.2) * Rl.random()
		y = -hy + 0.6 + (D - 1.2) * Rl.random()
		xbox(m, (x, y, 0.9 + 0.6 * Rl.random()), (0.4, 0.3, 0.22), R["wall"] if i % 2 else R["daub_burnt"],
			 yaw=Rl.random() * 180, tilt=(Rl.random() - 0.5) * 50, bevel=0.05)
	for a, b in (((rx0 + 0.3, 1.2, zt - 0.2), (rx1 - 0.5, -0.4, 2.0)), ((rx0 + 0.3, -1.4, 2.7), (rx1 - 0.5, 1.9, 1.9)),
				 ((rx0 + 0.5, -3.3, 2.4), (rx1 - 0.6, -2.0, 1.8))):
		beam(m, a, b, 0.14, 0.16, ch)
	# open part: stone plinth stubs, daub lumps, oak beams, mossy tile shards, the bay's cart wheel and hoops
	for sy in (-1, 1):
		broken_stubs(m, sd + 10 + sy, rx1 + 0.2, hx, sy * (hy - t / 2), t, R["plinth"], out=sy, lim=(-fy / 2, fy / 2))
	broken_stubs(m, sd + 13, -hy + t, hy - t, hx - t / 2, t, R["plinth"], along="y", out=1, lim=(-fx / 2, fx / 2))
	lumps = [(R["wall"], "lump"), (R["daub_burnt"], "lump"), (R["tile_heap"], "tile"), (R["wall"], "lump"),
			 (R["tile_heap"], "tile")]
	scatter(m, sd + 14, (rx1 + 0.05, rx1 + 1.7, -hy + 0.4, hy - 0.4), 18, lumps)
	scatter(m, sd + 15, (rx1 + 1.5, hx - 0.2, -hy - 0.3, -hy + 1.2), 12, lumps)
	scatter(m, sd + 16, (rx1 + 1.5, hx - 0.2, hy - 1.2, hy + 0.3), 12, lumps)
	scatter(m, sd + 17, (hx - 1.5, hx + 0.2, -hy + 0.4, hy - 0.4), 8, lumps)
	for (x, y, yaw, ln) in ((-1.0, -hy + 0.7, 8, 3.2), (2.2, hy - 0.8, -6, 2.6), (5.8, -0.6, 78, 2.4), (rx1 + 1.0, 0.4, 84, 2.8)):
		xbox(m, (x, y, 0.1), (ln, 0.22, 0.2), R["oak"], yaw=yaw)
	bx = (p["bay"][0] + p["bay"][1]) / 2
	m.cyl((bx, -0.9, 0.0), (bx, -0.9, 0.09), 0.62, 12, ch, caps=(False, True))
	for (x, y) in ((bx + 1.6, 0.9), (bx + 2.2, 0.3)):
		m.cyl((x, y, 0.0), (x, y, 0.05), 0.37, 8, R["iron_rust"], caps=(False, True))
	return {"Body": m}
