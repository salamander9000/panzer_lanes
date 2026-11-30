class_name ForwardMarker
extends MeshInstance3D
## A subtle chevron on the ground just ahead of the own tank's nose, so you see which way the hull points even when it stands
## still. A child of the own tank's `hull_root` (so it follows the interpolated hull pose and turns with it), flat on the ground,
## pointing along the hull's forward axis, with a darker rim (a slightly bigger chevron underneath) so it reads on any ground.
## Hidden while the tank is dead. Style: `hud.json` `forward_marker`; it never gets smaller than `min_px` on screen (zoomed out).
## Pure drawing, no rules.

var _cfg: Dictionary = {}
var _nose_m: float = 0.0


## [param marker_cfg] = `hud.json` `forward_marker`; [param hull_length_m] = the own tank's hull length (the chevron stands
## `ahead_m` beyond the nose).
func setup(marker_cfg: Dictionary, hull_length_m: float) -> void:
	_cfg = marker_cfg
	_nose_m = hull_length_m * 0.5
	mesh = chevron_mesh(float(marker_cfg["size_m"]), float(marker_cfg["thickness_m"]))
	material_override = _material(ViewUtil.color(marker_cfg["color"]), 1)
	var extra := float(marker_cfg["outline_extra_m"])
	var rim := MeshInstance3D.new()
	rim.name = "Rim"
	rim.mesh = chevron_mesh(float(marker_cfg["size_m"]) + extra, float(marker_cfg["thickness_m"]) + 2.0 * extra)
	rim.material_override = _material(ViewUtil.color(marker_cfg["outline_color"]), 0)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rim.position = Vector3(0.0, -0.005, 0.0)
	add_child(rim)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = Vector3(0.0, float(marker_cfg["height_m"]), -(_nose_m + float(marker_cfg["ahead_m"])))
	visible = false


func _material(col: Color, priority: int) -> StandardMaterial3D:
	var mat := ViewUtil.unshaded(col)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = priority
	return mat


## Shows the marker while [param shown] (the own tank alive and the option on); [param px_per_m] (screen pixels per metre at
## the tank) enlarges it so it is at least `min_px` long on screen.
func update(shown: bool, px_per_m: float) -> void:
	visible = shown and bool(_cfg["enabled"])
	if not visible:
		return
	scale = Vector3.ONE * scale_for(float(_cfg["size_m"]), px_per_m, float(_cfg["min_px"]))


## Scale factor (>= 1) that makes a chevron of [param size_m] metres at least [param min_px] pixels long.
static func scale_for(size_m: float, px_per_m: float, min_px: float) -> float:
	if px_per_m <= 0.0 or size_m <= 0.0:
		return 1.0
	return maxf(1.0, min_px / (size_m * px_per_m))


## A flat chevron "^" in the xz plane, tip at -z (forward), its base at the origin: two arms `size_m` long, `thickness_m` wide.
static func chevron_mesh(size_m: float, thickness_m: float) -> ArrayMesh:
	var half := size_m * 0.7   # sideways reach of an arm
	var tip := Vector3(0.0, 0.0, -size_m)
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for sx: float in [-1.0, 1.0]:
		var outer := Vector3(sx * half, 0.0, 0.0)
		var along := (tip - outer).normalized()
		var side := Vector3(-along.z, 0.0, along.x) * thickness_m * 0.5   # perpendicular of the arm, in the plane
		var i := verts.size()
		verts.append_array([outer - side, outer + side, tip + side, tip - side])
		indices.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
