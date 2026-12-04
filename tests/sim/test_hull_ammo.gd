extends GutTest
## The shop of the tank upgrade tree, part B (progression overhaul 1b-1d; sim/economy/shop.gd, owned_family.gd, economy.gd `setup_tank`, core/match.gd `_equip`):
## `buy_upgrade` hull and ammo, `equip_ammo`, the remembered round per gun, hull and round restored on a tank switch, ownership of a seat that starts on a later hull
## step or round, the `upgrade_offers` tree shape, the hash and the determinism of a scripted match, shared defs. Lanes_01; tank 0 = Germany `pz2` (at its HQ),
## tank 1 = Allies `stuart`.
##
## Data: [method EconomyTestUtil.hull_db] (the frozen snapshot as a tree data set: `pz2` has hulls `hull_1` free, `hull_2` 30 XP + 50 gold (HP 440, front 45),
## `hull_3` 60 XP + 90 gold (HP 480, front 55); the stock 20 mm gun `kwk38_l55_20` (magazine gun, pen 38) lists `ap_tungsten` (20 XP + 40 gold; pen 52, x0.9); the
## 37 mm `kwk36_l45_37` (40 XP + 60 gold) lists `ap_tungsten` (25 XP + 50) and the HE-kind `he_big` (10 XP + 10). Start gold 250. pz2 hp 360, front 25; the `pz4h` (Phase 1 tank) has no hulls.

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.hull_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(seats: Array = [[0, "pz2"], [1, "stuart"]], db: DataDB = null) -> Match:
	return EconomyTestUtil.new_match(db if db != null else _db, seats, 1, true)


func _do(m: Match, action: String, kind: String = "", id: String = "", tank: int = 0) -> Array[SimEvent]:
	return m.step({tank: EconomyTestUtil.shop_cmd(action, kind, id)})


func _check(m: Match, action: String, kind: String, id: String, tank: int = 0) -> String:
	return Shop.check(m.state, m.state.economy.db, m.state.tanks[tank], action, kind, id)


func _reason(events: Array[SimEvent]) -> String:
	var r := EconomyTestUtil.of(events, &"shop_refused")
	return "" if r.is_empty() else str(r[0].data["reason"])


func _fund(m: Match, xp: float, gold: int, tank: int = 0) -> OwnedFamily:
	var t := m.state.tanks[tank]
	t.econ.gold = gold
	var fam := t.econ.family(t.tank_id)
	fam.xp = xp
	return fam


func _fam(m: Match, tank: int = 0) -> OwnedFamily:
	return m.state.tanks[tank].econ.family(m.state.tanks[tank].tank_id)


# --- hull steps ---------------------------------------------------------------------------------------------------

func test_hull_reasons_in_order() -> void:
	var m := _match()
	_fund(m, 1000.0, 1000)
	assert_eq(_check(m, "buy_upgrade", "hull", "nope"), "unknown")
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_1"), "owned", "step 1 comes with the tank")
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_3"), "requires", "step 3 before step 2, whatever the XP and gold")
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2"), "")
	_fund(m, 29.9, 1000)
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2"), "xp")
	_fund(m, 30.0, 49)
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2"), "gold", "the XP is there, the 50 gold fee is not")
	_fund(m, 0.0, 0)
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2"), "xp", "xp is tested before gold")
	_fund(m, 30.0, 50)
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2"), "", "exactly the XP and the fee")
	m.state.tanks[0].pos = Vector2.ZERO
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2"), "out_of_range", "range first")
	assert_eq(Shop.check(m.state, _db, m.state.tanks[0], "buy_upgrade", "hull", "hull_2", -1, true), "", "remote: could it buy it at its HQ")


func test_a_tank_without_hulls_knows_no_hull_step() -> void:
	var m := _match([[0, "pz2"], [1, "pz4h"]])
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2", 1), "unknown", "the Phase 1 tank has no hulls")
	assert_eq(_check(m, "buy_upgrade", "hull", "", 1), "unknown")


