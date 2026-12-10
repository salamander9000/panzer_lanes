"""US wave units of ADR 0063 (task wave-models): willys_jeep, m15a1, m3_75_hmc, cckw_rocket.

Called by build_units.build through the spec key "module": "wave2_us" as build(B, nodes, s, h): B = Body node,
nodes = Body / TeamMarker / Wreck (+ Turret / Gun from the spec keys `ring` / `gun`), s = spec, h = the
build_units module (running, hood, wheel, box, plate, loft, cyl, rod, lamp, marks, grill, cube_segment ...).
Blender +Y forward, +Z up, metres, origin on the ground under the footprint centre. Body geometry in world
coordinates, Turret / Gun geometry in their own frame (origin = s['ring'] / s['gun'], +Y = the weapon's forward).
The spec key `build` picks the vehicle. Real parts follow the drawings / photos in design/models/<id>/README.md;
the `_doc` keys of each spec name the designed parts and the read exaggerations (thicker barrels).
"""
import math
from mathutils import Vector
import build_tank as bt


def build(B, nodes, s, h):
	{"jeep": jeep, "m15": m15a1, "t30": t30, "rocket": rocket}[s["build"]](B, nodes, s, h)


# ------------------------------------------------------------------------------------------------ helpers

def wall(h, n, p0, p1, z0, z1, t, paint="base", b=.007):
	"""Vertical plate on the plan segment p0 -> p1 (x, y), thickness t to the left of the segment."""
	d = Vector((p1[0] - p0[0], p1[1] - p0[1]))
	k = Vector((-d.y, d.x)).normalized() * t
	h.plate(n, [(p0[0], p0[1], z0), (p1[0], p1[1], z0), (p1[0], p1[1], z1), (p0[0], p0[1], z1)], (k.x, k.y, 0), paint, b)


def star(n, c, xdir, ydir, R, t=.005):
	"""White five-pointed star on a plane (xdir, ydir) at c, raised t along xdir x ydir."""
	nz = Vector(xdir).cross(Vector(ydir))
	m = bt.frame(c, xdir, ydir, tuple(nz))
	pts = [((R if i % 2 == 0 else R * .40) * math.sin(i * math.pi / 5), (R if i % 2 == 0 else R * .40) * math.cos(i * math.pi / 5)) for i in range(10)]
	n.prism(pts, t, m, "white", "white")


def disc_wheel(n, c, axis, r, w, p="base_plain", segs=16):
	"""Tyre + pressed-steel disc along `axis` (outer face at c + axis * w)."""
	m = bt.axis_frame(c, axis)
	n.lathe([(r * .72, 0), (r * .92, .006), (r, w * .2), (r, w * .8), (r * .92, w), (r * .68, w + .004), (r * .58, w - .012),
			 (r * .32, w + .004), (r * .2, w + .03)], m, segs,
			["rubber", "rubber", "rubber", "rubber", "rubber_light", p, p, p], "steel_dark", "steel_dark", phase=0)


def hoop(n, c, axis, R, t, paint, segs=14):
	"""Closed ring (steering wheel, hand wheel) of square section 2t round `axis`."""
	m = bt.axis_frame(c, axis)
	n.lathe([(R - t, -t), (R + t, -t), (R + t, t), (R - t, t), (R - t, -t)], m, segs, paint)


def tube_open(n, p0, axis, L, ro, ri, paint, bore="grille", depth=.22, segs=8):
	"""Open launcher / gun tube from p0 along axis: outer wall, mouth lip, dark bore closed at `depth`."""
	m = bt.axis_frame(p0, axis)
	n.lathe([(ro, 0), (ro, L), (ri, L), (ri, L - depth)], m, segs, [paint, paint, bore], "steel_dark", bore, phase=0)


def m2_hb(n, y0, x=0.0, z=0.0, tip=1.2, r=.033, paint="steel_dark", grips=True):
	"""Browning M2 HB along +Y: receiver behind y0, barrel support, barrel to `tip`. Barrel radius `r` is
	the read value (real OD ~0.032 m, r 0.016: thickened, see the spec _doc)."""
	n.box((x, y0 - .23, z - .005), (.14, .46, .165), paint, bevel=.012)
	n.box((x, y0 - .27, z + .088), (.12, .28, .025), paint, bevel=.006)
	h_cyl = n.cyl
	h_cyl((x, y0, z), (x, y0 + .21, z), r * 1.55, 12, paint)
	h_cyl((x, y0 + .21, z), (x, tip - .05, z), r, 10, paint)
	h_cyl((x, tip - .05, z), (x, tip, z), r * 1.25, 10, paint)
	if grips:
		n.box((x, y0 - .475, z), (.12, .025, .09), paint, bevel=.004)
		for a in [-1, 1]:
			h_cyl((x + a * .045, y0 - .49, z), (x + a * .045, y0 - .56, z), .014, 6, paint)


