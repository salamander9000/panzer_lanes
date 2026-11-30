class_name DuelBot
extends RefCounted
## Deterministic bot for one tank in a duel (design/specs/ai_and_balance.md "Duel brain"). It sees what a player
## sees (its own tank; an enemy only in sight ([Vision]: range and line of sight), acting on the sighting from `reaction_ticks` ago), and sends the
## same [TankCommand] a player would. Utility-scored behaviours every `think_interval_ticks`: engage (face the threat,
## angle the hull by the armour model, lead the shot, fire only when loaded, aimed and not pointless), flank, take
## cover behind a low wall, hold a hull-down spot, push a passive enemy, retreat, search. All numbers come from `data/ai/difficulty.json`.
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
## Fights from a spot behind a low wall that hides the hull from the enemy (2.6).
const HULL_DOWN := &"hull_down"
## Closes in on an enemy that does not engage (2.6).
const PUSH := &"push"

## Ammunition the bot reasons with: "" = the gun's `default_ammo` (the round the sim fires; there is no ammo choice yet).
const AMMO_KIND := ""
## Ammunition ids used by name (the gun's `ammo` keys, `data/guns/*.json`): the HVAP rule asks what the `apcr` round would do, and an HE
## gun (`default_ammo` `he`) has its own fire gate and judges the flank by damage, not by penetration.
const AMMO_APCR := "apcr"
const AMMO_HE := "he"
## How far past the end of the predicted path (as a share of its last segment) the face probe of `_shot_from` reaches, so that the
## probe segment enters the box the path ends on (the path ends exactly on the box surface, where a 32-bit entry test can miss).
const FACE_PROBE_EXTEND: float = 0.5
## Length (m) of the ray cast from the enemy through a wall when looking for cover: structural, only has to be longer
## than any map.
const COVER_RAY_M: float = 200.0
## Why the bot is not firing right now (`ok` when it asks to fire): `no_target`, `hidden`, `reload`, `no_fire` (an ability bars firing, Sprint), `range`, `aim`,
## `bloom`, `line` (the predicted shell path is blocked: obstacle, wreck or ally before the aim point, [ShotPreview]), `short` (the gun cannot reach the aim point), `result` (ricochet / pointless chip; against a hull-down enemy the shot is evaluated on its turret, and it is
## blocked here only when the turret line misses, `covered`).
var fire_block: StringName = &"no_target"
## Behaviour chosen at the last think: `engage`, `flank`, `cover`, `hull_down`, `push`, `retreat` or `search`.
var last_behaviour: StringName = SEARCH
## Ticks spent per behaviour (for metrics).
var behaviour_ticks: Dictionary = {ENGAGE: 0, FLANK: 0, COVER: 0, HULL_DOWN: 0, PUSH: 0, RETREAT: 0, SEARCH: 0}
## Times the bot started a trip to cover because of its reload (metrics).
var cover_entries: int = 0
## Own shots commanded at an arcing gun's target while a low wall crossed the flat line to it and the predicted lob was clear
## (the shell flies over: metrics).
var arc_shots_over_cover: int = 0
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
## The high obstacles (they stop the sight and the shells; the walls to hide behind are `_low`).
var _high: Array[ConvexPoly] = []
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
## The hull-down spot the bot goes to / holds (valid while `last_behaviour` is `hull_down`), and when it may hold again.
var _hold_pos: Vector2 = Vector2.ZERO
var _hold_block_until: int = 0
var _spot_cache: Dictionary = {}
## Ticks an enemy has been in sight without anyone shooting (no damage taken, no enemy shot seen); reset by either.
var _calm_ticks: int = 0
## The flash proxy (below) per tick, newest last, delayed by `reaction_ticks`; and the tick of the last flash that reached the brain.
var _flash_queue: Array[bool] = []
var _last_flash_tick: int = -1000000
## The side the flank goes round (+1 = the `flank_angle` side, -1 = the other), kept while the flank lasts so that two nearly
## equally far goals do not flip every think (a bot that spun on the spot, 2.6 fix round).
var _flank_side: int = 0
var _last_hp: int = -1
## Enemy id -> its `reload_left_s` last tick while in sight (a rise = it fired: the muzzle flash a player sees).
var _prev_reload: Dictionary = {}
## The arc class of the bot's gun (`BotProfile.arc_class_of`), `{}` for a flat gun.
var _arc_class: Dictionary = {}
## The shot a lobbing gun would fly now at the believed target: `{hits, face, h, reach, roof}` (see `_shot_from`).
var _lob: Dictionary = {}
var _spot_ghost: TankState = null
var _state: MatchState = null
var _rules: SimRules = null
var _map: MapDef = null
## The turret is on the aim point and an enemy in sight is in fire range (what `BotAbilities` reads as "lined up").
var _lined_up: bool = false
var _shot_eval: Dictionary = {}
var _apcr_result: String = ""
var _picture: BotAbilities.Picture = BotAbilities.Picture.new()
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
		else:
			_high.append(ob.poly)
	_self_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	_spot_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	_bound_def = me.def
	_rules = m.rules
	_state = m.state
	_map = m.state.map
	_arc_class = profile.arc_class_of(me.def.gun)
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
		_fill_picture(me)
		_abilities.update(m.state, me, _visible, last_behaviour, _fire_range(me.def.gun), _picture)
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
	_spot_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	_arc_class = profile.arc_class_of(me.def.gun)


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
	_track_calm(m, me)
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


