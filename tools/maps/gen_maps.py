#!/usr/bin/env python3
"""Generate the greybox maps front_01, lanes_01, lanes_02, lanes_03 (hosted from lanes_03.py) and skirmish_01 (data/maps/*.json).

Own work, Python 3 stdlib only. The JSONs are GENERATED: edit this file, not them.

Both maps are point-symmetric about the origin. Only the west half (team 0) is authored; the generator adds the
twin of every item at (-x, -z) (heading + 180, polys negated, team 0 <-> 1, id tokens w<->e and n<->s swapped).
Items that map onto themselves (lanes, the bridge deck) are authored once (mirror=False).
Then a set of checks runs and the script exits 1 with every problem listed when one fails.

After writing into data/maps it bakes the terrain splat of the written maps (tools/bake_splat.sh -> assets/maps/splat/<id>.res; the game
loads these instead of rasterising at map load): commit them with the maps. `--no-bake` skips it (then run tools/bake_splat.sh yourself).

Usage: python3 tools/maps/gen_maps.py [--out DIR] [--only front_01|lanes_01|lanes_02|lanes_03|skirmish_01] [--no-bake]
"""

import argparse
import json
import math
import random
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SEED = 20261130
SWAP = {"n": "s", "s": "n", "e": "w", "w": "e"}


# --------------------------------------------------------------------------------------------------------------
# small helpers
# --------------------------------------------------------------------------------------------------------------
def r1(v):
	"""Round to 0.1 m and never return -0.0."""
	x = round(float(v), 1)
	return 0.0 if x == 0 else x


def num(v):
	"""JSON number: whole values as ints, others rounded to 0.1."""
	x = r1(v)
	return int(x) if x == int(x) else x


def jsonable(v):
	if isinstance(v, bool) or v is None or isinstance(v, str):
		return v
	if isinstance(v, (int, float)):
		return num(v)
	if isinstance(v, (list, tuple)):
		return [jsonable(x) for x in v]
	if isinstance(v, dict):
		return {k: (x if k == "heal_frac_s" else round(float(x), 2) if k == "scale" and isinstance(x, (int, float)) else jsonable(x)) for k, x in v.items()}  # tree `scale` keeps 0.01
	raise TypeError(type(v))


def line(d):
	return json.dumps(jsonable(d), ensure_ascii=False)


def swap_id(s):
	"""w<->e and n<->s on id tokens (`depot_w_n` -> `depot_e_s`, `river_n1` -> `river_s1`)."""
	out = []
	for t in s.split("_"):
		m = re.fullmatch(r"([nsew])(\d*)", t)
		if m:
			t = SWAP[m.group(1)] + m.group(2)
		out.append(t)
	return "_".join(out)


def swap_label(s):
	if s.endswith(" N"):
		return s[:-2] + " S"
	if s.endswith(" S"):
		return s[:-2] + " N"
	return s


def norm_heading(h):
	h = h % 360.0
	if h > 180.0:
		h -= 360.0
	return r1(h)


def box_poly(c, size, heading_deg):
	"""Corners of a box. Heading clockwise from north; width along the right axis, depth along forward."""
	h = math.radians(heading_deg)
	right = (math.cos(h), math.sin(h))
	fwd = (math.sin(h), -math.cos(h))
	hw, hd = size[0] / 2.0, size[1] / 2.0
	pts = []
	for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
		pts.append((c[0] + right[0] * sx * hw + fwd[0] * sy * hd, c[1] + right[1] * sx * hw + fwd[1] * sy * hd))
	return pts


def poly_of(o):
	if o["kind"] == "box":
		return box_poly(o["center"], o["size"], o["heading_deg"])
	return [tuple(p) for p in o["points"]]


def cross(o, a, b):
	return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def is_convex(pts):
	n = len(pts)
	if n < 3:
		return False
	sign = 0
	for i in range(n):
		c = cross(pts[i], pts[(i + 1) % n], pts[(i + 2) % n])
		if abs(c) < 1e-9:
			continue
		s = 1 if c > 0 else -1
		if sign == 0:
			sign = s
		elif s != sign:
			return False
	return sign != 0


def point_in_convex(p, pts):
	n = len(pts)
	sign = 0
	for i in range(n):
		c = cross(pts[i], pts[(i + 1) % n], p)
		if abs(c) < 1e-9:
			continue
		s = 1 if c > 0 else -1
		if sign == 0:
			sign = s
		elif s != sign:
			return False
	return True


def pt_seg_dist(p, a, b):
	dx, dz = b[0] - a[0], b[1] - a[1]
	l2 = dx * dx + dz * dz
	if l2 == 0:
		return math.hypot(p[0] - a[0], p[1] - a[1])
	t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2))
	return math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dz))


def seg_intersect(a, b, c, d):
	d1, d2 = cross(a, b, c), cross(a, b, d)
	d3, d4 = cross(c, d, a), cross(c, d, b)
	return ((d1 > 0) != (d2 > 0)) and ((d3 > 0) != (d4 > 0)) and d1 != 0 and d2 != 0 and d3 != 0 and d4 != 0


def seg_seg_dist(a, b, c, d):
	if seg_intersect(a, b, c, d):
		return 0.0
	return min(pt_seg_dist(a, c, d), pt_seg_dist(b, c, d), pt_seg_dist(c, a, b), pt_seg_dist(d, a, b))


def poly_overlap(a, b, eps=1e-7):
	"""True if two convex polygons overlap with positive area (touching is not overlap)."""
	for poly in (a, b):
		n = len(poly)
		for i in range(n):
			p, q = poly[i], poly[(i + 1) % n]
			ax, az = -(q[1] - p[1]), q[0] - p[0]
			ln = math.hypot(ax, az)
			if ln == 0:
				continue
			ax, az = ax / ln, az / ln
			pa = [ax * v[0] + az * v[1] for v in a]
			pb = [ax * v[0] + az * v[1] for v in b]
			if max(pa) <= min(pb) + eps or max(pb) <= min(pa) + eps:
				return False
	return True


def poly_dist(a, b):
	if poly_overlap(a, b):
		return 0.0
	d = math.inf
	na, nb = len(a), len(b)
	for i in range(na):
		for j in range(nb):
			d = min(d, seg_seg_dist(a[i], a[(i + 1) % na], b[j], b[(j + 1) % nb]))
	return d


def bbox(poly):
	xs = [p[0] for p in poly]
	zs = [p[1] for p in poly]
	return min(xs), min(zs), max(xs), max(zs)


def bbox_gap(a, b):
	ax0, az0, ax1, az1 = bbox(a)
	bx0, bz0, bx1, bz1 = bbox(b)
	return max(bx0 - ax1, ax0 - bx1, bz0 - az1, az0 - bz1, 0.0)


def poly_dist_fast(a, b, limit):
	"""poly_dist, but returns a large value early when the bounding boxes are further than `limit` apart."""
	if bbox_gap(a, b) > limit:
		return limit + 1.0
	return poly_dist(a, b)


def pt_poly_dist(p, poly):
	if point_in_convex(p, poly):
		return 0.0
	n = len(poly)
	return min(pt_seg_dist(p, poly[i], poly[(i + 1) % n]) for i in range(n))


def polyline_poly_dist(pts, poly):
	for p in pts:
		if point_in_convex(p, poly):
			return 0.0
	d = math.inf
	n = len(poly)
	for i in range(len(pts) - 1):
		for j in range(n):
			d = min(d, seg_seg_dist(pts[i], pts[i + 1], poly[j], poly[(j + 1) % n]))
	return d


# --------------------------------------------------------------------------------------------------------------
# builder
# --------------------------------------------------------------------------------------------------------------
class Item:
	def __init__(self, cat, d, owner=None, tree=False):
		self.cat = cat  # "obstacle" | "ground" | "objective"
		self.d = d
		self.owner = owner
		self.tree = tree


