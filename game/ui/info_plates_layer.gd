class_name InfoPlatesLayer
extends Control
## Draws the HP bars and the Alt plates ([InfoPlates]) over the tanks: allies always, enemies only while [SightView] has them (fair view,
## ADR 0016), never the own tank. A child of [Hud] that fills it and ignores the mouse (ADR 0048).
## - **Bars** ([member bars_on], always on by default): one fixed-size HP bar over every shown tank, the fill in the skin's ally / enemy
##   colour, a dark track and the dividers of [method InfoPlates.bar_points] (one cached point list per max HP, drawn with a transform, so a
##   frame allocates nothing). The bar's content is the tank's HP, read every frame (a compare and a rectangle); the dividers only change
##   with a tank. A bar never fades: one that would sit on the reticle's box ([member keepout_provider]) moves above it.
## - **Plates** ([member alt], the Alt key held): the bar plus HP number, armour F / S / R, PEN, DMG, name and speed of every shown tank, in
##   place of the bar. The plate content is rebuilt `update_hz` times a second and cached (with the measured text widths, so a plate only
##   re-measures when something on it changed); every frame only the tank positions are projected, the layout is solved
##   ([method InfoPlates.layout]: crowded plates collapse to bar + HP number, then stack; none covers the own tank, the threat cue ring or the
##   reticle box) and the cached strings drawn.
## Style and numbers: `hud.json` `hp_bar` and `info_plates`; the look is the HUD skin's (ADR 0044): the `number_field` plate with a 2 px team
## line on top and the name in the team tint, the label font for the name and F / S / R, the numbers font for the numbers, an enemy's armour
## number coloured by what your gun does to it (struck through when it cannot).

## The HP bars over the tanks are drawn (the "HP bars" setting; the HUD sets it). The Alt plates do not depend on it.
var bars_on: bool = true
## The Alt plates replace the bars (the HUD sets it from `show_stats`).
var alt: bool = false:
	set(value):
		if value and not alt:
			_acc = 1.0e9   # rebuild the content at once
		alt = value
## Screen position of the reticle (`Vector2.INF` = none), set by the HUD every frame.
var reticle: Vector2 = Vector2.INF
## Intended target of the aim line (a tank id, -1 = none), set by the HUD.
var aim_target: int = -1
## `Callable() -> Rect2`: the own tank's screen box (empty when dead / off screen) grown by what a plate must not cover (the threat cue ring),
## set by the HUD.
var own_rect_provider: Callable = Callable()
## `Callable() -> Rect2`: the box round the reticle ring and its text (empty without a reticle), set by the HUD.
var keepout_provider: Callable = Callable()

var _hud_cfg: Dictionary = {}
var _cfg: Dictionary = {}
var _bar_cfg: Dictionary = {}
var _db: DataDB = null
var _match: Match = null
var _own_id: int = 0
var _cam: CameraRig = null
var _views: Array[TankView] = []
var _sight: SightView = null
var _plates: Dictionary = {}     # tank id -> {content, key, full_size, compact_size, name_w, speed_w, hp_w, arm, pen_w, dmg_w, label_w}
var _acc: float = 0.0
var _rects: Array[Rect2] = []    # the bars / plates drawn in the last frame (the HUD keeps its floating hit text off them)
var _aimed: int = -1             # the aimed plate's tank id of the last layout (-1 = none)
var _font: Font = ThemeDB.fallback_font   # the numbers font (the skin's `numbers` role: shared, changes in place)
var _lab: Font = null            # the label font (name, F / S / R)
var _skin: HudSkin = null
var _scratch: StyleBoxTexture = null   # the plate panel
var _col: Dictionary = {}        # parsed colours (rebuilt on a skin change)
var _points: Dictionary = {}     # (max HP, bar size, line widths) -> {thin, strong, thin_x} divider points (InfoPlates.bar_points), kept for the run
var _colors: Dictionary = {}     # tank id -> {key, cols}: the per-divider colours of its bar (dark on the filled part, light on the empty part), rebuilt on an HP change
var _s: float = 1.0              # device pixels per canvas unit this frame (1.333 at 1440 p on the 1080 base): everything is snapped to whole device pixels
var _entries: Array[Dictionary] = []   # reused every frame
var _bar_list: Array[Dictionary] = []  # reused every frame: the bars of bars()