## The passive-player timer: `_calm_ticks` counts the ticks an enemy was in sight **within the fire range** while nobody shot (an
## enemy sighted from afar on a big map is not a standoff); no enemy in sight resets it. Damage taken sets it back to 0, and so does
## the **flash proxy**: the `reload_left_s` of an enemy in sight rising means it fired. A player sees that as the muzzle flash, the bot is
## given the same news `reaction_ticks` later (a player reacts too), which is also what [member _last_flash_tick] and the `withdrawing`
## ability condition read. The enemy's reload is hidden state: this stands in for the visible flash, nothing else of it is read.
func _track_calm(m: Match, me: TankState) -> void:
	var flash := false
	var seen: Dictionary = {}
	var in_range := false
	var reach := _fire_range(me.def.gun)
	for id in _visible:
		var e := m.state.tanks[id]
		if _prev_reload.has(id) and e.reload_left_s > float(_prev_reload[id]):
			flash = true
		_prev_reload[id] = e.reload_left_s
		seen[id] = true
		if me.pos.distance_to(e.pos) <= reach:
			in_range = true
	for id: int in _prev_reload.keys():
		if not seen.has(id):
			_prev_reload.erase(id)
	_flash_queue.append(flash)
	if _flash_queue.size() > profile.reaction_ticks:
		if _flash_queue.pop_front():
			_last_flash_tick = m.state.tick
			_calm_ticks = 0
	if _last_hp >= 0 and me.hp < _last_hp:
		_calm_ticks = 0
	_last_hp = me.hp
	if _visible.is_empty():
		_calm_ticks = 0
	elif in_range:
		_calm_ticks += 1


