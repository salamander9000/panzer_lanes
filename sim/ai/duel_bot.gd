class_name DuelBot
extends RefCounted
## Deterministic bot for one tank in a duel (design/specs/ai_and_balance.md "Duel brain"). It sees what a player
## sees (its own tank; an enemy only in sight ([Vision]: range and line of sight), acting on the sighting from `reaction_ticks` ago), and sends the
## same [TankCommand] a player would. Utility-scored behaviours every `think_interval_ticks`: engage (face the threat,
## angle the hull by the armour model, lead the shot, fire only when loaded, aimed and not pointless), flank, take
## cover behind a house or cliff (`high` obstacles; low walls block movement only, ADR 0032), push a passive enemy, retreat, search. All numbers come from `data/ai/difficulty.json`.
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
## Metres beyond the keepout radius a point moved out of the zone is put, and the most circles of neighbouring places one point is pushed out of.
const KEEPOUT_EDGE_M := 1.0
const KEEPOUT_PASSES := 6
## Closes in on an enemy that does not engage (2.6).
const PUSH := &"push"

## Ammunition the bot reasons with: "" = the gun's loaded round (`default_ammo`, the round the sim fires; the shop's ammo choice sets it).
const AMMO_KIND := ""
## Ammunition ids used by name (the gun's `ammo` keys, `data/guns/*.json`): the HVAP rule asks what the `apcr` round would do, and an HE
## gun (the loaded round's kind is `he`, [method GunDef.kind_of]) has its own fire gate and judges the flank by damage, not by penetration.
const AMMO_APCR := "apcr"
const AMMO_HE := "he"
## How far past the end of the predicted path (as a share of its last segment) the face probe of `_shot_from` reaches, so that the
## probe segment enters the box the path ends on (the path ends exactly on the box surface, where a 32-bit entry test can miss).
const FACE_PROBE_EXTEND: float = 0.5
## Length (m) of the ray cast from the enemy through a house when looking for cover: structural, only has to be longer
## than any map.
const COVER_RAY_M: float = 200.0
## Why the bot is not firing right now (`ok` when it asks to fire): `no_target`, `hidden`, `reload`, `no_fire` (an ability bars firing, Sprint), `range`, `aim`,
## `bloom`, `line` (the predicted shell path is blocked: a house before the aim point, [ShotPreview]; allies never block, ADR 0034 amendment), `short` (the gun cannot reach the aim point), `result` (ricochet / pointless chip).
var fire_block: StringName = &"no_target"
## Behaviour chosen at the last think: `engage`, `flank`, `cover`, `push`, `retreat` or `search`.
var last_behaviour: StringName = SEARCH
## Ticks spent per behaviour (for metrics).
var behaviour_ticks: Dictionary = {ENGAGE: 0, FLANK: 0, COVER: 0, PUSH: 0, RETREAT: 0, SEARCH: 0}
## Times the bot started a trip to cover because of its reload (metrics).
var cover_entries: int = 0
## Own shots commanded at an arcing gun's target while a high obstacle crossed the flat line to it and the predicted lob was
## clear (the shell flies over: metrics).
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
## Match brain hook (default off, the duel is unchanged): the target is the lowest-hp enemy tank in sight within fire range
## ([method _lowest_hp_track]), else the nearest one as before.
var focus_lowest_hp: bool = false
## Match brain hook (default 0 = off, the duel is unchanged): metres the engage goal (the stand-off point on the line to the enemy) is moved
## to the side of that line, so that several allies do not pick the very same spot and block each other.
var goal_side_m: float = 0.0
## Match brain hook (default null = off): per-tick scratch of what the team sees, shared by the bots of one match ([BotViewCache]);
## the same answers as [method Vision.visible_enemies_for] / [method ShotPreview.view_state], computed once per tick and team.
var view_cache: BotViewCache = null
## Skirmish brain hook (default empty = off): the zone the bot does not search toward or park in, circles of [member keepout_m] round these
## centres (the enemy spawn places); see [method set_keepout].
var keepout_centers: Array[Vector2] = []
var keepout_m: float = 0.0
## Scratch state of [method _shot_from] (the two tanks and the map; wrecks never stop a shell), built on first use.
var _spot_view: MatchState = null
## Optional timing hook for the perf tools (see [member Match.profiler]): `profiler.mark(&"d.<part>")` after each part of `command_for_tick`. Null = off.
var profiler: Object = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _nav: BotNav = null
var _driver: BotDriver = null
var _tracks: Array[BotTrack] = []
var _target: BotTrack = null
## The high obstacles (they stop the sight and the shells: the cover to hide behind; low walls only block movement).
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
## Ticks the shot has been blocked by an obstacle on the line (`fire_block` `line`), reset by a shot; and the sidestep spot the bot goes
## to when that lasts (a house corner between two tanks that see each other; low walls no longer matter, ADR 0032).
var _line_ticks: int = 0
var _unblock_pos: Vector2 = Vector2.INF
var _unblock_until: int = 0
## No new search for a sidestep spot before this tick (the last search found none).
var _unblock_retry: int = 0
var _unblock_cache: Dictionary = {}
var _aim_half_w: float = 1.0
var _best_frac: float = 1.0
var _best_result: String = "pen"
## A flank position would give a clearly better expected hit than the current spot (see `_update_aim_choice`).
var _flank_better: bool = false
var _aim_err: float = 0.0
var _aim_err_until: int = 0
var _ready_wait: int = 0
var _cover_pos: Vector2 = Vector2.ZERO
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
## Match brain hook (see [method set_override]): the hull drives where the match brain says, the duel's gunnery keeps running.
var _override_on: bool = false
var _override_face: float = 0.0
var _override_keep_front: bool = false
var _override_arrive_m: float = -1.0
var _override_label: StringName = &""
var _override_goal: Vector2 = Vector2.ZERO


