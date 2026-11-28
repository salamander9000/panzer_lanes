class_name Hud
extends Control
## The duel HUD, drawn in one pass: own HP bar and ammo, reticle with range indicator, reload ring around the cursor,
## enemy HP bars over the tanks, hit markers at impact points, kill feed, scheme / camera indicator, toasts, end banner.
## An optional debug overlay shows what the bot is doing (F3). Reads sim state and events only. Sizes and colours: `data/view/hud.json`.

enum End { NONE, WON, LOST }

var end_state: End = End.NONE
## Bottom-left status line, set by the duel: "Controls A | follow camera | reverse steering normal | Esc menu ...".
var indicator_text: String = ""
## False while the start panel is up (nothing is drawn then).
var active: bool = false
## True while the start panel or the pause menu is open: the reticle and the end banner are not drawn (the system
## cursor is shown instead).
var menu_open: bool = false
## Bot debug overlay on / off (F3, off by default): a text line and a marker at the bot's aim point.
var bot_debug: bool = false
## The opponent's controller, set by the duel; null for a still target (the overlay then says "no bot").
var bot: BotController = null
## True when the OS cursor is the dot image (`hud.json` `cursor.mode` = `custom_visible`): the HUD then skips its own dot.
var os_cursor_dot: bool = false

var _cfg: Dictionary
var _tank_cfg: Dictionary
var _cursor_screen: Vector2 = Vector2.ZERO
var _reticle_screen: Vector2 = Vector2.ZERO
var _db: DataDB
var _match: Match
var _own_id: int = 0
var _cam: CameraRig
var _ctrl: PlayerController
var _views: Array[TankView] = []
var _markers: Array = []
var _feed: Array = []
var _toast: String = ""
var _toast_left: float = 0.0
var _ammo: String = "ap"
var _font: Font = ThemeDB.fallback_font


## [param tank_cfg] = `world.json` `tank` (hit heights).
func setup(db: DataDB, hud_cfg: Dictionary, tank_cfg: Dictionary) -> void:
	_db = db
	_cfg = hud_cfg
	_tank_cfg = tank_cfg
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Binds the HUD to a new match.
func bind(match: Match, own_id: int, cam: CameraRig, ctrl: PlayerController, views: Array[TankView]) -> void:
	_match = match
	_own_id = own_id
	_cam = cam
	_ctrl = ctrl
	_views = views
	_markers.clear()
	_feed.clear()
	end_state = End.NONE
	_ammo = "ap"
	active = true


func show_toast(text: String) -> void:
	_toast = text
	_toast_left = float(_cfg["toast_s"])


## Hit markers, kill feed and the ammo label from this step's events.
func on_step(events: Array[SimEvent]) -> void:
	var hm: Dictionary = _cfg["hit_marker"]
	for e in events:
		match e.type:
			&"shot_fired":
				if int(e.data["tank"]) == _own_id:
					_ammo = String(e.data["ammo"])
			&"shell_hit":
				var target: TankState = _match.state.tanks[int(e.data["target"])]
				var p := Vector2(float(e.data["point"][0]), float(e.data["point"][1]))
				var y := TankView.hit_height(target.def, String(e.data["part"]), _tank_cfg) + float(hm["lift_m"])
				var result: String = e.data["result"]
				var at := ViewUtil.v3(p, y)
				# markers of hits close together stack upward instead of overprinting each other
				var slot := 0
				for other: Dictionary in _markers:
					if Vector2(other["world"].x, other["world"].z).distance_to(p) <= float(hm["stack_radius_m"]):
						slot += 1
				_markers.append({
					"world": at, "text": hm["texts"][result], "color": ViewUtil.color(hm["colors"][result]),
					"ttl": float(hm["duration_s"]), "damage": int(e.data["damage"]), "slot": slot,
				})
			&"tank_destroyed":
				var victim := _match.state.tanks[int(e.data["tank"])]
				var killer := _match.state.tanks[int(e.data["by"])]
				_feed.append({"text": "%s destroyed %s" % [_name_of(killer), _name_of(victim)],
					"ttl": float((_cfg["kill_feed"] as Dictionary)["duration_s"])})
				if _feed.size() > int((_cfg["kill_feed"] as Dictionary)["max_entries"]):
					_feed.pop_front()
				if int(e.data["tank"]) == _own_id:
					end_state = End.LOST
				elif _match.state.tanks[_own_id].alive and _enemies_alive() == 0:
					end_state = End.WON


