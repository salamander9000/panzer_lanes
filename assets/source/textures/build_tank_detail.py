#!/usr/bin/env python3
"""Builds assets/textures/tanks/tank_detail.png, the tiling detail map of the shared tank surface shader.

One 512 px RGBA PNG, linear data (not colour), tiles seamlessly:
  R, G  detail normal X / Y (OpenGL convention, 0.5 = flat), derived from a height = Metal029 Displacement
        (high-passed) + the grain below; the source NormalGL is too faint at 512 px.
  B     fine steel grain (albedo / roughness modulation, mean 0.5); luminance of Metal029 Color, high-passed.
  A     macro breakup noise (own work): periodic 1/f noise, histogram-equalised to an even 0..1 spread so a
        threshold of x covers x of the surface (dust / mud coverage, paint mottle).

Source: /data/art/cache/ambientcg/Metal029/ (https://ambientcg.com/view?id=Metal029, CC0 1.0).
Run: python3 assets/source/textures/build_tank_detail.py   (numpy + Pillow; deterministic, seed 7)
"""
import os
import numpy as np
from PIL import Image, ImageFilter

SRC = "/data/art/cache/ambientcg/Metal029"
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "textures", "tanks", "tank_detail.png")
SIZE = 512
SEED = 7
NORMAL_SPREAD = 0.30      # std of the normal X / Y around 0.5 (the shader scales it again with grain_normal)
HEIGHT_GRAIN_MIX = 0.5    # height = displacement * (1 - mix) + grain * mix
GRAIN_HIGHPASS_PX = 48    # removes the source's large blotches from the grain (the macro noise in A does those)
GRAIN_STD = 0.16          # spread of the grain around 0.5
NOISE_BETA = 2.3          # 1/f^beta spectrum: higher = cloudier
NOISE_MIN_FREQ = 2        # lowest frequency in cycles per tile (no single blob fills the tile)


def load(name: str) -> np.ndarray:
	im = Image.open(os.path.join(SRC, f"Metal029_1K-JPG_{name}.jpg")).convert("RGB")
	# LANCZOS on a tiling image: pad by wrapping so the borders stay seamless
	a = np.asarray(im, dtype=np.float32) / 255.0
	pad = 16
	a = np.pad(a, ((pad, pad), (pad, pad), (0, 0)), mode="wrap")
	big = Image.fromarray((a * 255).astype(np.uint8))
	s = SIZE / im.width
	big = big.resize((round(big.width * s), round(big.height * s)), Image.LANCZOS)
	p = round(pad * s)
	return np.asarray(big, dtype=np.float32)[p:p + SIZE, p:p + SIZE] / 255.0


def wrap_blur(a: np.ndarray, radius: float) -> np.ndarray:
	"""Gaussian blur on a periodic 2D array (FFT, so the tile stays seamless)."""
	f = np.fft.fftfreq(a.shape[0])
	fx, fy = np.meshgrid(f, f)
	g = np.exp(-2 * (np.pi * radius) ** 2 * (fx ** 2 + fy ** 2))
	return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def equalise(a: np.ndarray) -> np.ndarray:
	r = a.ravel().argsort().argsort().reshape(a.shape)
	return r / (a.size - 1)


def main() -> None:
	col = load("Color")
	lum = col @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
	hp = lum - wrap_blur(lum, GRAIN_HIGHPASS_PX)
	grain = np.clip(0.5 + hp / (hp.std() + 1e-6) * GRAIN_STD, 0.0, 1.0)

	disp = load("Displacement")[..., 0]
	disp = disp - wrap_blur(disp, GRAIN_HIGHPASS_PX)
	h = disp / (disp.std() + 1e-6) * (1 - HEIGHT_GRAIN_MIX) + (grain - 0.5) / GRAIN_STD * HEIGHT_GRAIN_MIX
	h = wrap_blur(h, 0.8)
	dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
	dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
	sc = NORMAL_SPREAD / (np.sqrt((dx ** 2 + dy ** 2).mean()) + 1e-6)
	nx = np.clip(0.5 - dx * sc, 0, 1)
	ny = np.clip(0.5 + dy * sc, 0, 1)   # OpenGL: +Y up, image rows grow down

	rng = np.random.default_rng(SEED)
	f = np.fft.fftfreq(SIZE) * SIZE
	fx, fy = np.meshgrid(f, f)
	k = np.sqrt(fx ** 2 + fy ** 2)
	amp = np.where(k >= NOISE_MIN_FREQ, 1.0 / np.maximum(k, 1.0) ** (NOISE_BETA / 2.0 + 0.5), 0.0)
	spec = amp * np.exp(2j * np.pi * rng.random((SIZE, SIZE)))
	noise = equalise(np.real(np.fft.ifft2(spec)))

	rgba = np.stack([nx, ny, grain, noise], axis=-1)
	out = (np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8)
	Image.fromarray(out, "RGBA").save(os.path.abspath(OUT), optimize=True)
	print(os.path.abspath(OUT), "grain mean %.3f noise mean %.3f" % (grain.mean(), noise.mean()))


if __name__ == "__main__":
	main()
