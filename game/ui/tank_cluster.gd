class_name TankCluster
extends HudPart
## The own-tank HUD as the corner dock of ADR 0058 (direction B of the shop-redesign mockups), all at the bottom left of the HUD frame:
## - the **dock** (one plate): the faction emblem and the tank's short name at the left; right of it the HP bar (the number inside, a divider
##   every 100 HP like the bars over the tanks), under it one info row (crew level + XP | the crew-pick marker | shell kind and magazine) and the own
##   stats row (armour F / S / R, PEN, DMG, speed from [TankStats], the numbers the Alt plates show for every tank); the crew XP is the 2 px line
##   along the dock's top edge;
## - the **tab** on top of the dock (match only): the gold with its newest gain, and the tank XP of the family you drive;
## - **Q / E** beside the dock, each ability's name under its tile;
## - the **item rail** (match only): six slots as a column on the left edge above the tab, the short name, the count as its own badge, the key
##   badge, the cooldown drain.
## The status icon row (and the ambush / deploy tag) sits above Q / E and the refusal flash text above its slot. The bottom centre stays free.
## Same key-badge rule everywhere: the key in a small plate on the tile's top-left corner. Colours: ready / cooldown are neutral (white outline /
## grey drain), HP green / low red, warnings amber. Nothing a player must read is under 14 px at the 1080 base.
##
## The sim is read at `refresh_hz` into caches ([method _poll]); the dynamic layer redraws when what is shown changed, and every
## frame only while a cooldown / effect drain or a flash runs (the drain extrapolates from the last poll). Static: the dock, the HP track, the
## tiles and slots ([method _draw_static]). Geometry: [method compute_layout] (pure, canvas px). Data: `hud_layout.json` `cluster`,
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
var _slots: int = 0
var _hp_cfg: Dictionary = {}                    # hud.json hp_bar (the divider step and colours of the bar over the tanks: the dock's bar uses them too)
var _plates_cfg: Dictionary = {}                # hud.json info_plates (the short tank names)
## Where the tank names come from (set by the [Hud]); without it the dock names the tank by its id.
var db: DataDB = null
var _fill: Color = Color.WHITE
var _emblem: Rect2 = Rect2()                    # the faction emblem plate in canvas px: odd square, whole pixels
var _popup_cfg: Dictionary = {}                 # hud.json economy.popup (the gain line's texts and life)
## Show the bounty line as if Alt were held (the HUD's `--show-stats` / a test); the real Alt is read from the `show_stats` action.
var alt_forced: bool = false
# caches, refreshed by _poll
var _alive: bool = false
var _hp: int = 0
var _max_hp: int = 1
var _ammo: String = ""
var _ammo_cands: Array[String] = []   # the round's name, then its shorter forms (`ability_ui.round_label.short_rule`): the first that fits the box is drawn
var _crew_text: String = ""
var _pending_text: String = ""   # "+2 [C]": crew picks waiting (ADR 0048), "" = none
var _tank_xp: int = -1           # the active family's XP (what its upgrades cost), shown in the tab; -1 = no tank XP in this data
var _tank_name: String = ""      # the short name under the emblem
## The key shown in the pending-picks marker (`controls.json` `crew_menu_key`; set by the Hud).
var crew_key: String = "C"
var _xp_frac: float = 0.0
var _info: Array[Dictionary] = [{}, {}]
var _totals: Array[float] = [0.0, 0.0]     # cooldown / active length in s of Q and E (left / frac), for the drain
var _center_text: Array[String] = ["", ""]
var _names: Array[String] = ["", ""]
var _name_size: Array[int] = [12, 12]
var _name_role: Array[String] = ["label", "label"]
var _name_cands: Array = [[], []]               # per Q / E tile: the full name, then the short one (upper case)
var _names_key: String = ""
var _crew_cache: String = ""
var _stats_key: String = ""
var _stat_parts: Array[Dictionary] = []         # {label, value, lx, vx}: x panel-local, from the stats row's left edge
var _stat_size: int = 14
var _mag_text: String = ""
var _mag_w: float = 0.0
var _has_gold: bool = false
var _gold: int = 0
var _gain_text: String = ""
var _gain_alpha: int = 0
var _bounty_text: String = ""
var _lines: Array[Dictionary] = []              # gold gain lines (bounty, assist, depot), newest last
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
	_hp_cfg = hud_cfg["hp_bar"]
	_plates_cfg = hud_cfg["info_plates"]
	_popup_cfg = hud_cfg["economy"]["popup"]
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
	_has_gold = own.econ != null
	_flash.clear()
	_lines.clear()
	_names_key = ""
	_crew_cache = ""
	_stats_key = ""
	visible = true
	_relayout_all()
	_poll()


func unbind() -> void:
	_match = null
	visible = false


## Refusal flashes of this step's events (the own tank's `ability_refused`) and the gold gain lines (the own tank's `gold` events
## that are not a wave popup in the world: bounty, assist, depot).
func on_step(events: Array[SimEvent]) -> void:
	if _match == null:
		return
	for e in events:
		if e.type == &"gold":
			if _has_gold and int(e.data["tank"]) == _own_id and not ShopModel.is_world(str(e.data["reason"]), _popup_cfg):
				ShopModel.add_popup(_lines, str(e.data["reason"]), int(e.data["amount"]), Vector2.ZERO, e.tick, _popup_cfg)
			continue
		if e.type != &"ability_refused" or int(e.data["tank"]) != _own_id:
			continue
		var text := AbilityInfo.refusal_text(_match.state, _match.state.tanks[_own_id], str(e.data["slot"]), str(e.data["reason"]),
				e.tick, _ui["texts"])
		if text != "":
			_flash[str(e.data["slot"])] = {"text": text, "ttl": float(_ui["flash_s"])}


## The text of the active flash of [param slot] ("" = none); for tests.
func flash_text(slot: String) -> String:
	return str((_flash[slot] as Dictionary)["text"]) if _flash.has(slot) else ""


## The dock's rectangle in canvas px; empty while unbound.
func panel_rect() -> Rect2:
	return _lay["dock"] if not _lay.is_empty() else Rect2()


## Every plate of the own-tank HUD in canvas px (the dock, the tab, Q / E, the item rail; the parts a match without an economy lacks are left out): where
## clicks are swallowed and what the edge arrows keep clear of. Empty while unbound.
func keepout_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not _lay.is_empty():
		out.assign(_lay["rects"])
	return out


## The small header slot (canvas px) kept free for the "crew pick pending" marker, between the crew text and the shell kind; empty while unbound.
func pick_slot_rect() -> Rect2:
	return _lay["pick"] if not _lay.is_empty() else Rect2()


