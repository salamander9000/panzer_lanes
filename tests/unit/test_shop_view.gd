extends GutTest
## The view half of the match economy and shop (game/): the pure helpers ([ShopModel], [MatchPick]), the player's queued
## shop / item commands, the start panel's tier 0 pick in Mode Match, and the duel scene driving the shop (open, buy, the tank view set up
## again after `equipped`, keys). The rules are tested in tests/sim/ (shop, economy, items).

var _db: DataDB
var _hud: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_hud = _db.view("hud")


func _fresh_duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	return duel


## Starts a lanes_01 match through the start panel (Mode Match) with the given tanks (default: no opponent seat).
func _start_match(duel: Node, player: String = "stuart", target: String = "pz2", opponent: String = "none") -> void:
	var panel: StartPanel = duel._start_panel
	var maps: Array[Dictionary] = duel._maps
	for i in maps.size():
		if maps[i]["id"] == "lanes_01":
			panel._map.select(i)
			panel._map.item_selected.emit(i)
	panel._mode.select(1)
	panel._mode.item_selected.emit(1)
	duel._on_start_requested(player, target, "hq", opponent)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


# --- offer states and words --------------------------------------------------------------------------------------------

func test_offer_state_follows_the_sims_reason() -> void:
	assert_eq(ShopModel.offer_state({"active": true, "owned": true, "reason": "owned"}), ShopModel.ACTIVE)
	assert_eq(ShopModel.offer_state({"equipped": true, "owned": true, "reason": "owned"}), ShopModel.ACTIVE)
	assert_eq(ShopModel.offer_state({"owned": true, "active": false, "reason": ""}), ShopModel.OWNED, "owned and switchable")
	assert_eq(ShopModel.offer_state({"owned": true, "active": false, "reason": "cap"}), ShopModel.LOCKED, "owned but the cap says no")
	assert_eq(ShopModel.offer_state({"owned": false, "reason": ""}), ShopModel.BUYABLE)
	assert_eq(ShopModel.offer_state({"owned": false, "reason": "gold"}), ShopModel.LOCKED)
	assert_eq(ShopModel.offer_state({"planned": true, "reason": "planned"}), ShopModel.PLANNED)


func test_reason_texts_come_from_the_data_and_fill_their_numbers() -> void:
	var r: Dictionary = _hud["shop"]["reasons"]
	assert_eq(ShopModel.reason_text("", r), "")
	assert_eq(ShopModel.reason_text("cap", r), "role full")
	assert_eq(ShopModel.reason_text("planned", r), "later")
	assert_eq(ShopModel.reason_text("gold", r, {"need_gold": 120}), "need 120 more")
	assert_eq(ShopModel.reason_text("gold", r, {"need_gold": -5}), "need 0 more", "never negative")
	assert_eq(ShopModel.reason_text("requires", r, {"requires_name": "L/43"}), "needs L/43")
	assert_eq(ShopModel.reason_text("something_new", r), "something_new", "an unknown reason shows itself")


func test_button_lines_for_each_state() -> void:
	var lines: Dictionary = _hud["shop"]["lines"]
	var r: Dictionary = _hud["shop"]["reasons"]
	assert_eq(ShopModel.line_for({"active": true, "owned": true, "reason": "owned", "price": 0}, 0, lines, r), "driving")
	assert_eq(ShopModel.line_for({"equipped": true, "owned": true, "reason": "owned", "price": 0}, 0, lines, r), "equipped")
	assert_eq(ShopModel.line_for({"active": false, "owned": true, "reason": "", "price": 300}, 0, lines, r), "owned - switch")
	assert_eq(ShopModel.line_for({"owned": true, "reason": "", "price": 0, "equipped": false}, 0, lines, r), "owned")
	assert_eq(ShopModel.line_for({"owned": false, "reason": "", "price": 300}, 500, lines, r), "300 gold")
	assert_eq(ShopModel.line_for({"owned": false, "reason": "gold", "price": 300}, 180, lines, r), "need 120 more")
	assert_eq(ShopModel.line_for({"owned": false, "reason": "cap", "price": 800}, 900, lines, r), "800 - role full")
	assert_eq(ShopModel.line_for({"planned": true, "reason": "planned", "price": -1}, 900, lines, r), "later")
	assert_eq(ShopModel.line_for({"owned": false, "reason": "requires", "price": 100, "equipped": false}, 900, lines, r, {"requires_name": "Gun A"}), "needs Gun A")


