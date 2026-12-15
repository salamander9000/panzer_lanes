# Proposal: lanes_03 v2 (front line, forest blocks, winding flank tracks, structure scaling)

- Task: `lanes03-v2-proposal`, proposal stage, round 2 (branch `task/lanes03-v2-proposal`, not merged). Nothing live changes:
  `data/maps/lanes_03.json`, `sim/`, `data/units`, `data/rules` and the view are untouched.
- **Plan (David 2026-12-08): when built, v2 replaces `lanes_03` under the same name and becomes the Match default.**
- Builds on [ADR 0055](../decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md) (heal point, two lanes, ways around)
  and [ADR 0056](../decisions/0056-fair-mirrored-skeleton-per-side-map-detail.md) (mirrored skeleton, per-side detail, fairness check).
  The first version is [map_lanes_rework](map_lanes_rework.md) option A.
- David's copy: `review/lanes03_v2_2026-12-07/` (README with his questions, 01 compare, 02 plan, 03 tree hit box, 04 pillbox stats, 05 flank track).
  Committed copies: [compare](maps/lanes_03v2_01_compare.png), [plan](maps/lanes_03v2_02_plan_v2.png),
  [tree hit box](maps/lanes_03v2_03_tree_hitbox.png), [flank track](maps/lanes_03v2_05_flank_track.png),
  [structure stats and scaling](maps/lanes_03v2_pillbox_stats.md).
- Candidate: [lanes_03v2.json](maps/lanes_03v2.json) + [lanes_03v2.plan.json](maps/lanes_03v2.plan.json) (forest blocks, front line,
  clearings, gate coverage, sight lines). Numbers are in [numbers.json](maps/numbers.json) under `lanes_03v2`.
  - Generator: `tools/maps/lanes_03v2.py`, with `lanes_v2_lib.py` and `lanes_v2_track.py`; renders come from `render_v2.py`
    (see [tools/maps](../../tools/maps/README.md)).
  - The data validator passes on a scratch copy of `data/` with the candidate added.
  - The live `lanes_03` output stays byte-identical.

## David's feedback
- 2026-12-06/07:
  - Trees are hard to drive round: the hit box (4 x 4 m, random heading) is far bigger than the drawn tree.
  - A pillbox front line forward of the depots should gate depot capture.
  - Pillboxes must stop early pushes.
  - Density should sit between today's islands and the Battle Tanks W3 map.
  - The map may be bigger.
- 2026-12-08:
  - Close the dead corners behind the HQs.
  - Flank tracks must not be one straight tube: bends, loops, pockets, side exits, and a sight-line limit.
  - Front pillbox: dmg 50 / reload 2 s / pen ~150 / armour 60 / hp 1500 / tank shells x0.5, gold as a bunker; the depot pillbox stays as today.
  - All three structure kinds scale over match time.
  - v2 replaces lanes_03.

## What v2 changes

| | lanes_03 today | v2 round 2 |
|---|---|---|
| size, lane length | 770 x 380 m, 763 m | **900 x 460 m**, 904 m |
| lanes apart (depots / centre) | 244 / 140 m | 292 / 160 m |
| streets between islands | 20-22 m | **14.1 min / 17.9 mean** |
| tree hit box | 4 x 4 m, random heading | **2 x 2 m, axis-aligned** |
| woods | single trees, copses, staggered hedgerows | **forest blocks** (30 % of the map) + 81 lone trees |
| corners behind the HQs | farmland, wreck field, ruin, farm (no purpose) | **closed: one forest block per corner** (the map frame) |
| cliff islands | 18 | 19 + rock outcrops that break long street sight lines |
| clearings with a purpose | ruin clearing, pond pocket | **17** (8 west / 9 east: ruin, wreck field, cover yard, farm); some are reached by a flank-track side exit |
| largest open circle | (open fields) | 25.5 m (target 25, fail 30) |
| pillboxes per team | 2 depot pillboxes | 2 depot + **4 front** |
| flank tracks | open farmland paths, 343 m straight sight | **1048 m winding forest path**: 14-35 m wide, bends about every 50-80 m, 3 loops, 7 pockets with cover, 2 side exits; **longest straight sight 68 m** |

Drive numbers (medium 10 m/s, heavy 6.5 m/s). Both teams get the same numbers except the crossing, which passes the 10 % check:

| | today | v2 |
|---|---|---|
| spawn -> own depot | 229 m, 23 s | 265 m, 26 s |
| depot -> centre | 152 m | 187 m |
| spawn -> centre (medium / heavy) | 38 / 59 s | 45 / 70 s |
| heal round trip from the centre / from the depot | 86 / 56 s | 101 / 63 s |
| crossing lane to lane, best / mean | 13 / 19 s | 18 / 24-25 s |
| flank track, lane mouth to lane mouth | ~735 m | 1048 m, 105 s |
| spawn -> own front pillboxes | - | 233-245 m (inner gates), 280-286 m (lane) |
| enemy spawn -> each front pillbox | - | 484-497 m |

**Why the size.**
- The front line needs room between depot and centre: depots at |x| 170, front pillboxes at |x| 108-125, the centre at 0.
- Narrow streets and forest make the paths wind.
- The cost: +7 s to the centre (+18 %) and +15 s on the heal trip from the centre.
- Closing the HQ corners frees only about 11 m of dead space beyond the heal horseshoe, so a shorter map gains nothing: the bounds stay 900 x 460.

## Trees ([tree hit box](maps/lanes_03v2_03_tree_hitbox.png))
- **The kit trees as measured:**
  - trunk 0.6 m (poplar) to 2.2-2.5 m at the root flare (oak, pine);
  - canopy radius 1.5-2.75 m, starting 1.6-5.9 m above the ground.
- **Lone tree hit box: 2.0 x 2.0 m, axis-aligned.**
- **Gap rule (generator check):** a gap next to a tree, hedge or forest is either closed (< 2 m) or passable (>= 6.2 m = Tiger I 3.7 m + 2.5 m).
- **Forest block:** one convex polygon, or a few convex parts sharing edges. It is `high`, 10 m tall, and filled with visual trees >= 1 m inside the edge.

## Front line ([plan](maps/lanes_03v2_02_plan_v2.png))
- **4 front pillboxes per team** (skeleton, point-mirrored):
  - one beside each wave lane (about 20 m off the lane, |x| 108);
  - one in each inner gate of the island band (|x| 125, gate 15-18 m).
- **Which depot each line gates:** the north line (lane + inner gate) gates the team's north depot; the south line gates the south depot.
- **No pairing or flip:** each front pillbox is > 60 m from every own depot, so the depot pairing (`bunker_max_m` 60) never picks it and it never flips.
- **Gate coverage check:** with 40 m discs blocked round a half's front pillboxes, the only bypass to the depot is the flank-track corridor.
- **Flank tracks stay ungated** (David 2026-12-08: the loops are the answer); the option ghosts are gone.
- **The depot keeps its own pillbox,** 31 m from the depot, which flips on capture as today. The HQ rule is unchanged.

## Flank tracks ([close-up](maps/lanes_03v2_05_flank_track.png))
- **Route:** lane mouth to lane mouth through forest, 1048 m (round 1: 881 m).
- **Shape:** wall teeth about every 26 m and bends every 50-80 m.
- **3 loops:** the path splits round a rock outcrop or a forest block and rejoins; both branches are >= 14 m wide.
- **7 pockets with cover:** ruin wall, rocks, wreck, tree clump.
- **2 side exits** into a cover-yard clearing.
- **The south track** is the 180° rotation of the north one.
- **Sight-line check (new):** the longest straight line between two route points that stays >= 1.5 m clear of every obstacle and within 12 m of the route.
  - It covers flank, loop, street and crossing routes; stretches within 20 m of a lane are exempt.
  - The limit is 70 m.
  - Flank tracks: 68 m (round 1: 343 m).
  - Streets: 26-70.2 m (round 1: 93-207 m).

## Structures ([full tables](maps/lanes_03v2_pillbox_stats.md))

| | front pillbox (new `front_pillbox`) | depot pillbox (`pillbox`, base unchanged) | HQ AT bunker (`at_bunker`) |
|---|---|---|---|
| hp at min 0 -> min 20 | 1500 -> 2400 | 500 -> 1700 | 700 -> 1400 |
| armour (not scaled) | 60 | 60 | 80 |
| reload / damage at min 0 | 2.0 s / 50 | 3.0 s / 60 | 4.5 s / 100 |
| pen at min 0 -> 20 | 150 -> 150 | 52 -> 114 | 110 -> 154 |
| range / sight | 50 / 50 m | 45 / 50 m | 50 / 50 m |
| `tank_damage_mult` (new) | 0.5 | 1.0 | 1.0 |
| gold | 525 (kind `bunker`) | 525 | 525 |
| scaling every 300 s, max 4 steps (hp / dmg / pen %) | 15 / 10 / 0 | **60 / 30 / 30** | 25 / 15 / 10 |

