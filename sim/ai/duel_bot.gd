class_name DuelBot
extends RefCounted
## Deterministic bot for one tank in a duel (design/specs/ai_and_balance.md "Duel brain"). It sees what a player
## sees (its own tank; an enemy only in sight ([Vision]: range and line of sight), acting on the sighting from `reaction_ticks` ago), and sends the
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

## Ammunition the bot reasons with: "" = the gun's `default_ammo` (the round the sim fires; there is no ammo choice yet).
const AMMO_KIND := ""
## Length (m) of the ray cast from the enemy through a wall when looking for cover: structural, only has to be longer
## than any map.
const COVER_RAY_M: float = 200.0
## Why the bot is not firing right now (`ok` when it asks to fire): `no_target`, `hidden`, `reload`, `no_fire` (an ability bars firing, Sprint), `range`, `aim`,
## `bloom`, `line` (the predicted shell path is blocked: obstacle, wreck or ally before the aim point, [ShotPreview]), `short` (the gun cannot reach the aim point), `result` (ricochet / pointless chip; against a hull-down enemy the shot is evaluated on its turret, and it is
## blocked here only when the turret line misses, `covered`).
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
## True: at every think the bot sends its Q / E ability when it is usable and its rule in `data/ai/abilities.json` holds
## ([BotAbilities]). Off by default (`tools/batch.sh --abilities on`). Crew skill picks do not depend on it.
var use_abilities: bool = false
## Ability requests sent (`ability` in the command), by slot: for metrics and tests.
var abilities_sent: Dictionary = {"Q": 0, "E": 0}
## Crew picks sent.
var picks_sent: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _nav: BotNav = null
var _driver: BotDriver = null
var _tracks: Array[BotTrack] = []
var _target: BotTrack = null
var _low: Array[ConvexPoly] = []
var _none: Array[ConvexPoly] = []
## Scratch tank standing in for this bot in the armour queries (position, heading and turret yaw are overwritten by
## `_prepare_self_ghost` and `_hull_damage` before every query; nothing else reads it).
var _self_ghost: TankState = null
## The def `_driver` and `_self_ghost` were built from (the live `me.def` changes when a crew pick recomposes it).
var _bound_def: TankDef = null
var _search_points: Array[Vector2] = []
var _search_idx: int = 0
var _pursued: bool = false
var _next_think: int = 0
var _next_angle: int = 0
var _cover_commit_until: int = 0
var _aim_half_w: float = 1.0
var _best_frac: float = 1.0
var _best_result: String = "pen"
## A flank position would give a clearly better expected hit than the current spot (see `_update_aim_choice`).
var _flank_better: bool = false
## The believed enemy is hull-down from here (ADR 0018) and the share of my shots that can hit it.
var _enemy_hull_down: bool = false
var _best_chance: float = 1.0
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
## Enemy tank ids this bot's player sees ([method Vision.visible_enemies_for]), read once per tick in `_observe`.
var _visible: Array[int] = []
var _abilities: BotAbilities = null
var _builds: Dictionary = {}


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
	_abilities = BotAbilities.new(db.ai("abilities").get("rules", {}))
	_builds = db.ai("builds").get("builds", {})
	var me := m.state.tanks[p_seat_id]
	_nav = BotNav.new(m.state.map, profile)
	_driver = BotDriver.new(profile, _nav, me.def, _rng)
	for ob in m.state.map.obstacles:
		if not ob.high:
			_low.append(ob.poly)
	_self_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	_bound_def = me.def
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
	if me.def != _bound_def:   # a crew pick recomposed the def: rebind what was built from the old one
		_bind_def(me)
	_observe(m, me, tick)
	var thought := false
	if not _started or tick >= _next_think:
		_started = true
		_think(m, me, tick)
		_next_think = tick + profile.think_interval_ticks
		thought = true
	if use_abilities:
		_abilities.update(m.state, me, _visible, last_behaviour, _fire_range(me.def.gun))
		if thought:
			cmd.ability = _abilities.choose(m.state, me)
			if cmd.ability != "":
				abilities_sent[cmd.ability] = int(abilities_sent[cmd.ability]) + 1
	if not me.crew.offers.is_empty():
		cmd.crew_pick = BotBuilds.pick(_builds, me.def.role, me.crew.offers)
		picks_sent += 1
	_gunnery(m, me, cmd, tick)
	var drive := _movement(me)
	drive = _driver.watch(me, tick, drive)
	cmd.throttle = drive.x
	cmd.steer = drive.y
	behaviour_ticks[last_behaviour] = int(behaviour_ticks[last_behaviour]) + 1
	return cmd


