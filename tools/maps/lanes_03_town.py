#!/usr/bin/env python3
"""The central town of lanes_03 (task island-town-crushing, round 3, design/specs/destructible_scenery.md "Round 3", David 2026-12-15: "a small French town
with a market square in the centre").

Own work, Python 3 stdlib only. Imported by `lanes_03_r2.py` (which owns the map and the road network); this module never writes data/maps or the splat.

The town stands on the three roads that cross in the middle of the map and does not move them: the cross-map road M (clear 32 m, z ~ -22 in the middle), the
middle north-south crossing Sc (x = 0, clear 28 m) and the two outer crossings Sw / Se (bowed, x ~ +-62..70). Buildings face these streets with their
facades `KERB` m outside the clear corridor, so every road keeps its width, its curb returns and its junction discs. In the middle, south of M, the
**market square** (40 x 40 m, cobbled `street` decal, centre (0, 8)) is the crossroads' widening: Sc runs through it, M along its north edge; the town hall
(west) and the church (east, tower at the north end) face it; its middle stays empty (a neutral objective can go there later, no rule now). Terraces of
shops, workshops and Normandy cottages line Sc, M and the outer crossings; back yards have garden decals, walls, fences and garden trees; the breakable
houses carry gable remnants (kit manifest `remnant_box`, the contract numbers until the town kit is delivered).

Roles: the town kit (`vt_*`, assets/source/world/town/, merged into data/view/village_kit.json by build_manifest.py) and the Normandy kit (`vk_*`) through
`lanes_03_villages.ROLES`; the manifest is the source of truth for sizes and remnant boxes, `TOWN_CONTRACT` holds the design contract numbers used when a
`vt_*` entry is not in the manifest yet (the placement is written against prop ids, so only the manifest changes).
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
import lanes_03_villages as VL  # noqa: E402

# --- the town kit contract (design/specs/destructible_scenery.md "Contract: town"): role -> (look, kit id, W, D, H, remnant depth rd, remnant height rh, hp_mult)
TOWN_CONTRACT = {
	"church": ("house", "vt_church", 30.0, 13.0, 28.0, 8.0, 20.0, 2.0),
	"hall": ("house", "vt_town_hall", 18.0, 11.0, 12.0, 3.5, 5.5, 1.5),
	"shop_a": ("house", "vt_shop_a", 9.0, 8.0, 9.5, 2.4, 4.5, 1.0),
	"shop_b": ("house", "vt_shop_b", 9.0, 8.0, 9.5, 2.4, 4.5, 1.0),
	"workshop": ("barn", "vt_workshop", 12.0, 9.0, 6.5, 3.4, 3.2, 1.0),
}
TOWN_WALL_ROLES = {"wall_low": dict(look="wall", kit="vk_wall_stone_low", h=1.0), "wall_brick": None}  # round 3b: low garden walls (breakable, `crush: wall_low`)
TOWN_DECOR = ("vt_market_stall", "vt_fountain", "vt_bench", "vt_lamp")  # decorative contract ids (`blocks: none`)
KERB = 1.4  # facades stand this far outside the clear corridor of their street (m)
SQUARE = (0.0, 16.0, 60.0, 40.0)  # market square: centre x, z, width (E-W, x -30..30), depth (N-S, z -4..36); Sc (28 m clear) runs through it, M along its north edge
SQUARE_KEEP_R = 14.0  # (m)  # nothing stands within this radius of the square's middle (the future objective)
ROW_GAP = 0.6  # closed joint between terrace neighbours (m)
TOWN_BOX = (-80.0, -72.0, 80.0, 70.0)  # the extent of the town (for the checks and the renders)


def install_roles():
	"""Add the town roles to `lanes_03_villages.ROLES` and let the manifest override sizes / remnant boxes of the `vt_*` ids it knows."""
	for role, (look, kit, w, d, h, rd, rh, hp) in TOWN_CONTRACT.items():
		VL.ROLES[role] = dict(look=look, kit=kit, size=(w, d, h), rd=rd, rh=rh, hp_mult=hp)
	VL._apply_manifest()
	for role in TOWN_CONTRACT:
		VL.ROLES[role]["town"] = True
	for role in TOWN_CONTRACT:
		if role not in VL.BREAKABLE_ROLES:
			VL.BREAKABLE_ROLES = tuple(VL.BREAKABLE_ROLES) + (role,)


install_roles()


# --------------------------------------------------------------------------------------------------------------
# geometry
# --------------------------------------------------------------------------------------------------------------
class Line:
	"""A road centre line sampled every 1 m: `at(s)` -> (point, unit tangent), `s_of_z(z)` / `s_of_x(x)` -> arc length."""

	def __init__(self, pts):
		self.pts = [(float(p[0]), float(p[1])) for p in pts]
		self.s = [0.0]
		for a, b in zip(self.pts, self.pts[1:]):
			self.s.append(self.s[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
		self.length = self.s[-1]

	def at(self, sv):
		sv = max(0.0, min(self.length, sv))
		lo, hi = 0, len(self.s) - 1
		while hi - lo > 1:
			mid = (lo + hi) // 2
			if self.s[mid] <= sv:
				lo = mid
			else:
				hi = mid
		seg = max(self.s[hi] - self.s[lo], 1e-9)
		f = (sv - self.s[lo]) / seg
		a, b = self.pts[lo], self.pts[hi]
		t = ((b[0] - a[0]) / seg, (b[1] - a[1]) / seg)
		return (a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f), t

	def s_of_z(self, z):
		return self._s_of(1, z)

	def s_of_x(self, x):
		return self._s_of(0, x)

	def _s_of(self, k, v):
		for i in range(len(self.pts) - 1):
			a, b = self.pts[i][k], self.pts[i + 1][k]
			if (a - v) * (b - v) <= 0 and a != b:
				return self.s[i] + (v - a) / (b - a) * (self.s[i + 1] - self.s[i])
		return 0.0 if abs(self.pts[0][k] - v) < abs(self.pts[-1][k] - v) else self.length


def resample(pts, step=1.0):
	out = [tuple(pts[0])]
	for a, b in zip(pts, pts[1:]):
		ln = math.hypot(b[0] - a[0], b[1] - a[1])
		k = max(1, int(ln / step))
		for j in range(1, k + 1):
			out.append((a[0] + (b[0] - a[0]) * j / k, a[1] + (b[1] - a[1]) * j / k))
	return out


def size_var(pid):
	"""Deterministic size variety of a Normandy cottage (the kit allows +-15 % per axis)."""
	hv = sum(ord(ch) * (k + 1) for k, ch in enumerate(pid))
	return VL.SIZE_VAR[hv % 4], VL.SIZE_VAR[(hv * 3 + 1) % 4]


class Town(VL.Plan):
	"""The town in WORLD coordinates (tag "t": no mirroring). Extends the village plan with rows along the real road lines."""

	def __init__(self, roads):
		super().__init__("Market town")
		self.roads = roads
		self.line = {k: Line(resample(r["pts"], 1.0)) for k, r in roads.items()}
		self.line["sq_south"] = Line([(-70.0, SQUARE[1] + SQUARE[3] / 2.0), (70.0, SQUARE[1] + SQUARE[3] / 2.0)])  # the square's south edge, travelling east
		self.rows = {}
		self.clear = {k: r["width_m"] / 2.0 for k, r in roads.items()}
		self.extra_dressing = []  # (prop, centre, heading_deg): view-only decor of the square and the streets
		self.tree_spots = []  # (x, z, id suffix) garden / yard trees (small)
		self.decal_boxes = []  # (look, centre, size, heading, id)
		self.drive = []  # town drive routes {id, kind, points, width_m}
		self.notes = []

	def row_on(self, prefix, road, side, off, s0, roles, gap=ROW_GAP, rems=None, nominal=False):
		"""A terrace along road `road`: from arc length s0 the buildings follow each other (closed joints of `gap` m), facades `off` m from the centre line on the
		`side` of travel (+1 right, -1 left), doors to the street. Returns (the pieces, the arc length after the last one)."""
		ln = self.line[road]
		cur = s0
		out = []
		for k, role in enumerate(roles):
			r = VL.ROLES[role]
			w0, d0, h0 = r["size"]
			pid = "%s_%d" % (prefix, k + 1)
			kw, kd = (1.0, 1.0) if (r.get("town") or nominal) else size_var(pid)
			w, d = round(w0 * kw, 1), round(d0 * kd, 1)
			sm = cur + w / 2.0
			q, t = ln.at(sm)
			pn = (-t[1] * side, t[0] * side)
			c = (q[0] + pn[0] * (off + d / 2.0), q[1] + pn[1] * (off + d / 2.0))
			door = VL.compass(-pn[0], -pn[1])
			rem = None
			if rems and rems[k]:  # remnant toward +1 / -1 along the direction of travel -> the box's local side
				hr = math.radians(VL.norm_deg(door - 180.0))
				rem = 1 if ((math.cos(hr) * t[0] + math.sin(hr) * t[1]) > 0) == (rems[k] > 0) else -1
			pc = self.piece(pid, role, (gm.r1(c[0]), gm.r1(c[1])), door, rem=rem, scale=(kw, kd))
			pc["row"], pc["t"], pc["gap"], pc["rem_dir"] = prefix, t, gap, (rems[k] if rems else 0)
			out.append(pc)
			cur = sm + w / 2.0 + gap
		return out, cur

	def poly_of_piece(self, pc):
		return gm.box_poly(pc["c"], pc["size"][:2], VL.heading_of(pc))


# --------------------------------------------------------------------------------------------------------------
# the layout
# --------------------------------------------------------------------------------------------------------------
def build_plan(roads):
	"""The town plan (round 3b): the market square (60 x 40 m, Sc runs through it, M along its north edge) framed on the west by the town hall and shops, on the east by the
	church and a shop, on the south by two terraces either side of Sc; rows along M / Sc north of it and along the bypass streets south of it."""
	p = Town(roads)
	ln = p.line
	off_m = p.clear["cross_map"] + KERB
	off_c = p.clear["crossing_c"] + KERB
	off_o = p.clear["crossing_w"] + KERB
	x_w = SQUARE[2] / 2.0  # the square's side fronts stand on x = +-30
	z_n, z_s = SQUARE[1] - SQUARE[3] / 2.0, SQUARE[1] + SQUARE[3] / 2.0
	# ---- west front (doors east): the town hall, two shops, wall to wall; remnants: hall north, shop_a south, shop_b south ----
	p.row_on("wf", "crossing_c", +1, x_w, ln["crossing_c"].s_of_z(-1.0), ["hall", "shop_a", "shop_b"], rems=[-1, +1, -1])
	# ---- east front (doors west): the church (tower end north) and a shop ----
	p.row_on("ef", "crossing_c", -1, x_w, ln["crossing_c"].s_of_z(-2.5), ["church", "shop_b"], rems=[-1, +1])
	# ---- south front (doors north), either side of the middle street's mouth ----
	p.row_on("sfw", "sq_south", +1, 1.2, ln["sq_south"].s_of_x(-29.8), ["workshop"], rems=[-1])
	p.row_on("sfe", "sq_south", +1, 1.2, ln["sq_south"].s_of_x(20.4), ["shop_a"], rems=[+1])
	# ---- the middle street Sc south of the square, north of M ----
	p.row_on("scw_s", "crossing_c", +1, off_c, ln["crossing_c"].s_of_z(55.0), ["shop_b"])
	p.row_on("sce_s", "crossing_c", -1, off_c, ln["crossing_c"].s_of_z(55.0), ["shop_a"])
	p.row_on("scw_n", "crossing_c", +1, off_c, ln["crossing_c"].s_of_z(-67.0), ["shop_a", "shop_b", "shop_a"], rems=[+1, -1, +1])
	p.row_on("sce_n", "crossing_c", -1, off_c, ln["crossing_c"].s_of_z(-67.0), ["shop_b", "shop_a", "shop_b"], rems=[+1, -1, +1])
	# ---- M north side (doors south) ----
	p.row_on("mw_n", "cross_map", -1, off_m, ln["cross_map"].s_of_x(-44.0), ["cottage"])
	p.row_on("me_n", "cross_map", -1, off_m, ln["cross_map"].s_of_x(32.6), ["timber"])
	# ---- the outer crossings (bypass streets): houses facing the road, on the town side; none beside the square (its fronts back onto the bypass) ----
	cw, ce = "crossing_w", "crossing_e"
	p.row_on("sw_n", cw, -1, off_o, ln[cw].s_of_z(-67.0), ["timber"])
	p.row_on("sw_s", cw, -1, off_o, ln[cw].s_of_z(38.5), ["cottage", "timber", "cottage"])
	p.row_on("se_n", ce, +1, off_o, ln[ce].s_of_z(-67.0), ["cottage"])
	p.row_on("se_s", ce, +1, off_o, ln[ce].s_of_z(38.5), ["farmhouse", "cottage"])
	return p


# --------------------------------------------------------------------------------------------------------------
# yards: windows (what decoration keeps out of), wall runs with gates, garden trees
# --------------------------------------------------------------------------------------------------------------
def hash01(*parts):
	import hashlib
	h = hashlib.md5("|".join(str(q) for q in parts).encode()).digest()
	return int.from_bytes(h[:4], "big") / 4294967296.0


def piece_obstacle(pc, side=None):
	"""The obstacle dict (WORLD) of a plan piece; `side` = the remnant side (+1 / -1) or None for a solid building."""
	r = VL.ROLES[pc["role"]]
	w, d, h = pc["size"]
	hd = VL.heading_of(pc)
	o = dict(id="town_" + pc["id"], look=r["look"], c=pc["c"], size=(w, d), h=gm.r1(hd), height="high", height_m=h)
	if r.get("kit") and r["kit"] in VL.KIT_PROPS:
		o["prop"] = r["kit"]
	if pc["role"] in VL.BREAKABLE_ROLES and side is not None:
		rem = VL.role_remnant(pc["role"], pc["c"], w, d, o["h"], side, h)
		o["breakable"] = {"kind": "house", "remnant": [rem]}
		if r.get("hp_mult", 1.0) != 1.0:
			o["breakable"]["hp_mult"] = r["hp_mult"]
		o["rem_side"] = side
	return o


def as_map_obstacle(o):
	"""A minimal map-style dict (centre, size, heading, breakable) for `strip_of` / `strip_free`."""
	d = {"id": o["id"], "kind": "box", "look": o["look"], "center": list(o["c"]), "size": list(o["size"]), "heading_deg": o["h"], "height_m": o["height_m"]}
	if "breakable" in o:
		d["breakable"] = o["breakable"]
	return d


def wall_gap(p, prefix, p0, p1, role="wall_brick", gate=7.4):
	"""A wall run from p0 to p1 with a tank gate (>= 7.2 m): spans of 6.5-8 m (breakable) on one or both sides of the gate (the gate in the middle when both sides
	have spans); returns the number of spans (0 = no fit)."""
	L = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
	d = ((p1[0] - p0[0]) / L, (p1[1] - p0[1]) / L)
	lo, hi = VL.WALL_LEN
	for na, nb in ((1, 1), (2, 1), (1, 2), (1, 0), (0, 1), (2, 2), (2, 0), (0, 2)):
		n = na + nb
		for step in range(0, 60):
			span = lo + 0.05 + step * 0.025  # every span about this long
			if span > hi - 0.05:
				break
			a_len = na * span + 0.2 * max(na - 1, 0)
			b_len = nb * span + 0.2 * max(nb - 1, 0)
			g = L - a_len - b_len
			if g < gate - 1e-6 or g > gate + 4.0:
				continue
			pa = (p0[0] + d[0] * a_len, p0[1] + d[1] * a_len)
			pb = (p1[0] - d[0] * b_len, p1[1] - d[1] * b_len)
			cnt = 0
			if na:
				cnt += p.link("wall", prefix + "a", p0, pa, role, end_gap=0.0)
			if nb:
				cnt += p.link("wall", prefix + "b", pb, p1, role, end_gap=0.0)
			if cnt == n:
				p.fixed("vk_gateposts_stone", ((pa[0] + pb[0]) / 2.0, (pa[1] + pb[1]) / 2.0), VL.compass(d[0], d[1]) - 90.0)
				return n
			p.runs = [r for r in p.runs if not (r["id"].startswith(prefix + "a_") or r["id"].startswith(prefix + "b_"))]
	return 0


# --------------------------------------------------------------------------------------------------------------
# emit: plan -> builder items
# --------------------------------------------------------------------------------------------------------------
YARDS = {  # garden decals and the rectangles garden trees may stand in: id -> (x0, z0, x1, z1)
	"wr": (-49.0, -1.2, -41.0, 36.4), "er": (43.0, -2.6, 49.5, 37.3), "swy": (-30.0, 46.8, -16.0, 54.0), "sey": (16.0, 46.8, 30.0, 54.0), "swb": (-47.0, 47.0, -32.0, 66.0), "seb": (32.0, 47.0, 46.0, 66.0),
	"nw": (-39.0, -69.0, -24.8, -46.5), "ne": (24.8, -69.0, 38.0, -46.5)}
YARD_PIECES = {"nw": ("outbuilding",), "ne": ("lean_to",), "swb": ("outbuilding", "lean_to"), "seb": ("lean_to", "outbuilding")}  # solid sheds per yard
SQUARE_LOOK = "square"  # the market square's paving (round 3b: its own ground look and surface kind, finer than the street cobble)
COBBLE = {"cross_map": (-62.0, 62.0, "x", 34.8), "crossing_c": (-64.0, 64.0, "z", 30.8), "crossing_w": (-64.0, 64.0, "z", 30.8), "crossing_e": (-64.0, 64.0, "z", 30.8)}  # the whole clear corridor + the kerbs: no lawn in front of a facade
WALL_SPAN = 6.6  # length of a garden wall run (one breakable span, 6.5-8 m)
WALL_ROWS = {"wf": (True, True), "scw_n": (False, False), "sce_n": (False, False)}  # rows with garden walls -> (a wall at the start of the row, at its end); plot lines between neighbours always


def row_walls(plan, placed):
	"""Low garden walls (`wall_low`, breakable spans of 7.2 m) running back from the rear face of a terrace on a plot line: between two neighbours whose gable remnants both
	face that line, and at the end of a row whose end house's remnant faces outward (the drive strips of the houses stay clear). Returns the number of walls."""
	by_id = {o["id"]: o for o in placed}
	rows = {}
	for pc in plan.pieces:
		if pc.get("row"):
			rows.setdefault(pc["row"], []).append(pc)
	n = 0
	for prefix, pcs in sorted(rows.items()):
		if prefix not in WALL_ROWS:
			continue
		toward = []
		for pc in pcs:
			o = by_id.get("town_" + pc["id"])
			if o is None or "breakable" not in o:
				toward.append(0)
				continue
			hr = math.radians(o["h"])
			toward.append(1 if (math.cos(hr) * pc["t"][0] + math.sin(hr) * pc["t"][1]) * o["rem_side"] > 0 else -1)
		for i in range(len(pcs) + 1):
			prev = pcs[i - 1] if i > 0 else None
			nxt = pcs[i] if i < len(pcs) else None
			ok_prev = prev is None or toward[i - 1] == 1
			ok_next = nxt is None or toward[i] == -1
			if not (ok_prev and ok_next) or (prev is None and nxt is None):
				continue
			if (prev is None and not WALL_ROWS[prefix][0]) or (nxt is None and not WALL_ROWS[prefix][1]):
				continue
			ref = prev or nxt
			t = ref["t"]
			dv = VL.dirv(ref["door"])
			w_ref, d_ref = ref["size"][0], ref["size"][1]
			if prev is not None:
				fp = (prev["c"][0] + dv[0] * prev["size"][1] / 2.0 + t[0] * (prev["size"][0] / 2.0 + prev["gap"] / 2.0), prev["c"][1] + dv[1] * prev["size"][1] / 2.0 + t[1] * (prev["size"][0] / 2.0 + prev["gap"] / 2.0))
			else:
				fp = (nxt["c"][0] + dv[0] * nxt["size"][1] / 2.0 - t[0] * (nxt["size"][0] / 2.0 + 0.5), nxt["c"][1] + dv[1] * nxt["size"][1] / 2.0 - t[1] * (nxt["size"][0] / 2.0 + 0.5))
			deep = max(pc["size"][1] for pc in (prev, nxt) if pc is not None)
			p0 = (fp[0] - dv[0] * (deep + 0.6), fp[1] - dv[1] * (deep + 0.6))
			p1 = (p0[0] - dv[0] * WALL_SPAN, p0[1] - dv[1] * WALL_SPAN)
			n += plan.link("wall", "tw_%s_%d" % (prefix, i), p0, p1, "wall_low", end_gap=0.0)
	return n


