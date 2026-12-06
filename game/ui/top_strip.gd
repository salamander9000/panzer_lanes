class_name TopStrip
extends HudPart
## The top of the HUD frame as three pieces (ADR 0058, direction B): the own HQ plate in the top left corner, the enemy HQ plate in the top right
## corner and the clock plate alone at the top centre (clock + next wave in a dial window; the radio set of the map-table theme, a grey / drab plate with
## a black number block in the faction themes), the depot markers in a row under the clock (team colour, capture arc, letter). Without a match (a duel) only
## the clock plate's score dial shows, and only when a score was set: [method set_score] / [method clear_score] (the skirmish score of ADR 0043: your team first). Layout: `hud_layout.json`
## `strip`. Reads the sim at `refresh_hz` ([MatchHud] helpers for the clock texts); redraws when a shown value changed.

var _cfg: Dictionary = {}
var _match: Match = null
var _own_id: int = 0
var _score: Vector2i = Vector2i(-1, -1)
var _skirmish: bool = false   # a skirmish (ADR 0043): the dial shows the kill score (and its target, the clock); no HQ bars, no depots
var _target: int = 0
var _lay: Dictionary = {}
# caches
var _clock: String = ""
var _wave: String = ""
var _own_hp: int = 0
var _own_max: int = 1
var _own_fr: float = 0.0
var _own_alive: bool = false
var _en_hp: int = 0
var _en_max: int = 1
var _en_fr: float = 0.0
var _en_alive: bool = false
var _has_hqs: bool = false
var _depots: Array[Dictionary] = []   # {label, owner (team or -1), progress, capturer}
var _own_team: int = 0


