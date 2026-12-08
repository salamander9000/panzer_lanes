extends GutTest
## The front line of lanes_03 v2 (design/specs/progression.md "lanes_03 v2 front line and structure scaling (2026-12-08)"; sim/units/depots.gd,
## match_world.gd, world/objective_def.gd, data validator): a `bunker` objective with `gates` [depot ids] is a front pillbox. While one lives the enemy
## cannot gain capture progress on the depots it gates (`DepotState.locked`, events `depot_lock` and `capture_progress` state `locked`), and it is never
## paired with a depot, so it never flips. The map is the frozen snapshot's lanes_01 (depot_w at (-130, 0) r 22 of team 0, depot_e at (130, 0)
## of team 1, capture_s 10) with two front pillboxes of team 0 added: `front_w1` (-125, -12, 13 m from the depot: nearer than its own pillbox
## at (-130, 35)) and `front_w2` (-100, 50), both gating `depot_w`.

const DEPOT_W := Vector2(-130, 0)
const IN_RING := Vector2(-130, 12)   # inside depot_w's ring, clear of the pillboxes' boxes

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.snapshot_edited_db(_add_front_line)


func after_all() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


## The edit that adds the front pillboxes: unit def, label, objectives with `gates` and their obstacles.
static func _add_front_line(files: Dictionary) -> void:
	var fp: Dictionary = (files["units/pillbox.json"] as Dictionary).duplicate(true)
	fp["id"] = "front_pillbox"
	fp["name"] = "Front pillbox"
	fp["hp"] = 1000
	files["units/front_pillbox.json"] = fp
	files["rules/match.json"]["structures"]["labels"]["Front pillbox"] = "front_pillbox"
	var map: Dictionary = files["maps/lanes_01.json"]
	for e: Array in [["front_w1", -125, -12], ["front_w2", -100, 50]]:
		(map["objectives"] as Array).append({"id": e[0], "kind": "bunker", "team": 0, "pos": [e[1], e[2]], "radius_m": 6,
				"label": "Front pillbox", "gates": ["depot_w"]})
		(map["obstacles"] as Array).append({"id": e[0], "kind": "box", "height": "high", "height_m": 2.5, "look": "pillbox",
				"center": [e[1], e[2]], "size": [6, 6], "heading_deg": 0})


## A 1v1 match, structures quiet, no waves, tanks parked far from every ring.
func _match(db: DataDB = null, depot_start: int = -1) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.depot_start = depot_start
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(db if db != null else _db, s, 1)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	m.state.match_rules.waves_on = false
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


func _of(events: Array[SimEvent], type: StringName) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, type)


func _kill(m: Match, objective: String) -> void:
	var u := m.state.structure_of_obstacle(objective)
	Units.destroy(m.state, u, -1, -1, u.pos, [] as Array[SimEvent])


# --- map data and validator ----------------------------------------------------------------------------------------------

func test_gates_and_the_forest_look_validate() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		_add_front_line(files)
		for o: Dictionary in files["maps/lanes_01.json"]["obstacles"]:
			if o["id"] == "front_w2":
				o["look"] = "forest")
	assert_eq(r["errors"], PackedStringArray(), "gates on a same-team depot and the `forest` look are valid")


func test_validator_refuses_bad_gates() -> void:
	var cases: Dictionary = {
		"an unknown id": func(o: Dictionary) -> void: o["gates"] = ["nope"],
		"an objective that is no depot": func(o: Dictionary) -> void: o["gates"] = ["bunker_hq_w_n"],
		"the other team's depot": func(o: Dictionary) -> void: o["gates"] = ["depot_e"],
		"an empty list": func(o: Dictionary) -> void: o["gates"] = [],
		"a string": func(o: Dictionary) -> void: o["gates"] = "depot_w",
		"a neutral bunker": func(o: Dictionary) -> void: o["team"] = null,
	}
	for what: String in cases:
		var edit: Callable = cases[what]
		var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
			_add_front_line(files)
			for o: Dictionary in files["maps/lanes_01.json"]["objectives"]:
				if o["id"] == "front_w1":
					edit.call(o))
		assert_gt((r["errors"] as PackedStringArray).size(), 0, "refused: %s" % what)
		assert_true(" ".join(r["errors"] as PackedStringArray).contains("gates"), "names `gates`: %s (%s)" % [what, str(r["errors"])])


func test_validator_refuses_a_depot_listed_twice() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		_add_front_line(files)
		for o: Dictionary in files["maps/lanes_01.json"]["objectives"]:
			if o["id"] == "front_w1":
				o["gates"] = ["depot_w", "depot_w"])
	assert_gt((r["errors"] as PackedStringArray).size(), 0)
	assert_true(" ".join(r["errors"] as PackedStringArray).contains("listed twice"), str(r["errors"]))


