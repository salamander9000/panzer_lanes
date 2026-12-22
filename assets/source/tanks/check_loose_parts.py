"""Loose-parts check: does every piece of a finished glb hang on to something?

    blender -b --factory-startup -P assets/source/tanks/check_loose_parts.py -- <id> [<id> ...]
        [--glb PATH] [--variants PATH] [--tolerance M] [--allow FILE] [--json OUT]
    blender -b --factory-startup -P assets/source/tanks/check_loose_parts.py -- --self-test

check_attached.py measures the spec's `obox` / `box` parts only; this one reads the mesh, so round, lofted and script-made
parts are covered too (smoke dischargers, basket loads, travel lock cradles, exhausts).

How: every mesh is cut into ISLANDS (triangles connected over welded vertices). Two islands are in contact when their
surfaces cross or come within --tolerance (exact mesh distance: vertex-face both ways and edge-edge, so a face lying on a
face counts wherever its vertices are). Islands are grouped by contact inside one CONTEXT; the group with the largest
surface is the body, every other group is HANGING (FAIL) and is reported with its node, position (Blender frame, m),
size, island count and the air to the nearest surface of the body.

Contexts (only what moves together can hold each other): Hull + TrackL/R + WheelsL/R; Turret; Gun. So the turret on the
hull and the gun in the turret are no faults, and a hull part held only by the gun barrel is one. In <id>_variants.glb every
Gun_* and Turret_* is judged alone, a Hull_* with the base running gear, any other part (a kit) with its `attach` context
(only the kit's own islands are reported).

END warnings (never fail): a long thin island (>= ROD_LENGTH, slenderness >= ROD_SLENDER) with exactly one end in contact
with anything of its context. Gun barrels, antennas, exhaust tips, MG barrels and jib arms end in air legitimately; a
travel lock, a strut or a handrail does not.

GEAR (note, never fails): a hanging group made ONLY of TrackL/R and WheelsL/R islands that lies inside its side's track
box (+ GEAR_MARGIN_M). The shared builder models the running gear without axles or swing arms and builds the track from
separate shoe pieces, so it hangs on every tank by construction and moves as one unit. Anything of another node, or gear
that sticks out of the track box, is judged like any other part; a part held only by the running gear is reported as
itself ("holds n running gear islands"). The END check skips the running gear for the same reason.

TRACK (FAIL): inside each TrackL / TrackR every cleat, end connector and guide horn must sit on its belt. The BELT is the
long islands (a ribbon, >= BELT_SHARE of the track's length); without one, the separate shoes in a row (wide islands of at
least half the biggest wide area), whose joints are never judged. Belt islands that do not overlap across the track are
SEPARATE BELTS (twin tracks); each other island belongs to the nearest one and every belt is reported on its own. A part is
held when it touches its belt, or a held part that is not a COPY of itself (same triangle count and dimensions): a connector
may sit on its shoe, a horn on its cleat, but a connector that only touches its neighbour's connector hangs. "air" is the gap to the nearest part that may hold it,
"from the belt" the gap to the belt itself. "Touches" is
any point within the tolerance: a cleat seated at one edge and lifted at the other passes. A track node without a belt fails.

RIM (warning, never fail): a round part (RIM_SIZE..RIM_MAX across) standing on its flat lower rim (>= RIM_POINTS rim
vertices) with part of the rim seated and >= RIM_SHARE of it more than RIM_AIR_M above a surface at most RIM_REACH below:
a cupola ring lifted on one side. A rim over an edge with nothing below it is not counted. Known false alarms: a part
tipped to follow a sloped plate (rays go straight down), a large bevel on the lower edge, a collar round a tube.

GEAR FINDINGS (FAIL): inside that box only round pieces on an axle line (wheels, hubs, rollers, sprocket rings: round seen
from the side, >= ROUND_MIN across) may stand free. A free group of WheelsL/R islands without a single round one (arm, bogie
pad, bracket, bump stop) is listed with its position and the gap to the nearest other part. A group with a round member or
with track islands is left to GEAR / TRACK, so a pad that touches its wheel or arm-and-wheel passes.

BURIED (note, never fail): a group whose vertices all lie inside a closed island of the body: nobody can see it.

Exceptions: --allow FILE, a JSON list of {"id", "node", "at": [x, y, z], "radius" (default 0.05), "reason"}; a hanging
group whose centre is within radius of `at` on that node is ALLOWED and printed with its reason. No reason, no exception.
Kinds of findings that are not faults are listed in design/process/MODEL_GUIDE.md 1.10.

NEAR (FAIL): the 6 mm tolerance only SCREENS. Every group, gear piece and track part whose only contact is a gap between
NEAR_MIN_M (0.3 mm) and the tolerance is listed with that gap; no floating geometry is exempt because it is small. --screen
lists them without failing (old art, not being rebuilt).

MARK (counted, never fails): a surface mark, i.e. a single island at most MARK_THICK_M (2 mm) thick along its own thinnest
axis (no visible thickness: painted-on opening fields, port discs, hole and bolt marks, vent slots) standing at most
MARK_GAP_M (2 mm) off its plate. A stud or bolt head with a visible height is not a mark: it is NEAR.

Tolerance 6 mm: check_attached.py's FAIL_MM, so both checks call the same gap a fault. It is a convention, not a natural
break in the data: the T5 models have real gaps on both sides of it (3.9 and 5.7 mm pass, 6-7 mm fail).

Exit code: 0 clean; 1 a hanging group, gear piece, track part or (without --screen) NEAR item that is not allowed;
2 missing or unusable input.
"""
import argparse
import json
import math
import os
import sys
import tempfile
import traceback

import numpy as np

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import check_bake_uv  # noqa: E402  (pose_parts: the variant placement of the bake)

TOLERANCE_M = 0.006
WELD_M = 1e-5
ROD_LENGTH = 0.15      # a rod is at least this long (m) ...
ROD_SLENDER = 4.0      # ... this many times longer than it is wide ...
ROD_WIDTH = 0.15       # ... and no wider than this (m)
ROD_END_SHARE = 0.15   # the end zone: this share of the length at each end
ROD_SAMPLE_M = 0.005
GEAR = ("TrackL", "TrackR", "WheelsL", "WheelsR")
GEAR_MARGIN_M = 0.05
NEAR_MIN_M = 0.0003    # a smaller gap is a contact; up to the tolerance it is NEAR
MARK_GAP_M = 0.002     # a surface mark stands at most this far off its plate ...
MARK_THICK_M = 0.002   # ... and is no thicker than this
ROUND_MIN = 0.10       # a wheel / hub / roller is at least this wide, seen from the side ...
ROUND_ASPECT = 0.85    # ... as high as long ...
ROUND_SECTORS = 8      # ... with outer corners in at least this many of 12 directions (a box has 4)
TRACKS = ("TrackL", "TrackR")
BELT_SHARE = 0.5
WIDE_SHARE = 0.6
COPY_M = 0.003         # two track parts with dimensions this close (and as many triangles) are copies
RIM_POINTS = 12        # vertices on the outer lower rim ...
RIM_SIZE = 0.15        # ... of a part at least this wide both ways, roughly round ...
RIM_MAX = 1.3          # ... and no wider than a cupola or hatch ring
RIM_REACH = 0.12       # a surface this far under a rim vertex is what it should sit on
RIM_SEATED = 0.15      # at least this share of the rim touches
RIM_AIR_M = 0.01
RIM_SHARE = 0.2        # air under at least this share of the rim (the T28 cupola foot with 3-11 cm on its outer arc: 4 of 18)
RIM_TILT = 0.15        # the rim may be tipped by about this slope
CHASSIS = ("Hull", "TrackL", "TrackR", "WheelsL", "WheelsR")


