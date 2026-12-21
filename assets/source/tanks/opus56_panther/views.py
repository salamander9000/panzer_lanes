"""Cut the raw 4-view sheet into side / top / front / rear at one scale + views.json (scratch output, never in git).

    python3 assets/source/tanks/opus56_panther/views.py [outdir]

Sheet: the-blueprints.com 63808 (888 x 1083 px), /data/art/cache/panther/blueprints/. Scale evidence, measured on the raw
sheet for this model (px -> m at 94.3 px/m, published value):
  wheel pitch   (681.5 - 311.75) / 7 = 52.82 px  -> 0.560 m   (ground contact 3.92 / 7 = 0.560)   side view
  road wheel    81.5 px                          -> 0.864 m   (0.860)                              side view
  over fenders  687.5 - 378 = 309.5 px           -> 3.282 m   (3.27)                               top view
  track width   62.5 px                          -> 0.663 m   (0.660)                              front view
  tread         245 px                           -> 2.598 m   (2.61)                               front view
  muzzle -> stowage bins 823.5 px                -> 8.73 m    (8.66)                               side / top view
Origin: ground under the midpoint between the front mudguard lip (px 201) and the rear of the stowage bins (px 840.5).
"""
import json
import os
import sys

from PIL import Image

SRC = "/data/art/cache/panther/blueprints/tb_sdkfz171-pzkpfwv-panther-ausfg-7.png"
OUT = sys.argv[1] if len(sys.argv) > 1 else "/data/art/work/panzer_lanes/opus56_panther/views"
P0, P = 94.3, 200.0
# name: crop on the sheet, origin on the sheet (hull centre / ground), image right and up in Blender axes
V = {
	"side": ((0, 0, 888, 330), (521.0, 322.0), (0, -1, 0), (0, 0, 1)),
	"top": ((0, 365, 888, 700), (511.0, 532.8), (0, -1, 0), (1, 0, 0)),
	"front": ((105, 742, 450, 1082), (277.0, 1073.75), (-1, 0, 0), (0, 0, 1)),
	"rear": ((475, 742, 815, 1056), (644.6, 1073.75), (1, 0, 0), (0, 0, 1)),
}
os.makedirs(OUT, exist_ok=True)
im = Image.open(SRC).convert("L")
k = P / P0
J = {"px_per_m": P, "sheet_px_per_m": P0, "source": SRC, "views": {}}
for name, (b, o, right, up) in V.items():
	w, h = round((b[2] - b[0]) * k), round((b[3] - b[1]) * k)
	im.crop(b).resize((w, h), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))
	J["views"][name] = {"file": name + ".png", "size_px": [w, h], "origin_px": [(o[0] - b[0]) * k, (o[1] - b[1]) * k],
						"right": right, "up": up}
json.dump(J, open(os.path.join(OUT, "views.json"), "w"), indent=1)
print("WROTE", OUT)
