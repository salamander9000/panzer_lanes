extends GutTest
## Pure motion helpers of the tank model ([TankMotion]) and the model branch of [TankView].

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


# --- TankMotion ------------------------------------------------------------------------------------------------

func test_side_speeds_straight_and_turning() -> void:
	var s := TankMotion.side_speeds(5.0, 0.0, 1.2)
	assert_eq(s, Vector2(5.0, 5.0), "straight: both tracks at hull speed")
	s = TankMotion.side_speeds(5.0, 0.5, 1.2)   # clockwise = turning right: the left track is the outer one
	assert_almost_eq(s.x, 5.6, 1e-5)
	assert_almost_eq(s.y, 4.4, 1e-5)
	s = TankMotion.side_speeds(0.0, 0.5, 1.2)   # pivot turn on the spot: opposite directions
	assert_almost_eq(s.x, 0.6, 1e-5)
	assert_almost_eq(s.y, -0.6, 1e-5)
	s = TankMotion.side_speeds(0.0, -0.5, 1.2)
	assert_lt(s.x, 0.0)
	assert_gt(s.y, 0.0)


func test_scroll_delta_sign_and_link_pitch() -> void:
	var pitch := 0.12
	assert_almost_eq(TankMotion.scroll_delta(pitch, pitch), -1.0, 1e-6, "one link forward = one tile, toward +V (offset shrinks)")
	assert_almost_eq(TankMotion.scroll_delta(-pitch * 0.5, pitch), 0.5, 1e-6, "backwards reverses it")
	assert_eq(TankMotion.scroll_delta(0.0, pitch), 0.0, "standing still: no scroll")
	var sides := TankMotion.side_speeds(0.0, 1.0, 1.0)   # pivot: the two sides scroll in opposite directions
	assert_lt(TankMotion.scroll_delta(sides.x, pitch) * TankMotion.scroll_delta(sides.y, pitch), 0.0)


func test_recoil_offset_timing() -> void:
	var d := 0.18
	assert_eq(TankMotion.recoil_offset(-0.1, d, 0.06, 0.35), 0.0, "before the shot")
	assert_eq(TankMotion.recoil_offset(0.0, d, 0.06, 0.35), 0.0, "at the shot")
	assert_almost_eq(TankMotion.recoil_offset(0.03, d, 0.06, 0.35), d * 0.5, 1e-6, "halfway back")
	assert_almost_eq(TankMotion.recoil_offset(0.06, d, 0.06, 0.35), d, 1e-6, "peak at the back time")
	assert_almost_eq(TankMotion.recoil_offset(0.06 + 0.175, d, 0.06, 0.35), d * 0.5, 1e-6, "halfway home")
	assert_eq(TankMotion.recoil_offset(0.41, d, 0.06, 0.35), 0.0, "home exactly at back + return")
	assert_eq(TankMotion.recoil_offset(5.0, d, 0.06, 0.35), 0.0, "long after")


func test_pitch_target_nose_lifts_when_accelerating_and_dips_when_braking() -> void:
	assert_gt(TankMotion.pitch_target(4.5, 0.35, 2.5), 0.0, "accelerating: nose up")
	assert_lt(TankMotion.pitch_target(-7.0, 0.35, 2.5), 0.0, "braking: nose down")
	assert_eq(TankMotion.pitch_target(0.0, 0.35, 2.5), 0.0)
	assert_almost_eq(TankMotion.pitch_target(100.0, 0.35, 2.5), deg_to_rad(2.5), 1e-6, "clamped")
	assert_almost_eq(TankMotion.pitch_target(-100.0, 0.35, 2.5), -deg_to_rad(2.5), 1e-6)


func test_bob_and_smooth() -> void:
	assert_eq(TankMotion.bob_offset(PI * 0.5, 0.0, 0.02), 0.0, "standing: no bob")
	assert_almost_eq(TankMotion.bob_offset(PI * 0.5, 1.0, 0.02), 0.02, 1e-6)
	assert_almost_eq(TankMotion.bob_offset(PI * 0.5, 3.0, 0.02), 0.02, 1e-6, "speed fraction clamped")
	assert_eq(TankMotion.smooth(1.0, 5.0, 0.1, 0.0), 5.0, "tau 0 jumps")
	assert_eq(TankMotion.smooth(1.0, 5.0, 0.0, 0.2), 1.0, "no time, no move")
	var one := TankMotion.smooth(0.0, 1.0, 0.2, 0.2)
	var two := TankMotion.smooth(TankMotion.smooth(0.0, 1.0, 0.1, 0.2), 1.0, 0.1, 0.2)
	assert_almost_eq(one, two, 1e-6, "frame-rate independent")


