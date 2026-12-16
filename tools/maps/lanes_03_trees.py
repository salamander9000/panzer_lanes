#!/usr/bin/env python3
"""lanes_03 round 3 (task island-town-crushing, design/specs/destructible_scenery.md "Round 3"): forests as individual trees.

Own work, Python 3 stdlib only. The generator still builds a forest block as a few convex `look: tree` polygons (the layout, the plan checks and the drive grid
need an area); `convert()` turns the finished map into the round-3 data:

  * every forest polygon part inside the bounds disappears and its trees become individual obstacles (trunk box 0.5 / 0.9 m, `breakable.crush` tree_small |
    tree_large, `canopy_m`, `prop`, `scale`, `yaw_deg`, `group`). The positions are a Python port of the view's old `ForestPlan` (game/view/forest_plan.gd: a
    wall row of trees every 3.4 m along every edge that borders open ground + a jittered 5 m lattice, one global lattice so parts of a block share one wood),
    reading the same config (`data/view/world.json` map.kit.looks.forest); the hashes are our own (md5), the layout is deterministic;
  * every lone tree (belts, orchards, hedgerows, copses, garden trees, flank clumps) becomes a trunk box with a deliberate small / large class;
  * wall spans and fences get `breakable.crush`;
  * `tree_groups` (outline of each forest block, an AI hint) and `backdrop_forests` (view-only strips beyond the bounds) are added.

Everything else of the map is untouched.
"""

import hashlib
import json
import math
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]

TRUNK = {"tree_small": 0.5, "tree_large": 0.9}  # trunk box side (m), contract
SCALE_SMALL = (0.50, 0.62)  # drawn scale of a small tree (young tree / hedge / orchard), the large ones keep the old forest range
SCALE_LARGE = (0.85, 1.00)
TREE_H = 10.0  # nominal height of the kit trees (m); the sim height is TREE_H x scale
WALL_DEPTH_VAR = 0.5
PROBE = 0.6
SMALL_SHARE_WALL = 0.22  # share of small trees in the wall row of a forest edge (young trees at the edge)
SMALL_SHARE_LATTICE = 0.10  # share in the lattice (undergrowth)
RING_CLEAR_M = 2.5  # a forest tree's crown keeps this far from every objective ring (round 3b, critic: the forest north of Depot N reached over the ring)
BACKDROP_DEPTH = 24.0  # the view-only forest strip beyond the bounds (m)
WALL_CRUSH = {"vk_wall_stone_low": "wall_low", "vk_wall_brick_high": "wall_brick", "vk_wall_stone_high": "wall_reinforced", "wall_stone_low": "wall_low", "wall_stone_high": "wall_reinforced"}

# lone trees: id prefix -> (share small, props with weights). First match wins.
LONE_RULES = [
	("orchard_", 0.9, (("tree_oak", 1.0),)),
	("hedge_", 0.65, (("tree_oak", 0.5), ("tree_poplar", 0.3), ("tree_pine", 0.2))),
	("vil_", 0.8, (("tree_oak", 0.6), ("tree_poplar", 0.4))),
	("belt_", 0.2, (("tree_poplar", 0.6), ("tree_oak", 0.4))),
	("tree_grp_", 0.3, (("tree_oak", 0.4), ("tree_pine", 0.3), ("tree_poplar", 0.3))),
	("town_", 0.7, (("tree_oak", 0.6), ("tree_poplar", 0.4))),
	("", 0.3, (("tree_oak", 0.4), ("tree_pine", 0.3), ("tree_poplar", 0.3))),
]


def _cfg():
	w = json.loads((REPO / "data" / "view" / "world.json").read_text())
	return w["map"]["kit"]["looks"]["forest"]


CFG = _cfg()


def mix01(text):
	"""A stable 0..1 number from a string (md5: no shared state, no global RNG)."""
	h = hashlib.md5(text.encode()).digest()
	return int.from_bytes(h[:4], "big") / 4294967296.0


def pick_weighted(u, choices):
	t = 0.0
	for prop, w in choices:
		t += w
		if u < t:
			return prop
	return choices[-1][0]


def reach_of(prop):
	return float(CFG["canopy_reach_m"].get(prop, CFG["edge_inset_m"]))


