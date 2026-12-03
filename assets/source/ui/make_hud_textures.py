"""HUD theme textures (ADR 0044): small nine-patch plates for the map-table / radio theme and the two faction skins.

Own work: procedural numpy noise with a fixed seed, no downloads. Adapted from the mockup generator of the HUD round
(`make_textures2.py`). Output is small on purpose (<= 132 px) so the HUD costs next to nothing in VRAM.

Run (from anywhere): python3 assets/source/ui/make_hud_textures.py   -> assets/ui/<theme>/*.png
Deterministic: the same script gives the same bytes. Nine-patch margins live in data/view/hud_themes.json, not here.
"""
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "ui"))
rng = np.random.default_rng(1944)
N = 128
ky = np.fft.fftfreq(N)[:, None]
kx = np.fft.fftfreq(N)[None, :]


def tile_noise(scale, octaves=3, aniso=(1.0, 1.0)):
    """Tileable 0..1 noise (the FFT makes it wrap); scale = feature size in px."""
    acc = np.zeros((N, N))
    amp = 1.0
    for o in range(octaves):
        f = np.fft.fft2(rng.standard_normal((N, N)))
        k = np.sqrt((kx * aniso[0]) ** 2 + (ky * aniso[1]) ** 2)
        filt = np.exp(-(k / ((1.0 / scale) * 2 ** o)) ** 2)
        n = np.real(np.fft.ifft2(f * filt))
        n = (n - n.mean()) / (n.std() + 1e-9)
        acc += n * amp
        amp *= 0.5
    return (acc - acc.min()) / (acc.max() - acc.min())


def col(rgb, m, lo, span):
    return np.array(rgb, float)[None, None, :] * (lo + span * m[..., None])


