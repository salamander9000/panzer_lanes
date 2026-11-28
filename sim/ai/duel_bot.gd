class_name DuelBot
extends RefCounted
## Deterministic bot for one tank in a duel (design/specs/ai_and_balance.md "Duel brain"). It sees what a player
## sees (its own tank; an enemy only in line of sight, acting on the sighting from `reaction_ticks` ago), and sends the
## same [TankCommand] a player would. Utility-scored behaviours every `think_interval_ticks`: engage (face the threat,
## angle the hull by the armour model, lead the shot, fire only when loaded, aimed and not pointless), flank, take
## cover behind a low wall, retreat, search. All numbers come from `data/ai/difficulty.json`.
##
## [codeblock]
## var bot := DuelBot.new(db, match, 1, "normal")        # seat 1 plays at "normal"; "easy" | "normal" | "hard"
## for i in 5400:
##     var cmds := {0: bot0.command_for_tick(match), 1: bot.command_for_tick(match)}   # BEFORE match.step
##     match.step(cmds)
## [/codeblock]
##
## Deterministic: its own [RandomNumberGenerator] is seeded from the match seed and the seat id; same match, same
## seed, same command stream. Works for any seat; with several enemies it threatens the nearest one it has seen.

const ENGAGE := &"engage"
const FLANK := &"flank"
const COVER := &"cover"
const RETREAT := &"retreat"
const SEARCH := &"search"

## Ammunition the bot reasons with (the sim fires the gun's default round, `ap`; there is no ammo choice yet).
const AMMO_KIND := "ap"
## Length (m) of the ray cast from the enemy through a wall when looking for cover: structural, only has to be longer
## than any map.
const COVER_RAY_M: float = 200.0
## Index of the turret aim point in [method _aim_offsets]; 1 and 2 are the hull ends, from [constant AIM_FIRST_STRIP] on
## the hull strips beside the turret.
const AIM_TURRET: int = 0
const AIM_FIRST_STRIP: int = 3
## Narrowest half width (m) accepted for a hull strip aim point: numeric safety for tanks whose turret is almost as wide
## as the hull.
const MIN_STRIP_HALF_M: float = 0.1

## Why the bot is not firing right now (`ok` when it asks to fire): `no_target`, `hidden`, `reload`, `range`, `aim`,
## `bloom`, `line` (high obstacle in the way), `result` (ricochet / pointless chip / hull behind low cover).
var fire_block: StringName = &"no_target"
## Behaviour chosen at the last think: `engage`, `flank`, `cover`, `retreat` or `search`.
var last_behaviour: StringName = SEARCH
## Ticks spent per behaviour (for metrics).
var behaviour_ticks: Dictionary = {ENGAGE: 0, FLANK: 0, COVER: 0, RETREAT: 0, SEARCH: 0}
## Ticks with a command that asked to fire (the sim fires it when loaded, which the bot makes sure of).
var shots_commanded: int = 0
## The aim point sent in the last command.
var aim_point: Vector2 = Vector2.ZERO
## Id of the enemy tank it is working against, -1 = none seen yet.
var target_id: int = -1
## Hull angle (rad, relative to square-on toward the enemy) the bot is trying to hold, already scaled by its skill.
var angle_offset: float = 0.0
var errors: PackedStringArray = PackedStringArray()
var profile: BotProfile = null
var seat_id: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _nav: BotNav = null
var _driver: BotDriver = null
var _tracks: Array[BotTrack] = []
var _target: BotTrack = null
var _high: Array[ConvexPoly] = []
var _low: Array[ConvexPoly] = []
var _none: Array[ConvexPoly] = []
## Scratch tank standing in for this bot in the armour queries (position, heading and turret yaw are overwritten by
## `_prepare_self_ghost` and `_worst_damage` before every query; nothing else reads it).
var _self_ghost: TankState = null
var _search_points: Array[Vector2] = []
var _search_idx: int = 0
var _pursued: bool = false
var _next_think: int = 0
var _next_angle: int = 0
var _cover_commit_until: int = 0
var _aim_off: Vector2 = Vector2.ZERO
var _aim_half_w: float = 1.0
var _best_frac: float = 1.0
var _aim_err: float = 0.0
var _aim_err_until: int = 0
var _ready_wait: int = 0
var _cover_pos: Vector2 = Vector2.ZERO
var _cover_cache_tick: int = -1000
var _cover_cache_enemy: Vector2 = Vector2.ZERO
var _cover_cache_me: Vector2 = Vector2.ZERO
var _cover_cache_range: float = 0.0
var _cover_cache_ok: bool = false
var _est: Vector2 = Vector2.ZERO
var _dist: float = 0.0
var _started: bool = false


