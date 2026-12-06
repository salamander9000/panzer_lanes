extends GutTest
## The view side of artillery mode (design/specs/artillery.md, ADR 0051): the reticle helpers ([ArtyView]), the camera reach while deployed
## ([CameraMath.fit_reach_m], [CameraRig.retarget_sight]), the HUD states of the Deploy ability ([AbilityInfo]), the shop buttons greyed while not
## mobile ([ShopModel.with_refusal]) and the shell tracer's 3D direction ([FxView.tracer_dir]). Real data: the Brummbär on `duel_arena`.

const DEPLOY_TICKS := 90

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _m() -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "brummbaer")
	setup.add_seat(1, "m4_75")
	var m := Match.new(_db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	SimTestUtil.place(m, 1, Vector2(100, 100), 0.0)
	return m


func _press_e(m: Match) -> void:
	var c := TankCommand.make()
	c.ability = "E"
	m.step({0: c})


func _run(m: Match, ticks: int) -> void:
	for i in ticks:
		m.step({0: TankCommand.make()})


# --- ArtyView ---------------------------------------------------------------------------------------------------------

func test_clamp_aim_keeps_the_aim_between_min_and_max_range() -> void:
	var o := Vector2(10, 10)
	assert_eq(ArtyView.clamp_aim(o, Vector2(10, -40), 25.0, 100.0, Vector2.UP), Vector2(10, -40), "inside the ring: unchanged")
	assert_eq(ArtyView.clamp_aim(o, Vector2(10, 0), 25.0, 100.0, Vector2.UP), Vector2(10, -15), "too near: pushed out to the minimum range, same direction")
	assert_eq(ArtyView.clamp_aim(o, Vector2(10, -190), 25.0, 100.0, Vector2.UP), Vector2(10, -90), "too far: pulled in to the maximum range")
	assert_eq(ArtyView.clamp_aim(o, Vector2(10, -15), 25.0, 100.0, Vector2.UP), Vector2(10, -15), "exactly at the minimum: unchanged")


func test_clamp_aim_on_the_origin_uses_the_fallback_direction() -> void:
	var p := ArtyView.clamp_aim(Vector2(5, 5), Vector2(5, 5), 25.0, 100.0, Vector2(1, 0))
	assert_almost_eq(p.x, 30.0, 1e-4)
	assert_almost_eq(p.y, 5.0, 1e-4)


func test_in_reach_includes_both_borders() -> void:
	assert_true(ArtyView.in_reach(25.0, 25.0, 100.0))
	assert_true(ArtyView.in_reach(100.0, 25.0, 100.0))
	assert_false(ArtyView.in_reach(24.9, 25.0, 100.0))
	assert_false(ArtyView.in_reach(100.1, 25.0, 100.0))
	assert_true(ArtyView.in_reach(0.0, 0.0, 40.0), "a gun without a minimum range")


func test_ground_ring_points_lie_on_the_circle() -> void:
	var c := Vector2(3, -4)
	var ring := ArtyView.ground_ring(c, 6.0, 24)
	assert_eq(ring.size(), 24)
	for p in ring:
		assert_almost_eq(p.distance_to(c), 6.0, 1e-4)
	assert_eq(ArtyView.ground_ring(c, 6.0, 1).size(), 3, "at least a triangle")


func test_flight_text_and_landing() -> void:
	assert_eq(ArtyView.flight_text(2.43, "%.1f s"), "2.4 s")
	assert_eq(ArtyView.flight_text(0.0, "%.1f s"), "", "no flight, no text")
	var path: Array[Vector3] = [Vector3(0, 2, 0), Vector3(5, 30, 1), Vector3(12, 0, 3)]
	assert_eq(ArtyView.landing_of(path, Vector2.ZERO), Vector2(12, 3), "the last point of the path, on the ground plane")
	assert_eq(ArtyView.landing_of([] as Array[Vector3], Vector2(7, 7)), Vector2(7, 7), "no path: the fallback")


func test_the_real_deployed_gun_gives_the_reticle_its_numbers() -> void:
	var m := _m()
	_press_e(m)
	_run(m, DEPLOY_TICKS)
	var t := m.state.tanks[0]
	assert_true(Abilities.is_deployed(t))
	var g := t.def.gun
	assert_true(g.is_ground_aimed())
	assert_gt(g.min_range_m, 0.0, "the minimum range ring")
	assert_gt(g.splash_radius_m, 0.0, "the splash circle")
	assert_gt(g.landing_radius_m(100.0), 0.0, "the landing scatter")
	var pv := ShotPreview.preview(m.state, t, t.muzzle() + SimMath.dir(t.turret_yaw) * 60.0, m.rules)
	assert_gt(float(pv["time_of_flight_s"]), 0.5, "the shell takes seconds: the text has a time")


func test_the_aim_leash_reaches_the_deployed_range_and_shrinks_back() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var factor := float(_db.view("controls")["aim_leash"]["range_factor"])
	var mobile := AimLeash.radius_of(t.def.gun.max_range_m, factor)
	_press_e(m)
	_run(m, DEPLOY_TICKS)
	var deployed := AimLeash.radius_of(t.def.gun.max_range_m, factor)
	assert_gte(deployed, 100.0 * m.rules.range_scale, "the cursor can go out to the deployed range")
	assert_gt(deployed, mobile)
	_press_e(m)
	_run(m, 70)
	assert_eq(AimLeash.radius_of(t.def.gun.max_range_m, factor), mobile, "packed up: the mobile leash")


# --- camera reach -----------------------------------------------------------------------------------------------------

func test_fit_reach_follows_the_deploy_phase() -> void:
	assert_eq(CameraMath.fit_reach_m(50.0, 40.0, "", 0.0), 50.0, "mobile: the sight")
	assert_eq(CameraMath.fit_reach_m(50.0, 40.0, "deploying", 0.0), 50.0, "deploying: still the sight")
	assert_eq(CameraMath.fit_reach_m(50.0, 100.0, "deployed", 50.0), 100.0, "deployed: the gun reaches past the sight")
	assert_eq(CameraMath.fit_reach_m(50.0, 30.0, "deployed", 50.0), 50.0, "a short gun never lowers it below the sight")
	assert_eq(CameraMath.fit_reach_m(50.0, 40.0, "packing", 100.0), 100.0, "packing: the wide view stays until packed up")
	assert_eq(CameraMath.fit_reach_m(50.0, 40.0, "", 100.0), 50.0, "packed up: back to the sight")


func _rig() -> CameraRig:
	var rig := CameraRig.new()
	add_child_autofree(rig)
	rig.setup(_db.view("camera"), _db.view("effects")["shake"])
	return rig


func test_the_camera_eases_to_a_new_reach_and_back() -> void:
	var rig := _rig()
	rig.set_sight(50.0, true)
	var h0 := rig.rect_at(rig.zoom).y
	assert_gte(h0, 100.0, "the default rectangle holds the 50 m sight circle")
	rig.retarget_sight(100.0)
	assert_true(rig.sight_settling())
	for i in 120:
		rig.update(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, 0.0, Vector2(1920, 1080))
	assert_false(rig.sight_settling(), "arrived")
	assert_almost_eq(rig.sight_m(), 100.0, 0.02)
	assert_gte(rig.rect_at(rig.zoom).y, 200.0, "the default rectangle now holds the 100 m reach")
	rig.retarget_sight(50.0)
	for i in 120:
		rig.update(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, 0.0, Vector2(1920, 1080))
	assert_almost_eq(rig.rect_at(rig.zoom).y, h0, 0.1, "packed up: the old rectangle")


func test_without_the_sight_rule_the_reach_changes_nothing() -> void:
	var rig := _rig()
	rig.set_sight(50.0, false)
	var r0 := rig.rect_at(0.5)
	rig.retarget_sight(100.0)
	assert_false(rig.sight_settling())
	assert_eq(rig.rect_at(0.5), r0, "long preset: the data rectangles")


func test_a_tank_change_retargets_the_reach() -> void:
	var rig := _rig()
	rig.set_sight(50.0, true)
	rig.retarget_sight(60.0)   # a tank with a longer sight (the shop changed the tank)
	assert_true(rig.sight_settling())
	rig.set_sight(60.0, true)   # a new match: at once
	assert_false(rig.sight_settling())


# --- Deploy on the HUD ------------------------------------------------------------------------------------------------

func test_the_e_slot_and_tag_follow_the_phases() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var labels: Dictionary = _db.view("hud")["ability_ui"]["deploy_label"]
	var e := AbilityInfo.slot_info(m.state, t, "E")
	assert_eq(e["id"], "deploy")
	assert_eq(e["state"], AbilityInfo.S_READY, "mobile and still: ready")
	assert_eq(AbilityInfo.deploy_label_text(AbilityInfo.deploy_info(m.state, t), labels), "", "no tag while mobile")
	_press_e(m)
	_run(m, 29)
	e = AbilityInfo.slot_info(m.state, t, "E")
	assert_eq(e["state"], AbilityInfo.S_ACTIVE, "deploying: the running phase, with its time left")
	assert_gt(float(e["active_left_s"]), 1.5)
	assert_lt(float(e["active_left_s"]), 2.1)
	assert_eq(e["phase"], "deploying")
	var d := AbilityInfo.deploy_info(m.state, t)
	assert_true(d["on"])
	assert_eq(AbilityInfo.deploy_label_text(d, labels), "DEPLOYING 2.0 s")
	_run(m, DEPLOY_TICKS)
	e = AbilityInfo.slot_info(m.state, t, "E")
	assert_eq(e["state"], AbilityInfo.S_DEPLOYED, "deployed: E packs up")
	assert_eq(AbilityInfo.deploy_label_text(AbilityInfo.deploy_info(m.state, t), labels), "DEPLOYED")
	assert_true(AbilityInfo.status_icons(m.state, t).is_empty(), "the tag, not a status icon")
	_press_e(m)
	e = AbilityInfo.slot_info(m.state, t, "E")
	assert_eq(e["state"], AbilityInfo.S_ACTIVE, "packing: the running phase")
	assert_eq(e["phase"], "packing")
	assert_true(AbilityInfo.deploy_label_text(AbilityInfo.deploy_info(m.state, t), labels).begins_with("PACKING UP"))
	_run(m, 70)
	assert_eq(AbilityInfo.slot_info(m.state, t, "E")["state"], AbilityInfo.S_READY, "packed up: ready again")
	assert_false(AbilityInfo.deploy_info(m.state, t)["on"])


func test_a_dead_tank_has_no_deploy_tag() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_press_e(m)
	_run(m, DEPLOY_TICKS)
	t.alive = false
	assert_false(AbilityInfo.deploy_info(m.state, t)["on"])


func test_the_deploy_icon_is_the_howitzer_and_every_label_has_text() -> void:
	var ui: Dictionary = _db.view("hud")["ability_ui"]
	assert_eq(ui["icons"]["deploy"]["shape"], "howitzer")
	for k: String in ["deploying_format", "deployed_text", "packing_format", "tile_deployed"]:
		assert_ne(str(ui["deploy_label"][k]), "", k)
	assert_true(_db.view("hud")["shop"]["reasons"].has("deployed"), "the shop button says why")
	assert_true(_db.view("hud")["economy"]["texts"]["shop_refused"].has("deployed"), "and so does the toast")


# --- the shop ---------------------------------------------------------------------------------------------------------

func test_with_refusal_greys_a_buyable_or_owned_offer_but_not_the_active_one() -> void:
	var buy := {"owned": false, "active": false, "reason": "", "price": 500}
	var greyed := ShopModel.with_refusal(buy, "deployed")
	assert_eq(greyed["reason"], "deployed")
	assert_eq(ShopModel.offer_state(greyed), ShopModel.LOCKED)
	assert_eq(buy["reason"], "", "the sim's offer is not changed")
	var reasons: Dictionary = _db.view("hud")["shop"]["reasons"]
	assert_string_contains(ShopModel.line_for(greyed, 1000, _db.view("hud")["shop"]["lines"], reasons), reasons["deployed"])
	var owned := {"owned": true, "reason": ""}
	assert_eq(ShopModel.offer_state(ShopModel.with_refusal(owned, "deployed")), ShopModel.LOCKED)
	var active := {"owned": true, "active": true, "reason": ""}
	assert_eq(ShopModel.with_refusal(active, "deployed"), active, "the tank you drive stays as it is")
	var gold_short := {"owned": false, "reason": "gold"}
	assert_eq(ShopModel.with_refusal(gold_short, "deployed")["reason"], "gold", "the sim's own reason stays")
	assert_eq(ShopModel.with_refusal(buy, ""), buy, "no refusal: untouched")


func test_the_real_shop_refusal_greys_tank_and_gun_changes_only() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_press_e(m)
	assert_eq(Abilities.shop_refusal(t, "switch_tank"), "deployed", "deploying already counts")
	assert_eq(Abilities.shop_refusal(t, "equip_gun", "gun"), "deployed")
	assert_eq(Abilities.shop_refusal(t, "buy_upgrade", "hull"), "", "hull step changes stay")


# --- shells in the air ------------------------------------------------------------------------------------------------

func test_the_tracer_follows_the_3d_segment_of_a_lob() -> void:
	var up := FxView.tracer_dir(Vector3(0, 2, 0), Vector3(1, 6, 0), Vector2.RIGHT)
	assert_almost_eq(up.length(), 1.0, 1e-5)
	assert_gt(up.y, 0.9, "a steep climb is drawn steep")
	var down := FxView.tracer_dir(Vector3(0, 30, 0), Vector3(0.5, 20, 0), Vector2.RIGHT)
	assert_lt(down.y, -0.9, "and a steep fall")
	var flat := FxView.tracer_dir(Vector3(0, 2, 0), Vector3(2, 2, 0), Vector2.UP)
	assert_almost_eq(flat.x, 1.0, 1e-5, "a flat shot flies along its segment")
	var none := FxView.tracer_dir(Vector3(1, 2, 3), Vector3(1, 2, 3), Vector2(0, -1))
	assert_almost_eq(none.z, -1.0, 1e-5, "no length: the launch direction (z = sim y)")
	assert_eq(FxView.tracer_dir(Vector3.ONE, Vector3.ONE, Vector2.ZERO), Vector3.FORWARD)


# --- reveal and splash on the view ------------------------------------------------------------------------------------

func test_revealed_enemies_lists_only_living_revealed_enemy_tanks() -> void:
	var m := _m()
	var enemy := m.state.tanks[1]
	assert_eq(ArtyView.revealed_enemies(m.state, 0).size(), 0, "nobody revealed")
	enemy.revealed_until_tick = m.state.tick + 10
	assert_eq(ArtyView.revealed_enemies(m.state, 0), [enemy] as Array[TankState])
	assert_eq(ArtyView.revealed_enemies(m.state, 1).size(), 0, "a team never lists its own gun")
	m.state.tick = enemy.revealed_until_tick
	assert_eq(ArtyView.revealed_enemies(m.state, 0).size(), 0, "the tick the reveal ends: not revealed")
	enemy.revealed_until_tick = m.state.tick + 10
	enemy.alive = false
	assert_eq(ArtyView.revealed_enemies(m.state, 0).size(), 0, "a dead tank is a wreck")


func test_a_revealed_enemy_far_in_the_dark_is_shown_by_the_sight_cache_and_listed_for_the_minimap() -> void:
	var m := _m()
	var enemy := m.state.tanks[1]
	SimTestUtil.place(m, 1, Vector2(100, 100), 0.0)   # 100 m away: past the 50 m sight
	var sight := SightView.new(0, 0)
	sight.refresh(m.state)
	assert_false(sight.tank_shown(enemy), "out of sight")
	enemy.revealed_until_tick = m.state.tick + 150
	sight.refresh(m.state)
	assert_true(sight.tank_shown(enemy), "revealed: drawn whatever the range")
	assert_true(sight.seen.has(enemy.id), "so the minimap, the plates, the edge arrows and the outline read it")
	assert_true(Vision.is_revealed(m.state, enemy), "the minimap rings it")
	m.state.tick = enemy.revealed_until_tick
	sight.refresh(m.state)
	assert_false(sight.tank_shown(enemy), "gone again after reveal_s")


func test_a_splash_marker_shows_the_blast_damage_not_an_armour_result() -> void:
	var cfg: Dictionary = _db.view("hud")["hit_marker"]
	var splash := {"shell": 1, "owner": 0, "target": 1, "unit": -1, "target_kind": "tank", "part": "roof", "face": "top", "distance": 3.0,
			"result": "chip", "damage": 24, "hp": 300, "point": [1.0, 2.0], "hit_height": 0.0, "ammo": "he"}
	assert_true(HitFeedback.is_splash(splash))
	assert_eq(HitFeedback.marker_text(splash, cfg), "SPLASH 24")
	var direct := {"result": "pen", "damage": 120, "r": 1.4, "pen": 150.0, "effective_mm": 100.0, "part": "hull", "face": "front"}
	assert_false(HitFeedback.is_splash(direct))
	assert_eq(HitFeedback.marker_text(direct, cfg), "PEN 120", "a direct hit is as before")
	var log_cfg: Dictionary = _db.view("hud")["hit_log"]
	assert_string_contains(HitFeedback.log_line(splash, "You", "M4", cfg, log_cfg), "SPLASH 24")


# --- B303: the reticle greys while the deployed gun does not bear on the aim point ------------------------------------------

func _aim_cmd(aim: Vector2, steer: float = 0.0) -> TankCommand:
	return TankCommand.make(0.0, steer, aim)


func test_a_deployed_casemate_does_not_bear_until_its_hull_has_pivoted() -> void:
	var m := _m()
	_press_e(m)
	_run(m, DEPLOY_TICKS)
	var t := m.state.tanks[0]
	assert_true(t.def.casemate, "the Brummbär pivots its hull")
	var hud := Hud.new()
	hud.setup(_db, _db.view("hud"), _db.view("world")["tank"])
	hud._ctrl = PlayerController.new()
	var side := t.pivot() + SimMath.dir(t.heading + deg_to_rad(90.0)) * 58.0   # 58 m off the hull axis
	hud._ctrl.aim_point = t.pivot() + SimMath.dir(t.heading) * 58.0
	m.step({0: _aim_cmd(hud._ctrl.aim_point)})
	assert_true(hud.gun_bears(t), "straight ahead: the gun bears")
	hud._ctrl.aim_point = side
	for i in 5:
		m.step({0: _aim_cmd(side, 1.0)})   # steering: the hull pivots slowly while deployed
	assert_false(hud.gun_bears(t), "the hull is still pivoting: the shell would fly along the old line")
	hud._off_bearing = true
	var grey := ViewUtil.color((_db.view("hud")["artillery"] as Dictionary)["off_bearing_color"])
	assert_eq(hud._bearing_tint(Color(1, 0.5, 0.2, 0.5)), Color(grey.r, grey.g, grey.b, 0.5 * grey.a), "grey, the colour's own alpha scaled")
	hud._off_bearing = false
	assert_eq(hud._bearing_tint(Color(1, 0.5, 0.2, 0.5)), Color(1, 0.5, 0.2, 0.5), "unchanged while it bears")
	for i in 400:
		m.step({0: _aim_cmd(side, 1.0 if SimMath.angle_diff(t.heading, SimMath.heading_of(side - t.pivot())) > 0.02 else 0.0)})
		if hud.gun_bears(t):
			break
	assert_true(hud.gun_bears(t), "once the hull is round it bears again")
	hud.free()


func test_a_mobile_gun_always_bears_for_the_cue() -> void:
	var m := _m()
	var hud := Hud.new()
	hud.setup(_db, _db.view("hud"), _db.view("world")["tank"])
	hud._ctrl = PlayerController.new()
	hud._ctrl.aim_point = Vector2(500, 500)   # far off the barrel
	assert_false(m.state.tanks[0].def.gun.is_ground_aimed(), "not deployed")
	assert_true(hud.gun_bears(m.state.tanks[0]), "no cue for a normal gun")
	hud.free()