class InputError(Exception):
	"""A missing or unusable input (exit 2)."""


# ------------------------------------------------------------------------------------------------ islands

class Island:
	def __init__(self, node, V, T):
		self.node = node
		self.V = V
		self.T = T
		self.lo = V.min(axis=0)
		self.hi = V.max(axis=0)
		self.bvh = BVHTree.FromPolygons([tuple(v) for v in V], [tuple(int(i) for i in t) for t in T])
		tv = V[T]
		self.area = float(0.5 * np.linalg.norm(np.cross(tv[:, 1] - tv[:, 0], tv[:, 2] - tv[:, 0]), axis=1).sum())
		edges = np.sort(np.concatenate((T[:, (0, 1)], T[:, (1, 2)], T[:, (2, 0)])), axis=1)
		uniq, counts = np.unique(edges, axis=0, return_counts=True)
		self.E = V[uniq]                       # [n, 2, 3]
		self.closed = bool((counts == 2).all())


def islands_of(ob):
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	bm.transform(ob.matrix_world)
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD_M)
	bmesh.ops.triangulate(bm, faces=bm.faces)
	bm.verts.ensure_lookup_table()
	bm.verts.index_update()
	seen, out = set(), []
	for start in bm.verts:
		if start.index in seen:
			continue
		seen.add(start.index)
		stack, verts = [start], []
		while stack:
			v = stack.pop()
			verts.append(v)
			for e in v.link_edges:
				w = e.other_vert(v)
				if w.index not in seen:
					seen.add(w.index)
					stack.append(w)
		faces = {f for v in verts for f in v.link_faces}
		if not faces:
			continue
		index = {v.index: i for i, v in enumerate(verts)}
		V = np.array([v.co for v in verts], dtype=np.float64)
		T = np.array(sorted([index[v.index] for v in f.verts] for f in faces), dtype=np.int64)
		out.append(Island(ob.name, V, T))
	bm.free()
	return out


# ------------------------------------------------------------------------------------------------ distances

