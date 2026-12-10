"""German wave units of ADR 0063 (task wave-models): kubelwagen, sdkfz251_17, sdkfz251_9, maultier_pzw42.

Called by build_units.build through the spec key "module": "wave2_de" as build(B, nodes, s, h): B = Body node,
nodes = Body / TeamMarker / Wreck (+ Turret / Gun when the spec has ring / gun), s = spec, h = the build_units module
(its helpers box, cyl, rod, plate, loft, hood, wheel, wheelguards, lamp, marks, running, halftrack, ...). The marker,
the shared wreck, finalize, Muzzle and export stay in build_units.build. Coordinates: metres, Blender X right, Y forward,
Z up, origin on the ground under the middle of the overall length; Turret / Gun geometry in its own frame (origin at
the spec's ring / gun point). References, designed parts and measurements: design/models/<id>/README.md.
"""
import math
from mathutils import Vector, Matrix


def build(B, nodes, s, h):
	{'kubelwagen': kubelwagen, 'sdkfz251_17': sdkfz251_17, 'sdkfz251_9': sdkfz251_9,
	 'maultier_pzw42': maultier}[s['unit_id']](B, nodes, s, h)


def ring(y, half):
	"""Closed cross-section at station y from a right-half profile [(x, z)] listed bottom -> top (mirrored left)."""
	return [(-x, y, z) for x, z in reversed(half)] + [(x, y, z) for x, z in half]


def cross(n, x, y, z):
	"""Balkenkreuz on a flank (plane normal +-X), as build_units.marks draws it for the German units."""
	from build_tank import frame
	xf = frame((x, y, z), (0, 1, 0), (0, 0, 1), (1, 0, 0));si = 1 if x > 0 else -1
	for col, l, w, off in [('white', .31, .095, 0), ('black', .265, .047, .003)]:
		n.box((0, 0, off * si), (w, l, .004), col, m=xf);n.box((0, 0, (off + .003) * si), (l, w, .004), col, m=xf)


def oriented_box(h, n, c, size, d, p, b=.008):
	"""Box centred at c with its local Y along direction d (local X stays horizontal)."""
	d = Vector(d).normalized();x = Vector((0, 0, 1)).cross(d)
	x = x.normalized() if x.length > 1e-6 else Vector((1, 0, 0));z = d.cross(x)
	n.box((0, 0, 0), size, p, m=h.bt.frame(c, x, d, z), bevel=b)


# ------------------------------------------------------------------------------------------- Kübelwagen Typ 82