## [param p_level] is `easy`, `normal` or `hard` (`data/ai/difficulty.json`). With data problems `errors` is not empty
## and the bot only sends neutral commands.
func _init(db: DataDB, m: Match, p_seat_id: int, p_level: String) -> void:
	seat_id = p_seat_id
	if not m.errors.is_empty() or p_seat_id < 0 or p_seat_id >= m.state.tanks.size():
		errors.append("match has errors or seat %d does not exist" % p_seat_id)
		return
	var scaled_keys: Dictionary = db.rules("ranges").get("ai_scaled", {})   # ADR 0043: the bands follow the match's range preset
	profile = BotProfile.from_dict(db.ai("difficulty"), p_level, m.rules.tick_hz, m.rules.range_scale, scaled_keys)
	if not profile.valid:
		errors.append_array(profile.errors)
		return
	_rng.seed = m.seed_value * 1000003 + p_seat_id * 7919 + 104729
	_abilities = BotAbilities.new(RangePresets.scale_ability_rules(db, db.ai("abilities").get("rules", {}), m.rules.range_scale))
	_builds = db.ai("builds").get("builds", {})
	var me := m.state.tanks[p_seat_id]
	var sr := m.state.scenery_rules   # (ADR 0070: what the bot's own tank breaks at cruise is passable; forest outlines are steering obstacles for every bot)
	_nav = BotNav.new(m.state.map, profile, me.def, sr.bot_cruise_frac if sr != null else 0.0, sr.bot_forest_open_frac if sr != null else 0.0)
	_driver = BotDriver.new(profile, _nav, me.def, _rng)
	_map = m.state.map
	_collect_high()
	_self_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	_spot_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	_bound_def = me.def
	_rules = m.rules
	_state = m.state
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
	if _nav.refresh():   # destructible scenery broke: the nav snapshot and the cover list follow (also drop the cached cover / clear-spot answers)
		_collect_high()
		_cover_cache_tick = -1000
		_unblock_cache = {}
	if not me.crew.offers.is_empty():   # picks never time out (ADR 0048): pick at once, a dead tank's too (the sim takes it)
		cmd.crew_pick = BotBuilds.pick(_builds, me.def.role, me.crew.offers)
		picks_sent += 1
	if not me.alive:
		return cmd
	var tick := m.state.tick
	if me.def != _bound_def:   # a crew pick recomposed the def: rebind what was built from the old one
		_bind_def(me)
	var pf := profiler   # perf hook (null = off)
	_observe(m, me, tick)
	if pf != null:
		pf.mark(&"d.observe")
	var thought := false
	if not _started:
		_started = true
		# the think phase of this seat: with `brain.think_stagger` the first think waits `seat_id mod think_interval_ticks` ticks, so the bots of a
		# match do not all think (cover / clear-spot search, hull angle, shot evaluation) on the same tick; the interval itself is unchanged
		_next_think = tick + (seat_id % profile.think_interval_ticks if profile.think_stagger else 0)
	if tick >= _next_think:
		_think(m, me, tick)
		if _override_on:
			_driver.set_goal(me, _override_goal)   # the think above planned its own goal: the match brain's goal wins
			if _override_label != &"":
				last_behaviour = _override_label   # e.g. `retreat` while the match brain recalls the tank (Sprint reads it)
		_next_think = tick + profile.think_interval_ticks
		thought = true
	if pf != null:
		pf.mark(&"d.think")
	if use_abilities:
		_fill_picture(me)
		_abilities.update(m.state, me, _visible, last_behaviour, _fire_range(me.def.gun), _picture)
		if thought:
			cmd.ability = _abilities.choose(m.state, me)
			if cmd.ability != "":
				abilities_sent[cmd.ability] = int(abilities_sent[cmd.ability]) + 1
				cmd.ability_target = _abilities.target_for(Abilities.slot_ability(me, cmd.ability))
	if pf != null:
		pf.mark(&"d.abilities_crew")
	_gunnery(m, me, cmd, tick)
	if pf != null:
		pf.mark(&"d.gunnery")
	_line_ticks = _line_ticks + 1 if fire_block == &"line" else 0   # consecutive ticks only: any other outcome starts the count again
	var drive := _driver.go(me, _override_keep_front, _override_face, _override_arrive_m) if _override_on else _movement(me)
	drive = _driver.watch(me, tick, drive)
	if pf != null:
		pf.mark(&"d.drive")
	cmd.throttle = drive.x
	cmd.steer = drive.y
	behaviour_ticks[last_behaviour] = int(behaviour_ticks[last_behaviour]) + 1
	return cmd


func _bind_def(me: TankState) -> void:
	_bound_def = me.def
	_driver.set_def(me.def)
	_nav.set_def(me.def)   # (what the new def breaks at cruise decides which lone trees and walls are steering obstacles)
	_cover_cache_tick = -1000
	_unblock_cache = {}
	_self_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	_spot_ghost = TankState.spawn(me.id, me.team, me.def, me.pos, me.heading)
	_arc_class = profile.arc_class_of(me.def.gun)


## Times the hull got stuck and backed off.
func stuck_events() -> int:
	return _driver.stuck_events if _driver != null else 0


