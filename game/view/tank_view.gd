class_name TankView
extends Node3D
## One tank as drawn: the glb model when `data/view/models.json` lists the tank id (design/specs/art_style.md node contract),
## otherwise the greybox: the hull prism of the sim's hull hit volume (length / width / height and the sloped ends of
## [method TankDef.hull_profile], the front faces in the nose colour), track strips, the turret box at its ring height (none
## on a casemate) and the barrel, all from the composed [TankDef] and coloured by the tank's side from `data/view/world.json`
## `tank`: the greybox is the hit box picture. Both have a team marker plate on the ground. [method update] places it from
## the interpolated sim state; a model also moves (track scroll, gun recoil, hull pitch and bob, wreck pose, see
## [TankMotion]). The model is the base glb plus the parts of the loadout in `<id>_variants.glb` ([VariantAssembly]: gun,
## turret, hull, hull-step kit parts from the [TankDef]). A tank with baked textures has `<id>_body` materials (tank_baked.gdshader); its
## `models.json` entry may set `"camo": true` for the camouflage twin (`<id>_body_camo.tres`, [method ViewUtil.camo_variant]).
## No rules: it only draws.

## Hull frame (position and heading of the tank); children: the body (model) or hull boxes (greybox), the turret root.
var hull_root: Node3D = Node3D.new()
## Turret frame at the pivot on the ground, rotated by the turret yaw relative to the hull (the model's own Turret node
## follows it; [ArmourOutline] hangs its strips here).
var turret_root: Node3D = Node3D.new()
## Model only: child of [member hull_root] carrying the model; it pitches and bobs, the plate and the position stay put.
var body: Node3D = null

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
var _marker: MeshInstance3D = null
var _outline_mat: Material = null
var _shimmer_on: bool = false
var _shimmer_mat: ShaderMaterial = null
var _shimmer_t: float = 0.0
var _config_greybox: bool = false                  # [method config_needs_greybox]: the model is skipped
var _assembly: Dictionary = {}                     # report of [method VariantAssembly.assemble] (model only)

# model branch
var _models_cfg: Dictionary = {}
var _motion: Dictionary = {}
var _meshes: Array[MeshInstance3D] = []
var _mats: Array[Material] = []         # the per-tank copies of the shared model materials
var _track_mats: Array[Material] = []   # [left, right]: scrolled
var _mdl_turret: Node3D = null
var _mdl_gun: Node3D = null
var _mdl_muzzle: Node3D = null
var _top_plate: MeshInstance3D = null
var _wheels: Array = [[], []]                     # per side: per-wheel nodes (empty while a side is one mesh)
var _gun_rest: Vector3 = Vector3.ZERO
var _turret_rest: Vector3 = Vector3.ZERO
var _half_track_m: float = 1.0
var _link_pitch_m: float = 0.12
var _scroll: Array[float] = [0.0, 0.0]
var _recoil_t: float = 1000.0
var _have_last: bool = false
var _last_pos: Vector2 = Vector2.ZERO
var _last_heading: float = 0.0
var _last_speed: float = 0.0
var _accel: float = 0.0
var _pitch: float = 0.0
var _blade: Node3D = null               # the dozer blade model, when shown
var _kick: Vector2 = Vector2.ZERO       # suspension kick spring: pitch, roll (rad)
var _kick_v: Vector2 = Vector2.ZERO
var _rumble_phase: float = 0.0
## 0..1: how hard the ground under the hull rattles (fresh rubble, set by the duel every frame); 0 = smooth.
var rumble: float = 0.0
var _bob_phase: float = 0.0


## [param tank_cfg] = `world.json` `tank`; [param side] = `germany` / `allies`; [param is_player] / [param is_ally] pick the marker colour
## (player, ally = same team, else enemy; B179);
## [param caliber_mm] sizes the greybox barrel; [param models_cfg] = `models.json` (empty: always the greybox);
## [param config] = the raw configuration of the loadout (`TankConfigs.get_config`; empty for none): a configuration whose
## shape differs from the base model's and that brings no model part of its own is drawn as the greybox, see
## [method config_needs_greybox].
## The `world.json` `tank` key of the ground marker colour: the player's, an ally's (same team) or an enemy's.
static func marker_color_key(is_player: bool, is_ally: bool) -> String:
	if is_player:
		return "player_marker_color"
	return "ally_marker_color" if is_ally else "enemy_marker_color"


