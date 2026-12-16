extends GutTest
## Crushing (ADR 0070, design/specs/destructible_scenery.md "Round 3"; sim/world/scenery.gd `resolve_ram`, collision.gd, obstacle_index.gd): a hull flattens a tree, fence or wall by
## momentum = weight x approach speed x (1 + crush) at the first tick of a contact; solid below the class minimum, chip (shared hit points) between the chip and break
## momentum, break with a speed keep above. Hand-made map `m_test` (+-100 m); `t_med` = 6 x 3 m, 25 t (override with `weight`), max 10 m/s; test scenery rules = the live crush
## classes (tree_large 20 t / break 180 / chip 60, wall_low 220 / 80, wall_brick 380 / 120, wall_reinforced 38 t / 400 / 180, tree_small and fence yield). A tank drives north
## (-z, heading 0) at a held speed `v` towards a trunk at (0, 0) (0.9 m): the first contact is at the speed `v`.

const TREE := "tree_c"
const WALL := "wall_c"

var _db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


# --- scene builders --------------------------------------------------------------------------------------------

## A crush tree: trunk 0.9 m (a canopy square [param canopy] when > 0), class [param crush], optional forest group.
func _tree(id: String, at: Vector2, crush: String = "tree_large", canopy: float = 0.0, group: String = "") -> Dictionary:
	var o := SimTestUtil.box(id, "high", at, 0.9, 0.9, 0.0, 9.0)
	o["look"] = "tree"
	o["breakable"] = {"kind": "tree", "crush": crush}
	if canopy > 0.0:
		o["breakable"]["canopy_m"] = canopy
	if group != "":
		o["breakable"]["group"] = group
	return o


## A 1.6 m thick wall span across the road, [param w] m wide.
func _wall(id: String, at: Vector2, crush: String, w: float = 10.0) -> Dictionary:
	var o := SimTestUtil.box(id, "high", at, w, 1.6, 0.0, 2.5)
	o["look"] = "wall"
	o["breakable"] = {"kind": "wall", "crush": crush}
	return o


## A match with [param obstacles]; `t_med` weighs [param weight] t. Tanks 0 and 1 stand far apart in the corner.
func _match(obstacles: Array, weight: float = 25.0, opts: Dictionary = {}) -> Match:
	var o := opts.duplicate()
	var prev_map: Callable = opts.get("map_mut", Callable())
	o["map_mut"] = func(m: Dictionary) -> void:
		for ob: Dictionary in obstacles:
			m["obstacles"].append(ob.duplicate(true))
		if prev_map.is_valid():
			prev_map.call(m)
	var prev_tank: Callable = opts.get("tank_mut", Callable())
	o["tank_mut"] = func(id: String, d: Dictionary) -> void:
		if id == "t_med":
			d["mobility"]["weight_t"] = weight
		if prev_tank.is_valid():
			prev_tank.call(id, d)
	_db = SimTestUtil.new_db(o)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med", opts.get("loadout", {}))
	setup.add_seat(1, "t_med")
	var m := Match.new(_db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(80, 80), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 60), 180.0)
	return m


## Tank 0 at [param from] heading [param heading_deg] holding [param speed] (m/s, negative = reversing) for [param ticks] (0 = until it has passed the obstacle); returns the events.
func _ram(m: Match, from: Vector2, speed: float, ticks: int = 0, heading_deg: float = 0.0, steer: float = 0.0) -> Array[SimEvent]:
	var t := m.state.tanks[0]
	if ticks <= 0:   # long enough to cover the way to the obstacle and ten metres past it (at most 900 ticks)
		ticks = mini(int((absf(from.y) + 10.0) / (absf(speed) * m.rules.dt)) + 5, 900)
	SimTestUtil.place(m, 0, from, heading_deg)
	t.speed = speed
	var throttle := speed / (t.def.max_fwd_mps if speed >= 0.0 else t.def.max_rev_mps)
	var events: Array[SimEvent] = []
	for i in ticks:
		events.append_array(m.step({0: TankCommand.make(throttle, steer, t.pos + SimMath.dir(t.heading) * 20.0)}))
	return events


## A flat `ap` shell of tank 1 from [param from] along the unit vector [param dir].
func _fire(m: Match, from: Vector2, dir: Vector2) -> void:
	var s := ShellState.make(1, from, 1.0, dir, m.defs[1].gun.shell_speed_mps)
	s.ammo = "ap"
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)


func _of(events: Array[SimEvent], type: StringName) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, type)


# --- yields: small trees and fences ----------------------------------------------------------------------------

func test_a_small_tree_yields_to_any_hull_even_a_slow_light_one_with_its_fixed_keep() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0), "tree_small")], 5.0)
	var events := _ram(m, Vector2(0, 20), 1.0)
	var broken := _of(events, &"scenery_broken")
	assert_eq(broken.size(), 1, "a 5 t hull at 1 m/s still breaks it")
	assert_eq(broken[0].data["cause"], "contact")
	assert_eq(broken[0].data["crush"], "tree_small")
	assert_almost_eq(float(broken[0].data["speed_keep"]), 0.92, 1e-9)
	assert_lt(m.state.tanks[0].pos.y, -5.0, "and drives on through the spot")
	assert_eq(_of(events, &"collision").size(), 0, "no bump")


func test_a_fence_with_the_fence_class_yields_with_its_keep() -> void:
	var f := SimTestUtil.box("fence_c", "low", Vector2(0, 0), 8.0, 0.4, 0.0, 1.2)
	f["look"] = "fence"
	f["breakable"] = {"kind": "fence", "crush": "fence"}
	var m := _match([f], 25.0)
	var events := _ram(m, Vector2(0, 20), 2.0)
	var broken := _of(events, &"scenery_broken")
	assert_eq(broken.size(), 1)
	assert_almost_eq(float(broken[0].data["speed_keep"]), 0.97, 1e-9)
	assert_lt(m.state.tanks[0].pos.y, -5.0)


# --- thresholds per class and per weight -------------------------------------------------------------------------

func test_a_light_tank_cannot_hurt_a_large_tree_whatever_its_speed() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 15.0)   # below tree_large's 20 t
	var events := _ram(m, Vector2(0, 20), 10.0)
	assert_eq(_of(events, &"scenery_broken").size(), 0)
	assert_eq(_of(events, &"scenery_damaged").size(), 0, "no damage at all")
	assert_eq(m.state.scenery_hp[TREE], 1.0)
	assert_true(Scenery.is_standing(m.state, TREE))
	assert_gt(m.state.tanks[0].pos.y, 2.5, "stopped in front of it, as by any obstacle")
	assert_eq(_of(events, &"collision").size(), 1, "one bump")
	assert_gt(float(_of(events, &"collision")[0].data["impact_mps"]), 9.0, "carrying the impact speed")


func test_a_medium_tank_breaks_a_large_tree_fast_and_only_chips_it_slow() -> void:
	var fast := _match([_tree(TREE, Vector2(0, 0))], 25.0)   # 25 t x 8 = 200 >= 180
	var events := _ram(fast, Vector2(0, 20), 8.0)
	var broken := _of(events, &"scenery_broken")
	assert_eq(broken.size(), 1)
	assert_eq(broken[0].data["cause"], "ram")
	assert_eq(broken[0].data["kind"], "tree")
	assert_almost_eq(float(broken[0].data["impact_mps"]), 8.0, 0.05)
	var keep := float(broken[0].data["speed_keep"])
	assert_almost_eq(keep, 0.35 + 0.50 * (200.0 - 180.0) / 180.0, 0.01, "keep_min + (keep_max - keep_min) x (M - break) / break")
	assert_lt(fast.state.tanks[0].pos.y, -5.0, "it drove on through where the tree stood")
	assert_gt(fast.state.tanks[0].speed, 0.0)
	var slow := _match([_tree(TREE, Vector2(0, 0))], 25.0)   # 25 x 6 = 150: chip (>= 60, < 180)
	events = _ram(slow, Vector2(0, 20), 6.0)
	assert_eq(_of(events, &"scenery_broken").size(), 0, "not broken")
	var dmg := _of(events, &"scenery_damaged")
	assert_eq(dmg.size(), 1)
	assert_eq(dmg[0].data["cause"], "ram")
	assert_almost_eq(float(dmg[0].data["hp_frac"]), 1.0 - 0.5 * (150.0 - 60.0) / (180.0 - 60.0), 0.01)
	assert_almost_eq(float(slow.state.scenery_hp[TREE]), 0.625, 0.01, "shared hit points: chip_max_frac x (M - chip) / (break - chip) = 0.5 x 90 / 120 of the tree's 1 hp")
	assert_gt(slow.state.tanks[0].pos.y, 2.5, "stopped in front")
	assert_false(slow.state.tanks[0].def.weight_t < 20.0)


