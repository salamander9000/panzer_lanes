extends GutTest
## No friendly fire (ADR 0034 amendment, David 2026-12-01, closes B112): a shell passes through every friendly tank, wave vehicle and living
## structure (its obstacle too) and still hits enemies, houses, wrecks, rubble and the ground. Real data on lanes_01 (team 0 west): tank 0 =
## Germany (pz2), tank 1 = Allies (stuart); allies are added by hand. Heading 90 = east (+x), 270 = west.

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match() -> Match:
	var m := EconomyTestUtil.new_match(_db, [[0, "m4_75"], [1, "stuart"]])   # (a 45 m flat gun: the 20 mm of the pz2 reaches only 35 m and the stock pz4g lobs 40 m, ADR 0045)
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)   # parked out of the way: every test places what it needs
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	return m


## Tank 0 fires at [param aim] for [param ticks] ticks; returns the events.
func _fire(m: Match, aim: Vector2, ticks: int = 40) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({0: TankCommand.make(0.0, 0.0, aim, true)}))
	return out


func _hits_on(events: Array[SimEvent], key: String, id: int) -> int:
	var n := 0
	for e in SimTestUtil.of_type(events, &"shell_hit"):
		n += 1 if int(e.data.get(key, -1)) == id else 0
	return n


# --- tanks -------------------------------------------------------------------------------------------------------