## [param hud_cfg] = the whole `hud.json`.
func setup(hud_cfg: Dictionary, db: DataDB) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["info_plates"]
	_bar_cfg = hud_cfg["hp_bar"]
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


## The colours of the active skin (text, dim, team tints) and the data's verdict scale and bar colours.
func _build_colors() -> void:
	var vc: Dictionary = _cfg["verdict_colors"]
	_col = {
		"aimed_border": ViewUtil.color(_cfg["colors"]["aimed_border"]),
		"text": _skin.color("text"), "dim": _skin.color("text_dim"),
		TankStats.VERDICT_PEN: ViewUtil.color(vc["pen"]), TankStats.VERDICT_PARTIAL: ViewUtil.color(vc["partial"]),
		TankStats.VERDICT_NONE: ViewUtil.color(vc["none"]),
		"line_ally": _skin.color("ally"), "line_enemy": _skin.color("enemy"),
		"name_ally": _skin.color("ally"), "name_enemy": _skin.color("enemy"),
		"fill_ally": _skin.color("ally"), "fill_enemy": _skin.color("enemy"),
		"bar_track": ViewUtil.color(_bar_cfg["track_color"]), "bar_border": ViewUtil.color(_bar_cfg["border_color"]),
		"bar_div": ViewUtil.color(_bar_cfg["divider_color"]), "bar_strong": ViewUtil.color(_bar_cfg["strong_divider_color"]),
		"bar_div_empty": ViewUtil.color(_bar_cfg["empty_divider_color"]),
	}


## A theme switch: new colours, and the cached plates are measured again (the fonts changed).
func _on_skin_changed() -> void:
	_build_colors()
	_colors.clear()
	_plates.clear()
	_acc = 1.0e9


func bind(match: Match, own_id: int, cam: CameraRig, views: Array[TankView], sight: SightView) -> void:
	_match = match
	_own_id = own_id
	_cam = cam
	_views = views
	_sight = sight
	_plates.clear()
	_colors.clear()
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
	if alt:
		_acc += delta
		if _acc >= 1.0 / float(_cfg["update_hz"]):
			_acc = 0.0
			refresh()
	queue_redraw()


## True when tank [param t] gets a bar / plate: alive, not the own tank, an ally or an enemy the team sees.
func _shown(t: TankState) -> bool:
	return t.alive and t.id != _own_id and (t.team == _sight.team or _sight.seen.has(t.id))


## Rebuilds the cached content of every tank that gets a plate (allies, the enemies in sight); forgets the others. Only while Alt is held.
func refresh() -> void:
	if _match == null or _sight == null:
		return
	for t in _match.state.tanks:
		if not _shown(t):
			_plates.erase(t.id)
			continue
		var old: Dictionary = _plates.get(t.id, {})
		var c := InfoPlates.content(_match, _own_id, t, _db, _hud_cfg)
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
	var bw := float(_bar_cfg["width_px"])
	var bh := float(_bar_cfg["height_px"])
	var lg := float(_cfg["label_gap_px"])
	var gg := float(_cfg["group_gap_px"])
	var lab_size := maxi(fs - 1, int(_cfg["min_text_px"]))
	var name_w := _w(str(c["name"]), ns, _lab)
	var speed_w := _w(str(c["speed_text"]), ns)
	var hp_w := _w(str(c["hp_text"]), fs)
	var arm: Array = []
	var arm_row := 0.0
	for a: Dictionary in c["armour"]:
		var lw := _w(str(a["label"]), lab_size, _lab)
		var nw := _w(str(a["text"]), fs)
		arm.append([lw, nw])
		arm_row += lw + lg + nw + gg
	arm_row -= gg
	var pen_lw := _w(str(_cfg["pen_label"]), lab_size, _lab)
	var dmg_lw := _w(str(_cfg["dmg_label"]), lab_size, _lab)
	var pen_nw := _w(str(c["pen"]), fs)
	var dmg_nw := _w(str(c["dmg"]), fs)
	var bnc_lw := 0.0
	var bnc_nw := 0.0
	var pen_row := pen_lw + lg + pen_nw + gg + dmg_lw + lg + dmg_nw
	if str(c["bounce_text"]) != "":   # the ricochet chance (ADR 0050): a third group on the PEN / DMG row, only when there is one
		bnc_lw = _w(str(_cfg["bounce_label"]), lab_size, _lab)
		bnc_nw = _w(str(c["bounce_text"]), fs)
		pen_row += gg + bnc_lw + lg + bnc_nw
	var row1 := name_w + gg + speed_w
	var row2 := bw + 6.0 + hp_w
	var full_w := maxf(float(_cfg["min_width_px"]), maxf(maxf(row1, row2), maxf(arm_row, pen_row)) + pad * 2.0)
	var rg := float(_cfg["row_gap_px"])
	var full_h := top + pad * 2.0 + float(ns + 1) + maxf(bh, float(fs + 1)) + float(fs + 1) * 2.0 + rg * 3.0
	var cp := maxf(pad - 1.0, 2.0)
	var chp_w := _w(str(c["hp_text"]), cs)
	var compact_w := bw + 5.0 + chp_w + cp * 2.0
	var compact_h := top + cp * 2.0 + maxf(bh, float(cs + 1))
	return {"content": c, "key": c["key"], "full_size": Vector2(full_w, full_h), "compact_size": Vector2(compact_w, compact_h),
		"name_w": name_w, "speed_w": speed_w, "hp_w": hp_w, "compact_hp_w": chp_w, "arm": arm,
		"pen_lw": pen_lw, "dmg_lw": dmg_lw, "pen_nw": pen_nw, "dmg_nw": dmg_nw, "bnc_lw": bnc_lw, "bnc_nw": bnc_nw}