## [param p_level] is `easy`, `normal` or `hard` (`data/ai/difficulty.json`). With data problems `errors` is not empty
## and the bot only sends neutral commands.
func _init(db: DataDB, m: Match, p_seat_id: int, p_level: String) -> void:
	seat_id = p_seat_id
	if not m.errors.is_empty() or p_seat_id < 0 or p_seat_id >= m.state.tanks.size():
		errors.append("match has errors or seat %d does not exist" % p_seat_id)
		return
	profile = BotProfile.from_dict(db.ai("difficulty"), p_level, m.rules.tick_hz)
	if not profile.valid:
		errors.append_array(profile.errors)
		return
	_rng.seed = m.seed_value * 1000003 + p_seat_id * 7919 + 104729
	var me := m.state.tanks[p_seat_id]
	_nav = BotNav.new(m.state.map, profile)
	_driver = BotDriver.new(profile, _nav, me.def, _rng)
	for ob in m.state.map.obstacles:
		if ob.high:
			_high.append(ob.poly)
		else:
			_low.append(ob.poly)
	_self_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	for t in m.state.tanks:
		if t.team != me.team:
			_tracks.append(BotTrack.new(t, profile.reaction_ticks, profile.velocity_ema, m.rules.dt))
	_build_search_points(m, me)
	aim_point = me.pivot() + SimMath.dir(me.heading) * profile.idle_aim_m


## The command for the coming tick; call once per tick before `Match.step`.
func command_for_tick(m: Match) -> TankCommand:
	var cmd := TankCommand.new()
	cmd.aim_point = aim_point
	if profile == null or not profile.valid:
		return cmd
	var me := m.state.tanks[seat_id]
	if not me.alive:
		return cmd
	var tick := m.state.tick
	_observe(m, me, tick)
	if not _started or tick >= _next_think:
		_started = true
		_think(m, me, tick)
		_next_think = tick + profile.think_interval_ticks
	_gunnery(m, me, cmd, tick)
	var drive := _movement(me)
	drive = _driver.watch(me, tick, drive)
	cmd.throttle = drive.x
	cmd.steer = drive.y
	behaviour_ticks[last_behaviour] = int(behaviour_ticks[last_behaviour]) + 1
	return cmd


## Times the hull got stuck and backed off.
func stuck_events() -> int:
	return _driver.stuck_events if _driver != null else 0


## Hull positions where the stuck detector fired, in order (for batch diagnostics).
func stuck_positions() -> Array[Vector2]:
	return _driver.stuck_positions if _driver != null else ([] as Array[Vector2])


## Hull offset (rad) the bot would pick against [param enemy] at [param enemy_est] for the given [param me]: the one
## with the lowest worst-case damage from the enemy gun within `max_angle`, blended by `angling_skill`. For tests.
func best_angle_offset(me: TankState, enemy: TankState, enemy_est: Vector2, rules: SimRules) -> float:
	var ghost := TankState.spawn(enemy.id, enemy.team, enemy.def, enemy_est, enemy.heading)
	ghost.turret_yaw = enemy.turret_yaw
	return _pick_angle(me, ghost, enemy_est, rules)


## Worst-case damage (over the aim points an enemy could choose) the [param enemy] gun would do to [param me] if its hull
## were turned [param offset] rad away from square-on toward [param enemy_est]. Uses [method Armour.expected_vs_tank].
func damage_at_offset(me: TankState, enemy: TankState, enemy_est: Vector2, offset: float, rules: SimRules) -> float:
	var ghost := TankState.spawn(enemy.id, enemy.team, enemy.def, enemy_est, enemy.heading)
	ghost.turret_yaw = enemy.turret_yaw
	_prepare_self_ghost(me, enemy_est)
	_self_ghost.heading = SimMath.heading_of(enemy_est - me.pos)
	return _worst_damage(ghost, offset, rules, _turret_damage(ghost, rules))


