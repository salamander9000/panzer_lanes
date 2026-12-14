class_name StartPanel
extends PanelContainer
## Start screen of the duel: the tank sandbox ([SandboxPanel]: tank, configuration, gun, round, hull, crew and the switches
## of your tank and of the opponent's), the map, its start and the opponent (nobody, still target or a bot level), then Start.
## Choosing a map refills the Start list with that map's scenarios ([method selected_map] tells the duel which map).
## The choices live in [member settings] (edited in place); [signal start_requested] carries the tanks, start and opponent as
## before, the duel reads the rest from the settings.

signal start_requested(player_tank: String, target_tank: String, start: String, opponent: String)

## The "Modular garage" button was pressed (before the scene changes to [constant GARAGE_ENTRY_SCENE]).
signal garage_requested

## The modular garage playground with a way back to this panel (`game/garage_entry/`).
const GARAGE_ENTRY_SCENE: String = "res://game/garage_entry/playground_from_menu.tscn"

## The small "Modular garage" button beside Start (null until the panel is built).
var garage_button: Button = null
## Off in tests: [method open_garage] then only emits [signal garage_requested].
var switch_scene_on_garage: bool = true

## The sandbox choices (the duel's own instance when [method setup] got one).
var settings: SandboxSettings = null
var _sandbox: SandboxPanel = SandboxPanel.new()
var _db: DataDB = null
var _maps: Array[Dictionary] = []   # [method MapMath.map_choices]
var _map: OptionButton = OptionButton.new()
var _start: OptionButton = OptionButton.new()
var _opponent: OptionButton = OptionButton.new()
var _title: Label = Label.new()                # "PANZER LANES  -  <mode>": follows the chosen Mode (B205)
var _mode: OptionButton = OptionButton.new()   # Duel | Match (match mode, the Phase 3 match core) | Skirmish (ADR 0043)
var _teams: OptionButton = OptionButton.new()   # Modes Match and Skirmish: 1v1 | 2v2 | 3v3 | 5v5 (`duel.json` `teams`), shown for those only
var _tier: OptionButton = OptionButton.new()    # Mode Skirmish: the tier of the bots' tanks (`duel.json` `skirmish.tiers`)
var _tier_label: Label = Label.new()
var _range: OptionButton = OptionButton.new()   # every mode: the engagement-range preset (`rules/ranges.json`, ADR 0043, 0045): Short (the game scale) | Medium | Long
var _range_label: Label = Label.new()
var _range_wanted: Dictionary = {}   # mode -> the Range entry it shows (its data default, `--range=`, or the last pick in that mode)
## `--range=` of the command line (a preset id): it is the start entry of every mode; "" = each mode's default (`rules/ranges.json` `defaults`).
var range_override: String = ""
## `duel.json` `waves` (`{id, label}`, set before [method setup]) and the entry to pre-select: the Waves option of Mode Match (ADR 0045; `--waves=`); empty = no option.
var waves_choices: Array = []
var default_waves: String = ""
var _waves: OptionButton = OptionButton.new()   # Mode Match: off | light | normal (`MatchSetup.waves`)
var _waves_label: Label = Label.new()
var _wanted_match_teams: int = -1   # the Teams entry each of the two modes starts with (their defaults), and the Mode the panel is in
var _wanted_skirmish_teams: int = -1
var _last_mode: String = "duel"
var _teams_label: Label = Label.new()
var _wanted_teams: int = -1   # the Teams entry last picked (or the default): it comes back on a map that fits it
var _teams_note: Label = Label.new()   # why some Teams sizes are greyed on the chosen map ("front_01: 1 HQ place per team")
## The map start a match uses (`duel.json` `match_start`, set before [method setup]); its places per team cap the Teams sizes
## ("" = no cap).
var match_start: String = ""
## `duel.json` `skirmish` (set before [method setup]): `map` (the Map the Mode picks), `start` (the start scenario whose places cap the Teams sizes),
## `default_teams`, `tiers` {id, label}; empty = no Skirmish mode. [member skirmish_tier] pre-selects the Tier.
var skirmish_cfg: Dictionary = {}
var skirmish_tier: int = 2
var _saved_player: SandboxSettings.Seat = null   # the player's duel seat while Mode Match shows the tier 0 pick (restored on Duel)


