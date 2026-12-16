class_name FogView
extends Node3D
## Fog of war (ADR 0016 amendment): what the player's team cannot see is drawn darker. Drawing only: the shape is the sim's
## ([VisionShape]: sight circles cut by shadows behind high obstacles and smoke; wrecks cast none), `data/view/fog.json` says how it looks.
##
## How: the shapes are filled white into a world-aligned mask (a SubViewport of [Polygon2D]s, `mask_px_per_m`, updated only when
## the picture changed and at most `update_hz` times a second: a tank moved or turned, smoke appeared, the blind
## status changed). A full-screen quad ([code]fog.gdshader[/code]) rebuilds each pixel's world position from the depth buffer and
## darkens it where the mask is dark, with a soft edge (the mask is blurred once per update into a second SubViewport,
## [code]fog_blur.gdshader[/code], so the screen pass reads one tap), so houses and wrecks outside sight are dimmed too. The `high` obstacles
## the shapes light are filled into the mask a little grown (a house's inside is "not seen" by the sight rule, but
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
var _pool: Array[Polygon2D] = []             # free viewer polygon nodes
var _polys_by_key: Dictionary = {}           # viewer key -> its Polygon2D
var _lit_node: MeshInstance2D = null         # the lit blockers: ONE mesh of all their grown polygons (hundreds of tree canopies are one draw, not hundreds of Polygon2D nodes)
var _lit_mesh: ArrayMesh = null
var _grown: Dictionary = {}                  # ConvexPoly -> its grown polygon (obstacles do not move: made once)
var _lit_version: int = -1                   # FogShapeCache.lit_version the mesh was built for
var _reveal_pool: Array[Polygon2D] = []      # the lit discs of revealed enemy guns (artillery mode)
var _lit: Array[ConvexPoly] = []
var _lit_dirty: bool = true
## `() -> Rect2`: the part of the world the camera shows, in world metres (x, z); a viewer whose sight circle is off it is not cast again until it is on screen (its last shape stays,
## moved along with it). Invalid or an empty rectangle = everything counts. The duel sets it ([method Duel._fog_view_rect]).
var view_rect_provider: Callable = Callable()
var _cache: FogShapeCache = FogShapeCache.new()
## Casts the shapes from a thinned blocker set (blockers hidden behind nearer ones are not offered to the sim's cast): see [FogCaster].
var caster: FogCaster = FogCaster.new()
var _smoke_sig: Array = []
var _signature: Array = []
var _since_s: float = 1.0e9
## Milliseconds the last mask update took (shapes + polygons), for `--fps-log`.
var last_update_ms: float = 0.0
## Mask updates since the match started.
var updates: int = 0
## Microseconds spent per phase of the mask updates so far (`viewers`, `shapes`, `shift`, `lit_query`, `lit_nodes`, `other`): the profile of the fog's cost (tools/fog_profile.gd, `--fps-log`).
var phase_us: Dictionary = {"viewers": 0, "shapes": 0, "shift": 0, "lit_query": 0, "lit_nodes": 0, "other": 0}
## Sight shapes cast (VisionShape) since the match started: with the cache fewer than viewers x updates.
var shapes_cast: int = 0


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
	shapes_cast = 0
	_smoke_sig = []
	_cache = FogShapeCache.new()
	_since_s = 1.0e9
	updates = 0


## A destructible obstacle broke (it no longer blocks sight): every cached shape is cast again and the mask is redrawn on the next update. With [param at] and
## [param reach_m] (the obstacle's centre and half size) only the shapes whose sight circle reaches it are cast again: crushing a tree far from every viewer costs nothing.
## Returns how many shapes were marked due.
func scenery_changed(at: Vector2 = Vector2.INF, reach_m: float = 0.0) -> int:
	if not _active:
		return 0
	var n := 0
	if at == Vector2.INF:
		_cache.invalidate()
		n = _cache.entries.size()
	else:
		n = _cache.invalidate_near(at, reach_m)
		if n == 0:
			return 0
	_signature = []
	_since_s = 1.0e9
	return n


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
	if sig == _signature:   # nothing moved: still go on while shapes are due that the budget left over (smoke change, new viewers)
		var sources_unused: Dictionary = {}
		if not _cache.pending(_viewers_of(_match.state, sources_unused), float(_cfg["min_move_m"]), _view_rect()):
			return
	_signature = sig
	_since_s = 0.0
	var smokes := _smoke_signature(_match.state)
	if smokes != _smoke_sig:   # a cloud formed, grew or ended: every shape is cast again (as the budget allows)
		_smoke_sig = smokes
		_cache.invalidate()
	refresh(false)


