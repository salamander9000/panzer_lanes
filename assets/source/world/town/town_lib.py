"""Town kit (vt_), shared helpers on top of the world kit's geom.py / parts.py and the village houses' vk_parts.py
(imported read-only). Pure Python (no bpy).

Blender axes: X = footprint x (width), Y = footprint z (depth), Z up, metres; the main facade faces Blender -Y = Godot +Z.

TMesh is a geom.Mesh whose faces carry a *node* tag ("Body", "roof_front", "beam_0", ...): the builder exports one
mesh node per tag (same material, same atlas), so the view can animate the roof slopes and beams of a breaking
building. Each node's origin is its hinge (pivot), see node_pivot().
"""
import math

import geom as G
import parts as P
import vk_parts as V


class TMesh(G.Mesh):
	"""geom.Mesh with a node tag per face (self.node is the current tag) and optional explicit pivots."""

	def __init__(self, name="Body"):
		super().__init__(name)
		self.node = "Body"
		self.fnodes = []
		self.pivots = {}

	def face(self, pts, surf):
		n = len(self.faces)
		super().face(pts, surf)
		if len(self.faces) > n:
			self.fnodes.append(self.node)

	def tag(self, name):
		old = self.node
		self.node = name
		return old

	def nodes(self):
		"""Node names in order of first appearance ("Body" first)."""
		out = ["Body"] if "Body" in self.fnodes else []
		for n in self.fnodes:
			if n not in out:
				out.append(n)
		return out

	def retag(self, src, fn):
		"""Re-tag every face tagged src: fn(points, normal) -> new tag."""
		for i, f in enumerate(self.faces):
			if self.fnodes[i] != src:
				continue
			pts = [self.verts[j] for j in f]
			n, _ = G.face_normal(pts)
			self.fnodes[i] = fn(pts, n)


def centroid(pts):
	k = 1.0 / len(pts)
	return (sum(p[0] for p in pts) * k, sum(p[1] for p in pts) * k, sum(p[2] for p in pts) * k)


def gable_split(prefix, y_ridge=0.0):
	"""Tagger for a gable roof with the ridge along X: front (-Y) / back (+Y) slope by normal, else by centroid."""

	def fn(pts, n):
		if n[1] < -0.15:
			return prefix + "_front"
		if n[1] > 0.15:
			return prefix + "_back"
		return prefix + ("_front" if centroid(pts)[1] < y_ridge else "_back")

	return fn


def hip_split(prefix, x_ridge, y_ridge=0.0):
	"""Tagger for a hipped roof (ridge along X from -x_ridge to x_ridge at y_ridge): four slopes."""

	def fn(pts, n):
		c = centroid(pts)
		ax, ay = abs(n[0]), abs(n[1])
		if max(ax, ay) > 0.15:
			if ax > ay:
				return prefix + ("_left" if n[0] < 0 else "_right")
			return prefix + ("_front" if n[1] < 0 else "_back")
		if c[0] < -x_ridge - 0.05:
			return prefix + "_left"
		if c[0] > x_ridge + 0.05:
			return prefix + "_right"
		return prefix + ("_front" if c[1] < y_ridge else "_back")

	return fn


def node_pivot(m, node, idx):
	"""The node's hinge in Blender coordinates: explicit m.pivots[node] or a rule by name: *_front = eave line at
	min y, *_back = max y, *_left = min x, *_right = max x (all at the lowest z, centred along the eave); others = base
	centre (lowest z). Body = the origin."""
	if node == "Body":
		return (0.0, 0.0, 0.0)
	if node in m.pivots:
		return tuple(m.pivots[node])
	vs = [m.verts[j] for i in idx for j in m.faces[i]]
	lo = [min(v[k] for v in vs) for k in range(3)]
	hi = [max(v[k] for v in vs) for k in range(3)]
	c = [(lo[k] + hi[k]) / 2 for k in range(3)]
	if node.endswith("_front"):
		return (c[0], lo[1], lo[2])
	if node.endswith("_back"):
		return (c[0], hi[1], lo[2])
	if node.endswith("_left"):
		return (lo[0], c[1], lo[2])
	if node.endswith("_right"):
		return (hi[0], c[1], lo[2])
	return (c[0], c[1], lo[2])


