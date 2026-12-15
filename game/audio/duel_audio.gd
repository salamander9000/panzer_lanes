class_name DuelAudio
extends Node3D
## Sound of one duel from sim events and state: gun fire by calibre, reload done (own gun), hit results, shell
## ground / wall impacts, tank destroyed, and engine idle / drive loops per tank (the mix and the drive pitch follow the engine load: speed,
## turning on the spot, the held keys; see [method AudioMath.engine_load]). World
## sounds are [AudioStreamPlayer3D]s; the listener sits on the own tank. Cue files, gains and the mix:
## `data/view/audio.json` (volumes from assets/audio/README.md). Take choice uses a view-side RNG.
##
## **Fair view (ADR 0016):** the engine loops of an enemy tank the team does not see are silent (an idle or drive loop
## would give its position and speed away at any distance). Gunfire, hits and explosions stay positional and audible:
## gunfire carries (a decision, not an oversight).
##
## Every player is routed to a bus of [AudioMix] (`audio.json` `mix`: `fire_*` cues -> Guns, the other cues -> Effects, the engine loops ->
## Engines), so the Settings sliders act on all of them live.

var _cfg: Dictionary
var _match: Match
var _db: DataDB
var _own_id: int = 0
var _rng := RandomNumberGenerator.new()
var _streams: Dictionary = {}          # cue -> Array[AudioStream]
var _listener: AudioListener3D = AudioListener3D.new()
var _engines: Dictionary = {}          # tank id -> {idle, drive: AudioStreamPlayer3D}
var _idle_stream: AudioStream
var _drive_stream: AudioStream
var _prev_reload: float = 0.0
var _caliber: Dictionary = {}
var _mix: Dictionary = {}              # audio.json `mix` ({} = no buses: everything on Master)
var _loads: Dictionary = {}            # tank id -> smoothed engine load 0..1
var _tick_dt: float = 1.0 / 30.0       # seconds per sim tick (set from the match rules in setup)
var _scenery: SceneryAudio = null      # the voice budget of the scenery sounds (`audio.json` `scenery`; null without it)


func setup(match: Match, db: DataDB, audio_cfg: Dictionary, own_id: int, view_seed: int) -> void:
	_match = match
	_db = db
	_cfg = audio_cfg
	_own_id = own_id
	_rng.seed = view_seed
	_tick_dt = match.rules.dt
	_mix = _cfg.get("mix", {})
	_scenery = SceneryAudio.new(_cfg["scenery"]) if _cfg.get("scenery") is Dictionary else null
	if not _mix.is_empty():
		AudioMix.setup_buses(_mix)
	if _streams.is_empty():
		_load_streams()
	add_child(_listener)
	_listener.make_current()
	_prev_reload = match.state.tanks[own_id].reload_left_s
	for t in match.state.tanks:
		_caliber[t.id] = float(db.gun(t.def.gun.id)["caliber_mm"])
		_make_engine(t)


## The tank [param t] got another gun (the HQ shop swapped its def): its shots sound by the new caliber.
func refresh_tank(t: TankState) -> void:
	_caliber[t.id] = float(_db.gun(t.def.gun.id)["caliber_mm"])


func clear() -> void:
	for id: int in _engines:
		for k: String in ["idle", "drive"]:
			var p: AudioStreamPlayer3D = _engines[id][k]
			if is_instance_valid(p):
				p.stop()
				p.queue_free()
	_engines.clear()
	_loads.clear()
	_listener.queue_free()