## Where the crew menu stands: the strip above the tab's row, right of the item rail (the menu is centred on it, [method CrewMenu.compute_layout]); empty while unbound.
func crew_anchor(width: float) -> Rect2:
	if _lay.is_empty():
		return Rect2()
	var dock: Rect2 = _lay["dock"]
	var rail: Rect2 = _lay["rail"]
	var x := (rail.end.x if rail.has_area() else dock.position.x) + float(_cfg["pad_px"])
	var top := (_lay["tab"] as Rect2).position.y if (_lay["tab"] as Rect2).has_area() else dock.position.y
	return Rect2(x, top, width, dock.end.y - top)


# --- pure layout (tests) ---------------------------------------------------------------------------------------------------

## The dock's geometry in canvas px for the HUD [param frame] ([param margin] in from its left edge, `baseline_px` above its bottom), [param slots] item slots
## and, with [param gold], the tab and the item rail: `{dock, crew_line, emblem, name, hp, info, crew, pick, ammo, stats, tab, gold, xp, hint, bounty, q, e, q_name,
## e_name, qe, items: Array[Rect2], rail, rects: Array[Rect2]}`. The dock holds the emblem (only with [param emblem]) and the name at the left and, right of
## them, the HP bar, the info row (`crew` | `pick` | `ammo`) and the `stats` row; the tab (`gold` and `xp` cells) sits on its top edge; Q / E (`qe` = both cells, the name
## under each tile) right of it; the item rail is a column above the tab (the dock without gold). `hint` is where the shop hint's slip starts (right of the tab, its height
## the tab's), `bounty` where the Alt-only bounty slip starts (above it). `rects` = the plates (dock, tab, qe, rail) that exist. Nothing overlaps; the bottom centre is empty.
static func compute_layout(cfg: Dictionary, frame: Rect2, margin: float, slots: int, emblem: bool = false, gold: bool = false) -> Dictionary:
	var pad := float(cfg["pad_px"])
	var dk: Dictionary = cfg["dock"]
	var hp: Dictionary = cfg["hp"]
	var ab: Dictionary = cfg["ability"]
	var it: Dictionary = cfg["items"]
	var tb: Dictionary = cfg["tab"]
	var gap := float(dk["row_gap_px"])
	var h := float(dk["top_px"]) + float(hp["height_px"]) + gap + float(dk["info_h_px"]) + gap + float(dk["stats_h_px"]) + float(dk["bottom_px"])
	var left := frame.position.x + margin
	var dock := Rect2(left, frame.end.y - float(cfg["baseline_px"]) - h, float(dk["w_px"]), h)
	var col_x := dock.position.x + pad + float(dk["icon_w_px"]) + float(dk["icon_gap_px"])
	var col_w := dock.end.x - pad - col_x
	var hp_r := Rect2(col_x, dock.position.y + float(dk["top_px"]), col_w, float(hp["height_px"]))
	var info_r := Rect2(col_x, hp_r.end.y + gap, col_w, float(dk["info_h_px"]))
	var stats_r := Rect2(col_x, info_r.end.y + gap, col_w, float(dk["stats_h_px"]))
	var ammo_r := Rect2(info_r.end.x - float(hp["ammo_w_px"]), info_r.position.y, float(hp["ammo_w_px"]), info_r.size.y)
	var pick: Dictionary = cfg["pick"]
	var pick_r := Rect2(ammo_r.position.x - float(pick["gap_px"]) - float(pick["w_px"]), info_r.position.y, float(pick["w_px"]), info_r.size.y)
	var crew_r := Rect2(col_x, info_r.position.y, pick_r.position.x - float(pick["gap_px"]) - col_x, info_r.size.y)
	var ep := float(dk["emblem_px"])
	var emblem_r := Rect2(dock.position.x + pad + (float(dk["icon_w_px"]) - ep) * 0.5, dock.position.y + float(dk["emblem_y_px"]), ep, ep) if emblem else Rect2()
	var name_h := float(dk["name_h_px"])
	var name_y := emblem_r.end.y + float(dk["name_gap_px"]) if emblem else dock.position.y + (h - name_h) * 0.5
	var name_r := Rect2(dock.position.x + pad, name_y, float(dk["icon_w_px"]), name_h)
	# the tab: gold and tank XP on the dock's top edge
	var th := float(tb["h_px"])
	var tab_y := dock.position.y - float(tb["gap_px"]) - th
	var gold_r := Rect2()
	var xp_r := Rect2()
	var tab := Rect2()
	var hint := Rect2()
	var bounty := Rect2()
	if gold:
		gold_r = Rect2(dock.position.x + float(tb["x_px"]), tab_y, float(tb["gold_w_px"]), th)
		xp_r = Rect2(gold_r.end.x + float(tb["cell_gap_px"]), tab_y, float(tb["xp_w_px"]), th)
		tab = gold_r.merge(xp_r)
		hint = Rect2(tab.end.x + float(tb["hint_gap_px"]), tab_y, 0.0, th)
		var bh := float(cfg["gold"]["bounty_size"]) + 12.0
		bounty = Rect2(hint.position.x, tab_y - float(tb["bounty_gap_px"]) - bh, 0.0, bh)
	# Q / E: a cell each (the tile, the name under it), the foot of the cells on the dock's bottom edge
	var s := float(ab["slot_px"])
	var cw := float(ab["cell_w_px"])
	var cell_h := s + float(ab["name_gap_px"]) + float(ab["name_h_px"])
	var cx0 := dock.end.x + float(ab["dock_gap_px"])
	var cy := dock.end.y - cell_h
	var q := Rect2(cx0 + (cw - s) * 0.5, cy, s, s)
	var e := Rect2(cx0 + cw + float(ab["cell_gap_px"]) + (cw - s) * 0.5, cy, s, s)
	var q_name := Rect2(cx0, q.end.y + float(ab["name_gap_px"]), cw, float(ab["name_h_px"]))
	var e_name := Rect2(e.position.x - (cw - s) * 0.5, q_name.position.y, cw, q_name.size.y)
	var qe := Rect2(cx0, cy, e_name.end.x - cx0, cell_h)
	# the item rail: a column above the tab (above the dock when there is no tab)
	var items: Array[Rect2] = []
	var rail := Rect2()
	if slots > 0:
		var iw := float(it["w_px"])
		var ih := float(it["h_px"])
		var ig := float(it["gap_px"])
		var rail_h := float(slots) * ih + float(slots - 1) * ig
		var bottom := (tab_y if gold else dock.position.y) - float(it["above_px"])
		for i in slots:
			items.append(Rect2(dock.position.x, bottom - rail_h + float(i) * (ih + ig), iw, ih))
		rail = Rect2(dock.position.x, bottom - rail_h, iw, rail_h)
	var rects: Array[Rect2] = [dock, qe]
	if tab.has_area():
		rects.append(tab)
	if rail.has_area():
		rects.append(rail)
	return {"dock": dock, "crew_line": Rect2(dock.position, Vector2(dock.size.x, float(cfg["crew_line_px"]))), "emblem": emblem_r, "name": name_r, "hp": hp_r,
			"info": info_r, "crew": crew_r, "pick": pick_r, "ammo": ammo_r, "stats": stats_r, "tab": tab, "gold": gold_r, "xp": xp_r, "hint": hint, "bounty": bounty,
			"q": q, "e": e, "q_name": q_name, "e_name": e_name, "qe": qe, "items": items, "rail": rail, "rects": rects}


