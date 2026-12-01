class_name SightRing
extends MeshInstance3D
## A subtle ring on the ground at the own tank's sight range (`vision_m`), so "out of sight" is readable
## (ADR 0016). `hud.json` `sight_ring`: colour, width in metres (never thinner than `min_px` on screen), height above the
## ground, segment count. Pure drawing: the radius is the tank's sight range from the sim.

## True while the fog of war draws the same range (`fog.json` `hide_sight_ring`): the ring stays hidden.
var suppressed: bool = false

var _cfg: Dictionary
var _radius: float = 0.0
var _width_built: float = -1.0


## [param ring_cfg] = `hud.json` `sight_ring`; [param radius_m] = the tank's `vision_m`.
func setup(ring_cfg: Dictionary, radius_m: float) -> void:
	_cfg = ring_cfg
	_radius = radius_m
	material_override = ViewUtil.unshaded(ViewUtil.color(ring_cfg["color"]))
	(material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	(material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## A new sight range (the own tank was swapped at the HQ shop): the ring is drawn again at the next update.
func set_radius(radius_m: float) -> void:
	_radius = radius_m
	_width_built = -1.0


## Places the ring around [param centre] (sim plane); [param px_per_m] (screen pixels per metre at the tank) keeps it at
## least `min_px` wide; [param shown] false hides it (own tank dead).
func update(centre: Vector2, shown: bool, px_per_m: float) -> void:
	visible = shown and _radius > 0.0 and not suppressed
	if not visible:
		return
	position = ViewUtil.v3(centre, float(_cfg["height_m"]))
	var width := float(_cfg["width_m"])
	if px_per_m > 0.0:
		width = maxf(width, float(_cfg["min_px"]) / px_per_m)
	if absf(width - _width_built) > 0.03 * width:
		mesh = ring_mesh(_radius, width, int(_cfg["segments"]))
		_width_built = width


## Flat annulus around the origin: outer radius `radius + width / 2`, inner `radius - width / 2`, in the xz plane facing up.
static func ring_mesh(radius: float, width: float, segments: int) -> ArrayMesh:
	var r_in := maxf(radius - width * 0.5, 0.0)
	var r_out := radius + width * 0.5
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in segments:
		var a := TAU * float(i) / float(segments)
		var d := Vector3(sin(a), 0.0, -cos(a))
		verts.append(d * r_in)
		verts.append(d * r_out)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
	for i in segments:
		var a0 := i * 2
		var b0 := ((i + 1) % segments) * 2
		# counter-clockwise seen from above (up-facing)
		indices.append_array([a0, a0 + 1, b0 + 1, a0, b0 + 1, b0])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
