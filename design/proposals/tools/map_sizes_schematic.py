#!/usr/bin/env python3
"""Own-work, Pillow-only map proposal schematic. No game-schema changes."""

import hashlib
import math
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, PngImagePlugin

ROOT = Path(__file__).resolve().parents[3]
OUT = Path("/data/panzer_lanes/review/2026-11-30_map_sizes")
OLD = Path("/data/panzer_lanes/review/2026-11-30_map_schematic/01_schematic.png")
W, H, S = 1920, 1400, 2
BG, INK, PAPER = "#e3e6cc", "#30382e", "#f7f6e9"
BLUE, RED = "#2866a5", "#bd4942"

NORTH = [(-400, 0), (-300, -200), (0, -200), (300, -200), (400, 0)]
CENTRE = [(-400, 0), (400, 0)]
SOUTH = [(x, -z) for x, z in NORTH]
DEPOTS = [(x, z) for x in (-220, 220) for z in (-200, 0, 200)]
PAIRS = {
    "supply": [(-140, -95), (140, 95)],
    "repair": [(-300, 95), (300, -95)],
    "observe": [(-50, 95), (50, -95)],
}
NAMES = {
    "supply": ("Supply", "Gold while held"),
    "repair": ("Repair", "Heal here"),
    "observe": ("Observe", "Local team sight"),
}

im = Image.new("RGB", (W * S, H * S), BG)
d = ImageDraw.Draw(im)


def font(size, bold=False):
    suffix = "-Bold" if bold else ""
    return ImageFont.truetype(
        f"/usr/share/fonts/truetype/dejavu/DejaVuSans{suffix}.ttf", size * S
    )


def text(x, y, value, size=22, color=INK, bold=False, anchor="mm"):
    d.text(
        (x * S, y * S), value, font=font(size, bold),
        fill=color, anchor=anchor,
    )


def line(points, color=INK, width=2):
    d.line(
        [(round(x * S), round(y * S)) for x, y in points],
        fill=color, width=width * S, joint="curve",
    )


def box(bounds, fill, outline=None, width=1, radius=0):
    bounds = tuple(round(v * S) for v in bounds)
    if radius:
        d.rounded_rectangle(
            bounds, radius=radius * S, fill=fill,
            outline=outline, width=width * S,
        )
    else:
        d.rectangle(bounds, fill=fill, outline=outline, width=width * S)


def circle(x, y, radius, fill, outline=None, width=1):
    d.ellipse(
        ((x - radius) * S, (y - radius) * S,
         (x + radius) * S, (y + radius) * S),
        fill=fill, outline=outline, width=width * S,
    )


def polygon(points, fill):
    d.polygon(
        [(round(x * S), round(y * S)) for x, y in points], fill=fill
    )


def xy(point):
    # Equal scale on both axes: north is negative z.
    return 710 + point[0] * 1.4, 670 + point[1] * 1.4


def arrow(a, b, color):
    line([a, b], color, 7)
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    polygon([
        b,
        (b[0] - 17 * ux + 10 * uy, b[1] - 17 * uy - 10 * ux),
        (b[0] - 17 * ux - 10 * uy, b[1] - 17 * uy + 10 * ux),
    ], color)


def dashed(bounds):
    x, y, right, bottom = bounds
    edges = [
        ((x, y), (right, y)), ((right, y), (right, bottom)),
        ((right, bottom), (x, bottom)), ((x, bottom), (x, y)),
    ]
    for a, b in edges:
        length = math.dist(a, b)
        for start in range(0, int(length), 14):
            end = min(start + 8, length)
            line([
                (a[0] + (b[0] - a[0]) * start / length,
                 a[1] + (b[1] - a[1]) * start / length),
                (a[0] + (b[0] - a[0]) * end / length,
                 a[1] + (b[1] - a[1]) * end / length),
            ], "#8b8571")


