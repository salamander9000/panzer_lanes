class_name TankCluster
extends HudPart
## The tank cluster at the bottom centre of the HUD frame (ADR 0044, round-1 layout 2): ONE panel on one baseline with
## `HP bar (big number inside) + shell kind | Q E | items 1-6`, the crew level + XP as a 2 px line along its top edge, the
## status icon row (and the ambush label) above it and the refusal flash text above its slot. Replaces the old ability bar, the
## item bar and the HP bar the [Hud] drew. Same key-badge rule everywhere: the key in a small plate on the tile's
## top-left corner. Colours: ready / cooldown are neutral (white outline / grey drain), HP green / low red, warnings amber.
##
## The sim is read at `refresh_hz` into caches ([method _poll]); the dynamic layer redraws when what is shown changed, and every
## frame only while a cooldown / effect drain or a flash runs (the drain extrapolates from the last poll). Static: panel, HP
## track, tiles and slots ([method _draw_static]). Geometry: [method compute_layout] (pure). Data: `hud_layout.json` `cluster`,
## texts / icon shapes of `hud.json` `ability_ui`.

## An item slot was clicked (0-based); the duel turns it into `queue_item`.
signal slot_clicked(slot: int)

var _cfg: Dictionary = {}
var _ui: Dictionary = {}
var _keys_q: Dictionary = {"Q": "Q", "E": "E"}
var _item_keys: Array = ["1", "2", "3", "4", "5", "6"]
var _match: Match = null
var _own_id: int = 0
var _lay: Dictionary = {}
var _panel_pos: Vector2 = Vector2.ZERO
var _slots: int = 0
var _fill: Color = Color.WHITE
# caches, refreshed by _poll
var _alive: bool = false
var _hp: int = 0
var _max_hp: int = 1
var _ammo: String = ""
var _crew_text: String = ""
var _pending_text: String = ""   # "+2 [C]": crew picks waiting (ADR 0048), "" = none
## The key shown in the pending-picks marker (`controls.json` `crew_menu_key`; set by the Hud).
var crew_key: String = "C"
var _xp_frac: float = 0.0
var _info: Array[Dictionary] = [{}, {}]
var _totals: Array[float] = [0.0, 0.0]     # cooldown / active length in s of Q and E (left / frac), for the drain
var _center_text: Array[String] = ["", ""]
var _names: Array[String] = ["", ""]
var _name_size: Array[int] = [12, 12]
var _name_role: Array[String] = ["label", "label"]
var _inv: Array[Dictionary] = []
var _inv_total: Array[float] = []
var _status: Array[Dictionary] = []
var _status_text: Array[String] = []
var _ambush_text: String = ""
var _flash: Dictionary = {}                # slot -> {text, ttl}
var _repair_frac: float = 0.0
var _repair_slot: int = -1


