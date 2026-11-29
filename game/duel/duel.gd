extends Node3D
## The Phase 1 duel scene: start panel -> a [Match] on `duel_arena` with the player's tank (seat 0) and a target (seat 1).
##
## This script only drives and shows the sim: a fixed-step accumulator calls `Match.step` at the data tick rate,
## the views interpolate between ticks, input becomes [TankCommand]s through [SeatController]s. No rules here.
##
## **Bot hook (roadmap 1.6):** `controllers` maps tank id -> [SeatController]. Every tick the duel calls
## `command_for(match, id)` on each (id order) and passes the non-null answers to `Match.step`. Seat 0 is a
## [PlayerController]; seat 1 is the opponent chosen in the start panel / pause menu ([Opponent]): an
## [IdleController] (still target) or a [BotController] (`easy` / `normal` / `hard`), created fresh for every match
## in [method _make_controllers]. F3 toggles the bot debug overlay in the HUD, F4 the hit box overlay ([HitboxOverlay]).
##
## Command line (after `--`): `--autostart [--player=pz4g] [--target=tiger1] [--start=headon|flank] [--seed=N]
## [--opponent=still|easy|normal|hard] [--loadout-player=configuration=ID[,gun=ID][,kit=ID][,engine=ID]] [--loadout-target=...] [--botdebug] [--hitboxes]
## [--scheme=a|b] [--camera=follow|third] [--zoom=0..1] [--demo] [--ff=N] [--pause]`. `--loadout-*` with a `configuration` or
## `gun` replaces the tank's `data/view/duel.json` `default_loadouts` entry (configuration long_75 with the L/48 for the
## pz4g), so `gun=kwk37_l24` alone gives the stock configuration with it; a kit / engine-only arg is merged over the entry; the match composes the tank from it ([TankDef.compose]),
## so reticle, aim line, outline and range all use the equipped gun (muzzle = the composed barrel length).
## `--player-at=x,z[,heading_deg]` / `--target-at=...` put a tank somewhere else after the start (playtests and screenshots,
## e.g. a target behind a low wall; the turret follows the heading; not a rule, a placement like `--ff`). `--demo` drives toward the target (until `demo_gap_m`),
## aims at it and fires continuously; `--ff=N` steps N ticks before the first frame (screenshots, playtests); `--pause` opens the pause menu at once.

enum Phase { START, PLAYING, PAUSED }

var _db: DataDB = DataDB.new()
var _cfg: Dictionary = {}
var _sim_rules: SimRules = null   # built once in _ready from the data (map defaults); the match builds its own
var _phase: Phase = Phase.START
var _tick_dt: float = 1.0 / 30.0
var _tick_hz: float = 30.0
var _accumulator: float = 0.0

var _player_tank: String = ""
var _target_tank: String = ""
var _start_name: String = ""
var _opponent: String = "normal"
var _loadout_player_arg: Dictionary = {}   # --loadout-player=gun=ID,kit=ID,engine=ID (merged over default_loadouts)
var _loadout_target_arg: Dictionary = {}
var _place_arg: Dictionary = {}   # tank id -> Vector3(x, z, heading_deg) from --player-at / --target-at
var _seed_arg: int = -1
var _reverse_override: int = -1
var _demo: bool = false
var _fast_forward: int = 0
var _open_pause: bool = false

var _match: Match = null
var _player_id: int = 0
var controllers: Dictionary[int, SeatController] = {}
var _player: PlayerController = PlayerController.new()
var _views: Array[TankView] = []
var _world_root: Node3D = null
var _fx: FxView = null
var _audio: DuelAudio = null
var _outline: ArmourOutline = null
var _sight: SightView = null
var _ring: SightRing = null
var _hitboxes: HitboxOverlay = null   # F4: the sim's hit boxes over the drawn tanks (B067)
var _hitboxes_on: bool = false        # kept across matches
var _outline_acc: float = 0.0
var _outline_mat: StandardMaterial3D = null   # the optional far-zoom model outline (models.json `outline`), one for all tanks
var _outline_on: bool = false

