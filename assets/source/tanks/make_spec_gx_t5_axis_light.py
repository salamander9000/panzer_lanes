"""Writes specs/gx_ax_light5.json + specs/gx_ax_light5_variants.json: the garage-only Axis light T5 "Falke light", DESIGNED BY
THE GAME after a post-war light reconnaissance tank theme (inspiration and sources: design/models/gx_t5_axis_light/README.md).
Built with build_gx_t5_axis_light.py. Plain Python, no Blender, no randomness:

    python3 assets/source/tanks/make_spec_gx_t5_axis_light.py

Slots: hull light T5 (Hull + running gear), turret light T5 (Turret), gun light T5 (the base Gun), gun autocannon T5 (variants
part Gun_gx_ac_ax5). Metres, Blender axes (X right, Y forward, Z up), origin on the ground under the hull centre.
"""
import json
import math
import os

SP = os.path.join(os.path.dirname(os.path.abspath(__file__)), "specs")
D = "DESIGNED (garage Falke light, light T5): "

# ------------------------------------------------------------------------------------------------ hull frame
NOSE = (3.10, 0.92)                # (y, z) of the sharp horizontal nose edge
GTOP = (1.95, 1.42)                # glacis top edge = deck front
DECK, EDECK = 1.42, 1.50           # fighting-compartment deck, engine deck (a step higher)
STEP0, STEP1 = -1.36, -1.48        # the step between them
TAIL_T, TAIL_M = (-2.80, 1.50), (-3.10, 1.20)
FEND, EDGE = 1.105, 1.165          # sponson floor, top of the short upright edge
SB_X, TS = 1.50, 0.95              # half width; lean of the upper sides (dx per dz, 43.5 deg)
BELLY, LOW_X = 0.46, 1.00
RING = (0.0, 0.10, 1.46)
GAXIS, TRUN_L = 0.30, 0.65
TRUN = (0.0, RING[1] + TRUN_L, RING[2] + GAXIS)
GK = (GTOP[1] - NOSE[1]) / (NOSE[0] - GTOP[0])


def r4(v):
	return [round(c, 4) for c in v]


def nrm(v):
	l = math.sqrt(sum(c * c for c in v))
	return [c / l for c in v]


def cross(a, b):
	return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def euler(u, v, n):
	"""Blender Euler XYZ (degrees) of the right-handed frame with columns u, v, n (n and v kept, u = v x n)."""
	n, v = nrm(n), nrm(v)
	u = nrm(cross(v, n))
	b = math.asin(max(-1.0, min(1.0, -u[2])))
	return [round(math.degrees(a), 3) for a in (math.atan2(v[2], n[2]), b, math.atan2(u[1], u[0]))]


def glz(y):
	return NOSE[1] + (NOSE[0] - y) * GK


def side_x(z):
	return SB_X - max(z - EDGE, 0.0) * TS


GN = nrm([0, GK, 1])
GV = nrm([0, 1, -GK])              # down the glacis
SN = nrm([1, 0, TS])
TN = nrm([0, -1, 1])               # upper tail slope


def plate(p, n, along, size, off=0.0):
	"""obox lying on a plate: p on the plate, n its normal, size [across, along, thickness]"""
	c = [p[i] + n[i] * (size[2] / 2 + off) for i in range(3)]
	return {"type": "obox", "c": r4(c), "size": size, "rot": euler(None, along, n)}


def on_glacis(x, y, size, off=0.0):
	return plate([x, y, glz(y)], GN, GV, size, off)


def side_pt(y, z, off=0.0, s=1):
	return r4([s * (side_x(z) + SN[0] * off), y, z + SN[2] * off])


def on_side(y, z, size, s=1, off=0.0):
	"""size [up the slope, along the hull, thickness]"""
	return plate([s * side_x(z), y, z], [s * SN[0], 0, SN[2]], [0, 1, 0], size, off)


def on_tail(x, y, size, off=0.0):
	return plate([x, y, TAIL_T[1] - (TAIL_T[0] - y)], TN, [0, -1, -1], size, off)



def on_rear(x, z, size, off=0.0):
	"""on the lower tail plate (leaning in downwards): size [across, up the plate, thickness]"""
	k = 0.095 / 0.485
	return plate([x, -3.055 + (FEND + 0.02 - z) * k, z], nrm([0, -1, -k]), [0, -k, 1], size, off)


PLAIN = "dunkelgelb"               # small blocks: one plain colour (camouflage would give their sides another colour than their tops)
hull, turret = [], []


def P(name, doc=None, **k):
	p = {"name": name}
	if doc:
		p["_doc"] = D + doc
	p.update(k)
	hull.append(p)


def small(**k):
	return dict(edge_wear=False, **k)


def pin(p0, p1, r, segs, paint="base", chamfer=0.0, **k):
	"""a post / cap / bolt standing on a plate: a cylinder without the hidden bottom cap, optionally with a chamfered top"""
	d = [b - a for a, b in zip(p0, p1)]
	l = math.sqrt(sum(c * c for c in d))
	prof = [[r, 0.0], [r, round(l - chamfer, 5)]] + ([[r - chamfer, round(l, 5)]] if chamfer else [])
	return dict(type="lathe", p0=r4(p0), dir=[round(c / l, 6) for c in d], segs=segs, profile=prof, cap1=paint, paint=paint, **k)


# --- body
P("superstructure", "hull body between the tracks: belly, sloped lower tail; its top lies 6 cm under the upper hull's decks (closer, the bake paints its buried edges as worn lines on the deck)", type="prism_x",
  x=[-LOW_X, LOW_X], bevel=0.012,
  profile_yz=[[2.60, BELLY], [2.60, FEND + 0.02 - 0.05], [1.88, DECK - 0.06], [STEP0 - 0.04, DECK - 0.06], [STEP1 - 0.04, EDECK], [-2.74, EDECK],
			  [-3.055, FEND + 0.02], [-2.96, 0.64], [-2.72, BELLY]])
hull[-1]["profile_yz"][4][1] = hull[-1]["profile_yz"][5][1] = round(EDECK - 0.06, 4)
g0 = NOSE[0] - (FEND - NOSE[1]) / GK
ge = NOSE[0] - (EDGE - NOSE[1]) / GK
sec = [[SB_X, FEND], [SB_X, EDGE], [side_x(DECK), DECK]]
P("upper_hull", "upper hull over the tracks: long flat glacis (%.0f deg from vertical), short upright edge, sides leaning in %.0f deg, low flat deck h %.2f"
  % (90 - math.degrees(math.atan(GK)), math.degrees(math.atan(TS)), DECK), type="convex", mirror_points=True, bevel=0.014,
  points=[[SB_X, round(g0, 4), FEND], [SB_X, round(ge, 4), EDGE], [round(side_x(DECK), 4), GTOP[0], DECK]] + [[x if i < 2 else round(x, 4), STEP0, z] for i, (x, z) in enumerate(sec)])
P("engine_hull", "engine compartment: deck a step higher (h %.2f) behind the turret, falling away to the tail" % EDECK, type="convex", mirror_points=True, bevel=0.014,
  points=[[SB_X, STEP0, FEND], [SB_X, STEP0, EDGE], [round(side_x(DECK), 4), STEP0, DECK], [round(side_x(EDECK), 4), STEP1, EDECK], [round(side_x(EDECK), 4), TAIL_T[0], EDECK],
		  [round(side_x(TAIL_M[1]), 4), TAIL_M[0], TAIL_M[1]], [SB_X, -3.10, EDGE], [SB_X, -3.08, FEND]])
P("nose", "sharp nose: the glacis and the lower bow plate, both flat, meet in one horizontal edge at h %.2f" % NOSE[1], type="prism_x", x=[-1.02, 1.02], bevel=0.010,
  profile_yz=[[2.66, BELLY], list(NOSE), [round(g0 - 0.02, 4), round(glz(g0 - 0.02), 4)], [2.50, FEND], [2.50, BELLY]])
