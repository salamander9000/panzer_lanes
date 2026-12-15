"""Village kit r2, houses part: building parts on top of the world kit's geom.py / parts.py (imported read-only from
assets/source/world/buildings/). Pure Python (no bpy).

Blender axes: X = footprint x (width), Y = footprint z (Blender -Y = Godot +Z = the front), Z up, metres. Wall parts work
in a P.Wall frame: x along the wall (left to right seen from outside), -y out of the wall, z up.
"""
import math

import geom as G
import parts as P


def plate(m, s, z0, z1, w, y_front, depth, surf, top=None, sides=None):
	"""Box on a wall (wall frame): centred at s, from z0 to z1, front face at y_front (< 0 = proud), back face
	(against the wall) left out."""
	m.box((s, y_front + depth / 2, (z0 + z1) / 2), (w, depth, z1 - z0), surf, top=top, sides=sides, skip=("+y",))


def win(m, wall, s, z0, w, h, S, shutters="open", panes=(2, 3), curtains=True, surround=False, sill=True,
		lintel=True, flower_box=False, glass="glass", rail=False, fw=0.07, louvre=False):
	"""Window on a wall: s = centre along the wall, z0 = sill height (bottom of the glass), w x h glass.
	S: role -> surface (frame, glass, glass_lit, curtain, sill, lintel, surround, shutter, flowers, planter, iron).
	shutters: open | closed | none. panes = (columns, rows) of the glazing bars."""
	old = m.push(wall.xf())
	z1 = z0 + h
	if surround:  # dressed stone surround (encadrement), proud 3 cm
		plate(m, s, z0 - fw - 0.1, z1 + fw + 0.16, w + 2 * fw + 0.28, -0.035, 0.05, S["surround"])
	plate(m, s, z0 - fw, z1 + fw, w + 2 * fw, -0.06, 0.07, S["frame"])
	yg = -0.066
	m.face([(s - w / 2, yg, z0), (s + w / 2, yg, z0), (s + w / 2, yg, z1), (s - w / 2, yg, z1)], S[glass])
	if curtains:
		yc = yg - 0.003
		cw = w * 0.24
		for sg in (-1, 1):
			a, b = (s - w / 2, s - w / 2 + cw) if sg < 0 else (s + w / 2 - cw, s + w / 2)
			m.face([(a, yc, z0 + h * 0.12), (b, yc, z0 + h * 0.12), (b, yc, z1), (a, yc, z1)], S["curtain"])
	yb = yg - 0.007
	bw = 0.035
	nx, ny = panes
	for i in range(1, nx):
		x = s - w / 2 + w * i / nx
		m.face([(x - bw / 2, yb, z0), (x + bw / 2, yb, z0), (x + bw / 2, yb, z1), (x - bw / 2, yb, z1)], S["frame"])
	for j in range(1, ny):
		z = z0 + h * j / ny
		m.face([(s - w / 2, yb, z - bw / 2), (s + w / 2, yb, z - bw / 2), (s + w / 2, yb, z + bw / 2),
				(s - w / 2, yb, z + bw / 2)], S["frame"])
	if shutters == "open":
		sw = w / 2 + fw * 0.3
		for sg in (-1, 1):
			c = s + sg * (w / 2 + fw + sw / 2 + (0.06 if surround else 0.02))
			plate(m, c, z0 - fw + 0.02, z1 + fw - 0.02, sw, -0.075, 0.08, S["shutter"])
	elif shutters == "closed":
		plate(m, s, z0 - fw + 0.01, z1 + fw - 0.01, w + 2 * fw - 0.02, -0.1, 0.11, S["shutter"])
	if sill:
		plate(m, s, z0 - fw - 0.08, z0 - fw, w + 2 * fw + 0.16, -0.13, 0.13, S["sill"])
	if lintel and not surround:
		plate(m, s, z1 + fw, z1 + fw + 0.2, w + 2 * fw + 0.24, -0.05, 0.06, S["lintel"])
	if flower_box:
		zb = z0 - fw
		plate(m, s, zb, zb + 0.17, w + 0.1, -0.25, 0.24, S["planter"])
		plate(m, s, zb + 0.17, zb + 0.3, w + 0.02, -0.23, 0.15, S["flowers"])
	if rail:  # wrought-iron balconette rail across the lower part of a French window
		zr = z0 + 0.95
		plate(m, s, zr - 0.04, zr, w + 0.2, -0.2, 0.04, S["iron"])
		plate(m, s, z0 + 0.12, z0 + 0.16, w + 0.2, -0.2, 0.04, S["iron"])
		for k in range(5):
			x = s - (w + 0.16) / 2 + (w + 0.16) * k / 4
			plate(m, x, z0 + 0.16, zr - 0.04, 0.025, -0.19, 0.025, S["iron"])
	m.pop(old)


