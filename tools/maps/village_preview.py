#!/usr/bin/env python3
"""Standalone plan preview of one lanes_03 village (task island-villages round 2; own work, Pillow).

    python3 tools/maps/village_preview.py n [--out /tmp/opencode/vil/n.png] [--scale 8] [--context data/maps/lanes_03.json] [--no-context] [--no-checks]

Renders village `n` / `s` alone in the WORLD frame (z labels are world z; the south village has the lane at the top): pocket outline, the lane, the map's other obstacles
around it (from the context map; those inside the pocket are dropped, M clears them), ground decals, pieces by role with door ticks, remnant boxes,
drive strips and their free ends, streets with the clearance of the corridor (green = enough, red = too tight), entries, drive routes. Then runs the
village checks (`lanes_03_villages.checks`) on that small map and prints the problems; exit 1 when there are some.
"""

import argparse
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_maps as gm  # noqa: E402
import lanes_03_villages as VL  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SS = 2
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf"
GROUND_COL = {"field": (214, 222, 170), "garden": (178, 200, 128), "yard": (222, 206, 168), "path": (196, 168, 120), "street": (206, 200, 186),
	"village": (222, 206, 168), "road": (200, 180, 140)}
LOOK_COL = {"house": ((196, 120, 96), (92, 48, 38)), "barn": ((170, 132, 84), (84, 60, 34)), "wall": ((150, 150, 146), (70, 70, 68)), "fence": ((150, 110, 70), (90, 60, 30)),
	"hedge": ((70, 120, 60), (36, 78, 34)), "ruin": ((150, 140, 128), (70, 64, 58)), "tree": ((110, 170, 90), (50, 110, 50)), "forest": ((120, 150, 100), (70, 100, 60)),
	"rock": ((120, 116, 108), (60, 56, 50)), "pillbox": ((60, 60, 70), (20, 20, 30))}


def fnt(size, bold=False):
	return ImageFont.truetype(FONT % ("-Bold" if bold else ""), int(size * SS))


def build_map(tag, context_path, use_context=True):
	"""(map dict in world coordinates, realised village, dropped context ids)."""
	R = VL.realise(tag)
	m = {"id": "preview", "bounds": {"min": [-450, -230], "max": [450, 230]}, "lanes": [], "ground": [], "obstacles": [], "objectives": []}
	dropped = []
	pk = [tuple(q) for q in VL.pocket(tag)["poly"]]
	if use_context and Path(context_path).exists():
		ctx = json.loads(Path(context_path).read_text())
		m["lanes"] = ctx["lanes"]
		for o in ctx["obstacles"]:
			if o["id"].startswith("vil_"):
				continue
			po = gm.poly_of(o)
			pts = []
			for i in range(len(po)):
				a, b = po[i], po[(i + 1) % len(po)]
				n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 2.0))
				pts += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)]
			pts.append(((sum(q[0] for q in po) / len(po)), (sum(q[1] for q in po) / len(po))))
			if any(VL.inside(pk, p) for p in pts):
				dropped.append(o["id"])
				continue
			m["obstacles"].append(o)
		m["ground"] = [g for g in ctx["ground"] if not g["id"].startswith("vil_")]
	else:
		m["lanes"] = [{"id": "lane_north", "width_m": 12, "points": [list(VL.tf(tag, p)) for p in VL.LANE_N]}]
	for o in R["obstacles"]:
		d = {"id": o["id"], "kind": "box", "center": list(o["c"]), "size": list(o["size"]), "heading_deg": o["h"], "look": o["look"], "height": o["height"], "height_m": o["height_m"]}
		if "breakable" in o:
			d["breakable"] = o["breakable"]
		m["obstacles"].append(d)
	for t in R["info"]["trees_spec"]:
		m["obstacles"].append({"id": t["id"], "kind": "box", "center": list(t["c"]), "size": [2.0, 2.0], "heading_deg": 0.0, "look": "tree", "height": "high", "height_m": 10.0,
			"breakable": {"kind": "tree"}})
	for g in R["grounds"]:
		m["ground"].append({"id": g["id"], "kind": "box", "look": g["look"], "center": list(g["c"]), "size": list(g["size"]), "heading_deg": g["h"]})
	return m, R, dropped


