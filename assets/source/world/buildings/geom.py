"""Pure-Python mesh building blocks for the world buildings kit (no bpy: testable outside Blender).

Blender axes: X right (footprint x), Y forward (= Godot -Z, footprint z), Z up, metres. Every face is stored with its
own vertices (flat-shaded low-poly; no shared normals) and a *surface* name (a key of the spec's `surfaces`), which the
bake turns into the painted texture and the exporter maps to the one shared material.

Determinism: no sets / dict iteration in geometry order, vertices rounded to 0.01 mm, pseudo-random values only from
`rng(seed)` (random.Random with a fixed integer seed).

Faces whose normal points straight down (n.z < -0.95) are dropped: the game camera (pitch 55 deg, from above) and the
3/4 renders never see them.
"""
import math
import random

EPS = 1e-9


# ---------------------------------------------------------------- vector maths (tuples)
def add(a, b):
	return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
	return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, s):
	return (a[0] * s, a[1] * s, a[2] * s)


def dot(a, b):
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
	return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def length(a):
	return math.sqrt(dot(a, a))


def norm(a):
	n = length(a)
	return (a[0] / n, a[1] / n, a[2] / n) if n > EPS else (0.0, 0.0, 0.0)


def lerp(a, b, t):
	return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def rng(seed):
	return random.Random(int(seed))


# ---------------------------------------------------------------- transforms (3x3 rotation + translation)
class Xf:
	"""Affine transform: p' = R p + t. R as three rows."""

	def __init__(self, r=((1, 0, 0), (0, 1, 0), (0, 0, 1)), t=(0, 0, 0)):
		self.r = tuple(tuple(float(c) for c in row) for row in r)
		self.t = tuple(float(c) for c in t)

	def __call__(self, p):
		r = self.r
		return (dot(r[0], p) + self.t[0], dot(r[1], p) + self.t[1], dot(r[2], p) + self.t[2])

	def rot(self, v):
		r = self.r
		return (dot(r[0], v), dot(r[1], v), dot(r[2], v))

	def __matmul__(self, o):
		cols = [o.rot(e) for e in ((1, 0, 0), (0, 1, 0), (0, 0, 1))]
		cols = [self.rot(c) for c in cols]
		r = tuple(tuple(cols[j][i] for j in range(3)) for i in range(3))
		return Xf(r, self(o.t))


def translate(t):
	return Xf(t=t)


def rotate(axis, deg, about=(0, 0, 0)):
	"""Rotation by deg around axis (Rodrigues) through point about."""
	x, y, z = norm(axis)
	a = math.radians(deg)
	c, s, C = math.cos(a), math.sin(a), 1 - math.cos(a)
	r = ((c + x * x * C, x * y * C - z * s, x * z * C + y * s),
		 (y * x * C + z * s, c + y * y * C, y * z * C - x * s),
		 (z * x * C - y * s, z * y * C + x * s, c + z * z * C))
	return translate(about) @ Xf(r) @ translate(mul(about, -1))


IDENTITY = Xf()


# ---------------------------------------------------------------- mesh
def face_normal(pts):
	"""Newell normal (works for concave planar polygons)."""
	nx = ny = nz = 0.0
	for i, a in enumerate(pts):
		b = pts[(i + 1) % len(pts)]
		nx += (a[1] - b[1]) * (a[2] + b[2])
		ny += (a[2] - b[2]) * (a[0] + b[0])
		nz += (a[0] - b[0]) * (a[1] + b[1])
	return norm((nx, ny, nz)), 0.5 * length((nx, ny, nz))


