#!/usr/bin/env python3
"""Draw the unapproved lanes_01 idea as a simple minimap (own-work, Pillow)."""

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, PngImagePlugin

DATA = json.loads((Path(__file__).resolve().parents[1] / "lanes_01_draft.json").read_text())
OUT = Path("/data/panzer_lanes/review/2026-11-30_map_schematic/01_schematic.png")
W, H, S = 1600, 800, 2
BG, INK = "#e3e6cc", "#30382e"
BLUE, RED = "#2866a5", "#bd4942"
GREY, GREY_EDGE = "#969b92", "#686f68"
im = Image.new("RGB", (W * S, H * S), BG)
d = ImageDraw.Draw(im)


def font(size, bold=False):
    name = "DejaVuSans" + ("-Bold" if bold else "") + ".ttf"
    return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/" + name, size * S)


def line(points, color, width):
    d.line([(round(x * S), round(y * S)) for x, y in points],
           fill=color, width=round(width * S), joint="curve")


def box(bounds, fill, outline=None, width=1, radius=0):
    bounds = tuple(round(v * S) for v in bounds)
    if radius:
        d.rounded_rectangle(bounds, radius=radius * S, fill=fill,
                            outline=outline, width=width * S)
    else:
        d.rectangle(bounds, fill=fill, outline=outline, width=width * S)


