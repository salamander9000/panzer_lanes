"""Deterministic UV islands + shelf packing for the one shared buildings atlas (pure Python, no bpy).

Islands: faces grow from the largest unassigned face over shared edges while their normal stays within
`max_angle_deg` of the seed normal; each island is projected on the seed plane (u horizontal, v up the slope / wall),
so texels are square and uniform (one density for the whole kit). Islands are packed on shelves (tallest first) into
the unit square with `pad_px` pixels between them; the density (px per metre) is the largest that fits.

Also computes the *tile* UV of every face corner: metres in the face's own plane (u horizontal, v up), the coordinate
the bake samples the tiling CC0 textures with.
"""
import math

import geom as G


def basis(n):
	"""u, v axes of the plane with normal n: u horizontal, v = n x u (up the wall / slope)."""
	if abs(n[2]) > 0.9:
		u = (1.0, 0.0, 0.0)
	else:
		u = G.norm(G.cross((0.0, 0.0, 1.0), n))
	v = G.cross(n, u)
	return u, v


def islands(mesh, max_angle_deg=46.0, small_m2=0.06, small_angle_deg=62.0):
	nf = len(mesh.faces)
	normals, areas = [], []
	for f in mesh.faces:
		n, a = G.face_normal([mesh.verts[i] for i in f])
		normals.append(n)
		areas.append(a)
	edge_faces = {}
	for fi, f in enumerate(mesh.faces):
		for k in range(len(f)):
			a, b = mesh.verts[f[k]], mesh.verts[f[(k + 1) % len(f)]]
			key = (a, b) if a < b else (b, a)
			edge_faces.setdefault(key, []).append(fi)
	nbrs = [[] for _ in range(nf)]
	for key in sorted(edge_faces):
		fs = edge_faces[key]
		for i in fs:
			for j in fs:
				if i != j:
					nbrs[i].append(j)
	cos_t = math.cos(math.radians(max_angle_deg))
	cos_s = math.cos(math.radians(small_angle_deg))
	order = sorted(range(nf), key=lambda i: (-round(areas[i], 6), i))
	owner = [-1] * nf
	result = []
	for seed in order:
		if owner[seed] >= 0:
			continue
		sn = normals[seed]
		isl = [seed]
		owner[seed] = len(result)
		stack = [seed]
		while stack:
			f = stack.pop()
			for g in nbrs[f]:
				c = G.dot(normals[g], sn)
				if owner[g] < 0 and (c > cos_t or (areas[g] < small_m2 and c > cos_s)):
					owner[g] = len(result)
					isl.append(g)
					stack.append(g)
		result.append((sn, sorted(isl)))
	return result, normals, areas


def layout(meshes, size_px=2048, pad_px=4, max_angle_deg=46.0, min_px=2, weight=None):
	"""meshes: ordered list of geom.Mesh. weight(mesh index, surface) -> texel weight (1 = full density; an island
	takes the largest weight of its faces). Returns (density_px_per_m, uv_atlas, uv_tile, island count) where uv_* is
	a list per mesh of per-face lists of (u, v) per corner."""
	all_isl = []  # (mesh index, faces, projected corner coords per face, w, h)
	tile = []
	for mi, m in enumerate(meshes):
		isl, normals, _ = islands(m, max_angle_deg)
		t = []
		for fi, f in enumerate(m.faces):
			u, v = basis(normals[fi])
			t.append([(G.dot(m.verts[i], u), G.dot(m.verts[i], v)) for i in f])
		tile.append(t)
		for sn, faces in isl:
			u, v = basis(sn)
			proj = {}
			xs, ys = [], []
			for fi in faces:
				pts = [(G.dot(m.verts[i], u), G.dot(m.verts[i], v)) for i in m.faces[fi]]
				proj[fi] = pts
				xs += [p[0] for p in pts]
				ys += [p[1] for p in pts]
			# rotate the island to its smallest bounding box (thin diagonal strips: verges, rafters, braces)
			best = None
			for k in range(0, 90, 2):
				c, s_ = math.cos(math.radians(k)), math.sin(math.radians(k))
				rx = [x * c - y * s_ for x, y in zip(xs, ys)]
				ry = [x * s_ + y * c for x, y in zip(xs, ys)]
				area = (max(rx) - min(rx)) * (max(ry) - min(ry))
				if best is None or area < best[0] * 0.98:
					best = (area, k)
			if best[1]:
				c, s_ = math.cos(math.radians(best[1])), math.sin(math.radians(best[1]))
				for fi in faces:
					proj[fi] = [(x * c - y * s_, x * s_ + y * c) for x, y in proj[fi]]
				xs = [p[0] for fi in faces for p in proj[fi]]
				ys = [p[1] for fi in faces for p in proj[fi]]
			x0, y0 = min(xs), min(ys)
			w, h = max(xs) - x0, max(ys) - y0
			rot = h > w * 1.15
			for fi in faces:
				pts = [(p[0] - x0, p[1] - y0) for p in proj[fi]]
				if rot:
					pts = [(h - p[1], p[0]) for p in pts]
				proj[fi] = pts
			if rot:
				w, h = h, w
			wt = max(weight(mi, m.surfs[fi]) for fi in faces) if weight else 1.0
			for fi in faces:
				proj[fi] = [(p[0] * wt, p[1] * wt) for p in proj[fi]]
			all_isl.append((mi, faces, proj, w * wt, h * wt))

	def pack(d):
		"""First-fit shelves with sub-shelves: islands by decreasing height; each goes into the first shelf (or a
		sub-shelf stacked inside a taller shelf's free width) that has room, else opens a new shelf."""
		order = sorted(range(len(all_isl)), key=lambda i: (-max(min_px, math.ceil(all_isl[i][4] * d)),
															  -all_isl[i][3], i))
		place = [None] * len(all_isl)
		shelves = []  # [y, height, x_used]
		y_next = pad_px // 2
		for i in order:
			w = max(min_px, math.ceil(all_isl[i][3] * d))
			h = max(min_px, math.ceil(all_isl[i][4] * d))
			if w + pad_px > size_px:
				return None
			spot = None
			for sh in shelves:
				if sh[1] >= h and sh[2] + w + pad_px // 2 <= size_px:
					spot = sh
					break
			if spot is None:
				if y_next + h + pad_px // 2 > size_px:
					return None
				spot = [y_next, h, pad_px // 2]
				shelves.append(spot)
				y_next += h + pad_px
			place[i] = (spot[2], spot[0])
			spot[2] += w + pad_px
			# a tall shelf with low islands: open a sub-shelf above them in the remaining height
			if spot[1] >= 2 * (h + pad_px) and len(spot) == 3:
				spot.append(True)
				shelves.append([spot[0] + h + pad_px, spot[1] - h - pad_px, spot[2] - w - pad_px])
				shelves.sort(key=lambda s: (s[0], s[2]))
		return place

	lo, hi = 1.0, 400.0
	best = None
	for _ in range(40):
		mid = (lo + hi) / 2
		p = pack(mid)
		if p is None:
			hi = mid
		else:
			lo = mid
			best = (mid, p)
	d, place = best
	d = math.floor(d * 100) / 100.0
	place = pack(d)
	uv = [[None] * len(m.faces) for m in meshes]
	for i, (mi, faces, proj, w, h) in enumerate(all_isl):
		px, py = place[i]
		for fi in faces:
			uv[mi][fi] = [((px + p[0] * d) / size_px, (py + p[1] * d) / size_px) for p in proj[fi]]
	return d, uv, tile, len(all_isl)
