extends GutTest
## The modular playground garage scene (game/garage/playground.gd): UI state follows the sim (`ModularPlayground`), the pending build is shown
## as a model, blocked options explain themselves, Apply says what it buys, faction / casemate / saves work, the view data is sound.
## Headless-safe (it builds the scene, no rendering is needed).

const SCENE: String = "res://game/garage/playground.tscn"
const VIEW: String = "res://data/view/garage_playground.json"
const T = preload("res://tests/unit/garage_tiers.gd")


func _scene() -> ModularPlaygroundScene:
	var s := (load(SCENE) as PackedScene).instantiate() as ModularPlaygroundScene
	add_child_autofree(s)
	return s


## The scene over a view with a synthetic placeholder tier (stand-ins and the wedge proxy), whatever the data still has.
func _placeholder_scene() -> ModularPlaygroundScene:
	var s := _scene()
	s._art = GarageArt.new(T.placeholder_view(s._art.view()))
	s._model_key = ""
	s._refresh()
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
	assert_eq(s.model_ids(), {"hull": "pz2", "turret": "pz2", "gun": "pz2", "casemate": false})
	assert_true(s.tier_button("hull", 0).text.contains("equipped"))
	assert_true(s.tier_button("hull", 0).text.begins_with("Starter"), s.tier_button("hull", 0).text)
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
	assert_eq(s.playground().pending()["gun"]["family"], "light")
	# medium turret instead: no block, no note about it
	s.select_option("turret", "medium", 1)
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
	s.select_option("turret", "heavy", 1)
	var cost := int(s.playground().purchase_cost(s.playground().pending())["gold"])
	assert_gt(cost, 0)
	assert_eq(s.apply_button().text, "Apply & buy: %d gold" % cost)
	assert_true(s.purchase_text().contains("Total: %d gold" % cost), s.purchase_text())
	# invalid: over capacity (light hull, big gun) disables Apply and says why
	s.select_option("hull", "light", 0)
	s.select_option("turret", "light", 0)
	s.select_option("gun", "medium", 5)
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
	s.select_option("turret", "heavy", 1)
	s.select_option("gun", "medium", 1)
	var cost := int(s.playground().purchase_cost(s.playground().pending())["gold"])
	assert_eq(cost, 300 + 150 + 100, "T1 of each, no T0 charged")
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
	var s := _placeholder_scene()
	s.select_option("hull", "medium", 1)   # the casemate needs a medium or heavy hull
	assert_not_null(s.tank_model().find_child("Turret", true, false))
	s.set_casemate(true)
	assert_true(s.model_ids()["casemate"])
	assert_eq(s.model_ids()["turret"], "")
	assert_not_null(s.tank_model().find_child("Turret", true, false), "the StuG III casemate (medium T1) is the stug3 model with its own mantlet node")
	assert_null(s.tank_model().find_child("Casemate", true, false), "real art, no wedge")
	assert_eq(s.model_ids()["hull"], "stug3", "the real casemate replaces the hull")
	assert_eq(s.art_ids()["casemate"], "stug3")
	assert_true(s.caption_text().contains("StuG III"), s.caption_text())
	s.select_option("hull", "heavy", 1)   # the early heavy casemate is a garage-only game-design model
	assert_eq(s.art_ids()["casemate"], "gx_ax_heavy1_cm")
	assert_null(s.tank_model().find_child("Casemate", true, false), "real art, no wedge")
	assert_true(s.caption_text().contains("Early heavy casemate (game design)"), s.caption_text())
	s.select_option("hull", "heavy", T.PLACEHOLDER_TIER)   # a placeholder tier has no casemate art: the wedge proxy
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
	s.select_option("hull", "medium", 1)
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
	assert_eq(s.model_ids()["hull"], "gx_ax_heavy2")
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
	var s := _placeholder_scene()   # axis light T0 starter: the Panzer II itself
	assert_false(s.slot_info("hull").contains("(stand-in"), s.slot_info("hull"))
	s.select_option("hull", "light", 1)   # T1 light has its own (game design) model now
	assert_false(s.slot_info("hull").contains("(stand-in"), s.slot_info("hull"))
	assert_true(s.slot_info("hull").contains("Panzer II Patrol (game design)"), s.slot_info("hull"))
	s.select_option("hull", "light", T.PLACEHOLDER_TIER)   # a placeholder tier keeps the labels
	assert_true(s.slot_info("hull").contains("(stand-in: later tier, art not built)"), s.slot_info("hull"))
	s.select_option("hull", "medium", 1)
	assert_false(s.slot_info("hull").contains("(stand-in"), s.slot_info("hull"))
	s.select_option("hull", "medium", T.PLACEHOLDER_TIER)
	assert_true(s.caption_text().contains("Panther model (stand-in: later tier, art not built)"), s.caption_text())


