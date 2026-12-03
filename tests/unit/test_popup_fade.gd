extends GutTest
## B267: a fading text takes its outline with it (the gold popup's black outline used to stay at full alpha after the text was gone).

const HALO := Color(0.0, 0.0, 0.0, 0.8)


func test_outline_alpha_is_zero_when_text_is_gone() -> void:
	assert_eq(HudText.halo_faded(HALO, Color(1, 0.8, 0.2, 0.0)).a, 0.0)


func test_outline_full_while_text_is_mostly_opaque() -> void:
	assert_almost_eq(HudText.halo_faded(HALO, Color(1, 1, 1, 1.0)).a, 0.8, 0.0001)
	assert_almost_eq(HudText.halo_faded(HALO, Color(1, 1, 1, 2.0 / 3.0)).a, 0.8, 0.0001)


func test_outline_falls_with_text() -> void:
	var half := HudText.halo_faded(HALO, Color(1, 1, 1, 0.3)).a
	assert_gt(half, 0.0)
	assert_lt(half, 0.8)
	assert_lt(HudText.halo_faded(HALO, Color(1, 1, 1, 0.1)).a, half)


func test_outline_keeps_its_colour() -> void:
	var c := HudText.halo_faded(Color(0.1, 0.2, 0.3, 1.0), Color(1, 1, 1, 0.2))
	assert_eq(Vector3(c.r, c.g, c.b), Vector3(0.1, 0.2, 0.3))


func test_world_popup_alpha_reaches_zero_at_end_of_life() -> void:
	# economy_hud: text alpha = clamp(2 * (1 - age / world_s)); at age == world_s it is 0 and the popup is dropped.
	var cfg: Dictionary = {"world_s": 1.5, "line_s": 2.6, "world_reasons": ["wave"]}
	var list: Array[Dictionary] = [{"reason": "wave", "amount": 20, "age": 1.4}]
	ShopModel.age_popups(list, 0.1, cfg)
	assert_true(list.is_empty())
	var a := clampf(2.0 * (1.0 - 1.5 / 1.5), 0.0, 1.0)
	assert_eq(HudText.halo_faded(HALO, Color(1, 1, 1, a)).a, 0.0)