func test_gates_and_the_front_label_go_together() -> void:
	# (a) `gates` with a label that maps to no unit, and with the ordinary pillbox label (whose other objectives have no gates)
	for label: String in ["Nowhere", "Pillbox"]:
		var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
			_add_front_line(files)
			for o: Dictionary in files["maps/lanes_01.json"]["objectives"]:
				if o["id"] == "front_w1":
					o["label"] = label)
		assert_gt((r["errors"] as PackedStringArray).size(), 0, "label '%s' with gates is refused" % label)
		assert_true(" ".join(r["errors"] as PackedStringArray).contains("pillbox") or label == "Nowhere", str(r["errors"]))
	# (b) one objective of the front label without `gates`
	var r2 := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		_add_front_line(files)
		for o: Dictionary in files["maps/lanes_01.json"]["objectives"]:
			if o["id"] == "front_w2":
				o.erase("gates"))
	assert_gt((r2["errors"] as PackedStringArray).size(), 0)
	assert_true(" ".join(r2["errors"] as PackedStringArray).contains("front pillbox label"), str(r2["errors"]))
	# the pair is fine: both with gates (test_gates_and_the_forest_look_validate), and a map with no gates may use any label
	var r3 := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["rules/match.json"]["structures"]["labels"]["Front pillbox"] = "pillbox")
	assert_eq(r3["errors"], PackedStringArray(), "no gates on the map: the label rule is silent")


func test_validator_refuses_gates_on_other_kinds() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		for o: Dictionary in files["maps/lanes_01.json"]["objectives"]:
			if o["id"] == "depot_w":
				o["gates"] = ["depot_w"])
	assert_gt((r["errors"] as PackedStringArray).size(), 0, "only a bunker gates")


func test_map_def_reads_gates() -> void:
	var m := _match()
	var seen := 0
	for obj in m.state.map.objectives:
		if obj.id == "front_w1" or obj.id == "front_w2":
			assert_true(obj.is_gate())
			assert_eq(obj.gates, PackedStringArray(["depot_w"]))
			seen += 1
		else:
			assert_false(obj.is_gate(), "%s is no front pillbox" % obj.id)
	assert_eq(seen, 2)


# --- never flips -------------------------------------------------------------------------------------------------------------

func test_a_front_pillbox_is_never_a_depots_bunker() -> void:
	var m := _match()
	var w := m.state.depots[0]
	assert_eq(m.state.units[w.bunker_unit].objective_id, "pillbox_depot_w", "front_w1 is nearer (13 m vs 35 m) but gates: skipped")
	for d in m.state.depots:
		var b := m.state.unit(d.bunker_unit)
		assert_false(b.objective_id.begins_with("front_"), "%s: its bunker is a depot pillbox" % d.id)
	assert_eq(w.gate_units.size(), 2)
	assert_eq(m.state.depots[1].gate_units.size(), 0)
	assert_eq(m.state.structure_of_obstacle("front_w1").def_id, "front_pillbox", "the label picks the def")


func test_capture_flips_only_the_depot_pillbox() -> void:
	var m := _match()
	var w := m.state.depots[0]
	w.gate_units = PackedInt32Array()   # (the rule would refuse: take the gate away to see what a flip does)
	SimTestUtil.place(m, 1, IN_RING, 90.0)
	var ev := _run(m, 320)
	assert_eq(_of(ev, &"captured").size(), 1)
	assert_eq(m.state.structure_of_obstacle("pillbox_depot_w").team, 1, "the depot pillbox follows the depot")
	assert_eq(m.state.structure_of_obstacle("front_w1").team, 0, "a front pillbox never flips")
	assert_eq(m.state.structure_of_obstacle("front_w2").team, 0)


# --- the lock ----------------------------------------------------------------------------------------------------------------

func test_depot_lock_is_announced_at_the_start_for_a_locked_depot_only() -> void:
	var m := _match()
	var ev := _run(m, 3)
	var locks := _of(ev, &"depot_lock")
	assert_eq(locks.size(), 1, "one event, for the depot with gates")
	assert_eq(locks[0].tick, 0)
	assert_eq(locks[0].data["depot"], "depot_w")
	assert_eq(locks[0].data["locked"], true)
	assert_eq(locks[0].data["gates_alive"], 2)
	assert_eq(locks[0].data["owner"], 0)
	assert_true(m.state.depots[0].locked)
	assert_false(m.state.depots[1].locked, "a depot without gates is never locked")


func test_an_enemy_in_a_locked_ring_makes_no_progress_and_is_told() -> void:
	var m := _match()
	var w := m.state.depots[0]
	SimTestUtil.place(m, 1, IN_RING, 90.0)
	var ev := _run(m, 400)   # more than capture_s 10 s
	assert_eq(w.progress, 0.0, "no progress while a gate lives")
	assert_eq(w.owner, 0)
	assert_eq(_of(ev, &"captured").size(), 0)
	var prog := _of(ev, &"capture_progress")
	assert_gt(prog.size(), 1, "reported")
	assert_eq(prog[0].data["state"], DepotState.STATE_LOCKED)
	assert_eq(prog[0].data["locked"], true)
	assert_eq(prog[0].data["gates_alive"], 2)
	assert_eq(prog[0].data["team"], 1)
	assert_eq(prog[0].data["tanks"], [1], "the blocked tank")
	assert_lte(prog.size(), 400 / 15 + 2, "on the change and then every progress_event_s (0.5 s), not every tick")
	for e in prog:
		assert_eq(e.data["state"], DepotState.STATE_LOCKED)