func test_below_the_chip_momentum_and_the_minimum_impact_nothing_happens() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 25.0)
	var events := _ram(m, Vector2(0, 20), 2.3)   # 25 x 2.3 = 57.5 < 60
	assert_eq(_of(events, &"scenery_damaged").size() + _of(events, &"scenery_broken").size(), 0)
	assert_eq(m.state.scenery_hp[TREE], 1.0)
	var heavy := _match([_tree(TREE, Vector2(0, 0))], 90.0)   # 90 x 1.9 = 171: big, but under min_impact_mps 2.0
	events = _ram(heavy, Vector2(0, 20), 1.9)
	assert_eq(_of(events, &"scenery_damaged").size() + _of(events, &"scenery_broken").size(), 0, "too slow whatever the weight")
	assert_true(Scenery.is_standing(heavy.state, TREE))


func test_momentum_exactly_at_the_break_and_chip_thresholds() -> void:
	var at_break := _match([_tree(TREE, Vector2(0, 0))], 45.0)   # 45 x 4.0 = 180.0: breaks
	var events := _ram(at_break, Vector2(0, 20), 4.0)
	assert_eq(_of(events, &"scenery_broken").size(), 1, "M == break_momentum breaks")
	assert_almost_eq(float(_of(events, &"scenery_broken")[0].data["speed_keep"]), 0.35, 0.005, "at the threshold: keep_min")
	var below := _match([_tree(TREE, Vector2(0, 0))], 45.0)
	events = _ram(below, Vector2(0, 20), 3.9)   # 175.5: chip
	assert_eq(_of(events, &"scenery_broken").size(), 0)
	assert_eq(_of(events, &"scenery_damaged").size(), 1)
	var at_chip := _match([_tree(TREE, Vector2(0, 0))], 30.0)   # 30 x 2.0 = 60.0: exactly the chip momentum: a bump that scratches nothing
	events = _ram(at_chip, Vector2(0, 20), 2.0)
	assert_eq(_of(events, &"scenery_damaged").size(), 0, "M == chip_momentum: no damage yet")
	assert_eq(at_chip.state.scenery_hp[TREE], 1.0)
	var just_over := _match([_tree(TREE, Vector2(0, 0))], 30.0)   # 30 x 2.4 = 72: 0.5 x 12 / 120 = 5 % of the hit point
	events = _ram(just_over, Vector2(0, 20), 2.4)
	assert_eq(_of(events, &"scenery_damaged").size(), 1)
	assert_almost_eq(float(just_over.state.scenery_hp[TREE]), 0.95, 0.005, "a slow bump barely scratches")


func test_a_heavy_tank_breaks_a_large_tree_easily() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 57.0)   # a Tiger: 57 x 5 = 285
	var events := _ram(m, Vector2(0, 20), 5.0)
	assert_eq(_of(events, &"scenery_broken").size(), 1)
	var keep := float(_of(events, &"scenery_broken")[0].data["speed_keep"])
	assert_almost_eq(keep, 0.35 + 0.50 * (285.0 - 180.0) / 180.0, 0.01)


func test_brick_walls_need_momentum_a_medium_chips_a_heavy_breaks() -> void:
	var med := _match([_wall(WALL, Vector2(0, 0), "wall_brick")], 25.0)   # 25 x 10 = 250: chip only (< 380)
	var events := _ram(med, Vector2(0, 20), 10.0)
	assert_eq(_of(events, &"scenery_broken").size(), 0)
	assert_eq(_of(events, &"scenery_damaged").size(), 1)
	assert_almost_eq(float(med.state.scenery_hp[WALL]), 250.0 - 250.0 * 0.6 * (250.0 - 120.0) / (380.0 - 120.0), 0.01, "hp x chip_max_frac x (M - chip) / (break - chip)")
	var heavy := _match([_wall(WALL, Vector2(0, 0), "wall_brick")], 45.0)   # 45 x 9 = 405
	events = _ram(heavy, Vector2(0, 20), 9.0)
	assert_eq(_of(events, &"scenery_broken").size(), 1)
	assert_eq(_of(events, &"scenery_broken")[0].data["kind"], "wall")
	assert_lt(heavy.state.tanks[0].pos.y, -4.0, "through the gap")


func test_a_reinforced_wall_is_solid_to_a_medium_and_breaks_only_to_a_heavy() -> void:
	var med := _match([_wall(WALL, Vector2(0, 0), "wall_reinforced")], 25.0)   # under the 38 t minimum
	var events := _ram(med, Vector2(0, 20), 10.0)
	assert_eq(_of(events, &"scenery_damaged").size() + _of(events, &"scenery_broken").size(), 0, "no damage at all")
	assert_eq(med.state.scenery_hp[WALL], 250.0)
	var heavy := _match([_wall(WALL, Vector2(0, 0), "wall_reinforced")], 45.0)   # 45 x 10 = 450 >= 400
	events = _ram(heavy, Vector2(0, 20), 10.0)
	assert_eq(_of(events, &"scenery_broken").size(), 1)
	var slow := _match([_wall(WALL, Vector2(0, 0), "wall_reinforced")], 45.0)   # 45 x 6 = 270: chip (>= 180)
	events = _ram(slow, Vector2(0, 20), 6.0)
	assert_eq(_of(events, &"scenery_damaged").size(), 1)
	assert_false(Scenery.is_standing(heavy.state, WALL))
	assert_true(Scenery.is_standing(slow.state, WALL))


func test_a_wall_or_tree_without_a_crush_class_keeps_its_round_2_behaviour() -> void:
	var w := _wall(WALL, Vector2(0, 0), "wall_low")
	w["breakable"].erase("crush")
	var m := _match([w], 90.0)
	var events := _ram(m, Vector2(0, 20), 10.0)
	assert_eq(_of(events, &"scenery_damaged").size() + _of(events, &"scenery_broken").size(), 0, "a wall without a class: shells only")
	assert_gt(m.state.tanks[0].pos.y, 2.0, "solid")
	var t := _tree("tree_old", Vector2(0, 0))
	t["breakable"].erase("crush")
	var m2 := _match([t], 5.0)
	events = _ram(m2, Vector2(0, 20), 3.0)
	var broken := _of(events, &"scenery_broken")
	assert_eq(broken.size(), 1, "a tree without a class yields to any hull")
	assert_eq(broken[0].data["cause"], "contact")
	assert_eq(broken[0].data["speed_keep"], 1.0, "and costs no speed")
	assert_eq(m2.state.map.version, 1, "the legacy tree leaves the list as in round 2")


# --- accumulation, grinding, houses ---------------------------------------------------------------------------------

