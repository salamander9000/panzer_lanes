class_name ShopPanel
extends PanelContainer
## The HQ shop of match mode (`hud.json` `shop`; B opens it inside the shop radius, the duel closes it on Esc / B / leaving the radius /
## death). Three tabs, all read from the sim's own offer lists, so a greyed button always says the sim's reason in words:
## - **Tanks**: the tier (rows 0-5) x role (columns) grid of [Shop.tank_grid]; the active tank is marked, owned ones switch for free,
##   buyable ones are gold, the others grey with "unlocks in m:ss", "role full", "need N more", "later" ...; an owned tank you do not sit in
##   has a small sell button under it (its `sell_value`; a second click within `sell.confirm_s` confirms).
## - **Upgrades**: the active tank's tree ([Shop.upgrade_offers] through [UpgradeTree]): hull steps, configurations, the guns of the active
##   configuration with their rounds, each with what it changes, its tag, its XP and gold cost and its state; then kits (incl. "No kit") and
##   engines of the old path. A click buys, an owned one is fitted / loaded for free.
## - **Items**: the items for sale in groups ([ShopModel.item_sections]: one row per recipe `part + part -> kit -> II`, the plain parts, upgrade chains,
##   consumables; every cell shows name, effect in numbers, the price this tank pays now and the state) and the inventory of six slots with
##   sell buttons ([Shop.item_offers], [Shop.inventory]). A click buys / sells.
## A click only emits [signal action_requested]; the duel puts it into the next tick's [TankCommand]. The panel owns no rules: states come
## from [ShopModel.offer_state] of the offer's `reason`. Controls are built once and updated in place (a rebuild between press and release
## would lose the click); the Upgrades tab is rebuilt only when its list of ids changes (another family / configuration).

## A button was pressed: the shop action to send (`TankCommand.shop_action`, `shop_kind`, `shop_id`, `shop_slot`).
signal action_requested(action: String, kind: String, id: String, slot: int)
## The close button was pressed.
signal close_requested

var _db: DataDB = null
var _cfg: Dictionary = {}
var _menu: Dictionary = {}
var _colors: Dictionary = {}
var _boxes: Dictionary = {}          # look state -> {style name -> StyleBoxFlat}
var _match: Match = null
var _own_id: int = 0
var _gold: Label = Label.new()
var _tab_buttons: Array[Button] = []
var _tab_pages: Array[Control] = []
var _tier_labels: Array[Label] = []
var _tank_buttons: Dictionary = {}   # family id -> Button
var _up_page: VBoxContainer = VBoxContainer.new()
var _up_key: String = ""             # what the Upgrades tab was built for
var _up_buttons: Dictionary = {}     # "kind|id" -> Button (kits and engines of the old path)
var _tree_rows: Dictionary = {}      # row key -> {button, name, numbers, tag, xp, gold, state} (the tree rows of the Upgrades tab)
var _tree_send: Dictionary = {}      # row key -> {action, kind, id}: what a click sends NOW (read at the click, an owned gun changes its action)
var _tree_xp: Label = null           # the "Tank XP 45" header of the Upgrades tab
var _sell_buttons: Dictionary = {}   # family id -> the small sell Button under its tank button
var _sell_pending: String = ""       # the family whose sale waits for its confirming click
var _sell_age: float = 0.0
var _item_page: VBoxContainer = VBoxContainer.new()
var _item_rows: Dictionary = {}      # item id -> Array of cells {button, name, effect, foot} (one per place the id shows)
var _inv_rows: Array[Dictionary] = []   # per slot a cell {button, name, effect, foot}
var _acc: float = 0.0
var _dirty: bool = true


