class_name MatchHud
extends Control
## The match mode parts of the HUD (`data/view/hud.json` `match`): the match clock and the next-wave countdown at the top centre, both HQ
## bars beside them (own left, enemy right), one icon per depot (owner colour, a capture arc in the capturing team's colour), the
## respawn countdown while the own tank is dead, small HP bars over damaged wave vehicles and structures (only what the team sees) and
## far-zoom team squares for the wave vehicles. The `hq_immune` hint of the player's own shells is asked of the duel's HUD as a toast
## ([signal toast_requested]). The match end banner is the duel HUD's ([Hud]). Reads the sim state and events only.

## A short message for the player (the duel passes it to [method Hud.show_toast]).
signal toast_requested(text: String)

var _cfg: Dictionary = {}
var _team_colors: Dictionary = {}
var _match: Match = null
var _own_id: int = 0
var _cam: CameraRig = null
var _sight: SightView = null
var _units: UnitViews = null
var _font: Font = ThemeDB.fallback_font
var _hud_cfg: Dictionary = {}
var _last_immune_tick: int = -1000000
var _super_lanes: Dictionary = {}   # lane -> whether the own side's last wave there was a super wave (toast on a change)


## [param hud_cfg] = `hud.json`, [param team_colors] = `world.json` `map.objective.team_colors` (keys "0", "1", "neutral").
func setup(hud_cfg: Dictionary, team_colors: Dictionary) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["match"]
	_team_colors = team_colors
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


## Binds to a new match; shown only in match mode.
func bind(p_match: Match, own_id: int, cam: CameraRig, sight: SightView, units: UnitViews) -> void:
	_match = p_match
	_own_id = own_id
	_cam = cam
	_sight = sight
	_units = units
	_last_immune_tick = -1000000
	_super_lanes.clear()
	visible = p_match.state.match_mode
	queue_redraw()


## Back to the start panel.
func unbind() -> void:
	_match = null
	visible = false


## The `hq_immune` hint: a shell of the player's own tank hit an HQ that cannot be damaged yet.
func on_step(events: Array[SimEvent]) -> void:
	if _match == null:
		return
	for e in events:
		if e.type == &"wave_spawned" and int(e.data["team"]) == _match.state.tanks[_own_id].team:
			var lane := int(e.data["lane"])
			var sup := bool(e.data.get("super", false))
			if sup != bool(_super_lanes.get(lane, false)):   # the own side's super wave starts / ends on this lane
				_super_lanes[lane] = sup
				var key := "text" if sup else "end_text"
				toast_requested.emit(str(_cfg["super"][key]) % str(_match.state.map.lanes[lane].name))
		if e.type == &"hq_immune" and int(e.data["owner"]) == _own_id and _match.state.tick - _last_immune_tick >= 60:
			_last_immune_tick = _match.state.tick
			toast_requested.emit(str(_cfg["hq_immune_text"]))


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


# --- pure helpers (tests) -------------------------------------------------------------------------------------------

## "m:ss" of [param ticks] ticks at [param hz] (floored; negative = 0): the match clock ("0:00", "12:05").
static func clock_text(ticks: int, hz: float) -> String:
	var secs := maxi(int(floor(float(ticks) / hz)), 0)
	return "%d:%02d" % [secs / 60, secs % 60]


## Whole seconds until [param target_tick] (rounded up; 0 when reached).
static func seconds_until(target_tick: int, tick: int, hz: float) -> int:
	return maxi(int(ceil(float(target_tick - tick) / hz)), 0)


## The tick the next wave of [param team] spawns at (`first_wave_s` + waves spawned x `wave_interval_s` of `rules/match.json`, as
## the sim's wave rule counts it), or -1 when the team's HQ is gone or there is no match state.
static func next_wave_tick(state: MatchState, team: int) -> int:
	if not state.match_mode or state.match_rules == null:
		return -1
	var hq := state.hq_of(team)
	if hq == null or not hq.alive:
		return -1
	return state.match_rules.first_wave_ticks + state.next_wave[team] * state.match_rules.wave_interval_ticks


## The respawn line for [param seconds] left with [param fmt] ("Respawn in %d s").
static func respawn_text(fmt: String, seconds: int) -> String:
	return fmt % seconds


