extends GutTest
## Modular garage (design/specs/modular_garage.md): the default mix, all 27 hull / turret / gun combinations on both factions,
## the faction swap keeping the roles, reset. Headless-safe (it builds the scene, no rendering is needed).

const GARAGE_SCENE: String = "res://game/garage/garage.tscn"


func _garage() -> GarageScene:
	var g := (load(GARAGE_SCENE) as PackedScene).instantiate() as GarageScene
	add_child_autofree(g)
	return g


## The mesh of node [param node_name] in a fresh instance of tank [param id]'s base model.
func _source_mesh(id: String, node_name: String) -> Mesh:
	var root := (load(GarageBuilder.scene_path(id)) as PackedScene).instantiate()
	var mesh := (root.find_child(node_name, true, false) as MeshInstance3D).mesh
	root.free()
	return mesh


func test_default_is_tiger_hull_pz2_turret_pz2_gun_on_axis() -> void:
	var g := _garage()
	assert_eq(g.faction(), "axis")
	assert_eq(g.part_ids(), {"hull": "tiger1", "turret": "pz2", "gun": "pz2"})
	var tank := g.tank_model()
	assert_not_null(tank)
	assert_eq(tank.get_meta("hull_id"), "tiger1")
	assert_true(g.readout_text().begins_with("Tiger I hull"), g.readout_text())


func test_every_combination_has_the_right_parts_on_both_factions() -> void:
	var g := _garage()
	var checked := 0
	for faction: String in GarageScene.FACTIONS:
		g.set_faction(faction)
		for hr: String in GarageScene.ROLES:
			for tr: String in GarageScene.ROLES:
				for gr: String in GarageScene.ROLES:
					g.select("hull", hr)
					g.select("turret", tr)
					g.select("gun", gr)
					var ids: Dictionary = g.part_ids()
					assert_eq(ids["hull"], GarageScene.tank_id(faction, hr))
					assert_eq(ids["turret"], GarageScene.tank_id(faction, tr))
					assert_eq(ids["gun"], GarageScene.tank_id(faction, gr))
					var tank: Node = g.tank_model()
					var hull := tank.find_child("Hull", true, false) as MeshInstance3D
					var turret := tank.find_child("Turret", true, false) as MeshInstance3D
					var gun := tank.find_child("Gun", true, false) as MeshInstance3D
					var label := "%s %s/%s/%s" % [faction, hr, tr, gr]
					if hull == null or turret == null or gun == null:
						fail_test("missing node in " + label)
						continue
					assert_eq(hull.mesh, _source_mesh(str(ids["hull"]), "Hull"), "hull mesh " + label)
					assert_eq(turret.mesh, _source_mesh(str(ids["turret"]), "Turret"), "turret mesh " + label)
					# the gun's own mesh, except when its mantlet is wider than the turret (B383): then a narrowed copy with the same surfaces (GarageFit)
					var gun_src := _source_mesh(str(ids["gun"]), "Gun")
					if float((tank.get_meta("garage_fit") as Dictionary)["mantlet_k"]) < 1.0:
						assert_ne(gun.mesh, gun_src, "narrowed gun mesh " + label)
						assert_eq(gun.mesh.get_surface_count(), gun_src.get_surface_count(), "gun surfaces " + label)
					else:
						assert_eq(gun.mesh, gun_src, "gun mesh " + label)
					assert_eq(hull.get_meta("garage_source"), ids["hull"])
					assert_eq(turret.get_meta("garage_source"), ids["turret"])
					assert_eq(gun.get_meta("garage_source"), ids["gun"])
					assert_not_null(tank.find_child("Muzzle", true, false), "muzzle " + label)
					assert_not_null(tank.find_child("TrackL", true, false), "left track " + label)
					assert_not_null(tank.find_child("TrackR", true, false), "right track " + label)
					# exactly one turret and one gun (the hull's own were replaced, not stacked)
					assert_eq(tank.find_children("Turret", "MeshInstance3D", true, false).size(), 1, "one turret " + label)
					assert_eq(tank.find_children("Gun", "MeshInstance3D", true, false).size(), 1, "one gun " + label)
					checked += 1
	assert_eq(checked, 54)