def fibres():
    f = np.asarray(Image.fromarray((rng.random((N, N)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)), float) / 255 - 0.5
    return f


# ---- base materials (N x N x 3, 0..255) ------------------------------------------------------------------------
def make_materials():
    m = {}
    g = tile_noise(15, 4, aniso=(1.0, 0.04))
    rings = 0.5 + 0.5 * np.sin(g * 38.0)
    m["wood"] = np.array([86, 56, 34], float)[None, None, :] * (0.62 + 0.30 * rings[..., None] + 0.18 * g[..., None]) \
        + rng.standard_normal((N, N, 1)) * 2
    pm = tile_noise(30, 4)
    fib = fibres()
    m["paper"] = col([214, 210, 180], pm, 0.92, 0.09) + fib[..., None] * 7
    m["slip"] = col([206, 194, 158], pm, 0.94, 0.07) + fib[..., None] * 8
    crack = np.abs(tile_noise(4, 2) - 0.5) < 0.02
    olive = col([58, 62, 44], tile_noise(25, 3), 0.92, 0.12)
    olive[crack] *= 0.88
    olive += rng.standard_normal((N, N, 1)) * 1.0
    m["radio"] = olive * 0.62 + np.array([12, 14, 9], float)[None, None, :] * 0.38   # the .38 darkening of the mockup
    m["tin"] = col([170, 170, 158], tile_noise(30, 3), 0.9, 0.16) + rng.standard_normal((N, N, 1)) * 2
    chips = tile_noise(8, 3) > 0.83
    grey = col([60, 64, 66], tile_noise(30, 3), 0.86, 0.22) + rng.standard_normal((N, N, 1)) * 1.8
    grey[chips] *= 1.18
    m["grey"] = grey * 0.9
    od = col([66, 68, 40], tile_noise(30, 3), 0.86, 0.22) + rng.standard_normal((N, N, 1)) * 1.8
    od[chips] *= 1.15
    m["olive_drab"] = od * 0.9
    return m


def crop(mat, w, h):
    """w x h float RGB tile-cropped from a material."""
    reps_y = -(-h // N)
    reps_x = -(-w // N)
    return np.tile(mat, (reps_y, reps_x, 1))[:h, :w].copy()


def rounded_alpha(w, h, radius):
    a = np.ones((h, w))
    if radius <= 0:
        return a
    r = radius
    yy, xx = np.mgrid[0:h, 0:w]
    for x0, x1, y0, y1, cx, cy in ((0, r, 0, r, r - 0.5, r - 0.5), (w - r, w, 0, r, w - r - 0.5 + 1, r - 0.5),
                                   (0, r, h - r, h, r - 0.5, h - r - 0.5 + 1), (w - r, w, h - r, h, w - r - 0.5 + 1, h - r - 0.5 + 1)):
        in_corner = (xx >= x0) & (xx < x1) & (yy >= y0) & (yy < y1)
        d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
        a = np.where(in_corner & (d > r - 0.2), 0.0, a)
    return a


def plate(rgb, radius=0, bevel=1, outline=1, inset=False, outline_rgb=(0, 0, 0)):
    """RGBA uint8 from an h x w x 3 body: black outline, 1 px light / dark bevel (reversed for inset)."""
    h, w = rgb.shape[:2]
    img = rgb.copy()
    hi = np.array([240, 235, 205], float)
    lo = np.array([0, 0, 0], float)
    top_left, bottom_right = (lo, hi) if inset else (hi, lo)
    amt_tl, amt_br = (0.35, 0.18) if inset else (0.18, 0.45)
    for b in range(bevel):
        o = outline + b
        img[o, o:w - o] = img[o, o:w - o] * (1 - amt_tl) + top_left * amt_tl
        img[o:h - o, o] = img[o:h - o, o] * (1 - amt_tl) + top_left * amt_tl
        img[h - 1 - o, o:w - o] = img[h - 1 - o, o:w - o] * (1 - amt_br) + bottom_right * amt_br
        img[o:h - o, w - 1 - o] = img[o:h - o, w - 1 - o] * (1 - amt_br) + bottom_right * amt_br
    ol = np.array(outline_rgb, float)
    for o in range(outline):
        img[o, :] = ol
        img[h - 1 - o, :] = ol
        img[:, o] = ol
        img[:, w - 1 - o] = ol
    alpha = rounded_alpha(w, h, radius) * 255
    return np.dstack([np.clip(img, 0, 255), alpha]).astype(np.uint8)


def round_plate(n, rgb, outline_rgb, ss=8):
    """n x n RGBA: an antialiased round plate with a 1 px outline that follows the circle (supersampled), nothing outside it."""
    big = n * ss
    yy, xx = np.mgrid[0:big, 0:big]
    d = np.sqrt((xx + 0.5 - big / 2) ** 2 + (yy + 0.5 - big / 2) ** 2) / ss
    r = n / 2.0
    inside = (d <= r).astype(float)
    ring = ((d <= r) & (d > r - 1.0)).astype(float)
    colour = np.array(rgb, float) * (1 - ring[..., None]) + np.array(outline_rgb, float) * ring[..., None]
    cov = inside.reshape(n, ss, n, ss).mean(axis=(1, 3))                                    # coverage 0..1 per pixel
    summed = (colour * inside[..., None]).reshape(n, ss, n, ss, 3).sum(axis=(1, 3)) / (ss * ss)
    rgb_out = np.clip(summed / np.maximum(cov[..., None], 1e-6), 0, 255)                    # colour of the covered part (not darkened at the rim)
    return np.dstack([rgb_out, cov * 255]).astype(np.uint8)


def inner_shadow(img, depth, strength):
    """Darkens the inside edge of an RGBA image (a sunk field)."""
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)).astype(float)
    k = 1.0 - strength * np.clip(1.0 - d / depth, 0, 1)
    out = img.astype(float)
    out[..., :3] *= k[..., None]
    return out.astype(np.uint8)


def save(rgba, theme, name):
    d = os.path.join(ROOT, theme)
    os.makedirs(d, exist_ok=True)
    Image.fromarray(np.asarray(rgba, np.uint8), "RGBA").save(os.path.join(d, name), optimize=True)


def flat(w, h, rgb, a=255):
    out = np.zeros((h, w, 4))
    out[..., :3] = rgb
    out[..., 3] = a
    return out.astype(np.uint8)


def paint_rect(img, x0, y0, x1, y1, rgb, a=255):
    img[y0:y1, x0:x1, :3] = rgb
    img[y0:y1, x0:x1, 3] = a


def main():
    mat = make_materials()

    # ---------------- map table / radio ----------------
    # wood frame: 10 px walnut around a dark radio-paint field (the menu / big panel backing)
    w = h = 96
    body = crop(mat["wood"], w, h) * 0.85
    img = plate(body, radius=2, bevel=1)
    field = plate(crop(mat["radio"], w - 20, h - 20), radius=0, bevel=1, outline=1, inset=True)
    field = inner_shadow(field, 5, 0.45)
    img[10:h - 10, 10:w - 10] = field
    save(img, "map_table", "wood_frame.png")

    # a wooden counter token for the item slots
    save(plate(crop(mat["wood"], 48, 48) * 0.78, radius=3, bevel=2), "map_table", "wood_counter.png")
    save(plate(crop(mat["paper"], 96, 96), radius=1, bevel=1, outline=1, outline_rgb=(29, 26, 18)), "map_table", "map_paper.png")
    save(plate(crop(mat["radio"], 96, 96), radius=3), "map_table", "radio_panel.png")
    slip = plate(crop(mat["slip"], 96, 64), radius=1, bevel=1, outline=1, outline_rgb=(40, 32, 20))
    slip[-3:, :, :3] = (slip[-3:, :, :3] * 0.8).astype(np.uint8)   # a thin shadow edge under the slip
    save(slip, "map_table", "telegram_slip.png")
    tin = crop(mat["tin"], 64, 64)
    yy, xx = np.mgrid[0:64, 0:64]
    glow = np.clip(1.0 - np.sqrt((xx - 22) ** 2 + (yy - 19) ** 2) / 60.0, 0, 1)   # radial tin gradient like the mockup
    tin = tin * (0.62 + 0.55 * glow[..., None])
    save(plate(tin, radius=7, bevel=2), "map_table", "tin_counter.png")
    nf = plate(flat(48, 48, (14, 20, 12))[..., :3].astype(float), radius=2, bevel=1, inset=True)
    nf = inner_shadow(nf, 6, 0.5)
    save(nf, "map_table", "number_field.png")
    save(plate(crop(mat["radio"], 64, 48) * 2.0, radius=3), "map_table", "button.png")
    save(plate(crop(mat["radio"], 64, 48) * 1.5, radius=3, inset=True), "map_table", "button_pressed.png")

    # step 2a (HUD layout): the clock dial window (backlit paper), a small key plate, the minimap's wooden map frame
    dial = crop(mat["paper"], 64, 40) * np.array([1.03, 0.97, 0.80])[None, None, :]
    yy, xx = np.mgrid[0:40, 0:64]
    glow = np.clip(1.0 - np.sqrt(((xx - 32) / 40.0) ** 2 + ((yy - 20) / 26.0) ** 2), 0, 1)   # lit from the middle, darker at the rim
    dial = dial * (0.78 + 0.28 * glow[..., None])
    save(inner_shadow(plate(dial, radius=2, bevel=1, inset=True), 5, 0.35), "map_table", "dial.png")
    save(plate(crop(mat["tin"], 24, 24) * 1.05, radius=3, bevel=1), "map_table", "key_badge.png")
    w = h = 96
    mf = plate(crop(mat["wood"], w, h) * 0.85, radius=2, bevel=1)
    field = inner_shadow(plate(crop(mat["paper"], w - 24, h - 24), radius=0, bevel=1, inset=True, outline_rgb=(29, 26, 18)), 4, 0.25)
    mf[12:h - 12, 12:w - 12] = field
    save(mf, "map_table", "map_frame.png")

    # ---------------- faction: German (panzer grey, white stencil bar, black number block) ----------------
    w, h = 124, 64
    pan = plate(crop(mat["grey"], w, h), radius=0, bevel=1)
    # (the white stencil dash row under the top edge is drawn from code now: game/ui/panel_decor.gd, `decor.dashes` in hud_themes.json,
    # in whole screen pixels; a stretched texture row ended in a stub and had an uneven pitch at 1440)
    save(pan, "faction_german", "panel.png")
    bar = np.zeros((8, 128, 4), np.uint8)
    for x in range(128):
        if x % 50 < 44:
            bar[:, x] = (233, 232, 223, 235)
    save(bar, "faction_german", "stencil_bar.png")
    save(plate(crop(mat["grey"], 64, 48) * 1.7, radius=0), "faction_german", "button.png")
    save(plate(crop(mat["grey"], 64, 48) * 1.3, radius=0, inset=True), "faction_german", "button_pressed.png")
    nb = plate(flat(48, 40, (17, 17, 17))[..., :3].astype(float), radius=0, bevel=0)
    nb[3, 3:-3, :3] = nb[-4, 3:-3, :3] = (233, 232, 223)   # 1.5 px white keyline inside the black block
    nb[3:-3, 3, :3] = nb[3:-3, -4, :3] = (233, 232, 223)
    nb[4, 4:-4, :3] = nb[-5, 4:-4, :3] = (150, 150, 145)
    save(nb, "faction_german", "number_block.png")

    kb = plate(flat(24, 24, (17, 17, 17))[..., :3].astype(float), radius=0, bevel=0)
    kb[2, 2:-2, :3] = kb[-3, 2:-2, :3] = (233, 232, 223)
    kb[2:-2, 2, :3] = kb[2:-2, -3, :3] = (233, 232, 223)
    save(kb, "faction_german", "key_badge.png")

    # ---------------- faction: Allied (olive drab planks, crate stencil brackets, dark number field) ----------------
    w, h = 128, 80
    od = crop(mat["olive_drab"], w, h)
    for y in range(16, h - 16):    # plank seams every 24 px in the stretchable middle (48 px = two planks)
        if (y - 16) % 24 == 23:
            od[y] *= 0.72
        elif (y - 16) % 24 == 0 and y > 16:
            od[y] = od[y] * 0.9 + np.array([255, 255, 230], float) * 0.1
    pan = plate(od, radius=0, bevel=1)
    cream = (239, 234, 219)
    # (the crate-stencil corner brackets are drawn from code now: game/ui/panel_decor.gd, `decor.brackets` in hud_themes.json, crisp in
    # whole screen pixels; a scaled texture gave soft arm ends at 1440)
    save(pan, "faction_allied", "panel.png")
    br = np.zeros((24, 24, 4), np.uint8)
    br[0:3, 0:20] = br[0:20, 0:3] = (*cream, 235)
    save(br, "faction_allied", "bracket.png")
    save(plate(crop(mat["olive_drab"], 64, 48) * 1.7, radius=0), "faction_allied", "button.png")
    save(plate(crop(mat["olive_drab"], 64, 48) * 1.3, radius=0, inset=True), "faction_allied", "button_pressed.png")
    nf = inner_shadow(plate(flat(48, 48, (10, 10, 10))[..., :3].astype(float), radius=0, bevel=1, inset=True), 6, 0.5)
    save(nf, "faction_allied", "number_field.png")
    save(round_plate(24, (239, 234, 219), (26, 26, 16)), "faction_allied", "key_badge.png")   # a round cream plate (the HUD draws its own now)
    print("hud textures ok ->", ROOT)


if __name__ == "__main__":
    main()
