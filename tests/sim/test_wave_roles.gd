extends GutTest
## Wave roles (ADR 0063): composition time bands and offsets, `structure_damage_mult`, splash and magazines on unit guns, reach past own sight (team vision),
## target priority per role, the per-unit stop range. Real data on lanes_01 (lane_main along z = 0 from x = -245 to 245, team 0 west; pillbox_depot_e is a team 1
## pillbox at (130, -35)). Structures hold their fire (`_match` quiet).

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")


func after_each() -> void:
	SimTestUtil.cleanup()


# --- helpers (as tests/sim/test_match_core.gd) -------------------------------------------------------------------------

func _match(seats: Array = [[0, "pz4h"], [1, "m4_75"]], park: bool = true) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	for seat: Array in seats:
		s.add_seat(int(seat[0]), str(seat[1]))
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	for u in m.state.units:
		u.reload_left_s = 1.0e9   # the structures hold their fire
	if park:
		SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
		SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


## A released vehicle at [param pos] heading east / west by team, standing still (its def is this match's own, so the speed change touches nobody else's match).
func _at(m: Match, def_id: String, team: int, pos: Vector2, stand: bool = true) -> UnitState:
	var def: UnitDef = m.state.unit_defs[def_id]
	if stand:
		def.speed_mps = 0.0
	var s := pos.x + 245.0 if team == 0 else 245.0 - pos.x
	var u := UnitState.make_vehicle(m.state.next_unit_id, team, def, pos, deg_to_rad(90.0 if team == 0 else 270.0), 0, 0, 0, 0)
	u.released = true
	u.path_s = s
	m.state.next_unit_id += 1
	m.state.units.append(u)
	return u


func _huge(u: UnitState) -> void:
	u.hp = 1000000
	u.max_hp = 1000000


func _shots_of(events: Array[SimEvent], unit: UnitState) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, &"unit_shot").filter(func(e: SimEvent) -> bool: return e.data["unit"] == unit.id)


## A hand-made HE shell of [param shooter] flying east from [param from] at [param height], with the shooter's gun, round and structure factor.
func _unit_shell(m: Match, shooter: UnitState, from: Vector2, height: float, speed: float, vz: float) -> ShellState:
	var shell := ShellState.make(-1, from, height, Vector2(1, 0), speed, vz, 0.0)
	shell.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	shell.owner_unit = shooter.id
	shell.owner_team = shooter.team
	shell.gun = shooter.def.gun
	shell.ammo = shooter.def.gun.default_ammo
	shell.structure_damage_mult = shooter.def.structure_damage_mult
	m.state.shells.append(shell)
	return shell


func _def(id: String) -> UnitDef:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	return UnitDef.from_dict(id, _db.unit(id), rules)


# --- data -----------------------------------------------------------------------------------------------------------

