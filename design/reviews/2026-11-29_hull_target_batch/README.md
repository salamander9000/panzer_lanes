# Duel batches after ADR 0015 (hull is the main target)
- Date: 2026-11-29
- Made by: balancer, playtester + orchestrator for hull-target
- What: the [first duel batch](../2026-11-28_first_duel_batch/README.md) re-run after [ADR 0015](../../decisions/0015-hull-is-the-main-target.md) (per-shell hit height), on `duel_arena` without `wall_mid`, against the [balance targets](../../specs/ai_and_balance.md#balance-targets-first); plus one playtest
- Source / licence: own work
- Status: for the architect (proposals below are not applied, except `brain.angle_samples` 3 -> 8)

Data and code as of commit 07ae5ba (bot level normal unless noted, `--swap on` unless noted). Reproduce with
`tools/batch.sh duel ...` and the seeds below (deterministic). Raw results and the balancer's diagnostic script:
`/data/art/work/balance/hull-target/res/` (outside git).

## Results

| Batch (seed) | n | Win % first batch | Win % now (95 % CI) | TTK median (p25-p75) now | Draws | Seat 0 wins now |
|---|---|---|---|---|---|---|
| pz4h vs m4_75 headon (1) | 200 | pz 52.5 | **pz 81.5 [76-86]** | 30.9 s (27.1-34.7) | 0 | 50 % |
| pz4h vs m4_75 flank (1001) | 200 | pz 57.5 | **pz 85.0 [79-89]** | 28.3 s (24.4-32.2) | 0 | 42 % |
| m4 mirror normal, `--swap off` (6001) | 100 | seat 0 56 | **seat 0 88 [80-93]** | 43.6 s (40.1-50.8) | 0 | 88 % |
| m4 mirror hard vs normal (2001) | 100 | hard 77 | **hard 54 [44-63]** | 32.7 s (32.3-36.3) | 0 | 88 % |
| m4 vs tiger1 headon (4001), info only | 100 | m4 0 | m4 0 | 30.4 s | 7 | 46 % |
| m4 vs tiger1 flank (5001), info only | 100 | m4 0 | m4 0 | 19.9 s | 17 | 41 % |

Ladder (seed 3001, 100 each): normal beats easy 98 %, **easy beats hard 99 %** (inverted; first batch: normal beat
easy 96 %).

| Batch | Hit rate a / b | pen / partial / chip / ricochet % of hits (a; b) | Hull share a / b | Turret share a / b | Victim hull-front angle a / b | Passed over (% of shots) a / b |
|---|---|---|---|---|---|---|
| pz4h vs m4 headon | 74 / 77 | 94/4/0/3; 13/73/0.5/14 | 61 / 96 | 39 / 4 | 2.0 / 11.5 deg | 4.3 / 1.5 |
| pz4h vs m4 flank | 78 / 85 | 94/1/0/5; 11/75/0/15 | 95 / 99 | 5 / 1 | 5.0 / 10.6 deg | 0.7 / 1.1 |
| m4 mirror swap off | 75 / 89 | 6/90/2/2; 0/77/0/23 | 24 / 99 | 76 / 1 | 12.3 / 10.9 deg | 13.8 / 0.6 |
| m4 hard vs normal | 86 / 87 | 14/83/0/3; 9/86/0/5 | 48 / 93 | 52 / 7 | 16.3 / 3.0 deg | 4.1 / 0.9 |
| m4 vs tiger headon | 86 / 85 | 1/85/11/3; 96/0/0/4 | 73 / 81 | 27 / 19 | 15.5 / 6.7 deg | 3.6 / 0.6 |
| m4 vs tiger flank | 91 / 87 | 0/56/29/14; 94/5/0/0 | 97 / 94 | 3 / 6 | 22.1 / 12.7 deg | 1.9 / 1.1 |

"Victim angle a" is the angle of b's hull front when a hits it. First batch for comparison: 73-86 % of hits were
`turret_front`, mean front impact angle 2-7 deg, ricochets 2-7 %.

## Against the targets

| Target | Result |
|---|---|
| Same-tier 40-60 % | **missed**: pz4h 81-85 % |
| TTK 15-40 s | met for pz4h vs m4 (28-31 s); mirror 43.6 s |
| Hull majority of hits | **met** except where a target sits hull-down (pz4h head-on 39 % turret, mirror seat 0 76 % turret) |
| Ricochet 10-25 % | only the M4's victims (14-23 %); Pz IV shots 3-5 % |
| Chip < 15 % | met same tier (0-2 %) |
| Front angle rises with level | **missed**: hard 3.0 deg vs normal 16.3 deg |
| Mirror seat 45-55 % | **missed**: 88 / 12 |

So angling now matters (impact angles, ricochets and hull hits are up sharply), but it exposes other problems.

## Findings

1. **Gun vs hull-front asymmetry (data).** M3 75 mm pen 68 mm at 100 m vs Pz IV H hull front 81 mm effective: 73 % of
   M4 hits are partial (mean 66 damage per hit vs 96 the other way). Before ADR 0015 these shots hit the 50 mm turret.
   This drives the 82 %.
2. **Map cover asymmetry.** The north seat parks beside `wall_ne` (a Sherman there is hull-down 72 % of ticks); the
   south seat has no wall within 40 m. That explains the Pz IV's 39 % turret hits (seat-dependent: 468 / 648 turret in
   one seat, 8 / 574 in the other).
