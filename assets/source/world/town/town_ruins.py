"""Town kit (vt_): broken states. The rectangular buildings (town hall, shops, workshop) use the village houses'
broken-state builder unchanged (houses.ruin: gable-end remnant at -X, the +X glb is its mirror). The church has two
own ruins: _broken_xn keeps the west tower stump and the nave's west gable wings standing (remnant rd 8), _broken_xp
keeps the chancel's canted apse (rd 5); both lay the rest of the plan out as a low burnt floor with broken footings
and debris (<= 0.35 m), the same recipe as the houses.
"""
import math

import geom as G
import houses as Hs
import parts as P
import town_lib as T
import vk_parts as V


def rect_ruin(spec, p, R):
	return Hs.ruin(spec, p, R)


# ------------------------------------------------------------------------------------------------ shared ground
def ragged(m, poly, z, surf, Rf, step=1.1):
	"""Floor polygon (convex, CCW) with its outline jittered inward."""
	cx = sum(q[0] for q in poly) / len(poly)
	cy = sum(q[1] for q in poly) / len(poly)
	pts = []
	for i in range(len(poly)):
		a, b = poly[i], poly[(i + 1) % len(poly)]
		ln = math.hypot(b[0] - a[0], b[1] - a[1])
		k = max(2, int(ln / step))
		for j in range(k):
			f = j / k
			x, y = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
			if j:
				d = 0.05 + 0.35 * Rf.random()
				dx, dy = cx - x, cy - y
				dl = math.hypot(dx, dy) or 1.0
				x, y = x + dx / dl * d, y + dy / dl * d
			pts.append((x, y, z))
	m.face(pts, surf)


def footing(m, wall, s_from, s_to, t, S, seed):
	"""Broken wall base 0.08 .. 0.32 m on a P.Wall frame from s_from to s_to: runs of 0.5 .. 3 m with breaches
	(the houses' footing)."""
	Rq = G.rng(seed)
	tp = V.jag_profile(s_to, 0.24, 0.2, [], seed, amp=0.11, step=0.4, zmax=0.32, zmin=0.08)
	holes = [(0.0, s_from, 0.0, 1.0)] if s_from > 0 else []
	s_ = s_from + (0.0 if Rq.random() < 0.6 else 0.3 + 0.6 * Rq.random())
	if s_ > s_from:
		holes.append((s_from, s_, 0.0, 1.0))
	while s_ < s_to - 0.4:
		s_ += 0.5 + 2.5 * Rq.random() ** 0.8
		if s_ >= s_to - 0.3:
			break
		gap = 0.3 + 1.0 * Rq.random()
		holes.append((s_, min(s_to, s_ + gap), 0.0, 1.0))
		s_ += gap
	V.ruin_wall(m, wall, s_to, tp, holes, t, S, zsplit=None, end_left="top", end_right="top")


def scatter_debris(m, R, debris, free, fbox, seed):
	"""The building's own debris in clusters over the free box (kinds block, shard, lump, beam, board, scrap), every
	piece <= 0.35 m (the houses' recipe)."""
	Rs = G.rng(seed)

	def lifted(s3, tilt):
		return 0.5 * s3[1] * abs(math.sin(math.radians(tilt))) + 0.5 * s3[2] * math.cos(math.radians(tilt)) + 0.006

	for kind, role, count in debris:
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
				m.mound((x, y, 0.0), r, r * (0.6 + 0.4 * Rs.random()), 0.12 + 0.1 * Rs.random(), surf, seed + 300 + i,
						rings=2, segs=6, rough=0.3, lo_box=fbox)
				continue
			if kind == "block":
				sc = (0.24, 0.36, 0.52)[int(Rs.random() * 3)]
				s3 = (sc * (0.9 + 0.4 * Rs.random()), sc * (0.6 + 0.3 * Rs.random()), min(0.22, sc * (0.45 + 0.2 * Rs.random())))
				tilt, bev = (Rs.random() - 0.5) * 24, 0.035
			elif kind == "shard":
				s3 = (0.3 + 0.24 * Rs.random(), 0.2 + 0.14 * Rs.random(), 0.03)
				tilt, bev = (Rs.random() - 0.5) * 44, 0.0
			elif kind == "beam":
				s3 = (1.6 + 2.2 * Rs.random(), 0.2, 0.2)
				tilt, bev = 0.0, 0.0
			elif kind == "scrap":
				s3 = (1.5, 0.55, 0.03)
				tilt, bev = 8.0, 0.0
			else:  # board
				s3 = (1.1 + 0.5 * Rs.random(), 0.26, 0.05)
				tilt, bev = (Rs.random() - 0.5) * 16, 0.0
			mg = max(s3[0], s3[1]) / 2
			x = min(max(x, fbox[0] + mg), fbox[2] - mg)
			y = min(max(y, fbox[1] + mg), fbox[3] - mg)
			o = m.push(G.translate((x, y, lifted(s3, tilt))) @ G.rotate((0, 0, 1), yaw) @ G.rotate((1, 0, 0), tilt))
			m.box((0, 0, 0), s3, surf, bevel=bev)
			m.pop(o)