## Cues of this step's events.
func on_step(events: Array[SimEvent]) -> void:
	var step_at := Vector2.INF   # structures that stepped up this tick (ADR 0062): one cue, at the one nearest to the own tank
	for e in events:
		match e.type:
			&"shot_fired":
				var tank: TankState = _match.state.tanks[int(e.data["tank"])]
				var cue := AudioMath.cue_for_caliber(_cfg["fire_by_caliber_mm"], float(_caliber[tank.id]))
				_play(cue, Vector2(float(e.data["pos"][0]), float(e.data["pos"][1])))
			&"unit_shot":
				var cal := _unit_caliber(int(e.data["unit"]))
				if cal > 0.0:
					_play(_unit_fire_cue(int(e.data["unit"]), cal), Vector2(float(e.data["pos"][0]), float(e.data["pos"][1])))
			&"unit_destroyed":
				_play("tank_destroyed", Vector2(float(e.data["pos"][0]), float(e.data["pos"][1])))
			&"shell_hit":
				_on_hit(e.data)
			&"shell_expired":
				var reason: String = e.data["reason"]
				_play("wall" if reason == "obstacle" else "ground", _pt(e.data))
			&"tank_destroyed":
				_play("tank_destroyed", _pt(e.data))
			&"collision":
				if _scenery != null and String(e.data.get("kind", "")) == "obstacle":   # a hard bump (impact_mps from the sim): a thud, louder the harder it was
					var g := _scenery.thud_gain(float(e.data.get("impact_mps", 0.0)))
					if not is_nan(g):
						scenery_cue("scenery_ram_thud", Vector2(float(e.data["point"][0]), float(e.data["point"][1])), 0.0, g)
			&"structure_stepped":
				var su := _match.state.unit(int(e.data["unit"]))
				if su != null and (step_at == Vector2.INF or su.pos.distance_to(_match.state.tanks[_own_id].pos) < step_at.distance_to(_match.state.tanks[_own_id].pos)):
					step_at = su.pos
	if step_at != Vector2.INF and str(_cfg.get("structure_step_cue", "")) != "":
		_play(str(_cfg["structure_step_cue"]), step_at)
	var own := _match.state.tanks[_own_id]
	# a magazine gun clicks only at a full clip (the magazine reload is over), not between the rounds of a burst
	var clip_ready := not own.def.gun.is_magazine() or own.mag_left == own.def.gun.mag_rounds
	if _prev_reload > Gun.RELOAD_EPS and own.reload_left_s <= Gun.RELOAD_EPS and own.alive and clip_ready:
		_play("reload_done", own.pos)
	_prev_reload = own.reload_left_s


## Per frame: listener on the own tank, engine loops from the engine load (smoothed over [param delta_s] with `engine.load_smooth_s`;
## a negative delta jumps to the target). [param sight]: enemy tanks it does not list as seen have silent engines (null = everything is
## heard), and their command load is not even looked at.
func update(views: Array[TankView], sight: SightView = null, delta_s: float = -1.0) -> void:
	_scenery_tick(maxf(delta_s, 0.0), Vector2(views[_own_id].hull_root.global_position.x, views[_own_id].hull_root.global_position.z))
	var eng: Dictionary = _cfg["engine"]
	for t in _match.state.tanks:
		var pos := views[t.id].hull_root.global_position
		var pair: Dictionary = _engines[t.id]
		var idle: AudioStreamPlayer3D = pair["idle"]
		var drive: AudioStreamPlayer3D = pair["drive"]
		idle.global_position = pos
		drive.global_position = pos
		if not t.alive or (sight != null and not sight.tank_shown(t)):
			idle.volume_db = float(eng["silent_db"])
			drive.volume_db = float(eng["silent_db"])
			_loads[t.id] = 0.0
			continue
		var target := AudioMath.engine_load(t.speed, t.def.max_fwd_mps, t.def.max_rev_mps, t.heading, t.prev_heading,
			t.def.turn_rad_s, t.throttle, t.steer, _tick_dt, eng)
		var load_frac := AudioMath.smooth_load(float(_loads.get(t.id, target)), target, delta_s,
			float(eng["load_smooth_s"]) if delta_s >= 0.0 else 0.0)
		_loads[t.id] = load_frac
		var mix := AudioMath.engine_mix(load_frac, eng, 0.0 if t.id == _own_id else float(eng["enemy_offset_db"]))
		idle.volume_db = mix["idle_db"]
		drive.volume_db = mix["drive_db"]
		drive.pitch_scale = mix["pitch"]
		idle.pitch_scale = float(eng["idle_pitch"])
	_listener.global_position = views[_own_id].hull_root.global_position + Vector3(0.0, float(_cfg["listener_height_m"]), 0.0)


