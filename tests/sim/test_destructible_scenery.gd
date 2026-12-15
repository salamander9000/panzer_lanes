extends GutTest
## Destructible scenery (design/specs/destructible_scenery.md; sim/world/scenery.gd, `MapDef.break_obstacle`, `rules/scenery.json`): a lone tree breaks under a tank hull
## and under one shell, a wall span takes shell damage and opens, a house becomes its ruin remnants; nothing broken leaves a collider, a shell stopper or a
## sight blocker behind; the bots' nav snapshots follow; a match is deterministic and a second match starts intact. Hand-made map `m_test` (+-100 m): the tank
## `t_med` is 6 x 3 m, the gun does 100 damage per round, a flat shell flies 10 m per tick. Test scenery rules: tree 1 hp, wall 250, house 600, HE x1.5.

const TREE := "tree_a"
const WALL := "wall_a"
const HOUSE := "house_a"

var _db: DataDB   # the db of the last [method _match]


func after_each() -> void:
	SimTestUtil.cleanup()


# --- scene builders ------------------------------------------------------------------------------------------------

func _tree(id: String, at: Vector2, breakable: bool = true) -> Dictionary:
	var o := SimTestUtil.box(id, "high", at, 2.0, 2.0, 0.0, 10.0)
	o["look"] = "tree"
	if breakable:
		o["breakable"] = {"kind": "tree"}
	return o


func _wall(id: String, at: Vector2, w: float = 12.0, breakable: bool = true) -> Dictionary:
	var o := SimTestUtil.box(id, "high", at, w, 1.6, 0.0, 2.5)
	o["look"] = "wall"
	if breakable:
		o["breakable"] = {"kind": "wall"}
	return o


## A 12 x 10 m house (x +-6, z +-5 round [param at]) 6 m tall with one 4 x 4 m remnant in its north-west corner (x -6..-2, z -5..-1; 3 m tall): the remnant
## touches the footprint border exactly. East of x = -2 the footprint is free after the break.
func _house(id: String, at: Vector2) -> Dictionary:
	var o := SimTestUtil.box(id, "high", at, 12.0, 10.0, 0.0, 6.0)
	o["look"] = "house"
	o["breakable"] = {"kind": "house", "remnant": [
		{"center": [at.x - 4.0, at.y - 3.0], "size": [4.0, 4.0], "heading_deg": 0.0, "height_m": 3.0}]}
	return o


## A match (tank 0 and 1 parked far in the corner, out of the way) on a map with [param obstacles]; [param opts] adds more test-data options.
func _match(obstacles: Array, opts: Dictionary = {}, seed: int = 1) -> Match:
	var o := opts.duplicate()
	var prev: Callable = opts.get("map_mut", Callable())
	o["map_mut"] = func(m: Dictionary) -> void:
		for ob: Dictionary in obstacles:
			m["obstacles"].append(ob.duplicate(true))
		if prev.is_valid():
			prev.call(m)
	_db = SimTestUtil.new_db(o)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	var m := Match.new(_db, setup, seed)
	SimTestUtil.place(m, 0, Vector2(80, 80), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 60), 180.0)
	return m


## A flat shell (no gravity) of tank [param owner] at [param height] flying along [param heading_deg] (the `ap` round, or [param ammo]).
func _flat(m: Match, owner: int, pos: Vector2, heading_deg: float, height: float = 1.0, ammo: String = "ap") -> ShellState:
	var s := ShellState.make(owner, pos, height, SimMath.dir(deg_to_rad(heading_deg)), m.defs[owner].gun.shell_speed_mps)
	s.ammo = ammo
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	return s


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i in ticks:
		events.append_array(m.step({}))
	return events


## [param n] flat shells from [param from] northwards (one per tick, so the first one's result is applied before the next flies), then settles; returns all events.
func _shoot_north(m: Match, from: Vector2, n: int, height: float = 1.0, ammo: String = "ap") -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i in n:
		_flat(m, 0, from, 0.0, height, ammo)
		events.append_array(_run(m, 6))
	return events


func _broken(events: Array[SimEvent]) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, &"scenery_broken")


## Tank 0 at [param from] heading [param heading_deg] with full throttle for [param ticks] ticks; returns all events.
func _drive(m: Match, from: Vector2, heading_deg: float, ticks: int) -> Array[SimEvent]:
	SimTestUtil.place(m, 0, from, heading_deg)
	var events: Array[SimEvent] = []
	events.append_array(m.step({0: TankCommand.make(1.0, 0.0, from + SimMath.dir(deg_to_rad(heading_deg)) * 30.0, false)}))
	for i in ticks - 1:
		events.append_array(m.step({}))
	return events


func _he_gun(g: Dictionary) -> void:
	g["ammo"]["he"] = {"pen_mm": 50, "damage_mult": 1.0}


# --- trees ---------------------------------------------------------------------------------------------------------

