# First duel batch (roadmap 1.7)
- Date: 2026-11-29
- Made by: balancer + orchestrator for duel-bot
- What: first AI-vs-AI duel batches (bot level normal unless noted) against the [balance targets](../../specs/ai_and_balance.md#balance-targets-first)
- Source / licence: own work
- Status: for the architect (balance proposals below are not applied)

Data and code as committed with roadmap 1.6-1.7 (bot tuning: flank trigger 0.45 / 0.5, cover reload 3.0 / 2.5 s).
`--swap on` (seats alternate) unless noted. Reproduce with `tools/batch.sh duel ...` and the seeds below
(deterministic).

## Results (final tuning)

| Batch (seed) | n | Win % | TTK median (p25-p75) | Draws | Target |
|---|---|---|---|---|---|
| pz4h vs m4_75 headon (1) | 200 | pz4h 52.5 / m4 47.5; seat 0 59.5 | 26.6 s (25.3-29.8) | 0 | 40-60 %, 15-40 s: **met** |
| pz4h vs m4_75 flank (1001) | 200 | pz4h 57.5 / m4 42.5; seat 0 39.5 | 24.5 s (21.0-26.3) | 0 | met for tanks; seat 1 favoured |
| m4 mirror hard vs normal (2001) | 100 | hard 77 | 34.8 s | 0 | ladder holds |
| m4 mirror normal vs easy (3001) | 100 | normal 96 | 33.8 s | 0 | ladder holds |
| m4 mirror normal, `--swap off` (6001) | 100 | seat 0 56 | 40.8 s (37.2-43.5) | 0 | 45-55 %: just outside |
| m4_75 vs tiger1 headon (4001) | 100 | m4 0, tiger 75 | 30.6 s | 25 timeouts | (M4 must flank) |
| m4_75 vs tiger1 flank (5001) | 100 | m4 0, tiger 100 | 19.8 s | 0 | flank > headon: **not met** |

| Batch | hit rate a / b | shots per kill a / b | pen / partial / chip / ricochet % of hits (a; b) | front impact angle a / b | turret_front share of hits a / b |
|---|---|---|---|---|---|
| pz4h vs m4 headon | 75 / 73 % | 14.1 / 16.7 | 92 / 4 / 0 / 4; 81 / 12 / 0.3 / 7 | 2.7 / 3.5 deg | 86 / 78 % |
| pz4h vs m4 flank | 83 / 84 % | 11.7 / 16.8 | 95 / 0.4 / 0 / 5; 76 / 18 / 0.2 / 5 | 1.7 / 2.9 deg | 81 / 73 % |
| m4 mirror swap off | 79 / 77 % | 20.8 / 25.4 | 5 / 92 / 1 / 2; 4 / 93 / 0.1 / 3 | 2.2 / 1.8 deg | 84 / 84 % |
| m4 vs tiger headon | 85 / 82 % | - / 5.4 | 0.4 / 83 / 12 / 5; 92 / 2 / 0 / 6 | 6.8 / 3.9 deg | 71 / 77 % |
| m4 vs tiger flank | 85 / 92 % | - / 4.5 | 0 / 95 / 2 / 3; 97 / 1 / 0 / 2 | 3.6 / 4.0 deg | 80 / 85 % |

Behaviour shares (pz4h vs m4 headon): engage 60-65 %, cover 24-30 %, retreat 8-9 %, flank 0 %. M4 vs Tiger: the M4
flanks 23-50 %, retreats 19-31 %. Stuck events: 0 head-on, 15 in 200 flank runs, 29 in 100 M4-vs-Tiger head-on runs
(positions now in `stuck_at`). Mean hit range ~80-85 m medium duels, 45-60 m vs the Tiger. ~4000-5000 ticks per
wall second (a 200-run batch takes ~30 s).

First-pass baseline (before the bot tuning, balancer): head-on pz4h 48.5 %, seat 0 71.5 %, cover 45-60 % of the time,
flank 0-6 %, mirror swap off seat 0 62 %, M4 vs Tiger 0 / 0 %.

## Findings

1. **Turret shadows the hull.** Shells fly flat at muzzle height, so every frontal shot whose line crosses the turret
   width hits the turret (72-97 % of hits are `turret_front`, which always faces the shooter). Hull angling changes
   little (mean front impact angle 2-7 deg), ricochets are 2-7 % of hits (target 10-25 %), flanking gains little.
   Design question, not a bot bug.
2. **Map seat bias.** `wall_mid` is a perfect hull-down spot for the south start: seat 0 wins 71.5 % head-on before
   the cover tuning, 59.5 % after; removing `wall_mid` gives 47 % (balancer, n=200). In `flank` seat 1 (no wall
   nearby, always engaging) wins ~60 %, so the flank start does not really test flanking.
3. **M3 vs Sherman turret front** (68 mm pen at 100 m vs 88 mm effective): 92-98 % of mirror hits are partial, TTK
   ~35-41 s, at the top of the 15-40 s target.
4. **M4 vs Tiger: 0 wins in 200.** Even when the bot flanks, the Tiger (hull 38 deg/s, turret 22 deg/s) keeps its
   front on an M4 circling at ~16 deg/s angular rate; 83-95 % of M4 hits are partial vs the turret front.

## Proposals (balancer; not applied, the architect decides)

| # | Change | Measured effect | Confidence |
|---|---|---|---|
| B1 | Design: make hull angling / flanks matter (e.g. turret hit share below 100 % for lines crossing it, or lower muzzle height vs a hull-height band, or rebalance turret vs hull front plates) | not tested | needs the architect |
| B2 | Map: remove `wall_mid` (`data/maps/duel_arena.json`) | head-on seat 0 71.5 -> 47.0 %, pz4h 51 % (n=200); mirror swap off seat 0 52 % (n=100) | high |
| B3 | Flank start: give the flanked tank a real disadvantage (turret ~90 deg away, or no sight for N s) | not tested; needs batch/map support | - |
| B4 | M3 pen +15 % (game 94/86/78/71/63 mm at 0-200 m) | mirror TTK 31 s, still 98 % partial; pz4h vs m4 46 % | medium; ~+30 % needed to pen the Sherman turret, which breaks Pz IV vs M4 |
| B5 | Tiger turret 22 -> 12 deg/s, hull turn 38 -> 25 (moving 30 -> 20), + flank trigger 0.5, no `wall_mid` | M4 wins 7 % head-on; with B4 too 22 % | medium-low |

Suggested order: B2, then B1 (design), then B3, and B5 / B4 only if "medium flanks heavy" should hold with today's
turret rule. Pz IV vs M4 head-on needs no change.
