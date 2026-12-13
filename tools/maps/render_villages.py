#!/usr/bin/env python3
"""Plan renders of the lanes_03 villages / open centre rework (Pillow, own work; task island-villages 2026-12-13).

    python3 tools/maps/render_villages.py [--old git:origin/main:data/maps/lanes_03.json] [--new data/maps/lanes_03.json] [--out DIR]
        [--only 10,11,12,13,14] [--window x0,z0,x1,z1 --scale 6 --png file]   # a free window (design aid)

Writes 10_plan_compare.png, 11_plan_proposed.png, 12_village_north_closeup.png, 13_village_south_closeup.png and
14_centre_closeup_compare.png (each at most 3440 x 1440 px). Needs `lanes_03_metrics.py` numbers for the strip and the numbers
JSON beside the map (`design/proposals/maps/numbers_lanes_03.json`).
"""

import argparse
import json
import math
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import render_map as rm  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
SS = 2
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf"
INK = (40, 46, 38)
FOREST = ((120, 150, 100), (70, 100, 60))
RUIN_COL = ((150, 140, 128), (70, 64, 58))
GOLD = (214, 163, 28)


def load_map(spec):
	if spec.startswith("git:"):
		ref, _, path = spec[4:].partition(":")
		txt = subprocess.run(["git", "show", "%s:%s" % (ref, path)], cwd=str(REPO), capture_output=True, text=True, check=True).stdout
		return json.loads(txt)
	return json.loads(Path(spec).read_text())


def fnt(size, bold=False):
	return ImageFont.truetype(FONT % ("-Bold" if bold else ""), int(size * SS))


def box_poly(c, size, h):
	return rm.box_poly(c, size, h)


class Canvas:
	"""A window (x0, z0, x1, z1) of the map at `scale` px/m, supersampled."""

	def __init__(self, win, scale, margin=(0, 0, 0, 0)):
		self.win, self.sc = win, scale
		self.w = int((win[2] - win[0]) * scale)
		self.h = int((win[3] - win[1]) * scale)
		self.ml, self.mt, self.mr, self.mb = margin
		self.im = Image.new("RGBA", ((self.w + self.ml + self.mr) * SS, (self.h + self.mt + self.mb) * SS), (236, 238, 224, 255))
		self.d = ImageDraw.Draw(self.im)

	def P(self, x, z):
		return ((self.ml + (x - self.win[0]) * self.sc) * SS, (self.mt + (z - self.win[1]) * self.sc) * SS)

	def poly(self, pts, fill=None, outline=None, width=1):
		q = [self.P(*p) for p in pts]
		if fill:
			self.d.polygon(q, fill=fill)
		if outline:
			self.d.line(q + [q[0]], fill=outline, width=int(width * SS), joint="curve")

	def line(self, pts, fill, width=1.0, dash=None):
		q = [self.P(*p) for p in pts]
		if not dash:
			self.d.line(q, fill=fill, width=int(width * SS), joint="curve")
			return
		for a, b in zip(q, q[1:]):
			ln = math.hypot(b[0] - a[0], b[1] - a[1])
			n = int(ln / (dash * SS))
			for k in range(0, n, 2):
				t0, t1 = k / max(1, n), min(1.0, (k + 1) / max(1, n))
				self.d.line([(a[0] + (b[0] - a[0]) * t0, a[1] + (b[1] - a[1]) * t0), (a[0] + (b[0] - a[0]) * t1, a[1] + (b[1] - a[1]) * t1)], fill=fill, width=int(width * SS))

	def circle(self, x, z, r_m, fill=None, outline=None, width=1):
		cx, cy = self.P(x, z)
		r = r_m * self.sc * SS
		self.d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=fill, outline=outline, width=int(width * SS))

	def text(self, x, z, s, size=10, fill=INK, bold=False, anchor="mm", plate=True, px=False):
		pos = (x * SS, z * SS) if px else self.P(x, z)
		f = fnt(size, bold)
		if plate:
			bb = self.d.textbbox(pos, s, font=f, anchor=anchor)
			pad = 2 * SS
			self.d.rounded_rectangle((bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad), radius=3 * SS, fill=(246, 245, 232, 225))
		self.d.text(pos, s, font=f, fill=fill, anchor=anchor)

	def grid(self, step=10.0, major=50.0):
		x = math.ceil(self.win[0] / step) * step
		while x <= self.win[2]:
			col = (150, 160, 130, 255) if abs(x % major) < 1e-6 else (200, 208, 180, 255)
			self.d.line([self.P(x, self.win[1]), self.P(x, self.win[3])], fill=col, width=SS)
			x += step
		z = math.ceil(self.win[1] / step) * step
		while z <= self.win[3]:
			col = (150, 160, 130, 255) if abs(z % major) < 1e-6 else (200, 208, 180, 255)
			self.d.line([self.P(self.win[0], z), self.P(self.win[2], z)], fill=col, width=SS)
			z += step

	def finish(self, path):
		out = self.im.convert("RGB").resize((self.w + self.ml + self.mr, self.h + self.mt + self.mb), Image.LANCZOS)
		Path(path).parent.mkdir(parents=True, exist_ok=True)
		out.save(path)
		return out


