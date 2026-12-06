#!/usr/bin/env python3
"""Build the ricochet listening page (self-contained HTML, clips embedded as base64 Ogg Vorbis, native <audio controls>, no autoplay).

Clips: the game's current assets/audio/impact/ricochet.wav, David's small_sfx#4 pick (the file used in the set), and the new SA3 Medium
and MOSS ricochet takes from <work>/raw/{sa3m,moss}/ (ai_set_jobs.py ricochet_new jobs). Every clip is cut like the final files
(mono 48 kHz, lead-in trimmed, tail cut, short fades) and peak-normalised to -3 dBFS so they can be compared at one volume.
Each card has a measured note (length, attack, centroid, low share, falling-whine track); the order inside a model block is by
whine evidence (a guess from numbers, not a quality claim).

Usage: python3 ai_ricochet_page.py [--work DIR] [--out /data/panzer_lanes/review/ricochet_ai_2026-12-06]
"""
import argparse
import base64
import html
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.signal import stft

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ai_set_common import *  # noqa: E402,F403


def whine(x):
    """Track the dominant tone in 600-9000 Hz after the strike; return dict(start_hz, end_hz, dur_s, slope) or None."""
    f, t, Z = stft(x, SR, nperseg=2048, noverlap=1536)
    P = np.abs(Z) ** 2
    m = (f >= 600) & (f <= 9000)
    Pb = P[m]
    fb = f[m]
    tot = Pb.sum(axis=0) + 1e-20
    pk = Pb.max(axis=0)
    lvl = 10 * np.log10(tot / tot.max())
    t0 = t[int(np.argmax(tot))] + 0.10
    ok = (t > t0) & (lvl > -32) & (pk / tot > 0.12)
    idx = np.where(ok)[0]
    if len(idx) < 4:
        return None
    freqs = fb[Pb.argmax(axis=0)][idx]
    tt = t[idx]
    slope = float(np.polyfit(tt, freqs, 1)[0])
    return dict(start_hz=float(np.median(freqs[:3])), end_hz=float(np.median(freqs[-3:])), dur_s=float(tt[-1] - tt[0]),
                frames=int(len(idx)), slope=slope)


def note(x):
    m = measure(x)
    peak_ms = float(np.argmax(np.abs(x)) * 1000 / SR)
    w = whine(x)
    s = (f"{m['dur']:.2f} s, loudest sample at {peak_ms:.0f} ms, centroid {m['centroid']:.0f} Hz, <200 Hz {m['low200']:.0f}%, "
         f">2 kHz {m['above2k']:.0f}%, {m['t_minus20']:.2f} s to -20 dB; ")
    if w and w["slope"] < -300 and w["dur_s"] >= 0.2:
        s += f"falling tone {w['start_hz']:.0f} to {w['end_hz']:.0f} Hz over {w['dur_s']:.2f} s ({w['slope']:.0f} Hz/s)"
    elif w:
        s += f"tonal tail without a clear fall ({w['start_hz']:.0f} to {w['end_hz']:.0f} Hz, {w['slope']:+.0f} Hz/s)"
    else:
        s += "no tonal tail found"
    return s, w, m


def clip(x):
    y = x / np.abs(x).max() * 10 ** (-3 / 20)
    p = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-nostdin", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "pipe:0",
                        "-c:a", "libvorbis", "-q:a", "5", "-f", "ogg", "pipe:1"], input=y.astype("<f4").tobytes(),
                       stdout=subprocess.PIPE, check=True)
    return base64.b64encode(p.stdout).decode()


def load_cut(path):
    return trim_oneshot(highpass(load_mono48(path)), max_s=2.5, min_fade_ms=150)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default=str(WORK))
    ap.add_argument("--out", default="/data/panzer_lanes/review/ricochet_ai_2026-12-06")
    a = ap.parse_args()
    work, out = Path(a.work), Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    cards = {"ref": [], "sa3m": [], "moss": []}
    orig = {json.loads(l)["id"]: json.loads(l) for l in (work / "raw/orig/manifest.jsonl").open() if l.strip()}
    r = orig["small_sfx_ricochet_L1_s7210"]
    x = load_cut(work / "raw/orig" / r["file"])
    n, w, m = note(x)
    cards["ref"].append((0, f"small_sfx#4 (David's pick, used as the game ricochet) · L1 · seed {r['seed']} · {r['steps']} steps, cfg {r['cfg']:g}", r["prompt"], n, clip(x)))
    x = trim_oneshot(highpass(load_mono48(REPO / "assets/audio/impact/ricochet.wav")), max_s=2.5, min_fade_ms=20)
    n, w, m = note(x)
    cards["ref"].append((1, "current game ricochet (assets/audio/impact/ricochet.wav; Nox_Sound metal + synthesized ring)", "", n, clip(x)))
    for model in ("sa3m", "moss"):
        lines = [json.loads(l) for l in (work / "raw" / model / "manifest.jsonl").open() if l.strip()]
        for r in lines:
            if r["sound_id"] != "ricochet_new":
                continue
            p = work / "raw" / model / r["file"]
            x = load_cut(p)
            n, w, m = note(x)
            score = (w["dur_s"] if w and w["slope"] < -300 else 0.0) + (0.5 if w and w["slope"] < -300 else 0.0)
            label = f"{'SA3 Medium' if model == 'sa3m' else 'MOSS'} · p{r['prompt_idx']} · seed {r['seed']} · {r['steps']} steps, cfg {r['cfg']:g}"
            cards[model].append((-score, label, r["prompt"], n, clip(x)))
    h = ["<!doctype html><meta charset=utf-8><title>Ricochet: new AI takes</title>",
         "<style>body{font:15px system-ui,sans-serif;background:#16181b;color:#ddd;max-width:980px;margin:1.5em auto;padding:0 1em}"
         "h1{font-size:1.4em}h2{margin-top:1.6em;border-bottom:1px solid #444}.c{background:#20242a;border-radius:6px;padding:.6em .9em;margin:.7em 0}"
         ".l{font-weight:600}.p{color:#999;font-size:.85em;margin:.2em 0}.n{color:#9ab;font-size:.85em;margin-top:.3em}audio{width:100%;margin-top:.3em}</style>",
         "<h1>Ricochet: new AI takes against the current game sound</h1>",
         "<p>No autoplay; start at a modest volume. All clips are cut (lead-in trimmed, tail faded) and peak-normalised to -3 dBFS, so they play at about one level. "
         "Nobody has listened to the new takes: the notes are measurements, the order inside a block is a guess from the numbers (clear falling tone first).</p>"]
    blocks = [("Reference", "ref"), ("Stable Audio 3 Medium (8 steps, cfg 1)", "sa3m"), ("MOSS-SoundEffect v2.0 (30 steps, cfg 4)", "moss")]
    for title, k in blocks:
        h.append(f"<h2>{title}</h2>")
        for it in sorted(cards[k], key=lambda c: c[0]):
            _, label, prompt, n, b64 = it
            h.append(f"<div class=c><div class=l>{html.escape(label)}</div>" + (f"<div class=p>{html.escape(prompt)}</div>" if prompt else "") +
                     f"<audio controls preload=none src='data:audio/ogg;base64,{b64}'></audio><div class=n>{html.escape(n)}</div></div>")
    (out / "01_listen.html").write_text("\n".join(h))
    print("clips:", {k: len(v) for k, v in cards.items()}, "->", out / "01_listen.html")


if __name__ == "__main__":
    main()