func test_a_tank_breaks_a_tree_by_driving_into_it_and_passes() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))])
	assert_eq(m.state.scenery_hp.size(), 1, "one destructible obstacle")
	assert_true(m.state.map.obstacles[0].contact_break, "a tree breaks on contact")
	var events := _drive(m, Vector2(0, 15), 0.0, 150)
	var broken := _broken(events)
	assert_eq(broken.size(), 1)
	var d := broken[0].data
	assert_eq(d["id"], TREE)
	assert_eq(d["kind"], "tree")
	assert_eq(d["cause"], "contact")
	assert_eq(int(d["by"]), 0)
	assert_almost_eq(float(d["dir_deg"]), 0.0, 0.001, "the hull travelled north")
	assert_almost_eq(float((d["pos"] as Array)[0]), 0.0, 0.001, "the tree's centre")
	assert_almost_eq(float((d["pos"] as Array)[1]), 0.0, 0.001)
	assert_eq(d["remnants"], [])
	assert_true(m.state.map.obstacles.is_empty(), "the tree is gone from the map")
	assert_lt(m.state.tanks[0].pos.y, -10.0, "the tank drove on through the tree's place")
	assert_gt(m.state.tanks[0].speed, 9.0, "and was not slowed by it")
	assert_eq(SimTestUtil.of_type(events, &"collision").size(), 0, "a tree is no collision")


func test_the_same_tree_without_breakable_stops_the_tank() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0), false)])
	assert_true(m.state.scenery_hp.is_empty())
	var events := _drive(m, Vector2(0, 15), 0.0, 150)
	assert_eq(_broken(events).size(), 0)
	assert_gt(m.state.tanks[0].pos.y, 3.9, "held up in front of the tree (hull half-length 3 + tree half-size 1)")


func test_a_tank_reversing_into_a_tree_reports_the_direction_it_moved() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))])
	SimTestUtil.place(m, 0, Vector2(0, -15), 0.0)   # facing north, backing south into the tree
	var events := m.step({0: TankCommand.make(-1.0, 0.0, Vector2(0, 0), false)})
	for i in 200:
		events.append_array(m.step({}))
	var broken := _broken(events)
	assert_eq(broken.size(), 1)
	assert_almost_eq(absf(float(broken[0].data["dir_deg"])), 180.0, 0.01, "south")


func test_two_tanks_touching_one_tree_on_the_same_tick_break_it_once_for_the_lower_id() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))])
	SimTestUtil.place(m, 0, Vector2(-1.2, 3.5), 0.0)   # both hulls overlap the tree box (x -1..1, z -1..1) from the south side
	SimTestUtil.place(m, 1, Vector2(1.2, 3.5), 0.0)
	var events := m.step({})
	var broken := _broken(events)
	assert_eq(broken.size(), 1, "one event")
	assert_eq(int(broken[0].data["by"]), 0, "credited to the first tank by id")
	assert_eq(m.state.map.version, 1)


func test_a_tank_beside_a_tree_without_touching_it_leaves_it_standing() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))])
	SimTestUtil.place(m, 0, Vector2(3.0, 0.0), 0.0)   # hull half-width 1.5: x 1.5 .. 4.5, the tree ends at x = 1
	assert_eq(_broken(_run(m, 3)).size(), 0)
	assert_eq(m.state.map.obstacles.size(), 1)


func test_a_shell_breaks_a_tree_and_the_event_follows_the_expiry() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))])
	var events := _shoot_north(m, Vector2(0, 30), 1)
	var kinds: Array[String] = []
	for e in events:
		if e.type == &"shell_expired" or e.type == &"scenery_broken":
			kinds.append(String(e.type))
	assert_eq(kinds, ["shell_expired", "scenery_broken"])
	var expired := SimTestUtil.of_type(events, &"shell_expired")[0].data
	assert_eq(expired["reason"], "obstacle")
	assert_eq(expired["obstacle"], TREE)
	var d := _broken(events)[0].data
	assert_eq(d["cause"], "shell")
	assert_eq(int(d["by"]), 0)
	assert_false(d.has("by_unit"))
	assert_almost_eq(float(d["dir_deg"]), 0.0, 0.001, "the shell flew north")
	assert_almost_eq(float((d["point"] as Array)[1]), 1.0, 0.001, "it stopped on the tree's south face")
	assert_true(m.state.map.obstacles.is_empty())
	assert_eq(m.state.scenery_hp[TREE], 0.0)


func test_a_shell_over_the_tree_does_not_hurt_it() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))])
	var events := _shoot_north(m, Vector2(0, 30), 1, 11.0)   # the tree is 10 m tall
	assert_eq(_broken(events).size(), 0)
	assert_eq(m.state.scenery_hp[TREE], 1.0)
	assert_eq(m.state.map.obstacles.size(), 1)


# --- fences (low, break on hull contact like a tree) ----------------------------------------------------------------

func _fence(id: String, at: Vector2, w: float = 8.0, breakable: bool = true) -> Dictionary:
	var o := SimTestUtil.box(id, "low", at, w, 0.4, 0.0, 1.2)
	o["look"] = "fence"
	if breakable:
		o["breakable"] = {"kind": "fence"}
	return o