def blob(m, cx_, cy_, rx_, ry_, z, n, seed, clip, surf):
	Rq = G.rng(seed)
	pts = []
	for i in range(n):
		a = 2 * math.pi * (i + (Rq.random() - 0.5) * 0.5) / n
		r = 0.45 + 0.55 * Rq.random()
		x = min(max(cx_ + math.cos(a) * rx_ * r, clip[0]), clip[2])
		y = min(max(cy_ + math.sin(a) * ry_ * r, clip[1]), clip[3])
		pts.append((x, y, z))
	m.face(pts, surf)


def low_mound(m, x, y, rx, ry, surf, seed, fbox, h=0.33):
	m.mound((x, y, 0), rx, ry, h / 1.36, surf, seed, rings=2, segs=9, rough=0.35, lo_box=fbox)


def heap(m, x, y, rx, ry, h, surf, seed, box):
	m.mound((x, y, 0), rx, ry, h / 1.36, surf, seed, rings=3, segs=10, rough=0.35, lo_box=box)


def surfs(R, outer="wall"):
	return {"outer": R[outer], "outer_high": R["wall_burnt"], "inner": R["interior"], "inner_high": R["interior_burnt"],
			"top": R["rubble"], "reveal": R["wall_burnt"]}


def church_plan(p):
	"""Plan of the church (outer wall lines) for the ruins."""
	tw, nv, ch = p["tower"], p["nave"], p["chancel"]
	return tw, nv, ch


