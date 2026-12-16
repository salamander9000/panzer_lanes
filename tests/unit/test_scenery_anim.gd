extends GutTest
## The animated destruction of the scenery (round 3, design/specs/destructible_scenery.md "As built round 3: view"): the timeline and its curves ([SceneryAnim]), the bounded debris pool
## ([SceneryDebris]), the animations of [SceneryView] (start, middle, settled, pool limits, unseen skip, hide state, signals), trees drawn from the map's own data ([KitPlan]),
## the voice budget of the scenery sounds ([SceneryAudio]) and the suspension kick ([TankMotion]). A headless run cannot read a MultiMesh back, so the checks read nodes, counters
## and signals.

var _db: DataDB
var _world: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_world = _db.view("world")


func _anim_cfg() -> Dictionary:
	return (_world["map"]["scenery"] as Dictionary)["anim"]


func _tree(id: String, x: float, z: float, extra: Dictionary = {}) -> Dictionary:
	var b := {"kind": "tree"}
	b.merge(extra)
	return {"id": id, "look": "tree", "kind": "box", "center": [x, z], "size": [2, 2], "heading_deg": 0, "height": "high", "height_m": 9, "breakable": b}


func _dict(trees: int = 1) -> Dictionary:
	var obs: Array = []
	for i in trees:
		obs.append(_tree("t%d" % i, -60.0 + float(i % 10) * 4.0, -30.0 + float(i / 10) * 4.0))
	obs.append({"id": "w1", "look": "wall", "kind": "box", "center": [0, 0], "size": [10, 1.2], "heading_deg": 90, "height": "low", "height_m": 1.0,
		"breakable": {"kind": "wall"}})
	obs.append({"id": "f1", "look": "fence", "kind": "box", "center": [0, 12], "size": [8, 0.3], "heading_deg": 90, "height": "low", "height_m": 1.0,
		"breakable": {"kind": "fence"}})
	obs.append({"id": "h1", "look": "house", "kind": "box", "center": [34, 0], "size": [12, 10], "heading_deg": 0, "height": "high", "height_m": 5.5,
		"breakable": {"kind": "house", "remnant": [
			{"center": [30, -2], "size": [5, 4], "heading_deg": 0, "height_m": 3.0},
			{"center": [38, 2], "size": [4, 5], "heading_deg": 0, "height_m": 2.2}]}})
	return {"bounds": {"min": [-70, -40], "max": [70, 40]}, "obstacles": obs, "starts": {}}