## Hull positions where the stuck detector fired, in order (for batch diagnostics).
func stuck_positions() -> Array[Vector2]:
	return _driver.stuck_positions if _driver != null else ([] as Array[Vector2])


## Match brain hook: from now on the hull drives to [param goal] (planned from [param me] with the usual detours; call again when the
## goal moves) instead of by the fight behaviours, while the thinking, the targeting, the gunnery, the abilities and the crew picks run
## as ever. [param face_heading] is the heading it faces on arrival (and while reversing with [param keep_front]), [param arrive_m] the
## arrival distance (0 or less = `arrive_m` of the profile). A [param label] of `retreat` makes the behaviour reported to the abilities
## (Sprint and friends) `retreat`; any other label is ignored.
func set_override(me: TankState, goal: Vector2, face_heading: float, keep_front: bool, arrive_m: float = -1.0,
		label: StringName = &"") -> void:
	_override_on = true
	_override_face = face_heading
	_override_keep_front = keep_front
	_override_arrive_m = arrive_m
	_override_label = label if label == RETREAT else &""
	_override_goal = goal
	_driver.set_goal(me, goal)


## Ends [method set_override]: the fight behaviours drive again.
func clear_override() -> void:
	_override_on = false
	_override_label = &""


## Backs the hull off now (the stuck detector's own manoeuvre), for a hull wedged at a corner that the detector did not catch.
func kick(tick: int) -> void:
	if _driver != null:
		_driver.kick(tick)


## Match brain hook: moving things (allied tanks, own wave vehicles: circles of [param radii] round [param positions]) the probe rays of the
## steering go round, so that the bots do not drive into them. Empty arrays switch it off (the default; the duel is unchanged).
func set_soft_obstacles(positions: PackedVector2Array, radii: PackedFloat32Array) -> void:
	_nav.soft_pos = positions
	_nav.soft_r = radii


## Skirmish brain hook: no search goal lies within [param radius_m] of any of [param centers] (the enemy spawn places). The search points built at
## the start move to the edge of the zone on the side of the map centre, and a search goal that would fall inside it ([method _search_think]: the
## last place an enemy was seen, a point reached from inside the zone) moves out of it, so a bot with no target leaves the zone and does not sit
## in it. A visible enemy is still shot at wherever the bot stands, and the fight goals (stand-off, cover, flank, push) are not touched.
func set_keepout(centers: Array[Vector2], radius_m: float) -> void:
	keepout_centers = centers
	keepout_m = radius_m
	for i in _search_points.size():
		var c := _nearest_keepout_centre(_search_points[i])
		if c.is_finite() and _search_points[i].distance_to(c) < 1.0:   # a point on the spawn place itself: out toward the map centre
			_search_points[i] = c + _toward_mid(c) * (keepout_m + KEEPOUT_EDGE_M)
		_search_points[i] = keepout_clear(_search_points[i])


## [param p] moved out of the keepout zone: radially from the centre of the circle it is in (toward the map centre when it lies on the
## centre, or when the radial point would be outside the map), repeated while it lands in the circle of a neighbouring place.
func keepout_clear(p: Vector2) -> Vector2:
	if keepout_m <= 0.0:
		return p
	for _pass in KEEPOUT_PASSES:
		var c := _nearest_keepout_centre(p)
		if not c.is_finite():
			break
		var d := p - c
		var dir := d.normalized() if d.length() >= 1.0 else _toward_mid(c)
		var out := c + dir * (keepout_m + KEEPOUT_EDGE_M)
		if _nav.clamp_to_bounds(out) != out:
			out = c + _toward_mid(c) * (keepout_m + KEEPOUT_EDGE_M)
		p = out
	return p


## Match brain hook: the search starts at point [param index] of the search points (modulo their count), so that the bots of a team look
## at different places first.
func set_search_index(index: int) -> void:
	if not _search_points.is_empty():
		_search_idx = index % _search_points.size()


## Match brain hook: think at [param tick] (a tank that stood up again does not wait out the rest of its think interval).
func wake(tick: int) -> void:
	_next_think = tick


## True while [method set_override] is in force.
func override_active() -> bool:
	return _override_on


## The enemy tank ids this bot's player sees now (read in the last `command_for_tick`).
func visible_enemies() -> Array[int]:
	return _visible


## True when the bot's target tank is in sight (both the delayed and the present view) and within its fire range: the gunnery is
## about that tank (a match brain leaves the aim to it).
func has_tank_in_range() -> bool:
	return _target != null and _target.alive and _target.last_seen != null and _target.visible_delayed and _target.visible_now \
			and _dist <= _fire_range(_bound_def.gun)


## [param p] when a hull can stand there (inside the bounds, clear of every obstacle margin), else the nearest such spot on rings of
## [param step_m] up to [param max_m] (8 directions each; in a fixed order), else [param p]. For the match brain's goals.
func free_spot(p: Vector2, max_m: float = 16.0, step_m: float = 4.0) -> Vector2:
	if _nav.point_free(p):
		return p
	var r := step_m
	while r <= max_m + 1.0e-6:
		for k in 8:
			var q := p + Vector2.from_angle(TAU * float(k) / 8.0) * r
			if _nav.point_free(q):
				return q
		r += step_m
	return p