## [param hud_cfg] = `hud.json` (`ability_ui`); [param key_labels] = `controls.json` `abilities.keys`; [param item_keys] =
## `controls.json` `item_keys`.
func setup(hud_cfg: Dictionary, key_labels: Dictionary, item_keys: Array, layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	setup_part(layout, p_skin)
	_cfg = layout_data["cluster"]
	_ui = hud_cfg["ability_ui"]
	_keys_q = key_labels
	_item_keys = item_keys
	mouse_filter = Control.MOUSE_FILTER_STOP   # only inside the panel ([method _has_point])
	visible = false


## Binds to a new match; the slot count follows the own tank's inventory (0 without an economy: the ITEMS section is left out).
func bind(p_match: Match, own_id: int) -> void:
	_match = p_match
	_own_id = own_id
	var own := p_match.state.tanks[own_id]
	_slots = own.econ.slot_item.size() if own.econ != null else 0
	_flash.clear()
	visible = true
	_relayout_all()
	_poll()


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


## The panel rectangle in canvas px (where clicks are swallowed); empty while unbound.
func panel_rect() -> Rect2:
	return Rect2(_panel_pos, _lay["size"]) if not _lay.is_empty() else Rect2()


# --- pure layout (tests) ---------------------------------------------------------------------------------------------------

## The cluster's geometry for [param slots] item slots, local to the panel's top-left: `{size, hp, q, e, items: Array[Rect2], crew_line,
## head_y}` from `hud_layout.json` `cluster` ([param cfg]). Q / E sit between the HP bar and the items and never overlap them.
static func compute_layout(cfg: Dictionary, slots: int, emblem: bool = false) -> Dictionary:
	var pad := float(cfg["pad_px"])
	var hdr := float(cfg["header_px"])
	var row := float(cfg["row_px"])
	var hp: Dictionary = cfg["hp"]
	var ab: Dictionary = cfg["ability"]
	var it: Dictionary = cfg["items"]
	var gap := float(cfg["section_gap_px"])
	var y := pad + hdr
	var ex := (float(cfg["emblem_px"]) + float(cfg["emblem_gap_px"])) if emblem else 0.0   # a small plate at the left end of the panel
	var emblem_r := Rect2(pad, y + row - float(cfg["emblem_px"]), float(cfg["emblem_px"]), float(cfg["emblem_px"])) if emblem else Rect2()
	var hp_r := Rect2(pad + ex, y + (row - float(hp["height_px"])) * 0.5, float(hp["width_px"]), float(hp["height_px"]))
	var s := float(ab["slot_px"])
	var q := Rect2(hp_r.end.x + gap, y + row - s, s, s)
	var e := Rect2(q.end.x + float(ab["gap_px"]), q.position.y, s, s)
	var items: Array[Rect2] = []
	var isz := float(it["slot_px"])
	var x0 := e.end.x + gap
	for i in slots:
		items.append(Rect2(x0 + float(i) * (isz + float(it["gap_px"])), y + row - isz, isz, isz))
	var right := (items[items.size() - 1].end.x if slots > 0 else e.end.x) + pad
	return {"size": Vector2(right, y + row + pad), "emblem": emblem_r, "hp": hp_r, "q": q, "e": e, "items": items,
			"crew_line": Rect2(0.0, 0.0, right, float(cfg["crew_line_px"])), "head_y": pad + hdr * 0.7}


## "AP" / "HEAT" / "APCR": the ammo kind the next shell is (a prepared shot's, else the gun's default).
static func ammo_label(own: TankState) -> String:
	return (own.mods.prep_ammo if own.mods.prep_ammo != "" else own.def.gun.default_ammo).to_upper()


## The item slot under [param pos] (panel-local) of [param items], -1 outside.
static func slot_at(pos: Vector2, items: Array[Rect2]) -> int:
	for i in items.size():
		if items[i].has_point(pos):
			return i
	return -1


# --- layout / input ---------------------------------------------------------------------------------------------------------

func _relayout() -> void:
	if _cfg.is_empty():
		return
	_lay = compute_layout(_cfg, _slots, str(skin.decor("emblem")) != "none")
	var sz: Vector2 = _lay["size"]
	_panel_pos = Vector2(frame.position.x + (frame.size.x - sz.x) * 0.5, frame.end.y - float(_cfg["baseline_px"]) - sz.y).round()
	_fill = skin.icon_style()["fill"]


func _has_point(point: Vector2) -> bool:
	return not _lay.is_empty() and panel_rect().has_point(point)


func _gui_input(event: InputEvent) -> void:
	if _match == null or _lay.is_empty():
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var i := slot_at((event as InputEventMouseButton).position - _panel_pos, _lay["items"])
		if i >= 0:
			slot_clicked.emit(i)
		accept_event()


# --- data ------------------------------------------------------------------------------------------------------------------------

func _advance(delta: float) -> void:
	for slot: String in _flash.keys():
		_flash[slot]["ttl"] = float(_flash[slot]["ttl"]) - delta
		if float(_flash[slot]["ttl"]) <= 0.0:
			_flash.erase(slot)


func _animating() -> bool:
	if _match == null or not _alive:
		return false
	if not _flash.is_empty() or _repair_slot >= 0:
		return true
	for i in 2:
		var st: String = _info[i].get("state", "")
		if st == AbilityInfo.S_COOLDOWN or st == AbilityInfo.S_ACTIVE:
			return true
	for k in _inv.size():
		if float(_inv[k]["cooldown_left_s"]) > 0.0:
			return true
	return not _status.is_empty()


func _poll() -> void:
	if _match == null:
		return
	var state := _match.state
	var own := state.tanks[_own_id]
	_alive = own.alive
	_hp = own.hp
	_max_hp = maxi(own.max_hp, 1)
	_ammo = ammo_label(own)
	var crew := AbilityInfo.crew_info(state, own)
	_xp_frac = 1.0 if crew["maxed"] else float(crew["frac"])
	_crew_text = str(_ui["crew"]["level_format"]) % int(crew["level"])
	if crew["xp_on"]:
		_crew_text += "   " + (str(_ui["crew"]["max_text"]) if crew["maxed"] else str(_ui["crew"]["xp_format"]) % [
				roundi(float(crew["xp"])), roundi(float(crew["needed"]))])
	_crew_text = _crew_text.to_upper()
	var waiting := AbilityInfo.pending_picks(own)
	_pending_text = (str(_ui["crew"]["pending_format"]) % [waiting, crew_key]).to_upper() if waiting > 0 else ""
	if not _alive:
		return
	var slots: Array[String] = ["Q", "E"]
	for i in 2:
		var info := AbilityInfo.slot_info(state, own, slots[i])
		_info[i] = info
		var frac := float(info["cooldown_frac"]) if info["state"] == AbilityInfo.S_COOLDOWN else float(info["active_frac"])
		var left := float(info["cooldown_left_s"]) if info["state"] == AbilityInfo.S_COOLDOWN else float(info["active_left_s"])
		_totals[i] = left / frac if frac > 0.001 else 0.0
		_center_text[i] = _slot_center_text(info)
		_fit_name(i, str(info.get("name", "")))
	_unify_names()
	_inv = Shop.inventory(state, own) if own.econ != null else ([] as Array[Dictionary])
	_inv_total.resize(_inv.size())
	_repair_slot = -1
	var hz := float(state.economy.tick_hz) if state.economy != null else 30.0
	for k in _inv.size():
		var entry := _inv[k]
		var total := 0.0
		if str(entry["item"]) != "":
			var it := state.economy.item(str(entry["item"]))
			total = float(it.cooldown_ticks) / hz if it != null else 0.0
			if not bool(entry["passive"]) and own.econ.repair_active() and own.econ.repair_item == str(entry["item"]):
				_repair_slot = k
				var span := float(maxi(own.econ.repair_end_tick - own.econ.repair_start_tick, 1))
				_repair_frac = clampf(float(own.econ.repair_end_tick - state.tick) / span, 0.0, 1.0)
		_inv_total[k] = total
	_status = AbilityInfo.status_icons(state, own)
	_status_text.resize(_status.size())
	for k in _status.size():
		_status_text[k] = AbilityInfo.seconds_text(float(_status[k]["left_s"])) if float(_status[k]["left_s"]) >= 0.0 else ""
	var amb := AbilityInfo.ambush_info(state, own)
	_ambush_text = ""
	if amb["on"]:
		var a: Dictionary = _ui["ambush_label"]
		_ambush_text = (str(a["arming_format" if amb["phase"] == "arming" else "active_format"]) % AbilityInfo.seconds_text(float(amb["left_s"]))).to_upper()


## The ability name over tile [param i], in capitals, in the label font at a size that fits the tile plus the gap; a name still too wide
## (a wide stencil font) goes to the condensed numbers font.
func _fit_name(i: int, name_text: String) -> void:
	_names[i] = name_text.to_upper()
	var ab: Dictionary = _cfg["ability"]
	var room := float(ab["slot_px"]) + float(ab["gap_px"]) - 2.0
	var fs := int(ab["name_size"])
	_name_role[i] = "label"
	while fs > 10 and text_w("label", _names[i], fs) > room:
		fs -= 1
	if text_w("label", _names[i], fs) > room:
		_name_role[i] = "numbers"
		fs = int(ab["name_size"])
		while fs > 9 and text_w("numbers", _names[i], fs) > room:
			fs -= 1
	_name_size[i] = fs


## One size (and one font) for both ability names: the smaller of the two fits, and a wide-stencil name sends both to the condensed font.
func _unify_names() -> void:
	var ab: Dictionary = _cfg["ability"]
	if _name_role[0] != _name_role[1]:
		var room := float(ab["slot_px"]) + float(ab["gap_px"]) - 2.0
		for i in 2:
			_name_role[i] = "numbers"
			var fs := int(ab["name_size"])
			while fs > 9 and text_w("numbers", _names[i], fs) > room:
				fs -= 1
			_name_size[i] = fs
	var sz := mini(_name_size[0], _name_size[1])
	_name_size[0] = sz
	_name_size[1] = sz


## The text in the middle of a Q / E tile for its state (seconds left, "Lv 3", why it is blocked, OFF ...).
func _slot_center_text(info: Dictionary) -> String:
	match str(info["state"]):
		AbilityInfo.S_COOLDOWN:
			return AbilityInfo.seconds_text(float(info["cooldown_left_s"]))
		AbilityInfo.S_ACTIVE:
			return AbilityInfo.seconds_text(float(info["active_left_s"]))
		AbilityInfo.S_LOCKED:
			return str(_ui["locked_format"]) % int(info["unlock_level"])
		AbilityInfo.S_BLOCKED:
			return str((_ui["blocked_texts"] as Dictionary).get(info["reason"], ""))
		AbilityInfo.S_DISABLED:
			return str(_ui["disabled_text"])
		AbilityInfo.S_UNAVAILABLE:
			return str(_ui["unavailable_text"])
		AbilityInfo.S_NONE:
			return str(_ui["empty_text"])
	return ""


func _signature() -> int:
	var parts: Array = [_alive, _hp, _max_hp, _ammo, _crew_text, roundi(_xp_frac * 200.0), _pending_text, _center_text[0], _center_text[1],
			str(_info[0].get("state", "")), str(_info[1].get("state", "")), _ambush_text, _status_text, _flash.keys()]
	for e in _inv:
		parts.append([e["item"], e["count"], ceili(float(e["cooldown_left_s"])), e["active"]])
	for s in _status:
		parts.append([s["id"], s["charges"]])
	return hash(parts)


# --- drawing ---------------------------------------------------------------------------------------------------------------------

func _draw_static(c: CanvasItem) -> void:
	if _lay.is_empty() or _match == null:
		return
	c.draw_set_transform(_panel_pos, 0.0, Vector2.ONE)
	box(c, "panel", Rect2(Vector2.ZERO, _lay["size"]))
	var hp: Rect2 = _lay["hp"]   # the HP track: a flat dark field with a 1 px dark inset, no black outline
	c.draw_rect(hp, faded(skin.color("ink"), 0.62))
	c.draw_rect(hp, faded(skin.color("ink"), 0.9), false, 1.0)
	box(c, "counter", _lay["q"])
	box(c, "counter", _lay["e"])
	for r: Rect2 in _lay["items"]:
		box(c, "slot", r)   # a wooden counter (map table) or a black block (faction)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_emblem(c)


func _draw() -> void:
	if _lay.is_empty() or _match == null:
		return
	draw_set_transform(_panel_pos, 0.0, Vector2.ONE)
	_draw_header()
	if _alive:
		_draw_hp()
		for i in 2:
			_draw_ability(i, _lay["q" if i == 0 else "e"])
		var items: Array[Rect2] = _lay["items"]
		for k in _inv.size():
			_draw_item(k, items[k])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _alive:
		_draw_status_row()


## The faction emblem on a small plate at the left end of the panel (inside it): a plain Balkenkreuz on a black block (German) or a star on a round white plate
## (Allied); nothing in the map-table theme. Our own vector shapes, no art.
func _draw_emblem(c: CanvasItem) -> void:
	var kind := str(skin.decor("emblem"))
	if kind == "none" or _lay.is_empty() or not (_lay["emblem"] as Rect2).has_area():
		return
	var r: Rect2 = (_lay["emblem"] as Rect2)
	r.position += _panel_pos
	var e := r.size.x
	var ctr := r.get_center()
	if kind == "balkenkreuz":
		c.draw_style_box(skin.panel("number_field"), r)
		var arm := e * 0.36   # half length of an arm
		var w := e * 0.17     # arm width
		var white := Color(0.93, 0.93, 0.89, 1.0)
		c.draw_rect(Rect2(ctr.x - arm, ctr.y - w * 0.5, arm * 2.0, w), white)
		c.draw_rect(Rect2(ctr.x - w * 0.5, ctr.y - arm, w, arm * 2.0), white)
		c.draw_rect(Rect2(ctr.x - arm + 2.0, ctr.y - w * 0.5 + 2.0, arm * 2.0 - 4.0, w - 4.0), Color(0.07, 0.07, 0.07))
		c.draw_rect(Rect2(ctr.x - w * 0.5 + 2.0, ctr.y - arm + 2.0, w - 4.0, arm * 2.0 - 4.0), Color(0.07, 0.07, 0.07))
		c.draw_rect(Rect2(ctr.x - w * 0.5 + 2.0, ctr.y - w * 0.5 + 2.0, w - 4.0, w - 4.0), Color(0.07, 0.07, 0.07))
	else:
		c.draw_style_box(skin.panel("key_badge"), r)
		var pts := PackedVector2Array()
		for i in 10:   # a five-point star: outer and inner points alternating, point up
			var a := -PI * 0.5 + PI * float(i) / 5.0
			var rad := e * 0.36 if i % 2 == 0 else e * 0.15
			pts.append(ctr + Vector2.from_angle(a) * rad)
		c.draw_colored_polygon(pts, Color(0.1, 0.1, 0.063))


func _draw_header() -> void:
	var cl: Rect2 = _lay["crew_line"]
	draw_rect(cl, faded(skin.color("text_faint"), 0.5))
	draw_rect(Rect2(cl.position, Vector2(cl.size.x * _xp_frac, cl.size.y)), skin.color("text"))
	var hy: float = _lay["head_y"]
	var ls := int(_cfg["label_size"])
	var hp_r: Rect2 = _lay["hp"]
	put(self, "label", Vector2(hp_r.position.x, hy), _crew_text, ls, skin.color("text_dim"))
	if _pending_text != "":   # crew picks waiting: a marker next to the crew line
		put(self, "label", Vector2(hp_r.position.x + text_w("label", _crew_text, ls) + 12.0, hy), _pending_text, ls, skin.color("warning"))
	put(self, "label", Vector2(hp_r.end.x - 70.0, hy), _ammo, int(_cfg["hp"]["shell_size"]), skin.color("text"), HORIZONTAL_ALIGNMENT_RIGHT, 70.0)
	if _alive:
		for i in 2:
			var r: Rect2 = _lay["q" if i == 0 else "e"]
			put(self, _name_role[i], Vector2(r.position.x - 5.0, hy), _names[i], _name_size[i], skin.color("text_dim"),
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x + 10.0)
		if _slots > 0:
			var items: Array[Rect2] = _lay["items"]
			put(self, "label", Vector2(items[0].position.x, hy), str(_cfg["items_label"]), ls, skin.color("text_dim"))


func _draw_hp() -> void:
	var hp: Dictionary = _cfg["hp"]
	var r: Rect2 = _lay["hp"]
	var inset := float(hp["inset_px"])
	var frac := clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	var col := skin.color("hp_fill_low" if frac <= float(hp["low_frac"]) else "hp_fill")   # muted olive; the pen scale's green is not used for health
	var inner := r.grow(-inset)
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * frac, inner.size.y)), col)
	put(self, "label", Vector2(inner.position.x + 8.0, inner.position.y + inner.size.y * 0.5 + float(hp["tag_size"]) * 0.35),
			str(_cfg["hp_tag"]), int(hp["tag_size"]), skin.color("text"))
	put_halo(self, "numbers", Vector2(inner.position.x, inner.position.y + inner.size.y * 0.5 + float(hp["num_size"]) * 0.36),
			"%d / %d" % [_hp, _max_hp], int(hp["num_size"]), skin.color("text"), HORIZONTAL_ALIGNMENT_CENTER, inner.size.x, 2)


