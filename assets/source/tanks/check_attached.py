"""Attached-details check: do the detail parts of a tank sit on its armour, and do the markings lie on one flat plate?

    blender -b --factory-startup -P assets/source/tanks/check_attached.py -- pz4g [ids ...] | --all
        [--json out.json] [--verbose] [--hide-ok] [--focus [--top N]] [--focus-file f.txt] [--render DIR [--render-cap N]]
        [--turret-shots DIR] [--marking-shots DIR] [--render-skip ids] [--marking-list id:kind:idx,..] [--spec specs/x.json] [--glb x.glb]
        [--model-dir DIR] [--spec-dir DIR] [--self-test]

Rule (design/process/MODEL_GUIDE.md "Attached details"): doors, hatches, ports, visors, hinges and handles sit on or in
the armour along their whole outline; markings lie fully on one flat plate; a declared stand-off (Schuerzen, rails,
handles, guards) is allowed with a reason: spec part key `"standoff": "<why, and what holds it>"`. The builders ignore
unknown part keys, so the key never changes a glb.

What it does, per id (specs/<id>.json, assets/models/tanks/<id>.glb and <id>_variants.glb):
 1. Imports the glbs and works in the assembled frame (hull frame, rest pose): base nodes as imported; variants-glb
    nodes attached to the Turret (kits, guns) are shifted by that turret's ring centre.
 2. Expands the spec's `obox` / `box` parts (all copies from `repeat` and `mirror`, same maths as build_pz4g.build_part)
    and LOCATES each copy in its node mesh: the mesh triangles whose vertices all lie on the copy's surface (within
    ~1.5 mm, bevel allowed) must cover >= LOCATE_MIN of the copy's surface area. Spec coordinates are either hull-frame or
    turret-local (kits): the per-node offset that locates most parts is used. A part that cannot be located is
    reported NOT FOUND (dropped in a conversion, moved by a builder), never guessed.
 3. Armour for a part = the node's whole mesh (plus for a kit the base node it attaches to) minus the part itself and the smaller
    parts resting on it: EVERY other located part counts as armour, whatever its own verdict, so a fault is reported once,
    on the part that hovers. A triangle on the surface of several parts belongs to the one with the smallest surface. Each part
    is judged against a LOCAL BVH (triangles within 30 cm, own triangles absent), so a face exactly on a plate is an ordinary
    front-face hit. The CONTACT FACE is the best-supported of all six (share of samples within SUPPORT_MM of armour, weighted
    by area against half the biggest face; with nothing seated: smallest median gap among faces >= 25 % of the biggest).
 4. The contact face is sampled on a grid <= 1 cm (inset by max(2 mm, bevel)); each sample casts along the face's outward
    normal (into the armour), starting 0.1 mm behind the face. Every sample is CONTACT (gap <= 1 mm; embedded counts), RECEDE
    (armour behind it, gap > 1 mm: the hatch case) or OVERHANG (no armour within MAX_RAY, or a step down behind the plate's
    edge: the part sticks out past its support; <= LIP_MM past supported samples is a lip). Reported: max_recede_mm,
    recede_area_cm2, overhang_pct / overhang_area_cm2, the outline gap (largest recede on the perimeter, longest run above
    FAIL_MM) and the clearance (nearest distance from any face to any armour) with touch.
    Verdict: FREE = touches nothing and clearance > FAIL_MM (6 mm) all round; FAIL = recede > FAIL_MM over >= 2 cm2 or along an
    outline run >= 2 cm, or an overhang >= 25 % of the contact face that is more than a lip; WARN = anything smaller that
    shows (recede > WARN_MM (3 mm), any recede > FAIL_MM, any overhang, a lip); OK; STANDOFF (spec key `standoff`, or
    `held_by` when the part touches armour within 6 mm); NOT FOUND.
    Part class from the name: opening / stowage / fitting / standoff-like / other (--focus lists all but standoff-like + markings).
 5. Markings (spec paint.markings and the variants hulls / turrets / kits `.markings`): the footprint is sampled as the
    texture bake paints it (texture_bake.marking_sdf), rays from 5 cm outside along -normal into the node mesh. FAIL when
    samples miss, the hit normals differ > MARK_NORMAL_DEG, the depth spread > MARK_DEPTH_MM, or the bake would cut it
    (|depth| > 45 mm or normal off by more than the bake accepts). Unbaked glbs (pz4h): isolated rectangular decal quads
    standing > DECAL_MM off the plate FAIL.
 6. Baked glbs: LEFTOVER DECAL PLATES (MARK-PLATE): open islands of marking-swatch faces (palette UVs, TEXCOORD_1) that the bake did not
    strip, matched to the marking whose footprint holds them (else the nearest), standing > DECAL_MM off the surface behind them FAIL.
    --model-dir / --spec-dir check older glbs and specs.

Exit code: 1 = any FAIL / FREE part or failing marking or MARK-PLATE; 2 = only NOT FOUND (nothing failed); 0 = clean.
Everything is deterministic (no randomness, fixed sample grids, sorted output).
"""
import argparse
import json
import math
import os
import sys
import time
from collections import Counter, OrderedDict

import numpy as np

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)

# ---------------------------------------------------------------------------------------------- tolerances
# Calibrated on the fleet (run --all; see assets/source/tanks/README.md "check_attached"): bevel and faceting noise of
# parts that visibly sit on a plate stays below WARN_MM; a part that is plainly lifted off at one end reads far above.
WARN_MM = 3.0       # max recede above this: WARN
FAIL_MM = 6.0       # a recede above this counts towards FAIL (a hatch touching at one end must fail)
FREE_M = 0.10       # FREE: fewer than FREE_SHARE of the contact face samples have armour within this (free-floating)
FREE_SHARE = 0.25
CONTACT_MM = 1.0    # gap <= this is contact (faceting / bevel noise); above it with an armour hit = RECEDE
FAIL_AREA_CM2 = 2.0  # FAIL: recede > FAIL_MM over at least this area ...
FAIL_RUN_CM = 2.0    # ... or along the outline for at least this run (cm) ...
MAX_RAY = 0.25      # longest ray; a miss = no support (gap reads MAX_RAY)
LOCAL_REACH = MAX_RAY + 0.05  # triangles within this of the part's box form the part's local BVH (no own triangles: no start-on-surface ties)
SUPPORT_SCORE_MIN = 0.15  # below this no face is "seated": the contact face is then the one with the smallest median gap
LIP_MM = 15.0       # an overhang that reaches at most this far past supported samples is a lip (WARN, not FAIL)
CLIFF_SLOPE = 1.5   # neighbouring samples whose gaps differ by more than this x their spacing (and CLIFF_MIN_MM) are separated by a step (not a ramp)
CLIFF_MIN_MM = 20.0
SUPPORT_MM = 10.0   # a region of the contact face with a gap this small somewhere counts as supported (the plate it hovers over the edge of)
FAIL_OVERHANG_PCT = 25.0  # ... or an overhang (miss within MAX_RAY) of at least this share of the contact face
SPACING = 0.01      # fine grid spacing on the contact face (m)
MAX_FACE_SAMPLES = 6000  # a big plate is sampled coarser than SPACING so that the total stays bounded
CONTACT_MIN_AREA = 0.5   # contact face candidates: faces with at least this share of the biggest face's area
COARSE_N = 5        # coarse grid per face (contact face choice)
INSET_MIN = 0.002   # sample grid inset from the face outline (m); also the part's bevel
LOCATE_MIN = 0.60   # share of the copy's surface area that must be found in the mesh
LOCATE_TOL = 0.0015  # vertex distance to the box surface (m)
MARK_NORMAL_DEG = 5.0
MARK_DEPTH_MM = 3.0
MARK_MISS_FRAC = 0.005
MARK_OUTLIER_PCT = 0.5  # normals / depth statistics ignore this share of the most extreme samples at each end
DECAL_MM = 1.5
CHECKED_TYPES = ("obox", "box")
SEVERITY = {"NOT FOUND": 0, "FREE": 1, "FAIL": 2, "WARN": 3, "STANDOFF": 4, "OK": 5}

MODEL_DIR = os.path.join(REPO, "assets", "models", "tanks")
SPEC_DIR = os.path.join(HERE, "specs")


# ---------------------------------------------------------------------------------------------- mesh extraction

class NodeMesh:
	"""One imported mesh node in the assembled frame: vertices, triangles (+ extras)."""

	def __init__(self, name, V, T, extras, translation):
		self.name = name
		self.V = V
		self.T = T
		self.extras = extras
		self.translation = translation  # import-world origin of the node
		self.TV = V[T] if len(T) else np.zeros((0, 3, 3))
		e1, e2 = self.TV[:, 1] - self.TV[:, 0], self.TV[:, 2] - self.TV[:, 0]
		cr = np.cross(e1, e2)
		self.area = 0.5 * np.linalg.norm(cr, axis=1) if len(T) else np.zeros(0)
		self.offset = np.zeros(3)  # import world -> assembled frame (already applied to V)