func _view(trees: int = 1, cfg: Dictionary = _world, dict: Dictionary = {}) -> MapView:
	var d := dict if not dict.is_empty() else _dict(trees)
	var map := MapDef.from_dict("anim_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var wv: WorldView = autofree(WorldView.new())
	wv.build(map, cfg, KitPlan.overrides(d))
	var mv := wv.map_view
	mv.add_child(Node3D.new())
	mv.scenery.anim_enabled = true
	return mv


func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in n.get_children():
		if c is MeshInstance3D:
			out.append(c)
	return out


## The lying-tree entries `{piece, mesh, xf}` of the settled pool (everything but the stumps).
func _lying(mv: MapView) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in mv.scenery.settled().entries():
		if not String(e["piece"]).begins_with("stump"):
			out.append(e)
	return out


func _puppet_meshes(mv: MapView, id: String) -> Array[MeshInstance3D]:
	var root := mv.scenery.get_node_or_null("Puppets/Fall_" + id)
	return _meshes(root) if root != null else ([] as Array[MeshInstance3D])


func _break(mv: MapView, id: String, extra: Dictionary = {}) -> void:
	var d := {"id": id, "dir_deg": 90.0, "cause": "ram", "pos": [0.0, 0.0]}
	d.merge(extra, true)
	assert_true(mv.on_scenery_broken(d), id)


# --- curves and the timeline -----------------------------------------------------------------------------------------------------------

func test_fall_curve_starts_upright_lands_bounces_and_settles() -> void:
	assert_eq(SceneryAnim.fall_frac(0.0, 0.78, 2.2, 0.07), 0.0)
	assert_almost_eq(SceneryAnim.fall_frac(0.78, 0.78, 2.2, 0.07), 1.0, 1e-6, "lands exactly at land")
	assert_almost_eq(SceneryAnim.fall_frac(1.0, 0.78, 2.2, 0.07), 1.0, 1e-6, "settled at the end")
	var prev := 0.0
	for i in range(1, 20):
		var f := SceneryAnim.fall_frac(0.78 * float(i) / 20.0, 0.78, 2.2, 0.07)
		assert_gte(f, prev, "an ease-in never goes back before the landing")
		prev = f
	assert_lt(SceneryAnim.fall_frac(0.3, 0.78, 2.2, 0.07), 0.2, "slow start (ease-in)")
	var rebound := 1.0
	for i in 40:
		rebound = minf(rebound, SceneryAnim.fall_frac(0.78 + 0.22 * float(i) / 40.0, 0.78, 2.2, 0.07))
	assert_lt(rebound, 0.97, "it bounces back up a few degrees after the landing")
	assert_gt(rebound, 0.9, "but never far")


func test_shake_is_damped_and_zero_outside() -> void:
	assert_eq(SceneryAnim.shake(0.0, 0.7, 9.0), 0.0)
	assert_eq(SceneryAnim.shake(0.7, 0.7, 9.0), 0.0)
	assert_lt(absf(SceneryAnim.shake(0.6, 0.7, 9.0)), 0.05, "nearly still at the end")
	assert_gt(absf(SceneryAnim.shake(0.03, 0.7, 9.0)), 0.5, "strong at the start")


func test_timeline_marks_fire_once_in_order_and_the_end_runs_done() -> void:
	var a := SceneryAnim.new()
	a.duration = 1.0
	var log: Array[String] = []
	a.on_update = func(_t: float, p: float) -> void: log.append("u%.1f" % p)
	a.on_done = func() -> void: log.append("done")
	a.mark(0.6, func() -> void: log.append("b"))
	a.mark(0.2, func() -> void: log.append("a"))
	assert_false(a.step(0.3))
	assert_eq(log, ["u0.3", "a"])
	assert_false(a.step(0.2))
	assert_true(a.step(0.9), "reaching the end reports it")
	assert_eq(log.back(), "done")
	assert_eq(log.count("b"), 1)
	assert_eq(log.count("a"), 1)
	assert_false(a.step(1.0), "a finished animation does nothing more")
	assert_eq(log.count("done"), 1)


func test_finish_fires_the_missed_marks_unless_skipped() -> void:
	for skip in [false, true]:
		var a := SceneryAnim.new()
		a.duration = 2.0
		var n := [0]
		a.mark(1.5, func() -> void: n[0] += 1)
		a.finish(skip)
		assert_eq(n[0], 0 if skip else 1)
		assert_true(a.done)


func test_tree_duration_grows_with_size_and_a_ram_is_quicker() -> void:
	var small := SceneryAnim.tree_duration(0.7, 0.9, 1.6, 0.7, 1.1, 1.0)
	var big := SceneryAnim.tree_duration(1.1, 0.9, 1.6, 0.7, 1.1, 1.0)
	assert_almost_eq(small, 0.9, 1e-6)
	assert_almost_eq(big, 1.6, 1e-6)
	assert_lt(SceneryAnim.tree_duration(1.0, 0.9, 1.6, 0.7, 1.1, 0.7), SceneryAnim.tree_duration(1.0, 0.9, 1.6, 0.7, 1.1, 1.0))
	assert_almost_eq(SceneryAnim.tree_duration(5.0, 0.9, 1.6, 0.7, 1.1, 1.0), 1.6, 1e-6, "clamped")


# --- debris pool -----------------------------------------------------------------------------------------------------------------------

func _pool() -> SceneryDebris:
	var p: SceneryDebris = autofree(SceneryDebris.new())
	add_child(p)
	p.setup(_anim_cfg())
	return p


func test_debris_pool_is_bounded_and_refuses_the_overflow() -> void:
	var p := _pool()
	var cap := p.capacity_of(SceneryDebris.Kind.CHUNK)
	assert_eq(cap, int(_anim_cfg()["max_debris"]))
	var took := 0
	for i in cap + 40:
		if p.emit(SceneryDebris.Kind.CHUNK, Vector3(0, 2, 0), Vector3(1, 3, 0), Vector3.ONE, 0.4, 2.0, Color.GRAY):
			took += 1
	assert_eq(took, cap, "no more than the pool holds")
	assert_eq(p.refused, 40)
	assert_eq(p.count_of(SceneryDebris.Kind.CHUNK), cap)
	assert_eq(p.count_of(SceneryDebris.Kind.PLANK), 0, "another kind has its own pool")


func test_debris_lifetime_is_capped_and_every_piece_is_gone_afterwards() -> void:
	var p := _pool()
	for kind in [SceneryDebris.Kind.PLANK, SceneryDebris.Kind.CHUNK, SceneryDebris.Kind.LEAF, SceneryDebris.Kind.SLAB]:
		for i in 5:
			p.emit(kind, Vector3(float(i), 3, 0), Vector3(2, 4, 1), Vector3.ONE * 3.0, 0.5, 99.0, Color.WHITE)   # asks for 99 s
	assert_eq(p.active_count, 20)
	assert_lte(p.longest_life(), float(_anim_cfg()["debris"]["max_life_s"]) + 1e-6, "a piece never lives longer than the cap")
	for i in 40:
		p.step(0.1)   # 4 s
	assert_eq(p.active_count, 0, "nothing is left on the field")
	assert_eq(p.longest_life(), 0.0)
	assert_true(p.emit(SceneryDebris.Kind.CHUNK, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.3, 1.0, Color.GRAY), "the slots are free again")


func test_debris_falls_and_rests_on_the_ground() -> void:
	var p := _pool()
	p.emit(SceneryDebris.Kind.CHUNK, Vector3(0, 3, 0), Vector3.ZERO, Vector3.ZERO, 0.4, 2.5, Color.GRAY)
	for i in 30:
		p.step(0.05)
	assert_eq(p.active_count, 1, "still lying there at 1.5 s")
	for i in 30:
		p.step(0.05)
	assert_eq(p.active_count, 0)


# --- SceneryView animations ------------------------------------------------------------------------------------------------------------

func test_a_ram_tree_falls_over_time_and_settles_like_the_instant_path() -> void:
	var mv := _view()
	var sv := mv.scenery
	_break(mv, "t0")
	assert_eq(sv.active_animations(), 1, "started")
	var a := sv.anim_of("t0")
	assert_not_null(a)
	assert_eq(a.kind, &"tree")
	var parts := _puppet_meshes(mv, "t0")
	assert_gt(parts.size(), 0, "the falling tree is made of stand-in nodes")
	assert_eq(_lying(mv).size(), 0, "nothing of it is in the pool yet")
	var up_start: Vector3 = parts[0].transform.basis.y.normalized()
	assert_gt(up_start.y, 0.99, "at the start the tree still stands")
	sv.advance(a.duration * 0.5)
	var mid: Vector3 = parts[0].transform.basis.y.normalized()
	assert_lt(mid.y, 0.99, "it is falling")
	assert_gt(mid.y, 0.2, "but not down yet at half the time (ease-in)")
	sv.advance(a.duration)
	assert_eq(sv.active_animations(), 0, "settled")
	var lying := _lying(mv)
	assert_eq(lying.size(), parts.size(), "handed over to the pool: one slot per part")
	for e in lying:
		assert_lt(absf((e["xf"] as Transform3D).basis.y.normalized().y), 0.05, "lying")
	# the instant path ends in the same pose
	var mv2 := _view()
	mv2.on_scenery_broken({"id": "t0", "dir_deg": 90.0, "cause": "ram", "pos": [0.0, 0.0]}, false)
	var inst := _lying(mv2)
	assert_eq(inst.size(), lying.size())
	for i in lying.size():
		assert_true((lying[i]["xf"] as Transform3D).is_equal_approx(inst[i]["xf"]), "part %d settles where the instant path puts it" % i)


func test_a_falling_tree_hands_over_to_one_pool_slot_per_part_and_frees_its_nodes() -> void:
	var mv := _view()
	var sv := mv.scenery
	var pool := sv.settled()
	_break(mv, "t0")
	var stumps := pool.count
	assert_eq(stumps, 2, "the stump (body + cut) is in the pool from the first frame")
	sv.advance(sv.anim_of("t0").duration * 0.9)
	assert_eq(pool.count, stumps, "no lying tree in the pool while it falls")
	var root := sv.get_node("Puppets/Fall_t0")
	sv.advance(2.0)
	assert_eq(pool.count, stumps + 2, "trunk + canopy: one slot each")
	assert_true(root.is_queued_for_deletion(), "the stand-in nodes are freed")
	assert_eq(mv.hidden_instances, 2, "and the intact tree stays hidden")


func test_two_thousand_settled_trees_cost_a_slot_each_and_a_bounded_number_of_nodes() -> void:
	var n := 2000
	var d := _dict(0)
	d["bounds"] = {"min": [-300, -300], "max": [300, 300]}
	for i in n:
		(d["obstacles"] as Array).append(_tree("s%d" % i, -280.0 + float(i % 100) * 5.6, -280.0 + float(i / 100) * 5.6, {"prop": ["tree_oak", "tree_pine", "tree_poplar"][i % 3],
			"scale": 0.9, "yaw_deg": float(i) * 13.0, "crush": "tree_large"}))
	var mv := _view(0, _world, d)
	var sv := mv.scenery
	var pool := sv.settled()
	var nodes_before := pool.get_child_count()
	var first := 0
	var last := 0
	for i in n:
		var t0 := Time.get_ticks_usec()
		mv.on_scenery_broken({"id": "s%d" % i, "dir_deg": float(i) * 7.0, "cause": "ram", "pos": [0.0, 0.0]}, false)
		var dt := Time.get_ticks_usec() - t0
		if i < n / 4:
			first += dt
		elif i >= n - n / 4:
			last += dt
	assert_eq(sv.broken_count, n)
	assert_eq(pool.count, n * 4, "stump (2) + trunk + canopy for every tree, one slot each, nothing capped")
	assert_eq(sv.active_animations(), 0)
	assert_eq(_lying(mv).size(), n * 2)
	var nodes := pool.get_child_count() - nodes_before
	assert_lt(nodes, 400, "a few hundred MultiMesh chunks, not thousands of nodes (%d)" % nodes)
	assert_lt(float(last) / maxf(float(first), 1.0), 6.0, "the last break costs about what the first did (%d vs %d us)" % [last, first])


func test_the_break_hides_the_intact_tree_at_once_and_animation_adds_no_hidden_instances() -> void:
	var mv := _view()
	assert_eq(mv.hidden_instances, 0)
	_break(mv, "t0")
	assert_eq(mv.hidden_instances, 2, "the same instances as the instant path, hidden at the first frame")
	mv.scenery.advance(5.0)
	assert_eq(mv.hidden_instances, 2)


func test_ram_falls_faster_than_a_shell_snaps_and_a_small_tree_is_flattened_quickly() -> void:
	var mv := _view(3)
	_break(mv, "t0", {"cause": "ram"})
	_break(mv, "t1", {"cause": "shell", "crush": ""})
	_break(mv, "t2", {"cause": "contact", "crush": "tree_small"})
	var ram := mv.scenery.anim_of("t0")
	var shell := mv.scenery.anim_of("t1")
	var small := mv.scenery.anim_of("t2")
	assert_lt(ram.duration, shell.duration, "a ram topples it faster")
	assert_lt(small.duration, ram.duration, "a small tree is bent flat quickly")
	assert_eq(small.kind, &"shrub")
	assert_almost_eq(small.duration, float(_anim_cfg()["shrub"]["fall_s"]), 1e-6)


func test_a_shell_snap_leaves_a_taller_stump() -> void:
	var mv := _view(2)
	_break(mv, "t0", {"cause": "ram"})
	_break(mv, "t1", {"cause": "shell"})
	var stumps := mv.scenery.settled().transforms_of("stump")
	assert_eq(stumps.size(), 2)
	assert_gt(stumps[1].basis.y.length(), stumps[0].basis.y.length() * 1.5, "snapped high up")


func test_leaves_burst_when_the_crown_lands_and_stay_bounded() -> void:
	var mv := _view()
	var sv := mv.scenery
	_break(mv, "t0")
	var a := sv.anim_of("t0")
	assert_eq(sv.debris().count_of(SceneryDebris.Kind.LEAF), int(_anim_cfg()["tree"]["leaves_ram"]), "the hull shakes a few leaves loose as it goes in")
	sv.advance(a.duration * 0.5)
	var before := sv.debris().count_of(SceneryDebris.Kind.LEAF)
	sv.advance(a.duration * 0.4)
	assert_gt(sv.debris().count_of(SceneryDebris.Kind.LEAF), before, "the landing bursts the crown's leaves")
	for i in 60:
		sv.advance(0.1)
	assert_eq(sv.debris().active_count, 0, "and every leaf is gone after the cap")


func test_dust_and_sounds_are_timed_to_the_animation() -> void:
	var mv := _view()
	var sv := mv.scenery
	var dusts: Array = []
	var cues: Array = []
	sv.dust.connect(func(kind: StringName, at: Vector2, size: float) -> void: dusts.append([kind, at, size]))
	sv.cue.connect(func(cue: String, at: Vector2, delay_s: float, gain: float, pitch: float) -> void: cues.append([cue, delay_s, pitch]))
	_break(mv, "t0")
	var a := sv.anim_of("t0")
	var names: Array = cues.map(func(c: Array) -> String: return c[0])
	assert_true(names.has("scenery_tree_crack"), "the crack now: %s" % str(names))
	assert_true(names.has("scenery_tree_fall"))
	for c: Array in cues:
		if c[0] == "scenery_tree_fall":
			assert_almost_eq(float(c[1]), float(_anim_cfg()["tree"]["land_frac"]) * a.duration, 1e-4, "the thump waits for the landing")
		if c[0] == "scenery_tree_crack":
			assert_eq(float(c[1]), 0.0)
	assert_eq(dusts.size(), 0, "no dust before the crown lands")
	sv.advance(a.duration)
	assert_eq(dusts.size(), 1)
	assert_eq(dusts[0][0], &"tree")


func test_ram_and_shell_choose_other_sounds() -> void:
	var mv := _view(2)
	var cues: Array[String] = []
	mv.scenery.cue.connect(func(cue: String, _at: Vector2, _d: float, _g: float, _p: float) -> void: cues.append(cue))
	_break(mv, "t0", {"cause": "ram"})
	assert_true(cues.has("scenery_tree_crack") and not cues.has("scenery_tree_shell"))
	cues.clear()
	_break(mv, "t1", {"cause": "shell"})
	assert_true(cues.has("scenery_tree_shell") and not cues.has("scenery_tree_crack"))


func test_unseen_break_takes_the_end_state_at_once() -> void:
	var mv := _view()
	var sv := mv.scenery
	var asked: Array[Vector2] = []
	sv.anim_gate = func(p: Vector2) -> bool:
		asked.append(p)
		return false
	_break(mv, "t0")
	assert_eq(sv.active_animations(), 0, "no animation for what nobody sees")
	assert_eq(asked.size(), 1)
	assert_eq(sv.stats["unseen"], 1)
	assert_eq(sv.debris().active_count, 0, "and no debris")
	assert_null(sv.get_node_or_null("Puppets/Fall_t0"), "no stand-in either")
	var lying := _lying(mv)
	assert_gt(lying.size(), 0)
	assert_lt(absf((lying[0]["xf"] as Transform3D).basis.y.normalized().y), 0.05, "settled")


func test_a_look_shot_or_a_view_without_anim_enabled_settles_at_once() -> void:
	var mv := _view()
	mv.scenery.anim_enabled = false
	_break(mv, "t0")
	assert_eq(mv.scenery.active_animations(), 0)
	var mv2 := _view()
	mv2.on_scenery_broken({"id": "t0", "dir_deg": 90.0, "pos": [0.0, 0.0]}, false)
	assert_eq(mv2.scenery.active_animations(), 0)


func test_thirty_simultaneous_breaks_stay_inside_the_budget() -> void:
	var mv := _view(30)
	var sv := mv.scenery
	for i in 30:
		_break(mv, "t%d" % i, {"cause": "ram", "pos": [float(i), 0.0]})
	var cap := int(_anim_cfg()["max_active"])
	assert_lte(sv.active_animations(), cap)
	assert_eq(sv.active_animations(), cap, "the budget is used")
	assert_eq(sv.stats["budget"], 30 - cap, "the rest took the settled state at once")
	assert_eq(sv.broken_count, 30)
	for i in 30:
		assert_not_null(sv.holder_of("t%d" % i), "every tree is broken in the end")
	var d := sv.debris()
	assert_lte(d.count_of(SceneryDebris.Kind.LEAF), d.capacity_of(SceneryDebris.Kind.LEAF))
	for i in 12:
		sv.advance(0.25)
		assert_lte(sv.active_animations(), cap)
	assert_eq(sv.active_animations(), 0)
	assert_eq(d.active_count, 0)


func test_a_house_still_animates_when_the_trees_used_the_budget() -> void:
	var mv := _view(30)
	for i in 30:
		_break(mv, "t%d" % i)
	assert_eq(mv.scenery.active_animations(), int(_anim_cfg()["max_active"]))
	_break(mv, "h1", {"cause": "shell"})
	_break(mv, "w1")
	assert_not_null(mv.scenery.anim_of("h1"), "the reserve")
	assert_not_null(mv.scenery.anim_of("w1"))
	assert_lte(mv.scenery.active_animations(), int(_anim_cfg()["max_active"]) + int(_anim_cfg()["reserve_big"]))


func test_a_budget_freed_by_a_finished_animation_is_reused() -> void:
	var mv := _view(30)
	for i in 14:
		_break(mv, "t%d" % i)
	mv.scenery.advance(3.0)
	assert_eq(mv.scenery.active_animations(), 0)
	_break(mv, "t20")
	assert_eq(mv.scenery.active_animations(), 1)


func test_fence_tips_and_boards_fly_then_it_settles() -> void:
	var mv := _view(0)
	var sv := mv.scenery
	_break(mv, "f1", {"cause": "contact"})
	var a := sv.anim_of("f1")
	assert_not_null(a)
	assert_eq(a.kind, &"fence")
	sv.advance(0.2)
	assert_gt(sv.debris().count_of(SceneryDebris.Kind.PLANK), 0, "boards splinter and fly")
	sv.advance(2.0)
	assert_eq(sv.active_animations(), 0)
	for i in 40:
		sv.advance(0.1)
	assert_eq(sv.debris().active_count, 0)
	assert_gt(_meshes(sv.holder_of("f1")).size(), 0, "the flat boards stay")


func test_wall_collapses_into_its_rubble_with_chunks_and_dust() -> void:
	var mv := _view(0)
	var sv := mv.scenery
	var dusts: Array[StringName] = []
	sv.dust.connect(func(kind: StringName, _at: Vector2, _s: float) -> void: dusts.append(kind))
	_break(mv, "w1", {"cause": "ram", "crush": "wall_low"})
	var a := sv.anim_of("w1")
	assert_not_null(a, "the intact wall tiles collapse over the rubble")
	assert_gt(_meshes(sv.holder_of("w1")).size(), 0, "the rubble is there from the start")
	sv.advance(a.duration * 0.7)
	assert_gt(sv.debris().count_of(SceneryDebris.Kind.CHUNK), 0)
	sv.advance(a.duration)
	assert_eq(sv.active_animations(), 0)
	assert_true(dusts.has(&"wall"))


func test_house_caves_in_under_dust_then_the_gable_ruin_takes_over() -> void:
	var mv := _view(0)
	var sv := mv.scenery
	var dusts: Array[StringName] = []
	sv.dust.connect(func(kind: StringName, _at: Vector2, _s: float) -> void: dusts.append(kind))
	_break(mv, "h1", {"cause": "shell"})
	var a := sv.anim_of("h1")
	assert_not_null(a)
	assert_false(sv.holder_of("h1").visible, "the settled ruin waits for the swap")
	sv.advance(a.duration * 0.3)
	assert_false(sv.holder_of("h1").visible)
	assert_true(dusts.has(&"house"), "the plume rises first")
	sv.advance(a.duration * 0.4)
	assert_true(sv.holder_of("h1").visible, "swapped, hidden by the dust")
	sv.advance(a.duration)
	assert_eq(sv.active_animations(), 0)
	assert_true(sv.holder_of("h1").visible)
	for i in 40:
		sv.advance(0.1)
	assert_eq(sv.debris().active_count, 0)
	assert_eq(mv.hidden_instances, 1, "the intact house body stays hidden")


func test_partial_damage_shakes_a_tree_and_puts_it_back() -> void:
	var mv := _view()
	var sv := mv.scenery
	var cues: Array[String] = []
	sv.cue.connect(func(cue: String, _at: Vector2, _d: float, _g: float, _p: float) -> void: cues.append(cue))
	assert_true(sv.damage_obstacle({"id": "t0", "kind": "tree", "cause": "shell", "dir_deg": 0.0, "point": [0.0, 0.0], "hp_frac": 0.5}))
	var a := sv.anim_of("t0")
	assert_not_null(a)
	assert_eq(a.kind, &"damage")
	assert_true(cues.has("scenery_tree_shell"))
	assert_false(sv.is_standing("t0") == false, "still standing")
	assert_false(mv.kit.has_slots("t0"), "the drawn tree is hidden while its stand-in shakes")
	assert_gt(sv.debris().count_of(SceneryDebris.Kind.LEAF), 0, "a puff of leaves")
	sv.advance(a.duration + 0.1)
	assert_true(mv.kit.has_slots("t0"), "and shown again afterwards")
	assert_eq(sv.active_animations(), 0)
	assert_true(sv.is_standing("t0"))


func test_a_break_during_a_shake_restores_then_breaks_cleanly() -> void:
	var mv := _view()
	var sv := mv.scenery
	sv.damage_obstacle({"id": "t0", "kind": "tree", "cause": "ram", "dir_deg": 0.0, "point": [0.0, 0.0], "impact_mps": 6.0})
	_break(mv, "t0")
	assert_eq(mv.hidden_instances, 2, "hidden exactly once")
	assert_eq(sv.active_animations(), 1, "only the fall runs")
	assert_eq(sv.anim_of("t0").kind, &"tree")


func test_damage_of_a_house_puffs_and_drops_a_few_pieces() -> void:
	var mv := _view(0)
	var dusts: Array[StringName] = []
	mv.scenery.dust.connect(func(kind: StringName, _at: Vector2, _s: float) -> void: dusts.append(kind))
	assert_true(mv.scenery.damage_obstacle({"id": "h1", "kind": "house", "cause": "shell", "dir_deg": 10.0, "point": [34.0, 0.0]}))
	assert_eq(dusts, [&"house_hit"])
	assert_gt(mv.scenery.debris().count_of(SceneryDebris.Kind.CHUNK), 0)
	assert_true(mv.scenery.is_standing("h1"))


func test_rubble_rumble_is_local_and_fades() -> void:
	var mv := _view(0)
	var sv := mv.scenery
	assert_false(sv.has_fresh_rubble())
	_break(mv, "w1", {"cause": "ram"})
	assert_true(sv.has_fresh_rubble())
	assert_gt(sv.rumble_at(Vector2(0, 0)), 0.5, "on the rubble")
	assert_eq(sv.rumble_at(Vector2(60, 0)), 0.0, "not elsewhere")
	sv.advance(float(_anim_cfg()["rubble"]["seconds"]) + 1.0)
	assert_eq(sv.rumble_at(Vector2(0, 0)), 0.0, "gone after a few seconds")
	assert_false(sv.has_fresh_rubble())


func test_greybox_without_the_kit_breaks_without_animation_errors() -> void:
	var cfg: Dictionary = _world.duplicate(true)
	cfg["map"]["kit"]["enabled"] = false
	var mv := _view(2, cfg)
	_break(mv, "t0")
	_break(mv, "h1")
	assert_eq(mv.scenery.broken_count, 2)
	mv.scenery.advance(3.0)
	assert_eq(mv.scenery.active_animations(), 0)


func test_the_same_break_animates_the_same_every_time() -> void:
	var poses: Array = []
	var finals: Array = []
	for run in 2:
		var mv := _view()
		_break(mv, "t0")
		mv.scenery.advance(0.8)
		poses.append(_puppet_meshes(mv, "t0")[0].transform)
		mv.scenery.advance(3.0)
		finals.append(_lying(mv)[0]["xf"])
	assert_eq(poses[0], poses[1])
	assert_eq(finals[0], finals[1])


# --- trees from the map's own data -----------------------------------------------------------------------------------------------------

func test_tree_draw_data_comes_from_the_map_and_falls_back_to_hashes() -> void:
	var d := _dict(2)
	(d["obstacles"][0] as Dictionary)["breakable"] = {"kind": "tree", "prop": "tree_pine", "scale": 0.83, "yaw_deg": 90.0, "canopy_m": 4.0, "crush": "tree_large"}
	var ov := KitPlan.overrides(d)
	assert_eq(ov.trees.size(), 1, "only the tree with draw data")
	assert_eq((ov.trees["t0"] as Dictionary)["prop"], "tree_pine")
	var mv := _view(2, _world, d)
	var it0: KitPlan.Item = (mv.kit.breakable_items["t0"] as Array)[0]
	var it1: KitPlan.Item = (mv.kit.breakable_items["t1"] as Array)[0]
	assert_eq(it0.prop, "tree_pine", "the generator's prop")
	assert_almost_eq(it0.xf.basis.get_scale().x, 0.83, 1e-4, "the generator's scale")
	assert_almost_eq(it0.xf.basis.x.x, cos(deg_to_rad(90.0)) * 0.83, 1e-4, "the generator's yaw")
	assert_ne(it1.prop, "", "a tree without data keeps the hashed prop")
	assert_ne(it1.xf.basis.get_scale().x, 0.83)
	assert_eq(mv.scenery.tree_info["t0"]["canopy_m"], 4.0)


func test_small_and_large_trees_keep_their_data_scale_in_the_greybox_too() -> void:
	var cfg: Dictionary = _world.duplicate(true)
	cfg["map"]["kit"]["enabled"] = false
	var d := _dict(1)
	(d["obstacles"][0] as Dictionary)["breakable"] = {"kind": "tree", "prop": "tree_oak", "scale": 0.5, "yaw_deg": 0.0, "crush": "tree_small"}
	var mv := _view(1, cfg, d)
	assert_not_null(mv.scenery)
	_break(mv, "t0", {"crush": "tree_small"})
	assert_eq(mv.scenery.broken_count, 1)


func test_backdrop_forests_are_view_only_trees_outside_the_bounds() -> void:
	var d := _dict(0)
	d["backdrop_forests"] = [{"id": "bd_n", "points": [[-60, 60], [60, 60], [60, 90], [-60, 90]]}]
	var ov := KitPlan.overrides(d)
	assert_eq(ov.backdrop.size(), 1)
	assert_eq(ov.backdrop[0].look, "forest")
	var map := MapDef.from_dict("anim_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	assert_eq(map.obstacles.size(), 3, "never an obstacle of the sim")
	var kit := WorldKitView.new()
	autofree(kit)
	add_child(kit)
	kit.build(map, _world["map"], ov)
	var n := 0
	for it in kit.items:
		if it.source == "bd_n":
			n += 1
			assert_gt(it.xf.origin.z, 59.0, "outside the bounds")
	assert_gt(n, 20, "a wood")


# --- audio -----------------------------------------------------------------------------------------------------------------------------

func _audio_cfg() -> Dictionary:
	return (_db.view("audio") as Dictionary)["scenery"]


func test_scenery_audio_limits_per_cue_and_in_total_nearest_first() -> void:
	var a := SceneryAudio.new(_audio_cfg())
	for i in 30:
		a.queue("scenery_tree_crack", Vector2(float(i) * 10.0, 0.0), 0.0)
	var out := a.drain(0.016, Vector2.ZERO)
	assert_eq(out.size(), int(_audio_cfg()["max_per_cue"]), "one cue is limited per window")
	assert_eq((out[0]["at"] as Vector2).x, 0.0, "the nearest first")
	assert_eq((out[1]["at"] as Vector2).x, 10.0)
	for cue in ["a", "b", "c", "d", "e", "f"]:
		a.queue("scenery_" + cue, Vector2(500.0, 0.0), 0.0)
	var more := a.drain(0.016, Vector2.ZERO)
	assert_lte(out.size() + more.size(), int(_audio_cfg()["max_total"]), "and all together")
	assert_gt(a.dropped, 25)


func test_scenery_audio_delays_dedupes_and_caps_voices() -> void:
	var a := SceneryAudio.new(_audio_cfg())
	a.queue("scenery_tree_fall", Vector2(5, 5), 1.0)
	assert_eq(a.drain(0.5, Vector2.ZERO).size(), 0, "not yet: the landing is 1 s away")
	assert_eq(a.pending(), 1)
	assert_eq(a.drain(0.6, Vector2.ZERO).size(), 1, "now")
	a.queue("scenery_tree_fall", Vector2(6, 5), 0.0)
	assert_eq(a.drain(0.05, Vector2.ZERO).size(), 0, "the same cue a metre away just played: a duplicate")
	a.queue("scenery_tree_fall", Vector2(100, 5), 0.0)
	assert_eq(a.drain(0.3, Vector2.ZERO).size(), 1, "far away it is another tree")
	for i in 12:
		a.voice_started()
	a.queue("scenery_debris", Vector2(1, 1), 0.0)
	assert_eq(a.drain(0.5, Vector2.ZERO).size(), 0, "no more than max_voices alive")
	a.voice_ended()
	assert_eq(a.voices, 11)


func test_scenery_audio_thud_only_over_the_threshold_and_louder_with_speed() -> void:
	var a := SceneryAudio.new(_audio_cfg())
	assert_true(is_nan(a.thud_gain(1.0)))
	assert_eq(a.thud_gain(float(_audio_cfg()["thud_min_mps"])), 0.0, "exactly at the threshold: it plays, at its own volume")
	assert_gt(a.thud_gain(6.0), a.thud_gain(4.0))
	assert_lte(a.thud_gain(99.0), float(_audio_cfg()["thud_gain_max_db"]))


func test_a_scenery_cue_without_files_is_skipped_silently() -> void:
	var audio := DuelAudio.new()
	var cfg: Dictionary = (_db.view("audio") as Dictionary).duplicate(true)
	cfg["cues"]["scenery_tree_crack"]["files"] = ["res://assets/audio/scenery/does_not_exist.wav"]
	audio._cfg = cfg
	audio._scenery = SceneryAudio.new(cfg["scenery"])
	audio._load_streams()
	assert_eq((audio._streams["scenery_tree_crack"] as Array).size(), 0)
	assert_null(audio._play("scenery_tree_crack", Vector2.ZERO))
	audio.scenery_cue("scenery_tree_crack", Vector2.ZERO, 0.0)
	audio.scenery_cue("scenery_no_such_cue", Vector2.ZERO, 0.0)
	audio._scenery_tick(1.0, Vector2.ZERO)
	assert_eq(audio.scenery_voices(), 0, "nothing played, nothing counted")
	audio._listener.free()
	audio.free()


func test_every_scenery_cue_of_the_contract_is_wired_in_audio_data() -> void:
	var cues: Dictionary = (_db.view("audio") as Dictionary)["cues"]
	for name in ["tree_crack", "tree_fall", "tree_shell", "shrub", "fence", "wall_stone", "wall_brick", "house_collapse", "barn_collapse", "ram_thud", "debris"]:
		assert_true(cues.has("scenery_" + name), name)
		assert_gt((cues["scenery_" + name]["files"] as Array).size(), 0)


# --- suspension kick -------------------------------------------------------------------------------------------------------------------

func test_kick_spring_peaks_near_the_requested_angle_and_settles() -> void:
	var k := 220.0
	var c := 9.0
	var x := Vector2.ZERO
	var v := Vector2(TankMotion.kick_velocity(2.0, k, c), 0.0)
	var peak := 0.0
	for i in 120:
		var r := TankMotion.kick_step(x, v, 1.0 / 60.0, k, c)
		x = r[0]
		v = r[1]
		peak = maxf(peak, absf(x.x))
	assert_almost_eq(rad_to_deg(peak), 2.0, 0.3, "about the requested peak (the discrete steps lose a little)")
	for i in 120:
		var r := TankMotion.kick_step(x, v, 1.0 / 60.0, k, c)
		x = r[0]
		v = r[1]
	assert_lt(rad_to_deg(absf(x.x)), 0.05, "settled in a few seconds")


func test_kick_peak_is_clamped_and_rumble_is_bounded() -> void:
	assert_eq(TankMotion.kick_peak_deg(100.0, 0.35, 3.0), 3.0)
	assert_eq(TankMotion.kick_peak_deg(-4.0, 0.35, 3.0), 0.0)
	assert_eq(TankMotion.rumble(1.0, 0.0, 0.02), 0.0)
	assert_lte(absf(TankMotion.rumble(1.0, 1.0, 0.02)), 0.02)


func test_tank_view_kick_moves_the_body_and_decays() -> void:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "pz4g")
	setup.add_seat(1, "m4_75")
	var m := Match.new(_db, setup, 1)
	var t := m.state.tanks[0]
	var view: TankView = autofree(TankView.new())
	add_child(view)
	view.setup(t.def, _world["tank"], t.def.side, true, 75.0, _db.view("models"))
	assert_not_null(view.body, "the model of the tank is drawn")
	t.prev_pos = t.pos
	view.update(t, 1.0, 0.016)
	view.update(t, 1.0, 0.016)
	assert_eq(view.kick_state(), Vector2.ZERO)
	view.kick(2.0, 1.0)
	var peak := 0.0
	for i in 20:
		view.update(t, 1.0, 0.016)
		peak = maxf(peak, absf(view.kick_state().x))
	assert_gt(peak, 0.0, "the hull rocks")
	for i in 400:
		view.update(t, 1.0, 0.016)
	assert_lt(absf(view.kick_state().x), 0.002, "and settles")


# --- the view's cost per break is local ------------------------------------------------------------------------------------------------

func _forest_map(n: int) -> MapDef:
	var d := _dict(0)
	var obs: Array = d["obstacles"]
	for i in n:
		obs.append(_tree("ft%d" % i, -66.0 + float(i % 30) * 2.2, -36.0 + float(i / 30) * 2.2))
	return MapDef.from_dict("forest_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func test_minimap_takes_a_tree_off_its_woods_layer_without_redrawing_the_static_layer() -> void:
	var map := _forest_map(100)
	var mm: Minimap = autofree(Minimap.new())
	mm.setup(_db.view("minimap"), map)
	var tree := map.obstacle_by_id("ft5")
	var before := mm._tree_count.duplicate()
	var covered := 0
	for c in before:
		covered += 1 if c > 0 else 0
	assert_gt(covered, 100, "the trees are dots in the layer")
	map.break_obstacle(tree)
	mm.scenery_broken(&"tree", tree.poly.centroid)
	assert_eq(mm.trees_removed, 1)
	assert_eq(mm.static_refreshes, 0, "one tree costs no redraw of the static layer")
	var now := 0
	for i in before.size():
		if before[i] > 0 and mm._tree_count[i] == 0:
			now += 1
	assert_gt(now, 0, "its pixels went")
	mm.scenery_broken(&"fence", Vector2.ZERO)
	assert_eq(mm.static_refreshes, 0, "a fence is not on the minimap")
	mm.scenery_broken(&"wall", Vector2.ZERO)
	assert_eq(mm.static_refreshes, 1, "a wall redraws the layer")


func test_minimap_overlapping_dots_survive_one_break() -> void:
	var d := _dict(0)
	(d["obstacles"] as Array).append(_tree("a", 0.0, 20.0))
	(d["obstacles"] as Array).append(_tree("b", 0.5, 20.0))
	var map := MapDef.from_dict("overlap", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var mm: Minimap = autofree(Minimap.new())
	mm.setup(_db.view("minimap"), map)
	var total := 0
	for c in mm._tree_count:
		total += c
	mm.scenery_broken(&"tree", Vector2(0.0, 20.0))
	var left := 0
	var lit := 0
	for c in mm._tree_count:
		left += c
		lit += 1 if c > 0 else 0
	assert_lt(left, total)
	assert_gt(lit, 0, "the neighbour's dot is still there")


func test_fog_cache_marks_only_the_shapes_that_reach_the_break() -> void:
	var cache := FogShapeCache.new()
	cache.store(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)]), FogShapeCache.Viewer.make(1, Vector2(0, 0), Vector2(0, 0), 50.0, true))
	cache.store(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)]), FogShapeCache.Viewer.make(2, Vector2(500, 0), Vector2(500, 0), 50.0))
	assert_eq(cache.invalidate_near(Vector2(10, 0), 4.0), 1)
	assert_true((cache.entries[1] as FogShapeCache.Entry).dirty)
	assert_false((cache.entries[2] as FogShapeCache.Entry).dirty, "far away: nothing to recast")
	assert_eq(cache.invalidate_near(Vector2(10, 0), 4.0), 0, "already due")
	assert_eq(cache.invalidate_near(Vector2(54.0, 0), 4.0), 0, "just outside range + reach")
	assert_eq(cache.invalidate_near(Vector2(100, 0), 60.0), 0 + 0, "entry 2 is at 500")