func test_view_data_never_uses_pz4h_and_every_entry_resolves_to_real_nodes() -> void:
	var text := FileAccess.get_file_as_string(VIEW)
	assert_false(text.contains("pz4h"), "pz4h must not be used")
	var v := _view()
	var models: Dictionary = {}
	var named: Dictionary = {}
	for fid: String in v["factions"]:
		var fac: Dictionary = v["factions"][fid]
		assert_false(fac.has("families"), "the legacy per-family block is gone")
		assert_eq((fac["gun"] as Dictionary).keys().size(), 5, fid)
		for slot: String in ["hull", "turret", "gun"]:
			assert_true((fac["starter"][slot] as Dictionary).has("model"), "%s starter %s" % [fid, slot])
			for family: String in fac[slot]:
				assert_eq((fac[slot][family] as Array).size(), 6, "%s %s %s: tiers 0..5, index 0 null" % [fid, slot, family])
				assert_null(fac[slot][family][0], "T0 exists only as the starter")
				for e: Variant in fac[slot][family]:
					if e is Dictionary:
						models[str((e as Dictionary)["model"])] = true
						if (e as Dictionary).has("name"):
							named[str((e as Dictionary)["model"])] = true   # a garage-only model names itself on its entry
						var part := str((e as Dictionary).get("part", ""))
						if part != "":
							assert_false(GarageBuilder.part_of(str(e["model"]), part, slot).is_empty(), "%s: %s of %s is a %s mesh" % [e.get("art_id"), part, e["model"], slot])
	for id: String in models:
		assert_true(ResourceLoader.exists(GarageBuilder.scene_path(id)), id + " exists")
		assert_true(GarageBuilder.has_parts(id), id + " has Hull / Turret / Gun")
		assert_true((v["names"] as Dictionary).has(id) or named.has(id), id + " has a display name")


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


# --- gun families (follow-up 2026-12-14) -----------------------------------------------------------------------------------------

func test_the_gun_row_shows_five_family_buttons_with_descs() -> void:
	var s := _scene()
	for f in ["light", "medium", "heavy", "autocannon", "howitzer"]:
		var b := s.family_button("gun", f)
		assert_not_null(b, f)
		assert_eq(b.text, f.capitalize())
		assert_true(b.tooltip_text.contains(s.playground().family_desc("gun", f)), "%s tooltip has its desc" % f)
	assert_eq(s.slot_desc("gun"), "Quick, light shots", "the pending family's desc is visible")
	s.select_option("gun", "autocannon", 1)
	assert_eq(s.slot_desc("gun"), "Rapid bursts, low damage per hit")
	assert_eq(s.slot_desc("turret"), "Fast traverse; only mount for autocannons")
	s.select_option("turret", "medium", 1)
	assert_eq(s.slot_desc("turret"), "Flexible: carries light, medium or heavy guns, less CP than heavy")
	s.select_option("gun", "howitzer", 1)
	assert_eq(s.slot_desc("gun"), "Slow arcing shells with splash")
	s.select_option("hull", "medium", 1)
	assert_eq(s.slot_desc("hull"), "Balanced; can carry a casemate")