# ------------------------------------------------------------------------------------------------ Willys MB

def jeep(B, nodes, s, h):
	"""Willys MB / Ford GPW 1/4 ton with the M31 pedestal and a .50 M2 (drawings 83092 / 84070, photo Mayen 1945)."""
	T, G = nodes["Turret"], nodes["Gun"]
	h.running(B, nodes, s)
	hw = s["footprint_m"][0] / 2 - .012
	yb = s["tub"]["rear"]
	# frame rails, front bumper channel, tow hooks
	for a in [-1, 1]:
		h.box(B, (a * .33, .06, .43), (.075, 3.0, .10), "steel_dark", .008)
		h.box(B, (a * .42, 1.655, .48), (.05, .04, .12), "steel_dark", .006)
	h.box(B, (0, 1.61, .50), (1.42, .10, .13), "base_plain", .015)
	# slotted grille with the headlights, bonnet, windscreen folded forward onto the bonnet
	h.box(B, (0, 1.44, .80), (.80, .05, .52), "base", .012)
	for i in range(9):
		h.box(B, (-.24 + i * .06, 1.466, .83), (.032, .012, .30), "grille", 0)
	for a in [-1, 1]:
		h.cyl(B, (a * .31, 1.44, .86), (a * .31, 1.48, .86), .08, "base_plain", 12)
		h.cyl(B, (a * .31, 1.48, .86), (a * .31, 1.487, .86), .064, "glass", 12)
	h.hood(B, s["bonnet"], "base")
	zf = s["bonnet"][-1][-1] + .03
	h.box(B, (0, .84, zf), (1.24, .44, .03), "base_plain", .008)
	for a in [-1, 1]:
		h.box(B, (a * .31, .84, zf + .013), (.54, .34, .012), "glass", 0)
		h.box(B, (a * .55, .62, zf - .02), (.05, .05, .06), "steel_dark", .006)
	# flat front wings with the rolled nose, inner aprons, blackout lamps
	for a in [-1, 1]:
		f = h.pz.strip_x(B, s["wing_yz"], .032, min(a * .43, a * hw), max(a * .43, a * hw), "base")
		B.bevel(f, .008)
		h.box(B, (a * .445, 1.03, .66), (.03, .80, .26), "base_plain", .006)
		h.box(B, (a * .66, 1.32, s["wing_yz"][1][1] + .035), (.06, .07, .05), "steel_dark", .008)
	# open tub: sides with the entry cut and the rear wheel arch, rear panel, floor, cowl / dash, wheel houses
	prof = [tuple(p) for p in s["tub"]["side_yz"]]
	for a in [-1, 1]:
		B.prism_yz(prof, min(a * hw, a * (hw - .035)), max(a * hw, a * (hw - .035)), "base", "base", .008)
	h.box(B, (0, yb + .02, .685), (2 * hw, .04, .45), "base", .012)
	h.box(B, (0, -.45, .475), (2 * hw - .07, 2.06, .03), "olive_drab_dark", 0)
	h.box(B, (0, .585, .82), (2 * hw - .07, .05, .36), "base", .01)
	h.box(B, (-.22, .555, .93), (.34, .02, .12), "steel_dark", .004)
	for a in [-1, 1]:
		h.box(B, (a * (hw - .145), -.875, .80), (.27, .92, .11), "base", .02)
		h.box(B, (a * (hw - .29), -.875, .64), (.03, .92, .33), "base", .006)
		# grab handle on the rear quarter, tool straps on the left side
		h.rod(B, (a * (hw + .012), -1.30, .82), (a * (hw + .012), -1.05, .82), .012, "steel_dark")
	h.rod(B, (-hw - .015, -.05, .60), (-hw - .015, .45, .56), .02, "wood")
	h.box(B, (-hw - .02, .46, .56), (.03, .14, .05), "steel_dark", .004)
	# seats (canvas over steel), steering wheel on the left
	for a in [-1, 1]:
		h.box(B, (a * .33, -.14, .62), (.42, .42, .09), "olive_drab_dark", .025)
		h.box(B, (a * .33, -.38, .83), (.42, .07, .36), "olive_drab_dark", .02)
	h.box(B, (0, -1.08, .62), (.84, .40, .09), "olive_drab_dark", .025)
	h.box(B, (0, -1.40, .79), (.84, .07, .30), "olive_drab_dark", .02)
	h.rod(B, (-.33, .45, .66), (-.33, .12, 1.12), .022, "steel_dark")
	hoop(B, (-.33, .10, 1.14), (0, -.55, 1), .19, .014, "steel_dark")
	# rear: spare wheel right of centre, jerrycan left, tail lamps, bumperettes, pintle hook
	disc_wheel(B, (.20, yb - .005, .95), (0, -1, 0), .36, .15)
	h.box(B, (-.45, yb - .075, .82), (.33, .15, .46), "base", .02)
	h.box(B, (-.45, yb - .155, .82), (.12, .012, .36), "base_plain", 0)
	for a in [-1, 1]:
		h.box(B, (a * .64, yb - .02, .62), (.07, .04, .07), "marking_red", .006)
		h.box(B, (a * .56, yb - .06, .48), (.07, .11, .09), "steel_dark", .008)
	h.cyl(B, (0, yb - .02, .46), (0, yb - .12, .46), .03, "steel_dark", 8)
	for a in [-1, 1]:
		star(B, (a * (hw + .002), -.27, .64), (0, a, 0), (0, 0, 1), .13)
	# M31 pedestal: base flange + fixed lower post in Body, rotating upper post and cradle in Turret
	rx, ry, rz = s["ring"]
	h.cyl(B, (rx, ry, rz - .01), (rx, ry, rz + .03), .12, "steel_dark", 12)
	h.cyl(B, (rx, ry, rz + .03), (rx, ry, rz + .44), .05, "base_plain", 10)
	for a in [-1, 1]:
		h.rod(B, (rx + a * .16, ry, rz + .01), (rx, ry, rz + .30), .016, "base_plain")
	gz = s["gun"][2] - rz
	h.cyl(T, (0, 0, .40), (0, 0, gz - .07), .042, "steel_dark", 10)
	h.box(T, (0, 0, gz - .05), (.11, .18, .06), "steel_dark", .008)
	# M2 HB (Gun frame: origin at the cradle pintle)
	L = s["tip"] - s["gun"][1]
	# round 2: barrel, receiver and ammo can in the pale worn OD (units_us2 tone) so the gun reads over the dark tub
	gp = s["gun_paint"]
	m2_hb(G, .06, 0, 0, L, s["gun_r"], gp)
	h.box(G, (-.15, -.10, -.045), (.13, .30, .20), gp, .012)
	h.box(G, (0, -.05, -.10), (.08, .20, .06), "steel_dark", .006)
	# wreck: the pedestal knocked over with the gun across the tub
	W = nodes["Wreck"]
	h.rod(W, (rx, ry, rz), (rx + .28, ry - .30, rz + .62), .04, "steel_dark")
	h.box(W, (.32, ry - .55, rz + .62), (.14, .60, .16), "steel_dark", .01)
	h.rod(W, (.30, ry - .25, rz + .64), (.55, ry + .70, rz + .48), .028, "steel_dark")