P("nose_edge_bead", "weld bead along the nose edge", type="cyl", p0=[-1.01, NOSE[0] - 0.004, NOSE[1]], p1=[1.01, NOSE[0] - 0.004, NOSE[1]], r=0.013, segs=6, edge_wear=False)
P("splash_rail", "low splash rail across the glacis", bevel=0.005, **on_glacis(0.0, 2.62, [2.30, 0.03, 0.045]))
for s in (-1, 1):
	n = nrm([0, 0.05, 1])
	P("front_fender", "flat front fender with an angled outer corner" if s < 0 else None, type="convex", bevel=0.005,
	  points=[[s * x, y, z + dz] for x, y, z in ((1.03, 2.50, 1.150), (1.515, 2.50, 1.150), (1.515, 2.80, 1.130), (1.43, 2.90, 1.124), (1.03, 2.90, 1.124)) for dz in (0.0, 0.018)])
	P("front_flap", "front mudguard flap, bent down and flared outwards" if s < 0 else None, type="convex",
	  points=[[s * x, y + dy, z] for x, y, z in ((1.015, 2.885, 1.142), (1.435, 2.885, 1.142), (1.015, 3.075, 0.95), (1.50, 3.075, 0.95)) for dy in (0.0, 0.016)])
	P("front_corner", None, type="convex",
	  points=[[s * x, y, z + dz] for x, y, z in ((1.43, 2.90, 1.124), (1.515, 2.80, 1.130), (1.50, 3.075, 0.95), (1.51, 2.93, 0.95)) for dz in (0.0, 0.016)], edge_wear=False)
	P("fender_web", "upright web that closes the front fender towards the nose" if s < 0 else None, type="prism_x", x=[min(s * 1.0, s * 1.03), max(s * 1.0, s * 1.03)], edge_wear=False,
	  profile_yz=[[2.45, 1.09], [2.45, 1.152], [2.89, 1.130], [3.075, 0.953], [2.98, 0.94]])
	P("fender_hinge", type="cyl", p0=[s * 1.06, 2.892, 1.145], p1=[s * 1.40, 2.892, 1.145], r=0.013, segs=6, edge_wear=False)
	P("rear_flap", type="convex",
	  points=[[s * x, y - dy, z] for x, y, z in ((1.04, -3.06, 1.15), (1.49, -3.06, 1.15), (1.04, -3.19, 0.88), (1.49, -3.19, 0.88)) for dy in (0.0, 0.016)])
	P("rear_flap_hinge", type="cyl", p0=[s * 1.10, -3.085, 1.14], p1=[s * 1.44, -3.085, 1.14], r=0.013, segs=6, edge_wear=False)
P("final_drive", "rear final-drive housing", type="cyl", p0=[LOW_X - 0.02, -2.62, 0.70], p1=[LOW_X + 0.10, -2.62, 0.70], r=0.19, segs=12, mirror=True)
P("idler_mount", type="cyl", p0=[LOW_X - 0.02, 2.62, 0.72], p1=[LOW_X + 0.07, 2.62, 0.72], r=0.13, segs=10, mirror=True)

# --- glacis: driver front left, lamps in guards, mirrors, tow gear, gun lock
hc = [-0.56, 2.17, glz(2.17)]
P("driver_hatch", "driver's round hatch in the glacis, front left, with three periscopes ahead of it", type="lathe", p0=r4(hc), dir=r4(GN), segs=20,
  profile=[[0.30, -0.02], [0.30, 0.022], [0.265, 0.026], [0.265, 0.05], [0.235, 0.062]], cap1="base")
P("driver_hatch_handle", paint="steel_dark", **small(**on_glacis(-0.56, 2.23, [0.14, 0.022, 0.024], off=0.062)))
P("driver_hatch_hinge", paint=PLAIN, **small(**on_glacis(-0.88, 2.17, [0.09, 0.16, 0.05])))
for x, y in ((-0.56, 2.545), (-0.86, 2.50), (-0.26, 2.50)):
	P("driver_periscope", bevel=0.008, **on_glacis(x, y, [0.19, 0.09, 0.075]))
	g = on_glacis(x, y + 0.0418, [0.14, 0.0152, 0.035], off=0.03)  # reaches 7 mm back into the housing
	P("driver_periscope_glass", paint="glass", **small(**g))
P("glacis_panel", "bolted access panel on the right of the glacis", bevel=0.004, **on_glacis(0.62, 2.28, [0.50, 0.36, 0.014]))
for dx in (-0.21, 0.21):
	for dy in (-0.14, 0.14):
		y = 2.28 + dy * GV[1]
		a = [0.62 + dx, y, glz(y)]
		P("panel_bolt", **pin([a[i] + GN[i] * 0.013 for i in range(3)], [a[i] + GN[i] * 0.026 for i in range(3)], 0.02, 6, edge_wear=False))
# folded gun travel lock on the centre line
P("gun_lock_foot", "gun travel lock folded flat on the glacis", type="obox", mirror=True, paint=PLAIN, **{k: v for k, v in on_glacis(0.16, 2.02, [0.07, 0.10, 0.06]).items() if k != "type"})
for s in (-1, 1):
	a, b = [s * 0.16, 2.02, glz(2.02)], [s * 0.05, 2.42, glz(2.42)]
	P("gun_lock_leg", type="cyl", p0=r4([a[i] + GN[i] * 0.04 for i in range(3)]), p1=r4([b[i] + GN[i] * 0.03 for i in range(3)]), r=0.018, segs=6, paint="steel_dark", edge_wear=False)
P("gun_lock_head", paint="steel_dark", **small(**on_glacis(0.0, 2.42, [0.17, 0.07, 0.055])))
for s in (-1, 1):
	x, y = s * 1.24, 2.70
	z = 1.148 + (2.80 - y) * 0.05
	P("headlight_foot", "headlight with a brush guard on each front fender" if s < 0 else None, type="obox", c=[x, y - 0.02, z + 0.045], size=[0.09, 0.12, 0.10], edge_wear=False)
	P("headlight", type="lathe", p0=[x, y - 0.09, z + 0.155], dir=[0, 1, 0], segs=12, profile=[[0.05, 0.0], [0.092, 0.05], [0.092, 0.13], [0.078, 0.14]], cap0="base", cap1="glass")
	for dx in (-0.135, 0.135):
		P("headlight_guard", type="cyl", p0=[round(x + dx, 4), y + 0.02, z - 0.005], p1=[round(x + dx, 4), y + 0.09, z + 0.24], r=0.012, segs=6, paint="steel_dark", edge_wear=False)
	P("headlight_guard_bar", type="cyl", p0=[round(x - 0.147, 4), y + 0.09, z + 0.24], p1=[round(x + 0.147, 4), y + 0.09, z + 0.24], r=0.012, segs=6, paint="steel_dark", edge_wear=False)
	P("headlight_guard_mid", type="cyl", p0=[round(x - 0.14, 4), y + 0.055, z + 0.12], p1=[round(x + 0.14, 4), y + 0.055, z + 0.12], r=0.010, segs=6, paint="steel_dark", edge_wear=False)
	mx = s * 1.43
	P("mirror_stalk", "mirror on a stalk" if s < 0 else None, type="cyl", p0=[mx, 2.56, 1.155], p1=[s * 1.47, 2.60, 1.46], r=0.012, segs=5, paint="steel_dark", edge_wear=False)
	P("mirror", type="cyl", p0=[s * 1.47, 2.585, 1.50], p1=[s * 1.47, 2.615, 1.50], r=0.075, segs=12, paint="steel_dark", edge_wear=False)
	P("indicator", type="cyl", p0=[s * 1.43, 2.70, 1.145], p1=[s * 1.43, 2.70, 1.215], r=0.034, segs=8, paint="steel_dark", edge_wear=False)
	# tow gear on the lower bow plate
	P("tow_lug", "tow lugs and shackles on the lower bow plate" if s < 0 else None, type="obox", c=[s * 0.70, 2.93, 0.715], size=[0.075, 0.20, 0.15], rot=[-44, 0, 0], edge_wear=False)
	P("tow_shackle", type="cyl", p0=[s * 0.70 - 0.07, 3.02, 0.66], p1=[s * 0.70 + 0.07, 3.02, 0.66], r=0.05, segs=8, paint="steel_dark", edge_wear=False)
	P("front_lifting_eye", paint=PLAIN, **small(**on_glacis(s * 0.90, 2.03, [0.04, 0.14, 0.06])))

