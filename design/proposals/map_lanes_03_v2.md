# Proposal: lanes_03 v2 (front line, forest blocks, true tree hit boxes)

- Task: `lanes03-v2-proposal`, proposal stage (branch `task/lanes03-v2-proposal`, not merged). Nothing live changes:
  `data/maps/lanes_03.json`, `sim/`, `data/units`, `data/rules` and the view are untouched.
- Goal: the map that becomes the Match default, after David approves this plan.
- Builds on [ADR 0055](../decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md) (heal point, two lanes, ways around)
  and [ADR 0056](../decisions/0056-fair-mirrored-skeleton-per-side-map-detail.md) (mirrored skeleton, per-side detail, fairness check);
  the first version is [map_lanes_rework](map_lanes_rework.md) option A.
- David's copy: `review/lanes03_v2_2026-12-07/` (01 compare, 02 plan, 03 tree hit box, 04 pillbox stats, README with his questions).
  Committed copies: [01_compare.png](maps/lanes_03v2_01_compare.png), [02_plan_v2.png](maps/lanes_03v2_02_plan_v2.png),
  [03_tree_hitbox.png](maps/lanes_03v2_03_tree_hitbox.png), [pillbox stats](maps/lanes_03v2_pillbox_stats.md).
- Candidate: [lanes_03v2.json](maps/lanes_03v2.json) + [lanes_03v2.plan.json](maps/lanes_03v2.plan.json) (forest blocks, front line,
  flank-track options, clearings, gate coverage); numbers in [numbers.json](maps/numbers.json) (`lanes_03v2`).
  Generator `tools/maps/lanes_03v2.py` (+ `lanes_v2_lib.py`, renders `render_v2.py`; see [tools/maps](../../tools/maps/README.md)).
  It passes the generator checks, the plan checks, the 10 % fairness check and the data validator (on a scratch copy of `data/`).
  The live `lanes_03` output stays byte-identical.

## David's feedback (2026-12-06/07)
1. Trees are hard to drive round: the hit box (4 x 4 m at a random heading) is much bigger than the drawn tree; hedgerow gaps are narrower than a tank.
2. A pillbox front line, 4-5 per side, forward of the depots; a depot can be captured only after its half's front pillboxes are dead; they never flip.
3. Pillboxes must stop early pushes: more hp, less damage from tank shells, faster fire with high pen.
4. Density between today's islands and the Battle Tanks W3 map: narrow streets, forest blocks, clearings with a purpose, no big empty fields.
5. The map may be bigger.

## What v2 changes

| | lanes_03 today | v2 proposal |
|---|---|---|
| size, lane length | 770 x 380 m, 763 m | **900 x 460 m**, 904 m |
| lanes apart (depots / centre) | 244 / 140 m | 292 / 160 m |
| streets between islands | 20-22 m | **14.8 min / 18.3 mean** |
| tree hit box | 4 x 4 m, random heading | **2 x 2 m, axis-aligned** |
| woods | single trees, copses, staggered hedgerows | **64 forest blocks** (332 convex parts, 20 % of the map, ~1980 visual trees) + 110 lone trees |
| cliff islands | 18 | 27 (6 % of the map) |
| clearings with a purpose | ruin clearing, pond pocket | **18** (9 per half: ruin, wreck field, cover yard, farm) |
| largest open circle (outside lanes, rings, bases, tracks) | (open fields) | 26.4 m (target 25, fail 30) |
| pillboxes per team | 2 depot pillboxes | 2 depot + **4 front** |
| flank tracks | open farmland paths | 17 m forest paths, sealed by forest strips, open at the lane mouths |

Drive numbers (medium 10 m/s, heavy 6.5 m/s; both teams equal, crossing within the 10 % check):

| | today | v2 |
|---|---|---|
| spawn -> own depot | 229 m, 23 s | 265 m, 26 s |
| depot -> centre | 152 m | 187 m |
| spawn -> centre (medium / heavy) | 38 / 59 s | 45 / 70 s |
| heal round trip from the centre / from the depot | 86 / 56 s | 101 / 63 s |
| crossing lane to lane, best / mean | 13 / 19 s | 16-17 / 22-23 s |
| spawn -> own front pillboxes | - | 226 m (inner gates), 277-282 m (lane) |
| enemy spawn -> each front pillbox | - | 483-487 m |

