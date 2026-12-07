# lanes_03 v2: front-line pillbox proposal (balancer, 2026-12-07)

Proposal only, nothing live. Numbers are `estimated`. Method: the sim's real damage rules read from `sim/combat/armour.gd` +
`shells.gd` (`Armour.resolve`, `_damage_unit`, `_structure_hit`, `_hit_tank`), data from `data/units`, `guns`, `tanks`, `rules/*.json`;
fights computed with a small time-step model (`model.py`, `sim1.py`, `scen*.py` in `/data/art/work/panzer_lanes/lanes03v2_balance/`, scratch, not in git; 60 seeds per row, +-10 % pen spread, ricochet
chance, 85-90 % hit rates); timing from **4 real bot matches** (`tools/batch.sh match --map lanes_03 --bots 5v5 --runs 4 --seed 11`, live map, sample is small).
Not a Godot-sim result for the new unit: confirm with a batch once the unit exists.

## 1. Table: current vs proposed

| field | `pillbox` today (depot pillbox) | **`front_pillbox` proposed** | depot pillbox: recommend |
|---|---|---|---|
| hp | 500 | **1500** | keep 500 |
| armour (front=side=rear=roof) | 60 | **70** | keep 60 |
| gun reload_s | 3.0 | **1.0** | keep 3.0 |
| gun damage | 60 | **25** | keep 60 |
| ammo.ap.pen_mm (flat) | 52 | **150** | keep 52 (question 1) |
| gun max_range_m | 45 | **50** (= sight cap, validator ok) | keep 45 |
| sight_m | 50 | **50** | keep 50 |
| traverse_dps | 45 | **60** | keep 45 |
| dispersion base_deg, shell speed | 0.5, 450 | 0.5, 450 | same |
| `tank_damage_mult` (new, on the unit) | absent = 1.0 | **0.5** | absent (1.0) |
| nominal DPS (damage/reload) | 20 | **25** | 20 |
| DPS actually done to a tier 3 front (Tiger 109@9 deg) | **1.7** (5 per hit, partial, chip-ish) | **~21** (full pen, 12 % class ricochet) | 1.7 |

Also: kind `bunker` (so `wave_gold.bunker` 525 pays, hq-gate code and bot `unit_priority` work), `side` none, arc 360, deploy 0, shape 6x6x2.5,
muzzle_height 1.2, label `Front pillbox` in `rules/match.json structures.labels`. Keep it > 60 m from every depot (`bunker_max_m` 60: the depot
claims "the nearest free bunker within 60 m"; 70 m is ok, a gap pillbox nearer than 60 m to a depot could steal the depot pillbox slot).

Why these values (short):
- **pen 150** pens every tier 0-3 front incl. Tiger (109@9 -> 110 eff; spread low end 135) and Panther/Pershing (~105-109 eff), also with ~30 deg angling (Tiger 127 eff). At 45 deg a Tiger front is 156 eff (r 0.96, still 96 % damage). Class ricochet still bounces 10-15 % of front hits (flat, as for any gun).
- **armour 70** is the design lever that makes "wave units deal full damage" real: wave guns are weak, the plate decides who hurts it (see 3). At 70 tier 0-1 guns (pen 38-45) only chip (10 %), so T0/T1 bots cannot hurt it (and, `struct_min_dmg_frac`, will not shoot it); T2 guns (pen 80-105) and AT half-tracks (110 / 86) do. Armour 60 is nearly as good but lets the M8 (pen 48, 14 dps) beat the German armoured car (chip, 2 dps) and the Allied stream kill the pillbox ~50 % faster.
- **tank_damage_mult 0.5, hp 1500** = 3000 hp seen by tanks. 0.4 also works (lone Tiger leaves it at 50 % instead of 38 %).
- Damage 25 x 1.0 s: 12 shots/min x pen 150; 3x the old cadence, 0.4x the damage. The old pillbox could not hurt a Tiger (5 per hit) and died to ANY lone T2/T3 in 13-24 s; that is the early-push problem in numbers.

## 2. Worked numbers

