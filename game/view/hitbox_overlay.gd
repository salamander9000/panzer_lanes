class_name HitboxOverlay
extends Node3D
## Debug overlay (F4, off by default): the sim's hit boxes drawn as wireframes over every tank that is drawn, so they
## can be compared with the model (B067). Hull box (0 .. hull height) and turret box (ring .. ring + turret height) come
## straight from [method TankState.hull_obb] / [method TankState.turret_obb] / [method TankState.pivot] of the tank's
## composed [TankDef], at the interpolated pose the [TankView] is drawn at. A small cross marks the turret pivot (at the
## ring height) and the muzzle (at the muzzle height). Lines are unshaded and ignore depth, so they show through the
## model. A tank that is not drawn (sight rules, expired wreck) gets no boxes. Colours and size: `hud.json`
## `hitbox_overlay`. No rules: it only draws what the sim holds.

## On / off; off hides the mesh and skips the work.
var enabled: bool = false:
	set(value):
		enabled = value
		visible = value
		if not value:
			_mesh.clear_surfaces()
			drawn_vertices = 0

## Vertices in the lines drawn by the last [method update] (2 per line); 0 while off.
var drawn_vertices: int = 0

var _mesh: ImmediateMesh = ImmediateMesh.new()
var _hull_color: Color = Color.WHITE
var _turret_color: Color = Color.WHITE
var _marker_color: Color = Color.WHITE
var _cross_m: float = 0.25


## [param cfg] = `hud.json` `hitbox_overlay`.
func setup(cfg: Dictionary) -> void:
	_hull_color = ViewUtil.color(cfg["hull_color"])
	_turret_color = ViewUtil.color(cfg["turret_color"])
	_marker_color = ViewUtil.color(cfg["marker_color"])
	_cross_m = float(cfg["cross_m"])
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 100
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 1000.0   # the mesh is rebuilt around the tanks every frame: never culled by a stale AABB
	add_child(mi)
	enabled = false


## Redraws the boxes of every tank in [param tanks] whose view in [param views] is visible; [param alpha] = the
## interpolation between the last two ticks (as [method TankView.update]).
func update(tanks: Array[TankState], views: Array[TankView], alpha: float) -> void:
	if not enabled:
		return
	_mesh.clear_surfaces()
	drawn_vertices = 0
	var any := false
	for t in tanks:
		if t.id >= views.size() or not views[t.id].visible:
			continue
		if not any:
			_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			any = true
		var shape := boxes(t, t.prev_pos.lerp(t.pos, alpha), lerp_angle(t.prev_heading, t.heading, alpha),
			lerp_angle(t.prev_turret_yaw, t.turret_yaw, alpha))
		_box_lines(shape["hull"], _hull_color)
		if not (shape["turret"] as PackedVector3Array).is_empty():
			_box_lines(shape["turret"], _turret_color)
		_cross(shape["pivot"], _marker_color)
		_cross(shape["muzzle"], _marker_color)
	if any:
		_mesh.surface_end()


## The sim boxes of [param t] at the pose [param pos] / [param heading] / [param turret_yaw] (the tank's own values for
## the sim pose; interpolated ones for drawing), in 3D (sim x, y -> world x, z): `hull` and `turret` = 8 corners each
## (the 4 [method Obb.corners] at the bottom, then the same 4 at the top; `turret` is empty for a casemate), `pivot` =
## the turret pivot at the ring height (the hull centre's top for a casemate), `muzzle` = the shell start point.
## The boxes are the ones [TankState] builds ([method TankState.hull_obb], [method TankState.turret_obb]), so what is
## drawn is what the sim tests.
static func boxes(t: TankState, pos: Vector2, heading: float, turret_yaw: float) -> Dictionary:
	var s := TankState.new()   # the same sim methods at the drawn pose; t itself stays as the sim left it
	s.def = t.def
	s.pos = pos
	s.heading = heading
	s.turret_yaw = turret_yaw
	var def := t.def
	var out: Dictionary = {}
	out["hull"] = _prism(s.hull_obb().corners(), 0.0, def.hull_height_m)
	var tb := s.turret_obb()
	out["turret"] = _prism(tb.corners(), def.turret_ring_height_m, def.turret_top_m()) if tb != null else PackedVector3Array()
	out["pivot"] = ViewUtil.v3(s.pivot(), def.turret_ring_height_m if def.has_turret else def.hull_height_m)
	out["muzzle"] = ViewUtil.v3(s.muzzle(), def.muzzle_height_m)
	return out


## 8 corners: the 4 of [param c] at [param y0], then the same 4 at [param y1].
static func _prism(c: PackedVector2Array, y0: float, y1: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in c:
		out.append(ViewUtil.v3(p, y0))
	for p in c:
		out.append(ViewUtil.v3(p, y1))
	return out


func _box_lines(p: PackedVector3Array, col: Color) -> void:
	for i in 4:
		var j := (i + 1) % 4
		_line(p[i], p[j], col)         # bottom
		_line(p[i + 4], p[j + 4], col) # top
		_line(p[i], p[i + 4], col)     # vertical edge


func _cross(p: Vector3, col: Color) -> void:
	for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		_line(p - axis * _cross_m, p + axis * _cross_m, col)


func _line(a: Vector3, b: Vector3, col: Color) -> void:
	drawn_vertices += 2
	_mesh.surface_set_color(col)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(col)
	_mesh.surface_add_vertex(b)