def door(m, wall, s, w, h, S, step=True, lintel=True, fanlight=0.0, leaf="door", frame="door_frame", hood=None,
		 double=False, step_depth=0.26):
	"""Door on a wall: plank leaf w x h, frame, stone lintel, a step, optional glazed fanlight (height) and hood
	(dict(w, depth, roof, edge))."""
	old = m.push(wall.xf())
	fw = 0.09
	plate(m, s, 0.0, h + fanlight + fw, w + 2 * fw, -0.05, 0.06, S[frame])
	if double:
		for sg in (-1, 1):
			plate(m, s + sg * w / 4, 0.02, h - 0.02, w / 2 - 0.03, -0.075, 0.03, S[leaf])
	else:
		plate(m, s, 0.02, h - 0.02, w - 0.02, -0.075, 0.03, S[leaf])
	if fanlight > 0:
		y = -0.056
		m.face([(s - w / 2, y, h + 0.03), (s + w / 2, y, h + 0.03), (s + w / 2, y, h + fanlight - 0.02),
				(s - w / 2, y, h + fanlight - 0.02)], S["glass"])
	if lintel:
		plate(m, s, h + fanlight + fw, h + fanlight + fw + 0.22, w + 2 * fw + 0.36, -0.08, 0.08, S["lintel"])
	if step:
		plate(m, s, 0.0, 0.16, w + 0.5, -step_depth, step_depth, S["step"])
	m.pop(old)
	if hood:
		P.canopy(m, wall, s, hood["w"], h + fanlight + 0.45, hood["roof"], hood["edge"], depth=hood.get("depth", 0.26),
				 drop=0.12)


def chimney(m, cx, cy, z0, z1, sx, sy, body, cap, pot, pots=2, axis="x", band=None):
	"""Chimney stack from z0 (inside the roof) to z1 (top of the pots); pots in a row along axis; optional
	brick / stone band (oversailing course) below the cap."""
	cap_h = 0.1
	pot_h = 0.32 if pots else 0.0
	zt = z1 - pot_h - cap_h
	m.box((cx, cy, (z0 + zt) / 2), (sx, sy, zt - z0), body, bevel=0.025)
	if band:
		m.box((cx, cy, zt - 0.22), (sx + 0.08, sy + 0.08, 0.12), band)
	m.box((cx, cy, zt + cap_h / 2), (sx + 0.1, sy + 0.1, cap_h), cap, bevel=0.02)
	span = (sx if axis == "x" else sy) * 0.5
	for i in range(pots):
		d = (i - (pots - 1) / 2) * (span / max(1, pots - 1) if pots > 1 else 0)
		px, py = (cx + d, cy) if axis == "x" else (cx, cy + d)
		m.box((px, py, zt + cap_h + pot_h / 2), (0.19, 0.19, pot_h), pot, bevel=0.015)


