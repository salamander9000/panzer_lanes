"""Geometry helpers of the village yard kit builder (copied from assets/source/world/nature/nature_lib.py; headless Blender; deterministic, no random module).

Blender axes: X = along the prop (tile direction), Y = Blender forward (= Godot -Z), Z = up. Metres.
A MeshBuilder collects vertices / faces / per-face surface kind / smooth flag in plain Python lists; `to_object`
turns it into one Blender mesh object with one material slot per kind (the bake gives every kind its own shader,
the export swaps them for the shared atlas material). Noise is an integer hash, so every build is byte-identical.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

BIG = 1 << 20  # "no period"


# ---------------------------------------------------------------- noise (hash based, deterministic)

def hash01(i, j=0, k=0, seed=0):
	x = (i * 374761393 + j * 668265263 + k * 2147483647 + seed * 974634281) & 0xFFFFFFFF
	x = ((x ^ (x >> 13)) * 1274126177) & 0xFFFFFFFF
	x = (x ^ (x >> 16)) & 0xFFFFFF
	return x / float(0x1000000)


def _s(t):
	return t * t * (3.0 - 2.0 * t)


def noise1(x, cell, seed=0, period=BIG):
	"""Smooth value noise in [0, 1); periodic with `period` cells (x in metres, cell in metres)."""
	t = x / cell
	i = math.floor(t)
	f = _s(t - i)
	a = hash01(i % period, seed=seed)
	b = hash01((i + 1) % period, seed=seed)
	return a + (b - a) * f


def noise2(x, y, cell, seed=0, period_x=BIG):
	tx, ty = x / cell, y / cell
	ix, iy = math.floor(tx), math.floor(ty)
	fx, fy = _s(tx - ix), _s(ty - iy)
	def h(a, b):
		return hash01(a % period_x, b, 0, seed)
	a = h(ix, iy) + (h(ix + 1, iy) - h(ix, iy)) * fx
	b = h(ix, iy + 1) + (h(ix + 1, iy + 1) - h(ix, iy + 1)) * fx
	return a + (b - a) * fy


def noise3(p, cell, seed=0):
	tx, ty, tz = p[0] / cell, p[1] / cell, p[2] / cell
	ix, iy, iz = math.floor(tx), math.floor(ty), math.floor(tz)
	fx, fy, fz = _s(tx - ix), _s(ty - iy), _s(tz - iz)
	def h(a, b, c):
		return hash01(a, b, c, seed)
	def lx(b, c):
		return h(ix, b, c) + (h(ix + 1, b, c) - h(ix, b, c)) * fx
	def ly(c):
		return lx(iy, c) + (lx(iy + 1, c) - lx(iy, c)) * fy
	return ly(iz) + (ly(iz + 1) - ly(iz)) * fz


def fbm3(p, cell, seed=0, octaves=2):
	v, a, tot = 0.0, 1.0, 0.0
	for o in range(octaves):
		v += a * noise3(p, cell / (2 ** o), seed + 17 * o)
		tot += a
		a *= 0.5
	return v / tot


def rnd(seed, i, lo=0.0, hi=1.0):
	return lo + (hi - lo) * hash01(i, 7, 3, seed)


# ---------------------------------------------------------------- mesh builder

def r6(p):
	return (round(p[0], 6), round(p[1], 6), round(p[2], 6))


class MB:
	def __init__(self):
		self.v = []
		self.f = []
		self.kind = []
		self.smooth = []

	def vert(self, p):
		self.v.append(r6(p))
		return len(self.v) - 1

	def face(self, idx, kind, smooth=False):
		if len(set(idx)) < 3:
			return
		self.f.append(list(idx))
		self.kind.append(kind)
		self.smooth.append(smooth)

	def poly(self, pts, kind, smooth=False):
		self.face([self.vert(p) for p in pts], kind, smooth)

	def tris(self):
		return sum(len(f) - 2 for f in self.f)

	def merge(self, other):
		o = len(self.v)
		self.v += other.v
		for f, k, s in zip(other.f, other.kind, other.smooth):
			self.face([i + o for i in f], k, s)

	def transform(self, m):
		self.v = [r6(m @ Vector(p)) for p in self.v]

	def to_object(self, name, collection, recalc=False, period=None):
		kinds = sorted(set(self.kind))
		me = bpy.data.meshes.new(name)
		me.from_pydata(self.v, [], self.f)
		me.validate(clean_customdata=False)
		ob = bpy.data.objects.new(name, me)
		collection.objects.link(ob)
		for k in kinds:
			mat = bpy.data.materials.get("kind_" + k) or bpy.data.materials.new("kind_" + k)
			me.materials.append(mat)
		ki = {k: i for i, k in enumerate(kinds)}
		for p, k, s in zip(me.polygons, self.kind, self.smooth):
			p.material_index = ki[k]
			p.use_smooth = s
		if recalc:
			bm = bmesh.new()
			bm.from_mesh(me)
			bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
			bm.to_mesh(me)
			bm.free()
		# smooth faces next to flat ones keep the flat crease (sharp edges between smooth and flat faces)
		sharp = me.attributes.get("sharp_edge") or me.attributes.new("sharp_edge", "BOOLEAN", "EDGE")
		ef = {}
		for p in me.polygons:
			for ek in p.edge_keys:
				ef.setdefault(ek, []).append(p.use_smooth)
		idx = {e.key: e.index for e in me.edges}
		for ek, fl in ef.items():
			if len(fl) != 2 or fl[0] != fl[1] or not fl[0]:
				sharp.data[idx[ek]].value = True
		me.update()
		if period:
			seamless_normals(me, period)
		return ob


def seamless_normals(me, L):
	"""Tile props: smooth vertex normals that wrap around the segment joint (a vertex at x = +L/2 and its twin at
	x = -L/2 get the same normal, averaged over the smooth faces of both ends), so a run of segments shades without
	a seam. Flat faces keep their face normal. Written as custom split normals (exported to the glb)."""
	vn = [Vector((0.0, 0.0, 0.0)) for _ in me.vertices]
	for p in me.polygons:
		if p.use_smooth:
			for vi in p.vertices:
				vn[vi] += p.normal * p.area
	key = {}
	for v in me.vertices:
		if abs(abs(v.co.x) - L / 2) < 1e-4:
			key.setdefault((round(v.co.y, 4), round(v.co.z, 4)), []).append(v.index)
	# yard kit: pair each vertex at -L/2 with the twin at +L/2 whose normal is closest (separate strips that meet at
	# one corner keep their own normals, so crisp corners stay crisp), then average the pair
	for ids in key.values():
		lo = [i for i in ids if me.vertices[i].co.x < 0]
		hi = [i for i in ids if me.vertices[i].co.x > 0]
		used = set()
		for i in lo:
			best, bd = None, -9.0
			for j in hi:
				if j in used:
					continue
				d = vn[i].normalized().dot(vn[j].normalized()) if vn[i].length > 1e-12 and vn[j].length > 1e-12 else -2.0
				if d > bd:
					best, bd = j, d
			if best is None:
				continue
			used.add(best)
			tot = vn[i] + vn[best]
			vn[i] = tot.copy()
			vn[best] = tot.copy()
	loops = [None] * len(me.loops)
	for p in me.polygons:
		for li in p.loop_indices:
			vi = me.loops[li].vertex_index
			n = vn[vi] if p.use_smooth and vn[vi].length > 1e-9 else p.normal
			loops[li] = tuple(n.normalized())
	me.normals_split_custom_set(loops)
	me.update()


# ---------------------------------------------------------------- primitives

def hull_faces(points):
	"""Convex hull of points -> list of faces as coordinate tuples (deterministic order)."""
	bm = bmesh.new()
	for p in points:
		bm.verts.new(p)
	res = bmesh.ops.convex_hull(bm, input=bm.verts[:], use_existing_faces=False)
	for g in res.get("geom_interior", []) + res.get("geom_unused", []):
		if isinstance(g, bmesh.types.BMVert) and g.is_valid:
			bm.verts.remove(g)
	bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.5), verts=bm.verts[:], edges=bm.edges[:])
	bm.normal_update()
	faces = []
	for f in bm.faces:
		faces.append([tuple(v.co) for v in f.verts])
	bm.free()
	faces.sort(key=lambda f: tuple(round(c, 4) for c in Vector(f[0]) + Vector(f[1])))
	return faces


def newell(f):
	n = Vector((0.0, 0.0, 0.0))
	for i in range(len(f)):
		a, b = Vector(f[i]), Vector(f[(i + 1) % len(f)])
		n.x += (a.y - b.y) * (a.z + b.z)
		n.y += (a.z - b.z) * (a.x + b.x)
		n.z += (a.x - b.x) * (a.y + b.y)
	return n


def hull(mb, points, kind, smooth=False, drop_bottom=True):
	"""Convex hull, every face wound outward (away from the centroid)."""
	c = Vector((0.0, 0.0, 0.0))
	for p in points:
		c += Vector(p)
	c /= len(points)
	for f in hull_faces(points):
		if drop_bottom and all(abs(p[2]) < 1e-4 for p in f):
			continue
		fc = sum((Vector(p) for p in f), Vector((0.0, 0.0, 0.0))) / len(f)
		if newell(f).dot(fc - c) < 0:
			f = list(reversed(f))
		mb.poly(f, kind, smooth)


def box_points(size, ch=0.0):
	sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
	pts = []
	for a in (-1, 1):
		for b in (-1, 1):
			for c in (-1, 1):
				if ch <= 0:
					pts.append((a * sx, b * sy, c * sz))
				else:
					pts += [(a * (sx - ch), b * sy, c * (sz - ch)), (a * sx, b * (sy - ch), c * (sz - ch)),
							(a * (sx - ch), b * (sy - ch), c * sz)]
	return pts


def box(mb, c, size, kind, ch=0.0, rot=None, drop_bottom=True):
	"""Chamfered box centred on c; rot = Matrix (3x3 or 4x4) around the centre."""
	m = Matrix.Translation(Vector(c)) @ (rot.to_4x4() if rot is not None else Matrix())
	hull(mb, [m @ Vector(p) for p in box_points(size, ch)], kind, False, drop_bottom)


def ring(c, r, n, z=0.0, phase=0.0, axis=None):
	return [(c[0] + r * math.cos(phase + 2 * math.pi * i / n), c[1] + r * math.sin(phase + 2 * math.pi * i / n), c[2] + z)
			for i in range(n)]


def loft_rings(mb, rings, kind, smooth=True, cap0=False, cap1=False, cap_kind=None):
	"""Rings of equal length (closed loops, counter-clockwise seen from the end the rings advance to), bottom to top;
	quads between consecutive rings wound outward, optional flat caps."""
	ids = [[mb.vert(p) for p in r] for r in rings]
	n = len(rings[0])
	for a, b in zip(ids[:-1], ids[1:]):
		for i in range(n):
			j = (i + 1) % n
			mb.face([a[i], a[j], b[j], b[i]], kind, smooth)
	if cap0:
		mb.poly(list(reversed(rings[0])), cap_kind or kind, False)
	if cap1:
		mb.poly(list(rings[-1]), cap_kind or kind, False)


def cyl(mb, p0, p1, r0, r1, n, kind, smooth=True, cap0=False, cap1=True, cap_kind=None, phase=0.0):
	p0, p1 = Vector(p0), Vector(p1)
	d = (p1 - p0).normalized()
	q = d.to_track_quat("Z", "Y").to_matrix()
	def rg(p, r):
		return [tuple(p + q @ Vector((r * math.cos(phase + 2 * math.pi * i / n), r * math.sin(phase + 2 * math.pi * i / n), 0)))
				for i in range(n)]
	loft_rings(mb, [rg(p0, r0), rg(p1, r1)], kind, smooth, cap0, cap1, cap_kind)


def lathe(mb, c, profile, n, kind, smooth=True, cap0=False, cap1=False, m=None, phase=0.0, cap_kind=None):
	"""profile: [(r, z)] bottom to top; rings around Z at c (then transformed by m)."""
	rings = []
	for r, z in profile:
		rg = ring((0, 0, 0), r, n, z, phase)
		if m is not None:
			rg = [tuple(m @ Vector(p)) for p in rg]
		rings.append([(p[0] + c[0], p[1] + c[1], p[2] + c[2]) for p in rg])
	loft_rings(mb, rings, kind, smooth, cap0, cap1, cap_kind)


def strip_loft(mb, xs, profile, kind, smooth=False, caps=True, cap_kind=None, kinds=None):
	"""Open profile swept along X: profile(x) -> [(y, z)] (same count for every x, from one side over the top to the
	other). Quads between stations; caps close the profile at both ends (fan to the base line)."""
	cols = [[mb.vert((x, y, z)) for y, z in profile(x)] for x in xs]
	n = len(cols[0])
	for a, b in zip(cols[:-1], cols[1:]):
		for i in range(n - 1):
			k = kinds[i] if kinds else kind
			mb.face([a[i], b[i], b[i + 1], a[i + 1]], k, smooth)
	if caps:
		for col, x, rev in ((cols[0], xs[0], False), (cols[-1], xs[-1], True)):
			loop = list(col)
			mb.face(loop if not rev else list(reversed(loop)), cap_kind or kind, False)


def icosphere(subdiv):
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
	verts = [tuple(v.co) for v in bm.verts]
	faces = [[v.index for v in f.verts] for f in bm.faces]
	bm.free()
	return verts, faces


def blob(mb, c, radii, subdiv, amp, seed, kind, cell=0.7, limit=None, smooth=True, flat_bottom=None):
	"""Lumpy ellipsoid: icosphere scaled to radii, displaced along the radius by fbm noise (amp = fraction).
	limit(p) -> p clamps a vertex (canopy circle / height)."""
	verts, faces = icosphere(subdiv)
	o = len(mb.v)
	for v in verts:
		d = Vector(v)
		p = Vector((c[0] + d.x * radii[0], c[1] + d.y * radii[1], c[2] + d.z * radii[2]))
		k = 1.0 + amp * (2.0 * fbm3(p, cell, seed) - 1.0)
		p = Vector(c) + (p - Vector(c)) * k
		if flat_bottom is not None and p.z < flat_bottom:
			p.z = flat_bottom + (p.z - flat_bottom) * 0.25
		if limit:
			p = limit(p)
		mb.v.append(r6(p))
	for f in faces:
		mb.face([i + o for i in f], kind, smooth)


def rot_z(a):
	return Matrix.Rotation(a, 3, "Z")


def rot_x(a):
	return Matrix.Rotation(a, 3, "X")


def rot_y(a):
	return Matrix.Rotation(a, 3, "Y")


def fit_box(mb, size, z0=0.0):
	"""Scale / move all vertices so the bounding box is exactly size (x, y, z), centred on X/Y, bottom at z0."""
	xs = [p[0] for p in mb.v]; ys = [p[1] for p in mb.v]; zs = [p[2] for p in mb.v]
	sx = size[0] / (max(xs) - min(xs)); sy = size[1] / (max(ys) - min(ys)); sz = size[2] / (max(zs) - min(zs))
	cx = (max(xs) + min(xs)) / 2; cy = (max(ys) + min(ys)) / 2; bz = min(zs)
	mb.v = [r6(((p[0] - cx) * sx, (p[1] - cy) * sy, (p[2] - bz) * sz + z0)) for p in mb.v]


def linspace(a, b, n):
	return [a + (b - a) * i / (n - 1) for i in range(n)]
