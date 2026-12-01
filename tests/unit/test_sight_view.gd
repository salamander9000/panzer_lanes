extends GutTest
## SightView's lookup sets and its shared shot-preview view (task perf-60fps): same answers as the array scans and as the sim's
## ShotPreview.view_state.


func _match_at(ticks: int) -> Match:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var m := Match.new(db, MatchSeats.make_setup(db, "lanes_01", 5, ["germany", "allies"]), 1, false)
	var brains: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		brains.append(MatchBot.new(db, m, seat, "normal"))
	for n in ticks:
		var commands: Dictionary = {}
		for b in brains:
			commands[b.seat_id] = b.command_for_tick(m)
		m.step(commands)
	return m


func test_preview_view_equals_the_sims_view_state() -> void:
	var m := _match_at(1500)
	var sight := SightView.new(0, 0)
	sight.refresh(m.state)
	var want := ShotPreview.view_state(m.state, 0, sight.seen)
	var got := sight.preview_view(m.state)
	assert_gt(got.units.size(), 0, "match mode: units are in it")
	assert_eq(got.tanks, want.tanks)
	assert_eq(got.units, want.units)
	assert_eq(got.tick, want.tick)
	assert_same(got.map, want.map)
	assert_same(sight.preview_view(m.state), got, "once per refresh")
	sight.refresh(m.state)
	assert_ne(sight.preview_view(m.state), got, "a refresh makes a new one")


func test_lookups_match_the_arrays_and_survive_a_replaced_array() -> void:
	var m := _match_at(1200)
	var sight := SightView.new(0, 0)
	sight.refresh(m.state)
	for t in m.state.tanks:
		assert_eq(sight.tank_shown(t), t.team == 0 or not t.alive or sight.seen.has(t.id), "tank %d" % t.id)
		assert_eq(sight.was_seen(t.id), sight.seen.has(t.id))
	for u in m.state.units:
		assert_eq(sight.unit_shown(u), u.team == 0 or sight.seen_units.has(u.id), "unit %d" % u.id)
	var enemy: TankState = m.state.tanks[m.state.tanks.size() - 1]
	sight.seen = [enemy.id] as Array[int]   # a test assigns a new array: the table must not answer for the old one
	assert_true(sight.tank_shown(enemy))
	sight.seen = [] as Array[int]
	assert_eq(sight.tank_shown(enemy), not enemy.alive)
	sight.seen.append(enemy.id)   # edited in place
	assert_true(sight.tank_shown(enemy))