# --- perception ------------------------------------------------------------------------------------------------

func _observe(m: Match, me: TankState, tick: int) -> void:
	for tr in _tracks:
		var e := m.state.tanks[tr.enemy_id]
		var s := BotTrack.Sighting.new()
		s.tick = tick
		# a wreck (or a tank back in the fight) is only news while it is in sight: the bot cannot know otherwise
		var in_sight := _can_see(me, e, m.state.wrecks)
		if in_sight:
			tr.alive = e.alive
		if e.alive and in_sight:
			s.visible = true
			s.pos = e.pos
			s.heading = e.heading
			s.turret_yaw = e.turret_yaw
			s.hp_frac = float(e.hp) / float(e.max_hp)
		tr.record(s)


## Line of sight from the turret pivot to the enemy's pivot, hull centre or a hull corner: no high obstacle or wreck
## in between (a dead enemy's own wreck does not hide it). Low obstacles do not block it.
func _can_see(me: TankState, e: TankState, all_wrecks: Array[WreckState]) -> bool:
	var wrecks := all_wrecks
	if not e.alive:
		wrecks = []
		for w in all_wrecks:
			if w.tank_id != e.id:
				wrecks.append(w)
	var from := me.pivot()
	if not BotLos.segment_blocked(from, e.pivot(), _high, wrecks):
		return true
	if not BotLos.segment_blocked(from, e.pos, _high, wrecks):
		return true
	for c in e.hull_obb().corners():
		if not BotLos.segment_blocked(from, c, _high, wrecks):
			return true
	return false


# --- the brain -------------------------------------------------------------------------------------------------

func _think(m: Match, me: TankState, tick: int) -> void:
	var p := profile
	_target = null
	var best_d := INF
	for tr in _tracks:
		if tr.alive and tr.last_seen != null:
			var d := me.pos.distance_squared_to(tr.last_seen.pos)
			if d < best_d:
				best_d = d
				_target = tr
	target_id = _target.enemy_id if _target != null else -1
	if _target == null:
		_search_think(me)
		return
	_target.update_ghost(tick, p.extrapolate_max_s)
	_est = _target.ghost.pos
	var ghost := _target.ghost
	var hpf := float(me.hp) / float(me.max_hp)
	var age := tick - _target.last_seen.tick
	if _target.visible_delayed:
		_pursued = false
		_update_aim_choice(m, me, ghost)
		if p.angling_skill > 0.0 and tick >= _next_angle:
			_next_angle = tick + p.angle_recompute_ticks
			angle_offset = _pick_angle(me, ghost, _est, m.rules)
	else:
		angle_offset = 0.0
	# retreat first: hurt, the enemy not almost dead, and recently seen
	if hpf < p.retreat_hp_frac and _target.last_seen.hp_frac >= p.finish_hp_frac and age <= p.retreat_memory_ticks:
		last_behaviour = RETREAT
		_retreat_goal(m, me)
		return
	if not _target.visible_delayed:
		_search_think(me)
		return
	var dist := me.pos.distance_to(_est)
	var cur := last_behaviour
	var s_engage := 1.0
	var s_flank := 0.0
	var s_cover := 0.0
	if p.flank_trigger_frac > 0.0:
		var trigger := p.flank_trigger_frac * (p.flank_release_mult if cur == FLANK else 1.0)
		if _best_frac < trigger:
			s_flank = p.flank_score
	var wants_reload := me.reload_left_s >= p.cover_reload_min_s
	var wants_hp := hpf < p.cover_hp_frac
	if cur == COVER and tick < _cover_commit_until and me.pos.distance_to(_cover_pos) > p.arrive_m * p.cover_arrive_mult:
		s_cover = INF   # on the way: finish the move
	elif (wants_reload or wants_hp) and dist <= p.engage_range_m * p.cover_trigger_range_mult:
		if _find_cover(m, me, _est, p.cover_search_m):
			s_cover = (p.cover_reload_score if wants_reload else 0.0) + (p.cover_hp_score if wants_hp else 0.0)
			if cur == COVER:
				s_cover += p.behaviour_hysteresis
	var next := ENGAGE
	var best := s_engage
	if s_flank > best:
		best = s_flank
		next = FLANK
	if s_cover > best:
		next = COVER
	if next == COVER and cur != COVER:
		_cover_commit_until = tick + p.cover_commit_ticks
	last_behaviour = next
	match next:
		ENGAGE:
			var back := (me.pos - _est).normalized()
			_driver.set_goal(me, _est + back * p.engage_range_m * p.approach_stop_frac)
		FLANK:
			_driver.set_goal(me, _flank_point(me, ghost))
		COVER:
			_driver.set_goal(me, _cover_pos)