def draw_map(cv, m, opts=None):
	"""Ground, lanes, obstacles of the map in the window. opts: broken (draw the broken state), mark (highlight breakables)."""
	opts = opts or {}
	win = cv.win

	def visible(pts, pad=20):
		xs = [p[0] for p in pts]
		zs = [p[1] for p in pts]
		return max(xs) >= win[0] - pad and min(xs) <= win[2] + pad and max(zs) >= win[1] - pad and min(zs) <= win[3] + pad

	cv.d.rectangle((cv.P(win[0], win[1]), cv.P(win[2], win[3])), fill=rm.GRASS + (255,))
	for g in m.get("ground", []):
		if g["look"] in ("ford", "bridge"):
			continue
		pts = rm.poly_of(g)
		if visible(pts):
			cv.poly(pts, rm.GROUND_COL.get(g["look"], (210, 210, 180)) + (255,))
	for ln in m["lanes"]:
		pts = [tuple(p) for p in ln["points"]]
		for outline in (True, False):
			w = (ln["width_m"] + (1.6 if outline else 0)) * cv.sc
			col = (150, 136, 98, 255) if outline else (203, 192, 150, 255)
			cv.line(pts, col, width=w)
	cv.grid(10.0 if cv.sc >= 3 else 50.0)
	for o in m["obstacles"]:
		look = o.get("look", "")
		pts = rm.poly_of(o)
		if not visible(pts):
			continue
		if look == "forest" or (look == "tree" and o["kind"] == "poly"):
			cv.poly(pts, FOREST[0] + (255,), FOREST[1] + (255,), 1)
			continue
		fill, line = rm.LOOK_COL.get(look, rm.DEFAULT_OBS)
		if look == "tree":
			cv.circle(o["center"][0], o["center"][1], 1.6 if cv.sc >= 3 else 2.4, fill + (255,), line + (255,), 1)
			continue
		cv.poly(pts, fill + (255,), line + (255,), 1.5 if look in ("bunker", "pillbox") else 1)


# --------------------------------------------------------------------------------------------------------------
# overlays
# --------------------------------------------------------------------------------------------------------------
TREE_B = ((150, 208, 120), (40, 110, 40))  # breakable lone tree
WALL_B = ((176, 176, 176), (60, 60, 60))
ENT_LANE, ENT_TRACK = (230, 120, 30), (120, 60, 170)
STREET = (30, 80, 200)


def draw_breakables(cv, m, numbered=None, hatch=True):
	"""Lone trees (light, ringed), wall spans (grey, optionally numbered), houses with their remnant (dark) and the strip that opens when it breaks."""
	import lanes_03_villages as VL
	for o in m["obstacles"]:
		br = o.get("breakable")
		if not br:
			continue
		if br["kind"] == "tree":
			x, z = o["center"]
			if cv.win[0] - 3 <= x <= cv.win[2] + 3 and cv.win[1] - 3 <= z <= cv.win[3] + 3:
				cv.circle(x, z, 1.7 if cv.sc >= 3 else 2.6, TREE_B[0] + (255,), TREE_B[1] + (255,), 1.2)
		elif br["kind"] == "wall":
			pts = box_poly(o["center"], o["size"], o.get("heading_deg", 0.0))
			cv.poly(pts, WALL_B[0] + (255,), (20, 20, 20, 255), 1.4)
		elif br["kind"] == "house":
			x, z = o["center"]
			if not (cv.win[0] - 15 <= x <= cv.win[2] + 15 and cv.win[1] - 15 <= z <= cv.win[3] + 15):
				continue
			for r in br["remnant"]:
				cv.poly(box_poly(r["center"], r["size"], r["heading_deg"]), (92, 84, 76, 255), (20, 14, 8, 255), 1.6)
			strip, ends = VL.strip_of(o)
			if cv.sc >= 5:
				cv.line(strip + [strip[0]], STREET + (255,), 1.6, dash=5)
				for e in ends:
					cv.line(e + [e[0]], STREET + (200,), 1.0, dash=4)


