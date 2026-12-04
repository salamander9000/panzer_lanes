extends GutTest
## The aim line and the reticle readout on wave units and structures through the real HUD path (ADR 0048, points 8 / 10): the HUD's culled preview
## view ([PreviewCull]) must carry the visible units and the structure index, else a pillbox reads as a house that blocks the line (red X, white
## line, no readout) and a wave vehicle is not there at all. Match on lanes_01 (team 0 west), the player's pillbox target is `pillbox_depot_e`
## at (130, -35) (team 1), the shooter stands 20 m west of it facing east (heading 90).

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	var panel: StartPanel = duel._start_panel
	var maps: Array[Dictionary] = duel._maps
	for i in maps.size():
		if maps[i]["id"] == "lanes_01":
			panel._map.select(i)
			panel._map.item_selected.emit(i)
	panel._mode.select(1)
	panel._mode.item_selected.emit(1)
	duel._seed_arg = 3
	duel._on_start_requested("pz4g", "stuart", "hq", "still")
	return duel


## Tank 0 at [param at] facing east, its aim point on [param aim], the sight refreshed, then two frames so the HUD draws.
func _aim(duel: Node, at: Vector2, aim: Vector2) -> void:
	var t: TankState = duel._match.state.tanks[0]
	for u in duel._match.state.units:
		u.reload_left_s = 1.0e9   # nobody shoots back
	t.pos = at
	t.prev_pos = at
	t.heading = deg_to_rad(90.0)
	t.prev_heading = t.heading
	t.turret_yaw = t.heading
	t.prev_turret_yaw = t.heading
	duel._aim_at_arg = aim
	duel._player.aim_point = aim
	duel._sight.refresh(duel._match.state)
	duel._render(0.0, 0.0)
	duel._hud.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame


func test_aiming_along_a_clear_line_at_a_visible_pillbox_predicts_a_structure_hit() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var pill: UnitState = duel._match.state.structure_of_obstacle("pillbox_depot_e")
	assert_not_null(pill)
	assert_ne(pill.team, duel._match.state.tanks[0].team, "an enemy pillbox")
	var got: Array = []
	hud.aimed_target_changed.connect(func(kind: String, id: int) -> void: got.append([kind, id]))
	await _aim(duel, Vector2(110, -35), pill.pos)
	assert_true(duel._sight.unit_shown(pill), "the pillbox is in sight")
	var view := hud._preview_view(duel._match.state.tanks[0], 0.0)
	assert_lte(view.units.size(), hud._team_view(duel._match.state.tanks[0]).units.size(), "the culled view carries the team view's units near the line (a subset)")
	assert_not_null(view.unit(pill.id), "the pillbox on the line is one of them")
	assert_not_null(view.structure_of_obstacle("pillbox_depot_e"), "and its structure index")
	var pv := hud.aim_preview()
	assert_eq(pv["end_kind"], "obstacle", "the line ends on the pillbox's obstacle")
	assert_true(pv["path_blocked"], "the sim's line stops 3 m short of the aim point (its centre): ...")
	assert_false(hud.line_blocked(pv, hud._pv_pred), "... but the HUD does not call a shootable structure a blocker (no red X)")
	assert_true(bool(hud._pv_pred.get("hit", false)), "a prediction: %s" % str(hud._pv_pred))
	assert_eq(hud._pv_pred["kind"], "structure")
	assert_eq(hud.aimed_target(), {"kind": "structure", "id": pill.id})
	assert_eq(got, [["structure", pill.id]], "aimed_target_changed fired once")
	assert_ne(hud._aim_rows[0], "", "the reticle readout is there (the pen row)")


func test_aiming_at_a_visible_wave_vehicle_predicts_a_unit_hit() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var u := EconomyTestUtil.add_unit(duel._match, "m3_halftrack", 1, Vector2(122, -35))
	u.def.speed_mps = 0.0
	u.heading = deg_to_rad(270.0)
	await _aim(duel, Vector2(100, -35), u.pos)
	assert_true(duel._sight.unit_shown(u), "the vehicle is in sight")
	var view := hud._preview_view(duel._match.state.tanks[0], 0.0)
	assert_not_null(view.unit(u.id), "the culled view holds the vehicle")
	assert_eq(hud.aim_preview()["end_kind"], "unit")
	assert_true(bool(hud._pv_pred.get("hit", false)), "a prediction: %s" % str(hud._pv_pred))
	assert_eq(hud.aimed_target(), {"kind": "unit", "id": u.id})
	# the vehicle is destroyed: the line flies on (to the pillbox behind it) and the vehicle is no longer the target
	u.alive = false
	await _aim(duel, Vector2(100, -35), u.pos)
	assert_ne(hud.aimed_target()["kind"], "unit")


func test_the_culled_view_carries_units_and_the_structure_index_and_spread_sampling_agrees_with_the_full_view() -> void:
	var m := EconomyTestUtil.new_match(_db, [[0, "m4_75"], [1, "stuart"]])
	var shooter := m.state.tanks[0]
	SimTestUtil.place(m, 0, Vector2(110, -35), 90.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	var unit := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(125, -37))
	var seen: Array[int] = []
	var full := ShotPreview.view_state(m.state, 0, seen)
	var pill := m.state.structure_of_obstacle("pillbox_depot_e")
	var aim := pill.pos
	var cull := PreviewCull.new(m.state.map)
	var cut := cull.view_for(full, shooter.muzzle(), shooter.turret_yaw, Gun.cone_rad(shooter), shooter.def.gun.max_range_m, aim,
			m.rules.aim_snap_m + 1.0)
	assert_lte(cut.units.size(), full.units.size(), "the culled view carries the units near the line")
	assert_not_null(cut.unit(pill.id), "the pillbox on the line")
	assert_not_null(cut.unit(unit.id), "the visible vehicle")
	assert_not_null(cut.structure_of_obstacle("pillbox_depot_e"))
	var pv_full := ShotPreview.preview(full, shooter, aim, m.rules)
	var pv_cut := ShotPreview.preview(cut, shooter, aim, m.rules)
	assert_eq(pv_cut["end_kind"], pv_full["end_kind"], "the same end with and without the cut")
	assert_eq(pv_cut["end_id"], pv_full["end_id"])
	assert_eq(ShotPreview.predict_any(cut, shooter, pv_cut, m.rules, m.state), ShotPreview.predict_any(full, shooter, pv_full, m.rules, m.state))
	var cfg: Dictionary = _db.view("hud")["spread_preview"]
	var a := SpreadPreview.sample(cut, shooter, pv_cut, m.rules, cfg)
	var b := SpreadPreview.sample(full, shooter, pv_full, m.rules, cfg)
	assert_eq(a["clear"], b["clear"], "the spread sample sees what the full view sees")
	assert_eq(a["status"], b["status"])
