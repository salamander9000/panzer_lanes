#!/usr/bin/env python3
"""Synthesize the destructible-scenery sounds (trees, fences, walls, houses, barns).

Original synthesis only (NumPy, fixed seeds): noise bursts, damped resonators, stick-slip creaks, sweeps and
Poisson clatter clouds. No recordings, no third-party input, no models. Writes mono 16-bit 48 kHz WAVs to
assets/audio/scenery/<cue>_<n>.wav (3 variants per cue) and prints duration / peak / RMS.
See assets/audio/README.md ("Scenery destruction").

    python3 assets/source/audio/build_scenery.py [--out DIR]
"""

import argparse
from pathlib import Path
import wave

import numpy as np

RATE = 48_000
REPO = Path(__file__).resolve().parents[3]
OUT = REPO / "assets" / "audio" / "scenery"
TAU = 2 * np.pi


# ----------------------------------------------------------------------------- building blocks

def N(seconds):
    return int(round(seconds * RATE))


def tvec(n):
    return np.arange(n) / RATE


def filt(x, lo=None, hi=None):
    """Zero-phase FFT band filter with soft (raised-cosine, octave-wide) edges."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    g = np.ones_like(f)
    if lo:
        g *= np.clip((np.log2(np.maximum(f, 1e-3) / lo) + .5), 0, 1)
    if hi:
        g *= np.clip((np.log2(hi / np.maximum(f, 1e-3)) + .5), 0, 1)
    g = .5 - .5 * np.cos(np.pi * g)
    return np.fft.irfft(spec * g, len(x))


def noise(rng, n, lo=None, hi=None):
    return filt(rng.standard_normal(n), lo, hi)


def expenv(n, tau, delay=0.0):
    t = tvec(n) - delay
    return np.where(t >= 0, np.exp(-np.maximum(t, 0) / tau), 0.0)


def shape(n, points):
    """Piecewise-linear envelope through (time_s, level) points."""
    ts, vs = zip(*points)
    return np.interp(tvec(n), ts, vs)


def add(buf, sig, t):
    i = N(t)
    if i >= len(buf):
        return
    sig = sig[:len(buf) - i]
    buf[i:i + len(sig)] += sig


def ping(buf, t, f, tau, amp, rng=None, glide=0.0):
    """Damped resonator; a little phase randomness; optional downward pitch glide (fraction)."""
    n = N(min(tau * 7, 0.6))
    tt = tvec(n)
    ph = rng.uniform(0, TAU) if rng is not None else 0.0
    inst = f * (1 - glide * (1 - np.exp(-tt / (tau * 2))))
    add(buf, amp * np.exp(-tt / tau) * np.sin(ph + TAU * np.cumsum(inst) / RATE), t)


def burst(buf, rng, t, dur, amp, lo=None, hi=None, tau=None):
    n = N(dur)
    sig = noise(rng, n, lo, hi)
    sig = sig / (np.max(np.abs(sig)) + 1e-9) * amp
    sig *= np.exp(-tvec(n) / (tau or dur / 3))
    add(buf, sig, t)


def thud(buf, t, f0, f1, tau, amp, sweep_tau=0.04):
    n = N(tau * 6)
    tt = tvec(n)
    f = f1 + (f0 - f1) * np.exp(-tt / sweep_tau)
    add(buf, .42 * amp * np.exp(-tt / tau) * np.sin(TAU * np.cumsum(f) / RATE), t)


def poisson(rng, rate_fn, t0, t1):
    """Event times of an inhomogeneous Poisson process (thinning)."""
    peak = max(rate_fn(t) for t in np.linspace(t0, t1, 200))
    times, t = [], t0
    while True:
        t += rng.exponential(1 / peak)
        if t >= t1:
            break
        if rng.uniform() < rate_fn(t) / peak:
            times.append(t)
    return times


def creak(rng, n, f_start, f_end, dur, amp=1.0, rough=.35, delay=0.0):
    """Stick-slip wood creak: jittered pulse train through a formant, pitch drifting down/up."""
    out = np.zeros(n)
    m = N(dur)
    f_pulse = np.interp(tvec(m), [0, dur], [f_start, f_end]) * (1 + rough * .3 * noise(rng, m, None, 25))
    phase = np.cumsum(f_pulse) / RATE
    pulses = np.diff(np.floor(phase), prepend=0) > 0
    sig = np.zeros(m)
    sig[pulses] = 1.0
    sig = filt(sig + .05 * rng.standard_normal(m), 450, 1700)  # formant
    sig *= (1 - rough * .5) + rough * .5 * np.sign(noise(rng, m, None, 40))  # stick / slip modulation
    sig *= np.sin(np.pi * np.linspace(0, 1, m)) ** .7
    sig = sig / (np.max(np.abs(sig)) + 1e-9) * amp
    add(out, sig, delay)
    return out


def swish(rng, n, t0, t1, amp, lo=1800, hi=7500, peak_at=.6, mod=14):
    """Leaf / brush rustle: band noise with a swelling envelope and fast random amplitude modulation."""
    m = N(t1 - t0)
    out = np.zeros(n)
    env = np.sin(np.pi * np.linspace(0, 1, m) ** (np.log(.5) / np.log(peak_at))) ** 1.5
    am = np.abs(noise(rng, m, 2, mod))
    am = am / (am.max() + 1e-9)
    sig = noise(rng, m, lo, hi) * env * (.35 + .65 * am)
    add(out, sig / (np.max(np.abs(sig)) + 1e-9) * amp, t0)
    return out


def clatter(rng, n, times, f_range, tau_range, amp_range, tick=.5, low_share=0.0):
    """Cloud of small hard hits: each a short resonator plus a noise tick."""
    out = np.zeros(n)
    for t in times:
        f = np.exp(rng.uniform(np.log(f_range[0]), np.log(f_range[1])))
        tau = rng.uniform(*tau_range)
        a = rng.uniform(*amp_range)
        ping(out, t, f, tau, a, rng)
        ping(out, t, f * rng.uniform(1.9, 2.7), tau * .5, a * .4, rng)
        if tick:
            burst(out, rng, t, .004, a * tick, 1500, 9000)
        if low_share and rng.uniform() < low_share:
            ping(out, t, rng.uniform(80, 170), .05, a * 1.2, rng)
    return out


def rumble(rng, n, t0, t1, amp, hi=140, peak_at=.25):
    m = N(t1 - t0)
    out = np.zeros(n)
    x = np.linspace(0, 1, m)
    env = np.where(x < peak_at, (x / peak_at) ** 1.5, np.exp(-(x - peak_at) / (1 - peak_at) * 3.2))
    sig = noise(rng, m, 22, hi) * env * (.7 + .3 * np.abs(noise(rng, m, .5, 9)) / 0.4)
    add(out, sig / (np.max(np.abs(sig)) + 1e-9) * amp * .5, t0)
    return out


# ----------------------------------------------------------------------------- cues

def tree_crack(rng):
    """Hull rams a tree: one hard wood snap, a tearing crackle, a creak settling. Close, dry, ~0.65 s."""
    n = N(.68)
    b = np.zeros(n)
    f0 = rng.uniform(560, 760)
    burst(b, rng, 0, .012, 1.0, 1200, 9000, .003)                       # snap transient
    for k, r in enumerate([1, 1.62, 2.31, 3.4]):                        # wood: inharmonic ringing
        ping(b, 0, f0 * r * rng.uniform(.96, 1.04), .035 / (1 + k * .5), .9 / (1 + k * .6), rng)
    thud(b, 0, 150, 70, .09, .9)                                        # trunk body
    burst(b, rng, .01, .06, .5, 200, 1200, .02)
    for t in poisson(rng, lambda t: 90 * np.exp(-t / .12), 0, .34):    # fibres tearing
        t += .035
        ping(b, t, rng.uniform(900, 2600), rng.uniform(.004, .012), rng.uniform(.15, .4), rng)
    b += creak(rng, n, rng.uniform(55, 70), rng.uniform(30, 40), .5, .55, .45, delay=.05) * expenv(n, .3, 0)
    b += swish(rng, n, .02, .5, .12, 2500, 7000, .3)
    return b


def tree_fall(rng):
    """Trunk breaks, creaks over, falls through the crown, lands. Landing at ~0.95 s, ~1.7 s total."""
    n = N(1.75)
    b = np.zeros(n)
    # break: one crack and a long ripping creak
    burst(b, rng, 0, .012, .8, 1000, 8000, .003)
    ping(b, 0, rng.uniform(600, 760), .04, .7, rng)
    ping(b, 0, rng.uniform(1300, 1800), .02, .4, rng)
    b += creak(rng, n, 48, 26, .75, .65, .5, delay=.04)
    for t in (.28, .42, .53, .66):                                      # fibres snapping as it tips
        burst(b, rng, t + rng.uniform(-.02, .02), .01, rng.uniform(.3, .55), 1000, 7000, .003)
        ping(b, t, rng.uniform(700, 1500), .02, rng.uniform(.25, .45), rng)
    # crown through the neighbouring branches
    b += swish(rng, n, .2, 1.05, .75, 1500, 7500, .78, mod=18)
    for t in poisson(rng, lambda t: 40 + 70 * t, .35, .95):             # twigs snapping, getting denser
        burst(b, rng, t, .005, rng.uniform(.1, .3), 2000, 9000, .0015)
    # landing
    land = .95
    thud(b, land, 95, 34, .22, 1.7, .07)
    thud(b, land, 220, 90, .07, .8, .03)
    burst(b, rng, land, .25, .9, 60, 700, .07)
    burst(b, rng, land, .01, .5, 1500, 6000, .004)
    b += rumble(rng, n, land, land + .5, .55, 110, .1)
    b += swish(rng, n, land, land + .75, .6, 1600, 7000, .18, mod=20)    # leaf burst
    for t in poisson(rng, lambda t: 70 * np.exp(-t / .22), 0, .7):       # branches settling
        t += land + .03
        ping(b, t, rng.uniform(250, 900), rng.uniform(.01, .03), rng.uniform(.1, .3), rng)
        burst(b, rng, t, .006, rng.uniform(.06, .2), 1500, 7000, .002)
    return b


def tree_shell(rng):
    """Shell splinters a trunk: explosive crack, splinter spray, no creak. ~0.5 s, bright."""
    n = N(.52)
    b = np.zeros(n)
    burst(b, rng, 0, .02, 1.0, 600, 12000, .005)
    ping(b, 0, rng.uniform(1700, 2300), .012, .6, rng)
    ping(b, 0, rng.uniform(850, 1100), .03, .7, rng)
    thud(b, 0, 190, 60, .06, 1.0, .02)
    burst(b, rng, 0, .08, .55, 150, 1800, .03)
    times = poisson(rng, lambda t: 420 * np.exp(-t / .1) + 40, 0, .5)    # splinter spray
    for t in times:
        t += .008
        f = rng.uniform(1800, 6500)
        ping(b, t, f, rng.uniform(.0025, .007), rng.uniform(.08, .32), rng)
        if rng.uniform() < .5:
            burst(b, rng, t, .004, rng.uniform(.05, .18), 3000, 10000, .001)
    for t in (.06, .15):                                                 # a couple of larger chunks landing
        ping(b, t + rng.uniform(0, .03), rng.uniform(300, 650), .03, .3, rng)
    return b


def shrub(rng):
    """Shrub flattened: a few thin snaps, a brisk brushy rustle. ~0.4 s."""
    n = N(.42)
    b = np.zeros(n)
    for t in sorted(rng.uniform(0, .09, 3)):
        burst(b, rng, t, .006, rng.uniform(.5, .9), 1800, 8000, .002)
        ping(b, t, rng.uniform(1500, 2800), .01, rng.uniform(.25, .45), rng)
    thud(b, 0, 130, 70, .05, .35, .02)
    b += swish(rng, n, 0, .4, .8, 2500, 9500, .25, mod=26) * expenv(n, .22)
    for t in poisson(rng, lambda t: 80 * np.exp(-t / .12), 0, .3):
        burst(b, rng, t, .004, rng.uniform(.06, .18), 3000, 9000, .001)
    return b


def fence(rng):
    """Planks and posts break: hollow wood clacks, splinters, falling boards. ~0.6 s."""
    n = N(.6)
    b = np.zeros(n)
    times = np.cumsum([0] + list(rng.uniform(.025, .085, 4)))
    for k, t in enumerate(times):
        a = 1.0 - .13 * k
        f = rng.uniform(260, 520)
        burst(b, rng, t, .008, a * .8, 900, 6000, .002)
        for r in (1, 2.4, 3.9):
            ping(b, t, f * r * rng.uniform(.95, 1.05), .045 / r ** .5, a * .8 / r ** .6, rng)
        thud(b, t, 180, 90, .05, a * .5, .02)
    for t in poisson(rng, lambda t: 70 * np.exp(-t / .14), .02, .35):    # splinters
        ping(b, t, rng.uniform(1200, 4500), rng.uniform(.004, .01), rng.uniform(.08, .25), rng)
    # boards falling and clattering down
    land = list(times[-1] + np.array([.07, .13, .17, .24, .29, .38][:rng.integers(4, 7)]) + rng.uniform(0, .02, 1))
    for t in land:
        f = rng.uniform(220, 480)
        a = rng.uniform(.25, .5) * np.exp(-(t - times[-1]) / .25)
        ping(b, t, f, .05, a, rng)
        ping(b, t, f * 2.7, .02, a * .5, rng)
        burst(b, rng, t, .006, a * .5, 700, 5000, .002)
    return b


def wall_stone(rng):
    """Dry stone wall collapses: a settling thump, stones tumble down in clatter, grinding. ~1.3 s."""
    n = N(1.35)
    b = np.zeros(n)
    thud(b, 0, 110, 45, .14, 1.0, .05)
    burst(b, rng, 0, .18, .8, 80, 900, .05)
    burst(b, rng, 0, .01, .6, 800, 5000, .003)
    b += rumble(rng, n, 0, .9, .5, 160, .12)
    # grinding of stone on stone
    gm = N(.85)
    grind = noise(rng, gm, 140, 1100)
    grind *= (.25 + .75 * np.abs(noise(rng, gm, 3, 22)) / .6) * shape(gm, [(0, 0), (.08, 1), (.5, .5), (.85, 0)])
    add(b, grind / (np.max(np.abs(grind)) + 1e-9) * .5, .04)
    # tumbling stones: big events early, many small later
    big = [(.0, 1.0)] + [(t, rng.uniform(.5, .9)) for t in sorted(rng.uniform(.05, .45, 4))]
    for t, a in big:
        f = rng.uniform(260, 700)
        ping(b, t, f, rng.uniform(.03, .06), a * .8, rng)
        ping(b, t, f * 2.9, .02, a * .35, rng)
        thud(b, t, rng.uniform(100, 150), 60, .05, a * .6, .02)
    b += clatter(rng, n, poisson(rng, lambda t: 55 * np.exp(-t / .38) + 6, .04, 1.1),
                 (500, 3500), (.008, .035), (.1, .4), tick=.5, low_share=.15)
    return b


def wall_brick(rng):
    """Brick wall collapses: heavier slab thumps, sharper clinking clatter, dust. ~1.25 s."""
    n = N(1.3)
    b = np.zeros(n)
    thud(b, 0, 130, 38, .2, 1.3, .06)
    burst(b, rng, 0, .22, .9, 70, 1000, .06)
    burst(b, rng, 0, .012, .7, 1000, 7000, .003)
    b += rumble(rng, n, 0, .8, .65, 130, .1)
    # slabs of wall hitting the ground
    for t, a in [(.11, .7), (.2, .9), (.32, .6), (.47, .45), (.66, .3)]:
        t += rng.uniform(-.02, .02)
        thud(b, t, rng.uniform(120, 180), 55, .07, a, .025)
        burst(b, rng, t, .06, a * .4, 200, 2500, .02)
    # clinking bricks: higher, faster, more ringing than stone
    b += clatter(rng, n, poisson(rng, lambda t: 110 * np.exp(-t / .3) + 10, .03, 1.15),
                 (900, 4800), (.006, .02), (.1, .45), tick=.7, low_share=.12)
    # dust
    b += swish(rng, n, .05, 1.2, .16, 1500, 5500, .2, mod=8)
    return b


def house_collapse(rng):
    """Masonry house: timber snaps, roof cave-in boom, brick clatter, tile slide, dust. ~2.6 s."""
    n = N(2.7)
    b = np.zeros(n)
    # 0-0.3: structure gives way
    b += creak(rng, n, 50, 28, .3, .5, .5, delay=0)
    for t in (.02, .09, .17, .24):
        burst(b, rng, t, .012, rng.uniform(.5, .9), 800, 7000, .003)
        ping(b, t, rng.uniform(500, 900), .035, rng.uniform(.35, .6), rng)
    # cave-in
    c = .26
    thud(b, c, 90, 28, .45, 2.0, .12)
    thud(b, c + .05, 160, 55, .16, 1.0, .05)
    burst(b, rng, c, .5, .9, 60, 900, .14)
    b += rumble(rng, n, c, c + 1.9, 1.1, 150, .1)
    thud(b, c + .55, 80, 30, .3, 1.1, .1)                                  # upper storey lands
    burst(b, rng, c + .55, .3, .5, 60, 700, .09)
    thud(b, c + 1.05, 70, 30, .25, .7, .1)                                 # last wall
    # timber folding
    for t in poisson(rng, lambda t: 14 * np.exp(-t / .5), .1, 1.2):
        ping(b, t, rng.uniform(200, 600), rng.uniform(.03, .07), rng.uniform(.2, .5), rng)
        burst(b, rng, t, .012, rng.uniform(.2, .5), 700, 6000, .003)
    # masonry clatter
    b += clatter(rng, n, poisson(rng, lambda t: 75 * np.exp(-(t - .3) / .6) + 8, .3, 2.5),
                 (400, 3800), (.008, .04), (.08, .4), tick=.5, low_share=.2)
    # roof tiles sliding off: many small bright ceramic tinks, rate peaks mid-collapse
    tiles = poisson(rng, lambda t: 160 * np.exp(-((t - 1.0) / .6) ** 2) + 5, .4, 2.5)
    b += clatter(rng, n, tiles, (2200, 6200), (.003, .01), (.04, .16), tick=.3)
    sl = swish(rng, n, .5, 2.2, .22, 3500, 9500, .35, mod=30)
    b += sl
    # dust and settling debris
    b += swish(rng, n, .3, 2.6, .2, 900, 3800, .2, mod=6)
    b += clatter(rng, n, poisson(rng, lambda t: 22 * np.exp(-(t - 1.7) / .5), 1.6, 2.65),
                 (700, 3500), (.006, .02), (.05, .2), tick=.4)
    return b


def barn_collapse(rng):
    """Timber barn: beams groan, snap, the frame folds and the boards crash. ~2.2 s."""
    n = N(2.3)
    b = np.zeros(n)
    # groaning beams (long, low, dropping)
    b += creak(rng, n, 36, 20, 1.0, .9, .5, delay=0) * shape(n, [(0, 0), (.25, 1), (1.0, .7), (1.1, 0)])
    b += creak(rng, n, 72, 40, .7, .6, .55, delay=.25) * shape(n, [(0, 0), (.4, 1), (1.0, .6), (1.1, 0)])
    for t, a in [(.45, .5), (.7, .7), (.95, .9)]:                          # snaps
        t += rng.uniform(-.02, .02)
        burst(b, rng, t, .012, a, 700, 6000, .003)
        ping(b, t, rng.uniform(260, 460), .06, a * .8, rng)
        ping(b, t, rng.uniform(700, 1100), .03, a * .6, rng)
    # the fold + crash
    c = 1.0
    thud(b, c, 75, 30, .4, 2.0, .1)
    burst(b, rng, c, .45, .8, 50, 700, .13)
    b += rumble(rng, n, c, c + 1.2, .8, 120, .12)
    for t in poisson(rng, lambda t: 30 * np.exp(-t / .45) + 3, c, c + 1.3):  # boards: hollow plank clacks
        f = rng.uniform(160, 450)
        a = rng.uniform(.25, .75)
        ping(b, t, f, rng.uniform(.04, .08), a, rng)
        ping(b, t, f * 2.6, .025, a * .45, rng)
        burst(b, rng, t, .01, a * .4, 600, 5000, .003)
    for t in (c + .12, c + .28, c + .44):
        thud(b, t, rng.uniform(90, 140), 45, .1, .8, .03)
    for t in poisson(rng, lambda t: 80 * np.exp(-t / .3), c, c + 1.2):       # splinters
        ping(b, t, rng.uniform(1200, 4500), rng.uniform(.004, .01), rng.uniform(.05, .18), rng)
    b += swish(rng, n, c, c + 1.2, .2, 800, 3800, .15, mod=7)                # dust
    return b


def ram_thud(rng):
    """Hull strikes something solid: low body thump with a dull steel knock and a masonry crunch. ~0.4 s."""
    n = N(.42)
    b = np.zeros(n)
    thud(b, 0, 170, 52, .1, 1.6, .035)
    burst(b, rng, 0, .006, .6, 600, 4000, .002)
    f = rng.uniform(310, 420)
    for r, a in [(1, .6), (1.53, .4), (2.4, .3), (3.7, .15)]:                # steel hull knock, quickly damped
        ping(b, 0, f * r * rng.uniform(.97, 1.03), .045, a, rng)
    burst(b, rng, .004, .09, .6, 250, 2200, .028)                             # masonry crunch
    for t in poisson(rng, lambda t: 60 * np.exp(-t / .08), .03, .22):
        ping(b, t, rng.uniform(500, 2200), rng.uniform(.006, .015), rng.uniform(.08, .25), rng)
    return b


def debris(rng):
    """Small debris pattering down: sparse, quiet, fading. ~0.8 s."""
    n = N(.85)
    b = np.zeros(n)
    t0 = poisson(rng, lambda t: 55 * np.exp(-t / .3) + 4, 0, .8)
    b += clatter(rng, n, t0, (700, 4500), (.005, .02), (.08, .5), tick=.6, low_share=.1)
    for t in t0[:3]:                                                         # a few heavier chunks near the start
        thud(b, t, rng.uniform(110, 160), 60, .04, .4, .02)
    return b


# ----------------------------------------------------------------------------- finishing

CUES = {  # name: (function, peak dBFS, rng seed base)
    "scenery_tree_crack": (tree_crack, -5.0, 11),
    "scenery_tree_fall": (tree_fall, -3.0, 12),
    "scenery_tree_shell": (tree_shell, -5.0, 13),
    "scenery_shrub": (shrub, -9.0, 14),
    "scenery_fence": (fence, -6.0, 15),
    "scenery_wall_stone": (wall_stone, -4.0, 16),
    "scenery_wall_brick": (wall_brick, -3.0, 17),
    "scenery_house_collapse": (house_collapse, -3.0, 18),
    "scenery_barn_collapse": (barn_collapse, -3.0, 19),
    "scenery_ram_thud": (ram_thud, -5.0, 20),
    "scenery_debris": (debris, -14.0, 21),
}
VARIANTS = 3


def finish(x, peak_db):
    x = x - np.mean(x)
    x = filt(x, 38, 16000)
    x = np.tanh(1.25 * x / np.max(np.abs(x))) / np.tanh(1.25)       # soft-clip the peaks, tighter crest
    keep = np.nonzero(np.abs(x) > 10 ** (-60 / 20) * np.max(np.abs(x)))[0]
    x = x[:keep[-1] + 1]
    f = min(N(.05), len(x) // 4)                                       # fade the tail
    x[-f:] *= np.cos(np.linspace(0, np.pi / 2, f)) ** 2
    x[:N(.001)] *= np.linspace(0, 1, N(.001))
    return x / np.max(np.abs(x)) * 10 ** (peak_db / 20)


def write(path, x):
    pcm = np.round(np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=OUT)
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    print("file\tdur_s\tpeak_db\trms_db")
    for name, (fn, peak_db, seed) in CUES.items():
        for v in range(1, VARIANTS + 1):
            x = finish(fn(np.random.default_rng(seed * 100 + v)), peak_db)
            write(args.out / f"{name}_{v}.wav", x)
            r = np.sqrt(np.mean(x ** 2))
            print(f"{name}_{v}.wav\t{len(x) / RATE:.2f}\t{20 * np.log10(np.max(np.abs(x))):.1f}\t{20 * np.log10(r):.1f}")


if __name__ == "__main__":
    main()
