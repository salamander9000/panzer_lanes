"""Flank tracks of the lanes_03v2 proposal, round 2 (tools/maps/lanes_03v2.py): a winding forest corridor with a varying width (14-30 m), pockets
that hold cover, loops (the path splits round a rock outcrop or a forest block and rejoins), side exits into clearings, and the forest
blocks that close the map corners behind the HQs. Own work, Python 3 stdlib only.

A track is built in two pieces (west: lane mouth -> x 0, east: x 0 -> lane mouth) in the north frame; the south track is the 180 degree
rotation of the north one (the pieces swap halves), so the whole system stays point-symmetric. `make_piece` turns coarse route points
into a smooth route (Catmull-Rom), walls at +- the half widths, forest strips behind the walls, the loop islands, the pocket items and the
corridor discs (the gate coverage check blocks them).
"""

import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
import lanes_v2_lib as v2  # noqa: E402
from lanes_rework_lib import sample, plen, strictify, douglas_peucker  # noqa: E402

BAND_X = 103.0
LOOP_HALF = 23.0  # |wall| at a loop with the island on the route (island half width 5.5 + a branch of 15 m); u0 shifts it
ISLAND_HALF = 5.5
BRANCH = 14.5  # centre of a branch from the island centre = ISLAND_HALF + 7.5
POCKET_ADD = 9.0
ZZ_AMP, ZZ_PITCH, ZZ_SEED = 4.0, 52.0, 0  # round 2 playtest: gentler bends (5 -> 4 m)
TEETH = False  # round 2 playtest: no teeth (the wall buttresses that reached to 1 m from the route made a slalom with wedge pockets); the corridor is smooth, 2 x 13.6 m wide
BUTT_H = 13.3  # half width of the corridor at a buttress (the rock leaves 14 m to the opposite wall)
BUTT_PITCH = 26.0
TOOTH_TIP = 1.0  # sideways swing of the route (m) and the distance between two bends (m)
STEP = 13.0
LOOP_TOOTH = 13.0  # distance of the two teeth beside a rock loop from its centre (m)
LOOP_CLEAR = 15.0  # lattice teeth keep this far from a rock loop (m)


