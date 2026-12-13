extends GutTest
## The modular playground garage scene (game/garage/playground.gd): UI state follows the sim (`ModularPlayground`), the pending build is shown
## as a model, blocked options explain themselves, Apply says what it buys, faction / casemate / saves work, the view data is sound.
## Headless-safe (it builds the scene, no rendering is needed).

const SCENE: String = "res://game/garage/playground.tscn"
const VIEW: String = "res://data/view/garage_playground.json"


func _scene() -> ModularPlaygroundScene:
	var s := (load(SCENE) as PackedScene).instantiate() as ModularPlaygroundScene
	add_child_autofree(s)
	return s


func _source_mesh(id: String, node_name: String) -> Mesh:
	var root := (load(GarageBuilder.scene_path(id)) as PackedScene).instantiate()
	var mesh := (root.find_child(node_name, true, false) as MeshInstance3D).mesh
	root.free()
	return mesh


func _view() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(VIEW)) as Dictionary


func test_scene_starts_with_the_starter_build_and_a_model() -> void:
	var s := _scene()
	assert_not_null(s.tank_model())
	assert_eq(s.playground().pending(), s.playground().starter_build())
	assert_eq(s.model_ids(), {"hull": "pz3", "turret": "pz3", "gun": "pz3", "casemate": false})
	assert_true(s.tier_button("hull", 0).text.contains("equipped"))
	assert_true(s.apply_button().disabled, "nothing to apply at the start")
	assert_eq(s.apply_button().text, "Apply (no changes)")


func test_selecting_a_turret_changes_the_model_and_the_stats() -> void:
	var s := _scene()
	assert_true(s.select_option("turret", "heavy", 3))
	assert_eq(s.model_ids()["turret"], "tiger1")   # axis heavy T3 is the Tiger I
	var turret := s.tank_model().find_child("Turret", true, false) as MeshInstance3D
	assert_eq(turret.mesh, _source_mesh("tiger1", "Turret"))
	assert_eq(turret.get_meta("garage_source"), "tiger1")
	var prot := s.stat_row("protection")
	assert_true(prot[2].begins_with("+"), "protection rises: " + prot[2])
	var vision := s.stat_row("vision")
	assert_ne(vision[0], vision[1])
	assert_true(s.tier_button("turret", 3).text.contains("pending"))
	assert_false(s.select_option("turret", "heavy", 9), "an unknown tier is refused")


func test_blocked_heavy_gun_is_disabled_with_a_visible_reason() -> void:
	var s := _scene()
	s.select_option("turret", "light", 0)
	var heavy := s.family_button("gun", "heavy")
	assert_true(heavy.disabled)
	assert_true(heavy.tooltip_text.contains("heavy gun"), heavy.tooltip_text)
	assert_true(s.slot_note("gun").contains("Light turret cannot carry a heavy gun"), s.slot_note("gun"))
	assert_false(s.family_button("gun", "medium").disabled)
	assert_eq(s.playground().pending()["gun"]["family"], "medium")
	# medium turret again: no block, no note about it
	s.select_option("turret", "medium", 0)
	assert_false(s.family_button("gun", "heavy").disabled)
	assert_false(s.slot_note("gun").contains("cannot carry"))


func test_apply_label_and_state_follow_cost_and_validity() -> void:
	var s := _scene()
	# sandbox: a change is free
	s.select_option("hull", "heavy", 2)
	assert_eq(s.apply_button().text, "Apply (free)")
	assert_false(s.apply_button().disabled)
	# demo: a change costs gold, said in the label
	s.set_mode("demo")
	s.select_option("hull", "heavy", 2)
	s.select_option("turret", "heavy", 0)
	var cost := int(s.playground().purchase_cost(s.playground().pending())["gold"])
	assert_gt(cost, 0)
	assert_eq(s.apply_button().text, "Apply & buy: %d gold" % cost)
	assert_true(s.purchase_text().contains("Total: %d gold" % cost), s.purchase_text())
	# invalid: over capacity (light hull with the starter parts) disables Apply and says why
	s.select_option("hull", "light", 0)
	assert_true(s.apply_button().disabled)
	assert_true(s.apply_note().contains("Over capacity"), s.apply_note())
	assert_true(s.check_text().contains("Over capacity"), s.check_text())
	assert_true(s.cp_text().contains("OVER"), s.cp_text())
	# not enough gold
	s.revert()
	s.select_option("hull", "heavy", 5)
	s.select_option("turret", "heavy", 5)
	assert_true(s.apply_button().disabled)
	assert_true(s.apply_note().contains("gold"), s.apply_note())


