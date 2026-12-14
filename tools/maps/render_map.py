#!/usr/bin/env python3
"""Render a map JSON (data/maps/<id>.json) as a labelled top-down PNG (Pillow, own work).

Usage: python3 tools/maps/render_map.py <map.json> <out.png> [--scale PX_PER_M]

Default scale is 1800 px / map width (front_01: 2 px/m, lanes_01: 3 px/m), the same on both axes.
Team 0 blue, team 1 red, neutral gold. North (-z) is up, east (+x) is right.
"""

import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

SS = 2  # supersampling
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf"

BLUE, RED, GOLD = (40, 102, 165), (189, 73, 66), (214, 163, 28)
TEAM_COL = {0: BLUE, 1: RED, None: GOLD}
GRASS, INK = (222, 230, 200), (40, 46, 38)
GROUND_COL = {
	"field": (214, 214, 150), "village": (206, 190, 160), "woods_floor": (180, 200, 150), "mud": (186, 164, 126),
	"road": (196, 184, 141), "ford": (170, 205, 212), "bridge": (150, 154, 150),
	"road_main": (214, 188, 120), "street": (190, 186, 178), "path": (190, 170, 130), "yard": (196, 184, 160), "garden": (176, 190, 120),
}
LOOK_COL = {
	"house": ((168, 146, 126), (86, 70, 56)), "barn": ((184, 104, 78), (92, 48, 36)),
	"ruin": ((140, 130, 120), (70, 64, 58)), "wall": ((150, 150, 150), (70, 70, 70)),
	"hedge": ((62, 122, 54), (34, 80, 30)), "tree": ((74, 142, 62), (38, 90, 36)),
	"rock": ((84, 78, 72), (40, 36, 32)), "river": ((84, 148, 204), (44, 100, 160)),
	"bridge_rail": ((110, 90, 70), (60, 48, 36)), "hq": ((122, 78, 160), (60, 36, 90)),
	"depot": ((226, 140, 44), (120, 68, 14)), "bunker": ((70, 74, 80), (240, 240, 240)),
	"pillbox": ((30, 32, 36), (240, 240, 240)), "sandbags": ((208, 184, 122), (120, 100, 56)),
	"tank_traps": ((110, 110, 110), (50, 50, 50)), "supply": ((214, 176, 42), (110, 86, 10)),
	"repair": ((47, 163, 138), (20, 90, 76)), "observation": ((140, 100, 194), (70, 44, 110)),
}
DEFAULT_OBS = ((150, 140, 130), (60, 56, 50))


def font(size, bold=False):
	return ImageFont.truetype(FONT % ("-Bold" if bold else ""), int(size * SS))


def box_poly(c, size, heading_deg):
	h = math.radians(heading_deg)
	right = (math.cos(h), math.sin(h))
	fwd = (math.sin(h), -math.cos(h))
	hw, hd = size[0] / 2.0, size[1] / 2.0
	return [(c[0] + right[0] * sx * hw + fwd[0] * sy * hd, c[1] + right[1] * sx * hw + fwd[1] * sy * hd)
		for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]


def poly_of(o):
	if o["kind"] == "box":
		return box_poly(o["center"], o["size"], o.get("heading_deg", 0))
	return [tuple(p) for p in o["points"]]