func test_buying_a_hull_spends_xp_and_gold_fits_it_and_keeps_the_hp_fraction() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 100.0, 300)
	t.hp = 180   # half of 360
	var ev := _do(m, "buy_upgrade", "hull", "hull_2")
	assert_eq(_reason(ev), "")
	assert_eq(fam.xp, 70.0)
	assert_eq(t.econ.gold, 250)
	assert_eq(fam.fees_paid, 50)
	assert_eq(fam.hull_step, 1)
	assert_eq(t.def.loadout["hull"], "hull_2")
	assert_eq(t.def.max_hp, 440, "the step's HP")
	assert_eq(t.max_hp, 440)
	assert_eq(t.hp, 220, "half of the new max HP: a hull purchase keeps the fraction")
	assert_eq(t.def.plate("front").x, 45.0)
	assert_almost_eq(t.def.max_fwd_mps, 12.0 * 0.95, 1e-9)
	var bought := EconomyTestUtil.of(ev, &"bought")
	assert_eq(bought.size(), 1)
	var b := bought[0].data
	assert_eq([b["kind"], b["id"], b["family"], b["xp"], b["fee"], b["price"]], ["hull", "hull_2", "pz2", 30, 50, 50])
	var equipped := EconomyTestUtil.of(ev, &"equipped")
	assert_eq(equipped.size(), 1)
	assert_eq(equipped[0].data["loadout"]["hull"], "hull_2", "the loadout of the event has the hull")
	assert_false(equipped[0].data["loadout"].has("ammo"), "...and no empty ammo key")
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2"), "owned")
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_1"), "owned", "no going back")
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_3"), "xp" if fam.xp < 60.0 else "", "step 3 is next now")


func test_the_whole_hull_line_in_order() -> void:
	var m := _match()
	_fund(m, 500.0, 1000)
	_do(m, "buy_upgrade", "hull", "hull_2")
	_do(m, "buy_upgrade", "hull", "hull_3")
	var t := m.state.tanks[0]
	assert_eq(t.def.loadout["hull"], "hull_3")
	assert_eq(t.def.max_hp, 480)
	assert_eq(_fam(m).hull_step, 2)
	assert_eq(_fam(m).fees_paid, 140)
	assert_eq(_fam(m).xp, 500.0 - 90.0)
	assert_eq(t.econ.gold, 1000 - 140)


func test_a_refused_hull_costs_nothing() -> void:
	var m := _match()
	var fam := _fund(m, 10.0, 1000)
	var ev := _do(m, "buy_upgrade", "hull", "hull_2")
	assert_eq(_reason(ev), "xp")
	assert_eq(fam.xp, 10.0)
	assert_eq(m.state.tanks[0].econ.gold, 1000)
	assert_eq(fam.hull_step, 0)
	assert_eq(m.state.tanks[0].def.max_hp, 360)


# --- ammunition ---------------------------------------------------------------------------------------------------

func test_ammo_reasons_in_order() -> void:
	var m := _match()
	_fund(m, 0.0, 0)
	assert_eq(_check(m, "buy_upgrade", "ammo", "he"), "unknown", "not in the gun's ammo list (and not the default round)")
	assert_eq(_check(m, "buy_upgrade", "ammo", "nope"), "unknown")
	assert_eq(_check(m, "buy_upgrade", "ammo", "kwk38_l55_20/nope"), "unknown")
	assert_eq(_check(m, "buy_upgrade", "ammo", "nogun/ap_tungsten"), "unknown", "a gun that is not on the line")
	assert_eq(_check(m, "buy_upgrade", "ammo", "ap"), "owned", "the default round is loaded and free")
	assert_eq(_check(m, "buy_upgrade", "ammo", "kwk36_l45_37/ap_tungsten"), "requires", "its gun is not owned")
	assert_eq(_check(m, "buy_upgrade", "ammo", "ap_tungsten"), "xp", "xp before gold")
	_fund(m, 19.9, 1000)
	assert_eq(_check(m, "buy_upgrade", "ammo", "ap_tungsten"), "xp")
	_fund(m, 20.0, 39)
	assert_eq(_check(m, "buy_upgrade", "ammo", "ap_tungsten"), "gold")
	_fund(m, 20.0, 40)
	assert_eq(_check(m, "buy_upgrade", "ammo", "ap_tungsten"), "")
	assert_eq(_check(m, "buy_upgrade", "ammo", "kwk38_l55_20/ap_tungsten"), "", "the gun-qualified form names the fitted gun too")
	_fam(m).add_gun("gun_20", "kwk36_l45_37")
	assert_eq(_check(m, "buy_upgrade", "ammo", "kwk36_l45_37/ap_tungsten"), "xp", "gun owned now: 25 XP needed, only 20")
	_fund(m, 25.0, 50)
	assert_eq(_check(m, "buy_upgrade", "ammo", "kwk36_l45_37/ap_tungsten"), "")
	assert_eq(_check(m, "buy_upgrade", "ammo", "kwk36_l45_37/he_big"), "")