## Fills what [BotAbilities] reads about the shot and the trip (see [BotAbilities.Picture]).
func _fill_picture(me: TankState) -> void:
	var pic := _picture
	pic.goal_dist = me.pos.distance_to(_driver.goal())
	pic.lined_up = _lined_up
	pic.target_dist = _dist
	pic.enemy_hull_down = _enemy_hull_down
	pic.shot_result = str(_shot_eval.get("result", ""))
	pic.shot_face = str(_shot_eval.get("face", ""))
	pic.ticks_since_flash = _state.tick - _last_flash_tick
	pic.has_apcr = me.def.gun.ammo_def(AMMO_APCR) != null
	pic.apcr_result = _apcr_result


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
		_clear_shot_picture()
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
		_clear_shot_picture()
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
	var s_hold := 0.0
	var s_push := 0.0
	if p.flank_trigger_frac > 0.0 and _shot_falls_short():
		if cur == FLANK and me.pos.distance_to(_flank_goal(me, ghost)) > p.arrive_m:
			# a flank under way is finished (not re-judged every think) unless the shot from here penetrates by now
			if _best_frac < p.flank_trigger_frac * p.flank_release_mult:
				s_flank = p.flank_score
		elif _flank_better and _best_frac < p.flank_trigger_frac:
			s_flank = p.flank_score
	# ADR 0018: a hull-down enemy is a small target at range: go round the wall (an arcing gun never does: it lobs over it, or holds /
	# stands in its sweet spot until a lob reaches, and the passive-player push is its way in)
	if p.flank_trigger_frac > 0.0 and _enemy_hull_down and _best_chance < p.hull_down_flank_chance and _arc_class.is_empty():
		s_flank = p.flank_score
	# hold a hull-down spot (2.6, B050): healthy, a wall within reach hides the hull from the enemy at the fighting distance
	var arc_open := _arc_in_the_open(ghost)
	var hold_on := p.hold_score > 0.0 and p.hold_hp_frac <= 1.0 and tick >= _hold_block_until
	var healthy := hpf >= p.hold_hp_frac
	# a bot in cover that is loaded again, still hidden at a fighting distance with a shot from there, is holding that spot: at hp
	# between the cover and the hold fraction too (the same place and the same fight, so it is reported as `hull_down`)
	var settled := hold_on and cur == COVER and me.reload_left_s <= p.stop_to_fire_s and hpf >= p.cover_hp_frac \
			and me.pos.distance_to(_cover_pos) <= p.arrive_m * p.cover_arrive_mult and _spot_valid(me.pos, ghost, _hold_band())
	# a hold, once taken, is kept down to the cover fraction (the entry needs `hold_hp_frac`: no flicker between cover and hold at the
	# same spot while the hp sits in between)
	var keeping := cur == HULL_DOWN and hpf >= p.cover_hp_frac
	if hold_on and (healthy or settled or keeping):
		var seek := p.hold_seek_m * (p.arc_seek_mult if arc_open else 1.0)
		var have := false
		if cur == HULL_DOWN and (healthy or keeping) and _spot_valid(_hold_pos, ghost, _hold_band()):
			have = true   # still hidden from where the enemy is now: keep holding
		elif settled:
			_hold_pos = me.pos
			have = true
		elif healthy and _find_spot(m, me, ghost, &"hold", seek, _hold_band()):
			_hold_pos = _spot_cache[&"hold"]["pos"]
			have = true
		if have:
			s_hold = (p.arc_hold_score if arc_open else p.hold_score) + (p.behaviour_hysteresis if cur == HULL_DOWN else 0.0)
	# a passive enemy (nobody has shot for `passive_push_s` while it is in sight): close in
	if p.passive_push_ticks > 0 and _calm_ticks >= p.passive_push_ticks and hpf >= p.cover_hp_frac:
		s_push = p.push_score + (p.behaviour_hysteresis if cur == PUSH else 0.0)
		s_hold = 0.0   # holding a spot does not work against an enemy that never shoots: go in (or round)
	# cover (B058): right after a shot most of the gun's own reload is left; hide when a wall is within reach. An hp trigger too.
	var reload_frac := me.reload_left_s / me.def.gun.reload_s
	var wants_reload := reload_frac > p.cover_reload_frac and s_hold <= 0.0
	var wants_hp := hpf < p.cover_hp_frac
	if cur == COVER and tick < _cover_commit_until and me.pos.distance_to(_cover_pos) > p.arrive_m * p.cover_arrive_mult:
		s_cover = INF   # on the way: finish the move
	elif cur == COVER and me.reload_left_s > p.stop_to_fire_s and hpf >= p.cover_hp_frac and dist <= p.engage_range_m * p.cover_trigger_range_mult \
			and me.pos.distance_to(_cover_pos) <= p.arrive_m * p.cover_arrive_mult:
		s_cover = p.cover_reload_score + p.behaviour_hysteresis   # in cover and still reloading: stay until nearly loaded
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
	if s_hold > best:
		best = s_hold
		next = HULL_DOWN
	if s_push > best:
		best = s_push
		next = PUSH
	if s_cover > best:
		next = COVER
	if next == COVER and cur != COVER:
		_cover_commit_until = tick + p.cover_commit_ticks
		if wants_reload and not wants_hp:
			cover_entries += 1
	if cur == HULL_DOWN and (next == FLANK or next == PUSH):
		_hold_block_until = tick + p.hold_cooldown_ticks   # left the spot to go round / in: do not jump straight back
	if next == FLANK and cur != FLANK:
		_flank_side = 0
	last_behaviour = next
	match next:
		ENGAGE:
			var back := (me.pos - _est).normalized()
			_driver.set_goal(me, _est + back * _engage_range() * p.approach_stop_frac)
		FLANK:
			_driver.set_goal(me, _flank_point(me, ghost))
		HULL_DOWN:
			_driver.set_goal(me, _hold_pos)
		PUSH:
			_driver.set_goal(me, _push_goal(m, me, ghost))
		COVER:
			_driver.set_goal(me, _cover_pos)