func _search_think(me: TankState) -> void:
	last_behaviour = SEARCH
	angle_offset = 0.0
	var goal := Vector2.ZERO
	if _target != null and _target.last_seen != null and not _pursued:
		goal = _target.ghost.pos
		if me.pos.distance_to(goal) <= profile.search_reach_m:
			_pursued = true
	if _target == null or _pursued or _target.last_seen == null:
		if _search_points.is_empty():
			return
		goal = _search_points[_search_idx]
		if me.pos.distance_to(goal) <= profile.search_reach_m:
			_search_idx = (_search_idx + 1) % _search_points.size()
			goal = _search_points[_search_idx]
	_driver.set_goal(me, goal)


func _retreat_goal(m: Match, me: TankState) -> void:
	var p := profile
	if me.pos.distance_to(_est) > p.retreat_safe_m:
		_driver.set_goal(me, me.pos)
	elif _find_cover(m, me, _est, p.cover_search_m):
		_driver.set_goal(me, _cover_pos)
	else:
		_driver.set_goal(me, me.pos + (me.pos - _est).normalized() * p.retreat_step_m)


## A point at the enemy's side or rear (`flank_angle_deg` off its heading, `flank_radius_m` away): the free one of the
## two sides that is closer to the bot.
func _flank_point(me: TankState, enemy: TankState) -> Vector2:
	var p := profile
	var a := enemy.pos + SimMath.dir(enemy.heading + p.flank_angle_rad) * p.flank_radius_m
	var b := enemy.pos + SimMath.dir(enemy.heading - p.flank_angle_rad) * p.flank_radius_m
	var a_free := _nav.point_free(a)
	var b_free := _nav.point_free(b)
	if a_free and not b_free:
		return a
	if b_free and not a_free:
		return b
	return a if me.pos.distance_squared_to(a) <= me.pos.distance_squared_to(b) else b


## Looks for a spot just behind a low obstacle on the side away from [param enemy_pos] (the hull within the sim's
## low-cover distance of the wall). Sets `_cover_pos`; false when none within [param max_dist] is usable.
func _find_cover(m: Match, me: TankState, enemy_pos: Vector2, max_dist: float) -> bool:
	# the answer only changes when somebody has moved a few metres: reuse it for a while
	var p := profile
	if m.state.tick - _cover_cache_tick < p.cover_cache_ticks and enemy_pos.distance_to(_cover_cache_enemy) < p.cover_cache_m \
			and me.pos.distance_to(_cover_cache_me) < p.cover_cache_m and max_dist == _cover_cache_range:
		return _cover_cache_ok
	_cover_cache_tick = m.state.tick
	_cover_cache_enemy = enemy_pos
	_cover_cache_me = me.pos
	_cover_cache_range = max_dist
	_cover_cache_ok = _search_cover(me, enemy_pos, max_dist)
	return _cover_cache_ok


func _search_cover(me: TankState, enemy_pos: Vector2, max_dist: float) -> bool:
	var p := profile
	var best := INF
	var half_len := me.def.hull_length_m * 0.5
	for poly in _low:
		var anchors: Array[Vector2] = [poly.centroid]
		for v in poly.points:
			anchors.append(v.lerp(poly.centroid, p.cover_anchor_lerp))
		for q in anchors:
			var dir := q - enemy_pos
			var anchor_dist := dir.length()
			if anchor_dist < 1.0:   # the enemy stands on the anchor: no direction (numeric safety)
				continue
			dir /= anchor_dist
			var far := enemy_pos + dir * (anchor_dist + COVER_RAY_M)
			var r := Sweep.segment_vs_poly(enemy_pos, far, poly)
			if not r["hit"]:
				continue
			var span := far.distance_to(enemy_pos)
			if (float(r["t_out"]) - float(r["t_in"])) * span < p.cover_min_thickness_m:
				continue
			var spot := enemy_pos + dir * (float(r["t_out"]) * span + half_len + p.cover_gap_m)
			if not _nav.point_free(spot):
				continue
			var d := me.pos.distance_to(spot)
			if d > max_dist or d >= best:
				continue
			var perp := Vector2(-dir.y, dir.x)
			var lo := INF
			var hi := -INF
			for v in poly.points:
				var pr := perp.dot(v)
				lo = minf(lo, pr)
				hi = maxf(hi, pr)
			if hi - lo < me.def.hull_width_m * p.cover_min_extent_mult:
				continue
			best = d
			_cover_pos = spot
	return best < INF