func test_the_gun_buttons_wrap_inside_the_left_panel() -> void:
	var s := _scene()
	await get_tree().process_frame
	await get_tree().process_frame
	var panel := s.get_node("Ui/Root").find_child("LeftPanel", true, false) as Control
	var rect := panel.get_global_rect()
	for f in ["light", "medium", "heavy", "autocannon", "howitzer"]:
		var b := s.family_button("gun", f)
		assert_true(rect.encloses(b.get_global_rect()), "%s button lies inside the left panel (%s in %s)" % [f, b.get_global_rect(), rect])
		assert_gte(b.size.x, 80.0, "%s button is wide enough to read" % f)
	var rows: Dictionary = {}
	for f in ["light", "medium", "heavy", "autocannon", "howitzer"]:
		rows[snappedf(s.family_button("gun", f).get_global_rect().position.y, 1.0)] = true
	assert_eq(rows.size(), 2, "five buttons wrap into two rows")


func test_blocked_gun_and_turret_buttons_explain_themselves_before_any_purchase() -> void:
	var s := _scene()
	s.set_mode("demo")
	var gold := s.playground().gold()
	# light turret pending: heavy and howitzer blocked with a reason and a hint, autocannon open
	s.select_option("turret", "light", 0)
	for f in ["heavy", "howitzer"]:
		assert_true(s.family_button("gun", f).disabled, f)
		assert_true(s.family_button("gun", f).tooltip_text.contains("Blocked"), s.family_button("gun", f).tooltip_text)
	assert_false(s.family_button("gun", "autocannon").disabled)
	assert_true(s.slot_note("gun").contains("Howitzer needs a heavy turret or a casemate"), s.slot_note("gun"))
	assert_true(s.slot_note("gun").contains("Pick a heavy turret first"), s.slot_note("gun"))
	# medium turret: autocannon and howitzer blocked
	s.select_option("turret", "medium", 1)
	assert_true(s.family_button("gun", "autocannon").disabled)
	assert_true(s.family_button("gun", "howitzer").disabled)
	assert_false(s.family_button("gun", "heavy").disabled)
	assert_true(s.slot_note("gun").contains("Autocannon needs a light turret"), s.slot_note("gun"))
	# heavy turret: only the autocannon blocked
	s.select_option("turret", "heavy", 1)
	assert_true(s.family_button("gun", "autocannon").disabled)
	assert_false(s.family_button("gun", "howitzer").disabled)
	# casemate on (medium hull): autocannon blocked with a reason, howitzer open
	s.select_option("hull", "medium", 1)
	s.select_option("turret", "medium", 1)
	s.set_casemate(true)
	assert_true(s.family_button("gun", "autocannon").disabled)
	assert_false(s.family_button("gun", "howitzer").disabled)
	assert_true(s.family_button("gun", "autocannon").tooltip_text.contains("casemate"), s.family_button("gun", "autocannon").tooltip_text)
	assert_eq(s.playground().gold(), gold, "looking at blocked options costs nothing")


func test_a_pending_gun_blocks_the_turret_and_casemate_buttons_with_reasons() -> void:
	var s := _scene()
	s.set_mode("demo")
	s.select_option("hull", "medium", 1)   # a medium hull: the casemate can be asked about
	s.select_option("turret", "light", 0)
	s.select_option("gun", "autocannon", 1)
	assert_true(s.family_button("turret", "medium").disabled)
	assert_true(s.family_button("turret", "heavy").disabled)
	assert_false(s.family_button("turret", "light").disabled)
	assert_true(s.casemate_button().disabled, "casemate cannot carry an autocannon")
	assert_true(s.casemate_button().tooltip_text.contains("Switch the gun first"), s.casemate_button().tooltip_text)
	assert_true(s.slot_note("turret").contains("Switch the gun first"), s.slot_note("turret"))
	assert_eq(s.playground().pending()["turret"]["family"], "light", "nothing was swapped for the player")
	# the way out is single clicks through an intermediate gun: medium gun, heavy turret, howitzer
	s.select_option("gun", "medium", 1)
	assert_false(s.family_button("turret", "heavy").disabled)
	s.select_option("turret", "heavy", 1)
	s.select_option("gun", "howitzer", 1)
	# howitzer pending: light and medium turrets blocked, heavy open
	assert_true(s.family_button("turret", "light").disabled)
	assert_true(s.family_button("turret", "medium").disabled)
	assert_false(s.family_button("turret", "heavy").disabled)
	assert_false(s.casemate_button().disabled, "a casemate may carry a howitzer")
	# heavy gun pending: the light turret is blocked (the old rule)
	s.select_option("gun", "heavy", 1)
	assert_true(s.family_button("turret", "light").disabled)
	assert_false(s.family_button("turret", "medium").disabled)


