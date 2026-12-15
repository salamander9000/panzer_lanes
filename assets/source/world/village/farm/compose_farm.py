"""Compose the farm review sheets from render_farm.py output (PIL, no Blender).

	python3 assets/source/world/village/farm/compose_farm.py <renders dir> <out dir>

Writes into <out>: 01_lineup_game.png (every farm prop + the broken states at the game camera, native px, pz4g for
scale), 02_lineup_game_2x.png (centre crop at 2x), per asset NN_<id>.png (3/4 front, 3/4 rear, game camera crop at
native px and at 2x), per barn NN_<id>_broken.png (game camera, native px: intact | broken_xn | broken_xp with the
remnant box (orange, ground and rh outline) and the free drive strip (cyan); the broken 3/4 views below), and
NN_overlays_footprint.png (top / front ortho silhouettes inside the nominal box, red).
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = json.load(open(os.path.join(HERE, "specs", "farm.json")))
BG = (30, 30, 30)


def font(sz):
	for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/TTF/DejaVuSans.ttf"):
		if os.path.exists(f):
			return ImageFont.truetype(f, sz)
	return ImageFont.load_default()


def label(im, text, sz=16, xy=(0, 0)):
	d = ImageDraw.Draw(im)
	f = font(sz)
	w = d.textlength(text, font=f)
	d.rectangle([xy[0], xy[1], xy[0] + w + 10, xy[1] + sz + 8], fill=(0, 0, 0))
	d.text((xy[0] + 5, xy[1] + 3), text, fill=(255, 255, 255), font=f)
	return im


def fit(im, w, h):
	r = min(w / im.width, h / im.height)
	return im.resize((int(im.width * r), int(im.height * r)), Image.LANCZOS)


def load(src, name):
	f = os.path.join(src, name)
	return Image.open(f).convert("RGB") if os.path.exists(f) else None


def bbox(pts, pad, w, h):
	xs = [p[0] for p in pts]
	ys = [p[1] for p in pts]
	return (max(0, int(min(xs) - pad)), max(0, int(min(ys) - pad)), min(w, int(max(xs) + pad)), min(h, int(max(ys) + pad)))


def zoom2(im, box):
	c = im.crop(box)
	return c.resize((c.width * 2, c.height * 2), Image.NEAREST)


def overlay(im, meta):
	im = im.copy()
	d = ImageDraw.Draw(im, "RGBA")
	if "drive" in meta:
		d.polygon([tuple(p) for p in meta["drive"]], outline=(0, 230, 255, 255), fill=(0, 230, 255, 40))
	if "remnant_ground" in meta:
		g, t = meta["remnant_ground"], meta["remnant_top"]
		d.polygon([tuple(p) for p in g], outline=(255, 150, 0, 255))
		d.polygon([tuple(p) for p in t], outline=(255, 150, 0, 255))
		for a, b in zip(g, t):
			d.line([tuple(a), tuple(b)], fill=(255, 150, 0, 255), width=1)
	return im


def sheet_asset(src, gid, title):
	q = load(src, gid + "_q34.png")
	b = load(src, gid + "_back.png")
	g = load(src, gid + "_game.png")
	meta = json.load(open(os.path.join(src, gid + "_game.json")))
	cw, ch = 760, 525
	top = Image.new("RGB", (cw * 2, ch), BG)
	for i, im in enumerate((q, b)):
		if im is None:
			continue
		im = fit(im, cw, ch)
		top.paste(im, (i * cw + (cw - im.width) // 2, (ch - im.height) // 2))
	label(top, title + "  |  3/4 front + pz4g (approval light)  |  3/4 rear")
	bx = bbox(meta["footprint"], 60, g.width, g.height)
	z = zoom2(g, bx)
	bot_h = max(g.height, z.height)
	bot = Image.new("RGB", (g.width + z.width + 10, bot_h), BG)
	bot.paste(g, (0, 0))
	bot.paste(z, (g.width + 10, 0))
	label(bot, "game camera, native px (default zoom, 2560x1440 frame crop, in-game light)", 14)
	label(bot, "2x", 14, (g.width + 10, 0))
	W = max(top.width, bot.width)
	out = Image.new("RGB", (W, top.height + bot.height + 6), BG)
	out.paste(top, (0, 0))
	out.paste(bot, (0, top.height + 6))
	return out


def sheet_broken(src, pid):
	cells = []
	for gid, name in ((pid, "intact"), (pid + "_broken_xn", "broken_xn (remnant at -X)"),
					  (pid + "_broken_xp", "broken_xp (remnant at +X)")):
		g = load(src, gid + "_game.png")
		meta = json.load(open(os.path.join(src, gid + "_game.json")))
		bx = bbox(meta["footprint"], 45, g.width, g.height)
		raw = g.crop(bx)
		ov = overlay(g, meta).crop(bx)
		col = Image.new("RGB", (raw.width, raw.height * 2 + 4), BG)
		col.paste(raw, (0, 0))
		col.paste(ov, (0, raw.height + 4))
		label(col, name, 13)
		if "drive_m" in meta:
			label(col, "orange remnant box (rh %.1f m), cyan drive strip %.2f m" % (meta["rh"], meta["drive_m"]), 11,
				  (0, raw.height + 4))
		cells.append(col)
	w = sum(c.width for c in cells) + 8 * (len(cells) - 1)
	h = max(c.height for c in cells)
	row = Image.new("RGB", (w, h), BG)
	x = 0
	for c in cells:
		row.paste(c, (x, 0))
		x += c.width + 8
	row2 = row.resize((row.width * 2, row.height * 2), Image.NEAREST)
	qs = [load(src, pid + s) for s in ("_broken_xn_q34.png", "_broken_xp_q34.png")]
	cw, ch = 760, 525
	qrow = Image.new("RGB", (cw * 2, ch), BG)
	for i, im in enumerate(qs):
		if im is not None:
			im = fit(im, cw, ch)
			qrow.paste(im, (i * cw + (cw - im.width) // 2, (ch - im.height) // 2))
	W = max(row2.width, qrow.width)
	out = Image.new("RGB", (W, row2.height + qrow.height + 40), BG)
	label(out, "%s: game camera crops at 2x (native px x2): intact | broken_xn | broken_xp; lower row with overlays" % pid, 16)
	out.paste(row2, (0, 34))
	out.paste(qrow, (0, row2.height + 40))
	return out


def overlays(src, gids):
	cells = []
	for gid in gids:
		for v in ("top", "front"):
			f = os.path.join(src, "%s_%s.png" % (gid, v))
			if not os.path.exists(f):
				continue
			meta = json.load(open(f.replace(".png", ".json")))
			im = Image.open(f).convert("RGBA")
			bg = Image.new("RGBA", im.size, (235, 235, 230, 255))
			bg.alpha_composite(im)
			ppm = im.width / meta["scale"]
			cx, cy = im.width / 2, im.height / 2
			dr = ImageDraw.Draw(bg)
			if v == "top":
				hw, hh = meta["fx"] / 2 * ppm, meta["fy"] / 2 * ppm
				dr.rectangle([cx - hw, cy - hh, cx + hw, cy + hh], outline=(220, 0, 0), width=2)
			else:
				hw = meta["fx"] / 2 * ppm
				dr.rectangle([cx - hw, cy - meta["h"] / 2 * ppm, cx + hw, cy + meta["h"] / 2 * ppm], outline=(220, 0, 0),
							 width=2)
			im2 = fit(bg.convert("RGB"), 420, 420)
			cell = Image.new("RGB", (420, 440), (255, 255, 255))
			cell.paste(im2, ((420 - im2.width) // 2, 20))
			ImageDraw.Draw(cell).text((4, 2), "%s %s (red = nominal box %gx%g h%g)" % (
				gid, v, meta["fx"], meta["fy"], meta["h"]), fill=(0, 0, 0), font=font(12))
			cells.append(cell)
	n = 4
	ov = Image.new("RGB", (420 * n, 440 * ((len(cells) + n - 1) // n)), (255, 255, 255))
	for i, c in enumerate(cells):
		ov.paste(c, ((i % n) * 420, (i // n) * 440))
	return ov


def main():
	src, out = sys.argv[1], sys.argv[2]
	os.makedirs(out, exist_ok=True)
	written = []

	def save(im, name):
		im.save(os.path.join(out, name))
		written.append(name)

	lu = load(src, "lineup_game.png")
	if lu is not None:
		label(lu, "Village farm kit at the game camera (default zoom, native px 2560x1440, in-game light). Back row: "
				  "vk_barn_stone, vk_barn_timber, vk_barn_halftimber, vk_lean_to, vk_outbuilding; front row: the three "
				  "_broken_xn + vk_barn_stone_broken_xp; pz4g tanks for scale", 18)
		save(lu, "01_lineup_game.png")
		save(zoom2(lu, (lu.width // 2 - 560, lu.height // 2 - 300, lu.width // 2 + 560, lu.height // 2 + 260)),
			 "02_lineup_game_2x.png")
	n = 3
	ids = [k for k in SPEC["props"] if not k.startswith("_")]
	for pid in ids:
		p = SPEC["props"][pid]
		title = "%s  %gx%g h%g" % (pid, p["footprint_m"][0], p["footprint_m"][1], p["height_m"])
		save(sheet_asset(src, pid, title), "%02d_%s.png" % (n, pid))
		n += 1
		if p.get("breakable"):
			save(sheet_broken(src, pid), "%02d_%s_broken.png" % (n, pid))
			n += 1
	save(overlays(src, ids), "%02d_overlays_footprint.png" % n)
	print("\n".join(written))


if __name__ == "__main__":
	main()