# --------------------------------------------------------------------------------------------------------------
# the forest plan (port of game/view/forest_plan.gd)
# --------------------------------------------------------------------------------------------------------------
class Part:
	def __init__(self, oid, pts):
		self.id = oid
		self.pts = [(float(x), float(z)) for x, z in pts]
		n = len(self.pts)
		cx = sum(p[0] for p in self.pts) / n
		cz = sum(p[1] for p in self.pts) / n
		self.centroid = (cx, cz)
		self.normals = []
		for e in range(n):
			a, b = self.pts[e], self.pts[(e + 1) % n]
			dx, dz = b[0] - a[0], b[1] - a[1]
			ln = math.hypot(dx, dz) or 1.0
			nx, nz = dz / ln, -dx / ln
			if (cx - a[0]) * nx + (cz - a[1]) * nz > 0:  # outward normal
				nx, nz = -nx, -nz
			self.normals.append((nx, nz))
		self.x0, self.z0 = min(p[0] for p in self.pts), min(p[1] for p in self.pts)
		self.x1, self.z1 = max(p[0] for p in self.pts), max(p[1] for p in self.pts)

	def contains(self, p):
		for e, a in enumerate(self.pts):
			n = self.normals[e]
			if (p[0] - a[0]) * n[0] + (p[1] - a[1]) * n[1] > 0.0:
				return False
		return True


def _open(near, q):
	return any(o.contains(q) for o in near)


def _depth_ok(part, near, p, need):
	for e, a in enumerate(part.pts):
		n = part.normals[e]
		d = -((p[0] - a[0]) * n[0] + (p[1] - a[1]) * n[1])
		if d < need and not _open(near, (p[0] + n[0] * (d + PROBE), p[1] + n[1] * (d + PROBE))):
			return False
	return True


class Taken:
	"""The trees placed so far in 2 m cells (the gap holds across a shared edge)."""

	def __init__(self):
		self.cells = {}

	def free(self, p, gap):
		cx, cz = int(math.floor(p[0] / 2.0)), int(math.floor(p[1] / 2.0))
		for dx in (-1, 0, 1):
			for dz in (-1, 0, 1):
				for q in self.cells.get((cx + dx, cz + dz), ()):
					if math.hypot(q[0] - p[0], q[1] - p[1]) < gap:
						return False
		return True

	def add(self, p):
		self.cells.setdefault((int(math.floor(p[0] / 2.0)), int(math.floor(p[1] / 2.0))), []).append(p)


def tree_look(key, wall, prop_u=None, size_u=None, small_share=None):
	"""(crush class, prop, scale) of the forest tree with hash key `key`."""
	props = CFG["props"]
	prop = props[int((mix01(key + "p") if prop_u is None else prop_u) * len(props)) % len(props)]
	size = mix01(key + "s") if size_u is None else size_u
	share = small_share if small_share is not None else (SMALL_SHARE_WALL if wall else SMALL_SHARE_LATTICE)
	if mix01(key + "k") < share:
		return "tree_small", prop, SCALE_SMALL[0] + (SCALE_SMALL[1] - SCALE_SMALL[0]) * size
	return "tree_large", prop, SCALE_LARGE[0] + (SCALE_LARGE[1] - SCALE_LARGE[0]) * size