## [param db] lists the tanks (allies, then germany; each by id); [param start_names] the scenarios of the map; the defaults
## pre-select entries. [param menu_cfg] = `hud.json` `menu` (theme). [param shared_settings]: the settings the duel keeps (null =
## a fresh [method SandboxSettings.defaults], then [param default_player] / [param default_target] pick the tanks).
## [param abilities_cfg] = `controls.json` `abilities` (the key names in the help text; empty = Q / E and 1-3).
## [param map_choices] = [method MapMath.map_choices] (empty = no Map option, [param start_names] stay), [param default_map] pre-selects one.
## [param default_mode] `duel` / `match` pre-selects the Mode (a map without lanes, HQs and depots cannot be played as a match: the entry is
## disabled and the Start option is fixed to the map's HQ start while Match is chosen). [param teams_choices] = `duel.json` `teams` (`{id, label}`; the
## Teams option of Mode Match, hidden in Duel and greyed with Opponent `none`), [param default_teams] pre-selects one.
func setup(db: DataDB, start_names: PackedStringArray, default_player: String, default_target: String,
		default_start: String, default_opponent: String, menu_cfg: Dictionary, shared_settings: SandboxSettings = null,
		abilities_cfg: Dictionary = {}, map_choices: Array[Dictionary] = [], default_map: String = "", default_mode: String = "duel",
		teams_choices: Array = [], default_teams: String = "") -> void:
	_db = db
	_maps = map_choices
	settings = shared_settings
	if settings == null:
		settings = SandboxSettings.defaults(db)
		if default_player != settings.player.tank_id:
			SandboxSettings.set_tank(db, settings.player, default_player)
		if default_target != settings.bot.tank_id:
			SandboxSettings.set_tank(db, settings.bot, default_target)
	theme = UiTheme.build(menu_cfg)
	add_theme_stylebox_override("panel", UiTheme.panel_box(menu_cfg))
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	PanelDecorOverlay.new().attach(self)   # the skin's dash row / brackets, drawn in whole pixels; keeps the panel on whole pixels
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	margin.add_child(box)
	_title.text = title_text("duel")
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_font_override("font", HudSkin.shared().font("label"))   # the stencil face, like PAUSED
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_sandbox.setup(db, settings, float(menu_cfg["column_w_px"]), int(menu_cfg["font_px"]), menu_cfg)
	box.add_child(_sandbox)
	var row := HFlowContainer.new()   # the option row wraps when the panel is narrower than all options side by side (Skirmish shows seven)
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 6)
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for i in start_names.size():
		_start.add_item(start_names[i])
		if start_names[i] == default_start:
			_start.select(i)
	Opponent.fill(_opponent, default_opponent)
	_opponent.item_selected.connect(func(_i: int) -> void:
		_sandbox.set_opponent_enabled(not Opponent.is_none(_selected_opponent()))
		_sync_teams())
	_sandbox.set_opponent_enabled(not Opponent.is_none(default_opponent))
	var pairs: Array = [["Start", _start], ["Opponent", _opponent]]
	_mode.add_item("Duel")
	_mode.set_item_metadata(0, "duel")
	_mode.add_item("Match")
	_mode.set_item_metadata(1, "match")
	if not skirmish_cfg.is_empty():
		_mode.add_item("Skirmish")
		_mode.set_item_metadata(2, "skirmish")
	_mode.item_selected.connect(func(i: int) -> void:
		var mode := String(_mode.get_item_metadata(i))
		if mode != _last_mode:   # each mode starts with its own Teams default
			_wanted_teams = _wanted_skirmish_teams if mode == "skirmish" else _wanted_match_teams
			_last_mode = mode
			if _range.item_count > 0:
				_range.select(int(_range_wanted.get(mode, 0)))
				_sandbox.set_range_preset(selected_range())
		if mode == "match":
			_pick_match_map()
		elif mode == "skirmish":
			_pick_skirmish_map()
		_sync_mode())
	pairs.push_front(["Mode", _mode])
	for i in teams_choices.size():
		_teams.add_item(str((teams_choices[i] as Dictionary)["label"]))
		_teams.set_item_metadata(i, str((teams_choices[i] as Dictionary)["id"]))
		if str((teams_choices[i] as Dictionary)["id"]) == default_teams:
			_teams.select(i)
	_wanted_match_teams = _teams.selected
	_wanted_skirmish_teams = _teams.selected
	for i in _teams.item_count:   # the Skirmish default (`duel.json` `skirmish.default_teams`)
		if String(_teams.get_item_metadata(i)) == String(skirmish_cfg.get("default_teams", "")):
			_wanted_skirmish_teams = i
	_wanted_teams = _wanted_skirmish_teams if default_mode == "skirmish" else _wanted_match_teams
	_last_mode = default_mode
	_teams.item_selected.connect(func(i: int) -> void: _wanted_teams = i)
	var tiers: Array = skirmish_cfg.get("tiers", [])
	for i in tiers.size():
		_tier.add_item(str((tiers[i] as Dictionary)["label"]))
		_tier.set_item_metadata(i, int((tiers[i] as Dictionary)["id"]))
		if int((tiers[i] as Dictionary)["id"]) == skirmish_tier:
			_tier.select(i)
	if _tier.item_count > 0:
		pairs.insert(2, ["Tier", _tier])
	var range_ids := RangePresets.ids(db)
	for id in range_ids:
		_range.add_item(RangePresets.label_of(db, id))
		_range.set_item_metadata(_range.item_count - 1, id)
	if _range.item_count > 0:
		for mode in ["duel", "match", "skirmish"]:
			var want := range_override if range_override in range_ids else RangePresets.default_for(db, mode)
			_range_wanted[mode] = maxi(range_ids.find(want), 0)
		_range.select(int(_range_wanted[default_mode]))
		_sandbox.set_range_preset(selected_range())
		_range.item_selected.connect(func(i: int) -> void:
			_range_wanted[selected_mode()] = i
			_sandbox.set_range_preset(selected_range()))
		pairs.insert(3 if _tier.item_count > 0 else 2, ["Range", _range])
	for i in waves_choices.size():
		_waves.add_item(str((waves_choices[i] as Dictionary)["label"]))
		_waves.set_item_metadata(i, str((waves_choices[i] as Dictionary)["id"]))
		if str((waves_choices[i] as Dictionary)["id"]) == default_waves:
			_waves.select(i)
	if _waves.item_count > 0:
		pairs.append(["Waves", _waves])
	if _teams.item_count > 0:
		pairs.insert(1, ["Teams", _teams])
	if not _maps.is_empty():
		for i in _maps.size():
			_map.add_item(String(_maps[i]["label"]))
			if _maps[i]["id"] == default_map:
				_map.select(i)
		_map.item_selected.connect(func(i: int) -> void:
			_fill_starts(db.map(String(_maps[i]["id"])), String(_maps[i]["default_start"]))
			_sync_mode())
		pairs.push_front(["Map", _map])
	for pair: Array in pairs:
		if pair[1] == _mode:
			_mode.select(maxi(_mode_index(default_mode), 0))
		var l := _teams_label if pair[1] == _teams else (_tier_label if pair[1] == _tier else (_range_label if pair[1] == _range else (_waves_label if pair[1] == _waves else Label.new())))
		l.text = pair[0]
		var cell := HBoxContainer.new()   # label and option wrap together
		cell.add_theme_constant_override("separation", 12)
		row.add_child(cell)
		cell.add_child(l)
		var o: OptionButton = pair[1]
		o.custom_minimum_size = Vector2(220, 0)
		cell.add_child(o)
		o.visibility_changed.connect(func() -> void: cell.visible = o.visible)   # a hidden option takes its label and its gap with it
	_teams_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_teams_note.add_theme_font_size_override("font_size", 14)
	box.add_child(_teams_note)
	var help := Label.new()
	var keys: Dictionary = abilities_cfg.get("keys", {"Q": "Q", "E": "E"})
	_sandbox.changed.connect(func() -> void:   # a match needs two sides: the opponent follows the player's pick (a skirmish picks its bots' tanks itself)
		if selected_mode() == "match" and MatchPick.fix_opponent(_db, settings) != "":
			_sandbox.refresh())
	var picks: Array = abilities_cfg.get("pick_keys", ["1", "2", "3"])
	help.text = ("W/S drive, A/D turn (F1: screen-relative scheme)   Mouse aims   LMB fire   RMB look further   Wheel zoom\n" \
			+ "%s / %s abilities   C then %s-%s pick a crew skill (picks wait)   F2 third person   F3 bot debug   F4 hit boxes   R restart   Esc menu\n" \
			% [keys["Q"], keys["E"], picks[0], picks[picks.size() - 1]]) \
			+ "Match mode: you start in a tier 0 tank, B opens the shop at your HQ, keys 1-4 use items; Teams: you + bot allies vs bots\n" \
			+ "Skirmish: no waves, no gold; you + bot allies vs bots in tanks of the chosen Tier (the opponent tank pick is not used); first team to the kill score wins"
	help.add_theme_font_size_override("font_size", 14)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(help)
	var go := Button.new()
	go.text = "Start"
	go.custom_minimum_size = Vector2(0, 40)
	go.pressed.connect(func() -> void:
		start_requested.emit(settings.player.tank_id, settings.bot.tank_id, _start.get_item_text(_start.selected),
			_selected_opponent()))
	var go_row := HBoxContainer.new()   # Start stays the big primary button; the garage entry is a small plain one beside it
	go_row.add_theme_constant_override("separation", 12)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go_row.add_child(go)
	garage_button = Button.new()
	garage_button.text = "Modular garage"
	garage_button.tooltip_text = "Open the modular garage playground (test screen, no match)"
	garage_button.custom_minimum_size = Vector2(160, 40)
	garage_button.pressed.connect(open_garage)
	go_row.add_child(garage_button)
	box.add_child(go_row)
	if selected_mode() == "match":
		_pick_match_map(not map_supports_match(selected_map()))   # a given map that hosts a match stays (the Teams size is capped instead); else the first map for the default Teams (lanes_03, 3v3)
	elif selected_mode() == "skirmish" and not map_supports_skirmish(selected_map()):
		_pick_skirmish_map()
	_sync_mode()
	go.grab_focus.call_deferred()


