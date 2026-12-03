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
