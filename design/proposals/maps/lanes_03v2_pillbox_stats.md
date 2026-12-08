# lanes_03 v2: front pillbox + scaling of all three structures (balancer, round 2, 2026-12-08)

Stand-alone; replaces the round-1 version of this file (git history). Proposal only, nothing live, all numbers `estimated`.

**How the numbers were made.** Fights: a small time-step model of the sim's real damage rules (`Armour.resolve`, `Shells._damage_unit` / `_structure_hit` / `_hit_tank`;
files `model.py`, `model2.py`, `final.py` in `/data/art/work/panzer_lanes/lanes03v2_balance/`, scratch, not in git; 30-60 seeds per row, +-10 % pen spread, ricochet chance by class, 85 % structure hit rate, 90 % tank hit rate on a
static 6x6 m structure at 40 m; the tank fires all the time, the structure shoots wave vehicles first, then tanks, as `WaveBrain._pick` does). Timing and tank state:
4 real 5v5 bot matches on live lanes_03 (round 1, 8.5-10.5 min) plus **2 new 22-minute matches** (`batch.sh match --map lanes_03 --bots 5v5 --minutes 22 --seed 21`, run in a throw-away
copy with the HQ at 300000 hp so the match does not end at 9 min; the copy is deleted). n is small (6 matches, 60 tank seats), good for the tier timeline, not for win rates.
Corrections to round 1: tank guns now include the family `reload_mult` (Tiger 1.15, Pershing 1.15, Churchill / Matilda 1.15, Stuart / Pz II 1.1), and the real hull steps / upgrades the bots buy.
Not yet checked in the Godot sim for the new unit: confirm with a batch once the code exists.

## 1. Table: current vs proposed (all three structures)

| field | front pillbox (new) | depot pillbox (`pillbox.json`) | HQ AT bunker (`at_bunker.json`) |
|---|---|---|---|
| hp now -> min 20 (step 4) | **1500** -> 2400 | 500 -> **1700** | 700 -> 1400 |
| armour (all faces, not scaled) | **60** | 60 | 80 |
| gun reload_s | **2.0** | 3.0 | 4.5 |
| gun damage now -> min 20 | **50** -> 70 | 60 -> **132** | 100 -> 160 |
| ammo.ap.pen_mm now -> min 20 | **150** -> 150 (no scaling) | 52 -> **114** | 110 -> 154 |
| max_range_m / sight_m | **50 / 50** | 45 / 50 | 50 / 50 |
| traverse_dps | 60 (round 1 proposal; 45 is ok) | 45 | 45 |
| `tank_damage_mult` | **0.5** | 1.0 (absent) | 1.0 (absent) |
| nominal DPS now -> min 20 | 25 -> 35 | 20 -> 44 | 22 -> 36 |
| gold when destroyed (kind `bunker`) | 525 | 525 | 525 |
| scaling (see 5) | every_s 300, hp 15, dmg 10, pen 0, max 4 | every_s 300, hp 60, dmg 30, pen 30, max 4 | every_s 300, hp 25, dmg 15, pen 10, max 4 |

Steps (minute 5 / 10 / 15 / 20 = step 1 / 2 / 3 / 4), additive on the base, rounded:

| structure | step 0 | step 1 (5 min) | step 2 (10) | step 3 (15) | step 4 (20) |
|---|---|---|---|---|---|
| front hp / dmg / pen | 1500 / 50 / 150 | 1725 / 55 / 150 | 1950 / 60 / 150 | 2175 / 65 / 150 | 2400 / 70 / 150 |
| depot hp / dmg / pen | 500 / 60 / 52 | 800 / 78 / 68 | 1100 / 96 / 83 | 1400 / 114 / 99 | 1700 / 132 / 114 |
| HQ AT hp / dmg / pen | 700 / 100 / 110 | 875 / 115 / 121 | 1050 / 130 / 132 | 1225 / 145 / 143 | 1400 / 160 / 154 |

