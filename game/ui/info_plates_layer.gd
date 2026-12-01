class_name InfoPlatesLayer
extends Control
## Draws the always-on info plates ([InfoPlates]) over the tanks: allies always, enemies only while [SightView] has them (fair view,
## ADR 0016), never the own tank. A child of [Hud] that fills it and ignores the mouse; the HUD shows it unless the setting is `off`
## or the ALT cards are up (they say the same and more). The plate content is rebuilt `update_hz` times a second and cached (with the
## measured sizes, so a plate only re-measures when something on it changed); every frame only the tank positions are projected, the
## layout is solved and the cached strings drawn. Style and numbers: `hud.json` `info_plates`; the look is the HUD skin's (ADR 0044): the
## `number_field` plate (a dark inset; a black block with a white keyline in the German skin) with a 2 px team line on top and the name in the team tint, the label font for the name and F / S / R, the numbers font
## for the numbers, neutral HP segments, an enemy's armour number coloured by what your gun does to it (struck through when it cannot).

## "full" / "compact" (the setting; the HUD does not show this layer for "off").
var mode: String = "full"
## Screen position of the reticle / of the mouse (`Vector2.INF` = none), set by the HUD every frame.
var reticle: Vector2 = Vector2.INF
var cursor: Vector2 = Vector2.INF
## Intended target of the aim line (a tank id, -1 = none), set by the HUD.
var aim_target: int = -1
## `Callable() -> Rect2`: the own tank's screen box (empty when dead / off screen), set by the HUD.
var own_rect_provider: Callable = Callable()

var _hud_cfg: Dictionary = {}
var _cfg: Dictionary = {}
var _db: DataDB = null
var _match: Match = null
var _own_id: int = 0
var _cam: CameraRig = null
var _views: Array[TankView] = []
var _sight: SightView = null
var _plates: Dictionary = {}     # tank id -> {content, key, full_size, compact_size, name_w, gun_w, hp_w, arm: [[label_w, num_w]]}
var _acc: float = 0.0
var _rects: Array[Rect2] = []    # the plates drawn in the last frame (the HUD keeps its floating hit text off them)
var _aimed: int = -1             # the aimed plate's tank id of the last layout (-1 = none)
var _font: Font = ThemeDB.fallback_font   # the numbers font (the skin's `numbers` role: shared, changes in place)
var _lab: Font = null            # the label font (name, F / S / R)
var _skin: HudSkin = null
var _scratch: StyleBoxTexture = null   # the plate panel drawn at a fading alpha
var _col: Dictionary = {}        # parsed colours (rebuilt on a skin change)
var _entries: Array[Dictionary] = []   # reused every frame


## [param hud_cfg] = the whole `hud.json`.
func setup(hud_cfg: Dictionary, db: DataDB) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["info_plates"]
	_db = db
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_skin = HudSkin.shared()
	_lab = _skin.font("label")
	_font = _skin.font("numbers")
	_build_colors()
	_skin.changed.connect(_on_skin_changed)


func _exit_tree() -> void:
	if _skin != null and _skin.changed.is_connected(_on_skin_changed):
		_skin.changed.disconnect(_on_skin_changed)


func _enter_tree() -> void:
	if _skin != null and not _skin.changed.is_connected(_on_skin_changed):
		_skin.changed.connect(_on_skin_changed)


## The colours of the active skin (text, dim, segments, team tints) and the data's verdict scale.
func _build_colors() -> void:
	var vc: Dictionary = (_hud_cfg["stat_cards"] as Dictionary)["verdict_colors"]
	_col = {
		"aimed_border": ViewUtil.color(_cfg["colors"]["aimed_border"]),
		"text": _skin.color("text"), "dim": _skin.color("text_dim"), "seg_on": _skin.color("text"),
		"seg_off": Color(_skin.color("text_faint"), 0.45),
		StatCards.VERDICT_PEN: ViewUtil.color(vc["pen"]), StatCards.VERDICT_PARTIAL: ViewUtil.color(vc["partial"]),
		StatCards.VERDICT_NONE: ViewUtil.color(vc["none"]),
		"line_ally": _skin.color("ally"), "line_enemy": _skin.color("enemy"),
		"name_ally": _skin.color("ally"), "name_enemy": _skin.color("enemy"),
	}