func test_repeated_fresh_impacts_accumulate_on_the_shared_hit_points_until_it_breaks() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0), "wall_low")], 25.0)   # 25 x 8 = 200 (break 220, chip 80): 250 x 0.6 x 120 / 140 = 128.6 hp per fresh ram: two good rams break it
	var e1 := _ram(m, Vector2(0, 20), 8.0)
	assert_eq(_of(e1, &"scenery_damaged").size(), 1)
	assert_almost_eq(float(m.state.scenery_hp[WALL]), 250.0 - 250.0 * 0.6 * 120.0 / 140.0, 0.01)
	assert_almost_eq(float(_of(e1, &"scenery_damaged")[0].data["hp_frac"]), 1.0 - 0.6 * 120.0 / 140.0, 0.005, "a near-break ram takes about half")
	var e2 := _ram(m, Vector2(0, 20), 8.0)   # a second run-up: a fresh contact
	assert_eq(_of(e2, &"scenery_broken").size(), 1, "the second ram finishes it")
	assert_eq(_of(e2, &"scenery_broken")[0].data["cause"], "ram")
	assert_false(Scenery.is_standing(m.state, WALL))


func test_a_shell_and_a_ram_share_the_hit_points() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0), "wall_low")], 25.0)
	_ram(m, Vector2(0, 20), 8.0)   # leaves 121.4 hp
	var hp := float(m.state.scenery_hp[WALL])
	_fire(m, Vector2(0, -30), Vector2(0, 1))   # from the north side: the tank waits south of the wall
	var first: Array[SimEvent] = []
	for i in 6:
		first.append_array(m.step({}))
	assert_eq(_of(first, &"scenery_damaged").size(), 1, "the 100 damage shell takes the hit points the ram left down to %s" % (hp - 100.0))
	assert_almost_eq(float(m.state.scenery_hp[WALL]), hp - 100.0, 0.01)
	_fire(m, Vector2(0, -30), Vector2(0, 1))
	var events: Array[SimEvent] = []
	for i in 6:
		events.append_array(m.step({}))
	assert_eq(_of(events, &"scenery_broken").size(), 1, "and the next one breaks it")
	assert_eq(_of(events, &"scenery_broken")[0].data["cause"], "shell")


func test_resting_and_grinding_contact_never_damages() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0), "wall_low")], 25.0)
	var events := _ram(m, Vector2(0, 20), 6.0)   # the chip (75 hp of 250: 0.6 x 70 / 140), then full pressure against the wall for seconds
	assert_eq(_of(events, &"scenery_damaged").size(), 1, "one damage event for the whole ram")
	var hp := float(m.state.scenery_hp[WALL])
	assert_almost_eq(hp, 250.0 - 250.0 * 0.6 * (150.0 - 80.0) / (220.0 - 80.0), 0.01)
	var t := m.state.tanks[0]
	assert_gt(t.pos.y, 2.5, "still pressing against it")
	for i in 150:   # more full throttle: pressing, grinding: no fresh contact
		events = m.step({0: TankCommand.make(1.0, 0.0, t.pos + Vector2(0, -20))})
		assert_eq(_of(events, &"scenery_damaged").size() + _of(events, &"scenery_broken").size(), 0)
	assert_eq(float(m.state.scenery_hp[WALL]), hp, "no more damage while it keeps pushing")
	assert_true(Scenery.is_standing(m.state, WALL))


func test_a_slow_bump_barely_scratches_and_a_near_break_ram_takes_about_half() -> void:
	var sherman := _match([_tree(TREE, Vector2(0, 0))], 30.3)   # the playtester's case: a Sherman at 3.3 m/s = 100 (chip 60, break 180): 0.5 x 40 / 120 = 17 % of the tree
	_ram(sherman, Vector2(0, 20), 3.3)
	assert_almost_eq(float(sherman.state.scenery_hp[TREE]), 1.0 - 0.5 * (30.3 * 3.3 - 60.0) / 120.0, 0.005)
	assert_gt(float(sherman.state.scenery_hp[TREE]), 0.8, "not the 65 % of the old linear rule")
	var near := _match([_tree(TREE, Vector2(0, 0))], 25.0)   # 25 x 7.19 = 179.75: just under the break momentum
	_ram(near, Vector2(0, 20), 7.19)
	assert_almost_eq(float(near.state.scenery_hp[TREE]), 0.5, 0.01, "a near-break ram takes chip_max_frac (half)")
	assert_true(Scenery.is_standing(near.state, TREE))


func test_ramming_never_costs_the_tank_hit_points_and_a_house_is_solid_to_rams() -> void:
	var house := SimTestUtil.box("house_c", "high", Vector2(0, 0), 12.0, 10.0, 0.0, 6.0)
	house["look"] = "house"
	house["breakable"] = {"kind": "house", "remnant": [{"center": [-4, -3], "size": [4, 4], "heading_deg": 0, "height_m": 3}]}
	var m := _match([house, _tree(TREE, Vector2(30, 0))], 90.0)
	var hp0 := m.state.tanks[0].hp
	var events := _ram(m, Vector2(0, 30), 10.0)
	assert_eq(_of(events, &"scenery_broken").size() + _of(events, &"scenery_damaged").size(), 0, "a 90 t hull at 10 m/s does nothing to a house")
	assert_gt(m.state.tanks[0].pos.y, 4.0, "stopped by it")
	assert_eq(m.state.scenery_hp["house_c"], 600.0)
	var tr := _ram(m, Vector2(30, 30), 10.0)
	assert_eq(_of(tr, &"scenery_broken").size(), 1)
	assert_eq(m.state.tanks[0].hp, hp0, "no hit points lost to scenery")


func test_reversing_into_a_tree_counts_and_driving_away_does_not() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 25.0)   # reverse top speed 4: 25 x 4 = 100 chips (>= 60)
	var events := _ram(m, Vector2(0, -20), -4.0, 0, 0.0)   # facing north, backing south into it
	assert_eq(_of(events, &"scenery_damaged").size(), 1, "a reversing hull rams too")
	assert_eq(_of(events, &"scenery_broken").size(), 0)
	var away := _match([_tree(TREE, Vector2(0, 0))], 25.0)
	events = _ram(away, Vector2(0, 5), -4.0, 120, 0.0)   # facing north from z = 5... backing south, away from it
	assert_eq(_of(events, &"scenery_damaged").size() + _of(events, &"scenery_broken").size(), 0, "moving away: nothing")
	var heavy := _match([_tree(TREE, Vector2(0, 0))], 90.0)
	events = _ram(heavy, Vector2(0, -20), -4.0, 0, 0.0)   # 90 x 4 = 360
	var broken := _of(events, &"scenery_broken")
	assert_eq(broken.size(), 1)
	assert_almost_eq(absf(float(broken[0].data["dir_deg"])), 180.0, 1.0, "falling the way the hull moved (south)")


# --- after the break: no ghost -----------------------------------------------------------------------------------

func test_a_broken_tree_leaves_no_collider_no_shell_stopper_and_no_sight_blocker() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0), "tree_large", 5.0)], 25.0)
	var map := m.state.map
	assert_true(Vision.segment_blocked(Vector2(0, 20), Vector2(0, -20), Vision.high_polys(m.state), []), "a standing tree blocks sight by its canopy")
	_ram(m, Vector2(0, 20), 8.0)
	assert_false(Scenery.is_standing(m.state, TREE))
	assert_true(map.obstacles[0].broken, "a crush tree stays in the list, flagged")
	assert_eq(map.version, 0, "and no map version bump")
	assert_eq(map.tree_break_log.size(), 1)
	assert_true(map.obstacles_near(Vector2(-3, -3), Vector2(3, 3)).is_empty(), "collision index")
	assert_true(map.sight_blockers_near(Vector2(-6, -6), Vector2(6, 6)).is_empty(), "sight index")
	assert_false(Vision.segment_blocked(Vector2(0, 20), Vector2(0, -20), Vision.high_polys(m.state), []), "no sight blocker left")
	assert_null(map.obstacle_by_id(TREE))
	# a tank drives through the spot again and a shell flies through it
	var events := _ram(m, Vector2(0, 20), 8.0)
	assert_eq(_of(events, &"collision").size(), 0)
	assert_lt(m.state.tanks[0].pos.y, -8.0, "no ghost collider")
	_fire(m, Vector2(-30, 0), Vector2(1, 0))
	var shell_events: Array[SimEvent] = []
	for i in 12:
		shell_events.append_array(m.step({}))
	assert_eq(_of(shell_events, &"shell_expired").filter(func(e: SimEvent) -> bool: return e.data.get("reason", "") == "obstacle").size(), 0)


