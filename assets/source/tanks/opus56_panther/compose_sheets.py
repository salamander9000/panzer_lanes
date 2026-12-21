"""Photo comparison (carries third-party photos: scratch / review only) and pose sheet. usage: compose_sheets.py <pack dir>"""
import sys

from PIL import Image, ImageDraw

O = sys.argv[1]
P = "/data/art/cache/panther/photos/"


def fit(im, w, h):
	k = max(w / im.width, h / im.height)
	im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
	x, y = (im.width - w) // 2, (im.height - h) // 2
	return im.crop((x, y, x + w, y + h))


PAIRS = (("saumur_332_wilson.jpg", "ph_saumur", "Saumur (Alan Wilson, CC BY-SA 2.0): early Ausf. G, Zimmerit, mantlet without chin"),
		 ("bov_morio_fl.jpg", "ph_bov_fl", "Bovington (Morio, CC BY-SA 4.0): 1945 build, chin mantlet"),
		 ("bov_morio_rl.jpg", "ph_bov_rl", "Bovington (Morio, CC BY-SA 4.0): straight museum tubes on the exhausts"),
		 ("bov_simonq_5.jpg", "ph_bov_side", "Bovington (Simon Q, CC BY 2.0)"))
W, H = 960, 660
s = Image.new("RGB", (W * 2, (H + 16) * len(PAIRS)))
d = ImageDraw.Draw(s)
for i, (p, m, t) in enumerate(PAIRS):
	s.paste(fit(Image.open(P + p).convert("RGB"), W, H), (0, i * (H + 16) + 16))
	s.paste(fit(Image.open("%s/c/%s.png" % (O, m)).convert("RGB"), W, H), (W, i * (H + 16) + 16))
	d.text((4, i * (H + 16) + 2), t + "  |  model", fill="white")
s.save(O + "/compare_photos.png")
s = Image.new("RGB", (2400, 1600))
d = ImageDraw.Draw(s)
for i, (n, t) in enumerate((("pose_l90_e18", "turret 90 left, gun +18"), ("pose_r90_d8", "turret 90 right, gun -8"),
							("pose_180_0", "turret 180, gun 0"), ("pose_150_d6", "turret 150 left, gun -6"))):
	s.paste(Image.open("%s/c/%s.png" % (O, n)), ((i % 2) * 1200, (i // 2) * 800))
	d.text(((i % 2) * 1200 + 8, (i // 2) * 800 + 6), t, fill="white")
s.save(O + "/poses.png")
