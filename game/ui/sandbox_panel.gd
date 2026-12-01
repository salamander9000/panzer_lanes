class_name SandboxPanel
extends VBoxContainer
## The tank sandbox section of the start panel and the pause menu: a [LoadoutPanel] for the player and one for the bot, and the
## switches (abilities, bot uses abilities, pen spread). It edits one [SandboxSettings] in place; the duel reads it.

## Something in the section changed (the settings are already updated).
signal changed

var _settings: SandboxSettings = null
var _player: LoadoutPanel = LoadoutPanel.new()
var _bot: LoadoutPanel = LoadoutPanel.new()
var _abilities: CheckButton = CheckButton.new()
var _bot_abilities: CheckButton = CheckButton.new()
var _pen_spread: CheckButton = CheckButton.new()


## [param width] is the width of one loadout column in px, [param font_size] the small text size, [param menu_cfg] =
## `hud.json` `menu`. The pen spread switch shows the percentage of `settings.pen_spread_frac_on`.
func setup(db: DataDB, settings: SandboxSettings, width: float, font_size: int, menu_cfg: Dictionary) -> void:
	_settings = settings
	add_theme_constant_override("separation", 8)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	add_child(cols)
	_player.setup(db, "Your tank", settings.player, width, font_size, menu_cfg)
	_bot.setup(db, "Opponent tank", settings.bot, width, font_size, menu_cfg)
	cols.add_child(_player)
	cols.add_child(VSeparator.new())
	cols.add_child(_bot)
	for p: LoadoutPanel in [_player, _bot]:
		p.changed.connect(func() -> void: changed.emit())
	var switches := HBoxContainer.new()
	switches.add_theme_constant_override("separation", 16)
	add_child(switches)
	_abilities.text = "Abilities on"
	_abilities.toggled.connect(func(on: bool) -> void: _toggle(func() -> void: _settings.abilities_enabled = on))
	_bot_abilities.text = "Bot uses abilities"
	_bot_abilities.toggled.connect(func(on: bool) -> void: _toggle(func() -> void: _settings.bot_abilities = on))
	_pen_spread.text = "Pen spread +-%s %%" % SandboxSettings.num(settings.pen_spread_frac_on * 100.0)
	_pen_spread.toggled.connect(func(on: bool) -> void: _toggle(func() -> void: _settings.pen_spread = on))
	for c: CheckButton in [_abilities, _bot_abilities, _pen_spread]:
		c.add_theme_font_size_override("font_size", font_size)
		switches.add_child(c)
	refresh()


## Greys out the opponent's tank column and bot switch (opponent `none`: there is no second tank to set up) or enables them again.
func set_opponent_enabled(on: bool) -> void:
	_bot.modulate = Color(1.0, 1.0, 1.0, 1.0 if on else 0.4)
	_bot.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	_bot_abilities.disabled = not on


## Mode Match: the player's tank list shows only [param tank_ids] with a fixed loadout (see [method LoadoutPanel.set_only_tanks]); an empty
## list is the free sandbox again. The opponent's list stays as it is.
func set_player_only_tanks(tank_ids: PackedStringArray) -> void:
	_player.set_only_tanks(tank_ids)
	refresh()


## The engagement-range preset (ADR 0045) the readouts show gun ranges and sights for (the start panel's Range option, the match's preset in the pause menu).
func set_range_preset(preset: String) -> void:
	if _player.range_preset == preset and _bot.range_preset == preset:
		return
	_player.range_preset = preset
	_bot.range_preset = preset
	if _settings != null:
		refresh()


## Shows the current settings in every control (after the settings were changed from outside).
func refresh() -> void:
	_player.refresh()
	_bot.refresh()
	_abilities.set_pressed_no_signal(_settings.abilities_enabled)
	_bot_abilities.set_pressed_no_signal(_settings.bot_abilities)
	_pen_spread.set_pressed_no_signal(_settings.pen_spread)


func _toggle(edit: Callable) -> void:
	edit.call()
	changed.emit()
