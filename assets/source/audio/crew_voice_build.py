#!/usr/bin/env python3
"""Build the crew-voice banks that live in git: assets/audio/voice/ours_{ic,radio}_{de,en}/.

A bank = one directory = one language of one set: `<callout>_<NN>.ogg` clips (mono, 48 kHz Ogg Vorbis, trimmed,
loudness-matched to -20 LUFS integrated, true peak <= -1 dBTP) and a `manifest.json` (see assets/audio/README.md,
section "Crew voices"). Which dry take goes into which callout comes from the picks file next to this script
(`crew_voice_picks.json`): re-pick there and rerun, nothing else changes.

    python3 assets/source/audio/crew_voice_build.py [--picks FILE] [--banks ours_ic_de,...] [--generate]
                                                    [--out assets/audio/voice] [--quality 3]
    python3 assets/source/audio/crew_voice_build.py --make-default-picks   # rewrite the picks file from the round-3 curation

Needs: Python 3 with numpy, scipy, soundfile, pyloudnorm and ffmpeg (libvorbis). Use the moss-sfx venv
(/data/art/tools/moss-sfx-venv/bin/python on blackbird); it has all of them.

The dry TTS takes and the comms chain modules are not in git. They live in the audition work folder
WORK = /data/art/work/panzer_lanes/crew_voices/ (raw/<engine>/<lang>/<voice>__<line>__<style>__s<seed>.wav, comms.py,
comms3.py, mix_r3.py; how that folder was made: its NOTES.md). `--generate` makes a missing dry take with the generator
of its engine (gen_qwen.py: Qwen3-TTS, gen_cosy.py: CosyVoice3; both Apache-2.0, own venvs under /data/art/tools/,
one GPU job at a time).

The shared helpers (trim_pad, normalise_loudness, encode_ogg, write_bank) do not depend on the chains.
"""
import argparse
import json
import os
import re
import subprocess
import sys

import numpy as np
import soundfile as sf
from scipy import signal

SR = 48000
TARGET_LUFS = -20.0
TRUE_PEAK_MAX = -1.5   # before encoding: Vorbis adds up to ~0.7 dB of overshoot, the decoded clips stay <= -1 dBTP
PAD_MS = 30.0
OGG_QUALITY = 3.0
RADIO_QUALITY = "clean"   # round-3 radio presets: clean | noisy | far (noisy / far add crackle, fades and drop-outs that eat syllables)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
WORK = "/data/art/work/panzer_lanes/crew_voices"
VENV = "/data/art/tools"
CALLOUTS = ["spotted", "target", "fire", "loaded", "hit_dealt", "miss", "ricochet", "hit_taken", "engine_hit", "on_fire",
            "bailout", "reloading", "kill", "move_out", "halt", "reverse"]
ENGINES = {  # picks "engine" -> (raw dir in WORK, model name for the manifest, generator, venv python)
    "qwen": ("qwen", "Qwen3-TTS-12Hz-1.7B-VoiceDesign", "gen_qwen.py", f"{VENV}/tts-qwen-venv/bin/python"),
    "cosy": ("cosyvoice", "Fun-CosyVoice3-0.5B-2512", "gen_cosy.py", f"{VENV}/tts-cosy-venv/bin/python"),
}
BANKS = {  # bank id -> (chain, language, label)
    "ours_ic_de": ("ic", "de", "Panzer Lanes crew, intercom (German)"),
    "ours_ic_en": ("ic", "en", "Panzer Lanes crew, intercom (English)"),
    "ours_radio_de": ("radio", "de", "Panzer Lanes crew, radio (German)"),
    "ours_radio_en": ("radio", "en", "Panzer Lanes crew, radio (English)"),
}


# ---------------------------------------------------------------------------------------------- shared helpers
def true_peak_db(y, sr=SR):
    """True peak (dBTP) by 4x oversampling."""
    up = signal.resample_poly(y, 4, 1) if len(y) else y
    return float(20 * np.log10(np.abs(up).max() + 1e-12))