## A text size of the plates from `hud.json` `info_plates`, never below `min_text_px` (the figures stay readable at 1080p).
func _px(key: String) -> int:
	return maxi(int(_cfg[key]), int(_cfg["min_text_px"]))


func _w(text: String, size_px: int, font: Font = null) -> float:
	return (font if font != null else _font).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px).x


func _view_size() -> Vector2:
	return size if size.x > 1.0 else get_viewport_rect().size


# --- bars ------------------------------------------------------------------------------------------------------------

## `[{id, rect, enemy}]` of the HP bars to draw this frame: over every shown tank that is on screen, `hp_bar.gap_px` above its top, a bar
## on the reticle box ([member keepout_provider]) moved clear of it ([method InfoPlates.clear_of_keepout]). The list is reused: read it
## before the next call.
func bars() -> Array[Dictionary]:
	_bar_list.clear()
	if _match == null or _cam == null or _sight == null:
		return _bar_list
	var vp := _view_size()
	var bounds := Rect2(Vector2.ZERO, vp)
	var near_screen := Rect2(Vector2(-200.0, -200.0), vp + Vector2(400.0, 400.0))
	var keep: Rect2 = keepout_provider.call() if keepout_provider.is_valid() else Rect2()
	var w := float(_bar_cfg["width_px"])
	var h := float(_bar_cfg["height_px"])
	var gap := float(_bar_cfg["gap_px"])
	var kgap := float(_bar_cfg["reticle_gap_px"])
	var above := float(_bar_cfg["above_m"])
	for t in _match.state.tanks:
		if not _shown(t):
			continue
		var g := _views[t.id].hull_root.global_position
		var ground := _cam.screen_of(g)
		if ground == Vector2.INF or not near_screen.has_point(ground):
			continue
		var top := _cam.screen_of(g + Vector3(0.0, t.def.hull_height_m + t.def.turret_height_m + above, 0.0))
		if top == Vector2.INF:
			continue
		var rect := Rect2(top.x - w * 0.5, top.y - gap - h, w, h)
		rect = InfoPlates.clear_of_keepout(rect, keep, kgap, bounds)
		_bar_list.append({"id": t.id, "rect": rect, "enemy": t.team != _sight.team})
	return _bar_list


## Device pixels per canvas unit now (the stretch of the 1080 base to the window); 1 when the viewport is not stretched.
func _device_scale() -> float:
	var vp := get_viewport()
	return maxf(absf(vp.get_final_transform().get_scale().x), 0.01) if vp != null else 1.0


## [param p] (canvas units) moved to the nearest whole device pixel.
func _snap(p: Vector2) -> Vector2:
	return (p * _s).round() / _s


## A length of [param v] canvas units as a whole number of device pixels (at least one), back in canvas units.
func _dev(v: float) -> float:
	return maxf(roundf(v * _s), 1.0) / _s