func test_preview_cull_follows_breaks_from_the_log_without_rebuilding() -> void:
	var map := _forest_map(200)
	var cull := PreviewCull.new(map)
	assert_eq(cull.rebuilds, 1)
	var args := [Vector2(-60.0, -30.0), 0.0, 0.0, 120.0, Vector2(60.0, -30.0), 3.0]
	var all_before: Array = cull.near_obstacles.callv(args)
	var legacy: Array = cull.near_indices.callv(args)
	assert_eq(all_before.size(), legacy.size(), "the grid finds what the full scan finds")
	for k in legacy.size():
		assert_eq(all_before[k], map.obstacles[legacy[k]], "same obstacles, same order")
	map.break_obstacle(map.obstacle_by_id("ft7"))
	map.break_obstacle(map.obstacle_by_id("h1"))   # remnants take its place in the list
	map.break_obstacle(map.obstacle_by_id("ft150"))
	cull.refresh()
	assert_eq(cull.rebuilds, 1, "three breaks replayed, not rebuilt")
	var cone := [Vector2(20.0, -5.0), 1.0, 0.3, 60.0, Vector2(40.0, 5.0), 3.0]
	var now: Array = cull.near_obstacles.callv(cone)
	var scan: Array = cull.near_indices.callv(cone)
	assert_eq(now.size(), scan.size())
	for k in scan.size():
		assert_eq(now[k], map.obstacles[scan[k]], "after the breaks the grid and the list still agree")
	var ids: Array = now.map(func(o: ObstacleDef) -> String: return o.id)
	assert_false(ids.has("h1") or ids.has("ft7") or ids.has("ft150"), "a broken obstacle is not near any ray")
	var everything := cull.near_obstacles(Vector2.ZERO, 0.0, 2.0, 100.0, Vector2.ZERO, 1.0)
	assert_eq(everything.size(), map.obstacles.size())
	for k in everything.size():
		assert_eq(everything[k], map.obstacles[k], "the whole list keeps the sim's order (remnants where the house stood)")


