"""Town kit (vt_): the breakable buildings (church, town hall, two terraced shops, workshop) and their broken states.
Pure Python on town_lib.TMesh (geom.Mesh with node tags). Key dimensions come from the spec (specs/*.json), small
part sizes and construction logic are here. Reuses the village houses' parts and broken-state builder read-only
(../village/houses/houses.py, vk_parts.py).

Blender axes: X = footprint x (width), Y = footprint z (depth), Z up; origin = footprint centre on the ground; the main
facade faces Blender -Y = Godot +Z. Intact meshes carry node tags: Body (walls, everything fixed), roof_* (roof
slopes, dormers, spire, lantern: one node each) and beam_* (attic trusses, lean-to posts); the hinge of each node is
town_lib.node_pivot().
"""
import math

import geom as G
import houses as Hs
import parts as P
import town_lib as T
import vk_parts as V


def roles(spec, p):
	return Hs.roles(spec, p)


# ================================================================================================ church
def church(spec, p):
	"""Normandy town church: west tower (three stages: west door, clock, paired louvred belfry openings, corbelled
	cornice) under an octagonal slate broach spire with an iron cross; aisleless nave under a steep slate roof,
	stepped buttresses between tall lancet windows, a small gabled south porch on the square side; a lower chancel
	with a three-sided apse (canted chevet) at +X; stone cross on the nave's east gable."""
	R = roles(spec, p)
	m = T.TMesh()
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	tw, nv, ch = p["tower"], p["nave"], p["chancel"]
	tx0, tx1, th = tw["x0"], tw["x1"], tw["hw"]
	tcx = (tx0 + tx1) / 2
	ztw = tw["top"]
	# ---------------------------------------------------------------- tower
	Hs.rect_walls(m, tx0, tx1, -th, th, 0.0, ztw, R["wall"])
	Hs.plinth(m, tx0, tx1, -th, th, 0.6, R["plinth"], sides=("front", "back", "left"))
	for z in tw["courses"]:
		for sd, (c, s, skip) in {"f": ((tcx, -th - 0.05, z), (tx1 - tx0 + 0.2, 0.1, 0.2), ("+y",)),
								 "b": ((tcx, th + 0.05, z), (tx1 - tx0 + 0.2, 0.1, 0.2), ("-y",)),
								 "l": ((tx0 - 0.05, 0, z), (0.1, 2 * th, 0.2), ("+x",)),
								 "r": ((tx1 + 0.05, 0, z), (0.1, 2 * th, 0.2), ("-x",))}.items():
			m.box(c, s, R["coping"], skip=skip)
	# corbelled cornice under the spire
	zc = ztw - 0.35
	for c, s, skip in (((tcx, -th - 0.06, zc), (tx1 - tx0 + 0.24, 0.12, 0.35), ("+y",)),
					   ((tcx, th + 0.06, zc), (tx1 - tx0 + 0.24, 0.12, 0.35), ("-y",)),
					   ((tx0 - 0.06, 0, zc), (0.12, 2 * th, 0.35), ("+x",)),
					   ((tx1 + 0.06, 0, zc), (0.12, 2 * th, 0.35), ("-x",))):
		m.box(c, s, R["coping"], skip=skip)
	# west-corner buttresses (projecting north / south)
	for sy in (-1, 1):
		T.stepped_buttress(m, tx0 + 0.5, sy * th, sy, 1.0, 0.75, tw["buttress_z"], R["wall"], R["coping"], axis="y")
	# west door (pointed, deep surround), lancet above, clock on the south face, belfry openings on all faces
	ww = P.Wall((tx0, th, 0), (-1, 0, 0))  # s = th - y
	T.arched_window(m, ww, th, 0.0, 1.9, 3.7, R, kind="pointed", glass="door", mullion=False, surround=0.3, sill=False)
	old = m.push(ww.xf())
	V.plate(m, th, 0.0, 0.12, 2.8, -0.1, 0.1, R["step"])
	m.pop(old)
	T.arched_window(m, ww, th, tw["lancet_z"], 0.8, 2.6, R, kind="pointed", glass="glass")
	sw = P.Wall((tx0, -th, 0), (0, -1, 0))  # s = x - tx0
	T.clock(m, sw, th, tw["clock_z"], 0.72, R)
	nw = P.Wall((tx1, th, 0), (0, 1, 0))  # s = tx1 - x
	ew = P.Wall((tx1, -th, 0), (1, 0, 0))  # s = y + th
	for wall in (ww, sw, nw, ew):
		for ds in (-0.75, 0.75):
			T.arched_window(m, wall, th + ds, tw["belfry_z"], 0.78, 2.6, R, kind="pointed", louvre="louvre",
							surround=0.14, sill=True)
	# lead floor of the belfry top (hidden under the spire; seen when the spire falls)
	m.face([(tx0, -th, ztw - 0.02), (tx1, -th, ztw - 0.02), (tx1, th, ztw - 0.02), (tx0, th, ztw - 0.02)], R["lead"])
	# ---------------------------------------------------------------- spire (node roof_spire)
	old_t = m.tag("roof_spire")
	zb, zt = ztw - 0.05, tw["spire_top"]
	ap = tw["spire_apothem"]
	r8 = ap / math.cos(math.radians(22.5))
	oct_ = [(tcx + r8 * math.cos(math.radians(22.5 + 45 * k)), r8 * math.sin(math.radians(22.5 + 45 * k))) for k in range(8)]
	apex = (tcx, 0.0, zt)
	for k in range(8):
		a, b = oct_[k], oct_[(k + 1) % 8]
		m.face([(a[0], a[1], zb), (b[0], b[1], zb), apex], R["spire"])
		# hip roll
		hdir = G.norm(G.sub(apex, (a[0], a[1], zb)))
		side = G.norm(G.cross(hdir, (0, 0, 1)))
		q0 = G.add((a[0], a[1], zb), G.mul(side, 0.07))
		q1 = G.add(apex, G.mul(side, 0.02))
		q2 = G.add(apex, G.mul(side, -0.02))
		q3 = G.add((a[0], a[1], zb), G.mul(side, -0.07))
		up = (0, 0, 0.05)
		for tri in ([q0, q1, G.add(q1, up), G.add(q0, up)], [q2, q3, G.add(q3, up), G.add(q2, up)]):
			n, _ = G.face_normal(tri)
			if G.dot(n, (a[0] - tcx, a[1], 0.0)) < 0:
				tri.reverse()
			m.face(tri, R["spire_ridge"])
	# broaches over the four corners of the square tower top
	hb = tw["broach_h"]
	for k in (0, 2, 4, 6):
		a, b = oct_[k], oct_[(k + 1) % 8]
		sxy = (math.cos(math.radians(45 + 45 * k)), math.sin(math.radians(45 + 45 * k)))
		cq = (tcx + math.copysign(th - 0.06, sxy[0]), math.copysign(th - 0.06, sxy[1]), zb)
		mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, zb)
		t_ = hb / (zt - zb)
		tp = G.lerp(mid, apex, t_)
		for tri in ([(a[0], a[1], zb), cq, tp], [cq, (b[0], b[1], zb), tp]):
			n, _ = G.face_normal(tri)
			if n[2] < 0:
				tri.reverse()
			m.face(tri, R["spire"])
	# iron cross and ball on the apex
	m.box((tcx, 0, zt - 0.05), (0.22, 0.22, 0.2), R["iron"], bevel=0.04)
	m.box((tcx, 0, (zt + H) / 2), (0.08, 0.08, H - zt), R["iron"])
	m.box((tcx, 0, H - 0.35), (0.08, 0.55, 0.07), R["iron"])
	m.tag(old_t)
	# ---------------------------------------------------------------- nave
	nx0, nx1, nh = nv["x0"], nv["x1"], nv["hw"]
	ne, nr = nv["eave"], nv["ridge"]
	tr = 0.25
	Hs.rect_walls(m, nx0, nx1, -nh, nh, 0.0, ne, R["wall"], sides=("front", "back"))
	old = m.tag("roof_nave")
	o2 = m.push(G.translate(((nx0 + nx1) / 2, 0.0, 0.0)))
	top, bot, Y0 = P.gable_roof(m, nx1 - nx0, 2 * nh, ne, nr, 0.1, nv["ov"], R["roof"], R["verge"], R["soffit"], tr=tr,
								ridge=R["ridge"], ends=(True, True))
	m.pop(o2)
	m.tag(old)
	m.retag("roof_nave", T.gable_split("roof_nave"))
	k_n = (nr - ne - tr) / nh

	def under_n(y):
		return nr - tr - k_n * abs(y)

	# west gable wings beside the tower, east gable over the chancel roof
	for sy in (-1, 1):
		pts = [(nx0, sy * th, 0.0), (nx0, sy * nh, 0.0), (nx0, sy * nh, ne), (nx0, sy * th, under_n(th))]
		if sy > 0:
			pts.reverse()
		m.face(pts, R["wall"])
	m.face([(nx1, -nh, 0.0), (nx1, nh, 0.0), (nx1, nh, ne), (nx1, 0.0, under_n(0.0)), (nx1, -nh, ne)], R["wall"])
	Hs.plinth(m, nx0, nx1, -nh, nh, 0.6, R["plinth"], sides=("front", "back"))
	# stone cross on the east gable apex
	m.box((nx1 + 0.05, 0, nr + 0.35), (0.22, 0.22, 0.9), R["coping"])
	m.box((nx1 + 0.05, 0, nr + 0.55), (0.18, 0.62, 0.18), R["coping"])
	# buttresses and lancets on both long walls
	for sy in (-1, 1):
		for bx in nv["buttress_x"]:
			T.stepped_buttress(m, bx, sy * nh, sy, 0.8, nv["buttress_proj"], nv["buttress_z"], R["wall"], R["coping"])
	fw = P.Wall((nx0, -nh, 0), (0, -1, 0))  # s = x - nx0
	bw = P.Wall((nx1, nh, 0), (0, 1, 0))  # s = nx1 - x
	for x in nv["win_x"]:
		if abs(x - nv["porch_x"]) > 1.0:
			T.arched_window(m, fw, x - nx0, nv["win_z"], nv["win_w"], nv["win_h"], R, kind="pointed")
		T.arched_window(m, bw, nx1 - x, nv["win_z"], nv["win_w"], nv["win_h"], R, kind="pointed")
	# south porch (gabled, stone) with the door behind its arch
	px = nv["porch_x"]
	pw, pd, pe, pa = 2.8, nv["porch_d"], 3.0, 4.25
	yp = -nh - pd
	prof = [(px - pw / 2, 0.0), (px + pw / 2, 0.0), (px + pw / 2, pe), (px, pa), (px - pw / 2, pe)]
	m.prism(prof, (0, yp, 0), (1, 0, 0), (0, 0, 1), (0, pd, 0), R["coping"], cap0=R["coping"], cap1=None,
			edge_surfs=[R["coping"]] * 5)
	pwall = P.Wall((px - pw / 2, yp, 0), (0, -1, 0))
	old = m.push(pwall.xf())
	T.face_poly(m, T.arch_outline(pw / 2, 0.0, 1.6, 2.75, "round", 3), -0.01, R["void"])
	V.plate(m, pw / 2, 0.0, 0.14, pw - 0.1, -0.1, 0.1, R["step"])
	m.pop(old)
	for sg in (-1, 1):
		a = (px, yp - 0.12, pa + 0.12)
		b = (px + sg * (pw / 2 + 0.15), yp - 0.12, pe - 0.02)
		c = (px + sg * (pw / 2 + 0.15), -nh + 0.02, pe - 0.02)
		d = (px, -nh + 0.02, pa + 0.12)
		T.slab_quad(m, a, b, c, d, 0.1, R["roof"], R["verge"])
	# ---------------------------------------------------------------- chancel and apse
	cx0, cx1, chw = ch["x0"], ch["x1"], ch["hw"]
	ce, cr = ch["eave"], ch["ridge"]
	Hs.rect_walls(m, cx0, cx1, -chw, chw, 0.0, ce, R["wall"], sides=("front", "back"))
	old = m.tag("roof_chancel")
	o2 = m.push(G.translate(((cx0 - 0.1 + cx1) / 2, 0.0, 0.0)))
	ctop, cbot, CY0 = P.gable_roof(m, cx1 - cx0 + 0.1, 2 * chw, ce, cr, 0.0, ch["ov"], R["roof"], R["verge"], R["soffit"],
								   tr=0.2, ridge=R["ridge"], ends=(False, False))
	m.pop(o2)
	m.tag(old)
	m.retag("roof_chancel", T.gable_split("roof_chancel"))
	Hs.plinth(m, cx0, cx1, -chw, chw, 0.6, R["plinth"], sides=("front", "back"))
	ax, ahw = ch["apse_x"], ch["apse_hw"]
	apse = [(cx1, -chw), (ax, -ahw), (ax, ahw), (cx1, chw)]
	ze = ctop(CY0)
	A = (cx1, 0.0, cr)
	E = [(cx1, -CY0), (ax + ch["ov"], -(ahw + 0.12)), (ax + ch["ov"], ahw + 0.12), (cx1, CY0)]

	def tri_z(p3, q):
		a, b, c = p3
		n = G.cross(G.sub(b, a), G.sub(c, a))
		return a[2] - (n[0] * (q[0] - a[0]) + n[1] * (q[1] - a[1])) / n[2]

	tris = [[(E[i][0], E[i][1], ze), (E[i + 1][0], E[i + 1][1], ze), A] for i in range(3)]
	# apse walls up to the roof plane over each wall corner
	for i in range(3):
		a, b = apse[i], apse[i + 1]
		za, zb2 = tri_z(tris[i], a) - 0.12, tri_z(tris[i], b) - 0.12
		m.face([(a[0], a[1], 0.0), (b[0], b[1], 0.0), (b[0], b[1], zb2), (a[0], a[1], za)], R["wall"])
		wall, ln = T.seg_wall(a, b)
		T.arched_window(m, wall, ln / 2, ch["win_z"], 0.9, 3.0, R, kind="pointed")
		# plinth band
		old = m.push(wall.xf())
		V.plate(m, ln / 2, 0.0, 0.6, ln + 0.06, -0.04, 0.04, R["plinth"])
		m.pop(old)
	# chancel side windows, buttresses on the apse corners
	cfw = P.Wall((cx0, -chw, 0), (0, -1, 0))
	cbw = P.Wall((cx1, chw, 0), (0, 1, 0))
	T.arched_window(m, cfw, ch["win_xc"] - cx0, ch["win_z"], 0.9, 3.0, R, kind="pointed")
	T.arched_window(m, cbw, cx1 - ch["win_xc"], ch["win_z"], 0.9, 3.0, R, kind="pointed")
	for sy in (-1, 1):
		m.box((ax + 0.14, sy * (ahw - 0.05), 2.2), (0.28, 0.6, 4.4), R["wall"], top=R["coping"], skip=("-x",))
	old = m.tag("roof_apse")
	for tri in tris:
		n, _ = G.face_normal(tri)
		if n[2] < 0:
			tri = tri[::-1]
		m.slab(tri, 0.2, R["roof"], R["verge"])
	for i in (1, 2):  # hip rolls
		a = A
		b = (E[i][0], E[i][1], ze)
		d = G.norm(G.sub(b, a))
		side = G.norm(G.cross(d, (0, 0, 1)))
		for sg in (-1, 1):
			q = [G.add(a, G.mul(side, sg * 0.1)), G.add(b, G.mul(side, sg * 0.1)), G.add(b, (0, 0, 0.07)),
				 G.add(a, (0, 0, 0.07))]
			n, _ = G.face_normal(q)
			if n[2] < 0:
				q.reverse()
			m.face(q, R["ridge"])
	m.pivots["roof_apse"] = (cx1, 0.0, ze)
	m.tag(old)
	# ---------------------------------------------------------------- inside (seen when the roofs fall)
	t = nv["t"]

	def gable_n(y):
		return under_n(y) - 0.02

	T.shell(m, nx0, nx1, -nh, nh, t, ne, gable_n, R["interior_shell"], R["wall_top"], floor=R["floor_in"],
			sides=("front", "back", "right"), gables=("right",))
	m.face([(nx0 + t, -th, 0.02), (nx0 + t, th, 0.02), (nx0 + t, th, gable_n(th)), (nx0 + t, -th, gable_n(th))],
		   R["interior_shell"])
	for sy in (-1, 1):
		pts = [(nx0 + t, sy * (nh - t), 0.02), (nx0 + t, sy * th, 0.02), (nx0 + t, sy * th, gable_n(th)),
			   (nx0 + t, sy * (nh - t), gable_n(nh - t))]
		n, _ = G.face_normal(pts)
		if n[0] < 0:
			pts.reverse()
		m.face(pts, R["interior_shell"])
	ct = ch["t"]
	T.shell(m, cx0, cx1, -chw, chw, ct, ce, lambda y: ce, R["interior_shell"], R["wall_top"], floor=R["floor_in"],
			sides=("front", "back"), gables=())
	inner = [(cx1, -chw + ct), (ax - ct, -ahw + ct * 0.4), (ax - ct, ahw - ct * 0.4), (cx1, chw - ct)]
	for i in range(3):
		a, b = inner[i], inner[i + 1]
		za = tri_z(tris[i], a) - 0.2
		zb2 = tri_z(tris[i], b) - 0.2
		m.face([(b[0], b[1], 0.02), (a[0], a[1], 0.02), (a[0], a[1], za), (b[0], b[1], zb2)], R["interior_shell"])
	m.face([(cx1, -chw + ct, 0.03), (ax - ct, -ahw + ct * 0.4, 0.03), (ax - ct, ahw - ct * 0.4, 0.03), (cx1, chw - ct, 0.03)],
		   R["floor_in"])
	for i, x in enumerate(nv["truss_x"]):
		T.truss(m, x, -nh + t, nh - t, ne - 0.1, under_n(0) - ne - 0.05, R["timber"], "beam_%d" % i, t=0.26)
	T.truss(m, (cx0 + cx1) / 2 + 0.5, -chw + ct, chw - ct, ce - 0.1, cbot(0) - ce - 0.05, R["timber"],
			"beam_%d" % len(nv["truss_x"]), t=0.22)
	return m