func test_grid_rows_have_six_tiers_and_every_role_column() -> void:
	var m := _match_with_economy()
	var rows := ShopModel.grid_rows(Shop.tank_grid(m.state, _db, m.state.tanks[0]), Shop.ROLES)
	assert_eq(rows.size(), 6)
	for row in rows:
		assert_eq((row["cells"] as Array).size(), Shop.ROLES.size())
	var found := false
	for c: Dictionary in rows[0]["cells"]:
		for o: Dictionary in c["offers"]:
			if o["family"] == "stuart":
				found = true
				assert_eq(c["role"], o["role"], "the family sits in the column of its role")
	assert_true(found, "the tier 0 family of the own side is in row 0")
	# an offer whose role has no column is kept in the first column
	var odd: Array[Dictionary] = [{"light": [], "medium": [], "heavy": [], "td": [], "support": [], "": [{"family": "x"}]}]
	var r2 := ShopModel.grid_rows(odd, Shop.ROLES)
	assert_eq(((r2[0]["cells"] as Array)[0]["offers"] as Array).size(), 1)


func _match_with_economy() -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "stuart")
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray())
	return m


# --- gold popups and the tier notice -----------------------------------------------------------------------------------

func test_popups_of_one_reason_within_a_few_ticks_are_summed() -> void:
	var cfg: Dictionary = _hud["economy"]["popup"]
	var list: Array[Dictionary] = []
	ShopModel.add_popup(list, "depot", 10, Vector2(5, 5), 300, cfg)
	ShopModel.add_popup(list, "depot", 10, Vector2(90, 5), 300, cfg)   # a second depot paying the same tick: one line (+20)
	assert_eq(list.size(), 1)
	assert_eq(ShopModel.popup_text(list[0], cfg), "+20 depot")
	ShopModel.add_popup(list, "depot", 10, Vector2.ZERO, 300 + int(cfg["merge_ticks"]) + 1, cfg)   # a later payment: its own line
	assert_eq(list.size(), 2)
	ShopModel.add_popup(list, "bounty", 110, Vector2.ZERO, 300, cfg)
	assert_eq(list.size(), 3, "another reason never merges")
	assert_eq(ShopModel.popup_text(list[2], cfg), "+110 bounty")


func test_world_popups_merge_only_when_close() -> void:
	var cfg: Dictionary = _hud["economy"]["popup"]
	assert_true(ShopModel.is_world("wave", cfg))
	assert_false(ShopModel.is_world("bounty", cfg))
	var list: Array[Dictionary] = []
	ShopModel.add_popup(list, "wave", 30, Vector2(0, 0), 10, cfg)
	ShopModel.add_popup(list, "wave", 20, Vector2(float(cfg["merge_radius_m"]), 0), 10, cfg)   # exactly at the radius: merged
	assert_eq(list.size(), 1)
	assert_eq(ShopModel.popup_text(list[0], cfg), "+50")
	ShopModel.add_popup(list, "wave", 40, Vector2(float(cfg["merge_radius_m"]) + 0.5, 0), 10, cfg)
	assert_eq(list.size(), 2, "a kill further away floats on its own")


func test_popups_age_out_by_their_kind() -> void:
	var cfg: Dictionary = _hud["economy"]["popup"]
	var list: Array[Dictionary] = []
	ShopModel.add_popup(list, "wave", 30, Vector2.ZERO, 0, cfg)
	ShopModel.add_popup(list, "depot", 10, Vector2.ZERO, 0, cfg)
	ShopModel.age_popups(list, float(cfg["world_s"]) - 0.01, cfg)
	assert_eq(list.size(), 2)
	ShopModel.age_popups(list, 0.02, cfg)
	assert_eq(list.size(), 1, "the world popup is gone, the line (longer life) stays")
	assert_eq(list[0]["reason"], "depot")
	ShopModel.age_popups(list, float(cfg["line_s"]), cfg)
	assert_true(list.is_empty())