# ------------------------------------------------------------------------------------------------ M3 chassis

def ht_chassis(B, nodes, s, h, bay, windscreen="up"):
	"""The M3 half-track chassis of build_units.halftrack (US branch, same numbers) with a replaceable fighting
	compartment `bay(B, s, h)` and the armoured windscreen either up or folded forward onto the bonnet (T30)."""
	h.running(B, nodes, s)
	h.hood(B, s["sections"], "base")
	bay(B, s, h)
	for a in [-1, 1]:
		h.wheelguards(B, s, a * s["xc"], s["axles"][0], s["r"], .36, "base")
		h.lamp(B, a * .74, 2.02, 1.31)
		h.plate(B, [(a * .92, .70, 1.90), (a * .82, 1.06, 1.47), (a * .84, 1.06, 1.0), (a * .92, -.03, 1.0), (a * .92, -.03, 1.90)], (-a * .065, 0, 0))
		h.box(B, (a * .90, .32, .84), (.38, .83, .085), "base_plain")
		h.box(B, (a * .922, .41, 1.36), (.036, .16, .034), "steel_dark", .006)
	h.box(B, (0, 2.304, 1.00), (1.04, .045, .55), "grille", .014)
	for j in range(5):
		B.box((0, 2.345, .795 + j * .106), (.94, .07, .069), "base_plain", m=None, bevel=.006)
	for a in [-1, 1]:
		h.cube_segment(B, (a * .55, 2.28, .63), (a * .55, 2.97, .64), .105, .13, "base_plain")
	h.box(B, (0, 2.99, .59), (1.80, .20, .15), "base_plain", .02)
	h.cyl(B, (-.53, 2.84, .78), (.53, 2.84, .78), .17, "steel_dark", 16)
	if windscreen == "up":
		h.plate(B, [(-.82, .75, 1.88), (.82, .75, 1.88), (.81, 1.04, 1.44), (-.81, 1.04, 1.44)], (0, -.05, 0))
		for a in [-1, 1]:
			h.box(B, (a * .41, .886, 1.70), (.49, .09, .065), "grille", .007)
	else:
		# T30: the windscreen armour hinged at its foot and folded forward onto the bonnet (TM 9-710 fig. 13)
		h.plate(B, [(-.81, 1.04, 1.46), (.81, 1.04, 1.46), (.80, 1.48, 1.44), (-.80, 1.48, 1.44)], (0, 0, .045))
		for a in [-1, 1]:
			h.box(B, (a * .41, 1.30, 1.50), (.49, .07, .02), "grille", .004)
			h.box(B, (a * .80, .93, 1.47), (.05, .20, .05), "steel_dark", .006)
	h.box(B, (0, -2.99, .78), (1.63, .20, .09), "base_plain")


