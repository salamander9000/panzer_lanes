#!/usr/bin/env python3
"""Rank new seeds ("variations") by closeness to David's pick, per calibre pool. Measurement only; nobody listened.

For every pool the reference (David's pick) and every candidate (same model + prompt + settings, other seed, or the same
seed at 100 steps for MOSS) are cut like the final files (calibre length cap, peak -1 dBFS) and compared on band energy shares
(5 bands) and the decay envelope (8 time points): distance = mean of the two rms differences in dB (ai_set_common.distance).
Prints a table per pool; the choice is then written by hand into ai_set_picks.json.

Usage: ai_set_select.py [--work /data/art/work/panzer_lanes/ai_sound_set]
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ai_set_common import *  # noqa: E402,F403

CAP = {"37": 1.1, "50": 1.5, "75": 2.0, "88": 2.5, "128": 3.0}   # length cap in seconds per calibre


def resolve(work, ref):
    d, name = ref.split("/", 1)
    for ext in (".wav", ".flac", ".ogg"):
        p = work / "raw" / d / (name + ext)
        if p.exists():
            return p
    raise FileNotFoundError(ref)


def cut(work, ref, cap):
    x = highpass(load_mono48(resolve(work, ref)))
    x = trim_oneshot(x, max_s=cap)
    return x / np.abs(x).max() * 10 ** (-1 / 20)


POOLS = {
    "37 (sa3m, explosion p0, 8 st / cfg 1)": ("37", "orig/sa3m_explosion_p0_s4102",
                                               [f"sa3m/explosion_p0_s{s}" for s in range(4110, 4134)]),
    "50 (sa3m 4100 pick, same prompt/settings)": ("50", "orig/sa3m_explosion_p0_s4100",
                                                   [f"sa3m/explosion_p0_s{s}" for s in range(4110, 4134)]),
    "50 (moss cannon_88 p0 8801, 30 st / cfg 4)": ("50", "orig/moss_cannon_88_p0_s8801",
                                                     [f"moss/cannon_88_p0_s{s}" for s in range(8810, 8814)] + ["moss/cannon_88_p0_s8801_st100"]),
    "75 (moss explosion p0 4102)": ("75", "orig/moss_explosion_p0_s4102",
                                    [f"moss/explosion_p0_s{s}" for s in range(4110, 4114)] + ["moss/explosion_p0_s4102_st100"]),
    "88 (moss explosion p1 4201)": ("88", "orig/moss_explosion_p1_s4201",
                                    [f"moss/explosion_p1_s{s}" for s in range(4210, 4214)] + ["moss/explosion_p1_s4201_st100"]),
    "128 (moss explosion p2 4301)": ("128", "orig/moss_explosion_p2_s4301",
                                     [f"moss/explosion_p2_s{s}" for s in range(4310, 4314)] + ["moss/explosion_p2_s4301_st100"]),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default=str(WORK))
    a = ap.parse_args()
    work = Path(a.work)
    for title, (cal, ref, cands) in POOLS.items():
        cap = CAP[cal]
        xr = cut(work, ref, cap)
        fr = features(xr)
        print(f"\n== {title}; cap {cap} s\n{HEADER}\tdist")
        print(fmt_row("REF " + ref, measure(xr)) + "\t0")
        rows = []
        for c in cands:
            try:
                x = cut(work, c, cap)
            except FileNotFoundError:
                continue
            rows.append((distance(fr, features(x)), c, measure(x)))
        for d, c, m in sorted(rows, key=lambda r: r[0]):
            print(fmt_row(c, m) + f"\t{d:.2f}")


if __name__ == "__main__":
    main()