def circle(x, y, r, fill, outline=None, width=1):
    d.ellipse(((x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S),
              fill=fill, outline=outline, width=width * S)


def text(x, y, value, size=20, color=INK, bold=False, anchor="mm"):
    d.text((x * S, y * S), value, font=font(size, bold), fill=color, anchor=anchor)


def xy(point):
    # Schematic: horizontal distances retain the scale bar; vertical spacing is compressed.
    return 800 + point[0] * 2.4, 410 + point[1] * 1.9


def arrow(a, b, color, width=6, head=13):
    line([a, b], color, width)
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    points = [b, (b[0] - head * ux + head * .57 * uy,
                  b[1] - head * uy - head * .57 * ux),
              (b[0] - head * ux - head * .57 * uy,
               b[1] - head * uy + head * .57 * ux)]
    d.polygon([(x * S, y * S) for x, y in points], fill=color)


def bunker(point, color, label_offset, anchor="mm"):
    x, y = xy(point)
    box((x - 16, y - 16, x + 16, y + 16), color, "#f4f5e9", 2)
    text(x, y, "AT", 13, "#ffffff", True)
    text(x + label_offset[0], y + label_offset[1], "AT bunker", 18, anchor=anchor)


title = ("lanes_01 idea: main lane through a village, flank route through fields, "
         "depots in each half")
assert d.textlength(title, font=font(23, True)) < 1520 * S
text(800, 39, title, 23, bold=True)
text(800, 80, "Draft for discussion · icons enlarged · two routes, crossing at Mid",
     18, color="#59604f")

# Route polylines and objective anchors come directly from the unchanged proposal.
p = DATA["proposal"]
paths = {path["id"]: [xy(q) for q in path["points"]] for path in p["paths"]}
line(paths["field"], "#9a844e", 27)
line(paths["field"], "#d4bf83", 21)
line(paths["main"], "#6d7068", 36)
line(paths["main"], "#b4b6a8", 30)

# Eight grey cover shapes: four point-symmetric pairs, not new blocking geometry.
obstacles = {o["id"]: o for o in DATA["obstacles"]}
for name in ["house_w2", "house_e2", "house_w4", "house_e4"]:
    o = obstacles[name]
    x, y = xy(o["center"])
    sx, sy = o["size"][0] * 2.4, o["size"][1] * 1.9
    box((x - sx / 2, y - sy / 2, x + sx / 2, y + sy / 2), GREY, GREY_EDGE, 2)
for name in ["wall_mid_w", "wall_mid_e"]:
    x, y = xy(obstacles[name]["center"])
    box((x - 4, y - 9, x + 4, y + 9), "#777f78")
for name in ["hedge_w2", "hedge_e2"]:
    x, y = xy(obstacles[name]["center"])
    box((x - 32, y - 5, x + 32, y + 5), "#92998c", GREY_EDGE, 1, 3)

# Opposing arrows on both routes, coloured by their originating team.
arrow((586, 410), (659, 410), BLUE)
arrow((1014, 410), (941, 410), RED)
arrow((526, 229.5), (594, 229.5), BLUE)
arrow((1074, 590.5), (1006, 590.5), RED)

for hq, country in zip(p["hqs"], ["Germany", "Allies"]):
    color = BLUE if hq["team"] == 0 else RED
    x, y = xy(hq["pos"])
    box((x - 46, y - 36, x + 46, y + 36), color, "#f4f5e9", 3, 8)
    text(x, y - 13, country, 16, "#ffffff", True)
    text(x, y + 14, "HQ", 28, "#ffffff", True)
    offset, anchor = ((24, 0), "lm") if hq["team"] == 0 else ((-24, 0), "rm")
    for point in hq["bunkers"]:
        bunker(point, color, offset, anchor)
for depot in p["depots"]:
    color = BLUE if depot["team"] == 0 else RED
    x, y = xy(depot["pos"])
    circle(x, y, 29, "#f4f4e8", color, 4)
    text(x, y, "Depot", 16, color, True)
    bunker(depot["bunker"], color, (0, 33 if depot["team"] == 0 else -33))

circle(800, 410, 7, "#f7f7ed", INK, 2)
text(819, 354, "Mid", 23, bold=True)
line([(812, 370), (804, 394)], INK, 2)
text(345, 410, "Main lane (village)", 19, bold=True)
text(523, 191, "Flank route (fields)", 22, color="#68562c", bold=True)
text(638, 333, "village houses", 19, color="#4e574d")
text(1040, 462, "village houses", 19, color="#4e574d")
line([(958, 462), (938, 458)], "#697063", 1)
text(517, 324, "hedges", 19, color="#4e574d")
text(1083, 497, "hedges", 19, color="#4e574d")
text(730, 465, "low walls", 18, color="#4e574d")
text(730, 488, "(hull-down)", 18, color="#4e574d")
text(355, 579, "open field", 24, color="#737b60")
text(355, 608, "Tanks can move off either route", 17, color="#69735b")

box((1055, 118, 1516, 287), "#eff0df", "#aab099", 1, 10)
text(1077, 143, "Legend", 22, bold=True, anchor="lm")
circle(1089, 181, 11, "#f4f4e8", BLUE, 3)
text(1114, 181, "Depot: capture point", 18, anchor="lm")
box((1078, 205, 1100, 227), BLUE)
text(1114, 216, "AT bunker: anti-tank defence", 18, anchor="lm")
arrow((1077, 253), (1100, 253), BLUE, 4, 8)
arrow((1133, 253), (1110, 253), RED, 4, 8)
text(1148, 253, "Vehicle waves", 18, anchor="lm")

# Full width is 600 m; the HQ road is 520 m, and the full field route is longer.
line([(90, 738), (330, 738)], INK, 4)
line([(90, 730), (90, 746)], INK, 3)
line([(330, 730), (330, 746)], INK, 3)
text(210, 712, "100 m", 19, bold=True)
text(1010, 727, "a medium tank crosses the map in about 55 s", 22, bold=True)
text(1010, 758, "Illustrative: 600 m across bounds at 11 m/s; route travel times differ.",
     16, color="#59604f")

OUT.parent.mkdir(parents=True, exist_ok=True)
meta = PngImagePlugin.PngInfo()
meta.add_text("description", "Own-work schematic from lanes_01_draft.json; proposal only.")
meta.add_text("source", "design/proposals/tools/map_schematic.py")
im.resize((W, H), Image.Resampling.LANCZOS).save(OUT, pnginfo=meta)
print(OUT)
