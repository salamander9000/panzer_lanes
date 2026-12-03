class_name LoadoutPanel
extends VBoxContainer
## The loadout of one seat in the tank sandbox (start panel and pause menu, one for the player and one for the bot): tank,
## configuration, gun, round, hull step (kit and engine instead for a tank without upgrade tree), crew level and skill ranks, and a
## readout of the composed tank. It edits a
## [SandboxSettings.Seat] only through the `SandboxSettings.set_*` statics, so every state it can reach is valid; the tank list
## is every family of the rosters by tier and side ([RosterPicker]: planned ones greyed "later"); it holds
## no rules and no numbers (the option texts and the readout come from [SandboxSettings] and `data/`).

## The seat was changed through the panel.
signal changed

const _SKILL_COLUMNS: int = 2

var _db: DataDB = null
var _seat: SandboxSettings.Seat = null
var _tank: OptionButton = OptionButton.new()
var _config: OptionButton = OptionButton.new()
var _gun: OptionButton = OptionButton.new()
var _kit: OptionButton = OptionButton.new()
var _engine: OptionButton = OptionButton.new()
var _hull: OptionButton = OptionButton.new()   # tree tanks: the hull step (instead of kit / engine)
var _round: OptionButton = OptionButton.new()   # the round of the fitted gun
var _rows: Dictionary = {}   # OptionButton -> its row label (hidden together with the selector)
var _level: SpinBox = SpinBox.new()
var _points: Label = Label.new()
var _skills: Dictionary = {}   # skill id -> SpinBox
var _skill_labels: Dictionary = {}   # skill id -> Label (its tooltip carries the sight numbers of the preset)
var _readout: Label = Label.new()
## The engagement-range preset (ADR 0045) the readouts show their ranges and sights for; set by the owner ([SandboxPanel]), refresh() applies it.
var range_preset: String = RangePresets.DEFAULT
var _busy: bool = false   # refresh() is filling the controls: their signals are ignored
var _only_tanks: PackedStringArray = PackedStringArray()   # Mode Match: the tank list shows only these families, the loadout is fixed