## The farthest the bot fires at now ([method _fire_range] of its gun).
func fire_range() -> float:
	return _fire_range(_bound_def.gun) if _bound_def != null else 0.0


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
	_visible = view_cache.enemies_for(m.state, seat_id) if view_cache != null else Vision.visible_enemies_for(m.state, seat_id)
	if profiler != null:
		profiler.mark(&"d.observe_vision")
	_track_calm(m, me)
	if profiler != null:
		profiler.mark(&"d.observe_calm")
	for tr in _tracks:
		var e := m.state.tanks[tr.enemy_id]
		if not e.alive and not tr.alive:
			# a known wreck: the sight test below could only set `alive = false` again and the sighting stays invisible
			tr.record(BotTrack.blind())
			continue
		# a wreck (or a tank back in the fight) is only news while it is in sight: the bot cannot know otherwise
		# (a wreck is no living enemy: it is seen by the bot's own sight, which a blinding also shortens)
		var in_sight := _visible.has(e.id) if e.alive else Vision.can_see(m.state, seat_id, e.id)
		if in_sight:
			tr.alive = e.alive
		if e.alive and in_sight:
			var s := BotTrack.Sighting.new()
			s.tick = tick
			s.visible = true
			s.pos = e.pos
			s.heading = e.heading
			s.turret_yaw = e.turret_yaw
			s.hp_frac = float(e.hp) / float(e.max_hp)
			tr.record(s)
		else:
			tr.record(BotTrack.blind())   # nothing seen: only `visible == false` is ever read from such a sighting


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
	if focus_lowest_hp:
		var weakest := _lowest_hp_track(me)
		if weakest != null:
			_target = weakest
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
	var cur_in_cover := last_behaviour == COVER
	if _target.visible_delayed:
		_pursued = false
		_update_aim_choice(m, me, ghost)
		if profiler != null:
			profiler.mark(&"d.think_aim_choice")
		if p.angling_skill > 0.0 and tick >= _next_angle:
			_next_angle = tick + p.angle_recompute_ticks
			angle_offset = _pick_angle(me, ghost, _est, m.rules)
			if profiler != null:
				profiler.mark(&"d.think_angle")
	else:
		angle_offset = 0.0
		_clear_shot_picture()
	# retreat first: hurt, the enemy not almost dead, and recently seen
	if hpf < p.retreat_hp_frac and _target.last_seen.hp_frac >= p.finish_hp_frac and age <= p.retreat_memory_ticks:
		last_behaviour = RETREAT
		_retreat_goal(m, me)
		return
	if not _target.visible_delayed:
		# in cover behind a house the enemy is out of sight by design: stay while the gun still reloads (or the hp is low), as
		# long as the enemy was seen lately; otherwise look for it
		if cur_in_cover and age <= p.retreat_memory_ticks and (me.reload_left_s > p.stop_to_fire_s or hpf < p.cover_hp_frac):
			last_behaviour = COVER
			_driver.set_goal(me, _cover_pos)
			return
		_search_think(me)
		return
	var dist := me.pos.distance_to(_est)
	var cur := last_behaviour
	var s_engage := 1.0
	var s_flank := 0.0
	var s_cover := 0.0
	var s_push := 0.0
	if p.flank_trigger_frac > 0.0 and _shot_falls_short():
		if cur == FLANK and me.pos.distance_to(_flank_goal(me, ghost)) > p.arrive_m:
			# a flank under way is finished (not re-judged every think) unless the shot from here penetrates by now
			if _best_frac < p.flank_trigger_frac * p.flank_release_mult:
				s_flank = p.flank_score
		elif _flank_better and _best_frac < p.flank_trigger_frac:
			s_flank = p.flank_score
	# a passive enemy (nobody has shot for `passive_push_s` while it is in sight): close in
	if p.passive_push_ticks > 0 and _calm_ticks >= p.passive_push_ticks and hpf >= p.cover_hp_frac:
		s_push = p.push_score + (p.behaviour_hysteresis if cur == PUSH else 0.0)
	# cover (B058): right after a shot most of the gun's own reload is left; hide when a house is within reach. An hp trigger too.
	var reload_frac := me.reload_left_s / me.def.gun.reload_s
	var wants_reload := reload_frac > p.cover_reload_frac
	var wants_hp := hpf < p.cover_hp_frac
	if cur == COVER and tick < _cover_commit_until and me.pos.distance_to(_cover_pos) > p.arrive_m * p.cover_arrive_mult:
		s_cover = INF   # on the way: finish the move
	elif cur == COVER and me.reload_left_s > p.stop_to_fire_s and hpf >= p.cover_hp_frac and dist <= p.engage_range_m * p.cover_trigger_range_mult \
			and me.pos.distance_to(_cover_pos) <= p.arrive_m * p.cover_arrive_mult:
		s_cover = p.cover_reload_score + p.behaviour_hysteresis   # in cover and still reloading: stay until nearly loaded
	elif (wants_reload or wants_hp) and dist <= p.engage_range_m * p.cover_trigger_range_mult:
		var found_cover := _find_cover(m, me, _est, p.cover_seek_m)
		if profiler != null:
			profiler.mark(&"d.think_cover")
		if found_cover:
			s_cover = (p.cover_reload_score if wants_reload else 0.0) + (p.cover_hp_score if wants_hp else 0.0)
			if cur == COVER:
				s_cover += p.behaviour_hysteresis
	# the shot has been blocked by a house on `line_block_s` consecutive ticks, and still is from here (the sim's own preview): sidestep to
	# a spot with a clear shot (the FLANK behaviour). Cover (reload / hp) wins over it; a sidestep under way is kept until it arrives or
	# `unblock_commit_s` runs out
	var sidestep := false
	if s_cover <= s_engage:   # cover would not be taken anyway
		if _unblock_pos.is_finite() and tick < _unblock_until and me.pos.distance_to(_unblock_pos) > p.arrive_m:
			sidestep = true
		elif _line_ticks >= p.line_block_ticks and tick >= _unblock_retry and not bool(_shot_from(me.pos, me.heading, ghost).get("hits", false)):
			var found_clear := _find_clear_spot(me, ghost, tick)
			if profiler != null:
				profiler.mark(&"d.think_clear_spot")
			if found_clear:
				_unblock_until = tick + p.unblock_commit_ticks
				sidestep = true
			else:
				_unblock_retry = tick + p.unblock_commit_ticks   # nothing found: do not search again at once
	if sidestep:
		s_flank = maxf(s_flank, p.flank_score)
	else:
		_unblock_pos = Vector2.INF
	var next := ENGAGE
	var best := s_engage
	if s_flank > best:
		best = s_flank
		next = FLANK
	if s_push > best:
		best = s_push
		next = PUSH
	if s_cover > best:
		next = COVER
	if next == COVER and cur != COVER:
		_cover_commit_until = tick + p.cover_commit_ticks
		if wants_reload and not wants_hp:
			cover_entries += 1
	if next == FLANK and cur != FLANK:
		_flank_side = 0
	last_behaviour = next
	match next:
		ENGAGE:
			var back := (me.pos - _est).normalized()
			_driver.set_goal(me, _est + back * _engage_range() * p.approach_stop_frac + Vector2(-back.y, back.x) * goal_side_m)
		FLANK:
			_driver.set_goal(me, _unblock_pos if _unblock_pos.is_finite() else _flank_point(me, ghost))
		PUSH:
			_driver.set_goal(me, _push_goal(me, ghost))
		COVER:
			_driver.set_goal(me, _cover_pos)