var _cam: CameraRig = CameraRig.new()
var _hud: Hud = Hud.new()
var _start_panel: StartPanel = StartPanel.new()
var _pause_menu: PauseMenu = PauseMenu.new()
var _ui: CanvasLayer = CanvasLayer.new()
var _error_label: Label = null

var _precise_held: bool = false
var _tp_yaw: float = 0.0
var _cursor_ground: Vector2 = Vector2.INF
## Screen position the camera and the aim use instead of the mouse (`Vector2.INF` = the real mouse). A seam for tests
## (a headless window has no mouse).
var cursor_override: Vector2 = Vector2.INF
var _cursor_dot: Image = null
## `--mouse-debug` (user arg, after `--`): prints mouse position, mouse mode and aim point once a second.
var _mouse_debug: bool = "--mouse-debug" in OS.get_cmdline_user_args()
var _mouse_debug_acc: float = 0.0


func _ready() -> void:
	var errors := _db.load_dir("res://data")
	if not errors.is_empty():
		_show_error("Data problems:\n" + "\n".join(errors))
		return
	for n in ["duel", "camera", "controls", "world", "hud", "effects", "audio", "models"]:
		if not _db.has_view(n):
			_show_error("data/view/%s.json is missing" % n)
			return
		_cfg[n] = _db.view(n)
	Engine.max_fps = int(_cfg["duel"]["max_fps"])   # 0 = uncapped; V-Sync (project default) follows the display
	_tick_hz = float(_db.rules("sim")["tick_hz"])
	_tick_dt = 1.0 / _tick_hz
	_apply_light()
	add_child(_cam)
	_cam.setup(_cfg["camera"], _cfg["effects"]["shake"])
	add_child(_ui)
	_hud.setup(_db, _cfg["hud"], _cfg["world"]["tank"])
	_ui.add_child(_hud)
	_player.scheme_b_tune = _cfg["controls"]["scheme_b"]
	var duel_cfg: Dictionary = _cfg["duel"]
	_player_tank = duel_cfg["default_player_tank"]
	_target_tank = duel_cfg["default_target_tank"]
	_start_name = duel_cfg["default_start"]
	_opponent = String(duel_cfg["default_opponent"])
	var autostart := _parse_args()
	_sim_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))   # once: the start panel's map and every later use
	var map_def := MapDef.from_dict(duel_cfg["default_map"], _db.map(duel_cfg["default_map"]), _sim_rules)
	_start_panel.setup(_db, map_def.start_names(), _player_tank, _target_tank, _start_name, _opponent, _cfg["hud"]["menu"])
	_start_panel.start_requested.connect(_on_start_requested)
	_ui.add_child(_start_panel)
	_pause_menu.setup(_cfg["hud"]["menu"])
	_pause_menu.visible = false
	_pause_menu.resume_requested.connect(_resume)
	_pause_menu.restart_requested.connect(_restart)
	_pause_menu.scheme_changed.connect(func(i: int) -> void: _set_scheme(i as PlayerController.Scheme))
	_pause_menu.camera_changed.connect(func(i: int) -> void: _set_camera_mode(i as CameraRig.Mode))
	_pause_menu.reverse_inverted_changed.connect(_on_reverse_changed)
	_pause_menu.opponent_changed.connect(_on_opponent_changed)
	_pause_menu.back_requested.connect(_back_to_start)
	_pause_menu.quit_requested.connect(func() -> void: get_tree().quit())
	_ui.add_child(_pause_menu)
	if autostart:
		_start_match()
	else:
		_show_start_panel()


func _show_error(text: String) -> void:
	push_error(text)
	_error_label = Label.new()
	_error_label.text = text
	add_child(_error_label)


func _apply_light() -> void:
	WorldLight.apply($Sun, ($WorldEnvironment as WorldEnvironment).environment, _cfg["world"]["light"])