def church_ground(m, p, R, c, x_lo, x_hi, seed, skip_tower=False, floor_from=None):
	"""Low ground of a church ruin between x_lo and x_hi (the free side): floors (nave, chancel, apse, tower), broken
	footings of every wall line in that range, buttress stubs, ash, low mounds and the debris recipe."""
	tw, nv, ch = church_plan(p)
	Rf = G.rng(seed)
	S = surfs(R)
	nt, ct = nv["t"], ch["t"]
	nx0, nx1, nh = nv["x0"], nv["x1"], nv["hw"]
	cx0, cx1, chw = ch["x0"], ch["x1"], ch["hw"]
	ax, ahw = ch["apse_x"], ch["apse_hw"]
	floor = R[c.get("floor", "floor")] if c.get("floor", "floor") in R else c["floor"]
	fl = []
	a0 = max(x_lo if floor_from is None else floor_from, nx0 + nt)
	a1 = min(x_hi, nx1 + 0.2)
	if a1 - a0 > 0.5:
		fl.append(([(a0, -nh + nt), (a1, -nh + nt), (a1, nh - nt), (a0, nh - nt)], 0.02))
	a0 = max(x_lo, cx0 - 0.9)  # overlaps the nave floor (a step higher): no gap at the chancel arch
	a1 = min(x_hi, cx1 + 0.4)
	if a1 - a0 > 0.5:
		fl.append(([(a0, -chw + ct), (a1, -chw + ct), (a1, chw - ct), (a0, chw - ct)], 0.028))
	if x_hi > cx1 + 0.5:
		fl.append(([(cx1 - 0.3, -chw + ct), (ax - ct, -ahw + 0.3), (ax - ct, ahw - 0.3), (cx1 - 0.3, chw - ct)], 0.036))
	if not skip_tower and x_lo < tw["x1"] - 0.5:
		fl.append(([(tw["x0"] + 0.9, -tw["hw"] + 0.9), (tw["x1"] - 0.9, -tw["hw"] + 0.9), (tw["x1"] - 0.9, tw["hw"] - 0.9),
					(tw["x0"] + 0.9, tw["hw"] - 0.9)], 0.02))
	for poly, z in fl:
		ragged(m, poly, z, floor, Rf)
	# footings (clipped to x_lo .. x_hi)
	sd = seed + 40
	lines = []  # (a, b, thickness, outward normal)
	for sy in (-1, 1):
		lines.append(((nx0, sy * nh), (nx1, sy * nh), nt, (0, sy)))
		lines.append(((cx0, sy * chw), (cx1, sy * chw), ct, (0, sy)))
		lines.append(((nx1, sy * chw), (nx1, sy * nh), nt, (1, 0)))  # east gable shoulders
	apse = [(cx1, -chw), (ax, -ahw), (ax, ahw), (cx1, chw)]
	for i in range(3):
		a, b = apse[i], apse[i + 1]
		lines.append((a, b, ct, (b[1] - a[1], -(b[0] - a[0]))))
	if not skip_tower:
		t0, t1, th = tw["x0"], tw["x1"], tw["hw"]
		lines += [((t0, -th), (t1, -th), 0.9, (0, -1)), ((t0, th), (t1, th), 0.9, (0, 1)),
				  ((t0, -th), (t0, th), 0.9, (-1, 0)), ((t1, -th), (t1, th), 0.9, (1, 0))]
	for i, (a, b, t, nrm) in enumerate(lines):
		if b[0] < a[0]:
			a, b = b, a
		if abs(b[0] - a[0]) < 1e-6:
			if not (x_lo <= a[0] <= x_hi):
				continue
			pa, pb = a, b
		else:
			ta = max(0.0, (x_lo - a[0]) / (b[0] - a[0]))
			tb = min(1.0, (x_hi - a[0]) / (b[0] - a[0]))
			if tb - ta <= 0.02:
				continue
			pa = (a[0] + (b[0] - a[0]) * ta, a[1] + (b[1] - a[1]) * ta)
			pb = (a[0] + (b[0] - a[0]) * tb, a[1] + (b[1] - a[1]) * tb)
		dx, dy = pb[0] - pa[0], pb[1] - pa[1]
		if dy * nrm[0] - dx * nrm[1] < 0:  # seg_wall's normal is (dy, -dx)
			pa, pb = pb, pa
		wall, ln = T.seg_wall(pa, pb)
		footing(m, wall, 0.0, ln, t, S, sd + i)
	# buttress stubs
	for sy in (-1, 1):
		for bx in nv["buttress_x"]:
			if x_lo + 0.4 < bx < x_hi - 0.4:
				m.box((bx, sy * (nh + nv["buttress_proj"] / 2), 0.14), (0.8, nv["buttress_proj"], 0.28), R["wall"],
					  top=R["rubble"])
	fbox = (-p["footprint_m"][0] / 2 + 0.1, -p["footprint_m"][1] / 2 + 0.1, p["footprint_m"][0] / 2 - 0.1,
			p["footprint_m"][1] / 2 - 0.1)
	free = (x_lo + 0.3, -nh + 0.6, x_hi - 0.3, nh - 0.6)
	clip = (x_lo + 0.1, -nh + 0.3, x_hi - 0.1, nh - 0.3)
	for i, (u, v, rx_, ry_) in enumerate(c["ash"]):
		blob(m, free[0] + (free[2] - free[0]) * u, free[1] + (free[3] - free[1]) * v, rx_, ry_, 0.03, 14, seed + 42 + i,
			 clip, R["ash"])
	for i, (u, v, rx_, ry_) in enumerate(c["low_mounds"]):
		low_mound(m, free[0] + (free[2] - free[0]) * u, free[1] + (free[3] - free[1]) * v, rx_, ry_, R["rubble"],
				  seed + 50 + i, fbox)
	scatter_debris(m, R, c["debris"], free, fbox, seed + 60)
	return fbox