class Canvas:
	def __init__(self, win, scale, margin_r=0):
		self.win, self.sc = win, scale
		self.w = int((win[2] - win[0]) * scale)
		self.h = int((win[3] - win[1]) * scale)
		self.mr = margin_r
		self.im = Image.new("RGBA", ((self.w + margin_r) * SS, self.h * SS), (232, 236, 222, 255))
		self.d = ImageDraw.Draw(self.im)

	def P(self, p):
		return ((p[0] - self.win[0]) * self.sc * SS, (p[1] - self.win[1]) * self.sc * SS)

	def poly(self, pts, fill=None, outline=None, width=1.0):
		q = [self.P(p) for p in pts]
		if fill:
			self.d.polygon(q, fill=fill)
		if outline:
			self.d.line(q + [q[0]], fill=outline, width=max(1, int(width * SS)), joint="curve")

	def line(self, pts, fill, width=1.0, dash=0.0):
		q = [self.P(p) for p in pts]
		if not dash:
			self.d.line(q, fill=fill, width=max(1, int(width * SS)), joint="curve")
			return
		for a, b in zip(q, q[1:]):
			ln = math.hypot(b[0] - a[0], b[1] - a[1])
			n = int(ln / (dash * self.sc * SS))
			for k in range(0, n, 2):
				t0, t1 = k / max(1, n), min(1.0, (k + 1) / max(1, n))
				self.d.line([(a[0] + (b[0] - a[0]) * t0, a[1] + (b[1] - a[1]) * t0), (a[0] + (b[0] - a[0]) * t1, a[1] + (b[1] - a[1]) * t1)], fill=fill, width=max(1, int(width * SS)))

	def dot(self, p, r, fill, outline=None):
		x, y = self.P(p)
		r *= SS
		self.d.ellipse([x - r, y - r, x + r, y + r], fill=fill, outline=outline)

	def text(self, p, s, size=9, fill=(30, 30, 30), bold=False, anchor="mm"):
		self.d.text(self.P(p), s, font=fnt(size, bold), fill=fill, anchor=anchor)


