"""Compose the village yard review sheets from render_yard.py output (python3 + PIL).

    python3 assets/source/world/village/yard/compose_yard.py --renders <dir> --out <review dir> [--round r1]

Writes numbered sheets: 01 yard vignette at the game camera (native crop + 2x crop), 02 the same yard in a low 3/4
view, 03 intact vs broken high walls (game camera native + 2x, 3/4), 04 lineup of the whole part at the game camera
(native + 2x), 05 kit sheet (per prop: 3/4 approval light above, game-camera crop at native pixels and a 2x crop),
06 footprint check (top + front orthographic with the nominal box). Game-camera crops are never scaled down; the 2x
crops are nearest-neighbour enlargements of the central part.
"""
import argparse
import json
import struct
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[4]
SPEC = json.loads((HERE / "specs/yard.json").read_text())
PROPS = {k: v for k, v in SPEC["props"].items() if not k.startswith("_")}
ORDER = list(PROPS)
BG = (34, 34, 32)
FG = (235, 235, 220)
HL = (255, 230, 140)


def font(sz):
	for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/TTF/DejaVuSans.ttf"):
		try:
			return ImageFont.truetype(p, sz)
		except OSError:
			pass
	return ImageFont.load_default()


def tris_of(pid):
	p = REPO / "assets/models/world/village" / (pid + ".glb")
	if not p.exists():
		return "?"
	b = p.read_bytes()
	n = struct.unpack_from("<I", b, 12)[0]
	doc = json.loads(b[20:20 + n])
	for node in doc["nodes"]:
		if node.get("name") == pid:
			return node.get("extras", {}).get("tris", "?")
	return "?"


def label(pid):
	sp = PROPS[pid]
	fp = sp["footprint_m"]
	seg = " seg %.1f m" % sp["segment_m"] if sp["fit"] == "tile" else ""
	extra = " rubble <= %.2f" % sp["rubble_max_m"] if "rubble_max_m" in sp else ""
	return "%s | %s, blocks %s | %.1f x %.1f x %.1f m%s%s | %s tris" % (pid, sp["fit"], sp["blocks"], fp[0], fp[1], sp["height_m"],
																		 seg, extra, tris_of(pid))


def x2(im, frac=0.5):
	"""Central part (frac of each side) enlarged 2x, nearest neighbour."""
	w, h = im.size
	cw, ch = int(w * frac), int(h * frac)
	l, t = (w - cw) // 2, (h - ch) // 2
	return im.crop((l, t, l + cw, t + ch)).resize((cw * 2, ch * 2), Image.NEAREST)


