extends GutTest
## Validator rules of artillery mode (ADR 0051, design/specs/artillery.md; sim/data/data_db.gd `_check_deployed_block`, the `deploy` ability
## effect, the per-ability `unlock_level`): a gun's `deployed` block, the Deploy configurations, the range rule past the sight. Edits a copy of
## the real data (`EconomyTestUtil.edited_load`).

const GUN := "guns/stuh43_150.json"


func after_each() -> void:
	EconomyTestUtil.cleanup()


func _errors(mutate: Callable) -> PackedStringArray:
	return EconomyTestUtil.edited_load(mutate)["errors"]


func _has(errors: PackedStringArray, parts: Array) -> bool:
	for e in errors:
		var ok := true
		for part: String in parts:
			if not e.contains(part):
				ok = false
		if ok:
			return true
	return false


func _block(files: Dictionary) -> Dictionary:
	return files[GUN]["deployed"]


func test_the_real_data_is_valid() -> void:
	assert_eq(_errors(func(_f: Dictionary) -> void: pass), PackedStringArray())


func test_a_deployed_range_below_the_mobile_one_is_an_error() -> void:
	var e := _errors(func(f: Dictionary) -> void: _block(f)["max_range_m"] = 30)
	assert_true(_has(e, ["deployed.max_range_m", "below the mobile max_range_m"]), str(e))
	# equal to the mobile range is allowed (min range must then be below it)
	assert_eq(_errors(func(f: Dictionary) -> void: _block(f)["max_range_m"] = 40), PackedStringArray())


func test_min_range_at_or_above_max_range_is_an_error() -> void:
	for min_m in [100, 120]:
		var e := _errors(func(f: Dictionary) -> void: _block(f)["min_range_m"] = min_m)
		assert_true(_has(e, ["deployed.min_range_m", "below deployed.max_range_m"]), str(e))


func test_a_max_range_the_shell_cannot_reach_is_an_error() -> void:
	# the arcade gravity 20 x gravity_mult 5.9 at 80 m/s reaches 54 m on flat ground
	var e := _errors(func(f: Dictionary) -> void: _block(f)["gravity_mult"] = 5.9)
	assert_true(_has(e, ["deployed.max_range_m", "unreachable"]), str(e))
	var e2 := _errors(func(f: Dictionary) -> void: _block(f)["max_range_m"] = 120)   # v^2/g = 114 m
	assert_true(_has(e2, ["deployed.max_range_m", "unreachable"]), str(e2))
	# a faster shell reaches it again (and flies steeper at the minimum range)
	assert_eq(_errors(func(f: Dictionary) -> void:
		_block(f)["gravity_mult"] = 5.9
		_block(f)["shell_speed_mps"] = 140
		_block(f)["max_elevation_deg"] = 88), PackedStringArray())


func test_the_high_arc_needs_an_elevation_limit_for_its_steep_angle() -> void:
	var e := _errors(func(f: Dictionary) -> void: _block(f)["max_elevation_deg"] = 70)
	assert_true(_has(e, ["deployed.max_elevation_deg", "steep angle"]), str(e))
	var e2 := _errors(func(f: Dictionary) -> void: _block(f)["min_range_m"] = 0)   # straight up at 0 m
	assert_true(_has(e2, ["deployed.max_elevation_deg", "steep angle"]), str(e2))
	var e3 := _errors(func(f: Dictionary) -> void: _block(f)["max_elevation_deg"] = 90)
	assert_true(_has(e3, ["deployed.max_elevation_deg", "between -90 and 90"]), str(e3))
	# a low-arc deployed gun: the 45 deg limit reaches v^2/g = 114 m, 20 deg only 114 x sin 40 = 73 m
	var e4 := _errors(func(f: Dictionary) -> void:
		_block(f)["high_arc"] = false
		_block(f)["max_elevation_deg"] = 20)
	assert_true(_has(e4, ["deployed.max_range_m", "unreachable"]), str(e4))
	assert_eq(_errors(func(f: Dictionary) -> void:
		_block(f)["high_arc"] = false
		_block(f)["max_elevation_deg"] = 45), PackedStringArray())