## Opens the modular garage playground (a test screen, no match): emits [signal garage_requested], then switches to
## [constant GARAGE_ENTRY_SCENE] unless [member switch_scene_on_garage] is off (tests).
func open_garage() -> void:
	garage_requested.emit()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # the playground is all buttons: the pointer must be free on arrival
	if switch_scene_on_garage and is_inside_tree():
		get_tree().change_scene_to_file(GARAGE_ENTRY_SCENE)


func _selected_opponent() -> String:
	return String(_opponent.get_item_metadata(_opponent.selected))


## The chosen Tier (the tier of the bots' tanks in Mode Skirmish; `skirmish_tier` without a Tier option).
func selected_tier() -> int:
	return skirmish_tier if _tier.item_count == 0 else int(_tier.get_item_metadata(maxi(_tier.selected, 0)))


## The chosen Range preset id (`short` / `medium` / `long`; "short" without a Range option, i.e. without `rules/ranges.json`).
func selected_range() -> String:
	return RangePresets.DEFAULT if _range.item_count == 0 else String(_range.get_item_metadata(maxi(_range.selected, 0)))


## The chosen Waves id (`off`, `light`, `normal`); without a Waves option (no `waves` choices in the data) [member default_waves]. Only used in Mode Match.
func selected_waves() -> String:
	return default_waves if _waves.item_count == 0 else String(_waves.get_item_metadata(maxi(_waves.selected, 0)))