func test_the_canopy_stops_shells_and_sight_but_not_hulls() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0), "tree_large", 6.0)], 15.0)
	_fire(m, Vector2(2.5, 30), Vector2(0, -1))   # 2.5 m off the trunk: inside the 6 m canopy square
	var events: Array[SimEvent] = []
	for i in 8:
		events.append_array(m.step({}))
	var expired := _of(events, &"shell_expired")
	assert_eq(expired.size(), 1)
	assert_eq(expired[0].data["obstacle"], TREE, "the shell stopped on the canopy")
	assert_false(Scenery.is_standing(m.state, TREE), "one shell breaks it (1 hp)")
	var m2 := _match([_tree(TREE, Vector2(0, 0), "tree_large", 6.0)], 15.0)
	var hull := _ram(m2, Vector2(2.5, 20), 6.0)   # 2.5 m beside the trunk: the 3 m wide hull (x 1..4) clears the 0.9 m trunk (x -0.45..0.45)
	assert_eq(_of(hull, &"collision").size(), 0, "hulls only meet the trunk")
	assert_lt(m2.state.tanks[0].pos.y, -10.0)


func test_destruction_while_turning_through_a_row_of_trees() -> void:
	# a dry run on an empty map records the arc of a 57 t hull steering gently at 8 m/s; large trees are then planted on it
	var dry := _match([], 57.0)
	var path: Array[Vector2] = []
	SimTestUtil.place(dry, 0, Vector2(-4, 40), 0.0)
	dry.state.tanks[0].speed = 8.0
	for i in 140:
		dry.step({0: TankCommand.make(0.8, 0.25, dry.state.tanks[0].pos + Vector2(0, -20))})
		path.append(dry.state.tanks[0].pos)
	var trees: Array = []
	for k in 4:
		trees.append(_tree("tree_row_%d" % k, path[45 + 22 * k], "tree_large"))
	var m := _match(trees, 57.0)
	SimTestUtil.place(m, 0, Vector2(-4, 40), 0.0)
	m.state.tanks[0].speed = 8.0
	var events: Array[SimEvent] = []
	for i in 140:
		events.append_array(m.step({0: TankCommand.make(0.8, 0.25, m.state.tanks[0].pos + Vector2(0, -20))}))
	var broken := _of(events, &"scenery_broken")
	assert_gte(broken.size(), 3, "the hull flattens the trees along its arc (%d of 4)" % broken.size())
	for e in broken:
		assert_eq(e.data["cause"], "ram")
		assert_gt(float(e.data["impact_mps"]), 3.0, "with an approach speed off the turning hull's heading")
	assert_ne(m.state.tanks[0].heading, 0.0, "and the hull kept turning")


func test_a_tank_that_breaks_a_tree_next_to_a_second_hull_does_not_double_count() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 25.0)
	SimTestUtil.place(m, 0, Vector2(-1.2, 3.0), 0.0)
	SimTestUtil.place(m, 1, Vector2(1.2, 3.0), 0.0)
	m.state.tanks[0].speed = 8.0
	m.state.tanks[1].speed = 8.0
	var events: Array[SimEvent] = []
	for i in 40:
		events.append_array(m.step({0: TankCommand.make(0.8, 0.0, Vector2(0, -20)), 1: TankCommand.make(0.8, 0.0, Vector2(0, -20))}))
	assert_eq(_of(events, &"scenery_broken").size(), 1, "one tree, one event, whoever hit it")


# --- hull and dozer blade -----------------------------------------------------------------------------------------

func test_a_hull_step_changes_the_weight_and_so_what_a_tank_can_crush() -> void:
	var tank_mut := func(id: String, d: Dictionary) -> void:
		if id == "t_med":
			d["hulls"] = [
				{"id": "h1", "name": "Early hull", "tag": "real"},
				{"id": "h2", "name": "Heavy hull", "tag": "real", "xp": 10, "fee": 10, "mobility": {"weight_t": 45.0}},
			]
	var light := _match([_tree(TREE, Vector2(0, 0))], 15.0, {"tank_mut": tank_mut})
	assert_eq(light.state.tanks[0].def.weight_t, 15.0)
	_ram(light, Vector2(0, 20), 8.0)
	assert_true(Scenery.is_standing(light.state, TREE), "the family hull (15 t) cannot")
	var heavy := _match([_tree(TREE, Vector2(0, 0))], 15.0, {"tank_mut": tank_mut, "loadout": {"hull": "h2"}})
	assert_eq(heavy.state.tanks[0].def.weight_t, 45.0)
	_ram(heavy, Vector2(0, 20), 8.0)
	assert_false(Scenery.is_standing(heavy.state, TREE), "the heavier hull step (45 t) breaks it at the same speed")


func test_the_dozer_blade_stats_raise_the_momentum_and_give_back_slowdown() -> void:
	var plain := _match([_tree(TREE, Vector2(0, 0))], 25.0)
	_ram(plain, Vector2(0, 20), 6.0)   # 150: only a chip
	assert_true(Scenery.is_standing(plain.state, TREE))
	var blade := _match([_tree(TREE, Vector2(0, 0))], 25.0)
	blade.state.tanks[0].def.crush = 0.5   # (what StatMods fills from the dozer_blade item)
	blade.state.tanks[0].def.crush_keep = 0.5
	var events := _ram(blade, Vector2(0, 20), 6.0)   # 25 x 6 x 1.5 = 225: breaks
	var broken := _of(events, &"scenery_broken")
	assert_eq(broken.size(), 1, "crush +50 % turns the chip into a break")
	var keep_plain := 0.35 + 0.50 * (225.0 - 180.0) / 180.0
	assert_almost_eq(float(broken[0].data["speed_keep"]), 1.0 - (1.0 - keep_plain) * 0.5, 0.01, "crush_keep halves the loss")
	assert_gt(float(broken[0].data["speed_keep"]), keep_plain)


# --- wave vehicles ----------------------------------------------------------------------------------------------

func test_a_wave_vehicle_breaks_any_tree_and_fence_on_contact_but_never_a_wall() -> void:
	var f := SimTestUtil.box("fence_c", "low", Vector2(0, 30), 8.0, 0.4, 0.0, 1.2)
	f["look"] = "fence"
	f["breakable"] = {"kind": "fence", "crush": "fence"}
	var m := _match([_tree(TREE, Vector2(0, 0)), _tree("tree_s", Vector2(10, 0), "tree_small"), f, _wall(WALL, Vector2(-20, 0), "wall_low")], 25.0)
	assert_true(m.state.map.obstacle_by_id(TREE).unit_break)
	assert_true(m.state.map.obstacle_by_id("tree_s").unit_break)
	assert_true(m.state.map.obstacle_by_id("fence_c").unit_break)
	assert_false(m.state.map.obstacle_by_id(WALL).unit_break)
	var poly := Obb.make(Vector2(0, 0), 0.0, 4.0, 2.0).to_poly()
	assert_true(Collision.unit_hull_clear(m.state, poly), "a vehicle is let into a large tree")
	assert_true(Collision.unit_hull_clear(m.state, Obb.make(Vector2(0, 30), 0.0, 4.0, 2.0).to_poly()), "and into a fence")
	assert_false(Collision.unit_hull_clear(m.state, Obb.make(Vector2(-20, 0), 0.0, 4.0, 2.0).to_poly()), "never a wall")


# --- the spatial index --------------------------------------------------------------------------------------------

