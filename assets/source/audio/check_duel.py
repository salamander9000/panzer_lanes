#!/usr/bin/env python3
"""Audit the duel bank, or set its Godot import choices after the first import."""

import argparse
import json
from pathlib import Path
import subprocess

import numpy as np

from build_duel import RATE, REPO, decode, frames, rms

FAMILIES = {
    "gun/fire_75": 3, "gun/fire_88": 3, "gun/reload_done": 2,
    "impact/pen": 3, "impact/partial": 3, "impact/chip": 3,
    "impact/ricochet": 3, "impact/ground": 3, "impact/wall": 3,
    "explosion/tank_destroyed": 2, "engine/idle_loop": 1, "engine/drive_loop": 1,
}


def files():
    for family, count in FAMILIES.items():
        loop = family.startswith("engine/")
        for take in range(1, count + 1):
            stem = family + (f"_{take:02d}" if take > 1 else "")
            yield stem + (".ogg" if loop else ".wav"), loop


def check_import(path, loop, fix):
    sidecar = path.with_suffix(path.suffix + ".import")
    choices = {"loop": "true", "loop_offset": "0"} if loop else {
        "edit/loop_mode": "0", "edit/trim": "false", "edit/normalize": "false",
        "compress/mode": "0",
    }
    old = sidecar.read_text()
    lines = old.splitlines()
    for key, value in choices.items():
        index, = (i for i, line in enumerate(lines) if line.startswith(key + "="))
        want = f"{key}={value}"
        if not fix and lines[index] != want:
            raise ValueError(f"{sidecar}: expected {want}, got {lines[index]}")
        lines[index] = want
    if fix and (new := "\n".join(lines) + "\n") != old:
        sidecar.write_text(new)


def db(amplitude):
    return 20 * np.log10(max(amplitude, 1e-12))


def measure(path, loop):
    stream, = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_entries",
        "stream=codec_name,channels,sample_rate,duration", "-of", "json", path,
    ]))["streams"]
    codec = "vorbis" if loop else "pcm_s16le"
    assert (stream["channels"], int(stream["sample_rate"]), stream["codec_name"]) == (1, RATE, codec)
    x = decode(path)
    seconds = len(x) / RATE
    assert abs(seconds - float(stream["duration"])) < .001, (path, "decode length")
    maximum = db(np.max(np.abs(x)))
    average = db(rms(x))
    assert -16 < maximum < -2 and average > -45, (path, maximum, average)

    frequency = np.fft.rfftfreq(len(x), 1 / RATE)
    energy = abs(np.fft.rfft(x)) ** 2
    total = energy.sum()
    centroid = (frequency * energy).sum() / total
    low = 100 * energy[frequency < 200].sum() / total
    bright = 100 * energy[frequency > 2000].sum() / total
    dominant = frequency[np.argmax(energy)]

    seam = ("-", "-", "-")
    if loop:
        # Compare decoded wrap to real adjacent changes and edge-window loudness.
        # Also expose a Vorbis boundary pad or near-zero fade, if present.
        front, end = x[:frames(.05)], x[-frames(.05):]
        neighborhood = np.concatenate((np.diff(front), np.diff(end)))
        jump = db(abs(x[0] - x[-1]))
        slope_p99 = db(np.quantile(abs(neighborhood), .99))
        level_gap = abs(db(rms(front)) - db(rms(end)))
        seam = (f"{jump:.1f}", f"{slope_p99:.1f}", f"{level_gap:.1f}")
        assert jump < slope_p99 + 1 and level_gap < 4, (path, seam)
        assert min(db(rms(front)), db(rms(end))) > average - 6, (path, "faded edge")
    else:
        assert not x[0] and not x[-1], (path, "non-zero one-shot edge")
    print("\t".join((
        path.parent.name + "/" + path.name, f"{seconds:.4f}", f"{maximum:.1f}", f"{average:.1f}",
        codec, "1", str(RATE), f"{centroid:.0f}", f"{low:.1f}", f"{bright:.1f}", f"{dominant:.1f}",
        *seam,
    )))
    return seconds, maximum, centroid, low, bright


def audit(root, fix):
    paths = list(files())
    expected = {name for name, _ in paths}
    assert {
        str(p.relative_to(root)) for p in root.rglob("*") if p.suffix in {".wav", ".ogg"}
    } == expected, "audio files differ from expected bank"
    total_bytes = sum((root / name).stat().st_size for name in expected)
    assert total_bytes < 15_000_000, total_bytes
    if not fix:
        print("file\tseconds\tpeak_dBFS\tRMS_dBFS\tcodec\tchannels\tHz\tcentroid_Hz\t"
              "energy_below_200Hz_pct\tenergy_above_2kHz_pct\tdominant_Hz\t"
              "wrap_delta_dBFS\tlocal_delta_P99_dBFS\tedge_RMS_gap_dB")
    metrics = {}
    for name, loop in paths:
        path = root / name
        check_import(path, loop, fix)
        if not fix:
            metrics[name] = measure(path, loop)
    if not fix:
        for suffix in (".wav", "_02.wav", "_03.wav"):
            _, _, fire75, low75, _ = metrics["gun/fire_75" + suffix]
            _, _, fire88, low88, _ = metrics["gun/fire_88" + suffix]
            assert fire88 < fire75 and low88 > low75, (suffix, "88 not bassier")
            pen, partial, chip, ric = (metrics["impact/" + kind + suffix]
                                      for kind in ("pen", "partial", "chip", "ricochet"))
            assert chip[0] < partial[0] < pen[0] and chip[1] < partial[1] < pen[1], suffix
            assert partial[2] < pen[2] and ric[4] > max(pen[4], partial[4], chip[4]), suffix
        print(f"# {len(paths)} files; {total_bytes} audio bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bank", type=Path, default=REPO / "assets/audio")
    parser.add_argument("--set-imports", action="store_true",
                        help="Set generated .import options, then re-run Godot --import")
    args = parser.parse_args()
    audit(args.bank, args.set_imports)