func test_mounts_come_from_the_hull_and_the_turret_model() -> void:
	# Tiger hull + Pz II turret + Pz II gun: the turret sits on the Tiger's own ring, the gun on the Pz II turret's own mount
	var tank := GarageBuilder.build("tiger1", "pz2", "pz2")
	var tiger := (load(GarageBuilder.scene_path("tiger1")) as PackedScene).instantiate()
	var pz2 := (load(GarageBuilder.scene_path("pz2")) as PackedScene).instantiate()
	var turret := tank.find_child("Turret", true, false) as Node3D
	var gun := tank.find_child("Gun", true, false) as Node3D
	assert_eq(turret.transform, (tiger.find_child("Turret", true, false) as Node3D).transform)
	assert_eq(gun.transform, (pz2.find_child("Gun", true, false) as Node3D).transform)
	assert_eq(turret.scale, Vector3.ONE)   # real scale, nothing resized
	assert_eq(gun.scale, Vector3.ONE)
	# the other way round: Pz II hull, Tiger turret, Tiger gun: the Pz II ring, the Tiger's gun mount
	var other := GarageBuilder.build("pz2", "tiger1", "tiger1")
	assert_eq((other.find_child("Turret", true, false) as Node3D).transform, (pz2.find_child("Turret", true, false) as Node3D).transform)
	assert_eq((other.find_child("Gun", true, false) as Node3D).transform, (tiger.find_child("Gun", true, false) as Node3D).transform)
	for n: Node in [tank, tiger, pz2, other]:
		n.free()


func test_faction_toggle_keeps_the_roles() -> void:
	var g := _garage()
	g.set_faction("allies")
	assert_eq(g.part_ids(), {"hull": "pershing", "turret": "stuart", "gun": "stuart"})
	g.select("turret", "medium")
	g.set_faction("axis")
	assert_eq(g.part_ids(), {"hull": "tiger1", "turret": "pz4h", "gun": "pz2"})
	assert_eq(g.role_of("hull"), "heavy")
	assert_eq(g.role_of("turret"), "medium")
	assert_eq(g.role_of("gun"), "light")


func test_reset_restores_the_default() -> void:
	var g := _garage()
	g.set_faction("allies")
	g.select("hull", "light")
	g.select("gun", "heavy")
	g.reset()
	assert_eq(g.faction(), "axis")
	assert_eq(g.part_ids(), {"hull": "tiger1", "turret": "pz2", "gun": "pz2"})
	assert_eq(g.tank_model().get_meta("hull_id"), "tiger1")


func test_selecting_the_same_option_or_an_unknown_one_changes_nothing() -> void:
	var g := _garage()
	var before := g.tank_model()
	g.select("hull", "heavy")
	g.select("hull", "super")
	g.select("wheels", "light")
	g.set_faction("axis")
	g.set_faction("neutral")
	assert_same(g.tank_model(), before)
	assert_eq(g.part_ids(), {"hull": "tiger1", "turret": "pz2", "gun": "pz2"})


func test_option_labels_are_shared_and_come_from_the_data() -> void:
	var g := _garage()
	assert_eq(g.option_label("light"), "Light · Tier 0")
	assert_eq(g.option_label("medium"), "Medium · Tier 2")
	assert_eq(g.option_label("heavy"), "Heavy · Tier 3")
	assert_eq(g.tank_name("tiger1"), "Tiger I")
	# every allied counterpart has the same role and tier as the Axis one
	for role: String in GarageScene.ROLES:
		var axis: Dictionary = g._db.tank(GarageScene.tank_id("axis", role))
		var allies: Dictionary = g._db.tank(GarageScene.tank_id("allies", role))
		assert_eq(allies.get("role"), axis.get("role"), role)
		assert_eq(allies.get("tier"), axis.get("tier"), role)


func test_all_six_models_have_the_parts_the_garage_needs() -> void:
	for faction: String in GarageScene.FACTIONS:
		for role: String in GarageScene.ROLES:
			assert_true(GarageBuilder.has_parts(GarageScene.tank_id(faction, role)), "%s %s" % [faction, role])

