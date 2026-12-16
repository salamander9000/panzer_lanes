extends GutTest
## Fog of war, game side (game/view/fog_view.gd, data/view/fog.json): the mask is only redrawn when the sim's picture changed,
## the blind circle goes to the shader, `--fog=off` draws nothing, the sight ring steps aside. The shapes themselves are tested in
## tests/sim/test_vision_shape.gd.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _duel(args_fog: int = -1) -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	duel._fog_arg = args_fog
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	return duel


func test_wanted_follows_the_data_and_the_override() -> void:
	var cfg := {"enabled": true}
	assert_true(FogView.wanted(cfg))
	assert_false(FogView.wanted(cfg, 0))
	assert_true(FogView.wanted({"enabled": false}, 1))
	assert_false(FogView.wanted({"enabled": false}))


func test_fog_is_on_by_data_and_hides_the_sight_ring() -> void:
	var duel := await _duel()
	var fog: FogView = duel._fog
	assert_true(fog.is_active())
	assert_true(duel._ring.suppressed)
	duel._render(0.0, 0.0)
	assert_false(duel._ring.visible)
	assert_gt(fog.updates, 0, "the mask was drawn at the match start")


func test_fog_off_draws_nothing_and_keeps_the_ring() -> void:
	var duel := await _duel(0)
	var fog: FogView = duel._fog
	assert_false(fog.is_active())
	assert_false(duel._ring.suppressed)
	fog.update(1.0)
	assert_eq(fog.updates, 0)
	assert_eq(fog.get_child_count(), 0, "no viewport, no quad")


func test_mask_is_redrawn_only_when_the_picture_changed() -> void:
	var duel := await _duel()
	var fog: FogView = duel._fog
	var n := fog.updates
	fog.update(1.0)
	assert_eq(fog.updates, n, "nothing moved: no redraw")
	var own: TankState = duel._match.state.tanks[0]
	own.pos += Vector2(5, 0)
	fog.update(1.0)
	assert_eq(fog.updates, n + 1, "moved: redrawn")
	own.pos += Vector2(5, 0)
	fog.update(0.001)
	assert_eq(fog.updates, n + 1, "moved again, but inside the update interval")
	fog.update(1.0)
	assert_eq(fog.updates, n + 2, "redrawn once the interval passed")
	own.pos += Vector2(0.01, 0)
	fog.update(1.0)
	assert_eq(fog.updates, n + 2, "a move under 5 cm is not a change")


func test_update_casts_only_the_own_tank_and_the_budget_not_every_viewer() -> void:
	var duel := await _duel()
	var fog: FogView = duel._fog
	var team: Array[TankState] = []
	for t in duel._match.state.tanks:
		if t.team == duel._match.state.tanks[0].team and t.alive:
			team.append(t)
	var first := fog.shapes_cast
	assert_eq(first, team.size() + Vision.unit_viewers(duel._match.state, 0).size(), "the first mask casts every viewer")
	var before_polygon := (fog._polys_by_key[0] as Polygon2D).polygon
	var own: TankState = duel._match.state.tanks[0]
	own.pos += Vector2(0.3, 0)
	fog.update(1.0)
	assert_eq(fog.shapes_cast, first + 1, "only the moved own tank is cast again")
	assert_ne((fog._polys_by_key[0] as Polygon2D).polygon, before_polygon)
	for t in team:
		t.pos += Vector2(0.2, 0)   # under min_move_m: the others' shapes are only shifted
	fog.update(1.0)
	assert_eq(fog.shapes_cast, first + 2, "only the own tank again (a 0.2 m shift is below min_move_m)")
	if team.size() > 1:
		var other: Polygon2D = fog._polys_by_key[team[1].id]
		assert_almost_eq(other.position.x, 0.2, 0.001, "its polygon moved with it")


func test_blinded_player_passes_the_blind_circle_to_the_shader() -> void:
	var duel := await _duel()
	var fog: FogView = duel._fog
	var mat: ShaderMaterial = fog._mat
	assert_eq((mat.get_shader_parameter("blind") as Vector3).z, -1.0, "not blinded: no mask")
	var own: TankState = duel._match.state.tanks[0]
	var state: MatchState = duel._match.state
	own.statuses.append(StatusState.make("blinded", state.tick, state.tick + 90, 2, "vision_port_shot"))
	fog.update(1.0)
	var b: Vector3 = mat.get_shader_parameter("blind")
	assert_eq(b.z, state.ability_rules.blind_sight_m)
	assert_eq(Vector2(b.x, b.y), own.pos)