func test_wheel_angle_delta_rolls_forward() -> void:
	assert_lt(TankMotion.wheel_angle_delta(1.0, 0.4), 0.0, "forward: top toward -z = negative X rotation")
	assert_almost_eq(TankMotion.wheel_angle_delta(TAU * 0.4, 0.4), -TAU, 1e-5, "one circumference = one turn")


# --- the model branch of TankView ------------------------------------------------------------------------------

func _view(tank_id: String) -> Array:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	# the model is the L/48 one: the duel's default loadout for pz4g (view/duel.json default_loadouts)
	s.add_seat(0, tank_id, (_db.view("duel")["default_loadouts"] as Dictionary).get(tank_id, {}))
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	var t := m.state.tanks[0]
	var v: TankView = autofree(TankView.new())
	add_child(v)
	v.setup(t.def, _db.view("world")["tank"], t.def.side, true, 75.0, _db.view("models"))
	return [v, t]


func test_models_json_maps_only_the_listed_tanks_and_the_scenes_exist() -> void:
	var models: Dictionary = _db.view("models")["models"]
	assert_eq(models.keys(), ["pz4g", "jagdpanzer_iv", "brummbaer", "m4_75", "m10", "pz2", "stuart", "pz3", "matilda2", "stug3", "crusader", "m24", "churchill", "luchs", "tiger1", "m36", "panther", "jagdpanther", "pershing", "comet"], "explicit mapping: only the built models (pz4h.glb was rejected)")
	for id: String in models:
		assert_true(_db.tank_ids("germany").has(id) or _db.tank_ids("allies").has(id), "%s is a tank" % id)
		assert_true(ResourceLoader.exists(String(models[id]["scene"])), "%s scene exists" % id)
	for k in ["motion", "wreck", "outline", "team_plate"]:
		assert_true((_db.view("models") as Dictionary).has(k), k)
	assert_false(bool(_db.view("models")["outline"]["enabled"]), "outline off by default")


func test_listed_tanks_build_the_model_and_others_stay_greybox() -> void:
	var r := _view("pz4g")
	var v: TankView = r[0]
	assert_true(v.has_model())
	assert_not_null(v.body)
	for n in ["Hull", "Turret", "Gun", "Muzzle", "TrackL", "TrackR"]:
		assert_not_null(v.body.find_child(n, true, false), n)
	assert_ne(v.muzzle_world(), Vector3.INF, "a model has a muzzle point")
	var def: TankDef = (r[1] as TankState).def
	assert_almost_eq(v.muzzle_world().y, def.muzzle_height_m, 0.02, "model muzzle at the data muzzle height")
	assert_almost_eq(v.muzzle_world().z, -(def.barrel_length_m + def.pivot_offset_m), 0.15,
		"model muzzle at the data barrel length from the pivot")
	var m4 := _view("m4_75")
	assert_true((m4[0] as TankView).has_model(), "the Sherman is listed")
	assert_almost_eq((m4[0] as TankView).muzzle_world().z, -2.8, 0.02, "M3: 2.80 m from the pivot")
	for id in ["pz4h"]:
		var g := _view(id)
		assert_false((g[0] as TankView).has_model(), "%s keeps the greybox" % id)
		assert_eq((g[0] as TankView).muzzle_world(), Vector3.INF)


func test_pz2_and_stuart_build_their_models_with_their_own_team_plate() -> void:
	for pair: Array in [["pz2", Vector3(0.34, 0.03, 0.30)], ["stuart", Vector3(0.50, 0.03, 0.35)]]:
		var v: TankView = _view(pair[0])[0]
		assert_true(v.has_model(), "%s is listed" % pair[0])
		for n in ["Hull", "Turret", "Gun", "Muzzle", "TrackL", "TrackR"]:
			assert_not_null(v.body.find_child(n, true, false), "%s %s" % [pair[0], n])
		assert_not_null(v._top_plate, "%s roof plate" % pair[0])
		var sz: Vector3 = ((v._top_plate as MeshInstance3D).mesh as BoxMesh).size
		assert_almost_eq(sz.x, (pair[1] as Vector3).x, 1e-4, "%s plate width (team_plate_size_m)" % pair[0])
		assert_almost_eq(sz.z, (pair[1] as Vector3).z, 1e-4, "%s plate length" % pair[0])