func test_a_tank_drives_through_a_fence_breaking_it_without_a_push_or_a_collision() -> void:
	var m := _match([_fence("fence_a", Vector2(0, 0))])
	assert_true(m.state.map.obstacles[0].contact_break)
	assert_false(m.state.map.obstacles[0].high)
	var events := _drive(m, Vector2(0, 15), 0.0, 150)
	var broken := _broken(events)
	assert_eq(broken.size(), 1)
	assert_eq(broken[0].data["kind"], "fence")
	assert_eq(broken[0].data["cause"], "contact")
	assert_eq(int(broken[0].data["by"]), 0)
	assert_lt(m.state.tanks[0].pos.y, -10.0, "through")
	assert_gt(m.state.tanks[0].speed, 9.0, "not slowed")
	assert_eq(SimTestUtil.of_type(events, &"collision").size(), 0)
	assert_true(m.state.map.obstacles.is_empty())


func test_an_unbreakable_fence_stops_the_tank_and_a_hedge_like_low_wall_is_unchanged() -> void:
	var m := _match([_fence("fence_a", Vector2(0, 0), 8.0, false)])
	_drive(m, Vector2(0, 15), 0.0, 150)
	assert_gt(m.state.tanks[0].pos.y, 3.0, "a plain low fence blocks")


func test_a_shell_flies_over_a_low_fence_and_leaves_it_standing() -> void:
	var m := _match([_fence("fence_a", Vector2(0, 0))])
	var events := _shoot_north(m, Vector2(0, 30), 2)
	assert_eq(_broken(events).size(), 0)
	assert_eq(m.state.scenery_hp["fence_a"], 1.0)
	assert_eq(m.state.map.obstacles.size(), 1)


func test_fences_are_no_blockers_for_bots_and_are_in_the_spatial_index() -> void:
	var m := _match([_fence("fence_a", Vector2(0, 0)), _fence("fence_solid", Vector2(30, 0), 8.0, false)])
	var nav := _nav(m)
	assert_true(nav.point_free(Vector2(0, 0)), "the breakable fence is no nav blocker")
	assert_eq(nav.first_block(Vector2(0, 10), Vector2(0, -10)), -1)
	assert_false(nav.point_free(Vector2(30, 0)), "an unbreakable one is")
	var near := m.state.map.obstacles_near(Vector2(-5, -5), Vector2(5, 5))
	assert_eq(near.size(), 1)
	assert_eq(near[0].id, "fence_a", "the spatial index finds the breakable fence (and only it) there")
	assert_eq(m.state.map.obstacles_near(Vector2(25, -5), Vector2(35, 5))[0].id, "fence_solid")
	var poly := Obb.make(Vector2(0, 0), 0.0, 4.0, 2.0).to_poly()
	assert_true(Collision.unit_hull_clear(m.state, poly), "a wave vehicle is let into it")


# --- walls ---------------------------------------------------------------------------------------------------------

func test_a_wall_takes_three_hits_then_opens_and_a_tank_drives_through_the_gap() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0))])
	var events := _shoot_north(m, Vector2(0, 30), 2)
	assert_eq(_broken(events).size(), 0, "two hits of 100 leave the 250 hp wall standing")
	assert_eq(m.state.scenery_hp[WALL], 50.0)
	assert_eq(m.state.map.obstacles.size(), 1)
	events = _shoot_north(m, Vector2(0, 30), 1)
	var broken := _broken(events)
	assert_eq(broken.size(), 1, "the third breaks it")
	assert_eq(broken[0].data["kind"], "wall")
	assert_eq(broken[0].data["cause"], "shell")
	assert_eq(m.state.scenery_hp[WALL], 0.0, "hit points clamp at 0")
	assert_true(m.state.map.obstacles.is_empty())
	_drive(m, Vector2(0, 15), 0.0, 150)
	assert_lt(m.state.tanks[0].pos.y, -10.0, "the tank passes through the opening")


func test_the_intact_wall_stops_the_tank() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0))])
	_drive(m, Vector2(0, 15), 0.0, 150)
	assert_gt(m.state.tanks[0].pos.y, 3.7, "held up by the wall (hull half-length 3 + wall half-depth 0.8)")


func test_hit_points_equal_to_the_damage_break_the_wall() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0))], {"scenery_mut": func(s: Dictionary) -> void: s["wall"]["hp"] = 200})
	assert_eq(_broken(_shoot_north(m, Vector2(0, 30), 1)).size(), 0)
	assert_eq(_broken(_shoot_north(m, Vector2(0, 30), 1)).size(), 1, "200 - 100 - 100 = 0: broken")


func test_he_does_one_and_a_half_times_the_damage_on_a_wall() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0))], {"gun_mut": _he_gun})
	assert_eq(_broken(_shoot_north(m, Vector2(0, 30), 1, 1.0, "he")).size(), 0)
	assert_eq(m.state.scenery_hp[WALL], 100.0, "250 - 100 x 1.5")
	assert_eq(_broken(_shoot_north(m, Vector2(0, 30), 1, 1.0, "he")).size(), 1, "a second HE round breaks it (two AP would not)")