func test_apply_buys_and_equips() -> void:
	var s := _scene()
	s.set_mode("demo")
	var gold := s.playground().gold()
	s.select_option("hull", "heavy", 1)
	s.select_option("turret", "heavy", 0)
	s.select_option("gun", "medium", 0)
	var cost := int(s.playground().purchase_cost(s.playground().pending())["gold"])
	var res := s.apply()
	assert_true(res["ok"], str(res))
	assert_eq(s.playground().gold(), gold - cost)
	assert_eq(s.playground().equipped(), s.playground().pending())
	assert_true(s.tier_button("hull", 1).text.contains("equipped"))
	assert_true(s.apply_button().disabled)


func test_faction_toggle_keeps_the_build_and_swaps_models() -> void:
	var s := _scene()
	s.select_option("hull", "heavy", 3)
	s.select_option("gun", "heavy", 1)
	var before := s.playground().pending()
	var axis := s.model_ids()
	s.set_faction("allies")
	assert_eq(s.faction(), "allies")
	assert_eq(s.playground().pending(), before)
	var allies := s.model_ids()
	assert_eq(allies["hull"], "pershing")
	assert_ne(allies["hull"], axis["hull"])
	assert_eq(s.tank_model().get_meta("hull_id"), "pershing")


func test_casemate_removes_the_turret_and_shows_the_proxy() -> void:
	var s := _scene()
	assert_not_null(s.tank_model().find_child("Turret", true, false))
	s.set_casemate(true)
	assert_true(s.model_ids()["casemate"])
	assert_eq(s.model_ids()["turret"], "")
	assert_null(s.tank_model().find_child("Turret", true, false), "no turret with the casemate")
	assert_not_null(s.tank_model().find_child("Casemate", true, false))
	assert_not_null(s.tank_model().find_child("Gun", true, false))
	assert_not_null(s.tank_model().find_child("Muzzle", true, false))
	assert_true(s.caption_text().contains("no casemate model"), s.caption_text())
	assert_true(s.tier_button("turret", 0).disabled, "turret choice is locked while the casemate is on")
	assert_true(s.slot_note("turret").contains("Casemate replaces the turret"))
	s.set_casemate(false)
	assert_not_null(s.tank_model().find_child("Turret", true, false))
	assert_null(s.tank_model().find_child("Casemate", true, false))


func test_casemate_is_blocked_on_a_light_hull_with_a_reason() -> void:
	var s := _scene()
	s.select_option("hull", "light", 0)
	assert_true(s.casemate_button().disabled)
	assert_true(s.slot_note("turret").contains("Casemate needs a"), s.slot_note("turret"))
	s.select_option("hull", "medium", 0)
	s.set_casemate(true)
	# with the casemate on, light hulls are blocked
	assert_true(s.family_button("hull", "light").disabled)
	assert_true(s.slot_note("hull").contains("Casemate needs a"), s.slot_note("hull"))


func test_save_recall_delete_round_trip() -> void:
	var s := _scene()
	s.select_option("hull", "heavy", 2)
	s.select_option("turret", "heavy", 1)
	var saved := s.playground().pending()
	s.save_build("")
	assert_eq(s.saves_rows(), 1)
	assert_eq(s.playground().saves()[0]["name"], "Build 1")
	s.save_build("Brawler")
	assert_eq(s.playground().saves()[1]["name"], "Brawler")
	s.revert()
	assert_ne(s.playground().pending(), saved)
	s.recall(0)
	assert_eq(s.playground().pending(), saved)
	assert_eq(s.model_ids()["hull"], "tiger1")
	s.delete_save(0)
	assert_eq(s.saves_rows(), 1)
	assert_eq(s.playground().saves()[0]["name"], "Brawler")
	# the row buttons work the same way
	s.revert()
	s.save_row_buttons(0)[0].pressed.emit()
	assert_eq(s.playground().pending(), saved)