## The team plate of a configuration listed under the model entry's `configurations` is its own; the others keep the model's.
func test_the_split_conversions_keep_their_own_team_plates() -> void:
	# the plates that were per-configuration blocks of pz4g / m4_75 are the top-level keys of the conversions' own entries now
	var want := {"jagdpanzer_iv": [Vector3(-0.19, 0.44, 1.36), 0.6, 0.45], "brummbaer": [Vector3(0.07, 0.57, 1.31), 0.6, 0.45],
		"m10": [Vector3(0.0, 0.79, -0.28), 0.7, 0.45]}
	for id: String in want:
		var r := _view(id)
		var v: TankView = r[0]
		assert_true(v.has_model(), id)
		assert_eq(v._top_plate.position, want[id][0], "%s plate position" % id)
		assert_almost_eq((v._top_plate.mesh as BoxMesh).size.x, float(want[id][1]), 1e-4, "%s plate width" % id)
		assert_almost_eq((v._top_plate.mesh as BoxMesh).size.z, float(want[id][2]), 1e-4, "%s plate length" % id)


func test_team_plate_of_a_configuration_overrides_the_models() -> void:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	var cfg: Dictionary = (_db.view("models") as Dictionary).duplicate(true)
	var entry: Dictionary = cfg["models"]["m4_75"]
	entry["configurations"] = {"gun_76": {"team_plate_position_m": [0.1, 0.95, 0.3], "team_plate_size_m": [0.9, 0.6]}}
	var seen: Dictionary = {}
	for config_id in ["gun_76", "gun_75"]:
		var def := TankDef.compose(_db, "m4_75", {"configuration": config_id}, rules)
		var v: TankView = autofree(TankView.new())
		add_child(v)
		v.setup(def, _db.view("world")["tank"], def.side, true, 75.0, cfg)
		assert_true(v.has_model(), config_id)
		seen[config_id] = v._top_plate
	var own: MeshInstance3D = seen["gun_76"]
	assert_eq(own.position, Vector3(0.1, 0.95, 0.3), "the configuration's position")
	assert_almost_eq((own.mesh as BoxMesh).size.x, 0.9, 1e-4)
	assert_almost_eq((own.mesh as BoxMesh).size.z, 0.6, 1e-4)
	var other: MeshInstance3D = seen["gun_75"]
	assert_eq(other.position, Vector3(0.0, 0.79, -0.1), "another configuration keeps the model's position")
	assert_ne((other.mesh as BoxMesh).size.x, 0.9, "and the default size")
	# one key only: the other falls back to the model's / the default
	entry["configurations"] = {"gun_76": {"team_plate_size_m": [0.9, 0.6]}}
	var def2 := TankDef.compose(_db, "m4_75", {"configuration": "gun_76"}, rules)
	var v2: TankView = autofree(TankView.new())
	add_child(v2)
	v2.setup(def2, _db.view("world")["tank"], def2.side, true, 75.0, cfg)
	assert_eq((v2._top_plate as MeshInstance3D).position, Vector3(0.0, 0.79, -0.1), "position from the model entry")
	assert_almost_eq(((v2._top_plate as MeshInstance3D).mesh as BoxMesh).size.x, 0.9, 1e-4)


func _scroll_v(m: ShaderMaterial) -> float:
	return (m.get_shader_parameter("uv_offset") as Vector2).y


