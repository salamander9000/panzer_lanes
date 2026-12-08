class_name MatchProfile
extends RefCounted
## One difficulty level of `data/ai/match.json` merged with its shared `brain` block, as typed fields (seconds -> ticks). Keys:
## data/README.md "ai/match.json". No defaults live here: a missing file / level / top-level key leaves `valid` false and the bot stays
## inert. The keys inside `levels` and `brain` are **not** checked here: [DataDB] validates them when it loads the file (its schema is the
## contract), so build this only from `db.ai("match")`; a hand-made dictionary without them fails on the first read.

var valid: bool = false
var level: String = ""
var errors: PackedStringArray = PackedStringArray()

## Role of the n-th tank of a team, lane indices by role, goal offset ahead of the wave front by role (m), unit kinds in shooting order.
var roles_by_slot: PackedStringArray = PackedStringArray()
var lane_by_role: Dictionary = {}
var front_offset_m: Dictionary = {}
var unit_priority: PackedStringArray = PackedStringArray()
var depot_keeper_slots: Array[int] = []
var think_ticks: int = 1

# per level
var recall_hp_frac: float = 0.0
var heal_until_frac: float = 0.0
var fight_m: float = 0.0
## Shoot the lowest-hp enemy tank in range (else the nearest).
var focus_lowest: bool = false

# shared brain
var lane_lateral_m: float = 0.0
var lane_stagger_m: float = 0.0
var rally_s_m: float = 0.0
var front_rank: int = 1
var lead_early_m: float = 0.0
var lead_late_m: float = 0.0
var lead_after_ticks: int = 0
var hold_back_m: float = 0.0
var front_decay_mps: float = 0.0
var goal_arrive_m: float = 0.0
var fight_linger_ticks: int = 0
var unit_min_m: float = 0.0
var struct_stand_m: float = 0.0
var capture_gate_m: float = 0.0
var push_min_alive: int = 0
var push_advantage: int = 0
var push_commit_ticks: int = 0
var push_join_m: float = 0.0
var late_push_after_ticks: int = 0
var late_push_advantage: int = 0
var siege_after_ticks: int = 0
var siege_scan_m: float = 0.0
var siege_clear_ticks: int = 0
var siege_group_m: float = 0.0
var siege_group_min: int = 0
var push_fight_m: float = 0.0
var stall_ticks: int = 0
var via_ticks: int = 0
var via_step_m: float = 0.0
## A drive home (recall, shop trip) from farther than this to the target follows the lane path (0 = straight to the target).
var home_via_m: float = 0.0
var capture_ring_frac: float = 0.0
var recall_cooldown_ticks: int = 0
var hq_wait_ticks: int = 0
var heal_combat_ticks: int = 0
var heal_combat_block_ticks: int = 0
var kit_use_hp_frac: float = 0.0
var defend_depot_progress: float = 0.0
var defend_range_m: float = 0.0
var defend_hq_window_ticks: int = 0
var hq_guard_m: float = 0.0
var shop_trip_gap_ticks: int = 0
var shop_trip_window_ticks: int = 1
var shop_trip_clear_m: float = 0.0
var shop_save_window_s: float = 0.0
var shop_kit_min_tier: int = 0
var shop_idle_slots: int = 1
var aim_error_scale: float = 0.0
var shop_arrive_m: float = 0.0
var depot_hold_frac: float = 0.0
var engage_side_frac: float = 0.0
var struct_min_dmg_frac: float = 0.0
var soft_range_m: float = 0.0
var soft_margin_m: float = 0.0
var hq_guard_radius_m: float = 0.0
var unit_backoff_m: float = 0.0
var ring_stagger_frac: float = 0.0
var stall_move_m: float = 0.0
var stall_sample_m: float = 1.0
var stall_goal_margin_m: float = 0.0
var stall_on_road_m: float = 0.0
var stall_spawn_m: float = 0.0
var view_enemy_ticks: int = 1
var view_unit_ticks: int = 1
var view_jump_m: float = 0.0
# artillery reactions (optional keys: absent = inert; the defaults below are the "off" values, not tuning)
## An enemy ground-aimed shell ending within this (m) of the bot makes it leave; 0 = no leave / keep-out reaction.
var arty_near_m: float = 0.0
var arty_leave_m: float = 0.0
## The keep-out circle (m) round an impact and the distance from it at which a leave ends.
var arty_avoid_radius_m: float = 0.0
var arty_leave_max_ticks: int = 0
var arty_avoid_ticks: int = 0
## How many of the newest impacts are remembered.
var arty_keep_n: int = 1
## Tank roles that hunt a revealed deployed gun; empty = no hunting.
var arty_hunt_roles: PackedStringArray = PackedStringArray()
var arty_hunt_max_ticks: int = 0
var arty_hunt_arrive_m: float = 0.0
# the front line (lanes_03 v2, optional keys, absent = the "off" values below: every front pillbox counts as inner, no defence of one)
## A front pillbox within this distance (m) of a lane path is a lane gate (taken first, on the bot's own lane first); farther = an inner gate.
var gate_lane_m: float = 0.0
## An own front pillbox that lost hp within this many ticks calls defenders (0 = no defence of front pillboxes).
var gate_defend_window_ticks: int = 0
## Bots within this distance (m) of the pillbox defend it, while an enemy tank is within `gate_defend_enemy_m` of it.
var gate_defend_range_m: float = 0.0
var gate_defend_enemy_m: float = 0.0
## Defenders stand this far (m) behind the pillbox, on the side of the own HQ.
var gate_defend_back_m: float = 0.0
## The group siege ([GateSiege]); `gate_group_min` 0 = off (no group siege, bots siege alone by the wave rule).
## Bots whose guns hurt the pillbox needed to start one.
var gate_group_min: int = 0
## The staging point lies on the lane at least this far (m) from the pillbox (out of its range).
var gate_stage_m: float = 0.0
## The gather lasts at most this many ticks (it ends earlier when every member stands at the staging point).
var gate_gather_ticks: int = 0
## Only bots within this distance (m) of the staging point join.
var gate_group_range_m: float = 0.0
## A member counts as arrived within this distance (m) of the staging point.
var gate_gather_arrive_m: float = 0.0
## While sieging, an armed enemy wave vehicle within this distance (m) is shot before the pillbox.
var gate_threat_m: float = 0.0