def render(tag, m, R, dropped, problems, out, scale):
	T = lambda p: (p[0], p[1])  # world frame (the south village is drawn as it stands in the world: lane at the top, flank track at the bottom)
	info = R["info"]
	pk = [T(p) for p in VL.pocket(tag)["poly"]]
	win = (-118, -196, 112, -84) if tag == "n" else (-112, 84, 118, 196)
	cv = Canvas(win, scale, margin_r=int(scale * 0))
	d = cv.d
	# context + lane
	for ln in m["lanes"]:
		if ln["id"] != ("lane_south" if VL.LAYOUTS[tag] else "lane_north"):
			continue
		pts = [T(p) for p in ln["points"]]
		cv.line(pts, (190, 168, 124), ln["width_m"] * scale)
		cv.line(pts, (150, 130, 90), 0.4 * scale)
	for g in m["ground"]:
		if g["id"].startswith("vil_") or g["look"] not in GROUND_COL:
			continue
		if "center" not in g:
			if g.get("points"):
				cv.poly([T(p) for p in g["points"]], fill=GROUND_COL[g["look"]])
			continue
		cv.poly([T(p) for p in gm.poly_of(dict(g, kind="box"))], fill=GROUND_COL[g["look"]])
	for g in sorted(R["grounds"], key=lambda g_: ["field", "garden", "yard", "path", "street"].index(g_["look"])):
		cv.poly([T(p) for p in gm.box_poly(g["c"], g["size"], g["h"])], fill=GROUND_COL[g["look"]])
	cv.poly(pk, outline=(60, 80, 200), width=1.2)
	for o in m["obstacles"]:
		if o["id"].startswith("vil_"):
			continue
		po = [T(p) for p in gm.poly_of(o)]
		if min(p[0] for p in po) > win[2] or max(p[0] for p in po) < win[0] or min(p[1] for p in po) > win[3] or max(p[1] for p in po) < win[1]:
			continue
		col = LOOK_COL.get(o.get("look"), LOOK_COL["rock"])
		cv.poly(po, fill=col[0], outline=col[1], width=0.8)
	# village obstacles
	mine = [o for o in m["obstacles"] if o["id"].startswith("vil_%s_" % tag)]
	for o in mine:
		po = [T(p) for p in gm.poly_of(o)]
		col = LOOK_COL.get(o["look"], LOOK_COL["rock"])
		if o["look"] == "tree":
			cv.dot(T(o["center"]), 1.2 * scale, col[0], col[1])
			continue
		cv.poly(po, fill=col[0], outline=col[1], width=0.9 if o["look"] != "fence" else 0.5)
		br = o.get("breakable", {})
		if br.get("kind") == "house":
			for r in br["remnant"]:
				cv.poly([T(p) for p in gm.box_poly(r["center"], r["size"], r["heading_deg"])], fill=(70, 48, 40), outline=(30, 20, 20), width=0.6)
			strip, ends = VL.strip_of(o)
			cv.poly([T(p) for p in strip], outline=(40, 90, 220), width=0.5)
			for e in ends:
				cv.line([T(p) for p in e] + [T(e[0])], (70, 130, 235), 0.5, dash=1.0)
			# door tick: the facade on local +Z = opposite of the box forward
			hh = o["heading_deg"]
			dc = (hh + 180.0)
			v = VL.dirv(dc)
			w_, d_ = o["size"]
			c = o["center"]
			p0 = (c[0] + v[0] * d_ / 2.0, c[1] + v[1] * d_ / 2.0)
			side = (-v[1], v[0])
			a = (p0[0] - side[0] * 1.8, p0[1] - side[1] * 1.8)
			b = (p0[0] + side[0] * 1.8, p0[1] + side[1] * 1.8)
			cv.line([T(a), T(b)], (255, 150, 0), 2.6)
			cv.line([T(p0), T((p0[0] + v[0] * 3.0, p0[1] + v[1] * 3.0))], (255, 150, 0), 1.0)
			tag_id = o["id"].split("_", 2)[2]
			cv.text(T(c), tag_id, 8, (255, 255, 255), True)
		elif o["look"] in ("barn", "ruin"):
			cv.text(T(o["center"]), o["id"].split("_", 2)[2], 7, (255, 255, 255), True)
	# streets and clearance
	polys = VL.solid_polys(m)
	for s in info["streets"]:
		pts = [tuple(p) for p in s["points"]]
		cv.line([T(p) for p in pts], (120, 120, 120), 0.5, dash=1.5)
		for q, cl, oid in VL.street_clearance(polys, pts, 2.0):
			cv.dot(T(q), 0.35 * scale / 3.0 + 0.8, (40, 170, 70) if cl >= s["clear_m"] else (230, 40, 40))
		mid = pts[len(pts) // 2]
		cv.text(T((mid[0], mid[1] - 1.5)), "%s %g/%g" % (s["id"], s["width_m"], s["clear_m"]), 7, (50, 50, 50))
	for r in info["drive_routes"]:
		cv.line([T(tuple(p)) for p in r["points"]], (200, 60, 160), 0.7)
	for dr in info["dressing"]:
		q = tuple(dr["center"])
		cv.poly([T((q[0] - 1.0, q[1])), T((q[0], q[1] - 1.0)), T((q[0] + 1.0, q[1])), T((q[0], q[1] + 1.0))], fill=(90, 160, 220), outline=(20, 60, 120), width=0.6)
		cv.text(T((q[0], q[1] + 2.2)), dr["prop"][3:8], 6, (20, 60, 120))
	for e in info["entries"]:
		p = tuple(e["point"])
		v = VL.dirv(e["dir_deg"])
		col = (220, 120, 0) if e["side"] == "lane" else (0, 130, 150)
		cv.dot(T(p), 1.3 * scale / 3.0 + 2.0, col, (0, 0, 0))
		cv.line([T(p), T((p[0] + v[0] * 9, p[1] + v[1] * 9))], col, 1.8)
		cv.text(T((p[0] - v[0] * 3.5, p[1] - v[1] * 3.5 - 1.0)), e["id"], 9, col, True)
	# header
	cv.d.rectangle([0, 0, cv.w * SS, 22 * SS], fill=(250, 250, 244, 235))
	cv.d.text((6 * SS, 11 * SS), "village %s: %s   pieces %d  runs (wall/fence/hedge) %d/%d/%d  trees %d   problems %d" % (
		tag, info["name"], len(info["houses"]) + len(info["ruins"]) + len(info["solid_pieces"]), len(info["walls"]), len(info["fences"]), len(info["hedges"]), len(info["trees_spec"]), len(problems)),
		font=fnt(10, True), fill=(20, 20, 20), anchor="lm")
	y = 28
	for pb in problems[:14]:
		cv.d.text((6 * SS, y * SS), pb[:150], font=fnt(8), fill=(190, 20, 20), anchor="lm")
		y += 11
	# axis ticks
	for x in range(-100, 111, 20):
		cv.text((x, win[3] - 3), str(x), 7, (90, 90, 90))
	for z in range(int(win[1]) + 6, int(win[3]), 10):
		cv.text((win[0] + 4, z), str(z), 7, (90, 90, 90))
	im = cv.im.resize((cv.im.width // SS, cv.im.height // SS), Image.LANCZOS).convert("RGB")
	Path(out).parent.mkdir(parents=True, exist_ok=True)
	im.save(out)


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("tag", choices=["n", "s"])
	ap.add_argument("--out", default="/tmp/opencode/vil/%s.png")
	ap.add_argument("--scale", type=float, default=8.0)
	ap.add_argument("--context", default=str(ROOT / "data" / "maps" / "lanes_03.json"))
	ap.add_argument("--no-context", action="store_true")
	ap.add_argument("--no-checks", action="store_true")
	a = ap.parse_args()
	m, R, dropped = build_map(a.tag, a.context, not a.no_context)
	problems = [] if a.no_checks else VL.checks(m, (a.tag,))
	out = a.out % a.tag if "%s" in a.out else a.out
	render(a.tag, m, R, dropped, problems, out, a.scale)
	print("wrote", out)
	print("context obstacles inside the pocket (M clears them): %d %s" % (len(dropped), dropped[:12]))
	info = R["info"]
	print("pieces: %d houses/barns, %d solid, %d ruins, %d walls, %d fences, %d hedges, %d trees" % (len(info["houses"]), len(info["solid_pieces"]), len(info["ruins"]), len(info["walls"]), len(info["fences"]), len(info["hedges"]), len(info["trees_spec"])))
	for e in info["entries"]:
		print("entry", e)
	for pb in problems:
		print("PROBLEM", pb)
	sys.exit(1 if problems else 0)


if __name__ == "__main__":
	main()