func setup(def: TankDef, tank_cfg: Dictionary, side: String, is_player: bool, caliber_mm: float,
		models_cfg: Dictionary = {}, config: Dictionary = {}, is_ally: bool = false) -> void:
	_reset()
	_def = def
	_cfg = tank_cfg
	_models_cfg = models_cfg
	_config_greybox = config_needs_greybox(config)
	_colors = tank_cfg["colors"][side]
	add_child(hull_root)
	hull_root.add_child(turret_root)
	turret_root.position = Vector3(0.0, 0.0, -def.pivot_offset_m)
	# team marker plate on the ground (both branches); none under the OWN tank (ADR 0048: no blue disc under it)
	var pad := float(tank_cfg["marker_pad_m"])
	var marker_col := ViewUtil.color(tank_cfg[marker_color_key(is_player, is_ally)])
	if not is_player:
		var marker := ViewUtil.box(Vector3(def.hull_width_m + pad * 2.0, float(tank_cfg["marker_height_m"]),
			def.hull_length_m + pad * 2.0), ViewUtil.unshaded(marker_col))
		marker.position.y = float(tank_cfg["marker_height_m"]) * 0.5
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hull_root.add_child(marker)
		_marker = marker
	_build_model(marker_col)
	if body == null:
		_build_greybox(caliber_mm)


## Back to a fresh view so [method setup] can run again (a restart with another loadout): the old frames are freed, so
## anything hung on `hull_root` / `turret_root` (the armour outline) has to be made again.
func _reset() -> void:
	if hull_root.get_parent() == self:
		remove_child(hull_root)
		hull_root.queue_free()
		hull_root = Node3D.new()
		turret_root = Node3D.new()
	body = null
	expired = false
	_dead = false
	_marker = null
	_meshes.clear()
	_mats.clear()
	_track_mats.clear()
	_mdl_turret = null
	_mdl_gun = null
	_mdl_muzzle = null
	_top_plate = null
	_wheels = [[], []]
	_scroll = [0.0, 0.0]
	_recoil_t = 1000.0
	_have_last = false
	_last_speed = 0.0
	_accel = 0.0
	_pitch = 0.0
	_blade = null   # it hung on the old hull_root / body
	_kick = Vector2.ZERO
	_kick_v = Vector2.ZERO
	_bob_phase = 0.0
	_assembly = {}
	_outline_mat = null
	_shimmer_on = false
	_shimmer_t = 0.0
	visible = true


## Match mode, a respawn: the tank stands again and this view is set up again ([method setup]). When its wreck is still on the map the old
## hull frame (the wreck as drawn) is taken out of this view and returned, so the caller can keep it standing where it was; null when the
## wreck is gone (the frame is freed by [method setup]) or the tank was not dead. The returned node is no longer part of the view.
func detach_wreck() -> Node3D:
	if not _dead or expired or hull_root.get_parent() != self:
		return null
	var wreck := hull_root
	remove_child(wreck)
	hull_root = Node3D.new()
	turret_root = Node3D.new()
	return wreck


## True when this tank draws its glb (and not the greybox).
func has_model() -> bool:
	return body != null


## True when `models.json` maps [param tank_id] to a model scene.
static func model_listed(models_cfg: Dictionary, tank_id: String) -> bool:
	return (models_cfg.get("models", {}) as Dictionary).has(tank_id)


## The greybox rule for configurations of a modelled family: the base glb only fits a configuration with the base shape, so
## a configuration **without a model part of its own** (`model.hull` / `model.turret`, the variant names in the family's
## `_variants.glb`) that is a casemate (`casemate: true`), overrides the hull shape (`shape.hull`) or overrides the turret
## shape (`shape.turret`; needs its own `model.turret`) is drawn as the greybox, because the base Pz IV / Sherman model would
## show the wrong hull and turret (Jagdpanzer IV, Brummbaer, M10). A configuration with only a gun / armour / role change keeps
## the base model; so does one that has the model part for what it changes (the 10.5 cm Pz IV: `model.turret`).
## [param config] is a raw configuration dictionary (empty = no change).
static func config_needs_greybox(config: Dictionary) -> bool:
	var model: Variant = config.get("model")
	var has_hull_part := model is Dictionary and (model as Dictionary).get("hull") is String
	var has_turret_part := model is Dictionary and (model as Dictionary).get("turret") is String
	var shape: Variant = config.get("shape")
	var hull_shape := shape is Dictionary and (shape as Dictionary).get("hull") is Dictionary \
		and not ((shape as Dictionary)["hull"] as Dictionary).is_empty()
	var turret_shape := shape is Dictionary and (shape as Dictionary).get("turret") is Dictionary \
		and not ((shape as Dictionary)["turret"] as Dictionary).is_empty()
	var casemate := config.get("casemate") is bool and bool(config["casemate"])
	if (casemate or hull_shape) and not has_hull_part:
		return true
	return turret_shape and not has_turret_part