# --- the start pick ----------------------------------------------------------------------------------------------------

func test_match_pick_lists_the_tier_0_families_of_both_sides() -> void:
	var ids := MatchPick.tier0_ids(_db)
	assert_true(ids.size() >= 2)
	var sides: Dictionary = {}
	for id in ids:
		assert_eq(int(_db.tank(id)["tier"]), 0, "%s is tier 0" % id)
		sides[MatchPick.side_of(_db, id)] = true
	assert_true(sides.has("allies") and sides.has("germany"), "both sides can be picked")
	assert_false(ids.has("pz4g") or ids.has("m4_75"), "no higher tier")


func test_match_pick_moves_an_opponent_on_the_players_side() -> void:
	var s := SandboxSettings.defaults(_db)
	MatchPick.set_stock_tank(_db, s.player, "stuart")
	SandboxSettings.set_tank(_db, s.bot, "m4_75")   # allies too
	var new_bot := MatchPick.fix_opponent(_db, s)
	assert_eq(MatchPick.side_of(_db, new_bot), "germany")
	assert_eq(s.bot.tank_id, new_bot)
	assert_eq(MatchPick.fix_opponent(_db, s), "", "already on the other side: nothing to do")
	MatchPick.set_stock_tank(_db, s.player, "pz2")
	assert_eq(MatchPick.side_of(_db, MatchPick.fix_opponent(_db, s)), "allies", "the pick decides the side")
	assert_false(MatchPick.set_stock_tank(_db, s.player, "no_such_tank"))


func test_set_stock_tank_drops_the_duel_loadout() -> void:
	var s := SandboxSettings.defaults(_db)
	SandboxSettings.set_tank(_db, s.player, "pz4g")
	assert_eq(s.player.configuration, "long_75", "the duel default")
	MatchPick.set_stock_tank(_db, s.player, "pz4g")
	assert_eq(s.player.configuration, TankConfigs.stock_id(_db.tank("pz4g")))
	assert_eq(s.player.gun, TankConfigs.stock_gun_id(_db.tank("pz4g"), s.player.configuration))


func test_cli_tank_applies_before_the_loadout() -> void:   # B302: `--tank=stug3 --loadout-player=configuration=stuh_42`
	var s := SandboxSettings.defaults(_db)   # the default player is pz4g: stuh_42 does not exist on it
	assert_eq(MatchPick.apply_cli_player(_db, s.player, "stug3", {"configuration": "stuh_42"}), PackedStringArray())
	assert_eq(s.player.tank_id, "stug3")
	assert_eq(s.player.configuration, "stuh_42")
	assert_eq(s.player.gun, SandboxSettings.config_gun(_db, "stug3", "stuh_42"), "the configuration's gun")


func test_cli_loadout_alone_and_tank_alone_and_bad_values() -> void:
	var s := SandboxSettings.defaults(_db)
	assert_eq(MatchPick.apply_cli_player(_db, s.player, "stug3", {}), PackedStringArray())
	assert_eq(s.player.configuration, TankConfigs.stock_id(_db.tank("stug3")), "the tank alone is stock")
	assert_eq(MatchPick.apply_cli_player(_db, s.player, "", {"configuration": "stuh_42"}), PackedStringArray(), "no --tank=: over the seat's tank")
	assert_eq(s.player.configuration, "stuh_42")
	var bad := MatchPick.apply_cli_player(_db, s.player, "no_such_tank", {"configuration": "stuh_42"})
	assert_eq(bad.size(), 1)
	assert_true(bad[0].contains("unknown tank"), bad[0])
	assert_eq(s.player.tank_id, "stug3", "an unknown tank leaves the seat alone")
	var wrong := MatchPick.apply_cli_player(_db, s.player, "pz4g", {"configuration": "stuh_42"})
	assert_eq(wrong.size(), 1, "a configuration of another tank is still refused")
	assert_true(wrong[0].begins_with("--loadout-player: "), wrong[0])
	assert_eq(s.player.tank_id, "pz4g")