# --------------------------------------------------------------------------------------------------------------
# curve helpers
# --------------------------------------------------------------------------------------------------------------
def catmull(pts, step=STEP, sub=24):
	"""Smooth curve through `pts` (Catmull-Rom, ends doubled), resampled every `step` m of arc (the last point is kept)."""
	p = [pts[0]] + list(pts) + [pts[-1]]
	dense = [pts[0]]
	for i in range(1, len(p) - 2):
		p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
		for k in range(1, sub + 1):
			t = k / float(sub)
			t2, t3 = t * t, t * t * t
			dense.append(tuple(0.5 * ((2 * p1[c]) + (-p0[c] + p2[c]) * t + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t2 + (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t3) for c in (0, 1)))
	total = plen(dense)
	n = max(2, int(round(total / step)))
	out = []
	run, j = 0.0, 0
	seg = [0.0]
	for a, b in zip(dense, dense[1:]):
		seg.append(seg[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
	for k in range(n + 1):
		target = total * k / float(n)
		while j < len(seg) - 2 and seg[j + 1] < target:
			j += 1
		t = (target - seg[j]) / max(1e-9, seg[j + 1] - seg[j])
		out.append((dense[j][0] + (dense[j + 1][0] - dense[j][0]) * t, dense[j][1] + (dense[j + 1][1] - dense[j][1]) * t))
	return out


def unit_normals(pts):
	nm = v2.miter_normals(pts)
	out = []
	for n in nm:
		ln = math.hypot(*n)
		out.append((n[0] / ln, n[1] / ln))
	return out


def bump(s, c, core, taper):
	"""1 within `core` m of c, falling smoothly to 0 over `taper` m."""
	d = abs(s - c)
	if d <= core:
		return 1.0
	if d >= core + taper:
		return 0.0
	t = (d - core) / taper
	return 1.0 - t * t * (3.0 - 2.0 * t)


def arcs(pts):
	out = [0.0]
	for a, b in zip(pts, pts[1:]):
		out.append(out[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
	return out


def nearest_arc(pts, ss, p):
	i = min(range(len(pts)), key=lambda k: (pts[k][0] - p[0]) ** 2 + (pts[k][1] - p[1]) ** 2)
	return ss[i], i


# --------------------------------------------------------------------------------------------------------------
# coarse routes and features of the two pieces (north frame)
# --------------------------------------------------------------------------------------------------------------
def zigzag(anchors, amp, pitch, calm, rr):
	"""Route nodes every `pitch` m along the polyline `anchors`, pushed sideways by +-amp m alternately (smaller near the points of `calm`:
	(x, z, radius, factor) tuples, and zero for the first / last node), so the track bends every `pitch` m."""
	ss = arcs(anchors)
	total = ss[-1]
	n = max(2, int(round(total / pitch)))
	out = []
	sign = 1.0 if ZZ_SEED % 2 == 0 else -1.0
	for k in range(n + 1):
		t = total * k / float(n)
		j = 0
		while j < len(ss) - 2 and ss[j + 1] < t:
			j += 1
		u = (t - ss[j]) / max(1e-9, ss[j + 1] - ss[j])
		x = anchors[j][0] + (anchors[j + 1][0] - anchors[j][0]) * u
		z = anchors[j][1] + (anchors[j + 1][1] - anchors[j][1]) * u
		tx, tz = anchors[j + 1][0] - anchors[j][0], anchors[j + 1][1] - anchors[j][1]
		ln = math.hypot(tx, tz)
		nx, nz = -tz / ln, tx / ln
		f = 1.0
		if k == 0 or k == n:
			f = 0.0
		for cx, cz, rad, fac in calm:
			if math.hypot(x - cx, z - cz) < rad:
				f = min(f, fac)
		a = amp * f * rr.uniform(0.85, 1.1)
		out.append((x + nx * a * sign, z + nz * a * sign))
		sign = -sign
	return out


def pieces_spec(lane_z):
	"""Coarse route points and features of the north track's west and east piece. `lane_z(x)` = z of the north lane."""
	rr = random.Random("zigzag:%s" % ZZ_SEED)
	w_anchor = [(-283.0, lane_z(-283.0)), (-306, -58), (-304, -84), (-322, -112), (-318, -140), (-296, -178), (-258, -199), (-214, -208), (-172, -209),
		(-132, -208), (-98, -202), (-62, -203), (-30, -203), (0, -202)]
	e_anchor = [(0, -202), (30, -203), (62, -203), (98, -202), (132, -208), (172, -209), (214, -208), (258, -199), (296, -178), (318, -140),
		(322, -112), (304, -84), (314, -58), (283.0, lane_z(283.0))]
	calm_w = [(-170, -209, 46, 0.1), (-262, -199, 24, 0.0), (-283, -35, 36, 0.0), (0, -202, 40, 0.0)]
	calm_e = [(170, -209, 46, 0.1), (262, -199, 24, 0.0), (283, -35, 36, 0.0), (0, -202, 40, 0.0)]
	west = {
		"route": zigzag(w_anchor, ZZ_AMP, ZZ_PITCH, calm_w, rr),
		"loops": [{"at": (-262, -199), "kind": "rock", "u0": 0.0}, {"at": (0, -202), "kind": "forest", "u0": 0.0}],
		"pockets": [{"at": (-304, -84), "side": -1, "kind": "wall"}, {"at": (-190, -209), "side": -1, "kind": "rocks"},
			{"at": (-124, -204), "side": +1, "kind": "wreck"}],
		"exits": [{"at": (-60.0, -199.5), "snap": False}],  # round 2: the exit stands where the village entry F1 is (lanes_03_villages.entries), not at a tooth
	}
	east = {
		"route": zigzag(e_anchor, ZZ_AMP, ZZ_PITCH, calm_e, rr),
		"loops": [{"at": (0, -202), "kind": "forest", "u0": 0.0, "island": False}, {"at": (262, -199), "kind": "rock", "u0": 0.0}],
		"pockets": [{"at": (214, -204), "side": +1, "kind": "rocks"},
			{"at": (304, -84), "side": -1, "kind": "wreck"}, {"at": (296, -178), "side": -1, "kind": "trees"}],
		"exits": [{"at": (64.0, -199.5), "snap": False}],  # round 2: village entry F2
	}
	return {"w": west, "e": east}


def rot_pt(p):
	return (-p[0], -p[1])


def rotate_spec(spec, exit_at=None):
	"""The 180 degree rotation of a piece spec (the south track); `exit_at` puts its exit elsewhere (the south village's flank entries are not the rotation of the north ones)."""
	out = {"route": [rot_pt(p) for p in spec["route"]], "loops": [{"at": rot_pt(l["at"]), "kind": l["kind"], "u0": l.get("u0", 0.0), "island": l.get("island", True)} for l in spec["loops"]],
		"pockets": [{"at": rot_pt(p["at"]), "side": p["side"], "kind": p["kind"]} for p in spec["pockets"]],
		"exits": [{"at": (exit_at if exit_at else rot_pt(e["at"])), "snap": e.get("snap", True)} for e in spec["exits"]]}
	return out


# --------------------------------------------------------------------------------------------------------------
# a piece
# --------------------------------------------------------------------------------------------------------------
def make_piece(key, spec, seed, seed_key=None):
	"""All geometry of one piece of a track in its own frame (inner side = left normal = the side of the lane)."""
	rr = random.Random("track:%s:%s" % (seed_key or key, seed))
	R = catmull(spec["route"])
	# the two pieces meet at x = 0 with horizontal walls: the node next to the junction lies on the same z
	if abs(R[-1][0]) < 0.6 and len(R) > 3:
		R[-2] = (R[-2][0], R[-1][1])
	if abs(R[0][0]) < 0.6 and len(R) > 3:
		R[1] = (R[1][0], R[0][1])
	ss = arcs(R)
	nrm = unit_normals(R)
	n = len(R)
	# features -> arc positions
	loops = []
	for lp in spec["loops"]:
		s, i = nearest_arc(R, ss, lp["at"])
		loops.append({"s": s, "i": i, "kind": lp["kind"], "at": R[i], "u0": lp.get("u0", 0.0), "island": lp.get("island", True)})
	pockets = []
	for pk in spec["pockets"]:
		s, i = nearest_arc(R, ss, pk["at"])
		pockets.append({"s": s, "i": i, "side": pk["side"], "kind": pk["kind"], "at": R[i]})
	exits = []
	for ex in spec["exits"]:
		s, i = nearest_arc(R, ss, ex["at"])
		exits.append({"s": s, "i": i, "at": R[i], "snap": ex.get("snap", True)})
	# wall teeth: the walls alternately reach in to 1 m from the route, 26 m apart, so that the passage (>= 14 m to the opposite wall)
	# weaves from side to side: no straight line of sight longer than about two teeth
	butts = []
	side = 1 if rr.random() < 0.5 else -1
	side0 = side
	total = ss[-1]
	mouth_first = abs(R[0][1]) < abs(R[-1][1])
	d_mouth = (lambda s_: s_) if mouth_first else (lambda s_: total - s_)  # arc distance from the lane mouth
	s_cur = 38.0 if mouth_first else 8.0
	# the rock loops: a tooth stands just outside the window of the loop on both sides (LOOP_TOOTH m from its centre, on alternate sides),
	# lattice teeth keep LOOP_CLEAR m from it
	fixed = []
	for f in loops:
		if f["kind"] == "forest":
			continue
		for sg in (-1, 1):
			jj = min(range(n), key=lambda k: abs(ss[k] - (f["s"] + sg * LOOP_TOOTH)))
			if abs(R[jj][0]) > 15.5:
				fixed.append({"s": ss[jj], "i": jj})
	while s_cur < (total - 8.0 if mouth_first else total - 38.0):
		j = min(range(n), key=lambda k: abs(ss[k] - s_cur))
		ok = abs(R[j][0]) > 18.0 and all(abs(ss[j] - f["s"]) >= (20.0 if f["kind"] == "forest" else LOOP_CLEAR) for f in loops)
		ok = ok and all(abs(ss[j] - fx["s"]) >= 20.0 for fx in fixed)
		if not ok and abs(R[j][0]) <= 18.0 and s_cur < 34.0:  # inside the junction: the first tooth comes right after it
			s_cur += 3.0
			continue
		if ok:
			butts.append({"s": ss[j], "i": j, "side": 0})
		side = -side
		s_cur += BUTT_PITCH
	butts += [dict(fx, side=0) for fx in fixed]
	if not TEETH:
		butts = []
	butts.sort(key=lambda b_: b_["s"])
	for k, bt in enumerate(butts):  # alternate the sides along the track
		bt["side"] = side0 if k % 2 == 0 else -side0
	# pockets sit at a tooth, on the side without the tooth; exits at a tooth of the outer wall (the inner wall has the gap)
	def station(pt, want_side=None):
		cand = [b_ for b_ in butts if want_side is None or b_["side"] == want_side]
		return min(cand, key=lambda b_: abs(b_["s"] - pt["s"])) if cand else None
	for pk in pockets:
		st = station(pk)
		if st is not None and abs(st["s"] - pk["s"]) < 40.0:
			pk["s"], pk["i"], pk["side"], pk["at"] = st["s"], st["i"], -st["side"], R[st["i"]]
	for ex in exits:
		st = station(ex, -1) if ex.get("snap", True) else None
		if st is not None and abs(st["s"] - ex["s"]) < 40.0:
			ex["s"], ex["i"], ex["at"] = st["s"], st["i"], R[st["i"]]
	ph = [rr.uniform(0, 6.28) for _ in range(4)]
	h_in, h_out, ro, ra, loopw = [], [], [], [], []
	for i in range(n):
		s = ss[i]
		ramp = max(0.0, min(1.0, (d_mouth(s) - 34.0) / 18.0))
		wide = 13.6 + (BUTT_H - 13.6) * ramp  # the narrow mouth zones widen to the full corridor
		hi, ho = wide, wide
		lw, u0 = 0.0, 0.0
		for lp in loops:
			w_ = bump(s, lp["s"], 9.0, 13.0)
			if w_ > lw:
				lw, u0 = w_, lp["u0"]
		for bt in butts:
			tw = bump(s, bt["s"], 2.0, 11.0)
			if bt["side"] > 0:
				hi = hi - (hi - TOOTH_TIP) * tw
			else:
				ho = ho - (ho - TOOTH_TIP) * tw
		shift = 0.5 * (hi - ho)  # the passage between the teeth: its centre is where the route runs
		hi = hi * (1 - lw) + (LOOP_HALF + u0) * lw
		ho = ho * (1 - lw) + (LOOP_HALF - u0) * lw
		for pk in pockets:
			w = bump(s, pk["s"], 12.0, 8.0)
			if pk["side"] > 0:
				hi += POCKET_ADD * w
			else:
				ho += POCKET_ADD * w
		h_in.append(hi)
		h_out.append(ho)
		loopw.append(lw)
		ro.append(shift * (1 - lw) + (u0 + BRANCH) * lw)
		ra.append(shift * (1 - lw) + (u0 - BRANCH) * lw)
	# walls + strips behind them (strips are built by the caller with v2.strip_quads from these arrays)
	d_in, d_out = [], []
	for i in range(n):
		x, z = R[i]
		t_in = 6.5 + rr.uniform(0.0, 2.5)
		if 140.0 < abs(R[i][0]) < 200.0:
			t_in = 5.0  # behind the depot pillbox: the strip's far edge stays 6.3 m from it
		dx = abs(abs(x) - BAND_X)
		D = h_in[i] + t_in
		if dx < 28.0 and abs(z) > 150.0:  # the front band: the strip reaches |z| 158 (12 m behind the lane pillbox)
			tr = max(0.0, min(1.0, (dx - 10.0) / 6.0))  # round 2: the wide strip of the front band ends before the village pocket (x -86)
			D = (abs(z) - 158.0) * (1.0 - tr) + D * tr
			D = max(D, h_in[i] + 3.0)
		d_in.append(D)
		db = min(228.0 - abs(z), 448.0 - abs(x))
		t_out = 9.0 + rr.uniform(0.0, 5.0)
		Do = h_out[i] + t_out
		if db < 40.0:
			Do = max(h_out[i] + 3.0, db + 6.0)
		d_out.append(Do)
	for i in range(n):
		if abs(R[i][0]) < 0.6:  # the junction of the two pieces: the same walls on both sides
			hj = LOOP_HALF if any(abs(ss[i] - lp["s"]) < 1.0 for lp in loops) else BUTT_H
			h_in[i] = h_out[i] = hj
			d_in[i] = hj + 7.0
			d_out[i] = max(hj + 3.0, min(228.0 - abs(R[i][1]), 448.0 - abs(R[i][0])) + 6.0)
	piece = {"key": key, "R": R, "ss": ss, "normals": nrm, "h_in": h_in, "h_out": h_out, "d_in": d_in, "d_out": d_out, "loops": loops,
		"pockets": pockets, "exits": exits, "loopw": loopw, "butts": butts}
	piece["main"] = [(R[i][0] + nrm[i][0] * ro[i], R[i][1] + nrm[i][1] * ro[i]) for i in range(n)]
	piece["alts"] = []
	for lp in loops:
		idx = [i for i in range(n) if bump(ss[i], lp["s"], 8.0, 12.0) > 0.02]
		a, c = max(0, min(idx) - 1), min(n - 1, max(idx) + 1)
		piece["alts"].append([(R[i][0] + nrm[i][0] * ra[i], R[i][1] + nrm[i][1] * ra[i]) for i in range(a, c + 1)])
	piece["corridor"] = [(R[i][0], R[i][1], max(h_in[i], h_out[i]) + 4.0) for i in range(n)]
	# quads
	piece["quads_in"] = v2.strip_quads(R, h_in, d_in, +1)
	piece["quads_out"] = v2.strip_quads(R, h_out, d_out, -1)
	# exits: drop the inner quads whose node index lies within the exit
	drop = set()
	for ex in exits:
		for q in range(len(piece["quads_in"])):
			if abs(ss[min(q, n - 1)] - ex["s"]) <= 14.0:
				drop.add(q)
	piece["exit_quads"] = sorted(drop)
	# far edge of the outer strip (for the corner block)
	nm_m = v2.miter_normals(R)
	piece["outer_far"] = [(R[i][0] - nm_m[i][0] * d_out[i], R[i][1] - nm_m[i][1] * d_out[i]) for i in range(n)]
	return piece


def lens(centre, tangent, a, b, k=12):
	"""Convex lens / ellipse polygon: semi axis a along `tangent`, b across."""
	tx, tz = tangent
	nx, nz = -tz, tx
	pts = []
	for j in range(k):
		t = 2.0 * math.pi * j / k
		pts.append((centre[0] + tx * a * math.cos(t) + nx * b * math.sin(t), centre[1] + tz * a * math.cos(t) + nz * b * math.sin(t)))
	return pts


def island_polys(piece):
	"""One polygon per loop: the island the path splits round."""
	out = []
	for lp in piece["loops"]:
		if not lp.get("island", True):
			continue
		i = lp["i"]
		nrm = piece["normals"][i]
		t = (nrm[1], -nrm[0])  # tangent from the left normal (-tz, tx): t = (nz, -nx)
		c = (piece["R"][i][0] + nrm[0] * lp["u0"], piece["R"][i][1] + nrm[1] * lp["u0"])
		out.append({"kind": lp["kind"], "poly": lens(c, t, 8.4, ISLAND_HALF), "at": c})
	return out


def pocket_spots(piece):
	"""Where the cover item of each pocket stands: centre and tangent (the item sits 9.5 m in front of the pocket's back wall)."""
	out = []
	for pk in piece["pockets"]:
		i = pk["i"]
		nrm = piece["normals"][i]
		t = (nrm[1], -nrm[0])
		h = (piece["h_in"][i] if pk["side"] > 0 else piece["h_out"][i])
		u = pk["side"] * (h - 8.5)
		out.append({"kind": pk["kind"], "pos": (piece["R"][i][0] + nrm[0] * u, piece["R"][i][1] + nrm[1] * u), "tangent": t, "side": pk["side"],
			"wall": (piece["R"][i][0] + nrm[0] * pk["side"] * h, piece["R"][i][1] + nrm[1] * pk["side"] * h), "i": i})
	return out


# --------------------------------------------------------------------------------------------------------------
# ear clipping + convex merge (the corner blocks)
# --------------------------------------------------------------------------------------------------------------
def poly_area_signed(p):
	return sum(p[i][0] * p[(i + 1) % len(p)][1] - p[(i + 1) % len(p)][0] * p[i][1] for i in range(len(p))) / 2.0


def triangulate(poly):
	"""Ear clipping of a simple polygon: list of triangles (counter-clockwise)."""
	pts = list(poly)
	if poly_area_signed(pts) < 0:
		pts.reverse()
	tris = []
	guard = 0
	while len(pts) > 3 and guard < 5000:
		guard += 1
		n = len(pts)
		clipped = False
		for i in range(n):
			a, b, c = pts[i - 1], pts[i], pts[(i + 1) % n]
			cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
			if cr <= 1e-9:
				continue
			ok = True
			for q in pts:
				if q is a or q is b or q is c:
					continue
				if q == a or q == b or q == c:
					continue
				if (b[0] - a[0]) * (q[1] - a[1]) - (b[1] - a[1]) * (q[0] - a[0]) >= -1e-9 and (c[0] - b[0]) * (q[1] - b[1]) - (c[1] - b[1]) * (q[0] - b[0]) >= -1e-9 \
						and (a[0] - c[0]) * (q[1] - c[1]) - (a[1] - c[1]) * (q[0] - c[0]) >= -1e-9:
					ok = False
					break
			if ok:
				tris.append([a, b, c])
				pts.pop(i)
				clipped = True
				break
		if not clipped:
			# degenerate (collinear) vertex: drop the flattest one
			j = min(range(n), key=lambda k: abs((pts[k][0] - pts[k - 1][0]) * (pts[(k + 1) % n][1] - pts[k][1]) - (pts[k][1] - pts[k - 1][1]) * (pts[(k + 1) % n][0] - pts[k][0])))
			pts.pop(j)
	if len(pts) == 3:
		tris.append(pts)
	return tris


def merge_convex(polys):
	"""Greedy Hertel-Mehlhorn: merge pieces sharing an edge while the union stays convex."""
	polys = [list(p) for p in polys]
	changed = True
	while changed:
		changed = False
		for i in range(len(polys)):
			for j in range(i + 1, len(polys)):
				a, b = polys[i], polys[j]
				m = _try_merge(a, b)
				if m is not None:
					polys[i] = m
					polys.pop(j)
					changed = True
					break
			if changed:
				break
	return polys


def _try_merge(a, b):
	na, nb = len(a), len(b)
	for i in range(na):
		u, v = a[i], a[(i + 1) % na]
		for j in range(nb):
			if b[j] == v and b[(j + 1) % nb] == u:
				# a: ... u v ...; b: ... v u ... : insert b's vertices after v (in b order from u+1 round to v-1)
				merged = a[:i + 1]
				k = (j + 2) % nb
				while k != j:
					merged.append(b[k])
					k = (k + 1) % nb
				merged += a[i + 1:]
				if gm.is_convex(merged) and _strict_convex(merged):
					return merged
				return None
	return None


def _strict_convex(p):
	n = len(p)
	s = 0
	for i in range(n):
		a, b, c = p[i], p[(i + 1) % n], p[(i + 2) % n]
		cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
		if abs(cr) < 1e-9:
			continue
		sg = 1 if cr > 0 else -1
		if s == 0:
			s = sg
		elif sg != s:
			return False
	return True


def corner_polygon(piece, z_a, rect):
	"""Polygon of the corner block behind one track piece: the outer far edge of its strip (from the mouth end, where |z| >= z_a, up to
	the map edge), then along the map edge to the corner and back to the mouth side at |z| = z_a. rect = (x0, z0, x1, z1) inset bounds.
	Returns the vertex list (or [])."""
	pts = piece["outer_far"]
	x0, z0, x1, z1 = rect
	inside = lambda p: x0 <= p[0] <= x1 and z0 <= p[1] <= z1
	# walk from the mouth end: the mouth is the node nearest to the lane (|z| smallest)
	order = list(range(len(pts)))
	if abs(pts[0][1]) > abs(pts[-1][1]):
		order.reverse()
	walk = []
	for k in order:
		p = pts[k]
		if abs(p[1]) < z_a and not walk:
			continue
		walk.append(p)
	if not walk:
		return []
	out = [walk[0]]
	exit_pt = None
	for a_, b_ in zip(walk, walk[1:]):
		if inside(b_):
			out.append(b_)
			continue
		t_best = 1.0
		for (nx, nz, c) in ((1, 0, x1), (-1, 0, -x0), (0, 1, z1), (0, -1, -z0)):
			da = a_[0] * nx + a_[1] * nz - c
			db = b_[0] * nx + b_[1] * nz - c
			if da <= 0 < db:
				t_best = min(t_best, (-da) / (db - da))
		exit_pt = (a_[0] + (b_[0] - a_[0]) * t_best, a_[1] + (b_[1] - a_[1]) * t_best)
		out.append(exit_pt)
		break
	if exit_pt is None:
		return []
	sx = -1.0 if out[0][0] < 0 else 1.0
	sz = -1.0 if out[0][1] < 0 else 1.0
	cx = x0 if sx < 0 else x1
	cz = z0 if sz < 0 else z1
	return out + [(cx, cz), (cx, out[0][1])]