func test_the_casemate_cannot_be_turned_off_while_it_would_leave_a_howitzer_on_a_light_or_medium_turret() -> void:
	var s := _scene()
	s.select_option("hull", "heavy", 1)
	s.select_option("turret", "medium", 1)
	s.select_option("gun", "howitzer", 1)
	s.set_casemate(true)
	assert_true(s.casemate_button().button_pressed)
	assert_true(s.casemate_button().disabled, "off is blocked: the kept medium turret cannot carry it")
	assert_true(s.casemate_button().tooltip_text.contains("Howitzer needs a heavy turret or a casemate"), s.casemate_button().tooltip_text)
	assert_true(s.slot_note("turret").contains("cannot be turned off"), s.slot_note("turret"))
	assert_true(s.playground().pending()["casemate"], "still on")
	s.select_option("gun", "heavy", 1)
	assert_false(s.casemate_button().disabled)
	s.set_casemate(false)
	assert_false(s.playground().pending()["casemate"])


func test_every_option_says_gold_cp_and_capacity_before_apply() -> void:
	var s := _scene()
	s.set_mode("demo")
	s.select_option("turret", "light", 0)
	s.select_option("hull", "light", 1)   # capacity 12
	s.select_option("gun", "autocannon", 3)
	var cost := s.slot_cost("gun")
	assert_true(cost.contains("buy 590 gold"), cost)
	assert_true(cost.contains("affordable"), cost)
	assert_true(cost.contains("7 CP"), cost)
	assert_true(cost.contains("(+5)"), cost)   # 7 CP against the equipped light gun T0 (2 CP)
	assert_true(cost.contains("fits"), cost)
	# not affordable
	s.select_option("gun", "howitzer", 5)
	assert_true(s.slot_cost("gun").contains("buy 2420 gold"), s.slot_cost("gun"))
	s.select_option("hull", "heavy", 5)
	assert_true(s.slot_cost("gun").contains("NOT ENOUGH") or s.slot_cost("gun").contains("affordable"), s.slot_cost("gun"))
	# over capacity is named
	s.revert()
	s.select_option("gun", "medium", 5)
	assert_true(s.slot_cost("gun").contains("OVER capacity"), s.slot_cost("gun"))
	# hovering an option describes that option, leaving restores the pending one
	s.revert()
	s.hover_option("gun", "howitzer", 2)
	assert_true(s.slot_cost("gun").contains("Howitzer T2"), s.slot_cost("gun"))
	assert_true(s.slot_cost("gun").contains("BLOCKED") or s.slot_cost("gun").contains("buy "), s.slot_cost("gun"))
	assert_eq(s.slot_desc("gun"), "Slow arcing shells with splash")
	s.clear_hover()
	assert_true(s.slot_cost("gun").begins_with("equipped"), s.slot_cost("gun"))
	# sandbox says free
	s.set_mode("sandbox")
	s.select_option("gun", "howitzer", 4)
	assert_true(s.slot_cost("gun").contains("free (sandbox)"), s.slot_cost("gun"))


func test_an_unaffordable_new_gun_build_cannot_be_applied_and_buys_nothing() -> void:
	var s := _scene()
	s.set_mode("demo")
	s.select_option("hull", "heavy", 3)
	s.select_option("turret", "heavy", 1)
	s.select_option("gun", "howitzer", 5)   # 1700 + 150 + 2420 > 3000
	assert_true(s.apply_button().disabled)
	assert_true(s.apply_note().contains("gold"), s.apply_note())
	var gold := s.playground().gold()
	var res := s.apply()
	assert_false(res["ok"])
	assert_eq(s.playground().gold(), gold)
	assert_eq(s.playground().owned_max_tier("gun", "howitzer"), 0)
	assert_eq(s.playground().equipped(), s.playground().starter_build())