def mirror_shape(d):
	m = dict(d)
	if d.get("kind") == "box":
		m["center"] = [r1(-d["center"][0]), r1(-d["center"][1])]
		m["heading_deg"] = norm_heading(d["heading_deg"] + 180.0)
	elif d.get("kind") == "poly":
		m["points"] = [[r1(-p[0]), r1(-p[1])] for p in d["points"]]
	return m


class MapBuilder:
	tree_box = 2.0  # a tree's hit box: a 2 x 2 m axis-aligned square (David 2026-12-08: the 4 x 4 m rotated boxes blocked more than the trunk)
	tree_gap = 9.0  # least distance (m) between two tree centres; a builder may set a smaller one (lanes_03 copses: 6 m)

	def __init__(self, map_id, name, bmin, bmax, note, team_size=5):
		self.id, self.name, self.note = map_id, name, note
		self.team_size = team_size  # seats per team the map is made for (the shop caps table is chosen by it)
		self.bounds = (list(bmin), list(bmax))
		self.items = []  # Item, authored + twins in authoring order
		self.lanes = []
		self.starts = {}
		self.free_starts = set()  # scenarios that are deliberately not mirror images
		self.nudges = []
		self.culled = 0
		self.rng = random.Random(SEED)

	# -- items ---------------------------------------------------------------------------------------------
	def _add(self, cat, d, owner, tree, mirror):
		self.items.append(Item(cat, d, owner, tree))
		if mirror:
			t = dict(d)
			t["id"] = swap_id(d["id"])
			if t["id"] == d["id"]:
				raise ValueError("mirror=True but id %s has no w/e/n/s token" % d["id"])
			if cat != "objective":
				t = mirror_shape(t)
				t["id"] = swap_id(d["id"])
			else:
				t["pos"] = [r1(-d["pos"][0]), r1(-d["pos"][1])]
				if d["team"] is not None:
					t["team"] = 1 - d["team"]
				t["label"] = swap_label(d["label"])
			self.items.append(Item(cat, t, swap_id(owner) if owner else None, tree))

	@staticmethod
	def _shape_box(x, z, w, d, h=0.0):
		return {"kind": "box", "center": [r1(x), r1(z)], "size": [r1(w), r1(d)], "heading_deg": r1(h)}

	def _obstacle(self, oid, look, shape, height, height_m, terrain=None):
		d = {"id": oid, "kind": shape["kind"]}
		if terrain and terrain != "obstacle":
			d["terrain"] = terrain
		if height is not None:
			d["height"] = height
			d["height_m"] = r1(height_m)
		d["look"] = look
		for k, v in shape.items():
			if k != "kind":
				d[k] = v
		return d

	def box(self, oid, look, x, z, w, d, h=0.0, height="high", height_m=5.0, terrain=None, owner=None,
			mirror=True, tree=False):
		self._add("obstacle", self._obstacle(oid, look, self._shape_box(x, z, w, d, h), height, height_m, terrain),
			owner, tree, mirror)

	def poly(self, oid, look, pts, height="high", height_m=5.0, terrain=None, owner=None, mirror=True):
		shape = {"kind": "poly", "points": [[r1(p[0]), r1(p[1])] for p in pts]}
		self._add("obstacle", self._obstacle(oid, look, shape, height, height_m, terrain), owner, False, mirror)

	def water(self, oid, look, x, z, w, d, mirror=True):
		self.box(oid, look, x, z, w, d, 0.0, height=None, height_m=0.0, terrain="water", mirror=mirror)

	def ground(self, oid, look, x, z, w, d, h=0.0, mirror=True):
		sh = self._shape_box(x, z, w, d, h)
		g = {"id": oid, "look": look, "kind": "box", "center": sh["center"], "size": sh["size"],
			"heading_deg": sh["heading_deg"]}
		self._add("ground", g, None, False, mirror)

	def objective(self, oid, kind, team, x, z, radius, label, heal=None, mirror=True):
		d = {"id": oid, "kind": kind, "team": team, "pos": [r1(x), r1(z)], "radius_m": r1(radius), "label": label}
		if heal is not None:
			d["heal_frac_s"] = heal
		self._add("objective", d, None, False, mirror)

	def lane(self, lid, name, pts, width=12.0):
		self.lanes.append({"id": lid, "name": name, "points": [[r1(p[0]), r1(p[1])] for p in pts],
			"width_m": r1(width)})

	def start(self, scenario, team, x, z, heading):
		self.starts.setdefault(scenario, []).append({"team": team, "pos": [r1(x), r1(z)], "heading_deg": r1(heading)})

	def nudge(self, text):
		self.nudges.append(text)

	# -- queries used while placing trees ------------------------------------------------------------------
	def items_of(self, cat):
		return [i for i in self.items if i.cat == cat]

	def tree_ok(self, x, z, h):
		poly = box_poly((x, z), (self.tree_box, self.tree_box), 0.0)
		b0, b1 = self.bounds
		for px, pz in poly:
			if px < b0[0] + 4 or px > b1[0] - 4 or pz < b0[1] + 4 or pz > b1[1] - 4:
				return False
		for ln in self.lanes:
			if polyline_poly_dist([tuple(p) for p in ln["points"]], poly) < 10.0:
				return False
		for it in self.items_of("obstacle"):
			if it.tree:
				if math.hypot(it.d["center"][0] - x, it.d["center"][1] - z) < self.tree_gap:
					return False
				continue
			if poly_dist_fast(poly, poly_of(it.d), 6.0) < 6.0:
				return False
		for it in self.items_of("objective"):
			if math.hypot(it.d["pos"][0] - x, it.d["pos"][1] - z) < it.d["radius_m"] + 3.0:
				return False
		return True

	def tree(self, tid, x, z, h):
		x, z, h = r1(x), r1(z), r1(h)
		if not self.tree_ok(x, z, h):
			self.culled += 1
			return False
		self.box(tid, "tree", x, z, self.tree_box, self.tree_box, 0.0, height="high", height_m=10.0, tree=True)
		return True

	def wood(self, prefix, x0, x1, z0, z1, blobs, blob_r, spacing=11.0):
		"""Hex lattice of trees (jittered +-0.8 m) kept only inside the blob discs: dense patches with paths between."""
		n = 0
		dz = spacing * 0.866
		j = 0
		z = z0
		while z <= z1:
			x = x0 + (spacing / 2.0 if j % 2 else 0.0)
			while x <= x1:
				jx, jz, jh = self.rng.uniform(-0.8, 0.8), self.rng.uniform(-0.8, 0.8), self.rng.uniform(0, 90)
				if any(math.hypot(x - bx, z - bz) <= blob_r for bx, bz in blobs):
					if self.tree("%s_%02d" % (prefix, n + 1), x + jx, z + jz, jh):
						n += 1
				x += spacing
			z += dz
			j += 1
		return n

	def copse(self, prefix, cx, cz, count, spacing=11.0):
		ring = [(0, 0), (1, 0), (-1, 0), (0.5, 0.866), (-0.5, -0.866), (0.5, -0.866), (-0.5, 0.866)]
		n = 0
		for ox, oz in ring[:count]:
			jx, jz, jh = self.rng.uniform(-0.8, 0.8), self.rng.uniform(-0.8, 0.8), self.rng.uniform(0, 90)
			if self.tree("%s_%02d" % (prefix, n + 1), cx + ox * spacing + jx, cz + oz * spacing + jz, jh):
				n += 1
		return n

	# -- output --------------------------------------------------------------------------------------------
	def result(self):
		return {
			"id": self.id, "name": self.name, "bounds": {"min": self.bounds[0], "max": self.bounds[1]},
			"team_size": self.team_size, "lanes": self.lanes,
			"ground": [i.d for i in self.items_of("ground")],
			"obstacles": [i.d for i in self.items_of("obstacle")],
			"objectives": [i.d for i in self.items_of("objective")],
			"starts": self.starts, "source": "estimated", "note": self.note,
		}

	def owners(self):
		return {i.d["id"]: i.owner for i in self.items_of("obstacle") if i.owner}

	def trees(self):
		return {i.d["id"] for i in self.items_of("obstacle") if i.tree}