# --- builders ------------------------------------------------------------------------------------------------------

func _build_greybox(caliber_mm: float) -> void:
	var def := _def
	var tank_cfg := _cfg
	_hull_mat = ViewUtil.lit(ViewUtil.color(_colors["hull"]))
	_turret_mat = ViewUtil.lit(ViewUtil.color(_colors["turret"]))
	_nose_mat = ViewUtil.lit(ViewUtil.color(_colors["nose"]))
	_barrel_mat = ViewUtil.lit(ViewUtil.color(_colors["barrel"]))
	_track_mat = ViewUtil.lit(ViewUtil.color(tank_cfg["track_color"]))
	var w := def.hull_width_m
	var profile := def.hull_profile()
	# The hull IS the sim's hull hit volume (ADR 0030): the full length / width / height box with the front (and rear) end
	# leaning back as the profile says; its front faces take the nose colour so the front reads. The tracks are the same
	# profile cut at the track height, a strip along each side, proud of the hull side by `nose_overlap_m` (no z-fighting).
	var hull_mesh := MeshInstance3D.new()
	hull_mesh.mesh = GreyboxMesh.prism(profile, -w * 0.5, w * 0.5)
	hull_mesh.set_surface_override_material(0, _hull_mat)
	if hull_mesh.mesh.get_surface_count() > 1:
		hull_mesh.set_surface_override_material(1, _nose_mat)
	hull_root.add_child(hull_mesh)
	var th := def.hull_height_m * float(tank_cfg["track_height_frac"])
	var tw := float(tank_cfg["track_width_m"])
	var proud := float(tank_cfg["nose_overlap_m"])
	var strip := GreyboxMesh.clip_below(profile, th)
	for sx in [-1.0, 1.0]:
		var inner := w * 0.5 - tw   # lateral edge nearest the hull centre
		var outer := w * 0.5 + proud
		var track := MeshInstance3D.new()
		track.mesh = GreyboxMesh.prism(strip, inner if sx > 0.0 else -outer, outer if sx > 0.0 else -inner)
		track.material_override = _track_mat
		hull_root.add_child(track)
	# turret box (none on a casemate: its superstructure is part of the hull box, the gun comes out of the hull front)
	if def.has_turret:
		var tur := ViewUtil.box(Vector3(def.turret_width_m, def.turret_height_m, def.turret_length_m), _turret_mat)
		# the box spans the ring height .. + its height; its centre lies `turret_box_offset_m` ahead (+) of the pivot along the
		# turret axis (local -z); the barrel stays on the pivot
		tur.position = Vector3(0.0, def.turret_ring_height_m + def.turret_height_m * 0.5, -def.turret_box_offset_m)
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