The numbers come from the balancer's fight model of the sim's damage rules plus 6 live lanes_03 bot matches; there are no Godot runs of the new unit yet.
- **Wave damage against armour 60:**
  - MG half-tracks do 0 (super waves: 5/s each).
  - The German armoured car does 2/s; the Allied M8 does 13.6/s.
  - The AT half-tracks do 25-27/s.
- **Typical tanks:** at minute 10, 16 of 20 seats are tier 2; at minute 20, it is 10 tier 2 and 10 tier 3. No tier 4 or 5 exists in the data.
- **Minute 20 results:**
  - Front pillbox: a lone tier 3 takes 20-24 % and dies; wave + 2 T3 kill it in 44-62 s.
  - HQ bunker pair: a lone tank does 0 %; wave + 2 T3 take 41-64 s.
  - Depot pillbox: a lone T3 needs 43-58 s and mostly loses.
- **Why the depot pillbox scales more than the default 15/10/10:** with the default, any lone T2 kills it in about 21-25 s by minute 10.
- **First front pillbox falls at 5.5-7.5 min** (median about 6.3, extremes 4.5-9): at or just under the 6-10 target.
  - The early side is Allied-wave matches (the M8 does 14 dps on armour 60).
  - First knob if a batch shows < 6 min: base hp 1750, then an earlier first step.

### Scaling: data shape and sim rule
- **Data** (on `data/units/<id>.json`, optional, listed in `estimated`): `"scaling": {"every_s": 300, "hp_pct": 15, "damage_pct": 10, "pen_pct": 0, "max_steps": 4}`.
  - Percent of the **base** value, additive per step.
  - Validator: `every_s` > 0, pcts >= 0, `max_steps` int >= 1, only on structure units (`bunker`, `hq`), damage / pen need a weapon.
  - Why on the unit file and not in `rules/match.json`: the three structures need different values, and the unit file already holds hp, weapon and `tank_damage_mult`.
- **Sim** (`Structures.step`, in `Match.step` before `UnitFire`):
  - `every_ticks = roundi(every_s x 30)`; at `tick % every_ticks == 0` each living structure with `scaling` and `step < max_steps` steps up.
  - On a step: `step += 1`; `max_hp = roundi(base x (1 + hp_pct/100 x step))`; `hp` keeps its fraction (at least 1 while alive).
  - `UnitState.damage_mult = 1 + damage_pct/100 x step`: the existing field, copied to its shells.
  - Pen: a new `pen_mult` on the unit, carried to the shell (or a stepped `GunDef` copy with `pen_mult`).
  - Event `structure_stepped {unit, step, max_hp, hp, damage_mult, pen_mult}`.
  - `step`, `max_hp` and `pen_mult` go into the state hash.
  - Deterministic: tick-based, no rng, no clock. Rubble never steps; a flipped depot pillbox keeps its step.
- **View:** the step as a tier pip on the structure marker / HP plate and in the aim readout (e.g. `Pillbox II`); a cue on the step event.
- **Bots / preview:**
  - `BotUnitGun.hurts`, `structure_hit_damage` and `ShotPreview` judge a tank's gun against the structure's plate. Scaling changes neither the gun nor the plate, so they don't need the step.
  - `ShotPreview` applies `tank_damage_mult`; `hurts` compares without it, or bots stop firing at partial hits.

## What the live implementation would need
1. **Sim gating rule** (`sim/units/depots.gd`, spec [progression](../specs/progression.md) "Depots / HQ"):
   - An enemy cannot capture a depot while a front pillbox of the owner in the same half lives.
   - The map links each front pillbox to its depot with a new optional `bunker` objective key `gates: "<depot id>"`. Validator: an existing depot of the same team; such a bunker is never paired with a depot.
   - Capture ring "locked" state or event (`capture_blocked {depot, by}`) for bots and the HUD.
   - Tests: refused while a gate lives, allowed after; never flips; determinism.
2. **`tank_damage_mult`** on structure unit defs:
   - Code: `UnitDef`, validator, data/README.
   - Applied in `Shells._damage_unit` for `shell.owner >= 0` (tank shells incl. howitzer splash), before `Armour.resolve`.
   - Mirrored in `ShotPreview`, not in `BotUnitGun.hurts`.
   - Tests: tank vs wave shell on a structure, splash.
3. **Structure scaling** as above.
   - Tests: the step at the exact tick, the hp fraction kept, the cap, pen and damage applied, hash, determinism.