# --- aiming and firing -----------------------------------------------------------------------------------------

## Points a shooter can aim at, as offsets (forward, right) in metres from the hull centre of [param def]'s tank:
## the turret, a spot toward each end of the hull (to hit hull plates seen from the side), and the strips of hull
## beside the turret at the end facing the shooter ([param from_front]: the shooter is ahead of the tank).
func _aim_offsets(def: TankDef, from_front: bool) -> Array[Vector2]:
	var reach := def.hull_length_m * profile.hull_aim_offset_frac
	var end := reach if from_front else -reach
	var out: Array[Vector2] = [Vector2(def.pivot_offset_m, 0.0), Vector2(reach, 0.0), Vector2(-reach, 0.0)]
	if def.has_turret:
		# centre of the hull strip beside the turret: halfway between the turret edge and the hull edge (geometry)
		var strip := (def.hull_width_m + def.turret_width_m) * 0.25
		out.append(Vector2(end, strip))
		out.append(Vector2(end, -strip))
	return out


## Half width (m) of the target the aim point number [param index] of [method _aim_offsets] must hit: the turret, a hull
## strip beside it (half of the strip's width, at least [constant MIN_STRIP_HALF_M]) or the hull.
func _aim_half_width(def: TankDef, index: int) -> float:
	if def.has_turret and index >= AIM_FIRST_STRIP:
		return maxf((def.hull_width_m - def.turret_width_m) * 0.25, MIN_STRIP_HALF_M)
	if def.has_turret and index == AIM_TURRET:
		return def.turret_width_m * 0.5
	return def.hull_width_m * 0.5


## True when [param shooter_pos] is in front of the tank (its forward half-plane).
func _shooter_in_front(target: TankState, shooter_pos: Vector2) -> bool:
	return SimMath.dir(target.heading).dot(shooter_pos - target.pos) >= 0.0


## Expected result of firing from [param shooter_pos] at the offset [param off] (forward, right) from the target's hull
## centre: `{dmg, result, part}`; `dmg` is 0 on a miss, a ricochet or a hull hit hidden behind low cover ([param lows]).
func _evaluate(shooter_pos: Vector2, target: TankState, off: Vector2, rules: SimRules, gun: GunDef,
		lows: Array[ConvexPoly]) -> Dictionary:
	var aim_at := target.pos + SimMath.dir(target.heading) * off.x + SimMath.right(target.heading) * off.y
	var e := Armour.expected_vs_tank(gun, shooter_pos, target, rules.armour, AMMO_KIND, aim_at)
	if not e["hit"]:
		return {"dmg": 0.0, "result": "miss", "part": ""}
	var dmg := float(e["damage"])
	var result: String = e["result"]
	if e["part"] == "hull" and BotLos.low_cover_blocks(shooter_pos, e["point"], lows, rules.low_cover_m):
		dmg = 0.0
		result = "covered"
	return {"dmg": dmg, "result": result, "part": e["part"]}


## Picks the aim point on the believed enemy: the turret unless another point is clearly better (e.g. the turret is
## the stronger plate), and records the best damage fraction available (flank trigger).
func _update_aim_choice(m: Match, me: TankState, ghost: TankState) -> void:
	var gun := me.def.gun
	var base := gun.base_damage()
	var shooter := me.pivot()
	var offsets := _aim_offsets(ghost.def, _shooter_in_front(ghost, shooter))
	var turret_dmg := float(_evaluate(shooter, ghost, offsets[AIM_TURRET], m.rules, gun, _low)["dmg"])
	var best_dmg := turret_dmg
	var pick := 0
	var top := turret_dmg + profile.aim_retarget_gain_frac * base
	# nothing can beat a turret hit that already does nearly full damage: skip the other points
	if top < base:
		for i in range(1, offsets.size()):
			var dmg := float(_evaluate(shooter, ghost, offsets[i], m.rules, gun, _low)["dmg"])
			best_dmg = maxf(best_dmg, dmg)
			if dmg > top:
				top = dmg
				pick = i
	_best_frac = best_dmg / base
	_aim_off = offsets[pick]
	_aim_half_w = _aim_half_width(ghost.def, pick)