Why the size: the front line needs room between depot and centre (depot |x| 170, front pillboxes |x| 108-125, centre 0), and the
narrower streets and forest make the paths wind. The cost is +7 s to the centre (+18 %) and +15 s on the heal trip from the centre;
spawn -> depot stays within 3 s of today. A smaller map would put the front line inside the depot's own fight (< 60 m) or squeeze the
inner area.

## Trees ([03_tree_hitbox.png](maps/lanes_03v2_03_tree_hitbox.png))
- Measured kit trees (`assets/models/world/tree_*.glb`): trunk 0.6 m (poplar) to 2.2-2.5 m at the root flare (oak, pine); canopy
  radius 1.5-2.75 m starting 1.6-5.9 m up (above a hull; turrets are 2.5-3 m high).
- **Lone tree hit box 2.0 x 2.0 m, axis-aligned** (the root flare a hull touches); today's 4 x 4 m box reaches 2.8 m at a corner.
- **Gap rule** (generator check): between a tree / hedge / forest obstacle and any other obstacle a gap is either closed (< 2 m) or
  passable (>= 6.2 m = widest hull, Tiger I 3.7 m, + 2.5 m). 0 violations in v2. Today's sample area has 22 gaps under 4.2 m.
- **Forest block** = one convex polygon (or a few convex parts sharing edges, one group), `high`, 10 m, filled with visual trees >= 1 m
  inside the edge. It blocks tanks and shells like a cliff island but reads as wood.

## Front line ([02_plan_v2.png](maps/lanes_03v2_02_plan_v2.png))
- 4 front pillboxes per team (skeleton, point-mirrored): beside each wave lane (about 20 m off the lane at |x| 108) and in each inner
  gate of the island band (|x| 125, gates 15-16 m wide). The band of islands and forest at |x| ~100-125 has no other way through.
- North line (lane + inner gate) gates the team's north depot, south line its south depot. Each front pillbox is > 60 m from every own
  depot, so the depot pairing (`bunker_max_m` 60) never picks it and it never flips.
- Gate coverage check (3 m drive grid): with 40 m discs round a half's front pillboxes blocked, the centre reaches that half's depot
  only through the flank-track corridor; with the corridor blocked too, not at all.
- **Flank tracks stay ungated** in the default (sneak routes for harassment; the capture rule, not a wall, gates the depot).
  `front_line_option` in the sidecar marks where a 5th / 6th pillbox per team would stand (one per flank track; a 7 m niche in the forest wall).
- The depot keeps its own pillbox (31 m from the depot in v2), which flips on capture as today. The HQ rule is unchanged.

## Pillbox stats ([full table and worked numbers](maps/lanes_03v2_pillbox_stats.md))
New unit `front_pillbox` (kind `bunker`, label `Front pillbox`); the depot pillbox stays as is (question for David).

| | pillbox today | front_pillbox proposed |
|---|---|---|
| hp | 500 | 1500 |
| armour (all faces) | 60 | 70 |
| reload / damage / pen | 3.0 s / 60 / 52 | 1.0 s / 25 / 150 |
| range / sight | 45 / 50 m | 50 / 50 m |
| `tank_damage_mult` (new) | (1.0) | 0.5 |
| DPS vs a Tiger front | 1.7 | ~21 |

- Pillbox kills a tank (front face, 85 % hits): T0 17 s, T1 22-30 s, T2 27-39 s, T3 34-47 s (today: T0-T2 22-45 s, T3 and Churchill
  150-630 s: chip only).
- A lone tank vs the front pillbox: T0-T1 do chip only and die (pillbox 98-99 % left), T2 dies at 60-86 % left, a Tiger dies at 38 % left.
  Today any lone T2 / T3 kills a pillbox in 13-26 s: the early-push problem.
- One wave alone never kills it (wave 1: 92-99 % left; grown wave with an AT half-track: 29-63 % left); a grown wave + 2 T2 tanks: 40-56 s;
  a wave stream + 2 T1: 2-2.5 min; 4 T2 tanks alone: 36 s; 5 T3: 17 s.
- Estimated first fall in a 5v5 bot match: **about 6-8 min** (range 5-10), from 4 live lanes_03 matches (first T2 at 3.1-4.4 min) and
  the model; needs the bot change below and a batch to confirm.