## A shell hit: the world sound at the impact as ever, plus the flat cue when it concerns the own tank (`audio.json` `own_hit`, ADR 0048):
## a hit ON the own tank plays the louder "taken" cue instead of the positional one (a pen thump / a bounce ting you cannot miss), a hit
## BY the own tank on the other team adds a light confirm tick.
func _on_hit(d: Dictionary) -> void:
	var result := String(d["result"])
	var target_id := int(d["target"])
	var own := _match.state.tanks[_own_id]
	var target_team := -1
	if target_id >= 0:
		target_team = _match.state.tanks[target_id].team
	else:
		var u := _match.state.unit(int(d.get("unit", -1)))
		if u != null:
			target_team = u.team
	var flat := AudioMath.own_hit_cue(_cfg["own_hit"], _own_id, own.team, int(d["owner"]), target_id, target_team, result)
	if flat != "":
		_play_flat(flat)
	if target_id != _own_id:
		_play(result, _pt(d))


## The fire cue of wave unit [param unit_id]: `audio.json` `fire_by_unit` (a per-unit override, e.g. the rocket trucks) when it names this unit's
## def and a known cue, else the caliber map for [param caliber_mm].
func _unit_fire_cue(unit_id: int, caliber_mm: float) -> String:
	var u := _match.state.unit(unit_id)
	var by_unit: Dictionary = _cfg.get("fire_by_unit", {})
	if u != null and by_unit.has(u.def_id) and (_cfg["cues"] as Dictionary).has(str(by_unit[u.def_id])):
		return str(by_unit[u.def_id])
	return AudioMath.cue_for_caliber(_cfg["fire_by_caliber_mm"], caliber_mm)


## Caliber (mm) of the weapon of wave unit / structure [param unit_id] (0 = none: no cue).
func _unit_caliber(unit_id: int) -> float:
	var u := _match.state.unit(unit_id)
	if u == null or u.def.gun == null:
		return 0.0
	var w: Variant = _db.unit(u.def_id).get("weapon")
	return float(((w as Dictionary)["gun"] as Dictionary)["caliber_mm"]) if w is Dictionary else 0.0