func _bind_def(me: TankState) -> void:
	_bound_def = me.def
	_driver.set_def(me.def)
	_self_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)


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


## Damage the [param enemy] gun would do (aimed at my hull centre) to [param me] if its hull
## were turned [param offset] rad away from square-on toward [param enemy_est]. Uses [method Armour.expected_vs_tank].
func damage_at_offset(me: TankState, enemy: TankState, enemy_est: Vector2, offset: float, rules: SimRules) -> float:
	var ghost := TankState.spawn(enemy.id, enemy.team, enemy.def, enemy_est, enemy.heading)
	ghost.turret_yaw = enemy.turret_yaw
	_prepare_self_ghost(me, enemy_est)
	_self_ghost.heading = SimMath.heading_of(enemy_est - me.pos)
	return _hull_damage(ghost, offset, rules)


# --- perception ------------------------------------------------------------------------------------------------

func _observe(m: Match, me: TankState, tick: int) -> void:
	# what the player of this tank sees (team picture; a blinded tank loses the distant part of it)
	_visible = Vision.visible_enemies_for(m.state, seat_id)
	for tr in _tracks:
		var e := m.state.tanks[tr.enemy_id]
		var s := BotTrack.Sighting.new()
		s.tick = tick
		# a wreck (or a tank back in the fight) is only news while it is in sight: the bot cannot know otherwise
		# (a wreck is no living enemy: it is seen by the bot's own sight, which a blinding also shortens)
		var in_sight := _visible.has(e.id) if e.alive else Vision.can_see(m.state, seat_id, e.id)
		if in_sight:
			tr.alive = e.alive
		if e.alive and in_sight:
			s.visible = true
			s.pos = e.pos
			s.heading = e.heading
			s.turret_yaw = e.turret_yaw
			s.hp_frac = float(e.hp) / float(e.max_hp)
		tr.record(s)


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
		_enemy_hull_down = false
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
	if p.flank_trigger_frac > 0.0 and _best_result != "pen":
		if cur == FLANK and me.pos.distance_to(_flank_goal(me, ghost)) > p.arrive_m:
			# a flank under way is finished (not re-judged every think) unless the shot from here penetrates by now
			if _best_frac < p.flank_trigger_frac * p.flank_release_mult:
				s_flank = p.flank_score
		elif _flank_better and _best_frac < p.flank_trigger_frac:
			s_flank = p.flank_score
	if p.flank_trigger_frac > 0.0 and _enemy_hull_down and _best_chance < p.hull_down_flank_chance:
		s_flank = p.flank_score   # ADR 0018: a hull-down enemy is a small target at range: go round the wall
	var wants_reload := me.reload_left_s >= p.cover_reload_min_s
	var wants_hp := hpf < p.cover_hp_frac
	if cur == COVER and tick < _cover_commit_until and me.pos.distance_to(_cover_pos) > p.arrive_m * p.cover_arrive_mult:
		s_cover = INF   # on the way: finish the move
	elif (wants_reload or wants_hp) and dist <= p.engage_range_m * p.cover_trigger_range_mult:
		if _find_cover(m, me, _est, p.cover_seek_m):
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
			_driver.set_goal(me, _est + back * _engage_range() * p.approach_stop_frac)
		FLANK:
			_driver.set_goal(me, _flank_point(me, ghost))
		COVER:
			_driver.set_goal(me, _cover_pos)