## A theme switch: new colours, and the cached plates are measured again (the fonts changed).
func _on_skin_changed() -> void:
	_build_colors()
	_plates.clear()
	_acc = 1.0e9


func bind(match: Match, own_id: int, cam: CameraRig, views: Array[TankView], sight: SightView) -> void:
	_match = match
	_own_id = own_id
	_cam = cam
	_views = views
	_sight = sight
	_plates.clear()
	_acc = 1.0e9   # build the content on the first frame


func unbind() -> void:
	_match = null
	_views = []
	_sight = null
	_plates.clear()
	visible = false


func _process(delta: float) -> void:
	if not visible or _match == null:
		return
	_acc += delta
	if _acc >= 1.0 / float(_cfg["update_hz"]):
		_acc = 0.0
		refresh()
	queue_redraw()


## Rebuilds the cached content of every tank that gets a plate (allies, the enemies in sight); forgets the others.
func refresh() -> void:
	if _match == null or _sight == null:
		return
	for t in _match.state.tanks:
		var shown := t.alive and t.id != _own_id and (t.team == _sight.team or _sight.seen.has(t.id))
		if not shown:
			_plates.erase(t.id)
			continue
		var old: Dictionary = _plates.get(t.id, {})
		var c := InfoPlates.content(_match, _own_id, t, _db, _hud_cfg, float(old["content"]["band_m"]) if not old.is_empty() else -1.0)
		if not old.is_empty() and str(old["key"]) == str(c["key"]):
			old["content"] = c
			continue
		_plates[t.id] = _measure(c)


## The cached plate of [param c]: its content with the text widths and the two plate sizes (full, compact).
func _measure(c: Dictionary) -> Dictionary:
	var ns := _px("name_size")
	var fs := _px("num_size")
	var cs := _px("compact_num_size")
	var pad := float(_cfg["pad_px"])
	var top := float(_cfg["top_line_px"])
	var sw := float(_cfg["seg_w_px"]) + float(_cfg["seg_gap_px"])
	var name_w := _w(str(c["name"]), ns, _lab)
	var gun_w := _w(str(c["gun_text"]), ns)
	var hp_w := _w(str(c["hp_text"]), fs)
	var arm: Array = []
	var arm_row := 0.0
	var gap := 7.0
	for a: Dictionary in c["armour"]:
		var lw := _w(str(a["label"]), maxi(fs - 1, _px("num_size") - 1), _lab)
		var nw := _w(str(a["text"]), fs)
		arm.append([lw, nw])
		arm_row += lw + 3.0 + nw + gap
	arm_row -= gap
	var seg_row := float(c["seg_total"]) * sw - float(_cfg["seg_gap_px"])
	var row1 := name_w + 8.0 + float(_cfg["shell_px"]) * 0.5 + 3.0 + gun_w
	var row2 := seg_row + 8.0 + hp_w
	var full_w := maxf(float(_cfg["min_width_px"]), maxf(row1, maxf(row2, arm_row)) + pad * 2.0)
	var rg := float(_cfg["row_gap_px"])
	var full_h := top + pad * 2.0 + float(ns + 1) + float(fs + 1) * 2.0 + rg * 2.0
	var csw := float(_cfg["compact_seg_w_px"]) + float(_cfg["seg_gap_px"])
	var compact_seg_row := float(c["seg_total"]) * csw - float(_cfg["seg_gap_px"])
	var cp := maxf(pad - 1.0, 2.0)
	var compact_w := compact_seg_row + 5.0 + _w(str(c["hp_text"]), cs) + cp * 2.0
	var compact_h := top + cp * 2.0 + float(cs + 1)
	return {"content": c, "key": c["key"], "full_size": Vector2(full_w, full_h), "compact_size": Vector2(compact_w, compact_h),
		"name_w": name_w, "gun_w": gun_w, "hp_w": hp_w, "compact_hp_w": _w(str(c["hp_text"]), cs), "arm": arm}


