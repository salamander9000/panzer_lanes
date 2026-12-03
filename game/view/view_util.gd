class_name ViewUtil
extends RefCounted
## Small helpers shared by the view classes (colours from data arrays, sim plane -> 3D, materials).


## `[r, g, b]` or `[r, g, b, a]` from a view data file -> [Color].
static func color(a: Array) -> Color:
	return Color(float(a[0]), float(a[1]), float(a[2]), float(a[3]) if a.size() > 3 else 1.0)


## Sim plane point `Vector2(x, z)` at height [param y] -> 3D.
static func v3(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


## Y rotation (rad) of a node whose local -z is the sim heading [param heading] (0 = north, clockwise).
static func yaw_of(heading: float) -> float:
	return -heading


## Unshaded material, optionally with alpha (transparent when alpha < 1) and vertex colours.
static func unshaded(c: Color, vertex_colors: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 0.999 or vertex_colors:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = vertex_colors
	return m


## Lit greybox material.
static func lit(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


## Sets the tint of a model material: `albedo_tint` on the shared tank [ShaderMaterial] (tank_surface.gdshader),
## `albedo_color` on a [BaseMaterial3D] (standard or ORM).
static func set_tint(mat: Material, tint: Color) -> void:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("albedo_tint", tint)
	elif mat is BaseMaterial3D:
		(mat as BaseMaterial3D).albedo_color = tint


## Sets the texture scroll (V only) of a model material: `uv_offset` on the tank [ShaderMaterial], `uv1_offset` on a
## [StandardMaterial3D].
static func set_scroll_v(mat: Material, v: float) -> void:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("uv_offset", Vector2(0.0, v))
	elif mat is StandardMaterial3D:
		(mat as StandardMaterial3D).uv1_offset = Vector3(0.0, v, 0.0)


## The camouflage twin of a baked body material: `<id>_body.tres` -> `<id>_body_camo.tres` next to it (the same shader, the
## camouflage albedo). [param mat] itself when it is not a body material or has no twin.
static func camo_variant(mat: Material) -> Material:
	var path := mat.resource_path
	if not path.ends_with("_body.tres"):
		return mat
	var twin := path.trim_suffix(".tres") + "_camo.tres"
	if not ResourceLoader.exists(twin):
		return mat
	return load(twin) as Material


## Box mesh instance of [param size] with [param mat].
static func box(size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	return mi