def segments_distance(a, b):
	"""Smallest distance between any segment of [a] [n,2,3] and any of [b] [m,2,3]."""
	best = np.inf
	step = max(1, 200000 // max(len(b), 1))
	for i in range(0, len(a), step):
		p, q = a[i:i + step, None, :, :], b[None, :, :, :]
		d1, d2 = p[..., 1, :] - p[..., 0, :], q[..., 1, :] - q[..., 0, :]
		r = p[..., 0, :] - q[..., 0, :]
		aa = np.maximum((d1 * d1).sum(-1), 1e-18)
		ee = np.maximum((d2 * d2).sum(-1), 1e-18)
		bb, c, f = (d1 * d2).sum(-1), (d1 * r).sum(-1), (d2 * r).sum(-1)
		den = aa * ee - bb * bb
		s = np.where(den > 1e-12 * aa * ee, np.clip((bb * f - c * ee) / np.where(den == 0.0, 1.0, den), 0.0, 1.0), 0.0)
		t = (bb * s + f) / ee
		s = np.where(t < 0.0, np.clip(-c / aa, 0.0, 1.0), np.where(t > 1.0, np.clip((bb - c) / aa, 0.0, 1.0), s))
		t = np.clip(t, 0.0, 1.0)
		diff = r + d1 * s[..., None] - d2 * t[..., None]
		best = min(best, float(np.sqrt((diff * diff).sum(-1).min())))
	return best


def box_gap(a, b):
	return float(np.linalg.norm(np.maximum(0.0, np.maximum(a.lo - b.hi, b.lo - a.hi))))


def mesh_distance(a, b, limit, enough=0.0):
	"""Distance of two islands when it is below [limit], else [limit]. Returns early at <= [enough]."""
	if box_gap(a, b) >= limit:
		return limit
	if a.bvh.overlap(b.bvh):
		return 0.0
	best = limit
	for x, y in ((a, b), (b, a)):
		near = x.V[((x.V >= y.lo - best) & (x.V <= y.hi + best)).all(axis=1)]
		for v in near:
			hit = y.bvh.find_nearest(Vector(v), best)
			if hit[0] is not None and hit[3] < best:
				best = hit[3]
				if best <= enough:
					return best
	ea = a.E[((a.E.max(axis=1) >= b.lo - best) & (a.E.min(axis=1) <= b.hi + best)).all(axis=1)]
	eb = b.E[((b.E.max(axis=1) >= a.lo - best) & (b.E.min(axis=1) <= a.hi + best)).all(axis=1)]
	if len(ea) and len(eb):
		best = min(best, segments_distance(ea, eb))
	return best


def group(islands, tolerance):
	"""Contact groups as lists of indices, the body (largest surface) first."""
	parent = list(range(len(islands)))

	def find(i):
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	lo = np.array([i.lo for i in islands])
	hi = np.array([i.hi for i in islands])
	for i in range(len(islands)):
		close = np.nonzero(((lo[:i] <= hi[i] + tolerance) & (hi[:i] >= lo[i] - tolerance)).all(axis=1))[0]
		for j in close:
			if find(i) != find(int(j)) and mesh_distance(islands[i], islands[int(j)], tolerance + 1e-6, tolerance) <= tolerance:
				parent[find(i)] = find(int(j))
	groups = {}
	for i in range(len(islands)):
		groups.setdefault(find(i), []).append(i)
	return sorted(groups.values(), key=lambda g: (-sum(islands[i].area for i in g), g[0]))


def air(part, body):
	"""Distance from the islands [part] to the nearest of [body]."""
	best = 50.0
	for a in part:
		for b in sorted(body, key=lambda b: box_gap(a, b)):
			if box_gap(a, b) >= best:
				break
			best = mesh_distance(a, b, best)
	return best


def inside(point, island):
	"""Ray parity: is [point] inside the closed [island]? Majority of three skew rays."""
	votes = 0
	for d in ((0.5773, 0.5774, 0.5772), (-0.7071, 0.0123, 0.7070), (0.0231, -0.9990, 0.0379)):
		d = Vector(d).normalized()
		origin, hits = Vector(point), 0
		while hits < 200:
			hit = island.bvh.ray_cast(origin, d)
			if hit[0] is None:
				break
			hits += 1
			origin = hit[0] + d * 1e-5
		votes += hits % 2
	return votes >= 2


def buried(part, body):
	return all(any(b.closed and ((v >= b.lo) & (v <= b.hi)).all() and inside(v, b) for b in body) for a in part for v in a.V)


# ------------------------------------------------------------------------------------------------ rods

def rod_frame(island):
	"""(axis, origin, lo, length, width) of a long thin island, else None."""
	centre = island.V.mean(axis=0)
	_, _, vt = np.linalg.svd(island.V - centre, full_matrices=False)
	proj = (island.V - centre) @ vt.T
	ext = np.ptp(proj, axis=0)
	length, width = float(ext[0]), float(ext[1:].max()) if len(ext) > 1 else 0.0
	if length < ROD_LENGTH or width > ROD_WIDTH or length < ROD_SLENDER * max(width, 1e-6):
		return None
	return vt[0], centre, float(proj[:, 0].min()), length, width


def surface_samples(island):
	tv = island.V[island.T]
	out = [island.V]
	for t in tv:
		n = max(1, int(math.ceil(max(np.linalg.norm(t[i] - t[i - 1]) for i in range(3)) / ROD_SAMPLE_M)))
		n = min(n, 200)
		i, j = np.meshgrid(np.arange(n + 1), np.arange(n + 1), indexing="ij")
		keep = i + j <= n
		u, v = i[keep] / n, j[keep] / n
		out.append(t[0] + np.outer(u, t[1] - t[0]) + np.outer(v, t[2] - t[0]))
	return np.concatenate(out)


def is_gear(part, boxes):
	"""[param part] is running gear only and lies inside a track box."""
	if not all(p.node in GEAR for p in part):
		return False
	return all(any(k.endswith(p.node[-1]) and (p.lo >= lo - GEAR_MARGIN_M).all() and (p.hi <= hi + GEAR_MARGIN_M).all()
		for k, (lo, hi) in boxes.items()) for p in part)


def is_round(island):
	"""A disc, ring or drum on an axle across the vehicle (X): circular in the Y-Z side view."""
	size = island.hi[1:] - island.lo[1:]
	if size.min() < ROUND_MIN or size.min() < ROUND_ASPECT * size.max():
		return False
	flat = island.V[:, 1:] - (island.lo[1:] + island.hi[1:]) / 2
	radius = np.linalg.norm(flat, axis=1)
	outer = flat[radius >= 0.9 * radius.max()]
	return len({int((math.atan2(z, y) + math.pi) / (2 * math.pi) * 12 + 0.5) % 12 for y, z in outer}) >= ROUND_SECTORS


def one_ended(islands, tolerance):
	"""Rods with exactly one end in contact: [{node, at (the free end), length, gap}]."""
	out = []
	for k, rod in enumerate(islands):
		frame = None if rod.node in GEAR else rod_frame(rod)
		if frame is None:
			continue
		axis, centre, lo, length, width = frame
		others = [o for i, o in enumerate(islands) if i != k]
		pts = surface_samples(rod)
		at = ((pts - centre) @ axis - lo) / length
		zone = max(ROD_END_SHARE, min(0.45, 0.03 / length))
		ends = []
		for sel in (at <= zone, at >= 1.0 - zone):
			sample = pts[sel]
			slo, shi = sample.min(axis=0), sample.max(axis=0)
			best = 2.0
			for o in sorted(others, key=lambda o: box_gap(rod, o)):
				if np.linalg.norm(np.maximum(0.0, np.maximum(slo - o.hi, o.lo - shi))) >= best:
					continue
				for p in sample:
					hit = o.bvh.find_nearest(Vector(p), best)
					if hit[0] is not None:
						best = min(best, hit[3])
				# the other island's corners against the rod: a support narrower than the sample spacing
				for v in o.V[((o.V >= slo - tolerance) & (o.V <= shi + tolerance)).all(axis=1)]:
					hit = rod.bvh.find_nearest(Vector(v), tolerance)
					if hit[0] is not None and sel[np.argmin(((pts - np.array(hit[0])) ** 2).sum(axis=1))]:
						best = min(best, hit[3])
				if best <= tolerance:
					break
			ends.append((best, sample.mean(axis=0)))
		held = [e[0] <= tolerance for e in ends]
		if held[0] != held[1]:
			gap, where = ends[1] if held[0] else ends[0]
			out.append({"node": rod.node, "at": [round(float(c), 3) for c in where], "length": round(length, 3), "gap": round(float(gap), 4)})
	return out


# ------------------------------------------------------------------------------------------------ tracks

def dimensions(island):
	"""Extents along the island's own axes, sorted: the same for a copy turned round the track."""
	_, _, vt = np.linalg.svd(island.V - island.V.mean(axis=0), full_matrices=False)
	return np.sort(np.ptp(island.V @ vt.T, axis=0))


def check_track(islands, tolerance):
	"""One track node -> [{"x", "parts", "hanging": [{at, size, air}]}], one per belt, inner belt first; [] without a belt."""
	lo = np.min([i.lo for i in islands], axis=0)
	hi = np.max([i.hi for i in islands], axis=0)
	width, length = hi[0] - lo[0], hi[1] - lo[1]
	belt = [i for i, p in enumerate(islands) if p.hi[1] - p.lo[1] >= BELT_SHARE * length]
	if not belt:
		wide = [i for i, p in enumerate(islands) if p.hi[0] - p.lo[0] >= WIDE_SHARE * width]
		biggest = max((islands[i].area for i in wide), default=0.0)
		belt = [i for i in wide if islands[i].area >= 0.5 * biggest]
	if not belt:
		return []
	spans = []   # [x lo, x hi, belt islands]: overlapping belt islands are one belt
	for i in sorted(belt, key=lambda i: islands[i].lo[0]):
		if spans and islands[i].lo[0] < spans[-1][1]:
			spans[-1][1] = max(spans[-1][1], islands[i].hi[0])
			spans[-1][2].append(i)
		else:
			spans.append([islands[i].lo[0], islands[i].hi[0], [i]])
	members = [[] for _ in spans]
	for i, p in enumerate(islands):
		if i not in belt:
			x = (p.lo[0] + p.hi[0]) / 2
			members[min(range(len(spans)), key=lambda k: max(spans[k][0] - x, x - spans[k][1], 0.0))].append(i)
	dims = [dimensions(p) for p in islands]

	def copies(i, j):
		return len(islands[i].T) == len(islands[j].T) and np.abs(dims[i] - dims[j]).max() <= COPY_M
	out = []
	for (x0, x1, core), mine in zip(spans, members):
		held = set(core)
		new = list(core)
		while new:
			front = []
			for i in mine:
				if i not in held and any((j in core or not copies(i, j)) and box_gap(islands[i], islands[j]) <= tolerance
						and mesh_distance(islands[i], islands[j], tolerance + 1e-6, tolerance) <= tolerance for j in new):
					front.append(i)
			held.update(front)
			new = front
		hanging = [{"i": i, "at": [round(float(c), 3) for c in (islands[i].lo + islands[i].hi) / 2], "size": [round(float(c), 3) for c in islands[i].hi - islands[i].lo],
			"air": round(air([islands[i]], [islands[j] for j in sorted(held) if j in core or not copies(i, j)]), 4),
			"belt_air": round(air([islands[i]], [islands[j] for j in core]), 4)}
			for i in mine if i not in held]
		hanging.sort(key=lambda h: (-h["air"], h["at"]))
		out.append({"x": [round(float(x0), 3), round(float(x1), 3)], "parts": len(mine), "hanging": hanging, "core": sorted(core),
			"held": sorted(held)})
	return sorted(out, key=lambda b: abs(b["x"][0] + b["x"][1]))


# ------------------------------------------------------------------------------------------------ partly seated rims

def rim_of(island):
	"""The outer lower rim of a round part standing on it, as vertices [n,3], else None: the lowest outer vertex in every
	direction from the axis, as long as it is within RIM_TILT of the lowest one (so a ring lifted on one side still counts)."""
	size = island.hi[:2] - island.lo[:2]
	if len(island.V) < RIM_POINTS or size.min() < RIM_SIZE or size.min() < 0.7 * size.max() or size.max() > RIM_MAX:
		return None
	flat = island.V[:, :2] - (island.lo[:2] + island.hi[:2]) / 2
	radius = np.linalg.norm(flat, axis=1)
	angle = np.round(np.degrees(np.arctan2(flat[:, 1], flat[:, 0])) / 3.0).astype(int) % 120
	lowest = {}
	for i in np.nonzero(radius >= 0.85 * radius.max())[0]:
		if angle[i] not in lowest or island.V[i, 2] < island.V[lowest[angle[i]], 2]:
			lowest[angle[i]] = i
	rim = island.V[[lowest[k] for k in sorted(lowest)]]
	rim = rim[rim[:, 2] <= island.lo[2] + 0.005 + RIM_TILT * float(size.max())]
	return rim if len(rim) >= RIM_POINTS else None


def air_under(point, island, others):
	"""Air below the rim vertex [param point]; 0 when it touches, is sunk into or pierces another island, None when nothing
	lies within RIM_REACH under it."""
	p = Vector(point)
	below = None
	for o in others:
		if o.bvh.find_nearest(p, RIM_AIR_M)[0] is not None:
			return 0.0
		if (p.x < o.lo[0]) or (p.x > o.hi[0]) or (p.y < o.lo[1]) or (p.y > o.hi[1]):
			continue
		up = o.bvh.ray_cast(p, Vector((0.0, 0.0, 1.0)), float(island.hi[2] - p.z) + RIM_AIR_M)
		if up[0] is not None or (o.closed and inside(point, o)):
			return 0.0
		down = o.bvh.ray_cast(p, Vector((0.0, 0.0, -1.0)), RIM_REACH if below is None else below)
		if down[0] is not None:
			below = down[3]
	return below


def rims(islands):
	out = []
	for k, part in enumerate(islands):
		if part.node in GEAR:
			continue
		rim = rim_of(part)
		if rim is None:
			continue
		others = [o for i, o in enumerate(islands) if i != k and box_gap(part, o) < 0.5]
		gaps = [air_under(v, part, others) for v in rim]
		lifted = [g for g in gaps if g is not None and g > RIM_AIR_M]
		share = len(lifted) / len(gaps)
		if share >= RIM_SHARE and sum(1 for g in gaps if g == 0.0) >= RIM_SEATED * len(gaps):
			out.append({"node": part.node, "at": [round(float(c), 3) for c in (part.lo + part.hi) / 2], "share": round(share, 2),
				"size": [round(float(c), 3) for c in part.hi - part.lo], "air": round(float(max(lifted)), 4)})
	return out


# ------------------------------------------------------------------------------------------------ near contacts

def near_groups(islands, boxes, failed, reported):
	"""Groups that only come loose when contact means NEAR_MIN_M: [{node, at, size, islands, gap, thick, wide}]."""
	out = []
	groups = group(islands, NEAR_MIN_M)
	for g in groups[1:]:
		part = [islands[i] for i in g]
		if failed.issuperset(g) or not reported.intersection(p.node for p in part):
			continue
		if is_gear(part, boxes) and (any(p.node.startswith("Track") for p in part) or any(is_round(p) for p in part)):
			continue
		if buried(part, [islands[i] for i in groups[0]]):
			continue
		own = [p for p in part if p.node not in GEAR] or part
		lo = np.min([p.lo for p in own], axis=0)
		hi = np.max([p.hi for p in own], axis=0)
		dims = [dimensions(p) for p in own]
		out.append({"node": "+".join(sorted({p.node for p in own})), "at": [round(float(c), 3) for c in (lo + hi) / 2],
			"size": [round(float(c), 3) for c in hi - lo], "islands": len(own), "gap": round(air(part, [p for i, p in enumerate(islands) if i not in g]), 5),
			"thick": round(float(max(d[0] for d in dims)), 4), "wide": round(float(max(d[-1] for d in dims)), 4)})
	return out


def is_mark(entry):
	"""A surface mark: a thin plate or stud lying just off its plate (see the module doc)."""
	if entry["gap"] > MARK_GAP_M or entry["islands"] != 1:
		return False
	return entry["thick"] <= MARK_THICK_M


def near_track(node, islands, tight, normal):
	"""Track parts held at the tolerance but not at NEAR_MIN_M, with the gap to the nearest part that holds them at the tolerance."""
	known = {h["i"] for b in normal for h in b["hanging"]}
	dims = [dimensions(p) for p in islands]
	out = []
	for t, n in zip(tight, normal):
		for h in t["hanging"]:
			i = h["i"]
			if i in known:
				continue
			holders = [islands[j] for j in n["held"] if j != i and (j in n["core"] or len(islands[i].T) != len(islands[j].T)
				or np.abs(dims[i] - dims[j]).max() > COPY_M)]
			out.append({"file": "base", "node": node, "at": h["at"], "size": h["size"], "islands": 1, "gap": round(air([islands[i]], holders), 5)})
	return out


# ------------------------------------------------------------------------------------------------ one glb set

def import_glb(path):
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path, merge_vertices=True)
	return sorted([o for o in bpy.data.objects if o not in before], key=lambda o: o.name)


