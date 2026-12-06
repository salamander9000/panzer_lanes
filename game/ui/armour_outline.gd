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
##
## The ricochet chance (ADR 0050, B296): only a front hit has one, so a small `N %` label stands at the front strip while the enemy that
## defines the front strip's colour has a chance above 0 against it (beside the nose, clear of the forward marker; the sim's `ricochet_chance` of [method Armour.expected_per_face],
## whole percent, [method bounce_text]). Without a chance the outline looks as before.

const _SEVERITY: Dictionary = {"ricochet": 0, "chip": 1, "partial": 2, "pen": 3}

var _cfg: Dictionary
var _strips: Dictionary = {}   # "front" / "rear" / "left" / "right" -> MeshInstance3D
var _mats: Dictionary = {}     # same keys -> StandardMaterial3D
var _hidden: Color
var _bounce_label: Label3D = null
## The whole percent the front label shows now (0 = hidden); a test hook.
var bounce_percent: int = 0


## [param outline_cfg] = `hud.json` `outline`. [param view] provides the hull frame.
func setup(def: TankDef, outline_cfg: Dictionary, view: TankView) -> void:
	_cfg = outline_cfg
	_hidden = ViewUtil.color(_cfg["hidden_color"])
	var y := float(_cfg["height_m"])
	_add_ring(view.hull_root, def.hull_width_m, def.hull_length_m, float(_cfg["hull_pad_m"]),
		float(_cfg["hull_thickness_m"]), def.hull_height_m + y)
	_add_bounce_label(view.hull_root, def, y)
	paint_neutral()


## The `N %` text of ricochet [param chance] (0..1) by [param format] (`outline.bounce_format`, e.g. "%d %%"): whole percent, "" when it rounds to 0.
static func bounce_text(chance: float, format: String) -> String:
	var pct := clampi(roundi(chance * 100.0), 0, 100)
	return format % pct if pct > 0 else ""


func _add_bounce_label(parent: Node3D, def: TankDef, y: float) -> void:
	var c: Dictionary = _cfg["bounce_label"]
	var skin := HudSkin.shared()
	_bounce_label = Label3D.new()
	_bounce_label.name = "BounceLabel"
	_bounce_label.font = skin.font("numbers")
	_bounce_label.font_size = int(c["font_size"])
	_bounce_label.pixel_size = float(c["pixel_size"])
	_bounce_label.fixed_size = true
	_bounce_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bounce_label.no_depth_test = true
	_bounce_label.shaded = false
	_bounce_label.modulate = skin.color("text")
	_bounce_label.outline_size = int(c["outline_px"])
	_bounce_label.outline_modulate = skin.halo_color
	_bounce_label.render_priority = 2
	_bounce_label.position = Vector3(def.hull_width_m * 0.5 + float(c["side_m"]), y + float(c["lift_m"]), -(def.hull_length_m * 0.5 + float(_cfg["hull_pad_m"]) + float(_cfg["hull_thickness_m"]) + float(c["ahead_m"])))
	_bounce_label.visible = false
	parent.add_child(_bounce_label)


## Shows [param chance] (0..1) at the front strip, or hides the label when it is 0.
func _set_bounce(chance: float) -> void:
	var text := bounce_text(chance, str(_cfg["bounce_format"]))
	bounce_percent = clampi(roundi(chance * 100.0), 0, 100)
	_bounce_label.text = text
	_bounce_label.visible = text != ""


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
	_set_bounce(0.0)


func hide_all() -> void:
	for key: String in _strips:
		(_strips[key] as MeshInstance3D).visible = false
	_set_bounce(0.0)


## Recolours the strips from the sim state: own tank [param own] against every living enemy the team sees
## ([param seen], ids from [SightView]; an enemy out of sight must not show where it is by colouring a face).
func refresh(match: Match, own: TankState, seen: Array[int]) -> void:
	if not own.alive:
		hide_all()
		return
	var worst: Dictionary = {}   # strip -> severity int (-1 = not faced by anyone)
	var result_of: Dictionary = {}
	var chance_of: Dictionary = {}   # strip -> the ricochet chance of the enemy that sets its colour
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
				chance_of[key] = float(e["ricochet_chance"])
	for key: String in _mats:
		var mat: StandardMaterial3D = _mats[key]
		if int(worst[key]) < 0:
			mat.albedo_color = _hidden
		else:
			mat.albedo_color = ViewUtil.color(_cfg["colors"][result_of[key]])
	_set_bounce(float(chance_of.get("front", 0.0)))
