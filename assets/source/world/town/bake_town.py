"""Bake the town atlases (albedo, normal, ORM), one per part, from the builder's geometry (headless Blender, Cycles).
The shader, pass and composite code is the village houses' baker (../village/houses/bake_houses.py, imported
read-only: same surfaces, weathering, patterns incl. louvre / stripes / flowers / sign lettering / drum / crates, the
same grade); this file only lays out the town's meshes and writes the town's files.

	flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/town/bake_town.py -- \\
		--part church|buildings|props [--device CUDA|CPU] [--reuse] [--work /data/art/work/panzer_lanes/town/bake]

Builds every asset exactly as build_town.py (same meshes, same atlas UVs: run both after any change); the mirrored
_broken_xp meshes are left out (they reuse the xn UVs), the church's own _broken_xp is baked. Output:
assets/textures/world/town/<part>/world_town_<part>_{albedo,normal,orm}.png.
"""
import argparse
import os
import sys
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REPO, "assets", "source", "world", "village", "houses"))
import bake_houses as BH  # noqa: E402
import build_town as B  # noqa: E402


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--part", required=True)
	p.add_argument("--device", default="CUDA")
	p.add_argument("--reuse", action="store_true")
	p.add_argument("--work", default="/data/art/work/panzer_lanes/town/bake")
	p.add_argument("--samples", type=int, default=64)
	return p.parse_args(argv)


def main():
	A = args_()
	part = A.part
	BH.HERE = HERE  # sign lettering images live next to this script
	BH.PREFIX = "world_town_" + part
	out = os.path.join(REPO, "assets", "textures", "world", "town", part)
	spec = B.load_spec(part)
	size = spec["atlas"]["size_px"] * 2
	work = os.path.join(A.work, part, str(size))
	os.makedirs(work, exist_ok=True)
	names = ["albedo", "rough", "edge", "ao", "ao_small", "normal"]
	p = {}
	t0 = time.time()
	if A.reuse and all(os.path.exists(os.path.join(work, n + ".npy")) for n in names):
		for n in names:
			p[n] = np.load(os.path.join(work, n + ".npy"))
	else:
		BH.setup(A.device, A.samples)
		for ob in list(bpy.data.objects):
			bpy.data.objects.remove(ob)
		built = B.build_meshes(spec)
		d, uv, tile = B.layout(spec, built)
		sign_surfs = {k for k, v in spec["surfaces"].items() if not k.startswith("_") and v.get("pattern") == "sign"}
		target = bpy.data.images.new("bake_target", size, size, alpha=False, float_buffer=True)
		target.colorspace_settings.name = "Non-Color"
		surfs = sorted(k for k in spec["surfaces"] if not k.startswith("_"))
		mats = [BH.build_material(s, spec["surfaces"][s], target) for s in surfs]
		idx = {s: i for i, s in enumerate(surfs)}
		objs = []
		col_x = {}
		x = 0.0
		for pid in B.prop_ids(spec):
			fx, fy = spec["props"][pid]["footprint_m"]
			col_x[pid] = x + fx / 2
			x += fx + 30.0
		row_y = {"intact": 0.0, "xn": 60.0, "xpc": 120.0}
		for i, (aid, kind, pid, m) in enumerate(built):
			if kind == "xp":
				continue
			h = sum(ord(c) * (k + 1) for k, c in enumerate(aid))
			off = ((h % 97) * 0.731, (h % 89) * 0.519)
			tl = [[(u, v) if m.surfs[fi] in sign_surfs else (u + off[0], v + off[1]) for (u, v) in f]
				  for fi, f in enumerate(tile[i])]
			ob = B.to_object(bpy, aid, m, uv[i], tl, materials=[mt for mt, _, _ in mats], surf_index=idx)
			ob.location = (col_x[pid], row_y[kind], 0.0)
			objs.append(ob)
		for ob in bpy.data.objects:
			ob.select_set(ob in objs)
		bpy.context.view_layer.objects.active = objs[0]
		bpy.ops.object.join()
		objs = [bpy.context.view_layer.objects.active]
		objs[0].name = "bake_all"
		bpy.ops.mesh.primitive_plane_add(size=4000, location=(x / 2, 30, 0))
		gnd = bpy.context.active_object
		gm = bpy.data.materials.new("ground")
		gnd.data.materials.append(gm)
		for n in names:
			p[n] = BH.bake_pass(n, objs, target, mats, size, work, A.samples)
	t1 = time.time()
	BH.composite(p, spec, size, out)
	print("BAKE TOTAL %.1f s (passes %.1f s)" % (time.time() - t0, t1 - t0))


if __name__ == "__main__":
	main()