## Instances the glb listed for this tank and finds its nodes by name. False (and nothing added) when the tank has no
## entry; a listed scene that is broken logs an error and also returns false, so the tank falls back to the greybox.
func _build_model(marker_col: Color) -> bool:
	var entry: Variant = (_models_cfg.get("models", {}) as Dictionary).get(_def.id)
	if entry == null or _config_greybox:
		return false
	var ps := load(String(entry["scene"])) as PackedScene
	if ps == null:
		push_error("TankView: cannot load model %s for %s, using the greybox" % [entry["scene"], _def.id])
		return false
	var root := ps.instantiate() as Node3D
	var nodes: Dictionary = {}
	for n in ["Hull", "Turret", "Gun", "Muzzle", "TrackL", "TrackR"]:
		nodes[n] = root.find_child(n, true, false) as Node3D
		if nodes[n] == null:
			push_error("TankView: model %s has no node %s, using the greybox" % [entry["scene"], n])
			root.free()
			return false
	var parts := VariantAssembly.load_parts(VariantAssembly.variants_path(String(entry["scene"])))
	_assembly = VariantAssembly.assemble(root, parts, VariantAssembly.spec_of(_def))
	_motion = _models_cfg["motion"]
	body = Node3D.new()
	body.name = "Body"
	hull_root.add_child(body)
	var off: Array = entry.get("offset_m", [0.0, 0.0, 0.0])
	root.position = Vector3(float(off[0]), float(off[1]), float(off[2]))
	body.add_child(root)
	_mdl_turret = nodes["Turret"]
	_mdl_gun = nodes["Gun"]
	_mdl_muzzle = nodes["Muzzle"]
	_gun_rest = _mdl_gun.position
	_turret_rest = _mdl_turret.position
	var extras: Variant = (nodes["Hull"] as Node3D).get_meta("extras", {})
	if extras is Dictionary and (extras as Dictionary).has("track_link_pitch_m"):
		_link_pitch_m = float(extras["track_link_pitch_m"])
	# one copy per shared material (tank_palette, <id>_body) and per track side (tank_track): scrolling and wreck tint are per tank.
	# A baked body material (<id>_body.tres) becomes its camouflage twin (<id>_body_camo.tres) when the entry has `"camo": true` or
	# the environment variable PL_TANK_CAMO=1 is set (screenshots).
	var camo := bool(entry.get("camo", false)) or OS.get_environment("PL_TANK_CAMO") == "1"
	var copies: Dictionary = {}
	_track_mats.resize(2)
	_collect_meshes(root)
	for mi in _meshes:
		var side_idx := -1
		if mi == nodes["TrackL"]:
			side_idx = 0
		elif mi == nodes["TrackR"]:
			side_idx = 1
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			if not (src is StandardMaterial3D or src is ShaderMaterial):
				continue
			if camo:
				src = ViewUtil.camo_variant(src)
			var copy: Material
			if side_idx >= 0:
				copy = src.duplicate() as Material
				_track_mats[side_idx] = copy
			else:
				if not copies.has(src):
					copies[src] = src.duplicate()
				copy = copies[src] as Material
			mi.set_surface_override_material(s, copy)
			if not _mats.has(copy):
				_mats.append(copy)
	var half := float(_motion["track_half_width_m"])
	if half <= 0.0:   # the middle of the two tracks from the model itself
		half = absf(((nodes["TrackR"] as MeshInstance3D).get_aabb().get_center().x
			- (nodes["TrackL"] as MeshInstance3D).get_aabb().get_center().x) * 0.5)
	_half_track_m = maxf(half, 0.1)
	for side_idx in 2:
		var wn := root.find_child("WheelsL" if side_idx == 0 else "WheelsR", true, false)
		if wn != null:   # a one-node-per-wheel model has Node3D children here; a one-mesh side has none (no spin)
			for c in wn.get_children():
				if c is Node3D:
					(_wheels[side_idx] as Array).append(c)
	# a small team plate on the turret roof (the ground plate sits under the model and mostly hides at the game camera)
	var tp: Dictionary = _models_cfg["team_plate"]
	if bool(tp["top_enabled"]):
		var sz: Array = entry.get("team_plate_size_m", tp["size_m"])
		var pos: Array = entry.get("team_plate_position_m", tp["position_m"])
		# a configuration of its own (an open turret: the plate over the crew well) overrides the model's two keys
		var per_config: Variant = (entry as Dictionary).get("configurations")
		if per_config is Dictionary:
			var own: Variant = (per_config as Dictionary).get(str(_def.loadout.get("configuration", "")))
			if own is Dictionary:
				sz = (own as Dictionary).get("team_plate_size_m", sz)
				pos = (own as Dictionary).get("team_plate_position_m", pos)
		var plate := ViewUtil.box(Vector3(float(sz[0]), float(tp["height_m"]), float(sz[1])), ViewUtil.unshaded(marker_col))
		plate.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mdl_turret.add_child(plate)
		_top_plate = plate
	return true


func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		_meshes.append(n)
	for c in n.get_children():
		_collect_meshes(c)


# --- per frame ------------------------------------------------------------------------------------------------------