def node_extras(node):
	"""Animation hints per node (Godot axes: X right, Y up, Z = front)."""
	if node == "Body":
		return {}
	kind = "beam" if node.startswith("beam") else "roof"
	e = {"anim": kind}
	if node.endswith("_front"):
		e.update({"hinge_axis": "x", "inward": [0, 0, -1]})
	elif node.endswith("_back"):
		e.update({"hinge_axis": "x", "inward": [0, 0, 1]})
	elif node.endswith("_left"):
		e.update({"hinge_axis": "z", "inward": [1, 0, 0]})
	elif node.endswith("_right"):
		e.update({"hinge_axis": "z", "inward": [-1, 0, 0]})
	elif node == "roof_pavilion":
		e.update({"hinge_axis": "x", "inward": [0, 0, -1]})  # pediment cross roof hinged on the pediment's front foot
	elif node == "roof_lean":
		e.update({"hinge_axis": "z", "inward": [1, 0, 0]})  # mono roof hinged on the main wall top, falls toward +X
	elif node.startswith("beam_post"):
		e.update({"hinge_axis": "x"})  # a post: origin at its foot, topples
	elif node.startswith("beam_lean"):
		e.update({"hinge_axis": "z"})  # the lean-to front beam: origin at its wall end
	elif node.startswith("beam"):
		e.update({"hinge_axis": "x"})  # an attic truss across the building: origin at the front end of its tie beam
	else:
		e.update({"hinge_axis": "none"})  # spire, lantern, apse, lean-to roof: origin at the base centre, drops / tilts
	return e


# ------------------------------------------------------------------------------------------------ wall details
def arch_outline(s, z0, w, h, kind="pointed", n=3):
	"""Convex outline (CCW in the wall plane x, z) of an opening w wide from z0 to its crown z0 + h: pointed
	(equilateral two-centred arch), round (semicircle) or flat."""
	hw = w / 2
	if kind == "flat":
		return [(s - hw, z0), (s + hw, z0), (s + hw, z0 + h), (s - hw, z0 + h)]
	if kind == "round":
		zs = z0 + h - hw
		pts = [(s - hw, z0), (s + hw, z0)]
		for k in range(0, 2 * n + 1):
			a = math.pi * k / (2 * n)
			pts.append((s + hw * math.cos(a), zs + hw * math.sin(a)))
		return pts
	rise = w * math.sqrt(3) / 2
	zs = z0 + h - rise
	pts = [(s - hw, z0), (s + hw, z0), (s + hw, zs)]
	for k in range(1, n + 1):
		a = math.radians(60.0 * k / n)
		pts.append((s - hw + w * math.cos(a), zs + w * math.sin(a)))
	for k in range(1, n + 1):
		a = math.radians(120.0 + 60.0 * k / n)
		pts.append((s + hw + w * math.cos(a), zs + w * math.sin(a)))
	pts[-1] = (s - hw, zs)
	return pts


def grow(poly, d):
	"""Offset a convex CCW outline outward by d (vertex normals from the centroid: good enough for arches)."""
	cx = sum(p[0] for p in poly) / len(poly)
	cz = sum(p[1] for p in poly) / len(poly)
	out = []
	for i, p in enumerate(poly):
		a, b = poly[i - 1], poly[(i + 1) % len(poly)]
		# average of the two edge normals
		n1 = (p[1] - a[1], -(p[0] - a[0]))
		n2 = (b[1] - p[1], -(b[0] - p[0]))
		l1 = math.hypot(*n1) or 1.0
		l2 = math.hypot(*n2) or 1.0
		nx, nz = n1[0] / l1 + n2[0] / l2, n1[1] / l1 + n2[1] / l2
		ln = math.hypot(nx, nz) or 1.0
		nx, nz = nx / ln, nz / ln
		if nx * (p[0] - cx) + nz * (p[1] - cz) < 0:
			nx, nz = -nx, -nz
		out.append((p[0] + nx * d, p[1] + nz * d))
	return out


def plate_poly(m, poly, y_front, depth, surf, edge=None):
	"""A plate with a convex outline (wall frame x, z) whose front face lies at y_front (< 0 = proud), back left out."""
	m.prism(poly, (0, y_front, 0), (1, 0, 0), (0, 0, 1), (0, depth, 0), surf, cap0=surf, cap1=None,
			edge_surfs=[edge or surf] * len(poly))


def face_poly(m, poly, y, surf):
	m.face([(p[0], y, p[1]) for p in poly], surf)