def serialise(m):
	"""Pretty, stable JSON: one obstacle / lane / objective / start per line (like duel_arena.json)."""
	out = ["{", '  "id": %s,' % json.dumps(m["id"]), '  "name": %s,' % json.dumps(m["name"], ensure_ascii=False),
		'  "bounds": %s,' % line(m["bounds"]), '  "team_size": %d,' % m["team_size"]]
	for key in ("lanes", "ground", "obstacles", "objectives"):
		if not m[key]:
			out.append('  "%s": [],' % key)
			continue
		out.append('  "%s": [' % key)
		for i, o in enumerate(m[key]):
			out.append("    " + line(o) + ("," if i < len(m[key]) - 1 else ""))
		out.append("  ],")
	if m.get("dressing"):  # view-only decorative props (lanes_03 villages): one per line
		out.append('  "dressing": [')
		for i, o in enumerate(m["dressing"]):
			out.append("    " + line(o) + ("," if i < len(m["dressing"]) - 1 else ""))
		out.append("  ],")
	for key in ("tree_groups", "backdrop_forests"):  # round 3 (lanes_03): outlines of the forest blocks (AI hint) and the view-only forest beyond the bounds
		if m.get(key):
			out.append('  "%s": [' % key)
			for i, o in enumerate(m[key]):
				out.append("    " + line(o) + ("," if i < len(m[key]) - 1 else ""))
			out.append("  ],")
	out.append('  "starts": {')
	names = list(m["starts"].keys())
	for si, name in enumerate(names):
		out.append('    "%s": [' % name)
		for i, s in enumerate(m["starts"][name]):
			out.append("      " + line(s) + ("," if i < len(m["starts"][name]) - 1 else ""))
		out.append("    ]" + ("," if si < len(names) - 1 else ""))
	out.append("  },")
	out.append('  "source": %s,' % json.dumps(m["source"]))
	out.append('  "note": %s' % json.dumps(m["note"], ensure_ascii=False))
	out.append("}")
	return "\n".join(out) + "\n"


# --------------------------------------------------------------------------------------------------------------
# checks
# --------------------------------------------------------------------------------------------------------------
def same_poly(a, b, tol=0.15):
	if len(a) != len(b):
		return False
	for p in a:
		if not any(math.hypot(p[0] - q[0], p[1] - q[1]) <= tol for q in b):
			return False
	return True


