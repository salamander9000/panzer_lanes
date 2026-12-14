#!/usr/bin/env python3
"""Plan renders of lanes_03 round 2 (task island-villages, 2026-12-14): the road hierarchy and the continuous drive routes.

    python3 tools/maps/render_r2.py [--out DIR] [--only 10,11]

10_plan_old_vs_new.png (today = origin/main, new = data/maps/lanes_03.json, one scale, callouts, numbers) and 11_plan_new.png (legend: road_main / road /
street / path, cover masses, villages, routes with widths). At most 3440 x 1440 px. Reads the plan sidecar design/proposals/maps/lanes_03.plan.json.
"""

import argparse
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import render_map as rm  # noqa: E402
import render_villages as RV  # noqa: E402
from render_villages import Canvas, SS, fnt, INK  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
WIN = (-450, -230, 450, 230)
ROUTE_COL = {"gate_to_gate": (200, 40, 40), "north_south": (30, 90, 210), "lane_entry": (200, 110, 20), "village": (130, 40, 160)}


def corridor_poly(pts, half):
	"""Polygon of the band of half width `half` round a polyline (offset normals at every sample)."""
	smp = [pts[0]]
	for a, c in zip(pts, pts[1:]):
		ln = math.hypot(c[0] - a[0], c[1] - a[1])
		k = max(1, int(ln / 5.0))
		for j in range(1, k + 1):
			smp.append((a[0] + (c[0] - a[0]) * j / k, a[1] + (c[1] - a[1]) * j / k))
	left, right = [], []
	for i, p in enumerate(smp):
		a, c = smp[max(0, i - 1)], smp[min(len(smp) - 1, i + 1)]
		dx, dz = c[0] - a[0], c[1] - a[1]
		ln = math.hypot(dx, dz) or 1.0
		nx, nz = -dz / ln, dx / ln
		left.append((p[0] + nx * half, p[1] + nz * half))
		right.append((p[0] - nx * half, p[1] - nz * half))
	return left + list(reversed(right))


def overlay(cv, polys, fill):
	"""Translucent polygons on a separate layer, composited onto the canvas."""
	ov = Image.new("RGBA", cv.im.size, (0, 0, 0, 0))
	d = ImageDraw.Draw(ov)
	for pts in polys:
		d.polygon([cv.P(*p) for p in pts], fill=fill)
	cv.im = Image.alpha_composite(cv.im, ov)
	cv.d = ImageDraw.Draw(cv.im)


def draw_net(cv, side, corridors=True, labels=True):
	"""Corridors (translucent), centre lines (dashed, per kind), junction discs, painted-road legend marks from the plan sidecar."""
	roads = side["roads"]
	if corridors:
		overlay(cv, [corridor_poly([tuple(p) for p in r["points"]], r["clear_width_m"] / 2.0) for r in roads.values()], (255, 255, 255, 70))
	for r in roads.values():
		cv.line([tuple(p) for p in r["points"]], ROUTE_COL[r["kind"]] + (255,), 2.2, dash=7)
	for x, z, rad in side["junctions"]:
		cv.circle(x, z, rad, None, (30, 30, 30, 200), 1.2)
	for lid, r in side["road_links"].items():
		cv.line([tuple(p) for p in r["points"]], (120, 80, 30, 255), 1.6, dash=5)
	for d in side["drive_routes"]:
		if d["kind"] == "village":
			cv.line([tuple(p) for p in d["points"]], ROUTE_COL["village"] + (255,), 1.6, dash=4)


def stats(m):
	"""(counts by kind, obstacles, ground by look)."""
	import collections

	def kind(o):
		i, look = o["id"], o.get("look")
		if i.startswith(("forest_flank", "forest_corner", "forest_loop")):
			return "flank-track walls / corners / loops (skeleton)"
		if look in ("forest", "tree") and o["kind"] == "poly":
			return "forest blocks (interior)"
		if i.startswith("isl_"):
			return "cliff islands / masses"
		if i.startswith(("rock_street", "rock_auth")):
			return "rock outcrops (sight / authored)"
		if i.startswith(("rock_cover", "rock_flank")):
			return "rocks at flank track"
		if look == "tank_traps":
			return "hulks / tank traps"
		if look == "ruin":
			return "ruins"
		if look == "wall":
			return "walls"
		if look == "tree":
			return "lone trees"
		if look in ("house", "barn"):
			return "houses / barns"
		return None
	c = collections.Counter(kind(o) for o in m["obstacles"])
	c.pop(None, None)
	return c