def kubelwagen(B, nodes, s, h):
	T, G = nodes['Turret'], nodes['Gun']
	h.running(B, nodes, s)
	# body: bonnet (spare-wheel lid), open cabin tub, sloping engine deck; sections from sheet 71569 (spec _doc)
	h.loft(B, [ring(y, half) for y, half in s['bonnet']], 'base', .014)
	h.loft(B, [ring(y, half) for y, half in s['deck']], 'base', .014)
	y0, y1 = s['tub_y'];floor_z = s['floor_z']
	h.box(B, (0, (y0 + y1) / 2, (.30 + floor_z) / 2), (1.12, y0 - y1, floor_z - .30), 'base', .012)
	h.box(B, (0, (y0 + y1) / 2, floor_z + .012), (1.04, y0 - y1, .024), 'olive_drab_dark', 0)
	for a in [-1, 1]:
		# side wall: thin section lofted nose->tail; vertical lower flank, upper flank leaning in (Typ 82 tub)
		rings = []
		for y in [y0, y1]:
			pts = [(a * x, y, z) for x, z in [(.60, floor_z - .02), (.60, .70), (.56, 1.0), (.52, 1.0), (.56, .70), (.56, floor_z - .02)]]
			rings.append(pts)
		h.loft(B, rings, 'base', .008)
		# pressed horizontal ribs on the flanks (four panels), the Kübelwagen's tell-tale side pattern
		for ya, yb in s['rib_panels']:
			for z in [.40, .50, .60]:
				h.box(B, (a * .604, (ya + yb) / 2, z), (.018, ya - yb, .026), 'base', .005)
		for y, r in zip(s['axles'], [s['r'], s['r']]):
			h.wheelguards(B, s, a * s['xc'], y, r, .24, 'base')
		h.lamp(B, a * .62, 1.48, .90)
		# door hinges (two doors per side)
		for y in [.70, .05]:
			for z in [.52, .82]:h.box(B, (a * .61, y, z), (.03, .06, .05), 'steel_dark', .006)
	# seats: two front buckets either side of the MG post, rear bench; seat backs
	for a in [-1, 1]:
		h.box(B, (a * .29, .30, floor_z + .14), (.40, .42, .14), 'wood_dark', .03)
		h.box(B, (a * .29, .07, floor_z + .40), (.40, .08, .46), 'wood_dark', .025)
	h.box(B, (0, -.33, floor_z + .14), (.98, .40, .14), 'wood_dark', .03)
	h.box(B, (0, -.52, floor_z + .38), (.98, .07, .44), 'wood_dark', .025)
	# steering wheel (left-hand drive), column to the cowl
	m = h.bt.axis_frame((-.29, .60, .88), (0, -.55, .83))
	B.lathe([(.17, 0), (.19, .012), (.19, .03), (.17, .03)], m, 14, 'black', None, None)
	h.rod(B, (-.29, .60, .88), (-.29, .78, .70), .02, 'black')
	# windscreen folded forward flat onto the bonnet (kept low so the MG reads), frame + glass
	hinge = Vector((0, s['bonnet'][0][0] + .01, 1.0));d = Vector((0, .36, -.10)).normalized()
	oriented_box(h, B, hinge + d * .18 + Vector((0, 0, .025)), (1.10, .36, .035), d, 'base_plain', .008)
	oriented_box(h, B, hinge + d * .18 + Vector((0, 0, .046)), (.96, .28, .01), d, 'glass', 0)
	# spare wheel lying on the bonnet lid (tilted with the lid), hub dark
	c = Vector(s['spare']);nrm = Vector((0, .32, .95)).normalized();m = h.bt.axis_frame(c, nrm)
	B.lathe([(.20, -.075), (.31, -.075), (.34, -.04), (.34, .04), (.31, .075), (.20, .075)], m, 18, 'rubber', None, None)
	B.lathe([(.20, -.06), (.20, .05), (.08, .05)], m, 12, 'base_plain', None, 'steel_dark')
	# folded canvas top on the engine deck behind the rear seat (carries the team plate), bow ends, straps
	fy, fz = s['folded_top']
	fl = s['folded_top_len']
	h.box(B, (0, fy, fz - .135), (1.12, fl, .25), 'british_green', .05)
	h.box(B, (0, fy + .02, fz - .01), (1.04, fl - .12, .04), 'british_green', .02)
	for a in [-1, 1]:
		h.rod(B, (a * .58, fy + fl / 2 - .08, fz - .06), (a * .58, fy - fl / 2 + .04, fz - .16), .022, 'steel_dark')
		h.box(B, (a * .34, fy, fz - .06), (.05, fl + .02, .13), 'wood_dark', .01)
	# bumpers, rear engine louvres, tail lights
	h.box(B, (0, s['bonnet'][-1][0] + .01, .44), (1.10, .06, .08), 'steel_dark', .015)
	h.box(B, (0, s['deck'][-1][0] - .01, .44), (1.10, .06, .08), 'steel_dark', .015)
	for j in range(5):h.box(B, (0, -1.66 - j * .035, .80 - j * .045), (.62, .02, .02), 'grille', 0)
	# MG pintle: post from the floor between the front seats (designed fit, spec _doc)
	rx, ry, rz = s['ring']
	h.cyl(B, (rx, ry, floor_z), (rx, ry, floor_z + .06), .07, 'steel_dark', 10)
	h.rod(B, (rx, ry, floor_z + .05), (rx, ry, rz - .01), .032, 'steel_dark')
	# Turret = pintle head (yaw): swivel sleeve and fork
	h.cyl(T, (0, 0, -.10), (0, 0, .05), .045, 'steel_dark', 10)
	for a in [-1, 1]:h.box(T, (a * .06, 0, .09), (.022, .07, .10), 'steel_dark', .005)
	# Gun = MG 34 on the fork: receiver, barrel jacket, muzzle booster, butt, drum magazine (thickened for the read)
	gy = s['gun'][1];L = s['tip'] - gy
	h.box(G, (0, -.04, 0), (.085, .40, .11), 'steel_dark', .012)
	h.cyl(G, (0, .16, .01), (0, L - .12, .01), .040, 'steel_dark', 10)
	h.cyl(G, (0, L - .12, .01), (0, L, .01), .032, 'black', 10)
	h.box(G, (0, -.36, -.025), (.07, .26, .12), 'black', .015)
	h.cyl(G, (-.05, .02, -.03), (-.16, .02, -.03), .07, 'steel_dark', 12)
	h.rod(G, (0, L - .20, -.02), (-.04, L - .55, -.05), .010, 'steel_dark');h.rod(G, (0, L - .20, -.02), (.04, L - .55, -.05), .010, 'steel_dark')
	# wreck extra: the toppled pintle post (the shared wreck has the chassis)
	h.rod(nodes['Wreck'], (0, .2, .55), (.35, .9, .78), .035, 'steel_dark')