## [param db] gives gun / kit / engine names; [param hud_cfg] = `hud.json` (`shop`, `menu`).
func setup(db: DataDB, hud_cfg: Dictionary) -> void:
	_db = db
	_cfg = hud_cfg["shop"]
	_menu = hud_cfg["menu"]
	_colors = _cfg["colors"]
	theme = UiTheme.build(_menu)
	theme.default_font_size = int(_cfg["font_size"])
	for state: String in [ShopModel.ACTIVE, ShopModel.OWNED, ShopModel.BUYABLE, ShopModel.LOCKED, ShopModel.PLANNED]:
		var c: Dictionary = _colors[state]
		var set: Dictionary = {}
		for style: String in ["normal", "pressed", "disabled", "focus", "hover"]:
			var sb := UiTheme.box(_menu, ViewUtil.color(c["hover" if style == "hover" else "bg"]))
			sb.border_color = ViewUtil.color(c["border"])
			set[style] = sb
		_boxes[state] = set
	add_theme_stylebox_override("panel", UiTheme.panel_box(_menu))
	var w := float(_cfg["width_px"])
	var h := float(_cfg["height_px"])
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = float(_cfg["y_frac"])
	anchor_bottom = float(_cfg["y_frac"])
	offset_left = -w * 0.5
	offset_right = w * 0.5
	offset_top = -h * 0.5
	offset_bottom = h * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(_cfg["pad_px"]))
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.text = str(_cfg["title"])
	title.add_theme_font_size_override("font_size", int(_cfg["title_size"]))
	head.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_gold.add_theme_font_size_override("font_size", int(_cfg["gold_size"]))
	_gold.add_theme_color_override("font_color", ViewUtil.color(_cfg["gold_color"]))
	head.add_child(_gold)
	var close := _button("X", Vector2(44, 36))
	close.pressed.connect(func() -> void: close_requested.emit())
	head.add_child(close)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	var names: Array = _cfg["tab_names"]
	for i in names.size():
		var tb := _button(str(names[i]), Vector2(150, float(_cfg["tab_height_px"])))
		tb.toggle_mode = true
		tb.pressed.connect(func() -> void: select_tab(i))
		tabs.add_child(tb)
		_tab_buttons.append(tb)
	var pages := Control.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(pages)
	var tank_page := VBoxContainer.new()
	_up_page.add_theme_constant_override("separation", 6)
	_item_page.add_theme_constant_override("separation", 6)
	for p: Control in [tank_page, _up_page, _item_page]:
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		pages.add_child(p)
		_tab_pages.append(p)
	_wrap_upgrades_scroll(pages)
	var hint := Label.new()
	hint.text = str(_cfg["hint"])
	hint.add_theme_font_size_override("font_size", int(_cfg["small_size"]))
	hint.add_theme_color_override("font_color", ViewUtil.color(_colors["dim_color"]))
	box.add_child(hint)
	select_tab(0)


## Binds to a new match; builds the tank grid for the own side. The panel starts closed.
func bind(p_match: Match, own_id: int) -> void:
	_match = p_match
	_own_id = own_id
	visible = false
	_up_key = ""
	_sell_pending = ""
	_dirty = true
	_clear_page_cache()
	_rebuild_tanks_page()
	_rebuild_items_page()


func unbind() -> void:
	_match = null
	_sell_pending = ""
	visible = false


## True while the shop is open.
func is_open() -> bool:
	return visible


func open() -> void:
	if _match == null:
		return
	visible = true
	_dirty = true
	_refresh_now()


func close() -> void:
	_sell_pending = ""
	visible = false


## Shows tab [param index] (0 Tanks, 1 Upgrades, 2 Items).
func select_tab(index: int) -> void:
	_sell_pending = ""
	for i in _tab_pages.size():
		_tab_pages[i].visible = i == index
		_tab_buttons[i].set_pressed_no_signal(i == index)
		_apply(_tab_buttons[i], ShopModel.ACTIVE if i == index else ShopModel.OWNED, str((_cfg["tab_names"] as Array)[i]), "", true)
	_dirty = true


## Something changed in the sim state the panel shows (a purchase, a refusal): update at the next frame.
func mark_dirty() -> void:
	_dirty = true


