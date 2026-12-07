#!/usr/bin/env python3
"""Grade the world ground textures (task map-assets) from the raw CC0 downloads in /data/art/cache.

Writes assets/textures/world/ground/<name>_{albedo,normal,rough}.png (1024^2, tiling), the own-work
macro_noise.png (512^2 grey, low frequency, tiling) and assets/textures/world/water/water_{normal,noise}.png.
Deterministic (numpy, fixed seeds). Needs numpy + Pillow. Run from the repo root:
    python3 assets/source/world/ground/grade_ground.py
What each step does and why: assets/textures/world/ground/README.md.

Arguments (all optional; `--rough` also writes the unused `_rough.png` maps) select outputs by name: `grass`, `rock`, `macro`, `water` (the shipped 1K set), the
look-study 2K set `<name>_hd` (`grass_hd`, ..., `road2_hd`, `rock2_hd`; or `hd` for all of them) and `detail` (the
neutral micro-bump `detail_normal.png`). Without arguments everything is rebuilt. The shipped 1K files do not depend
on the hd entries (same code path, same bytes).
"""
import os
import sys
import numpy as np
from PIL import Image

CACHE = "/data/art/cache"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))))
OUT = os.path.join(ROOT, "assets/textures/world/ground")
OUT_WATER = os.path.join(ROOT, "assets/textures/world/water")
SIZE = 1024

PH = CACHE + "/polyhaven"
ACG = CACHE + "/ambientcg"

# name: sources, target mean albedo (sRGB 0..1), detail contrast, saturation of the detail, low-frequency flatten,
# normal strength, roughness (mean target, spread scale)
MATS = {
	"grass": dict(src=(f"{ACG}/Grass004/Grass004_1K-PNG_Color.png", f"{ACG}/Grass004/Grass004_1K-PNG_NormalGL.png",
		f"{ACG}/Grass004/Grass004_1K-PNG_Roughness.png"), mean=(0.29, 0.345, 0.21), contrast=0.42, sat=0.6, flatten=0.85,
		normal=0.45, rough=(0.92, 0.3)),
	"field": dict(src=(f"{PH}/farm_soil/farm_soil_diff_1k.png", f"{PH}/farm_soil/farm_soil_nor_gl_1k.png",
		f"{PH}/farm_soil/farm_soil_rough_1k.png"), mean=(0.335, 0.275, 0.205), contrast=0.6, sat=0.6, flatten=0.85,
		normal=0.7, rough=(0.9, 0.4)),
	"dirt": dict(src=(f"{PH}/dirt/dirt_diff_1k.png", f"{PH}/dirt/dirt_nor_gl_1k.png", f"{PH}/dirt/dirt_rough_1k.png"),
		mean=(0.41, 0.355, 0.275), contrast=0.6, sat=0.6, flatten=0.8, normal=0.6, rough=(0.88, 0.4)),
	"mud": dict(src=(f"{PH}/brown_mud_02/brown_mud_02_diff_1k.png", f"{PH}/brown_mud_02/brown_mud_02_nor_gl_1k.png",
		f"{PH}/brown_mud_02/brown_mud_02_rough_1k.png"), mean=(0.255, 0.22, 0.16), contrast=0.55, sat=0.6, flatten=0.8,
		normal=0.6, rough=(0.55, 0.8)),
	"road": dict(src=(f"{PH}/rocky_trail/rocky_trail_diff_1k.png", f"{PH}/rocky_trail/rocky_trail_nor_gl_1k.png",
		f"{PH}/rocky_trail/rocky_trail_rough_1k.png"), mean=(0.48, 0.45, 0.37), contrast=0.5, sat=0.55, flatten=0.8,
		normal=0.55, rough=(0.85, 0.4)),
	"forest_floor": dict(src=(f"{PH}/forest_leaves_02/forest_leaves_02_diffuse_1k.png",
		f"{PH}/forest_leaves_02/forest_leaves_02_nor_gl_1k.png", f"{PH}/forest_leaves_02/forest_leaves_02_rough_1k.png"),
		mean=(0.235, 0.225, 0.155), contrast=0.5, sat=0.6, flatten=0.8, normal=0.5, rough=(0.9, 0.3)),
	"rock": dict(src=(f"{ACG}/Rock023/Rock023_1K-PNG_Color.png", f"{ACG}/Rock023/Rock023_1K-PNG_NormalGL.png",
		f"{ACG}/Rock023/Rock023_1K-PNG_Roughness.png"), mean=(0.44, 0.43, 0.39), contrast=0.5, sat=0.5, flatten=0.9,
		normal=0.45, rough=(0.85, 0.5)),
	"yard": dict(src=(f"{PH}/gravel_ground_01/gravel_ground_01_diff_1k.png", f"{PH}/gravel_ground_01/gravel_ground_01_nor_gl_1k.png",
		f"{PH}/gravel_ground_01/gravel_ground_01_rough_1k.png"), mean=(0.43, 0.405, 0.35), contrast=0.45, sat=0.55,
		flatten=0.95, normal=0.35, rough=(0.85, 0.4)),
}