## "AP" / "HEAT" / "TUNGSTEN-CORE SHOT": the name of the round the next shell is (a prepared shot's, else the round loaded in the gun), in capitals.
static func ammo_label(own: TankState) -> String:
	return TankStats.round_label(own.def.gun, own.mods.prep_ammo).to_upper()


## The round's name and its shorter forms in capitals, longest first, by `ability_ui.round_label.short_rule` ([param rule]): `full` = the name,
## `before_paren` = the name up to " (" ("HEAT (hollow charge)" -> "HEAT"), `kind` = the round's kind ("AP", "HE", "HEAT"). Duplicates are dropped.
static func ammo_candidates(own: TankState, rule: Array) -> Array[String]:
	var gun := own.def.gun
	var id := own.mods.prep_ammo if own.mods.prep_ammo != "" else gun.default_ammo
	var full := TankStats.round_label(gun, id)
	var out: Array[String] = []
	for r in rule:
		var text := ""
		match str(r):
			"full":
				text = full
			"before_paren":
				text = full.split(" (")[0].strip_edges()
			"kind":
				text = gun.kind_of(id)
		text = text.to_upper()
		if text != "" and not out.has(text):
			out.append(text)
	if out.is_empty():
		out.append(full.to_upper())
	return out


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
	_lay = compute_layout(_cfg, frame, float(layout_data["frame"]["margin_px"]), _slots, str(skin.decor("emblem")) != "none", _has_gold)
	for key: String in ["dock", "tab", "gold", "xp", "q", "e", "qe", "rail"]:   # every plate on whole screen pixels
		_lay[key] = UiPixels.snap_rect(_lay[key], px_scale)
	var snapped_items: Array[Rect2] = []
	for r: Rect2 in _lay["items"]:
		snapped_items.append(UiPixels.snap_rect(r, px_scale))
	_lay["items"] = snapped_items
	var snapped_rects: Array[Rect2] = [_lay["dock"], _lay["qe"]]
	for key: String in ["tab", "rail"]:
		if (_lay[key] as Rect2).has_area():
			snapped_rects.append(_lay[key])
	_lay["rects"] = snapped_rects
	_names_key = ""   # fonts changed: refit every cached text
	_crew_cache = ""
	_stats_key = ""
	_fill = skin.icon_style()["fill"]
	_emblem = Rect2()
	var em: Rect2 = _lay["emblem"]
	if em.has_area():   # an odd square on whole pixels (canvas coordinates)
		var n := float(UiPixels.odd(em.size.x * px_scale)) / px_scale
		_emblem = Rect2(UiPixels.snap(em.position.x, px_scale), UiPixels.snap(em.position.y, px_scale), n, n)


func _has_point(point: Vector2) -> bool:
	if _lay.is_empty():
		return false
	for r: Rect2 in _lay["rects"]:
		if r.has_point(point):
			return true
	return false


func _gui_input(event: InputEvent) -> void:
	if _match == null or _lay.is_empty():
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var i := slot_at((event as InputEventMouseButton).position, _lay["items"])
		if i >= 0:
			slot_clicked.emit(i)
		accept_event()


# --- data ------------------------------------------------------------------------------------------------------------------------

func _advance(delta: float) -> void:
	if not _lines.is_empty():
		ShopModel.age_popups(_lines, delta, _popup_cfg)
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
	_ammo_cands = ammo_candidates(own, _ui["round_label"]["short_rule"])
	var crew := AbilityInfo.crew_info(state, own)
	_xp_frac = 1.0 if crew["maxed"] else float(crew["frac"])
	var level_text := (str(_ui["crew"]["level_format"]) % int(crew["level"])).to_upper()
	var full_text := level_text
	if crew["xp_on"]:
		full_text += "   " + (str(_ui["crew"]["max_text"]) if crew["maxed"] else (str(_ui["crew"]["xp_format"]) % [
				roundi(float(crew["xp"])), roundi(float(crew["needed"]))]).to_upper())
	if full_text != _crew_cache:   # the text that fits the crew rect (the pick slot sits right of it): the level alone when the XP does not
		_crew_cache = full_text
		var room := (_lay["crew"] as Rect2).size.x
		var ls := int(_cfg["label_size"])
		var short_text := full_text.substr(full_text.find(" ") + 1)   # "CREW LV 1   24 / 100 XP" -> "LV 1   24 / 100 XP": the XP stays when only the word goes
		_crew_text = full_text
		if text_w("label", full_text, ls) > room:
			_crew_text = short_text if text_w("label", short_text, ls) <= room else level_text
	var waiting := AbilityInfo.pending_picks(own)   # crew picks waiting for the player (ADR 0048): "+2 [C]" in the header's pick slot
	_pending_text = (str(_ui["crew"]["pending_format"]) % [waiting, crew_key]).to_upper() if waiting > 0 else ""
	_tank_xp = _tank_xp_of(state, own)
	var full := str(db.tank(own.tank_id).get("name", own.tank_id)) if db != null else own.tank_id
	_tank_name = InfoPlates.short_name(own.tank_id, full, _plates_cfg)
	_poll_gold(state, own)
	if _alive:
		_poll_stats(own)   # the stats row and the HP bar are not drawn while dead; the abilities and the items stay (dimmed, B287)
	var slots: Array[String] = ["Q", "E"]
	for i in 2:
		var info := AbilityInfo.slot_info(state, own, slots[i])
		_info[i] = info
		var frac := float(info["cooldown_frac"]) if info["state"] == AbilityInfo.S_COOLDOWN else float(info["active_frac"])
		var left := float(info["cooldown_left_s"]) if info["state"] == AbilityInfo.S_COOLDOWN else float(info["active_left_s"])
		_totals[i] = left / frac if frac > 0.001 else 0.0
		_center_text[i] = _slot_center_text(info)
	var key := "%s|%s|%s|%s" % [_info_id(0), _info_id(1), str(_info[0].get("name", "")), str(_info[1].get("name", ""))]
	if key != _names_key:   # refit the names only when an ability changed (a text measure per tile)
		_names_key = key
		for i in 2:
			_fit_name(i, str(_info[i].get("name", "")), _info_id(i))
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
	_ambush_text = AbilityInfo.deploy_label_text(AbilityInfo.deploy_info(state, own), _ui["deploy_label"])   # artillery mode: DEPLOYING / DEPLOYED / PACKING UP
	if amb["on"]:
		var a: Dictionary = _ui["ambush_label"]
		var amb_text := (str(a["arming_format" if amb["phase"] == "arming" else "active_format"]) % AbilityInfo.seconds_text(float(amb["left_s"]))).to_upper()
		_ambush_text = amb_text if _ambush_text == "" else _ambush_text + "   " + amb_text