### 2a. Front pillbox (proposed) and today's pillbox vs a tank (shots / seconds to kill)
Expected damage per **hit** (front 0 deg; +-10 % pen spread, class ricochet chance included, face 1.0 front / 1.2 side only below 45 deg impact), hits to kill, and seconds at 85 % hit rate (1 shot/s proposed, 1 per 3 s today). `*` = partial pen / chip.

| tank (tier, hp, front/side) | proposed front face | proposed side | today front face | today side |
|---|---|---|---|---|
| Stuart T0 360, 18@45 / 20 | 24 -> 15 hits, 17 s, pen | 30 -> 12 hits, 14 s | 58 -> 6 hits, 22 s, pen | 72, 5 hits, 18 s |
| Pz II T0 360, 25@10 / 15 | same as Stuart (17 s) | 14 s | 22 s | 18 s |
| Pz III T1 450, 34@15 / 30 | 24 -> 19 hits, 22 s | 15 hits, 18 s | 28 s | 22 s |
| Crusader T1 450, 32@25 / 25 | 22 s | 18 s | 28 s | 22 s |
| Matilda II T1 580, 54@10 / 50 | 22 -> 26 hits, 30 s | 19 hits, 23 s | 45 s (partial 45/hit) | 29 s |
| Pz IV G T2 540, 54@9 / 30 | 24 -> 23 hits, 27 s | 18 hits, 21 s | 38 s* | 26 s |
| M4 Sherman T2 540, 34@56 / 38 | 24 -> 23 hits, 27 s (30 deg: same) | 21 s | 44 s* (30 deg: 77 s) | 26 s |
| Churchill T2 720, 102@0 / 76 | 22 -> 33 hits, 39 s | 24 hits, 28 s | **529 s** (5 per hit, chip) | 143 s |
| Tiger I T3 860, 109@9 / 60 | 21 -> 41 hits, 47 s (**pens**) | 29 hits, 34 s | **632 s** (chip, 150 hits) | 51 s |
| Pershing T3 810, 76@46 / 60 | 21 -> 38 hits, 45 s | 27 hits, 32 s | 596 s | 48 s |
| Panther T3 680, 60@55 / 42 | 23 -> 30 hits, 34 s | 23 hits, 27 s | 444 s | 33 s |
| Comet T3 680, 75@0 / 30 | 24 -> 29 hits, 34 s | 23 hits, 27 s | 157 s | 33 s |

