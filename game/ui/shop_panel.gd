class_name ShopPanel
extends PanelContainer
## The match shop (`hud.json` `shop`, ADR 0058): a **drawer on the right edge**. B opens it anywhere (Esc / B / X close it; the duel closes it when the own
## tank dies). At the HQ ([Shop.in_range]) it buys; away from it the drawer is **view only**: a stamp on top, every action greyed, the rows coloured by
## what the sim answers "as if at the HQ" ([Shop.check] with `remote`: a gold frame = you could buy this there now, grey with "need N more" otherwise). The
## mode follows the tank live (no closing when it leaves the radius). The world to the left of the drawer stays live (the duel keeps the aim and the fire there).
## Three tabs, all read from the sim's own offer lists:
## - **Tanks**: a ledger by tier ([Shop.tank_offers]): role, price / state, a state chip (Switch / Buy / Driving); an owned tank you do not sit in has a small
##   sell button under it (its `sell_value`; a second click within `sell.confirm_s` confirms).
## - **Upgrades**: the active tank's list ([Shop.upgrade_offers] through [UpgradeTree]): hull steps, configurations, the guns of the active configuration with
##   their rounds indented; every row shows what it changes **against what is fitted / loaded now** (green better, red worse).
## - **Items**: the items for sale as ledger cells in groups ([ShopModel.item_sections]: a recipe is the kit, its two parts, the upgraded kit; plain parts,
##   upgrade chains, consumables) and the inventory of six slots with sell ([Shop.item_offers], [Shop.inventory]).
## A refused row explains itself (B288): hovering it, or clicking it (which outlines it), writes the sim's reason and what is missing in the footer
## ([ShopModel.refusal]). On an ultrawide window the drawer widens by a detail column (the selected row, the fitted build).
## A click on an actionable row only emits [signal action_requested]; the duel puts it into the next tick's [TankCommand]. The panel owns no rules: states come
## from [ShopModel.offer_state] of the offer's `reason`. Controls are built once and updated in place (a rebuild between press and release
## would lose the click); the Upgrades tab is rebuilt only when its list of ids changes (another family / configuration).

## A button was pressed: the shop action to send (`TankCommand.shop_action`, `shop_kind`, `shop_id`, `shop_slot`).
signal action_requested(action: String, kind: String, id: String, slot: int)
## The close button was pressed.
signal close_requested

## The look of the row you clicked that the sim refuses (an outline in `colors.refused`).
const REFUSED: String = "refused"
const _LOOKS: Array[String] = [ShopModel.ACTIVE, ShopModel.OWNED, ShopModel.BUYABLE, ShopModel.LOCKED, ShopModel.PLANNED, REFUSED]

var _db: DataDB = null
var _cfg: Dictionary = {}
var _menu: Dictionary = {}
var _colors: Dictionary = {}
var _skin: HudSkin = null
var _boxes: Dictionary = {}          # look state -> {style name -> StyleBoxFlat}
var _match: Match = null
var _own_id: int = 0
var _at_hq: bool = true              # the own tank is inside the shop radius (else the drawer is view only)
var _hq_m: float = INF
var _wide: bool = false
var _gold: Label = Label.new()
var _xp: Label = Label.new()
var _tank_name: Label = Label.new()
var _where: Label = Label.new()
var _stamp: PanelContainer = PanelContainer.new()
var _stamp_text: Label = Label.new()
var _stamp_dist: Label = Label.new()
var _tab_buttons: Array[Button] = []
var _tab_pages: Array[Control] = []   # the three scroll boxes
var _tab: int = 0
var _tier_labels: Array[Label] = []   # the tier column of the Tanks ledger, one per tank row
var _tank_page: VBoxContainer = VBoxContainer.new()
var _tank_buttons: Dictionary = {}   # family id -> the row Button
var _tank_rows: Dictionary = {}      # family id -> the row controls {button, name, numbers, role, state, act, ...}
var _up_page: VBoxContainer = VBoxContainer.new()
var _up_key: String = ""             # what the Upgrades tab was built for
var _tree_rows: Dictionary = {}      # row key -> {button, name, numbers, sub, tag, role, xp, gold, state} (the rows of the Upgrades tab)
var _tree_send: Dictionary = {}      # row key -> {action, kind, id, clickable}: what a click sends NOW (read at the click, an owned gun changes its action)
var _tree_xp: Label = null           # the "Tank XP 45" header of the Upgrades tab
var _sell_buttons: Dictionary = {}   # family id -> the small sell Button under its tank row
var _sell_pending: String = ""       # the family whose sale waits for its confirming click
var _sell_age: float = 0.0
var _item_page: VBoxContainer = VBoxContainer.new()
var _item_rows: Dictionary = {}      # item id -> Array of cells {button, name, effect, foot, act, key} (one per place the id shows)
var _inv_rows: Array[Dictionary] = []   # per slot a cell
var _meta: Dictionary = {}           # row key -> {name, look, refusal, tag, numbers, xp, fee} of the rows of the shown tab (footer and detail)
var _hover_key: String = ""
var _pin_key: String = ""            # the refused row you clicked (outlined, its reason stays in the footer)
var _sel_key: String = ""            # the row the detail column shows when nothing is hovered
var _foot_tag: Label = Label.new()
var _foot_name: Label = Label.new()
var _foot_reason: Label = Label.new()
var _foot_detail: Label = Label.new()
var _foot_hint: Label = Label.new()
var _foot_rest: Control = Control.new()   # takes the rest of the footer line after a refusal
var _detail: VBoxContainer = VBoxContainer.new()
var _detail_title: Label = Label.new()
var _detail_chips: Label = Label.new()
var _detail_numbers: RichTextLabel = RichTextLabel.new()
var _detail_xp: Label = Label.new()
var _detail_fee: Label = Label.new()
var _detail_verdict: Label = Label.new()
var _detail_build: Label = Label.new()
var _acc: float = 0.0
var _dirty: bool = true


## [param db] gives gun names; [param hud_cfg] = `hud.json` (`shop`, `menu`).
func setup(db: DataDB, hud_cfg: Dictionary) -> void:
	_db = db
	_cfg = hud_cfg["shop"]
	_menu = hud_cfg["menu"]
	_colors = _cfg["colors"]
	_skin = HudSkin.shared()
	theme = UiTheme.build(_menu)
	theme.default_font_size = int(_cfg["font_size"])
	for state in _LOOKS:
		var c: Dictionary = _colors[state]
		var set: Dictionary = {}
		for style: String in ["normal", "pressed", "disabled", "focus", "hover"]:
			var sb := UiTheme.box(_menu, ViewUtil.color(c["hover" if style == "hover" else "bg"]))
			sb.border_color = ViewUtil.color(c["border"])
			sb.content_margin_top = 0.0
			sb.content_margin_bottom = 0.0
			set[style] = sb
		_boxes[state] = set
	add_theme_stylebox_override("panel", UiTheme.panel_box(_menu))
	var d: Dictionary = _cfg["drawer"]
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_top = float(d["top_px"])
	offset_bottom = -float(d["bottom_px"])
	offset_right = -float(d["right_px"])
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_layout(false)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(d["pad_px"]))
	add_child(margin)
	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", int(d["gap_px"]))
	margin.add_child(outer)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", int(d["gap_px"]))
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(main)
	_build_header(main)
	_build_pages(main)
	_build_footer(main)
	_build_detail(outer)
	select_tab(0)


