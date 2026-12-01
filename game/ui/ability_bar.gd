class_name AbilityBar
extends Control
## The ability part of the HUD (a full-rect, click-through child of [Hud]): the Q icon left and the E icon right of the HP
## bar (circle with the ability glyph, key, short name, a ring for the cooldown left or the running time left, seconds in the
## middle, "Lv 3" while locked, OFF when the match has abilities off), the status icon row above the bar with timers, the ambush
## label, the crew level / XP line on the bar's top edge, and a short flash text when a use was refused ([AbilityInfo.refusal_text]).
## Everything it shows is read from the sim state through [AbilityInfo]; sizes, colours, texts: `hud.json` `ability_ui`.

var _cfg: Dictionary = {}
var _ui: Dictionary = {}
var _match: Match = null
var _own_id: int = 0
var _font: Font = ThemeDB.fallback_font
var _key_labels: Dictionary = {"Q": "Q", "E": "E"}
var _flash: Dictionary = {}   # slot -> {text, ttl}
var _acc: float = 0.0


## [param hud_cfg] = `hud.json`; [param key_labels] = slot -> the key shown on the icon (`controls.json` `abilities.keys`).
func setup(hud_cfg: Dictionary, key_labels: Dictionary) -> void:
	_cfg = hud_cfg
	_ui = hud_cfg["ability_ui"]
	_key_labels = key_labels
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func bind(match: Match, own_id: int) -> void:
	_match = match
	_own_id = own_id
	_flash.clear()
	visible = true


func unbind() -> void:
	_match = null
	visible = false


## Refusal flashes of this step's events (the own tank's `ability_refused`).
func on_step(events: Array[SimEvent]) -> void:
	if _match == null:
		return
	for e in events:
		if e.type != &"ability_refused" or int(e.data["tank"]) != _own_id:
			continue
		var text := AbilityInfo.refusal_text(_match.state, _match.state.tanks[_own_id], str(e.data["slot"]), str(e.data["reason"]),
				e.tick, _ui["texts"])
		if text != "":
			_flash[str(e.data["slot"])] = {"text": text, "ttl": float(_ui["flash_s"])}


## The text of the active flash of [param slot] ("" = none); for tests.
func flash_text(slot: String) -> String:
	return str((_flash[slot] as Dictionary)["text"]) if _flash.has(slot) else ""


func _process(delta: float) -> void:
	for slot: String in _flash.keys():
		_flash[slot]["ttl"] = float(_flash[slot]["ttl"]) - delta
		if float(_flash[slot]["ttl"]) <= 0.0:
			_flash.erase(slot)
	_acc += delta
	if _match != null and _acc >= 0.1:   # 10 Hz, not every frame (replaced by [TankCluster] in step 2b)
		_acc = 0.0
		queue_redraw()


func _draw() -> void:
	if _match == null:
		return
	var own := _match.state.tanks[_own_id]
	if not own.alive:
		return
	var hp: Dictionary = _cfg["hp_bar"]
	var bar_w := float(hp["width_px"])
	var bar_h := float(hp["height_px"])
	var bar_x := (size.x - bar_w) * 0.5
	var bar_top := size.y - float(hp["bottom_px"]) - bar_h
	var d := float(_ui["icon_px"])
	var gap := float(_ui["gap_px"])
	var cy := bar_top + bar_h - d * 0.5
	_draw_slot(AbilityInfo.slot_info(_match.state, own, "Q"), Vector2(bar_x - gap - d * 0.5, cy))
	_draw_slot(AbilityInfo.slot_info(_match.state, own, "E"), Vector2(bar_x + bar_w + gap + d * 0.5, cy))
	var crew_top := _draw_crew(own, bar_x, bar_w, bar_top)
	var row_top := _draw_status_row(own, crew_top)
	_draw_ambush(own, row_top)


# --- the two slots -----------------------------------------------------------------------------------------------

func _col(key: String, alpha_mult: float = 1.0) -> Color:
	var c := ViewUtil.color(_ui[key])
	c.a *= alpha_mult
	return c


