class_name FogView
extends Node3D
## Fog of war (ADR 0016 amendment): what the player's team cannot see is drawn darker. Drawing only: the shape is the sim's
## ([VisionShape]: sight circles cut by shadows behind high obstacles, wrecks and smoke), `data/view/fog.json` says how it looks.
##
## How: the shapes are filled white into a world-aligned mask (a SubViewport of [Polygon2D]s, `mask_px_per_m`, updated only when
## the picture changed and at most `update_hz` times a second: a tank moved or turned, a wreck or smoke appeared, the blind
## status changed). A full-screen quad ([code]fog.gdshader[/code]) rebuilds each pixel's world position from the depth buffer and
## darkens it where the mask is dark, with a soft edge (the mask is blurred once per update into a second SubViewport,
## [code]fog_blur.gdshader[/code], so the screen pass reads one tap), so houses and wrecks outside sight are dimmed too. The `high` obstacles
## and wrecks the shapes light are filled into the mask a little grown (a house's inside is "not seen" by the sight rule, but
## a house you look at is not dimmed). The HUD is a CanvasLayer and stays undimmed. A blinded player gets the team's shapes
## under a circle mask ([method VisionShape.personal_mask]). No per-pixel polygon work: the GPU samples a texture.

const SHADER: Shader = preload("res://game/view/fog.gdshader")
const BLUR: Shader = preload("res://game/view/fog_blur.gdshader")

var _cfg: Dictionary = {}
var _match: Match = null
var _viewer_id: int = 0
var _active: bool = false
var _quad: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _vp: SubViewport = null
var _blur_vp: SubViewport = null
var _blur_pending: bool = false
var _polys: Node2D = null
var _pool: Array[Polygon2D] = []
var _signature: Array = []
var _since_s: float = 1.0e9
## Milliseconds the last mask update took (shapes + polygons), for `--fps-log`.
var last_update_ms: float = 0.0
## Mask updates since the match started.
var updates: int = 0


## True when [param cfg] (`fog.json`) turns the fog on.
static func wanted(cfg: Dictionary, override: int = -1) -> bool:
	return bool(cfg["enabled"]) if override < 0 else override == 1


## Builds the mask and the quad. [param override]: -1 = `enabled` of the data, 0 = off, 1 = on (`--fog=`). Does nothing when off.
func setup(p_match: Match, viewer_id: int, cfg: Dictionary, override: int = -1) -> void:
	_cfg = cfg
	_match = p_match
	_viewer_id = viewer_id
	_active = wanted(cfg, override)
	if not _active:
		return
	var map := p_match.state.map
	var margin := float(cfg["margin_m"])
	var lo := map.bounds_min - Vector2(margin, margin)
	var size := map.bounds_max - map.bounds_min + Vector2(margin, margin) * 2.0
	var ppm := float(cfg["mask_px_per_m"])
	_vp = SubViewport.new()
	_vp.disable_3d = true
	_vp.size = Vector2i(maxi(int(ceil(size.x * ppm)), 8), maxi(int(ceil(size.y * ppm)), 8))
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(_vp)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.size = Vector2(_vp.size)
	_vp.add_child(back)
	_polys = Node2D.new()
	_polys.scale = Vector2(ppm, ppm)
	_polys.position = -lo * ppm
	_vp.add_child(_polys)
	# the soft edge is blurred into a second mask once per update (13 taps on a small texture), so the screen pass reads one tap
	_blur_vp = SubViewport.new()
	_blur_vp.disable_3d = true
	_blur_vp.size = _vp.size
	_blur_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_blur_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	add_child(_blur_vp)
	var blur_rect := ColorRect.new()
	blur_rect.size = Vector2(_vp.size)
	var blur_mat := ShaderMaterial.new()
	blur_mat.shader = BLUR
	blur_mat.set_shader_parameter("src", _vp.get_texture())
	blur_mat.set_shader_parameter("radius_px", float(cfg["edge_soft_m"]) * 0.5 * ppm)
	blur_mat.set_shader_parameter("texel", Vector2(1.0, 1.0) / Vector2(_vp.size))
	blur_rect.material = blur_mat
	_blur_vp.add_child(blur_rect)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 100
	_mat.set_shader_parameter("mask", _blur_vp.get_texture())
	_mat.set_shader_parameter("world_min", lo)
	_mat.set_shader_parameter("world_size", size)
	var col := ViewUtil.color(cfg["color"])
	_mat.set_shader_parameter("fog_color", Vector3(col.r, col.g, col.b))
	_mat.set_shader_parameter("strength", float(cfg["strength"]))
	_mat.set_shader_parameter("soft_m", float(cfg["edge_soft_m"]))
	_mat.set_shader_parameter("blind", Vector3(0.0, 0.0, -1.0))
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	_quad = MeshInstance3D.new()
	_quad.mesh = q
	_quad.material_override = _mat
	_quad.extra_cull_margin = 16384.0
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)
	_signature = []
	_since_s = 1.0e9
	updates = 0