(Everything "pens" for the proposal: the pen is 150 vs eff 20-110 mm. "Bounces" only by the class ricochet chance, heavy ~12 % / medium ~8 % of front hits.
No geometric bounce: needs > 70 deg and pen < 3 x armour.) Side hits are 20 % harder ("hits by face") but structures do not lead a moving target
(`UnitFire` aims at the target's current position, shell 450 m/s), so a moving tank is hit less than the 85 % used here.

### 2b. A tank alone vs the pillbox (static at 40 m, shooting all the time; dmg after `tank_damage_mult`)
| tank | per hit prop. | DPS prop. (90 % hit) | alone, ideal | duel: pillbox hp left when the tank dies | today's pillbox: per hit / result |
|---|---|---|---|---|---|
| Stuart / Pz II (T0, pen 38-40) | 2.5 / 1.0 (chip) | 1 | 25 min | 99 %, tank dead at 18 s | 10 / 135 s, tank dies 18 s, left 86 % |
| Pz III / Crusader / Matilda (T1, pen 42-45) | 2-3 (chip) | 1 | 20+ min | 98-99 %, dead 21-33 s | 14-26; Matilda wins 15 %, others left 49-68 % |
| Pz IV G stock HE (T2, pen 55) | 35 (partial) | 7 | 200 s | 86 %, dead 28 s | 99 / **falls in 24 s, 98 %** |
| M4 / Churchill (T2, pen 80) | 50 | 15.5 | 97 s | 72 % / 60 %, dead 29 / 46 s | 100 / **falls 16 s, 100 %** |
| Tiger I (T3, pen 135) | 80 | 19.5 | 77 s | **38 %**, dead 50 s | 160 / **falls 13 s, 100 %** |
| Pershing / Panther / Comet (T3) | 68-75 | 15-20 | 78-98 s | 54-55 %, dead 36-47 s | **falls 13-16 s** |

So: tier 0-2 lose clearly (T0/T1 cannot dent it, a lone T2 takes 15-40 %); a lone Tiger takes ~60 % and dies (a repair-kit / fountain trip makes it a slow grind:
structures do not heal). Today's pillbox: any lone tier 2/3 kills it in 13-26 s.

### 2c. Waves (units from `data/units`, composition `rules/match.json`: car + 2 half-tracks, + AT half-track every 3rd wave, +1 half-track per 300 s, max +3)
**Wave guns vs armour 70** (`Armour.resolve`): Sd.Kfz 222 (20 mm, pen 26) and M8 (37 mm, pen 48): chip (x0.1) = 2 / 4 per shot; MG half-tracks (pen 14, dmg 4): chip -> 0.4 -> **0 damage** (rounds to 0; also vs 60).
Only the **AT half-tracks** (German 251/22: pen 110, 100 dmg / 4 s; Allied T48: pen 86, 80 dmg / 3 s, both deploy 3 s) hurt it, ~25 dps for the few seconds they live.
Today's armour 60: M8 (r 0.8) does 28 per shot = 14 dps, German car chip. Super waves (x1.5 damage) give MGs 1 damage per shot: negligible.
The pillbox picks **wave vehicles first** (nearest), then bunkers, HQ, and tanks only when no wave vehicle is in range (`WaveBrain._pick`, every 0.5 s), so a wave is a shield for the tanks behind it.

Time for the pillbox to fall (model, 60 seeds; "left" = pillbox hp when the attackers are dead or the run ends at 400 s). Pillbox kills of the wave in brackets.

| attackers | proposed (hp 1500, a70, x0.5) | today (hp 500) |
|---|---|---|
| German wave #1 (car+2 HT) | no, 99 % left (wave dead: 3/3) | no, 97 % left |
| German wave #3 (+AT) / @min5 / @min10 | no: 63 / 53 / 41 % left (all dead) | falls in 29-32 s, kills 2.3 of 4 |
| Allied wave #1 / #3 (+AT) / @min5 / @min10 | no: 92 / 55 / 42 / 29 % left | #1 no (31 % left); falls 21-22 s, kills 1-1.5 of 4-6 |
| German stream (8 waves, 30 s apart, @min4) alone | 83 % fall, ~170 s (kills 19 of 26) | falls 88 s |
| Allied stream alone | falls 147 s (kills 15 of 26) | falls 44 s |
| **wave + 2 tanks** G wave @min5+AT + Pz III + Pz IV G | 43 % fall, ~80 s, loses 1.5 tanks (T1 gun only chips: the Pz IV carries it) | falls 14 s |
| G wave @min5+AT + 2x Pz IV G (T2) | 100 %, **56 s**, 0 tanks lost | ~15 s |
| A wave #3 (+AT) + Crusader + M4 | 100 %, **51 s**, 0.3 tanks lost (kills 4/4 of the wave) | 10 s |
| A wave @min5+AT + Crusader + M4 | 100 %, **40 s**, 0 tanks | 10 s |
| any wave #1 + T1 + T2 (no AT) | falls 22 % (Allies, 80 s, 1.8 tanks lost) / no (Germans, 58 % left, 2 tanks lost) | falls 10-18 s |
| G stream@4 + 2 Pz III (T1) | 100 %, 149 s | 39 s |
| A stream@4 + Crusader + Matilda (T1) | 100 %, 116 s | 16 s |
| G stream@4 + 3x Pz IV G | 100 %, 66 s | 7 s |
| A stream@4 + M4, M4, Churchill | 100 %, 30 s | 5 s |
| tanks only: 2 T2 (Pz IV G + M4) | no, both dead, 30 % left | falls 11 s |
| tanks only: 4 T2 | falls 36 s, loses ~1 | 5 s |
| tanks only: 5 T3 | falls 17 s, loses 0 | 3 s |

Reading: one wave never takes it early (wave #1 has no AT: the pillbox kills the whole wave and keeps 92-99 %); grown/late wave with AT leaves it at 30-40 %;
**wave + 2 T2 tanks 40-56 s; a stream of waves + T1 tanks 2-2.5 min; stream + 3 T2 30-66 s**; a T3 squad is a 17-s speed bump (late game it should be). The pillbox kills a
whole wave (3-6 vehicles) in ~30-40 s and one lone tank in 17-50 s. A lone tank dies first in every 1v1 shown (2b).

### 2d. When does the first front pillbox fall in a bot match (analytic + real timing)
From the 4 batch matches on live lanes_03 (5v5, normal, seeds 11-14, all four won by the Allies, so Allied wave strength dominates; n=4 is a sample, not statistics):
- first shot 83-94 s, first wave-vehicle hit 83-94 s, first tank-on-tank hit 115-136 s (wave front meets near the centre, the bots hold behind it: `lead_early_m 0` until 360 s).
- tier 1 reached: 142-286 s (median 183 s, 24 purchases); first T2 of a team 188-264 s (3.1-4.4 min), T2 median 357 s (6 min, n=33); tier 3: 476-552 s (first at ~8 min, n=5).
- waves: the Allied waves win their lanes from ~min 2-3 (waves alive 22-30 vs 0-4 for Germany at min 3-5); the loser's waves are gone by min 4-6.
- today bots capture a depot at 2.0-4.5 min (nothing gates it) and the depot pillbox is never shot (0-1 structure kills per match); the HQ falls at 8.5-10.4 min.

Estimate for v2 (front pillbox ~95 m past the centre, ~480 m of lane from the spawn, car 9 m/s, half-tracks 7.5): first waves reach the centre ~85-95 s, the enemy front pillbox ~100-110 s.
The side that wins the centre (2-3 min) brings a wave stream to the pillbox by ~3-3.5 min; a stream alone needs 2.5-3 min (-> 5.5-6.5 min, Allies faster, Germany 8+), with 2 T2 tanks 40-60 s after they arrive (first T2 at 3.1-4.4 min,
mass T2 at ~5-6 min) and the bots must first group (push rule: >= 3 alive and +2) and be taught to attack it (4). Expected **first fall at ~6-8 min (median ~6.5-7), range 5-10**;
Allied-dominant matches are the early side (risk of 5-6 min), German-dominant the late. Knobs, in order: `hp` 1500 -> 2000 (+30-40 % on every time above: stream alone ~180 s,
wave + 2 T2 60-90 s; first fall ~+1 min) or `tank_damage_mult` 0.5 -> 0.4. T3 squads bring it down in 20-30 s from min ~8, so late it never stalls the match.
Needs a real batch with the AI change to confirm (this is the unknown).

## 3. Why numbers differ from the brief's sketch (data findings)
1. Wave units are nearly harmless to a 60 mm plate: only AT half-tracks and the Allied M8 matter; the German armoured car and every MG half-track do ~0. Allies have the better anti-structure waves (M8: 4 of 4 batch matches won by the Allies, 16-20 German deaths vs 4-8). Armour 70 evens the armoured cars (both chip) but leaves a 25 dps AT half-track as the only wave weapon (every 3rd wave). If David wants waves to matter more, lower armour, not raise damage: armour 60 = M8 14 dps and Allied waves ~50 % faster; armour 50 = German car chip, M8 19 dps. A German armoured car with pen ~40 would fix the asymmetry in the wave data (separate decision, not part of this proposal).
2. Today's pillbox (pen 52) does 5 damage to a Tiger/Pershing/Churchill front (chip) and dies to any lone T2/T3 in 13-24 s.

## 4. Sim facts for the implementation
- **Where `tank_damage_mult` applies**: `Shells._damage_unit` (shells.gd ~l.525): `base_damage = gun.base_damage(ammo) * shell.damage_mult`. Add there, before `Armour.resolve`: `if u.is_structure() and shell.owner >= 0: base_damage *= u.def.tank_damage_mult` (`shell.owner` >= 0 = a tank's shell; unit shells have `owner` -1, `owner_unit` >= 0). One place for direct hits (`_structure_hit`) and splash. Read `d.get("tank_damage_mult", 1.0)` in `UnitDef.from_dict`; validator: float in (0, 1], only on structures; README row; mirror in `ShotPreview._unit_result` (HUD number) and `BotUnitGun.structure_hit_damage` (see below). Rounding: damage is `roundi(base * curve * face)`, so chip x0.5 gives 1-2 hp, fine.
- **Which shells count as "tank shells"**: everything from `Gun.fire` (tanks, incl. a deployed howitzer's splash, ADR 0051: `_splash` -> `_damage_unit`, same function). Wave vehicles (half-tracks, armoured cars, AT half-tracks) fire through `UnitFire` (`owner` -1): full damage, also with super-wave `damage_mult`. No call-in / artillery call-in data or code exists in `sim/` (grep: none); abilities spawn no damaging shell (smoke shells do no damage). So the key hits exactly tanks (and howitzers).
- **Structure hit rule**: always the unit's `front` plate, `h` = 0 (square), flat, no slope: no ricochet, no overmatch, no angle, face multiplier 1.0, pen spread +-10 % still drawn. Damage = `curve(pen/armour)`: r >= 1 full, 0.7-1 partial, < 0.7 chip x0.1. Roof/side/rear plates of a structure are unused (set all four equal).
- **Structure targeting** (`WaveBrain._pick`, every `think_s` 0.5 s, re-picked each time, not sticky): visible enemy wave vehicles (nearest, centre to centre, range to the near side, arc) > bunkers > HQ (only if damageable) > tanks (nearest). Sees what its team sees. Aims at the target's current position (no lead): crossing tanks are hit less than the 85 % in the model. `UnitFire` fires when aimed within 3 deg (traverse 60 dps is fine).
- **Bots today**: they shoot a pillbox only as a low priority extra (`unit_priority`: ... bunker, hq) when no tank is in range and `BotUnitGun.hurts` (one hit >= `struct_min_dmg_frac` 0.25 of the gun's base damage, computed WITHOUT `tank_damage_mult`; add the mult to neither side or divide it out, or partial hits r < 0.8 x 0.5 drop below 25 % and the bots stop shooting). `_assault_target` only picks bunkers within `hq_guard_radius_m` 90 of the enemy HQ, and `_objective_goal` only knows the depot bunker: **no bot ever moves to a front pillbox**. AI work needed (separate from data): gate depot CAPTURE on "no front pillbox alive on the enemy half", add an ASSAULT target = nearest living enemy front pillbox (stand-off `struct_stand_m` 32, inside the 50 m range of the pillbox, outside the tank's own 45-50), and count it in the push rule.
- **Depot pillbox slot**: `MatchWorld` gives a depot "the nearest free bunker of its team within `bunker_max_m` 60"; the pillbox only flips with `Depots._flip` via `d.bunker_unit`. A front pillbox with its own label (`Front pillbox` -> `front_pillbox` in `structures.labels`) that is > 60 m from every depot (or farther than the depot's own pillbox) is never attached to a depot, so it never flips: "dead = gone" needs no sim change. Rubble of a dead structure keeps its obstacle (stops shells).
- **Gold**: `wave_gold` is by unit `kind`; a front pillbox is `bunker` -> 525 (x3.5 draft already in), split among the killing side's tanks within 60 m. 4 per side = 2100 gold per team to destroy them all. If it should pay differently, a new kind is needed (UnitDef kinds are fixed).
- Validator: gun `max_range_m` <= `sight_m` <= 50 (`vision.default_m`): 50 / 50 ok. Structure weapon `arc_deg` 360, `deploy_s` 0, the shape is informational (the hit is the map obstacle of the same id: add obstacles named like the objectives).

## 5. Questions for David
1. **Depot pillbox**: leave as is (recommended: hp 500 / pen 52, the front gate protects the depot; the capture is only 10 s). Optional: pen 52 -> 80 so it can at least hurt T2 fronts (today 5 per hit vs Tiger) and give it the `tank_damage_mult` 0.5 only if it should be a second layer.
2. **Armour 70 vs 60**: 70 = only AT half-tracks hurt it (waves matter little, tier 0-1 tank guns do nothing, so "T2 or a gun upgrade" is the entry ticket); 60 = M8 / Allied waves also count. My recommendation 70.
3. hp 1500 (as proposed) or 2000 if the first batch falls it before ~6 min?
4. German armoured car (pen 26) and every half-track MG cannot hurt any structure: intended?