func test_a_shell_passes_a_friendly_tank_and_hits_the_enemy_behind_it() -> void:
	var m := _match()
	var ally := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(-60, 0))
	SimTestUtil.place(m, 0, Vector2(-100, 0), 90.0)
	SimTestUtil.place(m, ally.id, Vector2(-80, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(-65, 0), 270.0)
	var events := _fire(m, Vector2(-65, 0))
	assert_eq(_hits_on(events, "target", ally.id), 0, "the ally is not hit")
	assert_gt(_hits_on(events, "target", 1), 0, "the enemy behind it is")
	assert_eq(ally.hp, ally.max_hp, "the ally took nothing")


func test_an_enemy_tank_in_the_way_still_stops_the_shell() -> void:
	var m := _match()
	var other := EconomyTestUtil.add_tank(m, 1, "stuart", Vector2(-60, 0))
	SimTestUtil.place(m, 0, Vector2(-100, 0), 90.0)
	SimTestUtil.place(m, other.id, Vector2(-80, 0), 270.0)
	SimTestUtil.place(m, 1, Vector2(-65, 0), 270.0)
	var events := _fire(m, Vector2(-65, 0))
	assert_gt(_hits_on(events, "target", other.id), 0, "the nearer enemy takes it")
	assert_eq(_hits_on(events, "target", 1), 0, "the one behind does not")


func test_the_sweep_skips_friendly_tanks_by_the_owner_team_also_in_a_view() -> void:
	var m := _match()
	var ally := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(-80, 0))
	SimTestUtil.place(m, 0, Vector2(-100, 0), 90.0)
	SimTestUtil.place(m, ally.id, Vector2(-80, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(-65, 0), 270.0)
	var a := Vector3(-95, 1.2, 0)
	var b := Vector3(-55, 1.2, 0)
	var none: Array[int] = []
	var r := Shells.sweep(m.state, 0, a, b, none)
	assert_eq(r["kind"], "tank")
	assert_eq(int(r["tank"]), 1, "through the ally into the enemy")
	# a preview view of the team has the tanks in another order / not indexed by id: the same rule
	var seen: Array[int] = [1]
	var view := ShotPreview.view_state(m.state, 0, seen)
	var rv := Shells.sweep(view, 0, a, b, none)
	assert_eq(int(rv["tank"]), 1, "the preview view passes the ally too")
	var pv := ShotPreview.preview(view, m.state.tanks[0], Vector2(-65, 0), m.rules)
	assert_eq(pv["end_kind"], "tank")
	assert_eq(int(pv["end_id"]), 1, "the path ends on the enemy")
	assert_false(pv["path_blocked"], "an ally blocks nothing")


# --- wave units and structures ---------------------------------------------------------------------------------

func test_a_shell_passes_a_friendly_wave_vehicle() -> void:
	var m := _match()
	SimTestUtil.place(m, 0, Vector2(-100, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(-65, 0), 270.0)
	var own := EconomyTestUtil.add_unit(m, "sdkfz251_1", 0, Vector2(-80, 0))
	own.reload_left_s = 1.0e9
	var events := _fire(m, Vector2(-65, 0))
	assert_eq(_hits_on(events, "unit", own.id), 0, "the own half-track is not hit")
	assert_eq(own.hp, own.max_hp)
	assert_gt(_hits_on(events, "target", 1), 0, "the enemy tank behind it is")


func test_an_enemy_wave_vehicle_still_takes_the_hit() -> void:
	var m := _match()
	SimTestUtil.place(m, 0, Vector2(-100, 0), 90.0)
	var foe := EconomyTestUtil.add_unit(m, "sdkfz251_1", 1, Vector2(-70, 0))
	foe.reload_left_s = 1.0e9
	var events := _fire(m, Vector2(-70, 0))
	assert_gt(_hits_on(events, "unit", foe.id), 0)
	assert_lt(foe.hp, foe.max_hp)


func test_a_shell_passes_a_friendly_structure_and_its_obstacle() -> void:
	var m := _match()
	# the own AT bunker west of the front at (-224, -22) (team 0): the shooter at (-205, -22) fires west through it at an enemy tank
	SimTestUtil.place(m, 0, Vector2(-205, -22), 270.0)
	SimTestUtil.place(m, 1, Vector2(-245, -22), 90.0)
	var bunker := m.state.structure_of_obstacle("bunker_hq_w_n")
	assert_not_null(bunker)
	assert_eq(bunker.team, 0)
	var events := _fire(m, Vector2(-245, -22), 60)
	assert_eq(bunker.hp, bunker.max_hp, "the own bunker took nothing")
	assert_eq(_hits_on(events, "unit", bunker.id), 0)
	assert_gt(_hits_on(events, "target", 1), 0, "the enemy tank behind it is hit")
	assert_true(SimTestUtil.of_type(events, &"shell_expired").is_empty() or _hits_on(events, "target", 1) > 0)


func test_a_shell_passes_the_own_hq_box() -> void:
	var m := _match()
	SimTestUtil.place(m, 0, Vector2(-240, 0), 270.0)
	SimTestUtil.place(m, 1, Vector2(-280, 0), 90.0)   # behind the own HQ box at (-266, 0)
	var events := _fire(m, Vector2(-280, 0), 60)
	var hq := m.state.hq_of(0)
	assert_eq(hq.hp, hq.max_hp, "the own HQ took nothing")
	assert_eq(SimTestUtil.of_type(events, &"hq_immune").size(), 0)
	assert_gt(_hits_on(events, "target", 1), 0, "the enemy tank behind the HQ is hit")


func test_an_enemy_structure_still_stops_and_takes_the_shell() -> void:
	var m := _match()
	# team 0 fires east at team 1's bunker (232, -27): it is damaged as before
	SimTestUtil.place(m, 0, Vector2(218, -27), 90.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	var bunker := m.state.structure_of_obstacle("bunker_hq_e_n")
	assert_eq(bunker.team, 1)
	var events := _fire(m, Vector2(232, -27), 60)
	assert_gt(_hits_on(events, "unit", bunker.id), 0, "an enemy structure is still hit")
	assert_lt(bunker.hp, bunker.max_hp)


func test_the_rubble_of_a_destroyed_structure_still_stops_every_shell() -> void:
	var m := _match()
	var bunker := m.state.structure_of_obstacle("bunker_hq_w_n")
	bunker.alive = false   # destroyed: its obstacle stays on the map as rubble and stops shells (today's behaviour), the own ones too
	bunker.hp = 0
	var none: Array[int] = []
	var r := Shells.sweep(m.state, 0, Vector3(-205, 1.2, -22), Vector3(-250, 1.2, -22), none)
	assert_eq(r["kind"], "obstacle", "the rubble stops an own shell")
	assert_eq(r["id"], "bunker_hq_w_n")
	var r1 := Shells.sweep(m.state, 1, Vector3(-205, 1.2, -22), Vector3(-250, 1.2, -22), none)
	assert_eq(r1["kind"], "obstacle", "and an enemy one")


func test_a_house_and_the_ground_still_stop_a_shell_of_any_team() -> void:
	var m := _match()
	var none: Array[int] = []
	# house_w1 at (-205, 32), 14 x 18, 5 m high
	var r := Shells.sweep(m.state, 0, Vector3(-230, 1.2, 32), Vector3(-180, 1.2, 32), none)
	assert_eq(r["kind"], "obstacle")
	assert_eq(r["id"], "house_w1")
	var g := Shells.sweep(m.state, 0, Vector3(-100, 0.5, 100), Vector3(-90, -0.5, 100), none)
	assert_eq(g["kind"], "ground")


# --- shells of wave units ----------------------------------------------------------------------------------------

func test_a_unit_shell_passes_its_own_tanks_and_structures_and_hits_the_enemy() -> void:
	var m := _match()
	var ally := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(-80, 0))
	SimTestUtil.place(m, ally.id, Vector2(-80, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(-65, 0), 270.0)
	var none: Array[int] = []
	var a := Vector3(-100, 1.2, 0)
	var b := Vector3(-55, 1.2, 0)
	var r := Shells.sweep(m.state, -1, a, b, none, 0)   # a team 0 unit's shell
	assert_eq(r["kind"], "tank")
	assert_eq(int(r["tank"]), 1, "through its own tank into the enemy")
	# through an own structure (not the one it was fired from)
	var s := Shells.sweep(m.state, -1, Vector3(-205, 1.2, -22), Vector3(-250, 1.2, -22), none, 0)
	assert_ne(s["kind"], "obstacle", "an own bunker does not stop it")
	# the enemy's structure does
	var e := Shells.sweep(m.state, -1, Vector3(216, 1.2, -27), Vector3(240, 1.2, -27), none, 0)
	assert_eq(e["kind"], "obstacle")
	assert_eq(e["id"], "bunker_hq_e_n")


func test_a_captured_depot_bunker_lets_its_new_owners_shells_through() -> void:
	var m := _match()
	var none: Array[int] = []
	var pillbox := m.state.structure_of_obstacle("pillbox_depot_e")   # team 1's at (130, -35)
	var before := Shells.sweep(m.state, 0, Vector3(110, 1.2, -35), Vector3(160, 1.2, -35), none)
	assert_eq(before["id"], "pillbox_depot_e", "the enemy pillbox stops team 0")
	pillbox.team = 0   # captured: it follows the new owner
	var after := Shells.sweep(m.state, 0, Vector3(110, 1.2, -35), Vector3(160, 1.2, -35), none)
	assert_ne(after["id"], "pillbox_depot_e", "now it is friendly: the shell passes its obstacle")