def icon(x, y, kind):
    if kind == "supply":
        polygon([(x, y - 23), (x + 23, y),
                 (x, y + 23), (x - 23, y)], "#c6a33c")
        text(x, y, "$", 24, "#463d23", True)
    elif kind == "repair":
        box((x - 21, y - 21, x + 21, y + 21),
            "#47796e", PAPER, 2, 5)
        box((x - 4, y - 13, x + 4, y + 13), PAPER)
        box((x - 13, y - 4, x + 13, y + 4), PAPER)
    elif kind == "observe":
        polygon([(x, y - 25), (x + 25, y + 22),
                 (x - 25, y + 22)], "#756288")
        circle(x, y + 5, 9, PAPER)
        circle(x, y + 5, 4, "#756288")
    elif kind == "depot":
        circle(x, y, 23, PAPER, INK, 3)
        text(x, y, "D", 22, bold=True)


def check_geometry():
    def negate(points):
        return [(-x, -z) for x, z in points]

    assert negate(NORTH) == list(reversed(SOUTH))
    assert negate(CENTRE) == list(reversed(CENTRE))
    assert set(DEPOTS) == set(negate(DEPOTS))
    for pair in PAIRS.values():
        assert pair[1] == (-pair[0][0], -pair[0][1])
    assert xy((100, 0))[0] - xy((0, 0))[0] == 140
    assert xy((0, 100))[1] - xy((0, 0))[1] == 140
    for point in NORTH + SOUTH + CENTRE + DEPOTS + sum(PAIRS.values(), []):
        assert -450 <= point[0] <= 450 and -300 <= point[1] <= 300
    outer = sum(math.dist(a, b) for a, b in zip(NORTH, NORTH[1:]))
    assert math.isclose(outer, 2 * math.hypot(100, 200) + 600)
    assert round(outer) == 1047
    assert round(outer / 11) == 95
    assert round(outer / 2) == 524
    assert round(outer / 22) == 48
    return outer


def draw_header():
    text(60, 51, "front_01 · Three routes, more room to manoeuvre",
         38, bold=True, anchor="lm")
    box((60, 91, 1860, 140), "#f1dec3", radius=7)
    text(80, 116,
         "DRAFT — NOT APPROVED  |  Supply, repair and observation sites "
         "are proposed, NOT implemented.",
         23, "#6c482b", True, "lm")
    text(60, 178,
         "8v8–10v10 · 900 × 600 m · uniform metre scale · blue/red are team "
         "seats, not fixed factions", 23, anchor="lm")
    text(60, 214,
         "Goal: push vehicle waves along any of the three lanes "
         "to the opposing HQ.", 23, bold=True, anchor="lm")


