#!/usr/bin/env python3
"""Speckle and penumbra metrics of tools/shadow_look.sh output dirs (B121). Usage: tools/shadow_metrics.py <dir> [<dir> ...]
shadow_dots / tank_hf (the numbers that count): lit-ground pixels embedded in the ground shadow per 10 000 crop pixels, and the fine-noise energy
(mean |luma - 3x3 median|) over the tank pixels (wells included). `isolated` / `hf_all` are the older, texture-dominated versions.
For every <subject>_h<heading>_<zoom>.png (centre crop 300x200 px at the default zoom, 220x150 at far):
  dots  = isolated outlier pixels: |luma - 3x3 median| > 12 (0..255) while the 8 neighbours differ from each other by less than 12
          (a dither dot in a flat shadow / ground area; textures and edges do not count), per 10 000 crop pixels;
  hf    = mean |luma - 3x3 median| over the crop (all fine noise, includes the texture itself: compare between dirs, not to zero).
For `block_*` (the 20 m wall): width of the shadow's far edge on the ground in px (10 % -> 90 % of the profile averaged over 120 rows),
  the dark level (luma of the shadow, 0..255) and the lit ground level, and `edge_sd` = std over rows of the luma in the penumbra (dither).
Prints one line per dir with the mean over the images of each kind."""
import sys, glob, os, re
import numpy as np
from PIL import Image


def luma(path):  # noqa
    a = np.asarray(Image.open(path).convert("RGB"), dtype=np.float32)
    return 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]


def shifts(a):
    h, w = a.shape
    return [a[1 + dy:h - 1 + dy, 1 + dx:w - 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1)]


def crop(a, zoom):
    h, w = a.shape[:2]
    cw, ch = (300, 200) if zoom != "far" else (220, 150)
    return a[h // 2 - ch // 2:h // 2 + ch // 2, w // 2 - cw // 2:w // 2 + cw // 2]


def box_sum(m, r):
    """Sum of the (2r+1)^2 window around every pixel (zero padded)."""
    p = np.pad(m.astype(np.int32), r)
    h, w = m.shape
    out = np.zeros((h, w), dtype=np.int32)
    for dy in range(2 * r + 1):
        for dx in range(2 * r + 1):
            out += p[dy:dy + h, dx:dx + w]
    return out


def ground_dots(rgb):
    """Lit-ground-coloured pixels embedded in the ground shadow (>= 17 of the 24 neighbours in the 5x5 are shadow): the dither dots of B121.
    Returns (dots per 10 000 pixels, mean |luma - 3x3 median| over the non-ground pixels = the tank, its wells and its shadowed parts)."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    l = 0.2126 * r + 0.7152 * g + 0.0722 * b
    ground = (g > r * 1.05) & (g > b * 1.25)
    shadow = (g > r * 1.1) & (l < 70)
    lit = ground & (l > 90)
    dots = lit & (box_sum(shadow, 2) >= 17)
    s9 = shifts(l)
    med = np.median(np.stack(s9), axis=0)
    hf = np.abs(s9[4] - med)
    tank = ~(ground | shadow)[1:-1, 1:-1]
    return dots.sum() * 10000.0 / dots.size, float(hf[tank].mean()) if tank.any() else 0.0


def speckle(a):
    s = shifts(a)
    med = np.median(np.stack(s), axis=0)
    centre = s[4]
    nb = np.stack([s[i] for i in range(9) if i != 4])
    flat = (nb.max(axis=0) - nb.min(axis=0)) < 12
    dots = (np.abs(centre - med) > 12) & flat
    return dots.sum() * 10000.0 / dots.size, np.abs(centre - med).mean()


def edge(a):
    """Profile along x of the shadow's far edge; the wall's shadow falls east (+x on screen). Rows are averaged first, so the dither only shows in
    `sd` (std over rows of the luma inside the penumbra), the width is the geometric one."""
    h, w = a.shape
    rows = a[h // 2 - 60:h // 2 + 60, :]
    prof = rows.mean(axis=0)
    x0 = w // 2
    seg = prof[x0:x0 + 300]
    dark = float(np.percentile(seg, 5))
    lit = float(np.median(seg[-40:]))
    mid = dark + 0.5 * (lit - dark)
    i = int(np.nonzero(seg < mid)[0].max())   # last dark pixel = the far edge
    lo, hi = dark + 0.1 * (lit - dark), dark + 0.9 * (lit - dark)
    xs = np.arange(max(0, i - 40), min(len(seg), i + 40))
    ys = seg[xs]
    a10 = xs[np.nonzero(ys < lo)[0].max()] if (ys < lo).any() else xs[0]
    a90 = xs[np.nonzero(ys < hi)[0].max()] + 1
    band = rows[:, x0 + a10:x0 + a90 + 1]
    sd = float(band.mean(axis=1).std())
    return float(a90 - a10), dark, lit, sd


def main():
    for d in sys.argv[1:]:
        res = {}
        for f in sorted(glob.glob(os.path.join(d, "*.png"))):
            m = re.match(r"(.+)_h(\d+)_(default|far|close)\.png", os.path.basename(f))
            if not m:
                continue
            sub, _, zoom = m.groups()
            rgb = np.asarray(Image.open(f).convert("RGB"), dtype=np.float32)
            a = luma(f)
            if sub == "block":
                w, dark, lit, sd = edge(a)
                res.setdefault((sub, zoom), []).append((w, dark, lit, sd))
            else:
                dots, hf = speckle(crop(a, zoom))
                gd, thf = ground_dots(crop(rgb, zoom))
                res.setdefault((sub, zoom), []).append((dots, hf, gd, thf))
        print("== " + d)
        for (sub, zoom), v in sorted(res.items()):
            m = np.mean(np.array(v), axis=0)
            if sub == "block":
                print("  %-7s %-7s edge width %5.1f px  dark %5.1f lit %5.1f  edge_sd %.2f" % (sub, zoom, *m))
            else:
                print("  %-7s %-7s shadow_dots/10k %6.2f  tank_hf %5.2f   [isolated %5.2f hf_all %5.2f] (n=%d)" % (sub, zoom, m[2], m[3], m[0], m[1], len(v)))


if __name__ == "__main__":
    main()