func test_buying_a_round_of_the_fitted_gun_spends_loads_and_changes_the_readouts() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 50.0, 100)
	var before := t.def.gun
	assert_eq(before.default_ammo, "ap")
	assert_eq(before.pen_of(), 38.0)
	var ev := _do(m, "buy_upgrade", "ammo", "ap_tungsten")
	assert_eq(_reason(ev), "")
	assert_eq(fam.xp, 30.0)
	assert_eq(t.econ.gold, 60)
	assert_eq(fam.fees_paid, 40)
	assert_true(fam.has_round("gun_20", "kwk38_l55_20", "ap_tungsten"))
	assert_eq(fam.gun_ammo["gun_20/kwk38_l55_20"], "ap_tungsten")
	assert_eq(t.def.loadout["ammo"], "ap_tungsten")
	assert_eq(t.def.gun.default_ammo, "ap_tungsten")
	assert_eq(t.def.gun.pen_of(), 52.0)
	assert_almost_eq(t.def.gun.base_damage(), 18.0 * 0.9, 1e-9)
	assert_eq(t.def.gun.mag_rounds, 10, "still the magazine gun")
	var b := EconomyTestUtil.of(ev, &"bought")[0].data
	assert_eq([b["kind"], b["id"], b["family"], b["xp"], b["fee"], b["price"]], ["ammo", "ap_tungsten", "pz2", 20, 40, 40])
	assert_eq(EconomyTestUtil.of(ev, &"equipped")[0].data["loadout"]["ammo"], "ap_tungsten")
	assert_eq(_check(m, "buy_upgrade", "ammo", "ap_tungsten"), "owned")


func test_a_round_of_another_gun_is_owned_not_loaded() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 100.0, 300)
	fam.add_gun("gun_20", "kwk36_l45_37")
	var ev := _do(m, "buy_upgrade", "ammo", "kwk36_l45_37/ap_tungsten")
	assert_eq(_reason(ev), "")
	assert_true(fam.has_round("gun_20", "kwk36_l45_37", "ap_tungsten"))
	assert_eq(fam.xp, 75.0)
	assert_eq(t.econ.gold, 250)
	assert_eq(t.def.loadout["ammo"], "", "the fitted gun keeps its round")
	assert_eq(t.def.gun.default_ammo, "ap")
	assert_false(fam.gun_ammo.has("gun_20/kwk36_l45_37"), "not loaded: no note")
	assert_eq(EconomyTestUtil.of(ev, &"equipped").size(), 0, "the def did not change")
	assert_eq(EconomyTestUtil.of(ev, &"bought").size(), 1)


func test_equip_ammo_is_free_and_refused_for_a_round_not_owned() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 50.0, 100)
	assert_eq(_check(m, "equip_ammo", "", "nope"), "unknown")
	assert_eq(_check(m, "equip_ammo", "", "he"), "unknown", "a round of the file the gun entry does not list")
	assert_eq(_check(m, "equip_ammo", "", "ap_tungsten"), "not_owned")
	assert_eq(_reason(_do(m, "equip_ammo", "", "ap_tungsten")), "not_owned")
	assert_eq(_check(m, "equip_ammo", "", "ap"), "owned", "the default round is loaded already")
	assert_eq(_check(m, "equip_ammo", "", ""), "owned", "'' = the default round, loaded")
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	var gold := t.econ.gold
	var xp := fam.xp
	assert_eq(_check(m, "equip_ammo", "", "ap_tungsten"), "owned", "loaded")
	var ev := _do(m, "equip_ammo", "", "ap")
	assert_eq(_reason(ev), "")
	assert_eq(t.def.gun.default_ammo, "ap", "back to the default round")
	assert_eq(t.def.loadout["ammo"], "", "the default round is the empty key")
	assert_false(fam.gun_ammo.has("gun_20/kwk38_l55_20"))
	assert_eq(t.econ.gold, gold, "free")
	assert_eq(fam.xp, xp)
	assert_eq(EconomyTestUtil.of(ev, &"bought").size(), 1, "an equip is reported as `bought` with price 0 like every other equip")
	_do(m, "equip_ammo", "", "ap_tungsten")
	assert_eq(t.def.gun.default_ammo, "ap_tungsten")
	assert_eq(t.econ.gold, gold)
	_do(m, "equip_ammo", "", "")
	assert_eq(t.def.gun.default_ammo, "ap", "'' = back to the default")


