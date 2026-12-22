extends GutTest
## GarageKits (design/specs/modular_garage.md "Kits (as built)", bug B382): the garage draws the `Kit_*` parts the match draws on the shown
## hull / turret variant of the same model, with the glb transforms and the metas the Allied olive pass reads.

const T = preload("res://tests/unit/garage_tiers.gd")

var _art: GarageArt


func before_each() -> void:
	_art = GarageArt.new()


func _b(hull: Array, turret: Array, gun: Array, casemate: bool = false) -> Dictionary:
	return {"hull": {"family": hull[0], "tier": hull[1]}, "turret": {"family": turret[0], "tier": turret[1]},
		"gun": {"family": gun[0], "tier": gun[1]}, "engine": {"family": "standard", "tier": 0}, "radio": {"family": "standard", "tier": 0},
		"casemate": casemate}


func _kits_under(tank: Node3D, node_name: String) -> Array[String]:
	var out: Array[String] = []
	var n := tank.find_child(node_name, true, false)
	if n == null:
		return out
	for c: Node in n.get_children():
		if c.has_meta("garage_kit"):
			out.append(String(c.name))
	out.sort()
	return out


func _count(n: Node) -> int:
	var total := 1
	for c: Node in n.get_children():
		total += _count(c)
	return total


func test_jagdpanzer_iv_casemate_gets_its_skirts_and_no_turret_skirt() -> void:
	var tank := _art.build("axis", _b(["medium", 2], ["medium", 2], ["medium", 2], true))
	assert_not_null(tank)
	# the match draws jagdpanzer_iv hull_3: schuerzen_hull + schuerzen_turret; the casemate has no turret skirt (no_kit_parts)
	assert_eq(_kits_under(tank, "Hull"), ["Kit_schuerzen_hull_jagdpanzer_iv"] as Array[String])
	assert_eq(_kits_under(tank, "Turret"), [] as Array[String])
	var parts := VariantAssembly.load_parts("res://assets/models/tanks/pz4g_variants.glb")
	var kit := tank.find_child("Kit_schuerzen_hull_jagdpanzer_iv", true, false) as MeshInstance3D
	assert_eq(kit.mesh, parts["Kit_schuerzen_hull_jagdpanzer_iv"]["mesh"])
	assert_eq(kit.transform, parts["Kit_schuerzen_hull_jagdpanzer_iv"]["transform"])
	assert_eq(kit.get_parent().name, &"Hull")
	tank.free()


func test_base_pz4g_gets_the_kits_its_hull_steps_list() -> void:
	var tank := _art.build("axis", _b(["medium", 2], ["medium", 2], ["medium", 2]))
	assert_eq(_kits_under(tank, "Hull"), ["Kit_front_plates", "Kit_schuerzen_hull", "Kit_track_links"] as Array[String])
	assert_eq(_kits_under(tank, "Turret"), ["Kit_schuerzen_turret"] as Array[String])
	assert_eq((tank.find_child("Kit_schuerzen_turret", true, false) as Node).get_parent().name, &"Turret")
	tank.free()


func test_a_pz4_turret_on_a_tiger_hull_brings_only_its_own_turret_kit() -> void:
	var tank := _art.build("axis", _b(["heavy", 3], ["medium", 2], ["light", 2]))
	assert_eq(_node_meta(tank, "Hull", "garage_source"), "tiger1")
	assert_eq(_node_meta(tank, "Turret", "garage_source"), "pz4g")
	assert_eq(_kits_under(tank, "Hull"), [] as Array[String], "no Pz IV hull kit on a Tiger hull")
	assert_eq(_kits_under(tank, "Turret"), ["Kit_schuerzen_turret"] as Array[String])
	tank.free()
	# and the other way round: a Tiger turret on a Pz IV hull has no kit, the Pz IV hull keeps its own
	var t2 := _art.build("axis", _b(["medium", 2], ["heavy", 3], ["light", 2]))
	assert_eq(_kits_under(t2, "Hull"), ["Kit_front_plates", "Kit_schuerzen_hull", "Kit_track_links"] as Array[String])
	assert_eq(_kits_under(t2, "Turret"), [] as Array[String])
	t2.free()


func _node_meta(tank: Node3D, node_name: String, key: String) -> String:
	return str(tank.find_child(node_name, true, false).get_meta(key))


func test_kits_carry_the_metas_of_their_model() -> void:
	var tank := _art.build("axis", _b(["medium", 2], ["medium", 2], ["medium", 2]))
	var n := 0
	var todo: Array[Node] = [tank]
	while not todo.is_empty():
		var node: Node = todo.pop_back()
		todo.append_array(node.get_children())
		if node.has_meta("garage_kit"):
			n += 1
			assert_true(bool(node.get_meta("garage_kit")))
			assert_eq(node.get_meta("garage_source"), "pz4g", String(node.name))
			assert_eq(node.get_meta("garage_art_id"), "pz4g", String(node.name))
			assert_true(String(node.name).begins_with("Kit_"))
	assert_eq(n, 4)
	tank.free()