def run_checks(bld, extra_corridors=(), hull=(3.0, 6.0), min_gap=None, min_place_gap=None, min_drive=None):
	"""Return a list of problem strings (empty = all good)."""
	m = bld.result()
	errs = []
	b0, b1 = m["bounds"]["min"], m["bounds"]["max"]
	owners, trees = bld.owners(), bld.trees()
	obs = m["obstacles"]
	ground = m["ground"]
	objs = m["objectives"]

	def terrain(o):
		return o.get("terrain", "obstacle")

	# unique ids per array
	for key in ("lanes", "ground", "obstacles", "objectives"):
		seen = set()
		for o in m[key]:
			if o["id"] in seen:
				errs.append("duplicate id %s in %s" % (o["id"], key))
			seen.add(o["id"])
	for o in obs:
		if o["id"].startswith("wreck_"):
			errs.append("obstacle id %s starts with wreck_" % o["id"])
		t = terrain(o)
		if t == "water" and ("height" in o or "height_m" in o):
			errs.append("water %s must not have height keys" % o["id"])
		if t == "cliff" and not (o.get("height") == "high" and o.get("height_m", 0) > 0):
			errs.append("cliff %s needs height high + height_m > 0" % o["id"])
		if t == "obstacle" and o.get("height") not in ("low", "high"):
			errs.append("obstacle %s needs height low/high" % o["id"])

	# convexity
	for o in obs + ground:
		if not is_convex(poly_of(o)):
			errs.append("%s is not convex" % o["id"])

	# inside bounds
	def inside(p):
		return b0[0] <= p[0] <= b1[0] and b0[1] <= p[1] <= b1[1]

	for o in obs + ground:
		for p in poly_of(o):
			if not inside(p):
				errs.append("%s has a corner outside the bounds: %s" % (o["id"], p))
				break
	for ln in m["lanes"]:
		for p in ln["points"]:
			if not inside(p):
				errs.append("lane %s point outside the bounds: %s" % (ln["id"], p))
	for ob in objs:
		x, z, r = ob["pos"][0], ob["pos"][1], ob["radius_m"]
		if not (b0[0] <= x - r and x + r <= b1[0] and b0[1] <= z - r and z + r <= b1[1]):
			errs.append("objective %s ring leaves the bounds" % ob["id"])
	for name, seats in m["starts"].items():
		for s in seats:
			if not inside(s["pos"]):
				errs.append("start %s team %d outside the bounds" % (name, s["team"]))

	# point symmetry
	def neg_pts(poly):
		return [(-p[0], -p[1]) for p in poly]

	asym = getattr(bld, "asym_ids", ())  # ids authored per half (RBuilder.asym()): exempt from this check only
	for key in ("obstacles", "ground"):
		by_id = {o["id"]: o for o in m[key]}
		for o in m[key]:
			tid = swap_id(o["id"])
			if o["id"] in asym or tid in asym:
				continue
			t = by_id.get(tid)
			if t is None:
				errs.append("symmetry: %s has no twin %s" % (o["id"], tid))
				continue
			for k in ("kind", "terrain", "look", "height", "height_m"):
				if o.get(k) != t.get(k):
					errs.append("symmetry: %s / %s differ in %s" % (o["id"], tid, k))
			if o["kind"] == "box" and o["size"] != t["size"]:
				errs.append("symmetry: %s / %s differ in size" % (o["id"], tid))
			if not same_poly(neg_pts(poly_of(o)), poly_of(t)):
				errs.append("symmetry: %s is not the point mirror of %s" % (tid, o["id"]))
	by_id = {o["id"]: o for o in objs}
	for o in objs:
		t = by_id.get(swap_id(o["id"]))
		if t is None:
			errs.append("symmetry: objective %s has no twin" % o["id"])
			continue
		if (t["kind"], t["radius_m"], t.get("heal_frac_s")) != (o["kind"], o["radius_m"], o.get("heal_frac_s")):
			errs.append("symmetry: objectives %s / %s differ" % (o["id"], t["id"]))
		if t["team"] != (None if o["team"] is None else 1 - o["team"]):
			errs.append("symmetry: objectives %s / %s teams are not swapped" % (o["id"], t["id"]))
		if abs(t["pos"][0] + o["pos"][0]) > 0.15 or abs(t["pos"][1] + o["pos"][1]) > 0.15:
			errs.append("symmetry: objective %s is not the point mirror of %s" % (t["id"], o["id"]))
	lanes = {ln["id"]: ln for ln in m["lanes"]}
	# lanes: the set of lanes maps onto itself (a lane onto itself or onto its twin, possibly reversed)
	for ln in m["lanes"]:
		neg = [(-p[0], -p[1]) for p in ln["points"]]
		ok = False
		for other in m["lanes"]:
			for pts in (other["points"], list(reversed(other["points"]))):
				if len(pts) == len(neg) and all(abs(a[0] - b[0]) <= 0.15 and abs(a[1] - b[1]) <= 0.15
						for a, b in zip(neg, pts)) and other["width_m"] == ln["width_m"]:
					ok = True
		if not ok:
			errs.append("symmetry: lane %s has no point-mirror lane" % ln["id"])
	for name, seats in m["starts"].items():
		if name in bld.free_starts:
			continue
		t0 = [s for s in seats if s["team"] == 0]
		t1 = [s for s in seats if s["team"] == 1]
		if len(t0) != len(t1):
			errs.append("symmetry: start %s has unequal seats" % name)
			continue
		for a, b in zip(t0, t1):
			if abs(a["pos"][0] + b["pos"][0]) > 0.15 or abs(a["pos"][1] + b["pos"][1]) > 0.15 \
					or abs(norm_heading(a["heading_deg"] + 180.0) - norm_heading(b["heading_deg"])) > 0.15:
				errs.append("symmetry: start %s is not mirrored (%s vs %s)" % (name, a, b))

	# no two obstacles overlap (rails over the river edge are allowed)
	polys = [(o, poly_of(o)) for o in obs]
	for i in range(len(polys)):
		for j in range(i + 1, len(polys)):
			a, pa = polys[i]
			b, pb = polys[j]
			look_pair = {a.get("look"), b.get("look")}
			if "bridge_rail" in look_pair and ("water" in (terrain(a), terrain(b))):
				continue
			if bbox_gap(pa, pb) > 0:
				continue
			if poly_overlap(pa, pb):
				errs.append("overlap: %s and %s" % (a["id"], b["id"]))

	# lane clearance: lane half-width + 3 m from every obstacle (water and bridge rails excepted)
	for ln in m["lanes"]:
		need = ln["width_m"] / 2.0 + 3.0
		pts = [tuple(p) for p in ln["points"]]
		for o, po in polys:
			if terrain(o) == "water" or o.get("look") == "bridge_rail":
				continue
			lx0, lz0, lx1, lz1 = min(p[0] for p in pts), min(p[1] for p in pts), max(p[0] for p in pts), max(
				p[1] for p in pts)
			bx0, bz0, bx1, bz1 = bbox(po)
			if bx0 > lx1 + need or bx1 < lx0 - need or bz0 > lz1 + need or bz1 < lz0 - need:
				continue
			d = polyline_poly_dist(pts, po)
			if d < need - 1e-6:
				errs.append("lane %s: %s is %.1f m from the centre line (need >= %.1f)" % (ln["id"], o["id"], d, need))

	# lane centre lines cross water only at fords / the bridge
	waters = [(o["id"], poly_of(o)) for o in obs if terrain(o) == "water"]
	for ln in m["lanes"]:
		pts = ln["points"]
		for i in range(len(pts) - 1):
			a, b = pts[i], pts[i + 1]
			ln_len = math.hypot(b[0] - a[0], b[1] - a[1])
			steps = max(1, int(ln_len / 0.25))
			for k in range(steps + 1):
				p = (a[0] + (b[0] - a[0]) * k / steps, a[1] + (b[1] - a[1]) * k / steps)
				hit = [wid for wid, wp in waters if point_in_convex(p, wp)]
				if hit:
					errs.append("lane %s runs through water %s near (%.1f, %.1f)" % (ln["id"], hit[0], p[0], p[1]))
					break

	# start hulls clear of obstacles and water (0.5 m margin) and not in a tree
	for name, seats in m["starts"].items():
		for s in seats:
			hp = box_poly(s["pos"], hull, s["heading_deg"])
			for o, po in polys:
				d = poly_dist_fast(hp, po, 0.5)
				if d < 0.5:
					errs.append("start %s team %d: hull is %.1f m from %s" % (name, s["team"], d, o["id"]))

	# objective rings: no foreign obstacle inside (own building and decor excepted)
	for ob in objs:
		for o, po in polys:
			if terrain(o) == "water" or o.get("look") == "bridge_rail":
				continue
			if owners.get(o["id"]) == ob["id"]:
				continue
			d = pt_poly_dist(tuple(ob["pos"]), po)
			if d < ob["radius_m"]:
				errs.append("objective %s (r %.0f) ring contains %s (%.1f m away)" % (ob["id"], ob["radius_m"],
					o["id"], d))

	# trees: spacing
	tl = [o for o in obs if o["id"] in trees]
	for i in range(len(tl)):
		for j in range(i + 1, len(tl)):
			d = math.hypot(tl[i]["center"][0] - tl[j]["center"][0], tl[i]["center"][1] - tl[j]["center"][1])
			if d < bld.tree_gap - 1e-6:
				errs.append("trees %s and %s only %.1f m apart" % (tl[i]["id"], tl[j]["id"], d))

	# open maps (skirmish_01): every gap between two obstacles lets a tank through, and the seats stand apart
	if min_gap is not None:
		for i in range(len(polys)):
			for j in range(i + 1, len(polys)):
				a, pa = polys[i]
				b, pb = polys[j]
				d = poly_dist_fast(pa, pb, min_gap)
				if d < min_gap - 1e-6:
					errs.append("gap: %s and %s only %.1f m apart (need >= %.1f)" % (a["id"], b["id"], d, min_gap))
	if min_place_gap is not None:
		for name, seats in m["starts"].items():
			for i in range(len(seats)):
				for j in range(i + 1, len(seats)):
					a, b = seats[i], seats[j]
					d = math.hypot(a["pos"][0] - b["pos"][0], a["pos"][1] - b["pos"][1])
					if d < min_place_gap - 1e-6:
						errs.append("start %s: places %d / %d only %.1f m apart (need >= %.1f)" % (name, i, j, d,
							min_place_gap))

	# open maps: from every start place a straight drive along its heading is free of obstacles (low walls too) for min_drive metres,
	# in a corridor 4 m wide (a tank holding W after the spawn does not jam)
	if min_drive is not None:
		for name, seats in m["starts"].items():
			for s in seats:
				h = math.radians(s["heading_deg"])
				reach = min_drive + hull[1] / 2.0   # the tank's nose is half a hull length ahead of the place
				c = (s["pos"][0] + math.sin(h) * reach / 2.0, s["pos"][1] - math.cos(h) * reach / 2.0)
				lane = box_poly(c, (4.0, reach), s["heading_deg"])
				for o, po in polys:
					if poly_overlap(lane, po):
						errs.append("start %s team %d at %s: %s blocks the straight drive (need >= %.0f m clear)" % (
							name, s["team"], tuple(s["pos"]), o["id"], min_drive))
						break

	# canyon corridors
	by = {o["id"]: o for o in obs}
	for a, bb in extra_corridors:
		for aid, bid in ((a, bb), (swap_id(a), swap_id(bb))):
			if aid not in by or bid not in by:
				errs.append("corridor: %s / %s missing" % (aid, bid))
				continue
			d = poly_dist(poly_of(by[aid]), poly_of(by[bid]))
			if d < 18.0:
				errs.append("corridor %s / %s only %.1f m wide (need >= 18)" % (aid, bid, d))
	return errs


# --------------------------------------------------------------------------------------------------------------
# front_01
# --------------------------------------------------------------------------------------------------------------
FRONT_NOTE = (
	"Greybox, 900 x 600 m, 8v8-10v10, all values estimated. Point-symmetric about the origin: every item has a twin "
	"at (-x, -z) (heading + 180, teams swapped, ids w<->e and n<->s), so the west half is team 0's and the east half "
	"is its mirror; the three lanes (north road, centre bridge, south hedgerow) are authored whole. A river at x = 0 "
	"splits the map: tanks cross only at the centre bridge or the two fords (water blocks tanks, not shells or sight). "
	"Cover idea: the lane edges stay open for long shots; low walls (movement only, ADR 0032) and houses sit 15+ m off the roads, woods "
	"(dense tree patches) and village houses break sight, a cliff canyon (NW / SE) and a ridge with a pass (SW / NE) "
	"give hidden flanks between the lanes, rock outcrops guard the fords. The `free_roam` start is deliberately "
	"asymmetric. Generated by tools/maps/gen_maps.py: edit the generator, not this file."
)