def arched_window(m, wall, s, z0, w, h, S, kind="pointed", glass="glass", mullion=True, surround=0.16,
				  louvre=None, sill=True, n=3):
	"""Arched (lancet / round-headed) window on a wall: dressed surround, recessed glass (or a louvre board: a belfry
	opening), one mullion and a transom bar, a sill."""
	old = m.push(wall.xf())
	o = arch_outline(s, z0, w, h, kind, n)
	if surround > 0:
		g = [(x, max(z, max(0.0, z0 - surround))) for x, z in grow(o, surround)]
		plate_poly(m, g, -0.04, 0.05, S["surround"])
	face_poly(m, o, -0.045, S[louvre] if louvre else S[glass])
	if mullion and not louvre:
		bw = 0.05
		zt = max(z for _, z in o) - 0.05
		m.face([(s - bw / 2, -0.05, z0), (s + bw / 2, -0.05, z0), (s + bw / 2, -0.05, zt), (s - bw / 2, -0.05, zt)],
			   S["iron"])
		zm = z0 + h * 0.45
		m.face([(s - w / 2, -0.05, zm - 0.025), (s + w / 2, -0.05, zm - 0.025), (s + w / 2, -0.05, zm + 0.025),
				(s - w / 2, -0.05, zm + 0.025)], S["iron"])
	if sill:
		V.plate(m, s, z0 - 0.12, z0, w + 2 * surround + 0.1, -0.14, 0.14, S["sill"])
	m.pop(old)


def clock(m, wall, s, zc, r, S, n=12):
	"""Clock face on a wall: stone ring, white dial, iron hands (ten past ten)."""
	old = m.push(wall.xf())
	ring = [(s + (r + 0.12) * math.cos(2 * math.pi * k / n), zc + (r + 0.12) * math.sin(2 * math.pi * k / n))
			for k in range(n)]
	plate_poly(m, ring, -0.06, 0.07, S["surround"])
	dial = [(s + r * math.cos(2 * math.pi * k / n), zc + r * math.sin(2 * math.pi * k / n)) for k in range(n)]
	face_poly(m, dial, -0.065, S["dial"])
	for ang, ln, wd in ((60.0, r * 0.62, 0.07), (150.0, r * 0.85, 0.05)):
		a = math.radians(ang)
		ux, uz = math.cos(a), math.sin(a)
		px, pz = -uz * wd / 2, ux * wd / 2
		q = [(s + px, zc + pz), (s - px, zc - pz), (s - px + ux * ln, zc - pz + uz * ln), (s + px + ux * ln, zc + pz + uz * ln)]
		face_poly(m, q, -0.072, S["iron"])
	m.pop(old)


def seg_wall(a, b):
	"""P.Wall along the segment a -> b (plan points), outward normal on the right of a -> b seen from above when
	the outline runs clockwise, i.e. n = (dy, -dx)."""
	dx, dy = b[0] - a[0], b[1] - a[1]
	ln = math.hypot(dx, dy)
	return P.Wall((a[0], a[1], 0.0), (dy / ln, -dx / ln, 0.0)), ln


def wall_band(m, pts, z0, z1, surf, closed=True):
	"""Vertical wall faces along a plan polyline (outward normal = (dy, -dx)), z0 .. z1."""
	n = len(pts)
	rng = range(n) if closed else range(n - 1)
	for i in rng:
		a, b = pts[i], pts[(i + 1) % n]
		m.face([(a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1)], surf)


def stepped_buttress(m, x, y_wall, sgn, w, proj, z1, surf, cap, axis="y", z_mid=None):
	"""Two-stage buttress against a wall (axis y: wall plane y = y_wall, projecting toward sgn * y; axis x: wall
	plane x = y_wall, projecting toward sgn * x). Sloped weathering caps."""
	zm = z_mid if z_mid is not None else z1 * 0.55
	stages = ((0.0, zm, proj, 0.35), (zm, z1, proj * 0.62, 0.45))
	for z0, za, pr, ch in stages:
		# profile in (out, z): wall-face side at out=0
		prof = [(0.0, z0), (pr, z0), (pr, za - ch), (0.0, za)]
		edge = [surf, surf, cap, surf]
		if axis == "y":
			org = (x - w / 2, y_wall, 0.0)
			u, v, ww = (0, sgn, 0), (0, 0, 1), (w, 0, 0)
		else:
			org = (y_wall, x - w / 2, 0.0)
			u, v, ww = (sgn, 0, 0), (0, 0, 1), (0, w, 0)
		m.prism(prof, org, u, v, ww, surf, cap0=surf, cap1=surf, edge_surfs=edge, skip_edges=(3,))