def titled(ims, title, sub, gap=12):
	"""Stack images vertically under a title (each image keeps its pixels)."""
	lines = [t.strip() for t in sub.split(" | ")]
	W = max(i.size[0] for i, _ in ims) + 2 * gap
	top = 44 + 18 * len(lines) + 8
	H = top + sum(i.size[1] + 30 for i, _ in ims) + gap
	s = Image.new("RGB", (W, H), BG)
	d = ImageDraw.Draw(s)
	d.text((gap, 10), title, fill=HL, font=font(20))
	for k, t in enumerate(lines):
		d.text((gap, 40 + 18 * k), t, fill=FG, font=font(13))
	y = top
	for im, cap in ims:
		d.text((gap, y + 4), cap, fill=FG, font=font(14))
		s.paste(im, (gap, y + 26))
		y += im.size[1] + 30
	return s


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("--renders", required=True)
	ap.add_argument("--out", required=True)
	ap.add_argument("--round", default="r1")
	a = ap.parse_args()
	R, O = Path(a.renders), Path(a.out)
	O.mkdir(parents=True, exist_ok=True)
	cam = "game camera: pitch 55, FOV 40, default zoom (a 6 m hull ~80 px at 2560x1440), in-game light; grey box = 6 x 3 x 2.2 m tank"
	# 01 vignette
	g = Image.open(R / "vignette_game.png").convert("RGB")
	titled([(g, "native pixels"), (x2(g, 0.6), "2x crop (nearest), centre")],
		   "Village yard kit %s: a yard at the game camera" % a.round,
		   cam + " | north: stone high wall + gateposts + brick high wall with the gate swung open; west: paling fence; east: rail "
		   "fence; south-west: low dry-stone wall; well, trough, woodpile, cart, laundry").save(O / "01_yard_vignette_game.png")
	# 02 vignette 3/4
	c = Image.open(R / "vignette_close.png").convert("RGB")
	titled([(c, "3/4 view, approval light (Cycles)")], "Village yard kit %s: the same yard, low 3/4 view" % a.round,
		   "renders of the shipped glbs + baked atlas").save(O / "02_yard_vignette_3q.png")
	# 03 broken
	b = Image.open(R / "broken_game.png").convert("RGB")
	bc = Image.open(R / "broken_close.png").convert("RGB")
	titled([(b, "game camera, native pixels (left intact, right broken; red = span box on the ground, 1.2 m thick)"),
			(x2(b, 0.7), "2x crop, centre"),
			(b.crop((b.size[0] // 2 - 30, 60, b.size[0] // 2 + 150, b.size[1] - 70)).resize((540, (b.size[1] - 130) * 3), Image.NEAREST),
			 "3x crop of the broken spans"), (bc, "3/4 view, approval light")],
		   "High walls: intact vs broken (%s)" % a.round,
		   "top row vk_wall_stone_high (4 x 2 m) -> vk_wall_stone_high_broken; bottom vk_wall_brick_high (3 x 3 m) -> "
		   "vk_wall_brick_high_broken; rubble <= 0.45 m, non-blocking look").save(O / "03_walls_intact_vs_broken.png")
	# 04 lineup
	ln = Image.open(R / "lineup_game.png").convert("RGB")
	titled([(ln, "native pixels"), (x2(ln, 0.5), "2x crop, centre")], "Village yard kit %s: lineup at the game camera" % a.round,
		   cam + " | back row: stone high, broken, brick high, broken, stone low, rail fence, paling fence (3-4 segment runs); "
		   "front row: gateposts, gate, well, trough, woodpile, cart, laundry, tank box").save(O / "04_lineup_game.png")
	# 05 kit sheet
	cw, closeh, gameh = 600, 427, 300
	cols = 3
	rows = (len(ORDER) + cols - 1) // cols
	cellh = 26 + closeh + gameh + 12
	W, H = cols * (cw + 10) + 10, 60 + rows * cellh
	sheet = Image.new("RGB", (W, H), BG)
	d = ImageDraw.Draw(sheet)
	d.text((12, 10), "Village yard kit %s: every prop | top: 3/4 approval light (scaled) | bottom left: game camera native pixels, "
		   "right: 2x crop | tiles as 3-segment runs; box = 6 m tank" % a.round, fill=FG, font=font(15))
	for i, pid in enumerate(ORDER):
		x = 10 + (i % cols) * (cw + 10)
		y = 40 + (i // cols) * cellh
		d.text((x, y + 4), label(pid), fill=HL, font=font(12))
		p = R / ("%s_close.png" % pid)
		if p.exists():
			im = Image.open(p).convert("RGB")
			im.thumbnail((cw, closeh))
			sheet.paste(im, (x, y + 26))
		p = R / ("%s_game.png" % pid)
		if p.exists():
			im = Image.open(p).convert("RGB")
			gw, gh = im.size
			half = cw // 2 - 4
			nat = im.crop(((gw - half) // 2, (gh - gameh) // 2, (gw - half) // 2 + half, (gh - gameh) // 2 + gameh))
			sheet.paste(nat, (x, y + 26 + closeh + 4))
			z = im.crop(((gw - half // 2) // 2, (gh - gameh // 2) // 2 - 20, (gw - half // 2) // 2 + half // 2,
						 (gh - gameh // 2) // 2 - 20 + gameh // 2)).resize((half, gameh), Image.NEAREST)
			sheet.paste(z, (x + half + 8, y + 26 + closeh + 4))
	sheet.save(O / "05_kit_sheet.png")
	# 06 footprint
	fw = 260
	cols = 7
	rows = (len(ORDER) + cols - 1) // cols
	cellh = 22 + 2 * fw
	fs = Image.new("RGB", (cols * (fw + 8) + 8, 46 + rows * cellh), (255, 255, 255))
	d = ImageDraw.Draw(fs)
	d.text((10, 10), "Footprint check (%s): top (above) and front (below) orthographic; red = nominal footprint box / height, "
		   "blue = rubble limit 0.45 m (broken tiles)" % a.round, fill=(0, 0, 0), font=font(14))
	for i, pid in enumerate(ORDER):
		x = 8 + (i % cols) * (fw + 8)
		y = 46 + (i // cols) * cellh
		d.text((x, y + 3), pid, fill=(0, 0, 0), font=font(12))
		for j, v in enumerate(("fp_top", "fp_front")):
			p = R / ("%s_%s.png" % (pid, v))
			if p.exists():
				fs.paste(Image.open(p).convert("RGB").resize((fw, fw)), (x, y + 22 + j * fw))
	fs.save(O / "06_footprint.png")
	for f in sorted(O.glob("0*.png")):
		print("wrote", f, Image.open(f).size)


if __name__ == "__main__":
	main()
