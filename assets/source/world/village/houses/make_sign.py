"""Draws the inn's sign-band lettering (our own generic text, no brand) into sign_inn.png: white ink on black, the
coverage mask the bake paints in the vk_sign_board ink colour over the sign band (rect_m of the surface in the spec).

	python3 assets/source/world/village/houses/make_sign.py

Font: DejaVu Serif Bold (Bitstream Vera / DejaVu licence, free; only rasterised letter shapes end up in the atlas).
Deterministic (PIL, fixed size and font).
"""
import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
TEXT = "CAFÉ  ·  HÔTEL DE LA POSTE"
W, H = 4096, 188  # 12.0 x 0.55 m
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"


def main():
	im = Image.new("L", (W, H), 0)
	d = ImageDraw.Draw(im)
	size = 128
	f = ImageFont.truetype(FONT, size)
	# letter-spaced, centred
	spacing = 18
	widths = [d.textlength(c, font=f) for c in TEXT]
	total = sum(widths) + spacing * (len(TEXT) - 1)
	x = (W - total) / 2
	bb = d.textbbox((0, 0), "HÔTEL", font=f)
	y = (H - (bb[3] - bb[1])) / 2 - bb[1] + 4
	for c, w in zip(TEXT, widths):
		d.text((x, y), c, fill=255, font=f)
		x += w + spacing
	# painted border lines
	for inset, th in ((10, 5), (22, 2)):
		d.rectangle([inset, inset, W - 1 - inset, H - 1 - inset], outline=255, width=th)
	out = os.path.join(HERE, "sign_inn.png")
	im.save(out, optimize=False)
	print("WROTE", out)


if __name__ == "__main__":
	main()
