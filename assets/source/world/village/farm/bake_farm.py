"""Bake the one shared farm atlas (albedo, normal, ORM) from the builder's geometry (headless Blender, Cycles).

	flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/world/village/farm/bake_farm.py -- \
		[--device CUDA|CPU] [--size 2048] [--reuse] [--work /data/art/work/panzer_lanes/village_r2/farm/bake]

Same method and shader code as the buildings kit bake (assets/source/world/buildings/bake_buildings.py, imported
read-only: surface materials from the CC0 tiling textures re-toned to the spec tints, procedural patterns, weathering per
surface kind, EMIT / AO / bevel-edge / normal passes at 2x, numpy composite). Builds the meshes exactly as build_farm.py
(same atlas UVs: rerun both after any geometry change); mirror copies (`_broken_xp`) share their source's UVs and are
not baked. Writes assets/textures/world/village/farm/world_village_farm_{albedo,normal,orm}.png.
"""
import argparse
import os
import sys
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
sys.path.insert(0, HERE)
import build_farm as B  # noqa: E402  (also puts the buildings kit on sys.path)
import bake_buildings as BB  # noqa: E402

OUT = os.path.join(REPO, "assets", "textures", "world", "village", "farm")
NAME = "world_village_farm"


def args_():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	p = argparse.ArgumentParser()
	p.add_argument("--device", default="CUDA")
	p.add_argument("--size", type=int, default=0)
	p.add_argument("--reuse", action="store_true")
	p.add_argument("--work", default="/data/art/work/panzer_lanes/village_r2/farm/bake")
	p.add_argument("--samples", type=int, default=64)
	p.add_argument("--out", default=OUT)
	return p.parse_args(argv)


def composite(p, spec, out_dir):
	"""bake_buildings.composite with this part's file names."""
	alb = p["albedo"]
	ao = np.clip(p["ao"][:, :, 0], 0, 1)
	cav = np.clip(p["ao_small"][:, :, 0], 0, 1)
	edge = np.clip(p["edge"][:, :, 0], 0, 1)
	rough = np.clip(p["rough"][:, :, 0], 0, 1)
	ew = np.clip(p["rough"][:, :, 1], 0, 1)
	nrm = p["normal"]
	cfg = spec.get("bake", {})
	aof = cfg.get("ao_floor", 0.5)
	cvf = cfg.get("cavity_floor", 0.55)
	a = alb * (aof + (1 - aof) * ao)[..., None] * (cvf + (1 - cvf) * cav)[..., None]
	convex = edge * np.clip((cav - 0.82) / 0.15, 0, 1) * ew
	lift = cfg.get("edge_lift", 0.22)
	a = a * (1 + lift * convex[..., None]) + 0.012 * convex[..., None]
	concave = edge * np.clip((0.9 - cav) / 0.3, 0, 1)
	dust = np.array([BB.lin(c) for c in cfg.get("dust", [104, 94, 78])])
	a = a + (dust - a) * (0.25 * concave)[..., None]
	g = cfg.get("grade", {"sat": 0.9, "value": 0.95, "cool": [0.985, 1.0, 1.02]})
	lum = (a * np.array([0.2126, 0.7152, 0.0722])).sum(axis=2, keepdims=True)
	a = lum + (a - lum) * g["sat"]
	a = a * g["value"] * np.array(g["cool"])
	A = BB.down2(BB.srgb_arr(a))
	N = BB.down2(nrm)
	v = N * 2 - 1
	v /= np.maximum(1e-6, np.linalg.norm(v, axis=2, keepdims=True))
	N = v * 0.5 + 0.5
	ORM = BB.down2(np.stack([0.6 + 0.4 * ao, rough, np.zeros_like(ao)], axis=2))
	os.makedirs(out_dir, exist_ok=True)
	BB.save_png(A, os.path.join(out_dir, NAME + "_albedo.png"), True)
	BB.save_png(N, os.path.join(out_dir, NAME + "_normal.png"), False)
	BB.save_png(ORM, os.path.join(out_dir, NAME + "_orm.png"), False)


def main():
	A = args_()
	spec = B.load_spec()
	size = (A.size or spec["atlas"]["size_px"]) * 2
	work = os.path.join(A.work, str(size))
	os.makedirs(work, exist_ok=True)
	names = ["albedo", "rough", "edge", "ao", "ao_small", "normal"]
	p = {}
	t0 = time.time()
	if A.reuse and all(os.path.exists(os.path.join(work, n + ".npy")) for n in names):
		for n in names:
			p[n] = np.load(os.path.join(work, n + ".npy"))
	else:
		BB.setup(A.device, A.samples)
		for ob in list(bpy.data.objects):
			bpy.data.objects.remove(ob)
		built = B.build_meshes(spec)
		d, uv, tile = B.layout(spec, built)
		target = bpy.data.images.new("bake_target", size, size, alpha=False, float_buffer=True)
		target.colorspace_settings.name = "Non-Color"
		surfs = sorted(k for k in spec["surfaces"] if not k.startswith("_"))
		mats = [BB.build_material(s, spec["surfaces"][s], target) for s in surfs]
		idx = {s: i for i, s in enumerate(surfs)}
		objs = []
		x = 0.0
		for i, e in enumerate(built):
			if e["src"] is not None:
				continue
			fx = spec["props"][e["pid"]]["footprint_m"][0]
			gid = e["gid"]
			h = sum(ord(c) * (k + 1) for k, c in enumerate(gid))
			off = ((h % 97) * 0.731, (h % 89) * 0.519)
			tl = [[(u + off[0], v + off[1]) for (u, v) in f] for f in tile[i]]
			ob = B.to_object(bpy, gid, e["mesh"], uv[i], tl, materials=[mt for mt, _, _ in mats], surf_index=idx)
			ob.location = (x + fx / 2, 0.0, 0.0)
			x += fx + 30.0
			objs.append(ob)
		for ob in bpy.data.objects:
			ob.select_set(ob in objs)
		bpy.context.view_layer.objects.active = objs[0]
		bpy.ops.object.join()
		objs = [bpy.context.view_layer.objects.active]
		objs[0].name = "bake_all"
		bpy.ops.mesh.primitive_plane_add(size=4000, location=(x / 2, 0, 0))
		gnd = bpy.context.active_object
		gnd.data.materials.append(bpy.data.materials.new("ground"))
		for n in names:
			p[n] = BB.bake_pass(n, objs, target, mats, size, work, A.samples)
	t1 = time.time()
	composite(p, spec, A.out)
	print("BAKE TOTAL %.1f s (passes %.1f s)" % (time.time() - t0, t1 - t0))


if __name__ == "__main__":
	main()