# ================================================================================================ town hall
def town_hall(spec, p):
	"""Mairie: symmetric pale-limestone block of two storeys on a raised plinth, five-bay front with a projecting
	three-bay centre (avant-corps) under a stone pediment with a clock, hipped slate roof with a small square bell
	lantern on the ridge and two chimneys, double entrance door with fanlight up three steps, the painted MAIRIE
	board, a balcony over the door, two tricolour flags on brackets at the avant-corps corners."""
	R = roles(spec, p)
	m = T.TMesh()
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	hx = fx / 2 - p["ov"]
	yf, yb = p["front_y"], p["back_y"]
	cy = (yf + yb) / 2
	hd = (yb - yf) / 2
	eave = p["eave"]
	ya = p["ac_y"]
	ax = p["ac_hw"]
	z0f = p["floor_z"]
	Hs.rect_walls(m, -hx, hx, yf, yb, 0.0, eave, R["wall"])
	# avant-corps (projecting centre)
	m.face([(-ax, ya, 0), (ax, ya, 0), (ax, ya, eave), (-ax, ya, eave)], R["wall"])
	for sg in (-1, 1):
		q = [(sg * ax, ya, 0), (sg * ax, yf, 0), (sg * ax, yf, eave), (sg * ax, ya, eave)]
		if sg < 0:
			q.reverse()
		m.face(q, R["wall"])
	Hs.plinth(m, -hx, hx, yf, yb, z0f, R["plinth"])
	Hs.plinth(m, -ax, ax, ya, yf, z0f, R["plinth"], sides=("front", "left", "right"))
	o = m.push(G.translate((0, cy, 0)))
	P.quoins(m, 2 * hx, 2 * hd, z0f, eave - 0.25, R["quoin"], course=0.42, long=0.62, short=0.36)
	m.pop(o)
	o = m.push(G.translate((0, (ya + yf) / 2 + 0.3, 0)))
	P.quoins(m, 2 * ax, (yf - ya) + 0.6, z0f, eave - 0.25, R["quoin"], course=0.42, long=0.5, short=0.3)
	m.pop(o)
	# cornice and string course
	o = m.push(G.translate((0, cy, 0)))
	P.cornice(m, 2 * hx, 2 * hd, eave, R["coping"], sides=("-y", "+y"), h=0.28, proud=0.14)
	m.pop(o)
	m.box((0, ya - 0.07, eave - 0.14), (2 * ax + 0.28, 0.14, 0.28), R["coping"], skip=("+y",))
	for x0_, x1_, y in ((-hx, -ax, yf), (ax, hx, yf)):
		m.box(((x0_ + x1_) / 2, y - 0.04, p["band_z"]), (x1_ - x0_, 0.08, 0.18), R["coping"], skip=("+y",))
	m.box((0, ya - 0.04, p["band_z"]), (2 * ax + 0.1, 0.08, 0.18), R["coping"], skip=("+y",))
	# hipped roof (four slope nodes)
	kk = math.tan(math.radians(p["pitch_deg"]))
	ridge_top = eave + kk * hd
	old = m.tag("roof")
	o = m.push(G.translate((0, cy, 0)))
	rtop, ze = P.hip_roof(m, 2 * hx, 2 * hd, eave, ridge_top, p["ov"], R["roof"], R["verge"], fascia_h=0.2, ridge=R["ridge"])
	m.pop(o)
	m.tag(old)
	xr = max(0.05, hx - hd)
	m.retag("roof", T.hip_split("roof", xr, cy))
	zr = ze + kk * (hd + p["ov"])  # ridge line
	# pediment over the avant-corps: a stone gable whose roof runs back into the front slope
	pa = p["pediment_h"]
	yback = yf + (pa + 0.4) / kk
	prof = [(-ax - 0.1, eave - 0.05), (ax + 0.1, eave - 0.05), (0.0, eave + pa)]
	old_t = m.tag("roof_pavilion")  # the pediment's cross roof: falls with the main roof
	m.prism(prof, (0, ya - 0.08, 0), (1, 0, 0), (0, 0, 1), (0, yback - ya + 0.08, 0), R["wall"], cap0=None,
			cap1=None, edge_surfs=[R["wall"], R["roof"], R["roof"]])
	m.pivots["roof_pavilion"] = (0.0, ya - 0.08, eave - 0.05)
	m.tag(old_t)
	m.face([(x, ya - 0.08, z) for x, z in prof], R["wall"])  # the pediment's stone front stays (Body)
	for sg in (-1, 1):  # raking coping on the pediment's front edges
		a = (sg * (ax + 0.18), ya - 0.16, eave - 0.06)
		b = (0.0, ya - 0.16, eave + pa + 0.1)
		V.beam(m, a, b, (0.16, 0.14), R["coping"])
	pw = P.Wall((-ax, ya - 0.08, 0), (0, -1, 0))
	T.clock(m, pw, ax, eave + pa * 0.4, 0.42, R)
	# bell lantern on the ridge (node roof_lantern)
	old = m.tag("roof_lantern")
	lw = p["lantern_w"]
	zl0 = zr - 0.5
	zl1 = zr + p["lantern_base"]
	zl2 = zl1 + p["lantern_open"]
	m.box((0, cy, (zl0 + zl1) / 2), (lw, lw, zl1 - zl0), R["roof"], top=R["lead"])
	for sx in (-1, 1):
		for sy in (-1, 1):
			m.box((sx * (lw / 2 - 0.1), cy + sy * (lw / 2 - 0.1), (zl1 + zl2) / 2), (0.18, 0.18, zl2 - zl1), R["frame"])
	m.box((0, cy, (zl1 + zl2) / 2), (lw - 0.34, lw - 0.34, zl2 - zl1), R["void"])
	m.box((0, cy, zl2 + 0.06), (lw + 0.16, lw + 0.16, 0.12), R["frame"])
	zp = H - p["finial_h"]
	c4 = [(-lw / 2 - 0.08, cy - lw / 2 - 0.08), (lw / 2 + 0.08, cy - lw / 2 - 0.08), (lw / 2 + 0.08, cy + lw / 2 + 0.08),
		  (-lw / 2 - 0.08, cy + lw / 2 + 0.08)]
	for i in range(4):
		a, b = c4[i], c4[(i + 1) % 4]
		m.face([(a[0], a[1], zl2 + 0.12), (b[0], b[1], zl2 + 0.12), (0.0, cy, zp)], R["lead"])
	m.box((0, cy, (zp + H) / 2), (0.07, 0.07, H - zp), R["iron"])
	m.box((0, cy, zp + 0.05), (0.16, 0.16, 0.16), R["iron"], bevel=0.03)
	m.tag(old)
	# chimneys through the rear slope (stacks from the ground: they stand when the roof nodes fall)
	for c in p["chimneys"]:
		V.chimney(m, c["x"], c["y"], 0.05, c["top"], 0.6, 0.9, R["chimney"], R["chimney_cap"], R["pot"], pots=2, axis="y",
				  band=R["chimney_cap"])
	# facades
	W = Hs.walls_of(-hx, hx, yf, yb)
	for side in ("back", "left", "right"):
		wall, conv = W[side]
		Hs.facade(m, wall, conv, p.get(side, []), R)
	fw, conv = W["front"]
	Hs.facade(m, fw, conv, p["front"], R)
	aw = P.Wall((-ax, ya, 0), (0, -1, 0))
	Hs.facade(m, aw, lambda c: c + ax, p["ac_front"], R)
	# entrance on the raised floor: double door with fanlight, steps, MAIRIE board, balcony
	dw = P.Wall((-ax, ya, z0f), (0, -1, 0))
	V.door(m, dw, ax, p["door_w"], p["door_h"], R, step=False, fanlight=0.55, double=True, leaf="door")
	nst = 3
	for i in range(nst):
		d = (nst - i) * p["step_d"]
		m.box((0, ya - d / 2, (i + 0.5) * z0f / nst), (p["door_w"] + 1.4 - 0.2 * i, d, z0f / nst), R["step"])
	sb = p["sign"]
	m.box((0, ya - 0.06, (sb[0] + sb[1]) / 2), (sb[2], 0.12, sb[1] - sb[0]), R["coping"], sides={"-y": R["sign"]},
		  skip=("+y",))
	bz = p["balcony_z"]
	m.box((0, ya - 0.3, bz - 0.09), (3.2, 0.6, 0.18), R["coping"], skip=("+y",))
	old = m.push(G.translate((0, ya - 0.56, 0)))
	m.box((0, 0, bz + 0.85), (3.15, 0.05, 0.06), R["iron"])
	for k in range(13):
		m.box((-1.55 + 3.1 * k / 12, 0, bz + 0.45), (0.03, 0.03, 0.8), R["iron"])
	m.pop(old)
	# tricolour flags on brackets at the avant-corps corners
	fz = p["flag_z"]
	for sg in (-1, 1):
		b = (sg * (ax - 0.25), ya - 0.04, fz)
		tip = (sg * (ax - 0.25), ya - p["flag_reach"], fz + 0.95)
		V.beam(m, b, tip, (0.05, 0.05), R["iron"])
		m.box(b, (0.16, 0.08, 0.3), R["iron"])
		w, h = 0.84, 0.58
		x0 = tip[0] if sg > 0 else tip[0] - w
		cols = [R["flag_blue"], R["flag_white"], R["flag_red"]]
		T.flag(m, b, (x0, tip[1], tip[2] - 0.04), w, h, cols)
	# inside + trusses
	T.shell(m, -hx, hx, yf, yb, 0.5, eave, lambda y: eave, R["interior_shell"], R["wall_top"], floor=R["floor_in"], gables=())
	for i, x in enumerate(p["truss_x"]):
		T.truss(m, x, yf + 0.5, yb - 0.5, eave - 0.1, zr - eave - 0.45, R["timber"], "beam_%d" % i, t=0.24)
	return m