func test_a_gun_swap_brings_back_that_guns_loaded_round() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 500.0, 1000)
	_do(m, "buy_upgrade", "gun", "kwk36_l45_37")
	assert_eq(t.def.gun.id, "kwk36_l45_37")
	assert_eq(t.def.loadout["ammo"], "", "a new gun comes with its default round")
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	assert_eq(t.def.gun.default_ammo, "ap_tungsten")
	assert_eq(t.def.gun.pen_of(), 58.0)
	_do(m, "equip_gun", "", "kwk38_l55_20")
	assert_eq(t.def.gun.id, "kwk38_l55_20")
	assert_eq(t.def.loadout["ammo"], "", "the 20 mm was on its default round")
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	_do(m, "equip_gun", "", "kwk36_l45_37")
	assert_eq(t.def.loadout["ammo"], "ap_tungsten", "the 37 mm's remembered round")
	assert_eq(t.def.gun.pen_of(), 58.0)
	_do(m, "equip_gun", "", "kwk38_l55_20")
	assert_eq(t.def.loadout["ammo"], "ap_tungsten", "and the 20 mm's own")
	assert_eq(t.def.gun.pen_of(), 52.0)
	fam.rounds.erase("gun_20/kwk36_l45_37/ap_tungsten")   # no longer owned: the default comes back
	_do(m, "equip_gun", "", "kwk36_l45_37")
	assert_eq(t.def.loadout["ammo"], "")


func test_a_configuration_swap_brings_back_its_guns_round() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	_fund(m, 500.0, 2000)
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	_do(m, "buy_upgrade", "configuration", "gun_37")
	assert_eq(t.def.loadout["configuration"], "gun_37")
	assert_eq(t.def.loadout["ammo"], "", "a bought configuration: its stock gun's default round")
	_do(m, "equip_config", "", "gun_20")
	assert_eq(t.def.loadout["configuration"], "gun_20")
	assert_eq(t.def.loadout["ammo"], "ap_tungsten", "the round of the 20 mm in its configuration")


func test_a_shop_buy_of_a_gun_does_not_carry_the_old_round_over() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	_fund(m, 500.0, 1000)
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	_do(m, "buy_upgrade", "gun", "kwk36_l45_37")
	assert_eq(t.def.loadout["ammo"], "", "the 37 mm has no tungsten loaded just because the 20 mm had")
	assert_eq(t.def.gun.default_ammo, "ap")


