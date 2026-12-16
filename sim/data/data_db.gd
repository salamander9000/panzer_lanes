class_name DataDB
extends RefCounted
## Loads and validates the game data (`data/` JSON) and hands out read-only dictionaries.
##
## The contract is the "Schemas (Phase 1)" section of `data/README.md`; this class is the only validator
## (`tools/validate_data.gd` just calls it). Pure and deterministic: no nodes, no clock, no RNG, directory
## entries are read in sorted order.
##
## Usage:
## [codeblock]
## var db := DataDB.new()
## var errors: PackedStringArray = db.load_dir("res://data")   # empty = ok
## var tank: Dictionary = db.tank("pz4h")
## [/codeblock]
##
## Loaded dictionaries are raw JSON values (degrees stay degrees; typed defs are built by the sim). They are
## read-only, recursively (nested dictionaries and arrays too): the accessors return the stored object itself,
## not a copy, so mutating it is an engine error. Make a [code]duplicate(true)[/code] if you need to change one.
## An unknown id returns an empty (writable) dictionary; use [code]has_*()[/code] to tell.
## If [method load_dir] returned errors, the contents are only partly trustworthy (files with problems are
## still stored when they could be parsed, so one bad file does not hide the others' errors).
##
## JSON numbers all parse as floats, so "int" in the schemas means a number without a fractional part.

const SIDES: Array[String] = ["germany", "allies"]
const NATIONS: Array[String] = ["germany", "usa", "uk", "ussr"]
const ROLES: Array[String] = ["scout", "light", "medium", "heavy", "td", "support"]   # scout = legacy alias of light
const MASS_CLASSES: Array[String] = ["light", "medium", "heavy"]
const ROSTER_ROLES: Array[String] = ["light", "medium", "heavy", "td", "support"]
const ROSTER_TIER_MIN: int = 0   # every roster lists each tier MIN..MAX exactly once
const ROSTER_TIER_MAX: int = 5
## Kinds of a round (the ammo kinds with behaviour; `Armour.resolve` keys on them): `he` has behaviour since the ADR 0020
## amendment (the howitzers). A gun's `default_ammo` names a round of one of these kinds (progression_overhaul "Data schema").
const DEFAULT_AMMO_KINDS: Array[String] = ["ap", "heat", "he"]
## Provenance tags of hull steps, gun-line entries, configurations and rounds (ADR 0053).
const PROVENANCE_TAGS: Array[String] = ["real", "prototype", "field_mod", "invented"]
const _TAG_SPEC: String = "enum:real|prototype|field_mod|invented"   # = PROVENANCE_TAGS
## Hull steps of a tree tank (`hulls`): the first one is the family itself.
const HULL_STEPS_MIN: int = 2
const HULL_STEPS_MAX: int = 3
## Slots of a gun-line entry / configuration in the shop's tree.
const UNLOCK_SLOTS: Array[String] = ["stock", "upgrade", "option"]
const ABILITY_KEYS: Array[String] = ["E"]
## Labels of a configuration (ADR 0026): what kind of fit it is.
const CONFIG_LABELS: Array[String] = ["fictional", "game_fit", "prototype", "postwar", "candidate"]
## Nations a roster of a side may contain (ADR 0026: no USSR roster for now).
const ROSTER_NATIONS: Dictionary = {"germany": ["germany"], "allies": ["usa", "uk"]}

# Schema mini-language: a key ending in "?" is optional, a String value is a type, a Dictionary value is a nested
# object. Types: str, bool, arr, strs (array of strings), vec2 (array of two numbers), color (3 or 4 numbers 0..1),
# vec3 (array of three numbers), obj (any object), enum:a|b|c,
# float (any number), pos (> 0), nonneg (>= 0), frac (0..1), int (whole number), int+ (whole number >= 1),
# int0 (whole number >= 0).
# Keys not listed (`historical`, `refs`, `note`, ...) are allowed and not checked.
const _COMMON_SCHEMA: Dictionary = {
	"id": "str",
	"source": "str",
	"refs?": "arr",
	"estimated?": "arr",
	"note?": "str",
}

const _SIM_SCHEMA: Dictionary = {
	"tick_hz": "int+",
	"collision": {
		"speed_keep_mult": "frac",
		"tank_speed_keep_mult": "frac",
		"mass_push_share": {"light": "nonneg", "medium": "nonneg", "heavy": "nonneg"},
	},
	"reverse_steer_inverted_default": "bool",
	"wreck_lifetime_s": "nonneg",
	"shells": {
		"aim_hull_frac": "frac",
		"aim_snap_m": "pos",
		"default_aim_height_m": "nonneg",
		"vertical_dispersion_mult": "nonneg",
	},
	"ballistics": {
		"gravity_mps2": "pos",
		"obstacle_height_default_m": {"low": "pos", "high": "pos"},
		"default_min_elevation_deg": "float",
		"default_max_elevation_deg": "float",
		"path_margin_m": "pos",
	},
	"movement": {"standing_speed_mps": "pos"},
	"vision": {"default_m": "pos"},
}

const _ARMOUR_RULES_SCHEMA: Dictionary = {
	"eff_cap_mult": "pos",
	"ricochet_deg": "pos",
	"heat_ricochet_deg": "pos",
	"overmatch_ratio": "pos",
	"face_damage_mult": {"front": "pos", "side": "pos", "rear": "pos", "roof": "pos"},
	"pen_spread_frac?": "frac",
	"damage_spread_frac?": "frac",
	"ricochet_chance_by_class?": "obj",   # class -> chance 0..1: _check_armour_rules
	"ricochet_chance_floor_frac?": "frac",
	"ricochet_chance_max?": "frac",
	"ricochet_damage_mult": "frac",
	"damage_curve": "arr",   # list of [r, mult] pairs: _check_armour_rules
	"chip_mult": "frac",
	"face_bonus_max_angle_deg": "pos",   # <= 90: _check_armour_rules
	"he_min_mult": "frac",
}

const _PLATE: Dictionary = {"mm": "pos", "slope_deg": "nonneg"}
const _ARMOUR_BLOCK: Dictionary = {"front": _PLATE, "side": _PLATE, "rear": _PLATE, "roof_mm": "nonneg"}
## The sloped-end keys of `shape.hull` (all optional, 0 = a vertical end): see `TankDef.hull_front_top_inset_m`.
const _HULL_INSET_KEYS: Array[String] = ["front_inset_from_m", "front_top_inset_m", "rear_inset_from_m", "rear_top_inset_m"]
const _BOX: Dictionary = {"length_m": "pos", "width_m": "pos", "height_m": "pos"}
const _HULL_BOX: Dictionary = {"length_m": "pos", "width_m": "pos", "height_m": "pos", "front_inset_from_m?": "nonneg",
	"front_top_inset_m?": "nonneg", "rear_inset_from_m?": "nonneg", "rear_top_inset_m?": "nonneg"}

const _TANK_SCHEMA: Dictionary = {
	"name": "str",
	"side": "enum:germany|allies",
	"nation": "enum:germany|usa|uk|ussr",
	"role": "enum:scout|light|medium|heavy|td|support",
	"tier": "int0",
	"hp": "int+",
	"mobility": {
		"max_fwd_mps": "pos",
		"max_rev_mps": "pos",
		"accel_mps2": "pos",
		"brake_mps2": "pos",
		"turn_dps": "pos",
		"turn_dps_moving": "pos",
		"mass_class": "enum:light|medium|heavy",
		"weight_t?": "pos",   # game weight in tonnes (ADR 0070): crushing momentum and class minimum; tanks of the game data all have it
		"reverse_steer_inverted?": "bool",
	},
	"shape": {
		"hull": _HULL_BOX,
		# required unless turret.casemate (checked separately)
		"turret?": {
			"length_m": "pos", "width_m": "pos", "height_m": "pos",
			"pivot_offset_m": "float", "ring_height_m": "pos", "box_offset_m?": "float",
		},
		"muzzle": {"barrel_length_m": "pos", "height_m": "pos"},
	},
	"turret": {
		"traverse_dps": "pos",
		"casemate?": "bool",
		"gun_arc_deg?": "pos",   # required when casemate (checked separately)
	},
	"gun": "str",
	"armour": _ARMOUR_BLOCK,   # one set for hull and turret (ADR 0023); the old hull / turret form is rejected
	"vision_m?": "pos",
	"price?": "int0",
	"upgrades?": "obj",   # retired (gold gun lines, ADR 0050): _check_tank_upgrades reports it
	"abilities?": "obj",   # keys: _check_tank_upgrades
	"configurations?": "arr",   # ADR 0026: elements: _check_tank_configurations
	"hulls?": "arr",   # ADR 0053 hull steps (a "tree tank"): elements: _check_hull_steps
	"reload_mult?": "pos",   # the tank's share of the gun's reload
}

## ADR 0024: a gun may replace keys of the tank's `shape.hull` / `shape.turret` (the sim's hit boxes).
const _SHAPE_OVERRIDE: Dictionary = {
	"hull?": {"length_m?": "pos", "width_m?": "pos", "height_m?": "pos", "front_inset_from_m?": "nonneg",
		"front_top_inset_m?": "nonneg", "rear_inset_from_m?": "nonneg", "rear_top_inset_m?": "nonneg"},
	"turret?": {
		"length_m?": "pos", "width_m?": "pos", "height_m?": "pos", "pivot_offset_m?": "float",
		"ring_height_m?": "pos", "box_offset_m?": "float",
	},
}

## Configuration keys of the removed kits and engines.
const _RETIRED_CONFIG_KEYS: Array[String] = ["exclude_kits", "exclude_engines"]
## Why a kit / engine key or folder is an error (kits and engines are gone; hull steps replaced them).
const _RETIRED_KITS_ENGINES: String = TankConfigs.RETIRED_KITS_ENGINES
## Why `partial_damage_mult` in the Brace params is an error.
const _RETIRED_BRACE: String = "Brace adds ricochet points since ADR 0050; use ricochet_add (fraction, 0.25 = 25 points)"
## Why `upgrades` / `upgrades.guns` in a tank file is an error (the gun line lives in the configurations, unlocked with xp + fee).
const _RETIRED_GUN_LINES: String = "gold gun lines were removed by the progression overhaul, ADR 0050; use configurations with xp + fee"

## A round of a gun's `ammo` (id -> round; ADR 0053): see _check_gun_ammo. ADR 0045: pen_mm = ONE flat number (required
## unless the kind is `he`); pen_mm_table_ref = the old distance table (reference only): _check_pen_table.
const _ROUND_SCHEMA: Dictionary = {"damage_mult": "pos", "pen_mm?": "pos", "kind?": "enum:ap|he|heat", "name?": "str",
	"tag?": _TAG_SPEC, "splash_radius_m?": "pos", "pen_mm_table_ref?": {}, "note?": "str"}
## Round ids whose kind is implied when `kind` is absent (the id itself for ap / he / heat).
const _ROUND_ID_KINDS: Dictionary = {"ap": "ap", "he": "he", "heat": "heat", "apcr": "ap"}

const _GUN_SCHEMA: Dictionary = {
	"name": "str",
	"caliber_mm": "int+",
	"reload_s": "pos",
	"shell_speed_mps": "pos",
	"max_range_m": "pos",
	"damage": "int+",
	"dispersion": {
		"base_deg": "nonneg",
		"moving_add_deg": "nonneg",
		"turret_turn_add_deg": "nonneg",
		"recovery_s": "nonneg",
	},
	"ammo": "obj",   # round id -> round (_ROUND_SCHEMA): _check_gun_ammo; firable round needed: _check_gun_rules
	"arcing?": "bool",
	"gravity_mult?": "pos",
	"shape_override?": _SHAPE_OVERRIDE,
	"max_elevation_deg?": "float",
	"min_elevation_deg?": "float",
	"barrel_length_m?": "pos",
	"default_ammo?": "str",
	"magazine?": {"rounds": "int+", "interval_s": "pos"},   # ADR 0033; cross-checks: _check_gun_rules
	"deployed?": _DEPLOYED_BLOCK,   # artillery mode (ADR 0051); cross-checks: _check_deployed_block
	"historical?": {},
}

## The `deployed` block of a gun file (ADR 0051, design/specs/artillery.md): the gun a deployed tank fires, laid over the mobile one. `gravity_mult`
## and `shell_speed_mps` default to the gun's own.
const _DEPLOYED_BLOCK: Dictionary = {
	"max_range_m": "pos",
	"min_range_m": "nonneg",
	"gravity_mult?": "pos",
	"shell_speed_mps?": "pos",
	"max_elevation_deg": "float",
	"high_arc": "bool",
	"damage_mult": "pos",
	"reload_mult": "pos",
	"splash_radius_m": "nonneg",
	"splash_damage_frac": "frac",
	"dispersion_m_per_100m": "nonneg",
	"reveal_s": "nonneg",
}

## A built configuration of a tank file (ADR 0026, 0028); unknown keys are checked by _check_configuration.
const _CONFIG_SCHEMA: Dictionary = {
	"id": "str",
	"name": "str",
	"role": "enum:light|medium|heavy|td|support",
	"price?": "int0",   # ignored (the cost is xp + fee); the stock configuration must have 0 if it has one
	"stock?": "bool",
	"xp?": "int+",   # ADR 0053 unlock cost (with fee; never on the stock configuration): _check_unlock_keys
	"fee?": "int0",
	"slot?": "enum:stock|upgrade|option",
	"tag?": _TAG_SPEC,
	"reload_mult?": "pos",
	"abilities": {"E": "str"},
	"guns": "arr",   # elements: _check_gun_line
	"labels?": "strs",   # values: CONFIG_LABELS
	"model?": "obj",   # _check_model_block
	"shape?": {
		"hull?": {"length_m?": "pos", "width_m?": "pos", "height_m?": "pos", "front_inset_from_m?": "nonneg",
			"front_top_inset_m?": "nonneg", "rear_inset_from_m?": "nonneg", "rear_top_inset_m?": "nonneg"},
		"turret?": {
			"length_m?": "pos", "width_m?": "pos", "height_m?": "pos", "pivot_offset_m?": "float",
			"ring_height_m?": "pos", "box_offset_m?": "float",
		},
		"muzzle?": {"barrel_length_m?": "pos", "height_m?": "pos"},
	},
	"armour?": _ARMOUR_BLOCK,   # a full replacement armour set (a conversion's own plates), before armour_add
	"hp?": "int+",   # replaces the tank's hp
	"armour_add?": {"front?": "nonneg", "side?": "nonneg", "rear?": "nonneg", "roof?": "nonneg"},
	"mobility?": {"speed_mult?": "pos", "accel_mult?": "pos", "turn_mult?": "pos", "traverse_mult?": "pos"},
	"casemate?": "bool",
	"gun_arc_deg?": "pos",
}
## Keys a built configuration may have besides _CONFIG_SCHEMA's (unchecked).
const _CONFIG_FREE_KEYS: Array[String] = ["note", "refs", "source", "estimated", "historical"]
## A planned configuration, in a tank file or a planned roster family: only these are checked.
const _PLANNED_CONFIG_SCHEMA: Dictionary = {
	"id": "str",
	"name": "str",
	"role": "enum:light|medium|heavy|td|support",
	"labels?": "strs",
	"note?": "str",
}

const _ROSTER_SCHEMA: Dictionary = {"tiers": "arr"}   # elements: _check_roster
const _ROSTER_TIER_SCHEMA: Dictionary = {"tier": "int", "families": "arr"}
const _ROSTER_BUILT_FAMILY_SCHEMA: Dictionary = {"id": "str", "note?": "str"}
const _ROSTER_PLANNED_FAMILY_SCHEMA: Dictionary = {
	"id": "str",
	"name": "str",
	"nation": "enum:germany|usa|uk|ussr",
	"planned": "bool",
	"configurations": "arr",   # elements: _check_planned_config
	"note?": "str",
	"refs?": "arr",
}

const _MAP_SCHEMA: Dictionary = {
	"name": "str",
	"bounds": {"min": "vec2", "max": "vec2"},
	"obstacles": "arr",   # elements checked separately
	"starts": {},         # scenario -> seats, checked separately
	"ground?": "arr",     # view-only decals, checked separately
	"dressing?": "arr",   # view-only decorative props, checked separately (`_check_dressing`, `_check_kit_prop_overrides`)
	"tree_groups?": "arr",       # forest outlines `{id, points}`: the bots' steering hint, never a collider (ADR 0070, `_check_outlines`)
	"backdrop_forests?": "arr",  # forest polygons beyond the bounds, drawn only (ADR 0070, `_check_outlines`); the sim ignores them
	"lanes?": "arr",
	"objectives?": "arr",
	"team_size?": "int+",   # seats per team the map is made for (the shop's caps table is chosen by it)
}

const _TERRAINS: Array[String] = ["obstacle", "water", "cliff"]
const _OBSTACLE_LOOKS: String = "house|barn|ruin|wall|hedge|fence|tree|forest|rock|river|bridge_rail|hq|depot|bunker|pillbox|sandbags|tank_traps|supply|repair|observation"
const _GROUND_LOOKS_BASE: String = "road|ford|bridge|field|mud|woods_floor|village"
## Ground looks added by island-villages round 2 (the broad road, village streets, footpaths, yards, gardens): a map may use them; `view/world.json` `map.ground_looks` /
## `map.terrain.splat.decals` hold an entry for each (checked when present) but a world.json from before them is still valid (frozen test fixtures).
const _GROUND_LOOKS_EXTRA: String = "road_main|street|path|yard|garden|square|verge"
const _GROUND_LOOKS: String = _GROUND_LOOKS_BASE + "|" + _GROUND_LOOKS_EXTRA
const _OBJECTIVE_KINDS: String = "hq|depot|supply|repair|observation|bunker|spawn"

# View data (`data/view/*.json`): every key the game reads is required; extra keys are allowed and not checked.
const _VIEW_DUEL_SCHEMA: Dictionary = {
	"max_steps_per_frame": "int+",
	"default_map": "str",
	"default_player_tank": "str",
	"default_target_tank": "str",
	"default_start": "str",
	"default_opponent": "enum:none|still|easy|normal|hard",
	"player_team": "int",
	"target_team": "int",
	"demo_gap_m": "pos",
	"max_fps": "int",
	"max_sim_ms_per_frame": "nonneg",   # StepBudget: time budget of the catch-up ticks of a frame (0 = no time limit)
	"default_loadouts?": "obj",   # tank id -> {configuration?, gun?}: checked in _check_view_references
	"sandbox_pen_spread_frac?": "frac",   # the sandbox pen spread switch's value (SandboxSettings)
	"maps?": "arr",   # start panel map choices {id, label, default_start, camera_margin_m?}: _check_view_references
	"default_mode": "enum:duel|match|skirmish",   # start panel Mode / --mode= default
	"default_waves?": "str",             # ADR 0045: the Waves option's default (an id of `waves`); cross-checked with rules/match.json in _check_view_references
	"waves?": "arr",                     # the start panel Waves choices {id, label}
	"match_start": "str",                # the start scenario of a match (checked against the map in the duel scene)
}

const _VIEW_MINIMAP_SCHEMA: Dictionary = {
	"corner": "enum:top_left|top_right|bottom_left|bottom_right",
	"margin_px": "nonneg",
	"max_px": "pos",
	"pad_px": "nonneg",
	"background": "color",
	"border": "color",
	"border_px": "nonneg",
	"ground": "color",
	"water": "color",
	"cliff": "color",
	"building": "color",
	"wall": "color",
	"wood": "color",
	"wood_px": "pos",
	"lane": "color",
	"lane_px": "pos",
	"objective_px": "pos",
	"objective_ring_alpha": "frac",
	"team_colors": {"0": "color", "1": "color", "neutral": "color"},
	"own_color": "color",
	"ally_color": "color",
	"enemy_color": "color",
	"tank_px": "pos",
	"reveal_ring_color": "color",   # a revealed enemy gun (artillery mode): a ring round its dot
	"reveal_ring_px": "pos",
	"reveal_ring_line_px": "pos",
	"arrow_px": "pos",
	"bunker_px": "pos",
	"ring_px": "pos",
	"ring_segments": "int+",
	"spawn_segments": "int+",
	"unit_px": "pos",   # match mode view keys (progression.md "Match core view")
	"depot_arc_px": "pos",
	"destroyed_color": "color",
	"gate_px?": "pos",   # lanes_03 v2 front line (ADR 0062): the front pillbox marker, its line to the depot, the padlock of a locked depot
	"gate_outline?": "color",
	"gate_outline_px?": "nonneg",
	"gate_line_alpha?": "frac",
	"gate_line_px?": "pos",
	"lock_px?": "pos",
	"lock_color?": "color",
	"lock_outline?": "color",
}

const _VIEW_FOG_SCHEMA: Dictionary = {
	"enabled": "bool",
	"strength": "frac",
	"color": "color",
	"edge_soft_m": "nonneg",
	"mask_px_per_m": "pos",
	"margin_m": "nonneg",
	"update_hz": "pos",
	"circle_segments": "int+",
	"refine_tol_m": "pos",   # a ray is added where the outline is farther than this from the chord (FogView)
	"shape_budget": "int+",   # other viewers whose sight polygon is recast per mask update (FogShapeCache)
	"min_move_m": "nonneg",   # a viewer must have moved this far since its shape was cast to be recast
	"lit_grow_m": "nonneg",
	"reveal_lit_m": "nonneg",   # radius of the lit disc of a revealed enemy gun in the mask (FogView)
	"hide_sight_ring": "bool",
}

const _VIEW_SANDBOX_SCHEMA: Dictionary = {
	"abilities_enabled": "bool",
	"bot_abilities": "bool",
	"crew_xp": "bool",
	"crew_level": "int+",
	"pen_spread?": "bool",   # the sandbox pen spread switch starts on / off (default on)
}

## HUD themes (`view/hud_themes.json`, ADR 0044): the font roles, colour names and panel names every theme must define.
const HUD_THEME_ROLES: PackedStringArray = ["body", "numbers", "label", "accent", "marker"]
const HUD_THEME_COLORS: PackedStringArray = ["own", "ally", "enemy", "gold", "pen", "partial_high", "partial_low", "chip", "ricochet",
		"none", "warning", "text", "text_dim", "text_faint", "ink", "line", "halo", "slip_text", "badge_text", "dial_text", "own_ink",
		"ally_ink", "enemy_ink", "gold_ink", "hp_fill", "hp_fill_low", "hq_own", "hq_enemy", "depot_own", "depot_enemy", "depot_neutral"]
const HUD_THEME_PANELS: PackedStringArray = ["menu_bg", "panel", "panel_dark", "slip", "counter", "number_field", "map", "button",
		"button_hover", "button_pressed", "button_disabled", "dial", "key_badge", "map_frame", "feed", "slot"]
const _HUD_THEMES_SCHEMA: Dictionary = {
	"default": "str",
	"options": "arr",
	"faction_by_side": "obj",
	"default_side": "str",
	"width_default": "str",
	"width_options": "arr",
	"fallback_font_role": "enum:body|numbers|label|accent|marker",
	"themes": "obj",
}
const _HUD_THEME_SCHEMA: Dictionary = {
	"label": "str",
	"fonts": "obj",
	"colors": "obj",
	"halo_px": "nonneg",
	"decor": {"knobs": "bool", "dial_scale": "bool", "emblem": "enum:none|balkenkreuz|star", "badge": "enum:texture|square|round",
			"dashes?": "obj", "brackets?": "obj"},
	"panels": "obj",
	"minimap": {"ground": "color", "water": "color", "cliff": "color", "building": "color", "wall": "color", "wood": "color",
			"lane": "color", "border": "color"},
	"icon_style": {"look": "enum:ink|stencil", "fill": "color", "stroke": "color", "stroke_px": "nonneg"},
	"number_field": {"panel": "str", "font": "enum:body|numbers|label|accent|marker", "size": "int+", "color": "color"},
}

## HUD layout (`view/hud_layout.json`, ADR 0044): the numbers of the regrouped HUD, every key the game/ui parts read.
const _VIEW_HUD_LAYOUT_SCHEMA: Dictionary = {
	"refresh_hz": "pos",
	"frame": {"aspect": "vec2", "margin_px": "nonneg"},
	"cluster": {
		"baseline_px": "nonneg", "pad_px": "nonneg", "crew_line_px": "nonneg", "label_size": "int+", "on_text": "str", "passive_text": "str", "dead_alpha": "frac",
		"emblem_art": {"plate_lift": "frac", "rim_frac": "pos", "inset_frac": "nonneg", "cross_frac": "frac", "bar_frac": "frac", "edge_frac": "nonneg", "star_frac": "frac",
				"star_inner": "frac"},
		"dock": {"w_px": "pos", "icon_w_px": "pos", "icon_gap_px": "nonneg", "top_px": "nonneg", "row_gap_px": "nonneg", "info_h_px": "pos", "stats_h_px": "pos",
				"bottom_px": "nonneg", "emblem_px": "pos", "emblem_y_px": "nonneg", "name_gap_px": "nonneg", "name_h_px": "pos", "name_size": "int+"},
		"hp": {"height_px": "pos", "inset_px": "nonneg", "low_frac": "frac", "num_size": "int+", "shell_size": "int+", "ammo_w_px": "pos"},
		"pick": {"w_px": "pos", "gap_px": "nonneg"},
		"stats": {"size": "int+", "min_size": "int+", "item_gap_px": "nonneg", "label_gap_px": "nonneg", "labels": "obj", "speed_format": "str", "mag_format": "str"},
		"tab": {"x_px": "nonneg", "gap_px": "nonneg", "h_px": "pos", "cell_gap_px": "nonneg", "gold_w_px": "pos", "xp_w_px": "pos", "pad_px": "nonneg", "num_size": "int+",
				"xp_label": "str", "xp_label_size": "int+", "hint_gap_px": "nonneg", "bounty_gap_px": "nonneg"},
		"gold": {"gain_size": "int+", "bounty_size": "int+", "coin_gap_px": "nonneg", "gain_gap_px": "nonneg", "bounty_text": "str", "alt_bounty": "bool", "bounty_pad_px": "nonneg"},
		"ability": {"slot_px": "pos", "cell_w_px": "pos", "cell_gap_px": "nonneg", "dock_gap_px": "nonneg", "name_h_px": "pos", "name_gap_px": "nonneg", "name_size": "int+",
				"name_min_size": "int+", "short_names": "obj",
				"glyph_dy": "obj", "label_icon_y_frac": "frac", "label_icon_scale": "pos", "label_foot_px": "nonneg", "time_size": "int+", "lock_size": "int+", "glyph_frac": "pos",
				"glyph_line_px": "pos", "shade_alpha": "frac", "dim_alpha": "frac", "ready_line_px": "nonneg", "active_line_px": "nonneg"},
		"items": {"w_px": "pos", "h_px": "pos", "gap_px": "nonneg", "above_px": "nonneg", "max_slots": "int+", "name_size": "int+", "count_size": "int+", "time_size": "int+",
				"tag_size": "int+", "shade_alpha": "frac", "ready_line_px": "nonneg", "active_line_px": "nonneg", "ring_px": "pos",
				"ring_segments": "int+", "name_y_frac": "frac", "count_px": "pos"},
		"badge": {"size_px": "pos", "text_size": "int+", "dx_px": "float", "dy_px": "float"},
		"status_row": {"icon_px": "pos", "gap_px": "nonneg", "above_px": "nonneg", "font_size": "int+", "ring_px": "pos", "glyph_frac": "pos"},
		"ambush": {"size": "int+", "pad_x_px?": "nonneg", "pad_y_px?": "nonneg", "gap_px?": "nonneg"},
		"flash": {"size": "int+", "above_px": "nonneg", "rise_px": "nonneg"},
	},
	"strip": {
		"height_px": "pos", "hq_h_px": "pos", "pad_px": "nonneg", "dial_inset_px": "nonneg", "dial_scale_px": "nonneg", "dial_row_gap_px": "nonneg", "hq_text_gap_px": "nonneg",
		"hq_num_nudge_px": "float", "dial_top_px": "nonneg", "knob_r_px": "nonneg", "knob_gap_px": "nonneg", "dial_w_px": "pos", "side_w_px": "pos", "label_size": "int+",
		"hp_size": "int+", "bar_h_px": "pos", "clock_size": "int+", "sub_size": "int+", "own_labels": "obj", "enemy_label": "str",
		"dead_color": "color", "skirmish_sub": "str", "wave_text": "str", "wave_over_text": "str",
		"depot": {"gap_px": "nonneg", "size_px": "pos", "field_inset_px": "nonneg", "spacing_px": "pos", "label_size": "int+", "arc_px": "pos"},
	},
	"message": {"top_px": "nonneg", "size": "int+", "pad_x_px": "nonneg", "pad_y_px": "nonneg", "min_w_px": "nonneg", "max_queue": "int+",
			"min_s": "nonneg", "fade_s": "nonneg", "durations": "obj"},
	"economy": {"hint_size": "int+"},
	"pause": {"safe_px": "nonneg", "safe_bottom_px": "nonneg", "side_safe_px": "nonneg"},
	"feed": {"max_lines": "int+", "gold_format": "str", "duration_s": "pos", "fade_s": "nonneg", "size": "int+", "line_px": "pos", "pad_x_px": "nonneg",
			"gap_px": "nonneg", "default_minimap_h_px": "nonneg"},
	"alt": {"width_px": "pos", "feed_w_px": "pos", "gap_px": "nonneg", "pad_px": "nonneg", "title_size": "int+", "size": "int+", "line_px": "pos",
			"max_skill_lines": "int+", "title_hits": "str", "title_crew": "str", "none_text": "str"},
}

const _VIEW_CAMERA_SCHEMA: Dictionary = {
	"follow": {
		"pitch_deg": "pos",
		"fov_deg": "pos",
		"near_m": "pos",
		"far_m": "pos",
		"focus_height_m": "nonneg",
		"zoom_rects_m": {"close": "vec2", "default": "vec2", "far": "vec2"},   # ordered, positive: _check_camera
		"default_from_sight?": {"fit_frac": "pos", "margin_m": "nonneg", "far_mult": "pos", "close_max_frac": "pos"},   # ADR 0043: CameraMath.rects_from_sight; far_mult >= 1, close_max_frac <= 1: _check_camera
		"zoom_default": "frac",
		"zoom_step": "pos",
		"zoom_smooth_time_s": "nonneg",
		"lookahead_scale": {"close": "nonneg", "default": "nonneg", "far": "nonneg"},
		"precise_blend_time_s": "nonneg",
		"offset_smooth_time_s": "nonneg",
		"lookahead_x_m": "nonneg",
		"lookahead_z_m": "nonneg",
		"precise_lookahead_x_m": "nonneg",
		"precise_lookahead_z_m": "nonneg",
		"safe_margin": "frac",
	},
	"third_person": {
		"back_m": "nonneg",
		"up_m": "nonneg",
		"look_at_m": "nonneg",
		"look_at_height_m": "nonneg",
		"fov_deg": "pos",
		"aim_distance_m": "nonneg",
		"mouse_deg_per_px": "nonneg",
	},
}

const _VIEW_CONTROLS_SCHEMA: Dictionary = {
	"scheme_b": {
		"deadband_deg": "nonneg",
		"full_steer_deg": "pos",
		"slow_start_deg": "pos",
		"stop_deg": "pos",
		"min_throttle": "nonneg",
	},
	"abilities": {"keys": {"Q": "str", "E": "str"}, "pick_keys": "strs"},
	"minimap_key": "str",   # OS key name (physical-key independent): toggles the minimap
	"fps_key": "str",   # OS key name: toggles the fps readout (PerfOverlay)
	"crew_menu_key": "str",   # OS key name: opens / closes the crew menu (ADR 0048)
	"aim_leash": {"enabled_default": "bool", "method": "enum:virtual|warp", "range_factor": "pos", "inset_m": "nonneg",
			"max_event_px": "pos"},   # the aim cursor leash (ADR 0048, AimLeash)
}

## `perf.json`: the fps readout (PerfOverlay).
const _VIEW_PERF_SCHEMA: Dictionary = {
	"overlay": {
		"x_px": "float",
		"y_px": "float",
		"font_size": "int+",
		"color": "color",
		"outline_color": "color",
		"outline_px": "nonneg",
		"window_s": "pos",
		"low_percent": "pos",
		"update_hz": "pos",
		"max_frame_s": "pos",   # a frame longer than this (a pause, a hitch) is not recorded
	},
}

## Icon shapes `AbilityIcons` can draw (`hud.json` `ability_ui.icons.<ability id>.shape`).
const _ICON_SHAPES: PackedStringArray = ["chevron", "cloud", "shield", "eye", "cross", "target", "bullet", "back", "gyro", "howitzer", "block"]

## Looks of `world.json` `map.looks` (obstacle looks drawn as prisms; `tree` and `river` have their own drawing) and the
## structure looks (`map.structures`: a glb placed on the footprint; they also need an entry in `looks` for the fallback prism).
const _MAP_PRISM_LOOKS: PackedStringArray = ["house", "barn", "ruin", "wall", "hedge", "rock", "bridge_rail", "hq", "depot",
		"supply", "repair", "observation", "bunker", "pillbox", "sandbags", "tank_traps"]
const _MAP_STRUCTURE_LOOKS: PackedStringArray = ["bunker", "pillbox", "sandbags", "tank_traps"]

## The ground layers of `world.json` `map.terrain.layers` (the terrain shader's order; `grass` is the base, the rest are painted).
const _TERRAIN_LAYERS: PackedStringArray = ["grass", "field", "dirt", "mud", "road", "forest", "village", "rock"]
const _TERRAIN_LAYER_SCHEMA: Dictionary = {
	"albedo": "str", "normal": "str", "scale_m": "pos", "roughness": "frac", "normal_strength": "nonneg", "detail": "nonneg", "tint": "color",
	"saturation": "nonneg", "brightness": "nonneg", "contrast": "nonneg", "fallback_color": "color",
}

const _VIEW_WORLD_SCHEMA: Dictionary = {
	"map": {
		"terrain": {
			"enabled": "bool",
			"splat": {
				"px_per_m": "pos", "max_px": "int+", "edge_soft_m": "pos",
				"decals": "obj",
				"track?": {"enabled?": "bool", "decal_looks?": "strs", "kinds?": "obj"},   # the ruts / kerb tracks along decal chains: looks and kind bytes checked in `_check_world_terrain`
				"obstacle_decals?": "obj",   # obstacle look -> the layer painted under it (ADR 0062: the forest floor): _check_world_terrain
				"lane": {"margin_m": "nonneg", "margin_layer": "str", "margin_strength": "frac", "road_layer": "str", "road_strength": "frac",
					"road_frac": "pos", "soft_m": "pos"},
				"bank": {"width_m": "pos", "layer": "str", "strength": "frac"},
				"scree": {"width_m": "pos", "layer": "str", "strength": "frac"},
				"water": {"deep_m": "pos", "shore_m": "nonneg"},
			},
			"layers": "obj",
			"macro": {"texture": "str", "scale_m": "pos", "gain": "pos", "strength": "nonneg", "detail_scale_m": "pos", "detail_strength": "nonneg"},
			"edge": {"scale_m": "pos", "distort_m": "nonneg", "breakup": "nonneg"},
			"patches": {"scale_m": "pos", "threshold": "frac", "softness": "nonneg", "strength": "frac"},
			"grade": {"saturation": "nonneg", "brightness": "nonneg", "contrast": "nonneg"},
			"outer": {"tint": "color"},
			"road?": {   # the road look of the terrain shader (round 2): the street edge / kerb and the wobbly road edges; the rut keys are the shader's own
				"enabled?": "bool",
				"street?": {"edge_share": "frac", "noise_share": "frac", "kerb_dark": "frac", "tint?": "color", "tint_mix?": "frac", "cobble?": "frac", "cobble_scale_m?": "pos"},
				"main?": {"edge_share": "frac", "noise_share": "frac", "hblend_share": "frac", "rut_share": "frac", "tint": "color", "tint_mix": "frac", "verge_dark": "frac"},
				"edge?": {"distort_mult": "nonneg", "scale_m": "pos", "amp_m": "nonneg", "breakup_mult": "nonneg"},
			},
		},
		"scenery?": {   # the broken-state dressing of destructible scenery (SceneryView); only the fence is checked (its prop must be a kit prop)
			"fence?": {"prop": "str", "spacing_m": "pos", "lateral_m": "nonneg", "height_m": "pos", "width_min": "pos", "width_max": "pos", "sink_frac": "frac", "tilt_deg": "nonneg"},
		},
		"water_shader": {
			"normal_texture": "str", "noise_texture": "str", "shallow_color": "color", "deep_color": "color", "foam_color": "color",
			"opacity_shallow": "frac", "opacity_deep": "frac", "scale_m": "pos", "speed_mps": "vec2", "normal_strength": "nonneg",
			"roughness": "frac", "specular": "frac", "shore_foam": "frac", "noise_tint": "nonneg",
		},
		"cliff": {
			"enabled": "bool", "segment_m": "pos", "row_m": "pos", "inset_max_m": "nonneg", "foot_inset_frac": "frac", "noise_scale_m": "pos",
			"top_bump_m": "nonneg", "top_rings": "int+", "rock_scale_m": "pos", "normal_strength": "nonneg", "tint": "color",
			"tint_var": "frac", "foot_dark": "frac", "foot_dark_m": "pos", "top_grass": "frac", "top_grass_scale_m": "pos", "top_start": "frac", "top_rock_max": "frac",
			"triplanar_sharpness": "pos", "inset_inner_frac": "frac", "ledge_frac": "frac", "ledge_h_m": "pos", "rock_detail_ratio": "pos", "rock_detail_mix": "frac",
		},
		"kit": {
			"enabled": "bool", "dir": "str", "orient_slack": "nonneg", "cell_m": "pos", "props": "obj", "looks": "obj",
			"door_minus_z?": "strs",   # kit props whose door is on their -Z side (checked against `props`)
			"dressing?": {"default": "str", "fallback": "obj"},   # view-only map `dressing` props with no glb: entries `{prop, scale}` (checked against `props`)
			"village_kit_defaults?": {   # defaults for the props of the village kit manifest (game/view/village_kit.gd): tall threshold, fair / shadows, view range
				"tall_height_m?": "pos", "fair_tall?": "bool", "fair_low?": "bool", "shadows?": "bool", "range_tall_m?": "nonneg", "range_low_m?": "nonneg",
				"thin_tile_depth_m?": "pos", "thin_tile_max_thickness_m?": "pos"},
			"deck": {"look": "str", "prop": "str", "extra_width_m": "nonneg", "y_scale": "pos"},
			"cliff_rocks": {
				"enabled": "bool", "props": "strs", "area_per_rock_m2": "pos", "min": "int0", "max": "int0", "sink_frac": "frac",
				"max_above_m": "pos", "scale_min": "frac", "edge_margin_m": "nonneg", "spacing_m": "nonneg", "attempts": "int+",
			},
			"clutter": {
				"enabled": "bool", "pole": "str", "pole_spacing_m": "pos", "pole_offset_m": "nonneg", "pole_chance": "frac", "spacing_m": "nonneg",
				"attempts": "int+", "objective_kinds": "strs", "depot_count": "int0", "depot_spread_m": "nonneg", "village_per_1000m2": "nonneg",
				"house_chance": "frac", "house_spread_m": "nonneg", "props": "obj",
				"yard_per_100m2?": "nonneg", "yard_max?": "int0", "yard_band_m?": "vec2",   # life inside `yard` decals (round 2)
				"avoid_decals?": "obj",   # ground look -> metres clutter keeps off it (checked: known looks, >= 0)
				"margins": {"edge_m": "nonneg", "obstacle_m": "nonneg", "ring_m": "nonneg", "lane_m": "nonneg", "start_m": "nonneg"},
			},
		},
		"fair_view": {
			"enabled": "bool", "max_units": "int+", "radius_m": "pos", "inner_frac": "frac", "min_height_m": "nonneg",
			"unit_height_m": "nonneg", "front_margin_m": "nonneg",
		},
		"water": {"color": "color", "y_m": "nonneg"},
		"lane": {
			"color": "color",
			"y_m": "nonneg",
			"miter_limit": "pos",
			"name": {"font_size": "int+", "pixel_size": "pos", "color": "color", "at_frac": "frac", "y_m": "nonneg"},
		},
		"structure_height_slack": "pos",
		"structure_aspect_slack": "nonneg",
		"structure_destroyed": {"prism_height_frac": "frac", "prism_tint": "color"},
		"tree": {
			"trunk_color": "color",
			"canopy_colors": "arr",
			"trunk_radius_m": "pos",
			"trunk_frac": "frac",
			"canopy_radius_mult": "pos",
			"size_var": "frac",
			"trunk_segments": "int+",
			"canopy_segments": "int+",
			"fixed?": {"height_m": "pos", "trunk_radius_m": "pos", "canopy_radius_m": "pos"},   # greybox size of a tree drawn at a fixed scale (a lone tree, a forest tree)
		},
		"objective": {
			"team_colors": {"0": "color", "1": "color", "neutral": "color"},
			"ring_width_m": "pos",
			"ring_alpha": "frac",
			"fill_alpha": "frac",
			"y_m": "nonneg",
			"segments": "int+",
			"roof_team_mix": "frac",
			"label_north_frac": "nonneg",
			"label": {"pixel_size": "pos", "outline_px": "nonneg", "outline_color": "color", "white_mix": "frac"},
			"lock?": {"color": "color", "outline_color": "color", "width_m": "pos", "dashes": "int+", "dash_frac": "frac", "icon_m": "pos",
				"icon_dy_frac": "nonneg", "label": "str"},   # a locked depot (ADR 0062): chain ring, padlock, "%s ... %d" label
		},
	},
	"ground": {
		"color": "color",
		"grid_color": "color",
		"cell_m": "pos",
		"outer_color": "color",
		"outer_margin_m": "nonneg",
	},
	"boundary": {
		"height_m": "nonneg",
		"thickness_m": "nonneg",
		"color": "color",
	},
	"obstacles": {
		"low_height_m": "nonneg",
		"high_height_m": "nonneg",
		"low_color": "color",
		"high_color": "color",
		"roof_color": "color",
	},
	"tank": {
		"colors": {
			"germany": {
				"hull": "color",
				"turret": "color",
				"nose": "color",
				"barrel": "color",
			},
			"allies": {
				"hull": "color",
				"turret": "color",
				"nose": "color",
				"barrel": "color",
			},
		},
		"wreck_color": "color",
		"wreck_turret_color": "color",
		"player_marker_color": "color",
		"enemy_marker_color": "color",
		"marker_pad_m": "nonneg",
		"marker_height_m": "nonneg",
		"barrel_radius_per_mm": "nonneg",
		"track_height_frac": "nonneg",
		"track_width_m": "nonneg",
		"track_color": "color",
		"nose_overlap_m": "nonneg",
		"hit_height_hull_frac": "nonneg",
		"hit_height_turret_frac": "nonneg",
	},
	"light": {
		"sun_energy": "nonneg",
		"sun_pitch_deg": "float",
		"sun_yaw_deg": "float",
		"ambient_energy": "nonneg",
		"shadow_max_distance_m": "nonneg",
		"sun_angular_distance_deg": "nonneg",
		"shadows": "bool",
		"shadow_splits": "enum_int:1|2|4",
		"shadow_blur": "nonneg",
		"shadow_range_cam_factor": "nonneg",
		"shadow_third_person_m": "nonneg",
		"shadow_split_1": "frac",
		"shadow_split_2": "frac",
		"shadow_split_3": "frac",
		"shadow_blend_splits": "bool",
		"shadow_fade_start": "frac",
		"shadow_pancake_size_m": "nonneg",
		"shadow_bias": "nonneg",
		"shadow_normal_bias": "nonneg",
		"ambient_source": "enum:sky|color",
		"ambient_sky_contribution": "frac",
		"tonemap": "enum:linear|reinhard|filmic|aces|agx",
		"exposure": "pos",
		"ssao": {
			"enabled": "bool",
			"radius": "pos",
			"intensity": "nonneg",
			"power": "pos",
			"detail": "frac",
			"horizon": "frac",
			"sharpness": "frac",
			"light_affect": "frac",
		},
	},
}

