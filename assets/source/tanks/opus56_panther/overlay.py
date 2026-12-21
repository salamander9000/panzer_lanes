"""Model renders over the drawing: distance of every silhouette-edge pixel to the nearest drawn line, and how much of the
drawing's own filled outline the model covers. args: <renderdir> [viewsdir]   (the overlays carry the drawing: scratch only)"""
import json
import sys

import numpy as np
from PIL import Image, ImageDraw




def grow(a, n, diag0=0):
	"""n steps of binary dilation, 4- and 8-neighbourhood in turn (an octagon, within 4 % of a circle)."""
	a = a.copy()
	for i in range(n):
		b = a.copy()
		b[1:] |= a[:-1]
		b[:-1] |= a[1:]
		b[:, 1:] |= a[:, :-1]
		b[:, :-1] |= a[:, 1:]
		if (i + diag0) % 2:
			c = a.copy()
			c[1:] |= a[:-1]
			c[:-1] |= a[1:]
			b[:, 1:] |= c[:, :-1]
			b[:, :-1] |= c[:, 1:]
		a = b
	return a


def shrink(a, n):
	return ~grow(~a, n)


def distance(dark, maxd=80):
	d = np.full(dark.shape, float(maxd))
	d[dark] = 0
	cur = dark
	for i in range(1, maxd):
		n = grow(cur, 1, i)
		d[n & ~cur] = i
		cur = n
	return d


def filled(dark, close=4):
	"""Everything the outside cannot reach once gaps up to 2 x close px in the outline are bridged."""
	p = np.pad(dark, 16)
	im = Image.fromarray((grow(p, close) * 255).astype(np.uint8)).copy()
	ImageDraw.floodfill(im, (0, 0), 128)
	return shrink(np.array(im) != 128, close)[16:-16, 16:-16]


D = sys.argv[1]
VD = sys.argv[2] if len(sys.argv) > 2 else "/data/art/work/panzer_lanes/opus56_panther/views"
J = json.load(open(VD + "/views.json"))
P = J["px_per_m"]
res = {}
for name, v in J["views"].items():
	bp = Image.open("%s/%s" % (VD, v["file"])).convert("L")
	r = Image.open("%s/r_%s.png" % (D, name)).convert("RGBA")
	m = np.array(Image.open("%s/m_%s.png" % (D, name)).convert("RGBA"))[..., 3] > 128
	dark = np.array(bp) < 140
	df = distance(dark) / P * 100
	edge = m & ~shrink(m, 1)
	if name != "top":  # antenna rod out of the statistics
		edge[:max(0, int(v["origin_px"][1] - 3.10 * P)), :] = False
	dd = df[edge]
	# the drawing's filled outline (gaps closed by 3 px, thin rods opened away)
	fill = grow(shrink(filled(dark), 4), 4)
	mo = grow(shrink(m, 4), 4)
	res[name] = {"p50": round(float(np.percentile(dd, 50)), 1), "p90": round(float(np.percentile(dd, 90)), 1),
				 "p95": round(float(np.percentile(dd, 95)), 1), "max": round(float(dd.max()), 1),
				 "iou": round(float((fill & mo).sum() / (fill | mo).sum()), 3)}
	base = np.array(Image.merge("RGB", [bp] * 3)).astype(np.float32) * 0.6 + 102
	a = np.array(r).astype(np.float32)
	al = a[..., 3:] / 255.0 * 0.45
	c = base * (1 - al) + a[..., :3] * al
	c[dark] = c[dark] * 0.35
	c[edge] = [220, 0, 0]
	c[edge & (df > 5)] = [235, 0, 235]
	miss = fill & ~mo & (distance(mo) / P * 100 > 3)
	c[miss & ~dark] = c[miss & ~dark] * 0.5 + np.array([40, 90, 255]) * 0.5  # drawn, not modelled
	Image.fromarray(c.clip(0, 255).astype(np.uint8)).save("%s/overlay_%s.png" % (D, name))
	print(name, res[name])
json.dump(res, open(D + "/deviation.json", "w"), indent=1)