## The index of Mode [param mode] in the Mode option (-1 when it is not offered).
func _mode_index(mode: String) -> int:
	for i in _mode.item_count:
		if String(_mode.get_item_metadata(i)) == mode:
			return i
	return -1


## The chosen Teams id (`1v1`, `2v2`, `3v3`, `5v5`; "" without a Teams option). Only used in Modes Match and Skirmish.
func selected_teams() -> String:
	return "" if _teams.item_count == 0 else String(_teams.get_item_metadata(maxi(_teams.selected, 0)))


## Teams is shown for Mode Match only, and greyed while the Opponent is `none` (a one-seat match). Sizes with more seats per team
## than the map's [member match_start] has places for that team are greyed (with the reason below the row) and a greyed choice
## falls back to the largest size that fits, so Start never fails on a map too small for it.
func _sync_teams() -> void:
	var match_on := selected_mode() == "match" or selected_mode() == "skirmish"   # (both use the Teams option)
	_teams_label.visible = match_on
	_teams.visible = match_on
	_teams.disabled = Opponent.is_none(_selected_opponent())
	var cap := max_per_team(selected_map())
	var best := -1
	for i in _teams.item_count:
		var fits := cap < 0 or MatchTeams.per_team(String(_teams.get_item_metadata(i))) <= cap
		_teams.set_item_disabled(i, not fits)
		if fits:
			best = i
	if _wanted_teams >= 0 and _wanted_teams < _teams.item_count and not _teams.is_item_disabled(_wanted_teams):
		_teams.select(_wanted_teams)
	elif _teams.item_count > 0 and _teams.is_item_disabled(maxi(_teams.selected, 0)) and best >= 0:
		_teams.select(best)
	var too_big := cap >= 0 and best < _teams.item_count - 1
	_teams_note.visible = match_on and too_big
	_teams_note.text = "%s: match not ready yet for bigger teams (%d HQ start place%s per team)" \
			% [selected_map(), cap, "" if cap == 1 else "s"] if too_big else ""