## Places the tank from [param t] interpolated by [param alpha] (0..1 between the last two ticks). [param delta] (s, the
## frame time) drives the model's motion; 0 only places it.
func update(t: TankState, alpha: float, delta: float = 0.0) -> void:
	var pos := t.prev_pos.lerp(t.pos, alpha)
	var heading := lerp_angle(t.prev_heading, t.heading, alpha)
	var yaw := lerp_angle(t.prev_turret_yaw, t.turret_yaw, alpha)
	hull_root.position = ViewUtil.v3(pos)
	hull_root.rotation.y = ViewUtil.yaw_of(heading)
	var rel := -SimMath.angle_diff(heading, yaw)
	turret_root.rotation.y = rel
	if not t.alive and not _dead:
		_set_dead()
	if body != null:
		_update_model(pos, heading, rel, delta)
	if _shimmer_on and delta > 0.0:
		_update_shimmer(delta)


## Shows or hides the whole tank (mesh and team plate) by the sight rules; an expired wreck stays hidden.
func apply_visibility(shown: bool) -> void:
	visible = shown and not expired


## Shows or hides the dozer blade (item `dozer_blade`): the glb `models.json` `dozer_blade.scene` scaled to the hull width and set at the hull's nose, on the model (it rocks with
## the hull). Nothing happens, and nothing is reported, while the glb is not delivered (`assets/models/world/town/vt_dozer_blade.glb`). True when a blade is shown now.
func set_dozer_blade(on: bool) -> bool:
	if on == (_blade != null):
		return _blade != null
	if not on:
		_blade.queue_free()
		_blade = null
		return false
	var cfg: Dictionary = _models_cfg.get("dozer_blade", {})
	var path := String(cfg.get("scene", ""))
	if path == "" or _def == null or not ResourceLoader.exists(path):
		return false
	var scene := load(path) as PackedScene
	if scene == null:
		return false
	var node := scene.instantiate() as Node3D
	var box := _aabb_of(node)
	var width := maxf(box.size.x, 0.001)
	var k := _def.hull_width_m * float(cfg.get("width_frac", 1.0)) / width
	node.scale = Vector3(k, k, k)
	# the glb's front face (+z side of its box) at the hull nose, its lowest point at `y_m`
	var parent: Node3D = body if body != null else hull_root
	node.position = Vector3(-box.get_center().x * k, float(cfg.get("y_m", 0.0)) - box.position.y * k,
		-(_def.hull_length_m * 0.5 + float(cfg.get("nose_offset_m", 0.0))) - (box.position.z + box.size.z) * k)
	node.name = "DozerBlade"
	parent.add_child(node)
	_blade = node
	return true


