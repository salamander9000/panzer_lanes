class_name CrewVoiceLogic
extends RefCounted
## The decisions of the crew voice (view only, `data/view/crew_voice.json`, spec design/specs/crew_voice.md), without any node, clock or file:
## **what** was said (sim events and the own tank's state changes -> callout ids), **whether** it is played (per-callout cooldown, chance,
## the global cap with priorities and interruption, a dead own tank) and nothing else. [CrewVoice] feeds it and plays the clips. Time is
## passed in ([param now_s] = sim ticks x dt), randomness comes from the view RNG that is passed in; the sim is never touched.
##
## Mapping, own tank only (table in the spec): `shot_fired` -> fire; reload done -> loaded; own shell hit on another team's tank / unit
## (`hit_results.dealt`) -> hit_dealt / ricochet; own shell that ended on ground / obstacle / range -> miss; a shell hit on the own tank
## (`hit_results.taken`) -> hit_taken; own hp falling below a threshold -> engine_hit / on_fire; own tank destroyed -> bailout; an enemy tank
## or wave vehicle destroyed by the own tank -> kill; an enemy newly in sight -> spotted; match start and respawn -> move_out; forward drive
## released -> halt; reverse commanded -> reverse. `target` and `reloading` are not mapped (no cheap signal).

var _cfg: Dictionary
var _callouts: Dictionary
var _cap: Dictionary
var _last_play: Dictionary = {}          # callout -> now_s of its last start
var _playing: Array[Dictionary] = []     # {id, callout, priority, until_s}
var _next_id: int = 1
var _last_start_s: float = -INF
var _last_start_priority: float = -INF
var _prev: Dictionary = {}               # the last sample (see [method sample_callouts]); empty before the first
## False while the own tank is dead (only callouts with `plays_when_dead` pass). Set by the caller each step.
var alive: bool = true
## False when no voice set plays (the "off" set): nothing passes.
var enabled: bool = true
## Lines started since [method reset].
var played: int = 0
## Reason -> how many callouts were suppressed for it (`cooldown`, `busy`, `gap`, `chance`, `dead`, `off`).
var suppressed: Dictionary = {}


## [param cfg] = `crew_voice.json`.
func _init(cfg: Dictionary) -> void:
	_cfg = cfg
	_callouts = cfg["callouts"]
	_cap = cfg["cap"]


## Forgets the cooldowns, the playing lines and the cap's gap (a switched voice set), but not the last sample or the counters.
func reset_timers() -> void:
	_last_play.clear()
	_playing.clear()
	_last_start_s = -INF
	_last_start_priority = -INF


## Forgets every cooldown, playing line, sample and counter (a new match).
func reset() -> void:
	_last_play.clear()
	_playing.clear()
	_next_id = 1
	_last_start_s = -INF
	_last_start_priority = -INF
	_prev = {}
	alive = true
	played = 0
	suppressed.clear()


# --- what was said ---------------------------------------------------------------------------------------------------------------------

## The callouts of one step's [param events] for the own tank [param own_id] of team [param own_team]. [param tank_team] / [param unit_team]
## are `Callable(id: int) -> int` giving the team of a tank / wave unit (-1 = unknown, never an enemy). Event order is kept; use
## [method order] before deciding.
func event_callouts(events: Array[SimEvent], own_id: int, own_team: int, tank_team: Callable, unit_team: Callable) -> Array[String]:
	var out: Array[String] = []
	var results: Dictionary = _cfg["hit_results"]
	for e in events:
		var d := e.data
		match e.type:
			&"shot_fired":
				if int(d["tank"]) == own_id:
					out.append("fire")
			&"shell_hit", &"splash_hit":
				var result := String(d["result"])
				var target := int(d["target"])
				if target == own_id:
					var taken: Dictionary = results["taken"]
					if taken.has(result):
						out.append(String(taken[result]))
				elif int(d["owner"]) == own_id and int(d.get("owner_unit", -1)) < 0:
					var team: int = int(tank_team.call(target)) if target >= 0 else int(unit_team.call(int(d.get("unit", -1))))
					var dealt: Dictionary = results["dealt"]
					if team >= 0 and team != own_team and dealt.has(result):
						out.append(String(dealt[result]))
			&"shell_expired":
				if int(d["owner"]) == own_id and int(d.get("owner_unit", -1)) < 0 and String(d["reason"]) in (_cfg["miss_reasons"] as Array):
					out.append("miss")
			&"tank_destroyed":
				var victim := int(d["tank"])
				if victim == own_id:
					out.append("bailout")
				elif int(d["by"]) == own_id and not d.has("by_unit") and int(tank_team.call(victim)) != own_team:
					out.append("kill")
			&"unit_destroyed":
				if int(d["killer_tank"]) == own_id and not bool(d["structure"]) and int(d["team"]) != own_team:
					out.append("kill")
	return out