func test_the_role_keys_are_read_from_the_unit_files() -> void:
	var ls := _def("sdkfz251_9")
	assert_eq(ls.kind, UnitDef.KIND_LIGHT_SIEGE)
	assert_almost_eq(ls.structure_damage_mult, 4.0, 0.0001)
	assert_almost_eq(ls.stop_range_frac, 0.95, 0.0001)
	assert_eq(ls.target_priority, PackedStringArray(["structure", "vehicle", "tank"]))
	assert_gt(ls.gun.max_range_m, ls.sight_m, "the siege reaches past its own sight")
	assert_almost_eq(ls.gun.splash_radius_m, 5.0, 0.0001)
	assert_almost_eq(ls.gun.splash_damage_frac, 0.6, 0.0001)
	assert_eq(ls.gun.kind_of(), "he")
	assert_eq(ls.gun.mag_rounds, 0)
	var hs := _def("maultier_pzw42")
	assert_eq(hs.gun.mag_rounds, 8)
	assert_almost_eq(hs.gun.mag_interval_s, 0.3, 0.0001)
	assert_almost_eq(hs.gun.reload_s, 15.0, 0.0001)
	var ac := _def("sdkfz251_17")
	assert_eq(ac.target_priority, PackedStringArray(["vehicle", "tank", "structure"]))
	assert_almost_eq(ac.structure_damage_mult, 0.5, 0.0001)
	assert_eq([ac.rank_vehicle, ac.rank_tank, ac.rank_structure], [0, 1, 2])
	var plain := _def("sdkfz222")   # no role keys: the old defaults
	assert_almost_eq(plain.structure_damage_mult, 1.0, 0.0)
	assert_almost_eq(plain.stop_range_frac, -1.0, 0.0)
	assert_eq(plain.target_priority.size(), 0)
	assert_eq([plain.rank_vehicle, plain.rank_structure, plain.rank_tank], [0, 1, 2])
	assert_lt(plain.target_rank(UnitDef.KIND_BUNKER), plain.target_rank(UnitDef.KIND_HQ), "bunkers before the HQ")
	assert_lt(plain.target_rank(UnitDef.KIND_HQ), plain.target_rank(&"tank"))
	assert_lt(plain.target_rank(UnitDef.KIND_ARMOURED_CAR), plain.target_rank(UnitDef.KIND_BUNKER))
	var tank_first := _def("sdkfz251_22")
	assert_lt(tank_first.target_rank(&"tank"), tank_first.target_rank(UnitDef.KIND_ARMOURED_CAR))


func test_both_sides_of_every_slot_have_identical_numbers() -> void:
	var mr := _db.rules("match")
	for slot: String in ["fast", "armoured_car", "autocannon", "at_halftrack", "light_siege", "heavy_siege"]:
		var a := _normal(_db.unit(mr["sides"]["germany"][slot]))
		var b := _normal(_db.unit(mr["sides"]["allies"][slot]))
		assert_eq(a, b, "slot %s: the two sides' numbers" % slot)


func _normal(unit: Dictionary) -> Dictionary:
	var d := unit.duplicate(true)
	for k: String in ["id", "name", "side", "historical", "note", "source", "estimated", "refs"]:
		d.erase(k)
	(d["weapon"]["gun"] as Dictionary).erase("name")
	(d["weapon"]["gun"] as Dictionary).erase("caliber_mm")
	for r: String in d["weapon"]["gun"]["ammo"]:
		(d["weapon"]["gun"]["ammo"][r] as Dictionary).erase("pen_mm_table_ref")
	return d


# --- composition ------------------------------------------------------------------------------------------------------

func test_live_composition_roles_offsets_and_the_heavy_siege_time_band() -> void:
	var mr := MatchRules.from_dict(_db.rules("match"), 30)
	var base: Array[String] = ["fast", "armoured_car", "autocannon", "autocannon"]
	assert_eq(mr.wave_slots(0, 30 * 30), base, "wave 1: no AT, no siege")
	assert_eq(mr.wave_slots(1, 60 * 30), base + ["light_siege"] as Array[String], "wave 2 (offset 2): a light siege")
	assert_eq(mr.wave_slots(2, 90 * 30), base + ["at_halftrack"] as Array[String], "wave 3: the AT half-track")
	assert_eq(mr.wave_slots(3, 120 * 30), base, "wave 4 would carry the heavy siege, but it is before 420 s")
	assert_eq(mr.wave_slots(4, 150 * 30), base + ["light_siege"] as Array[String], "wave 5")
	# the heavy siege: waves 1, 4, 7, ... (w % 3 == 1) from 420 s: wave 13 (390 s) no, wave 16 (480 s) yes; wave 18 (540 s) is a 3rd-wave AT wave
	assert_false(mr.wave_slots(12, 390 * 30).has("heavy_siege"))
	assert_eq(mr.wave_slots(17, 540 * 30), ["fast", "armoured_car", "autocannon", "autocannon", "autocannon", "at_halftrack"] as Array[String], "540 s: growth +1 autocannon (300 s step), still w % 3 == 0")
	assert_true(mr.wave_slots(15, 480 * 30).has("heavy_siege"), "wave 16 at 480 s")
	assert_eq(mr.wave_slots(15, 480 * 30).count("light_siege"), 0, "the siege waves do not overlap")