def plan_part(map_id, parts, index, taken):
	part = parts[index]
	near = [o for i, o in enumerate(parts) if i != index and not (o.x0 > part.x1 + PROBE + 0.5 or o.x1 < part.x0 - PROBE - 0.5 or o.z0 > part.z1 + PROBE + 0.5 or o.z1 < part.z0 - PROBE - 0.5)]
	out = []
	gap = float(CFG["min_gap_m"])
	step = float(CFG["edge_spacing_m"])
	jitter = float(CFG["jitter_m"])
	n = len(part.pts)
	for e in range(n):
		a, b = part.pts[e], part.pts[(e + 1) % n]
		ln = math.hypot(b[0] - a[0], b[1] - a[1])
		d = ((b[0] - a[0]) / max(ln, 1e-4), (b[1] - a[1]) / max(ln, 1e-4))
		inward = (-part.normals[e][0], -part.normals[e][1])
		count = max(int(round(ln / step)), 1)
		for k in range(count):
			key = "%s_%s_w%d_%d" % (map_id, part.id, e, k)
			along = (k + 0.5 + (mix01(key + "a") - 0.5) * 0.6) * ln / count
			cls, prop, scale = tree_look(key, True)
			depth = reach_of(prop) * scale * float(CFG.get("edge_reach_frac", 1.0)) + (mix01(key + "d") - 0.5) * WALL_DEPTH_VAR
			p = (a[0] + d[0] * along + inward[0] * depth, a[1] + d[1] * along + inward[1] * depth)
			if _open(near, (a[0] + d[0] * along - inward[0] * PROBE, a[1] + d[1] * along - inward[1] * PROBE)):
				continue
			if _depth_ok(part, near, p, depth - 0.5 * WALL_DEPTH_VAR - 0.05) and taken.free(p, gap):
				out.append((p, key, cls, prop, scale, True))
				taken.add(p)
	spacing = float(CFG["spacing_m"])
	band = float(CFG["edge_band_m"])
	for cx in range(int(math.floor(part.x0 / spacing)), int(math.ceil(part.x1 / spacing)) + 1):
		for cz in range(int(math.floor(part.z0 / spacing)), int(math.ceil(part.z1 / spacing)) + 1):
			key = "%s_f%d_%d" % (map_id, cx, cz)
			p = ((cx + 0.5 + (mix01(key + "x") - 0.5) * 2.0 * jitter / spacing) * spacing, (cz + 0.5 + (mix01(key + "z") - 0.5) * 2.0 * jitter / spacing) * spacing)
			if not part.contains(p) or not _depth_ok(part, near, p, band) or not taken.free(p, gap):
				continue
			cls, prop, scale = tree_look(key, False)
			out.append((p, key, cls, prop, scale, False))
			taken.add(p)
	if not out:  # a small part: one tree at its centre, so it is never bare
		key = "%s_%s_c" % (map_id, part.id)
		cls, prop, scale = tree_look(key, False)
		out.append((part.centroid, key, cls, prop, scale, False))
		taken.add(part.centroid)
	return out


def forest_spots(map_id, parts):
	"""[(part id, [(pos, key, crush, prop, scale, wall)])] for every forest part (file order)."""
	pp = [Part(i, pts) for i, pts in parts]
	taken = Taken()
	return [(p.id, plan_part(map_id, pp, i, taken)) for i, p in enumerate(pp)]


# --------------------------------------------------------------------------------------------------------------
# obstacles
# --------------------------------------------------------------------------------------------------------------
def tree_obstacle(oid, pos, crush, prop, scale, yaw_deg, group=None):
	"""One tree obstacle (the round-3 contract)."""
	scale = round(scale, 2)
	canopy = round(2.0 * reach_of(prop) * scale, 1)
	br = {"kind": "tree", "crush": crush, "canopy_m": max(canopy, 1.0), "prop": prop, "scale": scale, "yaw_deg": round(yaw_deg, 1)}
	if group:
		br["group"] = group
	t = TRUNK[crush]
	return {"id": oid, "kind": "box", "height": "high", "height_m": round(TREE_H * scale, 1), "look": "tree", "center": [round(pos[0], 1), round(pos[1], 1)], "size": [t, t], "heading_deg": 0,
		"breakable": br}


def lone_tree(o):
	"""A round-3 tree for the old 2 x 2 m lone tree `o` (same id, same centre)."""
	oid = o["id"]
	for prefix, share, props in LONE_RULES:
		if oid.startswith(prefix):
			break
	key = "lone_" + oid
	cls = "tree_small" if mix01(key + "k") < share else "tree_large"
	prop = pick_weighted(mix01(key + "p"), props)
	lo, hi = SCALE_SMALL if cls == "tree_small" else SCALE_LARGE
	scale = lo + (hi - lo) * mix01(key + "s")
	return tree_obstacle(oid, o["center"], cls, prop, scale, mix01(key + "y") * 360.0)


def outline(parts_pts):
	"""The boundary of a block made of convex parts that share edges: edges that appear twice (opposite direction) cancel; returns the longest loop (points)."""
	edges = {}
	for pts in parts_pts:
		n = len(pts)
		for i in range(n):
			a, b = tuple(pts[i]), tuple(pts[(i + 1) % n])
			if edges.pop((b, a), None) is None:
				edges[(a, b)] = True
	nxt = {}
	for a, b in edges:
		nxt.setdefault(a, []).append(b)
	loops, used = [], set()
	for a, b in sorted(edges):
		if (a, b) in used:
			continue
		loop, cur, nx = [a], a, b
		while (cur, nx) not in used:
			used.add((cur, nx))
			loop.append(nx)
			cur = nx
			c = [q for q in nxt.get(cur, []) if (cur, q) not in used]
			if not c:
				break
			nx = c[0]
		if len(loop) > 3 and loop[0] == loop[-1]:
			loops.append(loop[:-1])
	loops.sort(key=lambda lp: -len(lp))
	return loops