def draw_ruins(cv, m, ids=None):
	for o in m["obstacles"]:
		if o.get("look") == "ruin" and o["kind"] == "box":
			cv.poly(box_poly(o["center"], o["size"], o.get("heading_deg", 0.0)), (122, 112, 104, 255), (30, 24, 20, 255), 1.6)


def arrow(cv, p, direction, col, size=3.0):
	"""Triangle at map point p pointing along the unit vector `direction`."""
	tip = (p[0] + direction[0] * size, p[1] + direction[1] * size)
	n = (-direction[1], direction[0])
	a = (p[0] - direction[0] * size * 0.5 + n[0] * size * 0.7, p[1] - direction[1] * size * 0.5 + n[1] * size * 0.7)
	b = (p[0] - direction[0] * size * 0.5 - n[0] * size * 0.7, p[1] - direction[1] * size * 0.5 - n[1] * size * 0.7)
	cv.poly([tip, a, b], col + (255,), (255, 255, 255, 255), 1.2)


def draw_village_marks(cv, side, labels=True, wall_numbers=False):
	"""Entrances (lane side orange, track side purple), main street (blue dashed), wall numbers from the plan sidecar entry `side` (one village)."""
	for k, pts in side["routes"].items():
		cv.line([tuple(p) for p in pts], STREET + (255,), 2.0, dash=6)
	ctr = side["entrances"]["centre"]
	for kind, col in (("lane", ENT_LANE), ("track", ENT_TRACK)):
		for i, p in enumerate(side["entrances"][kind]):
			d = (ctr[0] - p[0], ctr[1] - p[1])
			ln = math.hypot(*d) or 1.0
			arrow(cv, p, (d[0] / ln, d[1] / ln), col, 3.4 if cv.sc >= 5 else 5.0)
			if labels:
				cv.text(p[0], p[1] + (3.0 if kind == "lane" else -4.0), "%s%d" % ("L" if kind == "lane" else "T", i + 1), size=10, fill=col, bold=True)
	if wall_numbers:
		for i, w in enumerate(side["walls"]):
			cv.text(w["center"][0], w["center"][1], str(i + 1), size=9, bold=True, plate=False, fill=(20, 20, 20))


def header(cv, title, sub):
	cv.d.text((cv.ml * SS, 10 * SS), title, font=fnt(22, True), fill=INK)
	cv.d.text((cv.ml * SS, 42 * SS), sub, font=fnt(13), fill=(90, 100, 80))


def panel_text(cv, x, y, lines, size=12, lead=18, colw=None):
	"""Lines of (text, style) at pixel x, y; style: None / 'b' bold / 'h' heading / (r, g, b) colour."""
	for s_, st in lines:
		col, bold = INK, False
		if st == "b":
			bold = True
		elif st == "h":
			bold, col = True, (40, 90, 40)
		elif isinstance(st, tuple):
			col = st
		cv.d.text((x * SS, y * SS), s_, font=fnt(size + (2 if st == "h" else 0), bold), fill=col)
		y += lead + (4 if st == "h" else 0)
	return y


