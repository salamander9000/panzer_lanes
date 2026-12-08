# Data conventions

All numbers of the game live here as JSON, loaded by `sim/data/data_db.gd` (`DataDB`) and checked by
`tools/validate_data.sh`. Why: [ADR 0003](../design/decisions/0003-numbers-in-data-history-then-fun.md).

Test copies: `tests/fixtures/data_valid/` (small fixture set, file count pinned) and `tests/fixtures/data_snapshot/`
(a frozen copy of this folder for the rule tests, [README](../tests/fixtures/data_snapshot/README.md)). A schema change
(new required key, renamed key) updates both; a retune of this folder updates neither. The fixture tank `test_tree`
(`tanks/allies/test_tree.json`, with `guns/test_gun_a.json`'s two `ap` rounds) holds one **full upgrade tree** (3 hull steps, a gun
line with an `upgrade` and an `option`, a round unlock list); tests mutate copies of it
(`tests/unit/test_data_upgrade_tree.gd`).

## Folders (planned)

| Path | What |
|------|------|
| `rules/sim.json` | tick rate, collision, general constants |
| `rules/armour.json` | damage curve, ricochet, overmatch, caps ([tank_combat](../design/specs/tank_combat.md#damage)) |
| `tanks/<side>/<id>.json` | one tank, or one chassis **family** with its `configurations` ([schema](#families-and-configurations)): role, tier, side, nation, mobility, shapes, armour, gun id, price |
| `guns/<id>.json` | reload, shell speed, damage, penetration table, ammo, dispersion |
| `ai/difficulty.json` | bot profiles ([schema](#aidifficultyjson)) |
| `ai/abilities.json`, `ai/builds.json` | when bots use abilities; their crew skill preference per role and the match bots' shop plan ([schema](#abilitiesjson-crewjson-aiabilitiesjson-aibuildsjson)) |
| `ai/match.json` | the match brain of the bots: roles, lanes, distances, times ([schema](#aimatchjson)) |
| `abilities.json`, `crew.json` | the Q / E ability table with statuses, crew levels, XP and skills (roadmap 2.4; [schema](#abilitiesjson-crewjson-aiabilitiesjson-aibuildsjson)) |
| `view/<name>.json` | feel and look numbers of the game layer (camera, controls, HUD, effects, audio, greybox look); the sim never reads them |
| `maps/<id>.json` | obstacles, spawns, lanes, depots, HQs |
| `rosters/<side>.json` | tier -> families (built tank ids, planned families with planned configurations) ([schema](#rosterssidejson)) |
| `units/<id>.json`, `rules/match.json` | wave vehicles and structures, and the match-mode rules (waves, depots, HQ gate, respawn; [schema](#unitsidjson-and-rulesmatchjson-match-core)) |
| `rules/ranges.json` | engagement-range presets (ADR 0043, 0045): the data is the game scale (`short`, factor 1); medium / long multiply sight (`sight_mult`), gun range (`range_mult`), the bots' distances and the ability distances ([schema](#rulesrangesjson-engagement-range-presets)) |
| `rules/skirmish.json`, `ai/skirmish.json` | skirmish mode (ADR 0043): the lane-match layers switched off, fixed respawn, kill score; the skirmish bots ([schema](#rulesskirmishjson-and-aiskirmishjson-skirmish)) |
| `economy.json`, `items.json` | match economy: gold, shop, team caps, inventory items ([schema](#economyjson-and-itemsjson-match-economy), ADR 0036) |
| `modules.json`, `call_ins.json`, `waves.json` | Phase 2-3 |

## Rules

- Units: metres, seconds, m/s, degrees (the sim converts to radians when it builds typed defs; `DataDB` keeps degrees), mm for armour and penetration.
- Every file (or entry) has `"source"`: `"historical"` (with `refs`), `"estimated"`, `"game"` (tuned for fun), or
  lists the estimated keys under `"estimated": [...]`.
- **Game values first** (ADR 0003 amendment, David 2026-11-30): balance, fun and readability before history. Game
  armour is a simplified effective value: rounded, may be lower than the real plate to stand in for weak spots, the
  same across similar faces. Expect every value to be tuned again by batches and play.
- **History next to game values**: where a game value differs from history, keep the real one under `historical`:

```json
{
  "id": "pz4h",
  "name": "Panzer IV Ausf. H",
  "side": "germany", "nation": "germany", "role": "medium", "tier": 2,
  "armour": {"front": {"mm": 80, "slope_deg": 9}, "side": {"mm": 30, "slope_deg": 5}, "rear": {"mm": 20, "slope_deg": 10}, "roof_mm": 12},
  "historical": {
    "armour": {
      "hull":   {"front": {"mm": 80, "slope_deg": 9}, "side": {"mm": 30, "slope_deg": 0}, "rear": {"mm": 20, "slope_deg": 10}, "roof_mm": 12},
      "turret": {"front": {"mm": 50, "slope_deg": 10}, "side": {"mm": 30, "slope_deg": 25}, "rear": {"mm": 30, "slope_deg": 15}, "roof_mm": 10}
    },
    "max_speed_kmh": 38
  },
  "source": "historical",
  "refs": ["<source>"],
  "estimated": ["armour"]
}
```

  (Values in this example are illustrative, not checked; the historian fills the real ones. **One armour set per
  tank** ([ADR 0023](../design/decisions/0023-one-armour-set-per-tank.md)): `armour` is a game blend of hull and turret,
  used for both; the real hull and turret plates stay under `historical.armour`.)
- Full key lists per file: [Schemas](#schemas-phase-1) below.
- Penetration tables are keyed by **game** distance in metres; the historical table and the `range_scale` used to
  map it stay in `historical` ([tank_combat](../design/specs/tank_combat.md#data-mapping-from-history)).
- Ids: lowercase snake case, unique per folder; references by id are checked by the validator.
- No comments in JSON; explanations go in a `"note"` field or the spec.
- A historical baseline exists in hotf: `/data/hotf/data/weapons/guns.json` (pen tables by real distance vs 30 deg
  plates) and `/data/hotf/data/units/` (`armor_mm` with `slope_deg`). Copy with their refs.

## Schemas (Phase 1)

The contract between `DataDB`, the validator, the historian and the sim. Every file also has `id` (= file name
without `.json`), `source`, and optionally `refs`, `estimated`, `historical`, `note`. Units in the key names
(`_m`, `_mps`, `_mps2`, `_dps`, `_deg`, `_s`, `_mm`). "req" = required, the validator fails without it. Changing a
key means changing this table, the validator and its users in the same commit.

### `rules/sim.json`

| Key | Type | Meaning |
|---|---|---|
| `tick_hz` (req) | int | sim ticks per second (30) |
| `collision.speed_keep_mult` (req) | float 0..1 | speed kept after a push-out against an obstacle |
| `collision.tank_speed_keep_mult` (req) | float 0..1 | same for tank vs tank |
| `collision.mass_push_share` (req) | object `light/medium/heavy` -> float | how much of a tank-vs-tank overlap each mass class takes (normalised per pair) |
| `reverse_steer_inverted_default` (req) | bool | default when a tank does not set it |
| `wreck_lifetime_s` (req) | float | wreck stays as an obstacle as high as its tank (hull + turret) this long (0 = until match end) |
| `shells.aim_hull_frac` (req) | float 0..1 | ([ADR 0015](../design/decisions/0015-hull-is-the-main-target.md)) a shell aims at this fraction of the intended target's hull height (0.5 = hull centre of mass) |
| `shells.aim_snap_m` (req) | float > 0 | the intended target is the enemy tank whose hull centre is nearest the aim point and within this many metres |
| `shells.default_aim_height_m` (req) | float >= 0 | aimed height when no enemy tank is within `aim_snap_m` of the aim point |
| `shells.vertical_dispersion_mult` (req) | float >= 0 | the **elevation error** of a shot is drawn from the gun's dispersion cone (base + bloom) times this and added to the elevation that goes through the aimed point; at the target the shell is off the aimed height by about `distance x tan(angle)` (ADR 0020, the old vertical spread) |
| `ballistics.gravity_mps2` (req) | float > 0 | ([ADR 0020](../design/decisions/0020-ballistic-shells-heat.md)) gravity of every shell; a gun scales it with its `gravity_mult`. 20, estimated (arcade scale; real 9.81) |
| `ballistics.obstacle_height_default_m` (req) | object `low` / `high` -> float > 0 | height (m) of a map obstacle without its own `height_m`: low 1.0, high 6.0, estimated. A shell lower than this inside the footprint hits it |
| `ballistics.default_min_elevation_deg`, `default_max_elevation_deg` (req) | float | gun elevation limits of a gun that sets none (-10 / +20, estimated); strictly inside -90 .. 90, min < max |
| `ballistics.path_margin_m` (req) | float > 0 | a predicted shell path ([`ShotPreview`](../design/specs/tank_combat.md#reticle-aim-line-spread-circle-and-bot-arc-aiming-22-ballistics-part-2)) that ends this many metres (horizontally) before the aim distance still counts as reaching the aim point; used by the HUD aim line and the bots' blocked-path rule. 1.5, estimated |
| `vision.default_m` (req) | float > 0 | ([ADR 0016](../design/decisions/0016-fair-view-vision-range.md)) sight range of a tank without its own `vision_m`: an enemy is seen when its hull centre is within this distance of the viewer's hull centre and a line from the viewer's turret pivot to the enemy's pivot, hull centre or a hull corner crosses no `high` obstacle or wreck (`low` obstacles never block sight); see `sim/world/vision.gd` |
| `movement.standing_speed_mps` (req) | float > 0 | below this speed a tank turns at `turn_dps` (standing) instead of `turn_dps_moving` |

### `rules/armour.json`

Keys of [tank_combat "Damage"](../design/specs/tank_combat.md#damage), all req: `eff_cap_mult`, `ricochet_deg`,
`overmatch_ratio`, `ricochet_damage_mult`, the damage curve ([ADR 0032](../design/decisions/0032-readable-damage-curve-no-hull-down.md))
`damage_curve` (list of `[r, mult]` pairs, `r` = pen / effective armour **strictly descending, the first exactly 1.0**, `mult` in
(0, 1] and never above the one before, linear between the points; below the last point an AP / HEAT hit is a chip), `chip_mult` (**below the last curve mult**); HE (never ricochets, never chips:
`max(curve(r), he_min_mult)`, a pen at `r >= 1`): `he_min_mult` (0..1); the face bonus by angle
([ADR 0006](../design/decisions/0006-armour-faces-damage-curve.md) amendment): `face_bonus_max_angle_deg` (float > 0, at most 90:
`side` / `rear` get their `face_damage_mult` only below this horizontal impact angle, else the `front` value; the roof keeps its bonus
always). Values of 2026-11-30 (all estimated): curve `[1, 1] [0.9, 0.9] [0.8, 0.7] [0.7, 0.4]`, `chip_mult` 0.10, `he_min_mult` 0.30, angle
45, `pen_spread_frac` 0.10. The old `partial_r_min` / `partial_min_mult` / `partial_curve_exp` and the HE keys `he_splash_damage_mult` /
`he_armour_factor` / `he_reference_mm` are gone. Also req:
`heat_ricochet_deg` (float > 0, [ADR 0020](../design/decisions/0020-ballistic-shells-heat.md): the ricochet angle of HEAT,
70 like AP for now; overmatch as AP) and `face_damage_mult` (object `front` / `side` / `rear` / `roof` -> float > 0,
[ADR 0006](../design/decisions/0006-armour-faces-damage-curve.md) amendment: the damage after the armour result is scaled
by the face hit, front 1.0, side 1.2, rear 1.5 (David, ADR 0052), roof 1.15 (estimated); the same for hull and turret). Optional, key default 0 = off (B027
balance knobs; the shipped file has `pen_spread_frac` 0.10, `damage_spread_frac` 0): `pen_spread_frac`, `damage_spread_frac` (float 0..1): while applying a hit the penetration, then the
damage base, is scaled by `1 + uniform(-f, f)`, drawn from the match rng after the hit's other numbers are known (a knob at
0 makes no draw, so a match is byte-identical to one without the key); the face multiplier comes after the damage draw.
`tools/batch.sh --pen-spread / --damage-spread` override them per batch.

Ricochet chance ([ADR 0050](../design/decisions/0050-progression-overhaul.md), [progression overhaul section 4](../design/specs/progression_overhaul.md#4-ricochet-chance);
all optional and **absent = the feature is off**: no chance, no rng draw, hashes as before; all values are fractions, 0.20 = 20 %; named so they are not
confused with the geometric `ricochet_deg` / `overmatch_ratio`): `ricochet_chance_by_class` (object class -> 0..1; classes = the roles
`scout` / `light` / `medium` / `heavy` / `td` / `support` plus `td_casemate`, the casemate TD; a casemate of another role, the Brummbär, uses its role's value;
a class that is not listed has 0; shipped: heavy 0.20, `td_casemate` 0.15, medium 0.10, light 0.05, td 0.05, support 0.10, all estimated, David's first guesses
except `support`, which is an assumption), `ricochet_chance_floor_frac` (0..1, default 0.5: the chance never drops below this share of the tank's own chance) and
`ricochet_chance_max` (0..1, default 0.45: the cap). A hit on the **front** (the front face, or a side / rear hit at or above `face_bonus_max_angle_deg`) of an AP /
HEAT shell that did not already bounce geometrically ricochets with `clamp(max(own * min(1, effective_mm / pen) - optics, own * floor_frac), 0, max)`, `own` =
class + item points + Brace; HE never, wave units and structures never. Rule and draw order: [progression overhaul "Step 2"](../design/specs/progression_overhaul.md#step-2-ricochet-chance-2026-12-03).

### `tanks/<side>/<id>.json` and families  (`<side>` = `germany` | `allies`)

| Key | Type | Meaning |
|---|---|---|
| `name`, `side`, `nation`, `role`, `tier` (req) | str, `germany`/`allies`, `germany`/`usa`/`uk`/`ussr`, `scout`/`light`/`medium`/`heavy`/`td`/`support`, int >= 0 (tiers 0-5) | identity; `scout` is the legacy alias of `light` (a roster counts it as light) |
| `hp` (req) | int | the one HP pool |
| `mobility` (req) | object | `max_fwd_mps`, `max_rev_mps`, `accel_mps2`, `brake_mps2`, `turn_dps`, `turn_dps_moving`, `mass_class` (`light`/`medium`/`heavy`), optional `reverse_steer_inverted` |
| `shape.hull` (req) | object | `length_m`, `width_m`, `height_m` (hull box centred on the tank position). Optional **sloped ends** of the hit volume (sandbox feedback 2026-11-30, all float >= 0, default 0 = the plain box): `front_inset_from_m` (height above the ground where the front starts leaning back; below the hull height), `front_top_inset_m` (how far the front at the hull top sits behind the vertical front end; 0 = no lean) and the same pair `rear_inset_from_m` / `rear_top_inset_m`; the two top insets together stay below `length_m` (these sanity checks run **per file**, on the tank's own `shape.hull`; overrides by a gun or configuration are only range-checked per key, not cross-checked against the composed hull; `Armour.end_leans` treats a `from` at or above the hull height as a vertical end). Measured per tank off the model, not from the armour slope (a game blend): a shell entering the slanted plane is a `front` / `rear` hit, so a lob over the glacis is not a grazing "roof" hit. The 2D footprint (collision, vision) stays the full rectangle. Overridable by a gun `shape_override`, a hull step and a configuration `shape.hull` |
| `shape.turret` (req, except casemate) | object | `length_m`, `width_m`, `height_m`, `pivot_offset_m` (pivot ahead (+) / behind (-) the hull centre along the hull axis), optional `box_offset_m` (default 0: the turret box centre lies this far ahead (+) / behind (-) the pivot along the turret axis, for a turret whose bulk sits off its ring; used by the shell hit test, the armour queries and the bound radius), `ring_height_m` (the turret box spans `ring_height_m` .. `ring_height_m + height_m`; a shell hits the turret in that height band, [ADR 0015](../design/decisions/0015-hull-is-the-main-target.md)) |
| `shape.muzzle` (req) | object | `barrel_length_m` (from the turret pivot, or the hull centre for casemates), `height_m` |
| `turret` (req) | object | `traverse_dps`; `casemate` (bool); `gun_arc_deg` (req when casemate: +- limit from the hull axis) |
| `gun` (req) | str | id in `guns/` |
| `armour` (req) | object | **one set** for hull and turret alike ([ADR 0023](../design/decisions/0023-one-armour-set-per-tank.md)): `front`/`side`/`rear` = `{"mm", "slope_deg"}` plus `roof_mm` (a game blend, `estimated`). The old `hull` / `turret` form is rejected by the validator; the real plates go under `historical.armour` (`{hull, turret}`). Hull and turret hit **boxes** stay separate: they decide where and which face is hit (a turret hit uses the turret's facing), not which numbers apply. `roof_mm` is the armour of a hit that enters through the top of a box ([ADR 0020](../design/decisions/0020-ballistic-shells-heat.md)) |
| `vision_m` | float > 0 | sight range (m); default `rules/sim.json vision.default_m` |
| `price` | int >= 0 | shop price of the tank |
| `upgrades` | object | **retired** (gold gun lines were removed by the progression overhaul, ADR 0050): the validator reports `upgrades` (and `upgrades.guns`, `upgrades.kits`, `upgrades.engines`) in a tank file as an error. The gun lines live in the configurations of a family (`configurations[].guns`, unlocked with `xp` + `fee`, see below). The tank's `gun` key **must be the stock gun** (B044; validator): a seat without a loadout gets the stock gun, and `MatchSetup.add_seat(team, tank, {configuration, gun, hull, ammo})` composes the tank from base + configuration + gun + hull step ([progression as built](../design/specs/progression.md#loadouts-and-tank-composition-22-ballistics)) |
| `abilities` | object | **tank without `configurations` only** (a family has them per configuration): only key `E` = ability id (non-empty string); the ability data comes later, so the id is not looked up |
| `configurations` | array | ADR 0026 / [0028](../design/decisions/0028-configurations-inside-the-tank-file.md): makes the file a chassis **family**; see [Families and configurations](#families-and-configurations) |
| `hulls` | array of 2-3 hull steps | optional ([ADR 0053](../design/decisions/0053-tank-upgrade-tree-data-form.md), [spec](../design/specs/progression_overhaul.md#data-schema)): the linear hull line; a tank with `hulls` is a **tree tank**. The top-level `armour` / `hp` / `mobility` / `shape` stay required and are **step 1**; see [Hull steps](#hull-steps-hulls) |
| `reload_mult` | float > 0 | optional (default 1): the tank's share of the reload (it multiplies the gun's `reload_s`; a magazine gun: the magazine reload) |

#### Hull steps (`hulls`)

Every step **replaces** the family's values (absolute, never stacked on the step before). The first step is fitted on purchase and owned
with the tank; owning step k means owning 1..k. In a tree tank no configuration may have its own `armour` / `hp` / `armour_add` / `mobility`.

| Key | Type | Meaning |
|---|---|---|
| `id` (req) | snake case str, unique in the list | the loadout / shop / bot key |
| `name` (req) | str | shown in the shop |
| `tag` (req) | `real` / `prototype` / `field_mod` / `invented` | provenance tag |
| `xp`, `fee` | int >= 1, int >= 0 | **required on steps 2+, forbidden on step 1**: tank XP spent + gold paid in one shop action |
| `armour` | full armour block | **steps 2+ only** (step 1 is the family's own top-level fields): replaces the family's (`front` / `side` / `rear` `{mm, slope_deg}` + `roof_mm`; unknown keys are errors) |
| `hp` | int >= 1 | steps 2+ only; replaces the family's `hp` |
| `mobility` | `{speed_mult?, accel_mult?, turn_mult?, traverse_mult?}` | steps 2+ only; each > 0; unknown keys are errors |
| `shape` | `{hull?, turret?, muzzle?}` | partial overrides, keys as a configuration's `shape` (allowed on step 1 too, like `model` / `model_parts`) |
| `model`, `model_parts` | `{hull?, turret?}`, strs | model variant names and glb parts shown with this step (view only) |
| `note`, `refs`, `source`, `estimated`, `historical` | | free; any other key is an error |

#### Families and configurations

A tank file **is the family**: the chassis (shape, armour, mobility, hp, tier, price). The ways to field
it, **configurations**, live **inside the tank file** in the array `configurations`. Why inside the file (ADR 0028): a
configuration has no meaning without its chassis; every cross-check (gun line vs muzzle and hit boxes) is
local to one file; there is one file to edit per family; configuration ids are namespaced by the family (`short_75` can
exist on several families). Helpers: `sim/tank/tank_configs.gd` (`TankConfigs`), used by the validator and by `TankDef`.

With `configurations`: a top-level `abilities` is an **error** (it moved into the configurations);
`upgrades` is retired (an error, see the `upgrades` row above). The top-level `role` must equal the stock configuration's role
and the top-level `gun` its stock gun (so every reader of a tank file keeps working). **Without** `configurations` (Phase 1
tanks such as `tiger1`, `pz4h`, most fixtures) the old rules stay and the tank has one implicit configuration `stock`
built from its top-level `role`, `abilities` and `gun` (the stock gun).

A **built** configuration (`planned` absent or false):

| Key | Type | Meaning |
|---|---|---|
| `id` (req) | str | lowercase snake case, unique in the file |
| `name`, `role` (req), `price` | str, `light`/`medium`/`heavy`/`td`/`support`, int >= 0 | identity; the role the team caps will check; `price` is **ignored, to be removed from the files** (a configuration costs its `xp` + `fee`); optional, and 0 when present on the stock one |
| `stock` | bool | exactly one built configuration has `stock: true`; it costs 0 |
| `xp`, `fee`, `slot`, `tag`, `reload_mult` | int >= 1, int >= 0, `stock`/`upgrade`/`option`, provenance tag, float > 0 | tree keys ([ADR 0053](../design/decisions/0053-tank-upgrade-tree-data-form.md)), all optional: `xp` and `fee` (unlock cost, both or neither) are **never on the stock configuration** and required on every other built one in a tree tank; `slot` is `stock` for the stock configuration only (absent = `stock` there, else `option`); **a tank has at most one `slot: "upgrade"`** over its configurations and all their gun-line entries; `reload_mult` multiplies the tank's |
| `abilities` (req) | object | only key `E` = ability id (non-empty string; **not** looked up: the ability data is a separate task) |
| `guns` (req) | array | the gun line, (`{gun, stock, requires}`: exactly one stock gun with `requires` null, `requires` names another entry of the same list, no loops, ids exist; `price` is **ignored, to be removed from the files**, and 0 when present on the stock entry). Entries have `xp` + `fee` (both or neither; never on the stock entry; **required on every non-stock entry of every tank**, also a tank without hulls), `slot` (`stock` only on the stock entry, else `upgrade` / `option`), `tag`, and `ammo` = `[{id, xp, fee}]`, the rounds this tank unlocks for that gun in shop order (all three keys required, no other key; `id` is a firable round of the gun file, never its default round, no duplicates) |
| `labels` | strs | any of `fictional` / `game_fit` / `prototype` / `postwar` / `candidate` (what kind of fit it is) |
| `model` | object | `{hull?: str\|null, turret?: str\|null}` model variant names (null / absent = the base part); view only, the sim just carries them |
| `shape` | object | partial overrides: `hull` (`length_m`, `width_m`, `height_m`, and the four sloped-end keys of `shape.hull`), `turret` (`length_m`, `width_m`, `height_m`, `pivot_offset_m`, `ring_height_m`, `box_offset_m`), `muzzle` (`barrel_length_m`, `height_m`); unknown keys are errors |
| `armour` | object | a **full replacement** armour set for a variant with its own plates (same form as the tank's `armour`: `front` / `side` / `rear` `{mm, slope_deg}` + `roof_mm`), applied before `armour_add`; unknown keys are errors |
| `hp` | int >= 1 | replaces the tank's `hp` while this configuration is used |
| `armour_add` | object | `front` / `side` / `rear` / `roof` mm >= 0 added to the family's armour (one set, ADR 0023); on top of `armour` when both are set |
| `mobility` | object | multipliers > 0: `speed_mult` (top speeds forward and reverse), `accel_mult`, `turn_mult` (both turn rates), `traverse_mult` (turret traverse) |
| `casemate`, `gun_arc_deg` | bool, float > 0 | a casemate variant (no turret box); `gun_arc_deg` is required when `casemate` is true |
| `note`, `refs`, `source`, `estimated`, `historical` | | free; any other key is an error (typo guard) |

**A conversion with its own role and hull is its own tank, not a configuration** (ADR 0026 amendment 2026-12-01): the Jagdpanzer IV
(`jagdpanzer_iv`), the Brummbär (`brummbaer`) and the M10 (`m10`) are tank files of their own with one configuration each (`long_75`,
`howitzer_150`, `gun_3in`), their own tier / price / `hp` / mobility / armour / hit boxes baked into the top level (the multipliers of
the old configurations are not used any more), `turret.casemate` + `gun_arc_deg` for the casemates, and their model parts stay in the parent's variants glb
(`view/models.json`: the entry names the parent's `scene`). Engineer variants that keep the tank's hull stay planned configurations.
The configuration keys above (`shape`, `armour`, `hp`, `mobility`, `casemate`) stay available for variants inside a
family; no shipped file uses `armour`, `hp`, `mobility` or `casemate` in a configuration at the moment. `exclude_kits` / `exclude_engines` in a configuration are retired (validator error).

A **planned** configuration (`"planned": true`): needs only `id`, `name`, `role`; optional `abilities.E` (absent = E still
open), `labels`, `note`; must not be `stock`; nothing else is checked; it cannot be used in a loadout.

A **loadout** is `{configuration?, gun?, hull?, ammo?}`: `configuration` absent = the stock configuration (unknown or planned
= error); `gun` absent = that configuration's stock gun, present = it must be in that configuration's `guns`; `hull` = a hull step id of the family's `hulls`
(absent or "" = step 1, also for a tank without `hulls`), `ammo` = a round id of the fitted gun: its `default_ammo` or one listed in that
gun-line entry's `ammo` (absent or "" = the default round). Unknown keys are errors; `kit` / `engine` are reported as retired. The shop
rules (price, `requires`, XP) are not checked by the setup.

**Composition** (`TankDef.compose`, pure, numbers only from data), in this order: family data -> configuration (`shape`
overrides per block; `casemate` sets the turret casemate and `gun_arc_deg` and drops the turret box; `hp` replaces the hp, `armour`
replaces the plates, then `armour_add` onto the plates / roof; `mobility` multipliers) -> gun (`barrel_length_m` unless the configuration set one, `shape_override`) -> **hull step** (replaces the family's `armour` / `hp`, multiplies
`mobility`, partial `shape`, `model`, `model_parts`; unset keys fall back to the family, never to the step before); the `ammo` loadout key becomes the gun's `default_ammo` and the configuration's / family's `reload_mult` multiplies the
gun's `reload_s`. The def carries `role`, `ability_e`, `model_hull`, `model_turret` and
`loadout["configuration"]` (`stock` for the implicit one); the configuration id is part of the state hash.

### `guns/<id>.json`

| Key | Type | Meaning |
|---|---|---|
| `name`, `caliber_mm` (req) | str, int | identity |
| `reload_s`, `shell_speed_mps`, `max_range_m`, `damage` (req) | float, float, float, int | game values; `max_range_m` is by class (ADR 0045, estimated: long guns 50, standard 45, short guns / howitzers 40, autocannons and MGs 35) and never above the tank sight (50, `rules/sim.json vision.default_m`, [ADR 0016](../design/decisions/0016-fair-view-vision-range.md); validator + test) |
| `dispersion` (req) | object | `base_deg`, `moving_add_deg` (at full speed), `turret_turn_add_deg` (at full traverse), `recovery_s` (time for the extra to decay) |
| `ammo.<id>` | object | **round id -> round** ([ADR 0053](../design/decisions/0053-tank-upgrade-tree-data-form.md)): ids are snake case; `ap`, `he`, `heat`, `apcr` keep their meaning, new ones (`ap_tungsten`, `apds`, ...) need a `kind`; `smoke` is **reserved** (the smoke-shell ability's `shell.ammo`). Keys: `kind` (`ap` / `he` / `heat`; absent = the id for `ap` / `he` / `heat`, `apcr` = `ap`, **required for any other id**; an id that is a kind name cannot have another kind), `pen_mm`, `damage_mult` (req), `name`, `tag` (provenance), `splash_radius_m` (kind `he` only), `pen_mm_table_ref`, `note`; other keys are errors. A gun needs a firable round (kind `ap` / `heat`, or `he` with `pen_mm`). The rows below describe the four classic ids |
| `ammo.ap` | object | `pen_mm`: **one number** (float > 0), vertical-plate mm, **flat** at every distance ([ADR 0045](../design/decisions/0045-short-range-is-the-game-scale-flat-penetration.md): the old table's value at 25 m, rounded, listed in `estimated`); `pen_mm_table_ref` (optional): the old pen-by-distance table kept as **reference only** (**game** distance in m as string keys, ascending, first key "0" -> mm; the sim never reads it, the validator checks its shape); `damage_mult`. The same two keys on every ammo kind below. A gun needs `ap`, `heat` or an `he` with `pen_mm` |
| `ammo.apcr` | object | same shape as `ap`; loaded but no behaviour yet |
| `ammo.he` | object | `damage_mult` (float > 0) and the flat `pen_mm` (float > 0, the 105 mm howitzers: 50, estimated); `splash_radius_m` (still unused: the blast of a deployed gun comes from the gun's [`deployed`](#gunsidjson) block, not from this key). HE never ricochets and does a splash share of the damage on a non-pen ([`rules/armour.json`](#rulesarmourjson) `he_*`). A gun may fire it by default and need no other ammo |
| `ammo.heat` | object | `pen_mm` (float > 0, flat like every ammo; the old `pen_mm_flat` key is gone), `damage_mult` (float > 0). `GunDef` skips rounds without `pen_mm`. HEAT ricochets above `rules/armour.json heat_ricochet_deg`; a shell flies the gun's `default_ammo` |
| `default_ammo` | str | the **round id** loaded at the start and free on every tank: a key of `ammo` whose kind (`ap` / `heat` / `he`) can be fired (a kind `he` round needs `pen_mm`); absent = `ap`, required when the gun has no `ap` round |
| `arcing` | bool | the shell flies a high arc (howitzer-like guns); informational (every shell is ballistic, [ADR 0020](../design/decisions/0020-ballistic-shells-heat.md)), the view draws an arc preview for these |
| `gravity_mult` | float > 0 | factor on `rules/sim.json ballistics.gravity_mps2` for this gun's shells (default 1). The arcing guns use 8.6 (`kwk37_l24`), 7.3 (the 105 / 95 / 3-inch howitzers), 6.1 (`stuh42_105`) and 5.9 (`stuh43_150`), estimated (B042; ADR 0045: the old 3.5 / 3.0 / 2.5 / 2.4 x 110/45, the gravity the old short preset gave them): a 40 m lob clears a 2.5 m wall from ~25 m and the farthest throw at the maximum elevation reaches `max_range_m` |
| `shape_override` | object | ([ADR 0024](../design/decisions/0024-upgrades-change-the-model.md)) `{hull?: {...}, turret?: {...}}`: keys of the tank's `shape.hull` (`length_m`, `width_m`, `height_m` and the four sloped-end keys) / `shape.turret` (the keys above) replaced while this gun is fitted (a heavier turret, say); applied before the hull step's `shape`; a turret override on a casemate is ignored |
| `min_elevation_deg`, `max_elevation_deg` | float | gun elevation limits (each strictly inside -90 .. 90: at 90 the horizontal speed is 0; the effective min, the gun's or the default, is not above the effective max; absent: `rules/sim.json ballistics.default_*_elevation_deg`). The gun elevates to the low-arc solution through the aimed point, limited to these |
| `magazine` | object | ([ADR 0033](../design/decisions/0033-magazine-guns.md)) `{rounds, interval_s}`: `rounds` int >= 2, `interval_s` > 0 and below `reload_s`. The gun is a **magazine gun**: holding fire shoots a round every `interval_s` until the clip is empty, then `reload_s` is the **magazine reload**; a part-used clip is kept (no manual reload). `damage` and `ammo.*.pen_mm` are per round. Put the real rate of fire and clip size under `historical` |
| `deployed` | object | (artillery mode, [ADR 0051](../design/decisions/0051-artillery-mode-on-howitzer-tanks.md), [artillery](../design/specs/artillery.md); optional, `estimated`) the gun a tank fires **while deployed** (the E ability `deploy`), laid over the mobile gun (a second composed def: `GunDef.from_dict_deployed`). Required keys: `max_range_m` > 0 (not below the mobile `max_range_m`; **may exceed the sight**, the sight rule reads the mobile range only; scaled by the range preset), `min_range_m` >= 0 and below it (closer aim points are clamped to it; scaled by the preset), `max_elevation_deg` (strictly inside -90..90), `high_arc` (bool: the steep ballistic root), `damage_mult` > 0 (of the gun's `damage`), `reload_mult` > 0 (of `reload_s`), `splash_radius_m` >= 0 (not scaled) and `splash_damage_frac` 0..1 (of the shell's damage at the centre, falling linearly to 0 at the radius), `dispersion_m_per_100m` >= 0 (landing scatter: a radius at the target per 100 m, from the match rng; replaces the cone), `reveal_s` >= 0 (the shooter is revealed to the enemy this long per shot). Optional: `gravity_mult` > 0 (default the gun's; the effective gravity is `rules/sim.json ballistics.gravity_mps2` (20) x this, and the preset's arc gravity factor applies on top) and `shell_speed_mps` > 0 (default the gun's). The validator checks that the shell can do it on flat ground: a high arc needs `v^2 / g >= max_range_m` and its steep angle at `min_range_m` within `max_elevation_deg`; a low arc must reach `max_range_m` at the elevation limit; a `splash_radius_m` > 0 needs the gun's `default_ammo` to be `he`. A configuration whose E ability is `deploy` needs the block in every gun it offers. Five guns carry one (ADR 0051): `stuh43_150` (the 150 mm: `gravity_mult` 2.8, splash 6 m), `stuh42_105` and `qf95_how` (shell 95 m/s: `gravity_mult` 3.4), `kwk_105_pz4` and `m4_105` (90 m/s: 3.2), the last four with splash 5 m; all the same reach 25-100 m, 85 deg, high arc, damage x0.6, reload x1.5, scatter 4 m per 100 m, reveal 5 s (all estimated, the flight is 2-3 s from 25 to 100 m) |
| `barrel_length_m` | float > 0 | overrides the tank's `shape.muzzle.barrel_length_m` while this gun is fitted, **unless the configuration sets its own `shape.muzzle.barrel_length_m`** (precedence configuration > gun file > tank, B105). Give a gun file a barrel only when it fits every mount that relies on it (kwk40_l48 4.12 = the Pz IV; the StuG and Jagdpanzer IV mounts set theirs in the configuration); a single-mount gun leaves it to the tank file |
| `historical` | object | `pen_mm_by_m` (real metres), `plate` (e.g. `"30 deg from vertical"`), `range_scale`, `vertical_conversion` (how the game table was derived), real `reload_s` / `muzzle_velocity_mps` |

### `rosters/<side>.json`

One file per side; the file name is the side (`germany` or `allies`, anything else is an error). Both files and the
folder are optional. Roster = **families per tier** ([ADR 0026](../design/decisions/0026-roster-families-configurations.md)).

| Key | Type | Meaning |
|---|---|---|
| `tiers` (req) | array | every tier 0..5 exactly once: `{"tier": int, "families": [FAMILY, ...]}` (`families` required, may be empty) |
| built family | `{"id", "note"?}` | a tank of this side with this tier; its configurations come from the tank file (listing `configurations` here is an error: they live in `tanks/<side>/<id>.json`) |
| planned family | `{"id", "name", "nation", "planned": true, "configurations": [...], "note"?, "refs"?}` | a family not built yet; `id` must not be an existing tank; each configuration is `{"id", "name", "role", "abilities"?: {"E"}, "labels"?, "note"?}` (ids unique per family, roles `light`/`medium`/`heavy`/`td`/`support`, labels as above, `E` a non-empty string when present) |

No family id twice in a roster. **Nation fits the side**: germany -> `germany`; allies -> `usa` or `uk` only (ADR 0026: no
USSR roster for now), checked by `nation` for planned families and by the tank's `nation` for built ones.

### `maps/<id>.json`

| Key | Type | Meaning |
|---|---|---|
| `name`, `bounds` (req) | str, `{"min": [x, z], "max": [x, z]}` | playable area; edges block tanks, shells leaving it vanish |
| `team_size` (opt) | int >= 1 | seats per team the map is made for (`lanes_01` / `lanes_02` 5, `front_01` 10); the shop's team caps table is the first of `economy.json` `caps` whose `max_team_size` is at least this (default 5). `tools/maps/gen_maps.py` writes it |
| `obstacles` (req) | array | `{"id", "kind": "box", "height": "low"/"high", "height_m", "center": [x, z], "size": [w, d], "heading_deg"}` (`height_m`, float > 0, optional: the obstacle's height in metres, [ADR 0020](../design/decisions/0020-ballistic-shells-heat.md); default by class from `rules/sim.json ballistics.obstacle_height_default_m`: low 1.0, high 6.0. Both classes block tanks; a shell hits an obstacle when it is lower than `height_m` inside the footprint (strictly: exactly at the height clears it). `duel_arena`: houses 6, barns 7, hedges 1.2, walls 1.0, estimated). For a box, `w` across = the box's right axis, `d` along its forward axis; at heading 0 `w` runs east-west, `d` north-south; the heading turns clockwise like a tank's) or `{"id", "kind": "poly", "height", "height_m", "points": [[x, z], ...]}` (convex, any winding; the sim normalises it) |
| `starts` (req) | object | scenario name (`headon`, `flank`, ...) -> array of `{"team": 0/1, "pos": [x, z], "heading_deg"}`, one per seat |
| obstacle `terrain` (opt) | `obstacle` (default) / `cliff` / `water` | `cliff`: `height` must be `"high"` and `height_m` is required (> 0, we use 12); loaded into the obstacles like a high one, so it blocks tanks, shells and sight. `water`: `height` and `height_m` must be absent; it blocks **tank movement only** (never shells, sight or bot cover; bots steer round it) and is loaded into `MapDef.water`. Fords and bridges are gaps between water pieces |
| obstacle `look` (opt) | enum | view-only hint, the sim ignores it: `house`, `barn`, `ruin`, `wall`, `hedge`, `tree`, `rock`, `river`, `bridge_rail`, `hq`, `depot`, `bunker`, `pillbox`, `sandbags`, `tank_traps`, `supply`, `repair`, `observation` |
| obstacle `prop` (opt) | string | view-only: forces the world-kit prop (`assets/models/world/<id>.glb`, an id of `world.json` `map.kit.props`) for this obstacle instead of the variant picked by look / aspect / id hash; the sim ignores it; validated against the kit table (none in the shipped maps) |
| `ground` (opt) | array | view-only decals, never collide: `{"id", "look": "road"/"ford"/"bridge"/"field"/"mud"/"woods_floor"/"village", "kind": "box"/"poly", ...the shape keys of an obstacle}` (convex) |
| `lanes` (opt) | array | `{"id", "name", "points": [[x, z], ...] (>= 2), "width_m"}`: a lane's centre line and width, for the renderer and the bots |
| `objectives` (opt) | array | `{"id", "kind": "hq"/"depot"/"supply"/"repair"/"observation"/"bunker"/"spawn", "team": 0/1/null (neutral), "pos": [x, z], "radius_m", "label", "heal_frac_s"}`. Only `repair` has a rule so far. **Neutral** (`team` null) = a repair yard: a living tank of any team inside `radius_m` heals `heal_frac_s` x max hp per second (`heal_frac_s` >= 0, optional, `repair` only; the strongest heal source wins, `tank_healed` source `repair_yard`). **Team-owned** (`team` 0 / 1, [ADR 0055](../design/decisions/0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md)) = that team's **heal point** (label "Heal point", a little behind its HQ): it becomes the team's fountain centre (the rule of `rules/match.json` `fountain`: own living tanks inside the objective's own `radius_m` heal `fountain.heal_per_s` out of combat while the team's HQ unit lives; `tank_healed` source `fountain`); the HQ ring then no longer heals. It has no `heal_frac_s` and at most one per team; a team without one keeps the HQ fountain (`fountain.radius_m`) The others are markers for the game layer (observation post: visual only; no capture, no gold yet) |

`skirmish_01` (generated, 180 x 120 m, 27 obstacles, no lanes / objectives; the small map of the skirmish mode, [ADR 0043](../design/decisions/0043-small-fights-first-fight-fits-the-screen.md)) is point-symmetric about the origin: houses and a barn (high; the barn is 4 m deep at x -44..-40 so that every start place has 25 m of free straight drive, a generator check), low walls, and two 2.5 m high walls (`wall_mid`, `wall_hi_*`) an arcing shell clears. Its `hq` start has five places per team (west x -72..-80 / east x 72..80, 144 m apart, facing the enemy; the n-th tank of a team starts and respawns on the n-th place), `headon` one tank per team. Layout and checks: [tools/maps](../tools/maps/README.md).

`lanes_03` (generated, 770 x 380 m, 3v3-5v5, the island chain of the [lanes rework](../design/proposals/map_lanes_rework.md)): two bending wave lanes, 18 cliff islands between them with 20-24 m gaps, a ruin at the centre, a ruin clearing in the west half and a pond in the east half, a sneak flank track outside each lane, one depot per lane per half; each team's **heal point** is a team-owned `repair` objective 50 m behind its HQ in a cliff horseshoe (the HQ itself does not heal there). Its skeleton (lanes, HQs, starts, heal points, bunkers, depots) is point-symmetric; the inner islands, routes and dressing differ per side under the generator's fairness check ([ADR 0056](../design/decisions/0056-fair-mirrored-skeleton-per-side-map-detail.md), [tools/maps](../tools/maps/README.md)).

`duel_arena` is point-symmetric about the origin (every obstacle has a twin at `(-x, -z)`, a `_m` suffix or `wall_sw2` / `barn_n`) and its `headon` starts mirror each other, so neither seat has better cover or lines; tested in `tests/sim/test_duel_arena.gd`. The `flank` start is deliberately not symmetric.

### Validator checks

Beyond required keys and types, `DataDB` also fails on: `nation` not fitting `side` (germany only on germany);
files in an unknown `tanks/<side>/` folder or loose in `tanks/`; duplicate ids; non-positive speeds, masses, hp,
sizes, reload, damage, pen values (`roof_mm`, dispersion and `pivot_offset_m` may be 0, the latter negative);
`rules/armour.json` multipliers outside 0..1 (`face_bonus_max_angle_deg` at most 90) and a malformed `damage_curve` (not `[r, mult]` pairs, first `r` not 1.0, `r` not strictly descending, `mult` outside (0, 1] or rising as `r` falls), `chip_mult` not below the last curve mult, `unblock_max_m` below `unblock_step_m`; a tank's sloped hull ends (`shape.hull.front_inset_from_m` / `rear_inset_from_m` below `height_m`, the two top insets together below `length_m`); `pen_mm` keys not strictly ascending **in file order** or the first
not `"0"`; map `bounds.min` not below `max`, duplicate obstacle ids, obstacle ids starting with `wreck_` (reserved for wrecks), non-convex polygons, `team` not 0/1, empty
`starts`, a start outside `bounds`. New map keys: `terrain` / `look` enums, water with `height` / `height_m`, a cliff that is not `high` or has no `height_m`, `ground` (shape rules, unique ids), `lanes` (>= 2 points, `width_m` > 0, unique ids), `objectives` (`kind` enum, `team` 0 / 1 / null, `pos` inside `bounds`, `radius_m` > 0, non-empty `label`, `heal_frac_s` >= 0 and only on a neutral `repair`, at most one team-owned `repair` per team, unique ids); obstacle ids are unique across water and cliffs too. `source` must be a non-empty string. Polygon winding is not checked yet. `view/duel.json`: `default_map`, both default tanks and `default_start` must exist; `view/audio.json`: every `fire_by_caliber_mm` value must be a key of `cues`, keys numeric. `ai/difficulty.json`: every
`brain` and `levels.easy|normal|hard` key (types in the table below), `fire_tol_min_deg <= fire_tol_max_deg`, `max_angle_deg < 80`, `align_full_deg < align_zero_deg < 90`, `cover_seek_m <= cover_search_m`.
`view/*.json` (types in the table in the `view/*.json` section): `duel` (also `default_opponent` in `still|easy|normal|hard`), `camera`, `controls`, `world` (also the whole `light` block: enums `ambient_source`, `tonemap`, `shadow_splits` 1 / 2 / 4, `ssao.*`, and `shadow_split_1 < _2 < _3`), `hud` (also `cursor`, `bot_debug`, `hitbox_overlay`, `end_banner.y_frac`, `reticle.cursor_dot_px`), `effects` (also `trail_dust` and the `particles.puff_*` keys), `audio`, and `models` (every block; each `models.<tank id>` needs a `res://` `scene` and a three-number `offset_m`, and the tank id must exist).

Ballistics and armour (ADR 0020 / 0023): the `ballistics` block of `rules/sim.json`, `heat_ricochet_deg` and `face_damage_mult` (all four faces) of `rules/armour.json`; a tank's `armour` is the one set (an `armour.hull` / `armour.turret` key is an error that says so); `height_m` of an obstacle > 0; `gravity_mult` > 0; `shape_override` keys are the box keys of the shape; the tank's `gun` is the stock gun of its stock configuration (a tank without `configurations` has only its `gun`).

Tier data (rosters, gun lines): every gun id in a configuration's `guns` exists; no id twice
in one list; exactly one `stock: true` gun, free and without `requires`; every `requires` names another entry of the
same list and the chains have no loop (an error per loop); the tank's `gun` is the stock gun of its stock configuration; `abilities`
only has the key `E`, a non-empty string (tank without `configurations`). Guns: at least one firable round (kind `ap` / `heat`, or `he` with a flat `pen_mm`); `default_ammo` is a round id of `ammo` of a firable kind
(required without an `ap` round); round ids snake case, `kind` valid and present for ids other than `ap` / `he` / `heat` / `apcr`, never another kind on a kind-name id, `pen_mm` present unless the kind is `he`, `splash_radius_m` only on `he`, unknown round keys; elevation limits strictly inside (-90, 90) and effective min <= max (against the rules' defaults when only one is set); every ammo's `pen_mm` a number > 0 and a `pen_mm_table_ref` a well-formed table; every gun's `max_range_m` not above `vision.default_m`. Retired keys are errors with a message that says so ("retired (kits and engines were removed by the progression overhaul, ADR 0050; their contents are hull steps)"): a `kits/` or `engines/` folder in the data dir, `upgrades.kits` / `upgrades.engines` (and `upgrades` as a whole: "retired (gold gun lines were removed by the progression overhaul, ADR 0050; use configurations with xp + fee)") and a configuration's `exclude_kits` / `exclude_engines` in a tank file, and the bot plan kinds `engine` / `kit_front` / `kit_side` in `ai/builds.json`. Configurations (ADR 0026): a
tank with `configurations` has no top-level `abilities`; its `role` / `gun` are the stock configuration's; no tank file has `upgrades` (retired, gold gun lines);
exactly one built stock configuration (a `price` of it, if any, 0); unique snake case ids; per built configuration the key types above, the
gun line rules (paths `configurations[i].guns[j]`), labels, `model` types, positive `shape` / `mobility` values and
non-negative `armour_add`, `gun_arc_deg` when `casemate`, unknown keys;
planned ones need `id`, `name`, `role` and cannot be stock. Upgrade trees (ADR 0053, all optional): `hulls` 2-3 steps with unique snake case ids, `name`, a known `tag`, `xp` + `fee` on steps 2+ and none on step 1 ("the first hull step is fitted on purchase and costs nothing"), full armour block, positive `hp` / `mobility`, no unknown keys; a tank with `hulls` has no `armour` / `hp` / `armour_add` / `mobility` in a configuration; on gun-line entries and built configurations `xp` and `fee` both or neither, not on the stock one (whose `slot`, if given, is `stock`), a non-stock `slot` is not `stock`, in a tree tank every non-stock one has both; an `ammo` list entry has `id` + `xp` + `fee`, its `id` is a round of that gun (error names the gun's rounds) but not its default round, no duplicates, and the round can be fired (kind `ap` / `heat`, or `he` with `pen_mm`); at most one `slot: "upgrade"` per tank; hull step 1 has no `armour` / `hp` / `mobility`; the round id `smoke` is reserved; `reload_mult` > 0. `view/duel.json` `default_loadouts` follow
the loadout rules above. Rosters: the file name is a side; tiers 0..5 each exactly once; a built family is a tank of that
side with the roster tier (no `configurations`); a planned family id is not an existing tank, has a nation that fits the
side, and its configurations have unique ids, roles, labels and E; no family id twice in a roster.

### `units/<id>.json` and `rules/match.json` (match core)

Used only when a match is set up with `MatchSetup.match_rules` ([progression as built](../design/specs/progression.md#match-core-31-33-sim)). All values `estimated`.

`units/<id>.json` (one per wave vehicle and per structure kind; the id is the file name; the ids named in `rules/match.json` must exist):

| Key | Type | Meaning |
|---|---|---|
| `name`, `kind` (req) | str, enum | `armoured_car`, `halftrack`, `at_halftrack`, `truck` (wave vehicles) or `bunker`, `hq` (structures) |
| `side` | `germany` / `allies` | wave vehicles only (required there, forbidden on structures); must match the `sides` table of `rules/match.json` |
| `hp` | int >= 1 | |
| `armour` | `{front, side, rear, roof}` mm, each > 0 | flat plates, no slope (the same `Armour.resolve`; a structure uses `front` for every hit) |
| `shape` | `{length_m, width_m, height_m}` | the hit box of a vehicle (a structure is hit through the map obstacle of the same id: its `shape` is informational) |
| `speed_mps`, `turn_dps` | > 0 | wave vehicles only (required there) |
| `sight_m` | > 0 | sight range; the unit is a viewer of its team ([Vision](../design/specs/architecture.md#match-core-sim-31-33)) |
| `weapon` (opt) | object | `gun`: a gun-file-like block (`name`, `caliber_mm`, `reload_s`, `shell_speed_mps`, `max_range_m`, `damage`, `dispersion`, `ammo.ap.{pen_mm (one flat number), pen_mm_table_ref?, damage_mult}`; `GunDef.from_dict` types it; ADR 0045: `max_range_m` and `sight_m` are at the tank scale, never above the unit's `sight_m` or a tank's 50 m, checked by the validator); `muzzle_height_m`, `muzzle_offset_m` (ahead of the centre), `arc_deg` (total arc round the hull heading, 360 = all round), `traverse_dps`, `deploy_s` (standing still before it may fire; an `at_halftrack` needs > 0). A truck has no weapon, nor has the HQ |

`rules/match.json` keys: `first_wave_s`, `wave_interval_s`, `release_spacing_s`; `composition` (list of `{slot, count, every_n_waves?}` per lane, slots are the vehicle kinds, in release order; the shipped composition has no `truck` entry, ADR 0043); `wave_growth` (`{slot, every_s, add_per_lane, max_add}`); `wave_profiles` ([ADR 0045](../design/decisions/0045-short-range-is-the-game-scale-flat-penetration.md): the Waves option of a match, `MatchSetup.waves`; `{id: the top-level keys it replaces}`, e.g. `light` = `first_wave_s`, `wave_interval_s` 50, `composition`, `wave_growth`, `super_waves {add}`; the top-level keys are the profile `normal`, `off` (no waves) is built in, `off` / `normal` are not valid profile ids; the validator checks every profile like the top-level keys); `sides` (side -> slot -> unit id; `germany` and `allies`, all four slots); `default_sides` (team 0, team 1; used when a team has no seat); `structures` (`hq`, `bunker`: unit ids by objective kind, `labels`: unit id by objective label, e.g. `Pillbox`); `capture_s`, `capture_decay_per_s` (progress per second), `depot_heal_per_s` (fraction of max hp per second; 0 = depots do not heal, the shipped value since ADR 0052), `progress_event_s`, `bunker_max_m`; `hq_needs_depot`; `respawn_s` (seconds by tank tier 0..5, non-decreasing), `respawn_ring_m` (respawn offset ring radius, m); `spawn_protection` (`{duration_s, leave_radius_m}`, optional: a respawned tank takes no damage until it fires, leaves the radius or the time is up, B193); match pacing ([ADR 0042](../design/decisions/0042-match-pacing-respawn-super-waves-fountain.md), each optional, no key = off): `respawn_growth` (`{after_s, per_min_s, max_add_s}`: respawn delay = `respawn_s[tier]` + `clamp((match_s - after_s) / 60 * per_min_s, 0, max_add_s)`), `super_waves` (`{lane_reach_m, add: [{slot, count}], hp_mult, damage_mult}`: while a team holds a depot of the enemy's side within `lane_reach_m` of a lane's path, its wave on that lane gets the `add` units appended and `hp_mult` / `damage_mult` on every unit; decided at the wave's spawn tick), `fountain` (`{radius_m, heal_per_s, combat_delay_s}`: own living tanks near their own living HQ heal `heal_per_s` of max hp per second once `combat_delay_s` passed without combat; 0 = heals in combat too); `wave_wreck_s`; `brain` (`think_s`, `follow_gap_m`, `aim_tolerance_deg`, `fan_slots` (lane columns, >= 1), `fan_spacing_m` (column distance), `stop_range_frac` (0..1: a unit with a target walks on until it is within this fraction of its weapon range); [ADR 0048](../design/decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md) wave units never block on a tank, all estimated: `pass_through_after_s` (s a tank must have blocked a unit's step in a row before the unit passes through it; 1.0), `pass_clear_m` (m of free room round the hull before collision with that tank resumes; 1), `avoid_look_m` (how far ahead along its path a unit looks for a tank, 14), `avoid_margin_m` (hull grown by this when looking, 0.5), `avoid_step_m` / `avoid_max_offset_m` (the sideways offsets from its column it tries, 1 / 8 m), `avoid_slope` (at most this many m sideways per m walked, 0.5)). Validator: the key types, unit ids that exist with the right `kind` / `side`, a structure objective (`hq`, `bunker` with a team) without a map obstacle of the same id; a structure's weapon must have `arc_deg` 360. Match setup (`MatchWorld.check`) also refuses a map whose lane starts nearer team 1's HQ than team 0's.

### `economy.json` and `items.json` (match economy)

Used only in match mode ([ADR 0036](../design/decisions/0036-match-economy-and-shop.md); sim: `sim/economy/`, typed by `EconomyRules`).
Optional files: a data dir without them runs match mode with no economy. Both are `estimated`, every numeric key is listed in `estimated`, the
`note` explains each key.

`economy.json`:

| Key | Type | Meaning |
|---|---|---|
| `start_gold` | int >= 0 | gold of every tank at tick 0 |
| `shop_radius_m` | float > 0 | a living tank this close (m) to its own team's `hq` objective point can use the shop (`<=`) |
| `tank_sell_frac` | float 0..1 | optional: an owned, not active, not last tank sells for `floor(frac x (price + fees paid))`; absent = tanks cannot be sold ([spec](../design/specs/progression_overhaul.md#data-schema); the sim reads it from step 1c on) |
| `free_tank_price` | int >= 0 | optional (default 0): the price a price-0 starter counts as for the bounty worth (not for the sale: a free starter sells for its fees only) |
| `wave_share_radius_m` | float > 0 | an enemy wave unit / structure destroyed pays its gold, split (rounded down) among the living tanks of the killing side within this distance of where it died (live 60 m, about the 50 m sight, ADR 0045) |
| `wave_gold` | object | gold by unit `kind` (`armoured_car`, `halftrack`, `at_halftrack`, `truck`, `bunker`, `hq`; all six required, ints >= 0; a pillbox is kind `bunker`) |
| `bounty_base`, `bounty_worth_mult` | int >= 0, float >= 0 | a destroyed tank is worth `bounty_base + bounty_worth_mult * worth` (rounded; computed in integers with `roundi(mult * 1000)` per-mille), worth = price of its active family + the gold fees paid on its upgrades + the **full price** of every stat item carried (`items.json`) |
| `assist_window_s`, `assist_share` | float >= 0, 0..1 | enemy tanks that damaged the victim within the window (inclusive) split `assist_share` of the bounty (per-mille, rounded down); the killer keeps the whole bounty |
| `depot_income`, `depot_tick_s` | int >= 0, float > 0 | every `depot_tick_s` each depot pays `depot_income` to every tank (dead ones too) of its owner |
| `passive` | `{tick_s, base, add, add_every_s, max}` | every `tick_s` every tank gets `min(max, base + add * floor(time / add_every_s))` gold, silently |
| `caps` | array of `{max_team_size, limits, tier_limits}` | ascending `max_team_size`; `limits`: `[{roles: [role, ...], max}]` (roles from `light`/`medium`/`heavy`/`td`/`support`, a group counts the tanks whose active configuration role is in it), `tier_limits`: `[{min_tier, max}]` (at most `max` tanks of that tier or higher). The buyer's own current tank is not counted; dead team tanks are |
| `free_below_tier` | object role -> int | a tank of that role below that tier is neither counted nor checked (`light` / `medium` below tier 2) |

`items.json`: `slots` (int >= 1, inventory slots; 6 live, ADR 0040), `sell_frac` (0..1, an item sells for `floor(full price * sell_frac)` each), `caps` (stat items, below) and `items`, id (snake case)
-> `{kind, name, line, price, max_stack, passive?, consumable?, ...}`: `kind` `repair_kit` (+ `heal_frac` > 0, `duration_s` > 0, `cooldown_s` >= 0: heals that
share of max hp evenly over the duration, cancelled by damage, one item used up per use when `consumable`) or `binoculars` (+ `still_delay_s` >= 0,
`sight_add_m` > 0, `still_speed_mps` > 0: after standing still that long, +sight until the tank moves; `passive: true` items cannot be used, cannot be
`consumable` and are carried at most once; an item of kind `binoculars` must be `passive: true`) or `stat` (below); `line` is the one-line description the shop shows. Validator: key types and ranges, six unlock entries in order from minute 0, every
unit kind in `wave_gold` and no other key, known roles in `caps` / `free_below_tier`, ascending caps tables, the per-kind item keys, `team_size` >= 1.

**Stat items** (`kind: "stat"`, always `passive: true`; ADR 0040, [spec](../design/specs/progression_overhaul.md#step-3-match-items-sim-2026-12-03); sim `StatMods`, applied by `TankDef.compose`). Three forms:

| Form | Keys | Full price (worth, bounty, sale) |
|---|---|---|
| component | `price` | `price` |
| combined item | `components` (exactly two stat item ids), `recipe_price`, optional `level` 1, optional `next` | `recipe_price` + the full prices of its components |
| level item | `from` (the lower level), `level` (2 or 3, one above the lower level), `level_price`, optional `next` | `level_price` + the full price of `from` |

`stats` = `{stat: {flat?, pct?}}` (at least one of the two; **absolute for the item**, a level item replaces the lower level's bonus, it does not add to it). A lower level
may name `next`; the validator checks that `from` and `next` agree, that the links (`components`, `from`) have no loop and that every `components` / `from` / `next` id is a stat
item. Stats (closed list, `StatMods.STATS`): `armour` (mm, every face plate and the roof), `hp` (max hp, rounded with `roundi`, at least 1), `pen` (mm, every round of the gun),
`damage` (gun damage per hit, before the round's `damage_mult`), `speed` (m/s on the top forward speed; reverse speed and acceleration scale by the same ratio), `traverse`
(deg/s, turret), `hull_turn` (deg/s on the standing turn rate; the moving rate scales by the same ratio), `reload` (s; a negative `pct` = faster), `shell_speed` (m/s),
`damage_taken` (multiplier on the damage the tank takes after the armour result and face multiplier, `pct` only: -0.20 = 20 % less), `ricochet_own` (points added to the tank's own
ricochet chance on front hits) and `ricochet_target` (points removed from the chance of the tank this gun hits): both **flat only** (a `pct` is a validator error), fractions (0.04 =
4 points), and their `caps` are the exception: **absolute** points (`caps.ricochet_own` 0.15 = at most 15 points in total, clamped to [0, cap]), not relative to the tank's own value (0).
The overall maximum chance stays in `rules/armour.json` (`ricochet_chance_max`).
**Order and caps:** per stat, `new = (base + sum of flat) * (1 + sum of pct)` over all carried stat items, then limited by `caps[stat]` against the tank's own value `base`:
`caps` = `{stat: number}`, `+0.30` = at most 30 % more (`min(new, base * 1.30)`), `-0.20` (`reload`, `damage_taken`: a negative number above -1) = at most 20 % less
(`max(new, base * 0.80)`); a cap is required for every stat an item uses, positive for the others. The cap is checked per value (each face, each round). A stat item is carried
at most once, a lower level is refused while a higher one is carried, but a combined item and its own components may be carried together (their bonuses sum, then the cap).
Buying a combined or level item consumes the parts the tank holds and pays only the missing ones (`Shop.item_plan`).

### `ai/difficulty.json`

Duel bot profiles (`sim/ai/`, [ai_and_balance](../design/specs/ai_and_balance.md)). Two required blocks, every key
required, all numbers `estimated` first guesses: `levels.easy|normal|hard` (what makes a level different) and `brain`
(constants shared by all levels). Seconds in the data are turned into ticks by the bot.

| `levels.<level>` key | Type | Meaning |
|---|---|---|
| `think_interval_ticks` | int >= 1 | the behaviour is re-chosen this often; steering runs every tick between |
| `reaction_ticks` | int >= 0 | the brain acts on what it saw this many ticks ago |
| `aim_error_deg` | float >= 0 | aim error (uniform +-), redrawn every `brain.aim_error_hold_ticks` and after each shot |
| `lead_accuracy` | float 0..1 | share of the enemy's estimated velocity used to lead the shot |
| `angling_skill` | float 0..1 | blend from square-on (0) to the hull angle with the lowest expected damage (1); 0 = never angles |
| `max_angle_deg` | float >= 0, < 80 | never turn the hull further than this from square-on |
| `retreat_hp_frac` | float 0..1 | retreat below this hp fraction |
| `engage_range_m` | float > 0 | closes in to this distance, then holds position; the fight band of [ADR 0016](../design/decisions/0016-fair-view-vision-range.md) is 40-70 m (live: easy 52, normal 55, hard 65), always below the sight range |
| `fire_range_m` | float > 0 | the farthest this level fires at, while closing in as well as while standing (also capped by `brain.fire_range_frac` x the gun's `max_range_m`); live (game scale, ADR 0045: the old 60 / 90 / 90 x 50/110) easy 27, normal 41, hard 41 |
| `max_bloom_deg` | float > 0 | fires only when the gun's bloom is at most this (or after `bloom_patience_ticks` of waiting, aimed and loaded) |
| `bloom_patience_ticks` | int >= 0 | see above |
| `fire_tolerance` | float > 0 | turret aim tolerance as a share of the target's half width (clamped by `brain.fire_tol_*`) |
| `flank_trigger_frac` | float 0..1 | a flank is considered only while the expected damage share of a shot at the enemy's facing armour is below this and the result is not a penetration (a partial hit or worse), plus the `brain.flank_*` conditions; 0 = never |
| `cover_hp_frac` | float 0..1 | seeks cover below this hp fraction; 0 = hp never triggers it |
| `cover_reload_frac` | float >= 0 | (2.6, replaces `cover_reload_min_s`) seeks cover (a wall within `brain.cover_seek_m`) while the share of the gun's **own** reload still left is above this (live 0.6: right after a shot, until 40 % of the reload has run); 99 = never (easy) |
| `passive_push_s` | float >= 0 | (2.6) pushes in (`push` behaviour) after this many seconds with an enemy in sight **within the bot's fire range** in which nobody shot (no damage taken, no enemy shot seen; the shot is seen `reaction_ticks` late); losing sight resets the count; 0 = never (easy) |

| `brain` key | Type | Meaning |
|---|---|---|
| `think_stagger` | bool, optional (absent = false; data: false) | perf (2b.1): the first think of seat n waits `n mod think_interval_ticks` ticks, so the bots of a match do not all think on the same tick; the interval is unchanged. Off: it shifted duel / match outcomes ([ADR 0046](../design/decisions/0046-bot-think-phase-stagger-and-frame-budget.md)) |
| `velocity_ema` | float 0..1 | smoothing of the enemy velocity estimate from consecutive sightings |
| `extrapolate_max_s` | float >= 0 | how long a lost enemy's last velocity is carried forward |
| `aim_error_hold_ticks` | int >= 1 | how long one aim error draw lasts |
| `angle_samples` | int >= 1 | candidate hull angles per side between square-on and `max_angle_deg` |
| `angle_recompute_ticks` | int >= 1 | how often the best hull angle is searched again |
| `angle_min_gain_frac` | float 0..1 | angling needs at least this share of a hit's damage gained over square-on |
| `min_fire_dmg_frac` | float 0..1 | no shot whose expected damage is below this share of the gun damage (no ricochets / chips) |
| `fire_range_frac` | float 0..1 | only fires inside this share of the gun's max range |
| `fire_tol_min_deg`, `fire_tol_max_deg` | float > 0 | clamp of the aim tolerance (min <= max) |
| `stop_to_fire_s` | float >= 0 | stands still when this little reload is left and the enemy is in sight (bloom) |
| `approach_stop_frac` | float > 0 | closes in to this share of `engage_range_m` |
| `behaviour_hysteresis` | float >= 0 | score bonus for staying in cover |
| `flank_score`, `cover_reload_score`, `cover_hp_score` | float >= 0 | utility scores (engage = 1) |
| `flank_radius_m`, `flank_angle_deg`, `flank_release_mult` | float | flank point distance (about the fight band, 55) and angle off the enemy's heading; the trigger is relaxed by the multiplier while a flank is under way (it is carried on until the shot from here penetrates or the flank goal is reached) |
| `flank_gain_frac` | float 0..1 | the flank position must give a penetration, or this much more expected damage share than the present spot |
| `flank_deficit_frac` | float >= 0 | flank only when the enemy gun's expected damage share on my hull is at least this much above mine on his (a tank that is losing the exchange) |
| `flank_step_deg` | float > 0 | the flank goes round the enemy on the `flank_radius_m` circle, this far (degrees) round from the bot's present bearing per step, instead of straight past it |
| `cover_search_m`, `cover_seek_m`, `cover_commit_s`, `cover_gap_m`, `cover_min_extent_mult` | float | longest trip to cover when retreating; longest trip (> 0) to a wall to hide behind while reloading or damaged (a near wall: a long trip across open ground costs more than it gains); time a started trip is kept; gap between wall and hull front; wall extent needed (x hull width) |
| `hold_arrive_m` | float > 0 | the cover spot counts as reached within this many metres (1.0, tighter than `arrive_m`: the hull is hidden only on the spot; the key kept its old name when the hull-down hold went, ADR 0032) |
| `line_block_s`, `unblock_step_m`, `unblock_max_m`, `unblock_angles`, `unblock_commit_s` | float > 0 / float > 0 / float >= `unblock_step_m` / int >= 1 / float > 0 | (ADR 0032) sidestep out of a blocked line: after the shot has been blocked by a house / wreck on `line_block_s` (1.0) consecutive ticks (and still is from the bot's spot) the bot goes (FLANK behaviour) to the nearest spot, in rings of `unblock_step_m` (5) up to `unblock_max_m` (25) with `unblock_angles` (16) directions, reachable in a straight line and with a shot that ends on the enemy; kept `unblock_commit_s` (4), which is also the back-off after a search that found nothing. Reload / hp cover wins over it. Estimated |
| `push_score`, `push_range_mult` | float | (2.6) the passive-player push: utility score (1.4); the push closes to this x the fighting distance (0.6) |
| `he_min_fire_dmg_frac` | float 0..1 | (2.6) the fire gate for HE guns: share of the gun's damage a hit must do (HE does at least `he_min_mult` of its damage on any hit; live 0.08 against `min_fire_dmg_frac` 0.12) |
| `arc_gun_speed_mps` | float | (2.6) arcing guns: a gun lobs when its muzzle speed is at most this (150 m/s: the L/24 at 110 and the 105s at 90; the validator wants an `arc_classes` entry reaching it). ADR 0032 removed `arc_open_reload_factor`, `arc_seek_mult`, `arc_hold_score`, `arc_roof_pref_m` (they belonged to the hull-down hold) |
| `arc_classes` | object | (2.6) per class `{max_speed_mps, stand_m, range_lo_m, range_hi_m}` (`stand_m` between the two limits): the first class by `max_speed_mps` that the gun's muzzle speed is at most. The class's `stand_m` replaces the level's `engage_range_m` (no hull-down factor: a lob goes over the wall), `range_lo_m` is where it backs off, and `range_lo_m` .. `range_hi_m` the band of its hold spots and the near limit of its push. Live `howitzer` (<= 100 m/s) 48 / 35 / 62 m, `lob` (<= 150) 45 / 32 / 58 m |
| `retreat_safe_m`, `retreat_memory_s`, `retreat_step_m`, `finish_hp_frac` | float | stops retreating this far away (live 110, beyond the sight range); forgets the threat after this long; step of a retreat without cover; keeps fighting when the enemy is below this hp fraction |
| `search_reach_m` | float > 0 | search points count as reached this close |
| `min_range_frac` | float >= 0 | a visible enemy closer than this share of `engage_range_m` makes the bot back off (reverse, front to the enemy) toward the stand-off point; 0 = never (live 0.7) |
| `arrive_m`, `reverse_arc_deg`, `waypoint_reach_m`, `steer_gain` | float > 0 | steering: arrival radius; goals this far off the nose are reached in reverse (retreat); waypoint radius; steer per radian of heading error |
| `probe_len_m`, `probe_angle_deg`, `probe_margin_m`, `path_clearance_m`, `path_check_m`, `bounds_inset_m` | float | probe rays, obstacle margins and the keep-out border of the map |
| `stuck_window_ticks`, `stuck_move_m`, `unstick_ticks` | int / float / int | stuck detector: window, least movement in it, back-off time |
| `stuck_driven_throttle`, `stuck_driven_frac` | float 0..1 | the stuck detector counts a tick as driven above this throttle; stuck needs this share of the window driven |
| `cover_cache_ticks`, `cover_cache_m` | int >= 1, float > 0 | the cover spot is searched again after this many ticks, or when the bot or its enemy moved this far |
| `cover_min_thickness_m`, `cover_anchor_lerp` | float | cover search: thinnest wall (flight path through it) that counts; where on the way from a wall corner to its centre the anchors for the search lie (0..1) |
| `cover_trigger_range_mult`, `cover_arrive_mult` | float > 0 | cover is considered inside this many `engage_range_m`; a started trip is "on the way" until within this many `arrive_m` of the spot |
| `idle_aim_m` | float > 0 | aim point distance straight ahead while there is no target |
| `search_grid_div` | float > 0 | search points sit at this fraction (1 / value) of the map extent from its centre |
| `angle_switch_gain_frac` | float >= 0 | a new hull angle must beat the best one so far by this share of the gun's base damage |
| `whisker_min_throttle`, `probe_speed_s`, `probe_push_gain`, `probe_slow_gain`, `probe_slow_min` | float | steering probes: only active above this throttle; extra probe length per m/s of speed; turn per unit of left/right clearance difference; slow-down from a blocked centre probe (gain, floor 0..1) |
| `brake_margin_mult` | float > 0 | braking-distance safety factor before arriving |
| `align_full_deg`, `align_zero_deg` | float | throttle is full when the goal is within `align_full_deg` of the nose and falls (in the cosine) to 0 at `align_zero_deg` (full < zero < 90) |

### `abilities.json`, `crew.json`, `ai/abilities.json`, `ai/builds.json`

Roadmap 2.4 ([crew_abilities](../design/specs/crew_abilities.md)); all numbers `estimated` first guesses, all four files
optional for the loader (a data dir without them just has no abilities). Accessors: `db.abilities()`, `db.crew()`,
`db.ai("abilities")`, `db.ai("builds")`.

**`abilities.json`** (id `abilities`):

| Key | Type | Meaning |
|---|---|---|
| `role_q` | obj | every roster role (`light`, `medium`, `heavy`, `td`, `support`) -> the id of its **Q** ability (a `slot: "Q"` entry; `scout` counts as `light`) |
| `legacy_ids` | obj | other spelling of an E id in tank data -> ability id: none today (`{}`; the old `apcr_burst` -> `hvap` is gone, nothing used it); the mechanism stays; applied wherever the E id is read, so the sim only sees ability ids |
| `unlock_level` | `{Q, E}` int >= 1 | crew level that unlocks the slot (an ability may carry its own `unlock_level`, see `abilities.<id>`) |
| `stationary` | `{max_speed_mps, max_turn_dps}` | a hull at or below both counts as standing still (Ambush / Observe need it, and break when it is exceeded) |
| `recovery_mult_floor` | 0..1 | lowest total bloom-recovery-time multiplier while an ability shortens it (Quick Lay with Snap Lay) |
| `abilities.<id>` | obj | `name`, `slot` (`Q` / `E`), `effect` (`buff`, `smoke`, `ambush`, `aura`, `prepared_shot`, `smoke_shell` (aimed), `deploy` (artillery mode), and the not built `construction`, `recovery_assist`, `secondary_gun`), `implemented` (false = every use refused `not_implemented`), `cooldown_s` > 0, `lock_group?` (abilities sharing a group share one cooldown), `unlock_level?` (int >= 1: the crew level that unlocks this ability instead of its slot's; `deploy` is 1, `AbilityRules.unlock_of`), `params` (per ability, see below), `note?` |
| `statuses.blinded` | obj | `duration_s`, `blind_sight_m` (sight while blinded), `immunity_s` (no re-blind after it ends) |
| `statuses.ambushed` | obj | `sight_cap_m`: enemies see an active ambush only this close |
| `statuses.smoke` | obj | `inside_sight_m`: two tanks in the same cloud see each other only this close |

Params of the implemented abilities (the code knows these ids; `needs_*` flags optional): `sprint` {duration_s, fwd_rev_speed_mult,
accel_mult, no_fire}; `smoke_screen` / `smoke_dischargers` {radius_m, form_s, duration_s, offset_m}; `smoke_shell` {range_m, radius_m, form_s, duration_s}; `brace` {duration_s, ricochet_add (fraction:
+0.25 = +25 ricochet points on front hits while it runs); `ricochet_add` is required, the old `partial_damage_mult` is retired: an error "Brace adds ricochet points since ADR 0050; use ricochet_add")}; `ambush` {arm_s, duration_s, first_shot_disp_mult, needs_stationary}; `repair_aura` {duration_s, radius_m,
heal_frac_s (of the recipient's max HP per second), needs_los}; `observe` {duration_s, sight_add_m, needs_stationary};
`stabilizer` / `moving_fire` {duration_s, moving_disp_mult, recovery_mult}; `quick_lay` {duration_s, recovery_mult};
`vision_port_shot` {window_s, disp_mult, on_front_hit: "blinded"}; `precision_shot` {window_s, disp_mult}; `hvap` {window_s,
charges, ammo (the gun's `ammo.<kind>` table)}; `fighting_withdrawal`
{duration_s, rev_speed_mult, rev_accel_mult}; `steady_advance` {duration_s, moving_disp_mult, max_speed_frac}; `deploy` {deploy_s, pack_s, deployed_turn_mult (0..1, of the hull turn rate while deployed), needs_stationary} (E while standing still deploys, E while deployed packs up; no driving in any phase; its `cooldown_s` is only the schema's positive number, 0.1 s).
Validator: **every configuration's** `abilities.E` (planned ones too; the implicit `stock` configuration's is the tank's top-level `abilities.E`), through `legacy_ids`, must be an existing `slot: "E"` ability (when `abilities.json` is loaded);
`role_q` entries must be `slot: "Q"` abilities; an `implemented` ability must be one the sim has code for and carry its params.

**`crew.json`** (id `crew`): `max_level` (int), `xp_to_next` (array of `max_level - 1` numbers: XP from level i+1 to i+2),
`xp` {damage_per_100, kill, assist, assist_window_s, wave_kill, depot_capture}, `offer_count` (no pick timeout: picks wait for the player, ADR 0048),
`field_repairs_delay_s`, `skills.<id>`: `member` (`loader`, `gunner`, `driver`, `commander`, `radio`), `name`, `ranks` (stat ->
array of 1..3 numbers, **the total at each rank**, all arrays of a skill the same length; stats: `reload_mult`, `prep_add_s`,
`base_disp_mult`, `recovery_mult`, `moving_disp_mult`, `speed_mult`, `turn_mult`, `sight_add_m`, `regen_frac_s`,
`request_delay_add_s`, `silence_cap_mult`), `implemented?` (false = never offered, can't be set), `abilities?` (ability ids the
skill modifies; checked), `line?` (the one-line text of the crew menu entry; view only, the sim ignores it). The sim ([spec](../design/specs/crew_abilities.md#part-2-crew-xp-levels-picks-skills-roadmap-24)) applies
`reload_mult` / `base_disp_mult` to the gun, `speed_mult` to both top speeds, `turn_mult` to both turn rates, `sight_add_m` to
`vision_m`; `recovery_mult` / `moving_disp_mult` / `regen_frac_s` / `prep_add_s` go to their own `TankDef` fields (they take part in
the abilities' strongest-of rules); `request_delay_add_s` / `silence_cap_mult` are not applied yet. Offers draw from the
implemented skills below max rank, sorted by id.

**`ai/abilities.json`** (id `abilities`): `rules.<ability id>` = `{when, ...}`; `when` is one of `retreating` {hp_frac},
`taking_fire` {recent_s}, `holding_still`, `allies_hurt` {missing_frac}, `after_turn` {turn_deg, window_s, reload_left_s},
`front_shot` {reload_left_s, front_arc_deg}, `shot_ready` {reload_left_s}, `moving_shot` {reload_left_s}, `watching`, `never`, and since 2.6
`withdrawing` {hp_frac, recent_s, min_goal_m} (retreating, or crossing open ground to a spot under fire: hit, or an enemy in sight seen firing, within `recent_s`), `hit_recently` {recent_s}, `front_threat` {recent_s, front_arc_deg} (the nearest visible enemy in fire range lies within `front_arc_deg` of the bot's hull forward, and the bot was hit or an enemy in sight fired within `recent_s`; Brace),
`holding_spot`, `hvap_needed` {reload_left_s}, `precise_shot` {reload_left_s, min_range_m}, `advancing` {reload_left_s},
`screening` {hp_frac, recent_s, reload_min_s, place_frac} (the aimed Smoke Shell: an enemy in sight and retreating / hp below `hp_frac`, or hit within `recent_s` with more than `reload_min_s` of reload left; thrown `place_frac` of the way to the enemy)
(the bots implement the conditions, [table with the exact meaning](../design/specs/ai_and_balance.md#sandbox-bots-26-behaviour);
params are exactly the listed ones, required). `front_shot` now also needs a lined-up frontal pen / partial on an enemy that is not
blinded or immune. Unknown ability ids are errors.

**`ai/builds.json`** (id `builds`): `builds.<role>` = ordered list of implemented crew skill ids, one per roster role (all five
required); the bot takes the offered skill that comes first, else the first offer.

**`ai/builds.json` `shop`** (roadmap 3.7, optional for the loader, required by the match bots; [BotShopper](../sim/ai/bot_shopper.gd)):
`plans.<side>.<role>` = ordered steps `{family, config?, gun?}` (a built, non-`planned` family of that side's roster, a built configuration
of it, and a `gun` on that configuration's line, the stock configuration's when `config` is absent; the validator rejects unknown / planned ones; interim steps of another role stand in until the role exists at that tier, e.g.
Germany heavy = `pz3` then the `brummbaer` tank; a conversion is a family of its own, bought with `buy_tank`); `fallback_roles.<role>` = roles tried in order when the next step is refused for `cap`
(the bot remembers the one it took); `upgrades.<role>` = order of kinds for the active tank, **each occurrence one purchase** (repeats allowed): the kinds `hull` (next hull step), `gun` (the step's pinned gun, else the line's upgrade), `ammo` (next round of the fitted gun's `ammo` list);
`items` = item ids it keeps one of (`repair_kit`); `stat_items` (optional) = `{role: [stat item ids]}`, the goals of the role in order (ids of `items.json` with `kind` `stat`, no duplicates; a goal may be a combined or level item: the bot buys the whole when it can, else the cheapest affordable missing part, then the combine; done when it carries the goal, a higher level or an item built from it; it waits for the first goal it cannot afford (or the reserve holds back) and skips one the shop refuses for slots; bought after the tank, upgrades and `items`, under the same saving rule); `stat_items_reserve_plan_tank` (optional bool, default false = as before): when true a stat item is bought only from the gold **above the full price of the plan tank the bot waits for** (from the first tick, not only inside the `shop_save_window_s` window), so items cannot starve the tank plan; the repair kit keeps the normal rule.

### `rules/skirmish.json` and `ai/skirmish.json` (skirmish)

Used only when a match is set up with `MatchSetup.skirmish` ([progression as built](../design/specs/progression.md#skirmish-adr-0043-sim--data--game)); all values
`estimated`. `rules/skirmish.json` (`MatchRules.from_skirmish`, validator `_SKIRMISH_RULES_SCHEMA` + `kill_score` check):

| Key | Type | Meaning |
|---|---|---|
| `features` | `{waves, economy}` bools | which layers of the lane match run; both `false` in the shipped file (no waves, no gold / shop / items / tier clock). A skirmish with a feature on is refused by `MatchWorld.check`: only the lane match runs them. A skirmish never has HQ / bunker units or depots (no flag: the skirmish world is built without) |
| `respawn_s` | number > 0 | the one fixed respawn delay in seconds (any tank tier, no growth with match time) |
| `respawn_ring_m` | number >= 0 | tanks beyond the map's `hq` start places respawn on rings of this radius round the team's spawn (as in `match.json`) |
| `spawn_protection` | `{duration_s > 0, leave_radius_m > 0}`, optional (absent = off), estimated | B193: a respawned tank takes no damage until it fires, is farther than `leave_radius_m` (m) from its spawn point, or `duration_s` (seconds) have passed; never at the match start ([progression](../design/specs/progression.md#skirmish-adr-0043-sim--data--game)). Same block in `match.json` |
| `kill_score` | `{"<tanks per team>": kills >= 1}`, at least one entry | kills the first team needs; a team size without an entry uses the entry of the largest smaller size (the smallest entry when below all) |

`ai/skirmish.json` (`SkirmishBot`, [spec](../design/specs/ai_and_balance.md#skirmish-bots-adr-0043-simaiskirmish_botgd-dataaiskirmishjson)) `brain`: `focus_lowest`
(bool, shoot the lowest-hp enemy tank in fire range), `spread_m` (sideways stand-off offset per team place), `soft_range_m` / `soft_margin_m` / `soft_s` (allied tanks
and wrecks as moving obstacles the steering goes round), `view_s` / `view_jump_m` (how long the team's picture of the enemy is reused, and the move that drops it),
`spawn_keepout_m` (metres round the places the enemy team spawns on where the bots neither search nor park; a visible enemy is still shot at, not scaled with the Range preset).
The skirmish view keys: `view/duel.json` `skirmish` (`map`, `start`, `default_teams`, `default_tier`, `tiers`) and `default_mode` `skirmish`; `view/hud.json`
`skirmish` (`top_px`, `font_size`, `color`, `text` = the score line "Kills %d : %d", own team first). `view/duel.json` `teams` now has `2v2` (shared by Match and Skirmish).

### `rules/ranges.json` (engagement-range presets)

ADR 0043 / 0045 (`sim/core/range_presets.gd`, validator `_RANGES_RULES_SCHEMA` + `_check_ranges_rules` + `_check_ranges_references` + `_check_gun_ranges_vs_sight`); `estimated`. **The data is written at the game
scale** (tank sight 50 m, gun ranges 35-50 m by class, bot distances for that scale); `short` is the data (both multipliers exactly 1, nothing scaled) and the default of every mode. A match picks one preset
(`MatchSetup.range_preset`, `--range=`, the start panel's Range, every mode) and its two multipliers, `range_scale = range_mult` (guns, bot distances, Smoke Shell range, arc gravity)
and `sight_scale = sight_mult` (sight of tanks and units, Eagle Eye, binoculars, sight-type ability numbers), multiply the listed distances at match build (`medium` / `long`, for comparison). Without the file only `short` exists.

| Key | Type | Meaning |
|---|---|---|
| `arc_gravity_exp` | number >= 0 | the gravity of the arcing guns (gun `arcing: true`; their `gravity_mult` is baked for the game scale) is multiplied by range_mult ^ -exp (1: by 1 / range_mult at medium / long); 0 = off |
| `presets` | `{id: {label, range_mult, sight_mult, camera_fit}}` | `range_mult` (> 0) and `sight_mult` (> 0), `range_mult` not above `sight_mult` (no gun reaches past its tank's sight, [ADR 0016](../design/decisions/0016-fair-view-vision-range.md)); `label`: the start panel entry; `camera_fit`: the follow camera derives its zoom rectangles from the sight (`view/camera.json` `follow.default_from_sight`). Must have `short` with both multipliers 1 (live: medium 1.4 / 1.4, long 2.0 / 2.0) |
| `defaults` | `{duel, match, skirmish: preset id}` | the preset each mode starts with (all `short`) |
| `ai_scaled` | `{levels, brain, arc_classes: [key names], abilities: {rule id: [key names]}}` | the bot distances multiplied by `range_mult`: keys of `ai/difficulty.json` `levels.*` / `brain` / `brain.arc_classes.*` and of the `ai/abilities.json` rules (checked to exist as numbers). The list of what is **not** scaled is in the file's `note` and in [ai_and_balance](../design/specs/ai_and_balance.md#bot-distances-at-the-game-scale-adr-0043-0045-rulesrangesjson-ai_scaled) |
| `ability_scaled` | `{params: {ability id: [keys]}, statuses: {status id: [keys]}}` | the `abilities.json` numbers multiplied by `range_scale` (the Smoke Shell's `range_m`). A gun's `deployed.max_range_m` / `min_range_m` are scaled by `range_scale` too (in `GunDef.from_dict_deployed`, with the arc gravity), `splash_radius_m` and `dispersion_m_per_100m` are not |
| `sight_scaled` | `{params: {ability id: [keys]}, statuses: {status id: [keys]}}` | the `abilities.json` numbers multiplied by `sight_scale` (Observe's `sight_add_m`, `blinded.blind_sight_m`, `ambushed.sight_cap_m`) |

Sight (`rules/sim.json` `vision.default_m` and a tank's `vision_m`, the `sight_m` of units, `sight_scale`; also the crew skill Eagle Eye and the binoculars item) and every gun's `max_range_m` (`range_scale`) are always scaled (by 1 at `short`). `view/camera.json` `follow.default_from_sight` (`fit_frac`, `margin_m`, `far_mult`, `close_max_frac`)
is the camera half ([controls_camera](../design/specs/controls_camera.md#engagement-range-the-range-option-and-the-default-zoom-that-follows-the-sight-adr-0043)).

### `ai/match.json`

The match brain ([MatchBot](../sim/ai/match_bot.gd), [spec](../design/specs/ai_and_balance.md#match-brain-37-sim)); behaviour only, every number
`estimated`. Top level: `roles_by_slot` (role of the n-th tank of a team; the human is seat 0 = slot 0 of team 0), `lane_by_role` (role ->
lane indices for the 1st, 2nd, ... bot of that role, modulo the map's lane count; live: 3v3 goes 2 + 1 and 5v5 2 + 3 over the two lanes, the human counted in), `front_offset_m` (role -> metres its lane goal lies ahead
of its own wave front, negative = behind), `unit_priority` (unit kinds in shooting order), `depot_keeper_slots` (team slots that keep standing in the ring of a held enemy-side depot), `think_s`, `levels.<easy|normal|hard>`
(`recall_hp_frac` above the duel's `retreat_hp_frac`, `heal_until_frac`, `fight_m` (live 27 / 41 / 41 = the duel's `fire_range_m`), `focus_lowest` true / false) and `brain` (the shared keys:
`lane_lateral_m`, `lane_stagger_m`, `rally_s_m`, `front_rank`, `lead_early_m` / `lead_late_m` / `lead_after_s`, `hold_back_m`, `front_decay_mps`,
`goal_arrive_m`, `fight_linger_s`, `unit_min_m`, `struct_stand_m` (live 32: inside every gun's range), `capture_gate_m`, `push_min_alive`, `push_advantage`, `push_commit_s`, `push_join_m`, `late_push_after_s`, `late_push_advantage`, `siege_after_s`, `siege_scan_m`, `siege_clear_s`, `siege_group_m`, `siege_group_min`, `push_fight_m`, `stall_s`, `via_s`, `via_step_m`, `capture_ring_frac`, `recall_cooldown_s`, `hq_wait_s`, `heal_combat_s`, `heal_combat_block_s` (B273: seconds a bot may hold in a fountain ring without healing because it keeps being hit before it gives the recall up and fights; seconds it then does not recall again; both >= 0, estimated),
`kit_use_hp_frac`, `defend_depot_progress`, `defend_range_m`, `defend_hq_window_s`, `hq_guard_m`, `shop_trip_gap_s`, `shop_trip_window_s`, `shop_trip_clear_m`, `shop_save_window_s`,
`shop_kit_min_tier`, `shop_idle_slots`, `aim_error_scale`, `shop_arrive_m`, `depot_hold_frac`, `engage_side_frac`, `struct_min_dmg_frac`, `soft_range_m`, `soft_margin_m`, `hq_guard_radius_m`, `unit_backoff_m`, `ring_stagger_frac`, `stall_*` (move, sample, goal margin, on road, spawn), `view_enemy_ticks`, `view_unit_ticks`, `view_jump_m`; and the optional **artillery reactions** (`artillery-match`, all estimated, all-or-none, match distances not scaled by the
range presets): `arty_near_m` (live 12: an enemy ground-aimed shell ending this close to a bot that is not fighting makes it leave; absent / 0 = no
leave and no keep-out), `arty_leave_m` (25: back along its lane, else straight away from the impact), `arty_avoid_radius_m` (20, above `arty_near_m`: the keep-out
circle round an impact and where a leave ends), `arty_leave_max_s` (6), `arty_avoid_s` (20: how long goals inside a remembered circle are moved to its edge), `arty_keep_n` (3: newest
impacts kept), `arty_hunt_roles` (`["light", "medium"]`: tank roles that hunt a revealed deployed gun; empty / absent = no hunting), `arty_hunt_max_s` (45),
`arty_hunt_arrive_m` (8)); the file's `note` explains each. The validator checks the types, that roles /
lane lists / unit kinds (and `arty_hunt_roles`) are valid, `heal_until_frac` above `recall_hp_frac`, `recall_hp_frac` above the level's `retreat_hp_frac`, that the `arty_*` keys come all together and
that `arty_avoid_radius_m` lies above `arty_near_m`.

### `view/*.json`

Read by `game/` only (`db.view("camera")`, `has_view`, `view_names`); no sim rule depends on them. All `"source": "estimated"`
(tuned by feel). Every key the game reads is required by the validator (types: float >= 0 unless stated, `pos` = > 0,
colour = `[r, g, b]` or `[r, g, b, a]` with values 0..1); extra keys are allowed. A missing file only matters to the duel scene,
which refuses to start without `duel`, `camera`, `controls`, `world`, `hud`, `effects`, `audio`, `models`.

| File | Keys |
|---|---|
| `duel.json` | `max_steps_per_frame` (int >= 1, spiral guard), `max_sim_ms_per_frame` (ms of sim ticks one frame may run to catch up, the first due tick always runs, the rest of the owed time is dropped: slow motion, not a freeze; 0 = no time limit; `StepBudget`), `default_map`, `default_player_tank`, `default_target_tank`, `default_start`, `default_opponent` (`still` / `easy` / `normal` / `hard`, who plays seat 1), `player_team`, `target_team` (int), `demo_gap_m` (`--demo` stops this close), `max_fps` (int, 0 = uncapped), optional `default_loadouts` (object: tank id -> `{configuration?, gun?}`, the loadout the duel scene gives a seat of that tank; live `pz4g` -> `{configuration: long_75, gun: kwk40_l48}`, `m4_75` -> `{configuration: gun_75}`, so the duel keeps its feel). Cross-checked: the map, both tanks and the start exist, every `default_loadouts` tank exists and its loadout passes the loadout rules (configuration, its gun) |
| `camera.json` | `follow`: `pitch_deg`, `fov_deg` (vertical, always `KEEP_HEIGHT`: there is no horizontal-fov clamp), `near_m`, `far_m`, `focus_height_m`, `zoom_rects_m.{close,default,far}` (`[east_west_m, north_south_m]`, both > 0, ordered close <= default <= far on both sides: the world rectangle the camera fits on every screen, [ADR 0016](../design/decisions/0016-fair-view-vision-range.md); the validator requires far >= 2 x `rules/sim.json vision.default_m` in both dimensions so the whole sight circle fits; a tank with its own larger `vision_m` is not checked), `default_from_sight` (optional, ADR 0043: `fit_frac` > 0, `margin_m` >= 0, `far_mult` >= 1, `close_max_frac` <= 1: for a range preset with `camera_fit` the default rectangle is as tall as the sight circle x `fit_frac` + 2 x `margin_m` with the ratio of `zoom_rects_m.default`, far = `far_mult` x default, close capped at `close_max_frac` x default; otherwise the fixed `zoom_rects_m`), `zoom_default` (0..1, the zoom position of the default rectangle and the start zoom), `zoom_step` (zoom position per wheel step), `zoom_smooth_time_s`, `lookahead_scale.{close,default,far}` (look-ahead multiplier at the three zoom keys), `lookahead_x_m`, `lookahead_z_m`, `precise_lookahead_x_m`, `precise_lookahead_z_m` (look-ahead at the screen edge at the default zoom, RMB blends to `precise_*`), `precise_blend_time_s`, `offset_smooth_time_s`, `safe_margin` (0..1, own tank stays this far inside the screen); `third_person`: `back_m`, `up_m`, `look_at_m`, `look_at_height_m`, `fov_deg`, `aim_distance_m`, `mouse_deg_per_px`. Removed with ADR 0016: `distance_m`, `max_h_fov_deg` (both cameras), `precise_zoom`, `zoom_min`, `zoom_max` |
| `controls.json` | `fps_key` (OS key name, the fps readout, F5); `scheme_b`: `deadband_deg`, `full_steer_deg`, `slow_start_deg`, `stop_deg`, `min_throttle`; `abilities`: `keys.{Q,E}` (OS key names of the two ability slots, physical keys), `pick_keys` (the keys of the 1st-3rd crew menu entry, only while the menu is open; otherwise the item keys), `crew_menu_key` (opens / closes the crew menu, C; ADR 0048); `aim_leash` (ADR 0048): `enabled_default` (bool, the Esc menu option's first value), `method` (`virtual` = mouse captured + virtual cursor, `warp` = visible pointer warped back), `range_factor` (the aim cursor stays within the gun's max range x this around the own tank), `inset_m` (how far inside the circle it is put), `max_event_px` (a single motion event longer than this is ignored) |
| `sandbox.json` | The duel's sandbox defaults (roadmap 2.5): `abilities_enabled` (`MatchSetup.abilities_enabled`), `bot_abilities` (the opponent bot uses its abilities), `crew_xp` (`MatchSetup.crew_xp`), `crew_level` (int >= 1, the start crew level of both seats), `pen_spread` (bool, optional, default on: the sandbox pen-spread switch; off writes 0 into the match's armour rules). The command line (`--abilities`, `--bot-abilities`, `--crew-xp`, `--crew-level`) overrides them per run |
| `world.json` | `ground` (`color`, `grid_color`, `cell_m`, `outer_color`, `outer_margin_m`), `boundary` (`height_m`, `thickness_m`, `color`), `obstacles` (`low_height_m`, `high_height_m`, `low_color`, `high_color`, `roof_color`), `tank` (`colors.<side>.{hull,turret,nose,barrel}`, `wreck_color`, `wreck_turret_color`, `player_marker_color`, `ally_marker_color` (a same-team bot, B179), `enemy_marker_color`, `marker_pad_m`, `marker_height_m`, `barrel_radius_per_mm`, `track_height_frac`, `track_width_m`, `track_color`, `nose_overlap_m`, `hit_height_hull_frac`, `hit_height_turret_frac`), `light` (`sun_energy`, `sun_pitch_deg`, `sun_yaw_deg`, `sun_angular_distance_deg` (soft shadow edge), `shadows` (bool), `shadow_splits` (1 / 2 / 4), `shadow_blur`, `shadow_max_distance_m` (cap of the shadow range, from the camera), `shadow_range_cam_factor` (the duel sets the range to camera distance x this, at most `shadow_max_distance_m`; 0 = always the cap: the visible ground lies 0.85-1.45 camera distances away, so a short range keeps the shadow texels small), `shadow_third_person_m` (range in third person), `shadow_split_1/2/3` (PSSM split positions as fractions of the range, used with 4 splits), `shadow_blend_splits`, `shadow_fade_start`, `shadow_pancake_size_m`, `shadow_bias`, `shadow_normal_bias`, `ambient_source` (`sky` = the scene's ProceduralSky, else a flat colour), `ambient_sky_contribution`, `ambient_energy`, `tonemap` (`linear` / `reinhard` / `filmic` / `aces` / `agx`), `exposure`, `ssao.{enabled, radius, intensity, power, detail, horizon, sharpness, light_affect}`; applied by `game/view/world_light.gd` to the duel and boot scenes; the sky colours stay in the `.tscn`; the shadow map size and filter are project settings (`project.godot` `rendering/lights_and_shadows/directional_shadow`: 4096 (8192 sharpens the edges a little more but cost ~35 fps on the 1080 Ti), soft filter quality 3); [art_style in game](../design/specs/art_style.md#in-game-2026-11-30)) |
| `hud.json` | `font_size`, `toast_s`, `hp_bar`, `reticle` (`range_text_size`; `range_text_size_deployed` is the size of the "68 m  2.7 s" text of a deployed, ground-aimed gun, whose camera is far out), `cursor` (`mode` `custom_visible` | `confined_hidden`, `dot_px`, `outline_px`, `color`, `outline_color`; [controls_camera as built](../design/specs/controls_camera.md#as-built)), `reload_ring`, `enemy_bar`, `tank_marker` (far-zoom team squares: `min_px` hull length below which they show, `fade_px`, `size_px`, `outline_px`, `outline_color`, `own_color`, `ally_color`, `enemy_color`), `sight_ring` (`color`, `width_m`, `min_px` on screen, `height_m`, `segments`), `edge_arrow` (`margin_px`, `size_px`, `color`, `outline_color`, `font_size`, `show_distance`, `flash_color`, `flash_s`, `flash_scale`), `hit_direction` (hit from an unseen shooter: `radius_px`, `arc_deg`, `width_px`, `arrow_px`, `color`, `duration_s`), `hit_marker` (`duration_s`, `rise_px`, `font_size`, `show_numbers` (number line on the marker, default true), `templates.<result>` (marker text per result, placeholders `{name}` `{damage}` `{pct}` `{pen}` `{eff}`), `generic_text` / `generic_color` (the marker of an own hit on an unseen enemy), `lift_m`, `stack_step_px`, `stack_radius_m`, `outline_px`, `outline_color`, `colors.<result>`, `texts.<result>`), `menu` (panel and button colours, `border_px`, `corner_px`, font colours, `seed_font_size`, `seed_color`), `text_outline_px`, `text_outline_color`, `kill_feed`, `indicator`, `bot_debug` (F3 overlay: `font_size`, `left_px`, `top_px`, `color`, `error_color`, `marker_radius_px`, `marker_line_px`, `marker_color`, `marker_font_size`, `tag_text` / `tag_text_skirmish` (the label under a bot: id, role, lane, mode; a skirmish bot has no lane)), `hitbox_overlay` (F4 hit-box wireframes, [controls_camera as built](../design/specs/controls_camera.md#as-built): `key` label, `hull_color`, `turret_color`, `marker_color` (pivot / muzzle crosses), `cross_m`), `end_banner` (`y_frac` 0..1 of the screen height the banner sits at, `font_size`, `sub_font_size`, `win_color`, `lose_color`), `outline` (`colors.<result>`, `hidden_color`, `hull_pad_m`, `hull_thickness_m`, `height_m`, `update_hz`; one ring on the hull, [ADR 0023](../design/decisions/0023-one-armour-set-per-tank.md)), `aim_line` (the predicted shell path, [tank_combat as built](../design/specs/tank_combat.md#reticle-aim-line-spread-circle-and-bot-arc-aiming-22-ballistics-part-2): `color`, `blocked_color`, `width_px`, `beyond_alpha` 0..1 (alpha factor of the part past the aim point), `landing_radius_px`, `landing_line_px`, `blocked_mark_px` (half size of the X), `blocked_line_px`), `spread_circle` (the current dispersion at the aim point: `color`, `fill_color`, `width_px`, `segments`, `min_semi_axis_m`), `ability_ui` (the Q / E circles `icon_px`, `gap_px` from the HP bar, ring / shade / text colours, `flash_*` (refused use), `status_row.*`, `crew.*` (level / XP line, `pending_format` = the `+n [C]` marker of waiting crew picks), `ambush_label.*`, `texts.<refusal reason>` with `{s}` `{level}` `{name}`, `icons.<ability id>.{shape, color}` (shape one of `chevron cloud shield eye cross target bullet back gyro block`; an ability without an entry draws a grey block, a test checks the real data)), `blinded_tag` (`text`, `font_size`, `color`, `offset_px`, `show_time`), `blind_overlay` (dim, vignette, cracks, label), `crew_menu` (the crew menu opened with C: panel and row sizes, `gap_px` above the tank cluster, `texts`), `hit_log` (`enabled`, `max_lines`, `duration_s`, `fade_s`, `font_size`, `line_px`, `right_px`, `top_px`, `you_text`, `unseen_text`, `line` / `generic_line` templates with `{from} {to} {part} {face} {result}`), `stat_cards` (the ALT cards: layout `offset_px` `gap_px` `pad_px` `min_width_px` `line_height` `border_px`, fonts, colours incl. `verdict_colors.{pen,partial,none}`, `armour_label`, `face_labels.*`, `gun_template` / `gun_template_no_range`), `forward_marker` (`enabled`, `size_m`, `thickness_m`, `ahead_m`, `height_m`, `min_px`, `color`, `outline_color`, `outline_extra_m`), `spread_preview` (`readout` `always` (default: the percent number at the reticle, corrected 2026-12-03) | `alt` (only while Alt is held) | `off` (never); the band is always drawn, ADR 0048 amendment 2026-12-03; `note` says so), `yaw_rays` / `vertical_rays` sample grid, `resample_ms`, `result_colors.{pen, partial_high, partial_low, chip, ricochet, none}` (the line / band colour = the predicted armour result), `obstruction_color`, `warn_mark_px` / `warn_line_px` (radius / width of the obstruction ring), `dash_half_m` / `dash_m` / `dash_gap_m` / `dash_line_px` (dashed segment on the line), `band_alpha` / `band_min_half_m`, `texts.{pen, partial, chip, ricochet, damage, bounce, clear}` (the three rows of the readout at the cursor, ADR 0048 amendment 2026-12-04: row 1 pen / partial printf round(r x 100) or the word chip / ricochet, row 2 `damage` printf the damage, row 3 `bounce` printf the ricochet chance %, an empty slot when 0; `clear` = the clear share line), `text_size` / `row_dy_px` (line spacing of the rows) / `row_max.{percent, damage, bounce}` (worst-case numbers: the range text sits right of the widest row the formats can make with them, a fixed x) / `text_w_px`, `clear_text_size` / `clear_color`); [controls_camera screen feedback](../design/specs/controls_camera.md#screen-feedback-2026-11-30-davids-sandbox-feedback-approvals-a10---a11); sizes in px at the 1920x1080 base |
| `fog.json` | Fog of war ([ADR 0016](../design/decisions/0016-fair-view-vision-range.md) amendment): `enabled` (CLI `--fog` overrides), `strength` 0..1, `color`, `edge_soft_m`, `mask_px_per_m`, `margin_m` (mask reach past the map bounds), `update_hz`, `circle_segments` (32), `refine_tol_m` (0.5; passed to `VisionShape`, default 0.1), `shape_budget` / `min_move_m` (a mask update casts the own tank plus at most `shape_budget` other viewers that moved >= `min_move_m`; the rest are drawn shifted, `FogShapeCache`), `lit_grow_m`, `hide_sight_ring` |
| `effects.json` | `muzzle_flash`, `tracer` (`width_m`, `streak_len_m`, `min_px` / `min_len_px` minimum on-screen width / length, `color`), `dust`, `trail_dust` (dust behind a driving tank: `min_speed_mps`, `full_speed_mps`, `min_scale`, `count`, `lifetime_s`, `size_m`, `speed_mps`, `color`, `spread_deg`, `gravity_mps2`, `height_m`), `wall`, `hit.<result>`, `hit_shape` (spread, gravity shared by the hit bursts), `bounce`, `destroyed`, `wreck_smoke`, `smoke_cloud` (smoke areas: `puffs_per_m2`, `puff_min`, `puff_max`, `puff_size_frac`, `height_min_m`, `height_max_m`, `color`, `texture_px`, `puff_mid`, `puff_mid_alpha`, `spread_from`, `fade_out_s`, `drift_mps`, `ground_alpha`, `ground_color`, `seed`), `particles` (shared burst shaping; `puff_texture_px`, `puff_mid`, `puff_mid_alpha`: the soft round radial-gradient puff every particle uses), `shake` (`own_shot_per_100mm`, `hit_taken_per_100mm`, `result_mult.<result>`, `destroyed`, `decay_per_s`, `max_offset_m`) |
| `audio.json` | `unit_size_m`, `max_distance_m`, `listener_height_m`, `sound_height_m`, `cues.<cue>.{files, volume_db}` (`fire_20`, `fire_37` also with an optional `pitch`, `fire_75`, `fire_88`, `reload_done`, `pen`, `partial`, `chip`, `ricochet`, `ground`, `wall`, `tank_destroyed`), `fire_by_caliber_mm` (caliber string -> fire cue, nearest key wins, a tie takes the lower key; every value must be one of `cues`; keys 8 / 12 / 20 / 37 / 50 / 75 / 88: 12.7-20 mm `fire_20`, 37-40 `fire_37`, 8 mm and 50-81 `fire_75`, 88+ `fire_88`; `pitch` is honoured by world cues too), `engine` (`idle_file`, `drive_file`, `idle_db`, `drive_db`, `enemy_offset_db`, `silent_db`, `drive_full_speed_frac`, `pitch_min`, `pitch_max`, `idle_pitch`, plus the engine load keys `turn_load` 0..1 (weight of the pivot yaw rate), `command_load` 0..1 (weight of the held throttle / steer) and `load_smooth_s` >= 0 (exponential smoothing; profiles may overlay them; `AudioMath.engine_load`)); `mix` (global, a profile cannot overlay it, optional: without it there are no buses or sliders; `limiter_ceiling_db` <= 0 of the one hard limiter on Master, `slider_min_db` < `slider_max_db` and `slider_step_db` > 0 of the Esc menu volume sliders, `preview_engine_s` > 0, `buses[]` = `{id, bus, label, default_db}` with unique ids and Godot names, `default_db` inside the slider range, exactly one `master` entry on the bus `Master`; `cue_bus_by_prefix` cue-name prefix -> bus id (`fire_` -> `guns`), `default_cue_bus`, `engine_bus` (ids of non-master buses), `preview_cue_by_bus` bus id -> cue name or `fire` = the own tank's fire cue; validated by `AudioMix.validate` inside `AudioProfiles.validate`, not by `DataDB`); optional `profiles.<name>` = opt-in sound sets, each an independent overlay on the base bank (no inheritance, `original` is reserved for the base) with only these sections: `cues.<cue>` (an existing cue may change `files` / `volume_db` / `pitch` (finite, > 0); a NEW cue needs non-empty `files` and `volume_db`, `pitch` optional), `fire_by_caliber_mm` (replaces the base map wholesale: numeric-string keys, every value a cue of the merged bank) and `engine` (existing fields only; `drive_full_speed_frac` in (0, 1], pitches > 0 and ordered). Files are `res://assets/audio/` WAV / OGG / MP3 that load. A bad overlay or ANY missing stream rejects the whole profile: the game warns and uses the complete original bank. Validation of `view/audio.json`: `DataDB` checks the base bank; `tools/validate_data.sh` also runs `AudioProfiles.validate` (every profile, streams included). Selected with `--audio-profile=<name>` or the Esc menu Settings page "Sound set" ([audio as built](../design/specs/controls_camera.md#as-built)) |
| `crew_voice.json` | Crew voice lines of the own tank (view only, [spec](../design/specs/crew_voice.md)): `res_dir`, `local_dir_default` (env `PL_LOCAL_AUDIO_DIR` wins), `bus` (a bus id of `audio.json` `mix`), `default_set`, `voice_sets[]` = `{id, label, where: none/res/local, banks[], volume_db?}` (`off` first; res banks `ours_*`, local-only banks `ref_*`), `language_by_nation` (nation -> language codes in order), `cap` (`max_concurrent` >= 1, `min_gap_s`, `interrupt_min_priority_delta`), `callouts.<id>` (all 16: `cooldown_s`, `priority`, `chance` 0..1, `plays_when_dead?`), `hit_results.{taken,dealt}` (result -> callout), `miss_reasons`, `hp_thresholds[]` (`below_frac`, `callout`), `drive` (`reverse_throttle`, `forward_throttle`, `halt_throttle`, `halt_min_speed_mps`); validated by `CrewVoiceBanks.validate` in `tools/validate_data.sh` (the files of the banks are not checked: local-only ones may be absent) |
| `models.json` | `models.<tank id>` (`scene` res:// path of the imported glb, `offset_m` `[x, y, z]` shift inside the hull frame; **only listed tanks draw a model**, every other tank keeps the greybox: an explicit list, not "a glb exists" (pz4h.glb exists and was rejected)), `team_plate` (`top_enabled`, `size_m` `[w, l]`, `position_m` on the Turret node, `height_m`: the plate on the turret roof; the ground plate stays), `motion` (`track_half_width_m` 0 = from the model, `recoil_m`, `recoil_back_s`, `recoil_return_s`, `pitch_deg_per_mps2`, `pitch_max_deg`, `pitch_smooth_s`, `accel_smooth_s`, `bob_amplitude_m`, `bob_wavelength_m`, `bob_full_speed_mps`, `wheel_radius_m` for one-node-per-wheel models), `wreck` (`tint` multiplies the palette, `turret_offset_m`, `turret_tilt_deg` `[pitch, yaw, roll]`, `gun_droop_deg`), `outline` (`enabled` default **false**, `color`, `grow_px`, `grow_min_m`, `min_zoom` camera zoom position from which the far-zoom outline shows), `shimmer` (the ambush overlay: `color`, `rim_power`, `rim_strength`, `band_scale_per_m`, `band_speed_mps`, `band_strength`, `pulse_hz`, `transparency_min` / `transparency_max`). A `models.<id>` entry may add `team_plate_position_m` (that model's roof plate position) and `team_plate_size_m` `[w, l]`, both > 0 (that model's roof plate size); the loadout parts come from the `<scene>_variants.glb` next to the scene. An entry may name **another tank's glb** as its `scene` (a conversion that is its own tank keeps the parent's model parts: `jagdpanzer_iv` / `brummbaer` -> `pz4g.glb`, `m10` -> `m4_75.glb`; the variants glb follows the scene, the hull / turret variants come from the configuration's `model`). Validated by `DataDB` (types, `res://` paths, tank ids exist; `min_zoom` 0..1); `tests/unit/test_tank_motion.gd` also checks that the scenes exist |

**`hud_themes.json`** ([ADR 0044](../design/decisions/0044-hud-themes-map-table-and-faction.md), read by `game/ui/hud_skin.gd`; optional for the sim, the duel needs it). The HUD skin: a theme is fonts + colours + panels + icon style + number field; the layout is shared.

| Key | Meaning |
|---|---|
| `default`, `options` | The settings choice (`[{id, label}]`: `map_table`, `faction`) and the default one; `default` must be an option |
| `faction_by_side`, `default_side` | `faction` resolves by the side you play: `{german: "faction_german", allied: "faction_allied"}` (both keys required); `default_side` before a match |
| `width_options`, `width_default` | HUD width choice `frame` (centred 16:9 frame) / `edges`; stored now, effective with the new layout |
| `fallback_font_role` | The font role installed as `ThemeDB.fallback_font` (what every HUD `_draw` uses) |
| `themes.<id>.label` | Name shown in the UI. Required themes: `map_table` and every `faction_by_side` value |
| `.fonts.<role>` | Roles `body`, `numbers`, `label`, `accent`, `marker` (all required), each `{file (res://, must exist), weight? (variable font axis wght), spacing_px? (letter spacing)}`. Licences in `CREDITS.md` |
| `.colors.<name>` | One meaning each. Team `own`, `ally`, `enemy`; `gold`; the pen result scale `pen`, `partial_high`, `partial_low`, `chip`, `ricochet`, `none` (the approved `hud.json` values, identical in every theme: only presentation changes, a test checks it); `warning` (amber); text colours `text`, `text_dim`, `text_faint`, `ink` (text on light paper); `line` (frame / focus lines); `halo` (dark outline behind text over the world, `halo_px` its width); on light paper `slip_text`, `badge_text`, `dial_text`, `own_ink`, `ally_ink`, `enemy_ink`, `gold_ink` (see the layout section) |
| `.panels.<name>` | Names `menu_bg`, `panel`, `panel_dark`, `slip`, `counter`, `number_field`, `map`, `button`, `button_hover`, `button_pressed`, `button_disabled`, `dial`, `key_badge`, `map_frame`, `feed` (all required). Each = nine-patch `texture` (res:// png, must exist; borders and bevels are baked into it) or a flat `color`, `margins` `[l, t, r, b]` (texture px), `content_margins` `[l, t, r, b]`, `modulate` colour (a tint can only darken: values 0..1), optional `axis` `[horizontal, vertical]` of `stretch` / `tile` / `tile_fit` |
| `.icon_style` | `{look: ink \| stencil, fill, stroke, stroke_px}` |
| `.number_field` | `{panel (one of this theme's panels), font (role), size, color}` |

Textures are generated by `assets/source/ui/make_hud_textures.py` into `assets/ui/<theme>/`. The player's choice is saved in `user://settings.cfg` (`hud/theme`, `hud/width`; `UserSettings`); the environment variable `PL_HUD_THEME=map_table|faction_german|faction_allied` forces a theme for screenshots.

**`hud_layout.json`** (ADR 0044, step 2a; read by the `game/ui` HUD parts through `HudFrame.layout()`; validated by `DataDB`). The regrouped HUD layout in 1920x1080 base pixels. Everything sits in the HUD frame: a centred 16:9 band (`frame.aspect`) or the whole canvas, by the setting `hud/width`.

| Key | Meaning |
|---|---|
| `refresh_hz` | How often a HUD part reads the sim. A part redraws only when what it shows changed, plus every frame while a cooldown drain, flash or fade runs |
| `frame` | `aspect` `[16, 9]`, `margin_px` (distance of a corner panel from the frame edge) |
| `cluster` | The own-tank HUD as the corner dock (ADR 0058): `baseline_px` above the frame bottom (also the minimap's), `pad_px`, `dock` (plate width, icon column, row heights), `hp` (bar size, text sizes, `ammo_w_px`), `pick` (the crew-pick marker slot), `stats` (own stats row), `tab` (the gold / tank XP cells on the dock's top edge, where the shop hint and the Alt bounty slip start), `gold`, `ability` (Q / E tile, cell width, the name under it), `items` (the item rail: `w_px`, `h_px`, `gap_px`, `above_px`, `max_slots` 6), `badge` (key plate), `status_row` (effect icons above Q / E), `ambush`, `flash`, `crew_line_px` (the crew XP line on the dock's top edge). Every text size is at least 14 (tested) |
| `strip` | The top of the frame as three plates (ADR 0058): the clock plate at the centre (`height_px`, `dial_w_px`), the two HQ plates in the top corners (`hq_h_px`, `side_w_px` = the HQ block inside), label / number sizes, `own_labels` per side (`german` / `allied`), `enemy_label`, `depot` (the marker row under the clock) |
| `message` | The one message slot: `top_px` from the frame top, `max_queue` waiting, `min_s` (a message leaves after this when others wait), `fade_s`, `durations` per kind (`info`, `warning`, `banner`) |
| `economy` | `hint_size` of the "B: Shop" hint (its place is `cluster.tab.hint_gap_px` right of the dock's tab) |
| `feed` | The event feed: `max_lines` 4, `duration_s`, `fade_s`, `default_minimap_h_px` (where it ends when the duel does not pass the minimap's top) |
| `alt` | The Alt panel (hit log + crew skills): `width_px`, `feed_w_px` (kept free for the feed), titles; `bonus` = the compact item-bonus block at the left edge above the item rail (`w_px`, `pad_px`, `title_px`, `line_px`, `size`, `title`, `gap_px`, `max_lines`, `more_text`) |

Fix round 1 (critic) added: `hud_themes.json` colours `hp_fill`, `hp_fill_low` (the HP bar, muted so it never reads as the pen scale's green), `hq_own`, `hq_enemy`, `depot_own`, `depot_enemy`, `depot_neutral`; the panel `slot` (item slot: a wooden counter in the map-table theme, the number block in the faction themes); per theme `decor` `{knobs, dial_scale, emblem: none | balkenkreuz | star}`; a font spec key `line_trim_px` (Oswald's lines are 47 % taller than the typewriter's, the faction body font is trimmed so menus keep the same height). `hud_layout.json`: `cluster.emblem_px` / `emblem_gap_px`, `strip.dial_top_px` / `knob_r_px` / `knob_gap_px`, `economy.tank_size`, `pause.safe_px` / `side_safe_px` (the Esc panel stays that far from the viewport top and bottom, so it clears the economy panel and the cluster, and scrolls beyond). `hud.json`: `own_marker` (the ring under the own tank), `spawn_shield` (the ring round a spawn protected tank, B193) and `match.spawn_protected.text`, `hit_marker.plate_*` / `clear_px` (the tick colour is the skin's pen scale), `info_plates.min_text_px` / `notch_px`, `economy.gold.strip_prefixes`, `menu.dim_color`.

`hud_themes.json` gained (step 2a): the colours `slip_text`, `badge_text`, `dial_text` (text on the slip / key plate / clock window), `own_ink`, `ally_ink`, `enemy_ink`, `gold_ink` (team and gold colours readable on the light paper of the map-table theme; equal to `own` etc. in the faction themes), the panels `dial`, `key_badge`, `map_frame`, `feed`, and per theme `minimap` (`ground`, `water`, `cliff`, `building`, `wall`, `wood`, `lane`, `border`: they override `minimap.json`).

**HUD round 2 keys** ([ADR 0048](../design/decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md), [as built](../design/specs/controls_camera.md#adr-0048-hud-round-2---hp-bars-only-stats-on-alt-own-damage-only-2026-12-02)); all estimated view numbers:

| File | Keys |
|---|---|
| `hud.json` | `hp_bar` (`width_px`, `height_px`, `above_m`, `gap_px`, `track_color`, `border_px`, `border_color`, `divider_step_hp` 100, `divider_color`, `divider_px`, `strong_divider_step_hp` 1000, `strong_divider_color`, `strong_divider_px`, `reticle_gap_px`): the fixed bar over every visible tank; `info_plates` = the Alt plate (`pen_label`, `dmg_label`, `speed_format`, `face_labels`, `verdict_colors`, `short_names`, sizes); `reload_ring` (`width_px`, `track_alpha`, `loading_color`, `mag_text_size`, `mag_dx_px`, `mag_dy_px`); `hit_direction` (`margin_px`, `length_px`, `thickness_px`, `depth_px`, `color`, `duration_s`). Removed: `stat_cards`, `enemy_bar`, `own_marker`, `tank_marker.own_color`, the reload pips, the plates' modes |
| `hud_layout.json` | `cluster.stats` (the own stats row: `size`, `min_size`), `gold` (the gain line; `alt_bounty`), `pick` (slot reserved for the crew-pick marker), `hp.ammo_w_px`, `ability.name_min_size`, `ability.short_names` (by ability id); `economy` shrank to `hint_size` (the dock HUD, ADR 0058, replaced `stats_gap_px`, `stats_row_px`, `row_px`, `emblem_gap_px`, `items_label`, `hp_tag`, `economy.hint_from_bottom_px`, `strip.gap_px`, `hud.json crew.tank_xp_formats`) |
| `hud_themes.json` | `default` = `faction` |
| `models.json` | `aim_outline` = `{color, width_px (at ref_height_px), ref_height_px}`: the red silhouette of the aimed target |
| `effects.json` | `shake.own_hit_min` `{pen, partial, ricochet, chip}`: the minimum camera kick when the own tank is hit; `shake.own_hit_source_mult` `{tank, unit, splash}`: the kick times this by who fired (`unit` = wave unit or structure; 0 = no kick, ADR 0055; `splash` = a `splash_hit` of an enemy tank's deployed gun on the own tank, estimated 0.6) |
| `audio.json` | cues `hit_taken_pen`, `hit_taken_bounce`, `hit_confirm_pen`, `hit_confirm` (optional `pitch`), `own_hit.{taken, confirm}` result -> cue |

Saved settings (`user://settings.cfg`, `UserSettings`): section `view` = `threat_cue` (false), `armour_outline` (false), `hp_bars` (true), beside `hud/theme`, `hud/width`.

`<result>` = `pen`, `partial`, `chip`, `ricochet`. Details of what each feeds: [controls_camera as built](../design/specs/controls_camera.md#as-built).

**Match core view keys** (2026-12-01, [progression: Match core view](../design/specs/progression.md#match-core-view-31-33)); all validated, estimated:

| File | Keys |
|---|---|
| `duel.json` | `default_mode` (`duel` / `match` / `skirmish`: the start panel's Mode and the `--mode=` default), `match_start` (start scenario of a match, `hq`; `--start=` wins), `default_teams` (Match: `3v3`, ADR 0045), `waves` (`{id, label}` list: the start panel's Waves option of Mode Match; ids = `rules/match.json` profiles, `off` / `normal` / `wave_profiles` keys; checked against the data) and `default_waves` (`light`; `--waves=` wins), `maps` (the first one that seats the Teams size is the Match map: lanes_01), `skirmish` (ADR 0043: `map`, `start`, `default_teams`, `default_tier`, `tiers` `{id, label}`) |
| `models.json` | `units.<unit id>` = `{scene, offset_m}` like `models` (the 8 wave vehicles; `assets/models/units/<id>.glb`, node contract art_style "Wave units"; a unit without an entry draws a box of its def size in the side colour; the id must be a `data/units` id), `unit_view` (`recoil_m`, `recoil_back_s`, `recoil_return_s` weapon kick, `track_scroll` + `link_pitch_m` half-track track UV scroll, `wreck_greybox_color`), `super_paint` (optional, ADR 0052: body material name -> res:// material a super wave unit wears, `units_de_body` / `units_us_body` -> `units_*_super_body.tres`; `UnitView` sets it as a surface override at setup) |
| `world.json` | `map.structure_destroyed` = `{prism_height_frac, prism_tint}`: a destroyed prism structure (the HQ) sinks and darkens; a glb structure shows its hidden `Wreck` mesh |
| `world.json` | `map.terrain` (task map-assets, `game/view/terrain_view.gd`, `terrain_splat.gd`, `shaders/terrain.gdshader`): `enabled` (the textured terrain replaces the greybox grid, flat decals, lane strips and water meshes; false brings the greybox back), `splat` = `{px_per_m, max_px, edge_soft_m, decals, lane, bank, scree, water}` (the splat map, rasterised from the map data and baked per map to `assets/maps/splat/<id>.res` by `tools/bake_splat.sh` (loaded at map load, rasterised only when the bake is stale; see art_style "Splat bake"): one RGBA8 picture A = field / dirt / mud / road, one B = forest / village / rock / water depth, grass = the rest; `decals.<ground look>` = `{layer, strength, water_depth?}` (a `water_depth` marks a ford: shallow water), `lane` = `{margin_m, margin_layer, margin_strength, road_layer, road_strength, road_frac, soft_m}` (road along every lane, `road_frac` of its width, with a soft edge of `soft_m` and a dirt margin), `bank` / `scree` = `{width_m, layer, strength}` (mud round `terrain: water`, rock round `terrain: cliff`), `water` = `{deep_m, shore_m}` (depth ramp: 0 at `shore_m` outside the edge, 1 at `deep_m` further in)), `layers.<grass\|field\|dirt\|mud\|road\|forest\|village\|rock>` = `{albedo, normal, scale_m, roughness, normal_strength, detail, tint, saturation, brightness, contrast, fallback_color}` (`res://` texture paths, a missing file is replaced by a generated placeholder tinted by `fallback_color`; `scale_m` = metres per tile; `tint` is a linear multiplier; the saturation / brightness / contrast knobs grade one layer; `detail` scales the texels' distance from the layer's mean colour: 1 = as the texture, above 1 more grain, below 1 flatter), `macro` (`texture`, `scale_m`, `gain`, `strength`, `detail_scale_m`, `detail_strength`: brightness noise that hides the tiling), `edge` (`scale_m`, `distort_m`, `breakup`: noise that wobbles the borders), `patches` (`scale_m`, `threshold`, `softness`, `strength`: grass turns into dirt patches), `grade` (`saturation`, `brightness`, `contrast` of the whole ground), `outer.tint` (the ground outside the bounds). `map.water_shader` = `{normal_texture, noise_texture, shallow_color, deep_color, foam_color, opacity_shallow, opacity_deep, scale_m, speed_mps [x, z], normal_strength, roughness, specular, shore_foam, noise_tint}` (the water of the terrain shader; a ford is shallow and shows the bed). `map.cliff` = `{enabled, segment_m, row_m, inset_max_m, foot_inset_frac, noise_scale_m, top_bump_m, top_rings, rock_scale_m, normal_strength, tint, tint_var, foot_dark, foot_dark_m, top_grass, top_grass_scale_m, top_start, top_rock_max, triplanar_sharpness, inset_inner_frac, ledge_frac, ledge_h_m, rock_detail_ratio, rock_detail_mix}` (`game/view/cliff_mesh.gd`: the procedural mesh of a `terrain: cliff` obstacle, vertex noise only inward: `inset_max_m` is the most a vertex moves in (and at most `inset_inner_frac` of the polygon's inner radius, so two faces of a thin wall never meet), growing with height = the lean, `ledge_h_m` / `ledge_frac` = strata ledges; `rock_detail_ratio` / `rock_detail_mix` = a second finer scale of the rock multiplied in so the texture does not repeat in step). `map.fair_view` = `{enabled, max_units, radius_m, inner_frac, min_height_m, unit_height_m, front_margin_m}` (the occlusion fade: tall props dither out (4x4 Bayer, soft falloff from `inner_frac` x `radius_m` to `radius_m`) in a screen circle round each unit the player sees; `game/view/fair_view.gd`, `shaders/fair_view.gdshaderinc`).  `map.kit` (task map-assets part 2; `game/view/kit_plan.gd`, `kit_prop.gd`, `world_kit_view.gd`: the world kit glbs on the maps, contract `assets/source/world/README.md`): `enabled` (false = the old prisms / cones), `dir` (res:// folder of the glbs), `orient_slack` (log aspect slack for facing the map centre), `cell_m` (cell size of the instanced groups: one MultiMesh per prop, mesh part and cell), `props.<id>` = `{fair, shadows, range_m}` (`fair` = the tall prop uses the fair-view fade twin of its glb material, `shadows`, `range_m` visibility end, 0 = none; the glb must exist), `looks.<obstacle look>` = `{rule, ...}` with rule `house` (`variants`, `ruin`, `ruin_share`, `slack`: the variant of nearest box aspect, among those within `slack` of the best picked by id hash, `ruin_share` of the houses are the ruin), `barn` (`prop`, `narrow`, `narrow_aspect`), `wall` (`low`, `low_alt`, `alt_share`, `high`), `tree` (`props`, `scale_min`: scale scale_min..1, never above the obstacle), `stretch` / `tile` (`prop`; a stretch prop is scaled in x / z / y to the box and `height_m`, a tile prop repeats whole segments along the long side) and optional `structure` (HQ / depot: an individual node for the destroyed look and the team marker), `deck` = `{look, prop, extra_width_m, y_scale}` (the `bridge` ground decal drawn as a deck), `cliff_rocks` = `{enabled, props, area_per_rock_m2, min, max, sink_frac, max_above_m, scale_min, edge_margin_m, spacing_m, attempts}` (rock outcrops sunk into the cliff tops, inside the footprint), `clutter` = `{enabled, pole, pole_spacing_m, pole_offset_m, pole_chance, spacing_m, attempts, objective_kinds, depot_count, depot_spread_m, village_per_1000m2, house_chance, house_spread_m, margins.{edge_m, obstacle_m, ring_m, lane_m, start_m}, props.{depot, village, house}}` (sparse, seeded by the map id, only outside every obstacle, ring, lane, water, ford / bridge and start seat). Validated by `DataDB` (rules, prop ids, glb files); the choice is by id hash, never a runtime random number. Texture import settings: `tools/ground_texture_imports.sh` |
| `perf.json` | Frame cost knobs (task perf-60fps): `overlay` (the F5 fps readout: `x_px`, `y_px`, `font_size`, `color`, `window_s`, `low_percent`, `update_hz`) |
| `minimap.json` | `unit_px` (wave vehicle square), `depot_arc_px` (capture progress arc around a depot icon), `destroyed_color` (destroyed bunker / HQ) |
| `hud.json` | `match` = `{top_px, clock_size, clock_color, wave_size, wave_color, wave_text, wave_over_text, hq_bar.{width_px, height_px, gap_px, bg, own_color, enemy_color, dead_color, text_size, own_label, enemy_label}, depot.{top_px, radius_px, spacing_px, arc_px, label_size, outline_color, outline_px}, respawn.{y_frac, font_size, color, text}, unit_bar.{width_px, height_px, structure_width_px, structure_height_px, above_m, bg, fill_friendly, fill_enemy}, unit_marker.{min_px, size_px, outline_px, outline_color, friendly_color, enemy_color}, hq_immune_text, win_text, lose_text, draw_text}` (`game/ui/match_hud.gd`; team colours of the depots come from `world.json` `map.objective.team_colors`) |

**Look presets** (`view/look_presets/<name>.json`, view only; `game/view/look_presets.gd`): `{id (= file name), source, note, world: {...}}`, where `world` is a partial nested copy of `world.json`
(`{"map": {"cliff": {"tint": [...]}}}`). The presets named by the user arg `--look=<name>[+<name2>...]` (or the environment variable `PL_LOOK`, same syntax, the arg wins) are deep-merged in that order
over `world.json` (dicts key by key, every other value, arrays included, replaced) before the duel, boot and look tools read it, so a look can be switched without touching the base file:
`tools/play.sh -- --look=cliffs_b+ground_a`, `PL_LOOK=today tools/perf_match.sh --desktop` (or `--look NAME`). An unknown or broken preset is an error in the log and skipped.
**The default look since 2026-12-08 is the look-study pick cliffs A "weathered" + ground C "HD calm roads" (David): it is merged into `world.json` itself.** The presets are diffs against that base:
`today` = the look before (old textures and cliffs: the old value of every key the default changed; use it alone), `cliffs_b` / `cliffs_c` = the other cliff options (complete cliff part: `map.cliff`,
`map.kit.cliff_rocks`, the splat `scree`), `ground_a` / `ground_b` = the other ground options (complete ground part: the rest of `map.terrain`); a cliff and a ground option combine in any order
(`--look=cliffs_b+ground_a`), and an option works after `today` too. `cliffs_a` and `ground_c` stay as empty presets (`world: {}`, "now the default") so old commands still work.
`tests/unit/test_look_presets.gd` pins this against frozen copies of the old files (`tests/fixtures/look/`). A preset that changes `map.terrain.splat` makes the map's splat bake stale: the splat is
then rasterised at load (slow on a big map, no warning with `--look`; see "Splat bake" in [art_style](../design/specs/art_style.md#world-kit-2026-12-02)).
`tools/validate_data.sh` checks the files (JSON, `id`, `source`, `world` object) and prints a `warning:` for every `world` key path that `world.json` does not have (a look may add keys the view code reads). The shot tooling
(`tools/look_shots.sh <preset> <out_dir> [spot...]`, spots in `tools/look_spots.json`) photographs one preset at fixed camera spots of `lanes_03`; the duel args for it are in the `game/duel/duel.gd` header (`--cam-focus`, `--cam-dist`, `--no-hud`, `--fog=off`).
