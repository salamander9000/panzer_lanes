"""Compose the review sheets of the town kit from render_town.py output (PIL, no Blender).

	python3 assets/source/world/town/compose_town.py <renders dir> <out dir>

Writes (numbered for the review folder):
  01_square_game.png       a small market square laid out with the kit at the game camera (2560x1440, native px)
  02_square_game_2x.png    its centre, 2x nearest
  03_lineup_game.png       town buildings beside vk_barn_stone / vk_house_halftimber / vk_inn_landmark + pz4g, game camera
  04_lineup_game_2x.png    the same, 2x
  05_lineup_q34.png        3/4 lineup (approval light)
  1N_<id>.png              per building: 3/4 front, 3/4 rear, roofless 3/4 (roof nodes hidden), 3/4 broken xn / xp,
                           game camera native + 2x (intact, broken_xn)
  2N_<id>_broken.png       game camera intact | broken_xn | broken_xp, remnant boxes (red) and drive strips (green)
  30_decor.png             decor and dozer blade: 3/4 + game camera native / 2x
  31_overlay.png           ortho silhouettes in the nominal boxes (red), remnant boxes (orange), drive strips (green)
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SP = {}
for part in ("church", "buildings", "props"):
	for k, v in json.load(open(os.path.join(HERE, "specs", part + ".json")))["props"].items():
		if not k.startswith("_"):
			SP[k] = v
BUILD = [k for k, v in SP.items() if "rd" in v or "rd_xn" in v]
DECOR = [k for k in SP if k not in BUILD]


def font(sz):
	f = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
	return ImageFont.truetype(f, sz) if os.path.exists(f) else ImageFont.load_default()


def label(im, text, sz=16, xy=(0, 0)):
	d = ImageDraw.Draw(im)
	f = font(sz)
	w = d.textlength(text, font=f)
	d.rectangle([xy[0], xy[1], xy[0] + w + 10, xy[1] + sz + 8], fill=(0, 0, 0))
	d.text((xy[0] + 5, xy[1] + 3), text, fill=(255, 255, 255), font=f)
	return im


def fit(im, w, h):
	r = min(w / im.width, h / im.height)
	return im.resize((max(1, int(im.width * r)), max(1, int(im.height * r))), Image.LANCZOS)


def up2(im):
	return im.resize((im.width * 2, im.height * 2), Image.NEAREST)


def load(src, name):
	p = os.path.join(src, name)
	return Image.open(p).convert("RGB") if os.path.exists(p) else None


def poly(d, pts, col, w=2):
	d.line([tuple(p) for p in pts] + [tuple(pts[0])], fill=col, width=w)


def rd_of(p, side):
	return p.get("rd_" + side, p.get("rd")), p.get("rh_" + side, p.get("rh"))


def main():
	src, out = sys.argv[1], sys.argv[2]
	os.makedirs(out, exist_ok=True)
	g = load(src, "square_game.png")
	if g:
		label(g.copy(), "", 1)
		g2 = g.copy()
		label(g2, "town kit: a small market square at the game camera (default zoom, 2560x1440 native px), pz4g for scale", 18)
		g2.save(os.path.join(out, "01_square_game.png"))
		c = g.crop((g.width // 2 - 640, g.height // 2 - 360, g.width // 2 + 640, g.height // 2 + 360))
		label(up2(c), "centre crop, 2x nearest", 18).save(os.path.join(out, "02_square_game_2x.png"))
	t = load(src, "square_top.png")
	if t:
		label(t, "the same square, ortho top (north up, 80 m)", 16).save(os.path.join(out, "02b_square_top.png"))
	g = load(src, "lineup_game.png")
	if g:
		label(g, "village kit (vk_barn_stone, vk_house_halftimber, vk_inn_landmark) | town (shop_a+shop_b terraced, town_hall, "
				 "workshop, church) + pz4g, game camera native px", 15)
		g.save(os.path.join(out, "03_lineup_game.png"))
		up2(g).save(os.path.join(out, "04_lineup_game_2x.png"))
	q = load(src, "lineup_q34.png")
	if q:
		label(q, "3/4 lineup, same order", 16).save(os.path.join(out, "05_lineup_q34.png"))
	for n, pid in enumerate(BUILD):
		p = SP[pid]
		cw, ch = 640, 440
		cells = [("3/4 front + pz4g", load(src, pid + "_q34.png")), ("3/4 rear", load(src, pid + "_back.png")),
				 ("roof nodes hidden (what the break animation opens)", load(src, pid + "_roofless.png")),
				 ("broken_xn 3/4", load(src, pid + "_broken_xn_q34.png")), ("broken_xp 3/4", load(src, pid + "_broken_xp_q34.png"))]
		gi, gb = load(src, pid + "_game.png"), load(src, pid + "_broken_xn_game.png")
		gw = (gi.width * 3 + gb.width + 18) if (gi and gb) else 0
		W = max(cw * 3, gw)
		H = 40 + 2 * ch + (gi.height * 2 if gi else 0) + 10
		sheet = Image.new("RGB", (W, H), (30, 30, 30))
		label(sheet, "%s  %g x %g x %g m  (%s)" % (pid, p["footprint_m"][0], p["footprint_m"][1], p["height_m"],
													 p["_doc"][:120] + "..."), 15)
		for i, (tt, im) in enumerate(cells):
			if im is None:
				continue
			im = fit(im, cw, ch)
			cell = Image.new("RGB", (cw, ch), (30, 30, 30))
			cell.paste(im, ((cw - im.width) // 2, (ch - im.height) // 2))
			label(cell, tt, 13)
			sheet.paste(cell, ((i % 3) * cw, 40 + (i // 3) * ch))
		y = 40 + 2 * ch + 6
		x = 0
		for tt, im in (("game camera, native px", gi), ("2x", up2(gi) if gi else None), ("broken_xn, native px", gb)):
			if im is None:
				continue
			c = im.copy()
			label(c, tt, 13)
			sheet.paste(c, (x, y))
			x += im.width + 6
		sheet.save(os.path.join(out, "%02d_%s.png" % (11 + n, pid)))
	for n, pid in enumerate(BUILD):
		im = load(src, pid + "_pair.png")
		js = os.path.join(src, pid + "_pair.json")
		if im is None or not os.path.exists(js):
			continue
		meta = json.load(open(js))
		ov = im.copy()
		d = ImageDraw.Draw(ov)
		for b in meta["boxes"]:
			poly(d, b["drive"], (60, 230, 90), 2)
			poly(d, b["remnant_ground"], (235, 40, 30), 2)
			poly(d, b["remnant_top"], (255, 120, 60), 1)
			for a, c in zip(b["remnant_ground"], b["remnant_top"]):
				d.line([tuple(a), tuple(c)], fill=(255, 120, 60), width=1)
		for (x, y), tt in zip(meta["label_x"], meta["labels"]):
			label(ov, tt, 13, (int(x) - 60, int(y) + 6))
		bx = meta["boxes"]
		label(ov, "%s: remnant boxes xn %.1f m deep h %.1f / xp %.1f h %.1f (red), free drive strips %.1f / %.1f m (green), native px"
			  % (pid, bx[0]["rd"], bx[0]["rh"], bx[1]["rd"], bx[1]["rh"], bx[0]["drive_m"], bx[1]["drive_m"]), 14)
		raw2 = up2(im)
		sheet = Image.new("RGB", (max(ov.width, raw2.width), ov.height + raw2.height + 6), (30, 30, 30))
		sheet.paste(ov, (0, 0))
		sheet.paste(raw2, (0, ov.height + 6))
		label(sheet, "2x, no overlay", 13, (0, ov.height + 6))
		sheet.save(os.path.join(out, "%02d_%s_broken.png" % (21 + n, pid)))
	# decor
	cells = []
	for pid in DECOR:
		a = load(src, pid + "_q34.png")
		gm = load(src, pid + "_game.png")
		if a is None:
			continue
		a = fit(a, 520, 390)
		cell = Image.new("RGB", (520 + 6 + (gm.width * 3 if gm else 0), max(390, gm.height * 2 if gm else 0)), (30, 30, 30))
		cell.paste(a, (0, 0))
		label(cell, pid + " 3/4", 13)
		if gm:
			cell.paste(gm, (526, 0))
			cell.paste(up2(gm), (526 + gm.width, 0))
			label(cell, "game native | 2x", 13, (526, 0))
		cells.append(cell)
	if cells:
		W = max(c.width for c in cells)
		sheet = Image.new("RGB", (W, sum(c.height + 6 for c in cells)), (30, 30, 30))
		y = 0
		for c in cells:
			sheet.paste(c, (0, y))
			y += c.height + 6
		sheet.save(os.path.join(out, "30_decor.png"))
	# overlay sheet
	cells = []
	for pid in BUILD + DECOR:
		p = SP[pid]
		fx, fy = p["footprint_m"]
		for v in ("top", "front", "broken_xn_top", "broken_xp_top"):
			name = pid + "_" + v + ".png"
			f = os.path.join(src, name)
			if not os.path.exists(f):
				continue
			meta = json.load(open(f.replace(".png", ".json")))
			im = Image.open(f).convert("RGBA")
			bg = Image.new("RGBA", im.size, (235, 235, 230, 255))
			bg.alpha_composite(im)
			ppm = im.width / meta["scale"]
			cx, cy = im.width / 2, im.height / 2
			dr = ImageDraw.Draw(bg)
			if v == "front":
				hw = fx / 2 * ppm
				dr.rectangle([cx - hw, cy - meta["h"] / 2 * ppm, cx + hw, cy + meta["h"] / 2 * ppm], outline=(220, 0, 0), width=2)
			else:
				hw, hh = fx / 2 * ppm, fy / 2 * ppm
				dr.rectangle([cx - hw, cy - hh, cx + hw, cy + hh], outline=(220, 0, 0), width=2)
				if v.startswith("broken"):
					side = "xn" if "xn" in v else "xp"
					rd, _ = rd_of(p, side)
					sg = -1 if side == "xn" else 1
					rcx = sg * (fx / 2 - 0.15 - rd / 2)
					ry = (fy - 0.3) / 2
					dr.rectangle([cx + (rcx - rd / 2) * ppm, cy - ry * ppm, cx + (rcx + rd / 2) * ppm, cy + ry * ppm],
								 outline=(240, 140, 0), width=3)
					x0 = -fx / 2 + 0.15 + rd if sg < 0 else -fx / 2 + 0.15
					x1 = fx / 2 - 0.15 if sg < 0 else fx / 2 - 0.15 - rd
					dr.rectangle([cx + x0 * ppm, cy - hh + 3, cx + x1 * ppm, cy + hh - 3], outline=(0, 170, 60), width=2)
			im2 = fit(bg.convert("RGB"), 420, 420)
			cell = Image.new("RGB", (420, 446), (255, 255, 255))
			cell.paste(im2, ((420 - im2.width) // 2, 24))
			ImageDraw.Draw(cell).text((4, 2), "%s %s" % (pid.replace("vt_", ""), v), fill=(0, 0, 0), font=font(13))
			cells.append(cell)
	n = 4
	if cells:
		ov = Image.new("RGB", (420 * n, 446 * ((len(cells) + n - 1) // n) + 30), (255, 255, 255))
		ImageDraw.Draw(ov).text((6, 6), "Ortho silhouettes (top = north = Godot -Z; the front faces down). Red = nominal box, "
									   "orange = remnant box, green = free drive strip. Every pixel inside red.",
								fill=(0, 0, 0), font=font(15))
		for i, c in enumerate(cells):
			ov.paste(c, ((i % n) * 420, 30 + (i // n) * 446))
		ov.save(os.path.join(out, "31_overlay.png"))
	print("WROTE sheets to", out)


if __name__ == "__main__":
	main()