# ================================================================================================ terraced shops
def shop(spec, p):
	"""Terraced town house with a shop: blank party-wall gables flush with the box ends (two shops join side by
	side) with raised fire-wall copings and chimney stacks, painted timber shopfront (big lit windows, glazed door,
	stall risers, fascia board, pilasters) under a striped canvas awning on iron arms, a projecting blade sign,
	shuttered upper floor(s), dormer(s) in the roof."""
	R = roles(spec, p)
	m = T.TMesh()
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	hx = fx / 2 - 0.02
	yf, yb = p["front_y"], p["back_y"]
	cy = (yf + yb) / 2
	hd = (yb - yf) / 2
	eave, ridge = p["eave"], p["ridge_top"]
	tr = 0.2
	ov = p["ov"]
	Hs.rect_walls(m, -hx, hx, yf, yb, 0.0, eave, R["wall"], sides=("front", "back"))
	old = m.tag("roof")
	o = m.push(G.translate((0, cy, 0)))
	top, bot, Y0 = P.gable_roof(m, 2 * hx - 0.3, 2 * hd, eave, ridge, 0.0, ov, R["roof"], R["verge"], R["soffit"], tr=tr,
								ridge=R["ridge"], ends=(False, False))
	m.pop(o)
	m.tag(old)
	m.retag("roof", T.gable_split("roof", cy))
	k = (ridge - eave - tr) / hd

	def under(y):
		return ridge - tr - k * abs(y - cy)

	# party-wall gables (blank) and fire-wall upstands with coping
	fwt = 0.3
	for sx in (-1, 1):
		x = sx * hx
		pts = [(x, yf, 0.0), (x, yb, 0.0), (x, yb, eave), (x, yf, eave)]
		if sx < 0:
			pts.reverse()
		m.face(pts, R["wall"])
		# the gable triangle is the fire wall itself (no coplanar faces): eave line up to 0.18 over the roof
		ya, yb2 = cy - hd - ov + 0.02, cy + hd + ov - 0.02
		prof = [(ya, eave), (yb2, eave), (yb2, top(hd + ov) + 0.18), (cy, top(0) + 0.18), (ya, top(-hd - ov) + 0.18)]
		m.prism(prof, (sx * hx, 0, 0), (0, 1, 0), (0, 0, 1), (-sx * fwt, 0, 0), R["wall"], cap0=R["wall"],
				cap1=R["wall"], edge_surfs=[R["wall"], R["wall"], R["coping"], R["coping"], R["wall"]])
		V.chimney(m, sx * (hx - 0.36), cy + p.get("chimney_dy", 0.0), top(p.get("chimney_dy", 0.0)) - 0.2, H, 0.56,
				  0.95, R["chimney"], R["chimney_cap"], R["pot"], pots=p.get("pots", 2), axis="y", band=R["chimney_cap"])
	Hs.plinth(m, -hx, hx, yf, yb, 0.3, R["plinth"], sides=("back",))
	# string course over the shop, cornice under the eave
	m.box((0, yf - 0.05, p["band_z"]), (2 * hx, 0.1, 0.16), R["coping"], skip=("+y",))
	m.box((0, yf - 0.07, eave - 0.1), (2 * hx, 0.14, 0.2), R["coping"], skip=("+y",))
	# ---- shopfront
	sf = p["shopfront"]
	sx0, sx1, sz = sf["x0"], sf["x1"], sf["top"]
	m.box(((sx0 + sx1) / 2, yf - 0.07, sz / 2), (sx1 - sx0, 0.14, sz), R["shop"], skip=("+y",))
	for x in (sx0, sx1):  # pilasters
		m.box((x, yf - 0.12, sz / 2 + 0.1), (0.36, 0.24, sz + 0.2), R["shop"], top=R["coping"], skip=("+y",))
	ys = yf - 0.14
	for a, b, z0, z1 in sf["glass"]:
		m.face([(a, ys - 0.005, z0), (b, ys - 0.005, z0), (b, ys - 0.005, z1), (a, ys - 0.005, z1)], R["glass_lit"])
		nb = max(1, int(round((b - a) / 0.8)))
		for i in range(1, nb):
			x = a + (b - a) * i / nb
			m.face([(x - 0.03, ys - 0.012, z0), (x + 0.03, ys - 0.012, z0), (x + 0.03, ys - 0.012, z1),
					(x - 0.03, ys - 0.012, z1)], R["shop"])
		zt = z1 - 0.45
		m.face([(a, ys - 0.012, zt - 0.03), (b, ys - 0.012, zt - 0.03), (b, ys - 0.012, zt + 0.03), (a, ys - 0.012, zt + 0.03)],
			   R["shop"])
		m.box(((a + b) / 2, ys - 0.02, z0 / 2), (b - a - 0.1, 0.04, z0 - 0.12), R["shop_panel"], skip=("+y",))
		# goods on the sill inside the window (bread, jars, crates): a low strip of colour
		m.face([(a + 0.1, ys - 0.004, z0), (b - 0.1, ys - 0.004, z0), (b - 0.1, ys - 0.004, z0 + 0.3),
				(a + 0.1, ys - 0.004, z0 + 0.3)], R["goods"])
	for d in sf["doors"]:
		a, b, h = d["x0"], d["x1"], d["h"]
		m.box(((a + b) / 2, ys - 0.02, h / 2), (b - a, 0.04, h), R["shop"], skip=("+y",))
		m.face([(a + 0.12, ys - 0.045, h * 0.4), (b - 0.12, ys - 0.045, h * 0.4), (b - 0.12, ys - 0.045, h - 0.12),
				(a + 0.12, ys - 0.045, h - 0.12)], R["glass_lit"])
		m.face([(a, ys - 0.005, h + 0.06), (b, ys - 0.005, h + 0.06), (b, ys - 0.005, sz - 0.62), (a, ys - 0.005, sz - 0.62)],
			   R["glass"])
		m.box(((a + b) / 2, ys - 0.15, 0.07), (b - a + 0.3, 0.3, 0.14), R["step"], skip=("+y",))
	# fascia board with a small cornice
	m.box(((sx0 + sx1) / 2, yf - 0.12, sz - 0.28), (sx1 - sx0 - 0.3, 0.12, 0.5), R["shop"], sides={"-y": R["sign"]},
		  skip=("+y",))
	m.box(((sx0 + sx1) / 2, yf - 0.16, sz + 0.03), (sx1 - sx0 + 0.3, 0.3, 0.1), R["shop"], skip=("+y",))
	# awning
	for aw in p["awnings"]:
		a0, a1 = aw["x0"], aw["x1"]
		zw, zo, ye = aw["z_wall"], aw["z_out"], -fy / 2 + 0.04
		m.slab([(a0, ye, zo), (a1, ye, zo), (a1, ys - 0.02, zw), (a0, ys - 0.02, zw)], 0.04, R["awning"], R["awning"])
		m.face([(a0, ye, zo - aw["valance"]), (a1, ye, zo - aw["valance"]), (a1, ye, zo), (a0, ye, zo)], R["awning"])
		for sg in (-1, 1):
			x = a0 if sg < 0 else a1
			q = [(x, ye, zo - aw["valance"]), (x, ye + 0.03, zo - aw["valance"]), (x, ye + 0.03, zo), (x, ye, zo)]
			if sg < 0:
				q.reverse()
			m.face(q, R["awning"])
			V.beam(m, (x - sg * 0.15, ys - 0.02, zw - 0.7), (x - sg * 0.15, ye + 0.12, zo - 0.03), (0.04, 0.04), R["iron"])
	# projecting blade sign
	bs = p.get("blade_sign")
	if bs:
		x = bs["x"]
		V.beam(m, (x, yf - 0.02, bs["z"] + 0.35), (x, yf - bs["reach"], bs["z"] + 0.35), (0.05, 0.05), R["iron"])
		m.box((x, yf - bs["reach"] / 2 - 0.08, bs["z"]), (0.06, bs["reach"] - 0.2, bs["h"]), R["blade"])
	# ---- upper floors
	W = Hs.walls_of(-hx, hx, yf, yb)
	for side in ("front", "back"):
		wall, conv = W[side]
		Hs.facade(m, wall, conv, p.get(side, []), R)
	# dormers (part of their roof slope node)
	kd = None
	for d in p.get("dormers", []):
		rear = d.get("rear", False)
		old = m.tag("roof_back" if rear else "roof_front")
		o = m.push(G.translate((0, cy, 0)) @ (G.rotate((0, 0, 1), 180) if rear else G.IDENTITY))
		yfd = -hd + d.get("setback", 0.3)
		zb = top(yfd) - 0.25
		zt = d["zt"]
		kd = d.get("kd", 0.9)
		zr = zt + kd * d["w"] / 2 + 0.14
		y_back = -(ridge - zr - 0.08) / k
		V.gable_dormer(m, d["x"] * (-1 if rear else 1), d["w"], yfd, zb, zt, y_back, R, kd=kd,
					   win_w=d.get("win_w", 0.7), win_h=d.get("win_h", 0.8), face="dormer_face", cheek="dormer_cheek")
		m.pop(o)
		m.tag(old)
	# inside + trusses
	T.shell(m, -hx, hx, yf, yb, 0.4, eave, lambda y: under(y) - 0.02, R["interior_shell"], R["wall_top"], floor=R["floor_in"],
			sides=("front", "back", "left", "right"), gables=("left", "right"))
	for i, x in enumerate(p["truss_x"]):
		T.truss(m, x, yf + 0.4, yb - 0.4, eave - 0.1, under(cy) - eave - 0.05, R["timber"], "beam_%d" % i, t=0.2)
	return m