def contexts(base, variants):
	"""[(label, [mesh objects that hold each other], set of node names whose findings are reported)]."""
	nodes = {o.name: o for o in base if o.type == "MESH"}
	chassis = [nodes[n] for n in CHASSIS if n in nodes]
	out = []
	rest = [o for n, o in nodes.items() if n not in CHASSIS]
	if chassis:
		out.append(("base", chassis, {o.name for o in chassis}))
	for o in rest:
		out.append(("base", [o], {o.name}))
	for o in variants:
		if o.type != "MESH":
			continue
		if o.name.startswith(("Gun_", "Turret_")):
			out.append(("variants", [o], {o.name}))
		elif o.name.startswith("Hull_"):
			out.append(("variants", [o] + [c for c in chassis if c.name != "Hull"], {o.name}))
		else:
			attach = str(o.get("attach", "Hull"))
			held = chassis if attach == "Hull" else [nodes[attach]] if attach in nodes else []
			out.append(("variants", held + [o], {o.name}))
	return out


def check(glb, variants, tolerance=TOLERANCE_M):
	"""-> {"hanging", "buried", "gear", "ends", "rims", "tracks", "islands"}; raises InputError."""
	for p in (glb, variants):
		if p and not os.path.isfile(p):
			raise InputError("no such glb: %s" % p)
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	base = import_glb(glb)
	extra = import_glb(variants) if variants else []
	bpy.context.view_layer.update()
	check_bake_uv.pose_parts(base, extra)
	cache = {}
	report = {"glb": glb, "variants": variants, "tolerance": tolerance, "hanging": [], "buried": [], "gear": [], "gear_parts": [], "near": [], "marks": [], "ends": [], "rims": [], "tracks": {}, "islands": 0}
	sets = contexts(base, extra)
	if not sets:
		raise InputError("%s: no mesh nodes" % glb)
	boxes = {}
	for o in base:
		if o.type == "MESH" and o.name.startswith("Track"):
			c = np.array([o.matrix_world @ v.co for v in o.data.vertices])
			boxes[o.name] = (c.min(axis=0), c.max(axis=0))
	for o in base:
		if o.type == "MESH" and o.name in TRACKS:
			cache[o] = islands_of(o)
			report["islands"] += len(cache[o])
			if cache[o]:
				report["tracks"][o.name] = check_track(cache[o], tolerance)
				if tolerance > NEAR_MIN_M:
					report["near"] += near_track(o.name, cache[o], check_track(cache[o], NEAR_MIN_M), report["tracks"][o.name])
			else:
				report["tracks"][o.name] = []
	seen = set()
	rim_seen = set()
	for label, obs, reported in sets:
		isl = []
		for o in obs:
			if o not in cache:
				cache[o] = islands_of(o)
				report["islands"] += len(cache[o])
			isl += cache[o]
		if not isl:
			continue
		groups = group(isl, tolerance)
		body = [isl[i] for i in groups[0]]
		for g in groups[1:]:
			part = [isl[i] for i in g]
			names = sorted({p.node for p in part})
			if not reported.intersection(names):
				continue
			# a part held only by the running gear: the finding is the part, not the whole gear it drags along
			own = [p for p in part if p.node not in GEAR] or part
			lo = np.min([p.lo for p in own], axis=0)
			hi = np.max([p.hi for p in own], axis=0)
			entry = {"file": label, "node": "+".join(sorted({p.node for p in own})), "at": [round(float(c), 3) for c in (lo + hi) / 2],
				"size": [round(float(c), 3) for c in hi - lo], "islands": len(own), "air": round(air(part, body), 4)}
			if len(own) != len(part):
				entry["with_gear"] = len(part) - len(own)
			kind = "gear" if is_gear(part, boxes) else "buried" if buried(part, body) else "hanging"
			# a variants Hull_* is a copy of the base hull: the same finding is one finding
			twin = next((e for e in report[kind] if label == "variants" and e["file"] == "base" and e["at"] == entry["at"]
				and e["size"] == entry["size"]), None)
			if twin:
				twin.setdefault("also", []).append(entry["node"])
			else:
				report[kind].append(entry)
				if kind == "gear" and all(p.node.startswith("Wheels") for p in part) and not any(is_round(p) for p in part):
					rest = [p for i, p in enumerate(isl) if i not in g]
					report["gear_parts"].append(dict(entry, air=round(air(part, rest), 4)))
		if tolerance > NEAR_MIN_M:
			failed = set()   # islands of this context that already are a finding at [tolerance]
			for g in groups[1:]:
				part = [isl[i] for i in g]
				if not is_gear(part, boxes) and not buried(part, body):
					failed.update(g)
				elif all(p.node.startswith("Wheels") for p in part) and not any(is_round(p) for p in part):
					failed.update(g)
			for e in near_groups(isl, boxes, failed, reported):
				kind = "marks" if is_mark(e) else "near"
				twin = next((x for x in report[kind] if x["at"] == e["at"] and x["size"] == e["size"]), None)
				if twin is None:
					report[kind].append(dict(e, file=label))
		for e in one_ended(isl, tolerance):
			if e["node"] in reported:
				key = tuple(e["at"])
				if key not in seen:
					seen.add(key)
					report["ends"].append(dict(e, file=label))
		for e in rims(isl):
			if e["node"] in reported and tuple(e["at"]) not in rim_seen:
				rim_seen.add(tuple(e["at"]))
				report["rims"].append(dict(e, file=label))
	for k in ("hanging", "buried", "gear", "gear_parts", "near", "marks", "ends", "rims"):
		report[k].sort(key=lambda e: (e["file"], e["node"], e["at"]))
	return report