## Forgets the believed shot (no target in sight): what `BotAbilities` and the fire gate read must not outlive the sighting.
## The shot from here is not worth what a flank would give (P4): not a penetration. An HE gun does damage on a non-penetration
## (`Armour.resolve`: a partial, never a ricochet), so for it the test is the damage itself: below its fire gate `he_min_fire_dmg_frac`.
func _shot_falls_short() -> bool:
	if _bound_def != null and _bound_def.gun.kind_of() == AMMO_HE:
		return _best_frac < profile.he_min_fire_dmg_frac
	return _best_result != "pen"


func _clear_shot_picture() -> void:
	_line_ticks = 0
	_unblock_pos = Vector2.INF
	_lob = {}
	_shot_eval = {}
	_apcr_result = ""


## The track of the enemy tank in sight (as the brain knows it, `reaction_ticks` late) within fire range with the fewest hp left (the hp
## fraction of the sighting times its max hp; ties: nearer, then lower id); null when none is in sight in range ([member focus_lowest_hp]).
func _lowest_hp_track(me: TankState) -> BotTrack:
	var best: BotTrack = null
	var best_hp := INF
	var best_d := INF
	var reach := _fire_range(me.def.gun)
	for tr in _tracks:
		if not tr.alive or tr.last_seen == null or not tr.visible_delayed:
			continue
		var d := me.pos.distance_to(tr.last_seen.pos)
		if d > reach:
			continue
		var hp := tr.last_seen.hp_frac * float(tr.def.max_hp)
		if hp < best_hp - 1.0e-6 or (absf(hp - best_hp) <= 1.0e-6 and d < best_d):
			best = tr
			best_hp = hp
			best_d = d
	return best


func _search_think(me: TankState) -> void:
	last_behaviour = SEARCH
	angle_offset = 0.0
	var goal := Vector2.ZERO
	if _target != null and _target.last_seen != null and not _pursued:
		# toward where the enemy was last seen, but only as close as the fighting distance (ADR 0016: fights at
		# 40-70 m, not at point blank round a house); already that close and it is gone: look elsewhere
		goal = _target.ghost.pos
		var off := me.pos - goal
		var stand := _engage_range() * profile.approach_stop_frac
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
	_driver.set_goal(me, keepout_clear(goal))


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


## [member _high] from the map's current obstacles: the high ones except a breakable tree (it yields to a hull or is crushed and breaks to one shell, no cover to hide behind
## or plan a drive line round; a forest of them is no wall of a drive line either). The sight lines for the flat-shot test come from the map's spatial index ([method _sight_crossed]).
func _collect_high() -> void:
	_high = []
	for ob in _map.obstacles:
		if ob.high and not ob.broken and ob.breakable_kind != &"tree":
			_high.append(ob.poly)


## True when a flat shot along `a -> b` would meet a sight blocker (every standing high obstacle, a tree's canopy included).
func _sight_crossed(a: Vector2, b: Vector2) -> bool:
	return BotLos.line_crossed(a, b, _map.sight_polys_along(a, b))


## Looks for a spot just behind a high obstacle (house, cliff) on the side away from [param enemy_pos], out of the enemy's sight. Sets `_cover_pos`; false when none within [param max_dist] is usable.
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
	for spot in _cover_spots(me, enemy_pos, max_dist):
		var d := me.pos.distance_to(spot)
		if d > max_dist or d >= best:
			continue
		best = d
		_cover_pos = spot
	return best < INF


