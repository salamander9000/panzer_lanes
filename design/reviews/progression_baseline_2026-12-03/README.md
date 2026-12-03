# Progression baseline (2026-12-03, main 5efdaea)

Reference numbers of the data **before** the [progression overhaul](../../specs/progression_overhaul.md), measured by
the `balancer` (read-only, in a throw-away copy of the project). Nothing was tuned.

- **Duels:** 49 pairings x 100 head-on duels, `--level normal`, seeds 1-100 (`jobs.txt`, `runduel.sh`, tables in
  `duel_tables.md`).
- **Analytic table:** every built tank and gun from `data/` (`analytic.py` -> `analytic.md`).
- **Matches:** 16 runs, 3v3 `lanes_01`, `--waves light`, 20 min (`match_tables.md`). Crew XP was counted with
  `match_batch_xp.patch` on `tools/match_batch.gd` (reads events only; not applied in the repo).

The raw JSON lines were in `/tmp` and are gone; rerun with `runduel.sh` / `tools/batch.sh` (paths in the scripts point
at `/tmp/opencode/pl-baseline/`).

## Findings

1. **Duels are near-deterministic.** 35 of 49 pairings end 0-2 % or 98-100 %; both seat orders agree; only aim error
   and the +-10 % pen spread vary. The winner is the tank that needs fewer shots or fires faster by under a second, so
   the analytic time-to-kill table predicts the bot duel almost every time. Win rates over seeds are not
   probabilities; the batch tool needs real variation (random starts) before confidence intervals mean anything.
2. **Stuart beats Pz II 100 / 100**, also with the Pz II's 3.7 cm (0 / 100). Pz II pen 35 vs Stuart front 45
   effective: r 0.77, 45 shots to kill; the Stuart needs 8.
3. **Gun DPS is flat:** stock guns 21-31 DPS from tier 0 to tier 3 (Brummbär 40). Shots to kill a same-tier front
   stay 5-12, time to kill 20-50 s at every tier.
4. **A tier step wins head-on** in 8 of 8 cross-tier pairings (lower tier 0-19 %), but the spread inside a tier is as
   large: Luchs 0 / 4, Brummbär 4 / 4, Pershing beats every German tier 3 tank, Jagdpanther (pen 224) loses 85 % to
   the M36.
5. **Short 7.5 cm L/24 HEAT:** 120 damage vs 100 of the long 75s, so it wins by shot-count thresholds (StuG short 75
   beats the Crusader 89 %, StuG long 75 0 %; Pz III short 75 beats its own 5 cm 95 %). It only chips the Churchill
   front; all its pens there are roof hits.
6. **Churchill front:** no tier 2 flat gun penetrates (L/48 partial 49 per hit, 17 shots); Brummbär HE beats it 96 %.
7. **Side bias is in the matches, not the duels:** duels split about evenly, but in matches the Allies take 211 kills
   to 82 and win the kill exchange in 16 / 16 runs; Germany dies 270 times, 98 of them in the Pz II.
8. **Allies tier up earlier** (tier 2 at 539 s vs 706 s) and earn ~15 % more gold (gold follows kills).
9. **Gold:** ~330 per minute per seat; 57 % passive, 18 % depots, 10 % waves, 10 % bounty, 5 % assists. 2230 gold
   unspent at minute 20 (median). Only 55 of 96 seats reach tier 3. The repair kit is the only item bought; one armour
   kit was bought in 16 matches.
10. **XP:** ~28 per minute per seat (damage 53 %, kills 25 %, assists 13 %, wave kills 8 %, depots 1 %); by tier held
    about 25 / 21 / 32 / 54 XP per minute at tiers 0-3. A tank is kept 4-8 minutes. Crew level 4 at minute 20.
11. **Matches do not end** (16 / 16 time-outs, no HQ fell, first depot capture in 4 / 16 runs); snowball cannot be
    measured (B202).
12. **Ricochets are rare** (0-9 % of hits; square-on nothing exceeds the 70 degree angle). Chips are 37-82 % of hits
    for out-penned guns.
13. **"Head-on" duels are often side fights:** the Stuart's hits on the Pz II are 87 % side.

## What the batch tool cannot measure yet

Per-tank XP and time per tier, gold by source per minute and unspent gold per minute (the patch adds some of it), the
result by face (results and faces are separate counts), ricochet cause and shot range per hit, real statistics
(variation between runs), a match that ends.
