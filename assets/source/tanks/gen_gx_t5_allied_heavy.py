#!/usr/bin/env python3
"""Spec generator of the garage-only Allied heavy T5 pieces: writes specs/gx_al_heavy5.json (hull, turret, heavy gun) and
specs/gx_al_heavy5_variants.json (base copies + the heavy howitzer).

    python3 assets/source/tanks/gen_gx_t5_allied_heavy.py [other output folder]

Metres, Blender X right / Y forward / Z up, origin on the ground under the hull centre; turret and gun parts in hull
coordinates (the builder subtracts the node origin). The hull numbers are read off period photographs with solved
cameras (table and method: design/models/gx_t5_allied_heavy/README.md). Built with build_gx_t5_allied_heavy.py.
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
D = "garage-only T5 piece, original game art: "
DK, STEEL = "olive_drab_dark", "steel_dark"
BORE = "soviet_green"   # unused swatch, toned near-black in bake/gx_al_heavy5.json (green only on an unbaked glb)


def r4(v):
	return round(v, 4)


def R(*v):
	return [r4(x) for x in v]


def _p(name, t, kw, **own):
	p = {"name": name, "type": t}
	p.update(own)
	for k in ("paint", "bevel", "bevel_segs", "paints", "cap0", "cap1", "standoff", "edge_paint"):
		if kw.get(k) is not None:
			p[k] = kw[k]
	if kw.get("mirror"):
		p["mirror"] = True
	if kw.get("mp"):
		p["mirror_points"] = True
	if kw.get("ew") is False:
		p["edge_wear"] = False
	if kw.get("rep"):
		p["repeat"] = {"count": kw["rep"][0], "step": R(*kw["rep"][1])}
	if kw.get("doc"):
		p["_doc"] = D + kw["doc"]
	return p


def obox(name, c, size, rot=(0, 0, 0), **kw):
	p = _p(name, "obox", kw, c=R(*c), size=R(*size))
	if any(rot):
		p["rot"] = R(*rot)
	return p


def cyl(name, p0, p1, r, segs=8, r1=None, **kw):
	p = _p(name, "cyl", kw, p0=R(*p0), p1=R(*p1), r=r4(r), segs=segs)
	if r1 is not None:
		p["r1"] = r4(r1)
	return p


def lathe(name, p0, d, prof, segs=12, **kw):
	return _p(name, "lathe", kw, p0=R(*p0), dir=R(*d), segs=segs, profile=[R(*q) for q in prof])


def convex(name, pts, **kw):
	return _p(name, "convex", kw, points=[R(*q) for q in pts])


def prism(name, x, prof, **kw):
	return _p(name, "prism_x", kw, x=R(*x), profile_yz=[R(*q) for q in prof])


def hoop(name, pts, r, segs=4, **kw):
	"""Bent rod through the points: one swept tube with mitred joints, its ends open (they sit in other parts)."""
	sub = lambda a, b: [q - p for p, q in zip(a, b)]  # noqa: E731
	dot = lambda a, b: sum(p * q for p, q in zip(a, b))  # noqa: E731
	unit = lambda a: [p / math.sqrt(dot(a, a)) for p in a]  # noqa: E731
	cross = lambda a, b: [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]  # noqa: E731
	d = [unit(sub(a, b)) for a, b in zip(pts, pts[1:])]
	ref = [0.0, 0.0, 1.0] if abs(d[0][2]) < 0.8 else [1.0, 0.0, 0.0]
	u = unit(cross(ref, d[0]))
	w = cross(d[0], u)
	ring = [[p + r * (math.cos(t) * a + math.sin(t) * b) for p, a, b in zip(pts[0], u, w)] for t in (2 * math.pi * (k + 0.5) / segs for k in range(segs))]
	rings = [ring]
	for i in range(1, len(pts)):   # carry every corner along the segment to the mitre plane at its end
		n = d[i - 1] if i == len(pts) - 1 else unit([a + b for a, b in zip(d[i - 1], d[i])])
		ring = [[c + e * dot(sub(q, pts[i]), n) / dot(d[i - 1], n) for c, e in zip(q, d[i - 1])] for q in ring]
		rings.append(ring)
	p = _p(name, "loft_rings", dict(kw, ew=False), rings=[[R(*q) for q in g] for g in rings])
	p["cap0"] = p["cap1"] = False
	return [p]


def studs(name, pts, n, size=0.03, h=0.014, **kw):
	return _p(name, "studs", kw, points=[R(*q) for q in pts], normal=R(*n), size=size, height=h)


# ============================================================================================ layout (see the README table)
ROOF = 1.66
RING = (0.0, 0.68, 1.67)
TY, GZ = 1.64, 2.30            # trunnion y, gun axis z
HEAVY_TIP = 7.10               # 10.9 m overall, gun forward
CHIN = (3.66, 0.87)            # y, z of the chin edge
GA = 37.0                      # glacis above the horizontal, degrees
TUB = 1.00                     # half width of the cast hull tub between the tracks
FX, FZ, LIPZ = 1.90, 1.45, 1.15   # fender: outer x, top z, bottom of the outer lip
WALL = 1.56                    # half width of the raised deck above the fenders
CG, SG = math.cos(math.radians(GA)), math.sin(math.radians(GA))


def gl(s, off=0.0):
	"""Point on the glacis, s metres up from the chin edge, `off` out along its normal -> (y, z)."""
	return CHIN[0] - CG * s + SG * off, CHIN[1] + SG * s + CG * off


# ============================================================================================ hull

def shoe(name, x, s, w, ln, off, doc=None):
	"""One spare track shoe lying on the glacis: pad, chevron bars, end connectors."""
	P = []
	y, z = gl(s, off)
	P.append(obox(name, (x, y, z), (w, ln, 0.05), (-GA, 0, 0), paint="track_steel", ew=False, doc=doc))
	# two raised chevron arms: from the shoe's upper outer corners down to its lower middle
	for sx in (-1, 1):
		q = []
		for o_, sh in ((0.025, 0.0), (0.055, 0.010)):
			for xx, a, b in ((0.46, 0.022, 0.066), (0.05, -0.062, -0.018)):
				for ds in (a + sh, b - sh):
					y, z = gl(s + ds, off + o_)
					q.append((x + sx * w * xx, y, z))
		P.append(convex(name + "_bar", q, paint="metal_worn", ew=False))
	return P


def hull_parts():
	H = []
	top_y = gl((1.62 - CHIN[1]) / SG)[0]
	# --- cast tub and bow: narrower than the vehicle, between the exposed tracks
	H.append(convex("bow", [
		(0, CHIN[0], CHIN[1]), (0.90, CHIN[0], CHIN[1]), (TUB, CHIN[0] - 0.10, CHIN[1] + 0.02),
		(0, top_y, 1.62), (0.93, top_y, 1.62), (TUB, top_y + 0.05, 1.53),
		(0, 3.36, 0.46), (0.48, 3.36, 0.46), (0.72, 3.37, 0.51), (0.93, 3.46, 0.57), (TUB, 3.47, 0.62),
		(0, 1.90, 0.45), (0.92, 1.90, 0.45), (TUB, 1.90, 0.53), (TUB, 1.90, 1.56), (0.93, 1.90, 1.62), (0, 1.90, 1.62)],
		mp=True, bevel=0.03, bevel_segs=2, ew=False,
		doc="cast bow, 2.0 m wide between the tracks: upper glacis %.0f deg above the horizontal from the deck lip to a horizontal chin edge "
			"(y %.2f z %.2f), then a deep undercut lower nose with cut corners" % (GA, *CHIN)))
	H.append(prism("tub", (-TUB + 0.004, TUB - 0.004), [(2.4, 0.46), (-3.02, 0.46), (-3.50, 0.78), (-3.66, 1.12), (-3.66, 1.50), (2.4, 1.50)], bevel=0.02,
				   doc="hull tub between the tracks, shadowed wall behind the wheels; raked lower rear plate"))
	H.append(obox("tail_mud_plate", (1.052, -3.40, 1.10), (0.13, 0.03, 0.68), mirror=True, ew=False, standoff="plate standing out from the tub's side wall, joined to it along its inner edge", doc="plate closing the slot between tub and track at the tail"))
	# --- raised deck above the fenders: nearly level with them
	H.append(convex("deck", [(0, 2.46, ROOF), (0.98, 2.46, ROOF), (1.30, 2.30, ROOF), (WALL - 0.02, 2.02, ROOF), (WALL, 2.04, ROOF - 0.03),
							 (1.31, 2.34, ROOF - 0.03), (0.99, 2.50, ROOF - 0.03), (0, 2.50, ROOF - 0.03),
							 (WALL, 2.04, 1.44), (1.31, 2.34, 1.44), (0.99, 2.50, 1.44), (0, 2.50, 1.44),
							 (WALL - 0.02, -1.78, ROOF), (WALL, -1.78, ROOF - 0.03), (WALL, -1.78, 1.44), (0, -1.78, ROOF), (0, -1.78, 1.44)],
					mp=True, bevel=0.008, doc="long flat hull roof and deck, its side walls only 0.2 m above the fenders (x 1.56)"))
	H[-1]["roof"] = True
	H.append(convex("rear_deck", [(0, -1.70, ROOF), (1.02, -1.70, ROOF), (1.04, -1.70, 1.44), (0, -1.70, 1.44), (0, -3.62, ROOF), (1.02, -3.62, ROOF),
								  (0, -3.70, ROOF - 0.07), (1.02, -3.70, ROOF - 0.07), (1.04, -3.66, 1.44), (0, -3.66, 1.44)],
					mp=True, bevel=0.010, doc="engine deck between the two fender boxes, level with the roof"))
	H.append(convex("bow_crown", [(0.26, top_y + 0.02, 1.61), (0.40, top_y - 0.02, 1.60), (0.24, top_y - 0.16, 1.70), (0.42, top_y - 0.30, 1.655),
								  (0.24, 1.95, 1.715), (0.42, 1.85, 1.655), (0, top_y - 0.16, 1.71), (0, 1.95, 1.725), (0, top_y + 0.02, 1.61)],
					mp=True, bevel=0.02, bevel_segs=2, ew=False, doc="raised crown of the casting between the two drivers' hatches"))
	# drivers' hatches, periscopes with wire guards
	H.append(lathe("driver_hatch", (0.72, 2.12, ROOF - 0.004), (0, 0, 1), [(0.27, 0), (0.27, 0.035), (0.235, 0.05)], 14, mirror=True, cap1=DK,
				   doc="drivers' hatches on the bow deck"))
	H.append(obox("driver_hatch_hinge", (0.99, 2.12, ROOF + 0.02), (0.06, 0.22, 0.05), paint=DK, mirror=True, ew=False))
	H.append(obox("driver_periscope", (0.72, 2.16, ROOF + 0.075), (0.17, 0.10, 0.07), paint=DK, mirror=True, ew=False))
	H += hoop("periscope_guard", [(0.58, 2.44, 1.65), (0.62, 2.40, 1.77), (0.84, 2.40, 1.77), (0.88, 2.44, 1.65)], 0.010, mirror=True)
	# --- bow fittings: MG ball (tank's right), two columns of spare shoes, two tow hooks, lamps, siren, cable
	d = (0, math.cos(math.radians(10)), math.sin(math.radians(10)))
	mz = 1.235
	H.append(lathe("mg_ring", (0.68, 2.98, mz - 0.075), d, [(0.205, 0), (0.205, 0.42), (0.188, 0.445), (0.170, 0.425), (0.168, 0.36)], 16,
				   paints=["base", "base", "base", DK], doc="bow machine-gun mount: upright cast ring standing proud of the glacis on the tank's right, with a full ball"))
	H.append(lathe("mg_ball", (0.68, 3.33, mz - 0.014), d, [(0.166, 0.0), (0.158, 0.065), (0.128, 0.122), (0.075, 0.158), (0.0, 0.172)], 14,
				   standoff="ball sits in its cast ring, only its front half shows"))
	H.append(cyl("mg_barrel", (0.68, 3.48, mz + 0.012), (0.68, 3.60, mz + 0.034), 0.034, 8, paint=STEEL, ew=False))
	for x in (0.10, -0.52):
		for k in range(4):
			H += shoe("spare_shoe", x, 0.44 + 0.175 * k, 0.46, 0.150, 0.019,
					  doc="two columns of spare track shoes strapped to the upper glacis" if (k == 0 and x > 0) else None)
		for sx in (-1, 1):
			y0, z0 = gl(0.44 + 0.175 * 1.5, 0.019)
			H.append(obox("spare_connector", (x + sx * 0.25, y0, z0), (0.05, 0.66, 0.05), (-GA, 0, 0), paint="track_steel", ew=False))
		y0, z0 = gl(0.71, 0.079)
		H.append(obox("spare_strap", (x, y0, z0), (0.04, 0.80, 0.022), (-GA, 0, 0), paint=DK, ew=False, standoff="strap over the spare shoes, clamped to the glacis at both ends"))
		y0, z0 = gl(0.31, 0.037)
		H.append(obox("spare_strap_foot", (x, y0, z0), (0.09, 0.07, 0.09), (-GA, 0, 0), paint=STEEL, ew=False))
		y0, z0 = gl(1.075, 0.040)
		H.append(obox("spare_strap_foot", (x, y0, z0), (0.06, 0.05, 0.10), (-GA, 0, 0), paint=STEEL, ew=False))
	for x in (0.31, -0.31):
		y0, z0 = gl(0.20, 0.04)
		H.append(obox("tow_lug", (x, y0, z0), (0.15, 0.15, 0.09), (-GA, 0, 0), bevel=0.015, doc="two tow hooks on the glacis just above the chin" if x > 0 else None))
		H.append(cyl("tow_pin", (x - 0.095, y0 + 0.03, z0 + 0.02), (x + 0.095, y0 + 0.03, z0 + 0.02), 0.03, 8, paint=STEEL, ew=False))
		H.append(convex("tow_shackle", [(x + a, y0 + 0.02 + b * 0.55, z0 + 0.03 - b) for a, b in ((-0.085, 0), (0.085, 0), (-0.08, 0.10), (0.08, 0.10), (-0.035, 0.17), (0.035, 0.17))]
						+ [(x + a, y0 + 0.075 + b * 0.55, z0 + 0.05 - b) for a, b in ((-0.085, 0), (0.085, 0), (-0.08, 0.10), (0.08, 0.10), (-0.035, 0.17), (0.035, 0.17))],
						paint=STEEL, ew=False, bevel=0.01))
	# lamps in hoop guards at the upper corners, on brackets off the bow side plates
	H.append(lathe("headlight", (0.91, 3.46, 1.475), (0, 1, 0), [(0.05, -0.10), (0.085, -0.02), (0.085, 0.03), (0.07, 0.035)], 10, cap0="base", cap1="glass", mirror=True,
				   doc="headlights in hoop guards at the upper corners of the bow, on brackets off the side plates"))
	H.append(obox("headlight_shelf", (0.8825, 3.445, 1.382), (0.225, 0.27, 0.018), mirror=True, ew=False, standoff="lamp shelf welded to the bow side plate along its outer edge"))
	H += hoop("headlight_guard", [(1.03, 3.56, 1.40), (1.03, 3.56, 1.55), (1.00, 3.48, 1.64), (0.99, 3.30, 1.62), (TUB, 3.187, 1.417)], 0.012, 5, paint=DK, mirror=True)
	H += hoop("headlight_guard", [(0.79, 3.56, 1.376), (0.79, 3.56, 1.55), (0.82, 3.48, 1.64), (0.84, 3.30, 1.62), (0.84, 3.08, 1.268)], 0.012, 5, paint=DK, mirror=True)
	H += hoop("headlight_guard", [(0.79, 3.56, 1.55), (1.03, 3.56, 1.55)], 0.012, 4, paint=DK, mirror=True)
	H.append(lathe("siren", (-0.72, 3.02, 1.55), (0, 1, 0), [(0.05, -0.12), (0.055, 0.02), (0.08, 0.07), (0.08, 0.10)], 10, paint=DK, cap0=DK, cap1="grille",
				   doc="siren inboard of the left lamp"))
	y0, z0 = gl(0.92, 0.056)
	H.append(obox("siren_foot", (-0.72, y0, z0), (0.06, 0.10, 0.12), (-GA, 0, 0), paint=DK, ew=False))
	# guarded socket on the inner front of each fender
	H.append(cyl("fender_socket", (1.19, 3.06, FZ - 0.005), (1.19, 3.06, FZ + 0.13), 0.055, 8, r1=0.045, paint=DK, mirror=True, ew=False, doc="guarded fitting on each front fender"))
	H += hoop("fender_socket_guard", [(1.10, 3.17, FZ - 0.005), (1.12, 3.13, FZ + 0.22), (1.26, 3.13, FZ + 0.22), (1.28, 3.17, FZ - 0.005)], 0.012, 5, mirror=True)
	on = lambda y, off: CHIN[1] + (CHIN[0] - y) * SG / CG + off  # noqa: E731  glacis height at y; the ends dip into it
	cab = [(x, y, on(y, o_)) for x, y, o_ in ((0.835, top_y + 0.052, -0.024), (0.77, top_y + 0.07, 0.020), (0.40, top_y + 0.10, 0.022), (-0.10, top_y + 0.11, 0.022),
											  (-0.52, top_y + 0.10, 0.020), (-0.585, top_y + 0.088, -0.024))]
	H += hoop("bow_cable", cab, 0.022, 6, paint=STEEL, standoff="tow cable lying along the top of the glacis")
	# plates that close the fenders' inner ends against the bow
	H.append(prism("bow_side_plate", (TUB - 0.012, TUB + 0.012), [(2.45, 1.46), (3.24, 1.45), (3.68, 1.385), (3.68, 1.22), (3.60, 1.06), (3.44, 0.95), (2.45, 1.30)],
				   mirror=True, ew=False, doc="flat plates rising from the tub's sides to the fenders' inner front edges; they carry the lamps"))
	H.append(cyl("bow_side_hole", (TUB + 0.010, 3.59, 1.20), (TUB + 0.015, 3.59, 1.20), 0.04, 8, paint="grille", mirror=True, ew=False))
	H.append(obox("inner_fender_wall", (1.18, 2.31, 0.80), (0.37, 0.03, 0.62), paint=DK, mirror=True, ew=False, standoff="plate standing out from the tub's side wall, joined to it along its inner edge", doc="closes the slot between tub and track behind the first wheel station"))

	# --- fenders: long, straight, flat, with a deep outer lip dropping at both ends
	top = [(3.78, 1.345), (3.60, 1.405), (3.42, 1.44), (3.24, FZ), (-3.44, FZ), (-3.58, 1.405), (-3.70, 1.31), (-3.77, 1.17), (-3.80, 0.98)]
	H.append({"name": "fender", "type": "strip_x", "polyline_yz": [R(3.782, 1.275)] + [R(*q) for q in top], "thickness": 0.018, "x": R(TUB, FX - 0.02), "mirror": True,
			  "edge_wear": False, "_doc": D + "one straight full-length fender over the track, its ends dropping"})
	lip = top + [(-3.76, 0.95), (-2.40, LIPZ), (3.52, LIPZ), (3.62, 1.175), (3.69, 1.235)]
	H.append(prism("fender_lip", (FX - 0.022, FX), lip, mirror=True, bevel=0.006, doc="deep straight outer lip of the fender, cut back at an angle in front"))
	for y0 in (-1.80, -1.14, 0.02, 1.16, 2.27):
		H.append(convex("fender_gusset", [(WALL - 0.01, y0, FZ - 0.005), (FX - 0.02, y0, FZ - 0.005), (WALL - 0.01, y0, FZ + 0.17),
										 (WALL - 0.01, y0 + 0.016, FZ - 0.005), (FX - 0.02, y0 + 0.016, FZ - 0.005), (WALL - 0.01, y0 + 0.016, FZ + 0.17)],
					   mirror=True, ew=False, doc="triangular gussets on the fender shelf" if y0 == -1.80 else None))
	H.append(obox("fender_rib", (1.45, 2.94, FZ + 0.006), (0.86, 0.04, 0.016), mirror=True, ew=False))
	H.append(studs("fender_bolt", [(FX - 0.055, 3.12 - 0.62 * i, FZ) for i in range(10)], (0, 0, 1), 0.03, 0.014, mirror=True, ew=False))
	# stowage on the fenders: cable along the right wall, tools, a flat box each side
	H += hoop("side_cable", [(1.68, 0.035, 1.461), (1.63, 0.9, 1.461), (1.60, 1.8, 1.461), (1.44, 2.42, 1.461), (1.14, 2.74, 1.461), (0.91, 2.775, 1.461)], 0.021, 5, paint=STEEL,
			  doc="tow cable lying on the right fender from its eye forward, its front end run into the side of the bow")
	H.append(lathe("side_cable_eye", (1.68, 0.02, 1.442), (0, 0, 1), [(0.075, 0), (0.075, 0.035), (0.035, 0.035)], 8, paint=STEEL, cap1="grille", ew=False))
	H.append(obox("cable_clip", (1.615, 0.62, 1.472), (0.13, 0.05, 0.06), paint=DK, ew=False, rep=(2, (0, 0.95, 0))))
	H.append(obox("fender_box", (1.70, 0.58, 1.525), (0.24, 0.86, 0.15), bevel=0.012, doc="flat tool box on the left fender"))
	H[-1]["c"][0] = -1.70
	H.append(obox("fender_box_hasp", (-1.825, 0.58, 1.53), (0.014, 0.07, 0.06), paint=DK, ew=False, rep=(1, (0, 0, 0))))
	H.append(obox("shovel_handle", (-1.70, 1.78, 1.466), (0.035, 0.80, 0.035), paint="wood_dark", ew=False))
	H.append(obox("shovel_blade", (-1.70, 2.30, 1.460), (0.19, 0.26, 0.022), paint=STEEL, ew=False))
	H.append(obox("crowbar", (-1.80, 1.85, 1.463), (0.03, 1.15, 0.03), paint=STEEL, ew=False))
	H.append(obox("tool_clamp", (-1.75, 1.45, 1.475), (0.18, 0.035, 0.05), paint=DK, ew=False, rep=(2, (0, 0.55, 0))))
	# --- rear fenders: the two big rounded boxes, exhaust pipes, tail lamps in cages
	bx = []   # low pillow: top about level with the deck, sloping down outwards to a 9 cm outer wall, ends turned down
	for y0, dz, dx in ((-1.84, 0.075, 0.05), (-1.93, 0.0, 0.0), (-2.72, 0.0, 0.0), (-2.81, 0.075, 0.05)):
		for x0, z0 in ((1.03, 1.655 - dz), (1.20, 1.690 - dz), (1.46, 1.665 - dz), (1.74 - dx, 1.585 - dz * 0.6), (1.83 - dx, 1.535 - dz * 0.4), (1.83 - dx, 1.445), (1.03, 1.445)):
			bx.append((x0, y0, z0))
	H.append(convex("muffler_cover", bx, mirror=True, bevel=0.0, doc="low pillow-shaped muffler cover on each rear fender, its top level with the deck"))
	H += [obox("cover_foot", (1.845, y0, FZ + 0.03), (0.05, 0.07, 0.07), paint=DK, mirror=True, ew=False) for y0 in (-2.04, -2.60)]
	H += hoop("exhaust_elbow", [(1.42, -2.05, 1.58), (1.40, -1.90, 1.665), (1.36, -1.77, 1.725), (1.22, -1.72, 1.735)], 0.070, 8, paint=STEEL, mirror=True)
	H.append(cyl("exhaust_pipe", (1.30, -1.72, 1.735), (0.24, -1.72, 1.735), 0.075, 10, paint=STEEL, mirror=True, ew=False,
				 doc="lagged exhaust pipe crossing the deck to each muffler cover"))
	H.append(cyl("exhaust_lagging", (1.16, -1.72, 1.735), (0.40, -1.72, 1.735), 0.092, 10, mirror=True, ew=False))
	H.append(cyl("exhaust_tail", (1.36, -2.70, 1.56), (1.36, -3.30, 1.545), 0.055, 8, paint="exhaust_rust", mirror=True, ew=False))
	H.append(obox("exhaust_saddle", (1.36, -3.10, 1.478), (0.10, 0.05, 0.06), paint=DK, mirror=True, ew=False))
	H.append(obox("tail_lamp", (1.62, -3.36, 1.51), (0.15, 0.10, 0.12), paint=DK, mirror=True, ew=False))
	H.append(obox("tail_lamp_lens", (1.62, -3.414, 1.515), (0.09, 0.012, 0.06), paint="exhaust_rust", mirror=True, ew=False))
	for dx in (-0.15, 0.15):
		H += hoop("tail_guard", [(1.62 + dx, -3.22, 1.45), (1.62 + dx, -3.24, 1.66), (1.62 + dx, -3.50, 1.64), (1.62 + dx, -3.52, 1.42)], 0.011, mirror=True, paint=DK)
	H += hoop("tail_guard", [(1.47, -3.50, 1.64), (1.77, -3.50, 1.64)], 0.011, mirror=True, paint=DK)
	# --- engine deck: mesh grilles, hinged plates, lifting flanges
	for nm, xa, xb, ya, yb, n in (("grille_front", 0.46, 1.13, -0.62, -1.56, 8), ("grille_rear", 0.46, 0.96, -1.98, -2.58, 5)):
		xc, yc, lx, ly = (xa + xb) / 2, (ya + yb) / 2, xb - xa, ya - yb
		H.append(obox(nm + "_frame", (xc, yc, ROOF + 0.006), (lx + 0.10, ly + 0.10, 0.02), mirror=True, ew=False, doc="rectangular slatted engine grilles"))
		H.append(obox(nm, (xc, yc, ROOF + 0.018), (lx, ly, 0.006), paint="grille", mirror=True, ew=False))
		st = ly / n
		H.append(obox(nm + "_slat", (xc, ya - st / 2, ROOF + 0.026), (lx, st * 0.42, 0.016), mirror=True, ew=False, rep=(n, (0, -st, 0))))
		H.append(obox(nm + "_bar", (xc, yc, ROOF + 0.030), (0.035, ly, 0.016), mirror=True, ew=False))
	H.append(obox("deck_centre", (0, -1.95, ROOF + 0.004), (0.20, 3.00, 0.014), paint="grille", ew=False, doc="dark centre strip of the engine deck"))
	H.append(obox("deck_door", (0.25, -1.17, ROOF + 0.016), (0.28, 0.98, 0.036), mirror=True, ew=False, doc="raised engine doors either side of the centre strip"))
	H.append(obox("deck_door", (0.25, -2.58, ROOF + 0.016), (0.28, 1.56, 0.036), mirror=True, ew=False))
	H.append(obox("deck_hinge", (0.34, -0.86, ROOF + 0.046), (0.07, 0.14, 0.03), paint=DK, mirror=True, ew=False, rep=(3, (0, -1.05, 0))))
	H.append(obox("deck_edge_block", (1.24, -0.72, ROOF + 0.020), (0.08, 0.15, 0.045), paint=DK, mirror=True, ew=False, rep=(4, (0, -0.24, 0))))
	H.append(obox("access_plate", (0.70, -3.04, ROOF + 0.007), (0.56, 0.72, 0.020), mirror=True, ew=False, doc="hinged access plates at the tail"))
	H.append(obox("access_handle", (0.70, -3.28, ROOF + 0.03), (0.16, 0.03, 0.035), paint=DK, mirror=True, ew=False))
	H.append(obox("deck_plate", (1.42, -0.40, ROOF + 0.006), (0.22, 1.50, 0.016), mirror=True, ew=False))
	H.append(studs("deck_plate_bolt", [(1.47, 0.24 - 0.42 * i, ROOF + 0.014) for i in range(4)], (0, 0, 1), 0.035, 0.014, mirror=True, ew=False))
	H.append(prism("rear_flange", (0.93, 0.965), [(-3.56, 1.62), (-3.78, 1.60), (-3.80, 1.52), (-3.74, 1.40), (-3.60, 1.34), (-3.56, 1.36)], mirror=True, bevel=0.006,
				   doc="lifting flanges standing out of the tail"))
	H.append(cyl("rear_flange_hole", (0.967, -3.70, 1.51), (0.972, -3.70, 1.51), 0.04, 8, paint="grille", mirror=True, ew=False))
	# travel lock: half-wheel arch on the tail
	lz, ly = ROOF - 0.01, -3.52
	arch = [(0.56 * math.cos(math.radians(a)), ly, lz + 0.42 * math.sin(math.radians(a))) for a in (0, 25, 50, 72, 90)]
	H += hoop("lock_arch", arch, 0.036, 6, mirror=True, standoff="travel lock: arch standing on two feet on the tail deck")
	H[-1]["_doc"] = D + "gun travel lock, a half-wheel arch on the tail; the reversed heavy gun rests in its cradle"
	H.append(cyl("lock_post", (0, ly, lz + 0.015), (0, ly, lz + 0.44), 0.030, 6, ew=False))
	H += hoop("lock_spoke", [(0, ly, lz + 0.22), (0.535, ly, lz + 0.047)], 0.026, 5, mirror=True)
	H.append(cyl("lock_base", (-0.56, ly, lz + 0.02), (0.56, ly, lz + 0.02), 0.028, 6, paint=DK, ew=False))
	H.append(obox("lock_foot", (0.56, ly, ROOF + 0.037), (0.12, 0.13, 0.08), paint=DK, mirror=True, ew=False))
	H.append(convex("lock_cradle", [(x0, ly + s * 0.045, z0) for s in (-1, 1) for x0, z0 in ((-0.10, 2.04), (0.10, 2.04), (-0.21, 2.13), (0.21, 2.13))], ew=False))
	H.append(obox("lock_yoke", (0.183, ly, 2.202), (0.045, 0.086, 0.15), paint=DK, mirror=True, ew=False))
	# --- tail plate (unseen in the photos: designed)
	H.append(prism("tail_plate_back", (-0.75, 0.75), [(-3.6575, 1.13), (-3.6075, 1.13), (-3.6075, 1.45), (-3.6575, 1.45)], bevel=0, ew=False,
				   doc="thickness of the tail plate behind the doors, inside the tub: the doors are sunk 5 mm into it"))
	H.append(obox("tail_door", (0.40, -3.6727, 1.29), (0.66, 0.0358, 0.30), mirror=True, ew=False, doc="tail plate doors (rear view not in the photos, designed)"))
	H.append(obox("tail_door_hinge", (0.40, -3.7062, 1.415), (0.50, 0.0416, 0.035), paint=DK, mirror=True, ew=False))
	H.append(obox("tow_pintle", (0, -3.60, 0.88), (0.22, 0.26, 0.17), bevel=0.015))
	H.append(obox("rear_tow_eye", (0.66, -3.56, 0.90), (0.07, 0.20, 0.17), (28, 0, 0), mirror=True, ew=False))
	return H


def running_gear():
	y = [2.78, 1.855] + [r4(1.105 - 0.75 * i) for i in range(6)]
	return {
		"hull_x": TUB,
		"track": {"_doc": D + "wide track at full width 0.70 m: chevron shoes x 1.11 .. 1.70 plus a separate outer row of extended end connectors to x 1.82",
				  "x": [1.11, 1.70], "thickness": 0.065, "link_pitch": 0.155, "belt_tol": 0.003, "belt_tol_top": 0.012, "sag": 0.045, "front_slack": 0.05, "faces": [0, 1, 2, 3], "open_nz": 0.93,
				  "connector": {"x_out": 1.81, "len": 0.143, "z": [0.034, 0.054], "top_run": False},
				  "chevron": {"bar": 0.074, "rise": 0.085, "h": 0.022, "centre_w": 0.055, "centre_l": 0.065}},
		"road_wheels": {"_doc": D + "eight large deeply dished road wheels a side, nearly touching; the first stands 0.93 m ahead of the second, the others 0.75 m apart",
						"r": 0.33, "z": 0.418, "y": [r4(v) for v in y],
						"wheel": {"x_out": 1.575, "segs": 16, "cap_out": "base", "paints": ["base", DK, "base", "rubber", "rubber", "grille"],
								  "profile": [[0.052, 0.02], [0.075, 0.145], [0.205, 0.16], [0.270, 0.0], [0.33, 0.014], [0.33, 0.165], [0.25, 0.21]]}},
		"suspension": {"_doc": D + "swing arms: rooted in the hull wall between two wheels, ending in a flange on the wheel disc round the hub",
					   "pivot": [0.38, 0.19], "pivot_first": [0.34, 0.27], "arm": {"x_in": 0.95, "x_out": 1.443, "pivot_size": [0.12, 0.12], "hub_size": [0.12, 0.18], "paint": "rubber",
								"_paint": "the bake caps dust and mud on this swatch: the arms stay dark beside the bow, as on the photos"}},
		"idler": {"_doc": D + "raised front idler: the same wheel, open to view beside the bow", "y": 3.375, "z": 0.86, "r": 0.33,
				  "arm_pivot": [2.97, 0.76]},
		"return_rollers": {"_doc": D + "seven small return rollers, mostly hidden under the fender lip", "r": 0.115, "yz": [R(2.35 - 0.76 * i, 1.014 + 0.0098 * (5.58 - 0.76 * i)) for i in range(7)],
						   "wheel": {"x_out": 1.48, "segs": 8, "cap_out": DK, "paints": ["rubber"], "profile": [[0.105, 0.0], [0.115, 0.10]]}},
		"sprocket": {"_doc": D + "rear sprocket", "y": -3.23, "z": 0.83, "r": 0.350, "root_r": 0.285, "inner_r": 0.20, "track_r": 0.295, "teeth": 13, "ring_x": 1.58,
					 "ring_w": 0.05,
					 "hub": {"x_out": 1.66, "segs": 14, "paints": ["base", DK, "base", "base"], "profile": [[0.075, 0.0], [0.095, 0.05], [0.150, 0.065], [0.215, 0.035], [0.215, 0.34]]},
					 "drive": {"x_out": 1.28, "segs": 14, "paints": ["base", "base"], "profile": [[0.24, 0.0], [0.29, 0.05], [0.29, 0.30]]}},
	}


# ============================================================================================ turret

# plan outline of the casting at its widest level, right half, (r, f) = (right, forward of the ring centre):
# rounded nose, nearly flat sides, then a tight corner (REAR_R) into a broad flat rear face
PLAN = [(0.55, 1.02), (0.80, 0.93), (1.00, 0.74), (1.15, 0.44), (1.24, 0.08), (1.275, -0.32), (1.165, -1.40)]
REAR_X, REAR_F, REAR_R = 1.035, -2.745, 0.26   # side line at the rear corner, rear face, corner radius


def plan_ring(inset, zf, front=1.0):
	"""Closed ring of the outline moved in by `inset` (x `front` at the nose, full from 1.65 m behind the ring centre); z from zf(f)."""
	full = [(0.0, PLAN[0][1])] + PLAN
	out = []
	for i, (x, f) in enumerate(full):
		a = full[max(i - 1, 0)]
		b = full[i + 1] if i + 1 < len(full) else (REAR_X, REAR_F + REAR_R)
		tx, tf = b[0] - a[0], b[1] - a[1]
		ln = math.hypot(tx, tf)
		nx, nf = (0.0, 1.0) if i == 0 else (-tf / ln, tx / ln)   # outward normal (front -> right -> rear)
		k = inset * (front + (1 - front) * min(max((-0.35 - f) / 1.3, 0.0), 1.0))
		out.append((max(x - nx * k, 0.0), f - nf * k))
	rr = max(REAR_R - 0.35 * inset, 0.12)
	cx, cf = REAR_X - inset - rr, REAR_F + 0.8 * inset + rr
	out += [(cx + rr * math.cos(math.radians(a)), cf - rr * math.sin(math.radians(a))) for a in (0, 22.5, 45, 67.5, 90)]
	out.append((0.0, REAR_F + 0.8 * inset - 0.02))
	ring = [R(x, RING[1] + f, zf(f)) for x, f in out]
	ring += [R(-x, RING[1] + f, zf(f)) for x, f in reversed(out[1:-1])]
	return ring


def z_low(f):
	"""Underside of the casting: level round the ring, rising into the bustle."""
	t = min(max((-0.75 - f) / 2.05, 0.0), 1.0)
	return 1.715 + 0.22 * t


def z_top(f):
	return 2.677 - 0.108 * f


def turret_parts():
	T = []
	ry = RING[1]
	bulge = lambda f: (z_low(f) - 1.715) / 0.22  # noqa: E731  0 round the ring .. 1 at the bustle's end
	rings = [plan_ring(0.46, z_low, front=0.22), plan_ring(0.26, lambda f: z_low(f) + 0.045, front=0.24), plan_ring(0.11, lambda f: z_low(f) + 0.17, front=0.28),
			 plan_ring(0.0, lambda f: 2.20 + 0.14 * bulge(f)),
			 plan_ring(0.010, lambda f: z_top(f) - 0.25), plan_ring(0.045, lambda f: z_top(f) - 0.14), plan_ring(0.115, lambda f: z_top(f) - 0.055),
			 plan_ring(0.24, z_top)]
	T.append({"name": "shell", "type": "loft_rings", "rings": rings,
			  "_doc": D + "very long bulky cast turret, about half the hull's length: rounded nose (radius about 1.2 m round the ring), widest beside the ring, nearly flat "
					  "walls running back to tight corners and a broad flat rear face, underside rising into the bustle, roof climbing to the rear"})
	T.append(cyl("base_band", (0, ry, 1.645), (0, ry, 1.76), 0.84, 18, paint=DK, ew=False, doc="turret ring collar"))
	# roof
	def zr(f):
		return z_top(f)
	cy = ry - 1.64
	zc = zr(-1.64) - 0.03
	T.append(lathe("cupola", (0, cy, zc), (0, 0, 1), [(0.545, -0.09), (0.49, 0.08), (0.465, 0.17), (0.42, 0.185), (0.385, 0.265), (0.30, 0.285)], 20, cap1=DK,
				   doc="commander's cupola on the centreline towards the rear"))
	T.append(lathe("cupola_hatch", (0, cy, zc + 0.28), (0, 0, 1), [(0.27, 0), (0.27, 0.025), (0.18, 0.055), (0, 0.075)], 16))
	for k in range(6):
		a = math.radians(30 + 60 * k)
		T.append(obox("cupola_block", (0.396 * math.sin(a), cy + 0.396 * math.cos(a), zc + 0.222), (0.15, 0.060, 0.056), (0, 0, -math.degrees(a)), paint="glass", ew=False))
	T.append(obox("cupola_hinge", (0.26, cy - 0.11, zc + 0.300), (0.13, 0.10, 0.075), (0, 0, -25), paint=DK, ew=False))
	hx, hf = -0.44, -0.62
	T.append(lathe("loader_hatch", (hx, ry + hf, zr(hf) - 0.04), (0, 0, 1), [(0.33, 0), (0.33, 0.06), (0.30, 0.075), (0, 0.082)], 18, doc="loader's round hatch, left"))
	for dx in (-0.09, 0.09):
		T.append(obox("loader_hatch_arm", (hx + dx, ry + hf - 0.10, zr(hf) + 0.05), (0.035, 0.32, 0.03), paint=DK, ew=False))
	T.append(obox("loader_hatch_hinge", (hx, ry + hf - 0.33, zr(hf) + 0.02), (0.28, 0.07, 0.07), paint=DK, ew=False, bevel=0.006))
	T.append(lathe("rear_drum", (0.50, ry - 2.13, zr(-2.13) - 0.16), (0, 0, 1), [(0.45, 0), (0.42, 0.22), (0.39, 0.235)], 18, cap1="base",
				   doc="low round drum on the right rear of the roof (seen on the photos, use unknown)"))
	T.append(lathe("vent", (-0.41, ry - 2.24, zr(-2.24) - 0.05), (0, 0, 1), [(0.15, 0), (0.12, 0.08), (0.075, 0.11), (0.05, 0.14), (0, 0.142)], 12, doc="roof ventilator"))
	T.append(obox("gunner_sight", (0.52, ry + 0.38, zr(0.38) + 0.035), (0.20, 0.17, 0.12), paint=DK, ew=False, bevel=0.012, doc="roof sight head with its guard"))
	T += hoop("sight_guard", [(0.38, ry + 0.52, zr(0.5) - 0.02), (0.38, ry + 0.52, zr(0.5) + 0.12), (0.66, ry + 0.52, zr(0.5) + 0.12), (0.66, ry + 0.52, zr(0.5) - 0.05)], 0.011, paint=DK)
	T.append(obox("roof_periscope", (-0.05, ry - 0.62, zr(-0.62) + 0.025), (0.15, 0.10, 0.09), paint=DK, ew=False, bevel=0.008))
	# .50 on the tall post, front left
	px, pf = -0.48, 0.10
	zp = zr(pf)
	T.append(obox("aa_foot", (px, ry + pf, zp + 0.005), (0.17, 0.17, 0.05), paint=DK, ew=False, bevel=0.008))
	T.append(cyl("aa_post", (px, ry + pf, zp), (px, ry + pf, zp + 0.36), 0.045, 10, r1=0.040, doc="tall machine-gun post, front left of the roof"))
	T.append(cyl("aa_collar", (px, ry + pf, zp + 0.20), (px, ry + pf, zp + 0.25), 0.058, 10, paint=DK, ew=False))
	T.append(obox("aa_receiver", (px, ry + pf - 0.06, zp + 0.42), (0.10, 0.54, 0.13), paint=STEEL, ew=False, bevel=0.008, standoff="machine gun carried on top of the pintle post"))
	T.append(cyl("aa_jacket", (px, ry + pf + 0.20, zp + 0.43), (px, ry + pf + 0.42, zp + 0.43), 0.030, 8, paint=STEEL, ew=False))
	T.append(cyl("aa_barrel", (px, ry + pf + 0.42, zp + 0.43), (px, ry + pf + 0.98, zp + 0.43), 0.019, 6, paint=STEEL, ew=False))
	T.append(obox("aa_box", (px - 0.11, ry + pf - 0.04, zp + 0.36), (0.12, 0.27, 0.17), ew=False, bevel=0.008, standoff="ammunition box hung on the side of the receiver"))
	# walls
	def wall(f, z):
		"""(x, y, yaw) on the right wall at f; the wall is nearly vertical between z 2.2 and 2.45."""
		outline = PLAN + [(REAR_X, REAR_F + REAR_R)]
		for (xa, fa), (xb, fb) in zip(outline, outline[1:]):
			if fb <= f <= fa:
				t = (f - fa) / (fb - fa)
				return xa + (xb - xa) * t, ry + f, math.degrees(math.atan2(-(xb - xa), -(fb - fa)))
		raise ValueError(f)
	for sx in (1, -1):
		x, y, yaw = wall(-1.55, 2.45)
		T += hoop("lift_hook", [(sx * (x - 0.10), y + 0.09, 2.62), (sx * (x + 0.055), y + 0.08, 2.67), (sx * (x + 0.075), y, 2.57), (sx * (x + 0.055), y - 0.05, 2.47), (sx * (x - 0.04), y - 0.02, 2.43)],
				  0.022, 6, paint=DK if sx > 0 else DK)
		T += hoop("front_hook", [(sx * 0.93, ry + 0.66, 2.46), (sx * 1.02, ry + 0.80, 2.50), (sx * 1.04, ry + 0.82, 2.40), (sx * 0.925, ry + 0.75, 2.265)], 0.020, 6, paint=DK)
	T[-1]["_doc"] = D + "lifting hooks on the walls and the turret nose"
	x, y, yaw = wall(-0.68, 2.30)
	T.append(lathe("side_port", (x - 0.05, y, 2.30), (1, 0, 0), [(0.24, 0), (0.24, 0.075), (0.21, 0.09), (0.20, 0.075), (0, 0.075)], 18,
				   doc="big round port on the right wall"))
	T.append(obox("side_port_hinge", (x + 0.03, y + 0.27, 2.30), (0.06, 0.10, 0.14), paint=DK, ew=False, bevel=0.006))
	xb, yb, _ = wall(0.02, 2.2)
	T.append(obox("side_box", (xb + 0.045, yb, 2.13), (0.24, 0.70, 0.25), (0, 0, 8), bevel=0.014, doc="stowage box on the right wall ahead of the port, close to the turret front"))
	T.append(obox("side_box_lid", (xb + 0.045, yb, 2.262), (0.205, 0.665, 0.02), (0, 0, 8), paint=DK, ew=False))
	xl, yl, _ = wall(-1.20, 2.38)
	T.append(obox("left_plate", (-(xl - 0.01), yl, 2.38), (0.05, 0.12, 0.15), ew=False))
	# rear face: four brackets, round ejection port
	for sx in (1, -1):
		for xx, zz, dy in ((0.51, 2.77, 0.08), (0.53, 2.47, 0.02)):
			T.append(obox("rear_bracket", (sx * xx, ry - 2.80 + dy, zz), (0.07, 0.34, 0.09), paint=DK, ew=False, standoff="stowage bracket welded to the rear face by its front end",
						  doc="four stowage brackets on the rear face" if sx > 0 and zz > 2.5 else None))
	T.append(lathe("rear_port", (0, ry - 2.62, 2.14), (0, -1, 0), [(0.20, 0), (0.20, 0.20), (0.17, 0.22), (0, 0.22)], 16, doc="round port low in the rear face"))
	for zz in (2.08, 2.20):
		T.append(obox("rear_port_bar", (0.0, ry - 2.86, zz), (0.30, 0.06, 0.035), paint=DK, ew=False))
	T += hoop("rear_step", [(0.36, ry - 2.70, 2.45), (0.36, ry - 2.84, 2.47), (0.20, ry - 2.86, 2.47), (0.20, ry - 2.72, 2.45)], 0.013, paint=DK)
	return T


# ============================================================================================ heavy gun

def rrect(y, hw, z0, z1, r, n=4):
	pts = []
	for cx, cz, a0 in ((hw - r, z1 - r, 0), (-hw + r, z1 - r, 90), (-hw + r, z0 + r, 180), (hw - r, z0 + r, 270)):
		for i in range(n + 1):
			a = math.radians(a0 + 90 * i / n)
			pts.append(R(cx + r * math.cos(a), y, cz + r * math.sin(a)))
	return pts


def heavy_gun():
	t, gz = TY, GZ
	o = lambda v: r4(t + v)  # noqa: E731
	tip = HEAVY_TIP
	tube = [(0.178, 0.58), (0.166, 2.30), (0.156, 2.33), (0.138, tip - t - 0.60), (0.138, tip - t - 0.52)]
	pw = 0.105   # half length of the side port along the tube
	yc = tip - 0.245   # its centre

	def oval(y, a, b):
		"""Muzzle section: wider than tall, top and bottom flattened."""
		q = []
		for k in range(14):
			c, s_ = math.cos(2 * math.pi * (k + 0.5) / 14), math.sin(2 * math.pi * (k + 0.5) / 14)
			q.append(R(a * math.copysign(abs(c) ** 0.8, c), y, gz + max(-b * 0.94, min(b * 0.94, b * s_))))
		return q
	bridge = [(-0.150, 0.085), (0.150, 0.085), (0.138, 0.122), (0.088, 0.139), (-0.088, 0.139), (-0.138, 0.122)]
	parts = [
		lathe("tube", (0, t, gz), (0, 1, 0), [(r, a) for r, a in tube], 18, doc="very thick tube, about 20 % over the photos for the game camera"),
		{"name": "muzzle_rear", "type": "loft_rings", "rings": [oval(tip - 0.575, 0.124, 0.128), oval(tip - 0.545, 0.150, 0.150), oval(tip - 0.42, 0.190, 0.150), oval(yc - pw, 0.198, 0.148)], "cap0": False,
		 "_doc": D + "compact muzzle, wider than tall (1.35 : 1) with flattened top and bottom and one large through port a side, as on the photos"},
		{"name": "muzzle_front", "type": "loft_rings", "rings": [oval(yc + pw, 0.198, 0.148), oval(tip - 0.045, 0.190, 0.146), oval(tip, 0.150, 0.130)]},
		{"name": "muzzle_bridge", "type": "convex", "points": [R(x, y, gz + z) for y in (yc - pw - 0.01, yc + pw + 0.01) for x, z in bridge], "edge_wear": False},
		{"name": "muzzle_bridge", "type": "convex", "points": [R(x, y, gz - z) for y in (yc - pw - 0.01, yc + pw + 0.01) for x, z in bridge], "edge_wear": False},
		*[{"name": "muzzle_port_corner", "type": "convex", "edge_wear": False,
		   "points": [R(sx * 0.148, yc + sy * a, gz + sz * b) for sx in (-1, 1) for a, b in ((pw + 0.008, 0.092), (pw + 0.008, 0.030), (pw - 0.055, 0.092))]}
		  for sy in (-1, 1) for sz in (-1, 1)],
		lathe("bore_rim", (0, tip - 0.004, gz), (0, 1, 0), [(0.104, 0.0), (0.100, 0.010), (0.084, 0.010)], 14, paints=["metal_worn", "metal_worn"], cap1=BORE, ew=False),
		{"name": "mantlet", "type": "loft_rings",
		 "rings": [rrect(o(-0.17), 0.72, gz - 0.42, gz + 0.19, 0.14, 3), rrect(o(0.07), 0.80, gz - 0.47, gz + 0.25, 0.16, 3), rrect(o(0.24), 0.80, gz - 0.46, gz + 0.245, 0.16, 3),
				   rrect(o(0.36), 0.74, gz - 0.40, gz + 0.21, 0.15, 3), rrect(o(0.405), 0.67, gz - 0.355, gz + 0.19, 0.14, 3), rrect(o(0.43), 0.56, gz - 0.29, gz + 0.16, 0.12, 3)],
		 "_doc": D + "broad squarish cast mantlet with rounded edges across the turret nose"},
		lathe("mantlet_collar", (0, o(0.38), gz), (0, 1, 0), [(0.21, -0.07), (0.275, -0.01), (0.262, 0.09), (0.225, 0.17), (0.176, 0.21)], 18, cap0="base", doc="collar where the thick tube leaves the mantlet"),
		lathe("coax_port", (0.50, o(0.34), gz + 0.02), (0, 1, 0), [(0.070, 0.0), (0.070, 0.095), (0.042, 0.105)], 10, cap1="grille"),
		obox("sight_port", (-0.50, o(0.375), gz + 0.02), (0.12, 0.10, 0.16)),
		obox("sight_slot", (-0.50, o(0.427), gz + 0.03), (0.05, 0.01, 0.09), paint="grille", ew=False),
		obox("mantlet_eye", (0.55, o(0.14), gz + 0.275), (0.035, 0.12, 0.08), mirror=True, ew=False),
	]
	return {"profile": None, "tip_y": tip, "parts": parts, "trunnion_y": t,
			"_doc": D + "short, very thick heavy gun with a compact oval muzzle (cosmetic outer shape only)"}


HOW_TIP = 4.98   # howitzer muzzle, 3.34 m ahead of the trunnion


def howitzer():
	t, gz, tip = TY, GZ, HOW_TIP
	o = lambda v: r4(t + v)  # noqa: E731
	L = tip - t
	parts = [
		{"name": "mantlet", "type": "loft_rings",
		 "rings": [rrect(o(-0.17), 0.62, gz - 0.42, gz + 0.19, 0.18, 4), rrect(o(0.08), 0.72, gz - 0.46, gz + 0.25, 0.22, 4), rrect(o(0.26), 0.70, gz - 0.44, gz + 0.24, 0.22, 4),
				   rrect(o(0.36), 0.635, gz - 0.395, gz + 0.22, 0.21, 4), rrect(o(0.42), 0.50, gz - 0.33, gz + 0.19, 0.18, 4)],
		 "_doc": D + "rounded cast mantlet of the heavy howitzer"},
		lathe("sleeve", (0, t, gz), (0, 1, 0), [(0.30, 0.30), (0.285, 0.50), (0.262, 0.54), (0.255, 1.72), (0.235, 1.76), (0.205, 1.79)], 18,
			  doc="long fat sleeve; arcade invention, cosmetic outer shape only"),
		lathe("tube", (0, t, gz), (0, 1, 0), [(0.205, 1.74), (0.200, L - 0.42), (0.215, L - 0.30), (0.290, L - 0.03), (0.290, L), (0.245, L), (0.175, L - 0.20)], 20,
			  paints=["base", "base", "base", "base", "metal_worn", "grille"], cap1="grille", doc="very fat stepped tube with a flared open muzzle, no brake"),
		lathe("muzzle_band", (0, t, gz), (0, 1, 0), [(0.200, L - 0.62), (0.226, L - 0.60), (0.226, L - 0.53), (0.200, L - 0.51)], 18, paints=[DK, DK, DK], ew=False),
		lathe("recoil_cylinder", (0.125, t, gz + 0.315), (0, 1, 0), [(0.082, 0.20), (0.082, 1.62), (0.066, 1.66), (0.066, 1.74), (0.045, 1.77)], 12, mirror=True, cap1=DK,
			  doc="twin recoil cylinders on top of the sleeve"),
		obox("cylinder_saddle", (0, o(0.78), gz + 0.28), (0.18, 0.09, 0.13), paint=DK, ew=False, rep=(2, (0, 0.70, 0))),
		lathe("cylinder_band", (0.125, o(0.74), gz + 0.315), (0, 1, 0), [(0.094, 0), (0.094, 0.08)], 12, paint=DK, mirror=True, ew=False, rep=(2, (0, 0.70, 0))),
		lathe("sleeve_band", (0, o(1.04), gz), (0, 1, 0), [(0.258, 0), (0.275, 0.015), (0.275, 0.085), (0.258, 0.10)], 18, paints=[DK, DK, DK], ew=False),
		lathe("coax_port", (0.46, o(0.32), gz - 0.02), (0, 1, 0), [(0.060, 0.0), (0.060, 0.10), (0.036, 0.108)], 10, cap1="grille", ew=False),
		obox("sight_port", (-0.46, o(0.36), gz - 0.02), (0.11, 0.10, 0.15), ew=False),
		obox("sight_slot", (-0.46, o(0.412), gz - 0.01), (0.05, 0.01, 0.08), paint="grille", ew=False),
	]
	return {"profile": None, "tip_y": tip, "parts": parts, "trunnion_y": t,
			"_doc": D + "heavy howitzer: short, very fat stepped tube (more than twice the heavy gun's girth), long sleeve with two recoil cylinders on top, flared open muzzle; no brake, no box housing"}


# ============================================================================================ spec

def main():
	barrel = r4(HEAVY_TIP - RING[1])
	top = r4(max(z_top(RINGF) for RINGF in (0.0, -2.45)) - RING[2])
	s = {"_doc": "GARAGE ONLY (garage-t5, ADR 0071 / 0072): Allied heavy hull T5 + heavy turret T5 + heavy gun T5, original game art. Generated by "
				 "gen_gx_t5_allied_heavy.py (same source folder), built with build_gx_t5_allied_heavy.py. design/models/gx_t5_allied_heavy/README.md.",
		 "id": "gx_al_heavy5", "data": "data/tanks/allies/gx_al_heavy5.json", "palette": "assets/source/tanks/palette.json", "shading": "soft",
		 "ring_x": 0.0, "trunnion_y": TY, "node_camo": {}}
	s["blueprint"] = {"ring_y": RING[1], "ring_z": RING[2], "gun_axis_z": GZ, "muzzle_y": HEAVY_TIP, "_note": "no drawing: values from the photo measurements (README)"}
	gun = heavy_gun()
	turret = turret_parts()
	shell_top = max(v[2] for r in turret[0]["rings"] for v in r)
	s["data_fallback"] = {"_doc": "the model's own values (no data file for a garage-only id)", "gun": "gx_heavy_al5",
						  "shape": {"hull": {"length_m": 7.60, "width_m": 3.80, "height_m": ROOF, "front_inset_from_m": CHIN[1], "front_top_inset_m": 1.0, "rear_inset_from_m": 1.40, "rear_top_inset_m": 0.0},
									"turret": {"length_m": 3.85, "width_m": 2.40, "height_m": r4(shell_top - RING[2]), "pivot_offset_m": RING[1], "box_offset_m": -0.90, "ring_height_m": RING[2]},
									"muzzle": {"barrel_length_m": barrel, "height_m": GZ}},
						  "configurations": [{"id": "gun_heavy5", "stock": True, "shape": {"muzzle": {"barrel_length_m": barrel}}}]}
	s["paint"] = {"base": "olive_drab", "camo": None, "edge_break": 0.15,
				  "weathering": {"nodes": {"WheelsL": 0.6, "WheelsR": 0.6, "Turret": 0.85}, "paint_min": {"white": 0.08}},
				  "weather_paint_scale": {"white": 0.4, "rubber": 0.5}, "markings": {"stars": [
		{"_doc": "turret sides, on the flat rear half of the walls", "c": R(1.0935, RING[1] - 1.98, 2.455), "u": [0.119, 0.993, 0], "up": [-0.0275, 0.0033, 0.9996], "size": 0.33, "node": "Turret", "sub": 1, "lift": 0.004},
		{"c": R(-1.0935, RING[1] - 1.98, 2.455), "u": [0.119, -0.993, 0], "up": [0.0275, 0.0033, 0.9996], "size": 0.33, "node": "Turret", "sub": 1, "lift": 0.004},
		{"_doc": "roof star, right front: read from above", "c": R(0.50, RING[1] - 0.46, z_top(-0.46)), "u": [1, 0, 0], "up": [0, 0.9942, -0.1074], "size": 0.44, "node": "Turret", "sub": 0,
		 "flat": True, "lift": 0.003}],
		"numbers": [{"_doc": "vehicle number on the left wall ahead of the lifting hook", "c": R(-1.2212, RING[1] - 0.84, 2.352), "u": [0.101, -0.995, 0], "up": [0.0318, 0.0032, 0.9995],
					 "text": "27", "fill": "white", "outline": "olive_drab", "height": 0.195, "node": "Turret"}]}}
	s["vertex_shade"] = [
		{"_doc": "dark collar under the turret", "node": "Turret", "z0": 0.02, "z1": 0.16, "k0": 0.42, "k1": 1.0},
		{"node": "Turret", "axis": "nz", "z0": 0.0, "z1": 0.9, "k0": 0.88, "k1": 1.0},
		{"node": "Hull", "axis": "nz", "z0": 0.2, "z1": 0.9, "k0": 0.86, "k1": 1.0},
		{"node": "WheelsL", "z0": -9, "z1": 9, "k0": 0.84, "k1": 0.84}, {"node": "WheelsR", "z0": -9, "z1": 9, "k0": 0.84, "k1": 0.84},
		{"_doc": "gun darker than the hull (reads as a line far out)", "node": "Gun", "z0": -9, "z1": 9, "k0": 0.82, "k1": 0.82},
		{"_doc": "deck and fenders a step darker than the turret roof", "node": "Hull", "z0": 1.40, "z1": 1.60, "k0": 1.0, "k1": 0.72}]
	s["hull"] = hull_parts()
	s["turret"] = turret
	s["gun"] = gun
	s["running_gear"] = running_gear()
	assert top > 0
	v = {"_doc": "gx_al_heavy5_variants.glb (ADR 0025 convention, garage only): base copies Hull_gx_al_heavy5, Turret_gx_al_heavy5, Gun_gx_heavy_al5 (extras base) and the "
				 "heavy howitzer Gun_gx_how_al5 + Muzzle_gx_how_al5 posed in the T5 turret. Generated by gen_gx_t5_allied_heavy.py.",
		 "hulls": {"gx_al_heavy5": "base"}, "turrets": {"gx_al_heavy5": "base"}, "guns": {"gx_heavy_al5": "base", "gx_how_al5": howitzer()},
		 "gun_turret": {"gx_heavy_al5": "gx_al_heavy5", "gx_how_al5": "gx_al_heavy5"},
		 "data_proposal": {"_doc": "garage only: ring to muzzle of the variant gun on the T5 turret (no data/guns file)", "guns": {"gx_how_al5": {"barrel_length_m": r4(HOW_TIP - RING[1])}}}}
	base = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "specs")
	for name, spec in (("gx_al_heavy5", s), ("gx_al_heavy5_variants", v)):
		out = os.path.join(base, name + ".json")
		with open(out, "w") as f:
			json.dump(spec, f, indent="\t")
			f.write("\n")
		print("wrote", out)


if __name__ == "__main__":
	main()