func test_a_revealed_enemy_gun_gets_a_lit_disc_while_it_is_revealed() -> void:
	var duel := await _duel()
	var fog: FogView = duel._fog
	var state: MatchState = duel._match.state
	var enemy: TankState = null
	for t in state.tanks:
		if t.team != state.tanks[0].team:
			enemy = t
			break
	var lit := func() -> int:
		var n := 0
		for p: Polygon2D in fog._reveal_pool:
			if p.visible:
				n += 1
		return n
	assert_eq(lit.call(), 0, "nobody is revealed")
	var n := fog.updates
	enemy.revealed_until_tick = state.tick + 100
	fog.update(1.0)
	assert_eq(fog.updates, n + 1, "being revealed changes the picture: the mask is redrawn")
	assert_eq(lit.call(), 1)
	var disc: Polygon2D = fog._reveal_pool[0]
	assert_eq(disc.position, enemy.pos, "the disc is at the gun")
	assert_almost_eq(disc.polygon[0].length(), float(fog._cfg["reveal_lit_m"]), 1e-4, "of the radius in fog.json")
	state.tick = enemy.revealed_until_tick   # the reveal is over
	fog.update(1.0)
	assert_eq(lit.call(), 0, "no longer revealed: dark again")


# --- thousands of tree canopies (round 3): one mesh, per-viewer lit sets, local updates on a tree break --------------------------------------------

func _forest_fog() -> Array:
	var m := Match.new(_db, MatchSeats.make_setup(_db, "lanes_03", 3, ["germany", "allies"]), 1, false)
	var brains: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		brains.append(MatchBot.new(_db, m, seat, "normal"))
	for n in 600:
		var commands: Dictionary = {}
		for b in brains:
			commands[b.seat_id] = b.command_for_tick(m)
		m.step(commands)
	var fog: FogView = autofree(FogView.new())
	add_child(fog)
	fog.setup(m, 0, _db.view("fog"), 1)
	fog.refresh(true)
	return [fog, m]


func test_lit_blockers_are_one_mesh_not_a_node_each() -> void:
	var r := _forest_fog()
	var fog: FogView = r[0]
	assert_gt(fog._lit.size(), 3, "the team's sight touches several obstacles")
	assert_not_null(fog._lit_mesh)
	assert_eq(fog._lit_mesh.get_surface_count(), 1, "all of them in one surface")
	var polygons := 0
	for c in fog._polys.get_children():
		if c is Polygon2D:
			polygons += 1
	assert_lte(polygons, 60, "Polygon2D nodes: the viewers' shapes only (%d)" % polygons)
	assert_eq(fog._lit_mesh.get_surface_count(), 1)


func test_a_tree_break_far_from_every_viewer_changes_nothing_and_a_near_one_only_its_viewers() -> void:
	var r := _forest_fog()
	var fog: FogView = r[0]
	var m: Match = r[1]
	var viewers: Array[FogShapeCache.Viewer] = fog._viewers_of(m.state, {})
	var far_tree: ObstacleDef = null
	var near_tree: ObstacleDef = null
	for ob in m.state.map.obstacles:
		if ob.breakable_kind != &"tree" or ob.crush_class == &"":
			continue
		var d := INF
		for v in viewers:
			d = minf(d, v.pos.distance_to(ob.poly.centroid) - v.range_m)
		if d > 60.0 and far_tree == null:
			far_tree = ob
		if d < -10.0 and near_tree == null:
			near_tree = ob
	assert_not_null(far_tree)
	assert_not_null(near_tree)
	var tests := fog._cache.lit_tests
	var version := fog._cache.lit_version
	m.state.map.break_tree(far_tree)
	assert_eq(fog.scenery_changed(far_tree.poly.centroid, 4.0), 0, "no shape reaches it: nothing is marked")
	fog.update(1.0)
	assert_eq(fog._cache.lit_tests, tests, "no lit set is made again")
	assert_eq(fog._cache.lit_version, version, "and the lit blockers are not rebuilt")
	m.state.map.break_tree(near_tree)
	var marked := fog.scenery_changed(near_tree.poly.centroid, 4.0)
	assert_gt(marked, 0)
	assert_lt(marked, viewers.size(), "not every viewer (%d of %d)" % [marked, viewers.size()])
	fog.update(1.0)
	assert_gt(fog._cache.lit_tests, tests)
	assert_lte(fog._cache.lit_tests - tests, int(fog._cfg["shape_budget"]) + 1, "only the viewers that were cast again make their lit set again")