# --- deck: ring collar, side fittings
P("ring_collar", "turret-ring collar r 1.10, 4 cm over the deck (any T0-T5 turret sits on it)", **pin([0.0, RING[1], DECK - 0.01], [0.0, RING[1], RING[2]], 1.10, 36, chamfer=0.012))
for s in (-1, 1):
	P("deck_vent", type="obox", c=[s * 0.92, 1.62, DECK + 0.015], size=[0.26, 0.20, 0.05], edge_wear=False, paint=PLAIN)
	P("deck_filler", **pin([s * 0.98, -1.12, DECK - 0.005], [s * 0.98, -1.12, DECK + 0.03], 0.085, 12, chamfer=0.01))

# --- leaning upper sides: locker lids, tools (right), tow cable (left), handles
for s in (-1, 1):
	for y in (1.30, 0.42, -0.46):
		P("side_locker_lid", "flush locker lids along the leaning side plates" if (s < 0 and y > 1) else None, edge_wear=False, **on_side(y, 1.300, [0.22, 0.62, 0.014], s))
		P("side_locker_latch", paint="steel_dark", **small(**on_side(y, 1.240, [0.05, 0.07, 0.014], s, off=0.014)))
	P("side_weld", **small(**on_side(0.32, 1.180, [0.018, 3.2, 0.010], s)))
	P("side_lifting_eye", paint=PLAIN, **small(**on_side(1.76, 1.36, [0.05, 0.12, 0.055], s)))
	P("side_lifting_eye", paint=PLAIN, **small(**on_side(-2.62, 1.44, [0.05, 0.12, 0.055], s)))
# tools on the rear right side plate (as clamped on the parent vehicle)
for z, y0, y1, r, paint in ((1.27, -1.50, -2.32, 0.018, "wood"), (1.385, -1.44, -2.66, 0.016, "steel_dark")):
	P("tool_shaft", "shovel, crowbar and axe clamped on the rear of the right side plate" if z < 1.3 else None, type="cyl", p0=side_pt(y0, z, 0.030), p1=side_pt(y1, z, 0.030), r=r, segs=6, paint=paint, edge_wear=False)
P("shovel_blade", paint="metal_worn", **small(**on_side(-2.44, 1.27, [0.19, 0.27, 0.030])))
P("axe_head", paint="metal_worn", **small(**on_side(-1.52, 1.27, [0.15, 0.09, 0.045])))
for z, ys in ((1.27, (-1.70, -2.18)), (1.385, (-1.56, -2.02, -2.50))):
	for y in ys:
		P("tool_clamp", paint="steel_dark", **small(**on_side(y, z, [0.065, 0.045, 0.055])))
# tow cable on the left side plate
P("tow_cable", "tow cable along the rear of the left side plate", type="cyl", p0=side_pt(-1.46, 1.300, 0.026, -1), p1=side_pt(-2.55, 1.300, 0.026, -1), r=0.024, segs=6, paint="steel_dark", edge_wear=False)
P("tow_cable_low", type="cyl", p0=side_pt(-1.52, 1.235, 0.026, -1), p1=side_pt(-2.55, 1.235, 0.026, -1), r=0.024, segs=6, paint="steel_dark", edge_wear=False)
for y, z in ((-1.47, 1.300), (-1.55, 1.235)):
	P("tow_cable_eye", paint="metal_worn", **small(**on_side(y, z, [0.07, 0.12, 0.045], -1)))
P("tow_cable_bend", paint="steel_dark", **small(**on_side(-2.56, 1.268, [0.11, 0.05, 0.048], -1)))
for y in (-1.75, -2.05, -2.35):
	P("tow_cable_clamp", paint="steel_dark", **small(**on_side(y, 1.268, [0.14, 0.04, 0.056], -1)))
P("side_box", "flat accessory box on the left rear side plate", bevel=0.010, **on_side(-2.02, 1.420, [0.10, 0.60, 0.09], -1))

# --- engine deck: two louvred intakes, centre hatch, radiator fans' caps, tarpaulin, tool chest
for s in (-1, 1):
	P("intake_frame", "louvred cooling intakes on the engine deck" if s < 0 else None, type="obox", c=[s * 0.58, -2.05, EDECK + 0.015], size=[0.74, 0.94, 0.03], bevel=0.008)
	P("intake_dark", type="box", min=[round(s * 0.58 - 0.32, 4), -2.47, EDECK + 0.028], max=[round(s * 0.58 + 0.32, 4), -1.63, EDECK + 0.034], paint="grille", edge_wear=False)
	for k in range(8):
		P("intake_louvre", type="obox", c=[s * 0.58, round(-1.675 - k * 0.107, 4), EDECK + 0.043], size=[0.65, 0.045, 0.020], rot=[24, 0, 0], edge_wear=False, standoff="louvre slat, its ends sit in the intake frame")
	P("engine_filler", **pin([s * 1.05, -1.62, EDECK - 0.005], [s * 1.05, -1.62, EDECK + 0.045], 0.075, 12, chamfer=0.01))
P("engine_hatch", "hinged centre access strip", type="obox", c=[0.0, -2.05, EDECK + 0.012], size=[0.30, 0.94, 0.024], bevel=0.006)
for y in (-1.75, -2.35):
	P("engine_hatch_handle", type="obox", c=[0.0, y, EDECK + 0.034], size=[0.14, 0.024, 0.022], paint="steel_dark", edge_wear=False)
P("tarpaulin", "rolled tarpaulin strapped across the tail of the engine deck", type="cyl", p0=[-0.62, -2.68, EDECK + 0.062], p1=[0.86, -2.68, EDECK + 0.062], r=0.070, segs=14, paint="uk_scc2_light", edge_wear=False)
for x in (-0.35, 0.12, 0.60):
	P("tarpaulin_strap", type="cyl", p0=[x - 0.025, -2.68, EDECK + 0.062], p1=[x + 0.025, -2.68, EDECK + 0.062], r=0.077, segs=8, paint="steel_dark", edge_wear=False)
P("tool_chest", "tool chest on the left of the engine deck", type="obox", c=[-1.045, -2.30, EDECK + 0.060], size=[0.23, 0.72, 0.12], bevel=0.006)
P("tool_chest_lid", type="obox", c=[-1.045, -2.30, EDECK + 0.126], size=[0.226, 0.716, 0.014], edge_wear=False)
for y in (-2.52, -2.08):
	P("tool_chest_latch", type="box", min=[-0.931, y - 0.03, EDECK + 0.055], max=[-0.919, y + 0.03, EDECK + 0.108], paint="steel_dark", edge_wear=False)

