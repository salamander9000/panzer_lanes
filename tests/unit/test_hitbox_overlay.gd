extends GutTest
## The F4 hit box overlay ([HitboxOverlay]): its boxes are the sim's own ([TankState] OBBs), at the drawn pose.

var _db: DataDB
var _rules: SimRules


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


func _tank(tank_id: String, loadout: Dictionary, pos: Vector2, heading: float, yaw: float) -> TankState:
	var def := TankDef.compose(_db, tank_id, loadout, _rules)
	var t := TankState.spawn(0, 0, def, pos, heading)
	t.turret_yaw = yaw
	return t


## The 4 bottom corners of an 8-corner prism, as the sim's 2D points.
static func _flat(p: PackedVector3Array, from: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 4:
		out.append(Vector2(p[from + i].x, p[from + i].z))
	return out


func _assert_same_corners(got: PackedVector2Array, want: PackedVector2Array, what: String) -> void:
	assert_eq(got.size(), want.size(), what)
	for i in want.size():
		assert_almost_eq(got[i].x, want[i].x, 1e-4, "%s corner %d x" % [what, i])
		assert_almost_eq(got[i].y, want[i].y, 1e-4, "%s corner %d y" % [what, i])


func test_boxes_match_the_sim_obbs_with_a_yawed_turret_and_a_box_offset() -> void:
	# pz4g in the Schürzen kit: box_offset_m -0.37 (centre behind the pivot), pivot_offset_m -0.1; turret 90 deg off the hull
	var t := _tank("pz4g", {"configuration": "long_75", "gun": "kwk40_l48", "kit": "pz4_schuerzen"}, Vector2(12.0, -7.5), 0.6, 0.6 + PI * 0.5)
	assert_ne(t.def.turret_box_offset_m, 0.0, "the case needs a box offset")
	var b := HitboxOverlay.boxes(t, t.pos, t.heading, t.turret_yaw)
	_assert_same_corners(_flat(b["hull"], 0), t.hull_obb().corners(), "hull bottom")
	_assert_same_corners(_flat(b["hull"], 4), t.hull_obb().corners(), "hull top")
	_assert_same_corners(_flat(b["turret"], 0), t.turret_obb().corners(), "turret bottom")
	_assert_same_corners(_flat(b["turret"], 4), t.turret_obb().corners(), "turret top")
	assert_almost_eq(b["hull"][0].y, 0.0, 1e-6)
	assert_almost_eq(b["hull"][4].y, t.def.hull_height_m, 1e-6)
	assert_almost_eq(b["turret"][0].y, t.def.turret_ring_height_m, 1e-6)
	assert_almost_eq(b["turret"][4].y, t.def.turret_top_m(), 1e-6)
	var pv: Vector3 = b["pivot"]
	assert_almost_eq(pv.x, t.pivot().x, 1e-5)
	assert_almost_eq(pv.z, t.pivot().y, 1e-5)
	assert_almost_eq(pv.y, t.def.turret_ring_height_m, 1e-6)
	var mz: Vector3 = b["muzzle"]
	assert_almost_eq(mz.x, t.muzzle().x, 1e-5)
	assert_almost_eq(mz.z, t.muzzle().y, 1e-5)
	# the box centre is the pivot moved along the turret axis (turret yawed 90 deg from the hull: not along the hull)
	var centre := Vector2.ZERO
	for p in _flat(b["turret"], 0):
		centre += p * 0.25
	var want := t.pivot() + SimMath.dir(t.turret_yaw) * t.def.turret_box_offset_m
	assert_almost_eq(centre.x, want.x, 1e-4)
	assert_almost_eq(centre.y, want.y, 1e-4)


func test_drawn_pose_is_used_and_the_tank_is_left_alone() -> void:
	var t := _tank("m4_75", {"configuration": "gun_75"}, Vector2(3.0, 4.0), 0.0, 0.0)
	var pos := Vector2(5.0, 1.0)
	var b := HitboxOverlay.boxes(t, pos, PI * 0.5, PI)   # heading east, turret south
	var h := Obb.make(pos, PI * 0.5, t.def.hull_length_m, t.def.hull_width_m)
	_assert_same_corners(_flat(b["hull"], 0), h.corners(), "hull at the drawn pose")
	assert_eq(t.pos, Vector2(3.0, 4.0), "the sim state is untouched")
	assert_eq(t.heading, 0.0)
	assert_eq(t.turret_yaw, 0.0)
	# m4_75 box_offset +0.13: the centre lies ahead of the pivot, along the turret (south: +y)
	var turret_flat := _flat(b["turret"], 0)
	var centre := (turret_flat[0] + turret_flat[1] + turret_flat[2] + turret_flat[3]) * 0.25
	assert_almost_eq(centre.y, pos.y + t.def.turret_box_offset_m, 1e-4)


func test_a_casemate_has_no_turret_box_and_the_pivot_sits_on_the_hull_top() -> void:
	var def := TankDef.new()
	def.has_turret = false
	def.casemate = true
	def.hull_length_m = 6.0
	def.hull_width_m = 3.0
	def.hull_height_m = 2.0
	var t := TankState.spawn(0, 0, def, Vector2(1.0, 1.0), 0.0)
	var b := HitboxOverlay.boxes(t, t.pos, t.heading, t.turret_yaw)
	assert_true((b["turret"] as PackedVector3Array).is_empty())
	assert_eq((b["hull"] as PackedVector3Array).size(), 8)
	assert_almost_eq((b["pivot"] as Vector3).y, 2.0, 1e-6)


func test_overlay_draws_only_visible_tanks_and_only_when_enabled() -> void:
	var ov: HitboxOverlay = autofree(HitboxOverlay.new())
	add_child(ov)
	ov.setup(_db.view("hud")["hitbox_overlay"])
	var tanks: Array[TankState] = [_tank("pz4g", {}, Vector2.ZERO, 0.0, 0.0), _tank("m4_75", {}, Vector2(20, 0), 0.0, 0.0)]
	tanks[1].id = 1
	var shown := TankView.new()
	var hidden := TankView.new()
	add_child_autofree(shown)
	add_child_autofree(hidden)
	hidden.visible = false
	for v in [shown, hidden]:   # a TankView that is not set up still owns two frames
		autofree(v.hull_root)
		autofree(v.turret_root)
	var views: Array[TankView] = [shown, hidden]
	ov.update(tanks, views, 1.0)
	assert_false(ov.visible, "off by default")
	assert_eq(ov._mesh.get_surface_count(), 0, "nothing drawn while off")
	ov.enabled = true
	ov.update(tanks, views, 1.0)
	assert_true(ov.visible)
	assert_eq(ov._mesh.get_surface_count(), 1)
	# one tank: hull 12 lines + turret 12 + two crosses 3 each = 30 lines = 60 vertices (a hidden enemy adds none)
	assert_eq(ov.drawn_vertices, 60)
	views[1].visible = true
	ov.update(tanks, views, 1.0)
	assert_eq(ov.drawn_vertices, 120)
	ov.enabled = false
	assert_eq(ov._mesh.get_surface_count(), 0, "turning it off clears the lines")


func test_hitbox_overlay_keys_are_in_the_data() -> void:
	var o: Dictionary = _db.view("hud")["hitbox_overlay"]
	for key in ["key", "hull_color", "turret_color", "marker_color", "cross_m"]:
		assert_true(o.has(key), key)
	assert_eq(o["key"], "F4")