def cab_seats(B, h):
	for a in [-1, 1]:
		h.box(B, (a * .40, .29, 1.09), (.40, .43, .13), "wood_dark", 0)
		h.box(B, (a * .40, .10, 1.28), (.4, .084, .38), "wood_dark", 0)


# ------------------------------------------------------------------------------------------------ M15A1

def m15a1(B, nodes, s, h):
	"""M15A1 CGMC: M3 chassis, cab closed at the back, low rear deck carrying the rotating M54 mount in its open
	armour box (drawing 66936 / 78042, photos JBLM). The box rotates with the guns (Gun node)."""
	G = nodes["Gun"]
	d = s["deck"]

	def low_deck(B, s, h):
		yf, yr, top, yt, zt = d["front"], d["rear"], d["top"], d["tail_y"], d["tail_z"]
		for a in [-1, 1]:
			h.box(B, (a * .935, (yf + yr) / 2, (.76 + top) / 2), (.05, yf - yr, top - .76), "base", 0)
			h.box(B, (a * .965, (yf + yr) / 2, top - .03), (.03, yf - yr, .05), "base_plain", 0)
			h.plate(B, [(a * .96, yr, top), (a * .96, yr, .76), (a * .96, yt, zt)], (-a * .05, 0, 0), "base", .008)
		h.box(B, (0, (yf + yr) / 2, top - .03), (1.86, yf - yr, .05), "olive_drab_dark", .01)
		h.plate(B, [(-.96, yr, top), (.96, yr, top), (.96, yt, zt), (-.96, yt, zt)], (0, .05, 0), "base", .012)
		h.box(B, (0, yt + .03, zt - .03), (1.70, .07, .06), "steel_dark", .006)
		# cab back wall with the travel-lock bracket, cab seats
		h.plate(B, [(-.92, -.03, 1.0), (.92, -.03, 1.0), (.92, -.03, 1.93), (-.92, -.03, 1.93)], (0, -.05, 0), "base", .012)
		h.box(B, (0, -.09, 1.62), (.30, .06, .16), "steel_dark", .008)
		cab_seats(B, h)
		h.box(B, (0, .30, .98), (1.75, 1.2, .05), "olive_drab_dark", 0)

	ht_chassis(B, nodes, s, h, low_deck)
	# Gun frame: origin at the mount centre on the 37 mm axis, +Y = the guns' forward
	gx, gy, gz = s["gun"]
	L = s["tip"] - gy
	bx = s["box"]
	z0, z1, yf, yr, xw, xf, yc = bx["z0"] - gz, bx["z1"] - gz, bx["front"], bx["rear"], bx["half_w"], bx["front_half_w"], bx["chamfer_y"]
	t = .035
	# armour box: rear wall, sides, front chamfers, front plate with the gun window (open top)
	wall(h, G, (-xw, yr), (xw, yr), z0, z1, t, b=0)
	wall(h, G, (xw, yr), (xw, yc), z0, z1, t)
	wall(h, G, (xw, yc), (xf, yf), z0, z1, t)
	wall(h, G, (-xf, yf), (-xw, yc), z0, z1, t)
	wall(h, G, (-xw, yc), (-xw, yr), z0, z1, t)
	wo, wz0, wz1 = bx["window_half_w"], bx["window_z"][0] - gz, bx["window_z"][1] - gz
	wall(h, G, (xf, yf), (wo, yf), z0, z1, t, b=0)
	wall(h, G, (-wo, yf), (-xf, yf), z0, z1, t, b=0)
	wall(h, G, (wo, yf), (-wo, yf), z0, wz0, t, b=0)
	wall(h, G, (wo, yf), (-wo, yf), wz1, z1, t, b=0)
	h.box(G, (0, yr + .03, z1 - .02), (2 * xw - .1, .05, .04), "base_plain", 0)
	for a in [-1, 1]:
		star(G, (a * (xw + .002), -.15, (z0 + z1) / 2 + .08), (0, a, 0), (0, 0, 1), .26)
	# M54 mount: pedestal, cradle, 37 mm M1A2 with its clip feed, two M2 HB at the same level, ammo chests, seats
	h.cyl(G, (0, 0, z0 + .05), (0, 0, -.30), .22, "base_plain", 10)
	h.box(G, (0, -.05, -.20), (.66, .86, .20), "steel_dark", .02)
	h.box(G, (0, -.30, 0), (.20, .60, .22), "steel_dark", .015)
	h.box(G, (0, -.22, .19), (.07, .17, .20), "base_plain", .008)
	h.cyl(G, (0, .02, 0), (0, .58, 0), .075, "steel_dark", 10)
	G.lathe([(s["gun_r"] * 1.15, .58), (s["gun_r"], L - .07), (s["gun_r"] * 1.25, L - .07), (s["gun_r"] * 1.25, L), (s["gun_r"] * .55, L)],
			bt.axis_frame((0, 0, 0), (0, 1, 0)), 12, ["steel_dark", "steel_dark", "steel_dark", "steel_dark"], None, "grille")
	for a in [-1, 1]:
		mx, mz = a * s["mg_x"], s["mg_dz"]
		m2_hb(G, .12, mx, mz, s["mg_tip"], s["mg_r"], grips=False)
		h.box(G, (a * (s["mg_x"] + .17), -.12, mz - .04), (.13, .30, .22), "base", 0)
		h.box(G, (a * .50, -.78, -.45), (.30, .30, .06), "olive_drab_dark", 0)
		h.box(G, (a * .50, -.95, -.30), (.30, .05, .26), "olive_drab_dark", 0)
	h.box(G, (.30, -.20, .25), (.08, .16, .16), "steel_dark", .008)
	# wreck: the box knocked off its mount, leaning on the deck
	W = nodes["Wreck"]
	m = bt.frame((.15, gy, 1.55), (1, 0, .18), (0, 1, 0), (-.18, 0, 1))
	for a in [-1, 1]:
		W.box((a * .95, 0, 0), (.04, 2.0, .95), "steel_dark", m=m, bevel=.01)
	W.box((0, .95, -.1), (1.9, .04, .80), "steel_dark", m=m, bevel=.01)
	h.rod(W, (.05, gy + .9, 1.55), (-.25, gy + 2.3, 1.35), .04, "steel_dark")