func _info_id(i: int) -> String:
	return str(_info[i].get("id", ""))


## Remembers the name candidates of tile [param i]: the full name, then the short name of `hud_layout.json` `cluster.ability.short_names`
## for [param id] (both capitals). [method _unify_names] picks what is drawn.
func _fit_name(i: int, name_text: String, id: String = "") -> void:
	_names[i] = name_text.to_upper()
	var cands: Array[String] = [_names[i]]
	var short := str(((_cfg["ability"] as Dictionary)["short_names"] as Dictionary).get(id, ""))
	if short != "" and short.to_upper() != _names[i]:
		cands.append(short.to_upper())
	_name_cands[i] = cands


## The first candidate of [param cands] that fits [param room] px in [param role]'s font at `name_size` down to `name_min_size` (never
## smaller): `{text, size}`, or an empty dictionary when none fits.
func _fit_in(role: String, cands: Array, room: float) -> Dictionary:
	var ab: Dictionary = _cfg["ability"]
	var floor_px := int(ab["name_min_size"])
	for cand: String in cands:
		var fs := int(ab["name_size"])
		while fs > floor_px and text_w(role, cand, fs) > room:
			fs -= 1
		if text_w(role, cand, fs) <= room:
			return {"text": cand, "size": fs}
	return {}


## One font and one size for both ability names. The names are tried in the label font (the full name, then the short one), then in
## the condensed numbers font; the size never goes below `name_min_size` (B201: a readable floor, not a smaller font). A name that fits
## nowhere is clipped with a dot at the floor size in the numbers font.
func _unify_names() -> void:
	var ab: Dictionary = _cfg["ability"]
	var room := float(ab["cell_w_px"]) - 4.0   # never wider than its cell (the name stands under the tile)
	for role in ["label", "numbers"]:
		var fits: Array[Dictionary] = []
		for i in 2:
			var fit := _fit_in(role, _name_cands[i], room)
			if fit.is_empty():
				break
			fits.append(fit)
		if fits.size() == 2:
			var sz := mini(int(fits[0]["size"]), int(fits[1]["size"]))
			for i in 2:
				_names[i] = str(fits[i]["text"])
				_name_role[i] = role
				_name_size[i] = sz
			return
	var floor_px := int(ab["name_min_size"])
	for i in 2:
		var cands: Array = _name_cands[i]
		var text: String = cands[cands.size() - 1] if not cands.is_empty() else ""
		while text.length() > 1 and text_w("numbers", text + ".", floor_px) > room:
			text = text.substr(0, text.length() - 1)
		_names[i] = text + "." if text != "" else ""
		_name_role[i] = "numbers"
		_name_size[i] = floor_px


## The tank XP of the active family ([OwnedFamily.xp], what the shop's upgrades cost), floored so it never shows more than there is; -1 when this data has no tank XP.
func _tank_xp_of(state: MatchState, own: TankState) -> int:
	if state.economy == null or not state.economy.tank_xp_on or own.econ == null or own.econ.family(own.tank_id) == null:
		return -1
	return int(floorf(own.econ.family(own.tank_id).xp + OwnedFamily.XP_EPS))


## Caches the gold line: the number, the newest gain line (text and a 5-step fade) and the bounty on the own tank.
func _poll_gold(state: MatchState, own: TankState) -> void:
	if not _has_gold or own.econ == null:
		return
	_gold = own.econ.gold
	_gain_text = ""
	_gain_alpha = 0
	if not _lines.is_empty():
		var p := _lines[_lines.size() - 1]
		_gain_text = ShopModel.popup_text(p, _popup_cfg)
		_gain_alpha = roundi(clampf(2.0 * (1.0 - float(p["age"]) / float(_popup_cfg["line_s"])), 0.0, 1.0) * 5.0)
	var g: Dictionary = _cfg["gold"]
	var alt := alt_forced or (InputMap.has_action(&"show_stats") and Input.is_action_pressed(&"show_stats"))
	_bounty_text = ""
	if alt or not bool(g["alt_bounty"]):   # the bounty on you is an Alt detail (data: alt_bounty)
		_bounty_text = (str(g["bounty_text"]) % Economy.bounty_of(state, own)).to_upper()


## Caches the own stats line (armour F / S / R, PEN, DMG, BNC when the tank has a ricochet chance, speed) and the magazine count, rebuilt only when a number changed. The size
## goes down from `stats.size` to `stats.min_size` until the line fits under the HP bar and Q / E.
func _poll_stats(own: TankState) -> void:
	var st := TankStats.of(own, own, _match.rules.armour)
	var mag: Dictionary = st["magazine"]
	var sc: Dictionary = _cfg["stats"]
	_mag_text = str(sc["mag_format"]) % [own.mag_left, int(mag["rounds"])] if not mag.is_empty() else ""
	var bounce := roundi(float(st["bounce"]) * 100.0)   # the own ricochet chance (ADR 0050), shown only above 0
	var key := "%s|%d|%d|%d|%s|%d" % [str((st["armour"] as Array).map(func(a: Dictionary) -> int: return int(a["mm"]))), int(st["pen"]),
			int(st["damage"]), int(st["speed_kmh"]), _mag_text, bounce]
	if key == _stats_key:
		return
	_stats_key = key
	_mag_w = text_w("numbers", _mag_text, int(_cfg["hp"]["shell_size"])) if _mag_text != "" else 0.0
	var labels: Dictionary = sc["labels"]
	var pairs: Array[Array] = []
	for a: Dictionary in st["armour"]:
		pairs.append([str(labels[a["face"]]), str(int(a["mm"]))])
	pairs.append([str(labels["pen"]), str(int(st["pen"]))])
	pairs.append([str(labels["damage"]), str(int(st["damage"]))])
	if bounce > 0:
		pairs.append([str(labels["bounce"]), str(sc["bounce_format"]) % bounce])
	pairs.append(["", str(sc["speed_format"]) % int(st["speed_kmh"])])
	var room := (_lay["stats"] as Rect2).size.x
	var fs := int(sc["size"])
	while true:
		_stat_parts.clear()
		var x := 0.0
		for pair in pairs:
			var lw := text_w("numbers", pair[0], fs) + float(sc["label_gap_px"]) if pair[0] != "" else 0.0
			var vw := text_w("numbers", pair[1], fs)
			_stat_parts.append({"label": pair[0], "value": pair[1], "lx": x, "vx": x + lw})
			x += lw + vw + float(sc["item_gap_px"])
		if x - float(sc["item_gap_px"]) <= room or fs <= int(sc["min_size"]):
			break
		fs -= 1
	_stat_size = fs