## Binds to a new match; builds the tank ledger for the own side. The panel starts closed.
func bind(p_match: Match, own_id: int) -> void:
	_match = p_match
	_own_id = own_id
	visible = false
	_up_key = ""
	_sell_pending = ""
	_hover_key = ""
	_pin_key = ""
	_sel_key = ""
	_dirty = true
	_rebuild_tanks_page()
	_rebuild_items_page()


func unbind() -> void:
	_match = null
	_sell_pending = ""
	visible = false


## True while the shop is open.
func is_open() -> bool:
	return visible


## True while the drawer is view only (the own tank is outside the shop radius; the mode follows the tank live).
func view_only() -> bool:
	return not _at_hq


## True when the screen point [param p] (viewport px) is over the open drawer (the duel keeps the aim and the fire for the world beside it).
func covers(p: Vector2) -> bool:
	return visible and get_global_rect().has_point(p)


func open() -> void:
	if _match == null:
		return
	visible = true
	_dirty = true
	_fit_width()
	_refresh_now()


func close() -> void:
	_sell_pending = ""
	_hover_key = ""
	_pin_key = ""
	visible = false


## Shows tab [param index] (0 Tanks, 1 Upgrades, 2 Items).
func select_tab(index: int) -> void:
	_sell_pending = ""
	_pin_key = ""
	_hover_key = ""
	_tab = index
	for i in _tab_pages.size():
		_tab_pages[i].visible = i == index
		_tab_buttons[i].set_pressed_no_signal(i == index)
		_apply(_tab_buttons[i], ShopModel.ACTIVE if i == index else ShopModel.OWNED, str((_cfg["tab_names"] as Array)[i]), "", true)
	_dirty = true
	if _match != null and visible:
		_refresh_now()   # (at once: no frame with the rows of the tab before)


## Something changed in the sim state the panel shows (a purchase, a refusal): update at the next frame.
func mark_dirty() -> void:
	_dirty = true


## True when [param b] (a button of the drawer) does something when clicked: its row is allowed by the sim **and** the tank is at the HQ. A greyed one only
## explains itself in the footer.
static func is_actionable(b: Button) -> bool:
	return bool(b.get_meta("actionable", false))


## The footer now: `{shown, name, reason, detail, hint}` (`shown` true = a refusal is written, else the hint line).
func footer() -> Dictionary:
	return {"shown": _foot_tag.visible, "name": _foot_name.text, "reason": _foot_reason.text, "detail": _foot_detail.text, "hint": _foot_hint.text}


func _process(delta: float) -> void:
	if not visible or _match == null:
		return
	_fit_width()
	_acc += delta
	if _sell_pending != "":
		_sell_age += delta
		if _sell_age >= float((_cfg["sell"] as Dictionary)["confirm_s"]):
			_sell_pending = ""   # the confirm step runs out: back to "Sell"
			_dirty = true
	if _dirty or _acc >= 0.2:
		_refresh_now()


# --- layout ------------------------------------------------------------------------------------------------------

## The drawer is wider on an ultrawide window (`drawer.wide_aspect`): the detail column opens beside the list.
func _fit_width() -> void:
	var view := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920.0, 1080.0)
	var wide := view.y > 0.0 and view.x / view.y >= float((_cfg["drawer"] as Dictionary)["wide_aspect"])
	if wide != _wide:
		_layout(wide)


func _layout(wide: bool) -> void:
	_wide = wide
	var d: Dictionary = _cfg["drawer"]
	offset_left = offset_right - float(d["wide_width_px" if wide else "width_px"])
	_detail.visible = wide
	_dirty = true


func _build_header(box: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	var names: Array = _cfg["tab_names"]
	for i in names.size():
		var tb := _button(str(names[i]), Vector2(float(_cfg["tab_w_px"]), float(_cfg["tab_height_px"])))
		tb.toggle_mode = true
		tb.add_theme_font_override("font", _skin.font("label"))
		tb.pressed.connect(func() -> void: select_tab(i))
		head.add_child(tb)
		_tab_buttons.append(tb)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var nf := _skin.number_field()
	for l: Label in [_gold, _xp]:
		l.add_theme_stylebox_override("normal", nf["panel"])
		l.add_theme_font_override("font", nf["font"])
		l.add_theme_font_size_override("font_size", int(_cfg["gold_size"]))
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(0.0, float(_cfg["tab_height_px"]))
		head.add_child(l)
	_gold.add_theme_color_override("font_color", _skin.color("gold"))
	_xp.add_theme_color_override("font_color", ViewUtil.color((_cfg["tree"] as Dictionary)["xp_ok_color"]))
	_xp.tooltip_text = str(_cfg["xp_tip"])
	_xp.mouse_filter = Control.MOUSE_FILTER_PASS
	var close := _button(str(_cfg["close_text"]), Vector2(40.0, float(_cfg["tab_height_px"])))
	close.pressed.connect(func() -> void: close_requested.emit())
	head.add_child(close)
	var title := HBoxContainer.new()
	box.add_child(title)
	_tank_name.add_theme_font_size_override("font_size", int(_cfg["title_size"]))
	_tank_name.clip_text = true
	_tank_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(_tank_name)
	_where.add_theme_font_override("font", _skin.font("label"))
	_where.add_theme_font_size_override("font_size", int(_cfg["head_size"]))
	_where.add_theme_color_override("font_color", ViewUtil.color(_colors["dim_color"]))
	title.add_child(_where)
	var v: Dictionary = _cfg["view_only"]
	var sb := StyleBoxFlat.new()
	sb.bg_color = ViewUtil.color(v["bg"])
	sb.border_color = ViewUtil.color(v["color"])
	sb.set_border_width_all(2)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	_stamp.add_theme_stylebox_override("panel", sb)
	_stamp.visible = false
	box.add_child(_stamp)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 14)
	_stamp.add_child(sh)
	_stamp_text.add_theme_font_override("font", _skin.font("accent"))
	_stamp_text.add_theme_font_size_override("font_size", int(v["stamp_size"]))
	_stamp_text.add_theme_color_override("font_color", ViewUtil.color(v["color"]))
	_stamp_text.text = "%s   %s" % [v["stamp"], v["text"]]
	_stamp_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stamp_text.clip_text = true
	sh.add_child(_stamp_text)
	_stamp_dist.add_theme_font_size_override("font_size", int(v["text_size"]))
	_stamp_dist.add_theme_color_override("font_color", ViewUtil.color(v["color"]))
	sh.add_child(_stamp_dist)