def _window_polys(pieces_obs):
	"""[(polygon, margin)] decoration keeps out of: the drive-strip ends of every breakable house, the buildings (2.0 m) and the strip itself."""
	out = []
	for o in pieces_obs:
		po = gm.box_poly(o["c"], o["size"], o["h"])
		out.append((po, 2.2))
		if "breakable" in o:
			strip, ends = VL.strip_of(as_map_obstacle(o))
			out.append((strip, 0.5))
			for e in ends:
				out.append((e, 1.6))
	return out


def _cobble_pts(roads, rid):
	lo, hi, axis, w = COBBLE[rid]
	k = 0 if axis == "x" else 1
	pts = [q for q in resample(roads[rid]["pts"], 1.0) if lo <= q[k] <= hi]
	return pts, w


ROAD_W = {"cross_map": 16.0, "crossing_c": 14.0, "crossing_w": 14.0, "crossing_e": 14.0}  # cobbled roadway width of each town street (round 3c: the rest of the corridor is verge + pavement, all of it stays drivable)
VERGE_W = 2.5  # packed-earth / worn-grass verge between the roadway and the pavement
SQUARE_ZONE = (-4.0, 36.0)  # Sc has no roadway / pavement inside the market square (z range)


def _offset(smp, lat):
	out = []
	for i, q in enumerate(smp):
		a_, c_ = smp[max(0, i - 1)], smp[min(len(smp) - 1, i + 1)]
		dx, dz = c_[0] - a_[0], c_[1] - a_[1]
		ln_ = math.hypot(dx, dz) or 1.0
		out.append((q[0] - dz / ln_ * lat, q[1] + dx / ln_ * lat))
	return out


