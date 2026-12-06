#!/usr/bin/env python3
"""Shared helpers for the AI sound set: loading, trimming, measuring, loop making, deterministic writing.

Needs numpy, scipy, soundfile, ffmpeg (libvorbis). Python with those: /data/art/tools/ytdlp-venv/bin/python.
Everything is offline signal processing; nothing here touches the GPU or the game.
"""
import math
import subprocess
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt, sosfiltfilt

SR = 48000
WORK = Path("/data/art/work/panzer_lanes/ai_sound_set")
REPO = Path(__file__).resolve().parents[3]


def db(v):
    return 20 * math.log10(max(float(v), 1e-12))


def rms(x):
    return float(np.sqrt(np.mean(np.square(x)))) if len(x) else 0.0


# ------------------------------------------------------------------------------------------------ io
def load_mono48(path):
    """Any wav/flac/ogg -> mono float64 at 48 kHz ((L+R)/2, polyphase resample)."""
    x, sr = sf.read(str(path), always_2d=True, dtype="float64")
    x = x.mean(axis=1)
    if sr != SR:
        g = math.gcd(SR, int(sr))
        x = resample_poly(x, SR // g, int(sr) // g)
    return x


def write_wav16(path, x):
    """16-bit PCM mono WAV (rounded, no dither: deterministic)."""
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sf.write(str(path), np.clip(x, -1.0, 1.0), SR, subtype="PCM_16", format="WAV")


def write_ogg(path, x, quality=6):
    """Vorbis mono OGG like build_duel.py (-q:a 6); bitexact flags make the muxer serial number fixed."""
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    pcm = np.clip(x, -1.0, 1.0).astype("<f4").tobytes()
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-nostdin", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1",
                    "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", str(quality), "-flags", "+bitexact", "-fflags", "+bitexact",
                    "-map_metadata", "-1", str(path)], input=pcm, check=True)


def decode_any(path):
    """Decode through ffmpeg to mono 48 kHz float32 (what the game's importer sees for ogg)."""
    out = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-nostdin", "-i", str(path), "-f", "f32le", "-ar", str(SR),
                          "-ac", "1", "pipe:1"], stdout=subprocess.PIPE, check=True).stdout
    return np.frombuffer(out, dtype="<f4").astype(np.float64)


# ------------------------------------------------------------------------------------------------ filters / envelope
def highpass(x, fc=20.0, order=2):
    """Gentle DC / sub-sonic removal (zero-phase)."""
    return sosfiltfilt(butter(order, fc, "highpass", fs=SR, output="sos"), x)


def env_db(x, n=240):
    """RMS in dB per block of n samples (5 ms at 48 kHz)."""
    m = len(x) // n
    if m == 0:
        return np.array([-180.0])
    return 20 * np.log10(np.sqrt(np.mean(x[: m * n].reshape(m, n) ** 2, axis=1)) + 1e-9)


def trim_oneshot(x, pre_ms=3.0, lead_db=-38.0, tail_db=-50.0, max_s=3.0, min_fade_ms=120.0, fade_ms=None, fade_in_ms=2.0):
    """Cut the silence before the shot, cut the tail where the 5 ms envelope stays below tail_db (rel. peak) or at max_s,
    fade in `fade_in_ms`, squared fade-out (fade_ms: given, else 25% of the length but at least min_fade_ms)."""
    x = np.asarray(x, dtype=np.float64).copy()
    pk = np.abs(x).max()
    thr = pk * 10 ** (lead_db / 20)
    start = max(0, int(np.argmax(np.abs(x) > thr)) - int(pre_ms * SR / 1000))
    x = x[start:]
    e = env_db(x)
    above = np.where(e > e.max() + tail_db)[0]
    end = min(len(x), int((above[-1] + 1) * 240 + 0.05 * SR)) if len(above) else len(x)
    end = min(end, int(max_s * SR))
    x = x[:end]
    fo = int((fade_ms if fade_ms is not None else max(min_fade_ms, 0.25 * 1000 * len(x) / SR)) * SR / 1000)
    fo = min(fo, len(x) // 2)
    x[-fo:] *= np.linspace(1, 0, fo) ** 2
    fi = int(fade_in_ms * SR / 1000)
    x[:fi] *= np.linspace(0, 1, fi, endpoint=False)
    return x


# ------------------------------------------------------------------------------------------------ measurements
def spectrum_stats(x):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    e = np.abs(np.fft.rfft(x)) ** 2
    tot = e.sum() + 1e-30
    return dict(centroid=float((f * e).sum() / tot), low200=float(100 * e[f < 200].sum() / tot),
                sub80=float(100 * e[f < 80].sum() / tot), above2k=float(100 * e[f > 2000].sum() / tot),
                dominant=float(f[np.argmax(e)]))


def lufs(x):
    """Integrated loudness via ffmpeg ebur128 (informational: gated, K-weighted; short clips -> approximate)."""
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "pipe:0", "-af", "ebur128=peak=true",
                        "-f", "null", "-"], input=x.astype("<f4").tobytes(), stderr=subprocess.PIPE, stdout=subprocess.PIPE).stderr.decode()
    tail = p[p.rfind("Summary:"):]
    for line in tail.splitlines():
        line = line.strip()
        if line.startswith("I:"):
            return float(line.split()[1])
    return float("nan")


def measure(x):
    """The numbers reported per file: duration, peak, RMS (whole file and first second), centroid, low-band share, ..."""
    pk = np.abs(x).max()
    e = env_db(x)
    t20 = (np.where(e > e.max() - 20)[0][-1] + 1) * 0.005
    m = dict(dur=len(x) / SR, peak_db=db(pk), rms_db=db(rms(x)), rms1s_db=db(rms(x[:SR])), crest_db=db(pk) - db(rms(x)),
             t_minus20=float(t20), lufs=lufs(x))
    m.update(spectrum_stats(x))
    return m


