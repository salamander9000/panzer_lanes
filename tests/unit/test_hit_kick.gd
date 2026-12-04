extends GutTest
## HitKick (ADR 0055): the camera kick of a hit on the own tank by source; `splash` = the blast of an enemy tank's deployed gun
## (`effects.json` `shake.own_hit_source_mult.splash`). Pure function, data from the real effects.json.

var _shake: Dictionary


func before_all() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	_shake = db.view("effects")["shake"]


func test_splash_source_is_a_scaled_tank_kick() -> void:
	var mult := float((_shake["own_hit_source_mult"] as Dictionary)["splash"])
	assert_gt(mult, 0.0, "a splash kicks")
	assert_lt(mult, 1.0, "lighter than a direct hit")
	for cal: float in [37.0, 75.0, 150.0]:
		var direct := HitKick.trauma(_shake, cal, "pen", "tank")
		var splash := HitKick.trauma(_shake, cal, "pen", "splash")
		assert_almost_eq(splash, minf(direct * mult, 1.0), 0.0001, "splash = tank kick x mult (%d mm)" % int(cal))
		assert_lt(splash, direct + 0.0001, "never harder than a direct hit")


func test_splash_keeps_the_minimum_kick_by_result() -> void:
	var mult := float((_shake["own_hit_source_mult"] as Dictionary)["splash"])
	for result: String in ["pen", "partial", "chip", "ricochet"]:
		var floor_kick := float((_shake["own_hit_min"] as Dictionary)[result]) * mult
		assert_gte(HitKick.trauma(_shake, 1.0, result, "splash"), floor_kick - 0.0001, "a tiny gun still gives the floor (%s)" % result)


func test_splash_zero_mult_is_no_kick_and_unit_stays_zero() -> void:
	var shake: Dictionary = _shake.duplicate(true)
	(shake["own_hit_source_mult"] as Dictionary)["splash"] = 0.0
	assert_eq(HitKick.trauma(shake, 150.0, "pen", "splash"), 0.0, "0 = no kick")
	assert_eq(HitKick.trauma(_shake, 150.0, "pen", "unit"), 0.0, "a wave unit's hit still does not kick")
	assert_gt(HitKick.trauma(_shake, 150.0, "pen", "tank"), 0.0, "a direct tank hit still does")