func test_start_panel_match_mode_shows_only_tier_0_for_the_player() -> void:
	var duel := _fresh_duel()
	var panel: StartPanel = duel._start_panel
	var player_tank: OptionButton = panel._sandbox._player._tank
	var bot_tank: OptionButton = panel._sandbox._bot._tank
	var all_before := player_tank.item_count
	assert_true(all_before > 4, "duel mode lists every family")
	for i in duel._maps.size():
		if duel._maps[i]["id"] == "lanes_01":
			panel._map.select(i)
			panel._map.item_selected.emit(i)
	panel._mode.select(1)
	panel._mode.item_selected.emit(1)
	var ids := MatchPick.tier0_ids(_db)
	assert_eq(player_tank.item_count, ids.size())
	for i in player_tank.item_count:
		assert_true(ids.has(String(player_tank.get_item_metadata(i))))
	assert_true(ids.has(duel.settings.player.tank_id), "the player's seat is a tier 0 family")
	assert_ne(MatchPick.side_of(_db, duel.settings.bot.tank_id), MatchPick.side_of(_db, duel.settings.player.tank_id))
	assert_eq(bot_tank.item_count, all_before, "the opponent's list stays as it is")
	assert_true(panel._sandbox._player._config.disabled, "the loadout is fixed: the shop buys the rest")
	panel._mode.select(0)   # back to Duel: the earlier pick and the full list return
	panel._mode.item_selected.emit(0)
	assert_eq(player_tank.item_count, all_before)
	assert_eq(duel.settings.player.tank_id, _db.view("duel")["default_player_tank"])
	assert_false(panel._sandbox._player._config.disabled)


# --- the player's commands -----------------------------------------------------------------------------------------------

func test_shop_and_item_requests_go_out_one_per_tick_in_order() -> void:
	var m := _match_with_economy()
	var pc := PlayerController.new()
	pc.queue_shop("buy_item", "", "repair_kit")
	pc.queue_shop("sell_item", "", "", 2)
	pc.queue_item(3)
	pc.queue_item(0)
	var c1 := pc.command_for(m, 0)
	assert_eq([c1.shop_action, c1.shop_id, c1.use_item], ["buy_item", "repair_kit", 3])
	var c2 := pc.command_for(m, 0)
	assert_eq([c2.shop_action, c2.shop_slot, c2.use_item], ["sell_item", 2, 0])
	var c3 := pc.command_for(m, 0)
	assert_eq([c3.shop_action, c3.use_item], ["", -1], "cleared once sent")
	pc.queue_shop("buy_tank", "", "pz2")
	pc.clear_queued()
	assert_eq(pc.command_for(m, 0).shop_action, "")
	pc.enabled = false
	pc.queue_item(1)
	pc.enabled = true
	assert_eq(pc.command_for(m, 0).use_item, -1, "ignored while disabled")


func test_queues_are_capped() -> void:
	var m := _match_with_economy()
	var pc := PlayerController.new()
	for i in 10:
		pc.queue_item(i % 4)
	var sent := 0
	for i in 10:
		if pc.command_for(m, 0).use_item >= 0:
			sent += 1
	assert_eq(sent, PlayerController.MAX_QUEUED_ACTIONS)


# --- the item slots of the tank cluster ----------------------------------------------------------------------------------------

func test_a_click_on_a_cluster_item_slot_queues_that_item_use() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	var cluster: TankCluster = duel._hud.cluster()
	var slots: Array[Rect2] = cluster._lay["items"]
	assert_eq(slots.size(), 6, "the match gives six inventory slots (ADR 0040)")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = slots[2].get_center()
	cluster._gui_input(click)
	assert_eq(duel._player._item_queue, [2], "slot 3 was queued for the next command")
	click.position = (cluster._lay["q"] as Rect2).get_center()
	cluster._gui_input(click)
	assert_eq(duel._player._item_queue, [2], "a click on a Q / E tile uses no item")