def mesh_from_object(ob, offset=(0.0, 0.0, 0.0)):
	me = ob.data
	n = len(me.vertices)
	co = np.empty(n * 3, dtype=np.float64)
	me.vertices.foreach_get("co", co)
	co = co.reshape(-1, 3)
	m = np.array(ob.matrix_world, dtype=np.float64)
	V = co @ m[:3, :3].T + m[:3, 3] + np.asarray(offset)
	me.calc_loop_triangles()
	T = np.empty(len(me.loop_triangles) * 3, dtype=np.int64)
	me.loop_triangles.foreach_get("vertices", T)
	extras = {k: ob[k] for k in ob.keys() if isinstance(ob[k], (str, int, float))}
	cells = None
	if me.uv_layers:  # palette swatch cell index of each triangle (UVs collapsed to a swatch centre): the second UV set of a baked glb, else the only one
		uv = np.empty(len(me.loops) * 2, dtype=np.float64)
		me.uv_layers[1 if len(me.uv_layers) > 1 else 0].data.foreach_get("uv", uv)
		uv = uv.reshape(-1, 2)
		ll = np.empty(len(me.loop_triangles) * 3, dtype=np.int64)
		me.loop_triangles.foreach_get("loops", ll)
		m = uv[ll.reshape(-1, 3)].mean(axis=1)
		cells = (((1.0 - m[:, 1]) * 512).astype(int) // 16) * 32 + (m[:, 0] * 512).astype(int) // 16
	nm = NodeMesh(ob.name, V, T.reshape(-1, 3), extras, np.array(ob.matrix_world.translation, dtype=np.float64))
	nm.offset = np.asarray(offset, dtype=np.float64)
	nm.cells = cells
	return nm


def clear_scene():
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
		for it in list(coll):
			coll.remove(it)


def import_glb(path):
	"""-> OrderedDict name -> NodeMesh (import world frame), mesh objects only."""
	clear_scene()
	bpy.ops.import_scene.gltf(filepath=path)
	out = OrderedDict()
	for ob in sorted(bpy.data.objects, key=lambda o: o.name):
		if ob.type == "MESH":
			out[ob.name] = mesh_from_object(ob)
	clear_scene()
	return out


# ---------------------------------------------------------------------------------------------- spec parts

def expand_part(p, idx, occ_name):
	"""A spec obox / box part -> list of copies [{...}] with centre, rotation, half sizes (mirror / repeat applied)."""
	t = p["type"]
	if t == "box":
		lo, hi = Vector(p["min"]), Vector(p["max"])
		c = (lo + hi) / 2
		size = Vector([abs(v) for v in (hi - lo)])  # a spec may give min / max swapped on an axis: same box
		R = Matrix.Identity(3)
	else:
		c = Vector(p["c"])
		size = Vector([abs(v) for v in p["size"]])
		R = Euler([math.radians(a) for a in p.get("rot", (0, 0, 0))], "XYZ").to_matrix()
	copies = [(c.copy(), R.copy(), "")]
	rep = p.get("repeat")
	if rep:
		step = Vector(rep["step"])
		copies = [(c + step * i, R.copy(), "#r%d" % i if i else "") for i in range(rep["count"])]
	if p.get("mirror"):
		mx = p.get("mirror_x", 0.0)
		M = Matrix.Diagonal((-1.0, 1.0, 1.0))
		for cc, rr, tag in list(copies):
			cm = cc.copy()
			cm.x = 2 * mx - cm.x
			copies.append((cm, M @ rr @ M, tag + "#mirror"))
	base = p.get("name") or "part%d" % idx
	if occ_name:
		base += "~%d" % occ_name
	so = p.get("standoff")
	hb = p.get("held_by")
	return [{"name": base + tag, "type": t, "c": cc, "R": rr, "h": size / 2, "bevel": float(p.get("bevel", 0.0) or 0.0),
			 "bevel_segs": int(p.get("bevel_segs", 1) or 1), "paint": p.get("paint", "base"),
			 "standoff": so.strip() if isinstance(so, str) and so.strip() else None,
			 "held_by": hb.strip() if isinstance(hb, str) and hb.strip() else None} for cc, rr, tag in copies]


def expand_list(plist):
	"""-> (copies, unchecked Counter of spec part types that are out of scope)"""
	names = Counter(p.get("name") for p in plist if p.get("type") in CHECKED_TYPES and p.get("name"))
	seen = Counter()
	out, unchecked = [], Counter()
	for i, p in enumerate(plist):
		t = p.get("type", "?")
		if t not in CHECKED_TYPES:
			unchecked[t] += 1
			continue
		occ = 0
		if p.get("name") and names[p["name"]] > 1:
			seen[p["name"]] += 1
			occ = seen[p["name"]]
		out.extend(expand_part(p, i, occ))
	return out, unchecked


def gun_parts(g):
	return g.get("parts", []) if isinstance(g, dict) else []


def base_sources(spec):
	"""glb node name -> spec part list (base glb)."""
	src = {}
	for key, node in (("hull", "Hull"), ("turret", "Turret")):
		if isinstance(spec.get(key), list):
			src[node] = spec[key]
	g = spec.get("gun")
	if g is None and isinstance(spec.get("guns"), dict):
		g = spec["guns"].get(spec.get("base_gun", "base"))
	if isinstance(g, dict):
		src["Gun"] = gun_parts(g)
	return src


def variant_source(vs, spec, nm):
	"""Parts + markings of one variants-glb node: -> (parts list or None, markings dict)"""
	base = base_sources(spec)

	def pick(table, key, base_key):
		b = table.get(key)
		if b == "base":
			return base.get(base_key), {}
		if isinstance(b, dict):
			if "parts" in b:
				return b["parts"], b.get("markings", {})
			if "add" in b or "drop" in b:
				drop = set(b.get("drop", []))
				return [p for p in base.get(base_key, []) if p.get("name") not in drop] + b.get("add", []), b.get("markings", {})
		return None, {}
	if nm.startswith("Kit_"):
		k = vs.get("kits", {}).get(nm[4:])
		if isinstance(k, dict):
			return k.get("parts", []), k.get("markings", {})
	elif nm.startswith("Hull_"):
		return pick(vs.get("hulls", {}), nm[5:], "Hull")
	elif nm.startswith("Turret_"):
		return pick(vs.get("turrets", {}), nm[7:], "Turret")
	elif nm.startswith("Gun_"):
		mg = vs.get("mount_guns", {}).get(nm)
		if isinstance(mg, dict):
			return gun_parts(mg), {}
		g = vs.get("guns", {}).get(nm[4:])
		if g == "base":
			return base.get("Gun"), {}
		if isinstance(g, dict):
			return gun_parts(g), {}
	return None, {}


# ---------------------------------------------------------------------------------------------- locating

def locate(nm, part):
	"""Triangles of the node mesh that lie on the copy's surface -> (indices, area ratio)."""
	TV = nm.TV
	if not len(TV):
		return np.zeros(0, dtype=np.int64), 0.0
	R = np.array(part["R"], dtype=np.float64)
	c = np.array(part["c"], dtype=np.float64)
	h = np.array(part["h"], dtype=np.float64)
	q = (TV - c) @ R  # local coordinates, (T, 3 verts, 3)
	tol = LOCATE_TOL + (0.4 * part["bevel"] if part["bevel_segs"] > 1 else 0.0)
	inside = np.all(np.abs(q) <= h + LOCATE_TOL, axis=(1, 2))
	near = np.all((np.abs(q) - h).max(axis=2) >= -tol, axis=1)
	# the triangle must face outward from the box (a lid's underside and the top of the bin below it share a plane and a footprint)
	nrm = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
	outward = np.einsum("ij,ij->i", nrm, q.mean(axis=1)) > 0
	idx = np.nonzero(inside & near & outward)[0]
	exp = 8.0 * (h[0] * h[1] + h[1] * h[2] + h[0] * h[2])
	ratio = float(nm.area[idx].sum() / exp) if exp > 0 else 0.0
	part["inside_out"] = False
	if ratio < LOCATE_MIN:  # a box built with swapped min / max has inward-facing triangles: still found, and reported
		idx2 = np.nonzero(inside & near & ~outward)[0]
		r2 = float(nm.area[idx2].sum() / exp) if exp > 0 else 0.0
		if r2 >= LOCATE_MIN:
			part["inside_out"] = True
			return idx2, r2
	return idx, ratio


# ---------------------------------------------------------------------------------------------- armour + rays

class Armour:
	"""BVH over the node's triangles (minus `removed`) plus the target node's triangles."""

	def __init__(self, nodes, removed_first=None):
		Vs, Ts, off = [], [], 0
		for k, nm in enumerate(nodes):
			Vs.append(nm.V)
			Ts.append(nm.T + off)
			off += len(nm.V)
		self.V = np.concatenate(Vs) if Vs else np.zeros((0, 3))
		self.T = np.concatenate(Ts) if Ts else np.zeros((0, 3), dtype=np.int64)
		keep = np.ones(len(self.T), dtype=bool)
		if removed_first is not None and len(removed_first):
			keep[removed_first] = False
		self.gidx = np.nonzero(keep)[0]
		self.bvh = BVHTree.FromPolygons([tuple(v) for v in self.V], [tuple(t) for t in self.T[self.gidx]], all_triangles=True)
		TV = self.V[self.T] if len(self.T) else np.zeros((0, 3, 3))
		self.tmin, self.tmax = TV.min(axis=1), TV.max(axis=1)  # per-triangle bounds (local BVHs)


class LocalArmour:
	"""BVH of the triangles near one part, WITHOUT the part's own triangles (and without the parts that rest on it), so a face lying
	exactly on a plate is an ordinary front-face hit; `gidx` maps its triangle indices to the armour's."""

	def __init__(self, arm, part, skip, reach=LOCAL_REACH):
		M, _ = part_frame(part)
		h = part["h"]
		corners = np.array([list(M @ Vector((sx * h[0], sy * h[1], sz * h[2]))) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)])
		lo, hi = corners.min(axis=0) - reach, corners.max(axis=0) + reach
		mask = np.all(arm.tmax >= lo, axis=1) & np.all(arm.tmin <= hi, axis=1)
		if skip:
			mask[np.fromiter(skip, dtype=np.int64)] = False
		self.gidx = np.nonzero(mask)[0]
		self.bvh = None
		if len(self.gidx):
			uniq, inv = np.unique(arm.T[self.gidx], return_inverse=True)
			self.bvh = BVHTree.FromPolygons([tuple(v) for v in arm.V[uniq]], [tuple(t) for t in inv.reshape(-1, 3)], all_triangles=True)


def part_frame(part):
	M = Matrix.Translation(part["c"]) @ part["R"].to_4x4()
	return M, M.inverted()


# fixed "generic" directions for the inside test (no axis or 45 degree alignment, so rays do not graze coplanar faces)
GENERIC = [Vector(v).normalized() for v in ((0.3713, 0.5209, 0.7678), (-0.6107, 0.2193, -0.7603), (0.2845, -0.8561, 0.4347))]


def first_hit(arm, o, d, maxd, own):
	"""First armour hit along d, skipping the part's own triangles -> (distance, normal) or (None, None)."""
	t0 = 0.0
	for _ in range(8):
		loc, nrm, idx, dist = arm.bvh.ray_cast(o + d * t0, d, maxd - t0)
		if loc is None:
			return None, None
		if arm.gidx[idx] in own:
			t0 += dist + 1e-5
			continue
		return t0 + dist, nrm
	return None, None


def inside_armour(arm, p, own):
	"""Is point p inside armour? Majority of the first hits along three generic rays being back faces. Needed because
	the hulls are unions of closed solids: a ray leaving one solid through a face shared with the next one meets a
	coplanar pair (back + front face at the same distance) and the BVH may return the front face first."""
	votes = 0
	for g in GENERIC:
		dist, nrm = first_hit(arm, p, g, 30.0, own)
		if nrm is not None and nrm.dot(g) > 0:
			votes += 1
	return votes >= 2


BACKOFF = 1e-4  # rays start this far behind the face: a face lying exactly on the plate is then a normal front-face hit


def cast_gap(arm, origin, d, own):
	"""Gap along d from origin to the first armour hit, hits on the part's own surface skipped.
	-> distance (0 = embedded / flush, MAX_RAY = no support). Embedded = the first hit is a back face (also one farther
	than MAX_RAY: a part sunk into a thick solid) or, for a first hit farther than 1 mm, the start point is inside
	armour by the generic-ray vote. The ray starts BACKOFF behind the face so that a face exactly on a plate is hit as a
	front face and not skipped by the BVH's start-on-surface tolerance."""
	dist, nrm = first_hit(arm, origin - d * BACKOFF, d, 30.0, own)
	if dist is not None:
		dist -= BACKOFF
	if nrm is not None and nrm.dot(d) > 0:
		return 0.0
	if dist is not None and dist <= 0.001:
		return max(dist, 0.0)
	if inside_armour(arm, origin + d * 1e-4, own):
		return 0.0
	return MAX_RAY if dist is None or dist >= MAX_RAY else dist


def face_grid(part, a, s, spacing, coarse):
	"""Sample points of face (axis a, sign s) in the part's local frame -> (local coords (n,3), grid shape (nu, nw));
	index = i * nw + j, i along the lower tangent axis, j along the higher."""
	h = part["h"]
	ax = [i for i in range(3) if i != a]
	ins = max(INSET_MIN, part["bevel"])
	grids = []
	for i in ax:
		span = h[i] - min(ins, 0.4 * h[i])
		if coarse:
			n = COARSE_N
		else:
			n = max(5, int(math.ceil(2 * span / spacing)) + 1)
		grids.append(np.linspace(-span, span, n))
	if not coarse:
		cnt = len(grids[0]) * len(grids[1])
		if cnt > MAX_FACE_SAMPLES:
			k = math.sqrt(MAX_FACE_SAMPLES / cnt)
			grids = [np.linspace(g[0], g[-1], max(5, int(len(g) * k))) for g in grids]
	U, W = np.meshgrid(grids[0], grids[1], indexing="ij")
	loc = np.zeros((U.size, 3))
	loc[:, a] = s * h[a]
	loc[:, ax[0]] = U.ravel()
	loc[:, ax[1]] = W.ravel()
	return loc, U.shape


def face_dir(part, a, s):
	return (part["R"] @ Vector([1.0 if i == a else 0.0 for i in range(3)])) * s


def sample_face(arm, part, a, s, own, coarse, spacing=SPACING):
	loc, shape = face_grid(part, a, s, spacing, coarse)
	M, _ = part_frame(part)
	d = face_dir(part, a, s)
	gaps = np.empty(len(loc))
	for k in range(len(loc)):
		gaps[k] = cast_gap(arm, M @ Vector(loc[k]), d, own)
	return gaps, loc, shape