## A scenery sound ([signal SceneryView.cue]): [param cue] after [param delay_s] s at [param at], through the voice budget ([SceneryAudio]); a cue without files is skipped.
func scenery_cue(cue: String, at: Vector2, delay_s: float = 0.0, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	if _scenery == null or not (_cfg["cues"] as Dictionary).has(cue):
		return
	_scenery.queue(cue, at, delay_s, gain_db, pitch)


## Starts the scenery sounds that are due and may play.
func _scenery_tick(dt: float, listener: Vector2) -> void:
	if _scenery == null:
		return
	for r in _scenery.drain(dt, listener):
		var p := _play(String(r["cue"]), r["at"], float(r["gain"]), float(r["pitch"]))
		if p != null:
			_scenery.voice_started()
			p.finished.connect(_scenery.voice_ended)


## Scenery voices alive (a test hook).
func scenery_voices() -> int:
	return _scenery.voices if _scenery != null else 0


func _pt(d: Dictionary) -> Vector2:
	return Vector2(float(d["point"][0]), float(d["point"][1]))


func _load_streams() -> void:
	var cues: Dictionary = _cfg["cues"]
	for cue: String in cues:
		var list: Array[AudioStream] = []
		for path: String in cues[cue]["files"]:
			if ResourceLoader.exists(path):
				list.append(load(path) as AudioStream)
		_streams[cue] = list
	var eng: Dictionary = _cfg["engine"]
	if ResourceLoader.exists(eng["idle_file"]):
		_idle_stream = load(eng["idle_file"]) as AudioStream
	if ResourceLoader.exists(eng["drive_file"]):
		_drive_stream = load(eng["drive_file"]) as AudioStream


func _player(db: float, pos: Vector3, bus: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = bus
	p.unit_size = float(_cfg["unit_size_m"])
	p.max_distance = float(_cfg["max_distance_m"])
	p.volume_db = db
	p.position = pos
	return p


## One-shot cue at a sim plane point ([param gain_db] on top of the cue's volume, [param pitch_mult] on its pitch). The player (null when the cue has no files).
func _play(cue: String, at: Vector2, gain_db: float = 0.0, pitch_mult: float = 1.0) -> AudioStreamPlayer3D:
	var list: Array = _streams.get(cue, [])
	if list.is_empty():
		return null
	var spec: Dictionary = _cfg["cues"][cue]
	var p := _player(float(spec["volume_db"]) + gain_db, ViewUtil.v3(at, float(_cfg["sound_height_m"])), AudioMix.cue_bus(_mix, cue))
	p.pitch_scale = float(spec.get("pitch", 1.0)) * pitch_mult
	p.stream = list[_rng.randi_range(0, list.size() - 1)]
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


## One-shot cue heard the same everywhere (not positional): the own tank's hit cues. The cue's optional `pitch` shifts its clip.
func _play_flat(cue: String) -> void:
	_flat_player(cue, false)


## A flat (not positional) player of [param cue] on its bus, started; null without streams. With [param always] it keeps playing while the
## tree is paused (the slider previews).
func _flat_player(cue: String, always: bool) -> AudioStreamPlayer:
	var list: Array = _streams.get(cue, [])
	if list.is_empty():
		return null
	var spec: Dictionary = _cfg["cues"][cue]
	var p := AudioStreamPlayer.new()
	p.bus = AudioMix.cue_bus(_mix, cue)
	p.volume_db = float(spec["volume_db"])
	p.pitch_scale = float(spec.get("pitch", 1.0))
	p.stream = list[_rng.randi_range(0, list.size() - 1)]
	if always:
		p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


## A short preview for the volume slider of bus [param bus_id] (a `mix.buses` id): flat, also while the game is paused, through the bus
## the slider controls. Guns and Master: the own tank's fire cue; Effects: `mix.preview_cue_by_bus` (a pen thump); Engines: the drive
## loop for `mix.preview_engine_s` seconds. Nothing without `mix`.
func preview(bus_id: String) -> void:
	if _mix.is_empty():
		return
	if bus_id == String(_mix["engine_bus"]):
		if _drive_stream == null:
			return
		var p := AudioStreamPlayer.new()
		p.bus = AudioMix.engine_bus(_mix)
		p.volume_db = float(_cfg["engine"]["drive_db"])
		p.stream = _drive_stream
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		p.play()
		var stop := func() -> void:
			if is_instance_valid(p):
				p.stop()
				p.queue_free()
		get_tree().create_timer(float(_mix["preview_engine_s"]), true).timeout.connect(stop)
		return
	var cue := AudioMix.preview_cue(_mix, bus_id)
	if cue == AudioMix.PREVIEW_VOICE:   # the Voice bus: the crew voice node previews it ([CrewVoice.preview])
		return
	if cue == AudioMix.PREVIEW_FIRE:
		cue = AudioMath.cue_for_caliber(_cfg["fire_by_caliber_mm"], float(_caliber[_own_id]))
	_flat_player(cue, true)


func _make_engine(t: TankState) -> void:
	var eng: Dictionary = _cfg["engine"]
	var pair: Dictionary = {}
	for k: String in ["idle", "drive"]:
		var p := _player(float(eng["silent_db"]), Vector3.ZERO, AudioMix.engine_bus(_mix))
		p.stream = _idle_stream if k == "idle" else _drive_stream
		add_child(p)
		if p.stream != null:
			p.play()
		pair[k] = p
	_engines[t.id] = pair