func _search_think(me: TankState) -> void:
	last_behaviour = SEARCH
	angle_offset = 0.0
	var goal := Vector2.ZERO
	if _target != null and _target.last_seen != null and not _pursued:
		# toward where the enemy was last seen, but only as close as the fighting distance (ADR 0016: fights at
		# 40-70 m, not at point blank round a house); already that close and it is gone: look elsewhere
		goal = _target.ghost.pos
		var off := me.pos - goal
		var stand := profile.engage_range_m * profile.approach_stop_frac
		if off.length() > stand:
			goal += off.normalized() * stand
		else:
			goal = me.pos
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


## The side or rear position the flank aims for (`flank_angle_deg` off the enemy's heading, `flank_radius_m` away): the
## free one of the two sides that is closer to the bot.
func _flank_goal(me: TankState, enemy: TankState) -> Vector2:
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


## Where to drive while flanking: a point on the `flank_radius_m` circle around the enemy, `flank_step_deg` further round
## from the bot's present bearing toward [method _flank_goal], so the bot goes round the enemy instead of straight past
## it (the fight stays at about the circle's radius, ADR 0016).
func _flank_point(me: TankState, enemy: TankState) -> Vector2:
	var p := profile
	var goal := _flank_goal(me, enemy)
	var now := SimMath.wrap_angle(SimMath.heading_of(me.pos - enemy.pos) - enemy.heading)
	var want := SimMath.wrap_angle(SimMath.heading_of(goal - enemy.pos) - enemy.heading)
	var step := clampf(SimMath.angle_diff(now, want), -p.flank_step_rad, p.flank_step_rad)
	var wp := enemy.pos + SimMath.dir(enemy.heading + now + step) * p.flank_radius_m
	return wp if _nav.point_free(wp) else goal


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

## Expected result of firing from [param shooter_pos] at the hull centre of [param target] under the hull-target rule
## (ADR 0015): `{dmg, result, part}`. The shell is aimed at the hull; when a low obstacle in [param lows] hides the hull
## (hull-down) the shooter aims at the turret instead, so that is what is evaluated. `dmg` is the expected damage: the
## damage of the hit times `chance`, the share of shots that can hit at all ([method ShellAim.hit_chance], ADR 0018: the
## wider vertical spread against a hull-down target); it is 0 on a miss or a ricochet. `hit_dmg` is the damage of one hit:
## the fire gate and the flank scoring use it (like with like: the enemy's damage on me is per hit too), `dmg` is for
## reading and tests. Callers pass the muzzle as [param shooter_pos] where it is the shot (the sim's distance and
## hull-down origin); the flank scoring passes a planned hull position. `hull_down` whether the hull was hidden. With [param with_chance] false `chance` is 1 and `dmg` = `hit_dmg` (the
## angling model compares armour only). A hull hit behind low cover is not possible here (the aim switches to the
## turret), `result` is then the turret's.
func _evaluate(shooter_pos: Vector2, target: TankState, rules: SimRules, gun: GunDef, lows: Array[ConvexPoly],
		with_chance: bool = true) -> Dictionary:
	var sim_rules: SimRules = rules if with_chance else null
	var e := Armour.expected_vs_tank(gun, shooter_pos, target, rules.armour, AMMO_KIND, Vector2.INF, false, sim_rules)
	var down := false
	if not e["hit"]:
		return {"dmg": 0.0, "hit_dmg": 0.0, "chance": 0.0, "result": "miss", "part": "", "hull_down": false}
	if target.def.has_turret and not lows.is_empty() \
			and BotLos.low_cover_blocks(shooter_pos, e["point"], lows, rules.low_cover_m):
		down = true
		e = Armour.expected_vs_tank(gun, shooter_pos, target, rules.armour, AMMO_KIND, Vector2.INF, true, sim_rules)
		if not e["hit"]:
			return {"dmg": 0.0, "hit_dmg": 0.0, "chance": 0.0, "result": "covered", "part": "", "hull_down": true}
	var chance := float(e["hit_chance"])
	return {"dmg": float(e["damage"]) * chance, "hit_dmg": float(e["damage"]), "chance": chance,
		"result": e["result"], "part": e["part"], "hull_down": down}