func test_the_light_profile_has_the_same_roles_with_one_autocannon() -> void:
	var mr := MatchRules.from_dict(_db.rules("match"), 30, "light")
	assert_eq(mr.wave_slots(0, 30 * 30), ["fast", "armoured_car", "autocannon"] as Array[String])
	assert_eq(mr.wave_slots(1, 80 * 30), ["fast", "armoured_car", "autocannon", "light_siege"] as Array[String])
	assert_eq(mr.wave_slots(2, 130 * 30), ["fast", "armoured_car", "autocannon", "at_halftrack"] as Array[String])
	assert_eq(mr.super_add, [{"slot": "autocannon", "count": 1}] as Array[Dictionary])
	assert_true(mr.wave_slots(9, 480 * 30).has("heavy_siege"), "wave 10 at 480 s: 10 % 3 == 1, after 420 s")
	assert_false(mr.wave_slots(6, 330 * 30).has("heavy_siege"), "wave 7 at 330 s is before 420 s")


func _rules_with(entries: Array) -> MatchRules:
	var d := _db.rules("match").duplicate(true)
	d["composition"] = entries
	return MatchRules.from_dict(d, 30)


func test_a_time_band_includes_from_s_and_excludes_until_s() -> void:
	var mr := _rules_with([{"slot": "fast", "count": 1, "from_s": 100, "until_s": 200}])
	assert_eq(mr.wave_slots(0, 100 * 30 - 1).size(), 0, "one tick before from_s")
	assert_eq(mr.wave_slots(0, 100 * 30), ["fast"] as Array[String], "from_s itself is in")
	assert_eq(mr.wave_slots(0, 200 * 30 - 1), ["fast"] as Array[String], "the last tick before until_s")
	assert_eq(mr.wave_slots(0, 200 * 30).size(), 0, "until_s itself is out")
	var open := _rules_with([{"slot": "fast", "count": 1}])
	assert_eq(open.wave_slots(0, 0), ["fast"] as Array[String], "no band keys = always")
	assert_eq(open.composition[0]["wave_offset"], 0)
	assert_eq(open.composition[0]["until_ticks"], -1)


func test_wave_offset_picks_the_wave_inside_every_n() -> void:
	var waves: Array[int] = []
	var mr := _rules_with([{"slot": "fast", "count": 1, "every_n_waves": 3, "wave_offset": 2}])
	for w in 9:   # 0-based wave index, w + 1 is the number
		if mr.wave_slots(w, 0).size() > 0:
			waves.append(w + 1)
	assert_eq(waves, [2, 5, 8] as Array[int])
	var zero := _rules_with([{"slot": "fast", "count": 1, "every_n_waves": 3}])
	waves.clear()
	for w in 9:
		if zero.wave_slots(w, 0).size() > 0:
			waves.append(w + 1)
	assert_eq(waves, [3, 6, 9] as Array[int], "offset 0 is today's rule")
	var band := _rules_with([{"slot": "fast", "count": 1, "every_n_waves": 2, "wave_offset": 1, "from_s": 60}])
	assert_eq(band.wave_slots(0, 30 * 30).size(), 0, "right wave number, too early")
	assert_eq(band.wave_slots(0, 60 * 30).size(), 1)
	assert_eq(band.wave_slots(1, 60 * 30).size(), 0, "right time, wrong wave number")


# --- structure_damage_mult and splash -------------------------------------------------------------------------------------