- Watch-out: against armour 70 only the AT half-tracks (every 3rd wave) and the M8 hurt it; MG half-tracks and the German armoured car
  do ~0. Waves mostly *shield* the tanks (the pillbox shoots wave vehicles first). If waves should do more of the work, armour 60 (or
  50) is the lever (question for David).

## What the live implementation would need
1. **Sim gating rule** (`sim/units/depots.gd`, spec [progression](../specs/progression.md) "Depots / HQ"): an enemy cannot capture a
   depot while a front pillbox of the owner in the same half lives. The map links each front pillbox to the depot it gates: a new
   optional objective key, e.g. `gates: "depot_w_n"` on the `bunker` objective (validator: an existing depot of the same team; such a bunker is
   never paired with a depot). The capture ring shows "locked" (events: `capture_blocked {depot, by}` or a `locked` state on
   `capture_progress`); bots and the HUD read it. Tests: capture refused while a gate pillbox lives, allowed after; never flips; determinism.
2. **`tank_damage_mult`** on `data/units/<id>.json` (float in (0, 1], structures only; `UnitDef.from_dict`, validator, data/README),
   applied in `Shells._damage_unit` when `shell.owner >= 0` (tank shells incl. howitzer splash; wave shells unchanged); mirrored in
   `ShotPreview` (HUD numbers) and not in `BotUnitGun.hurts` (else partial hits fall under `struct_min_dmg_frac`). Tests: tank vs wave
   shell damage on a structure, splash.
3. **`data/units/front_pillbox.json`** + `rules/match.json structures.labels["Front pillbox"]` (estimated numbers above).
4. **Bot siege order** (`sim/ai/`, spec [ai_and_balance](../specs/ai_and_balance.md) "Match brain"): today no bot ever goes for a front
   pillbox (`_assault_target` only looks within 90 m of the enemy HQ, `_objective_goal` only knows the depot bunker). Needed: when the
   enemy depot of a lane is locked, the push target is the nearest living enemy front pillbox of that half (stand-off inside its 50 m
   range, behind the own wave), counted in the push rule (>= 3 alive and +2); T0-T1 guns that only chip do not volunteer. Defenders:
   return to a front pillbox under attack like a depot. Then a `balancer` batch (40+ runs) for the first-fall time (target 6-10 min).
5. **Forest-block view** (`game/view/`, `data/view/world.json`): a new obstacle look `forest` (data/README enum + validator) drawn as
   the forest-floor decal on the polygon + MultiMesh kit trees inside (positions from the generator via a `trees` list on the obstacle
   or seeded fill in the view), edge trees denser, fair-view fade as for single trees. The kit tree rule scales a tree to its obstacle
   footprint, so a 2 m box would draw half-size trees: lone trees need a fixed scale (e.g. `scale_from: "fixed"`).
6. **Generator**: move `lanes_03v2.py` into `gen_maps.py` (as `build_lanes_03` v2 or a new id), write `forest` looks and `gates` keys,
   the new checks (front line, gate coverage, tree gaps, street gaps, open circle, clearings) in `tools/maps/README.md`, the GUT
   symmetry / fairness test updated for the new skeleton items (front pillboxes, pocket ruins).
7. **Look**: wreck placeholders (low `tank_traps` boxes today) need a wreck prop or look; the cliff / ground look study runs separately.
8. **Docs**: GDD map row, ADR for the front-line rule and `tank_damage_mult`, Match default switch (`view` / setup default map).

## Open questions (for David)
Listed in `review/lanes03_v2_2026-12-07/README.md`.

## Deviations and leftovers
- Largest open circle 26.4 m, above the 25 m target (below the 30 m fail line): spots hugging the lanes where lane and route clearance
  leave no room for a forest block.
- Route / opening centre-line clearance 5.5 m (brief: 6 m): the pillbox at each inner gate and the cliffs beside it pinch the route by
  0.1-0.5 m; the gaps themselves are >= 14.8 m.
- The depot pillbox stands 31 m from its depot (was 36 m) so the flank-track forest wall fits behind it.
- Two small ruins per depot pocket were added to the skeleton so high cover at the depots stays equal per team.
- The west half has no farm clearing (no cell big enough); the east has one.
- Only 2 closed hedgerows and 3 copses fit (the pockets are tight); 90 trees stand 1-2 m off forest edges (closed gaps).
