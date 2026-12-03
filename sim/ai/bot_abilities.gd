class_name BotAbilities
extends RefCounted
## When a bot uses its Q / E ability (roadmap 2.4, `data/ai/abilities.json`; design/specs/ai_and_balance.md). One instance
## per [DuelBot]. The bot may only use what a player knows: its own tank, the enemies it sees
## ([method Vision.visible_enemies_for]), the allies' health bars and the damage it took (its own hp dropping).
##
## [codeblock]
## var ba := BotAbilities.new(db.ai("abilities").get("rules", {}))
## ba.update(m.state, me, Vision.visible_enemies_for(m.state, me.id), &"engage", fire_range_m)   # every tick
## cmd.ability = ba.choose(m.state, me)                                                         # "", "Q" or "E"
## [/codeblock]
##
## **Conditions** (the `when` of a rule; parameters in the rule): `retreating` (behaviour is retreat, or hp below `hp_frac`),
## `taking_fire` (hit within `recent_s`, or a visible enemy within the gun's fire range), `holding_still` (stationary, and no
## enemy visible or taking cover), `allies_hurt` (HP missing on living allies within the ability's `radius_m` with a
## clear line, itself included, at least `missing_frac` of its own max HP), `after_turn` (the hull turned at least `turn_deg`
## net within `window_s`, reload left at most `reload_left_s`, an enemy in fire range), `front_shot` (an enemy in fire range,
## reload left at most `reload_left_s`, and the bot stands within `front_arc_deg` either side of the enemy's hull heading),
## `front_threat` (Brace: the nearest visible enemy is in fire range and lies within `front_arc_deg` either side of the bot's own hull
## heading, so its shot lands on the bot's front or a glancing side, and the bot was hit within `recent_s` or an enemy in sight
## was seen firing within `recent_s`, [member BotAbilities.Picture.ticks_since_flash]),
## `shot_ready` (an enemy in fire range, reload left at most `reload_left_s`), `moving_shot` (as `shot_ready`, and the hull
## moves), `watching` (stationary, no enemy visible), `screening` (the Smoke Shell: an enemy in sight and the bot retreating /
## below `hp_frac`, or hit within `recent_s` with more than `reload_min_s` of reload left; aimed `place_frac` of the way to the
## enemy, [method target_for]), `never`. "Enemy" = the nearest visible one.
##
## **2.6 conditions** (they read the [BotAbilities.Picture] the bot passes to [method update]): `withdrawing` (retreating, or crossing
## open ground: behaviour `cover` / `push`, the hull moves, at least `min_goal_m` still to go, and hit within `recent_s`
## or an enemy in sight seen firing within `recent_s`), `hit_recently` (hit within `recent_s`), `holding_spot` (stationary
## in behaviour `cover`), `front_shot` (now also: lined up, the shot would hit the front for a pen / partial, and the
## enemy is neither blinded nor still immune to blinding), `hvap_needed` (a shot is ready, the gun's normal ammunition would not
## penetrate the face it would hit but the `apcr` would), `precise_shot` (a shot is lined up and the target is at least
## `min_range_m` away), `advancing` (behaviour `push`, the hull moves, a shot is ready).

## What the bot knows about its shot and its trip this tick, filled by [DuelBot] (all things its player sees on the screen).
class Picture extends RefCounted:
	## Metres from the hull to its movement goal.
	var goal_dist: float = 0.0
	## An enemy is in sight, in fire range, and the turret is on the aim point (the bot could fire when loaded).
	var lined_up: bool = false
	## Metres to the believed target.
	var target_dist: float = 0.0
	## Ticks since an enemy in sight was seen firing (the muzzle-flash proxy, [DuelBot]); a large number = not lately.
	var ticks_since_flash: int = 1000000
	## Result and face of the shot from here (`pen` / `partial` / ...; `front` / `side` / ...), "" when unknown.
	var shot_result: String = ""
	var shot_face: String = ""
	## The gun has an `apcr` table, and the result of that round on the same aim (`pen` = penetrates).
	var has_apcr: bool = false
	var apcr_result: String = ""

var _rules: Dictionary = {}
var _state: MatchState = null
var _me: TankState = null
var _behaviour: StringName = &""
var _enemy: TankState = null
var _enemy_in_range: bool = false
var _stationary: bool = false
var _last_hp: int = -1
var _last_hit_tick: int = -1000000
var _pic: Picture = Picture.new()
var _last_heading: float = 0.0
var _have_heading: bool = false
## Signed hull turn per tick (rad), newest last.
var _turns: Array[float] = []
var _max_turns: int = 0


## [param rules] = `db.ai("abilities")["rules"]` (ability id -> `{when, ...params}`); empty = the bot never uses one.
func _init(p_rules: Dictionary = {}) -> void:
	_rules = p_rules