## A text size of the plates from `hud.json` `info_plates`, never below `min_text_px` (the figures stay readable at 1080p).
func _px(key: String) -> int:
	return maxi(int(_cfg[key]), int(_cfg["min_text_px"]))


func _w(text: String, size_px: int, font: Font = null) -> float:
	return (font if font != null else _font).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px).x


## `[{id, rect, full, flipped}]` of the plates to draw this frame, in priority order (the aimed plate first): the tanks projected,
## sized for the zoom, and laid out by [method InfoPlates.layout].
func placed() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or _plates.is_empty():
		return out
	var vp := size if size.x > 1.0 else get_viewport_rect().size
	var own := _match.state.tanks[_own_id]
	var third := _cam.mode == CameraRig.Mode.THIRD_PERSON
	var above := float(_cfg["above_m"])
	var gap := float(_cfg["gap_px"])
	var ids: Array[int] = []
	var screens: Array[Vector2] = []
	var enemy_ids: Array[int] = []       # the aimed plate is always an enemy's (an ally is not something to shoot at)
	var enemy_screens: Array[Vector2] = []
	var tops: Array[Vector2] = []
	var near_screen := Rect2(Vector2(-200.0, -200.0), vp + Vector2(400.0, 400.0))
	for id: int in _plates:
		var t := _match.state.tanks[id]
		var g := _views[id].hull_root.global_position
		var ground := _cam.screen_of(g)
		if ground == Vector2.INF or not near_screen.has_point(ground):
			continue
		var top := _cam.screen_of(g + Vector3(0.0, t.def.hull_height_m + t.def.turret_height_m + above, 0.0))
		if top == Vector2.INF:
			continue
		ids.append(id)
		screens.append(ground)
		tops.append(top)
		if bool((_plates[id]["content"] as Dictionary)["enemy"]):
			enemy_ids.append(id)
			enemy_screens.append(ground)
	_aimed = InfoPlates.aimed_id(aim_target, enemy_ids, enemy_screens, reticle, float(_cfg["aimed_radius_px"]))
	_entries.clear()
	for i in ids.size():
		var p: Dictionary = _plates[ids[i]]
		var t := _match.state.tanks[ids[i]]
		var compact := InfoPlates.wants_compact(mode, _cam.zoom, third, own.pos.distance_to(t.pos), _cfg)
		var below_y := screens[i].y + _below_offset(t, third) + gap
		_entries.append({"id": ids[i], "top": tops[i] - Vector2(0.0, gap), "below": Vector2(screens[i].x, below_y),
			"full_size": p["full_size"], "compact_size": p["compact_size"], "want_full": not compact, "aimed": ids[i] == _aimed,
			"dist": screens[i].distance_to(reticle) if reticle != Vector2.INF else 0.0})
	var own_rect: Rect2 = own_rect_provider.call() if own_rect_provider.is_valid() else Rect2()
	var placed_list := InfoPlates.layout(_entries, Rect2(Vector2.ZERO, vp), own_rect, _cfg)
	for p in placed_list:   # where its own tank is: the notch points there (presentation only)
		for e in _entries:
			if e["id"] == p["id"]:
				p["anchor"] = (e["below"] as Vector2) if bool(p["flipped"]) else (e["top"] as Vector2) + Vector2(0.0, gap)
				break
	return placed_list


## Pixels from a tank's ground point (screen) to the bottom of its hull on screen (a plate flipped below the tank sits under that).
func _below_offset(t: TankState, third: bool) -> float:
	var g := _views[t.id].hull_root.global_position
	var a := _cam.screen_of(g)
	var b := _cam.screen_of(g + Vector3(0.0, 0.0, t.def.bound_radius_m))   # one hull radius south = down the follow camera's screen
	if third or a == Vector2.INF or b == Vector2.INF:
		return 0.0
	return maxf(b.y - a.y, 0.0)