FACES = [(a, s) for a in range(3) for s in (-1, 1)]


def perimeter_order(shape):
	"""Indices of the outermost ring of an (a, b) grid, in walking order."""
	na, nb = shape
	ring = [(0, j) for j in range(nb)] + [(i, nb - 1) for i in range(1, na)] + [(na - 1, j) for j in range(nb - 2, -1, -1)] + \
		[(i, 0) for i in range(na - 2, 0, -1)]
	return np.array([i * nb + j for i, j in ring])


def drop_samples(g, near, loc, shape):
	"""Samples of regions that hover over a DROP: the contact face's samples are joined into regions across neighbours whose
	gaps differ by <= max(CLIFF_SLOPE x their spacing, CLIFF_MIN_MM) (a ramp, like a hatch over a receding shell); a region without a supported
	sample (gap <= SUPPORT_MM) that is separated by a step from a region with contact is the part sticking out over the edge of its support
	(a lid wider than its box: the rays fall to the deck 20 cm below) -> bool array, True = overhang over a drop."""
	nu, nw = shape
	G = g.reshape(shape)
	P = loc.reshape(nu, nw, 3)
	lab = -np.ones(shape, dtype=np.int64)
	steps_u = np.linalg.norm(P[1:] - P[:-1], axis=2)
	steps_w = np.linalg.norm(P[:, 1:] - P[:, :-1], axis=2)
	smooth_u = (np.abs(G[1:] - G[:-1]) <= CLIFF_SLOPE * steps_u) | (np.abs(G[1:] - G[:-1]) <= CLIFF_MIN_MM / 1000.0)
	smooth_w = (np.abs(G[:, 1:] - G[:, :-1]) <= CLIFF_SLOPE * steps_w) | (np.abs(G[:, 1:] - G[:, :-1]) <= CLIFF_MIN_MM / 1000.0)
	k = 0
	for i0 in range(nu):
		for j0 in range(nw):
			if lab[i0, j0] >= 0:
				continue
			lab[i0, j0] = k
			stack = [(i0, j0)]
			while stack:
				i, j = stack.pop()
				for ii, jj, ok in ((i + 1, j, i + 1 < nu and smooth_u[i, j] if i + 1 < nu else False),
								   (i - 1, j, i > 0 and smooth_u[i - 1, j]),
								   (i, j + 1, j + 1 < nw and smooth_w[i, j] if j + 1 < nw else False),
								   (i, j - 1, j > 0 and smooth_w[i, j - 1])):
					if ok and lab[ii, jj] < 0:
						lab[ii, jj] = k
						stack.append((ii, jj))
			k += 1
	N = (g <= SUPPORT_MM / 1000.0).reshape(shape)
	has_contact = np.zeros(k, dtype=bool)
	has_contact[np.unique(lab[N])] = True
	stepped = np.zeros(k, dtype=bool)  # region k touches a region with contact across a step
	for A, B, sm in ((lab[1:], lab[:-1], smooth_u), (lab[:, 1:], lab[:, :-1], smooth_w)):
		cut = ~sm & (A != B)
		for x, y in zip(A[cut], B[cut]):
			if has_contact[y]:
				stepped[x] = True
			if has_contact[x]:
				stepped[y] = True
	flag = ((~has_contact) & stepped)[lab]
	# the strip along the edge: a sample with a neighbour whose gap is much smaller (beyond a ramp) hangs over the edge, too
	lim_u, lim_w = np.maximum(CLIFF_SLOPE * steps_u, CLIFF_MIN_MM / 1000.0), np.maximum(CLIFF_SLOPE * steps_w, CLIFF_MIN_MM / 1000.0)
	hang = np.zeros(shape, dtype=bool)
	hang[1:] |= (G[1:] - G[:-1]) > lim_u
	hang[:-1] |= (G[:-1] - G[1:]) > lim_u
	hang[:, 1:] |= (G[:, 1:] - G[:, :-1]) > lim_w
	hang[:, :-1] |= (G[:, :-1] - G[:, 1:]) > lim_w
	return (flag | hang).ravel()


def cast_gap2(lc, arm, origin, d, skip):
	"""cast_gap through the part's local BVH (own triangles absent) -> (gap, triangle index in `arm` or -1). Falls back to the
	long own-skipping ray of cast_gap when nothing is near (a part sunk in a solid thicker than the local reach)."""
	if lc.bvh is not None:
		loc, nrm, idx, dist = lc.bvh.ray_cast(origin - d * BACKOFF, d, MAX_RAY + BACKOFF)
		if loc is not None:
			dist -= BACKOFF
			tri = int(lc.gidx[idx])
			if nrm.dot(d) > 0:
				return 0.0, tri
			if dist <= 0.001:
				return max(dist, 0.0), tri
			if inside_armour(arm, origin + d * 1e-4, skip):
				return 0.0, tri
			return dist, tri
	return cast_gap(arm, origin, d, skip), -1


def dilate8(m, k):
	for _ in range(k):
		n = m.copy()
		n[1:] |= m[:-1]
		n[:-1] |= m[1:]
		n[:, 1:] |= m[:, :-1]
		n[:, :-1] |= m[:, 1:]
		n[1:, 1:] |= m[:-1, :-1]
		n[:-1, :-1] |= m[1:, 1:]
		n[1:, :-1] |= m[:-1, 1:]
		n[:-1, 1:] |= m[1:, :-1]
		m = n
	return m


def judge(part, arm, own, spacing, excl=frozenset(), owner_of=None):
	"""-> result dict for one located copy.
	Armour = everything of the node (and of a kit's target) except the part itself and the parts resting on it (`excl`): every
	other located part counts, whatever its own verdict. The CONTACT FACE is the best-supported of all six: score = share of its
	coarse samples within SUPPORT_MM of armour x min(1, area / half the biggest face) (an edge face buried in a plate must not
	beat the face that lies on it); with no seated face (score < SUPPORT_SCORE_MIN) the face with the smallest median gap among
	those >= 25 % of the biggest. Its samples are CONTACT (gap <= CONTACT_MM), RECEDE (armour behind it, gap > CONTACT_MM) or
	OVERHANG (no armour within MAX_RAY, or a step down behind the plate's edge); an overhang that reaches at most LIP_MM past
	supported samples is a lip. CLEARANCE = the nearest distance from the part's surface (all six faces) to any armour; a part
	that touches nothing (no sample within CONTACT_MM, clearance > FAIL_MM) is FREE."""
	skip = set(own) | set(excl)
	lc = LocalArmour(arm, part, skip)
	M, _ = part_frame(part)
	h = part["h"]
	area = {a: 4 * h[(a + 1) % 3] * h[(a + 2) % 3] for a in range(3)}
	amax = max(area.values())
	faces, pts = {}, []
	for a, s in FACES:
		locs, _ = face_grid(part, a, s, spacing, True)
		d = face_dir(part, a, s)
		ps = [M @ Vector(p) for p in locs]
		pts.extend(ps)
		faces[(a, s)] = np.array([cast_gap2(lc, arm, p, d, skip)[0] for p in ps])
	score = lambda f: float((faces[f] <= SUPPORT_MM / 1000.0).mean()) * min(1.0, area[f[0]] / (0.5 * amax))
	best = sorted(FACES, key=lambda f: (-score(f), -area[f[0]], float(np.median(faces[f]))))[0]
	if score(best) < SUPPORT_SCORE_MIN:
		cands = [f for f in FACES if area[f[0]] >= 0.25 * amax]
		best = min(cands, key=lambda f: (float(np.median(faces[f])), float(faces[f].mean())))
	a, s = best
	touch = any(float(g.min()) <= CONTACT_MM / 1000.0 for g in faces.values())
	clear = 0.3
	if lc.bvh is not None:
		for p in pts:
			r = lc.bvh.find_nearest(p, clear)
			if r[0] is not None:
				clear = min(clear, r[3])
	touch = touch or clear <= CONTACT_MM / 1000.0
	loc, shape = face_grid(part, a, s, spacing, False)
	d = face_dir(part, a, s)
	cast = [cast_gap2(lc, arm, M @ Vector(p), d, skip) for p in loc]
	g = np.array([c[0] for c in cast])
	n = len(g)
	hit = g < MAX_RAY - 1e-9
	over = ~hit  # OVERHANG: no armour within MAX_RAY, or (below) a drop behind the plate's edge
	near = g <= CONTACT_MM / 1000.0
	if (hit & ~near).any() and (g <= SUPPORT_MM / 1000.0).any():
		over = over | drop_samples(g, near, loc, shape)
	rec = np.where(hit & ~near & ~over, g, 0.0) * 1000.0  # mm, 0 where contact / overhang
	cell = (4 * h[(a + 1) % 3] * h[(a + 2) % 3]) / n * 1e4  # cm2 per sample
	ring = perimeter_order(shape)
	rr = rec[ring]
	run = best_run = 0
	for v in np.concatenate([rr, rr]):  # twice: runs wrap around the ring's start
		run = run + 1 if v > FAIL_MM else 0
		best_run = max(best_run, min(run, len(rr)))
	step = float(np.linalg.norm(np.diff(loc[ring], axis=0), axis=1).mean()) if len(ring) > 1 else 0.0
	lip_only = False
	if over.any():
		sup = (g <= SUPPORT_MM / 1000.0) & ~over
		if sup.any():
			k = max(1, int(LIP_MM / 1000.0 / max(step, 1e-3) + 1e-9))
			lip_only = bool((~dilate8(sup.reshape(shape), k).ravel() & over).sum() == 0)
	rests = Counter()
	if owner_of is not None:
		for (gap, tri), gg in zip(cast, g):
			if tri >= 0 and gg <= SUPPORT_MM / 1000.0 and tri in owner_of:
				rests[owner_of[tri]] += 1.0 / n
	k = int(np.argmax(g))
	return {"face": "%s%s" % ("+" if s > 0 else "-", "xyz"[a]), "min_mm": float(g.min()) * 1000, "median_mm": float(np.median(g)) * 1000,
			"max_mm": float(g.max()) * 1000, "n": int(n),
			"max_recede_mm": float(rec.max()), "recede_area_cm2": float((rec > FAIL_MM).sum() * cell),
			"overhang_pct": float(over.mean() * 100), "overhang_area_cm2": float(over.sum() * cell), "lip_only": lip_only,
			"perim_recede_mm": float(rr.max()), "perim_run_cm": float(best_run * step * 100),
			"unsupported_pct": float((~hit).mean() * 100),
			"clearance_mm": float(clear * 1000), "touch": bool(touch), "free": bool((not touch) and clear > FAIL_MM / 1000.0), "via": "",
			"worst_local_mm": [round(float(x) * 1000, 1) for x in loc[k]], "worst_pos": [round(float(x), 3) for x in (M @ Vector(loc[k]))],
			"normal": [round(float(x), 4) for x in d], "rests_on": dict(rests)}