func _prepare_self_ghost(me: TankState, enemy_est: Vector2) -> void:
	_self_ghost.pos = me.pos
	_self_ghost.turret_yaw = SimMath.heading_of(enemy_est - me.pos)


## Worst damage over the hull aim points of the enemy against my ghost turned [param offset] off square-on (at least
## [param floor], the turret's damage, which the hull angle does not change).
func _worst_damage(enemy_ghost: TankState, offset: float, rules: SimRules, floor_dmg: float) -> float:
	var bearing := SimMath.heading_of(_self_ghost.pos - enemy_ghost.pos)   # enemy -> me
	# my square-on heading faces the enemy: bearing + PI
	_self_ghost.heading = SimMath.wrap_angle(bearing + PI + offset)
	var gun := enemy_ghost.def.gun
	var worst := floor_dmg
	var shooter := enemy_ghost.pivot()
	var offsets := _aim_offsets(_self_ghost.def, _shooter_in_front(_self_ghost, shooter))
	for i in range(1, offsets.size()):
		worst = maxf(worst, float(_evaluate(shooter, _self_ghost, offsets[i], rules, gun, _none)["dmg"]))
	return worst


## Damage of the enemy gun on my turret from where it stands (independent of the hull angle).
func _turret_damage(enemy_ghost: TankState, rules: SimRules) -> float:
	var shooter := enemy_ghost.pivot()
	var offsets := _aim_offsets(_self_ghost.def, _shooter_in_front(_self_ghost, shooter))
	return float(_evaluate(shooter, _self_ghost, offsets[AIM_TURRET], rules, enemy_ghost.def.gun, _none)["dmg"])


## The hull offset with the lowest worst-case enemy damage within `max_angle` (smaller angles and the current side win
## ties), only when it gains `angle_min_gain_frac` over square-on; scaled by `angling_skill`.
func _pick_angle(me: TankState, ghost: TankState, enemy_est: Vector2, rules: SimRules) -> float:
	var p := profile
	if p.angling_skill <= 0.0 or p.max_angle_rad <= 0.0:
		return 0.0
	_prepare_self_ghost(me, enemy_est)
	_self_ghost.heading = SimMath.heading_of(enemy_est - me.pos)
	var floor_dmg := _turret_damage(ghost, rules)
	var min_gain := p.angle_min_gain_frac * ghost.def.gun.base_damage()
	var d0 := _worst_damage(ghost, 0.0, rules, floor_dmg)
	if d0 - floor_dmg < min_gain:
		return 0.0   # the turret is the weak point: no hull angle can help
	var best_phi := 0.0
	var best_d := d0
	var switch_gain := p.angle_switch_gain_frac * ghost.def.gun.base_damage()   # a new angle must beat the best by this
	var first := 1.0 if angle_offset >= 0.0 else -1.0
	for k in range(1, p.angle_samples + 1):
		var phi := p.max_angle_rad * float(k) / float(p.angle_samples)
		for s: float in [first, -first]:
			var d := _worst_damage(ghost, s * phi, rules, floor_dmg)
			if d < best_d - switch_gain:
				best_d = d
				best_phi = s * phi
	if d0 - best_d < min_gain:
		return 0.0
	return best_phi * p.angling_skill


