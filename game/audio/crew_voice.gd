class_name CrewVoice
extends Node
## The crew of the OWN tank talking (view only, spec design/specs/crew_voice.md): first person, flat (not positional), one line at a time.
## Fed once per sim step by the duel with the step's events and the enemy tanks the player sees ([method on_step]); [CrewVoiceLogic] decides
## what is said and whether the cap lets it through, [CrewVoiceBanks] holds the clips of the chosen voice set; this node only picks a take,
## loads the stream and plays it on the Voice bus of [AudioMix]. Nothing here touches the sim; it is silent for the "off" set, and a set that
## has no clip for a callout just says nothing for it.
##
## Every played line prints `[crew_voice] play <callout> set=<id> bank=<bank> file=<file>` (a headless run is silent, the log is the evidence).

## A line started: `callout`, `set_id`, `bank_id`, full `file` path.
signal line_played(callout: String, set_id: String, bank_id: String, file: String)

## More log: every callout the cap, a cooldown or a chance roll held back.
var verbose: bool = false
## The lines played since [method setup], newest last (capped at [constant HISTORY_MAX]): `{callout, set, bank, file, tick}`.
var history: Array[Dictionary] = []
const HISTORY_MAX: int = 64

var _cfg: Dictionary
var _match: Match
var _db: DataDB
var _own_id: int = 0
var _rng := RandomNumberGenerator.new()
var _logic: CrewVoiceLogic
var _sets: Array[Dictionary] = []
var _set_id: String = CrewVoiceBanks.OFF
var _bus: String = AudioMix.MASTER_BUS
var _tick_dt: float = 1.0 / 30.0
var _streams: Dictionary = {}           # file path -> AudioStream (null = unreadable)
var _last_take: Dictionary = {}         # "<bank>/<callout>" -> index of the take played last
var _active: Dictionary = {}            # logic entry id -> AudioStreamPlayer


## [param cfg] = `view/crew_voice.json`; [param sets] = [method CrewVoiceBanks.discover]; [param set_id] = the voice set to start with
## (an id of [param sets], else "off"); [param mix] = `audio.json` `mix` (empty: everything on Master).
func setup(match: Match, db: DataDB, cfg: Dictionary, sets: Array[Dictionary], set_id: String, mix: Dictionary, own_id: int,
		view_seed: int) -> void:
	_match = match
	_db = db
	_cfg = cfg
	_sets = sets
	_own_id = own_id
	_rng.seed = view_seed
	_tick_dt = match.rules.dt
	_logic = CrewVoiceLogic.new(cfg)
	_bus = AudioMix.MASTER_BUS if mix.is_empty() else AudioMix.bus_name(mix, String(cfg["bus"]))
	set_voice_set(set_id)


## Switches the voice set live (an unknown id = "off"): the line that is playing is cut and the cooldowns start again.
func set_voice_set(id: String) -> void:
	_set_id = id if not CrewVoiceBanks.set_by_id(_sets, id).is_empty() else CrewVoiceBanks.OFF
	stop_all()
	_logic.reset_timers()
	_last_take.clear()
	_logic.enabled = _set_id != CrewVoiceBanks.OFF
	print("[crew_voice] set=%s%s" % [_set_id, "" if id == _set_id else " (requested '%s')" % id])


## The voice set in use.
func voice_set() -> String:
	return _set_id


## The decision logic (tests read its counters).
func logic() -> CrewVoiceLogic:
	return _logic


## Lines started since [method setup].
func lines_played() -> int:
	return _logic.played


## Stops every line that is playing.
func stop_all() -> void:
	for id: int in _active:
		var p: AudioStreamPlayer = _active[id]
		if is_instance_valid(p):
			p.stop()
			p.queue_free()
	_active.clear()


## One step: the sim [param events] of the tick and the ids of the enemy tanks the player sees now ([param seen], `SightView.seen`).
func on_step(events: Array[SimEvent], seen: Array[int]) -> void:
	var own := _match.state.tanks[_own_id]
	var clip_ready := not own.def.gun.is_magazine() or own.mag_left == own.def.gun.mag_rounds
	_logic.alive = own.alive
	var found := _logic.event_callouts(events, _own_id, own.team, _tank_team, _unit_team)
	found.append_array(_logic.sample_callouts({"alive": own.alive, "clip_ready": clip_ready, "reload_left_s": own.reload_left_s,
		"hp": own.hp, "max_hp": own.max_hp, "throttle": own.throttle, "speed": own.speed, "seen": seen}))
	if found.is_empty() or not _logic.enabled:
		return
	var now_s := float(_match.state.tick) * _tick_dt
	for callout in _logic.order(found):
		_try(callout, now_s)