## The seats per team the map [param map_id] can host in a match: the fewest places any team has in its [member match_start] start
## (-1 = no cap known: no [member match_start], or the map lacks that start).
func max_per_team(map_id: String) -> int:
	var start := String(skirmish_cfg.get("start", match_start)) if _last_mode == "skirmish" else match_start   # the start whose places the mode uses
	if start == "" or _db == null or not _db.has_map(map_id):
		return -1
	var places: Variant = (_db.map(map_id).get("starts", {}) as Dictionary).get(start, null)
	if not (places is Array):
		return -1
	var per_team: Dictionary = {}
	for p: Variant in places:
		if p is Dictionary:
			var team := int((p as Dictionary).get("team", -1))
			per_team[team] = int(per_team.get(team, 0)) + 1
	if per_team.size() < 2:
		return 0   # a match needs places for both teams
	var low := 1 << 30
	for team: int in per_team:
		low = mini(low, int(per_team[team]))
	return low


## The panel's title for [param mode] (`duel` / `match` / `skirmish`).
static func title_text(mode: String) -> String:
	return "PANZER LANES \u00b7 %s" % mode.to_upper()


## The title label's text (a test seam).
func title() -> String:
	return _title.text


## `duel` or `match`: the chosen Mode (`match` only while the chosen map supports it).
func selected_mode() -> String:
	return String(_mode.get_item_metadata(_mode.selected))


## True when the map [param map_id] is offered in match mode ([method MapMath.supports_match] of its data).
func map_supports_match(map_id: String) -> bool:
	return _db != null and _db.has_map(map_id) and MapMath.supports_match(_db.map(map_id))


## Disables Match for a map that cannot run it (falling back to Duel) and fixes the Start option while Match is chosen (a match
## always starts at the HQs).
func _sync_mode() -> void:
	var can := map_supports_match(selected_map() if not _maps.is_empty() else "") and max_per_team(selected_map()) != 0
	_mode.set_item_disabled(1, not can and _first_match_map() < 0)   # Match stays offered while some map can host it
	if not can and selected_mode() == "match":
		_mode.select(0)
	if _mode.item_count > 2:   # Skirmish needs `hq` start places for both teams (no lanes, HQs or depots)
		var sk_ok := map_supports_skirmish(selected_map() if not _maps.is_empty() else "")
		_mode.set_item_disabled(2, not sk_ok and _first_skirmish_map() < 0)
		if not sk_ok and selected_mode() == "skirmish":
			_mode.select(0)
	_last_mode = selected_mode()
	_title.text = title_text(_last_mode)
	_start.disabled = selected_mode() == "match" or selected_mode() == "skirmish"
	_tier_label.visible = selected_mode() == "skirmish"
	_tier.visible = selected_mode() == "skirmish"
	_waves_label.visible = selected_mode() == "match"   # the waves of a lane match only
	_waves.visible = selected_mode() == "match"
	_range_label.visible = true   # every mode has the Range option (ADR 0045: the lane match too)
	_range.visible = true
	_sync_teams()
	_sync_match_pick(selected_mode() == "match")