# Look-study 2K set ("hd", not shipped yet): the same sources at 2K, the same target means, less flattening, more detail
# contrast (`contrast`, `mid` = gain of the 5-30 cm band that survives the mipmaps, `detail` unsharp amount), `eq` / `soft`
# (even out local contrast, soft-clip outliers: both hide the tile repeat) and stronger normals. Tiles: README.
SIZE_HD = 2048
HD_MATS = {
	"grass_hd": dict(src=(f"{ACG}/Grass004/Grass004_2K-PNG_Color.png", f"{ACG}/Grass004/Grass004_2K-PNG_NormalGL.png",
		f"{ACG}/Grass004/Grass004_2K-PNG_Roughness.png"), mean=(0.29, 0.345, 0.21), contrast=0.6, sat=0.65, flatten=0.5,
		eq=0.7, soft=2.2, mid=2.5, detail=0.5, normal=0.75, rough=(0.92, 0.3)),
	"field_hd": dict(src=(f"{PH}/farm_soil/farm_soil_diff_2k.png", f"{PH}/farm_soil/farm_soil_nor_gl_2k.png",
		f"{PH}/farm_soil/farm_soil_rough_2k.png"), mean=(0.335, 0.275, 0.205), contrast=0.65, sat=0.65, flatten=0.5,
		eq=0.7, soft=2.2, mid=1.2, detail=0.5, normal=1.0, rough=(0.9, 0.4)),
	"dirt_hd": dict(src=(f"{PH}/dirt/dirt_diff_2k.png", f"{PH}/dirt/dirt_nor_gl_2k.png", f"{PH}/dirt/dirt_rough_2k.png"),
		mean=(0.41, 0.355, 0.275), contrast=0.8, sat=0.65, flatten=0.45, eq=0.7, soft=2.2, mid=2.0, detail=0.5, normal=0.9, rough=(0.88, 0.4)),
	"mud_hd": dict(src=(f"{PH}/brown_mud_02/brown_mud_02_diff_2k.png", f"{PH}/brown_mud_02/brown_mud_02_nor_gl_2k.png",
		f"{PH}/brown_mud_02/brown_mud_02_rough_2k.png"), mean=(0.255, 0.22, 0.16), contrast=0.55, sat=0.65, flatten=0.45,
		eq=0.7, soft=2.2, mid=1.2, detail=0.4, normal=0.9, rough=(0.55, 0.8)),
	"road_hd": dict(src=(f"{PH}/rocky_trail/rocky_trail_diff_2k.png", f"{PH}/rocky_trail/rocky_trail_nor_gl_2k.png",
		f"{PH}/rocky_trail/rocky_trail_rough_2k.png"), mean=(0.48, 0.45, 0.37), contrast=0.55, sat=0.6, flatten=0.45,
		eq=0.7, soft=2.2, mid=1.2, detail=0.5, normal=0.85, rough=(0.85, 0.4)),
	"forest_floor_hd": dict(src=(f"{PH}/forest_leaves_02/forest_leaves_02_diff_2k.png",
		f"{PH}/forest_leaves_02/forest_leaves_02_nor_gl_2k.png", f"{PH}/forest_leaves_02/forest_leaves_02_rough_2k.png"),
		mean=(0.235, 0.225, 0.155), contrast=0.55, sat=0.65, flatten=0.45, eq=0.7, soft=2.2, mid=1.2, detail=0.4, normal=0.8, rough=(0.9, 0.3)),
	"rock_hd": dict(src=(f"{ACG}/Rock023/Rock023_2K-PNG_Color.png", f"{ACG}/Rock023/Rock023_2K-PNG_NormalGL.png",
		f"{ACG}/Rock023/Rock023_2K-PNG_Roughness.png"), mean=(0.44, 0.43, 0.39), contrast=0.6, sat=0.55, flatten=0.6,
		eq=0.7, soft=2.2, mid=1.2, detail=0.4, normal=0.8, rough=(0.85, 0.5)),
	"yard_hd": dict(src=(f"{PH}/gravel_ground_01/gravel_ground_01_diff_2k.png", f"{PH}/gravel_ground_01/gravel_ground_01_nor_gl_2k.png",
		f"{PH}/gravel_ground_01/gravel_ground_01_rough_2k.png"), mean=(0.43, 0.405, 0.35), contrast=0.5, sat=0.6,
		flatten=0.6, eq=0.7, soft=2.2, mid=1.8, detail=0.4, normal=0.65, rough=(0.85, 0.4)),
	# alternatives
	"road2_hd": dict(src=(f"{PH}/park_dirt/park_dirt_diff_2k.png", f"{PH}/park_dirt/park_dirt_nor_gl_2k.png",
		f"{PH}/park_dirt/park_dirt_rough_2k.png"), mean=(0.47, 0.44, 0.36), contrast=0.55, sat=0.55, flatten=0.5,
		eq=0.7, soft=2.2, mid=2.0, detail=0.5, normal=1.0, rough=(0.85, 0.4)),
	"rock2_hd": dict(src=(f"{PH}/cliff_side/cliff_side_diff_2k.png", f"{PH}/cliff_side/cliff_side_nor_gl_2k.png",
		f"{PH}/cliff_side/cliff_side_rough_2k.png"), mean=(0.44, 0.425, 0.375), contrast=0.45, sat=0.45, flatten=0.6,
		eq=0.9, soft=2.2, mid=1.2, detail=0.3, normal=0.8, rough=(0.85, 0.5)),
}


