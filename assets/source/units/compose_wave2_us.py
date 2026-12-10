"""Critic pack sheets of the US wave2 units (task wave-models), scratch only (drawings / photos never in git).

    python3 assets/source/units/compose_wave2_us.py <renders dir> <look dir> <out dir>

Game-camera sheets keep native pixels (crops of the 2560x1440 look_units.tscn frames, never scaled down).
"""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageOps
R, L, O = (Path(a) for a in sys.argv[1:4]); O.mkdir(parents=True, exist_ok=True)
C = Path('/data/art/cache/wave_models'); F = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
NEW = ['willys_jeep', 'm15a1', 'm3_75_hmc', 'cckw_rocket']
NAME = {'willys_jeep': 'Willys MB + .50 (fast)', 'm15a1': 'M15A1 CGMC (autocannon)', 'm3_75_hmc': 'T30 75 mm HMC (light siege)',
		'cckw_rocket': 'CCKW + 4.5 in rockets (heavy siege)'}


def font(n):
	return ImageFont.truetype(F, n)


def label(im, xy, t, n=16, fill='#f0f0e0'):
	ImageDraw.Draw(im).text(xy, t, font=font(n), fill=fill)


def header(w, h, t, sub):
	im = Image.new('RGB', (w, h), '#1c2420'); label(im, (14, 8), t, 22); label(im, (14, 38), sub, 13, '#b8c4b0'); return im


def fit(im, box):
	return ImageOps.contain(im, box)


# 01 lineup
if (R / 'lineup_side.png').exists():
 a = Image.open(R / 'lineup_side.png'); b = Image.open(R / 'lineup_34.png')
 a = a.crop((0, 60, a.width, 330)); s = header(a.width, 90 + a.height + b.height, '01  Lineup at one scale (ortho, same camera for all)',
 	'm4_75, m8_greyhound, m3_halftrack, t48_gmc, gmc_cckw | NEW: willys_jeep, m15a1, m3_75_hmc, cckw_rocket  (side, then 3/4)')
 s.paste(a, (0, 80)); s.paste(b, (0, 80 + a.height + 10)); s.save(O / '01_lineup.png')

# 02 vs references (photo + drawing overlay)
refs = {'willys_jeep': ['mayen_1945.jpg', 'rockville.jpg'], 'm15a1': ['jblm_34.jpg', 'jblm_top.jpg'], 'm3_75_hmc': ['england_1943.jpg', 'tm9710.jpg'],
		'cckw_rocket': ['t27_01.jpg', 't27_04.jpg']}
for i, u in enumerate(NEW):
	if not (R / (u + '_front34.png')).exists() or not list(R.glob(u + '_overlay_*.png')):
		continue
	s = header(1800, 1060, '02.%d  %s: model vs references' % (i + 1, NAME[u]), 'top row: model front 3/4 and side | photos (local cache, never in git) | bottom: drawing overlays (red = model silhouette, art-scale)')
	tiles = [Image.open(R / (u + '_front34.png')), Image.open(R / (u + '_side.png'))] + [Image.open(C / u / f) for f in refs[u]]
	for j, t in enumerate(tiles):
		t = fit(t.convert('RGB'), (440, 300)); s.paste(t, (8 + j * 448, 80))
	ov = sorted(R.glob(u + '_overlay_*.png'))
	x = 8
	for p in ov:
		t = fit(Image.open(p).convert('RGB'), (880 if len(ov) < 3 else 590, 640)); s.paste(t, (x, 400)); x += t.width + 8
	s.save(O / ('02_%d_%s_vs_refs.png' % (i + 1, u)))

# 03 slot sheets at the game camera: native crops
for p in sorted(L.glob('slot_*.png')):
	im = Image.open(p).convert('RGB'); g = np.asarray(im).astype(int)
	ground = np.median(g.reshape(-1, 3), axis=0); d = np.abs(g - ground).sum(axis=2) > 40
	ys, xs = np.where(d); x0, x1, y0, y1 = max(xs.min() - 30, 0), min(xs.max() + 30, im.width), max(ys.min() - 30, 0), min(ys.max() + 30, im.height)
	c = im.crop((x0, y0, x1, y1)); s = header(max(c.width, 900), c.height + 70, '03  Slot sheet, game camera (native px): ' + p.stem,
		'look_units.tscn real GPU | left to right: fast jeep, armoured car M8, autocannon M15A1, AT T48, light siege T30, heavy siege rockets | row 1 normal, row 2 super paint')
	s.paste(c, (0, 70)); s.save(O / ('03_' + p.stem + '.png'))

# 04 close-ups and poses
for i, u in enumerate(NEW):
	if not (R / (u + '_front34.png')).exists():
		continue
	ks = ['front34', 'rear34', 'top'] + [k for k in ['poseL_up', 'poseR_down', 'pose180'] if (R / (u + '_' + k + '.png')).exists()]
	ks += [k + '_top' for k in ['poseL_up', 'poseR_down'] if (R / (u + '_' + k + '_top.png')).exists()]
	s = header(1800, 80 + 330 * ((len(ks) + 3) // 4), '04.%d  %s: close-ups and weapon pose extremes' % (i + 1, NAME[u]),
		'front 3/4, rear 3/4, top (front down), poses: traverse to the data arc limits (360: +90 / -90 / 180) with art elevation / depression')
	for j, k in enumerate(ks):
		t = fit(Image.open(R / (u + '_' + k + '.png')).convert('RGB'), (440, 300)); s.paste(t, (8 + (j % 4) * 448, 80 + (j // 4) * 330)); label(s, (12 + (j % 4) * 448, 80 + (j // 4) * 330 + 302), k, 13)
	s.save(O / ('04_%d_%s_closeups.png' % (i + 1, u)))

# 05 wreck at the game camera: native crop of the look frame
for p in sorted(L.glob('wreck_*.png')):
	im = Image.open(p).convert('RGB'); g = np.asarray(im).astype(int)
	ground = np.median(g.reshape(-1, 3), axis=0); d = np.abs(g - ground).sum(axis=2) > 40
	ys, xs = np.where(d); c = im.crop((max(xs.min() - 30, 0), max(ys.min() - 30, 0), min(xs.max() + 30, im.width), min(ys.max() + 30, im.height)))
	s = header(max(c.width, 900), c.height + 70, '05  Wreck next to the intact model, game camera (native px)', 'row 1 intact, row 2 wreck: jeep, M15A1, T30, rockets')
	s.paste(c, (0, 70)); s.save(O / ('05_' + p.stem + '.png'))
print('COMPOSED', sorted(x.name for x in O.glob('*.png')))