func test_model_tracks_scroll_per_side_and_wreck_stops_them() -> void:
	var r := _view("pz4g")
	var v: TankView = r[0]
	var t: TankState = r[1]
	t.pos = Vector2.ZERO
	t.prev_pos = Vector2.ZERO
	v.update(t, 1.0, 0.0)   # first frame: only places
	var left: ShaderMaterial = v._track_mats[0] as ShaderMaterial
	var right: ShaderMaterial = v._track_mats[1] as ShaderMaterial
	assert_ne(left, right, "a material per side")
	assert_ne(left, load("res://assets/textures/tanks/tank_track.tres"), "copies, not the shared resource")
	# drive north 0.5 m in one frame
	t.pos = Vector2(0.0, -0.5)
	t.prev_pos = t.pos
	v.update(t, 1.0, 1.0 / 60.0)
	assert_almost_eq(_scroll_v(left), fposmod(TankMotion.scroll_delta(0.5, v._link_pitch_m), 1.0), 1e-5, "forward: offset shrinks (wrapped to 0..1)")
	assert_almost_eq(_scroll_v(left), _scroll_v(right), 1e-6, "straight: both sides equal")
	assert_ne(_scroll_v(left), 0.0)
	# pivot on the spot (clockwise): the sides scroll in opposite directions
	var l0 := _scroll_v(left)
	var r0 := _scroll_v(right)
	t.heading = 0.1
	t.prev_heading = 0.1
	v.update(t, 1.0, 1.0 / 60.0)
	var dl := fposmod(_scroll_v(left) - l0 + 0.5, 1.0) - 0.5
	var dr := fposmod(_scroll_v(right) - r0 + 0.5, 1.0) - 0.5
	assert_lt(dl * dr, 0.0, "pivot turn: opposite directions")
	assert_lt(dl, 0.0, "clockwise: the left track goes forward")
	# the wreck: tint, no more scrolling
	t.alive = false
	t.pos = Vector2(0.0, -3.0)
	v.update(t, 1.0, 1.0 / 60.0)
	var frozen := _scroll_v(left)
	t.pos = Vector2(0.0, -5.0)
	v.update(t, 1.0, 1.0 / 60.0)
	assert_eq(_scroll_v(left), frozen, "a wreck's tracks stand still")
	assert_lt((left.get_shader_parameter("albedo_tint") as Color).r, 0.5, "charred")
	assert_false(v._top_plate.visible, "no team plate on the wreck")


func test_model_gun_recoils_after_fire_and_returns() -> void:
	var r := _view("pz4g")
	var v: TankView = r[0]
	var t: TankState = r[1]
	var rest: float = v._mdl_gun.position.z
	v.update(t, 1.0, 1.0 / 60.0)
	assert_eq(v._mdl_gun.position.z, rest, "no shot, no recoil")
	v.fire()
	v.update(t, 1.0, 0.06)
	assert_almost_eq(v._mdl_gun.position.z, rest + float(_db.view("models")["motion"]["recoil_m"]), 1e-5, "back at the peak (+z)")
	v.update(t, 1.0, 0.5)
	assert_almost_eq(v._mdl_gun.position.z, rest, 1e-6, "home again")


func test_model_turret_follows_the_yaw_and_hull_pitches_on_the_body_only() -> void:
	var r := _view("pz4g")
	var v: TankView = r[0]
	var t: TankState = r[1]
	t.turret_yaw = deg_to_rad(90.0)
	t.prev_turret_yaw = t.turret_yaw
	v.update(t, 1.0, 0.0)
	assert_almost_eq(angle_difference(v._mdl_turret.rotation.y, -deg_to_rad(90.0)), 0.0, 1e-5)
	assert_almost_eq(angle_difference(v.turret_root.rotation.y, v._mdl_turret.rotation.y), 0.0, 1e-5, "outline frame and model agree")
	# braking hard from speed: the nose dips (rotation.x < 0) on the body, hull_root stays level
	t.pos = Vector2.ZERO
	t.prev_pos = Vector2.ZERO
	v.update(t, 1.0, 1.0 / 60.0)
	for i in 30:   # 30 frames at 8 m/s
		t.pos += Vector2(0.0, -8.0 / 60.0)
		t.prev_pos = t.pos
		v.update(t, 1.0, 1.0 / 60.0)
	for i in 6:   # then standing: a braking spike
		v.update(t, 1.0, 1.0 / 60.0)
	assert_lt(v.body.rotation.x, 0.0, "nose down while braking")
	assert_eq(v.hull_root.rotation.x, 0.0, "the hull frame itself does not pitch")
	assert_lt(absf(v.body.rotation.x), deg_to_rad(float(_db.view("models")["motion"]["pitch_max_deg"])) + 1e-6)


func test_outline_overlay_switches_on_and_off() -> void:
	var v: TankView = _view("pz4g")[0]
	var mat := ModelOutline.make_material(Color.BLACK)
	v.set_outline(mat)
	for mi in v._meshes:
		assert_eq(mi.material_overlay, mat)
	v.set_outline(null)
	assert_null((v._meshes[0] as MeshInstance3D).material_overlay)
	assert_almost_eq(ModelOutline.grow_m(1.0, 4.0, 0.01), 0.25, 1e-6)
	assert_eq(ModelOutline.grow_m(1.0, 400.0, 0.01), 0.01, "never below the minimum")


