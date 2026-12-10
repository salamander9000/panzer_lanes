class_name UnitView
extends Node3D
## One wave vehicle as drawn (match mode): the glb listed in `data/view/models.json` `units` (node contract: design/specs/art_style.md
## "Wave units": root children `Body`, `TeamMarker`, hidden `Wreck`; armoured cars `Body > Turret > Gun > Muzzle`, half-tracks
## `Body > Gun > Muzzle`, half-tracks also `TrackL` / `TrackR`), otherwise a box of the def's size in the side colour. The team marker
## carries the friend / enemy colour (its material is copied, the glb's stay shared); the track materials are copied for the UV scroll.
## A super wave unit (ADR 0052) wears the second paint (`models.json` `super_paint`, a shared material per body material).
## A destroyed unit shows the `Wreck` mesh alone (a greybox box turns dark). [method update] places it from the interpolated sim
## state. No rules: it only draws.

## Tinted copies of body materials ([method _apply_tint]), key "<material instance id>|<tint>": shared by every unit view.
static var _tinted: Dictionary = {}

## Hull frame (position and heading of the vehicle).
var hull_root: Node3D = Node3D.new()
## True when this unit draws a glb (and not the greybox box).
var has_model: bool = false

var _id: int = -1
var _models_cfg: Dictionary = {}
var _unit_cfg: Dictionary = {}
var _body: Node3D = null
var _gun: Node3D = null
var _turret: Node3D = null
var _muzzle: Node3D = null
var _marker: MeshInstance3D = null
var _wreck: Node3D = null
var _box_mat: StandardMaterial3D = null
var _track_mats: Array[Material] = []   # shared tank_track (ShaderMaterial, ADR 0035) or a StandardMaterial3D
var _link_pitch_m: float = 0.12
var _scroll: float = 0.0
var _gun_rest: Vector3 = Vector3.ZERO
var _recoil_t: float = 1000.0
var _dead: bool = false
var _last_pos: Vector2 = Vector2.ZERO
var _have_last: bool = false


## [param models_cfg] = `models.json`, [param tank_cfg] = `world.json` `tank` (side colours, marker plate), [param friendly] picks the
## player's or the enemy marker colour.
func setup(u: UnitState, models_cfg: Dictionary, tank_cfg: Dictionary, friendly: bool) -> void:
	_id = u.id
	_models_cfg = models_cfg
	_unit_cfg = models_cfg["unit_view"]
	add_child(hull_root)
	var marker_col := ViewUtil.color(tank_cfg["player_marker_color" if friendly else "enemy_marker_color"])
	if not _build_model(u, marker_col):
		_build_box(u, tank_cfg, marker_col)


## The id of the unit this view draws.
func unit_id() -> int:
	return _id


func _build_box(u: UnitState, tank_cfg: Dictionary, marker_col: Color) -> void:
	var def := u.def
	var side_col: Dictionary = (tank_cfg["colors"] as Dictionary).get(def.side, (tank_cfg["colors"] as Dictionary)["germany"])
	_box_mat = ViewUtil.lit(ViewUtil.color(side_col["hull"]))
	var body := ViewUtil.box(Vector3(def.width_m, def.height_m, def.length_m), _box_mat)
	body.position.y = def.height_m * 0.5
	hull_root.add_child(body)
	_body = body
	var pad := float(tank_cfg["marker_pad_m"])
	var plate := ViewUtil.box(Vector3(def.width_m + pad * 2.0, float(tank_cfg["marker_height_m"]), def.length_m + pad * 2.0),
		ViewUtil.unshaded(marker_col))
	plate.position.y = float(tank_cfg["marker_height_m"]) * 0.5
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hull_root.add_child(plate)
	_marker = plate
	if def.gun != null:   # a short barrel on the roof so the heading and the weapon read
		var barrel := ViewUtil.box(Vector3(0.12, 0.12, def.muzzle_offset_m + def.length_m * 0.15), _box_mat)
		barrel.position = Vector3(0.0, def.muzzle_height_m, -(def.muzzle_offset_m + def.length_m * 0.15) * 0.5)
		hull_root.add_child(barrel)
		_gun = barrel
		_gun_rest = barrel.position