## Ability id -> the rule dictionary the bot follows.
func rules() -> Dictionary:
	return _rules


## Reads this tick's picture; call every tick before [method choose]. [param visible] = ids from
## [method Vision.visible_enemies_for], [param behaviour] = the bot's current behaviour (`retreat`, `cover`, ...),
## [param fire_range_m] = the farthest it fires at.
func update(state: MatchState, me: TankState, visible: Array[int], behaviour: StringName, fire_range_m: float,
		picture: Picture = null) -> void:
	_state = state
	_me = me
	_behaviour = behaviour
	_pic = picture if picture != null else Picture.new()
	if _last_hp >= 0 and me.hp < _last_hp:
		_last_hit_tick = state.tick
	_last_hp = me.hp
	var ar := state.ability_rules
	_stationary = ar != null and Abilities.is_stationary(me, ar)
	if _have_heading and ar != null:
		_turns.append(SimMath.angle_diff(_last_heading, me.heading))
		if _max_turns == 0:
			_max_turns = _longest_window_ticks(ar)
		while _turns.size() > _max_turns:
			_turns.remove_at(0)
	_last_heading = me.heading
	_have_heading = true
	_enemy = null
	_enemy_in_range = false
	var best := INF
	for id in visible:
		if id < 0 or id >= state.tanks.size():
			continue
		var e := state.tanks[id]
		if not e.alive or e.team == me.team:
			continue
		var d := me.pos.distance_squared_to(e.pos)
		if d < best:
			best = d
			_enemy = e
	if _enemy != null:
		_enemy_in_range = me.pos.distance_to(_enemy.pos) <= fire_range_m


## "Q" or "E": the first slot whose ability is usable now ([method Abilities.refusal] is empty: unlocked, off cooldown,
## not active, ...) and whose rule's condition holds; `""` = none this tick. Needs [method update] first.
func choose(state: MatchState, me: TankState) -> String:
	if _state == null or state.ability_rules == null:
		return ""
	for slot in ["Q", "E"]:
		var id := Abilities.slot_ability(me, slot)
		if id == "" or not _rules.has(id):
			continue
		if Abilities.refusal(state, me, slot) != "":
			continue
		if holds(id):
			return slot
	return ""


## True when the condition of ability [param id]'s rule holds in the picture of the last [method update].
func holds(id: String) -> bool:
	if _state == null or _me == null or not _rules.has(id):
		return false
	var rule: Dictionary = _rules[id]
	var ar := _state.ability_rules
	match str(rule.get("when", "never")):
		"retreating":
			return _behaviour == &"retreat" or _hp_frac() < float(rule["hp_frac"])
		"withdrawing":
			return _behaviour == &"retreat" or _hp_frac() < float(rule["hp_frac"]) or _crossing(rule, ar)
		"hit_recently":
			return _hit_within(ar.ticks(float(rule["recent_s"])))
		"holding_spot":
			return _stationary and _behaviour == &"cover"
		"hvap_needed":
			return _shot_soon(float(rule["reload_left_s"])) and _pic.has_apcr and _pic.shot_result != "pen" \
					and _pic.apcr_result == "pen"
		"precise_shot":
			return _shot_soon(float(rule["reload_left_s"])) and _pic.lined_up \
					and _pic.target_dist >= float(rule["min_range_m"])
		"advancing":
			return _behaviour == &"push" and not _stationary and _shot_soon(float(rule["reload_left_s"]))
		"taking_fire":
			return _hit_within(ar.ticks(float(rule["recent_s"]))) or _enemy_in_range
		"holding_still":
			return _stationary and (_enemy == null or _behaviour == &"cover")
		"allies_hurt":
			return _missing_frac(float(ar.params(id).get("radius_m", 0.0))) >= float(rule["missing_frac"])
		"after_turn":
			return _turned_deg(ar.ticks(float(rule["window_s"]))) >= float(rule["turn_deg"]) \
					and _shot_soon(float(rule["reload_left_s"]))
		"front_shot":
			return _shot_soon(float(rule["reload_left_s"])) and _in_front_arc(float(rule["front_arc_deg"])) \
					and _pic.lined_up and _pic.shot_face == "front" and (_pic.shot_result == "pen" or _pic.shot_result == "partial") \
					and _blindable(_enemy)
		"front_threat":
			return _front_threat(ar.ticks(float(rule["recent_s"])), float(rule["front_arc_deg"]))
		"shot_ready":
			return _shot_soon(float(rule["reload_left_s"]))
		"moving_shot":
			return not _stationary and _shot_soon(float(rule["reload_left_s"]))
		"watching":
			return _stationary and _enemy == null
		"screening":
			return _screening(rule, ar)
	return false