func test_the_alt_item_bonus_block_is_a_keepout_for_the_edge_arrows_only_while_it_is_up() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	var hud: Hud = duel._hud
	var m: Match = duel._match
	var e := m.state.tanks[duel._player_id].econ
	e.slot_item[0] = "sandbags"
	e.slot_count[0] = 1
	var alt := hud.alt_panel()
	alt.set_shown(true)
	var rect := alt.bonus_rect()
	assert_true(rect.has_area(), "Alt held with a stat item: the block is up")
	assert_true(hud.hud_keepouts().has(rect), "and an edge arrow keeps off it")
	alt.set_shown(false)
	assert_false(hud.hud_keepouts().has(rect), "Alt released: not a keepout any more")


# --- the duel scene --------------------------------------------------------------------------------------------------------

func test_shop_opens_anywhere_follows_the_radius_and_closes_when_dying() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	var m: Match = duel._match
	var own := m.state.tanks[0]
	assert_true(Shop.in_range(m.state, own), "a match starts at the HQ")
	assert_true(duel._open_shop())
	assert_true(duel._shop.is_open())
	assert_false(duel._shop.view_only(), "at the HQ it buys")
	assert_false(duel._player.fire_held)
	duel._step_once()
	assert_true(duel._shop.is_open(), "still in range: stays open")
	own.pos = own.pos + Vector2(500, 0)   # a debug placement far from the HQ
	duel._step_once()
	assert_true(duel._shop.is_open(), "leaving the radius no longer closes it")
	duel._shop._refresh_now()
	assert_true(duel._shop.view_only(), "it is view only now")
	duel._close_shop()
	assert_true(duel._open_shop(), "it opens away from the HQ too")
	assert_true(duel._shop.view_only())
	own.alive = false
	duel._shop_events([] as Array[SimEvent])
	assert_false(duel._shop.is_open(), "a dead tank closes it")
	assert_false(duel._open_shop(), "and has no shop")
	own.pos = m.state.map.objectives_of_kind(&"hq")[0].pos
	assert_true(duel._open_shop() or not own.alive)
	duel._close_shop()
	assert_false(duel._shop.is_open())


func test_b_key_toggles_the_shop_and_esc_closes_it() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	assert_true(duel._handle_ability_key(_key(KEY_B)))
	assert_true(duel._shop.is_open())
	assert_true(duel._handle_ability_key(_key(KEY_B)))
	assert_false(duel._shop.is_open())
	duel._open_shop()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	duel._unhandled_input(esc)
	assert_false(duel._shop.is_open(), "Esc closes the shop and does not pause")
	assert_eq(duel._phase, Duel.Phase.PLAYING)


func test_item_keys_use_slots_and_keys_1_to_3_pick_skills_only_while_the_crew_menu_is_open() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	assert_true(duel._handle_ability_key(_key(KEY_4)))
	assert_eq(duel._player.command_for(duel._match, 0).use_item, 3)
	assert_true(duel._handle_ability_key(_key(KEY_2)))
	assert_eq(duel._player.command_for(duel._match, 0).use_item, 1, "key 2 = slot 2")
	var own: TankState = duel._match.state.tanks[0]
	own.crew.offers = ["fast_loader", "gunner"]   # a crew level-up offer is open, the crew menu is not (ADR 0048)
	assert_true(duel._handle_ability_key(_key(KEY_2)))
	var c: TankCommand = duel._player.command_for(duel._match, 0)
	assert_eq(c.use_item, 1, "menu closed: key 2 is still item slot 2")
	assert_eq(c.crew_pick, "", "and picks nothing")
	assert_true(duel._handle_ability_key(_key(KEY_C)), "C opens the crew menu")
	assert_true(duel._hud.crew_menu.is_open())
	assert_true(duel._handle_ability_key(_key(KEY_2)))
	c = duel._player.command_for(duel._match, 0)
	assert_eq(c.use_item, -1, "menu open: the pick wins over the item slot")
	assert_eq(c.crew_pick, "gunner")
	assert_true(duel._handle_ability_key(_key(KEY_4)))
	assert_eq(duel._player.command_for(duel._match, 0).use_item, 3, "key 4 is no entry: it still uses item 4")
	duel._hud.crew_menu.close()


