class_name FairView
extends RefCounted
## The fair-view occlusion fade (`world.json` `map.fair_view`): the global shader uniforms that `shaders/fair_view.gdshaderinc` reads, and
## the per-frame update of the visible units' positions. Rule: a tall prop never hides a unit the player can see; the prop shaders dither
## their fragments out around the units in this list (see the include for the maths). View only: it never decides sight, the duel
## passes the units the [SightView] says are shown, so a hidden enemy is never in the list.
##
## Godot has no global uniform arrays, so the positions live in an RGBA32F texture of `max_units` x 1 texels (xyz = world position)
## plus a count. [method setup] registers the globals (once per run, before a prop material compiles); [method set_units] rewrites
## the texture once per frame (a few dozen floats).

const UNITS: StringName = &"fair_view_units"
const COUNT: StringName = &"fair_view_count"
const PARAMS: StringName = &"fair_view_params"
const EXTRA: StringName = &"fair_view_extra"

static var _image: Image = null
static var _texture: ImageTexture = null
static var _max_units: int = 0
static var _enabled: bool = false
static var _count: int = 0
static var _registered: bool = false   # the globals exist (RenderingServer's list is editor-only, so we remember)


## Registers (first call) and sets the globals from [param cfg] (`world.json` `map.fair_view`). Safe to call for every map built.
static func setup(cfg: Dictionary) -> void:
	_enabled = bool(cfg["enabled"])
	var n := maxi(int(cfg["max_units"]), 1)
	if _texture == null or n != _max_units:
		_max_units = n
		_image = Image.create(n, 1, false, Image.FORMAT_RGBAF)
		_texture = ImageTexture.create_from_image(_image)
	var params := Vector4(float(cfg["radius_m"]), float(cfg["inner_frac"]), float(cfg["min_height_m"]), float(cfg["front_margin_m"]))
	var extra := Vector4(float(cfg["unit_height_m"]), 0.0, 0.0, 0.0)
	if not _registered:
		_registered = true
		RenderingServer.global_shader_parameter_add(UNITS, RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, _texture)
		RenderingServer.global_shader_parameter_add(COUNT, RenderingServer.GLOBAL_VAR_TYPE_INT, 0)
		RenderingServer.global_shader_parameter_add(PARAMS, RenderingServer.GLOBAL_VAR_TYPE_VEC4, params)
		RenderingServer.global_shader_parameter_add(EXTRA, RenderingServer.GLOBAL_VAR_TYPE_VEC4, extra)
	else:
		RenderingServer.global_shader_parameter_set(UNITS, _texture)
		RenderingServer.global_shader_parameter_set(PARAMS, params)
		RenderingServer.global_shader_parameter_set(EXTRA, extra)
	set_units(PackedVector3Array())


## A new vertex-colour prop material with the fade (prop_vertex.gdshader): [param vertex_srgb] false = the vertex colours are linear
## already. Call [method setup] first (the shader reads the globals).
static func prop_material(vertex_srgb: bool = true) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://game/view/shaders/prop_vertex.gdshader") as Shader
	m.set_shader_parameter("vertex_srgb", vertex_srgb)
	return m


## The fade twin of a baked world-kit material [param src] (`ORMMaterial3D` or a `StandardMaterial3D` on the same albedo / normal / ORM
## atlas): same textures, `prop_textured.gdshader`. One per source material is enough (callers share it); a structure's team marker takes its own copy.
static func textured_material(src: BaseMaterial3D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://game/view/shaders/prop_textured.gdshader") as Shader
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("normal_tex", src.normal_texture)
	var orm: Texture2D = null
	if src is ORMMaterial3D:
		orm = src.get_texture(BaseMaterial3D.TEXTURE_ORM)
	else:
		orm = src.get_texture(BaseMaterial3D.TEXTURE_ROUGHNESS)
	m.set_shader_parameter("orm_tex", orm)
	m.set_shader_parameter("albedo_tint", src.albedo_color)
	m.set_shader_parameter("ao_light_affect", src.ao_light_affect)
	return m


## Number of units in the list now.
static func count() -> int:
	return _count


## True when the fade is on (`map.fair_view.enabled`).
static func is_enabled() -> bool:
	return _enabled


## Publishes the world positions (ground point of the hull centre) of the units the player can see. More than `max_units` are cut
## to the [param max_units] nearest to [param near] (the player's tank). Disabled: no-op (the list stays empty).
static func set_units(positions: PackedVector3Array, near: Vector3 = Vector3.ZERO) -> void:
	if _image == null:
		return
	var n := positions.size() if _enabled else 0
	if n > _max_units:
		var order: Array[Vector3] = []
		order.assign(positions)
		order.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(near) < b.distance_squared_to(near))
		positions = PackedVector3Array(order.slice(0, _max_units))
		n = _max_units
	for i in n:
		var p := positions[i]
		_image.set_pixel(i, 0, Color(p.x, p.y, p.z, 1.0))
	if n != _count or n > 0:
		_texture.update(_image)
		RenderingServer.global_shader_parameter_set(COUNT, n)
	_count = n


## The units now in the list as positions (what the shader would read), for tests.
static func units() -> PackedVector3Array:
	var out := PackedVector3Array()
	if _image == null:
		return out
	for i in _count:
		var c := _image.get_pixel(i, 0)
		out.append(Vector3(c.r, c.g, c.b))
	return out