# --- tail (unseen on the references: designed): sloped upper plate, exhaust louvres, lamps, tow pintle, spare links
for s in (-1, 1):
	P("exhaust_box", "armoured exhaust louvres in the tail plate" if s < 0 else None, bevel=0.010, **on_rear(s * 0.62, 0.93, [0.52, 0.28, 0.092]))
	P("exhaust_dark", paint="grille", **small(**on_rear(s * 0.62, 0.93, [0.44, 0.21, 0.008], off=0.089)))
	for k in range(4):
		P("exhaust_louvre", paint="exhaust_rust", **small(**on_rear(s * 0.62, 0.853 + k * 0.052, [0.45, 0.020, 0.030], off=0.090)))
	P("tail_lamp", type="obox", c=[s * 1.30, -3.115, 1.135], size=[0.15, 0.06, 0.075], edge_wear=False)
	P("tail_lamp_glass", type="box", min=[round(s * 1.30 - 0.055, 4), -3.150, 1.112], max=[round(s * 1.30 + 0.055, 4), -3.143, 1.158], paint="glass", edge_wear=False)
	P("rear_tow_lug", type="obox", c=[s * 0.72, -2.98, 0.66], size=[0.075, 0.22, 0.14], rot=[14, 0, 0], edge_wear=False)
	P("rear_tow_shackle", type="cyl", p0=[s * 0.72 - 0.07, -3.10, 0.63], p1=[s * 0.72 + 0.07, -3.10, 0.63], r=0.05, segs=10, paint="steel_dark", edge_wear=False)
P("tow_pintle", type="obox", c=[0.0, -3.02, 0.72], size=[0.24, 0.16, 0.18], bevel=0.010)
P("tow_pintle_hook", type="cyl", p0=[0.0, -3.13, 0.63], p1=[0.0, -3.13, 0.81], r=0.035, segs=8, paint="steel_dark", edge_wear=False)
P("tow_pintle_arm", type="obox", c=[0.0, -3.09, 0.72], size=[0.07, 0.10, 0.05], paint="steel_dark", edge_wear=False)
for i in range(4):
	x = 0.42 + i * 0.165
	P("spare_link", "spare track links on the upper tail slope" if i == 0 else None, paint="metal_worn", **small(**on_tail(x, -2.955, [0.145, 0.30, 0.035])))
	for dy in (-0.055, 0.055):
		P("spare_link_grouser", paint="track_steel", **small(**on_tail(x, -2.955 + dy, [0.145, 0.04, 0.018], off=0.035)))
P("tail_step", type="obox", paint="steel_dark", **{k: v for k, v in small(**on_tail(-0.95, -2.95, [0.22, 0.035, 0.03])).items() if k != "type"})

# ------------------------------------------------------------------------------------------------ turret (ring-local -> world)


def W(v):
	return r4([v[0] + RING[0], v[1] + RING[1], v[2] + RING[2]])


def shift(p):
	for key in ("c", "p0", "p1", "min", "max"):
		if key in p:
			p[key] = W(p[key])
	return p


def T(name, doc=None, **k):
	p = {"name": name}
	if doc:
		p["_doc"] = D + doc
	p.update(k)
	turret.append(shift(p))


ZT = 0.565                          # flat roof over the ring
WB, TL = 1.20, 0.72                 # half width at the base of the flat side, its lean (dx per dz, 35.8 deg)
YS1, YS2 = 0.36, -0.84              # the flat part of each side
Z0 = 0.06


def tw(z):
	return WB - (z - Z0) * TL


QUARTER = [math.pi / 2 * i / 400 for i in range(401)]


def sup(a, n):
	"""superellipse quarter: (sin-like, cos-like) at angle a"""
	s_, c_ = math.sin(a), math.cos(a)
	r = (s_ ** n + c_ ** n) ** (-1 / n)
	return r * s_, r * c_


def even_turn(pts, k):
	"""k segments along a dense curve, each with about the same share of its turning (and a little of its length), so no single facet edge is sharp"""
	acc, cum, la = 0.0, [0.0], None
	total = sum(math.dist(p, q) for p, q in zip(pts, pts[1:]))
	for p, q in zip(pts, pts[1:]):
		a = math.atan2(q[1] - p[1], q[0] - p[0])
		t = abs((a - la + math.pi) % (2 * math.pi) - math.pi) if la is not None else 0.0
		la = a
		acc += t / (math.pi / 2) + 0.35 * math.dist(p, q) / total
		cum.append(acc)
	out, j = [], 0
	for i in range(k + 1):
		while j < len(cum) - 1 and cum[j] < acc * i / k - 1e-9:
			j += 1
		out.append(pts[j])
	return out


def outline(w, yf, yr, nf, nr, kf=8, kr=9):
	"""plan outline (x, y): a rounded front, a straight flat side, a squarer rounded rear"""
	h = even_turn([(w * sup(a, nf)[0], YS1 + (yf - YS1) * sup(a, nf)[1]) for a in QUARTER], kf)
	h += even_turn([(w * sup(a, nr)[1], YS2 + (yr - YS2) * sup(a, nr)[0]) for a in QUARTER], kr)
	h[0], h[-1] = (0.0, yf), (0.0, yr)
	return h + [(-x, y) for x, y in reversed(h[1:-1])]


rings = []
for z, w, yf, yr, nf, nr in ((0.0, 1.13, 1.05, -0.99, 2.3, 2.3), (Z0, WB, 1.10, -1.12, 2.3, 2.3), (0.16, tw(0.16), 1.075, -1.32, 2.3, 2.35), (0.28, tw(0.28), 1.03, -1.43, 2.3, 2.4),
							 (0.40, tw(0.40), 0.955, -1.455, 2.3, 2.4), (0.475, tw(0.475), 0.87, -1.425, 2.3, 2.4), (0.53, 0.825, 0.77, -1.35, 2.25, 2.35), (ZT, 0.72, 0.60, -1.24, 2.2, 2.3)):
	rings.append([W((x, y, z)) for x, y in outline(w, yf, yr, nf, nr)])


def drape_plan(rs):
	"""camo_ab of a casting lofted upwards: the roof ring keeps its plan position (x, y), each lower vertex lies further out by the
	path length down the surface, so the camouflage runs over the shoulders without a break or a stretch"""
	out = [[None] * len(rs[0]) for _ in rs]
	for i in range(len(rs[0])):
		t, b = rs[-1][i], rs[2][i]
		dx, dy = b[0] - t[0], b[1] - t[1]
		l = math.hypot(dx, dy)
		path = 0.0
		for j in range(len(rs) - 1, -1, -1):
			if j < len(rs) - 1:
				path += math.dist(rs[j][i], rs[j + 1][i])
			out[j][i] = r4([t[1] + dy / l * path, t[0] + dx / l * path])
	return out