func setup(layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	setup_part(layout, p_skin)
	_cfg = layout_data["strip"]
	visible = false


## Binds to a new match (the strip shows for a match mode state, or once a score is set).
func bind(p_match: Match, own_id: int) -> void:
	_match = p_match
	_own_id = own_id
	_own_team = p_match.state.tanks[own_id].team
	_skirmish = p_match.state.match_rules != null and p_match.state.match_rules.skirmish
	_refresh_visible()
	_relayout_all()
	_poll()


func unbind() -> void:
	_match = null
	_score = Vector2i(-1, -1)
	_skirmish = false
	visible = false


## Shows the score of two sides (yours first) in the dial, e.g. the skirmish score.
func set_score(mine: int, theirs: int) -> void:
	_score = Vector2i(mine, theirs)
	_refresh_visible()


## Hides the score again.
func clear_score() -> void:
	_score = Vector2i(-1, -1)
	_refresh_visible()


func has_score() -> bool:
	return _score.x >= 0


## The lane match's strip (HQ bars, depots): a match without the skirmish rules.
func _hq_mode() -> bool:
	return _match != null and _match.state.match_mode and not _skirmish


func _refresh_visible() -> void:
	var was := visible
	visible = _match != null and (_hq_mode() or _skirmish or has_score())
	if visible != was:
		_relayout_all()


## The strip's rectangles in canvas px for a frame: `{panel, dial, left, right, left_panel, right_panel, depot_y, knobs, knob_l, knob_r}`. `panel` = the clock plate
## alone at the top centre (it holds the `dial` window); with [param hq_mode] (a lane match) the two HQ plates `left_panel` / `right_panel` sit in the frame's top corners
## ([param margin] in) and `left` / `right` are the HQ blocks inside them (empty rects without it). Pure.
static func compute_layout(cfg: Dictionary, frame: Rect2, margin: float, hq_mode: bool, knobs: bool = false) -> Dictionary:
	var pad := float(cfg["pad_px"])
	var h := float(cfg["height_px"])
	var dial_w := float(cfg["dial_w_px"])
	var side_w := float(cfg["side_w_px"])
	var top := frame.position.y + margin
	var cx := frame.position.x + frame.size.x * 0.5
	var panel := Rect2(cx - dial_w * 0.5 - pad, top, dial_w + pad * 2.0, h)
	var dial_top := float(cfg["dial_top_px"])   # the dial window starts below the panel's top decoration (the German stencil bar)
	var dial := Rect2(cx - dial_w * 0.5, top + dial_top, dial_w, h - 2.0 * dial_top)   # the same margin above (clear of the decoration) and below
	var left := Rect2()
	var right := Rect2()
	var left_panel := Rect2()
	var right_panel := Rect2()
	var knob_w := (float(cfg["knob_r_px"]) * 2.0 + float(cfg["knob_gap_px"])) if knobs and hq_mode else 0.0   # a radio knob at each plate's outer end
	var knob_l := Vector2.ZERO
	var knob_r := Vector2.ZERO
	if hq_mode:
		var hq_h := float(cfg["hq_h_px"])
		var plate_w := side_w + pad * 2.0 + knob_w
		left_panel = Rect2(frame.position.x + margin, top, plate_w, hq_h)
		right_panel = Rect2(frame.end.x - margin - plate_w, top, plate_w, hq_h)
		left = Rect2(left_panel.position.x + pad + knob_w, top + pad, side_w, hq_h - pad * 2.0)
		right = Rect2(right_panel.position.x + pad, top + pad, side_w, hq_h - pad * 2.0)
		knob_l = Vector2(left_panel.position.x + knob_w * 0.5 + pad * 0.5, top + hq_h * 0.5)
		knob_r = Vector2(right_panel.end.x - knob_w * 0.5 - pad * 0.5, top + hq_h * 0.5)
	return {"panel": panel, "dial": dial, "left": left, "right": right, "left_panel": left_panel, "right_panel": right_panel, "knob_l": knob_l, "knob_r": knob_r,
			"knobs": knob_w > 0.0, "depot_y": top + h + float((cfg["depot"] as Dictionary)["gap_px"])}


## The plates of a laid-out strip an edge arrow keeps clear of: the clock plate, with [param hq_mode] the two HQ plates and the row of [param depot_count] depot markers
## under the clock ([param lay] = [method compute_layout]).
static func keepouts(cfg: Dictionary, lay: Dictionary, hq_mode: bool, depot_count: int) -> Array[Rect2]:
	var out: Array[Rect2] = [lay["panel"]]
	if hq_mode:
		out.append(lay["left_panel"])
		out.append(lay["right_panel"])
		if depot_count > 0:
			var d: Dictionary = cfg["depot"]
			var w := float(d["spacing_px"]) * float(depot_count - 1) + float(d["size_px"]) + 4.0
			var cx := (lay["panel"] as Rect2).get_center().x
			out.append(Rect2(cx - w * 0.5, float(lay["depot_y"]) - 2.0, w, float(d["size_px"]) + 4.0))
	return out


func _relayout() -> void:
	if _cfg.is_empty():
		return
	_lay = compute_layout(_cfg, frame, float(layout_data["frame"]["margin_px"]), _hq_mode(), bool(skin.decor("knobs")))
	for key: String in ["panel", "dial", "left", "right", "left_panel", "right_panel"]:   # every plate and bar on whole screen pixels
		_lay[key] = UiPixels.snap_rect(_lay[key], px_scale)
	_lay["depot_y"] = UiPixels.snap(float(_lay["depot_y"]), px_scale)


func _poll() -> void:
	if _match == null:
		return
	var state := _match.state
	var hz := float(_match.rules.tick_hz)
	_clock = MatchHud.clock_text(state.tick, hz)
	if _skirmish:   # the kill score, own team first, and the kills the first team needs (read from the sim, no duel wiring)
		_score = Vector2i(state.kills[_own_team], state.kills[1 - _own_team])
		_target = state.kill_target
	elif state.match_mode:
		var wave_tick := MatchHud.next_wave_tick(state, _own_team)
		_wave = str(_cfg["wave_over_text"]) if wave_tick < 0 else str(_cfg["wave_text"]) % MatchHud.clock_text(
				MatchHud.seconds_until(wave_tick, state.tick, hz) * int(hz), hz)
		var own_hq := state.hq_of(_own_team)
		var en_hq := state.hq_of(1 - _own_team)
		_has_hqs = own_hq != null and en_hq != null
		if own_hq != null:
			_own_hp = own_hq.hp
			_own_max = maxi(own_hq.max_hp, 1)
			_own_alive = own_hq.alive
			_own_fr = clampf(float(own_hq.hp) / float(_own_max), 0.0, 1.0)
		if en_hq != null:
			_en_hp = en_hq.hp
			_en_max = maxi(en_hq.max_hp, 1)
			_en_alive = en_hq.alive
			_en_fr = clampf(float(en_hq.hp) / float(_en_max), 0.0, 1.0)
		_depots.clear()
		var ordered: Array[DepotState] = state.depots.duplicate()
		ordered.sort_custom(func(a: DepotState, b: DepotState) -> bool: return a.pos.x < b.pos.x)
		for d in ordered:
			_depots.append({"label": MatchHud.depot_label(d.id), "owner": d.owner, "progress": roundf(d.progress * 50.0) / 50.0})


func _signature() -> int:
	return hash([_clock, _wave, _own_hp, _own_max, _en_hp, _en_max, _depots, _score, _target, _own_alive, _en_alive, visible])


func _draw_static(c: CanvasItem) -> void:
	if _lay.is_empty() or not visible:
		return
	box(c, "panel", _lay["panel"])
	if _hq_mode():
		box(c, "panel", _lay["left_panel"])
		box(c, "panel", _lay["right_panel"])
	box(c, "dial", _lay["dial"])
	if bool(skin.decor("dial_scale")):   # a real dial face: a scale of ticks along the top of the window and a needle
		var d: Rect2 = _lay["dial"]
		var ink := skin.color("dial_text")
		var x0 := d.position.x + 8.0
		var x1 := d.end.x - 8.0
		var n := 24
		for i in n + 1:
			var x := lerpf(x0, x1, float(i) / float(n))
			c.draw_line(Vector2(x, d.position.y + 2.0), Vector2(x, d.position.y + (7.0 if i % 4 == 0 else 5.0)), faded(ink, 0.55), 1.0)
		c.draw_line(Vector2(lerpf(x0, x1, 0.66), d.position.y + 2.0), Vector2(lerpf(x0, x1, 0.66), d.position.y + 9.0), Color(0.62, 0.18, 0.12), 1.5)
	if bool(_lay["knobs"]):   # radio knobs: a dark body, a bright rim and a pointer
		for k: String in ["knob_l", "knob_r"]:
			_knob(c, _lay[k], float(_cfg["knob_r_px"]), 0.9 if k == "knob_l" else -0.7)


## A radio knob at [param at]: dark body, a light rim and a pointer at [param angle] (rad from straight up).
func _knob(c: CanvasItem, at: Vector2, r: float, angle: float) -> void:
	c.draw_circle(at + Vector2(1.0, 2.0), r, Color(0, 0, 0, 0.45))
	c.draw_circle(at, r, faded(skin.color("ink"), 0.95))
	c.draw_arc(at, r - 1.0, 0.0, TAU, 28, faded(skin.color("line"), 0.8), 1.5, true)
	c.draw_arc(at, r - 4.0, PI * 1.05, PI * 1.55, 10, faded(skin.color("text"), 0.35), 1.5, true)   # a highlight
	var dir := Vector2(sin(angle), -cos(angle))
	c.draw_line(at + dir * r * 0.25, at + dir * (r - 3.0), skin.color("text"), 2.0)


func _team_color(team: int) -> Color:
	if team < 0 or team > 1:
		return skin.color("depot_neutral")   # a neutral depot
	return skin.color("depot_own" if team == _own_team else "depot_enemy")


func _draw() -> void:
	if _lay.is_empty() or _match == null or not visible:
		return
	var dial: Rect2 = _lay["dial"]
	var dc := skin.color("dial_text")
	var match_mode := _hq_mode()
	var big := _clock
	var sub := _wave if match_mode else ""
	if has_score():
		big = "%d : %d" % [_score.x, _score.y]
		sub = str(_cfg["skirmish_sub"]) % [_target, _clock] if _skirmish else _clock
	_draw_dial_texts(dial, big, sub.to_upper(), dc)
	if match_mode and _has_hqs:
		var labels: Dictionary = _cfg["own_labels"]
		_draw_hq(_lay["left"], str(labels[skin.side]), _own_hp, _own_max, _own_fr, _own_alive, true)
		_draw_hq(_lay["right"], str(_cfg["enemy_label"]), _en_hp, _en_max, _en_fr, _en_alive, false)
	if match_mode:
		_draw_depots()


## The clock and the line under it inside the dial window: the digits' and the capitals' CAP heights are centred as one block between the
## window's inner edges (`dial_inset_px` from the keyline / rule, the tick scale of the radio dial counts as more inset on top), the gap
## between the two rows and both baselines on whole pixels, each line centred on the window's middle pixel column. The German dial's text
## no longer touches its rule (critic round 1, finding 1).
func _draw_dial_texts(dial: Rect2, big: String, sub: String, dc: Color) -> void:
	var s := px_scale
	var inset := float(_cfg["dial_inset_px"])
	var scale_h := float(_cfg["dial_scale_px"]) if bool(skin.decor("dial_scale")) else 0.0   # the tick scale takes the top of the window
	var inner := Rect2(dial.position + Vector2(inset, maxf(inset, scale_h)), dial.size - Vector2(inset * 2.0, maxf(inset, scale_h) + inset))
	var cs := int(_cfg["clock_size"])
	var ss := int(_cfg["sub_size"])
	var cap1 := roundf(skin.cap_ratio("numbers") * float(cs) * s)
	var cap2 := roundf(skin.cap_ratio("label") * float(ss) * s)
	var gap := roundf(float(_cfg["dial_row_gap_px"]) * s) if sub != "" else 0.0
	var total := cap1 + (gap + cap2 if sub != "" else 0.0)
	var top := roundf(inner.get_center().y * s - total * 0.5)
	var cx := dial.get_center().x
	var fn := skin.font("numbers")
	put(self, "numbers", Vector2(UiPixels.centred_x(cx, fn.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1.0, cs).x, s), (top + cap1) / s), big, cs, dc)
	if sub != "":
		var fl := skin.font("label")
		put(self, "label", Vector2(UiPixels.centred_x(cx, fl.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1.0, ss).x, s), (top + total) / s), sub, ss,
				faded(dc, 0.85))