## Reads `OS.get_cmdline_user_args()`; returns true for `--autostart`.
func _parse_args() -> bool:
	var autostart := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--autostart":
			autostart = true
		elif arg == "--demo":
			_demo = true
		elif arg == "--botdebug":
			_hud.bot_debug = true
		elif arg == "--hitboxes":
			_hitboxes_on = true
		elif arg.begins_with("--opponent="):
			_opponent = arg.substr(11)
		elif arg.begins_with("--loadout-player="):
			_loadout_player_arg = _parse_loadout(arg.substr(17))
		elif arg.begins_with("--loadout-target="):
			_loadout_target_arg = _parse_loadout(arg.substr(17))
		elif arg.begins_with("--player-at="):
			_place_arg[0] = _parse_place(arg.substr(12))
		elif arg.begins_with("--target-at="):
			_place_arg[1] = _parse_place(arg.substr(12))
		elif arg == "--pause":
			_open_pause = true
		elif arg.begins_with("--ff="):
			_fast_forward = int(arg.substr(5))
		elif arg.begins_with("--player="):
			_player_tank = arg.substr(9)
		elif arg.begins_with("--target="):
			_target_tank = arg.substr(9)
		elif arg.begins_with("--start="):
			_start_name = arg.substr(8)
		elif arg.begins_with("--seed="):
			_seed_arg = int(arg.substr(7))
		elif arg.begins_with("--scheme="):
			_player.scheme = PlayerController.Scheme.B if arg.substr(9).to_lower() == "b" else PlayerController.Scheme.A
		elif arg.begins_with("--zoom="):
			_cam.zoom = clampf(float(arg.substr(7)), 0.0, 1.0)
		elif arg.begins_with("--camera="):
			_cam.mode = CameraRig.Mode.THIRD_PERSON if arg.substr(9).begins_with("t") else CameraRig.Mode.FOLLOW
	return autostart


## "configuration=short_75,gun=kwk37_l24,kit=x" -> {configuration: ..., gun: ..., kit: "x"} (an unknown id fails the match setup with a message).
static func _parse_loadout(text: String) -> Dictionary:
	var out: Dictionary = {}
	for part in text.split(",", false):
		var kv := part.split("=", false, 1)
		if kv.size() == 2:
			out[kv[0].strip_edges()] = kv[1].strip_edges()
	return out


## The loadout of a seat from its `default_loadouts` entry [param base] and the command-line [param arg]: an arg that
## names a `configuration` or `gun` replaces the entry (a gun of another configuration would not fit it), otherwise the
## arg's keys (kit, engine) are merged over it.
static func _loadout_for(base: Dictionary, arg: Dictionary) -> Dictionary:
	if arg.has("configuration") or arg.has("gun"):
		return arg.duplicate()
	return base.merged(arg, true)


## "x,z" or "x,z,heading_deg" -> Vector3(x, z, heading_deg); the heading defaults to NAN (keep the start's).
static func _parse_place(text: String) -> Vector3:
	var p := text.split(",", false)
	if p.size() < 2:
		return Vector3(NAN, NAN, NAN)
	return Vector3(float(p[0]), float(p[1]), float(p[2]) if p.size() > 2 else NAN)


# --- match lifecycle -------------------------------------------------------------------------------------------

func _on_start_requested(player_tank: String, target_tank: String, start: String, opponent: String) -> void:
	_player_tank = player_tank
	_target_tank = target_tank
	_start_name = start
	_opponent = opponent
	_start_match()