func test_three_shells_on_the_same_tick_break_a_wall_once() -> void:
	var m := _match([_wall(WALL, Vector2(-3, 0), 6.0), _wall("wall_b", Vector2(3, 0), 6.0)])
	for i in 4:
		_flat(m, 0, Vector2(-3, 30), 0.0)   # four hits on the same span in one tick: 400 >= 250
	var events := _run(m, 6)
	assert_eq(_broken(events).size(), 1, "one scenery_broken")
	assert_eq(_broken(events)[0].data["id"], WALL)
	assert_eq(m.state.scenery_hp["wall_b"], 250.0, "the neighbour span is untouched")
	assert_eq(m.state.map.obstacles.size(), 1)


func test_a_shell_and_the_line_of_sight_pass_through_the_opening_afterwards() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0))])
	SimTestUtil.place(m, 0, Vector2(0, 25), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -25), 180.0)
	assert_false(Vision.can_see(m.state, 0, 1), "the wall hides the other tank")
	assert_true(Vision.segment_blocked(Vector2(0, 25), Vector2(0, -25), Vision.high_polys(m.state), m.state.wrecks))
	_shoot_north(m, Vector2(0, 20), 3)
	assert_true(m.state.map.obstacles.is_empty())
	assert_true(Vision.can_see(m.state, 0, 1), "the opening shows it")
	assert_true(Vision.high_polys(m.state).is_empty(), "no sight blocker left")
	var events := _shoot_north(m, Vector2(0, 20), 1)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").filter(func(e: SimEvent) -> bool: return e.data["reason"] == "obstacle").size(), 0,
			"the shell flies on past where the wall stood")
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 1, "and hits the tank behind it")


func test_splash_never_damages_scenery_but_a_direct_hit_of_a_splash_shell_counts_once() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0))], {"gun_mut": _he_gun})
	var gun := m.state.tanks[0].def.gun
	gun.splash_radius_m = 8.0
	gun.splash_damage_frac = 0.5
	# lands on the ground 3 m beside the wall: a blast, no direct hit
	var s := ShellState.make(0, Vector2(9, 0), 0.01, Vector2(0, -1), 0.001, 0.0, 20.0)
	s.gun = gun
	s.ammo = "he"
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	var events := _run(m, 3)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 1)
	assert_eq(m.state.scenery_hp[WALL], 250.0, "a blast beside the wall does nothing to it")
	# a direct hit takes the direct damage only (100 x 1.5), the blast adds nothing
	var direct := _flat(m, 0, Vector2(0, 30), 0.0, 1.0, "he")
	direct.gun = gun
	events = _run(m, 6)
	assert_eq(m.state.scenery_hp[WALL], 100.0, "250 - 150 once")


# --- houses --------------------------------------------------------------------------------------------------------

func test_a_house_becomes_its_remnant_which_still_blocks_and_the_rest_of_the_footprint_is_free() -> void:
	var m := _match([_house(HOUSE, Vector2(0, 0))])
	var map := m.state.map
	var events := _shoot_north(m, Vector2(0, 30), 5)
	assert_eq(_broken(events).size(), 0, "five hits (500) leave the 600 hp house")
	events = _shoot_north(m, Vector2(0, 30), 1)
	var broken := _broken(events)
	assert_eq(broken.size(), 1)
	assert_eq(broken[0].data["kind"], "house")
	assert_eq(broken[0].data["remnants"], [HOUSE + "_remnant_0"])
	assert_eq(map.obstacles.size(), 1, "the house is replaced by its one remnant")
	var rem := map.obstacles[0]
	assert_eq(rem.id, HOUSE + "_remnant_0")
	assert_true(rem.high)
	assert_eq(rem.look, "ruin")
	assert_eq(rem.height_m, 3.0)
	assert_eq(rem.breakable_kind, &"", "a ruin never breaks again")
	assert_false(m.state.scenery_hp.has(rem.id))
	# the freed footprint is drivable: x = 3 is clear of the remnant (x -6..-2) with the hull half-width
	_drive(m, Vector2(3, 15), 0.0, 150)
	assert_lt(m.state.tanks[0].pos.y, -10.0, "through the middle of the old house")
	# the remnant still blocks movement
	var held := _match([_house(HOUSE, Vector2(0, 0))])
	_shoot_north(held, Vector2(0, 30), 6)
	_drive(held, Vector2(-4, 15), 0.0, 150)
	assert_gt(held.state.tanks[0].pos.y, 0.0, "held up by the ruin in the north-west corner (its south face is at z = -1)")