func _process(delta: float) -> void:
	if not visible or _match == null:
		return
	_acc += delta
	if _sell_pending != "":
		_sell_age += delta
		if _sell_age >= float((_cfg["sell"] as Dictionary)["confirm_s"]):
			_sell_pending = ""   # the confirm step runs out: back to "Sell"
			_dirty = true
	if _dirty or _acc >= 0.2:
		_refresh_now()


# --- building ---------------------------------------------------------------------------------------------------

func _button(text: String, min_size: Vector2, font_size: int = -1) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE   # keys (WASD, B, Esc, 1-6) keep going to the game
	b.clip_text = true
	b.custom_minimum_size = min_size
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_size > 0:
		b.add_theme_font_size_override("font_size", font_size)
	return b


func _clear_page_cache() -> void:
	_tank_buttons.clear()
	_sell_buttons.clear()
	_tier_labels.clear()


func _rebuild_tanks_page() -> void:
	var page := _tab_pages[0] as VBoxContainer
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()
	_clear_page_cache()
	_build_tanks_page(page)


func _build_tanks_page(page: VBoxContainer) -> void:
	if _match == null:
		return
	var state := _match.state
	var own := state.tanks[_own_id]
	var rows := ShopModel.grid_rows(Shop.tank_grid(state, _db, own), Shop.ROLES)
	var grid := GridContainer.new()
	grid.columns = Shop.ROLES.size() + 1
	grid.add_theme_constant_override("h_separation", int(_cfg["cell_gap_px"]))
	grid.add_theme_constant_override("v_separation", int(_cfg["row_gap_px"]))
	page.add_child(grid)
	var role_names: Dictionary = _cfg["role_names"]
	grid.add_child(Control.new())
	for role in Shop.ROLES:
		var l := Label.new()
		l.text = str(role_names.get(role, role))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", ViewUtil.color(_colors["head_color"]))
		grid.add_child(l)
	var cell_size := Vector2(float(_cfg["cell_w_px"]), float(_cfg["cell_h_px"]))
	for row in rows:
		var tl := Label.new()
		tl.custom_minimum_size = Vector2(float(_cfg["tier_col_px"]), cell_size.y)
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tl.add_theme_font_size_override("font_size", int(_cfg["tier_size"]))
		tl.add_theme_color_override("font_color", ViewUtil.color(_colors["tier_color"]))
		grid.add_child(tl)
		_tier_labels.append(tl)
		for cell: Dictionary in row["cells"]:
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", 4)
			v.custom_minimum_size = Vector2(cell_size.x, 0.0)
			grid.add_child(v)
			for o: Dictionary in cell["offers"]:
				var b := _button("", cell_size, int(_cfg["small_size"]))
				var family := str(o["family"])
				b.pressed.connect(func() -> void: _on_tank_pressed(family))
				v.add_child(b)
				_tank_buttons[family] = b
				var sell: Dictionary = _cfg["sell"]
				var sb := _button("", Vector2(cell_size.x, float(sell["h_px"])), int(sell["size"]))
				sb.visible = false   # only an owned tank you do not sit in (_update_sell)
				sb.pressed.connect(func() -> void: _on_sell_pressed(family))
				v.add_child(sb)
				_sell_buttons[family] = sb