func _start_match() -> void:
	_teardown_match()
	var duel_cfg: Dictionary = _cfg["duel"]
	var setup := MatchSetup.new()
	setup.map_id = duel_cfg["default_map"]
	setup.start = _start_name
	var loadouts: Dictionary = duel_cfg.get("default_loadouts", {})
	var own_loadout := _loadout_for(loadouts.get(_player_tank, {}), _loadout_player_arg)
	var target_loadout := _loadout_for(loadouts.get(_target_tank, {}), _loadout_target_arg)
	setup.add_seat(int(duel_cfg["player_team"]), _player_tank, own_loadout)
	setup.add_seat(int(duel_cfg["target_team"]), _target_tank, target_loadout)
	setup.reverse_steer_inverted_override = _reverse_override
	var seed_value := _seed_arg if _seed_arg >= 0 else int(Time.get_ticks_usec() & 0x7fffffff)
	_match = Match.new(_db, setup, seed_value)
	if not _match.errors.is_empty():
		_show_error("Match setup failed: " + ", ".join(_match.errors))
		_match = null
		return
	_apply_placement()
	print("duel: match seed %d (%s vs %s, start %s)" % [seed_value, _player_tank, _target_tank, _match.state.start_name])
	_player_id = 0
	_start_panel.visible = false
	_pause_menu.visible = false
	_sight = SightView.new(_match.state.tanks[_player_id].team)
	_sight.refresh(_match.state)
	_build_world()
	_make_controllers()
	_hud.bind(_match, _player_id, _cam, _player, _views, _sight)
	_cam.reset()
	_tp_yaw = _match.state.tanks[_player_id].turret_yaw
	_accumulator = 0.0
	_cursor_ground = Vector2.INF
	_precise_held = false
	_player.release_fire()
	_player.enabled = true   # every match start: a pause (Restart, reverse toggle) or the start panel left it off
	_phase = Phase.PLAYING
	_apply_mouse_mode()
	get_viewport().warp_mouse(get_viewport().get_visible_rect().size * 0.5)
	_refresh_indicator()
	for i in _fast_forward:
		_step_once()
	_fast_forward = 0
	_outline.refresh(_match, _match.state.tanks[_player_id], _sight.seen)
	_render(0.0, 0.0)
	if _open_pause:
		_open_pause = false
		_pause()


## `--player-at` / `--target-at`: moves the tank (previous values follow, the turret points along the heading).
func _apply_placement() -> void:
	for id: int in _place_arg:
		var p: Vector3 = _place_arg[id]
		if is_nan(p.x) or id >= _match.state.tanks.size():
			continue
		var t := _match.state.tanks[id]
		t.pos = Vector2(p.x, p.y)
		t.prev_pos = t.pos
		if not is_nan(p.z):
			t.heading = deg_to_rad(p.z)
			t.prev_heading = t.heading
			t.turret_yaw = t.heading
			t.prev_turret_yaw = t.heading


## One controller per seat: the player on seat 0, the chosen [Opponent] (fresh, for the new [Match]) on seat 1.
func _make_controllers() -> void:
	controllers.clear()
	controllers[0] = _player
	controllers[1] = Opponent.make_controller(_opponent, _db, _match, 1)
	_hud.bot = controllers[1] as BotController


func _build_world() -> void:
	_world_root = Node3D.new()
	_world_root.name = "World"
	add_child(_world_root)
	var wv := WorldView.new()
	_world_root.add_child(wv)
	wv.build(_match.state.map, _cfg["world"])
	_views.clear()
	for t in _match.state.tanks:
		var tv := TankView.new()
		_world_root.add_child(tv)
		tv.setup(t.def, _cfg["world"]["tank"], t.def.side, t.id == _player_id,
			float(_db.gun(t.def.gun.id)["caliber_mm"]), _cfg["models"])
		_views.append(tv)
	var view_seed := _match.seed_value ^ 0x5bd1e995
	_fx = FxView.new()
	_world_root.add_child(_fx)
	_fx.setup(_match, _db, _cfg["effects"], _cfg["world"]["tank"], _player_id, view_seed, _sight)
	_fx.shake_requested.connect(_cam.add_trauma)
	_fx.muzzle_provider = func(id: int) -> Vector3: return _views[id].muzzle_world()
	_outline_mat = null
	_outline_on = false
	_audio = DuelAudio.new()
	_world_root.add_child(_audio)
	_audio.setup(_match, _db, _cfg["audio"], _player_id, view_seed)
	_outline = ArmourOutline.new()
	_world_root.add_child(_outline)
	_outline.setup(_match.state.tanks[_player_id].def, _cfg["hud"]["outline"], _views[_player_id])
	_outline_acc = 0.0
	_ring = SightRing.new()
	_world_root.add_child(_ring)
	_ring.setup(_cfg["hud"]["sight_ring"], _match.state.tanks[_player_id].def.vision_m)
	_hitboxes = HitboxOverlay.new()
	_world_root.add_child(_hitboxes)
	_hitboxes.setup(_cfg["hud"]["hitbox_overlay"])
	_hitboxes.enabled = _hitboxes_on


