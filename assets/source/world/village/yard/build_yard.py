"""Village kit r2, part village_yard: own deterministic headless builder (walls, fences, broken wall tiles, yard decor).

    blender -b --factory-startup -P assets/source/world/village/yard/build_yard.py -- \
        [--out assets/models/world/village] [--only vk_well,...] [--blend /data/art/work/panzer_lanes/village_r2/yard/build.blend]

Builds every prop of specs/yard.json, unwraps all of them into ONE shared atlas (assets/textures/world/village/yard/,
painted by bake_yard.py, which imports this module and rebuilds the same geometry) and writes one glb per prop: root
node = prop id with the contract extras (prop_id, fit, footprint_m, height_m, blocks, tris, front_axis +Z, origin, kit,
part, segment_m for tiles, broken / broken_of), one child mesh Body, one material world_village_yard (mapped to the
shared .tres in Godot). Blender -Y (front) = Godot +Z. Also writes manifest_part.json (orchestrator merges it into
data/view/village_kit.json). Contract: /data/art/work/panzer_lanes/village_r2/kit_contract.md. Pipeline copied from
assets/source/world/nature (seamless tile segments: periodic noise, matching end rings, wrapped smooth normals).
Two builds give byte-identical glbs.
"""
import argparse
import json
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[4]
sys.path.insert(0, str(HERE))
import yard_lib as yl  # noqa: E402
sys.path.insert(0, str(REPO / "assets/source/tanks"))
from export_clean import foreign_props_stripped  # noqa: E402
from yard_lib import MB, box, blob, cyl, hull, lathe, linspace, noise1, rnd, rot_x, rot_y, rot_z, strip_loft  # noqa: E402

SPEC = json.loads((HERE / "specs/yard.json").read_text())
PROPS = {k: v for k, v in SPEC["props"].items() if not k.startswith("_")}
MAT = SPEC["atlas"]["material"]
GLB_DIR = "assets/models/world/village"


def periodic(L, cell):
	n = L / cell
	assert abs(n - round(n)) < 1e-6, (L, cell)
	return int(round(n))


def pn(x, L, cell, seed):
	"""Periodic value noise over the segment length L, in [0, 1)."""
	return noise1(x, cell, seed, periodic(L, cell))


def bx(mb, x0, x1, y0, y1, z0, z1, kind, ch=0.0, rot=None):
	box(mb, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), kind, ch=ch, rot=rot,
		drop_bottom=z0 < 1e-4)


def mirror_pts(pts):
	return [(-p[0], p[1], p[2]) for p in pts]


def tube_x(mb, xs, sec, kind, smooth=True):
	"""Closed section swept along X: sec(x) -> [(y, z)] going from -y over the top to +y and back underneath
	(clockwise seen from +x); no caps (rail ends sit inside posts / neighbours)."""
	cols = [[mb.vert((x, y, z)) for y, z in sec(x)] for x in xs]
	n = len(cols[0])
	for a, b in zip(cols[:-1], cols[1:]):
		for i in range(n):
			j = (i + 1) % n
			mb.face([a[i], b[i], b[j], a[j]], kind, smooth)


def sheet(mb, fn, nu, nv, kind, thick=0.008, smooth=True):
	"""Two-sided cloth: fn(u, v) -> point (u right along x, v downward); front faces -y, back copy offset +y."""
	P = [[fn(i / nu, j / nv) for j in range(nv + 1)] for i in range(nu + 1)]
	F = [[mb.vert(P[i][j]) for j in range(nv + 1)] for i in range(nu + 1)]
	B = [[mb.vert((P[i][j][0], P[i][j][1] + thick, P[i][j][2])) for j in range(nv + 1)] for i in range(nu + 1)]
	for i in range(nu):
		for j in range(nv):
			# u -> +x, v -> -z: (x+, z-) ... order so the normal points -y
			mb.face([F[i][j], F[i][j + 1], F[i + 1][j + 1], F[i + 1][j]], kind, smooth)
			mb.face([B[i][j], B[i + 1][j], B[i + 1][j + 1], B[i][j + 1]], kind, smooth)


def fix_winding(mb, start, centre):
	"""Faces added since `start`: wind each so its normal points away from `centre` (closed small solids)."""
	c = Vector(centre)
	for k in range(start, len(mb.f)):
		f = mb.f[k]
		pts = [Vector(mb.v[i]) for i in f]
		n = yl.newell([tuple(p) for p in pts])
		fc = sum(pts, Vector((0, 0, 0))) / len(pts)
		if n.dot(fc - c) < 0:
			mb.f[k] = list(reversed(f))


# ---------------------------------------------------------------- tile walls / fences (X = along the run)

def bank_strips(mb, L, xs, s, y_out, y_in, z_in, kind="yd_grass_bank", amp=0.03):
	"""Soil / grass bank at both wall feet (smooth, periodic noise), from the footprint edge up to the wall face."""
	for side in (-1, 1):
		def prof(x, side=side):
			j1 = (pn(x, L, 0.5, s + 11 + side) - 0.5) * 2 * amp
			j2 = (pn(x, L, 0.5, s + 21 + side) - 0.5) * 2 * amp
			mid = (y_out + y_in) / 2
			pts = [(y_out, 0.0), (mid, z_in * 0.5 + j1), (y_in, z_in + j2), (y_in, 0.0)]
			pts = [(side * y, z) for y, z in pts]
			return pts if side < 0 else list(reversed(pts))
		strip_loft(mb, xs, prof, kind, smooth=True)