## True when the fog is drawn (on in the data or by `--fog=on`).
func is_active() -> bool:
	return _active


## Called every rendered frame: redraws the mask when the sim's picture changed (see the class comment).
func update(delta: float) -> void:
	if not _active or _match == null:
		return
	if _blur_pending:   # the mask was drawn last frame: blur it now (a viewport cannot read one drawn in the same frame)
		_blur_pending = false
		_blur_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_since_s += delta
	if _since_s < 1.0 / float(_cfg["update_hz"]):
		return
	var sig := _signature_of(_match.state)
	if sig == _signature:
		return
	_signature = sig
	_since_s = 0.0
	refresh()


## Redraws the mask now from the sim state (also the first frame).
func refresh() -> void:
	if not _active or _match == null:
		return
	var t0 := Time.get_ticks_usec()
	var state := _match.state
	var shapes := VisionShape.personal_shapes(state, _viewer_id, int(_cfg["circle_segments"]))
	var lit := VisionShape.lit_blockers(state, shapes)
	var grow := float(_cfg["lit_grow_m"])
	var used := 0
	for s in shapes:
		_poly(used).polygon = s
		used += 1
	for b in lit:
		_poly(used).polygon = VisionShape.grow(b, grow)
		used += 1
	for i in range(used, _pool.size()):
		_pool[i].visible = false
	_mat.set_shader_parameter("blind", VisionShape.personal_mask(state, _viewer_id))
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_blur_pending = true
	updates += 1
	last_update_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _poly(i: int) -> Polygon2D:
	while _pool.size() <= i:
		var p := Polygon2D.new()
		p.color = Color.WHITE
		_polys.add_child(p)
		_pool.append(p)
	_pool[i].visible = true
	return _pool[i]


## What the picture depends on: where the viewer's team's living tanks stand and where their turret pivot is (to 5 cm), who is alive, the team's wave units (match mode), the wrecks and
## formed smokes, the viewer's blind state and the sight range (Observe).
func _signature_of(state: MatchState) -> Array:
	var sig: Array = [state.wrecks.size(), state.smokes.size(), VisionShape.personal_mask(state, _viewer_id)]
	var team := state.tanks[_viewer_id].team
	for t in state.tanks:
		if t.team == team:
			sig.append(t.alive)
			if t.alive:
				sig.append(t.pos.snapped(Vector2(0.05, 0.05)))
				sig.append(t.pivot().snapped(Vector2(0.05, 0.05)))
				sig.append(Vision.own_range(state, t))
	for u in state.units:   # match mode: the team's wave vehicles and structures are viewers too (VisionShape.team_shapes)
		if u.team == team and u.is_active():
			sig.append(u.id)
			sig.append(u.pos.snapped(Vector2(0.05, 0.05)))
	for sm in state.smokes:
		sig.append(sm.blocks_at(state.tick))
		sig.append(sm.radius_m)
	return sig