## The text in the middle of a Q / E tile for its state (seconds left, "Lv 3", why it is blocked, OFF ...).
func _slot_center_text(info: Dictionary) -> String:
	match str(info["state"]):
		AbilityInfo.S_COOLDOWN:
			return AbilityInfo.seconds_text(float(info["cooldown_left_s"]))
		AbilityInfo.S_ACTIVE:
			return AbilityInfo.seconds_text(float(info["active_left_s"]))
		AbilityInfo.S_DEPLOYED:
			return str(_ui["deploy_label"]["tile_deployed"])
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
	var parts: Array = [_alive, _hp, _max_hp, _ammo, _crew_text, roundi(_xp_frac * 200.0), _pending_text, _tank_xp, _tank_name, _center_text[0], _center_text[1],
			str(_info[0].get("state", "")), str(_info[1].get("state", "")), _ambush_text, _status_text, _flash.keys(),
			_stats_key, _gold, _gain_text, _gain_alpha, _bounty_text, _names_key]
	for e in _inv:
		parts.append([e["item"], e["count"], ceili(float(e["cooldown_left_s"])), e["active"]])
	for s in _status:
		parts.append([s["id"], s["charges"]])
	return hash(parts)


# --- drawing ---------------------------------------------------------------------------------------------------------------------

func _draw_static(c: CanvasItem) -> void:
	if _lay.is_empty() or _match == null:
		return
	box(c, "panel", _lay["dock"])
	var hp: Rect2 = _lay["hp"]   # the HP track: a flat dark field with a 1 px dark inset, no black outline
	c.draw_rect(hp, faded(skin.color("ink"), 0.62))
	c.draw_rect(hp, faded(skin.color("ink"), 0.9), false, 1.0)
	if _has_gold:
		box(c, "number_field", _lay["gold"])
		box(c, "number_field", _lay["xp"])
	box(c, "counter", _lay["q"])
	box(c, "counter", _lay["e"])
	for r: Rect2 in _lay["items"]:
		box(c, "slot", r)   # a wooden counter (map table) or a black block (faction)
	_draw_emblem(c)


func _draw() -> void:
	if _lay.is_empty() or _match == null:
		return
	_draw_header()
	if _has_gold:
		_draw_tab()
	if _alive:
		_draw_stats()
		_draw_hp()
	for i in 2:
		_draw_ability(i, _lay["q" if i == 0 else "e"])
	var items: Array[Rect2] = _lay["items"]
	for k in _inv.size():
		_draw_item(k, items[k])
	if not _alive:   # B287: what the tank carries stays visible during the respawn countdown, under a dark veil
		var veil := faded(skin.color("ink"), float(_cfg["dead_alpha"]))
		for r: Rect2 in [_lay["q"], _lay["e"]] + items:
			draw_rect(r.grow(-1.0), veil)
	if _alive:
		_draw_status_row()


## The historical 1940-45 Balkenkreuz (as on the tank textures, `texture_bake.py` marking "cross") on an odd [param n] x [param n] pixel plate
## ([param art] = `hud_layout.json` `cluster.emblem_art`): a BLACK cross of straight arms of constant width with a WHITE outline bar along each
## arm's sides and OPEN ends (the black runs to the end of every arm; no white across it). Cells of the texture: black arm 5 wide, white border 1,
## so an arm is 7 cells wide (`bar_frac` 7/15 of the 15-cell length, `edge_frac` 1/15). Returns `{inset, rim, arm, bar, edge, inner_bar}` in pixels:
## the keyline's inset and width, the arm length (the black's length too), the outer width (black + 2 x edge), the white edge each side and the black
## width. Arm length, outer width and black width are all odd, so every part has a middle pixel and the cross is exactly mirror-symmetric.
static func cross_geometry(n: int, art: Dictionary) -> Dictionary:
	var rim := maxi(roundi(float(art["rim_frac"]) * float(n)), 1)
	var inset := maxi(roundi(float(art["inset_frac"]) * float(n)), 2)
	var room := n - 2 * (inset + rim)
	var arm := UiPixels.odd(float(room) * float(art["cross_frac"]))
	var bar := UiPixels.odd(float(arm) * float(art["bar_frac"]))
	var edge := maxi(roundi(float(arm) * float(art["edge_frac"])), 1)
	return {"inset": inset, "rim": rim, "arm": mini(arm, room - (room + 1) % 2), "bar": bar, "edge": edge, "inner_bar": maxi(bar - 2 * edge, 1)}


## The faction emblem on a small plate at the left end of the panel, drawn pixel by pixel from numbers (no texture): the plate is an odd
## square of whole screen pixels with equal borders and its middle pixel is the centre of the emblem, so both skins are exactly symmetric at
## 1080, 1440 and 3440x1440. German: a black block with a 1 px keyline round the historical Balkenkreuz of PLAIN rectangles (a black cross of
## straight arms, a white outline bar along each arm's sides, OPEN arm ends; odd arm and bar widths so the black sits on the middle pixel). Allied: a cream plate with a dark rim and a five-point star
## (an antialiased polygon with the apex on the middle column). Nothing in the map-table theme.
func _draw_emblem(c: CanvasItem) -> void:
	var kind := str(skin.decor("emblem"))
	if kind == "none" or _lay.is_empty() or not _emblem.has_area():
		return
	var s := px_scale
	var n := roundi(_emblem.size.x * s)
	var ox := roundf(_emblem.position.x * s)
	var oy := roundf(_emblem.position.y * s)
	var art: Dictionary = _cfg["emblem_art"]
	var bar := func(x: int, y: int, w: int, h: int, col: Color) -> void:   # a rectangle in plate pixels
		c.draw_rect(Rect2((ox + float(x)) / s, (oy + float(y)) / s, float(w) / s, float(h) / s), col)
	var ink := skin.color("ink")
	var white := skin.color("text")
	var rim := maxi(roundi(float(art["rim_frac"]) * float(n)), 1)
	if kind == "balkenkreuz":
		var g := cross_geometry(n, art)
		var inset: int = g["inset"]
		var plate := ink.lerp(Color.WHITE, float(art["plate_lift"]))   # a charcoal plate, so the pure-black arms (open ends) still read against it
		bar.call(0, 0, n, n, plate)
		bar.call(inset, inset, n - 2 * inset, rim, white)
		bar.call(inset, n - inset - rim, n - 2 * inset, rim, white)
		bar.call(inset, inset + rim, rim, n - 2 * inset - 2 * rim, white)
		bar.call(n - inset - rim, inset + rim, rim, n - 2 * inset - 2 * rim, white)
		var arm: int = g["arm"]
		var t: int = g["bar"]
		var edge: int = g["edge"]
		var inner_t: int = g["inner_bar"]
		var m := n / 2   # the middle pixel
		bar.call(m - arm / 2, m - t / 2, arm, t, white)
		bar.call(m - t / 2, m - arm / 2, t, arm, white)
		bar.call(m - arm / 2, m - inner_t / 2, arm, inner_t, Color.BLACK)   # OPEN ends: the black runs to the end of each arm, no white across it
		bar.call(m - inner_t / 2, m - arm / 2, inner_t, arm, Color.BLACK)
	else:
		bar.call(0, 0, n, n, ink)
		bar.call(rim, rim, n - 2 * rim, n - 2 * rim, skin.color("line"))
		var ctr := Vector2(ox + float(n) * 0.5, oy + float(n) * 0.5) / s   # the middle of the middle pixel
		var outer := float(n) * float(art["star_frac"]) / s
		var pts := PackedVector2Array()
		for i in 10:   # a five-point star: outer and inner points alternating, apex straight up (the left and right halves mirror exactly)
			var a := -PI * 0.5 + PI * float(i) / 5.0
			pts.append(ctr + Vector2.from_angle(a) * (outer if i % 2 == 0 else outer * float(art["star_inner"])))
		c.draw_colored_polygon(pts, ink)
		pts.append(pts[0])
		c.draw_polyline(pts, ink, 1.0 / s, true)   # the antialiased rim of the fill