Front pillbox `pen_pct` is 0 on purpose: 150 already pens every tier 0-3 front (Tiger hull_3 138@9 deg = 140 effective, spread low end 135, r >= 0.96). Pushing it to 210 only adds ~4 % damage.

## 2. What each wave unit does to a plate, per shot and per second (armour 60 = front pillbox, depot pillbox, HQ; armour 80 = HQ AT bunker)
Expected over the +-10 % pen spread, 1 shot = `damage` x curve(pen / armour); chip = 10 %; the sim rounds to whole hp. Not scaled by structure steps. The only multiplier is the super wave (x1.5 damage).

| unit (pen / dmg / reload) | vs 60: result, per shot, per s | vs 80: result, per shot, per s | super wave x1.5 vs 60 / 80 |
|---|---|---|---|
| Sd.Kfz 222 car (26 / 20 / 1.0 s) | chip, 2.0, **2.0/s** | chip, 2.0, 2.0/s | 3 per shot (3/s) |
| M8 Greyhound car (48 / 40 / 2.0 s) | r 0.72-0.88 partial, 27, **13.6/s** | r 0.54-0.66 chip, 4, 2.0/s | 41 per shot (20/s) / 6 per shot |
| Sd.Kfz 251/1 MG half-track (14 / 4 / 0.2 s) | chip, **0 per shot** (0.4 rounds to 0), 0/s | 0, 0/s | **1 per shot = 5/s per MG half-track** (0.6 rounds to 1) |
| M3 MG half-track (14 / 4 / 0.2 s) | same: 0 | 0 | 5/s per MG half-track |
| Sd.Kfz 251/22 AT half-track (110 / 100 / 4.0 s, deploy 3 s) | pen, 100, **25/s** | pen, 100, 25/s | 150 per shot (37.5/s) |
| T48 GMC AT half-track (86 / 80 / 3.0 s, deploy 3 s) | pen (r 1.3-1.6), 80, **26.7/s** | r 0.97-1.18 pen / near-pen, ~80, 26.6/s | 120 per shot (40/s) |

So at 60 / 80 only AT half-tracks (every 3rd wave, 1 per lane) and the Allied M8 against 60 matter; MG half-tracks do nothing, **except in super waves, where each one does 5/s**
(1 per shot after rounding; a late super wave of 5 half-tracks is 25/s on top). Super waves need a team to hold an enemy-side depot, so they only appear after a front line has fallen.
(Round 1 called this negligible: it is not for super waves.) Against the front pillbox these units do full damage (no `tank_damage_mult`), but note the pillbox shoots wave vehicles first.

## 3. Per-step tables at minute 0 / 10 / 20 (recommended scaling)

**Typical tank at that minute** (from the 6 matches, 60 seats, `tanks_bought` + `upgrades` timelines; tier counts of 20 seats):
minute 5: 14 T1 / 4 T2 / 2 T0; **minute 10: 16 T2, 2 T3, 2 T1** (hull_2-3 about half, a better gun or apcr round about 60 %); minute 15: 12 T2 / 8 T3; **minute 20: 10 T2 / 10 T3**
(T3 mostly hull_2-3, one gun upgrade, apcr). The 2 long matches ran to the 22-min timeout; no seat ever bought tier 4 or 5 and no tier 4/5 tank is built in `data/tanks`
(the roster lists them as planned without stats), so there is **no tier 4 row**; a hypothetical tier 4 with 140-180 mm fronts is still penned by pen 150-154 (r about 0.85-1.0).
Used below: min 0 = tier 0 stock (Pz II / Stuart); min 10 = tier 2 stock and "up" (Pz IV G, M4; up = hull_3 + best gun + apcr); min 20 = T3 up (Tiger, Pershing, Panther, Comet) and T2 up for the 50 % still on tier 2.
Waves: composition at that minute with growth (+1 half-track per 5 min, max +3): min 0 = car + 2 HT (+ AT every 3rd wave), min 10 = car + 4 HT + AT, min 20 = car + 5 HT + AT. "Wave" = one wave with its AT (the 3rd wave); the minute-0 rows also give the wave without AT.