func _build_model(u: UnitState, marker_col: Color) -> bool:
	var entry: Variant = (_models_cfg.get("units", {}) as Dictionary).get(u.def_id)
	if entry == null:
		return false
	var ps := load(String(entry["scene"])) as PackedScene
	if ps == null:
		push_error("UnitView: cannot load model %s for %s, using the greybox" % [entry["scene"], u.def_id])
		return false
	var root := ps.instantiate() as Node3D
	var body := root.find_child("Body", true, false) as Node3D
	if body == null:
		push_error("UnitView: model %s has no Body node, using the greybox" % entry["scene"])
		root.free()
		return false
	var off: Array = entry.get("offset_m", [0.0, 0.0, 0.0])
	root.position = Vector3(float(off[0]), float(off[1]), float(off[2]))
	var model_scale := float(entry.get("scale", 1.0))   # optional uniform scale of the glb (no entry uses it now): the glb root is on the ground, so it stays there
	if model_scale != 1.0:
		root.scale = Vector3.ONE * model_scale
	hull_root.add_child(root)
	has_model = true
	_body = body
	_turret = root.find_child("Turret", true, false) as Node3D
	_gun = root.find_child("Gun", true, false) as Node3D
	_muzzle = root.find_child("Muzzle", true, false) as Node3D
	_wreck = root.find_child("Wreck", true, false) as Node3D
	_marker = root.find_child("TeamMarker", true, false) as MeshInstance3D
	if _wreck != null:
		_wreck.visible = false   # raw glTF visibility is not portable: hide it explicitly
	if _gun != null:
		_gun_rest = _gun.position
	if _marker != null and _marker.mesh != null:   # duplicate before tinting: the glb's material is shared by every unit
		for s in _marker.mesh.get_surface_count():
			var src := _marker.get_active_material(s)
			if src is ShaderMaterial or src is StandardMaterial3D:
				var copy := src.duplicate() as Material
				ViewUtil.set_tint(copy, marker_col)
				_marker.set_surface_override_material(s, copy)
	var extras: Variant = body.get_meta("extras", {})
	_link_pitch_m = float(_unit_cfg["link_pitch_m"])
	if extras is Dictionary and (extras as Dictionary).has("track_link_pitch_m"):
		_link_pitch_m = float((extras as Dictionary)["track_link_pitch_m"])
	_link_pitch_m *= model_scale   # the links shrink with the model: the same scroll per metre driven
	if bool(_unit_cfg["track_scroll"]):
		for n in ["TrackL", "TrackR"]:
			var track := root.find_child(n, true, false) as MeshInstance3D
			if track == null or track.mesh == null:
				continue
			var src := track.get_active_material(0)
			if src is ShaderMaterial or src is StandardMaterial3D:
				var copy := src.duplicate() as Material
				track.set_surface_override_material(0, copy)
				_track_mats.append(copy)
	if u.super_wave:   # fixed at the wave's spawn tick, so once at setup is enough
		_apply_super_paint(root)
	if entry.has("tint"):   # after the super paint: the tint multiplies whichever body paint the surface has now
		_apply_tint(root, ViewUtil.color(entry["tint"]))
	return true


## Optional `tint` (ADR 0063 mechanism, no entry uses it now): a unit entry's `tint` multiplies the body paint (`albedo_tint` of the tank shader) of every body surface, so one glb
## can stand for two slots. Copies of the active material (normal or super paint) are shared per (material, tint) between all units
## ([member _tinted]); the team marker, the wreck marker and the tracks (own material, scrolled per view) are left alone.
func _apply_tint(root: Node, tint: Color) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or mi == _marker or mi.name == &"TrackL" or mi.name == &"TrackR":
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			if not (src is ShaderMaterial) or (src as ShaderMaterial).get_shader_parameter("albedo_tint") == null:
				continue
			var key := "%d|%s" % [src.get_instance_id(), tint.to_html()]
			if not _tinted.has(key) or not is_instance_valid(_tinted[key]):
				var copy := src.duplicate() as ShaderMaterial
				var base: Variant = copy.get_shader_parameter("albedo_tint")
				copy.set_shader_parameter("albedo_tint", (base as Color) * tint if base is Color else tint)
				_tinted[key] = copy
			mi.set_surface_override_material(s, _tinted[key])