## The union of the meshes' boxes of [param n] in its own frame.
static func _aabb_of(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != n:
			xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var box := xf * mi.mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


## A bump (a ram through scenery, a hard hit on an obstacle): the hull rocks on its suspension, peaking at [param pitch_deg] nose-up (negative = nose dips) and
## [param roll_deg] about the long axis, settling in under a second ([TankMotion.kick_step]). Numbers: `models.json` `motion`.
func kick(pitch_deg: float, roll_deg: float) -> void:
	if _motion.is_empty():
		return   # a greybox tank has no suspension (no `models.json` motion): nothing rocks
	var k := float(_motion["kick_stiffness"])
	var c := float(_motion["kick_damping"])
	_kick_v += Vector2(TankMotion.kick_velocity(pitch_deg, k, c), TankMotion.kick_velocity(roll_deg, k, c))


## The present kick (pitch, roll in rad): a test hook.
func kick_state() -> Vector2:
	return _kick


## A shot of this tank: the gun kicks back ([TankMotion.recoil_offset]).
func fire() -> void:
	_recoil_t = 0.0


## World position of the model's `Muzzle` node (the tip of the barrel drawn for the loadout; the part swap puts it on the
## sim's muzzle point, `TankState.muzzle()` at `muzzle_height_m`, within a few cm), or `Vector3.INF` for a greybox
## (callers keep their own point).
func muzzle_world() -> Vector3:
	if _mdl_muzzle == null or not _mdl_muzzle.is_inside_tree():
		return Vector3.INF
	return _mdl_muzzle.global_position


## What [method VariantAssembly.assemble] did for this model (`hull`, `turret` variant in use, `gun_exact`, `turret_exact`,
## `kits`, `notes`); empty for a greybox.
func assembly() -> Dictionary:
	return _assembly


## Puts [param mat] on every model mesh as an overlay (the inverted-hull outline), or removes it when null. No-op on a
## greybox. While the ambush shimmer is on, the shimmer is the overlay and the outline comes back with it going off.
func set_outline(mat: Material) -> void:
	_outline_mat = mat
	_apply_overlay()


## The ambush shimmer (`models.json` `shimmer`): a slow rim glow with faint bands running over the model (the greybox
## too) and a gentle see-through pulse; the HUD switches it on for the player's own tank while the `ambushed` status runs.
func set_shimmer(on: bool) -> void:
	if on == _shimmer_on:
		return
	_shimmer_on = on
	_shimmer_t = 0.0
	if on and _shimmer_mat == null:
		_shimmer_mat = _make_shimmer_material()
	_apply_overlay()
	if not on:
		for mi in _shimmer_targets():
			mi.transparency = 0.0


## True while [method set_shimmer] is on.
func is_shimmering() -> bool:
	return _shimmer_on


func _apply_overlay() -> void:
	var mat: Material = _shimmer_mat if _shimmer_on else _outline_mat
	for mi in _shimmer_targets():
		mi.material_overlay = mat


## The meshes the overlays go on: the model's, or a greybox's (everything under the hull frame but the ground plate).
func _shimmer_targets() -> Array[MeshInstance3D]:
	if body != null:
		return _meshes
	var out: Array[MeshInstance3D] = []
	_collect_greybox(hull_root, out)
	return out


## The meshes that make up the tank as seen (the model's, or the greybox's; no ground plate): where [AimOutline] hangs its shells.
func outline_meshes() -> Array[MeshInstance3D]:
	return _shimmer_targets()


## True while the tank has its team plate on the ground (every tank but the player's own, ADR 0048).
func has_ground_marker() -> bool:
	return _marker != null


## Hides or shows the ground team plate ([AimOutline] hides it under the aimed tank). No plate (the own tank): nothing.
func set_marker_hidden(hidden: bool) -> void:
	if _marker != null:
		_marker.visible = not hidden


## True while the ground plate exists and is shown.
func marker_shown() -> bool:
	return _marker != null and _marker.visible


func _collect_greybox(n: Node, out: Array[MeshInstance3D]) -> void:
	if n.name == AimOutline.SHELL_NAME:
		return
	if n is MeshInstance3D and n != _marker:
		out.append(n)
	for c in n.get_children():
		_collect_greybox(c, out)


func _make_shimmer_material() -> ShaderMaterial:
	var cfg: Dictionary = _models_cfg["shimmer"]
	var m := ShaderMaterial.new()
	m.shader = load("res://game/view/shimmer.gdshader") as Shader
	m.set_shader_parameter("shimmer_color", ViewUtil.color(cfg["color"]))
	for key: String in ["rim_power", "rim_strength", "band_scale_per_m", "band_speed_mps", "band_strength"]:
		m.set_shader_parameter(key, float(cfg[key]))
	return m


func _update_shimmer(delta: float) -> void:
	var cfg: Dictionary = _models_cfg["shimmer"]
	_shimmer_t += delta
	var k := 0.5 + 0.5 * sin(_shimmer_t * TAU * float(cfg["pulse_hz"]))
	var tr := lerpf(float(cfg["transparency_min"]), float(cfg["transparency_max"]), k)
	for mi in _shimmer_targets():
		mi.transparency = tr


## Height (m) at which a hit on [param part] shows (effects, hit markers): a fraction of the hull height for the hull,
## turret-box height above the ring for the turret (`world.json` `tank.hit_height_*_frac`).
static func hit_height(def: TankDef, part: String, tank_cfg: Dictionary) -> float:
	if part == "turret" and def.has_turret:
		return def.hull_height_m + def.turret_height_m * float(tank_cfg["hit_height_turret_frac"])
	return def.hull_height_m * float(tank_cfg["hit_height_hull_frac"])


## Interpolated world position of the hull centre (for HUD, audio, camera).
func render_pos(t: TankState, alpha: float) -> Vector2:
	return t.prev_pos.lerp(t.pos, alpha)


func _update_model(pos: Vector2, heading: float, rel_yaw: float, delta: float) -> void:
	if _dead:
		_mdl_turret.rotation = _wreck_turret_rotation(rel_yaw)
		_have_last = false
		return
	_mdl_turret.rotation.y = rel_yaw
	_recoil_t += delta
	_mdl_gun.position = _gun_rest + Vector3(0.0, 0.0, TankMotion.recoil_offset(_recoil_t, float(_motion["recoil_m"]),
		float(_motion["recoil_back_s"]), float(_motion["recoil_return_s"])))
	if delta > 0.0 and _have_last:
		var fwd_m := (pos - _last_pos).dot(SimMath.dir(heading))
		var turn := wrapf(heading - _last_heading, -PI, PI)   # rad, + clockwise
		var sides := TankMotion.side_speeds(fwd_m, turn, _half_track_m)   # metres this frame: x left, y right
		for i in 2:
			var d: float = sides[i]
			if d != 0.0:
				_scroll[i] = fposmod(_scroll[i] + TankMotion.scroll_delta(d, _link_pitch_m), 1.0)
				ViewUtil.set_scroll_v(_track_mats[i], _scroll[i])
				for w: Node3D in _wheels[i]:
					w.rotation.x += TankMotion.wheel_angle_delta(d, float(_motion["wheel_radius_m"]))
		var speed := fwd_m / delta
		_accel = TankMotion.smooth(_accel, (speed - _last_speed) / delta, delta, float(_motion["accel_smooth_s"]))
		_last_speed = speed
		_pitch = TankMotion.smooth(_pitch, TankMotion.pitch_target(_accel, float(_motion["pitch_deg_per_mps2"]),
			float(_motion["pitch_max_deg"])), delta, float(_motion["pitch_smooth_s"]))
		_bob_phase = fposmod(_bob_phase + absf(fwd_m) / float(_motion["bob_wavelength_m"]) * TAU, TAU)
		var sprung := TankMotion.kick_step(_kick, _kick_v, delta, float(_motion["kick_stiffness"]), float(_motion["kick_damping"]))
		_kick = sprung[0]
		_kick_v = sprung[1]
		_rumble_phase = fposmod(_rumble_phase + delta * float(_motion["rumble_hz"]) * TAU, TAU)
		var rattle := TankMotion.rumble(_rumble_phase, rumble, 1.0) if rumble > 0.0 else 0.0
		body.rotation.x = _pitch + _kick.x + deg_to_rad(float(_motion["rumble_pitch_deg"])) * rattle
		body.rotation.z = _kick.y + deg_to_rad(float(_motion["rumble_roll_deg"])) * rattle
		body.position.y = TankMotion.bob_offset(_bob_phase, absf(speed) / float(_motion["bob_full_speed_mps"]),
			float(_motion["bob_amplitude_m"])) + float(_motion["rumble_amp_m"]) * rattle
	_last_pos = pos
	_last_heading = heading
	_have_last = true


func _wreck_turret_rotation(rel_yaw: float) -> Vector3:
	var tilt: Array = (_models_cfg["wreck"] as Dictionary)["turret_tilt_deg"]
	return Vector3(deg_to_rad(float(tilt[0])), rel_yaw + deg_to_rad(float(tilt[1])), deg_to_rad(float(tilt[2])))


func _set_dead() -> void:
	_dead = true
	set_shimmer(false)
	if body != null:
		var w: Dictionary = _models_cfg["wreck"]
		var tint := ViewUtil.color(w["tint"])
		for m in _mats:
			ViewUtil.set_tint(m, tint)
		if _top_plate != null:
			_top_plate.visible = false
		var o: Array = w["turret_offset_m"]
		_mdl_turret.position = _turret_rest + Vector3(float(o[0]), float(o[1]), float(o[2]))
		_mdl_gun.position = _gun_rest
		_mdl_gun.rotation.x = -deg_to_rad(float(w["gun_droop_deg"]))
		body.rotation.x = 0.0
		body.position.y = 0.0
		return
	_hull_mat.albedo_color = ViewUtil.color(_cfg["wreck_color"])
	_nose_mat.albedo_color = ViewUtil.color(_cfg["wreck_color"])
	_turret_mat.albedo_color = ViewUtil.color(_cfg["wreck_turret_color"])
	_barrel_mat.albedo_color = ViewUtil.color(_cfg["wreck_turret_color"])