### 3a. Time (s) for the structure to kill a tank (front face, 0-30 deg angling, 85 % hits, ricochet chance included); "stock / upgraded (hull_3, best gun)"

| tank (hp stock/up, front stock/up) | front pillbox min 0 / 10 / 20 | depot pillbox min 0 / 10 / 20 | HQ AT bunker (one) min 0 / 10 / 20 |
|---|---|---|---|
| T0 Stuart / Pz II (360/440, 18-25 / 32-44) | 17/19 \| 12/17 \| 12/15 | 18/26 \| 11/15 \| 8/11 | 17/22 \| 11/17 \| 11/11 |
| T1 Pz III (450/550, 34/63) | 20/25 \| 17/22 \| 15/17 | 27/70 \| 15/20 \| 12/15 | 23/29 \| 17/23 \| 12/17 |
| T1 Matilda II (580/720, 54/84) | 29/38 \| 24/30 \| 21/27 | 49/525 \| 25/36 \| 16/22 | 30/45 \| 24/32 \| 19/25 |
| T2 Pz IV G (540/660, 54/87) | 25/33 \| 20/25 \| 17/23 | 39/428 \| 19/30 \| 15/16 | 28/35 \| 23/29 \| 17/23 |
| T2 M4 Sherman (540/660, 34/51 sloped 56) | 25/33 \| 20/25 \| 17/23 | 51/428 \| 19/32 \| 15/16 | 28/35 \| 23/29 \| 17/23 |
| T3 Tiger I (860/1040, 109/138) | 48/62 \| 39/51 \| 34/44 | 632/764 \| 109/455 \| 28/60 | 60/143 \| 40/60 \| 32/40 |
| T3 Pershing (810/990, 76/111 sloped 46) | 45/68 \| 36/57 \| 31/49 | 592/724 \| 96/434 \| 27/136 | 55/365 \| 40/83 \| 32/44 |
| T3 Panther (680/830, 60/80 sloped 55) | 33/44 \| 28/36 \| 23/31 | 444/541 \| 54/322 \| 20/41 | 40/100 \| 29/42 \| 23/30 |
| T3 Comet (680/830, 75/105) | 32/41 \| 27/33 \| 22/28 | 232/541 \| 28/68 \| 19/24 | 35/48 \| 28/35 \| 23/29 |

(The depot pillbox at min 0 cannot dent a T3 front: pen 52 vs 76-138 = chip, 400-700 s. With scaling pen 83 at min 10 and 114 at min 20 it starts to hurt. Both HQ bunkers shoot at once: halve the HQ column for two bunkers on one tank.
The front pillbox pens everything at every minute, no ricochet except the class chance.)

### 3b. A lone tank of the typical tier against the structure (tank static at 40 m, shooting all the time)
Cell: pillbox falls (% of 40 runs) at time | structure hp left when the tank dies | tank dies at (s).

| minute, typical tank | front pillbox | depot pillbox | HQ AT bunker (one) | HQ AT bunkers (both) |
|---|---|---|---|---|
| 0: Pz II / Stuart (T0) | 0 % \| 99 / 98 % left \| dead 15-16 s | 0 % \| 93 / 88 % \| dead 19 s | 0 % \| 95 / 96 % \| dead 17 s | 0 % \| 99 % \| dead 7 s |
| 10: Pz IV G / M4 stock (T2) | 0 % \| 89 / 84 % \| 20-21 s | 0-2 % \| 61 / 42 % \| 20 s | 0-2 % \| 84 / 46 % \| 18-20 s | 0 % \| 96 / 87 % \| 9 s |
| 10: Pz IV G / M4 up (T2) | 0 % \| 82 % \| 26 s | 2-12 % \| 33 / 28 % \| 27 s | 5 % \| 41 / 35 % \| 23-25 s | 0 % \| 86 / 85 % \| 11 s |
| 20: Pz IV G up (T2) | 0 % \| 88 % \| 22 s | 0 % \| 74 % \| 17 s | 0 % \| 66 % \| 18 s | 0 % \| 92 % \| 8 s |
| 20: Tiger up (T3) | 0 % \| 76 % \| 39 s | 10 % \| 22 % \| 43 s | 22 % \| 23 % \| 35 s | 0 % \| 81 % \| 18 s |
| 20: Pershing up (T3) | 0 % \| 80 % \| 40 s | 20 % \| 16 % \| 58 s | 2 % \| 36 % \| 38 s | 0 % \| 84 % \| 18 s |
| 20: Panther / Comet up (T3) | 0 % \| 80 / 79 % \| 28-29 s | 0 % \| 38 / 54 % \| 23-32 s | 2-8 % \| 38 / 40 % \| 24-26 s | 0 % \| 85 % \| 12 s |