def emit_ground(b, roads):
	"""The town's ground decals (call it after the roads are painted: later decals draw above): gardens, then per town street a cobbled roadway (`street`, 14-16 m),
	packed-earth verges (`verge`) and flagged pavements (`square`) out to the kerb line at the corridor edge (the whole corridor stays clear and drivable: splat only),
	then the market square paving (`square`, strips 10 m deep: a road decal is baked as a band round its centre line)."""
	for yid, (x0, z0, x1, z1) in sorted(YARDS.items()):
		b.ground("town_garden_" + yid, "garden", (x0 + x1) / 2.0, (z0 + z1) / 2.0, x1 - x0, z1 - z0, 0.0, mirror=False)
	lines = {rid: resample(roads[rid]["pts"], 1.0) for rid in COBBLE}

	def other_zone(q, rid):  # inside the roadway + verge of another town street: no pavement / verge there
		for oid, pts in lines.items():
			if oid == rid:
				continue
			if min(math.hypot(q[0] - c[0], q[1] - c[1]) for c in pts[::3]) < ROAD_W[oid] / 2.0 + VERGE_W + 1.0:
				return True
		return False

	k = 0
	for rid in sorted(COBBLE):
		pts, w = _cobble_pts(roads, rid)
		smp = resample(pts, 6.0)
		rw = ROAD_W[rid]
		half = roads[rid]["width_m"] / 2.0 + KERB
		pw = half - rw / 2.0 - VERGE_W
		keep = [not (rid == "crossing_c" and SQUARE_ZONE[0] - 1.0 <= q[1] <= SQUARE_ZONE[1] + 1.0) for q in smp]  # Sc: nothing inside the square
		for part, lat, width, look, cross in (("rw", 0.0, rw, "street", False), ("vg-", -(rw / 2.0 + VERGE_W / 2.0), VERGE_W, "verge", True), ("vg+", rw / 2.0 + VERGE_W / 2.0, VERGE_W, "verge", True),
				("pv-", -(rw / 2.0 + VERGE_W + pw / 2.0), pw, "square", True), ("pv+", rw / 2.0 + VERGE_W + pw / 2.0, pw, "square", True)):
			off = _offset(smp, lat)
			run, runs = [], []
			for i, q in enumerate(off):
				ok = keep[i] and not (cross and other_zone(smp[i], rid))
				if ok:
					run.append(q)
				elif run:
					runs.append(run)
					run = []
			if run:
				runs.append(run)
			for r_i, rn in enumerate(runs):
				if len(rn) < 2:
					continue
				for i in range(len(rn) - 1):
					a, c = rn[i], rn[i + 1]
					k += 1
					dx, dz = c[0] - a[0], c[1] - a[1]
					ln = math.hypot(dx, dz)
					b.ground("town_%s_%s_%d_%03d" % (part.replace("-", "m").replace("+", "p"), rid.replace("crossing_", "x"), r_i, k), look, (a[0] + c[0]) / 2.0, (a[1] + c[1]) / 2.0, width + 0.3, ln + 3.0,
						math.degrees(math.atan2(dx, -dz)), mirror=False)
	n_strip = int(round(SQUARE[3] / 10.0))
	for k_ in range(n_strip):
		zc = SQUARE[1] - SQUARE[3] / 2.0 + (k_ + 0.5) * SQUARE[3] / n_strip
		b.ground("town_sq_%s" % "abcdefgh"[k_], SQUARE_LOOK, SQUARE[0], zc, SQUARE[2], SQUARE[3] / n_strip + 0.4, 0.0, mirror=False)