## Records what a shot from here would do to the believed enemy (damage fraction and result) and whether flanking is
## worth it (P4): the result from here is not a penetration, the enemy's gun does at least `flank_deficit_frac` more
## (of a full hit) to my hull than mine does to his, and from the flank position my shot would penetrate or do
## `flank_gain_frac` more than now. A flank costs time and shows my side, so it is only for the tank that is losing the
## exchange. The aim point is always the enemy's hull centre: the sim picks the part from the shell's height, not from
## where the aim point lies on the tank.
func _update_aim_choice(m: Match, me: TankState, ghost: TankState) -> void:
	var p := profile
	var gun := me.def.gun
	var ev := _evaluate(me.muzzle(), ghost, m.rules, gun, _low)
	# like with like: my per-hit damage is compared with the enemy's per-hit damage (`damage_at_offset`) and with the
	# per-hit damage from a flank position; how rarely a hull-down enemy is hit is handled by `hull_down_flank_chance`
	_best_frac = float(ev["hit_dmg"]) / gun.base_damage()
	_best_result = str(ev["result"])
	_best_chance = float(ev["chance"])
	_enemy_hull_down = bool(ev["hull_down"])
	_flank_better = false
	if p.flank_trigger_frac > 0.0 and _best_result != "pen":
		var theirs := damage_at_offset(me, ghost, _est, angle_offset, m.rules) / ghost.def.gun.base_damage()
		if theirs - _best_frac >= p.flank_deficit_frac:
			var ef := _evaluate(_flank_goal(me, ghost), ghost, m.rules, gun, _low)
			_flank_better = ef["result"] == "pen" or float(ef["hit_dmg"]) / gun.base_damage() - _best_frac >= p.flank_gain_frac
	_aim_half_w = ghost.def.hull_width_m * 0.5


func _prepare_self_ghost(me: TankState, enemy_est: Vector2) -> void:
	_self_ghost.pos = me.pos
	_self_ghost.turret_yaw = SimMath.heading_of(enemy_est - me.pos)


## Damage of the enemy gun on the hull of my ghost turned [param offset] off square-on: the enemy aims at my hull
## centre (ADR 0015), and that line decides the face and the angle.
func _hull_damage(enemy_ghost: TankState, offset: float, rules: SimRules) -> float:
	var bearing := SimMath.heading_of(_self_ghost.pos - enemy_ghost.pos)   # enemy -> me
	# my square-on heading faces the enemy: bearing + PI
	_self_ghost.heading = SimMath.wrap_angle(bearing + PI + offset)
	return float(_evaluate(enemy_ghost.muzzle(), _self_ghost, rules, enemy_ghost.def.gun, _none, false)["dmg"])