func test_the_owner_in_the_ring_changes_nothing_and_an_idle_ring_is_quiet() -> void:
	var m := _match()
	var w := m.state.depots[0]
	SimTestUtil.place(m, 0, IN_RING, 90.0)
	var ev := _run(m, 60)
	assert_eq(_of(ev, &"capture_progress").size(), 0, "the owner alone: nothing to report")
	SimTestUtil.place(m, 1, IN_RING + Vector2(4, 0), 90.0)
	ev = _run(m, 60)
	assert_eq(w.progress, 0.0)
	assert_eq(_of(ev, &"capture_progress")[0].data["state"], DepotState.STATE_LOCKED, "both present on a locked depot: locked, not contested")


func test_existing_progress_decays_while_locked() -> void:
	var m := _match()
	var w := m.state.depots[0]
	w.progress = 0.5   # (set by hand: the rule never lets it rise)
	SimTestUtil.place(m, 1, IN_RING, 90.0)
	_run(m, 60)
	assert_almost_eq(w.progress, 0.5 - m.state.match_rules.capture_decay_per_s * 2.0, 0.001, "decays as if nobody stood there")


func test_capture_is_refused_while_a_gate_lives_and_allowed_after_the_last_falls() -> void:
	var m := _match()
	var w := m.state.depots[0]
	SimTestUtil.place(m, 1, IN_RING, 90.0)
	_run(m, 100)
	assert_eq(w.progress, 0.0)
	_kill(m, "front_w1")
	var ev := _run(m, 30)
	var locks := _of(ev, &"depot_lock")
	assert_eq(locks.size(), 1, "gates_alive changed")
	assert_eq(locks[0].data["locked"], true)
	assert_eq(locks[0].data["gates_alive"], 1)
	assert_eq(w.progress, 0.0, "one gate left: still refused")
	_kill(m, "front_w2")
	ev = _run(m, 1)
	locks = _of(ev, &"depot_lock")
	assert_eq(locks.size(), 1)
	assert_eq(locks[0].data["locked"], false)
	assert_eq(locks[0].data["gates_alive"], 0)
	assert_false(w.locked)
	ev = _run(m, 320)
	assert_eq(_of(ev, &"captured").size(), 1, "now the depot can be taken")
	assert_eq(w.owner, 1)
	assert_false(_of(ev, &"capture_progress").any(func(e: SimEvent) -> bool: return e.data["state"] == DepotState.STATE_LOCKED))


func test_capture_takes_the_full_time_from_the_tick_the_gate_falls() -> void:
	var m := _match()
	_kill(m, "front_w1")
	_kill(m, "front_w2")
	SimTestUtil.place(m, 1, IN_RING, 90.0)
	var flipped_at := -1
	for i in 400:
		for e in m.step({}):
			if e.type == &"captured":
				flipped_at = m.state.tick - 1
	assert_eq(flipped_at, 299, "capture_s 10 = 300 ticks, as on an ungated depot")


func test_the_gate_locks_only_against_the_enemy_of_its_team() -> void:
	# team 1 holds depot_w from tick 0 (depot_start): the gates are team 0's, so they do not lock team 0's own recapture
	var m := _match(null, 1)
	var w := m.state.depots[0]
	assert_eq(w.owner, 1)
	SimTestUtil.place(m, 0, IN_RING, 90.0)
	var ev := _run(m, 60)
	assert_false(w.locked, "a gate of the capturing team does not lock")
	assert_eq(_of(ev, &"depot_lock").size(), 0)
	assert_gt(w.progress, 0.0, "capture runs")


func test_the_lock_is_deterministic_and_hashed() -> void:
	var hashes: Array[int] = []
	var logs: Array[String] = []
	for i in 2:
		var m := _match()
		SimTestUtil.place(m, 1, IN_RING, 90.0)
		var lines := PackedStringArray()
		for t in 200:
			if t == 100:
				_kill(m, "front_w1")
			for e in m.step({}):
				lines.append(JSON.stringify(e.to_dict()))
		hashes.append(m.state_hash())
		logs.append("\n".join(lines))
	assert_eq(hashes[0], hashes[1])
	assert_true(logs[0] == logs[1], "identical event logs")
	# the lock flags are part of the state
	var a := DepotState.new()
	a.gate_units = PackedInt32Array([3])
	var b := DepotState.new()
	b.gate_units = PackedInt32Array([3])
	b.locked = true
	var ca := HashCtx.new()
	a.hash_into(ca)
	var cb := HashCtx.new()
	b.hash_into(cb)
	assert_ne(ca.digest(), cb.digest())
	# a depot without gates hashes exactly as before (nothing of the lock is written)
	var plain := DepotState.new()
	var plain_locked := DepotState.new()
	plain_locked.locked = true
	var c1 := HashCtx.new()
	plain.hash_into(c1)
	var c2 := HashCtx.new()
	plain_locked.hash_into(c2)
	assert_eq(c1.digest(), c2.digest())
