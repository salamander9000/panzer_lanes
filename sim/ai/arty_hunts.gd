class_name ArtyHunts
extends RefCounted
## Who hunts which revealed deployed gun (design/specs/artillery.md "Bots"), shared by the [MatchBot]s of one match (kept in `MatchState.bot_scratch`, like
## [BotViewCache]: not state, not hashed). Two things live here because no single bot can know them:
## - which seats are bots: every [MatchBot] registers its seat ([method register]); a human seat never does, so it is never chosen as a hunter;
## - the choice: for each revealed, deployed enemy gun in the team's view exactly one hunter, **the nearest living bot of the team whose tank role is in
##   `arty_hunt_roles` and whose hp fraction is at least its recall fraction**, ties by seat id, a bot hunting one gun at a time. The choice is made once
##   per reveal (`revealed_until_tick` of the gun is the stamp: a new shot = a new choice, and the old hunter, no longer chosen, stops), so the bots,
##   which think at different ticks, agree.
## - which bots are **busy** (recall, a shop visit or trip, a fight with something other than the gun): [method set_busy], written by each bot at every think;
##   a busy bot is not picked, and a picked hunter that turns busy is replaced at the next pass. The flags are written in the fixed order the bots are called
##   in, so a pass sees the same flags in every run (a bot that has not thought yet this tick shows its flag from its last think: one think old at most).
## Deterministic: tanks are walked in id order; the Dictionaries are only looked up.

const KEY: String = "arty_hunts"

## seat -> true (the bot seats).
var _bots: Dictionary = {}
## seat -> true while the bot is busy with something that comes before a hunt.
var _busy: Dictionary = {}
## gun tank id -> {hunter: seat (-1 none), stamp: its `revealed_until_tick` when chosen}.
var _entries: Dictionary = {}
## team -> tick of its last [method refresh].
var _pass_tick: Dictionary = {}
## "gun:deploy start tick:seat" -> true: bots that gave this deployment's hunt up.
var _gave_up: Dictionary = {}


## The hunts of [param state] (made on the first call).
static func of(state: MatchState) -> ArtyHunts:
	var h: Variant = state.bot_scratch.get(KEY)
	if h == null:
		h = ArtyHunts.new()
		state.bot_scratch[KEY] = h
	return h as ArtyHunts


## Marks [param seat] as a bot seat (a [MatchBot] does it when it is made).
func register(seat: int) -> void:
	_bots[seat] = true


## Sets whether the bot [param seat] is busy (recall, shop visit / trip, a fight with another tank than the gun): such a bot is not chosen as a hunter.
func set_busy(seat: int, busy: bool) -> void:
	if busy:
		_busy[seat] = true
	else:
		_busy.erase(seat)


## True when [param seat] is played by a [MatchBot].
func is_bot(seat: int) -> bool:
	return _bots.has(seat)


## Chooses the hunters of the revealed deployed guns [param team] sees (once per tick and team; a gun whose choice is still good is left alone).
## [param roles] / [param recall_frac] are the bots' `arty_hunt_roles` and recall fraction.
func refresh(state: MatchState, cache: BotViewCache, team: int, roles: PackedStringArray, recall_frac: float) -> void:
	if int(_pass_tick.get(team, -1)) == state.tick:
		return
	_pass_tick[team] = state.tick
	for t in state.tanks:   # a dead gun has nothing to hunt any more
		if not t.alive and _entries.has(t.id):
			_entries.erase(t.id)
	var guns: Array[TankState] = []
	for id in cache.team_enemies(state, team):
		var g := state.tanks[id]
		if Vision.is_revealed(state, g) and Abilities.is_deployed(g):
			guns.append(g)
	if guns.is_empty():
		return
	var busy: Dictionary = {}
	var todo: Array[TankState] = []
	for g in guns:
		var e: Variant = _entries.get(g.id)
		if e != null and int(e["stamp"]) == g.revealed_until_tick and int(e["hunter"]) >= 0 \
				and _eligible(state, state.tanks[int(e["hunter"])], g, roles, recall_frac) and not busy.has(int(e["hunter"])):
			busy[int(e["hunter"])] = true
		else:
			todo.append(g)
	for g in todo:
		var best := -1
		var best_d := INF
		for t in state.tanks:
			if t.team != team or busy.has(t.id) or not _eligible(state, t, g, roles, recall_frac):
				continue
			var d := t.pos.distance_to(g.pos)
			if d < best_d:
				best_d = d
				best = t.id
		_entries[g.id] = {"hunter": best, "stamp": g.revealed_until_tick}
		if best >= 0:
			busy[best] = true
			for t in state.tanks:   # one hunt per bot: an older (no longer revealed) entry of the same bot is released
				if t.id != g.id and _entries.has(t.id) and int(_entries[t.id]["hunter"]) == best:
					_entries[t.id]["hunter"] = -1


## The gun the bot [param seat] is chosen to hunt (the lowest gun id; -1 = none). It is an entry: the gun may no longer be revealed (a hunt goes on
## to the gun's last position while the entry is the bot's).
func chosen_gun(state: MatchState, seat: int) -> int:
	if _entries.is_empty():
		return -1
	for t in state.tanks:
		if _entries.has(t.id) and int(_entries[t.id]["hunter"]) == seat:
			return t.id
	return -1


## The bot [param seat] gives the hunt of [param gun] up (time, arrived, hurt): it is not chosen again for this deployment of the gun.
func give_up(gun: TankState, seat: int) -> void:
	_gave_up[_key(gun, seat)] = true


func _eligible(state: MatchState, t: TankState, gun: TankState, roles: PackedStringArray, recall_frac: float) -> bool:
	return t.alive and _bots.has(t.id) and not _busy.has(t.id) and t.team != gun.team and Abilities.deploy_phase(t) == "" and roles.has(t.def.role) \
			and float(t.hp) / float(maxi(t.max_hp, 1)) >= recall_frac and not _gave_up.has(_key(gun, t.id))


func _key(gun: TankState, seat: int) -> String:
	var s := Abilities.status(gun, Abilities.STATUS_DEPLOY)
	return "%d:%d:%d" % [gun.id, s.start_tick if s != null else -1, seat]
