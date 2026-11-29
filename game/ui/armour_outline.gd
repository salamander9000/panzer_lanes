class_name ArmourOutline
extends Node3D
## The angling tutor: a coloured outline around the own tank's hull and turret, one strip per face (front, left,
## right, rear), coloured by what the strongest enemy gun would do to that face right now (green = ricochet or chip,
## yellow = partial, red = pen).
##
## The colours come from the sim's pure query [method Armour.expected_per_face] (enemy gun, enemy position, own tank):
## no second armour model here. A face pointing away from an enemy (`visible` false), and the side that is not facing
## it, take the neutral `hidden_color`. With several living enemies each strip shows the worst result among the
## enemies it faces. No living enemy the team sees: all strips neutral (ADR 0016: unseen enemies are not used).
##
## Hull strips hang on the tank's hull frame at roof height, turret strips on its turret frame at turret-roof height (on
## the ground the hull itself would hide the front and rear strips from the elevated camera); they turn with the tank.

const _SEVERITY: Dictionary = {"ricochet": 0, "chip": 1, "partial": 2, "pen": 3}

var _cfg: Dictionary
var _strips: Dictionary = {}   # "hull_front" ... -> MeshInstance3D
var _mats: Dictionary = {}     # same keys -> StandardMaterial3D
var _has_turret: bool = false
var _hidden: Color


## [param outline_cfg] = `hud.json` `outline`. [param view] provides the hull and turret frames.
func setup(def: TankDef, outline_cfg: Dictionary, view: TankView) -> void:
	_cfg = outline_cfg
	_hidden = ViewUtil.color(_cfg["hidden_color"])
	_has_turret = def.has_turret
	var y := float(_cfg["height_m"])
	_add_ring("hull", view.hull_root, def.hull_width_m, def.hull_length_m, float(_cfg["hull_pad_m"]),
		float(_cfg["hull_thickness_m"]), def.hull_height_m + y, 0.0)
	if _has_turret:
		_add_ring("turret", view.turret_root, def.turret_width_m, def.turret_length_m, float(_cfg["turret_pad_m"]),
			float(_cfg["turret_thickness_m"]), def.hull_height_m + def.turret_height_m + y, def.turret_box_offset_m)
	paint_neutral()


## [param ahead] shifts the whole ring along the parent's forward axis (the turret box's `turret_box_offset_m`).
func _add_ring(part: String, parent: Node3D, width: float, length: float, pad: float, thick: float, y: float,
		ahead: float) -> void:
	var h := float(_cfg["height_m"])
	var specs: Dictionary = {
		"front": [Vector3(width + 2.0 * pad + thick, h, thick), Vector3(0.0, y, -(length * 0.5 + pad + thick * 0.5))],
		"rear": [Vector3(width + 2.0 * pad + thick, h, thick), Vector3(0.0, y, length * 0.5 + pad + thick * 0.5)],
		"left": [Vector3(thick, h, length + 2.0 * pad), Vector3(-(width * 0.5 + pad + thick * 0.5), y, 0.0)],
		"right": [Vector3(thick, h, length + 2.0 * pad), Vector3(width * 0.5 + pad + thick * 0.5, y, 0.0)],
	}
	for face: String in specs:
		var mat := ViewUtil.unshaded(_hidden)
		var mi := ViewUtil.box(specs[face][0], mat)
		mi.position = (specs[face][1] as Vector3) + Vector3(0.0, 0.0, -ahead)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		_strips["%s_%s" % [part, face]] = mi
		_mats["%s_%s" % [part, face]] = mat


## Every strip neutral (no enemy, own tank dead).
func paint_neutral() -> void:
	for key: String in _mats:
		(_mats[key] as StandardMaterial3D).albedo_color = _hidden


func hide_all() -> void:
	for key: String in _strips:
		(_strips[key] as MeshInstance3D).visible = false


## Recolours the strips from the sim state: own tank [param own] against every living enemy the team sees
## ([param seen], ids from [SightView]; an enemy out of sight must not show where it is by colouring a face).
func refresh(match: Match, own: TankState, seen: Array[int]) -> void:
	if not own.alive:
		hide_all()
		return
	var worst: Dictionary = {}   # strip key -> severity int (-1 = not faced by anyone)
	var result_of: Dictionary = {}
	for key: String in _mats:
		worst[key] = -1
		(_strips[key] as MeshInstance3D).visible = true
	for enemy in match.state.tanks:
		if enemy.team == own.team or not enemy.alive or not seen.has(enemy.id):
			continue
		var per_face := Armour.expected_per_face(enemy.def.gun, enemy.pivot(), own, match.rules.armour)
		for part: String in per_face:
			var obb := own.hull_obb() if part == "hull" else own.turret_obb()
			var facing_right := (enemy.pivot() - obb.center).dot(obb.right) >= 0.0
			for face: String in per_face[part]:
				var e: Dictionary = per_face[part][face]
				if not e["visible"]:
					continue
				var strip := face
				if face == "side":
					strip = "right" if facing_right else "left"
				var key := "%s_%s" % [part, strip]
				var sev: int = _SEVERITY[e["result"]]
				if sev > int(worst[key]):
					worst[key] = sev
					result_of[key] = e["result"]
	for key: String in _mats:
		var mat: StandardMaterial3D = _mats[key]
		if int(worst[key]) < 0:
			mat.albedo_color = _hidden
		else:
			mat.albedo_color = ViewUtil.color(_cfg["colors"][result_of[key]])