def legend_item(cv, x, y, kind, label, size=12):
	cx, cy = x * SS, y * SS
	d = cv.d
	if kind == "tree_b":
		d.ellipse((cx, cy - 6 * SS, cx + 12 * SS, cy + 6 * SS), fill=TREE_B[0] + (255,), outline=TREE_B[1] + (255,), width=SS)
	elif kind == "forest":
		d.rectangle((cx, cy - 6 * SS, cx + 14 * SS, cy + 6 * SS), fill=FOREST[0] + (255,), outline=FOREST[1] + (255,))
	elif kind == "wall_b":
		d.rectangle((cx, cy - 3 * SS, cx + 18 * SS, cy + 3 * SS), fill=WALL_B[0] + (255,), outline=(20, 20, 20, 255))
	elif kind == "house":
		d.rectangle((cx, cy - 6 * SS, cx + 14 * SS, cy + 6 * SS), fill=rm.LOOK_COL["house"][0] + (255,), outline=rm.LOOK_COL["house"][1] + (255,))
	elif kind == "barn":
		d.rectangle((cx, cy - 6 * SS, cx + 14 * SS, cy + 6 * SS), fill=rm.LOOK_COL["barn"][0] + (255,), outline=rm.LOOK_COL["barn"][1] + (255,))
	elif kind == "remnant":
		d.rectangle((cx, cy - 6 * SS, cx + 14 * SS, cy + 6 * SS), fill=(168, 146, 126, 255), outline=(86, 70, 56, 255))
		d.rectangle((cx + 7 * SS, cy - 6 * SS, cx + 14 * SS, cy + 6 * SS), fill=(92, 84, 76, 255), outline=(20, 14, 8, 255))
	elif kind == "ruin":
		d.rectangle((cx, cy - 6 * SS, cx + 14 * SS, cy + 6 * SS), fill=(122, 112, 104, 255), outline=(30, 24, 20, 255))
	elif kind == "cliff":
		d.rectangle((cx, cy - 6 * SS, cx + 14 * SS, cy + 6 * SS), fill=rm.LOOK_COL["rock"][0] + (255,), outline=rm.LOOK_COL["rock"][1] + (255,))
	elif kind == "strip":
		d.rectangle((cx, cy - 5 * SS, cx + 16 * SS, cy + 5 * SS), outline=STREET + (255,), width=SS)
	elif kind == "street":
		d.line((cx, cy, cx + 18 * SS, cy), fill=STREET + (255,), width=2 * SS)
	elif kind in ("lane_ent", "track_ent"):
		col = ENT_LANE if kind == "lane_ent" else ENT_TRACK
		d.polygon([(cx + 14 * SS, cy), (cx, cy - 6 * SS), (cx, cy + 6 * SS)], fill=col + (255,))
	elif kind == "road":
		d.rectangle((cx, cy - 4 * SS, cx + 18 * SS, cy + 4 * SS), fill=(203, 192, 150, 255), outline=(150, 136, 98, 255))
	d.text(((x + 24) * SS, y * SS), label, font=fnt(size), fill=INK, anchor="lm")


def metrics_for(m, cache):
	"""Numbers of lanes_03_metrics.measure for a map dict (cached as JSON in `cache`)."""
	import lanes_03_metrics as MET
	if cache and Path(cache).exists():
		return json.loads(Path(cache).read_text())
	res = MET.measure(m)
	if cache:
		Path(cache).write_text(json.dumps(res))
	return res


def stats_lines(old, new, mo, mn):
	"""Rows (label, old, new) of the numbers strip."""
	def sh(v):
		return "%.0f %%" % (100.0 * v)
	n_out = lambda m: sum(1 for o in m["obstacles"] if o["id"].startswith(("rock_street", "rock_auth")))
	n_isl = lambda m: sum(1 for o in m["obstacles"] if o["id"].startswith("isl_") and "_b" not in o["id"][4:])
	key = "turn_3.96"
	rows = [
		("Inner area a Tiger can turn in (disc 3.96 m)", sh(mo["free_share_" + key]), sh(mn["free_share_" + key])),
		("  of it reachable from the lanes", sh(mo["reach_share_" + key]), sh(mn["reach_share_" + key])),
		("Centre |x| < 110: hull fits (3.96 m)", sh(mo["centre_free_share_" + key]), sh(mn["centre_free_share_" + key])),
		("Passages 3-10 m between obstacles (inner)", str(mo["passages_lt10"]), str(mn["passages_lt10"])),
		("Slits 0.3-3 m (traps)", str(mo["slits_0.3_3"]), str(mn["slits_0.3_3"])),
		("Sharp corners < 89 deg (wedge tips)", str(mo["sharp_tips"]), str(mn["sharp_tips"])),
		("Converging obstacle pairs (V wedges)", str(mo["converging_pairs"]), str(mn["converging_pairs"])),
		("Rock outcrops (sight breakers) in the map", str(n_out(old)), str(n_out(new))),
	]
	return rows


