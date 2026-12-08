"""Nature / linear / clutter part of the world kit: own deterministic headless builder.

    blender -b --factory-startup -P assets/source/world/nature/build_nature.py -- [--out assets/models/world] \
        [--only wall_stone_low,tree_oak] [--blend /data/art/work/panzer_lanes/map_assets/nature/build.blend]

Builds every prop of specs/nature.json (walls, fence, hedge, trees, rocks, bridge rail + deck, road-side clutter),
unwraps all of them into ONE shared atlas (assets/textures/world/nature/, painted by bake_nature.py, which imports
this module and rebuilds the same geometry) and writes one glb per prop: root node = prop id with the contract extras
(prop_id, fit, footprint_m, height_m, blocks, tris, segment_m for tiles), children Body (or Trunk + Canopy for trees),
materials world_nature / world_nature_canopy (mapped to the shared .tres in Godot). Blender +Y forward = Godot -Z.
Contract: assets/source/world/README.md. Two builds give byte-identical glbs.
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
REPO = HERE.parents[3]
sys.path.insert(0, str(HERE))
import nature_lib as nl  # noqa: E402
sys.path.insert(0, str(REPO / "assets/source/tanks"))
from export_clean import foreign_props_stripped  # noqa: E402
from nature_lib import MB, box, blob, cyl, hull, lathe, linspace, noise1, noise2, rnd, rot_x, rot_y, rot_z, strip_loft  # noqa: E402

SPEC = json.loads((HERE / "specs/nature.json").read_text())
PROPS = {k: v for k, v in SPEC["props"].items() if not k.startswith("_")}
CANOPY_KINDS = ("leaf_oak", "leaf_poplar", "leaf_pine")


def periodic(L, cell):
	n = L / cell
	assert abs(n - round(n)) < 1e-6, (L, cell)
	return int(round(n))


# ---------------------------------------------------------------- walls / fence / hedge (tile along X)

def b_wall_dry(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	top = 0.78
	xs = linspace(-L / 2, L / 2, int(round(L / 0.25)) + 1)
	P = periodic(L, 0.5)
	lv = [(0.0, D / 2), (0.24, D / 2 - 0.035), (0.52, D / 2 - 0.1), (top, 0.4)]

	def prof(x):
		left, right = [], []
		for i, (z, w) in enumerate(lv):
			nlft = noise1(x, 0.5, s + i, P)
			nrgt = noise1(x, 0.5, s + 40 + i, P)
			dz = 0.0 if i == 0 else (noise1(x, 0.5, s + 80 + i, P) - 0.5) * 0.05
			left.append((-(w - 0.06 * nlft), z + dz))
			right.append((w - 0.06 * nrgt, z + dz))
		return left + list(reversed(right))
	strip_loft(mb, xs, prof, "drystone", smooth=False)
	# coping: a run of flat cap stones (critic R1: upright slabs read as a serrated ribbon), irregular lengths that
	# fill the segment exactly, slightly proud of the body, slight tilts; all inside the segment and under H
	n = 8
	wts = [0.75 + rnd(s, i, 0.0, 0.5) for i in range(n)]
	tot = sum(wts)
	x = -L / 2
	for i in range(n):
		ln = L * wts[i] / tot
		xc = x + ln / 2
		x += ln
		h = 0.14 + rnd(s, i + 100, -0.015, 0.025)
		d = 0.9 + rnd(s, i + 200, -0.05, 0.05)
		r = rot_y(rnd(s, i + 300, -0.035, 0.035)) @ rot_x(rnd(s, i + 350, -0.04, 0.04))
		pts = [r @ Vector(p) for p in nl.box_points((ln - 0.035, d, h), 0.035)]
		zmin = min(p.z for p in pts); zmax = max(p.z for p in pts)
		xmax = max(abs(p.x) for p in pts)
		if xmax > ln / 2 - 0.005:
			pts = [Vector((p.x * (ln / 2 - 0.005) / xmax, p.y, p.z)) for p in pts]
		cz = top - 0.025 - zmin
		if cz + zmax > H - 0.004:
			cz = H - 0.004 - zmax
		hull(mb, [p + Vector((xc, rnd(s, i + 400, -0.03, 0.03), cz)) for p in pts], "drystone", drop_bottom=False)
	return {"Body": mb}


def b_wall_mortar(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	top = 2.26
	xs = linspace(-L / 2, L / 2, int(round(L / 0.5)) + 1)
	P = periodic(L, 1.0)
	lv = [(0.0, D / 2), (0.42, D / 2), (0.46, D / 2 - 0.06), (1.4, D / 2 - 0.1), (top, 0.44)]

	def prof(x):
		left, right = [], []
		for i, (z, w) in enumerate(lv):
			a = 0.0 if i < 2 else 0.018
			left.append((-(w - a * noise1(x, 1.0, s + i, P)), z))
			right.append((w - a * noise1(x, 1.0, s + 40 + i, P), z))
		return left + list(reversed(right))
	strip_loft(mb, xs, prof, "mortar_stone")
	# slab coping, then a rounded mortar ridge, continuous over the joint
	n = int(round(L / 0.8))
	pitch = L / n
	for i in range(n):
		xc = -L / 2 + (i + 0.5) * pitch
		box(mb, (xc, rnd(s, i, -0.01, 0.01), top + 0.06), (pitch - 0.025, 1.0, 0.12), "mortar_stone", ch=0.025, drop_bottom=False)

	def ridge(x):
		return [(-0.42, top + 0.11), (-0.34, top + 0.17), (-0.18, H - 0.03), (0.0, H - 0.003), (0.18, H - 0.03),
				(0.34, top + 0.17), (0.42, top + 0.11)]
	strip_loft(mb, [-L / 2, L / 2], ridge, "mortar_stone", smooth=True)
	return {"Body": mb}


def b_fence(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	P = periodic(L, 0.5)
	xs = linspace(-L / 2, L / 2, int(round(L / 0.5)) + 1)

	def bank(x):
		pts = [(-D / 2, 0.0), (-0.45, 0.1), (-0.2, 0.2), (0.2, 0.2), (0.45, 0.1), (D / 2, 0.0)]
		return [(y, z + (0 if z == 0 else (noise1(x, 0.5, s + j, P) - 0.5) * 0.06)) for j, (y, z) in enumerate(pts)]
	strip_loft(mb, xs, bank, "grass_bank", smooth=True)
	for side in (-1, 1):
		yp = side * 0.5
		lean = rnd(s, 10 + side, -0.03, 0.03)
		hp = H - 0.01 - rnd(s, 20 + side, 0.0, 0.05)
		pts = [rot_x(lean) @ Vector(p) for p in nl.box_points((0.15, 0.14, hp), 0.018)]
		hull(mb, [p + Vector((rnd(s, 30 + side, -0.2, 0.2), yp, hp / 2)) for p in pts], "wood_v", drop_bottom=False)
		yr = side * (0.5 - 0.07 - 0.032)
		for k, z in enumerate((0.36, 0.63, 0.88)):
			box(mb, (0.0, yr, z), (L, 0.06, 0.11), "wood", ch=0.0, drop_bottom=False)
	return {"Body": mb}


def b_hedge(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	half = D / 2
	P2 = periodic(L, 0.5)

	def bank(x):
		pts = [(-half, 0.0), (-0.68, 0.2), (-0.56, 0.4), (-0.32, 0.56), (0.32, 0.56), (0.56, 0.4), (0.68, 0.2), (half, 0.0)]
		return [(y if abs(y) == half else y - math.copysign(0.05 * noise1(x, 0.5, s + j, P2), y),
				 z + (0 if z == 0 else (noise1(x, 0.5, s + 20 + j, P2) - 0.5) * 0.08)) for j, (y, z) in enumerate(pts)]
	strip_loft(mb, linspace(-L / 2, L / 2, int(round(L / 0.5)) + 1), bank, "bank", smooth=True)
	# shrub: a knobbly superellipse tube over the bank top (periodic noise, inward only, so it never leaves the strip),
	# top 1.05 .. 1.38 m, plus clumps inside the segment that break the top line
	Pa, Pb = periodic(L, L / 4), periodic(L, L / 10)
	nt = 15
	thetas = linspace(-1.4, 1.4, nt)
	base = 0.4

	def shrub(x):
		topz = 1.08 + 0.22 * noise1(x, L / 4, s + 3, Pa) + 0.06 * noise1(x, L / 10, s + 4, Pb)
		b = topz - base
		pts = [(-0.56, 0.3)]
		for j, t in enumerate(thetas):
			sn, cs = math.sin(t), math.cos(t)
			u = j * 0.2
			k = 1.0 - 0.2 * noise2(x, u, 0.3125, s + 5, periodic(L, 0.3125)) \
				- 0.12 * noise2(x, u, 0.625, s + 6, periodic(L, 0.625))
			y = 0.735 * math.copysign(abs(sn) ** 0.65, sn) * k
			z = base + b * (abs(cs) ** 0.7) * k
			pts.append((max(-0.735, min(0.735, y)), min(H - 0.01, z)))
		pts.append((0.56, 0.3))
		return pts
	strip_loft(mb, linspace(-L / 2, L / 2, int(round(L / 0.2)) + 1), shrub, "foliage_hedge", smooth=True)

	def lim(p):
		p.x = max(-L / 2 + 0.02, min(L / 2 - 0.02, p.x))
		p.y = max(-0.735, min(0.735, p.y))
		p.z = min(H - 0.008, p.z)
		return p
	n = 7
	for i in range(n):
		xc = -L / 2 + (i + 0.5) * L / n + rnd(s, i, -0.12, 0.12)
		r = 0.5 + rnd(s, i + 29, 0.0, 0.18)
		r = min(r, L / 2 - abs(xc) + 0.15)
		blob(mb, (xc, rnd(s, i + 9, -0.22, 0.22), 0.78 + rnd(s, i + 19, 0.0, 0.2)),
			 (r, r * 0.95, r * 0.8), 2, 0.26, s + i, "foliage_hedge", cell=0.3, limit=lim)
	return {"Body": mb}


# ---------------------------------------------------------------- trees (Trunk + Canopy)

def canopy_limit(R, H, zmin=0.0):
	def lim(p):
		rh = math.hypot(p.x, p.y)
		if rh > R:
			p.x *= R / rh
			p.y *= R / rh
		p.z = max(zmin, min(H - 0.03, p.z))
		return p
	return lim


def b_tree_oak(sp):
	H = sp["height_m"]; R = sp["canopy_radius_m"] - 0.02; s = sp["seed"]
	tr, ca = MB(), MB()
	# trunk ~0.65 m thick with root flare and taper (critic R1: 0.35 m read as a stick), forking at 3 m into two
	# limbs that show below the crown, plus thinner limbs inside it
	lathe(tr, (0, 0, 0), [(0.6, 0.0), (0.44, 0.3), (0.36, 0.9), (0.33, 2.0), (0.3, 2.9), (0.2, 4.4), (0.13, 5.6)], 10, "bark_oak")
	for tip in ((1.25, 0.5, 4.9), (-1.05, -0.6, 5.0)):
		cyl(tr, (0, 0, 2.75), tip, 0.24, 0.12, 8, "bark_oak", cap1=False)
	for i, tip in enumerate(((0.15, -1.1, 5.4), (-0.45, 1.0, 5.2))):
		cyl(tr, (0, 0, 3.4 + 0.3 * i), tip, 0.13, 0.07, 6, "bark_oak", cap1=False)
	lim = canopy_limit(R, H, 3.6)
	blob(ca, (0.0, 0.0, 6.3), (2.2, 2.1, 1.7), 3, 0.2, s, "leaf_oak", cell=0.7, limit=lim)
	blob(ca, (0.2, -0.1, 7.95), (1.6, 1.5, 1.15), 2, 0.2, s + 1, "leaf_oak", cell=0.6, limit=lim)
	off = rnd(s, 5, 0, 1.2)
	for i in range(7):
		a = off + i * 2 * math.pi / 7 + rnd(s, 40 + i, -0.2, 0.2)
		d = 1.55 + rnd(s, 10 + i, -0.12, 0.1)
		z = 4.8 + (i % 4) * 0.75 + rnd(s, 20 + i, -0.2, 0.2)
		r = 1.1 + rnd(s, 30 + i, -0.12, 0.08)
		blob(ca, (d * math.cos(a), d * math.sin(a), z), (r, r * 0.95, r * 0.85), 2, 0.22, s + 2 + i, "leaf_oak", cell=0.5, limit=lim)
	return {"Trunk": tr, "Canopy": ca}


def b_tree_poplar(sp):
	H = sp["height_m"]; s = sp["seed"]
	tr, ca = MB(), MB()
	lathe(tr, (0, 0, 0), [(0.32, 0.0), (0.25, 0.3), (0.21, 1.0), (0.18, 2.5), (0.12, 4.0)], 8, "bark_poplar")
	lim = canopy_limit(1.9, H, 1.5)
	prof = [(0.25, 1.6), (0.85, 2.1), (1.25, 2.9), (1.45, 3.9), (1.5, 4.9), (1.42, 5.9), (1.28, 6.9), (1.05, 7.8),
			(0.78, 8.6), (0.45, 9.3), (0.12, 9.85)]
	n = 14
	rings = []
	for j, (r, z) in enumerate(prof):
		rg = []
		for i in range(n):
			t = 2 * math.pi * i / n + j * 0.21
			p = Vector((r * math.cos(t), r * math.sin(t), z))
			k = 1.0 + 0.4 * (nl.fbm3(p, 0.6, s) - 0.5) + 0.08 * math.sin(5 * t + 0.9 * z)
			p = Vector((p.x * k, p.y * k, z + (nl.noise3(p, 0.6, s + 1) - 0.5) * 0.25 * (0 < j < len(prof) - 1)))
			rg.append(tuple(lim(p)))
		rings.append(rg)
	nl.loft_rings(ca, rings, "leaf_poplar", True, cap0=True, cap1=True)
	for i, (z, a) in enumerate(((2.9, 0.4), (4.0, 3.5), (4.9, 2.0), (6.1, 4.9), (7.0, 1.0), (7.9, 3.0))):
		r = 0.8 if z < 7 else 0.6
		blob(ca, (r * math.cos(a), r * math.sin(a), z), (0.66, 0.62, 0.9), 2, 0.22, s + 3 + i, "leaf_poplar", cell=0.4, limit=lim)
	return {"Trunk": tr, "Canopy": ca}


def b_tree_pine(sp):
	H = sp["height_m"]; R = sp["canopy_radius_m"] - 0.02; s = sp["seed"]
	tr, ca = MB(), MB()
	lean = Matrix(((1, 0, 0.035), (0, 1, 0), (0, 0, 1)))
	lathe(tr, (0, 0, 0), [(0.34, 0.0), (0.26, 0.3), (0.22, 1.5), (0.19, 4.0), (0.15, 6.5), (0.1, 8.9)], 8, "bark_pine", m=lean)
	lim = canopy_limit(R, H, 5.6)
	clumps = [(0.0, 0.2, 8.95, 1.5, 1.35, 0.8), (0.7, 1.25, 8.1, 1.2, 1.1, 0.8), (2.8, 1.3, 7.65, 1.2, 1.05, 0.78),
			  (4.7, 1.25, 7.0, 1.15, 1.0, 0.74), (1.75, 1.15, 6.6, 1.0, 0.9, 0.68), (3.85, 1.0, 8.55, 1.05, 0.95, 0.7),
			  (5.6, 0.9, 6.25, 0.9, 0.8, 0.62)]
	for i, (a, d, z, rx, ry, rz) in enumerate(clumps):
		c = (d * math.cos(a) + 0.035 * z, d * math.sin(a), z)
		blob(ca, c, (rx, ry, rz), 2, 0.22, s + i, "leaf_pine", cell=0.45, limit=lim, flat_bottom=z - rz * 0.4)
		if d > 0.5:
			cyl(tr, (0.035 * (z - 0.5), 0, z - 0.5), c, 0.085, 0.045, 5, "bark_pine", cap1=False)
	return {"Trunk": tr, "Canopy": ca}


# ---------------------------------------------------------------- rocks (scatter)

ROCK_CHUNKS = {
	"rock_outcrop_s": [((0, 0), (1.3, 1.2, 1.5), 200), ((0.95, -0.7), (0.8, 0.72, 0.85), 130), ((-0.9, 0.65), (0.75, 0.75, 0.6), 110)],
	"rock_outcrop_m": [((-0.6, 0.0), (2.0, 1.6, 3.0), 210), ((1.4, 0.3), (1.6, 1.35, 2.2), 180), ((-2.2, -0.5), (1.0, 1.0, 1.2), 120),
					   ((0.5, -1.2), (1.0, 0.8, 1.0), 100), ((2.5, -0.7), (0.7, 0.6, 0.7), 90)],
	"rock_outcrop_l": [((-0.8, 0.3), (2.6, 2.2, 5.0), 240), ((1.6, -0.4), (2.2, 2.0, 3.6), 210), ((-2.8, -0.8), (1.4, 1.5, 2.0), 150),
					   ((2.9, 1.2), (1.1, 1.2, 1.6), 130), ((0.3, 2.0), (1.3, 1.0, 1.3), 130), ((-0.4, -2.2), (1.2, 0.9, 1.1), 110),
					   ((3.3, -1.8), (0.8, 0.7, 0.8), 100)],
}


def rock_chunk(mb, c, radii, n, seed):
	ga = math.pi * (3 - math.sqrt(5))
	pts = []
	for i in range(n):
		zf = 1 - 2 * (i + 0.5) / n
		rr = math.sqrt(max(0.0, 1 - zf * zf))
		th = ga * i + rnd(seed, i, -0.3, 0.3)
		d = Vector((rr * math.cos(th), rr * math.sin(th), zf))
		d = Vector([math.copysign(abs(v) ** 0.7, v) for v in d])
		k = 0.8 + 0.2 * rnd(seed, i + 1000)
		z = d.z * radii[2] * k
		if z > 0.72 * radii[2]:
			z = 0.72 * radii[2] + (z - 0.72 * radii[2]) * 0.35  # flat-ish tops (bedding planes)
		pts.append((c[0] + d.x * radii[0] * k, c[1] + d.y * radii[1] * k, max(0.0, z)))
	hull(mb, pts, "rock")


def b_rock(sp, pid):
	L, D = sp["footprint_m"]; H = sp["height_m"]; s = sp["seed"]
	mb = MB()
	for i, (c, radii, n) in enumerate(ROCK_CHUNKS[pid]):
		rock_chunk(mb, c, radii, n, s * 10 + i)
	nl.fit_box(mb, (L - 0.01, D - 0.01, H - 0.005))
	return {"Body": mb}


# ---------------------------------------------------------------- bridge

def b_rail(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]
	mb = MB()
	h = D / 2

	def prof(x):
		# wall coping 3 cm below the pilaster caps, plinth 1.5 cm inside the pilaster faces: no coplanar faces
		# (they bake black: the AO rays hit the twin face)
		top = H - 0.03
		return [(-h + 0.015, 0.0), (-h + 0.015, 0.16), (-0.32, 0.2), (-0.31, top - 0.16), (-0.375, top - 0.13),
				(-0.375, top - 0.06), (-0.33, top), (0.33, top), (0.375, top - 0.06), (0.375, top - 0.13),
				(0.31, top - 0.16), (0.32, 0.2), (h - 0.015, 0.16), (h - 0.015, 0.0)]
	strip_loft(mb, linspace(-L / 2, L / 2, 5), prof, "ashlar")
	box(mb, (0, 0, 0.45), (0.5, D, 0.9), "ashlar", ch=0.02, drop_bottom=True)
	box(mb, (0, 0, H - 0.05), (0.6, D, 0.1), "ashlar", ch=0.02, drop_bottom=False)
	return {"Body": mb}


def b_deck(sp):
	L, D = sp["footprint_m"]; H = sp["height_m"]
	mb = MB()
	hx, hy = L / 2, D / 2
	road_y, kerb_y = 6.4, 6.7
	road_z, kerb_z, foot_z = 0.06, H - 0.05, 0.2
	bottom = -sp["below_ground_m"]
	# road: setts, ramped to 0 over the last metre
	xs = [-hx, -hx + 1.0] + [x for x in linspace(-hx + 3.0, hx - 3.0, 12)] + [hx - 1.0, hx]
	zs = [0.0 if abs(x) >= hx - 1e-6 else road_z for x in xs]
	for (x0, z0), (x1, z1) in zip(zip(xs, zs), zip(xs[1:], zs[1:])):
		mb.poly([(x0, -road_y, z0), (x1, -road_y, z1), (x1, road_y, z1), (x0, road_y, z0)], "cobble")
	for side in (-1, 1):
		def kerb(x, side=side):
			pts = [(road_y, 0.0), (road_y, kerb_z), (kerb_y, kerb_z), (kerb_y + 0.03, foot_z), (hy, foot_z), (hy, 0.0)]
			pts = [(side * y, z) for y, z in pts]
			return pts if side > 0 else list(reversed(pts))
		strip_loft(mb, [-hx, hx], kerb, "ashlar")
	# spandrel faces, arch soffits, pier and abutments (all below ground level except the top 0.2 m)
	spans = [(-10.0, -1.0), (1.0, 10.0)]
	spring, crown = -2.5, -0.7

	def zb(x):
		for a, b in spans:
			if a - 1e-6 <= x <= b + 1e-6:
				xc, hw = (a + b) / 2, (b - a) / 2
				return spring + (crown - spring) * math.sqrt(max(0.0, 1 - ((x - xc) / hw) ** 2))
		return bottom
	# spandrel outline: [-14..-10 abutment, under the bank][span 1][pier -1..1][span 2][10..14 abutment]
	bank = -0.4
	st = [(-hx, bank), (-10.0, bank), (-10.0, bottom)] + [(x, zb(x)) for x in linspace(-10.0, -1.0, 13)] + [(-1.0, bottom), (1.0, bottom)] \
		+ [(x, zb(x)) for x in linspace(1.0, 10.0, 13)] + [(10.0, bottom), (10.0, bank), (hx, bank)]
	for side in (-1, 1):
		y = side * hy
		for (x0, z0), (x1, z1) in zip(st, st[1:]):
			if abs(x1 - x0) < 1e-6:
				continue
			mb.poly([(x0, y, foot_z), (x1, y, foot_z), (x1, y, z1), (x0, y, z0)][::side], "ashlar")
	for a, b in spans:
		xsp = linspace(a, b, 13)
		for x0, x1 in zip(xsp, xsp[1:]):
			mb.poly([(x0, hy, zb(x0)), (x1, hy, zb(x1)), (x1, -hy, zb(x1)), (x0, -hy, zb(x0))], "ashlar")  # soffit, faces down
		for x, sgn in ((a, 1), (b, -1)):
			mb.poly([(x, -hy, spring), (x, hy, spring), (x, hy, bottom), (x, -hy, bottom)][::-sgn], "ashlar")
	for x in (-hx, hx):  # end faces: only the 0.2 m above the bank (the rest is under the terrain)
		mb.poly([(x, -hy, foot_z), (x, hy, foot_z), (x, hy, 0.0), (x, -hy, 0.0)][::1 if x < 0 else -1], "ashlar")
	return {"Body": mb}


# ---------------------------------------------------------------- road-side clutter (blocks: none)

def b_pole(sp):
	H = sp["height_m"]
	mb = MB()
	lathe(mb, (0, 0, 0), [(0.125, 0.0), (0.112, 3.4), (0.1, 6.86)], 8, "wood_v", cap1=True)
	box(mb, (0, 0, 6.56), (1.28, 0.1, 0.1), "wood", ch=0.012, drop_bottom=False)
	for sx in (-1, 1):
		cyl(mb, (0, 0.0, 6.05), (sx * 0.42, 0.0, 6.5), 0.025, 0.025, 4, "iron", cap1=False)
	for x in (-0.58, -0.3, 0.3, 0.58):
		lathe(mb, (x, 0, 6.61), [(0.02, 0.0), (0.045, 0.07), (0.03, 0.11), (0.04, 0.17), (0.0, 0.21)], 6, "porcelain")
	return {"Body": mb}


def crate(mb, c, size, yaw, kind="wood"):
	r = rot_z(yaw)
	box(mb, c, size, kind, ch=0.02, rot=r, drop_bottom=c[2] - size[2] / 2 < 1e-4)
	for dz in (-size[2] / 2 + 0.05, size[2] / 2 - 0.05):
		box(mb, (c[0] + (r @ Vector((0, 0, dz))).x, c[1], c[2] + dz), (size[0] - 0.08, size[1] + 0.03, 0.07), kind, ch=0.0, rot=r,
			drop_bottom=False)


def b_crates(sp):
	mb = MB()
	crate(mb, (-0.5, 0.15, 0.25), (1.0, 0.62, 0.5), 0.03)
	crate(mb, (0.58, 0.08, 0.25), (1.0, 0.62, 0.5), -0.06)
	crate(mb, (0.05, 0.12, 0.75), (1.0, 0.62, 0.5), 1.52)
	crate(mb, (0.72, -0.52, 0.15), (0.6, 0.3, 0.3), 0.3, "paint_olive")
	return {"Body": mb}


def b_hay(sp):
	mb = MB()
	s = sp["seed"]
	size = (0.95, 0.48, 0.37)
	pos = [(-0.5, -0.26, 0), (0.5, -0.26, 0), (-0.5, 0.26, 0), (0.5, 0.26, 0), (0.0, -0.25, 1), (0.03, 0.25, 1)]
	for i, (x, y, lvl) in enumerate(pos):
		box(mb, (x, y, size[2] / 2 + lvl * size[2]), size, "hay", ch=0.07, rot=rot_z(rnd(s, i, -0.05, 0.05)), drop_bottom=lvl == 0)
	box(mb, (0.0, 0.0, size[2] * 2.5), size, "hay", ch=0.07, rot=rot_z(math.pi / 2 + 0.06), drop_bottom=False)
	box(mb, (-0.95, 0.52, size[2] / 2), size, "hay", ch=0.07, rot=rot_z(0.5), drop_bottom=True)
	return {"Body": mb}


def drum(mb, c, kind, lying=False, yaw=0.0):
	r = 0.29
	# 12 sides, smooth; rolling hoops as one low rounded ridge each (critic R1: proud flat bands read as stacked drums)
	prof = [(r, 0.0), (r, 0.27), (r + 0.007, 0.295), (r, 0.32), (r, 0.56), (r + 0.007, 0.585), (r, 0.61), (r, 0.88)]
	if lying:
		m = rot_z(yaw) @ rot_x(math.pi / 2)
		lathe(mb, (c[0], c[1], r), [(a, b - 0.44) for a, b in prof], 12, kind, cap0=True, cap1=True, m=m)
	else:
		lathe(mb, c, prof, 12, kind, cap1=True)


def b_drums(sp):
	mb = MB()
	drum(mb, (-0.5, -0.32, 0), "drum_paint")
	drum(mb, (0.12, -0.42, 0), "drum_paint_b")
	drum(mb, (-0.28, 0.3, 0), "drum_paint")
	drum(mb, (0.5, 0.3, 0), "drum_paint_b", lying=True, yaw=0.45)
	return {"Body": mb}


def wheel(mb, m, r=0.55):
	"""Cart wheel in the local XZ plane (axle along local Y), transformed by m (4x4)."""
	n = 12
	rings = []
	for (rr, yy) in ((r - 0.06, -0.035), (r, -0.035), (r, 0.035), (r - 0.06, 0.035)):
		rings.append([tuple(m @ Vector((rr * math.cos(2 * math.pi * i / n), yy, rr * math.sin(2 * math.pi * i / n)))) for i in range(n)])
	rings.append(rings[0])
	nl.loft_rings(mb, list(reversed(rings)), "wood", smooth=False)
	hub0, hub1 = m @ Vector((0, -0.12, 0)), m @ Vector((0, 0.12, 0))
	cyl(mb, hub0, hub1, 0.08, 0.08, 6, "wood", smooth=False, cap0=True, cap1=True)
	for i in range(6):
		a = 2 * math.pi * i / 6
		d = Vector((math.cos(a), 0, math.sin(a)))
		mid = d * (r - 0.03) / 2
		rot = (m.to_3x3() @ Matrix.Rotation(-a, 3, "Y"))
		hull(mb, [m @ mid + rot @ Vector(p) for p in nl.box_points((r - 0.1, 0.04, 0.04))], "wood", drop_bottom=False)


def b_cart(sp):
	mb = MB()
	roll = math.atan2(0.42, 1.15)
	mbed = Matrix.Translation((0.0, 0.0, 0.33)) @ Matrix.Rotation(roll, 4, "X")
	parts = [((0, 0, 0), (2.3, 1.15, 0.06)), ((0, -0.55, 0.17), (2.3, 0.05, 0.32)), ((0, 0.55, 0.17), (2.3, 0.05, 0.32)),
			 ((-1.13, 0, 0.17), (0.05, 1.15, 0.32)), ((1.13, 0, 0.17), (0.05, 1.15, 0.32))]
	for c, size in parts:
		pts = [mbed @ (Vector(c) + Vector(p)) for p in nl.box_points(size, 0.01)]
		lo = min(p.z for p in pts)
		if lo < 0:
			pts = [Vector((p.x, p.y, max(0.0, p.z))) for p in pts]
		hull(mb, pts, "wood", drop_bottom=False)
	wheel(mb, Matrix.Translation((0.0, 0.7, 0.55)))
	wheel(mb, Matrix.Translation((1.15, -0.72, 0.04)) @ Matrix.Rotation(math.pi / 2, 4, "X") @ Matrix.Rotation(0.4, 4, "Y"))
	for sy in (-0.42, 0.42):
		a = mbed @ Vector((-1.13, sy, 0.05))
		cyl(mb, a, (-1.85, sy * 0.85, 0.04), 0.04, 0.035, 6, "wood", cap1=True)
	return {"Body": mb}


BUILDERS = {"wall_dry": b_wall_dry, "wall_mortar": b_wall_mortar, "fence": b_fence, "hedge": b_hedge,
			"tree_oak": b_tree_oak, "tree_poplar": b_tree_poplar, "tree_pine": b_tree_pine, "rail": b_rail, "deck": b_deck,
			"rock": b_rock, "pole": b_pole, "crates": b_crates, "hay": b_hay, "drums": b_drums, "cart": b_cart}


# ---------------------------------------------------------------- scene, unwrap, export

def reset_scene():
	bpy.ops.wm.read_factory_settings(use_empty=True)


def layout_offsets(ids):
	"""Props side by side along X in the build scene (40 m+ apart so the bake's AO never sees a neighbour prop)."""
	off, x = {}, 0.0
	for pid in ids:
		w = PROPS[pid]["footprint_m"][0]
		x += w / 2
		off[pid] = (x, 0.0, 0.0)
		x += w / 2 + 40.0
	return off


CENTRED = ("crates", "hay", "drums", "cart")


def centre_xy(parts):
	"""Clutter: centre the XY bounds on the origin and keep everything on / above the ground."""
	vs = [p for mb in parts.values() for p in mb.v]
	cx = (max(p[0] for p in vs) + min(p[0] for p in vs)) / 2
	cy = (max(p[1] for p in vs) + min(p[1] for p in vs)) / 2
	for mb in parts.values():
		mb.v = [nl.r6((p[0] - cx, p[1] - cy, max(0.0, p[2]))) for p in mb.v]


def build_all(ids, offsets=None):
	"""Build the props into the current scene. Returns {pid: {"root": empty, "objects": {node: object}, "mb": {...}}}."""
	col = bpy.context.scene.collection
	out = {}
	for pid in ids:
		sp = PROPS[pid]
		fn = BUILDERS[sp["type"]]
		parts = fn(sp, pid) if sp["type"] == "rock" else fn(sp)
		if sp["type"] in CENTRED:
			centre_xy(parts)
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
	bpy.ops.object.mode_set(mode="OBJECT") if bpy.context.object and bpy.context.object.mode != "OBJECT" else None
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
			uv = o.data.uv_layers.active.data
			for d in uv:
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
	# texel density report
	size = SPEC["atlas"]["size"]
	for pid in sorted(built):
		a3 = auv = 0.0
		for o in built[pid]["objects"].values():
			me = o.data
			uv = me.uv_layers.active.data
			for p in me.polygons:
				a3 += p.area
				pts = [uv[li].uv for li in p.loop_indices]
				s = 0.0
				for i in range(len(pts)):
					x0, y0 = pts[i]; x1, y1 = pts[(i + 1) % len(pts)]
					s += x0 * y1 - x1 * y0
				auv += abs(s) / 2
		print("UV %-18s area %7.1f m2  uv %.4f  density %5.1f px/m" % (pid, a3, auv, math.sqrt(auv / max(a3, 1e-9)) * size))


def export_materials():
	mats = {}
	for name, col in (("world_nature", (0.32, 0.30, 0.26, 1)), ("world_nature_canopy", (0.2, 0.24, 0.13, 1))):
		m = bpy.data.materials.new(name)
		m.use_nodes = True
		bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
		bsdf.inputs["Base Color"].default_value = col
		bsdf.inputs["Roughness"].default_value = 0.9
		mats[name] = m
	return mats


def tris(ob):
	return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def bounds(ob):
	vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
	return [min(v[i] for v in vs) for i in range(3)], [max(v[i] for v in vs) for i in range(3)]


def contract_check(pid, info):
	sp = PROPS[pid]
	fx, fy = sp["footprint_m"]
	H = sp["height_m"]
	tol = 0.02
	ok = True
	lo = [1e9] * 3; hi = [-1e9] * 3
	for node, ob in info["objects"].items():
		a, b = bounds(ob)
		a = [a[i] - info["root"].location[i] for i in range(3)]; b = [b[i] - info["root"].location[i] for i in range(3)]
		lo = [min(lo[i], a[i]) for i in range(3)]; hi = [max(hi[i], b[i]) for i in range(3)]
		if node == "Canopy":
			r = max(math.hypot(v.co.x, v.co.y) for v in ob.data.vertices)
			ok_r = r <= sp["canopy_radius_m"] + tol
			ok &= ok_r
			print("CHECK %s canopy radius %.3f <= %.2f %s" % (pid, r, sp["canopy_radius_m"], "ok" if ok_r else "FAIL"))
			continue
		inside = abs(a[0]) <= fx / 2 + tol and b[0] <= fx / 2 + tol and abs(a[1]) <= fy / 2 + tol and b[1] <= fy / 2 + tol
		ok &= inside
	zmin_ok = lo[2] >= -tol - sp.get("below_ground_m", 0.0)
	ok &= zmin_ok and hi[2] <= H + tol
	t = sum(tris(o) for o in info["objects"].values())
	print("CHECK %-18s box x %.3f..%.3f y %.3f..%.3f z %.3f..%.3f | footprint %s h %.2f | tris %d (%s) %s" % (
		pid, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], sp["footprint_m"], H, t,
		" ".join("%s=%d" % (n, tris(o)) for n, o in sorted(info["objects"].items())), "ok" if ok else "FAIL"))
	return ok, t