## Every spot just behind a high obstacle on the side away from [param enemy_pos] that a hull of [param me]'s size could stand at: the
## obstacle is thick enough along the line from the enemy and wide enough across it, the spot is free of obstacles. In the order of
## the obstacles (so the nearest-wins rules of the callers are stable). Ones too far from the bot to have a spot within [param max_dist]
## of it are skipped (a spot lies at most the obstacle's size plus half the hull length plus the gap behind it).
func _cover_spots(me: TankState, enemy_pos: Vector2, max_dist: float) -> Array[Vector2]:
	var p := profile
	var out: Array[Vector2] = []
	var half_len := me.def.hull_length_m * 0.5
	for poly in _high:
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


# --- sidestep out of a blocked line, arcs, push ---------------------------------------------------------------------------------

## Looks for the nearest spot round the bot (rings of `unblock_step_m` up to `unblock_max_m`, `unblock_angles` directions) where the
## hull is free, the enemy is still in the fire range, no house or wreck lies on the straight drive line from the bot to the spot (the
## trip is a straight drive, not a detour round the very house that blocks the line; a spot behind a low wall is fine) and the bot's
## shot from there ends on the enemy ([method _shot_from]). Sets `_unblock_pos`; false when there is none (`_unblock_pos` is then
## INF: the bot stays and the push / flank rules go on). Cached like [method _find_cover] while neither tank moved `cover_cache_m`.
func _find_clear_spot(me: TankState, enemy: TankState, tick: int) -> bool:
	var p := profile
	var c := _unblock_cache
	if not c.is_empty() and tick - int(c["tick"]) < p.cover_cache_ticks and enemy.pos.distance_to(c["enemy"]) < p.cover_cache_m \
			and me.pos.distance_to(c["me"]) < p.cover_cache_m:
		_unblock_pos = c["pos"]
		return _unblock_pos.is_finite()
	_unblock_pos = _search_clear_spot(me, enemy)
	_unblock_cache = {"tick": tick, "enemy": enemy.pos, "me": me.pos, "pos": _unblock_pos}
	return _unblock_pos.is_finite()


func _search_clear_spot(me: TankState, enemy: TankState) -> Vector2:
	var p := profile
	var r := p.unblock_step_m
	while r <= p.unblock_max_m + 1.0e-6:
		for k in p.unblock_angles:
			var spot := me.pos + SimMath.dir(TAU * float(k) / float(p.unblock_angles)) * r
			var d := spot.distance_to(enemy.pos)
			if d > _fire_range(me.def.gun) or not _nav.point_free(spot) or Vision.segment_blocked(me.pos, spot, _high, _state.wrecks):
				continue
			if bool(_shot_from(spot, SimMath.heading_of(enemy.pos - spot), enemy).get("hits", false)):
				return spot
		r += p.unblock_step_m
	return Vector2.INF


## The shot the bot's gun would fly from [param spot] with the hull on [param heading] and the turret on [param enemy] (the
## believed enemy tank), as its team sees the world ([ShotPreview.preview] on a state of just the two tanks and the map):
## `{hits, roof, face, h, reach}`: the shell ends on the enemy, which face it enters (the sim's own [method Shells.tank_hit] on the last
## path segment), the impact angle, and the flight distance. A lob over a house that comes down on the enemy is `hits`.
func _shot_from(spot: Vector2, heading: float, enemy: TankState) -> Dictionary:
	var g := _spot_ghost
	g.pos = spot
	g.heading = heading
	g.turret_yaw = SimMath.heading_of(enemy.pos - g.pivot())
	var view := _spot_view   # one scratch state for all the candidate spots of a search (the preview only reads it)
	if view == null:
		view = MatchState.new()
		view.map = _map
		_spot_view = view
	view.tick = _state.tick
	view.tanks.clear()
	view.tanks.append(g)
	view.tanks.append(enemy)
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


## Where a push goes: the point at the push distance (`push_range_mult` x the fighting distance; the arc class's near limit for
## a lobbing gun) on the line to the enemy, or the bot's own spot when that point is not free.
func _push_goal(me: TankState, enemy: TankState) -> Vector2:
	var near := _engage_range() * profile.push_range_mult
	if not _arc_class.is_empty():
		near = float(_arc_class["range_lo_m"])
	var goal := enemy.pos + (me.pos - enemy.pos).normalized() * near
	return goal if _nav.point_free(goal) else me.pos


# --- aiming and firing -----------------------------------------------------------------------------------------

## Expected result of firing from [param shooter_pos] at the hull centre of [param target] under the hull-target rule
## (ADR 0015): `{dmg, hit_dmg, chance, ricochet_chance, result, part, face}`. The shell is aimed at the hull. `ricochet_chance`
## (0..1) is the target's chance to bounce the shell off its front ([method Armour.expected_vs_tank]: its class, items and Brace,
## all on the HUD; 0 with the feature off). `hit_dmg` is the damage of one hit **weighted by the bounce chance**,
## `damage x (1 - ricochet_chance)` (the damage if it does not bounce, times the share that does not): the fire gate and the
## flank scoring use it (like with like: the enemy's damage on me is per hit too, weighted by my own chance). `dmg` is the
## expected damage: `hit_dmg` times `chance`, the share of shots that can hit at all ([method ShellAim.hit_chance]); it is 0 on a miss
## or a geometric ricochet. `result` stays the geometric result of the plate (`ricochet` = the angle rule, a sure bounce; the
## chance bounce is no `result`). Callers pass the muzzle as [param shooter_pos] where it is the
## shot (the sim's distance); the flank scoring passes a planned hull position. With [param with_chance] false `chance` is 1 and
## `dmg` = `hit_dmg` (the angling model compares armour and the bounce chance, not the hit chance).
func _evaluate(shooter_pos: Vector2, target: TankState, rules: SimRules, gun: GunDef, with_chance: bool = true,
		ammo: String = AMMO_KIND) -> Dictionary:
	var sim_rules: SimRules = rules if with_chance else null
	var e := Armour.expected_vs_tank(gun, shooter_pos, target, rules.armour, ammo, Vector2.INF, sim_rules)
	if not e["hit"]:
		return {"dmg": 0.0, "hit_dmg": 0.0, "chance": 0.0, "ricochet_chance": 0.0, "result": "miss", "part": "", "face": ""}
	var chance := float(e["hit_chance"])
	var bounce := float(e.get("ricochet_chance", 0.0))
	var hit_dmg := float(e["damage"]) * (1.0 - bounce)
	return {"dmg": hit_dmg * chance, "hit_dmg": hit_dmg, "chance": chance, "ricochet_chance": bounce,
		"result": e["result"], "part": e["part"], "face": e["face"]}