func _teardown_match() -> void:
	if _fx != null:
		_fx.clear()
	if _audio != null:
		_audio.clear()
	if _world_root != null:
		_world_root.queue_free()
		_world_root = null
	_fx = null
	_audio = null
	_outline = null
	_ring = null
	_hitboxes = null
	_sight = null
	_views.clear()
	_match = null


func _restart() -> void:
	if _match != null:
		_start_match()


func _back_to_start() -> void:
	_teardown_match()
	_hud.active = false
	_hud.bot = null
	_pause_menu.visible = false
	_player.enabled = false
	_show_start_panel()


func _show_start_panel() -> void:
	_phase = Phase.START
	_start_panel.visible = true
	_apply_mouse_mode()


# --- pause and settings -------------------------------------------------------------------------------------------

func _pause() -> void:
	_phase = Phase.PAUSED
	_pause_menu.sync(int(_player.scheme), int(_cam.mode), _match.defs[_player_id].reverse_steer_inverted,
		_match.seed_value, _opponent)
	_pause_menu.visible = true
	_player.enabled = false
	_apply_mouse_mode()


func _resume() -> void:
	_phase = Phase.PLAYING
	_pause_menu.visible = false
	_player.enabled = true
	_player.release_fire()
	_precise_held = false
	_apply_mouse_mode()


func _set_scheme(s: PlayerController.Scheme) -> void:
	_player.scheme = s
	_refresh_indicator()
	_hud.show_toast("Controls A: W/S drive, A/D turn" if s == PlayerController.Scheme.A else "Controls B: screen-relative WASD")


func _set_camera_mode(m: CameraRig.Mode) -> void:
	_cam.mode = m
	if _match != null:
		_tp_yaw = _match.state.tanks[_player_id].turret_yaw
	_apply_mouse_mode()
	_refresh_indicator()
	_hud.show_toast("Camera: follow" if m == CameraRig.Mode.FOLLOW else "Camera: third person")


func _on_reverse_changed(on: bool) -> void:
	_reverse_override = 1 if on else 0
	_start_match()


func _on_opponent_changed(opponent: String) -> void:
	_opponent = opponent
	_start_match()


func _toggle_bot_debug() -> void:
	_hud.bot_debug = not _hud.bot_debug
	_hud.show_toast("Bot debug on" if _hud.bot_debug else "Bot debug off")


func _toggle_hitboxes() -> void:
	_hitboxes_on = not _hitboxes_on
	if _hitboxes != null:
		_hitboxes.enabled = _hitboxes_on
	_hud.show_toast("Hit boxes on" if _hitboxes_on else "Hit boxes off")


func _apply_mouse_mode() -> void:
	_hud.menu_open = _phase != Phase.PLAYING
	var third_person := _cam.mode == CameraRig.Mode.THIRD_PERSON
	var playing := _phase == Phase.PLAYING
	if _cursor_dot == null:
		_cursor_dot = CursorMode.make_image(_cfg["hud"]["cursor"])
	CursorMode.apply(_cfg["hud"]["cursor"], playing, third_person, _cursor_dot)
	_hud.os_cursor_dot = CursorMode.uses_custom_image(CursorMode.mode_of(_cfg["hud"]["cursor"]), playing, third_person)


