class_name AltPanel
extends HudPart
## The panel shown while Alt (`show_stats`) is held: the crew skills overview, the hit log (last hits dealt and taken, [HitLog] as its model; only with the
## debug switch [member hit_log_on], off by default) and
## the overview (skill, rank / max), beside the event feed at the bottom right (ADR 0044: both left the always-on HUD). The summed bonus of the stat items the
## tank carries ("+20 % HP", [ShopModel.bonus_lines]) is a separate **compact block at the left screen edge**, above the item rail (ADR 0058, [method bonus_rect]; `alt.bonus`): it
## never stands mid-screen or over the minimap, and draws nothing without stat items. The duel / [Hud]
## calls [method set_shown] with its "stats wanted" condition and feeds hits with [method add_hit]; lines keep collecting while the panel is
## hidden so Alt shows the recent ones. Layout: `hud_layout.json` `alt`. Redraws only while shown and only when a line or a rank changed.

var _cfg: Dictionary = {}
var _log: HitLog = HitLog.new()
var _match: Match = null
var _own_id: int = 0
var _shown: bool = false
var _skills: Array[String] = []
var _bonus: Array[String] = []   # the summed stat-item bonus of the own tank (empty: no block)
var _bonus_rect: Rect2 = Rect2()   # where the compact block stands (empty without bonus lines or while hidden), canvas px
var _slots: int = 0              # the own tank's item slots (the rail the block stands above)
var _item_cfg: Dictionary = {}   # hud.json shop.items (effect texts)
var _bottom_y: float = -1.0
var _right_limit: float = INF
var _hits: Array[Dictionary] = []   # cached lines() of the log
## The hit log section is drawn only while this is on (the "Hit log (debug)" setting, default off); the log keeps collecting either way.
var hit_log_on: bool = false