## Builds the controls for [param seat] (edited in place); [param title] heads the column, [param width] its minimum
## width in px, [param font_size] the size of the small texts, [param menu_cfg] = `hud.json` `menu`.
func setup(db: DataDB, title: String, seat: SandboxSettings.Seat, width: float, font_size: int, menu_cfg: Dictionary) -> void:
	_db = db
	_seat = seat
	custom_minimum_size = Vector2(width, 0)
	add_theme_constant_override("separation", 6)
	var head := Label.new()
	head.text = title
	head.add_theme_font_size_override("font_size", font_size + 6)
	head.add_theme_color_override("font_color", ViewUtil.color(menu_cfg["seed_color"]).lightened(0.4))
	add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)
	for pair: Array in [["Tank", _tank], ["Configuration", _config], ["Gun", _gun], ["Round", _round], ["Hull", _hull], ["Kit", _kit], ["Engine", _engine]]:
		var l := Label.new()
		l.text = pair[0]
		l.add_theme_font_size_override("font_size", font_size)
		grid.add_child(l)
		var o: OptionButton = pair[1]
		_rows[o] = l
		o.fit_to_longest_item = false
		o.clip_text = true
		o.add_theme_font_size_override("font_size", font_size)
		o.get_popup().add_theme_font_size_override("font_size", font_size)
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.custom_minimum_size = Vector2(width * 0.74, 0)
		grid.add_child(o)
	_tank.item_selected.connect(func(i: int) -> void: _pick(func() -> void:
		SandboxSettings.set_tank(_db, _seat, String(_tank.get_item_metadata(i)))))
	_config.item_selected.connect(func(i: int) -> void: _pick(func() -> void:
		SandboxSettings.set_configuration(_db, _seat, String(_config.get_item_metadata(i)))))
	_gun.item_selected.connect(func(i: int) -> void: _pick(func() -> void:
		SandboxSettings.set_gun(_db, _seat, String(_gun.get_item_metadata(i)))))
	_round.item_selected.connect(func(i: int) -> void: _pick(func() -> void:
		SandboxSettings.set_ammo(_db, _seat, String(_round.get_item_metadata(i)))))
	_hull.item_selected.connect(func(i: int) -> void: _pick(func() -> void:
		SandboxSettings.set_hull(_db, _seat, String(_hull.get_item_metadata(i)))))
	_kit.item_selected.connect(func(i: int) -> void: _pick(func() -> void:
		SandboxSettings.set_kit(_db, _seat, String(_kit.get_item_metadata(i)))))
	_engine.item_selected.connect(func(i: int) -> void: _pick(func() -> void:
		SandboxSettings.set_engine(_db, _seat, String(_engine.get_item_metadata(i)))))
	var crew_row := HBoxContainer.new()
	crew_row.add_theme_constant_override("separation", 10)
	var cl := Label.new()
	cl.text = "Crew level"
	cl.add_theme_font_size_override("font_size", font_size)
	crew_row.add_child(cl)
	_level.min_value = 1
	_level.max_value = SandboxSettings.max_level(db)
	_level.step = 1
	_level.value_changed.connect(func(v: float) -> void: _pick(func() -> void:
		SandboxSettings.set_level(_db, _seat, int(v))))
	crew_row.add_child(_level)
	_points.add_theme_font_size_override("font_size", font_size)
	crew_row.add_child(_points)
	add_child(crew_row)
	var skill_grid := GridContainer.new()
	skill_grid.columns = _SKILL_COLUMNS * 2
	skill_grid.add_theme_constant_override("h_separation", 8)
	skill_grid.add_theme_constant_override("v_separation", 2)
	add_child(skill_grid)
	for id in SandboxSettings.skill_ids(db):
		var sl := Label.new()
		sl.text = String((db.crew()["skills"][id] as Dictionary).get("name", id))
		sl.tooltip_text = SandboxSettings.skill_line(db, id, range_preset)
		_skill_labels[id] = sl
		sl.mouse_filter = Control.MOUSE_FILTER_PASS
		sl.add_theme_font_size_override("font_size", font_size)
		skill_grid.add_child(sl)
		var sp := SpinBox.new()
		sp.min_value = 0
		sp.max_value = SandboxSettings.max_rank(db, id)
		sp.step = 1
		sp.tooltip_text = sl.tooltip_text
		sp.value_changed.connect(func(v: float) -> void: _pick(func() -> void:
			SandboxSettings.set_rank(_db, _seat, id, int(v))))
		skill_grid.add_child(sp)
		_skills[id] = sp
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_readout.add_theme_font_size_override("font_size", font_size)
	_readout.add_theme_color_override("font_color", ViewUtil.color(menu_cfg["seed_color"]).lightened(0.5))
	_readout.custom_minimum_size = Vector2(width, 0)
	add_child(_readout)
	refresh()


## Mode Match: the tank list offers only [param tank_ids] (the tier 0 families, [MatchPick]) and the configuration, gun, kit and engine
## lists are greyed (a match starts in the stock configuration and the shop buys the rest); an empty list lifts the restriction. Call
## [method refresh] afterwards.
func set_only_tanks(tank_ids: PackedStringArray) -> void:
	_only_tanks = tank_ids