def judge_node(nodes, located, spacing=SPACING):
	"""Judge every located copy of one node. -> list of result dicts (None where not located), same order as `located`
	([(part, tri indices, ratio)]). Armour = the whole node (+ the attach target) minus the part and the parts that rest on it
	(a lid is no support for its box: pass 1 finds what rests on what, pass 2 judges again the parts that carry something)."""
	valid = [k for k in range(len(located)) if located[k][2] >= LOCATE_MIN]
	arm = Armour(nodes, None)
	results = [None] * len(located)
	# a triangle lying on the surface of several parts (a lid's underside is also on the box's top face) belongs to the part with
	# the smallest surface: it is that part's own face and must not be skipped as "own" when judging the bigger one
	surf = lambda p: 8.0 * (p["h"][0] * p["h"][1] + p["h"][1] * p["h"][2] + p["h"][0] * p["h"][2])
	claim = {}
	for k in valid:
		for i in located[k][1]:
			i = int(i)
			if i not in claim or surf(located[k][0]) < surf(located[claim[i]][0]):
				claim[i] = k
	own = {k: set(int(i) for i in located[k][1] if claim[int(i)] == k) for k in valid}
	for k in valid:
		results[k] = judge(located[k][0], arm, own[k], spacing, owner_of=claim)
	# Q rests on P when P carries a tenth of Q's supported samples and Q is the smaller part; P is then judged without Q (and what rests on Q)
	below = {k: [j for j, sh in results[k]["rests_on"].items() if j != k and sh >= 0.1 and surf(located[k][0]) < surf(located[j][0])] for k in valid}
	for k in valid:
		carried, todo = set(), [k]
		while todo:
			p_ = todo.pop()
			for q_ in valid:
				if p_ in below[q_] and q_ not in carried:
					carried.add(q_)
					todo.append(q_)
		if carried:
			excl = set().union(*[own[q_] for q_ in carried])
			results[k] = judge(located[k][0], arm, own[k], spacing, excl=excl, owner_of=claim)
	return results


def verdict_of(res, standoff):
	"""See the module docstring. FREE: touches nothing and the clearance is > FAIL_MM all round. FAIL: a recede > FAIL_MM over
	>= FAIL_AREA_CM2 or along a perimeter run >= FAIL_RUN_CM, or an overhang of >= FAIL_OVERHANG_PCT of the contact face that
	is more than a lip. WARN: anything smaller that is visible (recede > WARN_MM, any recede > FAIL_MM, any overhang, a lip)."""
	if standoff:
		return "STANDOFF"
	if res["free"]:
		return "FREE"
	if (res["max_recede_mm"] > FAIL_MM and (res["recede_area_cm2"] >= FAIL_AREA_CM2 or res["perim_run_cm"] >= FAIL_RUN_CM)) \
			or (res["overhang_pct"] >= FAIL_OVERHANG_PCT and not res.get("lip_only")):
		return "FAIL"
	if res["max_recede_mm"] > WARN_MM or res["overhang_pct"] > 0:
		return "WARN"
	return "OK"


# ---------------------------------------------------------------------------------------------- markings

def marking_footprint(m, spacing=0.01):
	"""Sample points (x along u, y along up) inside the marking's outline, as the bake paints it."""
	import texture_bake as tb
	ext = (m.get("size") or m.get("height", 0.2) * (len(m.get("text", "")) * 0.9 + 0.4)) * 0.75 + 0.06
	g = np.arange(-ext, ext + 1e-9, spacing)
	X, Y = np.meshgrid(g, g, indexing="ij")
	x, y = X.ravel().astype(np.float32), Y.ravel().astype(np.float32)
	d_fill, d_line = tb.marking_sdf(m, x, y)
	sel = np.minimum(d_fill, d_line) < 0
	return x[sel].astype(np.float64), y[sel].astype(np.float64)


def check_marking(m, arm, delta, owner=None):
	"""-> dict with the hit statistics of one marking on the node mesh. `owner` (triangle index -> located part name, optional)
	separates the plate the marking lies on from parts standing in front of it: the normal / depth statistics are taken over the
	plate hits only, the parts that cover the footprint are listed with their share in "covered_by"."""
	c = Vector(m["c"]) + Vector(delta)
	u, up = Vector(m["u"]).normalized(), Vector(m["up"]).normalized()
	n = u.cross(up).normalized()
	xs, ys = marking_footprint(m)
	hits, normals, depths, who = 0, [], [], []
	for x, y in zip(xs, ys):
		o = c + u * x + up * y + n * 0.05
		loc, nrm, idx, dist = arm.bvh.ray_cast(o, -n, 0.15)
		if loc is None or nrm.dot(n) <= 0:
			continue
		hits += 1
		normals.append(nrm.normalized())
		depths.append(0.05 - dist)  # surface offset along the marking normal (m); + = in front of the plane
		who.append((owner or {}).get(int(arm.gidx[idx])))
	tot = len(xs)
	if not hits:
		return {"samples": tot, "miss_pct": 100.0, "normal_deg": 0.0, "depth_mm": 0.0, "bake_cut_pct": 100.0, "hits": 0, "covered_by": {}}
	label = [w or "" for w in who]
	main = Counter(label).most_common(1)[0][0]  # the surface the marking lies on: the node's shell, or one part (a marking on an engine hatch)
	covered = Counter(w for w in label if w and w != main)
	plate = [i for i, w in enumerate(label) if w == main]
	nm_ = np.array([list(normals[i]) for i in plate])
	mean = nm_.mean(0)
	mean /= np.linalg.norm(mean)
	ang = np.degrees(np.arccos(np.clip(nm_ @ mean, -1, 1)))
	dep = np.array([depths[i] for i in plate])
	lo, hi = MARK_OUTLIER_PCT, 100.0 - MARK_OUTLIER_PCT  # the odd sample on a bevel or a hook's edge is not a fold
	nlim = 0.6 if m["kind"] == "star" else 0.93
	cut = (np.abs(np.array(depths)) >= 0.045) | (np.array([v.dot(n) for v in normals]) <= nlim)
	return {"samples": tot, "hits": hits, "miss_pct": 100.0 * (tot - hits) / tot, "normal_deg": float(np.percentile(ang, hi)),
			"depth_mm": float((np.percentile(dep, hi) - np.percentile(dep, lo)) * 1000), "on_part": main, "bake_cut_pct": 100.0 * (cut.sum() + tot - hits) / tot,
			"covered_by": {k: round(100.0 * v / tot, 1) for k, v in sorted(covered.items())}}


def marking_verdict(r):
	why = []
	if r["miss_pct"] > MARK_MISS_FRAC * 100:
		why.append("misses %.1f%%" % r["miss_pct"])
	if r["normal_deg"] > MARK_NORMAL_DEG:
		why.append("normals %.1f deg apart" % r["normal_deg"])
	if r["depth_mm"] > MARK_DEPTH_MM:
		why.append("depth spread %.1f mm" % r["depth_mm"])
	cov = {k: v for k, v in r.get("covered_by", {}).items() if v > MARK_MISS_FRAC * 100}
	if cov:
		why.append("part in front: " + ", ".join("%s %.1f%%" % kv for kv in cov.items()))
	if r["bake_cut_pct"] > 0.5 and not why:
		why.append("bake would cut %.1f%%" % r["bake_cut_pct"])
	return ("FAIL", "; ".join(why)) if why else ("OK", "")


def marking_list(mk, default_node):
	out = []
	for kind, key, dflt in (("cross", "crosses", "Hull"), ("number", "numbers", "Turret"), ("star", "stars", "Hull")):
		for i, m in enumerate(mk.get(key, [])):
			d = dict(m)
			d["kind"] = kind
			d["idx"] = i
			d["node_name"] = default_node or m.get("node", dflt)
			out.append(d)
	return out


def marking_cells():
	"""Palette cells of the marking paints (white, black, marking_red) and their worn-edge twins."""
	pj = load_json(os.path.join(HERE, "palette.json"))
	names = load_json(os.path.join(HERE, "bake", "defaults.json"))["paint"]["markings"]
	off = pj["edge_wear"]["swatch_index_offset"]
	return {pj["swatches"][n]["index"] + o for n in names if n in pj["swatches"] for o in (0, off)}


def decal_quads(nm):
	"""Unbaked glb: isolated rectangular single-quad islands painted with a marking swatch (the builder's decal cells,
	build_tank.bitmap_decal) -> list of triangle-pair indices."""
	# group triangles by the vertices they share; an island of exactly two triangles forming a quad
	T = nm.T
	if not len(T):
		return []
	vt = {}
	for i, t in enumerate(T):
		for v in t:
			vt.setdefault(int(v), []).append(i)
	mk = marking_cells()
	seen, out = set(), []
	for i, t in enumerate(T):
		if i in seen:
			continue
		stack, comp = [i], set()
		while stack:
			j = stack.pop()
			if j in comp:
				continue
			comp.add(j)
			for v in T[j]:
				stack.extend(k for k in vt[int(v)] if k not in comp)
			if len(comp) > 2:
				break
		seen |= comp
		if len(comp) == 2 and getattr(nm, "cells", None) is not None and all(int(nm.cells[j]) in mk for j in comp):
			out.append(sorted(comp))
	return out


def marking_regions(marks, cands, pts):
	"""Which marking (label, node) each point lies on: inside the marking's footprint box (+20 %) and within 15 cm of its plane, for
	the marking's centre shifted by any of the candidate frame offsets. -> (list of label index or -1, plane offsets, marking list)."""
	best = -np.ones(len(pts), dtype=np.int64)
	bd = np.full(len(pts), 1e9)
	off = np.zeros(len(pts))
	for k, (label, m, node) in enumerate(marks):
		u, up = (np.asarray(m[a], dtype=np.float64) for a in ("u", "up"))
		u, up = u / np.linalg.norm(u), up / np.linalg.norm(up)
		n = np.cross(u, up)
		n /= np.linalg.norm(n)
		ext = ((m.get("size") or m.get("height", 0.2) * (len(m.get("text", "")) * 0.9 + 0.4)) * 0.75 + 0.06) * 1.2
		for dlt in cands:
			r = pts - (np.asarray(m["c"], dtype=np.float64) + np.asarray(dlt))
			dn = r @ n
			ok = (np.abs(r @ u) < ext) & (np.abs(r @ up) < ext) & (np.abs(dn) < 0.15) & (np.abs(dn) < bd)
			best[ok], bd[ok], off[ok] = k, np.abs(dn[ok]), dn[ok]
	return best, off


def island_labels(nm, tris):
	"""Welded-vertex islands of the triangles `tris` (a baked glb splits vertices at every UV / normal seam, so islands are found by
	position). -> (island id per triangle, bool per triangle: the island is OPEN, i.e. some edge is used by one triangle only: a
	decal is an open sheet, a part painted in a marking colour is a closed solid)."""
	key = np.round(nm.V[nm.T[tris]].reshape(-1, 3) * 1e5).astype(np.int64)
	_, inv = np.unique(key, axis=0, return_inverse=True)
	W = inv.ravel().reshape(-1, 3)
	parent = list(range(int(W.max()) + 1))

	def find(a):
		while parent[a] != a:
			parent[a] = parent[parent[a]]
			a = parent[a]
		return a
	for t in W:
		ra = find(int(t[0]))
		for v in (int(t[1]), int(t[2])):
			rb = find(v)
			if rb != ra:
				parent[rb] = ra
	lab = np.array([find(int(t[0])) for t in W])
	e = np.sort(np.concatenate([W[:, [0, 1]], W[:, [1, 2]], W[:, [2, 0]]]), axis=1)
	ek = e[:, 0].astype(np.int64) * (int(W.max()) + 1) + e[:, 1]
	_, ix, cnt = np.unique(ek, return_index=True, return_counts=True)
	bnd_lab = set(lab[ix[cnt == 1] % len(W)].tolist())
	return lab, np.array([int(l) in bnd_lab for l in lab])


