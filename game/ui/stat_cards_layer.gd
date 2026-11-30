class_name StatCardsLayer
extends Control
## Draws the ALT stats cards ([StatCards]) above every drawn tank while it is visible: the HUD shows it while `show_stats` (Alt) is
## held. A child of [Hud]; it fills the HUD and ignores the mouse. Card data and the "who gets a card" rule are [StatCards]'s;
## here only the layout (above each tank's bar line, pushed apart where they would overlap) and the drawing. Style: `hud.json`
## `stat_cards`.

var _hud_cfg: Dictionary = {}
var _cfg: Dictionary = {}
var _db: DataDB = null
var _match: Match = null
var _own_id: int = 0
var _cam: CameraRig = null
var _views: Array[TankView] = []
var _sight: SightView = null
var _ctrl: PlayerController = null
var _enemy_ids: Array[int] = []
var _font: Font = ThemeDB.fallback_font


## [param hud_cfg] = the whole `hud.json` (`stat_cards`, `enemy_bar.above_m`).
func setup(hud_cfg: Dictionary, db: DataDB) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["stat_cards"]
	_db = db
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func bind(match: Match, own_id: int, cam: CameraRig, views: Array[TankView], sight: SightView, ctrl: PlayerController) -> void:
	_match = match
	_own_id = own_id
	_cam = cam
	_views = views
	_sight = sight
	_ctrl = ctrl


func unbind() -> void:
	_match = null
	_views = []
	_sight = null
	_ctrl = null
	visible = false


## Which enemies are on screen (the HUD's `enemy_bar_ids()`); only these get a card besides the own tank and the allies.
func set_enemy_ids(ids: Array[int]) -> void:
	_enemy_ids = ids


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


## `[{card, rect}]` of the cards to draw this frame: [method StatCards.cards] placed above their tanks and pushed apart.
func placed() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _match == null or _cam == null or _sight == null:
		return out
	var above := float((_hud_cfg["enemy_bar"] as Dictionary)["above_m"])
	var aim := _ctrl.aim_point if _ctrl != null else Vector2.INF
	var cards: Array[Dictionary] = []
	var anchors: Array[Vector2] = []
	var sizes: Array[Vector2] = []
	for card in StatCards.cards(_match, _own_id, _db, _sight, aim):
		var id: int = card["id"]
		if bool(card["enemy"]) and not _enemy_ids.has(id):
			continue
		var t := _match.state.tanks[id]
		var base := _views[id].hull_root.global_position + Vector3(0.0, t.def.hull_height_m + t.def.turret_height_m + above, 0.0)
		var s := _cam.screen_of(base)
		if s == Vector2.INF:
			continue
		cards.append(card)
		anchors.append(s - Vector2(0.0, float(_cfg["offset_px"])))
		sizes.append(card_size(card))
	var vp := size if size.x > 1.0 else get_viewport_rect().size
	var rects := StatCards.separate(anchors, sizes, float(_cfg["gap_px"]), Rect2(Vector2.ZERO, vp))
	for i in cards.size():
		out.append({"card": cards[i], "rect": rects[i]})
	return out


## The lines of a card `[[{text, color}, ...], ...]` (each line a row of coloured segments, drawn left to right).
func rows(card: Dictionary) -> Array:
	var vc: Dictionary = _cfg["verdict_colors"]
	var text_col := ViewUtil.color(_cfg["text_color"])
	var dim_col := ViewUtil.color(_cfg["dim_color"])
	var out: Array = []
	var team_key := "own_title_color" if bool(card["own"]) else ("enemy_title_color" if bool(card["enemy"]) else "ally_title_color")
	out.append([{"text": str(card["title"]), "color": ViewUtil.color(_cfg[team_key]), "size": int(_cfg["title_size"])},
		{"text": "   HP %d / %d" % [int(card["hp"]), int(card["max_hp"])], "color": text_col, "size": int(_cfg["font_size"])}])
	if str(card["loadout_line"]) != "":
		out.append([{"text": str(card["loadout_line"]), "color": dim_col, "size": int(_cfg["small_size"])}])
	var arm: Array = [{"text": str(_cfg["armour_label"]) + " ", "color": dim_col, "size": int(_cfg["font_size"])}]
	var labels: Dictionary = _cfg["face_labels"]
	for a: Dictionary in card["armour"]:
		var col := text_col if str(a["verdict"]) == "" else ViewUtil.color(vc[str(a["verdict"])])
		arm.append({"text": "%s %d  " % [str(labels[a["face"]]), int(a["mm"])], "color": col, "size": int(_cfg["font_size"])})
	out.append(arm)
	var gun_text := ""
	if float(card["pen_mm"]) >= 0.0:
		gun_text = str(_cfg["gun_template"]).replace("{pen}", str(roundi(float(card["pen_mm"])))) \
			.replace("{gun}", str(card["gun_name"])).replace("{dist}", str(roundi(float(card["distance_m"])))).replace("{damage}", str(int(card["damage"])))
	else:
		gun_text = str(_cfg["gun_template_no_range"]).replace("{gun}", str(card["gun_name"])).replace("{damage}", str(int(card["damage"])))
	out.append([{"text": gun_text, "color": text_col, "size": int(_cfg["font_size"])}])
	var mag: Dictionary = card.get("magazine", {})
	if not mag.is_empty():   # a magazine gun: rounds x damage per round, the gap between rounds, the clip's reload
		out.append([{"text": str(_cfg["magazine_template"]).replace("{rounds}", str(int(mag["rounds"]))) \
			.replace("{damage}", str(int(card["damage"]))).replace("{interval}", SandboxSettings.num(float(mag["interval_s"]))) \
			.replace("{reload}", SandboxSettings.num(float(mag["reload_s"]))), "color": dim_col, "size": int(_cfg["small_size"])}])
	if float(card.get("casemate_arc_deg", -1.0)) >= 0.0:
		out.append([{"text": str(_cfg["casemate_template"]).replace("{arc}", SandboxSettings.num(float(card["casemate_arc_deg"]))),
			"color": dim_col, "size": int(_cfg["small_size"])}])
	return out


## Pixel size of [param card] (widest row + padding, row heights).
func card_size(card: Dictionary) -> Vector2:
	var pad := float(_cfg["pad_px"])
	var w := float(_cfg["min_width_px"])
	var h := pad * 2.0
	for row: Array in rows(card):
		var rw := 0.0
		var rh := 0.0
		for seg: Dictionary in row:
			rw += _font.get_string_size(str(seg["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(seg["size"])).x
			rh = maxf(rh, float(seg["size"]) * float(_cfg["line_height"]))
		w = maxf(w, rw + pad * 2.0)
		h += rh
	return Vector2(w, h)


func _draw() -> void:
	var border := ViewUtil.color(_cfg["border_color"])
	var bg := ViewUtil.color(_cfg["bg_color"])
	var pad := float(_cfg["pad_px"])
	for p in placed():
		var r: Rect2 = p["rect"]
		var card: Dictionary = p["card"]
		draw_rect(r, bg)
		draw_rect(r, border, false, float(_cfg["border_px"]))
		var y := r.position.y + pad
		for row: Array in rows(card):
			var rh := 0.0
			for seg: Dictionary in row:
				rh = maxf(rh, float(seg["size"]) * float(_cfg["line_height"]))
			var x := r.position.x + pad
			for seg: Dictionary in row:
				var fs := int(seg["size"])
				draw_string(_font, Vector2(x, y + rh * 0.78), str(seg["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, seg["color"])
				x += _font.get_string_size(str(seg["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
			y += rh
