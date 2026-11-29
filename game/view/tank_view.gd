class_name TankView
extends Node3D
## Greybox tank: tracks, hull and nose boxes, turret box and barrel from the [TankDef], coloured by the tank's side
## (`data/view/world.json` `tank`), with a team marker plate under it. [method update] places it from the interpolated
## sim state. No rules: it only draws.

## Hull frame (position and heading of the tank); children: hull boxes, the turret root.
var hull_root: Node3D = Node3D.new()
## Turret frame at the pivot, rotated by the turret yaw relative to the hull.
var turret_root: Node3D = Node3D.new()

## True once the wreck is gone (`wreck_expired`): the model stays hidden whatever the sight rules say.
var expired: bool = false

var _def: TankDef
var _cfg: Dictionary
var _hull_mat: StandardMaterial3D
var _turret_mat: StandardMaterial3D
var _nose_mat: StandardMaterial3D
var _barrel_mat: StandardMaterial3D
var _track_mat: StandardMaterial3D
var _dead: bool = false
var _colors: Dictionary


## [param tank_cfg] = `world.json` `tank`; [param side] = `germany` / `allies`; [param is_player] picks the marker colour;
## [param caliber_mm] sizes the barrel.
func setup(def: TankDef, tank_cfg: Dictionary, side: String, is_player: bool, caliber_mm: float) -> void:
	_def = def
	_cfg = tank_cfg
	_colors = tank_cfg["colors"][side]
	_hull_mat = ViewUtil.lit(ViewUtil.color(_colors["hull"]))
	_turret_mat = ViewUtil.lit(ViewUtil.color(_colors["turret"]))
	_nose_mat = ViewUtil.lit(ViewUtil.color(_colors["nose"]))
	_barrel_mat = ViewUtil.lit(ViewUtil.color(_colors["barrel"]))
	_track_mat = ViewUtil.lit(ViewUtil.color(tank_cfg["track_color"]))
	add_child(hull_root)
	hull_root.add_child(turret_root)
	var l := def.hull_length_m
	var w := def.hull_width_m
	var h := def.hull_height_m
	var th := h * float(tank_cfg["track_height_frac"])
	var tw := float(tank_cfg["track_width_m"])
	# team marker plate
	var pad := float(tank_cfg["marker_pad_m"])
	var marker := ViewUtil.box(Vector3(w + pad * 2.0, float(tank_cfg["marker_height_m"]), l + pad * 2.0),
		ViewUtil.unshaded(ViewUtil.color(tank_cfg["player_marker_color" if is_player else "enemy_marker_color"])))
	marker.position.y = float(tank_cfg["marker_height_m"]) * 0.5
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hull_root.add_child(marker)
	# tracks and body
	for sx in [-1.0, 1.0]:
		var track := ViewUtil.box(Vector3(tw, th, l), _track_mat)
		track.position = Vector3(sx * (w * 0.5 - tw * 0.5), th * 0.5, 0.0)
		hull_root.add_child(track)
	var raise := th * float(tank_cfg["body_raise_frac"])   # the body starts a little above the ground, over the tracks
	var body_w := w - float(tank_cfg["body_width_inset_m"])
	var body_h := h - raise
	var body := ViewUtil.box(Vector3(body_w, body_h, l * float(tank_cfg["body_length_frac"])), _hull_mat)
	body.position = Vector3(0.0, raise + body_h * 0.5, 0.0)
	hull_root.add_child(body)
	# nose marker so the hull front reads
	var overlap := float(tank_cfg["nose_overlap_m"])
	var nose_len := l * float(tank_cfg["nose_length_frac"])
	var nose_h := body_h * float(tank_cfg["nose_height_frac"])
	var nose := ViewUtil.box(Vector3(body_w + overlap, nose_h + overlap, nose_len), _nose_mat)
	nose.position = Vector3(0.0, raise + nose_h * 0.5, -(l * float(tank_cfg["nose_front_frac"]) - nose_len * 0.5))
	hull_root.add_child(nose)
	# turret
	turret_root.position = Vector3(0.0, 0.0, -def.pivot_offset_m)
	if def.has_turret:
		var tur := ViewUtil.box(Vector3(def.turret_width_m, def.turret_height_m, def.turret_length_m), _turret_mat)
		# the box's centre lies `turret_box_offset_m` ahead (+) of the pivot along the turret axis (local -z); the barrel stays on the pivot
		tur.position = Vector3(0.0, def.hull_height_m + def.turret_height_m * 0.5, -def.turret_box_offset_m)
		turret_root.add_child(tur)
	var barrel := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	var radius := caliber_mm * float(tank_cfg["barrel_radius_per_mm"])
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = def.barrel_length_m
	cm.radial_segments = 8
	cm.rings = 1
	barrel.mesh = cm
	barrel.material_override = _barrel_mat
	barrel.rotation.x = PI * 0.5
	barrel.position = Vector3(0.0, def.muzzle_height_m, -def.barrel_length_m * 0.5)
	turret_root.add_child(barrel)


## Places the tank from [param t] interpolated by [param alpha] (0..1 between the last two ticks).
func update(t: TankState, alpha: float) -> void:
	var pos := t.prev_pos.lerp(t.pos, alpha)
	var heading := lerp_angle(t.prev_heading, t.heading, alpha)
	var yaw := lerp_angle(t.prev_turret_yaw, t.turret_yaw, alpha)
	hull_root.position = ViewUtil.v3(pos)
	hull_root.rotation.y = ViewUtil.yaw_of(heading)
	turret_root.rotation.y = -SimMath.angle_diff(heading, yaw)
	if not t.alive and not _dead:
		_set_dead()


## Shows or hides the whole tank (mesh and team plate) by the sight rules; an expired wreck stays hidden.
func apply_visibility(shown: bool) -> void:
	visible = shown and not expired


## Height (m) at which a hit on [param part] shows (effects, hit markers): a fraction of the hull height for the hull,
## turret-box height above the ring for the turret (`world.json` `tank.hit_height_*_frac`).
static func hit_height(def: TankDef, part: String, tank_cfg: Dictionary) -> float:
	if part == "turret" and def.has_turret:
		return def.hull_height_m + def.turret_height_m * float(tank_cfg["hit_height_turret_frac"])
	return def.hull_height_m * float(tank_cfg["hit_height_hull_frac"])


## Interpolated world position of the hull centre (for HUD, audio, camera).
func render_pos(t: TankState, alpha: float) -> Vector2:
	return t.prev_pos.lerp(t.pos, alpha)


func _set_dead() -> void:
	_dead = true
	_hull_mat.albedo_color = ViewUtil.color(_cfg["wreck_color"])
	_nose_mat.albedo_color = ViewUtil.color(_cfg["wreck_color"])
	_turret_mat.albedo_color = ViewUtil.color(_cfg["wreck_turret_color"])
	_barrel_mat.albedo_color = ViewUtil.color(_cfg["wreck_turret_color"])