def build_front_01():
	b = MapBuilder("front_01", "Front 01 (8v8-10v10, greybox)", (-450, -300), (450, 300), FRONT_NOTE, team_size=10)

	# lanes (authored whole)
	b.lane("lane_north", "North road", [(-380, 0), (-300, -200), (300, -200), (380, 0)])
	b.lane("lane_centre", "Centre bridge", [(-380, 0), (380, 0)])
	b.lane("lane_south", "South hedgerow", [(-380, 0), (-300, 200), (300, 200), (380, 0)])

	# river, fords, bridge
	b.water("river_n1", "river", 0, -258, 20, 84)
	b.water("river_n2", "river", 0, -96, 20, 176)
	b.ground("ford_n", "ford", 0, -200, 24, 32)
	b.ground("bridge_deck", "bridge", 0, 0, 28, 16, mirror=False)
	b.box("rail_n", "bridge_rail", 0, -8.6, 28, 0.8, 0, height="low", height_m=1.0)

	# HQ
	b.box("hq_w", "hq", -405, 0, 14, 14, 0, height="high", height_m=8.0, owner="hq_w")
	b.objective("hq_w", "hq", 0, -400, 0, 30, "HQ")
	b.objective("spawn_w", "spawn", 0, -378, 0, 8, "Spawn")
	for tag, z in (("n", -16), ("s", 16)):
		b.box("bunker_hq_w_" + tag, "bunker", -358, z, 6, 6, 0, height="high", height_m=2.5,
			owner="bunker_hq_w_" + tag)
		b.objective("bunker_hq_w_" + tag, "bunker", 0, -358, z, 6, "AT bunker")

	# depots: (tag, label, z, building z, pillbox z, sandbag z, trap z, low wall dz)
	depots = (
		("n", "Depot N", -200, -218, -172, -184, -214),
		("c", "Depot C", 0, -18, 26, 16, -14),
		("s", "Depot S", 200, 218, 174, 184, 214),
	)
	dx = -220
	for tag, label, z, bz, pz, sz, tz in depots:
		did = "depot_w_" + tag
		b.objective(did, "depot", 0, dx, z, 22, label)
		b.box("bld_" + did, "depot", dx, bz, 8, 8, 0, height="high", height_m=4.0, owner=did)
		b.box("pillbox_w_" + tag, "pillbox", -205, pz, 6, 6, 0, height="high", height_m=2.5, owner="pillbox_w_" + tag)
		b.objective("pillbox_w_" + tag, "bunker", 0, -205, pz, 6, "Pillbox")
		b.box("sandbags_" + did, "sandbags", dx - 10, sz, 6, 1.2, 0, height="low", height_m=1.0, owner=did)
		b.box("traps_" + did, "tank_traps", dx - 12, tz, 5, 1.5, 0, height="low", height_m=1.0, owner=did)
	# low walls per depot at (x-32, z+16) and (x+32, z-16): layout says +-14, nudged to 16 (clear of the road)
	b.nudge("low walls of all depots: dz 14 -> 16 (a wall at +-14 reached 8 m from the road centre line)")
	b.box("wall_hd_w_n_a", "wall", dx - 32, -200 + 16, 1.2, 12, 0, "low", 1.0)
	b.box("wall_hd_w_n_b", "wall", dx + 32, -200 - 16, 1.2, 12, 0, "low", 1.0)
	b.box("wall_hd_w_c_a", "wall", dx - 32, 0 + 16, 1.2, 12, 0, "low", 1.0)
	b.box("wall_hd_w_c_b", "wall", dx + 32, 0 - 16, 1.2, 12, 0, "low", 1.0)
	b.box("wall_hd_w_s_a", "wall", dx - 32, 200 + 16, 1.2, 12, 0, "low", 1.0)
	# south depot, east wall: x + 32 = -188 hits the z 188 hedge (-190..-160): moved west
	b.nudge("wall_hd_w_s_b: (-188, 184) -> (-196, 184) (the z 188 hedge starts at x -190)")
	b.box("wall_hd_w_s_b", "wall", dx + 24, 200 - 16, 1.2, 12, 0, "low", 1.0)

	# midfield walls
	b.nudge("midfield walls moved off the road: (-30,-214)->(-30,-216), (-30,186)->(-30,184), (-34,-14)->(-34,-16)")
	b.box("wall_mid_w_1", "wall", -30, -216, 1.2, 12, 0, "low", 1.0)
	b.box("wall_mid_w_2", "wall", -30, 184, 1.2, 12, 0, "low", 1.0)
	b.box("wall_mid_w_3", "wall", -34, -16, 1.2, 12, 0, "low", 1.0)

	# neutral objectives with a small building each
	b.objective("supply_w", "supply", None, -140, -95, 18, "Supply $")
	b.box("bld_supply_w", "supply", -140, -103, 6, 4, 0, height="high", height_m=2.5, owner="supply_w")
	b.objective("repair_w", "repair", None, -300, 95, 20, "Repair +", heal=0.02)
	b.box("bld_repair_w", "repair", -300, 80, 10, 6, 0, height="high", height_m=4.0, owner="repair_w")
	b.objective("observe_w", "observation", None, -50, 95, 25, "Observation")
	b.box("tower_observe_w", "observation", -50, 103, 4, 4, 0, height="high", height_m=10.0, owner="observe_w")

	# houses and barn
	b.nudge("house (-265,-165) -> (-285,-178): the canyon wall corner (-267.6,-158.2) was inside it")
	houses = [(-345, -255, 14, 12, 6), (-310, -268, 12, 14, -8), (-275, -240, 16, 12, 12), (-250, -275, 12, 12, 0),
		(-285, -178, 12, 14, 9), (-180, -232, 14, 12, -7)]
	for i, (x, z, w, d, h) in enumerate(houses):
		b.box("house_w_%02d" % (i + 1), "house", x, z, w, d, h, "high", 5.0)
	b.box("barn_w_1", "barn", -150, -245, 18, 12, 4, "high", 7.0)
	for i, (x, z, w, d, h) in enumerate([(-165, 32, 12, 12, -10), (-60, -235, 12, 10, 0), (-70, 40, 14, 12, 14)]):
		b.box("house_w_%02d" % (i + 7), "house", x, z, w, d, h, "high", 5.0)

	# hedges: south road (west half) mirror onto the north road's east half
	for i, (x0, x1, z) in enumerate([(-190, -160, 212), (-140, -110, 212), (-95, -65, 212), (-175, -145, 188),
			(-125, -95, 188)]):
		b.box("hedge_w_%02d" % (i + 1), "hedge", (x0 + x1) / 2.0, z, x1 - x0, 1.5, 0, "low", 1.4)
	b.box("hedge_w_06", "hedge", -132.5, -155, 55, 1.5, 0, "low", 1.4)
	b.box("hedge_w_07", "hedge", -72.5, -270, 55, 1.5, 0, "low", 1.4)

	# hidden flanks: canyon (cliff), ridge with a pass, rock outcrops
	b.poly("canyon_w_a", "rock", [(-267.6, -158.2), (-167.6, -68.2), (-160.9, -75.6), (-260.9, -165.6)],
		"high", 12.0, terrain="cliff")
	b.poly("canyon_w_b", "rock", [(-282.4, -141.8), (-182.4, -51.8), (-189.0, -44.4), (-289.0, -134.4)],
		"high", 12.0, terrain="cliff")
	b.box("ridge_w1", "rock", -227.5, 130, 65, 12, 0, "high", 12.0, terrain="cliff")
	b.box("ridge_w2", "rock", -150, 128, 60, 12, 0, "high", 12.0, terrain="cliff")
	b.box("rock_w1", "rock", -60, 150, 16, 12, 20, "high", 12.0, terrain="cliff")
	b.box("rock_w2", "rock", -75, -150, 14, 10, -15, "high", 12.0, terrain="cliff")

	# woods (last, so the cull sees everything)
	b.wood("tree_w_sw", -385, -250, 225, 292, [(-362, 250), (-330, 272), (-300, 245), (-268, 268)], 14.5)
	b.copse("tree_w_cs", -150, 250, 6)
	b.copse("tree_w_cn", -110, -260, 5)

	# ground
	b.ground("field_w", "field", -140, 50, 120, 70)
	b.ground("village_w", "village", -300, -245, 140, 80)
	b.ground("woods_w", "woods_floor", -317, 258, 140, 70)

	# starts
	b.start("hq", 0, -378, 0, 90)
	b.start("hq", 1, 378, 0, 270)
	b.start("free_roam", 0, -150, 0, 90)
	b.start("free_roam", 1, 378, 0, 270)
	b.start("bridge_duel", 0, -35, 0, 90)
	b.start("bridge_duel", 1, 35, 0, 270)
	b.free_starts.add("free_roam")
	return b, [("canyon_w_a", "canyon_w_b")]