# --------------------------------------------------------------------------------------------------------------
# the five renders
# --------------------------------------------------------------------------------------------------------------
def load_side(path):
	return json.loads(Path(path).read_text())


def render_proposed(new, side, out, nums, mn):
	sc = 2.6
	win = (-450, -230, 450, 230)
	cv = Canvas(win, sc, margin=(40, 80, 1060, 70))
	draw_map(cv, new)
	draw_ruins(cv, new)
	draw_breakables(cv, new)
	for tag, v in side["villages"].items():
		draw_village_marks(cv, v, labels=False)
	# plan routes of the island streets (blue, thin)
	for r in side["routes"]:
		if r["kind"] in ("inner", "crossing"):
			cv.line([tuple(p) for p in r["pts"]], (60, 90, 200, 170), 1.6, dash=7)
	cv.d.rectangle((cv.P(*win[:2]), cv.P(*win[2:])), outline=(90, 100, 80, 255), width=2 * SS)
	for tag, name in (("n", "North village"), ("s", "South village")):
		ent = side["villages"][tag]["entrances"]["centre"]
		cv.text(ent[0], ent[1] + (-48 if tag == "n" else 48), "%s: %s" % (name, side["villages"][tag]["name"]), size=12, bold=True, fill=(110, 60, 20))
	header(cv, "lanes_03 proposed: open centre + two villages + destructible scenery", "900 x 460 m, 2.6 px/m; prototype for David's review (branch task/island-villages, not merged)")
	x0 = cv.ml + cv.w + 24
	y = 90
	y = panel_text(cv, x0, y, [("Legend", "h")], 13)
	items = [("tree_b", "lone tree: breaks on tank contact (breakable tree)"), ("forest", "forest block: solid, never breakable"),
		("cliff", "cliff island / rock outcrop: solid"), ("house", "house (breakable: becomes its remnant)"), ("barn", "barn (breakable)"),
		("remnant", "house with its ruin remnant (dark half, 3 m high)"), ("ruin", "ruin piece (indestructible)"), ("wall_b", "wall span, 6.5-8 m (breakable, own opening)"),
		("strip", "drive strip that opens when the house breaks"), ("street", "village main street / island street route"),
		("lane_ent", "village entrance from the lane side"), ("track_ent", "village entrance from the flank-track side"), ("road", "wave lane / road")]
	for kind, label in items:
		legend_item(cv, x0, y + 6, kind, label, 12)
		y += 22
	y += 10
	y = panel_text(cv, x0, y, [("Counts (proposed map)", "h")], 13)
	br = nums["v2"]["breakable"]
	vil = side["villages"]
	lines = [
		("lone trees (all breakable): %d" % br["trees"], None),
		("wall spans (breakable): %d" % br["walls"], None),
		("breakable houses: %d, barns: %d (farm houses left solid: %d)" % (br["houses"], br["barns"], br["farm_houses_solid"]), None),
		("North village: %d houses / barn, %d wall spans, %d ruins, %d trees" % (len(vil["n"]["houses"]), len(vil["n"]["walls"]), len(vil["n"]["ruins"]), len(vil["n"]["trees"])), None),
		("South village: %d houses / barn, %d wall spans, %d ruins, %d trees" % (len(vil["s"]["houses"]), len(vil["s"]["walls"]), len(vil["s"]["ruins"]), len(vil["s"]["trees"])), None),
		("island streets: widest route 2 x clearance ~ 20+ m", None),
	]
	y = panel_text(cv, x0, y, lines, 12, 17)
	y += 10
	y = panel_text(cv, x0, y, [("Fairness (west / east, 10 % rule)", "h")], 13)
	fa = nums["fairness"]
	for k in ("spawn_to_own_depots_m", "crossing_best_s", "crossing_mean_s", "cover_near_depots"):
		if k in fa:
			y = panel_text(cv, x0, y, [("%s: %s / %s" % (k, fa[k]["west"], fa[k]["east"]), None)], 12, 17)
	cv.finish(out)