func _draw_slot(info: Dictionary, c: Vector2) -> void:
	var r := float(_ui["icon_px"]) * 0.5
	var ring := float(_ui["ring_px"])
	var st: String = info["state"]
	var id: String = info["id"]
	var icon: Dictionary = (_ui["icons"] as Dictionary).get(id, {})
	var dimmed := st == AbilityInfo.S_LOCKED or st == AbilityInfo.S_DISABLED or st == AbilityInfo.S_UNAVAILABLE \
			or st == AbilityInfo.S_NONE or st == AbilityInfo.S_BLOCKED
	var segs := int(_ui["ring_segments"])
	var glyph := ViewUtil.color(icon.get("color", [1, 1, 1]))
	if dimmed:
		glyph.a *= float(_ui["dim_alpha"])
	draw_circle(c, r, _col("bg"))
	if id != "":
		AbilityIcons.draw(self, str(icon.get("shape", "block")), c, r * 0.55, glyph, float(_ui["glyph_line_px"]))
	var ring_r := r - ring * 0.5
	var flash_t := 0.0
	if _flash.has(info["slot"]):
		flash_t = clampf(float((_flash[info["slot"]] as Dictionary)["ttl"]) / float(_ui["flash_s"]), 0.0, 1.0)
	var center_text := ""
	var center_size := int(_ui["time_font_size"])
	var center_col := _col("text_color")
	match st:
		AbilityInfo.S_READY:
			draw_arc(c, ring_r, 0.0, TAU, segs, _col("ready_ring_color"), ring, true)
		AbilityInfo.S_COOLDOWN:
			var frac: float = info["cooldown_frac"]
			_pie(c, r - ring, frac, _col("cooldown_shade"))
			draw_arc(c, ring_r, 0.0, TAU, segs, _col("cooldown_bg_ring_color"), ring, true)
			draw_arc(c, ring_r, -PI * 0.5, -PI * 0.5 + TAU * frac, segs, _col("cooldown_ring_color"), ring, true)
			center_text = AbilityInfo.seconds_text(float(info["cooldown_left_s"]))
		AbilityInfo.S_ACTIVE:
			draw_arc(c, ring_r, 0.0, TAU, segs, _col("cooldown_bg_ring_color"), ring, true)
			draw_arc(c, ring_r, -PI * 0.5, -PI * 0.5 + TAU * float(info["active_frac"]), segs, _col("active_ring_color"), ring, true)
			center_text = AbilityInfo.seconds_text(float(info["active_left_s"]))
		AbilityInfo.S_LOCKED:
			draw_circle(c, r - ring, _col("locked_shade"))
			draw_arc(c, ring_r, 0.0, TAU, segs, _col("locked_ring_color"), ring, true)
			center_text = str(_ui["locked_format"]) % int(info["unlock_level"])
			center_size = int(_ui["lock_font_size"])
			center_col = _col("locked_text_color")
		AbilityInfo.S_BLOCKED:   # unlocked and off cooldown, but the sim refuses it now (stand still, a shot is prepared, no ammo)
			draw_circle(c, r - ring, _col("blocked_shade"))
			draw_arc(c, ring_r, 0.0, TAU, segs, _col("blocked_ring_color"), ring, true)
			center_text = str((_ui["blocked_texts"] as Dictionary).get(info["reason"], ""))
			center_size = int(_ui["blocked_font_size"])
			center_col = _col("blocked_text_color")
		AbilityInfo.S_DISABLED:
			draw_circle(c, r - ring, _col("disabled_shade"))
			draw_arc(c, ring_r, 0.0, TAU, segs, _col("locked_ring_color"), ring, true)
			center_text = str(_ui["disabled_text"])
			center_size = int(_ui["lock_font_size"])
			center_col = _col("locked_text_color")
		AbilityInfo.S_UNAVAILABLE:
			draw_circle(c, r - ring, _col("disabled_shade"))
			draw_arc(c, ring_r, 0.0, TAU, segs, _col("locked_ring_color"), ring, true)
			center_text = str(_ui["unavailable_text"])
			center_size = int(_ui["lock_font_size"])
			center_col = _col("locked_text_color")
		_:
			draw_arc(c, ring_r, 0.0, TAU, segs, _col("locked_ring_color"), ring, true)
			center_text = str(_ui["empty_text"])
			center_size = int(_ui["lock_font_size"])
			center_col = _col("locked_text_color")
	if flash_t > 0.0:   # a refused use: the ring blinks in the flash colour
		var fc := _col("flash_color")
		fc.a *= flash_t
		draw_arc(c, ring_r + ring * 0.5, 0.0, TAU, segs, fc, ring + float(_ui["flash_ring_extra_px"]), true)
	if center_text != "":
		HudText.centered(self, _font, _cfg, c.x, c.y + float(center_size) * 0.35, center_text, center_size, center_col)
	# key bubble (bottom left) and the short name above the icon (the bottom-left indicator line runs under it)
	var kc := c + Vector2(-r * 0.78, r * 0.78)
	var kfs := int(_ui["key_font_size"])
	draw_circle(kc, float(kfs) * float(_ui["key_badge_radius_frac"]), _col("key_badge_color"))
	HudText.centered(self, _font, _cfg, kc.x, kc.y + float(kfs) * 0.35, str(_key_labels.get(info["slot"], info["slot"])), kfs, _col("key_color"))
	var name_text := str(info["name"]) if id != "" else ""
	var nfs := int(_ui["name_font_size"])
	var name_y := c.y - r - float(_ui["name_gap_px"])
	if name_text != "":
		HudText.centered(self, _font, _cfg, c.x, name_y, name_text, nfs,
				_col("text_color", float(_ui["dim_alpha"]) + 0.3) if dimmed else _col("text_color"))
	# the refusal text floats above the name
	if _flash.has(info["slot"]):
		var f: Dictionary = _flash[info["slot"]]
		var t := 1.0 - clampf(float(f["ttl"]) / float(_ui["flash_s"]), 0.0, 1.0)
		var col := _col("flash_color")
		col.a *= clampf(float(f["ttl"]) / float(_ui["flash_s"]) * 2.0, 0.0, 1.0)
		var fy := name_y - float(nfs) - float(_ui["flash_gap_px"]) - float(_ui["flash_rise_px"]) * t
		var ffs := int(_ui["flash_font_size"])
		var fw := _font.get_string_size(str(f["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, ffs).x
		var pad := float(_ui["flash_plate_pad_px"])
		var plate_a := clampf(float(f["ttl"]) / float(_ui["flash_s"]) * 2.0, 0.0, 1.0)
		draw_rect(Rect2(c.x - fw * 0.5 - pad, fy - float(ffs) * 0.85 - pad * 0.5, fw + pad * 2.0, float(ffs) + pad), _col("flash_plate_color", plate_a))
		HudText.draw(self, _font, _cfg, Vector2(c.x - fw * 0.5, fy), str(f["text"]), ffs, col, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
				int(_ui["flash_outline_px"]), _col("flash_outline_color", plate_a))


## A filled pie slice of [param frac] of the circle, clockwise from the top.
func _pie(c: Vector2, radius: float, frac: float, col: Color) -> void:
	if frac <= 0.0:
		return
	var pts := PackedVector2Array([c])
	var n := maxi(int(ceil(float(_ui["pie_segments"]) * frac)), 2)
	for i in n + 1:
		var a := -PI * 0.5 + TAU * frac * float(i) / float(n)
		pts.append(c + Vector2.from_angle(a) * radius)
	draw_colored_polygon(pts, col)


# --- statuses, ambush, crew ----------------------------------------------------------------------------------------

## Draws the status icons centred above the HP bar; returns the y of the top of the row (or of the bar when it is empty).
func _draw_status_row(own: TankState, bar_top: float) -> float:
	var row: Dictionary = _ui["status_row"]
	var icons := AbilityInfo.status_icons(_match.state, own)
	if icons.is_empty():
		return bar_top
	var d := float(row["icon_px"])
	var gap := float(row["gap_px"])
	var total := d * float(icons.size()) + gap * float(icons.size() - 1)
	var x := (size.x - total) * 0.5 + d * 0.5
	var fs := int(row["font_size"])
	var cy := bar_top - float(row["above_px"]) - d * 0.5 - float(fs)
	var ring := float(row["ring_px"])
	var ssegs := int(_ui["status_ring_segments"])
	for ic in icons:
		var id := str(ic["id"])
		var def: Dictionary = (_ui["icons"] as Dictionary).get(id, {})
		var c := Vector2(x, cy)
		var r := d * 0.5
		draw_circle(c, r, ViewUtil.color(row["bg"]))
		AbilityIcons.draw(self, str(def.get("shape", "block")), c, r * 0.55, ViewUtil.color(def.get("color", [1, 1, 1])), float(_ui["status_glyph_line_px"]))
		draw_arc(c, r - ring * 0.5, 0.0, TAU, ssegs, _col("cooldown_bg_ring_color"), ring, true)
		draw_arc(c, r - ring * 0.5, -PI * 0.5, -PI * 0.5 + TAU * float(ic["frac"]), ssegs, ViewUtil.color(row["ring_color"]), ring, true)
		if float(ic["left_s"]) >= 0.0:
			HudText.centered(self, _font, _cfg, c.x, c.y + r + float(fs) + 1.0, AbilityInfo.seconds_text(float(ic["left_s"])), fs,
					_col("text_color"))
		if int(ic["charges"]) > 0:
			HudText.centered(self, _font, _cfg, c.x + r * 0.8, c.y - r * 0.5, "x%d" % int(ic["charges"]),
					int(row["charges_font_size"]), _col("text_color"))
		x += d + gap
	return cy - d * 0.5


func _draw_ambush(own: TankState, row_top: float) -> void:
	var info := AbilityInfo.ambush_info(_match.state, own)
	if not info["on"]:
		return
	var a: Dictionary = _ui["ambush_label"]
	var arming: bool = info["phase"] == "arming"
	var text := str(a["arming_format" if arming else "active_format"]) % AbilityInfo.seconds_text(float(info["left_s"]))
	var col := ViewUtil.color(a["arming_color" if arming else "armed_color"])
	HudText.centered(self, _font, _cfg, size.x * 0.5, row_top - float(a["above_px"]), text, int(a["font_size"]), col)


## The crew line above the HP bar: "Crew Lv 3" left, the XP numbers right and a thin XP bar on the bar's top edge (only when the match
## earns XP; otherwise just the set level). Returns the y of the top of this block (the status row sits above it).
func _draw_crew(own: TankState, bar_x: float, bar_w: float, bar_top: float) -> float:
	var c: Dictionary = _ui["crew"]
	var info := AbilityInfo.crew_info(_match.state, own)
	var fs := int(c["font_size"])
	var gap := float(c["gap_px"])
	var y := bar_top - gap
	var col := ViewUtil.color(c["color"])
	if info["xp_on"]:
		var h := float(c["xp_bar_height_px"])
		y -= h
		draw_rect(Rect2(bar_x, y, bar_w, h), ViewUtil.color(c["xp_bg"]))
		draw_rect(Rect2(bar_x, y, bar_w * (1.0 if info["maxed"] else float(info["frac"])), h), ViewUtil.color(c["xp_fill"]))
		y -= gap
	HudText.draw(self, _font, _cfg, Vector2(bar_x, y), str(c["level_format"]) % int(info["level"]), fs, col)
	if info["xp_on"]:
		var xp_text := str(c["max_text"]) if info["maxed"] else str(c["xp_format"]) % [roundi(float(info["xp"])), roundi(float(info["needed"]))]
		HudText.draw(self, _font, _cfg, Vector2(bar_x, y), xp_text, fs, col, HORIZONTAL_ALIGNMENT_RIGHT, bar_w)
	return y - float(fs)