func test_the_remnant_still_stops_shells_below_its_height_and_sight_and_cannot_be_destroyed() -> void:
	var m := _match([_house(HOUSE, Vector2(0, 0))])
	_shoot_north(m, Vector2(0, 30), 6)
	assert_eq(m.state.map.obstacles.size(), 1)
	var events := _shoot_north(m, Vector2(-4, 30), 1, 1.0)
	var expired := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(expired.size(), 1)
	assert_eq(expired[0].data["reason"], "obstacle")
	assert_eq(expired[0].data["obstacle"], HOUSE + "_remnant_0")
	events = _shoot_north(m, Vector2(-4, 30), 1, 4.0)   # the remnant is 3 m, the house was 6
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").filter(func(e: SimEvent) -> bool: return e.data["reason"] == "obstacle").size(), 0,
			"over the ruin")
	events = _shoot_north(m, Vector2(3, 30), 1, 1.0)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").filter(func(e: SimEvent) -> bool: return e.data["reason"] == "obstacle").size(), 0,
			"through the freed middle of the footprint")
	for i in 20:
		_flat(m, 0, Vector2(-4, 30), 0.0)
		_run(m, 6)
	assert_eq(m.state.map.obstacles.size(), 1, "twenty more hits do not break the ruin")
	assert_true(_broken(_run(m, 1)).is_empty())
	# sight: through the remnant is blocked, through the freed ground is not
	SimTestUtil.place(m, 0, Vector2(-4, 20), 0.0)
	SimTestUtil.place(m, 1, Vector2(-4, -20), 180.0)
	assert_false(Vision.can_see(m.state, 0, 1), "the ruin hides the tank behind it")
	SimTestUtil.place(m, 0, Vector2(3, 20), 0.0)
	SimTestUtil.place(m, 1, Vector2(3, -20), 180.0)
	assert_true(Vision.can_see(m.state, 0, 1), "the freed footprint does not")


func test_a_house_remnant_replaces_it_at_the_same_place_in_the_obstacle_list() -> void:
	var m := _match([_tree("tree_first", Vector2(40, 0), false), _house(HOUSE, Vector2(0, 0)), _tree("tree_last", Vector2(-40, 0), false)])
	var map := m.state.map
	assert_eq(map.obstacles[1].id, HOUSE)
	map.break_obstacle(map.obstacles[1])
	var ids: Array[String] = []
	for ob in map.obstacles:
		ids.append(ob.id)
	assert_eq(ids, ["tree_first", HOUSE + "_remnant_0", "tree_last"])


# --- caches follow the version -------------------------------------------------------------------------------------

func test_every_obstacle_cache_and_collider_follows_a_break() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0)), _house(HOUSE, Vector2(30, 0)), _wall(WALL, Vector2(-30, 0))])
	var map := m.state.map
	assert_eq(map.obstacle_bounds().size(), 12)
	assert_eq(map.high_polys().size(), 3)
	assert_eq(map.high_obstacles().size(), 3)
	assert_eq(map.high_bounds().size(), 12)
	assert_eq(map.version, 0)
	# the house -> one remnant keeps the list size: only the version tells the caches
	var house_bounds := map.obstacle_bounds().duplicate()
	map.break_obstacle(map.obstacles[1])
	assert_eq(map.version, 1)
	assert_eq(map.obstacles.size(), 3)
	var b := map.obstacle_bounds()
	assert_eq(b.size(), 12)
	assert_ne(b[6], house_bounds[6], "the house box was replaced by the remnant box")
	assert_almost_eq(house_bounds[6], 36.0, 0.001, "the house: x 24 .. 36")
	assert_almost_eq(b[6], 28.0, 0.001, "the remnant: x 24 .. 28")
	assert_eq(map.high_polys().size(), 3)
	assert_eq(map.high_obstacles()[1].id, HOUSE + "_remnant_0")
	assert_almost_eq(map.high_bounds()[6], 28.0, 0.001)
	# the tree and the wall just leave
	map.break_obstacle(map.obstacles[0])
	assert_eq(map.version, 2)
	assert_eq(map.obstacle_bounds().size(), 8)
	assert_eq(map.high_polys().size(), 2)
	assert_eq(map.break_obstacle(map.obstacles[1]).size(), 0, "a wall has no remnants")
	assert_eq(map.obstacles.size(), 1)
	assert_eq(map.break_log.size(), map.version, "one log entry per break")
	# a thing that is not in the list changes nothing
	var before := map.version
	map.break_obstacle(ObstacleDef.new())
	assert_eq(map.version, before)


func test_no_collider_survives_in_the_collision_near_lists_or_the_unit_hull_check() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0)), _wall(WALL, Vector2(0, -20))])
	var poly := Obb.make(Vector2(0, 0), 0.0, 4.0, 2.0).to_poly()
	assert_true(Collision.unit_hull_clear(m.state, poly), "a wave vehicle is let into a standing lone tree (it breaks it on contact)")
	var solid := _match([_tree(TREE, Vector2(0, 0), false)])
	assert_false(Collision.unit_hull_clear(solid.state, poly), "an unbreakable tree blocks a vehicle")
	_drive(m, Vector2(0, 10), 0.0, 90)   # the tank breaks the tree and drives on towards the wall (still 7 m short of it)
	assert_eq(m.state.map.obstacles.size(), 1)
	assert_true(Collision.unit_hull_clear(m.state, poly), "once broken it blocks no vehicle either")
	# a tank put exactly on the freed spot is not pushed
	SimTestUtil.place(m, 1, Vector2(0, 0), 0.0)
	var events := m.step({})
	assert_eq(m.state.tanks[1].pos, Vector2(0, 0))
	assert_eq(SimTestUtil.of_type(events, &"collision").filter(func(e: SimEvent) -> bool: return e.data["a"] == 1).size(), 0)