# --------------------------------------------------------------------------------------------------------------
# lanes_01
# --------------------------------------------------------------------------------------------------------------
LANES_NOTE = (
	"Greybox, 600 x 300 m, 5v5, all values estimated; from design/proposals/lanes_01_draft.json. Point-symmetric "
	"about the origin: every item has a twin at (-x, -z) (heading + 180, teams swapped, ids w<->e), so the west half "
	"is team 0's. Two lanes: the village road (straight, the depot lane) and the S-field route (crosses the road at "
	"the centre); a cliff ridge (NW / SE) hides a flank. The HQ AT bunkers and depot buildings are 9+ m off the lane "
	"centre lines. Generated by tools/maps/gen_maps.py: edit the generator, not this file."
)


def build_lanes_01():
	b = MapBuilder("lanes_01", "Lanes 01 (5v5, greybox)", (-300, -150), (300, 150), LANES_NOTE)

	b.lane("lane_main", "Village road", [(-245, 0), (-130, 0), (0, 0), (130, 0), (245, 0)])
	b.lane("lane_field", "S-field", [(-245, 0), (-245, -22.5), (-220, -60), (-150, -95), (-70, -95), (0, 0),
		(70, 95), (150, 95), (220, 60), (245, 22.5), (245, 0)])

	# HQ
	b.box("hq_w", "hq", -266, 0, 12, 12, 0, "high", 8.0, owner="hq_w")
	b.objective("hq_w", "hq", 0, -260, 0, 26, "HQ")
	b.objective("spawn_w", "spawn", 0, -245, 0, 8, "Spawn")
	b.nudge("HQ AT bunker north: draft (-232,-27) -> (-224,-22) (it sat 8.3 m from the S-field lane start)")
	for tag, x, z in (("n", -224, -22), ("s", -232, 27)):
		b.box("bunker_hq_w_" + tag, "bunker", x, z, 6, 6, 0, "high", 2.5, owner="bunker_hq_w_" + tag)
		b.objective("bunker_hq_w_" + tag, "bunker", 0, x, z, 6, "AT bunker")

	# depot (draft: pos (-130,0) r22, pillbox (-130,35))
	b.nudge("depot building: draft (-130,10) -> (-130,13) (it reached 7 m from the road centre line)")
	b.objective("depot_w", "depot", 0, -130, 0, 22, "Depot")
	b.box("bld_depot_w", "depot", -130, 13, 6, 6, 0, "high", 4.0, owner="depot_w")
	b.box("pillbox_depot_w", "pillbox", -130, 35, 6, 6, 0, "high", 2.5, owner="pillbox_depot_w")
	b.objective("pillbox_depot_w", "bunker", 0, -130, 35, 6, "Pillbox")
	b.box("sandbags_depot_w", "sandbags", -142, -15, 6, 1.2, 0, "low", 1.0, owner="depot_w")
	b.box("traps_depot_w", "tank_traps", -118, 16, 5, 1.5, 0, "low", 1.0, owner="depot_w")

	# draft obstacles (west half)
	for i, (x, z, w, d) in enumerate([(-205, 32, 14, 18), (-165, -36, 18, 16), (-92, 34, 16, 18),
			(-48, -25, 14, 14), (-35, 40, 16, 18)]):
		b.box("house_w%d" % (i + 1), "house", x, z, w, d, 0, "high", 5.0)
	b.poly("barn_w", "barn", [(-151, -130), (-139, -130), (-139, -120), (-151, -120)], "high", 7.0)
	b.nudge("wall_mid_w: draft (-24,-14) [1.2, 12] -> (-24,-13) [1.2, 6] (12 m long it came within 8 m of both lanes)")
	b.box("wall_mid_w", "wall", -24, -13, 1.2, 6, 0, "low", 1.0)
	b.box("wall_depot_w_outer", "wall", -155, -18, 1.2, 12, 0, "low", 1.0)
	b.box("wall_depot_w_inner", "wall", -107, 18, 1.2, 12, 0, "low", 1.0)
	b.box("hedge_w1", "hedge", -205, -47, 24, 1.5, 0, "low", 1.4)
	b.box("ridge_w", "rock", -110, -62, 50, 8, 0, "high", 10.0, terrain="cliff")
	b.box("wall_escape_w", "wall", -75, -118, 14, 1.2, 0, "low", 1.0)

	# five places per team for 5v5 (B127, match-bots): the n-th tank of a team starts / respawns on the n-th place
	for x, z in ((-245, 0), (-245, -9), (-245, 9), (-236, -5), (-236, 5)):
		b.start("hq", 0, x, z, 90)
	for x, z in ((-245, 0), (-245, -9), (-245, 9), (-236, -5), (-236, 5)):
		b.start("hq", 1, -x, -z, 270)
	b.start("free_roam", 0, -100, 0, 90)
	b.start("free_roam", 1, 245, 0, 270)
	b.start("mid_duel", 0, -35, 0, 90)
	b.start("mid_duel", 1, 35, 0, 270)
	b.free_starts.add("free_roam")
	return b, []


# --------------------------------------------------------------------------------------------------------------
# skirmish_01
# --------------------------------------------------------------------------------------------------------------
SKIRMISH_NOTE = (
	"Greybox, 180 x 120 m, 2v2..5v5 skirmish (ADR 0043): no lanes, depots, HQs or waves, so the fight fits one "
	"screen. Point-symmetric about the origin (every item has a twin at (-x, -z), ids w<->e / n<->s). Team 0 starts "
	"in the west (x -72..-80), team 1 in the east, about 144 m apart (a ~10.5 m/s medium tank closes the gap in "
	"~7 s); `hq` = the 5 places per team (the n-th tank of a team starts / respawns on the n-th place, "
	"sim/units/respawn.gd), `headon` = one tank per team. Cover: houses and a barn (high, block shells and sight), "
	"low walls (movement only) and two 2.5 m high walls (`wall_mid` at the centre, `wall_hi_*` near the edges: a "
	"shell flying above 2.5 m, e.g. an arcing gun's, clears them). Every gap between two obstacles is at least "
	"10 m, the middle (|x| < 12) stays open round the central wall, there is no single choke. Generated by "
	"tools/maps/gen_maps.py: edit the generator, not this file."
)