const _VIEW_HUD_SCHEMA: Dictionary = {
	"font_size": "pos",
	"reticle": {
		"ring_radius_px": "nonneg",
		"line_px": "nonneg",
		"cross_len_px": "nonneg",
		"gap_px": "nonneg",
		"in_range_color": "color",
		"out_range_color": "color",
		"range_text_size": "nonneg",
		"range_text_size_deployed?": "nonneg",   # B279: the ground-aimed (deployed) reticle text; optional (the frozen snapshot lacks it)
		"text_dx_px": "float",
		"text_dy_px": "float",
		"text_gap_px": "nonneg",
		"cursor_dot_px": "nonneg",
	},
	"aim_line": {
		"color": "color",
		"blocked_color": "color",
		"width_px": "pos",
		"beyond_alpha": "frac",
		"landing_radius_px": "nonneg",
		"landing_line_px": "pos",
		"blocked_mark_px": "nonneg",
		"blocked_line_px": "pos",
	},
	"spread_circle": {
		"color": "color",
		"fill_color": "color",
		"width_px": "pos",
		"segments": "pos",
		"min_semi_axis_m": "nonneg",
	},
	"spread_preview": {
		"readout": "enum:always|alt|off",   # the percent readout at the reticle: always, only while Alt is held, or never (ADR 0048 amendment, corrected)
		"yaw_rays": "int+",
		"vertical_rays": "int+",
		"resample_ms": "nonneg",
		"result_colors": {
			"pen": "color",
			"partial_high": "color",
			"partial_low": "color",
			"chip": "color",
			"ricochet": "color",
			"none": "color",
		},
		"obstruction_color": "color",
		"warn_mark_px": "pos",
		"warn_line_px": "pos",
		"dash_half_m": "nonneg",
		"dash_m": "pos",
		"dash_gap_m": "nonneg",
		"dash_line_px": "pos",
		"band_alpha": "frac",
		"band_min_half_m": "nonneg",
		"texts": {
			"pen": "str",
			"partial": "str",
			"chip": "str",
			"ricochet": "str",
			"damage": "str",
			"bounce": "str",
			"clear": "str",
		},
		"text_size": "pos",
		"row_dy_px": "pos",
		"row_max": {"percent": "pos", "damage": "pos", "bounce": "pos"},
		"clear_color": "color",
		"text_w_px": "pos",
		"clear_text_size": "pos",
		"title_size?": "pos",   # the structure's name and step above the rows (ADR 0062)
		"title_color?": "color",
	},
	"cursor": {
		"mode": "enum:custom_visible|confined_hidden",
		"dot_px": "pos",
		"outline_px": "nonneg",
		"color": "color",
		"outline_color": "color",
	},
	"bot_debug": {
		"font_size": "pos",
		"left_px": "nonneg",
		"top_px": "nonneg",
		"color": "color",
		"error_color": "color",
		"marker_radius_px": "nonneg",
		"marker_line_px": "nonneg",
		"marker_color": "color",
		"marker_font_size": "nonneg",
		"tag_font_size?": "pos",
		"tag_width_px?": "pos",
		"tag_drop_mult?": "nonneg",
		"match_text?": "str",
		"tag_text?": "str",
		"tag_text_skirmish?": "str",
	},
	"name_tag?": {
		"enabled": "bool",
		"font_size": "pos",
		"above_m": "nonneg",
		"enemy_lift_px": "nonneg",
		"width_px": "pos",
		"text": "str",
		"role_text": "str",
		"ally_color": "color",
		"enemy_color": "color",
	},
	"info_plates": {
		"update_hz": "pos",
		"name_max_chars": "int+",
		"above_m": "nonneg",
		"gap_px": "nonneg",
		"stack_gap_px": "nonneg",
		"aimed_radius_px": "nonneg",
		"own_clear_pad_px": "nonneg",
		"blinded_lift_px": "nonneg",
		"hit_text_gap_px": "nonneg",
		"pad_px": "nonneg",
		"row_gap_px": "nonneg",
		"top_line_px": "nonneg",
		"aimed_border_px": "nonneg",
		"name_size": "int+",
		"num_size": "int+",
		"compact_num_size": "int+",
		"min_width_px": "nonneg",
		"label_gap_px": "nonneg",
		"group_gap_px": "nonneg",
		"strike_px": "nonneg",
		"min_text_px": "int+",
		"notch_px": "nonneg",
		"pen_label": "str",
		"dmg_label": "str",
		"speed_format": "str",
		"face_labels": {
			"front": "str",
			"side": "str",
			"rear": "str",
		},
		"verdict_colors": {
			"pen": "color",
			"partial": "color",
			"none": "color",
		},
		"colors": {
			"aimed_border": "color",
		},
		"short_names": "obj",
	},
	"hp_bar": {
		"width_px": "pos",
		"height_px": "pos",
		"above_m": "nonneg",
		"gap_px": "nonneg",
		"track_color": "color",
		"border_px": "nonneg",
		"border_color": "color",
		"divider_step_hp": "int+",
		"strong_divider_step_hp": "int+",
		"divider_color": "color",
		"empty_divider_color": "color",
		"divider_px": "pos",
		"strong_divider_color": "color",
		"strong_divider_px": "pos",
		"reticle_gap_px": "nonneg",
	},
	"threat_cue": {
		"default_on": "bool",
		"update_hz": "pos",
		"bearing_tol_deg": "nonneg",
		"ring_margin_px": "nonneg",
		"ring_min_px": "nonneg",
		"ring_max_px": "pos",
		"size_px": "pos",
		"width_px": "pos",
		"outline_px": "nonneg",
		"forward_clear_deg": "nonneg",
		"forward_push_px": "nonneg",
		"stack_deg": "nonneg",
		"stack_step_px": "nonneg",
		"bounce_format?": "str", "bounce_size?": "int+", "bounce_gap_px?": "nonneg", "bounce_outline_px?": "nonneg",   # B296: `N %` beside a chevron (optional: the frozen snapshot has none)
		"colors": {
			"pen": "color",
			"partial": "color",
		},
	},
	"hitbox_overlay": {
		"key": "str",
		"hull_color": "color",
		"turret_color": "color",
		"marker_color": "color",
		"cross_m": "pos",
	},
	"reload_ring": {
		"radius_px": "nonneg",
		"width_px": "pos",
		"bg_color": "color",
		"track_alpha": "frac",
		"loading_color": "color",
		"mag_text_size": "pos",
		"mag_dx_px": "float",
		"mag_dy_px": "float",
	},
	"hit_marker": {
		"duration_s": "pos",
		"rise_px": "nonneg",
		"font_size": "pos",
		"show_numbers": "bool",
		"splash_text": "str",   # artillery mode: the blast of a deployed shell, {damage}
		"splash_color": "color",
		"number_text?": "str", "taken_pen_color?": "color",   # the floating damage number and the red of a pen you take (optional: the frozen snapshot has none)
		"templates": {
			"pen": "str",
			"partial": "str",
			"chip": "str",
			"ricochet": "str",
		},
		"texts": {
			"pen": "str",
			"partial": "str",
			"chip": "str",
			"ricochet": "str",
		},
		"generic_text": "str",
		"generic_color": "color",
		"lift_m": "nonneg",
		"stack_step_px": "nonneg",
		"stack_radius_m": "nonneg",
		"max_stack": "int+",
		"outline_px": "nonneg",
		"outline_color": "color",
		"tick_px": "pos",
		"tick_gap_px": "nonneg",
		"plate_alpha": "frac",
		"plate_pad_px": "nonneg",
		"clear_px": "nonneg",
	},
	"hit_log": {
		"enabled": "bool",
		"max_lines": "int+",
		"duration_s": "pos",
		"fade_s": "nonneg",
		"you_text": "str",
		"unseen_text": "str",
		"line": "str",
		"generic_line": "str",
	},
	"spawn_shield": {"pad_m": "nonneg", "width_px": "pos", "segments": "int+", "color": "color"},
	"forward_marker": {
		"enabled": "bool",
		"size_m": "pos",
		"thickness_m": "pos",
		"ahead_m": "nonneg",
		"height_m": "nonneg",
		"min_px": "nonneg",
		"color": "color",
		"outline_color": "color",
		"outline_extra_m": "nonneg",
	},
	"match": {
		"hq_immune_text": "str", "win_text": "str", "lose_text": "str", "draw_text": "str",
		"respawn": {"text": "str"},
		"spawn_protected": {"text": "str"},
		"unit_bar": {"width_px": "pos", "height_px": "pos", "structure_width_px": "pos", "structure_height_px": "pos", "above_m": "nonneg",
			"bg": "color", "fill_friendly": "color", "fill_enemy": "color",
			"step_text_size?": "int+", "step_gap_px?": "nonneg", "step_color?": "color", "step_min_px_per_m?": "nonneg"},
		"lock?": {"text": "str", "open_text": "str", "repeat_s": "nonneg"},
		"unit_marker": {"min_px": "pos", "size_px": "pos", "outline_px": "nonneg", "outline_color": "color", "friendly_color": "color",
			"enemy_color": "color"},
	},
	"end_banner": {
		"y_frac": "frac",
		"font_size": "pos",
		"sub_font_size": "nonneg",
		"win_color": "color",
		"lose_color": "color",
	},
	"outline": {
		"colors": {
			"ricochet": "color",
			"chip": "color",
			"partial": "color",
			"pen": "color",
		},
		"hidden_color": "color",
		"hull_pad_m": "nonneg",
		"hull_thickness_m": "nonneg",
		"height_m": "nonneg",
		"update_hz": "pos",
		"bounce_format?": "str",   # B296: the `N %` label at the front strip (ricochet chance; optional: the frozen snapshot has none)
		"bounce_label?": {"font_size": "int+", "pixel_size": "pos", "outline_px": "nonneg", "lift_m": "float", "ahead_m": "float", "side_m": "float"},
	},
	"menu": {
		"border_px": "nonneg",
		"corner_px": "nonneg",
		"column_w_px": "pos",
		"font_px": "pos",
		"seed_font_size": "nonneg",
		"seed_color": "color",
		"dim_color": "color",
		"help_lines": "strs",
	},
	"tank_marker": {
		"min_px": "pos",
		"fade_px": "pos",
		"size_px": "pos",
		"outline_px": "nonneg",
		"outline_color": "color",
		"ally_color": "color",
		"enemy_color": "color",
	},
	"sight_ring": {
		"color": "color",
		"width_m": "pos",
		"min_px": "nonneg",
		"height_m": "nonneg",
		"segments": "int+",
	},
	"edge_arrow": {
		"margin_px": "nonneg",
		"place_step_px?": "pos", "keepout_pad_px?": "nonneg",   # EdgeArrowPlace (optional: the frozen snapshot has none)
		"size_px": "pos",
		"color": "color",
		"outline_color": "color",
		"font_size": "nonneg",
		"show_distance": "bool",
		"flash_color": "color",
		"flash_s": "nonneg",
		"flash_scale": "pos",
	},
	"hit_direction": {
		"margin_px": "nonneg",
		"length_px": "pos",
		"thickness_px": "pos",
		"depth_px": "nonneg",
		"color": "color",
		"duration_s": "pos",
	},
	"ability_ui": {
		"locked_format": "str", "disabled_text": "str", "unavailable_text": "str", "empty_text": "str", "flash_s": "pos",
		"blocked_texts": "obj",   # refusal reason -> short text on the tile: _check_ability_ui
		"crew": {"max_text": "str", "level_format": "str", "xp_format": "str", "pending_format": "str"},
		"ambush_label": {"arming_format": "str", "active_format": "str"},
		"deploy_label": {"deploying_format": "str", "deployed_text": "str", "packing_format": "str", "tile_deployed": "str"},   # artillery mode: the tag over the tank cluster
		"texts": "obj",   # refusal reason -> text: _check_ability_ui
		"icons": "obj",   # ability id -> {shape}: _check_ability_ui, _check_view_references
	},
	"artillery": {   # the reticle of a ground-aimed (deployed) gun: game/ui/hud.gd
		"splash": {"color": "color", "fill_color": "color", "width_px": "pos", "segments": "int+"},
		"min_ring": {"color": "color", "width_px": "pos", "segments": "int+"},
		"flight_format": "str",
		"bear_tol_deg?": "pos", "off_bearing_color?": "color",   # B303: grey while the gun does not bear on the aim point (optional: the frozen snapshot has none)
	},
	"blinded_tag": {"text": "str", "font_size": "pos", "color": "color", "offset_px": "float", "show_time": "bool"},
	"braced_tag?": {"text": "str", "font_size": "pos", "color": "color", "offset_px": "float", "show_time": "bool", "stack_gap_px": "nonneg"},
	"blind_overlay": {
		"dim_color": "color", "vignette_color": "color", "vignette_inner": "frac", "vignette_outer": "pos",
		"vignette_segments": "int+", "crack_color": "color", "crack_dark_color": "color", "crack_width_px": "pos",
		"crack_seed": "int", "crack_origins": "arr", "crack_rays": "int+", "crack_length_frac": "pos",
		"crack_segments": "int+", "crack_jitter": "nonneg", "crack_branch_chance": "frac", "fade_in_s": "nonneg",
		"label": "str", "label_font_size": "pos", "label_color": "color", "label_y_frac": "frac", "time_font_size": "pos",
		"time_format": "str", "hint": "str", "hint_font_size": "pos",
	},
	"crew_menu": {
		"width_px": "pos", "pad_px": "nonneg", "header_px": "pos", "row_px": "pos", "row_gap_px": "nonneg", "footer_px": "nonneg",
		"gap_px": "nonneg", "title_size": "pos", "key_size": "pos", "name_size": "pos", "rank_size": "pos", "line_size": "pos",
		"hint_size": "pos", "texts": {"title_format": "str", "more_format": "str", "rank_format": "str", "hint_format": "str",
				"none": "str"},
	},
	"text_outline_px": "nonneg",
	"text_outline_color": "color",
}

const _VIEW_EFFECTS_SCHEMA: Dictionary = {
	"muzzle_flash": {
		"duration_s": "pos",
		"radius_per_100mm_m": "nonneg",
		"color": "color",
		"smoke_count": "int",
		"smoke_lifetime_s": "nonneg",
		"smoke_size_m": "nonneg",
		"smoke_speed_mps": "nonneg",
		"smoke_color": "color",
		"smoke_spread_deg": "nonneg",
		"smoke_gravity_mps2": "float",
		"smoke_up": "nonneg",
	},
	"tracer": {
		"width_m": "nonneg",
		"streak_len_m": "nonneg",
		"min_px": "nonneg",
		"min_len_px": "nonneg",
		"color": "color",
	},
	"dust": {
		"count": "int",
		"lifetime_s": "pos",
		"speed_mps": "nonneg",
		"size_m": "nonneg",
		"color": "color",
		"spread_deg": "nonneg",
		"gravity_mps2": "float",
		"height_m": "nonneg",
	},
	"trail_dust": {
		"min_speed_mps": "nonneg",
		"full_speed_mps": "pos",
		"min_scale": "frac",
		"count": "int",
		"lifetime_s": "pos",
		"size_m": "nonneg",
		"speed_mps": "nonneg",
		"color": "color",
		"spread_deg": "nonneg",
		"gravity_mps2": "float",
		"height_m": "nonneg",
	},
	"wall": {
		"count": "int",
		"lifetime_s": "pos",
		"speed_mps": "nonneg",
		"size_m": "nonneg",
		"color": "color",
		"flash_duration_s": "nonneg",
		"spread_deg": "nonneg",
		"gravity_mps2": "float",
		"flash_radius_m": "nonneg",
		"height_frac": "nonneg",
	},
	"hit": {
		"pen": {
			"count": "int",
			"lifetime_s": "pos",
			"speed_mps": "nonneg",
			"size_m": "nonneg",
			"color": "color",
			"flash_radius_m": "nonneg",
			"flash_duration_s": "nonneg",
		},
		"partial": {
			"count": "int",
			"lifetime_s": "pos",
			"speed_mps": "nonneg",
			"size_m": "nonneg",
			"color": "color",
			"flash_radius_m": "nonneg",
			"flash_duration_s": "nonneg",
		},
		"chip": {
			"count": "int",
			"lifetime_s": "pos",
			"speed_mps": "nonneg",
			"size_m": "nonneg",
			"color": "color",
			"flash_radius_m": "nonneg",
			"flash_duration_s": "nonneg",
		},
		"ricochet": {
			"count": "int",
			"lifetime_s": "pos",
			"speed_mps": "nonneg",
			"size_m": "nonneg",
			"color": "color",
			"flash_radius_m": "nonneg",
			"flash_duration_s": "nonneg",
		},
	},
	"bounce": {
		"length_m": "nonneg",
		"duration_s": "pos",
		"width_m": "nonneg",
		"color": "color",
		"turn_jitter_deg": "nonneg",
		"streak_frac": "nonneg",
		"rise": "nonneg",
	},
	"structure_step?": {"flash_radius_m": "pos", "flash_duration_s": "pos", "color": "color"},   # a structure stepped up (ADR 0062)
	"destroyed": {
		"explosion_count": "int",
		"explosion_size_m": "nonneg",
		"explosion_lifetime_s": "nonneg",
		"explosion_speed_mps": "nonneg",
		"explosion_color": "color",
		"flash_radius_m": "nonneg",
		"flash_duration_s": "nonneg",
		"spread_deg": "nonneg",
		"gravity_mps2": "float",
	},
	"wreck_smoke": {
		"count": "int",
		"lifetime_s": "pos",
		"size_m": "nonneg",
		"speed_mps": "nonneg",
		"color": "color",
		"fire_count": "int",
		"fire_lifetime_s": "nonneg",
		"fire_size_m": "nonneg",
		"fire_color": "color",
		"smoke_spread_deg": "nonneg",
		"smoke_gravity_mps2": "float",
		"fire_spread_deg": "nonneg",
		"fire_gravity_mps2": "float",
		"smoke_s": "pos",
		"fire_speed_frac": "nonneg",
	},
	"shake": {
		"own_shot_per_100mm": "nonneg",
		"hit_taken_per_100mm": "nonneg",
		"result_mult": {
			"pen": "nonneg",
			"partial": "nonneg",
			"chip": "nonneg",
			"ricochet": "nonneg",
		},
		"own_hit_min": {
			"pen": "nonneg",
			"partial": "nonneg",
			"chip": "nonneg",
			"ricochet": "nonneg",
		},
		"own_hit_source_mult?": {"tank": "nonneg", "unit": "nonneg", "splash?": "nonneg"},
		"destroyed": "nonneg",
		"decay_per_s": "pos",
		"max_offset_m": "nonneg",
	},
	"particles": {
		"min_speed_frac": "nonneg",
		"min_size_frac": "nonneg",
		"free_pad_s": "nonneg",
		"shrink_end_scale": "nonneg",
		"shrink_rate": "nonneg",
		"puff_texture_px": "int+",
		"puff_mid": "frac",
		"puff_mid_alpha": "frac",
	},
	"hit_shape": {
		"spread_deg": "nonneg",
		"gravity_mps2": "float",
	},
	"smoke_cloud": {
		"puffs_per_m2": "pos", "puff_min": "int+", "puff_max": "int+", "puff_size_frac": "pos", "height_min_m": "nonneg",
		"height_max_m": "nonneg", "color": "color", "texture_px": "int+", "puff_mid": "frac", "puff_mid_alpha": "frac",
		"spread_from": "frac", "fade_out_s": "nonneg", "drift_mps": "nonneg", "ground_alpha": "frac", "ground_color": "color",
		"seed": "int",
	},
}

const _VIEW_MODELS_SCHEMA: Dictionary = {
	"models": "obj",   # tank id -> {scene, offset_m, team_plate_position_m?, team_plate_size_m?, configurations?}: _check_models
	"units": "obj",    # wave vehicle id -> {scene, offset_m}: _check_models
	"super_paint?": "obj",   # body material name -> res:// material of the super wave paint (ADR 0052): _check_models
	"unit_view": {
		"recoil_m": "nonneg", "recoil_back_s": "pos", "recoil_return_s": "pos", "track_scroll": "bool", "link_pitch_m": "pos",
		"wreck_greybox_color": "color",
	},
	"shimmer": {
		"color": "color",
		"rim_power": "nonneg",
		"rim_strength": "nonneg",
		"band_scale_per_m": "nonneg",
		"band_speed_mps": "nonneg",
		"band_strength": "nonneg",
		"pulse_hz": "nonneg",
		"transparency_min": "frac",
		"transparency_max": "frac",
	},
	"team_plate": {
		"top_enabled": "bool",
		"size_m": "vec2",
		"position_m": "vec3",
		"height_m": "nonneg",
	},
	"motion": {
		"track_half_width_m": "nonneg",
		"recoil_m": "nonneg",
		"recoil_back_s": "pos",
		"recoil_return_s": "pos",
		"pitch_deg_per_mps2": "nonneg",
		"pitch_max_deg": "nonneg",
		"pitch_smooth_s": "nonneg",
		"accel_smooth_s": "nonneg",
		"bob_amplitude_m": "nonneg",
		"bob_wavelength_m": "pos",
		"bob_full_speed_mps": "pos",
		"wheel_radius_m": "nonneg",
	},
	"wreck": {
		"tint": "color",
		"turret_offset_m": "vec3",
		"turret_tilt_deg": "vec3",
		"gun_droop_deg": "float",
	},
	"outline": {
		"enabled": "bool",
		"color": "color",
		"grow_px": "nonneg",
		"grow_min_m": "nonneg",
		"min_zoom": "frac",
	},
	"aim_outline": {
		"color": "color",
		"width_px": "pos",
		"ref_height_px": "pos",
		"depth_bias": "nonneg",
	},
}

const _VIEW_AUDIO_SCHEMA: Dictionary = {
	"unit_size_m": "pos",
	"max_distance_m": "pos",
	"listener_height_m": "nonneg",
	"cues": {
		"fire_20": {
			"files": "strs",
			"volume_db": "float",
			"pitch": "pos",
		},
		"fire_37": {
			"files": "strs",
			"volume_db": "float",
			"pitch": "pos",
		},
		"fire_75": {
			"files": "strs",
			"volume_db": "float",
		},
		"fire_88": {
			"files": "strs",
			"volume_db": "float",
		},
		"reload_done": {
			"files": "strs",
			"volume_db": "float",
		},
		"pen": {
			"files": "strs",
			"volume_db": "float",
		},
		"partial": {
			"files": "strs",
			"volume_db": "float",
		},
		"chip": {
			"files": "strs",
			"volume_db": "float",
		},
		"ricochet": {
			"files": "strs",
			"volume_db": "float",
		},
		"ground": {
			"files": "strs",
			"volume_db": "float",
		},
		"wall": {
			"files": "strs",
			"volume_db": "float",
		},
		"tank_destroyed": {
			"files": "strs",
			"volume_db": "float",
		},
		"hit_taken_pen": {
			"files": "strs",
			"volume_db": "float",
			"pitch": "pos",
		},
		"hit_taken_bounce": {
			"files": "strs",
			"volume_db": "float",
			"pitch": "pos",
		},
		"hit_confirm_pen": {
			"files": "strs",
			"volume_db": "float",
			"pitch": "pos",
		},
		"hit_confirm": {
			"files": "strs",
			"volume_db": "float",
			"pitch": "pos",
		},
	},
	"structure_step_cue?": "str",   # a structure stepped up (ADR 0062): this cue, once, at the structure nearest to the own tank
	"own_hit": {
		"taken": {
			"pen": "str",
			"partial": "str",
			"chip": "str",
			"ricochet": "str",
		},
		"confirm": {
			"pen": "str",
			"partial": "str",
			"chip": "str",
			"ricochet": "str",
		},
	},
	"fire_by_caliber_mm": "obj",
	"engine": {
		"idle_file": "str",
		"drive_file": "str",
		"idle_db": "float",
		"drive_db": "float",
		"enemy_offset_db": "float",
		"silent_db": "float",
		"drive_full_speed_frac": "nonneg",
		"pitch_min": "nonneg",
		"pitch_max": "nonneg",
		"idle_pitch": "nonneg",
	},
	"sound_height_m": "nonneg",
}

const _AI_LEVEL: Dictionary = {
	"think_interval_ticks": "int+",
	"reaction_ticks": "int0",
	"aim_error_deg": "nonneg",
	"lead_accuracy": "frac",
	"angling_skill": "frac",
	"max_angle_deg": "nonneg",
	"retreat_hp_frac": "frac",
	"engage_range_m": "pos",
	"fire_range_m": "pos",
	"max_bloom_deg": "pos",
	"bloom_patience_ticks": "int0",
	"fire_tolerance": "pos",
	"flank_trigger_frac": "frac",
	"cover_hp_frac": "frac",
	"cover_reload_frac": "nonneg",
	"passive_push_s": "nonneg",
}

const _AI_BRAIN: Dictionary = {
	"think_stagger?": "bool",
	"velocity_ema": "frac",
	"extrapolate_max_s": "nonneg",
	"aim_error_hold_ticks": "int+",
	"angle_samples": "int+",
	"angle_recompute_ticks": "int+",
	"angle_min_gain_frac": "frac",
	"min_fire_dmg_frac": "frac",
	"fire_range_frac": "frac",
	"fire_tol_min_deg": "pos",
	"fire_tol_max_deg": "pos",
	"stop_to_fire_s": "nonneg",
	"approach_stop_frac": "pos",
	"behaviour_hysteresis": "nonneg",
	"flank_score": "nonneg",
	"flank_radius_m": "pos",
	"flank_angle_deg": "nonneg",
	"flank_release_mult": "pos",
	"flank_gain_frac": "frac",
	"flank_deficit_frac": "nonneg",
	"flank_step_deg": "pos",
	"cover_reload_score": "nonneg",
	"cover_hp_score": "nonneg",
	"cover_search_m": "pos",
	"cover_seek_m": "pos",
	"cover_commit_s": "nonneg",
	"cover_gap_m": "nonneg",
	"cover_min_extent_mult": "nonneg",
	"retreat_safe_m": "pos",
	"retreat_memory_s": "nonneg",
	"retreat_step_m": "pos",
	"finish_hp_frac": "frac",
	"search_reach_m": "pos",
	"min_range_frac": "nonneg",
	"arrive_m": "pos",
	"reverse_arc_deg": "pos",
	"waypoint_reach_m": "pos",
	"steer_gain": "pos",
	"probe_len_m": "pos",
	"probe_angle_deg": "pos",
	"probe_margin_m": "nonneg",
	"path_clearance_m": "pos",
	"path_check_m": "pos",
	"bounds_inset_m": "nonneg",
	"stuck_window_ticks": "int+",
	"stuck_move_m": "pos",
	"unstick_ticks": "int+",
	"cover_cache_ticks": "int+",
	"cover_cache_m": "pos",
	"idle_aim_m": "pos",
	"cover_min_thickness_m": "nonneg",
	"cover_anchor_lerp": "frac",
	"cover_trigger_range_mult": "pos",
	"cover_arrive_mult": "pos",
	"search_grid_div": "pos",
	"angle_switch_gain_frac": "nonneg",
	"whisker_min_throttle": "frac",
	"brake_margin_mult": "pos",
	"probe_speed_s": "nonneg",
	"probe_push_gain": "nonneg",
	"probe_slow_gain": "pos",
	"probe_slow_min": "frac",
	"align_full_deg": "nonneg",
	"align_zero_deg": "pos",
	"stuck_driven_throttle": "frac",
	"stuck_driven_frac": "frac",
	"hold_arrive_m": "pos",
	"line_block_s": "pos",
	"unblock_step_m": "pos",
	"unblock_max_m": "pos",
	"unblock_angles": "int+",
	"unblock_commit_s": "pos",
	"push_score": "nonneg",
	"push_range_mult": "pos",
	"he_min_fire_dmg_frac": "frac",
	"arc_gun_speed_mps": "pos",
	"arc_classes": "obj",
}

## One entry of `ai/difficulty.json` `brain.arc_classes` (an arcing gun's class is the first by `max_speed_mps` whose limit its muzzle speed is under).
const _AI_ARC_CLASS: Dictionary = {
	"max_speed_mps": "pos",
	"stand_m": "pos",
	"range_lo_m": "pos",
	"range_hi_m": "pos",
}

## `ai/match.json` (the match brain, roadmap 3.7): the fixed keys; the role / lane / kind tables are checked by `_check_ai_match`.
const _AI_MATCH_LEVEL: Dictionary = {
	"recall_hp_frac": "frac",
	"heal_until_frac": "frac",
	"fight_m": "pos",
	"focus_lowest": "bool",
}
const _AI_MATCH_BRAIN: Dictionary = {
	"lane_lateral_m": "nonneg",
	"lane_stagger_m": "nonneg",
	"rally_s_m": "nonneg",
	"front_rank": "int+",
	"lead_early_m": "float",
	"lead_late_m": "float",
	"lead_after_s": "nonneg",
	"hold_back_m": "nonneg",
	"front_decay_mps": "nonneg",
	"goal_arrive_m": "pos",
	"fight_linger_s": "nonneg",
	"unit_min_m": "nonneg",
	"struct_stand_m": "pos",
	"capture_gate_m": "nonneg",
	"push_min_alive": "int0",
	"push_advantage": "int0",
	"push_commit_s": "nonneg",
	"push_join_m": "pos",
	"late_push_after_s": "nonneg",
	"late_push_advantage": "int0",
	"siege_after_s": "nonneg",
	"siege_scan_m": "pos",
	"siege_clear_s": "nonneg",
	"siege_group_m": "pos",
	"siege_group_min": "int0",
	"push_fight_m": "pos",
	"stall_s": "pos",
	"via_s": "pos",
	"via_step_m": "pos",
	"capture_ring_frac": "frac",
	"recall_cooldown_s": "nonneg",
	"hq_wait_s": "nonneg",
	"heal_combat_s": "nonneg",
	"heal_combat_block_s": "nonneg",
	"kit_use_hp_frac": "frac",
	"defend_depot_progress": "frac",
	"defend_range_m": "pos",
	"defend_hq_window_s": "nonneg",
	"hq_guard_m": "nonneg",
	"shop_trip_gap_s": "nonneg",
	"shop_trip_window_s": "pos",
	"shop_trip_clear_m": "nonneg",
	"shop_save_window_s": "nonneg",
	"shop_kit_min_tier": "int0",
	"shop_idle_slots": "int+",
	"aim_error_scale": "nonneg",
	"shop_arrive_m": "pos",
	"depot_hold_frac": "frac",
	"engage_side_frac": "nonneg",
	"struct_min_dmg_frac": "frac",
	"soft_range_m": "nonneg",
	"soft_margin_m": "nonneg",
	"hq_guard_radius_m": "pos",
	"unit_backoff_m": "nonneg",
	"ring_stagger_frac": "nonneg",
	"stall_move_m": "pos",
	"stall_sample_m": "pos",
	"stall_goal_margin_m": "nonneg",
	"stall_on_road_m": "nonneg",
	"stall_spawn_m": "nonneg",
	"view_enemy_ticks": "int+",
	"view_unit_ticks": "int+",
	"view_jump_m": "pos",
	"home_via_m?": "nonneg",
	# artillery reactions (artillery-match): all optional, a missing arty_near_m / empty arty_hunt_roles = that reaction off; all-or-none, `_check_ai_match`
	"arty_near_m?": "nonneg",
	"arty_leave_m?": "pos",
	"arty_avoid_radius_m?": "pos",
	"arty_leave_max_s?": "pos",
	"arty_avoid_s?": "nonneg",
	"arty_keep_n?": "int+",
	"arty_hunt_roles?": "strs",
	"arty_hunt_max_s?": "pos",
	"arty_hunt_arrive_m?": "pos",
	# the front line (lanes_03 v2, ADR 0062): all optional, all-or-none, `_check_ai_match`; absent = every front pillbox counts as an inner one and the defence of one is off
	"gate_lane_m?": "nonneg",
	"gate_defend_window_s?": "nonneg",
	"gate_defend_range_m?": "pos",
	"gate_defend_enemy_m?": "pos",
	"gate_defend_back_m?": "nonneg",
	"gate_group_min?": "int+",
	"gate_stage_m?": "pos",
	"gate_gather_s?": "nonneg",
	"gate_group_range_m?": "pos",
	"gate_gather_arrive_m?": "pos",
	"gate_threat_m?": "nonneg",
}
const _AI_MATCH_ARTY_KEYS: Array[String] = ["arty_near_m", "arty_leave_m", "arty_avoid_radius_m", "arty_leave_max_s", "arty_avoid_s", "arty_keep_n",
		"arty_hunt_roles", "arty_hunt_max_s", "arty_hunt_arrive_m"]
const _AI_MATCH_GATE_KEYS: Array[String] = ["gate_lane_m", "gate_defend_window_s", "gate_defend_range_m", "gate_defend_enemy_m", "gate_defend_back_m",
		"gate_group_min", "gate_stage_m", "gate_gather_s", "gate_group_range_m", "gate_gather_arrive_m", "gate_threat_m"]
const _AI_MATCH_SCHEMA: Dictionary = {
	"roles_by_slot": "strs",
	"lane_by_role": "obj",
	"front_offset_m": "obj",
	"unit_priority": "strs",
	"depot_keeper_slots": "arr",
	"think_s": "pos",
	"levels": {"easy": _AI_MATCH_LEVEL, "normal": _AI_MATCH_LEVEL, "hard": _AI_MATCH_LEVEL},
	"brain": _AI_MATCH_BRAIN,
}

const _AI_DIFFICULTY_SCHEMA: Dictionary = {
	"brain": _AI_BRAIN,
	"levels": {"easy": _AI_LEVEL, "normal": _AI_LEVEL, "hard": _AI_LEVEL},
}

var _errors: PackedStringArray = PackedStringArray()
var _file_count: int = 0
var _rules: Dictionary = {}
var _tanks: Dictionary = {}
var _tank_files: Dictionary = {}   # tank id -> relative file path (duplicate detection)
var _guns: Dictionary = {}
var _rosters: Dictionary = {}   # side -> roster
var _maps: Dictionary = {}
var _ai: Dictionary = {}
var _view: Dictionary = {}
var _abilities: Dictionary = {}   # abilities.json (roadmap 2.4)
var _crew: Dictionary = {}   # crew.json
var _units: Dictionary = {}   # unit id -> units/<id>.json (match core)
var _economy: Dictionary = {}   # economy.json (match economy, ADR 0036)
var _items: Dictionary = {}   # items.json