def render_compare(old, new, side, nums, mo, mn, out):
	sc = 1.85
	win = (-450, -230, 450, 230)
	gap = 30
	pw = int(900 * sc)
	W = pw * 2 + gap + 60
	cvs = []
	for k, (m, name) in enumerate(((old, "today (origin/main)"), (new, "proposed (island-villages)"))):
		cv = Canvas(win, sc, margin=(30 + k * (pw + gap), 90, 0, 0))
		cvs.append(cv)
	# one image: paint both maps on one big canvas
	big = Canvas((0, 0, 1, 1), 1.0)
	big.im = Image.new("RGBA", (W * SS, 1340 * SS), (236, 238, 224, 255))
	big.d = ImageDraw.Draw(big.im)
	for k, (m, name) in enumerate(((old, "today (origin/main)"), (new, "proposed (island-villages)"))):
		cv = Canvas(win, sc, margin=(0, 0, 0, 0))
		draw_map(cv, m)
		draw_ruins(cv, m)
		if k == 1:
			draw_breakables(cv, m)
			for tag, v in side["villages"].items():
				draw_village_marks(cv, v, labels=False)
		cv.d.rectangle((cv.P(*win[:2]), cv.P(*win[2:])), outline=(90, 100, 80, 255), width=2 * SS)
		if k == 0:
			# callouts of what goes away
			def call(x, z, tx, tz, text):
				cv.line([(x, z), (tx, tz)], (200, 40, 30, 255), 2.0)
				cv.text(tx, tz, text, size=12, bold=True, fill=(170, 30, 20))
			call(-175, -12, -250, -105, "thin rock fingers / wedges")
			call(215, 25, 270, 95, "outcrop clutter")
			call(0, -118, 0, -188, "empty ground above the lane")
			call(0, 118, 0, 188, "empty ground below the lane")
			call(-60, 45, -10, 88, "wedge pinch points")
		else:
			def call2(x, z, tx, tz, text):
				cv.line([(x, z), (tx, tz)], (30, 110, 40, 255), 2.0)
				cv.text(tx, tz, text, size=12, bold=True, fill=(20, 90, 30))
			call2(0, 0, -20, 90, "centre opened: fewer, bigger, round islands")
			call2(0, -134, 130, -190, "north village")
			call2(0, 134, -130, 190, "south village")
			call2(200, 0, 250, 90, "wide round routes")
		img = cv.im.convert("RGB").resize((cv.w, cv.h), Image.LANCZOS)
		big.im.paste(img.convert("RGBA").resize((cv.w * SS, cv.h * SS)), (int((30 + k * (pw + gap)) * SS), 100 * SS))
		big.d.text(((30 + k * (pw + gap)) * SS, 64 * SS), name, font=fnt(20, True), fill=INK)
	big.d.text((30 * SS, 14 * SS), "lanes_03: today vs proposed (same scale, 1.85 px/m)", font=fnt(24, True), fill=INK)
	# numbers strip
	y = 100 + int(460 * sc) + 20
	rows = stats_lines(old, new, mo, mn)
	big.d.text((30 * SS, y * SS), "Traversability numbers (largest hull: Tiger I 3.7 x 6.32 m, turning disc 3.96 m; Churchill is longest, 7.44 m)", font=fnt(15, True), fill=(40, 90, 40))
	y += 28
	big.d.text((30 * SS, y * SS), "", font=fnt(12))
	colx = [30, 560, 700, 840]
	big.d.text((colx[1] * SS, y * SS), "today", font=fnt(13, True), fill=(170, 30, 20))
	big.d.text((colx[2] * SS, y * SS), "proposed", font=fnt(13, True), fill=(20, 90, 30))
	y += 20
	for lab, a, b in rows:
		big.d.text((colx[0] * SS, y * SS), lab, font=fnt(12), fill=INK)
		big.d.text((colx[1] * SS, y * SS), a, font=fnt(12), fill=INK)
		big.d.text((colx[2] * SS, y * SS), b, font=fnt(12, True), fill=INK)
		y += 17
	# bottleneck table on the right
	x2 = 1000
	y2 = 100 + int(460 * sc) + 48
	big.d.text((x2 * SS, (y2 - 20) * SS), "Widest route between two places (passage width m)", font=fnt(13, True), fill=(40, 90, 40))
	big.d.text(((x2 + 520) * SS, (y2 - 20) * SS), "today", font=fnt(13, True), fill=(170, 30, 20))
	big.d.text(((x2 + 600) * SS, (y2 - 20) * SS), "proposed", font=fnt(13, True), fill=(20, 90, 30))
	for k_, v in mo["bottleneck_m"].items():
		big.d.text((x2 * SS, y2 * SS), k_.replace("_", " "), font=fnt(12), fill=INK)
		big.d.text(((x2 + 520) * SS, y2 * SS), "%.1f" % v, font=fnt(12), fill=INK)
		big.d.text(((x2 + 600) * SS, y2 * SS), "%.1f" % mn["bottleneck_m"][k_], font=fnt(12, True), fill=INK)
		y2 += 17
	out_im = big.im.convert("RGB").resize((W, 1340), Image.LANCZOS)
	Path(out).parent.mkdir(parents=True, exist_ok=True)
	out_im.save(out)