func test_ammo_and_hull_changes_are_refused_while_deployed() -> void:
	# live data on purpose: the Brummbär is the one tank with a deployed gun; its hulls and rounds are added here
	var db := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		var b: Dictionary = files["tanks/germany/brummbaer.json"]
		b["hulls"] = [{"id": "h1", "name": "H1", "tag": "real"}, {"id": "h2", "name": "H2", "tag": "real", "xp": 10, "fee": 20, "hp": 800}]
		for c: Dictionary in b["configurations"]:
			for e: Dictionary in c["guns"]:
				e["ammo"] = [{"id": "heat", "xp": 10, "fee": 20}]
		var g: Dictionary = files["guns/stuh43_150.json"]
		(g["ammo"] as Dictionary)["heat"] = {"pen_mm": 100, "damage_mult": 1.0}
		files["economy.json"]["tank_sell_frac"] = 0.6)
	var m := EconomyTestUtil.new_match(db, [[0, "brummbaer"], [1, "m4_75"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	var fam := t.econ.family("brummbaer")
	fam.xp = 500.0
	EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("equip_ammo", "", "heat"))   # not owned: not_owned, nothing deployed yet
	var c := TankCommand.make()
	c.ability = "E"
	m.step({0: c})
	assert_eq(Abilities.deploy_phase(t), "deploying")
	assert_eq(_check(m, "buy_upgrade", "hull", "h2"), "deployed", "deploying already counts")
	assert_eq(_check(m, "buy_upgrade", "ammo", "heat"), "deployed", "a round of the fitted gun")
	assert_eq(_check(m, "buy_upgrade", "hull", "nope"), "unknown", "unknown is answered before deployed")
	assert_eq(_check(m, "buy_upgrade", "ammo", "he"), "owned", "owned is answered before deployed")
	EconomyTestUtil.run(m, 100, {0: TankCommand.make()})
	assert_true(Abilities.is_deployed(t))
	for action: Array in [["buy_upgrade", "hull", "h2"], ["buy_upgrade", "ammo", "heat"]]:
		var ev := EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd(action[0], action[1], action[2]))
		assert_eq(_reason(ev), "deployed", str(action))
	assert_eq(fam.hull_step, 0)
	assert_eq(fam.xp, 500.0, "nothing spent")
	# packed up: the shop judges it
	var pack := TankCommand.make()
	pack.ability = "E"
	m.step({0: pack})
	EconomyTestUtil.run(m, 70, {0: TankCommand.make()})
	assert_eq(Abilities.deploy_phase(t), "")
	assert_eq(_check(m, "buy_upgrade", "hull", "h2"), "")
	assert_eq(_check(m, "equip_ammo", "", "heat"), "not_owned")


# --- tank switch, setup, sale ---------------------------------------------------------------------------------------

func test_switching_tanks_away_and_back_restores_hull_and_round() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 500.0, 5000)
	_do(m, "buy_upgrade", "hull", "hull_2")
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	assert_eq(t.def.loadout["hull"], "hull_2")
	_do(m, "buy_tank", "", "pz3")
	assert_eq(t.tank_id, "pz3")
	assert_eq(t.def.loadout["hull"], "", "the new tank starts plain")
	assert_eq(t.def.loadout["ammo"], "")
	_do(m, "switch_tank", "", "pz2")
	assert_eq(t.tank_id, "pz2")
	assert_eq(t.def.loadout["hull"], "hull_2", "hull restored")
	assert_eq(t.def.loadout["ammo"], "ap_tungsten", "round restored")
	assert_eq(t.def.max_hp, 440)
	assert_eq(t.def.gun.default_ammo, "ap_tungsten")
	assert_eq(fam.hull_step, 1, "owned steps unchanged")


func test_a_seat_set_up_on_a_later_hull_step_and_round_owns_them() -> void:
	var m := _match([[0, "pz2", {"hull": "hull_3", "ammo": "ap_tungsten"}], [1, "stuart"]])
	var t := m.state.tanks[0]
	var fam := _fam(m)
	assert_eq(fam.hull_step, 2, "owns steps 1..3")
	assert_eq(t.def.max_hp, 480)
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_2"), "owned", "the earlier steps come with it")
	assert_eq(_check(m, "buy_upgrade", "hull", "hull_3"), "owned")
	assert_true(fam.has_round("gun_20", "kwk38_l55_20", "ap_tungsten"), "owns the round it starts with")
	assert_eq(fam.gun_ammo["gun_20/kwk38_l55_20"], "ap_tungsten", "and has it loaded")
	assert_eq(t.def.gun.pen_of(), 52.0)
	assert_eq(_check(m, "equip_ammo", "", "ap_tungsten"), "owned")
	assert_eq(_check(m, "equip_ammo", "", "ap"), "")
	var plain := _match()
	assert_eq(_fam(plain).hull_step, 0)
	assert_eq(_fam(plain).rounds.size(), 0)
	assert_ne(m.state_hash(), plain.state_hash())


func test_a_seat_that_names_the_default_round_owns_nothing_extra() -> void:
	var m := _match([[0, "pz2", {"ammo": "ap"}], [1, "stuart"]])
	assert_eq(_fam(m).rounds.size(), 0)
	assert_eq(_check(m, "equip_ammo", "", "ap"), "owned")
	assert_eq(_check(m, "equip_ammo", "", ""), "owned", "loaded: the loadout names it, the default is the same round")


func test_selling_a_family_drops_its_hulls_and_rounds() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	_fund(m, 500.0, 5000)
	_do(m, "buy_upgrade", "hull", "hull_2")
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	_do(m, "buy_tank", "", "pz3")
	var ev := _do(m, "sell_tank", "", "pz2")
	assert_eq(_reason(ev), "")
	assert_false(t.econ.owns_family("pz2"))
	_do(m, "buy_tank", "", "pz2")   # a free starter: starts fresh
	var fam := t.econ.family("pz2")
	assert_eq(fam.hull_step, 0)
	assert_eq(fam.rounds.size(), 0)
	assert_eq(fam.gun_ammo.size(), 0)
	assert_eq(fam.xp, 0.0)
	assert_eq(t.def.loadout["hull"], "")
	assert_eq(t.def.loadout["ammo"], "")


