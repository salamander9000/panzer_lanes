#!/usr/bin/env python3
"""Build the Phase 1 duel audio bank from credited inputs; see assets/audio/README.md."""

import argparse
from functools import lru_cache
from pathlib import Path
import subprocess

import numpy as np

RATE = 48_000
REPO = Path(__file__).resolve().parents[3]


def ffmpeg(*args, data=None):
    return subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-nostdin", *map(str, args)],
        input=data, stdout=subprocess.PIPE, check=True,
    ).stdout


PCM = ("-f", "f32le", "-ar", RATE, "-ac", 1)


@lru_cache(maxsize=None)
def decode(path):
    return np.frombuffer(ffmpeg("-i", path, *PCM, "pipe:1"), dtype="<f4")


def frames(seconds):
    return round(seconds * RATE)


def crop(signal, start, length):
    return signal[frames(start):frames(start + length)]


def gain(db):
    return 10 ** (db / 20)


def peak(signal, db=0):
    return signal * (gain(db) / np.max(np.abs(signal)))


def rms(signal):
    return np.sqrt(np.mean(signal ** 2))


def match_impact(signal, peak_db, rms_db, tail):
    """Shape dirt/stone crest factors so takes don't jump in level."""
    normal = peak(signal)
    lo, hi = -1.0, 12.0
    for _ in range(18):
        drive = (lo + hi) / 2
        if drive <= 0:
            shaped = np.sign(normal) * np.abs(normal) ** (1 - drive)
        else:
            shaped = np.tanh(drive * normal)
        finished = peak(edges(shaped, .002, tail), peak_db)
        if rms(finished) > gain(rms_db):
            hi = drive
        else:
            lo = drive
    return shaped


def shape(signal, hi, lo, speed=1, eq=""):
    filters = (
        f"asetrate={round(RATE * speed)},aresample={RATE},"
        f"highpass=f={hi},lowpass=f={lo}{eq}"
    )
    return np.frombuffer(ffmpeg(
        *PCM, "-i", "pipe:0", "-af", filters, *PCM, "pipe:1",
        data=signal.astype("<f4").tobytes(),
    ), dtype="<f4")


def edges(signal, front, tail):
    signal = signal.copy()
    for end, seconds in ((False, front), (True, tail)):
        ramp = np.sin(np.linspace(0, np.pi / 2, frames(seconds))) ** 2
        if end:
            signal[-len(ramp):] *= ramp[::-1]
        else:
            signal[:len(ramp)] *= ramp
    return signal


def mix(*layers):
    """Align (offset seconds, signal) pairs with zero padding."""
    offsets = [(frames(when), signal) for when, signal in layers]
    out = np.zeros(max(start + len(signal) for start, signal in offsets))
    for start, signal in offsets:
        out[start:start + len(signal)] += signal
    return out


def rubble(seed, length, hi, lo, decay):
    """Band-limited, reproducible noise for low pressure or debris."""
    rng = np.random.Generator(np.random.PCG64(seed))
    t = np.arange(frames(length)) / RATE
    noise = shape(rng.standard_normal(len(t)), hi, lo)
    envelope = (1 - np.exp(-t / .013)) * np.exp(-t / decay)
    return edges(noise * envelope, .003, min(.2, length * .25))


def ring(length, frequency, sweep, decay, phase=0):
    """Damped mode with an exponential bend from frequency to frequency+sweep."""
    t = np.arange(frames(length)) / RATE
    tau = length * .25
    cycles = (frequency + sweep) * t - sweep * tau * (1 - np.exp(-t / tau))
    return edges(np.sin(2 * np.pi * cycles + phase) * np.exp(-t / decay), .001, .028)


