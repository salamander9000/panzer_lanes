#!/usr/bin/env python3
"""Plan renders for the lanes_02 rework proposal (design/proposals/maps), built on render_map.py (own work, Pillow).

Reads lanes_03?.json + lanes_03?.plan.json + numbers.json (written by gen_lanes_rework.py) and lanes_02 from
data/maps (read-only). Writes 02_option_a.png, 03_option_b.png, 04_option_c.png (one plan each, to scale, legend and
numbers in a right-hand column, captions in the margins with leader lines) and 01_options.png (lanes_02 + the three
options at one scale). Every file is at most 3440 x 1440 px.

Usage: python3 tools/maps/render_proposal.py [--maps DIR] [--out DIR] [--also DIR]
Colours as render_map.py. Routes: inner = violet, flank = orange, crossing / opening = magenta, loop = dark green.
Low obstacles (movement only, no cover) are red with crosses; high cover keeps the house / barn / tree / cliff colours.
"""

import argparse
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import render_map as rm  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
SS = rm.SS
KIND_COL = {"inner": (120, 56, 196), "flank": (232, 108, 20), "crossing": (206, 36, 150), "loop": (0, 120, 70)}
TEAL = (0, 150, 140)
LOW_COL, LOW_LINE = (255, 176, 164), (200, 30, 40)
HEAL_CLIFF = (46, 84, 90)
RAIL = (120, 120, 120)
INK = rm.INK
HALO = (255, 255, 255, 235)
OPTIONS = (("lanes_03a", "A", "Island chain"), ("lanes_03b", "B", "Braided hidden roads"), ("lanes_03c", "C", "River gorge"))
GROUND_NAMES = {"field": "field", "village": "village", "woods_floor": "woods floor", "mud": "mud"}


def fnt(size, bold=False):
	return rm.font(size, bold)


class Canvas:
	"""A supersampled image; coordinates are output pixels."""

	def __init__(self, w, h, bg=(236, 238, 224)):
		self.w, self.h = w, h
		self.im = Image.new("RGBA", (w * SS, h * SS), bg + (255,))
		self.d = ImageDraw.Draw(self.im)

	def text(self, x, y, s, size=13, fill=INK, bold=False, plate=True, anchor="mm", plate_fill=(255, 255, 255, 225)):
		f = fnt(size, bold)
		pos = (x * SS, y * SS)
		if plate:
			bb = self.d.textbbox(pos, s, font=f, anchor=anchor)
			pad = 3 * SS
			self.d.rounded_rectangle((bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad), radius=4 * SS, fill=plate_fill)
		self.d.text(pos, s, font=f, fill=fill, anchor=anchor)

	def text_w(self, s, size=13, bold=False):
		return self.d.textlength(s, font=fnt(size, bold)) / SS

	def line(self, pts, fill, width):
		self.d.line([(x * SS, y * SS) for x, y in pts], fill=fill, width=max(1, int(width * SS)))

	def flush(self):
		self.d = ImageDraw.Draw(self.im)

	def save(self, path):
		out = self.im.convert("RGB").resize((self.w, self.h), Image.LANCZOS)
		Path(path).parent.mkdir(parents=True, exist_ok=True)
		out.save(path)


def dashed(cv, pts_px, col, width, dash=11.0, gap=6.0, halo=True):
	segs = []
	pos, on = 0.0, True
	for i in range(len(pts_px) - 1):
		a, b = pts_px[i], pts_px[i + 1]
		ln = math.hypot(b[0] - a[0], b[1] - a[1])
		t = 0.0
		while t < ln - 1e-9:
			step = min((dash if on else gap) - pos, ln - t)
			if on:
				segs.append(((a[0] + (b[0] - a[0]) * t / ln, a[1] + (b[1] - a[1]) * t / ln),
					(a[0] + (b[0] - a[0]) * (t + step) / ln, a[1] + (b[1] - a[1]) * (t + step) / ln)))
			t += step
			pos += step
			if pos >= (dash if on else gap) - 1e-9:
				on, pos = not on, 0.0
	if halo:
		for p0, p1 in segs:
			cv.line([p0, p1], HALO, width + 3)
	for p0, p1 in segs:
		cv.line([p0, p1], col + (255,), width)