func _badge(r: Rect2, text: String) -> void:
	var b: Dictionary = _cfg["badge"]
	var br := Rect2(r.position + Vector2(float(b["dx_px"]), float(b["dy_px"])), Vector2(float(b["size_px"]), float(b["size_px"])))
	box(self, "key_badge", br)
	put(self, "numbers", Vector2(br.position.x, br.position.y + br.size.y * 0.5 + float(b["text_size"]) * 0.36), text,
			int(b["text_size"]), skin.color("badge_text"), HORIZONTAL_ALIGNMENT_CENTER, br.size.x)


func _draw_ability(i: int, r: Rect2) -> void:
	var ab: Dictionary = _cfg["ability"]
	var info := _info[i]
	var st := str(info.get("state", ""))
	var id := str(info.get("id", ""))
	var dimmed := st == AbilityInfo.S_LOCKED or st == AbilityInfo.S_DISABLED or st == AbilityInfo.S_UNAVAILABLE \
			or st == AbilityInfo.S_NONE or st == AbilityInfo.S_BLOCKED
	var glyph := _fill
	if dimmed:
		glyph = faded(glyph, float(ab["dim_alpha"]))
	var ctr := r.get_center() + Vector2(0.0, 3.0)
	if id != "":
		var shape := str(((_ui["icons"] as Dictionary).get(id, {}) as Dictionary).get("shape", "block"))
		AbilityIcons.draw(self, shape, ctr, r.size.x * float(ab["glyph_frac"]), glyph, float(ab["glyph_line_px"]))
	var shade := skin.color("ink")
	var text_col := skin.color("text")
	var center := _center_text[i]
	var size_px := int(ab["time_size"])
	match st:
		AbilityInfo.S_READY:
			draw_rect(r.grow(-2.0), faded(skin.color("text"), 0.9), false, float(ab["ready_line_px"]))
		AbilityInfo.S_COOLDOWN, AbilityInfo.S_ACTIVE:
			var total := _totals[i]
			var left_key := "cooldown_left_s" if st == AbilityInfo.S_COOLDOWN else "active_left_s"
			var left := maxf(float(info[left_key]) - since_poll, 0.0)
			var f := clampf(left / total, 0.0, 1.0) if total > 0.0 else 0.0
			if st == AbilityInfo.S_COOLDOWN:
				draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * f)).grow(-1.0), faded(shade, float(ab["shade_alpha"])))
			else:
				draw_rect(r.grow(-2.0), skin.color("text"), false, float(ab["active_line_px"]))
				draw_rect(Rect2(r.position.x + 3.0, r.end.y - 6.0, (r.size.x - 6.0) * f, 3.0), skin.color("text"))
			put_halo(self, "numbers", Vector2(r.position.x, ctr.y + float(size_px) * 0.36), center, size_px, text_col,
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 3)
			center = ""
		_:
			draw_rect(r.grow(-1.0), faded(shade, float(ab["shade_alpha"]) * 0.75))
			size_px = int(ab["lock_size"])
			text_col = skin.color("text_dim")
	if center != "":
		put_halo(self, "numbers", Vector2(r.position.x, r.end.y - 8.0), center, size_px, text_col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 3)
	_badge(r, str(_keys_q.get(info.get("slot", "Q" if i == 0 else "E"), "Q" if i == 0 else "E")))


