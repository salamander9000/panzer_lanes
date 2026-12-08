class_name MatchHud
extends Control
## The match mode parts of the HUD (`data/view/hud.json` `match`): the top strip (clock, next wave, both HQ bars, depot markers, the
## score: a child [TopStrip] with the skin, laid out by `hud_layout.json`), small HP
## bars over damaged wave vehicles and structures (only what the team sees), far-zoom team squares for the wave vehicles (super wave units are told apart by paint, ADR 0052: [UnitView]). Those
## world overlays follow the camera, so they are redrawn every frame while a match runs (the strip is not). The `hq_immune` hint of the player's own shells is asked of the duel's HUD as a toast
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
var _last_lock_tick: int = -1000000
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
	_last_lock_tick = -1000000
	_super_lanes.clear()
	_strip.bind(p_match, own_id)
	visible = p_match.state.match_mode
	queue_redraw()


## Back to the start panel.
func unbind() -> void:
	_match = null
	_strip.unbind()
	visible = false


## The `hq_immune` hint: a shell of the player's own tank hit an HQ that cannot be damaged yet. The lock hints (ADR 0062, `match.lock`): the own tank
## stands in the ring of a locked enemy depot (`capture_progress` state `locked` names it among the blockers: "Depot locked: destroy the front
## pillboxes (2 left)", at most every `repeat_s`), and the last gate of a depot the own side attacks fell (`depot_lock` unlocked).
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
		if e.type == &"capture_progress" and str(e.data["state"]) == "locked" and (e.data["tanks"] as Array).has(_own_id):
			var lock: Dictionary = _cfg["lock"]
			if _match.state.tick - _last_lock_tick >= roundi(float(lock["repeat_s"]) * float(_match.rules.tick_hz)):
				_last_lock_tick = _match.state.tick
				toast_requested.emit(lock_text(str(lock["text"]), int(e.data["gates_alive"])))
		elif e.type == &"depot_lock" and not bool(e.data["locked"]) and int(e.data["owner"]) != _match.state.tanks[_own_id].team:
			toast_requested.emit(str((_cfg["lock"] as Dictionary)["open_text"]) % depot_label(str(e.data["depot"])))
		if e.type == &"hq_immune" and int(e.data["owner"]) == _own_id and _match.state.tick - _last_immune_tick >= 60:
			_last_immune_tick = _match.state.tick
			toast_requested.emit(str(_cfg["hq_immune_text"]))


func _process(_delta: float) -> void:
	if visible and _match != null and _match.state.match_mode and not (_match.state.match_rules != null and _match.state.match_rules.skirmish):
		queue_redraw()   # the world overlays follow the camera (a skirmish has none)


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
	if not state.match_mode or state.match_rules == null or not state.match_rules.waves_on:   # no waves (ADR 0045): no countdown
		return -1
	var hq := state.hq_of(team)
	if hq == null or not hq.alive:
		return -1
	return state.match_rules.first_wave_ticks + state.next_wave[team] * state.match_rules.wave_interval_ticks


## The respawn line for [param seconds] left with [param fmt] ("Respawn in %d s"); the [Hud] shows it as the message slot's status line.
static func respawn_text(fmt: String, seconds: int) -> String:
	return fmt % seconds


## The short depot name shown under its icon: the objective id without the `depot_` prefix, upper case (`depot_w` -> "W").
static func depot_label(depot_id: String) -> String:
	return depot_id.trim_prefix("depot_").to_upper()


## The "depot locked" hint with [param gates_alive] front pillboxes left (`match.lock.text`, one `%d`).
static func lock_text(fmt: String, gates_alive: int) -> String:
	return fmt % maxi(gates_alive, 0)


## The roman numeral of structure step [param step] (1..): "I", "II", "III", "IV", ... ("" for 0: the structure has not stepped up yet).
static func step_numeral(step: int) -> String:
	var out := ""
	var rest := maxi(step, 0)
	for pair: Array in [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]:
		while rest >= int(pair[0]):
			out += str(pair[1])
			rest -= int(pair[0])
	return out


## The title of a structure for the plate and the aim readout: its name and its step numeral ("Front pillbox II"); the plain name while step 0.
static func structure_title(u_name: String, step: int) -> String:
	return u_name if step <= 0 else "%s %s" % [u_name, step_numeral(step)]