# ------------------------------------------------------------------------------------------------ exceptions, output

def load_allow(path):
	if not path:
		return []
	try:
		rows = json.load(open(path))
		for r in rows:
			if not (str(r.get("reason", "")).strip() and r.get("id") and r.get("node") and len(r.get("at", [])) == 3):
				raise InputError("%s: every entry needs id, node, at [x,y,z] and a reason: %s" % (path, r))
	except (OSError, ValueError, AttributeError, TypeError) as e:
		raise InputError("%s: %s" % (path, e))
	return rows


def apply_allow(tank, report, rows, screen=False):
	found = [(h["node"], h) for h in report["hanging"] + report["gear_parts"] + ([] if screen else report["near"])]
	found += [(node, h) for node, belts in report["tracks"].items() for b in belts for h in b["hanging"]]
	for node, h in found + ([(h["node"], h) for h in report["near"]] if screen else []):
		for r in rows:
			if r["id"] == tank and r["node"] == node and math.dist(r["at"], h["at"]) <= float(r.get("radius", 0.05)):
				h["allowed"] = r["reason"]
				r["used"] = True
	no_belt = not all(report["tracks"].values())   # a track node without a belt was not checked: --allow cannot excuse it
	return 1 if no_belt or any("allowed" not in h for _, h in found) else 0