# ------------------------------------------------------------------------------- Sd.Kfz. 251/17 Ausf. D (2 cm)

def sdkfz251_17(B, nodes, s, h):
	G = nodes['Gun'];h.running(B, nodes, s);h.halftrack(B, G, s, weapon=False)
	gx, gy, gz = s['gun'];tz = s['trunnion_z'];el = math.radians(s['elevation_deg']);base = s['flak_base_z']
	L = (s['tip'] - gy) / math.cos(el)  # trunnion -> muzzle along the elevated barrel
	# raised pedestal on the bay floor under the traverse centre (sheet 72574 top view: platform arc)
	h.cyl(B, (gx, gy, .95), (gx, gy, base - .05), .15, 'steel_dark', 12)
	h.cyl(B, (gx, gy, base - .06), (gx, gy, base), .30, 'base_plain', 12)
	# raised gun platform deck just under the rim (sheet 72574 top view: the platform arc ~1.2 m across), pale so
	# the mount reads as a light square in the dark bay from above (critic R1 S3)
	h.cyl(B, (gx, gy, s['deck_z'] - .045), (gx, gy, s['deck_z']), s['deck_r'], 'base_plain', 16)
	# Gun (traverses 360 with the mount; origin on the traverse axis at the muzzle height, see spec _doc):
	# level parts = turntable, carriage cheeks, shield, seats; elevated parts = cradle, receiver, magazine, barrel
	zt = tz - gz;z0 = base - gz;p = s['shield_paint']
	h.cyl(G, (0, 0, z0), (0, 0, z0 + .04), .26, p, 12)
	for a in [-1, 1]:h.box(G, (a * .13, -.05, (z0 + .04 + zt + .04) / 2), (.05, .34, zt - z0), p, .01)
	for a in [-1, 1]:h.box(G, (a * .30, -.30, z0 + .17), (.20, .28, .05), 'wood_dark', 0)  # gunner seat / foot rests
	E = Matrix.Translation((0, 0, zt)) @ Matrix.Rotation(el, 4, 'X')
	G.box((0, .02, 0), (.13, .62, .14), 'steel_dark', m=E, bevel=.014)
	G.box((-.12, .12, .02), (.11, .09, .20), 'steel_dark', m=E, bevel=.01)  # 20-round magazine (left)
	G.box((.12, -.05, .08), (.05, .14, .10), 'steel_dark', m=E, bevel=.008)  # sight
	# 2 cm barrel: real radius ~0.02, thickened past the pz2 20 mm read (0.052, flash hider 0.074), dark, with a
	# bare-metal flash-hider tip (0.15 m) that catches the light at the game camera
	m = E @ h.bt.axis_frame((0, .30, 0), (0, 1, 0));Lr = L - .30
	G.lathe([(.078, 0), (.078, .22), (.056, .26), (.052, Lr - .26), (.074, Lr - .24), (.074, Lr - .15), (.074, Lr), (.046, Lr), (.046, Lr - .03)], m, 12, ['steel_dark'] * 5 + ['metal_worn', 'metal_worn', 'black'], 'steel_dark', 'black')
	# box shield (sheet 72574 side + front: sloped front plate, side plates back to the seat, open top and rear),
	# enlarged for the far read (spec _doc_shield) and Dunkelgelb so it shows as a pale square over the dark bay
	fy, ry, top, bot = s['shield_y_front'] - gy, s['shield_y_rear'] - gy, s['shield_top'] - gz, s['shield_bottom'] - gz
	wb, wt = s['shield_w']
	th = s['shield_t']  # plate thickness, thickened so the pale top edges outline the shield from above
	h.plate(G, [(-wb / 2, fy, bot), (wb / 2, fy, bot), (wt / 2, fy - .12, top), (-wt / 2, fy - .12, top)], (0, -th, 0), p, .006)
	for a in [-1, 1]:
		x = a * wb / 2;xt = a * wt / 2
		h.plate(G, [(x, fy - th, bot), (x, ry, bot), (xt, ry, top), (xt, fy - .12 - th, top)], (-a * th, 0, 0), p, .006)
	# wreck extra: the bent 2 cm barrel over the burnt bay
	h.rod(nodes['Wreck'], (.05, -.4, 1.30), (.5, 1.0, 1.05), .045, 'steel_dark')


