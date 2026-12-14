#!/usr/bin/env python3
"""Render a route-drive result (tools/route_drive.sh, JSON) as a top-down PNG trace map (Pillow, own work).

Usage: python3 tools/route_drive_render.py <result.json> <out.png> [--scale PX_PER_M] [--map map.json]

The map (the result's `map_file`, or --map) is drawn like tools/maps/render_map.py draws it (imported, not edited), muted: obstacles grey (low lighter), breakable
trees / fences pale green, water blue, ground decals faint. Each driven trace is a line: green = the case passed, red = it failed; a collision is a red X, a stall an
orange ring, the route id is written at the start of its path. North (-z) is up, east (+x) is right.
"""

import argparse
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "maps"))
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
import render_map  # noqa: E402

GREEN, RED, ORANGE = (30, 150, 60), (200, 40, 40), (240, 140, 20)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf"


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("result")
	ap.add_argument("out")
	ap.add_argument("--scale", type=float, default=2.0)
	ap.add_argument("--map")
	args = ap.parse_args()
	res = json.load(open(args.result))
	map_path = args.map or res["map_file"]
	m = json.load(open(map_path))
	lo, hi = m["bounds"]["min"], m["bounds"]["max"]
	s = args.scale
	pad = 20
	w, h = int((hi[0] - lo[0]) * s) + 2 * pad, int((hi[1] - lo[1]) * s) + 2 * pad + 40
	img = Image.new("RGB", (w, h), (236, 238, 228))
	d = ImageDraw.Draw(img, "RGBA")

	def px(p):
		return (pad + (p[0] - lo[0]) * s, pad + (p[1] - lo[1]) * s)

	small = ImageFont.truetype(FONT % "", 11)
	bold = ImageFont.truetype(FONT % "-Bold", 13)
	for g in m.get("ground", []):
		col = {"road_main": (210, 196, 150), "road": (214, 202, 160), "street": (208, 196, 160)}.get(g["look"], (226, 226, 206))
		d.polygon([px(p) for p in render_map.poly_of(g)], fill=col + (255,))
	for o in m["obstacles"]:
		pts = [px(p) for p in render_map.poly_of(o)]
		if o.get("terrain") == "water":
			d.polygon(pts, fill=(150, 190, 225, 255))
		elif "breakable" in o and o["breakable"]["kind"] in ("tree", "fence"):
			d.polygon(pts, fill=(170, 210, 150, 255))
		elif o.get("height") == "low":
			d.polygon(pts, fill=(190, 190, 188, 255), outline=(150, 150, 148, 255))
		else:
			d.polygon(pts, fill=(120, 120, 118, 255), outline=(70, 70, 68, 255))
	labelled = set()
	for c in res["cases"]:
		col = GREEN if c["ok"] else RED
		for tr in c["traces"]:
			if len(tr) > 1:
				d.line([px(p) for p in tr], fill=col + (200,), width=2 if c["case"] != "pass" else 1)
		if c["route"] not in labelled and c["path"]:
			labelled.add(c["route"])
			x, y = px(c["path"][0])
			d.text((x + 4, y - 14), c["route"] + (" [single-track]" if c.get("single_track") else ""), fill=(20, 20, 20, 255), font=bold)
		for k in c["collisions"]:
			x, y = px(k["pos"])
			d.line([(x - 5, y - 5), (x + 5, y + 5)], fill=RED + (255,), width=3)
			d.line([(x - 5, y + 5), (x + 5, y - 5)], fill=RED + (255,), width=3)
		for st in c["stalls"]:
			x, y = px(st["pos"])
			d.ellipse([x - 7, y - 7, x + 7, y + 7], outline=ORANGE + (255,), width=3)
		if not c["ok"] and not c["collisions"] and not c["stalls"] and c["traces"] and c["traces"][0]:
			x, y = px(c["traces"][0][-1])   # failed without a mark (no path, out of time): its last point
			d.ellipse([x - 5, y - 5, x + 5, y + 5], outline=RED + (255,), width=2)
	sm = res["summary"]
	ex = sm.get("extra", {"cases": 0})
	if ex["cases"]:
		d.text((pad, h - 18), "extras outside the baseline set: %d/%d pass, %d fail" % (ex["passed"], ex["cases"], ex["failed"]), fill=(20, 20, 20, 255), font=small)
	d.text((pad, h - 34), "%s  |  %d/%d pass, %d fail (%d on designed single-track lanes)  |  green = pass, red = fail, X = collision, ring = stall  |  hulls %s / %s%s" % (
		res["map"], sm["passed"], sm.get("baseline_total", sm["cases"]), sm["failed"], sm.get("failed_single_track", 0), res["hulls"]["wide"], res["hulls"]["long"], "  |  endpoints only (planned)" if res["endpoints_only"] else ""),
		fill=(20, 20, 20, 255), font=small)
	img.save(args.out)
	print("wrote", args.out)


if __name__ == "__main__":
	main()
