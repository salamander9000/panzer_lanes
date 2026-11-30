class_name BotProfile
extends RefCounted
## One difficulty level of `data/ai/difficulty.json` merged with the shared `brain` block, as typed fields
## (degrees -> radians, seconds -> ticks). Keys: data/README.md "ai/difficulty.json". No defaults live here: a missing
## file / level leaves `valid` false and the bot stays inert.

var valid: bool = false
var level: String = ""
var errors: PackedStringArray = PackedStringArray()

# per level
var think_interval_ticks: int = 1
var reaction_ticks: int = 0
var aim_error_rad: float = 0.0
var lead_accuracy: float = 0.0
var angling_skill: float = 0.0
var max_angle_rad: float = 0.0
var retreat_hp_frac: float = 0.0
var engage_range_m: float = 0.0
## The farthest this level fires at (both while closing in and while standing).
var fire_range_m: float = 0.0
var max_bloom_rad: float = 0.0
var bloom_patience_ticks: int = 0
var fire_tolerance: float = 0.0
var flank_trigger_frac: float = 0.0
var cover_hp_frac: float = 0.0
## Seeks cover (a wall within `cover_seek_m`) while the share of the gun's own reload still left is above this (99 = never).
var cover_reload_frac: float = 0.0
## Holds a hull-down spot while hp is at least this share of max (99 = never, easy).
var hold_hp_frac: float = 0.0
## Ticks without being engaged (no damage taken, no enemy shot seen) while an enemy is in sight before the bot pushes in; 0 = never.
var passive_push_ticks: int = 0
## Share of `engage_range_m` this level stands off at against a hull-down enemy (ADR 0018): below 1 it closes in, 1 =
## ignores the hull-down state.
var hull_down_engage_mult: float = 1.0

# shared brain
var velocity_ema: float = 0.0
var extrapolate_max_s: float = 0.0
var aim_error_hold_ticks: int = 1
var angle_samples: int = 1
var angle_recompute_ticks: int = 1
var angle_min_gain_frac: float = 0.0
var min_fire_dmg_frac: float = 0.0
var fire_range_frac: float = 0.0
var fire_tol_min_rad: float = 0.0
var fire_tol_max_rad: float = 0.0
## Kept in seconds (compared with `reload_left_s`); the other times are ticks.
var stop_to_fire_s: float = 0.0
var approach_stop_frac: float = 0.0
var behaviour_hysteresis: float = 0.0
var flank_score: float = 0.0
var flank_radius_m: float = 0.0
var flank_angle_rad: float = 0.0
var flank_release_mult: float = 0.0
## How far round the enemy (rad) the next flank waypoint lies from the bot's present bearing.
var flank_step_rad: float = 0.0
## Expected damage fraction a flank position must add to the current one (when it is not a penetration there).
var flank_gain_frac: float = 0.0
## How much more (fraction of a full hit) the enemy gun must do to my hull than mine does to his before a flank is worth it.
var flank_deficit_frac: float = 0.0
## A hull-down enemy is flanked (levels with `flank_trigger_frac` > 0) while the share of my shots that can hit it
## ([method ShellAim.hit_chance]) is below this.
var hull_down_flank_chance: float = 0.0
var cover_reload_score: float = 0.0
var cover_hp_score: float = 0.0
var cover_search_m: float = 0.0
## How far (m) the bot looks for a low wall to hide behind while reloading or damaged (a near wall: crossing open
## ground under fire for a far one costs more than it gains); `cover_search_m` stays for the retreat.
var cover_seek_m: float = 0.0
var cover_commit_ticks: int = 0
var cover_gap_m: float = 0.0
var cover_min_extent_mult: float = 0.0
var retreat_safe_m: float = 0.0
var retreat_memory_ticks: int = 0
var retreat_step_m: float = 0.0
var finish_hp_frac: float = 0.0
var search_reach_m: float = 0.0
## A visible enemy closer than this share of `engage_range_m` makes the bot back off (0 = never).
var min_range_frac: float = 0.0
var arrive_m: float = 0.0
var reverse_arc_rad: float = 0.0
var waypoint_reach_m: float = 0.0
var steer_gain: float = 0.0
var probe_len_m: float = 0.0
var probe_angle_rad: float = 0.0
var probe_margin_m: float = 0.0
var path_clearance_m: float = 0.0
var path_check_m: float = 0.0
var bounds_inset_m: float = 0.0
var stuck_window_ticks: int = 1
var stuck_move_m: float = 0.0
var unstick_ticks: int = 1
var cover_cache_ticks: int = 1
var cover_cache_m: float = 0.0
var idle_aim_m: float = 0.0
var cover_min_thickness_m: float = 0.0
var cover_anchor_lerp: float = 0.0
var cover_trigger_range_mult: float = 0.0
var cover_arrive_mult: float = 0.0
var search_grid_div: float = 1.0
var angle_switch_gain_frac: float = 0.0
var whisker_min_throttle: float = 0.0
var brake_margin_mult: float = 0.0
var probe_speed_s: float = 0.0
var probe_push_gain: float = 0.0
var probe_slow_gain: float = 0.0
var probe_slow_min: float = 0.0
var align_full_rad: float = 0.0
var align_zero_rad: float = 0.0
var stuck_driven_throttle: float = 0.0
var stuck_driven_frac: float = 0.0
## Hull-down hold (2.6): longest trip (m) to a spot, band of the distance to the enemy as multiples of the fighting distance,
## utility score, ticks it is not taken again after the bot left it for a flank / push.
var hold_seek_m: float = 0.0
var hold_range_lo_mult: float = 0.0
var hold_range_hi_mult: float = 0.0
var hold_score: float = 0.0
## A hold spot's lines to the enemy, this far (m) to either side of the centre line too, must be clear of houses and wrecks.
var hold_sight_margin_m: float = 0.0
## The hold spot counts as reached this close (m), tighter than `arrive_m`: the hull is hidden only on the spot.
var hold_arrive_m: float = 0.0
## A hold spot must stay hidden from the enemy's pivot moved this far (m) to either side, not only from where it is believed to stand.
var hold_hide_margin_m: float = 0.0
var hold_cooldown_ticks: int = 0
## Passive-player push: utility score, share of the fighting distance it closes to, longest trip to a nearer hull-down spot, how
## much nearer to the enemy than now such a spot must be.
var push_score: float = 0.0
var push_range_mult: float = 0.0
var push_seek_m: float = 0.0
var push_gain_m: float = 0.0
## HE ammunition: the fire gate share of the gun damage (HE does splash damage on a non-penetration, so it is lower).
var he_min_fire_dmg_frac: float = 0.0
## Arcing guns: muzzle speed at or below which a gun lobs, the slower-gun factor (own reload above the enemy's x this = do not
## trade in the open), the longer hold search, the hold score of that case, how many metres a roof-hit spot counts as nearer.
var arc_gun_speed_mps: float = 0.0
var arc_open_reload_factor: float = 0.0
var arc_seek_mult: float = 0.0
var arc_hold_score: float = 0.0
var arc_roof_pref_m: float = 0.0
## Arc classes sorted by `max_speed_mps`: `{max_speed_mps, stand_m, range_lo_m, range_hi_m}`.
var arc_classes: Array[Dictionary] = []