## Forgets the believed shot (no target in sight): what `BotAbilities` and the fire gate read must not outlive the sighting.
## The shot from here is not worth what a flank would give (P4): not a penetration. An HE gun does damage on a non-penetration
## (`Armour.resolve`: a partial, never a ricochet), so for it the test is the damage itself: below its fire gate `he_min_fire_dmg_frac`.
func _shot_falls_short() -> bool:
	if _bound_def != null and _bound_def.gun.default_ammo == AMMO_HE:
		return _best_frac < profile.he_min_fire_dmg_frac
	return _best_result != "pen"


func _clear_shot_picture() -> void:
	_lob = {}
	_shot_eval = {}
	_apcr_result = ""


func _search_think(me: TankState) -> void:
	last_behaviour = SEARCH
	angle_offset = 0.0
	var goal := Vector2.ZERO
	if _target != null and _target.last_seen != null and not _pursued:
		# toward where the enemy was last seen, but only as close as the fighting distance (ADR 0016: fights at
		# 40-70 m, not at point blank round a house); already that close and it is gone: look elsewhere
		goal = _target.ghost.pos
		var off := me.pos - goal
		var stand := _engage_range_base() * profile.approach_stop_frac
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
	var pick := 0
	if a_free and not b_free:
		pick = 1
	elif b_free and not a_free:
		pick = -1
	elif _flank_side != 0 and last_behaviour == FLANK:
		pick = _flank_side   # a flank under way keeps its side
	else:
		pick = 1 if me.pos.distance_squared_to(a) <= me.pos.distance_squared_to(b) else -1
	if last_behaviour == FLANK:
		_flank_side = pick
	return a if pick > 0 else b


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
	var best := INF
	for spot in _wall_spots(me, enemy_pos, max_dist):
		var d := me.pos.distance_to(spot)
		if d > max_dist or d >= best:
			continue
		best = d
		_cover_pos = spot
	return best < INF


## Every spot just behind a low wall on the side away from [param enemy_pos] that a hull of [param me]'s size could stand at: the
## wall is thick enough along the line from the enemy and wide enough across it, the spot is free of obstacles. In the order of
## the walls (so the nearest-wins rules of the callers are stable). Walls too far from the bot to have a spot within [param max_dist]
## of it are skipped (a spot lies at most the wall's size plus half the hull length plus the gap behind it).
func _wall_spots(me: TankState, enemy_pos: Vector2, max_dist: float) -> Array[Vector2]:
	var p := profile
	var out: Array[Vector2] = []
	var half_len := me.def.hull_length_m * 0.5
	for poly in _low:
		var gap := Vector2(maxf(maxf(poly.min_pt.x - me.pos.x, me.pos.x - poly.max_pt.x), 0.0),
				maxf(maxf(poly.min_pt.y - me.pos.y, me.pos.y - poly.max_pt.y), 0.0)).length()
		if gap > max_dist + (poly.max_pt - poly.min_pt).length() + half_len + p.cover_gap_m:
			continue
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
			var perp := Vector2(-dir.y, dir.x)
			var lo := INF
			var hi := -INF
			for v in poly.points:
				var pr := perp.dot(v)
				lo = minf(lo, pr)
				hi = maxf(hi, pr)
			if hi - lo < me.def.hull_width_m * p.cover_min_extent_mult:
				continue
			out.append(spot)
	return out


# --- hull-down hold, arcs, push ---------------------------------------------------------------------------------

## The distance band (m, x = nearest, y = farthest) from the enemy a hold spot must lie in: the fighting distance times
## `hold_range_lo_mult` / `hold_range_hi_mult`, or the arc class's own band for a lobbing gun.
func _hold_band() -> Vector2:
	if not _arc_class.is_empty():
		return Vector2(float(_arc_class["range_lo_m"]), float(_arc_class["range_hi_m"]))
	var base := _engage_range_base()
	return Vector2(base * profile.hold_range_lo_mult, base * profile.hold_range_hi_mult)


## True when a lobbing gun that fires slower than the enemy's (own reload above the enemy's x `arc_open_reload_factor`) would
## trade in the open: it should take a hull-down spot first.
func _arc_in_the_open(enemy: TankState) -> bool:
	if _arc_class.is_empty() or _bound_def == null:
		return false
	return _bound_def.gun.reload_s > enemy.def.gun.reload_s * profile.arc_open_reload_factor