def build_skirmish_01():
	b = MapBuilder("skirmish_01", "Skirmish 01 (2v2..5v5, greybox)", (-90, -60), (90, 60), SKIRMISH_NOTE, team_size=5)

	# the high wall in the middle (self-mirror): the straight line between the teams is blocked for sight and flat
	# shots, but an arcing shell clears it
	b.box("wall_mid", "wall", 0, 0, 1.5, 14, 0, "high", 2.5, mirror=False)

	# houses and the barn (high), west half; the east half is the point mirror
	b.box("house_w1", "house", -40, -36, 12, 9, 0, "high", 6.0)
	b.box("house_w2", "house", -38, 30, 10, 11, 15, "high", 6.0)
	b.box("house_w3", "house", -16, -16, 9, 8, -10, "high", 6.0)
	b.box("house_w4", "house", -14, 44, 12, 8, 0, "high", 6.0)
	b.box("house_w5", "house", -70, 42, 14, 8, 0, "high", 6.0)
	# the barn stands 28 m from the spawn place (its nose 25 m: a tank holding W after the spawn drives 25 m free, check min_drive)
	b.poly("barn_w", "barn", [(-44, -7), (-40, -7), (-40, 7), (-44, 7)], "high", 4.0)

	# low walls (movement only)
	b.box("wall_w1", "wall", -58, -22, 1.2, 10, 0, "low", 1.0)
	b.box("wall_w2", "wall", -58, 22, 1.2, 10, 0, "low", 1.0)
	b.box("wall_w3", "wall", -26, 0, 8, 1.2, 0, "low", 1.0)
	b.box("wall_w4", "wall", -21, 20, 1.2, 9, 0, "low", 1.0)
	b.box("wall_w5", "wall", -6, 28, 8, 1.2, 0, "low", 1.0)
	b.box("wall_w6", "wall", -66, -42, 12, 1.2, 0, "low", 1.0)
	# 2.5 m high walls near the long edges (arcing guns lob over them)
	b.box("wall_hi_w", "wall", -8, -44, 12, 1.5, 0, "high", 2.5)

	# five places per team: the n-th tank of a team starts / respawns on the n-th place; they face the enemy
	places = ((-72, 0), (-72, -12), (-72, 12), (-80, -6), (-80, 6))
	for x, z in places:
		b.start("hq", 0, x, z, 90)
	for x, z in places:
		b.start("hq", 1, -x, -z, 270)
	b.start("headon", 0, -72, 0, 90)
	b.start("headon", 1, 72, 0, 270)
	return b, []


# --------------------------------------------------------------------------------------------------------------
# lanes_02
# --------------------------------------------------------------------------------------------------------------
LANES_02_NOTE = (
	"Greybox, 600 x 300 m, 5v5, all values estimated. Parallel lanes (David 2026-12-01, ADR 0029 amendment, like the "
	"Warcraft III mod Battleships): both lanes fork out of each HQ (a short diagonal, then straight), lane_north along "
	"z = -75 and lane_south along z = +75; they meet only at the HQs. Between them (x -175..175) two 15 m cliff walls (block movement and "
	"sight), one along each lane, hide an inner route ~40 m wide (David 2026-12-02; not a wave lane): a slight S bend "
	"(centre z +8 west, -8 east), a 60 m clearing at the centre with low cover and a ruined barn. 20 m openings in both "
	"walls at x = -80 and x = +80 (lane <-> route, sandbags at the mouths) and a 20 m throat at each HQ end (x = +-175), "
	"between the forks. One depot per lane per half (x = +-130) with its pillbox, so super waves run per lane; two HQ AT "
	"bunkers per side, one at each lane mouth of the fork. Cover 15-45 m off the lane centre lines: houses and a barn "
	"on team 0's north half, hedges, walls and a copse on its south half (the point mirror gives team 1 the same). "
	"Point-symmetric about the origin: every item has a twin at (-x, -z) (heading + 180, teams swapped, ids w<->e and "
	"n<->s), the lanes are authored whole (each is the other's mirror). `mid_duel` (both tanks on lane_north) and "
	"`free_roam` are deliberately not mirror images. Generated by tools/maps/gen_maps.py: edit the generator, not this "
	"file."
)