func _he_damage_on_pillbox(m: Match, shooter: UnitState, pillbox: UnitState) -> int:
	pillbox.hp = pillbox.max_hp
	var shell := _unit_shell(m, shooter, Vector2(105, -35), 1.0, 200.0, 0.0)
	assert_not_null(shell)
	var hits := SimTestUtil.of_type(_run(m, 8), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["unit"], pillbox.id)
	return pillbox.max_hp - pillbox.hp


func test_structure_damage_mult_scales_a_unit_shell_on_a_structure() -> void:
	var m := _match()
	var siege := _at(m, "sdkfz251_9", 0, Vector2(-100, 0))
	var pb := m.state.structure_of_obstacle("pillbox_depot_e")
	var gun := siege.def.gun
	# HE pen 30 against the 60 mm plate: a partial hit with the HE minimum of 30 % (rules/armour.json he_min_mult), face multiplier 1 on a square hit
	var base := roundi(gun.damage * 0.3)
	assert_eq(_he_damage_on_pillbox(m, siege, pb), roundi(float(gun.damage) * siege.def.structure_damage_mult * 0.3), "x structure_damage_mult against a structure")
	siege.def.structure_damage_mult = 1.0   # (this match's own def)
	assert_eq(_he_damage_on_pillbox(m, siege, pb), base, "x1.0 = the plain HE partial")
	assert_gt(base, 0, "an HE shell does hurt a 60 mm pillbox plate (never 0 under the current rules)")
	# the autocannon's AP round only chips the 60 mm plate (chip_mult 0.10): 15 x 0.5 x 0.10 = 0.75 -> 1; without the 0.5 it would be 1.5 -> 2
	var ac := _at(m, "sdkfz251_17", 0, Vector2(-100, 0))
	assert_almost_eq(ac.def.structure_damage_mult, 0.5, 0.0001)
	assert_eq(_he_damage_on_pillbox(m, ac, pb), roundi(float(ac.def.gun.damage) * 0.5 * m.rules.armour.chip_mult), "the autocannon's 0.5")
	ac.def.structure_damage_mult = 1.0
	assert_eq(_he_damage_on_pillbox(m, ac, pb), roundi(float(ac.def.gun.damage) * m.rules.armour.chip_mult), "and without it")


func test_a_unit_shell_gets_its_own_factor_and_not_the_structures_tank_damage_mult() -> void:
	var m := _match()
	var siege := _at(m, "sdkfz251_9", 0, Vector2(-100, 0))
	var pb := m.state.structure_of_obstacle("pillbox_depot_e")
	pb.def = m.state.unit_defs["front_pillbox"]   # tank_damage_mult 0.5
	pb.max_hp = 100000
	assert_almost_eq(pb.def.tank_damage_mult, 0.5, 0.0001)
	assert_eq(_he_damage_on_pillbox(m, siege, pb), roundi(float(siege.def.gun.damage) * siege.def.structure_damage_mult * 0.3), "a unit shell: its own factor only, not x0.5 as well")
	# a tank's shell on the same structure: only the structure's tank_damage_mult
	var tank_shell := ShellState.make(0, Vector2(105, -35), 1.0, Vector2(1, 0), m.defs[0].gun.shell_speed_mps)
	tank_shell.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(tank_shell)
	pb.hp = pb.max_hp
	var hits := SimTestUtil.of_type(_run(m, 6), &"shell_hit")
	assert_eq(hits.size(), 1)
	var full := roundi(float(m.defs[0].gun.base_damage()) * 0.5)
	assert_eq(int(hits[0].data["damage"]), full, "a tank's shell: x0.5 and nothing else")