# --- shared defs ------------------------------------------------------------------------------------------------------

func test_two_seats_share_a_def_until_one_upgrades_and_the_other_is_untouched() -> void:
	var m := _match([[0, "pz2"], [1, "pz2"]])
	assert_same(m.state.tanks[0].def, m.state.tanks[1].def, "same loadout: one shared def")
	_fund(m, 100.0, 500)
	var shared := m.state.tanks[1].def
	var hp_before := shared.max_hp
	_do(m, "buy_upgrade", "hull", "hull_2")
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	assert_eq(m.state.tanks[0].def.max_hp, 440)
	assert_eq(m.state.tanks[0].def.gun.default_ammo, "ap_tungsten")
	assert_same(m.state.tanks[1].def, shared, "seat 1 still has its def")
	assert_eq(shared.max_hp, hp_before)
	assert_eq(shared.gun.default_ammo, "ap")
	assert_eq(shared.plate("front").x, 25.0)
	assert_eq(m.state.tanks[1].def.loadout["hull"], "")
	assert_eq(m.state.tanks[1].max_hp, hp_before)


func test_two_seats_with_the_same_hull_and_round_share_one_def() -> void:
	var m := _match([[0, "pz2", {"hull": "hull_2", "ammo": "ap_tungsten"}], [1, "pz2", {"hull": "hull_2", "ammo": "ap_tungsten"}]])
	assert_same(m.state.tanks[0].def, m.state.tanks[1].def)
	assert_eq(m.state.tanks[0].def.max_hp, 440)


func test_a_seat_without_hull_or_ammo_hashes_and_keys_as_before() -> void:
	var a := _match()
	var b := _match([[0, "pz2", {"hull": "", "ammo": ""}], [1, "stuart"]])
	assert_eq(a.state_hash(), b.state_hash(), "empty keys are no keys")
	a.step({})
	b.step({})
	assert_eq(a.state_hash(), b.state_hash())


# --- the offers -----------------------------------------------------------------------------------------------------

func test_upgrade_offers_have_the_hull_line_and_the_rounds() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	_fund(m, 35.0, 200)
	var o := Shop.upgrade_offers(m.state, _db, t)
	assert_eq(o["hull"], "hull_1")
	assert_eq(o["ammo"], "ap")
	var hulls: Array = o["hulls"]
	assert_eq(hulls.size(), 3)
	var h1: Dictionary = hulls[0]
	assert_eq([h1["kind"], h1["id"], h1["name"], h1["tag"], h1["step"], h1["xp"], h1["fee"], h1["owned"], h1["fitted"], h1["next"], h1["action"], h1["reason"]],
			["hull", "hull_1", "Early hull", "real", 1, 0, 0, true, true, false, "", "owned"])
	var h2: Dictionary = hulls[1]
	assert_eq([h2["step"], h2["xp"], h2["fee"], h2["owned"], h2["fitted"], h2["next"], h2["action"], h2["reason"]],
			[2, 30, 50, false, false, true, "buy_upgrade", ""])
	var h3: Dictionary = hulls[2]
	assert_eq([h3["owned"], h3["next"], h3["action"], h3["reason"]], [false, false, "buy_upgrade", "requires"])
	# guns: every entry has its rounds, the default first
	var guns: Array = o["guns"]
	assert_eq(guns.size(), 3)
	var stock: Dictionary = guns[0]
	assert_eq(stock["id"], "kwk38_l55_20")
	var rounds: Array = stock["rounds"]
	assert_eq(rounds.size(), 2)
	var r0: Dictionary = rounds[0]
	assert_eq([r0["kind"], r0["id"], r0["shop_id"], r0["round_kind"], r0["pen"], r0["damage"], r0["xp"], r0["fee"], r0["owned"], r0["loaded"], r0["default"], r0["action"], r0["reason"]],
			["ammo", "ap", "ap", "ap", 38.0, 18.0, 0, 0, true, true, true, "equip_ammo", "owned"])
	var r1: Dictionary = rounds[1]
	assert_eq([r1["id"], r1["shop_id"], r1["name"], r1["round_kind"], r1["pen"], r1["damage"], r1["xp"], r1["fee"], r1["owned"], r1["loaded"], r1["default"], r1["action"], r1["reason"]],
			["ap_tungsten", "ap_tungsten", "Tungsten core", "ap", 52.0, 18.0 * 0.9, 20, 40, false, false, false, "buy_upgrade", ""])
	# another gun's rounds: the shop id carries the gun, not owned gun -> requires
	var g37: Dictionary = guns[1]
	assert_eq(g37["id"], "kwk36_l45_37")
	var r37: Array = g37["rounds"]
	assert_eq(r37.size(), 3, "the default and two unlocks")
	assert_eq(r37[1]["shop_id"], "kwk36_l45_37/ap_tungsten")
	assert_eq(r37[1]["reason"], "requires")
	assert_eq(r37[2]["round_kind"], "he", "the he_big round has the kind he")
	assert_eq(r37[2]["name"], "HE", "no data name: the kind in capitals")
	assert_eq(r37[0]["action"], "", "the default round of a gun that is not fitted: nothing to click")
	# after buying: loaded, equip action
	_fund(m, 100.0, 300)
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	_do(m, "buy_upgrade", "hull", "hull_2")
	o = Shop.upgrade_offers(m.state, _db, t)
	assert_eq(o["ammo"], "ap_tungsten")
	assert_eq(o["hull"], "hull_2")
	var s2: Array = (o["guns"] as Array)[0]["rounds"]
	assert_true(s2[1]["owned"])
	assert_true(s2[1]["loaded"])
	assert_false(s2[0]["loaded"])
	assert_eq(s2[0]["action"], "equip_ammo")
	assert_eq(s2[0]["reason"], "")
	assert_eq(s2[1]["reason"], "owned")
	var hs: Array = o["hulls"]
	assert_true(hs[1]["fitted"])
	assert_false(hs[0]["fitted"], "the highest owned step is the fitted one")
	assert_true(hs[0]["owned"])
	assert_true(hs[2]["next"])