def leftover_plates(nm, target, marks, cands):
	"""Baked glbs: faces left over from the builder's marking decals. A baked mesh keeps its palette UVs (TEXCOORD_1): an OPEN island
	made only of marking-swatch faces (white / black / marking_red and their worn twins; a closed solid in those colours is a part, not
	a decal) is a decal the bake did not strip. It belongs to the marking whose footprint box holds most of its faces, else to the
	nearest marking. The standoff is the gap behind it: each face is cast against the node without any leftover decal faces, along
	-(marking normal), or -(island normal) for an island outside every footprint.
	-> list of rows, one per marking: faces, faces standing off > DECAL_MM, standoff max (mm), area of those faces (cm2), `unmatched`."""
	cells = getattr(nm, "cells", None)
	if cells is None or not len(nm.T) or not marks:
		return []
	cand = np.nonzero(np.isin(cells, list(marking_cells())))[0]
	if not len(cand):
		return []
	lab, is_open = island_labels(nm, cand)
	cand, lab = cand[is_open], lab[is_open]
	if not len(cand):
		return []
	TV = nm.TV[cand]
	cen = TV.mean(axis=1)
	best, _ = marking_regions(marks, cands, cen)
	cr = np.cross(TV[:, 1] - TV[:, 0], TV[:, 2] - TV[:, 0])
	area = 0.5 * np.linalg.norm(cr, axis=1)
	fn = cr / np.maximum(2 * area, 1e-12)[:, None]
	mc = np.array([np.asarray(m["c"], dtype=np.float64) for _, m, _ in marks])
	own, dirs = np.zeros(len(cand), dtype=np.int64), np.zeros((len(cand), 3))
	unmatched = np.zeros(len(cand), dtype=bool)
	for L in np.unique(lab):
		sel = np.nonzero(lab == L)[0]
		hit = best[sel][best[sel] >= 0]
		if len(hit):
			k = int(np.bincount(hit).argmax())
			m = marks[k][1]
			d = -np.cross(np.asarray(m["u"], dtype=np.float64), np.asarray(m["up"], dtype=np.float64))
			dirs[sel] = d / np.linalg.norm(d)
		else:
			ctr = cen[sel].mean(axis=0)
			k = int(np.argmin([min(np.linalg.norm(ctr - mc[j] - c_) for c_ in cands) for j in range(len(marks))]))
			d = -(fn[sel] * area[sel][:, None]).sum(axis=0)
			dirs[sel] = d / max(np.linalg.norm(d), 1e-9)
			unmatched[sel] = True
		own[sel] = k
	arm = Armour([nm] + ([target] if target is not None else []), cand)
	rows = []
	for k in sorted(set(own.tolist())):
		label, m, mnode = marks[k]
		gaps = []
		for i in np.nonzero(own == k)[0]:
			g = 0.0
			d = Vector(dirs[i])
			for p in [cen[i]] + [0.8 * cen[i] + 0.2 * v for v in TV[i]]:
				g = max(g, cast_gap(arm, Vector(p), d, set()))
			gaps.append(g)
		gaps = np.array(gaps)
		a = area[own == k]
		off_ = gaps > DECAL_MM / 1000.0
		rows.append({"marking": label, "marking_node": mnode, "faces": int(len(gaps)), "faces_off": int(off_.sum()),
					 "standoff_mm": float(gaps.max() * 1000), "area_cm2": float(a[off_].sum() * 1e4), "flush_area_cm2": float(a[~off_].sum() * 1e4),
					 "pos": [round(float(x), 3) for x in cen[own == k].mean(axis=0)], "unmatched": bool(unmatched[own == k].all())})
	return rows


# ---------------------------------------------------------------------------------------------- one asset

def load_json(path):
	with open(path) as f:
		return json.load(f)


def best_offset(nm, copies, cands):
	"""Per-node spec -> assembled offset that locates the most copies."""
	best, bestn = None, -1
	for d in cands:
		n = 0
		for p in copies:
			q = dict(p)
			q["c"] = p["c"] + Vector(d)
			if locate(nm, q)[1] >= LOCATE_MIN:
				n += 1
		if n > bestn:
			best, bestn = d, n
		if bestn == len(copies):
			break
	return best


CTX = {}  # asset id -> imported meshes and located triangles of the last check (for --render)

_CLASS_TOKENS = [("standoff-like", {"skirt", "skirts", "schuerzen", "guard", "guards", "rail", "rails", "bracket", "brackets", "mudguard",
									"cable", "cables"}),
				 ("fitting", {"hook", "hooks", "eye", "eyes", "lifting", "light", "lights", "lamp", "lamps", "hitch", "tow", "axe", "shovel",
							  "pick", "crowbar", "jack", "head", "horn"}),
				 ("opening", {"door", "doors", "hatch", "hatches", "visor", "visors", "port", "ports", "periscope", "periscopes",
							  "hinge", "hinges", "handle", "handles", "slit", "slits", "glass"}),
				 ("stowage", {"box", "boxes", "bin", "bins", "lid", "lids", "crate", "crates", "locker", "lockers"})]


def part_class(name):
	"""Class of a part from the words of its name: standoff-like (skirt, schuerzen, guard, rail, bracket, mudguard, cable),
	fitting (hook, eye, lifting, light, lamp, hitch, tow, axe, shovel, pick, crowbar, jack, head, horn), opening (door, hatch,
	visor, port, periscope, hinge, handle, slit, glass), stowage (box, bin, lid, crate, locker), else other. Tested in this
	order, so skirt_bracket and periscope_guard are standoff-like, shovel_handle a fitting, jerrycan_handle an opening."""
	toks = set(name.split("#")[0].split("~")[0].lower().split("_"))
	for cls, words in _CLASS_TOKENS:
		if toks & words:
			return cls
	return "other"


def check_asset(aid, spec_path=None, glb_path=None, verbose=False):
	t0 = time.time()
	spec_path = spec_path or os.path.join(SPEC_DIR, aid + ".json")
	glb_path = glb_path or os.path.join(MODEL_DIR, aid + ".glb")
	spec = load_json(spec_path)
	res = {"id": aid, "parts": [], "markings": [], "unchecked": {}, "notes": [], "nodes": {}}
	ctx = CTX[aid] = {"base": None, "nodes": {}, "parts": {}}  # kept in memory for --render
	base = import_glb(glb_path)
	ctx["base"] = base
	baked = is_baked(glb_path)
	vpath = os.path.join(MODEL_DIR, aid + "_variants.glb")
	vspec_path = os.path.join(SPEC_DIR, aid + "_variants.json")
	variants = import_glb(vpath) if os.path.exists(vpath) and os.path.exists(vspec_path) else OrderedDict()
	vs = load_json(vspec_path) if variants else {}
	srcs = base_sources(spec)
	if not srcs.get("Hull"):
		res["notes"].append("no spec part list (parametric builder): parts not checked")
	ring = base["Turret"].translation if "Turret" in base else np.zeros(3)
	turret_frames = [np.zeros(3), ring] + [nm.translation for k, nm in variants.items() if k.startswith("Turret_")]
	cands = []
	for f in turret_frames:
		if not any(np.allclose(f, c, atol=1e-6) for c in cands):
			cands.append(f)

	# jobs: (key, NodeMesh in assembled frame, parts list, markings dict, armour target node or None)
	jobs = []
	for nname, nm in base.items():
		if nname in srcs or nname in ("Hull", "Turret"):
			jobs.append((nname, nm, srcs.get(nname), spec.get("paint", {}).get("markings", {}), None, "base"))
	for nname, nm in variants.items():
		ex = nm.extras
		off = np.zeros(3)
		target = None
		if ex.get("attach") == "Turret":
			tv = ex.get("turret") if ex.get("slot") == "gun" else ex.get("for", "base")
			tn = variants.get("Turret_%s" % tv)
			off = tn.translation if tn is not None else ring
		if ex.get("slot") == "kit":
			att = ex.get("attach", "Hull")
			f = ex.get("for", "base")
			target = variants.get("%s_%s" % (att, f)) or base.get(att)
		nm2 = NodeMesh(nname, nm.V + off, nm.T, ex, nm.translation)
		nm2.offset = off
		if target is not None and target.name in variants:  # the target node's own offset (hull / turret variants have none)
			pass
		parts, mk = variant_source(vs, spec, nname)
		jobs.append((nname, nm2, parts, mk if nname.startswith(("Hull_", "Turret_", "Kit_")) else {}, target, "variants"))

	asset_marks = []  # (label, marking, node) of every marking of the asset, for the leftover-decal scan
	for key, nm, plist, mk, target, origin in jobs:
		ml_ = marking_list(spec.get("paint", {}).get("markings", {}), None) if origin == "base" and key in ("Hull", "Turret") else \
			(marking_list(mk, key) if mk and origin != "base" else [])
		if origin == "base":
			ml_ = [m for m in ml_ if m["node_name"] == key]
		for m in ml_:
			asset_marks.append(("%s%d" % (m["kind"], m["idx"]) + ("(%s)" % m["text"] if m["kind"] == "number" else ""), m, key))
	all_markings = []
	for key, nm, plist, mk, target, origin in jobs:
		copies, unchecked = expand_list(plist) if plist is not None else ([], Counter())
		for t, n in unchecked.items():
			res["unchecked"][t] = res["unchecked"].get(t, 0) + n
		if origin == "base":
			mlist = []
			if key in ("Hull", "Turret"):
				full = marking_list(spec.get("paint", {}).get("markings", {}), None)
				mlist = [m for m in full if m["node_name"] == key]
		else:
			mlist = marking_list(mk, key) if mk else []
		if not copies and not mlist:
			continue
		delta = np.zeros(3)
		if copies:
			delta = np.asarray(best_offset(nm, copies, cands), dtype=np.float64)
		res["nodes"][key] = {"tris": int(len(nm.T)), "offset": [round(float(x), 4) for x in delta]}
		if copies:
			arm_nodes_full = [nm] + ([target] if target is not None else [])
			located = []
			for p in copies:
				q = dict(p)
				q["c"] = p["c"] + Vector(delta)
				idx, ratio = locate(nm, q)
				located.append((q, idx, ratio))
			judged = judge_node(arm_nodes_full, located)
			ctx["nodes"][key] = (nm, target)
			for (q, idx, ratio), r in zip(located, judged):
				ctx["parts"][(key, q["name"])] = (idx, q)
				row = {"asset": aid, "node": key, "part": q["name"], "class": part_class(q["name"]), "type": q["type"],
					   "c": [round(float(x), 4) for x in q["c"]], "locate_ratio": round(ratio, 3), "standoff": q["standoff"],
					   "inside_out": bool(q.get("inside_out"))}
				if r is None:
					row.update({"verdict": "NOT FOUND", "face": "", "min_mm": 0.0, "median_mm": 0.0, "max_mm": 0.0, "unsupported_pct": 0.0,
								"max_recede_mm": 0.0, "recede_area_cm2": 0.0, "overhang_pct": 0.0, "overhang_area_cm2": 0.0,
								"perim_recede_mm": 0.0, "perim_run_cm": 0.0, "via": "", "worst_local_mm": [], "worst_pos": [], "normal": []})
				else:
					r = dict(r)
					r.pop("rests_on", None)
					row.update(r)
					so = q["standoff"]
					if not so and q.get("held_by") and r["touch"] and r["clearance_mm"] <= FAIL_MM:
						so = "held by %s (touches armour, clearance %.1f mm)" % (q["held_by"], r["clearance_mm"])
					row["standoff"] = so
					row["verdict"] = verdict_of(r, so)
				res["parts"].append(row)
		# markings
		if mlist:
			arm_mark = Armour([nm], None)
			owner = {int(i): pn for (k_, pn), (ix_, _q) in ctx["parts"].items() if k_ == key for i in ix_}
			for m in mlist:
				if m["kind"] == "number" and not m.get("text"):
					continue
				d_best, r_best = None, None
				for d in ([delta] if copies else []) + [c for c in cands]:
					r = check_marking(m, arm_mark, d, owner)
					if r_best is None or r["bake_cut_pct"] < r_best["bake_cut_pct"] - 1e-9:
						d_best, r_best = d, r
					if r_best["bake_cut_pct"] == 0:
						break
				v, why = marking_verdict(r_best)
				label = "%s%d" % (m["kind"], m["idx"]) + ("(%s)" % m["text"] if m["kind"] == "number" else "")
				row = {"asset": aid, "node": key, "marking": label, "class": "marking", "baked": baked, "verdict": v, "why": why}
				row.update({k: round(x, 2) if isinstance(x, float) else x for k, x in r_best.items()})
				res["markings"].append(row)
	if baked:
		for key, nm, plist, mk, target, origin in jobs:
			for lp in leftover_plates(nm, target, asset_marks, cands):
				bad = lp["faces_off"] > 0
				res["markings"].append({"asset": aid, "node": key, "marking": lp["marking"] + (" ~plate" if lp["unmatched"] else " plate"), "class": "marking", "baked": True,
					"verdict": "FAIL" if bad else "WARN", "plate": True, "depth_mm": round(lp["standoff_mm"], 1),
					"plate_standoff_mm": round(lp["standoff_mm"], 1), "plate_area_cm2": round(lp["area_cm2"], 1), "plate_faces": lp["faces"],
					"plate_faces_off": lp["faces_off"], "pos": lp["pos"], "unmatched": lp["unmatched"],
					"why": "%d of %d leftover decal faces stand %.1f mm off the surface (%.1f cm2)" % (lp["faces_off"], lp["faces"], lp["standoff_mm"], lp["area_cm2"]) if bad
					else "%d leftover decal faces lie flush (%.1f cm2)" % (lp["faces"], lp["flush_area_cm2"])})
	if not baked:
		for key, nm, plist, mk, target, origin in jobs:
			if key not in ("Hull", "Turret"):
				continue
			quads = decal_quads(nm)
			quads = [q for q in quads if is_rect_quad(nm, q)]
			if not quads:
				continue
			arm = Armour([nm], np.array(sorted(i for q in quads for i in q), dtype=np.int64))
			offs = []
			for q in quads:
				tri = nm.TV[q[0]]
				cen = np.concatenate([nm.TV[i] for i in q]).mean(0)
				cr = np.cross(tri[1] - tri[0], tri[2] - tri[0])
				nn = Vector(cr / np.linalg.norm(cr))
				best = None
				for sgn in (1, -1):
					loc, nrm, idx, dist = arm.bvh.ray_cast(Vector(cen) + nn * sgn * 0.001, -nn * sgn, 0.02)
					if loc is not None and (best is None or dist - 0.001 < best):
						best = dist - 0.001
				if best is not None:
					offs.append(best * 1000)
			if offs:
				worst = max(offs)
				res["markings"].append({"asset": aid, "node": key, "marking": "%d decal quads" % len(offs), "baked": False,
										"verdict": "FAIL" if worst > DECAL_MM else "OK", "depth_mm": round(worst, 2),
										"why": "decal faces stand %.1f..%.1f mm off the plate (limit %.1f)" % (min(offs), worst, DECAL_MM)})
	res["time_s"] = round(time.time() - t0, 1)
	return res