def emit(b, plan, roads):
	"""Adds the town to builder `b` (inside an asym block): ground decals (cobbled streets, the square, gardens), the buildings with remnants, walls, garden trees.
	Returns the info dict for the sidecar and the checks."""
	import lanes_03 as L
	info = {"houses": [], "solid": [], "sheds": [], "walls": [], "trees": [], "pieces": {}, "square": {"c": [SQUARE[0], SQUARE[1]], "size": [SQUARE[2], SQUARE[3]]}, "dressing": [], "drive_routes": []}
	existing = [(o, gm.poly_of(o)) for o in b.result()["obstacles"] if o.get("terrain") != "water"]
	# ---- buildings: pick a remnant side whose drive strip opens onto free ground at both ends (the church keeps its tower end) ----
	objs = []
	for pc in plan.pieces:
		o = piece_obstacle(pc, None)
		objs.append((pc, o))
	others = existing + [(as_map_obstacle(o), gm.box_poly(o["c"], o["size"], o["h"])) for _, o in objs]
	placed = []
	for pc, o in objs:
		if pc["role"] in VL.BREAKABLE_ROLES:
			order = [pc["rem"]] if pc["rem"] else ([1, -1] if hash01("rem", pc["id"]) < 0.5 else [-1, 1])
			ok = None
			for sd in order:
				o2 = piece_obstacle(pc, sd)
				if L.strip_free(as_map_obstacle(o2), others):
					ok = o2
					break
			if ok is None:
				info["solid"].append("town_" + pc["id"])
				ok = piece_obstacle(pc, None)
			o = ok
		placed.append(o)
	for o in placed:
		b.box(o["id"], o["look"], o["c"][0], o["c"][1], o["size"][0], o["size"][1], o["h"], o["height"], o["height_m"], mirror=False)
		d = b.items[-1].d
		if "breakable" in o:
			d["breakable"] = o["breakable"]
			info["houses"].append(o["id"])
		if "prop" in o:
			d["prop"] = o["prop"]
		info["pieces"][o["id"]] = {"look": o["look"], "prop": o.get("prop"), "center": [gm.r1(o["c"][0]), gm.r1(o["c"][1])], "size": list(o["size"]), "heading_deg": o["h"]}
	# ---- low garden walls on the plot lines behind the terraces ----
	plan.runs = []
	plan.posts = []
	row_walls(plan, placed)
	for rn in plan.runs:
		r = VL.ROLES[rn["role"]]
		o = dict(id="town_" + rn["id"], look=r["look"], c=rn["c"], size=rn["size"], h=gm.r1(rn["h"]), height="high", height_m=r["h"])
		b.box(o["id"], o["look"], o["c"][0], o["c"][1], o["size"][0], o["size"][1], o["h"], o["height"], o["height_m"], mirror=False)
		d = b.items[-1].d
		d["breakable"] = {"kind": "wall"}
		if r.get("kit") and r["kit"] in VL.KIT_PROPS:
			d["prop"] = r["kit"]
		info["walls"].append(o["id"])
	# ---- solid outbuildings and sheds in the yards (cover; never in a strip window) ----
	bad = _window_polys(placed) + [(gm.box_poly(rn["c"], rn["size"], rn["h"]), 1.5) for rn in plan.runs]
	k = 0
	for yid, roles in sorted(YARD_PIECES.items()):
		x0, z0, x1, z1 = YARDS[yid]
		cands = []
		zc = z0 + 3.0
		while zc <= z1 - 3.0:
			xc = x0 + 3.0
			while xc <= x1 - 3.0:
				cands.append((hash01("yp", yid, xc, zc), xc, zc))
				xc += 2.0
			zc += 2.0
		cands.sort()
		for role in roles:
			r = VL.ROLES[role]
			w0, d0, h0 = r["size"]
			for _, xc, zc in cands:
				door = (0.0, 90.0, 180.0, 270.0)[int(hash01("yd", yid, xc, zc) * 4) % 4]
				c = (gm.r1(xc), gm.r1(zc))
				pcx = dict(id="yp%d" % (k + 1), role=role, c=c, size=(w0, d0, h0), door=door, rem=None)
				po = gm.box_poly(c, (w0, d0), VL.heading_of(pcx))
				if any(gm.poly_dist(po, q) < mg for q, mg in bad):
					continue
				if any(not (x0 - 0.2 <= q[0] <= x1 + 0.2 and z0 - 0.2 <= q[1] <= z1 + 0.2) for q in po):
					continue
				k += 1
				o = piece_obstacle(pcx, None)
				o["id"] = "town_yp_%s_%d" % (yid, k)
				b.box(o["id"], o["look"], o["c"][0], o["c"][1], o["size"][0], o["size"][1], o["h"], o["height"], o["height_m"], mirror=False)
				if "prop" in o:
					b.items[-1].d["prop"] = o["prop"]
				info["sheds"].append(o["id"])
				placed.append(o)
				bad.append((po, 2.0))
				break
	# ---- garden trees: a jittered grid in the yards, clear of strips, buildings and walls ----
	n = 0
	for yid, (x0, z0, x1, z1) in sorted(YARDS.items()):
		zc = z0 + 2.5
		row = 0
		while zc <= z1 - 1.5:
			xc = x0 + 2.0 + (1.7 if row % 2 else 0.0)
			while xc <= x1 - 1.5:
				q = (xc + (hash01("tx", yid, xc, zc) - 0.5) * 2.0, zc + (hash01("tz", yid, xc, zc) - 0.5) * 2.0)
				xc += 3.6
				if hash01("tk", yid, q) > 0.34:
					continue
				tp = gm.box_poly(q, (2.0, 2.0), 0.0)
				if any(gm.poly_dist(tp, po) < mg for po, mg in bad):
					continue
				if math.hypot(q[0] - SQUARE[0], q[1] - SQUARE[1]) < 26.0:
					continue
				n += 1
				if b.tree("town_tree_%02d" % n, q[0], q[1]):
					info["trees"].append("town_tree_%02d" % n)
			zc += 3.6 * 0.866
			row += 1
	# ---- yard props (view-only dressing): woodpiles, carts, laundry, troughs on free spots of the yards ----
	yard_dr = []
	for yid, (x0, z0, x1, z1) in sorted(YARDS.items()):
		for pr, step, seed in (("vk_woodpile", 5.0, 1), ("vk_laundry_line", 7.0, 2), ("vk_cart_farm", 9.0, 3), ("vk_trough", 8.0, 4)):
			fp = VL.KIT[pr]["footprint_m"] if pr in VL.KIT else (2.0, 1.0)
			best = None
			zc = z0 + 2.0
			while zc <= z1 - 2.0 and best is None:
				xc = x0 + 2.0
				while xc <= x1 - 2.0:
					q = (gm.r1(xc), gm.r1(zc))
					xc += 1.5
					if hash01("dr", yid, pr, q) > 0.12:
						continue
					hd = (0.0, 90.0)[int(hash01("dh", yid, pr, q) * 2) % 2]
					dp = gm.box_poly(q, (max(fp[0], 1.5), max(fp[1], 1.2)), hd)
					if any(gm.poly_dist(dp, po) < max(mg - 1.0, 0.6) or gm.poly_overlap(dp, po) for po, mg in bad):
						continue
					if any(math.hypot(q[0] - t[1][0], q[1] - t[1][1]) < 3.0 for t in yard_dr):
						continue
					if any(gm.pt_poly_dist(q, gm.poly_of(o2)) < 1.0 for o2, _ in [(x, 0) for x in []]):
						continue
					best = (pr, q, hd)
					break
				zc += 1.5
			if best:
				yard_dr.append((best[0], best[1], best[2]))
	# ---- decor (view-only): stalls, benches, lamps along the square's fronts and a fountain in its south-west corner, off every drive line (Sc x +-14, M) ----
	dec = []
	for k_, z in enumerate((2.0, 8.0, 14.0, 20.0, 26.0)):
		dec.append(("vt_market_stall", (-22.5, z), 90.0) if k_ % 2 == 0 else ("vt_bench", (-27.6, z), 90.0))
		dec.append(("vt_market_stall", (22.5, z + 2.0), 270.0) if k_ % 2 == 1 else ("vt_bench", (27.6, z + 2.0), 270.0))
	dec.append(("vt_fountain", (-22.0, 31.0), 0.0))
	for x, z in ((-28.0, -2.5), (28.0, -2.5), (-28.0, 34.5), (28.0, 34.5), (-16.5, 34.5), (16.5, 34.5), (-28.0, 15.0), (28.0, 15.0)):
		dec.append(("vt_lamp", (x, z), 0.0))
	for k_, (pr, c, h) in enumerate(dec + yard_dr + [("vk_gateposts_stone", c, h) for pr_, c, h in plan.posts]):
		info["dressing"].append(dict(id="town_dr_%d" % (k_ + 1), prop=pr, center=[gm.r1(c[0]), gm.r1(c[1])], heading_deg=gm.r1(h)))
	return info