def show(tank, report, screen=False):
	def where(e):
		return "%-8s %-20s at %6.2f %6.2f %6.2f" % (e["file"], e["node"], *e["at"])
	for h in report["hanging"]:
		print("LOOSE %-18s %-5s %s size %.2f %.2f %.2f islands %2d air %5.1f cm%s%s%s" % (tank, "ALLOW" if "allowed" in h else "FAIL", where(h),
			*h["size"], h["islands"], h["air"] * 100, "  holds %d running gear islands" % h["with_gear"] if "with_gear" in h else "",
			"  also " + ",".join(h["also"]) if "also" in h else "",
			"  (%s)" % h["allowed"] if "allowed" in h else ""))
	for h in report["buried"]:
		print("LOOSE %-18s BURIED %s size %.2f %.2f %.2f islands %2d" % (tank, where(h), *h["size"], h["islands"]))
	if report["gear"]:
		print("LOOSE %-18s GEAR   %d running gear group(s) inside the track box, largest air %.1f cm" % (tank, len(report["gear"]),
			max(g["air"] for g in report["gear"]) * 100))
	bad_track = 0
	for node, belts in sorted(report["tracks"].items()):
		if not belts:
			bad_track += 1
			print("LOOSE %-18s TRACK  %-6s FAIL no belt found" % (tank, node))
		for k, b in enumerate(belts):
			loose = [h for h in b["hanging"] if "allowed" not in h]
			bad_track += len(loose)
			print("LOOSE %-18s TRACK  %-6s belt %d/%d x %.2f..%.2f: %3d parts, %3d hanging%s%s" % (tank, node, k + 1, len(belts), *b["x"],
				b["parts"], len(loose), ", largest air %.1f cm at %.2f %.2f %.2f size %.2f %.2f %.2f, farthest from the belt %.1f cm" % (loose[0]["air"] * 100, *loose[0]["at"],
				*loose[0]["size"], max(h["belt_air"] for h in loose) * 100) if loose else "", ", %d allowed" % (len(b["hanging"]) - len(loose)) if len(loose) != len(b["hanging"]) else ""))
	for h in report["gear_parts"]:
		print("LOOSE %-18s GEAR   %-5s %s size %.2f %.2f %.2f islands %2d gap %5.1f cm%s" % (tank, "ALLOW" if "allowed" in h else "FAIL", where(h),
			*h["size"], h["islands"], h["air"] * 100, "  (%s)" % h["allowed"] if "allowed" in h else ""))
	for h in report["near"]:
		print("LOOSE %-18s NEAR   %-5s %s size %.2f %.2f %.2f islands %2d gap %5.1f mm%s" % (tank, "ALLOW" if "allowed" in h else "",
			where(h), *h["size"], h["islands"], h["gap"] * 1000, "  (%s)" % h["allowed"] if "allowed" in h else ""))
	if report["marks"]:
		print("LOOSE %-18s MARK   %d surface mark(s) %.1f..%.1f mm off their plate" % (tank, len(report["marks"]),
			min(m["gap"] for m in report["marks"]) * 1000, max(m["gap"] for m in report["marks"]) * 1000))
	for e in report["rims"]:
		print("LOOSE %-18s RIM    %s size %.2f %.2f %.2f: %d %% of the lower rim has air, up to %.1f cm" % (tank, where(e), *e["size"],
			round(e["share"] * 100), e["air"] * 100))
	for e in report["ends"]:
		print("LOOSE %-18s END   %s length %.2f free end %5.1f cm from anything" % (tank, where(e), e["length"], e["gap"] * 100))
	bad = sum(1 for h in report["hanging"] if "allowed" not in h)
	bad_gear = sum(1 for h in report["gear_parts"] if "allowed" not in h)
	bad_near = 0 if screen else sum(1 for h in report["near"] if "allowed" not in h)
	print("LOOSE %-18s %s: %d islands, %d hanging group(s), %d hanging track part(s), %d loose gear piece(s), %d RIM, %d END, %d buried, %d NEAR, %d MARK (tolerance %.1f mm%s)" % (tank,
		"FAIL" if bad or bad_track or bad_gear or bad_near else "OK", report["islands"], bad, bad_track, bad_gear, len(report["rims"]), len(report["ends"]),
		len(report["buried"]), len(report["near"]), len(report["marks"]), report["tolerance"] * 1000, ", screening" if screen else ""))


# ------------------------------------------------------------------------------------------------ self-test

