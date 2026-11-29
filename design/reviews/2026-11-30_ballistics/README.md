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