def is_rect_quad(nm, q):
	a, b = nm.TV[q[0]], nm.TV[q[1]]
	pts = np.concatenate([a, b])
	u = np.unique(np.round(pts, 6), axis=0)
	if len(u) != 4:
		return False
	cen = u.mean(0)
	d = np.linalg.norm(u - cen, axis=1)
	return bool(np.ptp(d) < 1e-4)  # equal diagonals halves = rectangle


def is_baked(glb_path):
	import struct
	b = open(glb_path, "rb").read()
	jl = struct.unpack("<I", b[12:16])[0]
	j = json.loads(b[20:20 + jl])
	return any(m.get("name", "").endswith("_body") for m in j.get("materials", []))


# ---------------------------------------------------------------------------------------------- report

def summarize(res):
	c = Counter(r["verdict"] for r in res["parts"])
	m = Counter(r["verdict"] for r in res["markings"])
	return {"checked": len(res["parts"]), "ok": c["OK"], "warn": c["WARN"], "fail": c["FAIL"], "free": c["FREE"], "standoff": c["STANDOFF"],
			"not_found": c["NOT FOUND"], "unchecked_types": sum(res["unchecked"].values()), "markings": len(res["markings"]),
			"markings_fail": m["FAIL"]}


def badness(r):
	"""One number to sort by: the biggest recede, or an overhang read as 2.5 mm per percent (100 % = a miss = 250 mm)."""
	return max(r.get("max_recede_mm", 0.0), r.get("overhang_pct", 0.0) * 2.5)


def fmt_part(r):
	also = ("  (also in %s)" % ", ".join(r["also"])) if r.get("also") else ""
	if r["verdict"] == "NOT FOUND":
		return "%-9s %-24s %-34s %-5s  c=%s  located %.0f%% of the surface in the mesh%s" % (
			r["verdict"], r["asset"] + "/" + r["node"], r["part"], r["type"], r["c"], r["locate_ratio"] * 100, also)
	extra = "  [inside-out mesh: swapped min/max]" if r.get("inside_out") else ""
	if r["verdict"] in ("FAIL", "WARN", "FREE", "STANDOFF"):
		extra += "  worst at %s (local mm %s)" % (tuple(r["worst_pos"]), tuple(r["worst_local_mm"]))
	if r["verdict"] == "STANDOFF":
		extra += "  because: %s" % r["standoff"]
	return "%-9s %-24s %-34s %-13s %-5s %-3s recede max %6.1f mm area %6.1f cm2 | outline %6.1f mm run %5.1f cm | overhang %5.1f%% %6.1f cm2 | med %6.1f mm%s%s" % (
		r["verdict"], r["asset"] + "/" + r["node"], r["part"], r["class"], r["type"], r["face"], r["max_recede_mm"], r["recede_area_cm2"],
		r["perim_recede_mm"], r["perim_run_cm"], r["overhang_pct"], r["overhang_area_cm2"], r["median_mm"], also, extra)


def fmt_marking(r):
	also = ("  (also in %s)" % ", ".join(r["also"])) if r.get("also") else ""
	if r.get("plate"):
		return "%-15s %-24s %-22s standoff %5.1f mm  %5.1f cm2  %s%s" % ("MARK-PLATE " + r["verdict"], r["asset"] + "/" + r["node"], r["marking"],
			r["plate_standoff_mm"], r["plate_area_cm2"], r["why"], also)
	if "normal_deg" in r:
		return "%-9s %-24s %-22s miss %5.1f%% normals %4.1f deg depth %5.1f mm%s%s" % (
			"MARK " + r["verdict"], r["asset"] + "/" + r["node"], r["marking"], r["miss_pct"], r["normal_deg"], r["depth_mm"],
			("  <- " + r["why"]) if r["why"] else "", also)
	return "%-9s %-24s %-22s %s%s" % ("DECAL " + r["verdict"], r["asset"] + "/" + r["node"], r["marking"], r["why"], also)


def sorted_parts(rows):
	return sorted(rows, key=lambda r: (SEVERITY[r["verdict"]], -badness(r), -r.get("perim_recede_mm", 0.0), r["asset"], r["node"], r["part"]))


def in_focus_node(node):
	return node in ("Hull", "Turret") or node.startswith(("Hull_", "Turret_"))


def fold(rows, keyf):
	"""Fold rows with identical numbers (a part repeated in the variant nodes of one asset) into the first one (a base node
	first), listing the other nodes in row["also"]."""
	groups = OrderedDict()
	for r in sorted(rows, key=lambda r: (r["node"] not in ("Hull", "Turret"), r["node"])):
		groups.setdefault(keyf(r), []).append(r)
	out = []
	for g in groups.values():
		r = dict(g[0])
		r["also"] = [x["node"] for x in g[1:]]
		out.append(r)
	return out


def focus_rows(results):
	"""All detail parts but the standoff-like ones (openings, stowage, fittings, other) and all markings on Hull / Turret (and Hull_* / Turret_*) nodes, folded.
	-> (part rows, marking rows), each worst first."""
	parts = [r for res in results for r in res["parts"] if r["class"] != "standoff-like" and in_focus_node(r["node"])]
	marks = [r for res in results for r in res["markings"] if in_focus_node(r["node"])]
	pk = lambda r: (r["asset"], r["part"], tuple(r["c"]), r["verdict"], round(r["max_recede_mm"], 1), round(r["overhang_pct"], 1), round(r["perim_recede_mm"], 1))
	mk = lambda r: (r["asset"], r["marking"], r["verdict"], r.get("normal_deg"), r.get("depth_mm"), r.get("miss_pct"))
	return sorted_parts(fold(parts, pk)), sorted(fold(marks, mk), key=lambda r: (r["verdict"] != "FAIL", -r.get("depth_mm", 0.0), r["asset"], r["marking"]))


def focus_lines(results, top=None):
	parts, marks = focus_rows(results)
	raw = Counter(r["verdict"] for res in results for r in res["parts"] if r["class"] != "standoff-like" and in_focus_node(r["node"]))
	c = Counter(r["verdict"] for r in parts)
	m = Counter(r["verdict"] for r in marks)
	lines = ["=== FOCUS: opening + stowage + fitting + other parts (not standoff-like) and markings on Hull / Turret / Hull_* / Turret_* (variant copies with identical numbers folded)",
			 "parts, all copies: %s" % ", ".join("%s %d" % (k, raw[k]) for k in SEVERITY if raw[k]),
			 "parts, folded:     %s" % ", ".join("%s %d" % (k, c[k]) for k in SEVERITY if c[k]),
			 "markings, folded:  %s" % ", ".join("%s %d" % (k, m[k]) for k in ("FAIL", "OK") if m[k])]
	bad = [r for r in parts if r["verdict"] != "OK"]
	lines.append("--- parts (not OK, worst first%s)" % (", top %d" % top if top else ""))
	lines += [fmt_part(r) for r in (bad[:top] if top else bad)]
	lines.append("--- markings (FAIL)")
	lines += [fmt_marking(r) for r in marks if r["verdict"] == "FAIL"]
	return lines


def print_report(results, hide_ok, verbose, focus=False, top=None):
	if not focus:
		for res in results:
			print("=== %s  (%.1f s)%s" % (res["id"], res["time_s"], "  " + "; ".join(res["notes"]) if res["notes"] else ""))
			for r in sorted_parts(res["parts"]):
				if hide_ok and r["verdict"] == "OK":
					continue
				print(fmt_part(r))
				if verbose and r["verdict"] != "NOT FOUND":
					print("          n=%d located=%.0f%% c=%s normal=%s" % (r.get("n", 0), r["locate_ratio"] * 100, r["c"], r.get("normal")))
			for r in sorted(res["markings"], key=lambda r: (r["verdict"] != "FAIL", r["asset"], r["node"], r["marking"])):
				if hide_ok and r["verdict"] == "OK":
					continue
				print(fmt_marking(r))
			s = summarize(res)
			print("--- %s: checked %d  ok %d  warn %d  FAIL %d  FREE %d  standoff %d  NOT FOUND %d | unchecked part types %d %s | markings %d (FAIL %d)" % (
				res["id"], s["checked"], s["ok"], s["warn"], s["fail"], s["free"], s["standoff"], s["not_found"], s["unchecked_types"],
				dict(sorted(res["unchecked"].items())), s["markings"], s["markings_fail"]))
	else:
		print("\n".join(focus_lines(results, top=top)))
	tot = Counter()
	for res in results:
		for k, v in summarize(res).items():
			tot[k] += v
	print("=== TOTAL %d assets: checked %d  ok %d  warn %d  FAIL %d  FREE %d  standoff %d  NOT FOUND %d | unchecked part types %d | markings %d (FAIL %d)" % (
		len(results), tot["checked"], tot["ok"], tot["warn"], tot["fail"], tot["free"], tot["standoff"], tot["not_found"], tot["unchecked_types"],
		tot["markings"], tot["markings_fail"]))
	cls = Counter((r["class"], r["verdict"]) for res in results for r in res["parts"])
	print("=== by class (verdict counts): " + "; ".join("%s: %s" % (c, ", ".join("%s %d" % (v, cls[(c, v)]) for v in SEVERITY if cls[(c, v)]))
														for c in ("opening", "stowage", "fitting", "standoff-like", "other")))
	if len(results) > 1 and not focus:
		print("=== max-recede histogram of located parts (mm; overhang not included): ")
		gaps = [r["max_recede_mm"] for res in results for r in res["parts"] if r["verdict"] not in ("NOT FOUND",)]
		edges = [0, 0.5, 1, 2, 3, 4, 6, 10, 20, 50, 100, 250.01]
		h, _ = np.histogram(gaps, bins=edges)
		print("   " + "  ".join("%g-%g:%d" % (edges[i], edges[i + 1], h[i]) for i in range(len(h))))
		mk = fold([r for res in results for r in res["markings"] if r["verdict"] == "FAIL"],
				  lambda r: (r["asset"], r["marking"], r.get("normal_deg"), r.get("depth_mm"), r.get("miss_pct"), r["why"]))
		print("=== failing markings, %d (a marking repeated in the variant nodes of one asset listed once)" % len(mk))
		for r in sorted(mk, key=lambda r: (r["asset"], r["node"], r["marking"])):
			print(fmt_marking(r))
		bad = sorted_parts([r for res in results for r in res["parts"] if r["verdict"] in ("FREE", "FAIL")])
		print("=== 30 worst FAIL / FREE (at most 3 per asset, a part repeated in variant nodes of one asset listed once)")
		seen, per, shown = set(), Counter(), 0
		for r in bad:
			key = (r["asset"], r["part"], tuple(r["c"]))
			if key in seen or per[r["asset"]] >= 3:
				continue
			seen.add(key)
			per[r["asset"]] += 1
			print(fmt_part(r))
			shown += 1
			if shown == 30:
				break
	return tot