def render_compare(old, new, side, out):
	sc = 1.85
	pw = int(900 * sc)
	gap = 30
	W = pw * 2 + gap + 60
	H = 1330
	big = Canvas((0, 0, 1, 1), 1.0)
	big.im = Image.new("RGBA", (W * SS, H * SS), (236, 238, 224, 255))
	big.d = ImageDraw.Draw(big.im)
	for k, (m, name) in enumerate(((old, "today (origin/main)"), (new, "round 2: roads + a few big masses"))):
		cv = Canvas(WIN, sc)
		RV.draw_map(cv, m)
		RV.draw_ruins(cv, m)
		if k == 1:
			draw_net(cv, side)
			for x in (-72, 0, 72):
				cv.text(x, -112 if x else -92, "N-S %d" % x if x else "N-S crossing x 0", size=11, bold=True, fill=(20, 60, 160))
			cv.text(-150, 12, "cross-map road z 0: clear 32 m, painted 16 m, no curve < 40 m", size=12, bold=True, fill=(160, 30, 30))
			cv.text(-250, -45, "lane legs R 45 m", size=10, bold=True, fill=(150, 80, 10))
			cv.text(0, -148, "north village", size=11, bold=True, fill=(110, 40, 140))
			cv.text(0, 148, "south village", size=11, bold=True, fill=(110, 40, 140))
			cv.text(150, -60, "big cover masses between corridors", size=11, bold=True, fill=(20, 90, 30))
			cv.text(103, 0, "band centre island removed: M passes the inner pillboxes (43 m)", size=10, bold=True, fill=(160, 30, 30), plate=True)
		else:
			cv.text(-120, -35, "rock fingers / wedges / hulks / small ruins", size=11, bold=True, fill=(170, 30, 20))
			cv.text(150, 40, "cramped web: nowhere to drive straight", size=11, bold=True, fill=(170, 30, 20))
			cv.text(0, 148, "empty ground above and below the lanes", size=11, bold=True, fill=(170, 30, 20))
		cv.d.rectangle((cv.P(*WIN[:2]), cv.P(*WIN[2:])), outline=(90, 100, 80, 255), width=2 * SS)
		img = cv.im.convert("RGBA")
		x0 = 30 + k * (pw + gap)
		big.im.paste(img, (int(x0 * SS), 100 * SS))
		big.d.text((x0 * SS, 64 * SS), name, font=fnt(20, True), fill=INK)
	big.d.text((30 * SS, 14 * SS), "lanes_03: today vs round 2 (David 2026-12-14: real roads, an open middle, villages with character)", font=fnt(24, True), fill=INK)
	y = 100 + int(460 * sc) + 14
	co, cn = stats(old), stats(new)
	big.d.text((30 * SS, y * SS), "Obstacles removed / kept (obstacle count %d -> %d, ground decals %d -> %d)" % (len(old["obstacles"]), len(new["obstacles"]), len(old["ground"]), len(new["ground"])), font=fnt(14, True), fill=(40, 90, 40))
	yy = y + 24
	for kname in sorted(set(co) | set(cn)):
		big.d.text((30 * SS, yy * SS), kname, font=fnt(12), fill=INK)
		big.d.text((430 * SS, yy * SS), "%d" % co[kname], font=fnt(12), fill=(170, 30, 20))
		big.d.text((480 * SS, yy * SS), "%d" % cn[kname], font=fnt(12, True), fill=(20, 90, 30))
		yy += 16
	x2 = 760
	big.d.text((x2 * SS, y * SS), "Roads (plan sidecar `roads`, `drive_routes`)", font=fnt(14, True), fill=(40, 90, 40))
	yy = y + 24
	for rid, r in sorted(side["roads"].items()):
		length = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(r["points"], r["points"][1:]))
		big.d.text((x2 * SS, yy * SS), "%-18s %-12s %4.0f m long, clear %2.0f m, painted %2.0f m" % (rid, r["kind"], length, r["clear_width_m"], r["paint_m"]), font=fnt(12), fill=INK)
		yy += 16
	out_im = big.im.convert("RGB").resize((W, H), Image.LANCZOS)
	Path(out).parent.mkdir(parents=True, exist_ok=True)
	out_im.save(out)