# ------------------------------------------------------------------------------------------------ T30 HMC

def t30(B, nodes, s, h):
	"""75 mm HMC T30 (game name M3 75 mm HMC): M3 chassis and fighting compartment, windscreen armour folded onto
	the bonnet, 75 mm pack howitzer M1A1 on its mount behind the cab with the tall wedge shield (drawing 75670,
	photos TM 9-710 fig. 13, England 1943). The shield traverses with the howitzer (Gun node)."""
	G = nodes["Gun"]

	def bay(B, s, h):
		h.bay(B, s)
		# howitzer table at the front of the fighting compartment, ammunition bins, fuel tanks in the rear corners
		h.box(B, (0, -.55, 1.30), (.80, .70, .50), "base_plain", 0)
		for a in [-1, 1]:
			h.box(B, (a * .62, -2.55, 1.30), (.50, .52, .50), "base", 0)
			h.box(B, (a * .62, -1.75, 1.18), (.40, .80, .26), "olive_drab_dark", 0)
		# rear .50 on its pedestal (TM 9-2800: flexible on a pedestal mount at the rear centre)
		px, py, pz_ = s["mg_post"]
		h.cyl(B, (px, py, .98), (px, py, pz_ - .10), .045, "steel_dark", 10)
		h.box(B, (px, py, pz_ - .07), (.10, .18, .06), "steel_dark", .006)
		m2_hb(B, py + .30, px, pz_, py + 1.40, .024, grips=False)

	ht_chassis(B, nodes, s, h, bay, windscreen="folded")
	gx, gy, gz = s["gun"]
	L = s["tip"] - gy
	sh = s["shield"]
	xs = sh["half_w"]
	zb, zt = sh["z0"] - gz, sh["z1"] - gz
	yfront, ycrest, yrear = sh["front_y"] - gy, sh["crest_y"] - gy, sh["rear_y"] - gy
	# tall wedge shield: sloped front plate, crest, trapezoid side wings (open at the back for the crew)
	h.plate(G, [(-xs, yfront, zb), (xs, yfront, zb), (xs, ycrest, zt), (-xs, ycrest, zt)], (0, -.035, 0), "base", .01)
	# crest cap in the pale worn OD (round 2): a light bar across the hull from above
	h.box(G, (0, (ycrest + yrear) / 2, zt - .005), (2 * xs, sh["crest_cap"], .04), s["tube_paint"], .008)
	for a in [-1, 1]:
		h.plate(G, [(a * xs, yfront, zb), (a * xs, yrear, zb), (a * xs, yrear, zt), (a * xs, ycrest, zt)], (-a * .03, 0, 0), "base", .008)
		h.box(G, (a * xs, yrear + .02, (zb + zt) / 2), (.05, .04, zt - zb), "base_plain", 0)
	# armoured flap over the tube, howitzer M1A1: breech, plain tube with a muzzle lip, recuperator below
	# armoured housing over the tube in front of the shield (drawing 75670 side: a box on the tube, y 0.25-0.77 m)
	h.box(G, (0, s["housing"][0], s["housing"][1]), (.30, s["housing"][2], .15), s["tube_paint"], 0)
	r = s["gun_r"]
	h.box(G, (0, -.16, 0), (.26, .26, .24), "steel_dark", .02)
	h.box(G, (0, -.12, -.12), (.40, .60, .12), "steel_dark", .015)
	for a in [-1, 1]:
		h.box(G, (a * .19, -.05, -.06), (.04, .36, .26), "steel_dark", .008)
	# tube and recuperator in worn olive drab (painted, as photographed): a light short tube over the dark cab reads
	tp = s["tube_paint"]
	# round 2: fat tube with a dark muzzle band (s["band_m"]) and open bore: the stub of the "T" from above
	bm = s["band_m"]
	G.lathe([(r * 1.2, -.03), (r * 1.08, .45), (r, L - bm), (r * 1.06, L - bm), (r * 1.06, L), (r * .62, L), (r * .62, L - .10)],
			bt.axis_frame((0, 0, 0), (0, 1, 0)), 12, [tp, tp, "steel_dark", "steel_dark", "steel_dark", "grille"], "steel_dark", "grille")
	h.cyl(G, (0, -.05, -.15), (0, .74, -.15), .075, tp, 12)
	h.cyl(G, (0, .74, -.15), (0, .78, -.15), .058, "steel_dark", 12)
	# wreck: shield torn off and leaning forward over the cab
	W = nodes["Wreck"]
	m = bt.frame((0, .15, 1.75), (1, 0, 0), (0, .6, -.8), (0, .8, .6))
	W.box((0, 0, 0), (1.7, .60, .04), "steel_dark", m=m, bevel=.01)
	h.rod(W, (0, -.45, 1.85), (.20, .55, 1.55), .07, "steel_dark")