## The short depot name shown under its icon: the objective id without the `depot_` prefix, upper case (`depot_w` -> "W").
static func depot_label(depot_id: String) -> String:
	return depot_id.trim_prefix("depot_").to_upper()


# --- drawing ----------------------------------------------------------------------------------------------------------

func _team_color(team: int) -> Color:
	return ViewUtil.color(_team_colors[str(team) if team >= 0 else "neutral"])


func _text(pos: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
		width: float = -1.0) -> void:
	HudText.draw(self, _font, _hud_cfg, pos, text, font_size, color, align, width)


func _draw() -> void:
	if _match == null or not _match.state.match_mode:
		return
	if _match.state.match_rules != null and _match.state.match_rules.skirmish:   # no waves, structures or depots: the respawn line and the score ([SkirmishHud])
		_draw_respawn()
		return
	_draw_super_rings()
	_draw_unit_markers()
	_draw_unit_bars()
	_draw_top()
	_draw_respawn()


func _draw_top() -> void:
	var state := _match.state
	var hz := float(_match.rules.tick_hz)
	var cx := size.x * 0.5
	var top := float(_cfg["top_px"])
	var clock_size := int(_cfg["clock_size"])
	HudText.centered(self, _font, _hud_cfg, cx, top + clock_size, clock_text(state.tick, hz), clock_size, ViewUtil.color(_cfg["clock_color"]))
	var own_team := state.tanks[_own_id].team
	var wave_tick := next_wave_tick(state, own_team)
	var wave_line := str(_cfg["wave_over_text"]) if wave_tick < 0 else str(_cfg["wave_text"]) % clock_text(
		seconds_until(wave_tick, state.tick, hz) * int(hz), hz)
	var wave_size := int(_cfg["wave_size"])
	HudText.centered(self, _font, _hud_cfg, cx, top + clock_size + wave_size + 4.0, wave_line, wave_size, ViewUtil.color(_cfg["wave_color"]))
	var bar: Dictionary = _cfg["hq_bar"]
	var w := float(bar["width_px"])
	var gap := float(bar["gap_px"])
	_draw_hq_bar(state.hq_of(own_team), Rect2(cx - gap - w, top, w, float(bar["height_px"])), true)
	_draw_hq_bar(state.hq_of(1 - own_team), Rect2(cx + gap, top, w, float(bar["height_px"])), false)
	_draw_depots(cx)