## An arcing gun's evaluation [param ev] (from [method _evaluate], the flat-line model) replaced by the shot it would really fly
## ([member _lob], [method _shot_from]): the face the lob comes down on (a roof hit through the thin roof plate) and the impact angle
## there, through the same [method Armour.expected]. [param ev] stays when the gun is a flat one or the lob does not land on the enemy.
func _with_lob(ev: Dictionary, gun: GunDef, ghost: TankState, rules: SimRules) -> Dictionary:
	if _arc_class.is_empty() or not bool(_lob.get("hits", false)) or str(_lob.get("face", "")) == "":
		return ev
	var e := Armour.expected(gun, float(_lob["reach"]), ghost.def, str(_lob["face"]), float(_lob["h"]), rules.armour, AMMO_KIND,
			ghost.mods.ricochet_add)
	var chance := float(ev["chance"])
	var bounce := float(e.get("ricochet_chance", 0.0))
	var out := ev.duplicate()
	out["hit_dmg"] = float(e["damage"]) * (1.0 - bounce)   # weighted by the bounce chance, as in _evaluate
	out["dmg"] = float(out["hit_dmg"]) * chance
	out["ricochet_chance"] = bounce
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
	_see_target_mods(m, ghost)
	var ev := _evaluate(me.muzzle(), ghost, m.rules, gun)
	if not _arc_class.is_empty():
		_lob = _shot_from(me.pos, me.heading, ghost)
		ev = _with_lob(ev, gun, ghost, m.rules)
	_shot_eval = ev
	_apcr_result = ""
	if gun.ammo_def(AMMO_APCR) != null:
		_apcr_result = str(_evaluate(me.muzzle(), ghost, m.rules, gun, true, AMMO_APCR)["result"])
	# like with like: my per-hit damage is compared with the enemy's per-hit damage (`damage_at_offset`) and with the
	# per-hit damage from a flank position
	_best_frac = float(ev["hit_dmg"]) / gun.base_damage()
	_best_result = str(ev["result"])
	_flank_better = false
	if p.flank_trigger_frac > 0.0 and _shot_falls_short():
		var theirs := damage_at_offset(me, ghost, _est, angle_offset, m.rules) / ghost.def.gun.base_damage()
		if theirs - _best_frac >= p.flank_deficit_frac:
			var ef := _evaluate(_flank_goal(me, ghost), ghost, m.rules, gun)
			_flank_better = ef["result"] == "pen" or float(ef["hit_dmg"]) / gun.base_damage() - _best_frac >= p.flank_gain_frac
	_aim_half_w = ghost.def.hull_width_m * 0.5


## The target's Brace points (`mods.ricochet_add`) on its ghost, read from the real tank while it is in sight (a player sees it
## only as the higher bounce chance on the enemy's Alt plate; no braced cue on enemy tanks yet, B-row in design/BUGS.md; out of
## sight the last seen value stays). The items and the class are in the ghost's def already.
func _see_target_mods(m: Match, ghost: TankState) -> void:
	if _target != null and _target.visible_now:
		ghost.mods.ricochet_add = m.state.tanks[_target.enemy_id].mods.ricochet_add


func _prepare_self_ghost(me: TankState, enemy_est: Vector2) -> void:
	_self_ghost.mods.ricochet_add = me.mods.ricochet_add   # my own Brace counts when the enemy's shot is scored
	_self_ghost.pos = me.pos
	_self_ghost.turret_yaw = SimMath.heading_of(enemy_est - me.pos)


## Damage of the enemy gun on the hull of my ghost turned [param offset] off square-on: the enemy aims at my hull
## centre (ADR 0015), and that line decides the face and the angle.
func _hull_damage(enemy_ghost: TankState, offset: float, rules: SimRules) -> float:
	var bearing := SimMath.heading_of(_self_ghost.pos - enemy_ghost.pos)   # enemy -> me
	# my square-on heading faces the enemy: bearing + PI
	_self_ghost.heading = SimMath.wrap_angle(bearing + PI + offset)
	return float(_evaluate(enemy_ghost.muzzle(), _self_ghost, rules, enemy_ghost.def.gun, false)["dmg"])