func test_the_index_returns_each_obstacle_once_in_map_order_and_follows_breaks() -> void:
	var obs: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 300:
		obs.append(_tree("t_%03d" % i, Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90)), "tree_large", rng.randf_range(2.0, 8.0)))
	var m := _match(obs, 25.0)
	var map := m.state.map
	var lo := Vector2(-20, -20)
	var hi := Vector2(35, 25)
	var got := map.sight_blockers_near(lo, hi)
	var expect: Array[ObstacleDef] = []
	for ob in map.obstacles:
		var p := ob.sight()
		if not (p.max_pt.x < lo.x or p.min_pt.x > hi.x or p.max_pt.y < lo.y or p.min_pt.y > hi.y):
			expect.append(ob)
	assert_eq(got, expect, "the same obstacles in the same order as a scan of the list")
	var near := map.obstacles_near(lo, hi)
	var expect2: Array[ObstacleDef] = []
	for ob in map.obstacles:
		var p := ob.poly
		if not (p.max_pt.x < lo.x or p.min_pt.x > hi.x or p.max_pt.y < lo.y or p.min_pt.y > hi.y):
			expect2.append(ob)
	assert_eq(near, expect2)
	assert_lt(near.size(), 60, "a window of the map, not all 300")
	for i in range(0, got.size(), 2):
		map.break_tree(got[i])
	assert_eq(map.version, 0)
	var after := map.sight_blockers_near(lo, hi)
	assert_eq(after.size(), got.size() / 2)
	for ob in after:
		assert_false(ob.broken)


func test_a_house_break_keeps_the_remnants_in_the_index_at_the_houses_place() -> void:
	var house := SimTestUtil.box("house_c", "high", Vector2(0, 0), 12.0, 10.0, 0.0, 6.0)
	house["look"] = "house"
	house["breakable"] = {"kind": "house", "remnant": [{"center": [-4, -3], "size": [4, 4], "heading_deg": 0, "height_m": 3},
			{"center": [4, 3], "size": [4, 4], "heading_deg": 0, "height_m": 3}]}
	var m := _match([_tree("a_tree", Vector2(-15, 0)), house, _tree("z_tree", Vector2(15, 0))], 25.0)
	var map := m.state.map
	assert_eq(map.obstacles_near(Vector2(-20, -8), Vector2(20, 8)).size(), 3)
	map.break_obstacle(map.obstacle_by_id("house_c"))
	var after := map.obstacles_near(Vector2(-20, -8), Vector2(20, 8))
	var ids: Array[String] = []
	for ob in after:
		ids.append(ob.id)
	assert_eq(ids, ["a_tree", "house_c_remnant_0", "house_c_remnant_1", "z_tree"], "the remnants stand where the house was in map order")
	assert_eq(map.version, 1)


func test_a_tree_break_costs_no_cache_rebuild() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0)), _tree("tree_b", Vector2(10, 10), "tree_small")], 25.0)
	var map := m.state.map
	map.high_polys()
	map.obstacle_bounds()
	var tree := map.obstacle_by_id(TREE)
	var high_n := map.high_obstacles().size()
	var builds := map.cache_builds
	map.break_tree(tree)
	assert_eq(map.version, 0, "the map version is the houses' and walls'")
	assert_eq(map.break_log.size(), 0)
	assert_eq(map.tree_break_log.size(), 1)
	assert_eq(map.high_obstacles().size(), high_n - 1, "the legacy list caches skip a broken tree when asked")
	assert_eq(map.cache_builds, builds, "and follow it in place: nothing was built again")
	assert_eq(map.high_polys().size(), high_n - 1)
	assert_eq(map.obstacles.size(), 2, "the list and its indices do not move")


# --- bots --------------------------------------------------------------------------------------------------------

func _nav_for(m: Match, weight: float) -> BotNav:
	var p := BotProfile.from_dict(_db.ai("difficulty"), "normal", m.rules.tick_hz, m.rules.range_scale, _db.rules("ranges").get("ai_scaled", {}) if _db.has_rules("ranges") else {})
	var def := m.state.tanks[0].def
	def.weight_t = weight
	return BotNav.new(m.state.map, p, def, m.state.scenery_rules.bot_cruise_frac, m.state.scenery_rules.bot_forest_open_frac)


func test_bots_steer_round_a_tree_their_own_tank_cannot_break_and_through_one_it_can() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0)), _tree("tree_s", Vector2(30, 0), "tree_small"), _wall(WALL, Vector2(-30, 0), "wall_low")], 25.0)
	var light := _nav_for(m, 15.0)
	assert_false(light.point_free(Vector2(0, 0)), "a large tree is solid for a 15 t bot")
	assert_ne(light.detour(Vector2(0, 20), Vector2(0, -20)), Vector2(0, -20), "so it steers round it")
	assert_true(light.point_free(Vector2(30, 0)), "a small tree yields to anyone")
	assert_false(light.point_free(Vector2(-30, 0)), "and a wall is solid for it")
	var medium := _nav_for(m, 25.0)   # 25 x (10 x 0.6) = 150 < 180
	assert_false(medium.point_free(Vector2(0, 0)), "150 at cruise does not break a large tree: solid for a medium tank")
	var heavy := _nav_for(m, 57.0)   # 57 x 6 = 342
	assert_true(heavy.point_free(Vector2(0, 0)), "a Tiger plans through it")
	assert_eq(heavy.detour(Vector2(0, 20), Vector2(0, -20)), Vector2(0, -20))
	assert_true(heavy.point_free(Vector2(-30, 0)), "342 breaks a low wall (220) too")


func test_a_light_bot_goes_round_a_lone_tree_and_the_nav_follows_its_breaks() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 15.0)
	var nav := _nav_for(m, 15.0)
	assert_false(nav.point_free(Vector2(0, 0)))
	m.state.map.break_tree(m.state.map.obstacle_by_id(TREE))
	assert_false(nav.refresh(), "a tree break is no map version change")
	assert_true(nav.point_free(Vector2(0, 0)), "but the nav dropped its entry")
	assert_eq(nav.first_block(Vector2(0, 20), Vector2(0, -20)), -1)


func _forest(n_trees: int, weight: float) -> Match:
	var trees: Array = []
	for i in n_trees:
		trees.append(_tree("f_%d" % i, Vector2(-6.0 + 3.0 * float(i % 4), 3.0 * float(i / 4)), "tree_large", 4.0, "wood"))
	return _match(trees, weight, {"map_mut": func(d: Dictionary) -> void:
		d["tree_groups"] = [{"id": "wood", "points": [[-9, -4], [9, -4], [9, 7], [-9, 7]]}]})


func test_a_forest_outline_is_a_steering_obstacle_for_every_bot_while_a_quarter_of_its_trees_stand() -> void:
	var m := _forest(8, 15.0)   # two rows of four
	var light := _nav_for(m, 15.0)
	assert_false(light.point_free(Vector2(0, 1.0)), "the outline blocks where there is no trunk")
	assert_eq(light._src.size(), 1, "one convex piece, not eight trees' entries")
	var heavy := _nav_for(m, 57.0)   # crushes any of these trees at cruise (57 x 6 = 342 >= 180)...
	assert_false(heavy.point_free(Vector2(0, 1.0)), "...and still never plans through the forest")
	assert_ne(heavy.detour(Vector2(0, 30), Vector2(0, -30)), Vector2(0, -30), "it routes round it")
	assert_gte(heavy.first_block(Vector2(0, 30), Vector2(0, -30)), 0)
	var map := m.state.map
	for i in 6:   # 2 of 8 stand = exactly 25 %: still a forest
		map.break_tree(map.obstacle_by_id("f_%d" % i))
	light.refresh()
	heavy.refresh()
	assert_false(light.point_free(Vector2(0, 1.0)))
	assert_false(heavy.point_free(Vector2(0, 1.0)))
	map.break_tree(map.obstacle_by_id("f_6"))   # 1 of 8: below 25 %: a clearing
	light.refresh()
	heavy.refresh()
	assert_true(light.point_free(Vector2(0, 1.0)), "under a quarter standing the outline goes (for every bot)")
	assert_true(heavy.point_free(Vector2(0, 1.0)))
	assert_eq(light._src.size(), 0)