4. **Data:**
   - `data/units/front_pillbox.json` (stats above, `estimated`);
   - `rules/match.json structures.labels["Front pillbox"]`;
   - `scaling` on `front_pillbox`, `pillbox` and `at_bunker`.
5. **Bot siege order** (`sim/ai/`, spec [ai_and_balance](../specs/ai_and_balance.md) "Match brain"). Today no bot goes for a front pillbox: `_assault_target` only looks within 90 m of the enemy HQ.
   - Needed: while the enemy depot of a half is locked, the push target is the nearest living enemy front pillbox of that half (stand-off inside its 50 m, behind the own wave), counted in the push rule.
   - Tier 0-1 guns that only chip do not volunteer.
   - Defenders return to a front pillbox under attack.
   - Then a `balancer` batch of 40+ runs for the first-fall time (target 6-10 min).
6. **Forest-block view** (`game/view/`, `data/view/world.json`):
   - A new obstacle look `forest` (data/README enum + validator): forest-floor decal + MultiMesh kit trees inside, denser at the edge, fair-view fade.
   - Lone trees need a fixed kit scale: the tree rule scales a tree to its obstacle, so a 2 m box would draw half-size trees.
   - The closed corners are forest blocks too (this also helps B309, the void past the edge).
7. **Generator:**
   - Fold `lanes_03v2.py` into `gen_maps.py` as `build_lanes_03`, writing `data/maps/lanes_03.json` with `forest` looks and `gates` keys.
   - Move the new checks into `run_checks` / `extra_checks`: front line, gate coverage, tree gaps, street gaps, open circle, clearings, sight lines, cover balance.
   - Update the GUT symmetry / fairness test for the new skeleton items (front pillboxes, pocket ruins).
   - Lanes_03 bot starts and `ai/match.json` lane splits re-checked.
8. **Match default:** switch the Match setup default map from lanes_02 to lanes_03.
9. **Look:**
   - Wreck placeholders (low `tank_traps` boxes) need a wreck prop or look.
   - Rock outcrops need the cliff look at 3.5 m.
   - The cliff / ground look study runs separately.
10. **Docs:** GDD map row, an ADR for the front line, `tank_damage_mult` and the scaling, the spec "as built", ROADMAP / STATUS.

## Open questions
Listed in `review/lanes03_v2_2026-12-07/README.md` (section "Still open").

## Deviations and leftovers (round 2)
- **The candidate needs `--force` to write.** The default run (`w=a, e=d`) still fails 4 plan checks by small margins:
  - `street_w_3` sight line 70.2 m vs 70;
  - `street_e_2`, `o_e_n2` and `o_e_s2` pass 2.2-2.4 m from islands `isl_e_n_11` / `isl_e_s_11` near (262, ±74), against the 2.5 m route-line threshold.
  - Fix in the live build: move those two islands a few metres, or search more variants.
- **Thin rock shards:** the breaker rocks that cut the long street sight lines are thin wedges, and the inner area now looks cluttered with shards (see the compare render).
  - Chunkier boulders made the sight lines worse in a quick try.
  - Options for the live build: fewer, bigger outcrops with bent streets, or forest pieces instead of rocks, or a looser street limit (e.g. 90 m) with the 70 m kept for the flank tracks.
- **Route centre-line clearance is 2.5 m** (round 1: 5.5 m). Rocks in the streets leave >= 9 m passages, so the plan line runs close to them.
- **The flank track is +19 % longer than round 1** (1048 vs 881 m), from bending the main route round the rock loops; the brief asked for about +15 %.
- **Largest open circle 25.5 m** (target 25, fail 30).
- **Depot cover balance:** a `balance_cover` step adds a ruin 20-32 m from a depot that has fewer high-cover pieces than the best depot minus 1.
- **Depot pillbox placement:** 31 m from the depot (36 m today); two small ruins per depot pocket are skeleton items.
- **The first front-pillbox fall is estimated at the lower edge (median 6.3 min).** Confirm with a batch once built.

## Update 2026-12-13 (island-villages prototype)
The web of the inner halves was thinned and rounded (the thin rock-finger breakers above are gone; the island-street sight limit is 150 m, the flank tracks keep 70 m), two villages and destructible scenery were added, and the lone-tree gap rule was dropped for trees that break on contact. What changed, what was relaxed and why: [tools/maps/README.md](../../tools/maps/README.md#island-villages-rework-2026-12-13-what-changed-what-was-relaxed); renders: [compare](maps/lanes_03_villages_compare.png), [plan](maps/lanes_03_villages_plan.png). Decision: [ADR 0068](../decisions/0068-destructible-scenery-villages-lanes03.md).