Nothing is soloed at min 0 or 10. At min 20 the front pillbox and the HQ pair stay unsoloable (the lone tank takes 20-24 % of the front pillbox and dies in 28-40 s);
the single depot pillbox can still be soloed by a lucky Tiger / Pershing (10-20 %, they die at 43-58 s with 16-22 % left): accepted, a depot pillbox is the third layer and a lone Tiger sits in its ring 43+ s.

### 3c. One wave (with its AT half-track) + 2 tanks of the typical tier vs the structure
Cell: falls % | time (s) | tanks lost | wave vehicles it killed of the wave.

| minute / attackers | front pillbox | depot pillbox | HQ AT bunker (one) | HQ AT bunkers (both) |
|---|---|---|---|---|
| 0: G wave (4u +AT) + 2 Pz II | 0 %, 56 % left, 2 lost, 4/4 | 100 %, 25 s, 0 lost, 1.8/4 | 98 %, 35 s, 0.1 lost | 0 %, 75 % left, 2 lost |
| 0: A wave (4u +AT) + 2 Stuart | 0 %, 29 % left, 2 lost | 100 %, 17 s, 1/4 | 100 %, 33 s, 2.9/4 | 0 %, 77 % left, 2 lost |
| 0: wave without AT (3u) + 2 T0 | 0 %, 92 / 70 % left | G 0 % (45 % left) / A 100 % 27 s | 0 %, 65 % left | 0 %, 91 % left |
| 10: G wave (6u) + 2 Pz IV G stock | 78 %, 67 s, 0.9 lost | 100 %, 21 s | 100 %, 33 s | **0 %**, 46 % left, 2 lost |
| 10: A wave + 2 M4 stock | 100 %, **35 s**, 0 lost | 100 %, 14 s | 100 %, 16 s | 100 %, 29 s |
| 10: G wave + 2 Pz IV G up | 100 %, **50 s** | 100 %, 18 s | 100 %, 18 s | 100 %, 34 s |
| 10: A wave + 2 M4 up | 100 %, **37 s** | 100 %, 15 s | 100 %, 17 s | 100 %, 31 s |
| 20: G wave (7u) + 2 Pz IV G up (T2) | 98 %, 65 s | 100 %, 27 s | 100 %, 22 s | 20 %, 59 s, 1.8 lost |
| 20: G wave + 2 Tiger up | 100 %, **58 s** | 100 %, 25 s | 100 %, 21 s | 98 %, **48 s**, 0.3 lost |
| 20: A wave + 2 Pershing up | 100 %, **62 s** | 100 %, 27 s | 100 %, 24 s | 75 %, 64 s, 0.9 lost |
| 20: G wave + 2 Panther up | 100 %, **52 s** | 100 %, 23 s | 100 %, 19 s | 100 %, 43 s |
| 20: A wave + 2 Comet up | 100 %, **44 s** | 100 %, 20 s | 100 %, 19 s | 100 %, 41 s |