## A short line of the chosen set, flat, also while the game is paused (the Voice slider's preview): the first of `spotted`, `hit_dealt`,
## `move_out` the language bank has. Ignores the cap and the cooldowns. False when nothing played (set off, or no such clip).
func preview() -> bool:
	var bank := _bank()
	if bank.is_empty():
		return false
	for callout in ["spotted", "hit_dealt", "move_out", "kill", "hit_taken"]:
		var files: Array = (bank["callouts"] as Dictionary).get(callout, [])
		if files.is_empty():
			continue
		var file: String = files[_rng.randi_range(0, files.size() - 1)]
		var stream := _stream(file)
		if stream == null:
			continue
		var p := _make_player(stream)
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()
		print("[crew_voice] preview %s set=%s bank=%s file=%s" % [callout, _set_id, bank["bank_id"], file])
		return true
	return false


func _exit_tree() -> void:
	stop_all()


## Plays [param callout] when the set has a clip for it and the logic allows it.
func _try(callout: String, now_s: float) -> void:
	var bank := _bank()
	if bank.is_empty():
		return
	var files: Array = (bank["callouts"] as Dictionary).get(callout, [])
	if files.is_empty():
		return   # this bank has no line for it: silence, not another language
	var d := _logic.decide(callout, now_s, _rng)
	if not bool(d["play"]):
		if verbose:
			print("[crew_voice] hold %s (%s) set=%s" % [callout, d["reason"], _set_id])
		return
	var key := "%s/%s" % [bank["bank_id"], callout]
	var take := CrewVoiceBanks.choose_take(files.size(), int(_last_take.get(key, -1)), _rng)
	var file: String = files[take]
	var stream := _stream(file)
	if stream == null:
		return
	_last_take[key] = take
	var cut: Array[int] = []
	cut.assign(d["interrupt"])
	for cut_id in cut:
		_stop_entry(cut_id)
	var id := _logic.commit(callout, now_s, stream.get_length(), cut)
	var p := _make_player(stream)
	add_child(p)
	_active[id] = p
	p.finished.connect(func() -> void: _on_finished(id, p))
	p.play()
	print("[crew_voice] play %s set=%s bank=%s file=%s" % [callout, _set_id, bank["bank_id"], file])
	history.append({"callout": callout, "set": _set_id, "bank": String(bank["bank_id"]), "file": file, "tick": _match.state.tick})
	if history.size() > HISTORY_MAX:
		history.remove_at(0)
	line_played.emit(callout, _set_id, String(bank["bank_id"]), file)


func _on_finished(id: int, p: AudioStreamPlayer) -> void:
	_logic.finish(id)
	_active.erase(id)
	if is_instance_valid(p):
		p.queue_free()


func _stop_entry(id: int) -> void:
	var p: AudioStreamPlayer = _active.get(id)
	_active.erase(id)
	if p != null and is_instance_valid(p):
		p.stop()
		p.queue_free()


func _make_player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = _bus
	p.volume_db = float(CrewVoiceBanks.set_by_id(_sets, _set_id).get("volume_db", 0.0))
	p.stream = stream
	return p


## The bank of the current set for the own tank's nation (empty for "off").
func _bank() -> Dictionary:
	var vset := CrewVoiceBanks.set_by_id(_sets, _set_id)
	if vset.is_empty() or _set_id == CrewVoiceBanks.OFF:
		return {}
	var nation := String(_db.tank(_match.state.tanks[_own_id].tank_id).get("nation", ""))
	return CrewVoiceBanks.bank_for_language(vset, CrewVoiceBanks.choose_language(vset, nation, _cfg["language_by_nation"]))


func _stream(file: String) -> AudioStream:
	if not _streams.has(file):
		_streams[file] = CrewVoiceBanks.load_stream(file)
	return _streams[file]


func _tank_team(id: int) -> int:
	var tanks := _match.state.tanks
	return tanks[id].team if id >= 0 and id < tanks.size() else -1


func _unit_team(id: int) -> int:
	var u := _match.state.unit(id)
	return u.team if u != null else -1
