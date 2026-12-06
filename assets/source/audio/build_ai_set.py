#!/usr/bin/env python3
"""Build assets/audio/ai/** (the AI-generated sound set) from the raw takes and the picks table ai_set_picks.json.

Input : raw takes in <work>/raw/{orig,sa3m,moss}/ (see ai_set_jobs.py, ai_gen_*.py, ai_set_collect.py) and ai_set_picks.json.
Output: assets/audio/ai/{gun,explosion,impact,engine}/..., assets/audio/ai/sources.json (provenance of every file).
Deterministic: plain numpy/scipy processing, rounded PCM16, Vorbis via ffmpeg with bitexact flags: two runs are byte-identical.

Processing (every file): mono, 48 kHz; 20 Hz zero-phase high-pass (DC / infrasound only); lead-in trimmed to 3 ms before the
shot; tail cut where the envelope stays 50 dB under the peak or at the calibre's length cap; 2 ms fade in, squared fade-out;
peak -1 dBFS; then a gain DOWN to the family's target level (RMS of the first second), never up past the -1 dBFS peak. One-shots
WAV PCM16; engine loops Vorbis OGG q6 after an equal-power crossfade of the tail into the head.
Engines: loop start / length come from ai_set_picks.json ("loop": [start_s, length_s, xfade_s]); `--search-loops` recomputes them
(ai_set_common.find_loop) and prints the values to paste.

Usage: python3 build_ai_set.py [--work DIR] [--out assets/audio/ai] [--search-loops]
Python with numpy/scipy/soundfile and ffmpeg+libvorbis: /data/art/tools/ytdlp-venv/bin/python.
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ai_set_common import *  # noqa: E402,F403

HERE = Path(__file__).resolve().parent


def resolve(work, ref):
    d, name = ref.split("/", 1)
    for ext in (".wav", ".flac", ".ogg"):
        p = work / "raw" / d / (name + ext)
        if p.exists():
            return p
    raise FileNotFoundError(ref)


def manifest_record(work, ref):
    d, name = ref.split("/", 1)
    for line in (work / "raw" / d / "manifest.jsonl").open():
        r = json.loads(line)
        if r.get("id") == name:
            return {k: r[k] for k in ("model", "sound_id", "prompt_idx", "prompt", "seed", "steps", "cfg") if k in r} | (
                {"ckpt": r["ckpt"]} if "ckpt" in r else {}) | ({"section": r["section"]} if "section" in r else {})
    raise KeyError(ref)


def shot(work, ref, cap, target_rms1s, min_fade_ms):
    x = highpass(load_mono48(resolve(work, ref)))
    x = trim_oneshot(x, max_s=cap, min_fade_ms=min_fade_ms)
    x = x / np.abs(x).max() * 10 ** (-1 / 20)                    # peak -1 dBFS
    gain_db = min(0.0, target_rms1s - db(rms(x[:SR])))           # level matching: down only
    return x * 10 ** (gain_db / 20), gain_db


def build_shots(work, out, picks, sources):
    for family, spec in picks["oneshots"].items():
        for name, take in zip(spec["files"], spec["takes"]):
            x, g = shot(work, take["src"], spec["cap_s"], spec["target_rms1s_db"], spec.get("min_fade_ms", 150))
            path = out / name
            write_wav16(path, x)
            sources[name] = dict(family=family, src=take["src"], kind=take["kind"], why=take.get("why", ""),
                                 level_gain_db=round(g, 2), target_rms1s_db=spec["target_rms1s_db"], **manifest_record(work, take["src"]))


def build_engines(work, out, picks, sources, search):
    for pair, spec in picks["engines"].items():
        xs = {}
        for role in ("idle", "drive"):
            t = spec[role]
            x = highpass(load_mono48(resolve(work, t["src"])))
            if search or "loop" not in t:
                best = find_loop(x, min_s=spec.get("min_s", 4.0), max_s=spec.get("max_s", 6.0), xfade_s=spec.get("xfade_s", 0.5))
                t["loop"] = [best[1] / SR, best[2] / SR, best[3] / SR]
                print(f"{pair}/{role}: loop {t['loop']} score {best[0]:.2f} {best[4]}")
            s0, ln, xf = (int(round(v * SR)) for v in t["loop"])
            y = make_loop(x, s0, ln, xf)
            y = y / np.abs(y).max() * 10 ** (-1 / 20)
            xs[role] = y
        # same RMS for both loops of a pair (the game crossfades them by speed); never above peak -1 dBFS
        target = spec["target_rms_db"]
        for role, y in xs.items():
            g = min(target - db(rms(y)), -1 - db(np.abs(y).max()))
            xs[role] = y * 10 ** (g / 20)
            t = spec[role]
            if t.get("dropped"):   # kept in the picks as history (it still matches the pair's RMS above), not written any more
                continue
            write_ogg(out / t["file"], xs[role])
            sources[t["file"]] = dict(family="engine " + pair, src=t["src"], kind=t["kind"], why=t.get("why", ""), loop_s=t["loop"],
                                      level_gain_db=round(g, 2), target_rms_db=target, **manifest_record(work, t["src"]))


def model_name(rec):
    m = rec["model"]
    if m == "moss":
        return "MOSS-SoundEffect v2.0 (Apache 2.0)"
    if m == "sa3m":
        return "Stable Audio 3 Medium (Stability AI Community License)"
    return "Stable Audio 3 " + ("Small SFX Base" if "base" in m else "Small SFX") + " (Stability AI Community License)"


def write_readme(out, sources):
    rows = ["| File | Model | Take (prompt id, seed, steps, cfg) | Kind | Level gain dB |", "|---|---|---|---|---:|"]
    for name in sorted(sources):
        r = sources[name]
        pid = f"p{r['prompt_idx']}" if "prompt_idx" in r else "L"
        rows.append(f"| `{name}` | {model_name(r)} | {r['src']}: {r.get('sound_id', r.get('section', ''))} {pid}, seed {r['seed']}, {r['steps']} steps, cfg {r['cfg']:g} | "
                    f"{r['kind']} | {r['level_gain_db']:+.1f} |")
    text = ("# AI-generated sound set (2026-12-06)\n\nGenerated, picked and processed by `assets/source/audio/build_ai_set.py` "
            "from `ai_set_picks.json` (raw takes and manifests with every prompt, seed, steps and cfg live outside git in "
            "`/data/art/work/panzer_lanes/ai_sound_set/raw/`). Mono, 48 kHz; one-shots PCM16 WAV, engine loops Vorbis OGG "
            "(seamless equal-power crossfade). Provenance of every file (full prompt text included) is in `sources.json`. "
            "Selected by measurement, not by ear. Audit: `check_ai_set.py`.\n\n" + "\n".join(rows) + "\n\n"
            "## Licences\n\n- MOSS-SoundEffect v2.0: Apache 2.0, no registration, outputs unrestricted; optional credit line.\n"
            "- Stable Audio 3 Medium and Small SFX: Stability AI Community License: free commercial use below USD 1M annual revenue, "
            "registration at stability.ai/community-license for commercial use, \"Powered by Stability AI\" notice, we own the outputs, "
            "outputs must not be used to train another foundation model.\n- The Stable Audio text encoder is T5Gemma: the Gemma Terms of Use "
            "(section 3.3) say Google claims no rights in outputs and outputs are not model derivatives; it does not constrain the audio.\n")
    (out / "README.md").write_text(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default=str(WORK))
    ap.add_argument("--out", default=str(REPO / "assets/audio/ai"))
    ap.add_argument("--picks", default=str(HERE / "ai_set_picks.json"))
    ap.add_argument("--search-loops", action="store_true")
    a = ap.parse_args()
    work, out = Path(a.work), Path(a.out)
    picks = json.loads(Path(a.picks).read_text())
    sources = {}
    build_shots(work, out, picks, sources)
    build_engines(work, out, picks, sources, a.search_loops)
    (out / "sources.json").write_text(json.dumps(sources, indent=1, sort_keys=True) + "\n")
    write_readme(out, sources)
    if a.search_loops:
        Path(a.picks).write_text(json.dumps(picks, indent=1) + "\n")
    print(len(sources), "files written to", out)


if __name__ == "__main__":
    main()