## The screen boxes of the plates of the last drawn frame.
func plate_rects() -> Array[Rect2]:
	return _rects


func _draw() -> void:
	var list := placed()
	_rects.clear()
	for k in range(list.size() - 1, -1, -1):   # back to front: the aimed plate is drawn last, on top
		var p: Dictionary = list[k]
		var rect: Rect2 = p["rect"]
		_rects.append(rect)
		var alpha := 1.0
		var pad := float(_cfg["cursor_fade_pad_px"])
		if (reticle != Vector2.INF and rect.grow(pad).has_point(reticle)) or (cursor != Vector2.INF and rect.grow(pad).has_point(cursor)):
			alpha = float(_cfg["cursor_fade_alpha"])
		_draw_notch(rect, p.get("anchor", Vector2.INF), bool(p["flipped"]), alpha)   # first: the plate covers its root, the text is never crossed
		_draw_plate(_plates[p["id"]], rect, bool(p["full"]), int(p["id"]) == _aimed, alpha)


## The skin's `number_field` nine-patch under a plate, at [param alpha] (one scratch copy of the style, tinted per call).
func _plate_box(rect: Rect2, alpha: float) -> void:
	var src := _skin.panel("number_field")
	if _scratch == null:
		_scratch = src.duplicate() as StyleBoxTexture
	_scratch.texture = src.texture
	_scratch.modulate_color = Color(src.modulate_color.r, src.modulate_color.g, src.modulate_color.b, src.modulate_color.a * alpha)
	_scratch.texture_margin_left = minf(src.texture_margin_left, rect.size.x * 0.5)
	_scratch.texture_margin_right = minf(src.texture_margin_right, rect.size.x * 0.5)
	_scratch.texture_margin_top = minf(src.texture_margin_top, rect.size.y * 0.5)
	_scratch.texture_margin_bottom = minf(src.texture_margin_bottom, rect.size.y * 0.5)
	draw_style_box(_scratch, rect)


## A small pointer on the plate's edge towards its own tank, so a plate between two tanks says which one it belongs to.
func _draw_notch(rect: Rect2, anchor: Vector2, flipped: bool, alpha: float) -> void:
	var n := float(_cfg["notch_px"])
	if n <= 0.0 or anchor == Vector2.INF:
		return
	var x := clampf(anchor.x, rect.position.x + n + 4.0, rect.end.x - n - 4.0)
	var col := _fade(_skin.color("ink"), alpha)
	col.a = minf(col.a * 0.97, 0.97 * alpha)
	var edge_y := rect.position.y if flipped else rect.end.y
	var dir := -1.0 if flipped else 1.0
	var tri := PackedVector2Array([Vector2(x - n, edge_y - dir * 3.0), Vector2(x + n, edge_y - dir * 3.0), Vector2(x, edge_y + dir * n)])
	draw_colored_polygon(tri, col)
	var edge := PackedVector2Array([Vector2(x - n + n * 3.0 / (n + 3.0), edge_y), Vector2(x, edge_y + dir * n), Vector2(x + n - n * 3.0 / (n + 3.0), edge_y)])
	draw_polyline(edge, _fade(_skin.color("line"), alpha * 0.8), 1.0, true)


func _fade(c: Color, alpha: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * alpha)