def load(path, mode="RGB", size=SIZE):
	im = Image.open(path)
	if im.mode in ("I;16", "I;16B", "I"):  # 16-bit roughness maps: scale, do not clip
		arr = np.asarray(im).astype(np.float64) / 65535.0
		if arr.shape != (size, size):
			arr = np.asarray(Image.fromarray(arr.astype(np.float32), "F").resize((size, size), Image.LANCZOS))
		return arr
	im = im.convert(mode)
	if im.size != (size, size):
		im = im.resize((size, size), Image.LANCZOS)
	return np.asarray(im).astype(np.float64) / 255.0


def save(arr, path, mode="RGB"):
	os.makedirs(os.path.dirname(path), exist_ok=True)
	a = np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)
	Image.fromarray(a, mode).save(path, optimize=True)


def blur_wrap(a, sigma):
	"""Gaussian blur with wrap-around (keeps the tiling), via FFT. a: HxW or HxWxC."""
	h, w = a.shape[:2]
	fy = np.fft.fftfreq(h)[:, None]
	fx = np.fft.fftfreq(w)[None, :]
	g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
	if a.ndim == 2:
		return np.real(np.fft.ifft2(np.fft.fft2(a) * g))
	return np.stack([np.real(np.fft.ifft2(np.fft.fft2(a[..., c]) * g)) for c in range(a.shape[2])], -1)


def lum(a):
	return a[..., 0] * 0.2126 + a[..., 1] * 0.7152 + a[..., 2] * 0.0722


def equalize(img, k, size):
	"""Even out the local contrast (blotches of strong detail are what makes a tile's repeat visible): the detail around
	the local mean is divided by its local std (blurred over ~1/8 tile) to the power k, clamped to 0.5..2.5x."""
	low = blur_wrap(img, size / 10.0)
	hp = img - low
	e = hp * hp if img.ndim == 2 else (hp * hp).sum(-1)
	sd = np.sqrt(np.maximum(blur_wrap(e, size / 8.0), 1e-9))
	f = np.clip((sd.mean() / sd) ** k, 0.5, 2.5)
	return low + hp * (f if img.ndim == 2 else f[..., None])