## True when a hull at [param spot] (nose on the enemy) is hidden from the enemy's muzzle and pivot by a low wall (the sim's own
## test, [method ShellAim.hull_down]), the spot lies in [param band] from the enemy, and the bot's gun can hit the enemy from it
## ([method _shot_from]: the shell's path ends on the enemy, e.g. a lob over the wall).
func _spot_valid(spot: Vector2, enemy: TankState, band: Vector2) -> bool:
	var d := spot.distance_to(enemy.pos)
	if d < band.x or d > band.y:
		return false
	if not _sight_margin_clear(spot, enemy.pos):
		return false
	var heading := SimMath.heading_of(enemy.pos - spot)
	_spot_ghost.pos = spot
	_spot_ghost.heading = heading
	# hidden (the sim's test) from the enemy's muzzle and from its pivot, and from the pivot moved `hold_hide_margin_m` to either side:
	# the enemy's turret may have turned, or the enemy stepped aside, since the last sighting
	var side := (spot - enemy.pos).normalized().orthogonal() * profile.hold_hide_margin_m
	for from: Vector2 in [enemy.muzzle(), enemy.pivot(), enemy.pivot() + side, enemy.pivot() - side]:
		if not ShellAim.hull_down(_map, from, _spot_ghost, _rules):
			return false
	return bool(_shot_from(spot, heading, enemy).get("hits", false))


## True when the sight lines from [param a] to [param b] and the two parallel to it `hold_sight_margin_m` to either side clear no
## high obstacle or wreck: a spot whose view of the enemy is marginal (a house corner a metre off the line) would lose sight at the
## first step the enemy takes and the bot would go searching.
func _sight_margin_clear(a: Vector2, b: Vector2) -> bool:
	var side := (b - a).normalized().orthogonal() * profile.hold_sight_margin_m
	for off: Vector2 in [Vector2.ZERO, side, -side]:
		if Vision.segment_blocked(a + off, b + off, _high, _state.wrecks):
			return false
	return true


## The shot the bot's gun would fly from [param spot] with the hull on [param heading] and the turret on [param enemy] (the
## believed enemy tank), as its team sees the world ([ShotPreview.preview] on a state of just the two tanks, the map and the wrecks):
## `{hits, roof, face, h, reach}`: the shell ends on the enemy, which face it enters (the sim's own [method Shells.tank_hit] on the last
## path segment), the impact angle, and the flight distance. A lob over a low wall that comes down on the enemy is `hits`.
func _shot_from(spot: Vector2, heading: float, enemy: TankState) -> Dictionary:
	var g := _spot_ghost
	g.pos = spot
	g.heading = heading
	g.turret_yaw = SimMath.heading_of(enemy.pos - g.pivot())
	var view := MatchState.new()
	view.tick = _state.tick
	view.map = _map
	view.wrecks = _state.wrecks
	view.tanks = [g, enemy]
	var pv := ShotPreview.preview(view, g, enemy.pos, _rules)
	var out := {"hits": false, "roof": false, "face": "", "h": 0.0, "reach": float(pv["reach_m"])}
	if pv["end_kind"] != "tank" or int(pv["end_id"]) != enemy.id:
		return out
	out["hits"] = true
	var path: Array[Vector3] = pv["path"]
	if path.size() >= 2:
		var a := path[path.size() - 2]
		var b := path[path.size() - 1]
		var hit := Shells.tank_hit(enemy, a, b + (b - a) * FACE_PROBE_EXTEND)
		if not hit.is_empty():
			out["face"] = hit["face"]
			out["h"] = float(hit["h"])
			out["roof"] = hit["face"] == "roof"
	return out


