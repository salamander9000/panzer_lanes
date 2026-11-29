# Ballistics (roadmap 2.2), 2026-11-30

This is a functional check only. David: "it doesn't have to be balanced at the moment, it just needs to do what it
is supposed to". Balance is deferred to 2.6 ([B058](../../BUGS.md)). Screenshots are in
`/data/panzer_lanes/review/2026-11-30_ballistics/` (git-ignored).

## Arc parameters ([ADR 0027](../../decisions/0027-arc-gravity-per-gun.md))

Gravity is `ballistics.gravity_mps2` = 20, with a per-gun `gravity_mult`. Muzzle 2.06 m, aim 0.9 m:

| Gun | g | Elevation 60 / 90 m | Flight 60 / 90 m | Peak at 90 m | Reach at max elevation |
|---|---|---|---|---|---|
| `kwk37_l24` (110 m/s) | 70 | 9.0° / 14.9° | 0.55 / 0.85 s | 7.8 m | 116.5 m at 20° |
| `m4_105` (90 m/s) | 60 | 12.0° / 20.0° | 0.68 / 1.06 s | 10.0 m | 129.7 m at 35° |

Flat guns at 100 m rise at most 0.05-0.18 m above the line of sight (`m3_75` is the highest). The B042 targets are
asserted by a test on the real data.

## Armour after the migration (ADR 0023; game blend, real values under `historical.armour`)

| Tank | Front mm / slope | Side | Rear | Roof |
|---|---|---|---|---|
| pz4g | 80 / 9 | 30 / 5 | 20 / 10 | 11 |
| pz4h | 80 / 9 | 30 / 5 | 20 / 10 | 12 |
| m4_75 | 51 / 56 | 40 / 0 | 40 / 5 | 20 |
| tiger1 | 100 / 9 | 80 / 0 | 80 / 5 | 25 |

Kits add mm to `front` or `side` of the whole tank. Face damage multiplier (ADR 0006 amendment): front 0.8, side,
rear and roof 1.15.

## Functional checks

- **Flat-gun parity** with the old ADR 0015 rule: 0 mismatches over 6000 fuzzed shots in a one-off run. The suite
  runs 500 shots and compares part, face and horizontal angle (0.5°), bounded at 5 % unexplained and 10 % near
  borders. At close range a low wall can now physically block a hull shot where the old 12 m rule did not; the
  fuzz does not reach that case.
- **Arcs clear cover:** the playtest L/24 shot over the hedge onto a hull-down M4, landing 2 HEAT pens with
  `over_obstacle` set. Aiming through a house gives a red line and an X.
- **Roof hits:** in the playtest, 2 roof pens (turret roof, then hull roof) at about 80 m. In the batch, 11.8 % of
  the L/24's hits were on the roof.
- **Loadouts compose:** tester PASS on validation, the stock default, kit faces and engine multipliers.
- **Determinism:** batches are byte-identical, with and without loadouts and spread knobs. Spread 0 gives the same
  results as the keys absent. A golden hash pins the rng order.
- **Tests:** 540 / 540.

## Sanity batch (20 runs)

`tools/batch.sh duel --a pz4g --b m4_75 --runs 20 --seed 3 --start random` ran with no errors:

| Seat | Gun | Wins | Hit rate | Roof hits | Over-obstacle hits | Ground misses |
|---|---|---|---|---|---|---|
| pz4g | L/24 (stock) | 1 | 76.8 % | 11.8 % of hits | 3.9 % | 18.2 % of shots |
| m4_75 | M3 | 19 | 94.9 % | 0.7 % | 2.7 % | 1.3 % |

The median time to kill is 26.9 s. The stock L/24 is clearly weaker, which is a balance question for 2.6.

## Partial balancer numbers (stopped early by David, snapshot f967a07)

These are for 2.6. Raw output is in `/data/art/work/balance/ballistics/`. All runs use normal level and seed 1.

| Batch | Head-on | Flank |
|---|---|---|
| a. pz4g L/48 vs M4 (75), n = 200 | 19.5 % (TTK 28.2 s, was 22.5) | 37.5 % |
| b. pz4g elite vs stock (L/24) | 100 % | 70 % |
| b. M4 elite (76 + kit + engine) vs stock | 32 % | 96 % |
| c. pz4g L/24 vs L/48 | 1 % | 32 % |
| c. M4 105 vs 76 | 22 % | 39 % |
| c. pz4g L/24 vs M4 (75) | 0 % | 11 % |

**d. Pen spread on the B027 cliff** (pz4g L/48 vs M4, head-on, n = 200). Rows are the M3's pen multiplier, columns
the pen spread:

| M3 pen | 0 | 0.1 | 0.2 |
|---|---|---|---|
| 0.98 | 20.5 % | 23 % | 39.5 % |
| 1.00 | 19.5 % | 19.5 % | 33 % |
| 1.02 | 17.5 % | 16 % | 24.5 % |

**Why the numbers are off:**
- Head-on, the M4 wins an 8-hit race; the pz4g wins only when the M4 misses.
- Bots whose reload is longer than `cover_reload_min_s` (4.0 s) spend about half their time in cover. Raising that
  value to 99 moves L/24 vs L/48 head-on from 1 % to 30 %, and 105 vs 76 from 22 % to 64 %.
- Moving fire: at half speed there is no penalty up to 55 m; at full speed the hit rate drops to 65-68 % at 55 m
  and 42-44 % at 70 m. The proposal is `moving_add_deg` 3.0.

**Roof and ground-miss share per gun:**

| Gun | Roof hits, head-on / flank | Ground misses, head-on / flank |
|---|---|---|
| L/24 | 21.6 % / 5.8 % | 29.1 % / 12.1 % |
| 105 | 18.8 % / 15.2 % | 31.8 % / 21.4 % |
| Flat guns | 0-0.6 % | 3-6 % |

Proposals and the rest of the numbers are in [B058](../../BUGS.md).