## The sight viewers of the player's team now (its living tanks, then its wave units and structures in match mode);
## [param sources] gets key -> TankState / UnitState.
func _viewers_of(state: MatchState, sources: Dictionary) -> Array[FogShapeCache.Viewer]:
	var team := state.tanks[_viewer_id].team
	var viewers: Array[FogShapeCache.Viewer] = []
	for t in state.tanks:
		if t.team == team and t.alive:
			viewers.append(FogShapeCache.Viewer.make(t.id, t.pos, t.pivot(), Vision.own_range(state, t), t.id == _viewer_id))
			sources[t.id] = t
	for u in Vision.unit_viewers(state, team):   # match mode: the team's wave vehicles and structures
		viewers.append(FogShapeCache.Viewer.make(FogShapeCache.UNIT_KEY + u.id, u.pos, u.pos, u.def.sight_m))
		sources[FogShapeCache.UNIT_KEY + u.id] = u
	return viewers


## Redraws the mask now from the sim state (also the first frame, where every shape is computed). Later updates recompute only the shapes of
## [FogShapeCache] that are due and shift the others (see there), and touch the polygons that changed.
func refresh(full: bool = true) -> void:
	if not _active or _match == null:
		return
	var t0 := Time.get_ticks_usec()
	var state := _match.state
	var segs := int(_cfg["circle_segments"])
	var tol := float(_cfg["refine_tol_m"])
	var sources: Dictionary = {}   # key -> TankState / UnitState
	var viewers := _viewers_of(state, sources)
	var t_a := Time.get_ticks_usec()
	phase_us["viewers"] += t_a - t0
	var live: Array[int] = []
	for v in viewers:
		live.append(v.key)
	var changed := false
	for k in _cache.prune(live):
		_poly_free(k)
		changed = true
	var due := _cache.select(viewers, 1000000 if full else int(_cfg["shape_budget"]), 0.0 if full else float(_cfg["min_move_m"]), Rect2() if full else _view_rect())
	var by_key: Dictionary = {}
	for v in viewers:
		by_key[v.key] = v
	for k in due:
		var v: FogShapeCache.Viewer = by_key[k]
		var src: Object = sources[k]
		var shape := caster.viewer_shape(state, src as TankState, segs, tol) if k < FogShapeCache.UNIT_KEY else caster.unit_shape(state, src as UnitState, segs, tol)
		_cache.store(shape, v)
		shapes_cast += 1
		var node := _poly_for(k)
		node.polygon = shape
		node.visible = shape.size() >= 3
		changed = true
	var t_b := Time.get_ticks_usec()
	phase_us["shapes"] += t_b - t_a
	for v in viewers:   # everything else is the last shape, moved with its viewer
		if not due.has(v.key):
			_poly_for(v.key).position = _cache.shift_of(v.key, v.pos)
		else:
			_poly_for(v.key).position = Vector2.ZERO
	var t_c := Time.get_ticks_usec()
	phase_us["shift"] += t_c - t_b
	var t_d := t_c
	if changed or _lit_dirty:
		var radius_pad := 1.0
		for v in viewers:   # only a viewer that was cast again has its lit set made again (the others keep theirs)
			if not _cache.lit_known(v.key):
				var at := _cache.pos_of(v.key)
				if at != Vector2.INF:
					var r := v.range_m + radius_pad
					_cache.lit_of(v.key, Vision.sight_polys_in(state, at.x - r, at.y - r, at.x + r, at.y + r))
		t_d = Time.get_ticks_usec()
		phase_us["lit_query"] += t_d - t_c
		if _cache.lit_version != _lit_version:
			_lit_version = _cache.lit_version
			_lit = _cache.lit_union(viewers)
			_rebuild_lit_mesh(_lit)
		_lit_dirty = false
		phase_us["lit_nodes"] += Time.get_ticks_usec() - t_d
	var t_e := Time.get_ticks_usec()
	_light_revealed(state)
	_mat.set_shader_parameter("blind", VisionShape.personal_mask(state, _viewer_id))
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_blur_pending = true
	updates += 1
	var t_f := Time.get_ticks_usec()
	phase_us["other"] += t_f - t_e
	last_update_ms = float(t_f - t0) / 1000.0