func test_a_recalled_incompatible_build_shows_reasons_and_cannot_be_applied() -> void:
	var s := _scene()
	s.set_mode("demo")
	s.select_option("turret", "medium", 1)
	s.select_option("gun", "autocannon", 1)
	s.save_build("Bad")
	s.revert()
	s.recall(0)
	assert_true(s.apply_button().disabled)
	assert_true(s.apply_note().contains("Autocannon needs a light turret"), s.apply_note())
	assert_true(s.check_text().contains("Pick a light turret first"), s.check_text())
	var gold := s.playground().gold()
	assert_false(s.apply()["ok"])
	assert_eq(s.playground().gold(), gold)
	assert_eq(s.playground().equipped(), s.playground().starter_build())
	# the fix is one click away and nothing paid happened on the way
	s.select_option("turret", "light", 0)
	assert_false(s.apply_button().disabled, s.apply_note())
	s.revert()
	assert_eq(s.playground().pending(), s.playground().starter_build())


func test_new_family_models_are_stand_ins_per_faction_and_the_faction_toggle_keeps_the_build() -> void:
	var s := _placeholder_scene()
	s.select_option("turret", "light", 0)
	s.select_option("gun", "autocannon", 1)
	assert_eq(s.model_ids()["gun"], "gx_pz2_patrol")   # autocannon T1: the patrol model's own gun part
	assert_eq(s.art_ids()["gun"], "gx_pz2_patrol.G_ax1")
	assert_false(s.slot_info("gun").contains("(repeat of starter)"), s.slot_info("gun"))
	assert_true(s.caption_text().contains("Light autocannon (game design) model"), s.caption_text())
	var before := s.playground().pending()
	s.set_faction("allies")
	assert_eq(s.playground().pending(), before, "the faction changes models only")
	assert_eq(s.model_ids()["gun"], "stuart")
	s.select_option("turret", "heavy", 1)
	s.select_option("gun", "howitzer", 1)
	assert_eq(s.model_ids()["gun"], "crusader")   # howitzer T1: the Crusader's howitzer part
	assert_eq(s.art_ids()["gun"], "crusader.G01")
	assert_not_null(s.tank_model().find_child("Muzzle", true, false))
	s.select_option("gun", "howitzer", T.PLACEHOLDER_TIER)
	assert_eq(s.model_ids()["gun"], "m7_priest")
	assert_true(s.slot_info("gun").contains("M7 Priest model (stand-in"), s.slot_info("gun"))
	s.set_faction("axis")
	assert_eq(s.model_ids()["gun"], "wespe")
	assert_true(s.slot_info("gun").contains("Wespe model (stand-in"), s.slot_info("gun"))
	s.select_option("gun", "howitzer", 1)
	assert_eq(s.art_ids()["gun"], "pz3.G01")
	assert_false(s.slot_info("gun").contains("(stand-in"), s.slot_info("gun"))


func test_the_casemate_cost_line_has_the_cp_change_and_the_fit_like_the_other_slots() -> void:
	var s := _scene()   # sandbox, light turret equipped (2 CP)
	s.select_option("hull", "medium", 1)   # capacity 17
	s.set_casemate(true)
	var line := s.slot_cost("turret")
	assert_true(line.contains("no gold"), line)
	assert_true(line.contains("4 CP (+2)"), line)   # medium casemate T1 4 CP against the equipped light turret 2 CP
	assert_true(line.contains("build 9/17 CP fits"), line)
	# over capacity is named: a big gun on the small hull
	s.select_option("gun", "heavy", 5)   # 19 CP
	line = s.slot_cost("turret")
	assert_true(line.contains("OVER capacity"), line)
	assert_true(line.contains("build 26/17 CP"), line)
	# a light hull cannot carry it: the line says BLOCKED with the reason
	s.select_option("hull", "light", 0)
	assert_true(s.slot_cost("turret").contains("BLOCKED"), s.slot_cost("turret"))