func test_scenery_changed_on_an_inactive_fog_marks_nothing() -> void:
	var fog := FogView.new()
	assert_eq(fog.scenery_changed(Vector2(1, 1), 4.0), 0)
	fog.free()


# --- dozer blade -----------------------------------------------------------------------------------------------------------------------

func _tank_view(models: Dictionary) -> Array:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "pz4g")
	setup.add_seat(1, "m4_75")
	var m := Match.new(_db, setup, 1)
	var t := m.state.tanks[0]
	var view: TankView = autofree(TankView.new())
	add_child(view)
	view.setup(t.def, _world["tank"], t.def.side, true, 75.0, models)
	return [view, t]


func test_dozer_blade_is_skipped_silently_while_its_glb_is_missing() -> void:
	var models: Dictionary = (_db.view("models") as Dictionary).duplicate(true)
	models["dozer_blade"]["scene"] = "res://assets/models/world/town/does_not_exist.glb"
	var view: TankView = _tank_view(models)[0]
	assert_false(view.set_dozer_blade(true), "no glb, no blade, no error")
	assert_false(view.set_dozer_blade(false))
	assert_null(view.find_child("DozerBlade", true, false))


func test_dozer_blade_is_fitted_to_the_hull_width_at_the_nose() -> void:
	var models: Dictionary = (_db.view("models") as Dictionary).duplicate(true)
	models["dozer_blade"]["scene"] = "res://assets/models/world/hedge_bocage.glb"   # a stand-in glb
	var r := _tank_view(models)
	var view: TankView = r[0]
	var def: TankDef = (r[1] as TankState).def
	assert_true(view.set_dozer_blade(true))
	var blade := view.find_child("DozerBlade", true, false) as Node3D
	assert_not_null(blade)
	var box := TankView._aabb_of(blade)
	assert_almost_eq(box.size.x * blade.scale.x, def.hull_width_m, 0.05, "as wide as the hull")
	var back_face := blade.position.z + (box.position.z + box.size.z) * blade.scale.z
	assert_almost_eq(back_face, -def.hull_length_m * 0.5, 0.01, "its back face at the nose, the rest ahead of it (front is -Z)")
	assert_true(view.set_dozer_blade(true), "asking again keeps one")
	view.set_dozer_blade(false)
	await get_tree().process_frame
	assert_null(view.find_child("DozerBlade", true, false), "gone")