func _draw_hq(r: Rect2, label: String, hp: int, max_hp: int, frac: float, alive: bool, own: bool) -> void:
	var col := skin.color("hq_own" if own else "hq_enemy") if alive else ViewUtil.color(_cfg["dead_color"])
	var ls := int(_cfg["label_size"])
	var ns := int(_cfg["hp_size"])
	var bar_h := UiPixels.stroke(float(_cfg["bar_h_px"]), px_scale)
	var base_y := UiPixels.snap(r.position.y + r.size.y - bar_h - float(_cfg["hq_text_gap_px"]), px_scale)
	var lc := skin.color("hq_own" if own else "hq_enemy")
	put(self, "label", Vector2(r.position.x, base_y), label, ls, lc, HORIZONTAL_ALIGNMENT_LEFT, r.size.x)
	var num := "%d / %d" % [hp, max_hp]
	var nw := text_w("numbers", num, ns)
	# the number's last digit ends on the bar's end: the font's right side bearing is added back (data `hq_num_nudge_px`)
	put(self, "numbers", Vector2(UiPixels.snap(r.end.x - nw + float(_cfg["hq_num_nudge_px"]), px_scale), base_y), num, ns, skin.color("text"))
	var track := Rect2(r.position.x, r.end.y - bar_h, r.size.x, bar_h)
	draw_rect(track, faded(skin.color("ink"), 0.7))
	var fill := UiPixels.snap_rect(Rect2(track.position, Vector2(track.size.x * frac, bar_h)), px_scale)
	if not own:   # both bars drain away from the clock
		fill.position.x = track.end.x - fill.size.x
	draw_rect(fill, col)


