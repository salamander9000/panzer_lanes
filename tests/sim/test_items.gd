extends GutTest
## Inventory items (ADR 0036; sim/economy/items.gd): the repair kit (heal over time, cancelled by damage, cooldown, refusals) and the
## binoculars (still delay, sight bonus through the real Vision). Real data on lanes_01; tank 0 = Germany pz2 at its HQ.

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


## A match whose tank 0 carries [param items] (`[id, count]` per slot).
func _match(items: Array = []) -> Match:
	var m := EconomyTestUtil.new_match(_db)
	var t := m.state.tanks[0]
	for i in items.size():
		t.econ.slot_item[i] = items[i][0]
		t.econ.slot_count[i] = items[i][1]
	return m


func _use(m: Match, slot: int) -> Array[SimEvent]:
	return m.step({0: EconomyTestUtil.item_cmd(slot)})


func _refusal(events: Array[SimEvent]) -> String:
	var r := EconomyTestUtil.of(events, &"item_refused")
	return "" if r.is_empty() else str(r[0].data["reason"])


# --- repair kit ----------------------------------------------------------------------------------------------------

func test_the_repair_kit_heals_a_share_of_max_hp_evenly_over_its_duration_and_ends() -> void:
	var m := _match([["repair_kit", 2]])
	var t := m.state.tanks[0]
	t.hp = 100
	var total := roundi(0.3 * float(t.max_hp))
	var events := _use(m, 0)
	assert_eq(EconomyTestUtil.of(events, &"item_used").size(), 1)
	assert_eq(EconomyTestUtil.of(events, &"item_used")[0].data["item"], "repair_kit")
	assert_eq(t.econ.slot_count[0], 1, "one is used up")
	assert_true(t.econ.repair_active())
	var healed: Array[SimEvent] = events.duplicate()
	var hp_at: Dictionary = {}
	for i in 149:
		healed.append_array(m.step({}))
		hp_at[i + 2] = t.hp
	assert_almost_eq(float(hp_at[75] - 100), float(total) / 2.0, 1.5, "about half done after half the 5 s")
	assert_eq(t.hp, 100 + total, "the whole heal landed")
	assert_false(t.econ.repair_active())
	var ended := EconomyTestUtil.of(healed, &"item_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "done")
	var sum := 0
	var tank_healed := EconomyTestUtil.of(healed, &"tank_healed")
	for e in tank_healed:
		assert_eq(e.data["source"], "repair_kit")
		sum += int(e.data["amount"])
	assert_eq(sum, total, "the heal events add up to the heal")
	assert_true(tank_healed.size() <= 6, "reported about once a second, not every tick")
	# no more heal afterwards
	EconomyTestUtil.run(m, 30)
	assert_eq(t.hp, 100 + total)


func test_the_heal_never_goes_past_max_hp() -> void:
	var m := _match([["repair_kit", 1]])
	var t := m.state.tanks[0]
	t.hp = t.max_hp - 3
	_use(m, 0)
	EconomyTestUtil.run(m, 160)
	assert_eq(t.hp, t.max_hp)
	assert_eq(t.econ.slot_item[0], "", "the last kit empties the slot")
	assert_eq(t.econ.slot_count[0], 0)


func test_damage_cancels_the_repair_but_a_bounce_does_not() -> void:
	var m := _match([["repair_kit", 1]])
	var t := m.state.tanks[0]
	t.hp = 100
	_use(m, 0)
	EconomyTestUtil.run(m, 40)
	var hp := t.hp
	assert_true(hp > 100)
	var events: Array[SimEvent] = []
	Economy.on_hit(m.state, m.state.tanks[1], t, 0, events)   # a bounce: no damage
	assert_true(t.econ.repair_active())
	assert_eq(events.size(), 0)
	t.hp -= 10
	Economy.on_hit(m.state, m.state.tanks[1], t, 10, events)
	var ended := EconomyTestUtil.of(events, &"item_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "hit")
	assert_false(t.econ.repair_active())
	EconomyTestUtil.run(m, 120)
	assert_eq(t.hp, hp - 10, "nothing heals after the hit")


func test_a_real_shell_cancels_the_repair() -> void:
	var m := EconomyTestUtil.new_match(_db, [[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[1]
	t.econ.slot_item[0] = "repair_kit"
	t.econ.slot_count[0] = 1
	t.hp = 100
	SimTestUtil.place(m, 0, Vector2(-20, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(20, 0), 270.0)   # its front faces the shooter (40 m: inside the gun range, ADR 0045)
	m.step({1: EconomyTestUtil.item_cmd(0)})
	assert_true(t.econ.repair_active())
	var cmd := TankCommand.make(0.0, 0.0, Vector2(20, 0), true)
	var events: Array[SimEvent] = []
	for i in 150:
		events.append_array(m.step({0: cmd}))
		if not t.econ.repair_active():
			break
	assert_false(t.econ.repair_active(), "the shell stopped the kit")
	var ended := EconomyTestUtil.of(events, &"item_ended")
	assert_eq(ended[0].data["reason"], "hit")


func test_death_ends_the_repair() -> void:
	var m := _match([["repair_kit", 1]])
	var t := m.state.tanks[0]
	t.hp = 100
	_use(m, 0)
	t.alive = false   # (a death that no shell reported)
	var events := m.step({})
	assert_false(t.econ.repair_active())
	assert_eq(EconomyTestUtil.of(events, &"item_ended").size(), 1)


func test_refusals_full_hp_empty_slot_running_cooldown_passive_slot_range_and_dead() -> void:
	var m := _match([["repair_kit", 2], ["binoculars", 1]])
	var t := m.state.tanks[0]
	assert_eq(Items.check(m.state, t, 0), "full_hp")
	assert_eq(_refusal(_use(m, 0)), "full_hp")
	assert_eq(t.econ.slot_count[0], 2, "a refusal costs nothing")
	assert_eq(_refusal(_use(m, 2)), "empty_slot")
	assert_eq(_refusal(_use(m, 1)), "passive")
	assert_eq(_refusal(_use(m, 4)), "unknown")
	t.hp = 50
	var start := m.state.tick
	assert_eq(_refusal(_use(m, 0)), "")
	assert_eq(_refusal(_use(m, 0)), "running", "one repair at a time")
	EconomyTestUtil.run(m, 150)   # the repair is done; the cooldown (15 s from the use) is not
	t.hp = 50
	assert_eq(Items.check(m.state, t, 0), "cooldown")
	assert_true(Items.cooldown_left_s(m.state, t, "repair_kit") > 8.0)
	assert_eq(_refusal(_use(m, 0)), "cooldown")
	# ready again exactly 450 ticks after the use
	var ready := start + 450
	while m.state.tick < ready:
		m.step({})
	assert_eq(m.state.tick, ready)
	assert_eq(Items.cooldown_left_s(m.state, t, "repair_kit"), 0.0)
	assert_eq(Items.check(m.state, t, 0), "")
	assert_eq(_refusal(_use(m, 0)), "")
	assert_eq(t.econ.slot_item[0], "", "the second kit is gone too")
	t.alive = false
	assert_eq(Items.check(m.state, t, 0), "dead")


func test_the_item_survives_death_and_respawn_with_its_cooldown() -> void:
	var m := _match([["repair_kit", 2]])
	var t := m.state.tanks[0]
	t.hp = 50
	_use(m, 0)
	EconomyTestUtil.run(m, 10)
	t.hp = 0
	t.alive = false
	t.respawn_tick = m.state.tick + 5
	EconomyTestUtil.run(m, 10)
	assert_true(t.alive)
	assert_eq(t.econ.slot_count[0], 1)
	t.hp = 10
	assert_eq(Items.check(m.state, t, 0), "cooldown", "the cooldown kept running")


# --- binoculars ----------------------------------------------------------------------------------------------------

func _bino_setup() -> Match:
	var m := _match([["binoculars", 1]])
	var vision := m.state.tanks[0].def.vision_m
	SimTestUtil.place(m, 0, Vector2(-90, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(-90 + vision + 8.0, 0), 270.0)   # 8 m beyond the normal sight (the bonus is +15 m)
	return m


func test_binoculars_switch_on_after_the_still_delay_and_extend_the_real_sight() -> void:
	var m := _bino_setup()
	var t := m.state.tanks[0]
	assert_false(Vision.can_see(m.state, 0, 1), "out of the normal sight")
	assert_eq(Vision.own_range(m.state, t), t.def.vision_m)
	var events: Array[SimEvent] = []
	for i in 89:
		events.append_array(m.step({}))
	assert_false(t.econ.bino_on, "3 s = 90 ticks of standing still are needed (89 so far)")
	assert_false(Vision.can_see(m.state, 0, 1))
	events.append_array(m.step({}))
	assert_true(t.econ.bino_on)
	var bino := EconomyTestUtil.of(events, &"binoculars")
	assert_eq(bino.size(), 1)
	assert_eq(bino[0].data["on"], true)
	assert_eq(Items.sight_bonus(t), 15.0)
	assert_eq(Vision.own_range(m.state, t), t.def.vision_m + 15.0)
	assert_true(Vision.can_see(m.state, 0, 1), "the enemy at +8 m is seen now")
	assert_true(Vision.team_visible_enemies(m.state, 0).has(1), "the team's sight too (fog, spotting)")
	assert_false(Vision.can_see(m.state, 1, 0), "only the viewer's own range grows")


func test_the_turret_may_turn_but_moving_switches_the_binoculars_off() -> void:
	var m := _bino_setup()
	var t := m.state.tanks[0]
	var cmd := TankCommand.new()
	for i in 100:
		cmd.aim_point = Vector2(-90, 50) if i % 2 == 0 else Vector2(-40, -50)   # the turret keeps turning
		m.step({0: cmd})
	assert_true(t.econ.bino_on, "turning the turret does not count as moving")
	var events: Array[SimEvent] = []
	var drive := TankCommand.make(1.0, 0.0)
	for i in 3:
		events.append_array(m.step({0: drive}))
	assert_false(t.econ.bino_on, "driving: off at once")
	var bino := EconomyTestUtil.of(events, &"binoculars")
	assert_eq(bino.size(), 1)
	assert_eq(bino[0].data["on"], false)
	assert_eq(Items.sight_bonus(t), 0.0)
	assert_eq(t.econ.still_ticks, 0)
	# the delay starts again once it stops
	var stop := TankCommand.make(0.0, 0.0)
	for i in 400:
		m.step({0: stop})
		if absf(t.speed) < 0.001:
			break
	assert_false(t.econ.bino_on)
	EconomyTestUtil.run(m, 95)
	assert_true(t.econ.bino_on, "on again after 3 s still")


func test_binoculars_need_to_be_carried_and_stop_when_the_tank_dies() -> void:
	var m := _bino_setup()
	var t := m.state.tanks[0]
	EconomyTestUtil.run(m, 100)
	assert_true(t.econ.bino_on)
	t.econ.slot_item[0] = ""   # sold
	t.econ.slot_count[0] = 0
	var events := m.step({})
	assert_false(t.econ.bino_on)
	assert_eq(EconomyTestUtil.of(events, &"binoculars")[0].data["on"], false)
	t.econ.slot_item[1] = "binoculars"
	t.econ.slot_count[1] = 1
	EconomyTestUtil.run(m, 100)
	assert_true(t.econ.bino_on, "any slot works")
	t.alive = false
	events = m.step({})
	assert_false(t.econ.bino_on, "a dead tank sees nothing extra")
	assert_eq(EconomyTestUtil.of(events, &"binoculars").size(), 1)
	assert_eq(Items.sight_bonus(t), 0.0)


func test_a_tank_without_binoculars_never_gets_the_bonus() -> void:
	var m := _match()
	EconomyTestUtil.run(m, 120)
	assert_false(m.state.tanks[0].econ.bino_on)
	assert_eq(Items.sight_bonus(m.state.tanks[0]), 0.0)


# --- validator ------------------------------------------------------------------------------------------------------

func test_the_validator_wants_binoculars_to_be_passive() -> void:
	var broken := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		(files["items.json"]["items"]["binoculars"] as Dictionary)["passive"] = false)
	var errors: PackedStringArray = broken["errors"]
	assert_eq(errors.size(), 1, str(errors))
	assert_true(errors[0].contains("binoculars must be passive"), errors[0])
	var missing := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		(files["items.json"]["items"]["binoculars"] as Dictionary).erase("passive"))
	assert_eq((missing["errors"] as PackedStringArray).size(), 1)
	var fine := EconomyTestUtil.edited_load(func(_files: Dictionary) -> void: pass)
	assert_eq((fine["errors"] as PackedStringArray).size(), 0)
