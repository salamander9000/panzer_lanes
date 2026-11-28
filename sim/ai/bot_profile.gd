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
var max_bloom_rad: float = 0.0
var bloom_patience_ticks: int = 0
var fire_tolerance: float = 0.0
var flank_trigger_frac: float = 0.0
var cover_hp_frac: float = 0.0
var cover_reload_min_s: float = 0.0

# shared brain
var velocity_ema: float = 0.0
var extrapolate_max_s: float = 0.0
var aim_error_hold_ticks: int = 1
var angle_samples: int = 1
var angle_recompute_ticks: int = 1
var angle_min_gain_frac: float = 0.0
var aim_retarget_gain_frac: float = 0.0
var hull_aim_offset_frac: float = 0.0
var min_fire_dmg_frac: float = 0.0
var fire_range_frac: float = 0.0
var fire_tol_min_rad: float = 0.0
var fire_tol_max_rad: float = 0.0
var stop_to_fire_s: float = 0.0
var approach_stop_frac: float = 0.0
var behaviour_hysteresis: float = 0.0
var flank_score: float = 0.0
var flank_radius_m: float = 0.0
var flank_angle_rad: float = 0.0
var flank_release_mult: float = 0.0
var cover_reload_score: float = 0.0
var cover_hp_score: float = 0.0
var cover_search_m: float = 0.0
var cover_commit_ticks: int = 0
var cover_gap_m: float = 0.0
var cover_min_extent_mult: float = 0.0
var retreat_safe_m: float = 0.0
var retreat_memory_ticks: int = 0
var retreat_step_m: float = 0.0
var finish_hp_frac: float = 0.0
var search_reach_m: float = 0.0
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


## Builds the profile of [param level_name] (`easy` / `normal` / `hard`) from the loaded `ai/difficulty.json`
## dictionary ([code]db.ai("difficulty")[/code]); [param tick_hz] turns seconds into ticks. On a missing file, level or
## key `valid` stays false and `errors` says why.
static func from_dict(d: Dictionary, level_name: String, tick_hz: int) -> BotProfile:
	var p := BotProfile.new()
	p.level = level_name
	if d.is_empty():
		p.errors.append("no ai/difficulty.json loaded")
		return p
	var levels: Variant = d.get("levels")
	var brain: Variant = d.get("brain")
	if not (levels is Dictionary) or not (brain is Dictionary) or not (levels as Dictionary).has(level_name):
		p.errors.append("ai/difficulty.json has no brain block or no level '%s'" % level_name)
		return p
	var lv: Dictionary = levels[level_name]
	var b: Dictionary = brain
	var hz := float(tick_hz)
	p.think_interval_ticks = maxi(1, int(lv["think_interval_ticks"]))
	p.reaction_ticks = maxi(0, int(lv["reaction_ticks"]))
	p.aim_error_rad = deg_to_rad(float(lv["aim_error_deg"]))
	p.lead_accuracy = float(lv["lead_accuracy"])
	p.angling_skill = float(lv["angling_skill"])
	p.max_angle_rad = deg_to_rad(float(lv["max_angle_deg"]))
	p.retreat_hp_frac = float(lv["retreat_hp_frac"])
	p.engage_range_m = float(lv["engage_range_m"])
	p.max_bloom_rad = deg_to_rad(float(lv["max_bloom_deg"]))
	p.bloom_patience_ticks = int(lv["bloom_patience_ticks"])
	p.fire_tolerance = float(lv["fire_tolerance"])
	p.flank_trigger_frac = float(lv["flank_trigger_frac"])
	p.cover_hp_frac = float(lv["cover_hp_frac"])
	p.cover_reload_min_s = float(lv["cover_reload_min_s"])
	p.velocity_ema = float(b["velocity_ema"])
	p.extrapolate_max_s = float(b["extrapolate_max_s"])
	p.aim_error_hold_ticks = maxi(1, int(b["aim_error_hold_ticks"]))
	p.angle_samples = maxi(1, int(b["angle_samples"]))
	p.angle_recompute_ticks = maxi(1, int(b["angle_recompute_ticks"]))
	p.angle_min_gain_frac = float(b["angle_min_gain_frac"])
	p.aim_retarget_gain_frac = float(b["aim_retarget_gain_frac"])
	p.hull_aim_offset_frac = float(b["hull_aim_offset_frac"])
	p.min_fire_dmg_frac = float(b["min_fire_dmg_frac"])
	p.fire_range_frac = float(b["fire_range_frac"])
	p.fire_tol_min_rad = deg_to_rad(float(b["fire_tol_min_deg"]))
	p.fire_tol_max_rad = deg_to_rad(float(b["fire_tol_max_deg"]))
	p.stop_to_fire_s = float(b["stop_to_fire_s"])
	p.approach_stop_frac = float(b["approach_stop_frac"])
	p.behaviour_hysteresis = float(b["behaviour_hysteresis"])
	p.flank_score = float(b["flank_score"])
	p.flank_radius_m = float(b["flank_radius_m"])
	p.flank_angle_rad = deg_to_rad(float(b["flank_angle_deg"]))
	p.flank_release_mult = float(b["flank_release_mult"])
	p.cover_reload_score = float(b["cover_reload_score"])
	p.cover_hp_score = float(b["cover_hp_score"])
	p.cover_search_m = float(b["cover_search_m"])
	p.cover_commit_ticks = roundi(float(b["cover_commit_s"]) * hz)
	p.cover_gap_m = float(b["cover_gap_m"])
	p.cover_min_extent_mult = float(b["cover_min_extent_mult"])
	p.retreat_safe_m = float(b["retreat_safe_m"])
	p.retreat_memory_ticks = roundi(float(b["retreat_memory_s"]) * hz)
	p.retreat_step_m = float(b["retreat_step_m"])
	p.finish_hp_frac = float(b["finish_hp_frac"])
	p.search_reach_m = float(b["search_reach_m"])
	p.arrive_m = float(b["arrive_m"])
	p.reverse_arc_rad = deg_to_rad(float(b["reverse_arc_deg"]))
	p.waypoint_reach_m = float(b["waypoint_reach_m"])
	p.steer_gain = float(b["steer_gain"])
	p.probe_len_m = float(b["probe_len_m"])
	p.probe_angle_rad = deg_to_rad(float(b["probe_angle_deg"]))
	p.probe_margin_m = float(b["probe_margin_m"])
	p.path_clearance_m = float(b["path_clearance_m"])
	p.path_check_m = float(b["path_check_m"])
	p.bounds_inset_m = float(b["bounds_inset_m"])
	p.stuck_window_ticks = maxi(1, int(b["stuck_window_ticks"]))
	p.stuck_move_m = float(b["stuck_move_m"])
	p.unstick_ticks = maxi(1, int(b["unstick_ticks"]))
	# stop_to_fire_s is kept in seconds (compared with reload_left_s), the others are ticks / metres / radians
	p.valid = true
	return p