func test_crush_ability_still_decides_a_lone_tree_but_a_group_tree_without_an_outline_is_lone() -> void:
	var m := _match([_tree("lone", Vector2(0, 0)), _tree("grouped", Vector2(20, 0), "tree_large", 0.0, "no_outline")], 15.0)
	var light := _nav_for(m, 15.0)
	var heavy := _nav_for(m, 57.0)
	assert_false(light.point_free(Vector2(0, 0)), "a large lone tree stops a light bot")
	assert_ne(light.detour(Vector2(0, 20), Vector2(0, -20)), Vector2(0, -20), "which steers round it")
	assert_true(heavy.point_free(Vector2(0, 0)), "a heavy one plans through it")
	assert_false(light.point_free(Vector2(20, 0)), "a tree whose group has no outline is a lone tree")
	assert_true(heavy.point_free(Vector2(20, 0)))


func test_a_bot_inside_a_forest_makes_for_its_nearest_edge_and_its_probes_are_not_blocked_by_it() -> void:
	var m := _forest(8, 57.0)
	var nav := _nav_for(m, 57.0)
	var inside := Vector2(1.0, 1.0)
	assert_eq(nav.forest_at(inside), "wood")
	assert_eq(nav.forest_at(Vector2(0, 30)), "")
	var exit := nav.detour(inside, Vector2(0, 40))
	assert_false(exit.is_equal_approx(Vector2(0, 40)), "not straight on: the nearest edge")
	assert_true(exit.y > 7.0 or exit.y < -4.0 or absf(exit.x) > 9.0, "the exit point lies outside the outline: %s" % exit)
	assert_eq(nav.first_block(inside, exit), -1, "the way out is not blocked by its own forest")
	assert_eq(nav.probe(inside, Vector2(0, -1), 6.0), 1.0, "nor the probes")
	assert_eq(nav.probe3(inside, Vector2(0, -1), Vector2(0, -1), Vector2(0, -1), 6.0)[0], 1.0)
	assert_lt(nav.probe(Vector2(0, 14), Vector2(0, -1), 12.0), 1.0, "from outside the same ray hits the forest")


func test_a_heavy_bot_pushed_into_a_forest_drives_out_of_it() -> void:
	var trees: Array = []
	for ix in 24:   # a 2.5 m lattice: the 3 m hull cannot slip between the trunks, not even on the diagonal
		for iz in 24:
			var at := Vector2(-28.75 + 2.5 * float(ix), -28.75 + 2.5 * float(iz))
			if at.distance_to(Vector2(0, -15)) > 5.5:   # (a clearing round the start: a hull is never spawned inside trunks)
				trees.append(_tree("w_%d_%d" % [ix, iz], at, "tree_large", 3.5, "wood"))
	var m := _match(trees, 57.0, {"map_mut": func(d: Dictionary) -> void:
		d["tree_groups"] = [{"id": "wood", "points": [[-30, -30], [30, -30], [30, 30], [-30, 30]]}]})
	var nav := _nav_for(m, 57.0)
	var p := BotProfile.from_dict(_db.ai("difficulty"), "normal", m.rules.tick_hz, m.rules.range_scale, {})
	var me := m.state.tanks[0]
	var driver := BotDriver.new(p, nav, me.def, RandomNumberGenerator.new())
	SimTestUtil.place(m, 0, Vector2(0, -15), 0.0)
	var goal := Vector2(0, -80)
	for tick in 1500:
		if tick % 15 == 0:
			nav.refresh()
			driver.set_goal(me, goal)
		var out := driver.watch(me, tick, driver.go(me, false, me.heading))
		m.step({0: TankCommand.make(out.x, out.y, me.pos + SimMath.dir(me.heading) * 20.0)})
	assert_lt(me.pos.y, -32.0, "out of the forest on its north side (%s)" % me.pos)
	assert_gt(m.state.map.tree_break_log.size(), 2, "it crushed its way out")


# --- determinism ----------------------------------------------------------------------------------------------------

func _scenario() -> Array:
	var obs: Array = []
	for i in 12:
		obs.append(_tree("t_%d" % i, Vector2(-8.0 + 1.5 * float(i), -3.0 * float(i % 4)), "tree_large" if i % 2 == 0 else "tree_small", 3.0))
	obs.append(_wall(WALL, Vector2(0, -40), "wall_low", 14.0))
	var m := _match(obs, 45.0)
	SimTestUtil.place(m, 0, Vector2(0, 30), 0.0)
	var events: Array[String] = []
	for i in 300:
		var t := m.state.tanks[0]
		var cmd := TankCommand.make(1.0 if i < 200 else 0.0, 0.3 * sin(float(i) * 0.05), t.pos + Vector2(0, -20), i % 70 == 5)
		for e in m.step({0: cmd}):
			events.append(JSON.stringify(e.to_dict()))
	return [m.state_hash(), events, m]


func test_two_runs_give_the_same_hash_and_events_and_the_scenario_breaks_things() -> void:
	var a := _scenario()
	var b := _scenario()
	assert_eq(a[0], b[0], "state hash")
	assert_eq(a[1], b[1], "event log")
	var broken := (a[1] as Array).filter(func(s: String) -> bool: return s.contains("scenery_broken")).size()
	assert_gt(broken, 2, "the scenario breaks trees")
	assert_ne(a[0], 0)


func test_a_second_match_from_the_same_data_starts_intact() -> void:
	var a := _scenario()
	var m2 := _match([_tree(TREE, Vector2(0, 0))], 25.0)
	assert_true(Scenery.is_standing(m2.state, TREE))
	assert_eq(m2.state.map.tree_break_log.size(), 0)
	assert_eq(m2.state.scenery_touched.size(), 0)
	assert_eq(a[2].state.map.obstacles.size(), 13)


func test_the_hash_only_covers_what_changed_and_an_untouched_forest_does_not_move_it() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 25.0)
	var plain := _match([], 25.0)
	assert_eq(m.state_hash(), plain.state_hash(), "an intact map hashes like one without scenery")
	m.state.scenery_touched[TREE] = true
	assert_ne(m.state_hash(), plain.state_hash())


func test_a_wave_vehicle_breaks_a_large_crush_tree_on_its_lane_and_the_event_names_it() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var setup := MatchSetup.new()
	setup.map_id = "lanes_01"
	setup.start = "hq"
	setup.match_rules = true
	setup.add_seat(0, "pz4h")
	setup.add_seat(1, "m4_75")
	var m := Match.new(db, setup, 1)
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	var def: UnitDef = m.state.unit_defs["sdkfz251_1"]
	var path: LanePath = m.state.lane_paths[0][0]
	var s := -45.0 + 245.0
	var unit := UnitState.make_vehicle(m.state.next_unit_id, 0, def, path.pos_offset(s, 0.0), deg_to_rad(90.0), 0, 0, 0, 0)
	unit.released = true
	unit.path_s = s
	unit.reload_left_s = 1.0e9
	m.state.next_unit_id += 1
	m.state.units.append(unit)
	var rules := SceneryRules.from_dict(SimTestUtil.base_scenery())
	m.state.scenery_rules = rules
	var tree := ObstacleDef.new()
	tree.id = "tree_lane"
	tree.high = true
	tree.height_m = 10.0
	tree.look = "tree"
	tree.breakable_kind = &"tree"
	tree.crush_class = &"tree_large"
	tree.crush_rule = rules.crush_class_of(&"tree_large")   # momentum class: a tank is solid to it below 180, a vehicle is not asked
	tree.unit_break = true
	tree.poly = Obb.make(unit.pos + Vector2(8, 0), 0.0, 0.9, 0.9).to_poly()
	m.state.map.obstacles.append(tree)
	m.state.scenery_hp["tree_lane"] = 1.0
	var events := m.step({})
	for i in 199:
		events.append_array(m.step({}))
	var broken := _of(events, &"scenery_broken")
	assert_eq(broken.size(), 1)
	assert_eq(broken[0].data["crush"], "tree_large")
	assert_eq(broken[0].data["cause"], "contact")
	assert_eq(int(broken[0].data["by_unit"]), unit.id)
	assert_true(tree.broken, "flagged, kept in the list")
	assert_gt(unit.pos.x, tree.poly.centroid.x + 3.0)