func test_a_broken_wall_leaves_no_collider_for_the_next_tank_in_the_same_run() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0))])
	_drive(m, Vector2(0, 15), 0.0, 120)   # blocked
	assert_gt(m.state.tanks[0].pos.y, 3.7)
	for i in 3:
		_flat(m, 1, Vector2(4, 30), 0.0)   # tank 1's shells (any shooter), beside the waiting tank
		_run(m, 6)
	assert_true(m.state.map.obstacles.is_empty())
	_run(m, 60)   # tank 0 keeps its throttle: now it rolls through
	assert_lt(m.state.tanks[0].pos.y, 0.0)


# --- bots ----------------------------------------------------------------------------------------------------------

func _nav(m: Match) -> BotNav:
	var profile := BotProfile.from_dict(_db.ai("difficulty"), "normal", m.rules.tick_hz)
	return BotNav.new(m.state.map, profile)


func test_a_lone_breakable_tree_is_no_blocker_for_the_bot_steering() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0)), _tree("tree_solid", Vector2(20, 0), false), _wall(WALL, Vector2(-30, 0))])
	var nav := _nav(m)
	assert_true(nav.point_free(Vector2(0, 0)), "the breakable tree's place is free for the bot")
	assert_eq(nav.first_block(Vector2(0, 10), Vector2(0, -10)), -1, "the straight line through the tree is clear")
	assert_false(nav.point_free(Vector2(20, 0)), "an unbreakable tree is a blocker as ever")
	assert_false(nav.point_free(Vector2(-30, 0)), "a wall is until it is broken")
	assert_eq(nav.probe(Vector2(0, 10), Vector2(0, -1), 20.0), 1.0, "the probe ray does not see the tree")


func test_the_nav_snapshot_refreshes_when_a_wall_breaks_and_a_house_becomes_its_remnant() -> void:
	var m := _match([_house(HOUSE, Vector2(0, 0)), _wall(WALL, Vector2(-30, 0))])
	var nav := _nav(m)
	assert_false(nav.refresh(), "nothing broken yet: nothing to do")
	assert_false(nav.point_free(Vector2(3, 0)), "inside the house")
	assert_false(nav.point_free(Vector2(-30, 0)))
	var map := m.state.map
	map.break_obstacle(map.obstacle_by_id(WALL))
	map.break_obstacle(map.obstacle_by_id(HOUSE))
	assert_true(nav.refresh(), "two breaks since: rebuilt")
	assert_false(nav.refresh(), "and in step")
	assert_true(nav.point_free(Vector2(-30, 0)), "the wall's place is free")
	assert_true(nav.point_free(Vector2(3, 0)), "the middle of the old house is free")
	assert_false(nav.point_free(Vector2(-4, -3)), "the remnant blocks")
	assert_lt(nav.probe(Vector2(-4, 12), Vector2(0, -1), 20.0), 1.0, "the probe ray meets the remnant")
	assert_eq(nav.probe(Vector2(3, 12), Vector2(0, -1), 20.0), 1.0, "and runs through the freed footprint")
	assert_eq(nav.first_block(Vector2(3, 12), Vector2(3, -12)), -1)
	assert_gte(nav.first_block(Vector2(-4, 12), Vector2(-4, -12)), 0)


func test_the_replayed_nav_equals_one_built_from_the_broken_map() -> void:
	var m := _match([_house(HOUSE, Vector2(0, 0)), _wall(WALL, Vector2(-30, 0)), _tree(TREE, Vector2(30, 0)), _wall("rock_like", Vector2(0, 40), 6.0, false)])
	var nav := _nav(m)
	var map := m.state.map
	map.break_obstacle(map.obstacle_by_id(HOUSE))
	map.break_obstacle(map.obstacle_by_id(WALL))
	nav.refresh()
	var fresh := _nav(m)
	assert_eq(nav._check.size(), fresh._check.size())
	var ids: Array[String] = []
	for ob in nav._src:
		ids.append(ob.id)
	var fresh_ids: Array[String] = []
	for ob in fresh._src:
		fresh_ids.append(ob.id)
	assert_eq(ids, fresh_ids, "the same entries in the same order (the remnant keeps the house's place)")
	assert_eq(nav._check_bounds, fresh._check_bounds)
	assert_eq(nav._probe_bounds, fresh._probe_bounds)
	assert_eq(nav._check_bounds.size(), nav._check.size() * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 300:
		var p := Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		assert_eq(nav.point_free(p), fresh.point_free(p), "point %s" % p)
		var q := Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		assert_eq(nav.first_block(p, q) >= 0, fresh.first_block(p, q) >= 0, "line %s %s" % [p, q])
		assert_eq(nav.probe(p, (q - p).normalized(), 15.0), fresh.probe(p, (q - p).normalized(), 15.0), "probe %s" % p)


func test_the_duel_bot_follows_the_map_version_and_keeps_lone_trees_out_of_its_cover_list() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0)), _house(HOUSE, Vector2(30, 0)), _wall(WALL, Vector2(-30, 0))])
	var bot := DuelBot.new(_db, m, 0, "normal")
	assert_eq(bot.errors.size(), 0)
	assert_eq(bot._high.size(), 2, "the house and the wall, not the lone tree")
	assert_true(bot._sight_crossed(Vector2(0, 5), Vector2(0, -5)), "but the flat-line checks still see the tree stop a shot")
	var map := m.state.map
	map.break_obstacle(map.obstacle_by_id(WALL))
	map.break_obstacle(map.obstacle_by_id(HOUSE))
	bot.command_for_tick(m)
	assert_eq(bot._high.size(), 1, "only the remnant is cover now")
	assert_true(bot._sight_crossed(Vector2(0, 5), Vector2(0, -5)), "the tree still stops a shot")
	assert_true(bot._sight_crossed(Vector2(25, 5), Vector2(25, -5)), "and the remnant")
	assert_false(bot._sight_crossed(Vector2(-30, 5), Vector2(-30, -5)), "the broken wall does not")
	assert_eq(bot._nav._version, map.version)


