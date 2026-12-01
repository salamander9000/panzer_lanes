extends GutTest
## Engagement-range presets (ADR 0043; data/rules/ranges.json, sim/core/range_presets.gd): one factor per preset scales sight, every gun's
## range, the bot bands and the ability distances at match build; `long` is the data as written; the arcing guns still lob over a 2.5 m wall.

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(preset: String, per_team: int = 1) -> Match:
	var setup := SkirmishSeats.make_setup(_db, "skirmish_01", per_team, ["germany", "allies"], "pz4g", 2, 1)
	setup.range_preset = preset
	var m := Match.new(_db, setup, 1)
	assert_eq(m.errors, PackedStringArray(), "setup " + preset)
	return m


func _rules(preset: String) -> SimRules:
	return SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"), RangePresets.scale_of(_db, preset), RangePresets.arc_gravity_mult_of(_db, preset))


# --- the data and the factor ---------------------------------------------------------------------------------------

func test_presets_and_factors() -> void:
	assert_eq(RangePresets.ids(_db), ["short", "medium", "long"] as Array[String])
	assert_eq(RangePresets.scale_of(_db, "long"), 1.0, "long is exactly the data")
	assert_almost_eq(RangePresets.scale_of(_db, "short"), 45.0 / 110.0, 1e-12)
	assert_almost_eq(RangePresets.scale_of(_db, "medium"), 70.0 / 110.0, 1e-12)
	assert_eq(RangePresets.scale_of(_db, "nonsense"), 1.0)
	assert_true(RangePresets.has(_db, "long"))
	assert_false(RangePresets.has(_db, "nonsense"))
	assert_eq(RangePresets.default_for(_db, "skirmish"), "short")
	assert_eq(RangePresets.default_for(_db, "duel"), "long")
	assert_eq(RangePresets.default_for(_db, "match"), "long")
	assert_true(RangePresets.camera_fit(_db, "short"))
	assert_false(RangePresets.camera_fit(_db, "long"))


func test_unknown_preset_is_a_setup_error() -> void:
	var setup := SkirmishSeats.make_setup(_db, "skirmish_01", 1, ["germany", "allies"], "pz4g", 2, 1)
	setup.range_preset = "huge"
	var errs := Match.check_setup(_db, setup)
	assert_eq(errs.size(), 1)
	assert_string_contains(errs[0], "unknown range preset 'huge'")


# --- sight and gun range ---------------------------------------------------------------------------------------------

func test_long_is_identical_to_the_unscaled_defs() -> void:
	var m := _match("long")
	var base := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	assert_eq(m.rules.range_scale, 1.0)
	assert_eq(m.rules.vision_default_m, base.vision_default_m)
	for t in m.state.tanks:
		assert_eq(t.def.vision_m, 100.0)
		var plain := GunDef.from_dict(t.def.gun.id, _db.gun(t.def.gun.id), base)
		assert_eq(t.def.gun.max_range_m, plain.max_range_m, "same gun range")
	var ab := m.state.ability_rules
	var ab0 := AbilityRules.from_db(_db, 30)
	assert_eq(ab.blind_sight_m, ab0.blind_sight_m)
	assert_eq(ab.ambush_sight_cap_m, ab0.ambush_sight_cap_m)
	assert_eq(ab.params("observe"), ab0.params("observe"))
	var p := BotProfile.from_dict(_db.ai("difficulty"), "normal", 30, 1.0, _db.rules("ranges")["ai_scaled"])
	var p0 := BotProfile.from_dict(_db.ai("difficulty"), "normal", 30)
	for field in ["engage_range_m", "fire_range_m", "flank_radius_m", "cover_search_m", "cover_seek_m", "retreat_safe_m", "retreat_step_m", "idle_aim_m"]:
		assert_eq(p.get(field), p0.get(field), field)


