extends GutTest
## The shared tank surface shader (assets/textures/tanks/tank_surface.gdshader) and the view helpers that drive it
## (wreck tint, track scroll) for both ShaderMaterial and StandardMaterial3D.

const CONTRACT: Array[String] = ["albedo_texture", "albedo_tint", "uv_offset", "roughness", "metallic", "specular"]


func _tank_mat(path: String) -> ShaderMaterial:
	return load(path) as ShaderMaterial


func test_shared_materials_are_shader_materials_with_the_contract() -> void:
	for path in ["res://assets/textures/tanks/tank_palette.tres", "res://assets/textures/tanks/tank_track.tres"]:
		var m := _tank_mat(path)
		assert_not_null(m, "%s is a ShaderMaterial" % path)
		if m == null:
			continue
		var names: Array[String] = []
		for u in m.shader.get_shader_uniform_list():
			names.append(String(u["name"]))
		for n in CONTRACT:
			assert_true(names.has(n), "%s: uniform %s" % [path, n])
		assert_not_null(m.get_shader_parameter("albedo_texture"), "%s has its texture" % path)
		assert_eq(m.get_shader_parameter("albedo_tint"), Color(1, 1, 1, 1))
	assert_eq(_tank_mat("res://assets/textures/tanks/tank_palette.tres").resource_name, "tank_palette")
	assert_eq(_tank_mat("res://assets/textures/tanks/tank_track.tres").resource_name, "tank_track")


func test_set_tint_on_shader_material() -> void:
	var m := (_tank_mat("res://assets/textures/tanks/tank_palette.tres")).duplicate() as ShaderMaterial
	ViewUtil.set_tint(m, Color(0.2, 0.3, 0.4))
	assert_eq(m.get_shader_parameter("albedo_tint"), Color(0.2, 0.3, 0.4))
	var shared := _tank_mat("res://assets/textures/tanks/tank_palette.tres")
	assert_eq(shared.get_shader_parameter("albedo_tint"), Color(1, 1, 1, 1), "the copy does not touch the shared resource")


func test_set_tint_on_standard_material() -> void:
	var m := StandardMaterial3D.new()
	ViewUtil.set_tint(m, Color(0.2, 0.3, 0.4))
	assert_eq(m.albedo_color, Color(0.2, 0.3, 0.4))


func test_set_scroll_on_both_kinds() -> void:
	var sm := (_tank_mat("res://assets/textures/tanks/tank_track.tres")).duplicate() as ShaderMaterial
	ViewUtil.set_scroll_v(sm, 0.25)
	assert_eq(sm.get_shader_parameter("uv_offset"), Vector2(0.0, 0.25))
	var std := StandardMaterial3D.new()
	ViewUtil.set_scroll_v(std, 0.75)
	assert_eq(std.uv1_offset, Vector3(0.0, 0.75, 0.0))


func test_helpers_ignore_other_materials() -> void:
	var m := ORMMaterial3D.new()   # neither kind: no crash, nothing set
	ViewUtil.set_tint(m, Color.RED)
	ViewUtil.set_scroll_v(m, 0.5)
	assert_true(true)