## Looks for a hull-down spot ([method _spot_valid]) within [param max_dist] of the bot, in [param band] from the enemy, the nearest
## one (an arcing gun counts a spot from which the lob comes down on the roof `arc_roof_pref_m` nearer). The answer is cached per
## [param kind] for `cover_cache_ticks` while nobody moved `cover_cache_m`; the spot is `_spot_cache[kind]["pos"]`.
func _find_spot(m: Match, me: TankState, enemy: TankState, kind: StringName, max_dist: float, band: Vector2) -> bool:
	var p := profile
	var c: Dictionary = _spot_cache.get(kind, {})
	if not c.is_empty() and m.state.tick - int(c["tick"]) < p.cover_cache_ticks and enemy.pos.distance_to(c["enemy"]) < p.cover_cache_m \
			and me.pos.distance_to(c["me"]) < p.cover_cache_m and c["range"] == max_dist and c["band"] == band:
		return bool(c["ok"])
	var best := INF
	var best_pos := Vector2.ZERO
	for spot in _wall_spots(me, enemy.pos, max_dist):
		var d := me.pos.distance_to(spot)
		if d > max_dist:
			continue
		if not _spot_valid(spot, enemy, band):
			continue
		var cost := d
		if not _arc_class.is_empty() and bool(_shot_from(spot, SimMath.heading_of(enemy.pos - spot), enemy)["roof"]):
			cost -= p.arc_roof_pref_m
		if cost < best:
			best = cost
			best_pos = spot
	_spot_cache[kind] = {"tick": m.state.tick, "enemy": enemy.pos, "me": me.pos, "range": max_dist, "band": band,
			"ok": best < INF, "pos": best_pos}
	return best < INF


## Where a push goes: a hull-down spot nearer the enemy than the bot stands (at least `push_gain_m` nearer, not nearer than the push
## distance) when one lies within `push_seek_m`, else the point at the push distance (`push_range_mult` x the fighting distance; the
## arc class's near limit for a lobbing gun) on the line to the enemy.
func _push_goal(m: Match, me: TankState, enemy: TankState) -> Vector2:
	var p := profile
	var near := _engage_range_base() * p.push_range_mult
	if not _arc_class.is_empty():
		near = float(_arc_class["range_lo_m"])
	var dist := me.pos.distance_to(enemy.pos)
	if dist - p.push_gain_m > near and _find_spot(m, me, enemy, &"push", p.push_seek_m, Vector2(near, dist - p.push_gain_m)):
		return _spot_cache[&"push"]["pos"]
	var goal := enemy.pos + (me.pos - enemy.pos).normalized() * near
	return goal if _nav.point_free(goal) else me.pos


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
		with_chance: bool = true, ammo: String = AMMO_KIND) -> Dictionary:
	var sim_rules: SimRules = rules if with_chance else null
	var e := Armour.expected_vs_tank(gun, shooter_pos, target, rules.armour, ammo, Vector2.INF, false, sim_rules)
	var down := false
	if not e["hit"]:
		return {"dmg": 0.0, "hit_dmg": 0.0, "chance": 0.0, "result": "miss", "part": "", "face": "", "hull_down": false}
	if target.def.has_turret and not lows.is_empty() \
			and BotLos.low_cover_blocks(shooter_pos, e["point"], lows, rules.low_cover_m):
		down = true
		e = Armour.expected_vs_tank(gun, shooter_pos, target, rules.armour, ammo, Vector2.INF, true, sim_rules)
		if not e["hit"]:
			return {"dmg": 0.0, "hit_dmg": 0.0, "chance": 0.0, "result": "covered", "part": "", "face": "", "hull_down": true}
	var chance := float(e["hit_chance"])
	return {"dmg": float(e["damage"]) * chance, "hit_dmg": float(e["damage"]), "chance": chance,
		"result": e["result"], "part": e["part"], "face": e["face"], "hull_down": down}