## The world point the ability [param id] is aimed at (the command's `ability_target`; only the Smoke Shell is aimed): the
## point `place_frac` of the way from the bot to the nearest visible enemy, so the cloud lands between them. The bot's own
## position when there is no enemy or the ability takes no target.
func target_for(id: String) -> Vector2:
	if _me == null:
		return Vector2.ZERO
	if _enemy == null or not _rules.has(id) or str(_rules[id].get("when", "")) != "screening":
		return _me.pos
	return _me.pos.lerp(_enemy.pos, float(_rules[id]["place_frac"]))


## Smoke Shell: an enemy in sight and the bot is losing the exchange (retreating, or hp below `hp_frac`) or exposed (hit within
## `recent_s` while its gun still has more than `reload_min_s` to reload: it cannot answer, so it breaks the enemy's line).
func _screening(rule: Dictionary, ar: AbilityRules) -> bool:
	if _enemy == null:
		return false
	var losing := _behaviour == &"retreat" or _hp_frac() < float(rule["hp_frac"])
	var exposed := _hit_within(ar.ticks(float(rule["recent_s"]))) and _me.reload_left_s > float(rule["reload_min_s"])
	return losing or exposed


## Crossing open ground to a spot: on the way (`cover`, `push`) with the hull moving and at least `min_goal_m` to go,
## and **under fire**: hit within `recent_s`, or an enemy in sight fired within `recent_s` (its muzzle flash, [member
## BotAbilities.Picture.ticks_since_flash]). An enemy merely in range is not enough: a bot that pushes a passive player pops no smoke.
func _crossing(rule: Dictionary, ar: AbilityRules) -> bool:
	if _behaviour != &"cover" and _behaviour != &"push":
		return false
	if _stationary or _pic.goal_dist < float(rule["min_goal_m"]):
		return false
	var recent := ar.ticks(float(rule["recent_s"]))
	return _hit_within(recent) or (_enemy != null and _pic.ticks_since_flash <= recent)


## True when [param e] (a tank in sight) can be blinded now: not blinded already and not in the recovery immunity that follows
## (a player sees the blinding and counts the immunity seconds after it).
func _blindable(e: TankState) -> bool:
	if e == null or Abilities.is_blinded(e):
		return false
	return _state.tick >= int(e.immune_until.get(Abilities.STATUS_BLINDED, 0))


func _hp_frac() -> float:
	return float(_me.hp) / float(_me.max_hp)


func _hit_within(ticks: int) -> bool:
	return _state.tick - _last_hit_tick <= ticks


## An enemy in fire range and the gun loaded within [param reload_left_s].
func _shot_soon(reload_left_s: float) -> bool:
	return _enemy_in_range and _me.reload_left_s <= reload_left_s


## Net hull turn (degrees, absolute) over the last [param ticks] ticks.
func _turned_deg(ticks: int) -> float:
	var sum := 0.0
	for i in mini(ticks, _turns.size()):
		sum += _turns[_turns.size() - 1 - i]
	return rad_to_deg(absf(sum))


## True when the bot stands within [param arc_deg] either side of the nearest enemy's hull heading (its front, where
## the enemy's front plate faces).
func _in_front_arc(arc_deg: float) -> bool:
	if _enemy == null:
		return false
	var bearing := SimMath.heading_of(_me.pos - _enemy.pos)
	return rad_to_deg(absf(SimMath.angle_diff(_enemy.heading, bearing))) <= arc_deg


## Brace: the nearest visible enemy in fire range is ahead of the hull (within [param arc_deg] either side of the bot's heading,
## where the plates are thick and the chance bounce counts) and is shooting: the bot was hit within [param recent_ticks] or an enemy in sight
## was seen firing within them (what a player sees: the damage numbers and the muzzle flash).
func _front_threat(recent_ticks: int, arc_deg: float) -> bool:
	if not _enemy_in_range or _enemy == null:
		return false
	var bearing := SimMath.heading_of(_enemy.pos - _me.pos)   # me -> enemy
	if rad_to_deg(absf(SimMath.angle_diff(_me.heading, bearing))) > arc_deg:
		return false
	return _hit_within(recent_ticks) or _pic.ticks_since_flash <= recent_ticks


## HP missing on living allies (itself included) within [param radius_m] with a clear line, as a share of its own max HP.
func _missing_frac(radius_m: float) -> float:
	var missing := 0
	for t in _state.tanks:
		if not t.alive or t.team != _me.team:
			continue
		if t.id != _me.id and (t.pos.distance_to(_me.pos) > radius_m or not Vision.line_clear(_state, _me, t)):
			continue
		missing += t.max_hp - t.hp
	return float(missing) / float(_me.max_hp)


func _longest_window_ticks(ar: AbilityRules) -> int:
	var longest := 1
	for id: String in _rules:
		var rule: Dictionary = _rules[id]
		if rule.has("window_s"):
			longest = maxi(longest, ar.ticks(float(rule["window_s"])))
	return longest