# --------------------------------------------------------------------------------------------------------------
# drive routes and checks
# --------------------------------------------------------------------------------------------------------------
TOWN_ROUTE_W = 14.0  # declared width of the routes through the square (two Tigers abreast: 13 m)


def drive_routes(roads):
	"""The routes the harness drives through the town (kind `town`): diagonals through the market square from M to the middle street Sc (the future objective sits on
	them), filleted (R 30 m) like the village routes. The roads themselves (M, Sc, the outer crossings) are the plan's existing routes."""
	out = []
	for rid, sx in (("town_square_nw_se", -1.0), ("town_square_ne_sw", 1.0)):
		ctrl = [(sx * 46.0, -19.6), (sx * 30.0, -20.6), (sx * 18.0, -10.0), (sx * 8.0, 4.0), (-sx * 2.0, 16.0), (-sx * 7.0, 28.0), (-sx * 7.5, 42.0), (-sx * 4.0, 56.0), (0.0, 66.0)]
		pts = VL.fillet(ctrl, 30.0, 2.0)
		out.append({"id": rid, "kind": "town", "points": [[gm.r1(x), gm.r1(z)] for x, z in resample(pts, 5.0)], "width_m": TOWN_ROUTE_W})
	return out


def checks(m, info, roads):
	"""Town checks on the built map `m` (intact state): street clear widths (buildings keep their kerb from every street), the opposing pass of two hulls along every
	street, the market square empty, facades facing a street or the square, nothing breakable inside a street corridor. Returns (errors, numbers)."""
	errs, num = [], {}
	town = [o for o in m["obstacles"] if o["id"].startswith("town_") and o["id"] != "town"]
	houses = [o for o in town if o.get("breakable", {}).get("kind") == "house" or o.get("look") in ("house", "barn")]
	solids = [(o["id"], gm.poly_of(o)) for o in town if o.get("look") in ("house", "barn", "wall")]
	line = {}
	for rid in COBBLE:
		lo, hi, axis, w = COBBLE[rid]
		k = 0 if axis == "x" else 1
		line[rid] = [q for q in resample(roads[rid]["pts"], 1.0) if lo <= q[k] <= hi]
	# 1. street clear widths: every building / wall keeps its kerb from the centre lines of the streets
	worst = 1e9
	for rid, pts in line.items():
		half = roads[rid]["width_m"] / 2.0
		for oid, po in solids:
			bb = gm.bbox(po)
			d = min(gm.pt_poly_dist(q, po) for q in pts[::2] if bb[0] - half - 4 <= q[0] <= bb[2] + half + 4 and bb[1] - half - 4 <= q[1] <= bb[3] + half + 4) if any(bb[0] - half - 4 <= q[0] <= bb[2] + half + 4 and bb[1] - half - 4 <= q[1] <= bb[3] + half + 4 for q in pts[::2]) else 99.0
			worst = min(worst, d - half)
			if d < half + 1.0 - 1e-6:
				errs.append("town: %s stands only %.1f m from the centre line of %s (clear half width %.0f m + 1 m kerb)" % (oid, d, rid, half))
	num["street_kerb_min_m"] = round(worst, 2)
	# 2. opposing pass: two hulls side by side (centre lines 6.2 m apart) along every street keep 1.5 m to every solid thing
	polys = VL.solid_polys(m)
	town_polys = [t for t in polys if t[0].startswith("town_")]
	sweep = {}
	for rid, pts in line.items():
		for sg in (1.0, -1.0):
			off = []
			for i, q in enumerate(pts):
				a, c = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
				dx, dz = c[0] - a[0], c[1] - a[1]
				ln = math.hypot(dx, dz) or 1.0
				off.append((q[0] - dz / ln * 3.1 * sg, q[1] + dx / ln * 3.1 * sg))
			wh, wd = VL.sweep_line(town_polys, off[::2])
			sweep["%s%+d" % (rid, int(sg))] = round(wh[0], 2)
			if wh[0] < VL.SWEEP_CLEAR:
				errs.append("town: two hulls abreast on %s pass %.2f m from %s (>= %.1f m)" % (rid, wh[0], wh[2], VL.SWEEP_CLEAR))
	num["opposing_pass_hull_gap_m"] = sweep
	# 3. the market square is empty (nothing solid or soft inside it; its middle disc is the objective's)
	cx, cz, w, d = SQUARE
	sq = gm.box_poly((cx, cz), (w, d), 0.0)
	for o in m["obstacles"]:
		if o.get("terrain") == "water":
			continue
		po = gm.poly_of(o)
		if gm.bbox_gap(sq, po) == 0.0 and gm.poly_overlap(sq, po):
			errs.append("town: %s stands inside the market square" % o["id"])
	# 4. facades face a street or the square: the door point has a clear way to the nearest street centre line (or the square) of <= 22 m
	targets = [q for pts in line.values() for q in pts[::2]] + [(cx + dx, cz + dz) for dx in (-w / 2, -w / 4, 0.0, w / 4, w / 2) for dz in (-d / 2, -d / 4, 0.0, d / 4, d / 2)]
	for o in houses:
		if not o["id"].startswith("town_") or o["id"].startswith("town_yp_"):
			continue
		hv = VL.dirv(o.get("heading_deg", 0.0) + 180.0)
		dp = (o["center"][0] + hv[0] * (o["size"][1] / 2.0 + 0.5), o["center"][1] + hv[1] * (o["size"][1] / 2.0 + 0.5))
		def cosof(t):
			dd = math.hypot(t[0] - dp[0], t[1] - dp[1])
			return ((t[0] - dp[0]) * hv[0] + (t[1] - dp[1]) * hv[1]) / max(dd, 1e-6)
		front = [t for t in targets if cosof(t) >= 0.5] or targets  # the nearest street point inside the facade's cone
		q = min(front, key=lambda t: math.hypot(t[0] - dp[0], t[1] - dp[1]))
		dist = math.hypot(q[0] - dp[0], q[1] - dp[1])
		cosang = cosof(q)
		blocked = None
		for oid, po in solids:
			if oid == o["id"]:
				continue
			for t in range(1, int(dist)):
				pt = (dp[0] + (q[0] - dp[0]) * t / dist, dp[1] + (q[1] - dp[1]) * t / dist)
				if gm.point_in_convex(pt, po):
					blocked = oid
					break
			if blocked:
				break
		if dist > 22.0 or cosang < 0.5 or blocked:
			errs.append("town: the facade of %s does not face a street (door point %.1f m from the nearest street / square, cos %.2f%s)" % (o["id"], dist, cosang, ", blocked by " + blocked if blocked else ""))
	# 5. nothing breakable or solid in a street corridor (the roads' corridor check covers solids; this lists the breakable ones explicitly)
	for rid, pts in line.items():
		half = roads[rid]["width_m"] / 2.0
		for o in town:
			if o.get("breakable") and o.get("look") not in ("tree",):
				po = gm.poly_of(o)
				if any(gm.pt_poly_dist(q, po) < half for q in pts[::3] if abs(q[0] - o["center"][0]) < half + 14 and abs(q[1] - o["center"][1]) < half + 14):
					errs.append("town: breakable %s stands in the corridor of %s" % (o["id"], rid))
	num["buildings"] = len([o for o in houses if not o["id"].startswith("town_yp_")])
	num["breakable_houses"] = len([o for o in houses if o.get("breakable")])
	num["walls"] = len([o for o in town if o.get("look") == "wall"])
	return errs, num