func _draw_header() -> void:
	var cl: Rect2 = _lay["crew_line"]
	draw_rect(cl, faded(skin.color("text_faint"), 0.5))
	draw_rect(Rect2(cl.position, Vector2(cl.size.x * _xp_frac, cl.size.y)), skin.color("text"))
	var ls := int(_cfg["label_size"])
	var info: Rect2 = _lay["info"]
	var hy: float = baseline_for("label", info.get_center().y, ls)   # the info row's text stands on one baseline
	var crew: Rect2 = _lay["crew"]
	var ammo_r: Rect2 = _lay["ammo"]
	var ss := int(_cfg["hp"]["shell_size"])
	put(self, "label", Vector2(crew.position.x, hy), _crew_text, ls, skin.color("text_dim"))
	if _pending_text != "" and _alive:   # crew picks waiting: the marker sits in the reserved pick slot (`pick`), right of the crew line
		var pk: Rect2 = _lay["pick"]
		put(self, "label", Vector2(pk.position.x, hy), _pending_text, ls, skin.color("warning"), HORIZONTAL_ALIGNMENT_LEFT, pk.size.x)
	var mag_room := ammo_r.size.x
	if _mag_text != "" and _alive:
		mag_room -= _mag_w + 8.0
	var fit := _fit_candidates(_ammo_cands, mag_room, ss)
	if _mag_text != "" and _alive:   # a magazine gun: "7/10" rounds left / clip as a number next to the round's name
		put(self, "numbers", Vector2(ammo_r.end.x - _mag_w, hy), _mag_text, ss, skin.color("text"), HORIZONTAL_ALIGNMENT_LEFT, _mag_w + 2.0)
		put(self, "label", Vector2(ammo_r.position.x, hy), str(fit[0]), int(fit[1]), skin.color("text_dim"), HORIZONTAL_ALIGNMENT_RIGHT, mag_room)
	else:
		put(self, "label", Vector2(ammo_r.position.x, hy), str(fit[0]), int(fit[1]), skin.color("text"), HORIZONTAL_ALIGNMENT_RIGHT, ammo_r.size.x)
	var nr: Rect2 = _lay["name"]   # the tank's short name under the emblem (cut with a dot when wider than the icon column)
	var nf := _fit_round(_tank_name, nr.size.x, int(_cfg["dock"]["name_size"]), "numbers")
	put(self, "numbers", Vector2(nr.position.x, baseline_for("numbers", nr.get_center().y, int(nf[1]))), str(nf[0]), int(nf[1]), skin.color("text"),
			HORIZONTAL_ALIGNMENT_CENTER, nr.size.x)
	for i in 2:   # the ability names stay while dead too (B287)
		var r: Rect2 = _lay["q_name" if i == 0 else "e_name"]
		var nw := text_w(_name_role[i], _names[i], _name_size[i])
		put(self, _name_role[i], Vector2(UiPixels.centred_x(r.get_center().x, nw, px_scale), baseline_for(_name_role[i], r.get_center().y, _name_size[i])), _names[i],
				_name_size[i], skin.color("text_dim"))


## The first of [param cands] (longest first) that fits [param room] px at some size down to `round_label.min_size`, drawn as large as it goes; when none
## fits, the last (shortest) one cut by [method _fit_round]. `[text, size]`.
func _fit_candidates(cands: Array[String], room: float, size: int) -> Array:
	var floor_px := mini(int(_ui["round_label"]["min_size"]), size)
	for c in cands:
		if text_w("label", c, floor_px) <= room:
			return _fit_round(c, room, size)
	return _fit_round(cands[cands.size() - 1] if not cands.is_empty() else "", room, size)


## [param text] fitted into [param room] px: the font shrinks from [param size] to `ability_ui.round_label.min_size`, then the text is cut and ends with the
## ellipsis. `[text, size]`. A long round name ("TUNGSTEN-CORE SHOT") must not run into the crew / pick text.
func _fit_round(text: String, room: float, size: int, role: String = "label") -> Array:
	var rl: Dictionary = _ui["round_label"]
	var fs := size
	var floor_px := mini(int(rl["min_size"]), size)
	while fs > floor_px and text_w(role, text, fs) > room:
		fs -= 1
	if text_w(role, text, fs) <= room:
		return [text, fs]
	var ell := str(rl["ellipsis"])
	var out := text
	while out.length() > 1:
		out = out.substr(0, out.length() - 1).strip_edges()
		if text_w(role, out + ell, fs) <= room:
			break
	return [out + ell, fs]


## The own stats in the row under the info row: dim labels, bright numbers (cached parts, [method _poll_stats]), on one baseline.
func _draw_stats() -> void:
	var r: Rect2 = _lay["stats"]
	var base := baseline_for("numbers", r.get_center().y, _stat_size)
	for part in _stat_parts:
		if str(part["label"]) != "":
			put(self, "numbers", Vector2(r.position.x + float(part["lx"]), base), str(part["label"]), _stat_size, skin.color("text_dim"))
		put(self, "numbers", Vector2(r.position.x + float(part["vx"]), base), str(part["value"]), _stat_size, skin.color("text"))