func _draw_depots() -> void:
	var n := _depots.size()
	if n == 0:
		return
	var cfg: Dictionary = _cfg["depot"]
	var spacing := float(cfg["spacing_px"])
	var cx := frame.position.x + frame.size.x * 0.5
	var x0 := cx - spacing * float(n - 1) * 0.5
	var y: float = _lay["depot_y"]
	var ls := int(cfg["label_size"])
	for i in n:
		var d := _depots[i]
		var want := Rect2(x0 + spacing * float(i) - float(cfg["size_px"]) * 0.5 - 2.0, y - 2.0, float(cfg["size_px"]) + 4.0, float(cfg["size_px"]) + 4.0)
		var plate := key_plate(self, want)   # an odd square plate: the colour field and its letter are centred on its middle pixel
		var owner := int(d["owner"])
		var field := plate.grow(-UiPixels.stroke(float(cfg["field_inset_px"]), px_scale))
		if str(skin.decor("badge")) == "round":   # a disc on the round plate (a square would poke out of it)
			draw_circle(field.get_center(), field.size.x * 0.5, _team_color(owner), true, -1.0, true)
		else:
			draw_rect(field, _team_color(owner))
		if float(d["progress"]) > 0.0:   # the capturer's arc around the marker, clockwise from the top
			draw_arc(plate.get_center(), plate.size.x * 0.5 + 2.0, -PI * 0.5, -PI * 0.5 + TAU * float(d["progress"]), 32,
					_team_color(1 - owner), UiPixels.stroke(float(cfg["arc_px"]), px_scale), true)
		put_centred(self, "numbers", plate, str(d["label"]), ls, Color.WHITE, 2)