## The hull offset with the lowest worst-case enemy damage within `max_angle` (smaller angles and the current side win
## ties), only when it gains `angle_min_gain_frac` over square-on; scaled by `angling_skill`.
func _pick_angle(me: TankState, ghost: TankState, enemy_est: Vector2, rules: SimRules) -> float:
	var p := profile
	if p.angling_skill <= 0.0 or p.max_angle_rad <= 0.0:
		return 0.0
	_prepare_self_ghost(me, enemy_est)
	_self_ghost.heading = SimMath.heading_of(enemy_est - me.pos)
	var min_gain := p.angle_min_gain_frac * ghost.def.gun.base_damage()
	var d0 := _hull_damage(ghost, 0.0, rules)
	if d0 < min_gain:
		return 0.0   # the hull already shrugs the shot off: no hull angle can help
	var best_phi := 0.0
	var best_d := d0
	var switch_gain := p.angle_switch_gain_frac * ghost.def.gun.base_damage()   # a new angle must beat the best by this
	var first := 1.0 if angle_offset >= 0.0 else -1.0
	for k in range(1, p.angle_samples + 1):
		var phi := p.max_angle_rad * float(k) / float(p.angle_samples)
		for s: float in [first, -first]:
			var d := _hull_damage(ghost, s * phi, rules)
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
	var aim_world := ghost.pos   # the hull centre; the shell's height picks the part
	_dist = pivot.distance_to(aim_world)
	# lead: where the target will be when the shell arrives (scaled by lead_accuracy); the time of flight is the ballistic
	# one (an arcing gun's shell is slow and its path is longer than the straight line), iterated from the lead point
	var v := _target.vel * p.lead_accuracy
	var pred := aim_world
	var aim_h := ShellAim.aimed_height(ghost.def, _enemy_hull_down, m.rules)
	var t := _flight_time(me, pred, aim_h, m.rules)
	for _i in 3:
		pred = aim_world + v * t
		t = _flight_time(me, pred, aim_h, m.rules)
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
	if me.mods.no_fire:   # sprinting: the sim would refuse the shot anyway
		fire_block = &"no_fire"
		_ready_wait = 0
		return
	if _dist > _fire_range(gun):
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
	var muzzle := me.muzzle()
	# the path the shell would fly now (gun elevation through the aimed point, ADR 0020), as far as the bot's team sees
	# the world: a wall, house, wreck or ally on the way, or an aim point the gun cannot reach, is no shot
	var view := ShotPreview.view_state(m.state, me.team, _visible)
	var path := ShotPreview.preview(view, me, aim_point, m.rules)
	if path["path_blocked"]:
		fire_block = &"line"
		return
	if path["lands_short"]:
		fire_block = &"short"
		return
	var ev := _evaluate(muzzle, ghost, m.rules, gun, _low)
	# the gate is "is a hit worth it" (per-hit damage); how likely a hit is does not stop the shot (ADR 0018)
	if float(ev["hit_dmg"]) < p.min_fire_dmg_frac * gun.base_damage() or ev["result"] == "ricochet":
		fire_block = &"result"
		return
	fire_block = &"ok"
	cmd.fire = true
	shots_commanded += 1
	_ready_wait = 0
	_aim_err_until = tick


# --- movement --------------------------------------------------------------------------------------------------

## The fighting distance the bot stands off at: `engage_range_m`, closer by `hull_down_engage_mult` while the enemy is
## hull-down (ADR 0018: a smaller target is hit more often from close by).
func _engage_range() -> float:
	return profile.engage_range_m * (profile.hull_down_engage_mult if _enemy_hull_down else 1.0)


## Seconds a shell of [param me]'s gun needs to reach [param target] (a point at the aimed height [param aim_h]): the
## horizontal distance from the muzzle over the shell's horizontal speed at the elevation [method Ballistics.launch] picks.
func _flight_time(me: TankState, target: Vector2, aim_h: float, rules: SimRules) -> float:
	var d := me.muzzle().distance_to(target)
	var l := Ballistics.launch(me.def.gun, rules, me.def.muzzle_height_m, d, aim_h)
	return d / float(l["hspeed"])


## The farthest a bot fires at: the gun's range scaled by `fire_range_frac`, and never beyond the level's `fire_range_m`.
func _fire_range(gun: GunDef) -> float:
	return minf(gun.max_range_m * profile.fire_range_frac, profile.fire_range_m)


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
			var stand := dist <= _engage_range()
			if not stand and _target.visible_now and me.reload_left_s <= p.stop_to_fire_s \
					and dist <= _fire_range(me.def.gun):
				stand = true
			if stand:
				# too close for the fight band: back off with the front to the enemy toward the stand-off point
				if p.min_range_frac > 0.0 and _target.visible_now and dist < _engage_range() * p.min_range_frac:
					return _driver.go(me, true, to_enemy + angle_offset)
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