func _enemies_alive() -> int:
	var n := 0
	for t in _match.state.tanks:
		if t.team != _match.state.tanks[_own_id].team and t.alive:
			n += 1
	return n


func _name_of(t: TankState) -> String:
	return String(_db.tank(t.tank_id).get("name", t.tank_id))


func _process(delta: float) -> void:
	_toast_left = maxf(_toast_left - delta, 0.0)
	for m in _markers:
		m["ttl"] = float(m["ttl"]) - delta
	_markers = _markers.filter(func(m: Dictionary) -> bool: return float(m["ttl"]) > 0.0)
	for f in _feed:
		f["ttl"] = float(f["ttl"]) - delta
	_feed = _feed.filter(func(f: Dictionary) -> bool: return float(f["ttl"]) > 0.0)
	queue_redraw()


func _draw() -> void:
	if not active or _match == null:
		return
	var own := _match.state.tanks[_own_id]
	_locate_cursor(own)
	_draw_enemy_bars(own)
	_draw_hit_markers()
	if own.alive and not menu_open:
		_draw_reticle(own)
	_draw_hp_bar(own)
	_draw_kill_feed()
	_draw_indicator()
	if bot_debug:
		_draw_bot_debug()
	_draw_toast_and_banner()


# --- pieces ---------------------------------------------------------------------------------------------------

func _draw_hp_bar(own: TankState) -> void:
	var c: Dictionary = _cfg["hp_bar"]
	var w := float(c["width_px"])
	var h := float(c["height_px"])
	var x := (size.x - w) * 0.5
	var y := size.y - float(c["bottom_px"]) - h
	draw_rect(Rect2(x - 2, y - 2, w + 4, h + 4), ViewUtil.color(c["bg"]))
	var frac := clampf(float(own.hp) / float(own.max_hp), 0.0, 1.0)
	var col := ViewUtil.color(c["fill_low"] if frac <= float(c["low_frac"]) else c["fill"])
	draw_rect(Rect2(x, y, w * frac, h), col)
	_text(Vector2(x, y + h - 5), "HP %d / %d      %s" % [own.hp, own.max_hp, _ammo.to_upper()], int(_cfg["font_size"]),
		ViewUtil.color(c["text_color"]), HORIZONTAL_ALIGNMENT_CENTER, w)


## Where the cursor (reload ring) and the reticle (clamped to the gun's range) are on screen this frame.
func _locate_cursor(own: TankState) -> void:
	var third_person := _cam.mode == CameraRig.Mode.THIRD_PERSON
	_cursor_screen = size * 0.5 if third_person else get_viewport().get_mouse_position()
	_reticle_screen = _cursor_screen
	if not third_person:
		var pivot := own.pivot()
		var clamped := pivot + (_ctrl.aim_point - pivot).limit_length(own.def.gun.max_range_m)
		var s := _cam.screen_of(ViewUtil.v3(clamped, 0.0))
		if s != Vector2.INF:
			_reticle_screen = s


