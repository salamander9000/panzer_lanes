class_name StartPanel
extends PanelContainer
## Start screen of the duel: pick your tank, the target's tank, the start and the opponent (still target or a bot
## level), then Start.

signal start_requested(player_tank: String, target_tank: String, start: String, opponent: String)

var _player: OptionButton = OptionButton.new()
var _target: OptionButton = OptionButton.new()
var _start: OptionButton = OptionButton.new()
var _opponent: OptionButton = OptionButton.new()


## [param db] lists the tanks (allies, then germany; each by id); [param start_names] the scenarios of the map; the defaults
## pre-select entries. [param menu_cfg] = `hud.json` `menu` (theme).
func setup(db: DataDB, start_names: PackedStringArray, default_player: String, default_target: String,
		default_start: String, default_opponent: String, menu_cfg: Dictionary) -> void:
	theme = UiTheme.build(menu_cfg)
	add_theme_stylebox_override("panel", UiTheme.box(menu_cfg, ViewUtil.color(menu_cfg["panel_bg"])))
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	margin.add_child(box)
	var title := Label.new()
	title.text = "PANZER LANES  -  duel"
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_fill_tanks(_player, db, default_player)
	_fill_tanks(_target, db, default_target)
	for i in start_names.size():
		_start.add_item(start_names[i])
		if start_names[i] == default_start:
			_start.select(i)
	Opponent.fill(_opponent, default_opponent)
	for pair: Array in [["Your tank", _player], ["Target tank", _target], ["Start", _start], ["Opponent", _opponent]]:
		var l := Label.new()
		l.text = pair[0]
		grid.add_child(l)
		var o: OptionButton = pair[1]
		o.custom_minimum_size = Vector2(300, 0)
		grid.add_child(o)
	var help := Label.new()
	help.text = "W/S drive, A/D turn (F1: screen-relative scheme)   Mouse aims   LMB fire   RMB look further   Wheel zoom\nF2 third person   F3 bot debug   F4 hit boxes   R restart   Esc menu"
	help.add_theme_font_size_override("font_size", 14)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(help)
	var go := Button.new()
	go.text = "Start"
	go.custom_minimum_size = Vector2(0, 40)
	go.pressed.connect(func() -> void:
		start_requested.emit(String(_player.get_item_metadata(_player.selected)),
			String(_target.get_item_metadata(_target.selected)), _start.get_item_text(_start.selected),
			String(_opponent.get_item_metadata(_opponent.selected))))
	box.add_child(go)
	go.grab_focus.call_deferred()


func _fill_tanks(o: OptionButton, db: DataDB, default_id: String) -> void:
	var i := 0
	for side in ["allies", "germany"]:
		for id in db.tank_ids(side):
			o.add_item("%s  [%s]" % [db.tank(id).get("name", id), id])
			o.set_item_metadata(i, id)
			if id == default_id:
				o.select(i)
			i += 1