def measure_lufs(y, sr=SR):
    """BS.1770 integrated loudness of a short clip (zero-padded to 0.6 s so the 400 ms gating blocks exist)."""
    import pyloudnorm as pyln
    z = np.concatenate([y, np.zeros(max(0, int(0.6 * sr) - len(y)))]).astype(np.float64)
    return float(pyln.Meter(sr).integrated_loudness(z))


def trim_pad(y, sr=SR, thr_db=-42.0, pad_ms=PAD_MS, fade_ms=4.0):
    """Cut leading / trailing silence: frames (5 ms RMS) more than |thr_db| below the loudest frame count as silence.
    pad_ms of the original signal are kept on both sides (zeros if the clip has less)."""
    w = int(sr * 0.005)
    n = len(y) // w
    if n == 0:
        return y
    e = np.sqrt((y[: n * w].reshape(n, w) ** 2).mean(axis=1) + 1e-14)
    act = np.where(e > e.max() * 10 ** (thr_db / 20))[0]
    a, b = act[0] * w, (act[-1] + 1) * w
    pad = int(sr * pad_ms / 1000)
    a2, b2 = a - pad, b + pad
    out = np.zeros(b2 - a2, dtype=np.float32)
    s, t = max(a2, 0), min(b2, len(y))
    out[s - a2: t - a2] = y[s:t]
    f = int(sr * fade_ms / 1000)
    out[:f] *= np.linspace(0, 1, f)
    out[-f:] *= np.linspace(1, 0, f)
    return out


def soft_limit(y, ceil_db=-1.5, knee=0.5):
    c = 10 ** (ceil_db / 20)
    a = np.abs(y)
    over = a > knee
    out = y.copy()
    out[over] = np.sign(y[over]) * (knee + (c - knee) * np.tanh((a[over] - knee) / (c - knee)))
    return out


def normalise_loudness(y, target=TARGET_LUFS, tp_max=TRUE_PEAK_MAX, sr=SR):
    """Gain to `target` LUFS; if the true peak then exceeds tp_max, a soft limiter and, if needed, a gain cut.
    Returns (clip, final LUFS, final dBTP). Very peaky clips can end up a little under target (reported)."""
    g = target - measure_lufs(y, sr)
    y1 = (y * 10 ** (g / 20)).astype(np.float32)
    if true_peak_db(y1, sr) > tp_max:
        y1 = soft_limit(y1, ceil_db=tp_max - 0.5)
    for _ in range(8):
        tp = true_peak_db(y1, sr)
        if tp <= tp_max:
            break
        y1 = (y1 * 10 ** ((tp_max - tp - 0.05) / 20)).astype(np.float32)
    return y1, measure_lufs(y1, sr), true_peak_db(y1, sr)