## Shows the seat's current choices (call after the seat was changed from outside, e.g. command-line loadouts).
func refresh() -> void:
	if _seat == null:
		return
	_busy = true
	# every family of the rosters by side and tier (planned ones greyed "later", see [RosterPicker]); the tank list of a
	# data set without any roster is just its tank files
	var fam_ids := PackedStringArray()
	var fam_by_id: Dictionary = {}
	for f: Dictionary in RosterPicker.all_families(_db):
		if not _only_tanks.is_empty() and not _only_tanks.has(str(f["id"])):
			continue
		fam_ids.append(f["id"])
		fam_by_id[f["id"]] = f
	for o: OptionButton in [_config, _gun, _round, _hull, _kit, _engine]:
		o.disabled = not _only_tanks.is_empty()
	_fill(_tank, fam_ids, _seat.tank_id, func(id: String) -> Array:
		var f: Dictionary = fam_by_id[id]
		return [RosterPicker.family_text(f), str(f["note"]), not bool(f["selectable"])])
	var ch := SandboxSettings.choices(_db, _seat.tank_id, _seat.configuration, _seat.gun)
	var cfg_ids := PackedStringArray()
	var cfg_by_id: Dictionary = {}
	for c: Dictionary in ch["configurations"]:
		cfg_ids.append(c["id"])
		cfg_by_id[c["id"]] = c
	_fill(_config, cfg_ids, _seat.configuration, func(id: String) -> Array:
		var c: Dictionary = cfg_by_id[id]
		return [RosterPicker.config_text(_db, c), SandboxSettings.ability_line(_db, c["e"]), not c["selectable"]])
	_fill(_gun, ch["guns"], _seat.gun, func(id: String) -> Array:
		return [SandboxSettings.gun_line(_db, id, true, range_preset), "", false])
	# the round: the gun's default round ("" = loaded from the start) and the rounds this tank can unlock for it, by their names
	var round_ids := PackedStringArray([""])
	round_ids.append_array(ch["rounds"])
	_fill(_round, round_ids, _seat.ammo, func(id: String) -> Array:
		return [SandboxSettings.round_line(_db, _seat.gun, id), "", false])
	# the hull step (the seat's "" = step 1, bought with the tank)
	var hull_ids := PackedStringArray()
	var hull_names: Dictionary = {}
	for h: Dictionary in ch["hulls"]:
		hull_ids.append(str(h["id"]))
		hull_names[str(h["id"])] = "%d. %s" % [int(h["step"]), h["name"]]
	var hull_selected := "" if hull_ids.is_empty() else hull_ids[maxi(TankConfigs.hull_index(_db.tank(_seat.tank_id), _seat.hull), 0)]
	_fill(_hull, hull_ids, hull_selected, func(id: String) -> Array:
		return [hull_names[id], "", false])
	var kit_ids := PackedStringArray([""])
	kit_ids.append_array(ch["kits"])
	_fill(_kit, kit_ids, _seat.kit, func(id: String) -> Array:
		return [SandboxSettings.kit_line(_db, id), "", false])
	var engine_ids := PackedStringArray([""])
	engine_ids.append_array(ch["engines"])
	_fill(_engine, engine_ids, _seat.engine, func(id: String) -> Array:
		return [SandboxSettings.engine_line(_db, id), "", false])
	# a tank shows only the selectors it has something to choose in: the hull steps and rounds of an upgrade tree, kits and engines of an old family
	_show_row(_hull, not hull_ids.is_empty())
	_show_row(_round, not hull_ids.is_empty() or round_ids.size() > 1)
	_show_row(_kit, kit_ids.size() > 1)
	_show_row(_engine, engine_ids.size() > 1)
	_level.set_value_no_signal(_seat.level)
	for id: String in _skills:
		var sp: SpinBox = _skills[id]
		sp.max_value = mini(SandboxSettings.max_rank(_db, id), int(_seat.ranks.get(id, 0)) + maxi(SandboxSettings.points_left(_seat), 0))
		sp.set_value_no_signal(int(_seat.ranks.get(id, 0)))
	_points.text = "%d skill point(s) left" % SandboxSettings.points_left(_seat)
	_readout.text = SandboxSettings.tank_readout(_db, _seat, range_preset)
	for id: String in _skill_labels:
		(_skill_labels[id] as Label).tooltip_text = SandboxSettings.skill_line(_db, id, range_preset)
	_busy = false


func _show_row(o: OptionButton, shown: bool) -> void:
	o.visible = shown
	(_rows[o] as Label).visible = shown


## Rebuilds [param o] from [param ids]: [param describe] gives `[text, tooltip, disabled]` per id; selects [param selected].
func _fill(o: OptionButton, ids: PackedStringArray, selected: String, describe: Callable) -> void:
	o.clear()
	for i in ids.size():
		var d: Array = describe.call(ids[i])
		o.add_item(str(d[0]))
		o.set_item_metadata(i, ids[i])
		o.set_item_tooltip(i, str(d[1]))
		o.set_item_disabled(i, bool(d[2]))
		if ids[i] == selected:
			o.select(i)


## Runs the seat edit [param edit], refreshes the controls (after the popup has closed) and emits [signal changed].
func _pick(edit: Callable) -> void:
	if _busy:
		return
	edit.call()
	refresh.call_deferred()
	changed.emit()