func _draw_item(k: int, r: Rect2) -> void:
	var it: Dictionary = _cfg["items"]
	var e := _inv[k]
	var empty := str(e["item"]) == ""
	if not empty:
		var name_s := int(it["name_size"])
		draw_multiline_string(skin.font("body"), Vector2(r.position.x + 2.0, r.position.y + r.size.y * 0.42), str(e["name"]),
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 4.0, name_s, 2, skin.color("text"))
		var left := maxf(float(e["cooldown_left_s"]) - since_poll, 0.0)
		if bool(e["active"]):
			draw_rect(r.grow(-2.0), skin.color("text"), false, float(it["active_line_px"]))
		elif not bool(e["passive"]) and left <= 0.0:
			draw_rect(r.grow(-2.0), faded(skin.color("text"), 0.85), false, float(it["ready_line_px"]))
		if int(e["count"]) > 1:
			put(self, "numbers", Vector2(r.end.x - 26.0, r.end.y - 5.0), "x%d" % int(e["count"]), int(it["count_size"]), skin.color("text"),
					HORIZONTAL_ALIGNMENT_RIGHT, 22.0)
		if bool(e["passive"]):
			put(self, "label", Vector2(r.position.x + 3.0, r.end.y - 5.0), str(_cfg["on_text"] if bool(e["active"]) else _cfg["passive_text"]),
					int(it["tag_size"]), skin.color("text"), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6.0)
		elif k == _repair_slot:
			draw_arc(r.get_center(), r.size.x * 0.5 - float(it["ring_px"]) * 0.5, -PI * 0.5, -PI * 0.5 + TAU * _repair_frac,
					int(it["ring_segments"]), skin.color("text"), float(it["ring_px"]), true)
		elif left > 0.0:
			var total := _inv_total[k]
			var f := clampf(left / total, 0.0, 1.0) if total > 0.0 else 0.0
			draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * f)).grow(-1.0), faded(skin.color("ink"), float(it["shade_alpha"])))
			put_halo(self, "numbers", Vector2(r.position.x, r.get_center().y + float(it["time_size"]) * 0.36), str(ceili(left)),
					int(it["time_size"]), skin.color("text"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 3)
	else:
		draw_rect(r.grow(-1.0), faded(skin.color("ink"), 0.25))
	_badge(r, str(_item_keys[k]) if k < _item_keys.size() else "")


## Status icons centred above the panel (circle, glyph, a ring for the time left, seconds under), the ambush label above them, the refusal flash above its slot.
func _draw_status_row() -> void:
	var row: Dictionary = _cfg["status_row"]
	var sz: Vector2 = _lay["size"]
	var d := float(row["icon_px"])
	var gap := float(row["gap_px"])
	var top := _panel_pos.y - float(row["above_px"])
	var n := _status.size()
	var cy := top - d * 0.5
	if n > 0:
		var total := d * float(n) + gap * float(n - 1)
		var x := _panel_pos.x + (sz.x - total) * 0.5 + d * 0.5
		var fs := int(row["font_size"])
		for k in n:
			var ic := _status[k]
			var def: Dictionary = (_ui["icons"] as Dictionary).get(str(ic["id"]), {})
			var c := Vector2(x, cy)
			draw_circle(c, d * 0.5, faded(skin.color("ink"), 0.8))
			AbilityIcons.draw(self, str(def.get("shape", "block")), c, d * 0.5 * float(row["glyph_frac"]), _fill, 2.0)
			draw_arc(c, d * 0.5 - float(row["ring_px"]) * 0.5, 0.0, TAU, 32, faded(skin.color("text_faint"), 0.6), float(row["ring_px"]), true)
			var f := clampf((float(ic["left_s"]) - since_poll) / maxf(float(ic["left_s"]) / maxf(float(ic["frac"]), 0.001), 0.001), 0.0, 1.0) \
					if float(ic["left_s"]) >= 0.0 else 1.0
			draw_arc(c, d * 0.5 - float(row["ring_px"]) * 0.5, -PI * 0.5, -PI * 0.5 + TAU * f, 32, skin.color("text"), float(row["ring_px"]), true)
			if _status_text[k] != "":
				put_halo(self, "numbers", Vector2(c.x - d, c.y + d * 0.5 + float(fs) + 1.0), _status_text[k], fs, skin.color("text"),
						HORIZONTAL_ALIGNMENT_CENTER, d * 2.0, 3)
			if int(ic["charges"]) > 0:
				put_halo(self, "numbers", Vector2(c.x + d * 0.3, c.y - d * 0.3), "x%d" % int(ic["charges"]), fs, skin.color("text"),
						HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)
			x += d + gap
		cy -= d * 0.5 + float(fs) + 4.0
	if _ambush_text != "":
		var amb: Dictionary = _cfg["ambush"]
		put_halo(self, "label", Vector2(_panel_pos.x, cy - float(amb["above_px"])), _ambush_text, int(amb["size"]), skin.color("text"),
				HORIZONTAL_ALIGNMENT_CENTER, sz.x, 3)
	for slot: String in _flash:
		var f: Dictionary = _flash[slot]
		var r: Rect2 = _lay["q" if slot == "Q" else "e"]
		var t := 1.0 - clampf(float(f["ttl"]) / float(_ui["flash_s"]), 0.0, 1.0)
		var fl: Dictionary = _cfg["flash"]
		var col := faded(skin.color("warning"), clampf(float(f["ttl"]) / float(_ui["flash_s"]) * 2.0, 0.0, 1.0))
		put_halo(self, "label", Vector2(_panel_pos.x + r.position.x - 80.0, _panel_pos.y - float(fl["above_px"]) - float(fl["rise_px"]) * t),
				str(f["text"]).to_upper(), int(fl["size"]), col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x + 160.0, 3)