func _build_pages(box: VBoxContainer) -> void:
	var r: Dictionary = _cfg["row"]
	var content: Array[VBoxContainer] = [_tank_page, _up_page, _item_page]
	for page in content:
		page.add_theme_constant_override("separation", int(r["list_gap_px"]))
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.add_child(page)
		box.add_child(scroll)
		_tab_pages.append(scroll)


func _build_footer(box: VBoxContainer) -> void:
	var f: Dictionary = _cfg["footer"]
	box.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size = Vector2(0.0, float(f["h_px"]))
	box.add_child(row)
	_foot_tag.text = str(f["label"])
	_foot_tag.add_theme_font_override("font", _skin.font("label"))
	_foot_tag.add_theme_color_override("font_color", ViewUtil.color(f["label_color"]))
	_foot_name.clip_text = true   # the name gives way (a capped width, [method _set_name]), the reason and what is missing keep their whole text
	_foot_reason.add_theme_color_override("font_color", ViewUtil.color(f["reason_color"]))
	_foot_detail.add_theme_color_override("font_color", ViewUtil.color(f["detail_color"]))
	_foot_hint.add_theme_color_override("font_color", ViewUtil.color(f["detail_color"]))
	_foot_hint.clip_text = true
	_foot_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for l: Label in [_foot_tag, _foot_name, _foot_reason, _foot_detail, _foot_hint]:
		l.add_theme_font_size_override("font_size", int(f["size"]))
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
	_foot_rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_foot_rest)
	_show_footer("")


func _build_detail(outer: HBoxContainer) -> void:
	var dc: Dictionary = _cfg["detail"]
	var line := int(dc["line_size"])
	_detail.add_theme_constant_override("separation", int(dc["gap_px"]))
	_detail.custom_minimum_size = Vector2(float((_cfg["drawer"] as Dictionary)["detail_w_px"]), 0.0)
	_detail.visible = false
	outer.add_child(VSeparator.new())
	outer.add_child(_detail)
	_detail.add_child(_heading(str(dc["selected"])))
	_detail_title.add_theme_font_size_override("font_size", int(dc["title_size"]))
	_detail_title.clip_text = true
	_detail.add_child(_detail_title)
	_detail_chips.add_theme_font_size_override("font_size", int(_cfg["chip_size"]))
	_detail_chips.add_theme_color_override("font_color", ViewUtil.color(_colors["dim_color"]))
	_detail.add_child(_detail_chips)
	_setup_numbers(_detail_numbers, line)
	_detail_numbers.custom_minimum_size = Vector2(0.0, float(line) + 6.0)
	_detail.add_child(_detail_numbers)
	for l: Label in [_detail_xp, _detail_fee]:
		l.add_theme_font_size_override("font_size", line)
		_detail.add_child(l)
	_detail_verdict.add_theme_font_size_override("font_size", line)
	_detail_verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(_detail_verdict)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0.0, 8.0)
	_detail.add_child(sp)
	_detail.add_child(_heading(str(dc["fitted_now"])))
	_detail_build.add_theme_font_size_override("font_size", line)
	_detail_build.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(_detail_build)


## A plain one-line RichTextLabel for the second line of a row (BBCode colours for the compare deltas).
func _setup_numbers(l: RichTextLabel, size: int) -> void:
	l.bbcode_enabled = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.fit_content = false
	l.clip_contents = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_font_override("normal_font", _skin.font("body"))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(0.0, float(size) + 6.0)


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


func _heading(text: String, sub: String = "") -> Control:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _skin.font("label"))
	l.add_theme_font_size_override("font_size", int(_cfg["head_size"]))
	l.add_theme_color_override("font_color", ViewUtil.color(_colors["head_color"]))
	hb.add_child(l)
	if sub != "":
		var s := Label.new()
		s.text = sub
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		s.clip_text = true
		s.add_theme_font_size_override("font_size", int(_cfg["small_size"]))
		s.add_theme_color_override("font_color", ViewUtil.color(_colors["dim_color"]))
		hb.add_child(s)
	return hb


## A small bordered label (a role, a provenance tag).
func _chip() -> Label:
	var l := Label.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.25)
	sb.border_color = ViewUtil.color(_colors["chip_border"])
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	l.add_theme_stylebox_override("normal", sb)
	l.add_theme_font_size_override("font_size", int(_cfg["chip_size"]))
	l.add_theme_color_override("font_color", ViewUtil.color(_colors["dim_color"]))
	l.visible = false
	return l


## A ledger row: a Button over the whole row (its look is the state colour) with the labels laid on it. Two lines on the left (name + chips, numbers),
## the state and the costs on the right. [param tier] adds the tier column (the Tanks ledger). `{button, name, numbers, sub, tag, role, state, xp, gold, act, tier}`.
func _ledger_row(depth: int, tier: bool) -> Dictionary:
	var r: Dictionary = _cfg["row"]
	var b := _button("", Vector2(0.0, float(r["h_px"])))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", int(r["pad_px"]) + int(r["indent_px"]) * depth)
	margin.add_theme_constant_override("margin_right", int(r["pad_px"]))
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	b.add_child(margin)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", int(r["gap_px"]))
	margin.add_child(hb)
	var tier_l: Label = null
	if tier:
		tier_l = _plain_label(int(r["tier_size"]), float(r["tier_w_px"]))
		tier_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(tier_l)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.clip_contents = true
	hb.add_child(left)
	var line1 := HBoxContainer.new()
	line1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line1.add_theme_constant_override("separation", int(r["gap_px"]))
	left.add_child(line1)
	var name_l := _plain_label(int(r["name_size"]), 0.0)
	line1.add_child(name_l)
	var role := _chip()
	var tag := _chip()
	line1.add_child(role)
	line1.add_child(tag)
	var fill := Control.new()   # the chips sit right after the name; this takes the rest of the line
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line1.add_child(fill)
	var numbers := RichTextLabel.new()
	_setup_numbers(numbers, int(r["numbers_size"]))
	left.add_child(numbers)
	var sub := _plain_label(int(_cfg["small_size"]), 0.0)
	sub.visible = false
	left.add_child(sub)
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_theme_constant_override("separation", 0)
	right.custom_minimum_size = Vector2(float(r["right_w_px"]), 0.0)
	hb.add_child(right)
	var state := _plain_label(int(r["state_size"]), 0.0)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(state)
	var costs := HBoxContainer.new()
	costs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	costs.alignment = BoxContainer.ALIGNMENT_END
	costs.add_theme_constant_override("separation", int(r["gap_px"]))
	right.add_child(costs)
	var xp := _plain_label(int(r["cost_size"]), 0.0)
	var gold := _plain_label(int(r["cost_size"]), 0.0)
	xp.clip_text = false   # (a clipped label has no minimum width: the costs would shrink to nothing)
	gold.clip_text = false
	var act := _chip()
	act.add_theme_font_size_override("font_size", int(r["state_size"]))
	costs.add_child(xp)
	costs.add_child(gold)
	costs.add_child(act)
	return {"button": b, "name": name_l, "numbers": numbers, "sub": sub, "tag": tag, "role": role, "state": state, "xp": xp, "gold": gold, "act": act,
			"tier": tier_l}