def dashed_arc(cv, cx, cy, r, col, a0, a1, width=2, n=90):
	pts = [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
	for i in range(0, n, 2):
		cv.line([pts[i], pts[i + 1]], col + (255,), width)


class View:
	def __init__(self, m, ox, oy, sc):
		(self.x0, self.z0), (self.x1, self.z1) = m["bounds"]["min"], m["bounds"]["max"]
		self.ox, self.oy, self.sc = ox, oy, sc

	def px(self, x, z):
		return (self.ox + (x - self.x0) * self.sc, self.oy + (z - self.z0) * self.sc)

	def P(self, x, z):
		p = self.px(x, z)
		return (p[0] * SS, p[1] * SS)

	@property
	def w(self):
		return (self.x1 - self.x0) * self.sc

	@property
	def h(self):
		return (self.z1 - self.z0) * self.sc


def route_style(r):
	"""(colour, dash, gap, width) of a plan route: bridge solid grey, ford dotted blue, the rest by kind."""
	g = r.get("group", r["id"])
	if g == "bridge":
		return (96, 100, 110), 1000.0, 0.0, 6.0
	if g == "ford":
		return (24, 110, 190), 4.0, 5.0, 4.5
	return KIND_COL.get(r["kind"], (80, 80, 80)), 12.0, 6.0, 4.0


def obstacle_style(o):
	look = o.get("look", "")
	if o["id"].startswith("heal_cliff"):
		return HEAL_CLIFF, (24, 44, 48)
	if look == "bridge_rail":
		return RAIL, (70, 70, 70)
	return rm.LOOK_COL.get(look, rm.DEFAULT_OBS)


def draw_map(cv, v, m, plan, full=True):
	sc = v.sc
	P = v.P

	def poly(pts, fill, outline=None, width=1):
		q = [P(*p) for p in pts]
		cv.d.polygon(q, fill=fill)
		if outline:
			cv.d.line(q + [q[0]], fill=outline, width=int(width * SS), joint="curve")

	cv.d.rectangle((P(v.x0, v.z0), P(v.x1, v.z1)), fill=rm.GRASS + (255,))
	for g in m.get("ground", []):
		if g["look"] not in ("ford", "bridge"):
			poly(rm.poly_of(g), rm.GROUND_COL.get(g["look"], (210, 210, 180)) + (255,))
	step = 50.0 if full else 100.0
	gx = math.ceil(v.x0 / step) * step
	while gx <= v.x1:
		cv.d.line([P(gx, v.z0), P(gx, v.z1)], fill=(150, 160, 130, 255) if gx % 100 == 0 else (190, 200, 170, 255), width=SS)
		gx += step
	gz = math.ceil(v.z0 / step) * step
	while gz <= v.z1:
		cv.d.line([P(v.x0, gz), P(v.x1, gz)], fill=(150, 160, 130, 255) if gz % 100 == 0 else (190, 200, 170, 255), width=SS)
		gz += step
	for ln in m.get("lanes", []):
		pts = ln["points"]
		for outline in (True, False):
			w = (ln["width_m"] + (1.6 if outline else 0)) * sc * SS
			col = (150, 136, 98, 255) if outline else (203, 192, 150, 255)
			cv.d.line([P(*p) for p in pts], fill=col, width=int(w), joint="curve")
			for p in pts:
				cx, cy = P(*p)
				cv.d.ellipse((cx - w / 2, cy - w / 2, cx + w / 2, cy + w / 2), fill=col)
		cv.d.line([P(*p) for p in pts], fill=(176, 162, 118, 255), width=SS)
	for o in m["obstacles"]:
		if o.get("terrain") == "water":
			fill, line = rm.LOOK_COL["river"]
			poly(rm.poly_of(o), fill + (255,), line + (255,), 1)
	for g in m.get("ground", []):
		if g["look"] in ("ford", "bridge"):
			poly(rm.poly_of(g), rm.GROUND_COL[g["look"]] + (255,), (90, 100, 96, 255), 1)
	order = sorted([o for o in m["obstacles"] if o.get("terrain") != "water"], key=lambda o: (
		0 if o.get("terrain") == "cliff" else 1 if o.get("look") != "tree" else 2, 1 if (o.get("height") == "low" and o.get("look") != "bridge_rail") else 0))
	for o in order:
		look = o.get("look", "")
		pts = rm.poly_of(o)
		if look == "tree":
			fill, line = rm.LOOK_COL["tree"]
			cx, cy = P(*o["center"])
			r = 2.4 * sc * SS
			cv.d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=fill + (255,), outline=line + (255,))
		elif o.get("height") == "low" and look != "bridge_rail":
			poly(pts, LOW_COL + (255,), LOW_LINE + (255,), 4)
			c = o["center"]
			horiz = o["size"][0] >= o["size"][1]
			k = max(1, int(max(o["size"]) // 3.2))
			for i in range(k):
				off = (i - (k - 1) / 2.0) * 3.2
				cx, cy = P(c[0] + (off if horiz else 0), c[1] + (0 if horiz else off))
				r = 1.3 * sc * SS
				cv.d.line((cx - r, cy - r, cx + r, cy + r), fill=LOW_LINE + (255,), width=3 * SS)
				cv.d.line((cx - r, cy + r, cx + r, cy - r), fill=LOW_LINE + (255,), width=3 * SS)
		else:
			fill, line = obstacle_style(o)
			poly(pts, fill + (255,), line + (255,), 2 if look in ("bunker", "pillbox") else 1)
	ov = Image.new("RGBA", cv.im.size, (0, 0, 0, 0))
	od = ImageDraw.Draw(ov)
	for ob in m.get("objectives", []):
		col = TEAL if ob["kind"] == "repair" else rm.TEAM_COL.get(ob.get("team"), rm.GOLD)
		cx, cy = P(*ob["pos"])
		r = ob["radius_m"] * sc * SS
		od.ellipse((cx - r, cy - r, cx + r, cy + r), fill=col + (40,), outline=col + (255,), width=int((3 if ob["kind"] == "repair" else 2) * SS))
	cv.im = Image.alpha_composite(cv.im, ov)
	cv.flush()
	# routes and opening connectors
	for r in plan["routes"]:
		col, dash, gap, width = route_style(r)
		k = 1.0 if full else 0.65
		dashed(cv, [v.px(*p) for p in r["pts"]], col, width * k, dash=dash * (1.0 if full else 0.7), gap=gap * (1.0 if full else 0.8))
	for o in plan.get("openings", []):
		dashed(cv, [v.px(*p) for p in o["path"]], KIND_COL["crossing"], 4.0 if full else 2.6, dash=12.0 if full else 8.0, gap=6.0 if full else 5.0)


def draw_markers(cv, v, plan, full=True):
	"""Numbered crossing markers and the side-objective diamond (drawn after the caption leaders)."""
	rad = 13 if full else 9
	for c in plan["crossings"]:
		for mk in c["marks"]:
			x, y = v.px(*mk)
			cv.d.ellipse(((x - rad) * SS, (y - rad) * SS, (x + rad) * SS, (y + rad) * SS), fill=KIND_COL["crossing"] + (255,), outline=(255, 255, 255, 255), width=2 * SS)
			cv.text(x, y, str(c["n"]), size=15 if full else 12, fill=(255, 255, 255), bold=True, plate=False)
	so = plan.get("side_objective")
	if so:
		x, y = v.px(*so["pos"])
		rr = 12 if full else 8
		cv.d.polygon([((x) * SS, (y - rr) * SS), ((x + rr) * SS, y * SS), (x * SS, (y + rr) * SS), ((x - rr) * SS, y * SS)],
			fill=(255, 224, 120, 255), outline=(150, 100, 0, 255))
		cv.text(x, y, "?", size=14 if full else 11, bold=True, plate=False, fill=(110, 70, 0))


def present(m, plan):
	"""Legend entries for what is drawn."""
	looks = {o.get("look") for o in m["obstacles"]}
	items = [("lane", None, "wave lane (road strip)")]
	cliffs = [o for o in m["obstacles"] if o.get("terrain") == "cliff" and not o["id"].startswith("heal_cliff")]
	for look, name, kind in (("house", "house (high cover)", "sq"), ("barn", "barn", "sq"), ("ruin", "ruin (4 m walls)", "sq")):
		if look in looks:
			items.append((kind, rm.LOOK_COL[look], name))
	if any(o.get("look") == "tree" for o in m["obstacles"]):
		items.append(("circ", rm.LOOK_COL["tree"], "tree / wood"))
	if cliffs:
		items.append(("sq", rm.LOOK_COL["rock"], "cliff 10-12 m (island / wall / bank)"))
	if any(o["id"].startswith("heal_cliff") for o in m["obstacles"]):
		items.append(("sq", (HEAL_CLIFF, (24, 44, 48)), "heal-point cliff horseshoe"))
	if any(o.get("terrain") == "water" for o in m["obstacles"]):
		items.append(("sq", rm.LOOK_COL["river"], "water"))
	grounds = {g["look"] for g in m.get("ground", [])}
	for gl, name in GROUND_NAMES.items():
		if gl in grounds:
			items.append(("flat", rm.GROUND_COL[gl], name))
	if "ford" in grounds:
		items.append(("flat", rm.GROUND_COL["ford"], "ford (shallow)"))
	if "bridge" in grounds:
		items.append(("flat", rm.GROUND_COL["bridge"], "bridge deck"))
	if "bridge_rail" in looks:
		items.append(("sq", (RAIL, (70, 70, 70)), "bridge rails"))
	if any(o.get("height") == "low" and o.get("look") == "tank_traps" for o in m["obstacles"]):
		items.append(("low", None, "LOW obstacle: tank traps (blocks driving, no cover)"))
	for kind, name in (("hq", "HQ"), ("depot", "depot"), ("bunker", "AT bunker / pillbox")):
		if kind in looks or (kind == "bunker" and "pillbox" in looks):
			items.append(("sq", rm.LOOK_COL["hq" if kind == "hq" else kind], name))
	items.append(("ring", TEAL, "heal point (ring r20)"))
	seen = set()
	for r in plan["routes"]:
		g = r.get("group", r["id"])
		key = g if g in ("bridge", "ford") else (r["kind"], r["name"])
		if key in seen:
			continue
		seen.add(key)
		if g == "bridge":
			items.append(("solid", route_style(r)[0], "Bridge (crossing)"))
		elif g == "ford":
			items.append(("dot", route_style(r)[0], "Ford (crossing, 8 m trap gap)"))
		else:
			items.append(("dash", KIND_COL[r["kind"]], "%s (%s)" % (r["name"], {"inner": "hidden / inner", "flank": "flank", "crossing": "crossing", "loop": "loop"}[r["kind"]])))
	if plan.get("openings"):
		items.append(("dash", KIND_COL["crossing"], "lane opening (connector)"))
	items.append(("num", KIND_COL["crossing"], "numbered crossing (see caption)"))
	if plan.get("side_objective"):
		items.append(("diamond", (255, 224, 120), "possible side objective (not built)"))
	return items


def draw_legend(cv, x, y, width, items, size=14, cols=2, row_h=24):
	col_w = width / cols
	for i, (kind, col, name) in enumerate(items):
		cx, cy = x + (i % cols) * col_w, y + (i // cols) * row_h
		if kind == "sq":
			fill, line = col
			cv.d.rectangle((cx * SS, cy * SS, (cx + 15) * SS, (cy + 15) * SS), fill=fill + (255,), outline=line + (255,), width=SS)
		elif kind == "flat":
			cv.d.rectangle((cx * SS, cy * SS, (cx + 15) * SS, (cy + 15) * SS), fill=col + (255,), outline=(120, 120, 100, 255), width=SS)
		elif kind == "circ":
			cv.d.ellipse((cx * SS, cy * SS, (cx + 15) * SS, (cy + 15) * SS), fill=col[0] + (255,), outline=col[1] + (255,))
		elif kind == "ring":
			cv.d.ellipse((cx * SS, cy * SS, (cx + 15) * SS, (cy + 15) * SS), fill=col + (60,), outline=col + (255,), width=2 * SS)
		elif kind == "dash":
			dashed(cv, [(cx, cy + 8), (cx + 16, cy + 8)], col, 4, dash=6, gap=3, halo=False)
		elif kind == "solid":
			cv.line([(cx, cy + 8), (cx + 17, cy + 8)], col + (255,), 6)
		elif kind == "dot":
			dashed(cv, [(cx, cy + 8), (cx + 18, cy + 8)], col, 4.5, dash=4, gap=4, halo=False)
		elif kind == "low":
			cv.d.rectangle((cx * SS, (cy + 2) * SS, (cx + 17) * SS, (cy + 13) * SS), fill=LOW_COL + (255,), outline=LOW_LINE + (255,), width=3 * SS)
			cv.d.line((cx * SS, (cy + 2) * SS, (cx + 17) * SS, (cy + 13) * SS), fill=LOW_LINE + (255,), width=2 * SS)
			cv.d.line((cx * SS, (cy + 13) * SS, (cx + 17) * SS, (cy + 2) * SS), fill=LOW_LINE + (255,), width=2 * SS)
		elif kind == "num":
			cv.d.ellipse((cx * SS, (cy - 1) * SS, (cx + 17) * SS, (cy + 16) * SS), fill=col + (255,), outline=(255, 255, 255, 255), width=SS)
			cv.text(cx + 8.5, cy + 7.5, "1", size=12, fill=(255, 255, 255), bold=True, plate=False)
		elif kind == "diamond":
			cv.d.polygon([((cx + 8) * SS, cy * SS), ((cx + 16) * SS, (cy + 8) * SS), ((cx + 8) * SS, (cy + 16) * SS), (cx * SS, (cy + 8) * SS)],
				fill=col + (255,), outline=(150, 100, 0, 255))
		elif kind == "lane":
			cv.d.rectangle((cx * SS, (cy + 3) * SS, (cx + 16) * SS, (cy + 12) * SS), fill=(203, 192, 150, 255), outline=(150, 136, 98, 255))
		cv.d.text(((cx + 22) * SS, (cy + 8) * SS), name, font=fnt(size), fill=INK, anchor="lm")
	return y + math.ceil(len(items) / cols) * row_h


def draw_scale_sample(cv, x, y, sc, width):
	"""50 m sight and 100 m howitzer reach, to scale, as half circles round a 'tank here' dot (once, in the legend)."""
	cx, cy = x + 20 + 100 * sc, y + 100 * sc + 6
	dashed_arc(cv, cx, cy, 100 * sc, (60, 60, 60), 180, 360, 3)
	dashed_arc(cv, cx, cy, 50 * sc, (170, 40, 40), 180, 360, 3)
	cv.line([(cx - 100 * sc, cy), (cx + 100 * sc, cy)], (60, 60, 60, 255), 1)
	cv.d.ellipse(((cx - 6) * SS, (cy - 6) * SS, (cx + 6) * SS, (cy + 6) * SS), fill=INK + (255,))
	cv.text(cx, cy + 20, "tank here", size=13, plate=False)
	cv.text(cx + 100 * sc * 0.72 + 6, cy - 100 * sc * 0.72, "100 m howitzer reach", size=13, fill=(50, 50, 50), anchor="lm", plate=False)
	cv.text(cx + 50 * sc * 0.72 + 6, cy - 50 * sc * 0.72, "50 m sight", size=13, fill=(150, 40, 40), anchor="lm", plate=False)
	return cy + 40


def scale_bar(cv, x, y, sc, length=100):
	cv.d.line([(x * SS, y * SS), ((x + length * sc) * SS, y * SS)], fill=INK, width=3 * SS)
	for xx in (x, x + length * sc):
		cv.d.line([(xx * SS, (y - 5) * SS), (xx * SS, (y + 5) * SS)], fill=INK, width=2 * SS)
	cv.text(x + length * sc + 10, y, "%d m" % length, size=14, bold=True, plate=False, anchor="lm")


def place_captions(cv, v, items, top_y, bot_y, rows=2, row_h=28, size=13):
	"""Captions in the margins above / below the map with leader lines to their targets. items: (text, (x, z), colour).
	The caption sits sideways of its target, so the leader runs at an angle (about 27 deg off the vertical), never along a
	vertical route or crossing line."""
	left, right = v.ox, v.ox + v.w
	mid = (v.z0 + v.z1) / 2.0
	placed = []
	for sign, base, group in ((-1, top_y, [it for it in items if it[1][1] < mid]), (1, bot_y, [it for it in items if it[1][1] >= mid])):
		want = []
		for i, (text, pos, col) in enumerate(sorted(group, key=lambda it: it[1][0])):
			tx, ty = v.px(*pos)
			dy = abs(ty - base)
			dirn = 1 if i % 2 == 0 else -1
			want.append((tx + dirn * min(dy * 0.5, 300.0), text, pos, col))
		want.sort(key=lambda e: e[0])
		last_right = [left - 1000] * rows
		for cxw, text, pos, col in want:
			w = cv.text_w(text, size, True) + 14
			r = min(range(rows), key=lambda k: last_right[k])
			cxp = min(max(cxw, last_right[r] + w / 2 + 8, left + w / 2), right - w / 2)
			last_right[r] = cxp + w / 2
			placed.append((text, pos, col, cxp, base + sign * r * row_h, w))
	for text, pos, col, cxp, cy, w in placed:
		tx, ty = v.px(*pos)
		y_edge = cy + (13 if cy < v.oy + v.h / 2 else -13)
		cv.line([(cxp, y_edge), (tx, ty)], (40, 40, 40, 200), 1.6)
		cv.d.ellipse(((tx - 4) * SS, (ty - 4) * SS, (tx + 4) * SS, (ty + 4) * SS), fill=(40, 40, 40, 230))
	return placed


def draw_caption_text(cv, placed, size=13):
	for text, pos, col, cxp, cy, w in placed:
		cv.text(cxp, cy, text, size=size, fill=col, bold=True)


def caption_items(m, plan):
	objs = {o["id"]: o for o in m["objectives"]}
	items = [("HQ", objs["hq_w"]["pos"], rm.BLUE), ("Heal point", objs["heal_w"]["pos"], TEAL),
		("AT bunker", objs["bunker_hq_w_n"]["pos"], (60, 60, 70)), ("Depot", objs["depot_w_n"]["pos"], rm.BLUE),
		("Pillbox", objs["pillbox_w_n"]["pos"], (30, 30, 36))]
	for n in plan["notes"]:
		items.append((n["text"], n["pos"], (60, 60, 60)))
	for lo in plan.get("low_obstacles", []):
		items.append((lo["text"], lo["pos"], LOW_LINE))
	if plan.get("side_objective"):
		items.append((plan["side_objective"]["text"], plan["side_objective"]["pos"], (130, 90, 0)))
	for c in plan["crossings"]:
		items.append(("%d  %s" % (c["n"], c["label"]), c["marks"][0], KIND_COL["crossing"]))
	return items


def pair_str(a, b, fmt="%s"):
	return fmt % a, fmt % b


def number_rows(n):
	"""Rows of the numbers box: (label, west, east); east None = one value for the whole map."""
	def mt(e):
		return "%d m, %d s" % (e["m"], round(e["t_medium_s"]))
	rows = [("Map size", "%d x %d m" % tuple(n["size_m"]), None),
		("Lane, spawn to enemy spawn", "%d m" % n["lane_total_m"], None),
		("Lanes apart: at depots / centre", "%d / %d m" % (n["lane_to_lane_at_depots_m"], n["lane_to_lane_at_centre_m"]), None),
		("Trees / cliff islands", "%d / %d" % (n["trees"], n["islands"]), None),
		("Longest lane run without cover (25 m)", "%d m (no trees %d m)" % (n["longest_open_lane_m"], n["longest_open_lane_no_trees_m"]), None)]
	if "west" in n:
		w, e = n["west"], n["east"]
		rows.append(("TEAM 0 (west)  vs  TEAM 1 (east)", "west", "east"))
		rows.append(("Spawn -> own depot", "%d m, %d s" % (w["depots"][0]["spawn_to_depot_m"], round(w["depots"][0]["spawn_to_depot_m"] / 10.0)),
			"%d m, %d s" % (e["depots"][0]["spawn_to_depot_m"], round(e["depots"][0]["spawn_to_depot_m"] / 10.0))))
		rows.append(("Depot -> centre", "%d m" % w["depots"][0]["depot_to_centre_m"], "%d m" % e["depots"][0]["depot_to_centre_m"]))
		rows.append(("Spawn -> centre (medium / heavy)", "%d s / %d s" % (round(w["depots"][0]["spawn_to_centre_m"] / 10.0), round(w["depots"][0]["spawn_to_centre_m"] / 6.5)),
			"%d s / %d s" % (round(e["depots"][0]["spawn_to_centre_m"] / 10.0), round(e["depots"][0]["spawn_to_centre_m"] / 6.5))))
		rows.append(("Heal round trip from centre", mt(w["heal_from_centre"]) + " / %d s" % round(w["heal_from_centre"]["t_heavy_s"]),
			mt(e["heal_from_centre"]) + " / %d s" % round(e["heal_from_centre"]["t_heavy_s"])))
		rows.append(("Heal round trip from depot", mt(w["heal_from_depot"]) + " / %d s" % round(w["heal_from_depot"]["t_heavy_s"]),
			mt(e["heal_from_depot"]) + " / %d s" % round(e["heal_from_depot"]["t_heavy_s"])))
		rows.append(("Cross lane to lane, best / mean", "%.0f s / %.0f s" % (w["crossing_best_s"], w["crossing_mean_s"]),
			"%.0f s / %.0f s" % (e["crossing_best_s"], e["crossing_mean_s"])))
		rows.append(("Openings per lane (north / south)", "%d / %d" % (w["openings"]["n"], w["openings"]["s"]), "%d / %d" % (e["openings"]["n"], e["openings"]["s"])))
		rows.append(("High cover within 40 m of depots", "%s" % ", ".join(str(c["pieces"] + c["tree_groups"]) for c in w["cover40"]),
			"%s" % ", ".join(str(c["pieces"] + c["tree_groups"]) for c in e["cover40"])))
		rows.append(("Nearest enemy-reachable route point to heal", "%.0f m" % w["nearest_enemy_m"], "%.0f m" % e["nearest_enemy_m"]))
		ok = not n.get("fairness_errors")
		rows.append(("Fairness check (10 %)", "passed" if ok else "FAILED", None))
	for c in n["crossings"]:
		rows.append(("Crossing %d %s%s" % (c["n"], c["label"], "" if c["lane_to_lane"] else " (lane to route)"), "%d m, %d s" % (c["path_m"], round(c["t_medium_s"])), None))
	for r in n["routes"]:
		if r["kind"] == "crossing":
			continue  # bridge / ford / centre crossing are listed as numbered crossings
		extra = " (x%.2f of lane)" % r["detour_factor"] if "detour_factor" in r else ""
		rows.append(("%s (%s)" % (r["name"], r["kind"]), "%d m, %d s%s" % (r["len_m"], round(r["t_medium_s"]), extra), None))
	return rows


def draw_numbers_box(cv, x, y, w, rows, size=14, title="Numbers (geometry; medium 10 m/s, heavy 6.5 m/s)"):
	cv.d.text((x * SS, y * SS), title, font=fnt(size + 2, True), fill=INK, anchor="la")
	y += 30
	c1, c2 = x + w * 0.52, x + w * 0.80
	for label, a, b in rows:
		hdr = a in ("west", "east") and b == "east"
		bold = hdr
		if hdr:
			cv.d.line([(x * SS, (y - 2) * SS), ((x + w) * SS, (y - 2) * SS)], fill=(120, 130, 110, 255), width=SS)
		cv.d.text((x * SS, y * SS), label, font=fnt(size, bold), fill=(70, 78, 66), anchor="la")
		if b is None:
			cv.d.text((c1 * SS, y * SS), a, font=fnt(size, True), fill=INK, anchor="la")
		else:
			cv.d.text((c1 * SS, y * SS), a, font=fnt(size, True), fill=rm.BLUE if not hdr else rm.BLUE, anchor="la")
			cv.d.text((c2 * SS, y * SS), b, font=fnt(size, True), fill=rm.RED if not hdr else rm.RED, anchor="la")
		y += size + 9
	return y


def draw_notes(cv, x, y, w, notes, size=13):
	"""Word-wrapped notes under the numbers box."""
	for note in notes:
		words, line = note.split(), ""
		first = True
		for word in words + [None]:
			if word is not None and cv.text_w((line + " " + word).strip(), size) <= w - 18:
				line = (line + " " + word).strip()
				continue
			cv.d.text(((x + (0 if first else 14)) * SS, y * SS), ("- " if first else "") + line, font=fnt(size), fill=(60, 60, 50), anchor="la")
			y += size + 6
			first, line = False, word or ""
		y += 4
	return y


def load(maps_dir, mid):
	m = json.loads((maps_dir / ("%s.json" % mid)).read_text())
	plan = json.loads((maps_dir / ("%s.plan.json" % mid)).read_text())
	for r in plan["routes"]:
		r["pts"] = [tuple(p) for p in r["pts"]]
	for o in plan.get("openings", []):
		o["path"] = [tuple(p) for p in o["path"]]
	return m, plan


def render_plan(m, plan, numbers, out_paths, title, sub):
	width_m = m["bounds"]["max"][0] - m["bounds"]["min"][0]
	sc = 2300.0 / width_m
	left, top = 70, 160
	mapw, maph = width_m * sc, (m["bounds"]["max"][1] - m["bounds"]["min"][1]) * sc
	col_x = left + mapw + 36
	W = 3430
	H = 1440
	cv = Canvas(W, H)
	v = View(m, left, top, sc)
	draw_map(cv, v, m, plan, full=True)
	cv.d.rectangle((v.P(v.x0, v.z0), v.P(v.x1, v.z1)), outline=(90, 100, 80, 255), width=2 * SS)
	placed = place_captions(cv, v, caption_items(m, plan), top_y=top - 32, bot_y=top + maph + 32)
	draw_markers(cv, v, plan, full=True)
	draw_caption_text(cv, placed)
	for gx in range(int(math.ceil(v.x0 / 100.0) * 100), int(v.x1) + 1, 100):
		cv.text(*v.px(gx, v.z1), "%d" % gx, size=13, plate=False, fill=(90, 100, 80), anchor="mt")
	cv.d.text((left * SS, 14 * SS), title, font=fnt(26, True), fill=INK)
	cv.d.text((left * SS, 50 * SS), sub, font=fnt(15), fill=(90, 100, 80))
	scale_bar(cv, left, top + maph + 108, sc)
	# right column: legend, scale sample, numbers
	cw = W - col_x - 24
	y = 22
	cv.d.text((col_x * SS, y * SS), "Legend (what is drawn)", font=fnt(18, True), fill=INK, anchor="la")
	y = draw_legend(cv, col_x, y + 34, cw, present(m, plan), size=14, cols=2, row_h=25) + 10
	y = draw_scale_sample(cv, col_x, y + 4, sc, cw) + 4
	y = draw_numbers_box(cv, col_x, y + 4, cw, number_rows(numbers))
	draw_notes(cv, col_x, y + 8, cw, plan.get("box_notes", []))
	for p in out_paths:
		cv.save(p)
	print("wrote", out_paths[0], "(%d x %d, %.2f px/m)" % (W, H, sc))


def render_overview(maps, plans, numbers, out_paths, sc=1.6):
	cell_w, cell_h = int(830 * sc) + 24, int(380 * sc) + 60
	panel_w = 700
	W, H = 2 * cell_w + panel_w + 20, 2 * cell_h + 16
	cv = Canvas(W, H)
	titles = [("lanes_02", "Today: lanes_02  600 x 300 m")] + [(mid, "%s: %s  %d x %d m" % (k, nm, numbers[mid]["size_m"][0], numbers[mid]["size_m"][1]))
		for mid, k, nm in OPTIONS]
	for i, (mid, title) in enumerate(titles):
		cx, cy = (i % 2) * cell_w, (i // 2) * cell_h
		m = maps[mid]
		wm = m["bounds"]["max"][0] - m["bounds"]["min"][0]
		hm = m["bounds"]["max"][1] - m["bounds"]["min"][1]
		v = View(m, cx + 12 + (830 - wm) * sc / 2, cy + 52 + (380 - hm) * sc / 2, sc)
		cv.d.text(((cx + 12) * SS, (cy + 8) * SS), title, font=fnt(22, True), fill=INK, anchor="la")
		draw_map(cv, v, m, plans[mid], full=False)
		draw_markers(cv, v, plans[mid], full=False)
		cv.d.rectangle((v.P(v.x0, v.z0), v.P(v.x1, v.z1)), outline=(90, 100, 80, 255), width=2 * SS)
	px = 2 * cell_w + 18
	cv.d.text((px * SS, 8 * SS), "Parallel-lanes rework: today and three options, one scale", font=fnt(20, True), fill=INK, anchor="la")
	cv.d.text((px * SS, 38 * SS), "North up. Grid 100 m. Numbers as in the single plans.", font=fnt(14), fill=(90, 100, 80), anchor="la")
	union, seen = [], set()
	for mid in ("lanes_02", "lanes_03a", "lanes_03b", "lanes_03c"):
		for it in present(maps[mid], plans[mid]):
			if it[0] == "dash" and it[2] != "lane opening (connector)":
				continue
			if it[2] not in seen:
				seen.add(it[2])
				union.append(it)
	union += [("dash", KIND_COL["inner"], "hidden / inner road, street, bank track"), ("dash", KIND_COL["flank"], "flank track (farm track)"),
		("dash", KIND_COL["crossing"], "crossing: bridge, ford, centre crossing"), ("dash", KIND_COL["loop"], "village bypass (loop)")]
	ly = draw_legend(cv, px, 68, panel_w - 10, union, size=13, cols=2, row_h=23) + 8
	ly = draw_scale_sample(cv, px, ly, sc, panel_w) + 6
	scale_bar(cv, px + 10, ly + 6, sc)
	ty = ly + 34
	hdr = ["", "lanes_02", "A", "B", "C"]
	colx = [px, px + 270, px + 380, px + 490, px + 600]

	def teams(n, f):
		w, e = n.get("west"), n.get("east")
		return f(w) if w else "-"

	rows = [("Map size m", lambda n: "%dx%d" % tuple(n["size_m"])),
		("Lane spawn to spawn m", lambda n: "%d" % n["lane_total_m"]),
		("Spawn->depot m (s)", lambda n: "%d (%d)" % (n["spawn_to_depot"]["m"], round(n["spawn_to_depot"]["t_medium_s"]))),
		("Spawn->centre m (s)", lambda n: "%d (%d)" % (n["spawn_to_centre"]["m"], round(n["spawn_to_centre"]["t_medium_s"]))),
		("Spawn->centre heavy s", lambda n: "%d" % round(n["spawn_to_centre"]["t_heavy_s"])),
		("Lanes apart depots/centre", lambda n: "%d/%d" % (n["lane_to_lane_at_depots_m"], n["lane_to_lane_at_centre_m"])),
		("Openings/lane/half W|E", lambda n: "%d|%d" % (n["openings_per_lane_half"]["w_n"], n["openings_per_lane_half"]["e_n"])),
		("Cross best s W|E", lambda n: "%.0f|%.0f" % (n["crossing_best_s"]["west"], n["crossing_best_s"]["east"])),
		("Cross mean s W|E", lambda n: "%.0f|%.0f" % (n["crossing_mean_s"]["west"], n["crossing_mean_s"]["east"])),
		("Heal trip centre s", lambda n: "%d" % round(n["heal_from_centre"]["t_medium_s"])),
		("Heal trip depot s", lambda n: "%d" % round(n["heal_from_depot"]["t_medium_s"])),
		("Enemy to heal m (min)", lambda n: "%d" % n["nearest_enemy_to_heal_m"]),
		("Trees", lambda n: "%d" % n["trees"])]
	for j, h in enumerate(hdr):
		cv.d.text((colx[j] * SS, ty * SS), h, font=fnt(14, True), fill=INK, anchor="la")
	for i, (name, fn) in enumerate(rows):
		yy = ty + 26 + i * 24
		cv.d.text((colx[0] * SS, yy * SS), name, font=fnt(13), fill=(70, 78, 66), anchor="la")
		for j, mid in enumerate(("lanes_02", "lanes_03a", "lanes_03b", "lanes_03c")):
			cv.d.text((colx[j + 1] * SS, yy * SS), fn(numbers[mid]), font=fnt(13, True), fill=INK, anchor="la")
	cv.d.text((px * SS, (ty + 30 + len(rows) * 24) * SS), "lanes_02 heals in the HQ ring. Times: medium 10 m/s.", font=fnt(13), fill=(90, 100, 80), anchor="la")
	for p in out_paths:
		cv.save(p)
	print("wrote", out_paths[0], "(%d x %d, %.2f px/m)" % (W, H, sc))


def render_live(mid, maps_dir, out):
	"""One plan PNG of a live map (data/maps/<mid>.json) with its plan sidecar and numbers (written by gen_maps.py)."""
	m = json.loads((REPO / "data" / "maps" / ("%s.json" % mid)).read_text())
	plan = json.loads((maps_dir / ("%s.plan.json" % mid)).read_text())
	for r in plan["routes"]:
		r["pts"] = [tuple(p) for p in r["pts"]]
	for o in plan.get("openings", []):
		o["path"] = [tuple(p) for p in o["path"]]
	numbers = json.loads((maps_dir / ("numbers_%s.json" % mid)).read_text())
	out.mkdir(parents=True, exist_ok=True)
	w, h = m["bounds"]["max"][0] - m["bounds"]["min"][0], m["bounds"]["max"][1] - m["bounds"]["min"][1]
	render_plan(m, plan, numbers, [str(out / "01_plan.png")], "%s: %s" % (mid, m["name"]),
		"%d x %d m | 3v3-5v5 | two wave lanes | north up (-z), point-symmetric skeleton, per-half detail deliberately asymmetric | "
		"as built by tools/maps/gen_maps.py" % (w, h))


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--maps", default=str(REPO / "design" / "proposals" / "maps"))
	ap.add_argument("--out", default=str(REPO / "review" / "lanes_rework_2026-12-03"))
	ap.add_argument("--also", default=str(REPO / "design" / "proposals" / "maps"), help="second copy of the PNGs (empty = none)")
	ap.add_argument("--live", help="render the plan of a live map (data/maps/<id>.json + <id>.plan.json and numbers_<id>.json in --maps, "
		"written by gen_maps.py) as 01_plan.png into --out only")
	a = ap.parse_args()
	maps_dir = Path(a.maps)
	if a.live:
		render_live(a.live, maps_dir, Path(a.out))
		return
	numbers = json.loads((maps_dir / "numbers.json").read_text())
	maps, plans = {}, {}
	maps["lanes_02"] = json.loads((REPO / "data" / "maps" / "lanes_02.json").read_text())
	plans["lanes_02"] = json.loads((maps_dir / "lanes_02.plan.json").read_text())
	for r in plans["lanes_02"]["routes"]:
		r["pts"] = [tuple(p) for p in r["pts"]]
	for o in plans["lanes_02"].get("openings", []):
		o["path"] = [tuple(p) for p in o["path"]]
	for mid, _, _ in OPTIONS:
		maps[mid], plans[mid] = load(maps_dir, mid)
	outs = [Path(a.out)] + ([Path(a.also)] if a.also else [])

	def paths(name):
		return [str(o / name) for o in outs]

	render_overview(maps, plans, numbers, paths("01_options.png"))
	for i, (mid, k, nm) in enumerate(OPTIONS):
		m = maps[mid]
		w, h = m["bounds"]["max"][0] - m["bounds"]["min"][0], m["bounds"]["max"][1] - m["bounds"]["min"][1]
		render_plan(m, plans[mid], numbers[mid], paths("%02d_option_%s.png" % (i + 2, k.lower())),
			"Option %s: %s   (%s)" % (k, nm, mid), "%d x %d m | 5v5 | two wave lanes | north up (-z), point-symmetric skeleton, per-half detail deliberately asymmetric | plan stage, not a live map" % (w, h))


if __name__ == "__main__":
	main()
