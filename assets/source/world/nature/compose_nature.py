"""Compose the nature kit sheets from render_nature.py output (python3 + PIL).

    python3 assets/source/world/nature/compose_nature.py --renders <dir> --out <dir>/sheet_r1.png [--footprint <dir>/footprint_r1.png]

Kit sheet: one cell per prop = 3/4 close-up (scaled to fit) above the game-camera crop (native pixels, never scaled),
label with id, fit, footprint, height, triangles. Footprint sheet: top + front orthographic views with the nominal box.
"""
import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
SPEC = json.loads((HERE / "specs/nature.json").read_text())
PROPS = {k: v for k, v in SPEC["props"].items() if not k.startswith("_")}
ORDER = ["wall_stone_low", "wall_stone_high", "fence_wood_low", "hedge_bocage", "bridge_rail_stone", "bridge_deck_stone",
		 "tree_oak", "tree_poplar", "tree_pine", "rock_outcrop_s", "rock_outcrop_m", "rock_outcrop_l",
		 "telegraph_pole", "crate_stack", "hay_bales", "fuel_drums", "cart_wreck"]


def font(sz):
	for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/TTF/DejaVuSans.ttf"):
		try:
			return ImageFont.truetype(p, sz)
		except OSError:
			pass
	return ImageFont.load_default()


def label(sp, pid, tris):
	fp = sp["footprint_m"]
	seg = " seg %.1f m" % sp["segment_m"] if sp["fit"] == "tile" else ""
	return "%s | %s, blocks %s | %.1f x %.1f m, h %.2f m%s | %s tris" % (pid, sp["fit"], sp["blocks"], fp[0], fp[1], sp["height_m"], seg, tris)


def tris_of(pid, glb_dir):
	import struct
	p = Path(glb_dir) / (pid + ".glb")
	if not p.exists():
		return "?"
	b = p.read_bytes()
	n = struct.unpack_from("<I", b, 12)[0]
	doc = json.loads(b[20:20 + n])
	for node in doc["nodes"]:
		if node.get("name") == pid:
			return node.get("extras", {}).get("tris", "?")
	return "?"


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("--renders", required=True)
	ap.add_argument("--out", required=True)
	ap.add_argument("--footprint", default="")
	ap.add_argument("--glb", default=str(HERE.parents[3] / "assets/models/world"))
	ap.add_argument("--title", default="Nature / linear / clutter world kit, round 1")
	a = ap.parse_args()
	R = Path(a.renders)
	cw, closeh, gameh = 600, 427, 360
	cols = 3
	rows = (len(ORDER) + cols - 1) // cols
	cellh = 26 + closeh + gameh + 10
	W, H = cols * (cw + 10) + 10, 50 + rows * cellh
	sheet = Image.new("RGB", (W, H), (34, 34, 32))
	d = ImageDraw.Draw(sheet)
	d.text((12, 12), a.title + "  |  top: 3/4 approval light (Cycles, scaled)  |  bottom: game camera pitch 55 / FOV 40 / default zoom, "
		   "native 2560x1440 crop, in-game light, pz4g beside for scale (tiles: 3-segment run)", fill=(235, 235, 220), font=font(15))
	for i, pid in enumerate(ORDER):
		x = 10 + (i % cols) * (cw + 10)
		y = 50 + (i // cols) * cellh
		d.text((x, y + 4), label(PROPS[pid], pid, tris_of(pid, a.glb)), fill=(255, 230, 140), font=font(14))
		c = R / ("%s_close.png" % pid)
		if c.exists():
			im = Image.open(c).convert("RGB")
			im.thumbnail((cw, closeh))
			sheet.paste(im, (x, y + 26))
		g = R / ("%s_game.png" % pid)
		if g.exists():
			im = Image.open(g).convert("RGB")
			gw, gh = im.size
			if gw > cw:  # crop, never scale
				l = (gw - cw) // 2
				im = im.crop((l, 0, l + cw, gh))
			if im.size[1] > gameh:
				t = (im.size[1] - gameh) // 2
				im = im.crop((0, t, im.size[0], t + gameh))
			sheet.paste(im, (x, y + 26 + closeh))
	sheet.save(a.out)
	print("wrote", a.out)
	if a.footprint:
		fw = 260
		cols = 6
		rows = (len(ORDER) + cols - 1) // cols
		cellh = 22 + 2 * fw
		fs = Image.new("RGB", (cols * (fw + 8) + 8, 46 + rows * cellh), (255, 255, 255))
		d = ImageDraw.Draw(fs)
		d.text((10, 10), "Footprint check: top (above) and front (below) orthographic; red = nominal footprint box / height, "
			   "orange = canopy circle r 2.75, blue = ground line (deck: parts below 0 are under the river bank)", fill=(0, 0, 0), font=font(14))
		for i, pid in enumerate(ORDER):
			x = 8 + (i % cols) * (fw + 8)
			y = 46 + (i // cols) * cellh
			d.text((x, y + 3), pid, fill=(0, 0, 0), font=font(13))
			for j, v in enumerate(("fp_top", "fp_front")):
				p = R / ("%s_%s.png" % (pid, v))
				if p.exists():
					im = Image.open(p).convert("RGB").resize((fw, fw))
					fs.paste(im, (x, y + 22 + j * fw))
		fs.save(a.footprint)
		print("wrote", a.footprint)


if __name__ == "__main__":
	main()
