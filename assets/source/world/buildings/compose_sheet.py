"""Compose the review sheets of the buildings kit from render_buildings.py output (PIL, no Blender).

	python3 assets/source/world/buildings/compose_sheet.py <renders dir> <out dir> [round tag]

Writes <out>/sheet_<tag>.png (per prop: 3/4 front, 3/4 rear, game camera crop at native pixels, wreck),
<out>/overlay_<tag>.png (top and front ortho silhouettes with the nominal footprint box / height drawn in red: every
pixel of the prop must sit inside the red box, and the box should be filled) and <out>/game_<tag>.png (all game
camera crops side by side, native pixels, the review target).
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = json.load(open(os.path.join(HERE, "specs", "buildings.json")))


def font(sz):
	for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/TTF/DejaVuSans.ttf"):
		if os.path.exists(f):
			return ImageFont.truetype(f, sz)
	return ImageFont.load_default()


def label(im, text, sz=18):
	d = ImageDraw.Draw(im)
	f = font(sz)
	w = d.textlength(text, font=f)
	d.rectangle([0, 0, w + 10, sz + 8], fill=(0, 0, 0))
	d.text((5, 3), text, fill=(255, 255, 255), font=f)
	return im


def fit(im, w, h):
	r = min(w / im.width, h / im.height)
	return im.resize((int(im.width * r), int(im.height * r)), Image.LANCZOS)


def main():
	src, out = sys.argv[1], sys.argv[2]
	tag = sys.argv[3] if len(sys.argv) > 3 else "r1"
	os.makedirs(out, exist_ok=True)
	ids = [p for p in SPEC["props"] if not p.startswith("_")]
	# --- main sheet
	cw, ch = 560, 390
	cols = ["q34", "back", "game", "wreck"]
	sheet = Image.new("RGB", (cw * len(cols), ch * len(ids) + 40), (30, 30, 30))
	d = ImageDraw.Draw(sheet)
	d.text((8, 8), "World kit: buildings %s. 3/4 front + pz4g (approval light) | 3/4 rear | game camera, native px (2560x1440, "
				   "default zoom, in-game light) | wreck" % tag, fill=(230, 230, 230), font=font(20))
	for r, pid in enumerate(ids):
		p = SPEC["props"][pid]
		for c, v in enumerate(cols):
			f = os.path.join(src, "%s_%s.png" % (pid, v))
			if not os.path.exists(f):
				continue
			im = Image.open(f).convert("RGB")
			if v == "game":
				im = im.crop(((im.width - cw) // 2, (im.height - ch) // 2, (im.width + cw) // 2, (im.height + ch) // 2)) \
					if im.width >= cw and im.height >= ch else im
			else:
				im = fit(im, cw, ch)
			cell = Image.new("RGB", (cw, ch), (30, 30, 30))
			cell.paste(im, ((cw - im.width) // 2, (ch - im.height) // 2))
			if c == 0:
				label(cell, "%s  %gx%g h%g" % (pid, p["footprint_m"][0], p["footprint_m"][1], p["height_m"]))
			elif v == "game":
				label(cell, "game camera, 1:1 px", 14)
			sheet.paste(cell, (c * cw, 40 + r * ch))
	sheet.save(os.path.join(out, "sheet_%s.png" % tag))
	# --- overlay sheet
	cells = []
	for pid in ids:
		for v in ("top", "front"):
			f = os.path.join(src, "%s_%s.png" % (pid, v))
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
				gy = cy + meta["h"] / 2 * ppm
				ty = cy - meta["h"] / 2 * ppm
				dr.rectangle([cx - hw, ty, cx + hw, gy], outline=(220, 0, 0), width=2)
			im2 = fit(bg.convert("RGB"), 420, 420)
			cell = Image.new("RGB", (420, 440), (255, 255, 255))
			cell.paste(im2, ((420 - im2.width) // 2, 20))
			ImageDraw.Draw(cell).text((4, 2), "%s %s (red = nominal box %gx%g h%g)" % (
				pid, "top" if v == "top" else "front", meta["fx"], meta["fy"], meta["h"]), fill=(0, 0, 0), font=font(13))
			cells.append(cell)
	n = 4
	ov = Image.new("RGB", (420 * n, 440 * ((len(cells) + n - 1) // n)), (255, 255, 255))
	for i, c in enumerate(cells):
		ov.paste(c, ((i % n) * 420, (i // n) * 440))
	ov.save(os.path.join(out, "overlay_%s.png" % tag))
	# --- game strip (native px)
	gs = [Image.open(os.path.join(src, "%s_game.png" % pid)).convert("RGB") for pid in ids
		  if os.path.exists(os.path.join(src, "%s_game.png" % pid))]
	if gs:
		g = Image.new("RGB", (sum(i.width for i in gs[:4]), max(i.height for i in gs) * ((len(gs) + 3) // 4)), (30, 30, 30))
		for i, im in enumerate(gs):
			g.paste(im, ((i % 4) * gs[0].width, (i // 4) * gs[0].height))
		g.save(os.path.join(out, "game_%s.png" % tag))
	print("WROTE sheets to", out)


if __name__ == "__main__":
	main()