## [param r] with its corner on a whole device pixel and its size rounded up to whole device pixels.
func _snap_rect(r: Rect2) -> Rect2:
	return Rect2(_snap(r.position), (r.size * _s).ceil() / _s)


## [method draw_string] at a baseline position snapped to a whole device pixel (sharp text, the same place at every window size).
func _text_at(font: Font, pos: Vector2, text: String, size_px: int, color: Color) -> void:
	draw_string(font, _snap(pos), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, color)


## One bar with its top-left corner at [param pos] (canvas units, snapped to a whole device pixel) for tank [param t]. It is drawn in device
## pixels (a transform of 1 / scale): an integer width and height at every window size, a border of whole pixels, the fill a whole number of pixels,
## the dividers on the pixel boundaries of [method InfoPlates.bar_points], across the **whole** bar: dark on the filled part, light on the empty
## part, so the HP lost stays countable in steps of 100.
func _draw_bar(pos: Vector2, t: TankState, enemy: bool) -> void:
	var s := _s
	var wd := maxi(roundi(float(_bar_cfg["width_px"]) * s), 1)
	var hd := maxi(roundi(float(_bar_cfg["height_px"]) * s), 1)
	var bd := 0 if float(_bar_cfg["border_px"]) <= 0.0 else maxi(roundi(float(_bar_cfg["border_px"]) * s), 1)
	var thin_px := maxi(roundi(float(_bar_cfg["divider_px"]) * s), 1)
	var strong_px := maxi(roundi(float(_bar_cfg["strong_divider_px"]) * s), thin_px)
	draw_set_transform((pos * s).round() / s, 0.0, Vector2(1.0 / s, 1.0 / s))
	if bd > 0:
		draw_rect(Rect2(-bd, -bd, wd + bd * 2, hd + bd * 2), _col["bar_border"])
	draw_rect(Rect2(0, 0, wd, hd), _col["bar_track"])
	var fw := roundi(float(wd) * InfoPlates.fill_fraction(t.hp, t.max_hp))
	if t.hp > 0:
		fw = maxi(fw, 1)
	if fw > 0:
		draw_rect(Rect2(0, 0, fw, hd), _col["fill_enemy"] if enemy else _col["fill_ally"])
	var pkey := ((t.max_hp * 1024 + wd) * 128 + hd) * 16 + thin_px * 4 + strong_px
	var pts: Dictionary = _points.get(pkey, {})
	if pts.is_empty():
		pts = InfoPlates.bar_points(t.max_hp, wd, hd, thin_px, strong_px, _bar_cfg)
		_points[pkey] = pts
	var thin: PackedVector2Array = pts["thin"]
	if thin.size() > 0:
		var ckey := ((t.hp * 1024 + wd) * 128 + hd) * 16 + thin_px
		var cached: Dictionary = _colors.get(t.id, {})
		if cached.is_empty() or int(cached["key"]) != ckey or int(cached["pkey"]) != pkey:   # rebuilt when the HP (or the size) changed
			var xs: PackedFloat32Array = pts["thin_x"]
			var cols := PackedColorArray()
			for x in xs:
				cols.append(_col["bar_div"] if x < float(fw) else _col["bar_div_empty"])
			cached = {"key": ckey, "pkey": pkey, "cols": cols}
			_colors[t.id] = cached
		draw_multiline_colors(thin, cached["cols"], float(thin_px))
	var strong: PackedVector2Array = pts["strong"]
	if strong.size() > 0:
		draw_multiline(strong, _col["bar_strong"], float(strong_px))
	draw_set_transform(Vector2.ZERO)


# --- plates ----------------------------------------------------------------------------------------------------------

