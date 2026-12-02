# perf-60fps results (2b.1, 2026-12-02)

Measured with `tools/perf_match.sh` (headless and `--desktop`), seed 1, before = main 6cbe4da (no perf work; same perf as a6bb1d4),
after = 16a9ab6. Quiet machine (no other Godot, load 0.6-1.9), `renice -12` on both arms. Desktop: real GPU (GTX 1080 Ti),
fullscreen 3440x1440, V-Sync on, 120 Hz. The after runs had the bot think stagger on (ADR 0046); it is off in the shipped data (it shifted outcomes), which costs a little in tick spikes (max ~16 -> ~28 ms headless) and nothing measurable in averages; the frame budget absorbs the spikes.
Raw logs: `/data/art/work/panzer_lanes/perf_final_results/` (outside git).

## Why David saw 15 fps

One saturated main thread (1 of 8 hardware threads, so "CPU not utilized"): per frame the sim (5.5 ms per tick headless, 6-10 ms in the
game), the fog mask re-casting every viewer's sight polygon 20 times a second (14-25 ms per update, ~33 % of all frame time), 6-10 ms
of HUD redraws, and catch-up: a slow frame made the next one run up to 5 sim ticks, which made it slower (late-match frames of
60-470 ms). Baseline desktop 5v5 (2560x1440): 99 / 33 / 28 / 17 fps at minutes 1 / 5 / 10 / 15, 1 % low down to 4.8. GPU 3-6 ms.

## Headless (ms per tick: bots + step)

| Case | before ticks/s | mean / p99 / max | after ticks/s | mean / p99 / max | instructions |
|---|---|---|---|---|---|
| A 3v3 match lanes_01, 15 min | 343 | 2.91 / 6.36 / 17.3 | 473 | 2.11 / 4.53 / 15.7 | -29 % |
| B skirmish 3v3 (short), 5 min | 598 | 1.67 / 3.40 / 6.8 | 858 | 1.17 / 2.85 / 6.1 | -33 % |
| C 5v5 match lanes_01, 15 min | 222 | 4.50 / 9.45 / 28.0 | 310 | 3.22 / 6.91 / 16.3 | -29 % |

## Desktop fps / 1 % low (3440x1440, V-Sync on)

| Case | min 1 | min 5 | min 10 | min 15 |
|---|---|---|---|---|
| A before | 100 / 39 | 76 / 32 | 52 / 20 | 51 / 22 |
| A after | 114 / 81 | 107 / 63 | 98 / 54 | 89 / 44 |
| B before | 105 / 51 | 113 / 69 (min 4) | | |
| B after | 117 / 91 | 117 / 92 (min 4) | | |
| C before | 91 / 34 | 55 / 22 | 52 / 22 | 64 / 27 |
| C after | 111 / 69 | 97 / 52 | 88 / 46 | 88 / 45 |

V-Sync off, C after: min 10 88 / 48, min 15 88 / 46 (no headroom from V-Sync). Target (>= 60, 1 % low >= 50): B holds throughout;
A to minute 10; C to minute 5. Late-match 1 % low misses are B208.

## Worst minute after (C, minute 15, ms per frame; 11.4 ms mean)

GPU ~8.5 (render time, overlaps CPU) | sim 2.4 (bots 0.87, step 0.91, sight 0.33, unit views 0.27) | render prep 1.5 (smoke / units
0.74) | HUD / other nodes 3.8 (hud.gd 1.9, match_hud 1.2, info plates 0.6) | submit 2.95. p99 frame ~22 ms, 0.3-0.4 % of frames > 25 ms.