func test_a_second_map_holding_the_same_obstacles_does_not_disturb_the_first_ones_index() -> void:
	var obs: Array = []
	for i in 20:
		obs.append(_tree("t_%02d" % i, Vector2(-30.0 + 3.0 * float(i), 0.0), "tree_large", 3.0))
	var m := _match(obs, 25.0)
	var map := m.state.map
	var before := map.obstacles_near(Vector2(-40, -5), Vector2(40, 5))
	var cut := MapDef.new()   # (the HUD's preview map: a few of the same obstacles, in another order)
	cut.bounds_min = map.bounds_min
	cut.bounds_max = map.bounds_max
	for i in [7, 3, 11]:
		cut.obstacles.append(map.obstacles[i])
	assert_eq(cut.obstacles_near(Vector2(-40, -5), Vector2(40, 5)).size(), 3)
	assert_eq(cut.obstacles_near(Vector2(-40, -5), Vector2(40, 5))[0].id, "t_07", "the order of the cut list")
	assert_eq(map.obstacles_near(Vector2(-40, -5), Vector2(40, 5)), before, "the first map answers as before")
	map.break_tree(map.obstacles[5])
	assert_eq(map.obstacles_near(Vector2(-40, -5), Vector2(40, 5)).size(), 19)


func test_a_hull_grazing_a_trunk_is_pushed_aside_without_losing_speed_but_a_head_on_bump_still_stops() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 15.0)   # too light to break it: solid either way
	var events := _ram(m, Vector2(1.9, 20), 8.0)   # the hull's flank (x 0.4 .. 3.4) overlaps the trunk (x -0.45 .. 0.45) by 5 cm
	assert_true(Scenery.is_standing(m.state, TREE))
	assert_lt(m.state.tanks[0].pos.y, -10.0, "it slid past")
	assert_gt(m.state.tanks[0].speed, 7.5, "keeping its speed")
	for e in _of(events, &"collision"):
		assert_lt(float(e.data["impact_mps"]), 1.0, "a graze is no bump")
	var head_on := _match([_tree(TREE, Vector2(0, 0))], 15.0)
	_ram(head_on, Vector2(0, 20), 8.0)
	assert_gt(head_on.state.tanks[0].pos.y, 2.5, "head on it is stopped as before")


# --- several hulls on one obstacle in one tick: order-free ----------------------------------------------------------------

## A match with the 10 m wall `WALL` of [param crush] across the road and two tanks side by side 6 m apart (x -3 and +3, 20 m south of it, heading north, holding [param speed]):
## seat 0 is [param first], seat 1 [param second]: "light" = `t_med` at 15 t, "medium" = `t_med` at 25 t, "heavy" = `t_heavy` at 45 t, "tiger" = `t_heavy` at 57 t. The run ends [param after_break]
## ticks after the first `scenery_broken` (the gap it leaves is open to everybody afterwards), or after [param ticks]. Returns `[match, events]`.
func _two_hulls(first: String, second: String, crush: String = "wall_brick", speed: float = 9.0, ticks: int = 130, after_break: int = 1, speeds: Dictionary = {}) -> Array:
	var ids := {"light": "t_med", "medium": "t_med", "heavy": "t_heavy", "tiger": "t_heavy"}
	var o := {"map_mut": func(m: Dictionary) -> void:
		m["obstacles"].append(_wall(WALL, Vector2(0, 0), crush)),
		"tank_mut": func(id: String, d: Dictionary) -> void:
			if id == "t_med":
				d["mobility"]["weight_t"] = 15.0 if "light" in [first, second] else 25.0
			if id == "t_heavy":
				d["mobility"]["weight_t"] = 57.0 if "tiger" in [first, second] else 45.0}
	_db = SimTestUtil.new_db(o)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, ids[first])
	setup.add_seat(1, ids[second])
	var m := Match.new(_db, setup, 1)
	var events: Array[SimEvent] = []
	var roles := [first, second]
	var seat_speed: Array[float] = [float(speeds.get(first, speed)), float(speeds.get(second, speed))]   # ([param speeds]: role -> speed, for a pair that must differ)
	for seat in 2:   # (a slower hull starts nearer, so that both reach the wall on the same tick: its front meets the wall at z = 3.8)
		SimTestUtil.place(m, seat, Vector2(-3.0 if seat == 0 else 3.0, 3.8 + 16.2 * seat_speed[seat] / maxf(seat_speed[0], seat_speed[1])), 0.0)
		m.state.tanks[seat].speed = seat_speed[seat]
	var left := -1
	for i in ticks:
		var cmds: Dictionary = {}
		for seat in 2:
			cmds[seat] = TankCommand.make(seat_speed[seat] / 10.0, 0.0, m.state.tanks[seat].pos + Vector2(0, -20))
		var step := m.step(cmds)
		events.append_array(step)
		if left < 0 and not _of(step, &"scenery_broken").is_empty():
			left = after_break
		if left == 0:
			break
		if left > 0:
			left -= 1
	return [m, events]


func test_a_light_and_a_heavy_hull_ramming_one_wall_together_get_the_same_result_in_either_id_order() -> void:
	var results: Array = []
	for order in [["light", "heavy"], ["heavy", "light"]]:
		var r := _two_hulls(order[0], order[1])   # a 45 t hull at 9 m/s breaks brick (405 >= 380), a 15 t one is under the 20 t minimum
		var m: Match = r[0]
		var broken := _of(r[1], &"scenery_broken")
		assert_eq(broken.size(), 1, "one wall, one event (%s)" % [order])
		assert_false(Scenery.is_standing(m.state, WALL))
		var heavy_id: int = order.find("heavy")
		var light_id := 1 - heavy_id
		assert_eq(int(broken[0].data["by"]), heavy_id, "the event names the hull that broke it")
		assert_false(broken[0].data.has("also"), "the light hull took no part in the break")
		var bumped: Array[int] = []
		for e in _of(r[1], &"collision"):
			if e.data["obstacle"] == WALL:
				bumped.append(int(e.data["a"]))
		assert_eq(bumped, [light_id], "only the light one was solid against the wall, whatever the other did (%s)" % [order])
		assert_almost_eq(m.state.tanks[heavy_id].speed, 9.0 * float(broken[0].data["speed_keep"]), 0.5, "the heavy one drives on with its own keep")
		results.append({"heavy_y": m.state.tanks[heavy_id].pos.y, "heavy_v": m.state.tanks[heavy_id].speed, "light_y": m.state.tanks[light_id].pos.y,
				"light_v": m.state.tanks[light_id].speed, "keep": float(broken[0].data["speed_keep"]), "impact": float(broken[0].data["impact_mps"])})
	for key: String in results[0]:
		assert_almost_eq(float(results[0][key]), float(results[1][key]), 1.0e-6, "same %s in both id orders" % key)


func test_two_breakers_each_take_their_own_keep_and_the_highest_momentum_is_named() -> void:
	var results: Array = []
	for order in [["medium", "tiger"], ["tiger", "medium"]]:
		var r := _two_hulls(order[0], order[1], "wall_low", 9.0)   # 25 t x 9 = 225 and 57 t x 9 = 513: both break wall_low (220)
		var m: Match = r[0]
		var broken := _of(r[1], &"scenery_broken")
		assert_eq(broken.size(), 1)
		var tiger_id: int = order.find("tiger")
		var med_id := 1 - tiger_id
		assert_eq(int(broken[0].data["by"]), tiger_id, "the highest momentum is named")
		var also: Array = broken[0].data["also"]
		assert_eq(also.size(), 1)
		assert_eq(int(also[0]["by"]), med_id, "the other breaker is listed")
		assert_gt(float(broken[0].data["speed_keep"]), float(also[0]["speed_keep"]), "each took its own keep: the harder ram lost less")
		assert_almost_eq(float(also[0]["speed_keep"]), 0.30 + 0.40 * (225.0 - 220.0) / 220.0, 0.01)
		assert_eq(_of(r[1], &"collision").size(), 0, "neither was stopped: both drove through")
		results.append([float(broken[0].data["speed_keep"]), float(also[0]["speed_keep"]), m.state.tanks[tiger_id].pos.y, m.state.tanks[med_id].pos.y])
	for i in 4:
		assert_almost_eq(float(results[0][i]), float(results[1][i]), 1.0e-6, "same result in both id orders (%d)" % i)