## A lit disc (`fog.json` `reveal_lit_m`) at each enemy tank the team sees only because it is revealed ([ArtyView.revealed_enemies]; the sim's sight shapes
## leave it in the dark): the world view draws the tank from the sight answer, this keeps the fog from dimming it.
func _light_revealed(state: MatchState) -> void:
	var team := state.tanks[_viewer_id].team
	var revealed := ArtyView.revealed_enemies(state, team)
	var radius := float(_cfg.get("reveal_lit_m", 0.0))
	while _reveal_pool.size() < revealed.size():
		var p := Polygon2D.new()
		p.color = Color.WHITE
		_polys.add_child(p)
		_reveal_pool.append(p)
	for i in _reveal_pool.size():
		var node := _reveal_pool[i]
		node.visible = i < revealed.size() and radius > 0.0
		if node.visible:
			node.polygon = ArtyView.ground_ring(Vector2.ZERO, radius, int(_cfg["circle_segments"]))
			node.position = revealed[i].pos


## The polygon node of viewer [param key] (made on first use).
func _poly_for(key: int) -> Polygon2D:
	var p: Polygon2D = _polys_by_key.get(key)
	if p == null:
		p = _pool.pop_back() if not _pool.is_empty() else null
		if p == null:
			p = Polygon2D.new()
			p.color = Color.WHITE
			_polys.add_child(p)
		_polys_by_key[key] = p
	return p


func _poly_free(key: int) -> void:
	var p: Polygon2D = _polys_by_key.get(key)
	if p != null:
		p.visible = false
		_polys_by_key.erase(key)
		_pool.append(p)


## The lit blockers as one mesh: the fan triangles of every grown polygon of [param lit] (O(lit) per change, one draw call whatever their number).
func _rebuild_lit_mesh(lit: Array[ConvexPoly]) -> void:
	if _lit_node == null:
		_lit_mesh = ArrayMesh.new()
		_lit_node = MeshInstance2D.new()
		_lit_node.mesh = _lit_mesh
		_polys.add_child(_lit_node)
	_lit_mesh.clear_surfaces()
	var verts := PackedVector2Array()
	var idx := PackedInt32Array()
	var grow := float(_cfg["lit_grow_m"])
	for poly in lit:
		var g: PackedVector2Array = _grown.get(poly, PackedVector2Array())
		if g.is_empty():
			g = VisionShape.grow(poly, grow)
			_grown[poly] = g
		var base := verts.size()
		verts.append_array(g)
		for i in range(1, g.size() - 1):
			idx.append(base)
			idx.append(base + i)
			idx.append(base + i + 1)
	if idx.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	_lit_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## The world rectangle the camera shows ([member view_rect_provider]); an empty rectangle when there is none.
func _view_rect() -> Rect2:
	if not view_rect_provider.is_valid():
		return Rect2()
	var r: Rect2 = view_rect_provider.call()
	return r.grow(float(_cfg.get("cull_margin_m", 0.0))) if r.has_area() else Rect2()


## What the picture depends on: where the viewer's team's living tanks stand and where their turret pivot is (to 5 cm), who is alive, the team's wave units (match mode), the
## formed smokes, the viewer's blind state and the sight range (Observe).
func _signature_of(state: MatchState) -> Array:
	var sig: Array = [state.smokes.size(), VisionShape.personal_mask(state, _viewer_id)]
	var team := state.tanks[_viewer_id].team
	for t in state.tanks:
		if t.team == team:
			sig.append(t.alive)
			if t.alive:
				sig.append(t.pos.snapped(Vector2(0.05, 0.05)))
				sig.append(t.pivot().snapped(Vector2(0.05, 0.05)))
				sig.append(Vision.own_range(state, t))
	for t in ArtyView.revealed_enemies(state, team):   # artillery mode: the lit disc follows a revealed enemy gun
		sig.append(t.id)
		sig.append(t.pos.snapped(Vector2(0.25, 0.25)))
	for u in state.units:   # match mode: the team's wave vehicles and structures are viewers too (VisionShape.team_shapes)
		if u.team == team and u.is_active():
			sig.append(u.id)
			sig.append(u.pos.snapped(Vector2(0.05, 0.05)))
	for sm in state.smokes:
		sig.append(sm.blocks_at(state.tick))
		sig.append(sm.radius_m)
	return sig


## The smokes that cut the shapes: which block now and how big (a change makes every cached shape due).
func _smoke_signature(state: MatchState) -> Array:
	var sig: Array = []
	for sm in state.smokes:
		sig.append(sm.blocks_at(state.tick))
		sig.append(sm.radius_m)
	return sig