Targets: **front pillbox** at min 10-20: wave + 2 tanks 35-65 s, a lone typical tank never (hp left 76-89 %): met. **HQ**: with both bunkers (the real defence: they stand 36 m apart and both cover the assault spot)
wave + 2 T3 take 41-64 s at min 20, the lone tank 0 %: met; one bunker alone is only a 20-25 s speed bump late (even with hp 1820 = 40 % per step: 26 s), so the pair is what the numbers are tuned for: v2 must keep two bunkers per HQ.
**Depot pillbox** wave + 2 = 20-27 s at min 20, below the 30 s target (it is a single, flipping, cheap structure; hp step 70 % instead of 60 % gives 28-30 s but a lone Tiger still solos it 10 % of the time, so I keep 60 %).
At min 0 the structures are meant to hold against any T0 pair + wave (front, HQ pair) and only the depot pillbox (500 hp, as today) falls to wave + 2 T0 in 17-25 s.

### 3d. David's default (every 5 min, hp 15 %, dmg 10 %, pen 10 %, 4 steps) compared, same model
- front: same as recommended (pen is irrelevant, 150 already pens).
- **depot pillbox with the default:** min 20 = hp 800, dmg 84, pen 73: still chips a T3 front (73 vs 105-140 effective); a lone Tiger / Pershing / Panther / Comet kills it in **23-34 s (100 %)**, wave + 2 T3 in 10-14 s. At min 10 (650 hp, pen 62) a lone M4 kills it in 21-25 s. So with the default it is no longer an obstacle after minute ~8. Hence the larger step 60 / 30 / 30.
- HQ AT bunker with the default (15 / 10 / 10): one bunker: lone Tiger 70 % solo at min 20; both bunkers: lone 0 %, wave + 2 T3 28-37 s. Works for the pair; the recommended 25 / 15 / 10 gives 41-64 s for the pair and a bit more margin (lone Tiger vs one bunker 22 %).

## 4. When does the first front pillbox fall (v2 geometry, new stats)
Geometry (`tools/maps/lanes_03v2.py`): lane 904 m, spawn x -340 to the centre 452 m of path; the lane front pillbox (|x| 108-125) is ~330 m of path from its own spawn, 122 m before the centre, so ~575 m from the **enemy** spawn.
Wave timing: first wave at 30 s (+ a release second per unit); car 9 m/s, half-tracks 7.5 m/s: the two waves meet at the centre at 80-90 s (matches the batch: first shot 83-94 s), reach the enemy front pillbox at ~95 s (car) / 105-110 s (half-tracks). Medium tanks (10.5 m/s) could be there at ~55 s, a heavy at 75-90 s, but the bots hold behind their wave front (`lead_early_m` 0 until 6 min).
From the batches: tier 1 median 3.0 min (n=24, 2.4-4.8), first tier 2 of a team 3.1-4.4 min, tier 2 median 6 min, T3 from 7.9 min (first) / median 9; the Allies won every wave battle in all 6 matches (waves alive 20-30 vs 0-4 from min 3-5).

New-stat fight times at the front pillbox (model, no defenders; 40 seeds; hp 1500 / step 1 = 1725 from min 5):

| attackers | falls after (s) |
|---|---|
| Allied wave stream alone (every 30 s, min 4 / min 6) | 98 / 101 s |
| German wave stream alone | 158 / 160 s (55-90 % of runs) |
| Allied stream + 2 Matilda (T1 stock / hull_3 + better gun) | 75 / 60 s |
| German stream + 2 Pz III (stock / up) | 135 / 62 s |
| Allied one wave + AT + 2 M4 (T2) | 31-33 s |
| German one wave + AT + 2 Pz IV G (stock / up) | 61 / 45 s |
| 2 T2 tanks without a wave | no (both dead, 44 % left) |
| 3-4 T2 up, no wave | 50 / 34 s, ~1 tank lost |