func test_blocked_notes_name_the_blocked_families_once_per_reason() -> void:
	var s := _scene()
	s.select_option("hull", "medium", 1)   # room for the medium turret and gun below
	s.select_option("turret", "light", 0)
	s.select_option("gun", "autocannon", 1)
	# turret row: medium and heavy share one reason, one line that names both
	assert_true(s.slot_note("turret").contains("Medium, Heavy: Autocannon needs a light turret (Switch the gun first)"), s.slot_note("turret"))
	assert_eq(s.slot_note("turret").count("Autocannon needs a light turret (Switch the gun first)"), 1)
	assert_eq(s.slot_note("turret").count("Medium, Heavy:"), 1, "de-duplicated")
	s.select_option("gun", "medium", 1)
	s.select_option("turret", "medium", 1)
	assert_true(s.slot_note("gun").contains("Autocannon: Autocannon needs a light turret (Pick a light turret first)"), s.slot_note("gun"))
	assert_true(s.slot_note("gun").contains("Howitzer: Howitzer needs a heavy turret or a casemate"), s.slot_note("gun"))


func test_build_check_and_apply_note_use_the_hint_of_the_reasons_own_slot() -> void:
	var s := _scene()
	s.select_option("turret", "medium", 1)
	s.select_option("gun", "autocannon", 1)
	assert_true(s.check_text().contains("Autocannon needs a light turret (Pick a light turret first)"), s.check_text())
	assert_true(s.apply_note().contains("Pick a light turret first"), s.apply_note())
	assert_false(s.check_text().contains("Switch the gun first"), "the mount-side hint is not the build's fix")
	# a reason without hints stays plain
	s.revert()
	s.select_option("gun", "medium", 5)
	assert_true(s.check_text().contains("Over capacity"), s.check_text())
	assert_false(s.check_text().contains("("), s.check_text())


# --- one starter per slot (ADR 0065) ------------------------------------------------------------------------------------------------

func test_the_t0_button_of_every_slot_is_the_starter() -> void:
	var s := _scene()
	s.set_mode("demo")
	for slot in ["hull", "turret", "gun", "engine", "radio"]:
		var b := s.tier_button(slot, 0)
		assert_true(b.text.begins_with("Starter"), "%s: %s" % [slot, b.text])
		assert_true(b.text.contains("equipped"), "the starter is what is equipped at the start (%s)" % slot)
		assert_false(b.disabled, slot)
		assert_eq(s.tier_button(slot, 1).text.split("\n")[0], "T1")


func test_the_starter_button_selects_the_starter_family_whatever_family_is_shown() -> void:
	var s := _scene()
	s.set_mode("demo")
	s.select_option("hull", "heavy", 3)
	s.select_option("turret", "medium", 2)
	s.select_option("gun", "howitzer", 1)
	for slot in ["hull", "turret", "gun"]:
		s.tier_button(slot, 0).pressed.emit()
		assert_eq(s.playground().pending()[slot], {"family": "light", "tier": 0}, "%s: the Starter button selects light T0" % slot)
	assert_eq(s.playground().pending(), s.playground().starter_build())
	# with a medium turret shown, the same button still means the (light) starter, and says why in its tooltip
	s.select_option("turret", "medium", 2)
	var tip := s.tier_button("turret", 0).tooltip_text
	assert_true(tip.contains("Light turret T0"), tip)
	assert_true(tip.contains("Medium turret starts at T1; T0 is the shared starter"), tip)
	assert_false(tip.contains("buy"), "the starter never looks buyable: " + tip)
	assert_eq(s.playground().pending()["turret"], {"family": "medium", "tier": 2}, "looking costs nothing")