def _obj(name, parts):
	"""A mesh object of several pieces: each ("box", centre, size) or ("cyl", centre, radius, length, axis) or ("loft", centre, r, length)."""
	bm = bmesh.new()
	for p in parts:
		if p[0] == "box":
			m = Matrix.Translation(p[1]) @ Matrix.Diagonal((*p[2], 1.0))
			bmesh.ops.create_cube(bm, size=1.0, matrix=m)
		elif p[0] == "rbox":   # box tipped by an angle about X
			bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(p[1]) @ Matrix.Rotation(p[3], 4, "X") @ Matrix.Diagonal((*p[2], 1.0)))
		elif p[0] == "belt":   # a track ribbon round (y = +-1, z = 0): inner radius 0.30, 4 cm thick, p[1] wide
			rings = []
			for end, start in ((1.0, 0.0), (-1.0, math.pi)):
				for k in range(25):
					a = start + math.pi * k / 24
					rings.append([bm.verts.new((x + (p[2] if len(p) > 2 else 0.0), end + r * math.sin(a), r * math.cos(a))) for x, r in
						((-p[1] / 2, 0.34), (p[1] / 2, 0.34), (p[1] / 2, 0.30), (-p[1] / 2, 0.30))])
			for i, ring in enumerate(rings):
				other = rings[(i + 1) % len(rings)]
				for k in range(4):
					bm.faces.new((ring[k], other[k], other[(k + 1) % 4], ring[(k + 1) % 4]))
		elif p[0] == "tipped":   # an open ring, radius p[2], 8 cm high, standing on z = 0 at its -Y edge, tipped by p[3]
			low = [bm.verts.new((p[2] * math.cos(a * math.pi / 12), p[2] * math.sin(a * math.pi / 12), 0.0)) for a in range(24)]
			high = [bm.verts.new((v.co.x, v.co.y, 0.08)) for v in low]
			for i in range(24):
				bm.faces.new((low[i - 1], low[i], high[i], high[i - 1]))
			tip = Matrix.Translation((0.0, -p[2], 0.0)) @ Matrix.Rotation(p[3], 4, "X") @ Matrix.Translation((0.0, p[2], 0.0))
			bmesh.ops.transform(bm, matrix=tip, verts=low + high)
		elif p[0] == "quad":   # a flat square mark of half width p[2], no thickness
			c, h = Vector(p[1]), p[2]
			bm.faces.new([bm.verts.new(c + Vector((x * h, y * h, 0.0))) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
		elif p[0] == "cyl":
			rot = {"x": Matrix.Rotation(math.pi / 2, 4, "Y"), "y": Matrix.Rotation(math.pi / 2, 4, "X"), "z": Matrix.Identity(4)}[p[4]]
			bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=p[2], radius2=p[2], depth=p[3], matrix=Matrix.Translation(p[1]) @ rot)
		else:   # lofted round part: rings of different radius along z
			c, r, length = Vector(p[1]), p[2], p[3]
			rings = []
			for k, scale in enumerate((0.6, 1.0, 0.8, 0.4)):
				z = -length / 2 + length * k / 3
				rings.append([bm.verts.new(c + Vector((r * scale * math.cos(a * math.pi / 8), r * scale * math.sin(a * math.pi / 8), z))) for a in range(16)])
			for lower, upper in zip(rings, rings[1:]):
				for i in range(16):
					bm.faces.new((lower[i], lower[i - 1], upper[i - 1], upper[i]))
			bm.faces.new(rings[0])
			bm.faces.new(list(reversed(rings[-1])))
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	return ob


PLATE = ("box", (0.0, 0.0, -0.1), (4.0, 4.0, 0.2))   # its top face is z = 0


def _on_curve(angle, lift, width=0.36, x=0.0, size=0.02):
	"""A cleat on the belt fixture's front curve, [angle] from the top, its foot [lift] above the outer face."""
	r = 0.34 + size / 2 + lift
	return ("rbox", (x, 1.0 + r * math.sin(angle), r * math.cos(angle)), (width, 0.05, size), -angle)


def _track_fixtures(t):
	belt = ("belt", 0.4)
	cleat = ("box", (0.0, 0.3, 0.35), (0.36, 0.05, 0.02))
	shoes = []
	for k in range(6):   # separate shoes 2 cm apart, each with a cleat and a connector at its end
		y = 0.17 * k
		shoes += [("box", (0.0, y, 0.0), (0.4, 0.15, 0.04)), ("box", (0.0, y, 0.03), (0.36, 0.04, 0.02)),
			("box", (0.22, y, 0.0), (0.04, 0.06, 0.03))]

	def track(*parts):
		return {"TrackL": list(parts)}
	return {
		"cleats_seated": (track(belt, cleat, _on_curve(0.9, 0.0), _on_curve(2.0, 0.0)), 0, 0, t, 0),
		"cleat_off_curve": (track(belt, cleat, _on_curve(0.9, 0.03)), 0, 0, t, 1),
		"separate_shoes": (track(*shoes), 0, 0, t, 0),
		"shoe_cleat_off": (track(*shoes, ("box", (0.0, 0.34, 0.08), (0.36, 0.04, 0.02))), 0, 0, t, 1),
		# the first connector sits on the belt's side; its copy on the next link only touches it
		"connector_chain": (track(belt, ("box", (0.22, 0.0, 0.32), (0.04, 0.1, 0.03)), ("box", (0.255, 0.1, 0.32), (0.04, 0.1, 0.03))),
			0, 0, t, 1),
		"horn_on_cleat": (track(belt, cleat, ("box", (0.0, 0.3, 0.385), (0.05, 0.04, 0.05))), 0, 0, t, 0),
		# twin belts side by side (inner at +x), one cleat off on the inner one
		"double_belt": (track(("belt", 0.4, -0.3), ("belt", 0.4, 0.3), ("box", (-0.3, 0.3, 0.35), (0.36, 0.05, 0.02)),
			("box", (0.3, 0.3, 0.35), (0.36, 0.05, 0.02)), ("box", (0.3, -0.3, 0.38), (0.36, 0.05, 0.02)),
			("box", (-0.3, -0.3, 0.35), (0.36, 0.05, 0.02))), 0, 0, t, 1),
	}


def _fixtures():
	"""name -> (nodes {name: parts}, hanging groups wanted, END warnings wanted, tolerance[, hanging track parts, RIM wanted])."""
	def on(*parts):
		return {"Hull": [PLATE, *parts]}
	legs = [("box", (-0.2, 0.0, 0.2), (0.05, 0.05, 0.4)), ("box", (0.2, 0.0, 0.2), (0.05, 0.05, 0.4))]
	t = TOLERANCE_M

	def ring(z_tilt):   # a cupola ring on the plate, tipped about X round its low edge
		return ("tipped", (0.0, 0.0, 0.0), 0.3, z_tilt)
	return {
		**_track_fixtures(t),
		"ring_flat": (on(ring(0.0)), 0, 0, t, 0, 0),
		"ring_one_side": (on(ring(math.radians(5.0))), 0, 0, t, 0, 1),
		"box_on_plate": (on(("box", (0.0, 0.0, 0.1), (0.2, 0.2, 0.2))), 0, 0, t),
		"box_2cm_above": (on(("box", (0.0, 0.0, 0.12), (0.2, 0.2, 0.2))), 1, 0, t),
		"cylinder_on": (on(("cyl", (0.0, 0.0, 0.05), 0.1, 0.1, "z")), 0, 0, t),
		"cylinder_off": (on(("cyl", (0.0, 0.0, 0.07), 0.1, 0.1, "z")), 1, 0, t),
		"loft_on": (on(("loft", (0.0, 0.0, 0.1), 0.1, 0.2)), 0, 0, t),
		"loft_off": (on(("loft", (0.0, 0.0, 0.13), 0.1, 0.2)), 1, 0, t),
		"tied_load_hanging": (on(("box", (-0.2, 0.0, 0.2), (0.2, 0.2, 0.2)), ("box", (0.2, 0.0, 0.2), (0.2, 0.2, 0.2)),
			("box", (0.0, 0.0, 0.31), (0.5, 0.03, 0.02))), 1, 0, t),
		# the two bare legs are posts with a free top: END twice
		"cradle_4cm_air": (on(*legs, ("box", (0.0, 0.0, 0.3), (0.27, 0.05, 0.05))), 1, 2, t),
		# two bars crossing flat on flat: no vertex of either within 40 cm of the other's surface
		"face_on_face": ({"Hull": [("box", (0.0, 0.0, 0.0), (2.0, 0.1, 0.1)), ("box", (0.0, 0.0, 0.1), (0.1, 1.0, 0.1))]}, 0, 0, t),
		"crossing_4mm": ({"Hull": [("box", (0.0, 0.0, 0.0), (2.0, 0.1, 0.1)), ("box", (0.0, 0.0, 0.104), (0.1, 1.0, 0.1))]}, 0, 0, t),
		"only_on_gun": ({"Hull": [PLATE, ("box", (0.0, 1.0, 0.5), (0.3, 0.3, 0.1))], "Gun": [("cyl", (0.0, 1.0, 0.4), 0.05, 2.0, "y")]}, 1, 0, t),
		"strut_one_end": (on(("cyl", (0.0, 0.0, 0.2), 0.015, 0.4, "z"), ("cyl", (0.2, 0.0, 0.4), 0.015, 0.385, "x")), 0, 1, t),
		"strut_both_ends": (on(*legs, ("box", (0.0, 0.0, 0.38), (0.36, 0.03, 0.03))), 0, 0, t),
		# a wheel inside the track box hangs by construction; the same wheel outside it, or a hull part inside it, is a finding
		"gear_in_track": ({"Hull": [PLATE], "TrackL": [("box", (1.0, 0.0, 0.3), (0.3, 2.0, 0.05)), ("box", (1.0, 0.0, 0.8), (0.3, 2.0, 0.05))],
			"WheelsL": [("cyl", (1.0, 0.0, 0.55), 0.15, 0.2, "x")]}, 0, 0, t),
		"gear_outside": ({"Hull": [PLATE], "TrackL": [("box", (1.0, 0.0, 0.03), (0.3, 2.0, 0.06))],
			"WheelsL": [("cyl", (1.6, 0.0, 0.55), 0.15, 0.2, "x")]}, 1, 0, t),
		"hull_in_track": ({"Hull": [PLATE, ("box", (1.0, 0.0, 0.55), (0.1, 0.1, 0.1))], "TrackL": [("box", (1.0, 0.0, 0.03), (0.3, 2.0, 0.06)),
			("box", (1.0, 0.0, 0.8), (0.3, 2.0, 0.05))]}, 1, 0, t),
		# inside the track box a wheel stands free; a bogie pad must touch something (the arm it sits on touches the wheel)
		**{name: ({"Hull": [PLATE], "TrackL": [("box", (1.0, 0.0, 0.03), (0.3, 3.0, 0.06)), ("box", (1.0, 0.0, 1.2), (0.3, 3.0, 0.05))],
			"WheelsL": [("cyl", (1.0, 0.0, 0.5), 0.25, 0.2, "x"), *parts]}, 0, 0, t, 0, 0, found) for name, parts, found in (
			("free_wheel", [], 0),
			("pad_on_arm", [("box", (1.0, 0.4, 0.5), (0.1, 0.32, 0.06)), ("box", (1.0, 0.6, 0.5), (0.1, 0.1, 0.1))], 0),
			("pad_off", [("box", (1.0, 0.25 + 0.035 + 0.05, 0.5), (0.1, 0.1, 0.1))], 1))},
		"gap_under_tol": (on(("box", (0.0, 0.0, 0.1 + TOLERANCE_M - 0.0005), (0.2, 0.2, 0.2))), 0, 0, t),
		"pad_near": (on(("box", (0.0, 0.0, 0.0113), (0.2, 0.2, 0.02))), 0, 0, t),   # 1.3 mm over the plate
		"pad_sunk": (on(("box", (0.0, 0.0, 0.009), (0.2, 0.2, 0.02))), 0, 0, t),
		"mark_plate": (on(("quad", (0.0, 0.0, 0.0015), 0.05)), 0, 0, t),
		"gap_over_tol": (on(("box", (0.0, 0.0, 0.1 + TOLERANCE_M + 0.0005), (0.2, 0.2, 0.2))), 1, 0, t),
	}


NEAR_WANT = {"pad_near": (1, 0), "mark_plate": (0, 1), "gap_under_tol": (1, 0), "crossing_4mm": (1, 0)}


def self_test():
	ok = True

	def say(name, passed, detail):
		print("SELFTEST %-18s %s  %s" % (name, "PASS" if passed else "FAIL", detail))
		return passed
	with tempfile.TemporaryDirectory() as folder:
		for name, (nodes, hanging, ends, tolerance, *rest) in _fixtures().items():
			for ob in list(bpy.data.objects):
				bpy.data.objects.remove(ob)
			for node, parts in nodes.items():
				_obj(node, parts)
			path = os.path.join(folder, name + ".glb")
			bpy.ops.export_scene.gltf(filepath=path, export_format="GLB")
			r = check(path, None, tolerance)
			track, rim, gear = (rest + [0, 0, 0])[:3]
			loose = [h for belts in r["tracks"].values() for b in belts for h in b["hanging"]]
			got = (len(r["hanging"]), len(r["ends"]), len(loose), len(r["rims"]))
			detail = "hanging %d END %d track %d RIM %d (want %d %d %d %d)" % (*got, hanging, ends, track, rim)
			if r["hanging"] or loose:
				detail += "  air %.1f cm" % ((r["hanging"] or loose)[0]["air"] * 100)
			if r["rims"]:
				detail += "  rim %d %% up to %.1f cm" % (r["rims"][0]["share"] * 100, r["rims"][0]["air"] * 100)
			passed = got == (hanging, ends, track, rim) and len(r["gear_parts"]) == gear
			if r["gear_parts"] or gear:
				detail += "  gear %d (want %d)%s" % (len(r["gear_parts"]), gear, " gap %.1f cm" % (r["gear_parts"][0]["air"] * 100) if r["gear_parts"] else "")
			if name == "double_belt":   # the finding must name the belt it is on
				named = [(k, len(b["hanging"]), b["x"]) for k, b in enumerate(r["tracks"]["TrackL"])]
				passed = passed and [n for _, n, _ in named] == [0, 1] and named[1][2][0] > 0.0
				detail += "  per belt %s" % named
			want = NEAR_WANT.get(name, (0, 0))
			passed = passed and (len(r["near"]), len(r["marks"])) == want
			if r["near"] or r["marks"] or want != (0, 0):
				detail += "  NEAR %d MARK %d (want %d %d)%s" % (len(r["near"]), len(r["marks"]), *want,
					" gap %.1f mm" % (r["near"][0]["gap"] * 1000) if r["near"] else "")
			if name == "pad_near":
				passed = passed and apply_allow("t", r, []) == 1 and apply_allow("t", r, [], True) == 0 and apply_allow("t", r,
					[{"id": "t", "node": "Hull", "at": r["near"][0]["at"], "reason": "test"}]) == 0
			ok = say(name, passed, detail) and ok
			if name == "box_2cm_above":
				allow = [{"id": "t", "node": "Hull", "at": r["hanging"][0]["at"], "reason": "test"}]
				ok = say("allowed", apply_allow("t", r, allow) == 0 and apply_allow("u", check(path, None, tolerance), allow) == 1,
					"exit 0 for its own id only") and ok
				ok = say("air_measured", abs(r["hanging"][0]["air"] - 0.02) < 0.0005, "%.4f m" % r["hanging"][0]["air"]) and ok
		# a track node in which no belt is found (two small pieces far apart on the plate): it fails, also with --screen
		for ob in list(bpy.data.objects):
			bpy.data.objects.remove(ob)
		_obj("Hull", [PLATE])
		_obj("TrackL", [("box", (x, x, 0.01), (0.02, 0.02, 0.02)) for x in (-0.3, 0.3)])
		path = os.path.join(folder, "no_belt.glb")
		bpy.ops.export_scene.gltf(filepath=path, export_format="GLB")
		r = check(path, None)
		codes = (apply_allow("t", r, []), apply_allow("t", r, [], True))
		ok = say("track_no_belt", r["tracks"]["TrackL"] == [] and codes == (1, 1), "belts %d, exit %d, --screen %d" % (len(r["tracks"]["TrackL"]), *codes)) and ok
		try:
			check(os.path.join(folder, "gone.glb"), None)
			ok = say("missing_glb", False, "no error")
		except InputError as e:
			ok = say("missing_glb", True, "InputError") and ok
	print("SELFTEST", "OK" if ok else "FAILED")
	return 0 if ok else 1


def main():
	p = argparse.ArgumentParser(prog="check_loose_parts.py", description="hanging pieces in a tank's glbs")
	p.add_argument("ids", nargs="*")
	p.add_argument("--glb", help="instead of assets/models/tanks/<id>.glb (one id only)")
	p.add_argument("--variants", help="default <id>_variants.glb next to the glb, when it exists")
	p.add_argument("--tolerance", type=float, default=TOLERANCE_M, help="metres (default %(default)s)")
	p.add_argument("--allow", help="JSON list of exceptions with reasons")
	p.add_argument("--screen", action="store_true", help="old art: NEAR is listed but does not fail")
	p.add_argument("--json", help="write the reports here")
	p.add_argument("--self-test", action="store_true")
	a = p.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
	if a.self_test:
		return self_test()
	if not a.ids or ((a.glb or a.variants) and len(a.ids) > 1):
		p.error("give tank ids (one with --glb / --variants)")
	reports, code = {}, 0
	try:
		rows = load_allow(a.allow)
		for tank in a.ids:
			glb = a.glb or os.path.join(REPO, "assets", "models", "tanks", tank + ".glb")
			variants = a.variants
			if not variants:
				beside = os.path.join(os.path.dirname(os.path.abspath(glb)), tank + "_variants.glb")
				variants = beside if os.path.isfile(beside) else None
			report = check(glb, variants, a.tolerance)
			code = max(code, apply_allow(tank, report, rows, a.screen))
			show(tank, report, a.screen)
			reports[tank] = report
		for r in rows:
			if r["id"] in reports and not r.get("used"):
				print("LOOSE %-18s unused exception %s at %s" % (r["id"], r["node"], r["at"]))
	except InputError as e:
		print("check_loose_parts: %s" % e)
		return 2
	if a.json:
		with open(a.json, "w") as f:
			json.dump(reports, f, indent=1)
	return code


if __name__ == "__main__":
	try:
		code = main()
	except SystemExit as e:
		code = e.code
	except Exception:   # blender -P exits 0 on an uncaught error
		traceback.print_exc()
		code = 1
	sys.stdout.flush()
	sys.exit(code)