# --- the light --------------------------------------------------------------------------------------------------

func test_world_light_applies_the_data() -> void:
	var l: Dictionary = _db.view("world")["light"]
	var sun: DirectionalLight3D = autofree(DirectionalLight3D.new())
	var env := Environment.new()
	WorldLight.apply(sun, env, l)
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX)
	assert_true(env.ssao_enabled)
	assert_eq(env.ambient_light_source, Environment.AMBIENT_SOURCE_SKY)
	assert_almost_eq(env.ambient_light_energy, float(l["ambient_energy"]), 1e-6)
	assert_almost_eq(sun.light_energy, 1.6, 1e-6)
	assert_almost_eq(sun.rotation_degrees.x, -48.0, 1e-3)
	assert_almost_eq(sun.rotation_degrees.y, -75.0, 1e-3)
	assert_true(sun.shadow_enabled)
	assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	assert_eq(sun.light_angular_distance, 0.0, "angular distance 0 = plain PCF; above 0 Godot uses PCSS and dithers the shadows (B121)")
	assert_almost_eq(sun.shadow_blur, float(l["shadow_blur"]), 1e-6)
	assert_gte(sun.directional_shadow_max_distance, 420.0)
	assert_eq(String(_db.view("duel")["default_player_tank"]), "pz4g")


## B121 / B352 / B365: the shipped light must not use PCSS (sun_angular_distance_deg > 0); the filter radius stays small enough to keep the edges
## crisp (>= 0.3: a smaller one shows the shadow map's texel steps) and the `shadow_today` preset restores the old PCSS look.
func test_shadow_filter_is_plain_pcf_and_the_old_look_is_a_preset() -> void:
	var world: Dictionary = _db.view("world")
	var l: Dictionary = world["light"]
	assert_eq(float(l["sun_angular_distance_deg"]), 0.0, "world.json light: no PCSS")
	assert_between(float(l["shadow_blur"]), 0.3, 1.0, "PCF radius in shadow texels")
	var old := LookPresets.apply(world, PackedStringArray(["shadow_today"]))
	assert_eq(float(old["light"]["sun_angular_distance_deg"]), 1.5, "shadow_today = the PCSS look before the fix")
	assert_eq(float(old["light"]["shadow_blur"]), 1.0)
	assert_eq(float(old["light"]["sun_energy"]), float(l["sun_energy"]), "only the shadow filter differs")


# --- in the duel scene ----------------------------------------------------------------------------------------

func test_duel_with_the_model_fires_recoils_and_leaves_a_trail() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._demo = true
	duel._on_start_requested("pz4g", "m4_75", "headon", "still")
	assert_true(duel._views[0].has_model(), "the default German tank draws its model")
	assert_true(duel._views[1].has_model(), "so does the Sherman (m4_75 is listed)")
	assert_ne(duel._fx.muzzle_provider.call(0), Vector3.INF)
	assert_ne(duel._fx.muzzle_provider.call(1), Vector3.INF)
	var shot := false
	var trail := false
	for i in 400:
		duel._process(1.0 / 30.0)
		if duel._views[0]._recoil_t < 1.0:
			shot = true
		if (duel._fx._trails[0] as CPUParticles3D).emitting:
			trail = true
	assert_true(shot, "a shot_fired event reached the view")
	assert_true(trail, "the driving tank leaves dust")
	assert_lt(abs(duel._views[0]._pitch), deg_to_rad(3.0))


func test_shadow_range_follows_the_camera_distance() -> void:
	var l: Dictionary = _db.view("world")["light"]
	var cap := float(l["shadow_max_distance_m"])
	var k := float(l["shadow_range_cam_factor"])
	assert_almost_eq(WorldLight.shadow_range(l, 100.0, true), 100.0 * k, 1e-4, "short camera distance: short range")
	assert_eq(WorldLight.shadow_range(l, 10000.0, true), cap, "never above the cap")
	assert_eq(WorldLight.shadow_range(l, 0.0, true), cap, "unknown distance: the cap")
	assert_lte(WorldLight.shadow_range(l, 100.0, false), cap, "third person has its own range")
	var sun: DirectionalLight3D = autofree(DirectionalLight3D.new())
	WorldLight.apply(sun, Environment.new(), l)
	assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	assert_true(sun.directional_shadow_blend_splits)