func test_a_unit_shell_splashes_enemies_and_spares_friends_with_the_structure_factor() -> void:
	var m := _match()
	var siege := _at(m, "sdkfz251_9", 0, Vector2(-100, 0))
	var gun := siege.def.gun
	# the shell lands on the ground 3 m short of the pillbox's west face (x = 127): d = 3 of radius 5, no direct hit
	var pb := m.state.structure_of_obstacle("pillbox_depot_e")
	var own := _at(m, "sdkfz222", 0, Vector2(123.0, -37.5))   # a friend at the impact point: no friendly splash
	own.reload_left_s = 1.0e9
	var enemy := _at(m, "opel_blitz", 1, Vector2(123.0, -32.0))   # an enemy truck 3 m from the impact
	_huge(enemy)
	var hp_own := own.hp
	var hp_enemy := enemy.hp
	var shell := _unit_shell(m, siege, Vector2(123.0, -35.0), 1.0, 10.0, -10.0)
	assert_eq(shell.ammo, "he")
	# flies 1 m east (to x = 124) and lands; the enemy truck stands at (123, -32): 3.16 m from the impact
	var events := _run(m, 6)
	var splashes := SimTestUtil.of_type(events, &"splash_hit")
	var on_pb: Array[SimEvent] = splashes.filter(func(e: SimEvent) -> bool: return e.data["unit"] == pb.id)
	var on_enemy: Array[SimEvent] = splashes.filter(func(e: SimEvent) -> bool: return e.data["unit"] == enemy.id)
	assert_eq(on_pb.size(), 1, "the pillbox takes the blast")
	assert_eq(on_enemy.size(), 1, "the enemy truck takes the blast")
	assert_eq(own.hp, hp_own, "no friendly splash")
	assert_lt(enemy.hp, hp_enemy)
	var d_pb := float(on_pb[0].data["distance"])
	assert_almost_eq(d_pb, 3.0, 0.05, "3 m from the impact to the pillbox's face")
	var raw := float(gun.damage) * siege.def.structure_damage_mult * gun.splash_damage_frac * (1.0 - d_pb / gun.splash_radius_m)
	assert_eq(int(on_pb[0].data["damage"]), roundi(raw * 0.3), "splash x structure_damage_mult on a structure (HE partial 30 %)")
	var d_en := float(on_enemy[0].data["distance"])
	var raw_en := float(gun.damage) * gun.splash_damage_frac * (1.0 - d_en / gun.splash_radius_m)
	assert_eq(int(on_enemy[0].data["damage"]), roundi(raw_en * 1.15), "a vehicle: no structure factor, an HE pen on its roof plate (face x1.15)")


# --- magazines ---------------------------------------------------------------------------------------------------------

func test_a_rocket_salvo_fires_its_clip_with_scatter_then_reloads() -> void:
	var m := _match()
	var rocket := _at(m, "maultier_pzw42", 0, Vector2(-100, 0))
	var truck := _at(m, "opel_blitz", 1, Vector2(-65, 0))   # 35 m: in its sight and range
	_huge(truck)
	var mag := rocket.def.gun.mag_rounds
	assert_eq(rocket.mag_left, mag, "a full clip at the start")
	var events := _run(m, 600)   # 20 s
	var shots := _shots_of(events, rocket)
	assert_gte(shots.size(), mag, "a clip")
	for i in mag - 1:
		var gap := shots[i + 1].tick - shots[i].tick
		assert_between(gap, 8, 10, "round %d: %d ticks after the one before (0.3 s = 9 ticks)" % [i + 1, gap])
	if shots.size() > mag:
		assert_gte(shots[mag].tick - shots[mag - 1].tick, 440, "the magazine reload (15 s = 450 ticks) after the last round")
	var dirs := {}
	for i in mag:
		dirs[str(shots[i].data["dir"])] = true
	assert_gt(dirs.size(), 2, "every round has its own draw: the salvo spreads")


func test_a_gun_without_a_magazine_fires_one_round_per_reload() -> void:
	var m := _match()
	var car := _at(m, "sdkfz222", 0, Vector2(-100, 0))
	assert_eq(car.def.gun.mag_rounds, 0)
	var truck := _at(m, "opel_blitz", 1, Vector2(-70, 0))
	_huge(truck)
	var shots := _shots_of(_run(m, 300), car)
	assert_gte(shots.size(), 3)
	var reload_ticks := roundi(car.def.gun.reload_s * 30.0)
	for i in shots.size() - 1:
		assert_between(shots[i + 1].tick - shots[i].tick, reload_ticks - 1, reload_ticks + 1)