# --- drawing ----------------------------------------------------------------------------------------------------------

func _team_color(team: int) -> Color:
	return ViewUtil.color(_team_colors[str(team) if team >= 0 else "neutral"])


func _text(pos: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
		width: float = -1.0) -> void:
	HudText.draw(self, _font, _hud_cfg, pos, text, font_size, color, align, width)


func _draw() -> void:
	if _match == null or not _match.state.match_mode:
		return
	if _match.state.match_rules != null and _match.state.match_rules.skirmish:   # no waves, structures or depots: nothing in the world to mark
		return
	_draw_unit_markers()
	_draw_unit_bars()


## Where unit [param u] is drawn (ground, sim plane): its view's node, else its state position.
func _ground_of(u: UnitState) -> Vector2:
	var v: UnitView = _units.view_of(u.id) if _units != null else null
	if v != null:
		var p := v.hull_root.global_position
		return Vector2(p.x, p.z)
	return u.pos


## True when the plate of [param u] is drawn: it is damaged, or it is a structure that stepped up (`unit_bar.step_min_px_per_m`: only while the
## camera is close enough, so a far zoom is not covered in numerals) and [param px_per_m] is at least that.
static func plate_wanted(u: UnitState, step_min_px_per_m: float, px_per_m: float) -> bool:
	return u.hp < u.max_hp or (u.is_structure() and u.step > 0 and px_per_m >= step_min_px_per_m)


## HP bars over the damaged, living wave vehicles and structures the team sees (an own unit always); a structure that stepped up (ADR 0062) wears its
## step as a roman numeral right of the bar (the bar is the new, bigger max hp).
func _draw_unit_bars() -> void:
	var c: Dictionary = _cfg["unit_bar"]
	var own_team := _match.state.tanks[_own_id].team
	for u in _match.state.units:
		if not u.is_active() or not _sight.unit_shown(u):
			continue
		var g := _ground_of(u)
		var px := _cam.px_per_m(g) if u.is_structure() and u.step > 0 and u.hp >= u.max_hp else 0.0   # only an undamaged stepped structure needs the zoom
		if not plate_wanted(u, float(c["step_min_px_per_m"]), px):
			continue
		var s := _cam.screen_of(ViewUtil.v3(g, u.def.height_m + float(c["above_m"])))
		if s == Vector2.INF:
			continue
		var structure := u.is_structure()
		var w := float(c["structure_width_px" if structure else "width_px"])
		var h := float(c["structure_height_px" if structure else "height_px"])
		draw_rect(Rect2(s.x - w * 0.5 - 1.0, s.y - 1.0, w + 2.0, h + 2.0), ViewUtil.color(c["bg"]))
		var col := ViewUtil.color(c["fill_friendly" if u.team == own_team else "fill_enemy"])
		draw_rect(Rect2(s.x - w * 0.5, s.y, w * clampf(float(u.hp) / float(u.max_hp), 0.0, 1.0), h), col)
		if structure and u.step > 0:
			_draw_step_plate(Vector2(s.x + w * 0.5 + float(c["step_gap_px"]), s.y + h * 0.5), step_numeral(u.step), c)


## The step numeral of a structure on a small framed dark plate whose left edge middle is [param at] (`unit_bar.step_*`): a plate (at least as wide as it is
## tall) so an "I" cannot pass for a tick or an end cap of the bar.
func _draw_step_plate(at: Vector2, numeral: String, c: Dictionary) -> void:
	var fs := int(c["step_text_size"])
	var pad := float(c.get("step_pad_px", 5.0))
	var tw := _font.get_string_size(numeral, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	var ph := float(fs) + pad
	var pw := maxf(tw + 2.0 * pad, ph + 4.0)
	var rect := Rect2(at.x, at.y - ph * 0.5, pw, ph)
	var col := ViewUtil.color(c["step_color"])
	draw_rect(rect, ViewUtil.color(c.get("step_plate_bg", [0.04, 0.04, 0.04, 0.88])))
	draw_rect(rect, col, false, float(c.get("step_frame_px", 1.5)))
	_text(Vector2(rect.position.x, rect.position.y + ph * 0.5 + float(fs) * 0.36), numeral, fs, col, HORIZONTAL_ALIGNMENT_CENTER, pw)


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