def b_wall_stone_high(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	hd = D / 2
	xs = linspace(-L / 2, L / 2, 9)
	bank_strips(mb, L, xs, s, hd, 0.33, 0.20, amp=0.035)

	def jit(x, k, amp):
		return (0.6 * pn(x, L, 0.5, s + k) + 0.4 * pn(x, L, 1.0, s + 50 + k) - 0.5) * 2 * amp

	def body(x):
		lv = [(0.16, 0.345, 0.0), (0.55, 0.315, 0.012), (1.1, 0.285, 0.02), (1.7, 0.272, 0.018), (2.22, 0.262, 0.0)]
		left = [(-(w + jit(x, i, a)), z) for i, (z, w, a) in enumerate(lv)]
		right = [((w + jit(x, 20 + i, a)), z) for i, (z, w, a) in enumerate(lv)]
		return left + list(reversed(right))
	# the front (+Z) face carries the ivy / moss patches (painted by the bake: yd_limestone_ivy)
	kinds = ["vk_stone_damp", "yd_limestone_ivy", "yd_limestone_ivy", "yd_limestone_ivy", "yd_coping",
			 "vk_limestone", "vk_limestone", "vk_limestone", "vk_stone_damp"]
	strip_loft(mb, xs, body, "vk_limestone", smooth=True, kinds=kinds)
	# coping: flat limestone slabs of irregular length (fill the segment exactly), slightly proud, slight tilts
	n = 5
	wts = [0.7 + rnd(s, i, 0.0, 0.6) for i in range(n)]
	tot = sum(wts)
	x = -L / 2
	for i in range(n):
		ln = L * wts[i] / tot
		xc = x + ln / 2
		x += ln
		d = 0.66 + rnd(s, i + 200, -0.03, 0.03)
		h = 0.1 + rnd(s, i + 100, -0.012, 0.015)
		r = rot_y(rnd(s, i + 300, -0.02, 0.02)) @ rot_x(rnd(s, i + 350, -0.025, 0.025))
		pts = [r @ Vector(p) for p in yl.box_points((ln - 0.022, d, h))]
		xm = max(abs(p.x) for p in pts)
		if xm > ln / 2 - 0.004:
			pts = [Vector((p.x * (ln / 2 - 0.004) / xm, p.y, p.z)) for p in pts]
		cz = 2.22 - min(p.z for p in pts)
		hull(mb, [p + Vector((xc, rnd(s, i + 400, -0.02, 0.02), cz)) for p in pts], "vk_limestone_pale", drop_bottom=False)

	# mortar saddle on the slabs (continuous over the joint, periodic wobble)
	def saddle(x):
		w = (pn(x, L, 1.0, s + 70) - 0.5) * 0.03
		return [(-0.29, 2.30), (-0.2, 2.36 + w * 0.5), (-0.08, 2.43 + w), (0.0, 2.455 + w), (0.08, 2.43 + w),
				(0.2, 2.36 + w * 0.5), (0.29, 2.30)]
	strip_loft(mb, linspace(-L / 2, L / 2, 3), saddle, "yd_coping", smooth=True)

	return {"Body": mb}


def b_wall_brick_high(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	hd = D / 2
	bank_strips(mb, L, linspace(-L / 2, L / 2, 7), s, hd, 0.29, 0.14, amp=0.03)

	def body(x):
		left = [(-0.30, 0.10), (-0.275, 0.60), (-0.195, 0.67), (-0.19, 2.24)]
		return left + [(-y, z) for y, z in reversed(left)]
	kinds = ["vk_granite", "vk_quoin", "vk_brick", "vk_mortar", "vk_brick", "vk_quoin", "vk_granite"]
	strip_loft(mb, [-L / 2, L / 2], body, "vk_brick", smooth=False, kinds=kinds)

	def coping(x):
		return [(-0.25, 2.215), (-0.25, 2.255), (0.0, 2.385), (0.25, 2.255), (0.25, 2.215)]
	strip_loft(mb, [-L / 2, L / 2], coping, "vk_roof_terracotta_b", smooth=False)
	cyl(mb, (-L / 2, 0, 2.39), (L / 2, 0, 2.39), 0.05, 0.05, 6, "vk_ridge_terracotta_b", smooth=False, cap0=True, cap1=True,
		phase=math.pi / 6)
	# half a pier at each end (a run shows a full pier at every joint): plinth, brick shaft, stone cap, pyramid
	for sg in (-1, 1):
		def X(a, b):
			return (min(sg * a, sg * b), max(sg * a, sg * b))
		x0, x1 = X(L / 2 - 0.29, L / 2)
		bx(mb, x0, x1, -0.33, 0.33, 0.0, 0.62, "vk_granite")
		x0, x1 = X(L / 2 - 0.26, L / 2)
		bx(mb, x0, x1, -0.30, 0.30, 0.62, 2.30, "vk_brick_dull")
		x0, x1 = X(L / 2 - 0.30, L / 2)
		bx(mb, x0, x1, -0.34, 0.34, 2.30, 2.38, "vk_quoin")
		pts = [(L / 2, -0.31, 2.38), (L / 2, 0.31, 2.38), (L / 2 - 0.27, -0.31, 2.38), (L / 2 - 0.27, 0.31, 2.38),
			   (L / 2, 0.0, 2.495)]
		hull(mb, pts if sg > 0 else mirror_pts(pts), "yd_quoin_moss", drop_bottom=False)
	return {"Body": mb}


def b_wall_stone_low(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	xs = linspace(-L / 2, L / 2, 7)

	def jit(x, k, amp):
		return (0.5 * pn(x, L, 0.25, s + k) + 0.5 * pn(x, L, 0.5, s + 40 + k) - 0.5) * 2 * amp

	def body(x):
		lv = [(0.0, 0.47, 0.0), (0.12, 0.45, 0.02), (0.35, 0.41, 0.035), (0.56, 0.36, 0.035), (0.72, 0.30, 0.03), (0.80, 0.25, 0.0)]
		left = [(-(w + jit(x, i, a)), z + (jit(x, 60 + i, 0.02) if 0 < i < 5 else 0.0)) for i, (z, w, a) in enumerate(lv)]
		right = [((w + jit(x, 20 + i, a)), z + (jit(x, 80 + i, 0.02) if 0 < i < 5 else 0.0)) for i, (z, w, a) in enumerate(lv)]
		return left + list(reversed(right))
	kinds = ["vk_stone_damp"] + ["vk_granite"] * 9 + ["vk_stone_damp"]
	strip_loft(mb, xs, body, "vk_granite", smooth=True, kinds=kinds)
	# cope stones: rounded irregular stones of varying size, filling the segment, tops 0.88-0.98
	n = 5
	wts = [0.6 + rnd(s, i, 0.0, 0.9) for i in range(n)]
	tot = sum(wts)
	x = -L / 2
	for i in range(n):
		ln = L * wts[i] / tot
		xc = x + ln / 2
		x += ln
		hx = ln / 2 - 0.01
		hy = 0.27 + rnd(s, i + 10, -0.03, 0.03)
		hz = 0.045 + rnd(s, i + 20, 0.0, 0.035)
		pts = []
		for k in range(8):
			a = 2 * math.pi * (k + rnd(s, i * 31 + k, -0.3, 0.3)) / 8
			for zz in (-1, 1):
				r = 0.8 + rnd(s, i * 57 + k * 2 + zz, 0.0, 0.25)
				pts.append((xc + math.cos(a) * hx * min(1.0, r), math.sin(a) * hy * r * (0.85 if zz > 0 else 1.0),
							0.78 + (hz * 2 if zz > 0 else 0.0) * (0.85 + 0.15 * abs(math.cos(a)))))
		pts.append((xc + rnd(s, i + 90, -0.05, 0.05) * hx, rnd(s, i + 91, -0.05, 0.05), min(H - 0.01, 0.78 + hz * 2 + 0.04)))
		hull(mb, pts, "yd_granite_moss", drop_bottom=False)
	return {"Body": mb}


def b_fence_rail(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	# half posts at the ends (sloped weathering cut on top)
	for sg in (-1, 1):
		pts = []
		for x in (L / 2 - 0.07, L / 2):
			for y, zt in ((-0.02, 1.155), (0.10, 1.19)):
				pts += [(x, y, 0.0), (x, y, zt)]
		hull(mb, pts if sg > 0 else mirror_pts(pts), "vk_wood_post|z")
	# three split rails nailed to the post fronts, each with its own sag (ends at the nominal height: seamless)
	xs = linspace(-L / 2, L / 2, 6)
	for k, (z0, sag) in enumerate(((0.40, 0.03), (0.74, 0.045), (1.07, 0.025))):
		yc = -0.055
		secp = [(-0.032, 0.0), (-0.02, 0.05), (0.022, 0.056), (0.035, 0.0), (0.018, -0.052), (-0.025, -0.05)]

		def sec(x, z0=z0, sag=sag):
			zc = z0 - sag * (1 - (2 * x / L) ** 2)
			return [(yc + y, zc + z) for y, z in secp]
		tube_x(mb, xs, sec, "vk_boards_grey|x")
	return {"Body": mb}


def b_fence_paling(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	for sg in (-1, 1):
		pts = []
		for x in (L / 2 - 0.06, L / 2):
			for y, zt in ((0.0, 1.14), (0.10, 1.17)):
				pts += [(x, y, 0.0), (x, y, zt)]
		hull(mb, pts if sg > 0 else mirror_pts(pts), "vk_wood_post|z")
	for z0, z1 in ((0.25, 0.335), (0.85, 0.935)):
		bx(mb, -L / 2, L / 2, -0.04, 0.0, z0, z1, "vk_wood_post|x")
	n = 13
	pitch = L / n
	w = 0.085
	for i in range(n):
		xc = -L / 2 + (i + 0.5) * pitch
		h = 1.06 + 0.07 * pn(xc, L, L / 4, s + 1) + rnd(s, i, -0.015, 0.015)
		tilt = rnd(s, 50 + i, -0.035, 0.035) if i in (3, 9) else 0.0
		prof = [(-w / 2, 0.05), (w / 2, 0.05), (w / 2, h - 0.065), (0.0, h), (-w / 2, h - 0.065)]
		r = rot_y(tilt)
		pts = []
		for y in (-0.066, -0.041):
			for px, pz in prof:
				p = r @ Vector((px, 0.0, pz))
				pts.append((xc + p.x, y, p.z))
		hull(mb, pts, "vk_boards_grey|z", drop_bottom=False)
	return {"Body": mb}


def _ground_noise(L, s):
	def n(x, k):
		return 0.5 * pn(x, L, L / 2, s + k) + 0.3 * pn(x, L, L / 4, s + 7 + k) + 0.2 * pn(x, L, L / 8, s + 13 + k)
	return n


def debris_patches(mb, L, s, patches, kind, tmax=0.12):
	"""Low debris heaps of a breached wall (critic r1: a continuous band read as a kerb): flat irregular patches
	(centre x, centre y, rx, ry, h) inside the segment, none touching the joint, ground showing between them; feathered
	to the ground. Returns height(x, y) of the debris surface."""
	for i, (cx, cy, rx, ry, hh) in enumerate(patches):
		hh = min(hh, tmax)
		pts = []
		n = 10
		for k in range(n):
			a = 2 * math.pi * (k + rnd(s, i * 37 + k, -0.3, 0.3)) / n
			r = 0.75 + rnd(s, i * 41 + k, 0.0, 0.3)
			pts.append((cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r, 0.0))
			if k % 2 == 0:
				r2 = 0.45 + rnd(s, i * 43 + k, 0.0, 0.2)
				pts.append((cx + math.cos(a) * rx * r2, cy + math.sin(a) * ry * r2, hh * rnd(s, i * 47 + k, 0.55, 0.9)))
		pts.append((cx + rnd(s, i + 300, -0.1, 0.1) * rx, cy + rnd(s, i + 310, -0.1, 0.1) * ry, hh))
		hull(mb, lim_pts(pts, L, zmax=tmax), kind)

	def height(x, y):
		z = 0.0
		for cx, cy, rx, ry, hh in patches:
			d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
			if d < 1.0:
				z = max(z, min(hh, tmax) * (1 - d))
		return z
	return height


def stump(mb, x0, x1, hw, hmax, seed, face_kind, top_kind, yoff=0.0, nst=5):
	"""Ragged wall stump between x0 and x1 (inside the segment): jagged top up to hmax, both ends slope down to
	~0.06 m (no square ends), sides lean in, width wobbles."""
	xs = linspace(x0, x1, nst)

	def prof(x):
		t = (x - x0) / (x1 - x0)
		env = min(1.0, math.sin(math.pi * t) * 2.6) if 0 < t < 1 else 0.0
		k = int(round(t * 100))
		h = 0.05 + (hmax - 0.05) * env * (0.55 + 0.45 * rnd(seed, k))
		h2 = 0.05 + (hmax - 0.05) * env * (0.45 + 0.55 * rnd(seed, k + 500))
		wf = hw * (0.9 + 0.12 * rnd(seed, k + 50))
		wb = hw * (0.9 + 0.12 * rnd(seed, k + 90))
		return [(yoff - wf, 0.0), (yoff - wf * 0.92, h * 0.7), (yoff - wf * 0.55, h), (yoff + wb * 0.35, h2),
				(yoff + wb * 0.9, h2 * 0.65), (yoff + wb, 0.0)]
	strip_loft(mb, xs, prof, face_kind, smooth=False, kinds=[face_kind, top_kind, top_kind, top_kind, face_kind],
			   cap_kind=top_kind)


def chunk(mb, c, size, seed, kind, zmax=0.44, n=9, yaw=0.0, lim=(9.0, 0.49)):
	pts = []
	for k in range(n):
		a = 2 * math.pi * (k + rnd(seed, k, -0.3, 0.3)) / n
		el = rnd(seed, k + 50, -0.9, 1.0)
		r = 0.75 + rnd(seed, k + 100, 0.0, 0.3)
		p = Vector((math.cos(a) * math.cos(el) * size[0] * r, math.sin(a) * math.cos(el) * size[1] * r, math.sin(el) * size[2] * r))
		p = rot_z(yaw) @ p
		pts.append(Vector(c) + p)
	top = max(p.z for p in pts)
	if top > zmax:
		pts = [p - Vector((0, 0, top - zmax)) for p in pts]
	pts = [Vector((max(-lim[0], min(lim[0], p.x)), max(-lim[1], min(lim[1], p.y)), max(0.0, p.z))) for p in pts]
	hull(mb, [tuple(p) for p in pts], kind)


def lim_pts(pts, L, hy=0.49, zmax=0.44):
	return [(max(-L / 2 + 0.005, min(L / 2 - 0.005, p[0])), max(-hy, min(hy, p[1])), max(0.0, min(zmax, p[2]))) for p in pts]


def clamp_x(x, half, L, margin=0.01):
	return max(-L / 2 + half + margin, min(L / 2 - half - margin, x))


def slab(mb, L, h, xc, yc, size, yaw, tilt, roll, kind, hmax):
	r = rot_z(yaw) @ rot_x(tilt) @ rot_y(roll)
	pts = [r @ Vector(p) for p in yl.box_points(size)]
	zb = h(xc, yc) - 0.015
	pts = [(p.x + xc, p.y + yc, p.z - min(q.z for q in pts) + zb) for p in pts]
	hull(mb, lim_pts(pts, L, zmax=hmax), kind)


def scatter_chunks(mb, L, h, s, specs, hmax):
	"""specs: [(count, (size lo, size hi), z cap, kinds)]: loose pieces over the full depth, small and flat toward the
	box edges (<= ~0.05 m at |y| > 0.38)."""
	i = 0
	for count, (lo, hi), zcap, kinds in specs:
		for _ in range(count):
			sz = rnd(s, i, lo, hi)
			size = (sz, sz * rnd(s, i + 20, 0.6, 0.9), sz * rnd(s, i + 40, 0.4, 0.6))
			x = clamp_x(rnd(s, i + 60, -L / 2, L / 2), sz * 1.1, L)
			y = rnd(s, i + 80, -0.46, 0.46)
			y = max(-0.48 + sz, min(0.48 - sz, y))
			cap = zcap if abs(y) < 0.36 else min(zcap, 0.05)
			z = h(x, y) + size[2] * 0.25
			chunk(mb, (x, y, z), size, s * 10 + i, kinds[i % len(kinds)], min(hmax, cap), n=7, yaw=rnd(s, i + 90, 0, 3),
				  lim=(L / 2 - 0.005, 0.49))
			i += 1


def b_wall_stone_high_broken(sp):
	"""Breach of the stone garden wall (critic r1 fix): two ragged stump pieces off-centre (~38 % of the tile) up to
	0.42 m, the rest low sooty debris heaps <= 0.12 m and loose stones with ground showing between them, a tilted fallen coping slab
	leaning on the larger stump and a broken half slab, pieces small and flat toward the box edges."""
	L, D = sp["footprint_m"]; s = sp["seed"]
	mb = MB()
	hmax = sp["rubble_max_m"] - 0.01
	h = debris_patches(mb, L, s, [(-0.42, -0.12, 0.5, 0.3, 0.12), (0.28, 0.12, 0.38, 0.26, 0.09), (0.66, -0.26, 0.24, 0.18, 0.07),
								  (-0.6, 0.3, 0.3, 0.16, 0.06)], "yd_rubble_sooty")
	stump(mb, -0.74, -0.18, 0.25, 0.42, s + 1, "yd_limestone_sooty", "vk_stone_burnt", yoff=0.03, nst=7)
	stump(mb, 0.4, 0.68, 0.22, 0.3, s + 2, "yd_limestone_sooty", "vk_stone_burnt", yoff=-0.02, nst=5)
	slab(mb, L, h, -0.05, -0.3, (0.46, 0.3, 0.09), 0.5, 0.32, 0.12, "yd_limestone_sooty", hmax)
	slab(mb, L, h, 0.82, 0.2, (0.24, 0.2, 0.08), -0.9, -0.15, 0.2, "yd_limestone_sooty", hmax)
	scatter_chunks(mb, L, h, s, [(4, (0.08, 0.12), 0.2, ["vk_rubble_stone", "vk_stone_burnt"]),
								 (8, (0.04, 0.07), 0.1, ["vk_rubble_stone", "yd_rubble_sooty", "vk_stone_burnt"])], hmax)
	return {"Body": mb}


def b_wall_brick_high_broken(sp):
	"""Breach of the brick wall (critic r1 fix): pier stubs <= 0.42 m at the joints are the only tall pieces, one
	ragged granite plinth stump (~0.3 m) off-centre, low brick-red debris heaps <= 0.12 m with ground showing through,
	brick lumps and a few fallen coping tiles."""
	L, D = sp["footprint_m"]; s = sp["seed"]
	mb = MB()
	hmax = sp["rubble_max_m"] - 0.01
	h = debris_patches(mb, L, s, [(-0.55, -0.2, 0.6, 0.3, 0.12), (0.45, 0.06, 0.55, 0.3, 0.1), (0.95, -0.3, 0.3, 0.16, 0.06),
								  (-0.2, 0.32, 0.4, 0.16, 0.07), (-1.05, 0.12, 0.25, 0.2, 0.08)], "yd_brick_rubble")
	for sg in (-1, 1):
		pts = []
		for y in (-0.30, 0.30):
			pts += [(L / 2, y, 0.0), (L / 2, y, 0.42), (L / 2 - 0.26, y, 0.0), (L / 2 - 0.26, y, 0.30 if y < 0 else 0.36)]
		hull(mb, pts if sg > 0 else mirror_pts(pts), "vk_brick_burnt")
	stump(mb, -0.85, -0.05, 0.27, 0.3, s + 1, "vk_granite", "vk_brick", yoff=0.02, nst=7)
	for i, (xc, yc, yaw) in enumerate(((0.35, -0.28, 0.4), (0.62, 0.22, 2.3), (-1.05, 0.3, 1.1))):
		slab(mb, L, h, xc, yc, (0.3, 0.2, 0.03), yaw, rnd(s, i + 260, -0.25, 0.25), 0.1, "vk_roof_terracotta_b", hmax)
	scatter_chunks(mb, L, h, s, [(5, (0.08, 0.12), 0.2, ["vk_brick", "vk_rubble_brick"]),
								 (8, (0.04, 0.07), 0.1, ["vk_rubble_brick", "vk_brick", "vk_brick_burnt"])], hmax)
	return {"Body": mb}


# ---------------------------------------------------------------- decor (scatter, blocks: none)

def b_gateposts(sp):
	H = sp["height_m"]
	mb = MB()
	for sg in (-1, 1):
		def X(a, b):
			return (min(sg * a, sg * b), max(sg * a, sg * b))
		cx = sg * 2.27
		x0, x1 = X(1.97, 2.57)
		bx(mb, x0, x1, -0.30, 0.30, 0.0, 0.32, "vk_granite", ch=0.025)
		x0, x1 = X(2.0, 2.54)
		bx(mb, x0, x1, -0.27, 0.27, 0.32, 2.0, "vk_quoin", ch=0.015)
		x0, x1 = X(1.95, 2.59)
		bx(mb, x0, x1, -0.33, 0.33, 2.0, 2.11, "yd_quoin_moss", ch=0.02)
		bx(mb, cx - 0.17, cx + 0.17, -0.17, 0.17, 2.11, 2.21, "vk_quoin", ch=0.015)
		r = 0.193
		prof = [(0.11, 2.21), (0.13, 2.235)] + [(r * math.sin(math.pi * k / 7) + 0.0001, 2.40 - r * math.cos(math.pi * k / 7))
												 for k in range(1, 7)] + [(0.03, 2.40 + r - 0.003)]
		prof = [(a, b) for a, b in prof if b >= 2.235 or a < 0.12]
		lathe(mb, (cx, 0.0, 0.0), prof, 10, "yd_quoin_moss", smooth=True, cap1=True)
		if sg < 0:  # iron pintles on the inner face of the west pier
			for z in (0.45, 1.15):
				cyl(mb, (-2.0, -0.18, z), (-1.92, -0.18, z), 0.022, 0.022, 5, "vk_iron", smooth=False, cap1=True)
				cyl(mb, (-1.935, -0.18, z), (-1.935, -0.18, z + 0.09), 0.016, 0.016, 5, "vk_iron", smooth=False, cap1=True)
	return {"Body": mb}


def b_gate(sp):
	mb = MB()
	hinge = Vector((-1.565, -0.12, 0.0))
	th = math.radians(5.1)
	M = Matrix.Translation(hinge) @ Matrix.Rotation(th, 4, "Z")
	leaf = MB()
	wk = "vk_boards_brown"
	bx(leaf, 0.02, 0.12, -0.035, 0.035, 0.08, 1.22, wk + "|z")  # hanging stile
	bx(leaf, 3.08, 3.15, -0.03, 0.03, 0.10, 1.17, wk + "|z")  # shutting stile
	for zc, hh in ((0.19, 0.09), (0.39, 0.09), (0.60, 0.09), (0.82, 0.09), (1.09, 0.12)):
		bx(leaf, 0.12, 3.08, -0.022, 0.022, zc - hh / 2, zc + hh / 2, wk + "|x")
	# diagonal brace (hinge foot -> top bar mid) and a short upright
	a, b = Vector((0.16, 0.0, 0.22)), Vector((1.75, 0.0, 1.05))
	d = (b - a)
	ang = math.atan2(d.z, d.x)
	box(leaf, tuple((a + b) / 2), (d.length, 0.04, 0.08), wk + "|x", rot=rot_y(-ang), drop_bottom=False)
	bx(leaf, 1.55, 1.62, -0.02, 0.02, 0.15, 1.15, wk + "|z")
	# iron hinge straps and latch
	for zc in (0.19, 1.09):
		bx(leaf, 0.04, 0.62, -0.034, -0.022, zc - 0.022, zc + 0.022, "vk_iron")
	bx(leaf, 3.0, 3.16, -0.04, -0.03, 0.93, 0.98, "vk_iron")
	leaf.transform(M)
	mb.merge(leaf)
	bx(mb, -1.75, -1.59, -0.20, -0.04, 0.0, 1.30, "vk_oak_frame|z", ch=0.012)  # hanging post
	tip = M @ Vector((3.15, 0.0, 0.0))
	bx(mb, 1.62, 1.74, tip.y - 0.06, min(0.2, tip.y + 0.04), 0.0, 0.85, "vk_oak_frame|z", ch=0.01)  # stop post
	return {"Body": mb}


def b_well(sp):
	H = sp["height_m"]
	mb = MB()
	n = 16
	lathe(mb, (0, 0, 0), [(0.745, 0.0), (0.74, 0.34)], n, "vk_stone_damp", smooth=True)
	lathe(mb, (0, 0, 0), [(0.74, 0.34), (0.725, 0.75)], n, "vk_granite", smooth=True)
	lathe(mb, (0, 0, 0), [(0.725, 0.75), (0.77, 0.765), (0.77, 0.84), (0.745, 0.865)], n, "yd_quoin_moss", smooth=False)
	lathe(mb, (0, 0, 0), [(0.745, 0.865), (0.53, 0.865)], n, "yd_quoin_moss", smooth=False)
	lathe(mb, (0, 0, 0), [(0.53, 0.865), (0.50, 0.84), (0.50, 0.30)], n, "vk_stone_damp", smooth=False)
	mb.poly([(0.5 * math.cos(2 * math.pi * i / n), 0.5 * math.sin(2 * math.pi * i / n), 0.32) for i in range(n)], "yd_water")
	# timber frame: uprights embedded in the well head, lintel, gable posts
	for sx in (-1, 1):
		bx(mb, sx * 0.635 - 0.06, sx * 0.635 + 0.06, -0.06, 0.06, 0.55, 2.24, "vk_oak_frame|z", ch=0.01)
		bx(mb, sx * 0.78 - 0.04, sx * 0.78 + 0.04, -0.04, 0.04, 2.24, 2.52, "vk_oak_frame|z")
		box(mb, (sx * 0.52, 0.0, 2.0), (0.34, 0.05, 0.05), "vk_oak_frame", rot=rot_y(sx * 0.785), drop_bottom=False)  # knee brace
	bx(mb, -0.83, 0.83, -0.065, 0.065, 2.12, 2.24, "vk_oak_frame|x", ch=0.01)
	# small terracotta gable roof (ridge along X) with a ridge roll
	for sy in (-1, 1):
		top = [(-0.87, 0.0, 2.555), (0.87, 0.0, 2.555), (0.87, sy * 0.53, 2.17), (-0.87, sy * 0.53, 2.17)]
		pts = top + [(p[0], p[1], p[2] - 0.05) for p in top]
		hull(mb, pts, "vk_roof_terracotta_a", drop_bottom=False)
	cyl(mb, (-0.88, 0, 2.555), (0.88, 0, 2.555), 0.042, 0.042, 6, "vk_ridge_terracotta_b", smooth=False, cap0=True, cap1=True,
		phase=math.pi / 6)
	# winch drum, axle and crank, rope down to the bucket on the rim
	cyl(mb, (-0.575, 0, 1.62), (0.575, 0, 1.62), 0.095, 0.095, 8, "vk_logs|x", smooth=True, cap0=True, cap1=True)
	cyl(mb, (0.575, 0, 1.62), (0.77, 0, 1.62), 0.022, 0.022, 5, "vk_iron", smooth=False, cap1=True)
	bx(mb, 0.755, 0.785, -0.02, 0.02, 1.33, 1.64, "vk_iron")
	cyl(mb, (0.77, 0, 1.35), (0.885, 0, 1.35), 0.02, 0.02, 5, "vk_iron", smooth=False, cap1=True)
	bc = (0.24, -0.595, 0.865)
	lathe(mb, bc, [(0.115, 0.0), (0.135, 0.25)], 10, "vk_boards_brown|z", smooth=True, cap1=False)
	lathe(mb, bc, [(0.131, 0.15), (0.134, 0.2)], 10, "vk_iron", smooth=False)
	mb.poly([(bc[0] + 0.12 * math.cos(2 * math.pi * i / 10), bc[1] + 0.12 * math.sin(2 * math.pi * i / 10), bc[2] + 0.2)
			 for i in range(10)], "yd_water")
	cyl(mb, (0.2, -0.09, 1.56), (0.24, -0.58, 1.12), 0.012, 0.012, 4, "vk_straw", smooth=False, cap1=False)
	cyl(mb, (0.13, -0.595, 1.115), (0.35, -0.595, 1.115), 0.01, 0.01, 4, "vk_iron", smooth=False, cap1=False)
	return {"Body": mb}


def b_trough(sp):
	mb = MB()
	k = "vk_stone_damp"
	bx(mb, -1.05, 1.05, -0.35, -0.25, 0.07, 0.54, k, ch=0.02)
	bx(mb, -1.05, 1.05, 0.25, 0.35, 0.07, 0.54, k, ch=0.02)
	bx(mb, -1.05, -0.95, -0.25, 0.25, 0.07, 0.54, k, ch=0.02)
	bx(mb, 0.95, 1.05, -0.25, 0.25, 0.07, 0.54, k, ch=0.02)
	mb.poly([(-0.95, -0.25, 0.47), (0.95, -0.25, 0.47), (0.95, 0.25, 0.47), (-0.95, 0.25, 0.47)], "yd_water")
	for x in (-0.68, 0.68):
		bx(mb, x - 0.17, x + 0.17, -0.37, 0.37, 0.0, 0.08, "vk_granite", ch=0.015)
	return {"Body": mb}


def b_woodpile(sp):
	s = sp["seed"]
	mb = MB()
	x0, x1, y0, y1 = -1.10, 0.55, -0.22, 0.28
	nx, nz = 12, 6

	def top(x):
		return 0.98 + 0.07 * noise1(x, 0.35, s + 1)

	def face(y, sgn, nx_, nz_, seed):
		P = [[None] * (nz_ + 1) for _ in range(nx_ + 1)]
		for i in range(nx_ + 1):
			x = x0 + (x1 - x0) * i / nx_
			for j in range(nz_ + 1):
				z = top(x) * j / nz_
				inner = 0 < i < nx_ and 0 < j < nz_
				d = (yl.noise3((x, z, y), 0.18, seed) - 0.5) * 0.07 if inner else 0.0
				P[i][j] = mb.vert((x, y + sgn * d, z))
		for i in range(nx_):
			for j in range(nz_):
				q = [P[i][j], P[i + 1][j], P[i + 1][j + 1], P[i][j + 1]]
				mb.face(q if sgn < 0 else list(reversed(q)), "yd_log_ends", True)
	face(y0, -1, nx, nz, s + 3)
	face(y1, 1, 6, 3, s + 4)
	# top: crowned strip along x
	xs = linspace(x0, x1, nx + 1)
	strip_loft(mb, xs, lambda x: [(y0, top(x)), ((y0 + y1) / 2, top(x) + 0.05), (y1, top(x))], "vk_logs|y", smooth=True, caps=False)
	for x, rev in ((x0, False), (x1, True)):
		pts = [(x, y0, 0.0), (x, y0, top(x)), (x, (y0 + y1) / 2, top(x) + 0.05), (x, y1, top(x)), (x, y1, 0.0)]
		mb.poly(list(reversed(pts)) if rev else pts, "vk_logs|y")
	# stakes holding the stack ends
	for x in (x0 - 0.04, x1 + 0.04):
		for y in (y0 - 0.04, y1 + 0.04):
			lean = 0.04 if x > 0 else -0.04
			pts = [(x + dx + lean * zz, y + dy, zz * 1.24) for zz in (0.0, 1.0) for dx in (-0.035, 0.035) for dy in (-0.035, 0.035)]
			hull(mb, pts, "vk_wood_post|z")
	# loose logs on top (along y)
	for i in range(5):
		xc = x0 + 0.22 + i * 0.3 + rnd(s, i, -0.06, 0.06)
		r = 0.065 + rnd(s, i + 10, -0.012, 0.012)
		yaw = rnd(s, i + 20, -0.3, 0.3)
		ln = 0.5
		d = Vector((math.sin(yaw), math.cos(yaw), 0)) * ln / 2
		c = Vector((xc, (y0 + y1) / 2 + rnd(s, i + 30, -0.05, 0.05), top(xc) + r - 0.02))
		cyl(mb, tuple(c - d), tuple(c + d), r, r, 6, "vk_logs|y", smooth=False, cap0=True, cap1=True)
	# chopping block with an axe, split pieces on the ground
	bcx, bcy = 0.93, 0.02
	lathe(mb, (bcx, bcy, 0), [(0.27, 0.0), (0.245, 0.06), (0.24, 0.43)], 10, "vk_logs|z", smooth=True)
	mb.poly([(bcx + 0.24 * math.cos(2 * math.pi * i / 10), bcy + 0.24 * math.sin(2 * math.pi * i / 10), 0.43) for i in range(10)],
			"yd_log_ends")
	head = Vector((bcx - 0.03, bcy - 0.02, 0.47))
	box(mb, tuple(head), (0.17, 0.035, 0.1), "vk_iron", rot=rot_z(0.5) @ rot_y(0.15), drop_bottom=False)
	cyl(mb, tuple(head + Vector((0.03, 0.04, 0.03))), (bcx + 0.2, bcy - 0.38, 0.86), 0.022, 0.018, 5, "vk_wood_post", smooth=False, cap1=True)
	for i, (x, y, yaw) in enumerate(((0.98, -0.32, 0.4), (1.12, -0.28, 1.3), (0.68, -0.3, 2.2), (0.95, 0.4, 0.15))):
		d = Vector((math.cos(yaw), math.sin(yaw), 0)) * 0.21
		c = Vector((x, y, 0.0))
		pts = [tuple(c + d * t + Vector((math.sin(yaw) * yy, -math.cos(yaw) * yy, zz))) for t in (-1, 1)
			   for yy, zz in ((-0.06, 0.0), (0.06, 0.0), (0.04, 0.07), (-0.03, 0.09))]
		hull(mb, pts, "vk_logs" if i % 2 else "yd_log_ends")
	return {"Body": mb}


def wheel(mb, c, r=0.66, n=16, spokes=8, yw=0.035):
	"""Spoked cart wheel in the XZ plane at c (axle along Y): felloe with an iron tyre, spokes, hub."""
	cx, cy, cz = c
	rings = []
	for rr, yy in ((r - 0.075, -yw), (r - 0.012, -yw), (r, -yw * 0.8), (r, yw * 0.8), (r - 0.012, yw), (r - 0.075, yw)):
		rings.append([(cx + rr * math.cos(2 * math.pi * i / n), cy + yy, cz + rr * math.sin(2 * math.pi * i / n)) for i in range(n)])
	ids = [[mb.vert(p) for p in rg] for rg in rings]
	kinds = ["vk_boards_brown", "vk_iron_rust", "vk_iron_rust", "vk_iron_rust", "vk_boards_brown", "vk_boards_brown"]
	for k in range(len(rings)):
		a, b = ids[k], ids[(k + 1) % len(rings)]
		for i in range(n):
			j = (i + 1) % n
			mb.face([a[i], a[j], b[j], b[i]], kinds[k], False)
	start = len(mb.f)
	# the felloe ring faces must point outward from the rim's own centre line: fix per face against the tube centre
	for k in range(start - len(rings) * n, start):
		f = mb.f[k]
		pts = [Vector(mb.v[i]) for i in f]
		fc = sum(pts, Vector((0, 0, 0))) / len(pts)
		rc = Vector((cx, cy, cz)) + Vector((fc.x - cx, 0, fc.z - cz)).normalized() * (r - 0.04)
		rc.y = cy
		nrm = yl.newell([tuple(p) for p in pts])
		if nrm.dot(fc - rc) < 0:
			mb.f[k] = list(reversed(f))
	cyl(mb, (cx, cy - 0.1, cz), (cx, cy + 0.1, cz), 0.09, 0.075, 8, "vk_boards_brown|y", smooth=True, cap0=True, cap1=True)
	for k in range(spokes):
		a = 2 * math.pi * (k + 0.5) / spokes
		d = Vector((math.cos(a), 0, math.sin(a)))
		cyl(mb, tuple(Vector(c) + d * 0.08), tuple(Vector(c) + d * (r - 0.07)), 0.022, 0.018, 4, "vk_boards_brown", smooth=False,
			cap1=False, phase=math.pi / 4)


def b_cart(sp):
	s = sp["seed"]
	H = sp["height_m"]
	mb = MB()
	ax, az = -0.35, 0.66
	alpha = math.asin((0.74 - 0.025) / 2.25)
	M = Matrix.Translation((ax, 0.0, 0.74)) @ Matrix.Rotation(alpha, 4, "Y")
	fr = MB()
	k = "vk_boards_brown"
	bx(fr, -1.25, 1.0, -0.52, 0.52, 0.0, 0.05, k + "|x")  # floor
	for sy in (-1, 1):
		bx(fr, -1.28, 1.02, sy * 0.56 - 0.045, sy * 0.56 + 0.045, -0.07, 0.08, k + "|x")  # sills
		# shaft: from the bed front down to the ground, tapering in
		pts = []
		for xl, yl_, hh in ((1.0, sy * 0.44, 0.075), (2.25, sy * 0.36, 0.05)):
			for dy in (-hh / 2, hh / 2):
				for dz in (-hh / 2, hh / 2):
					pts.append((xl, yl_ + dy, dz))
		hull(fr, pts, k + "|x", drop_bottom=False)
		# hay rack side: top rail flared out over the wheels, spindles
		bx(fr, -1.30, 1.06, sy * 0.72 - 0.025, sy * 0.72 + 0.025, 0.40, 0.45, "vk_wood_post|x")
		for i in range(8):
			xl = -1.22 + i * (2.2 / 7)
			cyl(fr, (xl, sy * 0.56, 0.07), (xl, sy * 0.72, 0.41), 0.018, 0.018, 4, "vk_wood_post|z", smooth=False, cap1=False,
				phase=math.pi / 4)
	bx(fr, -1.28, -1.22, -0.56, 0.56, 0.05, 0.30, k + "|y")  # tailboard
	bx(fr, 0.98, 1.04, -0.56, 0.56, 0.05, 0.34, k + "|y")  # front board
	bx(fr, -0.42, 0.42, -0.52, 0.52, -0.09, 0.0, k + "|y")  # bolster over the axle (local x around 0)
	# hay load and a sack (local frame), then tip the whole frame
	lim_pts = MB()
	# hay load (critic r1: the ellipsoid read as a loaf): a heap squared to the rack, uneven lumpy top, straw tufts
	hx0, hx1, hy = -1.2, 0.93, 0.68
	nu, nv = 10, 6

	def hay_z(u, v):
		x = hx0 + (hx1 - hx0) * u
		y = -hy + 2 * hy * v
		edge = min(u, 1 - u, v, 1 - v)
		k = int(round(u * nu)) * 31 + int(round(v * nv))
		lump = 0.1 * yl.fbm3((x, y, 0.0), 0.35, s + 5) + 0.06 * rnd(s, k + 700)
		tuft = 0.07 if rnd(s, k + 900) > 0.8 and edge > 0.1 else 0.0
		return 0.22 + min(1.0, edge * 5.0) * (0.14 + lump) + tuft
	G = [[lim_pts.vert((hx0 + (hx1 - hx0) * i / nu, -hy + 2 * hy * j / nv, hay_z(i / nu, j / nv))) for j in range(nv + 1)]
		 for i in range(nu + 1)]
	for i in range(nu):
		for j in range(nv):
			lim_pts.face([G[i][j], G[i + 1][j], G[i + 1][j + 1], G[i][j + 1]], "vk_straw", True)
	ring = [G[i][0] for i in range(nu)] + [G[nu][j] for j in range(nv)] + [G[i][nv] for i in range(nu, 0, -1)] + \
		[G[0][j] for j in range(nv, 0, -1)]
	for k in range(len(ring)):
		a_, b_ = ring[k], ring[(k + 1) % len(ring)]
		pa, pb = lim_pts.v[a_], lim_pts.v[b_]
		lo_a = lim_pts.vert((pa[0], pa[1], 0.06))
		lo_b = lim_pts.vert((pb[0], pb[1], 0.06))
		lim_pts.face([b_, a_, lo_a, lo_b], "vk_straw", False)
	blob(lim_pts, (0.72, -0.12, 0.17), (0.2, 0.26, 0.13), 1, 0.12, s + 1, "vk_cloth_ochre", cell=0.3, flat_bottom=0.06)
	fr.transform(M)
	lim_pts.transform(M)
	lim_pts.v = [yl.r6((max(-1.5, min(1.0, p[0])), max(-0.69, min(0.69, p[1])), min(H - 0.02, p[2]))) for p in lim_pts.v]
	mb.merge(fr)
	mb.merge(lim_pts)
	# axle tree and wheels
	bx(mb, ax - 0.05, ax + 0.05, -0.78, 0.78, az - 0.05, az + 0.06, "vk_boards_brown|y")
	for sy in (-1, 1):
		wheel(mb, (ax, sy * 0.80, az))
	return {"Body": mb}


def b_laundry(sp):
	s = sp["seed"]
	mb = MB()
	px = 2.88

	def zline(x):
		return 1.98 - 0.17 * (1 - (x / (px - 0.04)) ** 2)
	for sx in (-1, 1):
		lean = sx * 0.03
		pts = [(sx * px + dx + lean * zz, dy, zz * 2.17) for zz in (0.0, 1.0) for dx in (-0.045, 0.045) for dy in (-0.045, 0.045)]
		hull(mb, pts, "vk_wood_post|z")
		bx(mb, sx * px + lean - 0.02, sx * px + lean + 0.02, -0.12, 0.12, 2.05, 2.1, "vk_wood_post|y")  # small crossbar
	xs = linspace(-(px - 0.04), px - 0.04, 9)
	for a, b in zip(xs, xs[1:]):
		cyl(mb, (a, 0.0, zline(a)), (b, 0.0, zline(b)), 0.009, 0.009, 3, "vk_straw", smooth=False, cap1=False)
	# clothes prop (forked pole) holding up the line
	cyl(mb, (1.62, 0.17, 0.0), (1.55, 0.0, zline(1.55) + 0.03), 0.025, 0.02, 5, "vk_wood_post|z", smooth=False, cap1=True)
	items = [(-2.55, -1.3, 1.02, "vk_cloth_white", 0), (-1.08, -0.6, 0.62, "vk_cloth_blue", 1), (-0.38, 0.08, 0.58, "vk_cloth_ochre", 0),
			 (0.3, 1.35, 0.92, "vk_cloth_white", 0), (1.78, 2.14, 0.42, "vk_cloth_red", 0), (2.3, 2.62, 0.5, "vk_cloth_white", 0)]
	for i, (a, b, drop, kind, shirt) in enumerate(items):
		ph = rnd(s, i, 0, 6.28)
		amp = 0.025 + rnd(s, i + 10, 0.0, 0.02)
		bil = 0.04 + rnd(s, i + 20, 0.0, 0.04)

		def fn(u, v, a=a, b=b, drop=drop, ph=ph, amp=amp, bil=bil):
			x = a + (b - a) * u
			zt = zline(x) - 0.01
			y = amp * math.sin(ph + 2 * math.pi * x / 0.55) * (0.3 + 0.7 * v) + bil * v * v - 0.004
			return (x, y, zt - drop * v * (1 - 0.06 * math.sin(math.pi * u)))
		nu = max(2, int(round((b - a) / 0.25)))
		sheet(mb, fn, nu, 3, kind)
		if shirt:  # sleeves hanging from the shoulders
			for sx, xa in ((-1, a), (1, b)):
				def fs(u, v, xa=xa, sx=sx):
					x = xa + sx * (0.03 + 0.16 * v) + (u - 0.5) * 0.16
					zt = zline(xa) - 0.02 - 0.03 * u
					return (x, -0.01 + 0.02 * v, zt - 0.42 * v)
				sheet(mb, fs, 1, 2, kind)
	return {"Body": mb}


BUILDERS = {"wall_stone_high": b_wall_stone_high, "wall_brick_high": b_wall_brick_high, "wall_stone_low": b_wall_stone_low,
			"fence_rail": b_fence_rail, "fence_paling": b_fence_paling, "wall_stone_high_broken": b_wall_stone_high_broken,
			"wall_brick_high_broken": b_wall_brick_high_broken, "gateposts": b_gateposts, "gate": b_gate, "well": b_well,
			"trough": b_trough, "woodpile": b_woodpile, "cart": b_cart, "laundry": b_laundry}


# ---------------------------------------------------------------- scene, unwrap, checks, export

def reset_scene():
	bpy.ops.wm.read_factory_settings(use_empty=True)


def ids_all():
	return list(PROPS.keys())


def layout_offsets(ids):
	"""Props side by side along X in the build scene (40 m+ apart so the bake's AO never sees a neighbour prop)."""
	off, x = {}, 0.0
	for pid in ids:
		w = PROPS[pid]["footprint_m"][0]
		x += w / 2
		off[pid] = (x, 0.0, 0.0)
		x += w / 2 + 40.0
	return off


def build_all(ids, offsets=None):
	col = bpy.context.scene.collection
	out = {}
	for pid in ids:
		sp = PROPS[pid]
		parts = BUILDERS[sp["type"]](sp)
		root = bpy.data.objects.new(pid, None)
		col.objects.link(root)
		if offsets:
			root.location = offsets[pid]
		obs = {}
		for node, mb in parts.items():
			ob = mb.to_object(pid + "__" + node, col, period=sp["segment_m"] if sp["fit"] == "tile" else None)
			ob.parent = root
			obs[node] = ob
		out[pid] = {"root": root, "objects": obs, "mb": parts}
	bpy.context.view_layer.update()
	return out


def _edit(objs):
	if bpy.context.object and bpy.context.object.mode != "OBJECT":
		bpy.ops.object.mode_set(mode="OBJECT")
	bpy.ops.object.select_all(action="DESELECT")
	for o in objs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = objs[0]
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")


def unwrap(built):
	"""Smart-project every mesh, equalise texel density over all props, weight by the prop's `density`, pack all into
	one atlas (UV 0..1)."""
	objs = [o for pid in sorted(built) for _, o in sorted(built[pid]["objects"].items())]
	for o in objs:
		_edit([o])
		bpy.ops.uv.smart_project(angle_limit=math.radians(58), island_margin=0.0, area_weight=0.0, correct_aspect=True,
								 scale_to_bounds=False)
		bpy.ops.object.mode_set(mode="OBJECT")
	_edit(objs)
	bpy.ops.uv.average_islands_scale()
	bpy.ops.object.mode_set(mode="OBJECT")
	for pid in sorted(built):
		w = PROPS[pid].get("density", 1.0)
		for o in built[pid]["objects"].values():
			for d in o.data.uv_layers.active.data:
				d.uv = (d.uv[0] * w, d.uv[1] * w)
	_edit(objs)
	kw = dict(rotate=True, scale=True, margin=SPEC["atlas"]["pack_margin"])
	props = bpy.ops.uv.pack_islands.get_rna_type().properties.keys()
	if "margin_method" in props:
		kw["margin_method"] = "FRACTION"
	if "shape_method" in props:
		kw["shape_method"] = "CONCAVE"
	bpy.ops.uv.pack_islands(**{k: v for k, v in kw.items() if k in props})
	bpy.ops.object.mode_set(mode="OBJECT")
	size = SPEC["atlas"]["size"]
	for pid in sorted(built):
		a3 = auv = 0.0
		for o in built[pid]["objects"].values():
			me = o.data
			uv = me.uv_layers.active.data
			for p in me.polygons:
				a3 += p.area
				pts = [uv[li].uv for li in p.loop_indices]
				sa = 0.0
				for i in range(len(pts)):
					x0, y0 = pts[i]; x1, y1 = pts[(i + 1) % len(pts)]
					sa += x0 * y1 - x1 * y0
				auv += abs(sa) / 2
		print("UV %-28s area %7.1f m2  uv %.4f  density %5.1f px/m" % (pid, a3, auv, math.sqrt(auv / max(a3, 1e-9)) * size))


def tris(ob):
	return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def bounds(ob, root):
	vs = [ob.matrix_world @ v.co - root.location for v in ob.data.vertices]
	return [min(v[i] for v in vs) for i in range(3)], [max(v[i] for v in vs) for i in range(3)]


def budget(pid):
	sp = PROPS[pid]
	return 400 if sp["fit"] == "tile" else 1500


def contract_check(pid, info):
	sp = PROPS[pid]
	fx, fy = sp["footprint_m"]
	H = sp.get("rubble_max_m", sp["height_m"])
	tol = 0.02
	lo = [1e9] * 3; hi = [-1e9] * 3
	for node, ob in info["objects"].items():
		a, b = bounds(ob, info["root"])
		lo = [min(lo[i], a[i]) for i in range(3)]; hi = [max(hi[i], b[i]) for i in range(3)]
	inside = lo[0] >= -fx / 2 - tol and hi[0] <= fx / 2 + tol and lo[1] >= -fy / 2 - tol and hi[1] <= fy / 2 + tol
	ok = inside and lo[2] >= -tol and hi[2] <= H + tol
	t = sum(tris(o) for o in info["objects"].values())
	ok_t = t <= budget(pid)
	fill = ((hi[0] - lo[0]) / fx, (hi[1] - lo[1]) / fy, hi[2] / sp["height_m"])
	print("CHECK %-28s box x %.3f..%.3f y %.3f..%.3f z %.3f..%.3f | footprint %s h %.2f%s | fill %.2f %.2f %.2f | tris %d / %d %s%s" % (
		pid, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], sp["footprint_m"], sp["height_m"],
		(" (rubble <= %.2f)" % H) if "rubble_max_m" in sp else "", fill[0], fill[1], fill[2], t, budget(pid),
		"ok" if ok else "FAIL", "" if ok_t else " OVER-BUDGET"))
	return ok and ok_t, t


def export_material():
	m = bpy.data.materials.new(MAT)
	m.use_nodes = True
	bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Base Color"].default_value = (0.32, 0.30, 0.26, 1)
	bsdf.inputs["Roughness"].default_value = 0.9
	return m


def extras_for(pid, total):
	sp = PROPS[pid]
	e = {"prop_id": pid, "fit": sp["fit"], "footprint_m": [float(v) for v in sp["footprint_m"]], "height_m": float(sp["height_m"]),
		 "blocks": sp["blocks"], "tris": total, "front_axis": "+Z", "origin": "footprint_center_ground", "kit": "village_r2",
		 "part": "yard", "units": "metres"}
	if sp["fit"] == "tile":
		e["segment_m"] = float(sp["segment_m"])
	if "broken" in sp:
		e["broken"] = sp["broken"]
	if "broken_of" in sp:
		e["broken_of"] = sp["broken_of"]
		e["variant"] = "broken"
		e["rubble_max_m"] = float(sp["rubble_max_m"])
	return e


def export(built, out_dir):
	mat = export_material()
	os.makedirs(out_dir, exist_ok=True)
	props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
	for pid in sorted(built):
		info = built[pid]
		root = info["root"]
		loc = tuple(root.location)
		root.location = (0, 0, 0)
		total = 0
		for node, ob in info["objects"].items():
			me = ob.data
			me.materials.clear()
			me.materials.append(mat)
			for p in me.polygons:
				p.material_index = 0
			ob.name = node
			total += tris(ob)
		for k, v in extras_for(pid, total).items():
			root[k] = v
		bpy.ops.object.select_all(action="DESELECT")
		root.select_set(True)
		for ob in info["objects"].values():
			ob.select_set(True)
		path = os.path.join(out_dir, pid + ".glb")
		kw = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
				  export_extras=True, export_cameras=False, export_lights=False, export_animations=False,
				  export_materials="EXPORT", export_vertex_color="NONE", export_all_vertex_colors=False,
				  export_tangents=False, export_texcoords=True, export_normals=True, export_image_format="NONE")
		with foreign_props_stripped():  # B327: no mcp-for-blender props in the glb
			bpy.ops.export_scene.gltf(**{k: v for k, v in kw.items() if k in props})
		for node, ob in info["objects"].items():
			ob.name = pid + "__" + node
		root.location = loc
		print("WROTE", path, "tris", total)


LOOKS = {
	"vk_wall_stone_high": {"look": "wall", "role": "high", "note": "high garden wall (default)"},
	"vk_wall_brick_high": {"look": "wall", "role": "high_alt", "note": "brick variant of the high wall; spans of 3 m multiples read best"},
	"vk_wall_stone_low": {"look": "wall", "role": "low"},
	"vk_fence_rail": {"look": "wall", "role": "low_alt", "note": "paddock edges; obstacle depth <= ~0.45 m (stretched deeper the posts read as planks)"},
	"vk_fence_paling": {"look": "wall", "role": "low_alt", "note": "garden fences next to houses; obstacle depth <= ~0.35 m"},
	"vk_wall_stone_high_broken": {"broken_tile_of": "vk_wall_stone_high"},
	"vk_wall_brick_high_broken": {"broken_tile_of": "vk_wall_brick_high"},
}
DECOR_NOTES = {
	"vk_gateposts_stone": "place across a 4 m gap of a wall run (piers' outer faces at +-2.6 m meet the wall ends); a vk_gate_wood beside one pier",
	"vk_gate_wood": "hanging post at local -X: put it next to a gatepost / wall end, leaf lying along the wall (open)",
	"vk_well": "yard centre or a village square, >= 2 m from any drive strip",
	"vk_trough": "against a barn / wall or next to the well",
	"vk_woodpile": "against a house gable or barn side (back = +y/Godot -Z), chopping block at local +X",
	"vk_cart_farm": "yard or barn front; shafts at local +X",
	"vk_laundry_line": "behind / beside a house in its garden; thin, keep off through lines",
}


def manifest(tris_by_id):
	out = []
	for pid in ids_all():
		sp = PROPS[pid]
		tile = sp["fit"] == "tile"
		e = {"id": pid, "glb": "res://%s/%s.glb" % (GLB_DIR, pid), "part": "yard", "fit": sp["fit"],
			 "footprint_m": sp["footprint_m"], "height_m": sp["height_m"], "blocks": sp["blocks"]}
		if tile:
			e["segment_m"] = sp["segment_m"]
		e["front_axis"] = "+Z"
		e["breakable"] = "wall" if "broken" in sp else None
		e["broken"] = {"tile": sp["broken"]} if "broken" in sp else None
		e["tris"] = tris_by_id.get(pid)
		if pid in LOOKS:
			e["look_suggested"] = LOOKS[pid]
		elif sp["blocks"] == "none":
			e["look_suggested"] = {"clutter": ["village", "house"], "note": DECOR_NOTES.get(pid, "")}
		if "broken_of" in sp:
			e["kit_props_entry"] = {"fair": False, "shadows": True, "range_m": 0}
		elif sp["blocks"] == "high":
			e["kit_props_entry"] = {"fair": True, "shadows": True, "range_m": 0}
		elif sp["blocks"] == "low":
			e["kit_props_entry"] = {"fair": False, "shadows": True, "range_m": 480}
		else:
			e["kit_props_entry"] = {"fair": False, "shadows": pid != "vk_trough", "range_m": 300}
		e["notes"] = sp.get("_doc", "")
		if "broken_of" in sp:
			e["notes"] += " Rubble <= %.2f m; nominal height_m equals the intact tile so it stretches with the same box; non-blocking look (the sim span is gone)." % sp["rubble_max_m"]
		out.append(e)
	return {"part": "yard", "contract_version": 1, "material": MAT, "atlas": "res://assets/textures/world/village/yard/", "assets": out}


def parse_args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", default=str(REPO / GLB_DIR))
	p.add_argument("--only", default="")
	p.add_argument("--blend", default="")
	p.add_argument("--no-manifest", action="store_true")
	return p.parse_args(argv)


def main():
	a = parse_args()
	reset_scene()
	ids = ids_all()
	built = build_all(ids, layout_offsets(ids))
	unwrap(built)
	bad = 0
	tri = {}
	for pid in ids:
		ok, t = contract_check(pid, built[pid])
		tri[pid] = t
		bad += not ok
	if a.blend:
		bpy.ops.wm.save_as_mainfile(filepath=a.blend)
	only = [s for s in a.only.split(",") if s] or ids
	export({k: v for k, v in built.items() if k in only}, a.out if os.path.isabs(a.out) else str(REPO / a.out))
	if not a.no_manifest:
		(HERE / "manifest_part.json").write_text(json.dumps(manifest(tri), indent=2, ensure_ascii=False) + "\n")
		print("WROTE", HERE / "manifest_part.json")
	print("BUILD done, %d contract failures" % bad)
	if bad:
		sys.exit(1)


if __name__ == "__main__":
	main()
