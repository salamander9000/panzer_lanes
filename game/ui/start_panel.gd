class_name StartPanel
extends PanelContainer
## Start screen of the duel: the tank sandbox ([SandboxPanel]: tank, configuration, gun, kit, engine, crew and the switches
## of your tank and of the opponent's), the start and the opponent (still target or a bot level), then Start.
## The choices live in [member settings] (edited in place); [signal start_requested] carries the tanks, start and opponent as
## before, the duel reads the rest from the settings.

signal start_requested(player_tank: String, target_tank: String, start: String, opponent: String)

## The sandbox choices (the duel's own instance when [method setup] got one).
var settings: SandboxSettings = null
var _sandbox: SandboxPanel = SandboxPanel.new()
var _start: OptionButton = OptionButton.new()
var _opponent: OptionButton = OptionButton.new()


## [param db] lists the tanks (allies, then germany; each by id); [param start_names] the scenarios of the map; the defaults
## pre-select entries. [param menu_cfg] = `hud.json` `menu` (theme). [param shared_settings]: the settings the duel keeps (null =
## a fresh [method SandboxSettings.defaults], then [param default_player] / [param default_target] pick the tanks).
## [param abilities_cfg] = `controls.json` `abilities` (the key names in the help text; empty = Q / E and 1-3).
func setup(db: DataDB, start_names: PackedStringArray, default_player: String, default_target: String,
		default_start: String, default_opponent: String, menu_cfg: Dictionary, shared_settings: SandboxSettings = null,
		abilities_cfg: Dictionary = {}) -> void:
	settings = shared_settings
	if settings == null:
		settings = SandboxSettings.defaults(db)
		if default_player != settings.player.tank_id:
			SandboxSettings.set_tank(db, settings.player, default_player)
		if default_target != settings.bot.tank_id:
			SandboxSettings.set_tank(db, settings.bot, default_target)
	theme = UiTheme.build(menu_cfg)
	add_theme_stylebox_override("panel", UiTheme.box(menu_cfg, ViewUtil.color(menu_cfg["panel_bg"])))
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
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
	_sandbox.setup(db, settings, float(menu_cfg["column_w_px"]), int(menu_cfg["font_px"]), menu_cfg)
	box.add_child(_sandbox)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for i in start_names.size():
		_start.add_item(start_names[i])
		if start_names[i] == default_start:
			_start.select(i)
	Opponent.fill(_opponent, default_opponent)
	for pair: Array in [["Start", _start], ["Opponent", _opponent]]:
		var l := Label.new()
		l.text = pair[0]
		row.add_child(l)
		var o: OptionButton = pair[1]
		o.custom_minimum_size = Vector2(220, 0)
		row.add_child(o)
	var help := Label.new()
	var keys: Dictionary = abilities_cfg.get("keys", {"Q": "Q", "E": "E"})
	var picks: Array = abilities_cfg.get("pick_keys", ["1", "2", "3"])
	help.text = "W/S drive, A/D turn (F1: screen-relative scheme)   Mouse aims   LMB fire   RMB look further   Wheel zoom\n" \
			+ "%s / %s abilities   %s-%s pick a crew skill on level-up   F2 third person   F3 bot debug   F4 hit boxes   R restart   Esc menu" \
			% [keys["Q"], keys["E"], picks[0], picks[picks.size() - 1]]
	help.add_theme_font_size_override("font_size", 14)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(help)
	var go := Button.new()
	go.text = "Start"
	go.custom_minimum_size = Vector2(0, 40)
	go.pressed.connect(func() -> void:
		start_requested.emit(settings.player.tank_id, settings.bot.tank_id, _start.get_item_text(_start.selected),
			String(_opponent.get_item_metadata(_opponent.selected))))
	box.add_child(go)
	go.grab_focus.call_deferred()


## Shows the current [member settings] in the controls (after the duel changed them, e.g. from command-line loadouts).
func refresh() -> void:
	_sandbox.refresh()