## Sets [param l]'s text and gives it just the width the text needs (at most `row.name_max_px`), so the chips after it sit next to the name; a longer name clips.
func _set_name(l: Label, text: String) -> void:
	l.text = text
	var font := l.get_theme_font("font")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, l.get_theme_font_size("font_size")).x if font != null else 0.0
	l.custom_minimum_size = Vector2(minf(w + 3.0, float((_cfg["row"] as Dictionary)["name_max_px"])), 0.0)


func _plain_label(size: int, min_w: float) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	l.custom_minimum_size = Vector2(min_w, 0.0)
	l.add_theme_font_size_override("font_size", size)
	return l


## Wires hover, click and the footer of a row of [param key]: [param on_action] runs when the click is allowed (actionable), else the row is pinned.
func _wire(b: Button, key: String, on_action: Callable) -> void:
	b.set_meta("key", key)
	b.pressed.connect(func() -> void:
		if is_actionable(b):
			_pin_key = ""
			_dirty = true
			_refresh_footer()
			on_action.call()
		else:
			_pin_key = key
			_sel_key = key
			_dirty = true
			_refresh_footer())
	b.mouse_entered.connect(func() -> void:
		_hover_key = key
		_refresh_footer())
	b.mouse_exited.connect(func() -> void:
		if _hover_key == key:
			_hover_key = ""
			_refresh_footer())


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
	_at_hq = Shop.in_range(state, own)
	_hq_m = Shop.hq_distance(state, own)
	_gold.text = str(_cfg["gold_text"]) % own.econ.gold
	_xp.text = str(_cfg["xp_text"]) % int(floorf(own.econ.family(own.tank_id).xp + OwnedFamily.XP_EPS))
	_tank_name.text = str(_db.tank(own.tank_id).get("name", own.tank_id)) if _db.has_tank(own.tank_id) else own.tank_id
	var v: Dictionary = _cfg["view_only"]
	_where.text = str(v["at_hq" if _at_hq else "in_field"])
	_stamp.visible = not _at_hq
	_stamp_dist.text = str(v["distance"]) % roundi(_hq_m) if _hq_m != INF else ""
	_meta.clear()
	match _tab:
		0:
			_update_tanks(state, own)
		1:
			_update_upgrades(state, own)
		_:
			_update_items(state, own)
	if not _meta.has(_pin_key):
		_pin_key = ""
	_refresh_footer()
	if _wide:
		_update_build(state, own)


## The footer and the detail column for the row under the pointer, else the pinned one.
func _refresh_footer() -> void:
	var key := _hover_key if _meta.has(_hover_key) else (_pin_key if _meta.has(_pin_key) else "")
	_show_footer(key)
	if _meta.has(_hover_key):
		_sel_key = _hover_key
	_update_detail()
	for k: String in _meta:   # the outline of the pinned row follows (a row's look is set in the update; the pinned one is drawn refused)
		var m: Dictionary = _meta[k]
		if m.has("button") and is_instance_valid(m["button"]):
			_look(m["button"], REFUSED if k == _pin_key and not (m["refusal"] as Dictionary).is_empty() else str(m["look"]))


func _show_footer(key: String) -> void:
	var shown := key != "" and _meta.has(key) and not ((_meta[key] as Dictionary)["refusal"] as Dictionary).is_empty()
	for l: Label in [_foot_tag, _foot_name, _foot_reason, _foot_detail]:
		l.visible = shown
	_foot_hint.visible = not shown
	_foot_rest.visible = shown
	_foot_hint.text = str((_cfg["footer"] as Dictionary)["hint" if _at_hq else "hint_view"])
	if not shown:
		return
	var m: Dictionary = _meta[key]
	var ref: Dictionary = m["refusal"]
	_set_name(_foot_name, "%s:" % m["name"])
	_foot_reason.text = str(ref["text"])
	_foot_detail.text = ("\u00b7 %s" % ref["detail"]) if str(ref["detail"]) != "" else ""
	_foot_detail.visible = str(ref["detail"]) != ""


func _update_detail() -> void:
	if not _wide:
		return
	var dc: Dictionary = _cfg["detail"]
	var key := _hover_key if _meta.has(_hover_key) else (_pin_key if _meta.has(_pin_key) else _sel_key)
	if not _meta.has(key):
		_detail_title.text = str(dc["none"])
		_detail_chips.text = ""
		_detail_numbers.text = ""
		_detail_xp.text = ""
		_detail_fee.text = ""
		_detail_verdict.text = ""
		return
	var m: Dictionary = _meta[key]
	_detail_title.text = str(m["name"])
	_detail_chips.text = str(m.get("chips", ""))
	_detail_numbers.text = str(m.get("numbers_bb", ""))
	var xp: Array = m.get("xp", [])
	var fee: Array = m.get("fee", [])
	_detail_xp.text = ("%s  %s" % [dc["xp"], str(dc["xp_value"]) % [xp[0], xp[1]]]) if not xp.is_empty() else ""
	_detail_fee.text = ("%s  %s" % [dc["fee"], str(dc["fee_value"]) % [fee[0], fee[1]]]) if not fee.is_empty() else ""
	var ref: Dictionary = m["refusal"]
	var verdict := ""
	var color := ViewUtil.color((_cfg["footer"] as Dictionary)["reason_color"])
	if not ref.is_empty():
		verdict = str(ref["text"]) + ((" \u00b7 " + str(ref["detail"])) if str(ref["detail"]) != "" else "")
		if not _at_hq and str(ref["reason"]) == "out_of_range":   # the sim says only "away": the HQ would let you
			verdict = "%s\n%s" % [dc["could_buy"], verdict]
			color = ViewUtil.color((_colors[ShopModel.BUYABLE] as Dictionary)["border"])
	elif str(m["look"]) == ShopModel.BUYABLE:
		verdict = str(dc["buy_now"])
		color = ViewUtil.color((_colors[ShopModel.BUYABLE] as Dictionary)["border"])
	_detail_verdict.text = verdict
	_detail_verdict.add_theme_color_override("font_color", color)