## Loads and validates everything under [param path] (e.g. "res://data"): `rules/*.json`, `tanks/<side>/*.json`,
## `guns/*.json`, `units/*.json`, `rosters/<side>.json`, `maps/*.json`, `ai/*.json`, `view/*.json`. Replaces what was loaded before. Returns the errors, each formatted
## "<file relative to path>: <key path>: <problem>"; an empty array means the data is valid. Missing or empty
## tanks / guns / rosters / maps / ai / view folders are valid; `rules/sim.json` and `rules/armour.json` are required.
func load_dir(path: String) -> PackedStringArray:
	_clear()
	var root := path.trim_suffix("/")
	if not DirAccess.dir_exists_absolute(root):
		_errors.append("%s: data directory not found" % root)
		return _errors
	_load_rules(root)
	_load_guns(root)
	_check_retired_folders(root)
	_load_tanks(root)
	_load_rosters(root)
	_load_maps(root)
	_load_ai(root)
	_load_view(root)
	_load_ability_files(root)
	_load_units(root)
	_load_economy_files(root)
	_check_references()
	_check_match_references()
	_check_ranges_references()
	return _errors


## Number of JSON files read by the last [method load_dir].
func file_count() -> int:
	return _file_count


## Errors of the last [method load_dir] (same array it returned).
func errors() -> PackedStringArray:
	return _errors


## Swaps merged copies into the loaded data and re-runs the checks of those parts (batch experiments, `tools/batch.sh waves --rules-override`).
## [param rules_match] = a complete `rules/match.json`, [param economy] = a complete `economy.json`, [param units] = unit id -> a complete unit file (a new id adds
## a unit); an empty dictionary leaves that part alone. The dictionaries are copied, not frozen in place. Checked: the schema and cross-key checks of each swapped
## file, then every reference between match rules, units, economy and maps (unit ids / kinds / sides, `wave_gold` of every used slot, and, while the rules have
## `identical_slots` true, the slot parity of ADR 0063). Returns the problems formatted like [method load_dir]; with any problem **nothing is swapped**.
func with_overrides(rules_match: Dictionary, economy: Dictionary, units: Dictionary) -> PackedStringArray:
	var before := _errors
	_errors = PackedStringArray()
	var old_match: Variant = _rules.get("match")
	var old_economy := _economy
	var old_units := _units.duplicate()
	if not rules_match.is_empty():
		_check_header(rules_match, "rules/match.json", "match")
		_check_obj(rules_match, _MATCH_RULES_SCHEMA, "rules/match.json", "")
		_check_match_rules(rules_match, "rules/match.json")
		_rules["match"] = _freeze(rules_match.duplicate(true))
	if not economy.is_empty():
		_check_header(economy, "economy.json", "economy")
		_check_obj(economy, _ECONOMY_SCHEMA, "economy.json", "")
		_check_economy_file(economy, "economy.json")
		_economy = _freeze(economy.duplicate(true))
	for id: String in units:
		var rel := "units/%s.json" % id
		_check_header(units[id], rel, id)
		_check_obj(units[id], _UNIT_SCHEMA, rel, "")
		_check_unit(units[id], rel)
		_units[id] = _freeze((units[id] as Dictionary).duplicate(true))
	_check_match_references()
	var found := _errors
	_errors = before
	if not found.is_empty():   # nothing is swapped
		if old_match != null:
			_rules["match"] = old_match
		_economy = old_economy
		_units = old_units
	return found


## Tank definition `tanks/<side>/<id>.json` (read-only), or an empty dictionary.
func tank(id: String) -> Dictionary:
	return _tanks.get(id, {})


## Gun definition `guns/<id>.json` (read-only), or an empty dictionary.
func gun(id: String) -> Dictionary:
	return _guns.get(id, {})


## Roster `rosters/<side>.json` (read-only; `side` = "germany" / "allies"), or an empty dictionary.
func roster(side: String) -> Dictionary:
	return _rosters.get(side, {})


## Map definition `maps/<id>.json` (read-only), or an empty dictionary.
func map(id: String) -> Dictionary:
	return _maps.get(id, {})


## Rules file `rules/<name>.json` (read-only; "sim", "armour", ...), or an empty dictionary.
func rules(name: String) -> Dictionary:
	return _rules.get(name, {})


## AI data file `ai/<name>.json` (read-only; only id/source are checked here), or an empty dictionary.
func ai(name: String) -> Dictionary:
	return _ai.get(name, {})


## `abilities.json` (read-only; roles' Q abilities, the ability table, statuses), or an empty dictionary. See [AbilityRules].
func abilities() -> Dictionary:
	return _abilities


## `crew.json` (read-only; levels, XP, skills), or an empty dictionary.
func crew() -> Dictionary:
	return _crew


## Unit definition `units/<id>.json` (read-only), or an empty dictionary (match core).
func unit(id: String) -> Dictionary:
	return _units.get(id, {})


## True when `units/<id>.json` exists.
func has_unit(id: String) -> bool:
	return _units.has(id)


## Unit ids, sorted.
func unit_ids() -> PackedStringArray:
	return _sorted_keys(_units)


## True when the data dir has an `abilities.json`.
func has_abilities() -> bool:
	return not _abilities.is_empty()


## True when the data dir has a `crew.json`.
func has_crew() -> bool:
	return not _crew.is_empty()


## `economy.json` (read-only; gold, shop and team caps of match mode, ADR 0036), or an empty dictionary. See [EconomyRules].
func economy() -> Dictionary:
	return _economy


## `items.json` (read-only; the inventory items of match mode), or an empty dictionary. See [EconomyRules].
func items() -> Dictionary:
	return _items


## True when the data dir has both `economy.json` and `items.json` (match mode then runs with an economy).
func has_economy() -> bool:
	return not _economy.is_empty() and not _items.is_empty()


## View data file `view/<name>.json` (read-only; "camera", "controls", "hud", "effects", "audio", "world", "duel"),
## or an empty dictionary. Feel and look numbers of the game layer; the sim never reads them.
func view(name: String) -> Dictionary:
	return _view.get(name, {})


func has_view(name: String) -> bool:
	return _view.has(name)


func has_tank(id: String) -> bool:
	return _tanks.has(id)


func has_gun(id: String) -> bool:
	return _guns.has(id)


func has_roster(side: String) -> bool:
	return _rosters.has(side)


func has_map(id: String) -> bool:
	return _maps.has(id)


func has_rules(name: String) -> bool:
	return _rules.has(name)