## `[{id, rect, full, flipped, anchor}]` of the plates to draw this frame (Alt held), in priority order (the aimed plate first): the tanks
## projected and laid out by [method InfoPlates.layout].
func placed() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or _plates.is_empty():
		return out
	var vp := _view_size()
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
	var third := _cam.mode == CameraRig.Mode.THIRD_PERSON
	_entries.clear()
	for i in ids.size():
		var p: Dictionary = _plates[ids[i]]
		var t := _match.state.tanks[ids[i]]
		var below_y := screens[i].y + _below_offset(t, third) + gap
		_entries.append({"id": ids[i], "top": tops[i] - Vector2(0.0, gap), "below": Vector2(screens[i].x, below_y),
			"full_size": p["full_size"], "compact_size": p["compact_size"], "want_full": true, "aimed": ids[i] == _aimed,
			"dist": screens[i].distance_to(reticle) if reticle != Vector2.INF else 0.0})
	var own_rect: Rect2 = own_rect_provider.call() if own_rect_provider.is_valid() else Rect2()
	var avoid: Rect2 = keepout_provider.call() if keepout_provider.is_valid() else Rect2()
	var placed_list := InfoPlates.layout(_entries, Rect2(Vector2.ZERO, vp), own_rect, _cfg, avoid)
	for p in placed_list:   # whole device pixels: the plate, its text and its bar are sharp and the same at every window size
		p["rect"] = _snap_rect(p["rect"])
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


## The screen boxes of the bars or plates of the last drawn frame.
func plate_rects() -> Array[Rect2]:
	return _rects


func _draw() -> void:
	_rects.clear()
	if _match == null or _cam == null:
		return
	_s = _device_scale()
	if alt:
		var list := placed()
		for k in range(list.size() - 1, -1, -1):   # back to front: the aimed plate is drawn last, on top
			var p: Dictionary = list[k]
			var rect: Rect2 = p["rect"]
			_rects.append(rect)
			_draw_notch(rect, p.get("anchor", Vector2.INF), bool(p["flipped"]))   # first: the plate covers its root, the text is never crossed
			_draw_plate(_plates[p["id"]], rect, bool(p["full"]), int(p["id"]) == _aimed)
	elif bars_on:
		var border := float(_bar_cfg["border_px"])
		for b in bars():
			var rect: Rect2 = b["rect"]
			_rects.append(rect.grow(border))
			_draw_bar(rect.position, _match.state.tanks[int(b["id"])], bool(b["enemy"]))


## The skin's `number_field` nine-patch under a plate (one scratch copy of the style, margins limited to the plate's size).
func _plate_box(rect: Rect2) -> void:
	var src := _skin.panel("number_field")
	if _scratch == null:
		_scratch = src.duplicate() as StyleBoxTexture
	_scratch.texture = src.texture
	_scratch.modulate_color = src.modulate_color
	_scratch.texture_margin_left = minf(src.texture_margin_left, rect.size.x * 0.5)
	_scratch.texture_margin_right = minf(src.texture_margin_right, rect.size.x * 0.5)
	_scratch.texture_margin_top = minf(src.texture_margin_top, rect.size.y * 0.5)
	_scratch.texture_margin_bottom = minf(src.texture_margin_bottom, rect.size.y * 0.5)
	draw_style_box(_scratch, rect)


## A small pointer on the plate's edge towards its own tank, so a plate between two tanks says which one it belongs to.
func _draw_notch(rect: Rect2, anchor: Vector2, flipped: bool) -> void:
	var n := float(_cfg["notch_px"])
	if n <= 0.0 or anchor == Vector2.INF:
		return
	var x := clampf(anchor.x, rect.position.x + n + 4.0, rect.end.x - n - 4.0)
	var col := _skin.color("ink")
	col.a = minf(col.a * 0.97, 0.97)
	var edge_y := rect.position.y if flipped else rect.end.y
	var dir := -1.0 if flipped else 1.0
	var tri := PackedVector2Array([Vector2(x - n, edge_y - dir * 3.0), Vector2(x + n, edge_y - dir * 3.0), Vector2(x, edge_y + dir * n)])
	draw_colored_polygon(tri, col)
	var edge := PackedVector2Array([Vector2(x - n + n * 3.0 / (n + 3.0), edge_y), Vector2(x, edge_y + dir * n), Vector2(x + n - n * 3.0 / (n + 3.0), edge_y)])
	draw_polyline(edge, Color(_skin.color("line"), 0.8), 1.0, true)