func test_engine_and_radio_have_no_visual_part() -> void:
	var s := _scene()
	assert_true(s.slot_info("engine").contains("no visual part"))
	assert_true(s.slot_info("radio").contains("no visual part"))
	assert_null(s.family_button("engine", "standard"))


func test_stand_in_labels_are_shown() -> void:
	var s := _scene()   # axis medium T0: the Panzer III stands in for it
	assert_true(s.slot_info("hull").contains("(stand-in)"), s.slot_info("hull"))
	s.select_option("hull", "medium", 1)
	assert_false(s.slot_info("hull").contains("(stand-in)"), s.slot_info("hull"))
	s.select_option("hull", "medium", 4)
	assert_true(s.caption_text().contains("Panther model (stand-in)"), s.caption_text())


func test_view_data_never_uses_pz4h_or_variants_and_every_model_has_parts() -> void:
	var text := FileAccess.get_file_as_string(VIEW)
	assert_false(text.contains("pz4h"), "pz4h must not be used")
	assert_false(text.contains("_variants"))
	var v := _view()
	var models: Dictionary = {}
	for fid: String in v["factions"]:
		var fams: Dictionary = v["factions"][fid]["families"]
		assert_eq(fams.keys().size(), 3, fid)
		for family: String in fams:
			var rows: Array = fams[family]
			assert_eq(rows.size(), 6, "%s %s has six tiers" % [fid, family])
			for e: Dictionary in rows:
				models[str(e["model"])] = true
	for id: String in models:
		assert_true(ResourceLoader.exists(GarageBuilder.scene_path(id)), id + " exists")
		assert_true(GarageBuilder.has_parts(id), id + " has Hull / Turret / Gun")
		assert_true((v["names"] as Dictionary).has(id), id + " has a display name")


func test_old_garage_scene_still_loads() -> void:
	var g := (load("res://game/garage/garage.tscn") as PackedScene).instantiate()
	add_child_autofree(g)
	assert_not_null(g)


func _key(code: Key) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.pressed = true
	return k


func test_name_field_focus_is_released_on_save_enter_and_outside_click() -> void:
	var s := _scene()
	var edit := s.name_edit()
	edit.grab_focus()
	assert_true(edit.has_focus(), "the field takes focus")
	# shortcuts do not fire while the field is being edited
	s._unhandled_input(_key(KEY_F))
	assert_eq(s.faction(), "axis")
	s.select_option("hull", "heavy", 1)
	s._unhandled_input(_key(KEY_BACKSPACE))
	assert_eq(s.playground().pending()["hull"]["tier"], 1, "Backspace does not revert while typing")
	# Save releases focus, and then the shortcuts work
	edit.text = "Mine"
	s.save_button().pressed.emit()
	assert_false(edit.has_focus())
	assert_eq(s.playground().saves()[0]["name"], "Mine")
	s._unhandled_input(_key(KEY_F))
	assert_eq(s.faction(), "allies")
	# Enter in the field saves and releases
	edit.grab_focus()
	edit.text = "Second"
	edit.text_submitted.emit("Second")
	assert_false(edit.has_focus())
	assert_eq(s.playground().saves()[1]["name"], "Second")
	assert_eq(edit.text, "")
	# a click outside the field (on a button, the panel, the viewport) releases it
	edit.grab_focus()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = edit.get_global_rect().position - Vector2(50.0, 50.0)
	s._input(click)
	assert_false(edit.has_focus())
	# a click inside it keeps focus; Esc while editing only leaves the field
	edit.grab_focus()
	click.position = edit.get_global_rect().get_center()
	s._input(click)
	assert_true(edit.has_focus())
	s._unhandled_input(_key(KEY_ESCAPE))
	assert_false(edit.has_focus())


func test_camera_framing_covers_the_whole_model_with_its_gun() -> void:
	var s := _scene()
	# a heavy hull with a heavy gun: the long assembly is measured around the rotation axis
	s.select_option("hull", "heavy", 3)
	s.select_option("gun", "heavy", 3)
	assert_gt(s.fit_radius(), 4.0)
	var model := s.tank_model()
	var muzzle := model.find_child("Muzzle", true, false) as Node3D
	var local := model.transform * model.to_local(muzzle.global_position)
	assert_lte(Vector2(local.x, local.z).length(), s.fit_radius() + 0.01, "the muzzle is inside the fitted radius")