# --- more cases (reviewer round) ----------------------------------------------------------------------------------

func test_fractional_damage_that_sums_to_the_hit_points_breaks_the_wall() -> void:
	# HE x 0.001 on a 100 damage gun = 0.1 per hit; 0.5 - 5 x 0.1 leaves +2.8e-17 in plain doubles: the epsilon makes it 0
	var m := _match([_wall(WALL, Vector2(0, 0))], {"gun_mut": _he_gun,
			"scenery_mut": func(r: Dictionary) -> void:
				r["wall"]["hp"] = 0.5
				r["wall"]["he_mult"] = 0.001})
	var plain := 0.5
	for i in 5:
		plain -= 0.1
	assert_gt(plain, 0.0, "the premise: without an epsilon the wall would stand")
	assert_eq(_broken(_shoot_north(m, Vector2(0, 30), 4, 1.0, "he")).size(), 0)
	assert_eq(_broken(_shoot_north(m, Vector2(0, 30), 1, 1.0, "he")).size(), 1, "the fifth hit breaks it")


func test_a_shell_stopping_on_a_remnant_changes_no_scenery_state() -> void:
	var m := _match([_house(HOUSE, Vector2(0, 0))])
	_shoot_north(m, Vector2(0, 30), 6)
	var hp: Dictionary = m.state.scenery_hp.duplicate()
	var broken: Dictionary = m.state.scenery_broken.duplicate()
	var events := _shoot_north(m, Vector2(-4, 30), 3)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 3, "all three stopped on the ruin")
	assert_eq(m.state.scenery_hp, hp)
	assert_eq(m.state.scenery_broken, broken)
	assert_false(m.state.scenery_hp.has(HOUSE + "_remnant_0"))
	assert_eq(_broken(events).size(), 0)


func test_a_contact_and_a_shell_on_the_same_tree_in_one_tick_give_one_event() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0))])
	SimTestUtil.place(m, 0, Vector2(0, 3.5), 0.0)   # the hull overlaps the tree this tick
	var s := _flat(m, 0, Vector2(0, 10), 0.0, 1.0)   # a shell on its way to the tree (fired by the same tank)
	var events := _run(m, 3)
	assert_eq(_broken(events).size(), 1, "one event")
	assert_eq(_broken(events)[0].data["cause"], "contact", "the collision phase comes first; the shell flies through the gap")
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").filter(func(e: SimEvent) -> bool: return e.data["reason"] == "obstacle").size(), 0)
	assert_not_null(s)
	# direct API: a contact noted, then the shell breaks the tree first: the contact finds it gone
	var m2 := _match([_tree(TREE, Vector2(0, 0))])
	var ev: Array[SimEvent] = []
	Scenery.note_contact(m2.state, m2.state.map.obstacle_by_id(TREE), m2.state.tanks[0])
	var shell := _flat(m2, 1, Vector2(0, 10), 0.0, 1.0)
	Scenery.on_shell_stop(m2.state, shell, TREE, Vector2(0, 1), ev)
	Scenery.apply_contacts(m2.state, ev)
	assert_eq(_broken(ev).size(), 1)
	assert_eq(_broken(ev)[0].data["cause"], "shell")
	assert_true(m2.state.scenery_contacts.is_empty())


func test_debug_break_breaks_through_the_same_path_once() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0)), _house(HOUSE, Vector2(30, 0))])
	var events := Scenery.debug_break(m.state, m.state.map.obstacle_by_id(HOUSE), 45.0)
	assert_eq(events.size(), 1)
	assert_eq(events[0].type, &"scenery_broken")
	assert_eq(events[0].data["cause"], "debug")
	assert_eq(events[0].data["remnants"], [HOUSE + "_remnant_0"])
	assert_almost_eq(float(events[0].data["dir_deg"]), 45.0, 0.001)
	assert_eq(m.state.map.version, 1)
	assert_eq(m.state.scenery_hp[HOUSE], 0.0)
	assert_true(m.state.scenery_broken.has(HOUSE))
	assert_eq(Scenery.debug_break(m.state, ObstacleDef.new(), 0.0).size(), 0, "an unknown obstacle does nothing")
	var wall := m.state.map.obstacle_by_id(WALL)
	assert_eq(Scenery.debug_break(m.state, wall, 0.0).size(), 1)
	assert_eq(Scenery.debug_break(m.state, wall, 0.0).size(), 0, "already broken: nothing")
	assert_eq(m.state.map.version, 2)


