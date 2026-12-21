"""Tiles of game_sheet.py -> game_default.png / game_far.png (native pixels) and *_x3.png (nearest-neighbour, for looking).
usage: compose_game.py <tiledir> <outdir>"""
import json
import sys

from PIL import Image, ImageDraw

D, O = sys.argv[1:3]
px = json.load(open(D + "/game_px.json"))
labs = list(dict.fromkeys(k.split("_")[0] for k in px))
yaws = (0, 35, 90, 150, 180, 270, 320)
for z in ("default", "far"):
	t0 = Image.open("%s/g_%s_%s_000.png" % (D, labs[0], z))
	w, h = 176, 150
	for k in (1, 3):
		s = Image.new("RGB", (w * k * 7, (h * k + 14) * len(labs)), "black")
		d = ImageDraw.Draw(s)
		for r, lab in enumerate(labs):
			for c, y in enumerate(yaws):
				im = Image.open("%s/g_%s_%s_%03d.png" % (D, lab, z, y)).convert("RGB")
				s.paste(im.resize((im.width * k, im.height * k), Image.NEAREST), (c * w * k, r * (h * k + 14) + 14))
				d.text((c * w * k + 3, r * (h * k + 14) + 1), "%s %s hdg %d, hull %.0f px" % (lab, z, y, px["%s_%s_%d" % (lab, z, y)]), fill="white")
		s.save("%s/game_%s%s.png" % (O, z, "" if k == 1 else "_x3"))
