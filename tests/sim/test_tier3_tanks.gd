extends GutTest
## The six tier 3 families (2026-12-02, data only): built, tier 3, pickable, one stock configuration with the expected gun, the Pershing's
## apcr ammo for `hvap`, the shop opening them at minute 12, the skirmish tier pick and the bots' plan ends.
##
## Which data (progression overhaul 1.0, see [EconomyTestUtil]): the tests of the shipped content (the six families are built, pickable,
## have one stock configuration with their gun; the skirmish pool) run on the LIVE `res://data` and assert structure
## (`# live data on purpose`); the ones that pin prices, hp, the unlock minute, kits or the apcr ammo run on the frozen snapshot `_snap`
## (tuning `data/` must not break them), the retiring ones tagged `# retires with <feature> (progression overhaul 1)`.

const SIDES: Dictionary = {"germany": ["panther", "tiger1", "jagdpanther"], "allies": ["comet", "pershing", "m36"]}
const GUNS: Dictionary = {
	"tiger1": "kwk36_l56", "panther": "kwk42_l70", "jagdpanther": "pak43_3_l71", "comet": "qf77_hv", "pershing": "m3_90", "m36": "m3_90",
}
const ROLES: Dictionary = {
	"tiger1": "heavy", "panther": "medium", "jagdpanther": "td", "comet": "medium", "pershing": "heavy", "m36": "td",
}

var _db: DataDB
var _snap: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()
	_snap = EconomyTestUtil.snapshot_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _all_ids() -> Array[String]:
	var out: Array[String] = []
	for side: String in SIDES:
		for id: String in SIDES[side]:
			out.append(id)
	return out


# live data on purpose: the six shipped tier 3 families are built tank files, in the tier 3 picker of their side, with their role
func test_the_six_families_are_built_tier_3_and_pickable() -> void:
	for side: String in SIDES:
		var picker: Array[Dictionary] = RosterPicker.families_at(_db, side, 3)
		var by_id: Dictionary = {}
		for f in picker:
			by_id[f["id"]] = f
		for id: String in SIDES[side]:
			assert_true(_db.has_tank(id), "%s has a tank file" % id)
			assert_eq(int(_db.tank(id)["tier"]), 3, "%s tier" % id)
			assert_eq(str(_db.tank(id)["side"]), side, "%s side" % id)
			assert_eq(str(_db.tank(id)["role"]), ROLES[id], "%s role" % id)
			assert_true(by_id.has(id), "%s is in the tier 3 picker list of %s" % [id, side])
			assert_true(by_id[id]["built"] and by_id[id]["selectable"] and by_id[id]["in_roster"], "%s is built and selectable" % id)
			assert_gt(int(_db.tank(id)["hp"]), 0, "%s has hp" % id)


func test_tier_3_hp_stays_in_the_designed_band() -> void:
	for id in _all_ids():
		assert_false(_snap.tank(id)["hp"] < 750 or _snap.tank(id)["hp"] > 950, "%s hp in 750..950" % id)


# live data on purpose: each shipped tier 3 family has one free stock configuration and composes with its gun (the ids are the content)
func test_each_family_has_exactly_one_stock_configuration_with_its_gun() -> void:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	for id in _all_ids():
		var stock := 0
		for c: Dictionary in _db.tank(id)["configurations"]:
			if bool(c.get("stock", false)):
				stock += 1
				assert_eq(int(c["price"]), 0, "%s: the stock configuration is free" % id)
		assert_eq(stock, 1, "%s has one stock configuration" % id)
		# the progression overhaul starts some of them on an earlier gun (Pershing 76, M36 3-inch, Jagdpanther 7.5 cm L/70) and unlocks the named one:
		# the stock gun is the top-level gun and what composes; the named gun is on the line of a configuration
		var stock_gun := TankDef.stock_gun_id(_db.tank(id))
		assert_eq(str(_db.tank(id)["gun"]), stock_gun, "%s top-level gun is the stock gun" % id)
		var def := TankDef.compose(_db, id, {}, rules)
		assert_eq(def.gun.id, stock_gun, "%s composes with its stock gun" % id)
		var on_line := false
		for c: Dictionary in _db.tank(id)["configurations"]:
			on_line = on_line or Array(TankConfigs.gun_ids(c)).has(GUNS[id])
		assert_true(on_line, "%s: %s is on its gun line" % [id, GUNS[id]])
		assert_eq(def.role, ROLES[id])
		assert_eq(TankDef.check_loadout(_db, id, {}), PackedStringArray(), "%s default loadout is valid" % id)


