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
| `view/<name>.json` | feel and look numbers of the game layer (camera, controls, HUD, effects, audio, greybox look); the sim never reads them |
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
`starts`. `source` must be a non-empty string. Polygon winding is not checked yet. `view/duel.json`: `default_map`, both default tanks and `default_start` must exist; `view/audio.json`: every `fire_by_caliber_mm` value must be a key of `cues`, keys numeric.

### `ai/difficulty.json`

`levels.easy|normal|hard`, each: `think_interval_ticks`, `reaction_ticks`, `aim_error_deg`, `lead_accuracy` (0..1),
`angling_skill` (0..1), `max_angle_deg`, `retreat_hp_frac`. Owned by the duel bot task (1.6).

### `view/*.json`

Read by `game/` only (`db.view("camera")`, `has_view`, `view_names`); no sim rule depends on them. All `"source": "estimated"`
(tuned by feel). Every key the game reads is required by the validator (types: float >= 0 unless stated, `pos` = > 0,
colour = `[r, g, b]` or `[r, g, b, a]` with values 0..1); extra keys are allowed. A missing file only matters to the duel scene,
which refuses to start without `duel`, `camera`, `controls`, `world`, `hud`, `effects`, `audio`.

| File | Keys |
|---|---|
| `duel.json` | `max_steps_per_frame` (int >= 1, spiral guard), `default_map`, `default_player_tank`, `default_target_tank`, `default_start`, `player_team`, `target_team` (int), `demo_gap_m` (`--demo` stops this close), `max_fps` (int, 0 = uncapped). Cross-checked: the map, both tanks and the start exist |
| `camera.json` | `follow`: `pitch_deg`, `distance_m`, `fov_deg` (vertical), `max_h_fov_deg` (ultrawide clamp), `near_m`, `far_m`, `focus_height_m`, `lookahead_x_m`, `lookahead_z_m`, `precise_lookahead_x_m`, `precise_lookahead_z_m` (look-ahead at the screen edge), `safe_margin` (0..1, own tank stays this far inside the screen), `precise_zoom`, `precise_blend_time_s`, `offset_smooth_time_s`, `zoom_min`, `zoom_max` (min <= max), `zoom_step`, `zoom_smooth_time_s`; `third_person`: `back_m`, `up_m`, `look_at_m`, `look_at_height_m`, `fov_deg`, `max_h_fov_deg`, `aim_distance_m`, `mouse_deg_per_px` |
| `controls.json` | `scheme_b`: `deadband_deg`, `full_steer_deg`, `slow_start_deg`, `stop_deg`, `min_throttle` |
| `world.json` | `ground` (`color`, `grid_color`, `cell_m`, `outer_color`, `outer_margin_m`), `boundary` (`height_m`, `thickness_m`, `color`), `obstacles` (`low_height_m`, `high_height_m`, `low_color`, `high_color`, `roof_color`), `tank` (`colors.<side>.{hull,turret,nose,barrel}`, `wreck_color`, `wreck_turret_color`, `player_marker_color`, `enemy_marker_color`, `marker_pad_m`, `marker_height_m`, `nose_length_frac`, `nose_height_frac`, `barrel_radius_per_mm`, `track_height_frac`, `track_width_m`, `track_color`, `body_width_inset_m`, `body_length_frac`, `body_raise_frac`, `nose_front_frac`, `nose_overlap_m`, `hit_height_hull_frac`, `hit_height_turret_frac`), `light` (`sun_energy`, `sun_pitch_deg`, `sun_yaw_deg`, `ambient_energy`, `shadow_max_distance_m`) |
| `hud.json` | `font_size`, `toast_s`, `hp_bar`, `reticle`, `reload_ring`, `enemy_bar`, `hit_marker` (`duration_s`, `rise_px`, `font_size`, `show_damage`, `damage_font_size`, `lift_m`, `stack_step_px`, `stack_radius_m`, `outline_px`, `outline_color`, `colors.<result>`, `texts.<result>`), `menu` (panel and button colours, `border_px`, `corner_px`, font colours, `seed_font_size`, `seed_color`), `text_outline_px`, `text_outline_color`, `kill_feed`, `indicator`, `end_banner`, `outline` (`colors.<result>`, `hidden_color`, `hull_pad_m`, `hull_thickness_m`, `turret_pad_m`, `turret_thickness_m`, `height_m`, `update_hz`); sizes in px at the 1920x1080 base |
| `effects.json` | `muzzle_flash`, `tracer`, `dust`, `wall`, `hit.<result>`, `hit_shape` (spread, gravity shared by the hit bursts), `bounce`, `destroyed`, `wreck_smoke`, `particles` (shared burst shaping), `shake` (`own_shot_per_100mm`, `hit_taken_per_100mm`, `result_mult.<result>`, `destroyed`, `decay_per_s`, `max_offset_m`) |
| `audio.json` | `unit_size_m`, `max_distance_m`, `listener_height_m`, `sound_height_m`, `cues.<cue>.{files, volume_db}` (`fire_75`, `fire_88`, `reload_done`, `pen`, `partial`, `chip`, `ricochet`, `ground`, `wall`, `tank_destroyed`), `fire_by_caliber_mm` (caliber string -> fire cue, nearest key wins; every value must be one of `cues`), `engine` (`idle_file`, `drive_file`, `idle_db`, `drive_db`, `enemy_offset_db`, `silent_db`, `drive_full_speed_frac`, `pitch_min`, `pitch_max`, `idle_pitch`) |

`<result>` = `pen`, `partial`, `chip`, `ricochet`. Details of what each feeds: [controls_camera as built](../design/specs/controls_camera.md#as-built).
