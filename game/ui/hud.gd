class_name Hud
extends Control
## The duel HUD, drawn in one pass: own HP bar and ammo, reticle with range indicator, reload ring around the cursor,
## enemy HP bars over the tanks, hit markers at impact points, kill feed, scheme / camera indicator, toasts, end banner.
## Reads sim state and events only. Sizes and colours: `data/view/hud.json`.

enum End { NONE, WON, LOST }

var end_state: End = End.NONE
## "Scheme A | Follow camera" style line.
var indicator_text: String = ""
## False while the start panel is up (nothing is drawn then).
var active: bool = false
## False while a menu is open (the system cursor is shown then).
var show_reticle: bool = true

var _cfg: Dictionary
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


func setup(db: DataDB, hud_cfg: Dictionary) -> void:
	_db = db
	_cfg = hud_cfg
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
				var y := target.def.hull_height_m * 0.6
				if e.data["part"] == "turret" and target.def.has_turret:
					y = target.def.hull_height_m + target.def.turret_height_m * 0.5
				var result: String = e.data["result"]
				_markers.append({
					"world": ViewUtil.v3(p, y + 0.5), "text": hm["texts"][result], "color": ViewUtil.color(hm["colors"][result]),
					"ttl": float(hm["duration_s"]), "damage": int(e.data["damage"]),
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
	_draw_enemy_bars(own)
	_draw_hit_markers()
	if own.alive and show_reticle:
		_draw_reticle(own)
	_draw_hp_bar(own)
	_draw_kill_feed()
	_draw_indicator()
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


func _draw_reticle(own: TankState) -> void:
	var r: Dictionary = _cfg["reticle"]
	var gun := own.def.gun
	var third_person := _cam.mode == CameraRig.Mode.THIRD_PERSON
	var mouse := size * 0.5 if third_person else get_viewport().get_mouse_position()
	var pivot := own.pivot()
	var in_range := true
	var reticle_at := mouse
	var dist := 0.0
	if not third_person:
		dist = pivot.distance_to(_ctrl.aim_point)
		in_range = dist <= gun.max_range_m
		var clamped := pivot + (_ctrl.aim_point - pivot).limit_length(gun.max_range_m)
		var s := _cam.screen_of(ViewUtil.v3(clamped, 0.0))
		if s != Vector2.INF:
			reticle_at = s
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
		if reticle_at.distance_to(mouse) > 3.0:
			draw_circle(mouse, 3.0, col)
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
		draw_rect(Rect2(s.x - w * 0.5 - 1, s.y - 1, w + 2, h + 2), ViewUtil.color(c["bg"]))
		draw_rect(Rect2(s.x - w * 0.5, s.y, w * clampf(float(t.hp) / float(t.max_hp), 0.0, 1.0), h), ViewUtil.color(c["fill"]))
		_text(Vector2(s.x - 100.0, s.y - 4), _name_of(t), int(c["name_size"]), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 200.0)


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
		var at := s + Vector2(0.0, -float(hm["rise_px"]) * k)
		_text(at, String(m["text"]), int(hm["font_size"]), col, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if bool(hm["show_damage"]) and int(m["damage"]) > 0:
			_text(at + Vector2(0.0, float(hm["font_size"]) * 0.9), "-%d" % int(m["damage"]), int(hm["damage_font_size"]), col,
				HORIZONTAL_ALIGNMENT_CENTER, 0.0)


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


func _draw_toast_and_banner() -> void:
	if _toast_left > 0.0:
		var col := Color(1, 1, 1, clampf(_toast_left, 0.0, 1.0))
		_text(Vector2(0.0, size.y * 0.2), _toast, int(_cfg["font_size"]) + 8, col, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if end_state != End.NONE:
		var b: Dictionary = _cfg["end_banner"]
		var won := end_state == End.WON
		_text(Vector2(0.0, size.y * 0.38), "TARGET DESTROYED" if won else "YOU WERE DESTROYED", int(b["font_size"]),
			ViewUtil.color(b["win_color"] if won else b["lose_color"]), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0.0, size.y * 0.38 + float(b["sub_font_size"]) * 2.0), "R = restart    Esc = menu", int(b["sub_font_size"]),
			Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Text with a dark outline for readability over any ground.
func _text(pos: Vector2, text: String, font_size: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string_outline(_font, pos, text, align, width, font_size, 4, Color(0, 0, 0, color.a * 0.85))
	draw_string(_font, pos, text, align, width, font_size, color)