## Tank ids, sorted. With [param side] ("germany" / "allies") only that side's tanks.
func tank_ids(side: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in _tanks:
		if side == "" or _tanks[id].get("side", "") == side:
			out.append(id)
	out.sort()
	return out


## Gun ids, sorted.
func gun_ids() -> PackedStringArray:
	return _sorted_keys(_guns)


## Map ids, sorted.
func map_ids() -> PackedStringArray:
	return _sorted_keys(_maps)


## Names of the loaded rules files, sorted.
func rule_names() -> PackedStringArray:
	return _sorted_keys(_rules)


## Names of the loaded ai files, sorted.
func ai_names() -> PackedStringArray:
	return _sorted_keys(_ai)


## Names of the loaded view files, sorted.
func view_names() -> PackedStringArray:
	return _sorted_keys(_view)


# --- loading ---------------------------------------------------------------------------------------------------

func _clear() -> void:
	_errors = PackedStringArray()
	_file_count = 0
	_rules = {}
	_tanks = {}
	_tank_files = {}
	_guns = {}
	_rosters = {}
	_maps = {}
	_ai = {}
	_view = {}
	_abilities = {}
	_crew = {}
	_units = {}
	_economy = {}
	_items = {}


func _load_rules(root: String) -> void:
	for file in _json_files(root + "/rules"):
		var rel := "rules/" + file
		var d := _read_file(root, rel)
		var name := file.get_basename()
		if d.is_empty():
			continue
		_check_header(d, rel, name)
		match name:
			"sim":
				_check_obj(d, _SIM_SCHEMA, rel, "")
				_check_sim_rules(d, rel)
			"armour":
				_check_obj(d, _ARMOUR_RULES_SCHEMA, rel, "")
				_check_armour_rules(d, rel)
			"match":
				_check_obj(d, _MATCH_RULES_SCHEMA, rel, "")
				_check_match_rules(d, rel)
			"skirmish":
				_check_obj(d, _SKIRMISH_RULES_SCHEMA, rel, "")
				_check_skirmish_rules(d, rel)
			"ranges":
				_check_obj(d, _RANGES_RULES_SCHEMA, rel, "")
				_check_ranges_rules(d, rel)
			"scenery":
				_check_obj(d, _SCENERY_RULES_SCHEMA, rel, "")
				_check_scenery_rules(d, rel)
		_rules[name] = _freeze(d)
	for required in ["sim", "armour"]:
		if not _rules.has(required) and not FileAccess.file_exists("%s/rules/%s.json" % [root, required]):
			_errors.append("rules/%s.json: missing file" % required)


func _load_guns(root: String) -> void:
	for file in _json_files(root + "/guns"):
		var rel := "guns/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var id := file.get_basename()
		_check_header(d, rel, id)
		_check_obj(d, _GUN_SCHEMA, rel, "")
		_check_gun_ammo(d.get("ammo"), rel)
		_check_gun_rules(d, rel)
		_guns[id] = _freeze(d)


## Kits and engines were removed by the progression overhaul (ADR 0050): a `kits/` or `engines/` folder is an error.
func _check_retired_folders(root: String) -> void:
	for folder: String in ["kits", "engines"]:
		if DirAccess.dir_exists_absolute(root + "/" + folder):
			_errors.append("%s/: retired (%s)" % [folder, _RETIRED_KITS_ENGINES])


## `rosters/<side>.json`: the file name is the side; a name that is not a side is an error (and the file is not stored).
## Runs after the tanks are loaded (the roster entries are checked against them).
func _load_rosters(root: String) -> void:
	for file in _json_files(root + "/rosters"):
		var rel := "rosters/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var side := file.get_basename()
		_check_header(d, rel, side)
		if not SIDES.has(side):
			_errors.append("%s: unknown roster file (the file name is the side: %s)" % [rel, " or ".join(SIDES)])
			continue
		_check_obj(d, _ROSTER_SCHEMA, rel, "")
		_check_roster(d, rel, side)
		_rosters[side] = _freeze(d)


func _load_tanks(root: String) -> void:
	var tanks_dir := root + "/tanks"
	for file in _json_files(tanks_dir):
		_errors.append("tanks/%s: tank files belong in tanks/<side>/ (%s)" % [file, "/".join(SIDES)])
	var side_dirs := _sub_dirs(tanks_dir)
	for side in side_dirs:
		if not SIDES.has(side):
			_errors.append("tanks/%s: unknown side folder (expected %s)" % [side, " or ".join(SIDES)])
			continue
		for file in _json_files("%s/%s" % [tanks_dir, side]):
			var rel := "tanks/%s/%s" % [side, file]
			var d := _read_file(root, rel)
			if d.is_empty():
				continue
			var id := file.get_basename()
			_check_header(d, rel, id)
			_check_obj(d, _TANK_SCHEMA, rel, "")
			_check_tank_rules(d, rel, side)
			_check_tank_upgrades(d, rel)
			if _tank_files.has(id):
				_errors.append("%s: id: duplicate tank id '%s' (also %s)" % [rel, id, _tank_files[id]])
				continue
			_tank_files[id] = rel
			_tanks[id] = _freeze(d)


func _load_maps(root: String) -> void:
	for file in _json_files(root + "/maps"):
		var rel := "maps/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var id := file.get_basename()
		_check_header(d, rel, id)
		_check_obj(d, _MAP_SCHEMA, rel, "")
		_check_map(d, rel)
		_maps[id] = _freeze(d)


func _load_ai(root: String) -> void:
	for file in _json_files(root + "/ai"):
		var rel := "ai/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var name := file.get_basename()
		_check_header(d, rel, name)
		if name == "difficulty":
			_check_obj(d, _AI_DIFFICULTY_SCHEMA, rel, "")
			_check_ai_difficulty(d, rel)
		elif name == "match":
			_check_obj(d, _AI_MATCH_SCHEMA, rel, "")
			_check_ai_match(d, rel)
		elif name == "skirmish":
			_check_obj(d, _AI_SKIRMISH_SCHEMA, rel, "")
		_ai[name] = _freeze(d)


func _load_view(root: String) -> void:
	for file in _json_files(root + "/view"):
		var rel := "view/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var name := file.get_basename()
		if name == "village_kit":   # the village kit's manifest (written with the glbs, read tolerantly by game/view/village_kit.gd): only its shape is checked
			_check_village_manifest(d, rel)
			_view[name] = _freeze(d)
			continue
		_check_header(d, rel, name)
		match name:
			"village_kit_ids":
				_check_obj(d, {"props": "strs"}, rel, "")
			"duel":
				_check_obj(d, _VIEW_DUEL_SCHEMA, rel, "")
			"camera":
				_check_obj(d, _VIEW_CAMERA_SCHEMA, rel, "")
				_check_camera(d, rel)
			"controls":
				_check_obj(d, _VIEW_CONTROLS_SCHEMA, rel, "")
			"world":
				_check_obj(d, _VIEW_WORLD_SCHEMA, rel, "")
				_check_world_light(d, rel)
				_check_world_map(d, rel)
			"minimap":
				_check_obj(d, _VIEW_MINIMAP_SCHEMA, rel, "")
			"hud":
				_check_obj(d, _VIEW_HUD_SCHEMA, rel, "")
				_check_ability_ui(d, rel)
			"fog":
				_check_obj(d, _VIEW_FOG_SCHEMA, rel, "")
			"perf":
				_check_obj(d, _VIEW_PERF_SCHEMA, rel, "")
			"sandbox":
				_check_obj(d, _VIEW_SANDBOX_SCHEMA, rel, "")
			"hud_themes":
				_check_obj(d, _HUD_THEMES_SCHEMA, rel, "")
				_check_hud_themes(d, rel)
			"hud_layout":
				_check_obj(d, _VIEW_HUD_LAYOUT_SCHEMA, rel, "")
				_check_hud_layout(d, rel)
			"effects":
				_check_obj(d, _VIEW_EFFECTS_SCHEMA, rel, "")
			"audio":
				_check_obj(d, _VIEW_AUDIO_SCHEMA, rel, "")
			"models":
				_check_obj(d, _VIEW_MODELS_SCHEMA, rel, "")
				_check_models(d, rel)
		_view[name] = _freeze(d)


## `hud_themes.json`: the option ids, the faction-by-side map and the width options are consistent, and every theme has
## every font role (existing font file), colour, panel (existing texture or a flat colour, 4 margins, 4 content margins,
## modulate) and a number field that names one of its own panels.
func _check_hud_themes(d: Dictionary, rel: String) -> void:
	var themes: Variant = d.get("themes")
	var needed: Array[String] = []
	var option_ids: Array[String] = []
	for o: Variant in d.get("options", []):
		if o is Dictionary:
			_check_obj(o, {"id": "str", "label": "str"}, rel, "options")
			option_ids.append(str(o.get("id")))
	if option_ids.is_empty():
		_err(rel, "options", "needs at least one {id, label} entry")
	if d.get("default") is String and not option_ids.has(d["default"]):
		_err(rel, "default", "'%s' is not one of the options (%s)" % [d["default"], ", ".join(option_ids)])
	var by_side: Variant = d.get("faction_by_side")
	if by_side is Dictionary:
		for side: String in ["german", "allied"]:
			if not (by_side as Dictionary).has(side):
				_err(rel, "faction_by_side." + side, "missing required key (theme id of that side)")
		for side: String in by_side:
			needed.append(str(by_side[side]))
		if d.get("default_side") is String and not (by_side as Dictionary).has(d["default_side"]):
			_err(rel, "default_side", "'%s' is not a key of faction_by_side" % d["default_side"])
	var width_ids: Array[String] = []
	for o: Variant in d.get("width_options", []):
		if o is Dictionary:
			_check_obj(o, {"id": "str", "label": "str"}, rel, "width_options")
			width_ids.append(str(o.get("id")))
	if d.get("width_default") is String and not width_ids.has(d["width_default"]):
		_err(rel, "width_default", "'%s' is not one of width_options (%s)" % [d["width_default"], ", ".join(width_ids)])
	for id in option_ids:
		if id != "faction":
			needed.append(id)   # an option that is not the side-resolved one names a theme itself
	if not (themes is Dictionary):
		return
	for id in needed:
		if not (themes as Dictionary).has(id):
			_err(rel, "themes." + id, "missing required theme (named by options / faction_by_side)")
	for id: String in themes:
		var t: Variant = themes[id]
		var tp := "themes." + id
		if not (t is Dictionary):
			_err(rel, tp, "expected an object, got %s" % _describe(t))
			continue
		_check_obj(t, _HUD_THEME_SCHEMA, rel, tp)
		_check_hud_theme_tables(t, rel, tp)


func _check_hud_theme_tables(t: Dictionary, rel: String, tp: String) -> void:
	var fonts: Variant = t.get("fonts")
	if fonts is Dictionary:
		for role in HUD_THEME_ROLES:
			var f: Variant = (fonts as Dictionary).get(role)
			if not (f is Dictionary):
				_err(rel, "%s.fonts.%s" % [tp, role], "missing required font role (object {file, weight?, spacing_px?})")
				continue
			_check_obj(f, {"file": "str", "cap?": "pos", "weight?": "pos", "spacing_px?": "nonneg", "line_trim_px?": "nonneg"}, rel, "%s.fonts.%s" % [tp, role])
			_check_res_file(f.get("file"), rel, "%s.fonts.%s.file" % [tp, role])
	var colors: Variant = t.get("colors")
	if colors is Dictionary:
		for name in HUD_THEME_COLORS:
			if not (colors as Dictionary).has(name):
				_err(rel, "%s.colors.%s" % [tp, name], "missing required colour")
			else:
				_check_value(colors[name], "color", rel, "%s.colors.%s" % [tp, name])
	var panels: Variant = t.get("panels")
	if panels is Dictionary:
		for name in HUD_THEME_PANELS:
			var pp := "%s.panels.%s" % [tp, name]
			var p: Variant = (panels as Dictionary).get(name)
			if not (p is Dictionary):
				_err(rel, pp, "missing required panel (object {texture | color, margins, content_margins, modulate})")
				continue
			_check_obj(p, {"margins": "arr", "content_margins": "arr", "modulate": "color", "texture?": "str", "color?": "color",
					"axis?": "arr"}, rel, pp)
			if not p.has("texture") and not p.has("color"):
				_err(rel, pp, "needs a texture (nine-patch png) or a flat color")
			if p.has("texture"):
				_check_res_file(p["texture"], rel, pp + ".texture")
			for key: String in ["margins", "content_margins"]:
				var m: Variant = p.get(key)
				if m is Array:
					var ok := (m as Array).size() == 4
					for v: Variant in m:
						ok = ok and _is_num(v) and float(v) >= 0.0
					if not ok:
						_err(rel, "%s.%s" % [pp, key], "expected four numbers >= 0 [left, top, right, bottom], got %s" % _describe(m))
			var axis: Variant = p.get("axis")
			if axis is Array:
				var ok := (axis as Array).size() == 2
				for v: Variant in axis:
					ok = ok and ["stretch", "tile", "tile_fit"].has(v)
				if not ok:
					_err(rel, pp + ".axis", "expected [horizontal, vertical] of stretch|tile|tile_fit, got %s" % _describe(axis))
		var nf: Variant = t.get("number_field")
		if nf is Dictionary and nf.get("panel") is String and not (panels as Dictionary).has(nf["panel"]):
			_err(rel, tp + ".number_field.panel", "'%s' is not a panel of this theme" % nf["panel"])


## A `res://` path must name an existing file (checked on disk, so a fresh clone without an import run passes).
func _check_res_file(v: Variant, rel: String, path: String) -> void:
	if not (v is String) or not (v as String).begins_with("res://"):
		_err(rel, path, "expected a res:// file path, got %s" % _describe(v))
	elif not FileAccess.file_exists(v):
		_err(rel, path, "file '%s' not found" % v)


## `hud_layout.json`: `frame.aspect` is two numbers above 0, the message durations cover `info` / `warning` / `banner` and every
## own HQ label side exists, the sizes of the cluster add up (all item slots fit next to Q / E inside the panel: checked in the
## tests of `TankCluster`, here only that the numbers are positive).
func _check_hud_layout(d: Dictionary, rel: String) -> void:
	var frame: Variant = d.get("frame")
	if frame is Dictionary and _is_vec2(frame.get("aspect")):
		var a: Array = frame["aspect"]
		if float(a[0]) <= 0.0 or float(a[1]) <= 0.0:
			_err(rel, "frame.aspect", "both numbers must be above 0, got %s" % _describe(a))
	var msg: Variant = d.get("message")
	if msg is Dictionary and msg.get("durations") is Dictionary:
		for kind: String in ["info", "warning", "banner"]:
			var v: Variant = msg["durations"].get(kind)
			if not _is_num(v) or float(v) <= 0.0:
				_err(rel, "message.durations." + kind, "expected seconds above 0, got %s" % _describe(v))
	var strip: Variant = d.get("strip")
	if strip is Dictionary and strip.get("own_labels") is Dictionary:
		for side: String in ["german", "allied"]:
			if typeof(strip["own_labels"].get(side)) != TYPE_STRING:
				_err(rel, "strip.own_labels." + side, "expected a string")


## `world.json` `map`: every ground look, prism look, structure and objective kind has its entry (the per-look tables are
## checked here because their keys are data), the tree canopy colours are colours and each structure model file exists.
func _check_world_map(d: Dictionary, rel: String) -> void:
	var m: Variant = d.get("map")
	if not (m is Dictionary):
		return   # the schema check reported it
	var tables: Array = [
		["ground_looks", _GROUND_LOOKS_BASE.split("|"), {"color": "color", "y_m": "nonneg"}],
		["looks", _MAP_PRISM_LOOKS, {"wall": "color", "roof": "color", "team_roof?": "bool"}],
		["structures", _MAP_STRUCTURE_LOOKS, {"model": "str", "footprint_m": "vec2", "height_m": "nonneg"}],
	]
	var extra_looks: Variant = (m as Dictionary).get("ground_looks")
	if extra_looks is Dictionary:
		for look: String in _GROUND_LOOKS_EXTRA.split("|"):
			if (extra_looks as Dictionary).has(look):
				_check_obj((extra_looks as Dictionary)[look] if (extra_looks as Dictionary)[look] is Dictionary else {}, {"color": "color", "y_m": "nonneg"}, rel, "map.ground_looks." + look)
	if (m as Dictionary).get("objective") is Dictionary:
		tables.append(["objective.kinds", _OBJECTIVE_KINDS.split("|"),
				{"font_size": "int+", "label_height_m": "nonneg", "label_alpha": "frac", "alpha_mul": "frac"}])
	for table: Array in tables:
		var path := String(table[0])
		var node: Variant = m
		for part in path.split("."):
			node = (node as Dictionary).get(part) if node is Dictionary else null
		if not (node is Dictionary):
			_err(rel, "map." + path, "missing required object (one entry per %s)" % ", ".join(table[1]))
			continue
		for key: String in table[1]:
			var entry_path := "map.%s.%s" % [path, key]
			var entry: Variant = (node as Dictionary).get(key)
			if not (entry is Dictionary):
				_err(rel, entry_path, "expected an object, got %s" % _describe(entry))
				continue
			_check_obj(entry, table[2], rel, entry_path)
			if path == "objective.kinds" and typeof(entry.get("prefix")) != TYPE_STRING:
				_err(rel, entry_path + ".prefix", "expected a string (may be empty)")
			var fp: Variant = entry.get("footprint_m")
			if path == "structures" and _is_vec2(fp) and (float(fp[0]) <= 0.0 or float(fp[1]) <= 0.0):
				_err(rel, entry_path + ".footprint_m", "both sides must be above 0, got %s" % _describe(fp))
			if path == "structures" and entry.get("model") is String and not ResourceLoader.exists(String(entry["model"])):
				_err(rel, entry_path + ".model", "model file '%s' not found" % entry["model"])
	_check_world_terrain(m as Dictionary, rel)
	_check_world_kit(m as Dictionary, rel)
	var tree: Variant = (m as Dictionary).get("tree")
	if tree is Dictionary and (tree as Dictionary).get("canopy_colors") is Array:
		var colors: Array = tree["canopy_colors"]
		if colors.is_empty():
			_err(rel, "map.tree.canopy_colors", "needs at least one colour")
		for i in colors.size():
			_check_value(colors[i], "color", rel, "map.tree.canopy_colors[%d]" % i)


## `world.json` `map.terrain`: every ground layer has its texture / grading entry, every ground look its decal entry (a known layer, a
## `strength`, an optional `water_depth` for a ford), the lane / bank / scree layers exist, the shore is narrower than the deep water.
## (A texture file that is missing is not an error: the view falls back to a placeholder.)
func _check_world_terrain(m: Dictionary, rel: String) -> void:
	var t: Variant = m.get("terrain")
	if not (t is Dictionary):
		return
	var layers: Variant = (t as Dictionary).get("layers")
	if layers is Dictionary:
		for id: String in _TERRAIN_LAYERS:
			var entry: Variant = (layers as Dictionary).get(id)
			if not (entry is Dictionary):
				_err(rel, "map.terrain.layers." + id, "expected an object, got %s" % _describe(entry))
				continue
			_check_obj(entry, _TERRAIN_LAYER_SCHEMA, rel, "map.terrain.layers." + id)
		for id: String in layers:
			if not _TERRAIN_LAYERS.has(id):
				_err(rel, "map.terrain.layers." + id, "unknown layer (one of %s)" % ", ".join(_TERRAIN_LAYERS))
	else:
		_err(rel, "map.terrain.layers", "missing required object (one entry per %s)" % ", ".join(_TERRAIN_LAYERS))
	var splat: Variant = (t as Dictionary).get("splat")
	if not (splat is Dictionary):
		return
	var decals: Variant = (splat as Dictionary).get("decals")
	if decals is Dictionary:
		for look: String in _GROUND_LOOKS.split("|"):
			var d: Variant = (decals as Dictionary).get(look)
			if d == null and _GROUND_LOOKS_EXTRA.split("|").has(look):
				continue   # a look added later: optional
			if not (d is Dictionary):
				_err(rel, "map.terrain.splat.decals." + look, "expected an object {layer, strength}, got %s" % _describe(d))
				continue
			_check_obj(d, {"layer": "str", "strength": "frac", "water_depth?": "frac", "merge?": "str", "layer2?": "str", "strength2?": "frac",
					"verge?": {"layer": "str", "strength": "frac", "width_m": "pos"}}, rel, "map.terrain.splat.decals." + look)
			_check_painted_layer(d.get("layer"), rel, "map.terrain.splat.decals.%s.layer" % look)
			if d.has("layer2"):
				_check_painted_layer(d.get("layer2"), rel, "map.terrain.splat.decals.%s.layer2" % look)
				if not d.has("strength2"):
					_err(rel, "map.terrain.splat.decals.%s.strength2" % look, "missing required key (layer2 needs its strength)")
			if d.get("verge") is Dictionary:
				_check_painted_layer(d["verge"].get("layer"), rel, "map.terrain.splat.decals.%s.verge.layer" % look)
		for look: String in decals:
			if not _GROUND_LOOKS.split("|").has(look):
				_err(rel, "map.terrain.splat.decals." + look, "unknown ground look (one of %s)" % _GROUND_LOOKS.replace("|", ", "))
	else:
		_err(rel, "map.terrain.splat.decals", "missing required object (one entry per ground look)")
	var track: Variant = (splat as Dictionary).get("track")
	if track is Dictionary:
		var looks_known := _GROUND_LOOKS.split("|")
		for look: Variant in (track.get("decal_looks") if track.get("decal_looks") is Array else []):
			if not looks_known.has(str(look)):
				_err(rel, "map.terrain.splat.track.decal_looks", "unknown ground look '%s'" % str(look))
		var kinds: Variant = track.get("kinds")
		if kinds is Dictionary:
			# the shader's kind-byte thresholds are midpoints of these: road decal 0 < street < road_main < lane 255, all distinct
			var taken: Dictionary = {}
			for look: String in kinds:
				if _is_num(kinds[look]):
					var kv := int(kinds[look])
					if kv <= 0 or kv >= 255:
						_err(rel, "map.terrain.splat.track.kinds." + look, "must lie between the road decal (0) and the lane (255), got %d" % kv)
					elif taken.has(kv):
						_err(rel, "map.terrain.splat.track.kinds." + look, "kind byte %d is already used by '%s' (the kinds must be distinct)" % [kv, taken[kv]])
					taken[kv] = look
			if _is_num(kinds.get("street")) and _is_num(kinds.get("road_main")) and int(kinds["street"]) >= int(kinds["road_main"]):
				_err(rel, "map.terrain.splat.track.kinds.street", "must be below road_main (order: road decal 0 < street < road_main < lane 255)")
			for look: String in kinds:
				if not looks_known.has(look):
					_err(rel, "map.terrain.splat.track.kinds." + look, "unknown ground look (one of %s)" % _GROUND_LOOKS.replace("|", ", "))
				elif not _is_num(kinds[look]) or float(kinds[look]) != floorf(float(kinds[look])) or float(kinds[look]) < 0.0 or float(kinds[look]) > 255.0:
					_err(rel, "map.terrain.splat.track.kinds." + look, "expected a whole number 0..255 (the kind byte), got %s" % _describe(kinds[look]))
	var odecals: Variant = (splat as Dictionary).get("obstacle_decals")
	if odecals is Dictionary:
		for look: String in odecals:
			var op := "map.terrain.splat.obstacle_decals." + look
			if not _OBSTACLE_LOOKS.split("|").has(look):
				_err(rel, op, "unknown obstacle look (one of %s)" % _OBSTACLE_LOOKS.replace("|", ", "))
			if not (odecals[look] is Dictionary):
				_err(rel, op, "expected an object {layer, strength, grow_m?, soft_m?, round_m?}, got %s" % _describe(odecals[look]))
				continue
			_check_obj(odecals[look], {"layer": "str", "strength": "frac", "grow_m?": "nonneg", "soft_m?": "nonneg", "round_m?": "nonneg"}, rel, op)
			_check_painted_layer((odecals[look] as Dictionary).get("layer"), rel, op + ".layer")
	for key: String in ["lane.margin_layer", "lane.road_layer", "bank.layer", "scree.layer"]:
		var parts := key.split(".")
		var node: Variant = (splat as Dictionary).get(parts[0])
		if node is Dictionary:
			_check_painted_layer((node as Dictionary).get(parts[1]), rel, "map.terrain.splat." + key)
	var water: Variant = (splat as Dictionary).get("water")
	if water is Dictionary and _is_num(water.get("deep_m")) and _is_num(water.get("shore_m")) \
			and float(water["shore_m"]) >= float(water["deep_m"]):
		_err(rel, "map.terrain.splat.water.shore_m", "must be below deep_m")


## Rule name -> the keys it needs (prop ids unless noted) in `world.json` `map.kit.looks.<look>`.
const _KIT_RULES: Dictionary = {
	"house": {"variants": "strs", "ruin": "str", "ruin_share": "frac", "slack": "nonneg"},
	"barn": {"prop": "str", "narrow": "str", "narrow_aspect": "pos"},
	"wall": {"low": "str", "low_alt": "str", "alt_share": "frac", "high": "str"},
	"tree": {"props": "strs", "scale_min": "frac", "scale_from?": "enum:obstacle|fixed", "scale_max?": "pos"},
	"forest": {"props": "strs", "spacing_m": "pos", "jitter_m": "nonneg", "edge_spacing_m": "pos", "edge_inset_m": "nonneg", "edge_band_m": "nonneg",
			"min_gap_m": "pos", "scale_min": "pos", "scale_max": "pos"},
	"stretch": {"prop": "str"},
	"tile": {"prop": "str"},
}


## `world.json` `map.kit`: every prop has {fair, shadows, range_m} and its glb exists; every look rule is known, has its keys and names
## props of the table; deck / cliff_rocks / clutter name props of the table; the clutter prop lists exist for each anchor kind.
func _check_world_kit(m: Dictionary, rel: String) -> void:
	var street: Variant = ((m.get("terrain") as Dictionary).get("road") as Dictionary).get("street") if m.get("terrain") is Dictionary and (m["terrain"] as Dictionary).get("road") is Dictionary else null
	if street is Dictionary:   # the cobble / tint look of the village street is one feature: all four keys or none
		var present: Array[String] = []
		for k: String in ["tint", "tint_mix", "cobble", "cobble_scale_m"]:
			if (street as Dictionary).has(k):
				present.append(k)
		if not present.is_empty() and present.size() < 4:
			_err(rel, "map.terrain.road.street", "tint, tint_mix, cobble and cobble_scale_m go together (have %s)" % ", ".join(present))
	var kit: Variant = m.get("kit")
	if not (kit is Dictionary):
		return
	var props: Variant = (kit as Dictionary).get("props")
	var prop_ids: Array = []
	if props is Dictionary:
		for id: String in props:
			var path := "map.kit.props." + id
			if not (props[id] is Dictionary):
				_err(rel, path, "expected an object {fair, shadows, range_m}, got %s" % _describe(props[id]))
				continue
			_check_obj(props[id], {"fair": "bool", "shadows": "bool", "range_m": "nonneg", "tint?": "vec3", "min_thickness_m?": "pos", "max_thickness_m?": "pos"}, rel, path)
			var tint: Variant = props[id].get("tint")
			if tint is Array and (tint as Array).size() == 3:
				for c: Variant in tint:
					if _is_num(c) and float(c) < 0.0:
						_err(rel, path + ".tint", "colour multipliers must be >= 0, got %s" % str(tint))
						break
			if _is_num(props[id].get("min_thickness_m")) and _is_num(props[id].get("max_thickness_m")) and float(props[id]["min_thickness_m"]) > float(props[id]["max_thickness_m"]):
				_err(rel, path + ".min_thickness_m", "must not be above max_thickness_m")
			prop_ids.append(id)
			var dir: Variant = (kit as Dictionary).get("dir")
			if dir is String and not ResourceLoader.exists(String(dir) + id + ".glb"):
				_err(rel, path, "model file '%s%s.glb' not found" % [dir, id])
	var looks: Variant = (kit as Dictionary).get("looks")
	if looks is Dictionary:
		for look: String in looks:
			var lp := "map.kit.looks." + look
			if not _OBSTACLE_LOOKS.split("|").has(look):
				_err(rel, lp, "unknown obstacle look (one of %s)" % _OBSTACLE_LOOKS.replace("|", ", "))
			var rule: Variant = looks[look]
			if not (rule is Dictionary) or not _KIT_RULES.has((rule as Dictionary).get("rule")):
				_err(rel, lp + ".rule", "expected one of %s" % ", ".join(_KIT_RULES.keys()))
				continue
			var schema: Dictionary = (_KIT_RULES[rule["rule"]] as Dictionary).duplicate()
			schema["rule"] = "str"
			schema["structure?"] = "bool"
			_check_obj(rule, schema, rel, lp)
			for key: String in ["prop", "ruin", "narrow", "low", "low_alt", "high"]:
				if rule.get(key) is String and not prop_ids.has(rule[key]):
					_err(rel, "%s.%s" % [lp, key], "unknown kit prop '%s'" % rule[key])
			for key: String in ["variants", "props"]:
				for id: Variant in (rule.get(key) if rule.get(key) is Array else []):
					if not prop_ids.has(id):
						_err(rel, "%s.%s" % [lp, key], "unknown kit prop '%s'" % str(id))
	_check_forest_rule(m, (kit as Dictionary).get("looks"), rel)
	for id: Variant in ((kit as Dictionary).get("door_minus_z") if (kit as Dictionary).get("door_minus_z") is Array else []):
		if not prop_ids.has(id):
			_err(rel, "map.kit.door_minus_z", "unknown kit prop '%s'" % str(id))
	var dressing: Variant = (kit as Dictionary).get("dressing")
	if dressing is Dictionary:
		if dressing.get("default") is String and not prop_ids.has(dressing["default"]):
			_err(rel, "map.kit.dressing.default", "unknown kit prop '%s'" % dressing["default"])
		var fb: Variant = dressing.get("fallback")
		if fb is Dictionary:
			for id: String in fb:
				var fp := "map.kit.dressing.fallback." + id
				if not (fb[id] is Dictionary):
					_err(rel, fp, "expected an object {prop, scale}, got %s" % _describe(fb[id]))
					continue
				if fb[id].has("pieces"):   # a fallback made of several kit props: `pieces: [{prop, offset? [x, z], yaw_deg?, scale? (a number or [x, y, z])}]`
					var pieces: Variant = fb[id]["pieces"]
					if not (pieces is Array) or (pieces as Array).is_empty():
						_err(rel, fp + ".pieces", "needs a non-empty list of {prop, offset?, yaw_deg?, scale?}")
						continue
					for k in (pieces as Array).size():
						var pp := "%s.pieces[%d]" % [fp, k]
						if not (pieces[k] is Dictionary):
							_err(rel, pp, "expected an object, got %s" % _describe(pieces[k]))
							continue
						_check_obj(pieces[k], {"prop": "str", "offset?": "vec2", "yaw_deg?": "float"}, rel, pp)
						if pieces[k].get("prop") is String and not prop_ids.has(pieces[k]["prop"]):
							_err(rel, pp + ".prop", "unknown kit prop '%s'" % pieces[k]["prop"])
						var sc: Variant = pieces[k].get("scale")
						if sc is Array:
							_check_value(sc, "vec3", rel, pp + ".scale")
							for c: Variant in sc:
								if _is_num(c) and float(c) <= 0.0:
									_err(rel, pp + ".scale", "every factor must be > 0, got %s" % str(sc))
									break
						elif sc != null:
							_check_value(sc, "pos", rel, pp + ".scale")
					continue
				_check_obj(fb[id], {"prop": "str", "scale": "pos"}, rel, fp)
				if fb[id].get("prop") is String and not prop_ids.has(fb[id]["prop"]):
					_err(rel, fp + ".prop", "unknown kit prop '%s'" % fb[id]["prop"])
	var fence_rule: Variant = (m.get("scenery") as Dictionary).get("fence") if m.get("scenery") is Dictionary else null
	if fence_rule is Dictionary:
		if fence_rule.get("prop") is String and not prop_ids.has(fence_rule["prop"]):
			_err(rel, "map.scenery.fence.prop", "unknown kit prop '%s'" % fence_rule["prop"])
		if _is_num(fence_rule.get("width_min")) and _is_num(fence_rule.get("width_max")) and float(fence_rule["width_min"]) > float(fence_rule["width_max"]):
			_err(rel, "map.scenery.fence.width_min", "must not be above width_max")
	var deck: Variant = (kit as Dictionary).get("deck")
	if deck is Dictionary and deck.get("prop") is String and not prop_ids.has(deck["prop"]):
		_err(rel, "map.kit.deck.prop", "unknown kit prop '%s'" % deck["prop"])
	var rocks: Variant = (kit as Dictionary).get("cliff_rocks")
	if rocks is Dictionary and rocks.get("props") is Array:
		for id: Variant in rocks["props"]:
			if not prop_ids.has(id):
				_err(rel, "map.kit.cliff_rocks.props", "unknown kit prop '%s'" % str(id))
	var clutter: Variant = (kit as Dictionary).get("clutter")
	if clutter is Dictionary:
		if clutter.get("pole") is String and not prop_ids.has(clutter["pole"]):
			_err(rel, "map.kit.clutter.pole", "unknown kit prop '%s'" % clutter["pole"])
		var band: Variant = clutter.get("yard_band_m")
		if _is_vec2(band) and (float(band[0]) < 0.0 or float(band[0]) > float(band[1])):
			_err(rel, "map.kit.clutter.yard_band_m", "expected [min, max] with 0 <= min <= max, got %s" % str(band))
		var avoid: Variant = clutter.get("avoid_decals")
		if avoid is Dictionary:
			for look: String in avoid:
				if not _GROUND_LOOKS.split("|").has(look):
					_err(rel, "map.kit.clutter.avoid_decals." + look, "unknown ground look (one of %s)" % _GROUND_LOOKS.replace("|", ", "))
				else:
					_check_value(avoid[look], "nonneg", rel, "map.kit.clutter.avoid_decals." + look)
		var lists: Variant = clutter.get("props")
		if lists is Dictionary:
			if (lists as Dictionary).has("yard"):
				var yl: Variant = lists["yard"]
				if not (yl is Array) or (yl as Array).is_empty():
					_err(rel, "map.kit.clutter.props.yard", "needs a non-empty list of kit props")
				else:
					for id: Variant in yl:
						if not prop_ids.has(id):
							_err(rel, "map.kit.clutter.props.yard", "unknown kit prop '%s'" % str(id))
			for kind: String in ["depot", "village", "house"]:
				var l: Variant = (lists as Dictionary).get(kind)
				if not (l is Array) or (l as Array).is_empty():
					_err(rel, "map.kit.clutter.props." + kind, "needs a non-empty list of kit props")
					continue
				for id: Variant in l:
					if not prop_ids.has(id):
						_err(rel, "map.kit.clutter.props." + kind, "unknown kit prop '%s'" % str(id))


## The tree looks of `map.kit.looks` that draw at the kit's own size (`tree` with `scale_from` `fixed`, `forest`): `scale_min` <= `scale_max`, the forest lattice
## jitter below half the spacing (so a tree stays in its cell), `min_gap_m` at most 2 m (the view's gap check looks one 2 m cell round the tree), and
## `map.tree.fixed` (the greybox size) present.
func _check_forest_rule(m: Dictionary, looks: Variant, rel: String) -> void:
	if not (looks is Dictionary):
		return
	var needs_fixed := false
	var tree: Variant = (looks as Dictionary).get("tree")
	if tree is Dictionary and (tree as Dictionary).get("scale_from") == "fixed":
		needs_fixed = true
		if not _is_num(tree.get("scale_max")):
			_err(rel, "map.kit.looks.tree.scale_max", "needed with scale_from fixed")
		elif _is_num(tree.get("scale_min")) and float(tree["scale_min"]) > float(tree["scale_max"]):
			_err(rel, "map.kit.looks.tree.scale_max", "must be at least scale_min")
	var forest: Variant = (looks as Dictionary).get("forest")
	if forest is Dictionary:
		needs_fixed = true
		var f: Dictionary = forest
		if _is_num(f.get("scale_min")) and _is_num(f.get("scale_max")) and float(f["scale_min"]) > float(f["scale_max"]):
			_err(rel, "map.kit.looks.forest.scale_max", "must be at least scale_min")
		if _is_num(f.get("jitter_m")) and _is_num(f.get("spacing_m")) and float(f["jitter_m"]) * 2.0 >= float(f["spacing_m"]):
			_err(rel, "map.kit.looks.forest.jitter_m", "must be below half of spacing_m")
		if _is_num(f.get("min_gap_m")) and float(f["min_gap_m"]) > 2.0:
			_err(rel, "map.kit.looks.forest.min_gap_m", "at most 2 m (the view's gap check looks one 2 m cell round a tree)")
		if f.get("props") is Array and (f["props"] as Array).is_empty():
			_err(rel, "map.kit.looks.forest.props", "needs at least one kit prop")
	var t: Variant = m.get("tree")
	if needs_fixed and not (t is Dictionary and (t as Dictionary).get("fixed") is Dictionary):
		_err(rel, "map.tree.fixed", "needed: a tree drawn at a fixed scale has a greybox size (height_m, trunk_radius_m, canopy_radius_m)")


func _check_painted_layer(v: Variant, rel: String, path: String) -> void:
	if typeof(v) != TYPE_STRING or not _TERRAIN_LAYERS.has(v) or v == "grass":
		_err(rel, path, "must be a painted ground layer (one of %s; grass is the rest)" % ", ".join(_TERRAIN_LAYERS.slice(1)))


## `hud.json` `ability_ui`: `texts` values are strings, every `icons.<id>` has a known `shape`.
func _check_ability_ui(d: Dictionary, rel: String) -> void:
	var ui: Variant = d.get("ability_ui")
	if not (ui is Dictionary):
		return
	for key: String in ["texts", "blocked_texts"]:
		var texts: Variant = ui.get(key)
		if texts is Dictionary:
			for reason: String in texts:
				if typeof(texts[reason]) != TYPE_STRING:
					_err(rel, "ability_ui.%s.%s" % [key, reason], "expected a string, got %s" % _describe(texts[reason]))
	var icons: Variant = ui.get("icons")
	if icons is Dictionary:
		for id: String in icons:
			var path := "ability_ui.icons." + id
			if not (icons[id] is Dictionary):
				_err(rel, path, "expected an object {shape}, got %s" % _describe(icons[id]))
				continue
			_check_obj(icons[id], {"shape": "enum:" + "|".join(_ICON_SHAPES)}, rel, path)


## Extra models check: every `models.<tank id>` entry has a `res://` scene path and a three-number `offset_m`; optional `camo` (bool: draw the camouflage material twin).
## (That the tank id exists is checked in [method _check_view_references].)
func _check_models(d: Dictionary, rel: String) -> void:
	_check_model_table(d, "models", rel)
	_check_model_table(d, "units", rel)   # wave vehicles (match mode): the same {scene, offset_m} entries
	var paint: Variant = d.get("super_paint")
	if paint is Dictionary:
		for mat_name: String in paint:
			var mat_path: Variant = (paint as Dictionary)[mat_name]
			if not (mat_path is String) or not (mat_path as String).begins_with("res://"):
				_err(rel, "super_paint." + mat_name, "must be a res:// material path, got %s" % _describe(mat_path))


func _check_model_table(d: Dictionary, key: String, rel: String) -> void:
	var models: Variant = d.get(key)
	if not (models is Dictionary):
		return
	for id: String in models:
		var entry: Variant = models[id]
		var path := key + "." + id
		if not (entry is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(entry))
			continue
		_check_obj(entry, {"scene": "str", "offset_m": "vec3", "team_plate_position_m?": "vec3", "team_plate_size_m?": "vec2", "camo?": "bool"},
				rel, path)
		var plate_size: Variant = (entry as Dictionary).get("team_plate_size_m")
		if _is_vec2(plate_size) and (float(plate_size[0]) <= 0.0 or float(plate_size[1]) <= 0.0):
			_err(rel, path + ".team_plate_size_m", "both sides must be above 0, got %s" % _describe(plate_size))
		var per_config: Variant = (entry as Dictionary).get("configurations")
		if per_config != null and not (per_config is Dictionary):
			_err(rel, path + ".configurations", "expected an object (configuration id -> plate), got %s" % _describe(per_config))
		elif per_config is Dictionary:
			for config_id: String in per_config:
				var cpath := "%s.configurations.%s" % [path, config_id]
				var plate: Variant = per_config[config_id]
				if not (plate is Dictionary):
					_err(rel, cpath, "expected an object, got %s" % _describe(plate))
					continue
				_check_obj(plate, {"team_plate_position_m?": "vec3", "team_plate_size_m?": "vec2"}, rel, cpath)
				var csize: Variant = (plate as Dictionary).get("team_plate_size_m")
				if _is_vec2(csize) and (float(csize[0]) <= 0.0 or float(csize[1]) <= 0.0):
					_err(rel, cpath + ".team_plate_size_m", "both sides must be above 0, got %s" % _describe(csize))
		var scene: Variant = (entry as Dictionary).get("scene")
		if scene is String and not (scene as String).begins_with("res://"):
			_err(rel, path + ".scene", "must be a res:// path, got '%s'" % scene)


## Extra world light check: the shadow split positions rise (`shadow_split_1` < `_2` < `_3`).
func _check_world_light(d: Dictionary, rel: String) -> void:
	var light: Variant = d.get("light")
	if not (light is Dictionary):
		return
	var prev := 0.0
	for i in 3:
		var v: Variant = (light as Dictionary).get("shadow_split_%d" % (i + 1))
		if not _is_num(v):
			return   # the schema check already reported it
		if float(v) <= prev:
			_err(rel, "light.shadow_split_%d" % (i + 1), "must be above the previous split (%s)" % str(prev))
			return
		prev = float(v)


## Extra camera check: the zoom rectangles are positive and ordered close <= default <= far on both sides, and the far one
## is at least twice `rules/sim.json vision.default_m` across in both dimensions (the whole sight circle fits, ADR 0016;
## a tank with its own larger `vision_m` is not checked here).
func _check_camera(d: Dictionary, rel: String) -> void:
	var follow: Variant = d.get("follow")
	if not (follow is Dictionary) or not (follow.get("zoom_rects_m") is Dictionary):
		return
	var rects: Dictionary = follow["zoom_rects_m"]
	var names: Array[String] = ["close", "default", "far"]
	var sizes: Array[Vector2] = []
	for n in names:
		var v: Variant = rects.get(n)
		if not (v is Array) or (v as Array).size() != 2 or not _is_num(v[0]) or not _is_num(v[1]):
			return   # the schema check already reported it
		if float(v[0]) <= 0.0 or float(v[1]) <= 0.0:
			_err(rel, "follow.zoom_rects_m." + n, "both sides must be > 0")
			return
		sizes.append(Vector2(float(v[0]), float(v[1])))
	for i in 2:
		if sizes[i].x > sizes[i + 1].x or sizes[i].y > sizes[i + 1].y:
			_err(rel, "follow.zoom_rects_m", "%s must not be larger than %s (close <= default <= far)" % [names[i], names[i + 1]])
	var dfs: Variant = (follow as Dictionary).get("default_from_sight")
	if dfs is Dictionary:
		if _is_num(dfs.get("far_mult")) and float(dfs["far_mult"]) < 1.0:
			_err(rel, "follow.default_from_sight.far_mult", "must be at least 1 (far is not smaller than the default rectangle)")
		if _is_num(dfs.get("close_max_frac")) and float(dfs["close_max_frac"]) > 1.0:
			_err(rel, "follow.default_from_sight.close_max_frac", "must be at most 1 (close is not larger than the default rectangle)")
	var vision: Variant = (_rules.get("sim", {}) as Dictionary).get("vision")
	if vision is Dictionary and _is_num(vision.get("default_m")):
		var need := 2.0 * float(vision["default_m"])
		if sizes[2].x < need or sizes[2].y < need:
			_err(rel, "follow.zoom_rects_m.far", "must be at least 2 x rules/sim.json vision.default_m = %s m in both dimensions, got %s x %s" % [str(need), str(sizes[2].x), str(sizes[2].y)])


## Reads and parses one JSON file; returns the top-level object, or an empty dictionary after recording an error.
func _read_file(root: String, rel: String) -> Dictionary:
	_file_count += 1
	var full := "%s/%s" % [root, rel]
	var f := FileAccess.open(full, FileAccess.READ)
	if f == null:
		_errors.append("%s: cannot open (error %d)" % [rel, FileAccess.get_open_error()])
		return {}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		_errors.append("%s: line %d: JSON parse error: %s" % [rel, json.get_error_line(), json.get_error_message()])
		return {}
	var data: Variant = json.data
	if not (data is Dictionary):
		_errors.append("%s: top level must be an object, got %s" % [rel, type_string(typeof(data))])
		return {}
	var d: Dictionary = data
	if d.is_empty():
		_errors.append("%s: empty object" % rel)
	return d


func _check_header(d: Dictionary, rel: String, expected_id: String) -> void:
	_check_obj(d, _COMMON_SCHEMA, rel, "")
	if d.get("id") is String and d["id"] != expected_id:
		_err(rel, "id", "'%s' does not match the file name '%s'" % [d["id"], expected_id])


## Cross-key checks of `ai/difficulty.json`: the angle step needs a usable range, tolerances ordered.
func _check_ai_difficulty(d: Dictionary, rel: String) -> void:
	var brain: Variant = d.get("brain")
	if brain is Dictionary:
		var b: Dictionary = brain
		if _is_num(b.get("fire_tol_min_deg")) and _is_num(b.get("fire_tol_max_deg")) \
				and float(b["fire_tol_min_deg"]) > float(b["fire_tol_max_deg"]):
			_err(rel, "brain.fire_tol_min_deg", "must not be above brain.fire_tol_max_deg")
		if _is_num(b.get("unblock_step_m")) and _is_num(b.get("unblock_max_m")) and float(b["unblock_max_m"]) < float(b["unblock_step_m"]):
			_err(rel, "brain.unblock_max_m", "must not be below brain.unblock_step_m")
		if _is_num(b.get("cover_seek_m")) and _is_num(b.get("cover_search_m")) \
				and float(b["cover_seek_m"]) > float(b["cover_search_m"]):
			_err(rel, "brain.cover_seek_m", "must not be above brain.cover_search_m (the retreat looks at least as far)")
		if _is_num(b.get("align_full_deg")) and _is_num(b.get("align_zero_deg")) \
				and (float(b["align_full_deg"]) >= float(b["align_zero_deg"]) or float(b["align_zero_deg"]) >= 90.0):
			_err(rel, "brain.align_full_deg", "must be below brain.align_zero_deg, which must be below 90")
	if brain is Dictionary:
		var hb: Dictionary = brain
		var cls: Variant = hb.get("arc_classes")
		if cls is Dictionary and _is_num(hb.get("arc_gun_speed_mps")):
			var top := 0.0
			for cid: String in cls:
				if cls[cid] is Dictionary and _is_num((cls[cid] as Dictionary).get("max_speed_mps")):
					top = maxf(top, float((cls[cid] as Dictionary)["max_speed_mps"]))
			if not (cls as Dictionary).is_empty() and top < float(hb["arc_gun_speed_mps"]):
				_err(rel, "brain.arc_classes", "the largest max_speed_mps (%s) must reach brain.arc_gun_speed_mps (%s): a gun that lobs needs a class" % [top, hb["arc_gun_speed_mps"]])
	if brain is Dictionary and (brain as Dictionary).get("arc_classes") is Dictionary:
		var classes: Dictionary = (brain as Dictionary)["arc_classes"]
		if classes.is_empty():
			_err(rel, "brain.arc_classes", "needs at least one class")
		for cid: String in classes:
			var cpath := "brain.arc_classes." + cid
			var cv: Variant = classes[cid]
			if not (cv is Dictionary):
				_err(rel, cpath, "expected an object, got %s" % _describe(cv))
				continue
			_check_obj(cv, _AI_ARC_CLASS, rel, cpath)
			var c: Dictionary = cv
			if _is_num(c.get("range_lo_m")) and _is_num(c.get("stand_m")) and _is_num(c.get("range_hi_m")) \
					and not (float(c["range_lo_m"]) <= float(c["stand_m"]) and float(c["stand_m"]) <= float(c["range_hi_m"])):
				_err(rel, cpath + ".stand_m", "must lie between range_lo_m and range_hi_m")
	var levels: Variant = d.get("levels")
	if levels is Dictionary:
		for level: String in levels:
			var lv: Variant = levels[level]
			if lv is Dictionary and _is_num(lv.get("max_angle_deg")) and float(lv["max_angle_deg"]) >= 80.0:
				_err(rel, "levels.%s.max_angle_deg" % level, "must be below 80")


func _check_references() -> void:
	for id: String in _tanks:
		var gun_id: Variant = _tanks[id].get("gun")
		if gun_id is String and not _guns.has(gun_id):
			_err(_tank_files[id], "gun", "unknown gun id '%s' (no guns/%s.json)" % [gun_id, gun_id])
	_check_configuration_references()
	_check_view_references()
	_check_ability_references()


## An obstacle's view-only `prop` (forces a world-kit variant) must be a prop of `world.json` `map.kit.props`.
func _check_kit_prop_overrides() -> void:
	var world: Variant = _view.get("world")
	var kit: Variant = (world.get("map") as Dictionary).get("kit") if world is Dictionary and world.get("map") is Dictionary else null
	if not (kit is Dictionary) or not ((kit as Dictionary).get("props") is Dictionary):
		return
	var known: Dictionary = (kit["props"] as Dictionary).duplicate()   # the kit props, the village kit contract ids and the manifest's props (not delivered yet = the view falls back)
	var contract: Variant = _view.get("village_kit_ids")
	if contract is Dictionary and (contract as Dictionary).get("props") is Array:
		for id: Variant in contract["props"]:
			known[id] = true
	var manifest: Variant = _view.get("village_kit")
	if manifest is Dictionary and (manifest as Dictionary).get("props") is Dictionary:
		for id: Variant in manifest["props"]:
			known[id] = true
	if manifest is Dictionary and (manifest as Dictionary).get("assets") is Array:   # the real manifest: an `assets` list
		for a: Variant in manifest["assets"]:
			if a is Dictionary and a.get("id") is String:
				known[a["id"]] = true
	for map_id: String in _maps:
		var dressing: Variant = _maps[map_id].get("dressing")
		if dressing is Array:
			for i in (dressing as Array).size():
				var dr: Variant = dressing[i]
				if dr is Dictionary and dr.get("prop") is String and not known.has(dr["prop"]):
					_err("maps/%s.json" % map_id, "dressing[%d].prop" % i, "unknown world-kit prop '%s' (world.json map.kit.props, view/village_kit_ids.json, view/village_kit.json props)" % dr["prop"])
		var obstacles: Variant = _maps[map_id].get("obstacles")
		if not (obstacles is Array):
			continue
		for i in (obstacles as Array).size():
			var o: Variant = obstacles[i]
			if o is Dictionary and o.get("prop") is String and not known.has(o["prop"]):
				_err("maps/%s.json" % map_id, "obstacles[%d].prop" % i, "unknown world-kit prop '%s' (world.json map.kit.props, view/village_kit_ids.json, view/village_kit.json props)" % o["prop"])


## `view/village_kit.json` (the village kit manifest, written with the glbs; `game/view/village_kit.gd` reads it): a JSON object, no `id` / `source` header needed. Either the legacy
## `props` (an object of prop id -> object) or the real **`assets`** list, checked lightly: every entry `{id (unique), glb?, part?, fit? stretch | scatter | tile, footprint_m? [w, d] > 0,
## height_m? > 0, blocks? high | low | none, segment_m? (null or > 0; a `tile` needs it), front_axis? +Z | -Z, breakable? (null | house | wall | fence | tree), broken? (null, an id, `{xn, xp}`
## ids or `{tile}` id), remnant_box? (null or `{xn?, xp?}` of `{center [x, z], size [w, d] > 0, height_m > 0}` inside the footprint to 5 cm), kit_props_entry? {fair, shadows, range_m >= 0}}`;
## a breakable house has `broken` `{xn, xp}` and a `remnant_box`, a breakable wall `broken` `{tile}`.
func _check_village_manifest(d: Dictionary, rel: String) -> void:
	var props: Variant = d.get("props")
	if props != null:
		if not (props is Dictionary):
			_err(rel, "props", "expected an object (prop id -> entry), got %s" % _describe(props))
		else:
			for id: String in props:
				if not (props[id] is Dictionary):
					_err(rel, "props." + id, "expected an object, got %s" % _describe(props[id]))
	var assets: Variant = d.get("assets")
	if assets == null:
		return
	if not (assets is Array):
		_err(rel, "assets", "expected a list of asset entries, got %s" % _describe(assets))
		return
	var seen: Dictionary = {}
	for i in (assets as Array).size():
		var p := "assets[%d]" % i
		var a: Variant = assets[i]
		if not (a is Dictionary):
			_err(rel, p, "expected an object, got %s" % _describe(a))
			continue
		_check_manifest_asset(a, rel, p, seen)


func _check_manifest_asset(a: Dictionary, rel: String, p: String, seen: Dictionary) -> void:
	_check_obj(a, {"id": "str", "glb?": "str", "part?": "str", "fit?": "enum:stretch|scatter|tile", "footprint_m?": "vec2", "height_m?": "pos",
			"blocks?": "enum:high|low|none", "front_axis?": "enum:+Z|-Z"}, rel, p)
	if a.get("id") is String:
		if seen.has(a["id"]):
			_err(rel, p + ".id", "duplicate asset id '%s'" % a["id"])
		seen[a["id"]] = true
	var fp: Variant = a.get("footprint_m")
	if _is_vec2(fp) and (float(fp[0]) <= 0.0 or float(fp[1]) <= 0.0):
		_err(rel, p + ".footprint_m", "both sides must be > 0")
	var seg: Variant = a.get("segment_m")
	if seg != null and not (_is_num(seg) and float(seg) > 0.0):
		_err(rel, p + ".segment_m", "null or a number > 0, got %s" % _describe(seg))
	if a.get("fit") == "tile" and seg == null:
		_err(rel, p + ".segment_m", "a tile asset needs its segment length")
	var kind: Variant = a.get("breakable")
	if kind != null and not (kind is String and ["house", "wall", "fence", "tree"].has(kind)):
		_err(rel, p + ".breakable", "null or one of house, wall, fence, tree, got %s" % _describe(kind))
	var broken: Variant = a.get("broken")
	if broken != null:
		if broken is Dictionary:
			var ok := ((broken as Dictionary).has("tile") and (broken as Dictionary).size() == 1) or ((broken as Dictionary).has("xn") and (broken as Dictionary).has("xp") and (broken as Dictionary).size() == 2)
			if not ok:
				_err(rel, p + ".broken", "an id, {xn, xp} or {tile}, got keys %s" % str((broken as Dictionary).keys()))
			for k: String in broken:
				if not (broken[k] is String):
					_err(rel, "%s.broken.%s" % [p, k], "expected an asset id (string), got %s" % _describe(broken[k]))
		elif not (broken is String):
			_err(rel, p + ".broken", "null, an id, {xn, xp} or {tile}, got %s" % _describe(broken))
	if kind == "house":
		if not (broken is Dictionary and (broken as Dictionary).has("xn")):
			_err(rel, p + ".broken", "a breakable house needs {xn, xp} broken glbs")
		if not (a.get("remnant_box") is Dictionary):
			_err(rel, p + ".remnant_box", "a breakable house needs a remnant_box {xn, xp}")
	elif kind == "wall" and not (broken is Dictionary and (broken as Dictionary).has("tile")):
		_err(rel, p + ".broken", "a breakable wall needs {tile}")
	var rb: Variant = a.get("remnant_box")
	if rb != null:
		if not (rb is Dictionary):
			_err(rel, p + ".remnant_box", "null or {xn?, xp?}, got %s" % _describe(rb))
		else:
			for side: String in rb:
				var rp := "%s.remnant_box.%s" % [p, side]
				if side != "xn" and side != "xp":
					_err(rel, rp, "only xn and xp")
					continue
				if not (rb[side] is Dictionary):
					_err(rel, rp, "expected {center, size, height_m}, got %s" % _describe(rb[side]))
					continue
				_check_obj(rb[side], {"center": "vec2", "size": "vec2", "height_m": "pos"}, rel, rp)
				var c: Variant = rb[side].get("center")
				var sz: Variant = rb[side].get("size")
				if _is_vec2(sz) and (float(sz[0]) <= 0.0 or float(sz[1]) <= 0.0):
					_err(rel, rp + ".size", "both sides must be > 0")
				elif _is_vec2(c) and _is_vec2(sz) and _is_vec2(fp) and float(fp[0]) > 0.0 and float(fp[1]) > 0.0:
					if absf(float(c[0])) + float(sz[0]) * 0.5 > float(fp[0]) * 0.5 + 0.05 or absf(float(c[1])) + float(sz[1]) * 0.5 > float(fp[1]) * 0.5 + 0.05:
						_err(rel, rp, "the remnant box lies outside the footprint %s" % str(fp))
	var kpe: Variant = a.get("kit_props_entry")
	if kpe != null:
		if kpe is Dictionary:
			_check_obj(kpe, {"fair": "bool", "shadows": "bool", "range_m": "nonneg"}, rel, p + ".kit_props_entry")
		else:
			_err(rel, p + ".kit_props_entry", "expected {fair, shadows, range_m}, got %s" % _describe(kpe))


## One entry of `view/duel.json` `maps`: `{id, label, default_start, camera_margin_m?}` with a known map and one of its starts.
func _check_duel_map_choice(e: Variant, path: String, listed: Dictionary) -> void:
	if not (e is Dictionary):
		_err("view/duel.json", path, "expected an object {id, label, default_start}, got %s" % _describe(e))
		return
	_check_obj(e, {"id": "str", "label": "str", "default_start": "str", "camera_margin_m?": "nonneg"}, "view/duel.json", path)
	var id: Variant = e.get("id")
	if id is String and not _maps.has(id):
		_err("view/duel.json", path + ".id", "unknown map id '%s'" % id)
	elif id is String:
		if listed.has(id):
			_err("view/duel.json", path + ".id", "duplicate map '%s'" % id)
		listed[id] = true
		var starts: Variant = _maps[id].get("starts")
		var start: Variant = e.get("default_start")
		if start is String and starts is Dictionary and not (starts as Dictionary).has(start):
			_err("view/duel.json", path + ".default_start", "map '%s' has no start '%s'" % [id, start])


## Cross references of `view/duel.json` (defaults exist) and `view/audio.json` (caliber map points at real cues).
func _check_view_references() -> void:
	_check_kit_prop_overrides()
	var duel: Variant = _view.get("duel")
	if duel is Dictionary:
		var map_id: Variant = duel.get("default_map")
		if map_id is String and not _maps.has(map_id):
			_err("view/duel.json", "default_map", "unknown map id '%s'" % map_id)
		for key in ["default_player_tank", "default_target_tank"]:
			var tank_id: Variant = duel.get(key)
			if tank_id is String and not _tanks.has(tank_id):
				_err("view/duel.json", key, "unknown tank id '%s'" % tank_id)
		var loadouts: Variant = duel.get("default_loadouts")
		if loadouts is Dictionary:
			for tank_id: String in loadouts:
				var path := "default_loadouts." + tank_id
				if not _tanks.has(tank_id):
					_err("view/duel.json", path, "unknown tank id '%s'" % tank_id)
				elif not (loadouts[tank_id] is Dictionary):
					_err("view/duel.json", path, "expected an object {configuration, gun}, got %s" % _describe(loadouts[tank_id]))
				else:
					for problem in _loadout_problems(tank_id, loadouts[tank_id]):
						_err("view/duel.json", path, problem)
		var start: Variant = duel.get("default_start")
		if start is String and map_id is String and _maps.has(map_id):
			var starts: Variant = _maps[map_id].get("starts")
			if starts is Dictionary and not (starts as Dictionary).has(start):
				_err("view/duel.json", "default_start", "map '%s' has no start '%s'" % [map_id, start])
		var wave_ids: Array[String] = MatchRules.wave_profile_ids(_rules["match"]) if _rules.has("match") else ([] as Array[String])
		var waves: Variant = duel.get("waves")
		if waves is Array and not wave_ids.is_empty():
			var seen_ids: Array[String] = []
			for i in (waves as Array).size():
				var w: Variant = waves[i]
				if not (w is Dictionary) or not ((w as Dictionary).get("id") is String) or not ((w as Dictionary).get("label") is String):
					_err("view/duel.json", "waves[%d]" % i, "expected an object {id, label}, got %s" % _describe(w))
				elif not wave_ids.has(w["id"]):
					_err("view/duel.json", "waves[%d].id" % i, "'%s' is not a waves profile of rules/match.json (%s)" % [w["id"], ", ".join(wave_ids)])
				else:
					seen_ids.append(w["id"])
			var dw: Variant = duel.get("default_waves")
			if dw is String and not seen_ids.has(dw):
				_err("view/duel.json", "default_waves", "'%s' is not one of the waves choices" % dw)
		elif not (waves is Array) and not wave_ids.is_empty():   # no Waves option listed: the default must still be a profile of the data
			var dw2: Variant = duel.get("default_waves")
			if dw2 is String and not wave_ids.has(dw2):
				_err("view/duel.json", "default_waves", "'%s' is not a waves profile of rules/match.json (%s)" % [dw2, ", ".join(wave_ids)])
		var choices: Variant = duel.get("maps")
		if choices is Array:
			var listed: Dictionary = {}
			for i in (choices as Array).size():
				_check_duel_map_choice(choices[i], "maps[%d]" % i, listed)
			if map_id is String and not (choices as Array).is_empty() and not listed.has(map_id):
				_err("view/duel.json", "maps", "the default map '%s' is not in the list" % map_id)
	var models: Variant = _view.get("models")
	if models is Dictionary and (models.get("models") is Dictionary):
		for id: String in models["models"]:
			if not _tanks.has(id):
				_err("view/models.json", "models." + id, "unknown tank id '%s'" % id)
				continue
			var per_config: Variant = (models["models"][id] as Dictionary).get("configurations") if models["models"][id] is Dictionary else null
			if per_config is Dictionary:
				for config_id: String in per_config:
					if TankConfigs.get_config(_tanks[id], config_id).is_empty():
						_err("view/models.json", "models.%s.configurations.%s" % [id, config_id], "tank '%s' has no configuration '%s'" % [id, config_id])
	if models is Dictionary and (models.get("units") is Dictionary):
		for id: String in models["units"]:
			if not has_unit(id):
				_err("view/models.json", "units." + id, "unknown unit id '%s'" % id)
	var audio: Variant = _view.get("audio")
	if audio is Dictionary:
		var cues: Variant = audio.get("cues")
		var own_hit: Variant = audio.get("own_hit")
		if own_hit is Dictionary and audio.get("cues") is Dictionary:
			for group: String in ["taken", "confirm"]:
				var by_result: Variant = (own_hit as Dictionary).get(group)
				if by_result is Dictionary:
					for result: Variant in by_result:
						if not (audio["cues"] as Dictionary).has(by_result[result]):
							_err("view/audio.json", "own_hit.%s.%s" % [group, result], "unknown cue %s (not in cues)" % str(by_result[result]))
		if audio.get("structure_step_cue") is String and cues is Dictionary and not (cues as Dictionary).has(audio["structure_step_cue"]):
			_err("view/audio.json", "structure_step_cue", "unknown cue %s (not in cues)" % str(audio["structure_step_cue"]))
		var by_caliber: Variant = audio.get("fire_by_caliber_mm")
		if by_caliber is Dictionary:
			if (by_caliber as Dictionary).is_empty():
				_err("view/audio.json", "fire_by_caliber_mm", "needs at least one caliber -> cue entry")
			for mm: Variant in by_caliber:
				var cue: Variant = by_caliber[mm]
				if not str(mm).is_valid_float():
					_err("view/audio.json", "fire_by_caliber_mm.%s" % mm, "key must be a caliber in mm")
				if not (cue is String) or not (cues is Dictionary) or not (cues as Dictionary).has(cue):
					_err("view/audio.json", "fire_by_caliber_mm.%s" % mm, "unknown cue %s (not in cues)" % str(cue))


## Problems of a loadout `{configuration?, gun?}` of tank [param tank_id] (a loaded tank): see
## [method TankConfigs.loadout_problems].
func _loadout_problems(tank_id: String, loadout: Dictionary) -> PackedStringArray:
	return TankConfigs.loadout_problems(_tanks[tank_id], loadout, PackedStringArray(_tanks.keys()), _guns)


# --- schema checks ---------------------------------------------------------------------------------------------

func _err(file: String, path: String, problem: String) -> void:
	if path == "":
		_errors.append("%s: %s" % [file, problem])
	else:
		_errors.append("%s: %s: %s" % [file, path, problem])


func _join(path: String, key: String) -> String:
	return key if path == "" else path + "." + key


func _check_obj(d: Dictionary, schema: Dictionary, file: String, path: String) -> void:
	for schema_key: String in schema:
		var optional := schema_key.ends_with("?")
		var key := schema_key.trim_suffix("?")
		var key_path := _join(path, key)
		if not d.has(key):
			if not optional:
				_err(file, key_path, "missing required key")
			continue
		var spec: Variant = schema[schema_key]
		var v: Variant = d[key]
		if spec is Dictionary:
			if v is Dictionary:
				_check_obj(v, spec, file, key_path)
			else:
				_err(file, key_path, "expected an object, got %s" % _describe(v))
		else:
			_check_value(v, str(spec), file, key_path)


func _check_value(v: Variant, spec: String, file: String, path: String) -> void:
	if spec.begins_with("enum:"):
		var options := spec.substr(5).split("|")
		if typeof(v) != TYPE_STRING:
			_err(file, path, "expected a string (%s), got %s" % [", ".join(options), _describe(v)])
		elif not options.has(v):
			_err(file, path, "'%s' is not one of %s" % [v, ", ".join(options)])
		return
	if spec.begins_with("enum_int:"):
		var options := spec.substr(9).split("|")
		if not _is_num(v) or not options.has(str(int(v))) or float(v) != floorf(float(v)):
			_err(file, path, "must be one of %s, got %s" % [", ".join(options), _describe(v)])
		return
	match spec:
		"str":
			if typeof(v) != TYPE_STRING or (v as String) == "":
				_err(file, path, "expected a non-empty string, got %s" % _describe(v))
		"bool":
			if typeof(v) != TYPE_BOOL:
				_err(file, path, "expected true or false, got %s" % _describe(v))
		"arr":
			if typeof(v) != TYPE_ARRAY:
				_err(file, path, "expected an array, got %s" % _describe(v))
		"obj":
			if typeof(v) != TYPE_DICTIONARY:
				_err(file, path, "expected an object, got %s" % _describe(v))
		"color":
			var ok := typeof(v) == TYPE_ARRAY and ((v as Array).size() == 3 or (v as Array).size() == 4)
			if ok:
				for c: Variant in v:
					if not _is_num(c) or float(c) < 0.0 or float(c) > 1.0:
						ok = false
			if not ok:
				_err(file, path, "expected a colour [r, g, b] or [r, g, b, a] with values 0..1, got %s" % _describe(v))
		"strs":
			if typeof(v) != TYPE_ARRAY:
				_err(file, path, "expected an array of strings, got %s" % _describe(v))
			else:
				for item: Variant in v:
					if typeof(item) != TYPE_STRING:
						_err(file, path, "expected an array of strings, found %s" % _describe(item))
						break
		"vec2":
			if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2 or not _is_num(v[0]) or not _is_num(v[1]):
				_err(file, path, "expected [x, z] (two numbers), got %s" % _describe(v))
		"vec3":
			if typeof(v) != TYPE_ARRAY or (v as Array).size() != 3 or not _is_num(v[0]) or not _is_num(v[1]) \
					or not _is_num(v[2]):
				_err(file, path, "expected [x, y, z] (three numbers), got %s" % _describe(v))
		"float", "pos", "nonneg", "frac", "int", "int+", "int0":
			_check_number(v, spec, file, path)
		_:
			_err(file, path, "internal: unknown schema type '%s'" % spec)


func _check_number(v: Variant, spec: String, file: String, path: String) -> void:
	if not _is_num(v):
		var what := "an integer" if spec.begins_with("int") else "a number"
		_err(file, path, "expected %s, got %s" % [what, _describe(v)])
		return
	var x := float(v)
	match spec:
		"int", "int+", "int0":
			if x != floorf(x):
				_err(file, path, "expected a whole number, got %s" % str(v))
			elif spec == "int+" and x < 1.0:
				_err(file, path, "must be >= 1, got %s" % str(v))
			elif spec == "int0" and x < 0.0:
				_err(file, path, "must be >= 0, got %s" % str(v))
		"pos":
			if x <= 0.0:
				_err(file, path, "must be > 0, got %s" % str(v))
		"nonneg":
			if x < 0.0:
				_err(file, path, "must be >= 0, got %s" % str(v))
		"frac":
			if x < 0.0 or x > 1.0:
				_err(file, path, "must be between 0 and 1, got %s" % str(v))


func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


func _describe(v: Variant) -> String:
	match typeof(v):
		TYPE_STRING:
			return "string '%s'" % v
		TYPE_FLOAT, TYPE_INT, TYPE_BOOL:
			return "%s %s" % [type_string(typeof(v)), str(v)]
		_:
			return type_string(typeof(v))


## `pen_mm_table_ref` (ADR 0045: the old pen-by-distance table, reference only): object, string keys that are numbers, strictly ascending, first key "0", numeric values > 0.
func _check_pen_table(table: Variant, file: String, path: String) -> void:
	if table == null:
		_err(file, path, "missing required key")
		return
	if not (table is Dictionary):
		_err(file, path, "expected an object (distance in m -> mm), got %s" % _describe(table))
		return
	var t: Dictionary = table
	if t.is_empty():
		_err(file, path, "must have at least the entry \"0\"")
		return
	var prev := -INF
	var first := true
	for key: Variant in t:
		var key_path := "%s[\"%s\"]" % [path, key]
		var k := str(key)
		if first and k != "0":
			_err(file, path, "first key must be \"0\", got \"%s\"" % k)
		first = false
		if not k.is_valid_float():
			_err(file, key_path, "key is not a number (distance in m)")
			continue
		var dist := k.to_float()
		if dist <= prev:
			_err(file, key_path, "keys must be strictly ascending (%s after %s)" % [k, str(prev)])
		prev = dist
		if not _is_num(t[key]):
			_err(file, key_path, "expected a number (mm), got %s" % _describe(t[key]))
		elif float(t[key]) <= 0.0:
			_err(file, key_path, "must be > 0, got %s" % str(t[key]))


func _check_tank_rules(d: Dictionary, rel: String, side_folder: String) -> void:
	if d.get("side") is String and d["side"] != side_folder:
		_err(rel, "side", "'%s' does not match the folder tanks/%s/" % [d["side"], side_folder])
	var nation: Variant = d.get("nation")
	if d.get("side") is String and nation is String:
		var nation_ok: bool = (nation == "germany") == (d["side"] == "germany")
		if SIDES.has(d["side"]) and not nation_ok:
			_err(rel, "nation", "'%s' does not fit side '%s'" % [nation, d["side"]])
	var armour: Variant = d.get("armour")
	if armour is Dictionary:
		for old: String in ["hull", "turret"]:
			if (armour as Dictionary).has(old):
				_err(rel, "armour." + old, "old per-part armour form: use one set `armour: {front, side, rear, roof_mm}` (ADR 0023); the real hull and turret plates go under historical.armour")
	var turret: Variant = d.get("turret")
	var casemate := false
	if turret is Dictionary:
		var flag: Variant = (turret as Dictionary).get("casemate", false)
		casemate = typeof(flag) == TYPE_BOOL and flag
		if casemate and not (turret as Dictionary).has("gun_arc_deg"):
			_err(rel, "turret.gun_arc_deg", "required when turret.casemate is true")
	var shape: Variant = d.get("shape")
	if shape is Dictionary and not casemate and not (shape as Dictionary).has("turret"):
		_err(rel, "shape.turret", "missing required key (only casemate tanks may omit it)")
	if shape is Dictionary and (shape as Dictionary).get("hull") is Dictionary:
		_check_hull_insets(shape["hull"], rel)


func _check_map(d: Dictionary, rel: String) -> void:
	var bounds: Variant = d.get("bounds")
	var has_bounds := false
	var b_lo := Vector2.ZERO
	var b_hi := Vector2.ZERO
	if bounds is Dictionary and _is_vec2(bounds.get("min")) and _is_vec2(bounds.get("max")):
		var lo: Array = bounds["min"]
		var hi: Array = bounds["max"]
		if float(lo[0]) >= float(hi[0]) or float(lo[1]) >= float(hi[1]):
			_err(rel, "bounds", "min must be below max in both x and z")
		else:
			has_bounds = true
			b_lo = Vector2(float(lo[0]), float(lo[1]))
			b_hi = Vector2(float(hi[0]), float(hi[1]))
	var obstacles: Variant = d.get("obstacles")
	if obstacles is Array:
		var seen := {}
		for i in (obstacles as Array).size():
			var path := "obstacles[%d]" % i
			var o: Variant = obstacles[i]
			if not (o is Dictionary):
				_err(rel, path, "expected an object, got %s" % _describe(o))
				continue
			_check_obstacle(o, rel, path, seen)
	_check_outlines(d.get("tree_groups"), "tree_groups", rel)
	_check_outlines(d.get("backdrop_forests"), "backdrop_forests", rel)
	var dressing: Variant = d.get("dressing")
	if dressing is Array:
		var seen_dressing := {}
		for i in (dressing as Array).size():
			var path := "dressing[%d]" % i
			var dr: Variant = dressing[i]
			if not (dr is Dictionary):
				_err(rel, path, "expected an object, got %s" % _describe(dr))
				continue
			_check_dressing(dr, rel, path, seen_dressing, has_bounds, b_lo, b_hi)
	var ground: Variant = d.get("ground")
	if ground is Array:
		var seen_ground := {}
		for i in (ground as Array).size():
			var path := "ground[%d]" % i
			var g: Variant = ground[i]
			if not (g is Dictionary):
				_err(rel, path, "expected an object, got %s" % _describe(g))
				continue
			_check_ground(g, rel, path, seen_ground)
	var lanes: Variant = d.get("lanes")
	if lanes is Array:
		var seen_lanes := {}
		for i in (lanes as Array).size():
			var path := "lanes[%d]" % i
			var l: Variant = lanes[i]
			if not (l is Dictionary):
				_err(rel, path, "expected an object, got %s" % _describe(l))
				continue
			_check_lane(l, rel, path, seen_lanes)
	var objectives: Variant = d.get("objectives")
	if objectives is Array:
		var seen_obj := {}
		var heal_points := {}
		for i in (objectives as Array).size():
			var path := "objectives[%d]" % i
			var ob: Variant = objectives[i]
			if not (ob is Dictionary):
				_err(rel, path, "expected an object, got %s" % _describe(ob))
				continue
			_check_objective(ob, rel, path, seen_obj, has_bounds, b_lo, b_hi)
			if ob.get("kind") == "repair" and ob.get("team") != null:   # a team-owned repair objective = that team's heal point (ADR 0055)
				var heal_key := "heal_point_%s" % str(int(ob["team"]))
				if heal_points.has(heal_key):
					_err(rel, path + ".team", "team %s already has a heal point (objectives[%d]): one team-owned repair objective per team" % [str(int(ob["team"])), int(heal_points[heal_key])])
				heal_points[heal_key] = i
		_check_gates(objectives as Array, rel)
	var starts: Variant = d.get("starts")
	if starts is Dictionary:
		if (starts as Dictionary).is_empty():
			_err(rel, "starts", "needs at least one scenario (e.g. \"headon\")")
		for scenario: String in starts:
			var path := "starts." + scenario
			var seats: Variant = starts[scenario]
			if not (seats is Array) or (seats as Array).is_empty():
				_err(rel, path, "expected a non-empty array of seats, got %s" % _describe(seats))
				continue
			for i in (seats as Array).size():
				var seat_path := "%s[%d]" % [path, i]
				var seat: Variant = seats[i]
				if not (seat is Dictionary):
					_err(rel, seat_path, "expected an object, got %s" % _describe(seat))
					continue
				_check_obj(seat, {"team": "int", "pos": "vec2", "heading_deg": "float"}, rel, seat_path)
				if _is_num(seat.get("team")) and not [0.0, 1.0].has(float(seat["team"])):
					_err(rel, seat_path + ".team", "must be 0 or 1, got %s" % str(seat["team"]))
				if has_bounds and _is_vec2(seat.get("pos")) and not _in_bounds(seat["pos"], b_lo, b_hi):
					_err(rel, seat_path + ".pos", "start position is outside the map bounds")


func _in_bounds(pos: Array, lo: Vector2, hi: Vector2) -> bool:
	var x := float(pos[0])
	var z := float(pos[1])
	return x >= lo.x and x <= hi.x and z >= lo.y and z <= hi.y


func _check_obstacle(o: Dictionary, rel: String, path: String, seen: Dictionary) -> void:
	_check_obj(o, {"id": "str", "kind": "enum:box|poly", "height_m?": "pos", "look?": "enum:" + _OBSTACLE_LOOKS,
			"terrain?": "enum:" + "|".join(_TERRAINS), "prop?": "str", "breakable?": "obj"}, rel, path)
	var terrain: Variant = o.get("terrain", "obstacle")
	match terrain:
		"water":
			for key in ["height", "height_m"]:
				if o.has(key):
					_err(rel, _join(path, key), "water has no height (it only blocks tank movement); remove the key")
		"cliff":
			if o.get("height") != "high":
				_err(rel, path + ".height", "a cliff must have height \"high\"")
			if not o.has("height_m"):
				_err(rel, path + ".height_m", "a cliff needs height_m (> 0)")
		_:
			_check_obj(o, {"height": "enum:low|high"}, rel, path)
	if o.get("id") is String:
		if seen.has(o["id"]):
			_err(rel, path + ".id", "duplicate obstacle id '%s'" % o["id"])
		seen[o["id"]] = true
		if (o["id"] as String).begins_with("wreck_"):
			_err(rel, path + ".id", "obstacle ids must not start with 'wreck_' (reserved for wrecks)")
	_check_shape(o, rel, path)
	if o.get("breakable") is Dictionary:
		_check_breakable(o, rel, path, seen)


## The `breakable` object of an obstacle (design/specs/destructible_scenery.md): `{"kind": "tree" | "wall" | "house" | "fence", "remnant": [...]}`. A tree is a `box`
## with look `tree`, a wall a `box` with look `wall`, a house a `box` with look `house` / `barn` (the remnant boxes are required and only there), a fence a `box` with
## look `fence`; tree, wall and house are `high` plain obstacles (a low one never stops a shell, so it could never be hit), a fence is a `low` one (it breaks on hull
## contact like a tree, shells never touch it) and the file has `rules/scenery.json`. Forests, ruins, rocks, cliffs, water and
## structures have no `breakable`. A remnant is `{center, size, heading_deg?, height_m}` like a box, lies inside the house's footprint (to 1 cm) and is not taller than the house
## (`height_m`, or the class default of `rules/sim.json` when the house has none); its id `<house id>_remnant_<i>` must be unused.
func _check_breakable(o: Dictionary, rel: String, path: String, seen: Dictionary) -> void:
	var bp := path + ".breakable"
	var b: Dictionary = o["breakable"]
	_check_obj(b, {"kind": "enum:" + "|".join(_SCENERY_KINDS), "remnant?": "arr", "crush?": "str", "canopy_m?": "pos", "prop?": "str", "scale?": "pos",
			"yaw_deg?": "float", "group?": "str", "hp_mult?": "pos"}, rel, bp)
	_check_known_keys(b, _BREAKABLE_KEYS, rel, bp)
	var kind: Variant = b.get("kind")
	if not (kind is String) or not _SCENERY_KINDS.has(kind):
		return
	if not _rules.has("scenery"):
		_err(rel, bp, "a breakable obstacle needs rules/scenery.json (hit points per kind)")
	_check_breakable_round3(o, b, kind, rel, bp)
	var looks: Dictionary = {"tree": ["tree"], "wall": ["wall"], "house": ["house", "barn"], "fence": ["fence"]}
	if o.get("kind") != "box":
		_err(rel, bp, "a breakable obstacle must be a box, got kind '%s'" % str(o.get("kind")))
	if not (looks[kind] as Array).has(str(o.get("look", ""))):
		_err(rel, bp, "a breakable %s needs look %s, got '%s'" % [kind, " or ".join(looks[kind]), str(o.get("look", ""))])
	if o.get("terrain", "obstacle") != "obstacle":
		_err(rel, bp, "only a plain obstacle (no terrain key) can be breakable, got terrain '%s'" % str(o.get("terrain")))
	if kind == "fence":
		if o.get("height") != "low":
			_err(rel, bp, "a breakable fence must have height \"low\" (it breaks on contact; a high one would be a wall)")
	elif o.get("height") != "high":
		_err(rel, bp, "a breakable obstacle must have height \"high\" (a low one never stops a shell)")
	if kind != "house":
		if b.has("remnant"):
			_err(rel, bp + ".remnant", "only a house has remnant boxes")
		return
	var remnants: Variant = b.get("remnant")
	if not (remnants is Array) or (remnants as Array).is_empty():
		_err(rel, bp + ".remnant", "a breakable house needs at least one remnant box {center, size, heading_deg?, height_m}")
		return
	if (remnants as Array).size() > _MAX_REMNANTS:
		_err(rel, bp + ".remnant", "at most %d remnant boxes, got %d" % [_MAX_REMNANTS, (remnants as Array).size()])
	var house_poly: ConvexPoly = null
	if o.get("kind") == "box" and _is_vec2(o.get("center")) and _is_vec2(o.get("size")) and float(o["size"][0]) > 0.0 and float(o["size"][1]) > 0.0:
		house_poly = MapDef._shape_from(o).poly
	var house_h := float(o["height_m"]) if _is_num(o.get("height_m")) else -1.0
	if house_h < 0.0 and _rules.has("sim") and _rules["sim"].get("ballistics") is Dictionary:
		var defaults: Variant = (_rules["sim"]["ballistics"] as Dictionary).get("obstacle_height_default_m")
		if defaults is Dictionary and _is_num((defaults as Dictionary).get("high")):
			house_h = float(defaults["high"])
	for i in (remnants as Array).size():
		var rp := "%s.remnant[%d]" % [bp, i]
		var r: Variant = remnants[i]
		if not (r is Dictionary):
			_err(rel, rp, "expected an object {center, size, heading_deg?, height_m}, got %s" % _describe(r))
			continue
		_check_obj(r, {"center": "vec2", "size": "vec2", "heading_deg?": "float", "height_m": "pos"}, rel, rp)
		var rid := "%s_remnant_%d" % [str(o.get("id")), i]
		if seen.has(rid):
			_err(rel, rp, "the remnant id '%s' is already an obstacle id" % rid)
		seen[rid] = true
		if not (_is_vec2(r.get("center")) and _is_vec2(r.get("size"))) or float(r["size"][0]) <= 0.0 or float(r["size"][1]) <= 0.0:
			continue
		if _is_num(r.get("height_m")) and house_h > 0.0 and float(r["height_m"]) > house_h:
			_err(rel, rp + ".height_m", "a remnant is not taller than its house (%s m), got %s" % [str(house_h), str(r["height_m"])])
		if house_poly != null:
			for corner in MapDef._shape_from({"id": rid, "kind": "box", "center": r["center"], "size": r["size"],
					"heading_deg": r.get("heading_deg", 0.0)}).poly.points:
				if not _inside_convex(house_poly, corner, 0.01):
					_err(rel, rp, "the remnant box lies outside the house footprint (corner [%.2f, %.2f])" % [corner.x, corner.y])
					break


## The round-3 keys of a `breakable` (ADR 0070): `crush` (a class of `rules/scenery.json crush.classes` whose id fits the kind: tree -> `tree_*`, wall -> `wall_*`, fence ->
## `fence`; never on a house), the tree-only `canopy_m` (side of the sight / shell square, at least the trunk box), `prop`, `scale`, `yaw_deg` and `group`, and `hp_mult`
## (any kind: scales the hit points of the kind's rules).
func _check_breakable_round3(o: Dictionary, b: Dictionary, kind: String, rel: String, bp: String) -> void:
	for key in ["canopy_m", "prop", "scale", "yaw_deg", "group"]:
		if b.has(key) and kind != "tree":
			_err(rel, "%s.%s" % [bp, key], "only a tree has %s" % key)
	if _is_num(b.get("canopy_m")) and _is_vec2(o.get("size")):
		var trunk := maxf(float(o["size"][0]), float(o["size"][1]))
		if float(b["canopy_m"]) < trunk:
			_err(rel, bp + ".canopy_m", "the canopy square (%s m) must not be smaller than the trunk box (%s m)" % [str(b["canopy_m"]), str(trunk)])
	if not b.has("crush"):
		return
	if not _CRUSH_CLASS_PREFIX.has(kind):
		_err(rel, bp + ".crush", "a %s has no crush class (houses and barns are solid to rams)" % kind)
		return
	if not (b["crush"] is String):
		return
	var crush: String = b["crush"]
	var prefix: String = _CRUSH_CLASS_PREFIX[kind]
	if not (crush == prefix or crush.begins_with(prefix)):
		_err(rel, bp + ".crush", "a %s uses a class named %s, got '%s'" % [kind, prefix + ("" if prefix == "fence" else "*"), crush])
	var rules: Variant = _rules.get("scenery")
	if rules is Dictionary and (rules as Dictionary).get("crush") is Dictionary:
		var classes: Variant = ((rules as Dictionary)["crush"] as Dictionary).get("classes")
		if classes is Dictionary and not (classes as Dictionary).has(crush):
			_err(rel, bp + ".crush", "unknown crush class '%s' (rules/scenery.json crush.classes: %s)" % [crush, ", ".join((classes as Dictionary).keys())])
	elif rules is Dictionary:
		_err(rel, bp + ".crush", "needs the `crush` block of rules/scenery.json")


## `tree_groups` / `backdrop_forests` of a map (ADR 0070): `[{id (unique among the list), points: [[x, z], ...] (3 or more)}]`. Outlines only: `tree_groups` is the bots' steering
## hint for a forest block, `backdrop_forests` the view's forest beyond the bounds; the sim reads neither as a collider, sight or shell blocker.
func _check_outlines(list: Variant, key: String, rel: String) -> void:
	if not (list is Array):
		return
	var seen: Dictionary = {}
	for i in (list as Array).size():
		var path := "%s[%d]" % [key, i]
		var e: Variant = list[i]
		if not (e is Dictionary):
			_err(rel, path, "expected an object {id, points}, got %s" % _describe(e))
			continue
		_check_obj(e, {"id": "str", "points": "arr"}, rel, path)
		_check_known_keys(e, ["id", "points"], rel, path)
		if e.get("id") is String:
			if seen.has(e["id"]):
				_err(rel, path + ".id", "duplicate id '%s'" % e["id"])
			seen[e["id"]] = true
		if e.get("points") is Array:
			var pts: Array = e["points"]
			if pts.size() < 3:
				_err(rel, path + ".points", "needs at least 3 points, got %d" % pts.size())
			for k in pts.size():
				if not _is_vec2(pts[k]):
					_err(rel, "%s.points[%d]" % [path, k], "expected [x, z] (two numbers), got %s" % _describe(pts[k]))
					break


## True when [param p] lies inside the convex polygon [param poly] or within [param tol] metres outside it (every edge's outward normal).
static func _inside_convex(poly: ConvexPoly, p: Vector2, tol: float) -> bool:
	for i in poly.points.size():
		if poly.normals[i].dot(p - poly.points[i]) > tol:
			return false
	return true


## One `dressing` entry (view-only decorative prop, never collides, never read by the sim): `{id (unique among the dressing), prop (a kit prop id, checked against the kit
## in [method _check_kit_prop_overrides]), center [x, z] inside the map bounds, heading_deg?, size? [w, d] (> 0)}`.
func _check_dressing(g: Dictionary, rel: String, path: String, seen: Dictionary, has_bounds: bool, lo: Vector2, hi: Vector2) -> void:
	_check_obj(g, {"id": "str", "prop": "str", "center": "vec2", "heading_deg?": "float", "size?": "vec2"}, rel, path)
	if g.get("id") is String:
		if seen.has(g["id"]):
			_err(rel, path + ".id", "duplicate dressing id '%s'" % g["id"])
		seen[g["id"]] = true
	if has_bounds and _is_vec2(g.get("center")) and not _in_bounds(g["center"], lo, hi):
		_err(rel, path + ".center", "dressing lies outside the map bounds")
	var size: Variant = g.get("size")
	if _is_vec2(size) and (float(size[0]) <= 0.0 or float(size[1]) <= 0.0):
		_err(rel, path + ".size", "width and depth must be > 0")


## View-only ground area: an id, a `look` and a convex shape (no height, never collides).
func _check_ground(g: Dictionary, rel: String, path: String, seen: Dictionary) -> void:
	_check_obj(g, {"id": "str", "kind": "enum:box|poly", "look": "enum:" + _GROUND_LOOKS}, rel, path)
	if g.get("id") is String:
		if seen.has(g["id"]):
			_err(rel, path + ".id", "duplicate ground id '%s'" % g["id"])
		seen[g["id"]] = true
	_check_shape(g, rel, path)


## The shape keys of a box / poly entry (obstacles and ground).
func _check_shape(o: Dictionary, rel: String, path: String) -> void:
	match o.get("kind"):
		"box":
			_check_obj(o, {"center": "vec2", "size": "vec2", "heading_deg?": "float"}, rel, path)
			var size: Variant = o.get("size")
			if _is_vec2(size) and (float(size[0]) <= 0.0 or float(size[1]) <= 0.0):
				_err(rel, path + ".size", "width and depth must be > 0")
		"poly":
			var points: Variant = o.get("points")
			if not (points is Array) or (points as Array).size() < 3:
				_err(rel, path + ".points", "expected an array of at least 3 [x, z] points, got %s" % _describe(points))
				return
			var ok := true
			for i in (points as Array).size():
				if not _is_vec2(points[i]):
					_err(rel, "%s.points[%d]" % [path, i], "expected [x, z] (two numbers), got %s" % _describe(points[i]))
					ok = false
			if ok and not _is_convex(points):
				_err(rel, path + ".points", "polygon must be convex")


func _check_lane(l: Dictionary, rel: String, path: String, seen: Dictionary) -> void:
	_check_obj(l, {"id": "str", "name": "str", "width_m": "pos", "points": "arr"}, rel, path)
	if l.get("id") is String:
		if seen.has(l["id"]):
			_err(rel, path + ".id", "duplicate lane id '%s'" % l["id"])
		seen[l["id"]] = true
	var points: Variant = l.get("points")
	if points is Array:
		if (points as Array).size() < 2:
			_err(rel, path + ".points", "a lane needs at least 2 [x, z] points, got %d" % (points as Array).size())
		for i in (points as Array).size():
			if not _is_vec2(points[i]):
				_err(rel, "%s.points[%d]" % [path, i], "expected [x, z] (two numbers), got %s" % _describe(points[i]))


func _check_objective(ob: Dictionary, rel: String, path: String, seen: Dictionary, has_bounds: bool, lo: Vector2,
		hi: Vector2) -> void:
	_check_obj(ob, {"id": "str", "kind": "enum:" + _OBJECTIVE_KINDS, "pos": "vec2", "radius_m": "pos", "label": "str",
			"heal_frac_s?": "nonneg", "gates?": "strs"}, rel, path)
	if ob.get("id") is String:
		if seen.has(ob["id"]):
			_err(rel, path + ".id", "duplicate objective id '%s'" % ob["id"])
		seen[ob["id"]] = true
	if not ob.has("team"):
		_err(rel, path + ".team", "missing required key (0, 1 or null)")
	elif ob["team"] != null and not (_is_num(ob["team"]) and [0.0, 1.0].has(float(ob["team"]))):
		_err(rel, path + ".team", "must be 0, 1 or null, got %s" % _describe(ob["team"]))
	if ob.has("heal_frac_s") and ob.get("kind") != "repair":
		_err(rel, path + ".heal_frac_s", "only a repair objective heals (kind is '%s')" % str(ob.get("kind")))
	elif ob.has("heal_frac_s") and ob.get("team") != null:
		_err(rel, path + ".heal_frac_s", "a team-owned repair objective is a heal point (the fountain rule, ADR 0055): no heal_frac_s; only a neutral yard has one")
	if ob.has("gates"):
		if ob.get("kind") != "bunker":
			_err(rel, path + ".gates", "only a bunker objective can gate depots (kind is '%s')" % str(ob.get("kind")))
		elif ob.get("team") == null:
			_err(rel, path + ".gates", "a front pillbox (gates) belongs to a team: team must be 0 or 1")
		elif ob["gates"] is Array and (ob["gates"] as Array).is_empty():
			_err(rel, path + ".gates", "needs at least one depot id (or remove the key)")
	if has_bounds and _is_vec2(ob.get("pos")) and not _in_bounds(ob["pos"], lo, hi):
		_err(rel, path + ".pos", "objective is outside the map bounds")


## `gates` of the bunker objectives (the front pillboxes): every id is a `depot` objective of the same team as the bunker.
func _check_gates(objectives: Array, rel: String) -> void:
	var by_id: Dictionary = {}
	for ob: Variant in objectives:
		if ob is Dictionary and (ob as Dictionary).get("id") is String:
			by_id[ob["id"]] = ob
	for i in objectives.size():
		var ob: Variant = objectives[i]
		if not (ob is Dictionary) or not ((ob as Dictionary).get("gates") is Array) or (ob as Dictionary).get("kind") != "bunker" \
				or (ob as Dictionary).get("team") == null:
			continue
		var listed: Dictionary = {}
		for g: Variant in ob["gates"]:
			var path := "objectives[%d].gates" % i
			if g is String and listed.has(g):
				_err(rel, path, "depot '%s' is listed twice" % g)
				continue
			listed[g] = true
			if not (g is String) or not by_id.has(g):
				_err(rel, path, "unknown objective id %s" % _describe(g))
			elif (by_id[g] as Dictionary).get("kind") != "depot":
				_err(rel, path, "'%s' is a %s, not a depot" % [g, str((by_id[g] as Dictionary).get("kind"))])
			elif (by_id[g] as Dictionary).get("team") != ob["team"]:
				_err(rel, path, "depot '%s' belongs to team %s, the front pillbox to team %s: it only gates depots of its own team" % [
						g, str((by_id[g] as Dictionary).get("team")), str(ob["team"])])


func _is_vec2(v: Variant) -> bool:
	return v is Array and (v as Array).size() == 2 and _is_num(v[0]) and _is_num(v[1])


## True when all turns of the closed polygon go the same way (collinear points allowed).
func _is_convex(points: Array) -> bool:
	var sign_seen := 0
	var n := points.size()
	for i in n:
		var a: Array = points[i]
		var b: Array = points[(i + 1) % n]
		var c: Array = points[(i + 2) % n]
		var cross := (float(b[0]) - float(a[0])) * (float(c[1]) - float(b[1])) \
			- (float(b[1]) - float(a[1])) * (float(c[0]) - float(b[0]))
		var s := 1 if cross > 0.0 else (-1 if cross < 0.0 else 0)
		if s != 0:
			if sign_seen != 0 and s != sign_seen:
				return false
			sign_seen = s
	return true


# --- tier data checks: gun extras, tank upgrades, rosters ---------------------------------------------------

## Cross-key checks of a gun: at least one firable round (kind `ap` / `heat`, or `he` with its flat `pen_mm`, ADR 0045),
## `default_ammo` (absent = `ap`; required without an `ap` round) is the id of a round of kind ap / heat / he that can be
## fired, the elevation limits lie strictly inside (-90, 90)
## degrees (at 90 the horizontal speed is 0 and the flight never advances) and the effective `min_elevation_deg` (the gun's
## or the rules' default) is not above the effective `max_elevation_deg`.
func _check_gun_rules(d: Dictionary, rel: String) -> void:
	var ammo: Variant = d.get("ammo")
	if ammo is Dictionary:
		var a: Dictionary = ammo
		var firable := false
		for id: String in a:
			var kind := _round_kind(id, a[id])
			if _round_fires(kind, a[id]):
				firable = true
		if not firable:
			_err(rel, "ammo", "needs at least one of ap / heat / he (a round of that kind; an he needs pen_mm: he alone without penetration is not enough)")
		var default_ammo: Variant = d.get("default_ammo")
		if default_ammo is String:
			if not a.has(default_ammo):
				_err(rel, "default_ammo", "'%s' is not a round of this gun (ammo has: %s)" % [default_ammo, ", ".join(a.keys())])
			else:
				var kind := _round_kind(default_ammo, a[default_ammo])
				if not DEFAULT_AMMO_KINDS.has(kind):
					_err(rel, "default_ammo", "round '%s' has no kind (ap, heat or he) or is not an object" % default_ammo)
				elif not _round_fires(kind, a[default_ammo]):
					_err(rel, "default_ammo", "'%s' needs pen_mm to be fired (kind he)" % default_ammo)
		elif not d.has("default_ammo") and not a.has("ap"):
			_err(rel, "default_ammo", "required when the gun has no ap ammo")
	_check_deployed_block(d, rel)
	var mag: Variant = d.get("magazine")
	if mag is Dictionary:   # ADR 0033: a clip of at least 2 rounds, rounds closer together than the magazine reload
		var rounds: Variant = (mag as Dictionary).get("rounds")
		if _is_num(rounds) and float(rounds) < 2.0:
			_err(rel, "magazine.rounds", "must be at least 2 (a one-round clip is a plain gun), got %s" % str(rounds))
		var interval: Variant = (mag as Dictionary).get("interval_s")
		if _is_num(interval) and _is_num(d.get("reload_s")) and float(interval) > 0.0 and float(interval) >= float(d["reload_s"]):
			_err(rel, "magazine.interval_s", "must be below reload_s (the magazine reload), got %s >= %s" % [str(interval), str(d["reload_s"])])
	for key: String in ["min_elevation_deg", "max_elevation_deg"]:
		if _is_num(d.get(key)) and not _elevation_ok(float(d[key])):
			_err(rel, key, "must be strictly between -90 and 90 degrees")
	var bal: Variant = (_rules.get("sim", {}) as Dictionary).get("ballistics")
	var lo: Variant = d.get("min_elevation_deg")
	var hi: Variant = d.get("max_elevation_deg")
	if lo == null and bal is Dictionary:
		lo = bal.get("default_min_elevation_deg")
	if hi == null and bal is Dictionary:
		hi = bal.get("default_max_elevation_deg")
	if _is_num(lo) and _is_num(hi) and float(lo) > float(hi):
		if d.has("min_elevation_deg") and d.has("max_elevation_deg"):
			_err(rel, "min_elevation_deg", "must not be above max_elevation_deg")
		elif d.has("min_elevation_deg"):
			_err(rel, "min_elevation_deg", "is above the default maximum elevation (rules/sim.json ballistics.default_max_elevation_deg = %s)" % str(hi))
		else:
			_err(rel, "max_elevation_deg", "is below the default minimum elevation (rules/sim.json ballistics.default_min_elevation_deg = %s)" % str(lo))


## Cross-key checks of a gun's `deployed` block (ADR 0051), on top of the schema: the deployed `max_range_m` is not below the mobile one (it may
## exceed the sight: [method _check_gun_ranges_vs_sight] only reads the mobile range), `min_range_m` is below `max_range_m`, a `splash_radius_m` > 0 needs the gun's `default_ammo` to be `he`, the elevation limit lies
## strictly inside (-90, 90) and is not below the gun's own minimum, and the shell can do what the block asks with the gravity (`rules/sim.json
## ballistics.gravity_mps2` x `gravity_mult`) and speed given, on flat ground (the muzzle height is not known here): a low arc must reach
## `max_range_m` at an elevation within the limit; a **high arc** must reach it (`v^2 / g >= max_range_m`) and its steep angle at `min_range_m`
## (the steepest it is asked to fly) must be within `max_elevation_deg`. The presets scale the ranges and the arc gravity together, so
## what holds at `short` holds at every preset.
func _check_deployed_block(d: Dictionary, rel: String) -> void:
	var b: Variant = d.get("deployed")
	if not (b is Dictionary):
		return
	var blk: Dictionary = b
	var hi: Variant = blk.get("max_range_m")
	var lo: Variant = blk.get("min_range_m")
	if _is_num(hi) and _is_num(d.get("max_range_m")) and float(hi) < float(d["max_range_m"]):
		_err(rel, "deployed.max_range_m", "%s is below the mobile max_range_m (%s): deploying must not shorten the gun" % [str(hi), str(d["max_range_m"])])
	if _is_num(hi) and _is_num(lo) and float(lo) >= float(hi):
		_err(rel, "deployed.min_range_m", "must be below deployed.max_range_m (%s), got %s" % [str(hi), str(lo)])
	if _is_num(blk.get("splash_radius_m")) and float(blk["splash_radius_m"]) > 0.0 and d.get("default_ammo") != "he":
		_err(rel, "deployed.splash_radius_m", "a blast needs an HE shell: default_ammo must be he, got %s" % _describe(d.get("default_ammo")))
	var elev: Variant = blk.get("max_elevation_deg")
	if not _is_num(elev):
		return
	if not _elevation_ok(float(elev)):
		_err(rel, "deployed.max_elevation_deg", "must be strictly between -90 and 90 degrees")
		return
	if _is_num(d.get("min_elevation_deg")) and float(elev) < float(d["min_elevation_deg"]):
		_err(rel, "deployed.max_elevation_deg", "is below the gun's min_elevation_deg (%s)" % str(d["min_elevation_deg"]))
	var sim_bal: Variant = (_rules.get("sim", {}) as Dictionary).get("ballistics")
	if not (sim_bal is Dictionary) or not _is_num((sim_bal as Dictionary).get("gravity_mps2")) or not _is_num(hi) or not _is_num(lo):
		return
	var gm: Variant = blk.get("gravity_mult", d.get("gravity_mult", 1.0))
	var sp: Variant = blk.get("shell_speed_mps", d.get("shell_speed_mps"))
	if not _is_num(gm) or not _is_num(sp) or float(gm) <= 0.0 or float(sp) <= 0.0:
		return   # reported by the schema
	var g := float(sim_bal["gravity_mps2"]) * float(gm)
	var reach := float(sp) * float(sp) / g   # the farthest throw on flat ground (45 degrees)
	var el_max := float(elev)
	if blk.get("high_arc") == true:
		if float(hi) > reach:
			_err(rel, "deployed.max_range_m", "%s m is unreachable: the shell (%s m/s, gravity %s m/s^2) reaches %.1f m at most" % [str(hi), str(sp), str(g), reach])
			return
		var steep := 90.0 - rad_to_deg(asin(clampf(g * float(lo) / (float(sp) * float(sp)), 0.0, 1.0))) / 2.0   # the high root at the minimum range
		if steep > el_max + 1.0e-9:
			_err(rel, "deployed.max_elevation_deg", "%s is below the steep angle %.1f deg that the high arc needs at min_range_m (%s)" % [str(elev), steep, str(lo)])
	else:
		var best := reach * sin(deg_to_rad(2.0 * minf(el_max, 45.0)))
		if float(hi) > best:
			_err(rel, "deployed.max_range_m", "%s m is unreachable: at most %.1f m with this gravity, speed and max_elevation_deg" % [str(hi), best])


static func _elevation_ok(deg: float) -> bool:
	return deg > -90.0 and deg < 90.0


## `rules/armour.json` cross-checks: the face bonus angle is at most 90 degrees; `damage_curve` (ADR 0032) is a list of
## `[r, mult]` pairs, `r` strictly descending, the first `r` exactly 1.0, every `mult` in (0, 1] and not above the one before (the damage
## never rises as the penetration ratio falls), and `chip_mult` is below the last `mult` (a chip is worse than the worst partial); the optional
## `ricochet_chance_by_class` (ADR 0050) has keys from `ROLES` plus `td_casemate` and values in [0, 1].
func _check_armour_rules(d: Dictionary, rel: String) -> void:
	var by_class: Variant = d.get("ricochet_chance_by_class")
	if by_class is Dictionary:
		for key: Variant in (by_class as Dictionary):
			var path := "ricochet_chance_by_class." + str(key)
			if not (ROLES.has(str(key)) or str(key) == "td_casemate"):
				_err(rel, path, "unknown class (one of %s, td_casemate)" % ", ".join(ROLES))
			var v: Variant = (by_class as Dictionary)[key]
			if not _is_num(v) or float(v) < 0.0 or float(v) > 1.0:
				_err(rel, path, "expected a chance 0..1 (a fraction: 0.20 = 20 %%), got %s" % _describe(v))
	if _is_num(d.get("face_bonus_max_angle_deg")) and float(d["face_bonus_max_angle_deg"]) > 90.0:
		_err(rel, "face_bonus_max_angle_deg", "must be at most 90 degrees")
	var curve: Variant = d.get("damage_curve")
	if typeof(curve) != TYPE_ARRAY:
		return   # missing / wrong type: reported by the schema
	var pts: Array = curve
	if pts.is_empty():
		_err(rel, "damage_curve", "needs at least one [r, mult] point (the first is [1.0, 1.0])")
		return
	var prev_r := INF
	var prev_m := 1.0
	for i in pts.size():
		var path := "damage_curve[%d]" % i
		var pt: Variant = pts[i]
		if typeof(pt) != TYPE_ARRAY or (pt as Array).size() != 2 or not _is_num(pt[0]) or not _is_num(pt[1]):
			_err(rel, path, "expected [r, mult] (two numbers), got %s" % _describe(pt))
			return
		var r := float(pt[0])
		var m := float(pt[1])
		if i == 0 and r != 1.0:
			_err(rel, path, "the first point must have r exactly 1.0, got %s" % str(pt[0]))
		if r <= 0.0:
			_err(rel, path, "r must be > 0, got %s" % str(pt[0]))
		elif r >= prev_r:
			_err(rel, path, "r must be strictly descending (%s is not below %s)" % [str(pt[0]), str(prev_r)])
		if m <= 0.0 or m > 1.0:
			_err(rel, path, "mult must be in (0, 1], got %s" % str(pt[1]))
		elif m > prev_m:
			_err(rel, path, "mult must not rise as r falls (%s is above the %s before it)" % [str(pt[1]), str(prev_m)])
		prev_r = r
		prev_m = m
	if _is_num(d.get("chip_mult")) and float(d["chip_mult"]) >= prev_m:
		_err(rel, "chip_mult", "must be below the last damage_curve mult (%s): a chip is worse than the worst partial" % str(prev_m))


## Sloped hull ends of a tank file's `shape.hull`: each `from` height is below the hull height, and the two top insets
## together are shorter than the hull (the ends must not cross). Overrides by configurations and guns are only
## range-checked per key.
func _check_hull_insets(hull: Dictionary, rel: String) -> void:
	var height: Variant = hull.get("height_m")
	var length: Variant = hull.get("length_m")
	if _is_num(height):
		for key: String in ["front_inset_from_m", "rear_inset_from_m"]:
			if _is_num(hull.get(key)) and float(hull[key]) >= float(height):
				_err(rel, "shape.hull." + key, "must be below shape.hull.height_m (%s)" % str(height))
	if _is_num(length):
		var sum := 0.0
		for key: String in ["front_top_inset_m", "rear_top_inset_m"]:
			sum += float(hull[key]) if _is_num(hull.get(key)) else 0.0
		if sum >= float(length):
			_err(rel, "shape.hull", "front_top_inset_m + rear_top_inset_m (%s) must be below length_m (%s)" % [str(sum), str(length)])


## `rules/sim.json ballistics`: the default elevation limits lie strictly inside (-90, 90) and min < max.
func _check_sim_rules(d: Dictionary, rel: String) -> void:
	var bal: Variant = d.get("ballistics")
	if not (bal is Dictionary):
		return
	var lo: Variant = bal.get("default_min_elevation_deg")
	var hi: Variant = bal.get("default_max_elevation_deg")
	for pair: Array in [["default_min_elevation_deg", lo], ["default_max_elevation_deg", hi]]:
		if _is_num(pair[1]) and not _elevation_ok(float(pair[1])):
			_err(rel, "ballistics." + str(pair[0]), "must be strictly between -90 and 90 degrees")
	if _is_num(lo) and _is_num(hi) and float(lo) >= float(hi):
		_err(rel, "ballistics.default_min_elevation_deg", "must be below default_max_elevation_deg")


## `abilities` of a tank without `configurations`, and the retired `upgrades` block; the structure only, references to other files
## are checked by [method _check_configuration_references].
func _check_tank_upgrades(d: Dictionary, rel: String) -> void:
	_check_retired_kit_keys(d, rel)
	if d.has("upgrades"):
		_err(rel, "upgrades", "retired (%s)" % _RETIRED_GUN_LINES)
	_check_hull_steps(d, rel)
	_check_one_upgrade_slot(d, rel)
	if d.get("configurations") != null:
		_check_tank_configurations(d, rel)
		return
	var abilities: Variant = d.get("abilities")
	if abilities is Dictionary:
		for key: String in abilities:
			if not ABILITY_KEYS.has(key):
				_err(rel, "abilities." + key, "unknown ability slot (only %s)" % ", ".join(ABILITY_KEYS))
			else:
				_check_value(abilities[key], "str", rel, "abilities." + key)


## Kits and engines were removed by the progression overhaul (ADR 0050): `upgrades.kits` / `upgrades.engines` and a configuration's
## `exclude_kits` / `exclude_engines` are errors, not ignored keys.
func _check_retired_kit_keys(d: Dictionary, rel: String) -> void:
	var u: Variant = d.get("upgrades")
	if u is Dictionary:
		for key: String in ["kits", "engines"]:
			if (u as Dictionary).has(key):
				_err(rel, "upgrades." + key, "retired (%s)" % _RETIRED_KITS_ENGINES)
	var configs: Variant = d.get("configurations")
	if configs is Array:
		for i in (configs as Array).size():
			if configs[i] is Dictionary:
				for key: String in _RETIRED_CONFIG_KEYS:
					if (configs[i] as Dictionary).has(key):
						_err(rel, "configurations[%d].%s" % [i, key], "retired (%s)" % _RETIRED_KITS_ENGINES)


## The gun line of a built configuration [param c] (`c.guns`, paths `<path>[j]`): each entry `{gun, stock?, requires, xp?, fee?, slot?, tag?, ammo?}` (`price`
## is ignored; the stock entry must have 0 if it has one), `requires` = the gun of another entry of the line, or null / absent. Cost keys:
## [method _check_unlock_keys]; `ammo`: [method _check_entry_ammo_list]. Exactly one stock entry, no gun twice, no `requires` loop.
func _check_gun_line(c: Dictionary, rel: String, base: String) -> void:
	var list: Variant = c.get("guns")
	if not (list is Array):
		return   # reported by the schema check
	var schema: Dictionary = {"gun": "str", "price?": "int0", "stock?": "bool"}
	schema.merge(_GUN_LINE_EXTRA)
	var requires: Dictionary = {}   # id -> required id
	var paths: Dictionary = {}      # id -> element path
	var stock_count := 0
	var items: Array = list
	for i in items.size():
		var path := "%s[%d]" % [base, i]
		if not (items[i] is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(items[i]))
			continue
		var e: Dictionary = items[i]
		_check_obj(e, schema, rel, path)
		var is_stock: bool = e.get("stock") is bool and bool(e["stock"])
		_check_unlock_keys(e, rel, path, is_stock)
		_check_entry_ammo_list(e, rel, path)
		var id: Variant = e.get("gun")
		var has_id: bool = id is String and id != ""
		if has_id:
			if paths.has(id):
				_err(rel, path + ".gun", "duplicate gun '%s' in %s" % [id, base])
			else:
				paths[id] = path
		var req: Variant = e.get("requires")
		if req != null:
			if req is String and req != "":
				if has_id and not requires.has(id):
					requires[id] = req
			else:
				_err(rel, path + ".requires", "expected an id or null, got %s" % _describe(req))
		if is_stock:
			stock_count += 1
			if _is_num(e.get("price")) and float(e["price"]) != 0.0:
				_err(rel, path + ".price", "the stock entry must cost 0, got %s" % str(e["price"]))
			if req != null:
				_err(rel, path + ".requires", "the stock entry must have requires null")
	if stock_count != 1:
		_err(rel, base, "needs exactly one entry with stock true, found %d" % stock_count)
	for id: String in requires:
		if not paths.has(requires[id]):
			_err(rel, paths[id] + ".requires", "'%s' is not in %s" % [requires[id], base])
	_check_requires_cycles(requires, paths, rel)


## `requires` chains (id -> required id, only ids that exist in the list) must not loop; one error per loop.
func _check_requires_cycles(requires: Dictionary, paths: Dictionary, rel: String) -> void:
	var reported: Dictionary = {}
	for start: String in requires:
		var cur: String = start
		var steps := 0
		while requires.has(cur) and steps <= requires.size():
			cur = requires[cur]
			steps += 1
		if not requires.has(cur) or reported.has(cur):
			continue
		var chain: Array[String] = [cur]   # cur lies on a loop now: walk it once
		var next: String = requires[cur]
		while next != cur:
			chain.append(next)
			next = requires[next]
		for member in chain:
			reported[member] = true
		var first := 0   # start the report at the smallest id, whichever member the walk landed on
		for k in chain.size():
			if chain[k] < chain[first]:
				first = k
		var ring := PackedStringArray()
		for k in chain.size() + 1:
			ring.append(chain[(first + k) % chain.size()])
		_err(rel, paths[chain[first]] + ".requires", "requires loop: %s" % " -> ".join(ring))


## A tank file with `configurations` (ADR 0026, 0028): `abilities` and the gun line live in the configurations. Checks every configuration ([method _check_configuration]), exactly one
## built stock configuration, and that the top-level `role` / `gun` are the stock configuration's (every reader of a tank
## file keeps working). Gun ids that exist are checked by the reference pass.
func _check_tank_configurations(d: Dictionary, rel: String) -> void:
	if d.has("abilities"):
		_err(rel, "abilities", "moved into configurations[].abilities (ADR 0026)")
	var configs: Variant = d["configurations"]
	if not (configs is Array):
		return   # reported by the schema check
	var seen_ids: Dictionary = {}   # id -> path
	var stock_index := -1
	var stock_count := 0
	var items: Array = configs
	for i in items.size():
		var path := "configurations[%d]" % i
		if not (items[i] is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(items[i]))
			continue
		var c: Dictionary = items[i]
		var id: Variant = c.get("id")
		if id is String and id != "":
			if not _is_snake_id(id):
				_err(rel, path + ".id", "must be a lowercase snake case id, got '%s'" % id)
			if seen_ids.has(id):
				_err(rel, path + ".id", "duplicate configuration id '%s' (also %s)" % [id, seen_ids[id]])
			else:
				seen_ids[id] = path
		if TankConfigs.is_planned(c):
			_check_planned_config(c, rel, path)
			if c.get("stock") is bool and bool(c["stock"]):
				_err(rel, path + ".stock", "a planned configuration cannot be the stock one")
			continue
		_check_configuration(c, rel, path, d.has("hulls"))
		if c.get("stock") is bool and bool(c["stock"]):
			stock_count += 1
			stock_index = i
	if stock_count != 1:
		_err(rel, "configurations", "needs exactly one built configuration with stock true, found %d" % stock_count)
	if stock_count == 1:
		var stock: Dictionary = items[stock_index]
		var role: Variant = d.get("role")
		if role is String and stock.get("role") is String:
			var top: String = "light" if role == "scout" else str(role)
			if top != stock["role"]:
				_err(rel, "role", "'%s' must be the role of the stock configuration ('%s')" % [role, stock["role"]])
		var gun_id: Variant = d.get("gun")
		var stock_gun := TankConfigs.stock_gun_id(d, str(stock.get("id", "")))
		if gun_id is String and stock.get("guns") is Array and gun_id != stock_gun:
			_err(rel, "gun", "'%s' must be the stock gun of the stock configuration '%s' ('%s'): loadouts start from it" % [
				gun_id, stock.get("id"), stock_gun])


## One built configuration: types and value rules of [constant _CONFIG_SCHEMA], unknown keys, the stock entry costs 0,
## ability keys, labels, model, the gun line ([method _check_gun_line], paths `configurations[i].guns[j]`), the casemate
## arc.
func _check_configuration(c: Dictionary, rel: String, path: String, tree: bool = false) -> void:
	_check_obj(c, _CONFIG_SCHEMA, rel, path)
	_check_tree_config(c, rel, path, tree)
	for key: Variant in c:
		var k := str(key)
		if not _CONFIG_SCHEMA.has(k) and not _CONFIG_SCHEMA.has(k + "?") and k != "planned" and not _CONFIG_FREE_KEYS.has(k) \
				and not _RETIRED_CONFIG_KEYS.has(k):   # retired keys: _check_retired_kit_keys
			_err(rel, _join(path, k), "unknown configuration key")
	if c.get("planned") != null and not (c["planned"] is bool):
		_err(rel, path + ".planned", "expected true or false, got %s" % _describe(c["planned"]))
	if c.get("stock") is bool and bool(c["stock"]) and _is_num(c.get("price")) and float(c["price"]) != 0.0:
		_err(rel, path + ".price", "the stock configuration must cost 0, got %s" % str(c["price"]))
	_check_ability_keys(c.get("abilities"), rel, path + ".abilities")
	_check_labels(c.get("labels"), rel, path + ".labels")
	_check_model_block(c.get("model"), rel, path + ".model")
	_check_known_keys(c.get("shape"), ["hull", "turret", "muzzle"], rel, path + ".shape")
	for block: String in ["hull", "turret"]:
		_check_known_keys((c.get("shape") as Dictionary).get(block) if c.get("shape") is Dictionary else null,
			["length_m", "width_m", "height_m", "pivot_offset_m", "ring_height_m", "box_offset_m"] if block == "turret"
			else ["length_m", "width_m", "height_m"] + _HULL_INSET_KEYS, rel, "%s.shape.%s" % [path, block])
	_check_known_keys((c.get("shape") as Dictionary).get("muzzle") if c.get("shape") is Dictionary else null,
		["barrel_length_m", "height_m"], rel, path + ".shape.muzzle")
	_check_known_keys(c.get("armour"), ["front", "side", "rear", "roof_mm"], rel, path + ".armour")
	_check_known_keys(c.get("armour_add"), ["front", "side", "rear", "roof"], rel, path + ".armour_add")
	_check_known_keys(c.get("mobility"), ["speed_mult", "accel_mult", "turn_mult", "traverse_mult"], rel, path + ".mobility")
	if c.get("casemate") is bool and bool(c["casemate"]) and not c.has("gun_arc_deg"):
		_err(rel, path + ".gun_arc_deg", "required when casemate is true")
	_check_gun_line(c, rel, path + ".guns")


# --- tank upgrade trees (ADR 0053, progression_overhaul "Data schema"): hull steps, unlock costs, rounds ----------------

## Keys a hull step may have besides the checked ones (free text).
const _HULL_STEP_FREE_KEYS: Array[String] = ["note", "refs", "source", "estimated", "historical"]
const _HULL_MOBILITY_KEYS: Array[String] = ["speed_mult", "accel_mult", "turn_mult", "traverse_mult", "weight_t"]
## Extra keys of a gun-line entry (the cost keys are checked together by [method _check_unlock_keys]).
const _GUN_LINE_EXTRA: Dictionary = {"xp?": "int+", "fee?": "int0", "slot?": "enum:stock|upgrade|option", "tag?": _TAG_SPEC, "ammo?": "arr"}


## Kind of round [param id] with data [param r]: its `kind` when valid, else the one implied by the id (`ap` / `he` /
## `heat` = themselves, `apcr` = ap); "" when there is none (any other id needs a `kind`).
static func _round_kind(id: String, r: Variant) -> String:
	if not (r is Dictionary):
		return ""   # a round that is not an object is reported by _check_gun_ammo
	if r is Dictionary and (r as Dictionary).get("kind") is String and DEFAULT_AMMO_KINDS.has((r as Dictionary)["kind"]):
		return (r as Dictionary)["kind"]
	if r is Dictionary and (r as Dictionary).has("kind"):
		return ""   # an invalid kind is reported by the schema check
	return str(_ROUND_ID_KINDS.get(id, ""))


## True when a round of [param kind] with data [param r] can be fired: kind `ap` / `heat`, or `he` with `pen_mm`.
static func _round_fires(kind: String, r: Variant) -> bool:
	return kind == "ap" or kind == "heat" or (kind == "he" and r is Dictionary and (r as Dictionary).has("pen_mm"))


## `ammo` of a gun file: round id (snake case) -> round (types, [constant _ROUND_SCHEMA]). `pen_mm` is required unless the
## kind is `he`; `kind` is required for an id that is not ap / he / heat / apcr, and an id that is a kind name cannot have
## another kind; `splash_radius_m` only on kind `he`; a `pen_mm_table_ref` must be a well-formed table. Whether there is a
## firable round and `default_ammo`: [method _check_gun_rules].
func _check_gun_ammo(ammo: Variant, rel: String) -> void:
	if not (ammo is Dictionary):
		return   # missing / wrong type: reported by the schema
	for id: String in ammo:
		var path := "ammo." + id
		if not _is_snake_id(id):
			_err(rel, path, "round ids are lowercase snake case")
		if id == "smoke":
			_err(rel, path, "round id 'smoke' is reserved (the smoke shell ability's shell)")
			continue
		var r: Variant = ammo[id]
		if not (r is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(r))
			continue
		var round_d: Dictionary = r
		_check_obj(round_d, _ROUND_SCHEMA, rel, path)
		for key: String in round_d:
			if not _ROUND_SCHEMA.has(key) and not _ROUND_SCHEMA.has(key + "?"):
				_err(rel, "%s.%s" % [path, key], "unknown round key")
		var kind := _round_kind(id, round_d)
		if round_d.get("kind") is String and DEFAULT_AMMO_KINDS.has(round_d["kind"]):
			if DEFAULT_AMMO_KINDS.has(id) and round_d["kind"] != id:
				_err(rel, path + ".kind", "'%s' is a kind name: a round with this id cannot have kind '%s'" % [id, round_d["kind"]])
		elif not round_d.has("kind") and kind == "":
			_err(rel, path + ".kind", "required for a round id that is not ap / he / heat / apcr (one of %s)" % ", ".join(DEFAULT_AMMO_KINDS))
		if kind != "" and kind != "he" and not round_d.has("pen_mm"):
			_err(rel, path + ".pen_mm", "missing required key (only a round of kind he may lack it, and then cannot be fired)")
		if round_d.has("splash_radius_m") and kind != "he":
			_err(rel, path + ".splash_radius_m", "only a round of kind he splashes")
		if round_d.has("pen_mm_table_ref"):   # the old table, reference only
			_check_pen_table(round_d["pen_mm_table_ref"], rel, path + ".pen_mm_table_ref")


## `hulls` of a tank file (a "tree tank"): 2..3 steps; step 1 is the family itself, fitted on purchase (no `xp` / `fee`), steps 2+
## need both. A step: `id` (unique snake case), `name`, `tag`; optional `armour` (a full block), `hp`, `mobility`, `shape`, `model`,
## `model_parts` and free text keys; any other key is an error. Each step is absolute (it replaces the family's values).
func _check_hull_steps(d: Dictionary, rel: String) -> void:
	var hulls: Variant = d.get("hulls")
	if not (hulls is Array):
		return   # absent, or reported by the schema check
	var steps: Array = hulls
	if steps.size() < HULL_STEPS_MIN or steps.size() > HULL_STEPS_MAX:
		_err(rel, "hulls", "needs %d to %d steps (the first is the family itself), got %d" % [HULL_STEPS_MIN, HULL_STEPS_MAX, steps.size()])
	var seen: Dictionary = {}   # id -> path
	for i in steps.size():
		var path := "hulls[%d]" % i
		if not (steps[i] is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(steps[i]))
			continue
		var s: Dictionary = steps[i]
		var schema: Dictionary = {"id": "str", "name": "str", "tag": _TAG_SPEC, "armour?": _ARMOUR_BLOCK, "hp?": "int+",
			"mobility?": {"speed_mult?": "pos", "accel_mult?": "pos", "turn_mult?": "pos", "traverse_mult?": "pos", "weight_t?": "pos"},
			"shape?": _CONFIG_SCHEMA["shape?"], "model?": "obj", "model_parts?": "strs"}
		if i > 0:
			schema["xp"] = "int+"
			schema["fee"] = "int0"
		_check_obj(s, schema, rel, path)
		for key: String in s:
			if i == 0 and (key == "xp" or key == "fee"):
				_err(rel, "%s.%s" % [path, key], "the first hull step is fitted on purchase and costs nothing")
			elif i == 0 and (key == "armour" or key == "hp" or key == "mobility"):
				_err(rel, "%s.%s" % [path, key], "the first hull step is the family's own armour / hp / mobility (set them at the top level)")
			elif not schema.has(key) and not schema.has(key + "?") and not _HULL_STEP_FREE_KEYS.has(key):
				_err(rel, "%s.%s" % [path, key], "unknown hull step key")
		var id: Variant = s.get("id")
		if id is String and id != "":
			if not _is_snake_id(id):
				_err(rel, path + ".id", "must be a lowercase snake case id, got '%s'" % id)
			if seen.has(id):
				_err(rel, path + ".id", "duplicate hull step id '%s' (also %s)" % [id, seen[id]])
			else:
				seen[id] = path
		_check_known_keys(s.get("armour"), ["front", "side", "rear", "roof_mm"], rel, path + ".armour")
		_check_known_keys(s.get("mobility"), _HULL_MOBILITY_KEYS, rel, path + ".mobility")
		_check_known_keys(s.get("shape"), ["hull", "turret", "muzzle"], rel, path + ".shape")
		var shape: Variant = s.get("shape")
		if shape is Dictionary:
			_check_known_keys(shape.get("hull"), ["length_m", "width_m", "height_m"] + _HULL_INSET_KEYS, rel, path + ".shape.hull")
			_check_known_keys(shape.get("turret"), ["length_m", "width_m", "height_m", "pivot_offset_m", "ring_height_m", "box_offset_m"], rel, path + ".shape.turret")
			_check_known_keys(shape.get("muzzle"), ["barrel_length_m", "height_m"], rel, path + ".shape.muzzle")
		_check_model_block(s.get("model"), rel, path + ".model")


## A tank has at most one `slot: "upgrade"`, counted over its built configurations and the gun-line entries of all of them; the error
## names the first.
func _check_one_upgrade_slot(d: Dictionary, rel: String) -> void:
	var paths: Array[String] = []
	var configs: Variant = d.get("configurations")
	if configs is Array:
		for i in (configs as Array).size():
			var c: Variant = configs[i]
			if not (c is Dictionary) or TankConfigs.is_planned(c):
				continue
			var path := "configurations[%d]" % i
			if c.get("slot") == "upgrade":
				paths.append(path)
			paths.append_array(_upgrade_slot_paths(c.get("guns"), path + ".guns"))
	for k in range(1, paths.size()):
		_err(rel, paths[k] + ".slot", "a tank has at most one 'upgrade' slot (the first is %s.slot)" % paths[0])


func _upgrade_slot_paths(list: Variant, base: String) -> Array[String]:
	var out: Array[String] = []
	if list is Array:
		for j in (list as Array).size():
			var e: Variant = list[j]
			if e is Dictionary and e.get("slot") == "upgrade":
				out.append("%s[%d]" % [base, j])
	return out


## The cost keys of a gun-line entry or built configuration [param e] (types: the schemas): `xp` and `fee` come together; the
## stock one has neither (it is fitted on purchase) and its `slot`, if any, is `stock`; any other has a `slot` that is not `stock`
## and both costs (every tank, tree or not).
func _check_unlock_keys(e: Dictionary, rel: String, path: String, is_stock: bool) -> void:
	var has_xp := e.has("xp")
	var has_fee := e.has("fee")
	if has_xp and not has_fee:
		_err(rel, path + ".fee", "missing required key (xp and fee come together)")
	elif has_fee and not has_xp:
		_err(rel, path + ".xp", "missing required key (xp and fee come together)")
	var slot: Variant = e.get("slot")
	if is_stock:
		if has_xp or has_fee:
			_err(rel, "%s.%s" % [path, "xp" if has_xp else "fee"], "the stock entry is fitted on purchase and has no xp / fee")
		if slot is String and slot != "stock":
			_err(rel, path + ".slot", "the stock entry's slot is 'stock', got '%s'" % slot)
		return
	if slot is String and slot == "stock":
		_err(rel, path + ".slot", "'stock' is the slot of the stock entry only (upgrade or option here)")
	if not has_xp and not has_fee:
		_err(rel, path, "needs xp and fee (every non-stock entry is unlocked with both)")


## A configuration's cost keys ([method _check_unlock_keys]) and, in a tree tank, no `armour` / `hp` / `armour_add` / `mobility`
## of its own (the hull steps set them: two layers would fight over the plates).
func _check_tree_config(c: Dictionary, rel: String, path: String, tree: bool) -> void:
	_check_unlock_keys(c, rel, path, c.get("stock") is bool and bool(c["stock"]))
	if tree:
		for key: String in ["armour", "hp", "armour_add", "mobility"]:
			if c.has(key):
				_err(rel, "%s.%s" % [path, key], "not allowed in a tree tank (it has hulls): the hull steps set armour, hp and mobility")


## `ammo` of a gun-line entry: `[{id, xp, fee}]` (all three required, no other key), no round twice. That each id is a round
## of the gun file and not its default one needs the gun: [method _check_entry_ammo_refs].
func _check_entry_ammo_list(e: Dictionary, rel: String, path: String) -> void:
	var list: Variant = e.get("ammo")
	if not (list is Array):
		return   # absent, or reported by the schema check
	var seen: Dictionary = {}
	for j in (list as Array).size():
		var ap := "%s.ammo[%d]" % [path, j]
		var r: Variant = list[j]
		if not (r is Dictionary):
			_err(rel, ap, "expected an object {id, xp, fee}, got %s" % _describe(r))
			continue
		_check_obj(r, {"id": "str", "xp": "int+", "fee": "int0"}, rel, ap)
		_check_known_keys(r, ["id", "xp", "fee"], rel, ap)
		var id: Variant = r.get("id")
		if id is String and id != "":
			if seen.has(id):
				_err(rel, ap + ".id", "duplicate round '%s' in %s.ammo" % [id, path])
			seen[id] = true


## Reference pass of [method _check_entry_ammo_list]: every listed round is a round of the entry's gun and not the gun's default
## round (that one is loaded and free).
func _check_entry_ammo_refs(e: Variant, rel: String, path: String) -> void:
	if not (e is Dictionary) or not ((e as Dictionary).get("ammo") is Array):
		return
	var gun_id: Variant = (e as Dictionary).get("gun")
	if not (gun_id is String) or not _guns.has(gun_id):
		return   # an unknown gun is reported on its own
	var rounds: Variant = _guns[gun_id].get("ammo")
	if not (rounds is Dictionary):
		return
	var default_round := str(_guns[gun_id].get("default_ammo", "ap"))
	var list: Array = (e as Dictionary)["ammo"]
	for j in list.size():
		var id: Variant = list[j].get("id") if list[j] is Dictionary else null
		if not (id is String):
			continue
		if not (rounds as Dictionary).has(id):
			_err(rel, "%s.ammo[%d].id" % [path, j], "'%s' is not a round of gun '%s' (rounds: %s)" % [id, gun_id, ", ".join((rounds as Dictionary).keys())])
		elif id == default_round:
			_err(rel, "%s.ammo[%d].id" % [path, j], "'%s' is the default round of gun '%s' (loaded and free, not an unlock)" % [id, gun_id])
		elif not _round_fires(_round_kind(id, rounds[id]), rounds[id]):
			_err(rel, "%s.ammo[%d].id" % [path, j], "round '%s' of gun '%s' cannot be fired (kind ap / heat, or he with pen_mm)" % [id, gun_id])


## A planned configuration (tank file or roster family): `id`, `name`, `role` required; `abilities.E`, `labels`, `note`
## optional; nothing else is checked.
func _check_planned_config(c: Dictionary, rel: String, path: String) -> void:
	_check_obj(c, _PLANNED_CONFIG_SCHEMA, rel, path)
	_check_labels(c.get("labels"), rel, path + ".labels")
	var abilities: Variant = c.get("abilities")
	if abilities != null:
		if not (abilities is Dictionary):
			_err(rel, path + ".abilities", "expected an object, got %s" % _describe(abilities))
		else:
			_check_ability_keys(abilities, rel, path + ".abilities")


## `abilities` of a configuration: only the key `E` (non-empty string, the ability id is not looked up).
func _check_ability_keys(abilities: Variant, rel: String, path: String) -> void:
	if not (abilities is Dictionary):
		return
	for key: String in abilities:
		if not ABILITY_KEYS.has(key):
			_err(rel, path + "." + key, "unknown ability slot (only %s)" % ", ".join(ABILITY_KEYS))
		else:
			_check_value(abilities[key], "str", rel, path + "." + key)


## `labels`: every entry one of [constant CONFIG_LABELS] (the array type is the schema's).
func _check_labels(labels: Variant, rel: String, path: String) -> void:
	if not (labels is Array):
		return
	for j in (labels as Array).size():
		var label: Variant = labels[j]
		if label is String and not CONFIG_LABELS.has(label):
			_err(rel, "%s[%d]" % [path, j], "'%s' is not one of %s" % [label, ", ".join(CONFIG_LABELS)])


## `model` of a configuration: `{hull?: str|null, turret?: str|null}`, model variant names (null / absent = the
## base part). Absent [param model] is fine.
func _check_model_block(model: Variant, rel: String, path: String) -> void:
	if model == null:
		return
	if not (model is Dictionary):
		_err(rel, path, "expected an object {hull, turret}, got %s" % _describe(model))
		return
	for key: String in model:
		if key != "hull" and key != "turret":
			_err(rel, path + "." + key, "unknown model part (only hull, turret)")
		elif model[key] != null:
			_check_value(model[key], "str", rel, path + "." + key)


## Errors for keys of [param d] (when it is a dictionary) that are not in [param allowed].
func _check_known_keys(d: Variant, allowed: Array, rel: String, path: String) -> void:
	if not (d is Dictionary):
		return
	for key: String in d:
		if not allowed.has(key):
			_err(rel, path + "." + key, "unknown key (only %s)" % ", ".join(allowed))


static func _is_snake_id(id: String) -> bool:
	if id == "":
		return false
	for ch in id:
		if not (ch >= "a" and ch <= "z") and not (ch >= "0" and ch <= "9") and ch != "_":
			return false
	return true


## The gun ids named by the configurations of a tank exist.
func _check_configuration_references() -> void:
	for id: String in _tanks:
		var configs: Variant = _tanks[id].get("configurations")
		if not (configs is Array):
			continue
		for i in (configs as Array).size():
			var c: Variant = configs[i]
			if not (c is Dictionary) or TankConfigs.is_planned(c) or not (c.get("guns") is Array):
				continue
			for j in (c["guns"] as Array).size():
				var e: Variant = c["guns"][j]
				var ref: Variant = e.get("gun") if e is Dictionary else null
				if ref is String and not _guns.has(ref):
					_err(_tank_files[id], "configurations[%d].guns[%d].gun" % [i, j],
							"unknown gun id '%s' (no guns/%s.json)" % [ref, ref])
				_check_entry_ammo_refs(e, _tank_files[id], "configurations[%d].guns[%d]" % [i, j])


## A roster file (ADR 0026): `tiers` = `{tier, families: [...]}`, tiers 0..5 once each. A family is built
## (`{id}`: a tank of this side with this tier; its configurations come from the tank file) or planned (`{id, name,
## nation, planned: true, configurations: [...]}`); no family id twice; the nation fits the side (germany: germany,
## allies: usa or uk).
func _check_roster(d: Dictionary, rel: String, side: String) -> void:
	var tiers: Variant = d.get("tiers")
	if not (tiers is Array):
		return
	var seen_tiers: Dictionary = {}
	var seen_ids: Dictionary = {}   # id -> path of its first use
	var entries: Array = tiers
	for i in entries.size():
		var path := "tiers[%d]" % i
		if not (entries[i] is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(entries[i]))
			continue
		var t: Dictionary = entries[i]
		_check_obj(t, _ROSTER_TIER_SCHEMA, rel, path)
		var tier := -1
		if _is_num(t.get("tier")) and float(t["tier"]) == floorf(float(t["tier"])):
			tier = int(t["tier"])
			if tier < ROSTER_TIER_MIN or tier > ROSTER_TIER_MAX:
				_err(rel, path + ".tier", "must be %d..%d, got %d" % [ROSTER_TIER_MIN, ROSTER_TIER_MAX, tier])
				tier = -1
			elif seen_tiers.has(tier):
				_err(rel, path + ".tier", "duplicate tier %d (also %s)" % [tier, seen_tiers[tier]])
			else:
				seen_tiers[tier] = path
		var families: Variant = t.get("families")
		if families is Array:
			var list: Array = families
			for j in list.size():
				var f_path := "%s.families[%d]" % [path, j]
				if not (list[j] is Dictionary):
					_err(rel, f_path, "expected an object, got %s" % _describe(list[j]))
					continue
				_check_roster_family(list[j], f_path, tier, side, rel, seen_ids)
	for tier in range(ROSTER_TIER_MIN, ROSTER_TIER_MAX + 1):
		if not seen_tiers.has(tier):
			_err(rel, "tiers", "missing tier %d" % tier)


## One family of a roster tier: built (a tank id) or planned (inline, with its planned configurations).
func _check_roster_family(f: Dictionary, path: String, tier: int, side: String, rel: String,
		seen_ids: Dictionary) -> void:
	var planned: Variant = f.get("planned")
	if planned != null and not (planned is bool):
		_err(rel, path + ".planned", "expected true or false, got %s" % _describe(planned))
		return
	var id: Variant = f.get("id")
	if planned is bool and bool(planned):
		_check_obj(f, _ROSTER_PLANNED_FAMILY_SCHEMA, rel, path)
		if id is String and id != "":
			if _tanks.has(id):
				_err(rel, path + ".id", "'%s' is an existing tank: list it as a built family {id}, not planned" % id)
			_claim_roster_id(id, path + ".id", rel, seen_ids)
		_check_roster_nation(f.get("nation"), side, rel, path + ".nation")
		if f.get("configurations") is Array:
			var config_ids: Dictionary = {}
			var configs: Array = f["configurations"]
			for k in configs.size():
				var c_path := "%s.configurations[%d]" % [path, k]
				if not (configs[k] is Dictionary):
					_err(rel, c_path, "expected an object, got %s" % _describe(configs[k]))
					continue
				_check_planned_config(configs[k], rel, c_path)
				var cid: Variant = configs[k].get("id")
				if cid is String and cid != "":
					if config_ids.has(cid):
						_err(rel, c_path + ".id", "duplicate configuration id '%s' (also %s)" % [cid, config_ids[cid]])
					else:
						config_ids[cid] = c_path
		return
	_check_obj(f, _ROSTER_BUILT_FAMILY_SCHEMA, rel, path)
	if f.has("configurations"):
		_err(rel, path + ".configurations", "a built family takes its configurations from tanks/%s/%s.json, not from the roster" % [
			side, str(id)])
	if not (id is String) or id == "":
		return
	_claim_roster_id(id, path + ".id", rel, seen_ids)
	if not _tanks.has(id):
		_err(rel, path + ".id", "unknown tank id '%s' (no tanks/%s/%s.json; a family that is not built is planned: true)" % [id, side, id])
		return
	var tank_def: Dictionary = _tanks[id]
	if tank_def.get("side") != side:
		_err(rel, path + ".id", "tank '%s' is on side '%s', not '%s'" % [id, str(tank_def.get("side")), side])
	if tier >= 0 and _is_num(tank_def.get("tier")) and float(tank_def["tier"]) != float(tier):
		_err(rel, path + ".id", "tank '%s' has tier %d, listed under tier %d" % [id, int(tank_def["tier"]), tier])
	_check_roster_nation(tank_def.get("nation"), side, rel, path + ".id", "tank '%s' nation" % id)


## The nation of a roster family fits the side: [constant ROSTER_NATIONS] (ADR 0026: no USSR roster for now).
func _check_roster_nation(nation: Variant, side: String, rel: String, path: String, what: String = "nation") -> void:
	if not (nation is String) or not ROSTER_NATIONS.has(side):
		return
	if not (ROSTER_NATIONS[side] as Array).has(nation):
		_err(rel, path, "%s '%s' does not fit the %s roster (%s only, ADR 0026)" % [what, nation, side, ", ".join(ROSTER_NATIONS[side])])


func _claim_roster_id(id: String, path: String, rel: String, seen_ids: Dictionary) -> void:
	if seen_ids.has(id):
		_err(rel, path, "'%s' appears twice in this roster (also %s)" % [id, seen_ids[id]])
	else:
		seen_ids[id] = path


# --- helpers ---------------------------------------------------------------------------------------------------

## `*.json` file names in a directory, sorted; empty when the directory does not exist.
func _json_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			out.append(file)
	out.sort()
	return out


## Sub-directory names, sorted; empty when the directory does not exist.
func _sub_dirs(dir: String) -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(dir):
		return PackedStringArray()
	var out := DirAccess.get_directories_at(dir)
	out.sort()
	return out


func _sorted_keys(d: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in d:
		out.append(key)
	out.sort()
	return out


## Makes a parsed JSON value read-only, nested dictionaries and arrays included; returns it.
func _freeze(d: Dictionary) -> Dictionary:
	_freeze_value(d)
	return d


func _freeze_value(v: Variant) -> void:
	if v is Dictionary:
		for key: Variant in v:
			_freeze_value(v[key])
		(v as Dictionary).make_read_only()
	elif v is Array:
		for item: Variant in v:
			_freeze_value(item)
		(v as Array).make_read_only()


# --- abilities and crew (roadmap 2.4): kept together so the checks stay apart from the older schemas ---------------

const ABILITY_EFFECTS: Array[String] = ["buff", "smoke", "ambush", "aura", "prepared_shot", "smoke_shell", "deploy",
		"construction", "recovery_assist", "secondary_gun"]
## Params of the abilities the sim implements (the code knows these ids): required keys with their schema type.
## Optional keys: `offset_m` (smoke), `needs_stationary`, `needs_los`, `no_fire`, `on_front_hit`, `ammo`, `charges`. An ability entry may also carry
## `unlock_level` (the crew level that unlocks it, instead of its slot's: Deploy is level 1).
const _ABILITY_PARAMS: Dictionary = {
	"sprint": {"duration_s": "pos", "fwd_rev_speed_mult": "pos", "accel_mult": "pos", "no_fire?": "bool"},
	"smoke_screen": {"radius_m": "pos", "form_s": "nonneg", "duration_s": "pos", "offset_m?": "float"},
	"brace": {"duration_s": "pos", "ricochet_add": "frac"},   # `partial_damage_mult` is retired (reported in _check_abilities_file)
	"ambush": {"arm_s": "nonneg", "duration_s": "pos", "first_shot_disp_mult": "pos", "needs_stationary?": "bool"},
	"repair_aura": {"duration_s": "pos", "radius_m": "pos", "heal_frac_s": "pos", "needs_los?": "bool"},
	"observe": {"duration_s": "pos", "sight_add_m": "pos", "needs_stationary?": "bool"},
	"stabilizer": {"duration_s": "pos", "moving_disp_mult": "frac", "recovery_mult": "pos"},
	"moving_fire": {"duration_s": "pos", "moving_disp_mult": "frac", "recovery_mult": "pos"},
	"quick_lay": {"duration_s": "pos", "recovery_mult": "pos"},
	"vision_port_shot": {"window_s": "pos", "disp_mult": "pos", "on_front_hit": "enum:blinded"},
	"precision_shot": {"window_s": "pos", "disp_mult": "pos"},
	"hvap": {"window_s": "pos", "charges": "int+", "ammo": "str"},
	"smoke_shell": {"range_m": "pos", "radius_m": "pos", "form_s": "nonneg", "duration_s": "pos"},
	"smoke_dischargers": {"radius_m": "pos", "form_s": "nonneg", "duration_s": "pos", "offset_m?": "float"},
	"fighting_withdrawal": {"duration_s": "pos", "rev_speed_mult": "pos", "rev_accel_mult": "pos"},
	"steady_advance": {"duration_s": "pos", "moving_disp_mult": "frac", "max_speed_frac": "frac"},
	"deploy": {"deploy_s": "pos", "pack_s": "pos", "deployed_turn_mult": "frac", "needs_stationary?": "bool"},
}
const _ABILITIES_SCHEMA: Dictionary = {
	"role_q": "obj",
	"legacy_ids": "obj",
	"unlock_level": {"Q": "int+", "E": "int+"},
	"stationary": {"max_speed_mps": "nonneg", "max_turn_dps": "nonneg"},
	"recovery_mult_floor": "frac",
	"abilities": "obj",
	"statuses": {
		"blinded": {"duration_s": "pos", "blind_sight_m": "pos", "immunity_s": "nonneg"},
		"ambushed": {"sight_cap_m": "pos"},
		"smoke": {"inside_sight_m": "nonneg"},
	},
}
const CREW_MEMBERS: Array[String] = ["loader", "gunner", "driver", "commander", "radio"]
## Stat keys a crew skill's `ranks` may use (the composing code knows them).
const CREW_RANK_KEYS: Array[String] = ["reload_mult", "prep_add_s", "base_disp_mult", "recovery_mult",
		"moving_disp_mult", "speed_mult", "turn_mult", "sight_add_m", "regen_frac_s", "request_delay_add_s",
		"silence_cap_mult"]
const CREW_MAX_RANK: int = 3
const _CREW_SCHEMA: Dictionary = {
	"max_level": "int+",
	"xp_to_next": "arr",
	"xp": {"damage_per_100": "nonneg", "kill": "nonneg", "assist": "nonneg", "assist_window_s": "nonneg",
			"wave_kill": "nonneg", "depot_capture": "nonneg"},
	"offer_count": "int+",
	"field_repairs_delay_s": "nonneg",
	"skills": "obj",
}
## Conditions of `ai/abilities.json` (the bots implement them) -> their numeric params (required).
const AI_ABILITY_CONDITIONS: Dictionary = {
	"retreating": {"hp_frac": "frac"},
	"withdrawing": {"hp_frac": "frac", "recent_s": "nonneg", "min_goal_m": "nonneg"},
	"taking_fire": {"recent_s": "nonneg"},
	"hit_recently": {"recent_s": "nonneg"},
	"holding_still": {},
	"holding_spot": {},
	"allies_hurt": {"missing_frac": "frac"},
	"after_turn": {"turn_deg": "nonneg", "window_s": "nonneg", "reload_left_s": "nonneg"},
	"front_shot": {"reload_left_s": "nonneg", "front_arc_deg": "pos"},
	"front_threat": {"recent_s": "pos", "front_arc_deg": "pos"},
	"shot_ready": {"reload_left_s": "nonneg"},
	"hvap_needed": {"reload_left_s": "nonneg"},
	"precise_shot": {"reload_left_s": "nonneg", "min_range_m": "nonneg"},
	"moving_shot": {"reload_left_s": "nonneg"},
	"advancing": {"reload_left_s": "nonneg"},
	"watching": {},
	"screening": {"hp_frac": "frac", "recent_s": "nonneg", "reload_min_s": "nonneg", "place_frac": "frac"},
	"never": {},
}


## Reads `abilities.json` and `crew.json` from the data root (both optional: data dirs without them are valid, the
## sim then refuses every ability and has no crew skills).
func _load_ability_files(root: String) -> void:
	for name in ["abilities", "crew"]:
		var rel: String = name + ".json"
		if not FileAccess.file_exists("%s/%s" % [root, rel]):
			continue
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		_check_header(d, rel, name)
		if name == "abilities":
			_check_obj(d, _ABILITIES_SCHEMA, rel, "")
			_check_abilities_file(d, rel)
			_abilities = _freeze(d)
		else:
			_check_obj(d, _CREW_SCHEMA, rel, "")
			_check_crew_file(d, rel)
			_crew = _freeze(d)


## The ability table of `abilities.json`: every entry's keys, its params for implemented ids, lock groups, and the
## references inside the file (role Q ids, legacy ids).
func _check_abilities_file(d: Dictionary, rel: String) -> void:
	var table: Variant = d.get("abilities")
	if not (table is Dictionary):
		return
	var abilities: Dictionary = table
	if abilities.is_empty():
		_err(rel, "abilities", "needs at least one ability")
	for id: String in abilities:
		var path := "abilities." + id
		var a: Variant = abilities[id]
		if not (a is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(a))
			continue
		_check_obj(a, {"name": "str", "slot": "enum:Q|E", "effect": "enum:" + "|".join(ABILITY_EFFECTS),
				"implemented": "bool", "cooldown_s": "pos", "lock_group?": "str", "params": "obj", "note?": "str", "unlock_level?": "int+"},
				rel, path)
		if a.get("implemented") is bool and a["implemented"]:
			if not _ABILITY_PARAMS.has(id):
				_err(rel, path, "marked implemented but the sim has no implementation for '%s'" % id)
			elif a.get("params") is Dictionary:
				var schema: Dictionary = _ABILITY_PARAMS[id]
				var params: Dictionary = (a["params"] as Dictionary).duplicate()
				if id == "brace" and params.erase("partial_damage_mult"):
					_err(rel, path + ".params.partial_damage_mult", "retired (%s)" % _RETIRED_BRACE)
				_check_obj(params, schema, rel, path + ".params")
	var role_q: Variant = d.get("role_q")
	if role_q is Dictionary:
		for role: String in role_q:
			if not ROSTER_ROLES.has(role):
				_err(rel, "role_q." + role, "unknown role (one of %s)" % ", ".join(ROSTER_ROLES))
			var aid: Variant = role_q[role]
			if not (aid is String) or not abilities.has(aid):
				_err(rel, "role_q." + role, "unknown ability id %s" % _describe(aid))
			elif str((abilities[aid] as Dictionary).get("slot")) != "Q":
				_err(rel, "role_q." + role, "ability '%s' is not a Q ability" % aid)
		for role in ROSTER_ROLES:
			if not (role_q as Dictionary).has(role):
				_err(rel, "role_q." + role, "missing role")
	var legacy: Variant = d.get("legacy_ids")
	if legacy is Dictionary:
		for old: String in legacy:
			var aid: Variant = legacy[old]
			if not (aid is String) or not abilities.has(aid):
				_err(rel, "legacy_ids." + old, "unknown ability id %s" % _describe(aid))


## `crew.json`: XP table length, skills (member, rank arrays of one length 1..3, known stat keys).
func _check_crew_file(d: Dictionary, rel: String) -> void:
	var max_level: Variant = d.get("max_level")
	var xp: Variant = d.get("xp_to_next")
	if xp is Array:
		for i in (xp as Array).size():
			_check_value(xp[i], "pos", rel, "xp_to_next[%d]" % i)
		if _is_num(max_level) and (xp as Array).size() != int(max_level) - 1:
			_err(rel, "xp_to_next", "needs max_level - 1 = %d entries, has %d" % [int(max_level) - 1, (xp as Array).size()])
	var skills: Variant = d.get("skills")
	if not (skills is Dictionary):
		return
	if (skills as Dictionary).is_empty():
		_err(rel, "skills", "needs at least one skill")
	for id: String in skills:
		var path := "skills." + id
		var s: Variant = skills[id]
		if not (s is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(s))
			continue
		_check_obj(s, {"member": "enum:" + "|".join(CREW_MEMBERS), "name": "str", "implemented?": "bool",
				"ranks": "obj", "abilities?": "strs", "line?": "str"}, rel, path)
		var ranks: Variant = s.get("ranks")
		if ranks is Dictionary:
			if (ranks as Dictionary).is_empty():
				_err(rel, path + ".ranks", "needs at least one stat")
			for key: String in ranks:
				var kp := "%s.ranks.%s" % [path, key]
				if not CREW_RANK_KEYS.has(key):
					_err(rel, kp, "unknown stat (one of %s)" % ", ".join(CREW_RANK_KEYS))
				var arr: Variant = ranks[key]
				if not (arr is Array) or (arr as Array).size() < 1 or (arr as Array).size() > CREW_MAX_RANK:
					_err(rel, kp, "expected an array of 1..%d numbers (the total at each rank), got %s" % [CREW_MAX_RANK, _describe(arr)])
					continue
				for i in (arr as Array).size():
					_check_value(arr[i], "float", rel, "%s[%d]" % [kp, i])
				var first: Variant = (ranks as Dictionary)[(ranks as Dictionary).keys()[0]]
				if first is Array and (first as Array).size() != (arr as Array).size():
					_err(rel, kp, "rank arrays of one skill must have the same length")


## Cross references between abilities / crew / ai / tank data (only for the files that are loaded).
func _check_ability_references() -> void:
	var table: Dictionary = {}
	if _abilities.get("abilities") is Dictionary:
		table = _abilities["abilities"]
	var legacy: Dictionary = _abilities.get("legacy_ids", {}) if _abilities.get("legacy_ids") is Dictionary else {}
	if not table.is_empty():
		for id: String in _tanks:
			var explicit := TankConfigs.has_explicit(_tanks[id])
			var configs: Array = TankConfigs.list(_tanks[id])
			for i in configs.size():
				var ab: Variant = (configs[i] as Dictionary).get("abilities")
				if not (ab is Dictionary and (ab as Dictionary).get("E") is String):
					continue
				var e: String = ab["E"]
				var mapped: String = str(legacy.get(e, e))
				var path := "configurations[%d].abilities.E" % i if explicit else "abilities.E"
				if not table.has(mapped):
					_err(_tank_files[id], path, "unknown ability '%s' (not in abilities.json)" % e)
				elif str((table[mapped] as Dictionary).get("slot")) != "E":
					_err(_tank_files[id], path, "ability '%s' is not an E ability" % e)
				elif str((table[mapped] as Dictionary).get("effect")) == "deploy" and not TankConfigs.is_planned(configs[i]):
					for gun_id in TankConfigs.gun_ids(configs[i]):   # artillery mode: every gun of the configuration must have a `deployed` block
						if _guns.has(gun_id) and not ((_guns[gun_id] as Dictionary).get("deployed") is Dictionary):
							_err(_tank_files[id], path, "ability '%s' (Deploy) needs a `deployed` block in gun '%s' of the configuration" % [e, gun_id])
	var skills: Dictionary = {}
	if _crew.get("skills") is Dictionary:
		skills = _crew["skills"]
	if not table.is_empty():
		for sid: String in skills:
			var s: Variant = skills[sid]
			if s is Dictionary and (s as Dictionary).get("abilities") is Array:
				for aid: Variant in s["abilities"]:
					if not table.has(aid):
						_err("crew.json", "skills.%s.abilities" % sid, "unknown ability id %s" % _describe(aid))
	if _ai.has("abilities"):
		_check_ai_abilities(_ai["abilities"], "ai/abilities.json", table)
	if _ai.has("builds"):
		_check_ai_builds(_ai["builds"], "ai/builds.json", skills)
	if _ai.has("match") and _ai.has("difficulty"):
		_check_ai_match_levels(_ai["match"], _ai["difficulty"])


## `ai/abilities.json`: `rules` of ability id -> `{when, <condition params>}`; ids known (when abilities.json is
## loaded), conditions from [constant AI_ABILITY_CONDITIONS], params exactly the condition's.
func _check_ai_abilities(d: Dictionary, rel: String, table: Dictionary) -> void:
	var rules: Variant = d.get("rules")
	if not (rules is Dictionary):
		_err(rel, "rules", "missing or not an object")
		return
	for id: String in rules:
		var path := "rules." + id
		if not table.is_empty() and not table.has(id):
			_err(rel, path, "unknown ability id '%s'" % id)
		var r: Variant = rules[id]
		if not (r is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(r))
			continue
		var cond: Variant = r.get("when")
		if not (cond is String) or not AI_ABILITY_CONDITIONS.has(cond):
			_err(rel, path + ".when", "unknown condition %s (one of %s)" % [_describe(cond), ", ".join(AI_ABILITY_CONDITIONS.keys())])
			continue
		var params: Dictionary = AI_ABILITY_CONDITIONS[cond]
		_check_obj(r, params, rel, path)
		for key: String in r:
			if key != "when" and not params.has(key) and not params.has(key + "?"):
				_err(rel, "%s.%s" % [path, key], "unknown parameter for condition '%s'" % cond)


## `ai/builds.json`: `builds` of role -> ordered list of implemented crew skill ids.
func _check_ai_builds(d: Dictionary, rel: String, skills: Dictionary) -> void:
	var builds: Variant = d.get("builds")
	if not (builds is Dictionary):
		_err(rel, "builds", "missing or not an object")
		return
	for role in ROSTER_ROLES:
		if not (builds as Dictionary).has(role):
			_err(rel, "builds." + role, "missing role")
	for role: String in builds:
		var path := "builds." + role
		if not ROSTER_ROLES.has(role):
			_err(rel, path, "unknown role (one of %s)" % ", ".join(ROSTER_ROLES))
		var list: Variant = builds[role]
		if not (list is Array):
			_err(rel, path, "expected an array of skill ids, got %s" % _describe(list))
			continue
		for i in (list as Array).size():
			var sid: Variant = list[i]
			if not (sid is String) or (not skills.is_empty() and not skills.has(sid)):
				_err(rel, "%s[%d]" % [path, i], "unknown skill id %s" % _describe(sid))
			elif not skills.is_empty() and not bool((skills[sid] as Dictionary).get("implemented", true)):
				_err(rel, "%s[%d]" % [path, i], "skill '%s' is not implemented yet" % sid)
	if d.has("shop"):
		_check_ai_shop(d["shop"], rel)


## `ai/builds.json` `shop` (the match bots' buying plan): `plans.<side>.<role>` = steps `{family, config?, gun?}` naming built, non-planned
## families of that side's roster, built configurations and a gun on that configuration's line; `fallback_roles` / `upgrades` keyed by
## roles; `upgrades` kinds `hull`, `gun`, `ammo` (repeats allowed: each is one purchase); `items` = item
## ids of `items.json`; `stat_items` (optional) = role -> stat item goals ([method _check_ai_stat_items]); `stat_items_reserve_plan_tank` (optional bool).
func _check_ai_shop(shop: Variant, rel: String) -> void:
	if not (shop is Dictionary):
		_err(rel, "shop", "expected an object, got %s" % _describe(shop))
		return
	var s: Dictionary = shop
	var plans: Variant = s.get("plans")
	if not (plans is Dictionary):
		_err(rel, "shop.plans", "missing or not an object")
	else:
		for side: String in plans:
			var sp := "shop.plans." + side
			if not SIDES.has(side):
				_err(rel, sp, "unknown side (one of %s)" % ", ".join(SIDES))
				continue
			if not (plans[side] is Dictionary):
				_err(rel, sp, "expected an object of role -> steps, got %s" % _describe(plans[side]))
				continue
			for role: String in plans[side]:
				_check_ai_plan(plans[side][role], rel, "%s.%s" % [sp, role], side, role)
	for key in ["fallback_roles", "upgrades"]:
		var table: Variant = s.get(key)
		if not (table is Dictionary):
			_err(rel, "shop." + key, "missing or not an object")
			continue
		for role: String in table:
			var path := "shop.%s.%s" % [key, role]
			if not ROSTER_ROLES.has(role):
				_err(rel, path, "unknown role (one of %s)" % ", ".join(ROSTER_ROLES))
			var list: Variant = table[role]
			if not (list is Array):
				_err(rel, path, "expected an array, got %s" % _describe(list))
				continue
			for i in (list as Array).size():
				var ok := false
				if key == "fallback_roles":
					ok = ROSTER_ROLES.has(list[i]) and list[i] != role
				else:
					ok = ["hull", "gun", "ammo"].has(list[i])
				if not ok and key == "upgrades" and ["engine", "kit_front", "kit_side"].has(list[i]):
					_err(rel, "%s[%d]" % [path, i], "retired plan kind '%s' (%s)" % [list[i], _RETIRED_KITS_ENGINES])
				elif not ok:
					_err(rel, "%s[%d]" % [path, i], "unknown %s %s" % ["role (not itself)" if key == "fallback_roles" else "upgrade kind (hull, gun, ammo)", _describe(list[i])])
	var items: Variant = s.get("items")
	if not (items is Array):
		_err(rel, "shop.items", "missing or not an array of item ids")
	elif _items.get("items") is Dictionary:
		for i in (items as Array).size():
			if not (items[i] is String) or not (_items["items"] as Dictionary).has(items[i]):
				_err(rel, "shop.items[%d]" % i, "unknown item id %s (not in items.json)" % _describe(items[i]))
	_check_ai_stat_items(s.get("stat_items"), rel)
	if s.has("stat_items_reserve_plan_tank"):
		_check_value(s["stat_items_reserve_plan_tank"], "bool", rel, "shop.stat_items_reserve_plan_tank")


## `shop.stat_items` (optional): role -> ordered array of stat item ids of `items.json` (goals of the bot's item buying; combined and level items allowed).
func _check_ai_stat_items(table: Variant, rel: String) -> void:
	if table == null:
		return
	if not (table is Dictionary):
		_err(rel, "shop.stat_items", "expected an object of role -> item ids, got %s" % _describe(table))
		return
	for role: String in table:
		var path := "shop.stat_items." + role
		if not ROSTER_ROLES.has(role):
			_err(rel, path, "unknown role (one of %s)" % ", ".join(ROSTER_ROLES))
		var list: Variant = table[role]
		if not (list is Array):
			_err(rel, path, "expected an array of stat item ids, got %s" % _describe(list))
			continue
		for i in (list as Array).size():
			var id: Variant = list[i]
			var defs: Variant = _items.get("items")
			if not (id is String) or not (defs is Dictionary) or not (defs as Dictionary).has(id):
				_err(rel, "%s[%d]" % [path, i], "unknown item id %s (not in items.json)" % _describe(id))
			elif str((defs[id] as Dictionary).get("kind", "")) != "stat":
				_err(rel, "%s[%d]" % [path, i], "item '%s' is not a stat item" % id)
			elif (list as Array).find(id) != i:
				_err(rel, "%s[%d]" % [path, i], "duplicate goal '%s'" % id)


func _check_ai_plan(steps: Variant, rel: String, path: String, side: String, role: String) -> void:
	if not ROSTER_ROLES.has(role):
		_err(rel, path, "unknown role (one of %s)" % ", ".join(ROSTER_ROLES))
	if not (steps is Array) or (steps as Array).is_empty():
		_err(rel, path, "expected a non-empty array of {family, config?} steps, got %s" % _describe(steps))
		return
	for i in (steps as Array).size():
		var sp := "%s[%d]" % [path, i]
		var step: Variant = steps[i]
		if not (step is Dictionary) or not ((step as Dictionary).get("family") is String):
			_err(rel, sp, "expected {family, config?}, got %s" % _describe(step))
			continue
		var fam: String = step["family"]
		for key: String in step:
			if key != "family" and key != "config" and key != "gun":
				_err(rel, "%s.%s" % [sp, key], "unknown key (family, config, gun)")
		var entry := _roster_entry(side, fam)
		if entry.is_empty():
			_err(rel, sp + ".family", "'%s' is not in the %s roster" % [fam, side])
			continue
		if bool(entry.get("planned", false)) or not _tanks.has(fam):
			_err(rel, sp + ".family", "'%s' is planned (not built yet): a plan may only use built families" % fam)
			continue
		if step.has("config"):
			var cfg := TankConfigs.get_config(_tanks[fam], str(step["config"]))
			if cfg.is_empty():
				_err(rel, sp + ".config", "'%s' is no configuration of %s" % [str(step["config"]), fam])
			elif TankConfigs.is_planned(cfg):
				_err(rel, sp + ".config", "'%s' of %s is planned (not built yet)" % [str(step["config"]), fam])
		if step.has("gun"):   # a gun on the line of that configuration (the stock one when `config` is absent)
			var cfg_id: String = str(step["config"]) if step.has("config") else TankConfigs.stock_id(_tanks[fam])
			var line_cfg := TankConfigs.get_config(_tanks[fam], cfg_id)
			if not (step["gun"] is String) or (step["gun"] as String) == "":
				_err(rel, sp + ".gun", "expected a gun id, got %s" % _describe(step["gun"]))
			elif not line_cfg.is_empty() and not TankConfigs.is_planned(line_cfg) and not TankConfigs.gun_ids(line_cfg).has(step["gun"]):
				_err(rel, sp + ".gun", "'%s' is not on the gun line of %s '%s' (guns: %s)" % [
					step["gun"], fam, cfg_id, ", ".join(TankConfigs.gun_ids(line_cfg))])


## The roster entry of [param family] on [param side] ({} when the side's roster does not list it).
func _roster_entry(side: String, family: String) -> Dictionary:
	var r: Variant = _rosters.get(side)
	if not (r is Dictionary):
		return {}
	for t: Variant in (r as Dictionary).get("tiers", []):
		for f: Variant in (t as Dictionary).get("families", []):
			if f is Dictionary and str((f as Dictionary).get("id", "")) == family:
				return f
	return {}


## `ai/match.json` cross-key checks: the role, lane and unit-kind tables.
func _check_ai_match(d: Dictionary, rel: String) -> void:
	var by_slot: Variant = d.get("roles_by_slot")
	if by_slot is Array:
		if (by_slot as Array).is_empty():
			_err(rel, "roles_by_slot", "must not be empty")
		for i in (by_slot as Array).size():
			if not ROSTER_ROLES.has(by_slot[i]):
				_err(rel, "roles_by_slot[%d]" % i, "unknown role %s (one of %s)" % [_describe(by_slot[i]), ", ".join(ROSTER_ROLES)])
	var lanes: Variant = d.get("lane_by_role")
	if lanes is Dictionary:
		for role in ROSTER_ROLES:
			if not (lanes as Dictionary).has(role):
				_err(rel, "lane_by_role." + role, "missing role")
		for role: String in lanes:
			var path := "lane_by_role." + role
			if not ROSTER_ROLES.has(role):
				_err(rel, path, "unknown role (one of %s)" % ", ".join(ROSTER_ROLES))
			var list: Variant = lanes[role]
			if not (list is Array) or (list as Array).is_empty():
				_err(rel, path, "expected a non-empty array of lane indices, got %s" % _describe(list))
				continue
			for i in (list as Array).size():
				if not _is_num(list[i]) or float(list[i]) < 0.0 or float(list[i]) != floorf(float(list[i])):
					_err(rel, "%s[%d]" % [path, i], "expected a lane index (whole number >= 0), got %s" % _describe(list[i]))
	var offsets: Variant = d.get("front_offset_m")
	if offsets is Dictionary:
		for role in ROSTER_ROLES:
			if not (offsets as Dictionary).has(role):
				_err(rel, "front_offset_m." + role, "missing role")
		for role: String in offsets:
			if not ROSTER_ROLES.has(role):
				_err(rel, "front_offset_m." + role, "unknown role (one of %s)" % ", ".join(ROSTER_ROLES))
			elif not _is_num(offsets[role]):
				_err(rel, "front_offset_m." + role, "expected a number, got %s" % _describe(offsets[role]))
	var kinds: Variant = d.get("unit_priority")
	if kinds is Array:
		var valid := UNIT_KINDS.split("|")
		for i in (kinds as Array).size():
			if not valid.has(kinds[i]):
				_err(rel, "unit_priority[%d]" % i, "unknown unit kind %s (one of %s)" % [_describe(kinds[i]), ", ".join(valid)])
	var brain: Variant = d.get("brain")
	if brain is Dictionary:
		var arty_keys := 0
		for k in _AI_MATCH_ARTY_KEYS:
			if (brain as Dictionary).has(k):
				arty_keys += 1
		if arty_keys > 0 and arty_keys < _AI_MATCH_ARTY_KEYS.size():
			_err(rel, "brain", "the arty_* keys come all together (%s): %d of %d present" % [", ".join(_AI_MATCH_ARTY_KEYS), arty_keys, _AI_MATCH_ARTY_KEYS.size()])
		var gate_keys := 0
		for k in _AI_MATCH_GATE_KEYS:
			if (brain as Dictionary).has(k):
				gate_keys += 1
		if gate_keys > 0 and gate_keys < _AI_MATCH_GATE_KEYS.size():
			_err(rel, "brain", "the front-line keys come all together (%s): %d of %d present" % [", ".join(_AI_MATCH_GATE_KEYS), gate_keys, _AI_MATCH_GATE_KEYS.size()])
		var hunt_roles: Variant = (brain as Dictionary).get("arty_hunt_roles")
		if hunt_roles is Array:
			for i in (hunt_roles as Array).size():
				if not ROSTER_ROLES.has(hunt_roles[i]):
					_err(rel, "brain.arty_hunt_roles[%d]" % i, "unknown role %s (one of %s)" % [_describe(hunt_roles[i]), ", ".join(ROSTER_ROLES)])
		if _is_num((brain as Dictionary).get("arty_near_m")) and _is_num((brain as Dictionary).get("arty_avoid_radius_m")) \
				and float(brain["arty_avoid_radius_m"]) <= float(brain["arty_near_m"]):
			_err(rel, "brain.arty_avoid_radius_m", "must be above arty_near_m (a bot that left the spot would still count as shelled)")
	var levels: Variant = d.get("levels")
	if levels is Dictionary:
		for lv: String in levels:
			var l: Variant = levels[lv]
			if l is Dictionary and _is_num(l.get("recall_hp_frac")) and _is_num(l.get("heal_until_frac")) \
					and float(l["heal_until_frac"]) <= float(l["recall_hp_frac"]):
				_err(rel, "levels.%s.heal_until_frac" % lv, "must be above recall_hp_frac (the bot would leave the heal spot at once)")


## `ai/match.json` against `ai/difficulty.json`: a level's `recall_hp_frac` lies above the duel's `retreat_hp_frac`.
func _check_ai_match_levels(match_d: Dictionary, difficulty: Dictionary) -> void:
	var levels: Variant = match_d.get("levels")
	var dl: Variant = difficulty.get("levels")
	if not (levels is Dictionary) or not (dl is Dictionary):
		return
	for lv: String in levels:
		var l: Variant = levels[lv]
		var dd: Variant = (dl as Dictionary).get(lv)
		if l is Dictionary and dd is Dictionary and _is_num(l.get("recall_hp_frac")) and _is_num(dd.get("retreat_hp_frac")) \
				and float(l["recall_hp_frac"]) <= float(dd["retreat_hp_frac"]):
			_err("ai/match.json", "levels.%s.recall_hp_frac" % lv, "must be above the duel's retreat_hp_frac (%s)" % str(dd["retreat_hp_frac"]))


# --- match core: units/*.json and rules/match.json (kept together, additive) --------------------------------------------

const UNIT_KINDS: String = "fast|armoured_car|autocannon|halftrack|at_halftrack|light_siege|heavy_siege|truck|bunker|hq"
## The kinds ADR 0063 added: `economy.json` `wave_gold` may leave them out while no wave composition uses them (an older data set); [method _check_match_references]
## demands the gold of every slot a composition names.
const _NEW_UNIT_KINDS: Array[String] = ["fast", "autocannon", "light_siege", "heavy_siege"]
## Target classes of `weapon.target_priority` (ADR 0063).
const _TARGET_CLASSES: Array[String] = ["vehicle", "structure", "tank"]
const _UNIT_STRUCTURE_KINDS: Array[String] = ["bunker", "hq"]
const _UNIT_GUN_SCHEMA: Dictionary = {
	"name": "str",
	"caliber_mm": "int+",
	"reload_s": "pos",
	"shell_speed_mps": "pos",
	"max_range_m": "pos",
	"damage": "int+",
	"dispersion": {"base_deg": "nonneg", "moving_add_deg": "nonneg", "turret_turn_add_deg": "nonneg", "recovery_s": "nonneg"},
	"ammo": {"ap?": {"damage_mult": "pos"}, "he?": {"damage_mult": "pos"}},   # ADR 0063: a siege gun fires `he` (at least one of the two: _check_unit)
	"default_ammo?": "enum:ap|he",
	"gravity_mult?": "pos",
	"max_elevation_deg?": "float",
	"min_elevation_deg?": "float",
	"magazine?": {"rounds": "int+", "interval_s": "pos"},   # ADR 0063: a burst of `rounds`, `interval_s` apart, then `reload_s`
	"splash_radius_m?": "pos",   # ADR 0063: the blast of an `he` round, with `splash_damage_frac`
	"splash_damage_frac?": "frac",
}
const _UNIT_SCHEMA: Dictionary = {
	"name": "str",
	"kind": "enum:" + UNIT_KINDS,
	"side?": "enum:germany|allies",
	"hp": "int+",
	"armour": {"front": "pos", "side": "pos", "rear": "pos", "roof": "pos"},
	"shape": {"length_m": "pos", "width_m": "pos", "height_m": "pos"},
	"speed_mps?": "pos",
	"turn_dps?": "pos",
	"sight_m": "pos",
	"weapon?": {
		"gun": _UNIT_GUN_SCHEMA,
		"muzzle_height_m": "pos",
		"muzzle_offset_m": "nonneg",
		"arc_deg": "pos",
		"traverse_dps": "pos",
		"deploy_s?": "nonneg",
		"structure_damage_mult?": "pos",   # ADR 0063: factor on this unit's shell damage against structures (direct and splash)
		"target_priority?": "strs",   # ADR 0063: classes vehicle / structure / tank in the order it picks them
		"stop_range_frac?": "frac",   # ADR 0063: walks on until its target is within this fraction of max_range_m (brain.stop_range_frac otherwise)
		"reach_past_sight?": "bool",   # ADR 0063: max_range_m may exceed sight_m and the tank sight (the team's vision lets it fire)
	},
	"historical?": {},
	"tank_damage_mult?": "pos",   # structures only, <= 1: what a tank's shell does to it (checked in _check_unit)
	# structures only (lanes_03 v2): every step_s of match time a living structure steps up (max_steps times); per step max hp / damage / pen grow by
	# that percent of the base value (additive)
	"scaling?": {"step_s": "pos", "max_steps": "int+", "hp_pct?": "nonneg", "damage_pct?": "nonneg", "pen_pct?": "nonneg"},
}
const _MATCH_RULES_SCHEMA: Dictionary = {
	"first_wave_s": "nonneg",
	"wave_interval_s": "pos",
	"release_spacing_s": "pos",
	"composition": "arr",
	"wave_growth": {"slot": "str", "every_s": "pos", "add_per_lane": "int0", "max_add": "int0"},
	"identical_slots?": "bool",   # ADR 0063: both sides' unit files of every slot a composition uses carry identical numbers (_check_slot_parity)
	"wave_profiles?": "obj",   # ADR 0045: id -> the top-level keys it replaces (the Waves option); checked in _check_match_rules
	"sides": {"germany": "obj", "allies": "obj"},
	"default_sides": "strs",
	"structures": {"hq": "str", "bunker": "str", "labels?": "obj"},
	"capture_s": "pos",
	"capture_decay_per_s": "nonneg",
	"depot_heal_per_s": "nonneg",
	"progress_event_s": "pos",
	"bunker_max_m": "pos",
	"hq_needs_depot": "bool",
	"respawn_s": "arr",
	"respawn_ring_m": "nonneg",
	"spawn_protection?": {"duration_s": "pos", "leave_radius_m": "pos"},   # B193: a respawned tank takes no damage; absent = off
	"respawn_growth?": {"after_s": "nonneg", "per_min_s": "nonneg", "max_add_s": "nonneg"},
	"super_waves?": {"lane_reach_m": "pos", "add": "arr", "hp_mult": "pos", "damage_mult": "pos"},
	"fountain?": {"radius_m": "pos", "heal_per_s": "pos", "combat_delay_s": "nonneg"},
	"wave_wreck_s": "nonneg",
	"brain": {"think_s": "pos", "follow_gap_m": "nonneg", "aim_tolerance_deg": "nonneg", "fan_slots": "int+", "fan_spacing_m": "nonneg", "stop_range_frac": "frac",
		"pass_through_after_s": "nonneg", "pass_clear_m": "pos", "avoid_look_m": "nonneg", "avoid_slope": "pos", "avoid_margin_m": "nonneg",
		"avoid_max_offset_m": "nonneg", "avoid_step_m": "pos"},
}
const _MATCH_SLOTS: Array[String] = ["fast", "armoured_car", "autocannon", "halftrack", "at_halftrack", "light_siege", "heavy_siege", "truck"]
## Keys of a unit file that may differ between the two sides of a slot (ADR 0063: model, paint and sound only; the name of the real gun, its caliber and the
## reference tables are display / history: no sim rule reads a unit gun's `caliber_mm`).
const _SLOT_FREE_KEYS: Array[String] = ["id", "name", "side", "historical", "note", "source", "estimated", "refs"]
const _SLOT_FREE_GUN_KEYS: Array[String] = ["name", "caliber_mm"]
const _SLOT_FREE_AMMO_KEYS: Array[String] = ["pen_mm_table_ref", "name", "tag"]
## `rules/scenery.json` (destructible scenery, design/specs/destructible_scenery.md): per kind the hit points, the HE multiplier and (trees) the tank-contact flag.
const _SCENERY_KINDS: Array[String] = ["tree", "wall", "house", "fence"]
const _SCENERY_RULES_SCHEMA: Dictionary = {
	"tree": {"hp": "pos", "he_mult": "pos", "tank_contact?": "bool"},
	"fence": {"hp": "pos", "he_mult": "pos", "tank_contact?": "bool"},
	"wall": {"hp": "pos", "he_mult": "pos"},
	"house": {"hp": "pos", "he_mult": "pos"},
	"crush?": {"min_impact_mps": "pos", "bot_cruise_frac": "pos", "bot_forest_open_frac": "frac", "classes": "obj"},   # round 3 (ADR 0070): the classes are checked by _check_scenery_rules
}
## Keys of a crush class of `rules/scenery.json`: a class that yields to any hull (`break_momentum` 0) has `keep`, one that needs momentum has `chip_momentum`,
## `keep_min` and `keep_max`.
const _CRUSH_CLASS_KEYS: Array[String] = ["min_weight_t", "break_momentum", "keep", "chip_momentum", "chip_max_frac", "keep_min", "keep_max"]
## Breakable kind -> the name rule of the crush classes it may use (`breakable.crush`): the class is `fence`, or starts with `tree_` / `wall_`. A house has none.
const _CRUSH_CLASS_PREFIX: Dictionary = {"tree": "tree_", "wall": "wall_", "fence": "fence"}
const _BREAKABLE_KEYS: Array[String] = ["kind", "remnant", "crush", "canopy_m", "prop", "scale", "yaw_deg", "group", "hp_mult"]
## The remnant boxes of one house: more would not fit the sort key of the obstacle index ([ObstacleIndex.ORDER_STRIDE]).
const _MAX_REMNANTS: int = 32
const _SKIRMISH_RULES_SCHEMA: Dictionary = {
	"features": {"waves": "bool", "economy": "bool"},
	"respawn_s": "pos",
	"respawn_ring_m": "nonneg",
	"spawn_protection?": {"duration_s": "pos", "leave_radius_m": "pos"},   # B193 (as in match.json)
	"kill_score": "obj",
}
const _RANGES_RULES_SCHEMA: Dictionary = {
	"arc_gravity_exp": "nonneg",
	"presets": "obj",   # id -> {label, range_mult, sight_mult, camera_fit}: _check_ranges_rules
	"defaults": "obj",   # mode -> preset id
	"ai_scaled": {"levels": "strs", "brain": "strs", "arc_classes": "strs", "abilities": "obj"},   # key names: _check_ranges_references
	"ability_scaled": {"params": "obj", "statuses": "obj"},   # ability id / status id -> key names: _check_ranges_references
	"sight_scaled": {"params": "obj", "statuses": "obj"},   # the same, scaled by sight_scale
}
const _RANGE_MODES: Array[String] = ["duel", "match", "skirmish"]
const _AI_SKIRMISH_SCHEMA: Dictionary = {
	"brain": {"focus_lowest": "bool", "spread_m": "nonneg", "soft_range_m": "nonneg", "soft_margin_m": "nonneg", "soft_s": "pos",
		"view_s": "pos", "view_jump_m": "pos", "spawn_keepout_m": "nonneg"},
}


func _load_units(root: String) -> void:
	for file in _json_files(root + "/units"):
		var rel := "units/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var id := file.get_basename()
		_check_header(d, rel, id)
		_check_obj(d, _UNIT_SCHEMA, rel, "")
		_check_unit(d, rel)
		_units[id] = _freeze(d)


## Cross-key checks of one `units/<id>.json`: a wave vehicle needs `side`, `speed_mps` and `turn_dps`; a structure has none of
## them; the weapon's `ap` ammo needs a penetration table; a truck has no weapon; an AT half-track a deploy time.
func _check_unit(d: Dictionary, rel: String) -> void:
	var kind: Variant = d.get("kind")
	if not (kind is String):
		return
	var structure := _UNIT_STRUCTURE_KINDS.has(kind)
	for key in ["side", "speed_mps", "turn_dps"]:
		if structure and d.has(key):
			_err(rel, key, "a structure (%s) has no %s" % [kind, key])
		elif not structure and not d.has(key):
			_err(rel, key, "missing required key (a wave vehicle needs it)")
	if structure and d.get("weapon") is Dictionary and float((d["weapon"] as Dictionary).get("arc_deg", 360.0)) != 360.0:
		_err(rel, "weapon.arc_deg", "a structure fires all round (arc_deg 360): its heading is not used")
	for key in ["tank_damage_mult", "scaling"]:
		if d.has(key) and not structure:
			_err(rel, key, "only a structure (bunker / hq) has %s" % key)
	if _is_num(d.get("tank_damage_mult")) and float(d["tank_damage_mult"]) > 1.0:
		_err(rel, "tank_damage_mult", "must be in (0, 1] (it only protects a structure), got %s" % str(d["tank_damage_mult"]))
	if d.get("scaling") is Dictionary and not d.has("weapon"):
		for key in ["damage_pct", "pen_pct"]:
			if float((d["scaling"] as Dictionary).get(key, 0.0)) > 0.0:
				_err(rel, "scaling." + key, "needs a weapon (this structure has none)")
	if kind == "truck" and d.has("weapon"):
		_err(rel, "weapon", "a truck is unarmed")
	if kind == "at_halftrack" and not (d.get("weapon") is Dictionary and float((d["weapon"] as Dictionary).get("deploy_s", 0.0)) > 0.0):
		_err(rel, "weapon.deploy_s", "an AT half-track needs a weapon with deploy_s > 0")
	var weapon: Variant = d.get("weapon")
	if weapon is Dictionary and (weapon as Dictionary).get("gun") is Dictionary:
		var gun: Dictionary = (weapon as Dictionary)["gun"]
		var rounds_v: Variant = gun.get("ammo", {})
		if not (rounds_v is Dictionary):
			return   # (the schema check already reported it)
		var rounds: Dictionary = rounds_v
		if not rounds.has("ap") and not rounds.has("he"):
			_err(rel, "weapon.gun.ammo", "needs an `ap` or an `he` round")
		for round_id: String in ["ap", "he"]:
			var rd: Variant = rounds.get(round_id)
			if rd is Dictionary:
				if not _is_num((rd as Dictionary).get("pen_mm")) or float((rd as Dictionary)["pen_mm"]) <= 0.0:
					_err(rel, "weapon.gun.ammo.%s.pen_mm" % round_id, "expected one flat number > 0 (ADR 0045)")
				if (rd as Dictionary).has("pen_mm_table_ref"):
					_check_pen_table((rd as Dictionary)["pen_mm_table_ref"], rel, "weapon.gun.ammo.%s.pen_mm_table_ref" % round_id)
		var ammo_id := str(gun.get("default_ammo", "ap"))
		if not rounds.has(ammo_id):
			_err(rel, "weapon.gun.default_ammo", "the unit's gun has no `%s` round" % ammo_id)
		if gun.has("splash_radius_m") != gun.has("splash_damage_frac"):
			_err(rel, "weapon.gun.splash_radius_m", "`splash_radius_m` and `splash_damage_frac` come together")
		elif gun.has("splash_radius_m") and ammo_id != "he":
			_err(rel, "weapon.gun.splash_radius_m", "only an `he` round splashes: default_ammo must be `he` (ADR 0063)")
		if structure and (gun.has("magazine") or gun.has("splash_radius_m")):
			_err(rel, "weapon.gun", "a structure's gun has no magazine or splash")
		_check_unit_arc(weapon as Dictionary, rel)
		_check_unit_roles(weapon as Dictionary, structure, rel)


## The ADR 0063 weapon keys: `target_priority` names each class (`vehicle`, `structure`, `tank`) at most once, `reach_past_sight` and `structure_damage_mult` are for wave vehicles.
func _check_unit_roles(w: Dictionary, structure: bool, rel: String) -> void:
	var prio: Variant = w.get("target_priority")
	if prio is Array:
		var seen: Dictionary = {}
		if (prio as Array).is_empty():
			_err(rel, "weapon.target_priority", "needs at least one class (or remove the key)")
		for i in (prio as Array).size():
			if not (prio[i] is String) or not _TARGET_CLASSES.has(prio[i]):
				_err(rel, "weapon.target_priority[%d]" % i, "%s is not one of %s" % [_describe(prio[i]), ", ".join(_TARGET_CLASSES)])
			elif seen.has(prio[i]):
				_err(rel, "weapon.target_priority[%d]" % i, "class '%s' is listed twice" % prio[i])
			else:
				seen[prio[i]] = true
	for key in ["target_priority", "reach_past_sight", "stop_range_frac", "structure_damage_mult"]:
		if structure and w.has(key):
			_err(rel, "weapon." + key, "only a wave vehicle has %s" % key)
	if _is_num(w.get("stop_range_frac")) and float(w["stop_range_frac"]) <= 0.0:
		_err(rel, "weapon.stop_range_frac", "must be in (0, 1], got %s" % str(w["stop_range_frac"]))


func _check_unit_arc(w: Dictionary, rel: String) -> void:
	if _is_num(w.get("arc_deg")) and float(w["arc_deg"]) > 360.0:
		_err(rel, "weapon.arc_deg", "at most 360, got %s" % str(w["arc_deg"]))


## `rules/scenery.json`: `tank_contact` belongs to the tree and the fence only (a wall or a house is never broken by a hull); the schema checks types and ranges.
func _check_scenery_rules(d: Dictionary, rel: String) -> void:
	if d.get("fence") is Dictionary and (d["fence"] as Dictionary).get("tank_contact", true) != true:
		_err(rel, "fence.tank_contact", "a fence always breaks on hull contact (it is low: shells never touch it); set true or remove the key")
	for kind: String in ["wall", "house"]:
		if d.get(kind) is Dictionary and (d[kind] as Dictionary).has("tank_contact"):
			_err(rel, kind + ".tank_contact", "only a tree or a fence breaks on tank contact; remove the key")
	if d.get("crush") is Dictionary and (d["crush"] as Dictionary).get("classes") is Dictionary:
		_check_crush_classes((d["crush"] as Dictionary)["classes"], rel)
	elif d.has("crush"):
		_err(rel, "crush.classes", "missing required key (class id -> {min_weight_t, break_momentum, ...})")


## `crush.classes` of `rules/scenery.json` (ADR 0070): each class id is `fence` or starts with `tree_` / `wall_` (what the kind of the obstacle that names it needs),
## has `min_weight_t` >= 0 and `break_momentum` >= 0; `break_momentum` 0 = yields to any hull and then has `keep` in (0, 1] (and none of the chip keys), else it has
## `chip_momentum` (>= 0, below `break_momentum`) and `keep_min` <= `keep_max`, both in (0, 1] (and no `keep`). Any other key is an error.
func _check_crush_classes(classes: Dictionary, rel: String) -> void:
	if classes.is_empty():
		_err(rel, "crush.classes", "needs at least one class")
	for id: String in classes:
		var path := "crush.classes." + id
		var c: Variant = classes[id]
		if not _is_snake_id(id) or not (id == "fence" or id.begins_with("tree_") or id.begins_with("wall_")):
			_err(rel, path, "a class id is `fence` or starts with `tree_` / `wall_` (lowercase snake case)")
		if not (c is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(c))
			continue
		_check_known_keys(c, _CRUSH_CLASS_KEYS, rel, path)
		_check_obj(c, {"min_weight_t": "nonneg", "break_momentum": "nonneg", "keep?": "float", "chip_momentum?": "nonneg", "chip_max_frac?": "float", "keep_min?": "float", "keep_max?": "float"}, rel, path)
		if not _is_num(c.get("break_momentum")):
			continue
		if float(c["break_momentum"]) == 0.0:
			if not _is_num(c.get("keep")):
				_err(rel, path + ".keep", "a class that yields to any hull (break_momentum 0) needs keep (the fixed speed factor, 0 < keep <= 1)")
			for key in ["chip_momentum", "chip_max_frac", "keep_min", "keep_max"]:
				if c.has(key):
					_err(rel, "%s.%s" % [path, key], "a class that yields to any hull (break_momentum 0) has only keep")
		else:
			for key in ["chip_momentum", "chip_max_frac", "keep_min", "keep_max"]:
				if not c.has(key):
					_err(rel, "%s.%s" % [path, key], "missing required key (a class that needs momentum has chip_momentum, chip_max_frac, keep_min and keep_max)")
			if _is_num(c.get("chip_max_frac")) and (float(c["chip_max_frac"]) <= 0.0 or float(c["chip_max_frac"]) > 1.0):
				_err(rel, path + ".chip_max_frac", "must be in (0, 1] (the share of the hit points one ram just under break_momentum takes), got %s" % str(c["chip_max_frac"]))
			if c.has("keep"):
				_err(rel, path + ".keep", "only a class that yields to any hull (break_momentum 0) has keep; this one has keep_min and keep_max")
			if _is_num(c.get("chip_momentum")) and float(c["chip_momentum"]) >= float(c["break_momentum"]):
				_err(rel, path + ".chip_momentum", "must be below break_momentum (%s), got %s" % [str(c["break_momentum"]), str(c["chip_momentum"])])
			if _is_num(c.get("keep_min")) and _is_num(c.get("keep_max")) and float(c["keep_min"]) > float(c["keep_max"]):
				_err(rel, path + ".keep_min", "must not be above keep_max (%s), got %s" % [str(c["keep_max"]), str(c["keep_min"])])
		for key in ["keep", "keep_min", "keep_max"]:
			if _is_num(c.get(key)) and (float(c[key]) <= 0.0 or float(c[key]) > 1.0):
				_err(rel, "%s.%s" % [path, key], "must be in (0, 1], got %s" % str(c[key]))


## `rules/skirmish.json`: `kill_score` maps a team size (whole number >= 1, as a string key) to the kills to win (whole number >= 1), at least one entry.
func _check_skirmish_rules(d: Dictionary, rel: String) -> void:
	var ks: Variant = d.get("kill_score")
	if not (ks is Dictionary):
		return
	if (ks as Dictionary).is_empty():
		_err(rel, "kill_score", "needs at least one entry (team size -> kills)")
	for key: String in ks:
		if not key.is_valid_int() or key.to_int() < 1:
			_err(rel, "kill_score." + key, "the key must be a team size (a whole number >= 1)")
		_check_value(ks[key], "int+", rel, "kill_score." + key)


## `rules/ranges.json` (ADR 0043, 0045): the presets have a label, a `range_mult`, a `sight_mult` and the camera flag, `short` is there and both
## multipliers are exactly 1 (the data is written at the game scale), no preset has a `range_mult` above its `sight_mult` (no gun outreaches
## the sight, ADR 0016), `defaults` names a preset for each mode.
func _check_ranges_rules(d: Dictionary, rel: String) -> void:
	var presets: Variant = d.get("presets")
	if not (presets is Dictionary):
		return
	var p: Dictionary = presets
	for id: String in p:
		if not (p[id] is Dictionary):
			_err(rel, "presets." + id, "expected an object {label, range_mult, sight_mult, camera_fit}, got %s" % _describe(p[id]))
			continue
		_check_obj(p[id], {"label": "str", "range_mult": "pos", "sight_mult": "pos", "camera_fit": "bool"}, rel, "presets." + id)
		if _is_num(p[id].get("sight_mult")) and _is_num(p[id].get("range_mult")) and float(p[id]["range_mult"]) > float(p[id]["sight_mult"]):
			_err(rel, "presets.%s.range_mult" % id, "must not be above sight_mult (%s): no gun reaches past the sight (ADR 0016)" % str(p[id]["sight_mult"]))
	if not p.has("short"):
		_err(rel, "presets", "needs a 'short' preset (the data as written: both multipliers 1)")
	elif p["short"] is Dictionary:
		for key: String in ["range_mult", "sight_mult"]:
			if _is_num(p["short"].get(key)) and float(p["short"][key]) != 1.0:
				_err(rel, "presets.short." + key, "must be 1 (short is the data as written, ADR 0045), got %s" % str(p["short"][key]))
	var defaults: Variant = d.get("defaults")
	if defaults is Dictionary:
		for mode: String in _RANGE_MODES:
			if not (defaults as Dictionary).has(mode):
				_err(rel, "defaults." + mode, "missing (a preset id for every mode)")
		for mode: String in defaults:
			if not _RANGE_MODES.has(mode):
				_err(rel, "defaults." + mode, "unknown mode (duel, match, skirmish)")
			elif not (defaults[mode] is String) or not p.has(defaults[mode]):
				_err(rel, "defaults." + mode, "'%s' is not a preset id" % str(defaults[mode]))


## No gun reaches past the sight (ADR 0016, 0045): every gun's `max_range_m` is not above `rules/sim.json vision.default_m`, and every wave unit's /
## structure's weapon range is not above its own `sight_m` nor the default tank sight; **except** a unit whose `weapon.reach_past_sight` is true (the siege
## units, ADR 0063: they fire past their own sight only at what their team sees). (A tank with its own `vision_m` is not checked here: none sets one;
## `tests/sim/test_flat_pen.gd` checks the composed tanks.)
func _check_gun_ranges_vs_sight() -> void:
	var vision: Variant = (_rules.get("sim", {}) as Dictionary).get("vision")
	if not (vision is Dictionary) or not _is_num((vision as Dictionary).get("default_m")):
		return
	var sight := float(vision["default_m"])
	for id: String in _guns:
		var r: Variant = (_guns[id] as Dictionary).get("max_range_m")
		if _is_num(r) and float(r) > sight:
			_err("guns/%s.json" % id, "max_range_m", "%s is above the tank sight rules/sim.json vision.default_m (%s): no gun reaches past the sight (ADR 0016)" % [str(r), str(sight)])
	for id: String in _units:
		var u: Dictionary = _units[id]
		var gun: Variant = (u.get("weapon", {}) as Dictionary).get("gun")
		if gun is Dictionary and _is_num((gun as Dictionary).get("max_range_m")):
			var r := float(gun["max_range_m"])
			if (u.get("weapon", {}) as Dictionary).get("reach_past_sight") == true:
				continue   # a siege weapon (ADR 0063) outreaches its own sight and the tank sight: it only fires at what the team sees
			if r > sight or (_is_num(u.get("sight_m")) and r > float(u["sight_m"])):
				_err("units/%s.json" % id, "weapon.gun.max_range_m", "%s is above the unit's sight_m (%s) or the tank sight (%s)" % [str(r), str(u.get("sight_m")), str(sight)])


## Cross-file check of `rules/ranges.json`: every key it scales exists as a number in the file it scales (ai/difficulty.json levels and brain,
## its arc classes, ai/abilities.json rules, abilities.json params and statuses).
func _check_ranges_references() -> void:
	_check_gun_ranges_vs_sight()
	if not _rules.has("ranges"):
		return
	var rel := "rules/ranges.json"
	var scaled: Dictionary = (_rules["ranges"] as Dictionary).get("ai_scaled", {})
	var diff: Dictionary = _ai.get("difficulty", {})
	if not diff.is_empty():
		var brain: Dictionary = diff.get("brain", {})
		for k: Variant in scaled.get("brain", []):
			if not _is_num(brain.get(k)):
				_err(rel, "ai_scaled.brain", "'%s' is not a number key of ai/difficulty.json brain" % str(k))
		for lv: String in diff.get("levels", {}):
			for k: Variant in scaled.get("levels", []):
				if not _is_num(diff["levels"][lv].get(k)):
					_err(rel, "ai_scaled.levels", "'%s' is not a number key of ai/difficulty.json levels.%s" % [str(k), lv])
		for cls: String in brain.get("arc_classes", {}):
			for k: Variant in scaled.get("arc_classes", []):
				if not _is_num(brain["arc_classes"][cls].get(k)):
					_err(rel, "ai_scaled.arc_classes", "'%s' is not a number key of ai/difficulty.json brain.arc_classes.%s" % [str(k), cls])
	var ai_ab: Dictionary = (_ai.get("abilities", {}) as Dictionary).get("rules", {})
	var ab_scaled: Dictionary = scaled.get("abilities", {})
	for id: String in ab_scaled:
		if not ai_ab.is_empty() and not ai_ab.has(id):
			_err(rel, "ai_scaled.abilities." + id, "no such rule in ai/abilities.json")
			continue
		if ab_scaled[id] is Array:
			for k: Variant in ab_scaled[id]:
				if not _is_num((ai_ab.get(id, {}) as Dictionary).get(k)) and not ai_ab.is_empty():
					_err(rel, "ai_scaled.abilities." + id, "'%s' is not a number key of that rule" % str(k))
		else:
			_err(rel, "ai_scaled.abilities." + id, "expected a list of key names")
	var ab_file: Dictionary = _abilities
	for block: String in ["ability_scaled", "sight_scaled"]:
		var ab_params: Dictionary = (_rules["ranges"] as Dictionary).get(block, {}).get("params", {})
		for id: String in ab_params:
			var entry: Variant = (ab_file.get("abilities", {}) as Dictionary).get(id)
			if not ab_file.is_empty() and not (entry is Dictionary):
				_err(rel, "%s.params.%s" % [block, id], "no such ability in abilities.json")
			elif entry is Dictionary and ab_params[id] is Array:
				for k: Variant in ab_params[id]:
					if not _is_num((entry["params"] as Dictionary).get(k)):
						_err(rel, "%s.params.%s" % [block, id], "'%s' is not a number param of the ability" % str(k))
		var ab_status: Dictionary = (_rules["ranges"] as Dictionary).get(block, {}).get("statuses", {})
		for id: String in ab_status:
			var st: Variant = (ab_file.get("statuses", {}) as Dictionary).get(id)
			if not ab_file.is_empty() and not (st is Dictionary):
				_err(rel, "%s.statuses.%s" % [block, id], "no such status in abilities.json")
			elif st is Dictionary and ab_status[id] is Array:
				for k: Variant in ab_status[id]:
					if not _is_num((st as Dictionary).get(k)):
						_err(rel, "%s.statuses.%s" % [block, id], "'%s' is not a number key of the status" % str(k))


## Cross-key checks of `rules/match.json`: composition entries, side tables, respawn list, the waves profiles (ADR 0045).
func _check_match_rules(d: Dictionary, rel: String) -> void:
	_check_wave_block(d, rel, "")
	var profiles: Variant = d.get("wave_profiles")
	if profiles is Dictionary:
		for id: String in profiles:
			var path := "wave_profiles." + id
			if id == "off" or id == "normal":
				_err(rel, path, "'off' and 'normal' are built in (normal = the top-level keys, off = no waves)")
			var pr: Variant = profiles[id]
			if not (pr is Dictionary):
				_err(rel, path, "expected an object (the keys it replaces), got %s" % _describe(pr))
				continue
			_check_obj(pr, {"first_wave_s?": "nonneg", "wave_interval_s?": "pos", "release_spacing_s?": "pos", "composition?": "arr",
				"wave_growth?": {"slot": "str", "every_s": "pos", "add_per_lane": "int0", "max_add": "int0"},
				"super_waves?": {"lane_reach_m?": "pos", "add?": "arr", "hp_mult?": "pos", "damage_mult?": "pos"}}, rel, path)
			_check_wave_block(pr, rel, path + ".")
			if (pr as Dictionary).has("super_waves") and not (d.get("super_waves") is Dictionary):
				_err(rel, path + ".super_waves", "a profile only replaces keys of the top-level `super_waves`, which is missing (the profile would be partial: lane_reach_m, hp_mult ...)")
	var sides: Variant = d.get("sides")
	if sides is Dictionary:
		var used := _used_wave_slots(d)
		for side: String in sides:
			if side != "germany" and side != "allies":
				continue
			var table: Variant = sides[side]
			if not (table is Dictionary):
				continue
			for slot in _MATCH_SLOTS:
				if not (table as Dictionary).has(slot):
					if used.has(slot) or not _NEW_UNIT_KINDS.has(slot):   # (the ADR 0063 slots are required once a composition spawns them)
						_err(rel, "sides.%s.%s" % [side, slot], "missing required key (a unit def id)")
				elif not ((table as Dictionary)[slot] is String):
					_err(rel, "sides.%s.%s" % [side, slot], "expected a unit id string")
	var ds: Variant = d.get("default_sides")
	if ds is Array:
		if (ds as Array).size() != 2:
			_err(rel, "default_sides", "expected two sides (team 0, team 1)")
		for i in (ds as Array).size():
			if not (ds[i] is String) or (sides is Dictionary and not (sides as Dictionary).has(ds[i])):
				_err(rel, "default_sides[%d]" % i, "unknown side %s" % _describe(ds[i]))
	var rs: Variant = d.get("respawn_s")
	if rs is Array:
		var prev := 0.0
		if (rs as Array).size() < 6:
			_err(rel, "respawn_s", "needs an entry for every tier 0..5")
		for i in (rs as Array).size():
			if not _is_num(rs[i]) or float(rs[i]) <= 0.0:
				_err(rel, "respawn_s[%d]" % i, "must be a number > 0, got %s" % _describe(rs[i]))
			elif float(rs[i]) < prev:
				_err(rel, "respawn_s[%d]" % i, "must not be below the previous tier")
			else:
				prev = float(rs[i])
	var st: Variant = d.get("structures")
	if st is Dictionary and (st as Dictionary).get("labels") is Dictionary:
		for label: String in (st as Dictionary)["labels"]:
			if not ((st as Dictionary)["labels"][label] is String):
				_err(rel, "structures.labels." + label, "expected a unit id string")


## The composition, super wave and growth entries of [param d] (the file, or one of its waves profiles at [param prefix]).
func _check_wave_block(d: Dictionary, rel: String, prefix: String) -> void:
	var comp: Variant = d.get("composition")
	if comp is Array:
		for i in (comp as Array).size():
			var e: Variant = comp[i]
			var path := prefix + "composition[%d]" % i
			if not (e is Dictionary):
				_err(rel, path, "expected an object {slot, count, every_n_waves?, wave_offset?, from_s?, until_s?}, got %s" % _describe(e))
				continue
			_check_obj(e, {"slot": "enum:" + "|".join(_MATCH_SLOTS), "count": "int+", "every_n_waves?": "int+", "wave_offset?": "int0",
					"from_s?": "nonneg", "until_s?": "pos"}, rel, path)
			var n := int(e.get("every_n_waves", 0)) if _is_num(e.get("every_n_waves")) else 0
			if _is_num(e.get("wave_offset")):
				if n == 0:
					_err(rel, path + ".wave_offset", "needs every_n_waves (an entry of every wave has no offset)")
				elif int(e["wave_offset"]) >= n:
					_err(rel, path + ".wave_offset", "must be below every_n_waves (%d), got %s" % [n, str(e["wave_offset"])])
			if _is_num(e.get("until_s")) and _is_num(e.get("from_s", 0.0)) and float(e["until_s"]) <= float(e.get("from_s", 0.0)):
				_err(rel, path + ".until_s", "must be above from_s (%s), got %s" % [str(e.get("from_s", 0)), str(e["until_s"])])
	var sw: Variant = d.get("super_waves")
	if sw is Dictionary and (sw as Dictionary).get("add") is Array:
		var add: Array = (sw as Dictionary)["add"]
		for i in add.size():
			var path := prefix + "super_waves.add[%d]" % i
			if not (add[i] is Dictionary):
				_err(rel, path, "expected an object {slot, count}, got %s" % _describe(add[i]))
				continue
			_check_obj(add[i], {"slot": "enum:" + "|".join(_MATCH_SLOTS), "count": "int+"}, rel, path)
	var growth: Variant = d.get("wave_growth")
	if growth is Dictionary and (growth as Dictionary).get("slot") is String and not _MATCH_SLOTS.has(growth["slot"]):
		_err(rel, prefix + "wave_growth.slot", "'%s' is not one of %s" % [growth["slot"], ", ".join(_MATCH_SLOTS)])


## References between `rules/match.json`, `units/` and the maps: every unit id it names exists with the right kind and side, and every
## `hq` / `bunker` objective it maps to a structure has a map obstacle of the same id (the structure's hit box).
func _check_match_references() -> void:
	if not _rules.has("match"):
		return
	var m: Dictionary = _rules["match"]
	var rel := "rules/match.json"
	if m.get("sides") is Dictionary:
		for side: String in m["sides"]:
			var table: Variant = m["sides"][side]
			if not (table is Dictionary):
				continue
			for slot: String in table:
				var uid: Variant = table[slot]
				if not (uid is String):
					continue
				if not _units.has(uid):
					_err(rel, "sides.%s.%s" % [side, slot], "unknown unit id '%s' (no units/%s.json)" % [uid, uid])
					continue
				var u: Dictionary = _units[uid]
				if str(u.get("side", "")) != side:
					_err(rel, "sides.%s.%s" % [side, slot], "unit '%s' belongs to side '%s'" % [uid, str(u.get("side", ""))])
				if str(u.get("kind", "")) != slot:
					_err(rel, "sides.%s.%s" % [side, slot], "unit '%s' has kind '%s', the slot needs '%s'" % [uid, str(u.get("kind", "")), slot])
	_check_slot_gold_and_parity(m, rel)
	var st: Variant = m.get("structures")
	if st is Dictionary:
		var named: Array[Array] = []   # [path, unit id, required kind]
		for kind in ["hq", "bunker"]:
			named.append(["structures." + kind, (st as Dictionary).get(kind), kind])
		if (st as Dictionary).get("labels") is Dictionary:
			for label: String in (st as Dictionary)["labels"]:
				named.append(["structures.labels." + label, (st as Dictionary)["labels"][label], "bunker"])
		for entry in named:
			var uid: Variant = entry[1]
			if not (uid is String):
				continue
			if not _units.has(uid):
				_err(rel, str(entry[0]), "unknown unit id '%s' (no units/%s.json)" % [uid, uid])
			elif str((_units[uid] as Dictionary).get("kind", "")) != str(entry[2]):
				_err(rel, str(entry[0]), "unit '%s' has kind '%s', needs '%s'" % [uid, str((_units[uid] as Dictionary).get("kind", "")), entry[2]])
		for map_id: String in _maps:
			_check_gate_labels((_maps[map_id] as Dictionary).get("objectives", []), (st as Dictionary).get("labels", {}), "maps/%s.json" % map_id)
			var obstacle_ids: Dictionary = {}
			for o: Variant in (_maps[map_id] as Dictionary).get("obstacles", []):
				if o is Dictionary and (o as Dictionary).get("id") is String:
					obstacle_ids[o["id"]] = true
			for e: Variant in (_maps[map_id] as Dictionary).get("objectives", []):
				if not (e is Dictionary) or (e as Dictionary).get("id") == null:
					continue
				var kind := str(e.get("kind", ""))
				var labels: Dictionary = (st as Dictionary).get("labels", {})
				var mapped := (kind == "hq" or kind == "bunker") and (st as Dictionary).has(kind) or labels.has(str(e.get("label", "")))
				if mapped and e.get("team") != null and not obstacle_ids.has(e["id"]):
					_err("maps/%s.json" % map_id, "objectives." + str(e["id"]), "structure objective has no obstacle with the same id (its hit box in match mode)")


## The slots any wave composition of [param m] (the top-level keys and every profile) can spawn: composition entries, growth slots and super wave extras.
func _used_wave_slots(m: Dictionary) -> Array[String]:
	var blocks: Array[Dictionary] = [m]
	if m.get("wave_profiles") is Dictionary:
		for id: String in m["wave_profiles"]:
			if m["wave_profiles"][id] is Dictionary:
				blocks.append(m["wave_profiles"][id])
	var out: Array[String] = []
	for b in blocks:
		var slots: Array = []
		for e: Variant in b.get("composition", []):
			if e is Dictionary:
				slots.append((e as Dictionary).get("slot"))
		if b.get("wave_growth") is Dictionary:
			slots.append((b["wave_growth"] as Dictionary).get("slot"))
		if b.get("super_waves") is Dictionary:
			for e: Variant in ((b["super_waves"] as Dictionary).get("add", []) as Array):
				if e is Dictionary:
					slots.append((e as Dictionary).get("slot"))
		for sl: Variant in slots:
			if sl is String and _MATCH_SLOTS.has(sl) and not out.has(sl):
				out.append(sl)
	return out


## Every slot a composition can spawn has its `wave_gold` (economy.json, when the file is there) and, with `identical_slots` true (ADR 0063), the two sides'
## unit files of the slot carry identical numbers ([method _slot_differences]).
func _check_slot_gold_and_parity(m: Dictionary, rel: String) -> void:
	var used := _used_wave_slots(m)
	if not _economy.is_empty() and _economy.get("wave_gold") is Dictionary:
		for slot in used:
			if not (_economy["wave_gold"] as Dictionary).has(slot):
				_err("economy.json", "wave_gold." + slot, "missing: the wave composition of rules/match.json spawns this slot")
	if m.get("identical_slots") != true or not (m.get("sides") is Dictionary):
		return
	var sides: Dictionary = m["sides"]
	if not (sides.get("germany") is Dictionary) or not (sides.get("allies") is Dictionary):
		return
	for slot in used:
		var a: Variant = (sides["germany"] as Dictionary).get(slot)
		var b: Variant = (sides["allies"] as Dictionary).get(slot)
		if not (a is String) or not (b is String) or not _units.has(a) or not _units.has(b):
			continue   # (a missing unit is reported by the reference check)
		for diff in _slot_differences(_units[a], _units[b], ""):
			_err(rel, "identical_slots." + slot, "units/%s.json and units/%s.json differ at %s (every number of a slot is the same on both sides, ADR 0063)" % [a, b, diff])


## The paths where unit file [param a] and [param b] differ, ignoring what may differ between the two sides of a slot ([constant _SLOT_FREE_KEYS], the gun's name and
## caliber, the ammo's reference tables). Empty = identical.
func _slot_differences(a: Dictionary, b: Dictionary, path: String) -> Array[String]:
	var out: Array[String] = []
	var keys: Dictionary = {}
	for k: String in a:
		keys[k] = true
	for k: String in b:
		keys[k] = true
	for k: String in keys:
		var here := k if path == "" else path + "." + k
		if (path == "" and _SLOT_FREE_KEYS.has(k)) or (path == "weapon.gun" and _SLOT_FREE_GUN_KEYS.has(k)) \
				or (path.begins_with("weapon.gun.ammo.") and _SLOT_FREE_AMMO_KEYS.has(k)):
			continue
		if not a.has(k) or not b.has(k):
			out.append(here)
		elif a[k] is Dictionary and b[k] is Dictionary:
			out.append_array(_slot_differences(a[k], b[k], here))
		elif typeof(a[k]) != typeof(b[k]) or a[k] != b[k]:
			out.append(here)
	return out


## A front pillbox is a `bunker` objective with `gates` **and** the label of a unit of `rules/match.json structures.labels` (that unit is its def). The two
## go together on a map: an objective with `gates` needs a label that maps to a unit, and when a label is used with `gates` anywhere on the map, every
## objective with that label has `gates` (no front pillbox without its gate, no ordinary pillbox wearing the front label).
func _check_gate_labels(objectives: Variant, labels: Variant, rel: String) -> void:
	if not (objectives is Array) or not (labels is Dictionary):
		return
	var gate_labels: Dictionary = {}
	for i in (objectives as Array).size():
		var ob: Variant = objectives[i]
		if not (ob is Dictionary) or not ((ob as Dictionary).get("gates") is Array):
			continue
		var label := str(ob.get("label", ""))
		if not (labels as Dictionary).has(label):
			_err(rel, "objectives[%d].gates" % i, "label '%s' maps to no unit (rules/match.json structures.labels): a front pillbox needs its label (%s)" % [
					label, ", ".join((labels as Dictionary).keys())])
		else:
			gate_labels[label] = true
	for i in (objectives as Array).size():
		var ob: Variant = objectives[i]
		if ob is Dictionary and gate_labels.has(str((ob as Dictionary).get("label", ""))) and not ((ob as Dictionary).get("gates") is Array):
			_err(rel, "objectives[%d]" % i, "label '%s' is a front pillbox label (used with `gates` on this map), but this objective has no `gates`" % ob["label"])


# --- match economy: economy.json and items.json (ADR 0036) ----------------------------------------------------------------

const ITEM_KINDS: String = "repair_kit|binoculars|stat"
const _ECONOMY_SCHEMA: Dictionary = {
	"start_gold": "int0",
	"shop_radius_m": "pos",
	"tank_sell_frac?": "frac",   # absent = tanks cannot be sold
	"free_tank_price?": "int0",   # what a price 0 starter counts as for selling and bounty worth
	"wave_share_radius_m": "pos",
	"wave_gold": "obj",
	"bounty_base": "int0",
	"bounty_worth_mult": "nonneg",
	"assist_window_s": "nonneg",
	"assist_share": "frac",
	"depot_income": "int0",
	"depot_tick_s": "pos",
	"passive": {"tick_s": "pos", "base": "int0", "add": "int0", "add_every_s": "pos", "max": "int0"},
	"caps": "arr",
	"free_below_tier": "obj",
}
const _ITEMS_SCHEMA: Dictionary = {
	"slots": "int+",
	"sell_frac": "frac",
	"items": "obj",
	"caps?": "obj",   # stat items: stat -> the largest relative change (see StatMods); needed for every stat an item uses
}
const _ITEM_SCHEMA: Dictionary = {
	"kind": "enum:" + ITEM_KINDS,
	"name": "str",
	"line": "str",
	"price?": "int0",   # required except for a combined stat item (recipe_price) and a level item (level_price)
	"max_stack": "int+",
	"passive?": "bool",
	"consumable?": "bool",
}
const _ITEM_KIND_SCHEMAS: Dictionary = {
	"repair_kit": {"heal_frac": "pos", "duration_s": "pos", "cooldown_s": "nonneg"},
	"binoculars": {"still_delay_s": "nonneg", "sight_add_m": "pos", "still_speed_mps": "pos"},
	"stat": {"stats": "obj", "components?": "strs", "from?": "str", "next?": "str", "level?": "int+", "recipe_price?": "int0", "level_price?": "int0"},
}


func _load_economy_files(root: String) -> void:
	for name in ["economy", "items"]:
		var rel: String = name + ".json"
		if not FileAccess.file_exists("%s/%s" % [root, rel]):
			continue
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		_check_header(d, rel, name)
		if name == "economy":
			_check_obj(d, _ECONOMY_SCHEMA, rel, "")
			_check_economy_file(d, rel)
			_economy = _freeze(d)
		else:
			_check_obj(d, _ITEMS_SCHEMA, rel, "")
			_check_items_file(d, rel)
			_items = _freeze(d)


## Cross-key checks of `economy.json`: the retired `tier_unlock_min` key, `wave_gold` (every unit kind, whole gold),
## `free_below_tier` (known roles, tiers 0..6), and the caps tables (ascending unique `max_team_size`, known roles, limits >= 1).
func _check_economy_file(d: Dictionary, rel: String) -> void:
	if d.has("tier_unlock_min"):
		_err(rel, "tier_unlock_min", "retired (tier timers were removed by the progression overhaul, ADR 0050)")
	var gold: Variant = d.get("wave_gold")
	if gold is Dictionary:
		var kinds := UNIT_KINDS.split("|")
		for kind in kinds:
			if not (gold as Dictionary).has(kind) and not _NEW_UNIT_KINDS.has(kind):   # (the ADR 0063 kinds: required once a composition uses them)
				_err(rel, "wave_gold." + kind, "missing required key (gold for this unit kind)")
		for kind: String in gold:
			if not kinds.has(kind):
				_err(rel, "wave_gold." + kind, "'%s' is not a unit kind (one of %s)" % [kind, ", ".join(kinds)])
			else:
				_check_value(gold[kind], "int0", rel, "wave_gold." + kind)
	var free: Variant = d.get("free_below_tier")
	if free is Dictionary:
		for role: String in free:
			if not ROSTER_ROLES.has(role):
				_err(rel, "free_below_tier." + role, "unknown role (one of %s)" % ", ".join(ROSTER_ROLES))
			else:
				_check_value(free[role], "int0", rel, "free_below_tier." + role)
	var caps: Variant = d.get("caps")
	if caps is Array:
		if (caps as Array).is_empty():
			_err(rel, "caps", "needs at least one table")
		var prev_size := 0
		for i in (caps as Array).size():
			var path := "caps[%d]" % i
			var table: Variant = caps[i]
			if not (table is Dictionary):
				_err(rel, path, "expected an object {max_team_size, limits, tier_limits}, got %s" % _describe(table))
				continue
			_check_obj(table, {"max_team_size": "int+", "limits": "arr", "tier_limits": "arr"}, rel, path)
			if _is_num(table.get("max_team_size")):
				var size := int(table["max_team_size"])
				if size <= prev_size:
					_err(rel, path + ".max_team_size", "tables must be in ascending order of max_team_size, without repeats")
				prev_size = size
			if table.get("limits") is Array:
				for j in (table["limits"] as Array).size():
					var lim: Variant = table["limits"][j]
					var lpath := "%s.limits[%d]" % [path, j]
					if not (lim is Dictionary):
						_err(rel, lpath, "expected an object {roles, max}, got %s" % _describe(lim))
						continue
					_check_obj(lim, {"roles": "strs", "max": "int+"}, rel, lpath)
					if lim.get("roles") is Array:
						if (lim["roles"] as Array).is_empty():
							_err(rel, lpath + ".roles", "needs at least one role")
						for role: Variant in lim["roles"]:
							if not (role is String) or not ROSTER_ROLES.has(role):
								_err(rel, lpath + ".roles", "unknown role %s (one of %s)" % [_describe(role), ", ".join(ROSTER_ROLES)])
			if table.get("tier_limits") is Array:
				for j in (table["tier_limits"] as Array).size():
					var tl: Variant = table["tier_limits"][j]
					var tpath := "%s.tier_limits[%d]" % [path, j]
					if not (tl is Dictionary):
						_err(rel, tpath, "expected an object {min_tier, max}, got %s" % _describe(tl))
						continue
					_check_obj(tl, {"min_tier": "int0", "max": "int+"}, rel, tpath)
					if _is_num(tl.get("min_tier")) and int(tl["min_tier"]) > ROSTER_TIER_MAX:
						_err(rel, tpath + ".min_tier", "must be at most %d" % ROSTER_TIER_MAX)


## Cross-key checks of `items.json`: every item's common keys and the keys of its `kind`; a passive item cannot be consumable.
func _check_items_file(d: Dictionary, rel: String) -> void:
	var items: Variant = d.get("items")
	if not (items is Dictionary):
		return
	if (items as Dictionary).is_empty():
		_err(rel, "items", "needs at least one item")
	if d.get("caps") is Dictionary:
		_check_item_caps(d["caps"], rel)
	for id: String in items:
		var path := "items." + id
		var it: Variant = items[id]
		if not _is_snake_id(id):
			_err(rel, path, "item ids are lowercase snake case")
		if not (it is Dictionary):
			_err(rel, path, "expected an object, got %s" % _describe(it))
			continue
		_check_obj(it, _ITEM_SCHEMA, rel, path)
		var kind: Variant = it.get("kind")
		if kind is String and _ITEM_KIND_SCHEMAS.has(kind):
			_check_obj(it, _ITEM_KIND_SCHEMAS[kind], rel, path)
		if kind == "binoculars" and not (it.get("passive") is bool and bool(it["passive"])):
			_err(rel, path + ".passive", "an item of kind binoculars must be passive: true (it works while carried and has no use)")
		if kind == "stat":
			_check_stat_item(it, items, d.get("caps"), rel, path)
		elif kind is String and _ITEM_KIND_SCHEMAS.has(kind) and not it.has("price"):
			_err(rel, path + ".price", "missing required key")
		if it.get("passive") is bool and it.get("consumable") is bool and bool(it["passive"]) and bool(it["consumable"]):
			_err(rel, path, "a passive item cannot be consumable (it is never used)")


## The three forms of a stat item (`kind` "stat"): a component (`price`), a combined item (`components` = two item ids + `recipe_price`) and a level item
## (`from` = the lower level, `level` 2 / 3, `level_price`). Checks the form, `stats` (known stat names, `flat` / `pct` numbers, no `flat` on `damage_taken`, no
## `pct` on `ricochet_own` / `ricochet_target`), `next` / `from` agreeing, the level numbers, a cap for every stat used, and that the `components` / `from` links have no loop.
func _check_stat_item(it: Dictionary, all: Dictionary, caps: Variant, rel: String, path: String) -> void:
	if not (it.get("passive") is bool and bool(it["passive"])):
		_err(rel, path + ".passive", "a stat item must be passive: true (it works while carried and has no use)")
	var forms := 0
	for key in ["price", "components", "from"]:
		if it.has(key):
			forms += 1
	if forms != 1:
		_err(rel, path, "a stat item has exactly one of price (a component), components + recipe_price (a combined item), from + level + level_price (a level item)")
	if it.has("components"):
		if not it.has("recipe_price"):
			_err(rel, path + ".recipe_price", "missing required key (a combined item has components and recipe_price)")
		if it.get("components") is Array:
			var comps: Array = it["components"]
			if comps.size() != 2:
				_err(rel, path + ".components", "needs exactly two item ids, got %d" % comps.size())
			elif comps[0] == comps[1]:
				_err(rel, path + ".components", "needs two different item ids, got '%s' twice" % str(comps[0]))
			for i in comps.size():
				var c: Variant = comps[i]
				if c is String and (not all.has(c) or not (all[c] is Dictionary) or (all[c] as Dictionary).get("kind") != "stat"):
					_err(rel, "%s.components[%d]" % [path, i], "'%s' is not a stat item of items.json" % c)
				elif c is String and c == str(path.get_slice(".", 1)):
					_err(rel, "%s.components[%d]" % [path, i], "an item cannot be its own component")
	elif it.has("recipe_price"):
		_err(rel, path + ".recipe_price", "only a combined item (components) has a recipe_price")
	if it.has("from"):
		if not it.has("level_price"):
			_err(rel, path + ".level_price", "missing required key (a level item has from, level and level_price)")
		if not it.has("level"):
			_err(rel, path + ".level", "missing required key (a level item has level 2 or 3)")
		elif _is_num(it["level"]) and (int(it["level"]) < 2 or int(it["level"]) > 3):
			_err(rel, path + ".level", "a level item is level 2 or 3, got %s" % str(it["level"]))
		var lower: Variant = all.get(it["from"]) if it["from"] is String else null
		if not (lower is Dictionary) or (lower as Dictionary).get("kind") != "stat":
			_err(rel, path + ".from", "'%s' is not a stat item of items.json (a level needs a lower level)" % str(it["from"]))
		else:
			var lower_level := int((lower as Dictionary).get("level", 1))
			if _is_num(it.get("level")) and int(it["level"]) != lower_level + 1:
				_err(rel, path + ".level", "must be one above its lower level '%s' (level %d), got %s" % [str(it["from"]), lower_level, str(it["level"])])
			if (lower as Dictionary).has("next") and str((lower as Dictionary)["next"]) != path.get_slice(".", 1):
				_err(rel, path + ".from", "'%s' names next '%s', not this item" % [str(it["from"]), str((lower as Dictionary)["next"])])
	elif it.has("level_price"):
		_err(rel, path + ".level_price", "only a level item (from) has a level_price")
	elif it.has("level") and _is_num(it["level"]) and int(it["level"]) != 1:
		_err(rel, path + ".level", "an item without from is level 1")
	if it.has("next"):
		var nx: Variant = all.get(it["next"]) if it["next"] is String else null
		if not (nx is Dictionary) or (nx as Dictionary).get("kind") != "stat" or str((nx as Dictionary).get("from", "")) != path.get_slice(".", 1):
			_err(rel, path + ".next", "'%s' is not a stat item whose from is this item" % str(it["next"]))
	if it.get("stats") is Dictionary:
		var stats: Dictionary = it["stats"]
		if stats.is_empty():
			_err(rel, path + ".stats", "needs at least one stat")
		for stat: String in stats:
			var spath := path + ".stats." + stat
			if not StatMods.STATS.has(stat):
				_err(rel, spath, "unknown stat '%s' (one of %s)" % [stat, ", ".join(StatMods.STATS)])
				continue
			if not (stats[stat] is Dictionary):
				_err(rel, spath, "expected an object {flat?, pct?}, got %s" % _describe(stats[stat]))
				continue
			var e: Dictionary = stats[stat]
			_check_obj(e, {"flat?": "float", "pct?": "float"}, rel, spath)
			for key: String in e:
				if key != "flat" and key != "pct":
					_err(rel, spath + "." + key, "unknown key (flat and pct only)")
			if e.is_empty():
				_err(rel, spath, "needs flat or pct")
			if stat == "damage_taken" and e.has("flat"):
				_err(rel, spath + ".flat", "damage_taken has no flat bonus (it is a multiplier: use pct)")
			if StatMods.FLAT_ONLY.has(stat) and e.has("pct"):
				_err(rel, spath + ".pct", "%s has no pct (flat points only: 0.04 = 4 points)" % stat)
			if StatMods.PCT_SUM.has(stat) and e.has("flat"):
				_err(rel, spath + ".flat", "%s has no flat bonus (pct only: 0.5 = +50 %%)" % stat)
			if StatMods.PCT_SUM.has(stat) and _is_num(e.get("pct")) and float(e["pct"]) <= 0.0:
				_err(rel, spath + ".pct", "%s needs a pct above 0, got %s" % [stat, str(e["pct"])])
			if StatMods.FLAT_ONLY.has(stat) and e.get("flat") is float and float(e["flat"]) <= 0.0:
				_err(rel, spath + ".flat", "%s needs a flat above 0 (points, 0.04 = 4 points)" % stat)
			if not (caps is Dictionary) or not (caps as Dictionary).has(stat):
				_err(rel, spath, "no cap for '%s' in items.json caps" % stat)
	if _stat_item_loops(path.get_slice(".", 1), all):
		_err(rel, path, "components / from lead back to this item (a loop)")


## True when following `components` and `from` from item [param start] reaches [param start] again.
func _stat_item_loops(start: String, all: Dictionary) -> bool:
	var stack: Array[String] = []
	var seen: Dictionary = {}
	var first: Variant = all.get(start)
	if first is Dictionary:
		stack.append_array(_stat_links(first))
	while not stack.is_empty():
		var id: String = stack.pop_back()
		if id == start:
			return true
		if seen.has(id):
			continue
		seen[id] = true
		var node: Variant = all.get(id)
		if node is Dictionary:
			stack.append_array(_stat_links(node))
	return false


func _stat_links(it: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if it.get("components") is Array:
		for c: Variant in it["components"]:
			if c is String:
				out.append(c)
	if it.get("from") is String:
		out.append(it["from"])
	return out


## Cross-key checks of the `caps` of `items.json`: known stat names, the cap of `reload` and `damage_taken` negative (more than -1), the others positive.
func _check_item_caps(caps: Dictionary, rel: String) -> void:
	for stat: String in caps:
		var path := "caps." + stat
		if not StatMods.STATS.has(stat):
			_err(rel, path, "unknown stat '%s' (one of %s)" % [stat, ", ".join(StatMods.STATS)])
			continue
		if not _is_num(caps[stat]):
			_err(rel, path, "expected a number, got %s" % _describe(caps[stat]))
			continue
		var c := float(caps[stat])
		if StatMods.NEGATIVE.has(stat):
			if c >= 0.0 or c <= -1.0:
				_err(rel, path, "the cap of %s is a negative number above -1 (-0.20 = at most 20 %% less), got %s" % [stat, str(c)])
		elif c <= 0.0:
			_err(rel, path, "the cap of %s is a positive number (+0.30 = at most 30 %% more), got %s" % [stat, str(c)])