## The tab on the dock's top edge: the gold in its cell (a coin as tall as the digits, the number in the skin's gold colour, the newest gain after it) and
## the tank XP in the other ("45 XP"); the bounty on you (Alt only) as a small slip above the shop hint's place.
func _draw_tab() -> void:
	var tb: Dictionary = _cfg["tab"]
	var g: Dictionary = _cfg["gold"]
	var ns := int(tb["num_size"])
	var gr: Rect2 = _lay["gold"]
	var gold := skin.color("gold")
	var base := baseline_for("numbers", gr.get_center().y, ns)
	var cap := skin.cap_ratio("numbers") * float(ns)
	var rad := UiPixels.snap(cap * 0.5, px_scale)
	var coin := Vector2(UiPixels.snap(gr.position.x + float(tb["pad_px"]) + rad, px_scale), base - UiPixels.snap(cap * 0.5, px_scale))
	draw_circle(coin, rad, gold, false, UiPixels.stroke(1.5, px_scale), true)
	draw_circle(coin, rad * 0.45, gold, true, -1.0, true)
	var nx := UiPixels.snap(coin.x + rad + float(g["coin_gap_px"]), px_scale)
	put(self, "numbers", Vector2(nx, base), str(_gold), ns, gold)
	if _gain_text != "":
		put(self, "numbers", Vector2(nx + text_w("numbers", str(_gold), ns) + float(g["gain_gap_px"]), base), _gain_text, int(g["gain_size"]),
				faded(gold, float(_gain_alpha) / 5.0))
	var xr: Rect2 = _lay["xp"]
	if _tank_xp >= 0:
		var xt := str(_tank_xp)
		var ls := int(tb["xp_label_size"])
		var label := str(tb["xp_label"])
		var lw := text_w("label", label, ls)
		var nw := text_w("numbers", xt, ns)
		var x0 := UiPixels.snap(xr.get_center().x - (nw + 6.0 + lw) * 0.5, px_scale)
		put(self, "numbers", Vector2(x0, baseline_for("numbers", xr.get_center().y, ns)), xt, ns, skin.color("text"))
		put(self, "label", Vector2(x0 + nw + 6.0, baseline_for("label", xr.get_center().y, ls)), label, ls, skin.color("text_dim"))
	if _bounty_text != "":
		var b: Rect2 = _lay["bounty"]
		var bs := int(g["bounty_size"])
		var w := text_w("label", _bounty_text, bs) + 2.0 * float(g["bounty_pad_px"])
		var br := Rect2(b.position, Vector2(w, b.size.y))
		box(self, "slip", br)
		put_centred(self, "label", br, _bounty_text, bs, skin.color("slip_text"))


func _draw_hp() -> void:
	var hp: Dictionary = _cfg["hp"]
	var r: Rect2 = _lay["hp"]
	var inset := float(hp["inset_px"])
	var frac := clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	var col := skin.color("hp_fill_low" if frac <= float(hp["low_frac"]) else "hp_fill")   # muted olive; the pen scale's green is not used for health
	var inner := r.grow(-inset)
	var fill_w := inner.size.x * frac
	draw_rect(Rect2(inner.position, Vector2(fill_w, inner.size.y)), col)
	var thin := UiPixels.stroke(float(_hp_cfg["divider_px"]), px_scale)
	var strong := UiPixels.stroke(float(_hp_cfg["strong_divider_px"]), px_scale)
	for d in InfoPlates.dividers(_max_hp, _hp_cfg):   # a divider every 100 HP across the whole bar: dark on the filled part, light on the empty part
		var is_strong := d.y > 0.5
		var w := strong if is_strong else thin
		var x := UiPixels.snap(inner.position.x + inner.size.x * d.x - w * 0.5, px_scale)
		var lit := x + w * 0.5 > inner.position.x + fill_w
		var dc := ViewUtil.color(_hp_cfg["strong_divider_color"] if is_strong else (_hp_cfg["empty_divider_color"] if lit else _hp_cfg["divider_color"]))
		draw_rect(Rect2(x, inner.position.y, w, inner.size.y), dc)
	put_halo(self, "numbers", Vector2(inner.position.x, baseline_for("numbers", inner.get_center().y, int(hp["num_size"]))),
			"%d / %d" % [_hp, _max_hp], int(hp["num_size"]), skin.color("text"), HORIZONTAL_ALIGNMENT_CENTER, inner.size.x, 2)


func _badge(r: Rect2, text: String) -> void:
	var b: Dictionary = _cfg["badge"]
	var want := Rect2(r.position + Vector2(float(b["dx_px"]), float(b["dy_px"])), Vector2(float(b["size_px"]), float(b["size_px"])))
	var br := key_plate(self, want)   # an odd square on whole pixels (the skin's badge shape)
	put_centred(self, "numbers", br, text, int(b["text_size"]), skin.color("badge_text"))   # centred by cap height; the Q's tail has room below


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
	var has_label := _center_text[i] != "" and st != AbilityInfo.S_COOLDOWN and st != AbilityInfo.S_ACTIVE   # "Lv 3", "OFF" ... on the tile's foot
	var glyph_r := r.size.x * float(ab["glyph_frac"])
	var shape := str(((_ui["icons"] as Dictionary).get(id, {}) as Dictionary).get("shape", "block"))
	# no foot label: the icon's own extent is centred on the tile's middle row (`glyph_dy` = how far each shape's extent centre lies below its draw point, in radii)
	var ctr := Vector2(r.get_center().x, UiPixels.snap(r.get_center().y - float((ab["glyph_dy"] as Dictionary).get(shape, 0.0)) * glyph_r, px_scale))
	if has_label:   # the icon lifts and shrinks so the text keeps a clear band under it
		ctr = Vector2(r.get_center().x, r.position.y + r.size.y * float(ab["label_icon_y_frac"]))
		glyph_r *= float(ab["label_icon_scale"])
	if id != "":
		AbilityIcons.draw(self, shape, ctr, glyph_r, glyph, float(ab["glyph_line_px"]))
	var shade := skin.color("ink")
	var text_col := skin.color("text")
	var center := _center_text[i]
	var size_px := int(ab["time_size"])
	match st:
		AbilityInfo.S_READY:
			draw_rect(r.grow(-2.0), faded(skin.color("text"), 0.9), false, float(ab["ready_line_px"]))
		AbilityInfo.S_DEPLOYED:   # deployed: lit like a running ability, the foot text says what the key does now
			draw_rect(r.grow(-2.0), skin.color("text"), false, float(ab["active_line_px"]))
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
			put_centred(self, "numbers", r, center, size_px, text_col, 3)
			center = ""
		_:
			draw_rect(r.grow(-1.0), faded(shade, float(ab["shade_alpha"]) * 0.75))
			size_px = int(ab["lock_size"])
			text_col = skin.color("text_dim")
	if center != "":
		put_centred(self, "numbers", Rect2(r.position.x, r.end.y - float(ab["label_foot_px"]) - float(size_px), r.size.x, float(size_px)), center, size_px,
				text_col, 3)
	_badge(r, str(_keys_q.get(info.get("slot", "Q" if i == 0 else "E"), "Q" if i == 0 else "E")))