## An arcing gun's evaluation [param ev] (from [method _evaluate], the flat-line model) replaced by the shot it would really fly
## ([member _lob], [method _shot_from]): the face the lob comes down on (a roof hit through the thin roof plate) and the impact angle
## there, through the same [method Armour.expected]. [param ev] stays when the gun is a flat one or the lob does not land on the enemy.
func _with_lob(ev: Dictionary, gun: GunDef, ghost: TankState, rules: SimRules) -> Dictionary:
	if _arc_class.is_empty() or not bool(_lob.get("hits", false)) or str(_lob.get("face", "")) == "":
		return ev
	var e := Armour.expected(gun, float(_lob["reach"]), ghost.def, str(_lob["face"]), float(_lob["h"]), rules.armour, AMMO_KIND)
	var chance := float(ev["chance"])
	var out := ev.duplicate()
	out["hit_dmg"] = float(e["damage"])
	out["dmg"] = float(e["damage"]) * chance
	out["result"] = e["result"]
	out["face"] = str(_lob["face"])
	return out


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
	if not _arc_class.is_empty():
		_lob = _shot_from(me.pos, me.heading, ghost)
		ev = _with_lob(ev, gun, ghost, m.rules)
	_shot_eval = ev
	_apcr_result = ""
	if gun.ammo_def(AMMO_APCR) != null:
		_apcr_result = str(_evaluate(me.muzzle(), ghost, m.rules, gun, _low, true, AMMO_APCR)["result"])
	# like with like: my per-hit damage is compared with the enemy's per-hit damage (`damage_at_offset`) and with the
	# per-hit damage from a flank position; how rarely a hull-down enemy is hit is handled by `hull_down_flank_chance`
	_best_frac = float(ev["hit_dmg"]) / gun.base_damage()
	_best_result = str(ev["result"])
	_best_chance = float(ev["chance"])
	_enemy_hull_down = bool(ev["hull_down"])
	_flank_better = false
	if p.flank_trigger_frac > 0.0 and _shot_falls_short():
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
	_lined_up = false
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
	_lined_up = off <= tol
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
	var ev := _with_lob(_evaluate(muzzle, ghost, m.rules, gun, _low), gun, ghost, m.rules)
	# the gate is "is a hit worth it" (per-hit damage); how likely a hit is does not stop the shot (ADR 0018). HE does splash
	# damage on a non-penetration, so it has its own, lower gate
	var gate := p.he_min_fire_dmg_frac if gun.default_ammo == AMMO_HE else p.min_fire_dmg_frac
	if float(ev["hit_dmg"]) < gate * gun.base_damage() or ev["result"] == "ricochet":
		fire_block = &"result"
		return
	fire_block = &"ok"
	cmd.fire = true
	shots_commanded += 1
	if not _arc_class.is_empty() and bool(_lob.get("hits", false)) and BotLos.low_line_crossed(muzzle, ghost.pos, _low):
		arc_shots_over_cover += 1
	_ready_wait = 0
	_aim_err_until = tick


# --- movement --------------------------------------------------------------------------------------------------

## The fighting distance the bot stands off at: `engage_range_m`, closer by `hull_down_engage_mult` while the enemy is
## hull-down (ADR 0018: a smaller target is hit more often from close by).
func _engage_range() -> float:
	if not _arc_class.is_empty():
		return _engage_range_base()   # a lobbing gun goes over the wall: no need to close in on a hull-down enemy
	return profile.engage_range_m * (profile.hull_down_engage_mult if _enemy_hull_down else 1.0)


## The fighting distance before the hull-down factor: the level's `engage_range_m`, an arcing gun's own sweet-spot distance
## (`arc_classes.<class>.stand_m`) instead.
func _engage_range_base() -> float:
	if not _arc_class.is_empty():
		return float(_arc_class["stand_m"])
	return profile.engage_range_m


## Closer than this the bot backs off (while standing): `min_range_frac` x the fighting distance, an arcing gun's near limit of its sweet
## spot; 0 = never.
func _min_range() -> float:
	if profile.min_range_frac <= 0.0:
		return 0.0
	if not _arc_class.is_empty():
		return float(_arc_class["range_lo_m"])
	return _engage_range() * profile.min_range_frac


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
				if _target.visible_now and dist < _min_range():
					return _driver.go(me, true, to_enemy + angle_offset)
				return _driver.hold(me, to_enemy + angle_offset)
			return _driver.go(me, false, to_enemy)
		FLANK:
			return _driver.go(me, false, to_enemy)
		COVER:
			return _driver.go(me, false, to_enemy, p.hold_arrive_m)
		HULL_DOWN:
			return _driver.go(me, false, to_enemy, p.hold_arrive_m)
		PUSH:
			return _creep(me, _driver.go(me, false, to_enemy + angle_offset))
		RETREAT:
			return _driver.go(me, true, to_enemy + angle_offset)
		_:
			return _driver.go(me, false, me.heading)


## While Steady Advance runs the bot creeps (at most the ability's `max_speed_frac` of its top speed, the part that keeps the
## dispersion bonus): the throttle is capped to it.
func _creep(me: TankState, drive: Vector2) -> Vector2:
	if me.mods.steady_speed_frac > 0.0:
		drive.x = clampf(drive.x, -me.mods.steady_speed_frac, me.mods.steady_speed_frac)
	return drive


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
