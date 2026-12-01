class_name MatchHud
extends Control
## The match mode parts of the HUD (`data/view/hud.json` `match`): the top strip (clock, next wave, both HQ bars, depot markers, the
## score: a child [TopStrip] with the skin, laid out by `hud_layout.json`), the respawn countdown while the own tank is dead, small HP
## bars over damaged wave vehicles and structures (only what the team sees), far-zoom team squares for the wave vehicles and a ring under
## super wave units. Those world overlays follow the camera, so they are redrawn every frame while a match runs (the strip is not). The `hq_immune` hint of the player's own shells is asked of the duel's HUD as a toast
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
var _strip: TopStrip = TopStrip.new()
var _super_lanes: Dictionary = {}   # lane -> whether the own side's last wave there was a super wave (toast on a change)


## [param hud_cfg] = `hud.json`, [param team_colors] = `world.json` `map.objective.team_colors` (keys "0", "1", "neutral").
func setup(hud_cfg: Dictionary, team_colors: Dictionary) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["match"]
	_team_colors = team_colors
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_strip.setup()
	add_child(_strip)
	visible = false


## Shows the score of two sides (yours first) in the top strip's dial (the skirmish score); the strip then shows without a match mode.
func set_score(mine: int, theirs: int) -> void:
	_strip.set_score(mine, theirs)
	visible = true


## Hides the score again.
func clear_score() -> void:
	_strip.clear_score()


## The top strip (tests, and the duel when it wants to place the message slot under it).
func strip() -> TopStrip:
	return _strip


## Binds to a new match; shown only in match mode.
func bind(p_match: Match, own_id: int, cam: CameraRig, sight: SightView, units: UnitViews) -> void:
	_match = p_match
	_own_id = own_id
	_cam = cam
	_sight = sight
	_units = units
	_last_immune_tick = -1000000
	_super_lanes.clear()
	_strip.bind(p_match, own_id)
	visible = p_match.state.match_mode
	queue_redraw()


## Back to the start panel.
func unbind() -> void:
	_match = null
	_strip.unbind()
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
	if visible and _match != null and _match.state.match_mode:   # the world overlays follow the camera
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
	_draw_respawn()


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
