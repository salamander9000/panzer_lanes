class_name ThreatCueLayer
extends Control
## Draws the threat cue ([ThreatCue]) around the own hull: one chevron per visible enemy gun that bears on you, pointing at that enemy and
## coloured by what its gun would do to the face it hits (red pen, yellow partial: `hud.json` `threat_cue.colors`; dark with a light outline =
## cannot hurt: the skin's `ink` and `text_dim`, the outline is the skin's halo). A child of [Hud] that fills it and
## ignores the mouse. The threats are evaluated `update_hz` times a second and cached; every frame only the screen direction of each
## is projected. Style: `hud.json` `threat_cue`.

var _cfg: Dictionary = {}
var _match: Match = null
var _own_id: int = 0
var _cam: CameraRig = null
var _views: Array[TankView] = []
var _sight: SightView = null
var _cull: PreviewCull = null
var _threats: Array[Dictionary] = []
var _acc: float = 0.0
var _skin: HudSkin = null
var _col: Dictionary = {}
var _angles: Array[float] = []
var _bounce_texts: Array[String] = []   # per threat: the `N %` text beside its chevron ("" = none), rebuilt with the threats


## [param hud_cfg] = the whole `hud.json`.
func setup(hud_cfg: Dictionary) -> void:
	_cfg = hud_cfg["threat_cue"]
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_skin = HudSkin.shared()
	_build_colors()
	_skin.changed.connect(_build_colors)


func _exit_tree() -> void:
	if _skin != null and _skin.changed.is_connected(_build_colors):
		_skin.changed.disconnect(_build_colors)


func _enter_tree() -> void:
	if _skin != null and not _skin.changed.is_connected(_build_colors):
		_skin.changed.connect(_build_colors)


## The pen / partial colours of the data and the skin's neutral ones (rebuilt on a theme switch).
func _build_colors() -> void:
	var c: Dictionary = _cfg["colors"]
	_col["pen"] = ViewUtil.color(c["pen"])
	_col["partial"] = ViewUtil.color(c["partial"])
	_col["none"] = Color(_skin.color("ink"), 0.92)
	_col["none_outline"] = _skin.color("text_dim")
	_col["outline"] = _skin.halo_color


## [param cull] = the HUD's [PreviewCull] of the match's map (the flights only see the obstacles near them).
func bind(match: Match, own_id: int, cam: CameraRig, views: Array[TankView], sight: SightView, cull: PreviewCull) -> void:
	_match = match
	_own_id = own_id
	_cam = cam
	_views = views
	_sight = sight
	_cull = cull
	_threats = []
	_bounce_texts.clear()
	_acc = 1.0e9


func unbind() -> void:
	_match = null
	_views = []
	_sight = null
	_cull = null
	_threats = []
	visible = false


## The threats of the last evaluation (`[{id, verdict, face, dist, bounce}]`).
func threats() -> Array[Dictionary]:
	return _threats


func _process(delta: float) -> void:
	if not visible or _match == null:
		return
	_acc += delta
	if _acc >= 1.0 / float(_cfg["update_hz"]):
		_acc = 0.0
		_threats = ThreatCue.evaluate(_match, _match.state.tanks[_own_id], _sight.seen, _cull, _cfg)
		_bounce_texts.clear()
		for th in _threats:
			_bounce_texts.append(ThreatCue.bounce_text(float(th["bounce"]), str(_cfg["bounce_format"])))
	queue_redraw()


func _draw() -> void:
	if _match == null or _cam == null or _threats.is_empty():
		return
	var own := _match.state.tanks[_own_id]
	if not own.alive:
		return
	var g := _views[_own_id].hull_root.global_position
	var centre := _cam.screen_of(g)
	if centre == Vector2.INF:
		return
	var r0 := clampf(own.def.bound_radius_m * _cam.px_per_m(Vector2(g.x, g.z)) + float(_cfg["ring_margin_px"]),
			float(_cfg["ring_min_px"]), float(_cfg["ring_max_px"]))
	_angles.clear()
	for th in _threats:
		_angles.append(_cam.screen_angle(g, _views[int(th["id"])].hull_root.global_position))
	var levels := ThreatCue.stack_levels(_angles, deg_to_rad(float(_cfg["stack_deg"])))
	var fwd := SimMath.dir(own.heading)
	var fwd_angle := _cam.screen_angle(g, g + Vector3(fwd.x, 0.0, fwd.y) * 10.0)
	var clear := deg_to_rad(float(_cfg["forward_clear_deg"]))
	var size_px := float(_cfg["size_px"])
	var half_w := float(_cfg["width_px"]) * 0.5
	var outline_w := float(_cfg["outline_px"])
	for i in _threats.size():
		var dir := Vector2.from_angle(_angles[i])
		var side := Vector2(-dir.y, dir.x)
		var r := r0 + float(levels[i]) * float(_cfg["stack_step_px"])
		if ThreatCue.near_forward(_angles[i], fwd_angle, clear):
			r += float(_cfg["forward_push_px"])   # clear of the forward marker ahead of the nose
		var base := centre + dir * r
		var pts := PackedVector2Array([base + dir * size_px, base + side * half_w, base - side * half_w])
		var verdict := str(_threats[i]["verdict"])
		draw_colored_polygon(pts, _col[verdict])
		pts.append(pts[0])
		draw_polyline(pts, _col["none_outline"] if verdict == ThreatCue.NONE else _col["outline"], outline_w, true)
		if i < _bounce_texts.size() and _bounce_texts[i] != "":   # B296: the chance that this gun's shell bounces off the face it hits, beside the chevron's tip
			var font := _skin.font("numbers")
			var fs := int(_cfg["bounce_size"])
			var w := font.get_string_size(_bounce_texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
			var at := base + dir * (size_px + float(_cfg["bounce_gap_px"])) + Vector2(-w * 0.5, float(fs) * 0.35)
			draw_string_outline(font, at, _bounce_texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, int(_cfg["bounce_outline_px"]), _skin.halo_color)
			draw_string(font, at, _bounce_texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, _skin.color("text"))