def truss(m, x, y0, y1, z_tie, rise, surf, name, t=0.2):
	"""An attic truss across Y at x: tie beam from y0 to y1 at z_tie and two principal rafters to the apex (under the
	roof). Tagged as its own node (pivot at the front end of the tie beam)."""
	old = m.tag(name)
	ym = (y0 + y1) / 2
	V.beam(m, (x, y0, z_tie), (x, y1, z_tie), (t, t), surf)
	V.beam(m, (x, y0 + 0.1, z_tie + 0.1), (x, ym, z_tie + rise), (t * 0.8, t * 0.8), surf)
	V.beam(m, (x, y1 - 0.1, z_tie + 0.1), (x, ym, z_tie + rise), (t * 0.8, t * 0.8), surf)
	V.beam(m, (x, ym, z_tie + 0.1), (x, ym, z_tie + rise - 0.1), (t * 0.7, t * 0.7), surf)
	m.pivots[name] = (x, y0, z_tie)
	m.tag(old)


def shell(m, x0, x1, y0, y1, t, z_eave, gable_top, surf_in, surf_top, floor=None, sides=("front", "back", "left", "right"),
		  gables=("left", "right")):
	"""Inner faces of a rectangular shell (walls x0..x1, y0..y1 outer, thickness t), wall tops at z_eave on the long
	sides and up to gable_top(y) (the roof underside) on the gable sides, and an optional floor. Seen only when the
	roof nodes are animated away."""
	a0, a1, b0, b1 = x0 + t, x1 - t, y0 + t, y1 - t
	if "front" in sides:
		m.face([(a1, b0, 0.02), (a0, b0, 0.02), (a0, b0, z_eave), (a1, b0, z_eave)], surf_in)
		m.face([(x0, y0, z_eave), (x1, y0, z_eave), (a1, b0, z_eave), (a0, b0, z_eave)], surf_top)
	if "back" in sides:
		m.face([(a0, b1, 0.02), (a1, b1, 0.02), (a1, b1, z_eave), (a0, b1, z_eave)], surf_in)
		m.face([(x1, y1, z_eave), (x0, y1, z_eave), (a0, b1, z_eave), (a1, b1, z_eave)], surf_top)
	for side, xa, sg in (("left", a0, 1), ("right", a1, -1)):
		if side not in sides:
			continue
		if side in gables:
			pts = [(xa, b0, 0.02), (xa, b1, 0.02), (xa, b1, gable_top(b1)), (xa, (b0 + b1) / 2, gable_top((b0 + b1) / 2)),
				   (xa, b0, gable_top(b0))]
		else:
			pts = [(xa, b0, 0.02), (xa, b1, 0.02), (xa, b1, z_eave), (xa, b0, z_eave)]
		if sg < 0:
			pts.reverse()
		m.face(pts, surf_in)
	if floor:
		m.face([(a0, b0, 0.03), (a1, b0, 0.03), (a1, b1, 0.03), (a0, b1, 0.03)], floor)


def slab_quad(m, a, b, c, d, t, top, edge):
	"""A roof plane a, b, c, d (CCW seen from above) thickened downward by t (top face + edges)."""
	q = [a, b, c, d]
	n, _ = G.face_normal(q)
	if n[2] < 0:
		q.reverse()
	m.slab(q, t, top, edge)


def flag(m, base, tip, w, h, surfs):
	"""A stiff flag hung from the tip of a pole: vertical stripes in the x-z plane facing -y, then the pole."""
	n = len(surfs)
	for i, s in enumerate(surfs):
		x0 = tip[0] + w * i / n
		x1 = tip[0] + w * (i + 1) / n
		y = tip[1]
		m.face([(x0, y, tip[2] - h), (x1, y, tip[2] - h), (x1, y, tip[2]), (x0, y, tip[2])], s)
		m.face([(x1, y + 0.01, tip[2] - h), (x0, y + 0.01, tip[2] - h), (x0, y + 0.01, tip[2]), (x1, y + 0.01, tip[2])], s)