func _draw_plate(plate: Dictionary, rect: Rect2, full: bool, aimed: bool) -> void:
	var c: Dictionary = plate["content"]
	var enemy: bool = c["enemy"]
	var t := _match.state.tanks[int(c["id"])]
	var team_line: Color = _col["line_enemy"] if enemy else _col["line_ally"]
	var one := 1.0 / _s   # one device pixel
	var top := _dev(float(_cfg["top_line_px"]))
	var pad := float(_cfg["pad_px"])
	var bw := float(_bar_cfg["width_px"])
	var bh := float(_bar_cfg["height_px"])
	_plate_box(rect)
	if aimed:
		draw_rect(rect, _col["aimed_border"], false, _dev(float(_cfg["aimed_border_px"])))
	draw_rect(Rect2(rect.position + Vector2(one, one), Vector2(rect.size.x - 2.0 * one, top)), team_line)
	if not full:
		var cp := maxf(pad - 1.0, 2.0)
		var cs := _px("compact_num_size")
		var y := rect.position.y + top + cp
		var row_h := maxf(bh, float(cs + 1))
		_draw_bar(Vector2(rect.position.x + cp, y + (row_h - bh) * 0.5), t, enemy)
		_text_at(_font, Vector2(rect.position.x + cp + bw + 5.0, y + row_h * 0.5 + float(cs) * 0.36), str(c["hp_text"]), cs, _col["text"])
		return
	var ns := _px("name_size")
	var fs := _px("num_size")
	var rg := float(_cfg["row_gap_px"])
	var lg := float(_cfg["label_gap_px"])
	var gg := float(_cfg["group_gap_px"])
	var lab_size := maxi(fs - 1, int(_cfg["min_text_px"]))
	var x0 := rect.position.x + pad
	var x1 := rect.end.x - pad
	var y := rect.position.y + top + pad
	# row 1: the name (team tint) and the top speed
	var name_col: Color = _col["name_enemy"] if enemy else _col["name_ally"]
	_text_at(_lab, Vector2(x0, y + float(ns) * 0.85), str(c["name"]), ns, name_col)
	_text_at(_font, Vector2(x1 - float(plate["speed_w"]), y + float(ns) * 0.85), str(c["speed_text"]), ns, _col["dim"])
	y += float(ns + 1) + rg
	# row 2: the HP bar and the number
	var row_h := maxf(bh, float(fs + 1))
	_draw_bar(Vector2(x0, y + (row_h - bh) * 0.5), t, enemy)
	_text_at(_font, Vector2(x0 + bw + 6.0, y + row_h * 0.5 + float(fs) * 0.36), str(c["hp_text"]), fs, _col["text"])
	y += row_h + rg
	# row 3: F / S / R, an enemy's number coloured by the verdict of your gun, struck through when it cannot penetrate
	var x := x0
	var arm: Array = plate["arm"]
	var base := y + float(fs) * 0.85
	for i in 3:
		var a: Dictionary = (c["armour"] as Array)[i]
		var lw: float = arm[i][0]
		var nw: float = arm[i][1]
		_text_at(_lab, Vector2(x, base), str(a["label"]), lab_size, _col["dim"])
		x += lw + lg
		var verdict := str(a["verdict"])
		var ncol: Color = _col["text"] if verdict == "" else _col[verdict]
		_text_at(_font, Vector2(x, base), str(a["text"]), fs, ncol)
		if verdict == TankStats.VERDICT_NONE:
			var sy := base - float(fs) * 0.32
			var a0 := _snap(Vector2(x - 1.0, sy))
			draw_line(a0, Vector2(a0.x + nw + 2.0, a0.y), ncol, _dev(float(_cfg["strike_px"])))
		x += nw + gg
	y += float(fs + 1) + rg
	# row 4: the gun's pen and damage
	base = y + float(fs) * 0.85
	x = x0
	_text_at(_lab, Vector2(x, base), str(_cfg["pen_label"]), lab_size, _col["dim"])
	x += float(plate["pen_lw"]) + lg
	_text_at(_font, Vector2(x, base), str(c["pen"]), fs, _col["text"])
	x += float(plate["pen_nw"]) + gg
	_text_at(_lab, Vector2(x, base), str(_cfg["dmg_label"]), lab_size, _col["dim"])
	x += float(plate["dmg_lw"]) + lg
	_text_at(_font, Vector2(x, base), str(c["dmg"]), fs, _col["text"])
	if str(c["bounce_text"]) != "":
		x += float(plate["dmg_nw"]) + gg
		_text_at(_lab, Vector2(x, base), str(_cfg["bounce_label"]), lab_size, _col["dim"])
		x += float(plate["bnc_lw"]) + lg
		_text_at(_font, Vector2(x, base), str(c["bounce_text"]), fs, _col["text"])