func test_prices_follow_the_role() -> void:
	for id in _all_ids():
		assert_eq(int(_snap.tank(id)["price"]), 2400 if ROLES[id] == "medium" else 3200, id)


# Note: pins apcr as the ability `hvap`'s ammo; HVAP becomes a round in the progression overhaul: re-pin there.
func test_pershing_gun_has_the_apcr_ammo_the_hvap_ability_reads() -> void:
	var ability: Dictionary = _snap.abilities()["abilities"]["hvap"]
	var ammo := str(ability["params"]["ammo"])
	assert_eq(ammo, "apcr")
	assert_true((_snap.gun("m3_90")["ammo"] as Dictionary).has(ammo), "m3_90 has apcr")
	var rules := SimRules.from_dicts(_snap.rules("sim"), _snap.rules("armour"))
	var def := TankDef.compose(_snap, "pershing", {}, rules)
	assert_eq(def.ability_e, "hvap", "the Pershing's E is hvap")
	assert_true(def.gun.ammo.has(ammo), "the composed gun has the apcr ammo")


# retires with kits (progression overhaul 1)
func test_panther_schuerzen_is_the_only_tier_3_kit() -> void:
	var kits: Array[String] = []
	for id in _all_ids():
		var up: Dictionary = _snap.tank(id).get("upgrades", {}) if _snap.tank(id).get("upgrades") is Dictionary else {}
		for k: Dictionary in up.get("kits", []):
			kits.append("%s:%s" % [id, k["kit"]])
	assert_eq(kits, ["panther:panther_schuerzen"])


# retires with tier timers (progression overhaul 1): the shop opens tier 3 at minute 12
func test_the_shop_offers_the_families_from_minute_12_and_not_before() -> void:
	for side: String in SIDES:
		var seats: Array = [[0, "pz2"], [1, "stuart"]] if side == "germany" else [[0, "stuart"], [1, "pz2"]]
		var m := EconomyTestUtil.new_match(_snap, seats)
		var t := m.state.tanks[0]
		t.econ.gold = 9999
		EconomyTestUtil.set_minute(m, 11.9)
		for id: String in SIDES[side]:
			assert_eq(Shop.check(m.state, _snap, t, "buy_tank", "", id, -1), "tier_locked", "%s locked before minute 12" % id)
		EconomyTestUtil.set_minute(m, 12.0)
		var offers: Dictionary = {}
		for o in Shop.tank_offers(m.state, _snap, t):
			offers[o["family"]] = o
		for id: String in SIDES[side]:
			assert_ne(Shop.check(m.state, _snap, t, "buy_tank", "", id, -1), "tier_locked", "%s open at minute 12" % id)
			assert_true(offers[id]["built"] and not offers[id]["planned"], "%s is offered as built" % id)
			assert_eq(offers[id]["tier"], 3)
		# the medium has no team cap at this size: bought outright
		var medium: String = SIDES[side][0]
		assert_eq(Shop.check(m.state, _snap, t, "buy_tank", "", medium, -1), "", "%s can be bought" % medium)


# live data on purpose: the shipped skirmish pool offers tier 3 and each side picks its three built families (ids and roles)
func test_the_skirmish_tier_option_offers_tier_3_and_each_side_picks_three_roles() -> void:
	var tiers: Array = _db.view("duel")["skirmish"]["tiers"]
	var ids: Array = []
	for t: Dictionary in tiers:
		ids.append(int(t["id"]))
	assert_true(ids.has(3), "Tier 3 is a skirmish option")
	for side: String in SIDES:
		var list := SkirmishSeats.pick_list(_db, side, 3, 1, 0)
		var sorted := Array(list)
		sorted.sort()
		var expected: Array = (SIDES[side] as Array).duplicate()
		expected.sort()
		assert_eq(sorted, expected, "%s: the tier 3 pool is the three built families" % side)
		var roles: Dictionary = {}
		for id in list:
			roles[str(_db.tank(id)["role"])] = true
		assert_eq(roles.size(), 3, "%s: three roles, no light at tier 3" % side)
	# a 5v5 wraps round robin over the three, none empty
	var setup := SkirmishSeats.make_setup(_db, "lanes_01", 5, ["germany", "allies"], "", 3, 7)
	for seat: Dictionary in setup.seats:
		assert_ne(str(seat["tank_id"]), "", "every seat has a tank")