def convert(m, forests, bounds, map_id="lanes_03"):
	"""The round-3 map for the generator's map dict `m` (a new dict; `m` is not changed). `forests` = {group id: {"parts": [obstacle ids], "polys": [pts]}}.
	Returns (map, stats)."""
	group_of = {}
	for gid, g in forests.items():
		for pid in g["parts"]:
			group_of[pid] = gid
	parts = [(o["id"], o["points"]) for o in m["obstacles"] if o.get("look") == "forest"]
	spots = {pid: sp for pid, sp in forest_spots(map_id, parts)}
	rings = [(o["pos"][0], o["pos"][1], float(o["radius_m"])) for o in m.get("objectives", []) if o.get("radius_m")]
	out_obs, stats = [], {"forest_small": 0, "forest_large": 0, "lone_small": 0, "lone_large": 0, "walls": 0, "fences": 0}
	counters = {}
	for o in m["obstacles"]:
		look = o.get("look")
		if look == "forest":
			gid = group_of.get(o["id"], o["id"])
			short = gid[len("forest_"):] if gid.startswith("forest_") else gid
			for pos, key, cls, prop, scale, wall in spots[o["id"]]:
				cano = 2.0 * reach_of(prop) * scale
				if any(math.hypot(pos[0] - ox, pos[1] - oz) < orad + cano / 2.0 + RING_CLEAR_M for ox, oz, orad in rings):
					stats["ring_culled"] = stats.get("ring_culled", 0) + 1  # the crown would reach over an objective ring: 2.5 m of clear ground round every ring
					continue
				k = counters.get(gid, 0) + 1
				counters[gid] = k
				t = tree_obstacle("tree_%s_%04d" % (short, k), pos, cls, prop, scale, mix01(key + "y") * 360.0, gid)
				out_obs.append(t)
				stats["forest_" + ("small" if cls == "tree_small" else "large")] += 1
		elif look == "tree" and o["kind"] == "box":
			t = lone_tree(o)
			out_obs.append(t)
			stats["lone_" + ("small" if t["breakable"]["crush"] == "tree_small" else "large")] += 1
		elif look == "wall" and o.get("breakable", {}).get("kind") == "wall":
			br = dict(o["breakable"])
			br["crush"] = WALL_CRUSH.get(o.get("prop", ""), "wall_reinforced")
			out_obs.append(dict(o, breakable=br))
			stats["walls"] += 1
		elif look == "fence" and o.get("breakable", {}).get("kind") == "fence":
			out_obs.append(dict(o, breakable=dict(o["breakable"], crush="fence")))
			stats["fences"] += 1
		else:
			out_obs.append(o)
	res = dict(m)
	res["obstacles"] = out_obs
	groups = []
	for gid, g in sorted(forests.items()):
		for k, lp in enumerate(outline(g["polys"])):
			groups.append({"id": gid if k == 0 else "%s_%d" % (gid, k + 1), "points": [[round(x, 1), round(z, 1)] for x, z in lp]})
	res["tree_groups"] = groups
	res["backdrop_forests"] = backdrop(bounds)
	return res, stats


def backdrop(bounds):
	"""Four convex strips of forest beyond the bounds (view-only): north and south span the full width + the corners, east and west the height."""
	(x0, z0), (x1, z1) = bounds
	d = BACKDROP_DEPTH
	return [
		{"id": "backdrop_n", "points": [[x0 - d, z0 - d], [x1 + d, z0 - d], [x1 + d, z0], [x0 - d, z0]]},
		{"id": "backdrop_s", "points": [[x0 - d, z1], [x1 + d, z1], [x1 + d, z1 + d], [x0 - d, z1 + d]]},
		{"id": "backdrop_w", "points": [[x0 - d, z0], [x0, z0], [x0, z1], [x0 - d, z1]]},
		{"id": "backdrop_e", "points": [[x1, z0], [x1 + d, z0], [x1 + d, z1], [x1, z1]]},
	]