# ---------------------------------------------------------------------- Sd.Kfz. 251/9 Ausf. D "Stummel" (late)

def sdkfz251_9(B, nodes, s, h):
	G = nodes['Gun'];h.running(B, nodes, s);h.halftrack(B, G, s, weapon=False)
	gx, gy, gz = s['gun'];L = s['tip'] - gy
	# late "Aufbau": a closed, roofed box over the front of the fighting compartment (Munster / US photos, sheet
	# 69992): front plate, full-height cheeks, roof, sloped rear plate; the gun box sits in a cut-out of the right
	# half (clear over +-45 deg), a vision flap in the left front plate
	yf, rim, top = s['aufbau_y'][0], s['aufbau_rim'], s['aufbau_top'];yb, yr = s['aufbau_roof_back'], s['aufbau_y'][1]
	xo, xt = s['aufbau_x'];notch = s['notch_x'];cut = s['roof_cut']  # cut: [x_left_edge, y_back] of the gun opening
	h.plate(B, [(-xo, yf, rim), (notch, yf, rim), (notch, yf - .10, top), (-xt, yf - .10, top)], (0, -.03, 0), 'base', .008)
	h.plate(B, [(notch, yf, rim), (xo, yf, rim), (xo, yf - .02, s['notch_top']), (notch, yf - .02, s['notch_top'])], (0, -.03, 0), 'base', .006)
	for a in [-1, 1]:
		h.plate(B, [(a * xo, yf, rim), (a * xo, yr, rim), (a * xt, yb, top), (a * xt, yf - .10, top)], (-a * .03, 0, 0), 'base', .008)
	# sloped rear plate (crew side of the mount) and the roof: left half to the front plate, right half behind the gun
	h.plate(B, [(-xo + .03, yr, rim), (xo - .03, yr, rim), (xt - .03, yb, top), (-xt + .03, yb, top)], (0, .03, 0), 'base', .008)
	rp = s['roof_paint']
	h.box(B, ((-xt + cut[0]) / 2, (yf - .10 + yb) / 2, top + .012), (xt + cut[0] - .03, yf - .10 - yb, .03), rp, .008)
	h.box(B, ((cut[0] + xt) / 2, (cut[1] + yb) / 2, top + .012), (xt - cut[0] - .03, cut[1] - yb, .03), rp, .008)
	h.box(B, (-.40, yf + .004, top - .11), (.30, .05, .09), 'base_plain', .01)
	h.box(B, (-.40, yf + .01, top - .14), (.22, .03, .025), 'black', 0)
	# Gun (arc 90): box mantlet after photo_stummel (light value), recoil sleeve, short fat L/24 tube, dark
	bw, bl, bh = s['gun_box'];bz0 = s['gun_box_z']
	h.box(G, (0, 0, bz0 + bh / 2), (bw, bl, bh), s['mantlet_paint'], .03)
	h.box(G, (0, bl / 2 + .02, 0), (.26, .05, .24), s['mantlet_paint'], .02)
	y0 = bl / 2 + .04;m = h.bt.axis_frame((0, y0, 0), (0, 1, 0));Lr = L - y0
	G.lathe([(.125, 0), (.125, .18), (.088, .21), (.082, Lr - .08), (.094, Lr - .06), (.094, Lr), (.060, Lr), (.060, Lr - .04)], m, 16, ['steel_dark'] * 6 + ['black'], 'steel_dark', 'black')
	h.box(G, (-bw / 2 + .06, -bl / 2 + .10, bz0 + bh + .03), (.06, .16, .06), 'steel_dark', .008)  # sight hood
	# wreck extra: the stub gun box knocked askew on the bay front
	nodes['Wreck'].box((.25, .45, 1.25), (.34, .44, .26), 'steel_dark', m=Matrix.Rotation(.35, 4, 'Y'), bevel=.02)