func _rebuild_items_page() -> void:
	for c in _item_page.get_children():
		_item_page.remove_child(c)
		c.queue_free()
	_item_rows.clear()
	_inv_rows.clear()
	if _match == null or _match.state.economy == null:
		return
	var icfg: Dictionary = _cfg["items"]
	var scroll := ScrollContainer.new()   # a safety net: the groups are laid out to fit the panel, a long list would scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_item_page.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", int(icfg["row_gap_px"]))
	scroll.add_child(body)
	var offers := Shop.item_offers(_match.state, _db, _match.state.tanks[_own_id])
	var by_id: Dictionary = {}
	for o in offers:
		by_id[str(o["id"])] = o
	var heads: Dictionary = icfg["sections"]
	var inline_ids: Array = icfg["inline"]
	var shared: HBoxContainer = null
	for sec in ShopModel.item_sections(offers, icfg):
		var sid := str(sec["id"])
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", int(icfg["row_gap_px"]))
		column.add_child(_heading(str(heads.get(sid, sid))))
		for row: Array in sec["rows"]:
			column.add_child(_item_row(row, by_id, sid == "consumables"))
		if inline_ids.has(sid):
			if shared == null:
				shared = HBoxContainer.new()
				shared.add_theme_constant_override("separation", int(icfg["section_gap_px"]))
				body.add_child(shared)
			shared.add_child(column)
		else:
			body.add_child(column)
	body.add_child(_heading(str((_cfg["sections"] as Dictionary)["inventory"])))
	var slots := _match.state.tanks[_own_id].econ.slot_item.size() if _match.state.tanks[_own_id].econ != null else 0
	var inv_row := HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", int(icfg["gap_px"]))
	body.add_child(inv_row)
	for slot in slots:
		var s := slot
		var cell := _item_cell(float(icfg["cell_w_px"]), func() -> void: action_requested.emit("sell_item", "", "", s))
		inv_row.add_child(cell["button"])
		_inv_rows.append(cell)


## One row of an Items group: the item cells and the signs between them ([ShopModel.item_sections]); a consumable cell is wider (its text is long).
func _item_row(row: Array, by_id: Dictionary, wide: bool) -> HBoxContainer:
	var icfg: Dictionary = _cfg["items"]
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", int(icfg["gap_px"]))
	for c: Dictionary in row:
		if c.has("op"):
			var op := Label.new()
			op.text = str((icfg["ops"] as Dictionary).get(c["op"], ""))
			op.custom_minimum_size = Vector2(float(icfg["op_w_px"]), 0.0)
			op.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			op.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			op.add_theme_color_override("font_color", ViewUtil.color(_colors["head_color"]))
			box.add_child(op)
			continue
		var id := str(c["id"])
		if not by_id.has(id):
			continue
		var cell := _item_cell(float(icfg["wide_w_px" if wide else "cell_w_px"]), func() -> void: action_requested.emit("buy_item", "", id, -1))
		box.add_child(cell["button"])
		if not _item_rows.has(id):
			_item_rows[id] = []
		(_item_rows[id] as Array).append(cell)
	return box


## A clickable cell: a button with three text lines (name, effect, footer) laid over it, so one click anywhere buys / sells. `{button, name, effect, foot}`.
func _item_cell(width: float, on_press: Callable) -> Dictionary:
	var icfg: Dictionary = _cfg["items"]
	var b := _button("", Vector2(width, float(icfg["cell_h_px"])))
	b.pressed.connect(on_press)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, int(icfg["pad_px"]))
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(icfg["pad_px"]) / 2)
	b.add_child(margin)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	margin.add_child(lines)
	var name_l := _cell_label(int(icfg["name_size"]))
	var effect := _cell_label(int(icfg["text_size"]))
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.max_lines_visible = 2
	effect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var foot := _cell_label(int(icfg["text_size"]))
	lines.add_child(name_l)
	lines.add_child(effect)
	lines.add_child(foot)
	return {"button": b, "name": name_l, "effect": effect, "foot": foot}