## The "fitted now" block of the detail column: hull, configuration, gun, loaded round and the item bonuses.
func _update_build(state: MatchState, own: TankState) -> void:
	var dc: Dictionary = _cfg["detail"]
	var offers := Shop.upgrade_offers(state, _db, own, true)
	var lines := PackedStringArray()
	for h: Dictionary in offers["hulls"]:
		if bool(h["fitted"]):
			lines.append(str(dc["hull"]) % h["name"])
	for c: Dictionary in offers["configurations"]:
		if bool(c["equipped"]):
			lines.append(str(dc["config"]) % ShopModel.split_arrow(str(c["name"]))["title"])
	for g: Dictionary in offers["guns"]:
		if bool(g["equipped"]):
			lines.append(str(dc["gun"]) % g["name"])
			for r: Dictionary in g["rounds"]:
				if bool(r["loaded"]):
					lines.append(str(dc["round"]) % r["name"])
	var inv := Shop.inventory(state, own)
	var carried := PackedStringArray()
	for e in inv:
		if str(e["item"]) != "":
			carried.append(str(dc["item_count"]) % [e["name"], int(e["count"])] if int(e["count"]) > 1 else str(e["name"]))
	lines.append(str(dc["items"]) % (", ".join(carried) if not carried.is_empty() else str(dc["no_items"])))   # every carried item by name (a repair kit has no stat bonus)
	var bonus := ShopModel.bonus_lines(inv, _cfg["items"])
	if not bonus.is_empty():
		lines.append(str(dc["bonuses"]) % ", ".join(bonus))
	_detail_build.text = "\n".join(lines)


# --- looks -----------------------------------------------------------------------------------------------------

## Look [param b] like [param look_state] (the colours of `hud.json` `shop.colors`); [param actionable] false = a click only explains (greyed state chips).
func _apply(b: Button, look_state: String, text: String, tip: String, actionable: bool) -> void:
	b.text = text
	b.tooltip_text = tip
	b.set_meta("actionable", actionable)
	_look(b, look_state)


func _look(b: Button, look_state: String) -> void:
	if str(b.get_meta("look", "")) == look_state:
		return
	b.set_meta("look", look_state)
	var set: Dictionary = _boxes[look_state]
	for style: String in set:
		b.add_theme_stylebox_override(style, set[style])
	var font := ViewUtil.color((_colors[look_state] as Dictionary)["font"])
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(key, font)


## Registers a row for the footer / detail: [param refusal] = [method ShopModel.refusal] of what the sim says to a click on it ({} = nothing to explain).
func _register(key: String, button: Button, name: String, look: String, refusal: Dictionary, extra: Dictionary = {}) -> void:
	var m := {"name": name, "look": look, "refusal": refusal, "button": button}
	m.merge(extra)
	_meta[key] = m


## The refusal a click on a row gets: the sim's own reason of the offer (as if at the HQ) or, when that is none and the tank is away, the real check's
## `out_of_range`. {} when there is nothing to explain (the fitted / loaded one, or no action).
func _refusal(reason: String, ctx: Dictionary, own: TankState, action: String, kind: String, id: String, slot: int = -1) -> Dictionary:
	var r := reason
	if r == "" and not _at_hq and action != "":
		r = Shop.check(_match.state, _db, own, action, kind, id, slot, false)
	if r == "":
		return {}
	var c := ctx.duplicate()
	c["hq_m"] = _hq_m
	return ShopModel.refusal(r, c, _cfg["reasons"], _cfg["footer"])


func _set_chip(l: Label, text: String, color: Color = Color.WHITE) -> void:
	l.text = text
	l.visible = text != ""
	l.add_theme_color_override("font_color", color)


func _set_numbers(l: RichTextLabel, bbcode: String) -> void:
	if str(l.get_meta("bb", "")) != bbcode:
		l.set_meta("bb", bbcode)
		l.text = bbcode


# --- the Tanks tab ---------------------------------------------------------------------------------------------

func _rebuild_tanks_page() -> void:
	for c in _tank_page.get_children():
		_tank_page.remove_child(c)
		c.queue_free()
	_tank_buttons.clear()
	_tank_rows.clear()
	_sell_buttons.clear()
	_tier_labels.clear()
	if _match == null:
		return
	var state := _match.state
	var own := state.tanks[_own_id]
	var tcfg: Dictionary = _cfg["tanks"]
	var planned: Array[String] = []
	var tier := -1
	for o in Shop.tank_offers(state, _db, own, true):
		if int(o["tier"]) != tier:
			_flush_planned(planned, tier)
			tier = int(o["tier"])
		if bool(o["planned"]):
			planned.append(str(o["name"]))
			continue
		var family := str(o["family"])
		var row := _ledger_row(0, true)
		var b: Button = row["button"]
		_wire(b, "tank|" + family, func() -> void: _on_tank_pressed(family))
		(row["tier"] as Label).text = str(tcfg["tier"]) % tier
		_tier_labels.append(row["tier"])
		var holder := VBoxContainer.new()
		holder.add_theme_constant_override("separation", 2)
		holder.add_child(b)
		var sell: Dictionary = _cfg["sell"]
		var sb := _button("", Vector2(0.0, float((_cfg["row"] as Dictionary)["sell_h_px"])), int((_cfg["row"] as Dictionary)["sell_size"]))
		sb.visible = false   # only an owned tank you do not sit in (_update_sell)
		_wire(sb, "sell|" + family, func() -> void: _on_sell_pressed(family))
		holder.add_child(sb)
		_tank_page.add_child(holder)
		_tank_buttons[family] = b
		_tank_rows[family] = row
		_sell_buttons[family] = sb
	_flush_planned(planned, tier)


## The families of a tier that are not built yet: one dim line "later: ...".
func _flush_planned(names: Array[String], tier: int) -> void:
	if names.is_empty():
		return
	var tcfg: Dictionary = _cfg["tanks"]
	var l := Label.new()
	l.text = "%s   %s" % [str(tcfg["tier"]) % tier, str(tcfg["later"]) % str(tcfg["join"]).join(names)]
	l.clip_text = true
	l.add_theme_font_size_override("font_size", int(_cfg["small_size"]))
	l.add_theme_color_override("font_color", ViewUtil.color((_colors[ShopModel.PLANNED] as Dictionary)["font"]))
	_tank_page.add_child(l)
	names.clear()


func _on_tank_pressed(family: String) -> void:
	_sell_pending = ""
	var o := _tank_offer(family)
	if not o.is_empty():
		action_requested.emit(str(o["action"]), "", family, -1)