func test_the_clip_is_hashed_only_for_a_magazine_gun() -> void:
	var m := _match()
	var car := _at(m, "sdkfz222", 0, Vector2(-100, 0))
	var rocket := _at(m, "maultier_pzw42", 0, Vector2(-90, 0))
	var h0 := _hash_of(car)
	car.mag_left = 3
	assert_eq(_hash_of(car), h0, "a one-shot unit hashes as before")
	var r0 := _hash_of(rocket)
	rocket.mag_left = 3
	assert_ne(_hash_of(rocket), r0, "a magazine unit hashes its clip")


func _hash_of(u: UnitState) -> int:
	var ctx := HashCtx.new()
	u.hash_into(ctx)
	return ctx.digest()


func test_the_clip_persists_when_the_target_dies_mid_burst_and_a_new_one_arrives() -> void:
	var m := _match()
	var rocket := _at(m, "maultier_pzw42", 0, Vector2(-100, 0))
	var mag := rocket.def.gun.mag_rounds
	var a := _at(m, "opel_blitz", 1, Vector2(-65, 0))
	_huge(a)
	var fired := 0
	for i in 300:
		fired += _shots_of(m.step({}), rocket).size()
		if fired == 3:
			break
	assert_eq(fired, 3, "three rounds of the burst")
	assert_eq(rocket.mag_left, mag - 3)
	Units.destroy(m.state, a, -1, -1, a.pos, [] as Array[SimEvent])
	_run(m, 90)   # idle for 3 s: no target, the clip is not refilled
	assert_eq(rocket.target_id, -1)
	assert_eq(rocket.mag_left, mag - 3, "a half-empty clip stays half empty without a target")
	var b := _at(m, "opel_blitz", 1, Vector2(-65, 0))
	_huge(b)
	var shots := _shots_of(_run(m, 150), rocket)
	assert_eq(shots.size(), mag - 3, "the rest of the clip, then the 15 s magazine reload")
	assert_eq(rocket.mag_left, 0)


# --- splash edge cases of unit shells ------------------------------------------------------------------------------------

func test_splash_still_hits_a_wave_unit_killed_in_the_same_tick() -> void:
	var m := _match()
	var siege := _at(m, "sdkfz251_9", 0, Vector2(-100, 0))
	var truck := _at(m, "opel_blitz", 1, Vector2(0, 40))
	truck.hp = 1
	truck.max_hp = 1
	var direct := _unit_shell(m, siege, Vector2(-5, 40), 1.0, 100.0, 0.0)   # kills it in the first tick
	var blast := _unit_shell(m, siege, Vector2(2, 44.5), 0.4, 0.1, -30.0)   # lands 3.3 m from its hull in the same tick
	var events := _run(m, 1)
	assert_false(truck.alive, "the direct hit killed it")
	var splashes: Array[SimEvent] = SimTestUtil.of_type(events, &"splash_hit").filter(
			func(e: SimEvent) -> bool: return e.data["unit"] == truck.id and e.data["shell"] == blast.id)
	assert_eq(splashes.size(), 1, "the later shell's blast still reaches the unit that died this tick (simultaneous resolution)")
	assert_ne(direct.id, blast.id)


# --- reach past own sight ----------------------------------------------------------------------------------------------