## The short text on an item slot: the `short_names` entry of the item (a level 2 / 3 item uses its base id: `spall_liners_2` -> `spall_liners`), else its name.
static func slot_label(entry: Dictionary, short_names: Dictionary) -> String:
	var id := str(entry["item"])
	var level := int(entry.get("level", 0))
	var base := id.trim_suffix("_%d" % level) if level > 1 else id
	return str(short_names.get(base, short_names.get(id, entry["name"])))


func _draw_item(k: int, r: Rect2) -> void:
	var it: Dictionary = _cfg["items"]
	var e := _inv[k]
	var empty := str(e["item"]) == ""
	if not empty:
		var name_s := int(it["name_size"])
		# the label starts below the key badge (the first baseline at `name_y_frac` of the slot): up to two lines, wrapped at the spaces
		draw_multiline_string(skin.font("numbers"), Vector2(r.position.x + 2.0, r.position.y + r.size.y * float(it["name_y_frac"])), slot_label(e, it["short_names"]),
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 4.0, name_s, 2, skin.color("text"))
		for n in int(e["level"]) - 1:   # a level 2 / 3 stat item: one pip per level above the first, in the slot's bottom right corner
			var pip := float(it["pip_px"])
			draw_rect(Rect2(r.end.x - float(it["pip_inset_px"]) - pip - float(n) * (pip + float(it["pip_gap_px"])), r.end.y - float(it["pip_inset_px"]) - pip, pip, pip),
					skin.color("text"))
		var left := maxf(float(e["cooldown_left_s"]) - since_poll, 0.0)
		if bool(e["active"]):
			draw_rect(r.grow(-2.0), skin.color("text"), false, float(it["active_line_px"]))
		elif not bool(e["passive"]) and left <= 0.0:
			draw_rect(r.grow(-2.0), faded(skin.color("text"), 0.85), false, float(it["ready_line_px"]))
		if int(e["count"]) > 1:   # the count is its own badge on the slot's top right corner
			var cp := float(it["count_px"])
			var cr := key_plate(self, Rect2(r.end.x - cp + 4.0, r.position.y - 4.0, cp, cp))
			put_centred(self, "numbers", cr, "x%d" % int(e["count"]), int(it["count_size"]), skin.color("gold"))
		if bool(e["passive"]) and str(e["kind"]) != ItemDef.KIND_STAT:   # a stat item has no state to tag; its pips and the Alt panel say the rest
			put(self, "numbers", Vector2(r.position.x + 3.0, r.end.y - 5.0), str(_cfg["on_text"] if bool(e["active"]) else _cfg["passive_text"]),
					int(it["tag_size"]), skin.color("text"), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6.0)
		elif k == _repair_slot:
			draw_arc(r.get_center(), minf(r.size.x, r.size.y) * 0.5 - float(it["ring_px"]) * 0.5, -PI * 0.5, -PI * 0.5 + TAU * _repair_frac,
					int(it["ring_segments"]), skin.color("text"), float(it["ring_px"]), true)
		elif left > 0.0:
			var total := _inv_total[k]
			var f := clampf(left / total, 0.0, 1.0) if total > 0.0 else 0.0
			draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * f)).grow(-1.0), faded(skin.color("ink"), float(it["shade_alpha"])))
			put_halo(self, "numbers", Vector2(r.position.x, baseline_for("numbers", r.get_center().y, int(it["time_size"]))), str(ceili(left)),
					int(it["time_size"]), skin.color("text"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 3)
	else:
		draw_rect(r.grow(-1.0), faded(skin.color("ink"), 0.25))
	_badge(r, str(_item_keys[k]) if k < _item_keys.size() else "")


## Where the state tag of [param size] stands: centred on the top edge of [param panel] (the Q / E block), [param gap] above it (B305: on the HUD, not over the world).
static func tag_rect(panel: Rect2, size: Vector2, gap: float) -> Rect2:
	return Rect2(panel.position.x + (panel.size.x - size.x) * 0.5, panel.position.y - size.y - gap, size.x, size.y)


## The state tag of the tank (DEPLOYING / DEPLOYED / PACKING UP, AMBUSH, B305): a small slip plate on the Q / E block's top edge, centred (the hint's style: accent
## font on the slip), so it reads as part of the HUD and never as a label of the world under it (a depot ring's name). Returns its height (0 = none).
func _draw_tag() -> float:
	if _ambush_text == "":
		return 0.0
	var amb: Dictionary = _cfg["ambush"]
	var fs := int(amb["size"])
	var w := text_w("accent", _ambush_text, fs) + 2.0 * float(amb["pad_x_px"])
	var h := float(fs) + 2.0 * float(amb["pad_y_px"])
	var r := tag_rect(_lay["qe"], Vector2(w, h), float(amb["gap_px"]))
	box(self, "slip", r)
	put_centred(self, "accent", r, _ambush_text, fs, skin.color("slip_text"))
	return h + float(amb["gap_px"])


## Status icons centred above the Q / E block (circle, glyph, a ring for the time left, seconds under), the state tag between them and the block ([method _draw_tag]), the refusal flash above its slot.
func _draw_status_row() -> void:
	var row: Dictionary = _cfg["status_row"]
	var qe: Rect2 = _lay["qe"]
	var d := float(row["icon_px"])
	var gap := float(row["gap_px"])
	var tag_h := _draw_tag()   # the DEPLOYED / AMBUSH tab sits on the block's top edge; the icons stand above it
	var top := qe.position.y - float(row["above_px"]) - (tag_h + float(row["font_size"]) if tag_h > 0.0 else 0.0)   # (the seconds under an icon clear the tag)
	var n := _status.size()
	var cy := top - d * 0.5
	if n > 0:
		var total := d * float(n) + gap * float(n - 1)
		var x := qe.position.x + (qe.size.x - total) * 0.5 + d * 0.5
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
	for slot: String in _flash:
		var f: Dictionary = _flash[slot]
		var r: Rect2 = _lay["q" if slot == "Q" else "e"]
		var t := 1.0 - clampf(float(f["ttl"]) / float(_ui["flash_s"]), 0.0, 1.0)
		var fl: Dictionary = _cfg["flash"]
		var col := faded(skin.color("warning"), clampf(float(f["ttl"]) / float(_ui["flash_s"]) * 2.0, 0.0, 1.0))
		put_halo(self, "label", Vector2(r.position.x - 80.0, qe.position.y - float(fl["above_px"]) - float(fl["rise_px"]) * t),
				str(f["text"]).to_upper(), int(fl["size"]), col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x + 160.0, 3)