## The sell button of [param family]: the first click asks for a confirmation (`sell.confirm`), the second within `sell.confirm_s` sends `sell_tank`.
## The sim's `sell_reason` has the last word (the button is greyed with it when the sim refuses); away from the HQ it only explains.
func _on_sell_pressed(family: String) -> void:
	if not is_actionable(_sell_buttons[family] as Button):
		_sell_pending = ""
		_pin_key = "sell|" + family
		_dirty = true
		_refresh_footer()
		return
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
func _update_sell(o: Dictionary, own: TankState) -> void:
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
	var key := "sell|" + family
	if reason != "":
		if _sell_pending == family:
			_sell_pending = ""
		_apply(sb, ShopModel.LOCKED, str(sell["refused"]) % ShopModel.reason_text(reason, _cfg["reasons"]), "", false)
		_register(key, sb, str(o["name"]), ShopModel.LOCKED, _refusal(reason, {}, own, "sell_tank", "", family))
	elif not _at_hq:
		_apply(sb, ShopModel.LOCKED, str(sell["button"]) % value, str(sell["tip"]) % value, false)
		_register(key, sb, str(o["name"]), ShopModel.LOCKED, _refusal("", {}, own, "sell_tank", "", family))
	elif _sell_pending == family:
		_apply(sb, ShopModel.BUYABLE, str(sell["confirm"]) % value, str(sell["confirm_tip"]), true)
	else:
		_apply(sb, ShopModel.OWNED, str(sell["button"]) % value, str(sell["tip"]) % value, true)


func _tank_offer(family: String) -> Dictionary:
	for o in Shop.tank_offers(_match.state, _db, _match.state.tanks[_own_id], true):
		if o["family"] == family:
			return o
	return {}


func _update_tanks(state: MatchState, own: TankState) -> void:
	var gold := own.econ.gold
	var lines: Dictionary = _cfg["lines"]
	var reasons: Dictionary = _cfg["reasons"]
	var tcfg: Dictionary = _cfg["tanks"]
	var acts: Dictionary = tcfg["act"]
	for offer in Shop.tank_offers(state, _db, own, true):
		var o := ShopModel.with_refusal(offer, Abilities.shop_refusal(own, str(offer["action"])))   # a deployed gun can't change tank
		var family := str(o["family"])
		var row: Dictionary = _tank_rows.get(family, {})
		if row.is_empty():
			continue
		var b: Button = row["button"]
		var st := ShopModel.offer_state(o)
		var actionable := (st == ShopModel.OWNED or st == ShopModel.BUYABLE) and _at_hq
		var price := int(o["price"])
		var ctx := {"need_gold": price - gold, "gold": gold, "price": price}
		var refusal := {} if st == ShopModel.ACTIVE else _refusal(str(o["reason"]), ctx, own, str(o["action"]), "", family)
		_apply(b, st, "", "%s - tier %d, %s" % [o["name"], int(o["tier"]), o["role"]], actionable)
		var font := ViewUtil.color((_colors[st] as Dictionary)["font"])
		_set_name(row["name"], str(o["name"]))
		(row["name"] as Label).add_theme_color_override("font_color", font)
		_set_chip(row["role"], str((_cfg["role_names"] as Dictionary).get(o["role"], o["role"])).to_upper(), ViewUtil.color(_colors["dim_color"]))
		var info := PackedStringArray()
		var roles: Array = o["roles"]
		if roles.size() > 1:
			var names := PackedStringArray()
			for r: String in roles:
				names.append(str((_cfg["role_names"] as Dictionary).get(r, r)))
			info.append(str(tcfg["join"]).join(names))
		if bool(o["owned"]):
			info.append(str(tcfg["xp"]) % int(floorf(own.econ.family(family).xp + OwnedFamily.XP_EPS)))
		var numbers := str(tcfg["join"]).join(info)
		_set_numbers(row["numbers"], numbers)
		(row["state"] as Label).text = ShopModel.line_for(o, gold, lines, reasons)
		(row["state"] as Label).add_theme_color_override("font_color", font)
		var act := str(acts["driving"] if st == ShopModel.ACTIVE else (acts["switch"] if st == ShopModel.OWNED else (acts["buy"] if st == ShopModel.BUYABLE else "")))
		_set_chip(row["act"], act if st != ShopModel.ACTIVE else "", font if actionable else ViewUtil.color((_cfg["view_only"] as Dictionary)["act_off_color"]))
		_register("tank|" + family, b, str(o["name"]), st, refusal, {"chips": "%s %s" % [tcfg["tier"] % int(o["tier"]), str(o["role"]).to_upper()], "numbers_bb": numbers,
				"fee": [price, gold] if price > 0 and not bool(o["owned"]) else []})
		_update_sell(o, own)
	for l in _tier_labels:
		l.add_theme_color_override("font_color", ViewUtil.color(_colors["tier_color"]))


# --- the Upgrades tab -----------------------------------------------------------------------------------------

## What the Upgrades tab was built for: the tank, its tree rows (a rebuild only when this changes).
func _upgrade_key(offers: Dictionary, tree: Array[Dictionary]) -> String:
	var parts := PackedStringArray([str(offers["family"]), str(offers["configuration"])])
	for r in tree:
		parts.append(str(r["key"]))
	return "|".join(parts)


func _update_upgrades(state: MatchState, own: TankState) -> void:
	var offers := Shop.upgrade_offers(state, _db, own, true)
	var gold := own.econ.gold
	# a deployed gun can't change guns or configurations: the artillery refusal shows as the reason (the sim refuses it all the same)
	for kind in ["configurations", "guns"]:
		var shown: Array = []
		for offer: Dictionary in offers[kind]:
			shown.append(ShopModel.with_refusal(offer, Abilities.shop_refusal(own, str(offer["action"]), str(offer["kind"]))))
		offers[kind] = shown
	var tree := UpgradeTree.rows(offers, _db, _cfg, _match.rules, gold)
	var key := _upgrade_key(offers, tree)
	if key != _up_key:
		_up_key = key
		_build_upgrades(tree)
	for row in tree:
		_update_tree_row(row, own)


func _build_upgrades(tree: Array[Dictionary]) -> void:
	for c in _up_page.get_children():
		_up_page.remove_child(c)
		c.queue_free()
	_tree_rows.clear()
	_tree_send.clear()
	_tree_xp = null
	var secs: Dictionary = _cfg["sections"]
	for row in tree:
		match str(row["kind"]):
			"xp":
				_tree_xp = Label.new()
				_tree_xp.add_theme_font_size_override("font_size", int(_cfg["small_size"]))
				_tree_xp.add_theme_color_override("font_color", ViewUtil.color((_cfg["tree"] as Dictionary)["xp_ok_color"]))
				_tree_xp.tooltip_text = str((_cfg["tree"] as Dictionary)["tank_xp_hint"])
				_tree_xp.mouse_filter = Control.MOUSE_FILTER_PASS
				_up_page.add_child(_tree_xp)
			"head":
				var id := str(row["key"]).trim_prefix("head|")
				_up_page.add_child(_heading(str(row["text"]), str(secs.get(id + "_sub", ""))))
			_:
				_build_tree_row(row)