# --- wave vehicles -------------------------------------------------------------------------------------------------

func test_a_wave_vehicle_breaks_a_lone_tree_on_its_lane_and_drives_on() -> void:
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
	var tree := ObstacleDef.new()
	tree.id = "tree_lane"
	tree.high = true
	tree.height_m = 10.0
	tree.look = "tree"
	tree.breakable_kind = &"tree"
	tree.contact_break = true
	tree.poly = Obb.make(unit.pos + Vector2(8, 0), 0.0, 2.0, 2.0).to_poly()
	m.state.map.obstacles.append(tree)
	m.state.scenery_rules = SceneryRules.from_dict(SimTestUtil.base_scenery())
	m.state.scenery_hp["tree_lane"] = 1.0
	assert_true(Collision.unit_hull_clear(m.state, Obb.make(tree.poly.centroid, 0.0, 6.0, 3.0).to_poly()), "a vehicle is let into a lone tree")
	var events := _run(m, 200)
	var broken := _broken(events)
	assert_eq(broken.size(), 1)
	assert_eq(broken[0].data["id"], "tree_lane")
	assert_eq(broken[0].data["cause"], "contact")
	assert_eq(int(broken[0].data["by"]), -1)
	assert_eq(int(broken[0].data["by_unit"]), unit.id)
	assert_gt(unit.pos.x, tree.poly.centroid.x + 3.0, "and the vehicle drove on past it")
	assert_null(m.state.map.obstacle_by_id("tree_lane"))


# --- state, determinism ---------------------------------------------------------------------------------------------

func _scenario() -> Array:
	var m := _match([_tree(TREE, Vector2(0, 0)), _wall(WALL, Vector2(0, -30)), _house(HOUSE, Vector2(30, -30))], {}, 7)
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	var aim := Vector2(0, -60)
	for i in 400:
		var cmd := TankCommand.make(1.0 if i < 10 else 0.0, 0.0, aim, i % 100 == 20)
		m.step({0: cmd})
	return [m.state_hash(), m.event_log.map(func(e: SimEvent) -> String: return JSON.stringify(e.to_dict())), m]


func test_the_same_seed_and_commands_give_the_same_hash_and_events_with_breaks() -> void:
	var a := _scenario()
	var b := _scenario()
	assert_eq(a[0], b[0], "state hash")
	assert_eq(a[1], b[1], "event log")
	var broken: int = (a[1] as Array).filter(func(s: String) -> bool: return s.contains("scenery_broken")).size()
	assert_gt(broken, 0, "the scenario breaks something")


func test_hp_and_broken_flags_are_part_of_the_hash() -> void:
	var m := _match([_wall(WALL, Vector2(0, 0))])
	var h0 := m.state_hash()
	m.state.scenery_hp[WALL] = 100.0
	m.state.scenery_touched[WALL] = true   # (only an obstacle whose state ever changed is hashed: the sim marks it when it changes one)
	assert_ne(m.state_hash(), h0, "hit points")
	m.state.scenery_hp[WALL] = 250.0
	m.state.scenery_touched.erase(WALL)
	assert_eq(m.state_hash(), h0)
	m.state.scenery_touched[WALL] = true
	m.state.scenery_broken[WALL] = true
	assert_ne(m.state_hash(), h0, "the broken flag")


func test_a_map_without_breakables_has_no_scenery_state_and_the_hash_ignores_the_rules() -> void:
	var plain := _match([_tree(TREE, Vector2(0, 0), false)])
	assert_true(plain.state.scenery_hp.is_empty())
	assert_null(plain.state.scenery_rules)
	var h := plain.state_hash()
	var other := _match([_tree(TREE, Vector2(0, 0), false)], {"scenery_mut": func(s: Dictionary) -> void: s["wall"]["hp"] = 5})
	assert_eq(other.state_hash(), h, "scenery numbers are no state of a map that has none")
	assert_eq(plain.state.map.version, 0)


func test_a_second_match_from_the_same_db_starts_intact() -> void:
	var m := _match([_tree(TREE, Vector2(0, 0)), _wall(WALL, Vector2(0, -30)), _house(HOUSE, Vector2(30, -30))])
	var h0 := m.state_hash()
	var frozen_n := (_db.map("m_test")["obstacles"] as Array).size()
	_shoot_north(m, Vector2(0, 20), 4)
	assert_gt(m.state.map.version, 0)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	var second := Match.new(_db, setup, 1)
	SimTestUtil.place(second, 0, Vector2(80, 80), 0.0)
	SimTestUtil.place(second, 1, Vector2(80, 60), 180.0)
	assert_eq(second.state.map.obstacles.size(), 3, "all obstacles are back")
	assert_eq(second.state.map.version, 0)
	assert_eq(second.state.scenery_broken.size(), 0)
	assert_eq(second.state.scenery_hp[WALL], 250.0)
	assert_eq(second.state_hash(), h0, "the same state as the first match at its start")
	assert_eq((_db.map("m_test")["obstacles"] as Array).size(), frozen_n, "the loaded data was never changed")
	assert_ne(second.state.map, m.state.map)
