extends GutTest
## The follow camera's default zoom follows the sight (ADR 0043; `camera.json` `follow.default_from_sight`, CameraMath.rects_from_sight, CameraRig.set_sight):
## the sight circle fits the default rectangle on a 16:9 screen for every preset, the data rectangles stay for `long`, and the hull size in pixels.

const V_FOV := 40.0
const PITCH := 55.0
const FOCUS_H := 1.0
const SCREEN := Vector2(2560, 1440)

var _db: DataDB
var _f: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	_db.load_dir("res://data")
	_f = _db.view("camera")["follow"]


func _sight(preset: String) -> float:
	return float(_db.rules("sim")["vision"]["default_m"]) * RangePresets.sight_scale_of(_db, preset)


func _data_rects() -> Dictionary:
	var r: Dictionary = _f["zoom_rects_m"]
	return {"close": Vector2(r["close"][0], r["close"][1]), "default": Vector2(r["default"][0], r["default"][1]), "far": Vector2(r["far"][0], r["far"][1])}


func _rects(preset: String, rule: Dictionary = {}) -> Dictionary:
	var d := _data_rects()
	return CameraMath.rects_from_sight(d["close"], d["default"], _sight(preset), _f["default_from_sight"] if rule.is_empty() else rule)


## Pixels of a 6 m long hull (east-west, at the screen centre) at the default rectangle [param rect] on [member SCREEN].
func _hull_px(rect: Vector2) -> float:
	var aspect := SCREEN.x / SCREEN.y
	var d := CameraMath.fit_distance(rect, FOCUS_H, PITCH, V_FOV, aspect)
	var a := CameraMath.ground_ndc(Vector2(-3.0, 0.0), 0.0, Vector2.ZERO, FOCUS_H, PITCH, d, V_FOV, aspect)
	var b := CameraMath.ground_ndc(Vector2(3.0, 0.0), 0.0, Vector2.ZERO, FOCUS_H, PITCH, d, V_FOV, aspect)
	return (b.x - a.x) * 0.5 * SCREEN.x


func test_the_default_rectangle_holds_the_sight_circle_for_the_fitting_presets() -> void:
	for preset in ["short", "medium"]:
		assert_true(RangePresets.camera_fit(_db, preset), preset)
		var r := _rects(preset)
		var sight := _sight(preset)
		assert_gte(r["default"].y, 2.0 * sight, "%s: as tall as the sight circle" % preset)
		assert_gte(r["default"].x, 2.0 * sight, "%s: and as wide" % preset)
		assert_almost_eq(r["default"].x / r["default"].y, _data_rects()["default"].x / _data_rects()["default"].y, 1e-5, "the data ratio")
		# the 16:9 screen is tight on the rectangle: every point of the circle is on screen
		var aspect := SCREEN.x / SCREEN.y
		var d := CameraMath.fit_distance(r["default"], FOCUS_H, PITCH, V_FOV, aspect)
		for i in 72:
			var a := TAU * float(i) / 72.0
			var n := CameraMath.ground_ndc(Vector2(cos(a), sin(a)) * sight, 0.0, Vector2.ZERO, FOCUS_H, PITCH, d, V_FOV, aspect)
			assert_lte(maxf(absf(n.x), absf(n.y)), 1.0 + 1e-6, "%s: circle point %d on screen at the default zoom" % [preset, i])
		assert_gte(r["far"].x, r["default"].x, "far shows at least the default")
		assert_gte(r["far"].y, 2.0 * sight, "far holds the circle")
		assert_lte(r["close"].x, r["default"].x * float(_f["default_from_sight"]["close_max_frac"]) + 1e-6)
		assert_lte(r["close"].x, _data_rects()["close"].x + 1e-6, "close is never larger than the data's")


func test_rects_are_ordered_and_close_shrinks_with_a_tiny_default() -> void:
	for preset in ["short", "medium"]:
		var r := _rects(preset)
		assert_lt(r["close"].x, r["default"].x)
		assert_lt(r["default"].x, r["far"].x)
	var tiny := CameraMath.rects_from_sight(Vector2(45, 30.5), Vector2(130, 88), 10.0, _f["default_from_sight"])
	assert_almost_eq(tiny["close"].x, tiny["default"].x * 0.5, 1e-5, "a close rectangle that would be larger than half the default is that half")
	assert_lt(tiny["close"].x, 45.0)


func test_the_rig_uses_the_data_rectangles_for_long_and_the_sight_for_the_others() -> void:
	var rig := CameraRig.new()
	rig.setup(_db.view("camera"), _db.view("effects")["shake"])
	var mid := float(_f["zoom_default"])
	var data := _data_rects()
	assert_eq(rig.rect_at(mid), data["default"], "before set_sight: the data")
	rig.set_sight(100.0, RangePresets.camera_fit(_db, "long"))
	assert_eq(rig.rect_at(mid), data["default"], "long: the data rectangles")
	assert_eq(rig.rect_at(1.0), data["far"])
	assert_eq(rig.rect_at(0.0), data["close"])
	rig.set_sight(_sight("short"), true)
	assert_eq(rig.rect_at(mid), _rects("short")["default"], "short: the default follows the sight")
	assert_eq(rig.rect_at(1.0), _rects("short")["far"])
	assert_eq(rig.rect_at(0.0), _rects("short")["close"])
	rig.set_sight(_sight("medium"), true)
	assert_gt(rig.rect_at(mid).x, _rects("short")["default"].x, "medium sees more than short")
	rig.set_sight(100.0, false)   # the next match is a long one again
	assert_eq(rig.rect_at(mid), data["default"])
	rig.free()


func test_the_fit_rule_data_is_sane() -> void:
	var rule: Dictionary = _f["default_from_sight"]
	assert_eq(float(rule["fit_frac"]), 1.0, "the whole sight circle by default")
	for preset in ["short", "medium"]:
		assert_gte(_sight(preset), 50.0 * float(RangePresets.presets(_db)[preset]["range_mult"]), "%s: the sight circle on screen already holds the longest gun reach (50 m x range_mult)" % preset)


## The hull size at the default zoom per preset on 2560 x 1440 (reported to the architect; the experiment's known tension, ADR 0043).
func test_hull_pixels_per_preset() -> void:
	var data_px := _hull_px(_data_rects()["default"])
	var short_px := _hull_px(_rects("short")["default"])
	var medium_px := _hull_px(_rects("medium")["default"])
	print("hull px at 2560x1440, default zoom: long %.1f (data rect), short %.1f (%s), medium %.1f (%s)" % [data_px, short_px, _rects("short")["default"], medium_px, _rects("medium")["default"]])
	assert_between(data_px, 90.0, 100.0, "long: today's ~95 px")
	assert_gt(short_px, 75.0, "short (the game scale, sight 50 m): the hull stays readable at the default zoom")
	assert_lt(medium_px, short_px, "a wider medium view makes the hull smaller")
	# which fit_frac gives 130 px on short? (bisection on the rule)
	var lo := 0.1
	var hi := 1.0
	for i in 40:
		var mid := (lo + hi) * 0.5
		var rule := (_f["default_from_sight"] as Dictionary).duplicate()
		rule["fit_frac"] = mid
		if _hull_px(_rects("short", rule)["default"]) > 130.0:
			lo = mid
		else:
			hi = mid
	print("fit_frac for 130 px on short (margin 2 m): %.3f" % lo)
	assert_lt(lo, 0.8, "130 px needs a view that cuts into the sight circle")