func test_equal_momentum_is_named_by_the_lowest_tank_id() -> void:
	var r := _two_hulls("heavy", "heavy", "wall_brick", 9.0)   # 45 t x 9 = 405 each: a tie
	var broken := _of(r[1], &"scenery_broken")
	assert_eq(broken.size(), 1)
	assert_eq(int(broken[0].data["by"]), 0)
	assert_eq(int(broken[0].data["also"][0]["by"]), 1)


func test_two_hulls_chipping_one_wall_in_one_tick_add_their_damage_in_either_order() -> void:
	var hps: Array = []
	for order in [["medium", "medium"], ["medium", "medium"]]:
		var r := _two_hulls(order[0], order[1], "wall_low", 4.0, 160, 5)   # 25 x 4 = 100 each: a chip (80 .. 220) of 250 x 0.6 x 20 / 140 = 21.4 hp
		var m: Match = r[0]
		assert_eq(_of(r[1], &"scenery_broken").size(), 0)
		assert_eq(_of(r[1], &"scenery_damaged").size(), 2, "each hull's chip is an event")
		hps.append(float(m.state.scenery_hp[WALL]))
	assert_almost_eq(hps[0], 250.0 - 2.0 * 250.0 * 0.6 * 20.0 / 140.0, 0.01)
	assert_almost_eq(hps[0], hps[1], 1.0e-6)


func test_chips_that_together_use_up_the_hit_points_break_it_and_name_the_hardest_ram_in_either_order() -> void:
	for order in [["medium", "heavy"], ["heavy", "medium"]]:
		# wall_low (chip 80, break 220, 0.6): a 25 t hull at 8.7 m/s = 217.5 takes 250 x 0.6 x 137.5 / 140 = 147 hp, a 45 t one at 4.8 = 216 takes 146: 293 of 250
		var r := _two_hulls(order[0], order[1], "wall_low", 8.7, 200, 3, {"medium": 8.7, "heavy": 4.8})
		var broken := _of(r[1], &"scenery_broken")
		assert_eq(broken.size(), 1, str(order))
		var med_id: int = order.find("medium")
		assert_eq(int(broken[0].data["by"]), med_id, "the harder ram (217.5 against 216) is named whoever took the last hit point: %s" % [order])
		assert_eq(int(broken[0].data["also"][0]["by"]), 1 - med_id)
		assert_eq(broken[0].data["cause"], "ram")


func test_two_hulls_on_a_yielding_fence_each_take_the_keep_once_and_both_are_listed() -> void:
	for order in [["light", "heavy"], ["heavy", "light"]]:
		var o := {"map_mut": func(m: Dictionary) -> void:
			var f := SimTestUtil.box("fence_c", "low", Vector2(0, 0), 10.0, 0.4, 0.0, 1.2)
			f["look"] = "fence"
			f["breakable"] = {"kind": "fence", "crush": "fence"}
			m["obstacles"].append(f), "tank_mut": func(id: String, d: Dictionary) -> void:
				d["mobility"]["weight_t"] = 15.0 if id == "t_med" else 45.0}
		_db = SimTestUtil.new_db(o)
		var setup := MatchSetup.new()
		setup.map_id = "m_test"
		setup.start = "a"
		setup.add_seat(0, "t_med" if order[0] == "light" else "t_heavy")
		setup.add_seat(1, "t_med" if order[1] == "light" else "t_heavy")
		var m := Match.new(_db, setup, 1)
		var events: Array[SimEvent] = []
		for seat in 2:
			SimTestUtil.place(m, seat, Vector2(-3.0 if seat == 0 else 3.0, 20.0), 0.0)
			m.state.tanks[seat].speed = 8.0
		for i in 120:
			events.append_array(m.step({0: TankCommand.make(0.8, 0.0, Vector2(0, -20)), 1: TankCommand.make(0.8, 0.0, Vector2(0, -20))}))
		var broken := _of(events, &"scenery_broken")
		assert_eq(broken.size(), 1)
		assert_eq(int(broken[0].data["by"]), order.find("heavy"), "the heavier hull (more momentum at the same speed) is named: %s" % [order])
		assert_eq((broken[0].data["also"] as Array).size(), 1)
		assert_almost_eq(float(broken[0].data["speed_keep"]), 0.97, 1e-9, "keep once, not once per relaxation pass")
		assert_almost_eq(float(broken[0].data["also"][0]["speed_keep"]), 0.97, 1e-9)
		assert_gt(m.state.tanks[0].speed, 7.0)


## A fresh def of `t_med` (as a hull step, a tier-up or an item gives one) with the weight and crush stat set.
func _def_with(weight: float, crush: float = 0.0) -> TankDef:
	var d := TankDef.compose(_db, "t_med", {}, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	d.weight_t = weight
	d.crush = crush
	return d


func test_a_nav_follows_a_def_change_of_its_own_tank() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0)), _wall(WALL, Vector2(-30, 0), "wall_low")], 15.0)
	var nav := _nav_for(m, 15.0)
	assert_false(nav.point_free(Vector2(0, 0)), "a 15 t tank: a large tree is solid")
	assert_false(nav.point_free(Vector2(-30, 0)))
	assert_eq(nav._src.size(), 2)
	nav.set_def(_def_with(57.0))   # what a hull step / tier-up gives
	assert_true(nav.point_free(Vector2(0, 0)), "57 t: it breaks the tree at cruise, so no steering obstacle any more")
	assert_true(nav.point_free(Vector2(-30, 0)), "and the low wall")
	assert_eq(nav._src.size(), 0)
	nav.set_def(_def_with(25.0, 0.5))   # a dozer blade on a 25 t tank: 25 x 6 x 1.5 = 225 breaks both (180, 220)
	assert_true(nav.point_free(Vector2(0, 0)))
	assert_true(nav.point_free(Vector2(-30, 0)))
	nav.set_def(_def_with(25.0))   # the blade is gone: 25 x 6 = 150 breaks neither
	assert_false(nav.point_free(Vector2(0, 0)))
	assert_false(nav.point_free(Vector2(-30, 0)))
	var fresh := _nav_for(m, 25.0)
	assert_eq(nav._src.size(), fresh._src.size(), "the same entries as a nav made for that def from the start")
	var before := nav._src.duplicate()
	nav.set_def(_def_with(25.0))
	assert_eq(nav._src, before, "the same numbers again: nothing is rebuilt")
	m.state.map.break_tree(m.state.map.obstacle_by_id(TREE))   # the rebuild respects what broke meanwhile
	nav.set_def(_def_with(15.0))
	assert_true(nav.point_free(Vector2(0, 0)))
	assert_false(nav.point_free(Vector2(-30, 0)))


func test_the_duel_bot_rebuilds_its_nav_when_its_tank_gets_a_new_def() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))], 15.0)
	var bot := DuelBot.new(_db, m, 0, "normal")
	assert_eq(bot.errors.size(), 0)
	assert_false(bot._nav.point_free(Vector2(0, 0)))
	var tank := m.state.tanks[0]
	tank.def = _def_with(57.0)
	bot.command_for_tick(m)
	assert_true(bot._nav.point_free(Vector2(0, 0)), "the new def (a hull step, a pick, an item) re-decides what the bot steers round")
