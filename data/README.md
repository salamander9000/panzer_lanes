# Data conventions

All numbers of the game live here as JSON, loaded by `sim/data/data_db.gd` (`DataDB`) and checked by
`tools/validate_data.sh`. Why: [ADR 0003](../design/decisions/0003-numbers-in-data-history-then-fun.md).

## Folders (planned)

| Path | What |
|------|------|
| `rules/sim.json` | tick rate, collision, general constants |
| `rules/armour.json` | damage curve, ricochet, overmatch, caps ([tank_combat](../design/specs/tank_combat.md#damage)) |
| `tanks/<side>/<id>.json` | one tank: role, tier, side, nation, mobility, shapes, armour, gun id, module slots, price |
| `guns/<id>.json` | reload, shell speed, damage, penetration table, ammo, dispersion |
| `ai/difficulty.json`, `ai/builds.json` | bot profiles and shop builds |
| `maps/<id>.json` | obstacles, spawns, lanes, depots, HQs |
| `rosters/<side>.json` | role -> tiers -> tank ids |
| `modules.json`, `items.json`, `call_ins.json`, `waves.json`, `economy.json` | Phase 2-3 |

## Rules

- Units: metres, seconds, m/s, degrees (the sim converts to radians when it builds typed defs; `DataDB` keeps degrees), mm for armour and penetration.
- Every file (or entry) has `"source"`: `"historical"` (with `refs`), `"estimated"`, `"game"` (tuned for fun), or
  lists the estimated keys under `"estimated": [...]`.
- **History next to game values**: where a game value differs from history, keep the real one under `historical`:

```json
{
  "id": "pz4h",
  "name": "Panzer IV Ausf. H",
  "side": "germany", "nation": "germany", "role": "medium", "tier": 2,
  "armour": {
    "hull":   {"front": {"mm": 80, "slope_deg": 15}, "side": {"mm": 30, "slope_deg": 0}, "rear": {"mm": 20, "slope_deg": 10}, "roof_mm": 12},
    "turret": {"front": {"mm": 50, "slope_deg": 10}, "side": {"mm": 30, "slope_deg": 25}, "rear": {"mm": 30, "slope_deg": 15}, "roof_mm": 10}
  },
  "historical": {"armour": "same as game", "max_speed_kmh": 38},
  "source": "historical",
  "refs": ["<source>"],
  "estimated": ["armour.turret.rear.slope_deg"]
}
```

  (Values in this example are illustrative, not checked; the historian fills the real ones.)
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
| `wreck_lifetime_s` (req) | float | wreck stays as a `high` obstacle this long (0 = until match end) |
| `shells.low_cover_m` (req) | float > 0 | a hull hit is blocked (`low_cover`) when the shell left a `low` obstacle at most this many metres of flight before the hull entry point (hull-down behind a low wall); turret hits are never blocked by low obstacles |
| `movement.standing_speed_mps` (req) | float > 0 | below this speed a tank turns at `turn_dps` (standing) instead of `turn_dps_moving` |

### `rules/armour.json`

Keys of [tank_combat "Damage"](../design/specs/tank_combat.md#damage), all req: `eff_cap_mult`, `ricochet_deg`,
`overmatch_ratio`, `ricochet_damage_mult`, `partial_r_min`, `partial_min_mult`, `chip_mult`; HE: `he_splash_damage_mult`
(share of gun damage on a non-pen HE hit), `he_armour_factor` (Phase 2, optional now).

### `tanks/<side>/<id>.json`  (`<side>` = `germany` | `allies`)

| Key | Type | Meaning |
|---|---|---|
| `name`, `side`, `nation`, `role`, `tier` (req) | str, `germany`/`allies`, `germany`/`usa`/`uk`/`ussr`, `scout`/`medium`/`heavy`/`td`, int | identity |
| `hp` (req) | int | the one HP pool |
| `mobility` (req) | object | `max_fwd_mps`, `max_rev_mps`, `accel_mps2`, `brake_mps2`, `turn_dps`, `turn_dps_moving`, `mass_class` (`light`/`medium`/`heavy`), optional `reverse_steer_inverted` |
| `shape.hull` (req) | object | `length_m`, `width_m`, `height_m` (hull box centred on the tank position) |
| `shape.turret` (req, except casemate) | object | `length_m`, `width_m`, `height_m`, `pivot_offset_m` (pivot ahead (+) / behind (-) the hull centre along the hull axis), `ring_height_m` |
| `shape.muzzle` (req) | object | `barrel_length_m` (from the turret pivot, or the hull centre for casemates), `height_m` |
| `turret` (req) | object | `traverse_dps`; `casemate` (bool); `gun_arc_deg` (req when casemate: +- limit from the hull axis) |
| `gun` (req) | str | id in `guns/` |
| `armour` (req) | object | `hull` and `turret` (casemate: `turret` = the superstructure), each `front`/`side`/`rear` = `{"mm", "slope_deg"}` plus `roof_mm` |
| `price` | int | Phase 2 |

### `guns/<id>.json`

| Key | Type | Meaning |
|---|---|---|
| `name`, `caliber_mm` (req) | str, int | identity |
| `reload_s`, `shell_speed_mps`, `max_range_m`, `damage` (req) | float, float, float, int | game values |
| `dispersion` (req) | object | `base_deg`, `moving_add_deg` (at full speed), `turret_turn_add_deg` (at full traverse), `recovery_s` (time for the extra to decay) |
| `ammo.ap` (req) | object | `pen_mm`: object, **game** distance in m (string keys, ascending, first key "0") -> vertical-plate mm; linear between keys, clamped at the ends; `damage_mult` |
| `ammo.apcr`, `ammo.he` | object | same shape; `he` adds `splash_radius_m` (Phase 2) |
| `historical` | object | `pen_mm_by_m` (real metres), `plate` (e.g. `"30 deg from vertical"`), `range_scale`, `vertical_conversion` (how the game table was derived), real `reload_s` / `muzzle_velocity_mps` |

### `maps/<id>.json`

| Key | Type | Meaning |
|---|---|---|
| `name`, `bounds` (req) | str, `{"min": [x, z], "max": [x, z]}` | playable area; edges block tanks, shells leaving it vanish |
| `obstacles` (req) | array | `{"id", "kind": "box", "height": "low"/"high", "center": [x, z], "size": [w, d], "heading_deg"}` (`w` across = the box's right axis, `d` along its forward axis; at heading 0 `w` runs east-west, `d` north-south; the heading turns clockwise like a tank's) or `{"id", "kind": "poly", "height", "points": [[x, z], ...]}` (convex, any winding; the sim normalises it) |
| `starts` (req) | object | scenario name (`headon`, `flank`, ...) -> array of `{"team": 0/1, "pos": [x, z], "heading_deg"}`, one per seat |

### Validator checks

Beyond required keys and types, `DataDB` also fails on: `nation` not fitting `side` (germany only on germany);
files in an unknown `tanks/<side>/` folder or loose in `tanks/`; duplicate ids; non-positive speeds, masses, hp,
sizes, reload, damage, pen values (`roof_mm`, dispersion and `pivot_offset_m` may be 0, the latter negative);
`rules/armour.json` multipliers outside 0..1; `pen_mm` keys not strictly ascending **in file order** or the first
not `"0"`; map `bounds.min` not below `max`, duplicate obstacle ids, obstacle ids starting with `wreck_` (reserved for wrecks), non-convex polygons, `team` not 0/1, empty
`starts`. `source` must be a non-empty string. Polygon winding is not checked yet.

### `ai/difficulty.json`

`levels.easy|normal|hard`, each: `think_interval_ticks`, `reaction_ticks`, `aim_error_deg`, `lead_accuracy` (0..1),
`angling_skill` (0..1), `max_angle_deg`, `retreat_hp_frac`. Owned by the duel bot task (1.6).