func _draw_hq_bar(hq: UnitState, r: Rect2, own: bool) -> void:
	var bar: Dictionary = _cfg["hq_bar"]
	draw_rect(r.grow(2.0), ViewUtil.color(bar["bg"]))
	var label := str(bar["own_label" if own else "enemy_label"])
	if hq == null:
		_text(Vector2(r.position.x, r.end.y - 3.0), label + " -", int(bar["text_size"]), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		return
	var frac := clampf(float(hq.hp) / float(maxi(hq.max_hp, 1)), 0.0, 1.0)
	var col := ViewUtil.color(bar["dead_color"] if not hq.alive else bar["own_color" if own else "enemy_color"])
	var fill := Rect2(r.position, Vector2(r.size.x * frac, r.size.y))
	if not own:   # the enemy bar drains towards its far edge, so both bars drain away from the clock
		fill.position.x = r.end.x - fill.size.x
	draw_rect(fill, col)
	_text(Vector2(r.position.x, r.end.y - 3.0), "%s %d / %d" % [label, hq.hp, hq.max_hp], int(bar["text_size"]), Color.WHITE,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw_depots(cx: float) -> void:
	var state := _match.state
	if state.depots.is_empty():
		return
	var cfg: Dictionary = _cfg["depot"]
	var ordered: Array[DepotState] = state.depots.duplicate()
	ordered.sort_custom(func(a: DepotState, b: DepotState) -> bool: return a.pos.x < b.pos.x)
	var spacing := float(cfg["spacing_px"])
	var r := float(cfg["radius_px"])
	var x0 := cx - spacing * float(ordered.size() - 1) * 0.5
	var y := float(cfg["top_px"]) + r
	for i in ordered.size():
		var d := ordered[i]
		var at := Vector2(x0 + spacing * float(i), y)
		draw_circle(at, r + float(cfg["outline_px"]), ViewUtil.color(cfg["outline_color"]))
		draw_circle(at, r, _team_color(d.owner))
		if d.progress > 0.0:   # the capturer's arc from the top, clockwise
			draw_arc(at, r + float(cfg["arc_px"]) * 0.5 + float(cfg["outline_px"]), -PI * 0.5, -PI * 0.5 + TAU * d.progress, 32,
				_team_color(1 - d.owner), float(cfg["arc_px"]), true)
		HudText.centered(self, _font, _hud_cfg, at.x, at.y + r + float(cfg["label_size"]) + 6.0, depot_label(d.id), int(cfg["label_size"]), Color.WHITE)


func _draw_respawn() -> void:
	var own := _match.state.tanks[_own_id]
	if own.alive or own.respawn_tick < 0:
		return
	var c: Dictionary = _cfg["respawn"]
	var secs := seconds_until(own.respawn_tick, _match.state.tick, float(_match.rules.tick_hz))
	HudText.centered(self, _font, _hud_cfg, size.x * 0.5, size.y * float(c["y_frac"]), respawn_text(str(c["text"]), secs),
		int(c["font_size"]), ViewUtil.color(c["color"]))


## Where unit [param u] is drawn (ground, sim plane): its view's node, else its state position.
func _ground_of(u: UnitState) -> Vector2:
	var v: UnitView = _units.view_of(u.id) if _units != null else null
	if v != null:
		var p := v.hull_root.global_position
		return Vector2(p.x, p.z)
	return u.pos


## HP bars over the damaged, living wave vehicles and structures the team sees (an own unit always).
func _draw_unit_bars() -> void:
	var c: Dictionary = _cfg["unit_bar"]
	var own_team := _match.state.tanks[_own_id].team
	for u in _match.state.units:
		if not u.is_active() or u.hp >= u.max_hp or not _sight.unit_shown(u):
			continue
		var g := _ground_of(u)
		var s := _cam.screen_of(ViewUtil.v3(g, u.def.height_m + float(c["above_m"])))
		if s == Vector2.INF:
			continue
		var structure := u.is_structure()
		var w := float(c["structure_width_px" if structure else "width_px"])
		var h := float(c["structure_height_px" if structure else "height_px"])
		draw_rect(Rect2(s.x - w * 0.5 - 1.0, s.y - 1.0, w + 2.0, h + 2.0), ViewUtil.color(c["bg"]))
		var col := ViewUtil.color(c["fill_friendly" if u.team == own_team else "fill_enemy"])
		draw_rect(Rect2(s.x - w * 0.5, s.y, w * clampf(float(u.hp) / float(u.max_hp), 0.0, 1.0), h), col)


## A gold ring on the ground around every super wave unit the team sees (ADR 0042); a minimum size so it reads zoomed out.
func _draw_super_rings() -> void:
	var c: Dictionary = _cfg["super"]
	for u in _match.state.units:
		if not u.super_wave or u.is_structure() or not u.is_active() or not _sight.unit_shown(u):
			continue
		var g := _ground_of(u)
		var s := _cam.screen_of(ViewUtil.v3(g, 0.0))
		if s == Vector2.INF:
			continue
		var r := maxf(_cam.px_per_m(g) * float(c["ring_m"]), float(c["ring_min_px"]))
		draw_arc(s, r, 0.0, TAU, 24, ViewUtil.color(c["ring_color"]), float(c["ring_px"]), true)


## Team squares over wave vehicles whose hull is shorter than `unit_marker.min_px` on screen (zoomed out).
func _draw_unit_markers() -> void:
	var c: Dictionary = _cfg["unit_marker"]
	var own_team := _match.state.tanks[_own_id].team
	var sz := float(c["size_px"])
	var oc := ViewUtil.color(c["outline_color"])
	for u in _match.state.units:
		if u.is_structure() or not u.is_active() or not _sight.unit_shown(u):
			continue
		var g := _ground_of(u)
		if _cam.px_per_m(g) * u.def.length_m >= float(c["min_px"]):
			continue
		var s := _cam.screen_of(ViewUtil.v3(g, 0.0))
		if s == Vector2.INF:
			continue
		var rect := Rect2(s - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
		draw_rect(rect.grow(float(c["outline_px"])), oc)
		draw_rect(rect, ViewUtil.color(c["friendly_color" if u.team == own_team else "enemy_color"]))