func test_sight_and_gun_range_scale_with_the_preset() -> void:
	for preset in ["short", "medium"]:
		var k := RangePresets.scale_of(_db, preset)
		var m := _match(preset, 2)
		assert_almost_eq(m.rules.vision_default_m, 100.0 * k, 1e-9)
		for t in m.state.tanks:
			var plain := GunDef.from_dict(t.def.gun.id, _db.gun(t.def.gun.id), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
			assert_almost_eq(t.def.vision_m, 100.0 * k, 1e-9, "%s sight %s" % [preset, t.tank_id])
			assert_almost_eq(t.def.gun.max_range_m, plain.max_range_m * k, 1e-9, "%s gun range %s" % [preset, t.def.gun.id])


func test_gun_range_keeps_its_ratio_to_sight_in_every_preset_for_every_gun() -> void:
	# today the gun reaches 110 m, the sight 100 m (ADR 0016: "about the sight"); every preset keeps that ratio (guns below 110 stay below)
	var base := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	for preset in RangePresets.ids(_db):
		var rules := _rules(preset)
		for gun_id in _db.gun_ids():
			var g := GunDef.from_dict(gun_id, _db.gun(gun_id), rules)
			var g0 := GunDef.from_dict(gun_id, _db.gun(gun_id), base)
			assert_almost_eq(g.max_range_m / rules.vision_default_m, g0.max_range_m / base.vision_default_m, 1e-9, "%s %s: the ratio of today" % [preset, gun_id])
			assert_lte(g.max_range_m, RangePresets.presets(_db)[preset]["reach_m"] + 1e-9, "%s %s: no gun reaches past the preset" % [preset, gun_id])


func test_own_tank_vision_is_scaled_too() -> void:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"), 0.5)
	var t: Dictionary = _db.tank("pz4g").duplicate(true)
	t["vision_m"] = 80
	var gun := GunDef.from_dict("kwk40_l48", _db.gun("kwk40_l48"), rules)
	assert_eq(TankDef.from_dicts("pz4g", t, gun, rules).vision_m, 40.0, "a tank's own vision_m is scaled")
	t.erase("vision_m")
	assert_eq(TankDef.from_dicts("pz4g", t, gun, rules).vision_m, 50.0, "the default is the scaled default")


func test_vision_range_in_the_sim_follows_the_preset() -> void:
	var m := _match("short")
	var sight := 100.0 * 45.0 / 110.0   # 40.9 m
	SimTestUtil.place(m, 0, Vector2(-30, 40), 90.0)
	SimTestUtil.place(m, 1, Vector2(-30 + sight + 1.0, 40), 270.0)
	assert_false(Vision.can_see(m.state, 0, 1), "1 m beyond the short sight: not seen (100 m away it would be, in the long preset)")
	SimTestUtil.place(m, 1, Vector2(-30 + sight - 1.0, 40), 270.0)
	assert_true(Vision.can_see(m.state, 0, 1), "1 m inside it: seen")
	assert_almost_eq(Vision.own_range(m.state, m.state.tanks[0]), sight, 1e-9)
	var ml := _match("long")
	SimTestUtil.place(ml, 0, Vector2(-30, 40), 90.0)
	SimTestUtil.place(ml, 1, Vector2(-30 + sight + 1.0, 40), 270.0)
	assert_true(Vision.can_see(ml.state, 0, 1), "the same distance in the long preset is seen")


# --- abilities -------------------------------------------------------------------------------------------------------

func test_ability_distances_scale() -> void:
	var k := RangePresets.scale_of(_db, "short")
	var ar := AbilityRules.from_db(_db, 30, k)
	var ar0 := AbilityRules.from_db(_db, 30)
	assert_almost_eq(float(ar.params("observe")["sight_add_m"]), float(ar0.params("observe")["sight_add_m"]) * k, 1e-9)
	assert_almost_eq(float(ar.params("smoke_shell")["range_m"]), float(ar0.params("smoke_shell")["range_m"]) * k, 1e-9)
	assert_almost_eq(ar.blind_sight_m, ar0.blind_sight_m * k, 1e-9)
	assert_almost_eq(ar.ambush_sight_cap_m, ar0.ambush_sight_cap_m * k, 1e-9)
	assert_eq(ar.params("smoke_screen")["radius_m"], ar0.params("smoke_screen")["radius_m"], "a cloud keeps its size")
	assert_eq(ar.params("repair_aura")["radius_m"], ar0.params("repair_aura")["radius_m"], "so does the repair aura")
	assert_eq(float(ar0.params("observe")["sight_add_m"]), 25.0, "the data itself is untouched (the copy was scaled)")


# --- the bots' bands -----------------------------------------------------------------------------------------------

func test_bot_bands_scale_and_movement_keys_stay() -> void:
	var keys: Dictionary = _db.rules("ranges")["ai_scaled"]
	for preset in ["short", "medium"]:
		var k := RangePresets.scale_of(_db, preset)
		for level in ["easy", "normal", "hard"]:
			var p := BotProfile.from_dict(_db.ai("difficulty"), level, 30, k, keys)
			var p0 := BotProfile.from_dict(_db.ai("difficulty"), level, 30)
			assert_true(p.valid, "profile %s %s: %s" % [preset, level, p.errors])
			for field: String in ["engage_range_m", "fire_range_m", "flank_radius_m", "cover_search_m", "cover_seek_m", "retreat_safe_m", "retreat_step_m", "idle_aim_m"]:
				assert_almost_eq(float(p.get(field)), float(p0.get(field)) * k, 1e-9, "%s %s %s" % [preset, level, field])
			for field: String in ["arrive_m", "probe_len_m", "path_clearance_m", "waypoint_reach_m", "search_reach_m", "unblock_max_m", "hold_arrive_m", "cover_gap_m", "cover_cache_m"]:
				assert_eq(p.get(field), p0.get(field), "%s stays" % field)
			assert_eq(p.min_range_frac, p0.min_range_frac, "fractions stay")
			assert_eq(p.arc_classes.size(), p0.arc_classes.size())
			for i in p.arc_classes.size():
				for f: String in ["stand_m", "range_lo_m", "range_hi_m"]:
					assert_almost_eq(float(p.arc_classes[i][f]), float(p0.arc_classes[i][f]) * k, 1e-9, "arc class %s" % f)
				assert_eq(p.arc_classes[i]["max_speed_mps"], p0.arc_classes[i]["max_speed_mps"], "a muzzle speed is not a distance")
		# the fight band sits inside the gun and the sight in every level: the bots do not stand where they cannot shoot
		var hard := BotProfile.from_dict(_db.ai("difficulty"), "hard", 30, k, keys)
		assert_lt(hard.engage_range_m, 100.0 * k)
		assert_lt(hard.fire_range_m, 110.0 * k)


func test_bot_ability_rules_scale() -> void:
	var k := RangePresets.scale_of(_db, "short")
	var rules: Dictionary = _db.ai("abilities")["rules"]
	var s := RangePresets.scale_ability_rules(_db, rules, k)
	assert_almost_eq(float(s["precision_shot"]["min_range_m"]), 55.0 * k, 1e-9)
	assert_almost_eq(float(s["sprint"]["min_goal_m"]), 18.0 * k, 1e-9)
	assert_eq(s["brace"], rules["brace"])
	assert_eq(float(rules["precision_shot"]["min_range_m"]), 55.0, "the data is untouched")
	assert_eq(RangePresets.scale_ability_rules(_db, rules, 1.0), rules.duplicate(true), "long: a plain copy")


func test_the_bot_reads_the_scale_of_its_match() -> void:
	var m := _match("short", 2)
	var bot := DuelBot.new(_db, m, 1, "normal")
	assert_eq(bot.errors.size(), 0)
	var k := RangePresets.scale_of(_db, "short")
	assert_almost_eq(bot.profile.engage_range_m, 55.0 * k, 1e-9)
	var m_long := _match("long", 2)
	assert_eq(DuelBot.new(_db, m_long, 1, "normal").profile.engage_range_m, 55.0)


# --- arcing guns over a 2.5 m wall --------------------------------------------------------------------------------

## The flight of the arcing gun [param gun_id] (tank [param tank_id], configuration [param cfg]) of [param preset] from [param distance] metres
## before an aim point on the ground (aim height 0.9 m) that lies [param behind_m] metres behind the wall `wall_mid` of skirmish_01 (2.5 m high,
## x -0.75 .. 0.75, z -7 .. 7), fired along +x.
func _lob(preset: String, tank_id: String, gun_id: String, cfg: String, distance: float, behind_m: float = 9.0) -> Dictionary:
	var rules := _rules(preset)
	var loadout := {"gun": gun_id}
	if cfg != "":
		loadout["configuration"] = cfg
	var def := TankDef.compose(_db, tank_id, loadout, rules)
	var m := _match(preset)
	var target_x := 0.75 + behind_m
	return Ballistics.predict(def.gun, rules, Vector2(target_x - distance, 0), def.muzzle_height_m, deg_to_rad(90.0), Vector2(target_x, 0), 0.9, m.state)


const _LOBBERS: Array = [["pz4g", "kwk37_l24", "short_75"], ["m4_75", "m4_105", "howitzer_105"], ["m4_75", "qf3in_how", ""]]


func test_arcing_gravity_follows_the_reach() -> void:
	assert_eq(RangePresets.arc_gravity_mult_of(_db, "long"), 1.0)
	assert_almost_eq(RangePresets.arc_gravity_mult_of(_db, "short"), 110.0 / 45.0, 1e-9)
	var long_def := TankDef.compose(_db, "m4_75", {"gun": "m4_105", "configuration": "howitzer_105"}, _rules("long"))
	var short_def := TankDef.compose(_db, "m4_75", {"gun": "m4_105", "configuration": "howitzer_105"}, _rules("short"))
	assert_eq(long_def.gun.gravity_mult, 3.0, "long: the data")
	assert_almost_eq(short_def.gun.gravity_mult, 3.0 * 110.0 / 45.0, 1e-9)
	var flat := TankDef.compose(_db, "pz4g", {"gun": "kwk40_l48"}, _rules("short"))
	assert_eq(flat.gun.gravity_mult, 1.0, "a flat gun keeps its gravity")


func test_arcing_guns_clear_the_2_5_m_wall_at_short_range() -> void:
	for c: Array in _LOBBERS:
		# the aim point 9 m behind the wall; shooters 30 to 44 m from it (the short reach is 45 m): the L/24 (max +20 deg) from 30 m, the howitzers from 25 m
		for d in [30.0, 35.0, 40.0, 44.0]:
			var pred := _lob("short", c[0], c[1], c[2], d)
			assert_true(pred["reachable"], "%s at %s m is within the gun's elevation" % [c[1], d])
			assert_ne(pred["end_kind"], "obstacle", "%s at %s m: the shell clears the wall" % [c[1], d])
			assert_true(pred["end_kind"] in ["ground", "range"], "%s at %s m: and flies on to the ground / the range stop (%s)" % [c[1], d, pred["end_kind"]])
		for d in [25.0]:
			if c[1] != "kwk37_l24":
				assert_ne(_lob("short", c[0], c[1], c[2], d)["end_kind"], "obstacle", "%s at %s m clears it too" % [c[1], d])


func test_arcs_still_clear_walls_at_medium_range() -> void:
	for c: Array in _LOBBERS:
		for d in [45.0, 50.0]:   # (a barn stands at x -54..-46: longer shots would start inside it)
			var pred := _lob("medium", c[0], c[1], c[2], d)
			assert_ne(pred["end_kind"], "obstacle", "%s medium %s m clears the wall (%s %s %s)" % [c[1], d, pred["end_id"], pred["landing_point"], pred["elevation_deg"]])


func test_a_lob_too_close_to_the_wall_cannot_clear_it_documented_limit() -> void:
	# a limit of arcs, not of the presets: at 15 m even a steep lob has no room (the same holds for the data gravity at long range)
	for c: Array in _LOBBERS:
		assert_eq(_lob("short", c[0], c[1], c[2], 12.0)["end_kind"], "obstacle", "%s at 12 m: the wall is in the way" % c[1])