3. **Hull-down costs the tank that uses it.** With turret armour no better than an angled hull, hiding shows a flat
   turret and removes the tank's own ricochet chance: mirror 88 / 12 for the seat in the open.
4. **Flank trigger ignores partial hits.** `flank_trigger_frac` 0.45 is below a partial hit's expected damage, so the
   M4 never flanks the Pz IV (0 %).
5. **Hard does not angle; ladder inverted.** The angle search sampled max/3 steps (13 / 27 / 40 deg at hard) and the
   useful angle sits just below the front/side face flip (~24 deg); `angling_skill` scales the picked angle. Easy
   (stand and shoot) beats hard 99 %. Raising `brain.angle_samples` to 8 helped a little (hard vs normal 54 -> 61 %)
   and was applied.
6. **Vertical dispersion is not the lever.** `vertical_dispersion_mult` 1.0 + `aim_hull_frac` 0.6 left pz4h at 80.5 %
   and made the mirror worse (TTK 51 s, 24.5 % passed over). `shells.*` stay at their first guesses.
7. Cross-tier (info): the Sherman cannot hurt the Tiger even from the side (1 % pen).

## After the fix round (applied data/ai only)

Cause of the inverted ladder (coder): the bot's flank trigger compares expected damage on the **hull** now (was the
best of several aim points incl. the weak turret). The M4 glacis drops below 0.5 at long range, so hard (trigger 0.5)
began flanking from 120 m and lost. Applied: `brain.angle_samples` 3 -> 8 and hard `flank_trigger_frac` 0.5 -> 0.4.

| Check (seed 3001 unless noted) | n | Before | After |
|---|---|---|---|
| easy vs hard | 100 | easy 99 % | **hard 100 %** |
| normal vs hard | 100 | hard 55 % | **hard 93 %** (first batch 77 %) |
| easy vs normal | 100 | normal 99 % | normal 99 % |
| pz4h vs m4 headon (seed 1) | 100 | pz 81.5 % (n=200) | pz 85 %, TTK 30.9 s, seat 0 53 %, M4 ricochets 14 %, Pz IV hits 40 % turret |

Same-tier Pz IV vs M4 balance is unchanged by the bot fixes: it is a gun / armour and map question (P2, P3, P7).

## Proposals (balancer; not applied)

| # | Change | Measured effect | Confidence |
|---|---|---|---|
| P1 | `brain.angle_samples` 3 -> 8 (**applied**) | hard vs normal 54 -> 61 %, mirror seat 0 88 -> 80 % | medium |
| P2 | Data: M3 gun pen +15-20 % (~95/86/78/71/63 mm at 0-200 m) or Pz IV H hull front 80 -> 70 mm | not tested; estimate pz4h 50-60 % head-on | low-medium |
| P3 | Map: mirror wall near (-25, 55) so both seats have a hull-down spot | not tested; needed before trusting mirror numbers | medium |
| P4 | AI: flank when the expected result is partial or worse and a flank offers a pen (not a plain trigger) | a raw trigger raise (0.8) gives pz4h 58 % but breaks the ladder | medium |
| P5 | AI: angle search near the face-flip angle; scale the chance to angle by skill, not the angle | V1 shows the grid matters | medium |
| P6 | AI: find why hard hides / retreats more than easy and loses to it | easy beats hard 99 % | high that it is a defect |
| P7 | Design: give hull-down a reason (turret front above hull front, or a turret-hit discount) | not tested | needs the architect |

## Playtest (playtester, Claude)

- Still M4 head-on at 70-85 m: 6 / 6 hull hits (heights 0.99-1.19 m); markers at the hull; the HUD outline reacts to
  hull angling. [playtest_1.png](playtest_1.png)
- M4 5 m behind `hedge_n`: 5 / 5 turret hits (1.91-2.34 m). [playtest_2.png](playtest_2.png),
  [playtest_3.png](playtest_3.png)
- Full fight vs normal bot: all hull hits, frontal partials, side pens and ricochets by angle. No errors in the log.
  [playtest_4.png](playtest_4.png)
- Found: end banner says "TARGET DESTROYED" vs a bot; markers never say hull / turret; follow camera shows ~37 m ahead
  only; negative hit heights (ground not modelled, counted as hull). See [BUGS](../../BUGS.md).