def draw_map():
    box((80, 250, 1340, 1090), "#dbe0bf", "#9ca687", 2)

    # Scenic field footprints, not terrain buffs.
    for point in [(-140, 20), (140, -20)]:
        x, y = xy(point)
        box((x - 92, y - 72, x + 92, y + 72), "#d8d6aa", radius=10)
        for offset in (-50, -25, 0, 25, 50):
            line([(x - 78, y + offset), (x + 78, y + offset)],
                 "#cccca4", 1)

    # Every functional motif footprint has a 180-degree partner.
    for x, z in [(-360, -262), (-328, -244), (-292, -269)]:
        for point in [(x, z), (-x, -z)]:
            px, py = xy(point)
            box((px - 13, py - 10, px + 13, py + 10),
                "#989b8d", "#666e61", 2)
            line([(px - 13, py), (px + 13, py)], "#70786a")

    for x, z in [(288, -252), (311, -266), (334, -245), (352, -272)]:
        for point in [(x, z), (-x, -z)]:
            px, py = xy(point)
            circle(px, py, 17, "#95a27e", "#6e815e", 2)
            circle(px - 4, py - 4, 7, "#a7b18d")

    for a, b in [
        ((-160, -155), (-105, -155)),
        ((-100, -270), (-45, -270)),
    ]:
        for p, q in [(a, b), ((-a[0], -a[1]), (-b[0], -b[1]))]:
            line([xy(p), xy(q)], "#83936c", 9)

    for x, y, label in [
        (249, 350, "Village"), (1171, 990, "Village"),
        (1172, 350, "Woods"), (248, 990, "Woods"),
    ]:
        text(x, y, label, 19, "#606b52", True)
    text(535, 735, "Fields", 19, "#77794e")

    line([xy((0, -300)), xy((0, 300))], "#7a9d9d", 20)
    line([xy((0, -300)), xy((0, 300))], "#a6c2b7", 12)

    for path in (NORTH, SOUTH, CENTRE):
        line([xy(p) for p in path], "#8e8667", 36)
        line([xy(p) for p in path], "#c6bd95", 29)

    for z in (-200, 200):
        x, y = xy((0, z))
        box((x - 16, y - 16, x + 16, y + 16), "#b9c9b3")
        line([(x - 16, y), (x + 16, y)], "#ece8ca", 4)

    x, y = xy((0, 0))
    box((x - 30, y - 20, x + 30, y + 20),
        "#a9aa9c", "#626c63", 2)
    for offset in (-23, 23):
        line([(x - 31, y + offset), (x + 31, y + offset)],
             "#606960", 5)

    for y in (390, 670, 950):
        arrow((535, y), (625, y), BLUE)
        arrow((885, y), (795, y), RED)

    for x, y, label in [
        (710, 319, "North road"),
        (280, 596, "Centre crossing"),
        (710, 1018, "South hedgerow"),
    ]:
        width = d.textlength(label, font=font(25, True)) / S
        box((x - width / 2 - 12, y - 19,
             x + width / 2 + 12, y + 19), BG, radius=5)
        text(x, y, label, 25, bold=True)
    line([(280, 617), (280, 651)])

    text(710, 442, "Bypass ford", 19, bold=True)
    line([(710, 428), (710, 413)])
    text(820, 907, "Bypass ford", 19, bold=True)
    line([(820, 921), (820, 930), (710, 930), (710, 934)])
    text(710, 730, "PERMANENT bridge", 19, bold=True)
    line([(710, 716), (710, 693)])

    for point, color, label in [
        ((-400, 0), BLUE, "Blue seat"),
        ((400, 0), RED, "Red seat"),
    ]:
        x, y = xy(point)
        box((x - 58, y - 47, x + 58, y + 47),
            color, PAPER, 3, 9)
        text(x, y - 15, label, 18, PAPER, True)
        text(x, y + 16, "HQ", 31, PAPER, True)

    for point in DEPOTS:
        x, y = xy(point)
        circle(x, y, 41, PAPER, INK, 3)
        text(x, y, "Depot", 22, bold=True)

    for kind, points in PAIRS.items():
        for point in points:
            x, y = xy(point)
            icon(x, y, kind)
            top = y + 24
            card_x = x - 40 if point == (300, -95) else x
            line([(x, y + 22), (x, top + 2)], "#777c69")
            bounds = (card_x - 105, top, card_x + 105, top + 60)
            box(bounds, PAPER, radius=5)
            dashed(bounds)
            text(card_x, top + 11, "PROPOSED · NEUTRAL",
                 11, "#776248", True)
            text(card_x, top + 30, NAMES[kind][0], 22, bold=True)
            text(card_x, top + 49, NAMES[kind][1], 17)


def draw_scale():
    text(710, 1120,
         "900 m across bounds  ·  600 m north–south  ·  icons enlarged",
         20, "#59604f")
    line([(90, 1170), (230, 1170)], INK, 5)
    line([(90, 1160), (90, 1180)], INK, 3)
    line([(230, 1160), (230, 1180)], INK, 3)
    text(160, 1147, "100 m", 19, bold=True)
    text(285, 1170,
         "Same scale horizontally and vertically; no vertical squashing.",
         20, anchor="lm")