func _draw_reticle(own: TankState) -> void:
	var r: Dictionary = _cfg["reticle"]
	var gun := own.def.gun
	var third_person := _cam.mode == CameraRig.Mode.THIRD_PERSON
	var mouse := _cursor_screen
	var reticle_at := _reticle_screen
	var in_range := true
	var dist := 0.0
	if not third_person:
		dist = own.pivot().distance_to(_ctrl.aim_point)
		in_range = dist <= gun.max_range_m   # display only: the range comes from the GunDef
	var col := ViewUtil.color(r["in_range_color"] if in_range else r["out_range_color"])
	var ring := float(r["ring_radius_px"])
	var lw := float(r["line_px"])
	draw_arc(reticle_at, ring, 0.0, TAU, 40, col, lw, true)
	var gap := float(r["gap_px"])
	var cl := float(r["cross_len_px"])
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(reticle_at + d * gap, reticle_at + d * (gap + cl), col, lw)
	if not third_person:
		_text(reticle_at + Vector2(float(r["range_text_dx_px"]), float(r["range_text_dy_px"])), "%d m" % roundi(dist),
			int(r["range_text_size"]), col)
		if not os_cursor_dot and reticle_at.distance_to(mouse) > 3.0:
			draw_circle(mouse, float(r["cursor_dot_px"]), col)
	# reload ring around the cursor
	var rr: Dictionary = _cfg["reload_ring"]
	var frac := 1.0 - clampf(own.reload_left_s / gun.reload_s, 0.0, 1.0)
	var rad := float(rr["radius_px"])
	var width := float(rr["width_px"])
	draw_arc(mouse, rad, 0.0, TAU, 48, ViewUtil.color(rr["bg_color"]), width, true)
	if frac >= 1.0:
		draw_arc(mouse, rad, 0.0, TAU, 48, ViewUtil.color(rr["ready_color"]), width, true)
	else:
		draw_arc(mouse, rad, -PI * 0.5, -PI * 0.5 + TAU * frac, 48, ViewUtil.color(rr["loading_color"]), width, true)


func _draw_enemy_bars(own: TankState) -> void:
	var c: Dictionary = _cfg["enemy_bar"]
	for t in _match.state.tanks:
		if t.team == own.team or not t.alive:
			continue
		var base := _views[t.id].hull_root.global_position
		var top := base + Vector3(0.0, t.def.hull_height_m + t.def.turret_height_m + float(c["above_m"]), 0.0)
		var s := _cam.screen_of(top)
		if s == Vector2.INF:
			continue
		var w := float(c["width_px"])
		var h := float(c["height_px"])
		# fade out when the cursor or reticle is on top of it (close range: the bar sits right over the reticle)
		var near := minf(s.distance_to(_cursor_screen), s.distance_to(_reticle_screen)) if not menu_open and own.alive else INF
		var fade := clampf(inverse_lerp(float(c["fade_near_px"]), float(c["fade_far_px"]), near), float(c["fade_min_alpha"]), 1.0)
		var modulate_a := Color(1, 1, 1, fade)
		draw_rect(Rect2(s.x - w * 0.5 - 1, s.y - 1, w + 2, h + 2), ViewUtil.color(c["bg"]) * modulate_a)
		draw_rect(Rect2(s.x - w * 0.5, s.y, w * clampf(float(t.hp) / float(t.max_hp), 0.0, 1.0), h), ViewUtil.color(c["fill"]) * modulate_a)
		_text(Vector2(s.x - w, s.y - 4), _name_of(t), int(c["name_size"]), Color(1, 1, 1, fade), HORIZONTAL_ALIGNMENT_CENTER, w * 2.0)


func _draw_hit_markers() -> void:
	var hm: Dictionary = _cfg["hit_marker"]
	var total := float(hm["duration_s"])
	for m in _markers:
		var s := _cam.screen_of(m["world"])
		if s == Vector2.INF:
			continue
		var k := 1.0 - float(m["ttl"]) / total
		var col: Color = m["color"]
		col.a = 1.0 - k * k
		var at := s + Vector2(0.0, -float(hm["rise_px"]) * k - float(hm["stack_step_px"]) * float(m["slot"]))
		var outline_col := ViewUtil.color(hm["outline_color"])
		outline_col.a *= col.a
		var outline := int(hm["outline_px"])
		_text(at, String(m["text"]), int(hm["font_size"]), col, HORIZONTAL_ALIGNMENT_CENTER, 200.0, outline, outline_col, -100.0)
		if bool(hm["show_damage"]) and int(m["damage"]) > 0:
			_text(at + Vector2(0.0, float(hm["font_size"]) * 0.9), "-%d" % int(m["damage"]), int(hm["damage_font_size"]), col,
				HORIZONTAL_ALIGNMENT_CENTER, 200.0, outline, outline_col, -100.0)