func _draw_plate(plate: Dictionary, rect: Rect2, full: bool, aimed: bool, alpha: float) -> void:
	var c: Dictionary = plate["content"]
	var enemy: bool = c["enemy"]
	var team_line: Color = _col["line_enemy"] if enemy else _col["line_ally"]
	var top := float(_cfg["top_line_px"])
	var pad := float(_cfg["pad_px"])
	_plate_box(rect, alpha)
	if aimed:
		draw_rect(rect, _fade(_col["aimed_border"], alpha), false, float(_cfg["aimed_border_px"]))
	draw_rect(Rect2(rect.position + Vector2(1.0, 1.0), Vector2(rect.size.x - 2.0, top)), _fade(team_line, alpha))
	var total: int = c["seg_total"]
	var filled: int = c["seg_filled"]
	if not full:
		var cp := maxf(pad - 1.0, 2.0)
		var cs := _px("compact_num_size")
		var sw := float(_cfg["compact_seg_w_px"])
		var sh := float(_cfg["compact_seg_h_px"])
		var gap := float(_cfg["seg_gap_px"])
		var y := rect.position.y + top + cp
		var x := rect.position.x + cp
		_segments(x, y + (float(cs + 1) - sh) * 0.5, total, filled, sw, sh, gap, alpha)
		var hx := x + float(total) * (sw + gap) - gap + 5.0
		draw_string(_font, Vector2(hx, y + float(cs) * 0.85), str(c["hp_text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, cs, _fade(_col["text"], alpha))
		return
	var ns := _px("name_size")
	var fs := _px("num_size")
	var rg := float(_cfg["row_gap_px"])
	var x0 := rect.position.x + pad
	var x1 := rect.end.x - pad
	var y := rect.position.y + top + pad
	# row 1: the name (team tint) and the gun's pen / damage with a small shell
	var name_col: Color = _col["name_enemy"] if enemy else _col["name_ally"]
	draw_string(_lab, Vector2(x0, y + float(ns) * 0.85), str(c["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, ns, _fade(name_col, alpha))
	var gx := x1 - float(plate["gun_w"])
	draw_string(_font, Vector2(gx, y + float(ns) * 0.85), str(c["gun_text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, ns, _fade(_col["dim"], alpha))
	_shell(gx - 3.0 - float(_cfg["shell_px"]) * 0.5, y + 1.0, _fade(_col["dim"], alpha))
	y += float(ns + 1) + rg
	# row 2: HP segments and the number
	var sw2 := float(_cfg["seg_w_px"])
	var sh2 := float(_cfg["seg_h_px"])
	_segments(x0, y + (float(fs + 1) - sh2) * 0.5, total, filled, sw2, sh2, float(_cfg["seg_gap_px"]), alpha)
	draw_string(_font, Vector2(x1 - float(plate["hp_w"]), y + float(fs) * 0.85), str(c["hp_text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, _fade(_col["text"], alpha))
	y += float(fs + 1) + rg
	# row 3: F / S / R, an enemy's number coloured by the verdict of your gun, struck through when it cannot penetrate
	var x := x0
	var arm: Array = plate["arm"]
	var base := y + float(fs) * 0.85
	for i in 3:
		var a: Dictionary = (c["armour"] as Array)[i]
		var lw: float = arm[i][0]
		var nw: float = arm[i][1]
		draw_string(_lab, Vector2(x, base), str(a["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, maxi(fs - 1, int(_cfg["min_text_px"])), _fade(_col["dim"], alpha))
		x += lw + 3.0
		var verdict := str(a["verdict"])
		var ncol: Color = _col["text"] if verdict == "" else _col[verdict]
		draw_string(_font, Vector2(x, base), str(a["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, _fade(ncol, alpha))
		if verdict == StatCards.VERDICT_NONE:
			var sy := base - float(fs) * 0.32
			draw_line(Vector2(x - 1.0, sy), Vector2(x + nw + 1.0, sy), _fade(ncol, alpha), float(_cfg["strike_px"]))
		x += nw + 7.0


## [param total] HP segments from ([param x], [param y]): the first [param filled] light, the rest dark.
func _segments(x: float, y: float, total: int, filled: int, w: float, h: float, gap: float, alpha: float) -> void:
	var on := _fade(_col["seg_on"], alpha)
	var off := _fade(_col["seg_off"], alpha)
	for i in total:
		draw_rect(Rect2(x + float(i) * (w + gap), y, w, h), on if i < filled else off)


## A small shell glyph (round nose up) at ([param x], [param y]), [member shell_px] tall.
func _shell(x: float, y: float, col: Color) -> void:
	var h := float(_cfg["shell_px"])
	var w := h * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(x, y + h), Vector2(x, y + h * 0.4), Vector2(x + w * 0.5, y), Vector2(x + w, y + h * 0.4),
		Vector2(x + w, y + h)]), col)