## ADR 0052: a super wave unit wears the second paint. Every surface whose material is a key of `models.json` `super_paint` gets the
## mapped material as a surface override (shared, not copied: nothing tints the body); other surfaces (team plate, tracks) are left.
func _apply_super_paint(root: Node) -> void:
	var map: Dictionary = _models_cfg.get("super_paint", {})
	if map.is_empty():
		return
	var loaded: Dictionary = {}   # material name -> the super material
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			if src == null or not map.has(src.resource_name):
				continue
			var key := src.resource_name
			if not loaded.has(key):
				loaded[key] = load(String(map[key])) as Material
			if loaded[key] != null:
				mi.set_surface_override_material(s, loaded[key])


## Places the vehicle from [param u] interpolated by [param alpha]; the weapon turns to the sim's `gun_yaw`.
func update(u: UnitState, alpha: float, delta: float = 0.0) -> void:
	var pos := u.prev_pos.lerp(u.pos, alpha)
	var heading := lerp_angle(u.prev_heading, u.heading, alpha)
	hull_root.position = ViewUtil.v3(pos)
	hull_root.rotation.y = ViewUtil.yaw_of(heading)
	if not u.alive:
		if not _dead:
			_set_dead()
		return
	var rel := -SimMath.angle_diff(heading, u.gun_yaw)
	var swivel: Node3D = _turret if _turret != null else (_gun if has_model else null)
	if swivel != null:
		swivel.rotation.y = rel
	if _gun != null:
		_recoil_t += delta
		_gun.position = _gun_rest + Vector3(0.0, 0.0, TankMotion.recoil_offset(_recoil_t, float(_unit_cfg["recoil_m"]),
			float(_unit_cfg["recoil_back_s"]), float(_unit_cfg["recoil_return_s"])))
	if delta > 0.0 and _have_last and not _track_mats.is_empty():
		_scroll = fposmod(_scroll + TankMotion.scroll_delta((pos - _last_pos).dot(SimMath.dir(heading)), _link_pitch_m), 1.0)
		for m in _track_mats:
			ViewUtil.set_scroll_v(m, _scroll)
	_last_pos = pos
	_have_last = true


## Shows or hides the whole vehicle by the sight rules.
func apply_visibility(shown: bool) -> void:
	visible = shown


## The meshes that make up the vehicle as seen (no flat team plate, no wreck mesh): where [AimOutline] hangs its shells.
func outline_meshes() -> Array[MeshInstance3D]:
	var out := AimOutline.collect_meshes(hull_root, "TeamMarker")
	if _marker != null:
		out.erase(_marker)   # the greybox's plate has another name
	return out


## Hides or shows the flat team plate ([AimOutline] hides it under the aimed vehicle); a destroyed unit's plate stays hidden.
func set_marker_hidden(hidden: bool) -> void:
	if _marker != null and not _dead:
		_marker.visible = not hidden


## True while the team plate exists and is shown.
func marker_shown() -> bool:
	return _marker != null and _marker.visible


## A shot of this unit: the weapon kicks back.
func fire() -> void:
	_recoil_t = 0.0


## World position of the model's `Muzzle` node, or `Vector3.INF` for a greybox / an unarmed unit (callers keep the sim's point).
func muzzle_world() -> Vector3:
	if _muzzle == null or not _muzzle.is_inside_tree():
		return Vector3.INF
	return _muzzle.global_position


func _set_dead() -> void:
	_dead = true
	if has_model:
		if _body != null:
			_body.visible = false
		if _marker != null:
			_marker.visible = false
		if _wreck != null:
			_wreck.visible = true
		return
	_box_mat.albedo_color = ViewUtil.color(_unit_cfg["wreck_greybox_color"])
	if _marker != null:
		_marker.visible = false