func _refresh_indicator() -> void:
	if _match == null:
		return
	_hud.indicator_text = "Controls %s | %s | reverse steering %s | Esc menu  F1 scheme  F2 camera  F3 bot debug  %s hit boxes  R restart" % [
		"A" if _player.scheme == PlayerController.Scheme.A else "B",
		"follow camera" if _cam.mode == CameraRig.Mode.FOLLOW else "third person",
		"inverted" if _match.defs[_player_id].reverse_steer_inverted else "normal",
		String(_cfg["hud"]["hitbox_overlay"]["key"])]


# --- input ------------------------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _phase == Phase.START or _match == null:
		return
	if event.is_action_pressed(&"pause"):
		if _phase == Phase.PLAYING:
			_pause()
		else:
			_resume()
		get_viewport().set_input_as_handled()
		return
	if _phase != Phase.PLAYING:
		return
	if event.is_action_pressed(&"restart"):
		_restart()
	elif event.is_action_pressed(&"toggle_scheme"):
		_set_scheme(PlayerController.Scheme.B if _player.scheme == PlayerController.Scheme.A else PlayerController.Scheme.A)
	elif event.is_action_pressed(&"toggle_camera"):
		_set_camera_mode(CameraRig.Mode.THIRD_PERSON if _cam.mode == CameraRig.Mode.FOLLOW else CameraRig.Mode.FOLLOW)
	elif event.is_action_pressed(&"toggle_bot_debug"):
		_toggle_bot_debug()
	elif event.is_action_pressed(&"toggle_hitboxes"):
		_toggle_hitboxes()
	elif event.is_action_pressed(&"zoom_in"):
		_cam.add_zoom_steps(1)
	elif event.is_action_pressed(&"zoom_out"):
		_cam.add_zoom_steps(-1)
	elif event.is_action(&"fire"):
		if event.is_pressed():
			_player.press_fire()
		else:
			_player.release_fire()
	elif event.is_action(&"aim_precise"):
		_precise_held = event.is_pressed()
	elif event is InputEventMouseMotion and _cam.mode == CameraRig.Mode.THIRD_PERSON:
		var motion := event as InputEventMouseMotion
		_tp_yaw = SimMath.wrap_angle(_tp_yaw + deg_to_rad(motion.relative.x * float(_cfg["camera"]["third_person"]["mouse_deg_per_px"])))


# --- frame ------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _phase != Phase.PLAYING or _match == null:
		return
	_accumulator += delta
	var max_steps := int(_cfg["duel"]["max_steps_per_frame"])
	var steps := 0
	while _accumulator >= _tick_dt and steps < max_steps:
		_step_once()
		_accumulator -= _tick_dt
		steps += 1
	if steps >= max_steps and _accumulator >= _tick_dt:
		_accumulator = fposmod(_accumulator, _tick_dt)   # spiral guard: drop the time we could not simulate
	_render(clampf(_accumulator * _tick_hz, 0.0, 1.0), delta)
	if _mouse_debug:
		_mouse_debug_acc += delta
		if _mouse_debug_acc >= 1.0:
			_mouse_debug_acc = 0.0
			print("mouse-debug: pos %s mode %d aim %s turret_yaw %.3f" % [get_viewport().get_mouse_position(),
				Input.mouse_mode, _player.aim_point, _match.state.tanks[_player_id].turret_yaw])