def gable_dormer(m, x, w, yf, zb, zt, y_back, S, kd=1.0, ovs=0.12, ovf=0.14, win_w=0.7, win_h=0.8, win_z=None,
				 panes=(2, 2), roof_t=0.1, face="dormer_face", cheek="dormer_cheek"):
	"""Gabled dormer on a -Y facing roof slope (house frame): front face in the plane y = yf from zb (below the main
	roof surface) to its eave zt and the apex, body running back to y_back (hidden in the main roof), a small gable
	roof (pitch kd) with ridge along Y, a window in the face."""
	hw = w / 2
	apex = zt + kd * hw
	poly = [(x - hw, zb), (x + hw, zb), (x + hw, zt), (x, apex), (x - hw, zt)]
	m.prism(poly, (0, yf, 0), (1, 0, 0), (0, 0, 1), (0, y_back - yf, 0), S[cheek], cap0=S[face], cap1=None,
			edge_surfs=[S[cheek], S[cheek], S[cheek], S[cheek], S[cheek]])
	zr = apex + roof_t * 1.4
	we = hw + ovs
	ze = zr - kd * we
	for sg in (-1, 1):
		A = (x, yf - ovf, zr)
		B = (x + sg * we, yf - ovf, ze)
		C = (x + sg * we, y_back, ze)
		D = (x, y_back, zr)
		pts = [A, B, C, D] if sg > 0 else [D, C, B, A]
		m.slab(pts, roof_t, S["roof"], S["verge"])
	m.box((x, (yf - ovf + y_back) / 2, zr + 0.03), (0.16, y_back - yf + ovf, 0.08), S["ridge"])
	wall = P.Wall((x - hw, yf, 0), (0, -1, 0))
	wz = win_z if win_z is not None else zt - win_h - 0.12
	win(m, wall, hw, wz, win_w, win_h, S, shutters="none", panes=panes, curtains=True, sill=True, lintel=False,
		fw=0.06)


def hipped_dormer(m, x, w, yf, zb, zt, y_back, S, kd=0.9, ov=0.14, win_w=0.7, win_h=0.75, panes=(2, 2)):
	"""Hipped dormer ('capucine') on a -Y facing slope: flat-fronted box, three-sided hipped cap."""
	hw = w / 2
	m.box((x, (yf + y_back) / 2, (zb + zt) / 2), (w, y_back - yf, zt - zb), S["dormer_cheek"],
		  sides={"-y": S["dormer_face"]}, skip=("+z", "+y"))
	we = hw + ov
	ze = zt + 0.04
	zr = ze + kd * we
	E1, E2 = (x - we, yf - ov, ze), (x + we, yf - ov, ze)
	E3, E4 = (x + we, y_back, ze), (x - we, y_back, ze)
	R1, R2 = (x, yf - ov + we, zr), (x, y_back, zr)
	m.face([E1, E2, R1], S["roof"])
	m.face([E2, E3, R2, R1], S["roof"])
	m.face([E4, E1, R1, R2], S["roof"])
	# fascia strip under the eave (front and sides)
	for a, b in ((E1, E2), (E2, E3), (E4, E1)):
		dn = (0, 0, -0.09)
		q = [G.add(a, dn), G.add(b, dn), b, a]
		n, _ = G.face_normal(q)
		c = G.mul(G.add(a, b), 0.5)
		if G.dot(n, (c[0] - x, c[1] - (yf + y_back) / 2, 0)) < 0:
			q.reverse()
		m.face(q, S["verge"])
	# hip / ridge caps
	for a, b in ((R1, R2), (R1, E1), (R1, E2)):
		d = G.sub(b, a)
		ln = G.length(d)
		side = G.norm(G.cross(d, (0, 0, 1)))
		h = 0.06
		up = (0, 0, 0.05)
		q0, q1 = G.add(a, G.mul(side, h)), G.add(b, G.mul(side, h))
		q2, q3 = G.add(b, G.mul(side, -h)), G.add(a, G.mul(side, -h))
		for tri in ([q0, q1, G.add(b, up), G.add(a, up)], [q2, q3, G.add(a, up), G.add(b, up)]):
			n, _ = G.face_normal(tri)
			if n[2] < 0:
				tri.reverse()
			m.face(tri, S["ridge"])
	wall = P.Wall((x - hw, yf, 0), (0, -1, 0))
	win(m, wall, hw, zt - win_h - 0.12, win_w, win_h, S, shutters="none", panes=panes, curtains=True, sill=True,
		lintel=False, fw=0.06)


def beam(m, a, b, size, surf, up=(0, 0, 1)):
	"""Square-section beam from point a to point b (size = (width, height) of the section)."""
	d = G.sub(b, a)
	ln = G.length(d)
	ax = G.norm(d)
	ref = up if abs(G.dot(ax, up)) < 0.95 else (1, 0, 0)
	e1 = G.norm(G.cross(ref, ax))
	e2 = G.cross(ax, e1)
	r = ((ax[0], e1[0], e2[0]), (ax[1], e1[1], e2[1]), (ax[2], e1[2], e2[2]))
	old = m.push(G.Xf(r, G.mul(G.add(a, b), 0.5)))
	m.box((0, 0, 0), (ln, size[0], size[1]), surf)
	m.pop(old)