# ------------------------------------------------------------------------------------------------ CCKW + rockets

def rocket(B, nodes, s, h):
	"""GMC CCKW-353 (the gmc_cckw cab, bonnet, chassis and bed numbers; build_units.trucks US branch without the
	canvas) with a designed 4.5 in launcher: T27E2-style 3 x 8 tubes on a low turntable in the open bed."""
	G = nodes["Gun"]
	h.running(B, nodes, s)
	rear, front, w, z, _roof = s["cargo"]
	back, nose, cw, cz = s["cab"]
	hback, hnose, hw, hz = s["hood"]
	d = s["footprint_m"][1]
	canvas = "olive_drab"  # gmc_cckw paints its cab canvas olive_drab_worn, which the units_us bake remaps to olive_drab; units_us2 keeps the worn tone, so say olive_drab here
	for a in [-1, 1]:
		h.box(B, (a * .48, 0, .69), (.13, d - .28, .21), "steel_dark")
		h.wheelguards(B, s, a * s["xc"], s["axles"][0], s["r"], .36)
		h.box(B, (a * .91, (back + nose) / 2, .83), (.34, nose - back + .18, .10), "base_plain")
		h.lamp(B, a * .80, hnose - .19, 1.39)
		for j in range(3):
			h.box(B, (a * (w - .018), (front + rear) / 2, z + .11 + j * .118), (.055, front - rear, .11), "olive_drab", .007)
		for j in range(5):
			h.box(B, (a * w, rear + .10 + (front - rear - .2) * j / 4, z + .18), (.039, .072, .40), "base_plain", 0)
		h.marks(B, s, a * (w + .009), front - .53, z + .21)
	h.box(B, (0, (rear + front) / 2, z - .04), (w * 2, front - rear, .14), "wood_dark", .015)
	for y in [front - .04, rear + .04]:
		h.box(B, (0, y, z + .19), (w * 2, .065, .39), "base", .016)
	# bonnet, grille, winch, bonnet star, louvres, cab (as gmc_cckw)
	h.hood(B, [[hnose, hw * .82, .90, hw, .99, hw * .70, hz - .18], [hnose - .13, hw * .92, .90, hw * 1.06, 1.16, hw * .84, hz - .12], [hback, hw, 1.01, hw * 1.18, 1.23, hw * 1.08, hz]])
	h.grill(B, 0, hnose + .015, (hz + .83) / 2 - .03, hw * 1.34, hz - .99, "front")
	for x in [-.47, .47]:
		h.box(B, (x, 3.095, .85), (.083, .43, .30), "base_plain", .015)
	h.cyl(B, (-.445, 3.10, .91), (.445, 3.10, .91), .133, "steel_dark", 14)
	for x in [-.34, .34]:
		h.cyl(B, (x - .026, 3.10, .91), (x + .026, 3.10, .91), .158, "base_plain", 14)
	m = bt.frame((0, 2.12, 1.791), (1, 0, 0), (0, 1, -.095), (0, .095, 1))
	pts = [((.34 if j % 2 == 0 else .14) * math.sin(j * math.pi / 5), (.34 if j % 2 == 0 else .14) * math.cos(j * math.pi / 5)) for j in range(10)]
	B.prism(pts, .008, m, "white", "white")
	for j in range(6):
		for a in [-1, 1]:
			h.box(B, (a * hw * 1.067, hnose - .27 - j * .083, hz - .30), (.026, .025, .158), "steel_dark", 0)
	h.box(B, (0, (back + nose) / 2, 1.19), (cw * 1.94, nose - back, .59), "base", .043)
	zs = 1.71
	for a in [-1, 1]:
		x = a * cw * .96
		h.plate(B, [(x, back + .045, 1.11), (x, nose - .045, 1.11), (x, nose - .09, zs), (x, back + .035, zs)], (-a * .04, 0, 0))
		h.box(B, (x + a * .008, back + .17, zs - .13), (.039, .125, .035), "steel_dark", .007)
		for yb, yt in [(back + .03, back + .06), (nose - .06, nose - .26)]:
			h.cube_segment(B, (x, yb, zs - .09), (a * cw * .90, yt, cz - .06), .057, .065, "base_plain")
		h.plate(B, [(a * .028, nose - .037, zs), (a * cw * .89, nose - .037, zs), (a * cw * .86, nose - .246, cz - .10), (a * .028, nose - .246, cz - .10)], (0, -.018, 0), "glass", 0)
		h.box(B, (a * .40, (back + nose) / 2, 1.51), (.39, .44, .12), "wood_dark", 0)
	h.box(B, (0, back + .038, (cz + 1.42) / 2), (cw * 1.88, .076, cz - 1.42), canvas, .025)
	cr = []
	for y, sz in [(back - .04, .99), ((back + nose) / 2, 1.0), (nose - .18, .96)]:
		cr.append([(x * cw * sz, y, zz) for x, zz in [(-1, cz - .09), (-.94, cz - .026), (-.63, cz + .02), (.63, cz + .02), (.94, cz - .026), (1, cz - .09)]])
	h.loft(B, cr, canvas, .012)
	h.box(B, (0, d / 2 - .055, .67), (cw * 1.96, .11, .17), "base_plain")
	h.box(B, (0, -d / 2 + .055, .69), (cw * 1.93, .11, .13), "base_plain")
	for a in [-1, 1]:
		h.box(B, (a * .88, -d / 2 + .041, .79), (.075, .048, .057), "marking_red", .01)
	# rocket crates (M8 rockets) stacked in the rear of the bed, turntable race on the bed floor (designed)
	floor = z + .03
	for i, (x, y, k) in enumerate(s["crates"]):
		for j in range(k):
			h.box(B, (x, y, floor + .13 + j * .26), (.50, .44, .25), "wood", 0)
	gx, gy, gz = s["gun"]
	h.cyl(B, (0, gy, floor), (0, gy, floor + .08), s["turntable_r"], "steel_dark", 12)
	# Gun frame: origin above the traverse axis at the height of the tube-mouth centre; the rack leans back from it
	R = s["rack"]
	e = math.radians(R["elev_deg"])
	u = Vector((0, math.cos(e), math.sin(e)))
	v = Vector((0, -math.sin(e), math.cos(e)))
	Lf, Lr = R["front_m"], R["length_m"] - R["front_m"]
	tz = gz - Lf * math.sin(e)  # trunnion height
	trun = Vector((0, 0, tz - gz))
	rear_c = trun - u * Lr
	tf = floor + .08 - gz
	h.cyl(G, (0, 0, tf), (0, 0, tf + .05), s["turntable_r"] - .04, "base_plain", 12)
	# tubular A-frame (T27 mount, TM 9-394 fig. 4) up to the trunnions, elevating hand wheel
	half = R["half_w"]
	for a in [-1, 1]:
		top = Vector((a * (half + .05), 0, tz - gz))
		for yy in [-.45, .40]:
			h.rod(G, (a * .42, yy, tf + .05), tuple(top), .032, "base_plain")
	hoop(G, (half + .16, -.30, tz - gz - .30), (1, 0, 0), .14, .014, "steel_dark", 10)
	# the rack: rows x columns of open tubes, side rails, spacer bands (T27 "tube spacer assembly")
	ro, ri, pitch = R["tube_r"], R["bore_r"], R["pitch"]
	rows, cols = R["rows"], R["cols"]
	for i in range(rows):
		for j in range(cols):
			off = Vector(((j - (cols - 1) / 2) * pitch, 0, 0)) + v * ((i - (rows - 1) / 2) * pitch)
			tube_open(G, tuple(rear_c + off), tuple(u), R["length_m"], ro, ri, R["paint"], segs=R["segs"])
	mr = bt.frame((0, 0, 0), (1, 0, 0), tuple(u), tuple(v))
	hh = (rows - 1) / 2 * pitch + ro
	for a_ in R["bands"]:
		c = rear_c + u * a_
		for sgn in [-1, 1]:
			G.box(tuple(mr.inverted() @ (c + v * (sgn * (hh + .02)))), (2 * half + .06, .06, .04), "steel_dark", m=mr)
		for sgn in [-1, 1]:
			G.box(tuple(mr.inverted() @ (c + Vector((sgn * (half + .015), 0, 0)))), (.04, .06, 2 * hh + .08), "steel_dark", m=mr)
	for sgn in [-1, 1]:
		G.box(tuple(mr.inverted() @ (rear_c + u * (R["length_m"] / 2) + Vector((sgn * (half + .03), 0, 0)))), (.04, R["length_m"] - .3, .10), "base_plain", m=mr)
	# wreck: the rack thrown askew across the bed, a few loose tubes
	W = nodes["Wreck"]
	mw = bt.frame((.1, gy - .3, 1.55), (.94, .34, 0), (-.30, .83, .47), (.16, -.44, .88))
	W.box((0, 0, 0), (1.30, 2.1, .30), "steel_dark", m=mw, bevel=.02)
	for k in range(3):
		h.cyl(W, (-.8 + k * .5, -2.6 + k * .2, 1.25), (-.3 + k * .45, -1.0 + k * .1, 1.30 + k * .05), .062, "steel_dark", 8)