func test_keys_5_and_6_use_the_last_two_slots_and_a_passive_item_says_nothing() -> void:
	var ctl: Dictionary = _db.view("controls")
	assert_eq((ctl["item_keys"] as Array).size(), int(_db.items()["slots"]), "one key per inventory slot")
	assert_eq(ctl["item_keys"], ["1", "2", "3", "4", "5", "6"])
	var duel := _fresh_duel()
	_start_match(duel)
	assert_true(duel._handle_ability_key(_key(KEY_5)))
	assert_eq(duel._player.command_for(duel._match, 0).use_item, 4)
	assert_true(duel._handle_ability_key(_key(KEY_6)))
	assert_eq(duel._player.command_for(duel._match, 0).use_item, 5)
	var texts: Dictionary = _hud["economy"]["texts"]["item_refused"]
	assert_eq(texts["passive"], "", "a passive item (every stat item) refuses its key silently: no toast")
	assert_eq(texts["empty_slot"], "", "and so does an empty slot")


func test_buying_a_configuration_sets_the_tank_view_up_again() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	var m: Match = duel._match
	var own := m.state.tanks[0]
	own.econ.gold = 1000000   # whatever the prices are, the Stuart can afford its second configuration
	own.econ.family(own.tank_id).xp = 1000000.0   # (an XP entry needs tank XP too, once the data has the upgrade tree)
	var offers := Shop.upgrade_offers(m.state, _db, own)
	var cfg_offer := {}
	for o: Dictionary in offers["configurations"]:
		if o["reason"] == "" and not o["equipped"]:
			cfg_offer = o
	assert_false(cfg_offer.is_empty(), "the Stuart has a second configuration to buy")
	var hull_before: Node3D = duel._views[0].hull_root
	var outline_before: ArmourOutline = duel._outline
	duel._player.queue_shop(str(cfg_offer["action"]), str(cfg_offer["kind"]), str(cfg_offer["id"]))
	duel._step_once()
	assert_eq(own.def.loadout["configuration"], cfg_offer["id"], "the sim swapped the def")
	assert_ne(duel._views[0].hull_root, hull_before, "the view was set up again")
	assert_ne(duel._outline, outline_before, "and the armour outline made again")
	assert_true(is_instance_valid(duel._forward) and duel._forward.get_parent() == duel._views[0].hull_root)


func test_gold_events_make_popups_and_a_refusal_a_toast() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	var hud: EconomyHud = duel._econ_hud
	var toasts: Array[String] = []
	hud.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	var ev: Array[SimEvent] = [
		SimEvent.new(5, &"gold", {"tank": 0, "amount": 10, "reason": "depot", "gold": 300, "pos": [1.0, 2.0]}),
		SimEvent.new(5, &"gold", {"tank": 1, "amount": 99, "reason": "depot", "gold": 300, "pos": [1.0, 2.0]}),
		SimEvent.new(5, &"gold", {"tank": 0, "amount": 30, "reason": "wave", "gold": 330, "pos": [3.0, 4.0]}),
		SimEvent.new(5, &"shop_refused", {"tank": 0, "action": "buy_tank", "kind": "", "id": "pz3", "reason": "cap"}),
		SimEvent.new(5, &"item_refused", {"tank": 0, "slot": 3, "reason": "empty_slot"}),
	]
	hud.on_step(ev)
	var cluster: TankCluster = duel._hud.cluster()
	cluster.on_step(ev)   # the Hud hands the same events to the cluster: its gold line takes the non-wave gold
	assert_eq(cluster._lines.size(), 1, "only the own tank's gold, and not the wave gold (that floats in the world)")
	assert_eq(hud._world.size(), 1)
	assert_eq(toasts, ["Team is full in that role"], "an empty slot makes no toast")