## True when [param map_id] has places for both teams in the Skirmish start (`skirmish_cfg.start`, the tanks start and respawn there).
func map_supports_skirmish(map_id: String) -> bool:
	if skirmish_cfg.is_empty() or _db == null or not _db.has_map(map_id):
		return false
	var places: Variant = (_db.map(map_id).get("starts", {}) as Dictionary).get(String(skirmish_cfg["start"]), null)
	if not (places is Array):
		return false
	var teams: Dictionary = {}
	for p: Variant in places:
		if p is Dictionary:
			teams[int((p as Dictionary).get("team", -1))] = true
	return teams.has(0) and teams.has(1)


## Choosing Skirmish moves the Map to the skirmish map of `duel.json` (the Map can be changed afterwards), else to the first map that can host one.
func _pick_skirmish_map() -> void:
	var want := String(skirmish_cfg.get("map", ""))
	for i in _maps.size():
		if String(_maps[i]["id"]) == want and map_supports_skirmish(want):
			_map.select(i)
			_fill_starts(_db.map(want), String(_maps[i]["default_start"]))
			return
	var i := _first_skirmish_map()
	if i >= 0 and not map_supports_skirmish(selected_map()):
		_map.select(i)
		_fill_starts(_db.map(String(_maps[i]["id"])), String(_maps[i]["default_start"]))


## The index in the Map list of the first map that can host a skirmish (-1 = none).
func _first_skirmish_map() -> int:
	for i in _maps.size():
		if map_supports_skirmish(String(_maps[i]["id"])):
			return i
	return -1


## Choosing Match on a map that cannot host it (or, with [param by_teams], not the wanted Teams size) moves the Map to the first one
## that can.
func _pick_match_map(by_teams: bool = true) -> void:
	var cur := selected_map()
	var want := 1
	if by_teams and _wanted_teams >= 0 and _wanted_teams < _teams.item_count:
		want = MatchTeams.per_team(String(_teams.get_item_metadata(_wanted_teams)))
	if cur == "" or (map_supports_match(cur) and (max_per_team(cur) < 0 or max_per_team(cur) >= want)):
		return
	var i := _first_match_map(want)
	if i < 0:
		i = _first_match_map()
	if i >= 0:
		_map.select(i)
		_fill_starts(_db.map(String(_maps[i]["id"])), String(_maps[i]["default_start"]))


## The index in the Map list of the first map that hosts a match with [param per_team] seats per team (-1 = none).
func _first_match_map(per_team: int = 1) -> int:
	for i in _maps.size():
		var id := String(_maps[i]["id"])
		var cap := max_per_team(id)
		if map_supports_match(id) and cap != 0 and (cap < 0 or cap >= per_team):
			return i
	return -1


## Mode Match: the player's list shows only the tier 0 families in their stock configuration (the pick decides the side), the opponent
## moves to the other side when it is on yours; back in Duel the player's earlier tank and loadout come back.
func _sync_match_pick(on: bool) -> void:
	if _db == null or settings == null:
		return
	var ids := MatchPick.tier0_ids(_db)
	if on:
		if _saved_player == null:
			_saved_player = settings.player.duplicate_seat()
		if not ids.has(settings.player.tank_id) and not ids.is_empty():
			MatchPick.set_stock_tank(_db, settings.player, ids[0])
		else:
			SandboxSettings.set_loadout(_db, settings.player, {})
		MatchPick.fix_opponent(_db, settings)
		_sandbox.set_player_only_tanks(ids)
	else:
		_sandbox.set_player_only_tanks(PackedStringArray())
		if _saved_player != null:
			var s := settings.player
			s.tank_id = _saved_player.tank_id
			s.configuration = _saved_player.configuration
			s.gun = _saved_player.gun
			s.hull = _saved_player.hull
			s.ammo = _saved_player.ammo
			_saved_player = null
			_sandbox.refresh()


## The id of the chosen map ("" without a Map option).
func selected_map() -> String:
	return "" if _maps.is_empty() else String(_maps[maxi(_map.selected, 0)]["id"])


## Refills the Start list with the scenarios of [param map_dict] (a raw `maps/<id>.json`), sorted, selecting [param pick].
func _fill_starts(map_dict: Dictionary, pick: String) -> void:
	_start.clear()
	var names: Array = (map_dict["starts"] as Dictionary).keys()
	names.sort()
	for i in names.size():
		_start.add_item(String(names[i]))
		if names[i] == pick:
			_start.select(i)


## Shows the current [member settings] in the controls (after the duel changed them, e.g. from command-line loadouts).
func refresh() -> void:
	_sandbox.refresh()