func test_kit_uses_the_variant_of_the_shown_hull_part() -> void:
	# the Sherman: base M4A1 hull = side plates; the M4A2 hull of the same model = its own side plates + track links (order of the data)
	assert_eq(GarageKits.kit_nodes("m4_75", "", "Hull"), PackedStringArray(["Kit_side_plates"]))
	assert_eq(GarageKits.kit_nodes("m4_75", "Hull_m4a2", "Hull"), PackedStringArray(["Kit_side_plates_m4a2", "Kit_track_links_m4a2"]))
	assert_eq(GarageKits.kit_nodes("m4_75", "Hull_m10", "Hull").size(), 0, "no kit for a variant the match draws none on")
	# luchs: the turret variant picks its own plate
	assert_eq(GarageKits.kit_nodes("luchs", "", "Turret"), PackedStringArray(["Kit_front_plates_turret_l"]))
	assert_eq(GarageKits.kit_nodes("luchs", "Turret_l_50", "Turret"), PackedStringArray(["Kit_front_plates_turret_l_50"]))
	assert_eq(GarageKits.kit_nodes("pz4g", "Turret_jagdpanzer_iv", "Turret").size(), 0, "no_kit_parts: a casemate has no turret skirt")


func test_models_without_variants_or_kits_get_nothing() -> void:
	assert_eq(GarageKits.kit_nodes("tiger1", "", "Hull").size(), 0)
	assert_eq(GarageKits.kit_nodes("churchill", "", "Turret").size(), 0)
	assert_eq(GarageKits.kit_nodes("no_such_model", "", "Hull").size(), 0)
	assert_eq(GarageKits.attach(null, {"model": "pz4g"}, {}).size(), 0)


func test_a_build_without_kits_is_unchanged() -> void:
	var with_kits := _art.build("axis", _b(["light", 0], ["light", 0], ["light", 0]))
	var view: Dictionary = _art.view().duplicate(true)
	(view["kits"] as Dictionary)["enabled"] = false
	var without := GarageArt.new(view).build("axis", _b(["light", 0], ["light", 0], ["light", 0]))
	assert_eq(_count(with_kits), _count(without), "a Pz II has no kits: same nodes")
	with_kits.free()
	without.free()
	# the switch removes the kits of a tank that has them
	var off := GarageArt.new(view).build("axis", _b(["medium", 2], ["medium", 2], ["medium", 2]))
	var on := _art.build("axis", _b(["medium", 2], ["medium", 2], ["medium", 2]))
	assert_eq(_count(on) - _count(off), 4)
	off.free()
	on.free()


func test_wedge_proxy_keeps_the_hull_kits_and_has_no_turret_kit() -> void:
	var art := GarageArt.new(T.placeholder_view(_art.view()))
	var tank := art.build("axis", _b(["medium", T.PLACEHOLDER_TIER], ["medium", T.PLACEHOLDER_TIER], ["medium", 2], true))   # Panther hull + wedge proxy (synthetic placeholder)
	assert_not_null(tank.find_child("Casemate", true, false))
	assert_eq(_kits_under(tank, "Hull"), ["Kit_schuerzen_hull"] as Array[String])
	tank.free()


func test_olive_repaint_covers_a_kit_of_a_listed_model() -> void:
	# no UK model has kit parts yet: point the olive pass at a model that has them (the pass reads garage_source, the kit's model)
	var view: Dictionary = _art.view().duplicate(true)
	var paint: Dictionary = view["allied_paint"]
	paint["texture"] = "user://garage_kits_test_%s_%s.png"
	paint["ids"] = ["pz4g"]
	var path := "user://garage_kits_test_pz4g_pz4g.png"
	var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
	img.fill(Color(0.3, 0.28, 0.16))
	img.save_png(path)
	var art := GarageArt.new(view)
	var tank := art.build("axis", _b(["medium", 2], ["medium", 2], ["medium", 2]))
	assert_gt(art.apply_paint(tank, "allies"), 0)
	var kit := tank.find_child("Kit_schuerzen_hull", true, false) as MeshInstance3D
	assert_not_null(kit)
	var painted := false
	for s in kit.mesh.get_surface_count():
		painted = painted or kit.get_surface_override_material(s) != null
	assert_true(painted, "the kit got the olive override")
	tank.free()
	DirAccess.remove_absolute(path)