def wall_beam(m, a, z_a, b, z_b, width, depth, surf, y_front):
	"""Timber on a wall face (wall frame): from (a, z_a) to (b, z_b) in the wall plane, `width` wide, its front at
	y_front, back face left out. Studs, rails and braces of a timber frame."""
	dx, dz = b - a, z_b - z_a
	ln = math.hypot(dx, dz)
	if ln < 1e-4:
		return
	ux, uz = dx / ln, dz / ln
	nx, nz = -uz * width / 2, ux * width / 2
	y0, y1 = y_front, y_front + depth
	p = [(a + nx, z_a + nz), (b + nx, z_b + nz), (b - nx, z_b - nz), (a - nx, z_a - nz)]
	front = [(q[0], y0, q[1]) for q in p]
	n, _ = G.face_normal(front)
	if n[1] > 0:
		front.reverse()
	m.face(front, surf)
	for i in range(4):
		j = (i + 1) % 4
		q = [(p[i][0], y0, p[i][1]), (p[j][0], y0, p[j][1]), (p[j][0], y1, p[j][1]), (p[i][0], y1, p[i][1])]
		c = ((p[i][0] + p[j][0]) / 2 - (a + b) / 2, (p[i][1] + p[j][1]) / 2 - (z_a + z_b) / 2)
		n, _ = G.face_normal(q)
		if n[0] * c[0] + n[2] * c[1] < 0:
			q.reverse()
		m.face(q, surf)


# ------------------------------------------------------------------------------------------------ ruins
def _pip(pt, poly):
	x, y = pt
	inside = False
	n = len(poly)
	for i in range(n):
		a, b = poly[i], poly[(i + 1) % n]
		if (a[1] > y) != (b[1] > y):
			xc = a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1])
			if x < xc:
				inside = not inside
	return inside


def profile_z(top, s):
	"""Piecewise-linear top profile [(s, z), ...] (s increasing) at s."""
	if s <= top[0][0]:
		return top[0][1]
	for (a, za), (b, zb) in zip(top, top[1:]):
		if a <= s <= b:
			return za + (zb - za) * (s - a) / max(1e-9, b - a)
	return top[-1][1]


def ruin_pieces(width, top, holes, zsplit=None):
	"""Outline polygons (s, z) of a broken wall 0..width under the jagged top profile, with rectangular holes
	(sa, sb, za, zb) (za = 0: a door / breach). Pieces are vertical strips between hole edges, cut at zsplit (the
	sooted upper part gets its own surface). Returns [(poly, 'low' | 'high')]."""
	holes = [(max(0.0, h[0]), min(width, h[1]), h[2], h[3]) for h in holes if h[1] > 0.0 and h[0] < width]
	cuts = sorted(set([0.0, width] + [h[0] for h in holes] + [h[1] for h in holes]))
	out = []

	def top_between(a, b, zmin):
		pts = [(b, max(zmin, profile_z(top, b)))]
		for s, z in reversed(top):
			if a < s < b:
				pts.append((s, max(zmin, z)))
		pts.append((a, max(zmin, profile_z(top, a))))
		return pts

	def add(a, b, zlo, kind_split=True):
		tp = top_between(a, b, zlo)
		zmax = max(z for _, z in tp)
		if zmax < zlo + 0.06:
			return
		zmin_top = min(z for _, z in tp)
		if kind_split and zsplit is not None and zlo < zsplit - 0.05 and zmin_top > zsplit + 0.15:
			out.append(([(a, zlo), (b, zlo), (b, zsplit), (a, zsplit)], "low"))
			out.append(([(a, zsplit), (b, zsplit)] + tp, "high"))
		else:
			out.append(([(a, zlo), (b, zlo)] + tp, "low" if (zsplit is None or zlo < zsplit) else "high"))

	for a, b in zip(cuts, cuts[1:]):
		if b - a < 0.02:
			continue
		hole = next((h for h in holes if h[0] <= a + 1e-6 and h[1] >= b - 1e-6), None)
		if hole is None:
			add(a, b, 0.0)
		else:
			if hole[2] > 0.02:
				out.append(([(a, 0.0), (b, 0.0), (b, hole[2]), (a, hole[2])], "low"))
			add(a, b, hole[3])
	# clean: drop duplicate consecutive points
	res = []
	for poly, kind in out:
		clean = []
		for p in poly:
			p = (round(p[0], 5), round(p[1], 5))
			if not clean or p != clean[-1]:
				clean.append(p)
		if len(clean) > 2 and clean[0] == clean[-1]:
			clean.pop()
		if len(clean) >= 3:
			res.append((clean, kind))
	return res