func test_negative_splash_and_fractions_out_of_range_are_errors() -> void:
	var e := _errors(func(f: Dictionary) -> void: _block(f)["splash_radius_m"] = -1)
	assert_true(_has(e, ["deployed.splash_radius_m", ">= 0"]), str(e))
	var e2 := _errors(func(f: Dictionary) -> void: _block(f)["splash_damage_frac"] = 1.5)
	assert_true(_has(e2, ["deployed.splash_damage_frac", "between 0 and 1"]), str(e2))
	var e3 := _errors(func(f: Dictionary) -> void: _block(f)["splash_damage_frac"] = -0.1)
	assert_true(_has(e3, ["deployed.splash_damage_frac", "between 0 and 1"]), str(e3))
	var e4 := _errors(func(f: Dictionary) -> void: _block(f)["dispersion_m_per_100m"] = -4)
	assert_true(_has(e4, ["deployed.dispersion_m_per_100m"]), str(e4))
	var e5 := _errors(func(f: Dictionary) -> void: _block(f)["reveal_s"] = -1)
	assert_true(_has(e5, ["deployed.reveal_s"]), str(e5))
	var e6 := _errors(func(f: Dictionary) -> void: _block(f)["damage_mult"] = 0)
	assert_true(_has(e6, ["deployed.damage_mult", "> 0"]), str(e6))
	var e7 := _errors(func(f: Dictionary) -> void: _block(f).erase("high_arc"))
	assert_true(_has(e7, ["deployed.high_arc", "missing required key"]), str(e7))
	# boundaries are fine: no splash at all, a full-damage edge
	assert_eq(_errors(func(f: Dictionary) -> void:
		_block(f)["splash_radius_m"] = 0
		_block(f)["splash_damage_frac"] = 1.0
		_block(f)["reveal_s"] = 0), PackedStringArray())


func test_a_blast_needs_an_he_gun() -> void:
	var e := _errors(func(f: Dictionary) -> void:
		f[GUN]["default_ammo"] = "ap"
		f[GUN]["ammo"]["ap"] = {"pen_mm": 60, "damage_mult": 1.0})
	assert_true(_has(e, ["deployed.splash_radius_m", "default_ammo must be he"]), str(e))
	# no blast: any ammo is fine
	assert_eq(_errors(func(f: Dictionary) -> void:
		f[GUN]["default_ammo"] = "ap"
		f[GUN]["ammo"]["ap"] = {"pen_mm": 60, "damage_mult": 1.0}
		_block(f)["splash_radius_m"] = 0), PackedStringArray())


func test_the_deployed_range_may_exceed_the_sight_but_a_mobile_gun_may_not() -> void:
	var sight := float(EconomyTestUtil.load_db().rules("sim")["vision"]["default_m"])
	assert_gt(100.0, sight, "the real deployed range (100 m) is past the sight (50 m)")
	assert_eq(_errors(func(_f: Dictionary) -> void: pass), PackedStringArray(), "and the data is valid")
	var e := _errors(func(f: Dictionary) -> void: f[GUN]["max_range_m"] = sight + 10.0)
	assert_true(_has(e, ["guns/stuh43_150.json", "max_range_m", "no gun reaches past the sight"]), str(e))


func test_a_deploy_configuration_needs_the_block_in_every_gun() -> void:
	var e := _errors(func(f: Dictionary) -> void: f[GUN].erase("deployed"))
	assert_true(_has(e, ["brummbaer.json", "abilities.E", "Deploy", "deployed"]), str(e))


func test_the_deploy_ability_entry_is_checked() -> void:
	var e := _errors(func(f: Dictionary) -> void: f["abilities.json"]["abilities"]["deploy"]["params"].erase("deploy_s"))
	assert_true(_has(e, ["abilities.deploy.params.deploy_s", "missing required key"]), str(e))
	var e2 := _errors(func(f: Dictionary) -> void: f["abilities.json"]["abilities"]["deploy"]["params"]["deployed_turn_mult"] = 1.5)
	assert_true(_has(e2, ["deployed_turn_mult", "between 0 and 1"]), str(e2))
	var e3 := _errors(func(f: Dictionary) -> void: f["abilities.json"]["abilities"]["deploy"]["unlock_level"] = 0)
	assert_true(_has(e3, ["abilities.deploy.unlock_level", ">= 1"]), str(e3))
	var e4 := _errors(func(f: Dictionary) -> void: f["abilities.json"]["abilities"]["sprint"]["unlock_level"] = 2)
	assert_eq(e4, PackedStringArray(), "any ability may carry its own unlock level")
	var db := EconomyTestUtil.load_db()
	var ar := AbilityRules.from_db(db, 30)
	assert_eq(ar.unlock_of("deploy", "E"), 1)
	assert_eq(ar.unlock_of("observe", "E"), 3, "the slot's level when the ability has none")
	assert_eq(ar.unlock_of("sprint", "Q"), 1)