func test_a_family_button_at_t0_selects_the_family_t1_and_never_buys() -> void:
	var s := _scene()
	s.set_mode("demo")
	var gold := s.playground().gold()
	for sf: Array in [["hull", "medium"], ["hull", "heavy"], ["turret", "medium"], ["turret", "heavy"], ["gun", "medium"], ["gun", "heavy"], ["gun", "autocannon"], ["gun", "howitzer"]]:
		var slot: String = sf[0]
		s.revert()
		var b := s.family_button(slot, sf[1])
		if b.disabled:   # a gun the starter turret cannot carry: blocked with a reason, not selected
			assert_true(slot == "gun", "%s %s" % sf)
			assert_true(b.tooltip_text.contains("Blocked"), b.tooltip_text)
			continue
		b.pressed.emit()
		assert_eq(s.playground().pending()[slot], {"family": sf[1], "tier": 1}, "%s %s: T0 click selects T1" % sf)
		assert_eq(s.playground().equipped(), s.playground().starter_build(), "nothing was applied")
		assert_eq(s.playground().gold(), gold, "nothing was bought")
		for other in ["hull", "turret", "gun"]:
			if other != slot:
				assert_eq(s.playground().pending()[other], {"family": "light", "tier": 0}, "the other starters stay (%s)" % other)
		assert_true(s.slot_cost(slot).contains("buy"), s.slot_cost(slot))
	# from T3 a family switch keeps the tier
	s.revert()
	s.select_option("hull", "light", 3)
	s.family_button("hull", "heavy").pressed.emit()
	assert_eq(s.playground().pending()["hull"], {"family": "heavy", "tier": 3})
	# the starter family button at T0 stays T0
	s.revert()
	s.family_button("hull", "light").pressed.emit()
	assert_eq(s.playground().pending()["hull"], {"family": "light", "tier": 0})


func test_the_hover_of_a_family_at_t0_describes_its_t1_and_of_the_starter_button_the_starter() -> void:
	var s := _scene()
	s.set_mode("demo")
	s.hover_option("hull", "medium", -1)
	assert_true(s.slot_cost("hull").contains("Medium hull T1"), s.slot_cost("hull"))
	assert_true(s.slot_cost("hull").contains("buy 200 gold"), s.slot_cost("hull"))
	s.select_option("hull", "medium", 2)
	s.hover_option("hull", "", 0)
	assert_true(s.slot_cost("hull").contains("Light hull T0"), s.slot_cost("hull"))
	assert_true(s.slot_cost("hull").contains("equipped"), s.slot_cost("hull"))   # the starter is the equipped part
	s.clear_hover()


func test_a_recalled_old_medium_t0_build_shows_the_reason_and_cannot_be_applied() -> void:
	var s := _scene()
	s.set_mode("demo")
	s.select_option("hull", "medium", 1)
	s.save_build("old")
	s.playground()._saves[0]["build"]["hull"]["tier"] = 0   # an old save from before the starter rule: medium hull T0
	s.revert()
	s.recall(0)
	var gold := s.playground().gold()
	assert_eq(s.playground().pending()["hull"], {"family": "medium", "tier": 0})
	assert_true(s.apply_button().disabled)
	assert_true(s.apply_note().contains("Medium hull starts at T1; T0 is the shared starter"), s.apply_note())
	assert_true(s.slot_note("hull").contains("starts at T1"), s.slot_note("hull"))
	assert_true(s.check_text().contains("starts at T1"), s.check_text())
	assert_true(s.slot_info("hull").contains("does not exist"), s.slot_info("hull"))
	assert_false(s.apply()["ok"])
	assert_eq(s.playground().gold(), gold, "recall and Apply bought nothing")
	assert_eq(s.playground().equipped(), s.playground().starter_build())
	assert_true(s.slot_cost("hull").contains("BLOCKED"), s.slot_cost("hull"))
	assert_false(s.slot_cost("hull").contains("free"), s.slot_cost("hull"))
	# the family button of the shown family is the way out (T1), and so is the Starter button
	s.family_button("hull", "medium").pressed.emit()
	assert_eq(s.playground().pending()["hull"], {"family": "medium", "tier": 1})
	assert_false(s.apply_button().disabled, s.apply_note())


func test_the_tier_row_text_fits_the_buttons_at_1080p() -> void:
	var s := _scene()
	await get_tree().process_frame
	await get_tree().process_frame
	var panel := s.get_node("Ui/Root").find_child("LeftPanel", true, false) as Control
	var font := ThemeDB.fallback_font
	for slot in ["hull", "turret", "gun", "engine", "radio"]:
		for t in 6:
			var b := s.tier_button(slot, t)
			assert_true(panel.get_global_rect().encloses(b.get_global_rect()), "%s T%d inside the panel" % [slot, t])
			for line in b.text.split("\n"):
				var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
				assert_lte(w, b.size.x - 12.0, "%s T%d line '%s' fits (%f of %f)" % [slot, t, line, w, b.size.x])
