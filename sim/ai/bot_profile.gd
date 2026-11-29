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
var cover_reload_min_s: float = 0.0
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
	p.cover_reload_min_s = p._num(lv, "cover_reload_min_s", where)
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
	p.valid = p.errors.is_empty()
	return p



## `d[key]` as a float; a missing or non-numeric key adds an error naming [param scope] and returns 0.
func _num(d: Dictionary, key: String, scope: String) -> float:
	var v: Variant = d.get(key)
	if v is float or v is int:
		return float(v)
	errors.append("ai/difficulty.json: %s.%s is missing or not a number" % [scope, key])
	return 0.0