def render_village(new, side, tag, out, nums):
	v = side["villages"][tag]
	cx, cz = v["entrances"]["centre"]
	sc = 10.0
	win = (cx - 88, cz - 52, cx + 88, cz + 52) if tag == "n" else (cx - 88, cz - 52, cx + 88, cz + 52)
	win = tuple(win)
	cv = Canvas(win, sc, margin=(30, 90, 780, 40))
	draw_map(cv, new)
	draw_ruins(cv, new)
	draw_breakables(cv, new)
	draw_village_marks(cv, v, labels=True, wall_numbers=True)
	import lanes_03_villages as VL
	lay = VL.LAYOUTS[tag][0]
	for lname, pts in lay["lines"].items():  # the hull-sweep lines (through lines in green)
		wp = [VL.tf(tag, p) for p in pts]
		if lname.startswith("through"):
			cv.line(wp, (20, 140, 60, 255), 2.4)
			cv.text(wp[0][0], wp[0][1] + (-2.5 if tag == "s" else 2.5), lname.replace("through_", "N-S line "), size=9, bold=True, fill=(20, 110, 50))
	for i, h in enumerate(v["houses"]):
		cv.text(h["center"][0], h["center"][1], "H%d" % (i + 1), size=11, bold=True, plate=False, fill=(30, 20, 10))
	cv.d.rectangle((cv.P(*win[:2]), cv.P(*win[2:])), outline=(90, 100, 80, 255), width=2 * SS)
	name = "North" if tag == "n" else "South"
	header(cv, "%s village (%s), 10 px/m close-up" % (name, v["name"]), "intact footprints, remnant (dark) after breaking, dashed blue = the drive strip that opens, green = the two straight lane-to-flank through lines, orange / purple = lane-side / flank-track entrances, numbers = wall spans")
	x0 = cv.ml + cv.w + 20
	vv = nums["v2"]["villages"][tag]
	lines = [("Contents", "h"), ("%d houses / barn (breakable, remnant wall 3 m high)" % len(v["houses"]), None), ("%d wall spans (breakable, 6.5-8 m)" % len(v["walls"]), None),
		("%d ruins (indestructible)" % len(v["ruins"]), None), ("%d lone trees (breakable)" % len(v["trees"]), None), ("", None), ("Houses", "h")]
	for i, h in enumerate(v["houses"]):
		rem = h["remnant"][0]
		lines.append(("H%d %s %.0fx%.0f m  remnant %.1f x %.1f m (3 m high), free width %.1f m" % (i + 1, h["look"], h["size"][0], h["size"][1], rem["size"][0], rem["size"][1], 6.8), None))
	lines += [("", None), ("Walls", "h")]
	lines.append(("spans " + ", ".join("%d: %.1f m" % (i + 1, w["size"][0]) for i, w in enumerate(v["walls"])), None))
	lines += [("", None), ("Routes and entrances", "h"),
		("%d lane-side entrances (orange L), %d flank-track entrances (purple T)" % (len(v["entrances"]["lane"]), len(v["entrances"]["track"])), None),
		("main street, widest route track to track: %.1f m intact / %.1f m broken" % (vv["intact"]["main_street_m"], vv["broken"]["main_street_m"]), None),
		("entrance to middle widths (m) intact: %s" % ", ".join("%.0f" % w for w in vv["intact"]["entrance_widths_m"]), None),
		("every entrance reachable by a turning Tiger (3.96 m disc): %s" % ("yes" if vv["intact"]["entrances_reachable"] else "NO"), None)]
	panel_text(cv, x0, 100, lines, 12, 18)
	cv.finish(out)