def close_loop(signal, target_length, overlap=.46):
    """Align similar engine pulses before folding the end over the start."""
    n, cross, radius = map(frames, (target_length, overlap, .06))
    # Search only a representative 160 ms window; 4 samples per step is enough for
    # the fundamental. Normalize candidate energy so a louder window doesn't win.
    head = signal[::4][:frames(.16) // 4].astype(np.float64)
    candidates = range(n - radius, n + radius + 1, 4)

    def likeness(k):
        other = signal[k:k + len(head) * 4:4]
        return np.dot(head, other) / np.linalg.norm(other)

    n = max(candidates, key=likeness)
    fade = np.sin(np.linspace(0, np.pi / 2, cross)) ** 2
    blended = signal[n:n + cross] * (1 - fade) + signal[:cross] * fade
    return np.concatenate((blended, signal[cross:n]))


def build(cache, hotf, out):
    def preview(sound_id):
        return decode(cache / str(sound_id) / "preview-hq.mp3")

    def sister(name, take):
        return decode(hotf / f"{name}_{take:02d}.wav")

    def shot(name, take, signal, db, tail, average=None):
        path = out / (name + ("" if take == 1 else f"_{take:02d}") + ".wav")
        path.parent.mkdir(parents=True, exist_ok=True)
        if average is not None:
            signal = match_impact(signal, db, average, tail)
        final = peak(edges(signal, .002, tail), db)
        ffmpeg("-y", *PCM, "-i", "pipe:0", "-c:a", "pcm_s16le", path,
               data=final.astype("<f4").tobytes())

    def loop(name, signal, db):
        path = out / (name + ".ogg")
        path.parent.mkdir(parents=True, exist_ok=True)
        final = signal * min(gain(db) / rms(signal), gain(-6) / np.max(np.abs(signal)))
        ffmpeg("-y", *PCM, "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", 6,
               "-fflags", "+bitexact", path,
               data=final.astype("<f4").tobytes())

    cannon = preview(332935)
    # Separate field-gun reports, not three pitch shifts of the same shot.
    for i, (start, bass) in enumerate(zip((12.380, 19.173, 27.032), (83, 87, 80)), 1):
        base = crop(cannon, start, 1.90)
        report = shape(base, 55, 8800, eq=",equalizer=f=230:t=o:w=1.5:g=2")
        shot("gun/fire_75", i, report, -3, .23)
        # Same source weapon as the 75 proxy, but a slower and bassier arcade cue.
        report = peak(shape(base, 32, 5800, .84, ",equalizer=f=125:t=o:w=1.8:g=4"))
        pressure = peak(rubble(88 + i, 1.36, 34, 185, .28), -11)
        recoil = peak(ring(.65, bass, -27, .12), -17)
        shot("gun/fire_88", i, mix((0, report), (.015, pressure), (.026, recoil)), -3, .32)

    metal = preview(569555)
    hard = (23.507, 26.874, 30.692)
    soft = (3.150, 8.592, 13.822)
    for i, (hard_start, soft_start) in enumerate(zip(hard, soft), 1):
        stone = sister("impact_stone", i)
        dirt = sister("impact_dirt", i)
        shot("impact/ground", i, shape(crop(dirt, .019, .291), 92, 2450), -10, .052, -32)
        shot("impact/wall", i, shape(crop(stone, .009, .371), 122, 8700, .96), -8.5, .073, -30)

        body = peak(shape(crop(metal, hard_start, .43), 95, 6600, .91))
        break_up = peak(shape(stone, 250, 5300, .84), -11)
        thump = peak(ring(.28, 106 + 4 * i, -33, .064), -11)
        shot("impact/pen", i, mix((0, body), (.014, break_up), (.006, thump)), -5, .10)
        damped = peak(shape(crop(metal, hard_start, .24), 135, 1070, 1.04,
                            ",lowpass=f=1230"))
        shot("impact/partial", i, damped, -8, .10)
        tap = shape(crop(metal, soft_start, .105), 440, 5200, 1.13)
        shot("impact/chip", i, tap, -12, .044)

        # A bright bent mode over a short real strike, deliberately not a second pen cue.
        tick = peak(edges(shape(crop(metal, soft_start, .040), 950, 8200, 1.22),
                          .002, .012), -4)
        ping = (ring(.37, 2540 + i * 135, -910, .078)
                + .36 * ring(.37, 4620 + i * 83, -1660, .048, .9))
        shot("impact/ricochet", i, mix((0, tick), (.010, peak(ping))), -8, .08)

    for i, (first, last, delay) in enumerate(((33.730, 35.905, .076),
                                             (38.180, 13.822, .093)), 1):
        latch = edges(shape(crop(metal, first, .11), 470, 7200, 1.18), .001, .045)
        stop = shape(crop(metal, last, .19), 230, 4900, 1.01)
        shot("gun/reload_done", i, mix((0, peak(latch, -4)), (delay, peak(stop))), -11, .062)

    for i, speed in enumerate((.74, .69), 1):
        blast = peak(shape(sister("grenade", i), 30, 5800, speed,
                           ",equalizer=f=83:t=o:w=2:g=5"))
        pressure = peak(ring(.94, 65 - 2 * i, -29, .22), -7)
        aftershock = peak(rubble(170 + i, 2.55, 29, 270, .58), -7)
        debris = peak(shape(sister("impact_stone", i + 1), 170, 5600, .71), -13)
        shot("explosion/tank_destroyed", i,
             mix((0, blast), (.018, pressure), (.10, aftershock), (.36 + .14 * i, debris)),
             -3, .33)

    tractor = preview(637884)
    idle = shape(crop(tractor, 1.1, 12.2), 37, 2500)
    drive = shape(crop(tractor, 12.5, 13.2), 43, 4500, 1.31,
                  ",equalizer=f=220:t=o:w=1.5:g=2")
    loop("engine/idle_loop", close_loop(idle, 10), -23)
    loop("engine/drive_loop", close_loop(drive, 9), -20)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--freesound-cache", type=Path, required=True,
                        help="Freesound cache directory with <id>/preview-hq.mp3")
    parser.add_argument("--hotf-rt", type=Path, required=True,
                        help="Sister project's credited assets/audio/rt directory")
    parser.add_argument("--output", type=Path, default=REPO / "assets/audio")
    args = parser.parse_args()
    build(args.freesound_cache, args.hotf_rt, args.output)