def cross_wall(m, R, x, y0, y1, ztop, seed, notch=0.6, face=1):
	"""Broken cross-wall / rubble bank closing a remnant toward the drive strip (faces +X)."""
	S2 = {"outer": R["interior"], "outer_high": R["interior_burnt"], "inner": R["interior"], "inner_high": R["interior_burnt"],
		  "top": R["rubble"], "reveal": R["wall_burnt"]}
	wc = y1 - y0
	ctop = V.jag_profile(wc, ztop * 0.85, ztop * 0.75, [(wc * 0.35, ztop, 1.4)], seed, amp=0.28, step=0.5, zmax=ztop,
						 zmin=1.4)
	wall = P.Wall((x, y0, 0), (1, 0, 0)) if face > 0 else P.Wall((x, y1, 0), (-1, 0, 0))
	V.ruin_wall(m, wall, wc, ctop, [(wc * notch, wc * notch + 0.9, 1.1, 9.0)], 0.45, S2,
				zsplit=1.2, end_left="outer", end_right="outer")


# ------------------------------------------------------------------------------------------------ church, -X
def church_xn(spec, p, R):
	"""Broken church, remnant at -X (rd 8): the west tower stands as a gutted shell to 15-20 m (broken belfry, the
	clock hole, a breach in its east arch), the nave's west gable wings stand to 6-9.5 m beside it with short
	returns of the long walls; a rubble bank closes the remnant toward the drive strip; the rest of the plan is a low
	burnt floor with broken footings, buttress stubs, fallen slates, limestone blocks and charred roof timbers."""
	c = p["ruin_xn"]
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	rd, rh = p["rd_xn"], p["rh_xn"]
	tw, nv, ch = church_plan(p)
	t0, t1, th = tw["x0"], tw["x1"], tw["hw"]
	nx0, nh, nt = nv["x0"], nv["hw"], nv["t"]
	xr0 = -fx / 2 + 0.15
	xr1 = xr0 + rd
	sd = c["seed"]
	S = surfs(R)
	tt = 0.9
	W = 2 * th
	# ---- tower: four broken walls (south / north between west and east)
	bz = tw["belfry_z"]
	west = V.jag_profile(W, c["west_top"][0], c["west_top"][1], [(W * 0.3, rh, 1.6)], sd, amp=0.5, step=0.7, zmax=rh,
						 zmin=8.0)
	V.ruin_wall(m, P.Wall((t0, th, 0), (-1, 0, 0)), W, west,
				[(th - 1.05, th + 1.05, 0.0, 3.4), (th - 0.4, th + 0.4, tw["lancet_z"], tw["lancet_z"] + 2.6),
				 (th - 1.15, th - 0.35, bz, bz + 2.6), (th + 0.35, th + 1.15, bz, bz + 2.3)], tt, S, zsplit=c.get("tower_zsplit", 6.0))
	south = V.jag_profile(W, c["south_top"][0], c["south_top"][1], [], sd + 1, amp=0.6, step=0.7, zmax=rh, zmin=6.0)
	V.ruin_wall(m, P.Wall((t0, -th, 0), (0, -1, 0)), W, south,
				[(0.0, tt, 0.0, 30.0), (W - tt, W, 0.0, 30.0), (th - 0.8, th + 0.8, tw["clock_z"] - 0.8, tw["clock_z"] + 0.8),
				 (th - 1.15, th - 0.35, bz, bz + 2.6)], tt, S, zsplit=c.get("tower_zsplit", 6.0))
	north = V.jag_profile(W, c["north_top"][0], c["north_top"][1], [(W * 0.6, rh - 0.4, 1.2)], sd + 2, amp=0.6, step=0.7,
						  zmax=rh, zmin=6.0)
	V.ruin_wall(m, P.Wall((t1, th, 0), (0, 1, 0)), W, north,
				[(0.0, tt, 0.0, 30.0), (W - tt, W, 0.0, 30.0), (th + 0.35, th + 1.15, bz, bz + 2.6)], tt, S, zsplit=c.get("tower_zsplit", 6.0))
	east = V.jag_profile(W, c["east_top"][0], c["east_top"][1], [(W * 0.2, c["east_top"][0] + 2.5, 1.2)], sd + 3, amp=0.7,
						 step=0.6, zmax=rh - 1.5, zmin=6.0)
	V.ruin_wall(m, P.Wall((t1, -th, 0), (1, 0, 0)), W, east, [(th - 1.4, th + 1.4, 0.0, 5.6)], tt, S, zsplit=c.get("tower_zsplit", 6.0))
	# west-corner buttress stumps
	for sy, h in ((-1, c["buttress_h"][0]), (1, c["buttress_h"][1])):
		T.stepped_buttress(m, t0 + 0.5, sy * th, sy, 1.0, 0.75, h, R["wall"], R["rubble"], axis="y", z_mid=h * 0.7)
	# charred belfry beams across the tower top, rubble heap inside the tower base
	Rj = G.rng(sd + 5)
	for i, y in enumerate(c["belfry_beams_y"]):
		z = bz - 0.6 - 0.8 * Rj.random()
		V.beam(m, (t0 + tt - 0.1, y, z), (t1 - tt + 0.1 - 1.2 * Rj.random(), y + (Rj.random() - 0.5) * 0.6, z - 1.2 * Rj.random()),
			   (0.26, 0.3), R["char"])
	heap(m, (t0 + t1) / 2 + 0.3, 0.2, 2.3, 2.3, c["tower_heap"], R["rubble"], sd + 6, (t0 + tt, -th + tt, t1 - 0.05, th - tt))
	# a bell fallen into the tower base, half buried
	bx, by = (t0 + t1) / 2 - 0.6, -0.9
	m.cyl((bx, by, 1.1), (bx + 0.25, by + 0.9, 1.6), 0.45, 10, R["bronze"], cap_surf=R["void"], r1=0.75, caps=(True, True))
	# ---- nave west gable wings and long-wall returns
	for sy in (-1, 1):
		wa, wb = c["wing_top"]
		top = V.jag_profile(nh - th, wa, wb, [], sd + 10 + sy, amp=0.4, step=0.5, zmax=rh - 8, zmin=3.0)
		if sy < 0:  # wall frame runs from y = -th toward -nh
			wall = P.Wall((nx0, -th, 0), (-1, 0, 0))
		else:  # from y = nh toward th
			wall = P.Wall((nx0, nh, 0), (-1, 0, 0))
			top = [(nh - th - s, z) for s, z in reversed(top)]
		V.ruin_wall(m, wall, nh - th, top, [], 1.0, S, zsplit=4.0)
		Lr = xr1 - 0.1 - nx0
		ra, rb = c["return_top"]
		tp = V.jag_profile(Lr, ra, rb, [], sd + 14 + sy, amp=0.3, step=0.45, zmax=rh - 9, zmin=1.0)
		if sy < 0:
			wall = P.Wall((nx0, -nh, 0), (0, -1, 0))
			V.ruin_wall(m, wall, Lr, tp, [(0.0, 1.0, 0.0, 30.0)], nt, S, zsplit=3.0, end_right="top")
		else:
			wall = P.Wall((nx0 + Lr, nh, 0), (0, 1, 0))
			tp = [(Lr - s, z) for s, z in reversed(tp)]
			V.ruin_wall(m, wall, Lr, tp, [(Lr - 1.0, Lr, 0.0, 30.0)], nt, S, zsplit=3.0, end_left="top")
		T.stepped_buttress(m, nx0 + 0.45, sy * nh, sy, 0.8, fy / 2 - 0.15 - nh, c["corner_buttress_h"], R["wall"],
						   R["rubble"], z_mid=c["corner_buttress_h"] * 0.6)
	# rubble heaps against the wings and in front, the cross bank toward the strip
	for i, (hx_, hy_, rx_, ry_, h) in enumerate(c["heaps"]):
		heap(m, hx_, hy_, rx_, ry_, h, R["rubble"], sd + 20 + i, (xr0 + 0.05, -fy / 2 + 0.15, xr1 - 0.05, fy / 2 - 0.15))
	cross_wall(m, R, xr1 - 0.5, -nh + nt, -th, c["cross_h"], sd + 9)
	cross_wall(m, R, xr1 - 0.5, th, nh - nt, c["cross_h"], sd + 19, notch=0.3)
	# fallen spire section leaning on the bank, charred rafters
	o = m.push(G.translate((xr1 - 1.5, 2.2, 0.15)) @ G.rotate((0, 0, 1), 18) @ G.rotate((0, 1, 0), -24))
	m.box((0, 0, 0.9), (2.4, 1.6, 0.12), R["roof_burnt"])
	m.pop(o)
	for (a, b) in c["rafters"]:
		V.beam(m, tuple(a), tuple(b), (0.2, 0.2), R["char"])
	# ---- the rest
	church_ground(m, p, R, c, xr1 + 0.1, fx / 2 - 0.15, sd + 100, skip_tower=True, floor_from=nx0 + 1.0)
	return m