def draw_legend():
    box((1380, 250, 1860, 1190), "#eff0df", "#a8ae98", 2, 12)
    text(1404, 281, "Four objective types", 28, bold=True, anchor="lm")
    text(1404, 320, "Six lane depots + six extra sites.", 20, anchor="lm")

    box((1405, 346, 1437, 375), BLUE, radius=4)
    box((1448, 346, 1480, 375), RED, radius=4)
    text(1500, 361, "HQ = team base / target", 20, bold=True, anchor="lm")

    arrow((1408, 411), (1459, 411), BLUE)
    arrow((1459, 436), (1408, 436), RED)
    text(1490, 411, "Vehicle waves", 22, bold=True, anchor="lm")
    text(1490, 439, "Both directions · ALL 3 lanes", 18, anchor="lm")

    icon(1430, 495, "depot")
    text(1474, 481, "Depot ×6", 23, bold=True, anchor="lm")
    text(1474, 512, "Capture → heal + income", 19, anchor="lm")

    box((1398, 549, 1842, 587), "#efdfc8", radius=5)
    text(1420, 568, "PROPOSED · NOT IMPLEMENTED",
         19, "#6c482b", True, "lm")

    icon(1430, 627, "supply")
    text(1474, 612, "Supply dump ×2", 23, bold=True, anchor="lm")
    text(1474, 644, "Gold while held · reason to detour", 18, anchor="lm")

    icon(1430, 716, "repair")
    text(1474, 699, "Repair yard ×2", 23, bold=True, anchor="lm")
    text(1474, 731, "Heal here; no forward respawn", 18, anchor="lm")
    text(1474, 758, "or shop.", 18, anchor="lm")

    icon(1430, 820, "observe")
    text(1474, 803, "Observation post ×2", 22, bold=True, anchor="lm")
    text(1474, 836, "Local team spotting · 100 m nominal", 17, anchor="lm")
    text(1474, 863, "No global vision buff; no seeing", 18, anchor="lm")
    text(1474, 890, "through houses.", 18, anchor="lm")

    line([(1404, 925), (1836, 925)], "#a8ae98", 1)
    for y, label, size, bold in [
        (954, "River: 3 permanent ways across", 21, True),
        (986, "Centre bridge + north/south fords.", 19, False),
        (1015, "The bridge is never the only route.", 19, False),
        (1062, "Scenery = orientation, not buffs", 21, True),
        (1095, "Village NW/SE · woods SW/NE · fields.", 18, False),
        (1124, "Cover motifs rotate 180° with the map.", 18, False),
        (1153, "Lane themes do not give terrain buffs.", 18, False),
    ]:
        text(1404, y, label, size, bold=bold, anchor="lm")


def draw_travel():
    box((60, 1220, 1860, 1375), "#f2f0de", radius=12)
    text(85, 1249, "TRAVEL AT 11 m/s  ·  LOWER BOUNDS",
         23, bold=True, anchor="lm")
    text(85, 1289,
         "Full bounds: 900 m / 82 s     HQ → HQ straight: 800 m / 73 s"
         "     HQ → HQ outer: 1,047 m / 95 s", 22, anchor="lm")
    text(85, 1323,
         "HQ → centre: 400 m / 36 s     Centre lane → outer: 200 m / 18 s"
         "     HQ → outer midpoint: 524 m / 48 s", 21, anchor="lm")
    text(85, 1354,
         "Constant-speed estimates from HQ anchors. Excludes acceleration, "
         "turns, obstacles, stops and combat.", 18, "#59604f", anchor="lm")


def copy_comparison():
    if not OLD.is_file():
        subprocess.run(
            [sys.executable,
             str(ROOT / "design/proposals/tools/map_schematic.py")],
            cwd=ROOT, check=True,
        )
    if not OLD.is_file():
        raise FileNotFoundError(f"Existing generator did not create {OLD}")

    target = OUT / "02_lanes_01_5v5.png"
    shutil.copyfile(OLD, target)
    assert hashlib.sha256(OLD.read_bytes()).digest() == hashlib.sha256(
        target.read_bytes()
    ).digest()


def main():
    outer = check_geometry()
    OUT.mkdir(parents=True, exist_ok=True)
    draw_header()
    draw_map()
    draw_scale()
    draw_legend()
    draw_travel()

    metadata = PngImagePlugin.PngInfo()
    metadata.add_text(
        "description",
        "Own-work Pillow schematic. Draft, not approved. All six extra "
        "sites proposed, neutral initially, not implemented. Exact "
        "specified anchors; uniform 1.4 px/m. Document input, not game schema.",
    )
    metadata.add_text("outer_geometry_m", str(outer))
    metadata.add_text("source", "design/proposals/tools/map_sizes_schematic.py")
    im.resize((W, H), Image.Resampling.LANCZOS).save(
        OUT / "01_front_01_schematic.png", pnginfo=metadata
    )
    copy_comparison()
    print("PASS: geometry, symmetry, metric scale and unchanged comparison.")
    print(OUT)


if __name__ == "__main__":
    main()