class Mesh:
	"""Polygon soup with a surface name per face."""

	def __init__(self, name):
		self.name = name
		self.verts = []
		self.faces = []
		self.surfs = []
		self.xf = IDENTITY
		self.dropped = 0

	# -- transform stack
	def push(self, xf):
		old = self.xf
		self.xf = old @ xf
		return old

	def pop(self, old):
		self.xf = old

	def face(self, pts, surf):
		pts = [self.xf(p) for p in pts]
		pts = [tuple(round(c, 5) + 0.0 for c in p) for p in pts]
		# drop repeated consecutive points
		clean = []
		for p in pts:
			if not clean or p != clean[-1]:
				clean.append(p)
		if len(clean) > 2 and clean[0] == clean[-1]:
			clean.pop()
		if len(clean) < 3:
			return
		n, area = face_normal(clean)
		if area < 1e-6:
			return
		if n[2] < -0.95:
			self.dropped += 1
			return
		base = len(self.verts)
		self.verts.extend(clean)
		self.faces.append(tuple(range(base, base + len(clean))))
		self.surfs.append(surf)

	def tris(self):
		return sum(len(f) - 2 for f in self.faces)

	def bounds(self):
		if not self.verts:
			return None
		lo = tuple(min(v[i] for v in self.verts) for i in range(3))
		hi = tuple(max(v[i] for v in self.verts) for i in range(3))
		return lo, hi

	def extend(self, other):
		base = len(self.verts)
		self.verts.extend(other.verts)
		self.faces.extend(tuple(i + base for i in f) for f in other.faces)
		self.surfs.extend(other.surfs)

	# ------------------------------------------------------------ primitives
	def box(self, c, s, surf, top=None, bevel=0.0, sides=None, skip=()):
		"""Axis-aligned box centre c, size s. top: surface of the +Z face (default surf); sides: dict of
		'+x','-x','+y','-y' -> surface. skip: faces to leave out ('+x', ..., '+z', '-z'). bevel: chamfer of every edge."""
		hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
		sides = sides or {}
		top = top or surf

		def sf(k):
			return top if k == "+z" else sides.get(k, surf)

		if bevel <= 0:
			x0, x1, y0, y1, z0, z1 = c[0] - hx, c[0] + hx, c[1] - hy, c[1] + hy, c[2] - hz, c[2] + hz
			F = {
				"+z": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
				"-z": [(x0, y0, z0), (x0, y1, z0), (x1, y1, z0), (x1, y0, z0)],
				"+x": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
				"-x": [(x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0)],
				"+y": [(x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0)],
				"-y": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
			}
			for k in ("+z", "-z", "+x", "-x", "+y", "-y"):
				if k not in skip:
					self.face(F[k], sf(k))
			return
		b = min(bevel, hx * 0.45, hy * 0.45, hz * 0.45)

		def V(sx, sy, sz, ax):
			# vertex of corner (sx,sy,sz) lying on the face whose normal axis is ax
			p = [sx * (hx - b), sy * (hy - b), sz * (hz - b)]
			p[ax] = (sx, sy, sz)[ax] * (hx, hy, hz)[ax]
			return (c[0] + p[0], c[1] + p[1], c[2] + p[2])

		S = (-1, 1)
		# main faces
		for ax, key in ((0, "x"), (1, "y"), (2, "z")):
			for sg in S:
				k = ("+" if sg > 0 else "-") + key
				if k in skip:
					continue
				o1, o2 = [a for a in (0, 1, 2) if a != ax]
				pts = []
				for a, bb in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
					sv = [0, 0, 0]
					sv[ax] = sg
					sv[o1] = a
					sv[o2] = bb
					pts.append(V(sv[0], sv[1], sv[2], ax))
				n, _ = face_normal(pts)
				want = [0, 0, 0]
				want[ax] = sg
				if dot(n, want) < 0:
					pts.reverse()
				self.face(pts, sf(k))
		# edge chamfers between face axes a1, a2 (signs s1, s2), running along a3; they take the x / y side surface
		for a1, a2 in ((0, 1), (0, 2), (1, 2)):
			a3 = 3 - a1 - a2
			for s1 in S:
				for s2 in S:
					c0 = [0, 0, 0]
					c1 = [0, 0, 0]
					c0[a1] = c1[a1] = s1
					c0[a2] = c1[a2] = s2
					c0[a3], c1[a3] = -1, 1
					quad = [V(*c0, a1), V(*c1, a1), V(*c1, a2), V(*c0, a2)]
					want = [0, 0, 0]
					want[a1], want[a2] = s1, s2
					n, _ = face_normal(quad)
					if dot(n, want) < 0:
						quad.reverse()
					self.face(quad, sides.get(("+" if s1 > 0 else "-") + "xyz"[a1], surf))
		# corner triangles
		for sx in S:
			for sy in S:
				for sz in S:
					tri = [V(sx, sy, sz, 0), V(sx, sy, sz, 1), V(sx, sy, sz, 2)]
					n, _ = face_normal(tri)
					if dot(n, (sx, sy, sz)) < 0:
						tri.reverse()
					self.face(tri, sides.get(("+" if sx > 0 else "-") + "x", surf))

	def prism(self, poly, origin, u, v, w, surf, cap0=None, cap1=None, edge_surfs=None, skip_edges=()):
		"""Polygon (2D list, any orientation) in the plane origin + x u + y v, extruded by vector w.
		cap0 / cap1: surfaces of the start / end caps (None = no cap). edge_surfs: surface per polygon edge."""
		area = 0.0
		for i, a in enumerate(poly):
			b = poly[(i + 1) % len(poly)]
			area += a[0] * b[1] - b[0] * a[1]
		if area < 0:
			poly = list(reversed(poly))
			if edge_surfs:
				es = list(edge_surfs)
				# edge i (p_i -> p_i+1) becomes edge n-2-i after reversal
				n = len(es)
				edge_surfs = [es[(n - 2 - i) % n] for i in range(n)]
			if skip_edges:
				n = len(poly)
				skip_edges = tuple((n - 2 - i) % n for i in skip_edges)
		P = [add(origin, add(mul(u, p[0]), mul(v, p[1]))) for p in poly]
		Q = [add(p, w) for p in P]
		nrm = cross(u, v)
		flip = dot(nrm, w) < 0
		n = len(P)
		for i in range(n):
			if i in skip_edges:
				continue
			j = (i + 1) % n
			quad = [P[i], P[j], Q[j], Q[i]]
			if flip:
				quad.reverse()
			self.face(quad, edge_surfs[i] if edge_surfs else surf)
		if cap1:
			self.face(Q if not flip else list(reversed(Q)), cap1)
		if cap0:
			self.face(list(reversed(P)) if not flip else P, cap0)

	def cyl(self, p0, p1, r, n, surf, cap_surf=None, caps=(False, True), r1=None, phase=0.5):
		"""Prism-cylinder from p0 to p1 with n sides (r1 = end radius)."""
		axis = sub(p1, p0)
		ax = norm(axis)
		ref = (0, 0, 1) if abs(ax[2]) < 0.9 else (1, 0, 0)
		e1 = norm(cross(ax, ref))
		e2 = cross(ax, e1)
		r1 = r if r1 is None else r1
		A, B = [], []
		for i in range(n):
			a = 2 * math.pi * (i + phase) / n
			d = add(mul(e1, math.cos(a)), mul(e2, math.sin(a)))
			A.append(add(p0, mul(d, r)))
			B.append(add(p1, mul(d, r1)))
		for i in range(n):
			j = (i + 1) % n
			self.face([A[i], A[j], B[j], B[i]], surf)
		cs = cap_surf or surf
		if caps[1]:
			self.face(B, cs)
		if caps[0]:
			self.face(list(reversed(A)), cs)

	def slab(self, corners, thick, surf, edge_surf=None, under=False):
		"""Planar quad / polygon (CCW seen from its top) thickened along -normal by thick."""
		n, _ = face_normal(corners)
		low = [sub(p, mul(n, thick)) for p in corners]
		self.face(corners, surf)
		es = edge_surf or surf
		m = len(corners)
		for i in range(m):
			j = (i + 1) % m
			self.face([low[i], low[j], corners[j], corners[i]], es)
		if under:
			self.face(list(reversed(low)), es)

	def grid(self, fn, nu, nv, surf, thick=0.0, edge_surf=None, close_edges=True, inside=None):
		"""Height-field-like sheet: fn(i/nu, j/nv) -> point. Quads (u right, v forward seen from the top).
		thick > 0 adds a lower skin offset straight down plus the rim faces (tarps, nets)."""
		P = [[fn(i / nu, j / nv) for j in range(nv + 1)] for i in range(nu + 1)]
		for i in range(nu):
			for j in range(nv):
				q = [P[i][j], P[i + 1][j], P[i + 1][j + 1], P[i][j + 1]]
				n, _ = face_normal(q)
				if inside is not None:
					c = mul(add(add(q[0], q[1]), add(q[2], q[3])), 0.25)
					if dot(n, sub(c, inside)) < 0:
						q.reverse()
				elif n[2] < 0:
					q.reverse()
				self.face(q, surf)
		if thick > 0 and close_edges:
			es = edge_surf or surf
			ring = [P[i][0] for i in range(nu)] + [P[nu][j] for j in range(nv)] + \
				   [P[i][nv] for i in range(nu, 0, -1)] + [P[0][j] for j in range(nv, 0, -1)]
			for k in range(len(ring)):
				a, b = ring[k], ring[(k + 1) % len(ring)]
				q = [a, b, sub(b, (0, 0, thick)), sub(a, (0, 0, thick))]
				self.face(q, es)
		return P

	def mound(self, c, rx, ry, h, surf, seed, rings=4, segs=10, rough=0.18, lo_box=None):
		"""Rubble heap: concentric jittered rings, peak at c (ground z = c[2]). lo_box = (x0, y0, x1, y1) clamp."""
		R = rng(seed)
		pts = []
		for k in range(rings + 1):
			t = k / rings
			ring = []
			for i in range(segs):
				a = 2 * math.pi * (i + 0.5 * (k % 2)) / segs
				rr = 1.0 - t + (R.random() - 0.5) * rough * (1 - t) if k < rings else 0.0
				z = h * (1 - (1 - t) ** 1.6) * (1 + (R.random() - 0.5) * rough * 2) if k > 0 else 0.0
				x = c[0] + math.cos(a) * rx * rr
				y = c[1] + math.sin(a) * ry * rr
				if lo_box:
					x = min(max(x, lo_box[0]), lo_box[2])
					y = min(max(y, lo_box[1]), lo_box[3])
				ring.append((x, y, c[2] + max(0.0, z)))
			pts.append(ring)
		top = pts[-1][0]
		for k in range(rings - 1):
			A, B = pts[k], pts[k + 1]
			for i in range(segs):
				j = (i + 1) % segs
				q = [A[i], A[j], B[j], B[i]]
				n, _ = face_normal(q)
				if n[2] < 0:
					q.reverse()
				self.face(q, surf)
		A = pts[rings - 1]
		for i in range(segs):
			j = (i + 1) % segs
			t = [A[i], A[j], top]
			n, _ = face_normal(t)
			if n[2] < 0:
				t.reverse()
			self.face(t, surf)