func _draw_kill_feed() -> void:
	var c: Dictionary = _cfg["kill_feed"]
	var y := float(c["top_px"]) + float(c["font_size"])
	for f in _feed:
		_text(Vector2(0.0, y), String(f["text"]), int(c["font_size"]), Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT,
			size.x - float(c["right_px"]))
		y += float(c["line_px"])


func _draw_indicator() -> void:
	var c: Dictionary = _cfg["indicator"]
	_text(Vector2(float(c["left_px"]), size.y - float(c["bottom_px"])), indicator_text, int(c["font_size"]), ViewUtil.color(c["color"]))


func _draw_bot_debug() -> void:
	var c: Dictionary = _cfg["bot_debug"]
	var color := ViewUtil.color(c["color"])
	var pos := Vector2(float(c["left_px"]), float(c["top_px"]) + float(c["font_size"]))
	if bot == null:
		_text(pos, "bot: none (still target)", int(c["font_size"]), color)
		return
	var b := bot.bot
	var target := "-" if b.target_id < 0 else str(b.target_id)
	_text(pos, "bot %s | %s | fire block: %s | target: %s" % [bot.level, b.last_behaviour, b.fire_block, target],
		int(c["font_size"]), color)
	if not b.errors.is_empty():
		_text(pos + Vector2(0.0, float(c["font_size"]) + 4.0), "bot errors: " + ", ".join(b.errors), int(c["font_size"]),
			ViewUtil.color(c["error_color"]))
	var s := _cam.screen_of(ViewUtil.v3(b.aim_point, 0.0))
	if s == Vector2.INF:
		return
	var r := float(c["marker_radius_px"])
	var lw := float(c["marker_line_px"])
	var mc := ViewUtil.color(c["marker_color"])
	draw_arc(s, r, 0.0, TAU, 24, mc, lw, true)
	draw_line(s + Vector2(-r, -r), s + Vector2(r, r), mc, lw)
	draw_line(s + Vector2(-r, r), s + Vector2(r, -r), mc, lw)
	_text(s + Vector2(r + 4.0, -r), "bot aim", int(c["marker_font_size"]), mc)


func _draw_toast_and_banner() -> void:
	if _toast_left > 0.0:
		var col := Color(1, 1, 1, clampf(_toast_left, 0.0, 1.0))
		_text(Vector2(0.0, size.y * 0.2), _toast, int(_cfg["font_size"]) + 8, col, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if end_state != End.NONE and not menu_open:
		var b: Dictionary = _cfg["end_banner"]
		var won := end_state == End.WON
		_text(Vector2(0.0, size.y * 0.38), "TARGET DESTROYED" if won else "YOU WERE DESTROYED", int(b["font_size"]),
			ViewUtil.color(b["win_color"] if won else b["lose_color"]), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0.0, size.y * 0.38 + float(b["sub_font_size"]) * 2.0), "R = restart    Esc = menu", int(b["sub_font_size"]),
			Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Text with a dark outline for readability over any ground. [param outline] / [param outline_color] default to the
## HUD-wide `text_outline_px` / `text_outline_color`; [param dx] shifts the text sideways (used to centre in a wide box).
func _text(pos: Vector2, text: String, font_size: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, outline: int = -1,
		outline_color: Color = Color(0, 0, 0, -1), dx: float = 0.0) -> void:
	var o := int(_cfg["text_outline_px"]) if outline < 0 else outline
	var oc := ViewUtil.color(_cfg["text_outline_color"]) if outline_color.a < 0.0 else outline_color
	oc.a *= minf(color.a * 1.5, 1.0)
	var p := pos + Vector2(dx, 0.0)
	draw_string_outline(_font, p, text, align, width, font_size, o, oc)
	draw_string(_font, p, text, align, width, font_size, color)
