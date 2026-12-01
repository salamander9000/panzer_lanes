"""measure_screen.py frame.png [label]: lit on-screen colour of the tank in a game-camera frame (--clean, one tank, flat ground).
Tank pixels = far from the ground colour (sampled at the frame corners) and not ground-in-shadow (same chroma direction,
darker); lit = the 70-95th luminance percentile of tank pixels. Prints median RGB, HSV hue / saturation."""
import sys, colorsys
import numpy as np
from PIL import Image
a = np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(np.float32)
g = np.median(np.concatenate([a[:40, :40].reshape(-1, 3), a[-40:, -40:].reshape(-1, 3)]), 0)
d = np.linalg.norm(a - g, axis=2)
# ground in shadow: colour ~ k * ground
k = (a @ g) / (g @ g)
shadow = np.linalg.norm(a - k[..., None] * g, axis=2) < 10
m = (d > 30) & ~shadow
px = a[m]
lum = px @ np.array([0.2126, 0.7152, 0.0722])
lo, hi = np.percentile(lum, [70, 95])
sel = px[(lum >= lo) & (lum <= hi)]
med = np.median(sel, 0)
h, s, v = colorsys.rgb_to_hsv(*(med / 255))
allmed = np.median(px, 0)
h2, s2, v2 = colorsys.rgb_to_hsv(*(allmed / 255))
print("%s: tank px %d | lit median RGB (%d,%d,%d) hue %.0f sat %.2f | all-tank median (%d,%d,%d) hue %.0f sat %.2f" % (
	sys.argv[2] if len(sys.argv) > 2 else sys.argv[1], m.sum(), *med, h * 360, s, *allmed, h2 * 360, s2))