# ================================================================================================ workshop
def workshop(spec, p):
	"""Village forge / garage: brick-and-limestone single-storey shop under a mossy tile roof, big plank double doors
	with iron straps and a painted board over them, a man door and a window, the tall square forge chimney at the
	rear corner, and an open lean-to on +X (rusty corrugated roof on timber posts) sheltering drums, crates and a
	cart wheel."""
	R = roles(spec, p)
	m = T.TMesh()
	fx, fy = p["footprint_m"]
	H = p["height_m"]
	x0, x1 = p["main_x"]
	yf, yb = p["front_y"], p["back_y"]
	cy = (yf + yb) / 2
	hd = (yb - yf) / 2
	cx = (x0 + x1) / 2
	eave, ridge = p["eave"], p["ridge_top"]
	tr = 0.2
	Hs.rect_walls(m, x0, x1, yf, yb, 0.0, eave, R["wall"], sides=("front", "back"))
	old = m.tag("roof")
	o = m.push(G.translate((cx, cy, 0)))
	top, bot, Y0 = P.gable_roof(m, x1 - x0, 2 * hd, eave, ridge, p["ov_x"], p["ov"], R["roof"], R["verge"], R["soffit"],
								tr=tr, ridge=R["ridge"], ends=(True, True))
	m.pop(o)
	m.tag(old)
	m.retag("roof", T.gable_split("roof", cy))
	k = (ridge - eave - tr) / hd

	def under(y):
		return ridge - tr - k * abs(y - cy)

	for x, sg in ((x0, -1), (x1, 1)):
		pts = [(x, yf, 0.0), (x, yb, 0.0), (x, yb, eave), (x, cy, under(cy)), (x, yf, eave)]
		if sg < 0:
			pts.reverse()
		m.face(pts, R["wall"])
	Hs.plinth(m, x0, x1, yf, yb, 0.45, R["plinth"], sides=("front", "back", "left"))
	o = m.push(G.translate((cx, cy, 0)))
	P.quoins(m, x1 - x0, 2 * hd, 0.45, eave - 0.1, R["quoin"], course=0.34, long=0.5, short=0.3)
	m.pop(o)
	W = Hs.walls_of(x0, x1, yf, yb)
	for side in ("front", "back", "left"):
		wall, conv = W[side]
		Hs.facade(m, wall, conv, p.get(side, []), R)
	# big double doors with iron straps, painted board over them
	bd = p["big_door"]
	fwall, conv = W["front"]
	V.door(m, fwall, conv(bd["c"]), bd["w"], bd["h"], R, step=False, double=True, leaf="door_big", lintel=False)
	old = m.push(fwall.xf())
	s = conv(bd["c"])
	for z in (0.5, bd["h"] - 0.5):
		V.plate(m, s, z - 0.05, z + 0.05, bd["w"] - 0.3, -0.115, 0.04, R["iron"])
	V.plate(m, s, bd["h"] + 0.15, bd["h"] + 0.55, bd["w"] + 0.6, -0.1, 0.1, R["sign"])
	m.pop(old)
	# forge chimney at the rear corner (through the back slope)
	c = p["chimney"]
	V.chimney(m, c["x"], c["y"], 0.05, H, c["w"], c["w"], R["chimney"], R["chimney_cap"], R["pot"],
			  pots=1, band=R["chimney_cap"])
	# ---- lean-to on +X
	lt = p["lean_to"]
	lx0, lx1 = x1, lt["x1"]
	ly0, ly1 = lt["y"]
	zh, zl = lt["z_hi"], lt["z_lo"]
	xe = fx / 2
	slope = (zh - zl) / (xe - lx0)

	def lund(x):
		return zh - 0.12 - slope * (x - lx0)

	m.face([(lx1, ly1, 0), (lx0, ly1, 0), (lx0, ly1, lund(lx0)), (lx1, ly1, lund(lx1))], R["boards"])  # back
	m.face([(lx1, 0.2, 0), (lx1, ly1, 0), (lx1, ly1, lund(lx1)), (lx1, 0.2, lund(lx1))], R["boards"])  # end (rear half)
	old = m.tag("roof_lean")
	T.slab_quad(m, (lx0 - 0.05, ly0 - 0.25, zh), (xe, ly0 - 0.25, zl), (xe, ly1 + 0.25, zl), (lx0 - 0.05, ly1 + 0.25, zh),
				0.1, R["roof_lean"], R["verge"])
	m.pivots["roof_lean"] = (lx0, (ly0 + ly1) / 2, zh)
	m.tag(old)
	for i, (px, py) in enumerate(lt["posts"]):
		old = m.tag("beam_post_%d" % i)
		zt_ = lund(px) - 0.02
		m.box((px, py, zt_ / 2), (0.16, 0.16, zt_), R["timber"])
		m.pivots["beam_post_%d" % i] = (px, py, 0.0)
		m.tag(old)
	old = m.tag("beam_lean")
	V.beam(m, (lx0 + 0.05, ly0 + 0.15, lund(lx0 + 0.3) - 0.12), (lx1 - 0.05, ly0 + 0.15, lund(lx1) - 0.12), (0.16, 0.2),
		   R["timber"])
	m.pivots["beam_lean"] = (lx0, ly0 + 0.15, lund(lx0) - 0.12)
	m.tag(old)
	# floor and contents under the lean-to
	m.face([(lx0, ly0, 0.02), (lx1, ly0, 0.02), (lx1, ly1, 0.02), (lx0, ly1, 0.02)], R["floor_lean"])
	for (x, y, r, h) in lt["drums"]:
		m.cyl((x, y, 0.0), (x, y, h), r, 8, R["drum"], cap_surf=R["drum_top"])
	for (x, y, sx_, sy_, sz_) in lt["crates"]:
		m.box((x, y, sz_ / 2), (sx_, sy_, sz_), R["crate"], bevel=0.02)
	wx, wy = lt["wheel"]
	m.cyl((wx, wy, 0.75), (wx + 0.1, wy, 0.75), 0.72, 12, R["timber"], cap_surf=R["iron"], caps=(True, True))
	ax_, ay_ = lt["anvil"]
	m.box((ax_, ay_, 0.3), (0.45, 0.45, 0.6), R["logs"], bevel=0.03)
	m.box((ax_, ay_, 0.68), (0.7, 0.22, 0.16), R["iron"], bevel=0.02)
	# inside + trusses
	T.shell(m, x0, x1, yf, yb, 0.4, eave, lambda y: under(y) - 0.02, R["interior_shell"], R["wall_top"], floor=R["floor_in"],
			sides=("front", "back", "left", "right"), gables=("left", "right"))
	for i, x in enumerate(p["truss_x"]):
		T.truss(m, x, yf + 0.4, yb - 0.4, eave - 0.1, under(cy) - eave - 0.05, R["timber"], "beam_%d" % i, t=0.2)
	return m


BUILDERS = {"church": church, "town_hall": town_hall, "shop": shop, "workshop": workshop}
