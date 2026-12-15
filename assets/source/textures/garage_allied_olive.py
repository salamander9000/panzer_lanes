#!/usr/bin/env python3
"""Garage "unified Allied olive drab" albedo atlases (ADR 0065, proof: review hull_roster_2026-12-14/02_allied_paint).

Recolours the default-paint albedo atlas of a tank onto the m4_75 (Sherman) olive drab median #4d4728 with an HSV
quantile transfer: the hue / saturation / value distribution of the *painted surface* of the source tank is mapped
onto the same distribution of the m4_75 albedo, so surface detail, dirt and edge wear stay (just in Sherman colours);
hue and saturation spread are compressed toward the Sherman median. Pixels with saturation < ~0.10-0.25 fade out of
the change (weight w), so white stars / markings and grey weathering are kept; tracks are not sampled and the
metal / rubber cells (low saturation) stay as they were.

Inputs
  --src   assets/textures/tanks (default: next to this repo: ../../textures/tanks)
  --uvs   directory with uvs_<id>.npy: surface-sampled UV points (N x 2, glTF UV space, v up) of the game .glb
          (area weighted, ~200 points per m2, tracks excluded). These are NOT in the repo; they are made with a
          headless Blender run over assets/models/tanks/<id>.glb (import glTF, for each non-track mesh sample
          random points in every loop triangle and interpolate its UVs). Scratch copy:
          /data/art/work/panzer_lanes/allied_paint_2026-12-14/ (uvsamp.py, uvsamp2.py).
  --out   output directory; files are written as <id>_albedo_olive.png (2048 x 2048 RGB)
  ids     tank ids (default: the garage set below)

  python3 garage_allied_olive.py --uvs /data/art/work/panzer_lanes/allied_paint_2026-12-14 --out /tmp/x churchill comet
  python3 garage_allied_olive.py --measure ...   prints the painted-surface median of every tank only

Only tanks whose painted median is visibly off the Sherman olive get a file (UK: hue ~33 deg vs 47 deg; the US tanks
stuart / m24 / pershing measure the same olive, m7_priest ~10 % darker only: no file).
"""
import argparse, os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REF = 'm4_75'
GARAGE_SET = ['churchill', 'comet', 'crusader', 'matilda2']
ALL = ['m4_75', 'churchill', 'comet', 'crusader', 'matilda2', 'stuart', 'm24', 'pershing', 'm7_priest']
PAINT_S = 0.2        # a surface sample counts as "painted" above this saturation
FADE_LO, FADE_HI = 0.10, 0.25   # saturation range over which the change fades in
HUE_KEEP, HUE_SHIFT = 0.1, 0.006  # keep 10 % of the source hue spread; small warm offset (as in the proof)
SAT_KEEP = 0.4


def rgb_to_hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx = a.max(-1); mn = a.min(-1); d = mx - mn
    dd = np.where(d == 0, 1, d)
    h = np.where(mx == r, ((g - b) / dd) % 6, np.where(mx == g, (b - r) / dd + 2, (r - g) / dd + 4)) / 6
    h = np.where(d == 0, 0, h)
    s = np.where(mx == 0, 0, d / np.where(mx == 0, 1, mx))
    return np.stack([h, s, mx], -1)


def hsv_to_rgb(a):
    h, s, v = a[..., 0], a[..., 1], a[..., 2]
    i = np.floor(h * 6) % 6; f = h * 6 - np.floor(h * 6)
    p = v * (1 - s); q = v * (1 - f * s); t = v * (1 - (1 - f) * s)
    i = i.astype(int)
    r = np.choose(i, [v, q, p, p, t, v]); g = np.choose(i, [t, v, v, q, p, p]); b = np.choose(i, [p, p, t, v, v, q])
    return np.stack([r, g, b], -1)


def qmap(src, ref, x):
    qs = np.linspace(0, 1, 257)
    sq = np.quantile(src, qs); rq = np.quantile(ref, qs)
    sq = np.maximum.accumulate(sq + np.arange(257) * 1e-9)
    return np.interp(x, sq, rq)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', default=os.path.normpath(os.path.join(HERE, '..', '..', 'textures', 'tanks')))
    ap.add_argument('--uvs', required=True)
    ap.add_argument('--out', default='.')
    ap.add_argument('--measure', action='store_true')
    ap.add_argument('ids', nargs='*')
    o = ap.parse_args()

    def load(n):
        return np.array(Image.open(f'{o.src}/{n}/{n}_albedo.png').convert('RGB')).astype(np.float32) / 255

    def surf(n, img):
        P = np.load(f'{o.uvs}/uvs_{n}.npy')
        x = np.clip((P[:, 0] * 2048).astype(int), 0, 2047); y = np.clip(((1 - P[:, 1]) * 2048).astype(int), 0, 2047)
        return img[y, x]

    def painted_hsv(n, a):
        s = surf(n, rgb_to_hsv(a))
        return s[s[:, 1] > PAINT_S]

    ref = load(REF); rs = painted_hsv(REF, ref)
    if o.measure:
        for n in ALL:
            p = painted_hsv(n, load(n)); m = np.median(p, 0)
            rgb = np.round(hsv_to_rgb(m[None])[0] * 255).astype(int)
            print(f'{n:10s} hue {m[0]*360:5.1f} S {m[1]:.2f} V {m[2]:.2f}  ~RGB {rgb}')
        return
    os.makedirs(o.out, exist_ok=True)
    hm = np.median(rs[:, 0]); sm = np.median(rs[:, 1])
    for n in (o.ids or GARAGE_SET):
        a = load(n); hsv = rgb_to_hsv(a); h, sat, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
        ss = painted_hsv(n, a)
        h2 = qmap(ss[:, 0], rs[:, 0], h); s2 = qmap(ss[:, 1], rs[:, 1], sat); v2 = qmap(ss[:, 2], rs[:, 2], v)
        h2 = hm + HUE_KEEP * (h2 - hm) + HUE_SHIFT; s2 = sm + SAT_KEEP * (s2 - sm)
        w = np.clip((sat - FADE_LO) / (FADE_HI - FADE_LO), 0, 1)
        out = np.stack([h2 * w + h * (1 - w), s2 * w + sat * (1 - w), v2 * w + v * (1 - w)], -1)
        rgb = hsv_to_rgb(out)
        Image.fromarray((rgb * 255 + 0.5).astype(np.uint8)).save(f'{o.out}/{n}_albedo_olive.png')
        t = painted_hsv(n, rgb)
        print(n, 'painted median HSV before', np.median(ss, 0).round(3), 'after', np.median(t, 0).round(3), 'm4_75', np.median(rs, 0).round(3))


if __name__ == '__main__':
    main()
