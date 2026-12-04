"""Render the small-gun listen page (clips + 01_listen.html + README.md) from the game's cue data.

    python3 assets/source/audio/render_small_gun_listen.py /data/panzer_lanes/review/small_gun_sounds_2026-12-04

Mixes the way DuelAudio plays shots: every shot is its own voice (a new player, no voice cap, no cut-off) at the
cue's volume_db and pitch_scale (pitch resamples with linear interpolation, so it also changes the length), all
voices summed, then clipped at 0 dBFS like the master bus. Not simulated: 3D distance gain, panning, engine / impact
sounds. Levels are the game's (no normalising), so the 20 mm is quieter than the 75 on purpose.
"""

import json
import sys
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
RATE = 48000


def read_wav(res_path: str) -> np.ndarray:
    with wave.open(str(ROOT / res_path.removeprefix("res://")), "rb") as w:
        assert w.getframerate() == RATE and w.getnchannels() == 1
        return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0


def voice(x: np.ndarray, db: float, pitch: float) -> np.ndarray:
    n = int(len(x) / pitch)
    y = np.interp(np.arange(n) * pitch, np.arange(len(x)), x)
    return y * 10.0 ** (db / 20.0)


def mix(x: np.ndarray, db: float, pitch: float, interval_s: float, rounds: int, tail_s: float = 0.0) -> np.ndarray:
    v = voice(x, db, pitch)
    out = np.zeros(int(round(interval_s * RATE * (rounds - 1))) + len(v) + int(tail_s * RATE))
    for i in range(rounds):
        o = int(round(i * interval_s * RATE))
        out[o:o + len(v)] += v
    return out


def peak_db(x: np.ndarray) -> float:
    return 20.0 * np.log10(max(float(np.abs(x).max()), 1e-9))


def write_wav(path: Path, x: np.ndarray) -> None:
    pcm = np.round(np.clip(x, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        w.writeframes(pcm.tobytes())


def main() -> None:
    out_dir = Path(sys.argv[1])
    out_dir.mkdir(parents=True, exist_ok=True)
    cues = json.loads((ROOT / "data/view/audio.json").read_text())["cues"]

    def cue(name: str, take: int = 0) -> tuple[np.ndarray, float, float]:
        c = cues[name]
        return read_wav(c["files"][take]), float(c["volume_db"]), float(c.get("pitch", 1.0))

    clips = []   # (file, title, text, samples)
    x, db, p = cue("fire_20")
    clips.append(("01_fire_20_single.wav", "20 mm single shot (cue fire_20)", f"{db:+.0f} dB, pitch {p}", mix(x, db, p, 0.0, 1)))
    clips.append(("02_fire_20_clip_10_at_0.25s.wav", "20 mm, 10-round clip at 0.25 s (Luchs / Pz II rate)",
                  "10 overlapping voices, as the game plays it", mix(x, db, p, 0.25, 10, 0.3)))
    clips.append(("03_fire_20_twin_mg_12_at_0.13s.wav", "13 mm twin .50 burst, 12 rounds at 0.13 s (fire_20, the densest case)",
                  "12 overlapping voices", mix(x, db, p, 0.13, 12, 0.3)))
    x, db, p = cue("fire_37")
    clips.append(("04_fire_37_single.wav", "37 mm single shot (cue fire_37)", f"{db:+.0f} dB, pitch {p}", mix(x, db, p, 0.0, 1)))
    clips.append(("05_fire_37_clip_8_at_0.25s.wav", "37 mm FlaK 43, 8-round clip at 0.25 s (fire_37)",
                  "8 overlapping voices", mix(x, db, p, 0.25, 8, 0.3)))
    x, db, p = cue("fire_75")
    clips.append(("06_fire_75_single_today.wav", "fire_75 single shot (what every gun played before; 50-77 mm still does)",
                  f"{db:+.0f} dB, take 1 of 3", mix(x, db, p, 0.0, 1)))
    clips.append(("07_fire_75_old_clip_10_at_0.25s.wav", "fire_75 as the Luchs 10-round clip played BEFORE this change",
                  "10 overlapping fire_75 voices", mix(x, db, p, 0.25, 10, 0.3)))

    rows = []
    for fname, title, text, samples in clips:
        write_wav(out_dir / fname, samples)
        pk = peak_db(samples)
        note = "clips at the master bus" if pk > 0.0 else "no clipping"
        rows.append(
            f"<h3>{title}</h3><p>{text}; length {len(samples) / RATE:.2f} s; peak {pk:+.1f} dBFS ({note})</p>"
            f'<audio controls preload="none" src="{fname}"></audio>')
        print(f"{fname}: peak {pk:+.1f} dBFS, {len(samples) / RATE:.2f} s")

    html = ("<!doctype html><meta charset=utf-8><title>Small gun sounds 2026-12-04</title>"
            "<body style='font-family:sans-serif;max-width:50em;margin:2em auto'>"
            "<h1>Small gun sounds (feedback-1204)</h1>"
            "<p>OGsoundFX Autocannon Shot 1 (CC BY 4.0) for 12.7-40 mm; levels as the game plays them (not normalised). "
            "Not heard by an agent. No 3D distance, panning, engine or impact sounds in these clips.</p>"
            + "".join(rows) + "</body>")
    (out_dir / "01_listen.html").write_text(html)


if __name__ == "__main__":
    main()