func test_the_fight_stays_playable_while_the_drawer_is_open() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	assert_true(duel._open_shop())
	assert_false(duel._virtual_on, "the mouse is free (no captured virtual cursor) while the drawer is open")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	duel._unhandled_input(press)
	assert_true(duel._player.fire_held, "a click on the world (the drawer swallows its own) fires")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	duel._input(release)   # released over the drawer, which swallows the event: the trigger is let go all the same
	assert_false(duel._player.fire_held)
	assert_true(duel._handle_ability_key(_key(KEY_1)), "the item keys still work")
	assert_true(duel._handle_ability_key(_key(KEY_E)), "and the abilities")
	assert_true(duel._handle_ability_key(_key(KEY_B)), "B closes it")
	assert_false(duel._shop.is_open())


func test_over_the_drawer_the_turret_keeps_its_last_aim() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	assert_true(duel._open_shop())
	duel._shop_held_cursor = Vector2(300.0, 200.0)
	duel._shop_pointer_over = true
	assert_eq(duel._frame_cursor(), Vector2(300.0, 200.0), "over the drawer: the cursor of the world side")
	duel._shop_pointer_over = false
	assert_ne(duel._frame_cursor(), Vector2(300.0, 200.0), "beside it: the pointer aims again")
	duel._shop_pointer_over = true
	duel._close_shop()
	assert_false(duel._shop_pointer_over, "closing the drawer forgets the pointer being over it")


func test_the_pointer_does_not_turn_the_third_person_view_while_the_drawer_is_open() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	duel._set_camera_mode(CameraRig.Mode.THIRD_PERSON)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(80.0, 0.0)
	var yaw: float = duel._tp_yaw
	assert_true(duel._open_shop())
	duel._unhandled_input(motion)
	assert_eq(duel._tp_yaw, yaw, "the free pointer of the drawer leaves the view alone")
	duel._close_shop()
	duel._unhandled_input(motion)
	assert_ne(duel._tp_yaw, yaw, "without the drawer it turns it")


func test_tier_rows_show_only_the_tier() -> void:
	var duel := _fresh_duel()
	_start_match(duel)
	var hud: EconomyHud = duel._econ_hud
	var toasts: Array[String] = []
	hud.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	var m: Match = duel._match
	hud.on_step([] as Array[SimEvent])
	m.state.tick = 30 * 60 * 20
	hud.on_step([] as Array[SimEvent])
	assert_eq(toasts, [] as Array[String], "every tier is open from the start: no tier toast")
	assert_true(duel._open_shop())
	var built := 0
	for o in Shop.tank_offers(duel._match.state, _db, duel._match.state.tanks[0]):
		if not o["planned"]:
			built += 1
	assert_eq(duel._shop._tier_labels.size(), built, "one row per built tank")
	var tiers: Array[int] = []
	for l: Label in duel._shop._tier_labels:
		assert_true(l.text.begins_with("T") and l.text.length() == 2, "the tier column names only the tier: %s" % l.text)
		tiers.append(int(l.text.substr(1)))
	var sorted := tiers.duplicate()
	sorted.sort()
	assert_eq(tiers, sorted, "tier order")


func test_bounty_is_added_to_the_kill_feed_line() -> void:
	var duel := _fresh_duel()
	_start_match(duel, "stuart", "pz2", "still")
	var hud: Hud = duel._hud
	hud._on_tank_destroyed({"tank": 1, "by": 0})
	hud._on_bounty({"killer": 0, "victim": 1, "amount": 110, "assists": []})
	var feed := hud.event_feed().model()
	assert_true(feed.text_of(feed.count() - 1).ends_with("+110 gold"), feed.text_of(feed.count() - 1))
	hud._on_tank_destroyed({"tank": 1, "by": -1})
	hud._on_bounty({"killer": -1, "victim": 1, "amount": 110, "assists": []})
	assert_false(feed.text_of(feed.count() - 1).contains("gold"), "a wave kill pays no bounty to a tank")