## The callouts of the own tank's state change since the previous sample ([param s]: `{alive, clip_ready, reload_left_s, hp, max_hp,
## throttle, speed, seen: Array[int]}`; `clip_ready` = a one-shot gun, or a magazine gun with a full clip). The first sample only
## starts the match (move_out); a tank that is alive again after being dead is a respawn (move_out). Nothing is said while it is dead.
func sample_callouts(s: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var was: Dictionary = _prev
	_prev = s
	if was.is_empty():
		if bool(s["alive"]):
			out.append("move_out")
		return out
	if not bool(s["alive"]):
		return out
	if not bool(was["alive"]):
		out.append("move_out")
		return out
	if float(was["reload_left_s"]) > Gun.RELOAD_EPS and float(s["reload_left_s"]) <= Gun.RELOAD_EPS and bool(s["clip_ready"]):
		out.append("loaded")
	for id: int in s["seen"]:
		if id not in (was["seen"] as Array):
			out.append("spotted")
			break
	var below := _hp_crossing(was, s)
	if below != "":
		out.append(below)
	var drive: Dictionary = _cfg["drive"]
	var t_before := float(was["throttle"])
	var t_now := float(s["throttle"])
	if t_now <= float(drive["reverse_throttle"]) and t_before > float(drive["reverse_throttle"]):
		out.append("reverse")
	elif t_before >= float(drive["forward_throttle"]) and absf(t_now) <= float(drive["halt_throttle"]) \
			and absf(float(s["speed"])) >= float(drive["halt_min_speed_mps"]):
		out.append("halt")
	return out


## The most severe `hp_thresholds` entry the hp fraction fell below between [param was] and [param now] ("" for none, or when the tank is dead).
func _hp_crossing(was: Dictionary, now: Dictionary) -> String:
	if int(now["hp"]) <= 0:
		return ""
	var before := float(was["hp"]) / float(maxi(int(was["max_hp"]), 1))
	var after := float(now["hp"]) / float(maxi(int(now["max_hp"]), 1))
	var best := ""
	var best_frac := INF
	for t: Dictionary in _cfg["hp_thresholds"]:
		var frac := float(t["below_frac"])
		if before >= frac and after < frac and frac < best_frac:
			best = String(t["callout"])
			best_frac = frac
	return best


## [param callouts] without duplicates, the highest priority first (same priority: the order they came in).
func order(callouts: Array[String]) -> Array[String]:
	var unique: Array[String] = []
	for c in callouts:
		if c not in unique:
			unique.append(c)
	var indexed: Array = []
	for i in unique.size():
		indexed.append([unique[i], i])
	indexed.sort_custom(func(a: Array, b: Array) -> bool:
		var pa := priority_of(a[0])
		var pb := priority_of(b[0])
		return pa > pb or (pa == pb and int(a[1]) < int(b[1])))
	var out: Array[String] = []
	for pair: Array in indexed:
		out.append(String(pair[0]))
	return out


## The priority of [param callout] (`-INF` for an unknown one).
func priority_of(callout: String) -> float:
	return float((_callouts[callout] as Dictionary)["priority"]) if _callouts.has(callout) else -INF


# --- whether it is played --------------------------------------------------------------------------------------------------------------

## May [param callout] start now ([param now_s])? Returns `{play: bool, reason: String, interrupt: Array[int]}`; `reason` is "ok" or why not:
## `unknown`, `off`, `dead`, `cooldown`, `busy` (the cap is full and nothing playing is low enough to cut), `gap` (`min_gap_s` since the last
## start), `chance`. The chance is rolled last with [param rng] (not at all for chance 1), so a refused callout never uses the RNG.
## `interrupt` = ids of the playing lines to cut; pass them on to [method commit] when the line really starts.
func decide(callout: String, now_s: float, rng: RandomNumberGenerator) -> Dictionary:
	if not _callouts.has(callout):
		return _refuse("unknown")
	var c: Dictionary = _callouts[callout]
	if not enabled:
		return _refuse("off")
	if not alive and not bool(c.get("plays_when_dead", false)):
		return _refuse("dead")
	_prune(now_s)
	if now_s - float(_last_play.get(callout, -INF)) < float(c["cooldown_s"]):
		return _refuse("cooldown")
	var priority := float(c["priority"])
	var delta := float(_cap["interrupt_min_priority_delta"])
	var interrupt: Array[int] = []
	if _playing.size() >= int(_cap["max_concurrent"]):
		var lowest: Dictionary = _playing[0]
		for p in _playing:
			if float(p["priority"]) < float(lowest["priority"]):
				lowest = p
		if priority - float(lowest["priority"]) >= delta:
			interrupt.append(int(lowest["id"]))
		else:
			return _refuse("busy")
	if now_s - _last_start_s < float(_cap["min_gap_s"]) and priority - _last_start_priority < delta:
		return _refuse("gap")
	var chance := float(c["chance"])
	if chance < 1.0 and rng.randf() >= chance:
		return _refuse("chance")
	return {"play": true, "reason": "ok", "interrupt": interrupt}


## Registers a line that really starts now: cuts the [param interrupt] lines, starts the callout's cooldown and the gap. Returns the id of the
## playing entry (give it to [method finish] when the clip ends). [param length_s] = the clip's length.
func commit(callout: String, now_s: float, length_s: float, interrupt: Array[int] = []) -> int:
	for id in interrupt:
		finish(id)
	var entry := {"id": _next_id, "callout": callout, "priority": float((_callouts[callout] as Dictionary)["priority"]),
		"until_s": now_s + maxf(length_s, 0.0)}
	_next_id += 1
	_playing.append(entry)
	_last_play[callout] = now_s
	_last_start_s = now_s
	_last_start_priority = float(entry["priority"])
	played += 1
	return int(entry["id"])


## The playing entry [param id] ended (or was cut): its slot is free.
func finish(id: int) -> void:
	for i in _playing.size():
		if int(_playing[i]["id"]) == id:
			_playing.remove_at(i)
			return


## Callouts of the lines that are playing now (for the log and the tests).
func playing_callouts() -> Array[String]:
	var out: Array[String] = []
	for p in _playing:
		out.append(String(p["callout"]))
	return out


func _prune(now_s: float) -> void:
	for i in range(_playing.size() - 1, -1, -1):
		if float(_playing[i]["until_s"]) <= now_s:
			_playing.remove_at(i)


func _refuse(reason: String) -> Dictionary:
	suppressed[reason] = int(suppressed.get(reason, 0)) + 1
	return {"play": false, "reason": reason, "interrupt": [] as Array[int]}
