extends GutTest
## `MatchSetup.depot_start`, the review aid behind `--hold-depots=0|1`: a team holds every depot from tick 0.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _match(depot_start: int) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_02"
	s.start = "hq"
	s.match_rules = true
	s.depot_start = depot_start
	s.add_seat(0, "pz4g")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray())
	return m


func _owners(m: Match) -> Array[int]:
	var out: Array[int] = []
	for d in m.state.depots:
		out.append(d.owner)
	return out


func _wave_flags(m: Match, team: int) -> Array[bool]:
	var out: Array[bool] = []
	for t in 910:
		for e in m.step({}):
			if e.type == &"wave_spawned" and int(e.data["team"]) == team:
				out.append(bool(e.data["super"]))
	return out


func test_default_keeps_the_owners_the_map_names() -> void:
	var m := _match(-1)
	assert_gt(m.state.depots.size(), 0)
	for d in m.state.depots:
		assert_eq(d.owner, d.map_team, "%s: the map's owner" % d.id)
	assert_eq(_owners(m).count(0), _owners(m).count(1), "each team has its own depots")


func test_team_0_holds_every_depot_at_tick_0() -> void:
	var m := _match(0)
	assert_eq(m.state.tick, 0)
	for d in m.state.depots:
		assert_eq(d.owner, 0, "%s held by team 0" % d.id)
	assert_true(_owners(m).size() > 0)
	var enemy_side := 0
	for d in m.state.depots:
		if d.map_team == 1:
			enemy_side += 1
	assert_gt(enemy_side, 0, "some depots are the enemy's by the map")


func test_the_first_wave_of_the_holder_is_a_super_wave_on_a_lane_with_an_enemy_depot() -> void:
	var m := _match(0)
	var flags := _wave_flags(m, 0)
	assert_gt(flags.size(), 0, "team 0 spawned waves")
	assert_true(flags.has(true), "a team-0 wave is super: %s" % str(flags))


func test_the_other_team_gets_no_super_wave() -> void:
	var m := _match(0)
	var flags := _wave_flags(m, 1)
	assert_gt(flags.size(), 0)
	assert_false(flags.has(true), "team 1 holds nothing")


func test_default_start_has_no_super_wave_at_all() -> void:
	var m := _match(-1)
	var flags := _wave_flags(m, 0)
	assert_gt(flags.size(), 0)
	assert_false(flags.has(true))


func test_team_1_can_hold_everything_too() -> void:
	var m := _match(1)
	for d in m.state.depots:
		assert_eq(d.owner, 1)


func test_a_value_outside_minus_one_to_one_is_refused() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_02"
	s.start = "hq"
	s.match_rules = true
	s.depot_start = 2
	s.add_seat(0, "pz4g")
	var errs := Match.check_setup(_db, s)
	assert_gt(errs.size(), 0)
	assert_string_contains("\n".join(errs), "depot_start")