def build_lanes_02():
	b = MapBuilder("lanes_02", "Lanes 02 (5v5 parallel lanes, greybox)", (-300, -150), (300, 150), LANES_02_NOTE)

	# lanes (authored whole; lane_south is lane_north's point mirror, reversed)
	b.lane("lane_north", "North lane", [(-245, 0), (-205, -75), (-130, -75), (0, -75), (130, -75), (205, -75),
		(245, 0)])
	b.lane("lane_south", "South lane", [(-245, 0), (-205, 75), (-130, 75), (0, 75), (130, 75), (205, 75), (245, 0)])

	# HQ; one AT bunker at each lane mouth, inside the fork
	b.box("hq_w", "hq", -266, 0, 12, 12, 0, "high", 8.0, owner="hq_w")
	b.objective("hq_w", "hq", 0, -260, 0, 26, "HQ")
	b.objective("spawn_w", "spawn", 0, -245, 0, 8, "Spawn")
	for tag, z in (("n", -18), ("s", 18)):
		b.box("bunker_hq_w_" + tag, "bunker", -216, z, 6, 6, 0, "high", 2.5, owner="bunker_hq_w_" + tag)
		b.objective("bunker_hq_w_" + tag, "bunker", 0, -216, z, 6, "AT bunker")

	# the separator (David 2026-12-02): two cliff walls, 15 m thick, one along each lane, with a hidden inner route
	# ~40 m wide between them (not a wave lane). Route centre z_c(x): +8 west of x -70, -8 east of x 70, linear in
	# between (a slight S bend); a clearing 60 m wide at |x| < 20. Openings: 20 m in both walls at x = -80 / +80
	# (lane <-> route) and a 20 m throat at each HQ end (x = -175 / +175, z -2..18 on team 0's side). The walls end at
	# x = +-175 (not +-200): the bots' assault stand points round the HQ AT bunkers (~32 m toward the centre) must lie in
	# open ground, at -200 they fell into the throat and the bots got stuck there (match_smoke 2026-12-02).
	b.poly("cliff_end_w_n", "rock", [(-175, -20), (-168, -27), (-161, -27), (-161, -2), (-175, -2)], "high", 12.0,
		terrain="cliff")
	b.poly("cliff_end_w_s", "rock", [(-175, 18), (-161, 18), (-161, 43), (-168, 43), (-175, 36)], "high", 12.0,
		terrain="cliff")
	b.box("cliff_w_n", "rock", -125.5, -19.5, 71, 15, 0, "high", 12.0, terrain="cliff")
	b.box("cliff_w_s", "rock", -125.5, 35.5, 71, 15, 0, "high", 12.0, terrain="cliff")
	b.poly("cliff_mid_w_n", "rock", [(-70, -27), (-20, -32.7), (-20, -17.7), (-70, -12)], "high", 12.0,
		terrain="cliff")
	b.poly("cliff_mid_w_s", "rock", [(-70, 28), (-20, 22.3), (-20, 37.3), (-70, 43)], "high", 12.0, terrain="cliff")
	b.box("cliff_clear_n", "rock", 0, -37.5, 40, 15, 0, "high", 12.0, terrain="cliff")
	# openings: low sandbags beside each mouth on the lane side, and in front of the HQ-end throat
	b.box("sandbags_gap_w_n1", "sandbags", -96, -31, 6, 1.2, 0, "low", 1.0)
	b.box("sandbags_gap_w_n2", "sandbags", -64, -31, 6, 1.2, 0, "low", 1.0)
	b.box("sandbags_gap_w_s1", "sandbags", -96, 47, 6, 1.2, 0, "low", 1.0)
	b.box("sandbags_gap_w_s2", "sandbags", -64, 47, 6, 1.2, 0, "low", 1.0)
	b.box("sandbags_end_w_n", "sandbags", -180, -6, 1.2, 6, 0, "low", 1.0)
	b.box("sandbags_end_w_s", "sandbags", -180, 22, 1.2, 6, 0, "low", 1.0)
	# inside the route: low cover in the clearing and a ruined barn (low walls), the centre line keeps >= 6 m from every piece
	b.box("hedge_inner_w1", "hedge", -8, -20, 10, 1.5, 0, "low", 1.4)
	b.box("wall_inner_w1", "wall", -4, 12, 1.2, 8, 0, "low", 1.0)
	b.box("ruin_inner_w_a", "wall", -42, 20, 10, 1.2, 0, "low", 1.0)
	b.box("ruin_inner_w_b", "wall", -47.6, 15.5, 1.2, 8, 0, "low", 1.0)

	# depots: one per lane on team 0's half, the building and pillbox on the outer side (away from the ridge)
	for tag, label, s in (("n", "Depot N", -1), ("s", "Depot S", 1)):
		did = "depot_w_" + tag
		z = 75 * s
		b.objective(did, "depot", 0, -130, z, 22, label)
		b.box("bld_" + did, "depot", -130, z + 13 * s, 6, 6, 0, "high", 4.0, owner=did)
		b.box("pillbox_w_" + tag, "pillbox", -130, z + 35 * s, 6, 6, 0, "high", 2.5, owner="pillbox_w_" + tag)
		b.objective("pillbox_w_" + tag, "bunker", 0, -130, z + 35 * s, 6, "Pillbox")
		b.box("sandbags_" + did, "sandbags", -142, z - 15 * s, 6, 1.2, 0, "low", 1.0, owner=did)
		b.box("traps_" + did, "tank_traps", -118, z + 16 * s, 5, 1.5, 0, "low", 1.0, owner=did)

	# north half (village): houses and a barn break sight, low walls and hedges for hull-down
	for i, (x, z, w, d, h) in enumerate([(-185, -108, 14, 12, 6), (-92, -104, 16, 12, -8), (-45, -54, 14, 12, 0),
			(-20, -112, 12, 14, 10), (-165, -50, 12, 10, 0)]):
		b.box("house_w_n%d" % (i + 1), "house", x, z, w, d, h, "high", 5.0)
	b.box("barn_w_n", "barn", -60, -125, 18, 12, 4, "high", 7.0)
	b.box("wall_w_n1", "wall", -100, -56, 1.2, 10, 0, "low", 1.0)
	b.box("wall_w_n2", "wall", -12, -92, 12, 1.2, 0, "low", 1.0)
	b.box("hedge_w_n1", "hedge", -150, -125, 30, 1.5, 0, "low", 1.4)
	b.box("traps_w_n1", "tank_traps", -30, -58, 5, 1.5, 0, "low", 1.0)

	# south half (fields): hedges, walls, a farmhouse and a copse
	for i, (x0, x1, z) in enumerate([(-190, -160, 55), (-110, -80, 100), (-55, -30, 54), (-40, -10, 102),
			(-180, -150, 118)]):
		b.box("hedge_w_s%d" % (i + 1), "hedge", (x0 + x1) / 2.0, z, x1 - x0, 1.5, 0, "low", 1.4)
	b.box("house_w_s1", "house", -160, 100, 12, 12, -6, "high", 5.0)
	b.box("wall_w_s1", "wall", -70, 120, 14, 1.2, 0, "low", 1.0)
	b.box("wall_w_s2", "wall", -100, 56, 1.2, 10, 0, "low", 1.0)
	b.box("traps_w_s1", "tank_traps", -15, 58, 5, 1.5, 0, "low", 1.0)

	# trees last, so the cull sees everything
	b.copse("tree_w_s", -40, 130, 5)
	b.copse("tree_w_hq", -270, 120, 4)

	# ground
	b.ground("village_w_n", "village", -110, -110, 180, 60)
	b.ground("field_w_s", "field", -100, 110, 160, 60)

	# five places per team (the n-th tank of a team starts / respawns on the n-th place), as on lanes_01
	places = ((-245, 0), (-245, -9), (-245, 9), (-236, -5), (-236, 5))
	for x, z in places:
		b.start("hq", 0, x, z, 90)
	for x, z in places:
		b.start("hq", 1, -x, -z, 270)
	b.start("free_roam", 0, -100, -75, 90)
	b.start("free_roam", 1, 245, 0, 270)
	b.start("mid_duel", 0, -35, -75, 90)
	b.start("mid_duel", 1, 35, -75, 270)
	b.free_starts.update(("free_roam", "mid_duel"))
	return b, []


def build_lanes_03():
	"""lanes_03 (ADR 0055 amendment 2026-12-03, v2 layout approved 2026-12-08) is authored in lanes_03.py: a symmetric skeleton (lanes, HQs,
	bunkers, depots, heal points, front pillboxes) plus per-half detail (asymmetric ids), checked by run_checks, the plan checks, the sight-line
	checks and the fairness check; it runs them itself (own_checks) and returns problems from post_checks."""
	sys.modules.setdefault("gen_maps", sys.modules[__name__])  # lanes_03 imports this file: no second copy when run as a script
	import lanes_03
	return lanes_03.build_live()


BUILDERS = {"front_01": build_front_01, "lanes_01": build_lanes_01, "lanes_02": build_lanes_02,
	"lanes_03": build_lanes_03, "skirmish_01": build_skirmish_01}
CHECK_ARGS = {"skirmish_01": {"min_gap": 10.0, "min_place_gap": 8.0, "min_drive": 25.0}}


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--out", default=str(REPO / "data" / "maps"), help="output directory (default data/maps)")
	ap.add_argument("--only", choices=sorted(BUILDERS), help="generate just one map")
	ap.add_argument("--no-bake", action="store_true", help="do not bake the terrain splat of the written maps (tools/bake_splat.sh)")
	args = ap.parse_args()
	out = Path(args.out)
	# plan sidecars and numbers (not map data: the validator reads data/maps/*.json) go to the proposals folder
	extras_dir = REPO / "design" / "proposals" / "maps" if args.out == ap.get_default("out") else out
	failed = False
	written = []
	for mid, fn in BUILDERS.items():
		if args.only and args.only != mid:
			continue
		bld, corridors = fn()
		errs = [] if getattr(bld, "own_checks", False) else run_checks(bld, corridors, **CHECK_ARGS.get(mid, {}))  # lanes_03 runs them itself (forest parts share edges)
		if hasattr(bld, "post_checks"):
			errs += bld.post_checks()
		m = bld.result()
		print("%s: %d obstacles (%d trees, %d culled), %d ground, %d objectives, %d lanes, %d nudges" % (
			mid, len(m["obstacles"]), len(bld.trees()), bld.culled, len(m["ground"]), len(m["objectives"]),
			len(m["lanes"]), len(bld.nudges)))
		if errs:
			failed = True
			print("  CHECK FAILED (%d problems):" % len(errs))
			for e in errs:
				print("   - " + e)
			continue
		out.mkdir(parents=True, exist_ok=True)
		(out / (mid + ".json")).write_text(serialise(m), encoding="utf-8")
		print("  checks passed, wrote %s" % (out / (mid + ".json")))
		written.append(mid)
		if hasattr(bld, "write_extras"):
			bld.write_extras(extras_dir)
	if written and args.out == ap.get_default("out"):
		bake_splats(written, skip=args.no_bake)
	if failed:
		sys.exit(1)


def bake_splats(ids, skip=False):
	"""Bakes the terrain splat of the maps just written (a map change makes the old bake stale: the game would rasterise at load)."""
	cmd = ["tools/bake_splat.sh"] + list(ids)
	if skip:
		print("splat bake skipped; run: " + " ".join(cmd))
		return
	print("baking the terrain splat: " + " ".join(cmd))
	try:
		res = subprocess.run(cmd, cwd=str(REPO))
	except OSError as e:
		print("could not run %s (%s); run it yourself" % (cmd[0], e))
		sys.exit(1)
	if res.returncode != 0:
		print("splat bake FAILED; run: " + " ".join(cmd))
		sys.exit(1)


if __name__ == "__main__":
	main()
