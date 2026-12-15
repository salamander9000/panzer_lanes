"""Draws the lettering masks of the town signs (our own generic French shop words, no brand): white ink on black,
the coverage mask the bake paints in the sign surface's ink colour over its board (rect_m of the surface in the
spec). One PNG per sign; aspect = the board's metres.

	python3 assets/source/world/town/make_signs.py

Font: DejaVu Serif Bold / DejaVu Sans Bold (DejaVu licence, free; only rasterised letter shapes end up in the atlas).
Deterministic (PIL, fixed sizes and fonts).
"""
import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"
SANS = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
# name: (text, board width m, board height m, font, border)
SIGNS = {
	"sign_mairie.png": ("MAIRIE", 2.5, 0.42, SERIF, False),
	"sign_boulangerie.png": ("BOULANGERIE", 7.7, 0.5, SERIF, True),
	"sign_epicerie.png": ("ÉPICERIE", 7.7, 0.5, SANS, True),
	"sign_garage.png": ("GARAGE · FORGE", 3.8, 0.4, SANS, True),
}
PX_PER_M = 340


def draw(text, wm, hm, font, border):
	W, H = int(wm * PX_PER_M), int(hm * PX_PER_M)
	im = Image.new("L", (W, H), 0)
	d = ImageDraw.Draw(im)
	size = int(H * 0.62)
	f = ImageFont.truetype(font, size)
	spacing = int(size * 0.18)
	widths = [d.textlength(c, font=f) for c in text]
	total = sum(widths) + spacing * (len(text) - 1)
	while total > W * 0.86:
		size -= 2
		f = ImageFont.truetype(font, size)
		spacing = int(size * 0.18)
		widths = [d.textlength(c, font=f) for c in text]
		total = sum(widths) + spacing * (len(text) - 1)
	x = (W - total) / 2
	bb = d.textbbox((0, 0), "MAIRE", font=f)
	y = (H - (bb[3] - bb[1])) / 2 - bb[1] + 2
	for c, w in zip(text, widths):
		d.text((x, y), c, fill=255, font=f)
		x += w + spacing
	if border:
		th = max(3, H // 36)
		inset = max(6, H // 16)
		d.rectangle([inset, inset, W - 1 - inset, H - 1 - inset], outline=255, width=th)
	return im


def main():
	for name, (text, wm, hm, font, border) in SIGNS.items():
		out = os.path.join(HERE, name)
		draw(text, wm, hm, font, border).save(out, optimize=False)
		print("WROTE", out)


if __name__ == "__main__":
	main()