Estimate: the dominating side's stream is at the pillbox at ~3-3.5 min (it wins the centre at 2-3 min in the batches), T1 tanks (3 min) and the first T2 (3.1-4.4 min) join it; the model fight time is 45-100 s (Allies) / 60-135 s (Germany),
so an **ideal** push drops the first of the four front pillboxes at **~4.5-5.5 min (Allied waves) / 5-6.5 min (German waves)**. With the bot overhead (they must gather: push rule >= 3 alive and +2, walk, retarget; contested centre; v2's islands and the AI work in 6) a realistic
**first fall is 5.5-7.5 min, median ~6.3, extremes 4.5 and 9**. That is at or just under the lower edge of 6-10 min; the early side is Allied-dominant matches (M8 does 14 dps on a 60 plate, the German car 2 dps, a stream of Allied waves is ~60 % faster than a German one).
Knobs if the first batch shows < 6 min, smallest first: first step earlier (`every_s` 240: hp 1725 from min 4, an earlier +15 %; not run separately); base hp 1500 -> 1750 (stream alone +20 s, wave + 2 tanks +5-10 s); base hp 2000 (stream alone Allies 130 s, wave + 2 T2 +15 s; at min 20 hp 3200 and wave + 2 T3 take 67-96 s, still about 90 s); armour 60 -> 70 (the M8 then chips like the German car, Allied stream 98 -> 147 s; was my round 1 proposal, David chose 60). I would try 1750 first.
Late first falls (> 10 min) are not a risk with these numbers: 3-4 T2 tanks need 34-50 s, a stream + 2 tanks 1-2 min.

## 5. Recommended scaling

| unit | every_s | hp_pct | damage_pct | pen_pct | max_steps | why |
|---|---|---|---|---|---|---|
| `front_pillbox` | 300 | 15 | 10 | **0** | 4 | its pen already beats every front; hp x1.6 and dmg x1.4 by min 20 keeps wave + 2 T3 at 44-62 s and a lone T3 at 20-24 % |
| `pillbox` (depot) | 300 | **60** | **30** | **30** | 4 | base is weak (pen 52 chips every T2 / T3 front, 500 hp); with the default it is a 25-s speed bump by min 10 for a lone tank. 60 / 30 / 30 makes it hp 1700, dmg 132, pen 114 at min 20 (hurts T3 hull_3, partial vs 140 effective): a lone T3 needs 43-58 s and mostly loses |
| `at_bunker` (HQ) | 300 | **25** | **15** | 10 | two of them cover the HQ; the base pair already holds an early push (lone tank dies in 7-11 s), 25 / 15 / 10 gives hp 1400, dmg 160, pen 154 (pens a Tiger hull_3 140 eff) |

Per-unit `tank_damage_mult` stays 0.5 on the front pillbox only; 5 T3 tanks kill the pair at min 20 in 18 s (a full late squad should win); if David wants it harder, `tank_damage_mult` 0.75 on `at_bunker` gives 26 s for 5 T3 and 71 s (57 % of runs) for wave + 2 Tigers vs 47 s (97 %) now; waves keep full damage. Not recommended unless the batch shows HQ falls too early.
`max_steps` 4 = capped at minute 20; matches ran to the 22-min timeout in the batch, nothing changes after minute 20.

**Data shape (my pick): on the unit file**, `data/units/<id>.json`:
`"scaling": {"every_s": 300, "hp_pct": 15, "damage_pct": 10, "pen_pct": 0, "max_steps": 4}` (all optional, absent = no scaling; added to the `estimated` list). Reasons: the three structures need different values, the unit file is where `hp` / `weapon` / `tank_damage_mult` already are,
`rules/match.json` only maps objective kinds / labels to unit ids and would need a second per-unit table. Percent = of the **base** value, additive per step (hp = round(base x (1 + hp_pct / 100 x step))); additive is easy to read and calculate in the head.
Validator: every_s > 0, pcts >= 0, max_steps int >= 1, only on `kind` bunker / hq units, damage / pen need a weapon, README row.

## 6. Sim notes (what the code must do)
1. **Step counter = match tick, deterministic.** `every_ticks = roundi(every_s x tick_hz)`; `step = min(max_steps, state.tick / every_ticks)`; a new small `Structures.step(state, rules, events)` in `Match.step` before `UnitFire.step` (step 5b) triggers when `tick > 0 and tick % every_ticks == 0` for each living structure with `scaling` and `step < max_steps`. No clock reads, no rng. Only in match mode with match rules on (skirmish has no structures).
2. **On a step:** `step += 1`; `new_max = roundi(def.max_hp x (1 + hp_pct / 100 x step))`; `u.hp = roundi(u.hp x new_max / u.max_hp)` (hp keeps its fraction, at least 1 while alive); `u.max_hp = new_max`; `u.damage_mult = 1 + damage_pct / 100 x step` (the existing `UnitState.damage_mult`, copied to every shell by `UnitFire._fire`; do not touch `Waves` super-wave logic, structures are never super); pen: `UnitState.pen_mult`, either copied to a new `ShellState.pen_mult` used by `Shells._hit_tank` / `_damage_unit` (`pen = gun.pen_of(ammo) x shell.pen_mult`), or per step a `GunDef` copy with `pen_mult` (existing field of `GunDef`) put in `shell.gun`, which needs no change in `Shells`. A dead structure (rubble) never steps. A depot pillbox that flipped keeps its step.
3. **Event** `structure_stepped {unit, step, max_hp, hp, damage_mult, pen_mult}` for the view (hp bar max, a "level" pip, a sound). `UnitState` already has `max_hp` (used by `match_hud.gd` / `top_strip.gd` bars, ok); add `step` (and `pen_mult`) to the state hash (`UnitState.hash_into`; `max_hp` is not in it today: add it, it is derived from the tick but cheap).
4. **`tank_damage_mult`** (round 1): in `Shells._damage_unit`, before `Armour.resolve`, `if u.is_structure() and shell.owner >= 0: base_damage *= u.def.tank_damage_mult` (`owner >= 0` = a tank shell, incl. deployed howitzer splash; unit shells have `owner` -1). It is independent of the steps: steps change what the structure deals (and its max hp), not what it takes per hit.
5. **Which bot / preview code needs which value:** `BotUnitGun.structure_hit_damage` / `hurts` and `ShotPreview.predict_structure_hit` / `_unit_result` compute what a **tank's** gun does to the structure's **plate** (`def.plate_mm("front")`): scaling changes neither the plate nor the tank, so they only need `tank_damage_mult` (and `hurts` must compare without it, round 1). They need no scaled value unless armour is scaled later. Scaled values are read by: `UnitFire` / `Shells` (the structure's shots), the HUD bars (`u.max_hp`), the batch tool (`structure hp`). Bots that judge a structure as a threat read only `def.gun.max_range_m` (`WaveBrain`, `BotUnitGun`): unaffected. One AI change is needed for the front pillboxes themselves (round 1, section 4).
6. **Where the gates are:** the front pillbox must be a unit def `front_pillbox` (kind `bunker`), label `Front pillbox` in `rules/match.json structures.labels`, > 60 m from every depot so `MatchWorld` does not attach it as a depot bunker (never flips). Gold: `wave_gold.bunker` 525.

## 7. Remaining questions for David
1. **Depot pillbox scaling 60 / 30 / 30** (not the default 15 / 10 / 10): ok? Its base stays as today at minute 0; it ends at hp 1700 / dmg 132 / pen 114.
2. **HQ AT bunker `tank_damage_mult`:** keep 1.0 (my table; 5 T3 kill the pair in 18 s at min 20), or 0.75 (26 s; wave + 2 Tigers then fail 43 % of the time)?
3. **First step at 5 min or 4 min, base hp 1500 or 1750** if the first batch shows the first front pillbox before 6 min (Allied waves are the early risk).
4. **HQ itself** (3000 hp, armour 60) does not scale: leave? (After the bunkers are down it is the last wall; a +15 % per step would add ~1 min of assault at minute 20.)
5. Super waves give every MG half-track 5 damage/s on any plate (rounding 0.6 to 1): intended?