func test_a_siege_alone_beyond_its_sight_does_not_fire_but_fires_with_a_team_mate_who_sees() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]])
	var siege := _at(m, "sdkfz251_9", 0, Vector2(80, -20))
	var pb := m.state.structure_of_obstacle("pillbox_depot_e")
	var d := siege.pos.distance_to(pb.pos)
	assert_gt(d, siege.def.sight_m, "the pillbox is beyond the siege's own sight (%s m)" % str(siege.def.sight_m))
	assert_lt(d - 3.0, siege.def.gun.max_range_m, "but inside its reach")
	assert_false(Vision.team_sees_unit(m.state, 0, pb))
	var events := _run(m, 120)
	assert_eq(siege.target_id, -1, "alone: no target")
	assert_eq(_shots_of(events, siege).size(), 0, "and no shot")
	# a team-mate wave unit within its own sight of the pillbox
	var spotter := _at(m, "sdkfz222", 0, Vector2(105, -30))
	spotter.def.gun.max_range_m = 1.0   # (this match's own gun: the spotter does not shoot the pillbox itself)
	assert_true(Vision.team_sees_unit(m.state, 0, pb), "the spotter sees it")
	events = _run(m, 120)
	assert_eq([siege.target_kind, siege.target_id], ["unit", pb.id], "now it is the siege's target")
	var shots := _shots_of(events, siege)
	assert_gt(shots.size(), 0, "and it fires from beyond its own sight")
	assert_eq(shots[0].data["target"], pb.id)
	# the spotter dies: the target is not seen any more, the siege drops it
	Units.destroy(m.state, spotter, -1, -1, spotter.pos, [] as Array[SimEvent])
	_run(m, 20)
	assert_eq(siege.target_id, -1, "no one sees the pillbox any more")


func test_a_tank_that_sees_the_pillbox_lets_the_siege_fire() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]])
	var siege := _at(m, "sdkfz251_9", 0, Vector2(80, -20))
	var pb := m.state.structure_of_obstacle("pillbox_depot_e")
	SimTestUtil.place(m, 0, Vector2(100, -30), 90.0)   # 30 m west of the pillbox: inside the tank's 50 m sight
	assert_true(Vision.team_sees_unit(m.state, 0, pb))
	_run(m, 30)
	assert_eq(siege.target_id, pb.id)


# --- target priority ---------------------------------------------------------------------------------------------------

## Team 0 unit [param def_id] at (100, -20) facing east, with the enemy pillbox in reach and in view, and an enemy truck and / or tank near it; returns what the
## unit targets after a think: `structure`, `vehicle`, `tank` or `none`.
func _pick(def_id: String, with_truck: bool, with_tank: bool) -> String:
	var m := _match([[0, "pz4h"], [1, "m4_75"]])
	var u := _at(m, def_id, 0, Vector2(100, -20))
	var spotter := _at(m, "m8_greyhound", 0, Vector2(105, -30))
	spotter.def.gun.max_range_m = 1.0
	var truck := _at(m, "opel_blitz", 1, Vector2(112, -12)) if with_truck else null
	if truck != null:
		_huge(truck)
	SimTestUtil.place(m, 1, Vector2(104, -4) if with_tank else Vector2(0, 140), 270.0 if with_tank else 180.0)
	var pb := m.state.structure_of_obstacle("pillbox_depot_e")
	assert_true(Vision.team_sees_unit(m.state, 0, pb), "the pillbox is seen")
	_run(m, 16)
	if u.target_id < 0:
		return "none"
	if u.target_kind == "tank":
		return "tank"
	return "structure" if u.target_id == pb.id else "vehicle"


func test_siege_picks_structures_first() -> void:
	assert_eq(_pick("sdkfz251_9", true, true), "structure", "structure, vehicle, tank: the pillbox, though a truck and a tank are nearer")


func test_autocannon_picks_vehicles_then_tanks_then_structures() -> void:
	assert_eq(_pick("sdkfz251_17", true, true), "vehicle")
	assert_eq(_pick("sdkfz251_17", false, true), "tank", "no vehicle: a tank before the pillbox")
	assert_eq(_pick("sdkfz251_17", false, false), "structure", "nothing else: the pillbox")


