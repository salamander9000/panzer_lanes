extends GutTest
## The view of the lanes_03 v2 front line and structure scaling (ADR 0062; sim: tests/sim/test_front_line.gd, test_structure_scaling.gd): the lock
## hints of the HUD, the chain ring and padlock of a locked depot, the step numerals and plates of stepped structures, the aim readout's title.
## The map is the live lanes_01 with two front pillboxes of team 0 gating depot_w (as in test_front_line.gd).

var _db: DataDB
var _world: Dictionary


func before_all() -> void:
	_db = EconomyTestUtil.edited_db(_add_front_line)
	_world = (JSON.parse_string(FileAccess.get_file_as_string("res://data/view/world.json")) as Dictionary)["map"]


func after_all() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


static func _add_front_line(files: Dictionary) -> void:
	assert(files.has("units/front_pillbox.json"), "the live data has the front pillbox unit (ADR 0062)")
	var map: Dictionary = files["maps/lanes_01.json"]
	for e: Array in [["front_w1", -125, -12], ["front_w2", -100, 50]]:
		(map["objectives"] as Array).append({"id": e[0], "kind": "bunker", "team": 0, "pos": [e[1], e[2]], "radius_m": 6,
				"label": "Front pillbox", "gates": ["depot_w"]})
		(map["obstacles"] as Array).append({"id": e[0], "kind": "box", "height": "high", "height_m": 2.5, "look": "pillbox",
				"center": [e[1], e[2]], "size": [6, 6], "heading_deg": 0})


func _match() -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray())
	return m


func _hud(m: Match) -> MatchHud:
	var hud: MatchHud = autofree(MatchHud.new())
	add_child(hud)
	hud.setup(_db.view("hud"), _world["objective"]["team_colors"])
	hud.bind(m, 0, null, null, null)
	return hud


func _locked_event(m: Match, tank: int, gates: int) -> SimEvent:
	return SimEvent.new(m.state.tick, &"capture_progress", {"depot": "depot_w", "owner": 0, "team": 1, "progress": 0.0, "state": "locked",
		"tanks": [tank], "locked": true, "gates_alive": gates})


# --- texts ---------------------------------------------------------------------------------------------------------

func test_step_numerals_and_titles() -> void:
	assert_eq(MatchHud.step_numeral(0), "")
	assert_eq(MatchHud.step_numeral(1), "I")
	assert_eq(MatchHud.step_numeral(2), "II")
	assert_eq(MatchHud.step_numeral(3), "III")
	assert_eq(MatchHud.step_numeral(4), "IV")
	assert_eq(MatchHud.step_numeral(9), "IX")
	assert_eq(MatchHud.step_numeral(14), "XIV")
	assert_eq(MatchHud.step_numeral(-3), "", "never negative")
	assert_eq(MatchHud.structure_title("Front pillbox", 0), "Front pillbox", "no numeral before the first step")
	assert_eq(MatchHud.structure_title("Front pillbox", 2), "Front pillbox II")


func test_lock_texts() -> void:
	var fmt := str(_db.view("hud")["match"]["lock"]["text"])
	assert_eq(MatchHud.lock_text(fmt, 2), "Depot locked: destroy the front pillboxes (2 left)")
	assert_eq(MatchHud.lock_text(fmt, 1), "Depot locked: destroy the front pillboxes (1 left)")
	assert_eq(MatchHud.lock_text(fmt, -1), "Depot locked: destroy the front pillboxes (0 left)", "never negative")
	assert_eq(ObjectiveView.lock_label("LOCKED (%d)", 3), "LOCKED (3)")
	assert_eq(ObjectiveView.lock_label(str(_world["objective"]["lock"]["label"]), 1), "LOCKED (1)", "the shipped format takes the gates left")


func test_plate_wanted_for_damaged_units_and_stepped_structures() -> void:
	var m := _match()
	var pill := EconomyTestUtil.add_unit(m, "front_pillbox", 0, Vector2(-125, -12))
	assert_false(MatchHud.plate_wanted(pill, 1.0, 5.0), "undamaged, step 0: no plate")
	pill.step = 2
	assert_true(MatchHud.plate_wanted(pill, 1.0, 5.0), "stepped and close enough: the plate with its numeral")
	assert_false(MatchHud.plate_wanted(pill, 1.0, 0.5), "stepped but far away: no clutter")
	pill.hp -= 10
	assert_true(MatchHud.plate_wanted(pill, 1.0, 0.0), "damaged: always (at the new max hp)")
	var wave := EconomyTestUtil.add_unit(m, "pillbox", 0, Vector2(0, 0))
	wave.step = 1
	wave.hp -= 1
	assert_true(MatchHud.plate_wanted(wave, 1.0, 0.0), "any damaged unit")


# --- the HUD hints -------------------------------------------------------------------------------------------------

func test_standing_in_a_locked_ring_toasts_the_gates_left_and_repeats_slowly() -> void:
	var m := _match()
	var hud := _hud(m)
	var toasts: Array[String] = []
	hud.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	hud.on_step([_locked_event(m, 0, 2)])
	assert_eq(toasts, ["Depot locked: destroy the front pillboxes (2 left)"] as Array[String])
	hud.on_step([_locked_event(m, 0, 2)])
	assert_eq(toasts.size(), 1, "the repeat is held back")
	hud.on_step([_locked_event(m, 1, 2)])
	assert_eq(toasts.size(), 1, "another tank in the ring: not the player's hint")
	for i in 5 * 30:
		m.step({})
	hud.on_step([_locked_event(m, 0, 1)])
	assert_eq(toasts.size(), 2, "after repeat_s again")
	assert_eq(toasts[1], "Depot locked: destroy the front pillboxes (1 left)")