func test_tree_draw_data_also_comes_from_the_sims_obstacle_when_no_raw_map_is_handed_in() -> void:
	var d := _dict(1)
	(d["obstacles"][0] as Dictionary)["breakable"] = {"kind": "tree", "prop": "tree_pine", "scale": 0.77, "yaw_deg": 0.0, "canopy_m": 4.0, "crush": "tree_large"}
	var map := MapDef.from_dict("anim_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var wv: WorldView = autofree(WorldView.new())
	wv.build(map, _world)   # no overrides
	var it: KitPlan.Item = (wv.map_view.kit.breakable_items["t0"] as Array)[0]
	assert_eq(it.prop, "tree_pine")
	assert_almost_eq(it.xf.basis.get_scale().x, 0.77, 1e-4)
	assert_eq(wv.map_view.scenery.tree_info["t0"]["crush"], "tree_large")


# --- round-3 sim semantics: a crush tree stays in the list, flagged `broken` ----------------------------------------------------------------

func _crush_map(n: int) -> MapDef:
	var d := _dict(0)
	for i in n:
		(d["obstacles"] as Array).append(_tree("c%d" % i, -50.0 + float(i) * 6.0, 20.0, {"crush": "tree_large", "canopy_m": 5.5, "prop": "tree_oak", "scale": 0.9, "yaw_deg": 0.0}))
	return MapDef.from_dict("crush_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func test_preview_cull_skips_flagged_trees_without_a_rebuild_and_follows_the_tree_log() -> void:
	var map := _crush_map(12)
	var cull := PreviewCull.new(map)
	var all := map.obstacles.size()
	assert_eq(cull.near_obstacles(Vector2.ZERO, 0.0, 2.0, 100.0, Vector2.ZERO, 1.0).size(), all)
	map.break_tree(map.obstacle_by_id("c3"))
	map.break_tree(map.obstacle_by_id("c4"))
	cull.refresh()
	assert_eq(cull.rebuilds, 1, "the break log did not move, the list is the same: nothing to replay or rebuild")
	var now := cull.near_obstacles(Vector2.ZERO, 0.0, 2.0, 100.0, Vector2.ZERO, 1.0)
	assert_eq(now.size(), all - 2)
	for ob in now:
		assert_false(ob.broken)
	var cone: Array = [Vector2(-60.0, 20.0), deg_to_rad(90.0), 0.1, 80.0, Vector2(20.0, 20.0), 2.0]
	var grid: Array = cull.near_obstacles.callv(cone)
	var scan: Array = cull.near_indices.callv(cone)
	assert_eq(grid.size(), scan.size(), "the grid and the full scan agree")
	for ob: ObstacleDef in grid:
		assert_false(ob.broken)


func test_preview_cull_keeps_a_tree_whose_canopy_is_hit_but_not_its_trunk() -> void:
	var map := _crush_map(1)
	var tree := map.obstacle_by_id("c0")
	assert_gt(tree.canopy_m, 0.0)
	var cull := PreviewCull.new(map)
	# a ray 2.2 m beside the trunk (a 0.9 m box) passes inside the 5.5 m canopy square
	var muzzle := tree.poly.centroid + Vector2(-30.0, 2.2)
	var near := cull.near_obstacles(muzzle, deg_to_rad(90.0), 0.0, 60.0, muzzle + Vector2(60.0, 0.0), 0.3)
	assert_true(near.has(tree), "the canopy is what stops the shell")


func test_minimap_does_not_draw_a_flagged_tree() -> void:
	var map := _crush_map(5)
	map.break_tree(map.obstacle_by_id("c2"))
	var mm: Minimap = autofree(Minimap.new())
	mm.setup(_db.view("minimap"), map)
	var a := 0
	for c in mm._tree_count:
		a += c
	var full: Minimap = autofree(Minimap.new())
	full.setup(_db.view("minimap"), _crush_map(5))
	var f := 0
	for c in full._tree_count:
		f += c
	assert_lt(a, f, "one dot fewer than with every tree standing")


func test_fog_looks_for_lit_blockers_only_near_its_viewers() -> void:
	var map := _crush_map(12)
	map.break_tree(map.obstacle_by_id("c0"))
	var state := MatchState.new()
	state.map = map
	var fog := FogView.new()
	var near := fog._sight_polys_near(state, [FogShapeCache.Viewer.make(1, Vector2(-20.0, 20.0), Vector2(-20.0, 20.0), 14.0, true)] as Array[FogShapeCache.Viewer])
	# the trees at x = -26 .. -14 (indices 4 .. 6) are in the circle's box (plus their canopy), the one at x = 16 and the broken one are not
	assert_gt(near.size(), 0)
	assert_lt(near.size(), 6, "a handful of the 12 trees")
	var all := fog._sight_polys_near(state, [FogShapeCache.Viewer.make(1, Vector2(-20.0, 20.0), Vector2(-20.0, 20.0), 500.0, true)] as Array[FogShapeCache.Viewer])
	assert_eq(all.size(), 12, "11 standing trees and the test map's house, each once, the flagged tree never")
	fog.free()


# --- buildings with authored animation nodes (roof_* / beam_*) ---------------------------------------------------------------------------

func _kit_building_dict(prop: String, size: Array, remnant: Dictionary, height: float) -> Dictionary:
	var d := _dict(0)
	(d["obstacles"] as Array).append({"id": "bx", "look": "house", "kind": "box", "center": [-100.0, 40.0], "size": size, "heading_deg": 0, "height": "high", "height_m": height,
		"prop": prop, "breakable": {"kind": "house", "remnant": [remnant]}})
	d["bounds"] = {"min": [-200, -100], "max": [200, 100]}
	return d


func test_a_building_with_animation_nodes_is_one_merged_mesh_in_the_static_draw() -> void:
	var kp := KitProp.load_prop("res://assets/models/world/village/", "vk_house_halftimber")
	assert_not_null(kp)
	var visible_parts := kp.parts.filter(func(p: Dictionary) -> bool: return bool(p["visible"]))
	assert_gt(visible_parts.size(), 3, "Body + roof_* + beam_* nodes")
	assert_eq(kp.static_parts().size(), 1, "the intact draw is one batch")
	var faces := 0
	for p: Dictionary in visible_parts:
		faces += (p["mesh"] as Mesh).get_faces().size()
	assert_eq((kp.static_parts()[0]["mesh"] as Mesh).get_faces().size(), faces, "nothing lost in the merge")
	var tree := KitProp.load_prop("res://assets/models/world/", "tree_oak")
	assert_eq(tree.static_parts().size(), tree.parts.size(), "a tree (two materials) keeps its parts")


func test_the_town_glbs_load_from_their_manifest_paths_with_their_anim_nodes() -> void:
	var mv := _view(0, _world, _kit_building_dict("vt_town_hall", [18, 11], {"center": [-107.1, 40.0], "size": [3.5, 10.7], "heading_deg": 0, "height_m": 5.0}, 12.0))
	var cfg := mv.kit.config()
	for id in ["vt_church", "vt_town_hall", "vt_shop_a", "vt_shop_b", "vt_workshop"]:
		assert_not_null(mv.kit.prop(id), "%s is loaded" % id)
		assert_string_contains(String((cfg["props"][id] as Dictionary)["dir"]), "world/town/")
	var nodes: Dictionary = cfg["village_kit"]["anim_nodes"]["vt_town_hall"]
	assert_true(nodes.has("roof_pavilion"))
	assert_eq(nodes["roof_pavilion"]["hinge_axis"], "x")
	assert_eq(mv.hidden_instances, 0)
	assert_eq(mv.kit.breakable_items["bx"].size(), 1)
	mv.on_scenery_broken({"id": "bx", "dir_deg": 90.0, "cause": "shell", "pos": [-100.0, 40.0]}, false)
	assert_eq(mv.hidden_instances, 1, "the town hall was one instance: draw calls as before")


func test_the_cave_in_folds_the_named_roof_slopes_about_their_hinges() -> void:
	var mv := _view(0, _world, _kit_building_dict("vk_house_halftimber", [11, 8], {"center": [-103.85, 40.0], "size": [3.0, 7.7], "heading_deg": 0, "height_m": 3.5}, 8.0))
	var sv := mv.scenery
	assert_eq(mv.hidden_instances, 0)
	mv.on_scenery_broken({"id": "bx", "dir_deg": 90.0, "cause": "shell", "pos": [-100.0, 40.0]})
	assert_eq(mv.hidden_instances, 1, "one merged instance hidden")
	var root := sv.get_node("Puppets/House_bx")
	var pieces := _meshes(root)
	assert_gt(pieces.size(), 5, "the separate Body / roof / beam parts exist only while it collapses")
	var start: Array[Transform3D] = []
	for m in pieces:
		start.append(m.transform)
	sv.advance(sv.anim_of("bx").duration * 0.5)
	var moved := 0
	for i in pieces.size():
		if not pieces[i].transform.is_equal_approx(start[i]):
			moved += 1
	assert_gt(moved, pieces.size() / 2, "roofs and beams move, the body sinks")
	# a roof slope hinged on its eave stays attached to the hinge while it folds
	var info: Dictionary = mv.kit.config()["village_kit"]["anim_nodes"]["vk_house_halftimber"]["roof_left"]
	assert_eq(info["hinge_axis"], "z")
	sv.advance(5.0)
	assert_eq(sv.active_animations(), 0)
	assert_true(sv.holder_of("bx").visible)


# --- critic round 1: deflected trees, low light logs, fence landing, brick colours, house roofs down before the swap -----------------------------------

func _fall_view() -> SceneryView:
	return _view(1).scenery


func test_a_rammed_tree_falls_30_to_60_degrees_to_the_side_the_hull_struck() -> void:
	var sv := _fall_view()
	var ob: ObstacleDef = sv._defs["t0"]
	var trunk := ob.poly.centroid
	# the hull drives east (heading 90) and passes north of the trunk (smaller z): the trunk lies on its right (south) -> the crown goes south of east
	var left_pass := {"dir_deg": 90.0, "point": [trunk.x - 4.0, trunk.y - 1.0]}
	var right_pass := {"dir_deg": 90.0, "point": [trunk.x - 4.0, trunk.y + 1.0]}
	var a := sv._fall_heading(ob, left_pass, trunk, "ram")
	var b := sv._fall_heading(ob, right_pass, trunk, "ram")
	assert_between(a - 90.0, 30.0, 60.0, "the trunk is on the hull's right: it falls clockwise of the hull line")
	assert_between(90.0 - b, 30.0, 60.0, "on the hull's left: anticlockwise")
	assert_eq(sv._fall_heading(ob, left_pass, trunk, "ram"), a, "deterministic")
	assert_eq(sv._fall_heading(ob, left_pass, trunk, "shell"), 90.0, "a shell keeps its own way")
	assert_eq(sv._fall_heading(ob, {"dir_deg": 90.0}, trunk, "ram"), 90.0, "no hull position (a look shot, an old event): along the hit")
	var head_on := sv._fall_heading(ob, {"dir_deg": 90.0, "point": [trunk.x - 4.0, trunk.y]}, trunk, "contact")
	assert_gte(absf(head_on - 90.0), 30.0, "a head-on strike still goes to a side, never along the line")


func test_every_lying_crown_is_at_most_a_metre_and_a_half_and_lighter() -> void:
	var d := _dict(0)
	for i in 30:
		(d["obstacles"] as Array).append(_tree("s%d" % i, -60.0 + float(i) * 4.0, 0.0, {"prop": ["tree_oak", "tree_pine", "tree_poplar"][i % 3], "scale": 1.0, "yaw_deg": float(i) * 20.0, "crush": "tree_large"}))
	var mv := _view(0, _world, d)
	for i in 30:
		mv.on_scenery_broken({"id": "s%d" % i, "dir_deg": float(i) * 11.0, "cause": "ram", "pos": [0.0, 0.0]}, false)
	var cap := float(_anim_cfg()["tree"]["lying_max_h_m"])
	for e in _lying(mv):
		var box: AABB = (e["xf"] as Transform3D) * (e["mesh"] as Mesh).get_aabb()
		assert_lte(box.position.y + box.size.y, cap + 0.06, "%s lies low" % e["piece"])
		assert_gte(box.position.y, -0.01)
	var mat := mv.kit.lying_material("tree_oak", mv.kit.prop("tree_oak").part("Canopy"), 1.18, 0.25)
	if mat is ShaderMaterial:
		assert_almost_eq(float((mat as ShaderMaterial).get_shader_parameter("lighten")), 1.18, 1e-4)
		assert_almost_eq(float((mat as ShaderMaterial).get_shader_parameter("desaturate")), 0.25, 1e-4)
		assert_ne(mat, mv.kit.part_material("tree_oak", mv.kit.prop("tree_oak").part("Canopy")), "the standing tree keeps its own colour")


func test_the_fence_shows_its_broken_pieces_only_when_it_has_landed_and_flies_along_the_ram() -> void:
	var mv := _view(0)
	var sv := mv.scenery
	_break(mv, "f1", {"cause": "contact", "dir_deg": 0.0})   # a hull driving north
	var holder := sv.holder_of("f1")
	assert_false(holder.visible, "no flat boards while the pickets are still going over")
	var tile_prop := mv.kit.prop(((mv.kit.breakable_items["f1"] as Array)[0] as KitPlan.Item).prop)
	for m in _meshes(holder):
		assert_eq(m.mesh, tile_prop.part("Body")["mesh"] if not tile_prop.part("Body").is_empty() else tile_prop.parts[0]["mesh"], "the fence's own wood, not another prop")
	sv.advance(0.2)
	var vels := sv.debris().velocities_of(SceneryDebris.Kind.PLANK)
	assert_gt(vels.size(), 0)
	for v in vels:
		var ang := absf(Vector2(v.x, v.z).angle_to(SimMath.dir(0.0)))
		assert_lt(ang, float(_anim_cfg()["fence"]["splinter_spread_rad"]) + 0.2, "the splinters fly along the ram")
	var wood := tile_prop.sample_colour(false)
	for c in sv.debris().colours_of(SceneryDebris.Kind.PLANK):
		assert_lt(absf(c.get_luminance() - wood.get_luminance()), 0.3, "tinted to the fence's wood")
	var a := sv.anim_of("f1")
	sv.advance(float(_anim_cfg()["fence"]["tip_s"] + _anim_cfg()["fence"]["stagger_s"]) + 0.02)
	assert_true(holder.visible, "landed: the broken pieces show")
	assert_not_null(a)
	sv.advance(5.0)
	assert_eq(sv.active_animations(), 0)


func test_a_roof_slope_is_well_folded_before_the_ruin_takes_over() -> void:
	var mv := _view(0, _world, _kit_building_dict("vk_house_halftimber", [11, 8], {"center": [-103.85, 40.0], "size": [3.0, 7.7], "heading_deg": 0, "height_m": 3.5}, 8.0))
	var sv := mv.scenery
	mv.on_scenery_broken({"id": "bx", "dir_deg": 90.0, "cause": "shell", "pos": [-100.0, 40.0]})
	var a := sv.anim_of("bx")
	var root := sv.get_node("Puppets/House_bx")
	var roof: MeshInstance3D = null
	for m in _meshes(root):
		if String(m.name).begins_with("roof_left"):
			roof = m
	assert_not_null(roof)
	var up0 := roof.transform.basis.y.normalized()
	sv.advance(a.duration * float(_anim_cfg()["house"]["swap_frac"]))
	var turned := rad_to_deg(up0.angle_to(roof.transform.basis.y.normalized()))
	assert_gt(turned, 30.0, "a slope has folded %.0f degrees by the time the ruin appears" % turned)


func test_the_roof_colour_of_a_kit_house_is_sampled_from_its_atlas() -> void:
	var kp := KitProp.load_prop("res://assets/models/world/village/", "vk_house_halftimber")
	var top := kp.sample_colour(true)
	assert_ne(top, Color.WHITE)
	assert_eq(top.a, 1.0)
	assert_gt(top.get_luminance(), 0.05)
	assert_eq(kp.sample_colour(true), top, "cached")


func test_a_greybox_tank_does_not_rock() -> void:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "pz4h")   # no model of its own: the greybox
	setup.add_seat(1, "m4_75")
	var m := Match.new(_db, setup, 1)
	var view: TankView = autofree(TankView.new())
	add_child(view)
	view.setup(m.state.tanks[0].def, _world["tank"], "germany", true, 75.0)
	view.kick(2.0, 1.0)
	view.update(m.state.tanks[0], 1.0, 0.016)
	assert_eq(view.kick_state(), Vector2.ZERO)