# ---------------------------------------------------------------------------------------------- renders

ORANGE = (1.0, 0.42, 0.0, 1.0)
GREY = (0.62, 0.63, 0.66, 1.0)


def render_setup(rx, ry, textured=False):
	"""Workbench scene (CPU / any GL, no lights to place): studio light, outlines, standard colours."""
	clear_scene()
	for cam in list(bpy.data.cameras):
		bpy.data.cameras.remove(cam)
	S = bpy.context.scene
	S.render.engine = "BLENDER_WORKBENCH"
	S.render.resolution_x, S.render.resolution_y, S.render.resolution_percentage = rx, ry, 100
	S.render.image_settings.file_format = "PNG"
	S.view_settings.view_transform = "Standard"
	sh = S.display.shading
	sh.light = "STUDIO"
	sh.color_type = "TEXTURE" if textured else "OBJECT"
	sh.show_object_outline = not textured
	sh.object_outline_color = (0.0, 0.0, 0.0)
	sh.show_specular_highlight = False
	w = bpy.data.worlds.new("w")
	w.color = (0.80, 0.84, 0.90)
	S.world = w
	return S


def tri_mesh(name, V, T, color):
	me = bpy.data.meshes.new(name)
	me.from_pydata(V.tolist(), [], T.tolist())
	me.update()
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	ob.color = color
	return ob