def grade_albedo(img, m):
	size = img.shape[0]
	mean = img.reshape(-1, 3).mean(0)
	# 1. flatten the low frequencies (big blotches repeat visibly when tiled; the macro noise does large variation)
	low = blur_wrap(img, size / 10.0)
	img = img - m["flatten"] * (low - mean)
	if m.get("eq", 0.0) > 0.0:
		img = equalize(img, m["eq"], size)
	if m.get("mid", 0.0) > 0.0:  # hd set: boost the 5-30 cm band (clods, stones): it is what survives the mipmaps at game scale
		img = img + m["mid"] * (blur_wrap(img, size / 64.0) - blur_wrap(img, size / 10.0))
	if m.get("detail", 0.0) > 0.0:  # hd set: unsharp mask, brings the fine grain / pebbles forward when close
		img = img + m["detail"] * (img - blur_wrap(img, 1.6 * size / 1024.0))
	# 2. desaturate the detail around the mean colour (the mean colour itself is set by the target)
	l = lum(img)[..., None]
	lm = float(lum(mean[None, :])[0])
	img = (l + (img - l) * m["sat"]) * 1.0
	mean2 = img.reshape(-1, 3).mean(0)
	# 3. move the mean to the target colour (multiplicative, keeps the detail ratios)
	tgt = np.array(m["mean"])
	img = img * (tgt / np.maximum(mean2, 1e-4))
	if m.get("soft", 0.0) > 0.0:  # hd set: soft-clip the outliers (a lone bright stone is what makes the repeat visible)
		dev = img - tgt
		c = m["soft"] * dev.reshape(-1, 3).std(0)
		img = tgt + c * np.tanh(dev / c)
	# 4. compress the detail contrast around the target (no high-contrast noise under the fight)
	img = tgt + (img - tgt) * m["contrast"]
	return np.clip(img, 0.0, 1.0)


def grade_normal(nrm, strength, flatten, mid=0.0, eq=0.0, recenter=False):
	v = nrm * 2.0 - 1.0
	# drop the low-frequency slopes (big bumps repeat visibly when tiled, like the albedo blotches)
	low = blur_wrap(v[..., :2], v.shape[0] / 10.0)
	if mid > 0.0:  # hd set: boost the mid-band slopes (see grade_albedo)
		v[..., :2] += mid * (blur_wrap(v[..., :2], v.shape[0] / 64.0) - low)
	v[..., :2] -= flatten * low
	if recenter:  # hd set keeps more of the low frequencies, so a global slope in the source must go (no tilted ground)
		v[..., :2] -= v[..., :2].mean((0, 1))
	if eq > 0.0:
		v[..., :2] = equalize(v[..., :2], eq, v.shape[0])
	v[..., 0] *= strength
	v[..., 1] *= strength
	v /= np.linalg.norm(v, axis=-1, keepdims=True)
	return v * 0.5 + 0.5


def grade_rough(r, target, spread):
	r = r if r.ndim == 2 else r[..., 0]
	return np.clip(target + (r - r.mean()) * spread, 0.0, 1.0)


def periodic_noise(n, lo, hi, beta, seed, aniso=1.0):
	"""Tiling noise: white noise filtered in the frequency domain (1/f^beta between lo and hi cycles per tile)."""
	rng = np.random.default_rng(seed)
	white = rng.standard_normal((n, n))
	fy = np.fft.fftfreq(n)[:, None] * n
	fx = np.fft.fftfreq(n)[None, :] * n
	f = np.sqrt(fx * fx + (fy * aniso) ** 2)
	f[0, 0] = 1.0
	amp = f ** (-beta)
	amp *= 1.0 / (1.0 + np.exp((f - hi) / (hi * 0.15)))  # soft high cut
	amp *= 1.0 / (1.0 + np.exp(-(f - lo) / max(lo * 0.3, 0.5)))  # soft low cut
	amp[0, 0] = 0.0
	out = np.real(np.fft.ifft2(np.fft.fft2(white) * amp))
	return (out - out.mean()) / out.std()