def export(built, out_dir):
	mats = export_materials()
	os.makedirs(out_dir, exist_ok=True)
	props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
	for pid in sorted(built):
		info = built[pid]
		sp = PROPS[pid]
		root = info["root"]
		loc = tuple(root.location)
		root.location = (0, 0, 0)
		total = 0
		for node, ob in info["objects"].items():
			me = ob.data
			canopy = node == "Canopy"
			me.materials.clear()
			me.materials.append(mats["world_nature_canopy" if canopy else "world_nature"])
			for p in me.polygons:
				p.material_index = 0
			ob.name = node
			total += tris(ob)
		root["prop_id"] = pid
		root["fit"] = sp["fit"]
		root["footprint_m"] = [float(v) for v in sp["footprint_m"]]
		root["height_m"] = float(sp["height_m"])
		root["blocks"] = sp["blocks"]
		root["tris"] = total
		root["part"] = "nature"
		if sp["fit"] == "tile":
			root["segment_m"] = float(sp["segment_m"])
		if "canopy_radius_m" in sp:
			root["canopy_radius_m"] = float(sp["canopy_radius_m"])
		if "below_ground_m" in sp:
			root["below_ground_m"] = float(sp["below_ground_m"])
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


def parse_args():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--out", default=str(REPO / "assets/models/world"))
	p.add_argument("--only", default="")
	p.add_argument("--blend", default="")
	return p.parse_args(argv)


def ids_all():
	return list(PROPS.keys())


def main():
	a = parse_args()
	reset_scene()
	ids = ids_all()
	built = build_all(ids, layout_offsets(ids))
	unwrap(built)
	bad = 0
	for pid in ids:
		ok, _ = contract_check(pid, built[pid])
		bad += not ok
	if a.blend:
		bpy.ops.wm.save_as_mainfile(filepath=a.blend)
	only = [s for s in a.only.split(",") if s] or ids
	export({k: v for k, v in built.items() if k in only}, a.out if os.path.isabs(a.out) else str(REPO / a.out))
	print("BUILD done, %d contract failures" % bad)
	if bad:
		sys.exit(1)


if __name__ == "__main__":
	main()