def look_at(S, pos, target, ortho=None, lens=50.0, clip=(0.05, 60.0)):
	cam = bpy.data.cameras.new("cam")
	if ortho:
		cam.type, cam.ortho_scale = "ORTHO", ortho
	else:
		cam.lens = lens
	cam.clip_start, cam.clip_end = clip
	ob = bpy.data.objects.new("cam", cam)
	bpy.context.scene.collection.objects.link(ob)
	ob.location = Vector(pos)
	ob.rotation_euler = (Vector(target) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
	S.camera = ob
	return ob


def render_to(path):
	bpy.context.scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def free_run(arm, o, d, cap):
	"""Distance from o along d to the first armour hit (cap when none)."""
	loc, nrm, idx, dist = arm.bvh.ray_cast(Vector(o), Vector(d), cap)
	return cap if loc is None else dist


def triage_views(row, q, arm, el_deg=10.0, min_free=1.2):
	"""Two camera directions (unit, from the part towards the camera) for grazing close-ups, 90 deg apart about the surface normal,
	el_deg above the plane the part sits on. The outside of the armour is the side of the contact face's normal that is open;
	view A looks from the side of the worst gap, view B from 90 deg round; an azimuth whose line of sight is blocked (< min_free m
	of free run) is nudged in 15 deg steps. -> (dir A, dir B, free run A, free run B, centre, n_out)"""
	d = Vector(row["normal"])  # the contact face's outward normal: points into the armour
	cen = Vector(q["c"])
	n_out = -d if free_run(arm, cen, -d, 1.5) >= free_run(arm, cen, d, 1.5) else d
	t = Vector(row["worst_pos"]) - cen
	t -= n_out * t.dot(n_out)
	if t.length < 1e-3:  # worst gap at the centre: look along the part's longest tangent axis
		ax = max((i for i in range(3) if abs(Vector(q["R"] @ Vector([1.0 if k == i else 0.0 for k in range(3)])).dot(n_out)) < 0.7),
				 key=lambda i: q["h"][i], default=0)
		t = q["R"] @ Vector([1.0 if k == ax else 0.0 for k in range(3)])
		t -= n_out * t.dot(n_out)
	t.normalize()
	u2 = n_out.cross(t)
	e = math.radians(el_deg)

	def vdir(phi):
		return (t * math.cos(phi) + u2 * math.sin(phi)) * math.cos(e) + n_out * math.sin(e)

	def pick(phi0):
		best = None
		for off in (0, 15, -15, 30, -30, 45, -45, 60, -60, 75, -75, 90, -90, 120, -120, 150, -150, 180):
			v = vdir(phi0 + math.radians(off))
			f = free_run(arm, cen, v, 3.0)
			if f >= min_free:
				return v, f
			if best is None or f > best[1]:
				best = (v, f)
		return best
	va, fa = pick(0.0)
	vb, fb = pick(math.pi / 2)
	return va, vb, fa, fb, cen, n_out


def render_triage(rows, outdir, cap=60, skip_assets=()):
	"""Two 512 x 512 grazing close-ups per FAIL / FREE row (worst first, at most `cap`): the part orange, the rest of its node
	grey, orthographic, the camera outside the armour 10 deg off the plane the part sits on, view A from the side of the worst
	gap, view B 90 deg round the surface normal, frame = 4.5 x the part's size. Writes index.csv."""
	import csv
	os.makedirs(outdir, exist_ok=True)
	pick = [r for r in rows if r["verdict"] in ("FAIL", "FREE") and r["asset"] not in skip_assets][:cap]
	with open(os.path.join(outdir, "index.csv"), "w", newline="") as f:
		w = csv.writer(f)
		w.writerow(["file_a", "file_b", "asset", "node", "part", "class", "verdict", "max_recede_mm", "perim_recede_mm", "overhang_pct",
					"clearance_mm", "view_dir_a", "view_dir_b"])
		for k, r in enumerate(pick):
			ctx = CTX[r["asset"]]
			nm, target = ctx["nodes"][r["node"]]
			idx, q = ctx["parts"][(r["node"], r["part"])]
			arm = Armour([nm] + ([target] if target is not None else []), np.asarray(idx, dtype=np.int64))
			va, vb, fa, fb, cen, n_out = triage_views(r, q, arm)
			size = 2.0 * max(q["h"])
			part_set = set(int(i) for i in idx)
			names = []
			for tag, vdir, free in (("a", va, fa), ("b", vb, fb)):
				S = render_setup(512, 512)
				near = lambda m_: np.nonzero(np.linalg.norm(m_.TV.mean(axis=1) - np.array(cen), axis=1) < max(1.5, 5 * size))[0]
				for m_, nmn in [(nm, "node")] + ([(target, "target")] if target is not None else []):
					sel = near(m_)
					if m_ is nm:
						tri_mesh("part", nm.V, nm.T[np.array(sorted(part_set), dtype=np.int64)], ORANGE)
						sel = np.array([i for i in sel if int(i) not in part_set], dtype=np.int64)
					if len(sel):
						tri_mesh(nmn, m_.V, m_.T[sel], GREY)
				D = 4.0
				look_at(S, cen + vdir * D, cen, ortho=4.5 * size, clip=(max(0.05, D - 0.9 * min(free, 3.0)), D + 3.0))
				names.append("%02d_%s_%s_%s_%s.png" % (k + 1, r["asset"], r["node"], r["part"].replace("#", "_").replace("~", "_"), tag))
				render_to(os.path.join(outdir, names[-1]))
			w.writerow([names[0], names[1], r["asset"], r["node"], r["part"], r["class"], r["verdict"], round(r["max_recede_mm"], 1),
						round(r["perim_recede_mm"], 1), round(r["overhang_pct"], 1), round(r.get("clearance_mm", 0.0), 1),
						"(%.3f, %.3f, %.3f)" % tuple(va), "(%.3f, %.3f, %.3f)" % tuple(vb)])
			print("rendered", names[0], names[1])
			sys.stdout.flush()
	clear_scene()
	return len(pick)


def import_textured(aid, clear=True):
	"""The real baked glb with its materials, in the scene, no clearing afterwards -> imported mesh objects."""
	if clear:
		clear_scene()
	bpy.ops.import_scene.gltf(filepath=os.path.join(MODEL_DIR, aid + ".glb"))
	return [ob for ob in bpy.data.objects if ob.type == "MESH"]


def render_turret_shots(aid, outdir, rx=1024, ry=768, az_deg=-24.0, graze_deg=24.0, elev_deg=10.0, dist=5.2, lens=62.0):
	"""Both sides of the turret with the real baked materials at a grazing angle (the view direction graze_deg off the side plane,
	from the rear, a little above), for before / after comparisons."""
	os.makedirs(outdir, exist_ok=True)
	S = render_setup(rx, ry, textured=True)
	obs = import_textured(aid, clear=False)
	tur = [o for o in obs if o.name == "Turret"]
	if not tur:
		print("no Turret node in", aid)
		return []
	m = mesh_from_object(tur[0])
	lo, hi = m.V.min(axis=0), m.V.max(axis=0)
	cen = Vector((lo + hi) / 2.0)
	out = []
	for side, sx in (("left", -1.0), ("right", 1.0)):
		g, el = math.radians(graze_deg), math.radians(elev_deg)
		# direction from the turret to the camera: mostly along the side towards the rear, graze_deg off the side plane
		d = Vector((sx * math.sin(g), -math.cos(g) * math.cos(el), math.sin(el))).normalized()
		cam = look_at(S, cen + d * dist, cen, lens=lens, clip=(0.1, 60.0))
		path = os.path.join(outdir, "%s_turret_%s_grazing.png" % (aid, side))
		render_to(path)
		bpy.data.objects.remove(cam)
		out.append(path)
		print("rendered", path)
	clear_scene()
	return out


def render_marking_shots(aid, outdir, node="Turret", which=("number", 0), rx=1024, ry=768, graze_deg=12.0, dist=3.0, lens=70.0):
	"""A marking with the real baked texture: straight on (along -n) and grazing (graze_deg off the plane, from the marking's
	rear edge side)."""
	os.makedirs(outdir, exist_ok=True)
	spec = load_json(os.path.join(SPEC_DIR, aid + ".json"))
	ml = [m for m in marking_list(spec["paint"]["markings"], None) if m["node_name"] == node and m["kind"] == which[0] and m["idx"] == which[1]]
	if not ml:
		print("no such marking", aid, which)
		return []
	m = ml[0]
	S = render_setup(rx, ry, textured=True)
	obs = import_textured(aid, clear=False)
	c, u, up = Vector(m["c"]), Vector(m["u"]).normalized(), Vector(m["up"]).normalized()
	n = u.cross(up).normalized()
	out = []
	for label, d in (("straight", n), ("grazing", (-u * math.cos(math.radians(graze_deg)) + n * math.sin(math.radians(graze_deg))).normalized())):
		cam = look_at(S, c + d * dist, c, lens=lens, clip=(0.1, 60.0))
		path = os.path.join(outdir, "%s_%s%d_%s.png" % (aid, which[0], which[1], label))
		render_to(path)
		bpy.data.objects.remove(cam)
		out.append(path)
		print("rendered", path)
	clear_scene()
	return out


def exit_code(results):
	bad = sum(1 for res in results for r in res["parts"] if r["verdict"] in ("FAIL", "FREE")) + \
		sum(1 for res in results for r in res["markings"] if r["verdict"] == "FAIL")
	nf = sum(1 for res in results for r in res["parts"] if r["verdict"] == "NOT FOUND")
	return 1 if bad else (2 if nf else 0)


# ---------------------------------------------------------------------------------------------- self test

def self_test():
	"""Synthetic plate + boxes built in Blender in memory, through the same extraction and judging code."""
	clear_scene()
	bm = bmesh.new()

	def add_box(c, size, rot=(0, 0, 0)):
		m = Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4()
		res = bmesh.ops.create_cube(bm, size=1.0, matrix=m @ Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
	add_box((0, 0, -0.1), (2.0, 2.0, 0.2))  # the plate: top face at z = 0, solid
	cases = [("hug", dict(c=(-0.7, -0.7, 0.01), size=(0.4, 0.3, 0.02)), "OK"),
			 ("tilted", dict(c=(0.5, -0.7, 0.012), size=(0.4, 0.3, 0.02), rot=(0, 8, 0)), "FAIL"),
			 ("embedded", dict(c=(-0.7, 0.0, -0.004), size=(0.4, 0.3, 0.02)), "OK"),
			 ("floating", dict(c=(0.5, 0.0, 0.17), size=(0.4, 0.3, 0.02)), "FREE"),
			 ("declared", dict(c=(-0.7, 0.7, 0.04), size=(0.4, 0.3, 0.02), standoff="rail holds it 3 cm up"), "STANDOFF"),
			 ("frame", dict(c=(0.5, 0.7, 0.007), size=(0.5, 0.4, 0.014)), "OK"),  # exactly flush on the plate
			 ("door_on_frame", dict(c=(0.5, 0.7, 0.014 + 0.016), size=(0.3, 0.2, 0.032)), "OK"),
			 ("lid_on_floating", dict(c=(0.5, 0.0, 0.19), size=(0.3, 0.2, 0.02)), "OK"),
			 ("bin", dict(c=(0.0, -0.7, 0.05), size=(0.3, 0.3, 0.1)), "OK"),
			 ("lip_strip", dict(c=(0.14, -0.7, 0.105), size=(0.04, 0.2, 0.01)), "WARN"),  # 10 mm past the bin = 25 %: a lip
			 ("strap_on_side", dict(c=(-0.155, -0.7, 0.05), size=(0.01, 0.2, 0.06)), "OK"),  # thin strip seated on a side face
			 ("hook_in_air", dict(c=(0.0, -0.2, 0.08), size=(0.05, 0.05, 0.05)), "FREE")]  # 55 mm clear of the plate, touches nothing  # support cascade: the lid rests on a box that itself floats
	plist = []
	for nm_, kw, _ in cases:
		p = {"name": nm_, "type": "obox", "c": list(kw["c"]), "size": list(kw["size"]), "rot": list(kw.get("rot", (0, 0, 0)))}
		if "standoff" in kw:
			p["standoff"] = kw["standoff"]
		plist.append(p)
		add_box(kw["c"], kw["size"], kw.get("rot", (0, 0, 0)))
	me = bpy.data.meshes.new("selftest")
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new("selftest", me)
	bpy.context.scene.collection.objects.link(ob)
	bpy.context.view_layer.update()
	nm = mesh_from_object(ob)
	copies, _ = expand_list(plist)
	ok = True
	located = []
	for p in copies:
		idx, ratio = locate(nm, p)
		located.append((p, idx, ratio))
	judged = judge_node([nm], located)
	want = {c[0]: c[2] for c in cases}
	for (p, idx, ratio), r in zip(located, judged):
		v = verdict_of(r, p["standoff"]) if r else "NOT FOUND"
		good = v == want[p["name"]]
		ok &= good
		print("%-5s %-14s expected %-8s got %-8s located %.0f%% max %.1f mm median %.1f mm %s" % (
			"PASS" if good else "FAIL", p["name"], want[p["name"]], v, ratio * 100, r["max_mm"] if r else 0, r["median_mm"] if r else 0, "min %.1f free %s face %s" % (r["min_mm"], r["free"], r["face"]) if r else ""))
	# markings on a flat plate / across a fold: a cross 0.3 m on the plate top; the same cross half over the plate edge
	arm = Armour([nm], None)
	for label, c, want_v in (("marking flat", (0.0, 0.5, 0.0), "OK"), ("marking over the edge", (0.95, 0.0, 0.0), "FAIL")):
		m = {"kind": "cross", "idx": 0, "c": list(c), "u": [1, 0, 0], "up": [0, 1, 0], "size": 0.2}
		# the plate top is z = 0; the flat cross is placed where no box stands, the second one hangs over the plate edge (x = 1)
		r = check_marking(m, arm, np.zeros(3))
		v, why = marking_verdict(r)
		good = v == want_v
		ok &= good
		print("%-5s %-22s expected %-4s got %-4s miss %.1f%% normals %.1f deg depth %.1f mm %s" % (
			"PASS" if good else "FAIL", label, want_v, v, r["miss_pct"], r["normal_deg"], r["depth_mm"], why))
	# leftover decal sheets of a baked glb (marking-swatch cells): a sheet hovering 8 mm over the plate FAILs, one 1 mm over it is a
	# flush WARN, a closed black box (a part) is ignored, and a sheet far outside every marking is matched to the nearest one
	mk = [("star0", {"kind": "star", "idx": 0, "c": [0.0, 0.5, 0.0], "u": [1, 0, 0], "up": [0, 1, 0], "size": 0.2}, "Hull")]
	k0 = int(next(iter(sorted(marking_cells()))))

	def leftover_case(label, tris, want_n, want_v, want_unmatched=False):
		nonlocal ok
		V = np.concatenate([nm.V, np.array(tris, dtype=np.float64).reshape(-1, 3)])
		T = np.concatenate([nm.T, (np.arange(len(tris) * 3).reshape(-1, 3) + len(nm.V))])
		n2 = NodeMesh("leftover", V, T, {}, np.zeros(3))
		n2.cells = np.concatenate([np.zeros(len(nm.T), dtype=np.int64), np.full(len(tris), k0, dtype=np.int64)])
		rows = leftover_plates(n2, None, mk, [np.zeros(3)])
		got = ("FAIL" if rows[0]["faces_off"] else "WARN") if rows else "none"
		good = len(rows) == want_n and (not rows or (got == want_v and rows[0]["unmatched"] == want_unmatched))
		ok &= good
		print("%-5s %-26s expected %-5s got %-5s %s" % ("PASS" if good else "FAIL", label, want_v, got,
			"standoff %.1f mm %d faces" % (rows[0]["standoff_mm"], rows[0]["faces"]) if rows else ""))
	hov = [[(-0.05, 0.45, 0.008), (0.05, 0.45, 0.008), (0.05, 0.55, 0.008)], [(-0.05, 0.45, 0.008), (0.05, 0.55, 0.008), (-0.05, 0.55, 0.008)]]
	leftover_case("decal plate 8 mm up", hov, 1, "FAIL")
	leftover_case("decal sheet flush", [[(x, y, 0.001) for x, y, _ in t] for t in hov], 1, "WARN")
	a_, b_, c_, d_ = (-0.05, 0.45, 0.02), (0.05, 0.45, 0.02), (-0.05, 0.55, 0.02), (-0.05, 0.45, 0.12)
	leftover_case("closed black box (a part)", [[a_, b_, c_], [a_, b_, d_], [b_, c_, d_], [a_, c_, d_]], 0, "none")
	leftover_case("sheet outside any marking", [[(x + 0.6, y - 1.2, 0.01) for x, y, _ in t] for t in hov], 1, "FAIL", True)
	print("SELF-TEST " + ("PASS" if ok else "FAIL"))
	return 0 if ok else 1


# ---------------------------------------------------------------------------------------------- main

def all_ids():
	ids = []
	for f in sorted(os.listdir(SPEC_DIR)):
		if f.endswith(".json") and not f.endswith("_variants.json"):
			i = f[:-5]
			if os.path.exists(os.path.join(MODEL_DIR, i + ".glb")):
				ids.append(i)
	return ids


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	ap = argparse.ArgumentParser(description="attached-details check")
	ap.add_argument("ids", nargs="*")
	ap.add_argument("--all", action="store_true")
	ap.add_argument("--json")
	ap.add_argument("--verbose", action="store_true")
	ap.add_argument("--hide-ok", action="store_true")
	ap.add_argument("--spec", help="spec json override (one id)")
	ap.add_argument("--glb", help="glb override (one id)")
	ap.add_argument("--self-test", action="store_true")
	ap.add_argument("--spec-dir", help="directory of the specs matching --model-dir")
	ap.add_argument("--model-dir", help="directory of the glbs to check (default assets/models/tanks), e.g. an older bake")
	ap.add_argument("--focus", action="store_true", help="only opening + stowage parts and markings on Hull / Turret (+ Hull_* / Turret_*), folded")
	ap.add_argument("--focus-file", metavar="PATH", help="also write the focus listing to PATH")
	ap.add_argument("--top", type=int, help="with --focus: list at most N parts")
	ap.add_argument("--render", metavar="DIR", help="grazing close-up per focused FAIL / FREE part (max 60, worst first) + index.csv")
	ap.add_argument("--render-cap", type=int, default=60)
	ap.add_argument("--render-skip", default="", help="comma list of asset ids left out of the renders (a model being rebuilt)")
	ap.add_argument("--marking-list", default="", help="with --marking-shots: id:kind:index,... (Turret markings), default the first id's number 0")
	ap.add_argument("--turret-shots", metavar="DIR", help="textured grazing shots of both turret sides (first id)")
	ap.add_argument("--marking-shots", metavar="DIR", help="textured straight + grazing shots of the first Turret number (first id)")
	a = ap.parse_args(argv)
	if a.model_dir:
		global MODEL_DIR
		MODEL_DIR = os.path.abspath(a.model_dir)
	if a.spec_dir:
		global SPEC_DIR
		SPEC_DIR = os.path.abspath(a.spec_dir)
	if a.self_test:
		sys.exit(self_test())
	ids = all_ids() if a.all else a.ids
	if not ids:
		ap.error("give ids or --all")
	t0 = time.time()
	results = []
	for i in ids:
		results.append(check_asset(i, a.spec if len(ids) == 1 else None, a.glb if len(ids) == 1 else None, a.verbose))
		sys.stdout.flush()
	print_report(results, a.hide_ok, a.verbose, a.focus, a.top)
	print("runtime %.1f s" % (time.time() - t0))
	if a.json:
		os.makedirs(os.path.dirname(os.path.abspath(a.json)), exist_ok=True)
		with open(a.json, "w") as f:
			json.dump({"tolerances": {"warn_mm": WARN_MM, "fail_mm": FAIL_MM, "free_m": FREE_M, "max_ray_m": MAX_RAY}, "assets": results}, f, indent=1)
	if a.focus_file:
		with open(a.focus_file, "w") as f:
			f.write("\n".join(focus_lines(results, top=a.top)) + "\n")
	if a.render:
		rows = [r for r in focus_rows(results)[0]]
		skip = tuple(x for x in a.render_skip.split(",") if x)
		print("rendered %d triage image pairs -> %s" % (render_triage(rows, a.render, a.render_cap, skip), a.render))
	if a.turret_shots:
		render_turret_shots(ids[0], a.turret_shots)
	if a.marking_shots:
		for item in [x for x in a.marking_list.split(",") if x] or [ids[0] + ":number:0"]:
			mid, kind, mi = item.split(":")
			render_marking_shots(mid, a.marking_shots, which=(kind, int(mi)))
	sys.exit(exit_code(results))


if __name__ == "__main__":
	main()