## The profile of [param level] from [param d] (`db.ai("match")`), [param tick_hz] turns seconds into ticks. Invalid (with `errors`) when
## the file is empty or the level / a key is missing.
static func from_dict(d: Dictionary, p_level: String, tick_hz: int) -> MatchProfile:
	var p := MatchProfile.new()
	p.level = p_level
	if d.is_empty():
		p.errors.append("data/ai/match.json is missing")
		return p
	var levels: Variant = d.get("levels")
	var brain: Variant = d.get("brain")
	if not (levels is Dictionary) or not (brain is Dictionary) or not (levels as Dictionary).has(p_level):
		p.errors.append("ai/match.json has no level '%s' (or no brain block)" % p_level)
		return p
	var hz := float(tick_hz)
	var lv: Dictionary = levels[p_level]
	var b: Dictionary = brain
	for key: String in ["roles_by_slot", "lane_by_role", "front_offset_m", "unit_priority", "think_s"]:
		if not d.has(key):
			p.errors.append("ai/match.json: missing key '%s'" % key)
	if not p.errors.is_empty():
		return p
	for r: Variant in d["roles_by_slot"]:
		p.roles_by_slot.append(str(r))
	p.lane_by_role = (d["lane_by_role"] as Dictionary).duplicate(true)
	p.front_offset_m = (d["front_offset_m"] as Dictionary).duplicate(true)
	for k: Variant in d["unit_priority"]:
		p.unit_priority.append(str(k))
	for k: Variant in d.get("depot_keeper_slots", []):
		p.depot_keeper_slots.append(int(k))
	p.think_ticks = maxi(roundi(float(d["think_s"]) * hz), 1)
	p.recall_hp_frac = float(lv["recall_hp_frac"])
	p.heal_until_frac = float(lv["heal_until_frac"])
	p.fight_m = float(lv["fight_m"])
	p.focus_lowest = bool(lv["focus_lowest"])
	p.lane_lateral_m = float(b["lane_lateral_m"])
	p.lane_stagger_m = float(b["lane_stagger_m"])
	p.rally_s_m = float(b["rally_s_m"])
	p.front_rank = maxi(int(b["front_rank"]), 1)
	p.lead_early_m = float(b["lead_early_m"])
	p.lead_late_m = float(b["lead_late_m"])
	p.lead_after_ticks = roundi(float(b["lead_after_s"]) * hz)
	p.hold_back_m = float(b["hold_back_m"])
	p.front_decay_mps = float(b["front_decay_mps"])
	p.goal_arrive_m = float(b["goal_arrive_m"])
	p.fight_linger_ticks = roundi(float(b["fight_linger_s"]) * hz)
	p.unit_min_m = float(b["unit_min_m"])
	p.struct_stand_m = float(b["struct_stand_m"])
	p.capture_gate_m = float(b["capture_gate_m"])
	p.push_min_alive = int(b["push_min_alive"])
	p.push_advantage = int(b["push_advantage"])
	p.push_commit_ticks = roundi(float(b["push_commit_s"]) * hz)
	p.push_join_m = float(b["push_join_m"])
	p.late_push_after_ticks = roundi(float(b["late_push_after_s"]) * hz)
	p.late_push_advantage = int(b["late_push_advantage"])
	p.siege_after_ticks = roundi(float(b["siege_after_s"]) * hz)
	p.siege_scan_m = float(b["siege_scan_m"])
	p.siege_clear_ticks = roundi(float(b["siege_clear_s"]) * hz)
	p.siege_group_m = float(b["siege_group_m"])
	p.siege_group_min = int(b["siege_group_min"])
	p.push_fight_m = float(b["push_fight_m"])
	p.stall_ticks = roundi(float(b["stall_s"]) * hz)
	p.via_ticks = roundi(float(b["via_s"]) * hz)
	p.via_step_m = float(b["via_step_m"])
	p.home_via_m = float(b.get("home_via_m", 0.0))
	p.capture_ring_frac = float(b["capture_ring_frac"])
	p.recall_cooldown_ticks = roundi(float(b["recall_cooldown_s"]) * hz)
	p.hq_wait_ticks = roundi(float(b["hq_wait_s"]) * hz)
	p.heal_combat_ticks = roundi(float(b["heal_combat_s"]) * hz)
	p.heal_combat_block_ticks = roundi(float(b["heal_combat_block_s"]) * hz)
	p.kit_use_hp_frac = float(b["kit_use_hp_frac"])
	p.defend_depot_progress = float(b["defend_depot_progress"])
	p.defend_range_m = float(b["defend_range_m"])
	p.defend_hq_window_ticks = roundi(float(b["defend_hq_window_s"]) * hz)
	p.hq_guard_m = float(b["hq_guard_m"])
	p.shop_trip_gap_ticks = roundi(float(b["shop_trip_gap_s"]) * hz)
	p.shop_trip_window_ticks = maxi(roundi(float(b["shop_trip_window_s"]) * hz), 1)
	p.shop_trip_clear_m = float(b["shop_trip_clear_m"])
	p.shop_save_window_s = float(b["shop_save_window_s"])
	p.shop_kit_min_tier = int(b["shop_kit_min_tier"])
	p.shop_idle_slots = maxi(int(b["shop_idle_slots"]), 1)
	p.aim_error_scale = float(b["aim_error_scale"])
	p.shop_arrive_m = float(b["shop_arrive_m"])
	p.depot_hold_frac = float(b["depot_hold_frac"])
	p.engage_side_frac = float(b["engage_side_frac"])
	p.struct_min_dmg_frac = float(b["struct_min_dmg_frac"])
	p.soft_range_m = float(b["soft_range_m"])
	p.soft_margin_m = float(b["soft_margin_m"])
	p.hq_guard_radius_m = float(b["hq_guard_radius_m"])
	p.unit_backoff_m = float(b["unit_backoff_m"])
	p.ring_stagger_frac = float(b["ring_stagger_frac"])
	p.stall_move_m = float(b["stall_move_m"])
	p.stall_sample_m = maxf(float(b["stall_sample_m"]), 0.1)
	p.stall_goal_margin_m = float(b["stall_goal_margin_m"])
	p.stall_on_road_m = float(b["stall_on_road_m"])
	p.stall_spawn_m = float(b["stall_spawn_m"])
	p.view_enemy_ticks = maxi(int(b["view_enemy_ticks"]), 1)
	p.view_unit_ticks = maxi(int(b["view_unit_ticks"]), 1)
	p.view_jump_m = float(b["view_jump_m"])
	p.arty_near_m = float(b.get("arty_near_m", 0.0))
	p.arty_leave_m = float(b.get("arty_leave_m", 0.0))
	p.arty_avoid_radius_m = float(b.get("arty_avoid_radius_m", 0.0))
	p.arty_leave_max_ticks = roundi(float(b.get("arty_leave_max_s", 0.0)) * hz)
	p.arty_avoid_ticks = roundi(float(b.get("arty_avoid_s", 0.0)) * hz)
	p.arty_keep_n = maxi(int(b.get("arty_keep_n", 1)), 1)
	for r: Variant in b.get("arty_hunt_roles", []):
		p.arty_hunt_roles.append(str(r))
	p.arty_hunt_max_ticks = roundi(float(b.get("arty_hunt_max_s", 0.0)) * hz)
	p.arty_hunt_arrive_m = float(b.get("arty_hunt_arrive_m", 0.0))
	p.gate_lane_m = float(b.get("gate_lane_m", 0.0))
	p.gate_defend_window_ticks = roundi(float(b.get("gate_defend_window_s", 0.0)) * hz)
	p.gate_defend_range_m = float(b.get("gate_defend_range_m", 0.0))
	p.gate_defend_enemy_m = float(b.get("gate_defend_enemy_m", 0.0))
	p.gate_defend_back_m = float(b.get("gate_defend_back_m", 0.0))
	p.gate_group_min = int(b.get("gate_group_min", 0))
	p.gate_stage_m = float(b.get("gate_stage_m", 0.0))
	p.gate_gather_ticks = roundi(float(b.get("gate_gather_s", 0.0)) * hz)
	p.gate_group_range_m = float(b.get("gate_group_range_m", 0.0))
	p.gate_gather_arrive_m = float(b.get("gate_gather_arrive_m", 0.0))
	p.gate_threat_m = float(b.get("gate_threat_m", 0.0))
	p.valid = true
	return p


## The role of the [param slot]-th tank of a team: `roles_by_slot[slot]`, the list wrapping round for a bigger team.
func role_of_slot(slot: int) -> String:
	return roles_by_slot[slot % roles_by_slot.size()] if not roles_by_slot.is_empty() else "medium"


## The lane (index into [param lane_count] lanes) of the [param n]-th bot of [param role] (0-based) in a team.
func lane_for(role: String, n: int, lane_count: int) -> int:
	var lanes: Array = lane_by_role.get(role, [0])
	if lanes.is_empty() or lane_count <= 0:
		return 0
	return int(lanes[n % lanes.size()]) % lane_count