## Builds the profile of [param level_name] (`easy` / `normal` / `hard`) from the loaded `ai/difficulty.json`
## dictionary ([code]db.ai("difficulty")[/code]); [param tick_hz] turns seconds into ticks. On a missing file, level or
## key (also a partial dictionary) `valid` stays false and `errors` names what is missing.
static func from_dict(d: Dictionary, level_name: String, tick_hz: int) -> BotProfile:
	var p := BotProfile.new()
	p.level = level_name
	if d.is_empty():
		p.errors.append("no ai/difficulty.json loaded")
		return p
	var levels: Variant = d.get("levels")
	var brain: Variant = d.get("brain")
	if not (levels is Dictionary) or not (brain is Dictionary) or not (levels as Dictionary).has(level_name) \
			or not ((levels as Dictionary)[level_name] is Dictionary):
		p.errors.append("ai/difficulty.json has no brain block or no level '%s'" % level_name)
		return p
	var lv: Dictionary = levels[level_name]
	var b: Dictionary = brain
	var where := "levels." + level_name
	var hz := float(tick_hz)
	p.think_interval_ticks = maxi(1, int(p._num(lv, "think_interval_ticks", where)))
	p.reaction_ticks = maxi(0, int(p._num(lv, "reaction_ticks", where)))
	p.aim_error_rad = deg_to_rad(p._num(lv, "aim_error_deg", where))
	p.lead_accuracy = p._num(lv, "lead_accuracy", where)
	p.angling_skill = p._num(lv, "angling_skill", where)
	p.max_angle_rad = deg_to_rad(p._num(lv, "max_angle_deg", where))
	p.retreat_hp_frac = p._num(lv, "retreat_hp_frac", where)
	p.engage_range_m = p._num(lv, "engage_range_m", where)
	p.fire_range_m = p._num(lv, "fire_range_m", where)
	p.max_bloom_rad = deg_to_rad(p._num(lv, "max_bloom_deg", where))
	p.bloom_patience_ticks = int(p._num(lv, "bloom_patience_ticks", where))
	p.fire_tolerance = p._num(lv, "fire_tolerance", where)
	p.flank_trigger_frac = p._num(lv, "flank_trigger_frac", where)
	p.cover_hp_frac = p._num(lv, "cover_hp_frac", where)
	p.cover_reload_frac = p._num(lv, "cover_reload_frac", where)
	p.hold_hp_frac = p._num(lv, "hold_hp_frac", where)
	p.passive_push_ticks = roundi(p._num(lv, "passive_push_s", where) * hz)
	p.hull_down_engage_mult = p._num(lv, "hull_down_engage_mult", where)
	p.velocity_ema = p._num(b, "velocity_ema", "brain")
	p.extrapolate_max_s = p._num(b, "extrapolate_max_s", "brain")
	p.aim_error_hold_ticks = maxi(1, int(p._num(b, "aim_error_hold_ticks", "brain")))
	p.angle_samples = maxi(1, int(p._num(b, "angle_samples", "brain")))
	p.angle_recompute_ticks = maxi(1, int(p._num(b, "angle_recompute_ticks", "brain")))
	p.angle_min_gain_frac = p._num(b, "angle_min_gain_frac", "brain")
	p.min_fire_dmg_frac = p._num(b, "min_fire_dmg_frac", "brain")
	p.fire_range_frac = p._num(b, "fire_range_frac", "brain")
	p.fire_tol_min_rad = deg_to_rad(p._num(b, "fire_tol_min_deg", "brain"))
	p.fire_tol_max_rad = deg_to_rad(p._num(b, "fire_tol_max_deg", "brain"))
	p.stop_to_fire_s = p._num(b, "stop_to_fire_s", "brain")
	p.approach_stop_frac = p._num(b, "approach_stop_frac", "brain")
	p.behaviour_hysteresis = p._num(b, "behaviour_hysteresis", "brain")
	p.flank_score = p._num(b, "flank_score", "brain")
	p.flank_radius_m = p._num(b, "flank_radius_m", "brain")
	p.flank_angle_rad = deg_to_rad(p._num(b, "flank_angle_deg", "brain"))
	p.flank_release_mult = p._num(b, "flank_release_mult", "brain")
	p.flank_gain_frac = p._num(b, "flank_gain_frac", "brain")
	p.flank_deficit_frac = p._num(b, "flank_deficit_frac", "brain")
	p.hull_down_flank_chance = p._num(b, "hull_down_flank_chance", "brain")
	p.flank_step_rad = deg_to_rad(p._num(b, "flank_step_deg", "brain"))
	p.cover_reload_score = p._num(b, "cover_reload_score", "brain")
	p.cover_hp_score = p._num(b, "cover_hp_score", "brain")
	p.cover_search_m = p._num(b, "cover_search_m", "brain")
	p.cover_seek_m = p._num(b, "cover_seek_m", "brain")
	p.cover_commit_ticks = roundi(p._num(b, "cover_commit_s", "brain") * hz)
	p.cover_gap_m = p._num(b, "cover_gap_m", "brain")
	p.cover_min_extent_mult = p._num(b, "cover_min_extent_mult", "brain")
	p.retreat_safe_m = p._num(b, "retreat_safe_m", "brain")
	p.retreat_memory_ticks = roundi(p._num(b, "retreat_memory_s", "brain") * hz)
	p.retreat_step_m = p._num(b, "retreat_step_m", "brain")
	p.finish_hp_frac = p._num(b, "finish_hp_frac", "brain")
	p.search_reach_m = p._num(b, "search_reach_m", "brain")
	p.min_range_frac = p._num(b, "min_range_frac", "brain")
	p.arrive_m = p._num(b, "arrive_m", "brain")
	p.reverse_arc_rad = deg_to_rad(p._num(b, "reverse_arc_deg", "brain"))
	p.waypoint_reach_m = p._num(b, "waypoint_reach_m", "brain")
	p.steer_gain = p._num(b, "steer_gain", "brain")
	p.probe_len_m = p._num(b, "probe_len_m", "brain")
	p.probe_angle_rad = deg_to_rad(p._num(b, "probe_angle_deg", "brain"))
	p.probe_margin_m = p._num(b, "probe_margin_m", "brain")
	p.path_clearance_m = p._num(b, "path_clearance_m", "brain")
	p.path_check_m = p._num(b, "path_check_m", "brain")
	p.bounds_inset_m = p._num(b, "bounds_inset_m", "brain")
	p.stuck_window_ticks = maxi(1, int(p._num(b, "stuck_window_ticks", "brain")))
	p.stuck_move_m = p._num(b, "stuck_move_m", "brain")
	p.unstick_ticks = maxi(1, int(p._num(b, "unstick_ticks", "brain")))
	p.cover_cache_ticks = maxi(1, int(p._num(b, "cover_cache_ticks", "brain")))
	p.cover_cache_m = p._num(b, "cover_cache_m", "brain")
	p.idle_aim_m = p._num(b, "idle_aim_m", "brain")
	p.cover_min_thickness_m = p._num(b, "cover_min_thickness_m", "brain")
	p.cover_anchor_lerp = p._num(b, "cover_anchor_lerp", "brain")
	p.cover_trigger_range_mult = p._num(b, "cover_trigger_range_mult", "brain")
	p.cover_arrive_mult = p._num(b, "cover_arrive_mult", "brain")
	p.search_grid_div = maxf(p._num(b, "search_grid_div", "brain"), 1.0e-3)
	p.angle_switch_gain_frac = p._num(b, "angle_switch_gain_frac", "brain")
	p.whisker_min_throttle = p._num(b, "whisker_min_throttle", "brain")
	p.brake_margin_mult = p._num(b, "brake_margin_mult", "brain")
	p.probe_speed_s = p._num(b, "probe_speed_s", "brain")
	p.probe_push_gain = p._num(b, "probe_push_gain", "brain")
	p.probe_slow_gain = p._num(b, "probe_slow_gain", "brain")
	p.probe_slow_min = p._num(b, "probe_slow_min", "brain")
	p.align_full_rad = deg_to_rad(p._num(b, "align_full_deg", "brain"))
	p.align_zero_rad = deg_to_rad(p._num(b, "align_zero_deg", "brain"))
	p.stuck_driven_throttle = p._num(b, "stuck_driven_throttle", "brain")
	p.stuck_driven_frac = p._num(b, "stuck_driven_frac", "brain")
	p.hold_seek_m = p._num(b, "hold_seek_m", "brain")
	p.hold_range_lo_mult = p._num(b, "hold_range_lo_mult", "brain")
	p.hold_range_hi_mult = p._num(b, "hold_range_hi_mult", "brain")
	p.hold_score = p._num(b, "hold_score", "brain")
	p.hold_sight_margin_m = p._num(b, "hold_sight_margin_m", "brain")
	p.hold_arrive_m = p._num(b, "hold_arrive_m", "brain")
	p.hold_hide_margin_m = p._num(b, "hold_hide_margin_m", "brain")
	p.hold_cooldown_ticks = roundi(p._num(b, "hold_cooldown_s", "brain") * hz)
	p.push_score = p._num(b, "push_score", "brain")
	p.push_range_mult = p._num(b, "push_range_mult", "brain")
	p.push_seek_m = p._num(b, "push_seek_m", "brain")
	p.push_gain_m = p._num(b, "push_gain_m", "brain")
	p.he_min_fire_dmg_frac = p._num(b, "he_min_fire_dmg_frac", "brain")
	p.arc_gun_speed_mps = p._num(b, "arc_gun_speed_mps", "brain")
	p.arc_open_reload_factor = p._num(b, "arc_open_reload_factor", "brain")
	p.arc_seek_mult = p._num(b, "arc_seek_mult", "brain")
	p.arc_hold_score = p._num(b, "arc_hold_score", "brain")
	p.arc_roof_pref_m = p._num(b, "arc_roof_pref_m", "brain")
	p._load_arc_classes(b.get("arc_classes"))
	p.valid = p.errors.is_empty()
	return p



