class_name ArmourOutline
extends Node3D
## The angling tutor: a coloured outline around the own tank's hull, one strip per face (front, left, right, rear),
## coloured by what the strongest enemy gun would do to that face right now (green = ricochet or chip, yellow = partial,
## red = pen). One ring only: a tank has one armour set for hull and turret alike (ADR 0023), the hull is the main target
## (ADR 0015) and a second ring would only repeat the colours.
##
## The colours come from the sim's pure query [method Armour.expected_per_face] (`hull` part; enemy gun, enemy position, own tank):
## no second armour model here. A face pointing away from an enemy (`visible` false), and the side that is not facing
## it, take the neutral `hidden_color`. With several living enemies each strip shows the worst result among the
## enemies it faces. No living enemy the team sees: all strips neutral (ADR 0016: unseen enemies are not used).
##
## The strips hang on the tank's hull frame at roof height (on the ground the hull itself would hide the front and rear
## strips from the elevated camera); they turn with the tank.

const _SEVERITY: Dictionary = {"ricochet": 0, "chip": 1, "partial": 2, "pen": 3}

var _cfg: Dictionary
var _strips: Dictionary = {}   # "front" / "rear" / "left" / "right" -> MeshInstance3D
var _mats: Dictionary = {}     # same keys -> StandardMaterial3D
var _hidden: Color


## [param outline_cfg] = `hud.json` `outline`. [param view] provides the hull frame.
func setup(def: TankDef, outline_cfg: Dictionary, view: TankView) -> void:
	_cfg = outline_cfg
	_hidden = ViewUtil.color(_cfg["hidden_color"])
	var y := float(_cfg["height_m"])
	_add_ring(view.hull_root, def.hull_width_m, def.hull_length_m, float(_cfg["hull_pad_m"]),
		float(_cfg["hull_thickness_m"]), def.hull_height_m + y)
	paint_neutral()


func _add_ring(parent: Node3D, width: float, length: float, pad: float, thick: float, y: float) -> void:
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
		mi.position = specs[face][1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		_strips[face] = mi
		_mats[face] = mat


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
	var worst: Dictionary = {}   # strip -> severity int (-1 = not faced by anyone)
	var result_of: Dictionary = {}
	for key: String in _mats:
		worst[key] = -1
		(_strips[key] as MeshInstance3D).visible = true
	for enemy in match.state.tanks:
		if enemy.team == own.team or not enemy.alive or not seen.has(enemy.id):
			continue
		var per_face: Dictionary = Armour.expected_per_face(enemy.def.gun, enemy.pivot(), own, match.rules.armour)["hull"]
		var obb := own.hull_obb()
		var facing_right := (enemy.pivot() - obb.center).dot(obb.right) >= 0.0
		for face: String in per_face:
			var e: Dictionary = per_face[face]
			if not e["visible"]:
				continue
			var key := face
			if face == "side":
				key = "right" if facing_right else "left"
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