def ruin_wall(m, wall, width, top, holes, t, S, zsplit=None, s0=0.0, end_left="outer", end_right="outer"):
	"""Thick broken wall on a P.Wall frame from s0 to s0 + width (thickness t into the building). Surfaces: outer
	(lower outside), outer_high (sooted upper outside), inner / inner_high, top (broken crowns), reveal (sides of holes
	and breaches); end_left / end_right: role of the two wall ends ('outer' for a corner, 'top' for a broken end).
	Faces between two pieces (internal) are left out."""
	pieces = ruin_pieces(width, top, holes, zsplit)
	polys = [p for p, _ in pieces]
	old = m.push(wall.xf())
	for poly, kind in pieces:
		n = len(poly)
		area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
		pp = poly if area > 0 else list(reversed(poly))
		es, skip = [], []
		for i in range(n):
			a, b = pp[i], pp[(i + 1) % n]
			dx, dz = b[0] - a[0], b[1] - a[1]
			ln = math.hypot(dx, dz)
			nx, nz = dz / ln, -dx / ln  # outward normal of a CCW outline
			mid = ((a[0] + b[0]) / 2 + nx * 0.02, (a[1] + b[1]) / 2 + nz * 0.02)
			if mid[1] < 0.0:
				es.append(S["outer"])
				continue
			if any(_pip(mid, q) for q in polys if q is not poly):
				es.append(S["outer"])
				skip.append(i)
				continue
			if mid[0] < 0.0:
				es.append(S[end_left] if end_left != "outer" else S["outer"])
			elif mid[0] > width:
				es.append(S[end_right] if end_right != "outer" else S["outer"])
			elif abs(dx) < 1e-4 or abs(nx) > 0.9:
				es.append(S["reveal"])
			else:
				es.append(S["top"] if nz > 0 else S["reveal"])
		pts = [(p[0] + s0, p[1]) for p in pp]
		outer = S["outer_high"] if kind == "high" else S["outer"]
		inner = S["inner_high"] if kind == "high" else S["inner"]
		m.prism(pts, (0, 0, 0), (1, 0, 0), (0, 0, 1), (0, t, 0), outer, cap0=outer, cap1=inner, edge_surfs=es,
				skip_edges=tuple(skip))
	m.pop(old)


def jag_profile(width, z_left, z_right, peaks, seed, amp=0.28, step=0.55, zmax=None, zmin=0.4):
	"""Jagged top profile from z_left at s = 0 to z_right at s = width; peaks: [(s, z)] raised points (the chimney,
	a gable stub). Seeded noise, clamped to [zmin, zmax]."""
	R = G.rng(seed)
	n = max(2, int(width / step))
	pts = []
	for i in range(n + 1):
		s = width * i / n
		if 0 < i < n:
			s += (R.random() - 0.5) * step * 0.5
		z = z_left + (z_right - z_left) * s / width
		for ps, pz, pw in peaks:
			f = max(0.0, 1 - abs(s - ps) / pw)
			z = z + (pz - z) * f
		if 0 < i < n:
			z += (R.random() - 0.5) * 2 * amp
		if zmax is not None:
			z = min(z, zmax)
		pts.append((s, max(zmin, z)))
	return pts


def mirror_x(mesh, name=None):
	"""Mirror a mesh in X (x -> -x) with the face winding flipped; faces and their order stay, so a mirrored copy can
	share the UV islands of its source."""
	out = G.Mesh(name or mesh.name)
	out.verts = [(-v[0] + 0.0, v[1], v[2]) for v in mesh.verts]
	out.faces = [tuple(reversed(f)) for f in mesh.faces]
	out.surfs = list(mesh.surfs)
	return out