# ------------------------------------------------------- 15 cm Panzerwerfer 42 auf Sf. (Sd.Kfz. 4/1 "Maultier")

def maultier(B, nodes, s, h):
	G = nodes['Gun'];h.running(B, nodes, s)
	# armoured bonnet, driver's cab, rear body: angular plates (sheet 79981, Kubinka / Saumur photos)
	for part in ['bonnet', 'cab', 'body']:
		h.loft(B, [ring(y, half) for y, half in s[part]], 'base', .016)
	# louvred radiator plate on the bonnet nose, two hinged bonnet lids, two cab vision flaps
	ny = s['bonnet'][0][0]
	h.box(B, (0, ny + .012, 1.06), (.58, .03, .66), 'grille', .01)
	for j in range(6):h.box(B, (-.24 + j * .096, ny + .022, 1.06), (.035, .024, .62), 'base_plain', .004)
	for a in [-1, 1]:
		h.plate(B, [(a * .08, 2.62, 1.595), (a * .44, 2.62, 1.595), (a * .52, 1.70, 1.71), (a * .08, 1.70, 1.71)], (0, 0, .015), 'base_plain', .006)
		h.box(B, (a * .30, 1.235, 1.89), (.42, .10, .15), 'base_plain', .012)
		h.box(B, (a * .30, 1.262, 1.88), (.30, .02, .035), 'black', 0)
		h.lamp(B, a * .68, 2.80, 1.32)
		# side stowage bins on the rear body flanks, clasps
		for y in [.40, -.70, -1.80]:
			h.box(B, (a * 1.07, y, 1.20), (.06, .78, .30), 'base', .012)
			h.box(B, (a * 1.103, y, 1.25), (.012, .07, .09), 'steel_dark', 0)
		cross(B, a * 1.103, -.70, 1.20)
		# front tow hooks, rear tow eyes
		h.box(B, (a * .32, ny + .01, .62), (.07, .06, .07), 'steel_dark', .01)
	h.box(B, (0, ny + .01, .60), (1.0, .05, .10), 'steel_dark', .012)
	h.box(B, (0, -2.92, .78), (.22, .14, .14), 'steel_dark', .02)
	# rear door on the sloped rear plate, roof hatches (front of the launcher ring)
	h.plate(B, [(-.38, -2.30, 1.625), (.38, -2.30, 1.625), (.38, -2.70, 1.115), (-.38, -2.70, 1.115)], (0, -.012, .012), 'base_plain', .006)
	for x in [-.42, .42]:h.box(B, (x, -.50, 1.715), (.80, .90, .03), 'base_plain', .008)
	# chassis rails and the track-unit frame under the body
	for a in [-1, 1]:h.box(B, (a * .45, -.2, .58), (.12, 5.0, .16), 'steel_dark', .01)
	# launcher traverse ring on the roof (designed height; the mount after sheet 79981 top view)
	px, py, _ = s['pivot']
	roof = s['body'][1][1][-1][1]
	h.cyl(B, (px, py, roof - .01), (px, py, roof + .05), .60, 'steel_dark', 24)
	# Gun: pedestal, cradle arms, 2 x 5 tube bundle elevated (rest pose), three band frames, open mouths
	gx, gy, gz = s['gun'];tz = s['trunnion_z'];el = math.radians(s['elevation_deg'])
	d = Vector((0, math.cos(el), math.sin(el)));u = Vector((0, -math.sin(el), math.cos(el)))
	T = Vector((px - gx, py - gy, tz - gz))
	h.cyl(G, (T.x, T.y, roof + .05 - gz), (T.x, T.y, T.z - .02), .13, 'steel_dark', 12)
	h.cyl(G, (T.x, T.y, roof + .05 - gz), (T.x, T.y, roof + .11 - gz), .42, 'steel_dark', 18)
	z_lo, z_hi = roof + .11 - gz, T.z + .06
	for a in [-1, 1]:h.box(G, (a * .30, T.y, (z_lo + z_hi) / 2), (.06, .30, z_hi - z_lo), 'steel_dark', .01)
	h.cyl(G, (-.36, T.y, T.z), (.36, T.y, T.z), .06, 'steel_dark', 10)
	C = T + u * s['bundle_offset']
	s0, s1 = s['bundle_s'];r = s['tube_r']
	for row in [-1, 1]:
		for k in range(5):
			c0 = C + Vector((-.36 + k * .18, 0, 0)) + u * (row * r * 1.02) + d * s0;c1 = c0 + d * (s1 - s0)
			m = h.bt.axis_frame(c0, d)
			G.lathe([(r, 0), (r, s1 - s0), (r * .80, s1 - s0), (r * .80, s1 - s0 - .05)], m, 10, [s['tube_paint'], 'steel_dark', 'black'], 'steel_dark', 'black')
	for t in s['bands']:
		c = C + d * t
		for row in [-1, 1]:oriented_box(h, G, c + u * row * (2.02 * r + .012), (.96, .06, .025), d, 'steel_dark', 0)
		for a in [-1, 1]:oriented_box(h, G, c + Vector((a * .465, 0, 0)), (.025, .06, 4.1 * r + .02), d, 'steel_dark', 0)
	# wreck extra: the launcher toppled beside the burnt body
	W = nodes['Wreck'];m = Matrix.Translation((-.9, -1.6, .55)) @ Matrix.Rotation(-.5, 4, 'Y') @ Matrix.Rotation(.25, 4, 'Z')
	for k in range(5):
		for row in [-1, 1]:
			a = m @ Vector((-.36 + k * .18, -.6, row * .09));b = m @ Vector((-.36 + k * .18, .6, row * .09))
			W.cyl(a, b, .085, 8, 'steel_dark')
