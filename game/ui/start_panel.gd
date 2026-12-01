class_name StartPanel
extends PanelContainer
## Start screen of the duel: the tank sandbox ([SandboxPanel]: tank, configuration, gun, kit, engine, crew and the switches
## of your tank and of the opponent's), the map, its start and the opponent (nobody, still target or a bot level), then Start.
## Choosing a map refills the Start list with that map's scenarios ([method selected_map] tells the duel which map).
## The choices live in [member settings] (edited in place); [signal start_requested] carries the tanks, start and opponent as
## before, the duel reads the rest from the settings.

signal start_requested(player_tank: String, target_tank: String, start: String, opponent: String)

## The sandbox choices (the duel's own instance when [method setup] got one).
var settings: SandboxSettings = null
var _sandbox: SandboxPanel = SandboxPanel.new()
var _db: DataDB = null
var _maps: Array[Dictionary] = []   # [method MapMath.map_choices]
var _map: OptionButton = OptionButton.new()
var _start: OptionButton = OptionButton.new()
var _opponent: OptionButton = OptionButton.new()
var _mode: OptionButton = OptionButton.new()   # Duel | Match (match mode, the Phase 3 match core)
var _teams: OptionButton = OptionButton.new()   # Mode Match: 1v1 | 3v3 | 5v5 (`duel.json` `teams`), shown for Match only
var _teams_label: Label = Label.new()
var _wanted_teams: int = -1   # the Teams entry last picked (or the default): it comes back on a map that fits it
var _teams_note: Label = Label.new()   # why some Teams sizes are greyed on the chosen map ("front_01: 1 HQ place per team")
## The map start a match uses (`duel.json` `match_start`, set before [method setup]); its places per team cap the Teams sizes
## ("" = no cap).
var match_start: String = ""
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
	_opponent.item_selected.connect(func(_i: int) -> void:
		_sandbox.set_opponent_enabled(not Opponent.is_none(_selected_opponent()))
		_sync_teams())
	_sandbox.set_opponent_enabled(not Opponent.is_none(default_opponent))
	var pairs: Array = [["Start", _start], ["Opponent", _opponent]]
	_mode.add_item("Duel")
	_mode.set_item_metadata(0, "duel")
	_mode.add_item("Match")
	_mode.set_item_metadata(1, "match")
	_mode.item_selected.connect(func(i: int) -> void:
		if i == 1:
			_pick_match_map()
		_sync_mode())
	pairs.push_front(["Mode", _mode])
	for i in teams_choices.size():
		_teams.add_item(str((teams_choices[i] as Dictionary)["label"]))
		_teams.set_item_metadata(i, str((teams_choices[i] as Dictionary)["id"]))
		if str((teams_choices[i] as Dictionary)["id"]) == default_teams:
			_teams.select(i)
	_wanted_teams = _teams.selected
	_teams.item_selected.connect(func(i: int) -> void: _wanted_teams = i)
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
			_mode.select(1 if default_mode == "match" else 0)
		var l := _teams_label if pair[1] == _teams else Label.new()
		l.text = pair[0]
		row.add_child(l)
		var o: OptionButton = pair[1]
		o.custom_minimum_size = Vector2(220, 0)
		row.add_child(o)
	_teams_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_teams_note.add_theme_font_size_override("font_size", 14)
	box.add_child(_teams_note)
	var help := Label.new()
	var keys: Dictionary = abilities_cfg.get("keys", {"Q": "Q", "E": "E"})
	_sandbox.changed.connect(func() -> void:   # a match needs two sides: the opponent follows the player's pick
		if selected_mode() == "match" and MatchPick.fix_opponent(_db, settings) != "":
			_sandbox.refresh())
	var picks: Array = abilities_cfg.get("pick_keys", ["1", "2", "3"])
	help.text = ("W/S drive, A/D turn (F1: screen-relative scheme)   Mouse aims   LMB fire   RMB look further   Wheel zoom\n" \
			+ "%s / %s abilities   %s-%s pick a crew skill on level-up   F2 third person   F3 bot debug   F4 hit boxes   R restart   Esc menu\n" \
			% [keys["Q"], keys["E"], picks[0], picks[picks.size() - 1]]) \
			+ "Match mode: you start in a tier 0 tank, B opens the shop at your HQ, keys 1-4 use items; Teams: you + bot allies vs bots"
	help.add_theme_font_size_override("font_size", 14)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(help)
	var go := Button.new()
	go.text = "Start"
	go.custom_minimum_size = Vector2(0, 40)
	go.pressed.connect(func() -> void:
		start_requested.emit(settings.player.tank_id, settings.bot.tank_id, _start.get_item_text(_start.selected),
			_selected_opponent()))
	box.add_child(go)
	if selected_mode() == "match":
		_pick_match_map(false)   # a given map that hosts a match stays (the Teams size is capped instead)
	_sync_mode()
	go.grab_focus.call_deferred()


func _selected_opponent() -> String:
	return String(_opponent.get_item_metadata(_opponent.selected))


## The chosen Teams id (`1v1`, `3v3`, `5v5`; "" without a Teams option). Only used in Mode Match.
func selected_teams() -> String:
	return "" if _teams.item_count == 0 else String(_teams.get_item_metadata(maxi(_teams.selected, 0)))


## Teams is shown for Mode Match only, and greyed while the Opponent is `none` (a one-seat match). Sizes with more seats per team
## than the map's [member match_start] has places for that team are greyed (with the reason below the row) and a greyed choice
## falls back to the largest size that fits, so Start never fails on a map too small for it.
func _sync_teams() -> void:
	var match_on := selected_mode() == "match"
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
	if match_start == "" or _db == null or not _db.has_map(map_id):
		return -1
	var places: Variant = (_db.map(map_id).get("starts", {}) as Dictionary).get(match_start, null)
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
	if not can and _mode.selected == 1:
		_mode.select(0)
	_start.disabled = selected_mode() == "match"
	_sync_teams()
	_sync_match_pick(selected_mode() == "match")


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
			s.kit = _saved_player.kit
			s.engine = _saved_player.engine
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