def render(map_path, out_path, scale=None):
	m = json.loads(Path(map_path).read_text())
	(x0, z0), (x1, z1) = m["bounds"]["min"], m["bounds"]["max"]
	width_m, height_m = x1 - x0, z1 - z0
	sc = scale or 1800.0 / width_m
	mapw, maph = width_m * sc, height_m * sc
	left, top, right, bottom = 70, 96, 30, 96
	W, H = int(mapw + left + right), int(maph + top + bottom)
	im = Image.new("RGBA", (W * SS, H * SS), (236, 238, 224, 255))
	d = ImageDraw.Draw(im)

	def P(x, z):
		return ((left + (x - x0) * sc) * SS, (top + (z - z0) * sc) * SS)

	def poly(pts, fill, outline=None, width=1):
		d.polygon([P(*p) for p in pts], fill=fill, outline=outline)
		if outline and width > 1:
			q = [P(*p) for p in pts]
			d.line(q + [q[0]], fill=outline, width=int(width * SS), joint="curve")

	def circle(x, z, r_m, fill=None, outline=None, width=1):
		cx, cy = P(x, z)
		r = r_m * sc * SS
		d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=fill, outline=outline, width=int(width * SS))

	def text(x_px, y_px, s, size=11, fill=INK, bold=False, plate=True, anchor="mm", plate_fill=(246, 245, 232, 215)):
		f = font(size, bold)
		pos = (x_px * SS, y_px * SS)
		if plate:
			bb = d.textbbox(pos, s, font=f, anchor=anchor)
			pad = 2 * SS
			d.rounded_rectangle((bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad), radius=3 * SS, fill=plate_fill)
		d.text(pos, s, font=f, fill=fill, anchor=anchor)

	def to_px(x, z):
		p = P(x, z)
		return p[0] / SS, p[1] / SS

	# map background + grid
	d.rectangle((P(x0, z0), P(x1, z1)), fill=GRASS + (255,))
	for kind in ("ground_pre",):
		for g in m.get("ground", []):
			if g["look"] in ("ford", "bridge"):
				continue
			poly(poly_of(g), GROUND_COL.get(g["look"], (210, 210, 180)) + (255,))
	gx = math.ceil(x0 / 50.0) * 50
	while gx <= x1:
		major = gx % 100 == 0
		d.line([P(gx, z0), P(gx, z1)], fill=(150, 160, 130, 255) if major else (190, 200, 170, 255), width=SS)
		gx += 50
	gz = math.ceil(z0 / 50.0) * 50
	while gz <= z1:
		major = gz % 100 == 0
		d.line([P(x0, gz), P(x1, gz)], fill=(150, 160, 130, 255) if major else (190, 200, 170, 255), width=SS)
		gz += 50

	# lanes as road strips
	for ln in m.get("lanes", []):
		pts = ln["points"]
		for outline in (True, False):
			w = (ln["width_m"] + (1.6 if outline else 0)) * sc * SS
			col = (150, 136, 98, 255) if outline else (203, 192, 150, 255)
			d.line([P(*p) for p in pts], fill=col, width=int(w), joint="curve")
			for p in pts:
				cx, cy = P(*p)
				d.ellipse((cx - w / 2, cy - w / 2, cx + w / 2, cy + w / 2), fill=col)
		# centre line
		d.line([P(*p) for p in pts], fill=(176, 162, 118, 255), width=SS)

	# water, then fords / bridge on top, then everything else
	for o in m["obstacles"]:
		if o.get("terrain") == "water":
			fill, line = LOOK_COL["river"]
			poly(poly_of(o), fill + (255,), line + (255,), 1)
	for g in m.get("ground", []):
		if g["look"] in ("ford", "bridge"):
			col = GROUND_COL[g["look"]]
			poly(poly_of(g), col + (255,), (90, 100, 96, 255), 1)
	for o in m["obstacles"]:
		if o.get("terrain") == "water":
			continue
		look = o.get("look", "")
		fill, line = LOOK_COL.get(look, DEFAULT_OBS)
		pts = poly_of(o)
		if look == "tree":
			circle(o["center"][0], o["center"][1], 2.4, fill + (255,), line + (255,), 1)
			continue
		if look in ("bunker", "pillbox"):
			poly(pts, fill + (255,), line + (255,), 2)
			continue
		poly(pts, fill + (255,), line + (255,), 1)
		if look == "tank_traps":
			c = o["center"]
			for k in (-1, 0, 1):
				cx, cy = P(c[0] + k * 1.6, c[1])
				r = 0.9 * sc * SS
				d.line((cx - r, cy - r, cx + r, cy + r), fill=(30, 30, 30, 255), width=SS)
				d.line((cx - r, cy + r, cx + r, cy - r), fill=(30, 30, 30, 255), width=SS)
		if look in ("observation", "supply", "repair", "depot", "hq"):
			c = o["center"] if "center" in o else None
			if c:
				ch = {"observation": "O", "supply": "$", "repair": "+", "depot": "D", "hq": "HQ"}[look]
				text(*to_px(*c), ch, size=9 if look != "hq" else 11, fill=(255, 255, 255), bold=True, plate=False)

	# objective rings (translucent layer)
	ov = Image.new("RGBA", im.size, (0, 0, 0, 0))
	od = ImageDraw.Draw(ov)
	for ob in m.get("objectives", []):
		col = TEAM_COL.get(ob.get("team"), GOLD)
		cx, cy = P(*ob["pos"])
		r = ob["radius_m"] * sc * SS
		od.ellipse((cx - r, cy - r, cx + r, cy + r), fill=col + (34,), outline=col + (255,), width=3 * SS)
	im = Image.alpha_composite(im, ov)
	d = ImageDraw.Draw(im)

	# objective labels
	for ob in m.get("objectives", []):
		col = TEAM_COL.get(ob.get("team"), GOLD)
		small = ob["radius_m"] <= 10
		label = ob["label"] if small else "%s  r%g" % (ob["label"], ob["radius_m"])
		if ob["kind"] == "repair" and ob.get("heal_frac_s"):
			label += "  heal %g/s" % ob["heal_frac_s"]
		px, py = to_px(*ob["pos"])
		if small:
			text(px, py + ob["radius_m"] * sc + 8, label, size=8.5, fill=tuple(int(c * 0.7) for c in col), plate=True)
		else:
			# put the label on the side away from the objective's own building / tower
			side = -1.0
			for o in m["obstacles"]:
				if o.get("look") in ("depot", "supply", "repair", "observation") and "center" in o:
					dx, dz = o["center"][0] - ob["pos"][0], o["center"][1] - ob["pos"][1]
					if math.hypot(dx, dz) < ob["radius_m"] and dz < -3:
						side = 1.0
			text(px, py + side * ob["radius_m"] * sc * 0.5, label, size=11, fill=tuple(int(c * 0.65) for c in col),
				bold=True)

	# lane names
	for ln in m.get("lanes", []):
		pts = ln["points"]
		segs = [(math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]), i) for i in range(len(pts) - 1)]
		_, i = max(segs)
		f = 0.5
		cx = (pts[i][0] + pts[i + 1][0]) / 2
		if len(pts) == 2 or abs(cx) < 40:
			f = 0.38  # keep the name off the bridge and the start arrows
		a, b = pts[i], pts[i + 1]
		px, py = to_px(a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f)
		text(px, py, ln["name"], size=12, bold=True, fill=(90, 76, 40))

	# starts
	scen = list(m["starts"].keys())
	for si, name in enumerate(scen):
		for s in m["starts"][name]:
			col = TEAM_COL[s["team"]]
			x, z = s["pos"]
			h = math.radians(s["heading_deg"])
			fwd = (math.sin(h), -math.cos(h))
			rgt = (math.cos(h), math.sin(h))
			tip = (x + fwd[0] * 5, z + fwd[1] * 5)
			bl = (x - fwd[0] * 3 + rgt[0] * 2.2, z - fwd[1] * 3 + rgt[1] * 2.2)
			br = (x - fwd[0] * 3 - rgt[0] * 2.2, z - fwd[1] * 3 - rgt[1] * 2.2)
			if sc >= 2:
				pass
			d.polygon([P(*tip), P(*bl), P(*br)], fill=col + (255,), outline=(255, 255, 255, 255))
			px, py = to_px(x, z)
			text(px, py + 12 + si * 11, name, size=8.5, fill=col, bold=True, plate=True)

	# frame, axis labels
	d.rectangle((P(x0, z0), P(x1, z1)), outline=(90, 100, 80, 255), width=2 * SS)
	gx = math.ceil(x0 / 100.0) * 100
	while gx <= x1:
		text(*to_px(gx, z0), "%d" % gx, size=9, plate=False, fill=(90, 100, 80), anchor="mb")
		gx += 100
	gz = math.ceil(z0 / 100.0) * 100
	while gz <= z1:
		px, py = to_px(x0, gz)
		text(px - 5, py, "%d" % gz, size=9, plate=False, fill=(90, 100, 80), anchor="rm")
		gz += 100

	# title, scale bar, legend
	d.text((left * SS, 16 * SS), "%s  -  %s" % (m["id"], m["name"]), font=font(20, True), fill=INK)
	counts = "%.0f x %.0f m  |  %d obstacles, %d objectives, %d lanes  |  %.1f px/m, grid 50 m  |  N up (-z)" % (
		width_m, height_m, len(m["obstacles"]), len(m.get("objectives", [])), len(m.get("lanes", [])), sc)
	d.text((left * SS, 46 * SS), counts, font=font(12), fill=(90, 100, 80))
	sbx, sby = left, top + maph + 34
	d.line([(sbx * SS, sby * SS), ((sbx + 100 * sc) * SS, sby * SS)], fill=INK, width=3 * SS)
	for xx in (sbx, sbx + 100 * sc):
		d.line([(xx * SS, (sby - 5) * SS), (xx * SS, (sby + 5) * SS)], fill=INK, width=2 * SS)
	d.text(((sbx + 50 * sc) * SS, (sby - 8) * SS), "100 m", font=font(11, True), fill=INK, anchor="mb")
	lx = sbx + 100 * sc + 40
	legend = [("hq", "HQ"), ("depot", "depot"), ("bunker", "bunker"), ("pillbox", "pillbox"), ("supply", "supply"),
		("repair", "repair"), ("observation", "observation"), ("house", "house"), ("barn", "barn"),
		("tree", "tree"), ("hedge", "hedge"), ("wall", "wall"), ("sandbags", "sandbags"), ("rock", "cliff / rock"),
		("river", "water")]
	ly = sby - 4
	for look, name in legend:
		fill, line = LOOK_COL[look]
		d.rectangle((lx * SS, ly * SS, (lx + 10) * SS, (ly + 10) * SS), fill=fill + (255,), outline=line + (255,))
		d.text(((lx + 14) * SS, (ly + 5) * SS), name, font=font(10), fill=INK, anchor="lm")
		lx += 14 + len(name) * 6.2 + 12
		if lx > W - 80:
			lx = sbx + 100 * sc + 40
			ly += 16
	for i, (col, name) in enumerate(((BLUE, "team 0"), (RED, "team 1"), (GOLD, "neutral"))):
		cx = W - 330 + i * 100
		d.ellipse(((cx) * SS, (36) * SS, (cx + 14) * SS, (50) * SS), outline=col + (255,), width=3 * SS)
		d.text(((cx + 20) * SS, 43 * SS), name, font=font(11), fill=INK, anchor="lm")

	out = im.convert("RGB").resize((W, H), Image.LANCZOS)
	Path(out_path).parent.mkdir(parents=True, exist_ok=True)
	out.save(out_path)


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("map_json")
	ap.add_argument("out_png")
	ap.add_argument("--scale", type=float, default=None, help="pixels per metre (default 1800 / map width)")
	a = ap.parse_args()
	render(a.map_json, a.out_png, a.scale)
	print("wrote", a.out_png)


if __name__ == "__main__":
	main()