func _step_once() -> void:
	if _demo:
		var enemy := _match.state.tanks[1]
		_player.aim_point = enemy.pos
		_player.fire_held = true
	var commands: Dictionary = {}
	var ids: Array = controllers.keys()
	ids.sort()
	for id: int in ids:
		var c := controllers[id].command_for(_match, id)
		if _demo and id == _player_id and c != null:
			var far := _match.state.tanks[_player_id].pos.distance_to(_match.state.tanks[1].pos) > float(_cfg["duel"]["demo_gap_m"])
			c.throttle = 1.0 if far else 0.0
			c.steer = 0.0
		if c != null:
			commands[id] = c
	var events := _match.step(commands)
	for e in events:
		if e.type == &"shot_fired":
			_views[int(e.data["tank"])].fire()   # gun recoil
		elif e.type == &"wreck_expired":
			_views[int(e.data["tank"])].expired = true   # the wreck obstacle is gone, so is its model
			_views[int(e.data["tank"])].visible = false
	_sight.refresh(_match.state)   # once per tick: the views read it until the next one
	_fx.on_step(events)
	_audio.on_step(events)
	_hud.on_step(events)


func _render(alpha: float, delta: float) -> void:
	var own := _match.state.tanks[_player_id]
	for t in _match.state.tanks:
		_views[t.id].update(t, alpha, delta)
	var own_pos := _views[_player_id].render_pos(own, alpha)
	var vp_size := get_viewport().get_visible_rect().size
	var mouse := cursor_override if cursor_override != Vector2.INF else get_viewport().get_mouse_position()
	var cursor_ndc := Vector2.INF
	if _cam.mode == CameraRig.Mode.FOLLOW:
		if _demo:   # look toward the target
			cursor_ndc = (_match.state.tanks[1].pos - own.pos).normalized() * 0.7
		else:
			cursor_ndc = (mouse - vp_size * 0.5) / (vp_size * 0.5)
	_cam.update(delta, own_pos, cursor_ndc, _precise_held, _tp_yaw, vp_size)
	for t in _match.state.tanks:
		_views[t.id].apply_visibility(_sight.tank_shown(t))
	_hitboxes.update(_match.state.tanks, _views, alpha)
	# the cursor ray with the camera as it is now: the aim point for the next ticks
	if _cam.mode == CameraRig.Mode.FOLLOW:
		_cursor_ground = _cam.ground_under(mouse)
		if _cursor_ground != Vector2.INF and not _demo:
			_player.aim_point = _cursor_ground
	else:
		_cursor_ground = Vector2.INF
		_player.aim_point = CameraMath.third_person_aim(own.pos, _tp_yaw, float(_cfg["camera"]["third_person"]["aim_distance_m"]))
	var ppm := _cam.px_per_m(own_pos)
	_update_model_outline(ppm)
	($Sun as DirectionalLight3D).directional_shadow_max_distance = WorldLight.shadow_range(_cfg["world"]["light"],
		_cam.distance, _cam.mode == CameraRig.Mode.FOLLOW)
	_fx.render(alpha, ppm)   # after the camera moved: tracers keep a minimum width in screen pixels
	_ring.update(own_pos, own.alive, ppm)
	_audio.update(_views, _sight)
	_outline_acc += delta
	if _outline_acc >= 1.0 / float(_cfg["hud"]["outline"]["update_hz"]):
		_outline_acc = 0.0
		_outline.refresh(_match, own, _sight.seen)


## The optional model outline (`models.json` `outline`, off by default): an inverted-hull overlay on every model mesh while the
## wheel zoom is at or beyond `min_zoom`; its width follows the camera so it stays about `grow_px` wide on screen.
func _update_model_outline(px_per_m: float) -> void:
	var o: Dictionary = _cfg["models"]["outline"]
	if not bool(o["enabled"]):
		return
	var want := _cam.zoom >= float(o["min_zoom"])
	if _outline_mat == null:
		_outline_mat = ModelOutline.make_material(ViewUtil.color(o["color"]))
	if px_per_m > 0.0:
		_outline_mat.grow_amount = ModelOutline.grow_m(float(o["grow_px"]), px_per_m, float(o["grow_min_m"]))
	if want != _outline_on:
		_outline_on = want
		for v in _views:
			v.set_outline(_outline_mat if want else null)