func test_the_offers_of_a_tank_without_a_tree_have_empty_hulls_and_the_default_round() -> void:
	var m := _match([[0, "pz2"], [1, "pz4h"]])
	var o := Shop.upgrade_offers(m.state, _db, m.state.tanks[1])
	assert_eq((o["hulls"] as Array).size(), 0)
	assert_eq(o["hull"], "")
	assert_eq(o["ammo"], "ap")
	for g: Dictionary in o["guns"]:
		assert_eq((g["rounds"] as Array).size(), 1, "just the default round")
		assert_true(g["rounds"][0]["default"])


# --- determinism ----------------------------------------------------------------------------------------------------

func _scripted() -> Match:
	var m := _match()
	var fam := _fam(m)
	fam.xp = 400.0
	m.state.tanks[0].econ.gold = 2000
	var script := {
		2: ["buy_upgrade", "hull", "hull_2"],
		4: ["buy_upgrade", "ammo", "ap_tungsten"],
		6: ["buy_upgrade", "gun", "kwk36_l45_37"],
		8: ["buy_upgrade", "ammo", "he_big"],
		10: ["equip_ammo", "", "ap"],
		12: ["buy_upgrade", "hull", "hull_3"],
		14: ["equip_gun", "", "kwk38_l55_20"],
		16: ["equip_ammo", "", "ap_tungsten"],
	}
	for i in 20:
		var cmds: Dictionary = {}
		if script.has(i):
			var s: Array = script[i]
			cmds[0] = EconomyTestUtil.shop_cmd(s[0], s[1], s[2])
		m.step(cmds)
	return m


func test_two_identical_matches_with_upgrades_mid_match_agree_on_hash_and_log() -> void:
	var a := _scripted()
	var b := _scripted()
	assert_eq(a.state_hash(), b.state_hash())
	assert_eq(a.event_log.size(), b.event_log.size())
	for i in a.event_log.size():
		assert_eq(var_to_str(a.event_log[i].data), var_to_str(b.event_log[i].data), "event %d" % i)
	var bought := a.event_log.filter(func(e: SimEvent) -> bool: return e.type == &"bought")
	assert_gt(bought.size(), 5, "the script really bought things")
	assert_eq(a.state.tanks[0].def.loadout["hull"], "hull_3")
	assert_eq(a.state.tanks[0].def.gun.default_ammo, "ap_tungsten")
	var c := _match()
	c.state.tanks[0].econ.family("pz2").xp = 400.0
	c.state.tanks[0].econ.gold = 2000
	for i in 20:
		c.step({})
	assert_ne(a.state_hash(), c.state_hash(), "and the upgrades are in the hash")
