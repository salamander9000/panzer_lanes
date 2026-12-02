#!/usr/bin/env python3
"""Grade the world ground textures (task map-assets) from the raw CC0 downloads in /data/art/cache.

Writes assets/textures/world/ground/<name>_{albedo,normal,rough}.png (1024^2, tiling), the own-work
macro_noise.png (512^2 grey, low frequency, tiling) and assets/textures/world/water/water_{normal,noise}.png.
Deterministic (numpy, fixed seeds). Needs numpy + Pillow. Run from the repo root:
    python3 assets/source/world/ground/grade_ground.py
What each step does and why: assets/textures/world/ground/README.md.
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


def load(path, mode="RGB"):
	im = Image.open(path)
	if im.mode in ("I;16", "I;16B", "I"):  # 16-bit roughness maps: scale, do not clip
		arr = np.asarray(im).astype(np.float64) / 65535.0
		if arr.shape != (SIZE, SIZE):
			arr = np.asarray(Image.fromarray(arr.astype(np.float32), "F").resize((SIZE, SIZE), Image.LANCZOS))
		return arr
	im = im.convert(mode)
	if im.size != (SIZE, SIZE):
		im = im.resize((SIZE, SIZE), Image.LANCZOS)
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


def grade_albedo(img, m):
	mean = img.reshape(-1, 3).mean(0)
	# 1. flatten the low frequencies (big blotches repeat visibly when tiled; the macro noise does large variation)
	low = blur_wrap(img, SIZE / 10.0)
	img = img - m["flatten"] * (low - mean)
	# 2. desaturate the detail around the mean colour (the mean colour itself is set by the target)
	l = lum(img)[..., None]
	lm = float(lum(mean[None, :])[0])
	img = (l + (img - l) * m["sat"]) * 1.0
	mean2 = img.reshape(-1, 3).mean(0)
	# 3. move the mean to the target colour (multiplicative, keeps the detail ratios)
	tgt = np.array(m["mean"])
	img = img * (tgt / np.maximum(mean2, 1e-4))
	# 4. compress the detail contrast around the target (no high-contrast noise under the fight)
	img = tgt + (img - tgt) * m["contrast"]
	return np.clip(img, 0.0, 1.0)


def grade_normal(nrm, strength, flatten):
	v = nrm * 2.0 - 1.0
	# drop the low-frequency slopes (big bumps repeat visibly when tiled, like the albedo blotches)
	low = blur_wrap(v[..., :2], SIZE / 10.0)
	v[..., :2] -= flatten * low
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


def main():
	only = sys.argv[1:]
	for name, m in MATS.items():
		if only and name not in only:
			continue
		alb, nrm, rgh = m["src"]
		a = grade_albedo(load(alb), m)
		save(a, f"{OUT}/{name}_albedo.png")
		save(grade_normal(load(nrm), m["normal"], m["flatten"]), f"{OUT}/{name}_normal.png")
		save(grade_rough(load(rgh, "L"), *m["rough"]), f"{OUT}/{name}_rough.png", "L")
		print(name, "mean", np.round(a.reshape(-1, 3).mean(0), 3), "std", np.round(a.reshape(-1, 3).std(0), 3))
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