func _cell_label(font_size: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	l.add_theme_font_size_override("font_size", font_size)
	return l


## Fills [param cell] ([method _item_cell]) with three lines and the look of [param look_state]; [param clickable] false greys it out of the click.
func _apply_cell(cell: Dictionary, look_state: String, title: String, effect: String, foot: String, tip: String, clickable: bool) -> void:
	_apply(cell["button"], look_state, "", tip, clickable)
	var font := ViewUtil.color(((_colors[look_state]) as Dictionary)["font"])
	(cell["name"] as Label).text = title
	(cell["effect"] as Label).text = effect
	(cell["foot"] as Label).text = foot
	(cell["name"] as Label).add_theme_color_override("font_color", font)
	(cell["effect"] as Label).add_theme_color_override("font_color", font.darkened(0.12))
	(cell["foot"] as Label).add_theme_color_override("font_color", font)


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", ViewUtil.color(_colors["head_color"]))
	return l


# --- updating ---------------------------------------------------------------------------------------------------

func _refresh_now() -> void:
	_acc = 0.0
	_dirty = false
	if _match == null:
		return
	var state := _match.state
	var own := state.tanks[_own_id]
	if own.econ == null:
		return
	_gold.text = str(_cfg["gold_text"]) % own.econ.gold
	if _tab_pages[0].visible:
		_update_tanks(state, own)
	elif _tab_pages[1].visible:
		_update_upgrades(state, own)
	else:
		_update_items(state, own)


## Look [param b] like [param look_state]; [param clickable] false greys it out of the click (the sim's reason is in its text).
func _apply(b: Button, look_state: String, text: String, tip: String, clickable: bool) -> void:
	b.text = text
	b.tooltip_text = tip
	b.disabled = not clickable
	if str(b.get_meta("look", "")) == look_state:
		return
	b.set_meta("look", look_state)
	var set: Dictionary = _boxes[look_state]
	for style: String in set:
		b.add_theme_stylebox_override(style, set[style])
	var font := ViewUtil.color((_colors[look_state] as Dictionary)["font"])
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(key, font)


func _on_tank_pressed(family: String) -> void:
	_sell_pending = ""
	var o := _tank_offer(family)
	if not o.is_empty():
		action_requested.emit(str(o["action"]), "", family, -1)


## The sell button of [param family]: the first click asks for a confirmation (`sell.confirm`), the second within `sell.confirm_s` sends `sell_tank`.
## The sim's `sell_reason` has the last word (the button is greyed with it when the sim refuses).
func _on_sell_pressed(family: String) -> void:
	var o := _tank_offer(family)
	if o.is_empty() or not bool(o["owned"]) or str(o["sell_reason"]) != "":
		_sell_pending = ""
		return
	if _sell_pending == family:
		_sell_pending = ""
		action_requested.emit("sell_tank", "", family, -1)
	else:
		_sell_pending = family
		_sell_age = 0.0
	_dirty = true


## Look of the sell button under tank offer [param o] (hidden unless it is owned and not the one you sit in).
func _update_sell(o: Dictionary) -> void:
	var family := str(o["family"])
	var sb: Button = _sell_buttons.get(family)
	if sb == null:
		return
	var sell: Dictionary = _cfg["sell"]
	var reason := str(o.get("sell_reason", "unknown"))
	var shown := bool(o["owned"]) and not bool(o["active"]) and reason != "unknown"
	sb.visible = shown
	if not shown:
		return
	var value := int(o["sell_value"])
	if reason != "":
		if _sell_pending == family:
			_sell_pending = ""
		_apply(sb, ShopModel.LOCKED, str(sell["refused"]) % ShopModel.reason_text(reason, _cfg["reasons"]), "", false)
	elif _sell_pending == family:
		_apply(sb, ShopModel.BUYABLE, str(sell["confirm"]) % value, str(sell["confirm_tip"]), true)
	else:
		_apply(sb, ShopModel.OWNED, str(sell["button"]) % value, str(sell["tip"]) % value, true)


func _tank_offer(family: String) -> Dictionary:
	for o in Shop.tank_offers(_match.state, _db, _match.state.tanks[_own_id]):
		if o["family"] == family:
			return o
	return {}


func _update_tanks(state: MatchState, own: TankState) -> void:
	var gold := own.econ.gold
	var lines: Dictionary = _cfg["lines"]
	var reasons: Dictionary = _cfg["reasons"]
	var first_unlock: Dictionary = {}
	for offer in Shop.tank_offers(state, _db, own):
		var o := ShopModel.with_refusal(offer, Abilities.shop_refusal(own, str(offer["action"])))   # a deployed gun can't change tank
		var b: Button = _tank_buttons.get(str(o["family"]))
		if b == null:
			continue
		var st := ShopModel.offer_state(o)
		var line := ShopModel.line_for(o, gold, lines, reasons)
		var tip := "%s - tier %d, %s" % [o["name"], int(o["tier"]), o["role"]]
		_apply(b, st, "%s\n%s" % [o["name"], line], tip, st == ShopModel.OWNED or st == ShopModel.BUYABLE)
		_update_sell(o)
		if not first_unlock.has(int(o["tier"])):
			first_unlock[int(o["tier"])] = float(o["unlock_in_s"])
	for tier in _tier_labels.size():
		if not state.economy.tier_timers:
			_tier_labels[tier].text = "Tier %d" % tier   # no tier timers (ADR 0050): no "open" / countdown line
			continue
		var left := float(first_unlock.get(tier, Economy.tier_unlock_in_s(state, tier)))
		_tier_labels[tier].text = "Tier %d\n%s" % [tier, ("open" if left <= 0.0 else str(reasons["tier_locked"]) % ShopModel.mmss(left))]


## The Upgrades tab goes into a scroll box (a tree can be taller than the panel): [member _up_page] moves into it and the box takes its
## place as page 1.
func _wrap_upgrades_scroll(pages: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.remove_child(_up_page)
	_up_page.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_up_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_up_page)
	pages.add_child(scroll)
	_tab_pages[1] = scroll


## What the Upgrades tab was built for: the tank, its tree rows and the kits / engines of the old path (a rebuild only when this changes).
func _upgrade_key(offers: Dictionary, tree: Array[Dictionary]) -> String:
	var parts := PackedStringArray([str(offers["family"]), str(offers["configuration"])])
	for r in tree:
		parts.append(str(r["key"]))
	for kind in ["kits", "engines"]:
		for o: Dictionary in offers[kind]:
			parts.append("%s:%s" % [o["kind"], o["id"]])
	return "|".join(parts)


func _update_upgrades(state: MatchState, own: TankState) -> void:
	var offers := Shop.upgrade_offers(state, _db, own)
	var gold := own.econ.gold
	# a deployed gun can't change guns or configurations: the artillery refusal shows as the reason (the sim refuses it all the same)
	for kind in ["configurations", "guns", "kits", "engines"]:
		var shown: Array = []
		for offer: Dictionary in offers[kind]:
			shown.append(ShopModel.with_refusal(offer, Abilities.shop_refusal(own, str(offer["action"]), str(offer["kind"]))))
		offers[kind] = shown
	var tree := UpgradeTree.rows(offers, _db, _cfg, _match.rules, gold)
	var key := _upgrade_key(offers, tree)
	if key != _up_key:
		_up_key = key
		_build_upgrades(offers, tree)
	for row in tree:
		_update_tree_row(row)
	for kind in ["kits", "engines"]:
		for o: Dictionary in offers[kind]:
			var b: Button = _up_buttons.get("%s|%s" % [o["kind"], o["id"]])
			if b == null:
				continue
			var st := ShopModel.offer_state(o)
			var ctx := {"requires_name": _requires_name(str(o["requires"]))}
			var line := ShopModel.line_for(o, gold, _cfg["lines"], _cfg["reasons"], ctx)
			_apply(b, st, "%s\n%s" % [o["name"], line], _upgrade_tip(o), st == ShopModel.OWNED or st == ShopModel.BUYABLE)


## Name of the gun or engine an upgrade `requires` (the id when unknown).
func _requires_name(id: String) -> String:
	if id == "":
		return str((_cfg["texts"] as Dictionary)["requires_fallback"])
	if _db.has_gun(id):
		return str(_db.gun(id).get("name", id))
	if _db.has_engine(id):
		return str(_db.engine(id).get("name", id))
	return id


## The one-line description of an upgrade for its tooltip (the sandbox's readout texts, all numbers from data).
func _upgrade_tip(o: Dictionary) -> String:
	match str(o["kind"]):
		"gun":
			return SandboxSettings.gun_line(_db, str(o["id"]))
		"kit":
			return SandboxSettings.kit_line(_db, str(o["id"]))
		"engine":
			return SandboxSettings.engine_line(_db, str(o["id"]))
	return "%s (%s)" % [o["name"], o.get("role", "")]


func _build_upgrades(offers: Dictionary, tree: Array[Dictionary]) -> void:
	for c in _up_page.get_children():
		_up_page.remove_child(c)
		c.queue_free()
	_up_buttons.clear()
	_tree_rows.clear()
	_tree_send.clear()
	_tree_xp = null
	var sec: Dictionary = _cfg["sections"]
	var size := Vector2(float(_cfg["button_w_px"]), float(_cfg["button_h_px"]))
	var t: Dictionary = _cfg["tree"]
	_up_page.add_theme_constant_override("separation", int(t["row_gap_px"]))
	for row in tree:
		match str(row["kind"]):
			"xp":
				var head := HBoxContainer.new()
				head.add_theme_constant_override("separation", int(t["xp_head_gap_px"]))
				_up_page.add_child(head)
				_tree_xp = Label.new()
				_tree_xp.add_theme_font_size_override("font_size", int(t["xp_head_size"]))
				_tree_xp.add_theme_color_override("font_color", ViewUtil.color(t["xp_ok_color"]))
				head.add_child(_tree_xp)
				var hint := Label.new()
				hint.text = str(t["tank_xp_hint"])
				hint.add_theme_font_size_override("font_size", int(_cfg["small_size"]))
				hint.add_theme_color_override("font_color", ViewUtil.color(t["dim_color"]))
				head.add_child(hint)
			"head":
				_up_page.add_child(_heading(str(row["text"])))
			_:
				_build_tree_row(row)
	for pair: Array in [["kits", "kit"], ["engines", "engine"]]:
		var list: Array = offers[pair[0]]
		if not _has_choices(list):
			continue   # a family without kits (or engines): no "Kit" heading and no lone "No kit" button
		_up_page.add_child(_heading(str(sec[pair[1]])))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", int(_cfg["cell_gap_px"]))
		flow.add_theme_constant_override("v_separation", int(_cfg["cell_gap_px"]))
		_up_page.add_child(flow)
		for o: Dictionary in list:
			var b := _button("", size)
			var action := str(o["action"])
			var kind := str(o["kind"])
			var id := str(o["id"])
			b.pressed.connect(func() -> void: action_requested.emit(action, kind, id, -1))
			flow.add_child(b)
			_up_buttons["%s|%s" % [kind, id]] = b


## True when [param list] (kit / engine offers) has an entry besides the "no kit" one (`id` "").
static func _has_choices(list: Array) -> bool:
	for o: Dictionary in list:
		if str(o["id"]) != "":
			return true
	return false


## One tree row: a button over the whole row (its look is the state colour) with the labels laid out in columns on it.
func _build_tree_row(row: Dictionary) -> void:
	var t: Dictionary = _cfg["tree"]
	var b := _button("", Vector2(0.0, float(t["row_h_px"])))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", int(t["col_gap_px"]))
	b.add_child(hb)
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = float(t["pad_px"])
	hb.offset_right = -float(t["pad_px"])
	var depth := int(row["depth"])
	var indent := float(t["indent_px"]) * float(depth)
	if depth > 0:
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(indent, 0.0)
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(sp)
	var cols: Array[Label] = []
	for spec: Array in [["name", float(t["name_w_px"]) - indent, int(t["name_size"])], ["numbers", float(t["numbers_w_px"]), int(t["numbers_size"])],
			["tag", float(t["tag_w_px"]), int(t["tag_size"])], ["xp", float(t["xp_w_px"]), int(t["cost_size"])],
			["gold", float(t["gold_w_px"]), int(t["cost_size"])], ["state", float(t["state_w_px"]), int(t["state_size"])]]:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.custom_minimum_size = Vector2(float(spec[1]), 0.0)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.add_theme_font_size_override("font_size", int(spec[2]))
		if spec[0] == "name":
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif spec[0] == "state":
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif spec[0] == "xp" or spec[0] == "gold":
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hb.add_child(l)
		cols.append(l)
	var key := str(row["key"])
	b.pressed.connect(func() -> void:
		var send: Dictionary = _tree_send.get(key, {})
		if not send.is_empty() and bool(send["clickable"]):
			action_requested.emit(str(send["action"]), str(send["kind"]), str(send["id"]), -1))
	_up_page.add_child(b)
	_tree_rows[key] = {"button": b, "name": cols[0], "numbers": cols[1], "tag": cols[2], "xp": cols[3], "gold": cols[4], "state": cols[5]}


## Puts the values of [param row] ([UpgradeTree.rows]) on its controls.
func _update_tree_row(row: Dictionary) -> void:
	if not _tree_rows.has(str(row["key"])):
		if str(row["kind"]) == "xp" and _tree_xp != null:
			_tree_xp.text = str(row["text"])
		return
	var t: Dictionary = _cfg["tree"]
	var c: Dictionary = _tree_rows[str(row["key"])]
	var look := str(row["look"])
	var font := ViewUtil.color((_colors[look] as Dictionary)["font"])
	var dim := ViewUtil.color(t["dim_color"])
	_tree_send[str(row["key"])] = {"action": row["action"], "kind": row["send_kind"], "id": row["send_id"], "clickable": row["clickable"]}
	_apply(c["button"], look, "", str(row["tip"]), bool(row["clickable"]))
	var texts := {"name": row["name"], "numbers": row["numbers"], "tag": row["tag"], "xp": row["xp_text"], "gold": row["gold_text"], "state": row["state_text"]}
	var colors := {"name": font, "numbers": font if look != ShopModel.LOCKED else dim, "tag": dim,
			"xp": ViewUtil.color(t["xp_ok_color" if bool(row["xp_ok"]) else "xp_short_color"]),
			"gold": ViewUtil.color(t["gold_ok_color" if bool(row["gold_ok"]) else "gold_short_color"]), "state": font}
	for k: String in texts:
		var l := c[k] as Label
		l.text = str(texts[k])
		l.add_theme_color_override("font_color", colors[k])


func _update_items(state: MatchState, own: TankState) -> void:
	var gold := own.econ.gold
	var icfg: Dictionary = _cfg["items"]
	var texts: Dictionary = _cfg["texts"]
	var itexts: Dictionary = icfg["texts"]
	var inv := Shop.inventory(state, own)
	for o in Shop.item_offers(state, _db, own):
		var cells: Array = _item_rows.get(str(o["id"]), [])
		if cells.is_empty():
			continue
		var st := ShopModel.item_state(o)
		var effect := ShopModel.effect_text(o["stats"], icfg) if not (o["stats"] as Dictionary).is_empty() else str(o["line"])
		var foot := ShopModel.item_line(o, gold, itexts, _cfg["reasons"], inv)
		var tip := ShopModel.item_tip(o, itexts, inv)
		for cell: Dictionary in cells:
			_apply_cell(cell, ShopModel.item_look(st), str(o["name"]), effect, foot, tip, st == ShopModel.BUYABLE)
	for i in _inv_rows.size():
		var e: Dictionary = inv[i] if i < inv.size() else {"item": "", "count": 0, "name": "", "sell_value": 0, "stats": {}}
		var cell: Dictionary = _inv_rows[i]
		if str(e["item"]) == "":
			_apply_cell(cell, ShopModel.LOCKED, str(texts["empty_slot"]) % (i + 1), "", "-", "", false)
			continue
		var stats: Dictionary = e["stats"]
		var effect := ShopModel.effect_text(stats, icfg) if not stats.is_empty() else str(state.economy.item(str(e["item"])).line)
		var title := str(texts["slot_line"]) % [i + 1, e["name"], int(e["count"])] if int(e["count"]) > 1 else "[%d] %s" % [i + 1, e["name"]]
		_apply_cell(cell, ShopModel.OWNED, title, effect, str(texts["sell"]) % int(e["sell_value"]), effect, true)