def normal_from_height(h, scale):
	gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * scale
	gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * scale
	# OpenGL convention (Godot): green = +Y up the image, so y = +dh/dv with v going up = -dh/drow
	v = np.stack([-gx, gy, np.ones_like(h)], -1)
	v /= np.linalg.norm(v, axis=-1, keepdims=True)
	return v * 0.5 + 0.5


def detail_normal(n=1024, seed=91):
	"""Neutral tiling micro-bump (soil grain + small pebbles), meant for ~0.7-1 m per repeat on top of any ground layer.
	Height = fine grain (30-260 cycles per tile) + ~600 seeded pebble domes (6-40 px radius, wrapped; at 0.8 m per
	repeat that is 5-30 mm, the larger ones read at the close zoom) + medium lumpiness (6-40 cycles); its normal has zero mean slope, so it does not tilt the surface it is added to."""
	grain = periodic_noise(n, 30.0, 260.0, 0.7, seed=seed)
	lumps = periodic_noise(n, 6.0, 40.0, 1.0, seed=seed + 1)
	rng = np.random.default_rng(seed + 2)
	pebbles = np.zeros((n, n))
	for _ in range(600):
		r = 6.0 + 34.0 * rng.uniform(0.0, 1.0) ** 2.5
		cx, cy = rng.uniform(0, n, 2)
		k = int(r * 1.6) + 2
		ys, xs = np.mgrid[-k:k + 1, -k:k + 1]
		d = np.sqrt((xs + (cx - np.floor(cx))) ** 2 + (ys + (cy - np.floor(cy))) ** 2) / r
		dome = np.clip(1.0 - d * d, 0.0, None) ** 0.6 * rng.uniform(0.5, 1.0)
		ix = (np.floor(cx).astype(int) + np.arange(-k, k + 1)) % n
		iy = (np.floor(cy).astype(int) + np.arange(-k, k + 1)) % n
		pebbles[np.ix_(iy, ix)] = np.maximum(pebbles[np.ix_(iy, ix)], dome)
	h = 0.3 * grain + 0.35 * lumps + 2.0 * pebbles
	h = blur_wrap(h, 0.7)
	return normal_from_height(h, 1.3)


def main():
	only = [a for a in sys.argv[1:] if not a.startswith("--")]
	write_rough = "--rough" in sys.argv  # the _rough.png maps are not imported (roughness comes from data), so not kept by default
	for name, m in list(MATS.items()) + list(HD_MATS.items()):
		hd = name in HD_MATS
		if only and name not in only and not ("hd" in only and hd):
			continue
		size = SIZE_HD if hd else SIZE
		alb, nrm, rgh = m["src"]
		a = grade_albedo(load(alb, "RGB", size), m)
		save(a, f"{OUT}/{name}_albedo.png")
		save(grade_normal(load(nrm, "RGB", size), m["normal"], m["flatten"], m.get("mid", 0.0), m.get("eq", 0.0), hd), f"{OUT}/{name}_normal.png")
		if write_rough:
			save(grade_rough(load(rgh, "L", size), *m["rough"]), f"{OUT}/{name}_rough.png", "L")
		print(name, "mean", np.round(a.reshape(-1, 3).mean(0), 3), "std", np.round(a.reshape(-1, 3).std(0), 3))
	if not only or "detail" in only:
		save(detail_normal(), f"{OUT}/detail_normal.png")
		print("detail_normal")
	if not only or "macro" in only:
		# macro variation: 2..12 cycles per tile, mean 0.5, +-~0.2 (multiply / lerp in the shader)
		n = periodic_noise(512, 2.0, 12.0, 1.2, seed=44)
		save(np.clip(0.5 + n * 0.12, 0, 1), f"{OUT}/macro_noise.png", "L")
		print("macro_noise")
	if not only or "water" in only:
		# water: small wind ripples, a bit stretched along one axis; height noise + its normal map
		h = periodic_noise(512, 6.0, 48.0, 1.6, seed=7, aniso=1.6)
		save(np.clip(0.5 + h * 0.16, 0, 1), f"{OUT_WATER}/water_noise.png", "L")
		save(normal_from_height(h, 0.35), f"{OUT_WATER}/water_normal.png")
		print("water")


if __name__ == "__main__":
	main()