def encode_ogg(y, path, sr=SR, quality=OGG_QUALITY):
    """Mono float32 -> Ogg Vorbis (libvorbis, -q:a quality) through ffmpeg."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = np.clip(y, -1.0, 1.0).astype("<f4").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(sr), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1", path], input=pcm, check=True)


def finish_clip(y, path, thr_db=-42.0, quality=OGG_QUALITY):
    """trim -> loudness -> ogg; the encoded file is decoded again and, if Vorbis overshoots past -1 dBTP, re-encoded
    with a little less gain. Returns dict(lufs, tp, dur) of the DECODED file."""
    y = trim_pad(np.asarray(y, dtype=np.float32), SR, thr_db)
    y, _, _ = normalise_loudness(y)
    for _ in range(6):
        encode_ogg(y, path, SR, quality)
        d, sr = sf.read(path, dtype="float32")
        tp = true_peak_db(d)
        if tp <= -1.0:
            break
        y = (y * 10 ** ((-1.0 - tp - 0.1) / 20)).astype(np.float32)
    return dict(lufs=round(measure_lufs(d), 2), tp=round(tp, 2), dur=round(len(y) / SR, 3))


def write_bank(outdir, bank_id, language, label, callouts, clips, notes):
    """callouts: {callout: [filenames]} (all 16 keys are written, empty list = none); clips: {filename: {source, text, note}}."""
    full = {c: list(callouts.get(c, [])) for c in CALLOUTS}
    man = dict(bank_id=bank_id, language=language, label=label, callouts=full, clips=clips, notes=notes)
    with open(os.path.join(outdir, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(man, f, ensure_ascii=False, indent=1)
        f.write("\n")


# ---------------------------------------------------------------------------------------------- our takes and chains
def take_path(engine, lang, take):
    return f"{WORK}/raw/{ENGINES[engine][0]}/{lang}/{take}.wav"


def ensure_take(engine, lang, take, generate):
    p = take_path(engine, lang, take)
    if os.path.exists(p):
        return p
    if not generate:
        sys.exit(f"missing dry take {p} (run with --generate)")
    voice, line, style, seed = take.split("__")
    seed = seed.lstrip("s")
    _, _, gen, py = ENGINES[engine]
    cmd = [py, f"{WORK}/{gen}", "--lang", lang, "--voices", voice, "--lines", line, "--styles", style, "--seeds", seed]
    print("generating", take, flush=True)
    subprocess.run(cmd, check=True, cwd=WORK)
    if not os.path.exists(p):
        sys.exit(f"generator did not write {p}")
    return p


def load_chain():
    sys.path.insert(0, WORK)
    import mix_r3 as M3  # noqa: E402  (round-3 chain; imports comms / comms3 from WORK)
    return M3


def render_take(M3, path, lang, chain, panic):
    """Dry take -> through the comms chain, voice only (no engine bed, no ambient, no thump)."""
    x, sr = sf.read(path)
    x = (x.mean(axis=1) if x.ndim > 1 else x).astype(np.float32)
    seed = sum(map(ord, os.path.basename(path))) % 100000          # same rule as render_r3.py
    if chain == "ic":
        # round-3 intercom: no pitch downshift (+0.5 st), 280 Hz high-pass, steel box 10 % wet, light hiss, brightness guard
        recipe = dict(M3.RECIPES["ic"], engine=False)
    else:
        # round-3 radio: key-up / key-down squelch + click, band-pass, carrier hiss (RADIO_QUALITY preset)
        recipe = dict(M3.RECIPES["radio_" + RADIO_QUALITY], engine=False, ambient_db=None)
    return M3.render(x, sr, lang, recipe, seed=seed, panic=panic)


def build_bank(bank_id, picks, out_root, quality, generate, M3):
    chain, lang, label = BANKS[bank_id]
    outdir = os.path.join(out_root, bank_id)
    os.makedirs(outdir, exist_ok=True)
    for f in os.listdir(outdir):
        if f.endswith(".ogg") or f == "manifest.json":
            os.remove(os.path.join(outdir, f))
    callouts, clips, lufs = {}, {}, []
    for cid in CALLOUTS:
        line = picks["lines"][cid]
        for i, (engine, voice, take) in enumerate(picks[lang].get(cid, []), 1):
            path = ensure_take(engine, lang, take, generate)
            y = render_take(M3, path, lang, chain, line["stress"] == "panic")
            name = f"{cid}_{i:02d}.ogg"
            info = finish_clip(y, os.path.join(outdir, name), thr_db=-42.0 if chain == "ic" else -34.0, quality=quality)
            callouts.setdefault(cid, []).append(name)
            lufs.append(info["lufs"])
            clips[name] = dict(source=f"{ENGINES[engine][1]} / {voice} / {take}", text=line[lang],
                               note=f"{line['role']}'s line; chain {chain}; {info['lufs']} LUFS, {info['tp']} dBTP, {info['dur']} s")
    notes = (f"Generated by assets/source/audio/crew_voice_build.py from crew_voice_picks.json (provisional picks, not yet "
             f"listened to). Own work: synthetic voices ({', '.join(sorted({ENGINES[e][1] for c in picks[lang].values() for e, _, _ in c}))}, "
             f"Apache-2.0). Chain: " + ("round-3 intercom (no pitch shift, 280 Hz high-pass, steel box 10 % wet, light hiss), voice only, no engine bed."
                                      if chain == "ic" else "round-3 radio (key-up / key-down squelch and click, band-pass, carrier hiss), voice only, no engine bed.")
             + f" Trimmed, {PAD_MS:.0f} ms pad, {TARGET_LUFS} LUFS integrated per clip, peak <= -1 dBTP, Ogg Vorbis q{quality:g}.")
    write_bank(outdir, bank_id, lang, label, callouts, clips, notes)
    n = sum(len(v) for v in callouts.values())
    size = sum(os.path.getsize(os.path.join(outdir, f)) for f in os.listdir(outdir))
    print(f"{bank_id}: {n} clips, callouts with clips {len(callouts)}/16, median {np.median(lufs):.1f} LUFS, {size / 1024:.0f} KB", flush=True)


# ---------------------------------------------------------------------------------------------- default picks
ROLE_VOICE = {"commander": "cmdr", "gunner": "gunner", "driver": "driver", "loader": "gunner"}  # no loader voice: the young gunner voice


def make_default_picks(out_path, min_asr=88.0, floor_asr=80.0):
    """Provisional picks from the round-3 curation (selection.json: best take per engine / voice / line):
    1) Qwen3-TTS, the role's voice; 2) CosyVoice3 commander (when its ASR match is good); 3) Qwen3-TTS, another voice."""
    sel = json.load(open(f"{WORK}/selection.json"))
    lines = {l["id"]: l for l in json.load(open(f"{WORK}/lines.json"))}
    full = {"qwen": "qwen3-tts-1.7b-voicedesign", "cosy": "fun-cosyvoice3-0.5b"}
    picks = {"_comment": "Provisional (nobody has listened to round 3). Entry = [engine, voice, take]; take = <voice>__<line>__<style>__s<seed>, "
                         "the dry file under WORK/raw/<engine dir>/<lang>/. Order = NN in <callout>_NN.ogg; the first entry is the role's own voice. "
                         "Edit and rerun crew_voice_build.py.",
             "lines": {i: dict(de=l["de"], en=l["en"], role=l["role"], stress=l["stress"]) for i, l in lines.items()}}
    for lang in ("de", "en"):
        picks[lang] = {}
        for cid in CALLOUTS:
            role = ROLE_VOICE[lines[cid]["role"]]
            cand = {}
            for eng in ("qwen", "cosy"):
                for vo in ("cmdr", "gunner", "driver"):
                    r = sel.get(f"{full[eng]}|{lang}|{lang}_{vo}|{cid}")
                    if r and not r["bad"]:
                        cand[(eng, vo)] = (r["asr"], os.path.splitext(os.path.basename(r["file"]))[0])

            def ok(k, thr):
                return k in cand and cand[k][0] >= thr
            chosen = []
            for thr in (min_asr, floor_asr):
                order = [("qwen", role), ("cosy", "cmdr")] + [("qwen", v) for v in ("cmdr", "gunner", "driver") if v != role]
                for k in order:
                    if len(chosen) < 3 and k not in chosen and ok(k, thr):
                        chosen.append(k)
            picks[lang][cid] = [[e, f"{lang}_{v}", cand[(e, v)][1]] for e, v in chosen]
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(picks, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("wrote", out_path, {l: sum(len(v) for v in picks[l].values()) for l in ("de", "en")})


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--picks", default=os.path.join(HERE, "crew_voice_picks.json"))
    ap.add_argument("--banks", default=",".join(BANKS))
    ap.add_argument("--out", default=os.path.join(REPO, "assets", "audio", "voice"))
    ap.add_argument("--quality", type=float, default=OGG_QUALITY)
    ap.add_argument("--radio-quality", default=RADIO_QUALITY, choices=["clean", "noisy", "far"])
    ap.add_argument("--generate", action="store_true", help="generate dry takes that are missing in WORK/raw")
    ap.add_argument("--make-default-picks", action="store_true")
    a = ap.parse_args()
    if a.make_default_picks:
        make_default_picks(a.picks)
        return
    picks = json.load(open(a.picks, encoding="utf-8"))
    globals()["RADIO_QUALITY"] = a.radio_quality
    M3 = load_chain()
    for b in a.banks.split(","):
        build_bank(b, picks, a.out, a.quality, a.generate, M3)


if __name__ == "__main__":
    main()