## One tree row: a ledger row, indented under its gun for a round.
func _build_tree_row(row: Dictionary) -> void:
	var key := str(row["key"])
	var c := _ledger_row(int(row["depth"]), false)
	_wire(c["button"], key, func() -> void:
		var send: Dictionary = _tree_send.get(key, {})
		if not send.is_empty() and bool(send["clickable"]):
			action_requested.emit(str(send["action"]), str(send["kind"]), str(send["id"]), -1))
	_up_page.add_child(c["button"])
	_tree_rows[key] = c


## Puts the values of [param row] ([UpgradeTree.rows]) on its controls and registers it for the footer.
func _update_tree_row(row: Dictionary, own: TankState) -> void:
	var key := str(row["key"])
	if not _tree_rows.has(key):
		if str(row["kind"]) == "xp" and _tree_xp != null:
			_tree_xp.text = str(row["text"])
		return
	var t: Dictionary = _cfg["tree"]
	var rcfg: Dictionary = _cfg["row"]
	var c: Dictionary = _tree_rows[key]
	var look := str(row["look"])
	var font := ViewUtil.color((_colors[look] as Dictionary)["font"])
	var dim := ViewUtil.color(t["dim_color"])
	var actionable := bool(row["clickable"]) and _at_hq
	_tree_send[key] = {"action": row["action"], "kind": row["send_kind"], "id": row["send_id"], "clickable": actionable}
	var refusal := {}
	if (look != ShopModel.ACTIVE and str(row["action"]) != "") or (look == ShopModel.LOCKED and str(row["reason"]) != ""):
		refusal = _refusal(str(row["reason"]), row["ctx"], own, str(row["action"]), str(row["send_kind"]), str(row["send_id"]))
	var parts: Array[Dictionary] = row["parts"]
	var bb := ShopModel.parts_bbcode(parts, ViewUtil.color(t["up_color"]), ViewUtil.color(t["down_color"]))
	_apply(c["button"], look, "", str(row["tip"]), actionable)
	_set_name(c["name"], str(row["name"]))
	(c["name"] as Label).add_theme_color_override("font_color", font)
	_set_chip(c["role"], str(row["role"]).to_upper(), dim)
	_set_chip(c["tag"], str(row["tag"]), dim)
	_set_numbers(c["numbers"], bb)
	var sub := c["sub"] as Label
	sub.text = str(row["sub"])
	sub.visible = str(row["sub"]) != ""
	sub.add_theme_color_override("font_color", dim)
	(c["button"] as Button).custom_minimum_size.y = float(rcfg["h_px"]) + (float(rcfg["sub_h_px"]) if sub.visible else 0.0)
	var state_l := c["state"] as Label
	state_l.text = str(row["state_text"])
	var chip := bool(row["clickable"])   # Buy / Equip / Load: a chip, greyed away from the HQ
	state_l.add_theme_color_override("font_color", font if actionable or not chip else ViewUtil.color((_cfg["view_only"] as Dictionary)["act_off_color"]))
	(c["xp"] as Label).text = str(row["xp_text"])
	(c["xp"] as Label).add_theme_color_override("font_color", ViewUtil.color(t["xp_ok_color" if bool(row["xp_ok"]) else "xp_short_color"]))
	(c["gold"] as Label).text = str(row["gold_text"])
	(c["gold"] as Label).add_theme_color_override("font_color", ViewUtil.color(t["gold_ok_color" if bool(row["gold_ok"]) else "gold_short_color"]))
	var ctx: Dictionary = row["ctx"]
	var chips := PackedStringArray()
	for s: String in [str(row["role"]).to_upper(), str(row["tag"])]:
		if s != "":
			chips.append(s)
	_register(key, c["button"], str(row["name"]), look, refusal, {"chips": " \u00b7 ".join(chips), "numbers_bb": bb,
			"xp": [int(ctx.get("xp", 0)), int(row["xp_cost"])] if int(row["xp_cost"]) > 0 and look != ShopModel.ACTIVE else [],
			"fee": [int(row["fee"]), int(ctx.get("gold", 0))] if int(row["fee"]) > 0 and look != ShopModel.ACTIVE else []})


# --- the Items tab ---------------------------------------------------------------------------------------------