func _load_arc_classes(v: Variant) -> void:
	if not (v is Dictionary) or (v as Dictionary).is_empty():
		errors.append("ai/difficulty.json: brain.arc_classes is missing or empty")
		return
	var ids: Array = (v as Dictionary).keys()
	ids.sort()
	for id: String in ids:
		var c: Variant = v[id]
		if not (c is Dictionary):
			errors.append("ai/difficulty.json: brain.arc_classes.%s is not an object" % id)
			continue
		var where := "brain.arc_classes." + id
		arc_classes.append({"id": id, "max_speed_mps": _num(c, "max_speed_mps", where), "stand_m": _num(c, "stand_m", where),
				"range_lo_m": _num(c, "range_lo_m", where), "range_hi_m": _num(c, "range_hi_m", where)})
	arc_classes.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["max_speed_mps"]) < float(y["max_speed_mps"]))


## The arc class of [param gun] (the first by `max_speed_mps` whose limit the muzzle speed is under), `{}` when the gun is
## not an arcing one (its muzzle speed is above `arc_gun_speed_mps`).
func arc_class_of(gun: GunDef) -> Dictionary:
	if gun.shell_speed_mps > arc_gun_speed_mps:
		return {}
	for c in arc_classes:
		if gun.shell_speed_mps <= float(c["max_speed_mps"]):
			return c
	return arc_classes.back() if not arc_classes.is_empty() else {}


## `d[key]` as a float; a missing or non-numeric key adds an error naming [param scope] and returns 0.
func _num(d: Dictionary, key: String, scope: String) -> float:
	var v: Variant = d.get(key)
	if v is float or v is int:
		return float(v)
	errors.append("ai/difficulty.json: %s.%s is missing or not a number" % [scope, key])
	return 0.0