func test_a_unit_without_target_priority_keeps_the_old_order() -> void:
	assert_eq(_pick("sdkfz222", true, true), "vehicle")
	assert_eq(_pick("sdkfz222", false, true), "structure", "a bunker before a tank (vehicle, bunker, hq, tank)")


func test_an_at_halftrack_picks_a_tank_before_a_vehicle() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]])
	var at := _at(m, "sdkfz251_22", 0, Vector2(60, 0))
	var truck := _at(m, "opel_blitz", 1, Vector2(85, 0))   # 25 m ahead, nearer than the tank
	_huge(truck)
	SimTestUtil.place(m, 1, Vector2(95, 2), 270.0)
	_run(m, 16)
	assert_eq([at.target_kind, at.target_id], ["tank", m.state.tanks[1].id], "tank, vehicle, structure")
	m.state.tanks[1].alive = false
	_run(m, 16)
	assert_eq([at.target_kind, at.target_id], ["unit", truck.id], "no tank: the truck")


func test_a_structure_class_takes_the_bunkers_before_the_hq_and_skips_a_closed_hq() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]])
	var u := _at(m, "sdkfz251_17", 0, Vector2(250, 5))   # (an all-round weapon; the autocannon's structure class is its last)
	var hq := m.state.structure_of_obstacle("hq_e")
	var near := m.state.structure_of_obstacle("bunker_hq_e_s")
	var far := m.state.structure_of_obstacle("bunker_hq_e_n")
	for st in [hq, near, far]:
		assert_true(Vision.team_sees_unit(m.state, 0, st), "%s is seen" % st.def_id)
	assert_false(Depots.hq_damageable(m.state, 1), "the east HQ gate is closed")
	assert_lt(u.pos.distance_to(hq.pos), u.pos.distance_to(near.pos), "the HQ is the nearest")
	_run(m, 16)
	assert_eq(u.target_id, near.id, "the nearer bunker before the nearer HQ")
	Units.destroy(m.state, near, -1, -1, near.pos, [] as Array[SimEvent])
	_run(m, 16)
	assert_eq(u.target_id, far.id, "the other bunker")
	Units.destroy(m.state, far, -1, -1, far.pos, [] as Array[SimEvent])
	_run(m, 16)
	assert_eq(u.target_id, -1, "a closed HQ is no target")
	m.state.depots[1].owner = 0
	assert_true(Depots.hq_damageable(m.state, 1))
	_run(m, 16)
	assert_eq(u.target_id, hq.id, "an open HQ is")


# --- stop range ------------------------------------------------------------------------------------------------------

func test_a_siege_stops_at_its_own_fraction_of_its_reach() -> void:
	var m := _match()
	var siege := _at(m, "sdkfz251_9", 0, Vector2(-100, 0), false)
	siege.path_s = 145.0   # (x = -100 on lane 0)
	var truck := _at(m, "opel_blitz", 1, Vector2(0, 0))
	_huge(truck)
	var spotter := _at(m, "sdkfz222", 0, Vector2(-20, 3))   # sees the truck (20 m)
	spotter.def.gun.max_range_m = 1.0
	_huge(spotter)
	var frac := siege.def.stop_range_frac
	var reach := siege.def.gun.max_range_m
	var radius := 0.5 * minf(truck.def.length_m, truck.def.width_m)
	var arrived := -1
	for i in 900:
		m.step({})
		if siege.speed == 0.0 and siege.target_id == truck.id and siege.pos.distance_to(truck.pos) - radius < reach:
			arrived = i
			break
	assert_gte(arrived, 0, "the siege walked up and stopped")
	var d := siege.pos.distance_to(truck.pos) - radius
	assert_lte(d, reach * frac + 0.001, "inside its own stop range")
	assert_gt(d, reach * frac - siege.def.speed_mps / 30.0 - 0.001, "just inside it: not the brain's 0.7")
	assert_gt(frac, m.state.match_rules.stop_range_frac, "the siege's fraction is the longer one")