func _rebuild_items_page() -> void:
	for c in _item_page.get_children():
		_item_page.remove_child(c)
		c.queue_free()
	_item_rows.clear()
	_inv_rows.clear()
	if _match == null or _match.state.economy == null:
		return
	var icfg: Dictionary = _cfg["items"]
	var own := _match.state.tanks[_own_id]
	_item_page.add_theme_constant_override("separation", int(icfg["row_gap_px"]))
	var offers := Shop.item_offers(_match.state, _db, own, true)
	var heads: Dictionary = icfg["sections"]
	for sec in ShopModel.item_sections(offers, icfg):
		var sid := str(sec["id"])
		_item_page.add_child(_heading(str(heads.get(sid, sid)), str(heads.get(sid + "_sub", ""))))
		for row: Array in sec["rows"]:
			var recipe := false   # a row with a "+" sign is a recipe: the parts before the first arrow, then the kit and its levels
			for c: Dictionary in row:
				recipe = recipe or str(c.get("op", "")) == "plus"
			var parts: Array[String] = []
			var chain: Array[String] = []
			var past_arrow := false
			for c: Dictionary in row:
				if c.has("op"):
					past_arrow = past_arrow or str(c["op"]) == "to"
				elif recipe and not past_arrow:
					parts.append(str(c["id"]))
				else:
					chain.append(str(c["id"]))
			match sid:
				"recipes":
					if chain.is_empty():
						continue
					_add_item_cell(chain[0], 0)
					_add_half_cells(parts, str(icfg["from"]))
					for i in range(1, chain.size()):
						_add_item_cell(chain[i], i)
				"chains":
					for i in chain.size():
						_add_item_cell(chain[i], i)
				"parts":
					_add_half_cells(chain, "")
				_:
					for id in chain:
						_add_item_cell(id, 0)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0.0, float(icfg["section_gap_px"]) * 0.5)
		_item_page.add_child(gap)
	_item_page.add_child(_heading(str((_cfg["sections"] as Dictionary)["inventory"])))
	var slots := own.econ.slot_item.size() if own.econ != null else 0
	var grid := GridContainer.new()
	grid.columns = int(icfg["inv_columns"])
	grid.add_theme_constant_override("h_separation", int(icfg["gap_px"]))
	grid.add_theme_constant_override("v_separation", int(icfg["gap_px"]))
	_item_page.add_child(grid)
	for slot in slots:
		var s := slot
		var cell := _item_cell("slot|%d" % s, float(icfg["inv_h_px"]), func() -> void: action_requested.emit("sell_item", "", "", s))
		(cell["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell["button"])
		_inv_rows.append(cell)


func _add_item_cell(id: String, indent: int) -> void:
	var icfg: Dictionary = _cfg["items"]
	var key := "item|%s|%d" % [id, (_item_rows.get(id, []) as Array).size()]
	var cell := _item_cell(key, float(icfg["cell_h_px"]), func() -> void: action_requested.emit("buy_item", "", id, -1))
	var wrap := MarginContainer.new()
	wrap.add_theme_constant_override("margin_left", int(icfg["indent_px"]) * mini(indent, 2))
	wrap.add_child(cell["button"])
	_item_page.add_child(wrap)
	if not _item_rows.has(id):
		_item_rows[id] = []
	(_item_rows[id] as Array).append(cell)


## Parts side by side (half cells, two per line); [param label] (e.g. "from") leads the first line.
func _add_half_cells(ids: Array[String], label: String) -> void:
	var icfg: Dictionary = _cfg["items"]
	var i := 0
	while i < ids.size():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", int(icfg["gap_px"]))
		_item_page.add_child(line)
		if label != "" and i == 0:
			var l := Label.new()
			l.text = label
			l.custom_minimum_size = Vector2(float(icfg["indent_px"]), 0.0)
			l.add_theme_font_size_override("font_size", int(_cfg["small_size"]))
			l.add_theme_color_override("font_color", ViewUtil.color(_colors["dim_color"]))
			line.add_child(l)
		for id: String in ids.slice(i, i + 2):
			var part: String = id
			var key := "item|%s|%d" % [part, (_item_rows.get(part, []) as Array).size()]
			var cell := _item_cell(key, float(icfg["cell_h_px"]), func() -> void: action_requested.emit("buy_item", "", part, -1))
			(cell["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(cell["button"])
			if not _item_rows.has(part):
				_item_rows[part] = []
			(_item_rows[part] as Array).append(cell)
		i += 2


## A clickable ledger cell: a button with the name and the footer text (price, state) on the first line, the effect and the action chip on the second, so one
## click anywhere buys / sells. `{button, name, effect, foot, act, key}`.
func _item_cell(key: String, height: float, on_press: Callable) -> Dictionary:
	var icfg: Dictionary = _cfg["items"]
	var b := _button("", Vector2(0.0, height))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wire(b, key, on_press)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, int(icfg["pad_px"]))
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 3)
	b.add_child(margin)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	margin.add_child(lines)
	var l1 := HBoxContainer.new()
	l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(l1)
	var name_l := _cell_label(int(icfg["name_size"]))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var foot := _cell_label(int(icfg["text_size"]))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.size_flags_horizontal = Control.SIZE_SHRINK_END
	foot.clip_text = false
	l1.add_child(name_l)
	l1.add_child(foot)
	var l2 := HBoxContainer.new()
	l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(l2)
	var effect := _cell_label(int(icfg["text_size"]))
	effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var act := _chip()
	act.add_theme_font_size_override("font_size", int(icfg["text_size"]))
	l2.add_child(effect)
	l2.add_child(act)
	return {"button": b, "name": name_l, "effect": effect, "foot": foot, "act": act, "key": key}


func _cell_label(font_size: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	l.add_theme_font_size_override("font_size", font_size)
	return l


## Fills [param cell] ([method _item_cell]) with its lines and the look of [param look_state]; [param act] is the chip text ("" = none), greyed away from the HQ.
## [param refusal] ([method ShopModel.refusal]) is what the footer says for it; [param actionable] false (the sim refuses, or the tank is away) = a click only explains.
func _apply_cell(cell: Dictionary, look_state: String, title: String, effect: String, foot: String, tip: String, actionable: bool, act: String,
		refusal: Dictionary, extra: Dictionary = {}) -> void:
	var key := str(cell["key"])
	_apply(cell["button"], look_state, "", tip, actionable)
	var font := ViewUtil.color(((_colors[look_state]) as Dictionary)["font"])
	(cell["name"] as Label).text = title
	(cell["effect"] as Label).text = effect
	(cell["foot"] as Label).text = foot
	(cell["name"] as Label).add_theme_color_override("font_color", font)
	(cell["effect"] as Label).add_theme_color_override("font_color", font.darkened(0.12))
	(cell["foot"] as Label).add_theme_color_override("font_color", font)
	_set_chip(cell["act"], act, font if actionable else ViewUtil.color((_cfg["view_only"] as Dictionary)["act_off_color"]))
	var m := {"chips": "", "numbers_bb": effect.replace("[", "[lb]")}
	m.merge(extra, true)
	_register(key, cell["button"], title, look_state, refusal, m)


func _update_items(state: MatchState, own: TankState) -> void:
	var gold := own.econ.gold
	var icfg: Dictionary = _cfg["items"]
	var texts: Dictionary = _cfg["texts"]
	var itexts: Dictionary = icfg["texts"]
	var acts: Dictionary = icfg["act"]
	var inv := Shop.inventory(state, own)
	for o in Shop.item_offers(state, _db, own, true):
		var cells: Array = _item_rows.get(str(o["id"]), [])
		if cells.is_empty():
			continue
		var st := ShopModel.item_state(o)
		var cost := int(o.get("cost", o.get("price", 0)))
		var effect := ShopModel.effect_text(o["stats"], icfg) if not (o["stats"] as Dictionary).is_empty() else str(o["line"])
		var foot := ShopModel.item_line(o, gold, itexts, _cfg["reasons"], inv)
		var tip := ShopModel.item_tip(o, itexts, inv)
		var refusal := {}
		if st != ShopModel.BUYABLE or not _at_hq:
			refusal = _refusal(str(o["reason"]), {"need_gold": cost - gold, "gold": gold, "price": cost}, own, "buy_item", "", str(o["id"]))
		for cell: Dictionary in cells:
			_apply_cell(cell, ShopModel.item_look(st), str(o["name"]), effect, foot, tip, st == ShopModel.BUYABLE and _at_hq,
					str(acts["buy"]) if st == ShopModel.BUYABLE else "", refusal, {"fee": [cost, gold] if st == ShopModel.BUYABLE or str(o["reason"]) == "gold" else []})
	for i in _inv_rows.size():
		var e: Dictionary = inv[i] if i < inv.size() else {"item": "", "count": 0, "name": "", "sell_value": 0, "stats": {}}
		var cell: Dictionary = _inv_rows[i]
		if str(e["item"]) == "":
			_apply_cell(cell, ShopModel.LOCKED, str(texts["empty_slot"]) % (i + 1), "", "-", "", false, "", {})
			continue
		var stats: Dictionary = e["stats"]
		var effect := ShopModel.effect_text(stats, icfg) if not stats.is_empty() else str(state.economy.item(str(e["item"])).line)
		var title := str(texts["slot_line"]) % [i + 1, e["name"], int(e["count"])] if int(e["count"]) > 1 else "[%d] %s" % [i + 1, e["name"]]
		_apply_cell(cell, ShopModel.OWNED, title, effect, str(texts["sell"]) % int(e["sell_value"]), effect, _at_hq, str(acts["sell"]),
				_refusal("", {}, own, "sell_item", "", "", i))