## The hull offset with the lowest worst-case enemy damage within `max_angle` (smaller angles and the current side win
## ties), only when it gains `angle_min_gain_frac` over square-on; scaled by `angling_skill`.
func _pick_angle(me: TankState, ghost: TankState, enemy_est: Vector2, rules: SimRules) -> float:
	var p := profile
	# a casemate gun cannot leave its arc: the hull is turned to the enemy (movement) and an angle must stay well inside the arc
	var max_angle := minf(p.max_angle_rad, 0.5 * me.def.gun_arc_rad) if me.def.casemate else p.max_angle_rad
	if p.angling_skill <= 0.0 or max_angle <= 0.0:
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
		var phi := max_angle * float(k) / float(p.angle_samples)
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
	_see_target_mods(m, ghost)
	_est = ghost.pos
	var gun := me.def.gun
	var pivot := me.pivot()
	var aim_world := ghost.pos   # the hull centre; the shell's height picks the part
	_dist = pivot.distance_to(aim_world)
	# lead: where the target will be when the shell arrives (scaled by lead_accuracy); the time of flight is the ballistic
	# one (an arcing gun's shell is slow and its path is longer than the straight line), iterated from the lead point
	var v := _target.vel * p.lead_accuracy
	var pred := aim_world
	var aim_h := ShellAim.aimed_height(ghost.def, m.rules)
	var lead_muzzle := me.muzzle()   # (the hull and turret do not move inside this call)
	var t := _flight_time(me, lead_muzzle, pred, aim_h, m.rules)
	for _i in 3:
		pred = aim_world + v * t
		t = _flight_time(me, lead_muzzle, pred, aim_h, m.rules)
	if tick >= _aim_err_until:
		_aim_err = _rng.randf_range(-1.0, 1.0) * p.aim_error_rad
		_aim_err_until = tick + p.aim_error_hold_ticks
	var aim_vec := (pred - pivot).rotated(_aim_err)
	aim_point = pivot + aim_vec
	cmd.aim_point = aim_point
	if profiler != null:
		profiler.mark(&"d.gun_lead")
	var seen := _target.visible_delayed and _target.visible_now
	_lined_up = false
	if not seen:
		fire_block = &"hidden"
		_ready_wait = 0
		return
	if m.state.tanks[_target.enemy_id].spawn_protect_until_tick >= 0:   # B193: the shield is visible; a shot would only be wasted
		fire_block = &"protected"
		_ready_wait = 0
		return
	# a magazine gun mid-clip only waits for the next round of the burst: the bot keeps firing (holds the trigger) while the
	# same gates hold, so the burst goes out at the gun's own rate; the magazine reload (no round left) is a real reload
	var mid_burst := gun.is_magazine() and me.mag_left > 0
	if me.reload_left_s > 0.0 and not mid_burst:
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
	# the world: a house on the way, or an aim point the gun cannot reach, is no shot
	var view := view_cache.view_state(m.state, me.team, _visible) if view_cache != null \
			else ShotPreview.view_state(m.state, me.team, _visible)
	var path := ShotPreview.preview(view, me, aim_point, m.rules)
	if profiler != null:
		profiler.mark(&"d.gun_preview")
	if path["path_blocked"]:
		fire_block = &"line"
		return
	if path["lands_short"]:
		fire_block = &"short"
		return
	var ev := _with_lob(_evaluate(muzzle, ghost, m.rules, gun), gun, ghost, m.rules)
	# the gate is "is a hit worth it" (per-hit damage, weighted by the target's chance to bounce it: `hit_dmg`); how likely a
	# hit is does not stop the shot, and a chance bounce is no refusal by itself, only a sure (geometric) ricochet is. HE does
	# damage on a non-penetration (ADR 0032), so it has its own, lower gate
	var gate := p.he_min_fire_dmg_frac if gun.kind_of() == AMMO_HE else p.min_fire_dmg_frac
	if float(ev["hit_dmg"]) < gate * gun.base_damage() or ev["result"] == "ricochet":
		fire_block = &"result"
		return
	fire_block = &"ok"
	cmd.fire = true
	if me.reload_left_s - m.rules.dt > Gun.RELOAD_EPS:
		return   # mid-burst, the next round not due this tick: the trigger stays held, the sim fires it when its interval is up
	shots_commanded += 1
	if not _arc_class.is_empty() and bool(_lob.get("hits", false)) and _sight_crossed(muzzle, ghost.pos):
		arc_shots_over_cover += 1
	_ready_wait = 0
	_aim_err_until = tick


# --- movement --------------------------------------------------------------------------------------------------

## The fighting distance the bot stands off at: the level's `engage_range_m`, an arcing gun's own sweet-spot distance
## (`arc_classes.<class>.stand_m`) instead.
func _engage_range() -> float:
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


## Seconds a shell of [param me]'s gun fired from [param muzzle] needs to reach [param target] (a point at the aimed height [param aim_h]): the
## horizontal distance from the muzzle over the shell's horizontal speed at the elevation [method Ballistics.launch] picks.
func _flight_time(me: TankState, muzzle: Vector2, target: Vector2, aim_h: float, rules: SimRules) -> float:
	var d := muzzle.distance_to(target)
	return d / Ballistics.hspeed_of(me.def.gun, rules, me.def.muzzle_height_m, d, aim_h)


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


## The keepout centre whose circle [param p] is in (the one it is deepest in), else [constant Vector2.INF].
func _nearest_keepout_centre(p: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_d := keepout_m
	for c in keepout_centers:
		var d := p.distance_to(c)
		if d < best_d:
			best_d = d
			best = c
	return best


func _toward_mid(c: Vector2) -> Vector2:
	var to_mid := (_map.bounds_min + _map.bounds_max) * 0.5 - c
	return to_mid.normalized() if to_mid.length() > 0.01 else Vector2.RIGHT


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