def render_plan(new, side, nums, out):
	sc = 2.6
	cv = Canvas(WIN, sc, margin=(40, 80, 1060, 70))
	RV.draw_map(cv, new)
	RV.draw_ruins(cv, new)
	draw_net(cv, side)
	cv.d.rectangle((cv.P(*WIN[:2]), cv.P(*WIN[2:])), outline=(90, 100, 80, 255), width=2 * SS)
	for m_ in side["cover_masses"]:
		if not m_.get("band"):
			cv.text(m_["pos"][0], m_["pos"][1], m_["kind"], size=9, bold=True, plate=False, fill=(255, 255, 255))
	RV.header(cv, "lanes_03 round 2: roads with hierarchy, a few big cover masses, two village pockets", "900 x 460 m, 2.6 px/m; prototype for David's review (branch task/island-villages)")
	x0 = cv.ml + cv.w + 24
	y = 90
	y = RV.panel_text(cv, x0, y, [("Legend", "h")], 13)
	items = [("road_main", "road_main: cross-map road, legs, N-S crossings (painted 16 m)"), ("road", "road: village links, flank connectors (9 m)"),
		("street", "street / path / yard / garden: village ground (V)"), ("cliff", "cliff mass / band cliff"), ("forest", "forest mass"), ("house", "house / barn (breakable)"),
		("wall_b", "wall span (breakable)"), ("rt_gg", "drive route: cross-map road (clear 32 m)"), ("rt_ns", "drive route: north-south crossing (clear 28 m)"),
		("rt_le", "drive route: lane leg / village link"), ("rt_vi", "drive route: village street"), ("corr", "clear corridor (nothing solid inside)"), ("junc", "junction disc 35 m (free)")]
	for kind, label in items:
		cy = y + 6
		if kind in ("road_main", "road", "street"):
			col = rm.GROUND_COL[kind]
			cv.d.rectangle((x0 * SS, (cy - 4) * SS, (x0 + 18) * SS, (cy + 4) * SS), fill=col + (255,), outline=(120, 110, 90, 255))
		elif kind.startswith("rt_"):
			col = {"rt_gg": ROUTE_COL["gate_to_gate"], "rt_ns": ROUTE_COL["north_south"], "rt_le": ROUTE_COL["lane_entry"], "rt_vi": ROUTE_COL["village"]}[kind]
			cv.d.line((x0 * SS, cy * SS, (x0 + 18) * SS, cy * SS), fill=col + (255,), width=2 * SS)
		elif kind == "corr":
			cv.d.rectangle((x0 * SS, (cy - 5) * SS, (x0 + 18) * SS, (cy + 5) * SS), fill=(255, 255, 255, 200), outline=(150, 150, 150, 255))
		elif kind == "junc":
			cv.d.ellipse((x0 * SS, (cy - 6) * SS, (x0 + 12) * SS, (cy + 6) * SS), outline=(30, 30, 30, 255), width=SS)
		else:
			RV.legend_item(cv, x0, cy, kind, "")
		cv.d.text(((x0 + 28) * SS, cy * SS), label, font=fnt(12), fill=INK, anchor="lm")
		y += 22
	y += 10
	y = RV.panel_text(cv, x0, y, [("Drive routes (plan sidecar)", "h")], 13)
	for d in side["drive_routes"]:
		if d["kind"] == "village":
			continue
		length = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(d["points"], d["points"][1:]))
		y = RV.panel_text(cv, x0, y, [("%-34s %4.0f m  width %.0f" % (d["id"], length, d["width_m"]), None)], 11, 15)
	y += 8
	rd = nums["v2"]["roads"]
	y = RV.panel_text(cv, x0, y, [("Checks as built", "h"), ("min curve radius (legs): %.0f m (>= 40)" % min(v for k, v in rd["radius"].items() if v < 9000), None),
		("junction discs (min free radius): %.1f m (>= 17.5)" % min(rd["junctions"].values()), None),
		("corridor, nearest solid to the centre lines: %.1f m" % min(v["clear_half_m"] for k, v in rd["corridor"].items() if not k.startswith("link")), None)], 12, 17)
	fa = nums["fairness"]
	y += 8
	y = RV.panel_text(cv, x0, y, [("Fairness west / east (10 %)", "h")] + [("%s: %s / %s" % (k, fa[k]["west"], fa[k]["east"]), None) for k in ("crossing_best_s", "crossing_mean_s", "openings_lane_n", "cover40_depot_1") if k in fa], 12, 17)
	cv.finish(out)


def main():
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--old", default="git:origin/main:data/maps/lanes_03.json")
	ap.add_argument("--map", default=str(REPO / "data" / "maps" / "lanes_03.json"))
	ap.add_argument("--plan", default=str(REPO / "design" / "proposals" / "maps" / "lanes_03.plan.json"))
	ap.add_argument("--numbers", default=str(REPO / "design" / "proposals" / "maps" / "numbers_lanes_03.json"))
	ap.add_argument("--out", default="/data/panzer_lanes/review/island_villages_2026-12-14")
	ap.add_argument("--only", default="10,11")
	a = ap.parse_args()
	new = RV.load_map(a.map)
	old = RV.load_map(a.old)
	side = json.loads(Path(a.plan).read_text())
	nums = json.loads(Path(a.numbers).read_text())
	out = Path(a.out)
	only = set(a.only.split(","))
	if "10" in only:
		render_compare(old, new, side, out / "10_plan_old_vs_new.png")
	if "11" in only:
		render_plan(new, side, nums, out / "11_plan_new.png")
	print("wrote renders into", out)


if __name__ == "__main__":
	main()
