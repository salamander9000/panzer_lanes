#!/usr/bin/env python3
"""Audit assets/audio/ai/**: format, level, spectrum, loop seams, weight order across calibres, .import sidecars.

Prints one TSV row per file (duration, peak, RMS, RMS of the first second, LUFS-I, centroid, low-band share <200 Hz, sub-80 Hz share, >2 kHz share;
for loops also the decoded wrap step and edge-level gap, like check_duel.py) and asserts the rules of the set. Exit 1 on a violation.

Usage: python3 check_ai_set.py [--bank assets/audio/ai]   (numpy/scipy/soundfile, ffmpeg, ffprobe)
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ai_set_common import *  # noqa: E402,F403

GUNS = ["37", "50", "75", "88", "128"]
FILES = ([f"gun/fire_{c}{s}.wav" for c in GUNS for s in ("", "_02", "_03")] +
         ["explosion/tank_destroyed.wav", "explosion/tank_destroyed_02.wav", "explosion/tank_destroyed_03.wav", "impact/ricochet.wav",
          "engine/idle_loop.ogg", "engine/drive_loop.ogg"])
OPTIONAL = ["engine/drive_loop_alt.ogg"]   # ai_alt = the AI idle (6100) + this drive (6702); the 6301 idle was dropped (David 2026-12-06)


def probe(path):
    s, = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "stream=codec_name,channels,sample_rate",
                                            "-of", "json", str(path)]))["streams"]
    return s["codec_name"], int(s["channels"]), int(s["sample_rate"])


def check_import(path, loop):
    side = path.with_suffix(path.suffix + ".import")
    assert side.exists(), f"{side} missing (run godot --headless --import)"
    t = side.read_text()
    want = ["loop=true", "loop_offset=0"] if loop else ["edit/loop_mode=0", "edit/trim=false", "edit/normalize=false", "compress/mode=0"]
    for w in want:
        assert w in t.splitlines(), f"{side}: expected {w}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bank", default=str(REPO / "assets/audio/ai"))
    a = ap.parse_args()
    bank = Path(a.bank)
    names = FILES + [n for n in OPTIONAL if (bank / n).exists()]
    print(HEADER + "\twrap_dBFS\tp99_step_dBFS\tedge_gap_dB")
    rows = {}
    for n in names:
        p = bank / n
        loop = n.endswith(".ogg")
        codec, ch, sr = probe(p)
        assert (codec, ch, sr) == ("vorbis" if loop else "pcm_s16le", 1, SR), (n, codec, ch, sr)
        x = decode_any(p)
        m = measure(x)
        rows[n] = m
        extra = ""
        if loop:
            s = loop_seam(x)
            extra = f"\t{s['jump_db']:.1f}\t{s['p99_step_db']:.1f}\t{s['edge_gap_db']:.2f}"
            assert s["jump_db"] < s["p99_step_db"] + 1 and s["edge_gap_db"] < 2, (n, "loop seam", s)
        else:
            assert abs(x[0]) < 1e-3 and abs(x[-1]) < 1e-3, (n, "one-shot edges not at zero")
        assert m["peak_db"] < -0.5, (n, "peak", m["peak_db"])
        assert m["rms_db"] > -40, (n, "too quiet")
        check_import(p, loop)
        print(fmt_row(n, m) + extra)
    # weight grows with calibre: mean RMS of the first second and mean LUFS per calibre must increase
    avg = {c: np.mean([rows[f"gun/fire_{c}{s}.wav"]["rms1s_db"] for s in ("", "_02", "_03")]) for c in GUNS}
    avl = {c: np.mean([rows[f"gun/fire_{c}{s}.wav"]["lufs"] for s in ("", "_02", "_03")]) for c in GUNS}
    print("# mean RMS(1 s) per calibre:", {c: round(v, 1) for c, v in avg.items()})
    print("# mean LUFS-I per calibre:", {c: round(v, 1) for c, v in avl.items()})
    for lo, hi in zip(GUNS, GUNS[1:]):
        assert avg[lo] < avg[hi], (lo, hi, "RMS does not grow with calibre")
        assert avl[lo] < avl[hi] + 0.5, (lo, hi, "LUFS does not grow with calibre")
    for pair in (("idle_loop", "drive_loop"), ("idle_loop", "drive_loop_alt")):
        i, d = (f"engine/{k}.ogg" for k in pair)
        if i in rows and d in rows:
            gap = abs(rows[i]["rms_db"] - rows[d]["rms_db"])
            print(f"# {pair[0]} vs {pair[1]}: RMS gap {gap:.2f} dB, centroid {rows[i]['centroid']:.0f} vs {rows[d]['centroid']:.0f} Hz, "
                  f"low<200 {rows[i]['low200']:.0f}% vs {rows[d]['low200']:.0f}%")
            assert gap < 1.0, (pair, "RMS gap")
    print(f"# {len(names)} files OK")


if __name__ == "__main__":
    main()