def fmt_row(name, m):
    return (f"{name}\t{m['dur']:.2f}\t{m['peak_db']:.1f}\t{m['rms_db']:.1f}\t{m['rms1s_db']:.1f}\t{m['lufs']:.1f}\t"
            f"{m['centroid']:.0f}\t{m['low200']:.0f}\t{m['sub80']:.0f}\t{m['above2k']:.1f}")


HEADER = "file\tdur_s\tpeak_dBFS\tRMS_dBFS\tRMS_1s_dBFS\tLUFS_I\tcentroid_Hz\tlow<200Hz_%\tsub<80Hz_%\t>2kHz_%"


def features(x, max_s=2.0):
    """Feature vector used to rank variations by closeness to a pick: band energy (dB, 5 bands, first max_s) and the
    short-time envelope (dB rel. peak at fixed times). Takes should be trimmed first (attack at ~3 ms)."""
    seg = x[: int(max_s * SR)]
    f = np.fft.rfftfreq(len(seg), 1 / SR)
    e = np.abs(np.fft.rfft(seg * np.hanning(len(seg)))) ** 2
    edges = [20, 100, 250, 1000, 4000, 20000]
    bands = np.array([e[(f >= a) & (f < b)].sum() for a, b in zip(edges[:-1], edges[1:])]) + 1e-20
    bands_db = 10 * np.log10(bands / bands.sum())
    env = env_db(seg, 480)  # 10 ms
    env = env - env.max()
    times = [0.03, 0.08, 0.15, 0.3, 0.5, 0.8, 1.2, 1.7]
    envf = np.array([env[min(len(env) - 1, int(t / 0.01))] for t in times])
    return bands_db, np.maximum(envf, -60.0)


def distance(fa, fb):
    """Closeness of two feature vectors: band-share distance (dB rms) and envelope distance (dB rms) averaged."""
    return float(0.5 * np.sqrt(np.mean((fa[0] - fb[0]) ** 2)) + 0.5 * np.sqrt(np.mean((fa[1] - fb[1]) ** 2)))


# ------------------------------------------------------------------------------------------------ loops
def make_loop(x, start, length, xfade):
    """Seamless loop of `length` samples from x[start : start+length+xfade].

    The first `xfade` samples of the result are an equal-power crossfade from the material that follows the loop body
    (x[start+length : start+length+xfade]) into the head (x[start : start+xfade]): at the wrap the signal continues exactly
    as the original did (last sample x[start+length-1], first sample x[start+length], adjacent original samples).
    """
    seg = x[start: start + length + xfade].copy()
    assert len(seg) == length + xfade
    y = seg[:length].copy()
    t = np.linspace(0, np.pi / 2, xfade, endpoint=False)
    y[:xfade] = seg[:xfade] * np.sin(t) + seg[length: length + xfade] * np.cos(t)
    return y


def loop_seam(y):
    """Wrap discontinuity compared with normal sample-to-sample changes (dB re full scale)."""
    jump = abs(y[0] - y[-1])
    d = np.abs(np.diff(np.concatenate((y[-4800:], y[:4800]))))
    return dict(jump_db=db(jump), p99_step_db=db(np.quantile(d, 0.99)), median_step_db=db(np.median(d)),
                edge_gap_db=abs(db(rms(y[:2400])) - db(rms(y[-2400:]))))


def find_loop(x, min_s=3.0, max_s=6.0, xfade_s=0.5, step_s=0.1, margin_s=0.3, block_s=0.1):
    """Search (start, length) for the most seamless, most uniform loop body in a steady engine take.

    Score (lower is better) = crossfade level bump |dB| + 2 * spread of 100 ms block levels (p95 - p5, dB) + 3 * |corr| of
    the two overlapped pieces (uncorrelated pieces keep the power constant under an equal-power crossfade) + a penalty for a
    one-off event (max block level above the median). The loop end is moved to the nearest rising zero crossing so the first
    sample after the wrap is ~0. Returns (score, start, length, xfade, info) for the best candidate.
    """
    xf = int(xfade_s * SR)
    best = None
    blk = int(block_s * SR)
    for st in np.arange(margin_s, len(x) / SR - min_s - xfade_s - margin_s, step_s):
        for ln in np.arange(min_s, max_s + 1e-9, step_s):
            s0 = int(st * SR)
            L0 = int(ln * SR)
            if s0 + L0 + xf > len(x) - int(margin_s * SR):
                continue
            # snap the loop end (index s0+L) to a rising zero crossing within +-20 ms
            w = x[s0 + L0 - 960: s0 + L0 + 960]
            zc = np.where((w[:-1] < 0) & (w[1:] >= 0))[0]
            if len(zc) == 0:
                continue
            L = L0 - 960 + int(zc[np.argmin(np.abs(zc - 960))]) + 1
            if L < int(min_s * SR) or s0 + L + xf > len(x):
                continue
            a, b = x[s0: s0 + xf], x[s0 + L: s0 + L + xf]
            corr = float(np.dot(a, b) / (np.linalg.norm(a) * np.linalg.norm(b) + 1e-12))
            y = make_loop(x, s0, L, xf)
            ref = rms(y[xf:])
            bump = abs(db(rms(y[:xf])) - db(ref))
            seg = x[s0: s0 + L + xf]
            e = env_db(seg, blk)
            spread = float(np.percentile(e, 95) - np.percentile(e, 5))
            event = float(max(0.0, e.max() - np.median(e) - 3.0))
            score = bump + 2 * spread + 3 * abs(corr) + event
            if best is None or score < best[0]:
                best = (score, s0, L, xf, dict(bump_db=bump, spread_db=spread, corr=corr, event_db=event))
    return best
