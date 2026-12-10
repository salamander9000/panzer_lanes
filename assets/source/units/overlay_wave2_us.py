"""Drawing overlay of the US wave2 units (task wave-models). Scratch output only: the drawings stay out of git.

    blender -b --factory-startup -P assets/source/units/render_wave2_us.py -- --out <dir> --build <glbs> --ortho --skip-views
    python3 assets/source/units/overlay_wave2_us.py <dir>      # -> <dir>/<id>_overlay_<view>.png, <dir>/overlay.json

Each spec's `views` maps a drawing view onto the model: image (cache path), crop [x0, y0, x1, y1] in source px,
o = source px of the model origin, s = px per metre (horizontal, vertical), u / v = [model axis, sign] for the image x
(right) and y (down). The projected polygons (<id>_projection.json, posed as `pose_gun_yaw`) are filled; the red line
is the model silhouette. `exclude`: nodes the drawing does not show (a designed weapon), left out of the numbers. The numbers: distance in cm from every silhouette-edge pixel to the nearest drawn (dark) pixel,
p50 / p90 / p95 / max (MODEL_GUIDE 1.5). Preview sheets: art-scale registration, not metrology.
"""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
HERE = Path(__file__).resolve().parent
D = Path(sys.argv[1]); AX = {'x': 0, 'y': 1, 'z': 2}; res = {}


def dist_map(dark):
	d = np.where(dark, 0.0, 1e6)
	for _ in range(120):
		p = np.pad(d, 1, constant_values=1e6); n = d.copy()
		for dy, dx, w in [(-1, 0, 1), (1, 0, 1), (0, -1, 1), (0, 1, 1), (-1, -1, 1.414), (-1, 1, 1.414), (1, -1, 1.414), (1, 1, 1.414)]:
			n = np.minimum(n, p[1 + dy:1 + dy + d.shape[0], 1 + dx:1 + dx + d.shape[1]] + w)
		if np.array_equal(n, d):
			break
		d = n
	return d


for uid in ['willys_jeep', 'm15a1', 'm3_75_hmc', 'cckw_rocket']:
	s = json.loads((HERE / 'specs' / (uid + '.json')).read_text()); pj = D / (uid + '_projection.json')
	if not pj.exists() or 'views' not in s:
		continue
	polys = json.loads(pj.read_text()); res[uid] = {}
	for name, v in s['views'].items():
		if name.startswith('_') or name == 'pose_gun_yaw':
			continue
		x0, y0, x1, y1 = v['crop']; im = Image.open(v['image']).convert('RGB').crop((x0, y0, x1, y1))
		ox, oy = v['o'][0] - x0, v['o'][1] - y0; sx, sy = v['s']; (ua, us), (va, vs) = v['u'], v['v']
		mask = Image.new('L', im.size); dr = ImageDraw.Draw(mask)
		for f in [f for node, fs in sorted(polys.items()) if node not in v.get('exclude', []) for f in fs]:
			dr.polygon([(ox + us * sx * p[AX[ua]], oy + vs * sy * p[AX[va]]) for p in f], fill=255)
		edge = ImageChops.subtract(mask, mask.filter(ImageFilter.MinFilter(3)))
		g = np.asarray(im.convert('L')); dark = g < 150
		dm = dist_map(dark); e = np.asarray(edge) > 0
		vals = dm[e] / ((sx + sy) / 2) * 100.0
		q = {k: round(float(np.percentile(vals, p)), 1) for k, p in [('p50', 50), ('p90', 90), ('p95', 95)]}
		q['max'] = round(float(vals.max()), 1); q['px_per_m'] = round((sx + sy) / 2, 1); res[uid][name] = q
		big = im.resize((im.width * 3, im.height * 3), Image.LANCZOS)
		m3 = mask.resize(big.size, Image.NEAREST); e3 = ImageChops.subtract(m3, m3.filter(ImageFilter.MinFilter(3)))
		big.paste(Image.new('RGB', big.size, '#88cbe1'), mask=m3.point(lambda a: a * .22))
		big.paste(Image.new('RGB', big.size, '#d0202e'), mask=e3)
		ImageDraw.Draw(big).text((4, 4), '%s %s  p50 %.1f / p95 %.1f / max %.1f cm  (%s)' % (uid, name, q['p50'], q['p95'], q['max'], Path(v['image']).name), fill='#202020')
		big.save(D / ('%s_overlay_%s.png' % (uid, name)))
		print('OVERLAY', uid, name, q)
(D / 'overlay.json').write_text(json.dumps(res, indent=1))
