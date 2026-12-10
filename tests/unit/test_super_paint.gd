extends GutTest
## ADR 0052: super wave units wear the second paint (`models.json` `super_paint`); normal units, the team plate and the tracks do not.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _wave_units() -> Array[UnitState]:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4g")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	for i in m.state.match_rules.first_wave_ticks + 12 * 30:   # (every unit of the first wave is released)
		m.step({})
	var out: Array[UnitState] = []
	for u in m.state.units:
		if not u.is_structure() and u.released and (_db.view("models")["units"] as Dictionary).has(u.def_id):   # (a unit without a model entry draws a box)
			out.append(u)
	return out


func _view(u: UnitState, super_wave: bool) -> UnitView:
	u.super_wave = super_wave
	var v: UnitView = autofree(UnitView.new())
	add_child(v)
	v.setup(u, _db.view("models"), _db.view("world")["tank"], true)
	assert_true(v.has_model, "%s has its glb" % u.def_id)
	return v


## The material of every surface of the meshes under the view, by mesh name: {name: [materials]}.
func _materials(v: UnitView) -> Dictionary:
	var out: Dictionary = {}
	for n in v.hull_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var list: Array[Material] = []
		for s in mi.mesh.get_surface_count():
			list.append(mi.get_active_material(s))
		out[mi.name] = list
	return out


func _body_names() -> Array:
	return (_db.view("models")["super_paint"] as Dictionary).keys()


func test_a_super_unit_of_each_side_wears_the_super_paint() -> void:
	var seen_sides := {}
	var paint: Dictionary = _db.view("models")["super_paint"]
	for u in _wave_units():
		var side := str(u.def.side)
		if seen_sides.has(side):
			continue
		seen_sides[side] = true
		var sup := _materials(_view(u, true))
		var normal := _materials(_view(u, false))
		var swapped := 0
		for mesh_name: String in normal:
			for i in (normal[mesh_name] as Array).size():
				var base: Material = normal[mesh_name][i]
				var now: Material = sup[mesh_name][i]
				if paint.has(base.resource_name):
					swapped += 1
					assert_eq(now.resource_name, (load(paint[base.resource_name]) as Material).resource_name,
							"%s %s: the super paint" % [u.def_id, mesh_name])
					assert_ne(now, base)
					assert_true(base.resource_name.begins_with("units_"), "the normal one keeps its body paint")
				else:
					assert_eq(now.resource_name, base.resource_name, "%s %s: not a body surface, untouched" % [u.def_id, mesh_name])
		assert_gt(swapped, 0, "%s has body surfaces" % u.def_id)
	assert_eq(seen_sides.size(), 2, "one unit of each side")


func test_normal_unit_keeps_the_shared_base_material() -> void:
	var u := _wave_units()[0]
	var mats := _materials(_view(u, false))
	var found := false
	for mesh_name: String in mats:
		for m: Material in mats[mesh_name]:
			assert_false(m.resource_name.ends_with("_super_body"), "%s %s" % [u.def_id, mesh_name])
			found = found or _body_names().has(m.resource_name)
	assert_true(found)


func test_team_marker_is_untouched_by_the_super_paint() -> void:
	var u := _wave_units()[0]
	var sup := _view(u, true)
	var normal := _view(u, false)
	assert_not_null(sup._marker)
	var a := sup._marker.get_active_material(0)
	var b := normal._marker.get_active_material(0)
	assert_eq(a.resource_name, b.resource_name)
	assert_false(_body_names().has(a.resource_name))
	assert_true(sup.marker_shown())


func test_the_super_material_is_shared_between_units() -> void:
	# one shared super material per atlas (units_de / units_de2 / units_us / units_us2), not one per unit
	var first: Dictionary = {}   # super material name -> the material
	for u in _wave_units():
		if (_db.view("models")["units"][u.def_id] as Dictionary).has("tint"):
			continue   # (a tinted entry wears a tinted copy of the super paint: tests/unit/test_wave_unit_models.gd)
		var v := _view(u, true)
		for n in v.hull_root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var m := mi.get_active_material(s)
				if m.resource_name.ends_with("_super_body"):
					if not first.has(m.resource_name):
						first[m.resource_name] = m
					assert_same(m, first[m.resource_name], "one shared super material per atlas (%s)" % m.resource_name)
	assert_gt(first.size(), 0)


func test_missing_super_paint_key_changes_nothing() -> void:
	var u := _wave_units()[0]
	u.super_wave = true
	var models := (_db.view("models") as Dictionary).duplicate(true)
	models.erase("super_paint")
	var v: UnitView = autofree(UnitView.new())
	add_child(v)
	v.setup(u, models, _db.view("world")["tank"], true)
	for mesh_name: String in _materials(v):
		for m: Material in _materials(v)[mesh_name]:
			assert_false(m.resource_name.ends_with("_super_body"))