func _gunnery(m: Match, me: TankState, cmd: TankCommand, tick: int) -> void:
	var p := profile
	cmd.fire = false
	if _target == null or not _target.alive or _target.last_seen == null:
		fire_block = &"no_target"
		_ready_wait = 0
		cmd.aim_point = me.pivot() + SimMath.dir(me.heading) * p.idle_aim_m
		aim_point = cmd.aim_point
		return
	_target.update_ghost(tick, p.extrapolate_max_s)
	var ghost := _target.ghost
	_est = ghost.pos
	var gun := me.def.gun
	var pivot := me.pivot()
	var aim_world := ghost.pos + SimMath.dir(ghost.heading) * _aim_off.x + SimMath.right(ghost.heading) * _aim_off.y
	_dist = pivot.distance_to(aim_world)
	# lead: where the target will be when the shell arrives (scaled by lead_accuracy)
	var v := _target.vel * p.lead_accuracy
	var pred := aim_world
	var t := _dist / gun.shell_speed_mps
	for _i in 3:
		pred = aim_world + v * t
		t = pivot.distance_to(pred) / gun.shell_speed_mps
	if tick >= _aim_err_until:
		_aim_err = _rng.randf_range(-1.0, 1.0) * p.aim_error_rad
		_aim_err_until = tick + p.aim_error_hold_ticks
	var aim_vec := (pred - pivot).rotated(_aim_err)
	aim_point = pivot + aim_vec
	cmd.aim_point = aim_point
	var seen := _target.visible_delayed and _target.visible_now
	if not seen:
		fire_block = &"hidden"
		_ready_wait = 0
		return
	if me.reload_left_s > 0.0:
		fire_block = &"reload"
		_ready_wait = 0
		return
	if _dist > gun.max_range_m * p.fire_range_frac:
		fire_block = &"range"
		_ready_wait = 0
		return
	var off := absf(SimMath.angle_diff(me.turret_yaw, SimMath.heading_of(aim_vec)))
	var tol := clampf(atan2(_aim_half_w * p.fire_tolerance, _dist), p.fire_tol_min_rad, p.fire_tol_max_rad)
	if off > tol:
		fire_block = &"aim"
		_ready_wait = 0
		return
	_ready_wait += 1
	if me.bloom_rad > p.max_bloom_rad and _ready_wait < p.bloom_patience_ticks:
		fire_block = &"bloom"
		return
	var muzzle := pivot + SimMath.dir(me.turret_yaw) * me.def.barrel_length_m
	if BotLos.segment_blocked(muzzle, pivot + SimMath.dir(SimMath.heading_of(aim_vec)) * _dist, _high, m.state.wrecks):
		fire_block = &"line"
		return
	var ev := _evaluate(pivot, ghost, _aim_off, m.rules, gun, _low)
	if float(ev["dmg"]) < p.min_fire_dmg_frac * gun.base_damage() or ev["result"] == "ricochet":
		fire_block = &"result"
		return
	fire_block = &"ok"
	cmd.fire = true
	shots_commanded += 1
	_ready_wait = 0
	_aim_err_until = tick


# --- movement --------------------------------------------------------------------------------------------------

func _movement(me: TankState) -> Vector2:
	var p := profile
	if _target == null or _target.last_seen == null:
		if last_behaviour != SEARCH or _search_points.is_empty():
			return Vector2.ZERO
		return _driver.go(me, false, me.heading)
	var to_enemy := SimMath.heading_of(_est - me.pos)
	var dist := me.pos.distance_to(_est)
	match last_behaviour:
		ENGAGE:
			var stand := dist <= p.engage_range_m
			if not stand and _target.visible_now and me.reload_left_s <= p.stop_to_fire_s \
					and dist <= me.def.gun.max_range_m * p.fire_range_frac:
				stand = true
			if stand:
				return _driver.hold(me, to_enemy + angle_offset)
			return _driver.go(me, false, to_enemy)
		FLANK:
			return _driver.go(me, false, to_enemy)
		COVER:
			return _driver.go(me, false, to_enemy)
		RETREAT:
			return _driver.go(me, true, to_enemy + angle_offset)
		_:
			return _driver.go(me, false, me.heading)


func _build_search_points(m: Match, me: TankState) -> void:
	var starts: Variant = m.state.map.starts.get(m.state.start_name)
	if starts is Array:
		for e: Dictionary in starts:
			if int(e["team"]) != me.team:
				_search_points.append(e["pos"])
	var lo := m.state.map.bounds_min
	var hi := m.state.map.bounds_max
	var mid := (lo + hi) * 0.5
	var ext := (hi - lo) / profile.search_grid_div
	_search_points.append(mid)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			_search_points.append(mid + Vector2(sx * ext.x, sy * ext.y))