def drape_bore(rs):
	"""camo_ab of a casting lofted along the bore: (y along the surface, arc length round the section from the top)"""
	out, top = [], 0.0
	for j, ring in enumerate(rs):
		n = len(ring)
		k0 = max(range(n), key=lambda i: (round(ring[i][2], 6), ring[i][0]))
		if j:
			top += math.dist(rs[j][k0], rs[j - 1][k0])
		ab = [None] * n
		for sg in (1, -1):
			acc, prev = 0.0, ring[k0]
			for m in range(0, n // 2 + (1 if sg > 0 else 0)):
				p = ring[(k0 - sg * m) % n]
				acc += math.dist(p, prev)
				prev = p
				if ab[(k0 - sg * m) % n] is None:
					ab[(k0 - sg * m) % n] = r4([rs[0][0][1] + top, sg * acc])
		out.append(ab)
	return out

turret.append({"name": "shell", "_doc": D + "large rounded cast turret: %.2f m wide at the ring (almost hull-wide), %.2f m long, sides leaning in %.0f deg with one flat stretch a side (it carries the "
			   "markings), rounded front, short flat roof %.2f over the ring, undercut overhanging bustle. `points` only feeds the height check" % (2 * WB, 1.10 + 1.46, math.degrees(math.atan(TL)), ZT),
			   "type": "loft_rings", "rings": rings, "camo_ab": drape_plan(rings), "points": [W((0, 0, ZT))]})
TSN = nrm([1, 0, TL])


def on_tside(y, z, size, s=1, off=0.0):
	"""size [up the slope, along, thickness]"""
	return plate([s * tw(z), y, z], [s * TSN[0], 0, TSN[2]], [0, 1, 0], size, off)


# roof: commander's cupola (right rear), loader hatch (left), tall periscope tube, sights, ventilator
CU = (0.36, -0.44)
T("cupola_ring", "low commander's cupola, right rear, with seven vision blocks and the lid hinge at the back", type="lathe", p0=[CU[0], CU[1], ZT - 0.01], dir=[0, 0, 1], segs=20,
  profile=[[0.335, 0.0], [0.335, 0.035], [0.305, 0.05], [0.29, 0.135], [0.255, 0.15]], cap1="base")
for k in range(-3, 4):
	a = math.pi / 2 + k * math.pi / 4
	T("cupola_block", type="obox", c=[round(CU[0] + 0.272 * math.cos(a), 4), round(CU[1] + 0.272 * math.sin(a), 4), ZT + 0.088], size=[0.075, 0.12, 0.05], rot=[0, 0, round(math.degrees(a), 2)],
	  paint="glass", edge_wear=False)
T("cupola_lid", type="lathe", p0=[CU[0], CU[1], ZT + 0.135], dir=[0, 0, 1], segs=18, profile=[[0.225, 0.0], [0.225, 0.03], [0.17, 0.055]], cap1="base")
T("cupola_hinge", type="obox", c=[CU[0], CU[1] - 0.212, ZT + 0.155], size=[0.15, 0.07, 0.06], paint="steel_dark", edge_wear=False)
T("cupola_handle", type="obox", c=[CU[0], CU[1] + 0.06, ZT + 0.198], size=[0.12, 0.022, 0.022], paint="steel_dark", edge_wear=False)
LO = (-0.36, -0.36)
T("loader_hatch", "loader's round hatch, left: a ring and a lid on it", type="lathe", p0=[LO[0], LO[1], ZT - 0.01], dir=[0, 0, 1], segs=18,
  profile=[[0.29, 0.0], [0.29, 0.032], [0.28, 0.04], [0.245, 0.04], [0.245, 0.062], [0.235, 0.07]], cap1="base")
T("loader_hatch_hinge", type="obox", c=[LO[0], LO[1] - 0.265, ZT + 0.030], size=[0.24, 0.07, 0.07], paint="steel_dark", edge_wear=False)
T("loader_hatch_handle", type="obox", c=[LO[0], LO[1] + 0.07, ZT + 0.069], size=[0.12, 0.022, 0.022], paint="steel_dark", edge_wear=False)
T("loader_periscope", type="obox", c=[-0.40, 0.03, ZT + 0.04], size=[0.18, 0.11, 0.08], bevel=0.008)
T("loader_periscope_glass", type="obox", c=[-0.40, 0.087, ZT + 0.05], size=[0.13, 0.006, 0.036], paint="glass", edge_wear=False)
PT = (0.46, 0.13)
T("periscope_foot", "tall observation periscope tube on the right of the roof (total height %.2f m)" % (RING[2] + 1.03), type="cyl", p0=[PT[0], PT[1], ZT - 0.01], p1=[PT[0], PT[1], ZT + 0.05], r=0.13, segs=14)
T("periscope_tube", type="cyl", p0=[PT[0], PT[1], ZT + 0.05], p1=[PT[0], PT[1], 0.90], r=0.078, segs=14)
T("periscope_band", type="cyl", p0=[PT[0], PT[1], 0.72], p1=[PT[0], PT[1], 0.745], r=0.088, segs=14, paint="steel_dark", edge_wear=False)
T("periscope_head", type="cyl", p0=[PT[0], PT[1], 0.89], p1=[PT[0], PT[1], 1.03], r=0.098, segs=14, paint="steel_dark", bevel=0.010, edge_wear=False)
T("periscope_window", type="obox", c=[PT[0], PT[1] + 0.092, 0.965], size=[0.11, 0.022, 0.075], paint="glass", edge_wear=False)
T("sight_hood", "gunner's roof sight", type="obox", c=[0.10, 0.36, ZT + 0.045], size=[0.24, 0.22, 0.09], bevel=0.014)
T("sight_glass", type="obox", c=[0.10, 0.472, ZT + 0.052], size=[0.17, 0.006, 0.042], paint="glass", edge_wear=False)
T("vent_dome", type="lathe", p0=[0.0, -0.86, ZT - 0.005], dir=[0, 0, 1], segs=14, profile=[[0.14, 0.0], [0.14, 0.03], [0.10, 0.065], [0.04, 0.078]], cap1="base")
for s in (-1, 1):
	for x, y in ((0.52, 0.34), (0.50, -1.10)):
		T("lifting_eye", type="obox", c=[s * x, y, ZT + 0.030], size=[0.032, 0.12, 0.07], edge_wear=False, paint=PLAIN)
	# smoke dischargers on the rear of each side
	T("smoke_bracket", "bank of four smoke dischargers on the rear of each turret side" if s < 0 else None, paint="steel_dark", **small(**on_tside(-0.755, 0.255, [0.10, 0.30, 0.055], s, off=-0.010)))
	for i in range(4):
		y = -0.650 - i * 0.07
		p = [s * (tw(0.255) + TSN[0] * 0.065), y, 0.255 + TSN[2] * 0.065]
		d = nrm([s * 0.42, 0.42, 0.80])
		T("smoke_tube", type="cyl", p0=r4([p[j] - d[j] * 0.06 for j in range(3)]), p1=r4([p[j] + d[j] * 0.16 for j in range(3)]), r=0.036, segs=6, paint="steel_dark", edge_wear=False)
	# hand rail along the shoulder
	sx, sz, sn = 0.863, 0.5025, nrm([0.055, 0, 0.076])
	for y in (0.24, -0.34):
		T("hand_rail_post", type="cyl", p0=[s * sx, y, sz], p1=r4([s * (sx + sn[0] * 0.055), y, sz + sn[2] * 0.055]), r=0.011, segs=5, paint="steel_dark", edge_wear=False)
	T("hand_rail", type="cyl", p0=r4([s * (sx + sn[0] * 0.055), 0.26, sz + sn[2] * 0.055]), p1=r4([s * (sx + sn[0] * 0.055), -0.36, sz + sn[2] * 0.055]), r=0.012, segs=5, paint="steel_dark", edge_wear=False)
	ax = s * 0.60
	T("antenna_base", type="cyl", p0=[ax, -0.93, ZT - 0.03], p1=[ax, -0.93, ZT + 0.09], r=0.042, segs=10, paint=PLAIN)
	T("antenna", type="cyl", p0=[ax, -0.93, ZT + 0.09], p1=[round(ax + s * 0.02, 4), -1.05, ZT + (1.45 if s > 0 else 1.15)], r=0.0085, r1=0.004, segs=4, paint="steel_dark", edge_wear=False)
	# rack behind the bustle
	for z in (0.20, 0.42):
		T("rack_side", "stowage rack behind the bustle (ten-sided side rails: with six sides their edges wear the casting they run into)" if (s < 0 and z < 0.3) else None, type="cyl", p0=[s * 0.72, -1.02, z], p1=[s * 0.72, -1.80, z], r=0.016, segs=10, paint="steel_dark", edge_wear=False)
	for x in (0.24, 0.72):
		T("rack_post", type="cyl", p0=[s * x, -1.80, 0.19], p1=[s * x, -1.80, 0.43], r=0.014, segs=6, paint="steel_dark", edge_wear=False)
for z in (0.20, 0.42):
	T("rack_rear", type="cyl", p0=[-0.735, -1.80, z], p1=[0.735, -1.80, z], r=0.016, segs=6, paint="steel_dark", edge_wear=False)
T("rack_front", type="cyl", p0=[-0.72, -1.47, 0.20], p1=[0.72, -1.47, 0.20], r=0.014, segs=6, paint="steel_dark", edge_wear=False)
T("rack_floor", type="obox", c=[0.0, -1.635, 0.196], size=[1.44, 0.34, 0.016], paint="steel_dark", edge_wear=False, standoff="floor plate of the bustle rack, lying on its front and rear rails")
T("rack_box", "ammunition box, tarpaulin roll and jerrycan in the rack", type="obox", c=[-0.33, -1.63, 0.313], size=[0.56, 0.27, 0.22], bevel=0.006)
T("rack_box_lid", type="obox", c=[-0.33, -1.63, 0.429], size=[0.556, 0.266, 0.014], edge_wear=False)
T("rack_roll", type="cyl", p0=[0.03, -1.63, 0.302], p1=[0.47, -1.63, 0.302], r=0.10, segs=14, paint="uk_scc2_light", edge_wear=False)
for x in (0.12, 0.38):
	T("rack_roll_strap", type="cyl", p0=[x - 0.02, -1.63, 0.302], p1=[x + 0.02, -1.63, 0.302], r=0.108, segs=8, paint="steel_dark", edge_wear=False)
T("rack_jerrycan", type="obox", c=[0.60, -1.63, 0.358], size=[0.15, 0.30, 0.31], bevel=0.018)

# ------------------------------------------------------------------------------------------------ guns (trunnion-relative -> world)
TY, TZ = TRUN[1], TRUN[2]


def G(v):
	return r4([v[0] + TRUN[0], v[1] + TY, v[2] + TZ])


def gp(name, doc=None, **k):
	p = {"name": name}
	if doc:
		p["_doc"] = D + doc
	p.update(k)
	for key in ("c", "p0", "p1", "min", "max"):
		if key in p:
			p[key] = G(p[key])
	if "points" in p:
		p["points"] = [G(q) for q in p["points"]]
	if "rings" in p:
		p["rings"] = [[G(q) for q in ring] for ring in p["rings"]]
		p["camo_ab"] = drape_bore(p["rings"])
	return p


def sec_ring(y, hw, hh, dz=0.0, n=2.7, k=20):
	"""rounded-rectangle section across the bore"""
	out = []
	for i in range(k):
		a = 2 * math.pi * (i + 0.5) / k
		c, s_ = math.cos(a), math.sin(a)
		r = (abs(c) ** n + abs(s_) ** n) ** (-1 / n)
		out.append((hw * r * c, y, dz + hh * r * s_))
	return out


# --- light gun T5: bulbous cast mantlet, searchlight box, slim tube, thick sleeve, long open brake
LG_TIP = 3.55
BR0, BR1 = 3.05, LG_TIP
lg = [
	gp("mantlet", "big bulbous cast mantlet standing well out of the turret front", type="loft_rings",
	   rings=[sec_ring(0.02, 0.48, 0.19, -0.03), sec_ring(0.24, 0.57, 0.228, 0.005), sec_ring(0.46, 0.585, 0.240, 0.010), sec_ring(0.68, 0.565, 0.236, 0.010), sec_ring(0.84, 0.48, 0.222, 0.004), sec_ring(0.95, 0.345, 0.20, 0, 2.4),
			  sec_ring(1.00, 0.21, 0.175, 0, 2.1)]),
	gp("coax_boss", type="cyl", p0=[0.36, 0.78, 0.045], p1=[0.36, 0.98, 0.045], r=0.055, segs=10),
	gp("coax_muzzle", **pin([0.36, 0.98, 0.045], [0.36, 1.05, 0.045], 0.024, 8, "steel_dark", edge_wear=False)),
	gp("telescope_port", type="lathe", p0=[-0.34, 0.80, 0.075], dir=[0, 1, 0], segs=10, profile=[[0.042, 0.0], [0.042, 0.165], [0.026, 0.165], [0.026, 0.155]], cap1="glass"),
	gp("mantlet_eye", type="obox", c=[-0.45, 0.60, 0.200], size=[0.03, 0.10, 0.10], edge_wear=False, paint=PLAIN),
	gp("mantlet_eye", type="obox", c=[0.45, 0.60, 0.200], size=[0.03, 0.10, 0.10], edge_wear=False, paint=PLAIN),
	gp("searchlight_bracket", "searchlight box on a bracket above the mantlet (it moves with the gun); the box is plain olive green so the square reads from above over the camouflaged mantlet", type="obox", c=[-0.17, 0.77, 0.200], size=[0.05, 0.30, 0.13], paint="steel_dark", edge_wear=False, standoff="bracket plate between the mantlet and the searchlight tray"),
	gp("searchlight_bracket", type="obox", c=[0.17, 0.77, 0.200], size=[0.05, 0.30, 0.13], paint="steel_dark", edge_wear=False, standoff="bracket plate between the mantlet and the searchlight tray"),
	gp("searchlight_tray", type="obox", c=[0.0, 0.81, 0.275], size=[0.41, 0.38, 0.024], paint="steel_dark", edge_wear=False),
	gp("searchlight_box", type="obox", c=[0.0, 0.81, 0.437], size=[0.52, 0.46, 0.30], bevel=0.030, paint="olivgruen", standoff="searchlight box on its tray and two brackets above the mantlet"),
	gp("searchlight_lens", type="lathe", p0=[0.0, 1.035, 0.437], dir=[0, 1, 0], segs=18, profile=[[0.135, 0.0], [0.135, 0.030], [0.114, 0.030], [0.114, 0.018]], paint="steel_dark", cap1="glass", edge_wear=False),
	gp("searchlight_rib", type="obox", c=[0.0, 0.81, 0.593], size=[0.36, 0.30, 0.014], edge_wear=False, paint="olivgruen"),
	gp("searchlight_handle", type="obox", c=[0.0, 0.81, 0.612], size=[0.16, 0.026, 0.026], paint="steel_dark", edge_wear=False),
	gp("searchlight_cable_box", type="obox", c=[0.0, 0.565, 0.44], size=[0.18, 0.05, 0.14], paint="steel_dark", edge_wear=False),
]
for i in range(6):
	a = 2 * math.pi * (i + 0.5) / 6
	lg.append(gp("collar_bolt", **pin([0.145 * math.cos(a), 1.055, 0.145 * math.sin(a)], [0.145 * math.cos(a), 1.078, 0.145 * math.sin(a)], 0.016, 5, "steel_dark", edge_wear=False)))
# the open brake: rear cone (profile), a middle web and a front ring joined by a top and a bottom strap; two windows a side
RB = 0.122
for sg in (-1, 1):
	pts = []
	for y in (BR0 + 0.07, LG_TIP - 0.02):
		for deg in (-52, -26, 0, 26, 52):
			a = math.radians(90 + deg)
			pts.append((RB * math.cos(a), y, sg * RB * math.sin(a)))
	lg.append(gp("brake_strap", "long open two-window muzzle brake" if sg < 0 else None, type="convex", points=pts, paint="steel_dark", edge_wear=False))
lg += [gp("brake_web", type="cyl", p0=[0, 3.305, 0], p1=[0, 3.345, 0], r=0.118, segs=16, paint="steel_dark", edge_wear=False),
	   gp("brake_ring", type="lathe", p0=[0, 3.475, 0], dir=[0, 1, 0], segs=16, profile=[[0.128, 0.0], [0.128, 0.063], [0.116, 0.075], [0.068, 0.075], [0.060, 0.050]], paint="steel_dark", cap0="steel_dark", cap1="grille", edge_wear=False)]
lg_prof = [[0.94, 0.172], [1.06, 0.172], [1.06, 0.118], [1.22, 0.110], [1.24, 0.080], [2.06, 0.074], [2.06, 0.118], [2.12, 0.118], [2.12, 0.108], [2.90, 0.108], [2.90, 0.118],
		   [2.96, 0.118], [2.98, 0.080], [3.05, 0.080], [3.10, 0.118], [3.14, 0.122]]
lg_paints = ["base"] + ["steel_dark"] * 14  # one plain colour from the mantlet flange to the brake: a camouflaged sleeve breaks the line over the glacis
gun = {"segs": 14, "tip_y": round(TY + LG_TIP, 4), "camo_shift": -1.60,
	   "_doc": D + "light gun T5 (cosmetic shape only): trunnion -> muzzle %.2f m; slim dark tube r 0.080 -> 0.074, one thick 0.9 m sleeve r 0.108 just behind a long open "
	   "two-window brake (T4: a short bulge at mid tube and a closed slotted cylinder)" % LG_TIP,
	   "profile": [[round(y + TY, 4), r] for y, r in lg_prof], "paints": lg_paints, "parts": lg}

# --- autocannon T5 (variants part): twin long barrels side by side in a compact armoured housing seated on its mantlet, ammunition boxes at the sides
AC_TIP, BX = 3.25, 0.17
ac = [
	gp("mantlet_base", "rounded cast mantlet plate of the twin mount; its narrower neck reaches 0.24 m further back, so it also sinks into the small starter turrets", type="loft_rings",
	   rings=[sec_ring(-0.08, 0.265, 0.115, 0.012, 3.2), sec_ring(0.13, 0.275, 0.125, 0.012, 3.2), sec_ring(0.15, 0.335, 0.19, 0.0, 3.2), sec_ring(0.40, 0.355, 0.21, 0.0, 3.2), sec_ring(0.52, 0.34, 0.20, 0.0, 3.2), sec_ring(0.58, 0.30, 0.17, 0.0, 3.2)]),
	gp("housing", "compact armoured housing seated on the mantlet, chamfered all round, both barrels out of its front", type="convex", mirror_points=False, bevel=0.012,
	   points=[(s * x, y, z) for s in (-1, 1) for x, y, z in ((0.25, 0.50, -0.15), (0.25, 0.50, 0.13), (0.20, 0.50, 0.19), (0.25, 1.12, -0.13), (0.25, 1.12, 0.10), (0.20, 1.06, 0.17), (0.22, 1.24, -0.09), (0.22, 1.24, 0.08))]),
	gp("housing_lid", type="obox", c=[0.0, 0.78, 0.183], size=[0.30, 0.42, 0.022], bevel=0.005, edge_wear=False),
	gp("housing_lid_hinge", type="cyl", p0=[-0.12, 0.985, 0.185], p1=[0.12, 0.985, 0.185], r=0.016, segs=6, paint="steel_dark", edge_wear=False),
	gp("housing_lid_handle", type="obox", c=[0.0, 0.66, 0.204], size=[0.12, 0.022, 0.022], paint="steel_dark", edge_wear=False),
	gp("sight_port", type="obox", c=[0.0, 1.18, 0.118], size=[0.09, 0.10, 0.07], bevel=0.006),
	gp("sight_glass", type="obox", c=[0.0, 1.233, 0.122], size=[0.06, 0.008, 0.04], paint="glass", edge_wear=False),
	gp("cradle", type="obox", c=[0.0, 1.30, -0.055], size=[0.16, 0.24, 0.06], paint="steel_dark", edge_wear=False),
]
for s in (-1, 1):
	ac += [
		gp("ammo_box", "ammunition box on each side of the housing" if s < 0 else None, type="obox", c=[s * 0.310, 0.79, -0.005], size=[0.120, 0.40, 0.21], bevel=0.006),
		gp("ammo_box_lid", type="obox", c=[s * 0.313, 0.79, 0.107], size=[0.114, 0.40, 0.016], paint="steel_dark", edge_wear=False),
		gp("ammo_box_rib", type="obox", c=[s * 0.3735, 0.69, -0.005], size=[0.007, 0.03, 0.17], edge_wear=False),
		gp("ammo_box_rib", type="obox", c=[s * 0.3735, 0.89, -0.005], size=[0.007, 0.03, 0.17], edge_wear=False),
	]
for y in (1.62, 2.16):
	ac.append(gp("barrel_yoke", "yokes tie the two barrels" if y < 2 else None, type="obox", c=[0.0, y, 0.0], size=[0.25, 0.055, 0.05], paint="steel_dark", edge_wear=False))
ac_prof = [[1.18, 0.082], [1.30, 0.082], [1.30, 0.066]]
ac_paints = ["base", "base"]
for i in range(3):                  # stepped cooling collars on the jacket
	y = 1.44 + i * 0.26
	ac_prof += [[y, 0.066], [y, 0.079], [y + 0.06, 0.079], [y + 0.06, 0.066]]
ac_prof += [[2.18, 0.066], [2.22, 0.056], [2.88, 0.053], [3.20, 0.098], [AC_TIP, 0.098], [AC_TIP, 0.086], [AC_TIP - 0.16, 0.044]]
ac_paints += ["steel_dark"] * (len(ac_prof) - 2 - len(ac_paints)) + ["grille"]  # the cone inside is dark: a visible bore
ac_gun = {"segs": 12, "tip_y": round(TY + AC_TIP, 4), "trunnion_y": TY, "axis_z": TZ, "gun_dx": 0.0, "camo_shift": -1.60, "profile_x": [-BX, BX],
		  "_doc": D + "autocannon T5 (arcade invention, cosmetic shape only): TWO parallel barrels %.2f m apart, trunnion -> muzzle %.2f m, collared cooling jackets over the rear half and big conical flash hiders, in a "
		  "compact housing ON the mantlet with an ammunition box each side; %.2f m wide over all (T4: one barrel with a pan drum; T3: a short close-set pair)" % (2 * BX, AC_TIP, 0.748),
		  "profile": [[round(y + TY, 4), r] for y, r in ac_prof], "paints": ac_paints, "parts": ac}

# ------------------------------------------------------------------------------------------------ running gear
WR = 0.345
rg = {
	"_doc": D + "five dished dual road wheels a side (0.69 m, pitch 0.90: small gaps), four return rollers, spoked idler in front, drive sprocket at the rear, no skirts (layout as on the photographed parent vehicle)",
	"hull_x": LOW_X, "wheel_x": 1.265,
	"track": {"_doc": "0.45 m wide, 0.13 m pitch", "x": [1.04, 1.49], "thickness": 0.045, "link_pitch": 0.13, "points": 68, "sag": 0.012, "faces": [0, 1, 2],
			  "grouser": {"len": 0.075, "h": [0.022, 0.018], "inset": 0.0, "skip_inner_cap": True}, "horn": {"_doc": "no guide horns: hidden under the sponson", "x": [], "w": 0.04, "len": 0.06, "h": 0.075, "min_up": 0.85}},
	"road_wheels": {"r": WR, "z": 0.412, "y": [1.85, 0.95, 0.05, -0.85, -1.75], "x": {"in": 1.135, "out": 1.395}, "width": 0.13, "segs": 18, "inner_segs": 9,
					"profile": [[0.050, -0.034], [0.066, 0.006], [0.118, 0.014], [0.130, 0.046], [0.235, 0.050], [0.292, 0.004], [WR, 0.004], [WR, 0.13]],
					"paints": ["steel_dark", "base", "base", "base", "base", "rubber", "rubber"],
					"inner_profile": [[0.28, 0.0], [WR, 0.0], [WR, 0.13]], "inner_paints": ["rubber", "rubber"],
					"holes": {"n": 6, "rc": 0.185, "r": 0.028, "a": 0.046, "sides": 5}},
	"suspension": {"arm_r": 0.055, "pivot": [0.30, 0.13], "arm_x": 1.045, "pivot_x": 1.035, "axle_r": 0.05, "shock_on": [0, 1, 4], "shock": {"x": 1.03, "dy": [0.03, 0.20], "dz": [0.05, 0.50], "r": 0.04},
				   "bump_stop": {"size": [0.09, 0.12, 0.10], "dy": 0.0, "z": 0.83}},
	"return_rollers": {"r": 0.085, "yz": [[1.42, 0.932], [0.50, 0.932], [-0.40, 0.932], [-1.30, 0.925]], "x": 1.345, "width": 0.13, "segs": 8, "axle_r": 0.04,
					   "profile": [[0.035, -0.012], [0.060, 0.006], [0.085, 0.004], [0.085, 0.13]], "paints": ["base", "rubber", "rubber"]},
	"sprocket": {"_doc": "rear drive sprocket: two toothed rings on a dished, holed disc", "y": -2.62, "z": 0.70, "track_r": 0.302, "r": 0.338, "root_r": 0.262, "inner_r": 0.222, "teeth": 13, "ring_dx": 0.20, "ring_w": 0.045,
				 "disc_out": 0.004, "segs": 16, "disc_profile": [[0.055, -0.035], [0.085, 0.02], [0.13, 0.028], [0.195, 0.028], [0.228, 0.006], [0.232, 0.05]],
				 "disc_paints": ["base", "base", "base", "base", "base"], "holes": {"n": 8, "rc": 0.166, "r": 0.024, "a": 0.027, "sides": 4}},
	"idler": {"_doc": "spoked front idler", "y": 2.62, "z": 0.72, "r": 0.30, "inner_r": 0.245, "segs": 18, "ring_dx": 0.11, "ring_w": 0.08, "spokes": 8, "spoke_r": 0.026, "hub_r": 0.075,
			  "hub_profile": [[0.045, -0.035], [0.075, -0.02], [0.10, 0.01], [0.10, 0.08]], "hub_out": 0.155, "axle_r": 0.055},
}

# ------------------------------------------------------------------------------------------------ paint / markings
ta = math.atan(TL)
numbers, crosses = [], []
for s in (-1, 1):
	up = r4([-s * math.sin(ta), 0.0, math.cos(ta)])
	numbers.append({"c": W([s * (tw(0.25) + 0.0012 * TSN[0]), 0.105, 0.25 + 0.0012 * TSN[2]]), "u": [0.0, float(s), 0.0], "up": up, "text": "304", "fill": "black", "outline": "white", "height": 0.18, "node": "Turret"})
	crosses.append({"c": W([s * (tw(0.25) + 0.0012 * TSN[0]), -0.33, 0.25 + 0.0012 * TSN[2]]), "u": [0.0, float(s), 0.0], "up": up, "size": 0.32, "node": "Turret"})
crosses.append({"c": r4([-0.30, -2.95 - 0.0009, 1.35 + 0.0009]), "u": [1, 0, 0], "up": r4([0, 0.70711, 0.70711]), "size": 0.26, "_doc": "upper tail slope"})

spec = {
	"_doc": ("gx_ax_light5: garage-only Axis light T5 'Falke light', DESIGNED BY THE GAME (ADR 0017 designed parts, ADR 0073; cosmetic shapes, no weapon figures). Hull light T5: low sharp-nosed hull 6.2 x 3.0 m, "
			 "five dished wheels, rear drive. Turret light T5: large rounded casting. Gun = light gun T5. Variants: Gun_gx_ac_ax5 (autocannon T5). No data file (the variants spec's data_proposal.tank is the "
			 "stand-in). GENERATED by make_spec_gx_t5_axis_light.py: edit that and rerun it."),
	"id": "gx_ax_light5",
	"data": "data/tanks/germany/gx_ax_light5.json",
	"data_proposal": "assets/source/tanks/specs/gx_ax_light5_variants.json",
	"palette": "assets/source/tanks/palette.json",
	"shading": "soft",
	"blueprint": {"ring_y": RING[1], "ring_z": RING[2], "gun_axis_z": TZ, "muzzle_y": round(TY + LG_TIP, 4), "_note": "designed: ring on the collar, gun axis 0.30 over the ring"},
	"ring_x": 0.0, "gun_dx": 0.0, "trunnion_y": TY,
	"paint": {"base": "dunkelgelb", "camo": "ger_late_patches",
			  "weathering": {"_doc": "palette defaults; low hull: mud band ends at 1.05 m; running gear 0.6; turret weathered like the hull (as gx_ax_light4)", "mud_high": [0.45, 0.8, 1.05],
							 "nodes": {"Turret": 1.0, "Gun": 0.6, "WheelsL": 0.6, "WheelsR": 0.6, "default": 1.0}, "node_min": {"Turret": 0.12}},
			  "markings": {"crosses": crosses, "numbers": numbers}},
	"camo_scale": 1.15, "camo_offset_m": 0.061, "turret_camo_shift": 0.80,
	"_doc_camo": "camo fold of build_gx_t4_axis_light.py. Slot = +-3.15 / 1.15 = +-2.74 m: the two hull folds fall on plate edges, y +2.68 (the splash rail / nose seam) and -2.80 (the edge between engine deck and tail slope); turret and gun "
				 "stay in one slot each (no fold). The castings (turret shell, mantlets) carry `camo_ab`: the pattern is draped over them along the surface, so it does not break where a box projection changes its axis",
	"node_camo": {"Turret": "ger_late_patches", "Gun": "ger_late_patches", "WheelsL": None, "WheelsR": None},
	"vertex_shade": [
		{"_doc": "dark band at the turret base all round", "node": "Turret", "z0": 0.0, "z1": 0.12, "k0": 0.42, "k1": 1.0},
		{"_doc": "gun a little darker", "node": "Gun", "z0": -9, "z1": 9, "k0": 0.9, "k1": 0.9},
		{"_doc": "hull decks darker than the turret roof", "node": "Hull", "z0": 1.25, "z1": 1.44, "k0": 1.0, "k1": 0.8},
		{"_doc": "soot round the exhausts", "node": "Hull", "center": [0.0, -3.2, 0.95], "z0": 0.6, "z1": 1.0, "k0": 0.72, "k1": 1.0},
	],
	"hull": hull, "turret": turret, "gun": gun, "running_gear": rg,
}
RL_LG, RL_AC = round(TY + LG_TIP - RING[1], 4), round(TY + AC_TIP - RING[1], 4)
shape = {
	"hull": {"length_m": 6.2, "width_m": 3.0, "height_m": round(EDECK - 0.06, 4), "front_inset_from_m": NOSE[1], "front_top_inset_m": round(NOSE[0] - GTOP[0], 3), "rear_inset_from_m": 1.2, "rear_top_inset_m": 0.3},
	"turret": {"length_m": 2.92, "width_m": 2.4, "height_m": ZT, "pivot_offset_m": RING[1], "box_offset_m": -0.35, "ring_height_m": RING[2]},
	"muzzle": {"barrel_length_m": RL_LG, "height_m": TZ},
}
V = {
	"_doc": ("gx_ax_light5 variants: Turret_lx5 = the base turret (extras base); Gun_gx_lg_ax5 = the base gun (light gun T5); Gun_gx_ac_ax5 = the autocannon T5 (garage: {model gx_ax_light5, part Gun_gx_ac_ax5}), posed on the base "
			 "turret's trunnion. GENERATED by make_spec_gx_t5_axis_light.py."),
	"turrets": {"lx5": "base"},
	"guns": {"gx_lg_ax5": "base", "gx_ac_ax5": ac_gun},
	"gun_turret": {"gx_lg_ax5": "lx5", "gx_ac_ax5": "lx5"},
	"data_proposal": {"_doc": "Garage-only model: no data file exists or is wanted. `tank` = the stand-in shape and configurations the builder needs (designed values).", "guns": {},
					  "tank": {"shape": shape, "configurations": [
						  {"id": "light_gun", "guns": [{"gun": "gx_lg_ax5"}], "shape": {"muzzle": {"barrel_length_m": RL_LG, "height_m": TZ}}},
						  {"id": "autocannon", "guns": [{"gun": "gx_ac_ax5"}], "shape": {"muzzle": {"barrel_length_m": RL_AC, "height_m": TZ}}}]}},
}
for name, data in (("gx_ax_light5", spec), ("gx_ax_light5_variants", V)):
	with open(os.path.join(SP, name + ".json"), "w") as f:
		json.dump(data, f, indent="\t")
		f.write("\n")
	print("WROTE specs/%s.json" % name)