# ------------------------------------------------------------------------------------------------ church, +X
def church_xp(spec, p, R):
	"""Broken church, remnant at +X (rd 5): the canted apse and the end of the chancel walls stand to 5-8 m with
	empty lancet openings, a rubble bank closes them toward the drive strip; the tower and nave are down to a low
	rubble spread, footings and debris."""
	c = p["ruin_xp"]
	m = G.Mesh("Body")
	fx, fy = p["footprint_m"]
	rd, rh = p["rd_xp"], p["rh_xp"]
	tw, nv, ch = church_plan(p)
	cx0, cx1, chw, ct = ch["x0"], ch["x1"], ch["hw"], ch["t"]
	ax, ahw = ch["apse_x"], ch["apse_hw"]
	xr1 = fx / 2 - 0.15
	xr0 = xr1 - rd
	sd = c["seed"]
	S = surfs(R)
	apse = [(cx1, -chw), (ax, -ahw), (ax, ahw), (cx1, chw)]
	tops = c["apse_tops"]
	for i in range(3):
		wall, ln = T.seg_wall(apse[i], apse[i + 1])
		tp = V.jag_profile(ln, tops[i][0], tops[i][1], [(ln * 0.5, tops[i][2], 0.8)], sd + i, amp=0.35, step=0.45,
						   zmax=rh, zmin=2.5)
		V.ruin_wall(m, wall, ln, tp, [(ln / 2 - 0.45, ln / 2 + 0.45, ch["win_z"], ch["win_z"] + 3.0)], ct, S, zsplit=3.0)
	for sy in (-1, 1):
		m.box((ax + 0.14, sy * (ahw - 0.05), 2.0), (0.28, 0.6, 4.0), R["wall"], top=R["rubble"], skip=("-x",))
		Lr = cx1 - (xr0 + 0.1)
		ra, rb = c["return_top"]
		tp = V.jag_profile(Lr, ra, rb, [], sd + 5 + sy, amp=0.3, step=0.45, zmax=rh, zmin=1.0)
		if sy < 0:
			wall = P.Wall((xr0 + 0.1, -chw, 0), (0, -1, 0))
			V.ruin_wall(m, wall, Lr, tp, [(Lr - 0.15, Lr, 0.0, 30.0)], ct, S, zsplit=3.0, end_left="top")
		else:
			wall = P.Wall((cx1, chw, 0), (0, 1, 0))
			tp = [(Lr - s, z) for s, z in reversed(tp)]
			V.ruin_wall(m, wall, Lr, tp, [(0.0, 0.15, 0.0, 30.0)], ct, S, zsplit=3.0, end_right="top")
	inner = (xr0 + 0.6, -chw + ct, xr1 - 0.6, chw - ct)
	for i, (hx_, hy_, rx_, ry_, h) in enumerate(c["heaps"]):
		heap(m, hx_, hy_, rx_, ry_, h, R["rubble"], sd + 20 + i, (xr0 + 0.05, -chw + ct, ax - ct, chw - ct))
	cross_wall(m, R, xr0 + 0.05, -chw + ct, chw - ct, c["cross_h"], sd + 9, notch=0.55, face=-1)
	for (a, b) in c["rafters"]:
		V.beam(m, tuple(a), tuple(b), (0.18, 0.18), R["char"])
	o = m.push(G.translate((cx1 + 0.9, -1.2, 0.2)) @ G.rotate((0, 0, 1), -12) @ G.rotate((0, 1, 0), 28))
	m.box((0, 0, 0.8), (2.0, 1.5, 0.1), R["roof_burnt"])
	m.pop(o)
	# ---- the rest: the tower and nave down to a low rubble spread
	fbox = church_ground(m, p, R, c, -fx / 2 + 0.15, xr0 - 0.1, sd + 100)
	t0, t1, th = tw["x0"], tw["x1"], tw["hw"]
	for i, (u, v, rx_, ry_) in enumerate(c["tower_spread"]):
		low_mound(m, t0 + (t1 - t0) * u, -th + 2 * th * v, rx_, ry_, R["rubble"], sd + 200 + i, fbox)
	return m


RUINS = {"church": (church_xn, church_xp)}
