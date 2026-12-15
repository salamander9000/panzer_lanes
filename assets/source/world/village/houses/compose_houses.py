"""Compose the review sheets of the village houses from render_houses.py output (PIL, no Blender).

	python3 assets/source/world/village/houses/compose_houses.py <renders dir> <out dir>

Writes (numbered for the review folder):
  01_lineup_game.png      the four houses + pz4g at the game camera, native px (default zoom, 2560x1440 frame crop)
  02_lineup_game_2x.png   the same, 2x nearest-neighbour
  03_lineup_q34.png       3/4 lineup (approval light)
  1N_<id>.png             per house: 3/4 front, 3/4 rear, 3/4 broken_xn, game camera native + 2x (intact, broken)
  2N_<id>_broken.png      game camera: intact | broken_xn | broken_xp, native px, remnant box (red: ground + top at rh)
                          and free drive strip (green) outlined; below: the same 2x
  30_overlay.png          ortho silhouettes: intact top / front in the nominal box (red), broken top with remnant box
                          (orange) and drive strip (green)
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = json.load(open(os.path.join(HERE, "specs", "houses.json")))
IDS = [p for p in SPEC["props"] if not p.startswith("_")]


def font(sz):
	for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",):
		if os.path.exists(f):
			return ImageFont.truetype(f, sz)
	return ImageFont.load_default()


def label(im, text, sz=18, xy=(0, 0)):
	d = ImageDraw.Draw(im)
	f = font(sz)
	w = d.textlength(text, font=f)
	d.rectangle([xy[0], xy[1], xy[0] + w + 10, xy[1] + sz + 8], fill=(0, 0, 0))
	d.text((xy[0] + 5, xy[1] + 3), text, fill=(255, 255, 255), font=f)
	return im


def fit(im, w, h):
	r = min(w / im.width, h / im.height)
	return im.resize((int(im.width * r), int(im.height * r)), Image.LANCZOS)


def up2(im):
	return im.resize((im.width * 2, im.height * 2), Image.NEAREST)


def load(src, name):
	p = os.path.join(src, name)
	return Image.open(p).convert("RGB") if os.path.exists(p) else None


def poly(d, pts, col, w=2):
	d.line(list(pts) + [pts[0]], fill=col, width=w)


def main():
	src, out = sys.argv[1], sys.argv[2]
	os.makedirs(out, exist_ok=True)
	# lineup
	g = load(src, "lineup_game.png")
	if g:
		label(g, "village houses r2 at the game camera, native px (default zoom ~150 m across 2560 px), pz4g for scale", 16)
		g.save(os.path.join(out, "01_lineup_game.png"))
		up2(g).save(os.path.join(out, "02_lineup_game_2x.png"))
	q = load(src, "lineup_q34.png")
	if q:
		q.save(os.path.join(out, "03_lineup_q34.png"))
	# per house sheet
	for n, pid in enumerate(IDS):
		p = SPEC["props"][pid]
		cw, ch = 700, 480
		cells = [("3/4 front + pz4g", load(src, pid + "_q34.png"), "fit"), ("3/4 rear", load(src, pid + "_back.png"), "fit"),
				 ("broken_xn 3/4", load(src, pid + "_broken_xn_q34.png"), "fit")]
		gi, gb = load(src, pid + "_game.png"), load(src, pid + "_broken_xn_game.png")
		roww = (gi.width * 3 + gb.width * 3 + 24) if (gi and gb) else cw * 3
		sheet = Image.new("RGB", (max(cw * 3, roww), ch + 40 + max(gi.height * 2 if gi else 0, 0) + 40), (30, 30, 30))
		label(sheet, "%s  %g x %g x %g m  (%s)" % (pid, p["footprint_m"][0], p["footprint_m"][1], p["height_m"],
													 p["_doc"][:110] + "..."), 15)
		for i, (t, im, mode) in enumerate(cells):
			if im is None:
				continue
			im = fit(im, cw, ch)
			cell = Image.new("RGB", (cw, ch), (30, 30, 30))
			cell.paste(im, ((cw - im.width) // 2, (ch - im.height) // 2))
			label(cell, t, 14)
			sheet.paste(cell, (i * (sheet.width // 3), 40))
		y = 40 + ch
		x = 0
		for t, im in (("game camera, native px", gi), ("2x", up2(gi) if gi else None),
					  ("broken_xn, native px", gb), ("2x", up2(gb) if gb else None)):
			if im is None:
				continue
			if x + im.width > sheet.width:
				break
			c = im.copy()
			label(c, t, 13)
			sheet.paste(c, (x, y + 4))
			x += im.width + 6
		# second row for the broken 2x if it did not fit
		sheet = sheet.crop((0, 0, sheet.width, y + 4 + (gi.height * 2 if gi else 0)))
		sheet.save(os.path.join(out, "%02d_%s.png" % (11 + n, pid)))
	# rear views (heading 180) at the game camera
	for n, pid in enumerate(IDS):
		im = load(src, pid + "_game_rear.png")
		if im is None:
			continue
		sh = Image.new("RGB", (im.width * 3 + 6, im.height * 2), (30, 30, 30))
		c = im.copy()
		label(c, "%s turned 180 deg (rear), game camera, native px" % pid, 13)
		sh.paste(c, (0, 0))
		sh.paste(up2(im), (im.width + 6, 0))
		sh.save(os.path.join(out, "%02d_%s_rear_game.png" % (15 + n, pid)))
	# broken pairs with overlays
	for n, pid in enumerate(IDS):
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
				d.line([a, c], fill=(255, 120, 60), width=1)
		for (x, y), t in zip(meta["label_x"], meta["labels"]):
			label(ov, t, 13, (int(x) - 60, int(y) + 6))
		p = SPEC["props"][pid]
		label(ov, "%s: remnant box %.1f x %.1f m h %.1f (red), free drive strip %.1f m (green), native px"
			  % (pid, p["rd"], p["footprint_m"][1] - 0.3, p["rh"], meta["boxes"][0]["drive_m"]), 14)
		raw2 = up2(im)
		sheet = Image.new("RGB", (max(ov.width, raw2.width), ov.height + raw2.height + 6), (30, 30, 30))
		sheet.paste(ov, (0, 0))
		sheet.paste(raw2, (0, ov.height + 6))
		label(sheet, "2x, no overlay", 13, (0, ov.height + 6))
		sheet.save(os.path.join(out, "%02d_%s_broken.png" % (21 + n, pid)))
	# overlay sheet
	cells = []
	for pid in IDS:
		p = SPEC["props"][pid]
		fx, fy = p["footprint_m"]
		rd = p["rd"]
		for v in ("top", "front", "broken_xn_top", "broken_xp_top"):
			name = (pid + "_" + v + ".png") if not v.startswith("broken") else (pid + "_" + v.replace("_top", "") + "_top.png")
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
				gy = cy + meta["h"] / 2 * ppm
				ty = cy - meta["h"] / 2 * ppm
				dr.rectangle([cx - hw, ty, cx + hw, gy], outline=(220, 0, 0), width=2)
			else:
				hw, hh = fx / 2 * ppm, fy / 2 * ppm
				dr.rectangle([cx - hw, cy - hh, cx + hw, cy + hh], outline=(220, 0, 0), width=2)
				if v.startswith("broken"):
					sg = -1 if "xn" in v else 1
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
			ImageDraw.Draw(cell).text((4, 2), "%s %s" % (pid.replace("vk_", ""), v), fill=(0, 0, 0), font=font(13))
			cells.append(cell)
	n = 4
	ov = Image.new("RGB", (420 * n, 446 * ((len(cells) + n - 1) // n) + 30), (255, 255, 255))
	ImageDraw.Draw(ov).text((6, 6), "Ortho silhouettes (top = Blender +Y up = Godot -Z / north; front faces down). Red = nominal "
								   "box, orange = remnant box, green = free drive strip. Every pixel inside red.",
							fill=(0, 0, 0), font=font(15))
	for i, c in enumerate(cells):
		ov.paste(c, ((i % n) * 420, 30 + (i // n) * 446))
	ov.save(os.path.join(out, "30_overlay.png"))
	print("WROTE sheets to", out)


if __name__ == "__main__":
	main()