## [param hud_cfg] = `hud.json` (`hit_log` rules: max lines, duration, fade).
func setup(hud_cfg: Dictionary, layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	setup_part(layout, p_skin)
	_cfg = layout_data["alt"]
	_log.setup(hud_cfg)
	_item_cfg = (hud_cfg.get("shop", {}) as Dictionary).get("items", {})   # an old view snapshot has none: no item section
	add_child(_log)
	visible = false


func bind(p_match: Match, own_id: int) -> void:
	_match = p_match
	_own_id = own_id
	_log.clear()


func unbind() -> void:
	_match = null
	_log.clear()
	_shown = false
	visible = false


## Shows / hides the panel (Alt held).
func set_shown(on: bool) -> void:
	if on == _shown:
		return
	_shown = on
	visible = on and _match != null
	if visible:
		_poll()
		invalidate()
	else:
		_bonus_rect = Rect2()


func is_shown() -> bool:
	return _shown


## A hit line for the log (the [Hud]'s `shell_hit` text and result colour).
func add_hit(text: String, color: Color) -> void:
	_log.add(text, color)


## The model of the hit log (tests).
func hit_log() -> HitLog:
	return _log


## The y (canvas px) the panel's bottom sits at (the feed's bottom); the duel can pass the event feed's [method EventFeed.bottom_y].
func set_bottom_y(y: float) -> void:
	_bottom_y = y
	invalidate()


## The x the panel's right edge may not pass (the left of the event feed's widest line, [method EventFeed.left_x]); the panel sits
## `alt.gap_px` left of it. `INF` = the default place (a feed of `alt.feed_w_px`).
func set_right_limit(x: float) -> void:
	if not is_equal_approx(x, _right_limit):
		_right_limit = x
		invalidate()


## "Fast Loader  2/3" per skill the crew of [param t] has a rank in, in the crew data's order. Pure.
static func crew_lines(state: MatchState, t: TankState) -> Array[String]:
	var out: Array[String] = []
	var cr := state.crew_rules
	if cr == null:
		return out
	for id: String in cr.skills:
		var rank := int(t.crew.ranks.get(id, 0))
		if rank > 0:
			out.append("%s  %d/%d" % [str((cr.skills[id] as Dictionary).get("name", id)), rank, cr.max_rank(id)])
	return out


func _poll() -> void:
	if _match == null:
		return
	_hits = _log.lines()
	var own := _match.state.tanks[_own_id]
	_skills = crew_lines(_match.state, own)
	_bonus = ShopModel.bonus_lines(Shop.inventory(_match.state, own), _item_cfg) if own.econ != null and not _item_cfg.is_empty() else ([] as Array[String])
	_slots = own.econ.slot_item.size() if own.econ != null else 0
	_update_bonus_rect()


## The compact item-bonus block's rectangle in canvas px (the Alt key is held and the tank carries stat items); empty otherwise. The [Hud] keeps edge arrows off it.
func bonus_rect() -> Rect2:
	return _bonus_rect


## The block's lines: [param lines] cut to `alt.bonus.max_lines` (the last visible line becomes "+N more" when there are more). Pure.
static func bonus_visible_lines(lines: Array[String], cfg: Dictionary) -> Array[String]:
	var max_lines := int(cfg["max_lines"])
	if lines.size() <= max_lines:
		return lines.duplicate()
	var out: Array[String] = []
	out.assign(lines.slice(0, max_lines - 1))
	out.append(str(cfg["more_text"]) % (lines.size() - max_lines + 1))
	return out


## The block for [param count] lines above the item rail: `alt.bonus` ([param cfg]) over the tank cluster's layout [param lay] ([method TankCluster.compute_layout], needs a rail).
## The block's left edge is the rail's, its bottom `gap_px` above the rail's top, so it grows upward along the left screen edge; empty without lines or a rail. Pure.
static func bonus_layout(cfg: Dictionary, lay: Dictionary, count: int) -> Rect2:
	var rail: Rect2 = lay["rail"]
	if count <= 0 or not rail.has_area():
		return Rect2()
	var h := float(cfg["pad_px"]) * 2.0 + float(cfg["title_px"]) + float(cfg["line_px"]) * float(mini(count, int(cfg["max_lines"])))
	return Rect2(rail.position.x, rail.position.y - float(cfg["gap_px"]) - h, float(cfg["w_px"]), h)


func _update_bonus_rect() -> void:
	var lines := bonus_visible_lines(_bonus, _cfg["bonus"])
	if not _shown or _match == null or lines.is_empty():
		_bonus_rect = Rect2()
		return
	var lay := TankCluster.compute_layout(layout_data["cluster"], frame, float(layout_data["frame"]["margin_px"]), _slots, false, true)
	_bonus_rect = UiPixels.snap_rect(bonus_layout(_cfg["bonus"], lay, lines.size()), px_scale)


func _relayout() -> void:
	if not _cfg.is_empty():
		_update_bonus_rect()


func _signature() -> int:
	return hash([_log.signature() if hit_log_on else 0, _skills, _bonus, _shown, hit_log_on])


func _draw() -> void:
	if not _shown or _match == null:
		return
	var pad := float(_cfg["pad_px"])
	var line_h := float(_cfg["line_px"])
	var ts := int(_cfg["title_size"])
	var fs := int(_cfg["size"])
	var skills := mini(_skills.size(), int(_cfg["max_skill_lines"]))
	var rows_hits := maxi(_hits.size(), 1) if hit_log_on else 0
	var rows_skills := maxi(skills, 1)
	var h := pad * 2.0 + (float(ts) + 8.0) * (2.0 if hit_log_on else 1.0) + line_h * float(rows_hits + rows_skills) + 8.0
	var w := float(_cfg["width_px"])
	var feed_w := float(_cfg["feed_w_px"])
	var right := frame.end.x - float(layout_data["frame"]["margin_px"]) - feed_w - float(_cfg["gap_px"])
	if _right_limit != INF:
		right = _right_limit - float(_cfg["gap_px"])
	var bottom := _bottom_y if _bottom_y >= 0.0 else frame.end.y - float(layout_data["cluster"]["baseline_px"]) - float(layout_data["feed"]["default_minimap_h_px"]) - float(layout_data["feed"]["gap_px"])
	var r := Rect2(right - w, bottom - h, w, h)
	box(self, "panel_dark", r)
	var x := r.position.x + pad
	var y := r.position.y + pad + float(ts)
	if hit_log_on:
		put(self, "label", Vector2(x, y), str(_cfg["title_hits"]), ts, skin.color("text_dim"))
		y += 8.0
		if _hits.is_empty():
			y += line_h
			put(self, "body", Vector2(x, y - 6.0), str(_cfg["none_text"]), fs, skin.color("text_faint"))
		for hit in _hits:
			y += line_h
			put(self, "body", Vector2(x, y - 6.0), str(hit["text"]), fs, faded(hit["color"] as Color, float(hit["alpha"])),
					HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0)
		y += float(ts) + 8.0
	put(self, "label", Vector2(x, y), str(_cfg["title_crew"]), ts, skin.color("text_dim"))
	y += 8.0
	if _skills.is_empty():
		put(self, "body", Vector2(x, y + line_h - 6.0), str(_cfg["none_text"]), fs, skin.color("text_faint"))
	for i in skills:
		y += line_h
		put(self, "body", Vector2(x, y - 6.0), _skills[i], fs, skin.color("text"), HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0)
	_draw_bonus()


## The compact item-bonus block at the left edge: a short title and one line per stat in the condensed numbers font; nothing without stat items.
func _draw_bonus() -> void:
	if not _bonus_rect.has_area():
		return
	var b: Dictionary = _cfg["bonus"]
	box(self, "panel_dark", _bonus_rect)
	var pad := float(b["pad_px"])
	var room := _bonus_rect.size.x - pad * 2.0
	var x := _bonus_rect.position.x + pad
	var title_h := float(b["title_px"])
	put(self, "label", Vector2(x, baseline_for("label", _bonus_rect.position.y + pad + title_h * 0.5, int(b["title_size"]))), str(b["title"]), int(b["title_size"]),
			skin.color("text_dim"), HORIZONTAL_ALIGNMENT_LEFT, room)
	var y := _bonus_rect.position.y + pad + title_h
	for line in bonus_visible_lines(_bonus, b):
		put(self, "numbers", Vector2(x, baseline_for("numbers", y + float(b["line_px"]) * 0.5, int(b["size"]))), line, int(b["size"]), skin.color("text"),
				HORIZONTAL_ALIGNMENT_LEFT, room)
		y += float(b["line_px"])