func test_the_last_gate_falling_tells_the_attackers_only() -> void:
	var m := _match()
	var hud := _hud(m)   # the player is on team 0
	var toasts: Array[String] = []
	hud.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	hud.on_step([SimEvent.new(1, &"depot_lock", {"depot": "depot_w", "owner": 0, "locked": false, "gates_alive": 0})])
	assert_eq(toasts.size(), 0, "the owner's side is not told")
	hud.on_step([SimEvent.new(1, &"depot_lock", {"depot": "depot_e", "owner": 1, "locked": false, "gates_alive": 0})])
	assert_eq(toasts, ["Depot E is open: capture it"] as Array[String])
	hud.on_step([SimEvent.new(1, &"depot_lock", {"depot": "depot_e", "owner": 1, "locked": true, "gates_alive": 1})])
	assert_eq(toasts.size(), 1, "a lock coming on is not announced as open")


# --- the depot ring ------------------------------------------------------------------------------------------------

func test_a_locked_depot_wears_a_chain_ring_a_padlock_and_the_count_under_it() -> void:
	var map := MapDef.from_dict("lanes_01", _db.map("lanes_01"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var ov: ObjectiveView = autofree(ObjectiveView.new())
	add_child(ov)
	ov.build(map, _world)
	var ring := ov.get_node("Ring_depot_w") as MeshInstance3D
	var label := ov.get_node("Label_depot_w") as Label3D
	var plain := label.text
	assert_null(ov.get_node_or_null("LockLabel_depot_w"), "no lock label while the depot is open")
	var plain_verts: int = (ring.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	var blue := Color(0.3, 0.6, 1.0)
	assert_true(ov.set_depot_lock("depot_w", true, 2, blue, Color.RED, 0.0))
	assert_eq(label.text, plain, "the depot keeps its own name on the ring's north edge")
	var lock := ov.get_node("LockLabel_depot_w") as Label3D
	assert_eq(lock.text, "LOCKED (2)")
	assert_true(lock.visible)
	var o: ObjectiveDef = map.objectives[0]
	for ob in map.objectives:
		if ob.id == "depot_w":
			o = ob
	assert_lt(lock.position.distance_to(Vector3(o.pos.x, 0.5, o.pos.y)), o.radius_m, "the label sits inside the depot ring")
	assert_gt(lock.position.z, o.pos.y, "under the padlock (south of it on the screen)")
	var locked_verts: int = (ring.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	assert_gt(locked_verts, plain_verts + 300, "the chain ring and the padlock are extra geometry")
	assert_true(ov.set_depot("depot_w", blue, Color.RED, 0.4), "a capture arc redraw keeps the lock")
	assert_eq(lock.text, "LOCKED (2)")
	assert_true(ov.set_depot_lock("depot_w", true, 1, blue, Color.RED, 0.0))
	assert_eq(lock.text, "LOCKED (1)")
	assert_true(ov.set_depot_lock("depot_w", false, 0, blue, Color.RED, 0.0))
	assert_false(lock.visible, "open again")
	assert_eq((ring.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(), plain_verts)
	assert_false(ov.set_depot_lock("hq_w", true, 1, blue, Color.RED, 0.0), "only depots and bunkers")


func test_a_structure_that_stepped_up_wears_its_numeral_in_its_label() -> void:
	var map := MapDef.from_dict("lanes_01", _db.map("lanes_01"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var ov: ObjectiveView = autofree(ObjectiveView.new())
	add_child(ov)
	ov.build(map, _world)
	var label := ov.get_node("Label_front_w1") as Label3D
	assert_eq(label.text, "Front pillbox")
	assert_true(ov.set_step("front_w1", 1))
	assert_eq(label.text, "Front pillbox I", "step I shows a numeral (the aim title and the world label agree)")
	assert_true(ov.set_step("front_w1", 2))
	assert_eq(label.text, "Front pillbox II")
	var blue := Color(0.3, 0.6, 1.0)
	assert_true(ov.set_depot("front_w1", blue, blue, 0.0), "a ring redraw keeps the numeral")
	assert_eq(label.text, "Front pillbox II")
	assert_true(ov.set_step("front_w1", 0))
	assert_eq(label.text, "Front pillbox")
	assert_false(ov.set_step("hq_w", 1))


# --- the minimap -----------------------------------------------------------------------------------------------------

func test_minimap_draws_a_locked_depot_and_its_gates() -> void:
	var m := _match()
	var mm: Minimap = autofree(Minimap.new())
	add_child(mm)
	mm.setup(_db.view("minimap"), m.state.map)
	var sight := SightView.new()
	mm.bind(m, 0, sight)
	m.step({})
	assert_true(m.state.depots[0].locked or m.state.depots[1].locked, "depot_w is locked by the two pillboxes")
	sight.refresh(m.state)
	mm.tick(1.0)
	await get_tree().process_frame
	assert_gt(mm.dynamic_redraws, 0)
	assert_eq(m.state.depots[0].gate_units.size() + m.state.depots[1].gate_units.size(), 2)