def render_centre(old, new, out):
	win = (-170, -125, 170, 125)
	sc = 4.7
	W = int(340 * sc)
	big = Canvas((0, 0, 1, 1), 1.0)
	H = int(250 * sc) + 130
	big.im = Image.new("RGBA", ((2 * W + 60) * SS, H * SS), (236, 238, 224, 255))
	big.d = ImageDraw.Draw(big.im)
	for k, (m, name) in enumerate(((old, "today: wedges, slivers, pinch points"), (new, "proposed: fewer, bigger, round islands; open routes"))):
		cv = Canvas(win, sc)
		draw_map(cv, m)
		draw_ruins(cv, m)
		if k == 1:
			draw_breakables(cv, m)
		cv.d.rectangle((cv.P(*win[:2]), cv.P(*win[2:])), outline=(90, 100, 80, 255), width=2 * SS)
		img = cv.im.convert("RGBA")
		big.im.paste(img, (int((20 + k * (W + 20)) * SS), 90 * SS))
		big.d.text(((20 + k * (W + 20)) * SS, 56 * SS), name, font=fnt(18, True), fill=INK)
	big.d.text((20 * SS, 12 * SS), "lanes_03 centre, x -170..170, z -125..125 (4.7 px/m): before / after", font=fnt(22, True), fill=INK)
	out_im = big.im.convert("RGB").resize((2 * W + 60, H), Image.LANCZOS)
	Path(out).parent.mkdir(parents=True, exist_ok=True)
	out_im.save(out)


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--old", default="git:origin/main:data/maps/lanes_03.json")
	ap.add_argument("--map", default=str(REPO / "data" / "maps" / "lanes_03.json"))
	ap.add_argument("--plan", default=str(REPO / "design" / "proposals" / "maps" / "lanes_03.plan.json"))
	ap.add_argument("--numbers", default=str(REPO / "design" / "proposals" / "maps" / "numbers_lanes_03.json"))
	ap.add_argument("--out", default="/data/panzer_lanes/review/island_villages_2026-12-13")
	ap.add_argument("--only", default="10,11,12,13,14")
	ap.add_argument("--cache", default="/tmp/opencode/island_villages_metrics")
	ap.add_argument("--window", default=None)
	ap.add_argument("--scale", type=float, default=6.0)
	ap.add_argument("--png", default="/tmp/opencode/win.png")
	a = ap.parse_args()
	new = load_map(a.map)
	if a.window:
		w = [float(v) for v in a.window.split(",")]
		cv = Canvas(w, a.scale)
		draw_map(cv, new)
		draw_breakables(cv, new)
		cv.finish(a.png)
		print("wrote", a.png)
		return
	old = load_map(a.old)
	side = load_side(a.plan)
	nums = load_side(a.numbers)
	only = set(a.only.split(","))
	out = Path(a.out)
	Path(a.cache).mkdir(parents=True, exist_ok=True)
	import lanes_03_metrics as MET
	mo = metrics_for(old, str(Path(a.cache) / "old.json"))
	mn = metrics_for(new, str(Path(a.cache) / "new.json"))
	if "10" in only:
		render_compare(old, new, side, nums, mo, mn, out / "10_plan_compare.png")
	if "11" in only:
		render_proposed(new, side, out / "11_plan_proposed.png", nums, mn)
	if "12" in only:
		render_village(new, side, "n", out / "12_village_north_closeup.png", nums)
	if "13" in only:
		render_village(new, side, "s", out / "13_village_south_closeup.png", nums)
	if "14" in only:
		render_centre(old, new, out / "14_centre_closeup_compare.png")
	print("wrote renders into", out)


if __name__ == "__main__":
	main()
